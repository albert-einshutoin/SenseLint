"""Check the release CLI and the Lean model against shared witnesses, independently of Wasm/Bend."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

from research.proof import compare
from research.selection import run as ref
from script.stream import decode_reply


def cases():
    yield from json.loads(ref.CASES.read_text())
    yield from ref.challenges()
    yield from ref.workloads()
    yield from compare.workloads()
    for n in (2, 128):
        rows = [ref.fact(i, target='a', evidenceRef='e' + str(i % 11)) for i in range(n)]
        rows[-1]['target'] = 'b'
        for coverage in ('unknown', 'complete'):
            yield ref.example(f'late-{n}-{coverage}', 'conflict', rows, coverage=coverage)
        yield ref.example(f'foreign-{n}', 'denied', [rows[0]] * (n-1) + [rows[-1] | dict(subject='other')])
    for i, keys in enumerate([['a', '!', 'A', '~', 'A0', 'a1'], ['"', ',', '\\', '/', '0', '1']]):
        for k in range(2):
            facts = [ref.fact(j, id=value, evidenceRef=keys[-1-j],
                              target=value if k else 'a', certainty='confirmed' if j % 2 else 'explicit')
                     for j, value in enumerate(keys)]
            yield ref.example(f'ascii-{i}-{k}', 'conflict' if k else 'confirmed', facts)
    yield ref.example('all-ids', 'confirmed', [ref.fact(i, id=str(i), evidenceRef='z' + str(i))
                                               for i in reversed(range(128))])


def expected(case):
    reply = dict(ref.HEADER, expectedRevision='1')
    if 'error' in case:
        return reply | dict(error=dict(code=case['error'], reason=case['error']))
    return reply | dict(output=case['output'])


def cli(binary, lines):
    result = subprocess.run([binary], input='\n'.join(lines) + '\n', text=True, capture_output=True,
                            timeout=30, check=True)
    replies = [decode_reply(s) for s in result.stdout.splitlines()]
    if len(replies) != len(lines) or result.stderr:
        raise ValueError('unexpected CLI output')
    return replies


def check_axioms(lines):
    names = ['multiple_perm', 'order_independent', 'valid_requires', 'conflict_rejects',
             'incomplete_rejects', 'conflict_precedes_coverage', 'mutant_exposed',
             'pivot_eq', 'valid_exact', 'granted_iff', 'granted_perm']
    for name, line in zip(names, lines, strict=True):
        if line == f"'{name}' does not depend on any axioms":
            continue
        match = re.fullmatch(rf"'{name}' depends on axioms: \[(.+)\]", line)
        if not match or set(match[1].split(', ')) - {'propext', 'Classical.choice', 'Quot.sound'}:
            raise ValueError(line)


def check(binary):
    samples = list(cases())
    replies = cli(binary, [ref.envelope(c['input']) for c in samples])
    names = ['denied', 'duplicate', 'relation', 'mismatch', 'conflict', 'incomplete',
             'missing', 'ambiguous', 'unconfirmed', 'valid']
    small = []
    for c, reply in zip(samples, replies, strict=True):
        if reply != expected(c):
            raise ValueError((c['name'], reply))
        if compare.eligible(c['input']) and len(c['input']['facts']) <= 3:
            reason = reply['error']['code'] if 'error' in reply else reply['output']['reason']
            small.append(c | dict(lean=names[compare.REASONS.index(reason)]))
    if {c['lean'] for c in small} != set(names):
        raise ValueError('missing decision branch')
    # Rebuild the imported module so a stale proof cannot mask a changed definition.
    out = Path(os.environ['VERIFY_TMP']) / 'target'
    base = Path('research/proof/Decision.lean')
    extra = Path('research/apply/Rules.lean')
    for src in (base, extra):
        if re.search(r'\b(sorry|admit|axiom|unsafe|partial)\b', src.read_text()):
            raise ValueError(f'unchecked declaration in {src}')
    proof = compare.lean_check(small)
    env = os.environ | dict(LEAN_PATH=str(out))
    subprocess.run(['lean', '-j1', '-R', base.parent, '-o', out / 'Decision.olean', base],
                   env=env, check=True, timeout=45, stdout=subprocess.DEVNULL)
    checked = subprocess.check_output(['lean', '-j1', extra], env=env, text=True, timeout=45)
    proof['axioms'] += checked.splitlines()
    check_axioms(proof['axioms'])
    proof['cli'] = len(samples)
    proof['reasons'] = sorted({c['lean'] for c in small})
    return proof


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('assertions required')
    print(json.dumps(check(sys.argv[1]), indent=2))
