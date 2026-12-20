#!/usr/bin/env node
// web/tls.fth and web/x509.fth, on QEMU's ARM board and PC, against Node's and openssl's servers on
// this computer, one of our own that does everything wrong, and the handshake of RFC 8448.
//   tls.js [arm] [x86] [group ...]     groups: rfc real chain evil damage; nothing: all of both CPUs
// The network of the emulated machine is its serial line: TCP-DIAL and the rest ask this program.
// FAKE=1: so do the crypto words, where web/crypto.fth is missing or too slow. Run ./build.sh first.
// Keys and certificates are made anew each time, in build/tls-test.
const { spawn, execFileSync } = require('child_process');
const crypto = require('crypto'), fs = require('fs'), net = require('net'), tls = require('tls');
process.chdir(__dirname + '/..');
const dir = 'build/tls-test';
fs.mkdirSync(dir, { recursive: true });
const args = process.argv.slice(2), FAKE = process.env.FAKE || !fs.existsSync('web/crypto.fth');
const own = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
let seed = Number(process.env.SEED || Date.now() % 1e6);
const random = n => { seed = (seed * 1103515245 + 12345) % 2 ** 31; return Math.floor(seed / 65536) % n; };
console.log('seed', seed, FAKE ? 'crypto by Node' : 'crypto by web/crypto.fth');

// ---------------------------------------------------------------- crypto, for the servers and FAKE
const hash = (b, h = 'sha256') => crypto.createHash(h).update(b).digest();
const hmac = (k, b) => crypto.createHmac('sha256', k).update(b).digest();
const u16 = n => Buffer.from([n >> 8, n & 255]), u24 = n => Buffer.from([n >> 16, n >> 8 & 255, n & 255]);
const v8 = b => Buffer.concat([Buffer.from([b.length]), b]), v16 = b => Buffer.concat([u16(b.length), b]), v24 = b => Buffer.concat([u24(b.length), b]);
function label(secret, name, context, n) {
  const info = Buffer.concat([u16(n), v8(Buffer.from('tls13 ' + name)), v8(context)]);
  let t = Buffer.alloc(0), out = t;
  for (let i = 1; out.length < n; i++) out = Buffer.concat([out, t = hmac(secret, Buffer.concat([t, info, Buffer.from([i])]))]);
  return out.subarray(0, n);
}
const NONE = Buffer.alloc(0), ZERO = Buffer.alloc(32);
const xkey = (raw, secret) => secret
  ? crypto.createPrivateKey({ key: Buffer.concat([Buffer.from('302e020100300506032b656e04220420', 'hex'), raw]), format: 'der', type: 'pkcs8' })
  : crypto.createPublicKey({ key: Buffer.concat([Buffer.from('302a300506032b656e032100', 'hex'), raw]), format: 'der', type: 'spki' });
const xpublic = secret => crypto.createPublicKey(xkey(secret, true)).export({ format: 'der', type: 'spki' }).subarray(12);
const shared = (secret, point) => crypto.diffieHellman({ privateKey: xkey(secret, true), publicKey: xkey(point) });
function gcm(key, nonce, aad, text) {
  const c = crypto.createCipheriv('aes-128-gcm', key, nonce).setAAD(aad);
  return Buffer.concat([c.update(text), c.final(), c.getAuthTag()]);
}
function ungcm(key, nonce, aad, text, tag) {
  try {
    const c = crypto.createDecipheriv('aes-128-gcm', key, nonce).setAAD(aad).setAuthTag(tag);
    return Buffer.concat([c.update(text), c.final()]);
  } catch { return null; }
}
const b64 = b => b.toString('base64url');
const ecPublic = (crv, p) => crypto.createPublicKey({ format: 'jwk', key: { kty: 'EC', crv, x: b64(p.subarray(1, (p.length + 1) / 2)), y: b64(p.subarray((p.length + 1) / 2)) } });
// Only for FAKE: check a signature of a hash, not of a text
const ID = { 256: '3031300d060960864801650304020105000420', 384: '3041300d060960864801650304020205000430', 512: '3051300d060960864801650304020305000440' };
function rsa(pss, [n, e, s, h], bits) {
  try {
    const key = crypto.createPublicKey({ format: 'jwk', key: { kty: 'RSA', n: b64(n), e: b64(e) } });
    const m = crypto.publicDecrypt({ key, padding: crypto.constants.RSA_NO_PADDING }, s);
    if (!pss) {
      const t = Buffer.concat([Buffer.from(ID[bits], 'hex'), h]);
      return m.equals(Buffer.concat([Buffer.from([0, 1]), Buffer.alloc(n.length - t.length - 3, 255), Buffer.from([0]), t]));
    }
    const alg = 'sha' + bits, L = h.length, db = Buffer.from(m.subarray(0, n.length - L - 1)), H = m.subarray(n.length - L - 1, -1);
    for (let i = 0; i * L < db.length; i++) hash(Buffer.concat([H, Buffer.from([0, 0, 0, i])]), alg).forEach((c, j) => { if (i * L + j < db.length) db[i * L + j] ^= c; });
    db[0] &= 127;
    const salt = db.subarray(-L);
    return m.at(-1) === 0xbc && db.at(-L - 1) === 1 && H.equals(hash(Buffer.concat([Buffer.alloc(8), h, salt]), alg));
  } catch { return false; }
}
const CRV = { 'P-256': [0xffffffff00000001000000000000000000000000ffffffffffffffffffffffffn, 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551n,
  0x6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296n, 0x4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5n, 32],
'P-384': [0xfffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000ffffffffn, 0xffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973n,
  0xaa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741e082542a385502f25dbf55296c3a545e3872760ab7n, 0x3617de4a96262c6f5d9e98bf9292dc29f8f41dbd289a147ce9da3113b5f0b8c00a60b1ce1d7e819d7a431d7c90ea0e5fn, 48] };
const big = b => BigInt('0x' + (b.toString('hex') || '0')), mod = (a, p) => ((a % p) + p) % p;
const inv = (a, p) => { let [x, y, u, v] = [mod(a, p), p, 1n, 0n]; while (x) { const q = y / x; [y, x] = [x, y - q * x]; [v, u] = [u, v - q * u]; } return mod(v, p); };
function ec(crv, [pub, h, r, s]) {
  const [p, n, gx, gy, L] = CRV[crv], R = big(r), S = big(s);
  try { ecPublic(crv, pub); } catch { return false; }
  if (!R || !S || R >= n || S >= n) return false;
  const add = (a, b) => {
    if (!a || !b) return a || b;
    if (a[0] === b[0] && mod(a[1] + b[1], p) === 0n) return null;
    const l = a[0] === b[0] ? (3n * a[0] * a[0] - 3n) * inv(2n * a[1], p) : (b[1] - a[1]) * inv(b[0] - a[0], p), x = mod(l * l - a[0] - b[0], p);
    return [x, mod(l * (a[0] - x) - a[1], p)];
  };
  const mul = (k, q) => { let o = null; for (; k; k >>= 1n, q = add(q, q)) if (k & 1n) o = add(o, q); return o; };
  const w = inv(S, n), at = (pub.length + 1) / 2;
  const o = add(mul(mod(big(h.subarray(0, L)) * w, n), [gx, gy]), mul(mod(R * w, n), [big(pub.subarray(1, at)), big(pub.subarray(at))]));
  return !!o && mod(o[0], n) === R;
}

// ---------------------------------------------------------------- certificates, written by hand so that they can be wrong
const der = (tag, ...parts) => {
  const b = Buffer.concat(parts.map(p => Buffer.isBuffer(p) ? p : Buffer.from(p))), n = b.length;
  return Buffer.concat([Buffer.from(n < 128 ? [tag, n] : n < 256 ? [tag, 0x81, n] : [tag, 0x82, n >> 8, n & 255]), b]);
};
const hex = s => Buffer.from(s.replace(/\s/g, ''), 'hex');
const oid = s => der(6, hex(s)), NULL = hex('0500'), yes = hex('0101ff');
const named = cn => der(0x30, der(0x31, der(0x30, oid('550403'), der(12, cn))));
const time = t => { const s = new Date(t).toISOString().replace(/[-:T]|\.\d+/g, ''); return +s.slice(0, 4) < 2050 ? der(0x17, s.slice(2)) : der(0x18, s); };
const pssAlg = (h, n) => der(0x30, oid('2a864886f70d01010a'), der(0x30, der(0xa0, der(0x30, oid('60864801650304020' + h), NULL)),
  der(0xa1, der(0x30, oid('2a864886f70d010108'), der(0x30, oid('60864801650304020' + h), NULL))), der(0xa2, der(2, [n]))));
const rsaAlg = n => der(0x30, oid('2a864886f70d0101' + n), NULL);
const PSS = n => ({ padding: crypto.constants.RSA_PKCS1_PSS_PADDING, saltLength: n });
const ALG = { rsa256: ['sha256', rsaAlg('0b')], rsa384: ['sha384', rsaAlg('0c')], rsa512: ['sha512', rsaAlg('0d')], rsa1: ['sha1', rsaAlg('05')],
  pss256: ['sha256', pssAlg(1, 32), PSS(32)], pss384: ['sha384', pssAlg(2, 48), PSS(48)],
  ec256: ['sha256', der(0x30, oid('2a8648ce3d040302'))], ec384: ['sha384', der(0x30, oid('2a8648ce3d040303'))] };
const signWith = (alg, key, text) => crypto.sign(ALG[alg][0], text, { key, ...ALG[alg][2] });
const ext = (id, value, critical) => der(0x30, oid(id), ...critical ? [yes] : [], der(4, value));
const X = {
  ca: (path, critical = true) => ext('551d13', der(0x30, yes, ...path === undefined ? [] : [der(2, [path])]), critical), noCa: () => ext('551d13', der(0x30), true),
  usage: (bits, unused = 0) => ext('551d0f', der(3, [unused, bits]), true), san: (...n) => ext('551d11', der(0x30, ...n.map(s => der(0x82, s)))),
  server: () => ext('551d25', der(0x30, oid('2b06010505070301'))), client: () => ext('551d25', der(0x30, oid('2b06010505070302'))) };
const DAY = 86400e3, now = Date.now();
const KEYS = { rsa: ['rsa', { modulusLength: 2048 }], rsa4: ['rsa', { modulusLength: 4096 }], huge: ['rsa', { modulusLength: 4160 }], weak: ['rsa', { modulusLength: 1024 }], p256: ['ec', { namedCurve: 'P-256' }], p384: ['ec', { namedCurve: 'P-384' }], ed: ['ed25519', {}] };
const pairs = {}, pair = (kind, n = 0) => pairs[kind + n] ??= crypto.generateKeyPairSync(...KEYS[kind]);
const natural = key => key.asymmetricKeyType === 'rsa' ? 'rsa256' : key.asymmetricKeyDetails.namedCurve === 'secp384r1' ? 'ec384' : 'ec256';
let serial = 1;
// o: name, key (a pair), by (another certificate, or none: itself), from, to, exts, alg, inner, version, twist
function make(o) {
  const by = o.by || o, alg = o.alg || natural(by.key.privateKey), [, id] = ALG[alg];
  let tbs = der(0x30, ...o.version === 1 ? [] : [der(0xa0, der(2, [2]))], der(2, [++serial & 127]), o.inner ? ALG[o.inner][1] : id, named(by.name),
    der(0x30, time(o.from ?? now - 2 * DAY), time(o.to ?? now + 30 * DAY)), named(o.name), o.key.publicKey.export({ format: 'der', type: 'spki' }),
    ...o.version === 1 ? [] : [der(0xa3, der(0x30, ...o.exts))]);
  const sig = signWith(alg, by.key.privateKey, tbs);
  if (o.twist) sig[sig.length - 5] ^= 1;
  return { ...o, der: der(0x30, tbs, id, der(3, [0], sig)) };
}
const pem = (...cs) => cs.map(c => `-----BEGIN CERTIFICATE-----\n${c.der.toString('base64').replace(/.{64}/g, '$&\n')}\n-----END CERTIFICATE-----\n`).join('');
const keyPem = c => c.key.privateKey.export({ format: 'pem', type: 'pkcs8' });
const CA = (name, key, by, more = {}) => make({ name, key, by, exts: [X.ca(more.path), X.usage(6)], ...more });
const leaf = (key, by, more = {}) => make({ name: 'x', key, by, exts: [X.noCa(), X.usage(0x80), X.server(), X.san(...more.names || ['a.test', 'www.a.test'])], ...more });
const rootR = CA('Root R', pair('rsa4')), rootE = CA('Root E', pair('p384')), root2 = CA('Root 2', pair('p256', 1)), rootOld = CA('Root Old', pair('p256', 2), null, { to: now - DAY });
const rootTight = CA('Root Tight', pair('p256', 3), null, { path: 0 }), stranger = CA('Root E', pair('p384', 9));
const interR = CA('Inter R', pair('rsa', 1), rootR), interE = CA('Inter E', pair('p256', 4), rootE);
const roots = () => require('../tools/roots.js').pack([rootR, rootE, root2, rootOld, rootTight].map(c => pem(c)));

// ---------------------------------------------------------------- a TLS 1.3 server that can do wrong
// o: chain, tweak(name, message): what is sent in its place, sum: both sides sum that up; wire(records); more hooks below
function server(o, out, end) {
  let buf = NONE, sum = NONE, C, S, done, step = 0;
  const keys = secret => ({ secret, key: label(secret, 'key', NONE, 16), iv: label(secret, 'iv', NONE, 12), n: 0 });
  const nonce = k => { const b = Buffer.from(k.iv); b.writeUInt32BE((b.readUInt32BE(8) ^ k.n++) >>> 0, 8); return b; };
  const plain = (kind, b) => Buffer.concat([Buffer.from([kind, 3, 3]), v16(b)]);
  const seal = (kind, b, pad = 0) => {
    const text = Buffer.concat([b, Buffer.from([kind]), Buffer.alloc(pad)]), head = Buffer.concat([Buffer.from([23, 3, 3]), u16(text.length + 16)]);
    return Buffer.concat([head, gcm(S.key, nonce(S), head, text)]);
  };
  const msg = (type, body) => Buffer.concat([Buffer.from([type]), v24(body)]);
  const put = (name, m) => {                        // a message of ours, perhaps changed
    const t = o.tweak?.(name, m) ?? m;
    sum = Buffer.concat([sum, o.honest ? m : t]);
    return t;
  };
  const send = b => b && b.length && out(b);
  const api = { seal, plain, msg, send, end, rekey: () => { S = keys(label(S.secret, 'traffic upd', NONE, 32)); } };
  function hello(m) {
    if (o.mute) return end();
    sum = m;
    const id = m.subarray(39, 39 + m[38]), at = m.indexOf(hex('001d0020')), theirs = m.subarray(at + 4, at + 36);
    const secret = crypto.randomBytes(32), ours = o.zeroKey ? ZERO : xpublic(secret);
    const exts = o.exts || [[43, hex('0304')], [51, Buffer.concat([hex('001d'), v16(ours)])]];
    const sh = put('hello', msg(2, Buffer.concat([hex('0303'), o.random || crypto.randomBytes(32), v8(o.id || id), hex(o.suite || '1301'), hex('00'),
      o.noExts ? NONE : v16(Buffer.concat(exts.map(([t, b]) => Buffer.concat([u16(t), v16(b)]))))])));
    const dh = shared(secret, theirs), empty = hash(NONE);
    const hs = hmac(label(hmac(ZERO, ZERO), 'derived', empty, 32), dh), master = hmac(label(hs, 'derived', empty, 32), ZERO);
    C = keys(label(hs, 'c hs traffic', hash(sum), 32)); S = keys(label(hs, 's hs traffic', hash(sum), 32));
    const first = o.split1 ? [...sh].map(c => plain(22, Buffer.from([c]))) : [plain(22, sh)];
    const ms = [put('extensions', msg(8, v16(o.ee ?? hex('0010000b000908687474702f312e31'))))];
    if (o.ask) ms.push(put('request', msg(13, Buffer.concat([v8(NONE), v16(hex('000d000400020403'))]))));
    ms.push(put('certificate', msg(11, Buffer.concat([v8(NONE), v24(Buffer.concat(o.chain.map(c => Buffer.concat([v24(c.der), v16(NONE)]))))]))));
    const key = o.chain[0]?.key || pair('p256'), kind = { rsa256: ['pss256', '0804'], ec256: ['ec256', '0403'], ec384: ['ec384', '0503'] }[natural(key.privateKey)];
    const [alg, id2] = o.sigAlg || kind;
    const text = Buffer.concat([Buffer.alloc(64, 32), Buffer.from(o.context || 'TLS 1.3, server CertificateVerify\0'), hash(sum)]);
    ms.push(put('verify', msg(15, Buffer.concat([hex(id2), v16(signWith(alg, (o.signKey || key).privateKey, text))]))));
    ms.push(put('finished', msg(20, hmac(label(S.secret, 'finished', NONE, 32), hash(sum)))));
    const flight = Buffer.concat(ms), size = o.size || 16384, recs = [];
    if (o.apart) for (const m of ms) recs.push(seal(22, m, o.pad)); else for (let i = 0; i < flight.length; i += size) recs.push(seal(22, flight.subarray(i, i + size), o.pad));
    const ccs = o.noCcs ? [] : [plain(20, Buffer.from([1]))];
    let all = [...first, ...ccs, ...recs];
    all = o.wire?.(all, api) ?? all;
    const later = { C, s: label(master, 's ap traffic', hash(sum), 32), c: label(master, 'c ap traffic', hash(sum), 32), sum };
    S = keys(later.s); done = later;
    send(Buffer.concat(all));
    if (o.cut) end();
  }
  return data => {
    buf = Buffer.concat([buf, data]);
    while (buf.length >= 5 && buf.length >= 5 + buf.readUInt16BE(3)) {
      const n = buf.readUInt16BE(3), head = buf.subarray(0, 5);
      let body = buf.subarray(5, 5 + n), kind = head[0];
      buf = buf.subarray(5 + n);
      o.saw?.(kind, body, !!C);
      if (!done) { if (kind === 22) hello(body); else if (kind === 21) end(); continue; }
      if (kind !== 23) continue;
      const k = step ? C : done.C, t = ungcm(k.key, nonce(k), head, body.subarray(0, -16), body.subarray(-16));
      if (!t) { o.fail?.('a record of the client does not open'); return end(); }
      let e = t.length - 1; while (!t[e]) e--;
      kind = t[e]; body = t.subarray(0, e);
      if (kind === 21) { o.alert?.(body[1]); if (body[1] === 0 && !o.keepOpen) send(seal(21, hex('0100'))); return end(); }
      if (!step) {
        if (body[0] === 11) { o.gotCert?.(body); done.sum = Buffer.concat([done.sum, body]); continue; }
        const want = msg(20, hmac(label(done.C.secret, 'finished', NONE, 32), hash(done.sum)));
        if (!body.equals(want)) { o.fail?.('wrong Finished of the client'); return end(); }
        step = 1; C = keys(done.c); o.opened?.(api); continue;
      }
      if (kind === 22) { if (!body.equals(hex('1800000100'))) o.fail?.('odd message ' + body.toString('hex')); C = keys(label(C.secret, 'traffic upd', NONE, 32)); o.updated?.(); continue; }
      if (o.data) o.data(body, api); else { send(seal(23, body)); send(seal(21, hex('0100'))); end(); }
    }
  };
}

// ---------------------------------------------------------------- the machine
const MORE = `HEX
: FRAME ( args op -- ) 1 ASKING ! 1 SERIAL SERIAL SERIAL ;
: ARG   ( a u -- ) DUP FF AND SERIAL DUP 8 RSHIFT SERIAL FOR COUNT SERIAL NEXT DROP ;
: HEARD ( -- c ) BEGIN DEVICE ?DUP UNTIL FF AND ;
: HEARD-ALL ( to -- u ) HEARD HEARD 8 LSHIFT OR DUP >R FOR HEARD OVER C! 1+ NEXT DROP R> ;
: REPLY ( to -- u ) HEARD-ALL 0 ASKING ! ;
CREATE ANSWER 8 ALLOT   VARIABLE VA
: SAYS  ( -- n ) 0 ANSWER ! ANSWER REPLY DROP ANSWER @ ;
: NUM   ( n -- ) VA ! VA 4 ARG ;
VARIABLE TCP-OURS  7 TCP-OURS !   : TCP-IDLE? -1 ;   VARIABLE HICCUP  0 HICCUP !
VARIABLE GET-LIMIT   : LIMIT ( ms -- ) DROP ;   : LATE? ( -- f ) 0 ;
: TCP-DIAL ( host u port -- ok? ) 2 1 FRAME NUM ARG SAYS ;
: TCP-SEND ( a u -- ok? ) 1 2 FRAME ARG SAYS ;
: TCP-GET  ( a u -- n ) 1 3 FRAME NUM HEARD-ALL ?DUP 0= IF SAYS THEN 0 ASKING ! ;
: TCP-HANG-UP ( -- ) HICCUP @ IF 0 HICCUP ! 1234 THROW THEN 0 4 FRAME SAYS DROP ;
: GIVE  ( a u -- ) 1 5 FRAME ARG SAYS DROP ;
: TAKE-IN ( to -- u ) 0 6 FRAME REPLY ;
VARIABLE TLS   : COMPLAIN 2DROP ;
: SEEDED ( a u -- ok? ) 1 7 FRAME DUP NUM OVER REPLY DROP 2DROP -1 ;
`;
const RANDOM = ': RANDOM SEEDED ;\n';
const FAKES = `260 CONSTANT GCM-SIZE
: SHA256-START 0 10 FRAME SAYS DROP ;       : SHA256-ADD 1 11 FRAME ARG SAYS DROP ;
: SHA256-COPY 0 12 FRAME REPLY DROP ;
: SHA256-END 0 12 FRAME REPLY DROP ;
VARIABLE TO1   : SUM>  TO1 @ REPLY DROP ;
: SHA256 TO1 ! 1 13 FRAME ARG SUM> ;        : SHA384 TO1 ! 1 14 FRAME ARG SUM> ;   : SHA512 TO1 ! 1 15 FRAME ARG SUM> ;
: HMAC256 TO1 ! 2 16 FRAME ARG ARG SUM> ;   : HKDF-EXTRACT HMAC256 ;
: HKDF-LABEL ( secret label u context u to u -- ) SWAP TO1 ! 4 17 FRAME NUM ARG ARG 20 ARG SUM> ;
: X25519 2 18 FRAME 20 ARG 20 ARG TO1 ! SUM> TO1 @ 20 ZEROS! 0= ;
: X25519-BASE 1 19 FRAME 20 ARG REPLY DROP ;
: GCM-KEY 10 MOVE ;
VARIABLE T1 VARIABLE T2
: GCM-SEAL 2DUP T2 ! T1 ! 4 1A FRAME ARG ARG C ARG 10 ARG T1 @ REPLY DROP ;
: GCM-OPEN 10 + 2DUP T2 ! T1 ! 4 1B FRAME ARG ARG C ARG 10 ARG T1 @ REPLY 0= 0= ;
: EC4 ( pub hash u r s n op ) 4 SWAP FRAME >R R@ ARG R@ ARG ARG R> 2* 1+ ARG SAYS ;
: DER>RS 2 8 FRAME NUM ROT ROT ARG REPLY 0= 0= ;
: P256-VERIFY 20 1C EC4 ;   : P384-VERIFY 30 1D EC4 ;
: RSA-PKCS1? 5 1E FRAME NUM ARG ARG ARG ARG SAYS ;   : RSA-PSS? 5 1F FRAME NUM ARG ARG ARG ARG SAYS ;
`.replace('VARIABLE T1 ', ': X 0 ; VARIABLE T1 ').replace(': X25519 2', ': ZEROS! 0 SWAP FOR OVER C@ OR SWAP 1+ SWAP NEXT NIP 0= ;\n: X25519 2');
// Every buffer of the crypto words that may hold a secret: filled with 99, and how many cells of it are left after SCRUB. SHA-512 sees only certificates
const SECRET = 'REGS 600|X-KEY 20|M-T 410|MAC-KEY 40|MAC-SUM 20|EX-T 20|WIRES 4 + 1EC|WINDOW 120|W256 100|WORK /HASH|TRANSCRIPT /HASH|G-ACC 10|G-X 10|G-Z 20|G-PAD 10|G-TAG 10|SECRETS SECRETS#|OUT-BUF OUT#'.split('|');
const SOIL = FAKE ? '' : `HEX
: SOIL  ( a u -- ) FOR 99 OVER C! 1+ NEXT DROP ;
: MARKS ( a u -- ) 0 ROT ROT 2 RSHIFT FOR DUP @ 99999999 = IF SWAP 1+ SWAP THEN 4 + NEXT DROP U. ;
: SOILED ( -- ) ${SECRET.map(x => x + ' SOIL').join('\n  ')} ;
: STAINS ( -- ) ${SECRET.map(x => x + ' MARKS').join('\n  ')} ;
: HASH. ( a u -- ) 0 ROT ROT FOR COUNT >R SWAP 1F * R> + SWAP NEXT DROP U. ;
CREATE V-REGS 140 ALLOT   V-REGS 140 ERASE
: STATE. ( -- ) ${SECRET.map(x => x + ' HASH.').join('\n  ')} V-REGS 140 HASH. ;
`;
const WATCH = () => { const src = fs.readFileSync('web/crypto.fth', 'latin1'), at = src.indexOf('VARIABLE DER-END'); return `HEX VARIABLE FORBID   VARIABLE SEEN   -1 FORBID !
: C@ DUP FORBID @ U< 0= IF 1 SEEN +! THEN C@ ;
: COUNT DUP 1+ SWAP C@ ;   CREATE SIG 80 ALLOT   CREATE RS 40 ALLOT
${src.slice(at, src.indexOf('\\ ---', at))}
: SHORT ( u -- ) SIG OVER + FORBID ! 0 SEEN ! SIG SWAP RS 20 DER>RS . SEEN @ . -1 FORBID ! ;
DECIMAL
`; };
const USE = `HEX 0 #HOST !
CREATE PAGE-BUF 1000 ALLOT   VARIABLE GOT#
: .HOW ( f -- ) IF VERIFIED? @ IF ." OPEN " ELSE ." OPEN UNVERIFIED " THEN ELSE ." REFUSED: " .REASON THEN CR ;
: PULL ( -- ) 0 GOT# ! BEGIN PAGE-BUF 1000 TLS-GET DUP 0 > WHILE DUP GOT# +! PAGE-BUF SWAP GIVE REPEAT
  IF ." BROKEN: " .REASON ELSE ." END" THEN CR ;
: HOST ( "name" -- ) PARSE-NAME ;
: GO   ( host u port -- ) TLS-OPEN DUP .HOW IF S" hello" TLS-SEND 0= IF ." CANNOT SEND" CR THEN PULL THEN TLS-CLOSE ;
: GO-ANY ( host u port -- ) TLS-OPEN-ANY DUP .HOW IF S" hello" TLS-ASK-ANY 0= IF ." CANNOT SEND" CR THEN PULL THEN TLS-CLOSE ;
: ROOTS-IN ( -- ) HERE DUP TAKE-IN DUP ALLOT ROOTS! ;
VARIABLE BAD-OPEN
: MANY ( n -- ) 0 BAD-OPEN ! FOR S" a.test" 1BB TLS-OPEN IF 1 BAD-OPEN +! THEN TLS-CLOSE NEXT BAD-OPEN @ ." OPENED " . CR ;
: TIMED ( host u port -- ) 2 2 FRAME 0 0 ARG 0 0 ARG SAYS DROP TLS-OPEN .HOW TLS-CLOSE ;
: SECRETS-LEFT ( -- ) 0 SECRETS SECRETS# FOR COUNT ROT OR SWAP NEXT DROP IN-BUF IN# FOR COUNT ROT OR SWAP NEXT DROP ." LEFT " . CR ;
: REPLAY ( -- ) \\ the hello of the RFC and its private key, in place of ours
  TLS-CLOSE 0 HS# ! 0 MSG# ! 0 DATA# ! 0 THEIRS ! -1 LOOSE !  S" server" HOST$ PUT$
  PRIVATE TAKE-IN DROP  OUT-BUF 5 + TAKE-IN 5 + OUT> !  0 0 ID$ PUT$  TCP-OURS @ ON-TCP !  1 PHASE ! ['] GREET GUARDED .HOW ;
DECIMAL
`.replace('HEX 0 #HOST !', 'HEX');

function image(cpu, name, patch = t => t) {
  const at = `${dir}/${cpu}-${name}`, base = at + '/boot', f = n => `forth/${n}.fth`, w = (n, t) => { fs.writeFileSync(`${at}/${n}.fth`, t); return `${at}/${n}.fth`; };
  fs.mkdirSync(at, { recursive: true });
  const boot = cpu === 'x86' ? 'core boot x86 lang text pc console guard stitch86 stitch' : 'core boot arm64 lang virt console trap stitch64 stitch';
  const real = ['web/crypto.fth', cpu === 'arm' ? 'web/crypto64.fth' : 'web/crypto86.fth'];
  execFileSync('node', ['tools/cross.js', base + '.img', ...boot.split(' ').map(f), w('on', '0 VP ! NATIVE-ON\n'),
    w('more', MORE), ...FAKE ? [w('fakes', FAKES)] : real, w('random', 'HEX\n' + RANDOM + (name === 'rfc' ? ': RSA-PSS? 5 1F FRAME NUM ARG ARG ARG ARG SAYS ;\n' : '')),
    w('x509', patch(fs.readFileSync('web/x509.fth', 'latin1'))), w('tls', patch(fs.readFileSync('web/tls.fth', 'latin1'))), w('use', SOIL + USE + (name === 'chain' && !FAKE ? WATCH() : '')), f('start')]);
  if (cpu === 'x86') return ['qemu-system-i386', '-kernel', 'build/bootvm', '-initrd', base + '.img'];
  const vm = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(vm);
  fs.writeFileSync(base + '.img', Buffer.concat([vm, fs.readFileSync(base + '.img')]));
  return ['qemu-system-aarch64', '-M', 'virt', ...own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'], '-kernel', base + '.img'];
}
// All that we start goes with us, however we end
const children = [];
process.on('exit', () => children.forEach(c => c.kill('SIGKILL')));
for (const s of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(s, () => process.exit(1));
class Machine {
  constructor(cpu, name, patch) {
    const [qemu, ...rest] = image(cpu, name, patch);
    this.q = spawn(qemu, [...rest, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']);
    this.text = ''; this.log = ''; this.buf = NONE; this.name = cpu + ' ' + name; this.got = NONE; this.rnd = [];
    this.q.stdout.on('data', d => { this.buf = this.buf.length ? Buffer.concat([this.buf, d]) : d; this.parse(); });
    children.push(this.q);
    this.q.stderr.on('data', d => this.log += d);
    this.q.on('close', () => { this.dead = true; this.wait?.('DEAD'); });
    this.ready = this.until();
  }
  until(ms = 60000) {
    return new Promise(yes => {
      const t = setTimeout(() => { this.wait = null; yes('HANG ' + this.text.slice(-300)); }, ms);
      this.wait = s => { clearTimeout(t); this.wait = null; const x = this.text; this.text = ''; yes(s || x); };
      if (this.dead) this.wait('DEAD');
    });
  }
  async type(line, ms) { const p = this.until(ms); this.q.stdin.write(line + '\r'); return (await p).replace(/\r/g, '').replace(line + '\n', '').replace(/ ?ok\n$/, '').trim(); }
  answer(b) { if (!this.dead) this.q.stdin.write(Buffer.concat([Buffer.from([b.length & 255, b.length >> 8]), b])); }
  num(n) { const b = Buffer.alloc(4); b.writeInt32LE(n); this.answer(b); }
  parse() {
    for (;;) {
      const at = this.buf.indexOf(1);
      const text = this.buf.subarray(0, at < 0 ? undefined : at).toString('latin1');
      this.text += text; this.log += text; this.buf = at < 0 ? NONE : this.buf.subarray(at);
      if (at < 0) { if (/( ok|forth-os .*)\r\n$|\?( line .*)?\r\n$|\^C\r\n$/.test(this.text)) this.wait?.(); return; }
      if (this.buf.length < 3) return;
      const list = []; let i = 3;
      for (let k = this.buf[2]; k; k--) {
        if (this.buf.length < i + 2) return;
        const n = this.buf.readUInt16LE(i); if (this.buf.length < i + 2 + n) return;
        list.push(Buffer.from(this.buf.subarray(i + 2, i + 2 + n))); i += 2 + n;
      }
      const op = this.buf[1]; this.buf = this.buf.subarray(i);
      this.ask(op, list.reverse());
    }
  }
  // what the machine asks for. Arguments come in the order of the stack picture
  ask(op, a) {
    const n = b => b.readUInt32LE(0);
    switch (op) {
      case 1: return this.dial(a[0].toString('latin1'), n(a[1]));
      case 2: if (a.length === 2) { this.t0 = process.hrtime.bigint(); return this.num(-1); } return this.num(this.line?.send(a[0]) ? -1 : 0);
      case 3: this.want = n(a[0]); return this.feed();
      case 4: this.line?.close(); this.line = null; this.want = 0; if (this.t0) { this.took = Number(process.hrtime.bigint() - this.t0) / 1e6; this.t0 = null; } return this.num(0);
      case 5: this.got = Buffer.concat([this.got, a[0]]); return this.num(0);
      case 6: return this.answer(this.gift.shift());
      case 7: return this.answer(crypto.randomBytes(n(a[0])));
      case 8: {                                   // DER>RS, strict: only what der() would make of the same numbers
        const k = n(a[1]), b = a[0], l = b[3], r = b.subarray(4, 4 + l), s = b.subarray(6 + l), pure = x => x[0] ? x : x.subarray(1);
        const good = r.length && s.length && b.equals(der(0x30, der(2, r), der(2, s))) && [r, s].every(x => x[0] < 128 && (x[0] || x[1] > 127) && pure(x).length <= k);
        return this.answer(good ? Buffer.concat([r, s].map(x => Buffer.concat([Buffer.alloc(k), x]).subarray(-k))) : NONE); }
      case 16: this.sum = crypto.createHash('sha256'); return this.num(0);
      case 17: this.sum.update(a[0]); return this.num(0);
      case 18: return this.answer(this.sum.copy().digest());
      case 19: return this.answer(hash(a[0])); case 20: return this.answer(hash(a[0], 'sha384')); case 21: return this.answer(hash(a[0], 'sha512'));
      case 22: return this.answer(hmac(a[0], a[1]));
      case 23: return this.answer(label(a[0], a[1].toString(), a[2], n(a[3])));
      case 24: { let s = ZERO; try { s = shared(a[0], a[1]); } catch {} return this.answer(s); }
      case 25: return this.answer(xpublic(a[0]));
      case 26: return this.answer(gcm(...a));
      case 27: return this.answer(ungcm(a[0], a[1], a[2], a[3].subarray(0, -16), a[3].subarray(-16)) ?? NONE);
      case 28: return this.num(ec('P-256', a) ? -1 : 0); case 29: return this.num(ec('P-384', a) ? -1 : 0);
      case 30: case 31: return this.num(rsa(op === 31, a, n(a[4])) ? -1 : 0);
      default: throw Error('op ' + op);
    }
  }
  // the line to the server: either a socket, or a function that gets what we send
  dial(host, port) {
    const line = this.line = { in: NONE, ended: 0 }, push = b => { line.in = Buffer.concat([line.in, b]); this.feed(); };
    const end = r => { line.ended ||= r || 1; this.feed(); };
    if (this.server) {
      const s = server(this.server, push, () => end(1));
      line.close = () => {};
      line.send = b => { if (line.ended === 2) return false; s(b); return true; };
      return this.num(-1);
    }
    const s = net.connect(this.port || port, '127.0.0.1', () => this.num(-1));
    s.on('data', push); s.on('end', () => end(1)); s.on('error', e => { if (!line.up) { line.up = 1; if (e.code === 'ECONNREFUSED') this.num(0); } end(2); });
    line.send = b => { if (s.destroyed) return false; s.write(b); return true; }; line.close = () => s.end();
  }
  feed() {
    if (!this.want) return;
    const line = this.line;
    if (!line) { this.want = 0; this.answer(NONE); return this.num(-1); }
    if (line.in.length) {
      const b = line.in.subarray(0, Math.min(this.want, this.bite || 4096)); line.in = line.in.subarray(b.length); this.want = 0; this.answer(b);
    } else if (line.ended) { this.want = 0; this.answer(NONE); this.num(line.ended === 1 ? 0 : -1); }
  }
  stop() { this.q.kill(); }
}

// ---------------------------------------------------------------- the tests
let passed = 0, failed = 0;
const check = (m, what, got, want) => {
  const ok = want instanceof RegExp ? want.test(got) : got === want;
  ok ? passed++ : failed++;
  if (!ok) console.log(`FAIL ${m.name}: ${what}: got ${JSON.stringify(String(got).slice(-300))}, want ${want}`);
  else if (process.env.V) console.log(`ok   ${m.name}: ${what}: ${String(got).split('\n')[0].slice(0, 100)}`);
};
const dateLine = t => { const d = new Date(t); return `DECIMAL ${d.getUTCFullYear()} ${d.getUTCMonth() + 1} ${d.getUTCDate()} ${d.getUTCHours()} ${d.getUTCMinutes()} DATE!`; };
async function start(cpu, name, patch) {
  const m = new Machine(cpu, name, patch), hello = await m.ready;
  if (!/forth-os/.test(hello)) { check(m, 'starts', hello, 'a prompt'); throw Error('does not start'); }
  m.gift = [roots()]; await m.type('ROOTS-IN'); await m.type(dateLine(now));
  return m;
}
const go = (m, o, host = 'a.test', ms) => { m.server = o; m.got = NONE; return m.type(`HOST ${host} 443 GO`, ms); };
const any = (m, o) => { m.server = o; m.got = NONE; return m.type('HOST a.test 443 GO-ANY'); };
const good = { chain: [leaf(pair('p256', 5), interE), interE] };
const OPEN = /^OPEN \nEND$/, no = t => RegExp('^REFUSED: ' + t);

const groups = {
  async chain(cpu) {                              // certificates, with our own server
    const m = await start(cpu, 'chain'), P = pair('p256', 5), by = interE;
    const fine = async (what, chain, host, more) => check(m, what, await go(m, { chain, ...more }, host), OPEN);
    const bad = async (what, chain, why, host, more) => {
      let sent = false;
      check(m, what, await go(m, { chain, opened: () => { sent = true; }, ...more }, host), no(why));
      check(m, what + ': nothing of ours was sent', sent, false);
    };
    await fine('P-256, intermediate, P-384 root', [leaf(P, interE), interE]);
    await fine('directly below the root', [leaf(P, rootE)]);
    await fine('RSA, intermediate, RSA 4096 root', [leaf(pair('rsa', 2), interR), interR]);
    await fine('P-384 key', [leaf(pair('p384', 2), interE), interE]);
    await fine('RSA-PSS and SHA-384 in certificates', [leaf(P, interR, { alg: 'pss256' }), CA('Inter R', pair('rsa', 1), rootR, { alg: 'pss384' })]);
    await fine('RSA PKCS#1 with SHA-384', [leaf(P, interR, { alg: 'rsa384' }), interR]);
    await fine('RSA PKCS#1 with SHA-512', [leaf(P, interR, { alg: 'rsa512' }), interR]);
    await fine('server signs with PSS SHA-384', [leaf(pair('rsa', 2), interR), interR], 'a.test', { sigAlg: ['pss384', '0805'] });
    await fine('root sent too, wrong order, one too many', [leaf(P, interE), interR, rootE, interE]);
    await fine('two intermediates', [leaf(P, CA('I2', pair('p256', 6), interE)), CA('I2', pair('p256', 6), interE), interE]);
    await fine('path length just enough', [leaf(P, CA('I0', pair('p256', 6), rootE, { path: 0 })), CA('I0', pair('p256', 6), rootE, { path: 0 })]);
    const wild = [leaf(P, by, { names: ['*.a.test', 'b.test'] }), by];
    await fine('wildcard', wild, 'www.a.test'); await fine('capitals', wild, 'WwW.A.tEsT'); await fine('second name', wild, 'b.test');
    await bad('wildcard for no part', wild, 'the certificate is for another name', 'a.test');
    await bad('wildcard for two parts', wild, 'the certificate is for another name', 'x.www.a.test');
    await bad('wildcard for all of .test', [leaf(P, by, { names: ['*.test', '*', 'w*.a.test', '*w.a.test', 'www.*.test'] }), by], 'the certificate is for another name', 'www.a.test');
    await bad('wrong name', good.chain, 'the certificate is for another name', 'b.test');
    await bad('name with a zero byte', [leaf(P, by, { names: ['b.test\0.a.test', 'b.test\0'] }), by], 'the certificate is for another name', 'b.test');
    await bad('only a common name', [make({ name: 'a.test', key: P, by, exts: [X.usage(0x80)] }), by], 'the certificate is for another name');
    for (const h of ['1.2.3.4', 'a..test', '.a.test', 'a.test.', 'a_b.test', 'x'.repeat(200)]) if (h.length < 100) await bad('host ' + h, good.chain, 'not a name of a server', h);
    await bad('expired', [leaf(P, by, { to: now - DAY }), by], 'a certificate has expired');
    await bad('not yet valid', [leaf(P, by, { from: now + DAY }), by], 'a certificate is not valid yet');
    await bad('intermediate expired', [leaf(P, interE), CA('Inter E', pair('p256', 4), rootE, { to: now - DAY })], 'a certificate has expired');
    await bad('root expired', [leaf(P, rootOld)], 'a certificate has expired');
    await bad('self-signed', [leaf(P, null)], 'signed by nobody whom we trust');
    await bad('self-signed as CA', [make({ name: 'x', key: P, exts: [X.ca(), X.san('a.test')] })], 'signed by nobody whom we trust');
    const other = CA('Other', pair('p256', 7)); await bad('unknown root', [leaf(P, other), other], 'signed by nobody whom we trust');
    await bad('a root of the same name with another key', [leaf(P, stranger), stranger], 'a wrong signature in the chain');
    await bad('intermediate missing', [leaf(P, interE)], 'signed by nobody whom we trust');
    const noCa = make({ name: 'Fake', key: pair('p256', 8), by: interE, exts: [X.noCa(), X.usage(0x80), X.san('x.test')] });
    await bad('intermediate is no CA', [leaf(P, noCa), noCa, interE], 'the issuer is no CA');
    const noBc = make({ name: 'Fake', key: pair('p256', 8), by: interE, exts: [X.usage(6)] });
    await bad('intermediate says nothing about being a CA', [leaf(P, noBc), noBc, interE], 'the issuer is no CA');
    const v1 = make({ name: 'Fake', key: pair('p256', 8), by: interE, version: 1, exts: [] });
    await bad('intermediate of version 1', [leaf(P, v1), v1, interE], 'the issuer is no CA');
    const mute = make({ name: 'Fake', key: pair('p256', 8), by: interE, exts: [X.ca(), X.usage(0x80)] });
    await bad('intermediate may not sign certificates', [leaf(P, mute), mute, interE], "the issuer's key is not for certificates");
    const short = CA('Short', pair('p256', 6), rootE, { path: 0 }), below = CA('Below', pair('p256', 8), short);
    await bad('path length broken', [leaf(P, below), below, short], 'too many CAs below one');
    const tight = CA('T', pair('p256', 8), rootTight); await bad('path length of the root broken', [leaf(P, tight), tight], 'too many CAs below one');
    await bad('signature changed, leaf', [leaf(P, by, { twist: 1 }), by], 'a wrong signature in the chain');
    await bad('signature changed, intermediate', [leaf(P, interE), CA('Inter E', pair('p256', 4), rootE, { twist: 1 })], 'a wrong signature in the chain');
    await bad('signature changed, RSA', [leaf(P, interR, { twist: 1 }), interR], 'a wrong signature in the chain');
    await bad('signature changed, PSS', [leaf(P, interR, { twist: 1, alg: 'pss256' }), interR], 'a wrong signature in the chain');
    await bad('SHA-1', [leaf(P, interR, { alg: 'rsa1' }), interR], 'signed in a way that we do not know');
    await bad('two opinions on the algorithm', [leaf(P, interR, { inner: 'rsa384' }), interR], 'damaged');
    await bad('RSA of 4160 bits', [leaf(pair('huge'), interR), interR], 'a key of an unknown kind|a key'); check(m, 'also by hand', await any(m, { chain: [leaf(pair('huge'), interR), interR] }), /REFUSED: a key of an unknown kind/);
    await bad('RSA of 1024 bits', [leaf(pair('weak'), interR), interR], 'a key is too short');
    await bad('Ed25519 key', [leaf(pair('ed'), interR), interR], 'a key is too short, or of an unknown kind', 'a.test', { sigAlg: ['ec256', '0403'], signKey: P });
    const leafX = (...exts) => leaf(P, by, { exts });
    await bad('unknown critical extension', [leafX(X.san('a.test'), ext('2a0304', der(5), true)), by], 'a certificate has limits');
    await fine('unknown extension, not critical', [leafX(X.san('a.test'), ext('2a0304', der(5))), by]);
    // bits of the usage that are said to be unused, and yet are there
    await fine('usage, the unused bits are 0', [leafX(X.san('a.test'), X.usage(0x80, 7)), by]);
    await bad('usage of the leaf, unused bits set', [leafX(X.san('a.test'), X.usage(0x84, 6)), by], 'damaged');
    const sly = make({ name: 'Fake', key: pair('p256', 8), by: interE, exts: [X.ca(), X.usage(0x04, 6)] });
    await bad('usage of a CA, only in unused bits', [leaf(P, sly), sly, interE], 'damaged');
    const limited = make({ name: 'Lim', key: pair('p256', 8), by: interE, exts: [X.ca(), X.usage(6), ext('551d1e', der(0x30, der(0xa0, der(0x30, der(0x82, 'b.test')))), false)] });
    await bad('limits on names', [leaf(P, limited), limited, interE], 'a certificate has limits');
    await bad('only for clients', [leafX(X.san('a.test'), X.client()), by], 'a certificate is not for servers');
    await bad('not for signing', [leafX(X.san('a.test'), X.usage(0x20)), by], 'the certificate is not for signing');
    await bad('the same extension twice', [leafX(X.san('b.test'), X.san('a.test')), by], 'damaged');
    await bad('no certificate', [], 'the server sent no certificate');
    await bad('eleven certificates', [good.chain[0], ...Array(10).fill(interE)], 'too many certificates');
    await bad('empty certificate', [{ ...good.chain[0], der: NONE }, by], 'damaged');
    await bad('garbage certificate', [{ ...good.chain[0], der: crypto.randomBytes(400) }, by], 'damaged');
    await bad('garbage after it', [{ ...good.chain[0], der: Buffer.concat([good.chain[0].der, Buffer.from([0])]) }, by], 'damaged');
    await bad('garbage intermediate', [leaf(P, interE), { der: crypto.randomBytes(300) }], 'damaged');
    // dates
    await m.type('0 DATED !'); await bad('no date', good.chain, 'the date is not known');
    await m.type(dateLine(now + 40 * DAY)); await bad('the date set too late', good.chain, 'a certificate has expired');
    await m.type(dateLine(now)); check(m, 'no such day', await m.type('2025 2 29 0 0 DATE!'), 'no such time'); check(m, 'then there is none', await m.type('TODAY .'), '0');
    for (const [y, mo, d, h, mi] of [[2000, 1, 1, 0, 0], [2024, 2, 29, 23, 59], [2100, 3, 1, 0, 1], [2400, 2, 29, 5, 6], [9999, 12, 31, 23, 59], [2026, 12, 19, 1, 2]])
      check(m, `${y}-${mo}-${d}`, await m.type(`${y} ${mo} ${d} ${h} ${mi} MINUTES U.`), String((Date.UTC(y, mo - 1, d, h, mi) - Date.UTC(2000)) / 60000));
    await m.type(dateLine(now));
    const sec = async () => +(await m.type('UPTIME U.')), s0 = await sec(), t0 = Date.now(); await new Promise(y => setTimeout(y, 2200)); const s1 = await sec();
    check(m, 'the clock goes on', s1 - s0 >= 2 && s1 - s0 <= (Date.now() - t0) / 1000 + 2, true); await m.type('UPTIME 600 - DATED-AT !'); check(m, 'and the date with it', await m.type('TODAY DATED @ - .'), '10'); await m.type(dateLine(now));
    if (!FAKE) {                                  // signatures that end too early: does anybody look behind them? C@ and COUNT watch
      const put = (...b) => b.map((x, i) => `${x} SIG ${i} + C!`).join(' ');
      for (const [what, b, want] of [['nothing', [], '0 0'], ['one byte', [48], '0 0'], ['two', [48, 0], '0 0'], ['no room for the second', [48, 6, 2, 4, 1, 2, 3, 4], '0 0'], ['one byte of the second', [48, 6, 2, 3, 1, 2, 3, 2], '0 0'],
        ['the second has no bytes', [48, 6, 2, 2, 1, 2, 2, 0], '0 0'], ['a good one', [48, 6, 2, 1, 5, 2, 1, 6], '-1 0'], ['the first too long', [48, 6, 2, 9, 1, 2, 1, 1], '0 0']]) {
        await m.type('SIG 128 ERASE ' + put(...b)); check(m, 'a signature: ' + what, await m.type(b.length + ' SHORT'), want); }
    }
    // a connection belongs to its slot of TCP
    let told = 0; m.server = { ...good, data: () => { told++; } }; const one = async w => { told = 0; check(m, w + ', open', await m.type('HOST a.test 443 TLS-OPEN .'), '-1'); };
    await one('slot'); check(m, 'another slot sends nothing', await m.type('8 TCP-OURS ! S" key" TLS-SEND . PAGE-BUF 10 TLS-GET .'), '0 -1'); check(m, 'nothing came', told, 0);
    const line = m.line; check(m, 'nor does it hang up', await m.type('TLS-CLOSE PHASE @ .') + ' ' + (m.line === line), '0 true'); check(m, 'and the keys are gone', await m.type('7 TCP-OURS ! S" key" TLS-SEND . SECRETS-LEFT'), /^0 LEFT 0/);
    await one('broken off in the middle of closing'); await m.type(': CLOSING [\'] TLS-CLOSE CATCH . ; 1 HICCUP ! CLOSING'); check(m, 'it is not open', await m.type('S" key" TLS-SEND .'), '0'); check(m, 'nothing came either', told, 0);
    check(m, 'and closes then', await m.type('TLS-CLOSE PHASE @ . SECRETS-LEFT'), /^0 LEFT 0/); check(m, 'a good one after it', await go(m, good), OPEN);
    // nobody proved
    const self = { chain: [leaf(P, null)] };
    check(m, 'to anybody', await any(m, self), /^NOT VERIFIED: signed by nobody whom we trust\nOPEN UNVERIFIED \nEND$/);
    check(m, 'that was for one connection', await go(m, self), no('signed by nobody'));
    check(m, 'a good one is verified there too', await any(m, good), OPEN); m.server = self;
    let data = false; self.data = () => { data = true; };
    check(m, 'a key is not sent', await m.type('HOST a.test 443 TLS-OPEN-ANY . S" key" TLS-SEND . .REASON S" key" TLS-ASK-ANY . TLS-CLOSE'), /-1 0 not verified, so nothing is sent\s*0$/); check(m, 'really not', data, false);
    m.server = { ...good }; check(m, 'a key is sent if verified', await m.type('HOST a.test 443 TLS-OPEN . S" key" TLS-SEND . TLS-CLOSE'), '-1 -1');
    check(m, 'even so they need the key', await any(m, { ...self, signKey: pair('p256', 8) }), /NOT VERIFIED.*\nREFUSED: the server does not have/);
    m.stop();
  },

  async evil(cpu) {                               // the protocol
    const m = await start(cpu, 'evil'), G = good, big1 = Buffer.alloc(40000, 'x');
    const fine = async (what, o) => { let trouble = ''; const r = await go(m, { ...G, fail: t => { trouble = t; }, ...o }); check(m, what, trouble + r, OPEN); };
    const bad = async (what, o, why) => { let sent = false; const r = await go(m, { ...G, opened: () => { sent = true; }, ...o }); check(m, what, r, no(why)); check(m, what + ': nothing sent', sent, false); };
    const later = async (what, o, want) => check(m, what, await go(m, { ...G, ...o }), want);
    const flip = (b, i) => { const c = Buffer.from(b); c.length && (c[(i + c.length) % c.length] ^= 1); return c; };
    const only = (n, f) => (name, msg) => name === n ? f(msg) : msg;
    await fine('plain', {}); check(m, 'echo', m.got.toString(), 'hello');
    await fine('each message in a record', { apart: true }); await fine('records of 1 byte', { size: 1 }); await fine('records of 100 bytes', { size: 100 });
    await fine('hello in pieces', { split1: true }); await fine('padding', { pad: 3000 }); await fine('no change-cipher-spec', { noCcs: true });
    m.bite = 1; await fine('TCP gives one byte at a time', {}); m.bite = 0;
    let cert; await fine('asks for our certificate', { ask: true, gotCert: b => { cert = b.toString('hex'); } }); check(m, 'we have none', cert, '0b00000400000000');
    await fine('no extensions', { ee: NONE });
    const back = async (what, f, n = 40000) => { await later(what, { data: f }, OPEN); check(m, what + ': bytes', m.got.length + ' ' + hash(m.got).toString('hex'), n + ' ' + hash(big1.subarray(0, n)).toString('hex')); };
    const pour = (a, size, pad) => { for (let i = 0; i < 40000; i += size) a.send(a.seal(23, big1.subarray(i, i + size), pad)); a.send(a.seal(21, hex('0100'))); a.end(); };
    await back('40000 bytes, largest records', (b, a) => pour(a, 16384)); await back('40000 bytes, padded', (b, a) => pour(a, 1000, 200));
    await back('empty records between', (b, a) => { for (let i = 0; i < 20; i++) a.send(a.seal(23, NONE)); pour(a, 4000); });
    await back('tickets between', (b, a) => { a.send(a.seal(22, a.msg(4, crypto.randomBytes(300)))); a.send(a.seal(22, a.msg(4, NONE).subarray(0, 2))); a.send(a.seal(22, a.msg(4, NONE).subarray(2))); pour(a, 4000); });
    let updated = 0;
    await back('new keys', (b, a) => { a.send(a.seal(22, hex('1800000100'))); a.rekey(); a.send(a.seal(23, big1.subarray(0, 10000))); a.send(a.seal(22, hex('1800000101'))); a.rekey(); a.send(a.seal(23, big1.subarray(0, 30000 - 16384))); a.send(a.seal(23, big1.subarray(0, 16384))); a.send(a.seal(21, hex('0100'))); a.end(); });
    m.server = { ...G, updated: () => updated++, data: (b, a) => { if (String(b) === 'one') { a.send(a.seal(22, hex('1800000101'))); a.rekey(); a.send(a.seal(23, Buffer.from('1'))); } else a.send(a.seal(23, b)); } };
    check(m, 'new keys, also ours', await m.type('HOST a.test 443 TLS-OPEN . S" one" TLS-SEND . PAGE-BUF 9 TLS-GET . S" two" TLS-SEND . PAGE-BUF 9 TLS-GET . PAGE-BUF 3 TYPE TLS-CLOSE'), '-1 -1 1 -1 3 two');
    check(m, 'one update from us', updated, 1);
    let long = NONE; m.server = { ...G, data: b => { long = Buffer.concat([long, b]); } };
    await m.type('HOST a.test 443 TLS-OPEN . IN-BUF DROP 0 5000 TLS-SEND . TLS-CLOSE'); check(m, '5000 bytes from us', long.length, 5000);

    const rec = (b, i) => b.map((r, j) => j === i ? null : r).filter(Boolean);
    await bad('only TLS 1.2, in the hello', { exts: [] }, 'the server has only TLS 1.2'); await bad('the same, without extensions', { noExts: true }, 'the server has only TLS 1.2');
    await bad('the same, as older versions say it', { exts: [], suite: 'c02f', random: Buffer.concat([crypto.randomBytes(24), Buffer.from('DOWNGRD\x01', 'latin1')]) }, 'the server has only TLS 1.2');
    await bad('TLS 1.2 in the extension', { exts: [[43, hex('0303')]] }, 'the server has only TLS 1.2');
    await bad('HelloRetryRequest', { random: hash(Buffer.from('HelloRetryRequest')), exts: [[43, hex('0304')], [51, hex('0017')]] }, 'the server wants another kind of key');
    await bad('another cipher', { suite: '1302' }, 'another cipher'); await bad('another session', { id: Buffer.alloc(32) }, 'an answer to another hello');
    await bad('no key', { exts: [[43, hex('0304')]] }, 'the server sent no key'); await bad('key of zeros', { zeroKey: true }, 'a key that is none');
    await bad('P-256 key', { exts: [[43, hex('0304')], [51, Buffer.concat([hex('0017'), v16(Buffer.alloc(65, 4))])]] }, 'another kind of key than ours');
    await bad('extension twice', { exts: [[43, hex('0304')], [43, hex('0304')]] }, 'the same thing twice');
    await bad('extension that we did not send', { exts: [[43, hex('0304')], [41, hex('0000')]] }, 'an answer to what'); await bad('the same, encrypted', { ee: hex('002a0000') }, 'an answer to what');
    await bad('another protocol', { ee: hex('0010000500030268 32') }, 'the server does not speak');
    await bad('changed Finished', { tweak: only('finished', b => flip(b, -1)) }, 'the greeting was changed'); await bad('short Finished', { tweak: only('finished', b => Buffer.concat([hex('1400001f'), b.subarray(4, 35)])) }, 'the greeting was changed');
    // the parts of 30 u 02 u r 02 u s: kinds and lengths count too, not only the numbers
    for (const at of [8, 9, 10, 11]) for (const x of [1, 0x35]) await bad('signature, byte ' + at + ' changed', { tweak: only('verify', b => { const c = Buffer.from(b); c[at] ^= x; return c; }) }, 'the server does not have');
    await bad('signature, kind of its second number', { tweak: only('verify', b => { const c = Buffer.from(b); c[12 + c[11]] ^= 0x35; return c; }) }, 'the server does not have');
    await bad('changed signature', { tweak: only('verify', b => flip(b, -4)) }, 'the server does not have'); await bad('another key signs', { signKey: pair('p256', 8) }, 'the server does not have');
    await bad('signature for a client', { context: 'TLS 1.3, client CertificateVerify\0' }, 'the server does not have');
    await bad('PKCS#1 in the greeting', { chain: [leaf(pair('rsa', 2), interR), interR], sigAlg: ['rsa256', '0401'] }, 'a signature of a kind');
    await bad('P-256 key, SHA-384', { sigAlg: ['ec384', '0503'] }, 'a signature of a kind');
    await bad('a change that only we see', { honest: true, tweak: only('extensions', () => hex('080000020000')) }, 'the server does not have');
    for (const n of ['extensions', 'certificate', 'verify', 'finished']) await bad(n + ' missing', { tweak: only(n, () => NONE), cut: true }, 'a message at the wrong time|the connection was cut');
    await bad('wrong tag', { wire: r => [...r.slice(0, -1), flip(r.at(-1), -1)] }, 'a record was changed'); await bad('changed text', { wire: r => [...r.slice(0, -1), flip(r.at(-1), 40)] }, 'a record was changed');
    await bad('records out of order', { apart: true, wire: r => [r[0], r[2], r[4], r[3], r[5], r[6]].filter(Boolean) }, 'a record was changed'); await bad('a record twice', { apart: true, wire: r => [...r.slice(0, 3), r[2], ...r.slice(3)] }, 'a record was changed');
    await bad('a record lost', { apart: true, wire: r => rec(r, 3) }, 'a record was changed'); await bad('not encrypted', { wire: (r, a) => [r[0], a.plain(22, hex('080000020000'))] }, 'a message at the wrong time');
    await bad('too large, plain', { wire: r => [Buffer.concat([hex('1603034001'), Buffer.alloc(16385)])] }, 'a record is too long'); await bad('too large, encrypted', { wire: r => [r[0], Buffer.concat([hex('1703034101'), Buffer.alloc(16641)])] }, 'a record is too long');
    await bad('too large inside', { wire: (r, a) => [r[0], r[1], a.seal(22, Buffer.alloc(16390))] }, 'a record');
    await bad('a message of 16 MB', { wire: r => [Buffer.concat([hex('1603030004'), hex('02ffffff')])] }, 'a message is too long');
    await bad('too many certificates for the buffer', { chain: [G.chain[0], ...Array(9).fill({ der: Buffer.alloc(3000) })] }, 'a message is too long');
    await bad('HTTP instead', { wire: () => [Buffer.from('HTTP/1.1 400 Bad Request\r\n\r\n')] }, 'this is not TLS'); await bad('closes at once', { mute: true }, 'the connection was cut');
    await bad('an alert', { wire: (r, a) => [a.plain(21, hex('0228'))] }, 'the server sent an alert: 40'); await bad('a goodbye', { wire: (r, a) => [a.plain(21, hex('0100'))] }, 'the server ended it too early');
    await bad('endless change-cipher-spec', { wire: (r, a) => [r[0], ...Array(50).fill(r[1])] }, 'too many empty records'); await bad('empty message records', { wire: (r, a) => [r[0], a.plain(20, hex('01')), a.seal(22, NONE)] }, 'a (message at the wrong time|record was changed)');
    await bad('data before the end of the greeting', { wire: (r, a) => [r[0], r[1], a.seal(23, NONE)] }, 'a (message at the wrong time|record was changed)');
    for (const n of [1, 4, 5, 60, 130, 200, 900]) await bad('cut after ' + n, { cut: true, wire: r => [Buffer.concat(r).subarray(0, n)] }, 'the connection was cut');

    await later('cut in the data', { data: (b, a) => { a.send(a.seal(23, b)); a.end(); } }, /^OPEN \nBROKEN: the connection was cut$/); check(m, 'what came before it counts', m.got.toString(), 'hello');
    await later('cut in a record', { data: (b, a) => { a.send(a.seal(23, b).subarray(0, 12)); a.end(); } }, /BROKEN: the connection was cut$/);
    await later('data changed', { data: (b, a) => a.send(flip(a.seal(23, b), 8)) }, /BROKEN: a record was changed/); await later('record repeated', { data: (b, a) => { const r = a.seal(23, b); a.send(r); a.send(r); } }, /BROKEN: a record was changed/);
    await later('alert later', { data: (b, a) => a.send(a.seal(21, hex('0250'))) }, /BROKEN: the server sent an alert: 80/); await later('odd message later', { data: (b, a) => a.send(a.seal(22, a.msg(13, NONE))) }, /BROKEN: a message at the wrong time/);
    await later('change-cipher-spec later', { data: (b, a) => a.send(a.plain(20, hex('01'))) }, /BROKEN: a message at the wrong time/); await later('new keys in the middle', { data: (b, a) => a.send(a.seal(22, hex('180000010004000000'))) }, /BROKEN: a message at the wrong time/);
    await later('data in the middle of a message', { data: (b, a) => { a.send(a.seal(22, hex('0400'))); a.send(a.seal(23, b)); } }, /BROKEN: a message at the wrong time/); await later('endless empty records', { data: (b, a) => { for (let i = 0; i < 99; i++) a.send(a.seal(23, NONE)); } }, /BROKEN: too many empty records/);
    await later('only zeros', { data: (b, a) => a.send(a.seal(0, Buffer.alloc(9))) }, /BROKEN: a message at the wrong time/);
    await fine('and then again a good one', {}); check(m, 'no secrets left', await m.type('SECRETS-LEFT'), 'LEFT 0');
    if (!FAKE) {                                  // a closed connection leaves what one of zeros leaves, also in the vector registers: v0 to v7, v16 to v27
      const v = cpu === 'arm' ? ' V-REGS V-KEEP' : ''; if (v) await m.type('HEX CODE V-KEEP 8B160280 4C9F2000 4C9F2004 4C9F2010 4C9F2014 4C002018 B84046F6 ; DECIMAL');
      const after = async w => (await m.type('HEX' + v + ' STATE. DECIMAL')).split('\n').pop(); await go(m, good); const closed = await after(); m.server = { chain: [leaf(pair('p256', 5), null)] }; await m.type('HOST a.test 443 TLS-OPEN DROP'); const refused = await after();
      await m.type('SCRUB'); const zeros = await after(); check(m, 'after TLS-CLOSE the crypto words hold nothing of it', closed, zeros); check(m, 'nor after a refusal', refused, zeros);
      const last = x => x.split(' ').pop(); await m.type('SOILED SCRUB'); check(m, 'nor the vector registers of a record that was not sent yet', last(await after()), last(zeros));
    }
    if (!FAKE) check(m, 'stopped in the middle: what is left in the crypto words', await m.type('PLAIN SOILED SCRUB HEX STAINS DECIMAL' + (cpu === 'arm' ? ' QUICK' : '')), SECRET.map(() => 0).join(' ')); check(m, 'stack', await m.type('.S'), '');
    let x = new Set; for (let i = 0; i < 3; i++) await fine('hello is new each time', { saw: (k, b, c) => c || x.add(b.toString('hex').slice(0, 200)) }); check(m, 'three different', x.size, 3);
    m.stop();
  },

  async damage(cpu) {                             // each message, damaged at random, but well encrypted
    const m = await start(cpu, 'damage'), N = +process.env.N || (FAKE ? 300 : 60), names = ['hello', 'extensions', 'certificate', 'verify', 'finished'], rsaChain = [leaf(pair('rsa', 2), interR), interR];
    let sent = 0, harmless = 0;
    const spoil = b => {
      const c = Buffer.from(b), at = random(c.length);
      switch (random(6)) {
        case 0: c[at] ^= 1 << random(8); return c;
        case 1: c[at] = random(256) === c[at] ? c[at] ^ 255 : c[at] ^ 1 + random(255); return c;
        case 2: return c.subarray(0, at);
        case 3: return Buffer.concat([c.subarray(0, at), crypto.randomBytes(1 + random(9)), c.subarray(at)]);
        case 4: return Buffer.concat([c.subarray(0, at), c.subarray(Math.min(c.length, at + 1 + random(9)))]);
        default: { const n = 1 + random(20); for (let i = at; i < Math.min(at + n, c.length); i++) c[i] = random(3) ? 0xff : 0x80; return c.equals(b) ? flip0(c) : c; }
      }
    };
    const flip0 = c => { c[0] ^= 1; return c; }, base = m.dial.bind(m);
    let was, is;
    for (const n of names) for (const honest of [true, false]) {
      m.dial = (...a) => { m.server = { chain: random(2) ? good.chain : rsaChain, cut: true, honest, tweak: (x, b) => { if (x !== n) return b; was = b; is = spoil(b); return is; }, opened: () => {
        // a hello whose random number is another one is a good hello, if it is the server's own: those 32 bytes mean nothing
        const differ = [...is].flatMap((c, i) => c === was[i] ? [] : [i]);
        if (!honest && n === 'hello' && is.length === was.length && differ.every(i => i >= 6 && i < 38)) harmless++;
        else { sent++; console.log('FAIL opened', n, honest ? 'changed on the way' : 'sent so', was.toString('hex'), is.toString('hex')); } } }; return base(...a); };
      const r = await m.type(`DECIMAL ${N} HEX MANY .REASON`, 110000); check(m, `${n} damaged ${N} times, ${honest ? 'on the way' : 'by the server itself'}`, r.split('\n')[0].trim(), 'OPENED ' + harmless.toString(16).toUpperCase());
      if (harmless) console.log(m.name, harmless, 'of', N, 'had only another random number, from the server itself'); harmless = 0;
    }
    check(m, 'nothing of ours was sent', sent, 0);
    m.dial = base; check(m, 'still alive', await go(m, good), OPEN); check(m, 'stack', await m.type('.S'), '');
    m.stop();
  },

  async rfc(cpu) {                                // RFC 8448, section 3, byte for byte
    const m = await start(cpu, 'rfc', t => t.replace('ELSE A = 0= ?ASKED', 'ELSE DUP 1C = SWAP A = OR 0= ?ASKED').replace('4 ONLY 2DROP', '2DROP'));   // its hello asks for one thing more
    const R = RFC.map(hex), sent = [];
    m.dial = null; m.line = { in: Buffer.concat([R[2], R[3]]), ended: 0, close() {}, send(b) { sent.push(b); return true; } }; const line = m.line;
    m.gift = [R[0], R[1]];
    check(m, 'the greeting', await m.type('REPLAY'), /^NOT VERIFIED: the certificate is for another name\nOPEN UNVERIFIED$/);
    check(m, 'our hello', sent[0]?.subarray(5).toString('hex'), R[1].toString('hex')); check(m, 'our Finished', sent[1]?.toString('hex'), R[4].toString('hex'));
    line.in = Buffer.concat([R[5], R[7], R[8]]);
    await m.type(': TEXT PAGE-BUF 50 FOR 50 R@ - OVER C! 1+ NEXT DROP ; TEXT PAGE-BUF 50 TLS-ASK-ANY .'); check(m, 'our data', sent[2]?.toString('hex'), R[6].toString('hex'));
    check(m, 'their ticket, data and end', await m.type('PULL'), 'END'); check(m, 'bytes', m.got.toString('hex'), Buffer.from([...Array(50).keys()]).toString('hex'));
    await m.type('TLS-CLOSE'); check(m, 'our end', sent[3]?.toString('hex'), R[9].toString('hex')); m.stop();
  },

  async real(cpu) {                               // Node's and openssl's servers
    const m = await start(cpu, 'real'), list = { rsa: [leaf(pair('rsa', 2), interR), interR], ecdsa: [leaf(pair('p256', 5), interE), interE], p384: [leaf(pair('p384', 2), interE), interE] };
    const listen = s => new Promise(y => s.listen(0, '127.0.0.1', () => y(s.address().port))), servers = [];
    const page = Buffer.alloc(30000, 'The quick brown fox. ');
    for (const [name, c] of Object.entries(list)) {
      const s = tls.createServer({ key: keyPem(c[0]), cert: pem(...c), ALPNProtocols: ['http/1.1'] }, x => { x.on('error', () => {}); x.once('data', () => x.end(page)); }); s.on('tlsClientError', () => {}); servers.push(s);
      m.port = await listen(s); check(m, 'Node, ' + name, await go(m, null), OPEN); check(m, '30000 bytes', m.got.equals(page), true);
      await m.type('HOST a.test 443 TIMED'); times.push(`${cpu} ${name} ${m.took.toFixed(0)} ms`);
      check(m, 'Node, wrong name', await go(m, null, 'b.test'), no('the certificate is for another name'));
    }
    const s2 = tls.createServer({ key: keyPem(list.ecdsa[0]), cert: pem(...list.ecdsa), maxVersion: 'TLSv1.2' }); s2.on('tlsClientError', () => {}); servers.push(s2);
    m.port = await listen(s2); check(m, 'Node with TLS 1.2', await go(m, null), no('the server sent an alert: 70'));
    const s3 = net.createServer(s => { s.on('error', () => {}); s.once('data', () => s.end('HTTP/1.1 400\r\n\r\n')); }); servers.push(s3); m.port = await listen(s3); check(m, 'no TLS at all', await go(m, null), no('this is not TLS'));
    // certificates made by openssl itself
    const o = (...a) => execFileSync('openssl', a, { stdio: ['ignore', 'pipe', 'ignore'] }), p = `${dir}/${cpu}-o`;
    fs.writeFileSync(p + '.root.pem', pem(rootR)); fs.writeFileSync(p + '.root.key', keyPem(rootR)); fs.writeFileSync(p + '.ext', 'subjectAltName=DNS:*.o.test\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth,clientAuth\n');
    o('req', '-newkey', 'rsa:2048', '-nodes', '-keyout', p + '.key', '-out', p + '.csr', '-subj', '/O=Test/CN=o.test');
    o('x509', '-req', '-in', p + '.csr', '-CA', p + '.root.pem', '-CAkey', p + '.root.key', '-days', '9', '-sha384', '-extfile', p + '.ext', '-out', p + '.pem');
    await m.type(dateLine(Date.now() + 60e3));
    for (const [what, ...more] of [['plain'], ['asks for a certificate', '-verify', '2'], ['small records', '-max_send_frag', '512', '-split_send_frag', '512'], ['PSS', '-sigalgs', 'rsa_pss_rsae_sha384'], ['padding', '-record_padding', '1000'], ['only P-256', '-groups', 'P-256']]) {
      const probe = net.createServer(), port = await listen(probe); await new Promise(y => probe.close(y));
      const q = spawn('openssl', ['s_server', '-accept', '127.0.0.1:' + port, '-cert', p + '.pem', '-key', p + '.key', '-cert_chain', p + '.root.pem', '-rev', '-alpn', 'http/1.1', ...more], { stdio: ['pipe', 'pipe', 'pipe'] });
      children.push(q); let up = ''; q.stderr.on('data', d => up += d); await new Promise(y => { q.stdout.on('data', d => { up += d; if (/ACCEPT/.test(up)) y(); }); setTimeout(y, 1500); });
      m.port = port; m.server = null;
      await m.type(': OLLEH S" olleh" PAGE-BUF SWAP MOVE 10 PAGE-BUF 5 + C! ; OLLEH');
      const r = await m.type('HOST www.o.test 443 TLS-OPEN DUP .HOW DROP PAGE-BUF 6 TLS-SEND . PAGE-BUF 9 TLS-GET DROP PAGE-BUF 5 TYPE TLS-CLOSE');
      check(m, 'openssl, ' + what, r, what === 'only P-256' ? /REFUSED: the server sent an alert: 40/ : /OPEN\s+-1 hello$/); q.kill();
    }
    for (const s of servers) s.close(); m.stop();
  },

  async http(cpu) {                               // http.fth, tls.fth and net.fth together: the network card and the console of test/http.js
    const from = fs.readFileSync('test/http.js', 'latin1').replace(/^#!.*/, '').split(/\n(?:module\.exports|\(async \(\) => \{\n  for \(const c of cpus\))/)[0];
    const more = ['crypto', cpu === 'arm' ? 'crypto64' : 'crypto86', 'x509', 'tls'];
    const dial = `build/tls-test/http/${cpu}-dial.fth`; fs.mkdirSync('build/tls-test/http', { recursive: true }); fs.writeFileSync(dial, 'HEX\n: TCP-DIAL >R 2DROP S" 10.0.2.2" R> TCP-DIAL ;\n');
    const { image, box, listen } = Function('require', '__dirname', 'process', from.replace("dir = 'build/http-test'", "dir = 'build/tls-test/http'")
      .replace("['gzip', 'url', 'http'].map(f => `../web/${f}.fth`)", () => JSON.stringify([`../${dial}`, ...['gzip', 'url', 'http', ...more].map(f => `../web/${f}.fth`)]))
      + '\nreturn { image, box, listen };')(require, process.cwd() + '/test', process);
    image(cpu);
    const https = require('https'), seen = [], opts = { key: keyPem(good.chain[0]), cert: pem(...good.chain) }, page = Buffer.alloc(200000, 'So long, and thanks. ');
    let links = 0, ended = 0; const inClear = [], clear = require('http').createServer((q, r) => { inClear.push([q.method, q.url, q.headers['x-api-key']].join(' ')); const to = /^\/(30\d)\?(.*)/.exec(q.url); if (to) r.writeHead(+to[1], { Location: to[2] }); r.end('in the clear'); }), home = `http://a.test:${await listen(clear)}/`;
    const s = https.createServer(opts, (q, r) => { const body = []; q.on('data', d => body.push(d)); q.on('end', async () => {
      seen.push([q.method, q.url, q.headers['x-api-key'], Buffer.concat(body).length].join(' '));
      if (q.url === '/page') return r.end(page);
      const to = /^\/(30\d)\?(.*)/.exec(q.url); if (to) { r.writeHead(+to[1], { Location: to[2] }); return r.end('elsewhere'); }
      if (q.url === '/cut') { q.socket.write('HTTP/1.1 200 OK\r\nConnection: close\r\n\r\nhalf a '); return setTimeout(() => raw.destroy(), 200); }
      r.writeHead(200, { 'content-type': 'text/event-stream' });
      for (let i = 1; i <= 5; i++) { r.write('data: piece ' + i + '\n\n'); await new Promise(y => setTimeout(y, 300)); } ended = Date.now(); r.end(); }); });
    let raw; s.on('connection', c => { links++; raw = c; c.on('error', () => {}); }); s.on('tlsClientError', () => {}); const port = await listen(s), b = await box(cpu, 'tls', roots()), at = `https://a.test:${port}/`;
    const is = (what, got, want) => check({ cpu, name: 'http' }, what, got, want);
    is('the network', await b.do('TESTNET'), '-1 10.0.2.15'); await b.do(': THERE BLOB 100000 + ; BLOB ' + roots().length.toString(16).toUpperCase() + ' ROOTS! VARIABLE DICE2 : NOISY TICKS DICE2 @ 41C64E6D * + 3039 + DUP DICE2 ! -1 ; \' NOISY \'RANDOM !');
    await b.do(': GU GET-UNVERIFIED . DROP WHY TYPE ;'); await b.do(`: SHOW TYPE CR ; ' SHOW ON-LINE ! : GT GET . DROP WHY TYPE ; THERE 100000 REGION`);
    await b.do(`: ASK S" POST" 2SWAP HTTP[ S" application/json" S" content-type" +HEAD S" sk-secret" S" x-api-key" +HEAD BUF2 2000 61 FILL BUF2 2000 ' EVENT-LINES ]HTTP . WHY TYPE ;`.replace("' EVENT", "['] EVENT").replace('BUF2 2000 61 FILL', 'BUF2 2000 BLANK'));
    is('without a date', await b.do(`S" ${at}ask" ASK`), /^0 .*(time|date)/); is('nobody was asked', seen.length, 0);
    const d = dateLine(now); is('the date', await b.do(d + ' HEX'), '');
    links = 0; const n0 = b.got.length; let first = 0; const look = setInterval(() => { if (!first && b.got.slice(n0).includes('data: piece 1')) first = Date.now(); }, 5);
    const stream = /^data: piece 1\n\ndata: piece 2\n\ndata: piece 3\n\ndata: piece 4\n\ndata: piece 5\n\n-1$/, tidy = x => x.replace(/ +\n/g, '\n');
    is('POST, a streamed answer', tidy(await b.do(`S" ${at}ask" ASK`)), stream); clearInterval(look); is('as the server saw it', seen.at(-1), 'POST /ask sk-secret 8192');
    is('the first piece came long before the end', first && ended - first > 900, true);
    is('POST again', tidy(await b.do(`S" ${at}ask" ASK`)), stream); is('over the same connection', links, 1);
    is('a page', await b.do(`S" ${at}page" GT`, 60000), /^30D40( |$)/); is('its bytes', await b.do('THERE 30D40 SUM-OF'), (page.reduce((a, c) => (Math.imul(a, 31) + c) >>> 0, 0)).toString(16).toUpperCase());
    is('cut in the middle', await b.do(`S" ${at}cut" GT`), /^7 the connection broke/);
    await b.do('78 LOSS ! 64 DOUBLES ! 64 MIXED ! 1 LAG !'); is('a page in bad weather', await b.do(`S" ${at}page" GT`, 90000), /^30D40( |$)/); await b.do('0 LOSS ! 0 DOUBLES ! 0 MIXED ! 0 LAG !');
    const h0 = seen.length; await b.do("'RANDOM @ 0 'RANDOM !"); is('no random numbers', await b.do(`S" ${at}page" GT`), /^0 no good random numbers/); await b.do("'RANDOM !"); is('nothing sent then', seen.length, h0);
    // another name: refused. By hand it goes, for one question
    seen.length = 0; const other = `https://b.test:${port}/`;
    is('wrong name', await b.do(`S" ${other}ask" ASK`), /^0 the certificate is for another name/); is('no key for them', seen.length, 0);
    const name = 'the certificate is for another name', refused = RegExp('^0 ' + name), key = async (what, want = refused) => { is('then a key, after ' + what, await b.do(`S" ${other}ask" ASK`), want); };
    is('by hand', await b.do(`S" ${other}page" GU`, 60000), RegExp('^NOT VERIFIED: ' + name + '\\s+30D40( |$)')); is('once', seen.join(), 'GET /page  0');
    await key('that'); is('GET after it', await b.do(`S" ${other}page" GT`), refused); is('that key stayed here', seen.join(), 'GET /page  0');
    // the exception is gone, however that one question ended
    for (const [what, url, want] of [['no address', 'mailto:b.test', /^0 not an address/], ['plain http', home + 'x', /^C( |$)/], ['nobody there', 'https://b.test:1/', /^0 no connection/]]) { is('by hand, ' + what, await b.do(`S" ${url}" GU`), want); await key(what); }
    await b.do('OUR-IP @ 0 OUR-IP !'); is('by hand, no network', await b.do(`S" ${other}page" GU`), /^0 not joined/); await b.do('OUR-IP !'); await key('no network');
    is('by hand, sent to another place', await b.do(`S" ${other}302?/page" GU`), RegExp('^NOT VERIFIED: ' + name + '\\s+0 ' + name)); await key('a redirect');
    const hush = net.createServer(c => c.on('error', () => {})), hushed = await listen(hush); b.q.stdin.write(`S" https://b.test:${hushed}/" GU\r`); await new Promise(y => setTimeout(y, 900)); is('Ctrl-C', /\^C/.test(await b.raw('\x03', /\^C\r\n/, 5000)), true); await new Promise(y => setTimeout(y, 300)); await b.do('HEX'); await key('Ctrl-C'); hush.close();
    const l0 = links; is('lines with the exception on', await b.do(`-1 ANYBODY? ! S" ${other}ask" ASK`), refused); is('also in between', await b.do(`S" GET" S" ${other}page" HTTP[ S" k" S" x-api-key" +HEAD -1 ANYBODY? ! 0 0 ' SHOW ]HTTP . WHY TYPE`), /^0 only for a GET/);
    is('and a body', await b.do(`S" GET" S" ${other}page" HTTP[ -1 ANYBODY? ! S" k" ' SHOW ]HTTP . WHY TYPE`), /^0 only for a GET/); is('refused before it dials', links - l0, 1); await key('that too');
    is('nobody got a key', seen.join(), 'GET /page  0,GET /302?/page  0');
    // TLS by hand between two questions: its keys are not those of the first wire
    const ask = async w => is(w, tidy(await b.do(`S" ${at}ask" ASK`)), stream); seen.length = 0; inClear.length = 0;
    await ask('a key'); is('a plain page', await b.do(`S" ${home}x" GT`), /^C( |$)/); is('by hand to another', await b.do(`S" b.test" ${port.toString(16).toUpperCase()} TLS-OPEN-ANY .`), /-1$/); await ask('the key again'); is('both came', seen.join(), 'POST /ask sk-secret 8192,POST /ask sk-secret 8192');
    // nobody holds us longer than the limit: a ticket now and then, or a byte of a record, in the greeting too
    const slow = async (w, hold, url, want) => { const t = Date.now(); await b.do('5DC GET-LIMIT ! 5DC ASK-LIMIT !'); is(w, await b.do(url, 30000), want); is(w + ', in time', Date.now() - t < 3500, true); await b.do('1D4C0 GET-LIMIT ! 927C0 ASK-LIMIT !'); hold.close(); };
    const drip = (c, every, piece) => { const i = setInterval(() => c.destroyed ? clearInterval(i) : piece(), every); setTimeout(() => { clearInterval(i); c.destroy(); }, 9000); };
    const crumbs = net.createServer(c => { c.on('error', () => {}); const u = net.connect(port, '127.0.0.1'); u.on('error', () => {}); c.on('data', d => u.write(d)); let q = NONE; u.on('data', d => { q = Buffer.concat([q, d]); }); c.on('close', () => u.destroy()); drip(c, 50, () => { if (q.length) { c.write(q.subarray(0, 1)); q = q.subarray(1); } }); }), pC = await listen(crumbs);
    await slow('a greeting in single bytes', crumbs, `S" https://a.test:${pC}/page" GT`, /^0 it takes too long/);
    const tickets = net.createServer(c => { c.on('error', () => {}); c.on('data', server({ ...good, data: (x, a) => drip(c, 100, () => a.send(a.seal(22, hex('0400000100')))) }, x => c.write(x), () => c.end())); }), pK = await listen(tickets); await slow('only tickets', tickets, `S" https://a.test:${pK}/page" GT`, /^0 it takes too long/);
    // more than was announced: that link is not used again, or the rest would be the next answer
    let nth = 0; const good2 = t => 'HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\n' + t, head2 = 'HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nhi';
    const two = tls.createServer(opts, c => { c.on('error', () => {}); c.on('data', () => c.write(nth++ ? good2('FRESH') : head2 + ' '.repeat(4096 - head2.length) + good2('STALE'))); }), p2 = await listen(two);
    is('two bytes', await b.do(`S" https://a.test:${p2}/1" GT`), /^2( |$)/); is('the next answer is not what was left over', await b.do(`S" https://a.test:${p2}/2" GET TYPE`), 'FRESH'); two.close();
    // redirects
    seen.length = inClear.length = 0;
    for (const c of [301, 302, 303, 307, 308]) is('from https to http, ' + c, await b.do(`S" ${at}${c}?${home}x" GT`), /^0 it leads from https to plain http/);
    is('nobody asked there', inClear.join(), ''); is('from https to https', await b.do(`S" ${at}302?https://www.a.test:${port}/page" GT`, 60000), /^30D40( |$)/); is('from http to https', await b.do(`S" ${home}302?${at}page" GT`, 60000), /^30D40( |$)/);
    is('from http over https to http', await b.do(`S" ${home}302?${at}302?${home}x" GT`), /^0 it leads from https/); is('from https to mail', await b.do(`S" ${at}302?mailto:a" GT`), /^0 not an address/);
    seen.length = inClear.length = 0;
    for (const to of [home + 'x', `https://www.a.test:${port}/page`, '/page']) is('a key follows nobody', await b.do(`S" ${at}307?${to}" ASK HTTP-CODE @ .`), /-1 133$/); is('only they had it', [seen.length, seen.every(x => x.startsWith('POST /307?')), inClear.length].join(), '3,true,0');
    // lines of ours over plain http
    is('a key in the clear', await b.do(`S" ${home}x" ASK`), /^0 lines for the head go only over https/); is('not even asked', inClear.join(), '');
    is('and the good one still works', tidy(await b.do(`S" ${at}ask" ASK`)), stream); is('stack', await b.do('.S'), ''); b.kill(); for (const x of [s, clear]) { x.close(); x.closeAllConnections(); }
  },

  // The phone's image, with all its drivers and then all of the network loaded before us: is each name still ours?
  // What servers sent on the small board is played again, with the same random numbers; we must send the same.
  async phone(cpu) {
    if (cpu !== 'arm') return;
    if (!fs.existsSync('build/nc-fake.rd')) throw Error('run phone/build.sh fake first');
    const m = await start('arm', 'record'), rnd = [], sent = [], came = []; let got = NONE;
    const { ask, feed } = m, dial = m.dial.bind(m);
    m.ask = (op, a) => { if (op !== 7) return ask.call(m, op, a); const b = crypto.randomBytes(a[0].readUInt32LE(0)); rnd.push(b); m.answer(b); };
    m.feed = () => { const l = m.line, b = l?.in; feed.call(m); if (b && l.in.length < b.length) came.push(b.subarray(0, b.length - l.in.length)); };
    m.dial = (...a) => { dial(...a); const l = m.line, s = l.send; l.send = b => { sent.push(Buffer.from(b)); return s(b); }; };
    const parts = [];
    for (const chain of [good.chain, [leaf(pair('rsa', 2), interR), interR]]) { check(m, 'recorded', await go(m, { chain }), OPEN); got = Buffer.concat([got, m.got]); parts.push(Buffer.concat(came).length); }
    m.stop(); const d = `${dir}/phone`; fs.mkdirSync(d, { recursive: true });
    const bytes = (name, b) => `CREATE ${name}\n` + Buffer.concat([b, Buffer.alloc(31 - (b.length + 31) % 32)]).toString('hex').toUpperCase().replace(/.{1,64}/g, 'REC, $& ;\n');
    const w = (n, s) => { fs.writeFileSync(`${d}/${n}.fth`, s); return `${d}/${n}.fth`; }, H = n => n.toString(16).toUpperCase();
    const before = 'pcie wifi wpa wlan net'.split(' ').map(n => `forth/${n}.fth`).concat(['gzip', 'url', 'http', 'html'].map(n => `web/${n}.fth`)), ours = ['crypto', 'crypto64', 'random', 'x509'].map(n => `web/${n}.fth`);
    fs.writeFileSync(d + '/roots.bin', roots());
    const files = [...before, ...ours, 'web/tls.fth',
      w('played', `HEX
: REC, HEX, HERE 20 - 1- DUP 1+ SWAP 20 MOVE -1 ALLOT ;
${bytes('REC-RND', Buffer.concat(rnd))}${bytes('REC-IN', Buffer.concat(came))}${bytes('REC-OUT', Buffer.concat(sent))}${bytes('REC-ROOTS', roots())}
VARIABLE RND-AT REC-RND RND-AT !   VARIABLE IN-REC REC-IN IN-REC !   VARIABLE OUT-REC REC-OUT OUT-REC !   VARIABLE WRONG 0 WRONG !   VARIABLE REC-END
: RANDOM ( a u -- ok? ) RND-AT @ ROT ROT DUP RND-AT +! MOVE -1 ;
: TCP-DIAL ( host u port -- ok? ) 2DROP DROP -1 ;
: TCP-SEND ( a u -- ok? ) FOR COUNT OUT-REC @ C@ = 0= IF 1 WRONG +! THEN 1 OUT-REC +! NEXT DROP -1 ;
: TCP-GET ( a u -- n ) REC-END @ IN-REC @ - MIN >R IN-REC @ SWAP R@ MOVE R@ IN-REC +! R> ;
: TCP-HANG-UP ;
`),
      w('play', `HEX
CREATE PLAY-BUF 100 ALLOT   VARIABLE PLAY-SUM 0 PLAY-SUM !
: PLAYED ( end -- ) REC-END !  S" a.test" 1BB TLS-OPEN 0= IF ." REFUSED: " .REASON CR EXIT THEN
  S" hello" TLS-SEND . BEGIN PLAY-BUF 100 TLS-GET DUP 0 > WHILE PLAY-BUF SWAP FOR COUNT PLAY-SUM @ 1F * + PLAY-SUM ! NEXT DROP REPEAT . TLS-CLOSE ;
REC-ROOTS ${H(roots().length)} ROOTS!
`),
      // as a house of its own: at 2B00000, after all that others have there
      w('loadall', `HEX 2A00000 DP ! 0 VP ! NATIVE-ON
${before.map(p => 'INCLUDE ' + p.split('/').pop()).join('\n')}
HEX 2B00000 DP ! VARIABLE SIZE-AT  : SIZE, HERE SIZE-AT @ - U. HERE SIZE-AT ! ;  HERE SIZE-AT !
${ours.map(p => 'INCLUDE ' + p.split('/').pop() + ' SIZE,').join('\n')}
HEX HERE 40000 + DP ! INCLUDE played.fth SIZE-AT @ DP ! INCLUDE tls.fth SIZE, NATIVE-OFF
HEX HERE 60000 + DP ! INCLUDE play.fth
`)];
    // on the way back from played.fth the dictionary goes on below it, which links do not mind
    execFileSync('node', ['tools/ramfat.js', 'build/tls-test/phone/rd', 'build/nc/forth.bin', 'phone/readme.txt', ...files]);
    const { phone, computer, sleep } = require('./phone.js'), p = phone('tls', 'build/tls-test/phone/rd.kernel', 'build/tls-test/phone/rd'), c = computer(p), me = { name: 'phone' };
    let up = true; const stop = () => { if (up) { c.stop(); p.stop(); } up = false; }; process.on('exit', stop);
    const type = async (s, ms = 60000) => { c.heard(); await c.type('." =" ' + s + '\r'); let h = '';
      for (const t = Date.now(); Date.now() - t < ms;) { await sleep(50); h += c.heard(); if (/( ok|\?( line \S+)?)\r?\n/.test(h)) break; } return h.replace(/\r/g, '').split('=').pop().replace(/ ?ok\n$/, '').trim(); };   // = as the computer may see our own typing twice
    await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0); await sleep(4000);
    const s = await type('INCLUDE loadall.fth'); check(me, 'all loads', s, /^([0-9A-F]+ +){4}[0-9A-F]+$/);
    console.log('phone: bytes of crypto, crypto64, random, x509, tls with buffers:', s.split(/ +/).map(x => parseInt(x, 16)).join(' '));
    await type(dateLine(now) + ' HEX');
    let at = 0; for (const end of parts) check(me, 'the same again', await type(`REC-IN ${H(end)} + PLAYED`), '-1 0');
    check(me, 'bytes that differ', await type('WRONG @ . OUT-REC @ REC-OUT - U.'), '0 ' + H(Buffer.concat(sent).length));
    check(me, 'what came', await type('PLAY-SUM @ U.'), H(got.reduce((a, x) => (Math.imul(a, 31) + x) >>> 0, 0)));
    stop();
  },
};
const times = [];
// private key, hello, then records: server's hello, its flight, our Finished, ticket, our data, theirs, their end, our end
const RFC = [
  `49af42ba7f7994852d713ef2784bcbcaa7911de26adc5642cb634540e7ea5005`,
  `010000c00303cb34ecb1e78163ba1c38c6dacb196a6dffa21a8d9912ec18a2ef6283024dece7000006130113031302010000910000000b0009000006736572766572ff010001
    00000a00140012001d0017001800190100010101020103010400230000003300260024001d002099381de560e4bd43d23d8e435a7dbafeb3c06e51c13cae4d5413691e529aaf
    2c002b0003020304000d0020001e040305030603020308040805080604010501060102010402050206020202002d00020101001c00024001`,
  `160303005a020000560303a6af06a4121860dc5e6e60249cd34c95930c8ac5cb1434dac155772ed3e2692800130100002e00330024001d0020c9828876112095fe66762bdbf7
    c672e156d6cc253b833df1dd69b1b04e751f0f002b00020304`,
  `17030302a2d1ff334a56f5bff6594a07cc87b580233f500f45e489e7f33af35edf7869fcf40aa40aa2b8ea73f848a7ca07612ef9f945cb960b4068905123ea78b111b429ba91
    91cd05d2a389280f526134aadc7fc78c4b729df828b5ecf7b13bd9aefb0e57f271585b8ea9bb355c7c79020716cfb9b1183ef3ab20e37d57a6b9d7477609aee6e122a4cf5142
    7325250c7d0e509289444c9b3a648f1d71035d2ed65b0e3cdd0cbae8bf2d0b227812cbb360987255cc744110c453baa4fcd610928d809810e4b7ed1a8fd991f06aa624820479
    7e36a6a73b70a2559c09ead686945ba246ab66e5edd8044b4c6de3fcf2a89441ac66272fd8fb330ef8190579b3684596c960bd596eea520a56a8d650f563aad27409960dca63
    d3e688611ea5e22f4415cf9538d51a200c27034272968a264ed6540c84838d89f72c24461aad6d26f59ecaba9acbbb317b66d902f4f292a36ac1b639c637ce343117b6596222
    45317b49eeda0c6258f100d7d961ffb138647e92ea330faeea6dfa31c7a84dc3bd7e1b7a6c7178af36879018e3f252107f243d243dc7339d5684c8b0378bf30244da8c87c843
    f5e56eb4c5e8280a2b48052cf93b16499a66db7cca71e4599426f7d461e66f99882bd89fc50800becca62d6c74116dbd2972fda1fa80f85df881edbe5a37668936b335583b59
    9186dc5c6918a396fa48a181d6b6fa4f9d62d513afbb992f2b992f67f8afe67f76913fa388cb5630c8ca01e0c65d11c66a1e2ac4c85977b7c7a6999bbf10dc35ae69f5515614
    636c0b9b68c19ed2e31c0b3b66763038ebba42f3b38edc0399f3a9f23faa63978c317fc9fa66a73f60f0504de93b5b845e275592c12335ee340bbc4fddd502784016e4b3be7e
    f04dda49f4b440a30cb5d2af939828fd4ae3794e44f94df5a631ede42c1719bfdabf0253fe5175be898e750edc53370d2b`,
  `170303003575ec4dc238cce60b298044a71e219c56cc77b0517fe9b93c7a4bfc44d87f38f80338ac98fc46deb384bd1caeacab6867d726c40546`,
  `17030300de3a6b8f90414a97d6959c3487680de5134a2b240e6cffac116e95d41d6af8f6b580dcf3d11d63c758db289a015940252f55713e061dc13e078891a38efbcf5753ad
    8ef170ad3c7353d16d9da773b9ca7f2b9fa1b6c0d4a3d03f75e09c30ba1e62972ac46f75f7b981be63439b2999ce13064615139891d5e4c5b406f16e3fc181a77ca475840025
    db2f0a77f81b5ab05b94c01346755f69232c86519d86cbeeac87aac347d143f9605d64f650db4d023e70e952ca49fe5137121c74bc2697687e248746d6df353005f3bce18696
    129c8153556b3b6c6779b37bf15985684f`,
  `1703030043a23f7054b62c94d0affafe8228ba55cbefacea42f914aa66bcab3f2b9819a8a5b46b395bd54a9a20441e2b62974e1f5a6292a2977014bd1e3deae63aeebb216949
    15e4`,
  `17030300432e937e11ef4ac740e538ad36005fc4a46932fc3225d05f82aa1b36e30efaf97d90e6dffc602dcb501a59a8fcc49c4bf2e5f0a21c0047c2abf332540dd032e167c2
    955d`,
  `1703030013b58fd67166ebf599d24720cfbe7efa7a8864a9`,
  `1703030013c9872760655666b74d7ff1153efd6db6d0b0e3`];

(async () => {
  const cpus = args.filter(a => /^(arm|x86)$/.test(a)), which = args.filter(a => groups[a]);
  const list = (which.length ? which : Object.keys(groups)).flatMap(g => (cpus.length ? cpus : ['arm', 'x86']).map(c => [c, g]));
  const worker = async () => {                    // two emulators at a time, or JOBS=n
    for (let next; (next = list.shift());) {
      const [c, g] = next, t = Date.now();
      try { await groups[g](c); } catch (e) { failed++; console.log('FAIL', c, g, e); }
      console.log(c, g, ((Date.now() - t) / 1000).toFixed(1) + ' s');
    }
  };
  await Promise.all(Array.from({ length: Number(process.env.JOBS || 2) }, worker));
  if (times.length) console.log('from hello to the end of the greeting: ' + times.join(', '));
  console.log(`${failed ? 'FAIL' : 'PASS'} tls: ${passed} good, ${failed} bad`);
  process.exit(failed ? 1 : 0);
})();
