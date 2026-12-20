// Host persistence and Linux dm-crypt interoperability on synthetic files.
const fs = require('node:fs');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const { create, open } = require('../tools/essblock.js');
const dir = fs.mkdtempSync('build/essblock-');
const input = dir + '/plain', image = dir + '/disk', key = dir + '/secret';
const plain = crypto.randomBytes(2050 * 512);
fs.writeFileSync(input, plain);
create(input, image, key);
assert.throws(() => create(input, image, key), { code: 'EEXIST' });
assert.equal(fs.statSync(image).size, plain.length);
assert.equal(fs.statSync(key).size, 16);
assert.equal(fs.statSync(key).mode & 0o077, 0);
let disk = open(image, key);
assert.deepEqual(disk.read(0, disk.sectors), plain);
assert.throws(() => disk.write(0, plain), /read-only/);
disk.close();
assert.throws(() => disk.read(0), /closed/);
disk = open(image, key, true);
assert.throws(() => disk.write(1, Buffer.alloc(511)), RangeError);
assert.throws(() => disk.write(2049, Buffer.alloc(1024)), RangeError);
assert.throws(() => disk.read(-1), RangeError);
const patch = crypto.randomBytes(1024);
patch.copy(plain, 2047 * 512);
disk.write(2047, patch);
disk.close();
disk = open(image, key);
assert.deepEqual(disk.read(0, disk.sectors), plain);
disk.close();

// A sparse file exercises the last sector of a volume larger than 2 GiB.
fs.truncateSync(image, 2 ** 31 + 1024);
disk = open(image, key, true);
disk.write(2 ** 22, patch);
disk.close();
disk = open(image, key);
assert.deepEqual(disk.read(2 ** 22, 2), patch);
disk.close();

// Linux 6.12.123, dm-crypt aes-cbc-essiv:sha256, zero key, zero IV offset.
fs.writeFileSync(image, Buffer.alloc(2048));
fs.writeFileSync(key, Buffer.alloc(16));
disk = open(image, key, true);
disk.write(0, Buffer.alloc(2048));
disk.close();
assert.equal(crypto.createHash('sha256').update(fs.readFileSync(image)).digest('hex'),
  '11f6ab2cc0f931b6dab4230e958ff5a740c7ff5abaaf9283c264c085220875f8');
for (const file of [input, image, key]) fs.unlinkSync(file);
fs.rmdirSync(dir);
console.log('Host persistence, bounds and dm-crypt match passed');
