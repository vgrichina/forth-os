#!/usr/bin/env node
// test/fde-crypto.js: tests forth/fde-crypto.fth on ARM64 QEMU against Node crypto & RFC 7914 / NIST vectors.
// Run ./build.sh first.
const { spawn, execFileSync } = require('child_process');
const crypto = require('crypto'), fs = require('fs');
process.chdir(__dirname + '/../forth');
const out = '../build/fdec-', sleep = ms => new Promise(r => setTimeout(r, ms));
const own = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
fs.mkdirSync('../build', { recursive: true });

const hex = b => b.toString('hex').toUpperCase();
const bytes = (name, b) => `CREATE ${name} ` + [...b].map(x => x.toString(16).toUpperCase() + ' C,').join(' ') + '\n';

// Reference AES-128-CBC-ESSIV:SHA256 encryptor (1 sector = 512 bytes)
function essivEncrypt(dek, sector, plain) {
  const h = crypto.createHash('sha256').update(dek).digest();
  const sblk = Buffer.alloc(16);
  sblk.writeBigUInt64LE(BigInt(sector), 0);
  const eiv = crypto.createCipheriv('aes-256-ecb', h, null).setAutoPadding(false);
  const iv = Buffer.concat([eiv.update(sblk), eiv.final()]);
  const c = crypto.createCipheriv('aes-128-cbc', dek, iv).setAutoPadding(false);
  return Buffer.concat([c.update(plain), c.final()]);
}

// NIST FIPS-197 Appendix C.3 AES-256 vector
const aes256Key = Buffer.from('000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f', 'hex');
const aes256Pt  = Buffer.from('00112233445566778899aabbccddeeff', 'hex');
const aes256Ct  = Buffer.from('8ea2b7ca516745bfeafc49904b496089', 'hex');

// NIST SP800-38A F.2.2 AES-128-CBC vector (2 blocks = 32 bytes)
const aes128Key = Buffer.from('2b7e151628aed2a6abf7158809cf4f3c', 'hex');
const aes128Iv  = Buffer.from('000102030405060708090a0b0c0d0e0f', 'hex');
const aes128Pt  = Buffer.from('6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e51', 'hex');
const aes128Ct  = Buffer.from('7649abac8119b246cee98e9b12e9197d5086cb9b507219ee95db113a917678b2', 'hex');

// ESSIV test sectors
const dek = Buffer.from('0123456789abcdeffedcba9876543210', 'hex');
const secPlain = crypto.createHash('sha512').update('essiv-test-sector').digest();
const sec512 = Buffer.concat(Array(8).fill(secPlain));
const sec0Ct = essivEncrypt(dek, 0, sec512);
const sec2Ct = essivEncrypt(dek, 2, sec512);
const secBigCt = essivEncrypt(dek, 53000000, sec512);

// RFC 7914 scrypt vectors + real Android FDE vector (N=32768, r=8, p=2)
const scryptTests = [
  ['empty', '', '', 16, 1, 1, 64,
    '77d6576238657b203b19ca42c18a0497f16b4844e3074ae8dfdffa3fede21442fcd0069ded0948f8326a753a0fc81f17e8d3e0fb2e0d3628cf35e20c38d18906'],
  ['NaCl', 'password', 'NaCl', 1024, 8, 16, 64,
    'fdbabe1c9d3472007856e7190d01e9fe7c6ad7cbc8237830e77376634b3731622eaf30d92e22a3886ff109279d9830dac727afb94a83ee6d8360cbdfa2cc0640'],
  ['SodiumChloride', 'pleaseletmein', 'SodiumChloride', 16384, 8, 1, 64,
    '7023bdcb3afd7348461c06cd81fd38ebfda8fbba904f8e3ea9b543f6545da1f2d5432955613f0fcf62d49705242a9af9e61e85dc0d651e40dfcf017b45575887'],
  ['AndroidFDE', '8026', '0123456789abcdef', 32768, 8, 2, 32,
    hex(crypto.scryptSync('8026', '0123456789abcdef', 32, { N: 32768, r: 8, p: 2, maxmem: 128 << 20 }))],
];

let harness = `HEX
NATIVE-ON
CREATE OUT64 40 ALLOT
CREATE SCHEV ESSIV-SIZE ALLOT
CREATE TIV 10 ALLOT
: .HEX ( a u -- ) FOR COUNT DUP 4 RSHIFT 9 OVER < IF 7 + THEN 30 + EMIT F AND 9 OVER < IF 7 + THEN 30 + EMIT NEXT DROP ;
${bytes('K128T', aes128Key)}${bytes('IV128T', aes128Iv)}${bytes('C128T', aes128Ct)}
${bytes('DEKT', dek)}${bytes('S0CT', sec0Ct)}${bytes('S2CT', sec2Ct)}${bytes('SBIGCT', secBigCt)}
CREATE SBUF 200 ALLOT
: TEST-AES128  IV128T TIV 10 BYTES C128T OUT64 20 BYTES K128T TIV OUT64 2 FDE-CBC-UNWRAP OUT64 20 .HEX ;
: TEST-ESSIV   ( ct sector -- ) SWAP SBUF 200 BYTES  DEKT SCHEV ESSIV-KEY  SCHEV SWAP 0 SBUF ESSIV-DECRYPT  SBUF 200 OUT64 SHA256  OUT64 20 .HEX ;
NATIVE-OFF
`;
fs.writeFileSync(out + 't.fth', harness);
fs.writeFileSync(out + 'a.fth', '0 VP !\nNATIVE-ON\n');
fs.writeFileSync(out + 'b.fth', 'NATIVE-OFF\n');

execFileSync('node', ['../tools/cross.js', out + 'forth',
  ...'core.fth boot.fth arm64.fth lang.fth virt.fth console.fth trap.fth stitch64.fth stitch.fth'.split(' '),
  out + 'a.fth', '../web/crypto.fth', '../web/crypto64.fth', 'fdecryp.fth', out + 'b.fth', out + 't.fth', 'start.fth'],
  { stdio: 'inherit' });
const vm = Buffer.alloc(4096); fs.readFileSync('../build/bootvm64').copy(vm);
fs.writeFileSync(out + 'img', Buffer.concat([vm, fs.readFileSync(out + 'forth')]));

const q = spawn('qemu-system-aarch64', ['-M', 'virt,gic-version=2', '-m', '256',
  ...(own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53', '-accel', 'tcg']),
  '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio', '-kernel', out + 'img'], { timeout: 120000 });
let got = '', failed = 0;
q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d);

(async () => {
  while (!got.includes('\n')) await sleep(30); await sleep(200);
  if (got.includes('?')) console.log('BOOT:', got);
  const say = async (line, want, label) => {
    const n = got.length, t0 = Date.now();
    q.stdin.write(line + '\r');
    for (const end = Date.now() + 60000; Date.now() < end && !/ ok\r\n|\?\r\n|\^C|fault/.test(got.slice(n + line.length)); await sleep(10));
    await sleep(15);
    const r = got.slice(n).replace(/\r/g, '').replace(line, '').replace(/ ok\n$/, '').trim();
    const ok = want === null || r === want.toUpperCase();
    failed |= !ok;
    if (label || !ok) console.log(ok ? 'ok  ' : 'FAIL', `fde-crypto: ${label || line} (${Date.now() - t0} ms)` + (ok ? '' : `\n  got:  ${r}\n  want: ${want?.toUpperCase()}`));
    return r;
  };

  await say('HEX', '');
  await say('TEST-AES128', hex(aes128Pt), 'NIST AES-128-CBC decrypt');
  const wantSecHash = hex(crypto.createHash('sha256').update(sec512).digest());
  await say('S0CT 0 TEST-ESSIV', wantSecHash, 'ESSIV sector 0');
  await say('S2CT 2 TEST-ESSIV', wantSecHash, 'ESSIV sector 2');
  await say(`SBIGCT ${(53000000).toString(16).toUpperCase()} TEST-ESSIV`, wantSecHash, 'ESSIV sector 53000000');

  // Test PBKDF2-1 directly
  const pbWant = hex(crypto.pbkdf2Sync('password', 'salt', 1, 64, 'sha256'));
  await say('S" password" S" salt" OUT64 40 PBKDF2-1 OUT64 40 .HEX', pbWant, 'PBKDF2-HMAC-SHA256 c=1');

  // Test all scrypt vectors (work buffer at 0x2000000 = 32 MiB offset, 256 MiB RAM available)
  for (const [name, pw, salt, N, r, p, len, want] of scryptTests) {
    const line = `S" ${pw}" S" ${salt}" ${N.toString(16).toUpperCase()} ${r.toString(16).toUpperCase()} ${p.toString(16).toUpperCase()} OUT64 ${len.toString(16).toUpperCase()} 2000000 SCRYPT OUT64 ${len.toString(16).toUpperCase()} .HEX`;
    await say(line, want, `scrypt ${name} (N=${N} r=${r} p=${p})`);
  }

  q.kill();
  process.exit(failed);
})();
