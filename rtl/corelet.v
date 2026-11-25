// tile control + submodule control
module corelet(clk, rst_n, start, done, cfg_i_ch, cfg_o_ch, cfg_size, cfg_pool_en,
    i_act_rdata, o_act_wdata, o_act_addr, o_act_cen_n, o_act_wen_n,
    i_w_rdata, o_w_wdata, o_w_addr, o_w_cen_n, o_w_wen_n,
    i_mn_rdata, o_mn_wdata, o_mn_addr, o_mn_cen_n, o_mn_wen_n,
    i_a_rdata, o_a_wdata, o_a_addr, o_a_cen_n, o_a_wen_n,
    i_b_rdata, o_b_wdata, o_b_addr, o_b_cen_n, o_b_wen_n
);
    `include "param.vh"
    input clk;
    input rst_n;

    input start;
    output reg done;
    
    // config
    input [2:0] cfg_i_ch, cfg_o_ch;
    input [10:0] cfg_size;
    input cfg_pool_en;
    

    // psum_a
    input [psum_line_bw-1:0] i_a_rdata;
    output [psum_line_bw-1:0] o_a_wdata;
    output [psum_addr_bw-1:0] o_a_addr;
    output o_a_cen_n, o_a_wen_n;

    // psum_b
    input [psum_line_bw-1:0] i_b_rdata;
    output [psum_line_bw-1:0] o_b_wdata;
    output [psum_addr_bw-1:0] o_b_addr;
    output o_b_cen_n, o_b_wen_n;

    // activation
    input [act_line_bw-1:0] i_act_rdata;
    output [act_line_bw-1:0] o_act_wdata;
    output [act_addr_bw-1:0] o_act_addr;
    output o_act_cen_n, o_act_wen_n;
    
    // weight
    input [w_line_bw-1:0] i_w_rdata;
    output [w_line_bw-1:0] o_w_wdata;
    output [w_addr_bw-1:0] o_w_addr;
    output o_w_cen_n, o_w_wen_n;
    
    // mn
    input [mn_line_bw-1:0] i_mn_rdata;
    output [mn_line_bw-1:0] o_mn_wdata;
    output [mn_addr_bw-1:0] o_mn_addr;
    output o_mn_cen_n, o_mn_wen_n;
    
    localparam S_IDLE=0, S_KNL=1, S_EVAL=2, S_SFU=3;
    reg [1:0] state;

    wire [psum_line_bw-1:0] ofifo_data;
    wire ofifo_rd;
    wire [row*bw-1:0] l0_data;
    wire [psum_line_bw-1:0] mac_psums;
    wire [col-1:0] mac_valid;

    // submodules
    wb_ctrl wb_ctrl_inst(.clk(clk), .rst_n(rst_n), .target_mem(),
        .i_psum_addr(writeback_addr), .i_first_pass(),
        .i_wen_n(),
        .i_ofifo_data(ofifo_data), .o_ofifo_rd(ofifo_rd),
        .i_a_rdata(i_a_rdata), .o_a_wdata(o_a_wdata), .o_a_addr(accum_addr),
        .o_a_cen_n(accum_cen_n), .o_a_wen_n(o_a_wen_n),
        .i_b_rdata(i_b_rdata), .o_b_wdata(o_b_wdata), .o_b_addr(b_addr),
        .o_b_cen_n(b_cen_n), .o_b_wen_n(o_b_wen_n));

    l0 l0_inst(.clk(clk), .rst_n(rst_n), .out(l0_data),
        .in(), .rd(), .wr(), .o_full(), .o_ready(), .o_valid());

    ofifo ofifo_inst(.clk(clk), .rst_n(rst_n), .out(ofifo_data), .rd(ofifo_rd),
        .in(mac_psums), .wr(mac_valid), .o_full(), .o_ready(), .o_valid());

    mac_array mac_array_inst(.clk(clk), .rst_n(rst_n), .out_s(mac_psums),
        .valid(mac_valid), .in_w(l0_data), .in_n(), .inst_w());

    always @(*)begin

    end

    always @(posedge clk or negedge rst_n)begin
        if (!rst_n)begin

        end else begin

        end
    end

endmodule
