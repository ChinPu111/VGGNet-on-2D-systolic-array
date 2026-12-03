"""Part 2: stimulus and golden files for the 3x3 conv (pad 1) of X0..X3.
Outputs go to tb/dip/data/ as binary text with // headers ($readmemb).
"""

from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
IN_DIR = REPO / "tb" / "dip" / "data" / "input"
OUT_DIR = REPO / "tb" / "dip" / "data"
W_DIR = REPO / "tb" / "core" / "data"

CH = 8
H = W_ = 16
NPIX = H * W_
PH = PW = 18
NPAD = PH * PW
NKIJ = 9
PSUM_BW = 16
ACC_BW = 20


def read_frame(i):
    """x[p][c], p = h*16 + w."""
    vals = [int(l) for l in (IN_DIR / f"X{i}.txt").read_text().split()]
    assert len(vals) == CH * NPIX, f"X{i}.txt: expected {CH*NPIX} values, got {len(vals)}"
    assert all(0 <= v <= 255 for v in vals), f"X{i}.txt: values must be unsigned 8-bit"
    return [[vals[c * NPIX + p] for c in range(CH)] for p in range(NPIX)]


def read_weights():
    """w[kij][o][c], 4-bit signed."""
    s4 = lambda v: v - 16 if v > 7 else v
    w = []
    for k in range(NKIJ):
        path = W_DIR / f"weight_itile0_otile0_kij{k}.txt"
        rows = [l.strip() for l in path.read_text().splitlines() if l.strip() and not l.startswith("#")]
        assert len(rows) == CH, f"{path.name}: expected {CH} rows"
        w.append([[s4(int(r[28 - 4 * c:32 - 4 * c], 2)) for c in range(CH)] for r in rows])
    return w


def pad(x):
    """Zero-pad to 18x18, q = y*18 + x."""
    xp = [[0] * CH for _ in range(NPAD)]
    for p in range(NPIX):
        oy, ox = divmod(p, W_)
        xp[(oy + 1) * PW + (ox + 1)] = list(x[p])
    return xp


def conv3x3(w, x):
    xp = pad(x)
    y = []
    for p in range(NPIX):
        oy, ox = divmod(p, W_)
        acc = [0] * CH
        for k in range(NKIJ):
            ky, kx = divmod(k, 3)
            v = xp[(oy + ky) * PW + (ox + kx)]
            for o in range(CH):
                acc[o] += sum(w[k][o][c] * v[c] for c in range(CH))
        y.append(acc)
    return y


def clip4(v):
    return max(-8, min(7, v))


assert [clip4(v) for v in (-255, -9, -8, -1, 0, 7, 8, 255)] == [-8, -8, -8, -1, 0, 7, 7, 7]


def pack(vals, bits):
    """Lane 0 in the LSBs, MSB first."""
    lo, hi = -(1 << (bits - 1)), (1 << bits) - 1
    for v in vals:
        assert lo <= v <= hi, f"value {v} does not fit in {bits} bits"
    return "".join(format(v & ((1 << bits) - 1), f"0{bits}b") for v in reversed(vals))


def write(name, header, lines):
    path = OUT_DIR / name
    with path.open("w") as f:
        for h in header:
            f.write(f"// {h}\n")
        f.write("\n".join(lines) + "\n")
    print(f"wrote {path.relative_to(REPO)} ({len(lines)} lines)")


def main():
    w = read_weights()
    x = [read_frame(i) for i in range(4)]
    wsrc = "W = squeezed layer (layer8) weight_itile0_otile0_kij0..8.txt"
    act_hdr = ["padded 18x18 frame, one word per padded pixel, row-major (q = y*18 + x), "
               "ch7..ch0, 4 bits each, border = 0"]
    out_hdr = [f"one output pixel per line, row-major (p = h*16 + w), lane7..lane0, {ACC_BW}-bit two's complement"]

    write("W.txt", ["W: 9 kernel positions x 8 rows, row = kij*8 + o (output channel o), "
                    "in-ch7..in-ch0, 4-bit two's complement", wsrc],
          [pack(w[k][o], 4) for k in range(NKIJ) for o in range(CH)])

    # X nibbles
    for i in range(4):
        src = f"source: tb/dip/data/input/X{i}.txt"
        xp = pad(x[i])
        write(f"X{i}_high.txt", [f"X{i} >> 4 (unsigned nibble)", src] + act_hdr,
              [pack([v >> 4 for v in px], 4) for px in xp])
        write(f"X{i}_low.txt", [f"X{i} & 0xF (unsigned nibble)", src] + act_hdr,
              [pack([v & 0xF for v in px], 4) for px in xp])

    # Yref_i = W (*) Xi
    yref = [conv3x3(w, x[i]) for i in range(4)]
    for i in range(4):
        write(f"Yref{i}_golden.txt", [f"Yref{i} = 3x3 conv of W with the full 8-bit X{i} (conventional golden)",
                                      f"source: tb/dip/data/input/X{i}.txt, {wsrc}"] + out_hdr,
              [pack(v, ACC_BW) for v in yref[i]])

    # Y0 = 16 * (W (*) X0_high) + W (*) X0_low
    y0 = yref[0]
    y0_high = conv3x3(w, [[v >> 4 for v in px] for px in x[0]])
    y0_low = conv3x3(w, [[v & 0xF for v in px] for px in x[0]])
    assert all([16 * h + l for h, l in zip(y0_high[p], y0_low[p])] == y0[p] for p in range(NPIX))
    write("Y0_golden.txt", ["Y0 = W (*) X0 = 16*(W (*) X0_high) + (W (*) X0_low), 3x3 conv",
                            f"source: tb/dip/data/input/X0.txt, {wsrc}"] + out_hdr,
          [pack(v, ACC_BW) for v in y0])

    # dXi, Di, Yi = Y0 + Di
    dx_hdr = ["padded 18x18 frame, row-major, ch7..ch0, 4-bit two's complement (signed -8..7), border = 0"]
    for i in (1, 2, 3):
        raw = [[a - b for a, b in zip(pi, p0)] for pi, p0 in zip(x[i], x[0])]
        dx = [[clip4(v) for v in px] for px in raw]
        n_sat = sum(1 for px in raw for v in px if v != clip4(v))
        dsrc = f"source: X{i}.txt - X0.txt, {wsrc}"
        write(f"dX{i}.txt", [f"dX{i} = clip(X{i} - X0, -8, 7)", dsrc] + dx_hdr, [pack(px, 4) for px in pad(dx)])
        d = conv3x3(w, dx)
        write(f"D{i}_golden.txt", [f"D{i} = W (*) dX{i} (accumulated over the 9 kij, debug)", dsrc] + out_hdr,
              [pack(v, ACC_BW) for v in d])
        yi = [[a + b for a, b in zip(y0[p], d[p])] for p in range(NPIX)]
        assert yi == conv3x3(w, [[a + b for a, b in zip(p0, dp)] for p0, dp in zip(x[0], dx)])
        write(f"Y{i}_golden.txt", [f"Y{i} = Y0 + W (*) dX{i} (raw, no ReLU), dX{i} saturated to [-8, 7]", dsrc]
              + out_hdr, [pack(v, ACC_BW) for v in yi])
        rflat = [v for px in raw for v in px]
        print(f"  dX{i}: raw range [{min(rflat)}, {max(rflat)}], saturated {n_sat}/{len(rflat)} "
              f"({100 * n_sat / len(rflat):.2f}%), negative {sum(v < 0 for v in rflat)}")

    flat = [v for px in y0 for v in px]
    print(f"Y0 range: [{min(flat)}, {max(flat)}] ({ACC_BW}-bit signed range: +-{1 << (ACC_BW - 1)})")


if __name__ == "__main__":
    main()
