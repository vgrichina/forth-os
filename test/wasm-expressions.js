'use strict';

const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const { run } = require('./paint');

const ops = ['eq', 'ne', 'lt_s', 'lt_u', 'gt_s', 'gt_u', 'le_s', 'le_u', 'ge_s', 'ge_u'];
const bodies = [];
for (const [left, opA] of ops.entries()) {
  for (const [right, opB] of ops.entries()) {
    for (const logic of ['and', 'or']) {
      const constant = (left + right) % 2 ? 31 : 61439;
      bodies.push(`
        local.get $a i32.const ${left % 2 ? -1 : 0} i32.${opA}
        local.get $b i32.const ${constant} i32.${opB} i32.${logic}
        if
          local.get $out i32.const 11 i32.add local.set $out
        else
          local.get $out i32.const 17 i32.xor local.set $out
        end`);
    }
  }
}
for (const shift of ['shl', 'shr_s', 'shr_u']) {
  for (const alu of ['add', 'sub', 'xor']) {
    for (const count of [-1, 3, 32]) {
      bodies.push(`
        local.get $a local.get $b i32.const ${count} i32.${shift}
        i32.${alu} i32.const 65535 i32.and local.set $out
        local.get $out local.set $a`);
    }
  }
}
const wat = `(module ${bodies.map((body, index) => `
  (func (export "k${index}") (param $a i32) (param $b i32) (param $n i32) (result i32)
    (local $out i32)
    loop $again
      ${body}
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $out)`).join('\n')})`;
fs.mkdirSync('build', { recursive: true });
fs.writeFileSync('build/exprcheck.wat', wat);
execFileSync('wat2wasm', ['build/exprcheck.wat', '-o', 'build/exprcheck.wasm']);
const wasm = fs.readFileSync('build/exprcheck.wasm');
const api = new WebAssembly.Instance(new WebAssembly.Module(wasm)).exports;
const values = [-2147483648, -1, 0, 1, 31, 61439, 2147483647];
const rows = Buffer.alloc(bodies.length * values.length ** 2 * 16);
let at = 0;
for (const [index] of bodies.entries()) {
  for (const a of values) {
    for (const b of values) {
      const n = a === 31 && b === -1 ? 1025 : 2;
      for (const v of [a, b, n, api['k' + index](a, b, n)]) {
        rows.writeUInt32LE(v >>> 0, at);
        at += 4;
      }
    }
  }
}
const padding = Buffer.alloc(-wasm.length & 3);
const hex = n => '0' + n.toString(16);
const forth = `HEX
DATA ${hex(wasm.length)} WASM-INSTANCE CONSTANT ED-MODULE
DATA ${hex(wasm.length + padding.length)} + CONSTANT ED-INITIAL
VARIABLE ED-XT VARIABLE ED-ROW VARIABLE ED-COUNT
: ED-ONE
  ED-ROW @ DUP 3 0 0 ED-XT @ WASM-RUN OVER C + @ = WF-ASSERT
  10 + ED-ROW ! 1 ED-COUNT +! ;
: ED-MODE
  WF-EXPRESSIONS ! ED-INITIAL ED-ROW !
  ${hex(bodies.length)} FOR
    ED-MODULE ${hex(bodies.length)} R@ - WASM-FUNCTION ED-XT !
    ${hex(values.length ** 2)} FOR ED-ONE NEXT
  NEXT ;
0 ED-MODE -1 ED-MODE
." VERIFIED " ED-COUNT @ U. CR BYE`;
run('arm', 'wasm-expr-check', ['web/wasm.fth'], forth,
  Buffer.concat([wasm, padding, rows]), 120000).then(out => {
  const result = out.match(/^VERIFIED ([0-9A-F]+)\s*$/m);
  assert.ok(result, out.slice(-1200));
  assert.equal(parseInt(result[1], 16), 2 * rows.length / 16);
  console.log(`PASS ${2 * rows.length / 16} condition and shift results with both emitters`);
}).catch(error => { console.error(error); process.exitCode = 1; });
