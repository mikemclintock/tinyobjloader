/-!
# Numbers of the spectral `.mtl` extension

`doc/spectral-mtl.md` writes numbers as decimal literals: an optional sign,
digits with an optional point (at least one digit), and an optional exponent
`e`/`E` with an optional sign and at least one digit. This is the decimal
subset of C `strtod`, which `tobj_spectral.c` (`next_number`) uses.

A value is the exact decimal `m * 10^e` (`Dec`); comparisons are exact integer
cross-multiplications, so `decide +kernel` evaluates them. The C loader
rounds to binary64. The two agree on every literal that is exactly
representable and not near a range bound (`tools/gen.py` generates those).

Not modelled: C also accepts hexadecimal floats (`0x1p3`), and it rejects
literals that overflow or underflow binary64 (`ERANGE`). The model rejects the
first and accepts the second.
-/
namespace SpectralMtl

abbrev S := List Char

/-- The exact decimal `m * 10^e`. -/
structure Dec where
  m : Int
  e : Int
  deriving DecidableEq, Repr

namespace Dec

def zero : Dec := ⟨0, 0⟩
def one : Dec := ⟨1, 0⟩

/-- Both mantissas scaled to the smaller exponent. -/
def scaled (a b : Dec) : Int × Int :=
  let k := min a.e b.e
  (a.m * 10 ^ (a.e - k).toNat, b.m * 10 ^ (b.e - k).toNat)

def le (a b : Dec) : Bool := let p := scaled a b; decide (p.1 ≤ p.2)
def lt (a b : Dec) : Bool := let p := scaled a b; decide (p.1 < p.2)

/-- The sign of the value: `m` and `m * 10^e` have the same sign. -/
def pos (a : Dec) : Bool := decide (0 < a.m)
def nonneg (a : Dec) : Bool := decide (0 ≤ a.m)

end Dec

def isBlank (c : Char) : Bool := c == ' ' || c == '\t' || c == '\r'
def isDigit (c : Char) : Bool := '0' ≤ c && c ≤ '9'

def digitsVal (ds : S) : Nat := ds.foldl (fun n c => 10 * n + (c.toNat - '0'.toNat)) 0

/-- An optional exponent `[eE][+-]?digits+` at the start of `s`: its value and
the rest, or `none` (then `strtod` does not consume the `e`). -/
def lexExponent (s : S) : Option (Int × S) :=
  match s with
  | c :: r =>
    if c == 'e' || c == 'E' then
      let (neg, r') := match r with
        | '-' :: t => (true, t)
        | '+' :: t => (false, t)
        | _ => (false, r)
      let ds := r'.takeWhile isDigit
      if ds.isEmpty then none
      else
        let v : Int := digitsVal ds
        some (if neg then -v else v, r'.dropWhile isDigit)
    else none
  | [] => none

/-- The longest number at the start of `s` (no leading blanks), as `strtod`
reads it: its value and the rest. -/
def lexNumber (s : S) : Option (Dec × S) :=
  let (neg, s1) := match s with
    | '-' :: t => (true, t)
    | '+' :: t => (false, t)
    | _ => (false, s)
  let ip := s1.takeWhile isDigit
  let s2 := s1.dropWhile isDigit
  let (fp, s3) := match s2 with
    | '.' :: t => (t.takeWhile isDigit, t.dropWhile isDigit)
    | _ => ([], s2)
  -- a point needs a digit on one side: "." alone is not a number
  if ip.isEmpty && fp.isEmpty then none
  else
    let (ex, s4) := (lexExponent s3).getD (0, s3)
    let mag : Int := digitsVal (ip ++ fp)
    some (⟨if neg then -mag else mag, ex - fp.length⟩, s4)

/-- `next_number`: skip blanks; `none` at the end of the value, `bad` for a
token that is not entirely one finite number, else the number and the rest. -/
inductive Next where
  | none
  | bad
  | num (d : Dec) (rest : S)
  deriving Repr

def nextNumber (s : S) : Next :=
  match s.dropWhile isBlank with
  | [] => .none
  | '\n' :: _ => .none
  | t =>
    match lexNumber t with
    | some (d, r) =>
      match r with
      | [] => .num d r
      | c :: _ => if c == '\n' || isBlank c then .num d r else .bad
    | none => .bad

end SpectralMtl
