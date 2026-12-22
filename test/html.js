#!/usr/bin/env node
// The browser's parser and text mode on both emulators, see BROWSER.md. Run ./build.sh first.
//   html.js [x86|arm|all] [tree|text|damage|shown|speed]   without: all, two emulators at a time
//   html.js one x86|arm file.html ..            the trees of pages
// build/web has what we compare with; it is fetched once and never goes into git:
//   parse5 from npm, without its scripts, and the tests of html5lib, which now live in Web Platform Tests.
require('./ends');
const { spawn, execFileSync } = require('child_process'), fs = require('fs');
process.chdir(__dirname + '/..');
const WEB = 'build/web', DAT = WEB + '/dat/';
const WPT = 'https://api.github.com/repos/web-platform-tests/wpt/contents/html/syntax/parsing/resources';

async function fetched() {
  fs.mkdirSync(DAT, { recursive: true });
  if (!fs.existsSync(WEB + '/node_modules/parse5')) {
    fs.writeFileSync(WEB + '/package.json', '{"private":true}');
    execFileSync('npm', ['install', '--ignore-scripts', '--no-audit', '--no-fund', 'parse5@8.1.1'], { cwd: WEB, stdio: 'ignore' });
  }
  if (!fs.readdirSync(DAT).length) {
    const list = (await (await fetch(WPT)).json()).filter(f => f.name.endsWith('.dat'));
    await Promise.all(list.map(async f => fs.writeFileSync(DAT + f.name, Buffer.from(await (await fetch(f.download_url)).arrayBuffer()))));
  }
  return await import(process.cwd() + '/' + WEB + '/node_modules/parse5/dist/index.js');
}

// --- the machines: the system up to the commander, our files, and data in memory ---
const own = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
const CPU = {
  x86: { files: 'x86 lang text pc console guard room stitch86 stitch ide', data: 0x4000000,
    qemu: ['qemu-system-i386', '-m', '256'] },
  arm: { files: 'arm64 lang virt console trap stitch64 stitch', data: 0x4C000000,
    qemu: ['qemu-system-aarch64', '-M', 'virt', '-m', '512', ...own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53']] } };
// Two emulators at a time at most, and none is left when we end
const running = new Set(), waiting = [];
let free = 2;
const turn = () => free ? (free--, Promise.resolve()) : new Promise(go => waiting.push(go));
const next = () => waiting.length ? waiting.shift()() : free++;
process.on('exit', () => { for (const q of running) q.kill('SIGKILL'); });
for (const s of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(s, () => process.exit(1));
process.on('uncaughtException', e => { console.log(e.stack); process.exit(1); });
// Runs the words in text, which end with BYE; data: what DATA points to
async function run(cpu, id, files, text, data, screen = false, time = 150000) {
  const c = CPU[cpu], dir = `${WEB}/${cpu}-${id}`;
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(dir + '/test.fth', `HEX ${c.data.toString(16)} PHYS CONSTANT DATA\n${text}\n`);
  fs.writeFileSync(dir + '/data', data);
  fs.writeFileSync(dir + '/vars.fth', '0 VP !\n');
  fs.writeFileSync(dir + '/quiet.fth', !screen ? ': SCREEN DROP ;\n' : cpu === 'arm' ? 'HEX 118000 CONSTANT VGA : CRTC 2DROP ;\n' : '');            // the PC's screen is slow in the emulator
  execFileSync('node', ['tools/cross.js', dir + '/forth.img',
    ...['core', 'boot', ...c.files.split(' ')].flatMap(f => f === 'console' ? [dir + '/quiet.fth', ...screen && cpu === 'arm' ? ['forth/text.fth'] : [], 'forth/console.fth'] : `forth/${f}.fth`), dir + '/vars.fth', ...files, dir + '/test.fth', 'forth/start.fth']);
  const loader = `loader,file=${dir}/data,addr=${c.data},force-raw=on`;
  if (cpu === 'arm') {
    const vm = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(vm);
    fs.writeFileSync(dir + '/forth.img', Buffer.concat([vm, fs.readFileSync(dir + '/forth.img')]));
  }
  const boot = cpu === 'arm' ? ['-kernel', dir + '/forth.img'] : ['-kernel', 'build/bootvm', '-initrd', dir + '/forth.img'];
  await turn();
  return new Promise(done => {
    const q = spawn(c.qemu[0], [...c.qemu.slice(1), ...boot, '-device', loader, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'],
      { timeout: time });
    running.add(q); q.on('error', e => got.push(Buffer.from(String(e))));
    const got = []; let quiet = setTimeout(() => q.kill(), 30000);
    let tail = ''; const at = {};                                       // when a word in capitals came
    q.stdout.on('data', d => { got.push(d); tail = (tail + d).slice(-400); for (const w of tail.match(/\b[A-Z]{5,}(?=\r\n)/g) || []) at[w] ||= Date.now(); clearTimeout(quiet); quiet = setTimeout(() => q.kill(), 30000); if (/CPU fault|overflow/.test(d)) setTimeout(() => q.kill(), 3000); });
    q.stderr.on('data', d => got.push(d));
    q.on('close', () => { clearTimeout(quiet); running.delete(q); next(); const s = Buffer.concat(got).toString().replace(/\r/g, ''); fs.writeFileSync(dir + '/out', s); done(Object.assign(new String(s), { at: at })); });
  });
}
const packed = list => Buffer.concat([...list.flatMap(s => {     // length, text, and then what must not be read
  const b = Buffer.isBuffer(s) ? s : Buffer.from(s), n = Buffer.alloc(4); n.writeUInt32LE(b.length);
  return [n, b, Buffer.from('><"\'').subarray(0, 4 - b.length % 4 & 3)]; }), Buffer.alloc(4, 255)]);

// --- trees ---
const tests = () => fs.readdirSync(DAT).sort().flatMap(file => {
  const parts = ('\n' + fs.readFileSync(DAT + file, 'utf8')).split('\n#data\n').slice(1);
  return parts.map((p, i) => {
    const [, data, rest] = p.match(/^([^]*?)\n?#errors\n([^]*)$/), doc = rest.match(/(?:^|\n)#document\n([^]*)$/)[1].replace(/\n\n#[^]*$/, '').replace(/\n+$/, '');
    return { file, i, data, want: doc, fragment: /(^|\n)#document-fragment\n/.test(rest), script: /(^|\n)#script-on/.test(rest) };
  });
});
const NL = /\n(?=\| )/;
// Attributes in the order of the alphabet; names of svg and math in small letters, as we leave them
function tidy(tree) {
  const out = []; let attrs = [];
  for (const l of ('\n' + tree).split(NL).map(l => l.replace(/^\n/, '')).filter(Boolean)) {
    if (/^\| +[^\s<"][^"]*="/.test(l) || /^\| +\S+="/.test(l) && !/^\| +["<]/.test(l)) {
      attrs.push(l.replace(/^(\| +)([^=]+)=/, (_, a, b) => a + b.toLowerCase().replace(/^(xlink|xml|xmlns) /, '$1:') + '=')); continue; }
    out.push(...attrs.sort()); attrs = [];
    out.push(l.replace(/^(\| +<(?:svg|math) )([^>]*)/, (_, a, b) => a + b.toLowerCase()));
  }
  return [...out, ...attrs.sort()].join('\n');
}
const flat = tree => tidy(tree).split(NL).filter(l => !/^\| +content$/.test(l));     // templates: see below
function dump(p5, html) {
  const lines = [];
  const walk = (n, d) => {
    const pad = '| ' + '  '.repeat(d), c = n.nodeName;
    if (c === '#text') lines.push(`${pad}"${n.value}"`);
    else if (c === '#comment') lines.push(`${pad}<!-- ${n.data} -->`);
    else if (c === '#documentType') lines.push(`${pad}<!DOCTYPE ${n.name}${n.publicId || n.systemId ? ` "${n.publicId}" "${n.systemId}"` : ''}>`);
    else {
      const ns = { 'http://www.w3.org/2000/svg': 'svg ', 'http://www.w3.org/1998/Math/MathML': 'math ' }[n.namespaceURI] || '';
      lines.push(`${pad}<${ns}${n.tagName}>`);
      for (const a of n.attrs) lines.push(`${pad}  ${a.prefix ? a.prefix + ':' : ''}${a.name}="${a.value}"`);
      for (const k of (n.content || n).childNodes) walk(k, d + 1);
    }
  };
  for (const n of p5.parse(html, { scriptingEnabled: false }).childNodes) walk(n, 0);
  return lines.join('\n');
}
const SAY = `SP@ VARIABLE WAS WAS !
NATIVE-ON
: CASE   ( a u -- ) PARSE .TREE ;
: CASES  DATA BEGIN DUP @ 1+ WHILE ." #CASE" CR  DUP 4 + OVER @ ['] CASE CATCH IF 2DROP ." THROWN" CR THEN
  DUP @ 7 + -4 AND + REPEAT DROP ;
NATIVE-OFF CASES ." #END " SP@ WAS @ = . CR BYE`;
const cases = s => s.split(/(?:^|\n)#CASE(?=\n)/).slice(1).map(c => c.replace(/\n#END .*[^]*$/, '').replace(/^\n/, '').replace(/\n$/, ''));
// Templates keep their content in a tree of its own; we have it as their children. So the line "content" goes, and one step in
function template(tree) {
  const lines = tree.split(NL), out = [], at = [];
  for (const l of lines) {
    const d = l.match(/^\| */)[0].length;
    while (at.length && d <= at[at.length - 1]) at.pop();
    if (/^\| +content$/.test(l)) { at.push(d); continue; }
    out.push('| ' + l.slice(2 + 2 * at.length));
  }
  return out.join('\n');
}
const left = { 'processing-instructions.dat': 'new <?name?> nodes, here comments', 'scripted_adoption01.dat': 'scripts', 'scripted_ark.dat': 'scripts',
  'scripted_foster01.dat': 'scripts', 'scripted_webkit01.dat': 'scripts' };
let failed = 0;
const check = (ok, ...what) => { console.log(ok ? 'ok  ' : 'FAIL', 'html', ...what); failed |= !ok; return ok; };

async function tree(cpu, p5) {
  const all = tests(), todo = all.filter(t => !t.fragment && !t.script && !left[t.file]);
  const pages = fs.existsSync(WEB + '/pages') ? fs.readdirSync(WEB + '/pages').map(f => ({ file: f, data: fs.readFileSync(`${WEB}/pages/${f}`, 'utf8') })) : [];
  const s = await run(cpu, 'tree', ['web/html.fth'], SAY, packed([...todo, ...pages].map(t => t.data)));
  const got = cases(s), per = {}, bad = []; let theirs = 0, same = 0;
  todo.forEach((t, i) => {
    const ours = tidy(got[i] || ''), p = (per[t.file] ||= [0, 0]); p[1]++;
    if (ours === tidy(template(t.want))) p[0]++; else bad.push(got[i] && `--- ${t.file} ${t.i}\n${t.data}\n--- wanted\n${tidy(template(t.want))}\n--- ours\n${ours}`);
    const r = tidy(dump(p5, t.data)); if (r === ours) same++;  if (r === tidy(template(t.want))) theirs++;
  });
  fs.writeFileSync(`${WEB}/${cpu}-tree/bad`, bad.filter(Boolean).join('\n\n') + '\n');
  const sum = Object.values(per).reduce((a, p) => [a[0] + p[0], a[1] + p[1]], [0, 0]);
  if (cpu === 'arm' || process.argv.length > 2) console.log(Object.entries(per).map(([f, p]) => `${f.replace('.dat', '')} ${p[0]}/${p[1]}`).join(', '));
  console.log(`${cpu}: html5lib-tests ${sum[0]} of ${sum[1]}; parse5 itself passes ${theirs}; same tree as parse5 ${same}. Left out: ${all.length - todo.length} of ${all.length} (fragments, scripts, <?name?>)`);
  check(/#END -1/.test(s) && !/THROWN|fault/.test(s), cpu, 'every case read, stack empty') || console.log(s.slice(-300));
  check(sum[0] / sum[1] > .96, cpu, 'tests of html5lib');
  pages.forEach((t, i) => { const want = tidy(dump(p5, t.data)), ours = tidy(got[todo.length + i] || '');
    if (!check(want === ours, cpu, 'page', t.file, 'as parse5')) { const a = want.split('\n'), b = ours.split('\n'), k = a.findIndex((l, j) => l !== b[j]); console.log(k, a.slice(k - 2, k + 3), b.slice(k - 2, k + 3)); } });
}

// --- damaged pages: no fault, no end of time, nothing written outside, and mostly the tree of parse5 ---
let seed = +(process.env.SEED || Date.now() % 1e6);
const random = n => { seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t ^= t + Math.imul(t ^ t >>> 7, 61 | t); return ((t ^ t >>> 14) >>> 0) % n; };
const pick = a => a[random(a.length)];
const BITS = ('a b i p div span table tr td th tbody caption colgroup col ul ol li dl dd dt h1 h2 form input button select option optgroup '
  + 'svg math mi desc foreignObject title template script style textarea pre br hr img nobr font object marquee ruby rb rt rp rtc body html head '
  + 'frameset frame noscript plaintext iframe x-y address').split(' ');
const OTHER = ['x', ' ', '\n', '&amp;', '&', '&#', '&#x41', '<', '>', '</', '<!', '<!--', '-->', '--!>', '"', "'", '=', '/', '<![CDATA[', ']]>', '<a href="x', '<b class=q>', '<font color=1>',
  '<!doctype html>', '\u00e9', '\u20ac', 'word', '<input type=hidden>', '<svg/>', '<p/>'];
function broken(all) { // parse5 still has the old rules for <select>, so it is left out where we compare
  const tags = all ? BITS : BITS.filter(t => t !== 'select');
  let s = random(3) ? '<!doctype html>' : '';
  for (let n = 1 + random(40); n; n--) s += random(4) === 0 ? pick(OTHER) : `<${random(3) ? '' : '/'}${pick(tags)}>`;
  return s;
}
function bytes() {                                   // a page with holes, doubled parts and any byte
  const b = Buffer.from(broken(1) + broken(1));
  for (let n = random(12); n; n--) b[random(b.length)] = random(256);
  return b.subarray(0, 1 + random(b.length));
}
async function damage(cpu, p5) {
  const a = Array.from({ length: 2000 }, () => broken()), b = Array.from({ length: 2000 }, bytes);
  const deep = ['<div>', '<b>', '<a><p>', '<table><td>', '<svg>', '<ul><li>', '<template>', '<b><table>', '<font size=1><p></font>', '</p>', '<select><option>', '<i a=1><i b=2></p>'].map(t => t.repeat(4000));
  // WALLS: the same with hardly any room; what is behind it must stay
  const s = await run(cpu, 'damage', ['web/html.fth'], SAY.replace('CASES ." #END', `CASES
NATIVE-ON VARIABLE BAD
: SMALL  1000 FOR A5 WEB-END R@ 1- + C! NEXT  DATA BEGIN DUP @ 1+ WHILE
  WEB-END OVER @ 3FF AND 600 + - WEB> !  DUP 4 + OVER @ ['] PARSE CATCH IF 2DROP THEN
  TREE-END WEB-END U< #NODES @ 0 > AND 0= IF 1 BAD +! THEN
  DUP @ 7 + -4 AND + REPEAT DROP  WEB-END 1000 FOR COUNT A5 = 0= IF 1 BAD +! THEN NEXT DROP ;
NATIVE-OFF SMALL ." #END" BAD @ . ." #END`).replace(': CASE   ( a u -- ) PARSE .TREE ;', ': CASE   ( a u -- ) DUP >R PARSE R> 1000 < IF .TREE ELSE #NODES @ . CR THEN ;'), packed([...a, ...b, ...deep]));
  const got = cases(s), bad = [];
  let same = 0; a.forEach((t, i) => { const w = tidy(dump(p5, t)), o = tidy(got[i] || ''); if (w === o) same++; else bad.push(`--- damage.dat ${i}\n${t}\n--- wanted\n${w}\n--- ours\n${o}`); });
  fs.writeFileSync(`${WEB}/${cpu}-damage/bad`, bad.join('\n\n') + '\n');
  console.log(`${cpu}: damaged pages, same tree as parse5 ${same} of ${a.length}; deep ones have nodes: ${got.slice(-deep.length).map(x => x.trim()).join(' ')}`);
  check(got.length === a.length + b.length + deep.length && /#END0 #END -1/.test(s) && !/THROWN|fault/.test(s), cpu, 'damaged pages: no fault, nothing outside, stack empty') || console.log(s.slice(-300));
}

// --- a page of 500 KB like those of an encyclopedia: how long, how much memory ---
function large() {
  let s = '<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8"><title>A large page</title><style>' + 'p.x { margin: 0 }\n'.repeat(500) + '</style></head>\n<body>\n';
  for (let i = 0; s.length < 5e5; i++) {
    s += `<h2 id="part${i}"><span class="headline">Part ${i}</span></h2>\n<p>The <b>word</b> is what a <a href="/wiki/Stack_${i}" title="Stack" class="mw-redirect">stack</a> machine runs; `
      + `see <i>threaded code</i>&nbsp;&mdash; or <a href="#part${i >> 1}">above</a>.<sup class="ref"><a href="#n${i}">[${i}]</a></sup> ` + 'It goes on with plain words for some time. '.repeat(6) + '</p>\n<ul>\n'
      + '<li><a href="one.htm">One</a> thing</li>\n'.repeat(5) + '</ul>\n<table class="info">\n' + '<tr><td align="left">cell</td><td>1234</td><td><a href="x">link</a></td></tr>\n'.repeat(6) + '</table>\n';
  }
  return s + '</body></html>\n';
}
async function speed(cpu) {
  const page = large(), many = cpu === 'arm' ? 20 : 4;
  const s = await run(cpu, 'speed', ['web/html.fth'], `VARIABLE #FOUND : FOUND DROP 1 #FOUND +! ;
DATA 4 + DATA @ PARSE ." NODES " DECIMAL #NODES @ DUP . ." BYTES " DUP 12 * . ." PEAK " 40 * . CR HEX
: MANY ${many.toString(16)} FOR DATA 4 + DATA @ PARSE NEXT ; : FIND ${(many * 10).toString(16)} FOR S" table.info a" SELECT ['] FOUND FOR-EACH NEXT ;
." START" CR MANY ." PARSED" CR FIND ." CHOSEN" CR DECIMAL #FOUND @ ${many * 10} / . BYE`, packed([page]));
  const ms = (a, b, n) => ((s.at[b] - s.at[a]) / n).toFixed(1);
  console.log(`${cpu}: ${page.length} bytes: ${s.match(/NODES.*/)[0]}; ${ms('START', 'PARSED', many)} ms to parse, ${ms('PARSED', 'CHOSEN', many * 10)} ms for a SELECT`);
  check(/\nCHOSEN\n/.test(s) && s.at.CHOSEN > s.at.PARSED && s.at.PARSED > s.at.START, cpu, 'large page') || console.log(s.slice(-300));
}

// --- text mode: pages from a disk in memory, at the prompt and on the screen ---
const PAGES = {
  'a.htm': `<!DOCTYPE html><title>First &amp; only</title><h1>A page</h1>
<p>Some <b>bold</b> words and a <a href="b.htm#low">link to
the other</a>, caf&eacute; &mdash; and${' a long line that has to be broken somewhere'.repeat(3)}.
<ul><li>one<li>two<ul><li>inner</ul><li><p>three</ul><ol start=9><li>nine<li>ten</ol>
<table><tr><th>Name<th>Size<tr><td>long name<td>1<tr><td>x<td>22</table>
<pre>  a  b
\tc</pre><p>A <img src="dir/cat.gif"> and <img alt="a dog" src=d.gif><img alt="" src=e.gif>.<hr>
<form><input value=text><input type=checkbox checked><input type=hidden value=no><select><option>red<option selected>blue</select></form>
<script>no()</script><a href="sub/c.htm">down</a> <a href="nix.htm">gone</a> <a href="mailto:x@y">mail</a>`,
  'b.htm': '<title>Second</title><p>Top' + '<p>filling'.repeat(60) + '<h2 id=low>Low</h2><p>end <a href="a.htm">home</a>',
  'c.htm': '<base href="/b.htm"><p>in a directory <a href="#low">low in b</a> <a href="/web/a.htm">up</a>',
  'd.txt': 'plain <b>text</b> &amp; so\n  on\n',
};
const WANT = `
A page

Some bold words and a [1]link to the other, caf\u00e9 - and a long line that has to be
broken somewhere a long line that has to be broken somewhere a long line that
has to be broken somewhere.

  * one
  * two
      * inner
  * three

  9. nine
 10. ten

Name       Size
long name  1
x          22

  a  b
        c

A [cat.gif] and [a dog].

${'\u2500'.repeat(80)}
[text][x][blue]
[2]down [3]gone [4]mail`.slice(1);
function disk() {                                     // FAT16 of 8 MB: 4 sectors a cluster, 4200 clusters
  const per = 4, fats = 20, root = 32, start = 1 + fats + root, total = start + 4200 * per, img = Buffer.alloc(total * 512), fat = Buffer.alloc(fats * 512);
  img[0] = 0xEB; img[1] = 0x3C; img[2] = 0x90; img.write('FORTH-OS', 3); img.writeUInt16LE(512, 11); img[13] = per; img.writeUInt16LE(1, 14); img[16] = 1;
  img.writeUInt16LE(root * 16, 17); img.writeUInt16LE(total, 19); img[21] = 0xF8; img.writeUInt16LE(fats, 22); img[510] = 0x55; img[511] = 0xAA;
  fat.writeUInt16LE(0xFFF8, 0); fat.writeUInt16LE(0xFFFF, 2);
  let free = 2;
  const store = data => { const n = Math.max(1, Math.ceil(data.length / 512 / per)), at = free;
    data.copy(img, (start + (at - 2) * per) * 512);
    for (let i = 0; i < n; i++) fat.writeUInt16LE(i === n - 1 ? 0xFFFF : at + i + 1, (at + i) * 2);
    free += n; return at; };
  const entry = (name, cluster, size, kind) => { const e = Buffer.alloc(32), [a, b = ''] = name.toUpperCase().split('.');
    e.write((name[0] === '.' ? name : a).padEnd(8) + (name[0] === '.' ? '' : b).padEnd(3)); e[11] = kind; e.writeUInt16LE(cluster, 26); e.writeUInt32LE(size, 28); return e; };
  const file = name => { const d = Buffer.from(PAGES[name]); return entry(name, store(d), d.length, 0x20); };
  const sub = store(file('c.htm')), web = store(Buffer.concat([file('a.htm'), file('b.htm'), file('d.txt'), entry('sub', sub, 0, 0x10)]));
  Buffer.concat([entry('web', web, 0, 0x10), file('b.htm')]).copy(img, (1 + fats) * 512);
  fat.copy(img, 512); return img;
}
function shell(cpu, id) {                             // what text mode needs, with the disk in memory
  const dir = WEB + '/' + cpu + '-' + id; fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(dir + '/memdisk.fth', `HEX ${CPU[cpu].data.toString(16)} PHYS CONSTANT DISK
: SECTOR SWAP 9 LSHIFT DISK + SWAP 200 MOVE ; : 2SWAP ROT >R ROT R> ;   : BYTES> MOVE ;\n: NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;\n${cpu === 'arm' ? ': NOTE-READ 2DROP DROP ;\n' : ''}`);
  fs.writeFileSync(dir + '/fat.fth', fs.readFileSync('forth/fat.fth', 'latin1').replace(/\\ --- a system saved[^]*/, 'MOUNT\n'), 'latin1');
  return [...cpu === 'x86' ? ['forth/source.fth'] : [], dir + '/memdisk.fth', dir + '/fat.fth', 'web/url.fth', 'web/html.fth', 'web/text.fth'];
}
async function text(cpu) {
  // SEE: the screen as text. KEYS gives the keys of a string to the browser, a q at the end leaves
  const s = await run(cpu, 'text', shell(cpu, 'text'), `SP@ VARIABLE WAS WAS !
: SEE  CR ." #SCREEN" CR 0 ECHO ! DRAW-PAGE 1 ECHO ! 19 FOR VGA 19 R@ - A0 * + 50 FOR COUNT FROM-PC ['] SERIAL UTF, 1+ NEXT DROP A SERIAL NEXT ." #" CR ;
: KEYS  ( a u -- ) FOR COUNT BY-KEY DROP NEXT DROP SEE ;
." #A" CR S" /web/a.htm" OPEN-PAGE .PAGE ." #" CR
." #B" CR 1 VISIT TARGET-LINE @ DUP TOP-LINE @ = . 0 > . PAGE-ADDRESS TYPE CR ." #" CR
." #BACK" CR BACK-PAGE PAGE-ADDRESS TYPE CR 2 VISIT PAGE-ADDRESS TYPE CR 1 VISIT PAGE-ADDRESS TYPE CR BACK-PAGE BACK-PAGE ." #" CR
." #GONE" CR 3 VISIT PAGE-ADDRESS TYPE CR 4 VISIT #LINKS @ . ." #" CR
." #TXT" CR S" web/d.txt" OPEN-PAGE .PAGE BACK-PAGE ." #" CR
CREATE SOME 9 C, 9 C, 8 C, 6E C, 6E C, 70 C,
SOME 1 KEYS  SOME 2 KEYS
CREATE SOME2 D C, CF C, 9 C, D C,  CREATE SOME3 8 C, C7 C,
S" /web/a.htm" OPEN-PAGE SOME 1 KEYS SOME2 1 KEYS SOME2 1+ 3 KEYS SOME3 2 KEYS
VARIABLE ROOM-USED   CREATE AT-ROOM 8 ALLOT  CREATE GONE-TO 100 ALLOT  VARIABLE GONE#  \\ as http.fth has them, with a redirect
: PAGE-URL GONE-TO GONE# @ ; : PAGE-URL! DUP GONE# ! GONE-TO SWAP BYTES> ; : REGION AT-ROOM 4 + ! AT-ROOM ! ;
: MIME S" text/html" ; VARIABLE FAILS : WHY FAILS @ IF S" no answer" ELSE 0 0 THEN ;
: GET 2DUP TYPE CR 2DROP FAILS @ IF 0 0 EXIT THEN S" http://x.org/new/i.html" PAGE-URL!
  S" <p>from afar <a href=../up?q=1>up</a>" AT-ROOM @ SWAP DUP >R BYTES> AT-ROOM @ R> ;
USE-HTTP ." #NET" CR S" x.org/old" OPEN-PAGE .PAGE PAGE-ADDRESS TYPE CR 1 FAILS ! 1 VISIT PAGE-ADDRESS TYPE CR ." #" CR
DECIMAL ." #END " SP@ WAS @ = . CR BYE`, disk(), true);
  const part = n => ('\n' + s).split('\n#' + n + '\n').slice(1).concat('')[0].split('\n#')[0], a = part('A').replace(/ +$/gm, '').trimEnd();
  if (!check(a === WANT, cpu, 'text mode: a page')) console.log(a);
  check(/^-1 -1 http:\/\/disk\/web\/b.htm#low$/m.test(part('B')), cpu, 'text mode: a link to a place in a file') || console.log(part('B'));
  check(part('BACK') === 'http://disk/web/a.htm\nhttp://disk/web/sub/c.htm\nhttp://disk/b.htm#low', cpu, 'text mode: back, directories, <base>') || console.log(part('BACK'));
  check(/http:\/\/disk\/web\/a.htm/.test(part('GONE')) && /not a page/.test(part('GONE')), cpu, 'text mode: what cannot be opened') || console.log(part('GONE'));
  check(part('TXT').trimEnd() === 'plain <b>text</b> &amp; so\n  on', cpu, 'text mode: plain text') || console.log(part('TXT'));
  check(part('NET').replace(/ +$/gm, '') === 'https://x.org/old\nfrom afar [1]up\nhttp://x.org/new/i.html\nhttp://x.org/up?q=1\nno answer\nhttp://x.org/new/i.html', cpu, 'text mode: pages from GET') || console.log(part('NET'));
  const screens = s.split('\n#SCREEN\n').slice(1).map(x => x.split('\n#')[0].split('\n'));
  const ends = screens.map(l => (l[24] || '').trim().replace(/ +/g, ' '));
  check(screens.length === 6 && /b.htm#low/.test(ends[0]) && /^http:\/\/disk\/web\/b.htm#low/.test(ends[2]) && /Second/.test(ends[3]) && /First & only/.test(ends[4]) && /^http:\/\/disk\/web\/a.htm 19%/.test(ends[5]), cpu, 'text mode: keys') || console.log(screens.map(l => l.join('\n')).join('\n=====\n'), ends);
  check(/#END -1/.test(s), cpu, 'text mode: stack empty') || console.log(s.slice(-400));
}
// damaged pages put into lines, and what their links lead to; then the time for a large one
async function shown(cpu) {
  const d = disk(), page = large(), many = cpu === 'arm' ? 20 : 2;
  const deep = ['<ul><li>', '<table><td>', '<blockquote>', '<a href=x>', '<pre>', '<ol><li>x', '<h1>', '<table><tr><td>a<td>b'].map(t => t.repeat(4000));
  const list = [...Array.from({ length: 1500 }, () => broken()), ...Array.from({ length: 1500 }, bytes), ...deep];
  const s = await run(cpu, 'shown', shell(cpu, 'shown'), `SP@ VARIABLE WAS WAS !
DATA ${d.length.toString(16)} + CONSTANT PAGE1   PAGE1 DUP @ 7 + -4 AND + CONSTANT CASES1   VARIABLE BAD  VARIABLE FULLS  VARIABLE #SHOWN
: ONE  PARSE FIND-BASE RENDER-PAGE ;
: LEADS  #LINKS @ 200 MIN FOR R@ 1- LINK-URL 2DROP NEXT ;
: TRY  ( a u -- ) SP@ >R ['] ONE CATCH ?DUP IF FULL = IF 1 FULLS +! ELSE 1 BAD +! THEN 2DROP ELSE LEADS THEN SP@ R> 8 + = 0= IF 1 BAD +! THEN ;
: WALL  1000 FOR A5 WEB-END R@ 1- + C! NEXT ;
: WALL?  WEB-END 1000 FOR COUNT A5 = 0= IF 1 BAD +! THEN NEXT DROP ;
: ALL  CASES1 BEGIN DUP @ 1+ WHILE DUP 4 + OVER @ TRY 1 #SHOWN +! DUP @ 7 + -4 AND + REPEAT DROP ;
: TIGHT  CASES1 BEGIN DUP @ 1+ WHILE WEB-END OVER @ 3FF AND 1800 + - WEB> ! DUP 4 + OVER @ TRY DUP @ 7 + -4 AND + REPEAT DROP WEB-AT WEB> ! ;
WALL ALL FULLS @ ." #FULLS " DECIMAL . HEX TIGHT WALL?
PAGE1 4 + PAGE1 @ PARSE : LAID ${many.toString(16)} FOR RENDER-PAGE NEXT ; ." START" CR LAID ." LAIDOUT" CR
DECIMAL ." #LINES " LINE# @ . #LINKS @ . ." #END " #SHOWN @ . BAD @ . SP@ WAS @ = . CR BYE`, Buffer.concat([d, packed([page, ...list])]), true);
  console.log(`${cpu}: ${page.length} bytes put into lines in ${((s.at.LAIDOUT - s.at.START) / many).toFixed(1)} ms; lines and links ${(s.match(/#LINES ([\d ]*)/) || [])[1]}; did not fit: ${(s.match(/#FULLS (\d+)/) || [])[1]}`);
  check(s.includes(`#END ${list.length} 0 -1`) && s.at.LAIDOUT > s.at.START, cpu, 'damaged pages shown: no fault, nothing outside, stack empty') || console.log(s.slice(-400));
}
const JOBS = { tree, text, damage, shown, speed };
(async () => {
  const p5 = await fetched(), [a, b] = process.argv.slice(2);
  if (a === 'one') return console.log(await run(b, 'one', ['web/html.fth'], SAY, packed(process.argv.slice(4).map(f => fs.readFileSync(f))), false, 5000));
  const todo = Object.keys(CPU).filter(c => !CPU[a] || c === a).flatMap(c => Object.keys(JOBS).filter(j => !b || j === b).map(j => [c, j]));
  const go = ([c, j]) => JOBS[j](c, p5).catch(e => check(false, c, e.stack)), timed = ([, j]) => JOBS[j] === speed || JOBS[j] === shown;
  await Promise.all(todo.filter(t => !timed(t)).map(go));
  for (const t of todo.filter(timed)) await go(t);              // these measure time: one after the other
  process.exitCode = failed;
})();
