/* Tests for the spectral .mtl extension (src/tobj_spectral.{c,h}). */
#include "../src/tobj_spectral.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

static int failures = 0;
#define CHECK(c)                                                    \
  do {                                                              \
    if (!(c)) {                                                     \
      fprintf(stderr, "%s:%d: CHECK(%s) failed\n", __FILE__, __LINE__, #c); \
      failures++;                                                   \
    }                                                               \
  } while (0)

static tobj_material_list parse(const char *text) {
  tobj_material_list list;
  memset(&list, 0, sizeof list);
  tobj_result r = tobj_parse_mtl_from_memory(
      &list, (const uint8_t *)text, strlen(text), NULL, NULL);
  CHECK(r == TOBJ_OK);
  return list;
}

static int decode(const tobj_material *m, tobj_spectral_material *s,
                  tobj_spectral_error *e) {
  return tobj_spectral_parse(m->unknown_params, m->num_unknown_params, s, e);
}

static void test_inline_and_map(void) {
  const char *mtl =
      "newmtl patch\n"
      "Kd 0.5 0.4 0.3\n"
      "Kd_spectral 400 100 0.1 0.5 0.9\n"
      "newmtl lamp\n"
      "Ke 1 1 1\n"
      "map_Ke_spectral lights/cie_led_b3.exr\n"
      "Ke_spectral_scale 2.5\n"
      "newmtl plain\n"
      "Kd 1 1 1\n";
  tobj_material_list l = parse(mtl);
  CHECK(l.count == 3);
  tobj_spectral_material s;
  tobj_spectral_error e;

  /* RGB fallback still parsed; the spectral key does not clobber Kd. */
  CHECK(fabs(l.items[0].diffuse[0] - 0.5) < 1e-6);
  CHECK(decode(&l.items[0], &s, &e));
  CHECK(s.has_spectral && s.kd.count == 3);
  CHECK(fabs(tobj_spectrum_eval(&s.kd, 450.0) - 0.3) < 1e-12);
  CHECK(fabs(tobj_spectrum_eval(&s.kd, 600.0) - 0.9) < 1e-12);
  CHECK(tobj_spectrum_eval(&s.kd, 399.0) == 0.0);
  CHECK(tobj_spectrum_eval(&s.kd, 601.0) == 0.0);
  CHECK(tobj_spectrum_eval(&s.kd, NAN) == 0.0);
  tobj_spectral_material_free(&s);

  CHECK(decode(&l.items[1], &s, &e));
  CHECK(s.map_ke && strcmp(s.map_ke, "lights/cie_led_b3.exr") == 0);
  CHECK(s.ke_scale == 2.5 && !s.ke.values && !s.map_kd);
  tobj_spectral_material_free(&s);

  CHECK(decode(&l.items[2], &s, &e));
  CHECK(!s.has_spectral && s.ke_scale == 1.0);
  tobj_spectral_material_free(&s);
  tobj_material_list_free(&l);
}

static void expect_reject(const char *body, const char *key) {
  char mtl[1024];
  snprintf(mtl, sizeof mtl, "newmtl m\nKd 1 1 1\n%s\n", body);
  tobj_material_list l = parse(mtl);
  tobj_spectral_material s;
  tobj_spectral_error e;
  int ok = decode(&l.items[0], &s, &e);
  CHECK(!ok);
  if (ok) fprintf(stderr, "  accepted: %s\n", body);
  else CHECK(e.key && strcmp(e.key, key) == 0);
  CHECK(!s.has_spectral && !s.kd.values);
  tobj_material_list_free(&l);
}

static void test_rejects(void) {
  expect_reject("Kd_spectral 400 10 0.5", "Kd_spectral");            /* 1 sample */
  expect_reject("Kd_spectral 400 0 0.5 0.6", "Kd_spectral");         /* step 0 */
  expect_reject("Kd_spectral 400 10 0.5 x", "Kd_spectral");          /* junk */
  expect_reject("Kd_spectral 400 10 0.5 nan", "Kd_spectral");
  expect_reject("Kd_spectral 400 10 0.5 0.6\nKd_spectral 400 10 1 1",
                "Kd_spectral");                                        /* twice */
  expect_reject("Kd_spectral 400 10 0.5 0.6\nmap_Kd_spectral a.exr",
                "map_Kd_spectral");                                    /* both */
  expect_reject("Ke_spectral_scale -1", "Ke_spectral_scale");
  expect_reject("Ke_spectral_scale 1 2", "Ke_spectral_scale");
}

static void test_sss(void) {
  tobj_material_list l = parse(
      "newmtl skin\nKd 0.6 0.4 0.3\nNi 1.4\n"
      "sss_sigma_a_spectral 380 400 2000 50\n"
      "sss_sigma_s_spectral 380 400 4000 2000\n"
      "sss_boundary_transmittance_spectral 380 400 0.5 0.9\n"
      "sss_boundary_reflectance_spectral 380 400 0.2 0.05\n"
      "sss_g 0.8\nsss_unit_m 0.01\n"
      "newmtl plain\nKd 1 1 1\nKd_spectral 380 400 1 1\n"
      "newmtl mapped\nsss_sigma_a_spectral 380 400 1 1\nsss_sigma_s_spectral 380 400 1 1\n"
      "map_sss_boundary_transmittance_spectral maps/bt.exr\n"
      "map_sss_boundary_reflectance_spectral  br.exr\n");
  tobj_spectral_material s;
  tobj_spectral_error e;
  CHECK(decode(&l.items[0], &s, &e));
  CHECK(s.has_sss && s.has_spectral);
  CHECK(fabs(tobj_spectrum_eval(&s.sss_sigma_a, 580.0) - 1025.0) < 1e-9);
  CHECK(fabs(tobj_spectrum_eval(&s.sss_sigma_s, 780.0) - 2000.0) < 1e-9);
  CHECK(fabs(tobj_spectrum_eval(&s.sss_boundary_t, 380.0) - 0.5) < 1e-12);
  CHECK(fabs(tobj_spectrum_eval(&s.sss_boundary_r, 780.0) - 0.05) < 1e-12);
  CHECK(s.sss_g == 0.8 && s.sss_unit_m == 0.01);
  CHECK(!s.map_sss_boundary_t && !s.map_sss_boundary_r);
  CHECK(fabs(l.items[0].ior - 1.4) < 1e-6);
  tobj_spectral_material_free(&s);
  CHECK(decode(&l.items[1], &s, &e));
  CHECK(!s.has_sss && s.sss_unit_m == 1.0 && s.sss_g == 0.0);
  tobj_spectral_material_free(&s);
  CHECK(decode(&l.items[2], &s, &e));
  CHECK(s.has_sss && s.map_sss_boundary_t && strcmp(s.map_sss_boundary_t, "maps/bt.exr") == 0);
  CHECK(s.map_sss_boundary_r && strcmp(s.map_sss_boundary_r, "br.exr") == 0);
  tobj_spectral_material_free(&s);
  tobj_material_list_free(&l);
}

static void test_sss_rejects(void) {
  expect_reject("sss_sigma_a_spectral 380 400 1 1", "sss_sigma_s_spectral");
  expect_reject("sss_sigma_s_spectral 380 400 1 1", "sss_sigma_a_spectral");
  expect_reject("sss_sigma_a_spectral 380 400 1 -1\nsss_sigma_s_spectral 380 400 1 1",
                "sss_sigma_a_spectral");
  expect_reject("sss_sigma_a_spectral 380 400 1 1\nsss_sigma_s_spectral 380 400 1 1\n"
                "sss_boundary_transmittance_spectral 380 400 0.5 1.5",
                "sss_boundary_transmittance_spectral");
  expect_reject("sss_sigma_a_spectral 380 400 1 1\nsss_sigma_s_spectral 380 400 1 1\n"
                "sss_g 1", "sss_g");
  expect_reject("sss_sigma_a_spectral 380 400 1 1\nsss_sigma_s_spectral 380 400 1 1\n"
                "sss_unit_m 0", "sss_unit_m");
  expect_reject("sss_g 0.5", "sss_g");
  expect_reject("sss_boundary_reflectance_spectral 380 400 0.1 0.1",
                "sss_boundary_reflectance_spectral");
  expect_reject("map_sss_boundary_transmittance_spectral t.exr",
                "map_sss_boundary_transmittance_spectral");
  expect_reject("sss_sigma_a_spectral 380 400 1 1\nsss_sigma_s_spectral 380 400 1 1\n"
                "sss_boundary_reflectance_spectral 380 400 0.1 0.1\n"
                "map_sss_boundary_reflectance_spectral r.exr",
                "map_sss_boundary_reflectance_spectral");
}

int main(void) {
  test_inline_and_map();
  test_rejects();
  test_sss();
  test_sss_rejects();
  if (failures) {
    fprintf(stderr, "spectral_test: %d failure(s)\n", failures);
    return 1;
  }
  printf("spectral_test: ok\n");
  return 0;
}
