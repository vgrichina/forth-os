#!/usr/bin/env node
// Doom in the phone's commander on QEMU, opened and left with fingers: phone/build.sh fake, then this.
// doomnc.js [image]   image.bin and image.rd, instead of build/nc-fake
const fs = require('fs'), { phone, computer, sleep, until, FB, STRIDE } = require('./phone.js');
const image = process.argv[2] || 'build/nc-fake';
if (!fs.existsSync('build/doom1.wad')) { console.log('skip doom in the commander: no WAD'); process.exit(0); }
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'doomnc', what); failed |= !ok; return ok; };
(async () => {
  const p = phone('doomnc', image + '.bin', image + '.rd'), c = computer(p), BASE = 0x40081000;
  const screen = () => { const v = p.read(BASE + 0x118000, 4000); return v.filter((_, i) => !(i & 1)).toString('latin1').replace(/(.{80})/g, '$1\n'); };
  const picture = () => p.read(BASE + 0x200000, 448 * 200), colors = () => new Set(picture()).size;
  const panels = () => /10Quit/.test(screen()) && /doom\.fth/.test(screen());
  const wait = async (f, what, ms = 15000) => check(await until(async () => { await sleep(50); return f(); }, ms), what) || console.log(screen());
  const type = async (s, ms = 400) => { await c.type(s); await sleep(ms); return c.heard(); };
  let fingers;
  // x and y as the phone is held, 1920 x 1080
  const tap = async (x, y, ms = 120) => { const b = Buffer.alloc(8); b[0] = 1; b.writeUInt16LE(1079 - y, 1); b.writeUInt16LE(x, 3);
    p.write(fingers, b); await sleep(ms); p.write(fingers, Buffer.alloc(8)); await sleep(250); };
  const file = async name => { const at = screen().split('\n').map(l => l.slice(0, 40)).findIndex(l => l.includes(name)); await tap(100, at * 43 + 20); await tap(100, at * 43 + 20); };
  const BUTTON = { menu: [1850, 130], fire: [1850, 950] };
  const system = async () => (await type("HEX HERE U. LATEST @ U. BUF U. SP@ S0 = . DECIMAL\r")).match(/[0-9A-F]+ [0-9A-F]+ [0-9A-F]+ -?1 /)?.[0] || 'nothing heard';
  try {
    await c.running(); await sleep(500); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await wait(panels, 'the commander starts'); await type('0 CONSOLE !\r');
    // the touch chip always has an answer: what we put in FINGERS
    await type(': YES -1 ; : CHIP S" LOOK-TAP" FIND @ LATEST @ >R LATEST ! S" LOOK" FIND R> LATEST ! CELLS-OF [\'] YES OVER ! 0 SWAP 4 + ! ; CHIP\r'); await type(' ');
    fingers = parseInt((await type('HEX FINGERS ORIGIN + U. DECIMAL\r')).split('\n')[1], 16); await type(' ');
    for (const turn of ['first', 'second', 'third']) {
      const before = await system(); await type(' ');
      await file('doom.fth');
      await wait(() => colors() > 50 && / ms/.test(screen()), `the ${turn} time it loads`);
      console.log('    ' + (screen().replace(/\n/g, '').match(/gpudoom *(\d+) *ms/) || [])[1], 'ms'); await sleep(500);
      const title = picture();
      await tap(...BUTTON.menu); for (let i = 0; i < 3; i++) await tap(...BUTTON.fire);
      await sleep(800); const now = picture();
      check(now.filter((b, i) => b !== title[i]).length > 30000, 'a game starts');
      if (turn === 'second') { await type('\x03', 1000); check(/\^C/.test(screen()), 'Ctrl-C ends it, too'); }
      else {
        await tap(...BUTTON.menu);
        for (let i = 0; i < 2; i++) {       // the stick down, twice
          const b = Buffer.alloc(8), at = y => { b[0] = 1; b.writeUInt16LE(1079 - y, 1); b.writeUInt16LE(300, 3); p.write(fingers, b); };
          at(500); await sleep(100); at(800); await sleep(100); p.write(fingers, Buffer.alloc(8)); await sleep(100); }
        await tap(...BUTTON.fire); await tap(...BUTTON.fire); await sleep(500);
      }
      check(/Press any key/.test(screen()), 'and is left'); await tap(960, 500);
      await wait(panels, 'the commander is back');
      const after = await system(); check(after === before, 'with the memory it had') || console.log(JSON.stringify([before, after]), screen()); await type(' ');
      if (turn === 'third') break;
      // other programs, and rubbish wherever Doom's memory is
      if (turn === 'first') { await type('INCLUDE tracker.fth\r', 3000); check(/MOD TRACKER/.test(screen()), 'the tracker plays'); await type('\x1b', 1000); await type(' '); await type(' ');
        await type('INCLUDE beer.fth\r', 3000); await type(' ', 1000); await type(' '); await type(' '); }
      await type('HEX : RUBBISH 440000 600000 FOR 5A OVER C! 1+ NEXT DROP 800000 1700000 FOR 5A OVER C! 1+ NEXT DROP ; RUBBISH DECIMAL\r', 4000); await type(' ', 1000);
      await type('S" RUBBISH" FIND DUP @ LATEST ! DP !\r'); await type(' ');
      await wait(panels, 'and after other programs');
    }
    await type('INCLUDE hello.fth\r', 1000); check(!/\?/.test(screen().split('hello.fth').pop()), 'other files still run');
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
