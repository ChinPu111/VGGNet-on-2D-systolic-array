module sram_psum_b (clk, D, Q, CEN, WEN, A);
  input  clk;
  input  rst_n;
  input  WEN;
  input  CEN;
  input  [31:0] D;
  input  [10:0] A;
  output [31:0] Q;

  reg [psum_line_bw-1:0] mem [psum_num-1:0];
  reg [psum_addr_bw-1:0] add_q;
  assign Q = mem[add_q];

  integer i;

  always @ (posedge clk or negedge rst_n) begin
      if (!rst_n)begin
         add_q <= 0;
         for (i = 0; i < psum_num; i = i + 1) begin
            mem[i] <= 0;
        end
      end else begin
         if (!CEN && WEN) // read 
            add_q <= A;
         if (!CEN && !WEN) // write
            mem[A] <= D; 
      end
  end
endmodule
