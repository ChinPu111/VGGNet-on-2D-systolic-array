module sfp (clk, reset, acc, clr, shift4, in_data, out_data, raw_data);
  parameter psum_bw = 16;   // ReLU output
  parameter acc_bw = 20;    // accumulator (Part 2)
  parameter col = 8;

  input clk;
  input reset;
  input acc;
  input clr;     // Part 2: clear (with acc: load)
  input shift4;  // Part 2: add in_data << 4
  input [col*acc_bw-1:0] in_data;
  output [col*psum_bw-1:0] out_data;  // ReLU
  output [col*acc_bw-1:0] raw_data;   // Part 2: no ReLU

  reg signed [acc_bw-1:0] psum_q [0:col-1];
  integer c;

  always @(posedge clk) begin
    if (reset) begin
      for (c = 0; c < col; c = c + 1) begin
        psum_q[c] <= 0;
      end
    end else if (clr) begin
      for (c = 0; c < col; c = c + 1) begin
        psum_q[c] <= acc ? addend(in_data[c*acc_bw +: acc_bw], shift4) : {acc_bw{1'b0}};
      end
    end else if (acc) begin
      for (c = 0; c < col; c = c + 1) begin
        psum_q[c] <= psum_q[c] + addend(in_data[c*acc_bw +: acc_bw], shift4);
      end
    end
  end

  function signed [acc_bw-1:0] addend;
    input signed [acc_bw-1:0] value;
    input shift;
    addend = shift ? (value <<< 4) : value;
  endfunction

  genvar i;
  generate
    for (i = 0; i < col; i = i + 1) begin : gen_relu
      assign out_data[i*psum_bw +: psum_bw] = (psum_q[i] > 0) ? psum_q[i][psum_bw-1:0] : {psum_bw{1'b0}};
      assign raw_data[i*acc_bw +: acc_bw] = psum_q[i];
    end
  endgenerate
endmodule
