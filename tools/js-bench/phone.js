#!/usr/bin/env node
// Use a fresh page of the booted Forth browser for each round.
// Only the clock in the page contributes to sampleMs.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { holder } = require('../port');
const { identity, parseCapture } = require('./report');
const [lock, rounds = '3', ...extra] = process.argv.slice(2);
if (!lock || !/^[1-9]$/.test(rounds) || extra.length)
  throw Error('Usage: node tools/js-bench/phone.js LOCK [rounds 1..9]');
if (holder() !== lock) throw Error('Reserve the phone with tools/phone.js lock first');
const root = path.resolve(__dirname, '../..');
const dir = path.join(root, 'build/js-bench');
fs.mkdirSync(dir, { recursive: true });
const out = fs.mkdtempSync(path.join(dir, 'phone-'));
const capture = path.join(out, 'results.log');
const tool = (name, ...args) => execFileSync(process.execPath, ['tools/' + name + '.js', ...args],
  { cwd: root, timeout: 90000, encoding: 'latin1' });
const run = (...lines) => tool('phone', 'run', lock, '-t', '60', ...lines);
const blank = path.join(out, 'blank.htm');
fs.writeFileSync(blank, '<!doctype html><title>JS benchmark</title>');
if (/\n(?:-1|FFFFFFFF)  ok/.test(run('HEX S" PHONE-JS-PAGE" FIND 0= .')))
  run('tools/phone-js-test.fth');
assert.match(run('HEX PHONE-JS-BOX @ .'), /\n0  ok/, 'An existing phone test page is in use');
tool('send', '-n', lock, blank + '=/web/phone-js-test.htm',
  'tools/js-bench/kernels.js=/web/js-bench-kernels.js');
console.log('Phone results in ' + path.relative(root, capture));
let expected;
for (let i = 0; i < +rounds; i++) {
  let result;
  try {
    const response = run('HEX S" https://example.invalid/bench/" PHONE-JS-PAGE',
      'S" /web/js-bench-kernels.js" RESOLVE FETCH PHONE-JS-BOX @ S" SCRIPT>" PHONE-JS-WEB PHONE-JS-OK');
    const reports = parseCapture(response, 'phone');
    assert.equal(reports.length, 1);
    result = reports[0];
  } finally {
    run('HEX PHONE-JS-CLOSE');
  }
  // kernels.js checks its calibrated and measured batches against fixed
  // expected values, including the full bitmap in the pixel workload.
  const actual = identity(result, 'phone');
  if (expected) assert.deepEqual(actual, expected, 'workload changed');
  expected = actual;
  assert.equal(result.clock, 'performance.now');
  fs.appendFileSync(capture, 'JSBENCH ' + JSON.stringify(result) + '\n');
  console.log('Round', i + 1, 'ms', result.results.map(r => r.name + '=' + r.medianMs.toFixed(3)).join(' '));
}
