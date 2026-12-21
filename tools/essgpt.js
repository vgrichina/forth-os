#!/usr/bin/env node
// Build a new GPT image around one encrypted ext4 partition. Never edit a device.
const fs = require('node:fs');
const path = require('node:path');
const { randomUUID } = require('node:crypto');
const { crc32 } = require('node:zlib');
const { create } = require('./essblock.js');

function guid(str) {
  const b = Buffer.from(str.replaceAll('-', ''), 'hex');
  b.subarray(0, 4).reverse();
  b.subarray(4, 6).reverse();
  b.subarray(6, 8).reverse();
  return b;
}

function layout(count, id) {
  const meta = 2048, first = meta + 32768; // 1 MiB alignment, 16 MiB reserved metadata
  const last = first + count + 32;
  if (last >= 0xffffffff) throw RangeError('disk exceeds 32-bit sector count');
  const table = Buffer.alloc(16384);
  function entry(at, type, uuid, start, length, label) {
    guid(type).copy(table, at);
    guid(uuid).copy(table, at + 16);
    table.writeUInt32LE(start, at + 32);
    table.writeUInt32LE(start + length - 1, at + 40);
    table.write(label, at + 56, 'utf16le');
  }
  entry(0, '19a710a2-b3ca-11e4-b026-10604b889dcf', randomUUID(), meta, first - meta, 'android_meta');
  entry(128, '193d1ea4-b3ca-11e4-b075-10604b889dcf', id, first, count, 'android_expand');
  const disk = guid(randomUUID());
  function header(at, other, entries) {
    const b = Buffer.alloc(512);
    b.write('EFI PART');
    b.writeUInt32LE(0x10000, 8);
    b.writeUInt32LE(92, 12);
    b.writeUInt32LE(at, 24);
    b.writeUInt32LE(other, 32);
    b.writeUInt32LE(34, 40);
    b.writeUInt32LE(last - 33, 48);
    disk.copy(b, 56);
    b.writeUInt32LE(entries, 72);
    b.writeUInt32LE(128, 80);
    b.writeUInt32LE(128, 84);
    b.writeUInt32LE(crc32(table), 88);
    b.writeUInt32LE(crc32(b.subarray(0, 92)), 16);
    return b;
  }
  const mbr = Buffer.alloc(512);
  mbr.set([0, 0, 2, 0, 0xee, 255, 255, 255, 1], 446);
  mbr.writeUInt32LE(last, 458);
  mbr.writeUInt16LE(0xaa55, 510);
  return {
    offset: first * 512,
    finish(fd) {
      for (const [sector, bytes] of [[last - 32, table], [last, header(last, 1, last - 32)],
        [2, table], [1, header(1, last, 2)], [0, mbr]]) {
        if (fs.writeSync(fd, bytes, 0, bytes.length, sector * 512) !== bytes.length)
          throw Error('short GPT write');
      }
    }
  };
}

function pack(input, output, keys) {
  const fd = fs.openSync(input, 'r');
  try {
    const sb = Buffer.alloc(1024);
    if (!fs.fstatSync(fd).isFile() || fs.readSync(fd, sb, 0, 1024, 1024) !== 1024 ||
        sb.readUInt16LE(56) !== 0xef53) throw Error('expected a standalone ext filesystem image');
  } finally { fs.closeSync(fd); }
  const id = randomUUID();
  fs.mkdirSync(keys, { recursive: true, mode: 0o700 });
  create(input, output, path.join(keys, id + '.key'), count => layout(count, id));
  return id;
}
module.exports = pack;
if (require.main === module) {
  if (process.argv.length !== 5) throw Error('usage: node tools/essgpt.js ext4.img disk.img key-directory');
  console.log('PARTUUID=' + pack(...process.argv.slice(2)));
}
