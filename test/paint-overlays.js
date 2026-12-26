#!/usr/bin/env node
// Compare shadow and rounded translucent overlay pixels in full-width and clipped strips.
const fs = require('fs');
const { run } = require('./paint.js');
const dir = 'build/paint-overlays';
fs.mkdirSync(dir, { recursive: true });
const top = dir + '/top.fth';
fs.writeFileSync(top, 'HEX 2D00000 DP !\n');

const records = [];
const record = (kind, x, y, w, h, color, radius = 0, extra = 0) =>
  records.push([kind, x, y, w, h, color, radius && (radius | 0xf0000), extra]);
function button(x, y, w, h, radius, blur, offset, backdrop = 0xb312141a) {
  record(7, x, y + offset, w, h, 0xcc000000, radius, blur);
  record(1, x, y, w, h, backdrop, radius);
  record(4, x, y, w, h, 0xd7dcdcd7, radius, 3);
}
button(42, 1271, 420, 420, 210, 36, 6);
button(779, 1492, 162, 162, 81, 18, 3);
button(899, 1260, 175, 175, 87, 30, 6);
button(708, 1260, 168, 168, 42, 30, 6);
button(24, 26, 192, 168, 29, 30, 6);
button(-40, 82, 120, 120, 60, 22, 11);
button(1060, 1691, 79, 53, 25, 11, -14);
button(873, 28, 132, 123, 61, 0, 0);
record(1, 251, 708, 597, 226, 0x6b17171b, 21);
record(1, 251, 401, 597, 229, 0xff007f7f);
const binary = Buffer.alloc(32 * records.length);
records.flat().forEach((n, i) => binary.writeUInt32LE(n >>> 0, 4*i));

const sources = cpu => [
  top, ...['html', 'letters', 'css', 'rules', 'classes', 'layout', 'grid', 'places',
    'paint', ...(cpu === 'arm' ? ['paint64'] : [])].map(f => `web/${f}.fth`)
];
const coverCases = [];
for (let mask = 0; mask < 16; mask++) {
  for (const y of [-1, 0, 7, 16, 23, 47, 48, 53, 63, 64]) {
    for (const ring of [0, 3, 16]) {
      const sample = [mask % 3 - 1, y, 64, 64, ((mask & 15) << 16) | 16, ring,
        [0, 1, 124, 254, 255][(mask + ring) % 5], 66];
      coverCases.push(sample.map(n => (n >>> 0).toString(16).toUpperCase()).join(' ') + ' CHECK-COVER');
    }
  }
}
const words = (cpu, n) => `
${cpu === 'arm' ? 'QUICK-PAINT' : ''}
DATA 10000 + CONSTANT PICTURE-BASE
CREATE SAVED-COVER 100 ALLOT
: CHECK-COVER ( x y w h radius ring alpha n -- )
  BOX-W ! ALPHA# ! >R >R R-H ! R-W ! P-Y ! P-X ! 0 R-X ! 0 R-Y !
  R> R> SHAPE! COV-PLAIN COV SAVED-COVER BOX-W @ MOVE COV-ROW
  COV SAVED-COVER BOX-W @ SAME? 0= IF S" rounded coverage differs" ERROR THEN ;
${coverCases.join('\n')}
: SLICE ( y h x w -- )
  ALL-W ! DUP AT-X ! SWAP ALL-H !
  OVER AT-Y ! SWAP 438 * + 4 * PICTURE-BASE + TO ! 10E0 BOX-LINE !
  234669 INK! AT-X @ AT-Y @ ALL-W @ ALL-H @ FILL-AREA
  DATA ${records.length.toString(16).toUpperCase()} FOR DUP DRAW 20 + NEXT DROP ;
: FULL ( -- ) 0 6F0 0 438 SLICE ;
: STRIPS ( -- ) 0 12 FOR DUP 60 0 438 SLICE 60 + NEXT 30 0 438 SLICE ;
: CLIPPED ( -- ) 4A3 13D 4D 3E9 SLICE ;
: DIGEST ( -- n )
  811C9DC5 PICTURE-BASE 438 6F0 * FOR DUP @ ROT XOR 1000193 * SWAP 4 + NEXT DROP ;
VARIABLE BENCH-XT
: SAMPLE ( xt -- )
  BENCH-XT ! TICKS ${n.toString(16).toUpperCase()} FOR BENCH-XT @ EXECUTE NEXT
  TICKS SWAP - F4240 UM* HZ UM/MOD NIP U. DIGEST U. CR ;
' FULL SAMPLE ' STRIPS SAMPLE ' CLIPPED SAMPLE
." overlays passed" CR
BYE
`;

async function test(cpu) {
  const n = cpu === 'arm' ? 30 : 1;
  const out = await run(cpu, 'paint-overlays', sources(cpu), words(cpu, n), binary);
  const samples = [...out.matchAll(/^([\dA-F]+) ([\dA-F]+)\s*$/gm)];
  if (!out.includes('overlays passed') || samples.length !== 3) throw Error(out.slice(-1500));
  for (const [i, row] of samples.entries()) {
    console.log(`${cpu} ${['full','strips','clipped'][i]} ${(parseInt(row[1],16) / n).toFixed(2)} us, hash ${row[2]}`);
  }
  if (samples.some(row => row[2] !== '6CDFB390')) throw Error('overlay pixels differ from the reference');
}
(async () => {
  for (const cpu of process.argv.slice(2).length ? process.argv.slice(2) : ['arm', 'js']) await test(cpu);
})().catch(error => { console.error(error.message); process.exitCode = 1; });
