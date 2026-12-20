#!/usr/bin/env node
// node test/nn.js [cores [how many recordings]]: forth/nn.fth listens, on QEMU's board, after ./build.sh. Its layers are compared with
// those of ONNX Runtime, then the text. COUNT=1 with one core: millions of instructions in place of ms. Needs what is not in git:
// build/speech/eco/{tiny-eco.onnx,model.json}, onnxruntime-node by npm in build/speech/node, and recordings of LibriSpeech
// dev-clean-2 in build/speech/libri. Without them it says so and is content.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), net = require('net');
process.chdir(path.join(__dirname, '../forth'));
const S = path.resolve('../build/speech'), out = path.resolve('../build') + '/nn-', cores = +process.argv[2] || 2, sleep = ms => new Promise(r => setTimeout(r, ms));
const { mels, errors } = require(__dirname + '/ears.js'); let failed = 0;
const check = (ok, what) => { failed |= !ok; console.log(ok ? 'ok  ' : 'FAIL', 'nn:', what); };
if (!fs.existsSync(S + '/eco/tiny-eco.onnx') || !fs.existsSync(S + '/node/node_modules/onnxruntime-node')) { console.log('     nn: no tiny-eco here, see the first lines of this test'); process.exit(); }
const FILE = 0x4000000, WORK = 0x6000000, SOUND = 0xC000000, DIARY = 0x10000000, BASE = 0x40081000;
execFileSync('node', ['../tools/weights.js', S + '/eco/tiny-eco.onnx', S + '/eco.fwts'], { stdio: 'inherit' });
// recordings from all over the folder; the first one is also compared layer by layer
const dir = S + '/libri/LibriSpeech/dev-clean-2', many = +process.argv[3] || 1, files = fs.readdirSync(dir, { recursive: true }).filter(f => f.endsWith('.flac')).sort(), step = Math.floor(files.length / many);
files.unshift('1272/135031/1272-135031-0003.flac'); let place = SOUND;
const talks = files.filter((_, i) => i === 0 || i > 0 && i % step === 0).slice(0, many).map(f => {
  execFileSync('/usr/bin/afconvert', ['-f', 'WAVE', '-d', 'LEI16@16000', '-c', '1', path.join(dir, f), out + 'in.wav']);
  const wav = fs.readFileSync(out + 'in.wav'); let p = 12; while (wav.toString('latin1', p, p + 4) !== 'data') p += 8 + wav.readUInt32LE(p + 4);
  const pcm = wav.subarray(p + 8, p + 8 + wav.readUInt32LE(p + 4)), x = Float32Array.from({ length: pcm.length / 2 }, (_, i) => pcm.readInt16LE(2 * i) / 32768), at = place; place += pcm.length + 63 & -64;
  const text = fs.readFileSync(path.join(dir, f).replace(/-\d+\.flac$/, '.trans.txt'), 'utf8').split('\n').find(l => l.startsWith(path.basename(f, '.flac') + ' ')).replace(/^\S+ /, '').toLowerCase();
  return { x, at, pcm: Buffer.concat([pcm, Buffer.alloc((pcm.length + 63 & -64) - pcm.length)]), text }; });
fs.writeFileSync(out + 'in.raw', Buffer.concat(talks.map(t => t.pcm))); const { x, text } = talks[0];

// what the layers should say: the same network with more outputs. Two protobufs one behind the other are one
async function wanted(names, x, file = fs.readFileSync(S + '/eco/tiny-eco.onnx')) {
  const ort = require(S + '/node/node_modules/onnxruntime-node'), v = n => { const b = []; while (n > 127) { b.push(n & 127 | 128); n >>>= 7; } return Buffer.from([...b, n]); }, part = (t, b) => Buffer.concat([Buffer.from([t << 3 | 2]), v(b.length), b]);
  const net = Buffer.concat([file, part(7, Buffer.concat(names.map(n => part(12, part(1, Buffer.from(n))))))]);
  const s = await ort.InferenceSession.create(net, { intraOpNumThreads: 1, graphOptimizationLevel: 'disabled' }), m = mels(x);
  return { mel: m, ...await s.run({ mel: new ort.Tensor('float32', m.data, [1, m.frames, 80]) }) };
}
// the network with its matrices rounded as ours. How far that takes ONNX Runtime from itself says what int8 costs at each layer;
// we round what goes into a matrix too, so ours may be 2.5 times as far (it is about 2), and no more. All else is exact
function rounded() {
  const { onnx } = require('../tools/weights.js'), b = fs.readFileSync(S + '/eco/tiny-eco.onnx'), { nodes, weights } = onnx(b);
  for (const n of nodes) { const w = /^(MatMul|Conv)$/.test(n.op) && weights.get(n.in[1]); if (!w) continue;
    const conv = n.op === 'Conv', d = w.data, rows = w.dims[conv ? 0 : 1], cols = d.length / rows; if (conv && cols > w.dims[1]) continue;
    const at = b.indexOf(Buffer.from(Float32Array.from(d).buffer)); if (at < 0) throw Error('where is ' + n.in[1]);
    for (let r = 0; r < rows; r++) { const I = c => conv ? r * cols + c : c * rows + r; let m = 0; for (let c = 0; c < cols; c++) m = Math.max(m, Math.abs(d[I(c)]));
      for (let c = 0, s = m / 127 || 1; c < cols; c++) b.writeFloatLE(Math.round(d[I(c)] / s) * s, at + 4 * I(c)); } }
  return b;
}
(async () => {
  const B = n => `/encoder/blocks.${n}/n5/LayerNormalization_output_0`, N = { mel: '/encoder/Div_output_0', c0: '/encoder/sub/conv/conv.1/Relu_output_0', c1: '/encoder/sub/conv/conv.2/Conv_output_0', c2: '/encoder/sub/conv/conv.4/Relu_output_0', sub: '/encoder/sub/out/Add_output_0', ff: '/encoder/blocks.0/Add_output_0', att: '/encoder/blocks.0/Add_1_output_0', conv: '/encoder/blocks.0/Add_2_output_0', b0: B(0) };
  const names = [...Object.values(N), ...Array.from({ length: 15 }, (_, i) => B(i + 1))], want = await wanted([...new Set(names)], x), rough = await wanted([...new Set(names)], x, rounded());
  const q0 = fs.readFileSync('nn.fth', 'latin1'), spy = []; // after some words a copy of what they made goes to the diary
  const note = (after, name, a, n) => { spy.push([name]); return [after, `${after} ${a} ${n} NOTE `]; };
  let src = q0; const put = ([a, b]) => { if (src.split(a).length !== 2) throw Error('not once in nn.fth: ' + a); src = src.replace(a, () => b); };
  put(note('ENCODE   ( mel steps -- scores steps )\n', 'mel', 'OVER', 'OVER BANDS @ *'));
  put(note('2DUP A00 RELUS ', 'c0', 'OVER', 'OVER A00 *'));
  put(note("STEPS !  1 LAP\n", 'c1', 'DUP', 'STEPS @ 500 *'));
  put(note('DUP STEPS @ 500 RELUS\n', 'c2', 'DUP', 'STEPS @ 500 *'));
  put(note('S" encoder.sub.out" NAMED STEPS @ X @ DENSE\n', 'sub', 'X @', 'STEPS @ WIDTH @ *'));
  put(note('S" n1" LAYER S" ff1.a" LAYER S" ff1.b" LAYER FEED\n', 'ff', 'X @', 'STEPS @ WIDTH @ *'));
  put(note('S" att.o" LAYER ATTEND\n', 'att', 'X @', 'STEPS @ WIDTH @ *'));
  put(note('S" conv.pw2" LAYER CONVOLVE\n', 'conv', 'X @', 'STEPS @ WIDTH @ *'));
  put(note('S" n5" LAYER X @ NORMED  7 LAP', 'b', 'X @', 'STEPS @ WIDTH @ *'));
  put(['HEX\nNATIVE-ON\n', `HEX\nNATIVE-ON\nVARIABLE SEEN  VARIABLE PEAK  VARIABLE DIARY  ${DIARY.toString(16)} DIARY !  VARIABLE DIARY-ON\n: NOTE ( a n -- ) DIARY-ON @ IF DUP DIARY @ !  2DUP DIARY @ 4 + SWAP 4 * MOVE  DUP 4 * 4 + DIARY +! THEN 2DROP ;\n`]);
  put(['SWAP OVER + FREE-AT ! ;', 'SWAP OVER + DUP PEAK @ MAX PEAK ! FREE-AT ! ;']);
  fs.writeFileSync(out + 'nn.fth', src);
  fs.writeFileSync(out + 'a.fth', `: HOT? 0 ;\n${fs.readFileSync('remote.fth', 'latin1').match(/^: REPLACE[^]*?THEN ;$/m)[0]}\n0 VP !\nNATIVE-ON\n`);
  fs.writeFileSync(out + 'b.fth', `CODE CPU-ON B84046E1 2A1603E2 D2800003 52800060 72B88000 D4000002 2A0003F6 ;\n: PSCI-ON CPU-ON 0= ;\n' PSCI-ON STARTER !\nHEX\n`);
  execFileSync('node', ['../tools/cross.js', out + 'forth', ...'core.fth boot.fth arm64.fth lang.fth virt.fth console.fth trap.fth stitch64.fth stitch.fth'.split(' '), out + 'a.fth', 'cores.fth', out + 'b.fth', 'matmul.fth', out + 'nn.fth', 'start.fth'], { stdio: 'inherit' });
  const vm = Buffer.alloc(4096); fs.readFileSync('../build/bootvm64').copy(vm); fs.writeFileSync(out + 'img', Buffer.concat([vm, fs.readFileSync(out + 'forth')]));
  const sock = `/tmp/nn-${process.pid}.sock`, load = (f, a) => ['-device', `loader,file=${f},addr=0x${(BASE + a).toString(16)},force-raw=on`];
  const q = spawn('qemu-system-aarch64', ['-M', 'virt,gic-version=2', '-m', '512', '-smp', '4', '-cpu', 'cortex-a53', ...(process.env.COUNT ? ['-accel', 'tcg', '-icount', 'shift=0,sleep=off'] : ['-accel', 'tcg,thread=multi']), '-display', 'none', '-no-reboot', '-monitor', `unix:${sock},server,nowait`, '-serial', 'stdio', '-kernel', out + 'img', ...load(S + '/eco.fwts', FILE), ...load(out + 'in.raw', SOUND)]);
  let got = ''; q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d); process.on('exit', () => q.kill());
  while (!got.includes('\n')) await sleep(50); await sleep(500);
  const say = async (line, ms = 900000) => { const n = got.length; q.stdin.write(line + '\r');
    for (const end = Date.now() + ms; Date.now() < end && !/ ok\r\n|\?\r\n|\^C|fault/.test(got.slice(n + line.length)); await sleep(10)); await sleep(20);
    return got.slice(n).replace(/\r/g, '').replace(line, '').trim(); };
  const h = n => n.toString(16).toUpperCase(), is = async (l, w, what) => { const r = await say(l); check(r === w, what + (r === w ? '' : ' -> ' + r)); return r; };
  await say('HEX'); await is('ORIGIN U.', h(BASE) + '  ok', 'where memory begins');
  for (let n = 1; n < cores; n++) await is(`${n} CORE-ON .`, '-1  ok', `core ${n}`);
  await is(`${h(WORK)} NET-MEMORY ! ${h(FILE)} LOAD-NET`, 'ok', 'the file is loaded'); const packed = parseInt(await say('NET-MEMORY @ U.'), 16); if (failed) { console.log(got.slice(-1500)); process.exit(1); }
  const t = Date.now(), r = await say(`DIARY-ON ON ${h(SOUND)} ${h(x.length)} HEAR TYPE`.replace('DIARY-ON ON', '1 DIARY-ON !')), secs = (Date.now() - t) / 1000;
  if (!/ok$/.test(r)) { console.log(r, got.slice(-800)); process.exit(1); }
  const heard = r.replace(/\s*ok$/, '').trim();
  const end = parseInt(await say('DIARY @ U.'), 16), dump = out + 'diary'; fs.rmSync(dump, { force: true });
  await new Promise(ok => { const c = net.connect(sock, () => c.write(`pmemsave 0x${h(BASE + DIARY)} ${end - DIARY} "${dump}"\n`)); let s = ''; c.on('data', d => { s += d; if ((s.match(/\(qemu\)/g) || []).length > 1) { c.end(); ok(); } }); });
  const D = fs.readFileSync(dump); let at = 0, block = 0; const far = (g, w) => { let a = 0, b = 0; for (let i = 0; i < w.length; i++) { a += (g(i) - w[i]) ** 2; b += w[i] ** 2; } return Math.sqrt(a / b); };
  const order = ['mel', 'c0', 'c1', 'c2', 'sub']; for (let b = 0; b < 16; b++) order.push(...['ff', 'att', 'conv', 'b'].map(k => k + b));
  for (const k of order) {
    const n = D.readUInt32LE(at), f = new Float32Array(D.buffer.slice(D.byteOffset + at + 4, D.byteOffset + at + 4 + 4 * n)); at += 4 + 4 * n;
    const key = N[k.replace(/^(ff|att|conv)0$/, '$1')] || (/^b/.test(k) ? B(+k.slice(1)) : null); if (!key) continue;
    const w = want[key].data, d = want[key].dims, limit = Math.max(.001, 2.5 * far(i => rough[key].data[i], w)), e = k[0] === 'c' && d.length === 4 ? far(i => { const [, C, T, F] = d, c = Math.floor(i / (T * F)), t = Math.floor(i / F) % T; return f[(t * F + i % F) * C + c]; }, w) : far(i => f[i], w);
    check(n === w.length && e < limit, `${k}: ${n} numbers, ${(100 * e).toFixed(2)} % from ONNX Runtime's, ${(100 * limit).toFixed(2)} allowed`);
  }
  const said = async logits => { const pieces = JSON.parse(fs.readFileSync(S + '/eco/model.json')).pieces; let was = 0, should = '';
  for (let t = 0; t < logits.dims[1]; t++) { let b = 0; for (let v = 1; v < 256; v++) if (logits.data[t * 256 + v] > logits.data[t * 256 + b]) b = v; if (b > 1 && b !== was) should += pieces[b]; was = b; }
  return should.replace(/▁/g, ' ').trim(); };
  const should = await said(want.logits), words = [errors(text, heard), errors(text, should), text.split(' ').length, errors(should, heard)];
  console.log(`     said:  ${text}\n     here:  ${heard}\n     there: ${should}`);
  check(errors(should, heard) <= 1, `${(x.length / 16000).toFixed(1)} s of speech, ${errors(text, heard)} of ${text.split(' ').length} words wrong, ONNX Runtime ${errors(text, should)}; ${secs.toFixed(1)} s here`);
  const peak = parseInt(await say('PEAK @ U.'), 16) - packed; check(parseInt(await say('NET-MEMORY @ U.'), 16) === packed, `all memory is free again: ${((packed - WORK) / 1e6).toFixed(1)} MB stay, ${(peak / 1e6).toFixed(1)} MB while it listened, ${(peak / 1e6 / (x.length / 16000)).toFixed(2)} for each second`);
  await is(`${h(SOUND)} 18F HEAR . DROP`, '0  ok', 'too short for a step: no text');
  const long = await say(`${h(SOUND)} 271001 HEAR`); check(/longer than 160 s/.test(long), 'too long: an error');
  const hidden = await say('DENSE'); check(/\?/.test(hidden), 'its own names are hidden');
  await say('HEX'); await say('0 DIARY-ON !'); let length = x.length, time = 0;
  for (const t of talks) { const a = Date.now(), r = (await say(`${h(t.at)} ${h(t.x.length)} HEAR TYPE`)).replace(/\s*ok$/, '').trim(); time += Date.now() - a; if (t === talks[0]) { check(r === heard, 'the same again'); console.log((await say('.LAPS')).replace(/^/gm, '     ')); continue; }
    const s = await said((await wanted([], t.x)).logits); length += t.x.length; [errors(t.text, r), errors(t.text, s), t.text.split(' ').length, errors(s, r)].forEach((n, i) => { words[i] += n; });
    if (r !== s) console.log('     here:  ' + r + '\n     there: ' + s); }
  if (many > 1) check(words[0] <= words[1] + words[2] * .01, `${talks.length} recordings, ${(length / 16000).toFixed(0)} s: ${words[0]} of ${words[2]} words wrong, ONNX Runtime ${words[1]}; ${words[3]} differ; ${(time / 1000).toFixed(0)} s here`);
  q.kill(); fs.rmSync(sock, { force: true }); process.exit(failed);
})();
