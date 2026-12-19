#!/usr/bin/env node
// Copies files into a directory of the box's disk, while the box is off:
//   disk.js disk.img doom doom/*.fth build/doom1.wad
// The directory is made in the root if it is missing; files of the same name are replaced.
// Nothing else changes. All is done on a copy, which takes the place of the disk at the end.
// FAT16 in the first partition, as run.sh makes it; names must be 8.3.
const fs = require('fs'), path = require('path'), { spawnSync } = require('child_process');
const [img, dirName, ...files] = process.argv.slice(2);
const die = text => { console.error('disk.js: ' + text); process.exit(1); };
if (!files.length) die('disk.img directory file...');
const short = name => {
  const m = name.toUpperCase().match(/^([A-Z0-9_$~!#%&@^-]{1,8})(?:\.([A-Z0-9_$~!#%&@^-]{1,3}))?$/) || die('not an 8.3 name: ' + name);
  return m[1].padEnd(8) + (m[2] || '').padEnd(3);
};
for (const f of [dirName, ...files]) short(path.basename(f));
const users = spawnSync('lsof', ['-t', img], { encoding: 'utf8' });
if (!users.error && users.stdout.trim()) die(img + ' is in use: power the box off first (BYE)');

const copy = img + '.new';
fs.copyFileSync(img, copy, fs.constants.COPYFILE_FICLONE);
const fd = fs.openSync(copy, 'r+');
process.on('exit', () => fs.rmSync(copy, { force: true }));
const read = (at, n) => { const b = Buffer.alloc(n); if (fs.readSync(fd, b, 0, n, at) !== n) die('the disk ends early'); return b; };
const write = (at, b) => fs.writeSync(fd, b, 0, b.length, at);

// --- the volume; offsets in bytes ---
const start = read(0x1C6, 4).readUInt32LE() * 512, boot = read(start, 512);
const word = n => boot.readUInt16LE(n), sectors = word(19) || boot.readUInt32LE(32);
if (word(510) !== 0xAA55 || word(11) !== 512 || !word(22)) die('no FAT16 in the first partition');
const size = boot[13] * 512, fats = boot[16], fatSize = word(22) * 512, root = start + word(14) * 512 + fats * fatSize;
const data = root + word(17) * 32, count = Math.floor((start + sectors * 512 - data) / size);
if (count < 4085 || count > 65524) die('not FAT16');
const fat = read(start + word(14) * 512, fatSize), at = c => data + (c - 2) * size;
const chain = c => { const l = []; for (; c >= 2 && c < 0xFFF0; c = fat.readUInt16LE(c * 2)) { if (l.length > count) die('a chain without end'); l.push(c); } return l; };
let hint = 2;
const allocate = n => {                 // n clusters in a chain
  const l = [];
  for (; l.length < n; hint++) { if (hint >= count + 2) die('the disk is full'); if (!fat.readUInt16LE(hint * 2)) l.push(hint); }
  l.forEach((c, i) => fat.writeUInt16LE(l[i + 1] || 0xFFFF, c * 2));
  return l;
};

// --- a directory: its places on the disk and its entries ---
function directory(cluster) {
  const parts = () => cluster ? chain(cluster).map(c => [at(c), size]) : [[root, data - root]];
  const places = () => parts().flatMap(([a, n]) => Array.from({ length: n / 32 }, (_, i) => a + i * 32));
  const find = name => {                // the entry and the long name entries before it
    let long = '', used = [];
    for (const p of places()) {
      const e = read(p, 32);
      if (!e[0]) return;
      if (e[0] === 0xE5) { long = ''; used = []; continue; }
      if (e[11] === 15) {
        if (e[0] & 64) { long = ''; used = []; }
        long = Buffer.concat([e.subarray(1, 11), e.subarray(14, 26), e.subarray(28)]).toString('utf16le') + long; used.push(p); continue;
      }
      const own = long.replace(/\0[^]*/, '') || e.toString('latin1', 0, 8).trim() + '.' + e.toString('latin1', 8, 11).trim();
      if (!(e[11] & 8) && own.replace(/\.$/, '').toUpperCase() === name.toUpperCase()) return { e, p, used: [...used, p] };
      long = ''; used = [];
    }
  };
  const add = entry => {
    let p = places().find(p => [0, 0xE5].includes(read(p, 1)[0]));
    if (p === undefined) {
      if (!cluster) die('the root directory is full');
      const [c] = allocate(1); fat.writeUInt16LE(c, chain(cluster).pop() * 2); fat.writeUInt16LE(0xFFFF, c * 2);
      p = at(c); write(p, Buffer.alloc(size));
    }
    write(p, entry);
  };
  return { find, add };
}
const entry = (name, attr, cluster, length, t) => {
  const e = Buffer.alloc(32); e.write(name, 'latin1'); e[11] = attr;
  e.writeUInt16LE(t.getHours() << 11 | t.getMinutes() << 5 | t.getSeconds() >> 1, 22);
  e.writeUInt16LE(t.getFullYear() - 1980 << 9 | t.getMonth() + 1 << 5 | t.getDate(), 24);
  e.writeUInt16LE(cluster, 26); e.writeUInt32LE(length, 28); return e;
};

const top = directory(0);
let found = top.find(dirName);
if (found && !(found.e[11] & 16)) die(dirName + ' on the disk is a file');
if (!found) {
  const [c] = allocate(1), now = new Date();
  write(at(c), Buffer.concat([entry('.'.padEnd(11), 16, c, 0, now), entry('..'.padEnd(11), 16, 0, 0, now), Buffer.alloc(size - 64)]));
  top.add(entry(short(dirName), 16, c, 0, now)); found = top.find(dirName);
}
const dir = directory(found.e.readUInt16LE(26));
for (const f of files) {
  const name = path.basename(f), b = fs.readFileSync(f), old = dir.find(name);
  if (old) {
    if (old.e[11] & 17) die(`${dirName}/${name} on the disk is ${old.e[11] & 16 ? 'a directory' : 'read-only'}`);
    for (const c of chain(old.e.readUInt16LE(26))) fat.writeUInt16LE(0, c * 2);
    for (const p of old.used) write(p, Buffer.from([0xE5]));
    hint = 2;
  }
  const clusters = allocate(Math.ceil(b.length / size));
  clusters.forEach((c, i) => write(at(c), b.subarray(i * size, (i + 1) * size)));
  dir.add(entry(short(name), 32, clusters[0] || 0, b.length, fs.statSync(f).mtime));
}
for (let i = 0; i < fats; i++) write(start + word(14) * 512 + i * fatSize, fat);
fs.fsyncSync(fd); fs.closeSync(fd);
fs.renameSync(copy, img);
console.log(`${files.length} files in /${dirName} of ${img}`);
