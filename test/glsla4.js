#!/usr/bin/env node
// The machine code of web/glsla4.fth, run by a model of the Adreno's instructions, against headless Chrome, pixel by pixel.
//   glsla4.js [name]     SEE=1: pictures to build/glsl-test;  CODE=file: the code, two hex words a line, for a disassembler
// The model decodes the words anew, after Mesa's instr-a3xx.h, and complains about a result used before it is there
// (the delays of ir3_delay.c, a missing (ss) or (sy)), about unknown bits, and about registers nobody has written.
const fs = require('fs'), { run } = require('./paint.js'), { SHADERS } = require('./glsl-shaders.js'), G = require('./glsl.js'), { N } = G, h = G.hex;
const f32 = new Float32Array(1), u32 = new Uint32Array(f32.buffer), F = b => (u32[0] = b, f32[0]), B = f => (f32[0] = f, u32[0]);

// Pixels that leave a loop earlier than their neighbours wait, as in the chip.
// One shader on four pixels. m: code, consts (bits), regs; start(reg file) sets the inputs. Gives registers and who was killed
function machine(m, start, bary, texture) {
  const R = Array.from({ length: 4 }, () => new Uint32Array(256)), at = new Int32Array(256).fill(-1e6), half = new Int32Array(4), a0 = new Int32Array(4), killed = [0, 0, 0, 0], parked = new Map; let live = [1, 1, 1, 1];
  const ss = new Uint8Array(256), war = new Uint8Array(256), sy = new Uint8Array(256), known = new Uint8Array(256), A0 = 244, P0 = 248, H0 = 240;
  start(R, r => { known[r] = 1; }); let pc = 0, now = 0, steps = 0, ended = 0;
  const no = (...a) => { throw Error(`at ${pc} ${h(m.code[pc][1])} ${h(m.code[pc][0])}: ` + a.join(' ')); };
  while (1) {
    if (pc >= m.code.length || ++steps > 1e6) no('runs away');
    const [lo, hi] = m.code[pc], cat = hi >>> 29, SY = hi >>> 28 & 1, d = hi & 255; let rep = 0, to = null;
    const SS = cat < 5 && hi >>> 12 & 1; if (SY) sy.fill(0); if (SS) { ss.fill(0); war.fill(0); }
    const use = (r, delay) => { if (!known[r]) no('reads r', r); if (ss[r]) no('needs (ss) for', r); if (sy[r]) no('needs (sy) for', r); if (now - at[r] - 1 < delay) no('too early:', r, now - at[r] - 1); return r; };
    const put = (r, kind) => { if (ss[r] || war[r]) no('needs (ss) to write', r); if (sy[r]) no('needs (sy) to write', r); known[r] = 1; if (kind === 1) ss[r] = 1; else if (kind === 2) sy[r] = 1; else at[r] = now; };
    const konst = i => { if (i >= m.consts.length) no('constant', i); return m.consts[i]; };
    // the 16 bits of an operand; what: f float, i int, b bits
    const src = (s, what, delay) => { let g; const n = s & 0xfff; if (s >> 13 & 1) { const v = (s & 0x7ff) << 21 >> 21; g = () => v; } else if (s >> 12 & 1) { const v = konst(n); g = () => v; } else { if (n > 191) no('operand', n); use(n, delay); g = l => R[l][n]; }
      const neg = s >> 14 & 1, abs = s >> 15 & 1; if (what === 'f') return l => { let v = F(g(l)); if (abs) v = Math.abs(v); return neg ? -v : v; }; if (neg || abs) no('sign'); return what === 'i' ? l => g(l) | 0 : g; };
    const all = f => { to = [0, 1, 2, 3].map(f); }, floats = f => all(l => B(f(l)));
    const store = (r, kind) => { put(r, kind); for (let l = 0; l < 4; l++) if (live[l]) R[l][r] = to[l]; };
    if (cat === 0) { const op = hi >>> 23 & 15; rep = hi >> 8 & 7; if (hi & 0x607020ff) no('bits');
      if (op === 6) { if (ss.some(x => x) || sy.some(x => x)) no('ends too early'); return { R, killed, now, steps }; }
      if (op === 1 || op === 5) { use(P0, 6); const v = R.map(r => r[P0]); if (op === 5) v.forEach((x, l) => killed[l] |= x); else { if (!(m.code[pc + 1][1] >>> 27 & 1)) no('no (jp)'); const go = live.map((x, l) => x && v[l] ? 1 : 0), stay = parked.get(pc) ?? [0, 0, 0, 0];
        live.forEach((x, l) => { if (x && !v[l]) stay[l] = 1; }); const again = go.some(x => x); if (again) { live = go; parked.set(pc, stay); } else { live = stay; parked.delete(pc); }
        if (again) { pc += lo << 12 >> 12; if (!(m.code[pc][1] >>> 27 & 1)) no('no (jp)'); now++; continue; } } }
      else if (op) no('flow', op); else if (lo) no('nop'); }
    else if (cat === 1) { const st = hi >> 18 & 7, dt = hi >> 14 & 7, c = hi >> 21 & 1; if (hi & 0x07c22f00) no('bits'); let g;
      if (lo & 0x800) { use(A0, 6); if (!(lo & 0x400)) no('relative register'); g = l => konst(a0[l] + (lo & 0x3ff)); } else if (c) { const v = konst(lo); g = () => v; } else if (st === 4) { use(H0, 3); g = l => half[l]; } else { use(lo & 255, 3); g = l => R[l][lo & 255]; }
      if (st === 4 && dt === 4) { if (d !== A0) no('mova'); for (let l = 0; l < 4; l++) a0[l] = g(l); put(A0); }
      else if (st === 1 && dt === 4) { if (d) no('half'); for (let l = 0; l < 4; l++) half[l] = Math.trunc(F(g(l))) << 16 >> 16; put(H0); }
      else if (st === 1 && dt === 1) { all(g); store(d); } else if (st === 3 && dt === 1) { floats(l => g(l) >>> 0); store(d); } else no('types', st, dt); }
    else if (cat === 2) { const op = hi >>> 21 & 63, cond = hi >> 16 & 7, s1 = lo & 0xffff, s2 = lo >>> 16; if (!(hi >> 20 & 1) || hi & 0x00084f00) no('bits'); if (s1 & s2 & 0x1000) no('two constants');
      if (op === 57) { if (s1 >> 12 !== 2) no('bary'); use(s2, 3); use(s2 + 1, 3); if (ended) no('after (ei)'); ended = hi >> 15 & 1; all(l => B(bary(s1 & 0x7ff, l))); }
      else { if (hi >> 15 & 1) no('(ei)'); const one = [4, 6, 9, 13].includes(op); if (one && s2) no('second operand'); if (op !== 5 && op !== 21 && cond) no('condition');
        const test = (a, b) => [a < b, a <= b, a > b, a >= b, a === b, a !== b][cond] ? 1 : 0;
        if (op < 14) { if (!one && (s1 | s2) >> 13 & 1) no('immediate'); const a = src(s1, 'f', 3), b = one ? 0 : src(s2, 'f', 3);
          const f = { 0: l => a(l) + b(l), 1: l => Math.min(a(l), b(l)), 2: l => Math.max(a(l), b(l)), 3: l => a(l) * b(l), 4: l => Math.sign(a(l)), 6: a, 9: l => Math.floor(a(l)), 13: l => Math.trunc(a(l)) }[op];
          if (op === 5) all(l => test(a(l), b(l))); else if (f) floats(f); else no('operation', op); }
        else { const a = src(s1, 'i', 3), b = src(s2, 'i', 3), f = { 17: l => a(l) + b(l), 21: l => test(a(l), b(l)), 28: l => a(l) & b(l), 29: l => a(l) | b(l) }[op]; if (f) all(f); else no('operation', op); } }
      if (d === P0 && op !== 5 && op !== 21) no('p0'); store(d); }
    else if (cat === 3) { const op = hi >>> 23 & 15, s1 = lo & 0x5fff, s2 = hi >> 15 & 255, s3 = lo >>> 16 & 0x1fff | lo >>> 17 & 0x4000; if (hi & 0x4f00 || lo & 0x2000a000) no('bits'); if (s1 & s3 & 0x1000) no('two constants');
      const sel = op === 9; if (!sel && op !== 7) no('operation', op); const a = src(s1, sel ? 'b' : 'f', 3), b = src(s2 | (lo >>> 30 & 1) << 14, sel ? 'b' : 'f', 3), c = src(s3, sel ? 'b' : 'f', sel ? 3 : 1);
      if (sel) all(l => b(l) ? a(l) : c(l)); else floats(l => Math.fround(a(l) * b(l)) + c(l)); store(d); }
    else if (cat === 4) { const op = hi >>> 21 & 63; if (!(hi >> 20 & 1) || hi & 0x080fef00 || lo >>> 16 || lo & 0x3000) no('bits'); const a = src(lo, 'f', 6);
      const f = [x => 1 / x, x => 1 / Math.sqrt(x), Math.log2, x => 2 ** x, Math.sin, Math.cos, Math.sqrt][op]; if (!f) no('operation', op);
      floats(l => { const x = a(l); if ((op === 4 || op === 5) && Math.abs(x) > 3.1416) no('angle', x); return f(x); }); store(d, 1); war[lo & 255] = 1; }
    else if (cat === 5) { const op = hi >>> 22 & 31, mask = hi >> 8 & 15, is3 = hi >> 16 & 1, s1 = lo >> 1 & 255, s2 = lo >> 9 & 255, samp = lo >>> 21 & 15, tex = lo >>> 25; if (!(lo & 1) || (hi >> 12 & 7) !== 1 || hi & 0x003e8000) no('bits');
      const n = op > 13 ? 1 : 2 + is3, sources = op === 6 ? 4 + 2 * n : n;
      for (let i = 0; i < sources; i++) use(s1 + i, 6); let v;
      if (op === 14 || op === 15) { if (mask !== 1) no('mask'); const x = R.map(r => F(r[s1])), a = op === 14 ? [x[1] - x[0], x[3] - x[2]] : [x[2] - x[0], x[3] - x[1]]; v = [0, 1, 2, 3].map(l => [op === 14 ? a[l >> 1] : a[l & 1]]); }
      else if (op >= 3 && op <= 6) {
        if (samp !== tex || samp >= m.units.length) no('sampler', samp);
        if (op === 4 || op === 5) use(s2, 6);
        v = R.map(r => {
          const vector = base => Array.from({ length: n }, (_, i) => F(r[base + i]));
          const extra = op === 6 ? { dx: vector(s1 + 4), dy: vector(s1 + 4 + n) }
            : op === 5 ? { lod: F(r[s2]) } : op === 4 ? { bias: F(r[s2]) } : {};
          return texture(m.units[samp], vector(s1), is3, extra);
        });
      } else no('operation', op);
      for (let k = 0; k < 4; k++) if (mask >> k & 1) { to = v.map(x => B(x[k])); store(d + k, 2); }
      if (op === 4 || op === 5) war[s2] = 1;
      for (let i = 0; i < sources; i++) war[s1 + i] = 1; }
    else no('category');
    now += 1 + rep; pc++;
  }
}
const wrap = (i, n, mode) => mode === 1 ? Math.max(0, Math.min(n - 1, i)) : mode === 0 ? (i % n + n) % n : (i = (i % (2 * n) + 2 * n) % (2 * n), i >= n ? 2 * n - 1 - i : i);
function sample(t, c, is3) {
  if (!t) return [0, 0, 0, 1]; if (!!is3 !== !!t.cube) throw Error('kind of texture'); let [x, y, z] = c, f = 0;
  if (is3) { const X = Math.abs(x), Y = Math.abs(y), Z = Math.abs(z), k = X >= Y && X >= Z ? [x < 0 ? 1 : 0, x < 0 ? z : -z, -y, X] : Y >= Z ? [y < 0 ? 3 : 2, x, y < 0 ? -z : z, Y] : [z < 0 ? 5 : 4, z < 0 ? -x : x, -y, Z]; f = k[0]; x = (k[1] / k[3] + 1) / 2; y = (k[2] / k[3] + 1) / 2; }
  const at = (i, j) => { i = wrap(i, t.w, t.wrap ?? 1); j = wrap(j, t.h, t.wrap ?? 1); const o = (f * t.w * t.h + j * t.w + i) * 4; return [0, 1, 2, 3].map(k => t.data[o + k] / 255); };
  let u = x * t.w, v = y * t.h; if (!t.linear) return at(Math.floor(u), Math.floor(v)); u -= .5; v -= .5; const i = Math.floor(u), j = Math.floor(v), p = u - i, q = v - j, a = at(i, j), b = at(i + 1, j), c2 = at(i, j + 1), e = at(i + 1, j + 1);
  return a.map((_, k) => a[k] * (1 - p) * (1 - q) + b[k] * p * (1 - q) + c2[k] * (1 - p) * q + e[k] * p * q);
}
// Triangles as glslcpu.fth draws them, without clipping
function draw(t, { vs, fs: ps, map, attrs }) {
  const out = new Uint8Array(N * N * 4), Z = new Float64Array(N * N).fill(1); for (let i = 3; i < out.length; i += 4) out[i] = 255; let cycles = 0, quads = 0;
  const textures = m => Object.values(t.u).filter(v => v?.data).reduce((a, v) => (a[v.unit] = v, a), []), T = textures(), texture = (u, c, is3) => sample(T[u], c, is3);
  const vertex = i => machine(vs, (R, know) => vs.attrs.forEach((r, k) => { if (r === 0xFC) return; for (let c = 0; c < 4; c++) { know(r + c); const a = attrs[k] && t.attr[attrs[k]]; for (const x of R) x[r + c] = B(a && c < a[0] ? a[1][i * a[0] + c] : c === 3 ? 1 : 0); } }), () => { throw Error('bary'); }, texture);
  const n = t.n, V = Array.from({ length: n }, (_, i) => vertex(i).R[0]), P = V.map(R => [0, 1, 2, 3].map(k => F(R[vs.out + k])));
  const tri = t.mode === 4 ? Array.from({ length: n / 3 | 0 }, (_, i) => [3 * i, 3 * i + 1, 3 * i + 2]) : Array.from({ length: n - 2 }, (_, i) => t.mode === 6 ? [0, i + 1, i + 2] : i & 1 ? [i + 1, i, i + 2] : [i, i + 1, i + 2]);
  for (const T3 of tri) { const [a, b, c] = T3.map(i => P[i]), cross = (p, q) => [p[1] * q[3] - p[3] * q[1], p[3] * q[0] - p[0] * q[3], p[0] * q[1] - p[1] * q[0]], E = [cross(b, c), cross(c, a), cross(a, b)];
    const det = a[0] * E[0][0] + a[1] * E[0][1] + a[3] * E[0][2]; if (Math.abs(det) < 1e-20) continue; for (const e of E) for (let k = 0; k < 3; k++) e[k] /= det;
    const plane = v => [0, 1, 2].map(k => E[0][k] * v[0] + E[1][k] * v[1] + E[2][k] * v[2]), on = (p, x, y) => p[0] * x + p[1] * y + p[2], W = plane([1, 1, 1]), Zp = plane([a[2], b[2], c[2]]);
    const vary = map.map(k => plane(T3.map(i => F(V[i][vs.varyings[k]]))));
    for (let y = 0; y < N; y += 2) for (let x = 0; x < N; x += 2) { const L = [0, 1, 2, 3].map(l => { const X = x + (l & 1), Y = y + (l >> 1), sx = (X + .5) / N * 2 - 1, sy = (Y + .5) / N * 2 - 1, w = on(W, sx, sy), z = on(Zp, sx, sy); return { X, Y, sx, sy, w, z: (z + 1) / 2, in: E.every(e => on(e, sx, sy) >= 0) && w > 0 && Math.abs(z) <= 1 }; });
      if (!L.some(l => l.in)) continue; quads++;
      const o = machine(ps, (R, know) => { know(0); know(1); if (ps.flags & 2) L.forEach((l, i) => { R[i][4] = l.X * 16 + 8; R[i][5] = l.Y * 16 + 8; R[i][6] = B(l.z); R[i][7] = B(l.w); [4, 5, 6, 7].forEach(know); }); if (ps.flags & 4) { know(2); for (const r of R) r[2] = det < 0 ? -1 : 0; } }, (i, l) => vary[i] ? on(vary[i], L[l].sx, L[l].sy) / L[l].w : 0, texture); cycles = Math.max(cycles, o.now);
      L.forEach((l, i) => { if (!l.in || o.killed[i]) return; const p = l.Y * N + l.X; if (t.depth) { if (l.z >= Z[p]) return; Z[p] = l.z; } for (let k = 0; k < 4; k++) out[p * 4 + k] = Math.max(0, Math.min(255, F(o.R[i][ps.out + k]) * 255 + .5)) | 0; }); } }
  return { out, cycles, quads };
}
const WORDS = `: UNITS. ( n -- ) FOR DUP @ U. 4 + NEXT DROP CR ;
: MACHINE. ( map s -- ) DUP A4-SHADER SWAP >R ( map m )
  ." @M " DUP 8 + @ U. DUP 18 + @ U. DUP 1C + @ U. DUP 64 + @ U. DUP 68 + @ U. CR DUP @ OVER 4 + @ 20 * UNITS.
  R@ 14 + @ 0 BEGIN 2DUP > WHILE DUP 2 LSHIFT 4 PICK + @ PR @ UNIFORM-AT @ U. 1+ REPEAT 2DROP DUP 10 + @ OVER 14 + @ UNITS.
  ." : " DUP 20 + @ 0 BEGIN 2DUP > WHILE DUP 2 LSHIFT 3 PICK + 24 + @ FFFF AND 2 LSHIFT 4 PICK + @ PR @ UNIFORM-AT @ F>N U. 1+ REPEAT 2DROP CR
  DUP 6C + 40 UNITS. 16C + 10 UNITS. R> 2DROP ;
: MACHINES. PR @ 18 + @ PR @ @ MACHINE. PR @ 1C + @ PR @ 4 + @ MACHINE. ." @P " PR @ 4 + @ 18 + @ PR @ 20 + @ SWAP UNITS. ;
`;
async function all() {
  const only = process.argv[2], list = SHADERS.filter(t => !only || t.name.includes(only)), d = new G.Data; let bad = 0;
  const words = list.map((t, i) => { const { s, u } = G.setUp(t, d); return `: T${i}'\n${u}${Object.keys(t.attr).map(k => ` S" ${k}" 4 PR @ GLSL-FIND DROP ." @A ${k} " U. CR`).join('\n')}\n['] MACHINES. CATCH ?DUP IF ." THROW " . OOPS-A @ OOPS-U @ TYPE THEN ;\n: T${i} CR ." TEST " ${s} IF T${i}' THEN ; T${i}\n`; });
  const got = run('arm', 'glsla4', [...G.FILES, 'web/glsla4.fth'], G.WORDS + WORDS + words.join('') + 'BYE', d.all, 90000), them = [];
  await G.chrome(async ask => { await ask(G.PAGE); for (const t of list) them.push(await ask(`draw(${JSON.stringify(t)})`)); });
  const tests = (await got).split('TEST ').slice(1); let hexes = '';
  list.forEach((t, i) => { try {
    const parts = (tests[i] || '').split('@'), M = parts.filter(p => p[0] === 'M').map(p => { const [a, code, consts, units, varyings, attrs] = p.slice(2).split('\n').map(l => l.replace(':', '').trim().split(/\s+/).filter(x => x).map(x => parseInt(x, 16)));
      hexes += `@ ${t.name}\n` + code.reduce((s, x, k) => s + h(x) + (k & 1 ? '\n' : ' '), ''); return { regs: a[0], n: a[1], flags: a[2], out: a[3], code: Array.from({ length: code.length / 2 }, (_, k) => [code[2 * k], code[2 * k + 1]]), consts, units, varyings, attrs }; });
    if (M.length < 2) throw Error((tests[i] || 'nothing').slice(0, 300));
    const attrs = []; for (const p of parts) if (p[0] === 'A') { const [, k, b] = p.split(/\s+/); if (parseInt(b, 16) < 64) attrs[parseInt(b, 16) >> 2] = k; }
    const map = parts.find(p => p[0] === 'P').slice(2).trim().split(/\s+/).filter(x => x).map(x => parseInt(x, 16)), o = draw(t, { vs: M[0], fs: M[1], map, attrs }), c = G.compare(t, o.out, them[i]);
    if (process.env.SEE || !c.ok) { G.ppm(`build/glsl-test/${i}-a4.ppm`, o.out); G.ppm(`build/glsl-test/${i}-chrome.ppm`, them[i]); } if (!c.ok) bad++;
    console.log(`${c.ok ? '' : 'WRONG '}${i} ${t.name}: ${c.far} pixels more than 3 away, 98% within ${c.usual}, at most ${c.most}; ${M[0].n} + ${M[1].n} instructions, ${M[1].regs} registers, ${o.cycles} cycles`);
  } catch (e) { bad++; console.log('WRONG', i, t.name, e.message); } });
  if (process.env.CODE) fs.writeFileSync(process.env.CODE, hexes); return bad;
}
module.exports = { machine, draw, WORDS };
if (require.main === module) all().then(n => { console.log(n ? n + ' wrong' : 'all right'); process.exit(n ? 1 : 0); });
