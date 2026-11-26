// tile control + submodule control
module corelet (
  clk, reset, l0_wr, l0_rd, ofifo_rd, inst_w, acc,
  l0_in, ofifo_valid, ofifo_out, sfp_in, sfp_out
);
  parameter bw = 4;
  parameter psum_bw = 16;
  parameter col = 8;
  parameter row = 8;

  input clk;
  input reset;
  input l0_wr;
  input l0_rd;
  input ofifo_rd;
  input [1:0] inst_w;
  input acc;
  input [row*bw-1:0] l0_in;
  output ofifo_valid;
  output [col*psum_bw-1:0] ofifo_out;
  input [col*psum_bw-1:0] sfp_in;
  output [col*psum_bw-1:0] sfp_out;

  wire [row*bw-1:0] l0_out;
  wire l0_full, l0_ready, l0_valid;
  wire [col*psum_bw-1:0] mac_out_s;
  wire [col-1:0] mac_valid;
  wire ofifo_full, ofifo_ready;

  L0 L0_inst(
    .clk(clk),
    .rst_n(~reset),
    .in(l0_in),
    .out(l0_out),
    .rd(l0_rd),
    .wr({col{l0_wr}}),
    .o_full(l0_full),
    .o_ready(l0_ready),
    .o_valid(l0_valid)
  );

  ofifo ofifo_inst(
    .clk(clk),
    .rst_n(~reset),
    .in(mac_out_s),
    .out(ofifo_out),
    .rd(ofifo_rd),
    .wr(mac_valid),
    .o_full(ofifo_full),
    .o_ready(ofifo_ready),
    .o_valid(ofifo_valid)
  );

  mac_array mac_array_inst(
    .clk(clk),
    .reset(reset),
    .in_w(l0_out),
    .in_n({(col*psum_bw){1'b0}}),
    .inst_w(inst_w),
    .out_s(mac_out_s),
    .valid(mac_valid)
  );

  sfp sfp_inst(
    .clk(clk),
    .reset(reset),
    .acc(acc),
    .in_data(sfp_in),
    .out_data(sfp_out)
  );
endmodule
