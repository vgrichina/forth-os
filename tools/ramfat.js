#!/usr/bin/env node
// A 64 MB FAT16 disk for the phone's memory, see forth/ramdisk.fth:
//   ramfat.js out kernel [dir/]=file ...
// A name that is not 8.3 gets entries for long names. Only the start of the disk, as far as there are files, goes into the boot
// image: up to 9 MB of it as the ramdisk, out. The rest goes behind the kernel, out.kernel.
const fs = require('fs'), path = require('path');
const [out, kernel, ...args] = process.argv.slice(2);
const SECTORS = 0x20000, START = 1, FAT = 128, PER = 4, ROOTS = 512, DATA = START + 1 + 2 * FAT + ROOTS / 16;
const disk = Buffer.alloc(SECTORS * 512), fat = Buffer.alloc(FAT * 512);
fat.writeUInt32LE(0xFFFFFFF8, 0);
disk.write('FORTH-OS', 0); disk[0x1C2] = 6; disk.writeUInt32LE(START, 0x1C6); disk.writeUInt32LE(SECTORS - START, 0x1CA);
const boot = disk.subarray(START * 512);
boot.write('\xEB\x3C\x90FORTH-OS', 'latin1');
boot.writeUInt16LE(512, 11); boot[13] = PER; boot.writeUInt16LE(1, 14); boot[16] = 2; boot.writeUInt16LE(ROOTS, 17);
boot.writeUInt32LE(SECTORS - START, 32); boot[21] = 0xF8; boot.writeUInt16LE(FAT, 22); boot.write('FAT16   ', 54);
for (const b of [disk, boot]) b.writeUInt16LE(0xAA55, 510);
let next = 2;
const store = b => {                    // the first cluster, or 0 if empty
  const n = Math.ceil(b.length / 512 / PER), first = next; if (!n) return 0;
  b.copy(disk, (DATA + (first - 2) * PER) * 512);
  for (let i = 0; i < n; i++, next++) fat.writeUInt16LE(i < n - 1 ? next + 1 : 0xFFFF, next * 2);
  if (DATA + (next - 2) * PER > SECTORS) throw Error('the disk is full');
  return first;
};
let nth = 0;
const entry = (name, attr, cluster, size, t) => {
  const short = name.toUpperCase(), fits = /^(\.{1,2}|[^.]{1,8}(\.[^.]{1,3})?)$/.test(short);
  const m = (fits ? short : short.slice(0, 4) + '~' + ++nth + short.slice(-4)).match(/^(\.{1,2}|[A-Z0-9_$~!#%&@^-]{1,8})(?:\.([A-Z0-9_$~!#%&@^-]{1,3}))?$/);
  if (!m) throw Error('cannot name ' + name);
  const e = Buffer.alloc(32); e.write(m[1].padEnd(8) + (m[2] || '').padEnd(3), 'latin1'); e[11] = attr;
  e.writeUInt16LE(t.getHours() << 11 | t.getMinutes() << 5, 22);
  e.writeUInt16LE(t.getFullYear() - 1980 << 9 | t.getMonth() + 1 << 5 | t.getDate(), 24);
  e.writeUInt16LE(cluster, 26); e.writeUInt32LE(size, 28);
  if (fits) return e;
  const sum = e.subarray(0, 11).reduce((s, c) => ((s & 1) << 7 | s >> 1) + c & 255, 0), long = [e];
  for (let i = 0; i * 13 < name.length; i++) {            // 13 letters each, the last part first
    const l = Buffer.alloc(32), part = Buffer.alloc(26, 255), last = (i + 1) * 13 >= name.length;
    part.write(name.slice(i * 13, (i + 1) * 13) + '\0', 'utf16le');
    l[0] = i + 1 | (last ? 64 : 0); l[11] = 15; l[13] = sum;
    part.copy(l, 1, 0, 10); part.copy(l, 14, 10, 22); part.copy(l, 28, 22); long.unshift(l);
  }
  return Buffer.concat(long);
};
const dirs = { '': [] }, now = new Date();
for (const a of args) {
  const [, dir, file] = a.match(/^(?:(\w*)\/=)?(.*)$/), b = fs.readFileSync(file);
  (dirs[dir || ''] ||= []).push(entry(path.basename(file), 32, store(b), b.length, fs.statSync(file).mtime));
}
for (const d in dirs) if (d) {
  const at = next, b = Buffer.concat([entry('.', 16, at, 0, now), entry('..', 16, 0, 0, now), ...dirs[d]]);
  dirs[''].push(entry(d, 16, store(Buffer.concat([b, Buffer.alloc(32)])), 0, now));
}
if (dirs[''].length > ROOTS) throw Error('too many files');
Buffer.concat(dirs['']).copy(disk, (START + 1 + 2 * FAT) * 512);
for (let i = 0; i < 2; i++) fat.copy(disk, (START + 1 + i * FAT) * 512);
const used = (DATA + (next - 2) * PER) * 512, first = Math.min(used, 9 << 20), REST = 0x881000 - 0x80000;
disk.writeUInt32LE(used, 16); disk.writeUInt32LE(first, 20);
const forth = fs.readFileSync(kernel), all = Buffer.alloc(REST + used - first);
if (forth.length > REST) throw Error('the kernel is too big');
forth.copy(all); disk.copy(all, REST, first, used);
fs.writeFileSync(out, disk.subarray(0, first)); fs.writeFileSync(out + '.kernel', used > first ? all : forth);
console.log(`disk: ${used >> 10} KB used, ${first >> 10} of them as the ramdisk`);
