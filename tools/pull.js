#!/usr/bin/env node
// Copies a partition of the phone to a file, over USB. Reads only; there is no way back.
//   phone.js lock NAME; phone.js run NAME forth/emmc.fth forth/pull.fth; then
//   pull.js NAME [-t seconds] [-q] partition file
// Stops after so many seconds; the same command goes on from there later. Damaged pieces are
// asked for again. At the end the phone reads the partition once more and its CRC-32 of that
// must be the file's. -q: do not print the SHA-256. Nothing of the contents is ever printed.
const fs = require('fs'), path = require('path'), zlib = require('zlib'), crypto = require('crypto');
const { execFileSync, spawnSync } = require('child_process');
const PORT = '/dev/cu.usbmodemFORTH1', LOCK = path.join(__dirname, '../build/phone.lock');
const args = process.argv.slice(2), name = args.shift();
let seconds = 240, quiet = false;
while (/^-/.test(args[0])) { const o = args.shift(); if (o === '-t') seconds = +args.shift(); if (o === '-q') quiet = true; }
const [partition, file] = args;
const die = (code, text) => { console.error(text); process.exit(code); };
const sleep = ms => new Promise(r => setTimeout(r, ms));
if (!file || !/^\w+$/.test(partition)) die(1, 'pull.js NAME [-t seconds] [-q] partition file');
const holder = () => { try { return fs.readFileSync(LOCK, 'utf8').split('\n')[0]; } catch { return null; } };
if (holder() !== name) die(1, 'reserve the phone first: phone.js lock ' + name);
const touch = () => fs.writeFileSync(LOCK, name + '\n' + Date.now());
if (spawnSync('lsof', ['-t', PORT], { encoding: 'utf8' }).stdout.trim()) die(1, 'another program has the port open');
process.umask(0o077);

const open = () => fs.openSync(PORT, fs.constants.O_RDWR | fs.constants.O_NOCTTY | fs.constants.O_NONBLOCK);
const held = open(), fd = open();                // a handle given to a child turns blocking
execFileSync('stty', ['raw', '-echo'], { stdio: [held, 'ignore', 'inherit'], timeout: 5000 });
const chunk = Buffer.alloc(1 << 17);
let got = Buffer.alloc(0);
const more = async (limit = 10) => {             // wait for something new in got
  for (const t = Date.now(); ;) {
    let n = 0;
    try { n = fs.readSync(fd, chunk, 0, chunk.length); } catch (e) { if (e.code !== 'EAGAIN') die(2, 'the phone is gone'); }
    if (n) { got = Buffer.concat([got, chunk.subarray(0, n)]); return true; }
    if (Date.now() - t > limit * 1000) return false;
    if (Date.now() - t > 100) await sleep(1);      // the Mac loses bytes if nobody reads for a millisecond
  }
};
const say = line => fs.writeSync(fd, line + '\r');
// Run a line and give what it printed
async function ask(line, limit) {
  while (await more(.2)); got = Buffer.alloc(0);
  say(line);
  for (;;) {
    const s = got.toString('latin1');
    if (/ ok\r\n$/.test(s)) return s.slice(s.indexOf('\r\n') + 2, -5);
    if (/\?( line \w+ ?)?\r\n$/.test(s)) die(1, 'the phone refuses: ' + line);
    if (!await more(limit)) die(2, 'no answer to: ' + line);
  }
}
const hex = n => n.toString(16).toUpperCase(), PIECE = 256, mb = n => (n / 1e6).toFixed(1) + ' MB';

(async () => {
  await ask('HEX');
  const [sectors, start] = (await ask(`S" ${partition}" PARTITION U. U.`, 20)).trim().split(/\s+/).map(x => parseInt(x, 16));
  if (!sectors) die(1, 'no such partition');
  const count = Math.ceil(sectors / PIECE), part = file + '.part', mapFile = file + '.map';
  if (fs.existsSync(file)) die(1, file + ' is there already');
  const out = fs.openSync(part, fs.existsSync(part) ? 'r+' : 'w+', 0o600);
  let map = fs.existsSync(mapFile) ? fs.readFileSync(mapFile) : Buffer.alloc(count);
  if (map.length !== count) die(1, 'the map is of another size');
  fs.ftruncateSync(out, sectors * 512);
  const began = Date.now(); let bytes = 0, sent = 0, bad = 0;
  const save = () => { fs.fsyncSync(out); fs.writeFileSync(mapFile, map, { mode: 0o600 }); touch(); };
  const left = () => map.reduce((n, x) => n + !x, 0);
  while (left()) {
    if (Date.now() - began > seconds * 1000) { save(); console.log(`${partition}: ${left()} of ${count} pieces left, to be continued`); process.exit(3); }
    // the next gap, 32 MB of it at most
    const first = map.indexOf(0); let n = 0;
    while (n < 256 && first + n < count && !map[first + n]) n++;
    while (got.length) { got = Buffer.alloc(0); await more(.05); }
    say(`${hex(start + first * PIECE)} ${hex(Math.min(n * PIECE, sectors - first * PIECE))} SEND-SECTORS`);
    let due = first;
    while (due < first + n) {
      const size = Math.min(PIECE, sectors - due * PIECE) * 512, at = got.indexOf('BLK!');
      if (at >= 0 && got.length >= at + 16) {
        const sector = got.readUInt32LE(at + 4), length = got.readUInt32LE(at + 8), sum = got.readUInt32LE(at + 12);
        if (sector !== start + due * PIECE || length && length !== size) { bad++; break; }
        if (got.length >= at + 16 + length) {
          const data = length ? got.subarray(at + 16, at + 16 + length) : Buffer.alloc(size);
          if (zlib.crc32(data) === sum) { fs.writeSync(out, data, 0, size, due * PIECE * 512); map[due] = 1; } else bad++;
          got = got.subarray(at + 16 + length); bytes += size; sent += length; due++;
          continue;
        }
      }
      if (!await more(6)) { bad++; break; }
    }
    if (bad > 50) { save(); die(2, 'too many damaged pieces'); }
    if (due < first + n) { while (await more(.5)) got = Buffer.alloc(0); }
    save();
  }
  const took = (Date.now() - began) / 1000;
  if (bytes) console.log(`${partition}: ${mb(bytes)} in ${took.toFixed(1)} s, ${mb(bytes / took)}/s; sent ${mb(sent)}, the rest is zeros; ${bad} repeated`);
  let sum = 0; const sha = crypto.createHash('sha256'), b = Buffer.alloc(1 << 20);
  for (let at = 0, n; (n = fs.readSync(out, b, 0, b.length, at)); at += n) { sum = zlib.crc32(b.subarray(0, n), sum); sha.update(b.subarray(0, n)); }
  const again = Date.now();
  const theirs = parseInt(await ask(`${hex(start)} ${hex(sectors)} SUM-SECTORS U.`, 600), 16);
  if (theirs !== sum) { fs.rmSync(mapFile, { force: true }); die(1, partition + ': a second read differs; start over'); }
  fs.closeSync(out); fs.renameSync(part, file); fs.rmSync(mapFile, { force: true });
  console.log(`${partition}: start ${start}, ${sectors} sectors; a second read of it (${((Date.now() - again) / 1000).toFixed(1)} s) has the same CRC-32`);
  if (!quiet) console.log(`${partition}: SHA-256 ${sha.digest('hex')}`);
  process.exit(0);
})();
