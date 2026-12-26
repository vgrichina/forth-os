#!/usr/bin/env node
// web/tiles.fth, see BROWSER.md: which tiles are made and kept, and what is on the glass. Run ./build.sh first.
//   tiles.js [js|arm|x86]   the keeping, with a GPU made up here that composes in memory. Its page has another
//                           colour in every pixel, which tells where it belongs, so any seam or slip shows
//   tiles.js page           web-os/sys/gpu.fth in headless Chrome: WebGL's pixels against PAINT-TO's. Run web-os/build.sh first
//   tiles.js view           a real page there, with the loop of view.fth, keys and fingers: WebGL against the canvas mode
//                          TODO_ONLY=1 runs just the real GPU TODO interaction
// Without arguments: js, arm and page; x86 takes minutes
require('./ends');
const { spawn, execFileSync } = require('child_process'), fs = require('fs');
process.chdir(__dirname + '/..');
const T = 'build/tiles'; fs.mkdirSync(T, { recursive: true });
let failed = 0;
const say = (ok, ...what) => { console.log(ok ? 'ok  ' : 'FAIL', 'tiles', ...what); failed |= !ok; };
const sleep = ms => new Promise(r => setTimeout(r, ms));

// What tiles.fth needs of layout.fth, paint.fth and view.fth. Pixel x y of the page: y * 800 + x, and the zoom on top
const PAGE = `HEX NATIVE-ON
VARIABLE ZOOM 3 ZOOM !  VARIABLE VIEW-X 0 VIEW-X !  VARIABLE VIEW-Y 0 VIEW-Y !  VARIABLE SCALE 10000 SCALE !
VARIABLE MORE  VARIABLE PAGE# 0 PAGE# !  VARIABLE DOC# 0 DOC# !  VARIABLE BAR# 0 BAR# !  VARIABLE LONG 4E20 LONG !  VARIABLE WIDE 438 WIDE !  VARIABLE SALT 0 SALT !
: PAGE-H LONG @ ;  : PAGE-W WIDE @ ;  VARIABLE BAR-HIGH 0 BAR-HIGH !  : BAR-H BAR-HIGH @ ;
VARIABLE PX  VARIABLE PLINE  VARIABLE PW  VARIABLE ASKED 0 ASKED !
: PAINT-TO ( a line w h x y -- ) 1 ASKED +!  SWAP PX ! 800 * PX @ + ZOOM @ 1C LSHIFT + SALT @ + PX !  >R PW ! PLINE ! R>
  FOR PX @ OVER PW @ FOR 2DUP ! 4 + SWAP 1+ SWAP NEXT 2DROP  PLINE @ +  800 PX +! NEXT DROP ;
VARIABLE 'PAINT-TO  ' PAINT-TO 'PAINT-TO !   : PAINT-PAGE 'PAINT-TO @ EXECUTE ;
438 CONSTANT GLASS-W  780 CONSTANT GLASS-H  2F8 CONSTANT BAR-MOST
: PAINT-BAR ( a line -- ) BAR-H FOR OVER GLASS-W FOR R@ BAR# @ 18 LSHIFT + OVER ! 4 + NEXT DROP  SWAP OVER + SWAP NEXT 2DROP ;
VARIABLE OVER# 0 OVER# !  VARIABLE #STUCK 0 #STUCK !  VARIABLE EYE-Y  VARIABLE EYE-H  : STUCK-AT 0 ;  : STUCK-BY ;  : BURIED? DROP 0 ;  : ?STAYS ;  2000000 CONSTANT RING  10E0 CONSTANT RING-LINE  VARIABLE R-ZOOM  VARIABLE R-BAR
VARIABLE 'REDRAW  VARIABLE TO-DO  : VIEWER ( xt -- ) TO-DO @ EXECUTE ;
VARIABLE 'RECT-REDRAW VARIABLE RECT-REDRAW-WHEN
VARIABLE FPS-TEST-MASK
VARIABLE FRAME-BUSY VARIABLE OLD-TILE-AT
: FPS-PRESENT FPS-TEST-MASK ! ;
NATIVE-OFF
`;
const floatWord = /^: FLOAT [^]*?OR OR ;/m.exec(fs.readFileSync('forth/gpu.fth', 'latin1'))[0];
// The words of gpu.fth: images, and rectangles along the axes, whose pixels it takes from the nearest place
const FAKE = data => `HEX NATIVE-ON
${data} CONSTANT SHOWN-AT   SHOWN-AT 7E9000 + CONSTANT ARENA   1100000 CONSTANT ARENA#  SHOWN-AT 1900000 + CONSTANT FRESH-AT
${floatWord}
VARIABLE ARENA>  VARIABLE FRESH>  VARIABLE HUNG 0 HUNG !
: TAKE ( bytes pointer -- a ) DUP @ >R SWAP 3F + -40 AND R@ + SWAP ! R> ;
: FRESH FRESH> TAKE ;
: .PIXELS ;  : .WIDE 4 + ;  : .TALL 8 + ;  : .LINE C + ;
: IMAGE ( w h levels kind -- image | 0 ) 2DROP  OVER 4 * 1F + -20 AND  2DUP * 80 + ARENA> TAKE >R  R@ .LINE !  R@ .TALL !  R@ .WIDE !
  R@ 40 + R@ .PIXELS !  ARENA> @ ARENA - ARENA# > IF R> DROP 0 ELSE 7E57 R@ .PIXELS @ R@ .LINE @ R@ .TALL @ * + ! R> THEN ;
: WHOLE? ( image -- f ) DUP .PIXELS @ OVER .LINE @ ROT .TALL @ * + @ 7E57 = ;
: LEVEL ( n image -- a w h line ) SWAP DROP >R R@ .PIXELS @ R@ .WIDE @ R@ .TALL @ R> .LINE @ ;
: /FLOOR ( n d -- n ) OVER 0< IF SWAP 1+ SWAP / 1- ELSE / THEN ;
VARIABLE USED  VARIABLE MESHED  VARIABLE PLACED  VARIABLE CLEARED  VARIABLE SHADE
: USE USED ! ;  : MESH MESHED ! ;  : PLACE PLACED ! ;  : SHADED 1 SHADE ! ;  : BLEND DROP ;
VARIABLE STEP 1 STEP !  : LINES ( -- n ) 780 STEP @ / ;             \\ only every so many of the glass, to be quick
: CELLS! ( n a cells -- ) FOR 2DUP ! 4 + NEXT 2DROP ;
: CLEAR ( rrggbb -- ) DROP 7FFFFFFF CLEARED !  LINES FOR 7FFFFFFF R@ STEP @ * 1- 10E0 * SHOWN-AT + 438 CELLS! NEXT  0 SHADE ! ;
: FIXED ( float -- n ) DUP 0= IF EXIT THEN  DUP 7FFFFF AND 800000 OR  OVER 17 RSHIFT FF AND 86 -  DUP 0< IF NEGATE RSHIFT ELSE LSHIFT THEN  SWAP 0< IF NEGATE THEN ;
CREATE FROM-X 438 4 * ALLOT
VARIABLE A0 VARIABLE B0 VARIABLE A1 VARIABLE B1  VARIABLE DEEP  VARIABLE ODD 0 ODD !  VARIABLE SOURCE
: CORNER ( indices i -- a ) 4 * + @ 20 * MESHED @ + ;
: STARTS ( n -- pixel ) 7FFF + 10000 /FLOOR ;                           \\ the first whose middle is not before n
: FROM ( pixel n0 n1 size -- place ) >R OVER - >R  SWAP 10 LSHIFT 8000 + SWAP - R> R> SWAP >R UM* R> UM/MOD NIP ;
: BATCH ( indices n -- ) 6 = 0= IF 1 ODD +! DROP EXIT THEN
  DUP 0 CORNER  DUP @ FIXED A0 !  4 + @ FIXED B0 !  DUP 5 CORNER DUP @ FIXED A1 ! 4 + @ FIXED B1 !
  DUP 1 CORNER @ FIXED A1 @ - ODD +!  DUP 2 CORNER 4 + @ FIXED B1 @ - ODD +!  DUP 0 CORNER C + @ ODD +!  5 CORNER 10 + @ FIXED DEEP !  SHADE @ 1- ODD +!
  438 FOR R@ 1- A0 @ STARTS A1 @ STARTS WITHIN IF R@ 1- A0 @ A1 @ USED @ .WIDE @ FROM 4 * ELSE -1 THEN FROM-X R@ 1- 4 * + ! NEXT
  LINES FOR R@ STEP @ * 1- DUP B0 @ STARTS B1 @ STARTS WITHIN IF
    DUP B0 @ B1 @ USED @ .TALL @ DEEP @ * 8000 + 10 RSHIFT FROM USED @ .LINE @ * USED @ .PIXELS @ + SOURCE !
    10E0 * SHOWN-AT +  FROM-X 438 FOR ( to from-x ) DUP @ DUP 0< IF DROP ELSE SOURCE @ + @ >R OVER R> SWAP ! THEN 4 + SWAP 4 + SWAP NEXT 2DROP
  ELSE DROP THEN NEXT ;
: NEXT-SHOWN ( -- ok? ) FRESH-AT FRESH> !  HUNG @ 0= ;
: GPU-OPEN ( -- ok? ) ARENA ARENA> ! FRESH-AT FRESH> ! -1 ;   : OWN EXECUTE ;
NATIVE-OFF
`;
const TEST = `HEX NATIVE-ON
VARIABLE WRONG  VARIABLE HOLES  VARIABLE BAD 0 BAD !  VARIABLE OFF 0 OFF !  VARIABLE WY  
: SAY ( ok? a u -- ) ROT DUP 0= IF 1 BAD +! THEN IF ." ok   " ELSE ." FAIL " THEN TYPE SPACE ;
: PLACE-OF ( pixel view -- n ) >R 10 LSHIFT 8000 + SCALE @ / R> + ;
: ABOUT ( n m -- f ) - ABS OFF @ > 0= ;
\\ the pixels of line y that are neither holes nor what belongs there; scaled: give or take OFF
: RIGHT? ( a y -- ) VIEW-Y @ PLACE-OF WY !  438 FOR DUP @  DUP 7FFFFFFF = IF DROP 1 HOLES +! ELSE
    SALT @ - FFFFFFF AND  DUP 7FF AND 438 R@ - VIEW-X @ PLACE-OF ABOUT  SWAP B RSHIFT WY @ ABOUT AND 0= IF 1 WRONG +! THEN THEN 4 + NEXT DROP ;
: EXACT ( a y -- ) VIEW-Y @ + 800 * VIEW-X @ + ZOOM @ 1C LSHIFT + SALT @ + SWAP 438 FOR ( want a ) 2DUP @ - IF DUP @ 7FFFFFFF = IF 1 HOLES +! ELSE 1 WRONG +! THEN THEN 4 + SWAP 1+ SWAP NEXT 2DROP ;
: CHECK ( -- ) 0 WRONG ! 0 HOLES !  780 BAR-H - STEP @ / FOR R@ STEP @ * 1- DUP 10E0 * SHOWN-AT + SWAP OFF @ IF RIGHT? ELSE EXACT THEN NEXT ;
VARIABLE CALLS  VARIABLE MOST
: ONCE ( -- ) SHOW-TILES 1 CALLS +! MADE @ MOST @ MAX MOST ! ;
: SETTLE ( -- ) 0 CALLS ! BEGIN ONCE MORE @ 0= CALLS @ 40 > OR UNTIL ;
: GOOD? ( -- f ) CHECK WRONG @ HOLES @ OR 0= ;
: GO ( y -- ) VIEW-Y ! SETTLE ;
VARIABLE SEED 1 SEED !  : RANDOM ( n -- m ) SEED @ 41C64E6D * 3039 + DUP SEED ! 8 RSHIFT SWAP MOD ;
: .N ( n -- ) BASE @ SWAP DECIMAL . BASE ! ;
: RUN-ALL ( -- )
  GPU-OPEN DROP POOL  7FFFFFFF PATIENCE !
  ARENA> @ ARENA - 1000000 > 0= S" 16 MB at most" SAY ARENA> @ ARENA - .N CR
  0 ASKED ! 0 MOST ! SETTLE GOOD? S" the start" SAY CALLS @ .N ." pictures" CR
  PANEL-FULL? S" can skip clear with all visible tiles" SAY CR
  1 HOLES# ! PANEL-FULL? 0= S" missing tiles need clear" SAY CR 0 HOLES# !
  0 X0 ! 0 Y0 ! 1680000 X1 ! 1000000 Y1 ! COVER-BOX
  COVERED? S" opaque rectangle covers the tile" SAY CR
  1 X1 +! COVERED? 0= S" partial coverage keeps the tile" SAY CR 0 COVER-R !
  MOST @ 4 > 0= S" a few in a picture" SAY MOST @ .N CR
  ASKED @ 2A > 0= S" no more than there is room for" SAY ASKED @ .N CR
  ASKED @ SHOW-TILES SHOW-TILES ASKED @ = S" stands still: nothing new" SAY CR
  FPS-TEST-MASK @ 0= S" FPS: no new picture from cached tiles" SAY CR
  \\ 60 pixels a picture, up to the end of 20000
  1F STEP ! 0 WRONG ! 0 ALL-MADE ! 0  12C FOR 12C R@ - 3C * 4E20 780 - MIN VIEW-Y ! SHOW-TILES CHECK WRONG @ HOLES @ OR + NEXT
  DUP 0= S" 300 pictures down, all whole" SAY .N CR
  ALL-MADE @ F0 #TILES - > 0= S" each tile made once" SAY ALL-MADE @ .N CR
  4E20 780 - GO GOOD? S" the end" SAY CR
  0 12C FOR R@ 1- 3C * 4E20 780 - MIN VIEW-Y ! SHOW-TILES CHECK WRONG @ HOLES @ OR + NEXT DUP 0= S" and up again" SAY .N CR
  1388 GO ASKED @ 40 FOR R@ 1 AND IF 64 ELSE -64 THEN VIEW-Y +! SHOW-TILES CHECK WRONG @ HOLES @ OR IF 1000 ASKED +! THEN NEXT ASKED @ SWAP - DUP 4 < S" a trembling finger makes none" SAY .N CR
  0 GO  4E20 780 - VIEW-Y ! SHOW-TILES CHECK WRONG @ 0= HOLES @ 0= 0= AND S" a jump to the end: holes at first, nothing wrong" SAY HOLES @ .N CR
  1 STEP ! SETTLE GOOD? S" then whole" SAY CALLS @ .N CR  1F STEP !
  0 GO GOOD? S" and back" SAY CALLS @ .N CR
  0 50 FOR 4E20 780 - RANDOM VIEW-Y ! SHOW-TILES CHECK WRONG @ + SETTLE CHECK WRONG @ HOLES @ OR + NEXT DUP 0= S" 80 places anywhere" SAY .N CR
  0 #TILES FOR R@ 1- TILE .IMAGE @ WHOLE? 0= - NEXT 0= S" nothing written beyond a tile" SAY CR
  \\ two fingers: the same tiles larger, then the new zoom
  1388 GO  ASKED @  1 OFF !  0 20 FOR 21 R@ - 2AA * 10000 + SCALE ! 21 R@ - 5 * VIEW-X !  SHOW-TILES CHECK WRONG @ HOLES @ OR + NEXT DUP 0= S" two fingers: larger, without a seam" SAY .N ASKED @ SWAP - .N ." new" CR
  4 ZOOM ! 5A0 WIDE ! 682B LONG !  10000 SCALE ! 1A0B VIEW-Y ! C8 VIEW-X !  SHOW-TILES HOLES# @ 0= 0= S" a new zoom: holes" SAY  CHECK HOLES @ 0= S" filled by the old tiles" SAY HOLES @ .N ." holes" CR
  0 OFF ! SETTLE GOOD? S" then drawn anew" SAY CALLS @ .N CR
  1 OFF ! 8000 SCALE !  0 VIEW-X ! 1000 VIEW-Y ! ASKED @ SETTLE CHECK WRONG @ 0= MORE @ 0= AND S" half as large: more than there is room for, but it ends" SAY ASKED @ SWAP - .N ." made " HOLES @ .N ." holes" CR
  ASKED @ 5 FOR SHOW-TILES NEXT ASKED @ = S" and makes none again and again" SAY CR
  0 OFF ! 10000 SCALE ! 3 ZOOM ! 438 WIDE ! 4E20 LONG ! 400 GO GOOD? S" back to the first zoom" SAY CR
  \\ news
  10 20 410 20 REPAINT-RECT SETTLE MADE @ 1 = S" a small canvas: one tile repainted" SAY CR
  1 FEW ! 10 200 410 20 REPAINT-RECT SHOW-TILES
  STALE# @ 1 = FRAME-BUSY @ AND FPS-TEST-MASK @ 0= AND S" a canvas waits for its remaining visible tile" SAY CR
  4 ROW ! 0 COL ! FIND-TILE .STALE @ IF 1 ELSE 0 THEN DUP >R TILE-W * 20 410 20 REPAINT-RECT SHOW-TILES
  4 ROW ! R@ 1 XOR COL ! FIND-TILE .STALE @ 0=  STALE# @ 1 = AND S" an older dirty tile is painted before a tile changed again" SAY CR R> DROP
  SHOW-TILES STALE# @ 0= FRAME-BUSY @ 0= AND FPS-TEST-MASK @ 1 = AND S" FPS: the complete canvas frame is shown" SAY CR
  4 FEW !
  1000000 SALT ! 400 780 REPAINT SHOW-TILES  FPS-TEST-MASK @ 0= S" FPS: a partial picture is not a frame" SAY CR
  CHECK HOLES @ 0= WRONG @ 0= 0= AND S" a strip changes: no holes" SAY SETTLE GOOD? S" then all new" SAY CR
  \\ laid out anew, as when a script ticks a box: before, all tiles went at once and the glass blinked for some pictures
  1800000 SALT ! 1 PAGE# +! ASKED @ SHOW-TILES ASKED @ SWAP - CHECK HOLES @ 0= WRONG @ 0= AND OVER 18 = AND S" the same page laid out anew: the old tiles stay until all on the glass are new in one picture" SAY .N ." tiles" CR
  SETTLE GOOD? S" then the rest" SAY CR
  2000000 SALT ! 1 DOC# +! 1 PAGE# +! SHOW-TILES CHECK HOLES @ 0= 0= S" another page: the old one is gone" SAY SETTLE GOOD? S" the new one is there" SAY CR
  12C LONG ! 1 DOC# +! 1 PAGE# +! ASKED @ 0 GO GOOD? S" a short page" SAY ASKED @ SWAP - DUP 18 = S" only what is seen" SAY .N CR
  1 STEP ! 80 BAR-HIGH ! 1 PAGE# +! 4E20 LONG ! GPU-OPEN DROP POOL 777 GO GOOD? S" above the bar" SAY
    0 80 FOR SHOWN-AT 780 R@ - 10E0 * + 438 FOR DUP @ R@ - IF SWAP 1+ SWAP THEN 4 + NEXT DROP NEXT 0= S" the bar" SAY
    1 BAR# +! SHOW-TILES SHOWN-AT 780 1- 10E0 * + @ 1000438 = S" another bar" SAY
    FPS-TEST-MASK @ 0= S" FPS: the bar alone is not a new picture" SAY
    2F8 BAR-HIGH ! 1 BAR# +! SHOW-TILES SHOWN-AT 780 2F8 - 10E0 * + @ 2000438 = SETTLE GOOD? AND S" a high bar" SAY
    SHOWN-AT 77F 10E0 * + @ 2000438 = ARENA BAR-IMAGE @ WHOLE? NIP AND S" all of it, nothing behind it" SAY
    ARENA> @ ARENA - 1000000 > 0= S" still 16 MB" SAY CR
  ODD @ 0= S" rectangles only" SAY CR
  1 HUNG ! ['] SHOW-TILES CATCH 0= 0= S" a GPU that hangs is an error" SAY CR
  ." matrix " 10 FOR GLASS 10 R@ - 4 * + @ U. NEXT CR ;
NATIVE-OFF  HEX RUN-ALL  BAD @ .N ." bad, the end" CR BYE
`;
const CPU = {
  js: { files: 'js lang', data: '4000000', make: img => ['node', ['vm/js.js', img]] },
  arm: { files: 'arm64 lang virt console trap stitch64 stitch', data: '4C000000 PHYS',
    make: img => { const v = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(v); fs.writeFileSync(img, Buffer.concat([v, fs.readFileSync(img)]));
      const own = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
      return ['qemu-system-aarch64', ['-M', 'virt', '-m', '512', ...own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'], '-kernel', img, ...QEMU]]; } },
  x86: { files: 'x86 lang text pc console guard room stitch86 stitch ide', data: '4000000 PHYS', more: ': TICKS 0 ; 64 CONSTANT HZ\n',
    make: img => ['qemu-system-i386', ['-m', '256', '-kernel', 'build/bootvm', '-initrd', img, ...QEMU]] } };
const QEMU = ['-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'];
async function keeping(cpu) {
  const c = CPU[cpu], t = `${T}/${cpu}1.fth`, u = `${T}/${cpu}2.fth`, img = `${T}/${cpu}.img`, forth = f => (process.env.OLD || '') + `forth/${f}.fth`, start = Date.now();
  fs.writeFileSync(t, `HEX 0 VP !\n${c.more || ''}` + PAGE + FAKE(c.data) + fs.readFileSync('web/gl.fth', 'latin1')); fs.writeFileSync(u, TEST); fs.writeFileSync(T + '/quiet.fth', ': SCREEN DROP ;\n');
  const files = cpu === 'js' ? [...'core boot js lang'.split(' ').map(forth), 'web-os/host.fth', 'forth/text.fth', 'forth/font.fth', 'web-os/screen.fth', 'forth/console.fth', 'web-os/ticks.fth']
    : ['core', 'boot', ...c.files.split(' ')].flatMap(f => f === 'console' ? [T + '/quiet.fth', forth(f)] : forth(f));
  execFileSync('node', ['tools/cross.js', img, ...files, t, 'web/tiles.fth', u]);
  const [prog, args] = c.make(img), q = spawn(prog, args, { timeout: cpu === 'x86' ? 400000 : 110000 }); let got = '';
  for (const s of [q.stdout, q.stderr]) s.on('data', d => { got += d; if (/fault|overflow| \?/.test(got)) setTimeout(() => q.kill(), 500); });
  process.on('exit', () => q.kill('SIGKILL'));
  await new Promise(r => q.on('close', r)); got = got.replace(/\r/g, ''); fs.writeFileSync(`${T}/${cpu}.out`, got);
  const m = (/matrix (.*)/.exec(got)?.[1] || '').trim().split(' ').map(h => new Float32Array(new Uint32Array([parseInt(h, 16)]).buffer)[0]);
  const want = [2 / 1080, 0, 0, 0, 0, -2 / 1920, 0, 0, 0, 0, 0, 0, -1, 1, 0, 1];
  const lines = got.split('\n').filter(l => /^(ok|FAIL) /.test(l)), n = (got.match(/\bok {3}/g) || []).length;
  for (const l of lines) if (l.includes('FAIL')) console.log('     ' + l);
  if (process.env.SHOW) console.log(got);
  say(/\n0 bad, the end/.test(got) && n > 30, cpu, n, 'checks,', Date.now() - start, 'ms', /the end/.test(got) ? '' : '\n' + got.slice(-900));
  say(m.length === 16 && m.every((x, i) => Math.abs(x - want[i]) < 1e-9 + Math.abs(want[i]) * 1e-5), cpu, 'the matrix');
}

// --- the page: memory is shared, so the sources go in without the disk, and Forth and we take turns at two cells
const TOUR = `HEX
: STOP-AT ( n -- ) 3F00000 !  BEGIN 3F00004 @ 3F00000 @ = 0= WHILE 5 NAP REPEAT ;
: SETTLE  ( -- ) 20 FOR SHOW-TILES MORE @ 0= IF R> DROP EXIT THEN NEXT ;
: COMPARE ( n y x -- ) VIEW-X ! VIEW-Y ! SETTLE  4000000 10E0 GLASS-W GLASS-H VIEW-X @ VIEW-Y @ PAINT-TO STOP-AT ;
: TOUR    ( -- ) 1 0 0 COMPARE  2 1 0 COMPARE  3 1237 0 COMPARE  4 PAGE-H GLASS-H - 0 COMPARE
  1000000 SALT ! VIEW-Y @ GLASS-H REPAINT  5 VIEW-Y @ 0 COMPARE  4 ZOOM ! 5A0 WIDE !  6 1A0B C9 COMPARE
  1C000 SCALE !  SHOW-TILES SHOW-TILES 7 STOP-AT  10000 SCALE !
  0 VIEW-X !  TICKS 12C FOR 1E VIEW-Y +! SHOW-TILES NEXT TICKS SWAP - 3F00008 !  TILE-TIME @ 3F0000C !  8 STOP-AT ;
' TOUR TO-DO !  BROWSE-GPU 9 3F00000 ! 5 DECIMAL .
`;
async function page() {
  const { browser } = require('./web.js'), server = spawn('node', ['tools/web.js', '0'], { stdio: ['ignore', 'pipe', 'inherit'] });
  const port = await new Promise(r => server.stdout.on('data', d => r(String(d).match(/:(\d+)\//)[1])));
  try { await browser(port, async ({ open, see, keys, type, js, shot }) => {
    await open(); await see('boots', '10Quit'); await keys('f10');
    const source = PAGE + fs.readFileSync('web/gl.fth', 'latin1') + fs.readFileSync('web/tiles.fth', 'latin1') + TOUR;
    await js(`{ const s = atob('${Buffer.from(source, 'latin1').toString('base64')}'); for (let i = 0; i < s.length; i++) U[0x3000000 + i] = s.charCodeAt(i); I[0x3F00000 >> 2] = I[0x3F00004 >> 2] = 0; }`);
    await type('hex 3000000 ' + source.length.toString(16) + ' evaluate');
    // what is on the glass, read back as soon as it is drawn
    await js(`new Promise(r => { const t = setInterval(() => { if (!picture) return; clearInterval(t); const p = picture; window.glass = new Uint8Array(1080 * 1920 * 4);
      picture = () => { const last = I[0x10B0A4 >> 2]; p(); if (I[0x3F00000 >> 2] < 7 && I[0x10B0A4 >> 2] !== last) gl.readPixels(0, 0, 1080, 1920, gl.RGBA, gl.UNSIGNED_BYTE, glass); }; r(); }, 1); setTimeout(r, 5000); })`);
    const stop = async n => { for (const end = Date.now() + 15000; Date.now() < end; await sleep(20)) if (await js('I[0x3F00000 >> 2]') === n) return true; say(false, 'page: stop', n); await see('what it says', 'nothing'); return false; };
    const names = ['', 'the start', 'a line further', 'in the middle', 'the end', 'changed', 'another zoom, to the right'];
    for (let n = 1; n < 7; n++) { if (!await stop(n)) return; await sleep(50);
      const [wrong, most] = await js(`(() => { let wrong = 0, most = 0; for (let y = 0; y < 1920; y++) for (let x = 0; x < 1080; x++) { const a = 0x4000000 + (y * 1080 + x) * 4, b = ((1919 - y) * 1080 + x) * 4;
        const d = Math.max(Math.abs(U[a] - glass[b]), Math.abs(U[a + 1] - glass[b + 1]), Math.abs(U[a + 2] - glass[b + 2])); if (d) wrong++; if (d > most) most = d; } return [wrong, most]; })()`);
      say(!wrong, 'page:', names[n] + ', every pixel as PAINT-TO has it', wrong, 'differ, by', most, 'at most'); await js('I[0x3F00004 >> 2] = ' + n); }
    if (!await stop(7)) return; await shot('tiles-zoom'); await js('I[0x3F00004 >> 2] = 7'); if (!await stop(8)) return;
    const [us, tile] = await js('[I[0x3F00008 >> 2], I[0x3F0000C >> 2]]'); say(us < 12e6, 'page: scrolls', (300e6 / us).toFixed(1), 'pictures a second; a tile takes', tile, 'us'); await shot('tiles'); await js('I[0x3F00004 >> 2] = 8');
    await see('ends', '5  ok'); }); }
  finally { server.kill(); }
}

// --- the whole browser, loaded from the disk as web-os/browser.fth does. BOTH is an xt for VIEWER: the tiles, and when they
// are all there the same view by SHOW-CANVAS, at A800000 for us, above the JavaScript region and below the GL list;
// cell 3F00000 counts these
const STORY = '<!DOCTYPE html><title>Tiles</title><style>body{margin:8px;background:#fffbe8}h2{color:#a02020}.b{background:#d0e8ff;border:2px solid #2060a0;padding:6px}.top{position:fixed;top:0;left:0;right:0;height:26px;background:#345;color:#fff;z-index:9}.foot{position:fixed;bottom:12px;right:9px;border:3px solid #a03;padding:3px;color:#050}.b{position:sticky;top:26px}.c{overflow:hidden;height:30px;width:120px;position:relative}.c i{position:absolute;left:70px;top:10px;width:99px;height:99px;background:#7c4}</style><div class=top>What <a href="#p7">stays</a> here</div><div class=foot>See through</div><h1>Tiles and canvas</h1><div class=c>cut off <i></i></div><img src="/web/red.png" width=120 height=30><p>and <img src="/web/grn.png"> in a line' +
  Array.from({ length: 60 }, (_, i) => '<h2 id=p' + i + '>Part ' + i + '</h2><p>The same page in <b>two</b> <i>modes</i>: ' + 'words of many lengths, '.repeat(3 + i % 5) + '<a href="#p' + (i * 7 % 60) + '">a link</a>.</p>' + (i % 3 ? '' : '<div class=b>A box with <code>code</code>.</div><ul><li>one<li>two</ul>')).join('');
const BOTH = `HEX
VARIABLE FULL-ONES 0 FULL-ONES !
: COPY-CANVAS 780 FOR R@ 1- DUP ROW-AT SWAP 10E0 * A800000 + 10E0 POUR NEXT ;
: BOTH ( -- ) 1 3F00038 !  SHOW-TILES MORE @ SCALE @ 10000 - OR IF EXIT THEN  'TO-GLASS @ ['] NOTHING 'TO-GLASS ! SHOW-CANVAS 'TO-GLASS ! COPY-CANVAS
  VIEW-Y @ 3F00024 !  ZOOM @ 3F00028 !  PAGE-H 3F0002C !  VIEW-X @ 3F00030 !  TILE-TIME @ 3F00034 !  1 FULL-ONES +!  FULL-ONES @ 3F00000 !  0 3F00038 ! ;
: BOTH-ANEW ( y h -- ) 2DUP REPAINT RING-ANEW ;
: RUN-BOTH ( -- ) ['] BOTH-ANEW 'REDRAW !  ['] BOTH VIEWER ;
: BOTH-MODES ( -- ) GL-OPEN DROP POOL ['] RUN-BOTH GL-OWN ;
VARIABLE SLOW   VARIABLE MOST-US
: SCROLLS ( -- )
  0 SLOW ! 0 MOST-US !  BEGIN SHOW-TILES MORE @ 0= UNTIL  TICKS
  12C FOR 1E VIEW-Y +! SHOW-TILES HOLES# @ SLOW +!  TILE-TIME @ MOST-US @ MAX MOST-US ! NEXT  TICKS SWAP - 3F00008 !  SLOW @ 3F0000C !  MOST-US @ 3F00010 ! ;
: SPEED   ( -- ) 3 ZOOM ! GLASS-W 3 / LAYOUT 1 PAGE# +!  10000 SCALE !  0 VIEW-X ! 0 VIEW-Y !  GL-OPEN DROP POOL  ['] SCROLLS GL-OWN ;
S" /web/story.htm" OPEN-TYPED DROP
DECIMAL 4711 .
`;
// The real disk's TODO page in the GPU view. Read its tree only between scripts and layouts.
// The tap itself comes through the canvas's pointer handlers.
const TODO = `HEX
VARIABLE TODO-IDLE0
CV 3F00058 !
: TODO-COUNT ( -- n ) S" left" D-BY-ID D-FIRST D-TEXT@  2DUP S" 2 things to do" BYTES= IF 2DROP 2 EXIT THEN S" 1 thing to do" BYTES= NEGATE ;
: TODO-PROBE ( -- )
  TODO-IDLE0 @ EXECUTE  LOG# @ 3F00040 ! LOG 3F00054 !
  AWAKE @ BUSY @ 0= AND D-BUSY? 0= AND D-CHANGED? 0= AND MORE @ 0= AND 0= IF EXIT THEN
  TODO-COUNT 3F00044 !  S" list" D-BY-ID D-FIRST ?DUP IF
    DUP S" class" D-ATTR@ IF S" done" BYTES= ELSE 0 THEN 3F00048 !
    D-FIRST D-BOX IF 2 / ROT + SWAP 2 / ROT +  ZOOM @ * 40 / VIEW-X @ - 3F0004C !  ZOOM @ * 40 / VIEW-Y @ - 3F00050 ! ELSE 2DROP 2DROP THEN THEN ;
: TODO-WITH ( xt -- ) S" /web/todo.htm" OPEN-TYPED DROP
  'IDLE @ TODO-IDLE0 ! ['] TODO-PROBE 'IDLE !  CATCH TODO-IDLE0 @ 'IDLE ! THROW ;
: TODO-MODE ( -- ) ['] BROWSE-GPU TODO-WITH ;
: TODO-BOTH ( -- ) ['] BOTH-MODES TODO-WITH ;
`;
// web-os/build.sh into a directory of our own, with the browser on the disk whether it has it already or not
function pageBuild() {
  const D = T + '/web', W = D + '/page', names = [...fs.readFileSync('web-os/browser.fth', 'latin1').matchAll(/^INCLUDE \/web\/(.*)/gm)].map(m => 'web/' + m[1]);
  fs.mkdirSync(D + '/tools', { recursive: true }); fs.writeFileSync(D + '/story.htm', STORY); { const { png } = require('./pictures.js'); fs.writeFileSync(D + '/red.png', png(200, 100, 200, 0, 0)); fs.writeFileSync(D + '/grn.png', png(80, 40, 0, 200, 0)); }
  // BOTH right after tiles.fth: the files after it have words of the same names (SCALE of jsmath.fth, NOTHING of jsval.fth)
  const [words, end] = BOTH.split(/(?=^S" \/web\/story)/m);
  fs.writeFileSync(D + '/both.fth', fs.readFileSync('web-os/browser.fth', 'latin1').replace(/^S" .*BROWSE-ON$/m, '').replace(/^INCLUDE \/web\/tiles\.fth\n/m, m => m + words) + TODO + end);
  let b = fs.readFileSync('web-os/build.sh', 'latin1').replace('cd "$(dirname "$0")/.."', '').replace('W=build/page', 'W=' + W).replaceAll('build/js.img', W + '/js.img').replace('web-os/sw.js ' + W + '/js.img $W', 'web-os/sw.js $W');
  b = b.replace(/^node tools\/ramfat/m, 'put web web/url.fth ' + names.filter(n => n !== 'web/url.fth').join(' ') + ' web/start.htm ' + D + '/red.png ' + D + '/grn.png ' + D + '/story.htm ' + D + '/both.fth\nnode tools/ramfat');
  fs.writeFileSync(D + '/build.sh', b); execFileSync('sh', [D + '/build.sh'], { stdio: ['ignore', 'ignore', 'inherit'] });
  fs.writeFileSync(D + '/tools/web.js', fs.readFileSync('tools/web.js', 'latin1').replace("'../build/page'", "'../page'"));
  return D + '/tools/web.js';
}
async function view() {
  const { browser } = require('./web.js'), server = spawn('node', [pageBuild(), '0'], { stdio: ['ignore', 'pipe', 'inherit'] });
  const port = await new Promise(r => server.stdout.on('data', d => r(String(d).match(/:(\d+)\//)[1])));
  try { await browser(port, async ({ screen, keys, js, shot, send }) => {
    // The navigation crosses renderer processes. The old execution context may disappear
    // before its reply arrives, so wait for the guest's own ready marker.
    let openingError;
    send('Runtime.evaluate', { expression: 'location.assign(' + JSON.stringify(`http://localhost:${port}/`) + ')', returnByValue: true }, 30000).catch(e => { openingError = e; });
    const ready = async (what, want, ms = 120000) => {
      let last = '', error;
      for (const end = Date.now() + ms; Date.now() < end; await sleep(100)) {
        try { last = await screen(10000); if (last.includes(want)) { say(true, what); return; } }
        catch (e) { error = e; }
      }
      throw Error(what + ': missing ' + want + '\n' + [last, openingError, error].filter(Boolean).join('\n'));
    };
    const forth = line => js('more(chars(' + JSON.stringify(line + '\r') + '))');
    await ready('boots', '10Quit'); await keys('f10');
    await js('for (let i = 0; i < 16; i++) I[(0x3F00000 >> 2) + i] = 0');
    await forth('include /web/both.fth'); await ready('loads the browser', '4711  ok');
    // fingers on the picture: places one after the other, then none
    const fingers = async (...steps) => { const r = await js('(r => [r.left, r.top, r.width, r.height])(face.getBoundingClientRect())');
      for (const [i, p] of [...steps, []].entries()) { const touchPoints = []; for (let k = 0; k < p.length; k += 2) touchPoints.push({ x: r[0] + p[k] * r[2] / 1080, y: r[1] + p[k + 1] * r[3] / 1920, id: k });
        await send('Input.dispatchTouchEvent', { type: !i ? 'touchStart' : p.length ? 'touchMove' : 'touchEnd', touchPoints });
        if (!i) {
          // The guest samples the start of a drag. Do not move until it has seen the down event.
          let seen = false;
          for (const end = Date.now() + 10000; Date.now() < end; await sleep(8)) if (await js('(a => I[a + 4] > 0 && I[a + 5])(I[0x3F00058 >> 2] >> 2)', 10000)) { seen = true; break; }
          if (!seen) throw Error('guest did not see touch start');
        }
        await sleep(16); } };
    if (!process.env.TODO_ONLY) {
      await forth('both-modes 4712 decimal .');
      await js('new Promise(r => { const t = setInterval(() => { if (!picture) return; clearInterval(t); const p = picture; window.glass = new Uint8Array(1080 * 1920 * 4); picture = () => { const last = I[0x10B0A4 >> 2]; p(); if (I[0x10B0A4 >> 2] !== last) gl.readPixels(0, 0, 1080, 1920, gl.RGBA, gl.UNSIGNED_BYTE, glass); }; r(); }, 1); setTimeout(r, 5000); })');
      const state = () => js('[0, 9, 10, 11, 12].map(i => I[(0x3F00000 >> 2) + i])');
      const check = async (name, good = () => true) => {
        await sleep(150); for (let last = -1, same = 0, end = Date.now() + 20000; same < 20 && Date.now() < end; await sleep(20)) { const n = (await state())[0]; same = n && n === last && !await js('I[0x3F00038 >> 2]') ? same + 1 : 0; last = n; }
        const [n, y, zoom, high, x] = await state();
        const [wrong, most, ink, green] = await js('(() => { let wrong = 0, most = 0, ink = 0, green = 0, near = 0; for (let i = 0; i < 1080 * 1920; i++) { const a = 0xA800000 + i * 4, b = ((1919 - (i / 1080 | 0)) * 1080 + i % 1080) * 4; let d = 0; for (let k = 0; k < 3; k++) d = Math.max(d, Math.abs(U[a + k] - glass[b + k])); if (d > 1) wrong++; else if (d) near++; if (d > most) most = d; if (U[a] < 128) ink++; if (U[a] === 0 && U[a + 1] === 200 && !U[a + 2]) green++; } return [near > 1500 ? near : wrong, most, ink, green]; /* half transparent letters: WebGL may round the other way */ })()');
        say(n > 0 && !wrong && ink > 5000 && good(y, zoom, high, x), 'view:', name + ', at', x, y, 'of', high, 'zoom', zoom + ':', wrong, 'pixels differ, by', most, 'at most;', ink, 'dark', green, 'green'); return green; };
      say(await check('the start, with the bar', y => y === 0) > 20000, 'view: with its pictures'); await shot('view');
      let was = 0; await keys('down down'); await check('arrow down twice', y => y === 0xF0);
      await keys('space'); await check('a page down by Space', y => y > 1500); was = (await state())[1];
      await fingers([756, 1850]); await fingers([540, 1852]); await check('and by Down in the menu', y => y > was + 1500);
      await keys('end'); await check('the end', (y, z, h) => y > h - 1920); was = (await state())[1];
      await fingers([500, 600], [500, 700], [500, 900], [500, 1000]); await check('pushed up by a finger, gliding on', y => y < was - 350);
      await keys('home'); await check('back to the start', y => y === 0);
      await fingers([400, 500, 600, 900], [350, 400, 650, 1000], [300, 300, 700, 1100]); await check('two fingers apart: larger', (y, z) => z > 3); await shot('view-zoom');
      await keys('g'); await check('the keyboard'); await shot('view-keys'); await keys('esc'); await check('the keyboard is gone');

      await keys('q'); await ready('ends', '4712  ok');
      await forth('browse-gpu 4713 decimal .'); await sleep(1500); await shot('view-gpu'); say(await js('face !== canvas && !!gl.readPixels'), 'view: BROWSE-GPU itself is on the glass'); say(await js('!turned'), 'view: and upright'); await keys('q'); await ready('and ends', '4713  ok');
      await forth('speed 4714 decimal .'); for (const end = Date.now() + 15000; Date.now() < end && !await js('I[0x3F00008 >> 2]'); await sleep(100)); await ready('scrolls', '4714  ok'); const [us, holes, most] = await js('[2, 3, 4].map(i => I[(0x3F00000 >> 2) + i])');
      say(us > 0 && us < 12e6, 'view: scrolls', (300e6 / us).toFixed(1), 'pictures a second of a real page;', holes, 'places without a tile; the slowest tile', most, 'us');
    }
    // fill returns the whole shared-memory view, which Chrome cannot serialize by value.
    await js('void I.fill(0, 0x3F00040 >> 2, 0x3F00058 >> 2)'); await forth((process.env.TODO_ONLY ? 'todo-mode' : 'todo-both') + ' 4715 decimal .');
    const todoState = () => js('Array.from(I.subarray(0x3F00040 >> 2, 0x3F00058 >> 2))');
    const todoLog = () => js('(() => { const n = I[0x3F00040 >> 2], a = I[0x3F00054 >> 2]; return new TextDecoder().decode(U.slice(a, a + Math.min(n, 4096))); })()');
    let todo;
    const awaitTodo = async f => { for (const end = Date.now() + 90000; Date.now() < end; await sleep(100)) { todo = await todoState(); if (todo[0]) return false; if (f(todo)) return true; } return false; };
    const initial = await awaitTodo(([log, left, done, x, y]) => !log && left === 2 && !done && x > 0 && y > 0) && await js('face !== canvas && !!gl?.readPixels');
    say(initial, 'view: TODO list in GPU mode', todo, await todoLog()); await shot('view-todo');
    if (initial) {
      await fingers([todo[3], todo[4]]);
      say(await awaitTodo(([log, left, done]) => !log && left === 1 && done === -1), 'view: tick a TODO box', todo, await todoLog()); await shot('view-todo-done');
    }
    await keys('q'); await ready('TODO ends', '4715  ok'); }); }
  finally { server.kill(); }
}

(async () => {
  const list = process.argv.slice(2).length ? process.argv.slice(2) : ['js', 'arm', 'page'];
  await Promise.all(list.filter(x => CPU[x]).map(keeping));
  if (list.includes('page')) await page();
  if (list.includes('view')) await view();
  process.exitCode = failed;
})().catch(e => { say(false, e.stack); process.exitCode = 1; });
