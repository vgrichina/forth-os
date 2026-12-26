#!/usr/bin/env node
// Execute the browser's ARM64 burst word on raw Wasm records and values.
const fs = require('node:fs');
const assert = require('node:assert/strict');
const { run } = require('./paint.js');

const engine = fs.readFileSync('web/js64.fth', 'utf8');
const native = engine.match(/^CODE WX-BURST-MEM\s[^;]+;/m)[0];
const fp = engine.match(/^CODE FP-ON .*;/m)[0];
const wrappers = engine.match(/^: WX-BURST \(.*\n\s*0 SWAP WX-BURST-MEM ;/m)[0];
const u32 = n => Number(BigInt.asUintN(32, n));
const low = n => u32(n);
const high = n => u32(n >> 32n);
const hex = n => '0' + (n >>> 0).toString(16).toUpperCase();

const pairs = [
  [0n, 32n], [-1n, 33n], [0x80000000n, -1n], [-1073741825n, -1n],
  [0x8000000000000000n, -1n], [-0x4000000000000001n, -1n],
  [0x0102030405060708n, 66n], [-0x0102030405060708n, -0x07060504n],
  [0xFEDCBA9876543210n, 0n], [1n, 16n], [0x7FFFFFFFn, 0x80000000n],
];
const widthSign = (bits, n) => BigInt.asIntN(bits, n);
const widthBits = (bits, n) => BigInt.asUintN(bits, n);
const relation = [
  (s, t) => s === t, (s, t) => s !== t, (s, t) => s < t, (s, t, u, v) => u < v,
  (s, t) => s > t, (s, t, u, v) => u > v, (s, t) => s <= t, (s, t, u, v) => u <= v,
  (s, t) => s >= t, (s, t, u, v) => u >= v,
];
function integerOp(bits, i, s, t, u, v) {
  const min = -(1n << BigInt(bits - 1)), sh = v % BigInt(bits), other = BigInt(bits) - sh;
  switch (i) {
    case 0: return u + v;
    case 1: return u - v;
    case 2: return u * v;
    case 3: return !t || s === min && t === -1n ? null : s / t;
    case 4: return v ? u / v : null;
    case 5: return t ? s % t : null;
    case 6: return v ? u % v : null;
    case 7: return u & v;
    case 8: return u | v;
    case 9: return u ^ v;
    case 10: return u << sh;
    case 11: return s >> sh;
    case 12: return u >> sh;
    case 13: return (u << sh) | (u >> other);
    case 14: return (u >> sh) | (u << other);
  }
}
const columns = [];
const append = (opcode, n, a, b, bits, result) => columns.push(opcode, n, low(a), high(a),
  low(b), high(b), result === null ? 0 : 1, low(result ?? 0n), high(result ?? 0n), bits);
for (const bits of [32, 64]) for (const [a, b] of pairs) {
  const params = [widthSign(bits, a), widthSign(bits, b), widthBits(bits, a), widthBits(bits, b)];
  relation.forEach((fn, i) => append((bits === 32 ? 0x46 : 0x51) + i, 2, a, b, 32, BigInt(fn(...params))));
  for (let i = 0; i < 15; i++) append((bits === 32 ? 0x6a : 0x7c) + i, 2, a, b, bits, integerOp(bits, i, ...params));
  const u = widthBits(bits, a);
  const bin = u.toString(2);
  const clz = u ? bits - bin.length : bits;
  const ctz = u ? bin.length - bin.lastIndexOf('1') - 1 : bits;
  const popcnt = bin.replaceAll('0', '').length;
  [clz, ctz, popcnt].forEach((n, i) => append((bits === 32 ? 0x67 : 0x79) + i, 1, a, 0n, bits, BigInt(n)));
  append(bits === 32 ? 0x45 : 0x50, 1, a, 0n, 32, BigInt(u === 0n));
}
for (const [op, bits] of [[0xc0, 8], [0xc1, 16], [0xc2, 8], [0xc3, 16], [0xc4, 32]]) {
  for (const a of [0x12345678n, 0x80008080n, -1n]) append(op, 1, a, 0n, op < 0xc2 ? 32 : 64, widthSign(bits, a));
}
const data = Buffer.alloc(columns.length * 4);
columns.forEach((n, i) => data.writeUInt32LE(n >>> 0, i * 4));

const checks = `
ALIGN CREATE PROGRAM 0A00 ALLOT CREATE VALUES 100 ALLOT CREATE CTRL 100 ALLOT
CREATE MEMORY-TEST 40 ALLOT CREATE GLOBALS 20 ALLOT CREATE NARROW 8 ALLOT
CREATE CONTEXT 18 ALLOT VARIABLE SP-TEST VARIABLE FP-TEST VARIABLE CASE-AT VARIABLE CASE-N VARIABLE LENGTH-TEST
: CHECK ( flag -- ) 0= IF ." FAIL " CASE-N @ U. CR BYE THEN ;
: OP ( n -- ) PROGRAM ! ;
: RECORD! ( op a b c index -- ) 5 LSHIFT PROGRAM + >R R@ 0C + ! R@ 8 + ! R@ 4 + ! R> ! ;
: SETUP ( -- )
  PROGRAM 0A00 ERASE VALUES 100 ERASE CTRL 100 ERASE
  0 SP-TEST ! 1 FP-TEST ! 2 LENGTH-TEST ! 0 CASE-N !
  MEMORY-TEST CONTEXT ! 40 CONTEXT 4 + ! GLOBALS CONTEXT 8 + ! 2 CONTEXT 0C + !
  NARROW CONTEXT 10 + ! 2 CONTEXT 14 + ! ;
: BURST ( pc -- pc' )
  >R PROGRAM LENGTH-TEST @ VALUES 10 0 CTRL 10 FP-TEST SP-TEST CONTEXT R> WX-BURST-MEM ;
: WITHOUT-CONTEXT ( pc -- pc' )
  >R PROGRAM LENGTH-TEST @ VALUES 10 0 CTRL 10 FP-TEST SP-TEST R> WX-BURST ;
: WHICH ( offset -- value ) CASE-AT @ + @ ;
: CHECK-CASE ( -- )
  0 WHICH OP 4 WHICH SP-TEST !
  8 WHICH VALUES ! 0C WHICH VALUES 4 + !
  10 WHICH VALUES 10 + ! 14 WHICH VALUES 14 + !
  0 BURST 18 WHICH = CHECK
  18 WHICH IF
    SP-TEST @ 1 = CHECK VALUES @ 1C WHICH = CHECK
    24 WHICH 40 = IF VALUES 4 + @ 20 WHICH = CHECK THEN
  ELSE
    SP-TEST @ 4 WHICH = CHECK
    VALUES @ 8 WHICH = CHECK VALUES 4 + @ 0C WHICH = CHECK
    VALUES 10 + @ 10 WHICH = CHECK VALUES 14 + @ 14 WHICH = CHECK
  THEN ;
: ARITHMETIC ( -- )
  SETUP DATA CASE-AT !
  ${hex(columns.length / 10)} FOR 1 CASE-N +! CHECK-CASE 28 CASE-AT +! NEXT ;
: ONE-LOAD ( opcode at -- ) VALUES ! OP 1 SP-TEST ! 0 BURST 1 = CHECK SP-TEST @ 1 = CHECK ;
: ONE-STORE ( opcode at -- ) VALUES ! OP 2 SP-TEST ! 0 BURST 1 = CHECK SP-TEST @ 0= CHECK ;
: MEMORY-OPS ( -- )
  SETUP A000 CASE-N ! MEMORY-TEST 40 ERASE
  1234FE80 MEMORY-TEST 3 + ! 09876543 MEMORY-TEST 7 + ! 3 PROGRAM 4 + !
  2C 0 ONE-LOAD VALUES @ FFFFFF80 = CHECK VALUES 0C + @ -1 = CHECK
  2D 0 ONE-LOAD VALUES @ 80 = CHECK VALUES 0C + @ 0= CHECK
  2E 0 ONE-LOAD VALUES @ FFFFFE80 = CHECK
  2F 0 ONE-LOAD VALUES @ FE80 = CHECK
  29 0 ONE-LOAD VALUES @ 1234FE80 = CHECK VALUES 4 + @ 09876543 = CHECK
  0 PROGRAM 4 + ! 12345678 VALUES 10 + ! 09876543 VALUES 14 + !
  37 1 ONE-STORE MEMORY-TEST 1+ @ 12345678 = CHECK MEMORY-TEST 5 + @ 09876543 = CHECK
  3C 0 ONE-STORE MEMORY-TEST C@ 78 = CHECK
  3D 0 ONE-STORE MEMORY-TEST @ FFFF AND 5678 = CHECK
  3E 0 ONE-STORE MEMORY-TEST @ 12345678 = CHECK
  29 OP 1 SP-TEST ! 39 VALUES ! 0 BURST 0= CHECK SP-TEST @ 1 = CHECK VALUES @ 39 = CHECK
  -1 PROGRAM 4 + ! 1 VALUES ! 0 BURST 0= CHECK SP-TEST @ 1 = CHECK VALUES @ 1 = CHECK
  37 OP 2 SP-TEST ! 1 VALUES ! 0 BURST 0= CHECK SP-TEST @ 2 = CHECK
  MEMORY-TEST @ 12345678 = CHECK
  0 PROGRAM 4 + ! 0 WITHOUT-CONTEXT 0= CHECK SP-TEST @ 2 = CHECK
  3F OP 0 SP-TEST ! 20000 CONTEXT 4 + ! 0 BURST 1 = CHECK VALUES @ 2 = CHECK
  23 OP 0 SP-TEST ! 9 GLOBALS ! 0 BURST 1 = CHECK VALUES @ 9 = CHECK
  24 OP 2 PROGRAM 8 + ! 42 VALUES ! 0 BURST 1 = CHECK NARROW @ 42 = CHECK
  23 OP 0 BURST 1 = CHECK VALUES @ 42 = CHECK
  2 PROGRAM 4 + ! 0 BURST 0= CHECK SP-TEST @ 1 = CHECK NARROW @ 42 = CHECK ;
: FLOW-OPS ( -- )
  SETUP B000 CASE-N ! 7 LENGTH-TEST !
  4 0 6 4 0 RECORD! 41 0 0 0 1 RECORD! 1 PROGRAM 30 + !
  1A 0 0 0 2 RECORD! 5 0 0 0 3 RECORD! 41 0 0 0 4 RECORD! 2 PROGRAM 90 + !
  1A 0 0 0 5 RECORD! 1 0 0 0 6 RECORD!
  1 SP-TEST ! 1 VALUES ! 0 BURST 7 = CHECK SP-TEST @ 0= CHECK FP-TEST @ 1 = CHECK
  1 SP-TEST ! 0 VALUES ! 0 BURST 7 = CHECK SP-TEST @ 0= CHECK FP-TEST @ 2 = CHECK
  0B 0 0 0 6 RECORD! 7 PROGRAM 8 + ! 8 LENGTH-TEST ! 1 FP-TEST ! 1 SP-TEST ! 0 VALUES ! 0 BURST 7 = CHECK FP-TEST @ 1 = CHECK
  1 SP-TEST ! 0 VALUES ! -1 PROGRAM 0C + ! 0 BURST 0= CHECK SP-TEST @ 1 = CHECK FP-TEST @ 1 = CHECK
  4 PROGRAM 0C + ! 10000 PROGRAM 4 + ! 0 BURST 0= CHECK SP-TEST @ 1 = CHECK FP-TEST @ 1 = CHECK ;
: WATCHDOG-OPS ( -- )
  SETUP C000 CASE-N !
  50 DUP LENGTH-TEST ! FOR 1 PROGRAM R@ 1- 5 LSHIFT + ! NEXT
  0 BURST DUP 3F = CHECK BURST 50 = CHECK
  SP-TEST @ 0= CHECK FP-TEST @ 1 = CHECK
  4 LENGTH-TEST ! 3 0 3 0 0 RECORD! 0C 0 0 0 1 RECORD!
  0 BURST DUP 1 = CHECK BURST 1 = CHECK FP-TEST @ 2 = CHECK ;
ARITHMETIC MEMORY-OPS FLOW-OPS WATCHDOG-OPS ." WX-BURST OK" CR BYE
`;

run('arm', 'wasm-burst', [], fp + '\nFP-ON\n' + native + '\n' + wrappers + checks, data, 15000).then(output => {
  assert.match(output, /WX-BURST OK/);
  console.log('ARM64 Wasm burst arithmetic, memory, bounds, control and watchdog checks passed');
}).catch(error => {
  console.error(error);
  process.exitCode = 1;
});
