# alpha5: Fixed-Point Fully-Connected (FC) Layer

- **Idea**: Implemented a fixed-point FC classifier in `core_tb.v` (`512x10` for original VGG16, `48x10` for compressed VGG16) that reads 4-bit Layer 12 activations directly from `sram_act`. To avoid floating-point operations in Verilog, Layer 12's dequantization scale ($\Delta_{y,12}$) is pre-folded into the FC weights and quantized to 32-bit signed Q16 fixed-point (`fc_weight.txt`, `fc_bias.txt`), with 64-bit signed accumulation in `core_tb.v` to compute class scores and output the argmax predicted class.
- **Type**: Both (software + hardware).
- **Files**:
  - `software/`: `VGGNet16.ipynb`, `VGGNet16.pdf`, and `models/` (`vgg_quant.py`, `quant_layer.py`) to quantize/export `fc_weight.txt`, `fc_bias.txt`, Layer 12 test vectors, and verify full-dataset fixed-point FC accuracy. *(Note: `.pth.tar` checkpoints are excluded by `.gitignore`; see saved outputs in `VGGNet16.ipynb` and `VGGNet16.pdf`.)*
  - `hardware/verilog/`: unified RTL (`core.v`, `corelet.v`, etc.) and `core_tb.v` configured with `START_LAYER = 12, END_LAYER = 12` (with `` `define COMPRESSED `` for `48x10`) to run Layer 12 and execute the FC classifier.
  - `hardware/sim/`: `filelist`, `act_layer12_in.txt`, `weight_layer12.txt`, `mn_layer12.txt`, `act_layer12_out.txt`, `fc_weight.txt`, `fc_bias.txt`.
- **How to run**:
  - **Software** (optional, requires local checkpoint): see `software/VGGNet16.ipynb` and `software/VGGNet16.pdf` for saved outputs.
  - **Hardware simulation**:
    ```sh
    cd Part3_Alphas/alpha5/hardware/sim
    iveri filelist
    irun
    ```
- **Result**:
  - Hardware simulation: Layer 12 matches `act_layer12_out.txt` (`Layer 12 passed (6 words, cycle = 7807)`) and `core_tb.v` outputs the exact argmax predicted class (`Predicted Class = 3 (cat)`, matching Ground Truth and Python fixed-point scores).
  - Full CIFAR-10 evaluation (Python): Fixed-point 32-bit Q16 FC achieves the same test accuracy as float FC (`90.10%` vs `90.10%`, zero accuracy degradation).