// tile control + submodule control
`include "./mem/sram_act.v"
`include "./mem/sram_psum_a.v"
`include "./mem/sram_psum_b.v"
`include "sram_control.v"
`include "tile_control.v"
module corelet(
    input clk;
    input rst_n;

    input start;
    output done;
    
    input [w_line_bw-1:0] i_FIFO;
    
    // sram_control
    input [psum_bw*col-1 : 0] psum_a;
    input [psum_bw*col-1 : 0] psum_b;

    output [psum_addr_bw-1 : 0] addr_a;
    output [psum_addr_bw-1 : 0] addr_b;
    
    // weight
    input [w_line_bw-1 : 0] i_w;
    output [w_addr_bw-1 : 0] addr_w;

    output [psum_bw*col-1 : 0] psum;
);
    // submodules
    sram_ctrl sram_ctrl_inst(
        .clk(clk),
        .rst_n(rst_n),
        .psum_a(psum_a),
        .psum_b(psum_b),
        .addr_a(addr_a),
        .addr_b(addr_b),
        .addr_w(addr_w),
        .psum_fifo(psum_fifo),
        .psum(psum)
    );

    IFIFO ififo_inst();

    OFIFO ofifo_inst();

    mac_array mac_array_inst();

    // tile control

    always @(*)begin

    end

    always @(posedge clk or negedge rst_n)begin
        if (!rst_n)begin

        end else begin

        end
    end

endmodule