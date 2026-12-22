#!/usr/bin/env node
// Reinstall the ARM timer after the commander's dictionary has moved. Build with phone/build.sh fake.
const { phone, computer, sleep, until } = require('./phone.js');
(async () => {
  const p = phone('interrupts', 'build/nc-fake.bin', 'build/nc-fake.rd'), c = computer(p);
  const screen = () => p.read(0x40081000 + 0x118000, 4000).filter((_, i) => !(i & 1)).toString('latin1');
  let failed = 0;
  const check = (ok, what, got = '') => { console.log(ok ? 'ok  ' : 'FAIL', 'interrupts', what, got); failed |= !ok; };
  const say = async s => {
    await c.type(s + '\r');
    await until(() => / ok\r?\n|Stack overflow|CPU fault| \?/.test(c.heard()), 8000); await sleep(100);
    return c.heard().replace(/\r/g, '').split('\n').slice(1).join('\n').trim();
  };
  try {
    await c.running(); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    if (!await until(() => /10Quit/.test(screen()), 30000)) throw Error('commander did not start');
    check(await say("HEX 401 1FE000 ! 600000 1FE004 ! DSB 8000000 PHYS ' GICD 4 + ! 8010000 PHYS ' GICC 4 + ! 1B ' VTIMER 4 + !") === 'ok', 'emulator timer setup');
    console.log('     HERE, TIMER, OOPS:', await say("HERE U. ' TIMER U. ' OOPS U."));
    const result = await say('HERE INTERRUPTS HERE = .');
    check(result === '-1  ok', 'reinstall at the prompt without moving the dictionary', result);
    if (failed) console.log('     fault address:', await say('BAD 4 + @ PHYS U.'));
    else check(await say('DECIMAL 0 STALE ! 250 MS STALE @ 0 > .') === '-1  ok', 'timer calls TICK');
    check(p.get(0xFC4AB000) === 1, 'no restart');
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
