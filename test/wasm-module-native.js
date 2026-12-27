// Execute separately compiled Wasm bodies on ARM64, including the browser frame ABI.
const assert = require('node:assert/strict');
const { run } = require('./paint');

const bodies = [], fixtures = [];
function body(name, code, args = 0) {
  const bytes = Buffer.from([0, ...code, 0x0b]);
  const offset = bodies.reduce((sum, value) => sum + value.length, 0);
  bodies.push(bytes);
  fixtures.push(`${offset.toString(16)} ${bytes.length.toString(16)} ${args} COMPILE-FUNCTION CONSTANT ${name}`);
}

function uleb(n) {
  const head = n & 127;
  return n > 127 ? [head | 128, ...uleb(n >>> 7)] : [head];
}

function sleb(n) {
  return n < 64 ? [n] : [n & 127 | 128, ...sleb(n >> 7)];
}

const table = [];
for (let i = 0; i < 257; i++) table.push(0x02, 0x40);
table.push(0x20, 0, 0x0e, ...uleb(257));
for (let i = 0; i <= 257; i++) table.push(...uleb(i % 257));
for (let i = 0; i < 257; i++) table.push(0x0b, 0x41, ...sleb(i), 0x0f);

body('DISPATCH', [...Array(4200).fill(1), ...table], 1);
// Short switches use unsigned comparisons. Mix repeated targets with
// several distinct labels and exercise the transition to a jump table.
const switches = [];
for (let n = 0; n <= 6; n++) {
  const arms = Array.from({ length: n }, (_, i) => [2, 0, 2, 1, 3, 1][i]);
  body('SELECT-' + n, [
    ...Array(4).fill([2, 64]).flat(), 32, 0, 14, n, ...arms, 3,
    ...[0, 1, 2, 3].flatMap(i => [11, 65, i, 15]),
  ], 1);
  for (const i of [-1, 0, 1, 2, 3, 4, 5, 6, 0x80000000]) {
    const input = '0' + (i >>> 0).toString(16);
    switches.push('SELECT-' + n + ' ' + input + ' 0 RUN-FUNCTION 0= SWAP ' + (arms[i] ?? 3) + ' = AND CHECK');
  }
}
// More targets than fit a CMP immediate. The default after the final
// return is unreachable, but still has a signed immediate to decode.
body('BIG-TABLE', [2,64,2,64,32,0,14,...uleb(5093),
  ...Array(5093).fill(0),1,11,65,7,15,11,65,9,15,65,127], 1);
// At 15 live operands an additional local and its comparison can still
// feed an ALU instruction. Fold ADD and SUB at the end as well.
body('DEEP-CMP', [...Array(15).fill([65,0]).flat(),
  32,0,65,...sleb(95),70,114,...Array(14).fill(114),
  65,...sleb(4095),106,65,...sleb(4094),107], 1);
body('I32-BITS', [0x20, 0, 0x69], 1);
body('I64-BITS', [0x20, 0, 0x7b, 0xa7], 1);
body('GET-I64', [0x23, 0]);
body('SET-I64', [0x20, 0, 0x24, 0, 0x23, 0], 1);
body('SET-F32', [0x20, 0, 0x24, 1, 0x23, 1], 1);
body('GET-F64', [0x23, 2]);

const forth = `HEX
CREATE TEST-GLOBALS 30 ALLOT
CREATE TEST-FLAGS FE C, FD C, FC C, ALIGN
VARIABLE COUNT#
: CHECK 1 COUNT# +! 0= IF ." FAIL " COUNT# @ . CR BYE THEN ;
: COMPILE-FUNCTION ( offset bytes args -- xt )
  WF-FUNCS ! WF-FUNCS C + ! DATA + WF-FUNCS 8 + !
  1 WF-FUNCS 4 + ! 0 WF-INDEXED ! 1 WF-FUNC# !
  3 WF-G# ! TEST-FLAGS WF-GT ! 0 ['] WF-SEPARATE CATCH ?DUP IF . WF-PC @ . WF-DEPTH @ . CR BYE THEN
  ALIGN DP @ WF-BYTES ALLOT DUP WF-PUBLISH ;
: RUN-FUNCTION ( xt lo hi -- lo hi )
  WF-LOCALS 15C + ! WF-LOCALS 158 + !
  TEST-GLOBALS WF-LOCALS 118 + !
  0 0 WF-MEMORY WF-LOCALS SWAP EXECUTE DROP
  WF-OK? -1 = CHECK WF-LOCALS @ WF-LOCALS 4 + @ ;
${fixtures.join('\n')}
DISPATCH 0 0 RUN-FUNCTION OR 0= CHECK
DISPATCH 80 0 RUN-FUNCTION 0= SWAP 80 = AND CHECK
DISPATCH 100 0 RUN-FUNCTION 0= SWAP 100 = AND CHECK
${switches.join('\n')}
DISPATCH 101 0 RUN-FUNCTION OR 0= CHECK
DISPATCH -1 0 RUN-FUNCTION OR 0= CHECK
BIG-TABLE 13E4 0 RUN-FUNCTION 0= SWAP 7 = AND CHECK
BIG-TABLE 13E5 0 RUN-FUNCTION 0= SWAP 9 = AND CHECK
BIG-TABLE -1 0 RUN-FUNCTION 0= SWAP 9 = AND CHECK
DEEP-CMP 5F 0 RUN-FUNCTION 0= SWAP 2 = AND CHECK
DEEP-CMP 60 0 RUN-FUNCTION 0= SWAP 1 = AND CHECK

I32-BITS -1 -1 RUN-FUNCTION 0= SWAP 20 = AND CHECK
I32-BITS 0 -1 RUN-FUNCTION OR 0= CHECK

I64-BITS -1 -1 RUN-FUNCTION 0= SWAP 40 = AND CHECK
I64-BITS 10000 80000000 RUN-FUNCTION 0= SWAP 2 = AND CHECK
11223344 TEST-GLOBALS ! AABBCCDD TEST-GLOBALS 4 + !
GET-I64 0 0 RUN-FUNCTION AABBCCDD = SWAP 11223344 = AND CHECK
-1 TEST-GLOBALS 8 + ! -1 TEST-GLOBALS C + !
SET-I64 76543210 FEDCBA98 RUN-FUNCTION FEDCBA98 = SWAP 76543210 = AND CHECK
TEST-GLOBALS 8 + @ TEST-GLOBALS C + @ OR 0= CHECK
11223344 TEST-GLOBALS 14 + ! -1 TEST-GLOBALS 18 + ! -1 TEST-GLOBALS 1C + !
SET-F32 3F800000 -1 RUN-FUNCTION 0= SWAP 3F800000 = AND CHECK
TEST-GLOBALS 14 + @ TEST-GLOBALS 18 + @ OR TEST-GLOBALS 1C + @ OR 0= CHECK
11223344 TEST-GLOBALS 20 + ! 99887766 TEST-GLOBALS 24 + !
GET-F64 0 0 RUN-FUNCTION 99887766 = SWAP 11223344 = AND CHECK
." PASS native Wasm modules" CR BYE`;

run('arm', 'wasm-module-native', ['web/wasm.fth'], forth, Buffer.concat(bodies), 12000).then(out => {
  console.log(out.trim());
  assert.match(out, /PASS native Wasm modules/);
}).catch(error => { console.error(error); process.exitCode = 1; });
