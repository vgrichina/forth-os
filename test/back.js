// node test/back.js: after phone/build.sh fake. From the prompt a tap leads back to the commander, and the drivers on the disk load.
const { phone, computer, sleep } = require('./phone.js');
(async () => {
  process.chdir(__dirname + '/..'); const p = phone('back', 'build/nc-fake.bin', 'build/nc-fake.rd'), c = computer(p); let bad = 0, fingers;
  const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', what); if (!ok) bad++; return ok; };
  const screen = () => { const v = p.read(0x40000000 + 0x81000 + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += String.fromCharCode(v[i * 2]) + (i % 80 === 79 ? '\n' : ''); return s; };
  const say = async (s, ms = 900) => { c.heard(); await c.type(s + '\r'); await sleep(ms); return c.heard(); };
  const until = async (f, ms) => { for (const t = Date.now(); Date.now() - t < ms;) { if (f()) return true; await sleep(100); } return false; };
  const panels = () => /10Quit/.test(screen());
  const tap = async (x, y) => { const b = Buffer.from([1, 0, 0, 0, 0, 0, 0]); b.writeUInt16LE(1079 - y, 1); b.writeUInt16LE(x, 3); p.write(fingers, b); await sleep(250); p.write(fingers, Buffer.from([0])); await sleep(250); };
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    check(await until(panels, 15000), 'the commander starts'); await sleep(500);
    await say(': YES -1 ; : CHIP S" LOOK-TAP" FIND @ LATEST @ >R LATEST ! S" LOOK" FIND R> LATEST ! CELLS-OF [\'] YES OVER ! 0 SWAP 4 + ! ; CHIP');
    fingers = parseInt((await say('HEX FINGERS ORIGIN + U. DECIMAL')).split('\n')[1], 16);
    for (const how of ['F10', 'Ctrl-C']) {
      if (how === 'F10') await say('0 CONSOLE !'), await c.type('\x0f'); else await c.type('\x03');
      check(await until(() => /Tap here for the commander/.test(screen()) && !panels(), 4000), how + ' leads to the prompt') || console.log(screen());
      await say('1 CONSOLE !'); await tap(900, 500);
      check(await until(panels, 6000), 'a tap leads back') || console.log(screen());
    }
    check(/ 5 +ok|\n5 +ok/.test(await say('2 3 + .')), 'Forth over USB');
    for (const f of ['light', 'nfc', 'camera', 'nap', 'heat cores smp'])  {
      let s = ''; for (const x of f.split(' ')) s += await say(`NATIVE-ON INCLUDE /sys/${x}.fth`, 2500);
      check(!/\?|fault|THROW/i.test(s.replace(/INCLUDE \S+/g, '')) && s.includes('ok'), f + ' load') || console.log(JSON.stringify(s)); }
    check(/\n0 0 0 0 0 0 0 0 +ok/.test(await say('.S')), 'nothing is left on the stack');
  } catch (e) { check(false, e.message); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(bad ? 1 : 0);
})();
