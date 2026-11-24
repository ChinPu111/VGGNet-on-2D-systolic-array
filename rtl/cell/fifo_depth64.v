module fifo_depth64 (rd_clk, wr_clk, in, out, rd, wr, o_full, o_empty, rst_n);
  parameter bw = 4;

  input rd_clk, wr_clk, rd, wr, rst_n;
  output o_full, o_empty;
  input [bw-1:0] in;
  output [bw-1:0] out;

  reg [6:0] rd_ptr, wr_ptr;
  reg [bw-1:0] mem [0:63];

  assign o_empty = (wr_ptr == rd_ptr);
  assign o_full = (wr_ptr[5:0] == rd_ptr[5:0]) && (wr_ptr[6] != rd_ptr[6]);
  assign out = mem[rd_ptr[5:0]];

  always @(posedge rd_clk) begin
    if (!rst_n)
      rd_ptr <= 0;
    else if (rd && !o_empty)
      rd_ptr <= rd_ptr + 1;
  end

  always @(posedge wr_clk) begin
    if (!rst_n)
      wr_ptr <= 0;
    else if (wr && !o_full) begin
      mem[wr_ptr[5:0]] <= in;
      wr_ptr <= wr_ptr + 1;
    end
  end
endmodule