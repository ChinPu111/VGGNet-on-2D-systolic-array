module core (
    input clk,
    input rst_n,
    
    // tb control
    input start,
    output done,

    // layer config
    input [2:0] cfg_in_ch, // 8, 64, 128, 256, 512, 3
    input [2:0] cfg_on_ch, // 8, 64, 128, 256, 512
    input [5:0] cfg_width,
    input cfg_pool_en
);
    corelet corelet_inst(
        .clk(clk),
        .reset(reset),
        .l0_wr(l0_wr),
        .l0_rd(l0_rd),
        .ofifo_rd(ofifo_rd),
        .inst_w(inst_w),
        .acc(acc),
        .l0_in(xmem_Q),
        .ofifo_valid(ofifo_valid),
        .ofifo_out(pmem_D),
        .sfp_in(pmem_Q),
        .sfp_out(sfp_out)
    );
    
    sram_32b_w2048 xmem_inst (
        .CLK(clk),
        .D(D_xmem),
        .Q(xmem_Q),
        .CEN(CEN_xmem),
        .WEN(WEN_xmem),
        .A(A_xmem)
    );

    sram_128b_w2048 pmem_inst (
        .CLK(clk),
        .D(pmem_D),
        .Q(pmem_Q),
        .CEN(CEN_pmem),
        .WEN(WEN_pmem),
        .A(A_pmem)
    );
endmodule