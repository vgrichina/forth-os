// Compare generated ARM64 words with the host's WebAssembly engine, by bits.
const fs = require('node:fs');
const assert = require('node:assert/strict');
const { run } = require('./paint');
const fp = fs.readFileSync('web/js64.fth', 'utf8').match(/^CODE FP-ON .*;/m)[0];
const chunks = [];
let count = 0;
function bits(value, wide) {
  const b = Buffer.alloc(8);
  if (wide) b.writeDoubleLE(value);
  else b.writeFloatLE(value);
  return b;
}
function cases(wide, op, binary, result, pairs) {
  const arg = wide ? 124 : 125, params = binary ? [arg, arg] : [arg];
  const code = [0, 32, 0, ...(binary ? [32, 1] : []), ...op, 11];
  const section = (id, ...bytes) => [id, bytes.length, ...bytes];
  const module = new WebAssembly.Module(Uint8Array.from([
    0,97,115,109,1,0,0,0, ...section(1,1,96,params.length,...params,1,result),
    ...section(3,1,0), ...section(7,1,1,97,0,0), ...section(10,1,code.length,...code)
  ]));
  const fn = new WebAssembly.Instance(module).exports.a;
  const head = Buffer.alloc(16);
  head.set([params.length, code.length, pairs.length], 0);
  head.set(code, 4);
  chunks.push(head);
  for (const [a, b = 0] of pairs) {
    const expected = Buffer.alloc(12);
    let status = -1;
    try {
      const out = fn(a, b);
      if (result === 126) expected.writeBigInt64LE(out);
      else if (result === 127) expected.writeInt32LE(out);
      else if (Number.isNaN(out)) status = wide ? 2 : 1;
      else bits(out, wide).copy(expected);
    } catch (e) {
      if (!(e instanceof WebAssembly.RuntimeError)) throw e;
      status = Number.isNaN(a) ? -6 : -3;
    }
    expected.writeInt32LE(status, 8);
    chunks.push(bits(a, wide), bits(b, wide), expected);
    count++;
  }
}
for (const wide of [false, true]) {
  for (let k = 0; k < 14; k++) {
    cases(wide, [(wide ? 0x99 : 0x8b) + k], k >= 7, wide ? 124 : 125,
      [[2.5,-1],[-3.5,4.75],[-0,0],[0,-0],[Infinity,-Infinity],[NaN,7],[8,NaN]]);
  }
  for (const i64 of [false,true]) for (const unsigned of [false,true]) {
    const n = (i64 ? 4 : 0) + (wide ? 2 : 0) + +unsigned;
    const high = 2 ** ((i64 ? 64 : 32) - (unsigned ? 0 : 1));
    const values = [0,-0,-0.75,-1,1.875,-1.875,NaN,Infinity,-Infinity,
      high-1,high-2048,high,high+1,-high,-high-0.75,-high-1,-high-4096];
    for (const op of [[(i64 ? 0xaa : 0xa8)+n],[0xfc,n]])
      cases(wide, op, false, i64 ? 126 : 127, values.map(x => [x]));
  }
}
chunks.push(Buffer.alloc(16));
const test = `HEX
${fp}
FP-ON
VARIABLE SEQ# VARIABLE RESULT-XT
: FAIL-AT ." FAIL case " DECIMAL SEQ# @ . HEX WF-OK? . WF-LOCALS @ . WF-LOCALS 4 + @ . CR BYE ;
: FRAME-OK ( expected -- f )
  DUP 8 + @ DUP 0 > IF
    NIP WF-OK? -1 = 0= IF DROP 0 EXIT THEN
    1 = IF WF-LOCALS @ 7FFFFFFF AND 7F800000 SWAP U< EXIT THEN
    WF-LOCALS 4 + @ 7FFFFFFF AND DUP 7FF00000 SWAP U<
    SWAP 7FF00000 = WF-LOCALS @ 0= 0= AND OR EXIT
  THEN
  WF-OK? = 0= IF DROP 0 EXIT THEN
  WF-OK? -1 = 0= IF DROP -1 EXIT THEN
  DUP @ WF-LOCALS @ = SWAP 4 + @ WF-LOCALS 4 + @ = AND ;
: NEXT-FLOAT ( fixture -- next )
  DUP C@ WF-FUNCS ! DUP 1+ C@ WF-FUNCS C + ! DUP 4 + WF-FUNCS 8 + !
  1 WF-FUNCS 4 + ! 0 WF-INDEXED ! 1 WF-FUNC# ! 0 WF-G# !
  0 ['] WF-SEPARATE CATCH IF FAIL-AT THEN
  ALIGN DP @ WF-BYTES ALLOT DUP WF-PUBLISH RESULT-XT !
  DUP 2 + C@ SWAP 10 + SWAP FOR
    1 SEQ# +! DUP WF-LOCALS 158 + 10 MOVE 0 0 WF-MEMORY
    WF-LOCALS RESULT-XT @ EXECUTE DROP
    DUP 10 + FRAME-OK 0= IF FAIL-AT THEN 1C +
  NEXT ;
: ALL-FLOATS 0 SEQ# ! DATA BEGIN DUP C@ WHILE NEXT-FLOAT REPEAT DROP ;
ALL-FLOATS DECIMAL SEQ# @ . ." native float cases" CR BYE`;
run('arm', 'wasm-float-native', ['web/wasm.fth'], test, Buffer.concat(chunks), 20000).then(out => {
  console.log(out.trim());
  assert.ok(out.includes(count + ' native float cases'));
}).catch(error => { console.error(error); process.exitCode = 1; });
