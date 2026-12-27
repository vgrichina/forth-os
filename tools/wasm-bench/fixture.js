// Mirror bench.fth. Use arithmetic and the record specification as the
// oracle, independent of every Wasm engine under comparison.
'use strict';
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

const seed = 0x12345678, step = 17, mask = 0x87654321, rounds = 65536;
const memory = Buffer.alloc(65536);
function words(p, values) {
  values.forEach((value, i) => memory.writeUInt32LE(value >>> 0, p + 4 * i));
}
words(512, [seed, step, mask]);
words(0x400, [0, 512, 512, 516, 1, 512, 512, 520, 2, 0x400]);
words(0x480, [0, 0x100, 1, 0x200, 2, 0, 0x480]);
let sum = 0, dot = 0, address = 0, x = seed;
for (let i = 0; i < 8192; i++) {
  const value = (i * 17 + 4) & 65535;
  memory.writeUInt16LE(value, 0x800 + 2 * i);
  sum += value;
}
for (let i = 0; i < 4096; i++) {
  const a = 1 + (i & 63) / 64;
  memory.writeFloatLE(a, 0x5000 + i * 8);
  memory.writeFloatLE(1.25, 0x5004 + i * 8);
  dot += a * 1.25;
}
const bits = Buffer.alloc(4);
bits.writeFloatLE(dot);
for (let i = 0; i < 16; i++)
  words(0xd000 + i * 32, [0xd000 + ((i + 1) & 15) * 32, 0, 516, 520, i & 7, i * 3]);
for (let i = 0; i < rounds; i++) {
  address = (address + step + (mask << (i & 7)) + (i & 15) * 3) >>> 0;
  x = ((x + step) ^ mask) >>> 0;
}

const cases = [
  ['word_dispatch', [0x400, rounds], x, x],
  ['packed_dispatch', [0x480, rounds], x, x],
  ['promoted_dispatch', [0x480, rounds], x, x],
  ['guarded_scan', [0, 0x800, 0, 8192], sum],
  ['arithmetic', [seed, rounds, step, mask], x],
  ['call_step', [seed, rounds, step, mask], x],
  ['dot', [0x5000, 4096], bits.readUInt32LE()],
  ['address', [0xd000, rounds], address],
].map(([name, args, result, r0 = seed]) => ({ name, args, result, r0 }));

function validate(bytes) {
  const api = new WebAssembly.Instance(new WebAssembly.Module(bytes)).exports;
  assert.deepEqual(Object.keys(api), ['memory', ...cases.map(c => c.name)]);
  const data = Buffer.from(api.memory.buffer);
  for (const { name, args, result, r0 } of cases) {
    memory.copy(data);
    assert.equal(api[name](...args) >>> 0, result, name);
    const expected = Buffer.from(memory);
    expected.writeUInt32LE(r0, 512);
    assert.ok(data.equals(expected), name + ' memory');
  }
  return api;
}
function assemble(dir = 'build/wasm-bench') {
  fs.mkdirSync(dir, { recursive: true });
  const file = path.resolve(dir, 'kernels.wasm');
  execFileSync('wat2wasm', [path.join(__dirname, 'kernels.wat'), '-o', file]);
  const bytes = fs.readFileSync(file);
  validate(bytes);
  return { file, bytes };
}
module.exports = { memory, cases, assemble, validate };
if (require.main === module) {
  const { file, bytes } = assemble();
  console.log(file, bytes.length, 'bytes');
  for (const c of cases) console.log(c.name, c.result.toString(16));
}
