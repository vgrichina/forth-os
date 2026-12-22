#!/usr/bin/env node
// forth/camera.fth on QEMU, with fakecam.fth as the hardware: is everything on before it is
// touched, and off at the end, also after errors? And do the colors come out as a model says?
// The pictures are made up here. This proves nothing about the real camera's registers.
const { execSync } = require('child_process'), { phone, computer, sleep } = require('./phone.js');
execSync(process.env.SRC ? `sh ${process.env.SRC}/test/camera.sh` : 'sh test/camera.sh', { stdio: ['ignore', 'ignore', 'inherit'] });
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'camera', what); failed |= !ok; return ok; };
const W = 1280, H = 960, LINE = 1600, PIC = [0x54000000, 0x54200000], NOTES = 0x58000000, OUT = 0x56000000, CLK = -0x140000;
const GATES = [0x3484, 0x348C, 0x3494, 0x3348, 0x3344, 0x33E4, 0x3224, 0x30B4, 0x30BC, 0x30C4, 0x30D4, 0x30E4, 0x3124, 0x3128, 0x3134, 0x3144, 0x3154,
  0x3184, 0x3188, 0x3194, 0x31A4, 0x31B4, 0x31E4, 0x31E8, 0x31F4, 0x3204, 0x3214, 0x3084, 0x3704, 0x3714, 0x36A8, 0x36AC, 0x36B8, 0x36BC];
// what has to run before a block may be touched; V is the VFE's power, S the secure call
const NEEDS = [[0x8000, 0x9FFF, [0x3184, 0x3188, 0x3484, 0x348C]], [0xA000, 0xAFFF, [0x3224, 0x3484, ...GATES.slice(7, 27), 0x36A8, 0x36AC, 0x3704, 0x3714, 'V']],
  [0xB000, 0xBFFF, [0x3224, 0x3084, 0x3484]], [0xC000, 0xCFFF, [0x3348, 0x3344, 0x3484, 0x348C]], [0, 0x7FFF, [0x348C, 0x3484]],
  [0x10000, 0x1FFFF, [0x36A8, 0x36B8, 0x36BC, 'V', 'S']], [0x44000, 0x4FFFF, [0x36B8, 0x36BC, 0x3484, 0x348C, 'V']]];
// three 10 bit colors to a picture of packed Bayer: B G / G R
function bayer(color) {
  const b = Buffer.alloc(LINE * H);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const v = color(x, y)[y & 1 ? (x & 1 ? 0 : 1) : (x & 1 ? 1 : 2)], g = y * LINE + (x >> 2) * 5;
    b[g + (x & 3)] = v >> 2; b[g + 4] |= (v & 3) << (x & 3) * 2; }
  return b;
}
// what DEVELOP should make of it, pixel by pixel, with the rounding of the machine code
const OW = 1264, OH = 948, clip = n => Math.max(-32768, Math.min(32767, n)), mul = (a, b) => clip(2 * a * b + 32768 >> 16);
function mosaic(cell, gains) {          // from what is known of each cell: gains and the first curve
  const out = new Int16Array(W * H);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const x1 = Math.max(0, clip(0x7DFF - clip(mul(cell(x >> 1, y >> 1, (y & 1) * 2 + (x & 1)), gains[y & 1][x & 1]) * 8))), x2 = mul(x1, x1), x4 = mul(x2, x2), x8 = mul(x4, x4), x16 = mul(x8, x8);
    out[y * W + x] = clip(32767 - mul(x1, 13793) - mul(x2, 8826) - mul(x8, 4535) - mul(mul(x16, x16), 10990)); }
  return out;
}
function paint(k, faint, mix) {
  const at = (x, y) => k[y * W + x], out = Buffer.alloc(OW * OH * 4), half = (a, b) => a + b >> 1, byte = x => Math.max(0, Math.min(255, x + 64 >> 7)),
    tone = x => { const v = Math.max(0, x), w = mul(v, v); return v + (w - mul(w, v) >> 1); };
  for (let y = 0, i = 0; y < OH; y++) for (let x = 8; x < OW + 8; x++) {
    const bl = y & 1 ? [y + 3, y + 1] : [y, y + 2], rd = y & 1 ? [y, y + 2] : [y + 3, y + 1], e = x & -2, o = x & 1 ? x : x - 1;  // even and odd columns of the four
    const sum = (x, l) => half(at(x, l[0]), at(x, l[1])), b4 = half(sum(e, bl), sum(e + 2, bl)), r4 = half(sum(o, rd), sum(o + 2, rd));
    const g = o => half(half(sum(o, bl), sum(o + 2, bl)), half(sum(e, rd), sum(e + 2, rd))), g2 = half(at(e + 1, bl[1]), at(x + 1 & -2, rd[1]));
    const full = Math.max(0, clip(g(e - 1) * 2 ** faint)), [r, b] = [r4, b4].map(v => mul(clip(v - g(o)), full));
    for (let c = 0; c < 3; c++) out[i++] = byte(tone(clip(clip(clip(mul(r, mix[2 * c]) + mul(b, mix[2 * c + 1])) * 8) + g2)));
    out[i++] = 255;
  }
  return out;
}
(async () => {
  const p = phone('camera', 'build/hw/camera/nc/rd.kernel', 'build/hw/camera/nc/rd'), c = computer(p);
  const type = async (s, ms = 100) => { const n = c.heard().length; await c.type(s + '\r');
    for (let i = 0; i < 750; i++) { if (process.env.SAY && i == 749) console.log('TIMEOUT', s); await sleep(20); if (/( ok|\?( line \S+)?)\r?\n/.test(c.heard())) break; }
    if (process.env.SAY) console.log('>', c.heard().replace(/\r/g, '')); await sleep(ms); return c.heard().replace(/\r/g, ''); };
  const cells = async (w, h) => { const at = parseInt((await type('KNOWN @ ORIGIN + U.')).split('\n')[1], 16), b = new Int16Array(new Uint8Array(p.read(at, 0x2940 * h)).buffer); return (x, y, k) => b[y * 0x14A0 + k * 0x420 + x]; };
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
    let s = await type('INCLUDE sys/write.fth'); check(/ok\n/.test(s), 'the system\'s words for files load, as on the phone');   // one of them once hid the AT> of gpu.fth
    const CORE = parseInt((await type('HEX 0 ORIGIN + U.')).split('\n')[1], 16), core = () => p.read(CORE, 0x90).toString('hex'), whole = core();
    s = await type('INCLUDE fakecam.fth'); check(/ok\n/.test(s), 'the fake hardware loads ' + (/ok\n/.test(s) ? '' : s));
    s = await type('INCLUDE cam.fth'); if (!check(/ok\n/.test(s), 'camera.fth loads ' + (/ok\n/.test(s) ? '' : s))) throw Error('stop');
    p.write(0x58100000 + 0x300A, Buffer.from([0x56, 0x90])); p.put(NOTES, 0);
    const stack = (await type('.S')).trim().split(" ").length;
    s = await type('EYE-ID?'); check(/5690/.test(s), 'the number: ' + s.trim()); judge('EYE-ID?');
    const ramp = Buffer.alloc(LINE * H).map((_, i) => i); for (const a of PIC) p.write(a, ramp);
    s = await type('RAMP?'); check(/176FFF/.test(s), 'RAMP?'); judge('RAMP?');
    const bars = [[1023, 1023, 1023], [1023, 1023, 0], [0, 1023, 1023], [0, 1023, 0], [1023, 0, 1023], [1023, 0, 0], [0, 0, 1023], [0, 0, 0]];
    for (const a of PIC) p.write(a, bayer(x => bars[x / 160 | 0]));
    s = await type('BARS?'); check(/FF FF FF \n0 FF FF \nFF FF 0 \n0 FF 0 \nFF 0 FF \n0 0 FF \nFF 0 0 \n0 0 0/.test(s.replace(/ +/g, ' ')), 'BARS?'); judge('BARS?');
    check(p.read(0x58100000 + 0x5E00, 1)[0] === 0x80 && p.read(0x58100000 + 0x3808, 4).toString('hex') === '050003c0', 'the sensor got its settings');
    check(p.get(0xFDA4C020) === 0x543FC000, 'the VFE is told where its table is');
    check([0, 1, 2, 3].every(i => p.get(0x543FC000 + (0x540 + i) * 4) === ((0x540 + i) << 20 | 0x30C02) >>> 0) && p.read(0x543FC000, 0x4000).filter(x => x).length <= 16, 'the table shows the VFE 4 MB');
    // a live picture: grey things in warm light
    const scene = bayer((x, y) => { const l = 0.3 + 0.7 * ((x >> 5 ^ y >> 5) & 1); return [16 + 400 * l, 16 + 500 * l, 16 + 310 * l].map(Math.round); });
    for (const a of PIC) p.write(a, scene);
    s = await type('GLANCE'); console.log('     ', s.trim().replace(/\n/g, ' | ')); judge('GLANCE');
    await type('0 SHOWN ! '); p.put(NOTES, 0); s = await type('CAMERA');
    const l = notes(), gpu = l.filter(n => n[0] === 11); check(gpu.filter(n => n[1] === 5).length === 32, 'CAMERA shows pictures'); judge('CAMERA');
    // spoilt pictures are left out, but at least one in 29 is shown
    for (const [n, out] of [[0, 0], [3, 3], [40, 39]]) {
      await type(`0 SHOWN ! ${n.toString(16)} SPOILS !`); p.put(NOTES, 0); await type('CAMERA');
      const l = notes(), came = l.filter(n => n[0] === 2 && n[1] === 0x10268).length, shown = l.filter(n => n[0] === 11 && n[1] === 5).length;
      check(shown === 32 && came === 32 + out, `${n} spoilt pictures: ${came} came, ${shown} shown`);
    }
    s = await type('RED-GAIN @ U. BLUE-GAIN @ U.'); const m = s.match(/\n([0-9A-F]+) ([0-9A-F]+) /);
    const g = m.slice(1).map(x => parseInt(x, 16)); check(Math.abs(g[0] / 256 - 1.25) < .05 && Math.abs(g[1] / 256 - 1.61) < .06, 'white is found ' + g.map(x => (x / 256).toFixed(2)));
    const cmp = (want, got) => { let n = 0, first = -1; for (let i = 0; i < want.length; i++) if (want[i] !== got[i]) { if (first < 0) first = i; n++; } return n ? `${n} differ, first ${first}: ${got[first]} for ${want[first]}` : ''; };
    const film = async () => { const half = x => [x << 16 >> 16, x >> 16], m = (await type(': KINDS. KINDS @ U. KINDS 10 + @ U. PAINTS @ U. 3 FOR 3 R@ - 4 * PAINTS 10 + + @ U. NEXT ; KINDS.')).match(/\n([0-9A-F ]+) ok/)[1].trim().split(/ +/).map(x => parseInt(x, 16) | 0);
      return [m[2], [half(m[0]), half(m[1])], m.slice(3).flatMap(half)]; };
    const known = () => new Int16Array(new Uint8Array(p.read(0x54400000, W * H * 2)).buffer);
    const develop = (ms = 0) => type('54000000 PHYS DUP EYE# FORGET-ALL DEVELOP', ms); await type('PHOTO-ON');
    const noise = (seed, size) => { let z = seed; const b = Buffer.from(scene); for (let i = 0; i < b.length; i++) { z = Math.imul(z, 1103515245) + 12345 >>> 0; b[i] = size ? Math.max(0, b[i] + (z >>> 16) % size - (size >> 1)) : z >>> 16; } return b; };
    for (const [what, b, fresh] of [['a first picture', scene, 1], ['a little noise', noise(3, 8), 0], ['the same again', noise(3, 8), 0], ['another', noise(4, 12), 0], ['noise only', noise(5), 0], ['and more', noise(6), 0]]) {
      p.write(PIC[0], b); if (fresh) await type('PHOTO!'); await develop(); const cell = await cells(W / 2, H / 2), [faint, gains, mix] = await film(), k = mosaic(cell, gains), now = known(); let n = 0;
      if (fresh) { for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const g = y * LINE + (x >> 2) * 5, v = b[g + (x & 3)] << 2 | b[g + 4] >> (x & 3) * 2 & 3; n += Math.abs(cell(x >> 1, y >> 1, (y & 1) * 2 + (x & 1)) - (v - 16) * 32) > 1; } check(!n, `${what}: it is known as it is ${n || ''}`); }
      n = 0; for (let i = 0; i < W * H; i++) n += k[i] !== now[i]; check(!n, `${what}: gains and curve are as in the model ${n || ''}`);
      const d = cmp(paint(k, faint, mix), p.read(OUT, OW * OH * 4)); check(!d, `${what}: and the colors ${d}`); }
    // how much noise is left, of something grey that stays, in the dark at the greatest gain
    await type('EYE-AFRESH PHOTO! F8 EYE-LOUD ! 100 DIGITAL ! 10000 F8 TELL-LEVEL'); let seed = 7; const gauss = () => { let s = 0; for (let i = 0; i < 6; i++) { seed = Math.imul(seed, 1103515245) + 12345 >>> 0; s += (seed >>> 16) / 65536 - .5; } return s * 1.414; };
    const spread = () => { const o = p.read(OUT, OW * OH * 4), l = []; for (let c = 0; c < 3; c++) { let a = 0, q = 0, n = 0; for (let y = 100; y < 300; y++) for (let x = 100; x < 300; x++) { const v = o[(y * OW + x) * 4 + c]; a += v; q += v * v; n++; } l.push(Math.sqrt(q / n - (a / n) ** 2)); } return l; };
    let first; for (let i = 0; i < 16; i++) { p.write(PIC[0], bayer(() => [0, 0, 0].map(() => Math.max(0, Math.round(28 + 3.3 * gauss()))))); await develop(); if (!i) first = spread(); }
    const last = spread(); check(last.every((x, c) => x < first[c] / 2.5), 'noise in the dark: ' + first.map(x => x.toFixed(1)) + ' of 255 at first, then ' + last.map(x => x.toFixed(1)));
    // what is where on the panel: the corners, y to the right and x up, see CORNER, in gpu.fth, take u and v of the picture
    const onPanel = (W, H, what) => { const at = p.read(0x56600000, 72), o = p.read(OUT, W * H * 4), spots = {};
      for (let i = 0; i < 6; i++) { const [x, y] = [at.readInt8(i * 12), at.readInt8(i * 12 + 1)], [u, v] = [at[i * 12 + 8], at[i * 12 + 9]].map(n => n ? .75 : .25), a = (Math.floor(v * H) * W + Math.floor(u * W)) * 4;
        const c = [...o.subarray(a, a + 3)], s = Math.max(...c) - Math.min(...c) < 40 ? 'grey' : ['red', 'green', 'blue'][c.indexOf(Math.max(...c))];
        (spots[(x > 0 ? 'upper' : 'lower') + ' ' + (y > 0 ? 'right' : 'left')] ??= new Set()).add(s); }
      const got = ['upper left', 'upper right', 'lower left', 'lower right'].map(k => [...spots[k] || []].join('/')).join(' ');
      check(got === 'red green blue grey', what + ' on the panel, upper left and right, lower left and right: ' + got); };
    const four = (w, h) => (x, y) => [[300, 60, 60], [60, 300, 60], [60, 60, 300], [300, 300, 300]][(y >= h / 2) * 2 + (x >= w / 2)];   // as the sensor sends it
    await type('EYE-AFRESH PHOTO! 10000 10 TELL-LEVEL 100 RED-GAIN ! 100 BLUE-GAIN ! 100 DIGITAL !'); p.write(PIC[0], bayer(four(W, H))); await develop();
    onPanel(OW, OH, 'the front camera');
    for (const [n, want] of [[1, 2070], [2, 4140], [3, 5120]]) { await type(`${n} LONGEST ! 50000 816 F8 SHARE`); const l = parseInt((await type('LASTING @ U.')).split('\n')[1], 16); check(l === want, `light for ${n} pictures at most: ${l} lines`); }
    for (const v of [0x40, 0x8160, 0x20580, 0x40000, 0x60000, 0x200000, 0x5DFE20]) {
      await type('CSI-ON EYE-WAKE ' + v.toString(16).toUpperCase() + ' EYE-LIGHT ! EXPOSE EYE-OFF'); const r = p.read(0x58103500, 12), all = p.read(0x5810380E, 2).readUInt16BE();
      const lines = (r[0] << 16 | r[1] << 8 | r[2]) >> 4, ours = parseInt((await type('DIGITAL @ U.')).split('\n')[1], 16) / 256;
      check(all >= lines + 8 && all >= 2078 && all <= 6399 && Math.abs(lines * r[11] * ours / v - 1) < .06, `light ${v.toString(16)}: ${lines} of ${all} lines, gain ${r[11] / 16}, ours ${ours.toFixed(2)}`); } p.put(NOTES, 0);
    // fingers, volume and keys
    for (const [key, cell, button, want, name] of [['2B', 0, 0, '0 6E 6E', '+'], ['2D', 0, 0, '0 64 6E', '-'], ['3E', 0, 0, '0 64 78', '>'], ['3C', 0, 0, '0 64 6E', '<'], ['BB', 0x325, 0, '0 5A 6E', 'a tap on the left'],
      ['BB', 0x34F, 0, '0 64 6E', 'on the right'], ['BB', 0x34F, 2, '0 64 78', 'volume up'], ['BB', 0x34F, 4, '0 64 6E', 'volume down'], ['BB', 0x780, 0, '1B 64 6E', 'a tap below'], ['20', 0, 0, '20 64 6E', 'a space']]) {
      s = await type(`${key} PRESSED ! ${cell.toString(16).toUpperCase()} TAP-CELL ! ${button} BUTTONS ! 0 EYE-SIGNS ! EYE-ENDS? U. EYE-BRIGHT @ U. EYE-COLOR @ U.`); check(s.includes('\n' + want + ' '), name + ': ' + want); }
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
    check(core() === whole, 'the first words of the dictionary are as before');
    s = await type('PHOTO? PHOTO-OFF'); check(/\n(-?[0-9A-F]+ ){8}/.test(s), 'PHOTO? ' + s.trim().split('\n').pop());
  } catch (e) { console.log(e.stack); failed = 1; } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
