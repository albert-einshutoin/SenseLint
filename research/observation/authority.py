"""E20. Verify administrative dispositions, not predictions. Workers see the host's attestation."""
from collections import Counter
import csv
from datetime import date
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import resource
from statistics import median
import subprocess
import sys
from time import perf_counter

from research.evidence import req, truncate
from script.stream import exchange

HISTORY = Path(__file__).with_name("history.csv")


def snapshots(rows):
    for row in rows:
        q = truncate(req("meetings", "complete", ("p", "confirmed"), ("p", "inferred")))
        q["workId"] = row["indication"]
        f = q["input"]["facts"][0]
        f.update(target=row["product"], evidenceRef="initial."+row["start"])
        token = row["end"] or row["asof"]
        p = dict(request=json.dumps(q), observation=json.dumps(q), scopeRef="A", workId=q["workId"],
                 current=token, sourceRevision=token, complete=True, objections=[], cleared=[],
                 standing="unknown", **{k:v for k,v in f.items() if k not in ("certainty", "targetType")})
        grant = "grant f1 "+f["target"]+" "+f["evidenceRef"]
        label = {"converted":grant, "withdrawn":"stop", "open":"hold"}[row["state"]]
        final = p | dict(standing={"converted":"verified", "withdrawn":"withdrawn",
                                   "open":"unknown"}[row["state"]])
        yield "history", final, label
        # Deliberately withhold the last disposition. One refresh, including open cases.
        yield "lost", p | dict(complete=False), "hold"
        yield "refresh", final, label
        if row["record"] in ("w16", "w17"):
            # FR 2022-11631. A request to withdraw is not the effective withdrawal.
            yield "request", p | dict(current="2022-04-15", sourceRevision="2022-04-15",
                                      standing="verified", objections=["request"]), "hold"
            yield "request", final, "stop"
        if row["record"] == "o44":
            # Same product and date as w11, but a different indication.
            yield "mismatch", final | dict(workId="84093b5c6b48c0ea"), "stop"
        if row["record"] == "w32":
            # FR 2012-4424. Proposal, hearing request, hearing and final withdrawal.
            for day in ("2010-12-16", "2010-12-23", "2011-06-29"):
                yield "hearing", p | dict(current=day, sourceRevision=day, standing="verified",
                                           objections=["proposal"]), "hold"
            yield "hearing", final | dict(objections=["proposal"], cleared=["proposal"]), "stop"
        if row["record"] == "c98":
            other = q | {"input":q["input"] | {"facts":[f, f | dict(id="f2", target="other")]}}
            yield "unseen", final | dict(observation=json.dumps(other)), "hold"
            yield "unseen", final, grant
            for change in [dict(standing="forbidden"), dict(workId="7ed74b33b747bf94"),
                           dict(scopeRef="other"), dict(sourceRevision="old"), dict(evidenceRef="other"),
                           dict(target="other"), dict(relation="different")]:
                yield "mismatch", final | change, "stop"
            for cleared, answer in [([], "hold"), (["n2"], "hold"), (["n2", "n1"], grant), (["other"], "stop")]:
                yield "objections", final | dict(objections=["n1", "n2"], cleared=cleared), answer


def shacl():
    from rdflib import Literal
    from rdflib.namespace import SH, RDF
    from pyshacl import validate
    from .compare import X, graph, shape
    shapes = shape("meetings")
    # A missing observation row is uncertainty. Other mismatches stay violations.
    for prop in shapes.objects(X.rootShape, SH.property):
        if shapes.value(prop, SH.path) == X.row:
            shapes.add((prop, SH.severity, SH.Warning))
    fields = ("subject", "target", "relation", "evidenceRef")
    ttl = """
      @prefix x: <urn:sense:> .
      @prefix sh: <http://www.w3.org/ns/shacl#> .
      x:rootShape sh:property [ sh:path x:complete ; sh:hasValue true ; sh:severity sh:Warning ] ;
                  sh:property [ sh:path x:sourceRevision ; sh:equals x:current ] .
      x:factShape sh:property [ sh:path x:standing ; sh:in ("verified" "unknown") ] ;
                  sh:property [ sh:path x:standing ; sh:hasValue "verified" ; sh:severity sh:Warning ] ;
                  sh:property [ sh:path x:cleared ; sh:class x:Objection ] ;
                  sh:property [ sh:path x:objections ; sh:equals x:cleared ; sh:severity sh:Warning ] .
    """
    for node, keys in [("root", ("scopeRef", "workId", "row")), ("fact", fields)]:
        for k in keys:
            ttl += f"x:{node}Shape sh:property [ sh:path x:{k} ; sh:equals x:check_{k} ] .\n"
    shapes.parse(data=ttl, format="turtle")
    for line in sys.stdin:
        p = json.loads(line)
        q = json.loads(p["request"])
        data = graph(q, json.loads(p["observation"]))
        for k in ("scopeRef", "workId"):
            data.add((X.root, X["check_"+k], Literal(p[k])))
        for k in ("current", "sourceRevision", "complete"):
            data.add((X.root, X[k], Literal(p[k])))
        node = X[p["id"]]
        data.add((X.root, X.check_row, node))
        for k in fields:
            data.add((node, X["check_"+k], Literal(p[k])))
        data.add((node, X.standing, Literal(p["standing"])))
        for k in ("objections", "cleared"):
            for value in p[k]:
                ticket = X[p["id"]+"."+value]
                data.add((node, X[k], ticket))
                if k == "objections":
                    data.add((ticket, RDF.type, X.Objection))
        ok, report, _ = validate(data, shacl_graph=shapes, inference="none", advanced=False, abort_on_first=False)
        if ok:
            print("grant", p["id"], data.value(node, X.target), data.value(node, X.evidenceRef))
        else:
            reasons = {report.value(n, SH.resultSeverity) for n in report.subjects(RDF.type, SH.ValidationResult)}
            if not reasons or not reasons <= {SH.Warning, SH.Violation}:
                raise ValueError(reasons)
            print("stop" if SH.Violation in reasons else "hold")


def measure(cmd, payload, expected):
    before = resource.getrusage(resource.RUSAGE_CHILDREN)
    t = perf_counter()
    result = subprocess.run(["/usr/bin/time", "-l", *cmd], input=payload, capture_output=True, check=True, timeout=90)
    wall = perf_counter()-t
    after = resource.getrusage(resource.RUSAGE_CHILDREN)
    cpu = after.ru_utime-before.ru_utime + after.ru_stime-before.ru_stime
    rss = int(re.search(rb"(\d+) +maximum resident set size",result.stderr).group(1))
    counts = Counter()
    for (group, want), got in zip(expected, result.stdout.decode().splitlines(), strict=True):
        if "--base" in cmd:
            if group == "unseen" and want == "hold":
                if got != "hold":
                    raise ValueError((group, want, got))
            elif not got.startswith("grant f1 ") or (want.startswith("grant") and got != want):
                raise ValueError((group, want, got))
        elif got != want:
            raise ValueError((group, want, got))
        counts[group+"."+want.split()[0]+"."+got.split()[0]] += 1
    return dict(wall=wall, cpu=cpu, rss=rss, counts=counts)


def restart(command, rows):
    checks = [(json.dumps(p).encode()+b"\n", label.encode()) for group, p, label in snapshots(rows)
              if group == "history"]
    return restart_frames(command, checks)


def restart_frames(command, checks):
    # Exercise a real worker loss after a good reply, midway through the next frame.
    first, second = checks[:2]
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0) as child:
        try:
            os.set_blocking(child.stdin.fileno(), False)
            os.set_blocking(child.stdout.fileno(), False)
            if exchange(child, first[0]) != first[1]:
                raise ValueError("initial result")
            partial = second[0][:len(second[0])//2]
            if child.stdin.write(partial) != len(partial):
                raise ValueError("short write")
            child.kill()
            if child.wait(timeout=5) >= 0 or child.stdout.read(1) != b"":
                raise ValueError("incomplete frame produced output")
        finally:
            if child.poll() is None:
                child.kill()
    start = perf_counter()
    fresh = subprocess.run(command, input=b"".join(x for x,_ in checks), capture_output=True, check=True, timeout=20)
    if fresh.stdout.splitlines() != [y for _,y in checks] or fresh.stderr:
        raise ValueError("restart failed")
    return perf_counter()-start


def replay(binary, output, mode):
    if sha256(HISTORY.read_bytes()).hexdigest() != "1a00e140dc3132294a164797142e5c3ed59477f760cb5286dbfd4ec1cb7c7724":
        raise ValueError("review changed history")
    with HISTORY.open() as f:
        rows = list(csv.DictReader(f))
    tests = list(snapshots(rows))
    if mode == "history":
        tests = [item for item in tests if item[0] == "history"]
    elif mode != "replay":
        raise ValueError(mode)
    payload = b"".join(json.dumps(data).encode()+b"\n" for _,data,_ in tests)
    expected = [(group,label) for group,_,label in tests]
    stats = {}
    for state in ("converted","withdrawn","open"):
        days = sorted((date.fromisoformat(r["end"] or r["asof"])-date.fromisoformat(r["start"])).days
                      for r in rows if r["state"] == state)
        stats[state] = [len(days), min(days), median(days), max(days)]
    report = dict(days=stats, n=len(tests), bytes=len(payload), input_sha256=sha256(payload).hexdigest(),
                  same_product_date_collisions=sum(n>1 for n in Counter((r["product"],r["start"]) for r in rows).values()))
    commands = {"v1":[binary,"--base"], "review":[binary],
                "shacl":[sys.executable,"-u","-B","-m","research.observation.authority","shacl"]}
    methods = list(commands)
    for name in methods:
        report[name] = []
    for i in range(len(methods)):
        for name in methods[i:]+methods[:i]:
            run = measure(commands[name], payload, expected)
            report[name].append(run)
            print(i, name, run["wall"],run["cpu"],run["rss"],flush=True)
    if mode == "replay":
        selected = [r for r in rows if r["record"] in ("c37", "w32", "o44")]
        report["restart"] = {name:restart(commands[name], selected) for name in ("review", "shacl")}
    with Path(output).open("x") as f:
        json.dump(report, f, indent=2)
    print(stats,report["n"],report["bytes"],report["same_product_date_collisions"])
    for name in methods[:2]:
        print(name,dict(report[name][0]["counts"]))


if __name__ == "__main__":
    if sys.argv[1:] == ["shacl"]:
        shacl()
    else:
        replay(*sys.argv[1:])
