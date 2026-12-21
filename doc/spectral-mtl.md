# Spectral MTL extension

A plain-ASCII extension of Wavefront `.mtl` for spectral rendering: a material
can carry a reflectance spectrum and an emission spectrum, inline or as a
spectral OpenEXR file. Classic `Kd`/`Ke` RGB values stay as the fallback, and
readers that do not know the extension ignore the new keys.

The extension is independent of [MaterialX-in-MTL](mtlx-mtl.md). A renderer
that evaluates a MaterialX network may also use these keys as the spectral
base color / emission of the surface; a renderer without MaterialX support
uses them directly as a Lambertian reflector and a Lambertian emitter.

## Example

```
newmtl patch_13_blue
Kd 0.03 0.05 0.29                            # RGB fallback
map_Kd_spectral colorchecker/13.BL.exr       # 1x1 or textured reflectance

newmtl lamp
Kd 0 0 0
Ke 1 1 1                                     # RGB fallback
Ke_spectral 380 5 0.0 0.1 0.4 ...            # relative spectral radiance
Ke_spectral_scale 12.0
```

## Keys

| Key | Value | Meaning |
| --- | --- | --- |
| `Kd_spectral` | spectrum | Diffuse reflectance, dimensionless. |
| `map_Kd_spectral` | file | Reflective spectral EXR. Uses the `vt` coordinates of the face, like `map_Kd`. |
| `Ke_spectral` | spectrum | Emission as spectral radiance, W·sr⁻¹·m⁻²·nm⁻¹, emitted from the front face (the side the normal points to). |
| `map_Ke_spectral` | file | Emissive spectral EXR, same units. |
| `Ke_spectral_scale` | number ≥ 0 | Multiplies `Ke_spectral` / `map_Ke_spectral`. Default 1. |

Each key may appear at most once per material. A material may not give both
the inline and the `map_` form of the same quantity.

### Spectrum values

`<start_nm> <step_nm> v0 v1 ... v(n-1)`: `n ≥ 2` samples on a uniform grid,
`v_i` at `start_nm + i·step_nm` nanometres. `start_nm` and `step_nm` are
positive, all numbers are finite, and `n ≤ 4096`. Between samples the
spectrum is linearly interpolated; outside the sampled range it is 0.

### Files

The rest of the line, with leading blanks removed, is a path relative to the
`.mtl` file. The file is an OpenEXR image in the spectral layout of Fichet et
al., JCGT 2021 ([spectral-exr](https://github.com/afichet/spectral-exr)):
channels `T.<λ>nm` for reflective and `S0.<λ>nm` for emissive images. A
1 × 1 image is a constant spectrum. tinyexr reads both layouts
(`exr_spectral_load_*`).

## Subsurface medium

A material may fill the closed surface it is applied to with a scattering
medium (skin, wax, marble). The renderer then follows light inside it with a
random walk; the surface itself is a dielectric interface of index `Ni` (the
standard key, default 1). It is smooth unless the standard PBR key `Pr`
(roughness, default 0) is given: then the outer reflection is a GGX microfacet
lobe of α = Pr², while refraction into the medium stays smooth (spectral_pt in
LightRT).

| Key | Value | Meaning |
| --- | --- | --- |
| `sss_sigma_a_spectral` | spectrum ≥ 0 | Absorption coefficient, m⁻¹. |
| `sss_sigma_s_spectral` | spectrum ≥ 0 | Scattering coefficient, m⁻¹. |
| `sss_g` | number in [−0.999, 0.999] | Henyey–Greenstein anisotropy. Default 0. A renderer may use the reduced coefficient σs(1 − g) with g = 0 instead. |
| `sss_boundary_transmittance_spectral` | spectrum in [0, 1] | Transmittance of a thin layer at the surface (an epidermis, a coat), applied once at every entry and every exit. Default 1. |
| `sss_boundary_reflectance_spectral` | spectrum in [0, 1] | Diffuse reflectance of that layer for light that has crossed the interface: the share it scatters back before reaching the medium. Default 0. |
| `map_sss_boundary_transmittance_spectral`, `map_sss_boundary_reflectance_spectral` | file | The two as reflective spectral EXRs, looked up by the face's `vt`, for a layer that varies over the surface (a skin texture). Exclusive with the inline forms. |
| `sss_unit_m` | number > 0 | Length of one scene unit in metres, so the coefficients apply to scenes not modelled in metres. Default 1. |

`sss_sigma_a_spectral` and `sss_sigma_s_spectral` go together, and the other
`sss_` keys need them. `Kd`/`Kd_spectral` stay as the fallback for renderers
without subsurface transport (for skin: its diffuse albedo).

## Errors

A material whose spectral keys are malformed keeps its classic keys and gets
no spectral data. Loaders report this as a warning, never as a load failure.

## API

The C11 loader keeps the keys in `tobj_material.unknown_params`.
`src/tobj_spectral.h` decodes them:

- `tobj_spectral_parse(m->unknown_params, m->num_unknown_params, &out, &err)`
  fills a `tobj_spectral_material` (`kd`, `map_kd`, `ke`, `map_ke`,
  `ke_scale`, `has_spectral`, and for a medium `has_sss`, `sss_sigma_a`,
  `sss_sigma_s`, `sss_boundary_t`, `sss_boundary_r`, `map_sss_boundary_t`,
  `map_sss_boundary_r`, `sss_g`, `sss_unit_m`), or returns 0 with
  the offending key in `err`.
- `tobj_spectrum_eval(&s, nm)` interpolates a spectrum.
- `tobj_spectral_material_free` releases the sample arrays.

Tests: `tests/spectral_test.c` (`make -C tests check_spectral`). The Lean
specification in `formal/Spectral` proves that every accepted material obeys
the rules above, and `formal/Spectral/tools/diff.sh` checks it against
`tobj_spectral_parse`.
