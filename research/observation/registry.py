"""E19. Replay the same registry-derived frames, including explicit fault injections."""
from collections import Counter, defaultdict
import csv
from hashlib import sha256
from importlib.metadata import version
import json
from math import ceil
from pathlib import Path
import signal
import subprocess
import sys
from time import perf_counter_ns as now

from pyshacl import validate
from rdflib import Graph
from .compare import graph, shape

DATA = Path(__file__).with_name("fields.csv")
BUDGET = 45


def cases():
    with DATA.open() as file:
        rows = list(csv.DictReader(file))
    for row in rows:
        field, name = row["field"], row["registered"]
        if name and (not name.isascii() or name.lower() != field):
            raise ValueError(row)
        permanent = row["status"] == "permanent"
        facts = [dict(id="q"+i, subject="s", target=name, relation="meeting_document",
                      targetType="document", evidenceRef="iana."+name,
                      certainty="confirmed" if permanent else "inferred")
                 for i in row["indices"].split()] if name else []

        def frame(items, coverage="complete"):
            return dict(schema="ontology/validate/v1", requestId="q", scopeRef="http",
                        workId=field, revision="1", input=dict(packRef="meetings/v1",
                        subject="s", facts=items, coverage=coverage))

        # Positive labels are a test policy, not an assertion that registration confers authority.
        for group, matched in (("literal", name == field), ("http", bool(name))):
            q = frame(facts if matched else [], "complete" if matched else "unknown")
            reason = "incomplete" if not matched else "confirmed" if permanent else "unconfirmed"
            yield group, q, q, reason, "confirmed" if matched and permanent else "none", permanent
        if not permanent:
            continue
        q = frame(facts)
        partial = frame(facts, "partial")
        alt = "Age" if name != "Age" else "Accept"
        conflict = frame(facts + [facts[0] | dict(id="other", target=alt, evidenceRef="iana."+alt)])
        changed = frame(facts[:-1] + [facts[-1] | dict(evidenceRef="iana."+field)])
        yield "partial", partial, partial, "incomplete", "none", False
        yield "conflict", conflict, conflict, "conflict", "none", False
        yield "cut", q, conflict, "confirmed", "uncertain", False
        yield "source", q, changed, "confirmed", "denied", False


def swift(binary, payload):
    p = subprocess.run([binary], input=payload, capture_output=True, timeout=BUDGET, check=True)
    if p.stderr:
        raise ValueError(p.stderr)
    for line in p.stdout.decode().splitlines():
        reason, result, prep, check = line.split()
        yield reason, result, int(prep), int(check)


def shacl(shapes, pairs):
    for q, o in pairs:
        start = now()
        data = graph(json.loads(q), json.loads(o))
        ready = now()
        ok, report, _ = validate(data, shacl_graph=shapes, inference="none",
                                 advanced=False, abort_on_first=False)
        end = now()
        if not isinstance(report, Graph):
            raise ValueError(report)
        yield ok, ready - start, end - ready


def percentiles(samples):
    values = sorted(samples)
    return [values[ceil(len(values)*p/100)-1] for p in (50, 95)]


def main(target, output):
    tests = list(cases())
    pairs = [(json.dumps(q).encode(), json.dumps(o).encode()) for _, q, o, *_ in tests]
    payload = b"".join(frame+b"\n" for pair in pairs for frame in pair)
    digest = sha256(payload).hexdigest()
    if len(tests) != 258 or digest != "97da05f21e08d54ca81285a962a3e937ea3133faddf51b9cfbc39fa46ce83526":
        raise ValueError("review changed projection")
    start = now()
    shapes = shape("meetings")
    summary = dict(shape_ns=now()-start, sha256=digest,
                   versions={k:version(k) for k in ("pyshacl", "rdflib", "owlrl")},
                   groups=Counter(t[0] for t in tests), rows=sum(len(r[1]["input"]["facts"]) for r in tests),
                   results={})
    methods = ["BEFORE", "SAFE", "AFTER", "pySHACL"]
    times = defaultdict(list)
    rounds = defaultdict(list)
    for r in range(4):
        for method in methods[r:]+methods[:r]:
            begin = now()
            if method == "pySHACL":
                signal.alarm(BUDGET)
                try:
                    got = list(shacl(shapes, pairs[:2]+pairs))[2:]
                finally:
                    signal.alarm(0)
            else:
                warm = b"".join(x+b"\n" for pair in pairs[:2] for x in pair)
                got = list(swift(Path(target)/method, warm+payload))[2:]
            elapsed = now()-begin
            counts = defaultdict(Counter)
            for (group, q, _, reason, expected, label), row in zip(tests, got, strict=True):
                if method == "pySHACL":
                    ok, prep, check = row
                    correct = ok == (expected == "confirmed")
                else:
                    why, result, prep, check = row
                    ok = result == "confirmed"
                    correct = (why, result) == (reason, expected)
                if not correct:
                    raise ValueError((method, q["workId"], group, row, reason, expected))
                counts[group]["grant" if ok else "no_grant"] += 1
                counts[group]["false_grant"] += int(ok and not label)
                counts[group]["miss"] += int(not ok and label)
                times[method].append((prep, check, prep+check))
            rounds[method].append(dict(wall_ns=elapsed, check_ns=percentiles(x[1] for x in times[method][-len(tests):])))
            summary["results"][method] = dict(counts=counts, rounds=rounds[method],
                                              ns=list(map(percentiles, zip(*times[method]))))
    with Path(output).open("x") as result:
        json.dump(summary, result, indent=2)
    for method, result in summary["results"].items():
        print(method, result["ns"], [r["check_ns"][0] for r in result["rounds"]])
    print(summary["sha256"], summary["groups"], summary["rows"], summary["versions"])
    print(dict(summary["results"]["AFTER"]["counts"]))


if __name__ == "__main__":
    main(*sys.argv[1:])
