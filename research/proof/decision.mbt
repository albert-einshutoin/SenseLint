// The harness supplies 8 Int32 slots per validated fact and dense indices in 0..127.
let slots : FixedArray[Int] = FixedArray::make(1024, 0)

#export_name("put")
pub fn put(i : Int, value : Int) -> Unit {
  slots[i] = value
}

// Separate raw JSON experiment on short ASCII fixtures. No semantic validation here.
#export_name("parses")
pub fn parses(n : Int, strict : Int) -> Int {
  let buf = StringBuilder()
  for i in 0..<n {
    match slots[i].to_char() {
      Some(c) => buf.write_char(c)
      None => return 0
    }
  }
  let _ = @json.parse(buf.to_string(), reject_duplicate_keys=strict == 1) catch {
    _ => return 0
  }
  1
}

#export_name("classify")
pub fn classify(n : Int, pack : Int, complete : Int) -> Int {
  let seen = FixedArray::make(384, 0)
  let mut foreign_subject = false
  let mut duplicate = false
  let mut wrong = false
  let mut mismatch = false
  let mut conflict = false
  let mut first = -1
  let mut confirmed = 0
  let mut targets = 0
  let mut evidence = 0
  for i in 0..<n {
    let j = 8 * i
    let id = slots[j]
    let target = slots[j + 3]
    let source = slots[j + 6]
    foreign_subject = foreign_subject || slots[j + 1] != 0
    duplicate = duplicate || seen[id] != 0
    seen[id] = 1
    wrong = wrong || slots[j + 2] != pack
    mismatch = mismatch || slots[j + 4] != pack
    if seen[128 + target] == 0 {
      targets += 1
      seen[128 + target] = 1
    }
    if seen[256 + source] == 0 {
      evidence += 1
      seen[256 + source] = 1
    }
    if slots[j + 5] == 1 {
      if first < 0 { first = target }
      conflict = conflict || first != target
      confirmed += 1
    }
  }
  if foreign_subject { return 1 }
  if duplicate { return 2 }
  let code = if wrong { 3 } else if mismatch { 4 } else if conflict { 5 } else if complete == 0 {
    6
  } else if n == 0 { 7 } else if targets > 1 { 8 } else if confirmed == 0 { 9 } else { 10 }
  code + targets * 16 + evidence * 4096 + (if code == 10 { confirmed * 1048576 } else { 0 })
}
