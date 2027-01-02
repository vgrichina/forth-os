#!/usr/bin/env node
// Regression tests for:
//   1. svg.fth + pictures.fth DATA-PICTURE decoding of percent-encoded Spelunky 2 NES
//      D-pad cross SVGs (#cross .face and .over #cross .face), plus non-self-closing
//      gradient-filled paths (S-LONE preservation).
//   2. paint.fth rounded-corner clipping: MIXED? for radii with (r & corners) == 0
//      (e.g. border-radius: 50% on 192x192 -> r=96=0x60) and ONLY-IN for radius > 0x40.
//   3. End-to-end isolated browser box delivery (pictures.fth IMAGE-KEY -> boxview.fth
//      SEND-IMAGES -> P-IMAGES/P-BITMAPS -> boximage.fth BOX-IMAGE-KEY / 'OWN-SIZE / 'PIXELS)
//      for CSS background-image (element + ::before) and <img> with zero host pointer leaks.
require('./ends');
const fs = require('fs'), { spawn } = require('child_process');
const macOS = require('../mac/build');
const { run, DIR } = require('./paint.js');
const { font } = require('./layout.js');
process.chdir(__dirname + '/..');

let failed = 0, passed = 0;
const say = (ok, ...w) => {
  if (ok) passed++; else failed++;
  console.log(ok ? 'ok  ' : 'FAIL', ...w);
};
const hex = n => '0' + (n >>> 0).toString(16).toUpperCase();
const sleep = ms => new Promise(r => setTimeout(r, ms));

// Exact #cross .face SVG from https://spelunky2nes.berrry.app/ (3116 bytes)
const CROSS_FACE_SVG = `<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><linearGradient id='f' x2='0' y2='1'><stop stop-color='#50463f'/><stop offset='.5' stop-color='#3a322d'/><stop offset='1' stop-color='#2a2320'/></linearGradient><linearGradient id='b' x2='0' y2='1'><stop stop-color='#f0d695'/><stop offset='.5' stop-color='#b8924e'/><stop offset='1' stop-color='#7d5c2a'/></linearGradient><path fill='#130e0c' d='M39.3 3H60.7Q66.7 3 66.7 9V30.3Q66.7 33.3 69.7 33.3H91Q97 33.3 97 39.3V60.7Q97 66.7 91 66.7H69.7Q66.7 66.7 66.7 69.7V91Q66.7 97 60.7 97H39.3Q33.3 97 33.3 91V69.7Q33.3 66.7 30.3 66.7H9Q3 66.7 3 60.7V39.3Q3 33.3 9 33.3H30.3Q33.3 33.3 33.3 30.3V9Q33.3 3 39.3 3Z'/><path fill='#8d7d70' d='M39.5 3.5H60.5Q66.2 3.5 66.2 9.3V30.8Q66.2 33.8 69.2 33.8H90.8Q96.5 33.8 96.5 39.5V60.5Q96.5 66.2 90.8 66.2H69.2Q66.2 66.2 66.2 69.2V90.8Q66.2 96.5 60.5 96.5H39.5Q33.8 96.5 33.8 90.8V69.2Q33.8 66.2 30.8 66.2H9.3Q3.5 66.2 3.5 60.5V39.5Q3.5 33.8 9.3 33.8H30.8Q33.8 33.8 33.8 30.8V9.3Q33.8 3.5 39.5 3.5Z'/><path fill='url(#f)' transform='translate(0 .9)' d='M39.9 4.1H60.2Q65.6 4.1 65.6 9.6V31.4Q65.6 34.4 68.6 34.4H90.5Q95.9 34.4 95.9 39.9V60.2Q95.9 65.6 90.5 65.6H68.6Q65.6 65.6 65.6 68.6V90.5Q65.6 95.9 60.2 95.9H39.9Q34.4 95.9 34.4 90.5V68.6Q34.4 65.6 31.4 65.6H9.6Q4.1 65.6 4.1 60.2V39.9Q4.1 34.4 9.6 34.4H31.4Q34.4 34.4 34.4 31.4V9.6Q34.4 4.1 39.9 4.1Z'/><circle cx='50' cy='50.8' r='11.2' fill='#6b5e54'/><circle cx='50' cy='50' r='11' fill='#0d0907'/><circle cx='50' cy='50' r='9.400' fill='url(#b)'/><circle cx='50' cy='50' r='7.600' fill='none' stroke='#5a3c17' stroke-width='.7'/><path fill='#f7e2aa' transform='translate(0 .6)' d='M50 43.4L51.4 48.6L56.6 50L51.4 51.4L50 56.6L48.6 51.4L43.4 50L48.6 48.6Z'/><path fill='#3b260d' d='M50 43.4L51.4 48.6L56.6 50L51.4 51.4L50 56.6L48.6 51.4L43.4 50L48.6 48.6Z'/><g stroke-width='1.200' stroke-linecap='round' fill='none'><path stroke='#6f6054' transform='translate(0 .9)' d='M41.4 30.8A21 21 0 0 1 58.6 30.8M69.2 41.4A21 21 0 0 1 69.2 58.6M58.6 69.2A21 21 0 0 1 41.4 69.2M30.8 58.6A21 21 0 0 1 30.8 41.4M39.8 27.2A25 25 0 0 1 60.2 27.2M72.8 39.8A25 25 0 0 1 72.8 60.2M60.2 72.8A25 25 0 0 1 39.8 72.8M27.2 60.2A25 25 0 0 1 27.2 39.8'/><path stroke='#14100d' d='M41.4 30.8A21 21 0 0 1 58.6 30.8M69.2 41.4A21 21 0 0 1 69.2 58.6M58.6 69.2A21 21 0 0 1 41.4 69.2M30.8 58.6A21 21 0 0 1 30.8 41.4M39.8 27.2A25 25 0 0 1 60.2 27.2M72.8 39.8A25 25 0 0 1 72.8 60.2M60.2 72.8A25 25 0 0 1 39.8 72.8M27.2 60.2A25 25 0 0 1 27.2 39.8'/></g><path fill='#110c0a' transform='translate(0 -.9)' d='M50 9L56.5 18.500H43.500ZM50 91L43.500 81.500H56.500ZM9 50L18.500 43.500V56.500ZM91 50L81.500 56.500V43.500Z'/><path fill='#7d6e61' transform='translate(0 .8)' d='M50 9L56.5 18.500H43.500ZM50 91L43.500 81.500H56.500ZM9 50L18.500 43.500V56.500ZM91 50L81.500 56.500V43.500Z'/><path fill='#ead6ab' d='M50 9L56.5 18.500H43.500ZM50 91L43.500 81.500H56.500ZM9 50L18.500 43.500V56.500ZM91 50L81.500 56.500V43.500Z'/></svg>`;

// Exact .over #cross .face SVG from https://spelunky2nes.berrry.app/ (633 bytes)
const CROSS_OVER_SVG = `<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><path fill='#1c130d' fill-opacity='.5' stroke='#e9d3a4' stroke-opacity='.6' d='M39.5 3.5H60.5Q66.2 3.5 66.2 9.3V30.8Q66.2 33.8 69.2 33.8H90.8Q96.5 33.8 96.5 39.5V60.5Q96.5 66.2 90.8 66.2H69.2Q66.2 66.2 66.2 69.2V90.8Q66.2 96.5 60.5 96.5H39.5Q33.8 96.5 33.8 90.8V69.2Q33.8 66.2 30.8 66.2H9.3Q3.5 66.2 3.5 60.5V39.5Q3.5 33.8 9.3 33.8H30.8Q33.8 33.8 33.8 30.8V9.3Q33.8 3.5 39.5 3.5Z'/><path fill='#fff0cc' d='M50 9L56.5 18.500H43.500ZM50 91L43.500 81.500H56.500ZM9 50L18.500 43.500V56.500ZM91 50L81.500 56.500V43.500Z'/></svg>`;

// Non-self-closing <path fill="url(#g)">...</path> whose gradient stop IS self-closing
const GRAD_OPEN_SVG = `<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'><linearGradient id='g'><stop stop-color='#2060a0'/></linearGradient><g fill='#c04020'><path fill='url(#g)' d='M0 0H10V20H0Z'></path><rect x='10' y='0' width='10' height='20'/></g></svg>`;

const encDataSvg = svg => 'data:image/svg+xml,' + svg.replace(/%/g, '%25').replace(/</g, '%3C').replace(/>/g, '%3E').replace(/#/g, '%23');

// Compact D-pad cross + 4 directional arrows SVG (< 512 bytes for current css.fth URL-OF)
const COMPACT_CROSS_URL = encDataSvg(
  `<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><path fill='#403630' d='M35 4H65V35H96V65H65V96H35V65H4V35H35Z'/><path fill='#ead6ab' d='M50 9L58 20H42ZM50 91L42 80H58ZM9 50L20 42V58ZM91 50L80 58V42Z'/></svg>`
);
const BADGE_URL = encDataSvg(
  `<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'><rect width='20' height='20' fill='#20a050'/></svg>`
);
const IMG_URL = encDataSvg(
  `<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'><rect width='20' height='20' fill='#3050d0'/></svg>`
);

async function runHostSvgAndPaintTests() {
  const blobs = [];
  const entries = {};
  let offset = 0;
  const pack = (name, str) => {
    const b = Buffer.from(str, 'utf8');
    entries[name] = { off: offset, len: b.length };
    blobs.push(b, Buffer.alloc(-b.length & 3));
    offset += b.length + (-b.length & 3);
  };
  pack('face', encDataSvg(CROSS_FACE_SVG));
  pack('over', encDataSvg(CROSS_OVER_SVG));
  pack('gradopen', encDataSvg(GRAD_OPEN_SVG));
  const HALF_SVG = encDataSvg(`<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 40 40'><rect width='20' height='40' fill='#e02020'/><rect x='20' width='20' height='40' fill='#2040e0'/></svg>`);
  const NOISE_SVG = encDataSvg(`<svg xmlns='http://www.w3.org/2000/svg' width='20' height='20'><filter id='b'><feTurbulence type='fractalNoise' baseFrequency='.5'/></filter><rect width='20' height='20' filter='url(#b)'/></svg>`);
  const LIT_SVG = encDataSvg(`<svg xmlns='http://www.w3.org/2000/svg' width='40' height='40'><filter id='l'><feTurbulence type='turbulence' baseFrequency='.15' numOctaves='2' seed='5'/><feGaussianBlur stdDeviation='.6'/><feDiffuseLighting surfaceScale='3' lighting-color='#80502f'><feDistantLight azimuth='270' elevation='60'/></feDiffuseLighting></filter><rect width='40' height='40' filter='url(#l)'/></svg>`);
  const BRUSH_SVG = encDataSvg(`<svg xmlns='http://www.w3.org/2000/svg' width='40' height='20'><filter id='m'><feTurbulence type='fractalNoise' baseFrequency='.05 .8' numOctaves='2'/><feColorMatrix values='0 0 0 0 .1 0 0 0 0 .08 0 0 0 0 .05 0 0 0 .7 -.27'/></filter><rect width='40' height='20' filter='url(#m)'/></svg>`);
  pack('noise', NOISE_SVG);
  pack('lit', LIT_SVG);
  pack('brush', BRUSH_SVG);
  pack('roundhtml', `<!doctype html><style>
    body{margin:0;background:#102030}
    .btn{width:192px;height:192px;border-radius:50%;background:linear-gradient(#ecd9b0,#b99b66)}
    .sm{width:32px;height:32px;border-radius:50%;background:linear-gradient(#e04040,#801010)}
    .ring{box-sizing:border-box;width:80px;height:80px;border:10px solid #0000;border-radius:50%;background:linear-gradient(#1a130e,#3d3128) padding-box,linear-gradient(#fff3c8,#a98547) border-box;box-shadow:0 4px 8px #000c}
    .riv{width:120px;height:30px;background:radial-gradient(circle at 5px calc(50% - .5px),#fff0c4 0 2px,#0000 3px),radial-gradient(circle at calc(100% - 5px) calc(50% - .5px),#fff0c4 0 2px,#0000 3px),linear-gradient(#402010,#201008)}
    .dash{box-sizing:border-box;width:80px;height:40px;border:4px dashed #e0c060;border-radius:10px}
    .flip{width:40px;height:40px;background:url("${HALF_SVG}") 0 0 / 40px 40px no-repeat;transform:scaleX(-1)}
    .sized{width:100px;height:40px;background:url("${HALF_SVG}") 0 0 / 30px 30px no-repeat}
  </style><div class="btn"></div><div class="sm"></div><div class="ring"></div><div class="riv"></div><div class="dash"></div><div class="flip"></div><div class="sized"></div>`);

  fs.writeFileSync(DIR + '/bgzip.fth', 'HEX NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;\n');
  fs.writeFileSync(DIR + '/bgnodisk.fth', 'HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;\n: INCLUDED 2DROP ;  VARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : FOUND 2DROP 0 ;  : PARENT ;  : LOOKUP ;  : FETCH ;\n2D00000 DP !\n');

  const forth = `
HEX
3000000 CONSTANT GLASS
: RGBA ( base w x y -- ) ROT * + 4 * + DUP C@ . DUP 1+ C@ . DUP 2 + C@ . 3 + C@ . ;
: TEST-DATA-SVG ( off len size -- )
  LOADER-W !  LOADER-W @ LOADER-H !
  NO-PICTURES S" <!doctype html><body>" PARSE 1 ZOOM ! 168 LAYOUT
  0 ENTRY DUP 40 ERASE DUP MINE ! DROP
  0 PICTURE-USE# !
  SWAP DATA + SWAP DATA-PICTURE
  MINE @ DUP >W0 @ . DUP >H0 @ . DUP >W @ . DUP >H @ . >PIXELS @ DUP 0= 0= . ;
: PIX ( x y -- ) MINE @ >PIXELS @ MINE @ >W @ 2SWAP RGBA ;

DECIMAL ." === FACE ===" CR HEX
${hex(entries.face.off)} ${hex(entries.face.len)} 64 TEST-DATA-SVG DROP CR
DECIMAL
." P10_10 " 10 10 PIX CR
." P50_22 " 50 22 PIX CR
." P50_78 " 50 78 PIX CR
." P54_46 " 54 46 PIX CR
." P54_54 " 54 54 PIX CR
." P50_50 " 50 50 PIX CR
." P50_14 " 50 14 PIX CR
." P50_86 " 50 86 PIX CR
." P14_50 " 14 50 PIX CR
." P86_50 " 86 50 PIX CR

." === OVER ===" CR HEX
${hex(entries.over.off)} ${hex(entries.over.len)} 64 TEST-DATA-SVG DROP CR
DECIMAL
." O10_10 " 10 10 PIX CR
." O50_26 " 50 26 PIX CR
." O50_14 " 50 14 PIX CR
." O50_86 " 50 86 PIX CR
." O14_50 " 14 50 PIX CR
." O86_50 " 86 50 PIX CR

." === GRADOPEN ===" CR HEX
${hex(entries.gradopen.off)} ${hex(entries.gradopen.len)} 14 TEST-DATA-SVG DROP CR
DECIMAL
." G5_10 " 5 10 PIX CR
." G15_10 " 15 10 PIX CR

." === FILTERS ===" CR HEX
${hex(entries.noise.off)} ${hex(entries.noise.len)} 14 TEST-DATA-SVG DROP CR
DECIMAL ." F_NOISE " 10 10 PIX CR HEX
${hex(entries.lit.off)} ${hex(entries.lit.len)} 28 TEST-DATA-SVG DROP CR
DECIMAL
VARIABLE LS-MIN VARIABLE LS-MAX VARIABLE LS-SUM
: LIT-STAT ( -- ) 255 LS-MIN ! 0 LS-MAX ! 0 LS-SUM !  40 40 * FOR
    MINE @ >PIXELS @ R@ 1- 4 * + C@
    DUP LS-SUM +!  DUP LS-MIN @ MIN LS-MIN !  LS-MAX @ MAX LS-MAX !
  NEXT  LS-SUM @ 1600 / . LS-MIN @ . LS-MAX @ . ;
." F_LIT_STAT " LIT-STAT CR ." F_LIT_PX " 20 20 PIX CR HEX
${hex(entries.brush.off)} ${hex(entries.brush.len)} 28 TEST-DATA-SVG DROP CR
DECIMAL
: BRUSH-STAT ( -- ) 0 0  40 20 * FOR
    MINE @ >PIXELS @ R@ 1- 4 * + 3 + C@
    DUP 0= IF DROP SWAP 1+ SWAP ELSE 0 > IF 1+ THEN THEN
  NEXT  SWAP . . ;
." F_BRUSH_STAT " BRUSH-STAT CR

." === MIXED_ROUND ===" CR HEX
DATA ${hex(entries.roundhtml.off)} + ${hex(entries.roundhtml.len)} PARSE 1 ZOOM ! 168 LAYOUT NO-PICTURES PICTURES
: SEE ( x y -- ) >R >R GLASS 4 1 1 R> R> PAINT-TO GLASS COUNT . COUNT . C@ . ;
DECIMAL
." R96_CORNER " 2 2 SEE CR
." R96_CORNER2 " 189 2 SEE CR
." R96_CENTER " 96 96 SEE CR
." R16_CORNER " 1 193 SEE CR
." R16_CENTER " 16 208 SEE CR
\\ .ring at y=224..304 (80x80): top border-box ring (40,228)=gold, center padding-box well (40,264)=dark, outer corner (2,226)=bg (rounded shadow, no square halo!)
." RING_RIM " 40 228 SEE CR
." RING_WELL " 40 264 SEE CR
." RING_OUT " 2 226 SEE CR
\\ .riv at y=304..334 (120x30): left rivet (5,319)=bright, right rivet (115,319)=bright, middle (60,319)=dark wood
." RIV_L " 5 319 SEE CR
." RIV_M " 60 319 SEE CR
." RIV_R " 115 319 SEE CR
\\ .dash at y=334..374 (80x40): top edge at y=336 has dash at x=14 (gold) and gap at x=28 (bg)
." DASH_ON " 14 336 SEE CR
." DASH_OFF " 28 336 SEE CR
\\ .flip at y=374..414 (40x40, scaleX(-1) of left-red/right-blue): left (10,394)=blue, right (30,394)=red
." FLIP_L " 10 394 SEE CR
." FLIP_R " 30 394 SEE CR
\\ .sized at y=414..454 (100x40, 30x30 bg-size): (10,424)=red, (25,424)=blue, (35,424)=bg (not 40px!)
." SZ_IN " 10 424 SEE CR
." SZ_OUT " 35 424 SEE CR

." === LARGE_CLIP ===" CR HEX
CREATE CLIP-LIST 60 ALLOT
3100000 CONSTANT CLIP-BUF
CLIP-LIST 60 ERASE
\\ Record 0: blue background 160x160
1 CLIP-LIST C!  0 CLIP-LIST 4 + !  0 CLIP-LIST 8 + !  A0 CLIP-LIST C + !  A0 CLIP-LIST 10 + !  00102030 CLIP-LIST 14 + !
\\ Record 1: kind 5 ONLY-IN rounded clip r=0x50 (80 > 0x40), all 4 corners (0xF0050)
5 CLIP-LIST 20 + C!  0 CLIP-LIST 24 + !  0 CLIP-LIST 28 + !  A0 CLIP-LIST 2C + !  A0 CLIP-LIST 30 + !  F0050 CLIP-LIST 38 + !  CLIP-BUF CLIP-LIST 3C + !
\\ Record 2: yellow child filling 160x160 inside the circular clip
1 CLIP-LIST 40 + C!  0 CLIP-LIST 44 + !  0 CLIP-LIST 48 + !  A0 CLIP-LIST 4C + !  A0 CLIP-LIST 50 + !  00F0E040 CLIP-LIST 54 + !
\\ Paint directly via OP-DRAW on synthetic list
0 OVER# !  CLIP-LIST OP-LIST !  3 OP-COUNT !
GLASS 280 A0 A0 0 0  AT-Y ! AT-X ! ALL-H ! ALL-W ! BOX-LINE ! TO !  OP-DRAW
DECIMAL
." C_OUT " GLASS 160 4 4 RGBA CR
." C_IN " GLASS 160 80 80 RGBA CR
." === DONE ===" CR
BYE
`;

  const out = await run('arm', 'box-bg-svg',
    [DIR + '/bgnodisk.fth', DIR + '/bgzip.fth',
      ...'gzip url html text letters css rules classes layout grid places get png jpeg gif vp8 webp svg kinds paint paint64 pictures'.split(' ').map(f => `web/${f}.fth`)],
    forth, Buffer.concat(blobs), 90000);

  if (!/=== DONE ===/.test(out)) {
    say(false, 'host SVG/paint script ran to completion', out.slice(-500));
    return;
  }

  const line = tag => out.match(new RegExp(`^${tag} (.+)$`, 'm'))?.[1]?.trim();
  const rgba = tag => (line(tag) || '').split(/\s+/).map(Number);
  const close = (a, b, tol = 4) => a.length >= b.length && b.every((v, i) => Math.abs(a[i] - v) <= tol);

  const faceSection = out.slice(out.indexOf('=== FACE ==='), out.indexOf('=== OVER ==='));
  say(/\b6[45] 6[45] 64 64 -1\b/.test(faceSection), 'DATA-PICTURE decodes 3116B #cross .face SVG to 100x100 pixels', faceSection.split('\n')[1]);
  say(close(rgba('P10_10'), [0, 0, 0, 0], 0), '#cross .face corner (10,10) is transparent', line('P10_10'));
  say(rgba('P50_22')[0] > rgba('P50_78')[0] + 15 && rgba('P50_22')[0] >= 65 && rgba('P50_78')[0] <= 55,
    '#cross .face arm interpolates vertical linearGradient #f top-to-bottom', `${line('P50_22')} -> ${line('P50_78')}`);
  say(rgba('P54_46')[0] > rgba('P54_54')[0] + 35 && rgba('P54_46')[0] >= 180 && rgba('P54_54')[0] <= 170,
    '#cross .face medallion interpolates vertical brass linearGradient #b', `${line('P54_46')} -> ${line('P54_54')}`);
  say(close(rgba('P50_50'), [0x3b, 0x26, 0x0d, 255], 8), '#cross .face center star (50,50) renders dark fill', line('P50_50'));
  const arrowsFace = ['P50_14', 'P50_86', 'P14_50', 'P86_50'].map(t => rgba(t));
  say(arrowsFace.every(p => close(p, [0xea, 0xd6, 0xab, 255], 6)),
    '#cross .face renders all 4 crisp directional arrows', arrowsFace.map(p => p.join(',')).join(' | '));

  const overSection = out.slice(out.indexOf('=== OVER ==='), out.indexOf('=== GRADOPEN ==='));
  say(/\b6[45] 6[45] 64 64 -1\b/.test(overSection), 'DATA-PICTURE decodes 633B .over #cross .face SVG to 100x100 pixels', overSection.split('\n')[1]);
  say(close(rgba('O10_10'), [0, 0, 0, 0], 0), '.over #cross .face corner is transparent', line('O10_10'));
  const overArm = rgba('O50_26');
  say(overArm[3] >= 120 && overArm[3] <= 136 && overArm[0] > 0 && overArm[0] < 32,
    '.over #cross .face arm has translucent fill-opacity=.5', line('O50_26'));
  const arrowsOver = ['O50_14', 'O50_86', 'O14_50', 'O86_50'].map(t => rgba(t));
  say(arrowsOver.every(p => close(p, [0xff, 0xf0, 0xcc, 255], 6)),
    '.over #cross .face renders all 4 opaque cream arrows', arrowsOver.map(p => p.join(',')).join(' | '));

  say(close(rgba('G5_10'), [0x20, 0x60, 0xa0, 255], 3) && close(rgba('G15_10'), [0xc0, 0x40, 0x20, 255], 3),
    'svg.fth preserves S-LONE across non-self-closing gradient <path>...</path>', `${line('G5_10')} | ${line('G15_10')}`);

  const litStat = rgba('F_LIT_STAT'), litPx = rgba('F_LIT_PX'), brushStat = rgba('F_BRUSH_STAT');
  say(close(rgba('F_NOISE'), [0, 0, 0, 0], 0) && litPx[3] === 255 && litPx[0] > litPx[1] && litPx[1] > litPx[2] &&
      litStat[0] >= 50 && litStat[0] <= 125 && litStat[2] - litStat[1] >= 30 &&
      brushStat[0] > 50 && brushStat[1] > 50,
    'svg.fth renders procedural feTurbulence + feDiffuseLighting grain & feColorMatrix brush',
    `noise=${line('F_NOISE')} | lit(avg,min,max)=${line('F_LIT_STAT')} px=${line('F_LIT_PX')} | brush(zero,pos)=${line('F_BRUSH_STAT')}`);

  say(close(rgba('R96_CORNER'), [0x10, 0x20, 0x30], 2) && close(rgba('R96_CORNER2'), [0x10, 0x20, 0x30], 2) && rgba('R96_CENTER')[0] > 180,
    'paint.fth MIXED? rounds 192x192 border-radius:50% (r=96=0x60) gradient corners', `${line('R96_CORNER')} | ${line('R96_CORNER2')} | ${line('R96_CENTER')}`);
  say(close(rgba('R16_CORNER'), [0x10, 0x20, 0x30], 2) && rgba('R16_CENTER')[0] > 140,
    'paint.fth MIXED? rounds 32x32 border-radius:50% (r=16=0x10) gradient corners', `${line('R16_CORNER')} | ${line('R16_CENTER')}`);

  say(rgba('RING_RIM')[0] > 200 && rgba('RING_WELL')[0] < 60 && close(rgba('RING_OUT'), [0x10, 0x20, 0x30], 2),
    'multi-layer padding-box + border-box gradient + rounded box-shadow', `${line('RING_RIM')} | ${line('RING_WELL')} | ${line('RING_OUT')}`);
  say(rgba('RIV_L')[0] > 200 && rgba('RIV_R')[0] > 200 && rgba('RIV_M')[0] < 70,
    'pixel-stop radial-gradient renders both left and right calc(100% - 5px) rivets', `${line('RIV_L')} | ${line('RIV_M')} | ${line('RIV_R')}`);
  say(close(rgba('DASH_ON'), [0xe0, 0xc0, 0x60], 2) && close(rgba('DASH_OFF'), [0x10, 0x20, 0x30], 2),
    'border-style: dashed renders alternating dash and gap segments', `${line('DASH_ON')} | ${line('DASH_OFF')}`);
  say(close(rgba('FLIP_L'), [0x20, 0x40, 0xe0], 4) && close(rgba('FLIP_R'), [0xe0, 0x20, 0x20], 4),
    'transform: scaleX(-1) mirrors background SVG horizontally', `${line('FLIP_L')} | ${line('FLIP_R')}`);
  say(close(rgba('SZ_IN'), [0xe0, 0x20, 0x20], 4) && close(rgba('SZ_OUT'), [0x10, 0x20, 0x30], 2),
    'explicit pixel background-size scales SVG without overflowing', `${line('SZ_IN')} | ${line('SZ_OUT')}`);

  say(close(rgba('C_OUT'), [0x10, 0x20, 0x30, 255], 2) && close(rgba('C_IN'), [0xf0, 0xe0, 0x40, 255], 2),
    'paint.fth ONLY-IN clips circular container with radius=80 (0x50 > 0x40)', `${line('C_OUT')} | ${line('C_IN')}`);
}

async function runIsolatedBoxTests() {
  const native = macOS.enabled;
  const texts = [], add = t => texts.push(Buffer.isBuffer(t) ? t : Buffer.from(t)) - 1;
  const file = f => {
    const bytes = fs.readFileSync(`web/${f}.fth`);
    return add(native ? Buffer.from(macOS.adapt(f, bytes.toString('latin1')), 'latin1') : bytes);
  };

  const ENGINE = 'js64 jsheap jsnum jsval jslex jsparse jsrun jscoro jsgen jslib jspre jshost jsmath jstext jsbytes jsjson jsdate jsasync jsmaps jsproxy jsuni jsregexp jsuri jsbig jsintl jsiter js jsmods'.split(' ').map(file);
  const HOST_WEB = 'gzip url html text letters css rules classes layout grid places get png jpeg gif vp8 webp svg kinds change paint paint64 pictures'.split(' ').map(file);
  const [URL, HTML, ...INWEB] = 'url html text letters css rules classes layout grid places get change paint paint64 boximage canvas64 path2d canvas2d'.split(' ').map(file);
  const DOM = 'wasm waops wadecode domjs dom wabridge'.split(' ').map(file);
  const OWNNET = add(fs.readFileSync('web/ownnet.fth'));
  const NETSTUB = add("HEX VARIABLE HOME-OK  0 HOME-OK !  : HOME-HERE HOME-OK ;  VARIABLE 'HOP-OK?  VARIABLE 'DIAL-OK?  VARIABLE 'LINK-OK?  VARIABLE TCP-IP  VARIABLE ROOM-AT  VARIABLE ROOM#  VARIABLE WHY#  VARIABLE HTTP-CODE  : REGION ROOM# ! ROOM-AT ! ;  VARIABLE 'STUB-GET  : GET 'STUB-GET @ EXECUTE ;  : PAGE-URL S\" https://example.org/end\" ;");
  const JSIN = add(fs.readFileSync('web/jsinside.fth'));
  const PAGEIN = add(fs.readFileSync('web/pageinside.fth'));
  const VIEW = add(fs.readFileSync('web/view.fth'));
  const BOXVIEW = add(fs.readFileSync('web/boxview.fth'));
  const FONT = add(font(c => c === 32 || c === 160 ? 300 : 300 + c * 7 % 4 * 100));
  const MONO = add(font(() => 600));
  const STUB = add('HEX NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;  : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;\nVARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : PARENT -1 THROW ;  : LOOKUP -1 THROW ;  : FOUND -1 THROW ;  : INCLUDED -1 THROW ;\nCREATE VGA FA0 ALLOT  : CRTC 2DROP ;\nVARIABLE POS  VARIABLE ATTR  : AT 50 * + POS ! ;  : PUT DROP ;  : BLANKS 2DROP ;\nCREATE FONT 1000 ALLOT  FONT 1000 ERASE\n');

  const BOX_PAGE = add(`<!doctype html><style>
    body { margin: 0; background: #140c08; }
    #cross { width: 100px; height: 100px; background: center / 100% no-repeat; background-image: url("${COMPACT_CROSS_URL}"); }
    #cross2 { width: 160px; height: 160px; background: center / 100% no-repeat; background-image: url("${COMPACT_CROSS_URL}"); }
    #badge { position: relative; width: 40px; height: 40px; background: #222; }
    #badge::before { content: ""; position: absolute; left: 10px; top: 10px; width: 20px; height: 20px; background-image: url("${BADGE_URL}"); background-size: 100%; background-repeat: no-repeat; }
    #pic { display: block; width: 40px; height: 40px; }
    #grad { width: 192px; height: 192px; border-radius: 50%; background: linear-gradient(#ecd9b0, #b99b66); }
    #rbtn { position: relative; width: 100px; height: 100px; border-radius: 50%; }
    #rcap { position: absolute; inset: 0; border-radius: inherit; background: radial-gradient(circle at 50% 38%, #f0e0b0 0, #907040 100%); }
    #rshine { position: absolute; left: 20px; top: 6px; width: 60px; height: 26px; border-radius: inherit; background: radial-gradient(closest-side, #ffffffee, #0000); }
    #svh { min-height: 100svh; }
  </style>
  <div id="cross"></div>
  <div id="badge"></div>
  <img id="pic" src="${IMG_URL}">
  <div id="grad"></div>
  <div id="rbtn"><span id="rcap"></span><span id="rshine"></span></div>
  <div id="cross2"></div>
  <div id="svh"></div>
  <script>0</script>`);

  const CHK_MINH = add(`getComputedStyle(document.getElementById('svh')).minHeight`);
  const BV_STUB = add(`HEX
: U> SWAP U< ; : SAME! DUP @ >R OVER SWAP ! R> = ; : GIVE-WAY ; : FIND-BASE ; : CAN-TAP ; : SEEN-H 200 ; : GLASS-W 168 ; : GLASS-H 200 ; : USUAL 1 ;
: LINE-H 10 ; : BAR-H 10 ; : WINDOW-H 200 ; : SHOW-CANVAS ; : RING-ANEW 2DROP ;
VARIABLE MORE VARIABLE VIEW-Y VARIABLE SPEED VARIABLE HELD VARIABLE TYPING VARIABLE TYPED-N VARIABLE SCALE 10000 SCALE !
VARIABLE PAGE# VARIABLE DOC# VARIABLE DRAWER VARIABLE #HITS VARIABLE TOP-LINE VARIABLE AS-LINES VARIABLE 'MEANWHILE
VARIABLE 'SHOW VARIABLE 'HANDS VARIABLE 'IDLE VARIABLE 'TURN VARIABLE 'FINGER VARIABLE 'KEPT VARIABLE 'TAPPED VARIABLE 'KEYED
VARIABLE 'DOM-TURN VARIABLE 'DOM-END VARIABLE 'TAB-OUT VARIABLE 'TAB-IN VARIABLE 'TAB-KILL VARIABLE 'SITE-MENU VARIABLE 'SITE-TAP
VARIABLE 'LOADED VARIABLE LOADER# 0 LOADER# ! VARIABLE SCRIPTS 2 SCRIPTS ! VARIABLE AGAIN? 0 AGAIN? ! VARIABLE NOTICE
VARIABLE FRAME-BUSY 0 FRAME-BUSY ! VARIABLE FX VARIABLE FY VARIABLE OLD-TILE-AT 0 OLD-TILE-AT !
VARIABLE JS-AT 0 JS-AT ! VARIABLE JS-ROOM 100000 JS-ROOM ! VARIABLE AWAKE 0 AWAKE !
VARIABLE LOGIN-LEN 0 LOGIN-LEN ! CREATE LOGIN-HOST 20 ALLOT
: NOOP ; ' NOOP 'FINGER ! ' NOOP 'KEPT ! ' NOOP 'TAPPED ! ' NOOP 'KEYED ! ' NOOP 'DOM-TURN ! ' NOOP 'DOM-END !
: NOOP2 2DROP ; ' NOOP2 'REDRAW !
: KEEP-IN ; : ASK-FOR DROP ; : CHANGED-BAR ; : DRAWER-HEAD 2DROP ; : DRAWER-ROW DROP 2DROP ; : THIRD-KEY DROP 2DROP ; : SHUT-DRAWER ;
: VIEW-IN-TURN? 0 ; : CANVAS-FINGER-TURN ; : TAB-ID 1 ; : NO-LOADER ; : OPEN-WITH DROP 2DROP ; : STEP-BACK ; : XY DROP 0 ;
: LOGIN-SITE 2DROP 0 ; : FORGET-LOGIN ; : POST-ALLOWED? 2DROP 0 ; : LOGIN-CLEAN? 2DROP 0 ;
: HAS-SCRIPTS? -1 ; : OWN-DISK? 2DROP 0 ; : STORE-INIT 0 ; : STORE-CHOOSE 2DROP ;
VARIABLE STORE-ORIGIN# 0 STORE-ORIGIN# ! VARIABLE STORE-SCOPE 0 STORE-SCOPE !
: STORE-FIND DROP 0 ; : STORE-DATA DROP 0 0 ; : STORE-SAVE DROP 2DROP 0 ;
4000 CONSTANT STORE-LIMIT 4000 CONSTANT STORE-ROOM 4000 CONSTANT NET-ROOM
CREATE STORE-SCRATCH 40 ALLOT CREATE POST-TARGET 100 ALLOT VARIABLE POST-TARGET#
VARIABLE FORM-AT VARIABLE FORM-COUNT : POST-OPEN 2DROP 0 ; : FORM-NOTE ;
CREATE REQ-TEXT-AT 1000 ALLOT : OUT-GET-IN 2DROP 2DROP DROP 0 0 0 0 0 ;
: OVER-NOW ; : SHOW-PAGE ; : OPEN-URL 2DROP 0 ; : OPEN-TYPED 2DROP 0 ; : BACK-PAGE ;
VARIABLE OPENING? 0 OPENING? ! VARIABLE HASTE 0 HASTE ! VARIABLE TWIN 0 TWIN ! VARIABLE UNMADE 0 UNMADE !
VARIABLE FULL -99 FULL ! VARIABLE CANNOT-GO -98 CANNOT-GO !
: TREE-BESIDE ; : NO-TWIN ; : TRADE ; : ALONE-NOW ; : OTHER-BASE ; : BESIDE? DROP 0 ;
: SETTLED ; : CANNOT -1 THROW ; : ESCAPED-KEY 1B ;
VARIABLE 'CAME : NO-CAME 0 ; ' NO-CAME 'CAME !
VARIABLE NOTE VARIABLE NOTE# 0 NOTE# ! VARIABLE NEW-ADDRESS VARIABLE NEW-ADDRESS# 0 NEW-ADDRESS# !
CREATE TYPED-ADDRESS 100 ALLOT
: PAGE-W WIDEST @ ; : PAGE-H PAGE-END @ ;
: #STUCK 0 ; : STUCK-AT DROP 0 0 ; : BURIED? DROP 0 ; : STUCK-BY DROP 0 ; VARIABLE EYE-Y VARIABLE EYE-H
`);

  const lines = [];
  const step = (cmd, want, name) => lines.push([cmd, want, name]);

  step(': T ( i -- a u ) 8 * AT.. + DUP @ AT.. + SWAP 4 + @ ;  : FILE# T ;  : RESOLVE ;  : FETCH ;', '');
  step('2C00000 DP !', '');
  step(`VARIABLE X ${hex(STUB)} T EVALUATE HEX ${hex(URL)} T EVALUATE HEX ${hex(JSIN)} T EVALUATE`, '');
  step(`${hex(NETSTUB)} T EVALUATE ${hex(OWNNET)} T EVALUATE ${hex(PAGEIN)} T EVALUATE`, '');
  step(`: TEXT1> ( box -- ) X ! ${ENGINE.slice(0, 12).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ;`, '');
  step(`: TEXT2> ( box -- ) TEXT1> ${ENGINE.slice(12, 24).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ;`, '');
  step(`: TEXT> ( box -- ) TEXT2> ${ENGINE.slice(24).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ; ' TEXT> 'ENGINE-TEXT !`, '');
  step(`: WEB1> ( box -- ) DUP X ! NO-DISK ${hex(URL)} T X @ GIVE ${hex(HTML)} T X @ GIVE ${INWEB.slice(0, 6).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ;`, '');
  step(`: WEB> ( box -- ) WEB1> ${INWEB.slice(6).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ; ' WEB> 'PAGE-TEXT !`, '');
  step(`: CANVAS> ( box -- ) X ! ${hex(file('domcanvas'))} T X @ GIVE ; ' CANVAS> 'CANVAS-TEXT !`, '');
  step(`: DOM> ( box -- ) X ! ${[file('jsarm'), ...DOM].map(i => `${hex(i)} T X @ GIVE`).join(' ')} ; ' DOM> 'DOM-TEXT !`, '');
  step('PAGE-MOULD BOX? .', '-1', 'isolated page mould boots with updated boximage.fth');
  step(`${hex(FONT)} T 0 FONT-INSIDE . ${hex(MONO)} T 2 FONT-INSIDE .`, '-1 -1');

  // Load host web stack including pictures.fth and boxview.fth
  step('2D00000 DP !', '');
  for (const i of [STUB, ...HOST_WEB]) step(`${hex(i)} FILE# EVALUATE HEX`, '');
  step(`${hex(FONT)} FILE# 0 FONT+ . ${hex(MONO)} FILE# 2 FONT+ .`, '-1 -1');
  step(`${hex(BV_STUB)} FILE# EVALUATE HEX VARIABLE 'PAINT-TO ' PAINT-TO 'PAINT-TO ! : CSS-XY 0 XY ZOOM @ / 1 XY ZOOM @ / ; ${hex(BOXVIEW)} FILE# EVALUATE HEX`, '');

  // Stub network GET to count unexpected network calls (data:image/svg+xml should need zero)
  step(`VARIABLE NET-CALLS 0 NET-CALLS ! : NO-NET 2DROP 1 NET-CALLS +! 0 0 ; ' NO-NET 'GET !`, '');
  step(`1 ZOOM ! 168 VW ! ${hex(BOX_PAGE)} FILE# PARSE 168 LAYOUT NO-PICTURES PICTURES NET-CALLS @ . #PICTURES @ .`,
    '0 3', 'host decodes all 3 data:image/svg+xml images (div bg, ::before bg, img) with zero network fetches');

  // Verify IMAGE-KEY semantics on host:
  //   - CSS background-image node | 0x80000000 -> bit 31 SET
  //   - <img> node -> bit 31 CLEAR and nonzero
  //   - gradient-only div (#grad) | 0x80000000 -> 0
  //   - out-of-bounds nodes -> 0
  step(`VARIABLE WANT-ID VARIABLE WANT-ID# : BY-ID ( a u -- n ) WANT-ID# ! WANT-ID ! #NODES @ FOR R@ 1- DUP S" id" ATTR-OF IF WANT-ID @ WANT-ID# @ IS? IF R> 1- NIP EXIT THEN THEN DROP NEXT 0 ;`, '');
  step(`: CHECK-KEYS
    S" cross" BY-ID 80000000 OR IMAGE-KEY DUP 0< . DROP
    S" pic" BY-ID IMAGE-KEY DUP 0 > . DROP
    S" grad" BY-ID 80000000 OR IMAGE-KEY .
    -1 IMAGE-KEY .
    #NODES @ IMAGE-KEY .
    #NODES @ 80000000 OR IMAGE-KEY . ; CHECK-KEYS`,
    '-1 -1 0 0 0 0', 'host IMAGE-KEY separates bg (bit 31 set) from img (bit 31 clear) and rejects gradients/OOB');

  // Boot an isolated box, load the same page, and transfer decoded bitmaps via SEND-IMAGES
  step(`VARIABLE PB  PAGE-BOX PB !  SENT-IMAGES 1000 ERASE  ${hex(BOX_PAGE)} FILE# 1 168 PB @ SHOW-INSIDE .`, '-1', 'isolated box lays out page');
  step(`PB @ SEND-IMAGES .`, '-1', 'SEND-IMAGES delivers CSS background-image and <img> bitmaps across the boundary');

  // Audit SENT-IMAGES: exactly 3 active slots, zero host POOL pointers, all addresses inside [P-BITMAPS, 8000000)
  step(`VARIABLE AUD-N VARIABLE AUD-BAD : AUDIT-SENT
    0 AUD-N ! 0 AUD-BAD !
    80 FOR
      R@ 1- 20 * SENT-IMAGES + DUP @ IF
        1 AUD-N +!
        DUP 4 + @ P-BITMAPS 8000000 WITHIN 0= IF 1 AUD-BAD +! THEN
        DUP 4 + @ IMAGE-BASE IMAGE-BASE POOL# + WITHIN IF 100 AUD-BAD +! THEN
      THEN DROP
    NEXT AUD-N @ . AUD-BAD @ . ; AUDIT-SENT`,
    '3 0', 'SENT-IMAGES has 3 records, all in [P-BITMAPS, 8000000) with zero host pointer leaks');

  // Paint the isolated box via TILE> and verify actual pixels!
  step(`3400000 CONSTANT BOX-FB  3400000 100000 ERASE
    0 0 168 180 BOX-FB 5A0 PB @ TILE> .`, '-1', 'isolated box renders tiles via TILE>');
  step(`: BPIX ( x y -- ) 168 * + 4 * BOX-FB + DUP C@ . DUP 1+ C@ . 2 + C@ . ;`, '');
  // #cross is at (0,0) 100x100: corner (10,10)=#140c08 (20 12 8), arm (50,30)=#403630 (64 54 48),
  // 4 arrows (50,15), (50,85), (15,50), (85,50)=#ead6ab (234 214 171)
  step('DECIMAL 10 10 BPIX 50 30 BPIX 50 15 BPIX 50 85 BPIX 15 50 BPIX 85 50 BPIX HEX',
    '20 12 8 64 54 48 234 214 171 234 214 171 234 214 171 234 214 171',
    'isolated box paints CSS background-image D-pad cross and all 4 directional arrows');
  // #badge is at (0,100) 40x40 (#222 = 34 34 34), #badge::before is at (10,110) 20x20 (#20a050 = 32 160 80)
  step('DECIMAL 5 105 BPIX 20 120 BPIX HEX',
    '34 34 34 32 160 80',
    'isolated box paints ::before CSS background-image SVG');
  // #pic <img> is at (0,140) 40x40 (#3050d0 = 48 80 208)
  step('DECIMAL 20 160 BPIX HEX',
    '48 80 208',
    'isolated box still paints <img> SVG alongside CSS background-images');
  // #grad is at (0,180) 192x192 border-radius:50% (r=96=0x60) -> corner (2,182)=#140c08 (20 12 8), center (96,276) is light gold
  step('DECIMAL 2 182 BPIX 189 182 BPIX HEX',
    '20 12 8 20 12 8',
    'isolated box rounds 192x192 border-radius:50% (r=96=0x60) gradient corners cleanly');
  step('DECIMAL 96 276 360 * + 4 * BOX-FB + C@ 180 > . HEX',
    '-1',
    'isolated box fills center of 192x192 circular gradient button');

  // Paint second strip y=372..632 covering #rbtn (y=372..472) and #cross2 (y=472..632)
  step(`3400000 100000 ERASE
    0 174 168 110 BOX-FB 5A0 PB @ TILE> .`, '-1', 'isolated box renders radial-gradient and scaled 160x160 SVG strip');
  // #rbtn is at y=372 (row 0 of strip): corner (2,2)=#140c08 (border-radius: inherit clipped!),
  // center (50,38) brighter than edge (50,90) due to radial-gradient,
  // #rshine center (50,19) bright specular highlight, edge (21,7) transparent
  step('DECIMAL 2 2 BPIX 50 38 360 * + 4 * BOX-FB + C@ 50 90 360 * + 4 * BOX-FB + C@ > . 50 19 360 * + 4 * BOX-FB + C@ 230 > . HEX',
    '20 12 8 -1 -1',
    'isolated box paints radial-gradient dome + specular shine + border-radius: inherit');
  // #cross2 is at y=472 (row 100 of strip), 160x160 scaled from 100x100 viewBox:
  // corner (16,116) transparent (#140c08), top arrow (80,122)=#ead6ab, right arm (136,180)=#ead6ab (not tiled!)
  step('DECIMAL 16 116 BPIX 80 122 BPIX 136 180 BPIX HEX',
    '20 12 8 234 214 171 234 214 171',
    'isolated box scales 100x100 SVG to 160x160 via background: center / 100% no-repeat without tiling');

  // Verify getComputedStyle().minHeight resolves 100svh to CSS px
  step(`PB @ WAKE-PAGE .`, '-1');
  step(`${hex(CHK_MINH)} FILE# PB @ SCRIPT> DROP`,
    '640px',
    'getComputedStyle().minHeight resolves min-height: 100svh to CSS pixels');

  // Verify guest boximage.fth bounds checking inside the isolated box
  step(`S" HEX -1 IMAGE-PIXELS . #NODES @ IMAGE-PIXELS . #NODES @ 80000000 OR IMAGE-PIXELS . -1 IMAGE-SIZE . . #NODES @ 80000000 OR IMAGE-SIZE . ." PB @ GIVE`,
    '0 0 0 0 0 0 0',
    'guest boximage.fth safely rejects negative and out-of-bounds nodes');

  step('PB @ KILL-INSIDE THE-PAGE-MOULD @ KILL-INSIDE', '');

  const head = Buffer.alloc(8 * texts.length);
  let at = head.length;
  const body = texts.map((t, i) => {
    head.writeUInt32LE(at, 8 * i);
    head.writeUInt32LE(t.length, 8 * i + 4);
    const b = Buffer.concat([t, Buffer.alloc(4 + (-t.length & 3))]);
    at += b.length;
    return b;
  });

  const dir = native ? fs.mkdtempSync('build/mac/bgsvg-') : '';
  if (native) process.on('exit', () => fs.rmSync(dir, { recursive: true, force: true }));
  const input = native ? dir + '/data' : 'build/box-bg-svg.bin';
  fs.writeFileSync(input, Buffer.concat([head, ...body]));

  const cpu = process.env.TCG || process.platform !== 'darwin' || process.arch !== 'arm64'
    ? ['-cpu', 'cortex-a53'] : ['-cpu', 'host', '-accel', 'hvf'];
  const q = native
    ? macOS.pages(dir, input, 0x50000000)
    : spawn('qemu-system-aarch64', ['-M', 'virt', '-m', '512', ...cpu,
        '-kernel', process.env.VIRT_IMG || 'build/virt.img',
        '-device', `loader,file=${input},addr=0x50000000,force-raw=on`,
        '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']);

  let got = '', exited = false;
  q.on('close', () => { exited = true; });
  q.stdout.on('data', d => got += d);
  q.stderr.on('data', d => got += d);

  try {
    while (!got.includes('\n') && !exited) await sleep(5);
    if (!native) await sleep(300);
    const steps = [['HEX 50000000 PHYS CONSTANT AT..', ''], ...lines];
    for (const [cmd, want, name] of steps) {
      const parts = cmd.split('\n');
      for (const [j, part] of parts.entries()) {
        const prompt = j + 1 === parts.length ? / ok\r\n$/ : / (?:ok|\.\.)\r\n$/;
        got = '';
        q.stdin.write(part + '\r');
        const t = Date.now();
        while (!prompt.test(got) && !exited && Date.now() - t < 60000) {
          await sleep(2);
          if (/ \?( line \S+ )?\r\n$|fault.*\r\n$/.test(got)) {
            const len = got.length;
            await sleep(200);
            if (len === got.length && !prompt.test(got)) break;
          }
        }
        if (!prompt.test(got)) break;
      }
      const s = got.replace(parts.at(-1), '').replace(/\r/g, '').replace(/ ok\n$/, '').trim();
      const ok = typeof want === 'string' ? s === want : want.test(s);
      if (!ok || name) say(ok, name || cmd.slice(0, 80), ok ? '' : '-> ' + JSON.stringify(s.slice(-300)));
      if (!ok && !name) break;
    }
  } finally {
    q.kill('SIGKILL');
  }
}

(async () => {
  await runHostSvgAndPaintTests();
  await runIsolatedBoxTests();
  console.log(`${passed} passed, ${failed} failed`);
  process.exit(failed ? 1 : 0);
})();
