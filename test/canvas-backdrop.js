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
  SOURCE @ K-ON ${floats(22, 13, 1, 1)} K-CLEAR-RECT RESCALE SMALL @ DIGEST XOR
  \\ Opaque sub-span change inside a row that has transparent pixels outside the span.
  SOURCE @ K-ON FF112233 0 K-COLOR ${floats(25, 13, 10, 4)} K-FILL-RECT RESCALE SMALL @ DIGEST XOR
  \\ Full-row opaque change across the entire source crop.
  SOURCE @ K-ON FF335577 0 K-COLOR ${floats(7, 11, 53, 13)} K-FILL-RECT RESCALE SMALL @ DIGEST XOR
  SOURCE @ K-ON FF446688 0 K-COLOR ${floats(7, 11, 53, 13)} K-FILL-RECT RESCALE SMALL @ DIGEST XOR ;
CREATE ROW-A 190 ALLOT   CREATE ROW-B 190 ALLOT   CREATE ROW-C 190 ALLOT
: RESET-ROWS ( -- ) 64 FOR R@ 1- DUP FF010203 * FF000000 OR DUP K-3RD 4 * ROW-A + ! SWAP 4 * ROW-B + ! NEXT ;
: FLIP-A ( i -- ) 4 * ROW-A + DUP @ 1 XOR SWAP ! ;
: CHK-DIFF ( n x0 x1 -- ) >R >R ROW-A ROW-B ROT K-DIFF-SPAN R> R> ROT = >R = R> AND CHECK ;
: CHK-ONE ( n i -- ) DUP FLIP-A 2DUP DUP 1+ CHK-DIFF FLIP-A DROP ;
: CHK-PAIR ( n i j -- ) 2DUP FLIP-A FLIP-A K-3RD K-3RD K-3RD 1+ CHK-DIFF FLIP-A FLIP-A DROP ;
: CHECK-DIFF-SPAN ( -- )
  RESET-ROWS
  0 0 0 CHK-DIFF  1 0 0 CHK-DIFF  3 0 0 CHK-DIFF  4 0 0 CHK-DIFF
  F 0 0 CHK-DIFF  10 0 0 CHK-DIFF 11 0 0 CHK-DIFF 1F 0 0 CHK-DIFF
  20 0 0 CHK-DIFF 21 0 0 CHK-DIFF 40 0 0 CHK-DIFF 41 0 0 CHK-DIFF
  1 0 CHK-ONE  5 0 CHK-ONE  5 4 CHK-ONE  11 0 CHK-ONE  11 10 CHK-ONE
  21 0 CHK-ONE 21 1F CHK-ONE 21 20 CHK-ONE
  41 0 CHK-ONE 41 1 CHK-ONE 41 3 CHK-ONE 41 4 CHK-ONE 41 F CHK-ONE
  41 10 CHK-ONE 41 11 CHK-ONE 41 1F CHK-ONE 41 20 CHK-ONE 41 21 CHK-ONE
  41 2F CHK-ONE 41 30 CHK-ONE 41 3F CHK-ONE 41 40 CHK-ONE
  41 0 40 CHK-PAIR 41 5 32 CHK-PAIR 41 10 30 CHK-PAIR 41 1F 20 CHK-PAIR 41 3 23 CHK-PAIR ;
: CHK-OPQ-AT ( n i val -- )
  SWAP 4 * ROW-A + DUP @ >R TUCK ! >R
  ROW-A SWAP K-OPAQUE-ROW? 0= CHECK
  R> R> SWAP ! ;
: CHECK-OPAQUE-ROW ( -- )
  RESET-ROWS
  ROW-A 0 K-OPAQUE-ROW? CHECK  ROW-A 1 K-OPAQUE-ROW? CHECK  ROW-A 3 K-OPAQUE-ROW? CHECK
  ROW-A 4 K-OPAQUE-ROW? CHECK  ROW-A F K-OPAQUE-ROW? CHECK  ROW-A 10 K-OPAQUE-ROW? CHECK
  ROW-A 11 K-OPAQUE-ROW? CHECK ROW-A 1F K-OPAQUE-ROW? CHECK ROW-A 20 K-OPAQUE-ROW? CHECK
  ROW-A 21 K-OPAQUE-ROW? CHECK ROW-A 41 K-OPAQUE-ROW? CHECK
  41 0 FE123456 CHK-OPQ-AT  41 1 0 CHK-OPQ-AT  41 F FE000000 CHK-OPQ-AT
  41 10 FEFFFFFF CHK-OPQ-AT 41 11 0 CHK-OPQ-AT 41 1F FE112233 CHK-OPQ-AT
  41 20 80112233 CHK-OPQ-AT 41 40 FE000001 CHK-OPQ-AT ;
: REF-OVER-ONE ( dst src -- out )
  DUP 18 RSHIFT DUP 0= IF 2DROP EXIT THEN
  FF XOR ?DUP IF
    ROT SWAP K-PART
    2DUP FF00FF AND SWAP FF00FF AND + DUP 1000100 AND DUP 8 RSHIFT - OR FF00FF AND
    ROT ROT 8 RSHIFT FF00FF AND SWAP 8 RSHIFT FF00FF AND + DUP 1000100 AND DUP 8 RSHIFT - OR FF00FF AND 8 LSHIFT OR
  ELSE NIP THEN ;
: CHK-OVER-CASE ( n bg -- )
  >R
  R@ ROW-B 45 K-FLOOD
  R@ ROW-C 45 K-FLOOD
  DUP FOR R@ 1- 4 * DUP ROW-B + @ SWAP ROW-A + @ REF-OVER-ONE R@ 1- 4 * ROW-B + ! NEXT
  ROW-C ROW-A K-3RD K-OVER
  ROW-B ROW-C 45 K-ROW= CHECK
  R@ ROW-C 45 K-FLOOD
  ROW-C ROW-A ROT R> K-OVER-BG
  ROW-B ROW-C 45 K-ROW= CHECK ;
: CHK-OVER-LENS ( bg -- )
  >R 0 R@ CHK-OVER-CASE 1 R@ CHK-OVER-CASE 7 R@ CHK-OVER-CASE 8 R@ CHK-OVER-CASE
  9 R@ CHK-OVER-CASE 1F R@ CHK-OVER-CASE 20 R@ CHK-OVER-CASE 21 R@ CHK-OVER-CASE
  28 R@ CHK-OVER-CASE 40 R@ CHK-OVER-CASE 41 R> CHK-OVER-CASE ;
VARIABLE SAV-ADDR  VARIABLE SAV-VAL
: CHK-OVER-AT ( i val bg -- )
  >R SWAP 4 * ROW-A + DUP SAV-ADDR ! DUP @ SAV-VAL ! !
  41 R> CHK-OVER-CASE
  SAV-VAL @ SAV-ADDR @ ! ;
: CHECK-OVER ( -- )
  \\ 1. All-opaque source across all boundary lengths and backgrounds
  RESET-ROWS  0 CHK-OVER-LENS  FF123456 CHK-OVER-LENS  80224466 CHK-OVER-LENS
  \\ 2. Single non-opaque pixel in every 8-pixel sub-block of a 32-pixel chunk + tail
  0 80112233 FF335577 CHK-OVER-AT  7 0 FF335577 CHK-OVER-AT
  8 01010101 80442211 CHK-OVER-AT  F FEFEFEFE FEFEFEFE CHK-OVER-AT
  10 80808080 FFFFFFFF CHK-OVER-AT 17 0 0 CHK-OVER-AT
  18 7F402010 FF112233 CHK-OVER-AT 1F 807F7F7F FF808080 CHK-OVER-AT
  20 80112233 FF335577 CHK-OVER-AT 40 80112233 FF335577 CHK-OVER-AT
  \\ 3. All-transparent source across all lengths and backgrounds
  0 ROW-A 45 K-FLOOD  0 CHK-OVER-LENS  FF123456 CHK-OVER-LENS  80224466 CHK-OVER-LENS
  \\ 4. Single non-transparent pixel inside an all-transparent 32-pixel chunk + tail
  0 FF112233 FF335577 CHK-OVER-AT  7 80102030 FF335577 CHK-OVER-AT
  8 FF445566 80224466 CHK-OVER-AT  17 01000101 FF112233 CHK-OVER-AT
  1F 80706050 0 CHK-OVER-AT        20 FF998877 FF335577 CHK-OVER-AT
  40 80402010 FF335577 CHK-OVER-AT
  \\ 5. Overlapping downward K-COPY (to <= from) across 32-pixel boundaries
  RESET-ROWS
  ROW-A 4 + ROW-A 41 K-COPY  ROW-B 4 + ROW-A 41 K-ROW= CHECK
  RESET-ROWS
  ROW-A 10 + ROW-A 35 K-COPY ROW-B 10 + ROW-A 35 K-ROW= CHECK
  RESET-ROWS
  ROW-A 20 + ROW-A 30 K-COPY ROW-B 20 + ROW-A 30 K-ROW= CHECK ;
VARIABLE CP-SRC  VARIABLE CP-DST  VARIABLE CP-REF  VARIABLE CP-N
800 K-GRAB CP-SRC !  800 K-GRAB CP-DST !  800 K-GRAB CP-REF !
: SEED-CP ( -- )
  200 FOR R@ 1- DUP 9E3779B1 * FF000000 OR DUP K-3RD 4 * CP-SRC @ + !
    DUP K-3RD 4 * CP-DST @ + ! SWAP 4 * CP-REF @ + ! NEXT ;
: REF-COPY ( from to n -- ) FOR OVER @ OVER ! 4 + SWAP 4 + SWAP NEXT 2DROP ;
: CHK-CP-DISJOINT ( soff doff n -- )
  CP-N ! SEED-CP
  OVER 4 * CP-SRC @ + OVER 4 * CP-DST @ + CP-N @ K-COPY
  SWAP 4 * CP-SRC @ + SWAP 4 * CP-REF @ + CP-N @ REF-COPY
  CP-DST @ CP-REF @ 200 K-ROW= CHECK ;
: CHK-CP-OVERLAP ( shift n -- )
  CP-N ! SEED-CP
  DUP 4 * CP-DST @ + CP-DST @ CP-N @ K-COPY
  4 * CP-REF @ + CP-REF @ CP-N @ REF-COPY
  CP-DST @ CP-REF @ 200 K-ROW= CHECK ;
: CHECK-COPY ( -- )
  \\ Same-address no-op across small, medium and large counts
  SEED-CP  CP-DST @ CP-DST @ 0 K-COPY  CP-DST @ CP-DST @ 6 K-COPY  CP-DST @ CP-DST @ 90 K-COPY
  CP-DST @ CP-REF @ 200 K-ROW= CHECK
  \\ Every length 0..44 (covers all binary tail bits + 32/64 boundaries) with aligned and unaligned mod-16B offsets
  45 FOR
    0 0 R@ 1- CHK-CP-DISJOINT
    1 0 R@ 1- CHK-CP-DISJOINT
    0 1 R@ 1- CHK-CP-DISJOINT
    3 1 R@ 1- CHK-CP-DISJOINT
  NEXT
  \\ Medium (32..127) and large (>=128) counts with unaligned offsets
  0 1 7F CHK-CP-DISJOINT
  1 2 80 CHK-CP-DISJOINT  2 1 81 CHK-CP-DISJOINT  3 0 105 CHK-CP-DISJOINT  0 3 140 CHK-CP-DISJOINT
  \\ Overlapping downward copies (to <= from) across 1, 2, 4, 8, 16, 31, 32, 64 px shifts and >128 px counts
  1 1 CHK-CP-OVERLAP   1 6 CHK-CP-OVERLAP   1 1F CHK-CP-OVERLAP  1 20 CHK-CP-OVERLAP
  1 21 CHK-CP-OVERLAP  1 80 CHK-CP-OVERLAP  1 95 CHK-CP-OVERLAP
  2 85 CHK-CP-OVERLAP  4 87 CHK-CP-OVERLAP  7 89 CHK-CP-OVERLAP  8 90 CHK-CP-OVERLAP
  F 91 CHK-CP-OVERLAP  10 92 CHK-CP-OVERLAP 1F 93 CHK-CP-OVERLAP 20 94 CHK-CP-OVERLAP
  40 96 CHK-CP-OVERLAP ;
VARIABLE SAME-SRC   VARIABLE SAME-DST
100 100 K-NEW SAME-SRC !   100 100 K-NEW SAME-DST !
: SEED-SAME-SRC ( -- )
  SAME-SRC @ K-ON ${floats(0, 0, 256, 256)} K-CLEAR-RECT
  FF123456 0 K-COLOR ${floats(0, 0, 128, 256)} K-FILL-RECT
  80408020 0 K-COLOR ${floats(128, 0, 64, 256)} K-FILL-RECT
  FFAA5511 0 K-COLOR ${floats(200, 32, 48, 192)} K-FILL-RECT ;
: RUN-SAME-BLIT ( eager -- hash )
  EAGER ! SEED-SAME-SRC
  \\ Full-canvas contiguous 1:1 over deferred clearRect (bg = 0)
  SAME-DST @ K-ON ${floats(0, 0, 256, 256)} K-CLEAR-RECT MATERIALIZE
  SAME-SRC @ K-PIXELS ${floats(0, 0, 256, 256, 0, 0, 256, 256)} K-DRAW
  SAME-DST @ DIGEST
  \\ Full-canvas contiguous 1:1 over deferred opaque fillRect (bg != 0)
  SAME-DST @ K-ON FF224466 0 K-COLOR ${floats(0, 0, 256, 256)} K-FILL-RECT MATERIALIZE
  SAME-SRC @ K-PIXELS ${floats(0, 0, 256, 256, 0, 0, 256, 256)} K-DRAW
  SAME-DST @ DIGEST XOR
  \\ Full-canvas contiguous 1:1 over deferred translucent fillRect
  SAME-DST @ K-ON 80335577 0 K-COLOR ${floats(0, 0, 256, 256)} K-FILL-RECT MATERIALIZE
  SAME-SRC @ K-PIXELS ${floats(0, 0, 256, 256, 0, 0, 256, 256)} K-DRAW
  SAME-DST @ DIGEST XOR
  \\ Sub-rect 1:1 over deferred clearRect (all 4 borders non-empty)
  SAME-DST @ K-ON ${floats(0, 0, 256, 256)} K-CLEAR-RECT MATERIALIZE
  SAME-SRC @ K-PIXELS ${floats(17, 23, 139, 113, 37, 51, 139, 113)} K-DRAW
  SAME-DST @ DIGEST XOR
  \\ Sub-rect 1:1 over deferred colored fillRect (all 4 borders non-empty)
  SAME-DST @ K-ON FF775533 0 K-COLOR ${floats(0, 0, 256, 256)} K-FILL-RECT MATERIALIZE
  SAME-SRC @ K-PIXELS ${floats(17, 23, 139, 113, 37, 51, 139, 113)} K-DRAW
  SAME-DST @ DIGEST XOR
  \\ Already-materialized non-deferred 1:1 draw (both sub-rect and full-canvas)
  SAME-SRC @ K-PIXELS ${floats(0, 0, 256, 256, 0, 0, 256, 256)} K-DRAW
  SAME-DST @ DIGEST XOR ;
VARIABLE OPQ-A   VARIABLE OPQ-B   VARIABLE OPQ-C   VARIABLE OPQ-HINT
100 100 K-NEW OPQ-A !   100 100 K-NEW OPQ-B !   140 F0 K-NEW OPQ-C !
: MAYBE-OPQ ( k -- ) OPQ-HINT @ IF K-OPAQUE? ELSE DROP 0 THEN K-SRC-OPAQUE ! ;
: RUN-OPQ-CHAIN ( hint -- hash )
  OPQ-HINT !
  \\ Start opaque via full-canvas fillRect, keep opaque through translucent source-over overlay
  OPQ-A @ K-ON FF112233 0 K-COLOR ${floats(0, 0, 256, 256)} K-FILL-RECT
  OPQ-A @ K-OPAQUE? CHECK
  8044AA66 0 K-COLOR ${floats(10, 20, 90, 80)} K-FILL-RECT
  OPQ-A @ K-OPAQUE? CHECK
  \\ 1:1 full-canvas over deferred clearRect propagates opacity
  OPQ-B @ K-ON ${floats(0, 0, 256, 256)} K-CLEAR-RECT
  OPQ-B @ K-OPAQUE? 0= CHECK
  OPQ-A @ MAYBE-OPQ OPQ-A @ K-PIXELS ${floats(0, 0, 256, 256, 0, 0, 256, 256)} K-DRAW
  OPQ-HINT @ IF OPQ-B @ K-OPAQUE? CHECK THEN
  OPQ-B @ DIGEST
  \\ 1:1 full-canvas over deferred opaque #000 fillRect (Quake II K-OVER-BG -> K-COPY path)
  OPQ-A @ K-ON FF000000 0 K-COLOR ${floats(0, 0, 256, 256)} K-FILL-RECT
  OPQ-B @ MAYBE-OPQ OPQ-B @ K-PIXELS ${floats(0, 0, 256, 256, 0, 0, 256, 256)} K-DRAW
  OPQ-A @ K-OPAQUE? CHECK
  OPQ-A @ DIGEST XOR
  \\ 1:1 sub-rect over deferred transparent clearRect must NOT mark dst opaque
  OPQ-B @ K-ON ${floats(0, 0, 256, 256)} K-CLEAR-RECT
  OPQ-A @ MAYBE-OPQ OPQ-A @ K-PIXELS ${floats(10, 12, 120, 100, 30, 40, 120, 100)} K-DRAW
  OPQ-B @ K-OPAQUE? 0= CHECK
  OPQ-B @ DIGEST XOR
  \\ 1:1 sub-rect over deferred opaque fillRect stays opaque
  OPQ-B @ K-ON FF332211 0 K-COLOR ${floats(0, 0, 256, 256)} K-FILL-RECT
  OPQ-A @ MAYBE-OPQ OPQ-A @ K-PIXELS ${floats(10, 12, 120, 100, 30, 40, 120, 100)} K-DRAW
  OPQ-B @ K-OPAQUE? CHECK
  OPQ-B @ DIGEST XOR
  \\ 1:1 over already-materialized destination
  OPQ-A @ MAYBE-OPQ OPQ-A @ K-PIXELS ${floats(5, 7, 100, 90, 20, 30, 100, 90)} K-DRAW
  OPQ-B @ K-OPAQUE? CHECK
  OPQ-B @ DIGEST XOR
  \\ Scaled bilinear draw onto deferred opaque fillRect (direct K-PICK + K-FILL-FRAME)
  OPQ-C @ K-ON 1 K-SMOOTH FF000000 0 K-COLOR ${floats(0, 0, 320, 240)} K-FILL-RECT
  OPQ-B @ MAYBE-OPQ OPQ-B @ K-PIXELS ${floats(0, 0, 256, 256, 16, 12, 288, 216)} K-DRAW
  OPQ-C @ K-OPAQUE? CHECK
  OPQ-C @ DIGEST XOR
  \\ Scaled nearest-neighbor repeated draw (skips K-OPAQUE-SPAN?)
  OPQ-C @ K-ON 0 K-SMOOTH FF000000 0 K-COLOR ${floats(0, 0, 320, 240)} K-FILL-RECT
  OPQ-B @ MAYBE-OPQ OPQ-B @ K-PIXELS ${floats(0, 0, 256, 256, 0, 0, 320, 240)} K-DRAW
  OPQ-B @ K-ON FFCC5511 0 K-COLOR ${floats(40, 50, 20, 20)} K-FILL-RECT
  OPQ-C @ K-ON 0 K-SMOOTH FF000000 0 K-COLOR ${floats(0, 0, 320, 240)} K-FILL-RECT
  OPQ-B @ MAYBE-OPQ OPQ-B @ K-PIXELS ${floats(0, 0, 256, 256, 0, 0, 320, 240)} K-DRAW
  OPQ-C @ K-OPAQUE? CHECK
  OPQ-C @ DIGEST XOR
  \\ Direct K-RESET followed by partial opaque fill at (0,0) must NOT falsely report opaque
  OPQ-A @ K-ON FF112233 0 K-COLOR ${floats(0, 0, 256, 256)} K-FILL-RECT
  OPQ-A @ K-OPAQUE? CHECK
  K-RESET
  OPQ-A @ K-OPAQUE? 0= CHECK
  FF445566 0 K-COLOR ${floats(0, 0, 8, 8)} K-FILL-RECT
  OPQ-A @ K-OPAQUE? 0= CHECK
  \\ K-PUT and clearRect and non-source-over ops invalidate opacity
  FF112233 0 K-COLOR ${floats(0, 0, 256, 256)} K-FILL-RECT OPQ-A @ K-OPAQUE? CHECK
  80112233 READ-PIXEL ! READ-PIXEL 1 1 0 0 0 0 1 1 K-PUT OPQ-A @ K-OPAQUE? 0= CHECK
  FF112233 0 K-COLOR ${floats(0, 0, 256, 256)} K-FILL-RECT OPQ-A @ K-OPAQUE? CHECK
  ${floats(10, 10, 4, 4)} K-CLEAR-RECT OPQ-A @ K-OPAQUE? 0= CHECK
  FF112233 0 K-COLOR ${floats(0, 0, 256, 256)} K-FILL-RECT OPQ-A @ K-OPAQUE? CHECK
  A K-OP-IS FF112233 0 K-COLOR ${floats(10, 10, 4, 4)} K-FILL-RECT 0 K-OP-IS OPQ-A @ K-OPAQUE? 0= CHECK ;
: REF-PRE-ONE ( px -- out )
  DUP 18 RSHIFT DUP FF = IF DROP EXIT THEN
  OVER FF000000 AND ROT FF000000 OR ROT K-PART FFFFFF AND OR ;
: CHK-PRE-CASE ( n -- )
  0 ROW-B 45 K-FLOOD  0 ROW-C 45 K-FLOOD
  DUP FOR R@ 1- 4 * ROW-A + @ REF-PRE-ONE R@ 1- 4 * ROW-B + ! NEXT
  ROW-A ROW-C ROT K-PRE
  ROW-B ROW-C 45 K-ROW= CHECK ;
: CHK-PRE-LENS ( -- )
  0 CHK-PRE-CASE 1 CHK-PRE-CASE 7 CHK-PRE-CASE 8 CHK-PRE-CASE 9 CHK-PRE-CASE
  1F CHK-PRE-CASE 20 CHK-PRE-CASE 21 CHK-PRE-CASE 28 CHK-PRE-CASE 40 CHK-PRE-CASE 41 CHK-PRE-CASE ;
: CHK-PRE-AT ( i val -- )
  SWAP 4 * ROW-A + DUP SAV-ADDR ! DUP @ SAV-VAL ! !
  41 CHK-PRE-CASE
  SAV-VAL @ SAV-ADDR @ ! ;
: CHECK-PRE ( -- )
  RESET-ROWS  CHK-PRE-LENS
  0 80112233 CHK-PRE-AT  7 0 CHK-PRE-AT  8 0180C0FF CHK-PRE-AT  F FE123456 CHK-PRE-AT
  10 80808080 CHK-PRE-AT 1F 7F402010 CHK-PRE-AT 20 80112233 CHK-PRE-AT 40 40AA5511 CHK-PRE-AT
  804488CC ROW-A 45 K-FLOOD  CHK-PRE-LENS ;
VARIABLE ST-SRC   VARIABLE ST-DST   VARIABLE ST-BUF
40 30 K-NEW ST-SRC !   10E CB K-NEW ST-DST !   40 30 * 4 * K-GRAB ST-BUF !
: CHECK-STRETCH ( -- )
  \\ Full-canvas opaque K-PUT marks canvas opaque; translucent full-canvas K-PUT does not.
  40 30 * FOR R@ 1- DUP 12345 * FF000000 OR SWAP 4 * ST-BUF @ + ! NEXT
  ST-SRC @ K-ON ST-BUF @ 40 30 0 0 0 0 40 30 K-PUT
  ST-SRC @ K-OPAQUE? CHECK
  \\ 4.22x nearest-neighbor (64x48 -> 270x203): direct opaque K-STRETCH-NN must match non-opaque path.
  ST-DST @ K-ON 0 K-SMOOTH FF112233 0 K-COLOR ${floats(0, 0, 270, 203)} K-FILL-RECT K-BITS DROP
  0 K-SRC-OPAQUE ! ST-SRC @ K-PIXELS ${floats(0, 0, 64, 48, 0, 0, 270, 203)} K-DRAW
  ST-DST @ DIGEST
  ST-DST @ K-ON 0 K-SMOOTH FF445566 0 K-COLOR ${floats(0, 0, 270, 203)} K-FILL-RECT K-BITS DROP
  -1 K-SRC-OPAQUE ! ST-SRC @ K-PIXELS ${floats(0, 0, 64, 48, 0, 0, 270, 203)} K-DRAW
  ST-DST @ DIGEST = CHECK
  \\ 1.69x nearest-neighbor (64x48 -> 108x81) with sub-rect offset.
  ST-DST @ K-ON 0 K-SMOOTH FF112233 0 K-COLOR ${floats(0, 0, 270, 203)} K-FILL-RECT K-BITS DROP
  0 K-SRC-OPAQUE ! ST-SRC @ K-PIXELS ${floats(0, 0, 64, 48, 17, 13, 108, 81)} K-DRAW
  ST-DST @ DIGEST
  ST-DST @ K-ON 0 K-SMOOTH FF112233 0 K-COLOR ${floats(0, 0, 270, 203)} K-FILL-RECT K-BITS DROP
  -1 K-SRC-OPAQUE ! ST-SRC @ K-PIXELS ${floats(0, 0, 64, 48, 17, 13, 108, 81)} K-DRAW
  ST-DST @ DIGEST = CHECK
  \\ Exact 4.0x (dx=0x4000), >5x upscale, narrow widths (1..5), and fractional source start (mid-pixel lead).
  ST-DST @ K-ON 0 K-SMOOTH FF112233 0 K-COLOR ${floats(0, 0, 270, 203)} K-FILL-RECT K-BITS DROP
  0 K-SRC-OPAQUE ! ST-SRC @ K-PIXELS ${floats(0, 0, 64, 48, 0, 0, 256, 192)} K-DRAW
  ST-DST @ DIGEST
  ST-DST @ K-ON 0 K-SMOOTH FF112233 0 K-COLOR ${floats(0, 0, 270, 203)} K-FILL-RECT K-BITS DROP
  -1 K-SRC-OPAQUE ! ST-SRC @ K-PIXELS ${floats(0, 0, 64, 48, 0, 0, 256, 192)} K-DRAW
  ST-DST @ DIGEST = CHECK
  ST-DST @ K-ON 0 K-SMOOTH FF112233 0 K-COLOR ${floats(0, 0, 270, 203)} K-FILL-RECT K-BITS DROP
  0 K-SRC-OPAQUE ! ST-SRC @ K-PIXELS ${floats(7.75, 5.25, 29, 21, 3, 2, 263, 197)} K-DRAW
  ST-DST @ DIGEST
  ST-DST @ K-ON 0 K-SMOOTH FF112233 0 K-COLOR ${floats(0, 0, 270, 203)} K-FILL-RECT K-BITS DROP
  -1 K-SRC-OPAQUE ! ST-SRC @ K-PIXELS ${floats(7.75, 5.25, 29, 21, 3, 2, 263, 197)} K-DRAW
  ST-DST @ DIGEST = CHECK
  ST-DST @ K-ON 0 K-SMOOTH FF112233 0 K-COLOR ${floats(0, 0, 270, 203)} K-FILL-RECT K-BITS DROP
  0 K-SRC-OPAQUE ! ST-SRC @ K-PIXELS ${floats(1, 1, 1, 1, 10, 10, 5, 5)} K-DRAW
  ST-DST @ DIGEST
  ST-DST @ K-ON 0 K-SMOOTH FF112233 0 K-COLOR ${floats(0, 0, 270, 203)} K-FILL-RECT K-BITS DROP
  -1 K-SRC-OPAQUE ! ST-SRC @ K-PIXELS ${floats(1, 1, 1, 1, 10, 10, 5, 5)} K-DRAW
  ST-DST @ DIGEST = CHECK
  \\ Translucent pixel in full-canvas K-PUT must clear opacity.
  80112233 ST-BUF @ 20 + !
  ST-SRC @ K-ON ST-BUF @ 40 30 0 0 0 0 40 30 K-PUT
  ST-SRC @ K-OPAQUE? 0= CHECK ;
${cpu === 'arm' ? `
VARIABLE SM-DST1  VARIABLE SM-DST2
2000 K-GRAB SM-DST1 !  2000 K-GRAB SM-DST2 !
: CHK-SM-ROW ( sx step w deeper -- )
  DEEPER ! BOX-W ! X-STEP ! SAMPLE-X !
  FF335577 SM-DST1 @ 450 K-FLOOD  FF335577 SM-DST2 @ 450 K-FLOOD
  SM-DST1 @ SMOOTH-PLAIN  SM-DST2 @ SMOOTH-NATIVE
  SM-DST1 @ SM-DST2 @ 450 K-ROW= CHECK ;
: CHECK-SMOOTH ( -- )
  ST-SRC @ K-PIXELS DROP DUP S-W ! S-WIDE ! S-FROM ! 0 S-X ! 0 S-Y !
  40 30 * FOR R@ 1- DUP 12345 * FF000000 OR SWAP 4 * ST-BUF @ + ! NEXT
  ST-SRC @ K-ON ST-BUF @ 40 30 0 0 0 0 40 30 K-PUT
  3 SOURCE-ROW ROW1 ! 4 SOURCE-ROW ROW2 !
  \\ 4.22x, 1.69x, downscale, dy=0, ROW1=ROW2, leading clamp, odd widths
  1E57 3CAE 10E 80 CHK-SM-ROW
  4BDA 97B4 6C C3 CHK-SM-ROW
  0 18000 29 55 CHK-SM-ROW
  1E57 3CAE 10E 0 CHK-SM-ROW
  3 SOURCE-ROW ROW2 !  1E57 3CAE 10E 80 CHK-SM-ROW
  4 SOURCE-ROW ROW2 !
  0 3CAE 1 77 CHK-SM-ROW  0 3CAE 3 77 CHK-SM-ROW  0 3CAE 4 77 CHK-SM-ROW  0 3CAE 5 77 CHK-SM-ROW
  \\ Translucent + transparent pixels in source
  80112233 3 SOURCE-ROW 20 + !  0 4 SOURCE-ROW 40 + !
  1E57 3CAE 10E 80 CHK-SM-ROW  1E57 3CAE 10E 0 CHK-SM-ROW
  \\ All-transparent source rows (early-exit path in SMOOTH-FAST-V)
  3 SOURCE-ROW 100 ERASE  4 SOURCE-ROW 100 ERASE
  1E57 3CAE 10E 80 CHK-SM-ROW  1E57 3CAE 10E 0 CHK-SM-ROW ;
` : ': CHECK-SMOOTH ;'}
: BOTH 1 SAMPLE 0 SAMPLE 0 SAMPLE 1 SAMPLE CHECK-DAMAGE CHECK-GAP ;
0 CROPPED ! BOTH  -1 CROPPED ! BOTH
CHECK-READS
CHECK-DIFF-SPAN
CHECK-OPAQUE-ROW
CHECK-OVER
CHECK-COPY
CHECK-PRE
CHECK-STRETCH
CHECK-SMOOTH
1 PATCHES 0 PATCHES = CHECK
1 RUN-SAME-BLIT 0 RUN-SAME-BLIT = CHECK
0 RUN-OPQ-CHAIN -1 RUN-OPQ-CHAIN = CHECK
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
