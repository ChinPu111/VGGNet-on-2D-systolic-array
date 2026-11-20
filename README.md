## Architecture
- core.v
    - core_let.v : control tile, and submodules, calculate address
        - IFIFO.v
        - OFIFO.v
        - mac_array.v
        - sram_ctrl.v
        - param.vh : define ALL your parameters here
    - mem
        - sram_mn.v
        - sram_psum_a.v
        - sram_psum_b.v
        - sram_act.v
        - sram_w.v

## Port 
- asynchronous, active-low reset

## Memory
The array has 32 rows and 32 columns. The input and output FIFOs each have 32 lanes with 32 entries per lane.

| SRAM | Bits per word | Words per bank |
| --- | ---: | ---: |
| Partial sums A and B | 1,024 | 2,048 |
| Activations | 128 | 2,048 |
| Weights | 128 | 73,728 |
| MN coefficients | 1,024 | 16 |

The core testbench repacks the existing eight-lane vectors and zero-fills unused lanes for eight-channel layers.

<img src="doc/mem.png" alt="Memory Floor Plan" width="100%">

## Bit width
| Variable | Bit Width | Note |
| --- | --- | --- |
| `PE.psum` | 19 |
| `sram.psum` | 29 | but store as 32 bits for SRAM alignment | |
| `(MP_int + N).adder` | 29 + M_bw | since P_int(sram.psum) is at most 29 bits |

## Conv
```
// single layer
for u, v
      for tile_o
            for tile_c
                  o = tile_o * col +: col
                  c = tile_c * row +: row
                  load_weight(W[o, c, i, j])
                  psum_c = sum_c(X[c, i+u-p, j+v-p]W[o,c,i,j])
                  psum[o, i, j] += psum_c
SFU()
```
## SFU : Dequant - BN - ReLU - Quant

Want to compute:

```math
x_{\mathrm{int}}' =
\mathrm{clip}_{[0,15]}
\left(
\mathrm{round}
\left(
\frac{
\mathrm{ReLU}\left(a(P_{\mathrm{int}}\Delta_x\Delta_w+b)+d\right)
}{
\Delta_{x'}
}
\right)
\right)
```

On hardware, we do:

```math
\boxed{
x_{\mathrm{int,HW}}' =
\mathrm{clip}_{[0,15]}
\left(
\mathrm{round}
\left(
\frac{MP_{\mathrm{int}}+N}{2^F}
\right)
\right)
}
```

where

```math
a=\frac{\gamma}{\sqrt{\sigma_{\mathrm{run}}^2+\epsilon}},
\qquad
d=\beta-a\mu_{\mathrm{run}},
\qquad
b=\mathrm{bias}
```

```math
M=\mathrm{round}\left(2^F\frac{a\Delta_x\Delta_w}{\Delta_{x'}}\right),
\qquad
N=\mathrm{round}\left(2^F\frac{ab+d}{\Delta_{x'}}\right)
```

- Precompute and record `M` and `N` in Python.
- `F`: Fixed-point fractional precision. This affects the required bit widths of the multiplier and adder for `MP_int + N`.


## MaxPool
For a 2*2 maxpool kernel, to find $max(x_{00},x_{01},x_{10},x_{11})$
1. Find $m_1=max(x_{00},x_{01})$ in the first row, store $m_1$ to the output matrix
2. Find $m_2=max(x_{10},x_{11},m_1)$ in the second row, store $m_2$ to the output matrix

## Testbench
1. Load weight and activation(only layer0) into SRAM
2. Load layer configuration
3. Initiate core computation and wait for DONE signal
4. Read result from SRAM, verify with golden
5. Initiate next layer computation
6. Run entire inference flow: 
  - read in an image and convert to activation
  - read result from the last convolution layer
  - implement fully-connected layer in tb and print the classification result

## VGG16
### On Hardware
```
0  (0): Conv2d(3, 64, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
     SFU
1  (3): Conv2d(64, 64, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
     SFU
   (6): MaxPool2d(kernel_size=2, stride=2, padding=0, dilation=1, ceil_mode=False)
2  (7): Conv2d(64, 128, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
     SFU
3  (10): Conv2d(128, 128, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
      SFU
   (13): MaxPool2d(kernel_size=2, stride=2, padding=0, dilation=1, ceil_mode=False)
4  (14): Conv2d(128, 256, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
      SFU
5  (17): Conv2d(256, 256, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
      SFU
6  (20): Conv2d(256, 256, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
      SFU
   (23): MaxPool2d(kernel_size=2, stride=2, padding=0, dilation=1, ceil_mode=False)
7  (24): Conv2d(256, 8, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
      SFU
8  (27): Conv2d(8, 8, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
      SFU
9  (30): Conv2d(8, 512, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
      SFU
   (33): MaxPool2d(kernel_size=2, stride=2, padding=0, dilation=1, ceil_mode=False)
10 (34): Conv2d(512, 512, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
      SFU
11 (37): Conv2d(512, 512, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
      SFU
12 (40): Conv2d(512, 512, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
      SFU
   (43): MaxPool2d(kernel_size=2, stride=2, padding=0, dilation=1, ceil_mode=False)
   (44): AvgPool2d(kernel_size=1, stride=1, padding=0)
```
### Original
```
VGG(
  (features): Sequential(
    (0): Conv2d(3, 64, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (1): BatchNorm2d(64, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (2): ReLU(inplace=True)
    (3): Conv2d(64, 64, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (4): BatchNorm2d(64, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (5): ReLU(inplace=True)
    (6): MaxPool2d(kernel_size=2, stride=2, padding=0, dilation=1, ceil_mode=False)
    (7): Conv2d(64, 128, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (8): BatchNorm2d(128, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (9): ReLU(inplace=True)
    (10): Conv2d(128, 128, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (11): BatchNorm2d(128, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (12): ReLU(inplace=True)
    (13): MaxPool2d(kernel_size=2, stride=2, padding=0, dilation=1, ceil_mode=False)
    (14): Conv2d(128, 256, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (15): BatchNorm2d(256, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (16): ReLU(inplace=True)
    (17): Conv2d(256, 256, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (18): BatchNorm2d(256, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (19): ReLU(inplace=True)
    (20): Conv2d(256, 256, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (21): BatchNorm2d(256, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (22): ReLU(inplace=True)
    (23): MaxPool2d(kernel_size=2, stride=2, padding=0, dilation=1, ceil_mode=False)
    (24): Conv2d(256, 512, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (25): BatchNorm2d(512, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (26): ReLU(inplace=True)
    (27): Conv2d(512, 512, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (28): BatchNorm2d(512, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (29): ReLU(inplace=True)
    (30): Conv2d(512, 512, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (31): BatchNorm2d(512, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (32): ReLU(inplace=True)
    (33): MaxPool2d(kernel_size=2, stride=2, padding=0, dilation=1, ceil_mode=False)
    (34): Conv2d(512, 512, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (35): BatchNorm2d(512, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (36): ReLU(inplace=True)
    (37): Conv2d(512, 512, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (38): BatchNorm2d(512, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (39): ReLU(inplace=True)
    (40): Conv2d(512, 512, kernel_size=(3, 3), stride=(1, 1), padding=(1, 1), bias=False)
    (41): BatchNorm2d(512, eps=1e-05, momentum=0.1, affine=True, track_running_stats=True)
    (42): ReLU(inplace=True)
    (43): MaxPool2d(kernel_size=2, stride=2, padding=0, dilation=1, ceil_mode=False)
    (44): AvgPool2d(kernel_size=1, stride=1, padding=0)
  )
  (classifier): Linear(in_features=512, out_features=10, bias=True)
)
```
## TO BE DISCUSSED
### PE
- Multiple Register w/ internal acc
