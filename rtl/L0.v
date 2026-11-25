module l0 (clk, in, out, rd, wr, o_full, rst_n, o_ready, o_valid);
  `include "param.vh"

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

  assign o_full = |full;
  assign o_ready = ~|empty;

  genvar i;
  generate
    for (i=0; i<row; i=i+1) begin : row_num
      fifo #(.DATA_WIDTH(bw), .DEPTH(l0_depth)) l0_inst (
        .clk(clk),
        .rst_n(rst_n),
        .rd(rd_en[i]),
        .wr(wr[i]),
        .o_empty(empty[i]),
        .o_full(full[i]),
        .in(in[i*bw +: bw]),
        .out(out[i*bw +: bw]));
    end
  endgenerate

  always @(posedge clk) begin
    if (!rst_n)
      rd_en <= 0;
    else
      rd_en <= {rd_en[row-2:0], rd};
  end

endmodule