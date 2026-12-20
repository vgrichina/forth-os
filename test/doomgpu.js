#!/usr/bin/env node
// Doom's picture as the GPU makes it: forth/gpu.fth and gpudoom.fth run in QEMU as they are, and the
// GPU, which QEMU has not, is played here: it takes the commands from the ring and draws
// the triangles. Is the picture in the right proportions, in all three shapes?
// doomgpu.js folder  also saves them as folder/doom-WIDE.png and so on. Run ./build.sh first.
const fs = require('fs'), { execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
if (!fs.existsSync('build/doom.rd')) { console.log('skip doom on the GPU: no WAD'); process.exit(0); }
const { phone, computer, until, check, sleep, failed } = require('./phone.js'), { png } = require('./quakebox.js');
const BASE = 0x40081000, SCREEN = BASE + 0x200000, W = 448, dir = process.argv[2], T = 'build/doomgpu';
// its memory is where QEMU has some, and it is on already
const gpu = fs.readFileSync('forth/gpu.fth', 'latin1').replace('3B10000 PHYS', '43B10000 PHYS').replace('11800000 PHYS', '51800000 PHYS')
  .replace('GPU-POWER IF GPU-START ELSE 0 THEN 0= IF 0 EXIT THEN', '709 51800000 4 BLOCKS 709 43A00000 1 BLOCKS DSB 1 MS 0 RING> ! 0 TOLD ! 0 FENCE# ! 0 GPU-NOTE !');
fs.mkdirSync(T, { recursive: true }); fs.writeFileSync(T + '/gpu.fth', '0 VP !\n' + gpu, 'latin1');
execFileSync('node', ['tools/ramdisk.js', T + '/rd', 'build/doom1.wad', T + '/gpu.fth', ...'arm64 defs trig wad map draw render things info play1 sound play2 play3 play4 play5 hud game main'.split(' ').map(f => `doom/${f}.fth`), 'forth/gpudoom.fth']);

// --- the GPU: registers, two kinds of state, triangles; 1080 x 1920 as the panel stands ---
function adreno(p) {
  const GPU = 0xFDB00000, RING = 0x51800000, NOTE = 0x43B18000, reg = {}; let at = 0, draws = [], state = {}, want, off = false;
  const float = n => new Float32Array(new Uint32Array([n]).buffer)[0], low = a => a >>> 0;
  const texture = d => { const w = d[1] >>> 15, h = d[1] & 0x7FFF, line = d[2] >>> 9, size = d[0] & 0x4000000 ? 4 : 1; return { w, h, line, size, data: p.read(low(d[4]), line * h) }; };
  const raster = (list, out) => { for (const d of list) {
    const r = d.reg, f = n => float(r[n]), corner = i => { const b = d.at.subarray(i * 12), x = b.readInt8(0) / 127, y = b.readInt8(1) / 127, m = d.matrix, c = d.uv.subarray(i * 12);
      return [f(0x2008) + f(0x2009) * (m[0] * x + m[4] * y + m[12]), f(0x200A) + f(0x200B) * (m[1] * x + m[5] * y + m[13]), c[0] / 255, c[1] / 255, d.at.readUInt32LE(i * 12 + 4)]; };
    for (let t = 0; t < d.n; t += 3) {
      const [a, b, c] = [0, 1, 2].map(i => corner(t + i)), area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1]); if (!area) continue;
      const span = (k, i, lo, hi) => [Math.max(lo, Math.floor(Math.min(a[k], b[k], c[k]))), Math.min(hi, Math.ceil(Math.max(a[k], b[k], c[k])))], box = [r[0x209D], r[0x209C]];
      const [x0, x1] = span(0, 0, box[0] & 0xFFFF, box[1] & 0xFFFF), [y0, y1] = span(1, 0, box[0] >>> 16, box[1] >>> 16);
      for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) {
        const px = x + .5, py = y + .5, v = ((px - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (py - a[1])) / area, w = ((b[0] - a[0]) * (py - a[1]) - (px - a[0]) * (b[1] - a[1])) / area, u = 1 - v - w;
        if (u < 0 || v < 0 || w < 0) continue;
        let color = a[4], alpha = 255;
        if (d.tex) { const g = d.tex[0], s = Math.floor((u * a[2] + v * b[2] + w * c[2]) * g.w), q = Math.floor((u * a[3] + v * b[3] + w * c[3]) * g.h), i = Math.min(q, g.h - 1) * g.line + Math.min(s, g.w - 1) * g.size;
          color = g.size === 4 ? g.data.readUInt32LE(i) : d.tex[1].data.readUInt32LE(g.data[i] * 4); alpha = color >>> 24; }
        if (!r[0x20A8] || (r[0x20A4] & 0x38) === 0) alpha = 255;
        const o = (y * 1080 + x) * 3; for (let k = 0; k < 3; k++) out[o + k] = Math.round(((color >>> k * 8 & 255) * alpha + out[o + k] * (255 - alpha)) / 255);
      } } } };
  const run = words => { for (let i = 0; i < words.length;) {
    const h = words[i++], n = (h >>> 16 & 0x3FFF) + 1, d = words.slice(i, i + n); i += n;
    if (h >>> 30 === 0) { d.forEach((x, k) => { reg[(h & 0xFFFF) + k] = x; }); continue; }
    const op = h >>> 8 & 255;
    if (op === 0x30 && n === 2 && d[0] === 0x720000) state.shader = low(d[1]);
    if (op === 0x30 && (d[1] & 3) === 1) { if (d[0] === 0x1200000) state.matrix = d.slice(2).map(float); else if (n > 9) state.tex = [d.slice(2, 10), d.slice(10)]; }
    if (op === 0x38) { const color = (state.shader & 0x3FF) === 0x80;
      draws.push({ n: d[2], reg: { ...reg }, matrix: state.matrix, at: p.read(low(reg[0x220B]), d[2] * 12), uv: p.read(low(reg[0x220F]), d[2] * 12), tex: color ? 0 : state.tex.filter(x => x.length).map(texture) }); }
    if (op === 0x46) { if (want) { const out = Buffer.alloc(1080 * 1920 * 3); raster(draws, out); want(out); want = 0; } draws = []; p.put(low(d[1]), d[2]); } } };
  (async () => { while (!off) { const to = p.get(GPU + 0x205 * 4) & 0x3FFFF;
    if (to !== at) { const n = (to - at) & 0x3FFFF, one = Math.min(n, 0x40000 - at), b = Buffer.concat([p.read(RING + at * 4, one * 4), p.read(RING, (n - one) * 4)]);
      at = to; p.put(GPU + 0x204 * 4, at); run(Array.from({ length: n }, (_, i) => b.readUInt32LE(i * 4))); }
    await sleep(0); } })().catch(e => check(false, 'the GPU: ' + e.stack));
  // as the phone is held
  return { picture: async () => { const b = await new Promise(r => { want = r; }), o = Buffer.alloc(1920 * 1080 * 3);
    for (let y = 0; y < 1080; y++) for (let x = 0; x < 1920; x++) b.copy(o, (y * 1920 + x) * 3, (x * 1080 + 1079 - y) * 3, (x * 1080 + 1079 - y) * 3 + 3); return o; }, stop: () => { off = true; } };
}

(async () => {
  const p = phone('doomgpu', 'build/doom.bin', T + '/rd'), c = computer(p), g = adreno(p);
  try {
    await c.running(); await c.event(0x101); await c.event(0x201); await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    check(await until(() => new Set(p.read(SCREEN, W * 200)).size > 20, 45000), 'doom on the GPU: loaded'); await sleep(500);
    const line = async s => { await c.type(s + '\r'); await until(() => /( ok|\?.*|fault.*)\r?\n$/.test(c.heard()), 9000); return c.heard(); };
    if (dir) png(`${dir}/doom-title.png`, 1920, 1080, await g.picture());
    for (let i = 0; i < 4; i++) { await c.type('\r'); await sleep(250); } await sleep(1500);
    for (const [shape, size, bar] of process.env.ONLY ? [[process.env.ONLY]] : [['WIDE', 4.5, 0], ['NARROW', 4.5, 240], ['STRETCHED', 6, 0]]) {
      if (size) { await c.type('\x03'); await until(() => c.heard().includes('^C')); await line(shape); }
      // with the clock stopped one picture is like the next
      if (size) { await line(': STILL-ONE BLIT BLIT BLIT BLIT ;'); c.type("DRAW ' STILL-ONE ' OWN EXECUTE\r"); }
      const b = await g.picture(); if (dir) png(`${dir}/doom-${shape}.png`, 1920, 1080, b); if (!size) break;
      const s = p.read(SCREEN, W * 200), color = (x, y) => b.readUIntBE((y * 1920 + x) * 3, 3), inks = new Map(); let wrong = 0, black = 0;
      // every pixel of the panel is the one that belongs there, 5.4 high: each ink has one color
      for (let y = 2; y < 1080; y += 3) for (let x = 1; x < 1770; x += 2) {
        if (x < bar || x >= 1920 - bar) { black += color(x, y) !== 0; continue; }
        const at = (x + .5 - 960) / size, row = (y + .5) / 5.4; if (Math.abs(at - Math.round(at)) < .06 || Math.abs(row - Math.round(row)) < .06) continue;
        const ink = s[Math.floor(row) * W + 224 + Math.floor(at)]; if (!inks.has(ink)) inks.set(ink, color(x, y)); wrong += inks.get(ink) !== color(x, y); }
      check(!wrong && !black && inks.size > 40, `doom on the GPU: ${shape}: a pixel is ${size} x 5.4, ${inks.size} inks, ${wrong} wrong, ${black} not black at the sides`);
      await until(() => / ok/.test(c.heard())); await c.type('PLAY\r'); await sleep(300);
    }
  } catch (e) { check(false, e.stack); } finally { g.stop(); c.stop(); await sleep(20); p.stop(); }
  process.exitCode = failed();
})();
