#!/usr/bin/env node
// Compare Wasm imports and exports in fresh browser pages on a phone or Apple Silicon.
'use strict';
const assert = require('node:assert/strict');
const { holder } = require('../port');

const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

// Pad the module to get the same native packed runner as a large application.
const wat = `(module
  (import "h" "a" (func $pair (param i32 i32)))
  (import "h" "b" (func $tick))
  (import "h" "c" (func $read (result i32)))
  (import "h" "d" (func $mix (param i32 i32) (result i32)))
  (func (export "pair") (param $n i32)
    (loop $next
      (call $pair (local.get $n) (i32.const -7919))
      (call $tick)
      (br_if $next (local.tee $n (i32.sub (local.get $n) (i32.const 1))))))
  (func (export "value") (param $n i32) (result i32) (local $s i32)
    (loop $next
      (local.set $s (i32.add (local.get $s)
        (i32.add (call $read) (call $mix (local.get $n) (i32.const -7919)))))
      (br_if $next (local.tee $n (i32.sub (local.get $n) (i32.const 1)))))
    (local.get $s))
  (func (export "leaf") (param i32 i32) (result i32)
    (i32.sub (local.get 0) (local.get 1)))
  ${'(func)'.repeat(256)}
)`;
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'wb-bench-'));
const input = path.join(scratch, 'bridge.wat');
const output = path.join(scratch, 'bridge.wasm');
let bytes;
try {
  fs.writeFileSync(input, wat);
  execFileSync('wat2wasm', [input, '-o', output]);
  bytes = fs.readFileSync(output);
} finally {
  fs.rmSync(scratch, { recursive: true });
}

const run = (e, arm, number, wrapped, samples) => {
  let state = 0;
  let stamp = 0;
  const stateHolder = { n: 0 };
  const allow = ['p', 'q'];
  function wrap(name, fn) {
    return function (...args) {
      if (allow.includes(name) || name.startsWith('m')) return fn.apply(null, args);
      stamp++;
      try { return fn.apply(null, args); }
      finally { stateHolder.n = stamp; }
    };
  }
  const mix = (a, b) => (a * 3 + b) | 0;
  const imp = {
    a(a, b) { state = (state + a + b) | 0; },
    b() { state = (state + 3) | 0; },
    c() { return -123; },
    d: mix,
  };
  if (wrapped) {
    imp.a = wrap('p', imp.a);
    imp.b = wrap('resume', imp.b);
  }

  const wasm = new arm.Instance(new arm.Module(new Uint8Array(e)), { h: imp }).exports;
  wasm.pair(100);
  wasm.value(100);
  for (let i = 0; i < 100; i++) wasm.leaf(i, 1);

  const measurements = [];
  for (let t = 0; t < samples; t++) {
    state = 0;
    const start = performance.now();
    wasm.pair(number);
    const pairTime = (performance.now() - start) * 1000000 / (number * 2);
    const middle = performance.now();
    const value = wasm.value(number);
    const valueTime = (performance.now() - middle) * 1000000 / (number * 2);
    const beforeLeaf = performance.now();
    let leaf = 0;
    for (let n = 0; n < number; n++) leaf = (leaf + wasm.leaf(n, -1)) | 0;
    const leafTime = (performance.now() - beforeLeaf) * 1000000 / number;
    const series = number * (number + 1) / 2;
    if (state !== ((series + number * (-7919 + 3)) | 0)
        || value !== ((series * 3 + number * (-7919 - 123)) | 0)
        || leaf !== (series | 0)
        || (wrapped && stateHolder.n !== (t + 1) * number + 100)) {
      throw Error('bad callback result or count ' + [state, value, leaf, stateHolder.n]);
    }
    measurements.push([pairTime, valueTime, leafTime].map(Math.round).join(','));
  }
  return (wrapped ? 'wrapped ' : 'bare ') + measurements.join(' ');
};

const N = 12500, REPS = 11, expected = 400 + 4 * REPS * N;
function source(wrapped) {
  return '(' + run + ')([' + bytes.join(',') + '], WebAssembly, ' +
    [N, wrapped, REPS].join(', ') + ')';
}
function data(log, kind) {
  const line = log.split(/\r?\n/).find(s => s.startsWith(kind + ' '));
  assert.ok(line, 'No results for ' + kind);
  const values = line.trim().split(/ +/).slice(1).map(item => item.split(',').map(Number));
  assert.equal(values.length, REPS);
  for (const row of values) assert.ok(row.length === 3 && row.every(v => Number.isFinite(v) && v > 0));
  return values;
}
function median(values) {
  const a = values.slice().sort((x,y) => x-y);
  return (a[a.length>>1] + a[(a.length-1)>>1])/2;
}
const order = ['bare', 'wrapped', 'wrapped', 'bare'];
const markup = '<!doctype html><title>Wasm callback timing</title>';
function collect(rows, kind, response) {
  const count = response.match(/^COUNT ([A-F0-9]+) *\r?$/m);
  assert.ok(count && parseInt(count[1],16) === expected, 'Wrong callback count for ' + kind);
  rows[kind].push(...data(response, kind));
}
function measure(lock) {
  if (holder() !== lock) throw Error('Reserve the phone with tools/phone.js lock first');
  const root = path.resolve(__dirname, '../..');
  const dir = path.join(root, 'build/wasm-bench');
  fs.mkdirSync(dir, {recursive:true});
  const out = fs.mkdtempSync(path.join(dir,'callbacks-'));
  const tool = (name, ...args) => execFileSync(process.execPath, ['tools/' + name + '.js', ...args],
    {cwd: root, timeout: 90000, encoding: 'latin1'});
  const forth = (...lines) => tool('phone','run',lock,'-t','60',...lines);
  if (/\n(?:-1|FFFFFFFF)  ok/.test(forth('HEX S" PHONE-JS-PAGE" FIND 0= .')))
    forth('tools/phone-js-test.fth');
  assert.match(forth('HEX PHONE-JS-BOX @ .'), /\n0  ok/, 'An existing phone test page is in use');
  const blank = path.join(out, 'blank.htm');
  fs.writeFileSync(blank, markup);
  const send = [blank + '=/web/phone-js-test.htm'];
  const rows = {bare: [], wrapped: []};
  for (const kind of Object.keys(rows)) {
    const file = path.join(out, kind + '.js');
    fs.writeFileSync(file, source(kind === 'wrapped'));
    send.push(file + '=/web/wb-' + kind + '.js');
  }
  tool('send', '-n', lock, ...send);
  console.log(out);
  for (const [i,kind] of order.entries()) {
    let response;
    try {
      response = forth('HEX S" https://example.invalid/bench/" PHONE-JS-PAGE',
        'S" /web/wb-' + kind + '.js" RESOLVE FETCH PHONE-JS-BOX @ S" SCRIPT>" PHONE-JS-WEB PHONE-JS-OK',
        '." COUNT " S" HEX WB-CALLBACKS @ U. CR" PHONE-JS-BOX @ S" GIVE" PHONE-JS-WEB');
    } finally {
      forth('HEX PHONE-JS-CLOSE');
    }
    fs.writeFileSync(path.join(out, i + '-' + kind + '.log'), response);
    collect(rows, kind, response);
  }
  report(rows);
}
function report(rows) {
  console.log('Median ns per operation including loop overhead');
  console.log('configuration   void import   i32 import   export');
  for (const [kind,samples] of Object.entries(rows)) {
    console.log(kind.padEnd(12), ...[0,1,2].map(i => String(median(samples.map(row => row[i]))).padStart(11)));
  }
}
// The native page harness provides the same Forth page protocol and script
// entry points as the phone. Give each run a fresh page from the same mould.
module.exports = ({ add, say, hex }) => {
  const rows = {bare: [], wrapped: []};
  const page = hex(add(markup));
  say('HEX VARIABLE BENCH-PAGE : BENCH-TURN 0 0 0 BENCH-PAGE @ INPUT> . ;', '');
  for (const [i,kind] of order.entries()) {
    const script = hex(add(source(kind === 'wrapped')));
    say('PAGE-BOX BENCH-PAGE ! S" https://example.invalid/bench/" BENCH-PAGE @ PAGE-ADDRESS! . ' +
        page + ' FILE# 1 168 BENCH-PAGE @ SHOW-INSIDE . BENCH-PAGE @ WAKE-PAGE . BENCH-TURN BENCH-TURN',
        '-1 -1 -1 -1 -1', 'fresh ' + kind + ' page');
    say(script + ' FILE# BENCH-PAGE @ SCRIPT> . CR ." COUNT " S" HEX WB-CALLBACKS @ U. CR" BENCH-PAGE @ GIVE BENCH-PAGE @ KILL-INSIDE', {
      test(response) {
        assert.match(response, /^-1\s*$/m, 'Callback test script did not finish');
        collect(rows, kind, response);
        if (i === order.length - 1) report(rows);
        return true;
      }
    });
  }
};
if (require.main !== module) return;
const [flag, owner, ...extra] = process.argv.slice(2);
if (flag === '--mac' && !owner) {
  execFileSync(process.execPath, [require.resolve('../../test/pageinside'), '--mac', '--callbacks'], {stdio: 'inherit'});
} else if (flag === '--phone' && owner && !extra.length) measure(owner);
else if (flag === '--check' && !owner) {
  for (const wrapped of [true,false]) {
    const line = run(bytes, WebAssembly, N, wrapped, REPS);
    data(line, wrapped ? 'wrapped' : 'bare');
  }
  console.log('PASS import and export checksums, wrapper effects and trial counts');
} else throw Error('Usage: node tools/wasm-bench/callbacks.js --phone LOCK | --mac | --check');
