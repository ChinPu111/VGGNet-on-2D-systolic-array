# Part2_Diff_Processing/verilog

All design files for Part 2 and the testbench `core_tb.v`, listed in `../sim/filelist`.

Changed or added for Part 2:
- `cell/mac.v`: `a_signed` selects unsigned (X0 nibbles) or signed (dX) activation
- `cell/mac_tile.v`, `cell/mac_row.v`, `mac_array.v`: pass the signed bit along with the instruction
- `sfp.v`: shift-and-add for the X0 nibbles, 20-bit accumulator, raw output without ReLU
- `mem/sram_160b_w2048.v`: new Y bank, stores Y0, W conv dX and Y1 ~ Y3
- `corelet.v`: connects the new signals
- `core.v`: adds the Y bank, `inst` is 38 bits (`[37:34]` for Part 2, all 0 = Part 1 behavior)
- `core_tb.v`: Part 2 testbench
