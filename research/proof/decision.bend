import Base

# The caller checks the row count, field domains, and dense 0..127 indices.
def pick(c: Bool, a: U32, b: U32) -> U32:
  Bool.pick(U32, c, a, b)

def result(foreign_sub: Bool, dup: Bool, wrong: Bool, kind: Bool, conflict: Bool, complete: U32, +targets: U32, refs: U32, +known: U32) -> U32:
  a = pick(U32.is_eq(known, 0), 9, 10)
  b = pick(U32.is_gt(targets, 1), 8, a)
  c = pick(U32.is_eq(targets, 0), 7, b)
  d = pick(U32.is_eq(complete, 0), 6, c)
  e = pick(conflict, 5, d)
  f = pick(kind, 4, e)
  +code = pick(wrong, 3, f)
  count = pick(U32.is_eq(code, 10), known, 0)
  packed = (code + targets * 16 + refs * 4096 + count * 1048576 : U32)
  pick(foreign_sub, 1, pick(dup, 2, packed))

type Row is Data:
  Row{id: U32, subject: U32, relation: U32, target: U32, kind: U32, certainty: U32, source: U32}

type Index is Type:
  Index{bits: Array<U32>, size: U32}

def mark(key: U32, count: U32, read: Array<U32> & U32) -> Index:
  (bits, old) = read
  Index{bits[key] <- 1, (count + 1 - old : U32)}

def insert(+key: U32, index: Index) -> Index:
  Index{bits, count} = index
  mark(key, count, bits[key])

def size(index: Index) -> U32:
  Index{bits, count} = index
  count

def empty() -> Index:
  Index{[0 : U32*128n], 0}

def scan(rows: List<Row>, ids: Index, targets: Index, refs: Index, +pack: U32, complete: U32, n: U32, foreign_sub: Bool, wrong: Bool, kind: Bool, conflict: Bool, first: U32, +known: U32) -> U32:
  match rows:
    case Nil{}:
      result(foreign_sub, U32.is_ne(size(ids), n), wrong, kind, conflict, complete, size(targets), size(refs), known)
    case Con{Row{id, subject, relation, +target, ty, certainty, source}, rest}:
      +ok = U32.is_eq(certainty, 1)
      outside = foreign_sub || U32.is_ne(subject, 0)
      bad_rel = wrong || U32.is_ne(relation, pack)
      bad_type = kind || U32.is_ne(ty, pack)
      +initial = pick(ok && U32.is_eq(known, 0), target, first)
      clash = conflict || (ok && U32.is_ne(initial, target))
      ks = (known + Bool.to_u32(ok) : U32)
      scan(rest, insert(id, ids), insert(target, targets), insert(source, refs), pack, complete, (n + 1 : U32), outside, bad_rel, bad_type, clash, initial, ks)

def classify(rows: List<Row>, pack: U32, complete: U32) -> U32:
  scan(rows, empty(), empty(), empty(), pack, complete, 0, False{}, False{}, False{}, False{}, 0, 0)
