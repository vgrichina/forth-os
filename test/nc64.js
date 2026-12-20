#!/usr/bin/env node
// The phone's commander on QEMU: phone/build.sh fake, then nc64.js name step ...
// A step is text to type, in JSON's way ('INCLUDE hello.fth\r'), a number of ms to wait, or PIC,
// which writes build/nc-<name><n>.ppm. Without steps it does a short test of its own.
const fs = require('fs'), { phone, computer, sleep } = require('./phone.js');
const [name = 'test', ...steps] = process.argv.slice(2);
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'nc64', what); failed |= !ok; };
(async () => {
  const p = phone('nc-' + name, 'build/nc-fake.bin', 'build/nc-fake.rd'), c = computer(p);
  const screen = () => { const v = p.read(0x40081000 + 0x118000, 4000); let s = '';
    for (let i = 0; i < 2000; i++) s += (i % 80 ? '' : '\n') + String.fromCharCode(v[i * 2] > 31 && v[i * 2] < 127 ? v[i * 2] : 32); return s; };
  const type = async s => { const n = c.heard().length; await c.type(s); await sleep(1500); return c.heard().slice(n).replace(/\r/g, ''); };
  let pics = 0;
  try {
    await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await sleep(6000); await type("0 CONSOLE !\r");
    if (steps.length) for (const s of steps) {
      if (s === 'PIC') { const b = p.read(0x60000000, 1080 * 3 * 1920), o = Buffer.alloc(b.length);
        for (let y = 0, k = 0; y < 1080; y++) for (let x = 0; x < 1920; x++) { const i = (x * 1080 + 1079 - y) * 3; o[k++] = b[i + 2]; o[k++] = b[i + 1]; o[k++] = b[i]; }
        fs.writeFileSync(`build/nc-${name}${++pics}.ppm`, Buffer.concat([Buffer.from('P6 1920 1080 255\n'), o])); }
      else if (/^\d+$/.test(s)) await sleep(+s);
      else console.log(`[${s}]`, (await type(JSON.parse(`"${s}"`))).slice(-600));
    } else {
      check(/tracker\.fth/.test(screen()) && /10Quit/.test(screen()), 'the commander shows the disk');
      await type('WRITE a.txt hi there\r'); await type(' ');
      check(/a\.txt/.test(screen()), 'WRITE makes a file');
      await type('HEX 2 3 + . SP@ S0 = .\r'); check(/5 -1/.test(screen()), 'Forth below the panels'); await type(' ');
      await type('INCLUDE tracker.fth\r'); await sleep(5000);
      check(/MOD TRACKER/.test(screen()) && /SONG/.test(screen()), 'the tracker plays'); await type('\x1b'); await type(' ');
      check(/10Quit/.test(screen()), 'and ends');
    }
  } catch (e) { console.log(e.stack); failed = 1; } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
