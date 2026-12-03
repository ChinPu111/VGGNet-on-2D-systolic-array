"""Part 2 Step 6: hardware Yi (+YOUT dump) vs W (*) Xi: max |err|, MSE, SQNR, dX saturation.
Usage: python3 python/dip/analyze_dip.py --hw-dir <dir>
"""

import argparse
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_dip_data import ACC_BW, CH, NPIX, conv3x3, read_frame, read_weights  # noqa: E402


def read_hw(path):
    rows = [l.strip() for l in Path(path).read_text().splitlines()
            if l.strip() and not l.startswith("//")]
    assert len(rows) == NPIX, f"{path}: expected {NPIX} lines, got {len(rows)}"
    assert all(set(r) <= {"0", "1"} and len(r) == CH * ACC_BW for r in rows), \
        f"{path}: unknown (x/z) or malformed values in the hardware output"
    sx = lambda v: v - (1 << ACC_BW) if v >= (1 << (ACC_BW - 1)) else v
    return [[sx(int(r[len(r) - ACC_BW * (o + 1):len(r) - ACC_BW * o], 2)) for o in range(CH)] for r in rows]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--hw-dir", required=True, help="directory written by the testbench with +YOUT=<dir>")
    args = ap.parse_args()

    w = read_weights()
    x = [read_frame(i) for i in range(4)]

    print(f"Step 6: hardware Yi vs reference W (*) Xi (3x3 conv, full 8-bit Xi), "
          f"{NPIX} pixels x {CH} channels per frame\n")
    print(f"{'frame':>5} | {'max |err|':>9} | {'MSE':>8} | {'SQNR [dB]':>10} | "
          f"{'dX saturated':>16} | {'raw dX range':>12}")
    print("-" * 76)
    for i in range(4):
        y_hw = read_hw(Path(args.hw_dir) / f"Y{i}_hw.txt")
        y_ref = conv3x3(w, x[i])
        err = [h - r for ph, pr in zip(y_hw, y_ref) for h, r in zip(ph, pr)]
        ref = [r for pr in y_ref for r in pr]
        sig = sum(r * r for r in ref)
        noise = sum(e * e for e in err)
        mse = noise / len(err)
        sqnr = "inf" if noise == 0 else f"{10 * math.log10(sig / noise):.2f}"
        if i == 0:
            sat, rng = "-", "(reference)"
        else:
            d = [a - b for pi, p0 in zip(x[i], x[0]) for a, b in zip(pi, p0)]
            n_sat = sum(1 for v in d if v < -8 or v > 7)
            sat = f"{n_sat}/{len(d)} ({100 * n_sat / len(d):.2f}%)"
            rng = f"[{min(d)}, {max(d)}]"
        print(f"   Y{i} | {max(abs(e) for e in err):>9} | {mse:>8.4g} | {sqnr:>10} | {sat:>16} | {rng:>12}")
    print("\nSQNR = inf means the hardware Yi equals W (*) Xi exactly (zero error).")


if __name__ == "__main__":
    main()
