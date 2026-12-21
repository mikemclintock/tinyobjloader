import SpectralMtl.Number
/-!
# The spectral `.mtl` keys of one material

`parse` is the normative reading of `doc/spectral-mtl.md` for the key/value
pairs of one material, in the order the loader passes them
(`tobj_material.unknown_params`). It matches `tobj_spectral_parse`:

- keys the extension does not define are skipped;
- the first failure (in list order) ends the parse; then the cross-key rules
  are checked in a fixed order;
- a failure names the offending key and gives the C message.

`Sound.lean` proves that a material `parse` accepts is `WellFormed`.
-/
namespace SpectralMtl

/-- `<start_nm> <step_nm> v0 ... v(n-1)`. -/
structure Spectrum where
  start : Dec
  step : Dec
  vals : List Dec
  deriving DecidableEq, Repr

def maxSamples : Nat := 4096

def msgExpected : String := "expected <start_nm> <step_nm> v0 v1 ..."
def msgPositive : String := "start_nm and step_nm must be positive"
def msgNotFinite : String := "spectrum value is not a finite number"
def msgTooMany : String := "too many spectrum samples (max 4096)"
def msgTwo : String := "a spectrum needs at least two samples"

/-- The sample loop of `tobj_spectrum_parse` (`acc` reversed). Each number
consumes at least one character, so `s.length + 1` steps always suffice. -/
def spectrumVals : Nat → S → List Dec → Except String (List Dec)
  | 0, _, _ => .error msgNotFinite
  | fuel + 1, s, acc =>
    match nextNumber s with
    | .none => if acc.length < 2 then .error msgTwo else .ok acc.reverse
    | .bad => .error msgNotFinite
    | .num v r =>
      if acc.length == maxSamples then .error msgTooMany
      else spectrumVals fuel r (v :: acc)

/-- `tobj_spectrum_parse`. -/
def parseSpectrum (s : S) : Except String Spectrum :=
  match nextNumber s with
  | .num st r1 =>
    match nextNumber r1 with
    | .num sp r2 =>
      if st.pos && sp.pos then
        (spectrumVals (r2.length + 1) r2 []).map fun vs => ⟨st, sp, vs⟩
      else .error msgPositive
    | _ => .error msgExpected
  | _ => .error msgExpected

/-- `one_number`: exactly one number, in `[lo, hi]`. -/
def oneNumber (s : S) (lo hi : Dec) : Option Dec :=
  match nextNumber s with
  | .num v r =>
    match nextNumber r with
    | .none => if lo.le v && v.le hi then some v else none
    | _ => none
  | _ => none

/-- `trimmed_path`: the value without leading blanks; `none` if empty. -/
def trimmedPath (s : S) : Option S :=
  match s.dropWhile isBlank with
  | [] => none
  | p => some p

inductive Key where
  | kd | ke | mapKd | mapKe | keScale
  | sa | ss | bt | br | mbt | mbr | g | unit
  deriving DecidableEq, Repr

def Key.name : Key → String
  | .kd => "Kd_spectral"
  | .ke => "Ke_spectral"
  | .mapKd => "map_Kd_spectral"
  | .mapKe => "map_Ke_spectral"
  | .keScale => "Ke_spectral_scale"
  | .sa => "sss_sigma_a_spectral"
  | .ss => "sss_sigma_s_spectral"
  | .bt => "sss_boundary_transmittance_spectral"
  | .br => "sss_boundary_reflectance_spectral"
  | .mbt => "map_sss_boundary_transmittance_spectral"
  | .mbr => "map_sss_boundary_reflectance_spectral"
  | .g => "sss_g"
  | .unit => "sss_unit_m"

def Key.all : List Key :=
  [.kd, .ke, .mapKd, .mapKe, .keScale, .sa, .ss, .bt, .br, .mbt, .mbr, .g, .unit]

def Key.ofS (k : S) : Option Key := Key.all.find? fun key => key.name.toList == k

/-- The decoded keys of one material (`tobj_spectral_material`). -/
structure Mat where
  kd : Option Spectrum := none
  ke : Option Spectrum := none
  mapKd : Option S := none
  mapKe : Option S := none
  keScale : Dec := Dec.one
  sa : Option Spectrum := none
  ss : Option Spectrum := none
  bt : Option Spectrum := none
  br : Option Spectrum := none
  mbt : Option S := none
  mbr : Option S := none
  g : Dec := Dec.zero
  unit : Dec := Dec.one
  /-- keys given so far -/
  seen : List Key := []
  deriving Repr

def Mat.hasSpectral (m : Mat) : Bool := !m.seen.isEmpty
def Mat.hasSss (m : Mat) : Bool := m.sa.isSome

/-- A failure: the key the C loader reports and its message. -/
abbrev Err := String × String

def gLo : Dec := ⟨-999, -3⟩
def gHi : Dec := ⟨999, -3⟩
def unitLo : Dec := ⟨1, -300⟩
def unitHi : Dec := ⟨1, 300⟩

def allNonneg (sp : Spectrum) : Bool := sp.vals.all Dec.nonneg
def allUnit (sp : Spectrum) : Bool := sp.vals.all fun v => v.nonneg && v.le Dec.one

/-- A spectrum key: parse, then the range check of the medium keys. -/
def specKey (key : Key) (v : S) (range : Spectrum → Bool) (rangeMsg : String) :
    Except Err Spectrum :=
  match parseSpectrum v with
  | .error e => .error (key.name, e)
  | .ok sp => if range sp then .ok sp else .error (key.name, rangeMsg)

/-- `Ke_spectral_scale`: exactly one number, not negative. -/
def scaleNumber (s : S) : Option Dec :=
  match nextNumber s with
  | .num x r =>
    match nextNumber r with
    | .none => if x.nonneg then some x else none
    | _ => none
  | _ => none

def pathKey (key : Key) (v : S) : Except Err S :=
  match trimmedPath v with
  | some p => .ok p
  | none => .error (key.name, "missing file name")

/-- The value of `key` (not seen before; `m.seen` already holds it). -/
def apply (key : Key) (v : S) (m : Mat) : Except Err Mat :=
  match key with
  | .sa => (specKey key v allNonneg "values must be non-negative").map
             fun sp => { m with sa := some sp }
  | .ss => (specKey key v allNonneg "values must be non-negative").map
             fun sp => { m with ss := some sp }
  | .bt => (specKey key v allUnit "values must be in [0, 1]").map
             fun sp => { m with bt := some sp }
  | .br => (specKey key v allUnit "values must be in [0, 1]").map
             fun sp => { m with br := some sp }
  | .mbt => (pathKey key v).map fun p => { m with mbt := some p }
  | .mbr => (pathKey key v).map fun p => { m with mbr := some p }
  | .g =>
    match oneNumber v gLo gHi with
    | some x => .ok { m with g := x }
    | none => .error (key.name, "expected one number in [-0.999, 0.999]")
  | .unit =>
    match oneNumber v unitLo unitHi with
    | some x => .ok { m with unit := x }
    | none => .error (key.name, "expected one positive number")
  | .kd => (specKey key v (fun _ => true) "").map fun sp => { m with kd := some sp }
  | .ke => (specKey key v (fun _ => true) "").map fun sp => { m with ke := some sp }
  | .mapKd => (pathKey key v).map fun p => { m with mapKd := some p }
  | .mapKe => (pathKey key v).map fun p => { m with mapKe := some p }
  | .keScale =>
    -- "one non-negative number": `s < 0.0` fails, so -0 is accepted
    match scaleNumber v with
    | some x => .ok { m with keScale := x }
    | none => .error (key.name, "expected one non-negative number")

/-- One key/value pair of the loop of `tobj_spectral_parse`. -/
def step (m : Mat) (kv : S × S) : Except Err Mat :=
  match Key.ofS kv.1 with
  | none => .ok m
  | some key =>
    if key ∈ m.seen then .error (key.name, "key given more than once")
    else apply key kv.2 { m with seen := key :: m.seen }

/-- The rules across keys, in the order `tobj_spectral_parse` checks them. -/
def crossCheck (m : Mat) : Except Err Mat :=
  let has (k : Key) := k ∈ m.seen
  if m.kd.isSome && m.mapKd.isSome then
    .error ("map_Kd_spectral", "both Kd_spectral and map_Kd_spectral")
  else if m.ke.isSome && m.mapKe.isSome then
    .error ("map_Ke_spectral", "both Ke_spectral and map_Ke_spectral")
  else if has .sa != has .ss then
    .error (if has .sa then "sss_sigma_s_spectral" else "sss_sigma_a_spectral",
            "sss_sigma_a_spectral and sss_sigma_s_spectral go together")
  else if has .bt && has .mbt then
    .error ("map_sss_boundary_transmittance_spectral",
            "both sss_boundary_transmittance_spectral and its map_ form")
  else if has .br && has .mbr then
    .error ("map_sss_boundary_reflectance_spectral",
            "both sss_boundary_reflectance_spectral and its map_ form")
  else if !has .sa && (has .bt || has .br || has .mbt || has .mbr || has .g || has .unit) then
    .error ((if has .bt then Key.bt else if has .br then Key.br else if has .mbt then Key.mbt
             else if has .mbr then Key.mbr else if has .g then Key.g else Key.unit).name,
            "needs sss_sigma_a_spectral and sss_sigma_s_spectral")
  else .ok m

/-- `tobj_spectral_parse`. -/
def parse (kvs : List (S × S)) : Except Err Mat := do
  let m ← kvs.foldlM step {}
  crossCheck m

end SpectralMtl
