#!/usr/bin/env node
// Run the phone image on QEMU's ARM board with plain RAM where the phone has
// its devices. That RAM is a file, so that this script can look at the picture
// and play the USB controller, with a computer plugged in.
// phone.js file.ppm also saves the picture. Run ./build.sh first.
const { spawn } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
const sleep = ms => new Promise(r => setTimeout(r, ms));
const FB = 0x60000000, STRIDE = 1080 * 3, RESET = 0xFC4AB000, ARB = 0xFC4CF800, START = 0xFD90201C, USB = 0xF9200000;
// A pipe reading 3 bytes per pixel at FB, as LK sets it up
const registers = { 0xFD901014: 0x100 /* a picture is sent at once */, 0xFD902000: 0x200, 0xFD915014: FB, 0xFD915024: STRIDE, 0xFD915030: 0x2243F, [RESET]: 1,
  [ARB + 8]: 1, [ARB + 0x18]: 1 };   // power chip: done, and 1 is in every register
// Apple's processors run Doom themselves
const slow = ['-cpu', 'cortex-a53'], cpu = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG ? ['-cpu', 'host', '-accel', 'hvf'] : slow;
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'phone', what); failed |= !ok; return ok; };
const until = async (f, ms = 20000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(1)) if (await f()) return true; return false; };

// No emulator stays behind when a time limit ends the test
for (const s of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.on(s, () => process.exit(1));
function phone(name, kernel = 'build/phone.bin', ramdisk, more = [], ms = 90000) {
  const file = `build/test-${name}.ram`;
  fs.rmSync(file, { force: true });
  const fd = fs.openSync(file, 'w+');
  fs.ftruncateSync(fd, 3 * 2 ** 30);   // takes only the space that is written
  const q = spawn('qemu-system-aarch64', ['-M', 'virt,highmem=off,memory-backend=ram', '-m', '3G', ...ramdisk ? cpu : slow,
    '-object', `memory-backend-file,id=ram,size=3G,share=on,mem-path=${file}`,
    '-display', 'none', '-serial', 'null', '-monitor', 'none', '-kernel', kernel,
    // where the phone's bootloader puts it
    ...ramdisk ? ['-device', `loader,file=${ramdisk},addr=0x42a00000,force-raw=on`] : [],
    ...Object.entries(registers).flatMap(([at, n]) => ['-device', `loader,addr=${at},data=${n},data-len=4`]), ...more],
    { stdio: ['ignore', 'ignore', 'inherit'], timeout: ms });
  process.on('exit', () => q.kill());
  const read = (at, n) => { const b = Buffer.alloc(n); fs.readSync(fd, b, 0, n, at - 0x40000000); return b; };
  const write = (at, b) => fs.writeSync(fd, b, 0, b.length, at - 0x40000000);
  return { read, write, get: at => read(at, 4).readUInt32LE(0),
    put: (at, n) => { const b = Buffer.alloc(4); b.writeUInt32LE(n >>> 0); write(at, b); },
    stop: () => { q.kill(); fs.closeSync(fd); fs.rmSync(file, { force: true }); } };
}

// Read the letters back from the pixels, knowing the font
const font = fs.readFileSync('forth/font.fth', 'latin1').trim().split('\n').slice(-256);
const letters = new Map(font.map((bits, i) => [bits, i]).reverse());
const lit = (b, x, y) => b.readUIntLE(y * STRIDE + x * 3, 3);
function read(b) {                  // x and y as held: the phone's y and -x
  let s = '';
  for (let row = 0; row < 25; row++, s += '\n') for (let col = 0; col < 80; col++) {
    const at = (i, j) => lit(b, 1077 - row * 43 - Math.ceil((j + .5) * 43 / 16), col * 24 + i * 3 + 1);
    const back = at(0, 0);          // the background, except in solid blocks
    let bits = '';
    for (let j = 0; j < 16; j++) {
      let n = 0;
      for (let i = 0; i < 8; i++) n = n * 2 + (at(i, j) !== back);
      bits += n.toString(16).toUpperCase().padStart(2, '0');
    }
    s += String.fromCharCode(letters.get(bits) || 32);
  }
  return s;
}


// The timer does not run here, as the phone's interrupt controller is missing,
// so Ctrl-C in a busy program is left to test/run.js.
// The controller, as far as usb.fth uses it, and the computer behind it
function computer(p) {
  const reg = n => USB + n, pending = {}, log = [];
  let slot = 0, off = false;
  const commands = () => {
    if (p.get(reg(0xC704)) & 0x40000000) p.put(reg(0xC704), p.get(reg(0xC704)) & 0xBFFFFFFF);
    const b = p.read(reg(0xC800), 0x60);
    for (let ep = 0; ep < 6; ep++) {
      const [p1, p0, c] = [4, 8, 12].map(i => b.readUInt32LE(ep * 16 + i));
      if (!(c & 0x400)) continue;
      log.push([ep, c & 0xF, p0, p1]);
      if ((c & 0xF) === 6) pending[ep] = p1;
      if ((c & 0xF) === 8) delete pending[ep];
      p.put(reg(0xC80C + ep * 16), (c & ~0x400) | (ep + 1) << 16);
    }
  };
  (async () => { while (!off) { commands(); await sleep(0); } })();
  const event = async n => {
    const at = p.get(reg(0xC400)) + slot; slot = (slot + 4) % p.get(reg(0xC408));   // at once: two may come here together
    if (!await until(() => p.get(at) === 0)) throw Error('event ring is stuck');
    p.put(at, n);
  };
  // Finish the transfer waiting at an endpoint; data is what the computer sends
  const finish = async (ep, kind, data) => {
    if (!await until(() => pending[ep], 120000)) throw Error(`no transfer at endpoint ${ep}, kind ${kind}`);
    const trb = pending[ep], [at, , size, control] = [0, 4, 8, 12].map(i => p.get(trb + i));
    delete pending[ep];
    if ((control >> 4 & 63) !== kind || !(control & 1)) throw Error(`endpoint ${ep}: ${control.toString(16)}, not kind ${kind}`);
    const got = data ? (p.write(at, data), data) : p.read(at, size);
    p.put(trb + 8, data ? size - data.length : 0); p.put(trb + 12, control & ~1);
    await event(1 << 6 | ep << 1);
    return got;
  };
  const control = async (type, request, value, index, length, data) => {
    const s = Buffer.from([type, request, value & 255, value >> 8, index & 255, index >> 8, length & 255, length >> 8]);
    const stalls = log.filter(l => l[1] === 4).length;
    await finish(0, 2, s);
    await until(() => pending[0] || pending[1] || log.filter(l => l[1] === 4).length > stalls, 300);
    if (log.filter(l => l[1] === 4).length > stalls) return 'stall';
    let got, last = 1;
    if (length) { got = await finish(type >> 7, 5, data); last = type >> 7 ? 0 : 1; }
    await event(3 << 6 | 2 << 12 | last << 1);
    await finish(last, length ? 4 : 3, last ? undefined : Buffer.alloc(0));
    return got;
  };
  let heard = '', deaf = false;
  (async () => { while (!off) if (pending[3] && !deaf) heard += await finish(3, 1); else await sleep(1); })().catch(e => check(false, e.message));
  // as the controller cuts it: a full request ends, and so does one with a packet that is not full
  const feed = async b => { for (let i = 0; i < b.length;) { if (!await until(() => pending[2])) throw Error('nobody listens');
    const n = Math.min(p.get(pending[2] + 8) & 0xFFFFFF, b.length - i); await finish(2, 1, b.subarray(i, i + n)); i += n; } };
  return { log, control, event, feed, heard: () => heard, stop: () => { off = true; }, deaf: yes => { deaf = yes; },
    type: async s => { heard = ''; await finish(2, 1, Buffer.from(s)); },
    send: b => finish(2, 1, b),          // and heard goes on
    running: () => until(() => p.get(reg(0xC704)) >>> 31) };
}

const tidy = s => s.replace(/ +$/gm, '').replace(/\n+$/, '');
async function main() {
  const p = phone('usb'), c = computer(p);
  try {
    let b, s;
    const shows = async (...want) => check(await until(async () => { await sleep(50); s = read(b = p.read(FB, STRIDE * 1920)); return want.every(w => s.includes(w)); }), 'shows ' + want.join(', '));
    check(await until(() => p.get(START)), 'first frame sent');
    check(await c.running(), 'USB started');
    // Twice, as a computer may reset the line halfway
    for (let turn = 0; turn < 2; turn++) {
      await c.event(0x101); await c.event(0x201);
      const d = await c.control(0x80, 6, 0x100, 0, 64);
      check(d.length === 18 && d[0] === 18 && d[4] === 0xEF, 'USB device descriptor');
      await c.control(0, 5, 7, 0, 0);
      check((p.get(USB + 0xC700) >> 3 & 127) === 7, 'USB address');
    }
    check((await c.control(0x80, 6, 0x200, 0, 9)).length === 9, 'USB short configuration');
    const d = await c.control(0x80, 6, 0x200, 0, 255);
    let n = 0; while (n < d.length && d[n]) n += d[n];
    check(d.length === 75 && n === 75 && d.readUInt16LE(2) === 75, 'USB configuration descriptor');
    check((await c.control(0x80, 6, 0x302, 0x409, 255)).toString('utf16le', 2) === 'forth-os on a Nexus 5X', 'USB name');
    check((await c.control(0x80, 6, 0x303, 0x409, 255)).toString('utf16le', 2) === 'FORTH', 'USB serial number');
    check(await c.control(0x80, 6, 0x600, 0, 10) === 'stall', 'USB refuses what it does not know');
    await c.control(0, 9, 1, 0, 0);
    check((p.get(USB + 0xC720)) === 0x2F, 'USB endpoints on');
    check((await c.control(0xA1, 0x21, 0, 0, 7)).readUInt32LE(0) === 115200, 'USB line speed');
    await c.control(0x21, 0x20, 0, 0, 7, Buffer.from([0, 0xC2, 1, 0, 0, 0, 8]));
    await c.control(0x21, 0x22, 3, 0, 0);
    const says = async (line, want) => { await c.type(line); check(await until(() => c.heard().includes(want)), `USB REPL: ${JSON.stringify(line)}`) || console.log(JSON.stringify(c.heard())); };
    check(await until(() => c.heard().includes('forth-os on a Nexus 5X')), 'USB sends what came before');
    await says('6 7 * .\r', '42  ok');
    await says(': SQ DUP * ; 12 SQ .\r', '144  ok');
    await says('NOPE\r', 'NOPE ?');
    await says('1 1342177280 PHYS !\r', 'CPU fault: write to');
    await says('WORDS\r', 'DUP ');
    await says('.USB\r', 'linked 1 open 1');
    await shows('linked 1 open 1');
    console.log(tidy(s));
    if (process.argv[2]) {            // turned the way it is held
      const o = Buffer.alloc(1920 * 1080 * 3);
      for (let y = 0; y < 1080; y++) for (let x = 0; x < 1920; x++) o.writeUIntBE(lit(b, 1079 - y, x), (y * 1920 + x) * 3, 3);
      fs.writeFileSync(process.argv[2], Buffer.concat([Buffer.from('P6 1920 1080 255\n'), o]));
    }
    // A finger instead of the touch chip
    await says(': FAKE -1 ; \' FAKE LOOKING ! HEX FINGERS ORIGIN + U. DECIMAL\r', '\n');
    await until(() => / ok/.test(c.heard()));
    const fingers = parseInt(c.heard().match(/([0-9A-F]+)  ok/)[1], 16);
    const tap = async (row, column) => {     // key, as in keys.fth
      const x = 1079 - Math.round((15 + row * 2 + 1) * 43), y = Math.round((column + .5) * 1920 / 14);
      p.write(fingers, Buffer.from([1, x & 255, x >> 8, y & 255, y >> 8, 1, 1, 1]));
      await sleep(150); p.write(fingers, Buffer.alloc(8)); await sleep(150);
    };
    const space = [4, 6], ret = [2, 12], shift = [3, 0], ctrl = [2, 0];
    for (const k of [[0, 6], space, [0, 7], space, shift, [0, 8], space, [3, 9], ret]) await tap(...k);
    await shows('6 7 * .', '42  ok', 'Esc', 'Ret', 'q', 'linked 1 open 1');
    await c.type('KEY . KEY .\r'); await sleep(100);
    for (const k of [ctrl, [2, 1], shift, [2, 1]]) await tap(...k);
    check(await until(() => c.heard().includes('1 65  ok')), 'touch: Ctrl and Shift') || console.log(c.heard());
    await tap(...shift); await shows('6 7 * .', 'Q', '+');
    check(p.get(RESET) === 1, 'still up');
    await c.type("' STRAY TAP !\r");       // now every letter is a fault, also those of the message
    check(await until(() => p.get(RESET) === 0), 'faults without end restart');
  } finally { c.stop(); await sleep(20); p.stop(); }
}
async function alone() {
  const p = phone('alone');
  try { check(await until(() => p.get(START)) && await until(() => p.get(RESET) === 0, 60000), 'restart after a minute (of the phone\'s clock) without USB'); } finally { p.stop(); }
}
exports.phone = phone; exports.computer = computer; exports.until = until; exports.check = check; exports.sleep = sleep;
exports.STRIDE = STRIDE; exports.FB = FB; exports.START = START; exports.RESET = RESET; exports.read = read; exports.failed = () => failed;
if (require.main === module) Promise.all([main, alone].map(f => f().catch(e => check(false, e.stack)))).then(() => { process.exitCode = failed; });
