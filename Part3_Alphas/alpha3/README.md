# alpha3: Max Pooling Before SFU

- **Idea**: Performed 2x2 max pooling *before* the SFU by recursively comparing buffered psums (`M > 0`: buffer max; `M < 0`: buffer min; `M = 0`: buffer first pixel), eliminating 75% of SFU multiply-add operations on pooled layers.
- **Type**: Hardware.
- **Files**:
  - `hardware/verilog/`: unified RTL (`corelet.v` containing pre-SFU pooling comparator logic) and `core_tb.v` configured for Layer 3 (`128 -> 128`, `cfg_pool_en = 1`).
  - `hardware/sim/`: `filelist`, `act_layer3_in.txt`, `weight_layer3.txt`, `mn_layer3.txt`, `act_layer4_in.txt`.
- **How to run**:
  ```sh
  cd Part3_Alphas/alpha3/hardware/sim
  iveri filelist
  irun
  ```
- **Result**: Reduced SFU operations by 75% on pooled layers; Layer 3 hardware output matches `act_layer4_in.txt` word-for-word.
