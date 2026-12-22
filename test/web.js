#!/usr/bin/env node
// Forth in a page, in headless Chrome with a profile of its own, see WEB.md. Needs no QEMU.
//   test/web.js              all groups; test/web.js disk ... only those
// Screenshots go to build/shots. Run web-os/build.sh first.
require('./ends');
const { spawn } = require('child_process');
const fs = require('fs'), os = require('os');
process.chdir(__dirname + '/..');
const sleep = ms => new Promise(r => setTimeout(r, ms));
const CP = ' ☺☻♥♦♣♠•◘○◙♂♀♪♫☼►◄↕‼¶§▬↨↑↓→←∟↔▲▼';
const HI = 'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■ ';
const CODES = { ' ': 'Space', space: 'Space', '.': 'Period', '/': 'Slash', '-': 'Minus', ',': 'Comma', ';': 'Semicolon', ret: 'Enter', esc: 'Escape', tab: 'Tab',
  up: 'ArrowUp', down: 'ArrowDown', left: 'ArrowLeft', right: 'ArrowRight', end: 'End', home: 'Home', bs: 'Backspace' };
const code = k => CODES[k] || (/^[a-z]$/.test(k) ? 'Key' + k.toUpperCase() : /^\d$/.test(k) ? 'Digit' + k : k.toUpperCase());
let failed = 0;
const say = (ok, ...what) => { console.log(ok ? 'ok  ' : 'FAIL', ...what); failed |= !ok; };

// Microphone and camera are always Chrome's pretended ones: a tone of 500 Hz of our own, and its test picture
const TONE = os.tmpdir() + '/forth-tone-' + process.pid + '.wav';
{ const n = 48000 * 2, b = Buffer.alloc(44 + n * 2); b.write('RIFF'); b.writeUInt32LE(36 + n * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22);
  b.writeUInt32LE(48000, 24); b.writeUInt32LE(96000, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(n * 2, 40);
  for (let i = 0; i < n; i++) b.writeInt16LE(Math.sin(i * 500 / 48000 * 2 * Math.PI) * 12000, 44 + i * 2); fs.writeFileSync(TONE, b); process.on('exit', () => fs.rmSync(TONE)); }
// Chrome's own protocol, over a WebSocket. Nothing may wait for ever: a connection that gets lost is an error
const within = (ms, what, p) => { let t; return Promise.race([p, new Promise((_, no) => { t = setTimeout(() => no(Error(what + ': nothing after ' + ms / 1000 + ' s')), ms); })]).finally(() => clearTimeout(t)); };
async function browser(port, body, host = 'localhost') {
  const origin = `http://${host}:${port}`;
  const dir = fs.mkdtempSync(os.tmpdir() + '/forth-web-');
  const q = spawn(process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--no-first-run',
    '--user-data-dir=' + dir, '--remote-debugging-port=0', '--window-size=1280,900', '--mute-audio', '--disable-audio-output',
    '--disable-backgrounding-occluded-windows', '--disable-renderer-backgrounding', '--disable-background-timer-throttling',
    '--disable-features=AudioServiceSandbox', '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream', '--use-file-for-fake-audio-capture=' + TONE, 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  try {
    const debug = await within(60000, 'Chrome starts', new Promise((ok, no) => { let s = ''; q.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/127[^\s]*/); if (m) ok(m[0]); }); q.on('close', () => no(Error(s))); }));
    const list = await (await fetch(debug.replace(/^ws(.*?\d+)\/.*/, 'http$1/json'), { signal: AbortSignal.timeout(20000) })).json();
    const ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl), wait = new Map(), log = [];
    await within(20000, 'Chrome answers', new Promise((ok, no) => { ws.onopen = ok; ws.onerror = ws.onclose = () => no(Error('no way to Chrome')); }));
    let id = 0;
    ws.onmessage = e => { const m = JSON.parse(e.data);
      if (m.id) { const w = wait.get(m.id); if (!w) return; const [ok, no, method] = w; m.error ? no(Error(method + ': ' + m.error.message)) : ok(m.result); }
      if (m.method === 'Runtime.exceptionThrown') log.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text);
      if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error') log.push(m.params.args.map(a => a.value ?? a.description).join(' '));
      if (m.method === 'Network.requestWillBeSent') log.urls.add(m.params.request.url); };
    log.urls = new Set();
    ws.onclose = () => { for (const [, no] of wait.values()) no(Error('Chrome is gone')); };
    const send = (method, params = {}, ms = 120000) => {
      const n = ++id;
      return within(ms, method, new Promise((ok, no) => { if (ws.readyState !== 1) return no(Error('Chrome is gone')); wait.set(n, [ok, no, method]); ws.send(JSON.stringify({ id: n, method, params })); })).finally(() => wait.delete(n));
    };
    for (const d of ['Runtime', 'Page', 'Network']) await send(d + '.enable');
    await send('Emulation.setFocusEmulationEnabled', { enabled: true });      // or the Mac hides the window, and a hidden page draws nothing
    const js = async (expression, ms) => (await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true }, ms)).result.value;
    const key = async (k, up = true) => {
      const ctrl = /^ctrl-/.test(k), name = ctrl ? k.slice(5) : k, e = { code: code(name), key: name.length === 1 ? name : code(name), modifiers: ctrl ? 2 : 0 };
      if (ctrl) await send('Input.dispatchKeyEvent', { type: 'rawKeyDown', code: 'ControlLeft', key: 'Control', modifiers: 2 });
      await send('Input.dispatchKeyEvent', { type: 'rawKeyDown', ...e });
      if (up) await send('Input.dispatchKeyEvent', { type: 'keyUp', ...e });
      if (ctrl) await send('Input.dispatchKeyEvent', { type: 'keyUp', code: 'ControlLeft', key: 'Control' }); };
    const keys = async s => { for (const k of s.split(' ').filter(Boolean)) { await (/^wait/.test(k) ? sleep(+k.slice(4)) : key(k)); await sleep(15); } };
    const type = async text => { for (const c of text) await key(c); await key('ret'); };
    const click = async (x, y) => { for (const t of ['mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type: t, x, y, button: 'left', buttons: t === 'mousePressed' ? 1 : 0, clickCount: 1 }); };
    const screen = async ms => { const b = Buffer.from(await js(`window.mem ? btoa(String.fromCharCode(...new Uint8Array(mem, 0x118000, 4000))) : ''`, ms) || '', 'base64');
      let s = ''; for (let i = 0; i < b.length / 2; i++) { const c = b[i * 2]; s += (c < 32 ? CP[c] : c < 127 ? String.fromCharCode(c) : c > 127 ? HI[c - 128] : ' ') + (i % 80 === 79 ? '\n' : ''); } return s; };
    const shot = async name => { const { data } = await send('Page.captureScreenshot'); fs.mkdirSync('build/shots', { recursive: true }); fs.writeFileSync(`build/shots/${name}.png`, data, 'base64'); };
    const see = async (what, ...want) => { let s, missing;
      for (const end = Date.now() + 8000; ;) { s = await screen(); missing = want.filter(w => !s.includes(w)); if (!missing.length || Date.now() > end) break; await sleep(60); }
      if (missing.length) console.log(s || await js("[crossOriginIsolated, sessionStorage.again, navigator.serviceWorker.controller?.state, document.readyState, document.body.textContent].join(' / ')")); say(!missing.length, what, missing.length ? missing : ''); return s; };
    const open = async (path = '/') => { await send('Page.navigate', { url: origin + path }); };
    await body({ send, js, key, keys, type, click, screen, shot, see, open, log });
    say(!log.length, 'no error in the page', log.join('\n'));
    say([...log.urls].every(u => u.startsWith(origin + '/') || u.startsWith('blob:' + origin + '/') || /^about:/.test(u)), 'asks nobody but its own server', [...log.urls].filter(u => !u.includes(host)).join(' '));
    ws.close();
  } finally { if (q.exitCode === null && q.signalCode === null) { const gone = new Promise(r => q.on('exit', r)); q.kill(); await within(10000, 'Chrome ends', gone).catch(() => q.kill('SIGKILL')); } q.stderr.destroy(); fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5 }); }
}

const groups = {
  async commander({ open, see, keys, type, shot, click, js, send, screen }) {
    await open('/?2+2.#code=666+.');
    const s = await see('two panels, from a server that does not send the headers', '10Quit', 'SUB-DIR', '╔', ' C:\\ ', 'games', 'hello.fth', 'C:\\>');
    say(!s.includes('666'), 'the address is not run');
    await shot('commander');
    const to = async name => { const rows = (await screen()).split('\n').slice(2, 20); let n = -1; for (let k = 0; k < 3; k++) rows.forEach((l, y) => { if (l.slice(1 + k * 13, 13 + k * 13).trim() === name) n = k * 18 + y; });
      await keys('home' + ' down'.repeat(n)); };
    await to('readme.txt'); await keys('f3'); await see('opens a file', 'forth-os commander, in a web page'); await shot('file');
    await keys('esc'); await to('hello.fth'); await keys('ret'); await see('runs hello.fth', 'Hello from a file!', 'Press any key');
    await keys('a'); await type('2 3 + .'.replace('+', 'swap -')); await see('a line below the panels', '1 ', 'Press any key');
    await keys('a'); await type('write kept.txt i am still here'); await see('writes a file', 'Press any key');
    await keys('a wait900'); await send('Page.reload'); await sleep(300);
    await see('the file survives a reload', 'kept.txt', '10Quit');
    await keys('f10'); await type('include kept.txt'); await see('and what is in it', 'i ?');
    await type(': loops begin again ; loops'); await keys('wait300 ctrl-c'); await see('Ctrl-C stops a loop', '^C'); await type('7 8 * .'.replace('*', 'drop')); await see('and the prompt is back', '7  ok');
    await type('rm kept.txt'); await keys('ctrl-o'); await see('Ctrl-O', '10Quit');
    const r = await js('(r => [r.left, r.top, r.width, r.height])(canvas.getBoundingClientRect())'), at = (x, y) => click(r[0] + (x + .5) * r[2] / 80, r[1] + (y + .5) * r[3] / 25);
    await at(3, 5); await at(3, 3); await sleep(100); await at(3, 3); await see('two clicks open a directory', ' C:\\games ', 'snake.fth'); await at(78, 24); await type('3 .'); await see('a click on Quit', '3  ok');
  },
  async games({ open, see, keys, type, shot, screen, js }) {
    await open(); await see('boots', '10Quit'); await keys('f10');
    await type('include games/snake.fth'); await sleep(700); const a = await screen(); await sleep(300); const b = await screen();
    say(a !== b && b.includes('█'), 'snake moves'); await shot('snake'); await keys('esc'); await see('snake ends', 'GAME OVER');
    await type('include games/rogue.fth'); await see('rogue', '@'); await keys('left right up down'); await shot('rogue'); await keys('esc wait200 esc wait300'); await type('5 .'); await see('rogue ends', '5  ok');
  },
  // All streams that the page ever gets are noted, to see that each ends
  async voice({ open, see, keys, type, shot, js, click, send }) {
    await send('Page.addScriptToEvaluateOnNewDocument', { source: STREAMS });
    await open(); await see('boots', '10Quit'); await keys('f10');
    await type('include voice.fth'); await see('voice notes', 'VOICE NOTES', 'no notes yet');
    const tap = async (col, line) => { const r = await js('(r => [r.left, r.top, r.width, r.height])(face.getBoundingClientRect())'); await click(r[0] + (col + .5) * r[2] / 80, r[1] + (line + .5) * r[3] / 25); await sleep(150); };
    const live = () => js('streams.map(s => s.getTracks().map(t => t.kind + t.readyState)).join()');
    say(await live() === '', 'no microphone before the button');
    await tap(13, 8); await see('records', 'RECORDING'); await sleep(2500); say(await live() === 'audiolive', 'the microphone is on', await live()); await shot('recording');
    await tap(13, 8); await see('a note', 'NOTE01', 'saved'); say(await live() === 'audioended', 'the second tap ends it', await live()); await shot('voice');
    const [n, crossings, top] = await js(`(() => { const n = M.getInt32(0x1800028, true) / 2; let c = 0, top = 0, last = 0; for (let i = 4000; i < 20000; i++) { const x = M.getInt16(0x180002C + i * 2, true); if (x > 0 && last <= 0) c++; if (x) last = x; top = Math.max(top, x); } return [n, c, top]; })()`);
    say(Math.abs(crossings - 500) < 5 && top > 1000, 'it is our tone', crossings + ' Hz', n / 16000 + ' s', top);
    const heard = await js('M.getInt32(0x10B084, true)'); await tap(40, 3); await sleep(900); const more = await js('M.getInt32(0x10B084, true)'); await shot('playing'); say(more > 10000, 'plays it', heard, more);
    await tap(40, 3); await tap(13, 8); await see('records again', 'RECORDING'); await sleep(600); await keys('esc wait400'); await type('5 .'); await see('Esc ends it', '5  ok'); say(!/live/.test(await live()), 'and the microphone', await live());
    await type('include voice.fth'); await see('both notes', 'NOTE02'); await tap(13, 8); await see('records', 'RECORDING'); await sleep(600); await keys('ctrl-c wait500'); await type('6 .'); await see('Ctrl-C ends it', '6  ok'); say(!/live/.test(await live()), 'and the microphone', await live());
    await sleep(700);
    await send('Page.reload'); await sleep(300); await see('reload', '10Quit'); await keys('f10'); await type('include voice.fth'); await see('the notes survive', 'NOTE01', 'NOTE03'); await tap(74, 3); await see('asks once more', 'SURE?'); await tap(74, 3); await see('deleted', 'deleted'); await keys('esc');
  },
  async camera({ open, see, keys, type, shot, js, send }) {
    await send('Page.addScriptToEvaluateOnNewDocument', { source: STREAMS });
    await open(); await see('boots', '10Quit'); await keys('f10'); await type('include camera.fth'); await sleep(2000);
    const live = () => js('streams.map(s => s.getTracks().map(t => t.kind + t.readyState)).join()');
    say(await live() === 'videolive', 'the camera is on, without sound', await live());
    for (const k of '123') { await keys(k + ' wait500'); const f = await js('frames'); await sleep(1000); say(await js('frames') - f > 10, 'picture ' + k, await js('frames') - f + ' a second'); await shot('camera' + k); }
    await keys('esc wait300'); await type('5 .'); await see('Esc ends it', '5  ok'); say(await live() === 'videoended', 'and the camera', await live());
    await type('include camera.fth'); await sleep(1500); await keys('ctrl-c wait300'); await type('6 .'); await see('Ctrl-C too', '6  ok'); say(!/live/.test(await live()), 'and the camera', await live());
  },
  // Every program of the disk: opened with two clicks, some keys, a picture, and back to the panels
  async programs({ send, open, see, keys, shot, screen, js, click }) {
    const only = (process.env.ONLY || '').split(' ').filter(Boolean);
    await open(); await see('boots', '10Quit');
    const core = () => js('Array.from(new Int32Array(mem, 64, 0x1000)).reduce((h, n) => Math.imul(h ^ n, 16777619), 0)'), before = await core();
    const cell = async (x, y) => { const r = await js('(r => [r.left, r.top, r.width, r.height])(canvas.getBoundingClientRect())'); await click(r[0] + (x + .5) * r[2] / 80, r[1] + (y + .5) * r[3] / 25); await sleep(120); };
    const pick = async name => { const rows = (await screen()).split('\n'); for (let y = 2; y < 20; y++) for (let k = 0; k < 3; k++)
      if (rows[y]?.slice(1 + k * 13, 13 + k * 13).trim() === name.slice(0, 12)) { await cell(2 + k * 13, y); await cell(2 + k * 13, y); return true; } return false; };
    for (const [dir, list] of Object.entries(PROGRAMS)) {
      if (dir) { await cell(2, 4); await pick(dir); }     // another row first: a click on the selected one opens it
      for (const [name, [wait, play, leave = 'esc']] of Object.entries(list)) if (!only.length || only.includes(name)) {
        const found = await pick(name + '.fth'); if (!found) { say(false, name, 'is not in the panel'); continue; }
        await sleep(wait); await (play.call ? play({ send, js }) : keys(play));
        const [f, t, heard] = await js('[frames, performance.now(), M.getInt32(0x10B084, true)]'), pixels = await js('M.getInt32(0x10B00C, true)'); await sleep(1000);
        const [g, u, more] = await js('[frames, performance.now(), M.getInt32(0x10B084, true)]'); await shot(name);
        let s;
        for (let i = 0; i < 60 && !(s = await screen()).includes('Press any key'); i++) { if (i % (leave.includes(' ') ? 60 : 10) === 0) await keys(leave); await sleep(100); }
        const error = /^.*( \?|CPU fault|Stack overflow|\^C).*$/m.exec(s)?.[0];
        await keys('esc');
        for (let i = 0; i < 30 && !(await screen()).includes('10Quit'); i++) await sleep(100);
        const back = (await screen()).includes('10Quit'), same = await core() === before;
        say(!error && back && same, name, `${((g - f) * 1000 / (u - t)).toFixed(0)} pictures/s`, pixels ? 'pixels' : 'text or GPU', more > heard ? (more - heard) / 1000 + ' KB of sound' : '', error ? error.trim() : '', back ? '' : 'NOT BACK\n' + s, same ? '' : 'CORE CHANGED');
        if (!back) return; }
      if (dir) await pick('..'); }
  },
};
const STREAMS = `window.streams = []; { const d = navigator.mediaDevices, get = d.getUserMedia.bind(d); d.getUserMedia = async w => { const s = await get(w); streams.push(s); return s; }; }`;
// Draws a zigzag with the mouse, in parts of the picture
const drag = async ({ send, js }) => {
  const r = await js('(r => [r.left, r.top, r.width, r.height])(face.getBoundingClientRect())');
  for (let i = 0; i < 40; i++) { await send('Input.dispatchMouseEvent', { type: i ? i < 39 ? 'mouseMoved' : 'mouseReleased' : 'mousePressed', button: 'left', buttons: i < 39 ? 1 : 0, clickCount: 1,
    x: r[0] + r[2] * (.2 + i * .015), y: r[1] + r[3] * (.5 + .2 * Math.sin(i / 3)) }); await sleep(25); } };
// Moves the mouse a little off the middle, which tilts the phone
const tilt = async ({ send }) => { for (const x of [640, 660, 690]) { await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y: 440 }); await sleep(700); } };
// wait before playing, keys or what else to do, the keys that leave
const PROGRAMS = {
  '': { hello: [300, ''], mandel: [1500, 'c'], orbs: [4000, ''], paint: [800, drag], teapot: [800, 'left'],
    tracker: [1500, 'space'], race: [6000, ''], cores: [8000, ''], ray: [6000, ''], cube: [1500, ''], beer: [5000, tilt], compass: [3000, tilt], ball: [2000, tilt], vader: [7000, ''],
    doom: [4000, 'ret wait500 ret wait500 ret wait500 ret wait2500 up wait100 up wait300 ctrl-f', 'f10'], quake: [6000, 'ret wait3000 up wait100 up', 'esc wait500 up up ret'] },
  games: { asteroids: [800, 'space wait600 space right'], cogward: [2500, 'ret wait800 up'], embers: [1500, 'ret wait300 up'],
    rogue: [300, 'left right'], snake: [500, ''] },
};
module.exports = { browser };
if (require.main === module) (async () => {
  const server = spawn('node', ['tools/web.js', '0', 'bare'], { stdio: ['ignore', 'pipe', 'inherit'] });
  const port = await new Promise(r => server.stdout.on('data', d => r(String(d).match(/:(\d+)\//)[1])));
  try { for (const g of process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(groups)) { console.log('-- ' + g); await browser(port, groups[g]); } }
  catch (e) { say(false, e.stack); }
  finally { server.kill(); process.exitCode = failed; }
})();
