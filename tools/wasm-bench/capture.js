#!/usr/bin/env node
// On a booted Forth OS phone, run one compiler in a fresh private process.
// The lock covers file transfers, compilation, timing and code dumps.
'use strict';
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const { createHash } = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { assemble, cases } = require('./fixture');
const dir = path.resolve(__dirname, '../../build/wasm-bench');

const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
function rows(log, name) {
  const records = log.replace(/\r/g, '').split('\n').filter(s => s.startsWith(name + ' '));
  return records.map(line => line.trim().split(/\s+/).slice(1).map(value => {
    assert.match(value, /^[\dA-F]{1,8}$/i, line);
    return parseInt(value, 16);
  }));
}
function parse(log, runs) {
  const sizes = rows(log, 'CODE'), raw = rows(log, 'ARM'), checks = rows(log, 'CHECK');
  assert.equal(sizes.length, cases.length);
  assert.equal(checks.length, cases.length);
  const functions = cases.map((test, id) => {
    const [, bytes, compileTicks] = sizes[id];
    assert.equal(sizes[id][0], id);
    assert.deepEqual(checks[id], [id, test.result, test.r0]);
    const code = raw.filter(row => row[0] === id);
    assert.equal(code.length * 4, bytes, test.name);
    const b = Buffer.alloc(bytes);
    code.forEach(([, word], i) => b.writeUInt32LE(word, i * 4));
    return { code: b.toString('base64'), compileTicks };
  });
  const controls = [8, 9].map(id => {
    const words = raw.filter(row => row[0] === id);
    assert.ok(words.length > 2 && words.length <= 64);
    assert.equal(words.at(-1)[1], 0xd65f03c0);
    const b = Buffer.alloc(4 * words.length);
    words.forEach(([, word], i) => b.writeUInt32LE(word, 4 * i));
    return b.toString('base64');
  });
  const placement = rows(log, 'ALIGN');
  assert.deepEqual(placement.map(([id]) => id), [8, 9]);
  const controlOffsets = placement.map(([, offset]) => offset);
  assert.ok(controlOffsets.every(n => n < 64 && !(n & 3)));
  assert.equal(controlOffsets[0], 0, 'The hand-written control must be aligned like the compiled words');
  const samples = Array.from({ length: 10 }, () => []);
  const timed = rows(runs, 'RUN');
  assert.ok(timed.length && timed.length % samples.length === 0);
  let hz;
  for (const [i, [id, n, reps, ticks, freq, result]] of timed.entries()) {
    const kernel = cases[id < 8 ? id : 4];
    assert.equal(id, Math.floor(i / 10) % 2 ? 9 - i % 10 : i % 10);
    assert.equal(n, kernel.args[id === 3 ? 3 : 1]);
    assert.equal(result, kernel.result, kernel.name);
    assert.equal(n * reps, 262144);
    assert.ok(ticks > 0 && freq > 0);
    if (!hz) hz = freq;
    assert.equal(freq, hz);
    samples[id].push(ticks);
  }
  return { hz, functions, controls, controlOffsets, samples };
}
function capture(tag, compiler, count, reference) {
  assert.match(tag, /^[\w-]+$/);
  assert.ok(Number.isInteger(count) && count > 0 && count <= 64);
  process.chdir(path.join(__dirname, '../..'));
  const { file, bytes } = assemble(dir), bench = path.join(__dirname, 'bench.fth');
  const engines = (reference ? [reference, compiler] : [compiler]).map((source, i) => {
    const id = reference && !i ? tag + '-before' : tag, output = path.join(dir, id);
    const forth = fs.readFileSync(source), remote = '/web/kcomp' + i + '.fth';
    fs.writeFileSync(output + '.compiler.fth', forth);
    return { id, forth, output, remote, runs: '' };
  });
  const owner = 'WASMBENCH';
  const command = (script, args) => execFileSync(process.execPath, ['tools/' + script, ...args],
    { encoding: 'latin1', timeout: 120000, stdio: ['ignore', 'pipe', 'inherit'] });
  const phone = (...lines) => command('phone.js', ['run', owner, '-t', '30', ...lines]);
  const inside = line => 'S" HEX ' + line + '" WASM>';
  command('phone.js', ['lock', owner]);
  let opened = false;
  try {
    // Load /wasm.fth once in the outer REPL before the first capture.
    const idle = phone('HEX WASM-BOX @ .');
    assert.match(idle, /\n0  ok/, 'An existing Wasm process is in use');
    command('send.js', ['-n', owner, file + '=/web/kb.bin', bench + '=/web/kb.fth',
      ...engines.map(e => e.output + '.compiler.fth=' + e.remote)]);
    phone('HEX 2D000000 BROWSER-INSIDE DUP WASM-BOX ! WASM-NEED');
    opened = true;
    phone('S" HEX : WASM-PROMPT BEGIN S0 SP! 200000 DUP 100000 HEAR [\'] EVALUATE CATCH 2F00000 ! AGAIN ; WASM-PROMPT" WASM-SEND',
      'S" /web/kb.bin" 3000004 WASM-COPY');
    for (const [i, e] of engines.entries()) {
      console.log(e.id, 'compiling the module on the phone');
      e.start = phone('S" ' + e.remote + '" WASM-FILE', 'S" /web/kb.fth" WASM-FILE',
        inside('3000004 3000000 @ KB-LOAD KB-INIT'),
        inside('CREATE KB-SAVED' + i + ' 40 ALLOT KB-TABLE KB-SAVED' + i + ' 40 MOVE'));
      e.dump = phone(...cases.map((_, id) => inside(id + ' KB-DUMP')));
      fs.writeFileSync(e.output + '-code.log', e.dump);
    }
    // Both sets of words use the same public frame ABI, timing wrapper,
    // control words, memory, argument vector and processor in one process.
    const controls = phone(inside('KB-CONTROLS'));
    const select = i => 'KB-SAVED' + i + ' KB-TABLE 40 MOVE ';
    for (const [i, e] of engines.entries()) {
      e.start += controls + phone(inside(select(i) + 'KB-CHECK 0 KB-ALL'));
      fs.writeFileSync(e.output + '.log', e.start);
    }
    console.log(tag, 'timing', count, 'passes per compiler');
    const commands = [], sequence = [];
    for (let n = 0; n < count; n++) {
      const order = engines.map((_, i) => i);
      if (n % 2) order.reverse();
      for (const i of order) {
        commands.push(inside(select(i) + (n % 2) + ' KB-ALL'));
        sequence.push(engines[i]);
      }
    }
    const raw = phone(...commands);
    fs.writeFileSync(path.join(dir, tag + '-session.log'), raw);
    const chunks = raw.split(/(?=^S" HEX KB-SAVED[01] KB-TABLE 40 MOVE [01] KB-ALL" WASM>)/m)
      .filter(chunk => chunk.startsWith('S" HEX KB-SAVED'));
    assert.equal(chunks.length, sequence.length);
    chunks.forEach((chunk, i) => { sequence[i].runs += chunk; });
    return engines.map(e => {
      fs.writeFileSync(e.output + '-run.log', e.runs);
      const info = parse(e.start + e.dump, e.runs);
      assert.equal(info.samples[0].length, count);
      const record = { tag: e.id, paired: reference ? tag : null, wasmSha256: sha256(bytes),
        compilerSha256: sha256(e.forth), benchSha256: sha256(fs.readFileSync(bench)), ...info };
      fs.writeFileSync(e.output + '.json', JSON.stringify(record, null, 2) + '\n');
      console.log(e.id, 'verified all results, register writes and code lengths');
      return record;
    });
  } finally {
    try { if (opened) phone('HEX WASM-CLOSE'); }
    finally { command('phone.js', ['unlock', owner]); }
  }
}

if (require.main === module) {
  const [tag = 'current', compiler = 'web/wasm.fth', count = '14', reference] = process.argv.slice(2);
  capture(tag, compiler, Number(count), reference);
}
module.exports = { capture, parse, sha256 };
