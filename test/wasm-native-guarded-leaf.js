// A taken inlined guard skips an invalid memory access. A falling guard
// preserves the caller's live value and the atomic access's trap checks.
const assert = require('node:assert/strict');
const { run } = require('./paint');
const compiler = process.env.WASM_FTH || 'web/wasm.fth';
const leaf = [
  0, 0x20, 0, 0x41, 0, 0x48, 4, 0x40, 0x41, 7, 0x0f, 0x0b,
  0x20, 0, 0xfe, 0x10, 2, 0, 0x45, 4, 0x40, 0x41, 9, 0x0f, 0x0b,
  0x20, 0, 0x28, 2, 0, 0x0b,
];
const caller = [0, 0x41, 20, 0x20, 0, 0x10, 0, 0x6a, 0x0b];
const hex = n => '0' + n.toString(16);
const forth = `HEX NATIVE-ON
50000000 PHYS CONSTANT MEMORY
VARIABLE COUNT#
: CHECK 1 COUNT# +! 0= IF ." FAIL " COUNT# @ U. CR BYE THEN ;
: DECLARE ( offset size index -- )
  10 * WF-FUNCS + >R R@ C + ! DATA + R@ 8 + ! 1 R@ ! 1 R> 4 + ! ;
: COMPILE-FN ( id -- xt )
  WF-SEPARATE WF-SITES @ 0= CHECK ALIGN DP @ WF-BYTES ALLOT DUP WF-PUBLISH ;
: SETUP ( arg -- )
  WF-LOCALS 158 + ! 0 WF-LOCALS 15C + ! MEMORY 100 WF-MEMORY ;
0 WF-INDEXED ! 2 WF-FUNC# ! -1 WF-HAS-MEM !
0 ${hex(leaf.length)} 0 DECLARE
${hex(leaf.length)} ${hex(caller.length)} 1 DECLARE
1 COMPILE-FN CONSTANT INLINE-GUARD
MEMORY 100 ERASE 5 MEMORY !
-1 SETUP WF-LOCALS INLINE-GUARD EXECUTE 1B = CHECK WF-OK? -1 = CHECK
4 SETUP WF-LOCALS INLINE-GUARD EXECUTE 1D = CHECK WF-OK? -1 = CHECK
0 SETUP WF-LOCALS INLINE-GUARD EXECUTE 19 = CHECK WF-OK? -1 = CHECK
1 SETUP WF-LOCALS INLINE-GUARD EXECUTE DROP WF-OK? -4 = CHECK
100 SETUP WF-LOCALS INLINE-GUARD EXECUTE DROP WF-OK? 0= CHECK
DECIMAL ." PASS " COUNT# @ . CR BYE`;
run('arm', 'wasm-native-guarded-leaf', [compiler], forth, Buffer.from([...leaf, ...caller]), 20000).then(out => {
  console.log(out.trim());
  assert.match(out, /PASS 9\b/);
}).catch(error => { console.error(error); process.exitCode = 1; });
