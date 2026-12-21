/* spectral_dump - dump of tobj_spectral_parse for formal/Spectral/tools/diff.sh.
 *
 *   cc -std=c11 -I../src -o spectral_dump spectral_dump.c ../src/tobj_spectral.c -lm
 *   spectral_dump FILE
 *
 * Input: one `key<TAB>value` per line (no tab: an empty value); `newmtl NAME`
 * starts a material. The output format is the Lean reference's
 * (formal/Spectral/SpectralMtl/Dump.lean): numbers print as exact q*2^x with q
 * odd, or 0. */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "tobj_spectral.h"

static void exact(double v) {
  if (v == 0.0) {
    printf("0");
    return;
  }
  int e;
  double f = frexp(v, &e); /* v = f 2^e, 0.5 <= |f| < 1 */
  long long q = (long long)ldexp(f, 53);
  int x = e - 53;
  while (q % 2 == 0) {
    q /= 2;
    x++;
  }
  printf("%lld*2^%d", q, x);
}

static void spec(const char *name, const tobj_spectrum *s) {
  printf("%s", name);
  if (!s->values) {
    printf(" -\n");
    return;
  }
  printf(" ");
  exact(s->start_nm);
  printf(" ");
  exact(s->step_nm);
  printf(" %zu", s->count);
  for (size_t i = 0; i < s->count; i++) {
    printf(" ");
    exact(s->values[i]);
  }
  printf("\n");
}

static void path(const char *name, const char *p) {
  if (p) printf("%s [%s]\n", name, p);
  else printf("%s -\n", name);
}

static void dump(const char *name, tobj_kv *kv, size_t n) {
  printf("newmtl %s\n", name);
  tobj_spectral_material m;
  tobj_spectral_error err;
  if (!tobj_spectral_parse(kv, n, &m, &err)) {
    printf("err key=%s msg=%s\n", err.key ? err.key : "-", err.message);
    return;
  }
  printf("ok spectral=%d sss=%d\n", m.has_spectral ? 1 : 0, m.has_sss ? 1 : 0);
  spec("kd", &m.kd);
  path("map_kd", m.map_kd);
  spec("ke", &m.ke);
  path("map_ke", m.map_ke);
  printf("ke_scale ");
  exact(m.ke_scale);
  printf("\n");
  spec("sigma_a", &m.sss_sigma_a);
  spec("sigma_s", &m.sss_sigma_s);
  spec("boundary_t", &m.sss_boundary_t);
  spec("boundary_r", &m.sss_boundary_r);
  path("map_boundary_t", m.map_sss_boundary_t);
  path("map_boundary_r", m.map_sss_boundary_r);
  printf("g ");
  exact(m.sss_g);
  printf("\nunit_m ");
  exact(m.sss_unit_m);
  printf("\n");
  tobj_spectral_material_free(&m);
}

int main(int argc, char **argv) {
  if (argc != 2) {
    fprintf(stderr, "usage: spectral_dump FILE\n");
    return 2;
  }
  FILE *f = fopen(argv[1], "rb");
  if (!f) return 1;
  fseek(f, 0, SEEK_END);
  long len = ftell(f);
  fseek(f, 0, SEEK_SET);
  char *buf = (char *)malloc((size_t)len + 1);
  if (!buf || fread(buf, 1, (size_t)len, f) != (size_t)len) return 1;
  fclose(f);
  buf[len] = '\0';
  /* split into lines in place */
  size_t cap = 16, n = 0;
  tobj_kv *kv = (tobj_kv *)malloc(cap * sizeof *kv);
  const char *name = NULL;
  char *p = buf;
  for (;;) {
    char *nl = strchr(p, '\n');
    if (nl) *nl = '\0';
    if (strncmp(p, "newmtl ", 7) == 0) {
      if (name) dump(name, kv, n);
      name = p + 7;
      n = 0;
    } else if (name) {
      char *tab = strchr(p, '\t');
      if (n == cap) kv = (tobj_kv *)realloc(kv, (cap *= 2) * sizeof *kv);
      kv[n].key = p;
      kv[n].value = tab ? tab + 1 : "";
      if (tab) *tab = '\0';
      n++;
    }
    if (!nl) break;
    p = nl + 1;
  }
  if (name) dump(name, kv, n);
  free(kv);
  free(buf);
  return 0;
}
