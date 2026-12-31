"""Black-box conformance test. Requires Python and jsonschema 4 with draft 2020-12."""
import json
from pathlib import Path
import sys
import time

from jsonschema import Draft202012Validator
from script.stream import decode_reply, exchange, session

base = Path(__file__).resolve().parent / 'contracts/v1'


def encode(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':')).encode()


def verify(executable):
    schema = json.loads((base / 'schema.json').read_text())
    Draft202012Validator.check_schema(schema)
    validator = Draft202012Validator(schema, format_checker=Draft202012Validator.FORMAT_CHECKER)
    tag = schema['$defs']['Request']['properties']['schema']['const']
    cases = json.loads((base / 'cases.json').read_text())
    probes = []
    if not cases or len({c['name'] for c in cases}) != len(cases):
        raise ValueError('missing or duplicate cases')
    for case in cases:
        ids = dict(schema=tag, requestId=case['name'], scopeRef='scope', workId='work')
        request = dict(ids, revision='v1', input=case['input'])
        response = dict(ids, expectedRevision='v1')
        if 'error' in case:
            response['error'] = dict(code=case['error'], reason=case['error'])
        else:
            response['output'] = case['output']
        validator.validate(request)
        validator.validate(response)
        probes.append((case['name'], encode(request), response))

    valid = probes[0][1]
    first = json.loads(valid)

    def failure(code):
        return dict(schema=tag, requestId=first['requestId'], scopeRef='scope', workId='work',
                    expectedRevision='v1', error=dict(code=code, reason=code))

    invalid, limit = {'transportError': 'invalid'}, {'transportError': 'limit'}
    fact = first['input']['facts'][0]

    def with_facts(facts):
        return encode(dict(first, input=dict(first['input'], facts=facts)))

    rows = [dict(fact, id=f'f{i:03}') for i in range(128)]
    at_limit = dict(probes[0][2], output=dict(probes[0][2]['output'], typedFactIds=[f['id'] for f in rows]))
    probes.extend([
        ('empty evidence', with_facts([dict(fact, evidenceRef='')]), failure('invalid')),
        ('unknown certainty', with_facts([fact, dict(fact, id='f2', certainty='likely')]), failure('invalid')),
        ('128 facts', with_facts(rows), at_limit),
        ('129 facts', with_facts(rows + [fact]), failure('limit')),
        ('unknown', encode(dict(first, extra=True)), failure('invalid')),
        ('nested null', encode(dict(first, input=dict(first['input'], extra=None))), failure('invalid')),
        ('duplicate', b'{"revision":"v1",' + valid[1:], failure('invalid')),
        ('schema', encode(dict(first, schema='other/v2')), failure('unsupported')),
        ('invalid scope', encode(dict(first, scopeRef=' ')), invalid),
        ('comma', valid[:-1] + b',}', invalid),
        ('utf8', b'\xff', invalid),
        ('depth', b'[' * 17 + b']' * 17, limit),
        ('bytes', b'a' * 1048577, limit),
        ('recovery', valid, probes[0][2]),
    ])
    # A live caller cannot close stdin to flush a response after every request.
    with session(executable) as child:
        if decode_reply(exchange(child, valid + b'\n')) != probes[0][2]:
            raise ValueError(f'{tag}: incorrect response while stdin is open')
    with session(executable) as child:
        deadline = time.monotonic() + 30
        for i, (name, raw, expected) in enumerate(probes):
            # The final input deliberately ends at EOF, without a line feed.
            final = i == len(probes) - 1
            line = exchange(child, raw if final else raw + b'\n', final=final, deadline=deadline)
            reply = decode_reply(line)
            validator.validate(reply)
            if reply != expected:
                raise ValueError(f'{tag} {name}: expected {expected}, got {reply}')
    print(f'{tag} passed {len(cases)} cases + {len(probes)-len(cases)+1} boundary checks')


if __name__ == '__main__':
    verify(sys.argv[1])
