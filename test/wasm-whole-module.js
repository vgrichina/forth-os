#!/usr/bin/env node
'use strict';
const assert = require('node:assert/strict');
const {report} = require('../tools/wasm-bench/whole-module.js');

const row = 'AOT-RESULT 4933 12DA 35E3 76 0 0 6DDE4BD 124F800 C5D30C 2A5340 16E1BDC';
const [phone] = report(' ok\r\n' + row + ' \r\n ok\r\n');
assert.deepEqual(phone, {
  bodies: 18739, standalone: 4826, resumable: 13795, decoded: 118,
  nativePercent: 18621 * 100 / 18739, ticks: 115205309, hz: 19200000,
  seconds: 115205309 / 19200000, nativeBytes: 12964620, decodedBytes: 2773824,
  remainingCodeBytes: 11028688
});
assert.deepEqual(report("['" + row + " ']\n" + row + "\n"), [phone, phone]);
assert.throws(() => report(row.slice(0, row.lastIndexOf(' '))), /incomplete/);
assert.throws(() => report(row + ' 1'), /incomplete/);
assert.throws(() => report(row.replace('4933', '4934')), /Inconsistent/);
assert.throws(() => report(row.replace('124F800', '0')), /Inconsistent/);
assert.throws(() => report(row.replace('16E1BDC', '100')), /Inconsistent/);
assert.throws(() => report(row.replace('76 0 0', '75 1 0')), /1 failed/);
assert.throws(() => report(row.replace('76 0 0', '75 0 1')), /1 need space/);
console.log('Whole-module benchmark counters and incomplete passes checked');
