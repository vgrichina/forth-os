#!/usr/bin/env node
// web/jpeg.fth, gif.fth, webp.fth, svg.fth: pictures made here, at the size of their pixels and smaller, against Chrome's pixels; and damaged ones.
//   kinds.js [js|arm|x86 ..] [jpeg|gif|webp|svg ..]     without: all, the machines beside each other. Run ./build.sh first.
// sips and Chrome make some of the pictures, others need cjpeg, cwebp or gif2webp: without these they are left out, and it says so.
require('./ends');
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
// a drawing as w x h pixels, colors times A. The box becomes its own size, or Chrome would draw it square and stretch it
const BOXED = (file, w, h) => Buffer.from(file.toString().replace(/<svg xmlns[^>]*>/, s => /viewBox/.test(s) ? s.replace(/ (width|height)="[^"]*"/g, '').replace('<svg', `<svg width="${w * 8}" height="${h * 8}"`) : s)).toString('base64');
const DRAWING = async (b64, w, h) => { const Z = 8, i = new Image(); i.src = 'data:image/svg+xml;base64,' + b64; await new Promise((ok, no) => { i.onload = ok; i.onerror = () => no(Error('no picture')); });
  const c = document.createElement('canvas'); c.width = w * Z; c.height = h * Z; const g = c.getContext('2d'); g.drawImage(i, 0, 0, w * Z, h * Z); const d = g.getImageData(0, 0, w * Z, h * Z).data, o = new Float64Array(w * h * 4);
  for (let y = 0; y < h * Z; y++) for (let x = 0; x < w * Z; x++) { const f = (y * w * Z + x) * 4, t = ((y / Z | 0) * w + (x / Z | 0)) * 4, a = d[f + 3]; for (let k = 0; k < 3; k++) o[t + k] += d[f + k] * a / 255; o[t + 3] += a; }
  let s = ''; for (const v of o) s += String.fromCharCode(Math.round(v / Z / Z)); return btoa(s); };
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
  // drawings: one thing after the other, and heaps of them by chance: there many edges meet in a pixel, so these may be 4 off. Chrome draws them 8 times as large, as its own smooth edges are only near
  async svg() {
    const out = [], add = (name, body, most = 1, head = 'viewBox="0 0 24 24"') => out.push({ name, mime: 'image/svg+xml', most, svg: 1, file: Buffer.from(body.includes('xmlns=') ? body : `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" ${head}>${body}</svg>`) });
    const n = (m = 24) => (rnd(m * 100) / 100 - (rnd(9) ? 0 : 3)).toString().replace(/^(-?)0\./, '$1.'), color = () => ['red', '#38a', '#1e90ff', 'rgb(20, 120, 30)', 'hsl(40, 90%, 50%)', 'black', 'currentColor', 'none'][rnd(8)];
    add('all shapes', '<rect x="1" y="1" width="8" height="5"/><rect x="11" y="1" width="8" height="5" rx="2"/><rect x="1" y="8" width="9" height="6" rx="9" ry="1" fill="green"/><circle cx="15" cy="11" r="3.5" fill="red"/><ellipse cx="6" cy="19" rx="5" ry="2.5" fill="#00f8"/><line x1="12" y1="16" x2="22" y2="22" stroke="#a0f"/><polyline points="12,22 14 18 16,22" fill="none" stroke="teal" /><polygon points="18 16,22 16,20 19" fill="orange"/>'.replace('#00f8', '#88f'));
    for (const j of ['miter', 'round', 'bevel']) for (const c of ['butt', 'round', 'square']) add(j + ' ' + c, `<path d="M4 20L8 4l5 14 7-13M12 3h.01M20 20h-4v-3h4z" fill="none" stroke="#345" stroke-width="2.4" stroke-linejoin="${j}" stroke-linecap="${c}"/>`);
    add('miter limit', '<path d="M2 20L5 3l3 17M12 20l3-17 3 17" stroke-miterlimit="20" fill="none" stroke="black"/>'); add('dots', '<path d="M5 5h0M12 12z" stroke="red" stroke-width="5" stroke-linecap="round"/><path d="M19 19h0" stroke="red" stroke-width="5" stroke-linecap="square"/>');
    for (const rule of ['evenodd', 'nonzero']) add(rule, `<path fill-rule="${rule}" d="M12 1l7 21L1 8h22L5 22z"/>`); add('beyond all edges', '<path d="M-50-20L70 5 10 90z" fill="#468"/><circle cx="24" cy="0" r="9" fill="gold"/><circle cx="-3" cy="14" r="9" fill="tomato"/>');
    add('arcs', '<path d="M5 12a7 7 0 1 1 14 0a3 2 30 0 0-6-1M2 2a1 1 0 012 0 1 1 0 11-2 0M4 20a9 3 45 01 9-1A2 9 -10 1 0 20 20A1 1 0 0 0 3 22" fill="none" stroke="green" stroke-width=".7"/><path d="M19 15a3 3 0 1 1-.01 0"/>');
    add('all commands', '<path d="M2 2H8V8h-6zm10 0l4 6L20 2c2 2 2 6-3 6S9 14 12 14s4 4 7 1Q22 12 20 20T10 20t-6-2q-3-3 0-6z" fill="#0a7" stroke="#024" stroke-width=".5"/>'); add('numbers', '<path d="M1.5.5.5 1.5 1e1 12-.5+3,4,5zM20,2 l1-1-.5.25.25-.75E0z"/>'.replace('E0', '')); add('numbers with powers of ten', '<path d="M1e0 2E0 200e-1 .2e+1 2e1 1e1 0.1E1 1000e-2zM3 14l15e0 0 0 5e0-15 0z"/><rect x="2e1" y="20" width=".3e1" height="30e-1"/>');
    for (const [k, v] of Object.entries({ moved: 'translate(3,-2)', 'moved right': 'translate(5)', large: 'scale(1.5 .5)', turned: 'rotate(30)', 'turned here': 'rotate(-120.5 12 12)', skewed: 'skewX(20) skewY(-10)', matrix: 'matrix(.5 .2 -.3 .8 6 1)', several: 'translate(12 12) rotate(45),scale(.6)translate(-12-12)' })) add(k, `<g transform="${v}"><rect x="4" y="5" width="14" height="9" fill="#58c" stroke="black"/><path d="M4 4L18 14"/></g>`, /large|skewed|matrix/.test(k) ? 3 : 1);
    add('what is around counts', '<g fill="red" stroke="blue" stroke-width="2"><g fill="none"><circle cx="7" cy="7" r="5"/></g><circle cx="17" cy="17" r="5"/><circle cx="17" cy="7" r="3" stroke="none"/></g>'); add('seen through', '<g opacity=".5"><rect width="15" height="15" fill="red"/></g><rect x="5" y="5" width="15" height="15" fill="blue" fill-opacity="50%"/><path d="M0 24L24 0" stroke="black" stroke-width="3" stroke-opacity=".3"/>');
    add('style', '<style>/* .a{fill:red} */ .a{fill:#0a0;stroke:navy} .b,.c{stroke-width:3px} #d{fill:orange} rect.a{fill:red} polygon{fill:purple}</style><circle class="x a b" cx="7" cy="7" r="4"/><circle id="d" class="b" cx="17" cy="7" r="4"/><rect x="3" y="14" width="6" height="6" fill="blue" style="fill:teal;opacity:.5"/><polygon points="12 14 20 14 20 20"/>'.replace(' rect.a{fill:red}', '')); add('style in CDATA', '<defs><style type="text/css"><![CDATA[ .s0{fill:#c33} ]]></style></defs><path class="s0" d="M2 2h20v9z"/>');
    add('use', '<defs><path id="p" d="M0 0h6v3z"/><g id="q"><use href="#p"/><use xlink:href="#p" y="5" fill="red"/></g></defs><use href="#q" x="2" y="2"/><use href="#q" x="12" y="9" fill="blue"/><use href="#none"/>'); add('symbol', '<symbol id="s" viewBox="0 0 10 5"><rect width="10" height="5" fill="green"/><circle cx="5" cy="2.5" r="2" fill="white"/></symbol><use href="#s" x="2" y="2" width="12" height="12"/><use href="#s" x="14" y="14" width="8" height="4"/>');
    add('one in another', '<svg x="4" y="4" width="50%" height="10" viewBox="0 0 100 100"><circle cx="50" cy="50" r="50" fill="#e33"/></svg><rect x="50%" y="75%" width="25%" height="10%"/>'); add('that knows itself', '<g id="g"><rect width="4" height="4"/><use href="#g" x="2" y="2"/></g>'.replace('#g', '#h')); add('a gradient of one color', '<linearGradient id="l"><stop offset="0" stop-color="#7a3"/><stop offset="1" style="stop-color:#7a3"/></linearGradient><radialGradient id="r" xlink:href="#l"/><rect width="10" height="10" fill="url(#l)"/><circle cx="15" cy="15" r="6" fill="url(#r)"/>');
    add('hidden', '<rect width="9" height="9" display="none"/><g style="display:none"><rect x="9" width="9" height="9"/></g><rect y="12" width="9" height="9" visibility="hidden"/><title>words</title><path d="M12 12h9v9z"/>'); add('a head', '\uFEFF<?xml version="1.0"?>\n<!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "x.dtd">\n<!-- <svg> --><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9"><!-- <rect width="9" height="9"/> --><path d="M1 1h7v7z"/></svg>');
    add('other proportions', '<circle r="10"/>', 1, 'viewBox="-10 -20 20 40"'); add('no proportions', '<circle r="10"/>', 1, 'viewBox="-10 -20 20 40" preserveAspectRatio="none"'); add('no viewBox', '<circle cx="20" cy="10" r="9" fill="olive"/>', 1, 'width="40" height="20"'); add('from inkscape', '<g transform="translate(0,512) scale(0.1,-0.1)" fill="#000" stroke="none"><path d="M2325 5109 c-549 -50 -1069 -284 -1475 -665 l-500 -2000 3000 -1500 c800 200 1200 900 1500 2300 -20 1100 -900 1900 -2525 1865z"/></g>', 1, 'width="512pt" height="512pt" viewBox="0 0 512 512"');
    for (let i = 0; i < 160; i++) { let b = ''; for (let k = 1 + rnd(5); k > 0; k--) { const p = Array.from({ length: 2 + rnd(6) }, () => ['L', 'l', 'C', 'c', 'S', 'Q', 'T', 'H', 'v', 'A', 'z'][rnd(11)]).map(c => c + ({ L: [24, 24], l: [9, 9], C: [24, 24, 24, 24, 24, 24], c: [9, 9, 9, 9, 9, 9], S: [24, 24, 24, 24], Q: [24, 24, 24, 24], T: [24, 24], H: [24], v: [9], A: 'a', z: [] }[c]).toString().replace(/^a$/, () => `${1 + rnd(12)},${1 + rnd(12)},${rnd(360)},${rnd(2)},${rnd(2)},24,24`).split(',').filter(Boolean).map((v, i, a) => c === 'A' && i < 5 ? v : n(+v)).join(' ')).join('');
        b += `<path d="M${n()} ${n()}${p}" fill="${color()}" stroke="${color()}" stroke-width="${rnd(30) / 10}" stroke-linejoin="${['miter', 'round', 'bevel'][rnd(3)]}" stroke-linecap="${['butt', 'round', 'square'][rnd(3)]}" fill-rule="${rnd(2) ? 'evenodd' : 'nonzero'}" fill-opacity="${rnd(3) ? 1 : .6}" stroke-opacity="${rnd(3) ? 1 : .3}"${rnd(3) ? '' : ` transform="rotate(${rnd(360)} 12 12) scale(${1 + rnd(9) / 10})"`}/>`; }
      add('chance ' + i, b, 4); }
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
: ONE    ( -- ) \\ length w h pixels? file: says w h pixels? sum, and the pixels
  800000 GUARD  17EFF00 GUARD  BENCH-END GUARD  BENCH 100 - GUARD  0 MADE !  SPARES
  FROM @ 10 + FROM @ @ PICTURE-OPEN 0= IF DROP 0 0 0 . . . ELSE DROP FROM @ 4 + @ FROM @ 8 + @  'DRAW @ ['] SVG-DRAW = IF 2DUP SVG-BOX THEN PNG-FOR
    2DUP * 4 * MADE !  2FFFF00 GUARD  3000000 MADE @ + GUARD  3000000 PICTURE-DRAW IF SWAP . . FROM @ C + @ . -1 3000000 MADE @ CRC+ U. FROM @ C + @ ALL-OF-THEM AND IF 3000000 MADE @ HEXES THEN ELSE 2DROP 0 0 0 . . . THEN  3000000 MADE @ + GUARD? 2FFFF00 GUARD? THEN CR
  800000 GUARD?  17EFF00 GUARD?  BENCH-END GUARD?  BENCH 100 - GUARD?  FROM @ DUP @ 13 + -4 AND + FROM ! ;
: ALL    DATA FROM ! BEGIN FROM @ @ 1+ WHILE ONE REPEAT ;
`;
const START = 'HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;\n: INCLUDED 2DROP ;  VARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : FOUND 2DROP 0 ;  : PARENT ;  : LOOKUP ;  : FETCH ;\n2D00000 DP !\nNATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;\n';
const FILES = [DIR + '/kinds0.fth', 'web/gzip.fth', 'web/url.fth', 'web/html.fth', 'web/text.fth', 'web/letters.fth', 'web/css.fth', DIR + '/junk.fth', 'web/png.fth', 'web/jpeg.fth', 'web/gif.fth', 'web/vp8.fth', 'web/webp.fth', 'web/svg.fth', 'web/kinds.fth'];
fs.writeFileSync(DIR + '/kinds0.fth', START);
// the decoders are compiled where memory is full of junk: a variable or table that nobody fills before the first picture shows
fs.writeFileSync(DIR + '/junk.fth', 'HEX : JUNK HERE 40000 FOR 5AA5C33C OVER ! 4 + NEXT DROP ;  JUNK\n'); module.exports = { chrome, DECODE, ENCODE, scene, gif, THERE, FILES }; if (require.main !== module) return;
(async () => {
  const words = process.argv.slice(2), cpus = ['js', 'arm', 'x86'].filter(c => words.includes(c)), kinds = Object.keys(MAKERS).filter(k => words.includes(k)); if (!cpus.length) cpus.push('js', 'arm', 'x86'); if (!kinds.length) kinds.push(...Object.keys(MAKERS));
  const cases = [], hurt = {};
  await chrome(async ask => { for (const kind of kinds) { const made = await MAKERS[kind](ask); console.log('    ', made.length, kind, 'files');
    for (const m of made) { if (m.no) { cases.push({ ...m, kind, bw: 50, bh: 50 }); continue; } if (m.svg) { for (const [bw, bh] of [[48, 48], [16 + rnd(45), 16 + rnd(45)]]) cases.push({ ...m, kind, bw, bh, w: bw, h: bh, want: { w: bw, h: bh, p: Buffer.from(await ask(DRAWING, BOXED(m.file, bw, bh), bw, bh), 'base64') } }); continue; }
      const [w, h, b] = await ask(DECODE, m.mime, m.file.toString('base64')), theirs = { w, h, p: Buffer.from(b, 'base64') };
      for (const [bw, bh] of [[w, h], [1 + rnd(w), 1 + rnd(h)], [Math.ceil(w / 2), Math.ceil(h / 2)], [Math.ceil(w / 5), Math.ceil(h / 5)]]) cases.push({ ...m, kind, bw, bh, w, h, theirs }); }
    for (let i = 0; i < 700; i++) { const m = made[rnd(made.length)]; let p = Buffer.from(m.file); if (i % 6 === 0) p = p.subarray(0, rnd(p.length)); else for (let k = rnd(4); k >= 0; k--) p[rnd(2) ? rnd(p.length) : rnd(Math.min(700, p.length))] = rnd(3) ? rnd(256) : 255;
      cases.push({ file: p, bw: 1 + rnd(200), bh: 1 + rnd(200), kind, hurt: 1 }); } } });
  for (const m of missing) console.log('      left out: there is no', m);
  const data = Buffer.concat(cases.flatMap(c => [le(c.file.length), le(c.bw), le(c.bh), le(c.hurt ? 0 : 1), c.file, Buffer.alloc(-c.file.length & 3)]).concat(le(-1)));
  let first;
  await Promise.all(cpus.map(async cpu => {
    const bare = cpu === 'x86' && cpus.length > 1; // so slow that the sums of the pixels must do
    const out = await run(cpu, 'kinds', FILES, `${bare ? 0 : -1} CONSTANT ALL-OF-THEM\n` + THERE + `." START" CR ALL ." BAD " BAD# @ . ." DEPTH " SP@ U. CR BYE`, data, 600000);
    const rows = out.slice(out.indexOf('START')).split('\n').slice(1).map(s => s.trim().split(/ +/));
    if (!bare) for (const kind of kinds) for (const small of [0, 1]) { const wrong = [], far = []; let n = 0;
      cases.forEach((c, i) => { if (c.kind !== kind || c.hurt || c.no || (c.bw < c.w || c.bh < c.h) != small) return; n++;
        const want = c.want ?? shown(c.theirs, c.bw, c.bh, c.kind === 'jpeg'), [w, h, , , px] = rows[i] ?? [], got = Buffer.from(px ?? '', 'hex'), what = `${c.name} as ${c.bw} x ${c.bh}`;
        if (parseInt(w, 16) !== want.w || parseInt(h, 16) !== want.h || got.length !== want.p.length) return wrong.push(what + ': ' + rows[i]?.slice(0, 3));
        let sum = 0, top = 0; for (let k = 0; k < got.length; k++) { const d = Math.abs(got[k] - want.p[k]); sum += d; top = Math.max(top, d); } far.push([sum / got.length, top, what, (small || c.svg) && c.most || 3]); });
      far.sort((a, b) => b[0] - a[0]); const over = far.filter(f => f[0] > f[3]);
      if (n) say(!wrong.length && !over.length, cpu, n, kind, small ? 'smaller:' : 'as they are:', 'mean distance', (far.reduce((s, f) => s + f[0], 0) / far.length).toFixed(2), 'at most', [...over, ...far].slice(0, over.length + 1 > 5 ? 5 : over.length + 1).map(f => `${f[0].toFixed(2)} (one pixel ${f[1]}) ${f[2]}`).join('; '), wrong.length ? wrong.length + ' wrong: ' + wrong.slice(0, 5).join('; ') : '');
      if (process.env.FAR) console.log(far.slice(0, +process.env.FAR).map(f => `        ${f[0].toFixed(2)} ${f[1]} ${f[2]}`).join('\n')); }
    const nos = cases.map((c, i) => c.no ? i : -1).filter(i => i >= 0); say(nos.every(i => rows[i]?.join(' ').trim() === '0 0 0'), cpu, nos.length, 'that must be refused', nos.filter(i => rows[i]?.join(' ').trim() !== '0 0 0').map(i => cases[i].name + ': ' + rows[i]?.slice(0, 3)).join('; '));
    const hurts = cases.map((c, i) => c.hurt ? i : -1).filter(i => i >= 0);
    say(rows.length > cases.length && rows[cases.length].join(' ') === 'BAD 0 DEPTH F0000', cpu, hurts.length, 'damaged ones: nothing written beside,', hurts.filter(i => rows[i]?.[0] !== '0').length, 'still shown', rows[cases.length]?.join(' ') ?? out.slice(-300));
    const all = rows.slice(0, cases.length).map(r => r.slice(0, 4).join(' ')); first ??= all; const other = all.map((r, i) => r === first[i] ? -1 : i).filter(i => i >= 0);
    say(!other.length && all.length === first.length, cpu, 'the same pixels as the first machine', other.length ? other.length + ' are not: ' + other.slice(0, 5).map(i => `${i} ${cases[i].kind} ${cases[i].hurt ? 'damaged' : cases[i].name}: ${all[i]}, not ${first[i]}`).join('; ') : '');
  }));
  process.exit(bad ? 1 : 0);
})();
