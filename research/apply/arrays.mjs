import { readFileSync } from 'node:fs';
import { performance } from 'node:perf_hooks';
import assert from 'node:assert/strict';

const { fixtures, target } = JSON.parse(readFileSync(0, 'utf8'));
const bytes = readFileSync(process.env.V + '/target/moon/' + target + '/release/build/arrays.wasm');
const init = performance.now();
const module = new WebAssembly.Module(bytes);
assert.deepEqual(WebAssembly.Module.imports(module), []);
const instance = () => new WebAssembly.Instance(module).exports;
const a = instance();
const initMs = performance.now() - init;
const encoder = new TextEncoder();

function transfer(w, raw) {
  const data = encoder.encode(raw);
  assert.equal(w.begin(data.length), 1);
  for (let i = 0; i < data.length; i += 4) {
    w.push(data[i] | data[i+1] << 8 | data[i+2] << 16 | data[i+3] << 24);
  }
}

function collect(w, length) {
  if (length < 1 || length > 1048576) throw Error('unavailable response');
  let text = '';
  for (let j = 0; j < length; j++) text += String.fromCharCode(w.read(j));
  return JSON.parse(text);
}

function call(w, fixture) {
  transfer(w, fixture.raw);
  const length = w.finish();
  const got = collect(w, length);
  assert.equal(w.read(length), -1);
  assert.deepEqual(got, fixture.expected, fixture.name + ': ' + JSON.stringify(got).slice(0, 200));
}

for (const f of fixtures) call(a, f);
// Interleave two instances with different pending input. Neither may see the other's result.
const b = instance(), first = fixtures[0], second = fixtures.find(f => f.name === 'all-ids');
transfer(a, second.raw);
transfer(b, first.raw);
assert.equal(a.read(0), -1);
assert.deepEqual(collect(b, b.finish()), first.expected);
assert.deepEqual(collect(a, a.finish()), second.expected);
assert.equal(a.finish(), -1);
assert.equal(a.read(0), -1);
assert.equal(a.begin(1048577), 0);
assert.equal(a.begin(-1), 0);
assert.equal(a.begin(8), 1);
a.push(0);
assert.equal(a.finish(), -1);
assert.equal(a.begin(4), 1);
assert.equal(a.begin(4), 0);
assert.equal(a.finish(), -1);
assert.equal(a.begin(1), 1);
a.push(255);
assert.equal(collect(a, a.finish()), 'invalid');
assert.equal(a.begin(0), 1);
a.push(0);
assert.equal(a.finish(), -1);
assert.equal(a.read(0), -1);
call(a, first);

const times = [];
for (const f of fixtures.filter(x => x.timed)) {
  const n = f.timed === 1 ? 128 : 16;
  for (let i = 0; i < 4; i++) call(a, f);
  for (let round = 0; round < 7; round++) {
    let send = 0, check = 0, read = 0;
    const receipts = [];
    for (let i = 0; i < n; i++) {
      const start = performance.now();
      transfer(a, f.raw);
      const sent = performance.now();
      const length = a.finish();
      const done = performance.now();
      receipts.push(collect(a, length));
      const end = performance.now();
      send += sent - start;
      check += done - sent;
      read += end - done;
    }
    for (const actual of receipts) assert.deepEqual(actual, f.expected);
    times.push({ name: f.name, n, round, send, check, read });
  }
}
console.log(JSON.stringify({ target, bytes: bytes.length, initMs, checked: fixtures.length, times,
  host: process.versions.bun ? 'bun-' + process.versions.bun : 'node-' + process.versions.node }));
