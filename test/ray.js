#!/usr/bin/env node
// node test/ray.js [a53|real] [picture.png]: phone/new/ray.fth on QEMU's board with 4 cores, after ./build.sh. Its pictures by one
// core and by four must be the same bytes, and nearly those of the small ray tracer below, which knows only the scene.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), zlib = require('zlib');
process.chdir(__dirname + '/../forth');
const args = process.argv.slice(2), sleep = ms => new Promise(r => setTimeout(r, ms)), W = 1920, H = 960, STRIDE = 3240, FB = 0x60000000;

// --- the same scene in ordinary numbers; colours are blue, green, red ---
const add = (a, b, f = 1) => a.map((x, i) => x + b[i] * f), dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const unit = a => a.map(x => x / Math.sqrt(dot(a, a))), sun = [-.48, .6, -.64], sunlight = [.8, 1, 1.15], around = [.17, .12, .09];
function scene(steps) {              // the balls, after so many steps of the outer one
  const balls = [[[0, 1.25, 0], 1.25, [.05, .04, .04], .85], [[-2.2, .8, .6], .8, [.05, .05, .7], .04],
    [[1.9, 2.1, 0], .4, [.08, .45, .9], .25], [[-2.6, .5, -2.6], .5, [.8, .3, .06], .04]];
  const turn = (c, n) => { while (n--) { c[0] += c[2] / 128; c[2] -= c[0] / 128; } };
  turn(balls[2][0], 2 * steps); turn(balls[3][0], steps);
  const hit = (o, d) => {
    let best = { t: 512 };
    for (const [c, r, colour, k] of balls) {
      const oc = add(o, c, -1), b = dot(oc, d), q = b * b - dot(oc, oc) + r * r, t = -b - Math.sqrt(q);
      if (q > 0 && t > 1e-6 && t < best.t) { const p = add(o, d, t); best = { t, p, n: add(p, c, -1).map(x => x / r), colour, k }; }
    }
    const t = -o[1] / d[1];
    if (d[1] < 0 && o[1] > 1e-6 && t < best.t) {
      const p = add(o, d, t), far = 256 / (256 + t * t), s = (Math.floor(p[0]) + Math.floor(p[2])) & 1 ? far : -far; p[1] = 0;
      best = { t, p, n: [0, 1, 0], colour: [.26 + .2 * s, .26 + .21 * s, .27 + .22 * s], k: .1 };
    }
    return best.p && best;
  };
  const trace = (o, d, depth) => {
    const h = depth < 3 && hit(o, d);
    if (!h) {
      const up = Math.sqrt(Math.max(d[1], 0)), s = Math.max(dot(d, sun), 0), glow = s ** 32 / 4 + 8 * s ** 512;
      return [.85 - .1 * up, .7 - .45 * up, .6 - .52 * up].map((x, i) => x + glow * sunlight[i]);
    }
    const light = hit(h.p, sun) ? 0 : Math.max(dot(h.n, sun), 0), flat = dot(d, h.n), k = h.k + (1 - h.k) * (1 + flat) ** 4;
    const back = trace(h.p, add(d, h.n, -2 * flat), depth + 1);
    return h.colour.map((c, i) => c * (around[i] * (1 + h.n[1] / 2) + light * sunlight[i]) * (1 - k) + back[i] * k);
  };
  return (x, y) => trace([.37, 1.6, -7.03], unit([x, y - 200, 2600]), 0).map(c => Math.round(255 * Math.sqrt(Math.min(c, 1))));
}

// --- the board ---
// What it lacks of the phone: temperature, text screen, panel, buttons, and the secure firmware that starts a core, see cores.js
fs.mkdirSync('../build', { recursive: true });
fs.writeFileSync('../build/ray-a.fth', ': HOT? 0 ;\n0 VP !\nNATIVE-ON\n');
fs.writeFileSync('../build/ray-b.fth', `CODE CPU-ON B84046E1 2A1603E2 D2800003 52800060 72B88000 D4000002 2A0003F6 ;
: PSCI-ON CPU-ON 0= ;  ' PSCI-ON STARTER !
VARIABLE FB ${FB.toString(16)} PHYS FB !  VARIABLE STRIDE CA8 STRIDE !  VARIABLE SENT  VARIABLE BUSY  VARIABLE BUTTONS  VARIABLE TAP-CELL  VARIABLE EDGE  VARIABLE TALKING
VARIABLE POS  VARIABLE ATTR  : AT 2DROP ;  : SENDING? 0 ;  : SEND ;  : FRAME ;  : ALL-CHANGED ;\n`);
fs.writeFileSync('../build/ray-c.fth', fs.readFileSync('../phone/new/ray.fth', 'latin1').replace(/RAY-DEMO\s*$/, 'DECIMAL\n'));
execFileSync('node', ['../tools/cross.js', '../build/ray.forth', ...'core.fth boot.fth arm64.fth lang.fth virt.fth console.fth trap.fth stitch64.fth stitch.fth ../build/ray-a.fth cores.fth ../build/ray-b.fth ../build/ray-c.fth start.fth'.split(' ')]);
process.chdir('..');
const vm = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(vm);
fs.writeFileSync('build/ray.img', Buffer.concat([vm, fs.readFileSync('build/ray.forth')]));

async function run(kind, cpu) {
  const file = `build/test-ray-${kind}.ram`, fd = fs.openSync(file, 'w+'); fs.ftruncateSync(fd, 2 ** 30);
  const q = spawn('qemu-system-aarch64', ['-M', 'virt,gic-version=2,memory-backend=ram', '-m', '1G', '-object', `memory-backend-file,id=ram,size=1G,share=on,mem-path=${file}`,
    '-smp', '4', ...cpu, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio', '-kernel', 'build/ray.img'], { timeout: 110000 });
  let got = '', failed = 0, beside = false; q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d);
  const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', `ray ${kind}:`, what); failed |= !ok; };
  const say = async (line, key) => {
    const n = got.length; q.stdin.write(line + '\r');
    if (key) { await sleep(700); q.stdin.write(key); await sleep(300); return; }   // it has turned ECHO off
    for (const end = Date.now() + 40000; Date.now() < end && !/ (ok|\.\.)\r\n|\?\r\n|\^C|fault/.test(got.slice(n + line.length)); await sleep(2));
    await sleep(10); return got.slice(n).replace(/\r/g, '').replace(line, '').replace(/ ok\n/, '').trim();
  };
  // the picture as one sees it: the panel's lines are columns from the left, upwards from pixel 120
  const picture = () => { const b = Buffer.alloc(STRIDE * W), o = Buffer.alloc(W * H * 3); fs.readSync(fd, b, 0, b.length, FB - 0x40000000);
    for (let x = 0; x < W; x++) b.copy(o, x * H * 3, x * STRIDE + 360, x * STRIDE + 360 + H * 3), beside ||= b.subarray(x * STRIDE, x * STRIDE + 360).some(n => n); return o; };
  while (!/\n/.test(got)) await sleep(20); await sleep(200);
  check(await say('3 CORE-ON 2 CORE-ON 1 CORE-ON + + .') === '-3', 'three more cores');
  await say(': BY 1- HELPERS ! PICTURE HZ 1000000 / / . ; : TURN DUP 2* WORLD 8 + WHIRL WORLD 12 + WHIRL ;');
  let steps = 0, last;
  for (const [grain, turn] of kind === 'a53' ? [[8, 0], [4, 137]] : [[8, 0], [4, 137], [2, 91], [1, 100]]) {   // the emulated core is slow
    if (turn) await say(`${turn} TURN`); steps += turn;
    const pictures = [], times = [];
    for (const n of [1, 4, 2, 3]) {
      await say(`FB @ ${STRIDE * W} ERASE`); times[n] = +await say(`${grain} ${n} BY`); pictures[n] = picture();
      if (n === 4) times.share = (await say(': S 0 BEGIN DUP ROOM-OF 504 + @ . 1+ DUP 4 = UNTIL DROP ; S')).split(/\s+/).map(Number);
    }
    const one = last = pictures[1], color = scene(steps); let far = 0, near = 0, worst = 0, all = 0;
    check(one.some(x => x) && [2, 3, 4].every(n => one.equals(pictures[n])), `rays for ${grain} x ${grain} pixels: the same picture from 1, 2, 3 and 4 cores`);
    check(times.share.reduce((a, b) => a + b) === 128 && times.share.every(n => n > 0), `the tiles of each: ${times.share}`);
    for (let x = 0; x < W; x += grain) for (let y = 0; y < H; y += grain) {
      if (grain === 1 && (x * 7 + y) % 5) continue;
      const want = color(2 * x + grain - W, 2 * y + grain - H), at = (x * H + y) * 3, d = Math.max(...want.map((c, i) => Math.abs(c - one[at + i])));
      all++; if (d > 2) far++; else { near += d; worst = Math.max(worst, d); }
    }
    // an edge may fall on the other side of a ray
    check(far < all / 1000, `and that of the other ray tracer: ${all - far} of ${all} colours within ${worst} of 255, mean ${(near / all).toFixed(4)}; ${far} at edges`);
    console.log(`     ms on this emulator with 1 2 3 4 cores: ${[1, 2, 3, 4].map(n => (times[n] / 1000).toFixed(1)).join(' ')}`);
  }
  if (args[1]) {
    const raw = Buffer.alloc(H * (W * 3 + 1)), chunk = (t, d) => { const b = Buffer.concat([Buffer.from(t), d]), n = Buffer.alloc(4), c = Buffer.alloc(4); n.writeUInt32BE(d.length); c.writeUInt32BE(zlib.crc32(b)); return Buffer.concat([n, b, c]); };
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) for (let i = 0; i < 3; i++) raw[y * (W * 3 + 1) + 1 + x * 3 + i] = last[(x * H + H - 1 - y) * 3 + 2 - i];
    const head = Buffer.alloc(13); head.writeUInt32BE(W); head.writeUInt32BE(H, 4); head[8] = 8; head[9] = 2;
    fs.writeFileSync(args[1], Buffer.concat([Buffer.from('\x89PNG\r\n\x1a\n', 'latin1'), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
  }
  check(!beside, 'nothing is drawn where the text is');
  check(await say('.S') === '', 'nothing is left on the stack');
  await say('RAY-DEMO', 'q'); check(await say('.S BUSY? .') === '0', 'a key leaves the demo, no core is busy, the stack is empty');
  await say('RAY-DEMO', '\x03'); await sleep(300); check(await say('BUSY? . #UP .') === '0 3', 'so does Ctrl-C');
  check(!/fault/.test(got) && !/fault/.test(await say('.CORES')), 'no job had a fault');
  if (failed) console.log(got.slice(-1500));
  q.kill(); fs.closeSync(fd); fs.rmSync(file, { force: true }); return failed;
}
(async () => {
  const kinds = { a53: ['-cpu', 'cortex-a53', '-accel', 'tcg,thread=multi'], ...process.platform === 'darwin' && process.arch === 'arm64' ? { real: ['-cpu', 'host', '-accel', 'hvf'] } : {} };
  let bad = 0; for (const k in kinds) if (!args[0] || args[0] === k) bad |= await run(k, kinds[k]);
  process.exit(bad);
})();
