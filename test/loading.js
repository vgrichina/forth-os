#!/usr/bin/env node
// The browser while the network is slow: the emulated phone of get.js with its real TCP and TLS, fingers, and an https server
// here that sends half of a picture or a page and holds the rest back until the test lets it go. DESIGN.md, "Tasks".
// And web-os in headless Chrome with the same pages, from a server of its own.
//   test/loading.js [rounds] [phone] [web]     Run ./build.sh and phone/build.sh fake first
const https = require('https'), http = require('http'), fs = require('fs'), { sleep, until } = require('./phone.js'), { png } = require('./pictures.js');
let failed = 0; const say = (ok, ...what) => { console.log(ok ? 'ok  ' : 'FAIL', 'loading', ...what); failed |= !ok; return ok; };
const ROUNDS = +process.argv.slice(2).find(x => +x) || 50;

// --- the server's side ---
const asked = [], held = []; let hold = '', links = 0, closed = 0;
const words = n => Array.from({ length: n }, (_, i) => `<p>Part ${i}, ${'words of many lengths, '.repeat(4)}</p>`).join('');
const page = (title, color, more) => `<!DOCTYPE html><title>${title}</title><style>body{margin:0;background:${color}}p{margin:10px 0}img{display:block}</style>${more}`;
const PAGES = {
  '/pics': page('Pics', '#fffbe8', '<p style="margin:0"><a href="/two">a link to another page and it is long</a></p>' + [1, 2, 3].map(i => `<img src="/${i}.png" width=100 height=50>`).join('') + words(60)),
  '/two': page('Two', '#e8ffe8', '<p style="margin:0"><a href="/pics">and back by a link, also long</a></p>' + words(40)),
  '/long': page('Long', '#ffe8ff', '<p style="margin:0"><a href="/two">to the page two, a long link also</a></p>' + Array.from({ length: 6000 }, (_, i) => `<div class="a b${i % 9}"><p>Part ${i} <b>of many</b>, <i>all short</i></p></div>`).join('')) };
const answer = (q, r) => {
  asked.push(q.url); const pic = /(\d)\.png/.exec(q.url), body = pic ? png(200, 100, 200, 0, +pic[1]) : Buffer.from(PAGES[q.url.split('?')[0]] || 'what?');
  r.setHeader('Content-Type', pic ? 'image/png' : 'text/html'); r.setHeader('Content-Length', body.length);
  if (!hold || !q.url.includes(hold)) return r.end(body);
  const half = body.length >> 1; r.write(body.subarray(0, half)); const h = { url: q.url, go: () => r.end(body.subarray(half)), gone: false }; held.push(h); r.on('close', () => { h.gone = true; }); };
const waits = (what, ms = 20000) => until(async () => { await sleep(5); return held.some(h => h.url.includes(what) && !h.gone); }, ms);
const letGo = () => { for (const h of held.splice(0)) h.go(); }, forget = () => { asked.length = held.length = 0; };
const PICS = '255,251,232', TWO = '232,255,232', LONG = '255,232,255';
let seed = 7; const dice = n => { seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF; return (seed >> 12) % n; };

async function onPhone() {
  const { D, text, phone, computer } = require('./get.js');
  const server = https.createServer({ key: text(`${D}/good.key`), cert: text(`${D}/good.pem`), minVersion: 'TLSv1.3' }, answer);
  server.on('connection', c => { links++; c.on('error', () => {}); c.on('close', () => closed++); }); server.on('tlsClientError', () => {});
  const SITE = `https://a.test:${await new Promise(y => server.listen(0, '127.0.0.1', () => y(server.address().port)))}`;
  const p = phone('loading', D + '/rd.kernel', D + '/rd', ['-netdev', 'user,id=n', '-device', 'virtio-net-device,netdev=n'], 900000), c = computer(p), R = 0x40081000, at = R + 0x1FF8000;
  const line = async (s, ms = 30000) => { await c.type(s + '\r'); let h; await until(async () => { await sleep(5); return /( ok|\.\.|\?( line \S+)?)\r?\n/.test(h = c.heard()); }, ms); h = h.replace(/\r/g, ''); if (process.env.V || /\?( line \S+)?\n|fault|THROW|ended/.test(h)) console.log('     said:', JSON.stringify(h)); return h; };
  const word = async s => (await line(s)).match(/(-?[0-9A-F]+(?: +-?[0-9A-F]+)*)\s+ok/)?.[1], num = async s => parseInt(await word(s), 16) | 0;
  const glass = (x, y) => [2, 1, 0].map(i => p.read(0x60000000 + y * 3240 + x * 3 + i, 1)[0]).join();
  const down = (...xy) => { const b = Buffer.alloc(16); for (let i = 0; i < xy.length; i += 2) { b[i * 4] = 1; b.writeUInt16LE(xy[i], i * 4 + 1); b.writeUInt16LE(xy[i + 1], i * 4 + 3); } p.write(at, b); };
  const tap = async (x, y) => { down(x, y); await sleep(100); down(); };
  const drag = async (from, to) => { down(500, from); await sleep(80); for (let i = 0; i <= 8; i++) { down(500, Math.round(from + (to - from) * i / 8)); await sleep(16); } await sleep(100); down(); await sleep(50); };
  const paper = async (color, ms = 20000) => until(async () => { await sleep(10); return glass(1070, 1500) === color; }, ms);
  const BACK = [108, 1860], CLOSE = [970, 1860];
  const text80 = () => { const v = p.read(R + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += String.fromCharCode(v[i * 2] & 127); return s; };
  let was, times = []; const DEEP = 'SP@ U. RP@ U.';
  const open = async () => { console.log('     the commander has', await word(DEEP)); await line('TYPE-IN INCLUDE /pixels.fth', 60000); if (!await until(async () => { await sleep(20); return glass(5, 1915) === '242,242,242'; }, 60000)) { console.log(text80().replace(/.{80}/g, '$&\n')); throw Error('no browser'); }
    was = await word('HEX LATEST @ DISK 48 + @ LATEST ! -1 SEEN ! U.'); };
  const close = async how => { if (how) await how(); else await tap(...CLOSE); const t = Date.now(), ok = await until(async () => { await sleep(10); return /Press any key/.test(text80()); }, 9000); times.push(['Close', Date.now() - t]);
    if (!ok) return false; await line(`${was} LATEST ! -1 SEEN ! 0 CONSOLE !`); await c.type(' '); await sleep(200); await c.type('\x1c'); return until(async () => { await sleep(10); return /10Quit/.test(text80()); }, 9000); };
  const to = url => line(`: GO-IT DROP S" ${SITE}${url}" ['] OPEN-TYPED OPEN-WITH ;  ' GO-IT WISH !`);        // as if typed: the server here is in the home's net (10.0.2.2)
  const gap = async what => { const [n, hz] = (await word('LONGEST @ U. HZ U. 0 LONGEST !')).split(' ').map(x => parseInt(x, 16)); const ms = n / hz * 1e3; console.log('     longest wait for a finger,', what + ':', ms.toFixed(1), 'ms'); return ms; };

  try {
    await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0); await sleep(4000);
    await line("HEX 401 1FE000 ! 600000 1FE004 ! DSB 8000000 PHYS ' GICD 4 + ! 8010000 PHYS ' GICC 4 + ! 1B ' VTIMER 4 + ! HERE ' TIMER 100 + DP ! INTERRUPTS DP !");
    await line('INCLUDE /sys/browse.fth', 60000);
    await line(`HEX : OF ( a u n -- xt ) 4 * DISK + 40 + @ LATEST @ >R LATEST ! -1 SEEN ! FIND R> LATEST ! -1 SEEN ! 4 + @ ;`);
    await line(`: IT ( a u n -- x ) OF EXECUTE ;   S" NET-ON" 0 IT .   1 S" CLOCKS" 0 IT !`);
    const tls = async () => (await line('S" TLS" 0 IT @ .')).match(/(\S+)\s+ok/)?.[1];
    for (const [w, what] of [[': DEEP RECURSE 1 DROP ;', 'return'], [': DEEP BEGIN 1 AGAIN ;', 'data']]) { await line(w); const h = await line(`' DEEP S" deep" RUN-TASK DROP`); say(/Stack overflow[^]*Task deep ended: -1/.test(h), 'a missing page ends a task with a full', what, 'stack'); }
    // a fast computer has a page laid out before we have moved a finger: each PAUSE can take 0.1 ms longer
    const quick = await word("'PAUSE @ U."); await line(`: SLOWER ${quick} ?DUP IF EXECUTE THEN  TICKS BEGIN TICKS OVER - HZ 2710 / > UNTIL DROP ;`); const slower = await word("' SLOWER U."), slow = on => line((on ? slower : quick) + " 'PAUSE !");
    await open(); say(await close(), 'opened and closed'); await open(); const deep = await word(DEEP); say(true, 'the browser is open', deep);

    // a picture that does not end
    hold = '1.png'; await to('/pics'); say(await waits('1.png'), 'the first picture is asked for'); say(await paper(PICS), 'the page is there meanwhile'); await sleep(200);
    say(glass(150, 150) !== '200,0,1', 'and its picture is not', glass(150, 150)); await gap('opening the page, with a new TLS connection');
    const y0 = await num('VIEW-Y @ U.'); await drag(1200, 500); const y1 = await num('VIEW-Y @ U.'); say(y1 > y0 + 400 && await num('LOADING? .') === -1, 'a finger moves it while the picture loads', y0, y1); await gap('while it loads');
    { let lost = 0; const step = 25; await line('0 VIEW-Y !');     // strokes on a page that still glides, one after the other
      for (let i = 0; i < 12; i++) { const a = await num('VIEW-Y @ U.'), up = i % 4 < 2; down(500, up ? 1100 : 700); await sleep(100); for (let k = 1; k <= 12; k++) { down(500, (up ? 1100 : 700) + (up ? -step : step) * k); await sleep(16); } const b = await num('VIEW-Y @ U.'); down(); await sleep(40); if (up ? b - a < 25 : a - b < 25 && b > 0) { lost++; console.log('     stroke', i, a, b); } }
      say(!lost && !held[0].gone, 'every stroke on a gliding page takes it along while the picture loads', lost); await sleep(1500); }
    await line('0 VIEW-Y ! -1 ZOOM-BY'); await sleep(200); say(await num('ZOOM @ U.') === 2, 'it zooms', await num('ZOOM @ U.')); await line('1 ZOOM-BY 0 VIEW-Y !'); await sleep(300);
    say(await waits('1.png'), 'and the picture is asked for again'); hold = ''; letGo(); await sleep(1500); say(glass(150, 150) === '200,0,1' && glass(150, 450) === '200,0,3', 'the pictures come', glass(150, 150), glass(150, 450)); await gap('pictures coming');
    say(await word('TASK-LIST'.replace('TASK-LIST', DEEP)) === deep, 'the stacks are as deep as before');
    // a tap while one loads
    hold = '1.png'; await to('/two'); await paper(TWO); await to('/pics'); await waits('1.png'); forget(); let t = Date.now(); await tap(300, 25); await until(async () => { await sleep(1); return asked.includes('/two'); }, 9000); say(asked[0] === '/two', 'a tap on a link while a picture loads: asked for after', Date.now() - t - 100, 'ms', asked.join()); say(await paper(TWO), 'the page is there after', Date.now() - t - 100, 'ms');
    // Back while one loads
    await to('/pics'); await waits('1.png'); t = Date.now(); await tap(...BACK); say(await paper(TWO), 'Back while a picture loads, after', Date.now() - t - 100, 'ms'); await gap('all that');
    // a page that does not end
    hold = '/pics'; await drag(1200, 500); const y2 = await num('VIEW-Y @ U.'); forget(); t = Date.now(); await to('/pics'); await waits('/pics'); console.log('     asked for after', Date.now() - t, 'ms'); await sleep(1300);
    say(await num('OPENING? @ .') === -1 && glass(5, 1740) === '32,96,160', 'the bar says what loads', glass(5, 1740)); fs.writeFileSync(D + '/bar.ppm', Buffer.concat([Buffer.from('P6 1080 1920 255\n'), Buffer.from(p.read(0x60000000, 3240 * 1920)).map((_, i, a) => a[i - i % 3 + 2 - i % 3])]));
    console.log('     it says:', (await line('HINT HINT# @ TYPE')).split('\n')[1]);
    await drag(500, 700); const y3 = await num('VIEW-Y @ U.'); say(y3 < y2 && glass(1070, 1500) === TWO, 'the old page moves meanwhile', y2, y3); t = Date.now(); await tap(...BACK); await until(async () => { await sleep(5); return held[0].gone; }, 9000);
    t = Date.now() - t - 100; const y4 = await num('VIEW-Y @ U.'), d4 = await word(DEEP); say(held[0].gone && glass(1070, 1500) === TWO && y4 === y3, 'Back stops it, after', t, 'ms, and the old page stays where it is', held[0].gone, glass(1070, 1500), y4); say(d4 === deep, 'the stacks are as deep as before', d4); await gap('a page that does not end');
    forget(); hold = ''; await to('/pics?again'); say(await paper(PICS), 'and the next page comes'); await gap('that page');
    // a page that takes long to lay out: the old one stays meanwhile, whole
    const laying = ms => until(async () => await num('TWIN @ .') === 2, ms || 30000), state = () => word('PAGE-H U. #NODES @ U. LISTS @ U. WEB> @ U. VIEW-Y @ U. PAINT-END @ U.');
    hold = ''; await to('/two'); await paper(TWO); await sleep(300); await drag(1200, 500); await gap('before'); let s1 = await state(); await slow(true);
    await to('/long'); say(await laying(), 'a long page is being laid out'); const y5 = await num('VIEW-Y @ U.'); await drag(500, 700); const y6 = await num('VIEW-Y @ U.');
    say(y6 < y5 && glass(1070, 1500) === TWO && await num('TWIN @ .') === 2, 'and the old page moves meanwhile', y5, y6); say(await paper(LONG, 60000), 'the long one is there', await word('#NODES @ U.')); await slow(false); await to('/two'); await paper(TWO); await gap('back'); s1 = await state(); await to('/long'); await paper(LONG, 60000); { const ms = await gap('while a long page is laid out'); say(ms < 60, 'a finger never waits long for it', ms.toFixed(1), 'ms'); }
    await tap(...BACK); await paper(TWO); await sleep(300); await line(`${s1.split(' ')[4]} VIEW-Y !`); say(await state() === s1, 'Back from it: the page before is as it was', s1, await state());
    await slow(true); await to('/long'); await laying(); await sleep(150); t = Date.now(); await tap(...BACK); await until(async () => await num('OPENING? @ .') === 0, 9000); say(glass(1070, 1500) === TWO && await state() === s1, 'Back while it is laid out: the old page stays, after', Date.now() - t - 100, 'ms', await state());
    await to('/long'); await laying(); await sleep(250); await drag(1200, 500); await line('0 VIEW-Y !'); await sleep(100); await tap(300, 25); say(await paper(PICS), 'a tap on a link of the old page meanwhile'); await tap(...BACK); await paper(TWO); await slow(false);
    await to('/long'); await paper(LONG, 60000); await gap('once more'); const n1 = await word('#NODES @ U.'); await line('1000 VIEW-Y ! 1 ZOOM-BY'); await drag(1200, 1000); say(await until(async () => await num('ZOOM @ U.') === 4, 30000), 'a long page is zoomed', await num('SCALE @ U.')); await gap('while it was laid out for that'); say(await word('#NODES @ U.') === n1, 'it is the same tree'); say(await word(DEEP) === deep, 'the stacks are as deep as before');
    await slow(true); await line('-1 ZOOM-BY'); await sleep(50); await tap(...BACK); say(await paper(TWO), 'Back while it is zoomed'); say(await word(DEEP) === deep, 'the stacks are as deep as before');
    await to('/long'); await laying(); await sleep(100); say(await close(), 'Close while a long page is laid out, after', times.at(-1)[1], 'ms'); await slow(false); await open(); await to('/two'); await paper(TWO);
    hold = '/two'; await to('/two'); await waits('/two'); t = Date.now(); say(await close(), 'Close while a page loads, after', times.at(-1)[1], 'ms'); say(await tls() === '0', 'TLS is off');
    await until(async () => { await sleep(20); return closed === links; }, 5000); say(closed === links, 'and every connection closed', links, closed);

    // and all of it many times
    await open(); let wrong = 0, worst = 0;
    for (let i = 0; i < ROUNDS; i++) { const what = i % 6, late = dice(120); let ok = true, d;
      forget(); hold = what < 4 ? dice(3) + 1 + '.png' : '/pics'; await to('/pics?' + i); ok = await waits(what < 4 ? '.png' : '/pics'); await sleep(late);
      if (ok) switch (what) {
        case 0: { await line('0 VIEW-Y !'); await drag(1200, 700); const y = await num('VIEW-Y @ U.'); ok = y > 200; if (!ok) console.log('     at', y, await line('HELD @ . SPEED @ . LONGEST @ . TYPING @ . WISH @ . LOADER# @ . LAST-Y . OPENING? @ .')); hold = ''; letGo(); break; }
        case 1: { await line('0 VIEW-Y !'); hold = ''; await tap(300, 25); ok = await paper(TWO); break; }
        case 2: case 4: { hold = ''; await tap(...BACK); ok = await until(async () => { await sleep(5); return held.every(h => h.gone); }, 9000); break; }
        case 3: case 5: { hold = ''; await line('LONGEST @ U.'); worst = Math.max(worst, await num('LONGEST @ U.')); ok = await close() && await tls() === '0'; await open(); break; } }
      if (what !== 3 && what !== 5) await until(async () => { await sleep(20); return (d = await word(DEEP)) === deep; }, 3000); if (!ok || d && d !== deep) { wrong++; console.log('     ', JSON.stringify(await line('HELD @ . WISH @ . OPENING? @ . HASTE @ . PAINT-END @ . LONGEST @ . FX @ . FY @ .')), 'worked', ok, 'held back', held.map(h => h.gone).join()); say(false, 'round', i, 'kind', what, 'late', late, 'stacks', d, 'asked', asked.join(' ')); if (wrong > 5) break; } }
    say(!wrong, ROUNDS, 'times scroll, tap, Back or Close during a load, stacks level, TLS 0'); await gap('in the last of them'); console.log('     Close took at most', Math.max(...times.map(x => x[1])), 'ms');
    hold = ''; await close(); say(await tls() === '0', 'TLS is off at the end'); await until(async () => { await sleep(20); return closed === links; }, 5000); say(closed === links, 'every connection is closed', links, closed);
  } catch (e) { say(false, e.stack, text80().replace(/.{80}/g, '$&\n')); } finally { c.stop(); await sleep(50); p.stop(); server.close(); server.closeAllConnections(); }
}

async function web() {
  hold = ''; forget();
  const root = __dirname + '/../build/page/', { browser } = require('./web.js');
  const server = http.createServer((q, r) => { r.setHeader('Cross-Origin-Opener-Policy', 'same-origin'); r.setHeader('Cross-Origin-Embedder-Policy', 'require-corp'); r.setHeader('Cache-Control', 'no-store');
    const f = q.url.split('?')[0].replace(/^\/$/, '/index.html'); if (!/^\/[\w-]+\.(html|js|img)$/.test(f) || !fs.existsSync(root + f)) return PAGES[f] || /\d\.png$/.test(f) ? answer(q, r) : r.writeHead(404).end();
    r.setHeader('Content-Type', f.endsWith('html') ? 'text/html' : f.endsWith('js') ? 'text/javascript' : 'application/octet-stream'); r.end(fs.readFileSync(root + f)); });
  const port = await new Promise(y => server.listen(0, '127.0.0.1', () => y(server.address().port)));
  try { await browser(port, async ({ open, see, keys, type, js, send, screen }) => {
    await open(); await see('boots', '10Quit'); await keys('f10');
    await js(`window.glass = (x, y) => [...face.getContext('2d').getImageData(x, y, 1, 1).data].slice(0, 3).join()`);
    const is = (x, y, color, ms = 20000) => until(async () => { await sleep(20); return await js(`face !== canvas && !!face.onpointerdown && glass(${x}, ${y})`) === color; }, ms), paper = color => is(1070, 1500, color);
    const mouse = async (type, x, y) => { const r = await js('(r => [r.left, r.top, r.width, r.height])(face.getBoundingClientRect())'); return send('Input.dispatchMouseEvent', { type, x: r[0] + x * r[2] / 1080, y: r[1] + y * r[3] / 1920, button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1 }); };
    const tap = async (x, y) => { await mouse('mousePressed', x, y); await mouse('mouseReleased', x, y); };
    const drag = async (y, y2) => { await mouse('mousePressed', 500, y); for (let i = 1; i <= 8; i++) { await mouse('mouseMoved', 500, y + (y2 - y) * i / 8); await sleep(16); } await sleep(120); await mouse('mouseReleased', 500, y2); await sleep(100); };
    const lines = () => js("(() => { const d = face.getContext('2d').getImageData(0, 0, 1080, 1700).data; let h = 0; for (let i = 0; i < d.length; i += 4) h = h * 31 + d[i] | 0; return h; })()");
    const show = async url => { await type(`s" http://localhost:${port}${url}" browse-on`); };
    const LEVEL = async () => { await type('page sp@ u. rp@ u. longest @ .'); await sleep(300); return (await screen()).split('\n').map(l => /^([0-9A-F]+ [0-9A-F]+) ([0-9A-F]+)/.exec(l)).find(Boolean); };
    await type('include browser.fth'); say(await is(5, 1915, '242,242,242'), 'web: the browser is open'); await keys('q'); await sleep(300); await type('hex'); const deep = (await LEVEL())?.[1];
    hold = '1.png'; await show('/pics'); say(await waits('1.png') && await paper(PICS), 'web: the page is there, its picture not yet'); await sleep(300);
    const a = await lines(); await drag(1200, 500); say(a !== await lines() && !held[0].gone, 'web: a finger moves it while the picture loads'); await keys('home'); await sleep(200);
    let t = Date.now(); await tap(300, 25); say(await paper(TWO), 'web: a tap on a link while a picture loads: there after', Date.now() - t, 'ms');
    t = Date.now(); await keys('bs'); say(await paper(PICS), 'web: Back, after', Date.now() - t, 'ms'); await waits('1.png'); hold = ''; letGo(); say(await is(150, 150, '200,0,1') && await is(150, 450, '200,0,3'), 'web: and the pictures come');
    hold = '/two'; forget(); await tap(300, 25); say(await waits('/two'), 'web: a page that does not end'); await sleep(1500); say(await js('glass(5, 1740)') === '32,96,160' && await js('glass(1070, 1500)') === PICS, 'web: the bar says what loads, and the old page is there');
    const b = await lines(); await drag(1200, 700); say(b !== await lines(), 'web: which moves'); t = Date.now(); await keys('bs'); await sleep(200); hold = ''; letGo(); await sleep(300); say(await js('glass(1070, 1500)') === PICS, 'web: Back: it stays');
    await keys('q'); await sleep(500); { const l = await LEVEL(); say(l?.[1] === deep, 'web: the stacks are as deep as before', deep, l?.[1]); }
    let wrong = 0; for (let i = 0; i < ROUNDS && wrong < 6; i++) { const what = i % 4; forget(); hold = what < 2 ? '.png' : '/pics'; await show('/two?' + i); let ok = await paper(TWO); await tap(300, 25); ok &&= await waits(hold); await sleep(dice(150)); hold = '';
      if (what === 0) { await tap(300, 25); ok &&= await paper(TWO); } if (what === 2) { await keys('bs'); await sleep(100); letGo(); ok &&= await paper(TWO); }
      await keys('q'); await sleep(300); const l = await LEVEL(); letGo(); if (!ok || l?.[1] !== deep) { wrong++; say(false, 'web: round', i, 'kind', what, l?.[0], asked.join(' ')); } }
    say(!wrong, 'web:', ROUNDS, 'times tap, Back or Close during a load, stacks level'); await type('hex longest @ . hz . decimal'); await sleep(200); console.log('     longest wait for a finger in the last, ticks and a second\'s:', /([0-9A-F]+ [0-9A-F]+) +ok/.exec((await screen()).split('longest').at(-1))?.[1]);
  }); } catch (e) { say(false, e.stack); } finally { server.close(); server.closeAllConnections(); }
}
(async () => { const list = process.argv.slice(2).filter(x => !+x); for (const [n, f] of Object.entries({ phone: onPhone, web })) if (!list.length || list.includes(n)) await f(); process.exit(failed); })();
