// node test/quakenc.js: Quake from the commander, opened as a finger does it, twice, and again after the other programs. The disk is that
// of phone/build.sh fake, but built in build/quake/nc with test/quakesoft.fth behind quake/math.fth,
// as QEMU has no such GPU. Pictures go to build/quake/res.
const fs = require('fs'), { execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const Q = require('./quakebox.js'), T = require('./phone.js'), { check, until, sleep } = Q;
const root = process.cwd(), D = 'build/quake/nc/';
function build(soft) {
  fs.rmSync(D, { recursive: true, force: true }); fs.mkdirSync(D + 'build/quake', { recursive: true });
  for (const d of ['forth', 'tools', 'disk', 'demos', 'doom', 'test', 'phone', 'quake']) fs.cpSync(d, D + d, { recursive: true });
  for (const f of ['bootvm64', 'doom1.wad', 'quake/pak0.pak']) if (fs.existsSync('build/' + f)) fs.symlinkSync(`${root}/build/${f}`, D + 'build/' + f);
  if (soft) fs.appendFileSync(D + 'quake/math.fth', '\n: ROW-BYTES STRIDE @ ;  : PANEL-ROW ROW-BYTES * FB @ + ;\n' + fs.readFileSync('test/quakesoft.fth', 'latin1'));
  execFileSync('sh', [D + 'phone/build.sh', 'fake'], { stdio: 'inherit' });
}
const session = async after => {            // phone.js gives an emulator 90 seconds, so there are two
  const p = T.phone('quakenc', D + 'build/nc-fake.bin', D + 'build/nc-fake.rd'), c = T.computer(p);
  const at = 0x40081000, text = () => { const v = p.read(at + 0x118000, 4000); let s = '';
    for (let i = 0; i < 2000; i++) s += (i % 80 ? '' : '\n') + String.fromCharCode(v[i * 2] > 31 && v[i * 2] < 127 ? v[i * 2] : 32); return s; };
  const shot = n => { const b = p.read(0x60000000, 1080 * 3 * 1920), o = Buffer.alloc(960 * 540 * 3);
    for (let y = 0, k = 0; y < 540; y++) for (let x = 0; x < 960; x++) { const i = (x * 2 * 1080 + 1079 - y * 2) * 3; o[k++] = b[i + 2]; o[k++] = b[i + 1]; o[k++] = b[i]; }
    Q.png(`build/quake/res/nc-${n}.png`, 960, 540, o); };
  const type = async s => { await c.type(s); await sleep(700); };
  const line = async s => { const n = c.heard().length; await type(s + '\r'); await sleep(800); const r = c.heard().slice(n); await type(' '); return r.replace(/\r/g, ''); };
  const panels = () => /quake\.fth/.test(text()) && /10Quit/.test(text());
  // a finger, in pixels from the left and the top as the phone is held; FINGERS of touch.fth is written from here
  let fingers;
  const finger = (x, y) => { const d = Buffer.alloc(8); if (x !== undefined) { d[0] = 1; d.writeUInt16LE(1079 - y, 1); d.writeUInt16LE(x, 3); } p.write(fingers, d); };
  const tap = async (x, y, ms = 250) => { finger(x, y); await sleep(ms); finger(); await sleep(300); };
  const choose = n => tap(400, (0x3C + 0x1C * n + 8) * 4.5, 700);     // a line of Quake's menu
  // tap a file in the panels: the first tap chooses it, the second opens it
  const open = async f => { const t = text().split('\n').slice(1), row = t.findIndex(l => l.slice(0, 40).includes(f)), col = t[row].indexOf(f);
    for (let i = 0; i < 2 && panels(); i++) { await tap((col + 2) * 24, row * 43 + 20); await sleep(400); } };
  const back = async what => { check(await until(() => /Press any key/.test(text()), 5000), `quakenc: ${what} ends`) || console.log(text()); await sleep(300); await tap(900, 500); await sleep(700);
    check(panels() && /tracker\.fth/.test(text()), `quakenc: the panels are there again after ${what}`) || console.log(text()); };
  const STATE = 'HEX DP @ LATEST @ U. U. BUF U. NATIVE-ON NATIVE-OFF TAPS @ U. DECIMAL';
  const quake = async (name, leave) => {
    const n = c.heard().length, heard = () => c.heard().slice(n).replace(/\r/g, '');
    await open('quake.fth'); shot(name + '-load');
    if (!check(await until(() => /Level loaded in \d+ ms/.test(heard()), 40000), `quakenc: ${name}: loaded, ${(heard().match(/menu (\d+ ms)/) || [])[1]}, ${(heard().match(/Level loaded in \d+ ms/) || [])[0]}`)) { console.log(text()); throw Error('no game'); }
    await sleep(1000); shot(name + '-menu');
    await choose(1); await sleep(1200); for (let i = 0; i < 3; i++) await tap(1850, 500, 600);     // a new game; fire
    shot(name + '-play'); if (leave === 'break') await c.type('\x03'); else { await tap(1850, 60, 700); shot(name + '-quit'); await choose(5); }
    await back(name);
    const { same, signed } = Q.pakCheck(p.read(pakAt, Q.PAK_SIZE)); check(same && signed > 0, `quakenc: the PAK on the disk is whole, ${signed} sounds made ready`);
  };
  const answer = s => s.trim().split('\n').pop();
  let pakAt;
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await sleep(1000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    check(await until(panels, 15000), 'quakenc: the commander shows quake.fth'); await line('0 CONSOLE !');
    pakAt = 0x70000000 + p.read(0x70000000, 48 << 20).indexOf(fs.readFileSync('build/quake/pak0.pak').subarray(0, 4096));
    // nc.fth has a LOOK of its own
    await line(': NO-CHIP -1 ;'); await line(': OLD-LOOK LATEST @ >R S" DISK-AT" FIND @ LATEST ! -1 SEEN ! S" LOOK" FIND 4 + @ R> LATEST ! -1 SEEN ! ;');
    fingers = parseInt((await line("' NO-CHIP OLD-LOOK SWAP OVER ! 0 SWAP 4 + ! HEX FINGERS ORIGIN + U. DECIMAL")).match(/\n([0-9A-F]+) /)[1], 16);
    if (after === 'gpu') {                   // the real forth/gpu.fth: all loads, but there is no GPU
      await open('quake.fth'); await back('Quake without a GPU'); const r = c.heard().replace(/\r/g, ''); check(/menu \d+ ms\nThe GPU does not start/.test(r), 'quakenc: it loads with the real GPU driver') || console.log(r.slice(-400));
    } else if (!after) { const before = await line(STATE); await line('0 LOUDEST !');
    await quake('first'); await quake('second'); await quake('third', 'break');
    const after = await line(STATE); check(answer(before) === answer(after), 'quakenc: nothing stays in the dictionary: ' + answer(after)) || console.log(before, after);
    const loud = await line('LOUDEST @ .'); check(+(loud.match(/\n(\d+) /) || [])[1] > 100, 'quakenc: it was heard, loudest sample ' + answer(loud)); }
    else { for (const f of ['beer.fth', 'tracker.fth', 'doom.fth']) {
      if (!text().includes(f)) continue;
      await open(f); await sleep(f === 'doom.fth' ? 9000 : 4000); shot(f.slice(0, -4));
      if (!/Press any key/.test(text())) await (f === 'doom.fth' ? c.type('\x03') : f === 'tracker.fth' ? c.type('\x1b') : tap(900, 500));
      await back(f); }
    await quake('again'); }
  } catch (e) { console.log(e.stack, text(), JSON.stringify(c.heard().slice(-900))); check(false, 'quakenc: ' + e.message); } finally { c.stop(); await sleep(50); p.stop(); }
};
(async () => { build(true); await session(false); await session(true); build(false); await session('gpu'); process.exit(Q.failed ? Q.failed() : 0); })();
