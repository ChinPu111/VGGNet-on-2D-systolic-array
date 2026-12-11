# alpha1: SFU (Dequantization - BatchNorm - ReLU - Quantization)

- **Idea**: Implemented dequantization, batch normalization, ReLU, and 4-bit requantization in hardware using fixed-point arithmetic, fusing the entire SFU flow into $x'_{\text{int,HW}} = \text{clip}_{[0,15]}(\text{round}((M P_{\text{int}} + N) / 2^F))$ where $M$ and $N$ are precomputed in Python and stored in `sram_mn`.
- **Type**: Both (software + hardware).
- **Files**:
  - `software/`: `VGGNet16.ipynb`, `VGGNet16.pdf`, `models/`, `max_row.py` (precomputes $M, N$ and verifies fixed-point SFU accuracy).
  - `hardware/verilog/`: full integrated RTL (`core.v`, `corelet.v`, `sram_mn.v`, etc.) and `core_tb.v` configured to run Layer 8 (`8 -> 8`, single-tile, no pooling) to isolate and verify the SFU pipeline.
  - `hardware/sim/`: `filelist`, `act_layer8_in.txt`, `weight_layer8.txt`, `mn_layer8.txt`, `act_layer9_in.txt`.
- **How to run**:
  ```sh
  cd Part3_Alphas/alpha1/hardware/sim
  iveri filelist
  irun
  ```
- **Result**: Reached $\Delta\text{Acc} < 0.05\%$ vs floating-point model; Layer 8 hardware output matches `act_layer9_in.txt` word-for-word.
