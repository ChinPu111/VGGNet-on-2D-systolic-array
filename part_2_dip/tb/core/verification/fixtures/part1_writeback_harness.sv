// Testbench self-test ONLY. This emulates the proposed write selector, not RTL.
// Normal verification runners never compile this file. No golden drives DUT.
`timescale 1ns/1ps
module part1_writeback_harness;
  wire [127:0] raw;
  genvar g;
  generate for(g=0;g<8;g=g+1) begin : lane
    assign raw[g*16 +: 16]=core_tb.core_instance.corelet_inst.sfp_inst.psum_q[g];
  end endgenerate
  initial if($test$plusargs("TB_EMULATE_WRITEBACK") && !$test$plusargs("TB_SELF_TEST"))
    $fatal(1,"Writeback emulation requires TB_SELF_TEST labelling");
  always @(core_tb.inst_q) if($test$plusargs("TB_EMULATE_WRITEBACK")) begin
    case(core_tb.inst_q[5:4])
      2'b01: begin
        if($test$plusargs("TB_BAD_RAW_SOURCE")) force core_tb.core_instance.pmem_D=core_tb.sfp_out;
        else force core_tb.core_instance.pmem_D=raw;
      end
      2'b10: begin
        if($test$plusargs("TB_BAD_RELU_SOURCE")) force core_tb.core_instance.pmem_D=raw;
        else force core_tb.core_instance.pmem_D=core_tb.sfp_out;
      end
      default:release core_tb.core_instance.pmem_D;
    endcase
  end
endmodule
