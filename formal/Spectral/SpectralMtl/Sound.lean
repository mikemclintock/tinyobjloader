import SpectralMtl.Model
/-!
# Soundness: an accepted material satisfies the rules of `doc/spectral-mtl.md`

`WellFormed` states the specification's rules on a decoded material: spectra
have positive start and step and 2..4096 samples; the medium's coefficients
are non-negative and its boundary spectra lie in [0, 1]; file names are
non-empty and start with a non-blank; `Ke_spectral_scale` is non-negative,
`sss_g` in [-0.999, 0.999] and `sss_unit_m` in [1e-300, 1e300]; inline and
`map_` forms exclude each other; the two coefficients go together; and the
other medium keys need them.

`parse_sound`: everything `parse` accepts is `WellFormed`.
-/
namespace SpectralMtl

def Spectrum.Valid (sp : Spectrum) : Prop :=
  sp.start.pos = true ∧ sp.step.pos = true ∧ 2 ≤ sp.vals.length ∧ sp.vals.length ≤ maxSamples

def PathOk (p : S) : Prop := ∃ c r, p = c :: r ∧ isBlank c = false

structure WellFormed (m : Mat) : Prop where
  kd : ∀ sp, m.kd = some sp → sp.Valid
  ke : ∀ sp, m.ke = some sp → sp.Valid
  sa : ∀ sp, m.sa = some sp → sp.Valid ∧ allNonneg sp = true
  ss : ∀ sp, m.ss = some sp → sp.Valid ∧ allNonneg sp = true
  bt : ∀ sp, m.bt = some sp → sp.Valid ∧ allUnit sp = true
  br : ∀ sp, m.br = some sp → sp.Valid ∧ allUnit sp = true
  mapKd : ∀ p, m.mapKd = some p → PathOk p
  mapKe : ∀ p, m.mapKe = some p → PathOk p
  mbt : ∀ p, m.mbt = some p → PathOk p
  mbr : ∀ p, m.mbr = some p → PathOk p
  keScale : m.keScale.nonneg = true
  g : gLo.le m.g = true ∧ m.g.le gHi = true
  unit : unitLo.le m.unit = true ∧ m.unit.le unitHi = true
  exclKd : ¬ (m.kd.isSome = true ∧ m.mapKd.isSome = true)
  exclKe : ¬ (m.ke.isSome = true ∧ m.mapKe.isSome = true)
  exclBt : ¬ (m.bt.isSome = true ∧ m.mbt.isSome = true)
  exclBr : ¬ (m.br.isSome = true ∧ m.mbr.isSome = true)
  pair : m.sa.isSome = m.ss.isSome
  deps : m.sa = none →
    m.bt = none ∧ m.br = none ∧ m.mbt = none ∧ m.mbr = none ∧ m.g = Dec.zero ∧ m.unit = Dec.one

/-! ## Spectra -/

theorem spectrumVals_ok : ∀ (fuel : Nat) (s : S) (acc vs : List Dec),
    acc.length ≤ maxSamples → spectrumVals fuel s acc = .ok vs →
    2 ≤ vs.length ∧ vs.length ≤ maxSamples
  | 0, _, _, _, _, h => by simp [spectrumVals] at h
  | fuel + 1, s, acc, vs, hacc, h => by
    unfold spectrumVals at h
    split at h
    · split at h
      · simp at h
      · simp only [Except.ok.injEq] at h
        subst h
        simp only [List.length_reverse]
        omega
    · simp at h
    · split at h
      · simp at h
      · rename_i hne
        refine spectrumVals_ok fuel _ _ vs ?_ h
        simp only [List.length_cons]
        have : acc.length ≠ maxSamples := by simpa using hne
        omega

theorem parseSpectrum_valid (s : S) (sp : Spectrum) (h : parseSpectrum s = .ok sp) :
    sp.Valid := by
  unfold parseSpectrum at h
  split at h
  · split at h
    · split at h
      · rename_i st r1 _ sp' r2 _ hpos
        cases hv : spectrumVals (r2.length + 1) r2 [] with
        | error e => simp [hv, Except.map] at h
        | ok vs =>
          simp only [hv, Except.map, Except.ok.injEq] at h
          subst h
          have := spectrumVals_ok _ _ _ _ (by simp [maxSamples]) hv
          simp only [Bool.and_eq_true] at hpos
          exact ⟨hpos.1, hpos.2, this.1, this.2⟩
      · simp at h
    · simp at h
  · simp at h

theorem specKey_ok {key : Key} {v : S} {range : Spectrum → Bool} {msg : String} {sp : Spectrum}
    (h : specKey key v range msg = .ok sp) : sp.Valid ∧ range sp = true := by
  unfold specKey at h
  split at h
  · simp at h
  · rename_i sp' hp
    split at h
    · simp only [Except.ok.injEq] at h
      subst h
      exact ⟨parseSpectrum_valid _ _ hp, by assumption⟩
    · simp at h

theorem dropWhile_head (q : Char → Bool) : ∀ (v : S) (c : Char) (r : S),
    v.dropWhile q = c :: r → q c = false
  | [], c, r, h => by simp at h
  | x :: xs, c, r, h => by
    simp only [List.dropWhile_cons] at h
    split at h
    · exact dropWhile_head q xs c r h
    · rename_i hx
      simp only [List.cons.injEq] at h
      obtain ⟨rfl, -⟩ := h
      simpa using hx

theorem pathKey_ok {key : Key} {v p : S} (h : pathKey key v = .ok p) : PathOk p := by
  unfold pathKey trimmedPath at h
  cases hd : v.dropWhile isBlank with
  | nil => simp [hd] at h
  | cons c r =>
    simp only [hd, Except.ok.injEq] at h
    subst h
    exact ⟨c, r, rfl, dropWhile_head _ v c r hd⟩

theorem scaleNumber_ok {s : S} {x : Dec} (h : scaleNumber s = some x) : x.nonneg = true := by
  unfold scaleNumber at h
  split at h
  · split at h
    · split at h
      · simp only [Option.some.injEq] at h; subst h; assumption
      · simp at h
    · simp at h
  · simp at h

theorem oneNumber_ok {s : S} {lo hi x : Dec} (h : oneNumber s lo hi = some x) :
    lo.le x = true ∧ x.le hi = true := by
  unfold oneNumber at h
  split at h
  · split at h
    · split at h
      · rename_i hr
        simp only [Option.some.injEq] at h
        subst h
        simpa using hr
      · simp at h
    · simp at h
  · simp at h

/-! ## The fold invariant -/

/-- What every intermediate state of the key loop satisfies. -/
structure Inv (m : Mat) : Prop where
  kd : ∀ sp, m.kd = some sp → sp.Valid
  ke : ∀ sp, m.ke = some sp → sp.Valid
  sa : ∀ sp, m.sa = some sp → sp.Valid ∧ allNonneg sp = true
  ss : ∀ sp, m.ss = some sp → sp.Valid ∧ allNonneg sp = true
  bt : ∀ sp, m.bt = some sp → sp.Valid ∧ allUnit sp = true
  br : ∀ sp, m.br = some sp → sp.Valid ∧ allUnit sp = true
  mapKd : ∀ p, m.mapKd = some p → PathOk p
  mapKe : ∀ p, m.mapKe = some p → PathOk p
  mbt : ∀ p, m.mbt = some p → PathOk p
  mbr : ∀ p, m.mbr = some p → PathOk p
  keScale : m.keScale.nonneg = true
  g : gLo.le m.g = true ∧ m.g.le gHi = true
  unit : unitLo.le m.unit = true ∧ m.unit.le unitHi = true
  /-- a field is set exactly when its key was seen; unseen scalars keep their defaults -/
  seenSa : m.sa.isSome = true ↔ Key.sa ∈ m.seen
  seenSs : m.ss.isSome = true ↔ Key.ss ∈ m.seen
  seenBt : m.bt.isSome = true ↔ Key.bt ∈ m.seen
  seenBr : m.br.isSome = true ↔ Key.br ∈ m.seen
  seenMbt : m.mbt.isSome = true ↔ Key.mbt ∈ m.seen
  seenMbr : m.mbr.isSome = true ↔ Key.mbr ∈ m.seen
  seenG : Key.g ∉ m.seen → m.g = Dec.zero
  seenUnit : Key.unit ∉ m.seen → m.unit = Dec.one

set_option exponentiation.threshold 400 in
theorem inv_init : Inv ({} : Mat) where
  kd := by simp
  ke := by simp
  sa := by simp
  ss := by simp
  bt := by simp
  br := by simp
  mapKd := by simp
  mapKe := by simp
  mbt := by simp
  mbr := by simp
  keScale := by decide
  g := by decide
  unit := by decide
  seenSa := by simp
  seenSs := by simp
  seenBt := by simp
  seenBr := by simp
  seenMbt := by simp
  seenMbr := by simp
  seenG := fun _ => rfl
  seenUnit := fun _ => rfl

set_option maxHeartbeats 4000000 in
theorem apply_inv {key : Key} {v : S} {m m' : Mat} (hi : Inv m) (hk : key ∉ m.seen)
    (h : apply key v { m with seen := key :: m.seen } = .ok m') : Inv m' := by
  have := hi.seenSa; have := hi.seenSs; have := hi.seenBt; have := hi.seenBr
  have := hi.seenMbt; have := hi.seenMbr; have := hi.seenG; have := hi.seenUnit
  have := hi.kd; have := hi.ke; have := hi.sa; have := hi.ss; have := hi.bt; have := hi.br
  have := hi.mapKd; have := hi.mapKe; have := hi.mbt; have := hi.mbr
  have := hi.keScale; have := hi.g; have := hi.unit
  cases key
  all_goals
    simp only [apply] at h
    try simp only [Except.map] at h
    split at h <;> try (simp at h; done)
    rename_i x hs
    simp only [Except.ok.injEq] at h
    subst h
    first
      | have hv := specKey_ok hs
      | have hv := pathKey_ok hs
      | have hv := oneNumber_ok hs
      | have hv := scaleNumber_ok hs
    constructor <;> simp_all <;> (try (intro y hy; subst hy; simp_all))

theorem step_inv {m m' : Mat} {kv : S × S} (hi : Inv m) (h : step m kv = .ok m') : Inv m' := by
  unfold step at h
  split at h
  · simp only [Except.ok.injEq] at h; subst h; exact hi
  · split at h
    · simp at h
    · rename_i hnot
      exact apply_inv hi hnot h

theorem foldlM_inv : ∀ (kvs : List (S × S)) (m m' : Mat),
    Inv m → kvs.foldlM step m = .ok m' → Inv m'
  | [], m, m', hi, h => by
    simp only [List.foldlM_nil] at h
    cases h; exact hi
  | kv :: rest, m, m', hi, h => by
    simp only [List.foldlM_cons] at h
    cases hs : step m kv with
    | error e => simp [hs, bind, Except.bind] at h
    | ok m1 =>
      simp only [hs, bind, Except.bind] at h
      exact foldlM_inv rest m1 m' (step_inv hi hs) h

theorem crossCheck_sound {m m' : Mat} (hi : Inv m) (h : crossCheck m = .ok m') :
    WellFormed m' := by
  unfold crossCheck at h
  simp only at h
  split at h; · simp at h
  split at h; · simp at h
  split at h; · simp at h
  split at h; · simp at h
  split at h; · simp at h
  split at h; · simp at h
  simp only [Except.ok.injEq] at h
  subst h
  rename_i h1 h2 h3 h4 h5 h6
  simp only [Bool.and_eq_true, Option.isSome_iff_ne_none, ne_eq, decide_eq_true_eq,
    bne_iff_ne, Decidable.not_not, Bool.not_eq_true', decide_eq_false_iff_not,
    Bool.or_eq_true, not_and, not_or, decide_eq_decide] at h1 h2 h3 h4 h5 h6
  have someOf {α} {o : Option α} {k : Key} (hk : o.isSome = true ↔ k ∈ m.seen)
      (hn : k ∉ m.seen) : o = none := by
    cases ho : o with
    | none => rfl
    | some _ => exact absurd (hk.mp (by simp [ho])) hn
  exact {
    kd := hi.kd, ke := hi.ke, sa := hi.sa, ss := hi.ss, bt := hi.bt, br := hi.br,
    mapKd := hi.mapKd, mapKe := hi.mapKe, mbt := hi.mbt, mbr := hi.mbr,
    keScale := hi.keScale, g := hi.g, unit := hi.unit,
    exclKd := fun ⟨a, b⟩ => by
      simp only [Option.isSome_iff_ne_none] at a b; exact b (h1 a)
    exclKe := fun ⟨a, b⟩ => by
      simp only [Option.isSome_iff_ne_none] at a b; exact b (h2 a)
    exclBt := fun ⟨a, b⟩ => h4 (hi.seenBt.mp a) (hi.seenMbt.mp b)
    exclBr := fun ⟨a, b⟩ => h5 (hi.seenBr.mp a) (hi.seenMbr.mp b)
    pair := by
      have e1 := hi.seenSa; have e2 := hi.seenSs
      cases ha : m.sa.isSome <;> cases hb : m.ss.isSome <;> simp_all
    deps := by
      intro hsa
      have nsa : Key.sa ∉ m.seen := fun hm => by
        have := hi.seenSa.mpr hm; simp [hsa] at this
      obtain ⟨⟨⟨⟨⟨a, b⟩, c⟩, d⟩, e⟩, f⟩ := h6 nsa
      exact ⟨someOf hi.seenBt a, someOf hi.seenBr b, someOf hi.seenMbt c,
             someOf hi.seenMbr d, hi.seenG e, hi.seenUnit f⟩ }

/-- Everything `parse` accepts satisfies the specification's rules. -/
theorem parse_sound (kvs : List (S × S)) (m : Mat) (h : parse kvs = .ok m) : WellFormed m := by
  unfold parse at h
  cases hf : kvs.foldlM step {} with
  | error e => simp [hf, bind, Except.bind] at h
  | ok m1 =>
    simp only [hf, bind, Except.bind] at h
    exact crossCheck_sound (foldlM_inv kvs _ _ inv_init hf) h

end SpectralMtl
