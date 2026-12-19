#!/usr/bin/env node
// Run the phone image on QEMU's ARM board with plain RAM where the phone has
// its display processor, watchdog and reset line, and look at the picture.
// phone.js file.ppm also saves the picture. Run ./build.sh first.
const { spawn } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
const sleep = ms => new Promise(r => setTimeout(r, ms));
const FB = 0x60000000, STRIDE = 1080 * 3, RESET = 0xFC4AB000, START = 0xFD90201C;
// A pipe reading 3 bytes per pixel at FB, as LK sets it up
const registers = { 0xFD902000: 0x200, 0xFD915014: FB, 0xFD915024: STRIDE, 0xFD915030: 0x2243F, [RESET]: 1 };
const q = spawn('qemu-system-aarch64', ['-M', 'virt,highmem=off', '-m', '3G', '-cpu', 'cortex-a53',
  '-display', 'none', '-serial', 'null', '-monitor', 'stdio', '-kernel', 'build/phone.bin',
  ...Object.entries(registers).flatMap(([at, n]) => ['-device', `loader,addr=${at},data=${n},data-len=4`])],
  { stdio: ['pipe', 'ignore', 'inherit'], timeout: 60000 });

async function memory(at, size) {
  const file = 'build/test-phone.bin';
  fs.rmSync(file, { force: true });
  q.stdin.write(`pmemsave ${at} ${size} ${file}\n`);
  while (!fs.existsSync(file) || fs.statSync(file).size < size) {
    if (q.exitCode !== null || q.signalCode) throw Error('QEMU is gone');
    await sleep(20);
  }
  const b = fs.readFileSync(file);
  fs.rmSync(file);
  return b;
}
const cell = async at => (await memory(at, 4)).readUInt32LE(0);
const screen = () => memory(FB, STRIDE * 1920);
const until = async f => { for (const end = Date.now() + 40000; Date.now() < end; await sleep(50)) if (await f()) return true; return false; };
const color = (b, x, y) => b.readUIntLE(y * STRIDE + x * 3, 3);
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'phone', what); failed |= !ok; };

(async () => {
  check(await until(() => cell(START)), 'first frame sent');
  let b = await screen();
  check([[0, 0], [540, 960], [1079, 1919]].every(([x, y]) => color(b, x, y) === 0xFF00), 'green screen');
  check(await until(async () => color(b = await screen(), 36 * 10, 834 + 36) === 0xFFFFFF), 'white letters');
  const rows = [0, 1, 2, 3, 4, 5, 6].map(y => Array.from({ length: 30 }, (_, x) => ' #'[+!!color(b, x * 36 + 18, 834 + y * 36 + 18)]).join(''));
  console.log(rows.join('\n'));
  check(rows[0] === '#####  ###  ####  ##### #   # ' && !color(b, 5, 5), 'FORTH on black');
  if (process.argv[2]) {
    for (let i = 0; i < b.length; i += 3) [b[i], b[i + 2]] = [b[i + 2], b[i]];
    fs.writeFileSync(process.argv[2], Buffer.concat([Buffer.from('P6 1080 1920 255\n'), b]));
  }
  check(await until(async () => !await cell(RESET)), 'reset at the end');
})().catch(e => check(false, e.message)).finally(() => { q.stdin.end('quit\n'); process.exitCode = failed; });
