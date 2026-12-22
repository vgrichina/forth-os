#!/usr/bin/env node
// The watchdog, which bites after 8 s without a PET (watchdog.fth): QEMU at about the phone's speed, as slow.js.
// 1. Loading the browser's house is one long run of the main program without a FRAME: each file and each word say ALIVE,
//    so the longest time without a PET stays short. Before, it was more than 8 s and the phone ended in the bootloader.
// 2. A true hang still gets no PET, and 7 s on TICK leaves a note in the place of ramoops with the word that hangs;
//    so does BYE at the 8th fault without a KEY, which restarts the phone without a word too.
//   test/dog.js [image]      phone/build.sh fake first; image.bin and image.rd, instead of build/nc-fake
const cp = require('child_process'), spawn = cp.spawn; process.env.TCG = 1;
cp.spawn = (c, a, o) => spawn(c, ['-smp', '4', '-icount', 'shift=1,sleep=on', ...a], { ...o, timeout: 3600000 });
const image = process.argv[2] || 'build/nc-fake';
const { phone, computer, sleep, until } = require('./phone.js');
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'dog', what); failed |= !ok; return ok; };
(async () => {
  const p = phone('dog', image + '.bin', image + '.rd'), c = computer(p);
  const screen = () => p.read(0x40081000 + 0x118000, 4000).filter((_, i) => !(i & 1)).toString('latin1').replace(/(.{80})/g, '$1\n');
  const say = async s => { await c.type(s + '\r'); await until(() => / ok\r?\n| \?\r?\n/.test(c.heard()), 120000); await sleep(30); return c.heard().split('\n').slice(1).join(' '); };
  const does = async s => { const r = await say(s); if (!/^\s*ok\s*$/.test(r)) throw Error(s + ' => ' + r); };
  const num = async s => +(await say(`DECIMAL ${s} .`)).match(/-?\d+/)[0];
  const panels = () => /10Quit/.test(screen()), key = () => /Press any key/.test(screen());
  try {
    await until(() => c.running(), 60000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    if (!check(await until(panels, 150000), 'the commander starts')) return;
    await sleep(1500);
    await does("HEX 401 1FE000 ! 600000 1FE004 ! DSB 8000000 PHYS ' GICD 4 + ! 8010000 PHYS ' GICC 4 + ! 1B ' VTIMER 4 + ! INTERRUPTS");
    // PET as it is, and the longest time between two; an image from before has no PETTED
    if (!await num('S" PETTED" FIND 0= 0=')) await does('VARIABLE PETTED'); await does('HEX');
    await does("VARIABLE BIG VARIABLE PREV : PET2 TICKS PREV @ - BIG @ MAX BIG ! TICKS PREV ! 1 F9017004 PHYS ! TICKS PETTED ! ;");
    const raw = await num('S" PET!" FIND 0= 0=') ? 'PET!' : 'PET';   // PET! is the dog's own; PET of TICK is none any more
    await does(`HEX TICKS PREV ! ' PET2 ' ${raw} REPLACE`);
    const hz = await num('HZ'), big = async () => (await num('BIG @')) / hz;
    await does('0 BIG !'); await sleep(3000);
    check(await big() < 1, `the commander alone: ${(await big()).toFixed(2)} s at most without a PET`);
    await does('0 BIG ! TICKS PREV !');
    await say('TYPE-IN INCLUDE /sys/browse.fth');
    const loaded = await until(() => /session/.test(screen()) && key(), 1800000);
    const gap = await big();
    check(loaded && gap < 7, `the browser's house loads with ${gap.toFixed(2)} s at most without a PET (the dog bites at 8)`);
    await say('TYPE-IN  '); await sleep(2000); const at = 0x40000000 + 0x1FF00000, notes = await num('S" BITE-AT" FIND 0= 0=');
    // 12 s of MS waits, no PAUSE: as Wi-Fi when it starts. MS ends, so it counts
    await does("DECIMAL : SLEEPY 0 BIG ! TICKS PREV ! 12 FOR 1000 MS NEXT ;");
    await c.type("TYPE-IN  SLEEPY\r"); await sleep(1000);
    await say("1 DROP");   // the REPL answers in the program's EVENT: after SLEEPY
    check(await big() < 1 && p.get(at) !== 0x45544942, `12 s in MS: ${(await big()).toFixed(2)} s at most without a PET`);
    // 12 s of output that the computer reads, no PAUSE: as a file that get.js takes
    await does("DECIMAL : TALKY 0 BIG ! TICKS PREV ! TICKS BEGIN 42 EMIT DUP TICKS SWAP - HZ 12 * U< 0= UNTIL DROP ;");
    await c.type("TYPE-IN  TALKY\r"); await sleep(1000);
    await say("1 DROP");
    check(await big() < 1 && p.get(at) !== 0x45544942, `12 s of output to the computer: ${(await big()).toFixed(2)} s at most without a PET`);
    // busy for 12 s, with PAUSE as the browser's BREATH, while lines come over USB: the phone's resets. 256 events unread and TICK
    // polled no more, so it fed the dog no more either
    await does('DECIMAL : WORK 0 BIG ! TICKS PREV ! TICKS BEGIN PAUSE DUP TICKS SWAP - HZ 12 * U< 0= UNTIL DROP ;');
    await c.type('TYPE-IN  WORK\r'); await sleep(1000);
    const lines = (async () => { for (let i = 0; i < 8; i++) await c.type(': X' + i + ' ' + '1 DROP '.repeat(7) + ';\r'); })();   // a full ring: the host waits
    for (const end = Date.now() + 300000; Date.now() < end && !(await Promise.race([lines.then(() => 1, () => 1), sleep(500).then(() => 0)]));) ;
    await until(() => / ok\r?\n/.test(c.heard()), 300000); await sleep(3000);
    check(await big() < 1 && p.get(at) !== 0x45544942, `busy 12 s while 400 letters come over USB: ${(await big()).toFixed(2)} s at most without a PET`);
    if (!notes) throw Error('no notes in this image');
    // BYE at the 8th fault leaves a note too, with the fault; the next boot shows it and takes it away
    await does('HEX 0 BITE-AT ! 8 FAULTS ! NOTE-BYE 0 FAULTS !');
    check(p.get(at) === 0x45544942 && p.get(at + 0x14) === 2, 'BYE after 8 faults leaves a note');
    const shown = await say('BITTEN');
    check(/BYE after 8 faults/.test(shown) && p.get(at) === 0, 'the next boot shows it and takes it away: ' + shown.replace(/\s+/g, ' ').slice(0, 120));
    // a hang in the main program: no PET reaches the dog, and TICK notes it before the bite
    await does(': STUCK BEGIN AGAIN ;'); const cellAt = async n => parseInt((await say(`HEX ${n} ORIGIN + U.`)).trim(), 16), petted = await cellAt('PETTED'), noteds = await cellAt('NOTED');
    await c.type('TYPE-IN  STUCK\r');   // the first letter may wake the commander only
    const noted = await until(() => p.get(at) === 0x45544942, 120000);
    const note = p.read(at, 0x200), places = note.readUInt32LE(16), secs = note.readUInt32LE(4) / hz;
    const names = Array.from({ length: places }, (_, i) => note.toString('latin1', 0x3D + i * 0x24, 0x3D + i * 0x24 + note[0x3C + i * 0x24]));
    check(noted && note.readUInt32LE(0x14) === 0 && secs >= 7 && secs < 8 && names.includes('STUCK'),
      `a hang leaves a note after ${secs.toFixed(2)} s without a PET, in ${names.join(' ')}` + (noted ? '' : ` (PETTED ${p.get(petted).toString(16)}, NOTED ${p.get(noteds)}) ${screen().split('\n').filter(l => l.trim()).slice(-3).join(' | ')}`));
  } catch (e) { check(false, e.message); }
  finally { c.stop(); await sleep(50); p.stop(); process.exitCode = failed; }
})();
