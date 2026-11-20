// =========== //
//  parameters //
// =========== //

// Include these local parameters inside each module that uses them.
localparam kij = 9;

// systolic array
localparam col = 32;
localparam row = 32;
localparam psum_bw = 32;
localparam bw = 4;

// psum_mem
localparam psum_line_bw = psum_bw*col;
localparam psum_depth = 65536/col; // max(nij * o) / col
localparam psum_addr_bw = $clog2(psum_depth);

//weight_mem
localparam w_line_bw = bw*row;
localparam w_depth = 3*3*512*512/row; // largest layer, one input tile per word
localparam w_addr_bw = $clog2(w_depth);

// act_mem
localparam act_line_bw = bw*row;
localparam act_depth = psum_depth;
localparam act_addr_bw = $clog2(act_depth);

// SFU
localparam m_bw = 14;
localparam n_bw = 18;
localparam mn_line_bw = (m_bw + n_bw)*col;
localparam mn_depth = 512/col; // max # of output channel
localparam mn_addr_bw = $clog2(mn_depth);
