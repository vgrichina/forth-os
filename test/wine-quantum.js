#!/usr/bin/env node
'use strict';
// Exercise the same diagnostic as the live page against a small mock host.
const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const probe = new vm.Script(fs.readFileSync(require.resolve('../tools/wasm-bench/wine-quantum.js'), 'utf8'));
function setup(own) {
  let now = 0;
  const original = function (budget) {
    if (budget < 0) throw Error('run stopped');
    const blocks = Math.min(budget, this._cooperativeQuantumBlocks);
    this._cooperativeQuantumBlocks = 30;
    now += 11000;
    return {blocks, elapsedMs: blocks / 30};
  };
  const base = {_runCooperativeSlice: original};
  const wine = Object.assign(own ? base : Object.create(base), {_cooperativeQuantumBlocks: 30});
  const ctx = vm.createContext({window: {}, wineShell: {currentWine: wine}, performance: {now: () => now}});
  assert.equal(probe.runInContext(ctx), 'measuring');
  assert.throws(() => probe.runInContext(ctx), /idle probe/);
  const restored = () => {
    assert.equal(wine._runCooperativeSlice, original);
    assert.equal(Object.hasOwn(wine, '_runCooperativeSlice'), own);
    assert.equal(Object.getOwnPropertyDescriptor(wine, '_cooperativeQuantumBlocks').value, 30);
  };
  return {wine, page: ctx.window, restored};
}
for (const own of [true, false]) {
  const {wine, page, restored} = setup(own);
  const floors = [0, 1024, 512, 2048, 2048, 512, 1024, 0];
  for (const floor of floors) {
    for (let i = 0; i < 2; i++) assert.equal(wine._runCooperativeSlice(10000).blocks, floor || 30);
  }
  restored();
  const rows = page.wineQuantumResults();
  assert.deepEqual(Array.from(rows, r => r.floor), floors);
  assert.equal(rows[0].start, 0);
  assert.equal(rows[7].end, 176000);
  assert.equal(rows[3].over50, 2);
  assert.equal(rows[3].p95, 69);
  assert.equal(rows[0].calls, 2);
  assert.equal(page.wineQuantumResults, undefined);
}
const early = setup(false);
early.wine._runCooperativeSlice(100);
assert.equal(early.page.wineQuantumResults().length, 1);
early.restored();
const broken = setup(true);
assert.throws(() => broken.wine._runCooperativeSlice(-1), /run stopped/);
broken.restored();
console.log('Wine scheduling probe passed');
