"""E21. Two simulated devices. One immutable corpus for the old helper, Swift and pySHACL."""
from collections import Counter
import csv
from datetime import date
from hashlib import sha256
import json
from pathlib import Path
import sys

from .authority import HISTORY, measure, restart_frames, snapshots
from research.evidence import req, truncate

FIELDS = ("id", "subject", "relation", "target", "evidenceRef")


def reports(p):
    original = {k:p[k] for k in FIELDS} | dict(basis="verifiedOriginal")
    a = dict(device="A", round="r2", version=p["current"], standing="verified", complete=True,
             objections=[], cleared=[], original=original)
    return a, a | dict(device="B")


def tests():
    with HISTORY.open() as f:
        rows = [r for r in csv.DictReader(f) if
                (date.fromisoformat(r["end"] or r["asof"])-date.fromisoformat(r["start"])).days >= 365]
    for group, p, label in snapshots(rows):
        if group != "history":
            continue
        a, b = reports(p)
        b["standing"] = p["standing"]
        local = p | dict(standing="verified")
        if label.startswith("grant"):
            control = local
        yield "offline", local | dict(devices=[a]), "hold"
        yield "resumed", local | dict(devices=[a,b]), label
    # No source check is inferred from OCR text, recognition score or replica agreement.
    tables = json.loads(Path(__file__).with_name("ocr.json").read_text())
    for table in tables:
        lang = table["lang"]
        role = "請求担当者" if lang == "ja-JP" else "Billing contact"
        cells = table["cells"]
        for kind, target in (("table","ID-101"), ("ocr",cells[3][0]), ("wrongRow",cells[1][0])):
            q = truncate(req("contacts","complete",(target,"confirmed"),("p","inferred")))
            q["workId"] = lang+"-"+str(table["size"])
            f = q["input"]["facts"][0]
            f["evidenceRef"] = "page1-r1" if kind=="wrongRow" else "page1-r2"
            p = dict(request=json.dumps(q), observation=json.dumps(q), scopeRef="A", workId=q["workId"],
                     sourceRevision="src", current="src", standing="verified", complete=True,
                     objections=[], cleared=[], **{k:f[k] for k in FIELDS})
            a,b = reports(p)
            for d in (a,b):
                d["original"] = d["original"] | dict(basis="table" if kind=="table" else "ocr")
            yield kind, p | dict(devices=[a.copy(),b.copy()]), "hold"
            for d in (a,b):
                d["original"] = d["original"] | dict(basis="verifiedOriginal", target="ID-101",
                                                     evidenceRef="page1-r2")
            label = "grant f1 ID-101 page1-r2" if kind != "wrongRow" and target=="ID-101" else "stop"
            if kind=="ocr" and cells[2][0]!=role:
                # A damaged role label cannot independently establish the intended column.
                b["original"] = b["original"] | dict(basis="unknown")
                if target == "ID-101":
                    label = "hold"
            yield kind+"Checked", p | dict(devices=[a,b]), label
    p = control
    a,b = reports(p)
    for group, change, label in [
        ("round",dict(round="r1"),"stop"), ("revision",dict(version="earlier"),"stop"),
        ("forbidden",dict(standing="forbidden"),"stop"), ("partial",dict(complete=False),"hold"),
        ("open",dict(objections=["n"]),"hold"), ("closedDiff",dict(objections=["n"],cleared=["n"]),"hold"),
        ("missingOriginal",dict(original=None),"hold")]:
        for order in ([a,b | change],[b | change,a]):
            yield group, p | dict(devices=order), label


def shacl():
    from rdflib import Literal
    from rdflib.namespace import SH, RDF
    from pyshacl import validate
    from .compare import X, graph, shape
    ttl = """
        @prefix x: <urn:sense:> .
        @prefix sh: <http://www.w3.org/ns/shacl#> .
        x:rootShape sh:property [ sh:path x:reports ; sh:equals x:required ; sh:severity sh:Warning ] ;
                    sh:property [ sh:path x:Aevents ; sh:equals x:Bevents ; sh:severity sh:Warning ] .
        x:deviceShape a sh:NodeShape ; sh:targetObjectsOf x:reports ;
            sh:property [ sh:path x:round ; sh:hasValue "r2" ] ;
            sh:property [ sh:path x:version ; sh:equals x:current ] ;
            sh:property [ sh:path x:standing ; sh:in ("verified" "unknown") ] ;
            sh:property [ sh:path x:standing ; sh:hasValue "verified" ; sh:severity sh:Warning ] ;
            sh:property [ sh:path x:objections ; sh:equals x:cleared ; sh:severity sh:Warning ] ;
            sh:property [ sh:path x:complete ; sh:hasValue true ; sh:severity sh:Warning ] ;
            sh:property [ sh:path x:basis ; sh:hasValue "verifiedOriginal" ; sh:severity sh:Warning ] .
    """
    for k in FIELDS:
        ttl += f"x:deviceShape sh:property [ sh:path x:{k} ; sh:equals x:original_{k} ] .\n"
    shapes = {k+"/v1":shape(k).parse(data=ttl,format="turtle") for k in ("contacts","meetings")}
    for line in sys.stdin:
        p = json.loads(line)
        q = json.loads(p["request"])
        data = graph(q,json.loads(p["observation"]))
        for peer in ("A","B"):
            data.add((X.root,X.required,X[peer]))
        for d in p["devices"]:
            node = X[d["device"]]
            data.add((X.root,X.reports,node))
            data.add((node,X.current,Literal(p["current"])))
            for k in ("round","version","complete","standing"):
                data.add((node,X[k],Literal(d[k])))
            for k in ("objections","cleared"):
                for event in d[k]:
                    data.add((node,X[k],Literal(event)))
                    if k=="objections":
                        data.add((X.root,X[d["device"]+"events"],Literal(event)))
            if d["original"]:
                data.add((node,X.basis,Literal(d["original"]["basis"])))
                for k in FIELDS:
                    data.add((node,X[k],Literal(p[k])))
                    data.add((node,X["original_"+k],Literal(d["original"][k])))
        ok, report, _ = validate(data, shacl_graph=shapes[q["input"]["packRef"]], inference="none",
                                 advanced=False, abort_on_first=False)
        if ok:
            print("grant",p["id"],p["target"],p["evidenceRef"])
        else:
            reasons = {report.value(n,SH.resultSeverity) for n in report.subjects(RDF.type,SH.ValidationResult)}
            if not reasons or not reasons <= {SH.Warning,SH.Violation}:
                raise ValueError(reasons)
            print("stop" if SH.Violation in reasons else "hold")


def run(old, new, output):
    items = list(tests())
    payload = b"".join(json.dumps(p).encode()+b"\n" for _,p,_ in items)
    expected = [(g,y) for g,_,y in items]
    baseline = [(g,"grant f1 "+p["target"]+" "+p["evidenceRef"]) for g,p,_ in items]
    methods = dict(old=[old], new=[new,"--reconnect"], shacl=[sys.executable,"-u","-B","-m",
                                                                 "research.observation.reconnect","shacl"])
    results = dict(payload=sha256(payload).hexdigest(), bytes=len(payload), n=len(items),
                   labels=Counter(g+"."+y.split()[0] for g,y in expected))
    names = list(methods)
    for i in range(len(names)):
        for name in names[i:]+names[:i]:
            trial = measure(methods[name],payload,baseline if name=="old" else expected)
            results.setdefault(name,[]).append(trial)
            print(i,name,trial["wall"],trial["cpu"],trial["rss"],flush=True)
    withdrawn = next(p for group,p,y in items if group=="resumed" and y=="stop")
    a,b = withdrawn["devices"]
    stale = b | dict(round="r1",standing="verified")
    # A trusted roster is still required after a worker restart.
    sequence = [([a],"hold"), ([a,b],"stop"), ([a,stale],"stop"), ([b,a],"stop")]
    checks = [(json.dumps(withdrawn | dict(devices=peers)).encode()+b"\n", y.encode()) for peers,y in sequence]
    results["restart"] = {name:restart_frames(methods[name], checks) for name in ("new","shacl")}
    with Path(output).open("x") as f:
        json.dump(results,f,indent=2)
    print(len(items),results["labels"])


if __name__ == "__main__":
    if sys.argv[1:]==["shacl"]:
        shacl()
    else:
        run(*sys.argv[1:])
