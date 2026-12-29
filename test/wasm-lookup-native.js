// Compare compiled constant-return lookups with the standard Wasm runtime.
const assert = require('node:assert/strict');
const { run } = require('./paint');

function number(n) {
  const bytes = [];
  n |= 0;
  for (;;) {
    const byte = n & 127;
    n >>= 7;
    const done = n === 0 && !(byte & 64) || n === -1 && !!(byte & 64);
    bytes.push(byte | (done ? 0 : 128));
    if (done) return bytes;
  }
}
function unsigned(n) {
  return n < 128 ? [n] : [128 | n & 127, ...unsigned(n >>> 7)];
}
const int = n => [0x41, ...number(n)];
const key = (n, op = 0x46) => [0x20, 0, ...int(n), op];
const arm = value => [4, 0x40, ...int(value), 0x0f, 0x0b];
function equality(keys, value) {
  return [...key(keys[0]), ...keys.slice(1).flatMap(n => [...key(n), 0x72]), ...arm(value)];
}
const guarded = [
  ...equality([7, 9], 0x12345678),
  ...equality([0, 1], 1234567),
  ...equality([2], 9876543),
  ...equality([3, 4, 7], 0x83ffff00),
  ...equality([5], -1),
];
// A nonzero bias, an interval that crosses a byte boundary and the
// signed boundary, and a final interval ending at UINT32_MAX.
const ranges = [2907, 0x7ffffffb, -10];
const biased = base => [
  ...equality([base + 7, base + 9], 0x12345678),
  ...equality([base, base + 1], -456),
  ...equality([base + 2, base + 7], 234),
  ...equality([base + 4], 0),
];
const bodies = [
  [0, ...guarded, ...key(8, 0x4f), ...arm(44), ...int(70), 0x0b],
  [0, 0x20, 0, 0x10, 0, 0x0b],
  [0, ...guarded, ...int(-9), 0x0b],
  [0, 0x20, 0, 0x10, 2, 0x0b],
  [0, ...guarded, ...equality([200], 9), ...int(-6), 0x0b],
  [0, 0x20, 0, 0x10, 4, 0x0b],
  [0, ...guarded, ...key(3, 0x4f), ...arm(55), ...equality([8], 6), ...int(4), 0x0b],
  [0, 0x20, 0, 0x10, 6, 0x0b],
  // Keep checking real calls as well as the new scalar inline fallback.
  // Repeated cases preserve the result but exceed the small-body limit.
  [0, ...guarded, ...guarded, ...guarded, ...guarded, ...equality([200], 9), ...int(-6), 0x0b],
  [0, 0x20, 0, 0x10, 8, 0x0b],
  [0, ...guarded, ...guarded, ...guarded, ...guarded, ...key(3, 0x4f), ...arm(55), ...equality([8], 6), ...int(4), 0x0b],
  [0, 0x20, 0, 0x10, 10, 0x0b],
  ...ranges.flatMap((base, i) => [
    [0, ...biased(base), ...int(-77), 0x0b],
    [0, 0x20, 0, 0x10, 12 + i * 2, 0x0b],
  ]),
  [0, ...biased(2907), ...equality([2907 + 256], 42), ...int(7), 0x0b],
  [0, ...biased(2907), ...key(2917, 0x4f), ...arm(42), ...int(7), 0x0b],
];
const section = (id, bytes) => [id, ...unsigned(bytes.length), ...bytes];
const wasm = [
  0, 97, 115, 109, 1, 0, 0, 0,
  ...section(1, [1, 0x60, 1, 0x7f, 1, 0x7f]),
  ...section(3, [bodies.length, ...bodies.map(() => 0)]),
  ...section(7, [7, ...[1, 3, 5, 7, 13, 15, 17].flatMap((id, i) => [1, 97 + i, 0, id])]),
  ...section(10, [bodies.length, ...bodies.flatMap(body => [...unsigned(body.length), ...body])]),
];
const oracle = new WebAssembly.Instance(new WebAssembly.Module(Uint8Array.from(wasm))).exports;
const hex = value => '0' + (value >>> 0).toString(16);
let offset = 0;
const declarations = bodies.map((body, index) => {
  const desc = [offset, body.length, index].map(hex).join(' ') + ' DESCRIBE';
  offset += body.length;
  return desc;
});
const selectors = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 31, 200, 255, 256, -1, -2147483648, 2147483647,
  ...ranges.flatMap(base => [-256, -1, 0, 1, 2, 3, 4, 7, 8, 9, 10, 256].map(i => base + i))];
const checks = Object.entries(oracle).flatMap(([name, f]) => selectors.map(n =>
  `${hex(n)} SETUP WF-LOCALS FN-${name.toUpperCase()} EXECUTE ${hex(f(n))} = CHECK WF-OK? -1 = CHECK`
));
const forth = `HEX NATIVE-ON
VARIABLE COUNT#
: CHECK 1 COUNT# +! 0= IF ." FAIL " COUNT# @ U. CR BYE THEN ;
: DESCRIBE ( offset bytes index -- )
  10 * WF-FUNCS + >R R@ C + ! DATA + R@ 8 + ! 1 R@ ! 1 R> 4 + ! ;
: COMPILE-FN ( index sites -- xt )
  >R WF-SEPARATE WF-SITES @ R> = CHECK ALIGN DP @ WF-BYTES ALLOT DUP WF-PUBLISH ;
: SETUP ( arg -- )
  WF-LOCALS 158 + ! 0 WF-LOCALS 15C + ! 0 0 WF-MEMORY ;
0 WF-INDEXED ! ${hex(bodies.length)} WF-FUNC# ! 0 WF-NF !
${declarations.join('\n')}
1 0 COMPILE-FN CONSTANT FN-A
3 0 COMPILE-FN CONSTANT FN-B
4 WF-FUNC WF-LUT-TRY 0= CHECK 6 WF-FUNC WF-LUT-TRY 0= CHECK
5 0 COMPILE-FN CONSTANT FN-C
7 0 COMPILE-FN CONSTANT FN-D
9 1 COMPILE-FN DROP B 1 COMPILE-FN DROP
0C WF-FUNC WF-LUT-TRY CHECK 0D 0 COMPILE-FN CONSTANT FN-E
0E WF-FUNC WF-LUT-TRY CHECK 0F 0 COMPILE-FN CONSTANT FN-F
10 WF-FUNC WF-LUT-TRY CHECK 11 0 COMPILE-FN CONSTANT FN-G
12 WF-FUNC WF-LUT-TRY 0= CHECK 13 WF-FUNC WF-LUT-TRY 0= CHECK
${checks.join('\n')}
DECIMAL ." PASS " COUNT# @ . CR BYE`;
run('arm', 'wasm-lookup-native', ['web/wasm.fth'], forth, Buffer.from(bodies.flat()), 20000).then(out => {
  console.log(out.trim());
  assert.match(out, new RegExp(`PASS ${16 + checks.length * 2}\\b`));
}).catch(error => { console.error(error); process.exitCode = 1; });
