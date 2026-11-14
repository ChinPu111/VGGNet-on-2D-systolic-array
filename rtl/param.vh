// parameters
localparam col = 8;
localparam row = 8;
localparam psum_bw = 32;
localparam bw = 4;

// psum_mem
localparam psum_line_bw = psum_bw*col
localparam psum_addr_bw = $clog2();

//weight_mem
localparam w_line_bw = bw*row;
localparam w_addr_bw = $clog2();

// SFU
`define M_bw = 14;
`define N_bw = 18;
`define F = 12;