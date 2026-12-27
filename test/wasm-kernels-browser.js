// Load the synthetic module through an ordinary browser WebAssembly.Instance.
// Also write the page script separately for the phone's SCRIPT> command.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const assert = require('node:assert/strict');
const mac = require('../mac/build').enabled;
const { assemble, memory, cases, validate } = require('../tools/wasm-bench/fixture');
const dir = path.resolve(__dirname, '../build/wasm-bench');
const { bytes } = assemble(dir);
const words = (p, n) => Array.from({ length: n }, (_, i) => memory.readUInt32LE(p + 4 * i));
// Append unused bodies to exercise the on-demand path used above 256
// functions, with exactly the same hot bodies and export indices.
const wat = fs.readFileSync(path.join(__dirname, '../tools/wasm-bench/kernels.wat'), 'utf8');
function padded(name, source) {
  const file = path.join(dir, name);
  fs.writeFileSync(file + '.wat', source.replace(/\)\s*$/, () => '  (func)\n'.repeat(248) + ')\n'));
  execFileSync('wat2wasm', [file + '.wat', '-o', file + '.wasm']);
  const data = fs.readFileSync(file + '.wasm');
  validate(data);
  return data;
}
const largeBytes = padded('large', wat);
// A loop called by another Wasm function uses the browser's chain ABI.
// Enter through the table so even a small body cannot be folded into its
// caller. Keep one indirect call per entire run, outside the measured loop.
const table = '(table funcref (elem ' + cases.map(t => '$' + t.name).join(' ') + '))';
const wrappers = cases.map(({name, args}, i) => {
  const params = '(param ' + args.map(() => 'i32').join(' ') + ') (result i32)';
  const operands = args.map((_, j) => 'local.get ' + j).join(' ');
  return '(func (export "' + name + '") ' + params + ' ' + operands +
    ' i32.const ' + i + ' call_indirect ' + params + ')';
});
const chainBytes = padded('chain', wat.replace(/\(export "[^"]+"\)/g,
  exp => exp === '(export "memory")' ? exp : '').replace(/\)\s*$/, () =>
    [table, ...wrappers, ')'].join('\n')));
function init(bytes) {
  return `(() => {
  const bytes = new Uint8Array(${JSON.stringify([...bytes])});
  const vm = new WebAssembly.Instance(new WebAssembly.Module(bytes), {}).exports;
  const mem = new Uint32Array(vm.memory.buffer);
  mem.set(${JSON.stringify(words(512, 3))}, 128);
  mem.set(${JSON.stringify(words(0x400, 10))}, 256);
  mem.set(${JSON.stringify(words(0x480, 7))}, 288);
  mem.set(${JSON.stringify(words(0xd000, 128))}, 0xd000 >>> 2);
  const scan = new Uint16Array(vm.memory.buffer);
  for (let i = 0; i < 8192; i++) scan[1024 + i] = 17 * i + 4;
  for (let i = 0; i < 4096; i++) {
    mem[5120 + 2 * i] = 0x3f800000 | ((i & 63) << 17);
    mem[5121 + 2 * i] = 0x3fa00000;
  }
  const tests = ${JSON.stringify(cases)};
  window.runKernel = function (id, repetitions) {
    const test = tests[id], fn = vm[test.name];
    let result;
    for (let r = 0; r < repetitions; r++) {
      mem[128] = 0x12345678;
      result = fn(...test.args) >>> 0;
      if (result !== test.result || mem[128] !== test.r0)
        throw Error(test.name + ' got ' + result + ', r0=' + mem[128]);
    }
    console.log(test.name, result, mem[128]);
  };
  window.kernelTime = function (id, repetitions) {
    const test = tests[id], fn = vm[test.name];
    const start = performance.now();
    for (let r = 0; r < repetitions; r++) {
      mem[128] = 0x12345678;
      if ((fn(...test.args) >>> 0) !== test.result || mem[128] !== test.r0)
        throw Error(test.name + ' result or memory');
    }
    console.log('KERNEL', test.name, repetitions, performance.now() - start);
  };
  // Run from the phone REPL to isolate the cost of many short calls.
  // Compute the expected value with one long call outside the timer.
  window.callTimes = function (n, trips, name) {
    const fn = vm[name], mask = 0x87654321 | 0;
    let x = 0x12345678;
    const expected = vm.arithmetic(x, n * trips, 17, mask);
    const t = performance.now();
    for (let i = 0; i < n; i++) x = fn(x, trips, 17, mask);
    const dt = performance.now() - t;
    if (x !== expected) throw Error(name + ' result ' + x);
    console.log('CALL', name, n, trips, dt, x);
  };
})()`;
}
const pages = path.join(dir, 'browser.json');
const fixtures = [bytes, largeBytes, chainBytes].map((data, i) => {
  const suffix = ['', '-large', '-chain'][i];
  const start = init(data);
  const script = start + ';\n' + cases.map((_, j) => 'window.runKernel(' + j + ', 2);').join('\n');
  fs.writeFileSync(path.join(dir, 'browser' + suffix + '-init.js'), start);
  fs.writeFileSync(path.join(dir, 'browser' + suffix + '.js'), script);
  return {
    name: 'wasm-kernels' + suffix,
    html: '<!doctype html><script>' + script + '</script>',
    want: cases.map(({ name, result, r0 }) => [name, result, r0].join(' ')),
    ms: 5000,
  };
});
// A scalar result can arrive in the last register with 14 live values below it.
// Also check reentry, memory traps, void calls and returning after a checkpoint.
const returns = `(module
  (import "host" "step" (func $host (param i32) (result i32)))
  (memory (export "memory") 1)
  (func $load (param i32) (result i32) (local i32)
    loop local.get 0 i32.load local.set 1 end local.get 1)
  (func $hosted (param i32) (result i32)
    local.get 0 call $host i32.const 3 i32.add)
  (func $void (param i32)
    loop local.get 0 i32.const 123 i32.store end)
  (func (export "deep") (param i32) (result i32)
    ${'local.get 0 '.repeat(14)} local.get 0 call $load ${'i32.add '.repeat(14)})
  (func (export "wide") (param i32) (result i32)
    i64.const 0x3456789a00000000 local.get 0 call $hosted i64.extend_i32_u i64.add
    i64.const 0x3456789a0000007e i64.eq)
  (func (export "writeThenRead") (param i32) (result i32)
    local.get 0 call $void local.get 0 call $load)
  (func (export "many") (param i32 i32) (result i32) (local i32)
    loop $again local.get 2 local.get 1 call $load i32.add local.set 2
      local.get 0 i32.const 1 i32.sub local.tee 0 br_if $again end local.get 2)
  ${'(func)\n'.repeat(256)})`;
{
  const file = path.join(dir, 'returns');
  fs.writeFileSync(file + '.wat', returns);
  execFileSync('wat2wasm', [file + '.wat', '-o', file + '.wasm']);
  const bytes = JSON.stringify([...fs.readFileSync(file + '.wasm')]);
  const body = `(() => {
    const compiled = new WebAssembly.Module(new Uint8Array(${bytes}));
    const marker = {};
    const seen = [];
    const other = new WebAssembly.Instance(compiled, {host:{step(x){ return x ^ 13; }}}).exports;
    const api = new WebAssembly.Instance(compiled, {host:{step(x){
      seen.push(x);
      if(x === 88)throw marker;
      return other.writeThenRead(x);
    }}}).exports;
    new Uint32Array(api.memory.buffer)[4] = 19;
    if (api.deep(16) !== 243 || api.wide(16) !== 1) return false;
    try { api.wide(88); return false; } catch(e) { if(e !== marker) return false; }
    try { api.deep(65535); return false; } catch(e) { if(!(e instanceof WebAssembly.RuntimeError)) return false; }
    return api.wide(32) === 1 && api.deep(16) === 243 && api.many(4097,16) === 77843 &&
      api.writeThenRead(16) === 123 && new Uint32Array(api.memory.buffer)[4] === 123 && seen.join(',') === '16,88,32';
  })()`;
  fixtures.push({ name: 'wasm-native-returns',
    html: '<!doctype html><script>console.log("returns", ' + body + ')</script>',
    want: ['returns true'], ms: 5000 });
}
fs.writeFileSync(pages, JSON.stringify(fixtures));
if (!process.argv.includes('--prepare')) {
  const env = { ...process.env, PAGES: pages };
  if (mac) {
    // All calls are synchronous. Wait for load instead of sleeping five
    // seconds per fixture. Record the path taken before tearing down each VM.
    const local = fixtures.map(p => ({ ...p, waitLoad: true, ms: 250 }));
    env.PAGES = path.join(dir, 'browser-mac.json');
    fs.writeFileSync(env.PAGES, JSON.stringify(local));
    env.BEFORE = (env.BEFORE || '') + `
: MAC-COUNTS CR ." WASM-PATH " WB-CHAINS @ . WB-HOSTS @ . WB-DIRECTS @ . CR AT-END ;
' MAC-COUNTS 'DOM-END !`;
  }
  execFileSync(process.execPath, ['test/dom.js', 'arm', ...fixtures.map(f => f.name)], {
    cwd: path.join(__dirname, '..'), env, stdio: 'inherit',
  });
  if (mac) {
    const log = fs.readFileSync(path.join(dir, '../dom-test/mac-pages/out'), 'latin1');
    const paths = [...log.matchAll(/^WASM-PATH (\w+) (\w+) (\w+)/gm)]
      .map(m => m.slice(1).map(x => parseInt(x, 16)));
    assert.equal(paths.length, fixtures.length);
    assert(paths[0][2] > 0, 'expected direct export');
    assert(paths[2][0] > 0, 'expected native Wasm call chain');
    assert(paths[3][1] > 0, 'expected host callback');
  }
}
