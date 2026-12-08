# alpha4: Ping-Pong Buffer for Psum Writeback

- **Idea**: Implemented ping-pong buffering across two psum SRAM banks (`sram_psum_a` and `sram_psum_b` controlled by `wb_ctrl.v`) to accumulate partial sums on the fly during writeback, cutting writeback cycles by 50% and psum SRAM capacity by 90% compared to post-execution accumulation.
- **Type**: Hardware.
- **Files**:
  - `hardware/verilog/`: unified RTL (`wb_ctrl.v`, `sram_psum_a.v`, `sram_psum_b.v`, `corelet.v`, `core.v`, etc.) and `core_tb.v` configured for multi-tile Layer 2 (`64 -> 128`) to exercise ping-pong bank alternation.
  - `hardware/sim/`: `filelist`, `act_layer2_in.txt`, `weight_layer2.txt`, `mn_layer2.txt`, `act_layer3_in.txt`.
- **How to run**:
  ```sh
  cd Part3_Alphas/alpha4/hardware/sim
  iveri filelist
  irun
  ```
- **Result**: 50% writeback cycle reduction and 90% psum SRAM size reduction; Layer 2 passes with exact match against `act_layer3_in.txt`.
