#!/usr/bin/env node
// Scripts in pages: web/dom.fth, domjs.fth, domnet.fth. Pages of our own (test/dom/pages.js) run in the browser's own loop, with a
// finger and keys; the final tree, what the console got and in what order have to be as Chrome has them (test/dom/chrome.json, made
// by test/dom/chrome.js). Pages that want to do harm, or are left at a bad moment (test/dom/hostile.js), say themselves what must
// come out. http.fth asks a net without a card (test/dom/net.fth), which answers out of the pages' files.
//   dom.js [js|arm|x86 ..] [page ..]     MOST=n lines a page  PAGES=another list  TIME=seconds  HAND='forth words' BEFORE='forth words before the pages' instead of the pages, K shows the stack
//   TRACE=1 reports script starts, returns, errors, missing files, lifecycle and queue sizes; WAIT_LOAD=1 waits for load before timing dwell
//   test/dom/known.json: lines of a page that we know to be otherwise, by number
require('./ends');
const macOS = require('../mac/build');
const fs = require('fs'), { spawn, execFileSync } = require('child_process'); process.chdir(__dirname + '/..');
const { entries, bytes } = require('./dom/server.js'), MINE = process.env.PAGES && require(process.env.PAGES), PAGES = MINE || require('./dom/pages.js'), HOSTILE = require('./dom/hostile.js'), CHROME = JSON.parse(fs.readFileSync('test/dom/chrome.json')), KNOWN = JSON.parse(fs.readFileSync('test/dom/known.json'));
const args = process.argv.slice(2), only = args.filter(a => !/^(js|arm|x86)$/.test(a)), cpus = ['js', 'arm', 'x86'].filter(c => args.includes(c)), own = macOS.enabled;
const hex = n => '0' + n.toString(16).toUpperCase(), src = f => fs.readFileSync(f, 'latin1'), SLOW = own ? 1 : 3;
const CPU = {
  js: { files: 'core boot js lang web-os/host text font web-os/screen console web-os/ticks web-os/tasks room source web-os/disk', data: 0x4000000, asm: 'jsjs', ops: 1, paint: ['canvasjs', 'canvaspl'] },
  x86: { files: 'core boot x86 lang text font pc console guard tasks room stitch86 stitch', data: 0x7000000, asm: 'js86', ops: 1, paint: ['canvas86', 'canvaspl'], qemu: ['qemu-system-i386', '-m', '256'] },
  arm: { files: 'core boot arm64 lang virt text font console trap room tasks stitch64 stitch', data: 0x4C000000, asm: 'js64', paint: ['paint64', 'canvas64'], qemu: ['qemu-system-aarch64', '-M', 'virt', '-m', '512', '-cpu', 'cortex-a53'] } };
const PRE = `HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;
: INCLUDED 2DROP ;  VARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : FOUND 2DROP 0 ;  : PARENT ;  : LOOKUP ;  : FETCH ;
NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;
NATIVE-OFF 2D00000 DP !
`;
// Use the same TSC units as js86.fth, including for words compiled before the engine loads.
const CLOCK = `CODE TICKS 53 0F31 0FACD006 89C3 ;
VARIABLE HZ-IS   : HZ HZ-IS @ ;   : SECOND 0 70 PC! 71 PC@ ;   : NEXT-SECOND SECOND BEGIN SECOND OVER = 0= UNTIL DROP ;
: MEASURE NEXT-SECOND TICKS NEXT-SECOND TICKS SWAP - HZ-IS ! ;   MEASURE
`;
const hasCanvas = fs.existsSync('web/domcanvas.fth') && fs.existsSync('web/canvas2d.fth');
function sources(c) { // [name, text]
  const web = (...l) => l.map(f => [f, src(`web/${f}.fth`)]), engine = (...l) => l.map(f => [f, 'NATIVE-ON\n' + src(`web/${f}.fth`)]);
  return [['pre', PRE + (c.asm === 'js86' ? CLOCK : '')], ...web('gzip', 'url'), ['net', src('test/dom/net.fth')], ...web(...'http html text letters css rules classes layout grid places get change png jpeg gif vp8 webp svg kinds paint pictures view'.split(' ')),
    ...engine(c.asm, 'jsheap', 'jsnum', ...c.ops ? ['jsops'] : [], 'jsval', 'jslex', 'jsparse', 'jsrun', 'jscoro', 'jsgen', 'jslib', 'jspre', 'jshost', 'jsmath', 'jstext', 'jsbytes', 'jsjson', 'jsdate', 'jsasync', 'jsmaps', 'jsproxy', 'jsuni', 'jsregexp', 'jsuri', 'jsbig', 'jsintl', 'jsiter', 'js', ...c.asm === 'js64' ? ['jsarm'] : [], 'jsmods'), ...web('wasm', 'waops', 'domjs', 'dom', 'domout', 'domnet'), ...hasCanvas ? web(...c.paint, 'path2d', 'canvas2d', 'domcanvas') : [], ...web('domapi')];
}
const KEYS = { Enter: 13, Backspace: 8, Escape: 27 };
const loop = (pages, files, slow) => `HEX 4800000 JS-AT !  2600000 JS-ROOM !  3 SCRIPTS !${hasCanvas ? '  7800000 CANVAS-AT !  800000 CANVAS-ROOM !' : ''}
${files.map(([n, a, l]) => `S" ${n}" DATA ${hex(a)} + ${hex(l)} SERVED`).join('\n')}
: K CR ." [" .S ." ] " ;
\\ a form's POST, as the outside would do it (see messages.txt): $.post(url, how, body, type) and a 'GET that sends it
CREATE FORM-OUT 20000 ALLOT  VARIABLE FORM-OUT#  -1 FORM-OUT# !  CREATE FORM-KIND 100 ALLOT  VARIABLE FORM-KIND#  CREATE FORM-TO 2000 ALLOT  VARIABLE FORM-TO#
DOM-LIB LIB !
VARIABLE DOM-WAIT-LOAD  VARIABLE DOM-LOAD-READY
${process.env.TRACE || process.env.WAIT_LOAD || pages.some(p => p.waitLoad) ? ': X-SCRIPTTRACE 0 T-ARG S" complete" BYTES= IF -1 DOM-LOAD-READY ! THEN ' + (process.env.TRACE ? 'BASE @ >R DECIMAL CR ." SCRIPT " 0 T-ARG TYPE SPACE 1 I-ARG . 2 I-ARG . 3 I-ARG . 4 I-ARG . CR R> BASE ! ' : '') + 'UNDEF ; 5 M: scriptTrace' : ''}
: X-POST  2 ARG V>S DUP LEN 20000 > IF S" too long a body" JS-RANGEERROR THEN FORM-OUT BYTES>TEXT FORM-OUT# !  3 T-ARG 100 MIN DUP FORM-KIND# ! FORM-KIND SWAP MOVE  0 T-ARG 2000 MIN DUP FORM-TO# ! FORM-TO SWAP MOVE  X-GO ;   4 M: post
: POSTING ( -- ) B FOR WEB-URL TALK REDIRECT? 0= IF TAKE-BODY R> DROP EXIT THEN LEAVE-BODY  S" GET" METHOD! 0 MINE# ! 0 SENT-BODY# ! NEXT S" too many redirects" COMPLAIN ;
: POST-IT ( url u -- a u ) PAGE-URL! S" POST" METHOD! 0 MINE# ! 0 ANYBODY? !  FORM-KIND FORM-KIND# @ S" Content-Type" +HEAD
  FORM-OUT SENT-BODY ! FORM-OUT# @ SENT-BODY# !  -1 FORM-OUT# !  0 ROOM-USED ! ['] >REGION ON-PIECE !  ['] POSTING GET-LIMIT @ GUARDED  ROOM-AT @ ROOM-USED @ ;
VARIABLE GET-WAS  'GET @ GET-WAS !
: FORM-GET ( url u -- a u ) FORM-OUT# @ 0< >R  DUP FORM-TO# @ = IF OVER FORM-TO FORM-TO# @ SAME? 0= ELSE -1 THEN R> OR IF  -1 FORM-OUT# ! GET-WAS @ EXECUTE EXIT THEN  WEB-ROOM REGION POST-IT PAGE-URL ADDRESS! WHY NOTE# ! NOTE ! MIME PLAIN? PLAIN ! ;   ' FORM-GET 'GET !
: SAFE ( a u -- ) BEGIN DUP WHILE >R COUNT DUP 6 < IF 5 EMIT 30 + THEN EMIT R> 1- REPEAT 2DROP ;     \\ bytes 1 to 5 of a page are our marks: 5 and the byte + 30
: SAID ( a u -- ) 1 EMIT SAFE 2 EMIT CR ;   ' SAID 'LOGGED !
VARIABLE TEST-WIDTH  168 TEST-WIDTH !
: TEST-V0 TEST-WIDTH @ INT>V ;  ' TEST-V0 0 VIEW:
VARIABLE T0  VARIABLE ENDS  VARIABLE ACTS  VARIABLE DOWN 0 DOWN !  VARIABLE GOES  VARIABLE LAST-ACT
: MY-TOUCH ( -- n ) DOWN @ ;   ' MY-TOUCH 'TOUCH !
: GO-ACT ( n -- ) DROP GOES @ COUNT ['] OPEN-URL OPEN-WITH ;
: ONE-ACT ( -- ) \\ kind x y. 1: a finger, first down, then up, 2: a key, 3: to another page, 0: the end
  ACTS @ @ DUP 0= IF DROP EXIT THEN
  DUP 4 = IF DROP C ACTS +! EXIT THEN
  DUP 5 = IF DROP BUSY @ IF EXIT THEN ACTS @ 4 + @ TEST-WIDTH ! C ACTS +! 8 TELL EXIT THEN
  DUP 3 = IF DROP ACTS @ 4 + @ GOES ! C ACTS +! 0 ['] GO-ACT WHEN-ALONE EXIT THEN
  1 = IF DOWN @ IF 0 DOWN ! C ACTS +! ELSE ACTS @ 4 + @ ZOOM @ * TOUCHES ! ACTS @ 8 + @ ZOOM @ * TOUCHES 4 + ! 1 DOWN ! THEN ELSE ACTS @ 4 + @ DO-KEY C ACTS +! THEN ;
VARIABLE UP                           \\ do scripts run already? The time of a page counts from then
VARIABLE MAY-TAKE   VARIABLE DRAWERS0 'DRAWERS @ DRAWERS0 !   : IS-UP ( -- ) ." up after " T0 @ MS-SINCE . CR  MAY-TAKE @ SPENT !  DRAWERS0 @ EXECUTE  TICKS T0 ! TICKS LAST-ACT ! -1 UP ! ;   ' IS-UP 'DRAWERS !
VARIABLE GAP   ${hex(50 * slow)} GAP !         \\ ms between two acts: a slow machine takes longer for each
: OURS? ( -- ) \\ as the phone's prompt does now and then: while a script is made, we must see our own dictionary
  S" DUP" FIND 0= IF ." the dictionary is not ours" CR THEN  NATIVE-OFF  10 ALLOT -10 ALLOT ;
: MY-IDLE ( -- ) OURS?  UP @ 0= IF BUSY @ IF EXIT THEN T0 @ MS-SINCE ENDS @ 4 * < IF EXIT THEN THEN
  UP @ DOM-WAIT-LOAD @ AND IF DOM-LOAD-READY @ 0= IF T0 @ MS-SINCE MAY-TAKE @ 4 * < IF EXIT THEN THEN 0 DOM-WAIT-LOAD ! TICKS T0 ! TICKS LAST-ACT ! THEN
  T0 @ MS-SINCE 1F4 > IF LAST-ACT @ MS-SINCE GAP @ > IF TICKS LAST-ACT ! ONE-ACT THEN THEN  ACTS @ @ 0= T0 @ MS-SINCE ENDS @ > AND IF -1 LEAVING ! THEN ;   ' MY-IDLE 'IDLE !
: AT-END ( -- ) ${process.env.TRACE ? 'CR ." SCRIPT closing " RUNS @ . REQ @ . STEP? @ . BUSY @ . CR ' : ''}AWAKE @ IF 3 EMIT D-ROOT -1 ['] SAFE D-AS-HTML 2 EMIT CR ELSE ." asleep" CR THEN SLEEPS ;   ' AT-END 'DOM-END !
: NO-SHOW ( -- ) 0 MORE ! ;
: PAGE ( url u acts ends -- ) ENDS ! ACTS ! CR ." PAGE " 2DUP TYPE CR 0 UP ! 168 TEST-WIDTH ! 0 DOM-LOAD-READY !  9C40 SPENT !  OPEN-TYPED DROP TICKS T0 ! TICKS LAST-ACT ! ['] NO-SHOW ['] VIEWER CATCH ?DUP IF ." threw " . THEN DROP ;
${process.env.BEFORE || ''}
${process.env.HAND ? process.env.HAND : pages.map((p, i) => { const act = p.act || [];
  return act.filter(a => a[0] === 'go').map(a => `HERE S" http://127.0.0.1:1234/${a[1]}" DUP C, S, ALIGN CONSTANT GO${i}\n`).join('') +
    `CREATE ACTS${i} ${act.map(([k, a, b]) => k === 'go' ? `3 , GO${i} , 0 ,` : k === 'wait' ? '4 , 0 , 0 ,' : k === 'resize' ? `5 , ${hex(a)} , 0 ,` : k === 'tap' ? `1 , ${hex(a)} , ${hex(b)} ,` : `2 , ${hex(KEYS[a] ?? a.charCodeAt(0))} , 0 ,`).join(' ')} 0 ,\nS" http://127.0.0.1:1234/${p.name}/" ACTS${i} ${hex((p.ms || 1500) * slow)} ${hex((p.spent || 10000) * slow)} MAY-TAKE ! ${p.waitLoad || process.env.WAIT_LOAD ? "-1" : "0"} DOM-WAIT-LOAD ! PAGE`; }).join('\n')}
CR ." END " .S CR 4 EMIT BYE
`;
const plain = t => t && t.replace(/\x05([\x30-\x35])/g, (m, c) => String.fromCharCode(c.charCodeAt(0) - 0x30));
function run(cpu, id, pages) { // -> what it printed
  const mac = cpu === 'arm' && macOS.enabled;
  const c = CPU[cpu], d = `build/dom-test/${mac ? 'mac' : cpu}-${id}`; fs.mkdirSync(d, { recursive: true }); const w = (n, t) => (fs.writeFileSync(d + '/' + n, t), d + '/' + n);
  const blobs = []; let at = 0; const lay = b => { const a = at; blobs.push(b, Buffer.alloc(8 - b.length % 8)); at += b.length + 8 - b.length % 8; return [a, b.length]; };
  const files = [...entries([...pages, ...HOSTILE.filter(p => p.name === 'after')])].map(([n, e]) => [n, ...lay(bytes(e))]);
  const target = sources(c);
  if (mac) {
    for (const [after, name] of [['waops', 'wadecode'], ['dom', 'wabridge']]) {
      target.splice(target.findIndex(([n]) => n === after) + 1, 0, [name, src('web/' + name + '.fth')]);
    }
    for (const part of target) part[1] = macOS.adapt(part[0], part[1]);
  }
  const texts = [...target, ['test', loop(pages, files, cpu === 'arm' ? 1 : 4)]].map(([n, s]) => [n, ...lay(Buffer.from(s.replace(/^\\ .*\n/gm, '\n').replace(/ {3,}\\ .*$/gm, '') + '\nDECIMAL\n', 'latin1'))]);
  w('data', Buffer.concat(blobs)); w('quiet.fth', cpu === 'arm' ? 'HEX 118000 CONSTANT VGA : CRTC 2DROP ;\n' : ''); w('vars.fth', '0 VP !\nHEX\n' + (cpu === 'js' ? 'DISK? DROP\n' : ''));
  w('load.fth', `HEX ${hex(c.data)} ${cpu === 'js' ? '' : 'PHYS '}CONSTANT DATA DECIMAL\n${texts.map(([n, a, l]) => `CR ." ${n}" DATA ${a} + ${l} EVALUATE`).join('\n')}\n`);
  const img = d + '/forth.img';
  if (mac) macOS.image(img, [d + '/vars.fth', d + '/load.fth'], {room: true});
  else execFileSync('node', ['tools/cross.js', img, ...c.files.split(' ').flatMap(f => [...f === 'text' && cpu === 'arm' ? [d + '/quiet.fth'] : [], f.includes('/') ? f + '.fth' : `forth/${f}.fth`]), d + '/vars.fth', d + '/load.fth', ...cpu === 'js' ? [] : ['forth/start.fth']]);
  if (cpu === 'arm' && !mac) { const vm = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(vm); fs.writeFileSync(img, Buffer.concat([vm, fs.readFileSync(img)])); }
  const q = mac ? macOS.test(d, c.data) :
    cpu === 'js' ? spawn('node', ['vm/js.js', img, d + '/data'], { stdio: ['pipe', 'pipe', 'pipe'] }) :
    spawn(c.qemu[0], [...c.qemu.slice(1), ...cpu === 'arm' ? ['-kernel', img] : ['-kernel', 'build/bootvm', '-initrd', img], '-device', `loader,file=${d}/data,addr=${c.data},force-raw=on`, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'], { stdio: ['pipe', 'pipe', 'pipe'] });
  const stop = () => q.kill('SIGKILL'); process.on('exit', stop);
  const dwell = pages.reduce((ms, p) => ms + (p.ms || 1500), 0) * (cpu === 'arm' ? 1 : 4);
  const b = [], wind = setTimeout(stop, (+process.env.TIME * 1000 || 100000 * SLOW + dwell)); let end;
  for (const o of [q.stdout, q.stderr]) o.on('data', x => {
    b.push(x);
    if (x.includes(4)) { if (!mac) stop(); return; }
    if (end || / \? line \d/.test(x)) { clearTimeout(end); end = setTimeout(stop, 1500); }
  });
  return new Promise((done, reject) => {
    q.on('error', reject);
    q.on('close', (status, signal) => {
      clearTimeout(wind); clearTimeout(end); process.off('exit', stop);
      const s = (cpu === 'js' ? Buffer.from(Buffer.concat(b).toString(), 'latin1') : Buffer.concat(b)).toString().replace(/\r/g, '');
      w('out', s);
      if (mac && status !== 0) reject(Error(`Native host exited with ${signal || status} in ${d}: ${s.slice(-160)}`));
      else done(s);
    });
  });
}
function judge(p, t) { // -> lines that say what is wrong
  if (!t) return ['did not run']; const log = [...t.matchAll(/\x01([^\x02]*)\x02/g)].map(m => plain(m[1])).filter(l => !l.startsWith('A script did not come')), tree = plain(t.match(/\x03([^\x02]*)\x02/)?.[1]), bad = [], other = t.replace(/[\x01\x03][^\x02]*\x02/g, '').replace(/\nEND \n[^]*/, '').replace(/up after \S+/, '').trim();
  if (/threw|fault|not ours| \? line \d/.test(other)) bad.push('also: ' + other.slice(0, 300)); const lines = want => { for (let k = 0; k < Math.max(want.length, log.length); k++) if (want[k] !== log[k]) bad.push(`${k} want: ${want[k]}\n    ${k} have: ${log[k]}`); };
  if (p.want && (MINE || !CHROME[p.name])) lines(p.want); else if (p.ends) { if (p.ends.length && log.slice(-p.ends.length).join('|') !== p.ends.join('|')) bad.push('ended with: ' + log.slice(-5).join(' | ')); }
  else if (CHROME[p.name]) { const W = CHROME[p.name]; lines(W.log); if (W.tree !== tree) { let k = 0; while (tree && W.tree[k] === tree[k]) k++; bad.push(`tree want: ${W.tree.slice(Math.max(0, k - 40), k + 80)}\n    tree have: ${tree?.slice(Math.max(0, k - 40), k + 80)}`); } }
  if ((p.want || MINE && !p.ends && !CHROME[p.name]) && tree === undefined && !/^asleep$/m.test(t)) bad.push("page did not finish");
  return bad;
}
(async () => { let wrong = 0; const got = {};
  for (const cpu of cpus.length ? cpus : ['js', 'arm', 'x86']) for (const [id, all] of [['pages', PAGES.filter(p => hasCanvas || p.name !== 'canvas')], ['hostile', MINE ? [] : HOSTILE]]) {
    const pages = all.filter(p => !only.length || only.includes(p.name)); if (!pages.length) continue; const t0 = Date.now(), s = await run(cpu, id, pages);
    if (process.env.HAND) { console.log(s.slice(s.lastIndexOf('test\n') + 5)); return; } const parts = s.split(/\nPAGE http:\S+\n/); if (parts.length < 2) { console.log(`${cpu}: it does not load: ${s.slice(-600)}`); wrong++; continue; }
    if (process.env.TRACE) console.log(cpu + " " + id + ": " + (s.includes("\nEND ") ? "runner reached END" : "runner did not reach END"));
    if (process.env.TRACE) for (let i = 0; i < pages.length; i++) {
      const part = parts[i + 1] || "", events = part.split("\n").filter(l => l.startsWith("SCRIPT "));
      const logs = [...part.matchAll(/\x01([^\x02]*)\x02/g)].map(m => plain(m[1]));
      console.log(cpu + " " + pages[i].name + ": " + (/\x03[^\x02]*\x02/.test(part) ? "tree emitted" : "no tree") + ", " + events.length + " lifecycle events, " + logs.length + " log lines, " + logs.filter(l => /^Uncaught /.test(l)).length + " uncaught, " + logs.filter(l => l.startsWith("A script did not come")).length + " missing script files");
      for (const e of events) console.log(e);
    }
    const say = pages.map((p, i) => { const known = KNOWN[p.name] || [], bad = judge(p, parts[i + 1]), key = b => b.split('\n')[0].replace(/ want:[^]*/, ''), fresh = bad.filter(b => !known.includes(key(b)) && !known.includes(key(b) + ' ' + cpu)); got[p.name] = bad.map(key); wrong += fresh.length;
      return (fresh.length ? `FAIL ${p.name}: ${fresh.length}\n${fresh.slice(0, +process.env.MOST || 6).map(l => '    ' + l).join('\n')}\n` : '') || (bad.length ? `${p.name} (${bad.length} known) ` : p.name + ' '); });
    console.log(`${cpu} ${id}, ${((Date.now() - t0) / 1000).toFixed(0)} s: ${say.join('')}`); }
  if (process.env.KEEP) fs.writeFileSync('build/dom-test/known.json', JSON.stringify(got, null, 1)); console.log(wrong ? wrong + ' FAIL' : 'all is well'); process.exit(wrong ? 1 : 0); })();
