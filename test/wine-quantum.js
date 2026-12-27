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

const mine = new vm.Script(fs.readFileSync(require.resolve('../tools/wasm-bench/mine-quantum.js'), 'utf8'));
const key = '_cooperativeQuantumBlocks';
for (const enumerable of [true, false]) {
  const wine = {};
  const descriptor = {value: 17, writable: true, configurable: true, enumerable};
  Object.defineProperty(wine, key, descriptor);
  const window = {}, ctx = vm.createContext({window, wineShell: {currentWine: wine}});
  assert.equal(mine.runInContext(ctx), 'installed');
  assert.throws(() => mine.runInContext(ctx), /another probe/);
  assert.equal(window.mineQuantum(512), 'minimum 512');
  assert.equal(wine[key], 512);
  wine[key] = 717;
  assert.equal(wine[key], 717);
  wine[key] = 2;
  assert.equal(wine[key], 512);
  for (const n of [-2, 0.6, NaN, 65537]) assert.throws(() => window.mineQuantum(n), /Bad quantum/);
  window.mineQuantum(0);
  assert.equal(wine[key], 2);
  window.mineQuantum(512);
  assert.equal(window.mineQuantum(-1), 'restored');
  assert.deepEqual(Object.getOwnPropertyDescriptor(wine, key), {...descriptor, value: 2});
  assert.equal(window.mineQuantum, undefined);
}
const button = new vm.Script(fs.readFileSync(require.resolve('../tools/wasm-bench/mine-button.js'), 'utf8'));
{
  const window = {}, renderer = {inputHoldDeadlineMs() {}};
  const ctx = vm.createContext({window, wineShell: {renderer}});
  const key = '__waMinButtonHoldMs';
  renderer._buttonHoldFloorMs = 0;
  assert.throws(() => button.runInContext(ctx), /override/);
  delete renderer._buttonHoldFloorMs;
  window[key] = 5;
  assert.throws(() => button.runInContext(ctx), /override/);
  assert.equal(window[key], 5);
  delete window[key];
  assert.equal(button.runInContext(ctx), 'installed');
  assert.throws(() => button.runInContext(ctx), /override/);
  for (const n of [-2, 0.6, NaN, 501]) assert.throws(() => window.mineButton(n), /Bad button hold/);
  assert.equal(window.mineButton(0), 'minimum 0');
  assert.equal(window[key], 0);
  assert.equal(window.mineButton(30), 'minimum 30');
  assert.equal(window[key], 30);
  assert.equal(window.mineButton(-1), 'restored');
  assert.deepEqual(Object.keys(window), []);
  assert.equal(button.runInContext(ctx), 'installed');
  window.mineButton(0);
  window[key] = 50;
  assert.throws(() => window.mineButton(-1), /changed during/);
  assert.equal(window[key], 50);
  assert.equal('mineButton' in window, false);
}
console.log('Wine scheduling probes passed');
