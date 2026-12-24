#!/usr/bin/env node
// Voice notes, phone/voice.fth and forth/voice.fth, on the phone's commander in QEMU. After: phone/build.sh fake
// voice.js [folder for screenshots]. The drivers are the real adsp.fth, sound64.fth and mic.fth. Below them this
// script plays the ADSP: it answers its messages, says what the microphone hears and takes what the speaker gets.
// The codec is a row of registers. The sound is made up here; nothing is ever recorded.
const fs = require('fs'), zlib = require('zlib'), { phone, computer, sleep, until, STRIDE, FB } = require('./phone.js');
const { get } = require('../tools/get.js'), shots = process.argv[2];
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'voice', what, process.env.T ? process.uptime().toFixed(1) : ''); failed |= !ok; return ok; };
const BASE = 0x40081000, HEAP = 0x50000000, BOX = HEAP + 0x200000, TEXT = 0x1C00000;
const FAKE = `HEX
HEAP 200000 + PHYS CONSTANT ITS   VARIABLE ANSWERS#
: SEND2 ( a u -- ) ITS @ FF AND 8 LSHIFT ITS 1000 + + SWAP MOVE DSB 1 ITS +! DSB ;
: PACKET2 ( -- u ) ANSWERS# @ ITS 4 + @ = IF 0 ELSE ANSWERS# @ FF AND 8 LSHIFT ITS 20000 + + PACKET 40 MOVE 1 ANSWERS# +! 40 THEN ;
: HEAP2 709 HEAP 2 BLOCKS FORGET-MAP -1 ;   : YES2 -1 ;   : OK2 DROP -1 ;
: REG2 ( register part -- a ) DROP ITS 40000 + + ;
: PART@2 REG2 C@ ;   : PART!2 REG2 C! DSB ;   : BOOST2 DROP ;
' SEND2 ' CH-SEND REPLACE   ' PACKET2 ' CH-PACKET REPLACE   ' HEAP2 ' DSP-ON REPLACE`;
const FAKE2 = `' YES2 ' BUS-ON REPLACE ' YES2 ' CDC-ON REPLACE ' PART@2 ' PART@ REPLACE ' PART!2 ' PART! REPLACE
: SAID2 -1 ; ' SAID2 ' ]SL-OK REPLACE ' SAID2 ' ]SL REPLACE ' BOOST2 ' BOOST REPLACE`;

// the ADSP. hears(i) is sample i at 48000 a second; pace: how much faster than real time
function adsp(p) {
  const d = { hears: () => 0, pace: 1, at: 0, reads: [], plays: [], played: [], log: [], mute: false, stop() { clearInterval(t); } };
  let sent = 0, answers = 0, map = 0, maps = {}, t0 = 0, n = 0, eos = false, playing = 0, recording = false;
  const answer = (opcode, token, ...cells) => {
    const b = Buffer.alloc(64); b[0] = 0x50; b.writeUInt32LE(token >>> 0, 12); b.writeUInt32LE(opcode, 16);
    cells.forEach((x, i) => b.writeUInt32LE(x >>> 0, 20 + i * 4)); p.write(BOX + 0x20000 + (answers & 255) * 256, b); p.put(BOX + 4, ++answers); };
  const ms = () => Number(process.hrtime.bigint()) / 1e6;
  const tick = () => {
    for (const now = p.get(BOX); sent < now && now - sent < 256; sent++) {
      const m = p.read(BOX + 0x1000 + (sent & 255) * 256, 256), token = m.readUInt32LE(12), op = m.readUInt32LE(16), c = i => m.readUInt32LE(20 + 4 * i), o = op.toString(16);
      if (d.inspect) d.inspect(m, op);
      if (op === 0x10328 && d.reject === c(5)) { answer(0x110e8, token, op, 1); continue; }
      if (o !== '10dac' && o !== '10dab') d.log.push(o);
      if (o === '10dac') { if (!maps[c(2)] || c(0) < maps[c(2)][0] || c(0) + c(3) > maps[c(2)][0] + maps[c(2)][1]) d.log.push('BAD read'); d.reads.push([c(0), c(3), c(4)]); }
      else if (o === '10dab') { const b = p.read(c(0) + HEAP - 0x50000000, c(3)); d.plays.push([c(0), c(2)]); if (!playing) playing = ms();
        for (let i = 0; i < b.length; i += 2) d.played.push(b.readInt16LE(i)); }
      else if (o === '10bdb') eos = true;
      else if (o === '10d92') { maps[++map] = [c(2), c(4)]; answer(0x10d93, token, map); }
      else if (o === '10326') answer(0x10329, token, 0, 5);
      else {
        if (o === '10daa') { if (m.readUInt16LE(6) === 0x201 || m.readUInt16LE(10) === 0x201) { recording = true; t0 = ms(); n = 0; d.at = 0; } else playing = 0; }
        if (o === '10bcd') { if (m.readUInt16LE(6) === 0x201 || m.readUInt16LE(10) === 0x201) { recording = false; d.reads = []; } else d.plays = []; }
        answer(0x110e8, token, op, 0); } }
    while (recording && !d.mute && d.reads.length && (ms() - t0) * 96 * d.pace >= n + d.reads[0][1]) {
      const [at, u] = d.reads.shift(), b = Buffer.alloc(u), on = d.on();
      for (let i = 0; i < u; i += 2) b.writeInt16LE(on ? Math.max(-32768, Math.min(32767, Math.round(d.hears(d.at++)))) : 0, i);
      p.write(at, b); n += u; answer(0x10d9a, 0, 0, at, 0, 0, u, 0); }
    while (playing && d.plays.length && ms() - playing >= 21 / d.pace) { const [, h] = d.plays.shift(); playing = Math.max(playing + 21 / d.pace, ms() - 200); answer(0x10d99, 0, 0, 0, h, 0); }
    if (!d.plays.length) { if (eos) { eos = false; answer(0x10c1c, 0); } playing = 0; } };
  const reg = r => p.read(BOX + 0x40000 + r, 1)[0];
  d.on = () => !!((reg(0x4a) & 3) && (reg(0x12b) & 0x80) && (reg(0x30a) & 1)); d.off = () => !(reg(0x4a) & 3) && !(reg(0x12b) & 0x80) && !reg(0x30a) && !recording;
  const t = setInterval(() => { try { tick(); } catch (e) { d.log.push('BAD ' + e.message); } }, 1);
  return d;
}

const strength = (x, hz, rate, from, n) => { let s = 0, c = 0, w = 0; for (let i = 0; i < n; i++) { const h = .5 - .5 * Math.cos(2 * Math.PI * i / n), a = 2 * Math.PI * hz * i / rate; w += h; s += h * x[from + i] * Math.sin(a); c += h * x[from + i] * Math.cos(a); } return 2 * Math.hypot(s, c) / w; };
const rms = (x, from, n) => { let m = 0, s = 0; for (let i = from; i < from + n; i++) m += x[i] / n; for (let i = from; i < from + n; i++) s += (x[i] - m) ** 2 / n; return Math.sqrt(s); };
const dB = x => 20 * Math.log10(Math.max(x, 1e-6));
const wav = b => Array.from({ length: (b.length - 44) >> 1 }, (_, i) => b.readInt16LE(44 + i * 2));

if (require.main === module) (async () => {
  process.chdir(__dirname + '/..');
  const p = phone('voice', 'build/nc-fake.bin', 'build/nc-fake.rd'), c = computer(p); let d, fingers;
  const screen = () => { const v = p.read(BASE + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += String.fromCharCode(v[i * 2]) + (i % 80 === 79 ? '\n' : ''); return s; };
  const say = async (s, ms = 5000) => { await c.type(s + '\r'); await until(() => / (ok|\.\.)\r\n$|\?[^\n]*\r\n$/.test(c.heard()), ms); return c.heard().replace(/\r/g, ''); };
  const number = async s => { const h = await say(`DECIMAL ${s} .`), m = h.match(/\n(-?\d+) /); if (!m) throw Error(s + ': ' + JSON.stringify(h)); return +m[1]; };
  const load = async (name, text) => { p.write(BASE + TEXT, Buffer.from(text, 'latin1')); const h = await say(`HEX ${TEXT.toString(16)} ${text.length.toString(16)} ${name ? `S" ${name}" WRITE-FILE` : 'EVALUATE'}`); if (!/ ok/.test(h)) throw Error(name + h); };
  const tap = async (col, line, ms = 120) => { const b = Buffer.from([1, 0, 0, 0, 0, 0, 0]); b.writeUInt16LE(1079 - line * 43 - 20, 1); b.writeUInt16LE(col * 24 + 12, 3); p.write(fingers, b); await sleep(ms); p.write(fingers, Buffer.from([0])); await sleep(ms); };
  const shows = (re, ms = 8000) => until(async () => { await sleep(20); return re.test(screen()); }, ms);
  const shot = name => { if (!shots) return; const b = p.read(FB, STRIDE * 1920), o = Buffer.alloc((1920 * 3 + 1) * 1080);
    for (let y = 0; y < 1080; y++) for (let x = 0; x < 1920; x++) o.writeUIntBE(b.readUIntLE(x * STRIDE + (1079 - y) * 3, 3), y * 5761 + 1 + x * 3, 3);
    const part = (t, b) => { const l = Buffer.alloc(4), e = Buffer.alloc(4), d = Buffer.concat([Buffer.from(t), b]); l.writeUInt32BE(b.length); e.writeUInt32BE(zlib.crc32(d)); return Buffer.concat([l, d, e]); };
    const h = Buffer.alloc(13); h.writeUInt32BE(1920, 0); h.writeUInt32BE(1080, 4); h[8] = 8; h[9] = 2;
    fs.writeFileSync(`${shots}/${name}.png`, Buffer.concat([Buffer.from('\x89PNG\r\n\x1a\n', 'latin1'), part('IHDR', h), part('IDAT', zlib.deflateSync(o)), part('IEND', Buffer.alloc(0))])); };
  // a typed INCLUDE keeps its words, a tap in the panels forgets them; so this forgets them, too
  const start = async () => { await say('HEX WERE @ DP ! WERE 4 + @ LATEST ! -1 SEEN !'); await c.type('TYPE-IN INCLUDE /voice.fth\r'); await until(() => / ok/.test(c.heard()), 3000); return shows(/VOICE NOTES[^]*tap to record/); };
  const back = async () => { const ok = await shows(/Press any key/); await c.type('TYPE-IN \r'); await until(() => / ok/.test(c.heard()), 3000); await shows(/10Quit/); return ok; };
  const button = () => tap(14, 7), fetch = (path, n = 0) =>
    get(path, async s => { n = 0; await c.type(s + '\r'); }, () => { const h = c.heard().slice(n); n += h.length; return h; });
  const note = async i => p.read(BASE + 0x1800000, 44 + 2 * await number(`${i} LOAD-NOTE`));      // faster than fetch
  const record = async (hears, ms, pace = 1) => { d.hears = hears; d.pace = pace; await button(); if (!await shows(/RECORDING/)) throw Error('does not record\n' + screen() + d.log); await sleep(ms); await button(); await shows(/VOICE NOTES[^]*saved/); };
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    if (!await shows(/10Quit/, 15000)) throw Error('no commander\n' + screen()); await sleep(500);
    p.put(BOX, 0); p.put(BOX + 4, 0);
    const f = n => fs.readFileSync(`forth/${n}.fth`, 'latin1');
    await load('', f('adsp').replace('15000000 CONSTANT HEAP', HEAP.toString(16) + ' CONSTANT HEAP') + '\n' + FAKE); await say('HEAP2 DROP 0 HEAP 200000 + PHYS ! 0 HEAP 200004 + PHYS ! HEAP 240000 + PHYS 1000 ERASE');
    d = adsp(p); await load('', f('sound64') + '\n' + FAKE2); await load('', f('mic'));
    // The radio submits compressed audio on the same mapped ring as PCM.
    // A later RING definition (e.g. the GPU's) must not change that mapping.
    const packets = [];
    d.inspect = (m, op) => packets.push({op, m: Buffer.from(m)});
    await say('HEX 1177F000 CONSTANT RING  -17 LOUD ! SOUND-ON DROP');
    const cells = op => packets.filter(p => p.op === op).map(p => p.m);
    check(await number('MP3-ON') === -1, 'open limited MP3 stream');
    await say('HEX NOTE-AT 800 PCM PCM-END');
    const [cfg, enable] = cells(0x10328);
    check(cells(0x10326)[0].readUInt32LE(28) === 0x1070d &&
      cfg.readUInt16LE(2) === 128 && cfg.readUInt32LE(32) === 92 &&
      cfg.readUInt32LE(36) === 0x1070b && cfg.readUInt32LE(40) === 0x1070c &&
      cfg.readUInt32LE(44) === 80 && cfg.readUInt16LE(48) === 1 && cfg.readUInt16LE(50) === 1024 && cfg.readUInt16LE(52) === 512 &&
      enable.readUInt32LE(40) === 0x10c07 && enable.readUInt32LE(48) === 1 &&
      packets.findIndex(p => p.op === 0x10db3) > packets.findLastIndex(p => p.op === 0x10328),
      'mono MBDRC, quarter-scale threshold, double makeup and enable before decoder');
    check(cells(0x10d92)[0].readUInt32LE(28) === HEAP && cells(0x10dab)[0].readUInt32LE(20) === HEAP,
      'mapped and submitted the audio ring');
    for (const id of [0x1070c, 0x10c07]) {
      d.reject = id;
      check(/refused 66344 1 0  ok/.test(await say('DECIMAL MP3-ON .')) && await number('RING-ID @ PCM-LIVE @ OR COPP @ 1+ OR') === 0 &&
        cells(0x10db3).length === 1, 'refused limiter leaves no stream or mapping ' + id.toString(16));
    }
    d.reject = 0;
    check(await number('48000 1 PCM-ON') === -1 && cells(0x10326).at(-1).readUInt32LE(28) === 0x10312,
      'ordinary PCM still uses passthrough');
    await say('DECIMAL SOUND-OFF -16 LOUD !');
    d.inspect = null; d.played = [];
    await load('/sys/voice.fth', f('voice')); await load('/voice.fth', fs.readFileSync('phone/voice.fth', 'latin1'));
    fingers = parseInt((await say('HEX FINGERS ORIGIN + U. DECIMAL')).split('\n')[1], 16);
    await say(': YES -1 ; : CHIP S" LOOK-TAP" FIND @ LATEST @ >R LATEST ! S" LOOK" FIND R> LATEST ! 4 + @ [\'] YES OVER ! 0 SWAP 4 + ! ; CHIP');

    await say('HEX CREATE WERE 8 ALLOT HERE WERE ! LATEST @ WERE 4 + !');
    check(await start(), 'the app is there') || console.log(screen()); shot('1-empty');
    check(/no notes yet/.test(screen()) && d.off(), 'no notes, microphone off');
    // the machine code against the plain words: the same results
    const src = f('voice'); for (const n of ['S16@', 'ASR', 'WEIGHED', 'GAINED', 'UPWARDS']) await load('', 'HEX ' + src.match(new RegExp('^: ' + n + ' [^]*? ;\n', 'm'))[0].replace(': ', ': P-').replace(/ S16@/g, ' P-S16@').replace(/ ASR(?= ;|\n| OVER)/g, (x, i, t) => i < 8 ? x : ' P-ASR'));
    await load('', `HEX VARIABLE SEED 1234567 SEED ! VARIABLE OFF : RND SEED @ 41C64E6D * 3039 + DUP SEED ! ;
      CREATE SOME 1000 ALLOT : FILL-IT 400 FOR RND SOME R@ 1- 4 * + ! NEXT ; FILL-IT
      : SAME = 0= IF 1 OFF +! THEN ;
      : T 400 FOR SOME R@ + DUP S16@ SWAP P-S16@ SAME  RND RND 1F AND 2DUP ASR ROT ROT P-ASR SAME
        RND C ASR RND 7FFF AND 2DUP GAINED ROT ROT P-GAINED SAME
        SOME R@ 2* + DUP FILTER 2 CF WEIGHED SWAP FILTER 2 CF P-WEIGHED SAME  SOME R@ 2* + DUP FILTER 2 + 6 45 WEIGHED SWAP FILTER 2 + 6 45 P-WEIGHED SAME NEXT
        SOME 1000 ERASE  RND DUP CA8 SOME 1 UPWARDS CA8 SOME 100 + 1 P-UPWARDS  RND DUP 5 SOME 10 UPWARDS 5 SOME 100 + 10 P-UPWARDS
        100 FOR SOME R@ 1- + DUP C@ SWAP 100 + C@ SAME NEXT ; 0 OFF ! T`);
    check(await number('OFF @') === 0, 'machine code and plain Forth agree, 5376 times') || console.log(await number('OFF @'));
    const depth = await number('SP@');
    await say('256 VOICE-GAIN !');
    // a tone, as it is: 1000 Hz, 5000 steps, and DC
    d.hears = i => 700 + 5000 * Math.sin(2 * Math.PI * 1000 * i / 48000);
    await button(); check(await shows(/RECORDING/) && d.on(), 'a tap: red line, microphone on'); await sleep(2500); shot('2-recording');
    const live = await number('HAVE @'); check(live > 16000 && d.on(), `the prompt answers meanwhile: ${live} samples`);
    await button(); check(await shows(/saved/) && d.off(), 'a tap: saved, microphone off'); await sleep(200); shot('3-one-note');
    let b = await fetch('/notes/NOTE01.WAV'), x = wav(b);
    check(b.toString('latin1', 0, 4) === 'RIFF' && b.readUInt32LE(4) === b.length - 8 && b.toString('latin1', 8, 16) === 'WAVEfmt ' && b.readUInt32LE(16) === 16 && b.readUInt16LE(20) === 1 && b.readUInt16LE(22) === 1
      && b.readUInt32LE(24) === 16000 && b.readUInt32LE(28) === 32000 && b.readUInt16LE(32) === 2 && b.readUInt16LE(34) === 16 && b.toString('latin1', 36, 40) === 'data' && b.readUInt32LE(40) === b.length - 44, `WAV, 16 kHz, mono, 16 bits, ${(x.length / 16000).toFixed(2)} s`);
    if (shots) fs.writeFileSync(shots + '/tone.wav', b);
    check(Math.abs(strength(x, 1000, 16000, 8000, 16000) / 5000 - 1) < .01, `the tone is as strong as it was: ${strength(x, 1000, 16000, 8000, 16000).toFixed(0)}`);
    const rest = x.slice(8000, 24000).map((v, i) => v), s1 = strength(rest, 1000, 16000, 0, 16000), mean = rest.reduce((a, v) => a + v, 0) / 16000;
    check(Math.abs(mean) < 2 && Math.abs(rms(rest, 0, 16000) / (s1 / Math.SQRT2) - 1) < .001, `no DC: ${mean.toFixed(2)}`);
    const noise = Math.sqrt(Math.max(1e-9, (() => { let sa = 0, ca = 0; rest.forEach((v, i) => { sa += v * Math.sin(Math.PI * i / 8); ca += v * Math.cos(Math.PI * i / 8); }); sa /= 8000; ca /= 8000;
      return rest.reduce((a, v, i) => a + (v - mean - sa * Math.sin(Math.PI * i / 8) - ca * Math.cos(Math.PI * i / 8)) ** 2, 0) / 16000; })()));
    check(dB(noise / (s1 / Math.SQRT2)) < -70, `noise and distortion ${dB(noise / (s1 / Math.SQRT2)).toFixed(0)} dB`);

    // steps through all frequencies, a fifth of a second each
    const steps = [100, 200, 300, 1000, 2000, 3000, 4000, 5000, 6000, 6900, 7400, 8000, 8600, 9000, 10000, 12000, 15000, 15500, 17000, 20000, 23000];
    let phase = 0; await record(i => 10000 * Math.sin(phase += 2 * Math.PI * steps[Math.min(steps.length - 1, Math.floor(i / 9600))] / 48000), 1600, 3);
    x = wav(await note(2)); const level = steps.map((_, i) => dB(rms(x, i * 3200 + 800, 2000) / 7071));
    console.log('     ' + steps.map((hz, i) => `${hz}:${level[i].toFixed(1)}`).join(' '));
    const pass = level.slice(1, 10), stop = level.slice(11); check(x.length >= steps.length * 3200 && Math.max(...pass) - Math.min(...pass) < .4, `200 to 6900 Hz: flat within ${(Math.max(...pass) - Math.min(...pass)).toFixed(2)} dB`);
    check(Math.max(...stop) < -65, `8000 Hz and more: at most ${Math.max(...stop).toFixed(1)} dB comes through, folded back`);

    // automatic gain: soft and loud speech, with a pause
    await say('0 VOICE-GAIN !'); const talk = (i, a) => a * Math.sin(2 * Math.PI * 500 * i / 48000) * (.6 + .4 * Math.sin(2 * Math.PI * 4 * i / 48000));
    await record(i => i < 48000 * 5 ? talk(i, 150) : i < 48000 * 8 ? Math.random() * 2 : i < 48000 * 12 ? talk(i, 6000) : talk(i, 150), 5000, 4);
    x = wav(await note(3)); const top = (a, b) => Math.max(...x.slice(a * 16000, b * 16000).map(Math.abs));
    const soft = top(3, 5), loud = top(9, 12), gap = top(6, 8); check(soft > 8000 && soft < 16000 && loud > 8000 && loud < 16000 && gap < soft / 20, `gain: 150 steps become ${soft}, 6000 become ${loud}, a pause stays a pause: ${gap}`);
    check(x.filter(v => Math.abs(v) > 32700).length < 1200, `cut off when it gets loud at once: ${x.filter(v => Math.abs(v) > 32700).length} samples`);

    // playing
    check(await shows(/3 in all/), 'three in the list'); d.pace = 1; d.played = []; await tap(32, 9); await sleep(1300); shot('4-playing'); check(/\xfe NOTE01/.test(screen()), 'playing shows');
    await until(() => !/\xfe NOTE/.test(screen()), 9000); const one = wav(await note(1)), y = d.played;
    check(y.length >= one.length * 3 && y.length < one.length * 3 + 3, `all was played, ${y.length} samples of 48 kHz`);
    check(Math.abs(strength(y, 1000, 48000, 24000, 48000) / 5000 - 1) < .01, `as loud as recorded: ${strength(y, 1000, 48000, 24000, 48000).toFixed(0)}`);
    const images = [15000, 17000].map(hz => dB(strength(y, hz, 48000, 24000, 48000) / 5000)); check(Math.max(...images) < -65, `no images above 8 kHz: ${Math.max(...images).toFixed(0)} dB`);
    check(d.off(), 'microphone off while it plays'); check(await number('LOUD @') === -16, 'volume unchanged');
    d.played = []; await tap(32, 9); await sleep(500); await tap(32, 9); await sleep(600); check(d.played.length > 0 && d.played.length < one.length * 3 && !/\xfe NOTE/.test(screen()), 'a second tap stops');

    // deleting
    await tap(74, 6); await shows(/SURE/); shot('5-sure'); check(/SURE\?/.test(screen()) && /NOTE02/.test(screen()), 'DEL asks'); await sleep(4500); check(!/SURE/.test(screen()), 'and forgets the question');
    const free = await number('FREE-CLUSTERS'); await tap(74, 6); await tap(74, 6); await shows(/2 in all/); check(/NOTE03[^]*NOTE01/.test(screen()) && !/NOTE02/.test(screen()), 'twice deletes');
    check(await number('FREE-CLUSTERS') > free, 'its room is free again');
    check(await number('SP@') === depth, 'stack as at the start');

    // leaving, in all ways, while it records
    for (const [name, how] of [['LEAVE', () => tap(74, 0)], ['Ctrl-C', () => c.type('\x03')], ['a volume key', () => say('1 BUSY ! 2 BUTTONS ! LOOK-TAP DROP 0 BUSY ! 0 BUTTONS !')],
      ['an error', () => say(': BROKEN S" broken" ERROR ; \' BROKEN \' SWEEP REPLACE')], ['a microphone that says nothing', () => { d.mute = true; }]]) {
      const n = (screen().match(/NOTE\d\d/g) || []).length; d.hears = i => talk(i, 1000); d.pace = 1; await button(); const was = await shows(/RECORDING/) && d.on(); await sleep(600); await how();
      const off = await until(() => d.off(), 6000), left = await back(); d.mute = false;
      check(was && off && left, `${name}: microphone off, back in the commander`) || console.log(was, off, left, screen());
      check(await number('SOUND-LIVE @') === 0, `${name}: sound off`);
      if (!await start()) throw Error('no start after ' + name + screen()); }
    check(/7 in all/.test(screen()), 'what was recorded is kept each time') || console.log(screen()); shot('6-list');
    await tap(42, 20); check(await shows(/NEWER/), 'older notes'); shot('7-older');

    // a full disk: large files leave 80 clusters
    for (const i of [1, 2, 3, 4]) await say(`DECIMAL 4194304 FREE-CLUSTERS 80 - CLUS# @ 512 * * 16777216 MIN S" /big${i}" WRITE-FILE`, 15000);
    d.hears = i => talk(i, 2000); d.pace = 2; await button(); await shows(/RECORDING/); check(/room for 0:04/.test(screen()), 'little room shows') || console.log(screen(), c.heard()); check(await shows(/saved/), 'a full disk ends the note');
    x = wav(await note(await number('NEWEST C@')));
    check(d.off() && x.length === (80 - 4) * 1024 - 22 && rms(x, x.length - 4000, 4000) > 1000, `${(x.length / 16000).toFixed(2)} s are whole; microphone off`);
    await button(); check(await shows(/no room/) && d.off(), 'the next is refused'); shot('8-full'); for (const i of [1, 2, 3, 4]) await say(`S" /big${i}" DISCARD`);
    await tap(74, 2); await tap(74, 2); await shows(/deleted/);

    // the longest note
    d.hears = i => talk(i, 2000); d.pace = 14; await button(); await shows(/RECORDING/); const t = Date.now(); check(await shows(/saved/, 25000), `the longest note ends by itself (${((Date.now() - t) / 1000).toFixed(0)} s here)`); shot('9-longest');
    check(d.off() && await number('NEWEST C@ 8 * NOTE-TAB + 4 + @') === 0x1FFFE0 * 2 + 44, '2:11, 4 MB; microphone off');
  } catch (e) { check(false, e.stack); } finally { if (d) { if (d.log.some(x => /BAD/.test(x))) check(false, d.log.filter(x => /BAD/.test(x)).slice(0, 5)); d.stop(); } c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
module.exports = { adsp, FAKE, FAKE2, BASE, HEAP, BOX };
