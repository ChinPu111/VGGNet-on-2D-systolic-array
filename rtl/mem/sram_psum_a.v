module sram_psum_a (clk, D, Q, CEN, WEN, A);
  input  clk;
  input  rst_n;
  input  WEN;
  input  CEN;
  input  [psum_line_bw-1:0] D; // write data
  input  [psum_addr_bw-1:0] A; // address
  output [psum_line_bw-1:0] Q; // output

  reg [psum_line_bw-1:0] mem [psum_depth-1:0];
  reg [psum_addr_bw-1:0] add_q;
  assign Q = mem[add_q];

  integer i;

  always @ (posedge clk or negedge rst_n) begin
      if (!rst_n)begin
         add_q <= 0;
         for (i = 0; i < psum_depth; i = i + 1) begin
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
