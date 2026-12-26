// Compare adjacent set/get pairs with equivalent bodies separated by nop.
const assert = require('node:assert/strict');
const { run } = require('./paint');
const leb = n => n < 128 ? [n] : [128 | (n & 127), ...leb(n >>> 7)];
const section = (id, bytes) => [id, ...leb(bytes.length), ...bytes];
const bodies = [];
function pair(prefix, suffix) {
  bodies.push([...prefix, ...suffix, 11], [...prefix, 1, ...suffix, 11]);
}
// Non-canonical LEB encodings of the same index must compare equal.
pair([0,32,0,33,1], [32,129,0,32,1,106]);
pair([0,32,0,33,1], [32,0,32,1,106]);
pair([0,32,0,36,128,0], [35,0,35,0,106]);
pair([0,32,0,36,0], [35,1,35,0,106]);
pair([1,1,126,32,0,173,66,32,134,33,2], [32,2,66,32,136,167]);
const wasm = Buffer.from([
  0,97,115,109,1,0,0,0,
  ...section(1, [1,96,2,127,127,1,127]),
  ...section(3, [bodies.length, ...bodies.map(() => 0)]),
  ...section(6, [2,127,1,65,0,11,127,1,65,7,11]),
  ...section(10, [bodies.length, ...bodies.flatMap(b => [...leb(b.length), ...b])]),
]);
new WebAssembly.Module(wasm);
const test = `HEX
CREATE INPUTS 11 , 22 ,
DATA ${wasm.length.toString(16).toUpperCase()} WASM-INSTANCE CONSTANT INSTANCE
: CHECK 0= IF ." bad forwarded slot" CR BYE THEN ;
: RUN-ONE ( id -- result bytes ) INSTANCE SWAP WASM-FUNCTION >R
  INPUTS 2 0 0 R> WASM-RUN WF-BYTES ;
: PAIR ( id result saved -- )
  >R OVER RUN-ONE >R OVER = CHECK
  SWAP 1+ RUN-ONE R> - R> = CHECK = CHECK ;
0 22 4 PAIR
2 22 0 PAIR
4 22 C PAIR
6 18 0 PAIR
8 11 4 PAIR
." PASS forwarded Wasm slots" CR BYE`;
run('arm', 'wasm-forward-native', ['web/wasm.fth'], test, wasm).then(out => {
  console.log(out.trim());
  assert.match(out, /PASS forwarded Wasm slots/);
}).catch(error => { console.error(error); process.exitCode = 1; });
