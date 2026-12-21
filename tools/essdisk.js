#!/usr/bin/env node
// Seal a sector-aligned disk image for forth/essdisk.fth. Never reuse a volume key.
const fs = require('node:fs');
const { createCipheriv, createHash, createHmac, randomBytes } = require('node:crypto');

function seal(plain) {
  if (!plain.length || plain.length % 512 || plain.length + 32 >= 0x7fffffff)
    throw Error('expected a nonempty disk of whole 512-byte sectors below 2 GiB');
  const key = randomBytes(32);
  const derive = use => createHmac('sha256', key).update('forth-volume-v1/' + use).digest();
  const aes = derive('aes').subarray(0, 16);
  const salt = createHash('sha256').update(aes).digest();
  const out = Buffer.alloc(plain.length + 32);
  const number = Buffer.alloc(16);
  const ecb = createCipheriv('aes-256-ecb', salt, null).setAutoPadding(false);
  for (let at = 0; at < plain.length; at += 512) {
    number.writeUInt32LE(at / 512);
    const cbc = createCipheriv('aes-128-cbc', aes, ecb.update(number)).setAutoPadding(false);
    cbc.update(plain.subarray(at, at + 512)).copy(out, at);
    cbc.final();
  }
  ecb.final();
  createHmac('sha256', derive('mac')).update(out.subarray(0, plain.length)).digest().copy(out, plain.length);
  return { image: out, key };
}
module.exports = seal;

if (require.main === module) {
  const [input, output, secret] = process.argv.slice(2);
  if (!secret || process.argv.length !== 5)
    throw Error('usage: node tools/essdisk.js disk.img volume.bin volume.key');
  const { image, key } = seal(fs.readFileSync(input));
  const options = { flag: 'wx', mode: 0o600 };
  try {
    fs.writeFileSync(secret, key, options);
    fs.writeFileSync(output, image, options);
  } finally { key.fill(0); }
}
