// Runs the same Wasm on two hosts. Only Bun loads the Bend 2 compiler.
import { readFileSync } from "node:fs";
import { performance } from "node:perf_hooks";
import assert from "node:assert/strict";

const { cases, raw, round } = JSON.parse(readFileSync(0, "utf8"));
const init = {};
let wasm, bend;
function loadWasm() {
  const bytes = readFileSync(process.env.V + "/target/moon/wasm/release/build/probe.wasm");
  const start = performance.now();
  const module = new WebAssembly.Module(bytes);
  assert.deepEqual(WebAssembly.Module.imports(module), []);
  wasm = new WebAssembly.Instance(module).exports;
  init.wasmMs = performance.now() - start;
}
async function loadBend() {
  if (!process.versions.bun) return;
  const start = performance.now();
  await import(process.env.T + "/bend/bend2/main.ts");
  bend = (await import("./decision.bend")).default;
  init.bendMs = performance.now() - start;
}
if (round % 2) await loadBend();
loadWasm();
if (!(round % 2)) await loadBend();

// Only records that passed field and length validation enter these kernels.
function project(x) {
  const ids = new Map(), targets = new Map(), refs = new Map();
  const intern = (map, key) => {
    if (!map.has(key)) map.set(key, map.size);
    return map.get(key);
  };
  const slots = new Int32Array(x.facts.length * 8);
  let j = 0;
  for (const f of x.facts) {
    slots[j++] = intern(ids, f.id);
    slots[j++] = Number(f.subject !== x.subject);
    slots[j++] = f.relation === "meeting_document" ? 1 : f.relation === "billing_contact" ? 2 : 3;
    slots[j++] = intern(targets, f.target);
    slots[j++] = f.targetType === "document" ? 1 : f.targetType === "person" ? 2 : 3;
    slots[j++] = Number(f.certainty === "confirmed");
    slots[j++] = intern(refs, f.evidenceRef);
    j++;
  }
  return slots;
}
function transfer(slots) {
  for (let i = 0; i < slots.length; i++) wasm.put(i, slots[i]);
  return slots.length;
}
function list(a) {
  let tail = { $: "Nil" };
  for (let j = a.length - 8; j >= 0; j -= 8) {
    const head = { $: "Row", id: a[j], subject: a[j+1], relation: a[j+2], target: a[j+3],
                   kind: a[j+4], certainty: a[j+5], source: a[j+6] };
    tail = { $: "Con", head, tail };
  }
  return tail;
}

const parsed = raw.map(line => {
  assert(line.length <= 1024 && /^[\x00-\x7f]*$/.test(line));
  for (let i = 0; i < line.length; i++) wasm.put(i, line.charCodeAt(i));
  return [wasm.parses(line.length, 0), wasm.parses(line.length, 1)];
});
const results = [], samples = [];
for (const { name, input: x, expected, timed } of cases) {
  const n = x.facts.length, pack = x.packRef === "meetings/v1" ? 1 : 2;
  const complete = Number(x.coverage === "complete");
  const slots = project(x);
  const count = 32768 / Math.max(8, n);
  transfer(slots);
  const calc = () => wasm.classify(n, pack, complete);
  const jobs = {
    wasm: calc,
    wasmWithInput: () => { transfer(project(x)); return calc(); },
  };
  if (bend) {
    const rows = list(slots);
    jobs.bend = () => bend.classify(rows, pack, complete);
    jobs.bendWithInput = () => bend.classify(list(project(x)), pack, complete);
  }
  const names = Object.keys(jobs);
  for (let i = 0; i < names.length; i++) {
    const key = names[(i + round) % names.length], fn = jobs[key];
    const answer = fn();
    assert.equal(answer, expected, name + "/" + key);
    results.push(answer);
    if (!timed) continue;
    for (let k = 0; k < 32; k++) assert.equal(fn(), expected);
    const readback = new Int32Array(count);
    const start = performance.now();
    for (let k = 0; k < count; k++) readback[k] = fn();
    const ms = performance.now() - start;
    assert(ms > 0 && readback.every(value => value === expected));
    samples.push({ name, key, count, ms, answer });
  }
}
console.log(JSON.stringify({ init, parsed, samples, outputs: results.length, versions: process.versions }));
