# Spectral MTL: Lean 4 specification

The normative reading of the spectral `.mtl` extension
([`spectral-mtl.md`](../../doc/spectral-mtl.md)) for the key/value pairs of
one material. The C implementation is `src/tobj_spectral.{h,c}`
(`tobj_spectral_parse`). The package has no dependencies (core Lean only).

| Module | Contents |
| --- | --- |
| `SpectralMtl/Number.lean` | Numbers: the decimal subset of `strtod` (`lexNumber`) as exact decimals `m·10^e` (`Dec`), and `next_number` (`nextNumber`). |
| `SpectralMtl/Model.lean` | `parseSpectrum` (`tobj_spectrum_parse`), the per-key `apply`, the key loop `step`, the cross-key rules `crossCheck`, and `parse`. A failure carries the key and the message that C reports. |
| `SpectralMtl/Sound.lean` | `WellFormed`, the rules of the document, and `parse_sound`: every material `parse` accepts is `WellFormed`. |
| `SpectralMtl/Dump.lean` | The dump shared with `tests/spectral_dump.c`. |
| `SpectralMtl/Tests.lean` | Kernel-checked examples (`decide +kernel`). |
| `SpectralMtl/Audit.lean` | Axiom audit. |
| `Main.lean` | The `spectralmtl` reference executable. |

## Build and check

```sh
cd formal/Spectral
lake build                                # spec, proof, tests, spectralmtl
lake env lean SpectralMtl/Audit.lean      # propext / Classical.choice / Quot.sound only
sh tools/diff.sh 2000                     # Lean vs C (ASan+UBSan): fixtures + 2000 random files
```

The input of both dumps is one `key<TAB>value` per line, with `newmtl NAME`
starting each material. Both print every number exactly, as `q*2^x` with `q`
odd. `tools/gen.py` generates materials from:

- dyadic literals that binary64 holds exactly;
- malformed tokens;
- unknown and duplicate keys;
- blank, tab and CR variants;
- occasionally a spectrum of 4096 or 4097 samples.

Every C error message is exercised.

## Numbers: model vs C

The model reads a number as the exact decimal it writes, and compares it
exactly. C rounds it to binary64 first, so the two can differ only for a
literal that rounds onto or across a range bound (`sss_g` ±0.999,
`sss_unit_m` 1e±300). Two C behaviours are not part of the specification:

- C accepts hexadecimal floats (`0x1p3`) through `strtod`, and the model rejects them;
- C rejects literals that overflow or underflow binary64 (`ERANGE`), and the model accepts them.

The generator avoids all of these.
