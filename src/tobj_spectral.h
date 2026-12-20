/*
 * tobj_spectral — spectral material extension for Wavefront .mtl (C11).
 *
 * Decodes the `Kd_spectral`, `map_Kd_spectral`, `Ke_spectral`,
 * `map_Ke_spectral` and `Ke_spectral_scale` keys of a material, and the
 * subsurface medium keys `sss_sigma_a_spectral`, `sss_sigma_s_spectral`,
 * `sss_g`, `sss_boundary_transmittance_spectral`,
 * `sss_boundary_reflectance_spectral` (or their `map_` forms) and `sss_unit_m`. The loader
 * already keeps unknown keys in `tobj_material.unknown_params`; this module
 * only interprets them, so classic readers ignore the extension and keep the
 * RGB `Kd`/`Ke` fallback. See doc/spectral-mtl.md for the format.
 *
 * Requires libc (malloc). MIT license, same as tinyobjloader.
 */
#ifndef TOBJ_SPECTRAL_H_
#define TOBJ_SPECTRAL_H_

#include <stddef.h>

#include "tiny_obj_c.h"

#ifdef __cplusplus
extern "C" {
#endif

/* A spectrum sampled on a uniform grid: values[i] at start_nm + i * step_nm. */
typedef struct tobj_spectrum {
  double start_nm;
  double step_nm;
  double *values; /* NULL when absent */
  size_t count;
} tobj_spectrum;

typedef struct tobj_spectral_material {
  tobj_spectrum kd;      /* reflectance, dimensionless */
  const char *map_kd;    /* spectral EXR (reflective), NULL when absent */
  tobj_spectrum ke;      /* emission: spectral radiance, W sr^-1 m^-2 nm^-1 */
  const char *map_ke;    /* spectral EXR (emissive), NULL when absent */
  double ke_scale;       /* multiplies ke / map_ke; 1 when absent */
  /* Subsurface medium filling the closed surface (has_sss): absorption and
   * scattering coefficients in m^-1, phase-function anisotropy g, spectral
   * transmittance of a thin layer crossed at every entry and exit (absent:
   * 1) and its diffuse reflectance (absent: 0), and the scene unit in metres
   * (default 1). The interface
   * index of refraction is the standard `Ni`. */
  int has_sss;
  tobj_spectrum sss_sigma_a;
  tobj_spectrum sss_sigma_s;
  tobj_spectrum sss_boundary_t;
  tobj_spectrum sss_boundary_r; /* diffuse reflectance of that layer; absent: 0 */
  const char *map_sss_boundary_t; /* reflective spectral EXRs of the two, by vt; */
  const char *map_sss_boundary_r; /* NULL when absent */
  double sss_g;
  double sss_unit_m;
  int has_spectral;      /* any spectral key was present */
} tobj_spectral_material;

typedef struct tobj_spectral_error {
  const char *key; /* offending key, or NULL */
  char message[160];
} tobj_spectral_error;

/* Decodes the spectral keys from a material's unknown_params. Returns 1 on
 * success (including "no spectral keys": has_spectral is then 0) and 0 on a
 * malformed value, in which case `out` is left empty and the caller should
 * fall back to the RGB keys. File paths point into `params` (not copied). */
int tobj_spectral_parse(const tobj_kv *params, size_t num_params,
                        tobj_spectral_material *out, tobj_spectral_error *err);

/* Parses one inline spectrum value: "<start_nm> <step_nm> v0 v1 ...". */
int tobj_spectrum_parse(const char *text, tobj_spectrum *out,
                        tobj_spectral_error *err);

/* Linear interpolation; 0 outside the sampled range. */
double tobj_spectrum_eval(const tobj_spectrum *s, double nm);

void tobj_spectral_material_free(tobj_spectral_material *m);

#ifdef __cplusplus
}
#endif

#endif /* TOBJ_SPECTRAL_H_ */
