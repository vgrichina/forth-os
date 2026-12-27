#!/usr/bin/env node
// Run after node tools/wasm-bench/profile.js --sample. No USB connection needed.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { cases, validate } = require('../tools/wasm-bench/fixture');
const { sha256 } = require('../tools/wasm-bench/capture');
const { loadPair, timing } = require('../tools/wasm-bench/profile');
const { render } = require('../tools/wasm-bench/render');
const root = path.resolve(__dirname, '../build/wasm-bench');
const read = name => fs.readFileSync(path.join(root, name));
const p = JSON.parse(read('profile.json'));
const wasm = read('kernels.wasm');
assert.equal(sha256(wasm), p.wasmSha256);
validate(wasm);
const [before, after] = loadPair('--sample', p.wasmSha256);
assert.equal(after.controlOffsets[0], 0);
assert.equal(after.samples[0].length, 32);
const browser = {
  chainbase: require('../tools/wasm-bench/sample/chain-before.json'),
  chain: require('../tools/wasm-bench/sample/chain.json'),
};
const { rounds, trials } = require('../tools/wasm-bench/chain');
require('node:child_process').execFileSync(process.execPath, [path.join(__dirname, 'wasm-kernels-browser.js'), '--prepare']);
for (const record of Object.values(browser)) {
  assert.equal(record.moduleSha256, sha256(read('chain.wasm')));
  assert.deepEqual(record.rounds, rounds);
  assert.ok(record.samples.every(row => row.length === trials));
}
const engines = ['before', 'forth', 'chainbase', 'chain', 'wasm2c', 'checked', 'ion', 'baseline', 'v8'];
assert.deepEqual(p.engines.map(e => e.id), [...engines, 'arm', 'colon']);
assert.deepEqual(p.kernels.map(k => k.id).sort(), cases.map(c => c.name).sort());

let wordBytes = 0;
for (const k of p.kernels) {
  const index = cases.findIndex(c => c.name === k.id);
  const math = index === 4 || index === 5;
  const { args, result } = cases[index];
  assert.equal(k.n, args[index === 3 ? 3 : 1]);
  assert.equal(k.result, '0x' + result.toString(16).padStart(8, '0'));
  assert.ok(k.wat.includes('(func $' + k.id));
  assert.ok(k.wasm.includes('func[' + index + ']'));
  assert.ok(k.c.includes('w2c_bench_' + k.id));
  assert.match(k.forth, /: WF-/);
  assert.match(k.browser, /: WF-CHECK-INDEX/);
  assert.match(k.browser, /Lcheckpoint:[\s\S]*cntvct_el0/);
  assert.deepEqual(Object.keys(k.variants), math ? [...engines, 'arm', 'colon'] : engines);
  wordBytes += k.variants.forth.bytes;
  for (const [id, v] of Object.entries(k.variants)) {
    const label = k.id + '/' + id;
    assert.equal(v.bytes, v.code.length * 4, label);
    assert.ok(v.code.some(r => r.hot), label);
    const word = Buffer.alloc(v.bytes);
    for (const [j, row] of v.code.entries()) {
      assert.equal(row.offset, j * 4, label);
      assert.match(row.hex, /^[0-9a-f]{8}$/, label);
      word.writeUInt32LE(parseInt(row.hex, 16), row.offset);
    }
    if (!['before', 'forth', 'arm', 'colon'].includes(id) && !browser[id]) {
      assert.equal(v.timing, undefined, label);
      continue;
    }
    const record = browser[id] || (id === 'before' ? before : after);
    const i = id === 'arm' ? 8 : id === 'colon' ? 9 : index;
    assert.equal(v.code[0].text, 'NATIVE', label);
    assert.equal(word.toString('base64'), i < 8 ? record.functions[i].code : record.controls[i - 8], label);
    assert.deepEqual(v.timing, timing(record, i), label);
  }
  if (math) {
    for (const id of ['forth', 'chainbase', 'chain']) {
      const ops = k.variants[id].code.filter(r => r.hot).map(r => r.text.split(/\s+/)[0]);
      assert.deepEqual(ops, ['add', 'eor', 'subs', 'b.ne']);
    }
    assert.deepEqual(k.calls.map(c => c.size), [9, 257]);
    for (const row of k.calls) {
      assert.ok(after.revision.startsWith(row.optimized));
      for (const samples of [row.before, row.after]) {
        assert.equal(samples.length, 5);
        assert.ok(samples.every(n => Number.isFinite(n) && n > 0));
      }
    }
  } else assert.equal(k.calls, undefined);
}
assert.equal(wordBytes, 2564);
assert.equal(after.functions[4].code, after.functions[5].code);
assert.match(p.kernels.find(k => k.id === 'call_step').c, /w2c_bench_f8/);
const page = read('index.html').toString();
assert.ok(page === render(p), 'Stale generated HTML');
assert.doesNotMatch(page, /<script\b[^>]*\bsrc=|<link\b[^>]*\bhref=/i);
const tricky = '</script><span>example</span>';
assert.ok(!render({ ...p, title: tricky }).includes(tricky));
assert.throws(() => render({ ...p, kernels: [...p.kernels, p.kernels[0]] }), /Duplicate/);
console.log('Wasm report OK. 8 kernels, 40 reference listings, ' + wordBytes + ' optimized bytes, 32 paired trials and 16 samples per browser build.');
