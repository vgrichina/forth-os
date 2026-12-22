#!/usr/bin/env node
// The root certificates that web/x509.fth trusts, as one compact file:
//   roots.js out.bin            the small selection below
//   roots.js out.bin all        all that Node has (Mozilla's list)
//   roots.js out.bin a.pem ...  those in the files. Careful: each of them becomes a root that we trust. Who has
//                               its key can be any server for us; nobody looks whether it is a root, or whose
//   roots.js -list              names, kinds of key and sizes
// Only the name, the key and the limits of each: for a root nothing else is ever looked at. All
// numbers highest byte first: 2 length of what follows | 4 good until, minutes since 2000 |
// 1 kind of key: 1 RSA, 2 P-256, 3 P-384 | 1 how many CAs may come below it, FF any number |
// 1 + n name in DER | 1 + n exponent, or 0 | the rest: modulus, or point 04 x y.
// Mozilla's extra limits (no certificates of some roots made after a certain day) are not in Node.
const fs = require('fs'), tls = require('tls'), { X509Certificate } = require('crypto');

// Seen at api.anthropic.com, Google, Cloudflare, GitHub, Wikipedia, Amazon, example.com; and the largest others
const SMALL = ['GTS Root R1', 'GTS Root R4', 'ISRG Root X1', 'ISRG Root X2', 'USERTrust ECC Certification Authority',
  'USERTrust RSA Certification Authority', 'Sectigo Public Server Authentication Root E46', 'Sectigo Public Server Authentication Root R46',
  'DigiCert Global Root G2', 'DigiCert Global Root G3', 'Amazon Root CA 1', 'Amazon Root CA 3',
  'Starfield Services Root Certificate Authority - G2', 'SSL.com TLS ECC Root CA 2022', 'SSL.com TLS RSA Root CA 2022'];

// DER: the pieces inside of one
function items(b) {
  const out = [];
  for (let i = 0; i < b.length;) {
    let n = b[i + 1], h = 2;
    if (n > 127) { h += n & 127; n = b.readUIntBE(i + 2, n & 127); }
    out.push({ kind: b[i], whole: b.subarray(i, i + h + n), body: b.subarray(i + h, i + h + n) });
    i += h + n;
  }
  return out;
}
const unsigned = b => b[0] ? b : b.subarray(1);
const v8 = b => Buffer.concat([Buffer.from([b.length]), b]);
const CURVES = { '2a8648ce3d030107': 2, '2b81040022': 3 };

function root(pem) {
  const x = new X509Certificate(pem), name = (x.subject.match(/^CN=(.*)$/m) || x.subject.match(/^OU=(.*)$/m) || [, x.subject])[1];
  const tbs = items(items(items(x.raw)[0].body)[0].body), at = tbs[0].kind === 0xA0 ? 1 : 0;
  const subject = tbs[at + 4].whole, [alg, key] = items(tbs[at + 5].body), [oid, curve] = items(alg.body);
  const bits = key.body.subarray(1);
  let kind, exponent = Buffer.alloc(0), body = bits, path = 255;
  if (oid.body.toString('hex') === '2a864886f70d010101') {
    const [n, e] = items(items(bits)[0].body);
    kind = 1; body = unsigned(n.body); exponent = unsigned(e.body);
    if (body.length < 256 || body.length > 512) return { name, skip: 'RSA ' + body.length * 8 };
  } else kind = CURVES[curve && curve.body.toString('hex')];
  if (!kind) return { name, skip: 'another kind of key' };
  const exts = tbs.slice(at + 6).find(t => t.kind === 0xA3);
  for (const e of exts ? items(items(exts.body)[0].body) : []) {
    const p = items(e.body);
    if (p[0].body.toString('hex') !== '551d13') continue;
    const n = items(items(p.at(-1).body)[0].body).find(q => q.kind === 2);
    if (n) path = n.body[0];
  }
  const head = Buffer.alloc(6);
  head.writeUInt32BE(Math.floor((Date.parse(x.validTo) - Date.UTC(2000)) / 60000));
  head[4] = kind; head[5] = path;
  const rest = Buffer.concat([head, v8(subject), v8(exponent), body]), length = Buffer.alloc(2);
  length.writeUInt16BE(rest.length);
  return { name, kind, until: x.validTo, data: Buffer.concat([length, rest]) };
}
const split = text => text.match(/-----BEGIN CERTIFICATE-----[^-]+-----END CERTIFICATE-----/g) || [];
const pack = pems => Buffer.concat(pems.map(root).filter(r => r.data).map(r => r.data));
module.exports = { pack, root, items };
if (require.main !== module) return;

const [out, ...what] = process.argv.slice(2);
if (!out) { console.error('roots.js out.bin [all | a.pem ...], or -list'); process.exit(1); }
const all = tls.rootCertificates.map(root);
if (out === '-list') {
  for (const r of all) console.log([r.name, r.skip || ['', 'RSA', 'P-256', 'P-384'][r.kind], r.until || '', r.data ? r.data.length : '-'].join(' | '));
} else {
  const chosen = !what.length ? SMALL.map(n => all.find(r => r.name === n && r.data) || console.error('not in Node: ' + n)).filter(Boolean)
    : what[0] === 'all' ? all.filter(r => r.data) : what.flatMap(f => split(fs.readFileSync(f, 'latin1'))).map(root).filter(r => r.data);
  fs.writeFileSync(out, Buffer.concat(chosen.map(r => r.data)));
  console.log(`${out}: ${chosen.length} roots, ${fs.statSync(out).size} bytes`);
}
