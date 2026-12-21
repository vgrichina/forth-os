#!/usr/bin/env node
// Speech to text as a program, phone/listen.fth, on the phone's commander in QEMU. After: phone/build.sh fake
// The ADSP and the codec are those of test/voice.js. What the microphone hears is what forth/say.fth says, computed in test/say.js,
// or a recording of LibriSpeech; the network comes with tools/put.js. Needs build/speech/eco.fwts, else it says so and is content.
const fs = require('fs'), path = require('path'), { phone, computer, sleep, until } = require('./phone.js'), { adsp, FAKE, FAKE2, BASE, HEAP, BOX } = require('./voice.js'), { errors } = require('./ears.js'), { put } = require('../tools/put.js');
process.chdir(path.join(__dirname, '..'));
let failed = 0; const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'listen', what); failed |= !ok; return ok; };
const NET = 'build/speech/eco.fwts', TALK = 'build/speech/libri/LibriSpeech/dev-clean-2/1272/135031/1272-135031-0003.flac', TEXT = 'the little girl had been asleep but she heard the raps and opened the door';
if (!fs.existsSync(NET) || !fs.existsSync(TALK)) { console.log('     listen: no network or no recording here'); process.exit(); }
const NET_AT = 0x7C000000, TAKE = NET_AT + 0x3D00000;
(async () => {
  const p = phone('listen', 'build/nc-fake.bin', 'build/nc-fake.rd', [], 400000), c = computer(p); let d, fingers;
  const screen = () => { const v = p.read(BASE + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += String.fromCharCode(v[i * 2] || 32) + (i % 80 === 79 ? '\n' : ''); return s; };
  const say = async (s, ms = 9000) => { await c.type(s + '\r'); await until(() => / (ok|\.\.)\r\n$|\?[^\n]*\r\n$/.test(c.heard()), ms); return c.heard().replace(/\r/g, ''); };
  const number = async s => { const h = await say(`DECIMAL ${s} .`), m = h.match(/\n(-?\d+) /); if (!m) throw Error(s + ': ' + JSON.stringify(h)); return +m[1]; };
  const load = async (name, text) => { p.write(BASE + 0x1C00000, Buffer.from(text, 'latin1')); const h = await say(`HEX 1C00000 ${text.length.toString(16)} ${name ? `S" ${name}" WRITE-FILE` : 'EVALUATE'}`); if (!/ ok/.test(h)) throw Error(name + h); };
  const tap = async (col, line, ms = 120) => { const b = Buffer.from([1, 0, 0, 0, 0, 0, 0]); b.writeUInt16LE(1079 - line * 43 - 20, 1); b.writeUInt16LE(col * 24 + 12, 3); p.write(fingers, b); await sleep(ms); p.write(fingers, Buffer.from([0])); await sleep(ms); };
  const shows = (re, ms = 20000) => until(async () => { await sleep(20); return re.test(screen()); }, ms), f = n => fs.readFileSync(`forth/${n}.fth`, 'latin1');
  const start = async () => { await say('HEX WERE @ DP ! WERE 4 + @ LATEST ! -1 SEEN !'); await c.type('TYPE-IN INCLUDE /listen.fth\r'); return shows(/LISTEN {20}[^]*Tap, speak English/); };
  const words = () => screen().split('\n').slice(2, 15).map(l => l.trim()).join(' ').trim();
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201); await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    if (!await shows(/10Quit/)) throw Error('no commander\n' + screen()); await sleep(500); p.put(BOX, 0); p.put(BOX + 4, 0);
    await load('', f('adsp').replace('15000000 CONSTANT HEAP', HEAP.toString(16) + ' CONSTANT HEAP') + '\n' + FAKE); await say('HEAP2 DROP 0 HEAP 200000 + PHYS ! 0 HEAP 200004 + PHYS ! HEAP 240000 + PHYS 1000 ERASE');
    d = adsp(p); await load('', f('sound64') + '\n' + FAKE2); await load('', f('mic')); fingers = parseInt((await say('HEX FINGERS ORIGIN + U. DECIMAL')).split('\n')[1], 16);
    await say(': YES -1 ; : CHIP S" LOOK-TAP" FIND @ LATEST @ >R LATEST ! S" LOOK" FIND R> LATEST ! 4 + @ [\'] YES OVER ! 0 SWAP 4 + ! ; CHIP'); await say('0 STARTER !');      // one core here
    await say('HEX CREATE WERE 8 ALLOT HERE WERE ! LATEST @ WERE 4 + !');
    // without the network it says what to do
    await c.type('TYPE-IN INCLUDE /listen.fth\r'); check(await shows(/no tiny-eco in the store[^]*Press any key/) && d.off(), 'no network: it says how to get it') || console.log(screen()); await c.type('TYPE-IN \r'); await shows(/10Quit/);
    let n = c.heard().length; await put('tiny-eco', fs.readFileSync(NET), { send: b => c.feed(b), heard: () => { const h = c.heard().slice(n); n += h.length; return h; } });
    check(await start() && d.off(), 'it is there, the microphone is off') || console.log(screen()); const depth = await number('SP@');

    // the recording, 48000 a second, as the microphone would hear it, softly
    require('child_process').execFileSync('/usr/bin/afconvert', ['-f', 'WAVE', '-d', 'LEI16@48000', '-c', '1', TALK, 'build/test-listen.wav']); const w = fs.readFileSync('build/test-listen.wav'); fs.rmSync('build/test-listen.wav');
    let at = 12; while (w.toString('latin1', at, at + 4) !== 'data') at += 8 + w.readUInt32LE(at + 4); const x = new Int16Array(w.buffer.slice(w.byteOffset + at + 8, w.byteOffset + at + 8 + w.readUInt32LE(at + 4)));
    d.hears = i => (x[i] || 0) / 4; await tap(10, 8); check(await shows(/THE MICROPHONE IS ON[^]*STOP/) && d.on(), 'a tap: red line, microphone on'); await sleep(x.length / 48 + 700);
    check(await number('HAVE @') > x.length / 3 - 2000, 'the prompt answers meanwhile'); await tap(10, 19); check(await shows(/of sound, read in/, 60000) && d.off(), 'a tap: microphone off, text');
    const t = words(); check(errors(TEXT, t) <= 3, `${errors(TEXT, t)} of ${TEXT.split(' ').length} words wrong: ${t}`); console.log('     ' + screen().split('\n')[16].trim());
    d.played = []; await sleep(400); await tap(35, 19); await until(() => d.played.length > 48000, 20000); check(d.played.length > 48000 && d.off(), `SAY IT says it, ${d.played.length} samples`); await until(async () => { await sleep(100); return await number('SOUND-LIVE @') === 0; }, 20000);
    check(await number('SP@') === depth, 'the stack is as before');

    // samples from elsewhere, and a volume key is LEAVE; what was heard is gone then
    p.write(TAKE, Buffer.alloc(64000)); check(/No words/.test(await say('DECIMAL 300 HAVE ! READ-IT', 60000)), 'a tap too short for a word: no words');
    for (const [name, how] of [['LEAVE', () => tap(60, 19)], ['Ctrl-C while it records', async () => { d.hears = i => (x[i] || 0) / 4; await tap(10, 8); await shows(/THE MICROPHONE IS ON/); await sleep(900); await c.type('\x03'); }]]) {
      await how(); check(await shows(/Press any key/) && await until(() => d.off(), 5000), `${name}: the microphone is off`) || console.log(screen());
      check(p.read(TAKE, 0x100000).every(b => !b) && p.read(NET_AT + 0xA00000, 0x400000).every(b => !b) && await number('SOUND-LIVE @') === 0, `${name}: recording erased, sound off`);
      await c.type('TYPE-IN \r'); await shows(/10Quit/); if (!await start()) throw Error('no start after ' + name + screen()); }
  } catch (e) { check(false, e.stack); } finally { if (d) { if (d.log.some(x => /BAD/.test(x))) check(false, d.log.filter(x => /BAD/.test(x)).slice(0, 5)); d.stop(); } c.stop(); await sleep(50); p.stop(); }
  process.exit(failed);
})();
