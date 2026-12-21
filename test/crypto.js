#!/usr/bin/env node
// Test web/crypto.fth against Node's crypto, the examples of the RFCs and Project Wycheproof, whose files it
// fetches into build/web/wycheproof. Runs QEMU's PC and ARM board, plain Forth and machine code at the same time.
//   crypto.js [arm|x86] [plain|fast] [hash|x25519|gcm|essiv|ec|rsa|chip|phone|speed] [seed=n]     all that is not named is run
// Each run gets a file of cases in memory, and prints a line of hex for each.
const { spawn, execFileSync } = require('child_process');
const C = require('crypto'), fs = require('fs');
process.chdir(__dirname + '/../forth');
const args = process.argv.slice(2), of = (...all) => { const a = all.filter(x => args.includes(x)); return a.length ? a : all; };
const seed = (args.find(a => a.startsWith('seed=')) || 'seed=' + Date.now() % 1e6).slice(5);
let count = 0;                          // random bytes that a seed repeats
const random = n => {
  const out = [];
  for (let i = 0; i < n; i += 32) out.push(C.createHash('sha256').update(`${seed} ${count++}`).digest());
  return Buffer.concat(out).subarray(0, n);
};
const below = n => random(4).readUInt32LE() % n;
const hex = s => Buffer.from(s.replace(/\s/g, ''), 'hex');
const dir = '../build/web', cases = {}, skipped = {};
const FORTH = ['HASH256', 'HASH384', 'HASH512', 'HMAC', 'EXTRACT', 'EXPAND', 'LABEL', 'CURVE', 'BASE', 'SEAL', 'OPEN', 'EC256',
  'EC384', 'DER256', 'DER384', 'PKCS1', 'PSS', 'STREAM', 'KEEPS', 'NOISE', 'CHIP', 'PHONE', 'SECTOR'];
// A case: the word, its texts, and what must come out; want can be a list or a function
function add(group, op, texts, want, name) {
  (cases[group] ??= []).push({ op: FORTH.indexOf(op), texts: texts.map(t => Buffer.isBuffer(t) ? t : Buffer.from(t)), want: [want].flat(), name: name || op });
}
const YES = '01', NO = '00', ok = r => r === 'valid' ? YES : r === 'invalid' ? NO : [YES, NO];
function wycheproof(file, use) {
  const path = `${dir}/wycheproof/${file}_test.json`;
  if (!fs.existsSync(path)) {
    fs.mkdirSync(dir + '/wycheproof', { recursive: true });
    execFileSync('curl', ['-sfL', '-o', path, `https://raw.githubusercontent.com/C2SP/wycheproof/main/testvectors_v1/${file}_test.json`]);
  }
  for (const g of JSON.parse(fs.readFileSync(path)).testGroups) for (const t of g.tests) {
    const why = use(g, t, `${file} ${t.tcId} ${t.result} ${t.comment}`);
    if (why) skipped[why] = (skipped[why] || 0) + 1;
  }
}

// --- hashes ---
const lengths = [0, 1, 3, 31, 55, 56, 57, 63, 64, 65, 111, 112, 113, 119, 120, 127, 128, 129, 183, 184, 247, 255, 256, 1000, 4099];
const hmac = (k, m) => C.createHmac('sha256', k).update(m).digest();
// valid signatures, so that the words that check them go all the way
const helpers = (() => {
  const rsa = C.generateKeyPairSync('rsa', { modulusLength: 2048 }), ec = C.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
  const r = rsa.publicKey.export({ format: 'jwk' }), p = ec.publicKey.export({ format: 'jwk' }), b = s => Buffer.from(s, 'base64url');
  const m = random(9), hash = C.createHash('sha256').update(m).digest();
  return [b(r.n), b(r.e), C.sign('sha256', m, { key: rsa.privateKey, padding: C.constants.RSA_PKCS1_PSS_PADDING, saltLength: 32 }), hash,
    Buffer.concat([Buffer.from([4]), b(p.x), b(p.y)]), hash, C.sign('sha256', m, { key: ec.privateKey, dsaEncoding: 'ieee-p1363' })];
})();
for (const n of lengths) {
  const m = random(n);
  for (const b of [256, 384, 512]) add('hash', 'HASH' + b, [m], C.createHash('sha' + b).update(m).digest('hex'));
  add('hash', 'STREAM', [m, random(40)], [0, 1].map(i => C.createHash('sha256').update(i ? m : m.subarray(0, n >> 1)).digest('hex')).join(''));
  const k = random(below(200));
  add('hash', 'HMAC', [k, m], hmac(k, m).toString('hex'));
  // all the words that need a hash, in the middle of a transcript
  add('hash', 'KEEPS', [m, ...helpers], C.createHash('sha256').update(m).digest('hex'));
}
const expandLabel = (secret, label, context, n) => {
  const l = Buffer.from('tls13 ' + label), info = Buffer.concat([Buffer.from([n >> 8, n & 255, l.length]), l, Buffer.from([context.length]), context]);
  return Buffer.from(C.hkdfExpandSync ? C.hkdfExpandSync('sha256', secret, info, n) : expand(secret, info, n));
};
function expand(secret, info, n) {
  let t = Buffer.alloc(0), out = t;
  for (let i = 1; out.length < n; i++) out = Buffer.concat([out, t = hmac(secret, Buffer.concat([t, info, Buffer.from([i])]))]);
  return out.subarray(0, n);
}
for (let i = 0; i < 12; i++) {
  const s = random(32), l = random(1 + below(12)).toString('hex').slice(0, 12), c = random([0, 32, 48, 255][i % 4]), n = [12, 16, 32, 33, 300][i % 5];
  add('hash', 'LABEL', [s, l, c, Buffer.alloc(n)], expandLabel(s, l, c, n).toString('hex'));
}
// RFC 8448, 3: early secret, "derived", the handshake's secret, and a server's keys from it
const early = '33ad0a1c607ec03b09e6cd9893680ce210adf300aa1f2660e1b22e10f170f92a', derived = '6f2615a108c702c5678f54fc9dbab69716c076189c48250cebeac3576c3611ba';
const nothing = C.createHash('sha256').digest();
add('hash', 'EXTRACT', ['', Buffer.alloc(32)], early, 'RFC 8448 early secret');
add('hash', 'LABEL', [hex(early), 'derived', nothing, Buffer.alloc(32)], derived, 'RFC 8448 derived');
add('hash', 'EXTRACT', [hex(derived), hex('8bd4054fb55b9d63fdfbacf9f04b9f0d35e6d63f537563efd46272900f89492d')],
  '1dc826e93606aa6fdc0aadc12f741b01046aa6b99f691ed221a9f0ca043fbeac', 'RFC 8448 handshake secret');
const traffic = hex('b67b7d690cc16c4e75e54213cb2d37b4e9c912bcded9105d42befd59d391ad38');
add('hash', 'LABEL', [traffic, 'key', '', Buffer.alloc(16)], '3fce516009c21727d0f2e4e86ee403bc', 'RFC 8448 key');
add('hash', 'LABEL', [traffic, 'iv', '', Buffer.alloc(12)], '5d313eb2671276ee13000b30', 'RFC 8448 iv');
const row = (from, to) => Buffer.from(Array.from({ length: to - from + 1 }, (_, i) => from + i));
const a22 = Buffer.alloc(22, 11);
for (const [ikm, salt, info, n, prk, okm] of [                                   // RFC 5869, A.1 to A.3
  [a22, row(0, 12), row(0xf0, 0xf9), 42, '077709362c2e32df0ddc3f0dc47bba6390b6c73bb50f9c3122ec844ad7c2b3e5',
    '3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865'],
  [row(0, 0x4f), row(0x60, 0xaf), row(0xb0, 0xff), 82, '06a6b88c5853361a06104c9ceb35b45cef760014904671014a193f40c15fc244',
    'b11e398dc80327a1c8e7f78c596a49344f012eda2d4efad8a050cc4c19afa97c59045a99cac7827271cb41c65e590e09da3275600c2f09b8367793a9aca3db71cc30c58179ec3e87c14c01d5c1f3434f1d87'],
  [a22, '', '', 42, '19ef24a32c717b167f33a91d6f648bdf96596776afdb6377ac434c1c293ccb04',
    '8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d9d201395faa4b61a96c8']]) {
  add('hash', 'EXTRACT', [salt, ikm], prk, 'RFC 5869');
  add('hash', 'EXPAND', [hex(prk), info, Buffer.alloc(n)], okm, 'RFC 5869');
}
wycheproof('hmac_sha256', (g, t, name) => {
  if (g.tagSize !== 256) return 'HMAC with a shorter tag: TLS has none';
  const sum = hmac(hex(t.key), hex(t.msg)).toString('hex');
  if ((sum === t.tag) !== (t.result === 'valid')) throw Error(name);
  add('hash', 'HMAC', [hex(t.key), hex(t.msg)], sum, name);
});
wycheproof('hkdf_sha256', (g, t, name) => {
  if (t.result !== 'valid') return 'HKDF longer than allowed: the length is the caller\'s';
  const prk = hmac(hex(t.salt), hex(t.ikm));
  add('hash', 'EXTRACT', [hex(t.salt), hex(t.ikm)], prk.toString('hex'), name);
  add('hash', 'EXPAND', [prk, hex(t.info), Buffer.alloc(t.size)], t.okm, name);
});
add('hash', 'NOISE', ['', Buffer.alloc(40)], '0'.repeat(80) + NO, 'no source of random numbers');
add('hash', 'NOISE', ['1', Buffer.alloc(37)], '04030201' + [...Array(8)].map((_, i) => (5 + i).toString(16).padStart(2, 0) + "030201").join('') + '0d' + YES, 'a source that works');
add('hash', 'NOISE', ['2', Buffer.alloc(40)], '0'.repeat(80) + NO, 'one that repeats itself');
add('hash', 'NOISE', ['3', Buffer.alloc(40)], '0'.repeat(80) + NO, 'one that fails after some');

// 40 bytes from the CPU itself: is it a success, are both halves the same? Run on a PC with RDRAND and without, and on ARM
cases.chip = [{ op: FORTH.indexOf('CHIP'), texts: [], want: [], name: 'the CPU\'s own random numbers' }];

// random.fth with pretended registers, where all can go wrong: no clock, no number, always the same one; then it
// works, and then no more. The last part is what it has written to its own registers
add('phone', 'PHONE', [], '00' + '00' + '00' + '01' + '0100' + '0001' + '1234dddd' + '00000002' + '00002000', 'random.fth');

// --- X25519 ---
const der = (kind, raw) => Buffer.concat([hex(kind === 'pkcs8' ? '302e020100300506032b656e04220420' : '302a300506032b656e032100'), raw]);
const x25519 = (secret, point) => C.diffieHellman({ privateKey: C.createPrivateKey({ key: der('pkcs8', secret), format: 'der', type: 'pkcs8' }),
  publicKey: C.createPublicKey({ key: der('spki', point), format: 'der', type: 'spki' }) }).toString('hex');
const nine = Buffer.alloc(32); nine[0] = 9;
for (let i = 0; i < 10; i++) {
  const s = random(32), p = random(32);
  add('x25519', 'CURVE', [s, p], x25519(s, p) + YES);
  add('x25519', 'BASE', [s], x25519(s, nine));
}
for (const [s, p, r] of [['a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4', 'e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c',
  'c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552'], ['4b66e9d4d1b4673c5ad22691957d6af5c11b6421e0ea01d42ca4169e7918ba0d',
  'e5210f12786811d3f4b7959d0538ae2c31dbe7106fc03c3efc4cd549c715a493', '95cbde9476e8907d7aade45cb4b873f88b595a68799fa152e6f8f7647aac7957'],
['77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a', 'de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f',
  '4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742']]) add('x25519', 'CURVE', [hex(s), hex(p)], r + YES, 'RFC 7748');
wycheproof('x25519', (g, t, name) =>
  add('x25519', 'CURVE', [hex(t.private), hex(t.public)], t.shared + (/^0*$/.test(t.shared) ? NO : YES), name));

// Linux aes-cbc-essiv:sha256, one 512-byte sector per IV.
for (const sector of [0n, 1n, 0xffffffffn, 0x100000000n, 0xfedcba9876543210n]) {
  const key = sector < 2n ? Buffer.alloc(16) : random(16);
  const plain = sector < 2n ? Buffer.alloc(512) : random(512);
  const block = Buffer.alloc(16);
  block.writeBigUInt64LE(sector);
  const salt = C.createHash('sha256').update(key).digest();
  const ecb = C.createCipheriv('aes-256-ecb', salt, null).setAutoPadding(false);
  const iv = Buffer.concat([ecb.update(block), ecb.final()]);
  const cbc = C.createCipheriv('aes-128-cbc', key, iv).setAutoPadding(false);
  const cipher = Buffer.concat([cbc.update(plain), cbc.final()]);
  add('essiv', 'SECTOR', [key, block, plain, cipher], Buffer.concat([cipher, plain]).toString('hex'), 'sector ' + sector);
}

// --- AES-128-GCM ---
function gcm(key, nonce, aad, text, name) {
  const c = C.createCipheriv('aes-128-gcm', key, nonce).setAAD(aad), body = Buffer.concat([c.update(text), c.final()]), tag = c.getAuthTag();
  add('gcm', 'SEAL', [key, nonce, aad, Buffer.concat([text, Buffer.alloc(16)])], Buffer.concat([body, tag]).toString('hex'), name);
  const sealed = Buffer.concat([body, tag]);
  add('gcm', 'OPEN', [key, nonce, aad, sealed], text.toString('hex') + YES, name);
  const bad = Buffer.from(sealed), at = below(bad.length); bad[at] ^= 1 << below(8);
  add('gcm', 'OPEN', [key, nonce, aad, bad], '00'.repeat(text.length) + NO, `${name || ''} byte ${at} wrong`);
  if (aad.length) { const a = Buffer.from(aad); a[below(a.length)] ^= 1; add('gcm', 'OPEN', [key, nonce, a, sealed], '00'.repeat(text.length) + NO); }
}
for (const n of [0, 1, 7, 15, 16, 17, 31, 32, 33, 47, 48, 49, 63, 64, 65, 80, 100, 255, 1023, 5000, 16385]) gcm(random(16), random(12), random([5, 0, 13, 16, 40][n % 5]), random(n));
wycheproof('aes_gcm', (g, t, name) => {
  if (g.keySize !== 128) return `AES-${g.keySize}: not wanted`;
  if (g.ivSize !== 96 || g.tagSize !== 128) return 'GCM with a nonce that is not 12 bytes: TLS has none';
  const sealed = hex(t.ct + t.tag), good = t.result === 'valid', a = [hex(t.key), hex(t.iv), hex(t.aad)];
  add('gcm', 'OPEN', [...a, sealed], good ? t.msg + YES : '00'.repeat(t.ct.length / 2) + NO, name);
  if (good) add('gcm', 'SEAL', [...a, Buffer.concat([hex(t.msg), Buffer.alloc(16)])], t.ct + t.tag, name);
});

// --- signatures ---
const raw = (r, n) => hex(r.toString(16).padStart(n * 2, '0'));
for (const [bits, curve] of [[256, 'prime256v1'], [384, 'secp384r1']]) for (let i = 0; i < 4; i++) {
  const { publicKey, privateKey } = C.generateKeyPairSync('ec', { namedCurve: curve }), n = bits / 8;
  const jwk = publicKey.export({ format: 'jwk' }), pub = Buffer.concat([Buffer.from([4]), ...[jwk.x, jwk.y].map(s => Buffer.from(s, 'base64url'))]);
  const h = [256, 384, 512, 384][i], m = random(50 + i), hash = C.createHash('sha' + h).update(m).digest();
  const sig = C.sign('sha' + h, m, { key: privateKey, dsaEncoding: 'ieee-p1363' }), bad = [0, 1, 2].map(() => Buffer.from(sig));
  add('ec', 'EC' + bits, [pub, hash, sig], YES, `own, sha${h}`);
  bad[0][below(2 * n)] ^= 4; add('ec', 'EC' + bits, [pub, hash, bad[0]], NO, 'one bit wrong');
  const off = Buffer.from(pub); off[1 + below(2 * n)] ^= 1; add('ec', 'EC' + bits, [off, hash, sig], NO, 'not on the curve');
  const wrong = Buffer.from(hash); wrong[below(n > 32 && h < 384 ? 32 : 32)] ^= 1; add('ec', 'EC' + bits, [pub, wrong, sig], NO, 'another hash');
  add('ec', 'DER' + bits, [pub, hash, C.sign('sha' + h, m, privateKey)], YES, `own, sha${h}`);
}
for (const [file, bits, h, kind] of [['ecdsa_secp256r1_sha256', 256, 256, 'DER'], ['ecdsa_secp256r1_sha256_p1363', 256, 256, 'EC'],
  ['ecdsa_secp256r1_sha512', 256, 512, 'DER'], ['ecdsa_secp384r1_sha384', 384, 384, 'DER'], ['ecdsa_secp384r1_sha384_p1363', 384, 384, 'EC'],
  ['ecdsa_secp384r1_sha256', 384, 256, 'DER']]) wycheproof(file, (g, t, name) => {
  const sig = hex(t.sig), hash = C.createHash('sha' + h).update(hex(t.msg)).digest();
  if (kind === 'EC' && sig.length !== bits / 4) return 'r and s of another length: the caller gives 32 or 48 bytes each';
  add('ec', kind + bits, [hex(g.publicKey.uncompressed), hash, sig], ok(t.result), name);
});
const kinds = [256, 384, 512];
for (const [i, bits] of [2048, 3072, 4096, 2048].entries()) {
  const { publicKey, privateKey } = C.generateKeyPairSync('rsa', { modulusLength: bits, publicExponent: i === 3 ? 3 : 65537 });
  const jwk = publicKey.export({ format: 'jwk' }), n = Buffer.from(jwk.n, 'base64url'), e = Buffer.from(jwk.e, 'base64url');
  for (const h of kinds) {
    const m = random(60), hash = C.createHash('sha' + h).update(m).digest(), pss = { key: privateKey, padding: C.constants.RSA_PKCS1_PSS_PADDING };
    for (const [op, sig] of [['PKCS1', C.sign('sha' + h, m, privateKey)], ['PSS', C.sign('sha' + h, m, { ...pss, saltLength: h / 8 })]]) {
      add('rsa', op, [Buffer.concat([Buffer.alloc(i & 1), n]), e, sig, hash], YES, `own ${bits} sha${h}`);
      const bad = Buffer.from(sig); bad[below(bad.length)] ^= 2; add('rsa', op, [n, e, bad, hash], NO, 'one bit wrong');
      const other = Buffer.from(hash); other[below(h / 8)] ^= 1; add('rsa', op, [n, e, sig, other], NO, 'another hash');
    }
    add('rsa', 'PSS', [n, e, C.sign('sha' + h, m, { ...pss, saltLength: 20 }), hash], NO, 'a salt of 20');
  }
}
const TRIM = b => b[0] ? b : TRIM(b.subarray(1));
const num = s => { const b = hex(s.length & 1 ? '0' + s : s); return b; };
const rsa = op => (g, t, name) => {
  const h = Number(g.sha.slice(4)), k = g.publicKey || g;
  if (!kinds.includes(h) || /\//.test(g.sha)) return `RSA with ${g.sha}: not wanted`;
  if (op === 'PSS' && g.mgfSha !== g.sha) return 'PSS with two kinds of hash: TLS has none';
  const n = num(k.modulus), e = num(k.publicExponent);
  let good = ok(t.result);
  if (op === 'PSS' && g.sLen !== h / 8) {  // TLS has only salts as long as the hash, so ask Node for those
    const key = C.createPublicKey({ format: 'jwk', key: { kty: 'RSA', n: TRIM(n).toString('base64url'), e: TRIM(e).toString('base64url') } });
    good = C.verify('sha' + h, hex(t.msg), { key, padding: C.constants.RSA_PKCS1_PSS_PADDING, saltLength: h / 8 }, hex(t.sig)) ? YES : NO;
  }
  add('rsa', op, [n, e, hex(t.sig), C.createHash('sha' + h).update(hex(t.msg)).digest()], good, name);
};
for (const f of ['2048_sha256', '3072_sha256', '4096_sha256', '2048_sha384', '4096_sha384', '2048_sha512', '4096_sha512']) wycheproof('rsa_signature_' + f, rsa('PKCS1'));
for (const f of ['2048_sha256_mgf1_32', '3072_sha256_mgf1_32', '4096_sha256_mgf1_32', '2048_sha384_mgf1_48', '4096_sha384_mgf1_48', '4096_sha512_mgf1_64',
  '2048_sha256_mgf1_0', 'misc']) wycheproof('rsa_pss_' + f, rsa('PSS'));

// --- how fast ---
const job = (op, name, ...texts) => cases.speed.push({ ...cases[op[0]].find(c => c.op === FORTH.indexOf(op[1]) && (!texts[0] || texts[0](c))), name });
cases.speed = [];
job(['hash', 'HASH256'], 'SHA-256', c => c.texts[0].length === 4099); cases.speed[0].kb = 4;
job(['hash', 'HASH512'], 'SHA-512', c => c.texts[0].length === 4099); cases.speed[1].kb = 4;
job(['gcm', 'SEAL'], 'AES-GCM', c => c.texts[3].length === 16401); cases.speed[2].kb = 16;
job(['x25519', 'CURVE'], 'X25519'); job(['ec', 'EC256'], 'P-256'); job(['ec', 'EC384'], 'P-384');
for (const b of [2048, 3072, 4096]) for (const k of ['PKCS1', 'PSS']) job(['rsa', k], `RSA-${b} ${k}`, c => c.name === `own ${b} sha256`);

const TEST = `HEX
VARIABLE AT
: NEXT@  ( -- n ) AT @ @  4 AT +! ;
\\ a case: op, how many texts, for each its length, a shift of 0 to 3, the bytes, up to a whole cell
VARIABLE #T   CREATE TEXTS 40 ALLOT
: T      ( i -- a u ) 8 * TEXTS + DUP @ SWAP 4 + @ ;
: READ   ( -- op ) NEXT@ NEXT@ #T !  TEXTS #T @ FOR
    NEXT@ SWAP NEXT@ AT @ + OVER ! 2DUP 4 + ! 8 +  SWAP 3 + -4 AND 4 + AT +! NEXT DROP ;
VARIABLE QUIET  0 QUIET !
: NIB    ( n -- ) QUIET @ IF DROP EXIT THEN  F AND DUP 9 > IF 27 + THEN 30 + SERIAL ;
: OUT    ( a u -- ) FOR COUNT DUP 4 RSHIFT NIB NIB NEXT DROP ;
: OUT?   ( f -- ) 0 NIB IF 1 ELSE 0 THEN NIB ;
CREATE R 140 ALLOT
: HASH256 0 T R SHA256 R 20 OUT ;   : HASH384 0 T R SHA384 R 30 OUT ;   : HASH512 0 T R SHA512 R 40 OUT ;
: HMAC   0 T 1 T R HMAC256 R 20 OUT ;
: EXTRACT 0 T 1 T R HKDF-EXTRACT R 20 OUT ;
: EXPAND 0 T DROP 1 T 2 T HKDF-EXPAND 2 T OUT ;
: LABEL  0 T DROP 1 T 2 T 3 T HKDF-LABEL 3 T OUT ;
: CURVE  R 0 T DROP 1 T DROP X25519 R 20 OUT OUT? ;
: BASE   R 0 T DROP X25519-BASE R 20 OUT ;
CREATE SECTOR-KEY ESSIV-SIZE ALLOT
: SECTOR-ARGS SECTOR-KEY 1 T DROP DUP @ SWAP 4 + @ ;
: SECTOR 0 T DROP SECTOR-KEY ESSIV-KEY
  SECTOR-ARGS 2 T DROP ESSIV-ENCRYPT 2 T OUT
  SECTOR-ARGS 3 T DROP ESSIV-DECRYPT 3 T OUT
  SECTOR-KEY ESSIV-SIZE WIPE ;
CREATE KEYS GCM-SIZE ALLOT
: KEYED  0 T DROP KEYS GCM-KEY KEYS 1 T DROP 2 T 3 T 10 - ;
: SEAL   KEYED GCM-SEAL 3 T OUT ;
: OPEN   KEYED GCM-OPEN 3 T 10 - OUT OUT? ;
: EC256  0 T DROP 1 T 2 T DROP DUP 20 + P256-VERIFY OUT? ;
: EC384  0 T DROP 1 T 2 T DROP DUP 30 + P384-VERIFY OUT? ;
: DER256 2 T R 20 DER>RS DUP IF DROP 0 T DROP 1 T R R 20 + P256-VERIFY THEN OUT? ;
: DER384 2 T R 30 DER>RS DUP IF DROP 0 T DROP 1 T R R 30 + P384-VERIFY THEN OUT? ;
: PKCS1  0 T 1 T 2 T 3 T DUP 8 * RSA-PKCS1? OUT? ;
: PSS    0 T 1 T 2 T 3 T DUP 8 * RSA-PSS? OUT? ;
: HALF   ( -- a u ) 0 T DUP 2 / DUP >R - SWAP R> + SWAP ;      \\ the second one
: STREAM \\ in pieces of 1, 2, 3 .. bytes, with a look in the middle
  SHA256-START  0 T 2 / SHA256-ADD  R SHA256-COPY R 20 OUT
  HALF 0 BEGIN OVER WHILE  1+ 2DUP MIN >R  ROT ROT OVER R@ SHA256-ADD  R@ - SWAP R> + SWAP ROT REPEAT 2DROP DROP
  R SHA256-END R 20 OUT ;
CREATE ZEROS 200 ALLOT  ZEROS 200 ERASE   CREATE ONES 200 ALLOT   ONES 200 FOR FF OVER C! 1+ NEXT DROP  CREATE SUM 20 ALLOT
: OTHERS \\ everything that could spoil a transcript
  ZEROS 50 ZEROS 5 R HMAC256  ZEROS 5 ONES 20 R HKDF-EXTRACT  ONES S" x" ZEROS 20 R 30 HKDF-LABEL  ONES 99 R SHA256  ONES 99 R SHA384
  1 T 2 T 3 T 4 T 100 RSA-PSS? 0= IF 21 SERIAL THEN  5 T DROP 6 T 7 T DROP DUP 20 + P256-VERIFY 0= IF 21 SERIAL THEN
  P256 4 + ONES 20 ZEROS ZEROS P384-VERIFY DROP  R ONES ONES X25519 DROP  ONES KEYS GCM-KEY  KEYS ONES ONES 5 R 11 GCM-SEAL ;
: KEEPS  SHA256-START 0 T 2 / SHA256-ADD OTHERS  R SHA256-COPY OTHERS  HALF SHA256-ADD OTHERS  R SHA256-END R 20 OUT ;
VARIABLE NOW
: GOOD#  1 NOW +!  NOW @ 1020303 + -1 ;
: SAME#  1 NOW +!  NOW @ 3 MIN -1 ;
: SHORT# 1 NOW +!  NOW @ DUP 5 < ;
CREATE SOURCES ' GOOD# , ' SAME# , ' SHORT# ,
: NOISE  0 NOW !  0 T IF C@ 31 - 4 * SOURCES + @ ELSE DROP 0 THEN 'RANDOM !
  1 T RANDOM 1 T OUT OUT?  0 'RANDOM ! ;
: CHIP   R 40 RANDOM OUT?  R R 20 + 20 EQUAL? OUT? ;
CREATE OPS ${FORTH.map(w => `' ${w} ,`).join(' ')}
: DO-CASE ( op -- ) SP@ >R  4 * OPS + @ EXECUTE  SP@ 4 - R> = 0= IF 21 SERIAL THEN ;  \\ ! if it leaves something
: CASES  BEGIN AT @ @ FFFF < WHILE READ DO-CASE D SERIAL A SERIAL REPEAT ;
\\ again and again until a key, a dot each time
: SPEED  1 QUIET !  BEGIN AT @ @ FFFF < WHILE  AT @ BEGIN DUP AT ! READ DO-CASE 2E SERIAL INKEY UNTIL DROP D SERIAL A SERIAL REPEAT ;
`;

// --- one run: cpu, plain or fast, a group ---
const build = cpu => {
  const x86 = cpu === 'x86', out = dir + '/c-' + cpu, f = list => list.split(' ').map(n => n + '.fth');
  execFileSync('sh', ['../tools/hex.sh', x86 ? '../vm/x86.hex' : '../vm/arm64.hex', out + '.vm']);
  fs.writeFileSync(dir + '/native.fth', 'NATIVE-ON\n');
  fs.writeFileSync(dir + '/random.fth', PHONE + fs.readFileSync('../web/random.fth', 'utf8')
    .replace('F9BFF000 PHYS CONSTANT RNG ', '').replace('RNG @ DUP', 'FAKE# DUP'));
  fs.writeFileSync(dir + '/cases.fth', TEST.replace('CREATE OPS', () => x86 ? ': PHONE ;\nCREATE OPS' : PHONE2 + 'CREATE OPS'));
  const start = 'NATIVE-OFF\n: GO ( -- ) ' + (x86 ? '2000000' : '4A000000') + ' PHYS AT ! ;\nCR ." READY" CR\n';
  fs.writeFileSync(out + '.fth', start);
  execFileSync('node', ['../tools/cross.js', out + '.img', ...f(x86 ? 'core boot x86 lang text pc console guard stitch86 stitch' : 'core boot arm64 lang virt console trap stitch64 stitch'),
    dir + '/native.fth', '../web/crypto.fth', ...[x86 ? '../web/crypto86.fth' : '../web/crypto64.fth'].filter(p => fs.existsSync(p)), ...x86 ? [] : [dir + '/random.fth'], dir + '/cases.fth', out + '.fth', 'start.fth']);
  if (!x86) {
    const vm = Buffer.alloc(4096); fs.readFileSync(out + '.vm').copy(vm);
    fs.writeFileSync(out + '.img', Buffer.concat([vm, fs.readFileSync(out + '.img')]));
  }
};
const cell = n => { const b = Buffer.alloc(4); b.writeUInt32LE(n); return b; };
const pack = list => Buffer.concat([...list.flatMap(c => [cell(c.op), cell(c.texts.length), ...c.texts.flatMap(t => {
  const shift = below(4); return [cell(t.length), cell(shift), Buffer.alloc(shift), t, Buffer.alloc((t.length + 3 & ~3) + 4 - shift - t.length)]; })]), cell(1e9)]);
const PHONE = `CODE DSB D5033F9F ;
CREATE GCC 2000 ALLOT  GCC 2000 ERASE   CREATE RNG 200 ALLOT  RNG 200 ERASE   VARIABLE STEP  VARIABLE FAKED
: FAKE# ( -- n ) STEP @ FAKED +! FAKED @ ;
`;
const PHONE2 = `: OUT@ ( a -- ) 4 FOR DUP R@ 1- + C@ DUP 4 RSHIFT NIB NIB NEXT DROP ;
: CHIP   R 40 RANDOM OUT?  R R 20 + 20 EQUAL? OUT? ;
: PHONE  12345678 RNG-LFSR !  5 FAKED !  0 STEP !
  80000000 GCC D04 + !  RNG-ON OUT?   0 GCC D04 + !  RNG-ON OUT?   1 RNG-STATUS !  RNG-ON OUT?
  3 STEP !  RNG-ON OUT? CHIP   0 STEP !  CHIP   RNG-OFF  RNG-LFSR OUT@ RNG-CONFIG OUT@ GCC 1484 + OUT@ ;
`;
const tcg = !!process.env.TCG, own = process.arch === 'arm64' && process.platform === 'darwin' && !tcg;
const failed = [], times = {}, running = new Set();
process.on('exit', () => running.forEach(q => q.kill('SIGKILL')));       // also after an error
for (const s of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(s, () => process.exit(1));
function run(cpu, how, group, old) {
  return new Promise(done => {
    const x86 = cpu === 'x86', list = group === 'chip' ? [{ ...cases.chip[0], want: [x86 && !old ? YES + NO : NO + YES] }] : cases[group], out = dir + '/c-' + cpu, name = [cpu, how, group].join('-') + (old ? '-old' : '');
    fs.writeFileSync(dir + '/' + name + '.cases', pack(list));
    const q = spawn(x86 ? 'qemu-system-i386' : 'qemu-system-aarch64', [...x86 ? ['-cpu', old ? 'qemu32' : 'max', '-kernel', out + '.vm', '-initrd', out + '.img']
      : ['-M', 'virt', '-m', '256', ...own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'], '-kernel', out + '.img'],
      '-device', 'loader,file=' + dir + '/' + name + '.cases,addr=' + (x86 ? '0x2000000' : '0x4A000000') + ',force-raw=on',
      '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']);
    const start = Date.now();
    q.stdin.on('error', () => {});
    running.add(q);
    let got = '', began, at = 0, first = 0;
    const timer = setTimeout(() => { got += '\nTIMEOUT'; q.kill(); }, 170000);
    q.stdout.on('data', d => {
      got += d;
      if (!began && /\? line/.test(got)) { got += '\nNOT COMPILED'; q.kill(); }
      if (!began && got.includes('READY')) {
        began = 2; at = got.length;
        q.stdin.write((how === 'fast' ? 'QUICK' : 'PLAIN') + ' GO ' + (group === 'speed' ? 'SPEED' : 'CASES') + ' ." DO" ." NE"\r');
      }
      if (group === 'speed' && began === 2) {
        const line = got.slice(at);
        if (line.includes('.') && !first) first = [Date.now(), line.length];
        else if (first && Date.now() - first[0] > 1500) {
          const c = list[times[name]?.length || 0];
          (times[name] ??= []).push([c.name, (line.length - first[1]) / (Date.now() - first[0]) * 1000, c.kb]);
          q.stdin.write('x'); first = null;
        }
        if (first === null && /\r\n$/.test(got)) { at = got.length; first = 0; }
      }
      if (began === 2 && got.includes('DONE')) { began = 3; q.stdin.write('BYE\r'); }
    });
    q.stderr.on('data', d => got += d);
    q.on('close', () => {
      clearTimeout(timer); running.delete(q);
      fs.writeFileSync(dir + '/' + name + '.out', got);
      if (group === 'speed') return done();
      const lines = got.slice(got.indexOf('" NE"\r\n')).split('\r\n').slice(1);
      let bad = 0;
      list.forEach((c, i) => { if (!c.want.includes(lines[i])) { bad++; if (bad < 4) failed.push(name + ' | ' + c.name + '\n    got  ' + String(lines[i]).slice(0, 150) + '\n    want ' + c.want.join(' or ').slice(0, 150)); } });
      console.log(bad ? 'FAIL' : 'PASS', name.padEnd(18), list.length - bad, 'of', list.length, ((Date.now() - start) / 1000).toFixed(0) + ' s');
      if (bad) process.exitCode = 1;
      done();
    });
  });
}
for (const i of [0, 1, 2, 3]) cases['ec' + (i + 1)] = cases.ec.filter((_, n) => n % 4 === i);      // else it takes minutes
(async () => {
  console.log('seed', seed, own ? "(ARM on this computer's own processor; TCG=1 emulates a Cortex-A53)" : '');
  const jobs = [];
  for (const cpu of of('x86', 'arm')) {
    build(cpu);
    for (const how of cpu === 'x86' ? ['plain'] : of('plain', 'fast')) for (const g of of('hash', 'x25519', 'gcm', 'essiv', 'ec', 'rsa', 'chip', 'phone', 'speed')) {
      if (g === 'phone' && cpu === 'x86') continue;
      if (g === 'ec') { jobs.push(...['ec1', 'ec2', 'ec3', 'ec4'].map(part => [cpu, how, part])); continue; }
      jobs.push([cpu, how, g]);
      if (g === 'chip' && cpu === 'x86') jobs.push([cpu, how, g, true]);
    }
  }
  const speed = jobs.filter(j => j[2] === 'speed'), rest = jobs.filter(j => j[2] !== 'speed');
  // two at a time, to leave something of the computer
  await Promise.all([1, 2].map(async () => { while (rest.length) await run(...rest.shift()); }));
  for (const j of speed) await run(...j);            // alone, as others would slow it down
  for (const f of failed) console.log(f);
  for (const [name, list] of Object.entries(times)) console.log(name + ':', list.map(([n, hz, kb]) => n + ' ' + (kb ? Math.round(hz * kb) + ' KB/s' : (1000 / hz).toPrecision(3) + ' ms')).join(', '));
  for (const [why, n] of Object.entries(skipped)) console.log('skipped', n, why);
})();
