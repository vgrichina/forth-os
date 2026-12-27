// Standalone ARM run of the phone workload. Requires WABT's wat2wasm.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { run } = require('./paint');
const { assemble, cases, validate, memory } = require('../tools/wasm-bench/fixture');

const { bytes } = assemble();
const ref = validate(bytes);
const data = Buffer.from(ref.memory.buffer);
const hex = x => '0' + (x >>> 0).toString(16);
const script = [
  fs.readFileSync('web/js64.fth', 'utf8').match(/^CODE FP-ON .*;/m)[0], 'FP-ON',
  fs.readFileSync('tools/wasm-bench/bench.fth', 'utf8'),
  'DATA ' + hex(bytes.length) + ' KB-LOAD KB-INIT',
  'VARIABLE CHECKS',
  ': CHECK 1 CHECKS +! 0= IF ." FAIL " CHECKS @ . CR BYE THEN ;',
  ': KB-TRIAL KB-ONE ;',
  'KB-CONTROLS KB-CHECK 0 KB-ALL',
];
let checks = 0;
function trial(id, args, writes = []) {
  memory.copy(data);
  script.push('KB-INIT ' + hex(id) + ' KB-SET');
  for (const [offset, value] of writes) {
    data.writeUInt32LE(value, offset);
    script.push(hex(value) + ' ' + hex(offset) + ' KB-!');
  }
  args.forEach((arg, i) => script.push(hex(arg) + ' KB-ARGS ' + hex(4 * i) + ' + !'));
  let expected;
  try { expected = ref[cases[id].name](...args) >>> 0; }
  catch (e) { if (!(e instanceof WebAssembly.RuntimeError)) throw e; }
  script.push(expected === undefined ? "' KB-TRIAL CATCH -457 = CHECK" :
    'KB-ONE ' + hex(expected) + ' = CHECK');
  for (const offset of [0, 4, 512])
    script.push('KB-MEM ' + hex(offset) + ' + @ ' + hex(data.readUInt32LE(offset)) + ' = CHECK');
  checks += 4;
}
for (const [id, { args }] of cases.entries()) {
  trial(id, args);
  for (const n of [0, 1, 1023, 1024, 1025]) {
    const test = args.slice();
    test[id === 3 ? 3 : 1] = n;
    trial(id, test);
  }
}
for (let id = 0; id < 3; id++) {
  trial(id, [65533, 1]); // crossed end of memory
  trial(id, [0xfffffffc, 1]); // wrapped end address
  trial(id, [0x400, 1], [[0x400, 3]]); // default arm of br_table
}
trial(0, [0x400, 1], [[0x410, 9]]); // ADD store precedes a trap
trial(3, [0, 0xfffb, 0, 3]); // synthetic aperture
trial(3, [2, 0xffff, 0, 1]); // offset wrap even at a low linear address
trial(3, [0, 0xeffc, 0, 6]); // two good loads before a side exit
trial(3, [3, 0x800, 7, 1050]); // unaligned
trial(6, [65528, 1]);
trial(6, [65529, 1]);
trial(7, [65516, 1]);
script.push('CHECKS @ ' + hex(checks) + ' = CHECK ." PASS Wasm kernels" CR BYE');

run('arm', 'wasm-kernels', ['web/wasm.fth'], script.join('\n'), bytes, 90000).then(out => {
  assert.match(out, /PASS Wasm kernels/, out.slice(-1200));
  for (const id of [8, 9]) {
    const code = out.split('\n').filter(row => row.startsWith('ARM ' + id + ' '));
    assert.match(code[0], / 5\s*$/);
    assert.match(code.at(-1), / D65F03C0\s*$/);
  }
  const runs = [...out.matchAll(/^RUN (.+)$/gm)].map(m =>
    m[1].trim().split(/\s+/).map(value => parseInt(value, 16)));
  assert.equal(runs.length, 10);
  for (const [i, [id, n, reps, ticks, hz, result]] of runs.entries()) {
    assert.equal(id, i);
    assert.equal(result, cases[id < 8 ? id : 4].result);
    assert.equal(n * reps, 262144);
    assert.ok(ticks && hz);
  }
  console.log('PASS', runs.length, 'kernels and controls,', checks, 'result and memory checks');
}).catch(e => { console.error(e); process.exitCode = 1; });
