"""Serial comparison on synthetic inputs. Run from the SenseLint root under verify-tmp."""
import hashlib
import itertools
import json
import os
from pathlib import Path
import platform
import random
import statistics
import subprocess
import sys
from collections import Counter

BIN = Path(os.environ['VERIFY_TMP']) / 'target'
CASES = Path('contracts/v1/cases.json')
HEADER = dict(schema='ontology/validate/v1', requestId='r', scopeRef='s', workId='w')
FIELDS = 'id subject relation target targetType certainty evidenceRef'.split()
METHODS = ('swift-ref', 'swift-fuse', 'rust-set', 'rust-fuse', 'rust-sort',
           'swift-decode', 'swift-wire', 'swift-wire-fuse', 'swift-project', 'rust-parse')


def fact(i, meeting=False, **overrides):
    row = dict(id=f'f{i:03}', subject='s', relation='meeting_document' if meeting else 'billing_contact',
               target='t', targetType='document' if meeting else 'person',
               certainty='confirmed', evidenceRef='e')
    return row | overrides


def example(name, reason, facts, meeting=False, **overrides):
    x = dict(packRef='meetings/v1' if meeting else 'contacts/v1',
             coverage='complete', subject='s', facts=facts) | overrides
    if reason in ('limit', 'invalid', 'denied'):
        return dict(name=name, input=x, error=reason)
    status = 'invalid' if reason in ('type_mismatch', 'wrong_relation', 'conflict') else 'unresolved'
    ids = []
    if reason == 'confirmed':
        status = 'valid'
        ids = sorted(f['id'] for f in facts if f['certainty'] == 'confirmed')
    y = dict(status=status, reason=reason, typedFactIds=ids,
             candidates=sorted({f['target'] for f in facts}),
             evidenceRefs=sorted({f['evidenceRef'] for f in facts}))
    return dict(name=name, input=x, output=y)


def challenges():
    for meeting in (False, True):
        a, b, c = (fact(i, meeting) for i in range(3))
        other = b | dict(target='b', evidenceRef='e2')
        inferred = c | dict(target='x', certainty='inferred')
        wrong = c | dict(relation='general')
        mismatch = a | dict(targetType='other')
        foreign = c | dict(subject='outside')
        for coverage in ('complete', 'partial', 'unknown'):
            for i, (rows, label) in enumerate([
                ([], 'missing'), ([a, b], 'confirmed'), ([a, b | dict(certainty='explicit')], 'confirmed'),
                ([inferred], 'unconfirmed'), ([a, inferred], 'ambiguous'),
                ([a | dict(certainty='explicit'), inferred], 'ambiguous'),
                ([a, other, inferred], 'conflict'), ([mismatch, other, c], 'type_mismatch'),
                ([mismatch, other, wrong], 'wrong_relation'), ([a, a, wrong], 'invalid'),
                ([a, a, foreign], 'denied'), ([foreign, b | dict(evidenceRef='')], 'invalid')
            ]):
                if i < 6 and coverage != 'complete':
                    label = 'incomplete'
                for j, order in enumerate(itertools.permutations(rows)):
                    yield example(f'{meeting}-{coverage}-{i}-{j}', label, list(order), meeting, coverage=coverage)
    for i, (key, value) in enumerate([('id', '!'), ('evidenceRef', '~' * 256),
                                      ('target', 'x' * 257), ('relation', 'bad role'),
                                      ('targetType', ''), ('certainty', 'sure'), ('subject', '人')]):
        yield example(f'field-{i}', 'confirmed' if i < 2 else 'invalid', [fact(1, **{key: value})])
    yield example('pack', 'invalid', [], packRef='other')
    yield example('coverage', 'invalid', [], coverage='other')
    yield example('over', 'limit', [fact(i) for i in range(129)])
    yield example('over-before-row', 'limit', [fact(0, id='')] * 129)


def workloads():
    for n in (1, 16, 128):
        keys = list(range(n))
        random.Random(42).shuffle(keys)
        rows = [fact(i, evidenceRef=f'e{i % 4}') for i in keys]
        yield example(f'same{n}', 'confirmed', rows)
    many = [f | dict(target=f't{i:03}', evidenceRef=f'e{i:03}') for i, f in zip(keys, rows)]
    yield example('distinct128', 'conflict', many)
    yield example('ordered128', 'conflict', sorted(many, key=lambda f: f['id']))
    yield example('partial128', 'incomplete', [f | dict(certainty='inferred') for f in many], coverage='partial')
    yield example('wrong128', 'wrong_relation', many[:-1] + [many[-1] | dict(relation='general')], coverage='unknown')
    yield example('long128', 'confirmed', [f | dict(evidenceRef='e' * 253 + f['id'][1:]) for f in rows])


def envelope(x):
    return json.dumps(dict(HEADER, revision='1', input=x), separators=(',', ':'))


def project(x):
    fields = [x['packRef'], x['subject'], x['coverage']]
    fields.extend(f[k] for f in x['facts'] for k in FIELDS)
    if any(set(v) & set(',\r\n\t') for v in fields):
        raise ValueError('outside the private projection')
    return '\t'.join(fields)


def invoke(language, mode, lines):
    proc = subprocess.run(['/usr/bin/time', '-l', BIN / ('probe-' + language), mode], cwd=os.environ['TMPDIR'],
                          input='\n'.join(lines) + '\n', capture_output=True, text=True, timeout=45)
    if proc.returncode:
        raise RuntimeError(proc.stderr)
    rss = next(int(s.split()[0]) for s in proc.stderr.splitlines() if 'maximum resident set size' in s)
    return proc.stdout.splitlines(), rss


def unpack(line):
    if '\t' not in line:
        return line
    status, reason, *vectors = line.split('\t')
    ids, targets, refs = [s.split(',') if s else [] for s in vectors]
    return dict(status=status, reason=reason, typedFactIds=ids, candidates=targets, evidenceRefs=refs)


def check(cases):
    swift, _ = invoke('swift', 'check', [envelope(c['input']) for c in cases])
    rust, _ = invoke('rust', 'check', [project(c['input']) for c in cases])
    if len(swift) != 5 * len(cases) or len(rust) != 3 * len(cases):
        raise ValueError('response count')
    outcomes = Counter()
    for i, c in enumerate(cases):
        y = c.get('output', c.get('error'))
        reply = dict(HEADER, expectedRevision='1')
        if 'error' in c:
            reply['error'] = dict(code=y, reason=y)
            outcomes['error/' + y] += 1
        else:
            reply['output'] = y
            outcomes[y['reason']] += 1
        if swift[5*i+4] != project(c['input']):
            raise ValueError((c['name'], 'projection'))
        values = [json.loads(s) for s in swift[5*i:5*i+4]] + [unpack(s) for s in rust[3*i:3*i+3]]
        if values != [y, y, reply, reply, y, y, y]:
            raise ValueError((c['name'], y, values))
    return outcomes


def raw_checks(x):
    base = envelope(x)
    tag = '"coverage":"complete"'
    bad = [base.replace(tag, v) for v in [tag + ',"coverage":"unknown"', tag + ',"extra":1',
                                        tag + ',"extra":null', '"coverage":null']]
    bad += [base.replace(HEADER['schema'], 'other'), '{}', '{', 'x' * (2**20 + 1)]
    lines, _ = invoke('swift', 'raw', bad)
    expected = [dict(HEADER, expectedRevision='1', error=dict(code=k, reason=k))
                for k in ['invalid'] * 4 + ['unsupported']]
    expected += [dict(transportError=k) for k in ['invalid', 'invalid', 'limit']]
    if list(map(json.loads, lines)) != expected:
        raise ValueError(lines)
    return len(lines)


def measure(work):
    samples, rss, totals = [], [], {}
    for block in range(len(METHODS)):
        for method in METHODS[block:] + METHODS[:block]:
            lang, mode = method.split('-', 1)
            lines = [(envelope if lang == 'swift' else project)(c['input']) for c in work]
            output, peak = invoke(lang, mode, lines)
            rss.append([block, method, peak])
            for c, row in zip(work, output, strict=True):
                count, ns, total = map(int, row.split())
                group = 'wire' if mode.startswith('wire') else mode if mode in ('decode', 'parse', 'project') else 'kernel'
                key = (group, c['name'])
                if mode in ('parse', 'decode') and total != count * len(c['input']['facts']):
                    raise ValueError(key)
                if mode == 'project' and total != count * len(project(c['input']).encode()):
                    raise ValueError(key)
                if ns <= 0 or totals.setdefault(key, (count, total)) != (count, total):
                    raise ValueError((method, row))
                samples.append([block, method, c['name'], count, ns, total])
    summary = {}
    for c in work:
        name = c['name']
        summary[name] = {}
        for method in METHODS:
            times = [ns/n/1000 for _, m, w, n, ns, _ in samples if w == name and m == method]
            summary[name][method] = [round(v, 4) for v in (min(times), statistics.median(times), max(times))]
    return dict(samples=samples, process_rss_bytes=rss, min_median_max_us=summary)


def main():
    golden = json.loads(CASES.read_text())
    extra, work = list(challenges()), list(workloads())
    cases = golden + extra + work
    result = dict(golden=len(golden), challenges=len(extra), workloads=len(work),
                  distinct_inputs=len({json.dumps(c['input'], sort_keys=True) for c in cases}),
                  outcomes=check(cases), raw_swift=raw_checks(work[0]['input']))
    print(result, flush=True)
    if sys.argv[1] == '--check':
        return
    path = Path(sys.argv[1])
    path.mkdir(parents=True, exist_ok=False)
    files = [CASES, Path('contracts/v1/schema.json'), *Path('Sources/SenseLint').glob('*.swift'),
             *[Path('research/selection') / f for f in ('run.py', 'Probe.swift', 'probe.rs')]]
    result.update(platform=platform.platform(), python=platform.python_version(),
                  swift=subprocess.check_output(['swiftc', '--version'], text=True),
                  rust=subprocess.check_output(['rustc', '-Vv'], text=True),
                  sha256={str(f): hashlib.sha256(f.read_bytes()).hexdigest() for f in files},
                  binary_bytes={p.name: p.stat().st_size for p in BIN.glob('probe-*')},
                  cases_sha256=hashlib.sha256(json.dumps(cases, sort_keys=True).encode()).hexdigest(),
                  **measure(work))
    with (path / 'comparison.json').open('x') as out:
        json.dump(result, out, indent=2)
    for name, data in result['min_median_max_us'].items():
        print(name, *(data[k][1] for k in METHODS))


if __name__ == '__main__':
    main()
