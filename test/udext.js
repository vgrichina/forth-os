// Generate an ordinary ext4 image with the Android SDK's mke2fs and a small
// mirrored GPT for the phone reader. All paths are under a new build directory.
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { crc32 } = require('node:zlib');
const assert = require('node:assert/strict');

module.exports = function fixture(dir = fs.mkdtempSync('build/udext-'), samples = []) {
  const root = path.join(dir, 'root');
  const image = path.join(dir, 'ext.img');
  const disk = path.join(dir, 'mock.img');
  fs.mkdirSync(path.join(root, 'media', 'sample'), { recursive: true });
  const bytes = Buffer.alloc(9001);
  for (let i = 0; i < bytes.length; i++) bytes[i] = (i * 13 + 7) & 255;
  fs.writeFileSync(path.join(root, 'media/sample/data.bin'), bytes);
  for (const file of samples) {
    fs.copyFileSync(file, path.join(root, 'media/sample', path.basename(file)));
  }
  const mk = execFileSync('which', ['mke2fs'], { encoding: 'utf8' }).trim();
  const config = path.join(path.dirname(mk), 'mke2fs.conf');
  const env = { ...process.env };
  if (fs.existsSync(config)) env.MKE2FS_CONFIG = config;
  execFileSync(mk, ['-q', '-t', 'ext4', '-b', '4096', '-I', '256',
    '-O', 'has_journal,extent,filetype,^64bit,^metadata_csum', '-d', root, image, '2048'], { env });
  const ext = fs.readFileSync(image);
  const sb = ext.subarray(1024);
  assert.equal(sb.readUInt16LE(0x38), 0xef53);
  assert.equal(sb.readUInt32LE(0x18), 2);
  assert.equal(sb.readUInt32LE(0x5c) & 4, 4);
  const incompat = sb.readUInt32LE(0x60);
  assert.equal(incompat & 0x46, 0x42); // extents, file types, clean journal
  console.log('Synthetic ext4 incompat flags 0x' + incompat.toString(16));
  const prefix = Buffer.alloc(64 * 512);
  const header = prefix.subarray(512, 512 + 92);
  const entries = prefix.subarray(1024, 1024 + 16384);
  Buffer.from('af3dc60f838472478e793d69d8477de4', 'hex').copy(entries);
  Buffer.from('33221100554477668899aabbccddeeff', 'hex').copy(entries, 16);
  entries.writeUInt32LE(64, 32);
  entries.writeUInt32LE(63 + ext.length / 512, 40);
  entries.write('sample', 56, 'utf16le');
  header.write('EFI PART');
  header.writeUInt32LE(0x10000, 8);
  header.writeUInt32LE(92, 12);
  header.writeUInt32LE(1, 24);
  const backup = Buffer.alloc(40 * 512);
  const last = 64 + ext.length / 512 + 39;
  // Protective MBR covering the GPT disk.
  prefix[450] = 0xee;
  prefix.writeUInt32LE(1, 454);
  prefix.writeUInt32LE(last, 458);
  prefix.writeUInt16LE(0xaa55, 510);
  header.writeUInt32LE(last, 32);
  header.writeUInt32LE(34, 40);
  header.writeUInt32LE(last - 33, 48);
  Buffer.from('efcdab89674523458190abcdef012345', 'hex').copy(header, 56);
  header.writeUInt32LE(2, 72);
  header.writeUInt32LE(128, 80);
  header.writeUInt32LE(128, 84);
  header.writeUInt32LE(crc32(entries), 88);
  header.writeUInt32LE(crc32(header), 16);
  entries.copy(backup, 7 * 512);
  const mirror = backup.subarray(39 * 512, 39 * 512 + 92);
  header.copy(mirror);
  mirror.writeUInt32LE(last, 24);
  mirror.writeUInt32LE(1, 32);
  mirror.writeUInt32LE(last - 32, 72);
  mirror.writeUInt32LE(0, 16);
  mirror.writeUInt32LE(crc32(mirror), 16);
  fs.writeFileSync(disk, Buffer.concat([prefix, ext, backup]));
  return disk;
};
