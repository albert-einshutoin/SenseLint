import Decision

-- Choosing any member as a pivot gives the same conflict test as all pairs.
theorem pivot_eq {xs : List Fact} {p : Fact} (hp : p ∈ xs) :
    multiple xs = xs.any (fun f => f.target != p.target) := by
  rw [Bool.eq_iff_iff]
  simp only [multiple, List.any_eq_true, bne_iff_ne]
  constructor
  · rintro ⟨a, ha, b, hb, diff⟩
    by_cases same : a.target = p.target
    · exact ⟨b, hb, fun eq => diff (same.trans eq.symm)⟩
    · exact ⟨a, ha, same⟩
  · rintro ⟨a, ha, diff⟩
    exact ⟨a, ha, p, hp, diff⟩

private theorem split_valid (p : Prop) [Decidable p] (a b : Reason) :
    (if p then a else b) = .valid ↔ (p ∧ a = .valid) ∨ (¬p ∧ b = .valid) := by
  by_cases h : p <;> simp [h]

-- Complete characterization, including the converse: deferring everything fails.
theorem valid_exact (xs : List Fact) (c : Bool) :
    classify c xs = .valid ↔
      xs.any Fact.foreignSubject = false ∧ (xs.map Fact.id).Nodup ∧
      xs.any Fact.wrongRelation = false ∧ xs.any Fact.wrongType = false ∧
      multiple (xs.filter Fact.confirmed) = false ∧ c = true ∧
      xs.length ≠ 0 ∧ multiple xs = false ∧ xs.any Fact.confirmed = true := by
  simp only [classify, split_valid]
  simp

def granted (xs : List Fact) (c : Bool) : List Nat :=
  if classify c xs = .valid then (xs.filter Fact.confirmed).map Fact.id else []

theorem granted_iff (xs : List Fact) (c : Bool) (i : Nat) :
    i ∈ granted xs c ↔ classify c xs = .valid ∧
      ∃ f ∈ xs, f.confirmed = true ∧ f.id = i := by
  unfold granted
  split <;> simp_all [and_assoc]

theorem granted_perm {xs ys : List Fact} (p : xs.Perm ys) (c : Bool) :
    (granted xs c).Perm (granted ys c) := by
  unfold granted
  rw [order_independent p c]
  split
  · exact (p.filter Fact.confirmed).map Fact.id
  · exact List.Perm.nil

#print axioms pivot_eq
#print axioms valid_exact
#print axioms granted_iff
#print axioms granted_perm
