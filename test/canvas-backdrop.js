#!/usr/bin/env node
// Compare a deferred solid canvas backdrop with the same operations materialized eagerly.
const fs = require('fs');
const { run } = require('./paint.js');
fs.mkdirSync('build/canvas-backdrop', { recursive: true });
fs.writeFileSync('build/canvas-backdrop/top.fth', 'HEX 2D00000 DP !\n');
const f32 = new DataView(new ArrayBuffer(4));
const floats = (...values) => values.map(v => {
  f32.setFloat32(0, v);
  return f32.getUint32(0).toString(16).toUpperCase();
}).join(' ');
const sources = cpu => ['build/canvas-backdrop/top.fth', ...[
  'html', 'letters', 'css', 'rules', 'classes', 'layout', 'grid', 'places', 'paint',
  ...(cpu === 'arm' ? ['paint64', 'canvas64'] : [cpu === 'js' ? 'canvasjs' : 'canvas86', 'canvaspl']),
  'path2d', 'canvas2d'
].map(f => `web/${f}.fth`)];
const words = (cpu, n) => `
${cpu === "arm" ? "QUICK-PAINT" : ""}
DATA 2000000 + 3000000 K-ROOM
VARIABLE SOURCE   VARIABLE STAGE   VARIABLE OUTPUT   VARIABLE EAGER   VARIABLE CROPPED
CREATE READ-PIXEL 4 ALLOT
: CHECK 0= IF S" canvas backdrop mismatch" ERROR THEN ;
VARIABLE FRAME# VARIABLE EXTRA
9A EB K-NEW SOURCE ! 190 292 K-NEW STAGE ! 438 6F0 K-NEW OUTPUT !
SOURCE @ K-ON FF1199EE 0 K-COLOR ${floats(0, 0, 41, 235)} K-FILL-RECT
8011DD30 0 K-COLOR ${floats(41, 30, 50, 180)} K-FILL-RECT
: MATERIALIZE EAGER @ IF K-BITS DROP THEN ;
: FRAME ( -- )
  1 FRAME# +! SOURCE @ K-ON FRAME# @ 1 AND IF FF667788 ELSE FFDD6633 THEN 0 K-COLOR
  ${floats(18, 25, 16, 16)} K-FILL-RECT
  EXTRA @ IF ${floats(18, 190, 16, 16)} K-FILL-RECT THEN
  STAGE @ K-ON 0 K-SMOOTH
  ${floats(0, 0, 400, 658)} K-CLEAR-RECT MATERIALIZE
  SOURCE @ K-PIXELS ${floats(0, 0, 154, 235, 78, 40, 154, 235)} K-DRAW
  OUTPUT @ K-ON 0 K-SMOOTH
  ${floats(0, 0, 1080, 1776)} K-CLEAR-RECT MATERIALIZE
  FF008080 0 K-COLOR ${floats(0, 0, 1080, 1776)} K-FILL-RECT MATERIALIZE
  STAGE @ K-PIXELS CROPPED @ IF ${floats(78, 40, 154, 235)} ELSE ${floats(0, 0, 400, 658)} THEN
  ${floats(0, 64, 1080, 1648)} K-DRAW ;
: DIGEST ( k -- hash )
  K-PIXELS * 811C9DC5 SWAP FOR OVER @ XOR 1000193 * SWAP 4 + SWAP NEXT NIP ;
: US F4240 UM* HZ UM/MOD NIP ;
: SAMPLE ( mode -- )
  DUP EAGER ! 0 FRAME# ! TICKS ${n.toString(16).toUpperCase()} FOR FRAME NEXT TICKS SWAP - US
  SWAP . . OUTPUT @ DIGEST U. CR ;
: CHECK-DAMAGE ( -- )
  0 EAGER ! 0 FRAME# ! FRAME K-CHANGED IF 2DROP 2DROP THEN
  K-SCALE-CANVAS @ OUTPUT @ = CHECK
  0 FRAME# ! FRAME K-CHANGED 0= CHECK
  FRAME K-CHANGED CHECK 1 100 WITHIN CHECK 1 180 WITHIN CHECK 40 600 WITHIN CHECK 1 130 WITHIN CHECK ;
: DISCARD-BOX ( -- ) K-CHANGED CHECK 2DROP 2DROP ;
: CHECK-GAP ( -- )
  -1 EXTRA ! FRAME DISCARD-BOX FRAME DISCARD-BOX
  K-SCALE-GAP-H @ 170 > CHECK
  K-SCALE-GAP-Y @ 40 300 WITHIN CHECK
  K-SCALE-GAP-Y @ K-SCALE-GAP-H @ + 220 700 WITHIN CHECK
  \\ A second draw before the report must retain the first one's damage.
  FRAME FRAME DISCARD-BOX K-SCALE-GAP-H @ 0= CHECK
  FRAME DISCARD-BOX K-SCALE-GAP-H @ 170 > CHECK
  0 EXTRA ! ;
: CHECK-READS ( -- )
  OUTPUT @ K-ON FF563412 0 K-COLOR ${floats(0, 0, 1080, 1776)} K-FILL-RECT
  READ-PIXEL 0 0 1 1 K-GET READ-PIXEL @ FF563412 = CHECK
  ${floats(0, 0, 1080, 1776)} K-CLEAR-RECT
  OUTPUT @ K-PIXELS 2DROP @ 0= CHECK
  FF001199 0 K-COLOR ${floats(0, 0, 1080, 1776)} K-FILL-RECT
  SOURCE @ K-ON OUTPUT @ K-PIXELS ${floats(0, 0, 1, 1, 0, 0, 1, 1)} K-DRAW
  READ-PIXEL 0 0 1 1 K-GET READ-PIXEL @ FF001199 = CHECK
  OUTPUT @ K-ON FF0102FF 0 K-COLOR ${floats(0, 0, 1080, 1776)} K-FILL-RECT
  FF456789 READ-PIXEL ! READ-PIXEL 1 1 0 0 0 0 1 1 K-PUT
  READ-PIXEL 0 0 1 1 K-GET READ-PIXEL @ FF456789 = CHECK
  READ-PIXEL 1 0 1 1 K-GET READ-PIXEL @ FF0102FF = CHECK ;
VARIABLE SMALL
111 3B K-NEW SMALL !
: RESCALE
  SMALL @ K-ON 0 K-SMOOTH
  ${floats(0, 0, 273, 59)} K-CLEAR-RECT MATERIALIZE
  FF976543 0 K-COLOR ${floats(0, 0, 273, 59)} K-FILL-RECT MATERIALIZE
  SOURCE @ K-PIXELS ${floats(7, 11, 53, 13, 3, 1, 263, 57)} K-DRAW ;
: PATCHES ( eager -- hash )
  EAGER ! SOURCE @ K-ON ${floats(0, 0, 154, 235)} K-CLEAR-RECT RESCALE
  SOURCE @ K-ON 80447733 0 K-COLOR ${floats(7, 11, 1, 1)} K-FILL-RECT RESCALE
  SMALL @ DIGEST
  SOURCE @ K-ON FF0A2244 0 K-COLOR ${floats(59, 23, 1, 1)} K-FILL-RECT RESCALE
  SMALL @ DIGEST XOR
  SOURCE @ K-ON 80554132 0 K-COLOR ${floats(21, 12, 3, 8)} K-FILL-RECT
  ${floats(45, 12, 2, 8)} K-FILL-RECT RESCALE SMALL @ DIGEST XOR
  SOURCE @ K-ON ${floats(22, 13, 1, 1)} K-CLEAR-RECT RESCALE SMALL @ DIGEST XOR ;
: BOTH 1 SAMPLE 0 SAMPLE 0 SAMPLE 1 SAMPLE CHECK-DAMAGE CHECK-GAP ;
0 CROPPED ! BOTH  -1 CROPPED ! BOTH
CHECK-READS
1 PATCHES 0 PATCHES = CHECK
." backdrop passed" CR
BYE
`;

async function test(cpu) {
  const n = cpu === 'arm' && !process.env.TCG ? 24 : 4;
  const out = await run(cpu, 'canvas-backdrop2', sources(cpu), words(cpu, n), undefined, 360000);
  const samples = [...out.matchAll(/^([01]) ([\dA-F]+) ([\dA-F]+)\s*$/gm)];
  if (!out.includes('backdrop passed') || samples.length !== 8 || samples[0][3] === samples[4][3])
    throw Error(out.slice(-1600));
  for (const [label, group] of [['whole', samples.slice(0, 4)], ['cropped', samples.slice(4)]]) {
    if (new Set(group.map(row => row[3])).size !== 1) throw Error(out.slice(-1600));
    const timings = [1, 0].map(mode => group.filter(row => +row[1] === mode).map(row => parseInt(row[2], 16) / n));
    console.log(`${cpu} ${label} pixels agree. Eager ${timings[0].join(', ')} us/frame, deferred ${timings[1].join(', ')} us/frame.`);
  }
}
(async () => {
  for (const cpu of process.argv.slice(2).length ? process.argv.slice(2) : ['arm', 'js']) await test(cpu);
})().catch(error => { console.error(error.message); process.exitCode = 1; });
