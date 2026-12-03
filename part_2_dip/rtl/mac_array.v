// Created by prof. Mingu Kang @VVIP Lab in UCSD ECE department
// Please do not spread this code without permission 
module mac_array (clk, reset, out_s, in_w, in_n, inst_w, valid);
  parameter bw = 4;
  parameter psum_bw = 16;
  parameter col = 8;
  parameter row = 8;

  input clk, reset;
  output [psum_bw*col-1:0] out_s;
  input [row*bw-1:0] in_w;
  input [2:0] inst_w;   // {signed, execute, load}
  input [psum_bw*col-1:0] in_n;
  output [col-1:0] valid;

  reg [3*row-1:0] inst_w_temp;
  wire [psum_bw*col*(row+1)-1:0] temp;
  wire [row*col-1:0] valid_temp;

  assign out_s = temp[psum_bw*col*9-1:psum_bw*col*8];
  assign temp[psum_bw*col*1-1:psum_bw*col*0] = in_n;
  assign valid = valid_temp[row*col-1:row*col-8];

  genvar i;
  generate
    for (i=1; i<row+1; i=i+1) begin : row_num
      mac_row mac_row_instance (
        .clk(clk),
        .reset(reset),
        .in_w(in_w[bw*i-1:bw*(i-1)]),
        .inst_w(inst_w_temp[3*i-1:3*(i-1)]),
        .in_n(temp[psum_bw*col*i-1:psum_bw*col*(i-1)]),
        .valid(valid_temp[col*i-1:col*(i-1)]),
        .out_s(temp[psum_bw*col*(i+1)-1:psum_bw*col*(i)]));
    end
  endgenerate

  always @(posedge clk) begin
    if (reset)
      inst_w_temp <= 0;
    else begin
      inst_w_temp <= {inst_w_temp[3*row-4:0], inst_w};
    end
  end
endmodule
