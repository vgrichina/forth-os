#!/usr/bin/env node
// Raw external-volume payloads. The key is a separate 16-byte file.
// CBC does not authenticate data. Use essdisk.js for immutable authenticated images.
const fs = require('node:fs');
const crypto = require('node:crypto');

function size(fd) {
  const stat = fs.fstatSync(fd);
  if (!stat.isFile() || !stat.size || stat.size % 512 || stat.size / 512 > 0xffffffff)
    throw Error('expected a regular file with 1..4294967295 whole sectors');
  return stat.size / 512;
}

function transform(key, sector, buf, encrypt) {
  const salt = crypto.createHash('sha256').update(key).digest();
  const ecb = crypto.createCipheriv('aes-256-ecb', salt, null).setAutoPadding(false);
  const number = Buffer.alloc(16);
  const cipher = encrypt ? crypto.createCipheriv : crypto.createDecipheriv;
  for (let at = 0; at < buf.length; at += 512) {
    number.writeUInt32LE(sector++);
    const cbc = cipher('aes-128-cbc', key, ecb.update(number)).setAutoPadding(false);
    cbc.update(buf.subarray(at, at + 512)).copy(buf, at);
    cbc.final();
  }
  ecb.final();
  salt.fill(0);
}

function transfer(fd, buf, offset, write) {
  for (let at = 0; at < buf.length;) {
    const n = (write ? fs.writeSync : fs.readSync)(fd, buf, at, buf.length - at, offset + at);
    if (!n) throw Error('short disk transfer');
    at += n;
  }
}

function create(input, output, secret, layout) {
  const src = fs.openSync(input, 'r');
  const key = crypto.randomBytes(16);
  let dst;
  try {
    const count = size(src);
    const { offset, finish } = layout ? layout(count) : { offset: 0 };
    dst = fs.openSync(output, 'wx', 0o600);
    fs.writeFileSync(secret, key, { flag: 'wx', mode: 0o600 });
    const chunk = Buffer.alloc(1024 * 1024);
    for (let i = 0; i < count; i += chunk.length / 512) {
      const part = chunk.subarray(0, (count - i) * 512);
      transfer(src, part, i * 512, false);
      transform(key, i, part, true);
      transfer(dst, part, offset + i * 512, true);
    }
    if (finish) finish(dst);
    fs.fsyncSync(dst);
  } finally {
    key.fill(0);
    fs.closeSync(src);
    if (dst !== undefined) fs.closeSync(dst);
  }
}

function open(image, secret, writable = false) {
  const key = fs.readFileSync(secret);
  if (key.length !== 16) throw Error('expected a 16-byte volume key');
  let fd, sectors;
  function close() {
    key.fill(0);
    if (fd !== undefined) fs.closeSync(fd);
    fd = undefined;
  }
  try {
    fd = fs.openSync(image, writable ? 'r+' : 'r');
    sectors = size(fd);
  } catch (e) { close(); throw e; }
  function check(start, count) {
    if (fd === undefined) throw Error('closed volume');
    if (!Number.isSafeInteger(start) || start < 0 || !Number.isSafeInteger(count) ||
        count < 1 || start + count > sectors) throw RangeError('invalid sector range');
  }
  return {
    sectors, close,
    read(start, count = 1) {
      check(start, count);
      const buf = Buffer.alloc(count * 512);
      transfer(fd, buf, start * 512, false);
      transform(key, start, buf, false);
      return buf;
    },
    write(start, data) {
      if (!writable) throw Error('read-only volume');
      if (!Buffer.isBuffer(data)) throw TypeError('expected a Buffer');
      check(start, data.length / 512);
      const buf = Buffer.from(data);
      transform(key, start, buf, true);
      transfer(fd, buf, start * 512, true);
      fs.fsyncSync(fd);
    }
  };
}
module.exports = { create, open };
if (require.main === module) {
  if (process.argv.length !== 5) throw Error('usage: node tools/essblock.js plain.img raw.img raw.key');
  create(...process.argv.slice(2));
}
