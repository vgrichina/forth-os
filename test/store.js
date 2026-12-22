#!/usr/bin/env node
// node test/store.js [usb] [store] [net]: the store of large files, forth/store.fth, on the emulated phone: tools/put.js and what may go
// wrong on the line; what is kept and what is not; models from a server that breaks off or lies. After: phone/build.sh fake
require('./ends');
const { spawn } = require('child_process'), fs = require('fs'), zlib = require('zlib'), crypto = require('crypto');
const { phone, computer, until, sleep } = require('./phone.js'), { wire } = require('./usb.js'), { frame } = require('../tools/port.js'), { put } = require('../tools/put.js');
process.chdir(__dirname + '/..');
let failed = 0;
const check = (ok, what, got) => { console.log(ok ? 'ok  ' : 'FAIL', 'store', what); if (!ok) { failed = 1; if (got !== undefined) console.log(JSON.stringify(got)); } };
const sha = b => crypto.createHash('sha256').update(b).digest('hex'), noise = n => crypto.randomBytes(n);
const HALL = 0x40000000 + 0x34000000, MB = 1 << 20;
async function start(name, more) {
  const p = phone('store-' + name, 'build/nc-fake.bin', 'build/nc-fake.rd', more, 300000), c = computer(p);
  for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201);
  await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0); await sleep(6000);
  const END = /( ok| \.\.|\?( line \w+ ?)?|CPU fault[^\n]*)\r\n$/;
  const say = async (s, ms = 8000) => { const n = c.heard().length; await c.feed(Buffer.from(frame(s), 'latin1')); await until(() => END.test(c.heard().slice(n)), ms); return c.heard().slice(n).replace(/\r/g, '').replace(/^[^\n]*\n/, ''); };
  let n = 0; const heard = () => { const h = c.heard().slice(n); n += h.length; return h; };
  const screen = () => { const v = p.read(0x40081000 + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += (i % 80 ? '' : '\n') + String.fromCharCode(v[i * 2] > 31 && v[i * 2] < 127 ? v[i * 2] : 32); return s; };
  return { p, c, say, heard, screen, line: { send: b => c.feed(b), heard }, stop: async () => { c.stop(); await sleep(50); p.stop(); } };
}
const parts = {
  async usb(m) {
    const { p, c, say, line } = m, a = noise(3 * MB + 12345); let r;
    const t = Date.now(); r = await put('first', a, line); check(r.sent === a.length && !r.bad && a.equals(p.read(HALL + 2 * MB, a.length)), `3 MB in pieces, in ${Date.now() - t} ms, ${r.bad} again`);
    check(/first.* 3084 KB/.test(await say('MODELS')), 'MODELS', await say('MODELS'));
    check(new RegExp(`${a.length} .*ok`).test(await say('DECIMAL S" first" MODEL . DROP')), 'MODEL gives it');
    // a line that damages, loses and cuts, and answers in between
    const b = noise(1 * MB); let k = 0; const lines = ['2 3 + .', 'NONSENSE'], said = [];
    const worse = async d => { if (d.length < 1000) return c.feed(d); k++;
      if (k === 2) { d = Buffer.from(d); d[777] ^= 4; } if (k === 3) d = d.subarray(0, 70000); if (k === 4) d = d.subarray(1);
      if (k === 5) d = Buffer.concat([Buffer.from('1 HARM +!\r1 HARM +!\r'), d]);
      if (k % 2) return c.feed(d); for (let i = 0; i < d.length;) { const n = 1 + Math.floor(Math.random() * 40000); await c.feed(d.subarray(i, i + n)); i += n; } };
    await say('VARIABLE HARM  0 HARM !'); r = await put('second', b, { send: worse, heard: m.heard, typed: () => k > 1 && lines.shift(), say: s => said.push(s) });
    check(r.bad >= 4 && b.equals(p.read(HALL + 6 * MB, b.length)), `pieces damaged, cut, late: ${r.bad} again, all whole`, r);
    check(/5  ok/.test(said[0]) && /NONSENSE \?/.test(said[1]), 'the prompt answers between the pieces, errors too', said); check(/\n?0  ok/.test(await say('DECIMAL HARM @ .')), 'and nothing of a file runs', await say('HARM @ .'));
    // the sender dies, and comes again
    const d = noise(2 * MB); let sent = 0; const dies = async x => { if (x.length > 1000 && ++sent > 9) { await c.feed(x.subarray(0, 5000)); throw Error('dead'); } return c.feed(x); };
    await put('third', d, { send: dies, heard: m.heard }).catch(() => {}); check(!/third/.test(await say('MODELS')), 'a sender that dies: no such model'); await sleep(2500);
    check(/7  ok/.test(await say('7 .')), 'the prompt is back', await say('7 .')); r = await put('third', d, line); check(r.sent === 7 * 131072, `it goes on where it was: ${r.sent} of ${d.length}`);
    // the tool itself
    const w = await wire(c), file = `build/store-test-${process.pid}`; fs.writeFileSync(file, noise(700000));
    const q = spawn('node', ['tools/put.js', file + '=by-tool', file + '=/bad'], { env: { ...process.env, PHONE_PORT: w.name } }); let s = ''; q.stdin.write('3 4 + .\n'); q.stdout.on('data', x => s += x); q.stderr.on('data', x => s += x);
    const code = await new Promise(r => q.on('close', r)); check(/ok +by-tool: 700000/.test(s) && /7  ok/.test(s) && code === 1 && /no name may have/.test(s), 'put.js on a line of its own', s); console.log(s.trim().split('\n').find(x => /by-tool/.test(x)));
    w.stop(); fs.rmSync(file);
  },
  async store(m) {
    // without the commander's words, as at the start: it has a LOAD and a COMMAND of its own
    const again = () => m.say('S" COMMANDER" FIND LATEST ! -1 SEEN ! LOAD store', 20000);
    const { p, c, say, line, screen } = m, H = 'a'.repeat(64);
    const head = at => { const b = p.read(HALL + at, 4096), s = b.readUInt32LE(16); b.writeUInt32LE(0, 16); return b.readUInt32LE(0) === 0x54535746 && zlib.crc32(b) === s ? { n: b.readUInt32LE(8), count: b.readUInt32LE(12) } : null; };
    check(/none/.test(await say('MODELS')), 'empty at first'); check(/0 0  ok/.test(await say('S" x" MODEL . .')), 'and has no x');
    const real = Buffer.alloc(200000); noise(190000).copy(real, 9000); real.write('FWTS'); real.writeUInt32LE(2, 4); real.write('inner', 48); real.write('3', 80); real.write('en uk ru', 96); real.write('hear', 112);
    await put('tiny-long-name-uk-1', real, line); const q = await say('MODELS'); check(/tiny-long-name-uk-1 +195 KB  hear en uk ru/.test(q), 'what tools/weights.js wrote into it is shown', q);
    await put('b', noise(5 * MB), line); await put('c', noise(MB), line); check(head(0) && head(MB) && Math.abs(head(0).n - head(MB).n) === 1, 'two headers, one newer', [head(0), head(MB)]);
    // the commander
    let v = await say('HEX : T-STORE S" /store" RESOLVE CLUSTER DUP 0< . ; T-STORE'); check(/-1 /.test(v), 'C:\\store is a directory', v);
    v = await say('S" /store/c" RESOLVE FETCH . DROP'); check(/100000  ok/.test(v), 'a file of 1 MB is read as a file', v);
    v = await say('S" /store/b" RESOLVE FETCH . DROP'); check(/TOO BIG/.test(v), 'one of 5 MB is too big for that', v);
    await say(': T-GO 0 BEGIN DUP N @ < IF DUP REC @ 1+ S" store" SAME? 0= ELSE 0 THEN WHILE 1+ REPEAT CUR ! 0 GO THIS 1+ Z TYPE ;'); v = await say('T-GO'); check(/^store ok/.test(v), 'it stands in the panel', v); await say('TYPE-IN'); await sleep(900);
    v = screen(); check(/tiny-long-na/.test(v) && /C:\\store/.test(v), 'Enter shows it', v);
    // ends
    v = await say(`S" big" DECIMAL 199229440 S" ${H}" NEW-MODEL`); check(/store is full/.test(v), 'no room for 190 MB', v);
    v = await say(`S" big" 150000000 S" ${H}" NEW-MODEL`); check(/ ok/.test(v), 'but for 150', v); v = await say(`S" big2" 190000000 S" ${H}" NEW-MODEL`); check(/store is full/.test(v), 'not for 190 with the others', v);
    v = await say(`S" x" 0 S" ${H}" NEW-MODEL`); check(/empty/.test(v), 'nothing is no model', v); v = await say(`S" x" 5 S" ${H.slice(1)}" NEW-MODEL`); check(/64 digits/.test(v), 'half a sum', v);
    v = await say(`S" x" 70000 S" ${H}" NEW-MODEL NEW-DONE`); check(/checksum is wrong/.test(v) && !/\nx /.test(await say('MODELS')), 'a wrong sum: not kept', v);
    v = await say('HEX 5 0 NEW-PIECE'); check(/no such piece/.test(v), 'a piece behind the end', v); v = await say('-1 0 NEW-PIECE'); check(/no such piece/.test(v), 'or before the start', v);
    // one that is damaged later, and a restart
    p.write(HALL + 8 * MB, Buffer.from([1, 2, 3, 4])); check(/100000 .*ok/.test(await say('HEX S" c" MODEL . DROP')), 'c was checked before');
    await again(); v = await say('S" c" MODEL . .'); check(/0 0  ok/.test(v), 'after a restart of the part it is looked at again, and refused', v);
    v = await say('MODELS'); check(/\nc .*DAMAGED/.test('\n' + v) && /tiny-long/.test(v), 'the others are still there', v); check(/5000000 .*ok|500000 .*ok/.test(await say('S" b" MODEL . DROP')), 'and whole');
    await put('c', noise(MB), line); check((await say('MODELS')).match(/\bc /g).length === 1, 'sent again it replaces the damaged one'); await say('REMOVE b'); v = await say('MODELS'); check(!/\nb /.test('\n' + v) && /tiny/.test(v), 'REMOVE', v);
    await put('d', noise(4 * MB), line); check(/ ok/.test(await say('S" d" MODEL . .')), 'its room is used again', await say('S" d" MODEL PHYS U.'));
    // a header that was not written to its end
    const h = [head(0), head(MB)], newer = h[0].n > h[1].n ? 0 : MB; p.write(HALL + newer + 300, Buffer.from('half')); await again(); v = await say('MODELS'); check(/tiny/.test(v) && !/\nd /.test('\n' + v), 'a header cut short: the state before it counts', v);
    check(/REMOVE|\?/.test(await say('REMOVE nothing')), 'REMOVE of nothing'); for (let i = 0; i < 32; i++) { const x = await put('n' + i, Buffer.from('n' + i), line).catch(e => e); if (x.message) { v = x.message; break; } } check(/31 models/.test(v), 'no more than 31', v);
    // the program as it loads on the phone, but there is no network here
    const list = fs.readFileSync('phone/models.fth', 'latin1').match(/^S" .*HOUSE-IN$/m)[0]; v = await say('INCLUDE /sys/reside.fth'); v = await say(list, 30000); check(/fetch +\n/.test(v) && / ok\n$/.test(v), 'the house of the network loads', v);
    v = await say('HEX 0 NOTE-OF @ U.'); check(parseInt(v, 16) < 0x2B00000 - 0x8000, 'and is not full: ' + v.split(' ')[0] + ' of 2B00000', v); v = await say('INCLUDE /sys/models.fth'); check(/ ok\n$/.test(v), 'models.fth loads', v);
    v = await say('CATALOG'); check(/TinyASR-1 +33\.4 MB/.test(v), 'and has its list', v); v = await say('S" ONLINE?" NET: . S" WHY" NET: . DROP'); check(/ ok\n$/.test(v), 'and finds the words there', v);
  },
  // The phone's own programs, over a card that is not the phone's: http.js has its driver. 10.0.2.2 is this computer
  async net(m) {
    const { p, c, say } = m, { driver } = require('./http.js'), { serve, line } = require('../tools/models.js'), http = require('http'), dir = 'build/store-net', read = f => fs.readFileSync(f, 'latin1');
    const run = async (what, text) => { p.write(0x40081000 + 0x1000000, Buffer.from(text + '\n', 'latin1')); const r = await say('( ' + what + ' ) HEX 1000000 ' + (text.length + 1).toString(16) + ' EVALUATE', 20000); if (!/ ok\n$/.test(r)) throw Error(what + ': ' + r); };
    await run('devices', ': THE-LIST S" /m.txt" RESOLVE FETCH ;\nNATIVE-ON 401 1FE000 ! 600000 1FE004 ! FORGET-MAP');     // the first GB, where this board has them
    for (const f of ['forth/wpa.fth']) await run(f, read(f)); await run('driver', driver('arm').replace('400000 DP !', ''));
    await run('net', read('forth/net.fth').split('\\ --- all of it')[0].replace(/^: NET-ON.*$/m, '')); for (const f of ['gzip', 'url', 'http']) await run(f, read('web/' + f + '.fth'));
    await run('stand-ins', 'NATIVE-OFF : NET-KEY KEY ; : ONLINE? OUR-IP @ ; : HOUSE-CALL DROP FIND 4 + @ EXECUTE ; : NET-ON [\'] NET-IN ON-PACKET ! DHCP ; : CHOOSE ; : ON-GLASS EXECUTE ;'); await run('fetch', read('phone/wifi/fetch.fth')); check(/-1  ok/.test(await say('NET-ON .', 20000)), 'a network');
    fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir); const files = { 'en-1': noise(3000000), 'uk-1': noise(5000001), 'ru-1': noise(777), bad: noise(300000), 'cut-1': noise(200000), gone: noise(10), big: noise(100) };
    for (const f in files) fs.writeFileSync(dir + '/' + f + '.bin', files[f]);
    // one server as it is, one that breaks off, sends from the start again, another part, or too much
    const good = serve(dir); let asked = [], mood = () => {};
    const evil = http.createServer((q, r) => { asked.push(q.headers.range); if (!mood(q, r)) good.emit('request', q, r); });
    const at = s => new Promise(y => s.listen(0, () => y('http://10.0.2.2:' + s.address().port + '/'))), G = await at(good), E = await at(evil); console.log = (l => (...a) => /^\S+\.bin from/.test(a[0]) || l(...a))(console.log);
    const index = Object.keys(files).map(f => line(dir + '/' + f + '.bin', 'MIT', f === 'ru-1' ? G + 'ru-1' : f === 'uk-1' ? E + 'there' : '-').replace(/^(big +1 +- +raw +)\d+ /, '$1180000000 ')).join('\n');
    await run('models.fth', read('web/models.fth').replace('S" /sys/models.txt" RESOLVE FETCH', 'THE-LIST')); const t = '# a remark\n\n' + index + '\n';
    p.write(0x40081000 + 0x1000000, Buffer.from(t)); await say('HEX 1000000 ' + t.length.toString(16) + ' S" /m.txt" WRITE-FILE');
    let v = await say('CATALOG'); check(/en-1 +3\.0 MB/.test(v) && /uk-1 +5\.0 MB/.test(v) && !/remark|is here/.test(v), 'CATALOG', v);
    const same = async n => { const w = (await say('HEX S" ' + n + '" MODEL U. U.')).trim().split(/\s+/); return parseInt(w[0], 16) === files[n].length && files[n].equals(p.read(0x40081000 + parseInt(w[1], 16), files[n].length)); };
    v = await say('GET-MODEL en-1'); check(/only from a computer nearby/.test(v), 'one without an address', v);
    await say('FROM ' + G); let t0 = Date.now(); v = await say('GET-MODEL en-1', 60000); check(/ready/.test(v) && await same('en-1'), 'GET-MODEL from a computer nearby, 3 MB in ' + (Date.now() - t0) + ' ms', v);
    v = await say('GET-MODEL en-1'); check(/here already/.test(v), 'twice', v); check(/en-1.*is here/.test(await say('CATALOG')), 'CATALOG says so');
    await say('FROM -'); v = await say('GET-MODEL ru-1', 20000); check(/ready/.test(v) && await same('ru-1'), 'one from its own address', v);
    // a redirect each time, and the line dies after 1.2 MB twice
    let n = 0; asked = []; mood = (q, r) => { if (q.url === '/there') { r.writeHead(302, { Location: '/uk-1?signed=' + ++n }); r.end(); return true; }
      if (n < 3) { const from = +q.headers.range.match(/\d+/)[0]; r.writeHead(206, { 'Content-Range': 'bytes ' + from + '-5000000/5000001', 'Content-Length': 5000001 - from }); r.write(files['uk-1'].subarray(from, from + 1200000), () => setTimeout(() => r.destroy(), 300)); return true; } };
    v = await say('GET-MODEL uk-1', 90000); check(/ready/.test(v) && await same('uk-1'), 'cut twice: it goes on, and asks the first address again', v); const f = asked.map(x => +x.match(/\d+/)[0]);
    check(f.length === 6 && f[0] === 0 && f[2] > 0 && f[4] > f[2] && f[5] === f[4], 'Range: ' + f, asked);
    // a server that starts again, and one that sends another part
    await say('FROM ' + E); n = 0; mood = (q, r) => { n++; if (n === 1) { r.writeHead(206, { 'Content-Range': 'bytes 0-199999/200000', 'Content-Length': 200000 }); r.write(files['cut-1'].subarray(0, 90000), () => setTimeout(() => r.destroy(), 300)); return true; }
      if (n === 2) { r.writeHead(206, { 'Content-Range': 'bytes 5-199999/200000', 'Content-Length': 199995 }); r.end(files['cut-1'].subarray(5)); return true; } if (n === 3) { r.writeHead(200, { 'Content-Length': 200000 }); r.end(files['cut-1']); return true; } };
    v = await say('GET-MODEL cut-1', 60000); check(/another part/.test(v) && /ready/.test(v) && await same('cut-1'), 'another part is refused, a whole one starts again', v);
    // wrong contents, too much, nothing there
    mood = (q, r) => { const d = Buffer.from(files.bad); d[1000] ^= 1; r.writeHead(200, { 'Content-Length': d.length }); r.end(d); return true; };
    v = await say('GET-MODEL bad', 60000); check(/checksum is wrong/.test(v) && !/bad/.test(await say('MODELS')), 'a wrong SHA-256: not kept', v);
    mood = (q, r) => { r.writeHead(200, { 'Content-Length': 400000 }); r.end(Buffer.alloc(400000)); return true; }; v = await say('GET-MODEL bad', 60000); check(/more than it should/.test(v), 'more than it should be', v);
    mood = (q, r) => { r.writeHead(404); r.end('no'); return true; }; asked = []; v = await say('GET-MODEL gone', 60000); check(/does not have it/.test(v) && /give up/.test(v) && asked.length === 5, '404: five times, then no more', v);
    v = await say('GET-MODEL big', 60000); check(/give up|full/.test(v), 'a very large one', v); mood = () => {}; v = await say('DECIMAL S" x" 60000000 S" ' + 'a'.repeat(64) + '" NEW-MODEL'); check(/ ok/.test(v), 'another takes the place of what was on its way', v);
    v = await say('GET-MODEL nothing'); check(/nothing \?/.test(v), 'a name that is not in the list', v); v = await say('7 .'); check(/^7  ok/.test(v), 'the prompt lives', v);
    good.close(); evil.close(); fs.rmSync(dir, { recursive: true, force: true });
  },
};
(async () => { const want = process.argv.slice(2); for (const n in parts) if (!want.length || want.includes(n)) { const m = await start(n, n === 'net' ? ['-netdev', 'user,id=n', '-device', 'virtio-net-device,netdev=n'] : []); try { await parts[n](m); } catch (e) { check(false, e.stack, m.c.heard().slice(-300)); } finally { await m.stop(); } } process.exit(failed); })();
