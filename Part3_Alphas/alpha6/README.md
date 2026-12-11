# alpha6: Full End-to-End Inference Flow & Verification

- **Idea**: Verified the complete end-to-end VGG16 inference pipeline from raw input image (`image_to_layer1.py` / Layer 0 export) through all 12 hardware convolution/pooling/SFU layers (`START_LAYER = 1` to `END_LAYER = 12`) to final FC image classification (`cat`, `car`, etc.).
- **Type**: Both (software + hardware).
- **Files**:
  - `software/`: `VGGNet16.ipynb`, `VGGNet16.pdf`, `image_to_layer1.py`, `max_row.py`, `models/`.
  - `hardware/verilog/`: unified RTL and `core_tb.v` running Layers 1 through 12 + FC (`data_dir = "."`, and `input/act_layer1_in.txt` in `-DINFERENCE` mode).
  - `hardware/sim/`: `filelist`, `act_layer1_in.txt` ~ `act_layer12_out.txt`, `weight_layer1.txt` ~ `weight_layer12.txt`, `mn_layer1.txt` ~ `mn_layer12.txt`, `fc_weight.txt`, `fc_bias.txt`, `input/`.
- **How to run**:
  ```sh
  cd Part3_Alphas/alpha6/hardware/sim
  iveri filelist
  irun
  ```
  (Compile with `-DINFERENCE` to run single-image inference from `input/act_layer1_in.txt`. Note: full 12-layer uncompressed simulation is ~9.53M cycles and takes ~20–30 minutes; `core_tb.v` prints a status line after each layer completes.)
- **Result**: All 12 layers match golden feature maps word-for-word, and end-to-end inference predicts `"cat"` / `"car"` accurately.
