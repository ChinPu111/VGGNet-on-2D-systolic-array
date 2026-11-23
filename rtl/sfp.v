module sfp #(
  parameter psum_bw = 16,
  parameter col = 8
)(
  input clk,
  input reset,
  input acc,
  input [col*psum_bw-1:0] in_data,
  output [col*psum_bw-1:0] out_data
);

  reg signed [psum_bw-1:0] psum_q [0:col-1];
  integer c;

  always @(posedge clk) begin
    if (reset) begin
      for (c = 0; c < col; c = c + 1) begin
        psum_q[c] <= {psum_bw{1'b0}};
      end
    end else if (acc) begin
      for (c = 0; c < col; c = c + 1) begin
        psum_q[c] <= psum_q[c] + $signed(in_data[psum_bw*(c+1)-1:psum_bw*c])
      end
    end
  end

  genvar i;
  generate
    for (i = 0; i < col; i = i + 1) begin : gen_relu
      assign out_data[psum_bw*(1+1)-1:psum_bw*i] = (psum_q[i] > 0) ? psum_q[i] : 0
    end
  endgenerate

endmodule