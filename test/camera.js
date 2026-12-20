#!/usr/bin/env node
// forth/camera.fth on QEMU, with fakecam.fth as the hardware: is everything on before it is
// touched, and off at the end, also after errors? And do the colors come out as a model says?
// The pictures are made up here. This proves nothing about the real camera's registers.
const { execSync } = require('child_process'), { phone, computer, sleep } = require('./phone.js');
execSync('sh test/camera.sh', { stdio: ['ignore', 'ignore', 'inherit'] });
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'camera', what); failed |= !ok; return ok; };
const W = 1280, H = 960, LINE = 1600, PIC = [0x54000000, 0x54200000], NOTES = 0x58000000, OUT = 0x56000000, CLK = -0x140000;
const GATES = [0x3484, 0x348C, 0x3494, 0x3348, 0x3344, 0x33E4, 0x3224, 0x30B4, 0x30BC, 0x30C4, 0x30D4, 0x30E4, 0x3124, 0x3128, 0x3134, 0x3144, 0x3154,
  0x3184, 0x3188, 0x3194, 0x31A4, 0x31B4, 0x31E4, 0x31E8, 0x31F4, 0x3204, 0x3214, 0x3084, 0x3704, 0x3714, 0x36A8, 0x36AC, 0x36B8, 0x36BC];
// what has to run before a block may be touched; V is the VFE's power, S the secure call
const NEEDS = [[0x8000, 0x9FFF, [0x3184, 0x3188, 0x3484, 0x348C]], [0xA000, 0xAFFF, [0x3224, 0x3484, ...GATES.slice(7, 27), 0x36A8, 0x36AC, 0x3704, 0x3714, 'V']],
  [0xB000, 0xBFFF, [0x3224, 0x3084, 0x3484]], [0xC000, 0xCFFF, [0x3348, 0x3344, 0x3484, 0x348C]], [0, 0x7FFF, [0x348C, 0x3484]],
  [0x10000, 0x1FFFF, [0x36A8, 0x36B8, 0x36BC, 'V', 'S']], [0x44000, 0x4FFFF, [0x36B8, 0x36BC, 0x3484, 0x348C, 'V']]];
// three 8 bit colors to a picture of packed 10 bit Bayer: B G / G R
function bayer(color) {
  const b = Buffer.alloc(LINE * H);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) b[y * LINE + (x >> 2) * 5 + (x & 3)] = color(x, y)[y & 1 ? (x & 1 ? 0 : 1) : (x & 1 ? 1 : 2)];
  return b;                             // the lowest bits stay 0
}
// what DEVELOP should make of it, written the long way round
function model(b, gains) {
  const at = (x, y) => b[y * LINE + (x >> 2) * 5 + (x & 3)], out = Buffer.alloc(W * (H - 1) * 4);
  const tone = (n, g) => Math.floor(Math.sqrt(Math.min(255, Math.max(0, n - 16) * g >> 8) * 255));
  for (let y = 0, i = 0; y < H - 1; y++) for (let x = 0; x < W; x++) {
    const four = [[x, y], [x + 1, y], [x, y + 1], [x + 1, y + 1]]; let r, bl, g = 0;
    for (const [u, v] of four) { const n = u < W ? at(u, v) : 0; if (u & 1 && v & 1) r = n; else if (!(u & 1) && !(v & 1)) bl = n; else g += n; }
    out[i++] = tone(r, gains[0]); out[i++] = tone(g >> 1, 256); out[i++] = tone(bl, gains[1]); out[i++] = 255;
  }
  return out;
}
(async () => {
  const p = phone('camera', 'build/hw/camera/nc/rd.kernel', 'build/hw/camera/nc/rd'), c = computer(p);
  const type = async (s, ms = 400) => { const n = c.heard().length; await c.type(s + '\r');
    for (let i = 0; i < 150; i++) { if (process.env.SAY && i == 149) console.log('TIMEOUT', s); await sleep(100); if (/( ok|\?( line \S+)?)\r?\n/.test(c.heard())) break; }
    if (process.env.SAY) console.log('>', c.heard().replace(/\r/g, '')); await sleep(ms); return c.heard().replace(/\r/g, ''); };
  const notes = () => { const n = p.get(NOTES), b = p.read(NOTES + 4, n * 12), l = [];
    for (let i = 0; i < n; i++) l.push([b.readUInt32LE(i * 12), b.readInt32LE(i * 12 + 4), b.readUInt32LE(i * 12 + 8)]); return l; };
  // go through the notes; what was touched too early, and what is still on?
  const judge = (what, expect = {}) => {
    const on = new Set(), bad = [], regs = new Map(), sends = [];
    for (const [kind, b, a] of notes()) {
      if (kind === 10) { const r = b - CLK; on.add(r === 0x36A4 ? 'V' : r === 0x34A0 ? 'T' : bad.push('switch ' + r.toString(16))); if (r === 0x36A4 && !on.has('T')) bad.push('VFE before top'); }
      if (kind === 7) bad.push('a secure call');   // the firmware does not know the camera's unit
      if (kind === 1 && b === 0x44000) { if (a === 0x200512 && ['V', 0x36B8, 0x36BC, 0x3484, 0x348C].every(n => on.has(n))) on.add('S'); else bad.push('the fence'); }
      if (kind === 4) regs.set(b, a); if (kind === 5) regs.delete(b);
      if (kind !== 1 && kind !== 2) continue;
      if (b < 0) { const r = b - CLK; if (kind === 2) continue;
        if (GATES.includes(r)) { if (a & 1) { if (!on.has('T') || r >= 0x36A8 && r <= 0x36BC && !on.has('V')) bad.push('gate ' + r.toString(16)); on.add(r); } else on.delete(r); }
        else if (r === 0x36A4) { if ([0x36A8, 0x36AC, 0x36B8, 0x36BC].some(g => on.has(g))) bad.push('VFE power off too early'); on.delete('V'); on.delete('S'); }
        else if (r === 0x34A0) { if (GATES.some(g => on.has(g)) || on.has('V')) bad.push('power off too early'); on.delete('T'); } continue; }
      const need = NEEDS.find(([lo, hi]) => b >= lo && b <= hi), lacks = need && need[2].filter(n => !on.has(n) && !(b < 0x20000 && n === 'S' && kind === 2));
      if (!need || lacks.length) bad.push(`${b.toString(16)} without ${lacks}`);
    }
    check(!bad.length, `${what}: nothing is touched before it is on ${[...new Set(bad)].slice(0, 5).join('; ')}`);
    check(!on.size && !regs.size, `${what}: all is off afterwards ${[...on, ...regs.keys()].join(' ')}`);
    p.put(NOTES, 0);
  };
  try {
    await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await sleep(3000);
    for (const g of GATES) p.put(0xFD8C0000 + g, 0x80000000);
    let s = await type('INCLUDE fakecam.fth'); check(/ok\n/.test(s), 'the fake hardware loads ' + (/ok\n/.test(s) ? '' : s));
    s = await type('INCLUDE cam.fth'); if (!check(/ok\n/.test(s), 'camera.fth loads ' + (/ok\n/.test(s) ? '' : s))) throw Error('stop');
    p.write(0x58100000 + 0x300A, Buffer.from([0x56, 0x90])); p.put(NOTES, 0);
    const stack = (await type('.S')).trim().split(" ").length;
    s = await type('EYE-ID?'); check(/5690/.test(s), 'the number: ' + s.trim()); judge('EYE-ID?');
    const ramp = Buffer.alloc(LINE * H).map((_, i) => i); for (const a of PIC) p.write(a, ramp);
    s = await type('RAMP?'); check(/176FFF/.test(s), 'RAMP?'); judge('RAMP?');
    const bars = [[255, 255, 255], [255, 255, 0], [0, 255, 255], [0, 255, 0], [255, 0, 255], [255, 0, 0], [0, 0, 255], [0, 0, 0]];
    for (const a of PIC) p.write(a, bayer(x => bars[x / 160 | 0]));
    s = await type('BARS?'); check(/FF FF FF \n0 FF FF \nFF FF 0 \n0 FF 0 \nFF 0 FF \n0 0 FF \nFF 0 0 \n0 0 0/.test(s.replace(/ +/g, ' ')), 'BARS?'); judge('BARS?');
    check(p.read(0x58100000 + 0x5E00, 1)[0] === 0x80 && p.read(0x58100000 + 0x3808, 4).toString('hex') === '050003c0', 'the sensor got its settings');
    check(p.get(0xFDA4C020) === 0x543FC000, 'the VFE is told where its table is');
    check([0, 1, 2, 3].every(i => p.get(0x543FC000 + (0x540 + i) * 4) === ((0x540 + i) << 20 | 0x30C02) >>> 0) && p.read(0x543FC000, 0x4000).filter(x => x).length <= 16, 'the table shows the VFE 4 MB');
    // a live picture: grey things in warm light
    const scene = bayer((x, y) => { const l = 0.3 + 0.7 * ((x >> 5 ^ y >> 5) & 1); return [16 + 150 * l, 16 + 100 * l, 16 + 50 * l].map(Math.round); });
    for (const a of PIC) p.write(a, scene);
    s = await type('GLANCE'); console.log('     ', s.trim().replace(/\n/g, ' | ')); judge('GLANCE');
    await type('0 SHOWN ! '); p.put(NOTES, 0); s = await type('CAMERA');
    const l = notes(), gpu = l.filter(n => n[0] === 11); check(gpu.filter(n => n[1] === 5).length === 32, 'CAMERA shows pictures'); judge('CAMERA');
    s = await type('RED-GAIN @ U. BLUE-GAIN @ U.'); const m = s.match(/\n([0-9A-F]+) ([0-9A-F]+) /);
    const g = m.slice(1).map(x => parseInt(x, 16)); check(Math.abs(g[0] / 256 - 0.667) < .03 && Math.abs(g[1] / 256 - 2) < .06, 'white is found ' + g.map(x => (x / 256).toFixed(2)));
    const cmp = (want, got) => { let n = 0, first = -1; for (let i = 0; i < want.length; i++) if (i % (W * 4) < (W - 1) * 4 && want[i] !== got[i]) { if (first < 0) first = i; n++; } return n ? `${n} differ, first ${first}: ${got[first]} for ${want[first]}` : ''; };
    let d = cmp(model(scene, g), p.read(OUT, W * (H - 1) * 4)); check(!d, 'the colors are as in the model ' + d);
    const noise = Buffer.alloc(LINE * H); let z = 1; for (let i = 0; i < noise.length; i++) noise[i] = (z = Math.imul(z, 1103515245) + 12345 >>> 0) >>> 16;
    p.write(PIC[0], noise); s = await type('TICKS 54000000 PHYS DUP EYE# FORGET-ALL EYE-SHOWN DEVELOP TICKS SWAP - 3E8 * HZ / U.');
    s = await type('54000000 PHYS DUP EYE# FORGET-ALL EYE-SHOWN DEVELOP');
    d = cmp(model(noise, g), p.read(OUT, W * (H - 1) * 4)); check(!d, 'also of noise ' + d);
    const at = p.read(0x56F00000, 72); console.log('      corners', [0, 1, 2, 3, 4, 5].map(i => [0, 1, 8, 9].map(k => k < 2 ? at.readInt8(i * 12 + k) : at[i * 12 + k]).join(',')).join(' '));
    // things that go wrong
    s = await type('-1 NO-SENSOR !'); s = await type('BARS?', 800); check(/does not answer \?/.test(s), 'no sensor is said'); judge('without a sensor');
    await type('0 NO-SENSOR ! -1 NO-PICTURE !'); s = await type('GLANCE', 800); check(/No picture comes \?/.test(s), 'no picture is said'); judge('without a picture');
    await type('0 NO-PICTURE !');
    for (const [gate, what] of [[0x3344, 'a clock of the bus'], [0x36B8, 'a clock of the VFE']]) {
      await type(gate.toString(16).toUpperCase() + ' BAD-GATE !'); p.put(0xFD8C0000 + gate, 0x80000000); s = await type('RAMP?', 800);
      check(/a clock \?/.test(s), what + ' does not start'); const l = notes(), from = l.findIndex(n => n[0] === 1 && n[1] === CLK + gate);
      check(!l.slice(from).some(n => n[1] >= 0 && n[0] <= 2), what + ': then nothing behind it is touched'); p.put(NOTES, 0); await type('0 BAD-GATE !'); }
    s = await type('.S'); check(s.trim().split(' ').length === stack, 'the stack is as before ' + s.trim());
    s = await type('EYE-ID?'); check(/5690/.test(s), 'and it works again');
  } catch (e) { console.log(e.stack); failed = 1; } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
