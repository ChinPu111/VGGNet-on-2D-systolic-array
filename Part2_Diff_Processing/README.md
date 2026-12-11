# Part2_Diff_Processing

Project Part 2: differential input processing for video frames.

## Design Overview

- **Where $\Delta X_i$ is computed**: $\Delta X_i = \text{clip}(X_i - X_0, -8, 7)$ is computed in Python (`sim/gen_dip_data.py`, emulating the host/DRAM) and loaded into `xmem` as 4-bit signed values. Cost: the host does one subtract and clip per value, and sends 3 $\Delta X$ frames instead of 6 nibble frames ($X_1 \sim X_3$, high + low).
- **Hardware changes**:
  - **PE/MAC**: `act_signed` mode signal so the 4-bit PE supports both unsigned activations ($X_0$ high/low nibbles) and 4-bit signed $\Delta X_i$.
  - **SFP & Memory**: `Y0 = (P_high << 4) + P_low`, stored in a dedicated 20-bit Y bank (`sram_160b_w2048.v`), then $Y_i = Y_0 + W \circledast \Delta X_i$. The SFP accumulates all 9 `kij`. The outputs go down to -37487, which does not fit in 16 bits, so the accumulator and the Y bank are 20 bits.
  - **Control**: for each `kij`, $W$ is loaded once and stays in the PEs for all 5 passes ($X_{0,\text{high}}$, $X_{0,\text{low}}$, $\Delta X_1$, $\Delta X_2$, $\Delta X_3$). This is repeated for the 9 `kij` of the 3x3 kernel. The testbench sequences the passes through `inst`, which is widened to 38 bits for Part 2 control.

## Simulation & Files (`sim/`)

Run from `sim/`:
```sh
cd Part2_Diff_Processing/sim
iveri filelist
irun
```
This runs the conventional and the differential method and prints:
- the number of passes of both methods
- the number of pixels that differ from the expected output, for both methods
- the accuracy of the differential output against the conventional output (max error, MSE, SQNR) and the fraction of dX values that saturate at 4 bits

Optional, for more information:
```sh
irun +DETAIL                   # also print the cycle counts and the number of W loads
irun +VCD                      # dump the waveform
```

Python scripts, also from `sim/`:
```sh
python3 gen_dip_data.py        # regenerates the stimulus and expected output
python3 analyze_dip.py         # same accuracy analysis in Python
```

### File Naming Mapping
- `input/X0.txt` ~ `input/X3.txt`: provided 8-bit unsigned input frames.
- `weight_kij0.txt` ~ `weight_kij8.txt`: weights $W$ of the 3x3 layer (8 in-ch, 8 out-ch), same as Part 1.
- `X0_high.txt`, `X0_low.txt`, `dX1.txt`, `dX2.txt`, `dX3.txt`: stimulus files (`X1_high/low` ~ `X3_high/low` are also included for conventional comparison).
- `Y0_golden.txt` ~ `Y3_golden.txt`: expected output of the differential method.
- `Yref0_golden.txt` ~ `Yref3_golden.txt`: expected output of the conventional method (full 8-bit $X_i$).
- `gen_dip_data.py`, `analyze_dip.py`: Python scripts to generate vectors and run the accuracy analysis.

## Result Summary

- **Passes**:
  - Conventional: **8 passes per $W$** (4 frames × 2 nibbles), **72 passes total** across all 9 $W$.
  - Differential: **5 passes per $W$** ($X_0$ high/low + $\Delta X_1 \sim \Delta X_3$), **45 passes total** across all 9 $W$.
- **Accuracy** (differential $Y_i$ vs the conventional result, $W \circledast X_i$ with the full 8-bit $X_i$):
  - $Y_0$: max error 0, MSE 0, SQNR inf
  - $Y_1 \sim Y_3$: max error 0, MSE 0, SQNR inf, saturated $\Delta X_i$ = 0 / 2048 (0%)
  - No $\Delta X_i$ saturates, so the two methods give identical outputs.
