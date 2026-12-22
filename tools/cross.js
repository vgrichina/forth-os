#!/usr/bin/env node
// Cross-compile core.fth and append the boot files as text:
//   cross.js forth.img core.fth boot.fth ...
// An argument that begins with \ is itself a line of that text.
// Supports only what core.fth uses. Everything compiled here is either an
// opcode number, the offset of a word, or inline data.
const fs = require('fs');
const path = require('path');
const [outFile, coreFile, ...bootFiles] = process.argv.slice(2);

const img = Buffer.alloc(0x100000);
const xts = new Map();          // name -> opcode or offset
let here = 64, latest = 0;      // the first 64 bytes are the header

const put = (a, n) => img.writeUInt32LE(n >>> 0, a);
const comma = n => { put(here, n); here += 4; };
const align = () => { here = (here + 3) & ~3; };

function entry(name, xt) {
  align();
  const at = here;
  comma(latest); comma(0);
  here += img.writeUInt8(name.length, here) - here;
  here += img.write(name, here, 'latin1');
  align();
  xt = xt ?? here;
  put(at + 4, xt);
  latest = at;
  xts.set(name, xt);
}

const tokens = [];
for (const line of fs.readFileSync(coreFile, 'latin1').split('\n')) {
  const words = line.split(/\s+/).filter(Boolean);
  for (let i = 0; i < words.length; i++) {
    const naming = i > 0 && words[i - 1] === ':';   // ": \" defines a word
    if (words[i] === '\\' && !naming) break;
    if (words[i] === '(' && !naming) { while (words[i] !== ')') i++; continue; }
    tokens.push(words[i]);
  }
}

let pos = 0;
const next = () => {
  if (pos >= tokens.length) throw Error('unexpected end of ' + coreFile);
  return tokens[pos++];
};
const ref = name => {
  if (!xts.has(name)) throw Error('undefined word: ' + name);
  return xts.get(name);
};
const literal = n => { comma(ref('LIT')); comma(n); };

const ctl = [];                 // control-flow stack of offsets
const forward = op => { comma(ref(op)); ctl.push(here); comma(0); };
const back = op => { comma(ref(op)); comma(ctl.pop()); };
const resolve = () => put(ctl.pop(), here);
const swap = () => ctl.push(...ctl.splice(-2).reverse());
const control = {
  IF() { forward('0BRANCH'); },
  ELSE() { forward('BRANCH'); swap(); resolve(); },
  THEN() { resolve(); },
  BEGIN() { ctl.push(here); },
  UNTIL() { back('0BRANCH'); },
  AGAIN() { back('BRANCH'); },
  WHILE() { forward('0BRANCH'); swap(); },
  REPEAT() { back('BRANCH'); resolve(); },
  "[']"() { literal(ref(next())); },
};
const isNumber = t => /^-?\d+$/.test(t);

function definition() {
  const name = next();
  entry(name);
  for (let t; (t = next()) !== ';';) {
    if (Object.hasOwn(control, t)) control[t]();
    else if (xts.has(t)) comma(ref(t));
    else if (isNumber(t)) literal(Number(t));
    else throw Error(`undefined word: ${t} in ${name}`);
  }
  if (ctl.length) throw Error('unbalanced control flow in ' + name);
  comma(ref('EXIT'));
}

while (pos < tokens.length) {
  const t = next();
  if (t === 'OPCODES') {
    for (let n = 0, name; (name = next()) !== 'END-OPCODES'; n++) entry(name, n);
  } else if (t === ':') definition();
  else if (t === 'IMMEDIATE') img[latest + 8] |= 128;
  else if (isNumber(t) && next() === 'CONSTANT') {
    entry(next()); literal(Number(t)); comma(ref('EXIT'));
  } else throw Error('unexpected at top level: ' + t);
}

// Boot text, then core.fth just for reading. Both appear as files in a
// read-only directory made of real FAT entries, whose "cluster" is the
// image offset with the top bit set. ROM is the entry of that directory.
const files = [...bootFiles, coreFile].map(f => {
  if (f[0] === '\\') { here += img.write(f + '\n', here, 'latin1'); return; }   // a line of text
  const at = here, text = fs.readFileSync(f);
  if (text.length > 0x10000) throw Error(f + ' is over 64 KB');
  here += text.copy(img, here);
  return { f, at, size: text.length, time: fs.statSync(f).mtime };
}).filter(Boolean);
const coreText = files[files.length - 1];
align();

function fatEntry(name, attr, cluster, size, time) {
  const [base, ext = ''] = name === '..' ? [name] : name.split('.');
  if (base.length > 8 || ext.length > 3) throw Error('not an 8.3 name: ' + name);
  img.write(base.padEnd(8) + ext.padEnd(3), here, 'latin1');
  img[here + 11] = attr;
  img.writeUInt16LE(cluster >>> 16, here + 20);
  img.writeUInt16LE(time.getHours() << 11 | time.getMinutes() << 5, here + 22);
  img.writeUInt16LE(time.getFullYear() - 1980 << 9 | time.getMonth() + 1 << 5 | time.getDate(), here + 24);
  img.writeUInt16LE(cluster & 0xFFFF, here + 26);
  put(here + 28, size);
  here += 32;
}
const inRom = at => (at | 0x80000000) >>> 0;
const rom = here;
fatEntry('ROM', 0x11, inRom(rom + 32), 0, coreText.time);
fatEntry('..', 0x10, 0, 0, coreText.time);
for (const { f, at, size, time } of files)
  fatEntry(path.basename(f).toUpperCase(), 1, inRom(at), size, time);
here += 32;                     // a zero entry ends the directory
entry('ROM'); literal(rom); comma(ref('EXIT'));

img.write('FRTH', 0);
put(4, ref('BOOT'));
put(8, here);
put(12, latest);
put(40, 10);                    // BASE
put(44, ref('HANG'));           // 'ERR
put(48, files[0].at);
put(52, coreText.at - files[0].at);
fs.writeFileSync(outFile, img.subarray(0, here));
