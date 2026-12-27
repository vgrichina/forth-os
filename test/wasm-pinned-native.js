// Pinned locals and paired loads use the same Wasm frame and trap rules.
const assert = require('node:assert/strict');
const { run } = require('./paint');
const leb = n => n < 128 ? [n] : [128 | (n & 127), ...leb(n >>> 7)];
const section = (id, data) => [id, ...leb(data.length), ...data];
const pad = Array(2048).fill(1);
const loop = [0, ...pad,
  65,0,65,17,54,2,0,
  3,64,32,0,65,1,106,33,0,32,1,65,1,107,34,1,13,0,11,
  32,0,40,2,0,32,0,40,2,4,106,11];
const pressure = [0, ...pad,
  ...Array(14).fill([32,0]).flat(), 32,1, ...Array(14).fill(106),11];
const imported = [0, ...pad, 32,0,65,1,106,33,0,32,0,16,0,32,0,106,11];
// Four fields of the same record. Two are pointers, so the generated
// code must contain three distinct range checks across the shift and adds.
const field = n => [32,0,40,2,n];
const record = [0, ...pad, ...field(8),40,2,0, ...field(12),40,2,0,
  ...field(16),116,106, ...field(20),106,11];
const wasm = Buffer.from([
  0,97,115,109,1,0,0,0,
  ...section(1,[2,96,2,127,127,1,127,96,1,127,1,127]),
  ...section(2,[1,1,101,1,102,0,1]),
  ...section(3,[4,0,0,1,1]), ...section(5,[1,1,1,1]),
  ...section(10,[4,...[loop,pressure,imported,record].flatMap(body => [...leb(body.length),...body])]),
]);
new WebAssembly.Module(wasm);
const test = `HEX
VARIABLE LOOP-WORD VARIABLE PRESSURE-WORD VARIABLE IMPORT-WORD
VARIABLE CHECKS CREATE FIXTURE-MEM 1000 ALLOT
: WORD-FROM DATA ${wasm.length.toString(16).toUpperCase()} ROT WASM-WORD ;
: TEST-TICK 1 CHECKS +! ;
: TEST-IMPORT ( argv argc index -- i32 ) 2DROP @ 3 * ;
: EXEC-WORD ( xt bytes -- value ) FIXTURE-MEM SWAP WF-MEMORY
  ['] TEST-TICK ['] TEST-IMPORT ROT WF-APPLY ;
: RUN-LOOP ( bytes -- value ) 0 WF-LOCALS ! 44C WF-LOCALS 4 + !
  LOOP-WORD @ SWAP EXEC-WORD ;
1 WORD-FROM LOOP-WORD ! WF-PIN @ .
2 WORD-FROM PRESSURE-WORD ! WF-PIN @ .
3 WORD-FROM IMPORT-WORD ! WF-PIN @ .
1 WF-LOCALS ! 11 WF-LOCALS 4 + ! PRESSURE-WORD @ 1000 EXEC-WORD .
5 WF-LOCALS ! IMPORT-WORD @ 1000 EXEC-WORD .
12345678 FIXTURE-MEM 44C + ! 11111111 FIXTURE-MEM 450 + !
1000 RUN-LOOP U. WF-OK? .
0 FIXTURE-MEM ! 450 RUN-LOOP DROP WF-OK? . FIXTURE-MEM @ U. CHECKS @ . CR
: OCCURS ( insn -- count ) 0 SWAP WF-BYTES 4 / FOR
  DUP WF-DRAFT WF-BYTES + R@ 4 * - @ = IF SWAP 1+ SWAP THEN NEXT DROP ;
4 WF-CHAIN-COMPILE WF-PIN @ .
7A573202 OCCURS . 310061F0 OCCURS . EB2142DF OCCURS . EB2242DF OCCURS . CR BYE`;
run('arm', 'wasm-pinned-native', ['web/wasm.fth'], test, wasm).then(out => {
  console.log(out.trim());
  // One adds/ccmp for the record, then cmp x22,w1/w2,uxtw for the two pointers.
  assert.match(out, /-1 0 0 1F 18 23456789 -1 0 11 [1-9A-F][0-9A-F]*\s+-1 1 1 1 1\s*$/);
}).catch(error => { console.error(error); process.exitCode = 1; });
