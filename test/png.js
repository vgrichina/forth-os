#!/usr/bin/env node
// web/png.fth: pictures made here in each kind, depth and filter, and smaller, and damaged ones. Run ./build.sh first.
//   png.js [js|arm|x86 ..]     without: all, beside each other
const zlib = require('zlib'), fs = require('fs'), { run, DIR } = require('./paint.js');
process.chdir(__dirname + '/..');
let seed = 5, bad = 0; const rnd = n => (seed = seed * 1103515245 + 12345 & 0x7FFFFFFF, (seed >> 8) % n), hex = n => n.toString(16).toUpperCase();
const be = n => { const b = Buffer.alloc(4); b.writeUInt32BE(n >>> 0); return b; }, le = n => { const b = Buffer.alloc(4); b.writeInt32LE(n); return b; };
const crc = b => { let c = -1; for (const x of b) { c ^= x; for (let k = 0; k < 8; k++) c = c & 1 ? c >>> 1 ^ 0xEDB88320 : c >>> 1; } return ~c >>> 0; };
const part = (name, data) => { const b = Buffer.concat([Buffer.from(name, 'latin1'), data]); return Buffer.concat([be(data.length), b, be(crc(b))]); };
const SIG = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), LANES = { 0: 1, 2: 3, 3: 1, 4: 2, 6: 4 };

// a picture: w h kind depth, samples (one number eah), palette [r, g, b, a], key; filter 0..4 or 5: another for each row
function make({ w, h, kind, depth, filter = 5, pieces = 1, extra = [], lace = 0, level = 6, smooth }) {
  const lanes = LANES[kind], most = 2 ** depth, n = Math.min(most, kind === 3 ? 1 + rnd(most) : most), s = [];
  for (let i = 0; i < w * h * lanes; i++) s.push(smooth ? (i / lanes + (i / lanes / w) * 3 + i % lanes * 40 | 0) % n : rnd(3) ? rnd(n) : s[i - lanes] ?? 0);
  const palette = kind === 3 && Array.from({ length: n }, () => [rnd(256), rnd(256), rnd(256), 255]), opaque = palette && rnd(n + 1);
  if (palette) palette.slice(0, opaque).forEach(p => p[3] = rnd(256));
  const key = (kind === 0 || kind === 2) && rnd(2) && s.slice(0, lanes), bpp = Math.ceil(lanes * depth / 8), rows = [];
  // all of it, or seven pictures of some of the pixels
  for (const [x0, y0, dx, dy] of lace ? [[0, 0, 8, 8], [4, 0, 8, 8], [0, 4, 4, 8], [2, 0, 4, 4], [0, 2, 2, 4], [1, 0, 2, 2], [0, 1, 1, 2]] : [[0, 0, 1, 1]]) for (let y = y0, pw = Math.ceil((w - x0) / dx), size = Math.ceil(pw * lanes * depth / 8), up = Buffer.alloc(size); y < h && size; y += dy) {
    const row = Buffer.alloc(size), f = filter > 4 ? rnd(5) : filter, out = Buffer.alloc(size + 1); out[0] = f;
    for (let i = 0; i < pw * lanes; i++) { const v = s[(y * w + x0 + (i / lanes | 0) * dx) * lanes + i % lanes]; if (depth === 16) row.writeUInt16BE(v, i * 2); else row[i * depth >> 3] |= v << 8 - depth - i * depth % 8; }
    for (let i = 0; i < size; i++) { const a = i < bpp ? 0 : row[i - bpp], b = up[i], c = i < bpp ? 0 : up[i - bpp], p = a + b - c, d = [p - a, p - b, p - c].map(Math.abs);
      out[i + 1] = row[i] - [0, a, b, a + b >> 1, d[0] <= d[1] && d[0] <= d[2] ? a : d[1] <= d[2] ? b : c][f]; }
    rows.push(out); up = row; }
  const z = zlib.deflateSync(Buffer.concat(rows), { level }), cut = Array.from({ length: pieces - 1 }, () => rnd(z.length)).sort((a, b) => a - b), at = [0, ...cut, z.length];
  const two = v => Buffer.from([v >> 8, v & 255]);
  const png = Buffer.concat([SIG, part('IHDR', Buffer.concat([be(w), be(h), Buffer.from([depth, kind, 0, 0, lace])])), ...extra, ...palette ? [part('PLTE', Buffer.from(palette.flatMap(p => p.slice(0, 3)))), ...opaque ? [part('tRNS', Buffer.from(palette.slice(0, opaque).map(p => p[3])))] : []] : [],
    ...key ? [part('tRNS', Buffer.concat(key.map(two)))] : [], ...at.slice(1).map((e, i) => part('IDAT', z.subarray(at[i], e))), part('tEXt', Buffer.from('Comment\0made by a test')), part('IEND', Buffer.alloc(0))]);
  const to8 = v => depth === 16 ? v >> 8 : Math.floor(v * 255 / (most - 1));
  const pixel = (x, y) => { const p = s.slice((y * w + x) * lanes, (y * w + x + 1) * lanes); if (kind === 3) return palette[p[0]];
    const a = key && key.every((k, i) => k === p[i]) ? 0 : 255, c = p.map(to8); return kind === 0 ? [c[0], c[0], c[0], a] : kind === 4 ? [c[0], c[0], c[0], c[1]] : kind === 2 ? [...c, a] : c; };
  return { w, h, png, pixel };
}
// what png.fth should make of it for a box
function shown({ w, h, pixel }, bw, bh) {
  const mw = Math.min(bw, w, 0x800), mh = Math.min(bh, h), sums = Array.from({ length: mw * mh }, () => [0, 0, 0, 0, 0]);
  const every = (all, made) => Math.floor(Math.floor(all / made) / 15) + 1, ex = every(w, mw), ey = every(h, mh);
  for (let y = 0; y < h; y += ey) for (let x = 0; x < w; x += ex) { const [r, g, b, a] = pixel(x, y), s = sums[Math.floor(y * mh / h) * mw + Math.floor(x * mw / w)]; [r, g, b].forEach((c, i) => s[i] += a === 255 ? c : Math.floor((c * a + 127) / 255)); s[3] += a; s[4]++; }
  return `${mw} ${mh} ${crc(Buffer.from(sums.flatMap(s => s.slice(0, 4).map(v => Math.floor((v + (s[4] >> 1)) / s[4])))))}`;
}
const cases = [], add = (p, bw, bh, want) => cases.push({ png: p.png, bw, bh, want: want ?? shown(p, bw, bh) });
for (const [kind, depths] of [[0, [1, 2, 4, 8, 16]], [2, [8, 16]], [3, [1, 2, 4, 8]], [4, [8, 16]], [6, [8, 16]]]) for (const depth of depths) for (let filter = 0; filter < 6; filter++) {
  const p = make({ w: 1 + rnd(40), h: 1 + rnd(30), kind, depth, filter, pieces: 1 + rnd(4), level: rnd(10), smooth: rnd(2) });
  add(p, p.w, p.h); add(p, 500, 400); add(p, 1 + rnd(p.w), 1 + rnd(p.h)); add(p, 1 + rnd(50), 1 + rnd(50));
  const q = make({ w: 1 + rnd(filter ? 40 : 9), h: 1 + rnd(filter ? 30 : 9), kind, depth, filter, lace: 1 }); add(q, q.w, q.h); add(q, 1 + rnd(q.w), 1 + rnd(q.h)); }
for (const [w, h] of [[1, 1], [1, 300], [300, 1], [3000, 3], [200, 400]]) { const p = make({ w, h, kind: 6, depth: 8, smooth: 1 }); add(p, 4000, 4000); add(p, 100, 100); add(p, 7, 5); }
const good = cases.length, NO = '0 0 0', some = make({ w: 30, h: 20, kind: 2, depth: 8, pieces: 3 }), idx = make({ w: 30, h: 20, kind: 3, depth: 4 });
const head = (w, h, d, k, ...r) => { const p = Buffer.from(some.png); p.writeUInt32BE(w, 16); p.writeUInt32BE(h, 20); Buffer.from([d, k, ...r]).copy(p, 24); p.writeUInt32BE(crc(p.subarray(12, 29)), 29); return { png: p }; };
const no = p => add(p, 30, 20, NO);
for (const a of [[0, 20, 8, 2, 0, 0, 0], [30, 0, 8, 2, 0, 0, 0], [30, 21, 8, 2, 0, 0, 0], [30, 19, 8, 2, 0, 0, 0], [31, 20, 8, 2, 0, 0, 0], [0x80000000, 20, 8, 2, 0, 0, 0], [0xFFFFFFFF, 0xFFFFFFFF, 8, 2, 0, 0, 0],
  [0x4001, 1, 8, 2, 0, 0, 0], [0x3000, 0x3000, 8, 2, 0, 0, 0], [0x10000, 0x10000, 8, 2, 0, 0, 0], [30, 20, 4, 2, 0, 0, 0], [30, 20, 8, 1, 0, 0, 0], [30, 20, 8, 5, 0, 0, 0], [30, 20, 8, 7, 0, 0, 0], [30, 20, 16, 3, 0, 0, 0], [30, 20, 0, 0, 0, 0, 0], [30, 20, 3, 0, 0, 0, 0], [30, 20, 8, 3, 0, 0, 0], [30, 20, 8, 2, 1, 0, 0], [30, 20, 8, 2, 0, 1, 0], [30, 20, 8, 2, 0, 0, 2]]) no(head(...a));
no({ png: Buffer.alloc(0) }); no({ png: SIG }); no({ png: Buffer.from('<html>not found</html>') }); no({ png: some.png.subarray(0, -12) });
const tail = part('IEND', Buffer.alloc(0)), ihdr = (w, h, d, k) => part('IHDR', Buffer.concat([be(w), be(h), Buffer.from([d, k, 0, 0, 0])])), file = (...p) => ({ png: Buffer.concat([SIG, ...p, tail]) }), z = (...b) => part('IDAT', zlib.deflateSync(Buffer.from(b.flat())));
no(file(ihdr(2, 1, 8, 3), part('PLTE', Buffer.from([1, 2, 3])), z(0, 0, 1)));                                // an index beyond the palette
no(file(ihdr(2, 1, 8, 3), z(0, 0, 0))); no(file(ihdr(2, 1, 8, 3), part('PLTE', Buffer.alloc(0)), z(0, 0, 0))); no(file(ihdr(2, 1, 8, 3), part('PLTE', Buffer.alloc(4)), z(0, 0, 0)));
no(file(ihdr(2, 1, 8, 3), part('PLTE', Buffer.alloc(771)), z(0, 0, 0))); no(file(ihdr(2, 1, 8, 3), part('PLTE', Buffer.alloc(6)), part('tRNS', Buffer.alloc(3)), z(0, 0, 0)));
no(file(ihdr(2, 1, 8, 0), z(5, 0, 0))); no(file(ihdr(2, 1, 8, 0), z(0, 0))); no(file(ihdr(2, 1, 8, 0), z(0, 0, 0, 0))); no(file(ihdr(2, 1, 8, 0), part('tRNS', Buffer.alloc(3)), z(0, 0, 0)));
no(file(ihdr(2, 1, 8, 0), part('WHAT', Buffer.alloc(3)), z(0, 0, 0))); no(file(ihdr(2, 1, 8, 0))); no(file(z(0, 0, 0))); no(file(ihdr(1, 1, 8, 0), part('IDAT', zlib.deflateSync(Buffer.alloc(3e6)))));
const firm = cases.length;
// cut, bits turned, with and without sums that are right again: no fault, nothing written beside; what it shows is not looked at
for (let i = 0; i < 600; i++) { const s = [some, idx, make({ w: 1 + rnd(60), h: 1 + rnd(30), kind: [0, 2, 3, 4, 6][rnd(5)], depth: 8, lace: rnd(2) })][rnd(3)].png; let p = Buffer.from(s);
  if (i % 6 === 0) p = p.subarray(0, rnd(p.length)); else for (let k = rnd(3); k >= 0; k--) p[rnd(4) ? rnd(p.length) : 8 + rnd(Math.min(60, p.length - 8))] = rnd(2) ? rnd(256) : 255;
  if (i % 2) for (let at = 8; at + 12 <= p.length;) { const n = p.readUInt32BE(at); if (at + 12 + n > p.length) break; p.writeUInt32BE(crc(p.subarray(at + 4, at + 8 + n)), at + 8 + n); at += 12 + n; }
  add({ png: p }, 1 + rnd(80), 1 + rnd(60), '?'); }
const data = Buffer.concat(cases.flatMap(c => [le(c.png.length), le(c.bw), le(c.bh), le(0), c.png, Buffer.alloc(-c.png.length & 3)]).concat(le(-1)));
const big = make({ w: 1200, h: 800, kind: 6, depth: 8, smooth: 1 }), THERE = `
VARIABLE FROM   VARIABLE MADE   VARIABLE BAD#  0 BAD# !
: GUARD  ( a -- ) 40 FOR 5A5AA5A5 OVER ! 4 + NEXT DROP ;
: GUARD? ( a -- ) 40 FOR DUP @ 5A5AA5A5 = 0= IF 1 BAD# +! THEN 4 + NEXT DROP ;
: ONE    ( -- ) \\ w h sum
  2FFFF00 GUARD  BENCH-END GUARD  BENCH 100 - GUARD  0 MADE !  800100 GUARD  900000 GUARD  800200 SPARE !  900000 SPARE-END !
  FROM @ 10 + FROM @ @ PNG-OPEN 0= IF DROP 0 0 0 . . U. ELSE DROP FROM @ 4 + @ FROM @ 8 + @ PNG-FOR
    2DUP * 4 * MADE !  3000000 MADE @ + GUARD  3000000 PNG-DRAW IF SWAP . . -1 3000000 MADE @ CRC+ -1 XOR U. ELSE 2DROP 0 0 0 . . U. THEN  3000000 MADE @ + GUARD? THEN CR
  800100 GUARD?  900000 GUARD?  2FFFF00 GUARD?  BENCH-END GUARD?  BENCH 100 - GUARD?  FROM @ DUP @ 13 + -4 AND + FROM ! ;
: ALL    DATA FROM ! BEGIN FROM @ @ 1+ WHILE ONE REPEAT ;
`;
(async () => {
  const list = process.argv.slice(2).length ? process.argv.slice(2) : ['js', 'arm', 'x86']; let first;
  fs.writeFileSync(DIR + '/zip.fth', 'HEX NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;\n');
  await Promise.all(list.map(async cpu => {
    const d = Buffer.concat([data, le(big.png.length), big.png]), at = hex(data.length);
    const out = await run(cpu, 'png', [DIR + '/zip.fth', 'web/gzip.fth', 'web/png.fth'], THERE + `DECIMAL ." START" CR ALL ." BAD " BAD# @ . ." DEPTH " SP@ HEX U. CR
: BIG DATA ${at} + DUP 4 + SWAP @ PNG-OPEN 2DROP 3D8 240 PNG-FOR 2DROP 3000000 PNG-DRAW ; ${cpu === 'x86' ? ': TICKS 0 ; 3E8 CONSTANT HZ' : ''} TICKS BIG DROP BIG DROP SWAP - HZ 3E8 / / DECIMAL . ." MS" CR BYE`, d, cpu === 'x86' ? 600000 : 120000);
    const rows = out.slice(out.indexOf('START')).split('\n').slice(1).map(s => s.trim().replace(/ +/g, ' ')), say = (ok, ...w) => { if (!ok) bad++; console.log(ok ? 'ok  ' : 'FAIL', cpu, ...w); };
    const wrong = cases.map((c, i) => i).filter(i => cases[i].want !== '?' && rows[i] !== cases[i].want), count = (a, b) => wrong.filter(i => i >= a && i < b);
    say(!count(0, good).length, good, 'good ones: every kind, depth and filter, smaller, cut', count(0, good).slice(0, 3).map(i => `${i}: got ${rows[i]}, want ${cases[i].want}`).join('; '));
    say(!count(good, firm).length, firm - good, 'that must be refused', count(good, firm).slice(0, 5).map(i => `${i - good}: ${rows[i]}`).join('; '));
    say(rows.length > cases.length && /^BAD 0 /.test(rows[cases.length]), cases.length - firm, 'damaged ones: nothing written beside,', rows.slice(firm, cases.length).filter(r => r !== NO).length, 'still shown', rows[cases.length] ?? out.slice(-300));
    const t = out.match(/(\d+) MS/); console.log('    ', cpu, '1200 x 800 in colors with alpha, twice:', t?.[1] ?? out.slice(-200), 'ms');
    first ??= rows.slice(0, cases.length).join(); say(rows.slice(0, cases.length).join() === first, 'the same on all machines');
  }));
  process.exit(bad ? 1 : 0);
})();
