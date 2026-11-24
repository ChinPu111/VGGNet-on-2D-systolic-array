`define MEM_A 0
`define MEM_B 1
module psum_ctrl (
    clk, rst_n, target_mem, i_psum_addr, i_wen_n, i_first_pass,
    i_ofifo_data, o_ofifo_rd,
    i_a_rdata, o_a_wdata, o_a_addr, o_a_cen_n, o_a_wen_n,
    i_b_rdata, o_b_wdata, o_b_addr, o_b_cen_n, o_b_wen_n
);
    `include "param.vh"

    input clk;
    input rst_n;
// corelet control
    input target_mem;
    input [psum_addr_bw-1:0] i_psum_addr;
    input i_wen_n;
    input i_first_pass; // first psum_write

// ofifo
    input  [psum_line_bw-1:0] i_ofifo_data;
    output reg o_ofifo_rd;

// SRAM
    // psum_a
    input  [psum_line_bw-1:0] i_a_rdata;
    output reg [psum_line_bw-1:0] o_a_wdata;
    output reg [psum_addr_bw-1:0] o_a_addr;
    output reg o_a_cen_n;
    output reg o_a_wen_n;

    // psum_b
    input  [psum_line_bw-1:0] i_b_rdata;
    output reg [psum_line_bw-1:0] o_b_wdata;
    output reg [psum_addr_bw-1:0] o_b_addr;
    output reg o_b_cen_n;
    output reg o_b_wen_n;


    reg target_mem_q, first_pass_q, wen_n_q;
    reg [psum_addr_bw-1:0] psum_addr_q;


    reg [psum_line_bw-1:0] ofifo_data_q;
    integer i;
    always @(*)begin
        //default
        o_a_wen_n = 1;
        o_a_cen_n = 1;
        o_a_addr = 0;
        o_a_wdata = 0;

        o_b_wen_n = 1;
        o_b_cen_n = 1;
        o_b_addr = 0;
        o_b_wdata = 0;

        o_ofifo_rd = !i_wen_n;
        if (!i_wen_n && !i_first_pass) begin
            if (target_mem == `MEM_A)begin
                // initiate B read
                o_b_cen_n = 0;
                o_b_addr = i_psum_addr;
            end else begin
                // initiate A read
                o_a_cen_n = 0;
                o_a_addr = i_psum_addr;
            end
        end
        if (!wen_n_q) begin
            if (target_mem_q == `MEM_A)begin
                // initiate A write
                o_a_wen_n = 0;
                o_a_cen_n = 0;
                o_a_addr = psum_addr_q;
                if (first_pass_q)begin
                    o_a_wdata = ofifo_data_q;
                end else begin
                    for (i=0; i<col; i=i+1)begin
                        o_a_wdata[i*psum_bw +: psum_bw]
                            = $signed(ofifo_data_q[i*psum_bw +: psum_bw]) 
                                + $signed(i_b_rdata[i*psum_bw +: psum_bw]);
                    end
                end
            end else begin
                // initiate B write
                o_b_wen_n = 0;
                o_b_cen_n = 0;
                o_b_addr = psum_addr_q;
                if (first_pass_q)begin
                    o_b_wdata = ofifo_data_q;
                end else begin
                    for (i=0; i<col; i=i+1)begin
                        o_b_wdata[i*psum_bw +: psum_bw]
                            = $signed(ofifo_data_q[i*psum_bw +: psum_bw]) 
                                + $signed(i_a_rdata[i*psum_bw +: psum_bw]);
                    end
                end
            end
        end
    end

    always @(posedge clk or negedge rst_n)begin
        if (!rst_n)begin
            target_mem_q <= `MEM_A;
            psum_addr_q <= 0;
            first_pass_q <= 0;
            wen_n_q <= 1;
        end else begin
            if (!i_wen_n) ofifo_data_q <= i_ofifo_data;
            target_mem_q <= target_mem;
            psum_addr_q <= i_psum_addr;
            first_pass_q <= i_first_pass;
            wen_n_q <= i_wen_n;
        end
    end
endmodule
