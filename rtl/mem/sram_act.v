module sram_act (clk, D, Q, CEN, WEN, A, rst_n);
  `include "param.vh"
  input  clk;
  input  rst_n;
  input  WEN;
  input  CEN;
  input  [act_line_bw-1:0] D;
  input  [act_addr_bw-1:0] A;
  output [act_line_bw-1:0] Q;

  reg [act_line_bw-1:0] mem [act_depth-1:0];
  reg [act_addr_bw-1:0] add_q;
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
