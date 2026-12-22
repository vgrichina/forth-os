#!/usr/bin/env node
// The PC's games and demos in the phone's commander on QEMU: phone/build.sh fake, then this.
// Each is started, gets a finger, is asked something over USB while it runs, and is left by Esc, orbs by a finger anywhere.
// gamesnc.js [image]   image.bin and image.rd, instead of build/nc-fake
const { phone, computer, sleep, until } = require('./phone.js');
const image = process.argv[2] || 'build/nc-fake', BASE = 0x40081000, FIRE = [1200, 500], STICK = [300, 400], ESC = [1850, 100], WATCHDOG = 0xF9017004;
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'gamesnc', what); failed |= !ok; return ok; };
(async () => {
  const p = phone('gamesnc', image + '.bin', image + '.rd'), c = computer(p);
  const screen = () => p.read(BASE + 0x118000, 4000).filter((_, i) => !(i & 1)).toString('latin1').replace(/(.{80})/g, '$1\n');
  const picture = () => p.read(0x60000000, 3240 * 1680), colors = b => { const s = new Set(); for (let i = 0; i < b.length; i += 303) s.add(b.readUIntBE(i, 3)); return s.size; };
  const type = async (s, ms = 400) => { await c.type(s); await sleep(ms); return c.heard(); };
  let fingers;
  const tap = async ([x, y], ms = 150) => { const b = Buffer.from([1, 0, 0, 0, 0, 1, 1, 1]); b.writeUInt16LE(1079 - y, 1); b.writeUInt16LE(x, 3);
    p.write(fingers, b); await sleep(ms); p.write(fingers, Buffer.alloc(8)); await sleep(250); };
  const system = async () => { const s = await type('HERE . LATEST @ . SP@ S0 = .\r'); await type(' '); return (s.match(/\d+ \d+ -1 /) || ['nothing heard'])[0]; };
  try {
    await c.running(); await sleep(500); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    check(await until(() => /10Quit/.test(screen()), 20000), 'the commander starts'); await type('0 CONSOLE !\r');
    // as in doomnc.js: the touch chip always has an answer, what we put in FINGERS
    await type(': YES -1 ; : CHIP S" LOOK-TAP" FIND @ LATEST @ >R LATEST ! S" LOOK" FIND R> LATEST ! CELLS-OF [\'] YES OVER ! 0 SWAP 4 + ! ; CHIP\r'); await type(' ');
    fingers = +(await type('FINGERS ORIGIN + 1073741824 - .\r')).split('\n')[1].trim().split(' ')[0] + 0x40000000; await type(' ');
    // the timer too: without it nothing pets the watchdog while a program computes
    await type("HEX 401 1FE000 ! 600000 1FE004 ! DSB 8000000 PHYS ' GICD 4 + ! 8010000 PHYS ' GICC 4 + ! 1B ' VTIMER 4 + ! INTERRUPTS DECIMAL\r"); await type(' ');
    let pet = Date.now(), longest = 0;
    setInterval(() => { if (p.get(WATCHDOG)) { p.put(WATCHDOG, 0); pet = Date.now(); } longest = Math.max(longest, Date.now() - pet); }, 2).unref();
    const before = await system();
    for (const [file, least, first] of [['games/cogward', 40, FIRE], ['games/asteroid', 3, FIRE], ['games/embers', 8, FIRE], ['teapot', 40], ['mandel', 20], ['paint', 12], ['orbs', 200]]) {
      // a typed INCLUDE keeps the words; the panels forget them, and so do we
      await type(': MARK ;\r'); await type(' '); longest = 0; await c.type(`INCLUDE ${file}.fth\r`); await sleep(3500);
      if (first) { await tap(first); await sleep(700); }
      const a = picture(), n = colors(a); check(n >= least, `${file}: a picture, ${n} colours`);
      await c.type('\x1c'); await sleep(100);
      check(/\b42 +ok/.test(await type('6 7 * .\r')), 'Forth answers over USB meanwhile'); await type('0 CONSOLE !\r');
      if (file !== 'orbs') { await tap(STICK, 50); const b = Buffer.from([1, 0, 0, 0, 0, 1, 1, 1]); for (const y of [400, 700]) { b.writeUInt16LE(1079 - y, 1); b.writeUInt16LE(400, 3); p.write(fingers, b); await sleep(200); } p.write(fingers, Buffer.alloc(8));
        await sleep(1200); check(!a.equals(picture()), 'and the finger does something'); }
      check(longest < 800, `the watchdog never waits longer than ${longest} ms (it bites after 8 s, the phone is up to 10 times slower)`);
      if (file === 'orbs') await tap(STICK); else await tap(ESC); await sleep(500); if (file === 'paint') await tap(ESC);        // it asks about the picture
      check(await until(() => /Press any key/.test(screen()), 5000), 'Esc leaves it') || console.log(screen());
      await type(' '); await type('S" MARK" FIND DUP @ LATEST ! DP ! -1 SEEN !\r'); await type(' '); const after = await system(); check(after === before, 'with the memory it had') || console.log(before, after);
    }
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
