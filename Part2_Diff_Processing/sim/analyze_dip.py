# Part 2 accuracy: hardware Yi vs W conv Xi (full 8-bit Xi)
# usage: python3 python/dip/analyze_dip.py --hw-dir <dir from +YOUT>

import argparse
import math

from gen_dip_data import ACC_BW, CH, NPIX, conv3x3, read_frame, read_weights


def read_hw(path):
    rows = [l for l in open(path).read().split() if not l.startswith("//")]
    out = []
    for r in rows:
        px = []
        for o in range(CH):
            v = int(r[len(r) - ACC_BW * (o + 1):len(r) - ACC_BW * o], 2)
            if v >= 1 << (ACC_BW - 1):
                v -= 1 << ACC_BW
            px.append(v)
        out.append(px)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--hw-dir", required=True)
    args = ap.parse_args()

    w = read_weights()
    x = [read_frame(i) for i in range(4)]

    print("frame | max err |  MSE | SQNR (dB) | dX saturated")
    for i in range(4):
        hw = read_hw(f"{args.hw_dir}/Y{i}_hw.txt")
        ref = conv3x3(w, x[i])
        err = [h - r for ph, pr in zip(hw, ref) for h, r in zip(ph, pr)]
        sig = sum(r * r for pr in ref for r in pr)
        noise = sum(e * e for e in err)
        sqnr = "inf" if noise == 0 else f"{10 * math.log10(sig / noise):.2f}"

        if i == 0:
            sat = "-"
        else:
            d = [a - b for pi, p0 in zip(x[i], x[0]) for a, b in zip(pi, p0)]
            n = sum(1 for v in d if v < -8 or v > 7)
            sat = f"{n}/{len(d)}"
        print(f"   Y{i} | {max(abs(e) for e in err):7} | {noise / len(err):4g} | {sqnr:>9} | {sat}")


if __name__ == "__main__":
    main()
