#!/usr/bin/env node
// Targeted CSS custom property, env(), min()/max()/clamp(), and calc() precedence test,
// reproducing the spelunky2nes.berrry.app portrait touch pad at 360x592 (Nexus 5X viewport).
require('./ends');
const assert = require('assert');
const fs = require('fs');
const { run } = require('./paint.js');
process.chdir(__dirname + '/..');

const DIR = 'build/layout';
fs.mkdirSync(DIR, { recursive: true });
const FILES = ['html', 'letters', 'css', 'rules', 'classes', 'layout', 'grid', 'places'].map(f => `web/${f}.fth`);
const files = cpu => {
  if (cpu === 'js') return FILES;
  fs.writeFileSync(DIR + '/high.fth', 'HEX 2D00000 DP !\n');
  return [DIR + '/high.fth', ...FILES];
};

const packed = pages => Buffer.concat(pages.flatMap(p => {
  const b = Buffer.from(p, 'utf8');
  return [Buffer.from(new Uint32Array([b.length]).buffer), b, Buffer.alloc(-b.length & 3)];
}));

// Exact touch-control CSS and HTML structure from spelunky2nes.berrry.app
const SPELUNKY_CSS = `
:root { --night: #140c08; --umber: #21140d; --chalk: #f6ead0; --ink: #24140a; --lamp: #ffb52e; }
* { box-sizing: border-box; }
body { margin: 0; background: var(--umber); color: var(--chalk); }
button { display: inline-flex; align-items: center; justify-content: center; min-height: 46px; padding: 0 18px 2px; border: 0; }
#stage { position: relative; display: grid; grid-template-columns: minmax(0, 1fr); justify-items: center; background: var(--umber); }
#room { position: relative; width: 100%; display: flex; align-items: center; justify-content: center; }
#tv { position: relative; line-height: 0; background: #000; }
#pad, #menu-open, #hint, #back, #large { display: none; }
@media (pointer: coarse) {
  #pad { --rim: 5px; }
  .ring { position: absolute; inset: calc(-1 * var(--rim)); border-radius: 50%; }
  #dpad { position: relative; border-radius: 50%; }
  #dpad .ring { inset: 0; margin: calc(-1 * var(--rim)); border: var(--rim) solid #0000; }
  #dpad button { position: absolute; min-height: 0; padding: 0; width: 33.4%; height: 33.4%; border-radius: 6px; }
  #up { left: 33.3%; top: 3%; } #down { left: 33.3%; bottom: 3%; } #left { left: 3%; top: 33.3%; } #right { right: 3%; top: 33.3%; }
  #cross { --x: 0; --y: 0; --in: 0; position: absolute; inset: 0; }
  #cross::before { content: ""; position: absolute; inset: calc(-1 * var(--rim)); opacity: var(--in); }
  #ab { position: relative; }
  #ab button { position: absolute; width: 50%; height: 50%; min-height: 0; padding: 0; border-radius: 50%; }
  #a { right: 0; top: 8%; } #b { left: 0; bottom: 8%; }
  .cap { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; }
  #ss button { position: relative; border-radius: 22px; padding: 0; font-size: 18px; }
  #stage {
    --left: max(var(--edge-gap), env(safe-area-inset-left));
    --right: max(var(--edge-gap), env(safe-area-inset-right));
    --foot: env(safe-area-inset-bottom);
    padding-top: env(safe-area-inset-top); min-height: 100vh; min-height: 100svh; align-content: start;
  }
  #room { order: 1; align-items: flex-start; }
  #dock { padding: 0; }
  .tool { flex: none; display: inline-flex; align-items: center; justify-content: center; gap: 10px; min-height: 46px; padding: 0 18px 2px; font-size: 20px; white-space: nowrap; }
  .tool i { width: 34px; height: 18px; }
  #dock > button { min-width: 44px; min-height: 44px; padding: 0 10px 2px; font-size: 18px; white-space: normal; }
  #dock #full { margin-left: auto; }
  #pad { position: relative; display: grid; grid-template: minmax(2px, var(--above)) auto 12px auto minmax(2px, var(--below)) / auto auto;
    justify-content: space-between; width: 100%; padding: 0 var(--right) var(--foot) var(--left); }
  #ss { display: contents; }
  #dpad { grid-area: 4 / 1; align-self: center; width: var(--cross); height: var(--cross); }
  #ab { grid-area: 4 / 2; align-self: center; justify-self: end; width: var(--ab); height: var(--ab); }
  #select { grid-area: 2 / 1; justify-self: start; min-width: 92px; min-height: 48px; }
  #pad #start { grid-area: 2 / 2; justify-self: end; margin-right: calc(var(--ab) - 76px); min-width: 76px; min-height: 44px; align-self: start; font-size: 16px; }
  #dpad::before, #ab::before, #select::before { content: ""; position: absolute; }
  #dpad::before { inset: -5px -12px -30px calc(-1 * var(--left)); }
  #ab::before { inset: -5px calc(-1 * var(--right)) -30px -12px; }
}
@media (pointer: coarse) and (orientation: portrait) {
  #stage {
    --edge-gap: clamp(10px, 4vw, 28px);
    --cross: clamp(132px, min(43vw, var(--rest) - var(--foot) - 66px), 188px);
    --ab: clamp(132px, min(40vw, var(--rest) - var(--foot) - 66px), 176px);
    --above: 1.4fr; --below: 1fr;
    --bar: 52px;
    --rest: calc(100svh - 87.5vw - env(safe-area-inset-top) - var(--bar));
  }
  #room { height: auto; min-height: 0; aspect-ratio: 8 / 7; }
  #dock { order: 2; display: flex; flex-wrap: nowrap; align-items: center; gap: 8px; min-height: 52px; padding: 0 10px; width: 100%; }
  #dock > button { padding-inline: clamp(10px, (100vw - 243px) / 6, 20px); }
  #pad { order: 3; z-index: 1; height: max(var(--rest), var(--cross) + 64px + var(--foot)); margin-top: min(0px, var(--rest) - var(--cross) - 64px - var(--foot)); }
  #stage.short { --bar: 0px; }
  .short #pad { order: 2; } .short #dock { order: 3; }
}
`;

const spelunkyPage = (stageClass = '') => `<!doctype html><style>${SPELUNKY_CSS}</style>
<main id="stage"${stageClass ? ` class="${stageClass}"` : ''}>
  <div id="room"><div id="tv"><canvas id="screen" width="256" height="240"></canvas></div></div>
  <div id="pad">
    <div id="dpad">
      <button id="up"></button><button id="left"></button><button id="right"></button><button id="down"></button>
      <span id="cross"><i id="dring" class="ring"></i></span>
    </div>
    <div id="ab">
      <button id="b"><span class="cap">B</span></button>
      <button id="a"><span class="cap">A</span></button>
    </div>
    <div id="ss">
      <button id="select"><span class="cap">Select</span></button>
      <button id="start"><span class="cap">Start</span></button>
    </div>
  </div>
  <div id="dock">
    <button id="reset">Reset</button>
    <button id="full">Full screen</button>
    <label class="tool">TV filter<i></i></label>
  </div>
</main>`;

// Build a >1000-byte inline SVG data URL (like Spelunky 2 NES's D-pad cross SVG)
const LONG_SVG_URL = `data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'%3E${Array.from({ length: 24 }, (_, i) => `%3Cpath d='M${i} 0L${i + 10} 50L${i} 100Z' fill='%23231c17'/%3E`).join('')}%3C/svg%3E`;
assert(LONG_SVG_URL.length > 1000, 'test SVG URL should exceed 1000 bytes');

// Unit tests for env(), min(), max(), clamp(), calc() precedence, scoped vars, inheritance, !important, inline style, SHARES cache,
// aspect-ratio, display: contents, and long SVG data URLs
const UNIT_PAGE = `<!doctype html><style>
* { box-sizing: border-box; margin: 0; }
.case { display: block; height: 10px; }
#env-safe { width: env(safe-area-inset-left); padding-left: env(safe-area-inset-bottom, 20px); }
#env-fb { width: env(unknown-inset, 24px); }
#env-max { width: max(14px, env(safe-area-inset-left)); }
#min-a { width: min(43vw, 100px); }
#min-b { width: min(43vw, 200px); }
#max-a { width: max(10px, 4vw, 5px); }
#clamp-lo { width: clamp(132px, 100px, 188px); }
#clamp-mid { width: clamp(132px, 155px, 188px); }
#clamp-hi { width: clamp(132px, 250px, 188px); }
#clamp-inv { width: clamp(200px, 150px, 100px); }
#calc-prec { width: calc(100px - 10px * 2); }
#calc-svh { width: calc(100svh - 87.5vw - 52px); }
#pct-host { width: 200px; }
#min-pct { width: min(100%, 560px); }
#clamp-pct { width: clamp(10px, 50%, 200px); }
#fwd { --a: calc(var(--b) + 10px); --b: 30px; width: var(--a); }
.scope { --w: 40px; }
.scope.alt { --w: 80px; }
.scope.imp { --w: 70px !important; }
.scope.imp { --w: 25px; }
.inner { display: block; width: var(--w); height: 10px; }
.card { --cw: 60px; }
.card-kid { display: block; width: var(--cw); height: 10px; }
#pseudo-host { --pw: 48px; position: relative; width: 100px; height: 20px; }
#pseudo-host::before { content: "x"; display: block; width: var(--pw); height: 10px; }
#ar-wh { display: block; width: 100%; height: auto; aspect-ratio: 8 / 7; }
#ar-hw { display: block; width: auto; height: 50px; aspect-ratio: 2; }
#ar-cb { display: block; box-sizing: content-box; width: 100px; padding: 10px; aspect-ratio: 4 / 3; }
#ar-clamp { display: block; width: 100px; max-height: 60px; aspect-ratio: 1 / 1; }
#ar-min { display: block; width: 100px; min-height: 120px; aspect-ratio: 2 / 1; }
#dc-wrap { display: contents; }
#dc-inner { display: contents; }
#dc-a { display: block; width: 60px; height: 20px; }
#dc-b { display: block; width: 80px; height: 20px; }
#dock3 { display: flex; flex-wrap: nowrap; gap: 8px; padding: 0 10px; width: 360px; }
#dock3 > button { display: inline-flex; align-items: center; justify-content: center; border: 0; min-width: 44px; min-height: 44px; padding: 0 20px 2px; font-size: 18px; white-space: normal; }
#svg-long { display: block; width: 50px; height: 50px; background-image: url("${LONG_SVG_URL}"); }
</style>
<div id="env-safe" class="case"></div>
<div id="env-fb" class="case"></div>
<div id="env-max" class="case"></div>
<div id="min-a" class="case"></div>
<div id="min-b" class="case"></div>
<div id="max-a" class="case"></div>
<div id="clamp-lo" class="case"></div>
<div id="clamp-mid" class="case"></div>
<div id="clamp-hi" class="case"></div>
<div id="clamp-inv" class="case"></div>
<div id="calc-prec" class="case"></div>
<div id="calc-svh" class="case"></div>
<div id="pct-host"><div id="min-pct" class="case"></div><div id="clamp-pct" class="case"></div></div>
<div id="fwd" class="case"></div>
<div class="scope"><div id="s1" class="inner"></div></div>
<div class="scope alt"><div id="s2" class="inner"></div></div>
<div class="scope"><div id="s3" class="inner"></div></div>
<div class="scope" style="--w: 95px"><div id="s4" class="inner"></div></div>
<div class="scope imp"><div id="s5" class="inner"></div></div>
<div class="card"><div id="c1" class="card-kid"></div></div>
<div class="card"><div id="c2" class="card-kid"></div></div>
<div id="pseudo-host"></div>
<div id="ar-wh"></div>
<div id="ar-hw"></div>
<div id="ar-cb"></div>
<div id="ar-clamp"></div>
<div id="ar-min"></div>
<div id="dc-wrap"><div id="dc-inner"><div id="dc-a"></div><div id="dc-b"></div></div></div>
<div id="dock3"><button id="d3-levels">Go to level</button><button id="d3-record">Record</button><button id="d3-full">Full screen</button></div>
<div id="svg-long"></div>`;

const PAGES = [spelunkyPage(), spelunkyPage('short'), UNIT_PAGE];

const FORTH = `
VARIABLE AT  DATA AT !
: PAGE   ( -- a u ) AT @ 4 + AT @ @  DUP 7 + -4 AND AT +! ;
: .REC   ( rec -- )
  DUP KIND-OF 0= IF
    DUP NODE-AT S" id" ATTR-OF IF
      ." B " TYPE SPACE DUP X-OF . DUP Y-OF . DUP W-OF . DUP REC-H .
      DUP NODE-AT STYLE-OF .HIGH + W@ DUP FFFF = IF DROP -1 ELSE 4000 - THEN . CR
    THEN
  THEN DROP ;
: .BEFORE-W ( -- )
  #NODES @ FOR #NODES @ R@ -
    DUP NODE 1+ C@ 40 = IF
      DUP STYLE-OF .WIDE + W@ 4000 - ." PSEUDO-W " . CR
    THEN DROP NEXT ;
: .IMG-LENS ( -- )
  #NODES @ FOR #NODES @ R@ -
    DUP TAG-OF 3 > IF
      DUP S" id" ATTR-OF IF
        ROT DUP STYLE-OF .IMAGE + W@ ?DUP IF
          LONG DUP @ 2 = IF 8 + @ ." IMG " >R >R TYPE R> R> SPACE . CR ELSE DROP NIP NIP THEN
        ELSE DROP 2DROP THEN
      ELSE DROP THEN
    ELSE DROP THEN NEXT ;
VARIABLE BL-A  VARIABLE BL-B
: .BTN-LINES ( -- )
  BOXES @ BEGIN DUP CHUNKS @ < WHILE
    DUP KIND-OF 0= IF
      DUP NODE-AT S" id" ATTR-OF IF
        2DUP S" reset" IS? >R 2DUP S" d3-record" IS? R> OR IF
          ." LINES " TYPE SPACE
          DUP NODE-AT DUP BL-A ! NEXT-OF BL-B !  0 BOXES @ BEGIN DUP CHUNKS @ < WHILE
            DUP KIND-OF 1 = OVER END-OF AND IF
              DUP NODE-AT BL-A @ BL-B @ WITHIN IF SWAP 1+ SWAP THEN
            THEN 14 + REPEAT DROP . CR
        ELSE 2DROP THEN
      THEN
    THEN 14 + REPEAT DROP ;
: SHOW-ALL ( w h zoom -- )
  ZOOM !  WINDOW-SHAPE 4 + !  WINDOW-SHAPE !
  168 LAYOUT  DECIMAL  -1 LAST-NODE ! ['] .REC FOR-BOXES  .BEFORE-W  .IMG-LENS  .BTN-LINES  HEX ;
." #GO" CR
PAGE PARSE
." ==P1==" CR  168 250 1 SHOW-ALL
." ==P1Z3==" CR  438 6F0 3 SHOW-ALL
PAGE PARSE
." ==P2==" CR  168 1F4 1 SHOW-ALL
PAGE PARSE
." ==UNIT==" CR  168 250 1 SHOW-ALL
." #END" CR BYE
`;

function parseSections(out) {
  const body = out.split('#GO\n')[1]?.split('#END')[0];
  assert(body, 'Forth did not complete:\n' + out.slice(-500));
  const sections = {};
  let cur = null;
  for (const line of body.trim().split('\n')) {
    const m = line.match(/^==(.+)==$/);
    if (m) { cur = sections[m[1]] = { boxes: {}, pseudoW: [], imgs: {}, lines: {} }; continue; }
    if (!cur) continue;
    const p = line.trim().split(/\s+/);
    if (p[0] === 'B') cur.boxes[p[1]] = p.slice(2).map(Number);
    else if (p[0] === 'PSEUDO-W') cur.pseudoW.push(Number(p[1]));
    else if (p[0] === 'IMG') cur.imgs[p[1]] = Number(p[2]);
    else if (p[0] === 'LINES') cur.lines[p[1]] = Number(p[2]);
  }
  return sections;
}

const near = (actual, expected, tol = 1, label = '') => {
  assert(Math.abs(actual - expected) <= tol, `${label}: got ${actual}, expected ${expected} (±${tol})`);
};

async function main() {
  const cpus = process.argv.slice(2).length ? process.argv.slice(2) : ['js', 'arm'];
  const outs = await Promise.all(cpus.map(cpu => run(cpu, 'css-touch-pad', files(cpu), FORTH, packed(PAGES))));
  for (let i = 0; i < cpus.length; i++) {
    const cpu = cpus[i];
    const sec = parseSections(outs[i]);

    // 1. Spelunky2nes portrait 360x592 at ZOOM=1
    const p1 = sec.P1.boxes;
    assert(p1.room, `${cpu} P1 missing #room`);
    assert(p1.pad, `${cpu} P1 missing #pad`);
    assert(p1.dpad, `${cpu} P1 missing #dpad`);
    assert(p1.ab, `${cpu} P1 missing #ab`);
    assert(p1.select, `${cpu} P1 missing #select`);
    assert(p1.start, `${cpu} P1 missing #start`);
    assert(p1.reset, `${cpu} P1 missing #reset`);
    assert(!p1.ss, `${cpu} P1 #ss (display: contents) must not emit its own box: ${p1.ss}`);
    // #room aspect-ratio: 8 / 7 -> 360x315
    near(p1.room[2], 360, 1, `${cpu} P1 #room width`);
    near(p1.room[3], 315, 1, `${cpu} P1 #room height (aspect-ratio: 8 / 7)`);
    // #reset inside #dock fits "Reset" on 1 single line (not crushed to 44px / 3 lines)
    assert(p1.reset[2] >= 75, `${cpu} P1 #reset crushed: width=${p1.reset[2]}`);
    near(p1.reset[3], 44, 4, `${cpu} P1 #reset height (1 line)`);
    assert.strictEqual(sec.P1.lines.reset, 1, `${cpu} P1 #reset text line count=${sec.P1.lines.reset}`);
    // #select and #start sit on the SAME row, with #start to the RIGHT of #select (above #ab)
    near(p1.select[1], p1.start[1], 2, `${cpu} P1 #select and #start same row y`);
    assert(p1.start[0] > p1.select[0] + p1.select[2], `${cpu} P1 #start (${p1.start}) must be right of #select (${p1.select})`);
    near(p1.start[0], p1.ab[0], 2, `${cpu} P1 #start aligned above #ab`);
    // --rest = 592 - 315 - 52 = 225, --cross = clamp(132, min(154.8, 159), 188) = 155, --ab = clamp(132, min(144, 159), 176) = 144
    near(p1.pad[2], 360, 1, `${cpu} P1 #pad width`);
    near(p1.pad[4], 225, 2, `${cpu} P1 #pad CSS height`);
    near(p1.pad[3], 225, 2, `${cpu} P1 #pad laid-out height`);
    near(p1.pad[1], p1.room[3] + p1.dock[3], 2, `${cpu} P1 #pad y (room + dock)`);
    near(p1.dpad[2], 155, 2, `${cpu} P1 #dpad width`);
    near(p1.dpad[3], 155, 2, `${cpu} P1 #dpad height`);
    near(p1.ab[2], 144, 2, `${cpu} P1 #ab width`);
    near(p1.ab[3], 144, 2, `${cpu} P1 #ab height`);
    // #dpad on left, #ab on right, non-overlapping, inside 360px viewport and inside #pad vertically
    assert(p1.dpad[0] >= 12 && p1.dpad[0] <= 18, `${cpu} P1 #dpad x=${p1.dpad[0]}`);
    assert(p1.dpad[0] + p1.dpad[2] < p1.ab[0], `${cpu} P1 #dpad overlaps #ab: ${p1.dpad} vs ${p1.ab}`);
    assert(p1.ab[0] + p1.ab[2] <= 360, `${cpu} P1 #ab overflows viewport: ${p1.ab}`);
    assert(p1.dpad[1] + p1.dpad[3] <= p1.pad[1] + p1.pad[3], `${cpu} P1 #dpad overflows #pad bottom: ${p1.dpad} vs ${p1.pad}`);
    assert(p1.ab[1] + p1.ab[3] <= p1.pad[1] + p1.pad[3], `${cpu} P1 #ab overflows #pad bottom: ${p1.ab} vs ${p1.pad}`);
    // #a and #b inside #ab (50% of 144 = 72)
    near(p1.a[2], 72, 2, `${cpu} P1 #a width`);
    near(p1.a[3], 72, 2, `${cpu} P1 #a height`);
    near(p1.b[2], 72, 2, `${cpu} P1 #b width`);
    near(p1.b[3], 72, 2, `${cpu} P1 #b height`);
    // #up/#down/#left/#right inside #dpad (33.4% of 155 = 52)
    near(p1.up[2], 52, 2, `${cpu} P1 #up width`);
    near(p1.up[3], 52, 2, `${cpu} P1 #up height`);
    // #cross fills #dpad, #dring expands by --rim (5px) on all sides -> 155 + 10 = 165
    near(p1.cross[2], 155, 2, `${cpu} P1 #cross width`);
    near(p1.cross[3], 155, 2, `${cpu} P1 #cross height`);
    near(p1.dring[2], 165, 2, `${cpu} P1 #dring width (inherited --rim: 5px)`);
    near(p1.dring[3], 165, 2, `${cpu} P1 #dring height (inherited --rim: 5px)`);

    // 2. Spelunky2nes portrait 1080x1776 at ZOOM=3 (real Nexus 5X scale!)
    const p1z = sec.P1Z3.boxes;
    near(p1z.room[2], 360 * 3, 2, `${cpu} P1Z3 #room width`);
    near(p1z.room[3], 315 * 3, 2, `${cpu} P1Z3 #room height`);
    near(p1z.dpad[2], 155 * 3, 4, `${cpu} P1Z3 #dpad width`);
    near(p1z.dpad[3], 155 * 3, 4, `${cpu} P1Z3 #dpad height`);
    near(p1z.ab[2], 144 * 3, 4, `${cpu} P1Z3 #ab width`);
    near(p1z.ab[3], 144 * 3, 4, `${cpu} P1Z3 #ab height`);
    near(p1z.pad[4], 225 * 3, 4, `${cpu} P1Z3 #pad CSS height`);
    near(p1z.select[1], p1z.start[1], 4, `${cpu} P1Z3 #select and #start same row y`);
    assert(p1z.start[0] > p1z.select[0] + p1z.select[2], `${cpu} P1Z3 #start right of #select`);
    assert.strictEqual(sec.P1Z3.lines.reset, 1, `${cpu} P1Z3 #reset text line count=${sec.P1Z3.lines.reset}`);

    // 3. Spelunky2nes with #stage.short at 360x500 (--bar: 0px -> --rest: 185px -> --cross: 132px, #pad CSS height: 196px, margin-top: -11px -> y=304)
    const p2 = sec.P2.boxes;
    near(p2.dpad[2], 132, 2, `${cpu} P2 .short #dpad width`);
    near(p2.dpad[3], 132, 2, `${cpu} P2 .short #dpad height`);
    near(p2.ab[2], 132, 2, `${cpu} P2 .short #ab width`);
    near(p2.ab[3], 132, 2, `${cpu} P2 .short #ab height`);
    near(p2.pad[4], 196, 2, `${cpu} P2 .short #pad CSS height`);
    near(p2.pad[1], 304, 2, `${cpu} P2 .short #pad y (315 - 11 margin-top)`);

    // 4. Unit checks for env(), min(), max(), clamp(), calc(), scoped vars, cache isolation, ::before
    const u = sec.UNIT.boxes;
    near(u['env-safe'][2], 0, 0, `${cpu} env(safe-area-inset-*)`);
    near(u['env-fb'][2], 24, 0, `${cpu} env(unknown, 24px)`);
    near(u['env-max'][2], 14, 0, `${cpu} max(14px, env(...))`);
    near(u['min-a'][2], 100, 1, `${cpu} min(43vw, 100px)`);
    near(u['min-b'][2], 155, 1, `${cpu} min(43vw, 200px)`);
    near(u['max-a'][2], 14, 1, `${cpu} max(10px, 4vw, 5px)`);
    near(u['clamp-lo'][2], 132, 1, `${cpu} clamp lower bound`);
    near(u['clamp-mid'][2], 155, 1, `${cpu} clamp middle`);
    near(u['clamp-hi'][2], 188, 1, `${cpu} clamp upper bound`);
    near(u['clamp-inv'][2], 200, 1, `${cpu} clamp lo > hi`);
    near(u['calc-prec'][2], 80, 0, `${cpu} calc(100px - 10px * 2)`);
    near(u['calc-svh'][2], 225, 1, `${cpu} calc(100svh - 87.5vw - 52px)`);
    near(u['min-pct'][2], 200, 1, `${cpu} min(100%, 560px) fallback`);
    near(u['clamp-pct'][2], 100, 1, `${cpu} clamp(10px, 50%, 200px) fallback`);
    near(u['fwd'][2], 40, 0, `${cpu} forward custom property ref`);
    near(u['s1'][2], 40, 0, `${cpu} scoped var base`);
    near(u['s2'][2], 80, 0, `${cpu} scoped var .alt override`);
    near(u['s3'][2], 40, 0, `${cpu} scoped var sibling isolation`);
    near(u['s4'][2], 95, 0, `${cpu} inline style custom property override`);
    near(u['s5'][2], 70, 0, `${cpu} !important custom property override`);
    near(u['c1'][2], 60, 0, `${cpu} identical card 1 var inheritance`);
    near(u['c2'][2], 60, 0, `${cpu} identical card 2 var inheritance`);
    assert(sec.UNIT.pseudoW.includes(48), `${cpu} ::before inherited --pw: got ${sec.UNIT.pseudoW}`);
    // aspect-ratio checks
    near(u['ar-wh'][2], 360, 1, `${cpu} aspect-ratio 8/7 width`);
    near(u['ar-wh'][3], 315, 1, `${cpu} aspect-ratio 8/7 height`);
    near(u['ar-hw'][2], 100, 1, `${cpu} aspect-ratio 2 from fixed height`);
    near(u['ar-hw'][3], 50, 1, `${cpu} aspect-ratio 2 height`);
    near(u['ar-cb'][2], 120, 1, `${cpu} aspect-ratio content-box width`);
    near(u['ar-cb'][3], 95, 1, `${cpu} aspect-ratio content-box height (100*3/4 + 20)`);
    near(u['ar-clamp'][3], 60, 1, `${cpu} aspect-ratio clamped by max-height`);
    near(u['ar-min'][3], 120, 1, `${cpu} aspect-ratio clamped by min-height`);
    // nested display: contents in block flow
    assert(!u['dc-wrap'] && !u['dc-inner'], `${cpu} nested display: contents must not emit boxes`);
    near(u['dc-a'][2], 60, 0, `${cpu} display: contents child a width`);
    near(u['dc-b'][2], 80, 0, `${cpu} display: contents child b width`);
    near(u['dc-b'][1] - u['dc-a'][1], 20, 0, `${cpu} display: contents children stack normally`);
    // 3-button single-row dock: single-word Record stays on 1 line without shrinking below word width
    near(u['d3-levels'][1], u['d3-record'][1], 2, `${cpu} dock3 levels and record on same row`);
    near(u['d3-record'][1], u['d3-full'][1], 2, `${cpu} dock3 record and full on same row`);
    assert.strictEqual(sec.UNIT.lines['d3-record'], 1, `${cpu} dock3 Record 1 line`);
    // >1000-byte inline SVG data URL stored in .IMAGE without being dropped
    assert.strictEqual(sec.UNIT.imgs['svg-long'], LONG_SVG_URL.length, `${cpu} long SVG URL length stored in .IMAGE`);

    console.log(`ok   ${cpu}: spelunky2nes portrait touch pad (#room ${p1.room[2]}x${p1.room[3]}, #dpad ${p1.dpad[2]}x${p1.dpad[3]}, #ab ${p1.ab[2]}x${p1.ab[3]}, #pad ${p1.pad[2]}x${p1.pad[3]}, #reset ${p1.reset[2]}x${p1.reset[3]}) + all CSS checks`);
  }
}

main().catch(e => { console.error(e); process.exit(1); });
