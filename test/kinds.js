#!/usr/bin/env node
// web/jpeg.fth, gif.fth, webp.fth: pictures made here, at the size of their pixels and smaller, against Chrome's pixels; and damaged ones.
//   kinds.js [js|arm|x86 ..] [jpeg|gif|webp ..]     without: all, the machines beside each other. Run ./build.sh first.
// sips and Chrome make some of the pictures, others need cjpeg, cwebp or gif2webp: without these they are left out, and it says so.
const fs = require('fs'), os = require('os'), { spawn, execFileSync } = require('child_process'), { run, DIR } = require('./paint.js');
process.chdir(__dirname + '/..');
let seed = 7, bad = 0; const rnd = n => (seed = seed * 1103515245 + 12345 & 0x7FFFFFFF, (seed >> 8) % n), hex = n => n.toString(16).toUpperCase();
const le = n => { const b = Buffer.alloc(4); b.writeInt32LE(n); return b; }, D = 'build/kinds'; fs.mkdirSync(D, { recursive: true });
const say = (ok, ...w) => { if (!ok) bad++; console.log(ok ? 'ok  ' : 'FAIL', ...w); };

// --- Chrome: ask(text of a function, argument) runs it in an empty page ---
async function chrome(work) {
  const dir = fs.mkdtempSync(os.tmpdir() + '/forth-kinds-');
  const q = spawn(process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--no-first-run', '--user-data-dir=' + dir,
    '--remote-debugging-port=0', '--force-color-profile=srgb', '--mute-audio', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const gone = new Promise(r => q.on('close', r));
  try {
    const debug = await new Promise((ok, no) => { let s = ''; q.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/127[^\s]*/); if (m) ok(m[0]); }); q.on('close', () => no(Error(s))); });
    const list = await (await fetch(debug.replace(/^ws(.*?\d+)\/.*/, 'http$1/json'))).json();
    const ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl), wait = new Map(); let id = 0;
    await new Promise(r => ws.onopen = r);
    ws.onmessage = m => { const d = JSON.parse(m.data); wait.get(d.id)?.(d); wait.delete(d.id); };
    const ask = (f, ...a) => new Promise((ok, no) => { wait.set(++id, d => d.result?.exceptionDetails || d.error ? no(Error(JSON.stringify(d.error || d.result.exceptionDetails).slice(0, 500))) : ok(d.result.result.value));
      ws.send(JSON.stringify({ id, method: 'Runtime.evaluate', params: { expression: `(${f})(...${JSON.stringify(a)})`, awaitPromise: true, returnByValue: true } })); });
    const r = await work(ask); ws.close(); return r;
  } finally { q.kill(); await gone; fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5 }); }
}
// a file's pixels as Chrome sees them, R G B A; and Chrome as a maker of files
const DECODE = async (mime, b64) => { const i = new Image(); i.src = `data:${mime};base64,` + b64; await i.decode(); const c = new OffscreenCanvas(i.naturalWidth, i.naturalHeight), g = c.getContext('2d'); g.drawImage(i, 0, 0);
  const d = g.getImageData(0, 0, c.width, c.height).data; let s = ''; for (let k = 0; k < d.length; k += 30000) s += String.fromCharCode(...d.subarray(k, k + 30000)); return [c.width, c.height, btoa(s)]; };
const ENCODE = async (mime, quality, w, h, b64) => { const s = atob(b64), c = new OffscreenCanvas(w, h), d = new ImageData(w, h); for (let i = 0; i < s.length; i++) d.data[i] = s.charCodeAt(i); c.getContext('2d').putImageData(d, 0, 0);
  const b = new Uint8Array(await (await c.convertToBlob({ type: mime, quality })).arrayBuffer()); let t = ''; for (const x of b) t += String.fromCharCode(x); return btoa(t); };

// --- pictures to pack: soft colors, or lines and letters, or noise; clear: with holes ---
function scene(w, h, kind = 'soft', clear = false) {
  const p = Buffer.alloc(w * h * 4), a = rnd(200), b = 20 + rnd(60);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const i = (y * w + x) * 4;
    const c = kind === 'noise' ? [rnd(256), rnd(256), rnd(256)] : kind === 'lines' ? ((x >> 2) + (y >> 3) & 3 ? [255, 255, 255] : (x + y & 16) ? [200, 0, 0] : [0, 40, 160]) :
      [128 + 100 * Math.sin((x + a) / b), 128 + 100 * Math.cos((y - x / 2) / b), 128 + 90 * Math.sin((x + y) / b / 2)];
    c.forEach((v, k) => p[i + k] = v); p[i + 3] = clear ? kind === 'lines' ? (x >> 3) + (y >> 3) & 1 ? 255 : 0 : Math.max(0, Math.min(255, 300 - Math.hypot(x - w / 2, y - h / 2) * 400 / Math.min(w, h))) : 255; }
  return { w, h, p };
}
const ppm = ({ w, h, p }) => { const b = Buffer.alloc(w * h * 3); for (let i = 0; i < w * h; i++) p.copy(b, i * 3, i * 4, i * 4 + 3); return Buffer.concat([Buffer.from(`P6 ${w} ${h} 255\n`), b]); };
const bmp = ({ w, h, p }) => { const l = w * 3 + 3 & -4, b = Buffer.alloc(54 + l * h); b.write('BM'); b.writeUInt32LE(b.length, 2); b.writeUInt32LE(54, 10); b.writeUInt32LE(40, 14); b.writeInt32LE(w, 18); b.writeInt32LE(h, 22); b.writeUInt16LE(1, 26); b.writeUInt16LE(24, 28);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) for (let k = 0; k < 3; k++) b[54 + (h - 1 - y) * l + x * 3 + k] = p[(y * w + x) * 4 + 2 - k]; return b; };
const tool = (name, input, ...args) => { try { return execFileSync(name, args, { input, stdio: ['pipe', 'pipe', 'ignore'], maxBuffer: 1 << 28 }); } catch (e) { if (e.code === 'ENOENT') { missing.add(name); return null; } throw e; } }, missing = new Set();

// GIF: pixels are numbers of colors; codes of growing length, after a fresh start now and then
function gif({ w, h, p, colors, clear = -1, laced, screen = [w, h, 0, 0], global = true, more = [], size = 8, tail = 0 }) {
  const two = n => [n & 255, n >> 8], table = colors.flat(), bits = Math.log2(colors.length) - 1, out = []; let acc = 0, n = 0;
  const rows = laced ? [[0, 8], [4, 8], [2, 4], [1, 2]].flatMap(([a, b]) => Array.from({ length: h }, (_, y) => y).filter(y => y % b === a)) : Array.from({ length: h }, (_, y) => y), px = rows.flatMap(y => [...p.subarray(y * w, y * w + w)]);
  const put = (c, len) => { acc |= c << n; n += len; while (n > 7) { out.push(acc & 255); acc >>>= 8; n -= 8; } }, fresh = 1 << size; let codes, len, next;
  const start = () => { put(fresh, len ?? size + 1); codes = new Map(); len = size + 1; next = fresh + 2; }; start(); let now = null;
  for (const c of px.slice(0, px.length - tail)) { const k = now + ',' + c; if (now === null) now = c; else if (codes.has(k)) now = codes.get(k); else { put(now, len); if (next < 4096) { codes.set(k, next++); if (next > 1 << len && len < 12) len++; } else start(); now = c; } }
  put(now, len); if (next === 1 << len && len < 12) len++; put(fresh + 1, len); if (n) out.push(acc & 255);
  const parts = []; for (let i = 0; i < out.length;) { const k = Math.min(out.length - i, 1 + rnd(255)); parts.push(k, ...out.slice(i, i + k)); i += k; }
  return Buffer.from([...Buffer.from('GIF89a'), ...two(screen[0]), ...two(screen[1]), global ? 0x80 | bits : 0, 0, 0, ...global ? table : [], ...more, ...clear >= 0 ? [0x21, 0xF9, 4, 1, 0, 0, clear, 0] : [], 0x21, 0xFE, 3, 1, 2, 3, 0,
    0x2C, ...two(screen[2]), ...two(screen[3]), ...two(w), ...two(h), (laced ? 0x40 : 0) | (global ? 0 : 0x80 | bits), ...global ? [] : table, size, ...parts, 0, 0x3B]); }

// JPEG: an EXIF part that says how the camera was held; one byte of the frame changed
const held = (b, n, low) => { const two = v => low ? [v, 0] : [0, v], four = v => low ? [v, 0, 0, 0] : [0, 0, 0, v], e = [...Buffer.from('Exif\0\0' + (low ? 'II' : 'MM')), ...two(42), ...four(8), ...two(2), 1, low ? 1 : 1, ...two(3), ...four(1), ...two(9), 0, 0, ...(low ? [0x12, 1] : [1, 0x12]), ...two(3), ...four(1), ...two(n), 0, 0, ...four(0)];
  return Buffer.concat([b.subarray(0, 2), Buffer.from([0xFF, 0xE1, 0, e.length + 2, ...e]), b.subarray(2)]); };
const frame = (b, at, v) => { const p = Buffer.from(b), i = p.findIndex((c, k) => c === 0xFF && (p[k + 1] === 0xC0 || p[k + 1] === 0xC2)); p[i + at] = v; return p; };

const MAKERS = {
  async jpeg(ask) {
    const out = [], add = (name, file) => file && out.push({ name, file: Buffer.from(file, 'base64'), mime: 'image/jpeg', most: !name.endsWith('lines') ? 3 : /quality 15/.test(name) ? 40 : 25 });
    const sizes = [[1, 1], [8, 8], [17, 9], [33, 47], [100, 75], [16, 200], [203, 5]];
    for (const [w, h] of sizes) for (const kind of ['soft', 'lines']) { const s = scene(w, h, kind);
      add(`Chrome ${w} x ${h} ${kind}`, await ask(ENCODE, 'image/jpeg', .8, w, h, s.p.toString('base64')));
      for (const args of ['-sample 1x1', '-sample 2x1', '-sample 2x2', '-sample 1x2', '-sample 2x2 -progressive', '-sample 1x1 -progressive', '-sample 2x1 -restart 1 -progressive', '-sample 2x2 -restart 3B', '-sample 2x2,1x1,2x1', '-sample 4x1', '-grayscale', '-grayscale -progressive', '-rgb', '-sample 1x1 -quality 100', '-quality 15'])
        add(`cjpeg ${args} ${w} x ${h} ${kind}`, tool('cjpeg', ppm(s), ...args.split(' '))); }
    const s = scene(90, 61), one = Buffer.from(await ask(ENCODE, 'image/jpeg', .9, 90, 61, s.p.toString('base64')), 'base64'); for (let n = 1; n < 9; n++) add(`held as ${n}`, held(one, n, n & 1));
    fs.writeFileSync(D + '/s.bmp', bmp(s)); execFileSync('sips', ['-s', 'format', 'jpeg', D + '/s.bmp', '--out', D + '/s.jpg'], { stdio: 'ignore' }); add('sips', fs.readFileSync(D + '/s.jpg'));
    for (const [name, at, v] of [['12 bits', 4, 12], ['arithmetic', 1, 0xC9], ['lossless', 1, 0xC3], ['four colors', 9, 4], ['no height', 6, 0], ['two colors', 9, 2], ['16 blocks', 11, 0x55]]) out.push({ name, file: frame(name === 'no height' ? frame(one, 5, 0) : one, at, v), no: 1 });
    return out;
  },
  async gif() {
    const out = [], add = (name, o) => { const n = o.colors ?? 256, c = Array.from({ length: n }, () => [rnd(256), rnd(256), rnd(256)]), p = Buffer.alloc(o.w * o.h); o.kind === 'noise' ? p.forEach((_, i) => p[i] = rnd(n)) : p.forEach((_, i) => p[i] = ((i % o.w >> 2) + (i / o.w / 3 | 0)) % n);
      out.push({ name: `${name} ${o.w} x ${o.h} ${n} colors`, mime: 'image/gif', file: gif({ ...o, p, colors: c, size: Math.max(2, Math.log2(n)) }) }); };
    for (const [w, h] of [[1, 1], [7, 9], [40, 30], [130, 90], [200, 3], [3, 200]]) for (const kind of ['noise', 'steps']) for (const laced of [false, true]) {
      add(kind + (laced ? ' laced' : ''), { w, h, kind, laced }); add(kind, { w, h, kind, laced, colors: 2 }); add(kind + ' with holes', { w, h, kind, laced, colors: 16, clear: 3 });
      add(kind + ' own colors, inside', { w, h, kind, laced, colors: 64, global: false, screen: [w + 9, h + 5, 4, 3], clear: 70 }); }
    add('beyond the edge', { w: 30, h: 20, screen: [20, 10, 3, 3] }); add('no size', { w: 30, h: 20, screen: [0, 0, 0, 0] }); add('cut short', { w: 30, h: 20, tail: 200 }); add('large', { w: 700, h: 500, kind: 'noise' });
    const s = scene(90, 60); fs.writeFileSync(D + '/s.bmp', bmp(s)); execFileSync('sips', ['-s', 'format', 'gif', D + '/s.bmp', '--out', D + '/s.gif'], { stdio: 'ignore' }); out.push({ name: 'sips', mime: 'image/gif', file: fs.readFileSync(D + '/s.gif') });
    return out;
  },
  async webp(ask) {
    const out = [], add = (name, file, most = 3) => file && out.push({ name, file: Buffer.from(file, 'base64'), mime: 'image/webp', most }); let made = 0;
    const pack = (s, args) => { const f = D + '/s.pam'; fs.writeFileSync(f, Buffer.concat([Buffer.from(`P7\nWIDTH ${s.w}\nHEIGHT ${s.h}\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n`), s.p])); return tool('cwebp', '', '-quiet', ...args.split(' '), f, '-o', '-'); };
    for (const [w, h] of [[1, 1], [16, 16], [17, 9], [33, 47], [100, 75], [16, 200], [203, 5]]) for (const kind of ['soft', 'lines', 'noise']) for (const clear of [false, true]) {
      const s = scene(w, h, kind, clear), what = ` ${w} x ${h} ${kind}${clear ? ' with holes' : ''}`;
      add('Chrome' + what, await ask(ENCODE, 'image/webp', .8, w, h, s.p.toString('base64')));
      const ways = ['-q 5', '-q 60 -sharpness 6 -f 80', '-q 40 -nostrong -f 50 -partition_limit 90', '-q 90 -segments 1 -mt', '-m 0 -q 30', '-q 70 -noalpha', '-lossless', '-lossless -m 0', '-lossless -z 9', '-near_lossless 20', '-q 50 -alpha_filter best -alpha_q 40', '-q 50 -alpha_method 0', '-q 50 -alpha_filter none']; for (let i = 0; i < 5; i++) { const args = ways[made++ % ways.length]; add('cwebp ' + args + what, pack(s, args)); } }
    for (const n of [2, 4, 16, 200]) { const c = Array.from({ length: n }, () => [rnd(256), rnd(256), rnd(256), 255]), p = Buffer.alloc(90 * 61 * 4); for (let i = 0; i < 90 * 61; i++) Buffer.from(c[rnd(3) ? (i % 90 >> 3) % n : rnd(n)]).copy(p, i * 4); add(n + ' colors', pack({ w: 90, h: 61, p }, '-lossless')); }
    add('large', pack(scene(500, 400, 'soft', true), '-q 80')); add('large', pack(scene(500, 400, 'lines', true), '-lossless'));
    // one that moves: the first of its pictures, which does not fill the whole
    const g = o => gif({ w: 30, h: 20, screen: [50, 40, 4, 6], p: Buffer.from(Array.from({ length: 600 }, () => rnd(8))), colors: Array.from({ length: 8 }, () => [rnd(256), rnd(256), rnd(256)]), size: 3, clear: 2, ...o }), a = g({}), b = g({ screen: [50, 40, 10, 10] });
    fs.writeFileSync(D + '/s.gif', Buffer.concat([a.subarray(0, -1), b.subarray(13 + 24)])); for (const args of ['', '-lossy']) { if (tool('gif2webp', '', '-quiet', ...args.split(' ').filter(Boolean), D + '/s.gif', '-o', D + '/s.webp') !== null) add('gif2webp' + args, fs.readFileSync(D + '/s.webp')); }
    return out;
  },
};

// what we should make of Chrome's pixels for a box: added up as png.fth does it, colors times A,
// and of very many pixels only some. A small JPEG comes from longer waves, so there it is only near
function shown({ w, h, p }, bw, bh, all) {
  const mw = Math.min(bw, w, 0x800), mh = Math.min(bh, h), sum = new Float64Array(mw * mh * 5), every = (n, m) => all ? 1 : Math.floor(Math.floor(n / m) / 15) + 1, ex = every(w, mw), ey = every(h, mh);
  for (let y = 0; y < h; y += ey) for (let x = 0; x < w; x += ex) { const i = (y * w + x) * 4, s = (Math.floor(y * mh / h) * mw + Math.floor(x * mw / w)) * 5, a = p[i + 3];
    for (let k = 0; k < 3; k++) sum[s + k] += p[i + k] * a / 255; sum[s + 3] += a; sum[s + 4]++; }
  const o = new Float64Array(mw * mh * 4); for (let i = 0; i < mw * mh; i++) for (let k = 0; k < 4; k++) o[i * 4 + k] = sum[i * 5 + k] / sum[i * 5 + 4]; return { w: mw, h: mh, p: o };
}
const THERE = `
VARIABLE FROM   VARIABLE MADE   VARIABLE BAD#  0 BAD# !   VARIABLE OUT>
: GUARD  ( a -- ) 40 FOR 5A5AA5A5 OVER ! 4 + NEXT DROP ;
: GUARD? ( a -- ) 40 FOR DUP @ 5A5AA5A5 = 0= IF 1 BAD# +! THEN 4 + NEXT DROP ;
: SPARES 800100 SPARE !  17EFF00 SPARE-END ! ;
: HEXES  ( a u -- ) FOR COUNT DUP 4 RSHIFT .DIGIT F AND .DIGIT NEXT DROP ;
: ONE    ( -- ) \\ w h, then sum or pixels: length w h pixels?
  800000 GUARD  17EFF00 GUARD  BENCH-END GUARD  BENCH 100 - GUARD  0 MADE !  SPARES
  FROM @ 10 + FROM @ @ PICTURE-OPEN 0= IF DROP 0 0 0 . . . ELSE DROP FROM @ 4 + @ FROM @ 8 + @ PNG-FOR
    2DUP * 4 * MADE !  2FFFF00 GUARD  3000000 MADE @ + GUARD  3000000 PICTURE-DRAW IF SWAP . . FROM @ C + @ . FROM @ C + @ IF 3000000 MADE @ HEXES THEN ELSE 2DROP 0 0 0 . . . THEN  3000000 MADE @ + GUARD? 2FFFF00 GUARD? THEN CR
  800000 GUARD?  17EFF00 GUARD?  BENCH-END GUARD?  BENCH 100 - GUARD?  FROM @ DUP @ 13 + -4 AND + FROM ! ;
: ALL    DATA FROM ! BEGIN FROM @ @ 1+ WHILE ONE REPEAT ;
`;
const FILES = ['web/gzip.fth', 'web/png.fth', 'web/jpeg.fth', 'web/gif.fth', 'web/vp8.fth', 'web/webp.fth', 'web/kinds.fth'];
module.exports = { chrome, DECODE, ENCODE, scene, gif, THERE, FILES }; if (require.main !== module) return;
(async () => {
  const words = process.argv.slice(2), cpus = ['js', 'arm', 'x86'].filter(c => words.includes(c)), kinds = Object.keys(MAKERS).filter(k => words.includes(k)); if (!cpus.length) cpus.push('js', 'arm', 'x86'); if (!kinds.length) kinds.push(...Object.keys(MAKERS));
  const cases = [], hurt = {};
  await chrome(async ask => { for (const kind of kinds) { const made = await MAKERS[kind](ask); console.log('    ', made.length, kind, 'files');
    for (const m of made) { if (m.no) { cases.push({ ...m, kind, bw: 50, bh: 50 }); continue; } const [w, h, b] = await ask(DECODE, m.mime, m.file.toString('base64')), theirs = { w, h, p: Buffer.from(b, 'base64') };
      for (const [bw, bh] of [[w, h], [1 + rnd(w), 1 + rnd(h)], [Math.ceil(w / 2), Math.ceil(h / 2)], [Math.ceil(w / 5), Math.ceil(h / 5)]]) cases.push({ ...m, kind, bw, bh, w, h, theirs }); }
    for (let i = 0; i < 700; i++) { const m = made[rnd(made.length)]; let p = Buffer.from(m.file); if (i % 6 === 0) p = p.subarray(0, rnd(p.length)); else for (let k = rnd(4); k >= 0; k--) p[rnd(2) ? rnd(p.length) : rnd(Math.min(700, p.length))] = rnd(3) ? rnd(256) : 255;
      cases.push({ file: p, bw: 1 + rnd(200), bh: 1 + rnd(200), kind, hurt: 1 }); } } });
  for (const m of missing) console.log('      left out: there is no', m);
  const data = Buffer.concat(cases.flatMap(c => [le(c.file.length), le(c.bw), le(c.bh), le(c.hurt ? 0 : 1), c.file, Buffer.alloc(-c.file.length & 3)]).concat(le(-1)));
  fs.writeFileSync(DIR + '/zip.fth', 'HEX NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;\n'); let first;
  await Promise.all(cpus.map(async cpu => {
    const out = await run(cpu, 'kinds', [DIR + '/zip.fth', ...FILES], THERE + `." START" CR ALL ." BAD " BAD# @ . ." DEPTH " SP@ U. CR BYE`, data, 600000);
    const rows = out.slice(out.indexOf('START')).split('\n').slice(1).map(s => s.trim().split(/ +/));
    for (const kind of kinds) for (const small of [0, 1]) { const wrong = [], far = []; let n = 0;
      cases.forEach((c, i) => { if (c.kind !== kind || c.hurt || c.no || (c.bw < c.w || c.bh < c.h) != small) return; n++;
        const want = shown(c.theirs, c.bw, c.bh, c.kind === 'jpeg'), [w, h, , px] = rows[i] ?? [], got = Buffer.from(px ?? '', 'hex'), what = `${c.name} as ${c.bw} x ${c.bh}`;
        if (parseInt(w, 16) !== want.w || parseInt(h, 16) !== want.h || got.length !== want.p.length) return wrong.push(what + ': ' + rows[i]?.slice(0, 3));
        let sum = 0, top = 0; for (let k = 0; k < got.length; k++) { const d = Math.abs(got[k] - want.p[k]); sum += d; top = Math.max(top, d); } far.push([sum / got.length, top, what, small && c.most || 3]); });
      far.sort((a, b) => b[0] - a[0]); const over = far.filter(f => f[0] > f[3]);
      say(!wrong.length && !over.length, cpu, n, kind, small ? 'smaller:' : 'as they are:', 'mean distance', (far.reduce((s, f) => s + f[0], 0) / far.length).toFixed(2), 'at most', far.slice(0, 1).map(f => `${f[0].toFixed(2)} (one pixel ${f[1]}) ${f[2]}`).join(''), wrong.length ? wrong.length + ' wrong: ' + wrong.slice(0, 5).join('; ') : '');
      if (process.env.FAR) console.log(far.slice(0, +process.env.FAR).map(f => `        ${f[0].toFixed(2)} ${f[1]} ${f[2]}`).join('\n')); }
    const nos = cases.map((c, i) => c.no ? i : -1).filter(i => i >= 0); say(nos.every(i => rows[i]?.join(' ').trim() === '0 0 0'), cpu, nos.length, 'that must be refused', nos.filter(i => rows[i]?.join(' ').trim() !== '0 0 0').map(i => cases[i].name + ': ' + rows[i]?.slice(0, 3)).join('; '));
    const hurts = cases.map((c, i) => c.hurt ? i : -1).filter(i => i >= 0);
    say(rows.length > cases.length && rows[cases.length].join(' ') === 'BAD 0 DEPTH F0000', cpu, hurts.length, 'damaged ones: nothing written beside,', hurts.filter(i => rows[i]?.[0] !== '0').length, 'still shown', rows[cases.length]?.join(' ') ?? out.slice(-300));
    const all = JSON.stringify(rows.slice(0, cases.length)); first ??= all; say(all === first, cpu, 'the same on all machines');
  }));
  process.exit(bad ? 1 : 0);
})();
