# alpha8: RLC & Huffman Lossless Encoding

- **Idea**: Applied Run-Length Coding (3-bit zero run + 4-bit non-zero level) combined with Huffman prefix coding on 4-bit quantized weights and activations of the compressed model, achieving up to 98.5% memory size/traffic reduction vs the original model (and up to 21.2x estimated speedup with compatible hardware).
- **Type**: Software only (no RTL).
- **Files**:
  - `software/`: `VGGNet16.ipynb` (see Cell `# Alpha 8: RLC + Huffman Lossless Compression Analysis & Comparison` and the comparison bar-chart cell), `VGGNet16.pdf`, `models/`, `compression_bits_comparison.png`.
- **How to run**:
  Open `software/VGGNet16.ipynb` and run the Alpha 8 RLC + Huffman analysis cell (or inspect the saved outputs and `compression_bits_comparison.png`).
- **Result**:
  - Original VGG16_quant Weights (L1~12): 35.47 Mbits -> 23.70 Mbits with R+H (33.16% saved); Activations: 10.63 Mbits -> 4.15 Mbits (60.99% saved).
  - Compressed VGG16_quant_comp Weights (L1~12): 0.63 Mbits -> 0.55 Mbits with R+H (13.59% saved); Activations: 3.73 Mbits -> 2.31 Mbits (37.95% saved).
  - Combined slimming + R+H encoding achieves 98.5% weight memory reduction vs original uncompressed model, with 0 lossless decode errors.
