#!/usr/bin/env node
// Run the table fixture in a private page of the installed phone browser.
// Reserve the phone for the whole run. See README.md for the commands.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { cases } = require('./fixture');
const { sha256 } = require('./capture');
const cwd = path.join(__dirname, '../..');
const dir = path.join(cwd, 'build/wasm-bench');
const repetitions = [8, 8, 8, 64, 40, 40, 128, 8];
const trials = 16;
const rounds = cases.map(({args}, i) => repetitions[i] * args[i === 3 ? 3 : 1]);

// Each wrapper and then its callee enter WB-WORDLIST on first use.
// Recompile every callee in the draft buffer and compare the entire
// generated word before copying the bytes from the running page.
const forth = [
  ': KC-XT 2 * 1+ 4 * WB-WORDLIST + @ @ ;',
  ': KC-CHECK DUP WF-BROWSER-COMPILE CR DUP . DUP KC-XT . WF-BYTES . KC-XT WF-BYTES 4 / FOR DUP @ WF-DRAFT WF-BYTES + R@ 4 * - @ = WF-ASSERT 4 + NEXT DROP CR ;',
  ': KC-PRINT DUP KC-CHECK DUP KC-XT WF-BYTES 4 / FOR CR OVER U. DUP @ U. 4 + NEXT 2DROP CR ;',
  'WB-WORDS @ 10 = WF-ASSERT WB-DECODED @ 0= WF-ASSERT',
  ...cases.map((_, i) => i + ' KC-PRINT'),
];
function timer(i) {
  const order = cases.map((_, j) => j);
  if (i % 2) order.reverse();
  const first = i % order.length;
  return order.slice(first).concat(order.slice(0, first)).map(k =>
    'window.kernelTime(' + k + ',' + repetitions[k] + ')').join(';');
}

function parse(log, moduleBytes) {
  const lines = log.split(/\r?\n/).map(s => s.trim());
  const functions = cases.map(({name, result, r0}, i) => {
    assert.ok(lines.includes([name, result, r0].join(' ')), 'Missing result for ' + name);
    const marker = lines.findIndex(s => s.includes('HEX ' + i + ' KC-PRINT"'));
    assert.ok(marker >= 0, 'Missing word ' + name);
    const end = lines.indexOf('ok', marker + 1);
    assert.ok(end > marker);
    const data = lines.slice(marker + 1, end).filter(s => s.startsWith(i + ' '));
    const [id, entry, bytes] = data.shift().split(/\s+/).map(n => parseInt(n, 16));
    assert.equal(id, i);
    assert.equal(bytes, 4 * data.length, name);
    const b = Buffer.alloc(bytes);
    data.forEach((s, j) => {
      assert.match(s, /^\d+ [\dA-F]{1,8}$/);
      b.writeUInt32LE(parseInt(s.split(' ')[1], 16), 4 * j);
    });
    assert.equal(b.readUInt32LE(0), 5);
    assert.equal(b.readUInt32LE(bytes - 4), 0xd65f03c0);
    return {name, offset: entry % 64, code: b.toString('base64')};
  });
  const samples = cases.map(({name}, i) => {
    const times = lines.filter(s => s.startsWith('KERNEL ' + name + ' '));
    assert.equal(times.length, trials, name);
    return times.map(s => {
      const [, , count, ms] = s.split(/\s+/);
      assert.equal(+count, repetitions[i]);
      assert.ok(Number.isFinite(+ms) && +ms > 0);
      return +ms;
    });
  });
  return {moduleSha256: sha256(moduleBytes), functions, rounds, samples};
}

function capture(lock) {
  const node = (...args) => execFileSync(process.execPath, args, { cwd, encoding: 'utf8' });
  const run = (...lines) => node('tools/phone.js', 'run', lock, '-t', '30', ...lines);
  assert.match(run('HEX S" IN-WEB" FIND 0= .'), /\n0  ok\r?\n/, 'Load /web.fth first');
  node('test/wasm-kernels-browser.js', '--prepare');
  const html = path.join(dir, 'browser-chain.htm');
  fs.writeFileSync(html, '<!doctype html><script>' +
    fs.readFileSync(path.join(dir, 'browser-chain.js'), 'utf8') + '</script>');
  node('tools/send.js', '-n', lock, html + '=/web/phone-js-test.htm');
  run('tools/phone-js-test.fth');
  const give = line => 'S" HEX ' + line + '" PHONE-JS-BOX @ S" GIVE" PHONE-JS-WEB';
  try {
    const page = run('HEX S" https://example.invalid/chain/" PHONE-JS-PAGE');
    const words = run(...forth.map(give));
    const times = run(...Array.from({length: trials}, (_, i) =>
      'S" ' + timer(i) + '" PHONE-JS-BOX @ S" SCRIPT>" PHONE-JS-WEB PHONE-JS-OK'),
      give('WB-CHAINS @ ' + (trials * repetitions.reduce((a,b) => a + b)).toString(16) +
           ' U< 0= WF-ASSERT WB-DECODED @ ERRS @ OR 0= WF-ASSERT'));
    return parse([page, words, times].join('\n'), fs.readFileSync(path.join(dir, 'chain.wasm')));
  } finally {
    run('PHONE-JS-CLOSE');
  }
}
if (require.main === module) {
  const lock = process.argv[2];
  if (!lock) throw Error('Usage: node tools/wasm-bench/chain.js LOCK');
  const record = capture(lock);
  fs.writeFileSync(path.join(dir, 'chain.json'), JSON.stringify(record, null, 2) + '\n');
  console.log('Captured eight browser words and ' + trials + ' samples each in build/wasm-bench/chain.json');
}
module.exports = { parse, rounds, trials };
