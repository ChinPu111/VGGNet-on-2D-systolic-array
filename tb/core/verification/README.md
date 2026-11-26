# Part 1 and +alpha verification

This folder supplies the vector mapping, independent integer audit, production
ModelSim runners, and explicitly labelled controller self-tests for
`../core_tb_v2.tb` and `../core_alpha.tb`. No RTL or original data is modified.
`core_part2_.tb` is a separate differential-frame test and is unchanged here.

## What the data files mean

For convolution block **L**, use:

| Role | Source | Representation |
| --- | --- | --- |
| Input activation | `data/act_layerL_in.txt` | Eight unsigned 4-bit channels in each 32-bit word |
| Weights | `data/weight_layerL.txt` | Eight signed 4-bit input-channel weights in each 32-bit word |
| Fused BN/requantization parameters | `data/mn_layerL.txt` | Eight channel pairs in 256 bits; signed M14/N18 per pair |
| Expected postprocessed output, L < 12 | `data/act_layer(L+1)_in.txt` | Quantized output after this block's BN/ReLU/rounding/clipping and optional pooling |
| Expected final block output | `data/act_layer12_out.txt` | Quantized output after block 12's pooling |

Paths in the table are relative to `tb/core`. The exact dimensions, pooling,
word counts, hashes, and file-to-file relationships for all 12 layers are in
[`generated/data_map.csv`](generated/data_map.csv) and
[`generated/data_map.json`](generated/data_map.json).

Packing is tile-major: activation words are `[channel tile, y, x]`, with channel
0 in the least-significant nibble. Weights are `[kernel position, output tile,
input tile, output lane]`, with input channel 0 in the least-significant nibble.
For each output channel, an MN pair is `{M[13:0], N[17:0]}`. Channel 0 is the
least-significant 32-bit pair in an MN word. M and N are both signed.

The independently verified integer transform is:

```text
P = signed-weight 3x3 convolution(unsigned input), stride 1, zero padding 1
Q = clamp((M*P + N + 2^11) arithmetic-shift-right 12, 0, 15)
output = 2x2 max pool(Q) when configured, otherwise Q
```

All 12 checked-in layer transitions match this transform exactly: **zero packed
word mismatches** at F=12. This proves integer-file consistency. It does not
certify the final trained checkpoint, classifier accuracy, floating prehook
equivalence, or an RTL implementation.

### Legacy tile versus the native squeezed layer

`activation_tile0.txt` is a valid **different** activation sample. Its 6x6 padded
tile differs from the padded native `act_layer8_in.txt` in **nine packed words**.
Its matching `out.txt` is internally consistent with that legacy sample. The
nine split `weight_itile0_otile0_kij*.txt` files equal `weight_layer8.txt`.
Do not combine the legacy tile with the native next-layer golden.

The default revised Part 1 test now uses:

```text
act_layer8_in.txt --host zero-padding 4x4->6x6--> xmem
weight_layer8.txt -----------------------------> PE weights
generated/layer8_acc_address.txt --------------> accumulation schedule
generated/layer8_raw.txt ----------------------> raw signed psum golden
generated/layer8_relu_raw.txt -----------------> unscaled ReLU psum golden
mn_layer8.txt + act_layer9_in.txt --------------> host integer mapping check
```

The raw/ReLU psum goldens are 16 vectors of eight **16-bit** lanes (128-bit
words). `act_layer9_in.txt` is 16 vectors of eight **4-bit** next-layer codes
(32-bit words). These are different numerical stages and are not interchangeable.
The Part 1 mapping check applies M/N to **actual** raw hardware sums on the host;
it is not a claim that the basic SFU performs requantization. `core_alpha.tb`
checks the hardware postprocessing against the next-layer file.

## Regenerate and audit the references

From the repository root, with Python and NumPy available:

```text
python tb/core/verification/prepare_data.py
```

This strictly checks widths/counts/known bits, independently computes all 12
layers, verifies each golden, records source SHA256 hashes, and writes the small
derived files under `verification/generated`. It leaves source data unchanged
and fails if the selected fixed-point settings do not reproduce the goldens.
Use `--fraction-bits N` only when the model export and hardware both change.

## Part 1 driver

Compile as SystemVerilog. Top: `core_tb`. The filename remains `core_tb_v2.tb`.
Default `+DATASET=layer8` now reads the coherent native set above. Existing
`+DATA_DIR`, `+INPUT`, `+WEIGHTS`, `+GOLDEN`, `+RAW_GOLDEN`, and `+ACC_ADDR`
overrides remain available. `+VECTOR_DIR` selects the generated-file directory.

`+DATASET=legacy` explicitly selects the old padded tile/split weights/out.txt
convention. In that mode `+INPUT` expects 36 padded words; in native mode it
expects 16 unpadded words. `+BASIC_ONLY` is always a partial-coverage run.

The writeback proposal is unchanged: `inst[5:4]` = 00 OFIFO, 01 raw SFU, 10 ReLU.
The current basic RTL does not implement the latter two choices. Full Part 1
correctly fails `SFU_RAW_WRITEBACK` until the RTL owner supplies that path.

From the ModelSim console, use Tcl **source**, not `do`:

```tcl
source {/absolute/path/to/tb/core/verification/run_part1.do}
```

For the supported basic path only:

```tcl
set EXTRA_ARGS [list +BASIC_ONLY]
source {/absolute/path/to/tb/core/verification/run_part1.do}
```

Runners are batch scripts and exit ModelSim with a nonzero status on failure.
Default results go under ignored `verification/simulation`. Optional variables
are `REPO_ROOT`, `DATA_DIR`, `VECTOR_DIR`, `RESULT_DIR`, `EXTRA_ARGS`, `PARAMETERS`.

## +alpha integration driver

`core_alpha.tb`, top **core_alpha_tb**, targets the documented multi-layer
interface, not the basic instruction interface:

```text
core(clk, rst_n, start, done,
     cfg_in_ch[2:0], cfg_on_ch[2:0], cfg_width[5:0], cfg_pool_en)
channel code: 8->0, 64->1, 128->2, 256->3, 512->4
```

The host hooks expect `dut.sram_act_inst.mem`, `dut.sram_w_inst.mem`, and
`dut.sram_mn_inst.mem`, as in the team's main-branch testbench. With no host bus
in this interface, testbench initialization of those SRAMs emulates the host.
Only the first selected layer's input is initialized. Later inputs are always
the preceding **computed** SRAM outputs, checked before starting the next layer.
No golden is copied into DUT memory and no output or DONE is forced.

The driver checks:

- All 12 layer shapes, weight/MN counts, output sizes and pooling settings.
- Exact per-layer postprocessed output against the next-layer golden.
- Input tiling, output tiling, and cases requiring both; all output words and
  channels must match, so omitted tile contributions are detected.
- Fused signed M/N, rounding, clipping/ReLU, and pooling through the goldens.
- Exactly one initial activation load and uninterrupted chaining without reset.
- A known low DONE when START is accepted, a one-cycle START pulse, a known
  completion signal, and bounded layer/global execution time.

F must be 12 in both hardware and the references. Use wide signed accumulation
and multiplication in RTL; Part 1's 16-bit psum width does not cover general
512-channel tiled layers. Coverage counts describe configured test cases, not
internal RTL code/toggle coverage.

The current `main` core exposes the intended ports but contains empty/unwired
instances; some SRAM templates also need RTL-owner repairs. The basic branch's
instruction core is incompatible. No testbench change makes either an alpha
hardware pass. The real integration run requires the RTL team's completed
start/done design and verified compile file list:

```tcl
set RTL_SOURCES [list {/path/to/completed/core.v} {/path/to/other-required-files.v}]
# Add include paths/options if the real design needs them:
# set VLOG_ARGS [list +incdir+/path/to/rtl]
source {/absolute/path/to/tb/core/verification/run_alpha.do}
```

This runner defines `ALPHA_TEAM_CORE` and compiles only those real sources.
It never includes the fixtures. Until RTL is available, structural validation
works independently:

```tcl
set DATA_CHECK_ONLY 1
source {/absolute/path/to/tb/core/verification/run_alpha.do}
```

That reports `PASS_DATA_SHAPES_ONLY`, never `PASS_ALPHA`. The Python audit above
is the separate **numerical** reference check. `+FIRST_LAYER=N` / `+LAST_LAYER=M`
can isolate layers; successful partial hardware runs report `PASS_ALPHA_SUBSET`.
Only a successful complete real suite with all feature cases can assert
`alpha_completed=1`. The supported sequence begins with recorded block-1 input
(after Conv0); it does not include the classifier or prove full-image accuracy.

Alpha outputs are `alpha_summary.csv`, `alpha_layers.csv`, and the actual
packed `actual_layerL.txt` results. These and waveform/build files are ignored.

## Validation and interpretation

```text
python tb/core/verification/verify_tests.py --modelsim-bin F:/modelsim_ase/win32aloem
```

All **21 expected outcomes** pass in ModelSim 2020.1, with zero compile errors
and warnings. Actual basic RTL passes 932 native comparisons (916 old checks
plus 16 next-layer host mapping checks); legacy mode still passes 916.
Actual full Part 1 still fails the missing SFU writeback, as required.

Self-tests are separate and labelled `PASS_TB_CONTRACT`. The Part 1 fixture
emulates the pending write mux using actual SFU data. The alpha fixture is an
independent small scalar convolution core that computes from its SRAM inputs,
weights and M/N without reading any golden. Its four synthetic layers exercise
input/output tiling, signed affine parameters, rounding, clipping, pooling on
and off, and three layer transitions. Mutation tests detect skipped input/output
tiles, wrong M/N/sign/rounding, bad pooling, corrupted chaining/goldens, short
files, stalled/unknown DONE, and wrong Part 1 writeback sources.

Fixtures are under `fixtures/`, are never compiled by the production runners,
and require `+TB_SELF_TEST`. Self-tests never assert `part1_completed` or
`alpha_completed`. They validate the controller/checker, not the group's RTL,
and their latency is not a hardware performance result. RTL hashes are checked
before and after the regression. Training/prehook validation, final checkpoint
provenance, Part 2, FPGA results, and presentation/report remain separate work.
