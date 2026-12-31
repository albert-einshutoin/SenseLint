"""Compare all output arrays, error codes, transfer and isolation on two Wasm hosts."""
import json
import os
from pathlib import Path
import subprocess
import sys

from . import rules
from research.selection import run as ref


def invalid():
    base = ref.envelope(ref.example('raw', 'confirmed', [ref.fact(0)])['input'])
    for name, token, hidden in [
        ('schema', '"schema"', '"schema":"bad"'),
        ('pack', '"packRef"', '"packRef":"meetings/v1"'),
        ('coverage', '"coverage"', '"coverage":"unknown"'),
        ('subject', '"subject"', '"subject":"outside"'),
        ('fact-subject', '"id"', '"subject":"outside"'),
        ('certainty', '"certainty"', '"certainty":"inferred"'),
        ('escaped', '"certainty"', r'"\u0063ertainty":"explicit"'),
        ('target', '"target"', '"target":"other"'),
        ('type', '"targetType"', '"targetType":"document"'),
        ('role', '"relation"', '"relation":"other"'),
        ('source', '"evidenceRef"', '"evidenceRef":""'),
        ('id', '"id"', '"id":"other"'),
        ('extra-envelope', '"schema"', '"extra":null'),
        ('extra-input', '"packRef"', '"extra":{}'),
        ('extra-fact', '"target"', '"extra":false'),
    ]:
        assert base.count(token) >= 1
        yield name, base.replace(token, hidden + ',' + token, 1), 'invalid'
    yield 'missing', base.replace('"id":"f000",', ''), 'invalid'
    yield 'wrong-shape', base.replace('"id":"f000"', '"id":7'), 'invalid'
    yield 'braces', '{', 'invalid'
    yield 'at-depth', '[' * 16 + '0' + ']' * 16, 'invalid'
    yield 'deep', '[' * 17 + '0' + ']' * 17, 'limit'
    yield 'empty-deep', '[' * 17 + ']' * 17, 'limit'
    yield 'unsupported', base.replace('ontology/validate/v1', 'other/v1'), 'unsupported'


def fixtures(cli):
    cases = list(rules.cases())
    cases.append(ref.example('quoted-depth', 'confirmed',
                             [ref.fact(0, evidenceRef='\\"' + '[{' * 17)]))
    lines = [ref.envelope(c['input']) for c in cases]
    malformed = list(invalid())
    replies = rules.cli(cli, lines + [raw for _, raw, _ in malformed])
    timed = {'n1t1e1', 'n16t16e16', 'n128t128e128', 'all-ids'}
    for c, line, reply in zip(cases, lines, replies[:len(cases)], strict=True):
        assert reply == rules.expected(c)
        n = len(c['input']['facts']) if c['name'] in timed else 0
        yield dict(name=c['name'], raw=line, expected=c.get('error', c.get('output')), timed=n)
    for (name, raw, code), reply in zip(malformed, replies[len(cases):], strict=True):
        assert reply.get('transportError', reply.get('error', {}).get('code')) == code, (name, reply)
        yield dict(name=name, raw=raw, expected=code, timed=0)


def main(cli):
    if not __debug__:
        raise RuntimeError('assertions required')
    inputs = list(fixtures(cli))
    rows = []
    for host in (['node'], ['bun', '--no-env-file', '--no-install']):
        for target in ('wasm', 'wasm-gc'):
            proc = subprocess.run([*host, 'research/apply/arrays.mjs'], text=True, capture_output=True,
                                  input=json.dumps(dict(fixtures=inputs, target=target)), timeout=60)
            if proc.returncode or proc.stderr:
                raise RuntimeError((host, target, proc.stderr[:1200]))
            row = json.loads(proc.stdout)
            assert row['checked'] == len(inputs) and len(row['times']) == 28
            print(row['host'], target, row['checked'], 'full decisions + isolation checks passed')
            rows.append(row)
    with (Path(os.environ['R']) / 'arrays.json').open('x') as out:
        json.dump(rows, out, indent=2)


if __name__ == '__main__':
    main(sys.argv[1])
