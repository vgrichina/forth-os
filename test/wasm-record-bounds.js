// Exercise pinned record addresses, the watchdog resume, and access traps.
'use strict';

const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const { run } = require('./paint');

// The NOP suffix selects the normal large-word compiler for each pinned
// test while leaving the actual expression and its native shape small.
const large = ' nop'.repeat(2048);
const source = `(module (memory (export "memory") 1 1)
  (func (export "walk") (param $p i32) (param $n i32) (result i32)
    (local $sum i32) (local $a i32)
    loop $again
      local.get $p i32.load offset=4 local.set $a
      local.get $p i32.load offset=8 local.get $a i32.add
      local.get $sum i32.xor local.set $sum
      local.get $p i32.const 16 i32.add local.set $p
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $sum ${large})
  (func (export "tee") (param $p i32) (param $n i32) (result i32)
    local.get $p local.get $n i32.add local.tee $p i32.load offset=4 ${large})
  (func (export "float") (param $p i32) (param i32) (result i32)
    local.get $p f32.load local.get $p f32.load offset=4 f32.add
    i32.reinterpret_f32 ${large})
  (func (export "load") (param i32 i32) (result i32)
    local.get 0 i32.load offset=4)
  (func (export "storeOffset") (param i32 i32) (result i32)
    local.get 0 local.get 1 i32.store offset=4 local.get 1)
  (func (export "copy") (param i32 i32) (result i32)
    i32.const 0 i32.const 0x11223344 i32.store
    local.get 0 local.get 1 i32.load i32.store i32.const 42))`;
fs.mkdirSync('build', { recursive: true });
fs.writeFileSync('build/recbounds.wat', source);
execFileSync('wat2wasm', ['build/recbounds.wat', '-o', 'build/recbounds.wasm']);
const bytes = fs.readFileSync('build/recbounds.wasm');
const api = new WebAssembly.Instance(new WebAssembly.Module(bytes)).exports;
const initial = Buffer.alloc(65536);
for (let i = 0; i < initial.length; i += 4) initial.writeUInt32LE(Math.imul(i, 0x12345) >>> 0, i);
initial.writeFloatLE(1.5, 128);
initial.writeFloatLE(2.25, 132);
const tests = [
  ['walk', 64, 1025], ['walk', 65512, 2], ['walk', 0xfffffffc, 1],
  ['tee', 128, 0], ['tee', 0xfffffffc, 4], ['tee', 0, 0, 4],
  ['float', 128, 0], ['float', 65532, 0],
  ['load', 65528, 0], ['load', 65529, 0], ['load', 0xfffffffc, 0], ['load', 0, 0, 0],
  ['storeOffset', 65528, 0x10203040], ['storeOffset', 65529, 0x10203040],
  ['storeOffset', 0xfffffffc, 0x10203040],
  ['copy', 3000, 3002], ['copy', 65534, 3000], ['copy', 3000, 65535],
];
const hex = n => '0' + (n >>> 0).toString(16);
const aligned = Buffer.concat([bytes, Buffer.alloc(-bytes.length & 3)]);
const data = [aligned, initial];
const checks = [];
const names = Object.keys(api).filter(name => name !== 'memory');
const view = Buffer.from(api.memory.buffer);
for (const [name, a, b, size = 65536] of tests) {
  initial.copy(view);
  let result = 0, ok = 1;
  try {
    if (size < 65536) throw new WebAssembly.RuntimeError('short fixture memory');
    result = api[name](a, b) >>> 0;
  } catch (error) {
    if (!(error instanceof WebAssembly.RuntimeError)) throw error;
    ok = 0;
  }
  const end = data.reduce((sum, part) => sum + part.length, 0);
  data.push(Buffer.from(view));
  checks.push(`${names.indexOf(name)} ${hex(size)} ${hex(a)} ${hex(b)} WC-PREPARE ` +
    `WC-RUN ${hex(ok)} ${hex(result)} DATA ${hex(end)} + WC-RESULT`);
}
const fp = fs.readFileSync('web/js64.fth', 'utf8').match(/^CODE FP-ON .*;/m)[0];
const forth = String.raw`HEX
${fp}
FP-ON
DATA ${hex(bytes.length)} WASM-INSTANCE DROP
DATA ${hex(aligned.length)} + CONSTANT WC-INITIAL
CREATE WC-CONTEXT 10 ALLOT WC-CONTEXT 10 ERASE
CREATE WC-MEMORY 10000 ALLOT
CREATE WC-CODE 1000 ALLOT
VARIABLE WC-YIELDS
WC-MEMORY WC-CONTEXT !
CODE WC-CALL
  A9BF4F12 A9BF6715 A9BF6F1A A9BF771C F81F8F1E 28C14EF0 F81F8F17 8B130293
  29405E72 8B120292 B9400A7D 8B1D029D 8B16029B D10012F6 5280801C 8B100290
  91001210 D63F0200 B9000E71 F8408717 F840871E A8C1771C A8C16F1A A8C16715 A8C14F12 ;
: WC-PREPARE ( id bytes a b -- )
  WF-LOCALS 3D8 ERASE
  WF-LOCALS 160 + ! WF-LOCALS 158 + ! WC-CONTEXT 4 + !
  DUP >R WF-CHAIN-COMPILE WF-SITES @ 0= WF-ASSERT
  R> 3 U< IF WF-PIN @ WF-ASSERT THEN
  WC-CODE WF-PUBLISH WC-INITIAL WC-MEMORY 10000 MOVE ;
: WC-ENTER ( entry -- result ) DI >R WC-CONTEXT R> WF-LOCALS WC-CALL EI ;
: WC-RUN ( -- result ) WC-CODE BEGIN WC-ENTER WC-CONTEXT C + @ 2 = WHILE
    1 WC-YIELDS +! WC-CODE +
  REPEAT ;
: WC-RESULT ( actual ok expected expected-memory -- )
  >R >R WC-CONTEXT C + @ -1 = 1 AND = WF-ASSERT
  WC-CONTEXT C + @ IF R@ = WF-ASSERT ELSE DROP THEN R> DROP
  WC-MEMORY R> 4000 FOR 2DUP @ SWAP @ = WF-ASSERT 4 + SWAP 4 + SWAP NEXT 2DROP ;
0 WF-MEMORY-FUSIONS !
${checks.join('\n')}
16 WF-MEMORY-FUSIONS !
${checks.join('\n')}
WC-YIELDS @ 2 = WF-ASSERT
." PASS record bounds, copies and two watchdog resumes" CR BYE`;
run('arm', 'wasm-record-bounds', ['web/wasm.fth'], forth, Buffer.concat(data), 50000).then(out => {
  assert.match(out, /PASS record bounds/, out.slice(-1200));
  console.log(`PASS ${tests.length * 2} result, trap and full-memory checks with two watchdog resumes`);
}).catch(error => { console.error(error); process.exitCode = 1; });
