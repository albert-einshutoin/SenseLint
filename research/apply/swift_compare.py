"""Compile only in-memory variants of the same kernel, and fail on source drift."""
from collections import defaultdict
from hashlib import sha256
import json
import os
from pathlib import Path
import random
import statistics
import subprocess

from . import rules
from research.selection import run as ref
from research.proof import compare

KERNEL = Path("Sources/SenseLint/FactValidation.swift")
PIVOT = """if let first = confirmed.first, confirmed.contains(where: { $0.target != first.target }) {
            return result("invalid", "conflict")
        }"""
PREVIOUS = r'if Set(confirmed.map(\.target)).count > 1 { return result("invalid", "conflict") }'
UNIQUE = """
private func distinct(_ values: [String]) -> [String] {
    values.sorted().reduce(into: [String]()) { result, value in
        if result.last != value { result.append(value) }
    }
}
"""


def change(source, old, new):
    if source.count(old) != 1:
        raise ValueError(f"review benchmark substitution: {old}")
    return source.replace(old, new)


def variants():
    current = KERNEL.read_text()
    yield "pivot", current
    yield "set", change(current, PIVOT, PREVIOUS)
    # Hold the conflict check fixed, change only the three remaining sets.
    sort = change(current, r"Set(input.facts.map(\.id))", r"distinct(input.facts.map(\.id))")
    for field in ("target", "evidenceRef"):
        rows = f"facts.map(\\.{field})"
        sort = change(sort, f"Set({rows}).sorted()", f"distinct({rows})")
    yield "sort", sort + UNIQUE


def workloads():
    yield from compare.workloads()
    cases = list(compare.workloads())
    for x in (cases[3], cases[7], cases[12]):
        for seed in (7, 90):
            rows = x["input"]["facts"].copy()
            random.Random(seed).shuffle(rows)
            yield ref.example(f"{x['name']}-{seed}", x["output"]["reason"], rows)
    yield list(ref.workloads())[-1]


def run():
    sources = sorted(p for p in KERNEL.parent.glob("*.swift") if p != KERNEL)
    checks = list(rules.cases())
    work = list(workloads())
    lines = [ref.envelope(c["input"]) for c in checks + work]
    hashes = {}
    for name, src in variants():
        hashes[name] = sha256(src.encode()).hexdigest()
        subprocess.run(["swiftc", "-O", "-j", "1", "-swift-version", "6", "-whole-module-optimization",
                        "-parse-as-library", "-module-cache-path", ref.BIN / "modules",
                        *sources, "research/selection/Probe.swift", "-", "-o", ref.BIN / ("probe-" + name)],
                       text=True, input=src, check=True, timeout=120)
        result, _ = ref.invoke(name, "check", lines)
        if len(result) != len(lines) * 5:
            raise ValueError('incomplete results')
        for i, c in enumerate(checks + work):
            if (json.loads(result[5*i]) != c.get('output', c.get('error'))
                    or json.loads(result[5*i+2]) != rules.expected(c)):
                raise ValueError((name, c['name']))
    entries = [(k, m) for k in hashes for m in ("ref", "wire")]
    measurements, readbacks = [], {}
    series = defaultdict(list)
    for block in range(len(entries)):
        for method, mode in entries[block:] + entries[:block]:
            out, _ = ref.invoke(method, mode, lines[-len(work):])
            for c, row in zip(work, out, strict=True):
                count, ns, check = map(int, row.split())
                key = (c['name'], mode)
                if ns <= 0 or readbacks.setdefault(key, (count, check)) != (count, check):
                    raise ValueError((method, key))
                series['/'.join([c['name'], mode, method])].append(ns / count / 1000)
                measurements.append([block, c['name'], mode, method, count, ns, check])
    return dict(sha256=hashes, checks=len(lines), rows=measurements,
                us={k: [f(v) for f in (min, statistics.median, max)] for k, v in series.items()})


if __name__ == "__main__":
    result = run()
    with (Path(os.environ['R']) / 'swift.json').open('x') as out:
        json.dump(result, out, indent=2)
    print(result["checks"], len(result["rows"]), result["sha256"])
