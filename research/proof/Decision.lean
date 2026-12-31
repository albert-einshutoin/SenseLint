import Init

-- The input has passed record and length checks. Equality is preserved by interning.
structure Fact where
  id : Nat
  target : Nat
  confirmed : Bool
  foreignSubject : Bool := false
  wrongRelation : Bool := false
  wrongType : Bool := false

inductive Reason where
  | denied | duplicate | relation | mismatch | conflict | incomplete
  | missing | ambiguous | unconfirmed | valid
  deriving DecidableEq

def multiple (xs : List Fact) : Bool :=
  xs.any fun a => xs.any fun b => a.target != b.target

def classify (complete : Bool) (xs : List Fact) : Reason :=
  if xs.any Fact.foreignSubject then .denied
  else if ¬ (xs.map Fact.id).Nodup then .duplicate
  else if xs.any Fact.wrongRelation then .relation
  else if xs.any Fact.wrongType then .mismatch
  else if multiple (xs.filter Fact.confirmed) then .conflict
  else if !complete then .incomplete
  else if xs.length = 0 then .missing
  else if multiple xs then .ambiguous
  else if !(xs.any Fact.confirmed) then .unconfirmed
  else .valid

theorem multiple_perm {xs ys : List Fact} (p : xs.Perm ys) :
    multiple xs = multiple ys := by
  rw [Bool.eq_iff_iff]
  simp only [multiple, List.any_eq_true, p.mem_iff]

theorem order_independent {xs ys : List Fact} (p : xs.Perm ys) (c : Bool) :
    classify c xs = classify c ys := by
  unfold classify
  simp only [p.any_eq (f := Fact.foreignSubject), (p.map Fact.id).nodup_iff,
      p.any_eq (f := Fact.wrongRelation), p.any_eq (f := Fact.wrongType),
      multiple_perm (p.filter Fact.confirmed), p.length_eq, multiple_perm p,
      p.any_eq (f := Fact.confirmed)]

-- Invert the success branch once, including the higher-priority exits.
theorem valid_requires {xs : List Fact} {c : Bool} (hv : classify c xs = .valid) :
    multiple (xs.filter Fact.confirmed) ≠ true ∧ (!c) ≠ true := by
  unfold classify at hv
  split at hv
  · cases hv
  split at hv
  · cases hv
  split at hv
  · cases hv
  split at hv
  · cases hv
  split at hv
  · cases hv
  split at hv
  · cases hv
  constructor <;> assumption

theorem conflict_rejects {xs : List Fact} {a b : Fact} (c : Bool)
    (ha : a ∈ xs) (hb : b ∈ xs) (ca : a.confirmed) (cb : b.confirmed)
    (diff : a.target ≠ b.target) :
    classify c xs ≠ .valid := by
  have h : multiple (xs.filter Fact.confirmed) = true := by
    simp only [multiple, List.any_eq_true, List.mem_filter, bne_iff_ne]
    exact ⟨a, ⟨ha, ca⟩, b, ⟨hb, cb⟩, diff⟩
  exact fun hv => (valid_requires hv).1 h

theorem incomplete_rejects (xs : List Fact) : classify false xs ≠ .valid := by
  exact fun hv => (valid_requires hv).2 rfl

theorem conflict_precedes_coverage (xs : List Fact) (c : Bool)
    (scope : xs.any Fact.foreignSubject = false) (ids : (xs.map Fact.id).Nodup)
    (rel : xs.any Fact.wrongRelation = false) (kind : xs.any Fact.wrongType = false)
    (conflict : multiple (xs.filter Fact.confirmed)) :
    classify c xs = .conflict := by
  simp [classify, scope, ids, rel, kind, conflict]

-- A concrete counterexample to accepting the first confirmed row.
def clash : List Fact :=
  [{ id := 0, target := 1, confirmed := true }, { id := 1, target := 2, confirmed := true }]

def firstWins (xs : List Fact) : Reason :=
  if xs.any Fact.confirmed then .valid else .unconfirmed

theorem mutant_exposed :
    firstWins clash = .valid ∧ classify true clash = .conflict ∧ classify false clash = .conflict := by
  decide

#print axioms multiple_perm
#print axioms order_independent
#print axioms valid_requires
#print axioms conflict_rejects
#print axioms incomplete_rejects
#print axioms conflict_precedes_coverage
#print axioms mutant_exposed
