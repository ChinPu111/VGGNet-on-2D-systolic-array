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
    input [cfg_size_bw-1:0] cfg_size;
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
    reg [2:0] i_ch, i_ch_nxt, o_ch, o_ch_nxt;
    reg [10:0] size, size_nxt;
    reg pool_en, pool_en_nxt;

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
    reg [3:0] k, k_nxt;
    wire [$clog2(512/col+1)-1:0] out_tiles = decode_channels(o_ch) / col;
    wire [$clog2(512/row+1)-1:0] in_tiles = decode_channels(i_ch) / row;
    wire last_tile = (k  == 4'd8) && (to == out_tiles - 1'b1) && (ti == in_tiles  - 1'b1);

    // S_KNL
    localparam W_READ_END       = col - 1; // W_READ_START = 0
    localparam LOAD_L0_START    = 1;
    localparam LOAD_L0_END      = LOAD_L0_START + col - 1;
    localparam KNL_LAST         = LOAD_L0_END + 1 + row + col - 1;

    reg [$clog2(KNL_LAST):0] knl_cycle, knl_cycle_nxt;
    wire knl_done = (knl_cycle == KNL_LAST);
    
    wire [w_addr_bw-1:0] tile_base_addr = ((k * out_tiles + to) * in_tiles + ti) * col;
    assign o_w_addr = tile_base_addr + knl_cycle;

    // S_EVAL
    localparam ACT_LOAD_START               = 1;
    localparam CALC_START                   = ACT_LOAD_START + 1;
    localparam WB_START                     = CALC_START + (row + col + 1) - 1;
    localparam EVAL_CYC_BW                  = $clog2(CALC_START + row + 1024 + 2*pad + col);
    wire [EVAL_CYC_BW - 1 : 0] ACT_READ_END = size - 1; // ACT_READ_START = 0
    wire [EVAL_CYC_BW-1:0] ACT_LOAD_END     = ACT_LOAD_START + size - 1;
    wire [EVAL_CYC_BW-1:0] CALC_END         = CALC_START + size - 1;
    wire [EVAL_CYC_BW-1:0] WB_END           = WB_START + size - 1;
    wire [EVAL_CYC_BW-1:0] EVAL_LAST        = WB_END + 1;

    reg [EVAL_CYC_BW - 1 : 0] eval_cycle, eval_cycle_nxt;
    wire eval_done = (eval_cycle == EVAL_LAST);

    // activation addressing
    function [2:0] width_shift;
        input [cfg_size_bw-1:0] size;
        case (size)
            11'd1024: width_shift = 5;  // 32 x 32
            11'd256:  width_shift = 4;  // 16 x 16
            11'd64:   width_shift = 3;  //  8 x 8
            11'd16:   width_shift = 2;  //  4 x 4
            11'd4:    width_shift = 1;  //  2 x 2
            default:  width_shift = 0;
        endcase
    endfunction
    wire [(cfg_size_bw-1)/2:0] width = 1'b1 <<< width_shift(size); 
    wire signed [(cfg_size_bw-1)/2:0] out_y = eval_cycle >> width_shift(size); // = eval_cycle / width
    wire signed [(cfg_size_bw-1)/2:0] out_x = eval_cycle % width;
    wire signed [(cfg_size_bw-1)/2:0] in_y = $signed(out_y) + $signed(k/3) - $signed(pad);
    wire signed [(cfg_size_bw-1)/2:0] in_x = $signed(out_x) + $signed(k%3) - $signed(pad);
    wire inbound = (in_x >= 0 && in_x <= width-1) && (in_y>=0 && in_y<=width-1);
    reg inbound_q;
    assign o_act_addr = (inbound) ? (ti*size + (in_y*width + in_x)) : 0;

    // S_SFU
    wire sfu_done = `TBC;

    // wb_ctrl
    reg [psum_addr_bw-1:0] writeback_addr;
    reg wb_wen_n;
    wire target_mem = ti[0] ^ (k[0] & in_tiles[0]);
    wire first_pass = (k == 0) && (ti == 0) ;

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
    wire weight_reset = (state != S_KNL) && (state_nxt == S_KNL);

    // ofifo
    wire [psum_line_bw-1:0] ofifo_data;
    wire ofifo_rd;

    // submodules
    wb_ctrl wb_ctrl_inst(.clk(clk), .rst_n(rst_n), .target_mem(target_mem),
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

// FSM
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

// Datapath
    always @(*) begin
    // default
        // config
        i_ch_nxt = i_ch;
        o_ch_nxt = o_ch;
        size_nxt = size;
        pool_en_nxt = pool_en;
        
        // tile control
        ti_nxt = ti;
        to_nxt = to;

        // kernel loading
        k_nxt = k;
        knl_cycle_nxt = 0;

        // evaluation
        eval_cycle_nxt = 0;
        writeback_addr = 0;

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
                    // capture layer configuration
                    i_ch_nxt    = cfg_i_ch;
                    o_ch_nxt    = cfg_o_ch;
                    size_nxt    = cfg_size;
                    pool_en_nxt = cfg_pool_en;
                    // initialize ti, to
                    {ti_nxt, to_nxt} = 0; 
                    knl_cycle_nxt = 0;
                    k_nxt = 0;
                end
            end

            S_KNL: begin
                knl_cycle_nxt = (knl_cycle < KNL_LAST) ? knl_cycle + 1 : knl_cycle;
                if (knl_cycle <= W_READ_END) begin
                    // read sram_w
                    o_w_cen_n = 0;
                end
                if ((knl_cycle >= LOAD_L0_START) && (knl_cycle <= LOAD_L0_END)) begin
                    // write l0 1 cycle after sram_w read
                    l0_wr = {row{1'b1}};
                    l0_in = i_w_rdata;
                end
                if ((knl_cycle >= (LOAD_L0_START + 1)) && (knl_cycle <= (LOAD_L0_END + 1))) begin
                    // load weight to array 1 cycle after l0 loaded
                    l0_rd    = 1'b1;
                    mac_inst = 2'b01;
                end
            end

            S_EVAL: begin
                eval_cycle_nxt = (eval_cycle < EVAL_LAST) ? eval_cycle + 1'b1 : eval_cycle;
            // load activation
                if (eval_cycle <= ACT_READ_END) begin
                    // read sram_act
                    if (inbound) o_act_cen_n = 0; 
                end
                
                if (eval_cycle >= ACT_LOAD_START && eval_cycle <= ACT_LOAD_END) begin
                    // write to l0
                    l0_wr = {row{1'b1}};
                    l0_in = (inbound_q) ? i_act_rdata : {row*bw{1'b0}}; // deal with padding
                end

                if (eval_cycle >= CALC_START && eval_cycle <= CALC_END) begin
                     // mac instruction
                    l0_rd = 1'b1;
                    mac_inst = 2'b10;
                end
                if (eval_cycle >= WB_START && eval_cycle <= WB_END) begin
                    //  wb_ctrl
                    writeback_addr = to * size + (eval_cycle - WB_START);
                    wb_wen_n = 0;
                end
                if (eval_done && !last_tile) begin
                    if (ti == in_tiles - 1'b1) begin
                        ti_nxt = 0;
                        if (to == out_tiles - 1'b1) begin
                            to_nxt = 0;
                            k_nxt = k + 1'b1;
                        end else begin
                            to_nxt = to + 1'b1;
                        end
                    end else begin
                        ti_nxt = ti + 1'b1;
                    end
                end
            end

            S_SFU: begin

            end
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            done <= 0;
            // config
            {i_ch, o_ch, size, pool_en} <= 0;

            // tile control
            ti <= 0;
            to <= 0;

            // S_KNL
            k <= 0;
            knl_cycle <= 0;

            // S_EVAL
            inbound_q <= 0;
            eval_cycle <= 0;
        end else begin
            // config
            i_ch <= i_ch_nxt;
            o_ch <= o_ch_nxt;
            size <= size_nxt;
            pool_en <= pool_en_nxt;

            // tile control
            ti <= ti_nxt;
            to <= to_nxt;
            
            // S_KNL
            k <= k_nxt;
            knl_cycle <= knl_cycle_nxt;

            // S_EVAL
            inbound_q <= inbound;
            eval_cycle <= eval_cycle_nxt;
        end
    end
endmodule