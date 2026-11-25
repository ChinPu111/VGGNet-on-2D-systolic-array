`timescale 1ns/1ps
module wb_ctrl_tb;
reg clk=0,rst_n=0,target_mem=0,i_wen_n=1,i_first_pass=1;
reg [psum_addr_bw-1:0] i_psum_addr=3;
reg [col-1:0] wr=0;
reg [psum_line_bw-1:0] din=0;
wire [psum_line_bw-1:0] i_ofifo_data,i_a_rdata,i_b_rdata,o_a_wdata,o_b_wdata;
wire [psum_addr_bw-1:0] o_a_addr,o_b_addr;
wire o_a_cen_n,o_a_wen_n,o_b_cen_n,o_b_wen_n,o_ofifo_rd,valid;
always #5 clk=~clk;
wb_ctrl dut(.*);
ofifo f(.clk(clk),.rst_n(rst_n),.wr(wr),.rd(o_ofifo_rd),.in(din),.out(i_ofifo_data),.o_valid(valid),.o_ready(),.o_full());
sram_psum_a a(clk,o_a_wdata,i_a_rdata,o_a_cen_n,o_a_wen_n,o_a_addr);
sram_psum_b b(clk,o_b_wdata,i_b_rdata,o_b_cen_n,o_b_wen_n,o_b_addr);
// These SRAM models declare reset internally rather than as a port.
initial begin
    force a.rst_n = rst_n;
    force b.rst_n = rst_n;
end

wire [psum_line_bw-1:0] stored_a3 = a.mem[3], stored_b3 = b.mem[3];
wire [psum_line_bw-1:0] stored_a5 = a.mem[5], stored_b5 = b.mem[5];

task automatic writeback(input bit bank, first_pass,
                        input int address, operand_base, expected_base, expected_step);
    reg [psum_line_bw-1:0] expected;
    for (int lane = 0; lane < col; lane++) begin
        din[lane*psum_bw +: psum_bw] = operand_base + lane;
        expected[lane*psum_bw +: psum_bw] = expected_base + expected_step * lane;
    end
    wr = '1;
    @(negedge clk);
    wr = 0;
    if (valid !== 1) $fatal(1, "Missing FIFO vector");
    target_mem = bank;
    i_first_pass = first_pass;
    i_psum_addr = address;
    i_wen_n = 0;
    @(negedge clk);
    i_wen_n = 1;
    @(negedge clk);
    if ((bank ? b.mem[address] : a.mem[address]) !== expected)
        $fatal(1, "Writeback failed at bank %d address %d", bank, address);
    @(negedge clk); // Allow the registered FIFO read enable to propagate.
    if (valid !== 0 || o_ofifo_rd !== 0)
        $fatal(1, "After writeback: FIFO valid=%b idle read=%b", valid, o_ofifo_rd);
endtask

initial begin
    $dumpfile("wb_ctrl_tb.vcd");
    $dumpvars(0, wb_ctrl_tb);
    @(negedge clk);
    rst_n = 1;
    writeback(0, 1, 3, 100, 100, 1);
    writeback(1, 1, 5, -40, -40, 1);
    writeback(1, 0, 3, 7, 107, 2);
    writeback(0, 0, 5, -3, -43, 2);
    $display("PASS first-pass writes and accumulation in both directions");
    $finish;
end
endmodule
