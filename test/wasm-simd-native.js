// Compare the native SIMD compiler with an independent WebAssembly runtime.
const assert = require('node:assert/strict');
const { run } = require('./paint');
const compiler = process.env.WASM_FTH || 'web/wasm.fth';
const cases = [], chunks = [];
let offset = 0;

function uleb(n) {
  const low = n & 127;
  return n > 127 ? [low | 128, ...uleb(n >>> 7)] : [low];
}

function vector(op, ...args) { return [0xfd, ...uleb(op), ...args]; }
function section(id, ...bytes) { return [id, ...uleb(bytes.length), ...bytes]; }

const loadA = [0x41, 1, ...vector(0, 0, 0)];
const loadB = [0x41, 25, ...vector(0, 0, 0)];
const lhs = Buffer.from('00112233445566778899aabbccddeeff', 'hex');
const rhs = Buffer.from('ff2233110000ffff88ffff8800112233', 'hex');
const floatsA = Buffer.from('00000000000000800000c07f000020c0', 'hex');
const floatsB = Buffer.from('00000080000000000000803f0000c040', 'hex');
const sqrtA = Buffer.from('0000803f000080400000104100008041', 'hex');

function add(name, expression, { left = lhs, right = rhs, result = 'v128', trap = false } = {}) {
  const stores = {
    v128: vector(0x0b, 0, 0),
    i32: [0x36, 0, 0],
    i64: [0x37, 0, 0],
  };
  const body = [0, 0x41, 49, ...expression, ...stores[result], 0x0b];
  const program = [
    0, 97, 115, 109, 1, 0, 0, 0,
    ...section(1, 1, 0x60, 1, 0x7f, 0),
    ...section(3, 1, 0),
    ...section(5, 1, 0, 1),
    ...section(7, 2, 1, 102, 0, 0, 1, 109, 2, 0),
    ...section(10, 1, ...uleb(body.length), ...body),
  ];
  const { m, f } = new WebAssembly.Instance(new WebAssembly.Module(Uint8Array.from(program))).exports;
  const buffer = Buffer.alloc(65, 0xa5);
  left.copy(buffer, 1);
  right.copy(buffer, 25);
  new Uint8Array(m.buffer).set(buffer);
  for (const argument of [0, 1]) {
    if (!trap) f(argument);
    const expected = trap ? buffer : Buffer.from(m.buffer, 0, buffer.length);
    cases.push({
      name, argument, trap,
      code: offset, size: body.length,
      input: offset + body.length, expected: offset + body.length + buffer.length,
    });
    chunks.push(Buffer.from(body), buffer, Buffer.from(expected));
    offset += body.length + buffer.length * 2;
  }
}

for (const op of [
  0x23, 0x27, 0x2d, 0x31, 0x37, 0x3b, 0x4e, 0x4f, 0x50, 0x51,
  0x65, 0x66, 0x6e, 0x6f, 0x70, 0x71, 0x72, 0x73, 0x77, 0x79, 0x7b,
  0x85, 0x8e, 0x8f, 0x90, 0x91, 0x92, 0x93, 0x95, 0x96, 0x98, 0x9b,
  0xae, 0xb1, 0xba, 0xbc, 0xbe,
]) add('binary-' + op.toString(16), [...loadA, ...loadB, ...vector(op)]);
for (const op of [0x41, 0x42, 0x43, 0x45, 0xe4, 0xe5, 0xe6, 0xe7, 0xea, 0xeb])
  add('float-' + op.toString(16), [...loadA, ...loadB, ...vector(op)], {
    left: op >= 0xe4 && op <= 0xe7 ? sqrtA : floatsA,
    right: op >= 0xe4 && op <= 0xe7 ? sqrtA : floatsB,
  });
add('sqrt', [...loadA, ...vector(0xe3)], { left: sqrtA });
add('not', [...loadA, ...vector(0x4d)]);
add('const', vector(0x0c, ...lhs));
add('shuffle', [...loadA, ...loadB, ...vector(0x0d, 16, 31, 11, 23, 12, 22, 26, 2, 18, 19, 0, 1, 4, 9, 5, 5)]);
for (const op of [0x8b, 0x8c, 0x8d, 0xab, 0xac, 0xad]) {
  add('shift-' + op.toString(16), [...loadA, 0x41, 35, ...vector(op)]);
}
for (const op of [0x11, 0x13]) {
  const source = op === 0x11 ? [0x41, 13] : [0x43, 0, 0, 0x80, 0x3f];
  add('splat-' + op.toString(16), [...source, ...vector(op)]);
}
add('splat-i64', [0x42, 0x7e, ...vector(0x12)]);
add('extract-i32', [...loadA, ...vector(0x1b, 3)], { result: 'i32' });
add('extract-i64', [...loadA, ...vector(0x1d, 1)], { result: 'i64' });
add('extract-f32', [...loadA, ...vector(0x1f, 2), 0xbc], { result: 'i32' });
add('replace-i32', [...loadA, 0x41, 13, ...vector(0x1c, 3)]);
add('replace-f32', [...loadA, 0x43, 0, 0, 0x80, 0x3f, ...vector(0x20, 2)]);
add('bitmask', [...loadA, ...vector(0xa4)], { result: 'i32' });
add('if v128 result', [0x20, 0, 0x04, 0x7b, ...loadA, 0x05, ...loadB, 0x0b]);
add('live vector below block', [...loadA, 0x20, 0, 0x04, 0x7b, ...loadA, 0x05, ...loadB, 0x0b, ...vector(0x51)]);
add('outer result moves across a discarded scalar', [0x02, 0x7b, 0x41, 3, ...loadA, 0x0c, 0, 0x0b]);
add('table returns a vector', [
  0x02, 0x7b, 0x02, 0x7b, ...loadA, 0x20, 0, 0x0e, 1, 1, 0, 0x0b,
  ...loadB, ...vector(0x51), 0x0b,
]);
add('drop a vector', [...loadB, 0x1a, ...loadA]);
add('vector bounds trap before store', [0x41, 0xFA, 1, ...vector(0, 0, 0)], { trap: true });

const hex = value => '0' + value.toString(16);
const forth = `HEX
50000000 PHYS CONSTANT MEMORY
CODE ENABLE-SIMD D2A00600 D5181040 D5033FDF ;
ENABLE-SIMD
VARIABLE EXPECTED VARIABLE ARGUMENT VARIABLE TRAP? VARIABLE RUNS#
: CHECK 0= IF ." FAIL " RUNS# @ U. CR BYE THEN ;
: SAME-OUTPUT ( -- flag )
  41 FOR
    41 R@ - DUP MEMORY + C@ SWAP EXPECTED @ + C@ =
    0= IF R> DROP 0 EXIT THEN
  NEXT -1 ;
: PROBE ( code size input expected arg trap -- )
  1 RUNS# +! TRAP? ! ARGUMENT ! DATA + EXPECTED !
  DATA + MEMORY 41 MOVE
  SWAP DATA + SWAP 1 0 WASM-BODY
  MEMORY 100 WF-MEMORY ARGUMENT @ WF-LOCALS !
  WF-LOCALS SWAP EXECUTE DROP
  WF-OK? TRAP? @ IF 0 ELSE -1 THEN = CHECK
  SAME-OUTPUT CHECK ;
${cases.map(c => [c.code, c.size, c.input, c.expected, c.argument, +c.trap].map(hex).join(' ') + ' PROBE').join('\n')}
DECIMAL ." PASS " RUNS# @ . CR BYE`;
run('arm', 'wasm-simd-native', [compiler], forth, Buffer.concat(chunks), 30000).then(out => {
  console.log(out.trim());
  const failed = /FAIL ([\dA-F]+)/.exec(out);
  if (failed) console.error(cases[parseInt(failed[1], 16) - 1]);
  assert.match(out, new RegExp(`PASS ${cases.length}\\b`));
}).catch(error => { console.error(error); process.exitCode = 1; });
