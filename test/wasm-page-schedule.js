#!/usr/bin/env node
'use strict';
const {analyze} = require('../tools/wasm-bench/page-schedule.js');
const assert = require('node:assert/strict');

// Counter wraps across the first timer exit. A voluntary exit resets
// I-LEFT, but only 200 us have accrued. HEAR zeroes I-BUSY and I-WORK.
const log = [
  'CLOCK64 1000000 5',
  'T64 -3000 -3001 0 0 3500 2 -1 0',
  'T64 2000 1999 4000 30 0 1 0 1',
  'T64 2400 2399 4200 31 -10 3 -1 2',
  'T64 3000 2998 0 0 3600 2 -1 3',
  'T64 7200 7199 4000 45 0 1 -1 4',
  ''
].join('\r\n');
const a = analyze(log);
assert.equal(a.samples, 5);
assert.equal(a.wallMs, 10.2);
assert.equal(a.pageMs, 8.6);
assert.equal(a.gapMs, 1.6);
assert.equal(a.competing, 1);
assert.equal(a.inconsistent, 0);
assert.deepEqual(a.after.map(row => row.count), [1, 2, 1, 0]);
assert.deepEqual(a.after.map(row => row.gapMs), [0.2, 1.2, 0.2, 0]);
assert.equal(a.after[1].over1ms, 1);
assert.throws(() => analyze(log.replace('1000000 5', '1000000 6')), /Truncated/);
assert.throws(() => analyze(log.replace(' -1 2', ' -1 1')), /Bad page schedule row/);
assert.throws(() => analyze(log.replace('CLOCK64', 'X')), /Missing/);
assert.equal(analyze(log.replace('4200 31', '5100 31')).inconsistent, 1);
console.log('Page schedule accounting passed');
