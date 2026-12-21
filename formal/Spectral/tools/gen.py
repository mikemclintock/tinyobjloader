#!/usr/bin/env python3
"""Random spectral .mtl key/value files for tools/diff.sh (seeded: gen.py SEED).

Accepted literals are dyadic and exactly representable in binary64, and none
lies near a range bound, so the Lean model (exact decimals) and the C loader
(binary64) must agree byte for byte. Hexadecimal floats and literals that
overflow or underflow binary64 are left out (formal/Spectral/README.md)."""
import random
import sys

KEYS = ["Kd_spectral", "Ke_spectral", "map_Kd_spectral", "map_Ke_spectral",
        "Ke_spectral_scale", "sss_sigma_a_spectral", "sss_sigma_s_spectral",
        "sss_boundary_transmittance_spectral", "sss_boundary_reflectance_spectral",
        "map_sss_boundary_transmittance_spectral", "map_sss_boundary_reflectance_spectral",
        "sss_g", "sss_unit_m"]
OTHER = ["Kd", "Ns", "map_Kd", "kd_spectral", "Kd_spectral_", "sss", ""]
DYADIC = ["0", "-0", "1", "2", "380", "5", "400", "0.5", ".5", "5.", "0.25", "0.125",
          "1.5", "-0.5", "-1", "+3", "12.5e-1", "5e-1", "1E2", "2.5e+1", "0.0625",
          "1000", "0.75", "-2.25", "1e0", "0.875", "3", "0.9375", "-0.9375", "6.25e-2"]
BAD = ["nan", "inf", "-inf", "x", "1e", "1e+", ".", "-", "+", "1..2", "1.2.3", "0x",
       "1,5", "abc", "1e2x", "--1"]
BLANK = [" ", "  ", "\t", " \t", "\r", " \r"]


def num(r):
    return r.choice(BAD) if r.random() < 0.06 else r.choice(DYADIC)


def spectrum(r):
    n = r.choice([0, 1, 2, 2, 3, 4, 6])
    if r.random() < 0.01:
        n = r.choice([4096, 4097])
    toks = [num(r) for _ in range(2 + n)]
    if r.random() < 0.5:
        toks[0], toks[1] = r.choice(["380", "400", "1", "0.5"]), r.choice(["5", "0.5", "10", "400"])
    if r.random() < 0.3:  # in [0, 1] for the boundary keys
        toks[2:] = [r.choice(["0", "0.5", "1", "0.25", "0.125", "0.75"]) for _ in toks[2:]]
    return sep(r).join(toks)


def sep(r):
    return r.choice([" ", " ", " ", "  ", "\t", " \t "])


def value(r, key):
    u = r.random()
    if key.startswith("map_"):
        return r.choice(["a.exr", " a.exr", "\tdir/b c.exr ", "", " ", " \t", "x"])
    if key in ("sss_g", "sss_unit_m", "Ke_spectral_scale"):
        if u < 0.7:
            return r.choice(["", " "]) + num(r) + r.choice(["", " ", "\t", "\r"])
        return sep(r).join(num(r) for _ in range(r.choice([0, 2, 3])))
    return r.choice(["", " "]) + spectrum(r) + r.choice(["", " ", "\r", "\t"])


def material(r, i):
    lines = [f"newmtl m{i}"]
    sss = r.random() < 0.5
    keys = []
    if sss:
        keys += ["sss_sigma_a_spectral", "sss_sigma_s_spectral"]
    keys += r.sample(KEYS, r.randint(0, 4))
    if r.random() < 0.1:
        keys.append(r.choice(KEYS))  # a duplicate, sometimes
    if r.random() < 0.3:
        keys.append(r.choice(OTHER))
    r.shuffle(keys)
    for k in keys:
        lines.append(k + "\t" + value(r, k) if r.random() < 0.97 else k)
    return lines


def main():
    r = random.Random(int(sys.argv[1]) if len(sys.argv) > 1 else 0)
    out = []
    for i in range(r.randint(1, 12)):
        out += material(r, i)
    sys.stdout.write("\n".join(out) + "\n")


if __name__ == "__main__":
    main()
