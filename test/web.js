#!/usr/bin/env node
// Forth in a page, in headless Chrome with a profile of its own, see WEB.md. Needs no QEMU.
//   test/web.js              all groups; test/web.js disk ... only those
// Screenshots go to build/shots. Run web-os/build.sh first.
const { spawn } = require('child_process');
const fs = require('fs'), os = require('os');
process.chdir(__dirname + '/..');
const sleep = ms => new Promise(r => setTimeout(r, ms));
const CP = ' ☺☻♥♦♣♠•◘○◙♂♀♪♫☼►◄↕‼¶§▬↨↑↓→←∟↔▲▼';
const HI = 'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■ ';
const CODES = { ' ': 'Space', '.': 'Period', '/': 'Slash', '-': 'Minus', ',': 'Comma', ';': 'Semicolon', ret: 'Enter', esc: 'Escape', tab: 'Tab',
  up: 'ArrowUp', down: 'ArrowDown', left: 'ArrowLeft', right: 'ArrowRight', end: 'End', home: 'Home', bs: 'Backspace' };
const code = k => CODES[k] || (/^[a-z]$/.test(k) ? 'Key' + k.toUpperCase() : /^\d$/.test(k) ? 'Digit' + k : k.toUpperCase());
let failed = 0;
const say = (ok, ...what) => { console.log(ok ? 'ok  ' : 'FAIL', ...what); failed |= !ok; };

// Chrome's own protocol, over a WebSocket
async function browser(port, body) {
  const dir = fs.mkdtempSync(os.tmpdir() + '/forth-web-');
  const q = spawn(process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--no-first-run',
    '--user-data-dir=' + dir, '--remote-debugging-port=0', '--window-size=1280,900', '--mute-audio', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  try {
    const debug = await new Promise((ok, no) => { let s = ''; q.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/127[^\s]*/); if (m) ok(m[0]); }); q.on('close', () => no(Error(s))); });
    const list = await (await fetch(debug.replace(/^ws(.*?\d+)\/.*/, 'http$1/json'))).json();
    const ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl), wait = new Map(), log = [];
    await new Promise(r => ws.onopen = r);
    let id = 0;
    ws.onmessage = e => { const m = JSON.parse(e.data);
      if (m.id) { const [ok, no] = wait.get(m.id); m.error ? no(Error(m.error.message)) : ok(m.result); }
      if (m.method === 'Runtime.exceptionThrown') log.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text);
      if (m.method === 'Network.requestWillBeSent') log.urls.add(m.params.request.url); };
    log.urls = new Set();
    const send = (method, params = {}) => new Promise((ok, no) => { wait.set(++id, [ok, no]); ws.send(JSON.stringify({ id, method, params })); });
    for (const d of ['Runtime', 'Page', 'Network']) await send(d + '.enable');
    const js = async expression => (await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true })).result.value;
    const key = async (k, up = true) => {
      const ctrl = /^ctrl-/.test(k), name = ctrl ? k.slice(5) : k, e = { code: code(name), key: name.length === 1 ? name : code(name), modifiers: ctrl ? 2 : 0 };
      if (ctrl) await send('Input.dispatchKeyEvent', { type: 'rawKeyDown', code: 'ControlLeft', key: 'Control', modifiers: 2 });
      await send('Input.dispatchKeyEvent', { type: 'rawKeyDown', ...e });
      if (up) await send('Input.dispatchKeyEvent', { type: 'keyUp', ...e });
      if (ctrl) await send('Input.dispatchKeyEvent', { type: 'keyUp', code: 'ControlLeft', key: 'Control' }); };
    const keys = async s => { for (const k of s.split(' ').filter(Boolean)) { await (/^wait/.test(k) ? sleep(+k.slice(4)) : key(k)); await sleep(15); } };
    const type = async text => { for (const c of text) await key(c); await key('ret'); };
    const click = async (x, y) => { for (const t of ['mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type: t, x, y, button: 'left', buttons: t === 'mousePressed' ? 1 : 0, clickCount: 1 }); };
    const screen = async () => { const b = Buffer.from(await js(`window.mem ? btoa(String.fromCharCode(...new Uint8Array(mem, 0x118000, 4000))) : ''`) || '', 'base64');
      let s = ''; for (let i = 0; i < b.length / 2; i++) { const c = b[i * 2]; s += (c < 32 ? CP[c] : c < 127 ? String.fromCharCode(c) : c > 127 ? HI[c - 128] : ' ') + (i % 80 === 79 ? '\n' : ''); } return s; };
    const shot = async name => { const { data } = await send('Page.captureScreenshot'); fs.mkdirSync('build/shots', { recursive: true }); fs.writeFileSync(`build/shots/${name}.png`, data, 'base64'); };
    const see = async (what, ...want) => { let s, missing;
      for (const end = Date.now() + 8000; ;) { s = await screen(); missing = want.filter(w => !s.includes(w)); if (!missing.length || Date.now() > end) break; await sleep(60); }
      if (missing.length) console.log(s || await js("[crossOriginIsolated, sessionStorage.again, navigator.serviceWorker.controller?.state, document.readyState, document.body.textContent].join(' / ')")); say(!missing.length, what, missing.length ? missing : ''); return s; };
    const open = async (path = '/') => { await send('Page.navigate', { url: `http://localhost:${port}${path}` }); };
    await body({ send, js, key, keys, type, click, screen, shot, see, open, log });
    say(!log.length, 'no error in the page', log.join('\n'));
    say([...log.urls].every(u => u.startsWith(`http://localhost:${port}/`) || /^about:|^blob:http:.localhost/.test(u)), 'asks nobody but its own server', [...log.urls].filter(u => !u.includes('localhost')).join(' '));
    ws.close();
  } finally { if (q.exitCode === null) { q.kill(); await new Promise(r => q.on('close', r)); } fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5 }); }
}

const groups = {
  async commander({ open, see, keys, type, shot, click, js, send, screen }) {
    await open('/?2+2.#code=666+.');
    const s = await see('two panels, from a server that does not send the headers', '10Quit', 'SUB-DIR', '╔', ' C:\\ ', 'games', 'hello.fth', 'C:\\>');
    say(!s.includes('666'), 'the address is not run');
    await shot('commander');
    await keys('end up f3'); await see('opens a file', 'forth-os commander, in a web page'); await shot('file');
    await keys('esc home down down down ret'); await see('runs hello.fth', 'Hello from a file!', 'Press any key');
    await keys('a'); await type('2 3 + .'.replace('+', 'swap -')); await see('a line below the panels', '1 ', 'Press any key');
    await keys('a'); await type('write kept.txt i am still here'); await see('writes a file', 'Press any key');
    await keys('a wait900'); await send('Page.reload'); await sleep(300);
    await see('the file survives a reload', 'kept.txt', '10Quit');
    await keys('f10'); await type('include kept.txt'); await see('and what is in it', 'i ?');
    await type(': loops begin again ; loops'); await keys('wait300 ctrl-c'); await see('Ctrl-C stops a loop', '^C'); await type('7 8 * .'.replace('*', 'drop')); await see('and the prompt is back', '7  ok');
    await type('rm kept.txt'); await keys('ctrl-o'); await see('Ctrl-O', '10Quit');
    const r = await js('(r => [r.left, r.top, r.width, r.height])(canvas.getBoundingClientRect())'), at = (x, y) => click(r[0] + (x + .5) * r[2] / 80, r[1] + (y + .5) * r[3] / 25);
    await at(3, 4); await at(3, 2); await sleep(100); await at(3, 2); await see('two clicks open a directory', ' C:\\games ', 'snake.fth'); await at(78, 24); await type('3 .'); await see('a click on Quit', '3  ok');
  },
  async games({ open, see, keys, type, shot, screen, js }) {
    await open(); await see('boots', '10Quit'); await keys('f10');
    await type('include games/snake.fth'); await sleep(700); const a = await screen(); await sleep(300); const b = await screen();
    say(a !== b && b.includes('█'), 'snake moves'); await shot('snake'); await keys('esc'); await see('snake ends', 'GAME OVER');
    await type('include games/rogue.fth'); await see('rogue', '@'); await keys('left right up down'); await shot('rogue'); await keys('esc wait200 esc wait300'); await type('5 .'); await see('rogue ends', '5  ok');
  },
  // Every program of the disk: opened with two clicks, some keys, a picture, and back to the panels
  async programs({ open, see, key, keys, shot, screen, js, click }) {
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
        await sleep(wait); await keys(play);
        const [f, t] = await js('[frames, performance.now()]'), pixels = await js('M.getInt32(0x10B00C, true)'); await sleep(1000);
        const [g, u] = await js('[frames, performance.now()]'); await shot(name);
        let s;
        for (let i = 0; i < 60 && !(s = await screen()).includes('Press any key'); i++) { if (i % 10 === 0) await key(leave); await sleep(100); }
        const error = /^.*( \?|CPU fault|Stack overflow|\^C).*$/m.exec(s)?.[0];
        await key('esc');
        for (let i = 0; i < 30 && !(await screen()).includes('10Quit'); i++) await sleep(100);
        const back = (await screen()).includes('10Quit'), same = await core() === before;
        say(!error && back && same, name, `${((g - f) * 1000 / (u - t)).toFixed(0)} pictures/s`, pixels ? 'pixels' : 'text', error ? error.trim() : '', back ? '' : 'NOT BACK\n' + s, same ? '' : 'CORE CHANGED');
        if (!back) return; }
      if (dir) await pick('..'); }
  },
};
// wait before playing, keys, the key that leaves
const PROGRAMS = {
  '': { hello: [300, ''], mandel: [1500, 'c'], orbs: [4000, ''], paint: [800, ''], teapot: [800, 'left'] },
  games: { asteroids: [800, 'ret wait300 right'], cogward: [2500, 'ret wait800 up'], embers: [1500, 'ret wait300 up'],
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
