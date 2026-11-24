module L0 (clk, in, out, rd, wr, o_full, rst_n, o_ready, o_valid);
  parameter row = 8;
  parameter col = 8;
  parameter bw = 4;

  input clk;
  input [col-1:0] wr;
  input rd;
  input rst_n;
  input [row*bw-1:0] in;
  output [row*bw-1:0] out;
  output o_full;
  output o_ready;
  output o_valid;

  wire [col-1:0] empty;
  wire [col-1:0] full;
  reg [row-1:0] rd_en;

  assign o_ready = !o_full;
  assign o_full = |full;
  assign o_valid = ~|empty;

  always @(posedge clk) begin
    if (!rst_n)
      rd_en <= 0;
    else
      rd_en <= {rd_en[row-2:0], rd};
  end

  genvar i;
  generate
    for (i=0; i<col; i=i+1) begin : col_num
      fifo_depth64 fifo_instance (
        .rd_clk(clk),
        .wr_clk(clk),
        .rd(rd_en[i]),
        .wr(wr[i] && !full[i]),
        .o_empty(empty[i]),
        .o_full(full[i]),
        .in(in[i*bw +: bw]),
        .out(out[i*bw +: bw]),
        .rst_n(rst_n));
    end
  endgenerate
endmodule