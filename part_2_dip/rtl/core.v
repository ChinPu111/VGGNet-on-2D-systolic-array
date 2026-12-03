module core (clk, reset, inst, D_xmem, ofifo_valid, sfp_out);
  parameter bw = 4;
  parameter psum_bw = 16;   // PE / OFIFO / pmem
  parameter acc_bw = 20;    // Part 2: SFU / Y bank
  parameter col = 8;
  parameter row = 8;

  input clk;
  input reset;
  input [37:0] inst;   // [37:34] Part 2, 0 = vanilla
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

  // Part 2
  wire act_signed = inst[34];  // PE: signed activation (dX)
  wire sfu_shift4 = inst[35];  // SFU: add psum << 4 (X0 high nibble)
  wire y0_sel     = inst[36];  // access Y bank instead of pmem
  wire sfu_clr    = inst[37];  // SFU: clear (with acc: load)

  wire [row*bw-1:0] xmem_Q;
  wire [col*psum_bw-1:0] pmem_D;
  wire [col*psum_bw-1:0] pmem_Q;
  wire [col*acc_bw-1:0] y0_Q;
  wire [col*acc_bw-1:0] sfp_raw;
  wire [col*acc_bw-1:0] sfp_in;
  wire [col*acc_bw-1:0] pmem_Q_ext;

  // SFU input: bank read on the previous cycle
  reg sfp_src_y0;
  always @(posedge clk) begin
    if (reset)
      sfp_src_y0 <= 1'b0;
    else if (!CEN_pmem && WEN_pmem)
      sfp_src_y0 <= y0_sel;
  end
  // sign-extend pmem lanes to acc_bw
  genvar g;
  generate
    for (g = 0; g < col; g = g + 1) begin : g_sext
      assign pmem_Q_ext[g*acc_bw +: acc_bw] =
        {{(acc_bw-psum_bw){pmem_Q[g*psum_bw + psum_bw-1]}}, pmem_Q[g*psum_bw +: psum_bw]};
    end
  endgenerate
  assign sfp_in = sfp_src_y0 ? y0_Q : pmem_Q_ext;

  corelet #(.bw(bw), .psum_bw(psum_bw), .acc_bw(acc_bw), .col(col), .row(row)) corelet_inst(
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
    .sfp_in(sfp_in),
    .sfp_out(sfp_out),
    .sfu_clr(sfu_clr),
    .sfu_shift4(sfu_shift4),
    .sfp_raw(sfp_raw),
    .act_signed(act_signed)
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
    .CEN(CEN_pmem | y0_sel),
    .WEN(WEN_pmem),
    .A(A_pmem)
  );

  // Part 2: Y bank (raw SFU output), 8 x 20 bit
  sram_160b_w2048 y0mem_inst(
    .CLK(clk),
    .D(sfp_raw),
    .Q(y0_Q),
    .CEN(CEN_pmem | ~y0_sel),
    .WEN(WEN_pmem),
    .A(A_pmem)
  );
endmodule
