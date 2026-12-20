#!/usr/bin/env node
// How English words sound, for forth/say.fth: misaki's dictionaries, packed into build/say/words.bin
//   words.js        fetches them once (Apache 2.0); build/say/words.txt is their licence and goes with them
// The file: "WRDS", how many words, how many blocks, then where each block of 64 words starts, then the words
// in the order of their letters. A word: a byte with how many letters it shares with the word before * 16 + how
// many more there are, those, then its sounds, one letter each, the last one + 80 hex. The sounds are those of
// say.fth. A block's first word shares nothing. Words that say.fth makes itself from a shorter one and an ending
// are left out
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const DIR = path.join(__dirname, '../build/say'), FROM = 'https://raw.githubusercontent.com/hexgrad/misaki/fba1236595f2d2bf21d414ba6e57d25256afada3/';
const FILES = [['misaki/data/us_gold.json', 'dc414872a49a28ae6c141463d502fd945f3b2fde040484fdc47d00cc4612686f'],
  ['misaki/data/us_silver.json', 'de8f67be911bb6c659187b4a65fd966b6a30e56350e0f790d763210b053ac475'], ['LICENSE', 'c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4']];
const SOUNDS = { A: '1', I: '3', W: '5', O: '7', Y: '9', i: 'E', 'ɪ': 'i', 'ɛ': 'e', 'æ': 'a', 'ɑ': 'o', 'ɔ': 'c', 'ʊ': 'V', u: 'U', 'ʌ': 'u', 'ə': '@', 'ᵊ': '@', 'ᵻ': 'I', 'ɜ': 'R', 'ɹ': 'r', j: 'y',
  'ʧ': 'C', 'ʤ': 'J', 'ŋ': 'N', 'θ': 'T', 'ð': 'D', 'ʃ': 'S', 'ʒ': 'Z', 'ɾ': 'x', 'ʔ': 't', 'ɡ': 'g', 'ˈ': "'", 'ˌ': '`' };
const letters = p => [...p].map(c => SOUNDS[c] || (/[bdfhklmnpstvwz]/.test(c) ? c : (() => { throw Error('no sound ' + c + ' in ' + p); })())).join('').replace(/Rr/g, 'R');
// Not in misaki's, or weaker in a sentence
const OURS = { the: 'D@', a: '@', to: 't@', wifi: "w'3f`3", wlan: "d'ubly`Ul`an", readme: "r'Edm`E", bluetooth: "bl'Ut`UT", online: "`onl'3n", offline: "`cfl'3n", reboot: "rEb'Ut", email: "'Em`1l", filename: "f'3ln`1m", touchscreen: "t'uCskr`En" };
// What say.fth does with an ending; has: a word's sounds, if it is in the file
function ending(w, has) {
  const stem = n => w.slice(0, -n), s = p => p && p + (/[szSZCJ]$/.test(p) ? 'Iz' : /[ptkfT]$/.test(p) ? 's' : 'z'), d = p => p && p + (/[td]$/.test(p) ? 'Id' : /[pkfTsSC]$/.test(p) ? 't' : 'd'), g = p => p && p + 'iN';
  const twice = n => { const t = stem(n); return t.length > 2 && t.at(-1) === t.at(-2) ? has(t.slice(0, -1)) : undefined; };
  if (w.endsWith("'s")) return s(has(stem(2)));
  if (w.endsWith('s')) return s(has(stem(1))) || (w.endsWith('es') ? s(has(stem(2))) : undefined);
  if (w.endsWith('ed')) return d(has(stem(1)) || has(stem(2)) || twice(2));
  if (w.endsWith('ing')) return g(has(stem(3)) || has(stem(3) + 'e') || twice(3));
  if (w.endsWith('ly')) { const p = has(stem(2)); return p && p + (p.endsWith('l') ? 'E' : 'lE'); }
}
function pack(gold, silver) {
  const all = new Map(), pick = v => typeof v === 'string' ? v : v && (v.DEFAULT || Object.values(v).find(x => x));
  for (const d of [silver, gold]) for (const small of [false, true]) for (const k in d) if (/^[A-Za-z][A-Za-z']{0,14}$/.test(k) && /^[a-z]/.test(k) === small && pick(d[k])) all.set(k.toLowerCase(), letters(pick(d[k])));
  for (const k in OURS) all.set(k, OURS[k]);
  for (const c of 'bcdefghjklmnopqrstuvwxyz') all.delete(c);                     // say.fth spells
  const keep = new Map(), has = w => keep.get(w);                                // short ones first: they are the stems
  for (const w of [...all.keys()].sort((a, b) => a.length - b.length)) if (ending(w, has) !== all.get(w)) keep.set(w, all.get(w));
  const words = [...keep.keys()].sort(), blocks = [], out = []; let at = 0, last = '';
  words.forEach((w, i) => {
    if (i % 64 === 0) { blocks.push(at); last = ''; }
    let n = 0; while (n < 15 && n < last.length && w[n] === last[n]) n++; last = w;
    const p = Buffer.from(keep.get(w), 'latin1'); p[p.length - 1] |= 128;
    const b = Buffer.concat([Buffer.from([n << 4 | w.length - n]), Buffer.from(w.slice(n)), p]); out.push(b); at += b.length; });
  const head = Buffer.alloc(12 + 4 * blocks.length); head.write('WRDS'); head.writeUInt32LE(words.length, 4); head.writeUInt32LE(blocks.length, 8);
  blocks.forEach((b, i) => head.writeUInt32LE(b + head.length, 12 + 4 * i));
  return { file: Buffer.concat([head, ...out, Buffer.alloc(1)]), all, keep };
}
async function main() {
  fs.mkdirSync(DIR, { recursive: true }); const got = [];
  for (const [f, sum] of FILES) {
    const at = path.join(DIR, path.basename(f)), ok = b => crypto.createHash('sha256').update(b).digest('hex') === sum;
    let b = fs.existsSync(at) ? fs.readFileSync(at) : Buffer.alloc(0);
    if (!ok(b)) { b = Buffer.from(await (await fetch(FROM + f)).arrayBuffer()); if (!ok(b)) throw Error('not the file we know: ' + f); fs.writeFileSync(at, b); }
    got.push(b);
  }
  const { file, all, keep } = pack(JSON.parse(got[0]), JSON.parse(got[1]));
  fs.writeFileSync(DIR + '/words.bin', file);
  fs.writeFileSync(DIR + '/words.txt', `words.bin was made from the American English dictionaries of misaki,\nhttps://github.com/hexgrad/misaki, by hexgrad. We changed them: other signs for the\nsounds, one way to say each word, some words of ours, and those that follow from\nothers left out. Their licence:\n\n${got[2]}`);
  console.log(`build/say/words.bin: ${file.length} bytes, ${keep.size} words, and ${all.size - keep.size} more with an ending`);
}
module.exports = { pack, ending, letters, SOUNDS, OURS, DIR };
if (require.main === module) main().catch(e => { console.error(e.message); process.exit(1); });
