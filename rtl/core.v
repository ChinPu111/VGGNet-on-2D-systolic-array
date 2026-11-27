module core (clk, rst_n, start, done, cfg_i_ch, cfg_o_ch, cfg_size, cfg_pool_en);
    `include "param.vh"
    input clk;
    input rst_n;
    
    // tb control
    input start;
    output done;

    // layer config
    input [2:0] cfg_i_ch;
    input [2:0] cfg_o_ch;
    input [cfg_size_bw-1:0] cfg_size;
    input cfg_pool_en;

    wire [act_line_bw-1:0] act_rdata, act_wdata;
    wire [act_addr_bw-1:0] act_addr;
    wire act_cen_n, act_wen_n;

    wire [w_line_bw-1:0] w_rdata, w_wdata;
    wire [w_addr_bw-1:0] w_addr;
    wire w_cen_n, w_wen_n;

    wire [mn_line_bw-1:0] mn_rdata, mn_wdata;
    wire [mn_addr_bw-1:0] mn_addr;
    wire mn_cen_n, mn_wen_n;

    wire [psum_line_bw-1:0] a_rdata, a_wdata;
    wire [psum_addr_bw-1:0] a_addr;
    wire a_cen_n, a_wen_n;

    wire [psum_line_bw-1:0] b_rdata, b_wdata;
    wire [psum_addr_bw-1:0] b_addr;
    wire b_cen_n, b_wen_n;

    corelet corelet_inst(
        .clk(clk), .rst_n(rst_n), .start(start), .done(done),
        .cfg_i_ch(cfg_i_ch), .cfg_o_ch(cfg_o_ch),
        .cfg_size(cfg_size), .cfg_pool_en(cfg_pool_en),
        .i_act_rdata(act_rdata), .o_act_wdata(act_wdata), .o_act_addr(act_addr),
        .o_act_cen_n(act_cen_n), .o_act_wen_n(act_wen_n),
        .i_w_rdata(w_rdata), .o_w_wdata(w_wdata), .o_w_addr(w_addr),
        .o_w_cen_n(w_cen_n), .o_w_wen_n(w_wen_n),
        .i_mn_rdata(mn_rdata), .o_mn_wdata(mn_wdata), .o_mn_addr(mn_addr),
        .o_mn_cen_n(mn_cen_n), .o_mn_wen_n(mn_wen_n),
        .i_a_rdata(a_rdata), .o_a_wdata(a_wdata), .o_a_addr(a_addr),
        .o_a_cen_n(a_cen_n), .o_a_wen_n(a_wen_n),
        .i_b_rdata(b_rdata), .o_b_wdata(b_wdata), .o_b_addr(b_addr),
        .o_b_cen_n(b_cen_n), .o_b_wen_n(b_wen_n)
    );

    sram_act sram_act_inst(
        .clk(clk), .rst_n(rst_n), .D(act_wdata), .Q(act_rdata),
        .CEN(act_cen_n), .WEN(act_wen_n), .A(act_addr)
    );

    sram_w sram_w_inst(
        .clk(clk), .rst_n(rst_n), .D(w_wdata), .Q(w_rdata),
        .CEN(w_cen_n), .WEN(w_wen_n), .A(w_addr)
    );

    sram_mn sram_mn_inst(
        .clk(clk), .rst_n(rst_n), .D(mn_wdata), .Q(mn_rdata),
        .CEN(mn_cen_n), .WEN(mn_wen_n), .A(mn_addr)
    );

    sram_psum_a sram_psum_a_inst(
        .clk(clk), .rst_n(rst_n), .D(a_wdata), .Q(a_rdata),
        .CEN(a_cen_n), .WEN(a_wen_n), .A(a_addr)
    );

    sram_psum_b sram_psum_b_inst(
        .clk(clk), .rst_n(rst_n), .D(b_wdata), .Q(b_rdata),
        .CEN(b_cen_n), .WEN(b_wen_n), .A(b_addr)
    );
endmodule
