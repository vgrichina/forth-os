#!/usr/bin/env node
// The compass's sums against a model of a turning phone, at the prompt of the phone's commander on QEMU:
// phone/build.sh fake, then this. compass.js [image]   image.bin and image.rd, instead of build/nc-fake
const fs = require('fs'), { phone, computer, sleep, until } = require('./phone.js');
const image = process.argv[2] || 'build/nc-fake', BASE = 0x40081000, TRACK = 0x800000, RESULT = 0x1000000;
let failed = 0, seed = 7;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'compass', what); failed |= !ok; return ok; };
const R = Math.PI / 180, { sin, cos, abs, max, min } = Math, rnd = () => (seed = Math.imul(seed, 1103515245) + 12345 & 0x7fffffff) / 0x3fffffff - 1;
const mul = (a, b) => a.map(r => b[0].map((_, j) => r.reduce((s, x, k) => s + x * b[k][j], 0)));
const back = m => m[0].map((_, j) => m.map(r => r[j])), turn = (m, v) => mul(m, v.map(x => [x])).map(x => x[0]);
// heading clockwise, top up, right side down, in degrees. The columns are the phone's axes as east, north, up
const pose = ([h, p, r]) => { h *= -R; p *= R; r *= R;
  return mul([[cos(h), -sin(h), 0], [sin(h), cos(h), 0], [0, 0, 1]], mul([[1, 0, 0], [0, cos(p), -sin(p)], [0, sin(p), cos(p)]], [[cos(r), 0, sin(r)], [0, 1, 0], [-sin(r), 0, cos(r)]])); };
const off = (a, b) => ((a - b) % 360 + 540) % 360 - 180;
const eight = t => [200 * sin(t * 1.3), 75 * sin(t * 2.1), 85 * sin(t * 1.7)];
(async () => {
  const p = phone('compass', image + '.bin', image + '.rd'), c = computer(p);
  const say = async (line, ms = 30000) => { await c.type(line + '\r'); await until(() => / (ok|\.\.)\r?\n|\?/.test(c.heard()), ms);
    const h = c.heard(); if (!/ (ok|\.\.)\r?\n/.test(h)) throw Error(h); return h; };
  try {
    await c.running(); await sleep(1500); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await say('HEX NATIVE-ON'); await say('INCLUDE /sys/compass.fth');
    for (const l of [`${TRACK.toString(16)} CONSTANT TRACK  ${RESULT.toString(16)} CONSTANT RESULT`,
      ': READ3 ( from type -- ) READING >R  R@ C MOVE  1 R> C + +! ;',
      ': STEP ( i -- ) DUP 28 * TRACK + DUP 1 READ3  DUP C + 6 READ3  DUP 18 + 8 READ3  24 + @ >R',
      'LEARN R> ATTITUDE ROCK  10 * RESULT +  HEADING @ OVER !  4 + Q @ OVER !  4 + RADIUS @ OVER !  4 + ODD @ SWAP ! ;',
      ': STEPS ( n -- ) 0 SWAP FOR DUP STEP 1+ NEXT DROP ;',
      ': AFRESH 0 STARTED ! 0 HEADING ! 0 Q ! 0 QV ! 0 DOT# ! 0 DOT> ! 0 ODD ! 0 ROUNDED ! TIP C ERASE TIPV C ERASE ;']) await say(l);
    const hz = 19200000;      // the phone's clock, whatever this one's is
    const go = async (f, secs, { field = 49000, dip = 65, iron = [-31000, 24000, -42000], magnet = () => [0, 0, 0] } = {}, anew) => {
      const n = Math.round(secs * 60), b = Buffer.alloc(n * 40), q = [];
      for (let i = 0; i < n; i++) {
        const t = i / 60, m = pose(q[i] = f(t)), d = mul(back(pose(q[max(0, i - 1)])), m), near = magnet(t);
        const spin = [d[2][1] - d[1][2], d[0][2] - d[2][0], d[1][0] - d[0][1]].map((x, k) => x * 30 / R * 1000 + [900, -1400, 700][k] + rnd() * 60);
        const up = turn(back(m), [0, 0, 1000]).map(x => x + rnd() * 8);
        const north = turn(back(m), [0, field * cos(dip * R), -field * sin(dip * R)]).map((x, k) => x + iron[k] + near[k] + rnd() * 400);
        [...up, ...spin, ...north, hz / 60].forEach((x, k) => b.writeInt32LE(Math.round(x), i * 40 + k * 4)); }
      p.write(BASE + TRACK, b); await say(`${anew ? 'READINGS 400 ERASE ' : ''}AFRESH ${n.toString(16)} STEPS`);
      const r = p.read(BASE + RESULT, n * 16), g = (i, k) => r.readInt32LE(i * 16 + k * 4);
      return q.map((q, i) => ({ q, h: (g(i, 0) & 0xffff) / 65536 * 360, needle: g(i, 1) / 65536 / R, radius: g(i, 2) * .128, odd: g(i, 3) })); };
    const at = (r, t) => r[Math.round(t * 60)];

    // a figure of eight, then all around at each tilt, 45 degrees a stop: 1 s to turn, 1.5 s to hold
    const tilts = [[0, 0], [30, 0], [60, 0], [-30, 0], [0, 40], [0, -60], [30, 30], [-40, -40]], stops = tilts.length * 8;
    const stop = i => i < 0 ? eight(20) : [i * 45, ...tilts[i >> 3]];
    let r = await go(t => { if (t < 20) return eight(t); const i = min(stops - 1, Math.floor((t -= 20) / 2.5)), k = min(1, t - i * 2.5), a = stop(i - 1);
      return stop(i).map((x, j) => a[j] + (x - a[j]) * k * k * (3 - 2 * k)); }, 20 + stops * 2.5, {}, true);
    check(abs(at(r, 19).radius - 49) < 1, `a figure of eight tells the iron from the field, after ${(r.findIndex(x => x.radius) / 60).toFixed(1)} s`);
    let worst = 0; for (let i = 0; i < stops; i++) { const x = at(r, 22.4 + i * 2.5); worst = max(worst, abs(off(x.h, x.q[0]))); }
    check(worst < 2, `${stops} headings, tilted up to 60 degrees: at most ${worst.toFixed(1)} degrees off`);
    worst = max(...r.slice(1260).map(x => abs(off(x.h, x.q[0])))); check(worst < 5, `and ${worst.toFixed(1)} while turning`);
    r = await go(t => [30 + 20 * max(0, t - 2), 20, 0], 8);
    check([2, 4, 6].every(t => abs(off(at(r, t).h, 20 * t - 10)) < 3), 'clockwise, the heading grows');
    r = await go(t => [90 * max(0, min(1, (t - 2) / .4)), 30, 0], 7);
    check(min(...r.map(x => x.needle)) < -10 && max(...r.slice(120).map(x => x.needle)) > 5 && abs(at(r, 6.9).needle) < 1.5, 'the needle swings and comes to rest');
    for (const pitch of [75, 90, 100]) check(abs(off((r = await go(() => [137, pitch, 0], 4))[230].h, 137)) < 2, `held at ${pitch} degrees`);
    r = await go(() => [0, 30, 0], 12, { magnet: t => t > 2 && t < 6 ? [60000, 30000, 0] : [0, 0, 0] });
    check(!at(r, 1.9).odd && at(r, 3).odd > 24 && !at(r, 11.9).odd && abs(off(at(r, 11.9).h, 0)) < 2, 'a magnet is noticed, and forgotten');
    r = await go(eight, 50, { iron: [20000, -30000, 9000] });
    check(abs(at(r, 49).radius - 49) < 1 && abs(off(at(r, 49).h, at(r, 49).q[0])) < 12, 'other iron is learnt anew');
    for (const [field, dip] of [[25000, -20], [33000, 10], [58000, 70], [65000, 80]]) {
      r = await go(t => { const a = eight(min(t, 20)), k = max(0, min(1, (t - 20) / 1.5)); return [100, 30, 20].map((x, j) => a[j] + (x - a[j]) * k * k * (3 - 2 * k)); }, 24, { field, dip, iron: [12000, -50000, 30000] }, true);
      const e = abs(off(at(r, 23.9).h, headingOf([100, 30, 20])));
      check(abs(at(r, 23.9).radius * 1000 / field - 1) < .02 && e < 3, `a field of ${field / 1000} uT, ${dip} degrees down: ${e.toFixed(1)} off`); }
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
// where the phone's top points, seen from above
function headingOf(q) { const m = pose(q); return Math.atan2(m[0][1], m[1][1]) / R; }
