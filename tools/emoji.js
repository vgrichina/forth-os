// emoji.js: build/emoji.bin, the pictures of common emoji for web/letters.fth, from Noto Emoji (Apache License 2.0,
// github.com/googlefonts/noto-emoji). Fetched once into build/emoji/, so that they need not be in git.
//   "EMOJ", count (2 bytes), size of a side, 0; then for each: its code, where it starts (4 bytes each), sorted by code;
//   then the pixels, row by row, R G B A with the colors already times A, in runs as runs() makes them.
const fs = require('fs'), zlib = require('zlib'), S = 32, AT = 'https://raw.githubusercontent.com/googlefonts/noto-emoji/3f09871afd5de7289104b2feb6192f5c196af32a/2D/png/32/';
const CODES = `1F602 2764 1F923 1F44D 1F62D 1F64F 1F618 1F970 1F60D 1F60A 1F389 1F601 1F495 1F97A 1F605 1F525 263A 1F926 2665 1F937
 1F644 1F606 1F917 1F609 1F382 1F914 1F44F 1F642 1F633 1F973 1F60E 1F44C 1F49C 1F614 1F4AA 2728 1F496 1F440 1F60B 1F60F 1F622 1F449
 1F497 1F629 1F4AF 1F339 1F49E 1F388 1F499 1F603 1F621 1F490 1F61C 1F648 1F91E 1F604 1F924 1F64C 1F92A 2763 1F600 1F48B 1F480 1F447
 1F494 1F60C 1F493 1F929 1F643 1F62C 1F631 1F634 1F92D 1F610 1F31E 1F612 1F607 1F338 1F608 1F3B6 270C 1F38A 1F975 1F61E 1F49A 2600
 1F5A4 1F4B0 1F61A 1F451 1F381 1F4A5 1F64B 2639 1F611 1F974 1F448 1F4A9 2705 1F44B 1F92E 1F624 1F922 1F31F 2757 1F625 1F308 1F49B
 1F61D 1F62B 1F632 1F92F 1F483 1F44A 1F92C 1F615 26A1 2615 1F340 1F4A6 2B50 1F98B 1F928 1F33A 1F639 1F918 1F337 1F49D 1F4A4 1F91D
 1F430 1F613 1F498 1F37B 1F61F 1F623 1F9D0 1F620 1F920 1F63B 1F319 1F61B 1F919 1F64A 1F636 1F62E 1F971 1F637 1F912 1F916 1F47B 1F921
 1F44E 1F446 270B 1F91A 270A 1F450 1F9E1 1F90D 1F4AB 1F4A2 1F4AC 1F4AD
 274C 26A0 27A1 2B05 2B06 2B07 2714 2716 2753 2795 1F534 1F7E2 1F535 1F7E1 1F50D 1F4CC 1F4CE 1F517 1F512 1F513 1F511 1F514 2699 1F6AB
 1F4F7 1F4F1 1F4BB 1F4DE 1F4E7 2709 1F4DD 1F4C5 1F4CA 1F4C8 1F4C1 1F5D1 1F4DA 1F4A1 23F0 23F3 1F6D2 1F3E0 1F680 2708 1F697 1F30D
 1F3B5 1F3AE 1F3C6 26BD 1F3AF 1F4E2 1F6A8 1F381 1F384 1F383 1F436 1F431 1F43C 1F98A 1F41D 1F355 1F354 1F37A 1F377 1F370 1F34E 1F951
 2601 1F327 2744 26C4 1F30A 1F4A7 1F334 1F335 1F332 1F341`.trim().split(/\s+/);

function png(b) { // RGBA of an 8-bit RGBA PNG, not interlaced: Noto's are so
  if (b.readUInt32BE(16) !== S || b.readUInt32BE(20) !== S || b[24] !== 8 || b[25] !== 6 || b[28]) throw 'not a 32 x 32 RGBA PNG';
  const idat = []; for (let p = 8; p < b.length; p += b.readUInt32BE(p) + 12) if (b.toString('latin1', p + 4, p + 8) === 'IDAT') idat.push(b.subarray(p + 8, p + 8 + b.readUInt32BE(p)));
  const raw = zlib.inflateSync(Buffer.concat(idat)), out = Buffer.alloc(S * S * 4), w = S * 4;
  for (let y = 0; y < S; y++) { const f = raw[y * (w + 1)];
    for (let x = 0; x < w; x++) { const r = raw[y * (w + 1) + 1 + x], a = x >= 4 ? out[y * w + x - 4] : 0, u = y ? out[(y - 1) * w + x] : 0, c = x >= 4 && y ? out[(y - 1) * w + x - 4] : 0;
      const p = a + u - c, pa = Math.abs(p - a), pb = Math.abs(p - u), pc = Math.abs(p - c);
      out[y * w + x] = r + [0, a, u, (a + u) >> 1, pa <= pb && pa <= pc ? a : pb <= pc ? u : c][f]; } }
  return out; }
function runs(p) { // premultiplied; runs: n below 80 and n+1 pixels as they are, or n and n-7F times the next pixel
  const px = []; for (let i = 0; i < S * S; i++) { const a = p[i * 4 + 3], m = v => a ? Math.round(v * a / 255) : 0; px.push([m(p[i * 4]), m(p[i * 4 + 1]), m(p[i * 4 + 2]), a]); }
  const same = (i, j) => j < px.length && px[i].join() === px[j].join(), out = [];
  for (let i = 0; i < px.length;) { let n = 1; while (n < 128 && same(i, i + n)) n++;
    if (n > 1) { out.push(0x7F + n, ...px[i]); i += n; continue; }
    while (n < 128 && i + n < px.length && !same(i + n, i + n + 1)) n++; out.push(n - 1, ...px.slice(i, i + n).flat()); i += n; }
  return Buffer.from(out); }
module.exports = { runs };
if (require.main === module) (async () => {
  fs.mkdirSync('build/emoji', { recursive: true });
  const codes = [...new Set(CODES.map(c => parseInt(c, 16)))].sort((a, b) => a - b), parts = [];
  for (const c of codes) { const f = `build/emoji/${c.toString(16)}.png`;
    if (!fs.existsSync(f)) { const r = await fetch(AT + `emoji_u${c.toString(16).padStart(4, '0')}.png`); if (!r.ok) throw `${c.toString(16)}: ${r.status}`; fs.writeFileSync(f, Buffer.from(await r.arrayBuffer())); }
    parts.push(runs(png(fs.readFileSync(f)))); }
  const head = Buffer.alloc(8 + codes.length * 8); head.write('EMOJ'); head.writeUInt16LE(codes.length, 4); head[6] = S;
  let at = head.length; codes.forEach((c, i) => { head.writeUInt32LE(c, 8 + i * 8); head.writeUInt32LE(at, 12 + i * 8); at += parts[i].length; });
  fs.writeFileSync('build/emoji.bin', Buffer.concat([head, ...parts])); console.log(`build/emoji.bin: ${codes.length} emoji, ${at} bytes`); })().catch(e => { console.error(e); process.exit(1); });
