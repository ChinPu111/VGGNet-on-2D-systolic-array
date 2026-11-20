// Created by prof. Mingu Kang @VVIP Lab in UCSD ECE department
// Please do not spread this code without permission 
module fifo_depth8 (rd_clk, wr_clk, in, out, rd, wr, o_full, o_empty, rst_n);

  parameter bw = 4;
  parameter lrf_depth = 8;

  input  rd_clk;
  input  wr_clk;
  input  rd;
  input  wr;
  input  rst_n;
  output o_full;
  output o_empty;
  input  [bw-1:0] in;
  output [bw-1:0] out;

  localparam addr_bits = $clog2(lrf_depth);
  reg [addr_bits:0] rd_ptr, wr_ptr;
  reg [bw-1:0] mem [0:lrf_depth-1];
  assign o_empty = rd_ptr == wr_ptr;
  assign o_full = (wr_ptr ^ rd_ptr) == lrf_depth;
  assign out = mem[rd_ptr[addr_bits-1:0]];
  always @(posedge rd_clk or negedge rst_n)
    if (!rst_n) rd_ptr <= 0;
    else if (rd && !o_empty) rd_ptr <= rd_ptr + 1'b1;
  always @(posedge wr_clk or negedge rst_n)
    if (!rst_n) wr_ptr <= 0;
    else if (wr && !o_full) begin
      mem[wr_ptr[addr_bits-1:0]] <= in;
      wr_ptr <= wr_ptr + 1'b1;
    end
endmodule
