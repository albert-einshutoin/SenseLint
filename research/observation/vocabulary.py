"""E24. Hand-labelled synthetic snapshots. Compare acceptance only, without RDF inference."""
from copy import deepcopy
from functools import lru_cache
from importlib.metadata import version
import json
import subprocess
import sys

from pyshacl import validate
from rdflib import Graph, Literal, Namespace

X = Namespace("urn:senselint:")
NOW = "2026-12-01T00:00:00Z"
BEFORE = "2026-11-30T00:00:00Z"
AFTER = "2026-12-02T00:00:00Z"


def examples(namespace, subject_type, relation, target_type, maximum, origins):
    rule = dict(relation=relation, targetType=target_type, minCount=1, maxCount=maximum, minOrigins=origins)
    pack = dict(namespace=namespace, subjectType=subject_type, revision="1", rules=[rule])
    sources = [dict(id=s, kind="original") for s in "ABCD"]
    sources += [dict(id="ai", kind="ai"), dict(id="copy", kind="copy", parent="A"),
                dict(id="quote", kind="copy", parent="copy")]

    def row(source, target="x", basis="checkedOriginal", certainty="confirmed", start=NOW, end=AFTER):
        fact = dict(subject="item", relation=relation, target=target, targetType=target_type,
                    certainty=certainty, evidenceRef=source)
        return dict(fact=fact, basis=basis, validFrom=start, validUntil=end, observedAt=BEFORE)

    def case(name, expected, rows, *, rev="1", withdrawn=None, at=NOW, complete=True,
             objection=False, unknown=False, wrong=None):
        snapshot = dict(context=dict(requestId="r", scopeRef="s", workId="w", revision="req"),
                        namespace=namespace, vocabularyRevision=rev, sourceRevision="ledger", subject="item",
                        subjectType=subject_type, rows=deepcopy(rows), sources=deepcopy(sources))
        for i, r in enumerate(snapshot["rows"]):
            r["fact"]["id"] = f"row{i}"
        for source in snapshot["sources"]:
            if source["id"] == withdrawn:
                source["withdrawnAt"] = at
        if wrong == "subjectType":
            snapshot["subjectType"] = "other"
        elif wrong:
            snapshot["rows"][-1]["fact"][wrong] = "other"
        return dict(name=namespace + "/" + name, expected=expected, snapshot=snapshot, vocabulary=pack,
                    complete=complete, objection=objection, unknown=unknown)

    good = [row(s) for s in "AB"[:origins]]
    yield case("start", True, good)
    yield case("reverse", True, good[::-1])
    yield case("multiple", True, good + [row("C")])
    yield case("same-ai", True, good + [row("ai", basis="ai")])
    yield case("same-copy", True, good + [row("quote")])
    yield case("past", True, good + [row("C", "old", start=BEFORE, end=NOW)])
    yield case("future", True, good + [row("C", "new", start=AFTER, end="2026-12-03T00:00:00Z")])
    yield case("future-withdrawal", True, good, withdrawn="A", at=AFTER)
    yield case("unrelated-withdrawal", True, good, withdrawn="D")
    yield case("none", False, [])
    yield case("ai-only", False, [row("ai")])
    yield case("model-cites-original", False, [row(s, basis="ai") for s in "AB"])
    yield case("extraction", False, [row(s, basis="extraction") for s in "AB"])
    yield case("copy-only", False, [row("copy"), row("quote")])
    yield case("single-origin", origins == 1, [row("A"), row("A"), row("quote")])
    yield case("ai-alternative", False, good + [row("ai", "other", basis="ai")])
    yield case("inferred", False, [row(s, certainty="inferred") for s in "AB"])
    yield case("two-targets", maximum == 2, good + [row("C", "y"), row("D", "y")])
    yield case("three-targets", False, good + [row("C", "y"), row("D", "z")])
    yield case("end", False, [row(s, start=BEFORE, end=NOW) for s in "AB"])
    yield case("revoked", False, good, withdrawn="A")
    yield case("withdrawn-parent", False, good + [row("quote")], withdrawn="copy")
    yield case("partial", False, good, complete=False)
    yield case("dispute", False, good, objection=True)
    yield case("authority", False, good, unknown=True)
    yield case("stale", False, good, rev="old")
    for key in ("subjectType", "targetType", "relation"):
        yield case(key, False, good, wrong=key)
    if origins == 2:
        yield case("per-target", False, good + [row("C", "y"), row("C", "y")])
        yield case("copies-of-revoked", False, [row("quote"), row("C"), row("D")], withdrawn="A")


@lru_cache
def shapes(subject_type, relation, target_type, minimum, maximum, origins, enriched):
    extra = """
       x:rootShape sh:property [sh:path x:complete; sh:hasValue true],
           [sh:path x:objection; sh:hasValue false], [sh:path x:unknown; sh:hasValue false],
           [sh:path x:revision; sh:hasValue "1"],
           [sh:path (x:activeRow x:source [sh:zeroOrMorePath x:parent] x:withdrawn); sh:maxCount 0].
       x:support a sh:NodeShape; sh:targetObjectsOf x:activeTarget;
           sh:property [sh:path x:origin; sh:minCount %d].
    """ % origins if enriched else ""
    return Graph().parse(format="turtle", data=f"""
       @prefix sh: <http://www.w3.org/ns/shacl#> .
       @prefix x: <urn:senselint:> .
       x:rootShape a sh:NodeShape; sh:targetNode x:root;
          sh:property [sh:path x:subjectType; sh:hasValue "{subject_type}"],
             [sh:path x:activeTarget; sh:minCount {minimum}; sh:maxCount {maximum}].
       x:rows a sh:NodeShape; sh:targetObjectsOf x:row;
          sh:property [sh:path x:relation; sh:hasValue "{relation}"],
             [sh:path x:targetType; sh:hasValue "{target_type}"].
       {extra}
    """)


def conforms(example, enriched):
    snap, pack = example["snapshot"], example["vocabulary"]
    rule = pack["rules"][0]
    shape = shapes(pack["subjectType"], rule["relation"], rule["targetType"],
                   rule["minCount"], rule["maxCount"], rule["minOrigins"], enriched)
    g = Graph()
    for field in ("complete", "unknown", "objection"):
        g.add((X.root, X[field], Literal(example[field])))
    g.add((X.root, X.revision, Literal(snap["vocabularyRevision"])))
    g.add((X.root, X.subjectType, Literal(snap["subjectType"])))
    kinds = {}
    for s in snap["sources"]:
        kinds[s["id"]] = s["kind"]
        node = X["source/" + s["id"]]
        if "parent" in s:
            g.add((node, X.parent, X["source/" + s["parent"]]))
        if "withdrawnAt" in s and s["withdrawnAt"] <= NOW:
            g.add((node, X.withdrawn, Literal(True)))
    for r in snap["rows"]:
        f = r["fact"]
        node, target, source = X["row/" + f["id"]], X["target/" + f["target"]], X["source/" + f["evidenceRef"]]
        g.add((X.root, X.row, node))
        for key in ("targetType", "relation"):
            g.add((node, X[key], Literal(f[key])))
        g.add((node, X.source, source))
        if enriched and not r["validFrom"] <= NOW < r["validUntil"]:
            continue
        g.add((X.root, X.activeRow, node))
        g.add((X.root, X.activeTarget, target))
        if (r["basis"] == "checkedOriginal" and kinds[f["evidenceRef"]] == "original"
                and f["certainty"] == "confirmed"):
            g.add((target, X.origin, source))
    passed, report, _ = validate(g, shacl_graph=shape, inference="none", advanced=False)
    if not isinstance(report, Graph):
        raise RuntimeError(report)
    return passed


def main(binary):
    cases = [*examples("contacts", "contract", "billing_contact", "person", 1, 1),
             *examples("meetings", "meeting", "meeting_document", "document", 1, 1),
             *examples("warehouse", "lot", "inspection", "report", 2, 2)]
    frames = [json.dumps({k: json.dumps(v) if k in ("snapshot", "vocabulary") else v
                          for k, v in c.items() if k not in ("expected", "name")}) for c in cases]
    run = subprocess.run([binary], input="\n".join(frames)+"\n", capture_output=True, text=True,
                         timeout=45, check=True)
    if run.stderr:
        raise RuntimeError(run.stderr)
    records = []
    for case, line in zip(cases, run.stdout.splitlines(), strict=True):
        baseline, raw = line.split(" ", 1)
        decision = json.loads(raw)
        accepted = decision["status"] == "valid"
        if accepted != case["expected"] or bool(decision["typedFactIds"]) != accepted:
            raise ValueError((case["name"], decision))
        records.append(dict(name=case["name"], expected=case["expected"], result=decision, swift=accepted,
                            v1=None if baseline == "outside_v1" else baseline == "valid",
                            cardinality=conforms(case, False), enriched=conforms(case, True)))
    counts = {}
    for method in ("v1", "cardinality", "enriched", "swift"):
        group = [x for x in records if x[method] is not None]
        counts[method] = dict(total=len(group), positive=sum(x["expected"] for x in group),
                              falseConfirmation=sum(x[method] and not x["expected"] for x in group),
                              unnecessaryHold=sum(not x[method] and x["expected"] for x in group))
    print(json.dumps(dict(versions={p: version(p) for p in ("pyshacl", "rdflib", "owlrl")},
                          counts=counts, records=records), indent=2))


if __name__ == "__main__":
    main(sys.argv[1])
