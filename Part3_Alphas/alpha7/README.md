# alpha7: Network Slimming & Knowledge Distillation

- **Idea**: Pruned redundant convolution channels using L1 sparsity regularization on BatchNorm scaling factors ($|\gamma|$) combined with Knowledge Distillation from the uncompressed teacher model (`24, 40, M, 40, 64, M, 64, 64, 24, M, 8, 8, 24, M, 24, 24, 48, M`), achieving 98.2% weight reduction, 88.7% MAC reduction, and 19.2x hardware speedup while maintaining >90% CIFAR-10 accuracy.
- **Type**: Both (software + hardware).
- **Files**:
  - `software/`: `VGGNet16.ipynb`, `VGGNet16.pdf` (includes L1 BN-$\gamma$ slimming, KD training, hardware simulation, and exported weights/activations), `analyze_bn_gamma.py`, `models/`, `alpha7_channel_compression_v2.png`, `bn_gamma_analysis.png`. *(Note: `.pth` / `.pth.tar` checkpoints are excluded due to GitHub's file size limit.)*
  - `hardware/verilog/`: unified RTL with `` `define COMPRESSED `` enabled in `param.vh` and `core_tb.v` running all 12 compressed layers + 48x10 FC classifier.
  - `hardware/sim/`: `filelist` and compressed layer vectors (`act_layer*`, `weight_layer*`, `mn_layer*`, `fc_weight.txt`, `fc_bias.txt`).
- **How to run**:
  ```sh
  cd Part3_Alphas/alpha7/hardware/sim
  iveri filelist
  irun
  ```
- **Result**: CIFAR-10 test accuracy **90.22%** (vs 92.14% baseline); weights reduced from 35.47 Mbits to 0.64 Mbits (98.2%), MACs from 219.7M to 24.8M (88.7%), hardware latency from 87.60 ms (9.53M cycles) to 4.57 ms (0.497M cycles, **19.2x speedup**).
