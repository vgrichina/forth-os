#!/usr/bin/env node
// The browser in pixels, whole: in web-os in headless Chrome, and on the emulated phone, with fingers and pages made up
// here. Screenshots: build/canvas-test/*.ppm, build/shots/canvas*.png.
//   test/canvas.js [web] [phone]     it builds both itself, see build.sh
require('./ends');
const fs = require('fs'), { spawn, execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const D = 'build/canvas-test'; fs.mkdirSync(D, { recursive: true });
let failed = 0; const say = (ok, ...what) => { console.log(ok ? 'ok  ' : 'FAIL', ...what); failed |= !ok; };
const sleep = ms => new Promise(r => setTimeout(r, ms)), hex = n => n.toString(16);
const ppm = (name, w, h, at) => { const o = Buffer.alloc(w * h * 3); for (let i = 0; i < w * h; i++) at(i, o, i * 3); fs.writeFileSync(`${D}/${name}.ppm`, Buffer.concat([Buffer.from(`P6 ${w} ${h} 255\n`), o])); };
const PAGE = '<!DOCTYPE html><title>Pixels</title><style>body{margin:8px;background:#fffbe8;color:#222}h1{color:#a02020}h2{color:#205080;margin:12px 0 4px}.b{background:#d0e8ff;border:2px solid #2060a0;padding:6px}</style>'
  + '<h1>Seen as pixels</h1><p><a href="#p30">Part 30</a> and <a href="/web/two.htm">another page</a>.</p>'
  + Array.from({ length: 60 }, (_, i) => `<h2 id=p${i}>Part ${i}</h2><p>The same page in <b>bold</b> and <i>italic</i>: ${'words of many lengths, '.repeat(3 + i % 5)}<a href="#p${i * 7 % 60}">a link</a>.</p>${i % 3 ? '' : '<div class=b>A box with <code>code</code>.</div><ul><li>one<li>two</ul>'}`).join('\n');
const TWO = '<!DOCTYPE html><title>Two</title><link rel=stylesheet href="/web/two.css"><body><h1>The second page</h1><p><a href="/web/pix.htm">and back by a link</a>';
// pictures: one with its size in the page, one without, so that all below it moves when it comes
const PICS = '<!DOCTYPE html><title>Pictures</title><style>body{margin:0;background:#fffbe8}img{display:block}</style><img src="/web/red.png" width=100 height=50><img src="/web/grn.png"><div style="height:20px;background:#0000c8"></div><img src="/web/one.wbp" width=40 height=20><svg style="display:block;color:#0a0a78" width=20 height=20 viewBox="0 0 2 2"><path d="M0 0h1v2H0z"/></svg><p>words</p>' + '<p>more</p>'.repeat(60);
{ const { png } = require('./pictures.js'); fs.writeFileSync(D + '/red.png', png(200, 100, 200, 0, 0)); fs.writeFileSync(D + '/grn.png', png(80, 40, 0, 200, 0)); fs.writeFileSync(D + '/pic.htm', PICS);
  // a lossless WebP of 8 x 8, all of one color: on the phone the words that read its bits stand behind crypto.fth and css.fth
  let n = 0n, at = 0n; const put = (v, k) => { n |= BigInt(v) << at; at += BigInt(k); }; put(0x2f, 8); put(7, 14); put(7, 14); put(0, 4); put(0, 3); for (const c of [120, 200, 0, 255, 0]) { put(5, 3); put(c, 8); }
  const bits = Buffer.from(n.toString(16).padStart(28, '0'), 'hex').reverse(), head = Buffer.from('RIFF....WEBPVP8L....'); head.writeUInt32LE(26, 4); head.writeUInt32LE(14, 16); fs.writeFileSync(D + '/one.wbp', Buffer.concat([head, bits])); }
const PLACES = [[150, 75, '200,0,0'], [5, 75, '0,0,255'], [320, 75, '255,251,232'], [120, 210, '0,200,0'], [235, 210, '0,0,255'], [260, 210, '255,251,232'], [500, 300, '0,0,200'], [60, 360, '200,120,0'], [15, 420, '10,10,120'], [45, 420, '255,251,232']];
// what stays on the glass: above, below, and a heading that sticks under the first; a menu beside the page is not there. A link in it is hit wherever the page is
const FIXED = '<!DOCTYPE html><title>Fixed</title><style>body{margin:0;background:#fffbe8}.top{position:fixed;top:0;left:0;right:0;height:30px;background:#c86400}.top a{display:block;width:90px;height:30px}.foot{position:fixed;bottom:10px;right:10px;width:40px;height:20px;background:#0000c8}.menu{position:fixed;top:0;left:-200px;width:200px;height:500px;background:#ff0000}h2{position:sticky;top:30px;height:20px;line-height:20px;margin:0;background:#00c800}.cut{position:relative;height:40px;overflow:hidden}.cut i{position:absolute;left:100px;top:20px;width:50px;height:90px;background:#c80000}</style><div class=menu>Menu</div><div class=top><a href="/web/two.htm">two</a></div><div style="height:60px"></div><div class=cut><i></i></div><h2>Sticks</h2>' + '<p>words of the page</p>'.repeat(80) + '<div class=foot></div>';
fs.writeFileSync(D + '/fix.htm', FIXED);
const AT_TOP = [[1000, 45, '200,100,0'], [1000, 1700, '0,0,200'], [400, 250, '200,0,0'], [400, 320, '0,200,0'], [2, 1000, '255,251,232']], LOWER = [[1000, 45, '200,100,0'], [1000, 1700, '0,0,200'], [1000, 120, '0,200,0'], [2, 1000, '255,251,232'], [1000, 160, '255,251,232']];
fs.writeFileSync(D + '/two.css', 'body { background: #e8ffe8 }'); fs.writeFileSync(D + '/pix.htm', PAGE); fs.writeFileSync(D + '/two.htm', TWO);


// --- web-os: its own build, as web-os/build.sh would be with the browser's files, and a server for it ---
async function web() {
  const W = D + '/page', WEB = 'gl gzip url html text letters css rules classes layout grid places get change png jpeg gif vp8 webp svg kinds paint pictures view tiles'.split(' ').map(f => `web/${f}.fth`).join(' ');
  let b = fs.readFileSync('web-os/build.sh', 'latin1').replace('cd "$(dirname "$0")/.."', '').replace('W=build/page', 'W=' + W).replaceAll('build/js.img', W + '/js.img').replace('web-os/sw.js ' + W + '/js.img $W', 'web-os/sw.js $W');
  if (!b.includes('web-os/browser.fth')) b = b.replace('web-os/race.fth', 'web-os/race.fth web-os/browser.fth');
  if (!/^put web /m.test(b)) b = b.replace(/^node tools\/ramfat/m, `put web ${WEB} web/start.htm\nnode tools/ramfat`);
  b = b.replace(/^node tools\/ramfat/m, `put web ${D}/pix.htm ${D}/fix.htm ${D}/two.htm ${D}/two.css ${D}/pic.htm ${D}/red.png ${D}/grn.png ${D}/one.wbp\nnode tools/ramfat`);
  fs.writeFileSync(D + '/build.sh', b); execFileSync('sh', [D + '/build.sh'], { stdio: ['ignore', 'ignore', 'inherit'] });
  fs.mkdirSync(D + '/tools', { recursive: true }); fs.writeFileSync(D + '/tools/web.js', fs.readFileSync('tools/web.js', 'latin1').replace("'../build/page'", "'../page'"));
  fs.writeFileSync(W + '/served.html', TWO.replace('The second page', 'From the server').replace('/web/two.css', '/sheet.html')); fs.writeFileSync(W + '/sheet.html', 'body { background: #e8ffe8 }');
  const { browser } = require('./web.js'), server = spawn('node', [D + '/tools/web.js', '0'], { stdio: ['ignore', 'pipe', 'inherit'] });
  const port = await new Promise(r => server.stdout.on('data', d => r(String(d).match(/:(\d+)\//)[1])));
  try { await browser(port, async ({ open, see, keys, type, js, shot, send, click, screen }) => {
    await open(); await see('boots', '10Quit'); await keys('f10');
    await js(`window.glass = (x, y, w, h) => face.getContext('2d').getImageData(x, y, w, h).data`);
    const up = async (name, ms = 20000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(50)) if (await js(`face !== canvas && !!face.onpointerdown && glass(5, 1915, 1, 1)[0] === 242`)) return true;        /* it takes fingers: not the last view's picture */ say(false, 'web:', name, 'did not come'); await see('what it says', 'nothing'); return false; };
    const listens = async () => { for (const end = Date.now() + 20000; Date.now() < end && !await js(`face !== canvas && !!face.onpointerdown`);) await sleep(50); };
    const still = async () => { for (let last, same = 0, n = 0; same < 8 && n++ < 300; await sleep(25)) { const s = await js('frames'); same = s === last ? same + 1 : 0; last = s; } };
    // how many dark pixels, and the color of the paper
    const look = () => js(`(() => { const d = glass(0, 0, 1080, 1700); let dark = 0, h = 0; for (let i = 0; i < d.length; i += 4) { if (d[i] < 90 && d[i + 1] < 90) dark++; h = h * 31 + d[i] + d[i + 1] | 0; } return [dark, [...d.slice(4 * 1080 * 1690 + 8, 4 * 1080 * 1690 + 11)].join(), h]; })()`);
    const at = async (x, y) => { const r = await js('(r => [r.left, r.top, r.width, r.height])(face.getBoundingClientRect())'); return { x: r[0] + x * r[2] / 1080, y: r[1] + y * r[3] / 1920 }; };
    const mouse = async (type, x, y) => send('Input.dispatchMouseEvent', { type, ...await at(x, y), button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1 });
    const tap = async (x, y) => { await mouse('mousePressed', x, y); await mouse('mouseReleased', x, y); await sleep(100); await still(); };
    const drag = async (y, y2) => { await mouse('mousePressed', 500, y); for (let i = 1; i <= 8; i++) { await mouse('mouseMoved', 500, y + (y2 - y) * i / 8); await sleep(16); } await sleep(120); await mouse('mouseReleased', 500, y2); await still(); };
    await type('include browser.fth'); if (!await up('the start page')) return; await still();
    let [dark, paper, h] = await look(); say(dark > 5000, 'web: the start page is there', dark, 'dark pixels'); await shot('canvas-start');
    const bar = await js('(d => [d[0], d[1], d[2]].join())(glass(5, 1915, 1, 1))'); say(bar === '242,242,242', 'web: with the bar', bar);
    await tap(970, 1860); await see('Close', 'ok'); say(await js('face === canvas'), 'web: text screen is back');
    await type(': where hex view-x @ u. view-y @ u. zoom @ u. page-h u. note# @ u. page-address type decimal ;');
    await type('s" /web/todo.htm" browse-on'); if (await up('todo')) {
      await still();
      // Wait for the script's first checkbox to be painted, then hold the pointer through a viewer turn.
      const border = () => js(`(() => { const d = glass(60, 460, 90, 90); let n = 0; for (let i = 0; i < d.length; i += 4) if (d[i] === 32 && d[i+1] === 96 && d[i+2] === 160) n++; return n; })()`);
      const x = () => js(`(() => { const d = glass(85, 480, 40, 50); let n = 0; for (let i = 0; i < d.length; i += 4) if (d[i] < 90) n++; return n; })()`), t0 = Date.now();
      while ((await border() < 100 || await x() > 200) && Date.now() - t0 < 20000) await sleep(100);
      const ready = await border() >= 100, was = await x(), ms = Date.now() - t0;
      await mouse('mousePressed', 105, 507); await sleep(100); await mouse('mouseReleased', 105, 507);
      for (const end = Date.now() + 8000; await x() <= was + 50 && Date.now() < end;) await sleep(100);
      const now = await x(); await shot('canvas-todo'); say(ready && was < 200 && now > was + 50, 'web: a page with a script: a tap on a box', was, now, 'after', ms, 'ms');
      await tap(105, 507);   // a quick tap must also be acknowledged before its release
      for (const end = Date.now() + 8000; await x() > was + 50 && Date.now() < end;) await sleep(100);
      const again = await x();
      say(now > was + 50 && again <= was + 50, 'web: a quick tap clears the box', now, again);
      await tap(970, 1860);
    }
    await type('s" /web/pix.htm" browse-on'); if (!await up('a page')) return; await still(); const top = await look(); await shot('canvas-page'); say(top[0] > 5000 && top[1] === '255,251,232', 'web: a page with its colors', top.join(' '));
    await drag(1200, 500); const down = await look(); say(down[2] !== top[2], 'web: a finger moves it'); await shot('canvas-moved');
    await keys('home'); await still(); say((await look())[2] === top[2], 'web: Home: the same pixels again');
    { const p = await at(500, 900); await send('Input.dispatchMouseEvent', { type: 'mouseWheel', ...p, deltaX: 0, deltaY: 300 }); await sleep(100); await still(); say((await look())[2] !== top[2], 'web: the wheel moves it'); await keys('home'); await still(); }
    await keys('+'); await still(); await shot('canvas-large'); await keys('-'); await still(); say((await look())[2] === top[2], 'web: larger, and back: the same again');
    await keys('g'); await still(); await shot('canvas-keys'); await keys('esc'); await still();
    await keys('q'); await type('where'); await see('leaves by q', '0 0 3 ', '/web/pix.htm');
    await type('browse-fb'); await up('again'); await still(); await keys('g'); for (const c of '/web/two.htm') await keys(c === '/' ? '/' : c); await keys('ret'); await still(); say((await look())[1] === '232,255,232', 'web: an address typed', (await look())[1]); await shot('canvas-two');
    await tap(108, 1860); say((await look())[2] === top[2], 'web: Back'); await keys('q'); await type('where'); await see('the page before', '/web/pix.htm');
    for (const how of ['browse-fb', 'browse-gpu']) { await type('s" /web/fix.htm" browse-on'); await up('what stays'); await still(); const places = async list => (await js(`${JSON.stringify(list)}.map(([x, y]) => [...glass(x, y, 1, 1)].slice(0, 3).join())`)).join(' '), good = list => list.map(p => p[2]).join(' ');
      if (how === 'browse-gpu') { await keys('q'); await sleep(300); await type('0 top-line ! browse-gpu'); await listens(); await sleep(2000); } else { say(await places(AT_TOP) === good(AT_TOP), 'web: fixed, sticky and cut boxes', await places(AT_TOP)); }
      await drag(1200, 500); await drag(1200, 500); await sleep(500); await shot('canvas-fixed-' + how); if (how !== 'browse-gpu') say(await places(LOWER) === good(LOWER), 'web: they stay while the page goes', await places(LOWER));
      await tap(100, 45); await sleep(500); await keys('q'); await sleep(300); await type('where'); await see('a link in a fixed box, ' + how, '/web/two.htm'); }
    await type('s" /web/pic.htm" browse-on'); await up('pictures'); await still(); await sleep(1000); await still();
    { const got = await js(`${JSON.stringify(PLACES)}.map(([x, y]) => [...glass(x, y, 1, 1)].slice(0, 3).join())`); say(got.join(' ') === PLACES.map(p => p[2]).join(' '), 'web: pictures, and the page laid out for them', got.join(' ')); await shot('canvas-pictures'); await keys('q'); await sleep(200); }
    // the same page by the GPU; a tap on a link to a #part, before and after the window has another size
    const upright = () => js('(r => face !== canvas && r.height > r.width)(face.getBoundingClientRect())');
    // The page height includes the PC font's whole-cell rounding (3x zoom).
    const s2 = [], part = async () => { await tap(100, 262); await sleep(400); await keys('q'); await sleep(300); await type('where');       // and wait for its answer
      for (const end = Date.now() + 8000; ; await sleep(50)) { const m = /^(0 [0-9A-F]+ 3 742D) [^]*ok\s*$/.exec((await screen()).split(/where\s+/).at(-1)); if (m || Date.now() > end) { s2.push(m ? m[1] : 'no answer'); break; } } };
    await type('s" /web/pix.htm" browse-on'); await up('canvas'); await still(); await sleep(2500); await part(); await type('0 top-line ! browse-gpu'); await listens(); await sleep(2500); say(await upright(), 'web: the GPU\'s page stands upright'); await shot('canvas-gpu'); await part();
    await type('0 top-line ! browse-gpu'); await listens(); await sleep(1500); await send('Emulation.setDeviceMetricsOverride', { width: 700, height: 640, deviceScaleFactor: 1, mobile: false }); await sleep(500); say(await upright(), 'web: and in another window'); await keys('home'); await sleep(300); await shot('canvas-gpu-small'); await part();
    say(s2.length === 3 && /^0 [1-9A-F]/.test(s2[0]) && s2.every(x => x === s2[0]), 'web: a tap finds its link: by the CPU, by the GPU, in the other window', s2); await send('Emulation.clearDeviceMetricsOverride'); await sleep(300);
    await type('include cube.fth'); say(await (async () => { for (const end = Date.now() + 15000; Date.now() < end; await sleep(100)) if (await js('(r => face !== canvas && r.width > r.height)(face.getBoundingClientRect())')) { await sleep(500); return true; } })(), 'web: a game after it lies on its side as before'); await shot('canvas-cube'); await keys('esc'); await sleep(500); await keys('ctrl-l');
    await type('s" http://localhost:' + port + '/served.html" browse-on'); await up('from the server'); await still(); say((await look())[1] === '232,255,232', 'web: a page of its own server'); await keys('q'); await sleep(200);
    await type('s" http://example.com/" browse-on'); await up('others'); await still(); await shot('canvas-notice'); await keys('q'); await type('where'); await see('others are not let in, and it says so', '0 0 3 155 30 ');
  }); } finally { server.kill(); }
}

// --- the emulated phone: the image of phone/build.sh fake with a disk of its own. No Wi-Fi, no TLS there ---
// more: other files for its disk; checks: another list of them, see scripts.js
async function phone(more = [], checks) {
  const { phone, computer, until } = require('./phone.js'), w = (n, s) => { fs.writeFileSync(`${D}/${n}`, s); return `${D}/${n}`; };
  w('fake.fth', `HEX  NATIVE-ON
CREATE SEEN-HERE  S" LOOK" FIND ,  S" PANES" FIND ,  S" DIR?" FIND ,      \\ what canvas.fth would get without this file
: LOOK 1FF8000 FINGERS 10 MOVE -1 ;   : RNG-ON -1 ;   : ONLINE? C0A80002 OUR-IP ! -1 ;   : NET-TIME 0 ;   : TCP-DO ;
: FAKE-GET ( url u -- a u ) 2DUP ADDRESS! URL-PARSE 2DROP  URL-SECURE? IF S" signed by nobody whom we trust" CANNOT THEN
  BUF> @ >R WEB-ROOM DROP BUF> !  URL-HOST DROP C@ 71 = IF U-QUERY @ U-PATH @ - 5 > IF U-PATH @ U-QUERY @ OVER - ELSE S" /web/pic.htm" THEN ELSE URL-HOST DROP C@ 74 = IF URL-HOST DROP DUP 8 + C@ 2F = SWAP 9 + C@ 77 = AND IF S" /web/two.css" ELSE S" /web/two.htm" THEN ELSE URL-HOST DROP C@ 66 = IF S" /web/fix.htm" ELSE S" /web/pix.htm" THEN THEN THEN PARENT LOOKUP FETCH R> BUF> !  2DUP HTML-TEXT? 0= PLAIN ! ;   ' FAKE-GET 'GET !
`);
  // the system, as phone/build.sh fake makes it, without its disk
  const N = D + '/nc', b0 = fs.readFileSync('phone/build.sh', 'latin1'); fs.mkdirSync(N, { recursive: true });
  w('phone.sh', b0.slice(0, b0.indexOf('\nput()')).replace('cd "$(dirname "$0")/../forth"', 'cd forth').replace('G=../build/nc;', `G=../${N};`)); execFileSync('sh', [D + '/phone.sh', 'fake'], { stdio: ['ignore', 'ignore', 'inherit'] });
  const browse = fs.readFileSync('phone/sys/browse.fth', 'latin1'), names = s => browse.match(new RegExp(`"\\s+${s} ([^"]*)"`))[1].trim().split(' ');
  w('browse.fth', browse.replaceAll('text page', 'text fake page')); execFileSync('node', ['tools/roots.js', D + '/roots.bin']);
  const init = fs.readFileSync('phone/sys/init.fth', 'latin1');
  const sys = ['phone/sys', 'disk/sys'].flatMap(p => fs.readdirSync(p).filter(n => p + n !== 'disk/sysinit.fth' && n !== 'write.fth' && (/^(init|reside)\./.test(n) || init.includes(n))).map(n => `sys/=${p}/${n}`));
  const find = (n, ...dirs) => dirs.map(p => `${p}/${n}.fth`).find(f => fs.existsSync(f));
  execFileSync('node', ['tools/ramfat.js', D + '/nc.rd', N + '/forth.bin', `sys/=${N}/write.fth`, ...sys, `sys/=${D}/browse.fth`, ...names('wifi').map(n => 'wifi/=' + find(n, 'phone/wifi', 'forth', 'web')),
    'web/=web/boximage.fth', 'web/=web/glclient.fth', 'web/=web/wadecode.fth', 'web/=web/wabridge.fth', ...names('web').map(n => 'web/=' + (find(n, 'web', 'phone/web'))), `web/=${D}/fake.fth`, `web/=${D}/pix.htm`, `web/=${D}/fix.htm`, `web/=${D}/two.htm`, `web/=${D}/two.css`, `web/=${D}/pic.htm`, `web/=${D}/red.png`, `web/=${D}/one.wbp`, `web/=${D}/grn.png`, `web/=${D}/roots.bin`, 'web/=web/start.htm', ...more, 'phone/pixels.fth']);
  const p = phone('canvas', D + '/nc.rd.kernel', D + '/nc.rd', [], 240000), c = computer(p), R = 0x40081000, at = R + 0x1FF8000;
  const screen = () => { const v = p.read(R + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += (i % 80 ? '' : '\n') + String.fromCharCode(v[i * 2] > 31 && v[i * 2] < 127 ? v[i * 2] : 32); return s.slice(1); };
  const line = async (s, ms = 30000) => { await c.type(s + '\r'); let h; await until(async () => { await sleep(20); return /( ok|\.\.|\?( line \S+)?)\r?\n/.test(h = c.heard()); }, ms); if (/\?( line \S+)?\r?\n|fault/.test(h)) console.log('     said:', h.replace(/\r/g, '')); return h.replace(/\r/g, ''); };
  const glass = () => p.read(0x60000000, 3240 * 1920), same = (a, b) => a.equals(b), px = (b, x, y) => [2, 1, 0].map(i => b[y * 3240 + x * 3 + i]).join();
  const shot = (name, b) => ppm('phone-' + name, 1080, 1920, (i, o, k) => { o[k] = b[i * 3 + 2]; o[k + 1] = b[i * 3 + 1]; o[k + 2] = b[i * 3]; });
  const still = async () => { let b = glass(), n = 0; for (let i = 0; i < 100 && n < 4; i++) { await sleep(60); const d = glass(); n = same(b, d) ? n + 1 : 0; b = d; } return b; };
  const down = (...xy) => { const b = Buffer.alloc(16); for (let i = 0; i < xy.length; i += 2) { b[i * 4] = 1; b.writeUInt16LE(xy[i], i * 4 + 1); b.writeUInt16LE(xy[i + 1], i * 4 + 3); } p.write(at, b); };
  const tap = async (x, y) => { down(x, y); await sleep(100); down(); await sleep(100); return still(); };
  try {
    await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0); await sleep(5000);
    let t = Date.now(); const said = await line('TYPE-IN INCLUDE /pixels.fth');
    const came = await until(async () => { await sleep(100); return px(glass(), 5, 1915) === '242,242,242'; }, 60000); say(came, 'phone: the start page, after', Date.now() - t, 'ms', came ? '' : said + screen()); if (!came) { for (const s of (process.env.ASK || '').split('|').filter(Boolean)) console.log(await line(s, 5000)); return; }
    const start = await still(); shot('start', start);
    const word = async s => (await line(s)).match(/(-?[0-9A-F]+(?: +-?[0-9A-F]+)*)\s+ok/)?.[1];
    if (checks) return await checks({ line, word, still, tap, down, shot, px, glass, p, to: async url => { await line(`: GO S" ${url}" LEAVE-HERE OPEN-URL ANEW ; GO`); await sleep(200); return still(); }, screen });
    const was = await word('HEX LATEST @ DISK 48 + @ LATEST ! -1 SEEN ! U.');         // the words of the browser's house
    { const full = parseInt(await word('LATEST @ 4000000 - U.'), 16); say(full > 0 && full < 0x7F8000, `phone: the house of the browser: ${full >> 10} of 8192 KB`); }
    const [touch, panes, dir, at0] = (await word('SEEN-HERE @ U. SEEN-HERE 4 + @ U. SEEN-HERE 8 + @ U. FINGERS U.')).split(' ').map(x => parseInt(x, 16));
    say(touch > at0 && touch < at0 + 0x100 && !panes && !dir, 'phone: the browser sees LOOK of touch.fth, and no word of the commander', hex(touch), hex(panes), hex(dir));  // its LOOK is a viewer: it nested in INKEY until the stacks were full
    const deep = await word('SP@ U. RP@ U.'); await sleep(2000); say(deep === await word('SP@ U. RP@ U.'), 'phone: the stacks stay as deep as they are', deep);
    say(/5$/.test(await word('DECIMAL 2 3 + .') || ''), 'phone: the prompt answers meanwhile'); await line('HEX');
    const to = async url => { await line(`: GO S" ${url}" LEAVE-HERE OPEN-URL ANEW ; GO`); await sleep(200); return still(); };
    const top = await to('http://pix.test/'); shot('page', top); say(px(top, 5, 1700) === '255,251,232', 'phone: a page with its colors', px(top, 5, 1700));
    for (let y = 1300; y >= 500; y -= 100) { down(500, y); await sleep(30); } await sleep(100); down(); let b = await still(); shot('moved', b);
    say(/^3[0-9A-F]{2}|^2[0-9A-F]{2}/.test(await word('VIEW-Y @ U.')), 'phone: a finger moves it, to', await word('VIEW-Y @ U.')); const y0 = await word('VIEW-Y @ U.');
    // the glass is what PAINT-TO draws, every pixel
    let wrong = 0; for (let y = 0; y < 1776; y += 592) { await line(`3000000 10E0 438 250 0 VIEW-Y @ ${hex(y).toUpperCase()} + PAINT-TO`); const ref = p.read(R + 0x3000000, 4320 * 592);
      for (let i = 0; i < 1080 * 592; i++) for (let k = 0; k < 3; k++) if (b[(i + y * 1080) * 3 + k] !== ref[i * 4 + 2 - k]) wrong++; }
    say(!wrong, 'phone: every pixel is as PAINT-TO has it', wrong);
    await line(`: DRAWN ( n -- us ) 1 R-PAGE +! SHOW-CANVAS DROP PAINTED @ ; : STEPS TICKS 64 FOR 0 14 BY SHOW-CANVAS NEXT TICKS SWAP - ; : LAYS TICKS 'RELAY @ EXECUTE TICKS SWAP - ;`);
    const speed = [await word('DECIMAL HZ .'), await word('0 DRAWN .'), await word('SENT-IN @ .'), await word('STEPS .'), await word('LAYS .')].map(Number); await line('HEX'); console.log('     here: the whole glass in', (speed[1] / speed[0] * 1e3).toFixed(1), 'ms, to the panel', (speed[2] / speed[0] * 1e3).toFixed(1), 'ms,', (100 * speed[0] / speed[3]).toFixed(0), 'pictures a second while it scrolls; laid out in', (speed[4] / speed[0] * 1e3).toFixed(1), 'ms');
    await line('0 VIEW-Y !'); say(same(await still(), top), 'phone: back at the top the same picture');
    b = await to('http://two.test/'); say(px(b, 5, 1700) === '232,255,232', 'phone: a style sheet the page links to', px(b, 5, 1700)); say(same(await tap(108, 1860), top), 'phone: Back from there');
    { const places = (b, list) => list.map(([x, y]) => px(b, x, y)).join(' '), good = list => list.map(p => p[2]).join(' '); b = await to('http://fix.test/'); shot('fixed', b); say(places(b, AT_TOP) === good(AT_TOP), 'phone: fixed, sticky and cut boxes', places(b, AT_TOP)); const first = b;
      for (let y = 1300; y >= 500; y -= 100) { down(500, y); await sleep(30); } await sleep(100); down(); b = await still(); shot('fixed-lower', b); say(places(b, LOWER) === good(LOWER), 'phone: they stay while the page goes', places(b, LOWER));
      await line('0 VIEW-Y !'); say(same(await still(), first), 'phone: and back at the top nothing of them is left behind'); for (let y = 1300; y >= 500; y -= 100) { down(500, y); await sleep(30); } await sleep(100); down(); await still();
      /* this host has the same page everywhere */ await tap(100, 45); const where = (await line('PAGE-ADDRESS TYPE')).replace(/PAGE-ADDRESS TYPE/g, ''); say(/fix\.test\/web\/two\.htm/.test(where), 'phone: a link in a fixed box', where.trim()); await tap(108, 1860); say(same(await tap(108, 1860), top), 'phone: Back twice'); }
    await to('http://q.test/'); await sleep(1500); b = await still(); shot('pictures', b); { const got = PLACES.map(([x, y]) => px(b, x, y)); say(got.join(' ') === PLACES.map(p => p[2]).join(' '), 'phone: pictures, and the page laid out for them', got.join(' ')); } say(same(await tap(108, 1860), top), 'phone: Back from the pictures');
    down(400, 700, 700, 1000); await sleep(100); down(300, 600, 800, 1100); await sleep(100); down(); b = await still(); shot('large', b); say(+(await word('ZOOM @ U.')) > 3, 'phone: two fingers make it larger', await word('ZOOM @ U.'));
    await tap(108, 1860); await line('ZOOM @ 3 - NEGATE ZOOM-BY 0 VIEW-X ! 0 VIEW-Y !'); say(same(await still(), start), 'phone: Back, and the usual size: the start page again');
    await tap(540, 1860); for (const i of [4, 8, 2]) await tap((i % 10) * 108 + 50, 120 + 1160 + 128 + 64); shot('keys', await still()); say(/^3 /.test((await word('TYPED-N @ U. 1 U.')) || ''), 'phone: the keyboard types'); await tap(108, 1160 + 120 + 128 * 4 + 64);
    b = await to('https://bad.test/'); shot('notice', b); say(await word('NOTE# @ U.') === '1E', 'phone: a bad certificate is said, the page stays');
    await line(`${was} LATEST ! -1 SEEN !`); await tap(970, 1860); say(await until(async () => { await sleep(50); return /Press any key/.test(screen()); }, 5000), 'phone: Close', screen());
    await line('0 CONSOLE !'); await c.type(' '); await sleep(300); await c.type('\x1c'); say(await until(async () => { await sleep(50); return /10Quit/.test(screen()); }, 8000), 'phone: the commander is back');
    b = await still(); shot('after', b); say(px(b, 5, 1915) !== '242,242,242', 'phone: and its picture');
  } finally { c.stop(); await sleep(50); p.stop(); }
}
if (require.main !== module) module.exports = { phone, say, sleep, until: require('./phone.js').until, failed: () => failed };
else (async () => {
  const list = process.argv.slice(2).length ? process.argv.slice(2) : ['web', 'phone'];
  for (const [n, f] of Object.entries({ web, phone })) if (list.includes(n)) try { await f(); } catch (e) { say(false, n, e.stack); }
  process.exit(failed);
})();
