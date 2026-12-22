#!/usr/bin/env node
// The Bluetooth page with a made-up chip, after: phone/build.sh fake. Two words of forth/bt.fth are replaced,
// the byte that comes and the packet that goes; the chip itself is below. All devices here are invented.
// The emulator has no timer interrupt, so the fake calls TICK, as the phone does, 18 times a second.
const { phone, computer, sleep } = require('./phone.js'), fs = require('fs'); process.chdir(__dirname + '/..');
const { sum, frame } = require('../tools/port.js');
let failed = 0; const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'bt', what); failed |= !ok; return ok; };
const FAKE = `1234 CONSTANT MARK
: IN-BT ( a u -- xt ) LATEST @ >R 1 4 * 40 + DISK + @ LATEST ! -1 SEEN ! FIND R> LATEST ! -1 SEEN ! 4 + @ ;
8100 BUFFER CHIP  CHIP 10 ERASE  VARIABLE T0  VARIABLE STUCK
: F-TICK TICKS T0 @ - HZ 12 / U< 0= IF TICKS T0 ! TICK THEN ;
: F-NEXT CHIP 4 + @ 3FFF AND CHIP + 10 + C@ 1 CHIP 4 + +! ;
: F-BYTE ( ms -- c ) HZ 3E8 / * TICKS >R BEGIN F-TICK CHIP @ CHIP 4 + @ = 0= IF R> 2DROP F-NEXT EXIT THEN TICKS R@ - OVER U< 0= UNTIL R> 2DROP -1 ;
: F-SEND ( a n -- ok ) FOR COUNT CHIP 8 + @ 3FFF AND CHIP + 4010 + C! 1 CHIP 8 + +! NEXT DROP -1 ;
' F-BYTE S" BT-BYTE" IN-BT REPLACE  ' F-SEND S" BT-SEND" IN-BT REPLACE  1 S" BT-UP?" IN-BT EXECUTE !`.split('\n');
const OWN = [0x11, 0x22, 0x33, 0x44, 0x55, 0x66];           // the chip's own address: must never be on the air
(async () => {
  const p = phone('bt', 'build/nc-fake.bin', 'build/nc-fake.rd'), c = computer(p); let off = false;
  const screen = () => { const v = p.read(0x40081000 + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += String.fromCharCode(v[i * 2] > 31 && v[i * 2] < 127 ? v[i * 2] : v[i * 2] === 0xDB ? 35 : 32) + (i % 80 === 79 ? '\n' : ''); return s; };
  const until = async (f, ms = 8000) => { for (const t = Date.now(); Date.now() - t < ms; await sleep(30)) if (f()) return true; return false; };
  const say = async (s, ms = 400) => { await c.type(s + '\r'); await until(() => /( ok|\?)[^\n]*\r?\n/.test(c.heard()), 5000); await sleep(ms); return c.heard().replace(/\r/g, ''); };
  // --- the chip ---
  let at, from = 0, told = 0, buf = [], random = 0, me, scan, on = 0, refuse = false; const log = [], wrong = [];
  const tell = b => { for (const x of b) p.write(at + 16 + (told++ & 0x3FFF), Buffer.from([x])); p.put(at, told); };
  const event = (code, ...b) => tell([4, code, b.length, ...b]);
  const answer = (op, ...b) => event(0x0E, 1, op & 255, op >> 8, ...b);
  const command = (op, b) => { log.push([op, b]);
    if (op === 0x2018) { random = Array.from({ length: 8 }, () => Math.random() * 256 | 0); random[5] |= 0xC0; return answer(op, 0, ...random); }
    if (op === 0x2005) { if (on) wrong.push('address while scanning'); if (on || refuse) return answer(op, 0x0C); me = b; return answer(op, 0); }
    if (op === 0x200B) scan = b;
    if (op === 0x200C) { on = b[0]; if (on && !(scan[0] === 1 && scan[5] === 1 && me)) wrong.push('own address on the air'); }
    if (op === 0x0401) return event(0x0F, 0, 1, 1, 4);
    answer(op, 0); };
  (async () => { while (!off) { if (at) { const n = p.get(at + 8); while (from < n) buf.push(p.read(at + 0x4010 + (from++ & 0x3FFF), 1)[0]);
    while (buf.length > 3 && buf.length >= 4 + buf[3]) { const b = buf.splice(0, 4 + buf[3]); if (b[0] !== 1) wrong.push('no command'); command(b[1] | b[2] << 8, b.slice(4)); } } await sleep(2); } })();
  // --- what is in the air ---
  const addr = n => [n, 1, 2, 3, 4, 0x40], field = (kind, ...d) => { d = d.flatMap(x => typeof x === 'string' ? [...Buffer.from(x, 'latin1')] : x); return [d.length + 1, kind, ...d]; };
  const report = (kind, n, data, dbm) => [kind, 1, ...addr(n), data.length, ...data, dbm & 255], adv = (...r) => event(0x3E, 2, r.length, ...r.flat());
  const line = re => screen().split('\n').find(l => re.test(l)) || '', rows = () => screen().split('\n').slice(2).filter(l => / -\d\d /.test(l));
  // send.js itself, with our computer in place of the serial port
  const send = async (name, data) => { let out = '', seen = c.heard().length, chain = Promise.resolve(), code; const done = {};
    const write = b => { chain = chain.then(() => c.feed(b)); chain.catch(() => {}); return chain; };
    const fake = { readFileSync: () => data, writeSync: (fd, b, i, n) => { write(b.subarray(i, i + n)); return n; } };
    const port = { take: async () => {}, sum, sleep, open: () => ({ fd: 7,
      heard: () => { const s = c.heard().slice(seen); seen += s.length; return s; }, line: s => write(Buffer.from(frame(s), 'latin1')) }) };
    const source = fs.readFileSync('tools/send.js', 'utf8').replace('(async () => {', 'return (async () => {');
    try { await new Function('require', 'process', 'console', source)(n => {
      if (n === 'fs') return fake; if (n === './port.js') return port; throw Error(n);
    }, { argv: ['', '', `fake=${name}`], exit: n => { code = n; throw done; } }, { log: (...a) => out += a.join(' ') }); }
    catch (e) { if (e !== done) throw e; }
    await chain; return { ok: code === 0, out: out.slice(0, 300) }; };
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await until(() => /10Quit/.test(screen()), 20000); await sleep(500);
    await say('TYPE-IN INCLUDE /bt.fth'); check(await until(() => /no Bluetooth \(step \d \)/.test(screen()), 15000), 'loads into its house, and says that there is no chip') || console.log(screen());
    await say('TYPE-IN '); await say('HEX'); for (const l of FAKE) { const s = await say(l, 50); if (!/ ok/.test(s)) throw Error(s); }
    at = parseInt((await say('CHIP ORIGIN + U.')).split('\n')[1], 16);
    await say('TYPE-IN INCLUDE /bt.fth'); check(await until(() => on), 'the page listens') || console.log(screen(), log);
    const big = Buffer.from(Array.from({ length: 1000 }, (_, i) => 32 + i * 7 % 90));
    const crowd = setInterval(() => { if (on) adv(report(0, 77, field(1, 6), -70)); }, 15);
    const r = await send('/cam.fth', big.subarray(0, 122)); check(r.ok, 'a file is sent while it runs: ' + r.out); clearInterval(crowd);
    if (process.argv[2] === 'send') { process.exitCode = failed; return; }
    for (const n of [1000, 4097]) { const r = await send('/big.fth', Buffer.from(Array.from({ length: n }, (_, i) => 32 + i * 7 % 90))); check(r.ok, r.out); }
    check(on && /devices; the/.test(screen()) && !/GETF/.test(screen()), 'and the page goes on');
    const order = log.map(l => l[0]), first = me;
    check(order.indexOf(0x2018) < order.indexOf(0x2005) && order.indexOf(0x2005) < order.lastIndexOf(0x200B) && scan.join() === '1,96,0,48,0,1,0', 'asks actively, from a random address');
    check(me[5] < 0x40 && me.slice(0, 5).join() === random.slice(0, 5).join() && me.join() !== OWN.join(), "a fresh one, of the kind nobody can resolve, not the chip's own");
    // two devices mixed: what they broadcast, then their answers the other way round
    adv(report(0, 1, [...field(1, 6), ...field(0xFF, [0x4C, 0, 0x10, 1, 2])], -50), report(0, 2, field(3, [0x0D, 0x18, 0x0F, 0x18]), -80));
    await until(() => rows().length > 1); check(/-50 .* Apple device/.test(line(/ -50/)) && /-80 .* heart rate sensor/.test(line(/ -80/)), 'without a name: what kind') || console.log(screen());
    adv(report(4, 2, [...field(8, 'Belt'), ...field(0xFF, [0x87, 0, 1])], -80)); adv(report(4, 1, field(9, 'Made-up phone'), -50));
    await until(() => /Belt/.test(screen()) && /Made-up/.test(screen()));
    check(/-50 .*Made-up phone  Apple device/.test(screen()) && /-80 .*Belt  Garmin heart rate sensor/.test(screen()), 'names from the answers, each at its device') || console.log(screen());
    check(/^3 devices;/.test(screen()), 'counted, with the one from before: ' + screen().split('\n')[0].trim());
    // names
    adv(report(4, 2, field(9, 'Belt number two'), -80)); adv(report(0, 2, field(8, 'Belt'), -80));
    adv(report(0, 3, field(9, 'A\x1b[2J\r\n\x07B\0\0\x7f'), -60)); adv(report(0, 4, field(9, 'Eve\xe2\x80\x99s \xc3\xa9 '.padEnd(60, 'long')), -61)); adv(report(0, 5, field(9, '\0\r\n'), -62));
    adv(report(0, 6, [...field(0x19, [0xC2, 0]), 30, 9, 0x42, 0x41], -63)); adv(report(0, 7, [2, 0xFF, 0x4C, 1, 9, 0, 9, 9], -64)); adv(report(0, 8, [...field(0xFF, [0x4C, 0, 2, 0x15, 1, 2]), 255], -65));
    event(0x3E, 2, 1, 0, 1, ...addr(9), 31, 1, 2); event(0x3E, 2, 9, ...report(0, 10, [], -66)); event(0x3E, 2); event(0x22, 5, 1, 2); event(0x2F, 1);
    await until(() => / -66/.test(screen())); await sleep(700); const s = screen();
    check(/Belt number two  Garmin/.test(s), 'a short name does not replace the whole one');
    check(/-60 .*A\[2JB  *$/m.test(s), 'control characters are left out') || console.log(s);
    check(/-61 #* *Eve's \. (long)+(l|lo|lon)? *$/m.test(s) && line(/-61/).trim().length <= 56, 'a long name is cut: ' + line(/-61/).trim());
    check(/-62 #+ *$/m.test(s), 'a name of nothing is none'); check(/-63 .* watch *$/m.test(s), 'a field longer than the rest ends it') || console.log(s);
    check(/-64 #+ *$/m.test(s) && /-65 #+ *beacon *$/m.test(s), 'fields too short, and a beacon'); check(/^10 devices;/.test(s), 'events cut short add nothing: ' + s.slice(0, 10));
    // classic ones
    const eir = Buffer.alloc(240); Buffer.from(field(9, 'Loud thing')).copy(eir); event(0x2F, 1, ...addr(20), 1, 0, 0x04, 0x04, 0x24, 0, 0, -55 & 255, ...eir); event(0x22, 1, ...addr(21), 1, 0, 0x0C, 1, 0, 0, 0, -56 & 255);
    await until(() => / -56/.test(screen())); check(/-55 .*Loud thing  audio or video device/.test(screen()) && /-56 .* computer/.test(screen()), 'classic ones answer the inquiry') || console.log(screen());
    check(log.some(l => l[0] === 0x401) && !log.some(l => [0x405, 0x419, 0x200D, 0x411].includes(l[0])), 'no connection, no request for a name');
    await sleep(3000); const dbm = rows().map(l => +l.slice(0, 4)); check(dbm.every((x, i) => !i || x <= dbm[i - 1]), 'the strongest first: ' + dbm.join(' '));
    for (let i = 0; i < 12; i++) adv(report(0, 2, [], -80 + (i & 1) * 12)); await sleep(3000); check(/ -7[0-9] .*Belt/.test(screen()), 'the strength is a mean: ' + line(/Belt/).trim().slice(0, 3));
    // many, then age
    const keep = setInterval(() => adv(report(0, 2, [], -70)), 500);
    for (let i = 0; i < 160; i++) adv(report(0, 60 + i, field(9, 'No ' + i), -40 - i / 3 | 0)); await until(() => /^128 /.test(screen())); await sleep(3000);
    check(/^128 devices; .*; the 22 strongest\. A tap ends it *\n/.test(screen()) && rows().length === 22 && / -40/.test(rows()[0]), 'more than fit');
    const age = await say("DECIMAL 4000 S\" BLE-OLD\" IN-BT EXECUTE ! S\" BLE-OLD\" IN-BT EXECUTE @ .");
    check(/4000 +ok/.test(age), 'sets the time to age: ' + age.trim());
    check(await until(() => /^1 devices;/.test(screen()), 8000) && /Belt number two/.test(screen()) && rows().length === 1, 'what is silent disappears') || console.log(screen()); clearInterval(keep);
    // the end, and a new start
    check(/7 .*ok/.test(await say('3 4 + .')) && !/Belt|Made-up|Loud|No \d|device/.test(c.heard()), 'nothing of it went over USB');
    const n = log.length; await say('TYPE-IN x'); check(await until(() => !on) && log.slice(n).some(l => l[0] === 0x402), 'a key ends it, and all asking'); await sleep(500);
    await say('TYPE-IN '); await say('TYPE-IN INCLUDE /bt.fth'); check(await until(() => on) && me.join() !== first.join(), 'the next time another address');
    await c.type('\x03'); check(await until(() => !on), 'Ctrl-C leaves nothing on, either');
    refuse = true; await sleep(800); await say('TYPE-IN '); await say('TYPE-IN INCLUDE /bt.fth'); check(await until(() => /does not listen/.test(screen())) && !on, 'without a random address it sends nothing') || console.log(screen());
    check(!wrong.length, 'the chip was content ' + wrong);
  } catch (e) { console.log(e.stack); failed = 1; } finally { off = true; c.stop(); await sleep(50); p.stop(); }
  process.exitCode = failed; setTimeout(() => process.exit(failed), 100);
})();
