#!/usr/bin/env node
// The commander's programs at about the phone's speed: phone/build.sh fake, then this. QEMU runs one core's
// instructions after another and counts 2 ns for each, so all times here are of that clock, not the Mac's.
// Looks for the longest time without a PET of the watchdog, which bites after 8 s, and whether short taps count.
// slow.js [image [program...]]   image.bin and image.rd, instead of build/nc-fake
// SLOW_WALL_MS overrides the wall time after a program starts (ray: 15 min, others: 50 min).
// No PET progress for 2 min ends the wait too.
const cp = require('child_process'), spawn = cp.spawn; process.env.TCG = 1;
cp.spawn = (c, a, o) => spawn(c, ['-smp', '4', '-icount', 'shift=1,sleep=on', ...a], { ...o, timeout: 10800000 });
const image = process.argv[2] || 'build/nc-fake', only = process.argv.slice(3);
const WALL_LIMIT = process.env.SLOW_WALL_MS === undefined ? undefined : Number(process.env.SLOW_WALL_MS), STALL_LIMIT = 120000;
if (WALL_LIMIT !== undefined && (!Number.isFinite(WALL_LIMIT) || WALL_LIMIT <= 0)) throw Error('SLOW_WALL_MS must be a positive finite number');
const { phone, computer, sleep, until } = require('./phone.js');
const FIRE = [1200, 500], STICK = [300, 400], MIDDLE = [900, 540], ESC = [1850, 100], LIMIT = 2000;
// a tap: where, for how many ms, how many ms after the one before; the last one leaves
// first alone, then with cores 1 to 3 awake, which makes QEMU slow
const PROGRAMS = [['orbs', [STICK, 60, 4000]], ['orbs', [STICK, 60, 6550]], ['orbs', [MIDDLE, 60, 8200]], ['orbs', [FIRE, 60, 5333]],
  ['teapot', [STICK, 300, 4000], [ESC, 150, 2000]], ['mandel', [STICK, 300, 5000], [ESC, 150, 4000]],
  ['paint', [FIRE, 300, 4000], [ESC, 150, 1500], [ESC, 150, 1500]],
  ...['cogward', 'asteroid', 'embers'].map(g => ['games/' + g, [FIRE, 200, 5000], [STICK, 300, 1500], [ESC, 150, 2000]]),
  ['new/cores', [MIDDLE, 150, 14000]], ['new/ray', [[900, 1070], 400, 9000]], ['orbs', [STICK, 60, 4000]]];
let failed = 0, alone = '?';
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'slow', what); failed |= !ok; return ok; };
(async () => {
  const p = phone('slow', image + '.bin', image + '.rd'), c = computer(p);
  const screen = () => p.read(0x40081000 + 0x118000, 4000).filter((_, i) => !(i & 1)).toString('latin1').replace(/(.{80})/g, '$1\n');
  const say = async s => { await c.type(s + '\r'); await until(() => / ok\r?\n| \?\r?\n/.test(c.heard()), 60000); await sleep(30); return c.heard().split('\n').slice(1).join(' '); };
  const does = async s => { const r = await say(s); if (!/^\s*ok\s*$/.test(r)) throw Error(s + ' => ' + r); };
  const num = async s => +(await say(`DECIMAL ${s} .`)).match(/-?\d+/)[0];
  const panels = () => /10Quit/.test(screen()), key = () => /Press any key/.test(screen());
  try {
    await until(() => c.running(), 60000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    if (!check(await until(panels, 150000), 'the commander starts')) { process.exitCode = failed; return; } await sleep(1500);
    await does("HEX 401 1FE000 ! 600000 1FE004 ! DSB 8000000 PHYS ' GICD 4 + ! 8010000 PHYS ' GICC 4 + ! 1B ' VTIMER 4 + ! INTERRUPTS");
    // the touch chip answers in 3 ms, with a finger as PLAN says: 3 times when, how long, x, y
    await does('CREATE PLAN 30 ALLOT VARIABLE SEEN# VARIABLE T0 PLAN 30 ERASE : GO TICKS T0 ! 0 SEEN# ! 3 FOR T0 @ R@ 1- 10 * PLAN + +! NEXT ;');
    await does(': HIT 0 3 FOR R@ 1- 10 * PLAN + TICKS OVER @ - OVER 4 + @ U< IF OR ELSE DROP THEN NEXT ;');
    await does('VARIABLE SAW VARIABLE GAP VARIABLE GAPAT : GAPS BUSY @ TICKS T0 @ - HZ U< 0= AND IF TICKS SAW @ - DUP GAP @ U< IF DROP ELSE GAP ! TICKS T0 @ - GAPAT ! THEN THEN TICKS SAW ! ;');
    await does(': YES GAPS HIT DUP 0= 0= 1 AND FINGERS C! ?DUP IF 1 SEEN# +! 8 + DUP @ FINGERS 1+ W! 4 + @ FINGERS 3 + W! THEN 3 MS -1 ;');
    await does(': CHIP S" LOOK-TAP" FIND @ LATEST @ >R LATEST ! S" LOOK" FIND R> LATEST ! CELLS-OF [\'] YES OVER ! 0 SWAP 4 + ! ; CHIP');
    // as in hardware.js and cores.js: QEMU starts the other cores, and they are cool
    await does("CODE CPU-ON B84046E1 2A1603E2 D2800003 52800060 72B88000 D4000002 2A0003F6 ; : PSCI-ON CPU-ON 0= ; ' PSCI-ON STARTER !");
    await does(": COOL 0 ; ' COOL ' HOT? REPLACE VARIABLE PREV VARIABLE BIG");
    // BUTTON of glass.fth, with a look at the clock
    await does(": BUTTON2 PET TICKS PREV @ - BIG @ MAX BIG ! TICKS PREV ! FRAME 810 PMIC@ DROP C208 PMIC@ DROP 0 BUTTONS ! 1 STAY ! ;");
    await does("TICKS PREV ! ' BUTTON2 ' BUTTON REPLACE");
    // from here we only look at the memory while a program runs: a typed line would keep it from the finger
    const at = async name => parseInt((await say(`HEX ${name} ORIGIN + U.`)).trim(), 16), cell = {}, hz = await num('HZ');
    for (const n of ['T0', 'PREV', 'BIG', 'SEEN#', 'GAP', 'GAPAT']) cell[n] = await at(n);
    const now = () => ((p.get(cell.PREV) - p.get(cell.T0)) | 0) / hz * 1000;
    for (const [file, ...taps] of PROGRAMS) if (!only.length || only.includes(file)) {
      // a typed INCLUDE keeps a program's words, and paint's TICKS would hide ours; the panels forget them, and so do we
      await does(': MARK ;'); await does('HEX PLAN 30 ERASE 0 BIG ! 0 GAP ! DECIMAL'); let end = 0;
      for (const [i, [[x, y], ms, wait]] of taps.entries())
        await does(`HZ 1000 / DUP ${end += wait} * PLAN ${i * 16} + SWAP OVER ! SWAP ${ms} * OVER 4 + ! ${1079 - y} OVER 8 + ! ${x} SWAP 12 + !`);
      await say(`GO TYPE-IN INCLUDE ${file}.fth`);
      if (!check(await until(() => !panels() && !key(), 300000), file + ' starts')) break; const last = taps[taps.length - 1];
      // a program that computes answers late; more than 3 s after the last tap is too late
      const started = Date.now(); let nextReport = started + 15000, lastProgress = started, previous = now(), stalled = false;
      await until(async () => {
        await sleep(100); alone = (/1 : (\d+) ms/.exec(screen()) || [, alone])[1];
        const wall = Date.now(), reached = now();
        if (reached > previous) { previous = reached; lastProgress = wall; }
        if (wall >= nextReport) {
          console.log(`     ${file}: ${Math.round(reached)} of ${end + 3000} ms in ${Math.round((wall - started) / 1000)} real s, seen ${p.get(cell['SEEN#'])} times`);
          nextReport = wall + 15000;
        }
        stalled = wall - lastProgress >= STALL_LIMIT;
        return key() || panels() || reached > end + 3000 || stalled;
      }, WALL_LIMIT ?? (file === 'new/ray' ? 900000 : 3000000)); const left = key() || panels(), reached = Math.round(now());
      if (left && reached < end) { check(false, `${file}: left after ${reached} ms, before the tap`); console.log(screen()); }
      const big = Math.round(p.get(cell.BIG) / hz * 1000), seen = p.get(cell['SEEN#']);
      if (file === 'new/cores') console.log('     new/cores by one core:', alone, 'ms; 2000 on the phone');
      // a busy Mac may not get as far as the tap: that says nothing about the program
      if (!left && reached < end + 3000) { check(false, `${file}: NOT TESTED, only ${reached} of ${end + 3000} ms done in ${Math.round((Date.now() - started) / 1000)} real s (${stalled ? 'no PET progress for 120 s' : 'wall time limit'})`); break; }
      else if (seen === 0) { check(false, `${file}: the finger was never looked at, in ${reached} ms`); console.log(screen()); }
      else check(left, `${file}: a tap of ${last[1]} ms at ${last[0]} leaves it, after ${end} ms; seen ${seen} times; left at ${reached} ms; longest without a look ${Math.round(p.get(cell.GAP) / hz * 1000)} ms, at ${Math.round(p.get(cell.GAPAT) / hz * 1000)}`);
      check(big < LIMIT, `${file}: at most ${big} ms between two PETs`);
      for (let i = 0; i < 4 && !panels(); i++) { await does(`HEX ${key() ? 320 : '31B'} IN> @ FF AND 4 * EVENTS + ! 1 IN> +!`); await until(() => panels() || key(), 8000); await sleep(1000); }
      if (!check(panels(), 'back to the panels')) { console.log(screen()); break; }
      await does('S" MARK" FIND DUP @ LATEST ! DP ! -1 SEEN !');
    }
    check(p.get(0xFC4AB000) === 1, 'no restart');
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
