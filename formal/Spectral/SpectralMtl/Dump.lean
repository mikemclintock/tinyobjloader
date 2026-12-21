import SpectralMtl.Model
/-!
# The dump shared with `tests/spectral_dump.c`

Input: one key/value pair per line, `key<TAB>value` (no tab: an empty value);
`newmtl NAME` starts a material. Output per material: `newmtl NAME`, then
`err key=K msg=M`, or `ok spectral=0|1 sss=0|1` and one line per field.
Numbers are printed exactly as `q*2^x` (`q` odd), or `0`. A literal that is
not a dyadic rational prints as `nondyadic`. C prints the binary64 value it
read in the same form, so the dumps agree exactly when every accepted
literal is a dyadic rational that binary64 holds exactly.
-/
namespace SpectralMtl

/-- `q * 2^x` with `q` odd. -/
def pow2Form : Nat → Int → Int → String
  | 0, q, x => s!"{q}*2^{x}"
  | fuel + 1, q, x => if q % 2 == 0 then pow2Form fuel (q / 2) (x + 1) else s!"{q}*2^{x}"

def Dec.exact (d : Dec) : String :=
  if d.m == 0 then "0"
  else if 0 ≤ d.e then
    let q := d.m * 10 ^ d.e.toNat
    pow2Form (q.natAbs.log2 + 1) q 0
  else
    let k := (-d.e).toNat
    if d.m % 5 ^ k != 0 then "nondyadic"
    else
      let q := d.m / 5 ^ k
      pow2Form (q.natAbs.log2 + 1) q (-(k : Int))

def Spectrum.dump (sp : Spectrum) : String :=
  " ".intercalate ([sp.start.exact, sp.step.exact, toString sp.vals.length] ++
    sp.vals.map Dec.exact)

def optSpec (name : String) : Option Spectrum → String
  | some sp => s!"{name} {sp.dump}"
  | none => s!"{name} -"

def optPath (name : String) : Option S → String
  | some p => s!"{name} [{String.ofList p}]"
  | none => s!"{name} -"

def b01 (b : Bool) : String := if b then "1" else "0"

def dumpResult : Except Err Mat → List String
  | .error (k, msg) => [s!"err key={k} msg={msg}"]
  | .ok m =>
    [s!"ok spectral={b01 m.hasSpectral} sss={b01 m.hasSss}",
     optSpec "kd" m.kd, optPath "map_kd" m.mapKd,
     optSpec "ke" m.ke, optPath "map_ke" m.mapKe,
     s!"ke_scale {m.keScale.exact}",
     optSpec "sigma_a" m.sa, optSpec "sigma_s" m.ss,
     optSpec "boundary_t" m.bt, optSpec "boundary_r" m.br,
     optPath "map_boundary_t" m.mbt, optPath "map_boundary_r" m.mbr,
     s!"g {m.g.exact}", s!"unit_m {m.unit.exact}"]

/-- Split a line at its first tab. -/
def splitKv (l : S) : S × S :=
  (l.takeWhile (· != '\t'), (l.dropWhile (· != '\t')).drop 1)

/-- Group lines into materials. -/
def blocks (ls : List S) : List (S × List (S × S)) :=
  let step (acc : List (S × List (S × S))) (l : S) :=
    if l.take 7 == "newmtl ".toList then (l.drop 7, []) :: acc
    else match acc with
      | (n, kvs) :: rest => (n, splitKv l :: kvs) :: rest
      | [] => acc
  ((ls.foldl step []).map fun (n, kvs) => (n, kvs.reverse)).reverse

def dumpFile (text : String) : String :=
  let ls := (text.toList.splitOn '\n')
  let out := (blocks ls).flatMap fun (n, kvs) =>
    s!"newmtl {String.ofList n}" :: dumpResult (parse kvs)
  "\n".intercalate out ++ "\n"

end SpectralMtl
