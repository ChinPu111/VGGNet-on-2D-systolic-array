module core (clk, reset, inst, D_xmem, ofifo_valid, sfp_out);
  parameter bw = 4;
  parameter psum_bw = 16;
  parameter col = 8;
  parameter row = 8;

  input clk;
  input reset;
  input [33:0] inst;
  input [row*bw-1:0] D_xmem;
  output ofifo_valid;
  output [col*psum_bw-1:0] sfp_out;

  wire acc = inst[33];
  wire CEN_pmem = inst[32];
  wire WEN_pmem = inst[31];
  wire [10:0] A_pmem = inst[30:20];
  wire CEN_xmem = inst[19];
  wire WEN_xmem = inst[18];
  wire [10:0] A_xmem = inst[17:7];
  wire ofifo_rd = inst[6];
  wire l0_rd = inst[3];
  wire l0_wr = inst[2];
  wire [1:0] inst_w = inst[1:0];

  wire [row*bw-1:0] xmem_Q;
  wire [col*psum_bw-1:0] pmem_D;
  wire [col*psum_bw-1:0] pmem_Q;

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

  sram_32b_w2048 xmem_inst(
    .CLK(clk),
    .D(D_xmem),
    .Q(xmem_Q),
    .CEN(CEN_xmem),
    .WEN(WEN_xmem),
    .A(A_xmem)
  );

  sram_128b_w2048 pmem_inst(
    .CLK(clk),
    .D(pmem_D),
    .Q(pmem_Q),
    .CEN(CEN_pmem),
    .WEN(WEN_pmem),
    .A(A_pmem)
  );
endmodule