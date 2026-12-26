// Exercises the native Wasm emitter directly on ARM64.
const assert = require('node:assert/strict');
const { run } = require('./paint');
const compiler = process.env.WASM_FTH || 'web/wasm.fth';
const parts = [], cases = [];
const uint = value => BigInt.asUintN(64, BigInt(value));
const hex = value => '0' + BigInt.asUintN(32, BigInt(value)).toString(16);
const initial = 0x123456789abcab80n;

function i64(value) {
  const bytes = [0x42];
  value = BigInt.asIntN(64, value);
  for (;;) {
    const low = Number(value & 127n);
    value >>= 7n;
    const end = value === 0n && !(low & 64) || value === -1n && !!(low & 64);
    bytes.push(low | (end ? 0 : 128));
    if (end) return bytes;
  }
}

function add(body, { reason = -1, result = 0n, memory = initial, address = 0, place = address } = {}) {
  const at = parts.reduce((n, b) => n + b.length, 0);
  const bytes = Buffer.from([0, ...body, 0x0b]);
  parts.push(bytes);
  const args = [at, bytes.length, reason, result, address, place, memory, memory >> 32n];
  cases.push(args.map(hex).join(' ') + ' PROBE');
}

function integerResult(body, result, opts = {}) {
  add([...body, 0xa7], { ...opts, result });
  add([...body, ...i64(32n), 0x88, 0xa7], { ...opts, result: uint(result) >> 32n });
}

for (const op of [0x7f, 0x80, 0x81, 0x82]) {
  const signed = op & 1, remainder = op >= 0x81;
  for (const [a, b] of [
    [42n, 0n], [-(1n << 63n), -1n], [-(1n << 63n), 1n],
    [-0x100000001n, 0x100000000n], [0x12345678ab12n, -13n],
    [-26n, -3n], [-1n, 4n], [0x100000000n, 0x100000000n],
  ]) {
    const body = [...i64(a), ...i64(b), op];
    if (b === 0n || op === 0x7f && a === -(1n << 63n) && b === -1n) {
      add([...body, 0xa7], { reason: b === 0n ? -2 : -3 });
      continue;
    }
    const left = signed ? a : uint(a), right = signed ? b : uint(b);
    integerResult(body, remainder ? left % right : left / right);
  }
}

for (const [op, width, signed] of [
  [0x30, 1, true], [0x31, 1, false], [0x32, 2, true], [0x33, 2, false],
  [0x34, 4, true], [0x35, 4, false],
]) {
  const logWidth = Math.log2(width), place = 0x100 - width, address = place - 1;
  const body = [0x20, 0, op, logWidth, 1];
  const expected = signed ? BigInt.asIntN(width * 8, initial) : BigInt.asUintN(width * 8, initial);
  integerResult(body, expected, { address, place });
  add([...body, 0xa7], { reason: 0, address: address + 1 });
}

for (const [op, width] of [[0x3c, 1], [0x3d, 2], [0x3e, 4]]) {
  const value = 0xfedcba9876543210n;
  const mask = (1n << BigInt(width * 8)) - 1n;
  const place = 0x100 - width, address = place - 1;
  const body = [0x20, 0, ...i64(value), op, Math.log2(width), 1, 0x41, 0];
  add(body, { address, place, memory: (initial & ~mask) | (value & mask) });
  add(body, { reason: 0, address: address + 1 });
}

for (const [op, bits] of [[0xc2, 8], [0xc3, 16], [0xc4, 32]]) {
  integerResult([...i64(initial), op], BigInt.asIntN(bits, initial));
}

const forth = `HEX
50000000 PHYS CONSTANT BANK
VARIABLE HI VARIABLE LO VARIABLE PLACE VARIABLE ADDRESS VARIABLE WANT VARIABLE STATUS VARIABLE XT VARIABLE RUNS#
: ASSERT-TEST 0= IF ." ASSERT FAILED " RUNS# @ U. CR BYE THEN ;
: PROBE
  HI ! LO ! PLACE ! ADDRESS ! WANT ! STATUS !
  SWAP DATA + SWAP 1 1 WASM-BODY XT !
  1 RUNS# +!
  9ABCAB80 BANK PLACE @ + ! 12345678 BANK PLACE @ + 4 + !
  ADDRESS @ WF-LOCALS ! BANK 100 WF-MEMORY WF-LOCALS XT @ EXECUTE
  WF-OK? STATUS @ = ASSERT-TEST STATUS @ -1 = IF WANT @ = ASSERT-TEST ELSE DROP THEN
  BANK PLACE @ + @ LO @ = ASSERT-TEST BANK PLACE @ + 4 + @ HI @ = ASSERT-TEST ;
${cases.join('\n')}
DECIMAL ." PASS " RUNS# @ . CR BYE`;
run('arm', 'wasm-i64-native', [compiler], forth, Buffer.concat(parts), 20000).then(out => {
  console.log(out.trim());
  assert.match(out, new RegExp(`PASS ${cases.length}\\b`));
}).catch(error => { console.error(error); process.exitCode = 1; });
