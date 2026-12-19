#!/usr/bin/env node
// The WAD and the Forth sources behind it, as forth/load.fth reads them:
//   ramdisk.js out wad file.fth ...
const fs = require('fs'), path = require('path');
const [out, wadFile, ...files] = process.argv.slice(2);
const cell = n => { const b = Buffer.alloc(4); b.writeUInt32LE(n); return b; };
const pad = (b, n) => Buffer.concat([b, Buffer.alloc(-b.length & n - 1)]);
const wad = fs.readFileSync(wadFile);
if (wad.toString('latin1', 0, 4) !== 'IWAD' || wad.readUInt32LE(8) + 16 * wad.readUInt32LE(4) !== wad.length)
  throw Error(wadFile + ': its directory is not at the end');
fs.writeFileSync(out, Buffer.concat([pad(wad, 16), ...files.flatMap(f => {
  const text = fs.readFileSync(f);
  return [cell(text.length), Buffer.from(path.basename(f).padEnd(16).slice(0, 16)), pad(text, 4)];
}), cell(0)]));
