#!/usr/bin/env node
// put.js [-n NAME] file[=name] ...     puts large files into the phone's store over USB, see forth/store.fth
// put.js [-n NAME] speed [MB]          how fast that is: so many MB of noise, 32 if none are given, go there and are removed
// In pieces of 128 KB, each with a CRC-32. The phone tells the sums of what it has, and only what differs is sent: so the same
// command goes on after a break. Between two pieces the prompt works as ever: what is typed here meanwhile goes to it.
// At the end the phone takes the SHA-256 of it all, and only then the file has its name there.
const fs = require('fs'), path = require('path'), zlib = require('zlib'), crypto = require('crypto');
const { take, frame, open, sleep } = require('./port.js'), PIECE = 1 << 17;
// heard() gives what came since the last time, send(bytes) sends all of them, typed() a line to run in between, or nothing
async function put(name, data, { send, heard, typed = () => {}, say = () => {} }) {
  if (/[\s"]/.test(name)) throw Error(`${name}: no blanks and quotes in a name`);
  let h = '';
  const until = async (re, ms, what) => { for (let t = Date.now(); ;) { const s = heard(); if (s) { h += s; t = Date.now(); } if (re.test(h)) return h;
    if (Date.now() - t > ms) throw Error(`no answer to ${what}: ${JSON.stringify(h.slice(-200))}`); await sleep(s || Date.now() - t < 50 ? 0 : 1); } };
  const END = /( ok|\?( line \w+ ?)?)\r?\n$/, line = async s => { heard(); h = ''; await send(Buffer.from(frame(s), 'latin1')); };
  const ask = async (s, ms = 5000, all) => { await line(s); await until(END, ms, s); const a = h.replace(/\r/g, '').replace(/^[^\n]*\n/, '');
    if (!all && !/ ok\n$/.test(a)) throw Error(a.trim().split('\n').pop()); return a; };
  await sleep(50); if (!/^0 /.test(await ask('( tool ) S" NEW-MODEL" FIND 0= .'))) throw Error('there is no store in this image');
  await ask(`( tool ) S" ${name}" DECIMAL ${data.length} S" ${crypto.createHash('sha256').update(data).digest('hex')}" NEW-MODEL`);
  const part = i => data.subarray(i * PIECE, (i + 1) * PIECE), n = Math.ceil(data.length / PIECE), began = Date.now(); let sent = 0, bad = 0, inPieces = 0;
  for (let round = 0; ; round++) {
    const there = (await ask('( tool ) NEW-SUMS', 20000)).match(/[0-9A-F]+(?= )/g).map(x => parseInt(x, 16));
    const todo = [...Array(n).keys()].filter(i => there[i] !== zlib.crc32(part(i))); if (!todo.length) break;
    if (round > 9 || bad > 50) throw Error(`${todo.length} pieces do not arrive`);
    if (!round && todo.length < n) say(`${n - todo.length} of ${n} pieces are there already`);
    for (const i of todo) {
      const t = Date.now(), b = part(i); await line(`( tool ) HEX ${i.toString(16)} ${zlib.crc32(b).toString(16)} NEW-PIECE`);
      await until(/#|\?/, 5000, 'PIECE'); if (/\?/.test(h)) { bad++; await until(END, 3000, 'PIECE'); continue; }
      await send(b); await until(END, 5000, 'a piece'); if (!/ ok\r?\n$/.test(h)) { bad++; continue; }
      sent += b.length; inPieces += Date.now() - t;
      for (let l; l = typed();) say(await ask(l, 20000, true));
    }
  }
  const took = (Date.now() - began) / 1000, t = Date.now(); await ask('( tool ) NEW-DONE', 120000);
  return { sent, took, bad, check: (Date.now() - t) / 1000, inPieces: inPieces / 1000 };
}
module.exports = { put };
if (require.main === module) (async () => {
  await take(); const { fd, heard } = open(), lines = []; let rest = '';
  if (process.argv[2]) process.stdin.on('data', d => { rest += d; const l = rest.split(/\r?\n/); rest = l.pop(); lines.push(...l.filter(x => x)); }).on('error', () => {});
  const send = async b => { for (let i = 0, t = Date.now(); i < b.length;) try { const n = fs.writeSync(fd, b, i, Math.min(b.length - i, 65536)); i += n; if (n) t = Date.now(); else await sleep(0); }
    catch (e) { if (e.code !== 'EAGAIN' || Date.now() - t > 5000) throw Error('the phone takes nothing: ' + e.code); await sleep(0); } };
  const how = { send, heard, typed: () => lines.shift(), say: s => console.log(s.trim()) }, args = process.argv.slice(2);
  const tell = (name, size, r) => console.log(`ok   ${name}: ${size} bytes, ${(r.sent / 1e6).toFixed(1)} MB sent in ${r.took.toFixed(1)} s, ${(r.sent / 1e6 / (r.inPieces || 1)).toFixed(1)} MB/s, ${r.bad} pieces again; its SHA-256 there took ${r.check.toFixed(2)} s`);
  if (args[0] === 'speed') { const d = crypto.randomBytes((+args[1] || 32) * 1e6); tell('speed-test', d.length, await put('speed-test', d, how)); await send(Buffer.from(frame('( tool ) S" speed-test" FORGET-MODEL'))); await sleep(300); }
  else for (const a of args) { const [file, name = path.basename(file).replace(/\.\w+$/, '')] = a.split('='), d = fs.readFileSync(file); tell(name, d.length, await put(name, d, how)); }
  process.exit(0);
})().catch(e => { console.log('BAD ', e.message); process.exit(1); });
