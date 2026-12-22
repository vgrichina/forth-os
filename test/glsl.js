#!/usr/bin/env node
// The compiler of shaders, web/glsl.fth, and its CPU evaluator against headless Chrome. Run ./build.sh first.
//   glsl.js              pictures pixel by pixel, bad and hostile sources, sources with random damage
//   glsl.js cube         only pictures with this in the name;  SEE=1: pictures to build/glsl-test as .ppm, ours and theirs
const fs = require('fs'), os = require('os'), { spawn } = require('child_process'), { run } = require('./paint.js'), { SHADERS, BAD, HOSTILE } = require('./glsl-shaders.js');
const FILES = ['web/glsl64.fth', 'web/glslpre.fth', 'web/glsl.fth', 'web/glslcpu.fth'], N = 64, D = 'build/glsl-test'; fs.mkdirSync(D, { recursive: true });
const hex = n => (n >>> 0).toString(16).toUpperCase(), bits = x => { const b = Buffer.alloc(4); b.writeFloatLE(x); return hex(b.readUInt32LE()); };
// Bytes for the machine, and where they are there
class Data { parts = []; at = 0; add(b) { b = Buffer.from(b); const r = `DATA ${hex(this.at)} + `, p = Buffer.alloc(b.length + 3 & -4); b.copy(p); this.parts.push(p); this.at += p.length; return r; }
  text(s) { s = Buffer.from(s, 'latin1'); return this.add(s) + hex(s.length) + ' '; } get all() { return Buffer.concat([...this.parts, Buffer.alloc(4)]); } }
const flat = x => [x].flat();
const WORDS = `VARIABLE VS VARIABLE FS VARIABLE PR VARIABLE T0'
: MS ( ticks -- ) TICKS SWAP - F4240 UM* HZ UM/MOD NIP DECIMAL . HEX ;
: SHADERS ( a u a' u' -- f ) TICKS >R 1 GLSL-COMPILE DUP FS ! 0= IF 2DROP R> DROP GLSL-LOG TYPE 0 EXIT THEN
  0 GLSL-COMPILE DUP VS ! 0= IF R> DROP GLSL-LOG TYPE 0 EXIT THEN VS @ FS @ GLSL-LINK DUP PR ! 0= IF R> DROP GLSL-LOG TYPE 0 EXIT THEN
  ." TIME " R> MS ." COST " VS @ GLSL-COST . FS @ GLSL-COST . FS @ 4 + @ . -1 ;
: SET ( first.. n a u -- ) 2 PR @ GLSL-FIND DROP DUP 0< IF ." NO UNIFORM " 2DROP ELSE SWAP FOR DUP R@ 1- + PR @ UNIFORM-AT ROT SWAP ! NEXT DROP THEN ;
: ATTRIBUTE ( a stride n a u -- ) 4 PR @ GLSL-FIND DROP DUP 0< IF 2DROP 2DROP ELSE 2 RSHIFT ATTR. >R R@ 8 + ! R@ 4 + ! R> ! THEN ;
: UNIT ( a w h linear s t n -- ) UNIT. >R R@ 14 + ! R@ 10 + ! R@ C + ! R@ 8 + ! R@ 4 + ! R> ! ;
: BARE 8 FOR 0 I' NEXT ;
`.replace(/: BARE.*\n/, '') + `4000 BUFFER PIX 4000 BUFFER ZS  PIX TARGET ! ZS DEPTHS ! 40 WIDE ! 40 HIGH !
: CLEAN PIX 1000 FOR FF000000 OVER ! 4 + NEXT DROP ZS 1000 FOR 1.0 OVER ! 4 + NEXT DROP ATTRS 100 ERASE UNITS 200 ERASE ;
: DIGIT DUP A < IF 30 ELSE 37 THEN + EMIT ;
: SHOW ." PIXELS " PIX 4000 FOR COUNT DUP 4 RSHIFT DIGIT F AND DIGIT NEXT DROP CR ;
3000000 1800000 GLSL-OPEN : AGAIN 3000000 1800000 GLSL-OPEN ;
`;
const setUp = (t, d) => { let s = `AGAIN CLEAN ${d.text(t.vs)}${d.text(t.fs)}SHADERS `, u = '';
  for (const [k, v] of Object.entries(t.u)) { const x = v?.data ? [v.unit] : flat(v); u += x.map(bits).join(' ') + ` ${hex(x.length)} S" ${k}" SET\n`;
    if (v?.data) u += `${d.add(v.data)}${hex(v.w)} ${hex(v.h)} ${v.linear ? 1 : 0} ${v.wrap ?? 1} ${v.wrap ?? 1} ${v.unit} UNIT\n`; }
  for (const [k, [n, v]] of Object.entries(t.attr)) u += `${d.add(Buffer.from(new Float32Array(v).buffer))}${hex(n * 4)} ${n} S" ${k}" ATTRIBUTE\n`;
  return { s, u }; };
const program = (t, d, i) => { const { s, u } = setUp(t, d);
  return `: T${i} CR ." TEST " ${s} IF T${i}' THEN ;\n`.replace(/^/, `: T${i}'\n${u}${t.depth ? 1 : 0} DEPTH? ! PR @ CPU-PROGRAM DROP TICKS ${t.mode} 0 ${hex(t.n)} PR @ CPU-DRAW ." DRAWN " MS CR SHOW ;\n`) + `T${i}\n`; };

async function chrome(work, more = []) {
  const dir = fs.mkdtempSync(os.tmpdir() + '/forth-glsl-');
  const q = spawn(process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--no-first-run', '--user-data-dir=' + dir,
    '--remote-debugging-port=0', '--mute-audio', '--enable-unsafe-swiftshader', '--use-angle=swiftshader', ...more, 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const gone = new Promise(r => q.on('close', r));
  try {
    const debug = await new Promise((ok, no) => { let s = ''; q.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/127[^\s]*/); if (m) ok(m[0]); }); q.on('close', () => no(Error(s))); });
    const list = await (await fetch(debug.replace(/^ws(.*?\d+)\/.*/, 'http$1/json'))).json();
    const ws = new WebSocket(list.find(t => t.type === 'page').webSocketDebuggerUrl), wait = new Map(); let id = 0; await new Promise(r => ws.onopen = r);
    ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id) { const [ok, no] = wait.get(m.id); m.error ? no(Error(m.error.message)) : ok(m.result); } };
    const ask = async e => { const m = await new Promise((ok, no) => { wait.set(++id, [ok, no]); ws.send(JSON.stringify({ id, method: 'Runtime.evaluate', params: { expression: e, returnByValue: true } })); });
      if (m.exceptionDetails) throw Error(JSON.stringify(m.exceptionDetails)); return m.result.value; };
    await work(ask); ws.close();
  } finally { q.kill(); await gone; fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5 }); }
}
// In the page
const PAGE = `(() => { const c = document.createElement('canvas'); c.width = c.height = ${N}; const g = c.getContext('webgl', { antialias: false, preserveDrawingBuffer: true, alpha: true }); g.getExtension('OES_standard_derivatives');
  const make = (kind, s) => { const x = g.createShader(kind); g.shaderSource(x, s); g.compileShader(x); return [x, g.getShaderParameter(x, g.COMPILE_STATUS), g.getShaderInfoLog(x)]; };
  window.takes = s => { const [x, ok, log] = make(g.FRAGMENT_SHADER, s); g.deleteShader(x); return ok ? '' : log || 'no'; };
  window.draw = t => { const p = g.createProgram(); for (const [k, s] of [[g.VERTEX_SHADER, t.vs], [g.FRAGMENT_SHADER, t.fs]]) { const [x, ok, log] = make(k, s); if (!ok) return log; g.attachShader(p, x); }
    g.linkProgram(p); if (!g.getProgramParameter(p, g.LINK_STATUS)) return g.getProgramInfoLog(p); g.useProgram(p);
    for (let i = 0; i < 8; i++) g.disableVertexAttribArray(i);
    for (const k in t.attr) { const a = g.getAttribLocation(p, k); if (a < 0) continue; g.bindBuffer(g.ARRAY_BUFFER, g.createBuffer()); g.bufferData(g.ARRAY_BUFFER, new Float32Array(t.attr[k][1]), g.STATIC_DRAW); g.enableVertexAttribArray(a); g.vertexAttribPointer(a, t.attr[k][0], g.FLOAT, false, 0, 0); }
    for (let i = 0; i < g.getProgramParameter(p, g.ACTIVE_UNIFORMS); i++) { const { name, type, size } = g.getActiveUniform(p, i), at = g.getUniformLocation(p, name), v = [t.u[name]].flat(), x = v[0];
      const K = Object.keys(g.__proto__).find(k => g[k] === type && /^(FLOAT|INT|BOOL|SAMPLER)/.test(k));
      if (/SAMPLER/.test(K)) { const T = x.cube ? g.TEXTURE_CUBE_MAP : g.TEXTURE_2D; g.activeTexture(g.TEXTURE0 + x.unit); g.bindTexture(T, g.createTexture()); const n = x.w * x.h * 4;
        for (let f = 0; f < (x.cube ? 6 : 1); f++) g.texImage2D(x.cube ? g.TEXTURE_CUBE_MAP_POSITIVE_X + f : T, 0, g.RGBA, x.w, x.h, 0, g.RGBA, g.UNSIGNED_BYTE, new Uint8Array(x.data.slice(f * n, f * n + n)));
        const w = [g.REPEAT, g.CLAMP_TO_EDGE, g.MIRRORED_REPEAT][x.wrap ?? 1], l = x.linear ? g.LINEAR : g.NEAREST; for (const [k, q] of [[g.TEXTURE_WRAP_S, w], [g.TEXTURE_WRAP_T, w], [g.TEXTURE_MIN_FILTER, l], [g.TEXTURE_MAG_FILTER, l]]) g.texParameteri(T, k, q); g.uniform1i(at, x.unit); }
      else if (/MAT(.)/.test(K)) g['uniformMatrix' + K.at(-1) + 'fv'](at, false, v); else g['uniform' + (K.match(/VEC(.)/)?.[1] ?? 1) + (/FLOAT/.test(K) ? 'fv' : 'iv')](at, v); }
    g.clearColor(0, 0, 0, 1); g.clearDepth(1); g[t.depth ? 'enable' : 'disable'](g.DEPTH_TEST); g.clear(g.COLOR_BUFFER_BIT | g.DEPTH_BUFFER_BIT); g.drawArrays(t.mode, 0, t.n);
    const o = new Uint8Array(${N * N * 4}); g.readPixels(0, 0, ${N}, ${N}, g.RGBA, g.UNSIGNED_BYTE, o); const e = g.getError(); return e ? 'error ' + e : [...o]; }; })()`;
const ppm = (f, p) => { const b = Buffer.alloc(N * N * 3); for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) for (let k = 0; k < 3; k++) b[((N - 1 - y) * N + x) * 3 + k] = p[(y * N + x) * 4 + k]; fs.writeFileSync(f, Buffer.concat([Buffer.from(`P6\n${N} ${N}\n255\n`), b])); };
// Pixels more than 3 of 255 away; t.loose of 1000 may be (edges, places where a function jumps)
function compare(t, ours, theirs) { let far = 0, most = 0; const all = [];
  for (let i = 0; i < N * N; i++) { let m = 0; for (let k = 0; k < 4; k++) m = Math.max(m, Math.abs(ours[i * 4 + k] - theirs[i * 4 + k])); all.push(m); if (m > 3) far++; } all.sort((a, b) => a - b);
  return { ok: far * 1000 <= (t.loose ?? 5) * N * N, far, most: all.at(-1), usual: all[N * N * .98 | 0] }; }
module.exports = { Data, setUp, WORDS, FILES, chrome, PAGE, compare, ppm, N, hex, bits };

async function all() {
  const only = process.argv[2], list = SHADERS.filter(t => !only || t.name.includes(only)); let bad = 0; const fail = (...a) => { bad++; console.log('WRONG', ...a); };
  const d = new Data, them = [], src = [];
  if (!only) { let seed = 7; const rnd = n => (seed = seed * 1103515245 + 12345 & 0x7fffffff, (seed >> 8) % n);
    for (const [s] of BAD) src.push(s); for (const s of HOSTILE) src.push(s);
    for (let i = 0; i < 1200; i++) { const s = SHADERS[rnd(SHADERS.length)].fs.split(/\b/), k = 1 + rnd(2);
      for (let j = 0; j < k; j++) { const a = rnd(s.length), b = rnd(s.length); [() => s.splice(a, 1), () => s.splice(a, 0, s[b]), () => { s[a] = s[b]; }, () => { s[a] = [...s[a]].reverse().join(''); }, () => s.splice(a), () => { s[a] = String.fromCharCode(rnd(256)); }][rnd(6)](); }
      src.push(s.join('')); } }
  const asked = chrome(async ask => { await ask(PAGE); for (const t of list) them.push(await ask(`draw(${JSON.stringify(t)})`)); src.want = []; for (const s of src) src.want.push(HOSTILE.includes(s) ? 'not asked' : await ask(`takes(${JSON.stringify(s)})`)); });
  const picture = await run('arm', 'glsl', FILES, WORDS + list.map((t, i) => program(t, d, i)).join('') + 'BYE', d.all, 90000); await asked;
  const tests = picture.split('TEST ').slice(1);
  list.forEach((t, i) => { const s = tests[i] || 'nothing: ' + picture.slice(-300), m = s.match(/PIXELS ([0-9A-F]+)/), w = them[i];
    if (typeof w === 'string') return fail(t.name, 'Chrome:', w); if (!m || m[1].length !== N * N * 8) return fail(t.name, s.slice(0, 400));
    const o = Buffer.from(m[1], 'hex'), c = compare(t, o, w); if (process.env.SEE || !c.ok) { ppm(`${D}/${i}-ours.ppm`, o); ppm(`${D}/${i}-chrome.ppm`, w); }
    const n = s.match(/TIME (\d+) COST (\w+) (\w+) (\w+)/);
    (c.ok ? console.log : fail)(`${i} ${t.name}: ${c.far} pixels of ${N * N} more than 3 away, 98% within ${c.usual}, at most ${c.most}; compiled in ${n[1]} us, ${parseInt(n[2], 16)} + ${parseInt(n[3], 16)} operations`); });
  if (only) return bad;
  const e = new Data, words = src.map(s => e.text(s) + 'ONE').join('\n');
  const text = `${WORDS}VARIABLE LONGEST : ONE TICKS >R 1 GLSL-COMPILE ?DUP IF FS ! ." @OK " FS @ GLSL-COST . ELSE ." @NO " GLSL-LOG TYPE THEN TICKS R> - LONGEST @ MAX LONGEST ! DEPTH ?DUP IF ." DEPTH " . QUIT THEN AGAIN ;\n: DEPTH 0 ;\n`.replace(/ DEPTH \?DUP.*?THEN/, '') + words + '\n.S ." LONGEST " 0 LONGEST @ - TICKS + MS BYE';
  const r = await run('arm', 'glsl-bad', FILES, text, e.all, 90000), got = r.split('@').slice(1);
  if (got.length !== src.length) fail(`only ${got.length} of ${src.length} sources: ${r.slice(-400)}\nat: ${src[got.length - 1]?.slice(0, 600)}`);
  let same = 0; const more = [], less = [];
  src.slice(0, got.length).forEach((s, i) => { const no = got[i].startsWith('NO'), m = got[i].slice(3).trim();
    if (i < BAD.length) { if (!no || !m.includes(BAD[i][1]) || !/^ERROR: 0:\d+: /.test(m)) fail('bad source', JSON.stringify(s.slice(-90)), m); if (!src.want[i]) fail('Chrome takes', s); return; }
    if (i < BAD.length + HOSTILE.length) { if (process.env.SEE) console.log(i, JSON.stringify(s.slice(0, 70)), '->', got[i].slice(0, 90).trim()); return; }
    if (no === !!src.want[i]) same++; else (no ? less : more).push([s, m, src.want[i]]); });
  const n = src.length - BAD.length - HOSTILE.length;
  console.log(`${BAD.length} bad and ${HOSTILE.length} hostile sources; ${n} damaged ones: ${same} as Chrome says, ${more.length} only we take, ${less.length} only Chrome; ${r.match(/LONGEST.*/)?.[0]} us`);
  if (process.env.SEE) fs.writeFileSync(D + '/differ', [...less.map(x => ['ONLY CHROME', ...x]), ...more.map(x => ['ONLY WE', ...x])].map(x => x.join('\n')).join('\n-----\n'));
  return bad;
}
if (require.main === module) all().then(n => { console.log(n ? n + ' wrong' : 'all right'); process.exit(n ? 1 : 0); });
