import SpectralMtl.Model
/-! Kernel-checked examples (`decide +kernel`) of `doc/spectral-mtl.md`. -/
namespace SpectralMtl.Tests

def kv (k v : String) : S × S := (k.toList, v.toList)

def ok? (kvs : List (S × S)) : Bool := (parse kvs).toBool
def errKey (kvs : List (S × S)) : String :=
  match parse kvs with | .error (k, _) => k | .ok _ => ""
def errMsg (kvs : List (S × S)) : String :=
  match parse kvs with | .error (_, m) => m | .ok _ => ""

-- numbers: the decimal subset of strtod
example : (lexNumber "1.".toList).map (·.1) = some ⟨1, 0⟩ := by decide +kernel
example : (lexNumber ".5e1".toList).map (·.1) = some ⟨5, 0⟩ := by decide +kernel
example : (lexNumber "-2.50E-1".toList).map (·.1) = some ⟨-250, -3⟩ := by decide +kernel
example : (lexNumber ".".toList).isNone = true := by decide +kernel
-- "1e" reads as 1 with "e" left over, so the token is not one number
example : (match nextNumber "1e".toList with | .bad => true | _ => false) = true := by
  decide +kernel
example : (match nextNumber " \t\r".toList with | .none => true | _ => false) = true := by
  decide +kernel

-- spectra
example : ok? [kv "Kd_spectral" "380 5 0.1 0.2"] = true := by decide +kernel
example : errMsg [kv "Kd_spectral" "380 5 0.1"] = msgTwo := by decide +kernel
example : errMsg [kv "Kd_spectral" "0 5 0.1 0.2"] = msgPositive := by decide +kernel
example : errMsg [kv "Kd_spectral" "380"] = msgExpected := by decide +kernel
example : errMsg [kv "Kd_spectral" "380 5 0.1 nan"] = msgNotFinite := by decide +kernel
example : errMsg [kv "Kd_spectral" "380 5 0.1 0.2x"] = msgNotFinite := by decide +kernel
-- the inline and map_ forms exclude each other; the cross check names the map_ key
example : errKey [kv "Kd_spectral" "380 5 1 1", kv "map_Kd_spectral" "a.exr"] =
    "map_Kd_spectral" := by decide +kernel
example : errMsg [kv "Kd_spectral" "380 5 1 1", kv "Kd_spectral" "380 5 1 1"] =
    "key given more than once" := by decide +kernel
-- unknown keys are skipped
example : ok? [kv "Kd" "1 1 1", kv "foo_spectral" "x"] = true := by decide +kernel
-- -0 is a non-negative scale (C tests s < 0.0)
example : ok? [kv "Ke_spectral_scale" "-0"] = true := by decide +kernel
example : ok? [kv "Ke_spectral_scale" "-0.5"] = false := by decide +kernel
example : ok? [kv "Ke_spectral_scale" "2 3"] = false := by decide +kernel

-- the medium
def medium : List (S × S) :=
  [kv "sss_sigma_a_spectral" "380 400 1 2", kv "sss_sigma_s_spectral" "380 400 100 200"]
example : ok? medium = true := by decide +kernel
example : errKey [kv "sss_sigma_a_spectral" "380 400 1 2"] = "sss_sigma_s_spectral" := by
  decide +kernel
example : errKey [kv "sss_g" "0.5"] = "sss_g" := by decide +kernel
example : ok? (medium ++ [kv "sss_g" "0.999"]) = true := by decide +kernel
example : ok? (medium ++ [kv "sss_g" "0.9991"]) = false := by decide +kernel
example : ok? (medium ++ [kv "sss_unit_m" "0.01"]) = true := by decide +kernel
example : ok? (medium ++ [kv "sss_unit_m" "0"]) = false := by decide +kernel
example : errMsg (medium ++ [kv "sss_boundary_transmittance_spectral" "380 400 0.5 1.5"]) =
    "values must be in [0, 1]" := by decide +kernel
example : errMsg [kv "sss_sigma_a_spectral" "380 400 -1 2"] =
    "values must be non-negative" := by decide +kernel
example : ok? (medium ++ [kv "map_sss_boundary_transmittance_spectral" "  skin_bt.exr"]) = true := by
  decide +kernel
example : errMsg (medium ++ [kv "map_sss_boundary_reflectance_spectral" " \t"]) =
    "missing file name" := by decide +kernel
example : errKey (medium ++ [kv "sss_boundary_reflectance_spectral" "380 400 0 0",
    kv "map_sss_boundary_reflectance_spectral" "br.exr"]) =
    "map_sss_boundary_reflectance_spectral" := by decide +kernel

end SpectralMtl.Tests
