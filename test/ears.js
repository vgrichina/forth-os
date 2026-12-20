// ears.js: what the small network tiny-eco makes of a sound, on this computer, see SPEECH.md. For tests of forth/say.fth
//   const hear = await ears();   await hear(samples, rate) -> text     ears() is null if these are not there:
//   build/speech/eco/{tiny-eco.onnx,model.json}, and onnxruntime-node by npm in build/speech/node
const fs = require('fs'), path = require('path'), S = path.join(__dirname, '../build/speech');
const FFT = 512, HOP = 160, WIN = 400, MELS = 80;
function to16(x, rate) {               // to 16000 a second, windowed sinc; rate / 50 is whole
  const up = 320, dn = rate / 50, c = .95 * Math.min(1, up / dn), y = new Float32Array(Math.floor(x.length * up / dn));
  const K = Float64Array.from({ length: up * 40 }, (_, q) => { const d = (q / 40 | 0) / up + 20 - q % 40; return Math.abs(d) < 20 ? (.5 + .5 * Math.cos(Math.PI * d / 20)) * (d ? Math.sin(Math.PI * c * d) / (Math.PI * d) : c) : 0; });
  return y.map((_, i) => { const a = Math.floor(i * dn / up), f = i * dn % up; let s = 0; for (let j = 0; j < 40; j++) s += (x[a - 20 + j] || 0) * K[f * 40 + j]; return s; });
}
// the logarithm of 80 bands every 10 ms: tiny-eco's spec/READER.md, section 3
const hz = m => 700 * (10 ** (m / 2595) - 1), TOP = 2595 * Math.log10(1 + 8000 / 700), P = Array.from({ length: MELS + 2 }, (_, i) => hz(TOP * i / (MELS + 1)));
const BANK = Array.from({ length: MELS }, (_, m) => Array.from({ length: FFT / 2 + 1 }, (_, k) => Math.max(0, Math.min((k * 31.25 - P[m]) / (P[m + 1] - P[m]), (P[m + 2] - k * 31.25) / (P[m + 2] - P[m + 1])))));
function fft(re, im) {
  for (let i = 1, j = 0; i < FFT; i++) { let b = FFT >> 1; for (; j & b; b >>= 1) j ^= b; j ^= b; if (i < j) [re[i], re[j], im[i], im[j]] = [re[j], re[i], im[j], im[i]]; }
  for (let s = 2; s <= FFT; s *= 2) for (let j = 0; j < s / 2; j++) { const c = Math.cos(2 * Math.PI * j / s), d = -Math.sin(2 * Math.PI * j / s);
    for (let u = j; u < FFT; u += s) { const v = u + s / 2, p = re[v] * c - im[v] * d, q = re[v] * d + im[v] * c; re[v] = re[u] - p; im[v] = im[u] - q; re[u] += p; im[u] += q; } }
}
function mels(x) {
  const frames = 1 + Math.floor(x.length / HOP), data = new Float32Array(frames * MELS), at = i => x[i < 0 ? -i : i >= x.length ? 2 * x.length - 2 - i : i] || 0;
  for (let f = 0; f < frames; f++) {
    const re = new Float64Array(FFT), im = new Float64Array(FFT); for (let i = 0; i < WIN; i++) re[i] = at(f * HOP - WIN / 2 + i) * (.5 - .5 * Math.cos(2 * Math.PI * i / WIN)); fft(re, im);
    BANK.forEach((b, m) => { let s = 0; b.forEach((w, k) => { if (w) s += w * (re[k] ** 2 + im[k] ** 2); }); data[f * MELS + m] = Math.log(Math.max(s, 1e-10)); }); }
  return { data, frames };
}
function errors(want, got) {           // how many words are wrong, missing or too many
  const a = want.split(' ').filter(Boolean), b = got.split(' ').filter(Boolean); let d = [0, ...b.map((_, i) => i + 1)];
  a.forEach((w, i) => { const e = [i + 1]; b.forEach((v, j) => e.push(Math.min(d[j] + (w !== v), d[j + 1] + 1, e[j] + 1))); d = e; }); return d[b.length];
}
async function ears(dir = S + '/eco') {
  let ort, m; try { ort = require(S + '/node/node_modules/onnxruntime-node'); m = await ort.InferenceSession.create(dir + '/tiny-eco.onnx', { intraOpNumThreads: 1 }); } catch { return null; }
  const { pieces } = JSON.parse(fs.readFileSync(dir + '/model.json'));
  return async (x, rate) => {
    const y = to16(x, rate), quiet = new Float32Array(y.length + 9600); quiet.set(y, 4800); const e = mels(quiet);
    const { logits } = await m.run({ mel: new ort.Tensor('float32', e.data, [1, e.frames, MELS]) }), [, T, N] = logits.dims; let was = 0, out = '';
    for (let t = 0; t < T; t++) { let b = 0; for (let v = 1; v < N; v++) if (logits.data[t * N + v] > logits.data[t * N + b]) b = v; if (b > 1 && b !== was) out += pieces[b]; was = b; }
    return out.replace(/▁/g, ' ').trim(); };
}
module.exports = { ears, mels, to16, errors };
