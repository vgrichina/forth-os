// Compare ARM constant folding against WebAssembly and the expected code size.
const assert = require('node:assert/strict');
const { run } = require('./paint');
const leb = n => {
  const bytes = [];
  for (;;) {
    const low = n & 127;
    n >>= 7;
    const done = (n === 0 && !(low & 64)) || (n === -1 && !!(low & 64));
    bytes.push(low | (done ? 0 : 128));
    if (done) return bytes;
  }
};
const leb64 = n => {
  const bytes = [];
  for (;;) {
    const low = Number(n & 127n);
    n >>= 7n;
    const done = (n === 0n && !(low & 64)) || (n === -1n && !!(low & 64));
    bytes.push(low | (done ? 0 : 128));
    if (done) return bytes;
  }
};
const unsigned = n => n < 128 ? [n] : [128 | (n & 127), ...unsigned(n >>> 7)];
const section = (id, bytes) => [id, ...unsigned(bytes.length), ...bytes];
const samples = [0, 1, -1, -2147483648, 2147483647, 0x12345678, -0x12345678];
const chunks = [];
let count = 0;
function fixture(ops, compact) {
  const body = [0, 32, 0, ...ops, 11];
  const binary = new Uint8Array([
    0,97,115,109,1,0,0,0, ...section(1,[1,96,1,127,1,127]),
    ...section(3,[1,0]), ...section(7,[1,1,97,0,0]), ...section(10,[1,...unsigned(body.length),...body])
  ]);
  const fn = new WebAssembly.Instance(new WebAssembly.Module(binary)).exports.a;
  const header = Buffer.alloc(32);
  header.set([body.length, samples.length, +compact, 0], 0);
  header.set(body, 4);
  chunks.push(header);
  for (const value of samples) {
    const data = Buffer.alloc(8);
    data.writeInt32LE(value, 0);
    data.writeInt32LE(fn(value), 4);
    chunks.push(data);
    count++;
  }
}
for (const op of [0x74,0x75,0x76,0x77,0x78]) {
  for (const shift of [0,1,4,9,16,31,32,63,-1,2147483647,-2147483648]) {
    fixture([65,...leb(shift),op], true);
  }
}
const masks = [1,0x3ff,0x78780000,0x7ff800,0x7fffffff,-2147483648,0x8000000f|0,-256,0, -1];
for (const op of [0x71,0x72,0x73]) {
  for (const mask of masks) {
    fixture([65,...leb(mask),op], ![0, -1, 0x78780000].includes(mask));
  }
}
for (const shift of [0,1,12,31,36,-1]) {
  for (const mask of [1,0x3ff,0x7fffffff,0x3fc,0, -1,0x55555555]) {
    fixture([65,...leb(shift),0x76,65,...leb(mask),0x71], [1,0x3ff,0x7fffffff,-1].includes(mask));
  }
}
for (const op of [0x6c,0x6e,0x70]) {
  for (const n of [1,2,8,1024,0x40000000,-2147483648,3,-1]) {
    fixture([65,...leb(n),op], n !== 3 && n !== -1);
  }
}
for (const op of [0x86,0x87,0x88,0x89,0x8a]) {
  for (const shift of [0n,1n,32n,63n,64n,-1n,4294967308n,-4294967297n]) {
    for (const high of [false, true]) {
      fixture([0xac,66,...leb64(shift),op,...high ? [66,32,0x88] : [],0xa7], false);
    }
  }
}
chunks.push(Buffer.alloc(32));
const test = `HEX
VARIABLE CASE# VARIABLE BODY-XT
: FAIL-CASE ." FAIL case " DECIMAL CASE# @ . HEX WF-BYTES . WF-LOCALS @ . CR BYE ;
: IMM-CASE ( fixture -- next )
  DUP 4 + OVER C@ 1 1 WASM-BODY BODY-XT !
  DUP 2 + C@ IF WF-BYTES 18 = 0= IF FAIL-CASE THEN THEN
  DUP 1+ C@ SWAP 20 + SWAP FOR
    1 CASE# +! DUP @ WF-LOCALS ! 0 0 WF-MEMORY
    WF-LOCALS BODY-XT @ EXECUTE OVER 4 + @ = WF-OK? -1 = AND 0= IF FAIL-CASE THEN
    8 +
  NEXT ;
: ALL-IMMS 0 CASE# ! DATA BEGIN DUP C@ WHILE IMM-CASE REPEAT DROP ; ALL-IMMS
DECIMAL CASE# @ . ." native immediate cases" CR BYE`;
run('arm', 'wasm-immediates-native', ['web/wasm.fth'], test, Buffer.concat(chunks), 25000).then(out => {
  console.log(out.trim());
  assert.ok(out.includes(count + ' native immediate cases'));
}).catch(error => { console.error(error); process.exitCode = 1; });
