// tile control + submodule control
module corelet #(
  parameter bw = 4,
  parameter psum_bw = 16,
  parameter col = 8,
  parameter row = 8
)(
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

    L0 L0_inst(
        .clk     (clk),
        .rst_n   (~reset),
        .in      (l0_in),
        .out     (l0_out),
        .rd      (l0_rd),
        .wr      ({col{l0_wr}}),
        .o_full  (l0_full),
        .o_ready (l0_ready),
        .o_valid (l0_valid)
    );

    ofifo ofifo_inst(
        .clk(clk),
        .rst_n(~reset),
        .in(mac_out_s),
        .out(ofifo_out),
        .rd(ofifo_rd),
        .wr(mac_valid),
        .o_full(ofifo_full),
        .o_ready(ofifo_ready),
        .o_valid(ofifo_valid)
    );

    mac_array mac_array_inst(
        .clk(clk),
        .reset(reset),
        .in_w(l0_out),
        .in_n({(col*psum_bw){1'b0}}),
        .inst_w(inst_w),
        .out_s(mac_out_s),
        .valid(mac_valid)
    );

    sfp sfp_inst (
        .clk(clk),
        .reset(reset),
        .acc(acc),
        .in_data(sfp_in),
        .out_data(sfp_out)
    );

endmodule
