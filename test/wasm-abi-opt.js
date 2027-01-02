#!/usr/bin/env node
// Verify WB-IND-TAIL .Lt_sec miss fix, WF-CLEAR-NARROW pinned skipping,
// lowered WF-PIN-BUILD threshold (0x14), and FP load/store GPR round-trip elimination.
'use strict';

const assert = require('node:assert/strict');
const { execFileSync, spawnSync } = require('node:child_process');
const fs = require('node:fs');
const { run } = require('./paint');
const mac = require('../mac/build');

// 1. Verify tools/wasm-ind-tail.s matches embedded CODE WB-IND-TAIL in web/wabridge.fth.
{
  const obj = '/tmp/wasm-ind-tail-check-' + process.pid + '.o';
  try {
    execFileSync('clang', ['-arch', 'arm64', '-c', 'tools/wasm-ind-tail.s', '-o', obj]);
    const otool = execFileSync('otool', ['-t', obj], { encoding: 'latin1' });
    const words = otool.trim().split('\n').slice(2)
      .flatMap(l => l.trim().toUpperCase().split(/\s+/).slice(1));
    const bridge = fs.readFileSync('web/wabridge.fth', 'latin1');
    const embedded = bridge.match(/^CODE WB-IND-TAIL\s+([^;]+);/m);
    assert.ok(embedded && words.length > 0, 'WB-IND-TAIL missing in web/wabridge.fth');
    assert.deepEqual(embedded[1].trim().split(/\s+/), words,
      'WB-IND-TAIL in web/wabridge.fth differs from tools/wasm-ind-tail.s');
  } finally {
    fs.rmSync(obj, { force: true });
  }
}

// 2. Verify WB-IND-TAIL .Lt_sec miss immediately takes .Lt_slow without spinning for 4 ms.
if (mac.available) {
  mac.build();
  const dir = fs.mkdtempSync('build/mac/ind-tail-');
  const img = dir + '/forth.img';
  const src = dir + '/probe.fth';
  try {
    // Build a minimal WB-CTX + table + synthetic descriptor/Lslow stub and call WB-IND-TAIL
    // 25 times with a valid fn_id that misses L1 hot cache, primary, and secondary (.Lt_sec).
    // With the missing `b .Lt_slow` bug, 25 misses would spin 25 * 4ms = 100+ ms.
    // With the fix, 25 misses take < 1 ms and return the sentinel 0x510B from Lslow.
    fs.writeFileSync(src, `HEX
CREATE T-CTX A8C0 ALLOT
CREATE T-TABLE 40 ALLOT
CREATE T-TYPES 40 ALLOT
CREATE T-ACT 400 ALLOT
CREATE T-FRAME 40 ALLOT
VARIABLE T-LAST-FAKE
: T-SETUP
  T-CTX A8C0 ERASE
  0 40000000 T-CTX 80C0 + 400 FOR 2DUP 2! 8 + NEXT 2DROP
  T-TABLE T-CTX 64 + !  10 T-CTX 68 + !
  T-TYPES T-CTX 70 + !  10 T-CTX 74 + !
  T-LAST-FAKE T-CTX A0 + !  HZ 3E8 / 4 * T-CTX A4 + !
  1000000 T-CTX AC + !
  5 T-TABLE ! ;
\\ Stub layout:
\\   +00: Lslow (at desc - 16): mov w0, #0x510B ; ret ; nop ; nop
\\   +10: desc: type_idx|0xC0000000, args=0, spill_off=0x358
CREATE T-STUB 20 ALLOT
528A2160 T-STUB !
D65F03C0 T-STUB 4 + !
D503201F T-STUB 8 + !
D503201F T-STUB C + !
C0000000 T-STUB 10 + !
0        T-STUB 14 + !
358      T-STUB 18 + !
T-STUB DUP 20 + SYNC
\\ Driver ( ctx desc act frame wb-ind-tail-entry -- result )
\\ Saves callee-saved x19, x26, x27, x28, x30; sets x19=ctx, x0=desc, x27=act, x26=frame,
\\ w17=0 (table slot 0), w28=100 (plenty of fuel); calls WB-IND-TAIL via BLR.
CODE T-CALL
  A9BF731B A9BF6B13 F81F8F1E
  2A1603E5 B84046E4 B84046E3 B84046E2 B84046E1
  8B214293 8B224280 8B23429B 8B24429A
  2A1F03F1 52800C9C
  F85F0286 8B2540C6 D63F00C0
  2A0003F6 F840871E A8C16B13 A8C1731B ;
: T-RUN
  T-SETUP
  TICKS >R
  19 FOR
    TICKS T-LAST-FAKE !
    T-CTX T-STUB 10 + T-ACT T-FRAME ['] WB-IND-TAIL 4 + T-CALL
    510B = 0= IF ." BAD-RET " BYE THEN
  NEXT
  TICKS R> - 3E8 * HZ / . CR BYE ;
T-RUN
`);
    // Assemble WB-IND-TAIL via mac/build image with web/wabridge.fth? Simpler: mac/words.s
    // already provides WB-IND-TAIL directly in the Mac image!
    mac.image(img, [src]);
    const p = spawnSync(mac.host, [img], { encoding: 'latin1', timeout: 15000 });
    assert.equal(p.status, 0, p.stderr + p.stdout);
    const ms = parseInt(p.stdout.trim(), 16);
    assert.ok(Number.isFinite(ms) && ms < 20, `25 WB-IND-TAIL .Lt_sec misses took ${ms}ms (expected < 20ms)`);
    console.log(`PASS WB-IND-TAIL .Lt_sec miss (25 misses in ${ms}ms)`);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

// 3. Test WF-CLEAR-NARROW pinned skipping, WF-PIN-BUILD threshold 0x14, and FP load/store codegen.
const source = `(module
  (memory (export "memory") 1 1)

  ;; 0. All 4 narrow locals pinned: WF-CLEAR-NARROW emits 0 STP XZR,XZR!
  (func (export "narrow_all_pin") (param $a i32) (result i32)
    (local $x i32) (local $y i32) (local $z i32) (local $w i32)
    local.get $x local.get $a i32.add local.set $x
    local.get $y local.get $x i32.add i32.const 1 i32.add local.set $y
    local.get $z local.get $y i32.add i32.const 2 i32.add local.set $z
    local.get $w local.get $z i32.add i32.const 3 i32.add local.set $w
    local.get $x local.get $y i32.add local.get $z i32.add local.get $w i32.add
    local.get $x i32.add local.get $y i32.add local.get $z i32.add local.get $w i32.add)

  ;; 1. 5 narrow locals: 4 pinned (slots 0..3), 1 unpinned (slot 4).
  ;;    Slot 0..3 group skipped (no A9007F7F), slot 4 group cleared (A9017F7F)!
  (func (export "narrow_partial") (param $a i32) (result i32)
    (local $l0 i32) (local $l1 i32) (local $l2 i32) (local $l3 i32) (local $l4 i32)
    local.get $l0 local.get $a i32.add local.set $l0
    local.get $l0 local.get $l0 i32.add local.set $l0
    local.get $l1 local.get $l0 i32.add local.set $l1
    local.get $l1 local.get $l1 i32.add local.set $l1
    local.get $l2 local.get $l1 i32.add local.set $l2
    local.get $l2 local.get $l2 i32.add local.set $l2
    local.get $l3 local.get $l2 i32.add local.set $l3
    local.get $l3 local.get $l3 i32.add local.set $l3
    local.get $l0 local.get $l1 i32.add local.get $l2 i32.add local.get $l3 i32.add
    local.get $l4 i32.add)

  ;; 2. 20 narrow locals (slots 0..19): tests the >4 groups loop with dirty memory!
  (func (export "narrow_many") (param $a i32) (result i32)
    (local i32 i32 i32 i32 i32 i32 i32 i32 i32 i32
           i32 i32 i32 i32 i32 i32 i32 i32 i32 i32)
    local.get $a local.get 1 i32.add local.get 5 i32.add
    local.get 9 i32.add local.get 13 i32.add local.get 17 i32.add local.get 20 i32.add)

  ;; 3. Small helper (~28 bytes, between 0x14 and 0x40): must now pin locals!
  (func (export "small_helper") (param $p i32) (result i32)
    local.get $p i32.load offset=0
    local.get $p i32.load offset=4 i32.add
    local.get $p i32.load offset=8 i32.add
    local.get $p i32.load offset=12 i32.add)

  ;; 4. f32 load -> unary -> store, chained add+load -> store: ZERO FMOV round-trips!
  (func (export "f32_chain") (param $p i32) (param $dst i32) (result i32)
    ;; mem[dst] = -(mem[p])
    local.get $dst
    local.get $p f32.load offset=0 f32.neg
    f32.store offset=0
    ;; mem[dst+4] = (mem[p+4] + mem[p+8]) + mem[p+12]
    local.get $dst
    local.get $p f32.load offset=4
    local.get $p f32.load offset=8 f32.add
    local.get $p f32.load offset=12 f32.add
    f32.store offset=4
    ;; mem[dst+8] = mem[p+16] (direct f32.load -> f32.store)
    local.get $dst
    local.get $p f32.load offset=16
    f32.store offset=8
    ;; return i32.trunc_f32_s(mem[p+4])
    local.get $p f32.load offset=4 i32.trunc_f32_s)

  ;; 5. f64 load -> sqrt/demote/trunc/add/store: tests WF-FP1 canonical wide? fix + zero FMOVs!
  (func (export "f64_chain") (param $p i32) (param $dst i32) (result i32)
    ;; mem[dst] = sqrt(mem[p])
    local.get $dst
    local.get $p f64.load offset=0 f64.sqrt
    f64.store offset=0
    ;; mem[dst+8] = (mem[p+8] * mem[p+16]) + mem[p+24]
    local.get $dst
    local.get $p f64.load offset=8
    local.get $p f64.load offset=16 f64.mul
    local.get $p f64.load offset=24 f64.add
    f64.store offset=8
    ;; mem[dst+16] = mem[p+32] (direct f64.load -> f64.store preserving NaN/signed zero bits)
    local.get $dst
    local.get $p f64.load offset=32
    f64.store offset=16
    ;; mem[dst+24] = f32.demote_f64(mem[p+8])
    local.get $dst
    local.get $p f64.load offset=8 f32.demote_f64
    f32.store offset=24
    ;; return i32.trunc_f64_s(mem[p+8]) + i32.wrap_i64(i64.trunc_f64_u(mem[p+16]))
    local.get $p f64.load offset=8 i32.trunc_f64_s
    local.get $p f64.load offset=16 i64.trunc_f64_u i32.wrap_i64
    i32.add)

  ;; 6. f32.add -> local.tee -> f32.store (must NOT delete FMOV Wpin,S0!), plus copysign & fcmp!
  (func (export "f32_tee_cmp") (param $p i32) (param $dst i32) (result i32)
    (local $t f32)
    local.get $dst
    local.get $p f32.load offset=0
    local.get $p f32.load offset=4 f32.add
    local.tee $t
    f32.store offset=0
    ;; copysign must still work bit-exact via GPR
    local.get $dst
    local.get $p f32.load offset=0
    local.get $p f32.load offset=8 f32.copysign
    f32.store offset=4
    ;; f32.load -> f32.lt -> if
    local.get $t
    local.get $p f32.load offset=12 f32.lt
    (if (result i32)
      (then (i32.reinterpret_f32 (local.get $t)))
      (else (i32.const -1))))

  ;; 7. f64.load -> f64.eq -> if (including NaN != NaN) and OOB trap check
  (func (export "f64_cmp_oob") (param $p i32) (param $q i32) (result i32)
    local.get $p f64.load offset=0
    local.get $q f64.load offset=0 f64.eq
    (if (result i32) (then (i32.const 11)) (else (i32.const 22))))
)`;

const wat = '/tmp/wasm-abi-opt-' + process.pid + '.wat';
const wasmPath = '/tmp/wasm-abi-opt-' + process.pid + '.wasm';
let wasm;
try {
  fs.writeFileSync(wat, source);
  execFileSync('wat2wasm', [wat, '-o', wasmPath]);
  wasm = fs.readFileSync(wasmPath);
} finally {
  fs.rmSync(wat, { force: true });
  fs.rmSync(wasmPath, { force: true });
}

const initial = Buffer.alloc(65536);
// Populate test data for small_helper (offset 0x100)
initial.writeInt32LE(10, 0x100);
initial.writeInt32LE(20, 0x104);
initial.writeInt32LE(30, 0x108);
initial.writeInt32LE(40, 0x10C);
// Populate f32 test data (offset 0x200)
initial.writeFloatLE(3.5, 0x200);
initial.writeFloatLE(-12.25, 0x204);
initial.writeFloatLE(4.5, 0x208);
initial.writeFloatLE(1.75, 0x20C);
initial.writeUInt32LE(0x7FC12345, 0x210); // custom qNaN payload
// Populate f64 test data (offset 0x300)
initial.writeDoubleLE(9.0, 0x300);
initial.writeDoubleLE(-7.5, 0x308);
initial.writeDoubleLE(4.25, 0x310);
initial.writeDoubleLE(1.5, 0x318);
initial.writeBigUInt64LE(0x8000000000000000n, 0x320); // -0.0
initial.writeDoubleLE(NaN, 0x340);
initial.writeDoubleLE(12.5, 0x348);

const mod = new WebAssembly.Module(wasm);
function refRun(name, args) {
  const inst = new WebAssembly.Instance(mod);
  const mem = Buffer.from(inst.exports.memory.buffer);
  initial.copy(mem);
  let status = -1, result = 0;
  try { result = inst.exports[name](...args) | 0; }
  catch (e) { if (!(e instanceof WebAssembly.RuntimeError)) throw e; status = 0; }
  return { status, result: result >>> 0, mem: Buffer.from(mem) };
}

const checks = [
  ['narrow_all_pin', 0, [7]],
  ['narrow_partial', 1, [5]],
  ['narrow_many', 2, [42]],
  ['small_helper', 3, [0x100]],
  ['f32_chain', 4, [0x200, 0x400]],
  ['f32_chain', 4, [0xFFF0, 0x400]], // OOB trap on offset=16
  ['f64_chain', 5, [0x300, 0x500]],
  ['f64_chain', 5, [0x300, 0xFFF0]], // OOB trap on store
  ['f32_tee_cmp', 6, [0x200, 0x600]],
  ['f32_tee_cmp', 6, [0x204, 0x600]], // branch flip
  ['f64_cmp_oob', 7, [0x348, 0x348]], // equal
  ['f64_cmp_oob', 7, [0x340, 0x340]], // NaN != NaN
  ['f64_cmp_oob', 7, [0xFFFC, 0x300]], // OOB load trap
];

const snapshots = [wasm, initial];
const calls = [];
let offset = wasm.length + initial.length;
const hex = x => '0' + (x >>> 0).toString(16).toUpperCase();
for (const [name, id, args] of checks) {
  const want = refRun(name, args);
  snapshots.push(want.mem);
  calls.push(
    `${hex(id)} ${hex(args[0] || 0)} ${hex(args[1] || 0)} AO-PREPARE ` +
    `AO-RUN ${hex(want.status)} ${hex(want.result)} DATA ${hex(offset)} + AO-RESULT`
  );
  offset += want.mem.length;
}

const fp = fs.readFileSync('web/js64.fth', 'utf8').match(/^CODE FP-ON .*;/m)[0];
const forth = `HEX NATIVE-ON
${fp}
FP-ON
DATA ${hex(wasm.length)} WF-MODULE
DATA ${hex(wasm.length)} + CONSTANT AO-INITIAL
CREATE AO-CONTEXT 10 ALLOT
CREATE AO-GLOBALS 10 ALLOT
CREATE AO-MEMORY 10000 ALLOT
CREATE AO-CODE 4000 ALLOT
AO-MEMORY AO-CONTEXT !
10000 AO-CONTEXT 4 + !
AO-GLOBALS AO-CONTEXT 8 + !
CODE WC-CALL
  A9BF4F12 A9BF6715 A9BF6F1A A9BF771C F81F8F1E 28C14EF0 F81F8F17 8B130293
  29405E72 8B120292 B9400A7D 8B1D029D 8B16029B D10012F6 5280801C 8B100290
  91001210 D63F0200 B9000E71 2A0F03F6 F8408717 F840871E A8C1771C A8C16F1A A8C16715 A8C14F12 ;
: AO-PREPARE ( id a b -- )
  \\ Fill narrow local area 0..0xFF with non-zero garbage so missing clears fail loudly!
  WF-LOCALS 3D8 ERASE
  40 FOR DEADBEEF WF-LOCALS 40 R@ - 4 * + ! NEXT
  WF-LOCALS 160 + ! WF-LOCALS 158 + !
  WF-BROWSER-COMPILE WF-SITES @ 0= WF-ASSERT
  AO-CODE WF-PUBLISH AO-INITIAL AO-MEMORY 10000 MOVE ;
: AO-RUN ( -- result ) DI AO-CONTEXT AO-CODE WF-LOCALS WC-CALL EI ;
VARIABLE AO-STEP
: AO-CHK ( f -- ) 1 AO-STEP +! 0= IF ." FAIL step " DECIMAL AO-STEP @ . CR BYE THEN ;
: AO-RESULT ( actual status expected want-memory -- )
  >R >R AO-CONTEXT C + @ = AO-CHK
  AO-CONTEXT C + @ -1 = IF R@ = AO-CHK ELSE DROP THEN R> DROP
  AO-MEMORY R> 4000 FOR 2DUP @ SWAP @ = AO-CHK 4 + SWAP 4 + SWAP NEXT 2DROP ;
VARIABLE AO-M VARIABLE AO-V
: AO-OCCURS ( mask val -- n )
  AO-V ! AO-M ! 0 WF-BYTES 4 / FOR
    WF-BYTES 4 / R@ - 4 * WF-DRAFT + @ AO-M @ AND AO-V @ = IF 1+ THEN
  NEXT ;
\\ --- Codegen assertions ---
\\ 0: narrow_all_pin: all 4 narrow locals pinned -> ZERO STP XZR,XZR,[X27,#imm]!
0 WF-BROWSER-COMPILE WF-PIN @ AO-CHK
FF00FFFF A9007F7F AO-OCCURS 0= AO-CHK
\\ 1: narrow_partial: slots 0..3 pinned (skip A9007F7F), slot 4 unpinned (emit A9017F7F)!
1 WF-BROWSER-COMPILE WF-PIN @ AO-CHK
FFFFFFFF A9007F7F AO-OCCURS 0= AO-CHK
FFFFFFFF A9017F7F AO-OCCURS 1 = AO-CHK
\\ 2: narrow_many: 20 narrow locals -> loop clears all (>4 groups)
2 WF-BROWSER-COMPILE
FFFFFFFF A8817D3F AO-OCCURS 1 = AO-CHK
\\ 3: small_helper (~28 bytes): WF-PIN active with lowered 0x14 threshold!
3 WF-BROWSER-COMPILE WF-PIN @ AO-CHK
\\ 4: f32_chain: ZERO FMOV S0/S1,Wn (1E270000), at most 1 FMOV Wd,S0 (from intermediate add before next load),
\\    and direct FP loads/stores (BC/BD)!
4 WF-BROWSER-COMPILE
FFFFFFE0 1E260000 AO-OCCURS 2 U< AO-CHK
FFFFFC1E 1E270000 AO-OCCURS 0= AO-CHK
FE000000 BC000000 AO-OCCURS 5 > AO-CHK
\\ 5: f64_chain: ZERO FMOV D0/D1,X0..X15 (9E670000 with Rn<16), at most 1 FMOV Xd,D0, and direct D0/D1 loads/stores!
5 WF-BROWSER-COMPILE
FFFFFFE0 9E660000 AO-OCCURS 2 U< AO-CHK
FFFFFE1E 9E670000 AO-OCCURS 0= AO-CHK
FE000000 FC000000 AO-OCCURS 5 > AO-CHK
\\ 6: f32_tee_cmp: keeps FMOV Wpin,S0 (local.tee) AND uses direct STR S0!
6 WF-BROWSER-COMPILE
FFFFFFE0 1E260000 AO-OCCURS 1 = AO-CHK
FE000000 BC000000 AO-OCCURS 3 > AO-CHK
\\ Also verify HW-guard codegen for f32_chain & f64_chain (0 bounds checks, 0 GPR->FP FMOVs)!
-1 WF-HW-GUARD !
4 WF-BROWSER-COMPILE
WF-MEM-EXIT @ 0= AO-CHK
FFFFFFE0 1E260000 AO-OCCURS 2 U< AO-CHK
FFFFFC1E 1E270000 AO-OCCURS 0= AO-CHK
5 WF-BROWSER-COMPILE
WF-MEM-EXIT @ 0= AO-CHK
FFFFFFE0 9E660000 AO-OCCURS 2 U< AO-CHK
FFFFFE1E 9E670000 AO-OCCURS 0= AO-CHK
0 WF-HW-GUARD !
\\ --- Execution assertions (bit-exact memory + return + trap checks) ---
${calls.join('\n')}
." PASS ${checks.length} abi-opt execution, dirty-narrow, pin-threshold, and FP load/store checks" CR BYE`;

run('arm', 'wasm-abi-opt', ['web/wasm.fth'], forth, Buffer.concat(snapshots), 20000).then(out => {
  console.log(out.trim());
  assert.match(out, new RegExp(`PASS ${checks.length} abi-opt execution`));
}).catch(error => { console.error(error); process.exitCode = 1; });
