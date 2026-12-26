const { run } = require('./paint');
const assert = require('node:assert/strict');

const compiler = process.env.WASM_FTH || 'web/wasm.fth';
const fill = Buffer.from([0, 0x20, 0, 0x20, 1, 0x20, 2, 0xfc, 0x0b, 0, 0x41, 7, 0x0b]);
const copy = Buffer.from([0, 0x20, 0, 0x20, 1, 0x20, 2, 0xfc, 0x0a, 0, 0, 0x41, 7, 0x0b]);
const buffers = [fill, copy], cases = [];
const hex = n => '0' + (n >>> 0).toString(16);
function addCase(op, dst, src, length, size = 128, pause = false) {
  const initial = Buffer.from(Array.from({length: size}, (_, i) => (i * 47 + 12) & 255));
  const expected = Buffer.from(initial);
  const bad = dst > size || length > size - dst || op === 'COPY' && (src > size || length > size - src);
  if (!bad) {
    if (op === 'COPY') expected.copyWithin(dst, src, src + length);
    else expected.fill(src & 255, dst, dst + length);
  }
  const offset = buffers.reduce((n, b) => n + b.length, 0);
  buffers.push(initial, expected);
  cases.push(`${[dst, src, length, size, offset, bad ? 0 : -1, pause ? 1 : 0].map(hex).join(' ')} ${op} @ PROBE`);
}
addCase('FILL', 3, 0x123456c1, 100);
addCase('FILL', 18, 0xffffffef, 5);
addCase('FILL', 128, -1, 0);
addCase('FILL', 129, 1, 0);
addCase('FILL', 0, 0, 0xffffffff);
addCase('FILL', 125, 1, 8);
addCase('COPY', 3, 13, 88);
addCase('COPY', 13, 3, 88);
addCase('COPY', 20, 20, 71);
addCase('COPY', 100, 3, 15);
addCase('COPY', 3, 100, 15);
addCase('COPY', 128, 128, 0);
addCase('COPY', 128, 129, 0);
addCase('COPY', 24, 125, 6);
addCase('COPY', 125, 24, 6);
addCase('COPY', 0xfffffff0, 10, 40);
addCase('FILL', 3, 0x123456c1, 2067, 2200, true);
addCase('COPY', 3, 13, 2067, 2200, true);
addCase('COPY', 13, 3, 2067, 2200, true);
const forth = `HEX
50000000 PHYS CONSTANT BANK
VARIABLE FILL VARIABLE COPY VARIABLE L VARIABLE N VARIABLE DATA-AT
VARIABLE STATUS VARIABLE PAUSE? VARIABLE XT VARIABLE RUNS#
DATA ${hex(fill.length)} 3 1 WASM-BODY FILL !
DATA ${hex(fill.length)} + ${hex(copy.length)} 3 1 WASM-BODY COPY !
: ASSERT-TEST 0= IF ." ASSERT FAILED " RUNS# @ U. CR BYE THEN ;
: RUN-BULK
  PAUSE? @ IF 1 ELSE 400 THEN WF-LOCALS 10C + !
  WF-LOCALS XT @ EXECUTE
  PAUSE? @ IF
    WF-OK? 2 = ASSERT-TEST XT @ + 400 WF-LOCALS 10C + !
    -1 WF-LOCALS 108 + ! WF-LOCALS SWAP EXECUTE
  THEN ;
: PROBE
  XT ! PAUSE? ! STATUS ! DATA-AT ! N ! L !
  1 RUNS# +!
  L @ WF-LOCALS 8 + ! WF-LOCALS 4 + ! WF-LOCALS !
  DATA DATA-AT @ + BANK N @ MOVE BANK N @ WF-MEMORY
  RUN-BULK WF-OK? STATUS @ = ASSERT-TEST
  STATUS @ -1 = IF 7 = ASSERT-TEST ELSE DROP THEN
  DATA DATA-AT @ + N @ + BANK N @ SAME? ASSERT-TEST ;
${cases.join('\n')}
DECIMAL ." PASS " RUNS# @ . CR BYE`;
run('arm', 'wasm-bulk-native', [compiler], forth, Buffer.concat(buffers), 20000).then(out => {
  console.log(out.trim());
  assert.match(out, new RegExp(`PASS ${cases.length}\\b`));
}).catch(error => { console.error(error); process.exitCode = 1; });
