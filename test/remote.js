#!/usr/bin/env node
// Forth over USB while programs run, see forth/remote.fth. After: phone/build.sh fake
const { phone, computer, sleep } = require('./phone.js');
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'remote', what); failed |= !ok; };
(async () => {
  const p = phone('remote', 'build/nc-fake.bin', 'build/nc-fake.rd'), c = computer(p);
  const screen = () => { const v = p.read(0x40081000 + 0x118000, 4000); let s = '';
    for (let i = 0; i < 2000; i++) s += (i % 80 ? '' : '\n') + String.fromCharCode(v[i * 2] > 31 && v[i * 2] < 127 ? v[i * 2] : 32); return s; };
  const line = async (s, ms = 700) => { await c.type(s + "\r"); await sleep(ms); return c.heard().replace(/\r/g, ''); };
  try {
    await c.running(); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await sleep(6000);
    const panels = screen();
    check(/5 .*ok/.test(await line('2 3 + .')), 'answers in the commander');
    check(screen() === panels && /10Quit/.test(panels), 'and leaves its screen alone');
    check(/WHAT \?/i.test(await line('WHAT')) && /7 .*ok/.test(await line('DROP DROP DROP 7 .')), 'survives errors');
    check(/\.\./.test(await line(': TWICE DUP')) && /8 .*ok/.test(await line('+ ; 4 TWICE .')), 'takes a word in two lines');
    check(/FF/.test(await line('HEX FF .')) && /FF/.test(await line('FF .')) && /255/.test(await line('DECIMAL 255 .')), 'keeps the base');
    await line('TYPE-IN WRITE t.fth VARIABLE N NATIVE-ON : STEP N @ 0< IF 5 ELSE 1 THEN N +! ; : GO BEGIN STEP N @ 4000000 > IF 0 N ! THEN INKEY UNTIL ; NATIVE-OFF 0 ECHO ! GO', 1500);
    await line('TYPE-IN'); await line('TYPE-IN INCLUDE t.fth', 1500);
    const n = async () => +(await line('DECIMAL N @ .')).match(/\n(\d+) /)[1];
    const a = await n(), b = await n(); check(a !== b, `looks into a running program: ${a}, ${b}`);
    await line(': STEP2 N @ 0< IF 5 ELSE 0 THEN N +! ;'); check(/ok/.test(await line("' STEP2 ' STEP REPLACE")), 'REPLACE');
    const d = await n(), e = await n(); check(d === e && d > 0, `changes a word while it runs: ${d}, ${e}`);
    check(/59 .*ok/.test(await line(': V 1 BUSY ! 2 BUTTONS ! LOOK-TAP DROP LATER @ 0 LATER ! 0 BUSY ! . ; V')), 'a volume key is a key where no keyboard shows');
    check(/\n0 .*ok/.test(await line(': V 0 BUSY ! 2 BUTTONS ! LOOK-TAP DROP LATER @ 0 LATER ! . ; V')), 'but not in the commander');
    await line('0 CONSOLE !'); const q = c.heard().length; await c.type('x'); await sleep(900);
    check(/Press any key/.test(screen()), 'CONSOLE off: keys go to the program'); await c.type('\x1c'); await sleep(300); await line('TYPE-IN  ', 900);
    check(/10Quit/.test(screen()) && /6 .*ok/.test(await line('1 5 + .')), 'and on again');
    await line('TYPE-IN WRITE a.fth CREATE GOT 20 ALLOT GOT 1+ 8 ACCEPT GOT C! GOT 11 + 8 ACCEPT GOT 10 + C! KEY DROP', 1500);
    await line('TYPE-IN'); await line('TYPE-IN INCLUDE a.fth', 1500); await line('TYPE-IN 3'); await line('TYPE-IN ');
    const got = await line('HEX GOT COUNT TYPE 7C EMIT GOT 10 + COUNT TYPE 7C EMIT'); await line('TYPE-IN  ');
    check(/\n3\|\| ok/.test(got), `TYPE-IN types its text, without the blank before it: ${JSON.stringify(got)}`);
  } catch (e) { console.log(e.stack); failed = 1; } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
