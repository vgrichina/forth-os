// Check scalar float fields against the host Wasm engine, including the
// bits written just before and after a trap. Also emit a phone SCRIPT> file.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const { run } = require('./paint');

const dir = path.resolve(__dirname, '../build/wasm-bench');
fs.mkdirSync(dir, { recursive: true });
const fields = [];
for (const mode of ['f32', 'promote', 'f64']) {
  for (const [i, op] of ['add', 'sub', 'mul', 'div', 'min', 'max'].entries()) {
    const width = mode === 'f64' ? 8 : 4, type = mode === 'f32' ? 'f32' : 'f64';
    const name = mode + '_' + op;
    const load = offset => 'local.get 0 ' + (width === 8 ? 'f64' : 'f32') +
      '.load offset=' + offset + (mode === 'promote' ? ' f64.promote_f32' : '');
    const a = i & 1 ? width : 0;
    const combine = op === 'mul' || op === 'sub';
    // A subtraction as the outer operation catches reversed operands. The
    // multiply/add tests would change under contraction to a fused operation.
    fields.push({ mode, name, width, wat: `(func (export "${name}") (param i32 i32) (result i32)
      (local ${type})
      ${type}.const -1 local.set 2
      loop $next
        ${combine ? 'local.get 2' : ''}
        ${load(a)} ${load(width - a)} ${type}.${op}
        ${combine ? type + (op === 'mul' ? '.add' : '.sub') : ''} local.set 2
        local.get 1 i32.const 1 i32.sub local.tee 1 br_if $next
      end
      i32.const 0 local.get 2 ${type}.store i32.const 1)` });
  }
}
const file = path.join(dir, 'fields');
fs.writeFileSync(file + '.wat', '(module (memory (export "memory") 1 1)\n' +
  fields.map(f => f.wat).join('\n') + ')\n');
execFileSync('wat2wasm', [file + '.wat', '-o', file + '.wasm']);
const bytes = fs.readFileSync(file + '.wasm');
const vm = new WebAssembly.Instance(new WebAssembly.Module(bytes)).exports;
const data = Buffer.from(vm.memory.buffer);
const cases = [];
const hex = n => '0' + (n >>> 0).toString(16);
const tests = [];
for (const [i, { mode, name, width }] of fields.entries()) {
  tests.push(hex(i) + ' COMPILE-FIELDS');
  const e = mode === 'f64' ? 2 ** -52 : 2 ** -23;
  for (const [p, count, x, y] of [[17, 1, 1 + e, 1 - e], [17, 1, -0, 3],
    [24, 2049, -2.5, 1.75], [65536 - 2 * width, 3, 0.125, -16],
    [65537 - 2 * width, 1, 1, 2], [-1, 1, 1, 2], [17, 1, 5, 0]]) {
    data.fill(0);
    const start = p < 0 ? 17 : Math.min(p, 65520);
    const write = width === 8 ? 'writeDoubleLE' : 'writeFloatLE';
    data[write](x, start);
    data[write](y, start + width);
    const input = Array.from({ length: 4 }, (_, j) => data.readUInt32LE(start + j * 4));
    let status = 0;
    try { assert.equal(vm[name](p, count), 1); }
    catch (err) { assert.ok(err instanceof WebAssembly.RuntimeError); status = -0x457; }
    const out = [data.readUInt32LE(0), data.readUInt32LE(4)];
    cases.push([name, p, count, start, input, status, ...out]);
    tests.push([...input.toReversed(), start, count, p].map(hex).join(' ') +
      ' SET-FIELDS ' + [status, ...out].map(hex).join(' ') + ' CHECK-FIELDS');
  }
}

const script = `(() => {
  const vm = new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${bytes.join(',')}]))).exports;
  const data = new DataView(vm.memory.buffer);
  const tests = ${JSON.stringify(cases)};
  for (const [name, p, count, start, input, status, lo, hi] of tests) {
    data.setUint32(0, 0); data.setUint32(4, 0);
    for (let j = 0; j < 4; j++) data.setUint32(start + 4 * j, input[j], true);
    let trapped = false;
    try { if (vm[name](p, count) !== 1) throw Error(name); }
    catch (e) { if (!(e instanceof WebAssembly.RuntimeError)) throw e; trapped = true; }
    if (trapped !== !!status || data.getUint32(0, true) !== lo || data.getUint32(4, true) !== hi)
      throw Error(name + ' at ' + p);
  }
  console.log('PASS float fields', tests.length);
})()`;
fs.writeFileSync(file + '.js', script);
const forth = `HEX
${fs.readFileSync('web/js64.fth', 'utf8').match(/^CODE FP-ON .*;/m)[0]} FP-ON
DATA ${hex(bytes.length)} WASM-INSTANCE CONSTANT MOD-FIELDS
CREATE ARGS 8 ALLOT CREATE MEM 10000 ALLOT VARIABLE XT VARIABLE COUNT#
: CHECK 0= IF ." FAIL " COUNT# @ . CR BYE THEN ;
: COMPILE-FIELDS MOD-FIELDS SWAP WASM-FUNCTION XT ! WF-BANK @ CHECK ;
: SET-FIELDS 1 COUNT# +! ARGS ! ARGS 4 + ! 0 MEM ! 0 MEM 4 + !
  MEM + 4 FOR SWAP OVER ! 4 + NEXT DROP ;
: RUN-FIELDS ARGS 2 MEM 10000 XT @ WASM-RUN 1 = CHECK ;
: CHECK-FIELDS ['] RUN-FIELDS CATCH >R MEM 4 + @ = CHECK MEM @ = CHECK R> = CHECK ;
${tests.join('\n')}
." PASS float fields" CR BYE`;
if (!process.argv.includes('--prepare')) {
  run('arm', 'wasm-float-fields', ['web/wasm.fth'], forth, bytes, 30000).then(out => {
    assert.match(out, /PASS float fields/, out.slice(-400));
    console.log('PASS float fields', cases.length);
  }).catch(error => { console.error(error); process.exitCode = 1; });
}
