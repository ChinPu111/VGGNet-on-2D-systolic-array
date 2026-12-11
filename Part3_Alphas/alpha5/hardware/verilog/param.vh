// =========== //
//  parameters //
// =========== //

`define COMPRESSED

`ifdef COMPRESSED
    localparam max_channels = 64;
    localparam max_psums = 32 * 32 * 40;
`else
    localparam max_channels = 512;
    localparam max_psums = 65536;
`endif

// systolic array
localparam col = 8;
localparam row = 8;
localparam psum_bw = 32;
localparam bw = 4;

localparam max_map_size = 1024;
localparam cfg_size_bw = $clog2(max_map_size + 1);

localparam MEM_A = 0;
localparam MEM_B= 1;

// l0
localparam l0_depth = 2 * col;
localparam pad = 1;

// ofifo
localparam ofifo_depth = 2 * col;

// psum_mem
localparam psum_line_bw = psum_bw*col;
localparam psum_depth = max_psums/col; // max(nij * o) / col
localparam psum_addr_bw = $clog2(psum_depth);

//weight_mem
localparam w_line_bw = bw*row;
localparam w_depth = 3*3*max_channels*max_channels/row; // largest layer, one input tile per word
localparam w_addr_bw = $clog2(w_depth);

// act_mem
localparam act_line_bw = bw*row;
localparam act_depth = psum_depth;
localparam act_addr_bw = $clog2(act_depth);

// SFU
localparam mn_lane_bw = 32; // packed SRAM bits per channel
localparam m_bw = 9;
localparam n_bw = 18;
localparam mn_line_bw = mn_lane_bw * col;
localparam sfu_product_bw = psum_bw + m_bw;
localparam sfu_sum_bw = ((sfu_product_bw > n_bw) ? sfu_product_bw : n_bw) + 1;
localparam mn_depth = max_channels/col; // max # of output channel
localparam mn_addr_bw = $clog2(mn_depth);
localparam F = 12;
