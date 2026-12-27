#!/usr/bin/env node
// Use a fresh page of the booted Forth browser for each round.
// Only the clock in the page contributes to sampleMs.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const preparePhone = require('./phone-page');
const { identity, parseCapture } = require('./report');
const [lock, rounds = '3', ...extra] = process.argv.slice(2);
if (!lock || !/^[1-9]$/.test(rounds) || extra.length)
  throw Error('Usage: node tools/js-bench/phone.js LOCK [rounds 1..9]');
const root = path.resolve(__dirname, '../..');
const dir = path.join(root, 'build/js-bench');
fs.mkdirSync(dir, { recursive: true });
const out = fs.mkdtempSync(path.join(dir, 'phone-'));
const capture = path.join(out, 'results.log');
const measure = preparePhone(lock, out, 'tools/js-bench/kernels.js');
console.log('Phone results in ' + path.relative(root, capture));
let expected;
for (let i = 0; i < +rounds; i++) {
  const reports = parseCapture(measure(), 'phone');
  assert.equal(reports.length, 1);
  const result = reports[0];
  // kernels.js checks its calibrated and measured batches against fixed
  // expected values, including the full bitmap in the pixel workload.
  const actual = identity(result, 'phone');
  if (expected) assert.deepEqual(actual, expected, 'workload changed');
  expected = actual;
  assert.equal(result.clock, 'performance.now');
  fs.appendFileSync(capture, 'JSBENCH ' + JSON.stringify(result) + '\n');
  console.log('Round', i + 1, 'ms', result.results.map(r => r.name + '=' + r.medianMs.toFixed(3)).join(' '));
}
