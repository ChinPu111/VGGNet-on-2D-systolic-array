module sram_ctrl(
    input clk;
    input rst_n;
    // psum
    input [psum_bw*col-1 : 0] psum_a;
    input [psum_bw*col-1 : 0] psum_b;

    output [psum_addr_bw-1 : 0] addr_a;
    output [psum_addr_bw-1 : 0] addr_b;
    
    output [w_addr_bw-1 : 0] addr_w;

    input [psum_bw*col-1 : 0] psum_fifo;

    output [psum_bw*col-1 : 0] psum;
);
    // record which mem psum is in
    localparam mem_a = 0;
    localparam mem_b = 1;
    reg target_mem;

    always @(*)begin

    end

    always @(posedge clk or negedge rst_n)begin
        if (!rst_n)begin
            target_mem = 0;
        end else begin

        end
    end
endmodule