// Created by prof. Mingu Kang @VVIP Lab in UCSD ECE department
// Please do not spread this code without permission 
module L0 (clk, in, out, rd, wr, o_full, rst_n, o_ready, o_valid);
  `include "param.vh"
  input  clk;
  input  [col-1:0] wr;
  input  rd;
  input  rst_n;
  input  [w_line_bw-1:0] in;
  output [w_line_bw-1:0] out;
  output o_full;
  output o_ready;
  output o_valid;

  wire [col-1:0] empty;
  wire [col-1:0] full;
  wire rd_en;
  
  genvar i;

  assign o_ready = !o_full;
  assign o_full  = |full;
  assign o_valid = ~|empty;
  assign rd_en = rd && o_valid;

  reg [row-1:0] rd_en

  always @(posedge clk) begin
    if (reset)
      rd_en <= 0;
    else
      rd_en <= {rd_en[row-2:0], rd}

  genvar i;
  generate
    for (i=0; i<col ; i=i+1) begin : col_num
      fifo_depth8 #(.bw(bw)) fifo_instance (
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