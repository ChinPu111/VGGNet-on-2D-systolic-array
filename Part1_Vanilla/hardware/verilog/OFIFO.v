// Created by prof. Mingu Kang @VVIP Lab in UCSD ECE department
// Please do not spread this code without permission 
module ofifo (clk, in, out, rd, wr, o_full, rst_n, o_ready, o_valid);
  parameter col = 8;
  parameter psum_bw = 16;
  localparam psum_line_bw = psum_bw * col;

  input clk;
  input [col-1:0] wr;
  input rd;
  input rst_n;
  input [psum_line_bw-1:0] in;
  output [psum_line_bw-1:0] out;
  output o_full;
  output o_ready;
  output o_valid;

  wire [col-1:0] empty;
  wire [col-1:0] full;
  wire rd_en;

  assign o_ready = !o_full;
  assign o_full = |full;
  assign o_valid = ~|empty;
  assign rd_en = rd && o_valid;

  genvar i;
  generate
    for (i=0; i<col; i=i+1) begin : col_num
      fifo_depth64 #(.bw(psum_bw)) fifo_instance (
        .rd_clk(clk),
        .wr_clk(clk),
        .rd(rd_en),
        .wr(wr[i] && !full[i]),
        .o_empty(empty[i]),
        .o_full(full[i]),
        .in(in[i*psum_bw +: psum_bw]),
        .out(out[i*psum_bw +: psum_bw]),
        .rst_n(rst_n));
    end
  endgenerate
endmodule