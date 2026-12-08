# alpha2: Reconfigurable Channel & Spatial Tiling

- **Idea**: Implemented reconfigurable input-channel and output-channel tiling control (`ti`, `to`) in `corelet.v`, allowing the 8x8 systolic array to execute arbitrary VGG16 layer shapes (8 to 512 channels, 2x2 to 32x32 feature maps) via layer configuration ports (`cfg_i_ch`, `cfg_o_ch`, `cfg_size`, `cfg_pool_en`).
- **Type**: Hardware.
- **Files**:
  - `hardware/verilog/`: unified RTL (`core.v`, `corelet.v`, `L0.v`, `OFIFO.v`, `mac_array.v`, `wb_ctrl.v`, SRAMs) and `core_tb.v` configured for Layer 2 (`64 -> 128`, 16x16, no pooling) to exercise multi-tile input/output channel execution.
  - `hardware/sim/`: `filelist`, `act_layer2_in.txt`, `weight_layer2.txt`, `mn_layer2.txt`, `act_layer3_in.txt`.
- **How to run**:
  ```sh
  cd Part3_Alphas/alpha2/hardware/sim
  iveri filelist
  irun
  ```
- **Result**: Layer 2 (`64 -> 128` channels, 8x16 input/output tiles) passes with zero mismatches against `act_layer3_in.txt`.
