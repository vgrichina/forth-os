#!/usr/bin/env node
// disk/guide.fth in the phone's commander on QEMU: phone/build.sh fake, then this. Every chapter is opened and every demo
// run, by keys over USB and by fingers; Forth answers over USB meanwhile, and afterwards the system has the memory it had.
// guide.js [image] [shots]   image.bin and image.rd, instead of build/nc-fake; shots: pictures in build/guide-*.ppm
// guide.js js                 the same in web-os, in headless Chrome, by keys and clicks: sh web-os/build.sh first. Pictures in build/shots
const fs = require('fs'), { phone, computer, sleep, until } = require('./phone.js');
const image = process.argv[2] || 'build/nc-fake', shots = process.argv.includes('shots'), BASE = 0x40081000;
let failed = 0, pics = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'guide', what); failed |= !ok; return ok; };
if (image === 'js') (async () => {
  const { spawn } = require('child_process'), { browser } = require('./web.js');
  const server = spawn('node', ['tools/web.js', '0', 'bare'], { stdio: ['ignore', 'pipe', 'inherit'] });
  const port = await new Promise(r => server.stdout.on('data', d => r(String(d).match(/:(\d+)\//)[1])));
  try { await browser(port, async ({ open, keys, type, click, screen, shot, js }) => {
    const shows = async (re, ms = 10000) => { let s; for (const end = Date.now() + ms; Date.now() < end; await sleep(100)) if (re.test(s = await screen())) return true; console.log(s); return false; };
    const cell = async (x, y) => { const r = await js('(r => [r.left, r.top, r.width, r.height])(canvas.getBoundingClientRect())'); await click(r[0] + (x + .5) * r[2] / 80, r[1] + (y + .5) * r[3] / 25); await sleep(300); };
    const go = async (k, ms = 400) => { await keys(k); await sleep(ms); };
    await open(); check(await shows(/10Quit/, 30000), 'web-os: the commander starts');
    await type('include guide.fth'); check(await shows(/GUIDE to forth-os/), 'the contents'); await shot('guide-contents');
    const chapter = async (n, title) => { await go(String(n)); check(await shows(new RegExp(`${n} of 9 : ${title}`)), `chapter ${n}: ${title}`); await go('t'); };
    const back = async () => { await go('q'); await go('q'); check(await shows(/GUIDE to forth-os/), 'and back'); };
    await chapter(1, 'What this is'); check(await shows(/PLATFORM says +forth-os js/), 'this machine: forth-os js'); await back();
    await chapter(2, 'Forth'); await go('e', 1500); check(await shows(/\b49 20\b/), 'the example runs'); await back();
    await chapter(3, 'The live'); check(await shows(/RESOLVE FETCH EVAL/), 'SOURCE-OF INCLUDED'); await go('n', 1500);
    check(await shows(/hi, swapped in place hi, swapped in place/), 'REPLACE swaps a word in place'); await back();
    await chapter(4, 'Screen'); await cell(40, 12); check(await shows(/finger or click at column 40 row 12/), 'a click says where it was'); await shot('guide-touch');
    await cell(72, 23); await cell(70, 24); check(await shows(/GUIDE to forth-os/), 'clicks on Back and Contents');
    await chapter(5, 'Commander'); check(await shows(/forth-os commander, in a web page/), 'it reads /readme.txt'); await back();
    await chapter(6, 'Drivers'); check(await shows(/here +RUN-TASK/), 'drivers looked up'); await back();
    await chapter(7, 'The web browser'); check(await shows(/http:\/\/example\.com\//, 120000), 'the HTML parser lists the links'); await shot('guide-web'); await back();
    await chapter(8, 'Design'); check(await shows(/The task is over/, 120000) && /2262 primes, the newest 19997/.test(await screen()), 'a task finds the primes');
    check(/Nothing stopped it/.test(await screen()), 'web-os has no read-only core, and the write changed nothing'); await shot('guide-task'); await back();
    await chapter(9, 'Small demos'); await go('r', 2500); await shot('guide-ripples'); await go('x', 1000); check(await shows(/r ripples/), 'ripples, and a key ends them');
    await go('s', 800);
    for (let i = 0; i < 10; i++) { const rows = (await screen()).split('\n'), row = rows.findIndex((l, r) => r > 1 && /\*[a-z]/.test(l)), col = rows[row].search(/\*[a-z]/);
      if (i % 2) await cell(col, row); else await go(rows[row][col + 1], 500); }
    check(await shows(/You caught 10 of 10/), 'ten stars caught, by keys and clicks'); await go('q');
    await go('c'); for (let i = 0; i < 3; i++) await cell(30, 12); await go('z'); await go('z');
    check(await shows(/taps and keys: 5 /), 'the counter'); await go('q'); await back();
    await go('q', 1000); check(await shows(/Press any key/), 'q leaves');
  }); } catch (e) { check(false, e.stack); } finally { server.kill(); }
  process.exit(failed);
})(); else (async () => {
  const p = phone('guide', image + '.bin', image + '.rd', [], 400000), c = computer(p);
  const screen = () => { const v = p.read(BASE + 0x118000, 4000); let s = '';
    for (let i = 0; i < 2000; i++) s += (i % 80 ? '' : '\n') + String.fromCharCode(v[i * 2] > 31 && v[i * 2] < 127 ? v[i * 2] : v[i * 2] > 127 ? 1 : 32); return s; };
  const type = async (s, ms = 400) => { await c.type(s); await sleep(ms); return c.heard(); };
  const shows = async (re, ms = 8000) => (await until(() => re.test(screen()), ms)) || (console.log(screen()), false);
  const pic = name => { if (!shots) return; const b = p.read(0x60000000, 1080 * 3 * 1920), o = Buffer.alloc(b.length);
    for (let y = 0, k = 0; y < 1080; y++) for (let x = 0; x < 1920; x++) { const i = (x * 1080 + 1079 - y) * 3; o[k++] = b[i + 2]; o[k++] = b[i + 1]; o[k++] = b[i]; }
    fs.writeFileSync(`build/guide-${++pics}-${name}.ppm`, Buffer.concat([Buffer.from('P6 1920 1080 255\n'), o])); };
  let fingers;
  const tap = async (col, row) => { const b = Buffer.from([1, 0, 0, 0, 0, 1, 1, 1]); b.writeUInt16LE(1079 - (row * 43 + 21), 1); b.writeUInt16LE(col * 24 + 12, 3);
    p.write(fingers, b); await sleep(150); p.write(fingers, Buffer.alloc(8)); await sleep(350); };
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
    await usb('S" guide.fth" GO-TO'); await type('\r', 2000);
    check(await shows(/GUIDE to forth-os/) && /What this is, how one image boots/.test(screen()) && /Small demos/.test(screen()), 'the contents, with all nine chapters'); pic('contents');
    const open = async (n, title) => { await type(String(n)); check(await shows(new RegExp(`${n} of 9 : ${title}`)) && /Try it: /.test(screen()), `chapter ${n}: ${title}`); };
    const tryIt = async (re, what, ms) => { await type('t'); check(await shows(re, ms), what); };
    const back = async () => { await type('q', 600); await type('q', 600); check(await shows(/GUIDE to forth-os/), 'and back to the contents'); };

    await open(1, 'What this is'); pic('chapter');
    await tryIt(/PLATFORM says +forth-os on a Nexus 5X/, 'this machine: its name');
    check(/the newest six: +GUIDE CHAPTER-PAGE CONTENTS/.test(screen()), 'and the guide\'s own words on top');
    check(/\b42 +ok/.test(await usb('6 7 * .')), 'Forth answers over USB while it runs');
    await back();

    await open(2, 'Forth in two minutes'); await type('t'); await shows(/e runs the example/);
    await type('e', 1000); check(await shows(/\b49 20\b/) && /\*{10}/.test(screen()), 'the example: 7 SQUARE . gives 49, the stars come');
    await type('y', 500); await type('6 7 * .\r', 1000); check(await shows(/\b42\b/), 'a typed line runs');
    await back();
    check(/\?/.test(await usb('SQUARE')), 'and the words it made are gone');

    await open(3, 'The live system');
    await tryIt(/: INCLUDED .*RESOLVE FETCH EVAL/, 'SOURCE-OF shows a word of the system');
    check(/: MEANING +\( c -- c \) \\ arrows/.test(screen()), 'and one of the guide, with its comment'); pic('source');
    await type('n'); check(await shows(/hi, swapped in place hi, swapped in place/, 10000), 'a word swapped in place, for its callers');
    check(/HI for HELLO/.test(screen()) || /\bHI\b/.test(screen()), 'CHANGES lists it'); pic('live');
    check(/: RIPPLES/.test(await usb('SOURCE-OF RIPPLES')), 'SOURCE-OF RIPPLES over USB while the guide runs, as chapter 9 says');
    await back();

    await open(4, 'Screen, text and touch');
    await tap(30, 24); check(await shows(/The 16 colours/), 'a finger presses Try it');
    await tap(40, 12); check(await shows(/finger or click at column 40 row 12/), 'a tap says where it was');
    await type('a'); check(await shows(/key 97 'a'/), 'a key says what it was'); pic('touch');
    await tap(72, 23); check(await shows(/4 of 9 : Screen/), 'the Back button');
    await tap(70, 24); check(await shows(/GUIDE to forth-os/), 'the Contents button');

    await tap(50, 5); check(await shows(/4 of 9 : Screen/), 'a finger opens a chapter in the contents');   // chapter 4 is right, second row
    await tap(50, 23); check(await shows(/5 of 9 : Commander/), 'Next > turns the page'); await type('q');

    await open(5, 'Commander, files and the RAM disk');
    await tryIt(/It has \d+ bytes/, 'it reads /readme.txt'); check(await shows(/forth-os on a Nexus 5X/, 2000), 'and shows its start');
    await back();

    await open(6, 'Drivers on the phone');
    await tryIt(/here +RUN-TASK tasks\.fth/, 'drivers: tasks.fth is here'); check(/here +START-INSIDE/.test(screen()) && /nothing was turned on/.test(screen()), 'and the others are looked up');
    await back();

    await open(7, 'The web browser');
    await tryIt(/http:\/\/example\.com\//, 'the HTML parser lists the links of /web/start.htm', 60000);
    check(/Where to\?/.test(screen()) && /balls\.htm/.test(screen()) && !/error/.test(screen()), 'with its heading, and no error'); pic('web');
    await back();
    check(/\?/.test(await usb('SELECT')), 'and html.fth is forgotten again');

    await open(8, 'Design patterns');
    await tryIt(/The task is over/, 'a task finds primes beside the guide', 60000);
    check(/Refused, and the error was caught/.test(screen()), 'the core is read-only: the write is refused');
    check(/found 2262 primes, the newest 19997/.test(screen()), 'the task found all 2262 primes below 20000'); pic('task');
    await back();

    await open(9, 'Small demos'); await type('t'); await shows(/r ripples/);
    await type('r', 1500); check(screen().split('\x01').length > 400, 'ripples fill the screen'); pic('ripples');
    await type('x', 800); check(await shows(/r ripples/), 'a key ends them');
    await type('s', 800);
    for (let i = 0; i < 10; i++) {          // five by their letter, five by a finger
      await shows(/Catch the star/); const s = screen().split('\n').slice(1), row = s.findIndex((l, r) => r > 1 && /\*[a-z]/.test(l)), col = s[row].search(/\*[a-z]/);
      if (i % 2) await tap(col, row); else await type(s[row][col + 1], 300);
    }
    check(await shows(/You caught 10 of 10/), 'ten stars caught, five by letter, five by finger'); await type('q', 600);
    await type('c', 600); for (let i = 0; i < 3; i++) await tap(30, 12); await type('zz', 600);
    check(await shows(/taps and keys: 5 /), 'the counter counts taps and keys'); await type('q', 600);
    await back();

    await type('q', 1500); check(await shows(/Press any key/), 'q leaves the guide');
    await type(' ', 800); check(await shows(/10Quit/), 'back in the commander');
    const after = await system(); check(after === before, `with the memory it had (${before})`) || console.log(after);
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
