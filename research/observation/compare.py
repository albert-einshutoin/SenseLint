"""Compare confirmation eligibility on identical typed request/observation pairs."""
from collections import Counter
from copy import deepcopy
from importlib.metadata import version
import json
import subprocess
import sys

from pyshacl import validate
from rdflib import Graph, Literal, Namespace
from research.evidence import PACKS, matrix, req, truncate

X = Namespace("urn:sense:")
HEADER = ("schema", "requestId", "scopeRef", "workId", "revision")
FIELDS = ("subject", "relation", "targetType", "target", "certainty", "evidenceRef")


def shape(pack):
    # IDs identify nodes. Compare predicates on each node, never aggregate sources across nodes.
    def equal(name):
        return f'sh:property [ sh:path x:{name} ; sh:equals x:o_{name} ] .'

    relation, kind = {"contacts": ("billing_contact", "person"),
                      "meetings": ("meeting_document", "document")}[pack]
    ttl = f"""
        @prefix sh: <http://www.w3.org/ns/shacl#> .
        @prefix x: <urn:sense:> .
        x:rootShape a sh:NodeShape ; sh:targetNode x:root ;
          sh:property [ sh:path x:coverage ; sh:hasValue "complete" ] ;
          sh:property [ sh:path (x:row x:target) ; sh:minCount 1 ; sh:maxCount 1 ] ;
          sh:property [ sh:path (x:row x:certainty) ; sh:hasValue "confirmed" ] .
        x:factShape a sh:NodeShape ; sh:targetObjectsOf x:row ;
          sh:property [ sh:path x:subject ; sh:hasValue "s" ] ;
          sh:property [ sh:path x:relation ; sh:hasValue "{relation}" ] ;
          sh:property [ sh:path x:targetType ; sh:hasValue "{kind}" ] .
    """
    for key in (*HEADER, "packRef", "subject", "coverage", "row"):
        ttl += "x:rootShape " + equal(key) + "\n"
    for key in FIELDS:
        ttl += "x:factShape " + equal(key) + "\n"
    return Graph().parse(data=ttl, format="turtle")


def graph(request, observed):
    data = Graph()
    for prefix, q in [("", request), ("o_", observed)]:
        for k in HEADER:
            data.add((X.root, X[prefix+k], Literal(q[k])))
        for k in ("packRef", "subject", "coverage"):
            data.add((X.root, X[prefix+k], Literal(q["input"][k])))
        for f in q["input"]["facts"]:
            node = X[f["id"]]
            data.add((X.root, X[prefix+"row"], node))
            for k in FIELDS:
                data.add((node, X[prefix+k], Literal(f[k])))
    return data


def pairs():
    inputs, expected, cut = matrix()
    for q, y in zip(inputs, expected, strict=True):
        yield "matrix", q, q, "confirmed" if y["status"]=="valid" else "none"
    for i in cut:
        yield "cut", truncate(inputs[i]), inputs[i], "uncertain"
    for pack in PACKS:
        q = req(pack, "complete", ("p", "confirmed"), ("p", "inferred"))
        for key, value, code in [("scopeRef","B","denied"), ("revision","1","stale"),
                                 ("workId","other","denied"), ("requestId","other","denied")]:
            yield key, q, q | {key:value}, code
        for key, value in [("target","q"), ("subject","x"), ("certainty","explicit"),
                           ("relation","other"), ("targetType","other"), ("evidenceRef","x")]:
            other = deepcopy(q)
            other["input"]["facts"][1][key] = value
            yield key, q, other, "denied"
        other = deepcopy(q)
        a, b = other["input"]["facts"]
        a["evidenceRef"], b["evidenceRef"] = b["evidenceRef"], a["evidenceRef"]
        yield "swap", q, other, "denied"
        yield "missing", q, truncate(q), "uncertain"
        yield "partial", q, q | {"input":q["input"] | {"coverage":"partial"}}, "uncertain"
        yield "order", q, q | {"input":q["input"] | {"facts":q["input"]["facts"][::-1]}}, "confirmed"


def main(probe):
    tests = list(pairs())
    payload = "".join(json.dumps(x)+"\n" for _, q, o, _ in tests for x in (q,o))
    swift = subprocess.run([probe], input=payload, text=True, capture_output=True,
                           timeout=45, check=True)
    if swift.stderr or len(tests) != 556:
        raise ValueError((swift.stderr, len(tests)))
    shapes = {p+"/v1": shape(p) for p in PACKS}
    results = Counter()
    groups = Counter()
    for (group, q, o, expected), got in zip(tests, swift.stdout.splitlines(), strict=True):
        conforms, report, _ = validate(graph(q,o), shacl_graph=shapes[q["input"]["packRef"]],
                                       inference="none", advanced=False, abort_on_first=False)
        if not isinstance(report, Graph) or got != expected or conforms != (expected=="confirmed"):
            raise ValueError((group, q, o, expected, got, conforms))
        results[got] += 1
        groups[group] += 1
    print(json.dumps(dict(versions={k:version(k) for k in ("pyshacl","rdflib","owlrl")},
                          matched=len(tests), swift=results, groups=groups), indent=2))


if __name__ == "__main__":
    main(sys.argv[1])
