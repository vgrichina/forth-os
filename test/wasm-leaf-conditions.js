// An inlined leaf's local.get reads its argument register, even in CCMP.
'use strict';

const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const { run } = require('./paint');

const wat = `(module
  (func $leaf (param $x i32) (param $y i32) (result i32)
    local.get $x i32.const 7 i32.eq
    local.get $y i32.const 17 i32.eq i32.or)
  (func (export "inlined") (param i32 i32 i32 i32) (result i32)
    local.get 2 local.get 3 call $leaf)
  (func (export "direct") (param i32 i32 i32 i32) (result i32)
    local.get 2 i32.const 7 i32.eq
    local.get 3 i32.const 17 i32.eq i32.or))`;
fs.mkdirSync('build', { recursive: true });
fs.writeFileSync('build/leafcond.wat', wat);
execFileSync('wat2wasm', ['build/leafcond.wat', '-o', 'build/leafcond.wasm']);
const wasm = fs.readFileSync('build/leafcond.wasm');
const api = new WebAssembly.Instance(new WebAssembly.Module(wasm)).exports;
const inputs = [[0, 0, 0, 17], [0, 17, 0, 0], [0, 0, 7, 0], [0, 17, 7, 17]];
const hex = n => '0' + n.toString(16);
const script = String.raw`HEX
\ A small call driver for the WB-FLY register convention. It accepts
\ a zeroed context, the generated entry and a private activation.
CREATE LC-CONTEXT 10 ALLOT LC-CONTEXT 10 ERASE
CREATE LC-CODE 1000 ALLOT
CODE LC-CALL
  A9BF4F12 A9BF6715 A9BF6F1A A9BF771C F81F8F1E 28C14EF0 F81F8F17 8B130293
  29405E72 8B120292 B9400A7D 8B1D029D 8B16029B D10012F6 52A0003C 8B100290
  91001210 D63F0200 B9000E71 F8408717 F840871E A8C1771C A8C16F1A A8C16715 A8C14F12 ;
DATA ${hex(wasm.length)} WASM-INSTANCE DROP
: LC-PREPARE ( id -- )
  WF-CHAIN-COMPILE WF-SITES @ 0= WF-ASSERT LC-CODE WF-PUBLISH ;
: LC-ONE ( dummy0 dummy1 x y -- )
  WF-LOCALS 170 + ! WF-LOCALS 168 + ! WF-LOCALS 160 + ! WF-LOCALS 158 + !
  LC-CONTEXT LC-CODE WF-LOCALS LC-CALL LC-CONTEXT C + @ -1 = WF-ASSERT
  ." RESULT " U. CR ;
: LC-CCMP? ( -- flag )
  0 WF-DRAFT WF-BYTES 4 / FOR
    DUP @ FFE00000 AND 7A400000 = ROT OR SWAP 4 +
  NEXT DROP ;
-1 WF-EXPRESSIONS !
1 LC-PREPARE LC-CCMP? WF-ASSERT
${inputs.map(row => `${row.map(hex).join(' ')} LC-ONE`).join('\n')}
2 LC-PREPARE LC-CCMP? WF-ASSERT
${inputs.map(row => `${row.map(hex).join(' ')} LC-ONE`).join('\n')}
." PASS leaf conditions" CR BYE`;
run('arm', 'wasm-leaf-conditions', ['web/wasm.fth'], script, wasm, 30000).then(out => {
  assert.match(out, /PASS leaf conditions/, out);
  const results = [...out.matchAll(/^RESULT ([\dA-F]+)\s*$/gm)].map(([, value]) => parseInt(value, 16));
  const expected = ['inlined', 'direct'].flatMap(name => inputs.map(row => api[name](...row)));
  assert.deepEqual(results, expected, 'an inlined leaf and its direct equivalent');
  console.log('PASS inlined and direct leaf predicates match Node');
}).catch(error => { console.error(error); process.exitCode = 1; });
