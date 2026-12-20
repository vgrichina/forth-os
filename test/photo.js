#!/usr/bin/env node
// node test/photo.js [a53]: forth/photo.fth on QEMU's board with 4 cores, after ./build.sh, with made pictures that are shifted,
// turned and noisy as a camera's. It proves what is computed, not how fast; times are this Mac's.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const photo = path.resolve(process.env.SRC || path.join(__dirname, '..'), 'forth/photo.fth'); process.chdir(process.env.ROOT ? process.env.ROOT + '/forth' : path.join(__dirname, '../forth')); fs.mkdirSync('../build/photo', { recursive: true });
const out = '../build/photo/t-', a53 = process.argv[2] === 'a53', sleep = ms => new Promise(r => setTimeout(r, ms)), RAM = '../build/photo/photo.ram';
fs.writeFileSync(out + 'a.fth', `: HOT? 0 ;\n${fs.readFileSync('remote.fth', 'latin1').match(/^: REPLACE[^]*?THEN ;$/m)[0]}\n0 VP !\nNATIVE-ON\n`);
fs.writeFileSync(out + 'b.fth', `CODE CPU-ON B84046E1 2A1603E2 D2800003 52800060 72B88000 D4000002 2A0003F6 ;
: PSCI-ON CPU-ON 0= ;
' PSCI-ON STARTER !
HEX
48000000 PHYS CONSTANT ARENA
: BLOCKS 2DROP DROP ;
NATIVE-ON
`);
fs.writeFileSync(out + 'c.fth', `: REAR-LINE ( to n -- ) C08 2* * PICTURE @ + 24 + SWAP C08 SWAP 40 UNPACK12 ;
: EYE-LINES ( to n -- ) 640 2* * PICTURE @ + SWAP >R FILM SWAP 640 R> 28 UNPACK10 ;
: NO-LOOK 2DROP ;   : NO-WORK ;   ' NO-WORK BEFORE-ROWS !
: IS-REAR 3F WIDE ! 2F0 HIGH ! 3 LEFT ! 4 ABOVE ! 3E5 LEFT-MOST ! 2F6 LOWEST ! ['] REAR-LINE RAW-ROW ! ['] NO-LOOK SEEN-ROW ! PHOTO! ;
: IS-FRONT 28 WIDE ! 1E0 HIGH ! 0 LEFT ! 0 ABOVE ! 26F LEFT-MOST ! 1DE LOWEST ! ['] EYE-LINES RAW-ROW ! ['] NO-LOOK SEEN-ROW ! PHOTO! ;
41000000 PHYS CONSTANT SEEN
: SAYS SHIFT-X @ GOES-X @ 10 LSHIFT + U. SHIFT-Y @ GOES-Y @ 10 LSHIFT + U. TURN @ U. #TILES @ U. AGREE @ U. KNOWN @ U. 3 FOR 3 R@ - 4 * PHOTO-TIMES + @ U. NEXT ;
VARIABLE WAYS
: GO SEEN MERGE SAYS ;
NATIVE-OFF
`);
execFileSync('node', ['../tools/cross.js', out + 'forth', ...'core.fth boot.fth arm64.fth lang.fth virt.fth console.fth trap.fth stitch64.fth stitch.fth'.split(' '), out + 'a.fth', 'cores.fth', out + 'b.fth', photo, out + 'c.fth', 'start.fth'], { stdio: 'inherit' });
const vm = Buffer.alloc(4096); fs.readFileSync('../build/bootvm64').copy(vm); fs.writeFileSync(out + 'img', Buffer.concat([vm, fs.readFileSync(out + 'forth')]));
const fd = fs.openSync(RAM, 'w+'); fs.ftruncateSync(fd, 2 ** 30);
const q = spawn('qemu-system-aarch64', ['-M', 'virt,gic-version=2,memory-backend=ram', '-m', '1G', '-object', `memory-backend-file,id=ram,size=1G,share=on,mem-path=${RAM}`, '-smp', '4',
  ...(a53 ? ['-cpu', 'cortex-a53', '-accel', 'tcg,thread=multi'] : ['-cpu', 'host', '-accel', 'hvf']), '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio', '-kernel', out + 'img'], { timeout: 300000 });
const read = (at, n) => { const b = Buffer.alloc(n); fs.readSync(fd, b, 0, n, at - 0x40000000); return b; }, write = (at, b) => fs.writeSync(fd, b, 0, b.length, at - 0x40000000);
let got = '', failed = 0; q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d);
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'photo:', what); failed |= !ok; };
// light of the scene at a cell, 0 to 1: waves of many sizes and some hard edges
let seed = 5; const rnd = () => { seed = Math.imul(seed, 1103515245) + 12345 >>> 0; return (seed >>> 8) / 16777216; };
const G = [...Array(65536)].map(() => { let s = 0; for (let i = 0; i < 12; i++) s += rnd(); return s - 6; }); let gi = 0; const gauss = () => G[gi = gi * 5 + 1 + (rnd() * 7 | 0) & 65535];
const waves = [...Array(24)].map((_, i) => { const l = 6 * 1.22 ** i, a = rnd() * 6.283; return [Math.cos(a) * 6.283 / l, Math.sin(a) * 6.283 / l, rnd() * 6.283, .004 * l ** .5]; });
const scene = (x, y) => { let s = .2; for (const [a, b, c, d] of waves) s += d * Math.sin(a * x + b * y + c); s += ((x - 300) ** 2 + (y - 200) ** 2 < 9000) * .12 - (Math.abs(x + y - 900) < 25) * .1; return Math.max(.01, Math.min(.95, s)); };
const color = [.8, 1, 1, .6];
// what is at cell x y of the history is, in a picture moved by (u, v, t), at x + u - t * (y - H/2), y + v + t * (x - W/2)
function cam(kind) { const rear = kind === 'rear', W = rear ? 1008 : 640, H = rear ? 752 : 480, L = rear ? 3 : 0, A = rear ? 4 : 0, CW = rear ? 1026 : 640, CH = rear ? 760 : 480, OFF = rear ? 12 : 0;
  return { rear, W, H, picture(u, v, t, noise, level = 1, patch) { // noise: a, b in light 1
    const pitch = rear ? 3080 : 1600, b = Buffer.alloc(pitch * CH * 2), full = rear ? 4096 : 1024, black = rear ? 64 : 16;
    for (let cy = 0; cy < CH; cy++) for (let cx = 0; cx < CW; cx++) { const X = cx - OFF - L - W / 2, Y = cy - A - H / 2, x = X - u + t * (Y - v) , y = Y - v - t * (X - u); let l = scene(x + W / 2, y + H / 2); if (patch) l = patch(cx - OFF - L, cy - A, l);
      for (let k = 0; k < 4; k++) { const s = l * level * color[k], n = Math.max(0, Math.min(full - 1, Math.round(black + full * (s + (noise ? Math.sqrt(noise[0] * s + noise[1]) * gauss() : 0))))), px = 2 * cx + (k & 1), at = (2 * cy + (k >> 1)) * pitch;
        if (rear) { const g = at + (px >> 1) * 3; b[g + (px & 1)] = n >> 4; b[g + 2] |= (n & 15) << (px & 1) * 4; } else { const g = at + (px >> 2) * 5; b[g + (px & 3)] = n >> 2; b[g + 4] |= (n & 3) << (px & 3) * 2; } } }
    return b; } }; }
(async () => {
  while (!got.includes('\n')) await sleep(50); await sleep(300);
  const say = async (line, ms = 60000) => { const n = got.length; q.stdin.write(line + '\r');
    for (const end = Date.now() + ms; Date.now() < end && !/ ok\r\n|\?\r\n|\^C|fault/.test(got.slice(n + line.length)); await sleep(5)); await sleep(10);
    const r = got.slice(n).replace(/\r/g, '').replace(line, '').replace(/ ok\n/, '').trim(); if (/\?|fault/.test(r)) { console.log(line, '->', r); failed = 1; } return r; };
  try {
  await say('HEX'); const hz = parseInt(await say('HZ U.'), 16);
  const go = async b => { write(0x41000000, b); const r = (await say('GO')).split(/\s+/).map(x => parseInt(x, 16)), s = x => (x | 0) / 65536; if (r.length < 9) throw Error('GO: ' + r); return { x: s(r[0]), y: s(r[1]), t: s(r[2]), tiles: r[3], agree: r[4], known: r[5] + 0x40000000 + ORG, ms: r.slice(6).map(n => n / hz * 1000) }; };
  const ORG = (parseInt(await say('0 PHYS NEGATE U.'), 16) | 0) - 0x40000000;
  const planes = (c, at) => { const b = read(at, 0x2940 * c.H), g = (x, y, k) => b.readInt16LE(y * 0x2940 + k * 0x840 + 2 * x); return g; };
  for (const kind of ['rear', 'front']) { const c = cam(kind), { W, H } = c; await say(c.rear ? 'IS-REAR' : 'IS-FRONT');
    const err = (g, u, v, t, x0 = 40, y0 = 40, x1 = W - 40, y1 = H - 40) => { let e = 0, m = 0, n = 0; for (let y = y0; y < y1; y += 3) for (let x = x0; x < x1; x += 3) { const X = x - W / 2, Y = y - H / 2, l = scene(X - u + t * (Y - v) + W / 2, Y - v - t * (X - u) + H / 2); for (let k = 0; k < 4; k++) { const d = g(x, y, k) / 32768 - l * color[k]; e += d * d; m += d; n++; } } return [Math.sqrt(e / n), m / n]; };
    let r = await go(c.picture(0, 0, 0)); let e = err(planes(c, r.known), 0, 0, 0); check(e[0] < .0006 && Math.abs(e[1]) < .0002, `${kind}: a picture without noise is there as it is, off by ${e.map(x => (x * 1000).toFixed(2))} thousandths`);
    console.log('      ms on this machine:', r.ms.map(x => x.toFixed(1)).join(' '));
    r = await go(c.picture(3.5, -2.25, 0)); check(Math.hypot(r.x - 3.5, r.y + 2.25) < .05 && Math.abs(r.t) < .0001, `${kind}: a shift of 3.5, -2.25 is found: ${r.x.toFixed(3)}, ${r.y.toFixed(3)}, turn ${r.t.toFixed(5)}, ${r.agree} of ${r.tiles} tiles; ms ${r.ms.map(x => x.toFixed(1)).join(' ')}`);
    // noise as of a dim room
    const N = [2.4e-4 * 3, 5e-6 * 3], sigma = s => Math.sqrt(N[0] * s + N[1]); let u = 0, v = 0, t = 0, worst = 0, step = 0, was = [0, 0], wt = 0, ms = []; await say('C8 NOISE! PHOTO!');
    for (let i = 0; i < 14; i++) { if (i) { u += 3 * gauss(); v += 3 * gauss(); t += .0006 * gauss(); } const k = [u, v]; r = await go(c.picture(u, v, t, N)); c.at = c.at || [0, 0]; if (i) { const X = u - Math.round(0), Y = v; } ms.push(r.ms); c.last = r;
      // the history went along by whole cells: what is left of u v
      if (!i) { c.ox = 0; c.oy = 0; } else { const ex = r.x - (u - c.ox), ey = r.y - (v - c.oy); worst = Math.max(worst, Math.hypot(ex, ey)); step = Math.max(step, Math.hypot(ex - was[0], ey - was[1])); was = [ex, ey]; wt = Math.max(wt, Math.abs(r.t - t)); c.ox += Math.floor(r.x + .5); c.oy += Math.floor(r.y + .5); } }
    const g = planes(c, c.last.known); e = err(g, c.ox, c.oy, 0); let depth = 0; for (let y = 40; y < H - 40; y += 5) for (let x = 40; x < W - 40; x += 5) depth += g(x, y, 4) / 256 / Math.ceil((H - 80) / 5) / Math.ceil((W - 80) / 5);
    check(step < .15 && worst < .3 && wt < .0004, `${kind}: 13 steps of a shaking hand in the dark, worst error of a step ${step.toFixed(3)} cells, of all together ${worst.toFixed(3)}, turn ${wt.toFixed(5)} of ${t.toFixed(4)}`);
    check(e[0] < sigma(.2) / 2.5 && Math.abs(e[1]) < .0008, `${kind}: noise ${(sigma(.2) * 1000).toFixed(1)} -> ${(e[0] * 1000).toFixed(1)} thousandths, mean off by ${(e[1] * 1000).toFixed(2)}, ${depth.toFixed(1)} pictures deep`);
    await say('PHOTO!'); let x = 0, ox = 0, far = 0, lost = 0; for (let i = 0; i < 12; i++) { x += Math.min(i, 6) * 2; r = await go(c.picture(x, 0, 0, N)); if (i) { far = Math.max(far, Math.abs(r.x - (x - ox))); lost += !r.agree; ox += Math.floor(r.x + .5); } }
    check(far < .4 && !lost, `${kind}: a pan of up to 12 cells a picture is followed, error ${far.toFixed(2)}`);
    // a thing that moves in front: there the new picture alone
    await say('PHOTO!'); for (let i = 0; i < 8; i++) r = await go(c.picture(0, 0, 0, N)); const P = (x, y, l) => x >= 200 && x < 300 && y >= 160 && y < 260 ? .7 : l; r = await go(c.picture(0, 0, 0, N, 1, P));
    const g2 = planes(c, r.known), inside = [0, 0, 0]; let beside = 0; for (let y = 170; y < 250; y++) for (let x = 210; x < 290; x++) { beside += g2(x + 150, y, 4) / 256 / 6400; if (Math.abs(scene(x, y) - .7) < .15) continue; inside[2]++; inside[0] += g2(x, y, 4) / 256; inside[1] += g2(x, y, 1) / 32768; }
    check(inside[2] > 1000 && inside[0] / inside[2] < 1.02 && Math.abs(inside[1] / inside[2] - .7) < .003, `${kind}: a thing that comes is there at once, ${(inside[0] / inside[2]).toFixed(2)} pictures deep, light ${(inside[1] / inside[2]).toFixed(3)} of 0.7, ${inside[2]} cells; beside it ${beside.toFixed(1)}`);
    c.ms = ms;
    // one core and four give the same
    if (c.rear) for (let n = 1; n < 4; n++) console.log('      core', n, await say(`${n} CORE-ON .`));
    await say('PHOTO!'); const a = c.picture(0, 0, 0, N), b = c.picture(2.3, 1.2, .004, N); await go(a); r = await go(b); console.log('      four cores, ms:', r.ms.map(x => x.toFixed(1)).join(' ')); const four = read(r.known, 0x2940 * H);
    for (let n = 3; n > 0; n--) await say(`${n} CORE# 4 + @ ${n} CORE# 4 + 0 SWAP !`); // off for a moment
    await say('PHOTO!'); await go(a); r = await go(b); console.log('      one core, ms:', r.ms.map(x => x.toFixed(1)).join(' ')); check(four.equals(read(r.known, 0x2940 * H)), `${kind}: one core computes the same as four`);
    for (let n = 1; n < 4; n++) await say(`${n} CORE# 4 + !`);
    // light
    const old = planes(c, r.known), x0 = old(100, 100, 1); await say('800 RELIT'); check(Math.abs(planes(c, r.known)(100, 100, 1) - x0 / 2) <= 1, `${kind}: half the light`);
    await say('PHOTO! 1000 C8 TELL-LEVEL'); for (let i = 0; i < 6; i++) r = await go(c.picture(0, 0, 0, N, .5)); await say('1800 C8 TELL-LEVEL'); const deep = [], levels = [];
    for (let i = 0; i < 5; i++) { r = await go(c.picture(0, 0, 0, N, i < 2 ? .5 : .75)); const g = planes(c, r.known); let d = 0, n = 0; for (let y = 40; y < H - 40; y += 9) for (let x = 40; x < W - 40; x += 9) { d += g(x, y, 4) / 256; n++; } deep.push(d / n); levels.push(await say('LEVEL @ U.')); }
    check(levels.join() === '1000,1000,1800,1800,1800' && deep[2] > 4, `${kind}: more light, told before, seen two pictures later: level ${levels}, pictures deep ${deep.map(x => x.toFixed(1))}`);
    // a turn that gets too large
    await say('PHOTO!'); await go(c.picture(0, 0, 0, N)); let last; for (let i = 1; i < 9; i++) last = await go(c.picture(0, 0, i * .002, N)); console.log('      turned by .016, says', last.t.toFixed(4)); check(Math.abs(last.t) < .01 && last.agree > 24, `${kind}: made straight on the way; ${last.agree} tiles agree`);
  }
  check((await say('.S')) === '', 'the stack is empty');
  } catch (e) { console.log(e.stack, got.slice(-300)); failed = 1; }
  q.kill(); fs.closeSync(fd); fs.rmSync(RAM, { force: true }); process.exit(failed);
})();
