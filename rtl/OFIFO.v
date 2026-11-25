module ofifo (clk, rst_n, in, out, rd, wr, o_full, o_ready, o_valid);
  `include "param.vh"

  input clk;
  input [col-1:0] wr;
  input rd;
  input rst_n;
  input [psum_line_bw-1:0] in;
  output [psum_line_bw-1:0] out;
  output o_full;
  output o_ready;
  output o_valid;

  wire [col-1:0] empty;
  wire [col-1:0] full;
  reg rd_en;

  assign o_ready = !o_full; // no column FIFO is full
  assign o_full = |full; // any column FIFO is full
  assign o_valid = ~|empty; // at least one complete vector is ready to be read

  genvar i;
  generate
    for (i=0; i<col; i=i+1) begin : col_num
      fifo #(.DATA_WIDTH(psum_bw), .DEPTH(ofifo_depth)) fifo_instance (
        .clk(clk),
        .rst_n(rst_n),
        .rd(rd_en),
        .wr(wr[i]),
        .o_empty(empty[i]),
        .o_full(full[i]),
        .in(in[i*psum_bw +: psum_bw]),
        .out(out[i*psum_bw +: psum_bw]));
    end
  endgenerate

  always @(posedge clk or negedge rst_n)begin
    if(!rst_n)begin
      rd_en <= 0;
    end else begin
      rd_en <= rd;  
    end
  end
endmodule