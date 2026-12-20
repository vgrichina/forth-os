#!/usr/bin/env node
// Doom on the phone's kernel in QEMU, see phone.js: loads it, plays with keys and
// fingers and looks at the panel. doom.js file.ppm also saves the last picture.
// Run ./build.sh first. Without the WAD there is nothing to test.
const fs = require('fs');
process.chdir(__dirname + '/..');
if (!fs.existsSync('build/doom.rd')) { console.log('skip doom: no WAD, see tools/getwad.sh'); process.exit(0); }
const { phone, computer, until, check, sleep, FB, STRIDE, read, RESET, failed } = require('./phone.js');
const BASE = 0x40081000, SCREEN = BASE + 0x200000, W = 448;   // bytes in a row of the picture, the middle 320 are shown

// --- no source may use a word that means something else on the phone than in virt.img ---
// or, for main.fth, than in the phone's own files
const words = f => fs.readFileSync(f, 'latin1').replace(/(^|\s)\\\s.*$/gm, ' ').replace(/(^|\s)\(\s[^)]*\)/g, ' ')
  .replace(/S"\s[^"]*"|\."\s[^"]*"/g, ' ').split(/\s+/).filter(Boolean).map(w => w.toUpperCase());
const defines = list => new Set(list.flatMap(f => { const w = words(f); return w.filter((_, i) => [':', 'CODE', 'CONSTANT', 'VARIABLE', 'CREATE', 'BUFFER', 'FIELD', 'TABLE'].includes(w[i - 1]) && w[i - 2] !== ':'); }));
const forth = s => s.split(' ').map(f => `forth/${f}.fth`);
const common = defines(forth('core boot arm64 lang console trap')), onPhone = defines(forth('phone text font glass touch usb keys watchdog rpm emmc ext4 files adsp sound64 mix64 load show'));
const order = 'arm64 defs trig wad map draw render things info play play1 sound play2 play3 play4 play5 play6 play7 hud game main'.split(' ').map(f => `doom/${f}.fth`).filter(f => fs.existsSync(f));
const own = new Set(), bad = [];
for (const f of order) {
  const used = new Set(words(f)), mine = defines([f]);
  for (const w of used) {
    if (own.has(w) || mine.has(w) ? f.endsWith('main.fth') && onPhone.has(w) && own.has(w) && w !== 'DRAW' : common.has(w) && onPhone.has(w)) bad.push(`${f}: ${w}`);
  }
  for (const w of mine) own.add(w);
}
check(!bad.length, 'doom: every word means the same on the phone ' + bad.join(', '));

const wad = fs.readFileSync('build/doom1.wad');
const lump = name => { for (let i = 0, d = wad.readUInt32LE(8); i < wad.readUInt32LE(4); i++, d += 16)
  if (wad.toString('latin1', d + 8, d + 16).replace(/\0.*/, '') === name) return wad.readUInt32LE(d); };
const palettes = lump('PLAYPAL');
const color = (n, c) => wad.readUIntBE(palettes + n * 768 + c * 3, 3);

(async () => {
  const p = phone('doom', 'build/doom.bin', 'build/doom.rd'), c = computer(p);
  let panel, screen;
  const look = () => { panel = p.read(FB, STRIDE * 1920); screen = p.read(SCREEN, W * 200); };
  // 1333 x 1000 pixels in the middle of the panel, 4 wide and 3 high, and black beside it
  const at = (x, y) => panel.readUIntLE((293 + x) * STRIDE + (1039 - y) * 3, 3), left = x => Math.floor(x * 25 / 6);
  const same = () => { look(); return [...Array(14).keys()].some(n => { for (let y = 0; y < 200; y++) { if (at(-1, y * 5) || at(1333, y * 5)) return false; for (let x = 0; x < 320; x++) { const want = color(n, screen[y * W + 64 + x]);
    if (at(left(x), y * 5) !== want || at(left(x + 1) - 1, y * 5 + 4) !== want) return false; } } return true; }); };
  try {
    check(await until(async () => { await sleep(200); return same() && new Set(screen).size > 20; }, 45000), 'doom: loaded, and the panel shows the picture, 4 wide and 3 high') || console.log(read(panel).replace(/\s+\n/g, '\n'));
    await c.running(); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    const says = async (line, want, ms) => { await c.type(line); check(await until(() => c.heard().includes(want), ms), `doom: ${JSON.stringify(line)}`) || console.log(JSON.stringify(c.heard().slice(-600))); };
    const shot = () => { const o = Buffer.alloc(1920 * 1080 * 3);
      for (let y = 0; y < 1080; y++) for (let x = 0; x < 1920; x++) o.writeUIntBE(panel.readUIntLE(x * STRIDE + (1079 - y) * 3, 3), (y * 1920 + x) * 3, 3);
      fs.writeFileSync(process.argv[2], Buffer.concat([Buffer.from('P6 1920 1080 255\n'), o])); };
    if (process.argv[2]) shot();
    await c.type('i'); await until(() => c.heard().includes('show ')); await sleep(1000);
    await says('i', 'frames a second'); await sleep(50); console.log(c.heard().trim());
    await c.type('\x03'); check(await until(() => c.heard().includes(' ok') || c.heard().includes('^C')), 'doom: Ctrl-C stops it');
    await says('6 7 * .\r', '42  ok');
    // Fingers instead of the touch chip, and what the player does by them
    await c.type("HEX : FAKE -1 ; ' FAKE LOOKING ! FINGERS ORIGIN + U. CMD ORIGIN + U.\r");
    await until(() => / ok/.test(c.heard()));
    const [fingers, cmd] = c.heard().match(/([0-9A-F]+) ([0-9A-F]+)  ok/).slice(1).map(x => parseInt(x, 16));
    const finger = (n, x, y) => {       // pixels as the phone is held, from the top left; none: up
      const b = Buffer.alloc(8); if (x !== undefined) { b[0] = 1; b.writeUInt16LE(1079 - y, 1); b.writeUInt16LE(x, 3); }
      p.write(fingers + 8 * n, b);
    };
    const does = async (what, ...want) => {  // forward, side, turn, buttons
      let got; const ok = await until(() => { const b = p.read(cmd, 16); got = [0, 4, 8, 12].map(i => b.readInt32LE(i)); return got.every((x, i) => i === 3 ? x === want[i] : Math.sign(x) === want[i]); });
      check(ok, 'doom: ' + what) || console.log(got);
    };
    await c.type('PLAY\r'); await does('nothing pressed', 0, 0, 0, 0);
    finger(0, 300, 600); await sleep(100); await does('the stick where it starts', 0, 0, 0, 0);
    finger(0, 300, 400); await does('stick forward', 1, 0, 0, 0);
    finger(0, 500, 400); finger(1, 1850, 900); await does('forward, to the right, and fire', 1, 0, -1, 1);
    finger(1); await does('fire let go', 1, 0, -1, 0);
    finger(1, 1850, 700); finger(0, 100, 800); await does('back, to the left, and use', -1, 0, 1, 2);
    finger(0); finger(1); await does('all let go', 0, 0, 0, 0);
    // a display that never says that the picture is sent must not stop the game
    p.put(0xFD901014, 0);
    const fps = async () => { await c.type('i'); let m; await until(() => m = c.heard().match(/([\d.]+) frames[^]*show [\d.]+/)); return +m[1]; };
    for (let i = 0; i < 4; i++) { await c.type('\r'); await sleep(200); }     // into a level
    await fps(); for (let i = 0; i < 15; i++) { await c.type('\x1b[D'); await sleep(100); } const slow = await fps();
    check(slow > 10 && slow < 25, 'doom: goes on without word from the display, ' + slow + ' frames a second'); p.put(0xFD901014, 0x100);
    await sleep(300);
    await c.type('\x1b[A'); await does('arrow key', 1, 0, 0, 0); await does('and its end', 0, 0, 0, 0);
    await c.type('w.f'); await does('w, full stop and f', 1, 1, 0, 1); await does('and their end', 0, 0, 0, 0);
    await c.type('\x03'); await until(() => c.heard().includes('^C'));
    await c.type('BYE\r'); check(await until(() => p.get(RESET) === 0), 'doom: BYE restarts');
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(20); p.stop(); }
  process.exitCode = failed();
})();
