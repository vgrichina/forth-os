#!/usr/bin/env node
// Words of the phone's system that a file of phone/sys/init.fth defines again: a program opened later
// gets the new one. write.fth had an AT> as gpu.fth has: the camera then wrote its corners to address 0
const fs = require('fs'), path = require('path'); process.chdir(path.join(__dirname, '..'));
const MEANT = ['INKEY'];                       // these are there to replace the older one
const words = f => fs.readFileSync(f, 'latin1').replace(/(^|\s)\\( .*)?$/gm, ' ').replace(/(^|\s)\( [^)]*\)/g, ' ').replace(/\b[S.]" [^"]*"/g, ' ').split(/\s+/);
const makes = f => { const w = words(f); return new Set(w.filter((_, i) => /^(:|VARIABLE|CONSTANT|CREATE|BUFFER|CODE|OBJECT)$/.test(w[i - 1]))); };
const file = n => ['disk/sys/', 'phone/sys/', 'forth/', 'demos/', 'phone/wifi/', 'phone/bt/', 'disk/games/', 'doom/', 'quake/'].map(d => d + path.basename(n)).find(fs.existsSync);
const boot = fs.readFileSync('phone/build.sh', 'utf8').match(/cross\.js[^]*?show\.fth/)[0].match(/\w+\.fth/g).map(n => 'forth/' + n).filter(fs.existsSync);
const init = words('phone/sys/init.fth').filter(w => /^sys\//.test(w)).map(file);
const older = new Map(boot.flatMap(f => [...makes(f)].map(n => [n, f])));
const again = new Map(init.flatMap(f => [...makes(f)].filter(n => older.has(n) && !MEANT.includes(n)).map(n => [n, f])));
let failed = 0;
const LATER = ['forth/matmul.fth', 'forth/nn.fth'];  // will be loaded by programs
for (const f of [...['phone', 'phone/new', 'phone/games', 'demos'].flatMap(d => fs.readdirSync(d).filter(f => /fth$/.test(f)).map(f => d + '/' + f)), ...LATER.filter(fs.existsSync)]) {
  const own = new Set(), bad = new Set();      // the file and what it includes, in order
  const go = f => { const w = words(f), mine = makes(f);
    w.forEach((n, i) => { const g = /^INCLUDED?$/.test(w[i - 1]) && file(n); if (g) return go(g);
      if (again.has(n) && !own.has(n) && !mine.has(n)) bad.add(`${f}: ${n} of ${older.get(n)} is now that of ${again.get(n)}`); }); mine.forEach(n => own.add(n)); };
  go(f); failed |= bad.size > 0; console.log(bad.size ? 'FAIL' : 'ok  ', 'names', f, [...bad].join('; '));
}
process.exit(failed);
