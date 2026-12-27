// Load the synthetic module through an ordinary browser WebAssembly.Instance.
// Also write the page script separately for the phone's SCRIPT> command.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { assemble, memory, cases, validate } = require('../tools/wasm-bench/fixture');
const dir = path.resolve(__dirname, '../build/wasm-bench');
const { bytes } = assemble(dir);
const words = (p, n) => Array.from({ length: n }, (_, i) => memory.readUInt32LE(p + 4 * i));
// Append unused bodies to exercise the on-demand path used above 256
// functions, with exactly the same hot bodies and export indices.
const wat = fs.readFileSync(path.join(__dirname, '../tools/wasm-bench/kernels.wat'), 'utf8');
const large = path.join(dir, 'large.wasm');
fs.writeFileSync(path.join(dir, 'large.wat'), wat.replace(/\)\s*$/, () => '  (func)\n'.repeat(248) + ')\n'));
execFileSync('wat2wasm', [path.join(dir, 'large.wat'), '-o', large]);
const largeBytes = fs.readFileSync(large);
validate(largeBytes);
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
const fixtures = [bytes, largeBytes].map((data, i) => {
  const suffix = i ? '-large' : '';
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
fs.writeFileSync(pages, JSON.stringify(fixtures));
if (!process.argv.includes('--prepare')) {
  execFileSync(process.execPath, ['test/dom.js', 'arm', ...fixtures.map(f => f.name)], {
    cwd: path.join(__dirname, '..'), env: { ...process.env, PAGES: pages }, stdio: 'inherit',
  });
}
