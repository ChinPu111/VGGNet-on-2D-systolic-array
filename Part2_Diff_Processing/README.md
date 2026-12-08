# Part2_Diff_Processing

Project Part 2: differential input processing for video frames.

## Design Overview

- **Where $\Delta X_i$ is computed**: $\Delta X_i = \text{clip}(X_i - X_0, -8, 7)$ is computed in Python (`sim/gen_dip_data.py`, emulating the host/DRAM) and loaded into `xmem` as 4-bit signed nibbles, instead of sending 6 nibble frames ($X_1 \sim X_3$ high + low).
- **Hardware changes**:
  - **PE/MAC**: `act_signed` mode signal so the 4-bit PE supports both unsigned activations ($X_0$ high/low nibbles) and 4-bit signed $\Delta X_i$.
  - **SFP & Memory**: `Y0 = (P_high << 4) + P_low`, stored in a dedicated 20-bit Y bank (`sram_160b_w2048.v`), then $Y_i = Y_0 + W \circledast \Delta X_i$.
  - **Control**: `kij` outer loop loads $W$ once per `kij` (9 times total, never reloaded between frames) and runs 5 passes per `kij` ($X_{0,\text{high}}$, $X_{0,\text{low}}$, $\Delta X_1$, $\Delta X_2$, $\Delta X_3$). `inst` is widened to 38 bits for Part 2 control.

## Simulation & Files (`sim/`)

Run from `sim/`:
```sh
cd Part2_Diff_Processing/sim
iveri filelist
irun
```
(By default, `core_tb.v` runs both the differential method and the conventional baseline comparison; pass `+NOCOMPARE` to skip the conventional baseline.)

### File Naming Mapping
- `input/X0.txt` ~ `input/X3.txt`: provided 8-bit unsigned input frames.
- `W.txt`: weights for the 3x3 layer (8 in-ch, 8 out-ch).
- `X0_high.txt`, `X0_low.txt`, `dX1.txt`, `dX2.txt`, `dX3.txt`: stimulus files (`X1_high/low` ~ `X3_high/low` are also included for conventional comparison).
- `Y0_golden.txt` ~ `Y3_golden.txt`, `D1_golden.txt` ~ `D3_golden.txt`, `Yref0_golden.txt` ~ `Yref3_golden.txt`: expected outputs.
- `gen_dip_data.py`, `analyze_dip.py`: Python scripts to generate vectors and run the accuracy analysis.

## Result Summary

- **Passes**:
  - Conventional: **8 passes per $W$** (4 frames × 2 nibbles), **72 passes total** across all 9 $W$.
  - Differential: **5 passes per $W$** ($X_0$ high/low + $\Delta X_1 \sim \Delta X_3$), **45 passes total** across all 9 $W$.
- **Accuracy** (hardware $Y_i$ vs full 8-bit $W \circledast X_i$):
  - $Y_0$: max error 0, MSE 0, SQNR inf
  - $Y_1 \sim Y_3$: max error 0, MSE 0, SQNR inf, saturated $\Delta X_i$ = 0 / 2048 (0%)
