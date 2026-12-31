"""E13–E16. Synthetic v1 decisions and separate, explicitly simulated host labels."""
from collections import Counter
from itertools import combinations_with_replacement, product
import json
import subprocess
import sys

from script.stream import decode_reply

PACKS = ["contacts","meetings"]


def ask(cli, inputs):
    lines = "".join(json.dumps(i)+"\n" for i in inputs)
    p = subprocess.run([cli], input=lines, text=True, capture_output=True, check=True, timeout=30)
    rows = list(map(decode_reply, p.stdout.splitlines()))
    assert not p.stderr and len(rows) == len(inputs)
    return rows


def req(pack, coverage, a, b, same=False):
    rel, ty = ("billing_contact","person") if pack=="contacts" else ("meeting_document","document")
    rows = [dict(id="f"+str(i), subject="s", target=t, certainty=c, relation=rel,
                 targetType=ty, evidenceRef="e"+str(1 if same else i))
            for i,(t,c) in enumerate((a,b),1)]
    return dict(schema="ontology/validate/v1",requestId="r",scopeRef="A",workId="w",revision="2",
                input=dict(packRef=pack+"/v1",subject="s",coverage=coverage,facts=rows))


def matrix():
    kinds = list(product("pq",["confirmed","explicit","inferred"]))
    inputs, expected, prefix = [], [], []
    for pack, cov, same, (a,b) in product(PACKS,["complete","partial","unknown"],
                                          [False,True],combinations_with_replacement(kinds,2)):
        q = req(pack,cov,a,b,same)
        fs = q["input"]["facts"]
        ids = sorted(f["id"] for f in fs if f["certainty"]=="confirmed")
        targets = sorted({a[0],b[0]})
        if len(targets)==len(ids)==2: status,reason = "invalid","conflict"
        elif cov!="complete": status,reason = "unresolved","incomplete"
        elif len(targets)>1: status,reason = "unresolved","ambiguous"
        elif not ids: status,reason = "unresolved","unconfirmed"
        else: status,reason = "valid","confirmed"
        for order in [fs,fs[::-1]]:
            inputs.append(q | {"input":q["input"] | {"facts":order}})
            expected.append(dict(status=status,reason=reason,candidates=targets,
                                 typedFactIds=ids if status=="valid" else [],
                                 evidenceRefs=["e1"] if same else ["e1","e2"]))
            if cov=="complete" and order[0]["certainty"]=="confirmed" and len(targets)>1:
                prefix.append(len(inputs)-1)
    return inputs, expected, prefix


def decisions(cli):
    inputs, expected, prefix = matrix()
    out = [r["output"] for r in ask(cli, inputs)]
    assert len(out)==504 and out==expected and out[::2]==out[1::2]
    cut = [truncate(inputs[i]) for i in prefix]
    assert len(cut)==24 and all(r["output"]["status"]=="valid" for r in ask(cli, cut))
    return {"reasons": Counter(r["reason"] for r in out),
            "false_complete": Counter(out[i]["reason"] for i in prefix)}


def truncate(q):
    return q | {"input":q["input"] | {"facts":q["input"]["facts"][:1]}}


def audit(cli):
    # Fixed labels concern the evidence for f1, independently of the CLI answer.
    cases = [
     ("current","P",{}), ("unsampled","P",dict(trace=False)),
     ("resolved","P",dict(objection="n",resolution="n",wall="reversed")),
     ("other-scope","F",dict(scope="B")), ("other-version","F",dict(version="1")),
     ("other-subject","F",dict(subject="x")), ("other-target","F",dict(target="q")),
     ("other-role","F",dict(role="general")), ("source-swapped","F",dict(source="e2")),
     ("withdrawn","F",dict(withdraws="f1")),
     ("combined","F",dict(scope="B",withdraws="f1",objection="n",authority=None)),
     ("trace-only","U",dict(original=False)),
     ("unverified","U",dict(authority=None)),
     ("partial","U",dict(complete=False)),
     ("unlinked","U",dict(objection="n",resolution="m")),
     ("later-clock","U",dict(objection="n",wall="later"))]
    labels = Counter()
    for pack in PACKS:
        q = req(pack,"complete",("p","confirmed"),("p","inferred"))
        f = q["input"]["facts"][0]
        binding = dict(scope="A",version="src2",subject="s",target="p",role=f["relation"],source="e1")
        base = dict(binding,original=True,authority=True,complete=True,objection=None,
                    resolution=None,withdraws=None,trace=True,wall="normal")
        replies = ask(cli, [q]*len(cases))
        assert all(r==replies[0] and r["output"]["typedFactIds"]==["f1"]
                   and r["output"]["reason"]=="confirmed" for r in replies)
        for (name,label,delta),reply in zip(cases,replies,strict=True):
            e = base | delta
            if not e["original"]: checked = "U"
            elif any(e[k]!=v for k,v in binding.items()) or e["withdraws"]=="f1": checked = "F"
            elif not e["authority"] or not e["complete"] or e["objection"]!=e["resolution"]: checked = "U"
            else: checked = "P"
            assert checked==label
            labels[checked] += 1
        wrong = q | {"input":q["input"] | {"facts":[f | {"subject":"x"}]}}
        extra = q | {"input":q["input"] | {"facts":[f | {"sourceRevision":"src1"}]}}
        probes = ask(cli, [wrong,extra,q | {"scopeRef":"B"},q | {"revision":"1"}])
        assert [r["error"]["code"] for r in probes[:2]]==["denied","invalid"]
        assert all(r["output"]==replies[0]["output"] for r in probes[2:])
        assert probes[2]["scopeRef"]=="B" and probes[3]["expectedRevision"]=="1"
    assert labels==dict(P=6,F=16,U=10)
    count = sum(labels.values())
    return dict(labels=labels, lower=labels["P"]/count, upper=(labels["P"]+labels["U"])/count)


def objections():
    # Two events with the same subject, target and claim. Only the first is an authorized clearance.
    variants = [
     ("clear","allow","n","clear",True,"A","src2"),
     ("read","hold","n","read",True,"A","src2"),
     ("parallel","hold",None,"clear",True,"A","src2"),
     ("different","hold","m","clear",True,"A","src2"),
     ("unknown","hold","n","clear",None,"A","src2"),
     ("foreign","stop","n","clear",True,"B","src2"),
     ("old","stop","n","clear",True,"A","src1"),
     ("combined","stop","m","read",None,"B","src1")]
    scores = {k: Counter() for k in ("clock", "parent", "typed")}
    for (name,want,parent,act,auth,scope,ver),later,reverse in product(variants,[False,True],[False,True]):
        pair = [dict(id="n",time=2),dict(id="d",time=3 if later else 1,parent=parent,
                act=act,auth=auth,scope=scope,ver=ver)]
        if reverse: pair.reverse()
        n,d = sorted(pair,key=lambda x:x["id"]=="d")
        def verdict(condition):
            if d["scope"]!="A" or d["ver"]!="src2": return "stop"
            return "allow" if d["auth"] and condition else "hold"
        match = d["parent"]==n["id"]
        clears = d["act"]=="clear"
        methods = dict(clock=verdict(clears and d["time"]>n["time"]),
                       parent=verdict(match),typed=verdict(match and clears))
        assert methods["typed"]==want
        for method,result in methods.items():
            scores[method][want+"->"+result] += 1
    assert scores["clock"]["hold->allow"] == scores["parent"]["hold->allow"] == 4
    assert scores["typed"] == {"allow->allow":4,"hold->hold":16,"stop->stop":12}
    return scores


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("assertions required")
    print(json.dumps(dict(E13=decisions(sys.argv[1]), E15=audit(sys.argv[1]), E16=objections()),indent=2))
