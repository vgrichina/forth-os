#!/usr/bin/env node
// Wrap a kernel image for the Nexus 5X bootloader, then read it back:
//   bootimg.js kernel boot.img [ramdisk [Image.gz-dtb]]
// Layout as in Google's own images: Android boot image v0, whose kernel is
// gzip data followed by one device tree for each board revision. The
// bootloader picks one by the id properties, adds memory and the command line
// to it and passes it to the kernel. These trees have only what it looks at;
// give a stock Image.gz-dtb to use the trees from there instead.
const fs = require('fs');
const zlib = require('zlib');
const crypto = require('crypto');
const [kernelFile, outFile, ramdiskFile, stockFile] = process.argv.slice(2);
const PAGE = 4096;

const be = (...ns) => { const b = Buffer.alloc(4 * ns.length); ns.forEach((n, i) => b.writeUInt32BE(n, 4 * i)); return b; };
const pad = (b, n) => Buffer.concat([b, Buffer.alloc(-b.length & n - 1)]);

// --- device trees: a node is { property: Buffer or string, child: {...} } ---
function dtb(root) {
  let names = '';
  const offsets = {};
  const node = (name, n) => Buffer.concat([be(1), pad(Buffer.from(name + '\0'), 4),
    ...Object.entries(n).map(([key, v]) => {
      if (typeof v === 'object' && !Buffer.isBuffer(v)) return node(key, v);
      const data = Buffer.isBuffer(v) ? v : Buffer.from(v + '\0');
      if (!(key in offsets)) { offsets[key] = names.length; names += key + '\0'; }
      return Buffer.concat([be(3, data.length, offsets[key]), pad(data, 4)]);
    }), be(2)]);
  const tree = Buffer.concat([node('', root), be(9)]);
  const strings = pad(Buffer.from(names), 4);
  const at = 40 + 16;                            // header, then no reserved memory
  return Buffer.concat([be(0xD00DFEED, at + tree.length + strings.length, at, at + tree.length,
    40, 17, 16, 0, strings.length, tree.length), Buffer.alloc(16), tree, strings]);
}
const revisions = { 'rev-0': 0x364, 'rev-a': 0x464, 'rev-b': 0x664, 'rev-1.0': 0xA64, 'rev-1.01': 0xB64, 'rev-1.1': 0xD64 };
const trees = Object.entries(revisions).map(([rev, id]) => dtb({
  '#address-cells': be(2), '#size-cells': be(2),
  model: 'LGE MSM8992 BULLHEAD ' + rev, compatible: 'qcom,msm8992',
  'qcom,msm-id': be(251, 0, 252, 0), 'qcom,pmic-id': be(0x10009, 0x1000A, 0, 0),
  'qcom,board-id': be(id, 0),
  chosen: {}, memory: { '#address-cells': be(2), '#size-cells': be(2), device_type: 'memory', reg: be(0, 0, 0, 0) },
}));

// The end of the gzip data that starts b, and what is in it
function gunzip(b) {
  if (b.readUInt32BE(0) >>> 8 !== 0x1F8B08 || b[3]) throw Error('not plain gzip');
  const { buffer, engine } = zlib.inflateRawSync(b.subarray(10), { info: true });
  return { data: buffer, end: 10 + engine.bytesWritten + 8 };
}

const image = fs.readFileSync(kernelFile);
const stock = stockFile && fs.readFileSync(stockFile);
const kernel = Buffer.concat([zlib.gzipSync(image), ...stock ? [stock.subarray(gunzip(stock).end)] : trees]);
// Stock images always have one. This bootloader puts it at 2A00000, whatever the header says
const ramdisk = ramdiskFile ? fs.readFileSync(ramdiskFile) : Buffer.from('none\n');

// --- the boot image: header, kernel, ramdisk, each padded to a page ---
const BASE = 0;                                  // as in Google's BoardConfig.mk
const header = Buffer.alloc(PAGE);
header.write('ANDROID!');
[kernel.length, BASE + 0x80000, ramdisk.length, BASE + 0x2000000, 0, BASE + 0xF00000, BASE + 0x1E00000, PAGE]
  .forEach((n, i) => header.writeUInt32LE(n, 8 + 4 * i));
header.write('forth', 48);
const le = n => { const b = Buffer.alloc(4); b.writeUInt32LE(n); return b; };
const sha = crypto.createHash('sha1');
for (const part of [kernel, ramdisk, Buffer.alloc(0)]) sha.update(part).update(le(part.length));
sha.digest().copy(header, 576);
fs.writeFileSync(outFile, Buffer.concat([header, pad(kernel, PAGE), pad(ramdisk, PAGE)]));

// --- read it back the way the bootloader does ---
const b = fs.readFileSync(outFile);
const u = at => b.readUInt32LE(at);
const check = (ok, what) => { if (!ok) throw Error('bad boot image: ' + what); };
check(b.toString('latin1', 0, 8) === 'ANDROID!' && u(36) === PAGE && u(40) === 0, 'header');
const k = b.subarray(PAGE, PAGE + u(8));
const r = PAGE * (1 + Math.ceil(u(8) / PAGE));
check(b.subarray(r, r + u(16)).equals(ramdisk), 'ramdisk');
check(0x2A00000 + u(16) < 0x3400000, 'ramdisk size');   // there the screen memory starts
const { data, end } = gunzip(k);
check(data.equals(image), 'kernel data');
check(data.readUInt32LE(56) === 0x644D5241 && data.readUInt32LE(8) === 0x80000, 'arm64 header');
// The kernel must not reach the device tree at 1E00000
check(0x80000 + data.readUInt32LE(16) < u(32), 'kernel size');
const found = [];
let p = end;
for (; p < k.length; p += k.readUInt32BE(p + 4)) {
  check(k.readUInt32BE(p) === 0xD00DFEED, 'device tree');
  const strings = p + k.readUInt32BE(p + 12), root = {};
  for (let q = p + k.readUInt32BE(p + 8) + 8; k.readUInt32BE(q) === 3;) {
    const size = k.readUInt32BE(q + 4), name = strings + k.readUInt32BE(q + 8);
    root[k.toString('latin1', name, k.indexOf(0, name))] = k.subarray(q + 12, q + 12 + size);
    q += 12 + (size + 3 & ~3);
  }
  check(root['qcom,msm-id'].readUInt32BE(0) === 251 && root['qcom,pmic-id'].length === 16, 'ids');
  found.push(root['qcom,board-id'].readUInt32BE(0).toString(16));
}
check(p === k.length, 'end of the device trees');
console.log(`${outFile}: ${b.length} bytes, kernel ${data.length} at ${u(12).toString(16)},`
  + ` device trees for boards ${found.join(' ')} at ${u(32).toString(16)}`);
