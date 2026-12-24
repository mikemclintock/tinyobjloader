/* tobj_spectral — see tobj_spectral.h and doc/spectral-mtl.md. */
#include "tobj_spectral.h"

#include <errno.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define TOBJ_SPECTRUM_MAX_SAMPLES 4096

static void set_err(tobj_spectral_error *err, const char *key,
                    const char *msg) {
  if (!err) return;
  err->key = key;
  snprintf(err->message, sizeof err->message, "%s", msg);
}

static int is_blank(char c) { return c == ' ' || c == '\t' || c == '\r'; }

/* strtod on one whitespace-delimited token; rejects partial tokens, NaN, inf */
static int next_number(const char **p, double *out) {
  const char *s = *p;
  while (is_blank(*s)) s++;
  if (*s == '\0' || *s == '\n') return 0;
  char *end = NULL;
  errno = 0;
  double v = strtod(s, &end);
  if (end == s || errno == ERANGE || !isfinite(v)) return -1;
  if (*end != '\0' && *end != '\n' && !is_blank(*end)) return -1;
  *out = v;
  *p = end;
  return 1;
}

int tobj_spectrum_parse(const char *text, tobj_spectrum *out,
                        tobj_spectral_error *err) {
  memset(out, 0, sizeof *out);
  const char *p = text ? text : "";
  double start, step;
  if (next_number(&p, &start) != 1 || next_number(&p, &step) != 1) {
    set_err(err, NULL, "expected <start_nm> <step_nm> v0 v1 ...");
    return 0;
  }
  if (!(start > 0.0) || !(step > 0.0)) {
    set_err(err, NULL, "start_nm and step_nm must be positive");
    return 0;
  }
  double *vals = (double *)malloc(TOBJ_SPECTRUM_MAX_SAMPLES * sizeof(double));
  if (!vals) {
    set_err(err, NULL, "out of memory");
    return 0;
  }
  size_t n = 0;
  for (;;) {
    double v;
    int r = next_number(&p, &v);
    if (r == 0) break;
    if (r < 0) {
      free(vals);
      set_err(err, NULL, "spectrum value is not a finite number");
      return 0;
    }
    if (n == TOBJ_SPECTRUM_MAX_SAMPLES) {
      free(vals);
      set_err(err, NULL, "too many spectrum samples (max 4096)");
      return 0;
    }
    vals[n++] = v;
  }
  if (n < 2) {
    free(vals);
    set_err(err, NULL, "a spectrum needs at least two samples");
    return 0;
  }
  out->start_nm = start;
  out->step_nm = step;
  out->values = vals;
  out->count = n;
  return 1;
}

double tobj_spectrum_eval(const tobj_spectrum *s, double nm) {
  if (!s || !s->values || s->count == 0) return 0.0;
  double x = (nm - s->start_nm) / s->step_nm;
  if (!(x >= 0.0) || x > (double)(s->count - 1)) return 0.0; /* NaN fails closed */
  size_t i = (size_t)x;
  if (i >= s->count - 1) return s->values[s->count - 1];
  double t = x - (double)i;
  return s->values[i] * (1.0 - t) + s->values[i + 1] * t;
}

static const char *trimmed_path(const char *v) {
  while (v && is_blank(*v)) v++;
  return (v && *v) ? v : NULL;
}

void tobj_spectral_material_free(tobj_spectral_material *m) {
  if (!m) return;
  free(m->kd.values);
  free(m->ke.values);
  free(m->sss_sigma_a.values);
  free(m->sss_sigma_s.values);
  free(m->sss_boundary_t.values);
  free(m->sss_boundary_r.values);
  memset(m, 0, sizeof *m);
  m->ke_scale = 1.0;
  m->sss_unit_m = 1.0;
}

/* exactly one number in [lo, hi] */
static int one_number(const char *v, double lo, double hi, double *out) {
  const char *p = v ? v : "";
  double s, extra;
  if (next_number(&p, &s) != 1 || next_number(&p, &extra) != 0 || !(s >= lo) ||
      !(s <= hi))
    return 0;
  *out = s;
  return 1;
}

/* all samples >= 0 (and <= 1 if unit) */
static int spectrum_in_range(const tobj_spectrum *s, int unit) {
  for (size_t i = 0; i < s->count; i++)
    if (!(s->values[i] >= 0.0) || (unit && s->values[i] > 1.0)) return 0;
  return 1;
}

int tobj_spectral_parse(const tobj_kv *params, size_t num_params,
                        tobj_spectral_material *out, tobj_spectral_error *err) {
  memset(out, 0, sizeof *out);
  out->ke_scale = 1.0;
  out->sss_unit_m = 1.0;
  if (err) {
    err->key = NULL;
    err->message[0] = '\0';
  }
  int seen_kd = 0, seen_ke = 0, seen_mkd = 0, seen_mke = 0, seen_scale = 0;
  int seen_sa = 0, seen_ss = 0, seen_bt = 0, seen_br = 0, seen_g = 0, seen_unit = 0;
  int seen_mbt = 0, seen_mbr = 0;
  for (size_t i = 0; i < num_params; i++) {
    const char *k = params[i].key, *v = params[i].value;
    int *seen = NULL;
    if (strcmp(k, "Kd_spectral") == 0) seen = &seen_kd;
    else if (strcmp(k, "Ke_spectral") == 0) seen = &seen_ke;
    else if (strcmp(k, "map_Kd_spectral") == 0) seen = &seen_mkd;
    else if (strcmp(k, "map_Ke_spectral") == 0) seen = &seen_mke;
    else if (strcmp(k, "Ke_spectral_scale") == 0) seen = &seen_scale;
    else if (strcmp(k, "sss_sigma_a_spectral") == 0) seen = &seen_sa;
    else if (strcmp(k, "sss_sigma_s_spectral") == 0) seen = &seen_ss;
    else if (strcmp(k, "sss_boundary_transmittance_spectral") == 0) seen = &seen_bt;
    else if (strcmp(k, "sss_boundary_reflectance_spectral") == 0) seen = &seen_br;
    else if (strcmp(k, "map_sss_boundary_transmittance_spectral") == 0) seen = &seen_mbt;
    else if (strcmp(k, "map_sss_boundary_reflectance_spectral") == 0) seen = &seen_mbr;
    else if (strcmp(k, "sss_g") == 0) seen = &seen_g;
    else if (strcmp(k, "sss_unit_m") == 0) seen = &seen_unit;
    else continue;
    if (*seen) {
      set_err(err, k, "key given more than once");
      goto fail;
    }
    *seen = 1;
    out->has_spectral = 1;
    if (seen == &seen_sa || seen == &seen_ss || seen == &seen_bt || seen == &seen_br) {
      int unit = seen == &seen_bt || seen == &seen_br;
      tobj_spectrum *s = seen == &seen_sa   ? &out->sss_sigma_a
                         : seen == &seen_ss ? &out->sss_sigma_s
                         : seen == &seen_bt ? &out->sss_boundary_t
                                            : &out->sss_boundary_r;
      if (!tobj_spectrum_parse(v, s, err)) {
        if (err) err->key = k;
        goto fail;
      }
      if (!spectrum_in_range(s, unit)) {
        set_err(err, k, unit ? "values must be in [0, 1]" : "values must be non-negative");
        goto fail;
      }
    } else if (seen == &seen_mbt || seen == &seen_mbr) {
      const char *path = trimmed_path(v);
      if (!path) {
        set_err(err, k, "missing file name");
        goto fail;
      }
      if (seen == &seen_mbt) out->map_sss_boundary_t = path;
      else out->map_sss_boundary_r = path;
    } else if (seen == &seen_g) {
      if (!one_number(v, -0.999, 0.999, &out->sss_g)) {
        set_err(err, k, "expected one number in [-0.999, 0.999]");
        goto fail;
      }
    } else if (seen == &seen_unit) {
      if (!one_number(v, 1e-300, 1e300, &out->sss_unit_m)) {
        set_err(err, k, "expected one positive number");
        goto fail;
      }
    } else if (seen == &seen_kd || seen == &seen_ke) {
      tobj_spectrum *s = seen == &seen_kd ? &out->kd : &out->ke;
      if (!tobj_spectrum_parse(v, s, err)) {
        if (err) err->key = k;
        goto fail;
      }
    } else if (seen == &seen_mkd || seen == &seen_mke) {
      const char *path = trimmed_path(v);
      if (!path) {
        set_err(err, k, "missing file name");
        goto fail;
      }
      if (seen == &seen_mkd) out->map_kd = path;
      else out->map_ke = path;
    } else {
      const char *p = v ? v : "";
      double s, extra;
      if (next_number(&p, &s) != 1 || next_number(&p, &extra) != 0 ||
          s < 0.0) {
        set_err(err, k, "expected one non-negative number");
        goto fail;
      }
      out->ke_scale = s;
    }
  }
  if (out->kd.values && out->map_kd) {
    set_err(err, "map_Kd_spectral", "both Kd_spectral and map_Kd_spectral");
    goto fail;
  }
  if (out->ke.values && out->map_ke) {
    set_err(err, "map_Ke_spectral", "both Ke_spectral and map_Ke_spectral");
    goto fail;
  }
  if (seen_sa != seen_ss) {
    set_err(err, seen_sa ? "sss_sigma_s_spectral" : "sss_sigma_a_spectral",
            "sss_sigma_a_spectral and sss_sigma_s_spectral go together");
    goto fail;
  }
  if (seen_bt && seen_mbt) {
    set_err(err, "map_sss_boundary_transmittance_spectral",
            "both sss_boundary_transmittance_spectral and its map_ form");
    goto fail;
  }
  if (seen_br && seen_mbr) {
    set_err(err, "map_sss_boundary_reflectance_spectral",
            "both sss_boundary_reflectance_spectral and its map_ form");
    goto fail;
  }
  if (!seen_sa && (seen_bt || seen_br || seen_mbt || seen_mbr || seen_g || seen_unit)) {
    set_err(err, seen_bt    ? "sss_boundary_transmittance_spectral"
                 : seen_br  ? "sss_boundary_reflectance_spectral"
                 : seen_mbt ? "map_sss_boundary_transmittance_spectral"
                 : seen_mbr ? "map_sss_boundary_reflectance_spectral"
                 : seen_g   ? "sss_g" : "sss_unit_m",
            "needs sss_sigma_a_spectral and sss_sigma_s_spectral");
    goto fail;
  }
  out->has_sss = seen_sa;
  return 1;
fail:
  tobj_spectral_material_free(out);
  return 0;
}
