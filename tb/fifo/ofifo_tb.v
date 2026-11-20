module ofifo_tb;
  initial begin
    $dumpfile("tb/fifo/ofifo_tb.vcd");
    $dumpvars(0, ofifo_tb);
  end

  `include "param.vh"

  localparam [col-1:0] ALL = {col{1'b1}};
  reg clk = 0;
  reg rst_n = 0;
  reg rd = 0;
  reg [col-1:0] wr = 0;
  reg [psum_line_bw-1:0] in = 0;
  wire [psum_line_bw-1:0] out;
  wire full, ready, valid;

  ofifo dut (.clk(clk), .rst_n(rst_n), .in(in), .out(out), .rd(rd),
             .wr(wr), .o_full(full), .o_ready(ready), .o_valid(valid));
  always #5 clk = ~clk;

  function [psum_line_bw-1:0] word(input integer tag);
    integer lane;
    for (lane = 0; lane < col; lane = lane + 1)
      word[lane*psum_bw +: psum_bw] = 32'ha5000000 + tag*col + lane;
  endfunction

  task step(input [col-1:0] mask, input pop, input integer tag);
    begin
      @(negedge clk);
      wr = mask;
      rd = pop;
      in = word(tag);
      @(posedge clk);
      #1;
    end
  endtask

  task check_head(input expect_full, input expect_valid, input integer tag);
    begin
      if ({full, ready, valid} !== {expect_full, !expect_full, expect_valid})
        $fatal(1, "t=%0t full/ready/valid=%b%b%b expected %b%b%b",
               $time, full, ready, valid, expect_full, !expect_full, expect_valid);
      if (expect_valid && out !== word(tag))
        $fatal(1, "t=%0t head=%h expected=%h", $time, out, word(tag));
    end
  endtask

  integer n;
  initial begin
    step(0, 0, 0);
    check_head(0, 0, 0);
    rst_n = 1;

    // Fill column zero while reads are requested against an incomplete word.
    for (n = 0; n < col; n = n + 1) begin
      step(1, 1, n);
      check_head(n == col-1, 0, 0);
    end
    step(1, 0, 99); // Overflow attempt must preserve the oldest entry.
    for (n = 0; n < col; n = n + 1) begin
      step(ALL ^ 1, 0, n);
      check_head(1, 1, 0);
    end
    for (n = 0; n < col; n = n + 1) begin
      check_head(n == 0, 1, n);
      step(0, 1, 0);
    end
    check_head(0, 0, 0);

    // Stream one complete word per clock across multiple pointer wraps.
    step(ALL, 1, 10);
    for (n = 11; n <= 34; n = n + 1) begin
      check_head(0, 1, n-1);
      step(ALL, 1, n);
    end
    check_head(0, 1, 34);
    rst_n = 0;
    step(ALL, 1, 99);
    check_head(0, 0, 0);
    rst_n = 1;
    step(ALL, 0, 35);
    check_head(0, 1, 35);
    $display("PASS ofifo_tb");
    $finish;
  end
endmodule
