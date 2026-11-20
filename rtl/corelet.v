module corelet (
    clk, rst_n, start, done, cfg_i_ch, cfg_o_ch, cfg_size, cfg_pool_en,
    i_act_rdata, o_act_wdata, o_act_addr, o_act_cen_n, o_act_wen_n,
    i_w_rdata, o_w_wdata, o_w_addr, o_w_cen_n, o_w_wen_n,
    i_mn_rdata, o_mn_wdata, o_mn_addr, o_mn_cen_n, o_mn_wen_n,
    i_a_rdata, o_a_wdata, o_a_addr, o_a_cen_n, o_a_wen_n,
    i_b_rdata, o_b_wdata, o_b_addr, o_b_cen_n, o_b_wen_n
);
    `include "param.vh"
    input clk, rst_n, start;
    output reg done;
    input [2:0] cfg_i_ch, cfg_o_ch;
    input [10:0] cfg_size;
    input cfg_pool_en;
    input [act_line_bw-1:0] i_act_rdata;
    output [act_line_bw-1:0] o_act_wdata;
    output [act_addr_bw-1:0] o_act_addr;
    output o_act_cen_n, o_act_wen_n;
    input [w_line_bw-1:0] i_w_rdata;
    output [w_line_bw-1:0] o_w_wdata;
    output [w_addr_bw-1:0] o_w_addr;
    output o_w_cen_n, o_w_wen_n;
    input [mn_line_bw-1:0] i_mn_rdata;
    output [mn_line_bw-1:0] o_mn_wdata;
    output [mn_addr_bw-1:0] o_mn_addr;
    output o_mn_cen_n, o_mn_wen_n;
    input [psum_line_bw-1:0] i_a_rdata;
    output [psum_line_bw-1:0] o_a_wdata;
    output [psum_addr_bw-1:0] o_a_addr;
    output o_a_cen_n, o_a_wen_n;
    input [psum_line_bw-1:0] i_b_rdata;
    output [psum_line_bw-1:0] o_b_wdata;
    output [psum_addr_bw-1:0] o_b_addr;
    output o_b_cen_n, o_b_wen_n;

    localparam S_IDLE=0, S_KNL=1, S_EVAL=2, S_SFU=3;
    reg [1:0] state;
    reg [3:0] tap; // kernel position
    reg [10:0] pixel; // output position
    reg [5:0] tile_c, tile_o;
    reg [1:0] sample_idx; // pooling position
    reg [act_line_bw-1:0] pool_max;

    function [6:0] tiles;
        input [2:0] code;
        case (code)
            0: tiles = 1;
            1: tiles = 2;
            2: tiles = 4;
            3: tiles = 8;
            4: tiles = 16;
            default: tiles = 0;
        endcase
    endfunction
    wire [6:0] input_tiles = tiles(cfg_i_ch);
    wire [6:0] output_tiles = tiles(cfg_o_ch);
    wire [2:0] width_shift = cfg_size == 1024 ? 5 : cfg_size == 256 ? 4 :
                             cfg_size == 64 ? 3 : cfg_size == 16 ? 2 : 1;
    wire [5:0] width = 6'd1 << width_shift;
    reg [10:0] issued, received;
    reg [$clog2(col)-1:0] weight_count;
    reg clear_weights, response_valid, pad_q, sfu_write, burst_gap;
    wire kernel = state == S_KNL;
    wire eval = state == S_EVAL;
    wire read_weight = kernel && !clear_weights && issued < col;
    // The leading OFIFO column can be col-1 samples ahead of the last.
    // Leave one vacancy per col launches for its col-deep FIFO.
    wire read_act = eval && issued < cfg_size && !burst_gap;
    wire [5:0] halo_y = (issued >> width_shift) + tap / 3;
    wire [5:0] halo_x = (issued & (width-1'b1)) + tap % 3;
    wire padding = halo_y == 0 || halo_y > width || halo_x == 0 || halo_x > width;
    wire [act_addr_bw-1:0] input_pixel = tile_c * cfg_size +
                                         ((halo_y-1) << width_shift) + halo_x-1;
    wire l0_valid;
    wire push = response_valid;
    wire pop = (kernel || eval) && l0_valid;
    wire [w_line_bw-1:0] west;
    wire [w_line_bw-1:0] fifo_in = kernel ? i_w_rdata :
                                    pad_q ? 0 : i_act_rdata;
    l0 l0_inst(.clk(clk), .rst_n(rst_n), .wr({row{push}}), .rd(pop),
               .in(fifo_in), .out(west), .o_ready(), .o_full(), .o_valid(l0_valid));

    wire [1:0] instruction = {eval && pop, kernel && pop};
    wire [col-1:0] column_valid;
    wire [psum_line_bw-1:0] south, fifo_head;
    mac_array mac_array_inst(.clk(clk), .rst_n(rst_n), .clear_weight(clear_weights),
        .in_w(west), .in_n({psum_line_bw{1'b0}}), .inst_w(instruction),
        .out_s(south), .valid(column_valid));
    wire result_valid, result_pop;
    ofifo ofifo_inst(.clk(clk), .rst_n(rst_n), .wr(column_valid), .rd(result_pop),
        .in(south), .out(fifo_head), .o_valid(result_valid), .o_full(), .o_ready());

    wire sfu_read = state == S_SFU && !sfu_write;
    wire [psum_addr_bw-1:0] accum_addr;
    wire accum_cen_n;
    wire [psum_addr_bw-1:0] b_addr;
    wire [psum_addr_bw-1:0] tile_base = tile_o * cfg_size;
    wire b_cen_n;
    wire [psum_addr_bw-1:0] writeback_addr = tile_base + received;
    // Bank parity follows reduction passes independently for every output tile.
    wire target_b = (tap[0] & input_tiles[0]) ^ tile_c[0];
    wire final_b = !input_tiles[0];
    wire [10:0] output_size = cfg_pool_en ? cfg_size >> 2 : cfg_size;
    wire [5:0] pool_width = width >> 1;
    wire [10:0] window_base = ((pixel >> (width_shift-1)) << (width_shift+1))
                              + ((pixel & (pool_width-1'b1)) << 1);
    wire [psum_addr_bw-1:0] sfu_addr = tile_base + (cfg_pool_en ?
        window_base + (sample_idx[1] ? width : 0) + sample_idx[0] : pixel);
    wire window_done = !cfg_pool_en || sample_idx == 3;
    wire store_act = state == S_SFU && sfu_write && window_done;
    wire [psum_line_bw-1:0] sfu_data = final_b ? i_b_rdata : i_a_rdata;
    psum_ctrl psum_ctrl_inst(.clk(clk), .rst_n(rst_n), .target_mem(target_b),
        .i_psum_addr(writeback_addr), .i_first_pass(tap == 0 && tile_c == 0),
        .i_wen_n(!(eval && result_valid)),
        .i_ofifo_data(fifo_head), .o_ofifo_rd(result_pop),
        .i_a_rdata(i_a_rdata), .o_a_wdata(o_a_wdata), .o_a_addr(accum_addr),
        .o_a_cen_n(accum_cen_n), .o_a_wen_n(o_a_wen_n),
        .i_b_rdata(i_b_rdata), .o_b_wdata(o_b_wdata), .o_b_addr(b_addr),
        .o_b_cen_n(b_cen_n), .o_b_wen_n(o_b_wen_n));
    assign o_a_addr = sfu_read && !final_b ? sfu_addr : accum_addr;
    assign o_a_cen_n = sfu_read && !final_b ? 1'b0 : accum_cen_n;
    assign o_b_addr = sfu_read && final_b ? sfu_addr : b_addr;
    assign o_b_cen_n = sfu_read && final_b ? 1'b0 : b_cen_n;
    assign o_w_addr = ((tap * output_tiles + tile_o) * input_tiles + tile_c) * col + issued;
    assign o_w_cen_n = !read_weight;
    assign o_w_wdata = 0;
    assign o_w_wen_n = 1;
    assign o_act_addr = store_act ? tile_o * output_size + pixel : input_pixel;
    assign o_act_wen_n = !store_act;
    assign o_act_cen_n = !(store_act || (read_act && !padding));
    assign o_mn_addr = tile_o;
    assign o_mn_cen_n = !sfu_read;
    assign o_mn_wen_n = 1;
    assign o_mn_wdata = 0;

    genvar lane;
    for (lane=0; lane<col; lane=lane+1) begin : quantize
        localparam base = lane*(m_bw+n_bw);
        wire signed [m_bw-1:0] m = i_mn_rdata[base+n_bw +: m_bw];
        wire signed [n_bw-1:0] n = i_mn_rdata[base +: n_bw];
        wire signed [psum_bw-1:0] psum = sfu_data[lane*psum_bw +: psum_bw];
        wire signed [psum_bw+m_bw:0] affine = m * psum + n;
        wire signed [psum_bw+m_bw:0] scaled = affine >>> 12;
        wire [bw-1:0] value = scaled <= 0 ? 0 :
                                             scaled >= 15 ? 15 : scaled[bw-1:0];
        wire [bw-1:0] prev = pool_max[lane*bw +: bw];
        assign o_act_wdata[lane*bw +: bw] = cfg_pool_en && sample_idx != 0 &&
                                              prev > value ? prev : value;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
            tile_c <= 0;
            tile_o <= 0;
            sample_idx <= 0;
            pool_max <= 0;
            tap <= 0;
            pixel <= 0;
            issued <= 0;
            received <= 0;
            weight_count <= 0;
            response_valid <= 0;
            pad_q <= 0;
            clear_weights <= 0;
            burst_gap <= 0;
            sfu_write <= 0;
            done <= 0;
        end else begin
            done <= 0;
            clear_weights <= 0;
            response_valid <= read_weight || read_act;
            pad_q <= read_act && padding;
            burst_gap <= read_act && issued % col == col-1;
            if (read_act || read_weight) issued <= issued + 1'b1;
            case (state)
                S_IDLE: if (start && input_tiles != 0 && output_tiles != 0) begin
                    tap <= 0;
                    clear_weights <= 1;
                    state <= S_KNL;
                end
                S_KNL: if (pop) begin
                    if (weight_count == col-1) begin
                        issued <= 0;
                        weight_count <= 0;
                        state <= S_EVAL;
                    end else weight_count <= weight_count + 1'b1;
                end
                S_EVAL: begin
                    if (result_pop) received <= received + 1'b1;
                    // The last accepted result commits one cycle after its pop.
                    if (received == cfg_size) begin
                        issued <= 0;
                        received <= 0;
                        clear_weights <= 1;
                        state <= S_KNL;
                        if (tile_c != input_tiles-1) tile_c <= tile_c + 1'b1;
                        else begin
                            tile_c <= 0;
                            if (tile_o != output_tiles-1) tile_o <= tile_o + 1'b1;
                            else begin
                                tile_o <= 0;
                                if (tap != kij-1) tap <= tap + 1'b1;
                                else begin
                                    pixel <= 0;
                                    clear_weights <= 0;
                                    state <= S_SFU;
                                end
                            end
                        end
                    end
                end
                S_SFU: begin
                    sfu_write <= !sfu_write;
                    if (sfu_write) begin
                        if (cfg_pool_en) begin
                            pool_max <= o_act_wdata;
                            sample_idx <= sample_idx + 1'b1;
                        end
                        if (window_done) begin
                            if (pixel != output_size-1) pixel <= pixel + 1'b1;
                            else begin
                                pixel <= 0;
                                if (tile_o != output_tiles-1) tile_o <= tile_o + 1'b1;
                                else begin
                                    tile_o <= 0;
                                    state <= S_IDLE;
                                    done <= 1;
                                end
                            end
                        end
                    end
                end
            endcase
        end
    end
endmodule
