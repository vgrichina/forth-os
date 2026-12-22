#!/usr/bin/env node
// disk/guide.fth, a program with pictures, in the phone's commander on QEMU: phone/build.sh fake, then this. Every chapter
// is opened and every demo run, by keys over USB and by fingers in the picture; Forth answers over USB meanwhile, and
// afterwards the system has the memory it had. Checked are the picture (pixels of the 640 x 480 at LFB) and what the
// guide writes to the unseen text screen for this test.
// guide.js [image] [shots]   image.bin and image.rd, instead of build/nc-fake; shots: pictures in build/guide-*.ppm
// guide.js js [shots]         the same in web-os, in headless Chrome, by keys and clicks: sh web-os/build.sh first.
//                             Pictures in build/shots/guide-*.png
const fs = require('fs'), { phone, computer, sleep, until } = require('./phone.js');
const web = process.argv[2] === 'js', image = web ? '' : process.argv[2] || 'build/nc-fake', shots = process.argv.includes('shots');
const BASE = 0x40081000, LFB = 0x1040000;
let failed = 0, pics = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'guide', what); failed |= !ok; return ok; };
const C = { side: 0x151A27, card: 0x1D2435, blue: 0x4F8CFF, gold: 0xFFB547, white: 0xFFFFFF, bg: 0x0F131D };
const IX = 184, IY = 70;

// The same walk through the guide on both machines. m: type(keys), tap(x, y) in the picture, screen() the text screen,
// pixels(x, y, w, h) of the picture, shot(name), usb(line) or null
async function walk(m) {
  const shows = async (re, ms = 15000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(100)) if (re.test(await m.screen())) return true; console.log(await m.screen()); return false; };
  const px = async (x, y) => (await m.pixels(x, y, 1, 1))[0];
  const near = (a, b) => [16, 8, 0].every(s => Math.abs((a >> s & 255) - (b >> s & 255)) < 24);
  const colours = async (x, y, w, h) => new Set(await m.pixels(x, y, w, h)).size;
  const home = async () => check(await shows(/GUIDE to forth-os/), 'the contents');
  const open = async (n, title) => { await m.type(String(n)); return check(await shows(new RegExp(`${n} of 9 : ${title}`)) && /Try it: /.test(await m.screen()), `chapter ${n}: ${title}`); };
  const back = async () => { await m.type('q', 800); await m.type('q', 800); return home(); };

  await home(); check(/1 What this is, how it boots/.test(await m.screen()) && /9 Small demos/.test(await m.screen()), 'all nine chapters');
  await sleep(500); check(near(await px(10, 300), C.side) && near(await px(IX + 100, 84 + 92), C.card), 'the picture: a sidebar and cards');
  check(await colours(0, 0, 640, 80) > 8, 'smoothed letters in the title'); await m.shot('home');

  await open(1, 'What this is'); await sleep(800);
  check(near(await px(IX + 130, 452), C.blue), 'the picture: the blue Try it button'); await m.shot('chapter-1');
  await m.type('t'); check(await shows(/PLATFORM says +forth-os/), 'this machine: its name');
  check(/the newest six: GUIDE /.test(await m.screen()), 'and the guide\'s own words on top');
  if (m.usb) check(/\b42 +ok/.test(await m.usb('6 7 * .')), 'Forth answers over USB while it runs');
  await sleep(500); await m.shot('demo-1'); await back();

  await open(2, 'Forth in two minutes'); await sleep(500); await m.shot('chapter-2');
  await m.type('t'); await shows(/a b c d: an example/);
  await m.type('b'); check(await shows(/> \. 49/, 20000), 'the example: : SQUARE DUP * ; 7 SQUARE . gives 49');
  await m.type('a'); check(await shows(/stack: 20 /, 20000), 'word by word, 2 3 + 4 * leaves 20');
  await sleep(800); check(near(await px(IX + 310, IY + 358 - 20), C.gold), 'the picture: the stack drawn, its top in gold'); await m.shot('demo-2');
  await m.type('y', 500); await m.type('6 7 * .\r', 800); check(await shows(/> \. 42/, 20000), 'a typed line runs');
  await back();
  if (m.usb) check(/\?/.test(await m.usb('SQUARE')), 'and the words it made are gone');

  await open(3, 'The live system'); await sleep(500); await m.shot('chapter-3');
  await m.type('t'); check(await shows(/: INCLUDED .*RESOLVE FETCH EVAL/), 'SOURCE-OF shows a word of the system');
  check(/: MEANING +\( c -- c \) \\ keys/.test(await m.screen()), 'and one of the guide, with its comment'); await sleep(500); await m.shot('demo-3-source');
  await m.type('n'); check(await shows(/hi, swapped in place hi, swapped in place/), 'a word swapped in place, for its callers');
  check(/\bHI\b/.test(await m.screen()), 'CHANGES lists it'); await sleep(500); await m.shot('demo-3-swapped');
  if (m.usb) check(/: RIPPLES/.test(await m.usb('SOURCE-OF RIPPLES')), 'SOURCE-OF RIPPLES over USB while the guide runs');
  await back();

  await open(4, 'Screen, text and touch'); await sleep(500); await m.shot('chapter-4');
  await m.tap(IX + 220, 452); check(await shows(/Tap or click anywhere/), 'a finger presses Try it');
  await m.tap(300, 200); check(await shows(/finger or click at x 30[01] y 20[01] /), 'a tap says where it was');
  await m.type('a'); check(await shows(/key 97 'a'/), 'a key says what it was');
  await sleep(300); check(near(await px(IX + 4, IY + 322 + 17), C.gold) || near(await px(IX + 22, IY + 322 + 4), C.gold), 'the picture: the key as a keycap'); await m.shot('demo-4');
  await m.tap(IX + 55, 452); check(await shows(/4 of 9 : Screen/), 'the Back button');
  await m.tap(40, 452); await home();
  await m.tap(IX + 220, 84 + 110 + 50); check(await shows(/5 of 9 : Commander/), 'a finger opens a chapter in the contents');
  await m.tap(IX + 390, 452); check(await shows(/6 of 9 : Drivers/), 'Next > turns the page'); await m.type('q', 800); await home();

  await open(5, 'Commander, files'); await m.type('t'); check(await shows(/It has \d+ bytes/), 'it reads /readme.txt');
  check(await shows(/forth-os/, 3000), 'and shows its start'); await sleep(500); await m.shot('demo-5'); await back();

  await open(6, 'Drivers on the phone'); await sleep(500); await m.shot('chapter-6');
  await m.type('t'); check(await shows(/here +RUN-TASK tasks\.fth/), 'drivers: tasks.fth is here');
  check(/nothing was turned on/.test(await m.screen()), 'and the others are looked up'); await sleep(2500); await m.shot('demo-6'); await back();

  await open(7, 'The web browser'); await sleep(500); await m.shot('chapter-7');
  await m.type('t'); check(await shows(/http:\/\/example\.com\//, 120000), 'the HTML parser lists the links of /web/start.htm');
  await shows(/cube\.htm/, 5000); check(/Where to\?/.test(await m.screen()) && /balls\.htm/.test(await m.screen()) && !/error/.test(await m.screen()), 'with its heading, and no error');
  await sleep(1000); check(near(await px(IX + 400, IY + 180), C.white), 'the picture: the page drawn white'); await m.shot('demo-7'); await back();
  if (m.usb) check(/\?/.test(await m.usb('SELECT')), 'and html.fth is forgotten again');

  await open(8, 'Design patterns'); await sleep(500); await m.shot('chapter-8');
  await m.type('t'); check(await shows(/The task is over/, 180000), 'a task finds primes beside the guide');
  check(m.usb ? /Refused, and the error was caught/.test(await m.screen()) : /Nothing stopped it/.test(await m.screen()), 'the write into the core: refused where the core is sealed');
  check(/found 2262 primes, the newest 19997/.test(await m.screen()), 'the task found all 2262 primes below 20000'); await sleep(500); await m.shot('demo-8'); await back();

  await open(9, 'Small demos'); await sleep(500); await m.shot('chapter-9');
  await m.type('t'); await shows(/r ripples/); await sleep(500); await m.shot('demo-9');
  await m.type('r', 2500); check(await colours(IX, IY, 440, 352) > 20, 'ripples of many colours'); await m.shot('demo-9-ripples');
  await m.type('x', 1000); check(await shows(/r ripples/), 'a key ends them');
  await m.type('s', 1000);
  for (let i = 0; i < 10; i++) {          // five by their letter, five by a finger
    const all = [...(await m.screen()).matchAll(/star at x (\d+) y (\d+) key ([a-z])/g)], s = all[all.length - 1];
    if (!s) { check(false, 'a star'); break; }
    if (i === 3) await m.shot('demo-9-star');
    if (i % 2) await m.tap(+s[1], +s[2]); else await m.type(s[3], 300);
    for (const end = Date.now() + 5000; Date.now() < end && (await m.screen()).match(/star at x/g)?.length === all.length && !/You caught/.test(await m.screen()); ) await sleep(100);
  }
  check(await shows(/You caught 10 of 10/), 'ten stars caught, five by letter, five by finger'); await sleep(500); await m.shot('demo-9-caught'); await m.type('q', 800);
  await m.type('c', 800); for (let i = 0; i < 3; i++) await m.tap(400, 250); await m.type('z', 300); await m.type('z', 600);
  check(await shows(/taps and keys: 5 /), 'the counter counts taps and keys'); await m.shot('demo-9-counter'); await m.type('q', 800);
  await shows(/r ripples/); await back();

  await m.type('x', 1500); check(await shows(/Press any key/), 'x leaves the guide');
}

if (web) (async () => {
  const { spawn } = require('child_process'), { browser } = require('./web.js');
  const server = spawn('node', ['tools/web.js', '0', 'bare'], { stdio: ['ignore', 'pipe', 'inherit'] });
  const port = await new Promise(r => server.stdout.on('data', d => r(String(d).match(/:(\d+)\//)[1])));
  try { await browser(port, async ({ send, open, keys, key, type, screen, shot, js }) => {
    const shows = async (re, ms = 10000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(100)) if (re.test(await screen())) return true; return false; };
    await open(); check(await shows(/10Quit/, 30000), 'web-os: the commander starts');
    await type('include guide.fth');
    const m = {
      type: async (s, ms = 400) => { for (const c of s) await key(c === '\r' ? 'ret' : c); await sleep(ms); },
      tap: async (x, y) => { const r = await js('(r => [r.left, r.top, r.width, r.height])(document.querySelector("canvas").getBoundingClientRect())');
        const at = { x: r[0] + (x + .5) * r[2] / 640, y: r[1] + (y + .5) * r[3] / 480, button: 'left', clickCount: 1 };
        await send('Input.dispatchMouseEvent', { type: 'mouseMoved', ...at, button: 'none' }); await sleep(100);
        await send('Input.dispatchMouseEvent', { type: 'mousePressed', ...at, buttons: 1 }); await sleep(200);
        await send('Input.dispatchMouseEvent', { type: 'mouseReleased', ...at, buttons: 0 }); await sleep(400); },
      screen, shot: async name => { if (shots) await shot('guide-' + name); },
      pixels: async (x, y, w, h) => { const out = [];
        for (let j = 0; j < h; j++) out.push(...await js(`[...new Uint32Array(mem, ${LFB + ((y + j) * 640 + x) * 4}, ${w})].map(c => c & 0xFFFFFF)`)); return out; },
      usb: null };
    await walk(m);
  }); } catch (e) { check(false, e.stack); } finally { server.kill(); }
  process.exit(failed);
})(); else (async () => {
  const p = phone('guide', image + '.bin', image + '.rd', [], 400000), c = computer(p);
  const screen = () => { const v = p.read(BASE + 0x118000, 4000); let s = '';
    for (let i = 0; i < 2000; i++) s += (i % 80 ? '' : '\n') + String.fromCharCode(v[i * 2] > 31 && v[i * 2] < 127 ? v[i * 2] : v[i * 2] > 127 ? 1 : 32); return s; };
  const type = async (s, ms = 400) => { await c.type(s); await sleep(ms); return c.heard(); };
  const pixels = (x, y, w, h) => { const out = []; for (let j = 0; j < h; j++) { const b = p.read(BASE + LFB + ((y + j) * 640 + x) * 4, w * 4);
    for (let i = 0; i < w; i++) out.push(b.readUInt32LE(i * 4) & 0xFFFFFF); } return out; };
  const png = (file, w, h, rgb) => { fs.writeFileSync(file + '.ppm', Buffer.concat([Buffer.from(`P6 ${w} ${h} 255\n`), rgb])); };
  const shot = name => { if (!shots) return; const v = pixels(0, 0, 640, 480), o = Buffer.alloc(640 * 480 * 3);
    v.forEach((c, i) => { o[i * 3] = c >> 16; o[i * 3 + 1] = c >> 8 & 255; o[i * 3 + 2] = c & 255; }); png(`build/guide-${String(++pics).padStart(2, '0')}-${name}`, 640, 480, o); };
  const panel = name => { if (!shots) return; const b = p.read(0x60000000, 1080 * 3 * 1920), o = Buffer.alloc(b.length);
    for (let y = 0, k = 0; y < 1080; y++) for (let x = 0; x < 1920; x++) { const i = (x * 1080 + 1079 - y) * 3; o[k++] = b[i + 2]; o[k++] = b[i + 1]; o[k++] = b[i]; }
    png(`build/guide-panel-${name}`, 1920, 1080, o); };
  let fingers;
  const tap = async (x, y) => { const b = Buffer.from([1, 0, 0, 0, 0, 1, 1, 1]); b.writeUInt16LE(1079 - Math.round(y * 2.25), 1); b.writeUInt16LE(240 + Math.round(x * 2.25), 3);
    p.write(fingers, b); await sleep(400); p.write(fingers, Buffer.alloc(8)); await sleep(500); };
  const usb = async line => { await c.type('\x1c'); await sleep(200); const r = await type(line + '\r', 800); await type('0 CONSOLE !\r'); return r; };
  const system = async () => (await usb('HERE . LATEST @ . SP@ S0 = .')).match(/\d+ \d+ -?\d+ /)?.[0] || 'nothing heard';
  try {
    await c.running(); await sleep(500); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    check(await until(() => /10Quit/.test(screen()), 20000), 'the commander starts'); await type('0 CONSOLE !\r');
    // as in gamesnc.js: the touch chip always answers with what is in FINGERS, and the timer runs
    await type(': YES -1 ; : CHIP S" LOOK-TAP" FIND @ LATEST @ >R LATEST ! S" LOOK" FIND R> LATEST ! CELLS-OF [\'] YES OVER ! 0 SWAP 4 + ! ; CHIP\r'); await type(' ');
    fingers = +(await type('FINGERS ORIGIN + 1073741824 - .\r')).split('\n')[1].trim().split(' ')[0] + 0x40000000; await type(' ');
    await type("HEX 401 1FE000 ! 600000 1FE004 ! DSB 8000000 PHYS ' GICD 4 + ! 8010000 PHYS ' GICC 4 + ! 1B ' VTIMER 4 + ! INTERRUPTS DECIMAL\r"); await type(' ');
    // as in nc64.js: the selection goes to a file, and Enter opens it, as a finger would
    await usb(': GO-TO ( a u -- ) N @ FOR 2DUP R@ 1- REC @ 1+ Z ROT OVER = IF SAME? IF R@ 1- CUR ! THEN ELSE 2DROP DROP THEN NEXT 2DROP ;');
    const before = await system();
    await usb('S" guide.fth" GO-TO'); await type('\r', 3000);
    const n0 = +(await usb('NOW @ .')).match(/(\d+) +ok/)?.[1]; await sleep(2000); const n1 = +(await usb('NOW @ .')).match(/(\d+) +ok/)?.[1];
    console.log(`     ${((n1 - n0) / 2).toFixed(1)} frames a second on the contents`); panel('contents');
    await walk({ type, tap, screen, pixels, shot, usb });
    panel('last');
    await type(' ', 800); check(await until(() => /10Quit/.test(screen()), 8000), 'back in the commander');
    const after = await system(); check(after === before, `with the memory it had (${before})`) || console.log(after);
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
