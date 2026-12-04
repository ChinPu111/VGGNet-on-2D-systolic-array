# Part 2: generate stimulus and golden files for the 3x3 conv of X0~X3
# output: tb/dip/data/*.txt (binary, for $readmemb)

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
IN_DIR = ROOT / "tb/dip/data/input"
OUT_DIR = ROOT / "tb/dip/data"
W_DIR = ROOT / "tb/core/data"

CH = 8
NPIX = 16 * 16
PW = 18          # padded width
NKIJ = 9
ACC_BW = 20


def read_frame(i):
    # file is channel-first, return x[pixel][ch]
    vals = [int(v) for v in (IN_DIR / f"X{i}.txt").read_text().split()]
    return [[vals[c * NPIX + p] for c in range(CH)] for p in range(NPIX)]


def read_weights():
    # w[kij][o][c], 4-bit signed
    w = []
    for k in range(NKIJ):
        lines = (W_DIR / f"weight_itile0_otile0_kij{k}.txt").read_text().split()
        rows = [l for l in lines if not l.startswith("#")]
        kij = []
        for r in rows:
            v = [int(r[28 - 4 * c:32 - 4 * c], 2) for c in range(CH)]
            kij.append([x - 16 if x > 7 else x for x in v])
        w.append(kij)
    return w


def pad(x):
    xp = [[0] * CH for _ in range(PW * PW)]
    for p in range(NPIX):
        y, xx = p // 16, p % 16
        xp[(y + 1) * PW + xx + 1] = x[p]
    return xp


def conv3x3(w, x):
    xp = pad(x)
    out = []
    for p in range(NPIX):
        y, xx = p // 16, p % 16
        acc = [0] * CH
        for k in range(NKIJ):
            v = xp[(y + k // 3) * PW + xx + k % 3]
            for o in range(CH):
                acc[o] += sum(w[k][o][c] * v[c] for c in range(CH))
        out.append(acc)
    return out


def pack(vals, bits):
    # lane 0 in the LSBs
    return "".join(format(v & ((1 << bits) - 1), f"0{bits}b") for v in reversed(vals))


def write(name, header, lines):
    with open(OUT_DIR / name, "w") as f:
        f.write(f"// {header}\n")
        f.write("\n".join(lines) + "\n")


def main():
    w = read_weights()
    x = [read_frame(i) for i in range(4)]

    write("W.txt", "W, row = kij*8 + out-ch, in-ch7..in-ch0",
          [pack(w[k][o], 4) for k in range(NKIJ) for o in range(CH)])

    for i in range(4):
        write(f"X{i}_high.txt", f"X{i} >> 4, padded 18x18", [pack([v >> 4 for v in px], 4) for px in pad(x[i])])
        write(f"X{i}_low.txt", f"X{i} & 0xF, padded 18x18", [pack([v & 15 for v in px], 4) for px in pad(x[i])])

    # conventional golden: conv with the full 8-bit X
    yref = [conv3x3(w, x[i]) for i in range(4)]
    for i in range(4):
        write(f"Yref{i}_golden.txt", f"W conv X{i} (8-bit)", [pack(v, ACC_BW) for v in yref[i]])

    y0 = yref[0]
    write("Y0_golden.txt", "Y0 = W conv X0", [pack(v, ACC_BW) for v in y0])

    for i in (1, 2, 3):
        diff = [[a - b for a, b in zip(pi, p0)] for pi, p0 in zip(x[i], x[0])]
        dx = [[max(-8, min(7, v)) for v in px] for px in diff]
        d = conv3x3(w, dx)
        yi = [[a + b for a, b in zip(y0[p], d[p])] for p in range(NPIX)]

        write(f"dX{i}.txt", f"dX{i} = clip(X{i} - X0, -8, 7), padded 18x18", [pack(px, 4) for px in pad(dx)])
        write(f"D{i}_golden.txt", f"D{i} = W conv dX{i}", [pack(v, ACC_BW) for v in d])
        write(f"Y{i}_golden.txt", f"Y{i} = Y0 + D{i}", [pack(v, ACC_BW) for v in yi])

        flat = [v for px in diff for v in px]
        n_sat = sum(1 for v in flat if v < -8 or v > 7)
        print(f"dX{i}: range [{min(flat)}, {max(flat)}], saturated {n_sat}/{len(flat)}")


if __name__ == "__main__":
    main()
