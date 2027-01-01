// Verify per-BB X17 bounds-check/base-pointer reuse and pinned bitmask/shift folding.
'use strict';

const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const { run } = require('./paint');

const large = ' nop'.repeat(2048);
const source = `(module
  (memory (export "memory") 1 1)
  (global $g (mut i32) (i32.const 0))

  ;; 1. Multi-field read on local 0 (X15) AND HPIN local 1 (X14) with ascending/descending
  ;;    offsets, mixed widths (8/16/32/64), unaligned offsets, and large (>4 KiB) offsets.
  (func (export "hpin_fields") (param $p i32) (param $q i32) (param $n i32) (result i32)
    (local $acc i32)
    ;; Touch $q many times so WF-HPIN-PICK pins $q in X14 alongside $p in X15.
    local.get $p i32.load offset=4
    local.get $p i32.load offset=8 i32.add
    local.get $p i32.load offset=12 i32.add
    local.get $p i32.load offset=0 i32.add
    local.get $p i32.load8_s offset=5 i32.add
    local.get $p i32.load16_u offset=6 i32.add
    local.get $p i32.load offset=3 i32.add
    local.set $acc
    ;; Now switch to HPIN $q with ascending, descending, unaligned, and i64 accesses.
    local.get $q i32.load offset=8
    local.get $q i32.load offset=16 i32.add
    local.get $q i32.load offset=4 i32.add
    local.get $q i32.load offset=0 i32.add
    local.get $q i64.load offset=24 i32.wrap_i64 i32.add
    local.get $q i32.load offset=20 i32.add
    local.get $q i32.load8_u offset=1 i32.add
    local.get $q i32.load16_s offset=3 i32.add
    local.get $acc i32.add
    ${large})

  ;; 2. Large scaled offset (> 4 KiB): extent >= 0x1000 preserves X17 via W16 in WF-CHECK-END,
  ;;    so both pre- and post-4KiB accesses share ONE X17 base computation!
  (func (export "large_off") (param $p i32) (param $q i32) (param $n i32) (result i32)
    local.get $p i32.load offset=4
    local.get $p i32.load offset=4100 i32.add
    local.get $p i32.load offset=4096 i32.add
    local.get $p i32.load offset=12 i32.add
    local.get $p i32.load offset=0 i32.add
    ${large})

  ;; 3. Trap ordering: store BEFORE out-of-bounds load MUST commit before trapping!
  (func (export "store_then_trap") (param $p i32) (param $v i32) (param $n i32) (result i32)
    local.get $p local.get $v i32.store offset=0
    local.get $p i32.load offset=8
    local.get $p i32.load offset=12 i32.add
    ${large})

  ;; 4. Pure load followed by OOB store: pure backpatch is valid, zero memory written.
  (func (export "load_then_store") (param $p i32) (param $v i32) (param $n i32) (result i32)
    local.get $p i32.load offset=4
    local.get $p local.get $v i32.store offset=8
    ${large})

  ;; 5. Global.set freezes pure window: global MUST update before later OOB load traps!
  (func (export "global_freeze") (param $p i32) (param $v i32) (param $n i32) (result i32)
    local.get $p i32.load offset=4
    local.get $v global.set $g
    local.get $p i32.load offset=8 i32.add
    ${large})

  ;; 6. Div-by-zero freezes pure window: must trap with div-by-zero (-2), NOT hoisted OOB (0)!
  (func (export "div_freeze") (param $p i32) (param $d i32) (param $n i32) (result i32)
    local.get $p i32.load offset=4
    local.get $n local.get $d i32.div_s i32.add
    local.get $p i32.load offset=8 i32.add
    ${large})

  ;; 7. Clobber X17 with popcnt + mutate $p via WF-PIN-ADD and WF-PIN-BITS.
  (func (export "clobber_mutate") (param $p i32) (param $q i32) (param $n i32) (result i32)
    (local $a i32)
    local.get $p i32.load offset=4
    i32.popcnt local.set $a
    local.get $p i32.load offset=8 local.get $a i32.add local.set $a
    ;; Mutate $p via WF-PIN-ADD
    local.get $p i32.const 4 i32.add local.set $p
    local.get $p i32.load offset=4 local.get $a i32.add local.set $a
    ;; Mutate $p via WF-PIN-BITS (and)
    local.get $p i32.const 255 i32.and local.set $p
    local.get $p i32.load offset=4 local.get $a i32.add
    ${large})

  ;; 8. Read-modify-write via WF-MOV-DEPTH + WF-STORE-MEM (must share 1 bounds check!)
  (func (export "rmw_field") (param $p i32) (param $v i32) (param $n i32) (result i32)
    local.get $p
    local.get $p i32.load offset=8 local.get $v i32.add
    i32.store offset=8
    local.get $p i32.load offset=8
    ${large})

  ;; 9. WF-MOV-DEPTH safety: push $p, mutate $p before store -> store MUST use OLD $p!
  (func (export "store_mutated_base") (param $p i32) (param $v i32) (param $n i32) (result i32)
    local.get $p
    local.get $p i32.const 4 i32.add local.tee $p
    i32.store offset=0
    local.get $p i32.load offset=0
    ${large})

  ;; 10. Store-zero folding (STR WZR, [X17, #off]) with descending offsets -> 1 bounds check!
  (func (export "zero_fields") (param $p i32) (param $v i32) (param $n i32) (result i32)
    local.get $p i32.const 0 i32.store offset=12
    local.get $p i32.const 0 i32.store offset=8
    local.get $p i32.const 0 i32.store offset=4
    local.get $p i32.const 0 i32.store offset=0
    local.get $p i32.const 0 i32.store8 offset=13
    local.get $p i32.const 0 i32.store16 offset=14
    i32.const 1
    ${large})

  ;; 11. Interleaved two pinned pointers $p and $q (X15 and X14).
  (func (export "interleaved") (param $p i32) (param $q i32) (param $n i32) (result i32)
    local.get $p i32.load offset=0
    local.get $q i32.load offset=0 i32.add
    local.get $p i32.load offset=4 i32.add
    local.get $q i32.load offset=4 i32.add
    local.get $p i32.load offset=8 i32.add
    local.get $q i32.load offset=8 i32.add
    local.get $p i32.load offset=12 i32.add
    ${large})

  ;; 12. Lone load on pinned $p (plus a non-memory use of $p so WF-PIN stays on)
  ;;     -> must stay 4-insn WF-INDEX4? (0 CCMP W16,W23, 1 CCMP X22,X16)!
  (func (export "lone_load") (param $p i32) (param $q i32) (param $n i32) (result i32)
    local.get $p i32.load offset=4 local.get $p i32.add
    ${large})

  ;; 13. Branch/join invalidation: $p modified inside if branch!
  (func (export "branch_mutate") (param $p i32) (param $cond i32) (param $n i32) (result i32)
    (local $a i32)
    local.get $p i32.load offset=4 local.set $a
    local.get $cond
    if
      local.get $p i32.const 8 i32.add local.set $p
    end
    local.get $p i32.load offset=4 local.get $a i32.add
    ${large})

  ;; 14. Pinned/HPIN bitmask + shift + rotate + UBFX folding (Optimization 2).
  (func (export "pin_bits") (param $x i32) (param $y i32) (param $n i32) (result i32)
    (local $r i32)
    ;; Keep $y hot so it gets HPIN'd into X14 alongside $x in X15.
    local.get $x i32.const 0x3ff i32.and
    local.get $y i32.const 0x7ff800 i32.or i32.add
    local.get $x i32.const -256 i32.xor i32.add
    local.get $y i32.const 0x8000000f i32.and i32.add
    ;; Non-encodable masks must fall back cleanly!
    local.get $x i32.const 0x55555555 i32.and i32.add
    local.get $y i32.const 0 i32.or i32.add
    local.get $x i32.const -1 i32.xor i32.add
    ;; Shifts & rotates including edge counts 0, 31, 32, -1
    local.get $x i32.const 3 i32.shl i32.add
    local.get $y i32.const 0 i32.shl i32.add
    local.get $x i32.const 31 i32.shl i32.add
    local.get $y i32.const 35 i32.shr_s i32.add
    local.get $x i32.const -1 i32.shr_u i32.add
    local.get $y i32.const 5 i32.rotl i32.add
    local.get $x i32.const 7 i32.rotr i32.add
    ;; Bitfield extracts (shr_u + low-bit mask -> UBFX) and non-extract shr_u + mask
    local.get $x i32.const 8 i32.shr_u i32.const 255 i32.and i32.add
    local.get $y i32.const 28 i32.shr_u i32.const 255 i32.and i32.add
    local.get $x i32.const 32 i32.shr_u i32.const 0x3ff i32.and i32.add
    local.get $y i32.const 4 i32.shr_u i32.const 0x55555555 i32.and i32.add
    ;; Direct local.set into pinned local ($y) and in-place ($x)
    local.set $r
    local.get $y i32.const 4 i32.shr_u i32.const 0xfff i32.and local.set $y
    local.get $x i32.const 2 i32.shl local.set $x
    local.get $x i32.const 0xffff i32.and local.set $x
    local.get $r local.get $x i32.add local.get $y i32.add
    ${large})

  ;; 15. Pinned-to-pinned stores (WF-PIN-STORE-REG) and computed stores (WF-SLOT-MASK)
  ;;     with descending offsets -> 1 bounds check across all 5 stores!
  (func (export "pin_stores") (param $p i32) (param $q i32) (param $n i32) (result i32)
    local.get $p local.get $q i32.store offset=12
    local.get $p local.get $q i32.const 1 i32.add i32.store offset=8
    local.get $p local.get $p i32.store offset=4
    local.get $p local.get $q i32.store16 offset=2
    local.get $p local.get $q i32.store8 offset=0
    local.get $p i32.load offset=12
    local.get $p i32.load offset=8 i32.add
    local.get $p i32.load offset=4 i32.add
    local.get $p i32.load offset=0 i32.add
    ${large})

  ;; 16. Huge offset (> 16 KiB) to verify 64-bit address addition under WF-HW-GUARD.
  (func (export "huge_off") (param $p i32) (param $q i32) (param $n i32) (result i32)
    local.get $p i32.load offset=20000 local.get $p i32.add
    ${large})
)`;

fs.mkdirSync('build', { recursive: true });
fs.writeFileSync('build/boundsopt.wat', source);
execFileSync('wat2wasm', ['build/boundsopt.wat', '-o', 'build/boundsopt.wasm']);
const bytes = fs.readFileSync('build/boundsopt.wasm');
const api = new WebAssembly.Instance(new WebAssembly.Module(bytes)).exports;
const initial = Buffer.alloc(65536);
for (let i = 0; i < initial.length; i += 4) initial.writeUInt32LE((Math.imul(i + 7, 0x9e3779b1) ^ (i >>> 2)) >>> 0, i);

const names = Object.keys(api).filter(name => name !== 'memory');
const tests = [
  ['hpin_fields', 64, 256, 0],
  ['hpin_fields', 65520, 65504, 0],
  ['hpin_fields', 65524, 256, 0],     // $p+12..15 OOB
  ['hpin_fields', 64, 65505, 0],      // $q+24..31 OOB
  ['large_off', 128, 0, 0],
  ['large_off', 61432, 0, 0],         // 61432 + 4104 = 65536 (exact end, valid)
  ['large_off', 61433, 0, 0],         // 61433 + 4104 = 65537 (OOB)
  ['store_then_trap', 64, 0x11223344, 0],
  ['store_then_trap', 65532, 0x11223344, 0], // store [65532] MUST commit before load [65540] traps!
  ['store_then_trap', 65524, 0x55667788, 0], // store [65524] commits, load [65532] valid, load [65536] traps!
  ['load_then_store', 64, 0xdeadbeef, 0],
  ['load_then_store', 65528, 0xdeadbeef, 0], // load [65532] valid, store [65536] OOB -> zero writes
  ['global_freeze', 64, 0x77777777, 0],
  ['global_freeze', 65528, 0x12345678, 0],   // global $g MUST become 0x12345678 before load [65536] traps!
  ['div_freeze', 64, 3, 100],
  ['div_freeze', 65528, 0, 100],             // MUST trap with div-by-zero (-2), NOT OOB (0)!
  ['clobber_mutate', 64, 0, 0],
  ['clobber_mutate', 300, 0, 0],
  ['rmw_field', 128, 17, 0],
  ['rmw_field', 65528, 17, 0],
  ['store_mutated_base', 128, 0, 0],
  ['zero_fields', 256, 0, 0],
  ['zero_fields', 65520, 0, 0],
  ['zero_fields', 65521, 0, 0],
  ['interleaved', 64, 256, 0],
  ['interleaved', 65520, 65524, 0],
  ['interleaved', 65524, 256, 0],
  ['lone_load', 64, 0, 0],
  ['lone_load', 65532, 0, 0],
  ['branch_mutate', 64, 0, 0],
  ['branch_mutate', 64, 1, 0],
  ['pin_bits', 0x12345678, 0x9abcdef0, 0],
  ['pin_bits', -1, 0, 0],
  ['pin_bits', -2147483648, 2147483647, 0],
  ['pin_bits', 0, -1, 0],
  ['pin_stores', 128, 0x12345678, 0],
  ['pin_stores', 65520, 0xabcdef01, 0],
  ['pin_stores', 65521, 0xabcdef01, 0],
  ['huge_off', 128, 0, 0],
  ['huge_off', 45532, 0, 0],
  ['huge_off', 45533, 0, 0],
];

const hex = n => '0' + (n >>> 0).toString(16);
const aligned = Buffer.concat([bytes, Buffer.alloc(-bytes.length & 3)]);
const data = [aligned, initial];
const checks = [];
const view = Buffer.from(api.memory.buffer);
for (const [name, a, b, c] of tests) {
  initial.copy(view);
  let result = 0, status = -1;
  try {
    result = api[name](a, b, c) >>> 0;
  } catch (error) {
    if (!(error instanceof WebAssembly.RuntimeError)) throw error;
    status = name === 'div_freeze' && b === 0 ? -2 : 0;
  }
  const end = data.reduce((sum, part) => sum + part.length, 0);
  data.push(Buffer.from(view));
  const wantGlobal = name === 'global_freeze' ? (b >>> 0) : 0;
  checks.push(`${hex(names.indexOf(name))} ${hex(a)} ${hex(b)} ${hex(c)} BO-PREPARE ` +
    `BO-RUN ${hex(status)} ${hex(result)} ${hex(wantGlobal)} DATA ${hex(end)} + BO-RESULT`);
}

const fp = fs.readFileSync('web/js64.fth', 'utf8').match(/^CODE FP-ON .*;/m)[0];
const forth = String.raw`HEX
${fp}
FP-ON
DATA ${hex(bytes.length)} WASM-INSTANCE DROP
DATA ${hex(aligned.length)} + CONSTANT BO-INITIAL
CREATE BO-CONTEXT 10 ALLOT BO-CONTEXT 10 ERASE
CREATE BO-GLOBALS 10 ALLOT BO-GLOBALS 10 ERASE
CREATE BO-MEMORY 10000 ALLOT
CREATE BO-CODE 2000 ALLOT
BO-MEMORY BO-CONTEXT !
10000 BO-CONTEXT 4 + !
BO-GLOBALS BO-CONTEXT 8 + !
CODE WC-CALL
  A9BF4F12 A9BF6715 A9BF6F1A A9BF771C F81F8F1E 28C14EF0 F81F8F17 8B130293
  29405E72 8B120292 B9400A7D 8B1D029D 8B16029B D10012F6 5280801C 8B100290
  91001210 D63F0200 B9000E71 F8408717 F840871E A8C1771C A8C16F1A A8C16715 A8C14F12 ;
: BO-PREPARE ( id a b c -- )
  WF-LOCALS 3D8 ERASE  BO-GLOBALS 10 ERASE
  WF-LOCALS 168 + ! WF-LOCALS 160 + ! WF-LOCALS 158 + !
  WF-CHAIN-COMPILE WF-SITES @ 0= WF-ASSERT WF-PIN @ WF-ASSERT
  BO-CODE WF-PUBLISH BO-INITIAL BO-MEMORY 10000 MOVE ;
: BO-RUN ( -- result ) DI BO-CONTEXT BO-CODE WF-LOCALS WC-CALL EI ;
: BO-RESULT ( actual status expected want-global expected-memory -- )
  >R >R >R BO-CONTEXT C + @ = WF-ASSERT
  BO-CONTEXT C + @ -1 = IF R@ = WF-ASSERT ELSE DROP THEN R> DROP
  BO-GLOBALS @ R> = WF-ASSERT
  BO-MEMORY R> 4000 FOR 2DUP @ SWAP @ = WF-ASSERT 4 + SWAP 4 + SWAP NEXT 2DROP ;
\ Codegen assertions (avoid PICK: use variables).
VARIABLE BO-M VARIABLE BO-V
: BO-OCCURS ( mask val -- n )
  BO-V ! BO-M ! 0 WF-BYTES 4 / FOR
    WF-BYTES 4 / R@ - 4 * WF-DRAFT + @ BO-M @ AND BO-V @ = IF 1+ THEN
  NEXT ;
\ Verify hpin_fields: only 2 CCMP W16,W23 checks (1 for $p, 1 for $q) across 15 accesses!
0 WF-CHAIN-COMPILE WF-HPIN# @ 1 = WF-ASSERT
FFFFFFFF 7A573202 BO-OCCURS 2 = WF-ASSERT
\ Verify rmw_field: only 1 CCMP W16,W23 check across load + store + load!
7 WF-CHAIN-COMPILE FFFFFFFF 7A573202 BO-OCCURS 1 = WF-ASSERT
\ Verify zero_fields: only 1 CCMP W16,W23 check and 2 STP WZR,WZR,[X17,#off] (29007E3F masked)!
9 WF-CHAIN-COMPILE FFFFFFFF 7A573202 BO-OCCURS 1 = WF-ASSERT
FFC07FFF 29007E3F BO-OCCURS 2 = WF-ASSERT
\ Verify lone_load: stays 4-insn WF-INDEX4? (0 CCMP W16,W23, 1 CCMP X22,X16)!
B WF-CHAIN-COMPILE FFFFFFFF 7A573202 BO-OCCURS 0 = WF-ASSERT
FFFFFFFF FA5032C8 BO-OCCURS 1 = WF-ASSERT
\ Verify pin_bits: HPIN active AND folded shifts/masks emit UBFM/SBFM/EXTR/AND-imm from W14/W15!
D WF-CHAIN-COMPILE WF-HPIN# @ 1 = WF-ASSERT
\ At least 3 UBFM/SBFM/EXTR from W15 (Rn=F -> bits 9:5 = 1E0) and 2 from W14 (Rn=E -> 1C0),
\ plus shifted-register ADD ..., W15, LSL #imm (0B0Fxxxx) folded from shl+add!
7F8003E0 530001E0 BO-OCCURS 2 > WF-ASSERT
7F8003E0 530001C0 BO-OCCURS 1 > WF-ASSERT
FFFF0000 0B0F0000 BO-OCCURS 1 > WF-ASSERT
\ Verify large_off: WF-CHECK-END uses W16 (not W17), so ONLY 1 ADD X17, X18, W15, UXTW (8B2F4251)!
1 WF-CHAIN-COMPILE
FFFFFC1F 8B2F4011 BO-OCCURS 1 = WF-ASSERT
\ Verify pin_stores: HPIN active, ONLY 1 CCMP W16,W23 across 5 stores + 4 loads,
\ and direct STR W14,[X17,#12] (B9000E2E)!
E WF-CHAIN-COMPILE WF-HPIN# @ 1 = WF-ASSERT
FFFFFFFF 7A573202 BO-OCCURS 1 = WF-ASSERT
FFFFFFFF B9000E2E BO-OCCURS 1 = WF-ASSERT
\ Hardware guard codegen checks (WF-HW-GUARD = -1): zero software bounds checks,
\ zero trap epilogue, 64-bit huge-offset indexing, and preserved STP/X17 reuse!
: BO-SUM ( -- n ) 0 10 FOR 10 R@ - WF-CHAIN-COMPILE WF-BYTES + NEXT ;
VARIABLE BO-SW-BYTES  VARIABLE BO-HW-BYTES
BO-SUM BO-SW-BYTES !
-1 WF-HW-GUARD !
BO-SUM BO-HW-BYTES !
BO-HW-BYTES @ BO-SW-BYTES @ U< WF-ASSERT
\ hpin_fields: 0 CCMP W16,W23, 0 CCMP X22,X16, 0 CMP X22,W_addr, 0 trap epilogue
0 WF-CHAIN-COMPILE
FFFFFFFF 7A573202 BO-OCCURS 0= WF-ASSERT
FFFFFFFF FA5032C8 BO-OCCURS 0= WF-ASSERT
FFE0FFFF EB2042DF BO-OCCURS 0= WF-ASSERT
WF-MEM-EXIT @ 0= WF-ASSERT
\ large_off: 0 bounds checks, 1 ADD X17,X18,W15,UXTW (8B2F4251)
1 WF-CHAIN-COMPILE
FFFFFFFF 7A573202 BO-OCCURS 0= WF-ASSERT
WF-MEM-EXIT @ 0= WF-ASSERT
FFFFFC1F 8B2F4011 BO-OCCURS 1 = WF-ASSERT
\ zero_fields: 0 bounds checks, STILL fuses 2 STP WZR,WZR,[X17,#off]!
9 WF-CHAIN-COMPILE
FFFFFFFF 7A573202 BO-OCCURS 0= WF-ASSERT
WF-MEM-EXIT @ 0= WF-ASSERT
FFC07FFF 29007E3F BO-OCCURS 2 = WF-ASSERT
\ lone_load: 0 bounds checks, 0 trap epilogue
B WF-CHAIN-COMPILE
FFFFFFFF 7A573202 BO-OCCURS 0= WF-ASSERT
FFFFFFFF FA5032C8 BO-OCCURS 0= WF-ASSERT
WF-MEM-EXIT @ 0= WF-ASSERT
\ huge_off (offset=20000): 64-bit ADD X16,X16,W_addr,UXTW (8B204210) + LDR W_,[X18,X16] (B8706A40)!
F WF-CHAIN-COMPILE
FFFFFFFF 7A573202 BO-OCCURS 0= WF-ASSERT
WF-MEM-EXIT @ 0= WF-ASSERT
FFE0FFFF 8B204210 BO-OCCURS 1 = WF-ASSERT
FFFFFFE0 B8706A40 BO-OCCURS 1 = WF-ASSERT
0 WF-HW-GUARD !
: BO-REPORT ." HW-CODEGEN sw=" BO-SW-BYTES @ DECIMAL U. ." hw=" BO-HW-BYTES @ U. HEX CR ; BO-REPORT
\ Run all execution + trap + global + full-memory checks with fusions off AND on!
0 WF-MEMORY-FUSIONS !
${checks.join('\n')}
16 WF-MEMORY-FUSIONS !
${checks.join('\n')}
." PASS bounds-opt " ${hex(tests.length * 2)} U. CR BYE`;

run('arm', 'wasm-bounds-opt', ['web/wasm.fth'], forth, Buffer.concat(data), 60000).then(out => {
  assert.match(out, /PASS bounds-opt/, out.slice(-1200));
  const hw = out.match(/HW-CODEGEN [^\r\n]+/);
  if (hw) console.log(hw[0]);
  console.log(`PASS ${tests.length * 2} bounds-opt execution, trap-order, global, full-memory, and codegen checks`);
}).catch(error => { console.error(error); process.exitCode = 1; });
