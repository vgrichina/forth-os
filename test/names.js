#!/usr/bin/env node
// Words of the phone's system that a file of phone/sys/init.fth defines again: a program opened later
// gets the new one. write.fth had an AT> as gpu.fth has: the camera then wrote its corners to address 0
const fs = require('fs'), path = require('path'); process.chdir(path.join(__dirname, '..'));
const MEANT = ['INKEY'];                       // these are there to replace the older one
const words = f => fs.readFileSync(f, 'latin1').replace(/TEXT\{ [^]*?\}TEXT/g, ' ').replace(/(^|\s)\\( .*)?$/gm, ' ').replace(/(^|\s)\( [^)]*\)/g, ' ').replace(/\b[S.]" [^"]*"/g, ' ').split(/\s+/);
const makes = f => { const w = words(f); return new Set(w.filter((_, i) => /^(:|VARIABLE|CONSTANT|CREATE|BUFFER|CODE|OBJECT)$/.test(w[i - 1]))); };
const file = n => ['disk/sys/', 'phone/sys/', 'forth/', 'demos/', 'phone/wifi/', 'phone/bt/', 'disk/games/', 'doom/', 'quake/'].map(d => d + path.basename(n)).find(fs.existsSync);
const boot = fs.readFileSync('phone/build.sh', 'utf8').match(/cross\.js[^]*?show\.fth/)[0].match(/\w+\.fth/g).map(n => 'forth/' + n).filter(fs.existsSync);
const init = words('phone/sys/init.fth').filter(w => /^sys\//.test(w)).map(file);
const older = new Map(boot.flatMap(f => [...makes(f)].map(n => [n, f])));
const again = new Map(init.flatMap(f => [...makes(f)].filter(n => older.has(n) && !MEANT.includes(n)).map(n => [n, f])));
let failed = 0;
const LATER = ['forth/matmul.fth', 'forth/nn.fth', 'disk/guide.fth'];  // will be loaded by programs, or run on every machine
for (const f of [...['phone', 'phone/new', 'phone/games', 'demos'].flatMap(d => fs.readdirSync(d).filter(f => /fth$/.test(f)).map(f => d + '/' + f)), ...LATER.filter(fs.existsSync)]) {
  const own = new Set(), bad = new Set();      // the file and what it includes, in order
  const go = f => { const w = words(f), mine = makes(f);
    w.forEach((n, i) => { const g = /^INCLUDED?$/.test(w[i - 1]) && file(n); if (g) return go(g);
      if (again.has(n) && !own.has(n) && !mine.has(n)) bad.add(`${f}: ${n} of ${older.get(n)} is now that of ${again.get(n)}`); }); mine.forEach(n => own.add(n)); };
  go(f); failed |= bad.size > 0; console.log(bad.size ? 'FAIL' : 'ok  ', 'names', f, [...bad].join('; '));
}
// The browser's files are loaded one after another, in this order, and many a short name is made twice: then those after
// it get the newer one. Which one is meant has to be said here. grid.fth had a G-LEFT, too, as letters.fth: no letter
// could be painted on the phone any more
const MEANT_OF = `formpost NOTE text, formpost TODAY page, formpost PLAIN html, formpost BY-ITSELF page, scripts OLDEST jsinside, view KIND-OF layout, domgl MORE view, gltiles BOXED? change, gltiles X0 tiles, gltiles X1 tiles, gltiles Y0 tiles, gltiles Y1 tiles, gltiles OPEN? domgl, gltiles ENTRY domgl, text KEEP html, change MARGIN layout, text PLAIN html, css LETTER? html, canvas64 V-ON paint64, canvas2d G-H letters, domcanvas MORE view, rules ROOM? css, rules FOR-ALL css, rules LOOSE css, rules NAME-AT html,
  rules CELLS> html, rules W! css, rules KEPT html, layout ROOM? css, layout W! css, layout CELLS> html, layout LETTER? html,
  layout HOW html, grid ITEM? layout, grid MEASURE layout, grid MARGIN layout, grid MOVED layout, grid ITEMS layout, places CELLS> html,
  places KIND-OF layout, places MARGIN layout, places MOVED layout, places BOXES layout, places W! css, places WIDEST layout,
  places ROOM? css, places M-DEPTH layout, places APART layout, places SETTLE layout, get NOTE text, get PLAIN html, get CELLS> html, get BOXES layout, get CHUNKS places, get KIND-OF layout, paint G-H letters,
  change CELLS> html, change NAME-AT html, change LETTER? html, change PATIENCE rules, change FITS rules, change BOXES layout, change CHUNKS places, change KIND-OF layout,
  pictures NOTE text, pictures PLAIN html, view LETTER paint, view NOTE text, view KEEP html, tiles SCALE view, tiles MORE view,
  tiles RING view, canvas ROW-AT view, canvas R-H view, session WITH-TLS page, session BY-ITSELF page, random WIPE crypto, tls SIGNED? x509,
  jpeg SURE png, jpeg OPENED png, jpeg ROW-Y png, gif SURE png, gif ZEROS jpeg, gif OPENED png, gif ROW-Y png, vp8 SURE png, vp8 ZEROS jpeg,
  webp ZEROS jpeg, webp SURE png, webp SPARE png, webp G-NEXT gif, webp OPENED png, webp ROW-Y png, svg ZEROS jpeg, svg LETTER? html,
  svg NAME-AT html, pictures SPARE png,
  dom NOTE text, dom PLAIN html, dom SPARE png, dom IN-TURN view, dom SEEN-H view, domnet HOLDS? dom, domnet NEW-LINE dom, domnet HEAD http, domcanvas BOXED? change, domgl NEEDS domcanvas,
  domout NOTE text, domout PLAIN html, domout SPARE png, domout IN-TURN view, domout TOUCHED dom, domapi TOUCHED dom, domout OUTSIDE dom, domout BREATH dom, domout TELL dom,
  domout #WAITS dom, domout ANSWERED dom, ownnet LAST-PART url, pageinside READY jsinside, pageinside OPENED jsinside, pageinside 2SWAP jsheap,
  boxview MORE view, boxview WIDEST layout, boxview WINDOW-H domout`.split(/,\s+/).map(s => s.split(' ')).concat([['webp', 'H,', 'vp8']]);
{ const api = new Set(fs.readFileSync('forth/inside.fth', 'latin1').match(/\nSHOWN ([^;]*);/)[1].split(/\s+/).filter(Boolean)),
    GL = new Set(["glsl64", "glslpre", "glsl", "glsla4", "glslgpu", "webgl"]), made = new Map(), bad = [], list = fs.readFileSync('phone/sys/browse.fth', 'latin1').match(/S" [^"]* (?=")/g).slice(0, 2).flatMap(s => s.split(/\s+/).slice(2));
  for (const n of list) { if (n === "glalone") { for (const [w, by] of made) if (GL.has(by[by.length - 1]) && !/^(GLSL-|UNIFORM-AT$|WG-)/.test(w)) { const b = by.filter(x => !GL.has(x)); if (b.length) made.set(w, b); else made.delete(w); } }   // GLSL-ALONE hides them
    const f = ['web/', 'phone/web/', 'phone/wifi/', 'forth/'].map(d => d + n + '.fth').find(fs.existsSync); if (!f) continue; const mine = makes(f);
    for (const w of new Set(words(f))) { const by = made.get(w) || [], js = /^js/; if (js.test(by[by.length - 1]) && /^(js|dom)/.test(n) || GL.has(n) && GL.has(by[by.length - 1])) continue;   // the engine means its own words, the DOM those of the engine
      if (by.length && !mine.has(w) && /^(?=.*[A-F])[0-9A-F]{1,3}$/.test(w)) bad.push(`${n}: ${w} is a word of ${by.join(", ")}, not a number`);   // as C0, CE, D2 were
      if (by.length && !mine.has(w) && api.has(w)) bad.push(`${n}: ${w} of ${by.join(', ')}, not of forth/inside.fth`);   // tls.fth had a PORT, domcanvas.fth a >BOX: no page box
      if (by.length > 1 && !mine.has(w) && !MEANT_OF.some(m => m[0] === n && m[1] === w && m[2] === by[by.length - 1])) bad.push(`${n}: ${w} of ${by.join(', ')}`); }
    for (const w of mine) made.set(w, [...made.get(w) || [], n]); }
  { const kw = new Set(words("web/jslex.fth").filter((_, i, w) => w[i - 1] === "KEYWORD:")); for (const [w, by] of made) if (kw.has(w) && by.some(b => !/^js/.test(b)) && list.slice(list.indexOf("jslex")).some(n => !/^js/.test(n) && fs.existsSync(`web/${n}.fth`) && words(`web/${n}.fth`).includes(w))) bad.push(`${w}: a keyword of jslex hides that of ${by.join(", ")}`); }
  failed |= bad.length > 0; console.log(bad.length ? 'FAIL' : 'ok  ', 'names of the browser', bad.join('; ')); }
process.exit(failed);
