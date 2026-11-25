module core (
    input clk,
    input rst_n,
    
    // tb control
    input start,
    output done,

    // layer config
    input [2:0] cfg_in_ch, // 8, 64, 128, 256, 512, 3
    input [2:0] cfg_on_ch, // 8, 64, 128, 256, 512
    input [5:0] cfg_width,
    input cfg_pool_en
);
    corelet corelet_inst(
        .clk(clk), .rst_n(rst_n), .start(start), .done(done),
        .cfg_i_ch(cfg_in_ch), .cfg_o_ch(cfg_on_ch),
        .cfg_size({5'b0, cfg_width}), .cfg_pool_en(cfg_pool_en)
    );
    sram_psum_a sram_psum_a_inst(

    );
    sram_psum_b sram_psum_b_inst(

    );
    sram_act sram_act_inst(

    );
    sram_w sram_w_inst(
        
    );
    sram_mn sram_mn_inst(

    );
endmodule