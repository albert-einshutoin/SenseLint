// Typed kernel only. The tab-separated projection is private to the experiment.
use std::{collections::HashSet, hint::black_box, io::{self, BufRead}, time::Instant};

struct Fact<'a> {
    id: &'a str, subject: &'a str, relation: &'a str, target: &'a str,
    kind: &'a str, certainty: &'a str, evidence: &'a str,
}
struct Input<'a> {
    pack: &'a str, subject: &'a str, coverage: &'a str, facts: Vec<Fact<'a>>,
}
type Output<'a> = (&'static str, &'static str, Vec<&'a str>, Vec<&'a str>, Vec<&'a str>);
type Answer<'a> = Result<Output<'a>, &'static str>;

#[inline(never)]
fn parse(line: &str) -> Input<'_> {
    let mut fields = line.split('\t');
    let (pack, subject, coverage) = (fields.next().unwrap(), fields.next().unwrap(), fields.next().unwrap());
    let mut facts = Vec::new();
    while let Some(id) = fields.next() {
        facts.push(Fact {
            id, subject: fields.next().unwrap(), relation: fields.next().unwrap(),
            target: fields.next().unwrap(), kind: fields.next().unwrap(),
            certainty: fields.next().unwrap(), evidence: fields.next().unwrap(),
        });
    }
    Input { pack, subject, coverage, facts }
}

fn identifier(s: &str) -> bool {
    (1..=256).contains(&s.len()) && s.bytes().all(|c| c.is_ascii_graphic())
}

fn sorted(set: HashSet<&str>) -> Vec<&str> {
    let mut a: Vec<_> = set.into_iter().collect();
    a.sort_unstable();
    a
}

#[derive(Clone, Copy)]
enum Method { Set, Fuse, Sort }

#[inline(never)]
fn evaluate<'a>(x: &Input<'a>, method: Method) -> Answer<'a> {
    let (relation, kind) = match x.pack {
        "contacts/v1" => ("billing_contact", "person"),
        "meetings/v1" => ("meeting_document", "document"),
        _ => return Err("invalid"),
    };
    if !identifier(x.subject) || !matches!(x.coverage, "complete" | "partial" | "unknown") {
        return Err("invalid");
    }
    let fs = &x.facts;
    if fs.len() > 128 { return Err("limit"); }
    for f in fs {
        if ![f.id, f.subject, f.relation, f.target, f.kind, f.evidence].into_iter().all(identifier)
            || !matches!(f.certainty, "confirmed" | "explicit" | "inferred") {
            return Err("invalid");
        }
    }
    let mut known = vec![];
    let (wrong, mismatch, conflict, targets, refs) = match method {
        Method::Set => {
            if fs.iter().any(|f| f.subject != x.subject) { return Err("denied"); }
            if fs.iter().map(|f| f.id).collect::<HashSet<_>>().len() != fs.len() { return Err("invalid"); }
            known = fs.iter().filter(|f| f.certainty == "confirmed").collect();
            let wrong = fs.iter().any(|f| f.relation != relation);
            let mismatch = !wrong && fs.iter().any(|f| f.kind != kind);
            let conflict = !wrong && !mismatch && known.iter().map(|f| f.target).collect::<HashSet<_>>().len() > 1;
            let targets = sorted(fs.iter().map(|f| f.target).collect());
            (wrong, mismatch, conflict, targets, sorted(fs.iter().map(|f| f.evidence).collect()))
        }
        Method::Fuse | Method::Sort => {
            let (mut ids, mut targets, mut refs) = (HashSet::new(), HashSet::new(), HashSet::new());
            let (mut keys, mut all_targets, mut all_refs) = (vec![], vec![], vec![]);
            let (mut wrong, mut mismatch, mut conflict, mut first) = (false, false, false, None);
            for f in fs {
                if f.subject != x.subject { return Err("denied"); }
                if matches!(method, Method::Fuse) {
                    ids.insert(f.id);
                    targets.insert(f.target);
                    refs.insert(f.evidence);
                } else {
                    keys.push(f.id);
                    all_targets.push(f.target);
                    all_refs.push(f.evidence);
                }
                wrong |= f.relation != relation;
                mismatch |= f.kind != kind;
                if f.certainty == "confirmed" {
                    known.push(f);
                    conflict |= *first.get_or_insert(f.target) != f.target;
                }
            }
            if matches!(method, Method::Fuse) {
                if ids.len() != fs.len() { return Err("invalid"); }
                (wrong, mismatch, conflict, sorted(targets), sorted(refs))
            } else {
                for v in [&mut keys, &mut all_targets, &mut all_refs] {
                    v.sort_unstable();
                    v.dedup();
                }
                if keys.len() != fs.len() { return Err("invalid"); }
                (wrong, mismatch, conflict, all_targets, all_refs)
            }
        }
    };
    let (status, reason) = if wrong { ("invalid", "wrong_relation") }
        else if mismatch { ("invalid", "type_mismatch") }
        else if conflict { ("invalid", "conflict") }
        else if x.coverage != "complete" { ("unresolved", "incomplete") }
        else if fs.is_empty() { ("unresolved", "missing") }
        else if targets.len() > 1 { ("unresolved", "ambiguous") }
        else if known.is_empty() { ("unresolved", "unconfirmed") }
        else { ("valid", "confirmed") };
    let mut confirmed = vec![];
    if status == "valid" {
        confirmed.extend(known.iter().map(|f| f.id));
        confirmed.sort_unstable();
    }
    Ok((status, reason, confirmed, targets, refs))
}

fn main() {
    let mode = std::env::args().nth(1).unwrap();
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let x = parse(&line);
        let count = 8192 / x.facts.len().max(8);
        if mode == "parse" {
            for _ in 0..3 { black_box(parse(&line)); }
            let start = Instant::now();
            let mut total = 0;
            for _ in 0..count {
                total += black_box(parse(black_box(&line))).facts.len();
            }
            println!("{count} {} {total}", start.elapsed().as_nanos());
            continue;
        }
        for (name, method) in [("set", Method::Set), ("fuse", Method::Fuse), ("sort", Method::Sort)] {
            if mode == "check" {
                match evaluate(&x, method) {
                    Ok((s,r,i,t,e)) => println!("{s}\t{r}\t{}\t{}\t{}", i.join(","), t.join(","), e.join(",")),
                    Err(code) => println!("{code}"),
                }
            } else if mode == name {
                for _ in 0..3 { black_box(evaluate(&x, method)).unwrap(); }
                let start = Instant::now();
                let mut total = 0;
                for _ in 0..count {
                    let (_, r, i, t, e) = black_box(evaluate(black_box(&x), method)).unwrap();
                    total += r.len() + i.len() + t.len() + e.len();
                }
                println!("{count} {} {total}", start.elapsed().as_nanos());
            }
        }
    }
}
