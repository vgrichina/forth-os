#!/usr/bin/env node
// A page behind the wall: web/pageinside.fth on the board of the emulator. Run ./build.sh first. TCG=1: on a Cortex-A53.
// Each page of test/layout is laid out and painted outside, and in a copy of the page mould, which gives it back in tiles:
// the size and every pixel of 360 x 720 have to be the same.
const fs = require('fs'), { spawn } = require('child_process'); process.chdir(__dirname + '/..');
const { font } = require('./layout.js'), sleep = ms => new Promise(r => setTimeout(r, ms));
const texts = [], add = t => texts.push(Buffer.isBuffer(t) ? t : Buffer.from(t)) - 1, hex = n => '0' + (n >>> 0).toString(16).toUpperCase();
const ENGINE = 'js64 jsheap jsnum jsval jslex jsparse jsrun jsgen jslib jspre jshost js'.split(' ').map(f => add(fs.readFileSync(`web/${f}.fth`)));
const file = f => add(fs.readFileSync(`web/${f}.fth`)), WEB = 'html letters css rules classes layout grid places paint paint64'.split(' ').map(file);
const [URL, HTML, ...INWEB] = 'url html text letters css rules classes layout grid places get change paint paint64'.split(' ').map(file);  // what a box has
const DOM = 'jsmore domjs dom'.split(' ').map(file);
const JSIN = add(fs.readFileSync('web/jsinside.fth')), PAGEIN = add(fs.readFileSync('web/pageinside.fth'));
const FONT = add(font(c => c === 32 || c === 160 ? 300 : 300 + c * 7 % 4 * 100)), MONO = add(font(() => 600));
const STUB = add('HEX NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;\nCREATE FONT 1000 ALLOT  FONT 1000 ERASE\n');
const names = fs.readdirSync('test/layout').filter(f => f.endsWith('.htm') && (!process.env.ONE || f === process.env.ONE + '.htm')).sort();
const PAGES = names.map(f => add(fs.readFileSync('test/layout/' + f)));
const lines = [], say = (l, want, what) => lines.push([l, want, what]);
say(': T ( i -- a u ) 8 * AT.. + DUP @ AT.. + SWAP 4 + @ ;  : FILE# T ;  : RESOLVE ;  : FETCH ;', '');
say(`VARIABLE X ${hex(JSIN)} T EVALUATE ${hex(PAGEIN)} T EVALUATE`, '');
say(`: TEXT> ( box -- ) X ! ${ENGINE.map(i => `${hex(i)} T X @ GIVE`).join(' ')} ; ' TEXT> 'ENGINE-TEXT !`, '');
say(`: WEB1> ( box -- ) DUP X ! NO-DISK ${hex(URL)} T X @ GIVE ${hex(HTML)} T X @ GIVE ${INWEB.slice(0, 6).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ;`, '');
say(`: WEB> ( box -- ) WEB1> ${INWEB.slice(6).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ; ' WEB> 'PAGE-TEXT !`, '');
say(`: DOM> ( box -- ) X ! ${DOM.map(i => `${hex(i)} T X @ GIVE`).join(' ')} ; ' DOM> 'DOM-TEXT !`, '');
say(': TIMED ( xt -- ) TICKS >R EXECUTE TICKS R> - HZ F4240 / / DECIMAL . HEX ." us" ;', '');
say(": MADE PAGE-MOULD BOX? . ; ' MADE TIMED", /^-1 \d+ us$/, 'the page mould: html .. paint64 and the engine, loaded and opened inside');
say(`${hex(FONT)} T 0 FONT-INSIDE . ${hex(MONO)} T 2 FONT-INSIDE .`, '-1 -1', 'two fonts go into the mould');
say("VARIABLE PB  : COPY PAGE-BOX PB ! ; ' COPY TIMED  PB @ KILL-INSIDE", /^\d+ us$/, 'a copy of it');
// outside: the same files, where the browser's are on the phone; the same fonts
say('2D00000 DP !', ''); for (const i of [STUB, ...WEB]) say(`${hex(i)} FILE# EVALUATE HEX`, '');
say(`${hex(FONT)} FILE# 0 FONT+ . ${hex(MONO)} FILE# 2 FONT+ .`, '-1 -1');
const DEFS = add(`HEX
3400000 CONSTANT OURS  3600000 CONSTANT THEIRS  VARIABLE TX  VARIABLE TY  VARIABLE TOK  : TW ( -- w ) 168 TX @ - 78 MIN ;  : TH ( -- h ) 2D0 TY @ - 64 MIN ;
: TILES ( -- ok? ) -1 TOK !  0 TY ! BEGIN TY @ 2D0 < WHILE  0 TX ! BEGIN TX @ 168 < WHILE  TX @ TY @ TW TH  TY @ 5A0 * TX @ 4 * + THEIRS +  5A0 PB @ TILE> TOK @ AND TOK !  78 TX +! REPEAT  64 TY +! REPEAT  TOK @ ;
: DIFF ( -- n ) 0 3F480 FOR R@ 1- 4 * DUP OURS + @ SWAP THEIRS + @ = 0= - NEXT ;  : INK ( -- n ) 0 3F480 FOR R@ 1- 4 * OURS + @ FFFFFFFF = 0= - NEXT ;  : US ( t -- ) TICKS SWAP - HZ F4240 / / DECIMAL . HEX ;
: ONE ( i -- ) THEIRS FD200 ERASE  DUP FILE# PARSE 1 ZOOM ! 168 LAYOUT  OURS 5A0 168 2D0 0 0 PAINT-TO  PAGE-W PAGE-H ROT  PAGE-BOX PB !  TICKS >R  FILE# 1 168 PB @ SHOW-PAGE ." shown " .  R> US  TICKS >R TILES ." tiles " .  R> US  PAGE-SIZE ROT = ." same height " .  = ." same width " .  ." ink " INK DECIMAL . HEX ." differ " DIFF .  PB @ KILL-INSIDE ;
`);
say(`${hex(DEFS)} FILE# EVALUATE`, '');
PAGES.forEach((p, i) => say(`${hex(p)} ONE`, /^shown -1 \d+ tiles -1 \d+ same height -1 same width -1 ink \d+ differ 0$/, names[i]));
const R = add('console.log(Math.random() + 1); 1 + 1');
say(`VARIABLE P1  VARIABLE P2  PAGE-BOX P1 !  PAGE-BOX P2 !  ${hex(R)} FILE# P1 @ SCRIPT> . ${hex(R)} FILE# P2 @ SCRIPT> .  P1 @ KILL-INSIDE  P2 @ KILL-INSIDE`, /^1\.\d+\s+2\s*-1\s+1\.\d+\s+2\s*-1$/, 'a script in each of two pages: what it prints comes out, Math.random differs', s => { const r = s.match(/1\.\d+/g); return r && r[0] !== r[1]; });
const DPAGE = add('<!doctype html><title>Boxed</title><p id=a>one</p><script>console.log("script", document.title); document.getElementById("a").textContent = "two"; addEventListener("keydown", e => console.log("key", e.key)); document.getElementById("a").addEventListener("click", e => e.target.textContent = "tapped"); setTimeout(() => console.log("later"), 0)</script>');
const DQ = add('document.getElementById("a").textContent + " " + document.querySelectorAll("p").length + " " + innerWidth');
say(`PAGE-BOX P1 !  ${hex(DPAGE)} FILE# 1 168 P1 @ SHOW-PAGE . P1 @ WAKE-PAGE . 0 0 0 P1 @ INPUT> . ${hex(DQ)} FILE# P1 @ SCRIPT> .`, /^-1\s+-1\s+script Boxed\s+later\s+-1\s+two 1 360\s*-1$/, 'the DOM inside: the script of the page runs, changes its tree, and says so');
say(`14 14 5 P1 @ INPUT> . 3 PAGE-WANTS 0= .  78 0 6 P1 @ INPUT> . 0 PAGE-WANTS . 1 PAGE-WANTS . 2 PAGE-WANTS . 3 PAGE-WANTS . 4 PAGE-WANTS . 5 PAGE-WANTS . 6 PAGE-WANTS . 7 PAGE-WANTS .  0 0 0 P1 @ INPUT> . ${hex(DQ)} FILE# P1 @ SCRIPT> .  P1 @ KILL-INSIDE`, /^-1 0\s+key x\s+-1 -1 0 78 [1-9]\d* -1 -1 0 0\s+-1\s+tapped 1 360\s*-1$/, 'INPUT: a tap and a key go into the page; the key it did not stop, and what else it wants, come back');
say('PAGE-BOX P1 !  S" : PAGE-IN -5 4200010 ! 7FFFFFFF 4200014 ! REPLIED ;  : TILE-IN -1 4200000 ! 0 420003C ! ;" P1 @ GIVE', '');
say(`${hex(PAGES[0])} FILE# 1 168 P1 @ SHOW-PAGE . PAGE-SIZE . .  0 0 10 10 THEIRS 40 P1 @ TILE> .`, '-1 100000 0 0', 'a box that lies: its size is cut to what may be, a tile it does not paint is not taken');
say('0 0 0 10 THEIRS 40 P1 @ TILE> . 0 0 4001 1 THEIRS 40 P1 @ TILE> . 0 0 400 400 THEIRS 40 P1 @ TILE> . P1 @ I-STATE @ .', '0 0 0 1', 'sizes of tiles that are not asked for: 0 wide, too wide, more than a tile has');
say('S" : TILE-IN BEGIN AGAIN ;" P1 @ GIVE  3E8 P1 @ LIMIT-INSIDE  0 0 10 10 THEIRS 40 P1 @ TILE> . P1 @ I-STATE @ .', '0 3', 'a box that does not answer dies, and the prompt is ours');
say('P1 @ KILL-INSIDE', '');
say('THE-PAGE-MOULD @ KILL-INSIDE .INSIDE', /^1  mould/, 'all boxes are gone but the mould of all');

let failed = 0, good = 0;
const head = Buffer.alloc(8 * texts.length); let at = head.length;
const body = texts.map((t, i) => { head.writeUInt32LE(at, 8 * i); head.writeUInt32LE(t.length, 8 * i + 4); const b = Buffer.concat([t, Buffer.alloc(4 + (-t.length & 3))]); at += b.length; return b; });
(async () => {
  fs.writeFileSync('build/pageinside.bin', Buffer.concat([head, ...body]));
  const cpu = process.env.TCG || process.platform !== 'darwin' || process.arch !== 'arm64' ? ['-cpu', 'cortex-a53'] : ['-cpu', 'host', '-accel', 'hvf'];
  const q = spawn('qemu-system-aarch64', ['-M', 'virt', '-m', '512', ...cpu, '-kernel', 'build/virt.img', '-device', 'loader,file=build/pageinside.bin,addr=0x50000000,force-raw=on', '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']);
  q.on('exit', (c, sig) => { console.log('FAIL the emulator ended:', c, sig); process.exit(1); });
  process.on('exit', () => q.kill('SIGKILL')); for (const s of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.on(s, () => process.exit(1));
  let got = ''; q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d);
  while (!got.includes('\n')) await sleep(5); await sleep(300);
  for (const [l, want, what, also] of [['HEX 50000000 PHYS CONSTANT AT..', ''], ...lines]) {
    for (const part of l.split('\n')) {
      got = ''; q.stdin.write(part + '\r'); const max = process.env.TCG ? 300000 : 60000, t = Date.now();
      while (!/ ok\r\n$/.test(got) && Date.now() - t < max) { await sleep(2); if (/\?( line \S+ )?\r\n$|fault.*\r\n$/.test(got)) { await sleep(200); if (!/ ok\r\n$/.test(got)) break; } }
      if (Date.now() - t >= max) got += '[no end]';
    }
    const s = got.replace(l.split('\n').pop(), '').replace(/\r/g, '').replace(/ ok\n$/, '').trim();
    if (want === undefined) { console.log('    ', what + ':', s); continue; }
    const ok = (typeof want === 'string' ? s === want : want.test(s)) && (!also || also(s));
    if (!ok || what) { console.log(ok ? 'ok  ' : 'FAIL', what || l.slice(0, 100), ok ? s.replace(/^-1 /, '').replace(/^shown -1 /, '') : '-> ' + JSON.stringify(s.slice(-400))); failed += !ok; good += ok; }
    if (!ok && !what) process.exit(1);
  }
  console.log(good, 'good,', failed ? failed + ' failed' : 'none failed'); process.exit(failed ? 1 : 0);
})();
