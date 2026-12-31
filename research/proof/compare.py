"""Run under verify-tmp. All children run serially and only consume synthetic inputs."""
from collections import Counter, defaultdict
from hashlib import sha256
import json
import os
from pathlib import Path
import platform
import random
import statistics
import subprocess
import sys

from research.selection import run as ref

HERE = Path('research/proof')
REASONS = ['denied', 'invalid', 'wrong_relation', 'type_mismatch', 'conflict',
           'incomplete', 'missing', 'ambiguous', 'unconfirmed', 'confirmed']


def workloads():
    for n, targets, sources in [(1, 1, 1), (16, 1, 4), (16, 16, 16)] + [
            (128, t, s) for t in (1, 2, 8, 64, 128) for s in (1, 128)]:
        rows = [ref.fact(i, target=f't{i % targets:03}', evidenceRef=f'e{i % sources:03}') for i in range(n)]
        random.Random(42).shuffle(rows)
        yield ref.example(f'n{n}t{targets}e{sources}', 'confirmed' if targets == 1 else 'conflict', rows)
    yield ref.example('ordered', 'conflict', sorted(rows, key=lambda f: f['id']))
    uncertain = [r | dict(certainty='inferred') for r in rows]
    yield ref.example('partial-inferred', 'incomplete', uncertain, coverage='partial')
    yield ref.example('mixed', 'ambiguous', [rows[0]] + uncertain[1:])
    yield ref.example('wrong', 'wrong_relation', rows[:-1] + [rows[-1] | dict(relation='other')], coverage='unknown')


def boundary():
    base = ref.envelope(next(workloads())['input'])
    variants = [
        ('"complete"', '"unknown","coverage":"complete"'),
        ('"confirmed"', '"inferred","certainty":"confirmed"'),
        ('"confirmed"', r'"explicit","\u0063ertainty":"confirmed"'),
        ('"e000"', '"","evidenceRef":"e000"'),
        ('"t000"', '"other","target":"t000"'),
        ('"subject":"s"', '"subject":"outside","subject":"s"'),
        ('"person"', '"document","targetType":"person"'),
        ('"billing_contact"', '"general","relation":"billing_contact"'),
    ]
    duplicates = [base.replace(a, b, 1) for a, b in variants]
    assert len(set(duplicates)) == 8 and base not in duplicates
    normalized = [json.dumps(json.loads(row), separators=(',', ':')) for row in duplicates]
    assert set(normalized) == {base}
    lines = duplicates + [base, base.replace('"id":', '"extra":0,"id":', 1), '{']
    replies, _ = ref.invoke('swift', 'raw', lines + normalized)
    parsed = list(map(json.loads, replies))
    invalid = dict(ref.HEADER, expectedRevision='1', error={'code': 'invalid', 'reason': 'invalid'})
    assert len(parsed) == 19 and parsed[:8] == [invalid] * 8 and parsed[9] == invalid
    assert parsed[10] == {'transportError': 'invalid'}
    assert parsed[8]['output']['reason'] == 'confirmed' and parsed[11:] == [parsed[8]] * 8
    return dict(raw=lines, swift=parsed, moon_expected=[[1, 0]] * 8 + [[1, 1], [1, 1], [0, 0]])


def eligible(x):
    def identifier(s):
        return 1 <= len(s) <= 256 and all(33 <= ord(c) <= 126 for c in s)
    return (x['packRef'] in ('meetings/v1', 'contacts/v1') and identifier(x['subject'])
            and x['coverage'] in ('complete', 'partial', 'unknown') and len(x['facts']) <= 128
            and all(f['certainty'] in ('confirmed', 'explicit', 'inferred')
                    and all(identifier(f[k]) for k in ref.FIELDS if k != 'certainty') for f in x['facts']))


def packed(c):
    if 'error' in c:
        return REASONS.index(c['error']) + 1
    y = c['output']
    return (REASONS.index(y['reason']) + 1 + 16 * len(y['candidates'])
            + 4096 * len(y['evidenceRefs']) + 1048576 * len(y['typedFactIds']))


def lean_check(cases):
    src = (HERE / 'Decision.lean').read_text()
    # Use the same executable definition as the proofs. Compare each reason, not just success.
    terms = []
    for c in cases:
        x = c['input']
        ids, targets = {}, {}
        meeting = x['packRef'] == 'meetings/v1'
        rel, kind = ('meeting_document', 'document') if meeting else ('billing_contact', 'person')
        rows = []
        for f in x['facts']:
            fields = [ids.setdefault(f['id'], len(ids)), targets.setdefault(f['target'], len(targets)),
                      f['certainty'] == 'confirmed', f['subject'] != x['subject'],
                      f['relation'] != rel, f['targetType'] != kind]
            rows.append('⟨' + ','.join(str(a).lower() for a in fields) + '⟩')
        complete = str(x['coverage'] == 'complete').lower()
        terms.append(f"example : classify {complete} [{','.join(rows)}] = .{c['lean']} := by decide")
    def run(extra):
        return subprocess.run(['lean', '-j1', '--stdin'], input=src + '\n' + extra + '\n',
                              capture_output=True, text=True, timeout=70)
    result = run('\n'.join(terms))
    if result.returncode or 'sorry' in result.stdout or 'warning:' in result.stdout:
        raise RuntimeError(result.stdout[:1200] + result.stderr[:500])
    assert len(result.stdout.splitlines()) == src.count('#print axioms') == 7
    mutant = run('example : firstWins clash ≠ .valid := by decide')
    assert mutant.returncode != 0 and 'is false' in mutant.stdout and 'firstWins clash' in mutant.stdout
    return dict(examples=len(terms), axioms=result.stdout.splitlines(), rejected=mutant.stdout.splitlines()[-3:])


def portable(payload, rounds):
    stats = defaultdict(list)
    runs = []
    for r in range(rounds):
        for host in (['bun', 'node'] if r % 2 == 0 else ['node', 'bun']):
            cmd = ['bun', '--no-env-file', '--no-install'] if host == 'bun' else ['node']
            p = subprocess.run([*cmd, HERE / 'portable.mjs'], input=json.dumps(payload | dict(round=r)),
                               text=True, capture_output=True, timeout=50)
            if p.returncode or p.stderr:
                raise RuntimeError(p.stderr[:1500])
            data = json.loads(p.stdout)
            assert data['parsed'] == payload['moon_expected']
            assert data['outputs'] == len(payload['cases']) * (4 if host == 'bun' else 2)
            for k, ms in data['init'].items():
                stats[host + '/' + k].append(ms)
            for row in data['samples']:
                stats['/'.join([row['name'], host, row['key']])].append(row['ms'] * 1000 / row['count'])
            runs.append(dict(host=host, round=r, **data))
    assert all(len(s) == rounds for s in stats.values())
    summary = {k: [round(f(s), 5) for f in (min, statistics.median, max)] for k, s in stats.items()}
    return dict(runs=runs, min_median_max=summary)


def main():
    if not __debug__:
        raise RuntimeError('assertions required')
    work = list(workloads())
    timed_names = {w['name'] for w in work}
    extra = [
        ref.example('two-types', 'wrong_relation', [ref.fact(1, targetType='document'),
                    ref.fact(2, target='new', relation='meeting_document')], coverage='unknown'),
        ref.example('late-conflict', 'conflict', [ref.fact(i, target='b' if i == 127 else 'a')
                    for i in range(128)], coverage='partial'),
        ref.example('last-foreign', 'denied', [ref.fact(0)] * 127 + [ref.fact(1, subject='other')]),
    ]
    cases = json.loads(ref.CASES.read_text()) + list(ref.challenges()) + list(ref.workloads()) + extra + work
    outcomes = ref.check(cases)
    eligible_cases = [dict(name=c['name'], input=c['input'], expected=packed(c),
                           timed=c['name'] in timed_names) for c in cases if eligible(c['input'])]
    assert len({c['name'] for c in cases}) == len(cases)
    assert sum(c['timed'] for c in eligible_cases) == len(work)
    raw = boundary()
    payload = dict(cases=eligible_cases, raw=raw['raw'], moon_expected=raw['moon_expected'])
    smoke = sys.argv[1] == '--check'
    print('native', len(cases), outcomes, 'projected', len(eligible_cases), 'timed', len(work), flush=True)
    result = portable(payload, 1 if smoke else 7)
    # Small witnesses only. The general theorems do not have a length cutoff.
    names = ['denied', 'duplicate', 'relation', 'mismatch', 'conflict', 'incomplete',
             'missing', 'ambiguous', 'unconfirmed', 'valid']
    small = [c | dict(lean=names[c['expected'] % 16 - 1]) for c in eligible_cases if len(c['input']['facts']) <= 3]
    proof = lean_check(small)
    print('Lean', proof['examples'], 'portable', len(result['runs']), 'raw', len(raw['raw']), flush=True)
    if smoke:
        return
    native = ref.measure(work)
    tools = Path(os.environ['T'])
    tool_sources = ['moon/lib/core/json/parse.mbt', 'moon/lib/core/moon.mod',
                    'bend/bend2/main.ts', 'bend/bend2/comp.ts', 'bend/guide/GUIDE.md']
    commands = {'swift': ['swiftc', '--version'], 'rust': [os.environ['RUSTC'], '-Vv'],
                'lean': ['lean', '--version'], 'moon': ['moonc', '-v'],
                'bend': ['bun', '--no-env-file', '--no-install', tools / 'bend/bend2/main.ts', 'version']}
    versions = {k: subprocess.check_output(cmd, text=True, stderr=subprocess.STDOUT).strip()
                for k, cmd in commands.items()}
    files = [ref.CASES, Path('contracts/v1/schema.json'), *Path('Sources/SenseLint').glob('*.swift'),
             *[f for d in [HERE, Path('research/selection')] for f in d.iterdir() if f.is_file()]]
    wasm = Path(os.environ['V']) / 'target/moon/wasm/release/build/probe.wasm'
    report = dict(platform=platform.platform(), python=platform.python_version(), swift_rust=native,
                  versions=versions, tool_sources={f: sha256((tools/f).read_bytes()).hexdigest() for f in tool_sources},
                  portable=result, lean=proof, boundary=raw, wasm_bytes=wasm.stat().st_size,
                  wasm_sha256=sha256(wasm.read_bytes()).hexdigest(), cases=len(cases), outcomes=outcomes,
                  distinct=len({json.dumps(c['input'], sort_keys=True) for c in cases}),
                  projected=len(eligible_cases), projected_reasons=Counter(c['expected'] % 16 for c in eligible_cases),
                  cases_sha256=sha256(json.dumps(cases, sort_keys=True).encode()).hexdigest(),
                  sha256={str(f): sha256(f.read_bytes()).hexdigest() for f in files})
    path = Path(sys.argv[1])
    path.mkdir(parents=True, exist_ok=False)
    with (path / 'proof.json').open('x') as f:
        json.dump(report, f, indent=2)


if __name__ == '__main__':
    main()
