module sram_ctrl (
);
    `include "param.vh"

    input clk;
    input rst_n;
// corelet 
  // data
    // w or act
    input  [w_addr_bw-1:0] i_ififo_addr;
    output [w_line_bw-1:0] o_ififo_data;
    // mn
    input  [mn_addr_bw-1:0] i_mn_addr;
    output [mn_line_bw-1:0] o_mn;
    // psum
    input  target_psum_mem;
    input  [psum_addr_bw-1:0] i_ofifo_addr;
    input  [psum_line_bw-1:0] i_ofifo_data;

  // control
    input i_rd_w;
    input i_rd_act;
    input i_wr_p;
    input i_first_pass; // first psum_write

// SRAM
    // psum_a
    input  [psum_line_bw-1:0] i_a_rdata;
    output [psum_line_bw-1:0] o_a_wdata;
    output [psum_addr_bw-1:0] o_a_addr;
    output o_a_cen_n;
    output o_a_wen_n;

    // psum_b
    input  [psum_line_bw-1:0] i_b_rdata;
    output [psum_line_bw-1:0] o_b_wdata;
    output [psum_addr_bw-1:0] o_b_addr;
    output o_b_cen_n;
    output o_b_wen_n;

    // act
    input  [act_line_bw-1:0] o_act_rdata;
    output [act_line_bw-1:0] o_act_wdata;
    output [act_addr_bw-1:0] o_act_addr;
    output o_act_cen_n;
    output o_act_wen_n;

    // w
    input  [w_line_bw-1:0] i_w_rdata;
    output [w_line_bw-1:0] o_w_wdata; // 0  
    output [w_addr_bw-1:0] o_w_addr;
    output o_w_cen_n;
    output o_w_wen_n; // 1

    // mn
    input  [mn_line_bw-1:0] i_mn_rdata;
    output [mn_line_bw-1:0] o_mn_wdata; // 0 
    output [mn_addr_bw-1:0] o_mn_addr;
    output o_mn_cen_n;
    output o_mn_wen_n; // 1


    reg target_psum_mem_q, first_pass_q;
    reg [psum_addr_bw-1:0] ofifo_addr_q;

    reg [psum_line_bw-1:0] a_rdata;


    // w, mn read only
    assign o_mn_wdata = 0;
    assign o_mn_wen_n = 1'b1;
    assign o_w_wdata = 0;
    assign o_w_wen_n = 1'b1;

    integer i;
    always @(*)begin
        //default



        if(i_wr_p)begin
            if (target_psum_mem == MEM_A)begin
                // initiate B read
                o_b_wen_n = 1;
                o_b_cen_n = 0;
                o_b_addr = i_ofifo_addr;
            end else begin

            end
            if (target_psum_mem_q == MEM_A)begin
                // initiate A write
                o_a_wen_n = 0;
                o_a_cen_n = 1;
                o_a_addr = ofifo_addr_q;
                if (first_pass_q)begin
                    o_a_wdata = ofifo_data;
                end else begin
                    for (i=0; i<col; i=i+1)begin
                        o_a_wdata[i*psum_bw +: psum_bw]
                            = $signed(ofifo_data[i*psum_bw +: psum_bw]) 
                                + $signed(i_b_rdata[i*psum_bw +: psum_bw]);
                    end
                end
            end
        end
    end

    always @(posedge clk or negedge rst_n)begin
        if (!rst_n)begin
            target_psum_mem <= 0;
        end else begin
            target_psum_mem_q <= target_psum_mem;
            ofifo_addr_q <= i_ofifo_addr;
            ofifo_data <= i_ofifo_data;
            first_pass_q <= i_first_pass;
        end
    end
endmodule
