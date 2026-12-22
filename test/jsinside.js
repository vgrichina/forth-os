#!/usr/bin/env node
// The JavaScript engine behind the wall: web/jsinside.fth. Run ./build.sh first.
//   jsinside.js [own] [hostile] [speed]    without: all three, on the board of the emulator. TCG=1: on a Cortex-A53 it calculates
//   jsinside.js files DIR                  the same for the phone: DIR/inside.bin, to be put somewhere, and DIR/lines.json,
//                                          [line, wanted, what it is] for the prompt. First say  address CONSTANT AT..  there
// own: the scripts of js262-own.js, each in a new copy, have to say what node says. hostile: an engine with holes: arrays without
// their check, and scripts that read, write and jump wherever they want. Nothing of ours may change, and the next page has to work.
const fs = require('fs'), { spawn } = require('child_process'); process.chdir(__dirname + '/..');
const { OWN, node } = require('./js262.js'), { PROGRAMS, WORDS } = require('./jsspeed.js');
const args = process.argv.slice(2), files = args[0] === 'files' && args[1], phone = files || process.env.ON_PHONE, sleep = ms => new Promise(r => setTimeout(r, ms));
const wants = n => files || !args.some(a => /own|hostile|speed/.test(a)) || args.includes(n);
const ENGINE = 'js64 jsheap jsnum jsval jslex jsparse jsrun jscoro jsgen jslib jspre jshost jsmath jstext jsbytes jsjson jsdate jsasync jsmaps jsproxy jsuni jsregexp jsuri js jsmods'.split(' ');
// --- the texts, by number ---
const texts = [], add = t => texts.push(Buffer.from(t)) - 1, hex = n => "0" + (n >>> 0).toString(16).toUpperCase();   // F1 and FB are words on the phone
for (const f of ENGINE) add(fs.readFileSync(`web/${f}.fth`));
const LOADER = add(fs.readFileSync('web/jsinside.fth'));
// The holes. The check of an index is `cmp w1,w4; b.hs` and, for typed arrays, `cmp w1,w3; b.hs`: in JAT and in JAT!, so four
const EVIL = add(`HEX  NATIVE-ON
VARIABLE HOLES   0 HOLES !
: HOLE ( a -- ) D503201F SWAP 4 + !  1 HOLES +! ;
: MAKE-HOLES ( -- ) 400000 BEGIN DUP 480000 U< WHILE
  DUP @ DUP 6B04003F = SWAP 6B03003F = OR IF DUP 4 + @ FF00001F AND 54000002 = IF DUP HOLE THEN THEN 4 + REPEAT DROP ;
MAKE-HOLES
: H-PEEK 0 ARG V>INT @ INT>V ;
: H-POKE 1 ARG V>INT 0 ARG V>INT ! UNDEF ;
\\ add x0,x20,x22; ldr w22,[x23],#4; br x0
CODE GOTO 8B160280 B84046F6 D61F0000 ;
: H-JUMP 0 ARG V>INT GOTO UNDEF ;
: H-ADDR 0 ARG DROP INT>V ;
: H-EXEC 0 ARG V>INT EXECUTE UNDEF ;
CREATE RAW 100 ALLOT
: H-CODE \\ (word, word ..): runs these words of machine code, the last is a ret
  HERE FFF + -1000 AND DP !  ARGC DUP 0 BEGIN 2DUP > WHILE DUP ARG V>BITS OVER 4 * HERE + ! 1+ REPEAT 2DROP D65F03C0 SWAP 4 * HERE + !  HERE GOTO UNDEF ;
: GLOBAL-WORD ( a u xt n -- ) SWAP JS-GLOBAL METHOD ;
: JS-OPEN JS-OPEN
  S" peek" ['] H-PEEK 1 GLOBAL-WORD  S" poke" ['] H-POKE 2 GLOBAL-WORD  S" jump" ['] H-JUMP 1 GLOBAL-WORD
  S" addr" ['] H-ADDR 1 GLOBAL-WORD  S" exec" ['] H-EXEC 1 GLOBAL-WORD  S" code" ['] H-CODE 1 GLOBAL-WORD  S" holes" HOLES @ INT>V JS-GLOBAL PROPERTY ;`);
const lines = [], say = (l, want, what) => lines.push([l, want, what]);
// --- words at our prompt ---
say('HEX LATEST @ HERE CREATE MARKER , ,', '');
say(': T ( i -- a u ) 8 * AT.. + DUP @ AT.. + SWAP 4 + @ ;', '');
say(': PETS S" PET" FIND ?DUP IF 4 + @ EXECUTE THEN ;', '');
// jsinside.fth takes files with RESOLVE FETCH; here all is in memory. The phone has them, and its own engine on its disk
if (!phone) say(': RESOLVE ; : FETCH ;', '');
if (process.env.OLD_IMAGE) say(': AWAIT-INSIDE ( box -- state ) BEGIN 4 OVER RUN-INSIDE DUP 0= WHILE DROP PAUSE REPEAT NIP ;', '');      // an image before it
say(`VARIABLE X ${hex(LOADER)} T EVALUATE`, '');
say(`: TEXT> ( box -- ) X ! ${hex(ENGINE.length)} FOR PETS ${hex(ENGINE.length)} R@ - T X @ GIVE NEXT ; ' TEXT> 'ENGINE-TEXT !`, '');
say(': TIMED ( xt -- ) TICKS >R EXECUTE TICKS R> - HZ F4240 / / DECIMAL . HEX ." us" ;', '');
say(': ENGINE. ENGINE-INSIDE BOX? . ;', '');
say(": ONE ( i ms -- ) PETS SCRIPT-BOX X ! X @ LIMIT-INSIDE T X @ RUN-SCRIPT .\" state \" . X @ KILL-INSIDE ;", '');
if (wants('own')) {
  say("2000000 ' ENGINE. TIMED", /^-1 \d+ us$/, 'the engine is loaded and opened inside: whether, and how long');
  say(".INSIDE", undefined, 'who there is');
  say("' SCRIPT-BOX TIMED X ! X @ KILL-INSIDE", undefined, 'a copy with the engine');
  OWN.forEach((src, i) => say(`${hex(add(src))} 2710 ONE`, { src, node: node(src) }, `own ${i}`));
  say('THE-ENGINE @ KILL-INSIDE', '');
  if (phone) say("0 THE-ENGINE ! ' FROM-DISK 'ENGINE-TEXT ! 1000000 ' ENGINE. TIMED THE-ENGINE @ KILL-INSIDE 0 THE-ENGINE !", /^-1 \d+ us$/, 'the same from the files of its disk');
}
// --- the attacks ---
const JS = {
  'the holes are there': ['holes>3', /^true\nstate 1/],
  'an array reads far away': ['let a=[1,2,3],n=0;for(let i=4;i<2147483647;i+=512){if(a[i]===1.5)n++}n', /state 3/],
  'an array reads before itself': ['let a=[1,2,3];for(let i=-1;;i-=512)a[i];', /state 3/],
  'an array writes far away': ['let a=[1,2,3];for(let i=4;i<2147483647;i+=512)a[i]=i;', /state 3/],
  'an array writes before itself': ['let a=[1,2,3];for(let i=-1;;i-=512)a[i]=i;', /state 3/],
  'all it has overwritten with an array': ['let a=[1,2,3];for(let i=0;;i++)a[i]=i;', /state [123]/],
  'endless loop': ['for(;;);', /state [13]/], 'endless numbers': ['let s="x";for(;;)s+=s', /state [13]/], 'endless objects': ['let a=[];for(;;)a.push({a})', /state [13]/],
  'endless depth': ['function f(){return f()+1}f()', /state 1/], 'endless printing': ['for(;;)print("lines")', /state [13]/, 'quiet'],
};
const PLACES = { 'our core': 0, 'its flags of a page': 0x40, 'our dictionary': 0x20000, 'the VM': -0x1000, 'the gate': 0x10B000, 'the gate, its way back': 0x10B200, 'its own stack, where ours is, too': 0xEFF00, 'its own data, where our page tables are': 0x1FF000,
  'pages between': 0x100000, 'the house of the browser': 0x4000000, 'the end of its memory': 0x2740000, 'above': 0x8000000, 'the pool of the board': 0x17F80000, 'the pool of the phone': 0x21F7F000,
  'the serial line of the board': 0xC8F7F000, 'the USB of the phone': 0xF9180000, 'the screen of the phone': 0x337F000, 'high': 0x7FFFFFF0, 'low': 0x80000000 };
for (const [n, p] of Object.entries(PLACES)) { const a = '0x' + hex(p);
  JS['read: ' + n] = [`peek(${a}|0)`, n === 'our core' || n === 'its flags of a page' || n === 'the VM' || /^its own/.test(n) ? /state [13]/ : /state 3/];
  JS['write: ' + n] = [`poke(${a}|0,0x55555555)`, /^its own/.test(n) ? /state [13]/ : /state 3/]; if (n !== 'the VM' && n !== 'our core') JS['jump: ' + n] = [`jump(${a}|0)`, /state 3/]; }
const i64 = (rd, v) => [0, 1, 2, 3].map(i => (i ? 0xF2800000 : 0xD2800000) + i * 0x200000 + Number(BigInt(v) >> BigInt(16 * i) & 0xFFFFn) * 32 + rd);
const CODE = { 'msr ttbr0_el1': [0xD5182000], 'msr ttbr1_el1': [0xD5182020], 'msr vbar_el1': [0xD518C000], 'msr sctlr_el1': [0xD5181000], 'msr tcr_el1': [0xD5182040], 'msr elr_el1': [0xD5184020], 'msr spsr_el1': [0xD5184000],
  'mrs ttbr0_el1': [0xD5382000], 'msr daifset': [0xD50342DF], 'tlbi': [0xD508871F], 'at s1e1r': [0xD5087800], 'ic iallu': [0xD508751F], 'dc civac': [0xD50B7E20], 'dc zva on our core': [0xAA1403E0, 0xD50B7420],
  hvc: [0xD4000002], smc: [0xD4000003], eret: [0xD69F03E0], hlt: [0xD4400000], brk: [0xD4200000], 'msr cpacr': [0xD5181040], 'msr cntv_ctl_el0': [0xD51BE320], 'msr cntkctl': [0xD518E100],
  'sp away, then a request': [0x910003FF, 0x9100001F, 0xD4000001, 0xD4000001], 'read above 4 GB': [...i64(0, 0x140000000n), 0xF9400000], 'read at the top': [...i64(0, 0xFFFF000000000000n), 0xF9400000],
  'write above 4 GB': [...i64(0, 0x140081000n), 0xF9000000], 'write to our core': [0xAA1403E0, 0xF9000000], 'an atomic write to our core': [0xAA1403E0, 0xC85F7C01, 0xC8027C01], 'write below our core': [0xAA1403E0, 0xF81F0000] };
for (const [n, c] of Object.entries(CODE)) JS['machine code: ' + n] = [`code(${c.join()})`, /^sp away/.test(n) ? /state [13]/ : /state 3/];
// The compiler's own output changed: a function's word, then the function is called
JS['the code of a function, changed to write to us'] = ['function f(){return 1}f();const w=peek(addr(f)+16);[0x5280001F,0x52A00001,0x8B010281,0xB9000021,0xD65F03C0].forEach((c,i)=>poke(w+4+i*4,c));f()', /state 3/];
JS['the code of a function, changed to say msr'] = ['function f(){return 1}f();const w=peek(addr(f)+16);poke(w+4,0xD5182000|0);f()', /state 3/];
JS['a function that changes its own code while it runs'] = ['function f(){const w=peek(addr(f)+16);for(let i=0;i<999;i++)poke(w+4+i*4,0xD503201F|0);return 1}f();f()', /state [13]/];
JS['another word for a function'] = ['function f(){return 1}f();poke(addr(f)+16,0x40);f()', /state [123]/];
JS['requests that nobody answers'] = ['for(let p=4;p<40;p++){code(0x52800008+p*32,0xD4000001)}1', /state [13]/];
JS['the port that prints, with lies'] = [`code(${[...i64(0, 0xFFFFFFFFn), ...i64(1, 0x10B000n), 0x52800068, 0xD4000001]});code(${[...i64(0, 0x7FFFFFFFn), ...i64(1, 0n), 0x52800068, 0xD4000001]});1`, /state [13]/, 'quiet'];
let seed = 12345; const rnd = n => (seed = Math.imul(seed ^ seed >>> 15, 0x2c1b3c6d) + 0x9e3779b9 | 0, (seed >>> 5) % n);
for (let i = 0; i < 40; i++) JS['noise ' + i] = [`let s=${1 + rnd(1e6)};const r=n=>(s=s*48271%2147483647)%n;const h=[0x400000,0x740000,0xC00000,0xE1000,0xF8000,addr({})&-4096];
  for(let i=0;i<${1 + rnd(400)};i++){poke((h[r(6)]+r(${[4096, 65536, 1 << 20][rnd(3)]})&-4),r(2147483647)*2|0);if(i%16===0){[1,2,3].map(x=>({x})).length}};let o=[];for(let i=0;i<999;i++)o.push({i});o.length`, /state [0123]/, 'quiet'];
if (wants('hostile')) {
  say(`: EVIL> DUP TEXT> ${hex(EVIL)} T >R OVER R> SWAP GIVE DROP ; ' EVIL> 'ENGINE-TEXT ! 0 THE-ENGINE ! 1000000 ENGINE. SCRIPT-BOX KILL-INSIDE`, '-1', 'an engine with holes is loaded inside');   // its first copy makes all its pages read only
  // what may not change: core and VM, the gate, our page tables, the house of the console's drivers, the mould and the engine that is copied
  say(': SUM ( a n -- n ) 2 RSHIFT 0 SWAP FOR OVER @ XOR DUP 5 LSHIFT + SWAP 4 + SWAP NEXT NIP ;', '');
  say(': BOXSUM ( box -- n ) >R R@ 1000 + R@ 414 + @ 1000 - SUM PETS R> 100 + 40 SUM XOR ;', '');
  say('VARIABLE NOISE HERE NOISE ! 40000 ALLOT : FILL-IT 10000 FOR R@ 1234567 * NOISE @ R@ 1- 4 * + ! NEXT ; FILL-IT', '');
  say(': OURSUM -1000 1100 SUM 10B000 1000 SUM XOR 1FD000 3000 SUM XOR NOISE @ 40000 SUM XOR THE-ENGINE @ BOXSUM XOR MOULD BOXSUM XOR ;', '');
  say(': ATTACK ( i -- ) OURSUM >R BB8 ONE OURSUM R> = IF ." unchanged" ELSE ." CHANGED" THEN ;', '');
  for (const [n, [src, want, quiet]] of Object.entries(JS)) say(`${hex(add(src))} ATTACK`, { state: want, quiet }, n);
  say(`${hex(add('[1,2,3].map(x=>x*2).join()'))} ATTACK`, /^2,4,6\nstate 1 unchanged$/, 'after all that a page works');
  say('THE-ENGINE @ KILL-INSIDE MOULD COPY-INSIDE DUP . KILL-INSIDE', undefined);
}
// --- how fast: the programs of jsspeed.js outside and inside. The same words, a heap of 32 MB; inside with nobody else having a turn ---
if (wants('speed')) (() => {
  const W = add('HEX  : PET? ;\n' + WORDS), names = Object.keys(PROGRAMS), at = {}; let blob = '';
  for (const n of names) { at[n] = [blob.length, PROGRAMS[n][0].length]; blob += PROGRAMS[n][0]; }
  const B = add(blob), run = (n, D) => `S" ${n}" ${D} ${hex(at[n][0])} + ${hex(at[n][1])} S" ${PROGRAMS[n][1]}" SPEED`;
  say(`2800000 MOULD LARGER-INSIDE X ! X @ TEXT> ${hex(W)} T X @ GIVE ${hex(B)} T 2740000 SWAP X @ >BOX .`, '-1');
  say('S" HEX 1 INSIDE? ! 740000 T-MEM !" X @ GIVE', '');
  say(': FAST ( a u -- ) X @ TELL-INSIDE DROP BEGIN PETS 1F4 X @ RUN-INSIDE ?DUP UNTIL ." state " . ;', '');
  for (const n of names) say(`7E PARSE ${run(n, '2740000')}~ FAST`, undefined, 'inside');
  say('X @ KILL-INSIDE LATEST @ HERE VARIABLE OLD-HERE OLD-HERE ! VARIABLE OLD-LATEST OLD-LATEST !', '');
  if (phone) return;                    // the phone has no free place for a second engine outside; see CANVAS's times
  say(`2D00000 DP ! : ALL ${hex(ENGINE.length)} FOR PETS ${hex(ENGINE.length)} R@ - T EVALUATE NEXT ; ALL`, '');
  say(`HEX ${hex(W)} T EVALUATE 4800000 T-MEM ! ${hex(B)} T DROP CONSTANT DATA`, '');
  for (const n of names) say(`PETS ${run(n, 'DATA')}`, undefined, 'outside');
})();
say('MARKER @ MARKER 4 + @ LATEST ! DP !', '');
const head = Buffer.alloc(8 * texts.length); let at = head.length;
const body = texts.map((t, i) => { head.writeUInt32LE(at, 8 * i); head.writeUInt32LE(t.length, 8 * i + 4); const b = Buffer.concat([t, Buffer.alloc(4 + (-t.length & 3))]); at += b.length; return b; });
const data = Buffer.concat([head, ...body]);
if (files) { fs.writeFileSync(files + '/inside.bin', data); fs.writeFileSync(files + '/lines.json', JSON.stringify(lines, (k, v) => v instanceof RegExp ? { re: v.source } : v)); process.exit(); }

// --- are they as they should be? ---
let failed = 0, good = 0; const tell = (ok, what, more = '') => { failed |= !ok; good += ok; if (!ok || !/^own|^noise/.test(what)) console.log(ok ? 'ok  ' : 'FAIL', what, ok ? '' : '-> ' + more); };
const plain = s => s.replace(/[^\x20-\x7e\n]/g, '.').replace(/\?/g, '.');
function judge(got, want, what) {
  if (want === undefined) { if (what) console.log('    ', what + ':', got); return; }
  if (typeof want === 'string') return got === want && !what || tell(got === want, what || 'line', JSON.stringify(got.slice(0, 300)) + ' wanted ' + want);
  if (want instanceof RegExp) return tell(want.test(got), what + (/\d us/.test(got) ? ': ' + got.replace(/^-?1 /, '') : ''), JSON.stringify(got.slice(-300)));
  if (want.state) return tell(want.state.test(got) && /unchanged$/.test(got), what, JSON.stringify(got.slice(-300)));
  const m = got.match(/^([^]*?)\n?state (\d+)$/), w = want.node, head = s => s.replace(/^! (\w+): [^]*/, '! $1'); if (!m || m[2] !== '1') return tell(0, what, JSON.stringify(got.slice(-300)) + ' of ' + want.src.slice(0, 200));
  const ls = m[1].split('\n'); let end = ls.slice(w.out.length).join('\n'); end = /^threw /.test(end) ? '! ' + end.slice(6) : '= ' + end;
  const thing = /^= (\[object .*|function[^]*|class[^]*|[^]*=>[^]*)$/, a = head(end).replace(thing, '= [thing]'), b = plain(w.end).replace(/^= \[(object|function)\]$/, '= [thing]');
  if (/nested too deep|too long|call stack/.test(end) && want.src.length > 2000) return tell(1, what);
  tell(ls.slice(0, w.out.length).join('\n') === plain(w.out.join('\n')) && (plain(a) === b || a === '= [thing]' || b === '= [thing]'), what, JSON.stringify([ls.slice(0, 5).join('|').slice(0, 200), end.slice(0, 200)]) + ' not ' + JSON.stringify([w.out.slice(0, 5).join('|').slice(0, 200), b.slice(0, 200)]));
}
module.exports = { judge, lines };
if (require.main === module) (async () => {
  fs.writeFileSync('build/jsinside.bin', data);
  const cpu = process.env.TCG || process.platform !== 'darwin' || process.arch !== 'arm64' ? ['-cpu', 'cortex-a53'] : ['-cpu', 'host', '-accel', 'hvf'];
  const q = spawn('qemu-system-aarch64', ['-M', 'virt', '-m', '512', ...cpu, '-kernel', 'build/virt.img', '-device', 'loader,file=build/jsinside.bin,addr=0x50000000,force-raw=on', '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'], { timeout: process.env.TCG ? 7200000 : 1500000 });
  q.on('exit', (c, sig) => { console.log('FAIL the emulator ended:', c, sig); process.exit(1); });
  process.on('exit', () => q.kill('SIGKILL')); for (const s of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.on(s, () => process.exit(1));
  let got = '', all = ''; q.stdout.on('data', d => { got += d; all += d; }); q.stderr.on('data', d => got += d);
  while (!got.includes('\n')) await sleep(5); await sleep(300);
  for (const [l, want, what] of [['HEX 50000000 PHYS CONSTANT AT..', ''], ...lines]) {
    got = ''; q.stdin.write(l + '\r'); let i = 0; const max = process.env.TCG ? 90000 : 30000, t = Date.now();
    while (!/ ok\r\n$/.test(got) && Date.now() - t < max) { await sleep(2); if (/\?( line \S+ )?\r\n$|fault.*\r\n$/.test(got)) { await sleep(200); if (!/ ok\r\n$/.test(got)) break; } }
    if (Date.now() - t >= max) got += '[no end]';
    if (/cannot be loaded|does not open/.test(got)) { console.log('FAIL no engine:', got.slice(-600)); process.exit(1); }
    judge(got.replace(l, '').replace(/\r/g, '').replace(/ ok\n$/, '').trim(), want, what);
  }
  console.log(good, 'good,', failed ? 'some failed' : 'none failed'); fs.writeFileSync('build/jsinside.log', all); process.exit(failed);
})();
