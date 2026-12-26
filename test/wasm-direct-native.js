// Exercise scalar leaves inlined by the separate native compiler.
const assert = require('node:assert/strict');
const { run } = require('./paint');
const compiler = process.env.WASM_FTH || 'web/wasm.fth';

const i64 = value => {
  const bytes = [0x42];
  for (;;) {
    const low = Number(value & 127n);
    value >>= 7n;
    const end = value === 0n && !(low & 64);
    bytes.push(low | (end ? 0 : 128));
    if (end) return bytes;
  }
};
const values = n => Array.from({ length: n }, (_, i) => (0x100000000n << BigInt(i)) + BigInt(i + 1));
const saved = n => [0, ...values(n).flatMap(i64), 0x10, 6, ...Array(n - 1).fill(0x85), 0x0b];

const bodies = [
  [0, 0x23, 0, 0x41, 2, 0x6a, 0x0b],
  [0, 0x20, 0, 0x10, 0, 0x6a, 0x0b],
  [0, 0x20, 0, 0x28, 0, 1, 0x0b],
  [0, 0x20, 0, 0x10, 2, 0x0b],
  // Run some recognized instructions, then enter a loop that must retain
  // its own compiled activation and watchdog checkpoint.
  [0, 0x20, 0, 0x24, 0, 0x03, 0x40, 0x0b, 0x41, 42, 0x0b],
  [0, 0x20, 0, 0x10, 4, 0x0b],
  [0, 1, 0x0b], saved(4), saved(5), saved(15),
  [1, 2, 0x7f, 0x20, 1, 0x20, 0, 0x6a, 0x21, 1,
    0x20, 1, 0x41, 2, 0x6a, 0x22, 2, 0x20, 0, 0x20, 1, 0x1b, 0x0b],
  [0, 0x41, 5, 0x20, 0, 0x10, 10, 0x6a, 0x0b],
];
let start = 0;
const descriptors = bodies.map((body, i) => {
  const line = `0${start.toString(16)} 0${body.length.toString(16)} ${i > 0 && i < 6 || i >= 10 ? 1 : 0} ${i === 6 ? 0 : 1} ${i.toString(16)} DESCRIBE`;
  start += body.length;
  return line;
});

const forth = `HEX NATIVE-ON
50000000 PHYS CONSTANT MEMORY
CREATE TEST-GLOBALS 4 ALLOT CREATE TEST-FLAGS FF C, ALIGN
VARIABLE RUNS#
: CHECK 1 RUNS# +! 0= IF ." FAIL " RUNS# @ U. CR BYE THEN ;
: DESCRIBE ( offset bytes args results id -- )
  10 * WF-FUNCS + >R R@ 4 + ! R@ ! R@ C + ! DATA + R> 8 + ! ;
: MAKE-IT ( id sites -- xt )
  >R WF-SEPARATE WF-SITES @ R> = CHECK
  ALIGN DP @ WF-BYTES ALLOT DUP WF-PUBLISH ;
: SETUP ( arg -- )
  WF-LOCALS 158 + ! 0 WF-LOCALS 15C + !
  TEST-GLOBALS WF-LOCALS 150 + !
  MEMORY 100 WF-MEMORY ;
: CHECK-SPILLS ( id lo hi -- )
  >R >R 1 MAKE-IT
  0 SETUP WF-LOCALS OVER EXECUTE 1 = CHECK WF-OK? 1 = CHECK
  0 SETUP WF-LOCALS SWAP WF-OFFSETS @ + C + EXECUTE DROP
  WF-OK? -1 = CHECK WF-LOCALS @ R> = CHECK WF-LOCALS 4 + @ R> = CHECK ;
C WF-FUNC# ! 0 WF-INDEXED ! 0 WF-IMPORTS ! -1 WF-HAS-MEM !
1 WF-G# ! TEST-FLAGS WF-GT !
${descriptors.join('\n')}
1 0 MAKE-IT CONSTANT ADD-GLOBAL
3 0 MAKE-IT CONSTANT LOAD-MEM
5 1 MAKE-IT CONSTANT CALL-LOOP
7 TEST-GLOBALS ! 21 SETUP WF-LOCALS ADD-GLOBAL EXECUTE 2A = CHECK
WF-OK? -1 = CHECK
12345678 MEMORY 3 + ! 2 SETUP WF-LOCALS LOAD-MEM EXECUTE 12345678 = CHECK
FE SETUP WF-LOCALS LOAD-MEM EXECUTE DROP WF-OK? 0= CHECK
2A SETUP WF-LOCALS CALL-LOOP EXECUTE 1 = CHECK WF-OK? 1 = CHECK
TEST-GLOBALS @ 7 = CHECK
${[4, 5, 15].map((n, i) => {
  const xor = values(n).reduce((a, b) => a ^ b);
  return `${7 + i} 0${(xor & 0xffffffffn).toString(16)} 0${(xor >> 32n).toString(16)} CHECK-SPILLS`;
}).join('\n')}
B 0 MAKE-IT CONSTANT LOCALS-CALL
0 SETUP WF-LOCALS LOCALS-CALL EXECUTE 5 = CHECK
5 SETUP WF-LOCALS LOCALS-CALL EXECUTE C = CHECK
-1 SETUP WF-LOCALS LOCALS-CALL EXECUTE 6 = CHECK
DECIMAL ." PASS " RUNS# @ . CR BYE`;
run('arm', 'wasm-direct-native', [compiler], forth, Buffer.from(bodies.flat()), 20000).then(out => {
  console.log(out.trim());
  assert.match(out, /PASS 32\b/);
}).catch(error => { console.error(error); process.exitCode = 1; });
