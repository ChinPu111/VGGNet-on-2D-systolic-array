// parameters
localparam col = 8;
localparam row = 8;
localparam psum_bw = 32;
localparam bw = 4;

// psum_mem
localparam psum_line_bw = psum_bw*col
localparam psum_max_num = 
localparam psum_addr_bw = $clog2(psum_num);

//weight_mem
localparam w_line_bw = bw*row;
localparam w_num = 
localparam w_addr_bw = $clog2(w_num);

// act_mem
localparam act_line_bw = bw*row;
localparam act_max_num = psum_max_num;
localparam act_addr_bw = $clog2(act_max_num);

// SFU
`define M_bw = 14;
`define N_bw = 18;
`define F = 12;