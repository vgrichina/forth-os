#!/usr/bin/env node
// Direct GPU Canvas2D fast path tests for isolated page boxes (domcanvas.fth + gltiles.fth).
// Tests:
//   1. Guest-side (domcanvas.fth): safety detection, damage suppression, object-fit:contain,
//      HUD DOM updates, overlay fallback & recovery, rounded/opacity/clip/downsample/multi-canvas/stuck rejection.
//   2. Host-side (gltiles.fth): boxed descriptor validation, GPU texture upload & edge clamping,
//      zero-tile-repaint steady-state updates, 512-wide single-read fast path, malicious descriptor
//      rejection (ISOLATION.md), and pinch/find/off fallback.
require('./ends');
const fs = require('fs'), { spawn, execFileSync } = require('child_process');
const macOS = require('../mac/build');
const { run } = require('./paint.js');
process.chdir(__dirname + '/..');

let failed = 0;
const say = (ok, ...what) => { console.log(ok ? 'ok  ' : 'FAIL', 'c2d-box', ...what); failed |= !ok; };

const GUEST_FILES = [
  'url', 'html', 'text', 'letters', 'css', 'rules', 'classes', 'layout',
  'grid', 'places', 'get', 'change', 'paint', 'paint64', 'canvas64', 'path2d', 'canvas2d',
  'js64', 'jsheap', 'jsnum', 'jsval', 'jslex', 'jsparse', 'jsrun', 'jscoro', 'jsgen', 'jslib',
  'jspre', 'jshost', 'jsmath', 'jstext', 'jsbytes', 'jsjson', 'jsdate', 'jsasync', 'jsmaps',
  'jsproxy', 'jsuni', 'jsregexp', 'jsuri', 'jsbig', 'jsintl', 'jsiter', 'js', 'jsarm', 'jsmods',
  'wasm', 'waops', 'domjs', 'dom', 'domcanvas'
];

const GUEST_PRE = `HEX
: 2SWAP ROT >R ROT R> ;
: BYTES> MOVE ;
: NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;
: INCLUDED -1 THROW ;
VARIABLE CWD VARIABLE WD VARIABLE BUF>
: PARENT -1 THROW ; : LOOKUP -1 THROW ; : FETCH -1 THROW ; : FOUND 2DROP 0 ;
CREATE VGA FA0 ALLOT : CRTC 2DROP ;
VARIABLE POS VARIABLE ATTR : AT 50 * + POS ! ; : PUT DROP ; : BLANKS 2DROP ;
: CANVAS-NEW-DUMMY ;
2D00000 DP !
`;

const GUEST_AFTER_DOM = `HEX
CREATE GLASS 168 , 200 , 3 , 0 , 0 ,
: GLASS@ ( i -- n ) 4 * GLASS + @ ;
: SMALLER ( n -- v ) N>F ZOOM @ N>F F/ F>V ;
: X-AT 0 I-ARG ZOOM @ * 3 GLASS@ +  1 I-ARG ZOOM @ * 4 GLASS@ +  TO-DATE D-AT NODE>V ;  2 M: at
: X-VIEW 0 I-ARG 6 UMIN DUP 3 < IF GLASS@ INT>V EXIT THEN DUP 3 = IF DROP 4 GLASS@ SMALLER EXIT THEN DUP 6 = IF DROP QUIRKS @ 1 = BOOL>V EXIT THEN TO-DATE 4 = IF PAGE-W ELSE PAGE-H THEN SMALLER ;  1 M: view
: X-SCROLL DROP UNDEF ;  1 M: scroll
: X-AIM DROP UNDEF ;  1 M: aim
: X-SHOW 2DROP UNDEF ;  2 M: show
: X-FOCUS 2DROP DROP UNDEF ;  3 M: focus
: X-ABORT 0 REQ ! UNDEF ;  0 M: abort
: X-STORAGE-READ DROP NULL ;  1 M: storageRead
: X-STORAGE-WRITE 2DROP FALSE ;  2 M: storageWrite
: CANVAS-NEW DROP 1 EDITS# +! ;
: TEST-LOG ( a u -- ) TYPE CR ;  ' TEST-LOG 'LOGGED !
`;

const GUEST_HARNESS = `HEX
VARIABLE DMG-CALLS  0 DMG-CALLS !
: TEST-DMG ( x y w h node -- ) >R 2DROP 2DROP R> DROP 1 DMG-CALLS +! 1 EDITS# +! ;
' TEST-DMG '2D-DAMAGE !
CREATE TEST-MBOX 50 ALLOT
VARIABLE 'TILE-PAINT  ' PAINT-TO 'TILE-PAINT !
: MBOX@ ( off -- n ) TEST-MBOX + @ ;
4800000 JS-AT !  2600000 JS-ROOM !
7800000 CANVAS-AT !  800000 CANVAS-ROOM !
438 WINDOW-SHAPE !  6F0 WINDOW-SHAPE 4 + !
VARIABLE TEST-BAD 0 TEST-BAD !
: CHECK ( f a u -- ) ROT DUP 0= IF 1 TEST-BAD +! THEN IF ." ok   guest: " ELSE ." FAIL guest: " THEN TYPE CR ;

VARIABLE G-MUCH-INK
: G-SEE-THROUGH ( on-white on-black -- pixel )
  DUP 8 RSHIFT FF AND ROT 8 RSHIFT FF AND - FF +
  DUP FF < 0= IF DROP EXIT THEN  DUP 1 < IF 2DROP 0 EXIT THEN  G-MUCH-INK !
  0 3 FOR 8 LSHIFT OVER R@ 1- 8 * RSHIFT FF AND FF * G-MUCH-INK @ / FF MIN OR NEXT NIP G-MUCH-INK @ 18 LSHIFT OR ;

: LOAD-PAGE ( a u -- )
  AWAKE @ IF 0 AWAKE ! RESET-ALL JS-CLOSE D-OFF THEN
  0 TWIN !  WEB-AT DUP NODES ! WEB> !
  DUP >R 700000 SWAP MOVE  700000 R> PARSE  3 ZOOM !  168 LAYOUT
  OUTSIDE  D-ON 0= IF S" D-ON failed" ERROR THEN
  JS-AT @ JS-ROOM @ NET-ROOM - JS-OPEN  ['] BREATH 'JS-PAUSE !
  -1 AWAKE !  SET-PAGE 0= IF S" SET-PAGE failed" ERROR THEN
  0 TELL  TEST-MBOX 2D-DIR-ON  0 DMG-CALLS ! ;
: RUN-JS ( a u -- ) ['] JS. CATCH IF S" JS threw" ERROR THEN 2D-DRAWN ;
: LOAD-TEXT ( t -- ) DUP 4 + SWAP @ LOAD-PAGE ;

TEXT{ P1
<!doctype html><body style="margin:0;background:#112233"><div id="hud" style="height:20px">0 fps</div><canvas id="c" width="256" height="240" style="display:block;width:360px;height:337px"></canvas></body>
}TEXT

: TEST-SPELUNKY
  P1 LOAD-TEXT
  S" {const c=document.getElementById('c'),g=c.getContext('2d');const d=g.createImageData(256,240);d.data.fill(255);g.putImageData(d,0,0);}" RUN-JS
  0 MBOX@ -1 = S" active after opaque 256x240 putImageData" CHECK
  4 MBOX@ 0 = 8 MBOX@ 3C = AND C MBOX@ 438 = AND 10 MBOX@ 3F3 = AND 14 MBOX@ 0 = AND
    S" page rect (0, 60, 1080, 1011) and radius 0" CHECK
  18 MBOX@ 100 = 1C MBOX@ F0 = AND S" source size 256x240" CHECK
  CANVASES 4 + @ K-PIXELS 2DROP 20 MBOX@ = S" source pixel buffer address matches K-PIXELS" CHECK
  28 MBOX@ -1 = S" opaque flag set for opaque putImageData" CHECK
  24 MBOX@ 0 > S" frame counter started" CHECK
  CANVASES @ LAID-AT 'CANVAS-DIRECT? @ EXECUTE -1 = S" direct canvas suppressed in base tile paint" CHECK
  CANVASES @ LAID-AT CANVAS-PIXELS 0= S" CANVAS-PIXELS returns 0 when suppressed" CHECK

  \\ Steady-state animation frame: ZERO damage calls, EDITS# unchanged, frame increments
  EDITS# @ >R 24 MBOX@ >R 0 DMG-CALLS !
  S" {const g=document.getElementById('c').getContext('2d');g.fillStyle='#102030';g.fillRect(0,0,256,240);}" RUN-JS
  24 MBOX@ R> 1+ = S" steady-state frame increments mailbox frame counter" CHECK
  EDITS# @ R> = S" steady-state frame does not bump EDITS#" CHECK
  DMG-CALLS @ 0= S" steady-state frame suppresses base tile damage" CHECK

  \\ Semi-transparent frame clears opaque flag without deactivating
  24 MBOX@ >R
  S" {const g=document.getElementById('c').getContext('2d');g.clearRect(0,0,10,10);}" RUN-JS
  0 MBOX@ -1 = 28 MBOX@ 0= AND 24 MBOX@ R> 1+ = AND S" semi-transparent frame clears opaque and stays direct" CHECK

  \\ Non-overlapping HUD text update keeps direct canvas active while bumping EDITS#
  EDITS# @ >R 24 MBOX@ >R
  S" {document.getElementById('hud').textContent='60 fps';const g=document.getElementById('c').getContext('2d');g.fillStyle='#334455';g.fillRect(0,0,256,240);}" RUN-JS
  0 MBOX@ -1 = 24 MBOX@ R> 1+ = AND EDITS# @ R> > AND S" non-overlapping HUD text keeps direct active and bumps EDITS#" CHECK

  \\ Overlapping DOM overlay on OPAQUE canvas stays direct with has_overlay = -1
  EDITS# @ >R 0 DMG-CALLS !
  S" {const o=document.createElement('div');o.id='ov';o.style='position:absolute;left:10px;top:40px;width:40px;height:40px;background:rgba(255,0,0,0.5)';document.body.appendChild(o);}" RUN-JS
  0 MBOX@ -1 = 30 MBOX@ -1 = AND EDITS# @ R> > AND S" overlapping DOM overlay on opaque canvas stays direct with has_overlay=-1" CHECK
  CANVASES @ LAID-AT 'CANVAS-DIRECT? @ EXECUTE -1 = S" direct canvas remains suppressed with static overlay" CHECK
  EDITS# @ >R 24 MBOX@ >R 0 DMG-CALLS !
  S" {const g=document.getElementById('c').getContext('2d');g.fillStyle='#445566';g.fillRect(0,0,256,240);}" RUN-JS
  24 MBOX@ R> 1+ = EDITS# @ R> = AND DMG-CALLS @ 0= AND S" steady-state frame with static overlay bumps frame with ZERO edits/damage" CHECK

  \\ Semi-transparent canvas WITH overlapping overlay safely falls back
  0 DMG-CALLS !
  S" {document.getElementById('c').getContext('2d').clearRect(0,0,16,16);}" RUN-JS
  0 MBOX@ 0= DMG-CALLS @ 1 = AND S" semi-transparent canvas with overlay falls back cleanly" CHECK
  CANVASES @ LAID-AT 'CANVAS-DIRECT? @ EXECUTE 0= S" overlay fallback re-enables canvas paint in tiles" CHECK

  \\ Making canvas opaque again re-activates direct mode with has_overlay=-1
  0 DMG-CALLS !
  S" {const g=document.getElementById('c').getContext('2d');g.fillStyle='#223344';g.fillRect(0,0,256,240);}" RUN-JS
  0 MBOX@ -1 = 30 MBOX@ -1 = AND DMG-CALLS @ 0= AND S" restoring opaque canvas with overlay re-activates direct mode" CHECK

  \\ Removing overlay clears has_overlay while staying direct
  S" {document.getElementById('ov').remove();}" RUN-JS
  0 MBOX@ -1 = 30 MBOX@ 0= AND S" removing overlay clears has_overlay while keeping direct mode" CHECK

  \\ Host clearing allow flag immediately disables suppression even before 2D-DRAWN
  0 TEST-MBOX 40 + !
  CANVASES @ LAID-AT 'CANVAS-DIRECT? @ EXECUTE 0= S" host allow=0 immediately stops suppression" CHECK
  2D-DRAWN
  0 MBOX@ 0= S" host allow=0 deactivates direct mode on next turn" CHECK
  -1 TEST-MBOX 40 + ! 2D-DRAWN
  0 MBOX@ -1 = S" host allow=-1 re-activates direct mode" CHECK ;

TEXT{ P9
<!doctype html><body style="margin:0;background:#ff0000">
<div style="position:relative;width:120px;height:80px;background:#00ff00">
  <canvas id="c" width="120" height="80" style="display:block;width:120px;height:80px"></canvas>
  <div id="glass" style="position:absolute;left:0;top:0;width:120px;height:80px;box-sizing:border-box;border:2px solid #0000ff">
    <div style="position:absolute;left:10px;top:10px;width:30px;height:20px;background:rgba(255,0,0,0.5)"></div>
    <div style="position:absolute;left:50px;top:10px;width:40px;height:20px;background:linear-gradient(to right, rgba(0,255,0,0.25), rgba(0,255,0,0.75))"></div>
    <div id="lbl" style="position:absolute;left:10px;top:40px;color:#ffffff;font-size:12px">CRT</div>
  </div>
</div></body>
}TEXT

6E00000 CONSTANT OV-W-BUF
6F00000 CONSTANT OV-B-BUF
VARIABLE OV-W  VARIABLE OV-H  VARIABLE OV-X  VARIABLE OV-Y
: OV-CAPTURE ( w h x y -- )
  OV-Y ! OV-X ! OV-H ! OV-W !
  1 TEST-MBOX 44 + !  OV-W-BUF OV-W @ 4 * OV-W @ OV-H @ OV-X @ OV-Y @ 'TILE-PAINT @ EXECUTE
  2 TEST-MBOX 44 + !  OV-B-BUF OV-W @ 4 * OV-W @ OV-H @ OV-X @ OV-Y @ 'TILE-PAINT @ EXECUTE
  0 TEST-MBOX 44 + ! ;
: OV-PX ( x y w -- rgba ) * + 4 * DUP OV-W-BUF + @ SWAP OV-B-BUF + @ G-SEE-THROUGH ;
VARIABLE OV-HITS  VARIABLE OV-ROW

: TEST-CRT-OVERLAY
  P9 LOAD-TEXT
  S" {const c=document.getElementById('c'),g=c.getContext('2d');const d=g.createImageData(120,80);d.data.fill(255);g.putImageData(d,0,0);}" RUN-JS
  0 MBOX@ -1 = 30 MBOX@ -1 = AND S" CRT overlay page activates direct mode with has_overlay=-1" CHECK
  C MBOX@ 10 MBOX@ 4 MBOX@ 8 MBOX@ OV-CAPTURE
  PAINT-AFTER-NODE @ 0= S" PAINT-AFTER-NODE reset to 0 after capture" CHECK
  \\ Pre-canvas green/red background at uncovered area (x=300, y=180 in 3x zoom -> CSS (100, 60)) must be transparent (0)
  12C B4 C MBOX@ OV-PX 0= S" pre-canvas background ignored by PAINT-AFTER-NODE" CHECK
  \\ Border pixel at (1, 1) must be opaque blue (0xFFFF0000 in ABGR)
  1 1 C MBOX@ OV-PX FFFF0000 = S" overlay border captured as opaque blue" CHECK
  \\ Translucent red rgba(255,0,0,0.5) at CSS (20, 15) -> device (60, 45) = (3C, 2D)
  3C 2D C MBOX@ OV-PX DUP 18 RSHIFT 7C 84 WITHIN OVER FF AND F8 > AND SWAP 8 RSHIFT FFFF AND 0= AND
    S" translucent solid fill rgba(255,0,0,0.5) produces exact straight RGBA" CHECK
  \\ Linear gradient from rgba(0,255,0,0.25) to rgba(0,255,0,0.75) at CSS y=15 (dev 45=2D): left < right alpha
  A0 2D C MBOX@ OV-PX 18 RSHIFT  100 2D C MBOX@ OV-PX 18 RSHIFT  2DUP < >R 90 E0 WITHIN SWAP 25 60 WITHIN AND R> AND
    S" translucent gradient overlay increases alpha left-to-right" CHECK
  \\ Text overlay 'CRT' at CSS (10..40, 40..55) -> device (30..120, 120..165) has non-transparent white pixels
  0 OV-HITS !
  30 FOR  30 R@ - 78 + OV-ROW !
    5A FOR  5A R@ - 1E +  OV-ROW @  C MBOX@ OV-PX 18 RSHIFT 0 > IF 1 OV-HITS +! THEN  NEXT
  NEXT
  OV-HITS @ 0 > S" overlay text captured with non-transparent glyph pixels" CHECK
  \\ Changing overlay text bumps EDITS# and updates mailbox +2C while staying direct
  2C MBOX@ >R
  S" {document.getElementById('lbl').textContent='60FPS';}" RUN-JS
  0 MBOX@ -1 = 30 MBOX@ -1 = AND 2C MBOX@ R> > AND S" overlay text update bumps mailbox edits# while staying direct" CHECK ;

TEXT{ P10
<!doctype html><body style="margin:0">
<div style="position:relative;width:100px;height:60px">
  <canvas id="c" width="100" height="60" style="display:block;width:100px;height:60px"></canvas>
  <div style="position:absolute;left:10px;top:10px;width:40px;height:20px;opacity:0.5;background:#00ff00"></div>
</div></body>
}TEXT

: TEST-POST-OPACITY
  P10 LOAD-TEXT
  S" {const g=document.getElementById('c').getContext('2d');g.fillStyle='#112233';g.fillRect(0,0,100,60);}" RUN-JS
  0 MBOX@ -1 = 30 MBOX@ -1 = AND S" post-canvas opacity group activates direct mode with has_overlay=-1" CHECK
  C MBOX@ 10 MBOX@ 4 MBOX@ 8 MBOX@ OV-CAPTURE
  PAINT-AFTER-NODE @ 0= S" PAINT-AFTER-NODE reset after opacity-group OP-TILES capture" CHECK
  \\ Inside post-canvas opacity:0.5 #00ff00 box at CSS (25, 18) -> device (75, 54) = (4B, 36)
  4B 36 C MBOX@ OV-PX DUP 18 RSHIFT 7C 84 WITHIN OVER 8 RSHIFT FF AND F8 > AND SWAP FF00FF AND 0= AND
    S" post-canvas opacity:0.5 group produces exact straight RGBA via OP-TILES" CHECK
  \\ Outside the opacity box at CSS (80, 45) -> device (240, 135) = (F0, 87)
  F0 87 C MBOX@ OV-PX 0= S" area outside post-canvas opacity box stays transparent" CHECK ;

TEXT{ P2
<!doctype html><body style="margin:0"><canvas id="c" width="256" height="240" style="display:block;width:360px;height:600px;object-fit:contain"></canvas></body>
}TEXT

: TEST-CONTAIN
  P2 LOAD-TEXT
  S" {const g=document.getElementById('c').getContext('2d');g.fillStyle='#224466';g.fillRect(0,0,256,240);}" RUN-JS
  0 MBOX@ -1 = 4 MBOX@ 0 = AND 8 MBOX@ 18A = AND C MBOX@ 438 = AND 10 MBOX@ 3F4 = AND
    S" object-fit:contain computes centered aspect-fitted rect (0, 394, 1080, 1012)" CHECK ;

TEXT{ P3
<!doctype html><body style="margin:0"><canvas id="c" width="90" height="60" style="display:block;width:90px;height:60px;border-radius:8px"></canvas></body>
}TEXT

: TEST-ROUNDED
  P3 LOAD-TEXT
  S" {document.getElementById('c').getContext('2d').fillRect(0,0,90,60);}" RUN-JS
  0 MBOX@ 0= S" rounded canvas (r>0) rejected cleanly" CHECK ;

TEXT{ P4
<!doctype html><body style="margin:0"><div style="opacity:0.5"><canvas id="c" width="90" height="60" style="display:block;width:90px;height:60px"></canvas></div></body>
}TEXT

: TEST-OPACITY
  P4 LOAD-TEXT
  S" {document.getElementById('c').getContext('2d').fillRect(0,0,90,60);}" RUN-JS
  0 MBOX@ 0= S" canvas inside opacity group rejected" CHECK ;

TEXT{ P5
<!doctype html><body style="margin:0"><div style="overflow:hidden;width:60px;height:40px"><canvas id="c" width="90" height="60" style="display:block;margin:10px;width:90px;height:60px"></canvas></div></body>
}TEXT

TEXT{ P5B
<!doctype html><body style="margin:0"><div style="overflow:hidden;border-radius:12px;width:60px;height:40px"><canvas id="c" width="90" height="60" style="display:block;margin:10px;width:90px;height:60px"></canvas></div></body>
}TEXT

TEXT{ P5C
<!doctype html><body style="margin:0"><div style="overflow:hidden;width:300px;height:200px"><canvas id="c" width="256" height="240" style="display:block;margin-top:-10px;width:300px;height:220px"></canvas></div></body>
}TEXT

: TEST-CLIP
  P5 LOAD-TEXT
  S" {document.getElementById('c').getContext('2d').fillRect(0,0,90,60);}" RUN-JS
  0 MBOX@ -1 = 34 MBOX@ 0 = AND 38 MBOX@ 1E001E = AND S" rectangular clipped canvas accepted with exact clip insets" CHECK
  P5C LOAD-TEXT
  S" {const g=document.getElementById('c').getContext('2d');const d=g.createImageData(256,240);d.data.fill(255);g.putImageData(d,0,0);}" RUN-JS
  0 MBOX@ -1 = 34 MBOX@ 1E0000 = AND 38 MBOX@ 1E0000 = AND S" CRT overscan top/bottom clipped canvas accepted with exact insets" CHECK
  P5B LOAD-TEXT
  S" {document.getElementById('c').getContext('2d').fillRect(0,0,90,60);}" RUN-JS
  0 MBOX@ 0= S" rounded clipped canvas rejected" CHECK ;

TEXT{ P6
<!doctype html><body style="margin:0"><canvas id="c" width="400" height="300" style="display:block;width:50px;height:50px"></canvas></body>
}TEXT

: TEST-DOWNSAMPLE
  P6 LOAD-TEXT
  S" {document.getElementById('c').getContext('2d').fillRect(0,0,400,300);}" RUN-JS
  0 MBOX@ 0= S" downscaled canvas rejected" CHECK ;

TEXT{ P7
<!doctype html><body style="margin:0"><canvas id="c1" width="64" height="64" style="display:block;width:64px;height:64px"></canvas><canvas id="c2" width="64" height="64" style="display:block;width:64px;height:64px"></canvas></body>
}TEXT

: TEST-MULTI
  P7 LOAD-TEXT
  S" {document.getElementById('c1').getContext('2d').fillRect(0,0,64,64);document.getElementById('c2').getContext('2d').fillRect(0,0,64,64);}" RUN-JS
  0 MBOX@ 0= S" multiple 2D canvases rejected" CHECK ;

TEXT{ P8
<!doctype html><body style="margin:0"><div style="position:fixed;top:0;left:0;width:40px;height:20px;background:#0f0"></div><canvas id="c" width="64" height="64" style="display:block;width:128px;height:128px"></canvas></body>
}TEXT

: TEST-STUCK
  P8 LOAD-TEXT
  S" {document.getElementById('c').getContext('2d').fillRect(0,0,64,64);}" RUN-JS
  0 MBOX@ 0= S" fixed-position element (#STUCK>0) rejected" CHECK ;

TEST-SPELUNKY TEST-CRT-OVERLAY TEST-POST-OPACITY TEST-CONTAIN TEST-ROUNDED TEST-OPACITY TEST-CLIP TEST-DOWNSAMPLE TEST-MULTI TEST-STUCK
CR ." GUEST-DONE " TEST-BAD @ . CR BYE
`;

const floatWord = /^: FLOAT [^]*?OR OR ;/m.exec(fs.readFileSync('forth/gpu.fth', 'latin1'))[0];

const HOST_HARNESS = `HEX NATIVE-ON
VARIABLE ZOOM 3 ZOOM !  VARIABLE VIEW-X 0 VIEW-X !  VARIABLE VIEW-Y 0 VIEW-Y !  VARIABLE SCALE 10000 SCALE !
VARIABLE MORE 0 MORE !  VARIABLE PAGE# 1 PAGE# !  VARIABLE DOC# 1 DOC# !  VARIABLE SEEN-DOC 1 SEEN-DOC !
VARIABLE BAR# 0 BAR# !  VARIABLE LONG 780 LONG !  VARIABLE WIDE 438 WIDE !
: PAGE-H LONG @ ;  : PAGE-W WIDE @ ;  : BAR-H 0 ;
: VIEW-IN-TURN? 0 ;  : MORE-VIEW! -1 MORE ! ;
: SAME! ( n a -- f ) DUP @ >R OVER SWAP ! R> = ;
VARIABLE PAINT-COUNT 0 PAINT-COUNT !
: PAINT-TO ( a line w h x y -- ) 1 PAINT-COUNT +! 2DROP 2DROP 2DROP ;
VARIABLE 'PAINT-TO  ' PAINT-TO 'PAINT-TO !   : PAINT-PAGE 'PAINT-TO @ EXECUTE ;
438 CONSTANT GLASS-W  780 CONSTANT GLASS-H  2F8 CONSTANT BAR-MOST
: PAINT-BAR 2DROP ;
VARIABLE OVER# 0 OVER# !  VARIABLE #STUCK 0 #STUCK !  VARIABLE #HITS 0 #HITS !
VARIABLE EYE-Y  VARIABLE EYE-H  : STUCK-AT 0 ; : STUCK-BY ; : BURIED? DROP 0 ; : ?STAYS ;
2000000 CONSTANT RING  10E0 CONSTANT RING-LINE  VARIABLE R-ZOOM  VARIABLE R-BAR
VARIABLE 'REDRAW  VARIABLE 'SHOW  : VIEWER ( xt -- ) 'SHOW ! ;
VARIABLE 'RECT-REDRAW  VARIABLE RECT-REDRAW-WHEN
VARIABLE FPS-PENDING 0 FPS-PENDING !  VARIABLE FPS-LAST-MASK 0 FPS-LAST-MASK !
: FPS-MARK ( m -- ) FPS-PENDING @ OR FPS-PENDING ! ;
: FPS-PRESENT ( m -- ) DUP FPS-LAST-MASK ! FPS-PENDING @ SWAP -1 XOR AND FPS-PENDING ! ;
: FPS-CANVAS-BOX DROP 0 ; : FPS-CANVAS DROP ; : FPS-VISIBLE? -1 ;
VARIABLE FRAME-BUSY 0 FRAME-BUSY !  VARIABLE OLD-TILE-AT 0 OLD-TILE-AT !
VARIABLE #CANVASES 0 #CANVASES !  CREATE CANVASES 10 ALLOT
: K-PIXELS DROP 0 0 0 ;  : LAID-AT DROP -1 ;  : D-BOUNDS? 2DROP DROP 0 ;
VARIABLE U-LEFT VARIABLE U-TOP VARIABLE U-RIGHT VARIABLE U-DOWN
: PAINT-LIST 2DROP 0 0 ;
VARIABLE 'CANVAS-DIRECT?  VARIABLE 'CANVAS-FRAME?
1 CONSTANT MOST-GL  CREATE GL-ENTRIES 20 ALLOT  GL-ENTRIES 20 ERASE
: ENTRY ( i -- a ) DROP GL-ENTRIES ;  : ENTRY# ( e -- i ) DROP 0 ;
VARIABLE OPEN? 0 OPEN? !  VARIABLE GL-DIRECT 0 GL-DIRECT !
VARIABLE 'DIRECT  VARIABLE 'DIRECT-ENTRY  : DIRECT? 0 ;  : WG-IMAGE DROP 0 ;
: LATE-K' DROP GL-ENTRIES ;  : COPY-BACK DROP ;

\\ Fake GPU arena (initialized from DATA in HOST_TEST)
VARIABLE GPU-ARENA  VARIABLE GPU-FRESH
${floatWord}
VARIABLE ARENA>  VARIABLE FRESH>
: TAKE ( bytes ptr -- a ) DUP @ >R SWAP 3F + -40 AND R@ + SWAP ! R> ;
: GL-OPEN GPU-ARENA @ ARENA> ! GPU-FRESH @ FRESH> ! -1 ;
: GL-OWN EXECUTE ;
: GL-FRESH FRESH> TAKE ;
: GL-FLOAT FLOAT ;
: GL-IMAGE ( w h levels kind -- img )
  2DROP OVER 4 * 1F + -20 AND  2DUP * 40 + ARENA> TAKE >R
  R@ 40 + R@ !  R@ C + !  R@ 8 + !  R@ 4 + !  R> ;
: GL-LEVEL ( n img -- a w h line ) NIP >R R@ @ R@ 4 + @ R@ 8 + @ R> C + @ ;
: POUR ( from to n -- ) MOVE ;
VARIABLE DRAW-COUNT 0 DRAW-COUNT !  VARIABLE LAST-BLEND -1 LAST-BLEND !
VARIABLE LAST-IMAGE 0 LAST-IMAGE !  VARIABLE PREV-IMAGE 0 PREV-IMAGE !
VARIABLE LAST-BATCH-BLEND -1 LAST-BATCH-BLEND !  VARIABLE PREV-BATCH-BLEND -1 PREV-BATCH-BLEND !
: GL-USE LAST-IMAGE @ PREV-IMAGE ! LAST-IMAGE ! ;  : GL-MESH DROP ;
: GL-BATCH ( idx n -- ) 2DROP 1 DRAW-COUNT +! LAST-BATCH-BLEND @ PREV-BATCH-BLEND ! LAST-BLEND @ LAST-BATCH-BLEND ! ;
: GL-PLACE DROP ;  : GL-SHADED ;  : GL-CLEAR DROP ;
: GL-BLEND LAST-BLEND ! ;
: GL-SHOWN GPU-FRESH @ FRESH> ! -1 ;
NATIVE-OFF
`;

const HOST_TEST = `HEX
DATA 100000 + GPU-ARENA !  DATA 2200000 + GPU-FRESH !
VARIABLE MOCK-BOXED -1 MOCK-BOXED !
VARIABLE MOCK-FAIL-READ 0 MOCK-FAIL-READ !
VARIABLE MOCK-READ-CALLS 0 MOCK-READ-CALLS !
VARIABLE MOCK-ALLOW-VAL -1 MOCK-ALLOW-VAL !
VARIABLE MOCK-ALLOW-CALLS 0 MOCK-ALLOW-CALLS !
VARIABLE MOCK-OVER-CALLS 0 MOCK-OVER-CALLS !
VARIABLE MOCK-FAIL-OVER 0 MOCK-FAIL-OVER !
VARIABLE MOCK-OVER-TINT FF000080 MOCK-OVER-TINT !
DATA 2600000 + CONSTANT MOCK-MEM
400000 CONSTANT MOCK-BASE
100000 CONSTANT MOCK-LEN
6B00900 CONSTANT MOCK-MBOX-VA
CREATE MOCK-MBOX 40 ALLOT
: 2PICK ( a b c -- a b c a ) >R OVER R> SWAP ;
: MOCK-READ ( va dst len -- ok? )
  1 MOCK-READ-CALLS +!
  MOCK-FAIL-READ @ IF 2DROP DROP 0 EXIT THEN
  2PICK MOCK-MBOX-VA = OVER 3C = AND IF
    >R >R DROP MOCK-MBOX R> R> MOVE -1 EXIT
  THEN
  2PICK MOCK-BASE U< IF 2DROP DROP 0 EXIT THEN
  2PICK MOCK-BASE - OVER + MOCK-LEN SWAP U< IF 2DROP DROP 0 EXIT THEN
  ROT MOCK-BASE - MOCK-MEM + ROT ROT MOVE -1 ;
: MOCK-ALLOW ( flag -- ok? ) MOCK-ALLOW-VAL ! 1 MOCK-ALLOW-CALLS +! -1 ;
: MOCK-IS? ( -- f ) MOCK-BOXED @ ;
VARIABLE MO-X VARIABLE MO-Y VARIABLE MO-W VARIABLE MO-H VARIABLE MO-TO VARIABLE MO-LINE VARIABLE MO-MODE VARIABLE MO-PY
: MOCK-OVER ( x y w h to line mode -- ok? )
  1 MOCK-OVER-CALLS +!
  MO-MODE ! MO-LINE ! MO-TO ! MO-H ! MO-W ! MO-Y ! MO-X !
  MOCK-FAIL-OVER @ IF 0 EXIT THEN
  MO-MODE @ 1 = MO-MODE @ 2 = OR 0= IF 0 EXIT THEN
  MO-H @ FOR
    MO-H @ R@ - DUP MO-Y @ + MO-PY !
    MO-LINE @ * MO-TO @ +
    MO-W @ FOR
      MO-W @ R@ -
      DUP 0= MO-PY @ 0= AND IF DROP
        \\ pixel (0, 0): 50% red (on white = FF8080FF, on black = FF00007F)
        MO-MODE @ 1 = IF FF8080FF ELSE FF00007F THEN
      ELSE DUP 1 = IF DROP
        \\ column 1: opaque MOCK-OVER-TINT (same on white and black)
        MOCK-OVER-TINT @
      ELSE DROP
        \\ everywhere else: transparent (white on white, black on black)
        MO-MODE @ 1 = IF -1 ELSE FF000000 THEN
      THEN THEN
      OVER ! 4 +
    NEXT DROP
  NEXT -1 ;

VARIABLE H-SYNC  VARIABLE H-OFF  VARIABLE H-READY
' MOCK-READ ' MOCK-ALLOW ' MOCK-IS? ' MOCK-OVER C2D-BOX-HOOKS H-READY ! H-OFF ! H-SYNC !

VARIABLE HOST-BAD 0 HOST-BAD !
: HCHECK ( f a u -- ) ROT DUP 0= IF 1 HOST-BAD +! THEN IF ." ok   host: " ELSE ." FAIL host: " THEN TYPE CR ;
: SET-DESC ( active x y w h r sw sh src frame opq -- )
  MOCK-MBOX 28 + !  MOCK-MBOX 24 + !  MOCK-MBOX 20 + !  MOCK-MBOX 1C + !  MOCK-MBOX 18 + !
  MOCK-MBOX 14 + !  MOCK-MBOX 10 + !  MOCK-MBOX C + !   MOCK-MBOX 8 + !   MOCK-MBOX 4 + !  MOCK-MBOX !
  1 MOCK-MBOX 2C + !  0 MOCK-MBOX 30 + !  0 MOCK-MBOX 34 + !  0 MOCK-MBOX 38 + ! ;
: SET-OVER ( edits has_over -- ) MOCK-MBOX 30 + ! MOCK-MBOX 2C + ! ;
: FILL-SRC ( sw sh seed -- )
  ROT ROT * FOR
    DUP R@ 1- + 10101 * FF000000 OR  MOCK-MEM R@ 1- 4 * + !
  NEXT DROP ;
: TEX-PX ( x y -- p )
  0 C2D-IMAGE @ GL-LEVEL >R 2DROP >R
  R> SWAP R> * + SWAP 4 * + @ ;
: TOP-PX ( x y -- p )
  0 C2D-TOP-IMAGE @ GL-LEVEL >R 2DROP >R
  R> SWAP R> * + SWAP 4 * + @ ;
: TRY-BAD ( active x y w h r sw sh src frame opq a u -- )
  >R >R SET-DESC
  -1 C2D-ACTIVE ! -1 C2D-BOXED !
  MOCK-MBOX-VA H-SYNC @ EXECUTE
  C2D-ACTIVE @ 0= C2D-BOXED @ 0= AND R> R> HCHECK ;

: RUN-HOST
GL-OPEN DROP POOL  ['] SHOW-TILES 'SHOW !  ['] REPAINT 'REDRAW !
7FFFFFFF PATIENCE !
H-READY @ EXECUTE -1 = S" C2D-BOX-READY? true when SHOW-TILES active" HCHECK

\\ 1. Activate 256x240 opaque canvas at (0, 64, 1080, 1012)
100 F0 1 FILL-SRC
-1 0 40 438 3F4 0 100 F0 MOCK-BASE 1 -1 SET-DESC
0 MOCK-READ-CALLS !
MOCK-MBOX-VA H-SYNC @ EXECUTE
C2D-ACTIVE @ -1 = C2D-BOXED @ -1 = AND C2D-OPAQUE @ -1 = AND C2D-DIRTY @ 0= AND MORE @ -1 = AND
  S" C2D-BOX-SYNC activates and uploads 256x240 canvas" HCHECK
0 0 TEX-PX MOCK-MEM @ = S" top-left pixel uploaded accurately" HCHECK
FF 0 TEX-PX MOCK-MEM FF 4 * + @ = S" top-right pixel uploaded accurately" HCHECK
100 0 TEX-PX FF 0 TEX-PX = S" right-edge pixel clamped for bilinear filtering" HCHECK
0 EF TEX-PX MOCK-MEM EF 100 * 4 * + @ = S" bottom-left pixel uploaded accurately" HCHECK
0 F0 TEX-PX 0 EF TEX-PX = S" bottom-edge row clamped for bilinear filtering" HCHECK
100 F0 TEX-PX FF EF TEX-PX = S" bottom-right corner pixel clamped" HCHECK
FF EF TEX-PX MOCK-MEM EF 100 * FF + 4 * + @ = S" bottom-right pixel uploaded accurately" HCHECK

\\ Settle initial base tiles
BEGIN SHOW-TILES MORE @ 0= UNTIL
ALL-MADE @ >R

\\ 2. Steady-state frame update: ZERO tiles repainted, texture updated, FPS direct marked
FF112233 MOCK-MEM !
-1 0 40 438 3F4 0 100 F0 MOCK-BASE 2 -1 SET-DESC
0 FPS-PENDING ! 0 FPS-LAST-MASK !
MOCK-MBOX-VA H-SYNC @ EXECUTE
MORE @ -1 = FPS-PENDING @ 2 = AND S" steady-state frame marks MORE and FPS direct bit" HCHECK
0 0 TEX-PX FF112233 = S" steady-state frame uploads new pixel" HCHECK
0 DRAW-COUNT ! SHOW-TILES
ALL-MADE @ R> = S" steady-state frame repaints ZERO tiles" HCHECK
FPS-LAST-MASK @ 2 = S" SHOW-TILES presents direct FPS frame" HCHECK
LAST-IMAGE @ C2D-IMAGE @ = S" C2D-OVER draws C2D-IMAGE on GPU" HCHECK

\\ 3. 512x240 full-width fast path uses single bulk READ + bottom clamp
200 F0 5 FILL-SRC
-1 0 40 438 3F4 0 200 F0 MOCK-BASE 3 -1 SET-DESC
0 MOCK-READ-CALLS !
MOCK-MBOX-VA H-SYNC @ EXECUTE
MOCK-READ-CALLS @ 2 = S" 512-wide canvas uploads in 1 descriptor read + 1 bulk read" HCHECK
1FF EF TEX-PX MOCK-MEM EF 200 * 1FF + 4 * + @ = S" 512-wide bottom-right pixel matches" HCHECK
1FF F0 TEX-PX 1FF EF TEX-PX = S" 512-wide bottom row clamped" HCHECK

\\ 4. Security / isolation: reject invalid descriptors cleanly
-1 0 40 438 3F4 0 0 F0 MOCK-BASE 4 -1 S" reject sw=0" TRY-BAD
-1 0 40 438 3F4 0 201 F0 MOCK-BASE 5 -1 S" reject sw>512" TRY-BAD
-1 0 40 438 3F4 0 100 0 MOCK-BASE 6 -1 S" reject sh=0" TRY-BAD
-1 0 40 438 3F4 0 100 201 MOCK-BASE 7 -1 S" reject sh>512" TRY-BAD
-1 0 40 438 3F4 8 100 F0 MOCK-BASE 8 -1 S" reject nonzero radius r=8" TRY-BAD
-1 0 40 80 3F4 0 100 F0 MOCK-BASE 9 -1 S" reject horizontal downscaling w<sw" TRY-BAD
-1 0 40 438 80 0 100 F0 MOCK-BASE A -1 S" reject vertical downscaling h<sh" TRY-BAD
-1 0 40 4000 3F4 0 100 F0 MOCK-BASE B -1 S" reject oversized w=0x4000" TRY-BAD
-1 0 40 438 3F4 0 100 F0 MOCK-BASE 1+ C -1 S" reject unaligned src" TRY-BAD
-1 0 40 438 3F4 0 100 F0 1000 D -1 S" reject low src < 0x400000" TRY-BAD
-1 0 40 438 3F4 0 100 F0 FFFFF000 E -1 S" reject wrapping src" TRY-BAD

\\ Reject out-of-bounds src where BOX> fails (ALL-HAS? returns 0)
-1 0 40 438 3F4 0 100 F0 600000 F -1 SET-DESC
0 MOCK-ALLOW-VAL ! -1 C2D-BOX-ALLOWED !
MOCK-MBOX-VA H-SYNC @ EXECUTE
C2D-ACTIVE @ 0= C2D-BOXED @ 0= AND MOCK-ALLOW-VAL @ 0= AND S" BOX> failure stops direct mode and sends allow=0" HCHECK

\\ 5. Host-side fallback on Find-in-Page (#HITS > 0) and pinch-zoom (SCALE != 10000)
100 F0 9 FILL-SRC
-1 0 40 438 3F4 0 100 F0 MOCK-BASE 10 -1 SET-DESC
MOCK-MBOX-VA H-SYNC @ EXECUTE
C2D-ACTIVE @ -1 = MOCK-ALLOW-VAL @ -1 = AND S" re-activated before fallback tests" HCHECK
1 #HITS !  C2D-PREPARE
C2D-ACTIVE @ 0= C2D-BOXED @ 0= AND MOCK-ALLOW-VAL @ 0= AND S" #HITS>0 stops direct mode and sets allow=0" HCHECK
0 #HITS !  MOCK-MBOX-VA H-SYNC @ EXECUTE
C2D-ACTIVE @ -1 = MOCK-ALLOW-VAL @ -1 = AND S" clearing #HITS restores direct mode" HCHECK
18000 SCALE !  C2D-PREPARE
C2D-ACTIVE @ 0= C2D-BOXED @ 0= AND MOCK-ALLOW-VAL @ 0= AND S" pinch-zoom stops direct mode and sets allow=0" HCHECK
10000 SCALE !  MOCK-MBOX-VA H-SYNC @ EXECUTE
H-OFF @ EXECUTE
C2D-ACTIVE @ 0= C2D-BOXED @ 0= AND S" C2D-BOX-OFF clears boxed state cleanly" HCHECK

\\ 6. Static overlay capture, steady-state caching, edits re-capture, compositing & rejection
100 F0 3 FILL-SRC
-1 0 0 438 3F4 0 100 F0 MOCK-BASE 20 -1 SET-DESC  A -1 SET-OVER
0 MOCK-OVER-CALLS !
MOCK-MBOX-VA H-SYNC @ EXECUTE
C2D-ACTIVE @ -1 = C2D-BOXED @ -1 = AND C2D-BOX-HAS-OVER @ -1 = AND C2D-TOP-VALID @ -1 = AND
  S" static overlay activates and captures C2D-TOP-IMAGE" HCHECK
MOCK-OVER-CALLS @ DUP 0 > SWAP 1 AND 0= AND S" overlay capture invokes white+black strip passes" HCHECK
0 0 TOP-PX 7F0000FF = S" SEE-THROUGH recovers exact 50% translucent red straight RGBA" HCHECK
1 0 TOP-PX FF000080 = S" SEE-THROUGH preserves exact opaque overlay pixel" HCHECK
2 0 TOP-PX 0= S" SEE-THROUGH clears transparent overlay pixel to 0" HCHECK
1 3F4 TOP-PX 1 3F3 TOP-PX = S" overlay bottom edge row clamped" HCHECK

\\ Settle tiles, then verify steady-state frame does ZERO overlay captures and ZERO tile repaints
BEGIN SHOW-TILES MORE @ 0= UNTIL
ALL-MADE @ >R  MOCK-OVER-CALLS @ >R
FF445566 MOCK-MEM !
-1 0 0 438 3F4 0 100 F0 MOCK-BASE 21 -1 SET-DESC  A -1 SET-OVER
MOCK-MBOX-VA H-SYNC @ EXECUTE
MOCK-OVER-CALLS @ R> = S" steady-state frame performs ZERO overlay re-captures" HCHECK
0 DRAW-COUNT ! SHOW-TILES
ALL-MADE @ R> = S" steady-state overlay frame repaints ZERO base tiles" HCHECK
PREV-IMAGE @ C2D-IMAGE @ = LAST-IMAGE @ C2D-TOP-IMAGE @ = AND
  S" C2D-OVER draws C2D-IMAGE followed by C2D-TOP-IMAGE" HCHECK
PREV-BATCH-BLEND @ 0 = LAST-BATCH-BLEND @ 1 = AND
  S" C2D-OVER uses opaque blend (0) for canvas and straight alpha (1) for overlay" HCHECK

\\ Bumping edits# triggers exactly one overlay re-capture with updated pixel
MOCK-OVER-CALLS @ >R
FF00AA00 MOCK-OVER-TINT !
-1 0 0 438 3F4 0 100 F0 MOCK-BASE 21 -1 SET-DESC  B -1 SET-OVER
MOCK-MBOX-VA H-SYNC @ EXECUTE
MOCK-OVER-CALLS @ R> > C2D-TOP-EDITS @ B = AND 1 0 TOP-PX FF00AA00 = AND
  S" edits# change triggers single overlay re-capture with new pixels" HCHECK
MOCK-OVER-CALLS @ >R
-1 0 0 438 3F4 0 100 F0 MOCK-BASE 22 -1 SET-DESC  B -1 SET-OVER
MOCK-MBOX-VA H-SYNC @ EXECUTE
MOCK-OVER-CALLS @ R> = S" subsequent steady-state frame after re-capture does ZERO captures" HCHECK

\\ Reject non-opaque canvas or oversized overlay cleanly
-1 0 0 438 3F4 0 100 F0 MOCK-BASE 23 0 SET-DESC  C -1 SET-OVER
MOCK-MBOX-VA H-SYNC @ EXECUTE
C2D-ACTIVE @ 0= C2D-BOXED @ 0= AND MOCK-ALLOW-VAL @ 0= AND S" reject non-opaque canvas with has_overlay=-1" HCHECK
-1 0 0 439 3F4 0 100 F0 MOCK-BASE 24 -1 SET-DESC  D -1 SET-OVER
MOCK-MBOX-VA H-SYNC @ EXECUTE
C2D-ACTIVE @ 0= C2D-BOXED @ 0= AND MOCK-ALLOW-VAL @ 0= AND S" reject overlay wider than GLASS-W" HCHECK
-1 0 0 438 801 0 100 F0 MOCK-BASE 25 -1 SET-DESC  E -1 SET-OVER
MOCK-MBOX-VA H-SYNC @ EXECUTE
C2D-ACTIVE @ 0= C2D-BOXED @ 0= AND MOCK-ALLOW-VAL @ 0= AND S" reject overlay taller than 0x800" HCHECK

\\ Capture failure stops direct mode cleanly and sets allow=0
-1 MOCK-FAIL-OVER !
-1 0 0 438 3F4 0 100 F0 MOCK-BASE 26 -1 SET-DESC  F -1 SET-OVER
MOCK-MBOX-VA H-SYNC @ EXECUTE
C2D-ACTIVE @ 0= C2D-BOXED @ 0= AND C2D-TOP-VALID @ 0= AND MOCK-ALLOW-VAL @ 0= AND
  S" overlay capture failure stops direct mode and sends allow=0" HCHECK
0 MOCK-FAIL-OVER !

\\ C2D-OVER safety guard: if C2D-TOP-VALID=0 while has_overlay=-1, never draw C2D-IMAGE alone
-1 0 0 438 3F4 0 100 F0 MOCK-BASE 27 -1 SET-DESC  10 -1 SET-OVER
MOCK-MBOX-VA H-SYNC @ EXECUTE
0 C2D-TOP-VALID !  0 DRAW-COUNT !  0 HOLES# !
C2D-OVER
DRAW-COUNT @ 0= C2D-ACTIVE @ 0= AND MOCK-ALLOW-VAL @ 0= AND
  S" C2D-OVER refuses to draw canvas without valid overlay and falls back" HCHECK

\\ Clearing has_overlay returns to single-layer direct canvas cleanly
-1 0 0 438 3F4 0 100 F0 MOCK-BASE 28 -1 SET-DESC  11 0 SET-OVER
MOCK-MBOX-VA H-SYNC @ EXECUTE
C2D-ACTIVE @ -1 = C2D-BOX-HAS-OVER @ 0= AND C2D-TOP-VALID @ 0= AND
  S" clearing has_overlay stays direct without overlay layer" HCHECK ;
RUN-HOST

CR ." HOST-DONE " HOST-BAD @ . CR BYE
`;

function runGuest() {
  const mac = macOS.enabled;
  const d = 'build/c2d-box/guest'; fs.mkdirSync(d, { recursive: true });
  const src = f => fs.readFileSync(`web/${f}.fth`, 'latin1');
  const engine = new Set(['js64','jsheap','jsnum','jsval','jslex','jsparse','jsrun','jscoro','jsgen','jslib','jspre','jshost','jsmath','jstext','jsbytes','jsjson','jsdate','jsasync','jsmaps','jsproxy','jsuni','jsregexp','jsuri','jsbig','jsintl','jsiter','js','jsarm','jsmods']);
  const parts = [['pre', GUEST_PRE], ...GUEST_FILES.flatMap(f => {
    const item = [f, (engine.has(f) ? 'NATIVE-ON\n' : '') + src(f)];
    return f === 'dom' ? [item, ['cnew', GUEST_AFTER_DOM]] : [item];
  }), ['test', GUEST_HARNESS]];
  if (mac) for (const part of parts) part[1] = macOS.adapt(part[0], part[1]);
  const blobs = []; let at = 0;
  const lay = b => { const a = at; blobs.push(b, Buffer.alloc(8 - b.length % 8)); at += b.length + 8 - b.length % 8; return [a, b.length]; };
  const texts = parts.map(([n, s]) => [n, ...lay(Buffer.from(s.replace(/^\\ .*\n/gm, '\n').replace(/ {3,}\\ .*$/gm, '') + '\nDECIMAL\n', 'latin1'))]);
  fs.writeFileSync(d + '/data', Buffer.concat(blobs));
  fs.writeFileSync(d + '/quiet.fth', 'HEX 118000 CONSTANT VGA : CRTC 2DROP ;\n');
  fs.writeFileSync(d + '/vars.fth', '0 VP !\nHEX\n');
  fs.writeFileSync(d + '/load.fth', `HEX 4C000000 PHYS CONSTANT DATA DECIMAL\n${texts.map(([n, a, l]) => `DATA ${a} + ${l} EVALUATE`).join('\n')}\n`);
  const img = d + '/forth.img';
  if (mac) macOS.image(img, [d + '/vars.fth', d + '/load.fth'], { room: true });
  else {
    const boot = 'core boot arm64 lang virt text font console trap room tasks stitch64 stitch'.split(' ')
      .flatMap(f => [...f === 'text' ? [d + '/quiet.fth'] : [], `forth/${f}.fth`]);
    execFileSync('node', ['tools/cross.js', img, ...boot, d + '/vars.fth', d + '/load.fth', 'forth/start.fth']);
    const vm = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(vm);
    fs.writeFileSync(img, Buffer.concat([vm, fs.readFileSync(img)]));
  }
  const q = mac ? macOS.test(d, 0x4C000000, { timeout: 60000 }) :
    spawn('qemu-system-aarch64', ['-M', 'virt', '-m', '512', '-cpu', 'cortex-a53', '-kernel', img,
      '-device', `loader,file=${d}/data,addr=1275068416,force-raw=on`, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'], { timeout: 90000 });
  return new Promise((done, reject) => {
    const b = []; let end;
    for (const o of [q.stdout, q.stderr]) o.on('data', x => {
      b.push(x);
      if (!end && / \? line|CPU fault/.test(x.toString('latin1'))) end = setTimeout(() => q.kill(), 500);
    });
    q.on('error', reject);
    q.on('close', () => {
      clearTimeout(end);
      const s = Buffer.concat(b).toString('latin1').replace(/\r/g, '');
      fs.writeFileSync(d + '/out', s);
      done(s);
    });
  });
}

const BOXVIEW_STUBS = `HEX
VARIABLE ZOOM 3 ZOOM !  VARIABLE VIEW-X 0 VIEW-X !  VARIABLE VIEW-Y 0 VIEW-Y !  VARIABLE SCALE 10000 SCALE !
VARIABLE MORE 0 MORE !  VARIABLE PAGE# 1 PAGE# !  VARIABLE DOC# 1 DOC# !  VARIABLE SEEN-DOC 1 SEEN-DOC !
VARIABLE BAR# 0 BAR# !  VARIABLE LONG 780 LONG !  VARIABLE WIDE 438 WIDE !
: PAGE-H LONG @ ;  : PAGE-W WIDE @ ;  : BAR-H 0 ;  : SEEN-H 6F0 ;
: VIEW-IN-TURN? 0 ;  : MORE-VIEW! -1 MORE ! ;
: SAME! ( n a -- f ) DUP @ >R OVER SWAP ! R> = ;
VARIABLE 'PAINT-TO  : PAINT-TO 2DROP 2DROP 2DROP ;  ' PAINT-TO 'PAINT-TO !
438 CONSTANT GLASS-W  780 CONSTANT GLASS-H  3 CONSTANT USUAL  2F8 CONSTANT BAR-MOST
: WINDOW-H 250 ;
VARIABLE SPEED 0 SPEED !  VARIABLE TYPING 0 TYPING !  VARIABLE TYPED-N 0 TYPED-N !  VARIABLE NOTICE 0 NOTICE !
VARIABLE LOADER# 0 LOADER# !  VARIABLE FRAME-BUSY 0 FRAME-BUSY !  VARIABLE OLD-TILE-AT 0 OLD-TILE-AT !
VARIABLE #STUCK 0 #STUCK !  VARIABLE #HITS 0 #HITS !  VARIABLE SCRIPTS 2 SCRIPTS !  VARIABLE AWAKE 0 AWAKE !
VARIABLE JS-AT 0 JS-AT !  VARIABLE JS-ROOM 10000000 JS-ROOM !  VARIABLE THE-PAGE 0 THE-PAGE !  -1 CONSTANT NO-PAGE
VARIABLE PAGE-END 780 PAGE-END !  VARIABLE WIDEST 438 WIDEST !  VARIABLE FX  VARIABLE FY
VARIABLE 'REDRAW  VARIABLE 'SHOW  VARIABLE 'LOADED  VARIABLE 'FINGER  VARIABLE 'KEPT  VARIABLE 'TAPPED  VARIABLE 'KEYED
VARIABLE 'DOM-TURN  VARIABLE 'DOM-END  VARIABLE 'TAB-OUT  VARIABLE 'TAB-IN  VARIABLE 'TAB-KILL  VARIABLE 'SITE-MENU  VARIABLE 'SITE-TAP
VARIABLE 'BOX-TAB-ID  VARIABLE 'BOX-STORE  VARIABLE 'BOX-GET  VARIABLE 'RECT-REDRAW  VARIABLE RECT-REDRAW-WHEN
: NOOP ; : NOOP2 2DROP ; ' NOOP2 'REDRAW ! ' NOOP 'FINGER ! ' NOOP 'KEPT ! ' NOOP 'TAPPED ! ' NOOP 'KEYED ! ' NOOP 'DOM-TURN ! ' NOOP 'DOM-END !
: KEEP-IN ;  : CHANGED-BAR ;  : ASK-FOR DROP ;  : CANVAS-FINGER-TURN ;  : SHUT-DRAWER ;  : DRAWER-HEAD 2DROP ;
: DRAWER-ROW DROP 2DROP ;  : THIRD-KEY DROP 2DROP ;  : OPEN-WITH DROP 2DROP ;  : OPEN-URL 2DROP ;  : POST-OPEN 2DROP ;  : STEP-BACK ;
: NO-LOADER ;  : RUN-TASK 2DROP DROP 0 ;  : TASK? DROP 0 ;  : TAB-ID 1 ;
: RAM-ERASE ERASE ;  : RAM-MOVE MOVE ;  : U> SWAP U< ;
: STORE-INIT 0 ;  VARIABLE STORE-ORIGIN#  VARIABLE STORE-SCOPE  20000 CONSTANT STORE-LIMIT  : STORE-CHOOSE 2DROP ;
: STORE-FIND DROP 0 ;  : STORE-DATA DROP 0 0 ;  : STORE-SCRATCH 0 ;  : STORE-SAVE DROP 2DROP 0 ;
6B00000 CONSTANT P-ASKED  6D00000 CONSTANT P-STORAGE  7500000 CONSTANT P-IMAGES  7501000 CONSTANT P-BITMAPS
FF000 CONSTANT TILE#  1000000 CONSTANT POOL#  100000 CONSTANT NET-ROOM  80000 CONSTANT STORE-ROOM  C00000 CONSTANT FETCH-LIMIT  3FE000 CONSTANT ANSWER-LIMIT
VARIABLE PAGE-HURRY  VARIABLE PORT-HELD 0 PORT-HELD !  VARIABLE IMAGE-BASE  VARIABLE PAGE-NOW  VARIABLE #PICTURES 0 #PICTURES !
VARIABLE IMAGE-REVISION 0 IMAGE-REVISION !  VARIABLE LOGIN-LEN 0 LOGIN-LEN !  CREATE LOGIN-HOST 20 ALLOT
: >IMAGE-TREE ; : >PIXELS ; : >NODE ; : IMAGE-KEY ; : IMAGE-W ; : >H ; : >W0 ; : >H0 ; : >ASKED ; : >STATE ; : IMAGE-SLOT ;
: PORT-OPEN? -1 ;  : PORT-DONE EXECUTE ;  : ITS-ADDRESS DROP 0 0 ;  CREATE BOX-TABS 24 ALLOT  : BOX'S NIP ;
: PAGE-SIZE DROP 0 0 ;  : CLEAR-PAGE-KEYS ;  : CLEAR-PAGE-TOUCHES ;
: KILL-INSIDE DROP ;
: PAGE-MOULD 0 ;  : PAGE-BOX 0 ;  : LIMIT-INSIDE 2DROP ;  : GIVE DROP 2DROP ;  : PAGE-ADDRESS 0 0 ;  : PAGE-ADDRESS! DROP 2DROP 0 ;
: PAGE'S DROP 0 ;  : SHOW-INSIDE 2DROP 2DROP DROP 0 ;  : WAKE-PAGE DROP 0 ;
VARIABLE STUB-INPUTS 0 STUB-INPUTS !
: INPUT> 2DROP 2DROP 1 STUB-INPUTS +! -1 ;
: OWN-DISK? 2DROP 0 ;
: POST-ALLOWED? 2DROP 0 ;  : T ;  : form ;  : FIRST-OF DROP 0 ;  : HAS-SCRIPTS? 0 ;  : URL-PARSE 2DROP 0 0 ;  : URL-SECURE? 0 ;  : URL-SITE 0 0 ;
: FORGET-LOGIN ;  : LOGIN-SITE 2DROP 0 ;  : GO> DROP 0 0 -1 ;  : GET> DROP 0 ;  : GET-HOME 0 ;  : GET-HOW 0 ;  : OUT-GET 2DROP 0 0 0 0 0 ;
: OUT-GET-IN 2DROP 2DROP 0 0 0 0 0 ;  : REQ-TEXT-AT 0 ;
CREATE POST-TARGET 40 ALLOT  VARIABLE POST-TARGET#  CREATE POST-BYTES 40 ALLOT  VARIABLE POST-COUNT  VARIABLE FORM-AT  VARIABLE FORM-COUNT
: LOGIN-CLEAN? 2DROP 0 ;  : POST-CLEAR ;  : FORM-NOTE 2DROP ;
: DAMAGE-ADD 2DROP DROP ;  : DAMAGE-FIRST DROP 0 0 ;  : DAMAGE-SECOND DROP 0 0 ;  : DAMAGE-TWO? DROP 0 ;
: PAGE-DAMAGE-ROWS DROP 0 ;  : PAGE-INPUT-ACK DROP ;  : PAGE-PAINTED 2DROP ;  : PAGE-TOUCH? 0 ;  : PAGE-TOUCH> DROP 0 ;
: PAGE-KEY? 0 ;  : PAGE-KEY> DROP 0 ;
VARIABLE STUB-REPLIED 0 STUB-REPLIED !
: PAGE-INPUT-REPLIED? 2DROP STUB-REPLIED @ DUP IF 0 STUB-REPLIED ! THEN ;
: PAGE-INPUT-LATE? DROP 0 ;  : PAGE-INPUT-PENDING? DROP 0 ;
: PAGE-WAKE-DUE? DROP -1 ;  : QUEUE-PAGE-TOUCH 2DROP DROP ;  : QUEUE-PAGE-KEY DROP ;  : CSS-XY 0 0 ;  : XY DROP 0 ;
VARIABLE STUB-STATE 0 STUB-STATE ! : I-STATE DROP STUB-STATE ;
VARIABLE STUB-TILE-OK -1 STUB-TILE-OK !  VARIABLE STUB-TILE-CALLS 0 STUB-TILE-CALLS !
VARIABLE STUB-LAST-MODE -1 STUB-LAST-MODE !  VARIABLE STUB-MODE-AT-TILE -1 STUB-MODE-AT-TILE !
: TILE> 2DROP 2DROP 2DROP DROP 1 STUB-TILE-CALLS +! STUB-LAST-MODE @ STUB-MODE-AT-TILE ! STUB-TILE-OK @ ;
: BOX> 2DROP 2DROP -1 ;
: >BOX ( src dst len box -- ok? ) DROP DROP 6B00944 = IF @ STUB-LAST-MODE ! ELSE DROP THEN -1 ;
: PAGE-WANTS ( i box -- n ) DROP DUP 0= OVER 5 = OR IF DROP -1 ELSE DROP 0 THEN ;
`;

const BOXVIEW_GL_HOOKS = `HEX
VARIABLE R-SYNC 0 R-SYNC !  VARIABLE R-OFF 0 R-OFF !  VARIABLE GOT-I 0 GOT-I !  VARIABLE GOT-O 0 GOT-O !
: MOCK-BV-SYNC ( mbox -- ) DROP 1 R-SYNC +! -1 MORE ! ;
: MOCK-BV-OFF ( -- ) 1 R-OFF +! ;
: MOCK-BV-RDY ( -- f ) -1 ;
: C2D-BOX-HOOKS ( r a i o -- s o rdy ) GOT-O ! GOT-I ! 2DROP ['] MOCK-BV-SYNC ['] MOCK-BV-OFF ['] MOCK-BV-RDY ;
`;

(async () => {
  fs.mkdirSync('build/c2d-box', { recursive: true });
  fs.writeFileSync('build/c2d-box/hpre.fth', HOST_HARNESS);
  fs.writeFileSync('build/c2d-box/bv-nogl.fth', BOXVIEW_STUBS);
  fs.writeFileSync('build/c2d-box/bv-gl.fth', BOXVIEW_STUBS + BOXVIEW_GL_HOOKS);

  const gout = await runGuest();
  for (const l of gout.split('\n')) if (/^(ok|FAIL)   guest:/.test(l)) console.log(l);
  const gpass = /GUEST-DONE 0\b/.test(gout) && !/FAIL guest:/.test(gout);
  say(gpass, 'guest suite', gpass ? '' : '\n' + gout.slice(-800));

  const hout = await run('arm', 'c2d-host', ['build/c2d-box/hpre.fth', 'web/tiles.fth', 'web/gltiles.fth'], HOST_TEST);
  for (const l of hout.split('\n')) if (/^(ok|FAIL)   host:/.test(l)) console.log(l);
  const hpass = /HOST-DONE 0\b/.test(hout) && !/FAIL host:/.test(hout);
  say(hpass, 'host suite', hpass ? '' : '\n' + hout.slice(-800));

  const bvNoGl = await run('arm', 'c2d-bv-nogl', ['build/c2d-box/bv-nogl.fth', 'web/boxview.fth'],
    "HEX 'B-C2D-SYNC @ 0= 'B-C2D-OFF @ 0= AND 'B-C2D-READY? @ 0= AND B-C2D-SYNC B-C2D-OFF CR .\" BV-NOGL \" . .S CR BYE");
  say(/BV-NOGL -1\s*$/m.test(bvNoGl), 'boxview compiles and no-ops cleanly without gltiles.fth', bvNoGl.slice(-200));

  const bvGl = await run('arm', 'c2d-bv-gl', ['build/c2d-box/bv-gl.fth', 'web/boxview.fth'],
    `HEX
    : TEST-BV
      'B-C2D-SYNC @ 0= 0=  'B-C2D-OFF @ 0= 0= AND  'B-C2D-READY? @ EXECUTE AND
      GOT-I @ ['] BOXED? = AND  GOT-O @ ['] B-C2D-OVER = AND
      1234 3 BOX-ON  R-OFF @ 1 = AND  R-SYNC @ 1 = AND
      0 MORE !  0 STUB-INPUTS !  -1 STUB-REPLIED !
      BOX-TURN
      R-SYNC @ 2 = AND  MORE @ -1 = AND  STUB-INPUTS @ 0= AND
      \\ B-C2D-OVER sets mode=1 for TILE> and restores mode=0 afterwards
      0 0 10 10 1000 40 1 B-C2D-OVER -1 = AND
      STUB-MODE-AT-TILE @ 1 = AND  STUB-LAST-MODE @ 0= AND
      \\ Even when TILE> fails, B-C2D-OVER still restores mode=0
      0 STUB-TILE-OK !
      0 0 10 10 1000 40 2 B-C2D-OVER 0= AND
      STUB-MODE-AT-TILE @ 2 = AND  STUB-LAST-MODE @ 0= AND
      -1 STUB-TILE-OK !
      BOX-OFF  R-OFF @ 2 = AND
      CR ." BV-GL " . .S CR ;
    TEST-BV BYE`);
  say(/BV-GL -1\s*$/m.test(bvGl), 'boxview binds gltiles hooks, B-C2D-OVER sets/restores mode, and exits BOX-TURN immediately', bvGl.slice(-200));

  process.exit(failed);
})().catch(e => { console.error(e); process.exit(1); });
