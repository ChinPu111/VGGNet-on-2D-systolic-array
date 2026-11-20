// Created by prof. Mingu Kang @VVIP Lab in UCSD ECE department
// Please do not spread this code without permission 
module mac_array (clk, rst_n, out_s, in_w, in_n, inst_w, valid, clear_weight);
  `include "param.vh"
  input clear_weight;

  input  clk, rst_n;
  output [psum_bw*col-1:0] out_s;
  input  [row*bw-1:0] in_w; // inst[1]:execute, inst[0]: kernel loading
  input  [1:0] inst_w;
  input  [psum_bw*col-1:0] in_n;
  output [col-1:0] valid;

  wire [psum_bw*col*(row+1)-1:0] psum_bus;
  wire [row*col-1:0] valid_bus;

  reg [2*row-1:0] inst_bus;

  genvar i;
  for (i=1; i < row+1 ; i=i+1) begin : row_num
      // Match the instruction pipeline: row i samples its lane i clocks later.
      reg [bw*i-1:0] west_delay;
      always @(posedge clk)
        west_delay <= (west_delay << bw) | in_w[bw*(i-1) +: bw];

      mac_row #(.bw(bw), .psum_bw(psum_bw), .col(col)) mac_row_instance (
        .clk(clk),
        .clear_weight(clear_weight),
        .reset(!rst_n),
        .out_s(psum_bus[psum_bw*col*(i) +:psum_bw*col]),
        .in_n(psum_bus[psum_bw*col*(i-1) +:psum_bw*col]), // previous stage psum
        .in_w(west_delay[bw*(i-1) +: bw]),
        .inst_w(inst_bus[2*(i-1) +:2]),
        .valid(valid_bus[col*(i-1) +:col]) 
      );
  end

  assign out_s = psum_bus[psum_bw*col*row +:psum_bw*col]; // last row
  assign psum_bus[0 +: psum_bw*col] = in_n; // first row

  assign valid = valid_bus[col*(row-1) +:col];

  // inst_w flows to row0 to row7
  always @ (posedge clk or negedge rst_n) begin
    if (!rst_n) inst_bus <= 0;
    else inst_bus <= (inst_bus << 2) | inst_w;
  end

endmodule
