#!/usr/bin/env node
// Canvas mode of the browser on three machines: web/letters.fth, web/paint.fth. Run ./build.sh first.
//   paint.js [js|arm|x86 ..]     without: all, beside each other
//   SEE=file.ttf paint.js js     also draws with that font; the pictures of all are in build/paint-test
require('./ends');
const macOS = require('../mac/build');
const { spawn, execFileSync } = require('child_process'), fs = require('fs');
process.chdir(__dirname + '/..');
const DIR = 'build/paint-test'; fs.mkdirSync(DIR, { recursive: true });
const CPU = {
  js: { files: 'core boot js lang web-os/host text font web-os/screen console web-os/ticks web-os/tasks room source web-os/disk', data: 0x4000000 },
  x86: { files: 'core boot x86 lang text font pc console guard tasks room stitch86 stitch', data: 0x4000000, qemu: ['qemu-system-i386', '-m', '256'] },
  arm: { files: 'core boot arm64 lang virt text font console trap tasks stitch64 stitch', data: 0x4C000000,
    qemu: ['qemu-system-aarch64', '-M', 'virt', '-m', '512', '-cpu', 'cortex-a53'] } };
// Runs the words in text, which end with BYE, after files; data lies at DATA. Gives what it printed
function run(cpu, id, files, text, data = Buffer.alloc(4), time = 90000) {
  const hosted = cpu === 'arm' && macOS.enabled;
  const c = CPU[cpu], d = `${DIR}/${hosted ? 'mac' : cpu}-${id}`; fs.mkdirSync(d, { recursive: true });
  fs.writeFileSync(d + '/data', data);
  fs.writeFileSync(d + '/quiet.fth', cpu === 'arm' ? 'HEX 118000 CONSTANT VGA : CRTC 2DROP ;\n' : '');
  fs.writeFileSync(d + '/vars.fth', '0 VP !\nHEX\n' + (cpu === 'js' ? 'DISK? DROP\n' : ''));
  fs.writeFileSync(d + '/test.fth', `HEX ${c.data.toString(16)} ${cpu === 'js' ? '' : 'PHYS '}CONSTANT DATA\n${text}\n`);
  // an image holds 512 KB, and the browser with its comments is more: they stay out
  files = files.flatMap(f => {
    if (!f.startsWith('web/')) return [f];
    const clean = s => s.replace(/^\\ .*\n/gm, '').replace(/ {3,}\\ .*$/gm, '');
    const source = fs.readFileSync(f, 'latin1'), plain = clean(source), to = d + '/' + f.slice(4);
    // cross.js encodes each source length in 16 bits. Split a large source only at its top-level sections.
    if (plain.length <= 0x10000) { fs.writeFileSync(to, plain, 'latin1'); return [to]; }
    const chunks = [];
    for (const section of source.split(/(?=^\\ --- )/m).map(clean)) {
      if (!chunks.length || chunks.at(-1).length + section.length > 0x10000) chunks.push(section);
      else chunks[chunks.length - 1] += section;
    }
    return chunks.map((chunk, i) => { const path = to + '.' + i; fs.writeFileSync(path, chunk, 'latin1'); return path; });
  });
  const img = d + '/forth.img';
  if (hosted) {
    macOS.image(img, [d + '/vars.fth', ...files, d + '/test.fth'], {system: true});
  } else execFileSync('node', ['tools/cross.js', img, ...c.files.split(' ').flatMap(f => [...f === 'text' && cpu === 'arm' ? [d + '/quiet.fth'] : [], f.includes('/') ? f + '.fth' : `forth/${f}.fth`]),
    d + '/vars.fth', ...files, d + '/test.fth', ...cpu === 'js' ? [] : ['forth/start.fth']]);
  if (cpu === 'arm' && !hosted) { const vm = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(vm); fs.writeFileSync(img, Buffer.concat([vm, fs.readFileSync(img)])); }
  const q = hosted ? macOS.test(d, c.data, {timeout: time}) :
    cpu === 'js' ? spawn('node', ['vm/js.js', img, d + '/data'], { stdio: ['pipe', 'pipe', 'pipe'], timeout: time }) :
    spawn(c.qemu[0], [...c.qemu.slice(1), ...cpu === 'arm' ? ['-kernel', img] : ['-kernel', 'build/bootvm', '-initrd', img],
      '-device', `loader,file=${d}/data,addr=${c.data},force-raw=on`, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'], { stdio: ['pipe', 'pipe', 'pipe'], timeout: time });
  return new Promise((done, reject) => {
    const b = []; let end;
    // Some tests deliberately provoke a Forth error and leave the REPL waiting.
    for (const o of [q.stdout, q.stderr]) o.on('data', x => {
      b.push(x);
      if (end || / \?|CPU fault/.test(x)) { clearTimeout(end); end = setTimeout(() => q.kill(), 1500); }
    });
    q.on('error', reject);
    q.on('close', (status, signal) => {
      clearTimeout(end);
      const s = Buffer.concat(b).toString('latin1').replace(/\r/g, '');
      fs.writeFileSync(d + '/out', s);
      if (hosted && status !== 0 && !(end && signal === 'SIGTERM'))
        reject(Error(`Native host exited with ${signal || status} in ${d}: ${s.slice(-160)}`));
      else done(s);
    });
  });
}
module.exports = { run, CPU, DIR };

// A font of three letters, to know each pixel: em 1000; A a block of 500 x 700, B the same twice by reference, O a round one
function font() {
  const be = (n, ...v) => Buffer.concat(v.map(x => { const b = Buffer.alloc(n); n === 2 ? b.writeInt16BE(x << 16 >> 16) : b.writeUInt32BE(x >>> 0); return b; }));
  const glyph = (box, ends, pts) => Buffer.concat([be(2, ends.length, ...box, ...ends, 0), Buffer.from(pts.map(p => p[2])),
    ...[0, 1].map(k => be(2, ...pts.map((p, i) => p[k] - (i ? pts[i - 1][k] : 0))))]);
  const A = glyph([100, 0, 600, 700], [3], [[100, 0, 1], [100, 700, 1], [600, 700, 1], [600, 0, 1]]);
  const B = be(2, -1, 100, 0, 1300, 700, 0x23, 1, 0, 0, 3, 1, 700, 0);
  const O = glyph([0, 0, 800, 800], [3, 7], [[0, 0, 0], [0, 800, 0], [800, 800, 0], [800, 0, 0], [300, 300, 1], [500, 300, 1], [500, 500, 1], [300, 500, 1]]);
  const g = [A, A, B, O].map(x => Buffer.concat([x, Buffer.alloc(-x.length & 3)])), at = [0]; for (const x of g) at.push(at.at(-1) + x.length);
  const map = be(2, 4, 40, 0, 6, 4, 1, 2, 66, 79, -1, 0, 65, 79, -1, -64, -76, 1, 0, 0, 0);
  const tables = { cmap: Buffer.concat([be(2, 0, 1, 3, 1), be(4, 12), map]), glyf: Buffer.concat(g), head: Buffer.concat([Buffer.alloc(18), be(2, 1000), Buffer.alloc(30), be(2, 1, 0)]),
    hhea: Buffer.concat([be(4, 0x10000), be(2, 800, -200), Buffer.alloc(26), be(2, 4)]), hmtx: be(2, 700, 100, 700, 100, 1400, 100, 800, 0), loca: be(4, ...at), maxp: be(2, 1, 0, 4, 0) };
  const names = Object.keys(tables); let p = 12 + 16 * names.length; const dir = [be(4, 0x10000), be(2, names.length, 0, 0, 0)], body = [];
  for (const n of names) { const t = tables[n], l = t.length + (-t.length & 3); dir.push(Buffer.from(n), be(4, 0, p, t.length)); body.push(t, Buffer.alloc(l - t.length)); p += l; }
  const f = Buffer.concat([...dir, ...body]); return Buffer.concat([f, Buffer.alloc(Math.max(0, 0x1004 - f.length))]);
}

const W = 160, H = 120, hex = n => (n < 0 ? '-' : '') + Math.abs(n).toString(16).toUpperCase();
// The paint list: kind face size x y w h color, then text or thickness
const LIST = [[1, 0, 0, 0, 0, W, H, 0xF0E8D0], [1, 0, 0, -20, -10, 40, 30, 0xFF0000], [1, 0, 0, 150, 100, 400, 400, 0x00FF00], [1, 0, 0, 70, 20, 1, 1, 0x0000FF],
  [4, 0, 0, 60, 30, 50, 20, 0x123456, 3], [4, 0, 0, -5, 60, 1000, 9, 0x808000, 1], [4, 0, 0, 120, 5, 4, 4, 0x112233, 9], [1, 0, 0, 30, 90, 0, 20, 0], [1, 0, 0, 30, 90, 20, -5, 0],
  [1, 0, 0, -500, -500, 100, 100, 0], [1, 0, 0, 5000, 5000, 100, 100, 0], [1, 0, 0, 0, 0x7FFFFFF0, 100, 100, 0], [1, 0, 0, 110, 70, 0x7FFFFFFF, 2, 0x445566],
  [3, 0, 0, 5, 100, 20, 15, 0], [2, 0, 16, 22, 2, 0, 0, 0, 'Wie geht (es)?'], [2, 1, 30, -8, 35, 0, 0, 0xCC0000, 'jBold'], [2, 2, 23, 100, 45, 0, 0, 0x0000CC, 'fit Wrap over the edge'],
  [2, 4, 13, 30, 100, 0, 0, 0x007700, 'mono 12'], [2, 3, 60, 40, 80, 0, 0, 0x990099, 'gy'], [2, 0, 16, -4000, 10, 0, 0, 0, 'far left'], [2, 0, 16, 10, 10, 0, 0, 0, '']];
const texts = LIST.map((r, i) => 'CREATE T' + i + ' ' + [...typeof r[8] === 'string' ? r[8] : ''].map(c => { const n = c.charCodeAt(0); return hex(n) + ' C, 0 C,'; }).join(' ')).join('\n');
const list = 'CREATE LIST\n' + LIST.map((r, i) => [hex(r[0]) + ' C,', hex(r[1]) + ' C,', hex(r[2]) + ' C,', '0 C,', ...r.slice(3, 8).map(n => hex(n) + ' ,'),
  typeof r[8] === 'string' ? 'T' + i + ' , ' + hex(r[8].length) + ' ,' : '0 , ' + hex(r[8] || 0) + ' ,'].join(' ')).join('\n');
// These synthetic paint lists have no replaced elements or computed styles.
const PICTURE_LAYOUT = `
: OF-REC ( rec -- ) DROP S" synthetic paint list has no layout records" ERROR ;
: Y-OF 4 + @ ;   : W-OF A + W@ ;   : H-OF C + @ ;
: RIM DROP 0 ;   : S@ DROP 0 ;   17 CONSTANT .HOW
`;
// Stands for layout.fth
const LAYOUT = texts.replace(/(.{1,200}) /g, '$1\n') + '\n' + list + `
VARIABLE N#   VARIABLE 'LIST  LIST 'LIST !   VARIABLE OVER# 0 OVER# !
: PAINT-LIST 2DROP 'LIST @ N# @ ;
${PICTURE_LAYOUT}`;
const FORTH = `VARIABLE BAD
3000000 CONSTANT FULL  3100000 CONSTANT PART
: HEXES   ( a n -- ) FOR COUNT DUP 4 RSHIFT .DIGIT F AND .DIGIT NEXT DROP ;
: DUMP-IT ( a -- ) ." PIXELS" CR ${hex(H)} FOR DUP ${hex(W * 4)} HEXES CR ${hex(W * 4)} + NEXT DROP ." END" CR ;
: SHOT    ( n -- ) N# !  FULL ${hex(W * 4)} ${hex(W)} ${hex(H)} 0 0 PAINT-TO ;
: ?SAME   ( a b -- a' b' ) 2DUP @ SWAP @ = 0= IF 1 BAD +! THEN 4 + SWAP 4 + SWAP ;
: ?GUARD  ( a n -- ) FOR DUP @ 5A5A5A5A = 0= IF 10000 BAD +! THEN 4 + NEXT DROP ;
VARIABLE PW VARIABLE PH VARIABLE PX VARIABLE PY
: PITCH PW @ 4 * 20 + ;
: CHECK   ( w h x y -- ) \\ the same as that part of FULL, and nothing beside it is touched
  PY ! PX ! PH ! PW !  PART PITCH PH @ 2 + * 4 / FOR 5A5A5A5A OVER ! 4 + NEXT DROP
  PART PITCH + 10 + PITCH PW @ PH @ PX @ PY @ PAINT-TO
  PART PITCH 4 / 4 + ?GUARD
  PH @ FOR  PH @ R@ - DUP 1+ PITCH * PART + 10 +  SWAP PY @ + ${hex(W * 4)} * PX @ 4 * + FULL +  PW @ FOR ?SAME NEXT DROP 8 ?GUARD NEXT ;
`;
let seed = 7; const rnd = n => (seed = seed * 1103515245 + 12345 & 0x7FFFFFFF, (seed >> 8) % n);
const PARTS = [[W, H, 0, 0], ...[0, 1, 2, 3].flatMap(i => [[40, 60, i * 40, 0], [40, 60, i * 40, 60]]),
  ...Array.from({ length: 60 }, () => { const w = 1 + rnd(50), h = 1 + rnd(40); return [w, h, rnd(W - w), rnd(H - h)]; })];
const pixels = s => [...s.matchAll(/PIXELS\n([^]*?)END/g)].map(m => Buffer.from(m[1].replace(/\s/g, ''), 'hex'));
let bad = 0; const say = (name, ok, more = '') => { if (!ok) bad++; console.log((ok ? 'ok   ' : 'FAIL ') + name + (ok ? '' : '  ' + more)); };
// What the boxes must look like
function boxes(n) {
  const b = Buffer.alloc(W * H * 4, 255), fill = (x, y, w, h, c) => { for (let j = Math.max(0, y); j < Math.min(H, y + h); j++) for (let i = Math.max(0, x); i < Math.min(W, x + w); i++) b.writeUInt32BE((c << 8 | 255) >>> 0, (j * W + i) * 4); };
  const frame = (x, y, w, h, c, t) => { t = Math.min(t, w, h); fill(x, y, w, t, c); fill(x, y + h - t, w, t, c); fill(x, y, t, h, c); fill(x + w - t, y, t, h, c); };
  for (const [k, , , x, y, w, h, c, t] of LIST.slice(0, n)) if (k === 1) fill(x, y, w, h, c); else if (k === 4) frame(x, y, w, h, c, t); else { fill(x, y, w, h, 0xEEEEEE); frame(x, y, w, h, 0xBBBBBB, 1); }
  return b;
}
// Pictures: node n has PICS[n], R G B A in memory; records x y w h, fit 0 stretched, 1 cover, 2 contain, node. 9 has none
const PICS = [[3, 2], [40, 30], [1, 1], [200, 7]].map(([w, h], n) => { const b = Buffer.alloc(w * h * 4); for (let i = 0; i < w * h; i++) { const a = n === 2 ? 128 : n === 0 || rnd(3) ? 255 : rnd(3) ? rnd(256) : 0; for (let k = 0; k < 3; k++) b[i * 4 + k] = rnd(a + 1); b[i * 4 + 3] = a; } return { w, h, b }; });
const SHOWN = [[5, 5, 40, 30, 0, 1], [50, -10, 60, 40, 0, 0], [-10, 40, 33, 50, 1, 1], [30, 40, 50, 37, 2, 1], [90, 30, 20, 60, 2, 3], [112, 30, 70, 25, 1, 3], [0, 95, 30, 30, 1, 0], [35, 80, 25, 60, 2, 0],
  [64, 92, 30, 20, 0, 2], [97, 92, 13, 9, 0, 1], [115, 60, 40, 30, 1, 1], [115, 92, 30, 20, 1, 9], [0, 0, 0, 10, 1, 1], [0, 0, 1, 1, 1, 1], [-3000, 100, 3100, 2, 1, 0], [150, 118, 0x7FFFFFF, 5, 1, 0]];
function pictures() {
  const b = Buffer.alloc(W * H * 4, 255), div = (a, b) => Math.trunc(a / b), mix = (p, q, n) => p.map((c, i) => c * (256 - n) + q[i] * n >> 8);
  for (let [x, y, w, h, fit, n] of SHOWN) {
    const p = PICS[n], plain = !p || w > 0xFFFF || w < 1; if (plain) { for (let j = Math.max(0, y); j < Math.min(H, y + h); j++) for (let i = Math.max(0, x); i < Math.min(W, x + w); i++) b.fill(i === x || j === y || i === x + w - 1 || j === y + h - 1 ? 0xBB : 0xEE, (j * W + i) * 4, (j * W + i) * 4 + 3); continue; }
    let sx = 0, sy = 0, sw = p.w, sh = p.h; const most = (v, m) => Math.min(Math.max(1, v), m);
    if (fit === 1) { const a = most(div(sh * w, h), sw), o = most(div(sw * h, w), sh); sx = sw - a >> 1; sy = sh - o >> 1; sw = a; sh = o; }
    if (fit === 2) { const a = most(div(sw * h, sh), w), o = most(div(sh * w, sw), h); x += w - a >> 1; y += h - o >> 1; w = a; h = o; }
    const dx = div(sw * 65536, w), dy = div(sh * 65536, h), at = (i, j) => [...p.b.subarray((j * p.w + i) * 4, (j * p.w + i) * 4 + 4)], smooth = Math.min(dx, dy) < 65536;
    for (let j = Math.max(0, -y); j < Math.min(h, H - y); j++) for (let i = Math.max(0, -x); i < Math.min(w, W - x); i++) {
      const u = sx * 65536 + i * dx + (dx >> 1), v = sy * 65536 + j * dy + (dy >> 1); let c = at(u >> 16, v >> 16);
      if (smooth) { const U = Math.max(u - 32768, sx * 65536), V = Math.max(v - 32768, sy * 65536), X = U >> 16, Y = V >> 16, X1 = Math.min(X + 1, sx + sw - 1), Y1 = Math.min(Y + 1, sy + sh - 1), m = V >> 8 & 255;
        c = mix(mix(at(X, Y), at(X, Y1), m), mix(at(X1, Y), at(X1, Y1), m), U >> 8 & 255); }
      const o = ((y + j) * W + x + i) * 4, a = c[3]; for (let k = 0; k < 3; k++) b[o + k] = a === 255 ? c[k] : a ? c[k] + (b[o + k] * (256 - a - (a >> 7)) >> 8) : b[o + k]; } }
  return b;
}
// Two emoji as tools/emoji.js packs them: runs of one color and colors that change at each pixel
const EMOJI1 = (x, y) => y < 8 ? [200, 30, 60] : [x * 8, y * 8, (x + y) * 4];
const EMOJIS = (() => { const { runs } = require('../tools/emoji.js'), p = [EMOJI1, () => [0, 255, 0]].map(f => runs(Buffer.from(Array.from({ length: 1024 }, (_, i) => [...f(i & 31, i >> 5), 255]).flat())));
  const h = Buffer.alloc(24); h.write('EMOJ'); h.writeUInt16LE(2, 4); h[6] = 32; h.writeUInt32LE(0x1F600, 8); h.writeUInt32LE(24, 12); h.writeUInt32LE(0x1F680, 16); h.writeUInt32LE(24 + p[0].length, 20);
  return Buffer.concat([h, ...p]); })();
async function test(cpu) {
  const BOXES = LIST.findIndex(r => r[0] === 2), arm = cpu === 'arm', f = font(), data = Buffer.concat([Buffer.alloc(4), f]); data.writeUInt32LE(f.length);
  const pad = Buffer.alloc(-data.length & 3), at = []; let end = data.length + pad.length; for (const p of PICS) { at.push(end); end += p.b.length; }
  const out = await run(cpu, 'paint', ['web/letters.fth', `${DIR}/list.fth`, 'web/paint.fth'], FORTH + `
${hex(BOXES)} SHOT FULL DUMP-IT  ${hex(LIST.length)} SHOT FULL DUMP-IT
${arm ? fs.readFileSync('web/paint64.fth', 'latin1') : ''}
0 BAD ! ${PARTS.map(p => p.map(hex).join(' ') + ' CHECK').join('\n')} ." PARTS " BAD @ .
${PICS.map((p, i) => `: PIC${i} DATA ${hex(at[i])} + ${hex(p.w)} ${hex(p.h)} ;`).join(' ')}
: THOSE ( node -- a w h | 0 ) ${PICS.map((p, i) => `DUP ${i} = IF DROP PIC${i} EXIT THEN`).join(' ')} DROP 0 ;   ' THOSE 'PIXELS !
CREATE SHOWN ${SHOWN.map(([x, y, w, h, fit, n]) => `3 , ${[x, y, w, h, fit, n, 0].map(hex).join(' , ')} ,`).join('\n')}
SHOWN 'LIST !  ${hex(SHOWN.length)} SHOT FULL DUMP-IT  0 BAD ! ${PARTS.map(p => p.map(hex).join(' ') + ' CHECK').join('\n')} ." PICTURES " BAD @ .
${arm ? `: RAMP ( to -- ) 101 FOR R@ 100 FOR R@ OVER + FF AND 1010101 * ROT DUP >R ! R> 4 + SWAP NEXT DROP NEXT DROP ;
10100 BUFFER INKS  : INKS! INKS 101 FOR 100 FOR R@ 1- OVER C! 1+ NEXT NEXT DROP ; INKS!   \\ all inks by all bytes
: BOTH ( color w -- ) BOX-W ! INK! 101 BOX-H ! 400 BOX-LINE ! INKS BOX-FROM ! 100 BOX-PITCH !
  FULL RAMP PART RAMP  FULL BOX ! BOX BLEND-PLAIN PART BOX ! BOX BLEND-FAST  FULL PART 10100 FOR ?SAME NEXT 2DROP ;
0 BAD ! 3C80C0 100 BOTH FFFFFF FB BOTH 0 7 BOTH 12FE01 9 BOTH ." MIXED " BAD @ . CR
80 BUFFER ALPHA-SAMPLE
: CHECK-ALPHA 20 FOR FF010200 ALPHA-SAMPLE R@ 1- 4 * + ! NEXT
  ALPHA-SAMPLE 20 OPAQUE-16 0= IF 1 BAD +! THEN
  20 FOR ALPHA-SAMPLE R@ 4 * + 1- >R FE R@ C!
    ALPHA-SAMPLE 20 OPAQUE-16 IF 1 BAD +! THEN FF R> C! NEXT ;
0 BAD ! CHECK-ALPHA ." ALPHA-CHECK " BAD @ . CR
VARIABLE OP-TEST-W
: CHECK-OPACITY ( width -- )
  OP-TEST-W ! 0 0 OP-TEST-W @ FOR
    DUP 13F79BDF * FF000000 OR OVER FULL + ! 4 + NEXT 2DROP
  FULL PART OP-TEST-W @ OP-COPY-FAST
  FULL PART OP-TEST-W @ FOR ?SAME NEXT 2DROP
  100 FOR
    FULL PART OP-TEST-W @ OP-COPY-FAST
    FULL FULL 1000 + R@ 1- OP-TEST-W @ OP-MIX-ROW
    PART FULL 1000 + R@ 1- OP-TEST-W @ OP-MIX-FAST
    FULL PART OP-TEST-W @ FOR ?SAME NEXT 2DROP NEXT ;
0 BAD ! 0 CHECK-OPACITY 1 CHECK-OPACITY 3 CHECK-OPACITY 4 CHECK-OPACITY
7 CHECK-OPACITY 8 CHECK-OPACITY 168 CHECK-OPACITY
." OPACITY-ROWS " BAD @ . CR
VARIABLE OP-TIMER
: OP-SPEED ( xt -- ticks ) OP-TIMER ! TICKS >R 400 FOR FULL PART 7F 168 OP-TIMER @ EXECUTE NEXT TICKS R> - ;
." OPACITY-TICKS " ' OP-MIX-ROW OP-SPEED . ' OP-MIX-FAST OP-SPEED . CR

: COVER-TEST ( corners radius border alpha -- )
  ALPHA# ! >R SWAP 10 LSHIFT OR R> SHAPE!
  -3 P-X ! R-W @ 6 + BOX-W !
  R-H @ 4 + FOR R@ 3 - P-Y ! COV-PLAIN COV PART BOX-W @ MOVE
    5A COV BOX-W @ + C! COV-FAST
    COV BOX-W @ + C@ 5A = 0= IF 1 BAD +! THEN
    BOX-W @ FOR R@ 1- DUP COV + C@ SWAP PART + C@ = 0= IF 1 BAD +! THEN NEXT
  NEXT ;
0 BAD ! 0 R-X ! 0 R-Y ! 78 R-W ! 78 R-H !
F 3C 0 45 COVER-TEST F 3C 3 FF COVER-TEST
19 R-W ! 13 R-H !
: COVER-MASKS 10 FOR R@ 1- 8 2 7F COVER-TEST NEXT ;
COVER-MASKS F 0 3 FF COVER-TEST F 6 6 0 COVER-TEST ." COVER-CHECK " BAD @ . CR
: SMOOTH-SPEED ( xt -- ticks ) TICKS >R  400 FOR FULL OVER EXECUTE NEXT DROP TICKS R> - ;
PIC1 S-H ! DUP S-WIDE ! S-W ! S-FROM ! 0 S-X ! 0 S-Y !
5 SOURCE-ROW ROW1 ! 6 SOURCE-ROW ROW2 ! 81 DEEPER ! 168 BOX-W ! 0 SAMPLE-X ! 1C71 X-STEP !
CR ." SMOOTH-TICKS " ' SMOOTH-PLAIN SMOOTH-SPEED . ' SMOOTH-NATIVE SMOOTH-SPEED . CR
5 10 LSHIFT Y-AT ! ." NEAREST-TICKS " ' NEAREST-PLAIN SMOOTH-SPEED . ' NEAREST-NATIVE SMOOTH-SPEED . CR
2200 BUFFER UNIT-PIXELS
: UNIT-RAMP ( -- ) UNIT-PIXELS 880 FOR R@ 13F73471 * FF000000 OR OVER ! 4 + NEXT DROP ;
: RAW-NEAREST ( to -- ) NEAREST-ROW-ARGS NEAREST-FAST ;
: RAW-SMOOTH ( to -- ) SMOOTH-ROW-ARGS SMOOTH-FAST ;
: UNIT-ARGS ( -- )
  UNIT-PIXELS S-FROM ! 440 DUP S-W ! S-WIDE ! 2 S-H ! 0 S-X ! 0 S-Y !
  0 Y-AT ! 38000 SAMPLE-X ! 10000 X-STEP ! 435 BOX-W !
  UNIT-PIXELS ROW1 ! UNIT-PIXELS 1100 + ROW2 ! 8C DEEPER ! ;
: UNIT-TEST ( -- )
  FULL PART BOX-W @ 2 + FOR FF104365 OVER ! 4 + SWAP FF104365 OVER ! 4 + SWAP NEXT 2DROP
  FULL RAW-NEAREST PART NEAREST-NATIVE FULL PART BOX-W @ 2 + FOR ?SAME NEXT 2DROP
  FULL RAW-SMOOTH PART SMOOTH-NATIVE FULL PART BOX-W @ 2 + FOR ?SAME NEXT 2DROP ;
: TRANSLUCENT ( -- )
  70301800 UNIT-PIXELS E00 + ! 0 UNIT-PIXELS E08 + ! 0 UNIT-PIXELS 1F18 + ! ;
UNIT-RAMP UNIT-ARGS 0 BAD ! UNIT-TEST TRANSLUCENT UNIT-TEST
0 DEEPER ! UNIT-TEST 1 BOX-W ! UNIT-TEST ." UNIT-ROWS " BAD @ . CR
UNIT-RAMP UNIT-ARGS ." UNIT-COPY-TICKS " ' RAW-NEAREST SMOOTH-SPEED . ' NEAREST-NATIVE SMOOTH-SPEED . CR
." UNIT-SMOOTH-TICKS " ' RAW-SMOOTH SMOOTH-SPEED . ' SMOOTH-NATIVE SMOOTH-SPEED . CR
2000 BUFFER TR-PIXELS
: TR-FILL ( -- )
  TR-PIXELS 200 FOR
    R@ 1- DUP 7 AND
    DUP 0 = IF DROP 00123456 ELSE
    DUP 1 = IF DROP 0 ELSE
    DUP 2 = IF DROP FF112233 ELSE
    DUP 3 = IF DROP 80402010 ELSE
    DUP 4 = IF DROP 01010101 ELSE
    DUP 5 = IF DROP FE804020 ELSE
    DUP 6 = IF DROP 7F305070 ELSE DROP 40102030 THEN THEN THEN THEN THEN THEN THEN
    SWAP DROP OVER ! 4 +
  NEXT DROP ;
: CHK-TR-N ( sx step w -- )
  BOX-W ! X-STEP ! SAMPLE-X !
  FULL PART BOX-W @ 2 + FOR R@ 1234567 * 88000000 OR DUP >R OVER ! 4 + SWAP R> OVER ! 4 + SWAP NEXT 2DROP
  FULL NEAREST-PLAIN PART NEAREST-NATIVE FULL PART BOX-W @ 2 + FOR ?SAME NEXT 2DROP ;
: CHK-TR-S ( sx step w deeper -- )
  DEEPER ! BOX-W ! X-STEP ! SAMPLE-X !
  FULL PART BOX-W @ 2 + FOR R@ 1234567 * 88000000 OR DUP >R OVER ! 4 + SWAP R> OVER ! 4 + SWAP NEXT 2DROP
  FULL SMOOTH-PLAIN PART SMOOTH-NATIVE FULL PART BOX-W @ 2 + FOR ?SAME NEXT 2DROP ;
: CHECK-TRANSLUCENT-ROWS ( -- )
  TR-FILL TR-PIXELS S-FROM ! 100 DUP S-W ! S-WIDE ! 2 S-H ! 0 S-X ! 0 S-Y !
  0 Y-AT ! TR-PIXELS ROW1 ! TR-PIXELS 400 + ROW2 !
  \\ 1:1 contiguous and scaled translucent NEAREST across all widths
  0 10000 0 CHK-TR-N  0 10000 1 CHK-TR-N  0 10000 3 CHK-TR-N  0 10000 4 CHK-TR-N  0 10000 5 CHK-TR-N  10000 10000 7F CHK-TR-N
  0 14000 1 CHK-TR-N  0 14000 4 CHK-TR-N  0 14000 5 CHK-TR-N  8000 8000 97 CHK-TR-N
  \\ Translucent SMOOTH across all widths, dy=0, dy=81, ROW1=ROW2
  0 8000 0 81 CHK-TR-S  0 8000 1 81 CHK-TR-S  0 8000 3 81 CHK-TR-S  0 8000 4 81 CHK-TR-S  0 8000 5 81 CHK-TR-S  12345 9ABC 97 81 CHK-TR-S
  12345 9ABC 97 0 CHK-TR-S  TR-PIXELS ROW2 ! 12345 9ABC 97 81 CHK-TR-S
  \\ All-transparent span early exit in SMOOTH-FAST-V
  TR-PIXELS 800 ERASE TR-PIXELS 400 + ROW2 !
  12345 9ABC 97 81 CHK-TR-S  12345 9ABC 97 0 CHK-TR-S ;
0 BAD ! CHECK-TRANSLUCENT-ROWS ." TR-ROWS " BAD @ . CR

\\ G-ROW-FAST vs G-ROW-PLAIN (vertical opaque, translucent, alpha=0, diagonal, negative gx, clamping, LUT cache)
: G-TEST-LUT ( -- )
  COLORS GRAD-LUT !
  100 FOR R@ 1- DUP 7 AND
    DUP 0 = IF DROP 00112233 ELSE
    DUP 1 = IF DROP 0 ELSE
    DUP 2 = IF DROP FF102030 ELSE
    DUP 3 = IF DROP 80402010 ELSE
    DUP 4 = IF DROP 01010101 ELSE
    DUP 5 = IF DROP FE804020 ELSE
    DUP 6 = IF DROP 7F305070 ELSE DROP FFAA5511 THEN THEN THEN THEN THEN THEN THEN
    OVER 8 * + SWAP 4 * COLORS + !
  NEXT ;
: CHK-GROW ( t gx w -- )
  BOX-W ! G-X ! >R
  FULL PART BOX-W @ 2 + FOR R@ 9E3779B1 * 88000000 OR DUP >R OVER ! 4 + SWAP R> OVER ! 4 + SWAP NEXT 2DROP
  FULL R@ G-ROW-PLAIN  PART R> G-ROW-NATIVE
  FULL PART BOX-W @ 2 + FOR ?SAME NEXT 2DROP ;
CREATE T-GRAD 1 , 0 , 3 , 03E803E8 , 00112233 , 0 , 80445566 , C350 , FF778899 , 186A0 ,
CREATE T-GLIST 6 , 4 , 4 , 38 , 28 , 0 , T-GRAD , F000A ,
: CHK-GRADED-CACHE ( -- )
  T-GLIST 'LIST ! 1 N# !
  ['] G-ROW-PLAIN 'G-ROW ! ['] ROW-BACK-PLAIN 'ROW-BACK !
  FULL 100 40 30 0 0 PAINT-TO
  ['] G-ROW-NATIVE 'G-ROW ! ['] ROW-BACK-FAST 'ROW-BACK !
  PART 100 40 30 0 0 PAINT-TO
  FULL PART C00 FOR ?SAME NEXT 2DROP
  \\ Second call hits LUT cache; then mutate middle stop in-place and verify cache invalidates!
  PART 100 40 30 0 0 PAINT-TO
  FULL PART C00 FOR ?SAME NEXT 2DROP
  40AABBCC T-GRAD 18 + !
  ['] G-ROW-PLAIN 'G-ROW ! ['] ROW-BACK-PLAIN 'ROW-BACK !
  FULL 100 40 30 0 0 PAINT-TO
  ['] G-ROW-NATIVE 'G-ROW ! ['] ROW-BACK-FAST 'ROW-BACK !
  PART 100 40 30 0 0 PAINT-TO
  FULL PART C00 FOR ?SAME NEXT 2DROP
  \\ Evict > 8 distinct gradients through the 8-slot cache
  A FOR
    R@ 111111 * T-GRAD 10 + !
    ['] G-ROW-PLAIN 'G-ROW ! FULL 100 40 30 0 0 PAINT-TO
    ['] G-ROW-NATIVE 'G-ROW ! PART 100 40 30 0 0 PAINT-TO
    FULL PART C00 FOR ?SAME NEXT 2DROP
  NEXT ;
: CHECK-GRADIENT ( -- )
  G-TEST-LUT
  \\ Vertical: alpha=0 (idx 0,1), opaque (idx 2,7), translucent (idx 3,4,5,6), out-of-range clamps
  0 0 11 CHK-GROW  10000 0 11 CHK-GROW  20000 0 11 CHK-GROW  30000 0 11 CHK-GROW
  40000 0 11 CHK-GROW  50000 0 11 CHK-GROW  60000 0 11 CHK-GROW  -50000 0 11 CHK-GROW  1200000 0 11 CHK-GROW
  20000 0 0 CHK-GROW  20000 0 1 CHK-GROW  20000 0 4 CHK-GROW  20000 0 7 CHK-GROW  20000 0 8 CHK-GROW  20000 0 168 CHK-GROW
  30000 0 0 CHK-GROW  30000 0 1 CHK-GROW  30000 0 4 CHK-GROW  30000 0 7 CHK-GROW  30000 0 168 CHK-GROW
  \\ Diagonal: positive/negative gx, clamping at both ends, all widths, huge |gx| fallback
  -20000 34567 168 CHK-GROW  1040000 -34567 168 CHK-GROW  0 10000 1 CHK-GROW  0 10000 3 CHK-GROW
  0 10000 4 CHK-GROW  0 10000 5 CHK-GROW  0 10000 15 CHK-GROW  0 20000000 10 CHK-GROW  0 -20000000 10 CHK-GROW
  CHK-GRADED-CACHE ;
0 BAD ! CHECK-GRADIENT ." GRADIENT-CHECK " BAD @ . CR

\\ ROW-BACK-FAST vs ROW-BACK-PLAIN (all-FF, all-00, mixed, non-FF front alpha preservation)
: CFILL ( a n c -- ) ROT ROT FOR 2DUP C! 1+ NEXT 2DROP ;
: CHK-ROWBACK ( w -- )
  BOX-W !
  FULL PART BOX-W @ 2 + FOR R@ 13579BDF * 77000000 OR DUP >R OVER ! 4 + SWAP R> OVER ! 4 + SWAP NEXT 2DROP
  ROW-WAS BOX-W @ 2 + FOR R@ 2468ACE1 * 55000000 OR OVER ! 4 + NEXT DROP
  FULL ROW-WAS COV BOX-W @ ROW-BACK-PLAIN
  PART ROW-WAS COV BOX-W @ ROW-BACK-FAST
  FULL PART BOX-W @ 2 + FOR ?SAME NEXT 2DROP ;
: CHECK-ROWBACK ( -- )
  COV 170 FF CFILL  0 CHK-ROWBACK 1 CHK-ROWBACK 4 CHK-ROWBACK 7 CHK-ROWBACK 168 CHK-ROWBACK
  COV 170 ERASE     1 CHK-ROWBACK 4 CHK-ROWBACK 7 CHK-ROWBACK 168 CHK-ROWBACK
  170 FOR R@ 1- DUP 9 MOD
    DUP 0 = IF DROP 0 ELSE DUP 1 = IF DROP FF ELSE DUP 2 = IF DROP 1 ELSE
    DUP 3 = IF DROP 7F ELSE DUP 4 = IF DROP 80 ELSE DUP 5 = IF DROP FE ELSE
    OVER FF AND THEN THEN THEN THEN THEN THEN
    SWAP COV + C! NEXT
  0 CHK-ROWBACK 1 CHK-ROWBACK 2 CHK-ROWBACK 3 CHK-ROWBACK 4 CHK-ROWBACK 5 CHK-ROWBACK 7 CHK-ROWBACK 8 CHK-ROWBACK 168 CHK-ROWBACK ;
0 BAD ! CHECK-ROWBACK ." ROWBACK-CHECK " BAD @ . CR

\\ SHADE-SCALE-FAST vs SHADE-SCALE
VARIABLE SH-F  VARIABLE SH-W
: CHECK-SHADE-SCALE ( -- )
  170 FOR R@ 1- DUP FF AND SWAP ROW-WAS + C! NEXT
  6 FOR
    R@ 1- DUP 0 = IF DROP 0 ELSE DUP 1 = IF DROP 1 ELSE DUP 2 = IF DROP FF ELSE
    DUP 3 = IF DROP 8000 ELSE DUP 4 = IF DROP FF00 ELSE DROP FFFF THEN THEN THEN THEN THEN SH-F !
    7 FOR
      R@ 1- DUP 0 = IF DROP 0 ELSE DUP 1 = IF DROP 1 ELSE DUP 2 = IF DROP 7 ELSE
      DUP 3 = IF DROP 8 ELSE DUP 4 = IF DROP 9 ELSE DUP 5 = IF DROP 11 ELSE DROP 168 THEN THEN THEN THEN THEN THEN SH-W !
      COV 170 5A CFILL  PART 170 5A CFILL
      ROW-WAS COV SH-F @ SH-W @ SHADE-SCALE
      ROW-WAS PART SH-F @ SH-W @ SHADE-SCALE-FAST
      170 FOR R@ 1- DUP COV + C@ SWAP PART + C@ = 0= IF 1 BAD +! THEN NEXT
    NEXT
  NEXT ;
0 BAD ! CHECK-SHADE-SCALE ." SHADE-SCALE-CHECK " BAD @ . CR` : ''}
CREATE INVISIBLE
8 , 0 , 0 , 0 , 0 , 0 , PART , 100 ,
8 , 0 , 0 , 0 , 0 , 80 , PART , 100 ,
1 , 0 , 0 , 2 , 1 , FF0000 , 0 , 0 ,
9 , 0 , 0 , 0 , 0 , 0 , 0 , 0 ,
9 , 0 , 0 , 0 , 0 , 0 , 0 , 0 ,
1 , 1 , 0 , 1 , 1 , FF00 , 0 , 0 ,
: TWO-PIXELS ( list n dst -- ) >R N# ! 'LIST ! R> 8 2 1 0 0 PAINT-TO ;
INVISIBLE 6 FULL TWO-PIXELS  INVISIBLE A0 + 1 PART TWO-PIXELS
0 BAD ! FULL PART ?SAME ?SAME 2DROP ." INVISIBLE " BAD @ . CR
CREATE BOUNDED-GROUP
1 , 0 , 0 , 8 , 1 , 00204060 , 0 , 0 ,
8 , 0 , 0 , 0 , 0 , 80 , PART , 100 ,
8 , 0 , 0 , 0 , 0 , 40 , PART , 100 ,
1 , 3 , 0 , 2 , 1 , 00F02020 , 0 , 0 ,
9 , 0 , 0 , 0 , 0 , 0 , 0 , 0 ,
9 , 0 , 0 , 0 , 0 , 0 , 0 , 0 ,
: BOUNDED-TEST ( -- )
  BOUNDED-GROUP 'LIST ! 6 N# ! FULL 20 8 1 0 0 PAINT-TO
  FF604020 FF2020F0 40 MIX2 FF604020 SWAP 80 MIX2
  8 FOR FULL R@ 1- 4 * + @ R@ 1- 3 5 WITHIN IF OVER ELSE FF604020 THEN = 0= IF 1 BAD +! THEN NEXT DROP ;
0 BAD ! BOUNDED-TEST ." BOUNDED-GROUP " BAD @ . CR
CREATE PARTIAL-PAPER 1 , 0 , 0 , 1 , 1 , 00FF00 , 0 , 0 ,
0 FULL ! 0 FULL 4 + ! PARTIAL-PAPER 1 FULL TWO-PIXELS
FULL @ FF00FF00 = FULL 4 + @ -1 = AND . ." PARTIAL-PAPER " CR
DATA 4 + DATA @ 0 FONT+ DROP
CREATE AB 41 C, 0 C, 4F C, 0 C, 42 C, 0 C,
CREATE FONT-LIST2 2 C, 0 C, 64 C, 0 C, 0 , 0 , 0 , 0 , 0 , AB , 3 ,  FONT-LIST2 'LIST !
1 SHOT FULL DUMP-IT  41 0 64 ADVANCE . 4F 0 64 ADVANCE . 0 64 RISE . 0 64 TALL-AS . ." WIDE" CR
DATA ${hex(end)} + ${hex(EMOJIS.length)} EMOJI+ . 1F680 EMOJI# . 1F600 EMOJI# . 41 EMOJI# . ." EMOJIS" CR
CREATE EM2 0 C, F0 C, 1 C, F0 C,  CREATE EMOJI-LIST 2 C, 0 C, 20 C, 0 C, 0 , 0 , 0 , 0 , 0 , EM2 , 2 ,  EMOJI-LIST 'LIST !
1 SHOT FULL DUMP-IT  0 20 TALL-AS . ." EMOJI-AT" CR
BYE`, Buffer.concat([data, pad, ...PICS.map(p => p.b), EMOJIS]), 180000);   // beside the other two, the js machine may need more than 90 s
  if (arm) say('native opacity rows match scalar mix and copy', /OPACITY-ROWS 0\s/.test(out));
  say('uncovered paper pixels still clear to white', /-1 PARTIAL-PAPER\s/.test(out));
  say('nested bounded opacity group matches scalar composition', /BOUNDED-GROUP 0\s/.test(out));
  say('nested invisible group leaves backdrop and following sibling intact', /INVISIBLE 0\s/.test(out));
  const [b, all, pics, f1, e1] = pixels(out), ppm = (n, p) => p && fs.writeFileSync(`${DIR}/${cpu}-${n}.ppm`, Buffer.concat([Buffer.from(`P6 ${W} ${H} 255\n`), Buffer.from([...p].filter((_, i) => i % 4 < 3))]));
  ppm('all', all); ppm('pictures', pics); ppm('font', f1);
  if (!f1) return say(cpu + ' ran to the end', false, out.slice(-400).replace(/[0-9A-F]{60,}/g, '..'));
  const ref = boxes(BOXES), off = b.findIndex((x, i) => x !== ref[i]);
  say(cpu + ' boxes, cut at all edges', off < 0, `pixel ${(off >> 2) % W},${off / 4 / W | 0}`);
  say(cpu + ' letters drawn', all.filter((x, i) => x !== b[i]).length > 5000 && all.every((x, i) => i % 4 < 3 || x === 255));
  say(cpu + ` ${PARTS.length} parts and tiles are the same as the whole, nothing beside them touched`, /PARTS 0 /.test(out), out.match(/PARTS.*/)?.[0]);
  { const want = pictures(), off = pics.findIndex((x, i) => x !== want[i]); fs.writeFileSync(`${DIR}/want.ppm`, Buffer.concat([Buffer.from(`P6 ${W} ${H} 255\n`), Buffer.from([...want].filter((_, i) => i % 4 < 3))]));
    say(cpu + ' pictures: nearest, smooth, cut to fill, whole, half there, none', off < 0, `pixel ${(off >> 2) % W},${off / 4 / W | 0}: ${pics.subarray(off & -4, (off & -4) + 4).join()} ${want.subarray(off & -4, (off & -4) + 4).join()}`); }
  say(cpu + ' parts with pictures are the same as the whole', /PICTURES 0 /.test(out), out.match(/PICTURES.*/)?.[0]);
  if (arm) {
    say('arm opacity detects a translucent pixel in every lane', /ALPHA-CHECK 0 /.test(out), out.match(/ALPHA-CHECK.*/)?.[0]);
    say('arm fast blending is the plain one', /MIXED 0 /.test(out), out.match(/MIXED.*/)?.[0]);
    say('arm rounded fills, borders and all corner masks match Forth', /COVER-CHECK 0 /.test(out), out.match(/COVER-CHECK.*/)?.[0]);
    say('arm contiguous opacity fast paths match the native sampler, including translucent fallback', /UNIT-ROWS 0 /.test(out), out.match(/UNIT-ROWS.*/)?.[0]);
    say('arm translucent NEAREST and SMOOTH match plain Forth bit-exact', /TR-ROWS 0 /.test(out), out.match(/TR-ROWS.*/)?.[0]);
    say('arm G-ROW-FAST and gradient LUT cache match plain Forth bit-exact', /GRADIENT-CHECK 0 /.test(out), out.match(/GRADIENT-CHECK.*/)?.[0]);
    say('arm ROW-BACK-FAST matches plain Forth bit-exact', /ROWBACK-CHECK 0 /.test(out), out.match(/ROWBACK-CHECK.*/)?.[0]);
    say('arm SHADE-SCALE-FAST matches plain Forth bit-exact', /SHADE-SCALE-CHECK 0 /.test(out), out.match(/SHADE-SCALE-CHECK.*/)?.[0]);
    for (const name of ['SMOOTH', 'NEAREST', 'OPACITY', 'UNIT-COPY', 'UNIT-SMOOTH']) {
      const timing = new RegExp(`${name}-TICKS ([0-9A-F]+) ([0-9A-F]+)`).exec(out);
      if (timing) console.log(`arm ${name.toLowerCase()} row benchmark (plain/native):`, timing.slice(1).map(s => parseInt(s, 16)).join(' / '), 'ticks');
    }
  }
  const dark = (x, y) => f1[(y * W + x) * 4];                   // the base line is at 80
  say(cpu + ' a TrueType font: block', dark(9, 40) === 255 && dark(10, 40) === 0 && dark(59, 40) === 0 && dark(60, 40) === 255 && dark(30, 9) === 255 && dark(30, 10) === 0 && dark(30, 79) === 0 && dark(30, 80) === 255);
  say(cpu + ' a TrueType font: curves with a hole', dark(72, 2) === 255 && dark(110, 10) === 0 && dark(110, 40) === 255 && dark(91, 40) === 0);
  say(cpu + ' a TrueType font: widths', /46 50 50 64 WIDE/.test(out), out.match(/.*WIDE/)?.[0]);
  say(cpu + ' emoji: the file is taken, each is found by its code', /-1 1 0 -1 EMOJIS/.test(out), out.match(/.*EMOJIS/)?.[0]);
  { const top = (parseInt(out.match(/(\S+) EMOJI-AT/)?.[1], 16) - 32) >> 1, at = (x, y) => e1 ? [...e1.subarray(((top + y) * W + x) * 4, ((top + y) * W + x) * 4 + 3)].join() : '';
    let off = -1; for (let i = 0; i < 64 * 32 && off < 0; i++) { const x = i & 63, y = i >> 6; if (at(x < 32 ? 4 + x : 12 + x, y) !== (x < 32 ? EMOJI1(x, y) : [0, 255, 0]).join()) off = i; }   // each 40 wide
    say(cpu + ' emoji: two in a row, as large as the letters, 1.25 em apart, pixel for pixel', top >= 0 && off < 0, `pixel ${off & 63},${off >> 6}: ${at(off & 63, off >> 6)}`); }
  return all.toString('latin1') + f1.toString('latin1');
}
fs.writeFileSync(DIR + '/list.fth', LAYOUT);

// --- web/view.fth with a page made up here: a row of 20 CSS pixels for each number; row i is the link i of the page ---
fs.writeFileSync(DIR + '/nofiles.fth', 'HEX : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;\n: INCLUDED 2DROP ;  VARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : FOUND 2DROP 0 ;  : PARENT ;  : LOOKUP ;  : FETCH ;\n');
fs.writeFileSync(DIR + '/rows.fth', `HEX NATIVE-ON
${PICTURE_LAYOUT}
CREATE WINDOW-SHAPE 9 , 10 ,
VARIABLE ZOOM  VARIABLE CSS-W  VARIABLE LAID# 0 LAID# !  VARIABLE OVER# 0 OVER# !  VARIABLE #STUCK 0 #STUCK !  VARIABLE EYE-Y  VARIABLE EYE-H  : STUCK-AT 0 ;  : STUCK-BY ;  : BURIED? DROP 0 ;
: ROW ( -- n ) 14 ZOOM @ * ;   : #ROWS 100 ;
: LAYOUT CSS-W ! 1 LAID# +! WEB-END PAINT-END ! ;   : PAGE-H #ROWS ROW * ;   : PAGE-W CSS-W @ ZOOM @ * ;
CREATE RECS 80 40 * ALLOT   CREATE NUMS #ROWS 6 * ALLOT   VARIABLE REC>
: DIGITS ( i -- a ) DUP 6 * NUMS + >R  DUP 8 RSHIFT F AND 41 + R@ C!  DUP 4 RSHIFT F AND 41 + R@ 2 + C!  F AND 41 + R@ 4 + C!  R> ;
: CELL+! ( n -- ) REC> @ !  4 REC> +! ;
: A-ROW ( i -- ) \\ a box over the whole width in its own color, and a word
  1 CELL+! 0 CELL+! DUP ROW * CELL+! PAGE-W CELL+! ROW CELL+! DUP 112233 * FFFFFF AND 808080 OR CELL+! 0 CELL+! 0 CELL+!
  10 ZOOM @ * 10 LSHIFT 2 + CELL+! DUP 7 AND 14 * ZOOM @ * CELL+! DUP ROW * CELL+! 0 CELL+! 0 CELL+! 0 CELL+! DIGITS CELL+! 3 CELL+! ;
: PAINT-LIST ( y h -- a n ) RECS REC> !  OVER + 1- ROW / #ROWS 1- MIN SWAP ROW / SWAP
  BEGIN 2DUP > 0= WHILE OVER A-ROW SWAP 1+ SWAP REPEAT 2DROP  RECS REC> @ OVER - 5 RSHIFT ;
: NTH-LINK ( i -- node | 0 ) 1+ #NODES @ 1- FOR #NODES @ R@ - DUP TAG-OF T a = IF SWAP 1- SWAP OVER 0= IF NIP R> DROP EXIT THEN THEN DROP NEXT DROP 0 ;
: LINK-AT-XY ( x y -- node | 0 ) ROW / SWAP 64 ZOOM @ * < IF NTH-LINK ELSE DROP 0 THEN ;
: NO-PICTURES ;  : PICTURE-NEXT 2DROP 0 ;  : GET-MINE ;  : PICTURE-DONE ;  : MAX! DUP @ ROT MAX SWAP ! ;  : SIZES 0 ;  : FOR-BOXES DROP ;  : Y-OF ;  : X-OF ;  : W-OF ;  : H-OF ;  : END-OF ;  : KIND-OF ;  : REC-H ;  : NODE-AT ;  VARIABLE 'REDRAW      \\ for pictures.fth
: BESIDE? DROP 0 ;  : TREE-BESIDE ;  : OTHER-BASE ;  : ALONE-NOW ;  : NO-TWIN 0 TWIN ! ;  : SETTLED 0 TWIN ! ;                  \\ for get.fth
VARIABLE LAYOUTS  VARIABLE D-DIRTY  VARIABLE 'RELAY  VARIABLE 'ANCHOR  : D-CHANGED? 0 ;  : D-UPDATE ;  : D-AGAIN ;                        \\ for change.fth
: NODE-Y ( node -- y ) 0 SWAP FOR R@ TAG-OF T a = IF 1+ THEN NEXT 1- 0 MAX ROW * ;
NATIVE-OFF
`);
const A = '<title>A</title>' + Array.from({ length: 256 }, (_, i) => `<a id=r${i} href="${i === 3 ? "#r100" : i === 5 ? "http://gone.test/x" : i === 6 ? "mailto:x" : "/b" + i}">x</a>`).join('\n');
async function view(cpu) {
  const out = await run(cpu, 'view', [DIR + '/nofiles.fth', 'web/url.fth', 'web/html.fth', 'web/text.fth', 'web/letters.fth', DIR + '/rows.fth', 'web/paint.fth', ...cpu === 'arm' ? ['web/paint64.fth'] : [], 'web/view.fth'], `
${cpu !== 'js' ? 'VARIABLE TICKS0 : TICKS 1000 TICKS0 +! TICKS0 @ ; F4240 CONSTANT HZ' : ''}
: GET-IT ( url u -- a u ) 2DUP ADDRESS! URL-PARSE 2DROP  URL-HOST DROP S" gone" SAME? IF S" nobody there" CANNOT THEN  DATA 4 + DATA @ ;  ' GET-IT 'GET !
3000000 CONSTANT STRAIGHT   VARIABLE BAD   VARIABLE SHOWS 0 SHOWS !
: ?ROW ( a b -- ) GLASS-W FOR 2DUP @ SWAP @ = 0= IF 1 BAD +! THEN 4 + SWAP 4 + SWAP NEXT 2DROP ;
VARIABLE QUICK 0 QUICK !
: ?GLASS ( -- ) 1 SHOWS +!  QUICK @ IF EXIT THEN  STRAIGHT RING-LINE GLASS-W SEEN-H VIEW-X @ VIEW-Y @ PAINT-TO  SEEN-H FOR R@ 1- DUP ROW-AT SWAP RING-LINE * STRAIGHT + ?ROW NEXT
  STRAIGHT RING-LINE PAINT-BAR  BAR-H FOR R@ 1- DUP SEEN-H + ROW-AT SWAP RING-LINE * STRAIGHT + ?ROW NEXT ;
' ?GLASS 'TO-GLASS !
VARIABLE #F 0 #F !   : F# #F @ ;  ' F# 'TOUCH !
: ONCE ( -- ) FINGERS? GLIDE ?SHOW 8 MS ;
: FINGER ( x y -- ) TOUCHES 4 + ! TOUCHES ! 1 #F ! ONCE ;   : UP 0 #F ! ONCE ;   : TAP-AT FINGER UP ;
: TWO ( x y x y -- ) TOUCHES C + ! TOUCHES 8 + ! TOUCHES 4 + ! TOUCHES ! 2 #F ! ONCE ;
: WHERE ( -- ) BASE @ DECIMAL VIEW-X @ . VIEW-Y @ . ZOOM @ . BASE ! PAGE-ADDRESS TYPE ."  bad " BAD @ . CR ;
0 BAD !  S" http://t.test/a" OPEN-URL DROP
' SHOW-CANVAS 'SHOW !  0 LEAVING ! 0 TYPING ! 0 HELD ! 0 SPEED ! USUAL ZOOM ! HAVE-PAGE 0 NOTICE! LAY 0 ARRIVED -1 MORE ! ONCE
DECIMAL
." 1 " WHERE  500 1000 FINGER 500 900 FINGER 503 600 FINGER 500 500 FINGER 500 500 FINGER 150 MS 500 500 FINGER UP ." 2 " WHERE
: SETTLE 400 FOR SPEED @ IF ONCE THEN NEXT ;  1 QUICK !
500 800 FINGER 500 770 FINGER 500 740 FINGER 500 710 FINGER 500 680 FINGER UP VIEW-Y @ DUP 489 > SWAP 600 < . . SETTLE VIEW-Y @ 700 > SPEED @ . . ." GLIDE" CR
500 800 FINGER 500 770 FINGER 500 740 FINGER 500 710 FINGER UP SPEED @ 0 > . 100 800 TAP-AT SPEED @ . VIEW-Y @ 900 > . ." STOPPED " WHERE
0 VIEW-Y ! 500 800 FINGER UP 400 SPEED ! 500 800 FINGER HELD @ 5 = . VIEW-Y @ 500 770 FINGER 500 710 FINGER 500 650 FINGER VIEW-Y @ SWAP - DUP 95 > SWAP 193 < . . UP ." CAUGHT" CR 0 SPEED !
0 QUICK !
HEX C7 DO-KEY ONCE ." 3 " WHERE  CF DO-KEY ONCE ." 4 " WHERE  D0 DO-KEY ONCE ." 5 " WHERE  C9 DO-KEY ONCE ." 6 " WHERE  C8 DO-KEY ONCE ." 7 " WHERE DECIMAL
756 1850 TAP-AT 540 1852 TAP-AT ." 8 " WHERE  756 1850 TAP-AT 180 1852 TAP-AT ." 9 " WHERE
HEX C7 DO-KEY DECIMAL 100 210 TAP-AT ." 10 " WHERE HEX C7 DO-KEY DECIMAL
300 600 300 1200 TWO 300 500 300 1300 TWO SCALE @ . ." PINCHED" CR 1 #F ! ONCE 300 100 FINGER UP ." 11 " WHERE
500 500 FINGER 100 500 FINGER 90 500 FINGER 100 MS UP ." 12 " WHERE  300 600 300 1400 TWO 300 900 300 910 TWO UP ." 13 " WHERE  300 600 300 1200 TWO 300 700 300 1100 TWO UP ." 14 " WHERE  300 600 300 1000 TWO 300 500 300 1100 TWO UP ." 14b " WHERE
VIEW-Y @ 10 60 * - NEGATE 45 + 100 SWAP TAP-AT ." 15 " WHERE  108 1850 TAP-AT ." 16 " WHERE
HEX C7 DO-KEY DECIMAL 100 330 TAP-AT NOTICE @ . BAR-H . ." 17 " WHERE  100 1720 TAP-AT NOTICE @ . ." 18 " WHERE  100 390 TAP-AT NOTICE @ . ." 19 " WHERE
540 1850 TAP-AT BAR-H . ." 20 " WHERE  1160 DUP 120 + 3 128 * + 60 + CONSTANT ROW4 DROP
: KEYP ( c -- ) 40 FOR DUP KEYS-AT R@ 1- + C@ = IF R@ 1- 10 /MOD 128 * 1160 + 120 + 60 + SWAP 108 * 50 + SWAP TAP-AT THEN NEXT DROP ;
: TEXTP ( a u -- ) FOR COUNT KEYP NEXT DROP ;
S" t.testx/z" TEXTP  700 1860 TAP-AT 324 1860 TAP-AT S" Q" TEXTP  TYPED-ADDRESS TYPED-N @ TYPE SPACE ." TYPED " CR 1000 1860 TAP-AT TYPING @ . ." 21 " WHERE
108 1850 TAP-AT ." 22 " WHERE 1000 1850 TAP-AT LEAVING @ . SHOWS @ 30 > . ." LEFT " BAD @ . CR BYE
`, Buffer.concat([Buffer.from(new Uint32Array([A.length]).buffer), Buffer.from(A)]));
  fs.writeFileSync(DIR + '/' + cpu + '-view.txt', out); 
  const p = (n, x, y, z, page) => n + ' ' + x + ' ' + y + ' ' + z + ' ' + page, a = 'http://t.test/a', b = 'http://t.test/b';
  const lines = out.replace(/ bad 0 *$/gm, '').split('\n').map(x => x.trimEnd()), has = (what, ...want) => { const w = want.filter(x => !lines.includes(x)); say(cpu + ' view: ' + what, !w.length, w.join(' | ') + '\n' + out.slice(-2500)); };
  has('a finger takes the page along', p(2, 0, 400, 3, a)); has('it glides on and stops', '-1 -1 0 -1 GLIDE');
  say(cpu + ' view: a finger stops it and opens nothing', /^-1 0 -1 STOPPED .*t.test\/a bad/m.test(out), out.slice(-2500));
  has('and may take it along', '-1 -1 -1 CAUGHT');
  has('Home, End and not beyond, page up, up', p(3, 0, 0, 3, a), p(4, 0, 13584, 3, a), p(5, 0, 13584, 3, a), p(6, 0, 11888, 3, a), p(7, 0, 11768, 3, a)); has('Down and Up in the menu', p(8, 0, 13464, 3, a), p(9, 0, 11768, 3, a));
  has('a link to a #part', p(10, 0, 6000, 3, a)); has('two fingers zoom, around the place between them', '87381 PINCHED', p(11, 100, 300, 4, a), p(12, 110, 300, 4, a), p(13, 0, 0, 2, a), p(14, 0, 0, 2, a), p('14b', 0, 400, 3, a));
  has('a link, Back, and the place there', p(15, 0, 0, 3, b + 10), p(16, 0, 399, 3, a)); has('what went wrong, and on', '2 216 ' + p(17, 0, 0, 3, a), '0 ' + p(18, 0, 0, 3, a), '2 ' + p(19, 0, 0, 3, a));
  has('an address from the keyboard', '760 ' + p(20, 0, 0, 3, a), 't.testx/Q TYPED', '0 ' + p(21, 0, 0, 3, 'https://t.testx/Q'), p(22, 0, 0, 3, a)); has('Close; the glass always shows what PAINT-TO draws', '-1 -1 LEFT 0');
}
if (require.main === module) Promise.all((process.argv.length > 2 ? process.argv.slice(2) : ['js', 'arm', 'x86']).map(c => Promise.all([test(c), c === 'x86' ? 0 : view(c)]).then(r => r[0]))).then(r => {
  if (r.length > 1) say('all machines give the same pixels', r.every(x => x && x === r[0]));
  console.log(bad ? bad + ' failed' : 'all passed'); process.exit(bad ? 1 : 0); });
