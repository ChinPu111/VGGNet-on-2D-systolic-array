// tile control + submodule control
module corelet(clk, rst_n, start, done, cfg_i_ch, cfg_o_ch, cfg_size, cfg_pool_en,
    i_act_rdata, o_act_wdata, o_act_addr, o_act_cen_n, o_act_wen_n,
    i_w_rdata, o_w_wdata, o_w_addr, o_w_cen_n, o_w_wen_n,
    i_mn_rdata, o_mn_wdata, o_mn_addr, o_mn_cen_n, o_mn_wen_n,
    i_a_rdata, o_a_wdata, o_a_addr, o_a_cen_n, o_a_wen_n,
    i_b_rdata, o_b_wdata, o_b_addr, o_b_cen_n, o_b_wen_n
);
    `include "param.vh"
    input clk;
    input rst_n;

    input start;
    output reg done;
    
    // config
    input [2:0] cfg_i_ch, cfg_o_ch;
    input [10:0] cfg_size;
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
    
    // state
    localparam S_IDLE=0, S_KNL=1, S_EVAL=2, S_SFU=3;
    reg [1:0] state, state_nxt;

    // config
    reg [2:0] i_ch_q, i_ch_nxt, o_ch_q, o_ch_nxt;
    reg [10:0] size_q, size_nxt;
    reg pool_en_q, pool_en_nxt;
    reg [$clog2(512/row)-1:0] input_tile, input_tile_nxt; 
    reg [$clog2(512/col)-1:0] output_tile, output_tile_nxt; // maximum o_ch / col

    // Weight SRAM
    reg [w_addr_bw-1:0] kernel_addr, kernel_addr_nxt;

    // wb_ctrl
    reg first_pass, first_pass_nxt, wb_wen_n;
    reg [psum_addr_bw-1:0] writeback_addr, writeback_addr_nxt;
    wire ofifo_rd;

    // l0
    reg l0_rd;
    reg [col-1:0] l0_wr;
    wire [row*bw-1:0] l0_data;

    // mac_array
    reg [1:0] mac_inst;
    wire weight_reset;
    wire [psum_line_bw-1:0] mac_psums;
    wire [col-1:0] mac_valid;

    // ofifo
    wire [psum_line_bw-1:0] ofifo_data;

    assign o_w_addr = kernel_addr;
    assign weight_reset = (state != S_KNL) && (state_nxt == S_KNL);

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
        .in(), .rd(l0_rd), .wr(l0_wr), .o_full(), .o_ready(), .o_valid());

    ofifo ofifo_inst(.clk(clk), .rst_n(rst_n), .out(ofifo_data), .rd(ofifo_rd),
        .in(mac_psums), .wr(mac_valid), .o_full(), .o_ready(), .o_valid());

    mac_array mac_array_inst(.clk(clk), .rst_n(rst_n), .out_s(mac_psums),
        .weight_reset(weight_reset), .valid(mac_valid), .in_w(l0_data), .in_n(), .inst_w(mac_inst));

    // state control
    always @(*) begin
        case (state)
            S_IDLE: state_nxt = start ? S_KNL : S_IDLE;
            S_KNL: state_nxt = knl_done ? S_EVAL : S_KNL;
            default: state_nxt = state;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= S_IDLE;
        else
            state <= state_nxt;
    end

    // Datapath control
    always @(*) begin
        i_ch_nxt = i_ch_q;
        o_ch_nxt = o_ch_q;
        size_nxt = size_q;
        pool_en_nxt = pool_en_q;
        input_tile_nxt = input_tile;
        output_tile_nxt = output_tile;
        kernel_addr_nxt = kernel_addr;
        writeback_addr_nxt = writeback_addr;
        first_pass_nxt = first_pass;
        l0_rd = 0;
        l0_wr = 0;
        mac_inst = 0;
        wb_wen_n = 1;
        {o_act_cen_n, o_act_wen_n} = 2'b11;
        {o_w_cen_n, o_w_wen_n} = 2'b11;
        {o_mn_cen_n, o_mn_wen_n} = 2'b11;

        case (state)
            S_IDLE: begin
                if (start) begin
                    {i_ch_nxt, o_ch_nxt, size_nxt, pool_en_nxt} =
                        {cfg_i_ch, cfg_o_ch, cfg_size, cfg_pool_en};
                    {input_tile_nxt, output_tile_nxt, kernel_addr_nxt, writeback_addr_nxt} = 0;
                    first_pass_nxt = 1;
                end
            end
            
            S_KNL: begin

            end

            S_EVAL: begin
            // load activation

            // mac instruction

            //  wb_ctrl
            end

            S_SFU: begin

            end
            default: ;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            done <= 0;
            {i_ch_q, o_ch_q, size_q, pool_en_q} <= 0;
            {input_tile, output_tile, kernel_addr, writeback_addr} <= 0;
            first_pass <= 1;
        end else begin
            done <= 0;
            i_ch_q <= i_ch_nxt;
            o_ch_q <= o_ch_nxt;
            size_q <= size_nxt;
            pool_en_q <= pool_en_nxt;
            input_tile <= input_tile_nxt;
            output_tile <= output_tile_nxt;
            kernel_addr <= kernel_addr_nxt;
            writeback_addr <= writeback_addr_nxt;
            first_pass <= first_pass_nxt;
        end
    end
endmodule
