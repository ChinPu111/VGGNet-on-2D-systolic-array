// Created by prof. Mingu Kang @VVIP Lab in UCSD ECE department
// Please do not spread this code without permission 
module l0 (clk, in, out, rd, wr, o_full, rst_n, o_ready, o_valid);
  `include "param.vh"
  input  clk;
  input  [row-1:0] wr;
  input  rd;
  input  rst_n;
  input  [w_line_bw-1:0] in;
  output [w_line_bw-1:0] out;
  output o_full;
  output o_ready;
  output o_valid;

  wire [row-1:0] empty;
  wire [row-1:0] full;
  wire rd_en;
  
  genvar i;

  // A packed SRAM word can be written when every row has space.
  assign o_ready = !o_full;
  assign o_full  = |full;
  assign o_valid = ~|empty;
  assign rd_en = rd && o_valid;

  // Each selected row enqueues independently. A read consumes one complete word.
  for (i=0; i<row; i=i+1) begin : row_num
    fifo_depth8 #(.lrf_depth(col), .bw(bw)) fifo_instance (
        .rd_clk(clk),
        .wr_clk(clk),
        .rd(rd_en),
        .wr(wr[i] && !full[i]),
        .o_empty(empty[i]),
        .o_full(full[i]),
        .in(in[i*bw +: bw]),
        .out(out[i*bw +: bw]),
        .rst_n(rst_n));
  end
endmodule
