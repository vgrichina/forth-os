#!/usr/bin/env node
// Doom on the PC: tools/disk.js puts it on a disk as run.sh makes it, twice, with a change
// made from the box in between. Then it loads, starts a game and keeps up, two times.
// Run ./build.sh first. Without the WAD there is nothing to test.
const { spawn, execFileSync } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
if (!fs.existsSync('build/doom1.wad')) { console.log('skip doom on the PC: no WAD, see tools/getwad.sh'); process.exit(0); }
const img = 'build/test-doom.img', shot = 'build/test-doom.bin';
const sleep = ms => new Promise(r => setTimeout(r, ms));
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'doom on the PC:', what); failed |= !ok; return ok; };
const add = () => execFileSync('sh', ['-c', `node tools/disk.js ${img} doom doom/*.fth doom/LICENSE build/doom1.wad`]);

async function box(body) {
  const q = spawn('qemu-system-i386', ['-display', 'none', '-no-reboot', '-serial', 'null', '-monitor', 'stdio',
    '-kernel', 'build/bootvm', '-initrd', 'build/forth.img', '-drive', `file=${img},format=raw`],
    { stdio: ['pipe', 'ignore', 'inherit'], timeout: 80000 });
  const closed = new Promise(r => q.on('close', r));
  const memory = async (at, size) => {
    fs.rmSync(shot, { force: true });
    q.stdin.write(`pmemsave ${at} ${size} ${shot}\n`);
    for (let i = 0; i < 100 && !(fs.existsSync(shot) && fs.statSync(shot).size === size); i++) await sleep(20);
    return fs.readFileSync(shot);
  };
  const text = async () => (await memory(0xB8000, 4000)).filter((_, i) => i % 2 === 0).toString('latin1');
  const picture = () => memory(0x400000, 64000);
  // Does the screen show 200 rows on 480, so 4 wide and 3 high? Each color of it has one number in the picture
  const shape = async () => { const f = 'build/test-doom.ppm'; fs.rmSync(f, { force: true }); const b = await picture(); q.stdin.write(`screendump ${f}\n`); await sleep(500);
    const s = fs.readFileSync(f); fs.rmSync(f); if (s.toString('latin1', 0, 15) !== 'P6\n640 480\n255\n') return false;
    const inks = new Map(); for (let y = 0; y < 480; y++) for (let x = 0; x < 640; x++) { const ink = b[Math.floor(y * 5 / 12) * 320 + (x >> 1)], c = s.readUIntBE(15 + (y * 640 + x) * 3, 3);
      if (!inks.has(ink)) inks.set(ink, c); if (inks.get(ink) !== c) return false; } return inks.size > 50; };
  const until = async (f, ms) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(50)) if (await f()) return true; return false; };
  const key = async (k, ms = 60) => { q.stdin.write(`sendkey ${k} ${ms}\n`); await sleep(ms + 30); };
  const type = async s => { for (const c of s) await key({ ' ': 'spc', '.': 'dot', '/': 'slash', '-': 'minus', '+': 'shift-equal', '\r': 'ret' }[c] || c, 30); };
  try {
    check(await until(async () => (await text()).includes('10Quit'), 30000), 'the commander starts');
    await key('f10'); await body({ type, key, text, picture, until, shape });
    await type('bye\r'); await closed;
  } catch (e) { check(false, e.stack); } finally { q.kill(); fs.rmSync(shot, { force: true }); }
}

(async () => {
  fs.rmSync(img, { force: true });
  execFileSync('qemu-img', ['convert', '-O', 'raw', 'fat:disk', img]);
  add();
  await box(async ({ type, text, until }) => {
    await type('write /doom/doom.fth 40 2 + .\rinclude /doom/doom.fth\r');
    check(await until(async () => (await text()).includes('42  ok'), 8000), 'its files can be changed');
  });
  add();
  await box(async ({ type, key, text, picture, until, shape }) => {
    for (const turn of ['first', 'second']) {
      const colors = async () => new Set(await picture()).size;
      await type('page 2097152 64000 erase\r'); await until(async () => await colors() === 1, 5000);
      await type('include /doom/doom.fth\r');
      if (!check(await until(async () => await colors() > 50, 40000), `the ${turn} time it loads`)) return console.log(await text());
      const title = await picture();
      check(await until(shape, 5000), 'its picture is 4 wide and 3 high');
      for (const k of ['esc', 'ret', 'ret', 'ret']) { await key(k); await sleep(150); }
      await key('up', 1500); await key('f10');
      await until(async () => (await text()).includes(' ok'), 5000);
      const fps = +((await text()).match(/([\d.]+) frames/) || [])[1];
      check(fps > 25, fps + ' frames a second');
      const now = await picture(), moved = now.filter((c, i) => c !== title[i]).length;
      check(moved > 30000, 'a game starts') || console.log(moved, 'pixels changed');
    }
    await type('native-on 40 2 + .\r');
    check(await until(async () => (await text()).includes('42  ok'), 5000), 'the box goes on');
  });
  fs.rmSync(img);
  process.exit(failed);
})();
