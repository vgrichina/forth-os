#!/usr/bin/env node
// forth/say.fth in the phone's commander on QEMU. After: node tools/words.js; phone/build.sh fake
// say.js [folder for the sounds]. What goes to the speaker is kept in memory, nothing is played.
// The samples must be those of synth() here, bit for bit. If tiny-eco is there, it must understand enough
const fs = require('fs'), path = require('path'), { phone, computer, sleep, until } = require('./phone.js'), { ears, errors } = require('./ears.js'), { pack, DIR } = require('../tools/words.js'), { put } = require('../tools/put.js');
process.chdir(path.join(__dirname, '..'));
const BASE = 0x40081000, TAPE = 0x1000000, RATE = 22050, SOURCE = fs.readFileSync('forth/say.fth', 'latin1'), folder = process.argv[2];
let failed = 0; const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'say', what); failed |= !ok; return ok; };
// the ten lines that SPEECH.md measured Chotu with
const LINES = [
  "The battery is at eighty percent.", "Wifi is connected, and the phone is warm.", "You have three new notes from this morning.", "Please say the name of the file you want to open.",
  "The camera is ready. Touch the screen to take a picture.", "Remember to buy bread and milk on the way home.", "I could not find that word, so nothing was changed.",
  "The old lighthouse keeper climbed the spiral stairs every evening.", "Rain is expected later today, but tomorrow will be sunny and dry.", "Good evening. Do you want to play a game of chess?"];
const WRONG = +process.env.WRONG || 40;         // of their words, at most

// --- the voice once more, in JavaScript: whole numbers, 1 is 2^24 ---
const Q = 2 ** 24, M = (a, b) => Math.floor(a * b / Q), tr = Math.trunc, T = {};
for (const l of SOURCE.match(/\d+ SIGNS:\n([^]*?)\nHEX/)[1].split('\n')) { const w = l.trim().split(/\s+/), n = w.slice(2, 17).map(Number); T[w[0]] = { ch: w[0], kind: w[1], dur: n[0], min: n[1], rank: n[2], tr: n[3], v: n.slice(4), next: w[17] }; }
function resonator(f, b) {
  const h = f * 2390, x = M(h, h), xx = M(x, x), half = Q - (x >> 1) + tr(xx / 24) - tr(M(xx, x) / 720) + tr(M(xx, xx) / 40320), c = 2 * M(half, half) - Q;
  const y = b * 2390, yy = M(y, y), r = Q - y + (yy >> 1) - tr(M(yy, y) / 6), C = -M(r, r), B = 2 * M(r, c); return { a: Q - B - C, B, C, r, p: 0, q: 0 };
}
const filter = (z, x) => { const y = Math.floor((z.a * x + z.B * z.p + z.C * z.q) / Q); z.q = z.p; z.p = y; return y; };
function parts(said, pace) {
  const A = [...said], out = [], V = c => T[c]?.kind === 'v'; let stress = 0;
  const after = i => { for (i++; A[i] === "'" || A[i] === '`'; i++); return A[i] || ''; }, last = i => { for (i++; i < A.length; i++) { if (',.?'.includes(A[i])) return true; if (A[i] === ' ' || V(A[i])) return false; } return true; };
  A.forEach((c, i) => {
    if (c === "'") stress = 2; if (c === '`') stress = 1; let s = T[c === '?' ? '.' : c]; if (!s) return; const x = after(i), v = V(c); let percent = 100;
    if (v) { percent = [62, 85, 100][stress]; if (x && 'ptkfsTSC'.includes(x)) percent = tr(percent * 80 / 100); if (last(i)) percent = tr(percent * 140 / 100); } else if (s.kind !== 'p' && T[x] && !'vp'.includes(T[x].kind)) percent = 75;
    for (; s; s = T[s.next]) if (s.ch !== '"' || V(x) || x && 'rlwy'.includes(x)) out.push({ ...s, n: Math.max(1, tr((tr((s.min + tr((s.dur - s.min) * percent / 100)) * 100 / pace) + 2) / 5)), stress: v ? stress : 0 });
    if (v) stress = 0; });
  return out;
}
function synth(said, pace = 100, pitch = 118) {
  const S = parts(said, pace), N = S.length, total = S.reduce((a, b) => a + b.n, 0), out = new Int16Array(total * 110);
  for (let i = N - 1; i >= 0; i--) S[i].v = S[i].v.map((x, k) => x || (k < 3 || k > 8 ? S[i + 1] ? S[i + 1].v[k] : k < 3 ? 500 + 1000 * k : 3000 : 0));
  const high = [[3400, 220], [4400, 270], [5400, 320], [6400, 350], [7400, 400], [8400, 500], [9500, 600]].map(a => resonator(...a)), low = [0, 0, 0, 0].map(() => ({ p: 0, q: 0 })), set = (i, f, b) => { const { p, q } = low[i]; low[i] = { ...resonator(f, b), p, q }; };
  let phase = 0, seed = 1, tone = pitch * 16, o = 0, at = 0, voiced = 0;
  S.forEach((b, i) => { const a = S[i - 1] || b, c = S[i + 1] || b;
    for (let j = 0; j < b.n; j++, at++) {
      const v = b.v.map((x, k) => { const loud = k > 5 ? 1 : 0; if (loud && k < 9 && b.kind === 'x' && b.n < 4) return x;
        const steps = w => Math.min(loud ? 3 : tr(Math.max(w.tr, b.tr) / 5), b.n >> 1), half = (u, w) => loud ? (u.v[k] + w.v[k]) >> 1 : u.v[k] + tr((w.v[k] - u.v[k]) * w.rank / (u.rank + w.rank || 1)), s = steps(a), e = steps(c);
        return j < s ? x + tr((half(a, b) - x) * (s - j) / s) : j >= b.n - e ? x + tr((half(b, c) - x) * (j + 1 - b.n + e) / (e + 1)) : x; });
      const left = total - at, goal = pitch - tr(22 * at / total) + [0, 10, 26][b.stress] + (left < 130 ? tr((130 - left) * (/\?$/.test(said) ? 50 : -20) / 130) : 0);
      tone += (goal * 16 - tone) >> 3; const step = tr(tone * 4096 / RATE); for (let k = 0; k < 3; k++) set(k, v[k], v[k + 3]); set(3, v[9], v[10]); low[3].a = Q - low[3].r;
      for (let k = 0; k < 110; k++) {
        if ((phase += step) > 65535) { phase -= 65536; voiced = v[6]; } seed = (Math.imul(seed, 0x41C64E6D) + 0x3039) | 0; const noise = seed >> 18, open = phase < 39321, x = tr(phase * 4096 / 39321);
        let y = (open ? ((x * (8192 - 3 * x)) >> 12) * voiced : 0) + (((open ? noise : noise >> 1) * v[7]) >> 2); for (const z of [low[0], low[1], low[2], ...high]) y = filter(z, y);
        out[o++] = Math.max(-16383, Math.min(16383, M(y + 3 * filter(low[3], noise * v[8]), 131072))); } } });
  return out;
}
const wav = (f, x) => { const h = Buffer.alloc(44); h.write('RIFF'); h.writeUInt32LE(36 + 2 * x.length, 4); h.write('WAVEfmt ', 8); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22); h.writeUInt32LE(RATE, 24); h.writeUInt32LE(2 * RATE, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34); h.write('data', 36); h.writeUInt32LE(2 * x.length, 40); fs.writeFileSync(f, Buffer.concat([h, Buffer.from(x.buffer)])); };

if (require.main === module) (async () => {
  const p = phone('say', 'build/nc-fake.bin', 'build/nc-fake.rd'), c = computer(p); let count;
  const screen = () => p.read(BASE + 0x118000, 4000).filter((_, i) => !(i & 1)).toString('latin1');
  const type = async (s, ms = 60000) => { await c.type(s + '\r'); await until(() => / ok\r\n$|  ?\? *(line \d+ *)?\r\n/.test(c.heard()), ms); return c.heard().replace(/\r/g, ''); };
  const heard = async s => (await type(s)).split('\n').slice(1).join('\n').replace(/\n? ok\n$/, '').trim(), number = async s => +(await heard(`DECIMAL ${s} .`));
  const tape = () => { const b = p.read(BASE + TAPE, p.get(count)); return Int16Array.from({ length: b.length / 2 }, (_, i) => b.readInt16LE(2 * i)); };
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201); await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    if (!await until(() => /10Quit/.test(screen()), 20000)) throw Error('no commander'); await sleep(500);
    for (const l of ["HEX VARIABLE TAPE#  VARIABLE SLOW  VARIABLE BROKEN  ' PCM CONSTANT PCM0", ': TAPED 2DUP 1000000 TAPE# @ + SWAP MOVE DUP TAPE# +! ;', ': PCM BROKEN @ IF S" broken" ERROR THEN TAPED SLOW @ IF PCM0 EXECUTE ELSE 2DROP THEN ;', 'INCLUDE /sys/say.fth', ': TAPE 0 TAPE# ! ;']) { const h = await type(l); if (!/ ok\n$/.test(h)) throw Error(h); }
    count = BASE + await number('TAPE#'); const depth = await heard('DECIMAL SP@ .');

    // --- the samples
    const ear = await ears(), talk = await ears(path.join(__dirname, '../build/speech/eco-talk')), wrong = [0, 0]; let top = 0, sound = 0, busy = 0, n = 0, total = 0;
    const said = async line => { await type('TAPE'); const t = Date.now(), h = await type(line); if (!/ ok\n$/.test(h)) throw Error(h); busy += Date.now() - t; const x = tape(); sound += x.length / RATE * 1000; top = x.reduce((a, b) => Math.max(a, Math.abs(b)), top); return x; };
    const equal = (a, b) => a.length === b.length && a.every((x, i) => x === b[i]);
    for (const l of LINES) {
      const x = await said('SAY: ' + l), seen = []; if (folder) wav(`${folder}/say-${++n}.wav`, x); const plain = l.toLowerCase().replace(/[^a-z' ]/g, ''); total += plain.split(' ').length;
      for (const [i, e] of [ear, talk].entries()) if (e) { const t = await e(Float32Array.from(x, v => v / 32768), RATE); wrong[i] += errors(plain, t); seen.push(t); } if (process.env.T) console.log('    ', l, '|', seen.join(' | ')); }
    const all = Object.keys(T).filter(k => /[a-zA-Z@13579]/.test(k));
    for (const [s, pace, pitch] of [["h@l'7 w'Rld.", 100, 118], ["iz D@ b'axR`E f'Ul?", 100, 118], ["D@ kw'ik br'5n f'oks J'umps `7vR D@ l'1zE d'cg, D'en sl'Eps.", 100, 118], ["pr'ES@r v'iZ@n T'iN Tw'cr C'9s", 170, 90], [all.join(''), 60, 200], [all.reverse().join("'"), 100, 300]]) {
      await type(`DECIMAL ${pace} SAY-PACE ! ${pitch} SAY-PITCH !`); const a = await said(`S" ${s}" SAY-SOUNDS`); check(equal(a, synth(s, pace, pitch)), `${s}: ${a.length} samples as in JavaScript`); }
    await type('DECIMAL 100 SAY-PACE ! 118 SAY-PITCH !'); check(top < 16383, `at most ${top}, so nothing is cut: 16384 is what TUNE plays`);
    console.log(`     ${(sound / busy).toFixed(1)} times as fast as it sounds, here`);
    if (ear) check(wrong[0] <= WRONG, `tiny-eco gets ${wrong[0]} of ${total} words wrong` + (talk ? `, its other version ${wrong[1]}` : '')); else console.log('     no tiny-eco here');

    // --- to stop it, and what is left then
    const quiet = async () => await number('SOUND-LIVE @') === 0, LONG = LINES.slice(0, 3).join(' '), full = await said('SAY: ' + LONG).then(x => x.length), part = () => { const n = tape().length; return n > 5000 && n < full * .8; };
    await type('TAPE  1 SLOW !'); await c.type(`SAY: ${LONG}\r`); await sleep(1500); const t0 = Date.now(); await c.type('HUSH\r'); await until(() => (c.heard().match(/ ok\r\n/g) || []).length > 1, 5000);
    check(part() && await quiet(), `HUSH stops it after ${Date.now() - t0} ms, the speaker is off`);
    await type('TAPE'); await c.type(`SAY: ${LONG}\r`); await sleep(1500); await c.event(0x120); await c.type('TYPE-IN x\r'); await sleep(1500); await type('DROP'); check(part() && await quiet(), 'so does a key');
    await type('0 SLOW !  1 BROKEN !'); check(/broken/.test(await type('SAY: hello')) && await quiet(), 'an error switches the speaker off'); await type('0 BROKEN !');
    await type('SOUND-ON DROP'); await type('SAY: hello'); check(await number('SOUND-LIVE @') !== 0, 'a speaker that was on stays on'); await type('SOUND-OFF');
    await type('WRITE /t.txt Hello world.'); const f = await said('READ-OUT /t.txt'), g = await said('SAY: Hello world.'); check(f.length > 1e4 && equal(f, g), 'a file sounds as its text');
    check(await heard('DECIMAL SP@ .') === depth, 'the stack is as before');

    // --- from text to sounds: UTTER only shows them
    const open = SOURCE.replace('S" SAY-PACE" FIND !', 'DROP'); p.write(BASE + 0x1800000, Buffer.from(open, 'latin1')); if (!/ ok\n$/.test(await type(`HEX 1800000 ${open.length.toString(16)} EVALUATE`))) throw Error('the words do not stay');   // its inner words, too
    await type(': SHOWN SAID SAID# @ TYPE CR ;'); await type("' SHOWN ' UTTER REPLACE"); const shown = async l => (await heard('SAY: ' + l)).split('\n').join(' ');
    for (const [l, want] of [
      ['The cat sat on the apple.', "D@ k'at s'at `cn DE 'ap@l."], ['I have 3,141 files, 85% full', "'3 hav Tr'E T'5z@nd w'un h'undr@d f'crxE w'un f'3lz, '1xE f'3v p@rs'ent f'Vl."],
      ['/notes/NOTE07.WAV', "sl'aS n'7ts sl'aS n'7t z'ir7 s'ev@n d'ot d'ubly`U '1 v'E."], ['init.fth', "in'it d'ot 'ef t'E '1C."], ["It's 10:30. Is it? Yes!", "its t'en T'RxE. iz it? y'es."],
      ['-5 dB, 0.25', "m'3n@s f'3v d'E b'E, z'ir7 p'9nt t'U f'3v."], ['====== forthOs ======', "f'crT 'os."], ['12345678901 100 999 0', "w'un t'U Tr'E f'cr f'3v s'iks s'ev@n '1t n'3n z'ir7 w'un w'un h'undr@d n'3n h'undr@d n'3ndE n'3n z'ir7."],
      ['1000000 2026 017', "w'un m'ily@n t'U T'5z@nd tw'entE s'iks z'ir7 w'un s'ev@n."], ['A4 a GHTK ... x-y (so)', "'1 f'cr @ J'E '1C t'E k'1. 'eks w'3, s`7."], ['blorfing', "bl'crfiN."], ['...', '']]) {
      const got = await shown(l); check(got === want, `${JSON.stringify(l)}: ${got}` + (got === want ? '' : '\n     not ' + want)); }
    const { all: known } = pack(...['us_gold', 'us_silver'].map(f => JSON.parse(fs.readFileSync(`${DIR}/${f}.json`)))), words = [...known].filter(([w], i) => i % 431 === 7 && w !== 'the'), bad = [];
    for (let i = 0; i < words.length; i += 8) { const w = words.slice(i, i + 8), got = (await shown(w.map(x => x[0]).join(' '))).replace(/\.$/, '').split(' '); w.forEach(([x, s], j) => got[j] === s || bad.push(`${x} ${s} ${got[j]}`)); }
    check(!bad.length, `${words.length} words from all over the ${known.size} of the dictionary ${bad.slice(0, 5).join(', ')}`);
    // no folder /say on the disk: then from the store, and without that by rules
    await type('HEX 0 WD ! S" say" FOUND E5 SWAP C! SAVE-DIR'); const h = await type('OPEN-WORDS WORDS-AT @ .'); check(/\n?0  ok\n$/.test(h), 'no folder /say is no error' + (/0  ok\n$/.test(h) ? '' : ': ' + h));
    let n0 = c.heard().length; await put('words', fs.readFileSync(DIR + '/words.bin'), { send: b => c.feed(b), heard: () => { const h = c.heard().slice(n0); n0 += h.length; return h; } });
    await type('OPEN-WORDS'); const kept = await shown('nation lighthouse'); check(kept === "n'1S@n l'3th`5s.", `the dictionary from the store: ${kept}`);
    await type('0 WORDS-AT !'); const alone = await shown('nation apple 12'); check(alone === "n'1S@n 'ap@l tw'elv." || /^\S+ \S+ \S+$/.test(alone), `without the dictionary: ${alone}`);
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
module.exports = { synth };
