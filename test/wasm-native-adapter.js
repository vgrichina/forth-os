// The caller uses the wrapper's live arguments and the actual target.
const assert = require('node:assert/strict');
const { run } = require('./paint');
const compiler = process.env.WASM_FTH || 'web/wasm.fth';
const f32 = value => {
  const bytes = Buffer.alloc(4);
  bytes.writeFloatLE(value);
  return [0x43, ...bytes];
};
const bodies = [
  [0, 0x23, 0, 0x10, 0, 0x0b],                    // global -> import
  [0, 0x10, 1, 0x0b],                              // call the adapter
  [0, 0x23, 0, 0x10, 0, 0x41, 1, 0x6a, 0x0b],    // extra work after call
  [0, 0x10, 3, 0x0b],                              // must call index 3
  [0, 0x20, 0, ...[2, 1, 2, 1, 2, 1].flatMap((v, i) =>
    [...f32(v), i & 1 ? 0x92 : 0x94]), 0x0b],
  [0, 0x20, 0, 0x10, 5, 0x0b],
  [0, 0x41, 4, 0x12, 0, 0x0b],                    // constant -> tail import
  [0, 0x12, 7, 0x0b],
  [0, 0x23, 0, 0x04, 0x40, 0x00, 0x0b, 0x20, 0, 0x10, 0, 0x0b], // guard if (g0) unreachable; call 0
  [0, 0x20, 0, 0x10, 9, 0x0b],                    // calls guarded adapter (9) -> forwards to 0!
  [0, 0x23, 0, 0x04, 0x40, 0x00, 0x0b, 0x20, 0, 0x41, 7, 0x6a, 0x0b], // guarded leaf with unreachable
  [0, 0x20, 0, 0x10, 11, 0x0b],                   // inlines guarded leaf (11)
  // 13: leaf with local aliasing hazard (pushes local 0, mutates local 0, returns old + new!)
  [0, 0x20, 0, 0x20, 0, 0x41, 5, 0x6a, 0x21, 0, 0x20, 0, 0x6a, 0x0b],
  [0, 0x20, 0, 0x10, 13, 0x0b],                   // 14: calls aliasing leaf (13)
];
let offset = 0;
const ranges = bodies.map(body => {
  const start = offset;
  offset += body.length;
  return [start, offset].map(n => '0' + n.toString(16) + ' ,').join(' ');
});
const forth = `HEX NATIVE-ON
CODE ENABLE-FP D2A00600 D5181040 D5033FDF ;
ENABLE-FP
CREATE TYPES 81 C, 80 C, C2 C, ALIGN
CREATE SIGNATURES 0 , 1 , 1 , 1 , 1 , 2 , 2 , 1 , 1 , 0 , 0 , 0 , 0 , 0 , 0 ,
CREATE RANGES ${ranges.join(' ')}
CREATE FLAG FF C, ALIGN CREATE GLOBALS 4 ALLOT
VARIABLE CHECKS VARIABLE SITE-OFFSET
: CHECK 1 CHECKS +! 0= IF ." FAIL " CHECKS @ U. CR BYE THEN ;
: COMPILE-FN ( id sites -- xt )
  >R WF-SEPARATE WF-SITES @ R> = CHECK
  WF-SITES @ IF WF-OFFSETS @ SITE-OFFSET ! THEN
  ALIGN DP @ WF-BYTES ALLOT DUP WF-PUBLISH ;
: SETUP ( -- )
  GLOBALS WF-LOCALS 150 + ! 0 0 WF-MEMORY ;
: SITE ( xt -- descriptor ) SITE-OFFSET @ + ;
-1 WF-INDEXED ! 1 WF-NF ! F WF-FUNC# !
DATA WF-MOD ! ${offset.toString(16)} WF-MOD# !
3 WF-TYPE# ! TYPES WF-SIGS ! SIGNATURES WF-TYPEIDS ! RANGES WF-RANGES !
1 WF-G# ! FLAG WF-GT !
2 1 COMPILE-FN CONSTANT FORWARD
FORWARD SITE @ 0= CHECK FORWARD SITE 4 + @ 1 = CHECK
33 GLOBALS ! SETUP WF-LOCALS FORWARD EXECUTE 1 = CHECK
WF-OK? 1 = CHECK WF-LOCALS FORWARD SITE 8 + @ + @ 33 = CHECK
66 GLOBALS ! SETUP WF-LOCALS FORWARD EXECUTE DROP
WF-LOCALS FORWARD SITE 8 + @ + @ 66 = CHECK
4 1 COMPILE-FN SITE DUP @ 3 = CHECK 4 + @ 0= CHECK
8 1 COMPILE-FN CONSTANT FORWARD-TAIL
FORWARD-TAIL SITE @ 40000000 = CHECK
SETUP WF-LOCALS FORWARD-TAIL EXECUTE DROP
WF-LOCALS FORWARD-TAIL SITE 8 + @ + @ 4 = CHECK
6 0 COMPILE-FN CONSTANT FLOAT-LEAF
3F800000 WF-LOCALS 158 + ! 0 WF-LOCALS 15C + !
SETUP WF-LOCALS FLOAT-LEAF EXECUTE 41700000 = CHECK
WF-OK? -1 = CHECK
A 1 COMPILE-FN CONSTANT GUARD-ADAPT
GUARD-ADAPT SITE @ 0= CHECK GUARD-ADAPT SITE 4 + @ 1 = CHECK
0 GLOBALS ! 42 WF-LOCALS 158 + ! SETUP WF-LOCALS GUARD-ADAPT EXECUTE 1 = CHECK
WF-OK? 1 = CHECK WF-LOCALS GUARD-ADAPT SITE 8 + @ + @ 42 = CHECK
1 GLOBALS ! 42 WF-LOCALS 158 + ! SETUP WF-LOCALS GUARD-ADAPT EXECUTE DROP
WF-OK? -5 = CHECK
C 0 COMPILE-FN CONSTANT GUARD-LEAF
0 GLOBALS ! 20 WF-LOCALS 158 + ! SETUP WF-LOCALS GUARD-LEAF EXECUTE 27 = CHECK
WF-OK? -1 = CHECK
1 GLOBALS ! 20 WF-LOCALS 158 + ! SETUP WF-LOCALS GUARD-LEAF EXECUTE DROP
WF-OK? -5 = CHECK
E 0 COMPILE-FN CONSTANT ALIAS-LEAF
A WF-LOCALS 158 + ! SETUP WF-LOCALS ALIAS-LEAF EXECUTE 19 = CHECK
WF-OK? -1 = CHECK
DECIMAL ." PASS " CHECKS @ . CR BYE`;
run('arm', 'wasm-native-adapter', [compiler], forth, Buffer.from(bodies.flat()), 20000).then(out => {
  console.log(out.trim());
  assert.match(out, /PASS 30\b/);
}).catch(error => { console.error(error); process.exitCode = 1; });
