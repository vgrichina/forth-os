#!/usr/bin/env node
// Where web/css.fth and web/layout.fth put things, against headless Chrome, see BROWSER.md. Run ./build.sh first.
//   layout.js [js|arm|x86 ..] [boxes|looks|damage|beside|words|pages]    without: all; the machines beside each other
//   ONE=flow SHOW=1 layout.js js boxes     one of the pages in test/layout, with all boxes of both
// Both use fonts made here, whose letters are 3 to 6 tenths of an em wide, so that the same words fit in a line. An element or
// a line of letters may be 2 pixels off (Chrome keeps fractions, we round each letter), and 1 more for each 400 down the page.
// ONE=opacity layout.js arm looks     group-opacity picture against Chrome
// SAMPLES=1 with ONE=opacity, auto-margin, flow-root or flex-min-width: direct analytic checks of that fixture
// pages: real ones, saved in build/layout/pages, which never go into git; GEOMETRY_ONLY=1 reports ARM geometry without Chrome
require('./ends');
const { spawn } = require('child_process'), fs = require('fs'), os = require('os');
const { run, CPU } = require('./paint.js');
process.chdir(__dirname + '/..');
const DIR = 'build/layout'; fs.mkdirSync(DIR + '/pages', { recursive: true });
const FILES = ['html', 'letters', 'css', 'rules', 'classes', 'layout', 'grid', 'places'].map(f => `web/${f}.fth`);
const files = cpu => { if (cpu === 'js') return FILES; fs.writeFileSync(DIR + '/high.fth', 'HEX 2D00000 DP !\n'); return [DIR + '/high.fth', ...FILES]; };  // below the stacks there is no room
const own = fs.readdirSync('test/layout').filter(f => f.endsWith('.htm') && (!process.env.ONE || f === process.env.ONE + '.htm')).sort();
let bad = 0;

// A font of blocks: all the same outline, but as wide as width(c) says, in thousandths of an em
function font(width) {
  const be = (n, ...v) => Buffer.concat(v.map(x => { const b = Buffer.alloc(n); n === 2 ? b.writeUInt16BE(x & 0xFFFF) : b.writeUInt32BE(x >>> 0); return b; }));
  const block = Buffer.concat([be(2, 1, 50, 0, 250, 500, 3, 0), Buffer.from([1, 1, 1, 1]), be(2, 50, 0, 200, 0, 0, 500, 0, -500), Buffer.alloc(0)]);
  const N = 0x7F - 0x20 + 0x60 + 1, code = i => i < 0x60 ? 0x1F + i : 0x40 + i, one = Buffer.concat([block, Buffer.alloc(-block.length & 3)]), blank = i => i === 1 || i === 0x61, glyf = Buffer.concat(Array.from({ length: N }, (_, i) => blank(i) ? Buffer.alloc(0) : one));   // 1: blank
  const map = be(2, 4, 40, 0, 6, 4, 1, 2, 0x7E, 0xFF, 0xFFFF, 0, 0x20, 0xA0, 0xFFFF, 1 - 0x20, 0x60 - 0xA0, 1, 0, 0, 0);
  map.writeUInt16BE(map.length, 2);
  const T = { 'OS/2': be(2, 4, 500, 400, 5, 0, ...Array(26).fill(0), 0, 0x40, 0x20, 0xFF, 800, -200, 0, 800, 200, 0, 0, 0, 0, 500, 700, 0, 32, 2), cmap: Buffer.concat([be(2, 0, 1, 3, 1), be(4, 12), map]), glyf,
    head: Buffer.concat([be(4, 0x10000, 0x10000, 0, 0x5F0F3CF5), be(2, 0, 1000), Buffer.alloc(16), be(2, 0, 0, 300, 500, 0, 8, 2, 1, 0)]),
    hhea: Buffer.concat([be(4, 0x10000), be(2, 800, -200, 0, 600, 0, 0, 600, 1, 0, 0, 0, 0, 0, 0, 0, N)]),
    hmtx: be(2, ...Array.from({ length: N }, (_, i) => [i ? width(code(i)) : 600, 50]).flat()),
    loca: be(4, ...Array.from({ length: N + 1 }, (_, i) => Array.from({ length: i }, (_, k) => blank(k) ? 0 : one.length).reduce((a, b) => a + b, 0))),
    maxp: be(2, 1, 0, N, 4, 1, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0), name: be(2, 0, 0, 6), post: Buffer.concat([be(4, 0x30000), Buffer.alloc(28)]) };
  const names = Object.keys(T).sort(), n = names.length; let p = 12 + 16 * n; const dir = [be(4, 0x10000), be(2, n, 128, 3, n * 16 - 128)], body = [];
  const sum = b => { let s = 0; for (let i = 0; i + 3 < b.length; i += 4) s = s + b.readUInt32BE(i) >>> 0; return s; };
  for (const k of names) { const t = Buffer.concat([T[k], Buffer.alloc(-T[k].length & 3)]); dir.push(Buffer.from(k), be(4, sum(t), p, T[k].length)); body.push(t); p += t.length; }
  const f = Buffer.concat([...dir, ...body]); return Buffer.concat([f, Buffer.alloc(Math.max(0, 0x1004 - f.length))]);
}
const FONT = font(c => c === 32 || c === 160 ? 300 : 300 + c * 7 % 4 * 100), MONO = font(() => 600);

// Every tag gets a number i, so that both can say which element they mean
const numbered = html => { let i = 0; return html.replace(/(<style[^]*?<\/style>)|<([a-z][a-z0-9]*)(?=[\s>])/gi, (m, style, tag) => style || `<${tag} i=${++i}`); };
// Pages one after the other for DATA: the fonts, then the length of each and its text
const packed = pages => Buffer.concat([FONT, MONO].flatMap(b => [Buffer.from(new Uint32Array([b.length]).buffer), b]).concat(pages.flatMap(p => {
  const b = Buffer.from(p); return [Buffer.from(new Uint32Array([b.length]).buffer), b, Buffer.alloc(-b.length & 3)]; })));
const WORDS = `VARIABLE AT  DATA AT !
: PAGE   ( -- a u ) AT @ 4 + AT @ @  DUP 7 + -4 AND AT +! ;
: FONTS  PAGE 0 FONT+ DROP  PAGE 2 FONT+ DROP ;
: I.     ( n -- ) S" i" ATTR-OF IF TYPE ELSE ." 0" THEN SPACE ;
: UP-OF  ( n -- n' ) DUP BEGIN 1- 2DUP NEXT-OF < UNTIL NIP ;
: .REC   ( rec -- )
  DUP KIND-OF 1 = IF ." L " DUP NODE-AT DUP TAG-OF 1 = IF UP-OF THEN I. ELSE DUP KIND-OF 3 = IF DROP EXIT THEN ." B " DUP NODE-AT I. THEN
  DUP X-OF .  DUP Y-OF .  DUP W-OF .  DUP REC-H .  DROP CR ;
: LAID   ( width -- ) LAYOUT  DECIMAL ." PAGE " PAGE-W . PAGE-H . CR  -1 LAST-NODE ! ['] .REC FOR-BOXES HEX ;
`;

async function chrome(work) {
  const dir = fs.mkdtempSync(os.tmpdir() + '/forth-layout-');
  const q = spawn(process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--no-first-run', '--user-data-dir=' + dir,
    '--remote-debugging-port=0', '--hide-scrollbars', '--mute-audio', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const gone = new Promise(r => q.on('close', r));
  try {
    const debug = await new Promise((ok, no) => { let s = ''; q.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/127[^\s]*/); if (m) ok(m[0]); }); q.on('close', () => no(Error(s))); });
    const list = await (await fetch(debug.replace(/^ws(.*?\d+)\/.*/, 'http$1/json'))).json();
    const ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl), wait = new Map(); let id = 0;
    await new Promise(r => ws.onopen = r);
    ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id) { const [ok, no] = wait.get(m.id); m.error ? no(Error(m.error.message)) : ok(m.result); } };
    const send = (method, params = {}) => new Promise((ok, no) => { wait.set(++id, [ok, no]); ws.send(JSON.stringify({ id, method, params })); });
    await work(send); ws.close();
  } finally { q.kill(); await gone; fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5 }); }
}
const FACES = [['T', FONT], ['M', MONO]].flatMap(([n, b]) => ['normal', 'bold'].flatMap(w => ['normal', 'italic'].map(s =>
  `@font-face{font-family:${n};font-weight:${w};font-style:${s};src:url(data:font/ttf;base64,${b.toString('base64')})}`))).join('') +
  '*{font-family:T!important}pre,code,tt,kbd,samp,textarea{font-family:M!important}';
// In the page: elements with a box, and the lines of letters of each text
const ASK = `(async () => { await document.fonts.load('20px T'); await document.fonts.load('20px M'); await document.fonts.ready; const out = [], R = document.createRange();
  const line = (k, e, r) => out.push([k, +e.getAttribute('i') || 0, r.left, r.top, r.width, r.height].map(x => typeof x === 'number' ? Math.round(x * 10) / 10 : x));
  for (const e of document.querySelectorAll('[i]')) { const s = getComputedStyle(e); if (!e.getClientRects().length) continue;
    if (s.display !== 'inline' || e.tagName === 'IMG') line('B', e, e.getBoundingClientRect()); }
  const W = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  while (W.nextNode()) { R.selectNodeContents(W.currentNode); for (const r of R.getClientRects()) if (r.width) line('L', W.currentNode.parentNode, r); }
  return { out, h: Math.max(document.documentElement.getBoundingClientRect().height, document.documentElement.scrollHeight > innerHeight ? document.documentElement.scrollHeight : 0), font: document.fonts.check('20px T') }; })()`;

const parts = s => { const b = {}, l = []; let h = 0;
  for (const x of s) { const [k, i, ...r] = x; if (k === 'B') { if (i && !b[i]) b[i] = r; } else if (r[2] > 0) l.push([i, ...r]); } return { b, l }; };
// Pieces of one line that touch are one
const joined = (l, name) => { const o = []; for (const r of l) { const p = o.find(p => p[0] === r[0] && Math.abs(p[2] - r[2]) < 2 && r[1] - p[1] - p[3] > -3 && r[1] - p[1] - p[3] < (/^inline/.test(name) ? 50 : 3)); if (p) p[3] = r[1] + r[3] - p[1]; else o.push([...r]); } return o; };
async function boxes(cpus) {
  const pages = own.map(f => numbered(fs.readFileSync('test/layout/' + f, 'utf8'))), want = [];
  const autoSamples = process.env.SAMPLES && process.env.ONE === 'auto-margin';
  const flowSamples = process.env.SAMPLES && process.env.ONE === 'flow-root';
  const flexMinSamples = process.env.SAMPLES && process.env.ONE === 'flex-min-width';
  const flexMinBoxes = {2:[0,0,200,20], 3:[0,0,150,20], 4:[150,0,50,20], 5:[0,20,200,20], 6:[0,20,150,20], 7:[150,20,50,20], 8:[0,40,200,20], 9:[0,40,150,20], 10:[150,40,50,20]};
  const flowBoxes = {3:[0,0,100,40], 4:[100,0,200,60], 5:[100,0,60,60], 6:[0,60,300,10], 7:[0,70,300,50], 8:[0,80,300,20]};
  // Integer browser coordinates, with one pixel of rounding allowed for fractional auto margins.
  const autoX = {3:100.5, 4:186, 5:15, 6:88.5, 8:0, 9:261, 11:34.2, 12:147.6, 13:226.8,
    15:45, 16:0, 18:0, 19:261, 21:0, 22:261, 24:7.5, 25:52.5, 27:0};
  for (let i = 0; i < 8; i++) autoX[29 + i] = 25 * i + (2 * i + 1) * 106 / 16;
  const widths = process.env.WIDE ? [640, 768, 1024, 1280, 1536] : [360, 500];
  const kept = p => `${DIR}/chrome-${require('crypto').createHash('md5').update(p + ASK + FACES + (process.env.WIDE ? widths.join() : "")).digest('hex')}.json`, news = [];   // what Chrome said of the same page before
  for (const p of pages) if (!fs.existsSync(kept(p))) news.push(p);
  const asked = (async () => { if (autoSamples || flowSamples || flexMinSamples) return; if (news.length) await chrome(async send => {
    for (const p of news) { const said = []; for (const w of widths) {
      await send('Emulation.setDeviceMetricsOverride', { width: w, height: Math.floor(w * 16 / 9), deviceScaleFactor: 1, mobile: false });
      const { frameTree } = await send('Page.getFrameTree');
      await send('Page.setDocumentContent', { frameId: frameTree.frame.id, html: (/<head>/.test(p) ? p.replace('<head>', `<head><style>${FACES}</style>`) : p.replace('<title', `<style>${FACES}</style><title`)).replace(/(<script[^>]*) src=/, '$1 not=') });
      const r = await send('Runtime.evaluate', { expression: ASK, returnByValue: true, awaitPromise: true });
      if (!r.result.value) throw Error(JSON.stringify(r)); said.push(r.result.value);
    } fs.writeFileSync(kept(p), JSON.stringify(said)); } });
    for (const p of pages) want.push(...JSON.parse(fs.readFileSync(kept(p)))); })();
  const text = WORDS + `: ALL FONTS ${pages.length} FOR PAGE PARSE ${widths.map(w => w.toString(16).toUpperCase() + " LAID").join(" ")} NEXT ." DONE" CR ;\nALL BYE`.replace(`${pages.length} FOR`, pages.length.toString(16).toUpperCase() + ' FOR');
  const outs = await Promise.all(cpus.map(c => run(c, 'boxes', files(c), text, packed(pages)))); await asked;
  let first;
  cpus.forEach((cpu, k) => {
    const s = outs[k].slice(outs[k].indexOf('PAGE '));
    if (!/DONE/.test(s)) { bad++; console.log(`${cpu}: stopped: ${outs[k].slice(-300)}`); return; }
    first ??= s.split('DONE')[0]; if (s.split('DONE')[0] !== first) { bad++; console.log(`${cpu}: not the same as ${cpus[0]}`); }
    if (k) return;
    s.split('DONE')[0].split('PAGE ').slice(1).forEach((t, n) => {
      const lines = t.trim().split('\n'), [, h] = lines[0].split(' ').map(Number), rows = lines.slice(1).map(x => { const a = x.trim().split(' '); return [a[0], ...a.slice(1).map(Number)]; });
      const us = parts(rows);
      if (flowSamples || flexMinSamples) {
        const expected = flowSamples ? flowBoxes : flexMinBoxes;
        const wrong = Object.entries(expected).filter(([i, r]) => !us.b[i] || r.some((v, k) => Math.abs(us.b[i][k] - v) > 1));
        bad += wrong.length;
        console.log(`${own[Math.floor(n / widths.length)]} ${widths[n % widths.length]}: ${Object.keys(expected).length - wrong.length} of ${Object.keys(expected).length} boxes`);
        for (const [i, r] of wrong) console.log(`  element ${i}: ${us.b[i]}, expected ${r}`);
        return;
      }
      if (autoSamples) {
        const wrong = Object.entries(autoX).filter(([i, x]) => !us.b[i] || Math.abs(us.b[i][0] - x) > 1);
        bad += wrong.length;
        console.log(`${own[Math.floor(n / widths.length)]} ${widths[n % widths.length]}: ${Object.keys(autoX).length - wrong.length} of ${Object.keys(autoX).length} auto margin positions`);
        for (const [i, x] of wrong) console.log(`  element ${i}: x ${us.b[i]?.[0]}, expected ${x}`);
        return;
      }
      const them = parts(want[n].out), name = own[Math.floor(n / widths.length)].slice(0, -4) + ' ' + (widths[n % widths.length]), wrong = []; let off = 0, count = 0;
      const near = (a, b) => a && a.every((x, i) => { const d = Math.abs(x - b[i]); if (d <= 2 + (i === 1 ? b[1] / 400 : 0) + (/^old/.test(name) ? 2 : 0)) { off = Math.max(off, d); return true; } });
      if (/^old/.test(name)) for (const i of [1, 4]) delete them.b[i];         // without a doctype Chrome makes the body as high as the window
      for (const i in them.b) { count++; if (!near(us.b[i], them.b[i])) wrong.push(`element ${i} ${[...pages[Math.floor(n / widths.length)].matchAll(/<([a-z0-9]+) i=(\d+)[^>]*/g)].find(m => m[2] === i)?.[0]}>: ${us.b[i]}, Chrome ${them.b[i]}`); }
      const a = joined(us.l, name), b = joined(them.l, name);
      b.forEach((r, j) => { count++; const q = a.find(x => x[0] === r[0] && near(x.slice(1), r.slice(1))); if (!q) wrong.push(`letters in ${r[0]}: Chrome ${r.slice(1)}, ours ${a.filter(x => x[0] === r[0]).map(x => x.slice(1).join()).join(' / ')}`); });
      for (const r of a) if (+r[0] && !new RegExp(`<input i=${r[0]} `).test(pages[Math.floor(n / widths.length)]) && !b.some(q => q[0] === r[0] && near(r.slice(1), q.slice(1)))) wrong.push(`letters in ${r[0]} at ${r.slice(1)}, not in Chrome`);
      if (!/^old/.test(name) && !near([0, h], [0, want[n].h])) wrong.push(`page ${h} high, Chrome ${want[n].h}`);
      if (process.env.SHOW) console.log(lines.join('\n'), want[n].out.map(x => x.join(' ')).join('\n'));
      bad += wrong.length; console.log(`${name}: ${count - wrong.length} of ${count} the same, at most ${off.toFixed(1)} off${wrong.map(w => '\n  ' + w).join('')}`);
    });
  });
}

// --- the words of BROWSER.md at the prompt, with a disk in memory ---
const SITE = { 'a.htm': '<!doctype html><title>One</title><link rel=stylesheet href=s.css><link rel="stylesheet" media=print href=p.css><link rel=stylesheet href=none.css><p id=x class="n k">Hi <a href="b.htm?q=1&amp;r=2">there</a><div class=w>wide <a href=/c.htm><b>bold</b></a></div><ul><li>1<li>2</ul>',
  's.css': '.w{width:100px;margin-left:50px;background:#123456} p{margin:0}', 'p.css': 'p{display:none}', 'd.txt': 'plain <b>text',
  'i.htm': '<style>@charset "utf-8";/* */@import url("i1.css");@import "i2.css" print;@import \'i2.css\' (prefers-color-scheme: dark) and (not (prefers-contrast: more));@import url(i3.css) layer(x) screen;i{color:rgb(var(--c))}</style><i>i</i> <b>b</b> <u>u</u>',
  'i1.css': '@import "i1.css";@import "i4.css";:root{--c:1 2 3}', 'i2.css': '*{color:red;display:none}', 'i3.css': 'b{color:#010204}', 'i4.css': '@import url( i1.css );u{color:#010205}' };
function disk() {                                     // FAT16 of 8 MB, files in /web
  const per = 4, fats = 20, root = 32, start = 1 + fats + root, total = start + 4200 * per, img = Buffer.alloc(total * 512), fat = Buffer.alloc(fats * 512); let free = 2;
  img[0] = 0xEB; img[2] = 0x90; img.writeUInt16LE(512, 11); img[13] = per; img.writeUInt16LE(1, 14); img[16] = 1; img.writeUInt16LE(root * 16, 17);
  img.writeUInt16LE(total, 19); img[21] = 0xF8; img.writeUInt16LE(fats, 22); img[510] = 0x55; img[511] = 0xAA; fat.writeUInt16LE(0xFFF8, 0); fat.writeUInt16LE(0xFFFF, 2);
  const store = d => { const n = Math.max(1, Math.ceil(d.length / 512 / per)), at = free; d.copy(img, (start + (at - 2) * per) * 512);
    for (let i = 0; i < n; i++) fat.writeUInt16LE(i === n - 1 ? 0xFFFF : at + i + 1, (at + i) * 2); free += n; return at; };
  const entry = (name, at, size, kind) => { const e = Buffer.alloc(32), [a, b = ''] = name.toUpperCase().split('.'); e.write(a.padEnd(8) + b.padEnd(3)); e[11] = kind; e.writeUInt16LE(at, 26); e.writeUInt32LE(size, 28); return e; };
  entry('web', store(Buffer.concat(Object.entries(SITE).map(([n, s]) => entry(n, store(Buffer.from(s)), s.length, 0x20)))), 0, 0x10).copy(img, (1 + fats) * 512);
  fat.copy(img, 512); return img;
}
async function words(cpus) {
  fs.writeFileSync(DIR + '/fat.fth', fs.readFileSync('forth/fat.fth', 'latin1').replace(/\\ --- a system saved[^]*/, 'MOUNT\n'), 'latin1');
  await Promise.all(cpus.map(async cpu => {
    const mem = `${DIR}/md-${cpu}.fth`;
    fs.writeFileSync(mem, `HEX ${CPU[cpu].data.toString(16)} ${cpu === 'js' ? '' : 'PHYS '}CONSTANT DISK
: SECTOR SWAP 9 LSHIFT DISK + SWAP 200 MOVE ; : 2SWAP ROT >R ROT R> ; : BYTES> MOVE ;\n: NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;\n${cpu === 'arm' ? ': NOTE-READ 2DROP DROP ;\n' : ''}2D00000 DP !\n`);
    const s = await run(cpu, 'words', [...cpu === 'arm' ? [] : cpu === 'x86' ? ['forth/source.fth'] : [], mem, DIR + '/fat.fth', 'web/url.fth', 'web/html.fth', 'web/text.fth', 'web/letters.fth', 'web/css.fth', 'web/rules.fth', 'web/classes.fth', 'web/layout.fth', 'web/grid.fth', 'web/places.fth', 'web/get.fth'],
`SP@ VARIABLE WAS WAS !
: ID. ( n -- ) DUP . NAME-OF TYPE SPACE ;
: KINDS ( a n -- ) FOR DUP C@ . DUP 1+ C@ . DUP 2 + W@ . DUP 4 + 5 FOR DUP @ . 4 + NEXT DROP DUP 1C + @ . CR 20 + NEXT DROP CR ;
." #GO" CR S" /web/a.htm" GET PARSE
S" a" SELECT EACH .HREF   S" p.n" SELECT EACH .TEXT CR  S" #x" SELECT FIRST . CR  S" ul li" SELECT EACH .TEXT CR
360 LAYOUT SHEETS DECIMAL 360 LAYOUT .BOXES HEX
S" div" SELECT FIRST NODE-Y . CR  S" b" SELECT FIRST DUP NODE-Y 60 SWAP 4 + LINK-AT-XY ID. 0 0 LINK-AT-XY . CR
0 200 PAINT-LIST KINDS  30 1 PAINT-LIST KINDS
3 ZOOM ! 360 LAYOUT PAGE-W . PAGE-H . S" div" SELECT FIRST NODE-Y . 1 ZOOM ! CR
S" /web/none.htm" GET SWAP DROP . CR  S" /web/d.txt" GET TYPE CR  S" https://x.org/" GET SWAP DROP . CR
S" <div style='border:2px solid #2060a0'>a</div><div style='border:rgb(1,2,3) 1px solid'></div><div style='border:solid;border-color:#00ff00 red'></div>" PARSE 168 LAYOUT 0 80 PAINT-LIST KINDS
S" <style>i,b{display:block;height:9px;background:#040506}b{-webkit-mask-image:url(x.svg);mask-image:url(x.svg)}b.n{mask:none;-webkit-mask-image:none}</style><i></i><b></b><b class=n></b>" PARSE 168 LAYOUT 0 80 PAINT-LIST KINDS
S" <style>img{display:block;width:9px;height:9px}</style><img style='object-fit:cover'><img style='object-fit:contain'><img style='object-fit:cover;object-fit:fill'><p>a&#x1F353;b&#xFE0F;c&#x2603;d&#x2192;e" PARSE 168 LAYOUT 0 80 PAINT-LIST KINDS
S" /web/d.txt" GET PARSE SHEETS S" b" SELECT FIRST . S" /web/a.htm" GET PARSE SHEETS S" b" SELECT FIRST . PLAIN @ . CR
S" <style>:root{--b:10 20 30;--o:50%;--c:rgb(var(--b));--d:rgb(var(--b) / var(--o));--e:rgb(var(--zz))}i{color:green;color:var(--c)}b{color:green;color:var(--d)}u{color:green;color:var(--e)}s{color:green;color:rgb(from red r g b)}em{color:light-dark(#010203,red)}p{color:rgb(var(--q,1 2 3) / var(--qq,100%))}q{color:rgb(a,b,c)}@media (prefers-color-scheme:dark){em{color:red}}@media (not (prefers-color-scheme: dark)) and (prefers-contrast: more){em{color:blue}}</style><i>1</i> <b>2</b> <u>3</u> <s>4</s> <em>5</em> <p>6</p><q>7</q>" PARSE 168 LAYOUT 0 80 PAINT-LIST KINDS
S" /web/i.htm" GET PARSE SHEETS 168 LAYOUT 0 80 PAINT-LIST KINDS #LINKED @ . CR
S" <p>at <i>the" PARSE S" i" SELECT EACH .TEXT CR DECIMAL 100 LAYOUT .LINES  SHEETS 100 LAYOUT PAGE-H . CR
0 0 PARSE 100 LAYOUT .BOXES 0 10 PAINT-LIST . DROP CR
0 LAYOUT -5 LAYOUT 99999999 LAYOUT PAGE-W . CR
S" <style>p::after{content:'';display:block}</style><p>x</p>" PARSE 168 LAYOUT #NODES @ 1- DUP TAG-OF T span = . DUP PLACE-OF . TEXT-OF NIP . ." SOURCELESS" CR
." DEPTH " SP@ WAS @ = . ." #END" CR BYE`, disk());
    let got = s.split('#GO\n')[1]?.split('#END')[0] || s.slice(-500);
    fs.writeFileSync(`${DIR}/words-${cpu}`, got);
    got = got.replace(/ line \w+ \n/g, '\n');
    if (got !== WANT_WORDS) { bad++; console.log(cpu + ' said:\n' + got); } else console.log(cpu + ': all as it should be');
  }));
}
// The 16px built-in font rounds its full cell (16 rows per 14px em) to 18px.
const WANT_WORDS = `b.htm?q=1&r=2
/c.htm
Hi there
A 
12
none.css ?
2 html 0 0 360 112\x20
9 body 8 8 344 88\x20
10 p 8 8 344 18\x20
14 div 58 26 100 18\x20
19 ul 8 60 344 36\x20
20 li 48 60 304 18\x20
22 li 48 78 304 18\x20
1A\x20
10 a 0 
1 0 0 0 0 168 200 FFFFFF 0 
2 0 10 8 8 11 12 0 3\x20
2 0 10 19 8 28 12 EE 5\x20
1 0 0 19 18 28 1 EE 0 
1 0 0 3A 1A 64 12 123456 0\x20
2 0 10 3A 1A 22 12 0 5\x20
2 1 10 5C 1A 1D 12 EE 4\x20
1 0 0 5C 2A 1D 1 EE 0\x20
2 0 10 30 3C 8 12 0 1\x20
2 0 10 25 3C 5 12 0 1\x20
2 0 10 30 4E 8 12 0 1\x20
2 0 10 25 4E 5 12 0 1\x20

1 0 0 0 30 168 1 FFFFFF 0 

A20 154 4F 
none.htm ?
it cannot be read
0 
plain <b>text
no network
0 
1 0 0 0 0 168 80 FFFFFF 0 
4 0 0 8 8 158 16 2060A0 2\x20
2 0 10 A A 8 12 0 1\x20
4 0 0 8 1E 158 2 10203 1\x20
1 0 0 8 20 158 3 FF00 0\x20
1 0 0 8 23 158 3 FF00 0\x20
1 0 0 8 20 3 6 FF0000 0\x20
1 0 0 15D 20 3 6 FF0000 0\x20

1 0 0 0 0 168 80 FFFFFF 0 
1 0 0 8 8 158 9 40506 0 
1 0 0 8 1A 158 9 40506 0 

1 0 0 0 0 168 80 FFFFFF 0 
3 0 0 8 8 9 9 1 0 
3 0 0 8 11 9 9 2 0 
3 0 0 8 1A 9 9 0 0 
2 0 10 8 33 4F 12 0 8\x20

0 none.css ?
11 0 
1 0 0 0 0 168 80 FFFFFF 0 
2 2 10 8 8 8 12 A141E 1\x20
2 0 10 10 8 4 12 0 1\x20
2 1 10 14 8 8 12 81868B 1\x20
2 0 10 1C 8 4 12 0 1\x20
2 0 10 20 8 8 12 8000 1\x20
1 0 0 20 18 8 1 8000 0 
2 0 10 28 8 4 12 0 1\x20
2 0 10 2C 8 8 12 8000 1\x20
1 0 0 2C 12 8 1 8000 0 
2 0 10 34 8 4 12 0 1\x20
2 2 10 38 8 8 12 10203 1\x20
2 0 10 40 8 0 12 0 1\x20
2 0 10 8 2A 8 12 10203 1\x20
2 0 10 8 4C 8 12 0 1\x20

1 0 0 0 0 168 80 FFFFFF 0 
2 2 10 8 8 5 12 10203 1\x20
2 0 10 D 8 4 12 0 1\x20
2 1 10 11 8 8 12 10204 1\x20
2 0 10 19 8 4 12 0 1\x20
2 0 10 1D 8 8 12 10205 1\x20
1 0 0 1D 18 8 1 10205 0 

3 
the
16 8 20 18 at\x20
16 28 24 18 the
50\x20
1 html 0 0 100 8 
3 body 8 8 84 0 
1 
8192 
-1 0 0 SOURCELESS
DEPTH 0 `;

// --- broken pages: no fault, no hang, nothing written past the end, the stack as before ---
function broken(many) {
  let seed = +process.env.SEED || 1; const rnd = n => (seed = Math.imul(seed, 1103515245) + 12345 >>> 0, (seed >>> 8) % n);
  const x = (s, n) => s.repeat(n), css = s => `<!doctype html><style>${s}</style><div class=a id=b>one <b>two</b><p class=a>three</div>`, list = {
    'deep div': x('<div>', 3000) + 'x', 'deep b': x('<b>', 3000) + 'x', 'deep span': x('<span>', 2000) + 'x' + x('</span>', 1999) + 'y', 'deep list': x('<ul><li>a', 400), 'deep table': x('<table><tr><td>a<td>', 150) + 'x',
    'deep flex': x('<div style="display:flex">a', 300), 'deep inline-block': x('<div style="display:inline-block">a', 300), 'deep float': x('<div style="float:left">a', 300), 'deep quote': x('<blockquote>a', 500),
    'deep selector': css(x('div ', 3000) + '{color:red}' + x('div>', 500) + 'b{color:red}' + x('.a', 2000) + '{color:red}'), 'many rules': css(x('.a b,#b p,div>b{color:red;margin:1px 2px}', 6000)),
    'open brackets': css('.a{width:' + x('calc(', 4000) + '1px}') + css('.a{width:' + x('(', 4000)), 'many braces': css(x('{', 5000) + x('}', 5000) + x('[', 3000) + '@media' + x('(', 3000)),
    'var': css(':root{--a:var(--b);--b:var(--a);--c:var(--c);--d:var(--e,var(--f,1px))}.a{width:var(--a);height:var(--c);margin:var(--d);color:var(--zz)}'),
    'var grows': css(':root{--a:1px 1px;' + Array.from({ length: 24 }, (_, i) => `--${String.fromCharCode(98 + i)}:var(--${String.fromCharCode(97 + i)}) var(--${String.fromCharCode(97 + i)});`).join('') + '}.a{margin:var(--y)}'),
    'large numbers': css('.a{width:99999999999px;margin:-999999999px 2147483647px;padding:1e30em;font-size:1e9px}b{font-size:99999rem;line-height:1e20;border:999999px solid}p{width:-1e9%;height:2147483648px;margin-top:-2147483648px}'),
    'large letters': css('b{font-size:5000px}p{font-size:0;line-height:0}.a{font-size:.0001px;text-indent:-99999px}'), 'division': css('.a{width:calc(1px/0);height:calc(1px*99999999*99999999);line-height:0;flex:0 0 0}*{display:flex;flex-grow:0;flex-shrink:0}'),
    'spans': '<table border=99999 cellpadding=99999 cellspacing=-5><tr><td colspan=99999999 rowspan=99999999>a<td colspan=0 rowspan=0>b<td colspan=-1>c<tr><td width=999999999>d<td width=200%>e</table>',
    'long word': '<p>' + x('abcdefghij', 20000), 'long text': '<p>' + x('some words ', 20000), 'many cells': '<table>' + x('<tr>' + x('<td>ab', 40), 150), 'wide table': '<table><tr>' + x('<td>ab', 3000), 'uneven table': '<table>' + x('<tr><td rowspan=3 colspan=2>a<td>b', 800),
    'many floats': x('<i style="float:left;width:7px">a</i>b ', 3000), 'many blocks': x('<p>a', 8000), 'all displays': ['table', 'table-row', 'table-cell', 'inline-flex', 'list-item', 'inline-block', 'flex', 'grid', 'contents', 'none', 'run-in'].map(d => `<span style="display:${d}">a<div>b</div><td>c`).join(''),
    'positions': css('*{position:absolute;inset:-99999999px 99999999px;z-index:99999999999;transform:translate(99999999px,-1e30%);overflow:hidden}p{position:fixed;top:1e9px;height:1e9px}b{position:sticky;top:-1e9%;z-index:-9999999999}'),
    'deep absolute': '<style>i{position:absolute;left:1px;top:100%;z-index:1;overflow:hidden}</style>' + x('<i>a', 1000), 'many absolute': '<style>i{position:absolute;left:1px}i i{z-index:2}</style>' + x('<i>a<i>b</i></i>', 3000),
    'many fixed': '<style>i{position:fixed;bottom:0}b{position:sticky;top:0;display:block;overflow:hidden}</style>' + x('<i>a</i><b>c</b>', 2000), 'deep fixed': x('<div style="position:fixed;z-index:3">a', 400), 'deep sticky': x('<div style="position:sticky;top:3px;transform:translatex(1px)">a', 400),
    'transform': css('.a{transform:translate(;translate:1px 2px 3px 4px 5px}b{transform:translate(1px,2px,3px) rotate(1deg) translate3d(}p{transform:' + x('translate(1px) ', 3000) + ';inset:' + x('1px ', 3000) + ';--x:1px;top:var(--x);--x:' + x('a', 9000) + '}'),
    'grids': css('*{display:grid;grid-template-columns:repeat(99999999,1px) 1e9fr -5px minmax(99999999px,1px) minmax(0,0fr);gap:99999999px -9999px;grid-column:-99999/99999;grid-row:99999999/span 99999999;order:-99999999}') + css('*{display:grid;grid-template-columns:repeat(auto-fill,0) 100%;grid-column:span 0/-0;grid-row:-1/-128}'),
    'broken tracks': css(['repeat(', 'repeat(auto-fill', 'repeat(auto-fit,minmax(', 'repeat(2,repeat(3,1px))', '[', '[a', 'minmax(1fr', 'repeat(-1,1px)', 'repeat(auto-fill,1px) repeat(auto-fill,1px)', 'repeat(3,' + x('1fr ', 3000) + ')', x('1fr ', 3000), 'fit-content(', '1fr/'].map(t => `.a,b{display:grid;grid-template-columns:${t};grid:${t}/${t};grid-area:${t}}`).join('')),
    'many tracks': '<style>div{display:grid;grid-template-columns:repeat(64,1fr);gap:1px}i{grid-column:span 64;grid-row:span 60}</style><div>' + x('<i>a</i><b>b</b>', 2000), 'many rows': '<style>div{display:grid;grid-template-columns:1fr 1fr}i{grid-row:127/span 63}</style><div>' + x('<i>a</i>', 3000),
    'many lists': css(Array.from({ length: 3000 }, (_, i) => `.a{grid-template-columns:${i}px 1fr ${i * 7}px}`).join('')) , 'deep grid': x('<div style="display:grid;grid-template-columns:auto 1fr">a', 300), 'deep column': x('<div style="display:flex;flex-direction:column-reverse;height:99px;justify-content:space-around">a', 300),
    'looks': css('*{border-radius:99999999px;box-shadow:99999999px -99999999px 99999999px 99999999px rgb(0 0 0/50%);background:linear-gradient(1e30deg,red -99999999px,blue 99999999%);opacity:1e-9}b{border-radius:-5px;box-shadow:0 0 -9px -99999px red;opacity:-3}p{border-radius:1e9%;opacity:50%;border:9px solid rgb(1 2 3/40%);overflow:hidden;background:url(a.png) 99999999% -99999999px/cover}'),
    'broken looks': css(['linear-gradient(', 'linear-gradient()', 'linear-gradient(red)', 'linear-gradient(to,red,blue)', 'linear-gradient(to top bottom left,red,blue)', 'linear-gradient(' + x('red,', 3000) + 'blue)', 'linear-gradient(' + x('linear-gradient(', 3000), 'url(', 'url("', 'url()', 'url(' + x('a', 9000) + ')', x('url(a),', 3000), 'color-mix(', 'color-mix(in oklab)', 'color-mix(in srgb,red 0%,blue 0%)', x('color-mix(in srgb,', 3000), 'oklch(', 'oklch(1e30 1e30 1e30/1e30)', 'oklab(-9 -9 -9)', 'color(srgb', 'linear-gradient(red 50%,blue 20%,lime,tan -9px)']
      .map(t => `.a,b,p{background:${t};background-image:${t};color:${t};box-shadow:1px 2px 3px ${t};border-radius:${t};opacity:${t};background-position:${t};background-size:${t}}`).join('')),
    'many shadows': '<style>i{box-shadow:0 0 9px red;border-radius:9px;overflow:hidden;display:block;background:linear-gradient(9deg,red,blue)}</style>' + x('<i>a', 1500), 'many gradients': css(Array.from({ length: 3000 }, (_, i) => `.a{background:linear-gradient(${i}deg,red,blue)}`).join('')),
    'made up': css('*::before,.a::after,b::before,p::before{content:"' + x('\\41 ', 3000) + '";position:absolute;display:flex}b::after{content:"') + css('.a::before{content:"\\"}b::before{content:"\\110000\\0\\ffffffffffff"}::before::after{content:"x"}.a::before b{content:"y"}'),
    'many made up': '<style>i::before{content:"a"}i::after{content:"b";display:block}</style>' + x('<i>', 3000), 'made beside': '<style>i::before{content:""}b::after{content:"\\1f353"}</style>' + x('<i>a</i><b>c</b>', 3000),
    'all orders': '<div style="display:flex;flex-flow:row-reverse wrap">' + Array.from({ length: 2000 }, (_, i) => `<i style="order:${i * 7919 % 999 - 500}">a</i>`).join(''),
    'nothing': '', 'a nought': 'a\0b<style>a{\0}b\0{color:\0}</style><p>c', 'style only': '<style>p{', 'bytes': Array.from({ length: 3000 }, () => String.fromCharCode(rnd(256))).join(''),
    'pictures': '<img width=99999999 height=99999999><img width=-5 height=-5><img width=0 height=0><img width=100% height=50%><img style="width:1e9px;height:auto">', 'many classes': css(Array.from({ length: 4000 }, (_, i) => `.c${i}{color:#${(i + 4096).toString(16)}}`).join('')) + `<p class="${Array.from({ length: 4000 }, (_, i) => 'c' + i).join(' ')}">x` };
  const bits = ['{', '}', '/*', '*/', '"', "'", '(', ')', 'url(', 'calc(', 'var(--', '@media (max-width:', '<style>', '</style>', '<table>', '<td>', '</div>', '<div style="', 'float:left;', 'display:flex;', 'width:-1px;', '\\', '!', ';', ':', ',', '>', '<', '\0', '\xff', '&', '#', '<!--', '9999999999', '<tr>', '<li>', '%', 'em'];
  for (let i = 0; i < many; i++) {
    let s = Buffer.from(fs.readFileSync('test/layout/' + own[i % own.length])).toString('latin1');
    for (let k = 1 + rnd(12); k--;) { const a = rnd(s.length), b = a + rnd(rnd(4) ? 40 : 400);
      s = [() => s.slice(0, a) + s.slice(b), () => s.slice(0, a) + x(s.slice(a, b), 1 + rnd(5)) + s.slice(b), () => s.slice(0, a) + bits[rnd(bits.length)] + s.slice(a), () => s.slice(0, a) + String.fromCharCode(rnd(256)) + s.slice(a + 1),
        () => { const c = rnd(s.length); return s.slice(0, a) + s.slice(c, c + b - a) + s.slice(b); }][rnd(5)]() || 'x'; }
    if (!rnd(6)) s = s.slice(0, rnd(s.length)) || 'x';
    list['scrambled ' + i] = s; }
  return process.env.CASE ? Object.fromEntries(Object.entries(list).filter(([n]) => n.includes(process.env.CASE))) : list;
}
// --- what boxes look like: the pixels against Chrome's; round edges, soft shadows and slow changes of color may differ a little ---
const LOOKS = `<!doctype html><style>body{margin:0;background:#fff}i{position:absolute;width:80px;height:60px}</style>` + [
  'border-radius:16px;background:#2060a0', 'border-radius:99px;background:#c03010;height:80px', 'border-radius:12px 12px 0 0;background:#208040', 'border-radius:14px;border:4px solid #802080;background:#ffe0a0',
  'background:linear-gradient(#ff0000,#0000ff)', 'background:linear-gradient(to right,#ffff00 20%,#008000 80%)', 'background:linear-gradient(45deg,#fff,#000)', 'background:linear-gradient(to bottom right,red,lime 50%,blue)',
  'background:#fff;box-shadow:0 4px 12px rgba(0,0,0,.5)', 'border-radius:10px;background:#def;box-shadow:3px 5px 0 #888', 'background:rgba(255,0,0,.4)', 'opacity:.5;background:#0000ff;border-radius:8px',
  'overflow:hidden;border-radius:20px;background:#eee"><i style="left:0;top:0;background:#c04000', 'overflow:hidden"><i style="left:40px;top:30px;background:#c04000', 'background:oklch(60% .15 250)', 'background:color-mix(in srgb,#ff0000 25%,#0000ff)',
  'background:linear-gradient(90deg,rgba(255,0,0,0),#ff0000)', 'border-radius:9px;background:linear-gradient(200deg,#204080,#80c0ff)', 'border:6px solid #456;border-radius:50%;width:60px', 'box-shadow:0 0 20px 4px #f80;border-radius:8px;background:#000', 'box-shadow:0 5px 20px rgba(0,0,0,.4);border-radius:12px;background:#fff'
].map((s, i) => `<i style="left:${10 + i % 3 * 115}px;top:${15 + (i / 3 | 0) * 100}px;${s}">${s.includes('<i') ? '</i>' : ''}</i>`).join('');
async function looks(cpus) {
  const W = 360, H = 720, page = process.env.ONE ? fs.readFileSync(`test/layout/${process.env.ONE}.htm`, 'utf8') : LOOKS; let shot;
  const samples = process.env.ONE === 'opacity' ? [[20,25,247,119,119], [65,25,119,119,247], [135,25,183,119,183], [250,25,238,238,238], [40,145,119,183,119], [135,125,240,214,214], [250,125,247,119,119]] : [];
  if (!process.env.SAMPLES || !samples.length) await chrome(async send => { await send('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: 1, mobile: false }); const { frameTree } = await send('Page.getFrameTree');
    await send('Page.setDocumentContent', { frameId: frameTree.frame.id, html: page }); shot = Buffer.from((await send('Page.captureScreenshot', { format: 'png' })).data, 'base64'); });
  const hex = n => n.toString(16).toUpperCase(), them = shot && unpng(shot), text = WORDS + `VARIABLE PX   VARIABLE PY
: SIX ( n digits -- ) FOR DUP R@ 1- 4 * RSHIFT F AND 41 + EMIT NEXT DROP ;
: ALIKE ( a end -- a n ) OVER >R SWAP BEGIN 2DUP SWAP U< OVER R@ - 3FFC < AND IF DUP @ R@ @ = ELSE 0 THEN WHILE 4 + REPEAT NIP R> SWAP OVER - 2 RSHIFT ;
: ALL FONTS PAGE PARSE  1 ZOOM ! ${hex(W)} LAYOUT  2000000 ${hex(W * 4)} ${hex(W)} ${hex(H)} 0 0 PAINT-TO
  0 PY ! BEGIN PY @ ${hex(H)} < WHILE  0 PX ! BEGIN PX @ ${hex(W)} < WHILE
    PY @ ${hex(W * 4)} * PX @ 4 * + 2200000 +  ${hex(W * 4)}  ${hex(W)} PX @ - 47 MIN  ${hex(H)} PY @ - 1D MIN  PX @ PY @ PAINT-TO  47 PX +! REPEAT  1D PY +! REPEAT
  ." PIECES " 0 ${hex(W * H)} FOR R@ 1- 4 * DUP 2000000 + @ SWAP 2200000 + @ = 0= - NEXT . CR
  ." PIXELS" CR  2000000 BEGIN DUP ${hex(0x2000000 + W * H * 4)} U< WHILE DUP @ 6 SIX  ${hex(0x2000000 + W * H * 4)} ALIKE DUP 3 SIX 4 * + REPEAT DROP ." DONE" CR ;
ALL BYE`;
  const outs = await Promise.all(cpus.map(c => run(c, 'looks', [...files(c), 'web/paint.fth'], text, packed([page]), 200000)));
  cpus.forEach((cpu, k) => { const got = outs[k].split('PIXELS')[1]?.replace(/DONE[^]*|[^A-P]/g, '').replace(/(.{6})(...)/g, (_, c, n) => c.repeat(parseInt(n.replace(/./g, l => (l.charCodeAt(0) - 65).toString(16)), 16))) || ''; if (got.length < W * H * 6) { bad++; console.log(cpu + ': stopped: ' + outs[k].slice(-300)); return; }
    const [, pieces] = outs[k].match(/PIECES (\w+)/) || []; if (pieces !== '0') { bad++; console.log(`${cpu}: painted in pieces of 71 x 29 other pixels: ${pieces} (hex)`); }
    const us = Buffer.alloc(W * H * 3); for (let i = 0; i < us.length; i++) us[i] = (got.charCodeAt(2 * i) - 65) * 16 + got.charCodeAt(2 * i + 1) - 65;
    for (let i = 0; i < us.length; i += 3) [us[i], us[i + 2]] = [us[i + 2], us[i]];      // r is first in memory
    for (const [x,y,...want] of samples) { const p = (y * W + x) * 3, got = [...us.subarray(p,p + 3)], ok = got.every((c,i) => Math.abs(c - want[i]) <= 2);
      if (!ok) bad++; console.log(`${cpu} opacity (${x},${y}): ${got} expected ${want}${ok ? '' : ' FAIL'}`); }
    if (!them) return;
    fs.writeFileSync(DIR + `/looks-${cpu}.ppm`, Buffer.concat([Buffer.from(`P6 ${2 * W} ${H} 255\n`), ...Array.from({ length: H }, (_, y) => Buffer.concat([us.subarray(y * W * 3, (y + 1) * W * 3), them.subarray(y * W * 3, (y + 1) * W * 3)]))]));
    const said = []; for (let i = 0; i < 21; i++) { let far = 0, sum = 0; const x0 = i % 3 * 115, y0 = (i / 3 | 0) * 100 + 5; for (let y = y0; y < y0 + 100; y++) for (let x = x0; x < x0 + 115; x++) { const p = (y * W + x) * 3, d = Math.max(...[0, 1, 2].map(j => Math.abs(us[p + j] - them[p + j]))); sum += d; if (d > 40) far++; }
      const mean = sum / 11500; if (process.env.SHOW) console.log(i, far, mean.toFixed(2)); if (far > 60 || mean > 3) { bad++; said.push(`\n  box ${i}: ${far} pixels far off, all by ${mean.toFixed(1)}: ${page.split('<i style="left:')[i + 1]?.slice(0, 120)}`); } }
    console.log(`${cpu}: boxes as Chrome has them, ${said.length} not${said.join('')}`); });
}
// an image of Chrome's: 8 bits, r g b (and alpha), not interlaced
function unpng(b) {
  let p = 8, w, h, n; const parts = []; while (p < b.length) { const len = b.readUInt32BE(p), t = b.toString('latin1', p + 4, p + 8), d = b.subarray(p + 8, p + 8 + len); if (t === 'IHDR') { w = d.readUInt32BE(0); h = d.readUInt32BE(4); n = d[9] === 6 ? 4 : 3; } if (t === 'IDAT') parts.push(d); p += len + 12; }
  const z = require('zlib').inflateSync(Buffer.concat(parts)), row = w * n, out = Buffer.alloc(w * h * 3); let up = Buffer.alloc(row);
  for (let y = 0; y < h; y++) { const f = z[y * (row + 1)], r = Buffer.from(z.subarray(y * (row + 1) + 1, (y + 1) * (row + 1)));
    for (let i = 0; i < row; i++) { const a = i >= n ? r[i - n] : 0, c = i >= n ? up[i - n] : 0, q = up[i], e = a + q - c, pa = Math.abs(e - a), pb = Math.abs(e - q), pc = Math.abs(e - c);
      r[i] += [0, a, q, a + q >> 1, pa <= pb && pa <= pc ? a : pb <= pc ? q : c][f]; }
    for (let x = 0; x < w; x++) for (let j = 0; j < 3; j++) out[(y * w + x) * 3 + j] = r[x * n + j]; up = r; }
  return out;
}
async function damage(cpus) {
  const list = broken(+(process.env.MANY ?? 400)), names = Object.keys(list), N = names.length.toString(16);
  fs.writeFileSync(DIR + '/broken.json', JSON.stringify(list));
  const text = WORDS + `: BYTES@ ( -- a u ) AT @ 4 + AT @ @  DUP 7 + -4 AND AT +! ;
: OURS?  ( a u -- f ) OVER + SWAP WEB-AT U< 0= SWAP WEB-END 1+ U< AND ;
: GUARDS ( -- ) 40 FOR 5A5AA5A5 WEB-END R@ 4 * + 4 - !  NEXT ;
: GUARDS? ( -- f ) -1 40 FOR WEB-END R@ 4 * + 4 - @ 5A5AA5A5 = AND NEXT ;
VARIABLE SP   VARIABLE #BAD
: LOOK   ( a n -- ) DUP IF FOR DUP C@ DUP 0= IF DROP DUP 20 - C@ 3 = 0= ELSE 9 > THEN IF 1 #BAD +! THEN
    DUP C@ 2 = IF DUP 18 + @ OVER 1C + @ 2 * OURS? 0= IF 1 #BAD +! THEN THEN
    DUP C@ 8 = IF DUP 18 + @ OVER 1C + @ OURS? 0= IF 1 #BAD +! THEN THEN
    DUP C@ 6 = IF DUP 18 + @ 90 OURS? 0= IF 1 #BAD +! THEN THEN  DUP C@ 5 = IF DUP 1C + @ DUP IF OVER 18 + @ FFFF AND DUP * 10 * OURS? 0= IF 1 #BAD +! THEN ELSE DROP THEN THEN  20 + NEXT ELSE DROP THEN DROP ;
2000000 CONSTANT PAPER-AT
: MARK   ( a -- ) 5A5A5A5A SWAP ! ;
: MARK?  ( a -- ) @ 5A5A5A5A = 0= IF 1 #BAD +! THEN ;
: AROUND ( xt -- ) \\ a paper of 160 x 1F0: in front, behind, and the 8 pixels at the right of each row
  400 FOR PAPER-AT R@ 4 * - OVER EXECUTE  PAPER-AT AE600 + R@ 4 * 4 - + OVER EXECUTE NEXT
  1F0 FOR PAPER-AT R@ 5A0 * + 8 FOR 4 - 2DUP SWAP EXECUTE NEXT DROP NEXT DROP ;
: DRAWN  ( y -- ) ['] MARK AROUND  >R  PAPER-AT 5A0 160 1F0 0 R> PAINT-TO  ['] MARK? AROUND ;
: TRY    ( a u n -- ) >R DECIMAL R@ . HEX  PARSE GUARDS  SP@ SP !
  R> 1 AND IF 168 ELSE 20 THEN LAYOUT  0 #BAD !
  0 DRAWN  PAGE-H 2 / DRAWN  0 400 PAINT-LIST LOOK  PAGE-H 2 / 100 PAINT-LIST LOOK  PAGE-H 200 - 400 PAINT-LIST LOOK  -5000 7FFFFFF0 PAINT-LIST LOOK
  20 FOR R@ 7 * R@ 11 * LINK-AT-XY DUP 0 < SWAP #NODES @ < 0= OR IF 1 #BAD +! THEN NEXT
  #STUCK @ FOR R@ OVER# ! R@ STUCK-AT 0 < IF 1 #BAD +! THEN R@ STUCK-BY - 800 PAINT-LIST LOOK NEXT 0 OVER# !
  #NODES @ NODE-Y DROP  -1 NODE-Y DROP
  #BAD @ .  GUARDS? .  SP@ SP @ = .  PAGE-H 0 < .  CR ;
: ALL    FONTS 0 BEGIN DUP ${N} < WHILE DUP >R BYTES@ R@ TRY R> 1+ REPEAT DROP ." DONE" CR ;
ALL BYE`;
  const latin = Object.values(list).map(s => Buffer.from(s, 'latin1'));
  const outs = await Promise.all(cpus.map(c => { const t = Date.now(); return run(c, 'damage', [...files(c), 'web/paint.fth'], text, packed(latin), 240000).then(s => ({ s, t: Date.now() - t })); }));
  cpus.forEach((cpu, k) => { const { s, t } = outs[k], rows = [...s.matchAll(/^(\d+) (\S+) (\S+) (\S+) (\S+) $/gm)], wrong = rows.filter(r => r.slice(2).join(' ') !== '0 -1 -1 0');
    if (!/DONE/.test(s)) { bad++; console.log(`${cpu}: stopped at ${names[rows.length]}: ${s.slice(-200)}`); }
    bad += wrong.length; console.log(`${cpu}: ${rows.length} broken pages in ${(t / 1000).toFixed(1)} s, ${wrong.length} wrong${wrong.slice(0, 20).map(r => `\n  ${names[r[1]]}: records ${r[2]} end ${r[3]} stack ${r[4]} height ${r[5]}`).join('')}`); });
}

// --- real pages, saved with their sheets in them: no fault, no line over another, about as high as in Chrome, and how long it takes ---
// --- a page made beside the old one is the same as when it is made alone; in each PAUSE the old one can be painted, and it is
// whole again if we stop anywhere ---
async function beside(cpus) {
  const list = { ...Object.fromEntries(own.map(f => [f, fs.readFileSync('test/layout/' + f, 'latin1')])), ...broken(+(process.env.MANY ?? 60)) };
  list['a long one'] = '<!doctype html><title>x</title><div>' + '<p class=n>Some <b>words</b> of a <a href=/x>long</a> page</p>'.repeat(cpus.includes('js') ? 1500 : 9000);
  list['too long for two'] = list['a long one'].repeat(3);
  if (process.env.CASE) for (const n in list) if (!n.includes(process.env.CASE)) delete list[n];
  const names = Object.keys(list), more = '<link rel=stylesheet href=/s><link rel=stylesheet href=d/t><base href="http://t/e/"><a id=here href=x style="background:url(p.png) no-repeat">a</a>';
  const latin = [Buffer.from('@import "t";b,p{background:url(q.png)}i{color:#123}'), ...names.map((n, i) => Buffer.from(list[n] + (i % 3 ? '' : more), 'latin1'))];
  const text = WORDS + `FONTS  AT @ CONSTANT PAGES  VARIABLE #BAD 0 #BAD !
: BYTES@ ( -- a u ) AT @ 4 + AT @ @  DUP 7 + -4 AND AT +! ;
: NUMBER ( a -- n ) 0 3 FOR OVER C@ 30 - DUP 9 > IF 7 - THEN SWAP 10 * + SWAP 1+ SWAP NEXT NIP ;
: GET-IT ( url u -- a u ) 2DUP ADDRESS! URL-PARSE 2DROP  PAGES AT !  U-PATH @ 1+ DUP C@ 60 > IF DROP 0 ELSE NUMBER THEN FOR BYTES@ 2DROP NEXT BYTES@ PAUSE ;   ' GET-IT 'GET !
: HASH ( h n -- h' ) XOR 1000193 * DUP 10 RSHIFT XOR ;
: HASHES ( h a u -- h' ) FOR COUNT ROT SWAP HASH SWAP NEXT DROP ;
: REC-SUM ( h a -- h' ) >R  R@ 6 FOR DUP @ ROT SWAP HASH SWAP 4 + NEXT DROP
  R@ C@ 2 = IF R@ 18 + @ R@ 1C + @ 2* HASHES ELSE  R@ C@ DUP 5 7 WITHIN SWAP 8 = OR 0= IF
    R@ 18 + @ HASH  R@ 1C + @ HASH THEN THEN R> DROP ;
: LIST-SUM ( h y n -- h' ) PAINT-LIST FOR DUP >R REC-SUM R> 20 + NEXT DROP ;
: SUM ( -- h ) 0 PAGE-H HASH PAGE-W HASH  LISTS @ NODES @ - HASH  #CHUNKS @ HASH  #NODES @ HASH  0 1000 LIST-SUM  PAGE-H 2 / 800 LIST-SUM  PAGE-H 400 - 800 LIST-SUM
  8 FOR R@ 9 * R@ 13 * LINK-AT-XY HASH NEXT  #NODES @ 3 / NODE-Y HASH  #NODES @ 1 > IF 1 TEXT-OF HASHES #NODES @ 1- TEXT-OF HASHES THEN
  BASE-URL BASE-URL# @ HASHES  TARGET @ HASH  #LINKED @ HASH  THE-PAGE @ NO-PAGE = 0= IF PAGE-ADDRESS HASHES 3 PAGE'S @ 4 PAGE'S @ HASHES THEN ;
VARIABLE OLD-SUM  VARIABLE TURNS  VARIABLE STOP-AT  VARIABLE IN?  0 IN? !  VARIABLE LOOKS 0 LOOKS !  VARIABLE ALONES 0 ALONES !  VARIABLE STOPS 0 STOPS !
: TURN ( -- ) IN? @ HASTE @ OR IF EXIT THEN  1 TURNS +!  1 IN? !  TWIN @ DUP >R IF TRADE THEN
  TURNS @ 400 > TURNS @ 3F AND 1 > AND IF ELSE PAINT-END @ IF #CHUNKS @ 40 > TURNS @ 1FF AND 0= 0= AND IF ELSE TURNS @ 3F AND 1 = #NODES @ 4000 < AND IF 1 LOOKS +! SUM OLD-SUM @ = 0= IF 1 #BAD +! THEN ELSE PAGE-H TURNS @ 1F AND * 20 / 200 PAINT-LIST 2DROP THEN THEN ELSE 0 200 PAINT-LIST 2DROP THEN THEN
  R> IF TRADE THEN  0 IN? !  TURNS @ STOP-AT @ = IF 1 HASTE ! 9 THROW THEN ;
CREATE URL 40 ALLOT  S" http://t/000#here" URL SWAP MOVE   VARIABLE PAGE#  VARIABLE AS-WIDE
: DIGIT  ( n i -- ) SWAP F AND 30 + DUP 39 > IF 7 + THEN SWAP URL + 9 + C! ;
: A-URL  ( -- a u ) PAGE# @ DUP 8 RSHIFT 0 DIGIT DUP 4 RSHIFT 1 DIGIT 2 DIGIT URL 11 ;
: LAY    AS-WIDE @ LAYOUT ;
: IT     ( -- ) A-URL OPEN-URL DROP SHEETS LAY ;
: BACK   ( -- ) BACK-PAGE SHEETS LAY ;
: BY-TURNS ( xt -- n ) -1 OPENING? ! 0 TURNS ! 0 HASTE ! 0 TWIN ! 0 UNMADE ! ['] TURN 'PAUSE !  CATCH ;
: OVER-WITH ( -- ) 0 'PAUSE ! 0 OPENING? ! 0 HASTE ! 0 TWIN ! ;
: IT-BESIDE ( -- ) ['] IT CATCH DUP FULL = TWIN @ 2 = AND IF DROP 1 ALONES +! ALONE-NOW SHOW-PAGE SHEETS LAY ELSE THROW THEN SETTLED ;
: AGAIN  ( -- ) 400000 BESIDE? 0= IF LAY EXIT THEN TREE-BESIDE ['] LAY CATCH DUP FULL = IF DROP 1 ALONES +! NO-TWIN LAY ELSE THROW THEN SETTLED ;
: BACK-BESIDE ( -- ) 900000 BESIDE? IF OTHER-BASE THEN ['] BACK CATCH DUP FULL = TWIN @ 2 = AND IF DROP NO-TWIN BACK ELSE THROW THEN SETTLED ;
: SAME   ( n sum what -- ) SWAP SUM = ROT 0= AND IF DROP ELSE ." WRONG " EMIT SPACE PAGE# @ . 1 #BAD +! CR THEN ;
: STOPPED ( n -- ) STOPS @ PAGE# @ 7 * + 1F AND 2* 2* 1+ STOP-AT ! 1 STOPS +! ;
VARIABLE NEW-SUM
: TRY    ( n -- ) ${process.env.TIMES ? "TICKS HZ 3E8 / / U." : ""} DUP . DUP PAGE# ! 1 AND IF 168 ELSE 1F4 THEN AS-WIDE !  -1 STOP-AT !
  IT SUM NEW-SUM !  BACK SUM OLD-SUM !
  STOPPED ['] IT-BESIDE BY-TURNS DUP IF TWIN @ 2 = 0= #NODES @ AND IF DROP OVER-WITH BACK 0 ELSE 9 = 0= NO-TWIN THEN OVER-WITH OLD-SUM @ 53 SAME ELSE OVER-WITH NEW-SUM @ 49 SAME BACK THEN
  -1 STOP-AT ! ['] IT-BESIDE BY-TURNS OVER-WITH NEW-SUM @ 4E SAME  NEW-SUM @ OLD-SUM !
  ['] AGAIN BY-TURNS OVER-WITH NEW-SUM @ 41 SAME
  STOPPED ['] AGAIN BY-TURNS IF TWIN @ 2 = 0= IF OVER-WITH LAY ELSE NO-TWIN THEN THEN OVER-WITH 0 NEW-SUM @ 54 SAME
  -1 STOP-AT !  THE-PAGE @ @ IF BACK SUM IT DUP ['] BACK-BESIDE BY-TURNS OVER-WITH SWAP 42 SAME DROP THEN ;
VARIABLE DEEP
: ALL    0 PAGE# ! 168 AS-WIDE ! IT  0 BEGIN DUP ${(names.length + 1).toString(16)} < WHILE DUP >R SP@ DEEP ! R@ TRY SP@ DEEP @ = 0= IF ." DEPTH " R@ . CR THEN R> 1+ REPEAT DROP ." DONE " #BAD @ . LOOKS @ . STOPS @ . ALONES @ . CR ;
ALL BYE`;
  fs.writeFileSync(DIR + '/zip.fth', 'HEX NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;\n');
  fs.writeFileSync(DIR + '/nodisk.fth', 'HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;\n: INCLUDED 2DROP ;  VARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : FOUND 2DROP 0 ;  : PARENT ;  : LOOKUP ;  : FETCH ;\n2D00000 DP !\n');
  await Promise.all(cpus.map(async cpu => { const t = Date.now();
    const s = await run(cpu, 'beside', [DIR + '/nodisk.fth', DIR + '/zip.fth', ...'url html text letters css rules classes layout grid places get paint'.split(' ').map(f => `web/${f}.fth`)], text, packed(latin), +process.env.LIMIT || 900000);
    const [, wrong, looks, stops, alones] = /DONE (\S+) (\S+) (\S+) (\S+)/.exec(s)?.map(x => parseInt(x, 16)) || [];
    if (wrong !== 0 || /DEPTH/.test(s)) { bad++; console.log(`${cpu}: FAIL ${s.slice(-600)}`, (s.match(/WRONG \S+ \S+/g) || []).slice(0, 12).map(w => w + ' ' + (names[parseInt(w.split(' ')[2], 16) - 1] || 'the sheet')).join('; ')); }
    else console.log(`${cpu}: ${names.length} pages beside another in ${((Date.now() - t) / 1000).toFixed(1)} s, the old one looked at ${looks} times, stopped ${stops}, no room for both ${alones}`); }));
}
async function pages(cpus) {
  const names = fs.readdirSync(DIR + '/pages').filter(f => f.endsWith('.htm') && (!process.env.ONE || f === process.env.ONE + '.htm')); if (!names.length) return console.log('none saved in ' + DIR + '/pages');
  const list = names.map(f => fs.readFileSync(`${DIR}/pages/${f}`)), want = [];
  const asked = process.env.GEOMETRY_ONLY ? Promise.resolve() : chrome(async send => { for (const p of list) { await send('Emulation.setDeviceMetricsOverride', { width: 360, height: 640, deviceScaleFactor: 1, mobile: false });
    const { frameTree } = await send('Page.getFrameTree'); await send('Emulation.setScriptExecutionDisabled', { value: true });
    await send('Page.setDocumentContent', { frameId: frameTree.frame.id, html: p.toString().replace(/<head[^>]*>/i, m => m + `<style>${FACES}</style>`) });
    want.push((await send('Runtime.evaluate', { expression: '(async () => { await document.fonts.ready; return document.documentElement.scrollHeight; })()', returnByValue: true, awaitPromise: true })).result.value); } });
  const text = WORDS + `
: .LET   ( rec -- ) DUP KIND-OF 1 = IF ." L " DUP Y-OF . DUP X-OF . DUP W-OF . DUP REC-H . DUP NODE-AT . CR THEN DROP ;
: ONE    ( a u -- ) DECIMAL  US >R PARSE US R> - ." TIME " .  7FFFFFFF ${process.env.TIMES || 1} FOR US >R 168 LAYOUT US R> - MIN NEXT .  US >R PAGE-H 2 / 300 PAINT-LIST US R> - . NIP ." PAGE " PAGE-W . PAGE-H .
  . #NODES @ . LISTS @ WEB> @ - . CR  -1 LAST-NODE ! ['] .LET FOR-BOXES HEX ;
: ALL    FONTS ${names.length.toString(16).toUpperCase()} FOR PAGE ONE NEXT ." DONE" CR ;
ALL BYE`;
  const us = { js: ': US TICKS ;', arm: ': US TICKS HZ F4240 / / ;', x86: ': US 0 ;' };
  const outs = await Promise.all(cpus.map(c => run(c, 'pages', files(c), text.replace('\n: .LET', '\n' + us[c] + '\n: .LET'), packed(list)))); await asked;
  cpus.forEach((cpu, k) => { const s = outs[k]; if (!/DONE/.test(s)) { bad++; console.log(`${cpu}: stopped: ${s.slice(-300)}`); }
    s.split('DONE')[0].split('TIME ').slice(1).forEach((t, n) => { const [, a, b, c, w, h, list, nodes, room] = t.match(/(\S+) (\S+) (\S+) PAGE (\S+) (\S+) (\S+) (\S+) (\S+)/);
      const L = [...t.matchAll(/^L (\S+) (\S+) (\S+) (\S+) (\S+)/gm)].map(m => m.slice(1).map(Number)).sort((p, q) => p[0] - q[0]); const over = [];
      L.forEach((p, i) => { for (let j = i + 1; j < L.length && L[j][0] < p[0] + p[3] - 4; j++) { const q = L[j]; if (Math.min(p[1] + p[2], q[1] + q[2]) - Math.max(p[1], q[1]) > 3) over.push([p, q]); } });
      const odd = !process.env.GEOMETRY_ONLY && (h < want[n] / 3 || h > want[n] * 3); bad += (over.length > 0) + odd;
      console.log(`${cpu} ${names[n].slice(0, -4)}: ${nodes} nodes, ${w} x ${h}, Chrome ${want[n] ?? 'not measured'}${odd ? ' (odd)' : ''}; ${L.length} pieces of text, ${over.length} over another; ${room >> 10} KB; ` +
        (cpu === 'x86' ? '' : `ms: parse ${(a / 1000).toFixed(1)}, layout ${(b / 1000).toFixed(1)}, paint list ${(c / 1000).toFixed(1)}`) + over.slice(0, +process.env.SHOW || 3).map(o => '\n  ' + o.map(x => x.join()).join(' | ')).join('')); }); });
}

module.exports = { WORDS, packed, FILES, font, chrome, FACES, ASK };
if (require.main === module) (async () => {
  const a = process.argv.slice(2), cpus = a.filter(x => CPU[x]), what = a.filter(x => !CPU[x]), ALL = { boxes, looks, words, damage, beside, pages };
  for (const g of Object.keys(ALL)) if (!what.length || what.includes(g)) { console.log('== ' + g); await ALL[g](cpus.length ? cpus : ['js', 'arm', 'x86']); }
  console.log(bad ? `${bad} wrong` : 'all good'); process.exit(bad ? 1 : 0);
})();
