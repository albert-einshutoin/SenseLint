// Each instance owns one request. Return a decision or an error code, not a v1 envelope.
fn field(obj : Map[String, Json], key : String) -> String {
  guard obj.get(key) is Some(String(value)) else { return "" }
  if value.length() > 256 { return "" }
  for i in 0..<value.length() {
    let c = value.at(i).to_int()
    if c < 33 || c > 126 { return "" }
  }
  value
}

fn validate(raw : Json) -> Json {
  let invalid = Json("invalid")
  guard raw is Object(req) else { return invalid }
  if req.length() != 6 || field(req, "requestId") == "" ||
    field(req, "scopeRef") == "" || field(req, "workId") == "" ||
    field(req, "revision") == "" { return invalid }
  guard req.get("schema") is Some(String(schema)) else { return invalid }
  guard req.get("input") is Some(Object(x)) else { return invalid }
  if x.length() != 4 { return invalid }
  guard x.get("facts") is Some(Array(rows)) else { return invalid }
  if schema != "ontology/validate/v1" { return Json("unsupported") }
  let pack = field(x, "packRef")
  let subject = field(x, "subject")
  let coverage = field(x, "coverage")
  let meeting = pack == "meetings/v1"
  if (!meeting && pack != "contacts/v1") || subject == "" ||
    (coverage != "complete" && coverage != "partial" && coverage != "unknown") { return invalid }
  if rows.length() > 128 { return Json("limit") }
  let relation = if meeting { "meeting_document" } else { "billing_contact" }
  let kind = if meeting { "document" } else { "person" }
  let ids : Map[String, Bool] = Map([])
  let candidates : Map[String, Bool] = Map([])
  let sources : Map[String, Bool] = Map([])
  let confirmed : Array[String] = []
  let mut first = ""
  let mut conflict = false
  let mut outside = false
  let mut wrong = false
  let mut mismatch = false
  for row in rows {
    guard row is Object(f) else { return invalid }
    if f.length() != 7 { return invalid }
    let id = field(f, "id")
    let owner = field(f, "subject")
    let rel = field(f, "relation")
    let target = field(f, "target")
    let ty = field(f, "targetType")
    let certainty = field(f, "certainty")
    let source = field(f, "evidenceRef")
    if id == "" || owner == "" || rel == "" || target == "" || ty == "" ||
      source == "" { return invalid }
    outside = outside || owner != subject
    wrong = wrong || rel != relation
    mismatch = mismatch || ty != kind
    ids[id] = true
    candidates[target] = true
    sources[source] = true
    if certainty == "confirmed" {
      if first == "" { first = target }
      conflict = conflict || target != first
      confirmed.push(id)
    } else if certainty != "explicit" && certainty != "inferred" { return invalid }
  }
  if outside { return Json("denied") }
  if ids.length() != rows.length() { return invalid }
  let (status, reason) = if wrong { ("invalid", "wrong_relation") }
    else if mismatch { ("invalid", "type_mismatch") }
    else if conflict { ("invalid", "conflict") }
    else if coverage != "complete" { ("unresolved", "incomplete") }
    else if rows.length() == 0 { ("unresolved", "missing") }
    else if candidates.length() > 1 { ("unresolved", "ambiguous") }
    else if confirmed.length() == 0 { ("unresolved", "unconfirmed") }
    else { ("valid", "confirmed") }
  let targets = candidates.keys().to_array()
  let evidence = sources.keys().to_array()
  // String.compare orders by length first. v1 uses lexical order on validated ASCII.
  targets.sort_by(String::lexical_compare)
  evidence.sort_by(String::lexical_compare)
  if status != "valid" { confirmed.clear() }
  confirmed.sort_by(String::lexical_compare)
  Json::object({
    "status": Json(status), "reason": Json(reason), "typedFactIds": Json(confirmed),
    "candidates": Json(targets), "evidenceRefs": Json(evidence),
  })
}

let data : @buffer.Buffer = @buffer.Buffer()
let remaining : Ref[Int] = Ref(-1)
let reply : Ref[String] = Ref("")

#export_name("begin")
pub fn begin(n : Int) -> Int {
  let busy = remaining.val >= 0
  data.reset()
  reply.val = ""
  remaining.val = -1
  if busy || n < 0 || n > 1048576 { return 0 }
  remaining.val = n
  1
}

#export_name("push")
pub fn push(word : Int) -> Unit {
  if remaining.val <= 0 {
    remaining.val = -1
    reply.val = ""
    return
  }
  let count = if remaining.val < 4 { remaining.val } else { 4 }
  for i in 0..<count {
    data.write_byte(((word >> (8 * i)) & 255).to_byte())
  }
  remaining.val -= count
}

fn process() -> Json {
  let text = @utf8.decode(data.to_bytes()) catch { _ => return Json("invalid") }
  // The parser's depth option switches to stack-safe parsing, not rejection.
  let mut depth = 0
  let mut quoted = false
  let mut escape_next = false
  for i in 0..<text.length() {
    let c = text.at(i).to_int()
    if quoted {
      if escape_next { escape_next = false }
      else if c == 92 { escape_next = true }
      else if c == 34 { quoted = false }
    } else if c == 34 { quoted = true }
    else if c == 91 || c == 123 {
      depth += 1
      if depth > 16 { return Json("limit") }
    } else if c == 93 || c == 125 {
      depth -= 1
      if depth < 0 { return Json("invalid") }
    }
  }
  let raw = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return Json("invalid")
  }
  validate(raw)
}

#export_name("finish")
pub fn finish() -> Int {
  reply.val = ""
  if remaining.val != 0 {
    remaining.val = -1
    data.reset()
    return -1
  }
  remaining.val = -1
  reply.val = process().stringify()
  data.reset()
  reply.val.length()
}

#export_name("read")
pub fn read(i : Int) -> Int {
  if i < 0 || i >= reply.val.length() { return -1 }
  reply.val.at(i).to_int()
}
