#!/usr/bin/env node
// forth/modem.fth and forth/modemqmi.fth on QEMU, after phone/build.sh fake, with fakemodem.fth as
// storage, registers, loader and modem. The fake modem also asks for what it must not get. This
// proves nothing about the real modem. SAY=1 shows all that is said; or name tests: T-FILES T-GPS
const fs = require('fs'), { phone, computer, sleep } = require('./phone.js');
const { execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'modem', what); failed |= !ok; return ok; };
const ALL = ['T-POWER', 'T-LOADER', 'T-COPY', 'T-FILES', 'T-LOUD', 'T-STUBBORN', 'T-SIGN', 'T-WILD', 'T-GUARDS', 'T-GPS', 'T-CELLS', 'T-SILENT',
  'T-BIG', 'T-MANY', 'T-DRIP', 'T-HANG', 'T-OLD', 'T-LOOK'];
const LATE = ['T-LOOK2', 'T-8DRIP', 'T-8HANG', 'T-8SLOW'], LAST = ['T-8STUCK', 'T-LOST'];    // more emulators, one after the other: each may run 90 s
async function run(tests) {
  fs.copyFileSync('test/fakemodem.fth', 'build/fakemdm.fth');   // 8.3 names
  execFileSync('node', ['tools/ramfat.js', 'build/modem-test.rd', 'build/nc/forth.bin', 'phone/readme.txt',
    'build/fakemdm.fth', 'forth/adsp.fth', 'forth/modem.fth', 'forth/modemqmi.fth']);
  const p = phone('modem', 'build/modem-test.rd.kernel', 'build/modem-test.rd'), c = computer(p);
  const type = async (s, ms = 120000) => { c.heard(); await c.type(s + '\r'); let h = '';
    for (const t = Date.now(); Date.now() - t < ms;) { await sleep(50); h = c.heard(); if (/( ok|\?( line \S+)?)\r?\n/.test(h)) break; }
    h = h.replace(/\r/g, ''); if (process.env.SAY) console.log('> ' + h); return h; };
  // Nobody reads the prompt from the start on: it is off in time all the same, and the log can be had later
  const lost = async () => {
    c.deaf(true); await c.type('HEX T-LOST\r'); await sleep(11000); c.deaf(false); await sleep(1500);
    const a = await type('HEX RESET-AT @ RELEASED @ - >MS 1F40 U< M-STATE @ 0= AND GCC 1680 + @ 1 AND AND .');
    check(/\n?1 +ok/.test(a), 'T-LOST: nobody listens: off in time') || console.log(a);
    check(/its mode at the end: 1/.test(await type('.LOG')), 'T-LOST: the log is there afterwards'); };
  try {
    await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await sleep(4000);
    let s = await type('INCLUDE fakemdm.fth');
    if (!check(/ok\n/.test(s), 'all loads ' + (/ok\n/.test(s) ? '' : s))) throw Error('stop');
    for (const t of tests) {
      if (t === 'T-LOST') { await lost(); continue; }
      s = await type('HEX .S ' + t + ' .S');
      const l = s.split('\n').filter(x => /^(pass|FAIL) |(pass|FAIL) /.test(x));
      for (const x of l) { const m = x.match(/(pass|FAIL) (.*)/); check(m[1] === 'pass', `${t}: ${m[2]}`); }
      if (!check(/ ok\n$/.test(s) && l.length, t + ' ends')) console.log(s);
    }
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); }
}
(async () => { for (const l of process.argv[2] ? [process.argv.slice(2)] : [ALL, LATE, LAST]) await run(l); process.exit(failed); })();
