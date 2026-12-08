module sram_mn (clk, D, Q, CEN, WEN, A, rst_n);
  `include "param.vh"
  input  clk;
  input  rst_n;
  input  WEN;
  input  CEN;
  input  [mn_line_bw-1:0] D; // write data
  input  [mn_addr_bw-1:0] A; // address
  output [mn_line_bw-1:0] Q; // output

  reg [mn_line_bw-1:0] mem [mn_depth-1:0];
  reg [mn_addr_bw-1:0] add_q;
  assign Q = mem[add_q];

  always @ (posedge clk or negedge rst_n) begin
      if (!rst_n)begin
         add_q <= 0;
      end else begin
         if (!CEN && WEN) // read 
            add_q <= A;
         if (!CEN && !WEN) // write
            mem[A] <= D; 
      end
  end
endmodule
