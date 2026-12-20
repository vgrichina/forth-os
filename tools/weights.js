#!/usr/bin/env node
// The numbers of a neural network, from its ONNX file into one that forth/nn.fth uses where it lies in memory
//   weights.js net.onnx out.bin [float]     "float": a pattern of names whose matrices stay floats
//   weights.js net.onnx                     what is in it
//   weights.js check out.bin                whether it is whole, and what it says of itself
// The file must be one of KNOWN, by its checksum. Weights do not go into git.
//
//   0   "FWTS", 2 (of this format), how many tensors, the file's size; 10: SHA-256 of the file, taken with 0s here;
//   30  name, 20 hex bytes; 50  version, 10; 60  languages, 10, as "en uk ru"; 70  "hear" or "speak", 10; 0s behind each
//   80  SHA-256 of the ONNX file; A0 to C0: 0
//   C0  for each 20 hex bytes: name's hash, kind, rows, columns, where, where the scales are, 0, 0   ("where": from the start)
//   then the numbers, each tensor at a multiple of 40 hex, filled up with 0s
// Kind 0: float32, row after row, each filled up with 0s to a multiple of 4. Kind 1: int8, -127 to 127, row after row, and a
// float scale for each: weight = number * scale. How the matrix words want them in memory is their business, see
// PACK-WEIGHTS. Kind 2: "rows" texts, each with its length before. A matrix has a row for each number that comes out.
// A convolution over more than one place is floats: a row for each place, with a number for each channel.
// Besides the network: front end (mel.*), the turn from one step of time to the next (rotary), the pieces of words
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const TYPES = { 1: 'float', 2: 'u8', 3: 'i8', 6: 'i32', 7: 'i64', 9: 'bool', 10: 'f16', 11: 'f64' };

// --- protobuf: tags, varints, lengths ---
function fields(b) {                   // [[field, value]]
  const out = []; let p = 0;
  const v = () => { let r = 0n, s = 0n, c; do { c = b[p++]; r |= BigInt(c & 127) << s; s += 7n; } while (c & 128); return r; };
  while (p < b.length) {
    const t = Number(v()), w = t & 7; let x;
    if (w === 0) x = Number(BigInt.asIntN(64, v())); else if (w === 2) { const n = Number(v()); x = b.subarray(p, p += n); } else if (w === 5) { x = b.readFloatLE(p); p += 4; } else if (w === 1) { x = b.readDoubleLE(p); p += 8; } else throw Error('wire type ' + w);
    out.push([t >> 3, x]); }
  return out;
}
const all = (f, n) => f.filter(x => x[0] === n).map(x => x[1]), str = x => x === undefined ? '' : x.toString();
const ints = l => l.flatMap(x => { if (typeof x === 'number') return [x]; const r = []; for (let p = 0; p < x.length;) { let v = 0n, s = 0n, c; do { c = x[p++]; v |= BigInt(c & 127) << s; s += 7n; } while (c & 128); r.push(Number(BigInt.asIntN(64, v))); } return r; });
function tensor(b) {
  const f = fields(b), type = TYPES[all(f, 2)[0]], raw = all(f, 9)[0], n = { float: 4, f16: 2, f64: 8, i8: 1, u8: 1, i32: 4, i64: 8 }[type];
  const get = { float: i => raw.readFloatLE(i), f64: i => raw.readDoubleLE(i), i8: i => raw.readInt8(i), u8: i => raw[i], i32: i => raw.readInt32LE(i), i64: i => Number(raw.readBigInt64LE(i)), f16: i => { const h = raw.readUInt16LE(i), e = h >> 10 & 31, m = h & 1023; return (h >> 15 ? -1 : 1) * (e ? e === 31 ? Infinity : 2 ** (e - 15) * (1 + m / 1024) : m * 2 ** -24); } }[type];
  return { name: str(all(f, 8)[0]), dims: ints(all(f, 1)), type, get data() { if (!raw) { const l = all(f, 4)[0]; return typeof l === 'object' ? Float64Array.from({ length: l.length / 4 }, (_, i) => l.readFloatLE(4 * i)) : Float64Array.from(all(f, 4)); } return Float64Array.from({ length: raw.length / n }, (_, i) => get(i * n)); } };
}
const attribute = b => { const f = fields(b), one = k => all(f, k)[0]; return [str(one(1)), all(f, 8).length ? ints(all(f, 8)) : one(3) ?? one(2) ?? (one(4) && str(one(4))) ?? (one(5) && tensor(one(5))) ?? 0]; };
function onnx(file) {
  const f = fields(all(fields(file), 7)[0]);
  return { nodes: all(f, 1).map(n => { const g = fields(n); return { in: all(g, 1).map(str), out: all(g, 2).map(str), name: str(all(g, 3)[0]), op: str(all(g, 4)[0]), attrs: Object.fromEntries(all(g, 5).map(attribute)) }; }), weights: new Map(all(f, 5).map(tensor).map(t => [t.name, t])) };
}

// --- tensors by the names of the layers that use them ---
const layer = n => n.name.replace(/^\//, '').replace(/\/(MatMul|Gemm|Conv|LayerNormalization)(_\d+)?$/, '').replace(/\//g, '.');
function tensors({ nodes, weights }) {
  const out = new Map(), put = (name, rows, cols, data, matrix) => { for (let i = 2, n = name; ; n = `${name}.${i++}`) if (!out.has(n)) { out.set(n, { name: n, rows, cols, data, matrix }); return n; } }, used = new Set(), W = x => { const w = weights.get(x); if (w) used.add(x); return w; };
  const user = new Map(); for (const n of nodes) for (const i of n.in) user.set(i, [...user.get(i) || [], n]);
  for (const n of nodes) {
    const name = layer(n), w = n.in.map(W);
    if ((n.op === 'MatMul' || n.op === 'Gemm') && w[1]) {
      const [a, b] = w[1].dims, d = w[1].data, turn = !(n.op === 'Gemm' && n.attrs.transB), rows = turn ? b : a, cols = turn ? a : b;
      const m = put(name, rows, cols, turn ? Float64Array.from({ length: a * b }, (_, i) => d[(i % a) * b + Math.floor(i / a)]) : d, true);
      const add = (user.get(n.out[0]) || []).find(u => u.op === 'Add'), bias = w[2] || add && add.in.map(W).find(x => x && x.dims.at(-1) === rows && x.data.length === rows); if (bias) put(m + '.bias', 1, rows, bias.data);
    } else if (n.op === 'Conv' && w[1]) {
      const [o, each, ...k] = w[1].dims, places = k.reduce((x, y) => x * y, 1), d = w[1].data; if (places > 1 && each > 1) throw Error(name + ': such a convolution is not known');
      const m = places > 1 ? put(name, places, o, Float64Array.from({ length: o * places }, (_, i) => d[i % o * places + Math.floor(i / o)])) : put(name, o, each, d, true); if (w[2]) put(m + '.bias', 1, o, w[2].data);
    } else if (n.op === 'LayerNormalization') { put(name + '.weight', 1, w[1].data.length, w[1].data); if (w[2]) put(name + '.bias', 1, w[2].data.length, w[2].data); }
    else if (/^(GRU|LSTM)$/.test(n.op)) ['W', 'R', 'B'].forEach((k, i) => { const t = w[i + 1]; if (t) put(`${name}.${k}`, t.dims[0] * t.dims[1], t.dims[2] || 1, t.data, k !== 'B'); });
  }
  for (const [n, t] of weights) if (!used.has(n) || !/^(MatMul|Gemm|Conv|LayerNormalization|GRU|LSTM|Add)$/.test((user.get(n) || [{}])[0].op)) if (t.type === 'float' && t.data.length > 1) put(n, t.dims.length > 1 ? t.dims[0] : 1, t.data.length / (t.dims.length > 1 ? t.dims[0] : 1), t.data);
  return [...out.values()];
}
const up = (n, k) => Math.ceil(n / k) * k;
function small(t) {                     // int8
  const scales = new Float32Array(t.rows), data = new Int8Array(t.rows * t.cols);
  for (let r = 0; r < t.rows; r++) {
    const row = t.data.subarray(r * t.cols, (r + 1) * t.cols), s = scales[r] = row.reduce((m, x) => Math.max(m, Math.abs(x)), 0) / 127 || 1;
    row.forEach((x, c) => { data[r * t.cols + c] = Math.max(-127, Math.min(127, Math.round(x / s))); }); }
  return { data, scales };
}
function filled(t) {                    // floats
  const n = up(t.cols, 4), data = new Float32Array(t.rows * n); for (let r = 0; r < t.rows; r++) data.set(t.data.subarray(r * t.cols, (r + 1) * t.cols), r * n); return { data };
}
const texts = l => ({ data: Buffer.concat(l.map(s => { const b = Buffer.from(s); return Buffer.from([b.length, ...b]); })) });

// --- what goes with a network and is not in its file ---
const table = (name, rows, cols, f) => ({ name, rows, cols, data: Float64Array.from({ length: rows * cols }, (_, i) => f(Math.floor(i / cols), i % cols)) });
function mel({ bands, window, fft, rate, log }) { // a frame: samples * window, FFT by halves (see FFT-STEP), powers * bank, logarithm
  const top = log(rate / 2), P = Array.from({ length: bands + 2 }, (_, i) => log.back(top * i / (bands + 1))), hz = rate / fft, stages = Math.log2(fft);
  return [table('mel.window', 1, window, (_, i) => .5 - .5 * Math.cos(2 * Math.PI * i / window)),
    table('mel.bank', bands, fft / 2 + 1, (m, k) => Math.max(0, Math.min((k * hz - P[m]) / (P[m + 1] - P[m]), (P[m + 2] - k * hz) / (P[m + 2] - P[m + 1])))),
    table('mel.turns', stages, fft, (s, i) => { const q = 2 * Math.PI * ((i >> 1) >> s << s) / fft; return i & 1 ? -Math.sin(q) : Math.cos(q); })];
}
const htk = f => 2595 * Math.log10(1 + f / 700); htk.back = m => 700 * (10 ** (m / 2595) - 1);
const rotary = n => table('rotary', 1, n, (_, i) => { const q = 10000 ** -((i & -2) / n); return i & 1 ? Math.sin(q) : Math.cos(q); });
// the columns come as channels of places; our convolutions leave places of channels
const flattened = (t, channels) => { const places = t.cols / channels, d = t.data; return { ...t, data: d.map((_, i) => { const c = i % t.cols; return d[i - c + c % channels * places + Math.floor(c / channels)]; }) }; };
function eco(list, dir) {
  const get = n => list.find(t => t.name === n), mean = get('encoder.mean').data, std = get('encoder.std').data;
  return [...list.filter(t => !/^encoder\.(mean|std)$|^attention/.test(t.name)).map(t => t.name === 'encoder.sub.out' ? flattened(t, 64) : t), ...mel({ bands: 80, window: 400, fft: 512, rate: 16000, log: htk }),
    table('mel.mul', 1, 80, (_, i) => 1 / std[i]), table('mel.add', 1, 80, (_, i) => -mean[i] / std[i]), rotary(40),
    { name: 'pieces', texts: JSON.parse(fs.readFileSync(path.join(dir, 'model.json'))).pieces.map(p => p.replace(/▁/g, ' ')) }];
}
const HEAD = 192, sha = b => crypto.createHash('sha256').update(b).digest();
const hash = s => { let h = 5381; for (const c of Buffer.from(s)) h = (Math.imul(h, 33) + c) >>> 0; return h; };
function file(list, sum, about, float) {
  const parts = [], head = Buffer.alloc(HEAD + 32 * list.length), seen = new Map(); let at = up(head.length, 64);
  const put = a => { const b = Buffer.from(a.buffer, a.byteOffset, a.byteLength), where = at; parts.push(b, Buffer.alloc(up(b.length, 64) - b.length)); at += up(b.length, 64); return where; };
  head.write('FWTS'); head.writeUInt32LE(2, 4); head.writeUInt32LE(list.length, 8); sum.copy(head, 128);
  [[about.name, 48, 32], [about.version, 80, 16], [about.languages, 96, 16], [about.kind, 112, 16]].forEach(([s, p, n]) => { if (Buffer.byteLength(s) > n) throw Error('too long: ' + s); head.write(s, p); }); parts.push(Buffer.alloc(at - head.length));
  list.forEach((t, i) => { const h = hash(t.name); if (seen.has(h)) throw Error(`${t.name} and ${seen.get(h)} have the same hash`); seen.set(h, t.name);
    const kind = t.texts ? 2 : t.matrix && !(float && float.test(t.name)) ? 1 : 0, p = [filled, small, t => texts(t.texts)][kind](t);
    [h, kind, t.texts ? t.texts.length : t.rows, t.texts ? 1 : t.cols, put(p.data), p.scales ? put(p.scales) : 0].forEach((x, k) => head.writeUInt32LE(x, HEAD + 32 * i + 4 * k)); });
  const all = Buffer.concat([head, ...parts]); all.writeUInt32LE(all.length, 12); sha(all).copy(all, 16); return all;
}
function check(b) {                     // what a file says of itself, if it is whole
  const c = Buffer.from(b), s = (p, n) => b.toString('utf8', p, p + n).replace(/\0+$/, ''); c.fill(0, 16, 48);
  if (s(0, 4) !== 'FWTS' || b.readUInt32LE(4) !== 2 || b.readUInt32LE(12) !== b.length || !sha(c).equals(b.subarray(16, 48))) return null;
  return { name: s(48, 32), version: s(80, 16), languages: s(96, 16), kind: s(112, 16), tensors: b.readUInt32LE(8), size: b.length };
}
const KNOWN = { '9c4fc35e5c31869654cbe539b70873278b15558febe378f94a860e0189fadc54': { name: 'tiny-eco', version: '1', languages: 'en', kind: 'hear', more: eco } };
module.exports = { onnx, tensors, mel, file, check, hash, KNOWN };
if (require.main === module && process.argv[2] === 'check') console.log(check(fs.readFileSync(process.argv[3])) || 'broken');
else if (require.main === module) {
  const [from, to, float] = process.argv.slice(2), b = fs.readFileSync(from), sum = sha(b), about = KNOWN[sum.toString('hex')], raw = tensors(onnx(b)), list = about?.more ? about.more(raw, path.dirname(from)) : raw;
  if (!to) { for (const t of list) console.log(`${t.texts ? 'texts ' + t.texts.length : `${t.matrix ? 'matrix' : 'floats'} ${t.rows} x ${t.cols}`}`.padEnd(22), t.name); console.log(sum.toString('hex')); process.exit(); }
  if (!about) { console.error(`${from} is not a file we know: ${sum.toString('hex')}`); process.exit(1); }
  const f = file(list, sum, about, float && RegExp(float)); fs.writeFileSync(to, f); console.log(`${to}: ${f.length} bytes, ${list.length} tensors, ${about.name}`);
}
