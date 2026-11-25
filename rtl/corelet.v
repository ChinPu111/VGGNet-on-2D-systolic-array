`define TBC 0
module corelet(clk, rst_n, start, done, cfg_i_ch, cfg_o_ch, cfg_size, cfg_pool_en,
    i_act_rdata, o_act_wdata, o_act_addr, o_act_cen_n, o_act_wen_n,
    i_w_rdata, o_w_wdata, o_w_addr, o_w_cen_n, o_w_wen_n,
    i_mn_rdata, o_mn_wdata, o_mn_addr, o_mn_cen_n, o_mn_wen_n,
    i_a_rdata, o_a_wdata, o_a_addr, o_a_cen_n, o_a_wen_n,
    i_b_rdata, o_b_wdata, o_b_addr, o_b_cen_n, o_b_wen_n
);
// IOs
    `include "param.vh"
    input clk;
    input rst_n;

    input start;
    output reg done;
    
    // config
    input [2:0] cfg_i_ch, cfg_o_ch;
    input [5:0] cfg_size;
    input cfg_pool_en;
    

    // psum_a
    input [psum_line_bw-1:0] i_a_rdata;
    output [psum_line_bw-1:0] o_a_wdata;
    output [psum_addr_bw-1:0] o_a_addr;
    output o_a_cen_n, o_a_wen_n;

    // psum_b
    input [psum_line_bw-1:0] i_b_rdata;
    output [psum_line_bw-1:0] o_b_wdata;
    output [psum_addr_bw-1:0] o_b_addr;
    output o_b_cen_n, o_b_wen_n;

    // activation
    input [act_line_bw-1:0] i_act_rdata;
    output [act_line_bw-1:0] o_act_wdata;
    output [act_addr_bw-1:0] o_act_addr;
    output reg o_act_cen_n, o_act_wen_n;
    
    // weight
    input [w_line_bw-1:0] i_w_rdata;
    output [w_line_bw-1:0] o_w_wdata;
    output [w_addr_bw-1:0] o_w_addr;
    output reg o_w_cen_n, o_w_wen_n;
    
    // mn
    input [mn_line_bw-1:0] i_mn_rdata;
    output [mn_line_bw-1:0] o_mn_wdata;
    output [mn_addr_bw-1:0] o_mn_addr;
    output reg o_mn_cen_n, o_mn_wen_n;

// reg and wires
    // state
    localparam S_IDLE=0, S_KNL=1, S_EVAL=2, S_SFU=3;
    reg [1:0] state, state_nxt;

    // config
    reg [2:0] i_ch_q, i_ch_nxt, o_ch_q, o_ch_nxt;
    reg [10:0] size_q, size_nxt;
    reg pool_en_q, pool_en_nxt;

    wire [9:0] decoded_input_channels = decode_channels(i_ch_q);
    wire [9:0] decoded_output_channels = decode_channels(o_ch_q);

    wire [$clog2(512/col+1)-1:0] out_tiles = decoded_output_channels / col;
    wire [$clog2(512/row+1)-1:0] in_tiles = decoded_input_channels / row;

    function [9:0] decode_channels;
        input [2:0] code;
        case (code)
            3'd0: decode_channels = 10'd8;
            3'd1: decode_channels = 10'd64;
            3'd2: decode_channels = 10'd128;
            3'd3: decode_channels = 10'd256;
            3'd4: decode_channels = 10'd512;
            default: decode_channels = 10'd0;
        endcase
    endfunction

    // tile control
    reg [$clog2(512/row)-1:0] ti, ti_nxt; 
    reg [$clog2(512/col)-1:0] to, to_nxt; // maximum o_ch / col

    // wb_ctrl
    reg [psum_addr_bw-1:0] writeback_addr;
    wire ofifo_rd;
    reg wb_wen_n, first_pass;

    // l0
    reg l0_rd;
    reg [col-1:0] l0_wr;
    reg [row*bw-1:0] l0_in;
    wire [row*bw-1:0] l0_data;
    wire l0_ready, l0_full;

    // mac_array
    reg [1:0] mac_inst;
    wire [psum_line_bw-1:0] mac_psums;
    wire [col-1:0] mac_valid;

    // ofifo
    wire [psum_line_bw-1:0] ofifo_data;


    wire weight_reset = (state != S_KNL) && (state_nxt == S_KNL);
    
    // submodules
    wb_ctrl wb_ctrl_inst(.clk(clk), .rst_n(rst_n), .target_mem(1'b0),
        .i_psum_addr(writeback_addr), .i_first_pass(first_pass),
        .i_wen_n(wb_wen_n),
        .i_ofifo_data(ofifo_data), .o_ofifo_rd(ofifo_rd),
        .i_a_rdata(i_a_rdata), .o_a_wdata(o_a_wdata), .o_a_addr(o_a_addr),
        .o_a_cen_n(o_a_cen_n), .o_a_wen_n(o_a_wen_n),
        .i_b_rdata(i_b_rdata), .o_b_wdata(o_b_wdata), .o_b_addr(o_b_addr),
        .o_b_cen_n(o_b_cen_n), .o_b_wen_n(o_b_wen_n));

    l0 l0_inst(.clk(clk), .rst_n(rst_n), .out(l0_data),
        .in(l0_in), .rd(l0_rd), .wr(l0_wr), .o_full(l0_full), .o_ready(l0_ready));

    ofifo ofifo_inst(.clk(clk), .rst_n(rst_n), .out(ofifo_data), .rd(ofifo_rd),
        .in(mac_psums), .wr(mac_valid), .o_full(), .o_ready(), .o_valid());

    mac_array mac_array_inst(.clk(clk), .rst_n(rst_n), .out_s(mac_psums),
        .weight_reset(weight_reset), .valid(mac_valid), .in_w(l0_data), .in_n(256'b0), .inst_w(mac_inst));

// Datapath
    // general
    reg [3:0] k, k_nxt;

    // kernel loading
    localparam LOAD_START = col + 1;
    localparam LOAD_END = LOAD_START + col - 1;
    localparam KNL_LAST = LOAD_END + col + row - 1;
    reg [$clog2(KNL_LAST):0] knl_cycle, knl_cycle_nxt;
    
    wire [w_addr_bw-1:0] tile_base_addr = ((k * out_tiles + to) * in_tiles + ti) * col;
    assign o_w_addr = tile_base_addr + knl_cycle;

    always @(*) begin
    // default
        // config
        i_ch_nxt = i_ch_q;
        o_ch_nxt = o_ch_q;
        size_nxt = size_q;
        pool_en_nxt = pool_en_q;
        // kernel loading
        k_nxt = k;
        knl_cycle_nxt = 0;
        // tile control
        ti_nxt = ti;
        to_nxt = to;
        // weight
        {o_w_cen_n, o_w_wen_n} = 2'b11;
        // l0
        {l0_in, l0_rd, l0_wr} = 0;
        mac_inst = 0;
        wb_wen_n = 1;
        // act
        {o_act_cen_n, o_act_wen_n} = 2'b11;
        // mn
        {o_mn_cen_n, o_mn_wen_n} = 2'b11;

        case (state)
            S_IDLE: begin
                if (start) begin
                    {i_ch_nxt, o_ch_nxt, size_nxt, pool_en_nxt} = {cfg_i_ch, cfg_o_ch, cfg_size, cfg_pool_en}; // capture layer configuration
                    {ti_nxt, to_nxt} = 0; // initialize ti, to
                    knl_cycle_nxt = 0;
                    k_nxt = 0;
                end
            end

            S_KNL: begin
                knl_cycle_nxt = (knl_cycle < KNL_LAST) ? knl_cycle + 1 : knl_cycle;
                if (knl_cycle < (LOAD_START - 1)) begin
                    // read sram_w
                    o_w_cen_n = 0;
                end
                if ((knl_cycle > 0) && (knl_cycle < LOAD_START)) begin
                    // write l0
                    l0_wr = {row{1'b1}};
                    l0_in = i_w_rdata;
                end
                if ((knl_cycle >= LOAD_START) && (knl_cycle <= LOAD_END)) begin
                    // load to array
                    l0_rd = 1'b1;
                    mac_inst = 2'b01;
                end
            end

            S_EVAL: begin
            // load activation
                // read sram_act
                // deal with padding
            // mac instruction

            //  wb_ctrl
            end

            S_SFU: begin

            end
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            done <= 0;
            {i_ch_q, o_ch_q, size_q, pool_en_q} <= 0;
            {ti, to, writeback_addr} <= 0;
            first_pass <= 1;
            k <= 0;
            knl_cycle <= 0;
        end else begin
            done <= 0;
            // config
            i_ch_q <= i_ch_nxt;
            o_ch_q <= o_ch_nxt;
            size_q <= size_nxt;
            pool_en_q <= pool_en_nxt;

            // kernel loading
            k <= k_nxt;
            knl_cycle <= knl_cycle_nxt;

            // tile control
            ti <= ti_nxt;
            to <= to_nxt;
            
        end
    end

// FSM
    wire knl_done = (knl_cycle == KNL_LAST);
    wire eval_done = `TBC;
    wire sfu_done = `TBC;
    wire last_tile = (k  == 4'd8) && (to == out_tiles - 1'b1) && (ti == in_tiles  - 1'b1);

    always @(*) begin
        state_nxt = state;
        case (state)
            S_IDLE: if (start)     state_nxt = S_KNL;
            S_KNL:  if (knl_done)  state_nxt = S_EVAL;
            S_EVAL: if (eval_done) state_nxt = last_tile ? S_SFU : S_KNL;
            S_SFU:  if (sfu_done)  state_nxt = S_IDLE;
            default: state_nxt = S_IDLE;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= S_IDLE;
        else
            state <= state_nxt;
    end

endmodule