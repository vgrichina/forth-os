// node test/hardware.js: after phone/build.sh fake. The hardware page: its buttons run, fail without harm, and it ends.
const { phone, computer, sleep } = require('./phone.js');
(async () => {
  process.chdir(__dirname + '/..'); const p = phone('hardware', 'build/nc-fake.bin', 'build/nc-fake.rd'), c = computer(p); let bad = 0, fingers;
  const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', what); if (!ok) { bad++; console.log(screen()); } return ok; };
  const screen = () => { const v = p.read(0x40000000 + 0x81000 + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += String.fromCharCode(v[i * 2]) + (i % 80 === 79 ? '\n' : ''); return s; };
  const line = n => screen().split('\n').slice(2 + 2 * n, 4 + 2 * n).join(' ');
  const say = async (s, ms = 900) => { c.heard(); await c.type(s + '\r'); await sleep(ms); return c.heard(); };
  const until = async (f, ms) => { for (const t = Date.now(); Date.now() - t < ms;) { if (f()) return true; await sleep(100); } return false; };
  const tap = async (x, y) => { const b = Buffer.from([1, 0, 0, 0, 0, 0, 0]); b.writeUInt16LE(1079 - y, 1); b.writeUInt16LE(x, 3); p.write(fingers, b); await sleep(250); p.write(fingers, Buffer.from([0])); await sleep(250); };
  const press = async (n, which) => { await tap((56 + 12 * which + 5) * 24, (2 + 2 * n) * 43 + 30); await until(() => !/working/.test(screen()), 8000); await sleep(300); return line(n); };
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await until(() => /10Quit/.test(screen()), 15000); await sleep(500);
    await say(': YES -1 ; : CHIP S" LOOK-TAP" FIND @ LATEST @ >R LATEST ! S" LOOK" FIND R> LATEST ! CELLS-OF [\'] YES OVER ! 0 SWAP 4 + ! ; CHIP');
    fingers = parseInt((await say('HEX FINGERS ORIGIN + U. DECIMAL')).split('\n')[1], 16);
    await say('TYPE-IN INCLUDE /hardware.fth', 1500);
    check(/HARDWARE/.test(screen()) && /LIVE/.test(line(10)) && /LEAVE/.test(screen()), 'the page is there');
    const here = (await say('HERE . LATEST @ . .S')).split('\n')[1];
    check(/it works/.test(await press(4, 0)), 'the tune plays (made-up sound)');
    check(/failed/.test(await press(2, 0)), 'a chip that is not there turns its line red: ' + line(2).slice(80, 130).trim());
    await press(5, 0); await press(7, 0);
    check(/failed/.test(line(5)) && /failed/.test(line(7)), 'storage and NFC, too');
    check((await say('HERE . LATEST @ . .S')).split('\n')[1] === here, 'the drivers are forgotten again');
    await press(8, 1); check(/lists devices/.test(line(8)), 'where no button is nothing happens');
    await tap(1780, 40); await sleep(500); await tap(900, 500); await sleep(800);
    check(/10Quit/.test(screen()), 'LEAVE leads back to the commander');
  } catch (e) { check(false, e.message); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(bad ? 1 : 0);
})();
