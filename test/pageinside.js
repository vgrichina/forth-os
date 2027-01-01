#!/usr/bin/env node
// A page behind the wall: web/pageinside.fth on the board of the emulator. Run ./build.sh first. TCG=1: on a Cortex-A53.
// Each page of test/layout is laid out and painted outside, and in a copy of the page mould, which gives it back in tiles:
// the size and every pixel of 360 x 720 have to be the same.
// --mac runs the cooperative CPU fixtures on Apple Silicon. Board-only
// isolation and interrupt tests still require the freestanding kernel.
const fs = require('fs'), { spawn } = require('child_process'); process.chdir(__dirname + '/..');
const macOS = require('../mac/build');
const callbacks = process.argv.includes('--callbacks');
const jsBench = process.argv.indexOf('--js-bench');
const replay = process.argv.indexOf('--wasm-replay');
const bench = jsBench >= 0 || replay >= 0;
const native = callbacks || bench || process.argv.includes('--mac') || !!process.env.WINE_FIXTURE && macOS.enabled;
if (native && !macOS.enabled) throw Error('--mac needs an Apple Silicon Mac and TCG unset');
const { font } = require('./layout.js'), sleep = ms => new Promise(r => setTimeout(r, ms));
const quake = process.env.WINE_QUAKE2 === '1';
const texts = [], add = t => texts.push(Buffer.isBuffer(t) ? t : Buffer.from(t)) - 1, hex = n => '0' + (n >>> 0).toString(16).toUpperCase();
function file(f) {
  const bytes = fs.readFileSync(`web/${f}.fth`);
  return add(native ? Buffer.from(macOS.adapt(f, bytes.toString('latin1')), 'latin1') : bytes);
}
const ENGINE = 'js64 jsheap jsnum jsval jslex jsparse jsrun jscoro jsgen jslib jspre jshost jsmath jstext jsbytes jsjson jsdate jsasync jsmaps jsproxy jsuni jsregexp jsuri jsbig jsintl jsiter js jsmods'.split(' ').map(file);
const WEB = 'url html text letters css rules classes layout grid places get change paint paint64'.split(' ').map(file);
const [URL, HTML, ...INWEB] = 'url html text letters css rules classes layout grid places get change paint paint64 boximage canvas64 path2d canvas2d'.split(' ').map(file);  // what a box has
const DOM = 'wasm waops wadecode domjs dom wabridge'.split(' ').map(file);
const OWNNET = add(fs.readFileSync('web/ownnet.fth')), NETSTUB = add("HEX VARIABLE HOME-OK  0 HOME-OK !  : HOME-HERE HOME-OK ;  VARIABLE 'HOP-OK?  VARIABLE 'DIAL-OK?  VARIABLE 'LINK-OK?  VARIABLE TCP-IP  VARIABLE ROOM-AT  VARIABLE ROOM#  VARIABLE WHY#  VARIABLE HTTP-CODE  : REGION ROOM# ! ROOM-AT ! ;  VARIABLE 'STUB-GET  : GET 'STUB-GET @ EXECUTE ;  : PAGE-URL S\" https://example.org/end\" ;");
const JSIN = add(fs.readFileSync('web/jsinside.fth')), PAGEIN = add(fs.readFileSync('web/pageinside.fth'));
const FONT = add(font(c => c === 32 || c === 160 ? 300 : 300 + c * 7 % 4 * 100)), MONO = add(font(() => 600));
const STUB = add('HEX NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;  : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;\nVARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : PARENT -1 THROW ;  : LOOKUP -1 THROW ;  : FOUND -1 THROW ;  : INCLUDED -1 THROW ;  CREATE VGA FA0 ALLOT  : CRTC 2DROP ;\nVARIABLE POS  VARIABLE ATTR  : AT 50 * + POS ! ;  : PUT DROP ;  : BLANKS 2DROP ;\nCREATE FONT 1000 ALLOT  FONT 1000 ERASE\n');
const names = fs.readdirSync('test/layout').filter(f => f.endsWith('.htm') && (!process.env.ONE || f === process.env.ONE + '.htm')).sort();
const PAGES = names.map(f => add(fs.readFileSync('test/layout/' + f)));
const lines = [], say = (...args) => lines.push(args);
say(': T ( i -- a u ) 8 * AT.. + DUP @ AT.. + SWAP 4 + @ ;  : FILE# T ;  : RESOLVE ;  : FETCH ;', '');
const standaloneAt = lines.length;
const sec=(id,...data)=>[id,data.length,...data];
const first=[1,1,127,32,0,65,1,106,34,1,32,1,106,11]; // (x+1)*2
const second=[0,32,0,4,127,32,1,32,2,16,0,54,2,1,32,1,40,2,1,5,65,7,11,11];
const linkedBytes=[0,97,115,109,1,0,0,0,
  ...sec(1,2,96,1,127,1,127,96,3,127,127,127,1,127),
  ...sec(3,2,0,1), ...sec(5,1,0,1),
  ...sec(7,2,3,114,117,110,0,1,3,109,101,109,2,0),
  ...sec(10,2,first.length,...first,second.length,...second)];
// Exercise the module reader and generated code before loading the page engine.
say(`${hex(DOM[0])} FILE# EVALUATE`, '');
say(`${hex(add(Buffer.from(linkedBytes)))} FILE# 1 WASM-WORD CONSTANT WTEST CREATE WARGS 1 , FFFB , 14 , CREATE WMEM 10000 ALLOT`, '');
say(": WRUN WARGS 3 WMEM 10000 WTEST WASM-RUN . ; WRUN 0 WARGS ! WRUN 1 WARGS ! FFFC WARGS 4 + ! ' WRUN CATCH . WMEM FFFC + @ .", '2A 7 -457 2A', 'standalone Forth Wasm caller, branch and bounds trap');
const hostBody=[0,65,2,32,0,16,0,16,0,106,11]; // 2 + twice(twice(x))
const hostBytes=[0,97,115,109,1,0,0,0,...sec(1,1,96,1,127,1,127),
  ...sec(2,1,1,104,1,102,0,0),...sec(3,1,0),...sec(7,1,3,114,117,110,0,1),...sec(10,1,hostBody.length,...hostBody)];
say(`${hex(add(Buffer.from(hostBytes)))} FILE# 1 WASM-WORD CONSTANT WHOST`, '');
say(": TEST-HOST DUP IF -458 THROW THEN DROP 1 = 0= IF -459 THROW THEN @ DUP + ; A WARGS ! WARGS 1 0 0 WHOST ' TEST-HOST WASM-HOST-RUN .", '2A', 'two explicit host calls resume native code with live operands');
// Return -1 for negative n, otherwise leave 7 under a block/loop summing n..1.
// The second function loops forever to check the standalone instruction budget.
const loopBytes=[0,97,115,109,1,0,0,0,...sec(1,2,96,1,127,1,127,96,0,0),
  ...sec(3,2,0,1),...sec(7,2,3,114,117,110,0,0,4,115,112,105,110,0,1),
  ...sec(10,2,47,1,1,127,32,0,65,0,72,4,64,65,127,15,11,65,7,2,64,3,64,32,0,69,13,1,
    32,0,32,1,106,33,1,32,0,65,1,107,33,0,12,0,11,11,32,1,106,11,7,0,3,64,12,0,11,11)];
// A mutable global starts at 3, each iteration adds a constant global of 2.
const globalBytes=[0,97,115,109,1,0,0,0,1,10,2,96,1,127,1,127,96,0,1,127,3,3,2,0,1,6,11,2,127,1,65,3,11,127,0,65,2,11,7,13,2,3,114,117,110,0,0,3,103,101,116,0,1,10,30,2,23,0,3,64,35,0,35,1,106,36,0,32,0,65,1,107,34,0,13,0,11,35,0,11,4,0,35,0,11];
const loopFile=hex(add(Buffer.from(loopBytes))), globalFile=hex(add(Buffer.from(globalBytes)));
// Carry -1 across a switch with repeated labels, then count down via a
// backwards table branch long enough to cross the native watchdog.
// Sign-extend 255 to -1 and 32768 to -32768 in the two functions.
const choose=[0,2,127,2,127,65,255,1,192,32,0,14,3,0,1,0,2,11,65,1,106,11,65,2,106,11];
const countdown=[0,2,64,3,64,32,0,65,1,107,34,0,69,14,1,0,1,11,11,65,128,128,2,193,11];
const tableBytes=[0,97,115,109,1,0,0,0,...sec(1,1,96,1,127,1,127),...sec(3,2,0,0),
  ...sec(7,1,3,114,117,110,0,0),...sec(10,2,choose.length,...choose,countdown.length,...countdown)];
new WebAssembly.Module(new Uint8Array(tableBytes));
const tableFile=hex(add(Buffer.from(tableBytes)));
say(`${tableFile} FILE# 0 WASM-WORD CONSTANT WCASE ${tableFile} FILE# 1 WASM-WORD CONSTANT WCOUNT`, '');
say(': WCHOOSE WARGS ! WARGS 1 0 0 WCASE WASM-RUN . ; 0 WCHOOSE 1 WCHOOSE 2 WCHOOSE 3 WCHOOSE -1 WCHOOSE 1001 WARGS ! WARGS 1 0 0 WCOUNT WASM-RUN .',
  '2 1 2 -1 -1 -8000', 'native br_table with repeated, default, return and loop targets');
say(`${loopFile} FILE# 0 WASM-WORD CONSTANT WLOOP ${loopFile} FILE# 1 WASM-WORD CONSTANT WSPIN`, '');
say(": WSUM WARGS ! WARGS 1 0 0 WLOOP WASM-RUN . ; : WFOREVER 0 0 0 0 WSPIN WASM-RUN DROP ; 1000 WSUM -1 WSUM ' WFOREVER CATCH . 0 WSUM",
  '800807 -1 -458 7', 'native loop preserves a live register, returns early and stops runaway code');
say(`${globalFile} FILE# WASM-INSTANCE CONSTANT WINST WINST 0 WASM-FUNCTION CONSTANT WADD WINST 1 WASM-FUNCTION CONSTANT WREAD ${globalFile} FILE# 1 WASM-WORD CONSTANT WOTHER`, '');
say('1001 WARGS ! WARGS 1 0 0 WADD WASM-RUN . 0 0 0 0 WREAD WASM-RUN . 0 0 0 0 WOTHER WASM-RUN .',
  '2005 2005 3', 'two compiled words share i32 globals within one instance only');
// Exercise the generated ARM instructions directly, without interpreter fallback.
const divBodies=[109,110,111,112].flatMap(op=>[7,0,32,0,32,1,op,11]);
const divBytes=[0,97,115,109,1,0,0,0,...sec(1,1,96,2,127,127,1,127),
  ...sec(3,4,0,0,0,0),...sec(7,4,1,97,0,0,1,98,0,1,1,99,0,2,1,100,0,3),...sec(10,4,...divBodies)];
new WebAssembly.Module(new Uint8Array(divBytes));
const divFile=hex(add(Buffer.from(divBytes)));
say(`${divFile} FILE# WASM-INSTANCE CONSTANT DIVMOD-I CREATE DIVMOD-XT 4 ALLOT`, '');
say(': DIVMOD-RUN WARGS 2 0 0 DIVMOD-XT @ WASM-RUN . ; : DIVMOD-TEST DIVMOD-I SWAP WASM-FUNCTION DIVMOD-XT ! 0 WARGS 4 + ! [\'] DIVMOD-RUN CATCH . -7 WARGS ! 3 WARGS 4 + ! DIVMOD-RUN ;', '');
say('0 DIVMOD-TEST 1 DIVMOD-TEST 2 DIVMOD-TEST 3 DIVMOD-TEST',
  '-457 -2 -457 55555553 -457 -1 -457 0', 'native signed and unsigned division and remainder recover after zero divisors');
say("80000000 WARGS ! -1 WARGS 4 + ! DIVMOD-I 0 WASM-FUNCTION DIVMOD-XT ! ' DIVMOD-RUN CATCH . DIVMOD-I 2 WASM-FUNCTION DIVMOD-XT ! DIVMOD-RUN",
  '-457 0', 'INT_MIN divided by -1 traps but the remainder is zero');
// A clean Forth process with its own sparse memory and no page engine.
const runtime=[DOM[0],DOM[1],file('waread'),file('wadecode'),file('warun')];
say('VARIABLE WBX : W> WBX @ DUP >R TELL-INSIDE 0= IF -459 THROW THEN R> AWAIT-INSIDE 1 = 0= IF -459 THROW THEN ;','');
say('2D000000 BROWSER-INSIDE WBX ! S" HEX" W>', '');
for(const part of runtime)say(`${hex(part)} FILE# W>`,'');
const inner=(text,want='',name)=>say(`${hex(add(text))} FILE# W>`,want,name);
function upload(bytes,dest){
  const id=hex(add(bytes));
  say(`${id} FILE# ${dest} SWAP WBX @ >BOX .`,'-1');
  return hex(bytes.length);
}
const linkLen=upload(Buffer.from(linkedBytes),'3000000');
inner(`3000000 ${linkLen} D000000 20000000 WASM-OPEN : CALL-RUN S" run" WASM-CALL WASM-RESULT . ;`);
inner('1 WASM-ARG FFFB WASM-ARG 14 WASM-ARG CALL-RUN WR-COMPILED @ .', '2A 1', 'Forth export calls a compiled function without JS');
inner("1 WASM-ARG FFFC WASM-ARG 14 WASM-ARG ' CALL-RUN CATCH . 0 WASM-ARG 0 WASM-ARG 0 WASM-ARG CALL-RUN", '-457 7', 'Forth Wasm recovers from a nested bounds trap');
const hostLen=upload(Buffer.from(hostBytes),'3100000');
inner(`3100000 ${hostLen} 0 0 WASM-OPEN : TWICE 2DROP NIP DUP @ 2* SWAP ! ; ' TWICE 'WASM-HOST ! A WASM-ARG CALL-RUN`,'2A','Forth imports receive raw slots');
// Grow by one page, copy a passive byte (65), double it through table[0],
// then add memory.size. The second call traps on the dropped data segment.
const growBytes=[0,97,115,109,1,0,0,0,1,10,2,96,1,127,1,127,96,0,1,127,3,3,2,0,1,4,4,1,112,0,1,5,3,1,0,1,7,7,1,3,114,117,110,0,1,9,7,1,0,65,0,11,1,0,12,1,1,10,47,2,7,0,32,0,65,2,108,11,37,0,65,1,64,0,26,65,128,128,4,65,0,65,1,252,8,0,0,252,9,0,65,128,128,4,45,0,0,65,0,17,0,0,63,0,106,11,11,4,1,1,1,65];
const growLen=upload(Buffer.from(growBytes),'3200000');
inner(`3200000 ${growLen} D000000 20000000 WASM-OPEN WASM: run run WASM-RESULT . ' run CATCH .`,'84 -457','named Forth word grows memory and calls through the Wasm table');
// Alternate direct and indirect tail calls for twice the spill stack depth.
const recur=[0,32,0,69,4,64,65,42,15,11,32,0,65,1,107,18,1,11];
const bounce=[0,32,0,65,0,19,0,0,11];
const tailBytes=[0,97,115,109,1,0,0,0,...sec(1,1,96,1,127,1,127),
  ...sec(3,2,0,0),...sec(4,1,112,0,1),...sec(7,1,3,114,117,110,0,1),
  ...sec(9,1,0,65,0,11,1,0),...sec(10,2,recur.length,...recur,bounce.length,...bounce)];
const tailLen=upload(Buffer.from(tailBytes),'3300000');
inner(`3300000 ${tailLen} 0 0 WASM-OPEN 200 WASM-ARG CALL-RUN`,'2A','standalone direct and indirect tail calls reuse frames');
say('WBX @ KILL-INSIDE','');
if(process.env.WINE_WASM && process.env.WINE_EXE){
  say('2D000000 BROWSER-INSIDE WBX ! S" HEX" W>', '');
  for(const part of [...runtime,file('wine')])say(`${hex(part)} FILE# W>`,'');
  const mod=fs.readFileSync(process.env.WINE_WASM), app=fs.readFileSync(process.env.WINE_EXE);
  const len=upload(mod,'3000000'), exeLen=upload(app,'4000000');
  const memory=new WebAssembly.Memory({initial:8192,maximum:8192,shared:true});
  const ref=new WebAssembly.Module(mod), host={memory};
  for(const imp of WebAssembly.Module.imports(ref))if(imp.kind==='function')host[imp.name]=()=>0;
  const e=new WebAssembly.Instance(ref,{host}).exports;
  new Uint8Array(memory.buffer).set(app,e.get_staging());
  const hx=n=>n.toString(16).toUpperCase();
  inner(`3000000 ${len} D000000 20000000 WASM-OPEN 4000000 ${exeLen} WINE-PE`,hx(e.load_pe(app.length)),'standalone Wine PE entry point');
  if(process.env.WINE_NOTEPAD){
    say(`${hex(file('winedit'))} FILE# W>`,'');
    inner('WE-START WE-FOCUS @ 0= .','0','standalone Wine creates the Notepad edit control');
    inner('S" Forth!" WE-TYPE 8 WE-KEY WE-READ TYPE','Forth','Notepad accepts text and backspace through Forth');
  } else {
    e.init_dx_com_thunks();
    for(const n of [1,127]){
      e.run(n);
      inner(hx(n)+' WINE-STEP',[e.get_eip(),e.get_esp(),e.get_eax(),e.get_ecx(),e.get_edx()].map(hx).join(' '),'standalone Wine registers after '+n+' more blocks');
    }
  }
  say('WBX @ KILL-INSIDE','');
}
if (callbacks || bench || quake || (native && process.env.WINE_FIXTURE)) lines.length = standaloneAt;
// The standalone native compiler and test words fill most of the boot
// dictionary. Keep the page protocol in its own room, below the outside
// renderer at 2D00000, so those two dictionaries stay live together.
say('2C00000 DP !', '');
say(`VARIABLE X ${hex(STUB)} T EVALUATE HEX ${hex(URL)} T EVALUATE HEX ${hex(JSIN)} T EVALUATE`, '');
say(`${hex(NETSTUB)} T EVALUATE ${hex(OWNNET)} T EVALUATE ${hex(PAGEIN)} T EVALUATE`, '');
say(`: TEXT1> ( box -- ) X ! ${ENGINE.slice(0, 12).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ;`, '');
say(`: TEXT2> ( box -- ) TEXT1> ${ENGINE.slice(12, 24).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ;`, '');   // a line has room for a dozen
say(`: TEXT> ( box -- ) TEXT2> ${ENGINE.slice(24).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ; ' TEXT> 'ENGINE-TEXT !`, '');
say(`: WEB1> ( box -- ) DUP X ! NO-DISK ${hex(URL)} T X @ GIVE ${hex(HTML)} T X @ GIVE ${INWEB.slice(0, 6).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ;`, '');
say(`: WEB> ( box -- ) WEB1> ${INWEB.slice(6).map(i => `${hex(i)} T X @ GIVE`).join(' ')} ; ' WEB> 'PAGE-TEXT !`, '');
say(`: CANVAS> ( box -- ) X ! ${hex(file('domcanvas'))} T X @ GIVE ; ' CANVAS> 'CANVAS-TEXT !`, '');
say(`: DOM> ( box -- ) X ! ${[file('jsarm'), ...DOM].map(i => `${hex(i)} T X @ GIVE`).join(' ')} ; ' DOM> 'DOM-TEXT !`, '');
function kernelScript() {
  const [samples, minMs] = process.argv.slice(jsBench + 1).map(Number);
  if (!Number.isInteger(samples) || samples < 3 || samples > 31 ||
      !Number.isInteger(minMs) || minMs < 5 || minMs > 200)
    throw Error('Use --js-bench SAMPLES MIN_MS with the JS benchmark settings');
  const fixture = fs.readFileSync('tools/js-bench/kernels.js', 'utf8');
  return `globalThis.JS_BENCH_OPTIONS = ${JSON.stringify({samples, minMs})};\n${fixture}`;
}
if (bench) {
  const script = add(replay >= 0 ? fs.readFileSync(process.argv[replay + 1]) : kernelScript());
  const page = add('<!doctype html><title>JS benchmark</title>');
  say('HEX VARIABLE BENCH-PAGE 1D4C0 PAGE-TIME ! PAGE-BOX BENCH-PAGE ! ' +
      `S" https://example.invalid/bench/" BENCH-PAGE @ PAGE-ADDRESS! . ${hex(page)} FILE# 1 168 BENCH-PAGE @ SHOW-INSIDE . ` +
      'BENCH-PAGE @ WAKE-PAGE . S" HEX 1D4C0 SPENT !" BENCH-PAGE @ GIVE', '-1 -1 -1', 'fresh JS benchmark page');
  if (replay >= 0) {
    say(`${hex(script)} FILE# BENCH-PAGE @ SCRIPT> . CR ." WB " ` +
        'S" HEX WB-RUNS @ U. WB-CHAINS @ U. WB-HOSTS @ U. ERRS @ U." BENCH-PAGE @ GIVE BENCH-PAGE @ KILL-INSIDE',
        /^WINEBENCH \{[^\n]+\}\s+-1\s+WB [0-9A-F]+ [0-9A-F]+ 0 0$/, 'Wasm replay');
  } else say(`${hex(script)} FILE# BENCH-PAGE @ SCRIPT> . BENCH-PAGE @ KILL-INSIDE`,
      /^JSBENCH \{[^\n]+\}\s+-1$/, 'JavaScript kernels');
} else if (callbacks) {
  require('../tools/wasm-bench/callbacks.js')({ add, say, hex });
} else if (quake) {
  // The WebGL driver and its host compiler tables occupy the larger room.
  say('2D00000 DP !', '');
  require('./wine-quake.js')({ add, say, hex, file });
  require('./wine-home.js')({ add, say, hex });
} else if (native && process.env.WINE_FIXTURE) {
  say('VARIABLE P1 : MENU-TURNS 8 FOR 0 0 0 P1 @ INPUT> DROP NEXT ;', '');
  require('./wine-home.js')({ add, say, hex });
} else {
// TICKS is an unsigned counter. Building the page template under TCG
// can take more than 2^31 ticks on a busy host.
say(': TIMED ( xt -- ) TICKS >R EXECUTE TICKS R> - F4240 UM* HZ UM/MOD NIP DECIMAL U. HEX ." us" ;', '');
say(": MADE PAGE-MOULD BOX? . ; ' MADE TIMED", /^-1 \d+ us$/, 'the page mould: html .. paint64 and the engine, loaded and opened inside');
say(`${hex(FONT)} T 0 FONT-INSIDE . ${hex(MONO)} T 2 FONT-INSIDE .`, '-1 -1', 'two fonts go into the mould');
say("VARIABLE PB  : COPY PAGE-BOX PB ! ; ' COPY TIMED  PB @ KILL-INSIDE", /^\d+ us$/, 'a copy of it');
say(`COPY S" 'TRANSLATE @ 0= 0= ." PB @ GIVE PB @ KILL-INSIDE`, '-1',
  'the isolated page uses the ARM64 JavaScript translator');
const formValidityPage = add('<!doctype html><form><fieldset><input id="active" required><input id="disabled" required disabled></fieldset></form><script>0</script>');
const formValidity = add(`(() => {
  const form = document.querySelector('form'), fieldset = document.querySelector('fieldset');
  const active = document.getElementById('active'), disabled = document.getElementById('disabled');
  const result = () => [document.querySelectorAll(':invalid').length, document.querySelectorAll('input:valid').length,
    form.matches(':invalid'), fieldset.matches(':invalid'), disabled.matches(':valid,:invalid')].join(',');
  const before = result();
  active.value = 'ready';
  return before + '|' + result();
})()`);
say(`PAGE-BOX PB ! ${hex(formValidityPage)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(formValidity)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^-1 -1\s+3,0,true,true,false\|0,1,false,false,false\s+-1$/, 'the isolated page updates form and control validity selectors');
const ZERO_TEST = add(`HEX CREATE ZERO-CANARY 40 ALLOT
: ZERO-CHECK ( n -- ok )
  40 FOR A5 ZERO-CANARY R@ 1- + C! NEXT
  ZERO-CANARY 3 + OVER JS-ZERO 3 +
  40 FOR R@ 1- 3 U< 0= R@ 1- 2PICK U< AND IF 0 ELSE A5 THEN
    ZERO-CANARY R@ 1- + C@ <> IF R> 2DROP 0 EXIT THEN
  NEXT DROP -1 ;
: TEST-ZERO 22 FOR R@ 1- ZERO-CHECK 0= IF R> DROP 0 EXIT THEN NEXT -1 ;
TEST-ZERO .`);
say(`COPY ${hex(ZERO_TEST)} FILE# PB @ GIVE PB @ KILL-INSIDE`, '-1',
  'compiler scratch clearing handles unaligned spans and all short tails');
const RAM_TEST = add(`HEX
CREATE RAM-OLD 0C0 ALLOT CREATE RAM-NEW 0C0 ALLOT
: RESET-RAM 0C0 FOR R@ RAM-OLD R@ 1- + C! R@ RAM-NEW R@ 1- + C! NEXT ;
: RAM-SAME? 0C0 FOR RAM-OLD R@ 1- + C@ RAM-NEW R@ 1- + C@ <> IF R> DROP 0 EXIT THEN NEXT -1 ;
VARIABLE RAM-SOURCE VARIABLE RAM-DESTINATION VARIABLE RAM-N
: COPY-CASE ( source destination n -- ok )
  RAM-N ! RAM-DESTINATION ! RAM-SOURCE ! RESET-RAM
  RAM-OLD RAM-SOURCE @ + RAM-OLD RAM-DESTINATION @ + RAM-N @ MOVE
  RAM-NEW RAM-SOURCE @ + RAM-NEW RAM-DESTINATION @ + RAM-N @ RAM-MOVE RAM-SAME? ;
: CLEAR-CASE ( n -- ok ) RESET-RAM RAM-OLD 3 + OVER ERASE RAM-NEW 3 + SWAP RAM-ERASE RAM-SAME? ;
: TEST-RAM 81 FOR
  1 2 R@ 1- COPY-CASE 2 1 R@ 1- COPY-CASE AND
  3 3 R@ 1- COPY-CASE AND 1 30 R@ 1- COPY-CASE AND
  1 3F R@ 1- COPY-CASE AND R@ 1- CLEAR-CASE AND 0= IF R> DROP 0 EXIT THEN
  NEXT -1 ;
TEST-RAM .`);
say(`COPY ${hex(RAM_TEST)} FILE# PB @ GIVE PB @ KILL-INSIDE`, '-1',
  'RAM bulk operations match byte loops for aliasing, overlap, unaligned addresses and lengths');

const KEY_TEST = add(`HEX
CREATE S-JA A0 ALLOT CREATE S-JB A0 ALLOT CREATE T-JK 50 ALLOT
: SAME-CHECK ( -- f ) S-JA S-JB JS-SAME S-JB S-JA JS-SAME AND ;
: HASH-CHECK ( s -- f )
  0 OVER 8 + ! DUP FLAT-HASH 0 2PICK 8 + ! OVER JS-HASH OVER = >R SWAP JS-HASH = R> AND ;
: TEXT-CHECK ( len a-width b-width -- f )
  S-JB ! S-JA ! DUP S-JA 4 + ! DUP S-JB 4 + !
  DUP FOR R@ 1- DUP 2D * 9F + FF AND S-JA C@ S-JB C@ AND 2 = IF D800 OR THEN DUP S-JB 3PICK CHAR! S-JA ROT CHAR! NEXT
  SAME-CHECK S-JA HASH-CHECK AND S-JB HASH-CHECK AND
  S-JA 8 + @ S-JB 8 + @ = AND SWAP ?DUP IF
    1- DUP S-JB SWAP CHAR@ S-JB C@ 1 = IF 1 ELSE 100 THEN XOR S-JB ROT CHAR!
    SAME-CHECK 0= AND S-JB HASH-CHECK AND
  THEN ;
: T-BUCKET ( key offset -- addr ) >R KSPREAD R> + 7 AND 8 * T-JK 10 + + ;
: KEY-CHECK ( key -- f )
  8 T-JK 4 + ! 8 FOR 2 T-JK 8 + R@ 8 * + ! NEXT
  0 OVER 7 T-BUCKET ! DUP T-JK JS-KFIND OVER T-JK KEY-PROBE = >R
  DUP OVER 5 T-BUCKET ! DUP T-JK JS-KFIND SWAP T-JK KEY-PROBE = R> AND ;
: KEY-TEST
  -1 42 FOR R@ 1- 1 1 TEXT-CHECK AND R@ 1- 1 2 TEXT-CHECK AND R@ 1- 2 2 TEXT-CHECK AND NEXT
  100 FOR R@ 12345679 * KEY-CHECK AND NEXT . ;
KEY-TEST`);
say(`COPY ${hex(KEY_TEST)} FILE# PB @ GIVE PB @ KILL-INSIDE`, '-1',
  'ARM key probes, tombstones, wraparound, Latin-1 and UTF-16 agree with Forth');
say(`COPY S" HEX FC . 6A ' WD-OP CATCH ." PB @ GIVE PB @ KILL-INSIDE`, 'FC 0',
  'private compiler names stay hidden when the Wasm decoder compiles its opcode range');
// outside: the same files as in a box, where the browser's are on the phone; the same fonts
say('2D00000 DP !', ''); for (const i of [STUB, ...WEB]) say(`${hex(i)} FILE# EVALUATE HEX`, '');
say(`${hex(FONT)} FILE# 0 FONT+ . ${hex(MONO)} FILE# 2 FONT+ .`, '-1 -1');
const DEFS = add(`HEX
3400000 CONSTANT OURS  3600000 CONSTANT THEIRS  VARIABLE TX  VARIABLE TY  VARIABLE TOK  : TW ( -- w ) 168 TX @ - 78 MIN ;  : TH ( -- h ) 2D0 TY @ - 64 MIN ;
: TILES ( -- ok? ) -1 TOK !  0 TY ! BEGIN TY @ 2D0 < WHILE  0 TX ! BEGIN TX @ 168 < WHILE  TX @ TY @ TW TH  TY @ 5A0 * TX @ 4 * + THEIRS +  5A0 PB @ TILE> TOK @ AND TOK !  78 TX +! REPEAT  64 TY +! REPEAT  TOK @ ;
: DIFF ( -- n ) 0 3F480 FOR R@ 1- 4 * DUP OURS + @ SWAP THEIRS + @ = 0= - NEXT ;  : INK ( -- n ) 0 3F480 FOR R@ 1- 4 * OURS + @ FFFFFFFF = 0= - NEXT ;  : US ( t -- ) TICKS SWAP - HZ F4240 / / DECIMAL . HEX ;
: ONE ( i -- ) THEIRS FD200 ERASE  DUP FILE# PARSE 1 ZOOM ! 168 LAYOUT  OURS 5A0 168 2D0 0 0 PAINT-TO  PAGE-W PAGE-H ROT  PAGE-BOX PB !  TICKS >R  FILE# 1 168 PB @ SHOW-INSIDE ." shown " .  R> US  TICKS >R TILES ." tiles " .  R> US  PB @ PAGE-SIZE ROT = ." same height " .  = ." same width " .  ." ink " INK DECIMAL . HEX ." differ " DIFF .  PB @ KILL-INSIDE ;
`);
say(`${hex(DEFS)} FILE# EVALUATE`, '');
PAGES.forEach((p, i) => say(`${hex(p)} ONE`, /^shown -1 \d+ tiles -1 \d+ same height -1 same width -1 ink \d+ differ 0$/, names[i]));
const literalIncludes = add(`(() => {
  const plain = x => ['alpha', 'beta'].includes(x);
  if (!plain('alpha') || plain('z') || plain(new String('alpha'))) return false;
  const d = Object.getOwnPropertyDescriptor(Array.prototype, 'includes');
  const first = [];
  let order = '';
  Object.defineProperty(globalThis, 'literalIncludeArg', { configurable: true, get() {
    order += 'arg;';
    return 'alpha';
  } });
  const withArg = () => ['alpha', 'beta'].includes(literalIncludeArg);
  try {
    if (!withArg() || order !== 'arg;') return false;
    order = '';
    Object.defineProperty(Array.prototype, 'includes', { configurable: true, get() {
      order += 'lookup;';
      return function(x) {
        order += 'call;';
        if (this.length !== 2 || x !== 'alpha') return false;
        first.push(this);
        this[0] = 'changed';
        return true;
      };
    } });
    if (!withArg() || !withArg()) return false;
    if (order !== 'lookup;arg;call;lookup;arg;call;' || first[0] === first[1]) return false;
    Object.defineProperty(Array.prototype, 'includes', d);
    order = '';
    Object.defineProperty(globalThis, 'literalIncludeArg', { configurable: true, get() {
      Object.defineProperty(Array.prototype, 'includes', { configurable: true, value() { return false; } });
      return 'beta';
    } });
    return withArg() && !withArg();
  } finally {
    Object.defineProperty(Array.prototype, 'includes', d);
    delete globalThis.literalIncludeArg;
  }
})()`);
say(`PAGE-BOX PB ! ${hex(literalIncludes)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^true\s+-1$/, 'constant literal includes respects overrides, argument order and fresh fallback receivers');

const virtualApply = add(`(() => {
  const obj = { marker: 10 };
  function target(a,b) {
    return [this.marker,a,b,arguments.length,new.target].join('|');
  }
  function f(fn, ...xs) { return fn.apply(obj,xs); }
  if (f(target)!=='10|||0|' || f(target,3)!=='10|3||1|' ||
      f(target,3,7)!=='10|3|7|2|' || f(target,3,7,9)!=='10|3|7|3|') return false;
  let retained, calls=0;
  Object.defineProperty(target,'apply',{configurable:true,get(){
    calls++; f((a,b)=>a+b,8,9);
    return function(self,xs){ if(this!==target || self!==obj) throw 42;
      retained=xs; return xs[0]*10+xs[1]; };
  }});
  if(f(target,3,7)!==37 || calls!==1 || retained.length!==2 || retained[1]!==7)return false;
  delete target.apply;
  const fn=(...xs)=>{ const a=xs; xs.push(5); return a===xs&&xs[0]===5; };
  const replace=(...xs)=>{xs=[11];return target.apply(obj,xs);};
  const capture=(...xs)=>()=>xs;
  function withArgs(a,...xs){return xs.length*10+arguments.length;}
  if(withArgs(1,2,3)!==23)return false;
  function Construct(...xs){ this.v=target.apply(obj,xs); this.ctor=new.target; }
  const item=new Construct(3,7);
  if (!fn() || replace()!=='10|11||1|' || capture(4)()[0]!==4 || item.ctor!==Construct || item.v!=='10|3|7|2|') return false;
  const g=(a=4,...xs)=>a+xs.length;
  if(g()!==4 || g(10,1,2)!==12)return false;
  const proxy=new Proxy(target,{apply(t,self,xs){return self.marker+xs[0];}});
  if(f(proxy,4)!==14 || f(target.bind({marker:20}),4)!=='20|4||1|')return false;
  try { f(()=>{ throw 73; },1,2); return false; }
  catch(e) { if(e!==73)return false; }
  const order=[];
  function lookup(fn,...xs){ return fn.apply((order.push('this'),obj),xs); }
  Object.defineProperty(target,'apply',{configurable:true,get(){
    order.push('lookup'); return Function.prototype.apply;
  }});
  if(lookup(target,3)!=='10|3||1|' || order.join(',')!=='lookup,this')return false;
  delete target.apply;
  const opt=(fn,...xs)=>fn?.apply(obj,xs);
  if(opt(null)!==undefined || opt(target,3)!=='10|3||1|')return false;
  globalThis.virtualApplyAfterGC=()=>retained.length===2 && f(target,2,5)==='10|2|5|2|';
  return true;
})()`);
const virtualApplyAfterGC=add('virtualApplyAfterGC()');
say(`PAGE-BOX PB ! ${hex(virtualApply)} FILE# PB @ SCRIPT> . S" COLLECT" PB @ GIVE ${hex(virtualApplyAfterGC)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^true\s+-1 true\s+-1$/, 'small rest forwarding preserves apply lookup, escape, reentry and constructor semantics');

const R = add('console.log(Math.random() + 1); 1 + 1');
say(`PAGE-BOX PB ! ${hex(PAGES[0])} FILE# 1 168 PB @ SHOW-INSIDE . THEIRS FD200 ERASE 0 0 168 2D0 THEIRS 5A0 PB @ TILE> . THEIRS OURS FD200 MOVE THEIRS FD200 ERASE TILES . DIFF . PB @ KILL-INSIDE`, '-1 -1 -1 0', 'packed full-width copy and subtiles with row stride agree');
const small = add('21 + 21');
const sharedNames = add(`(() => {
  const proto = { coin: 7 }, o = Object.create(proto);
  const old = o.coin;
  o.coin = 42;
  return old === 7 && o.coin === 42 && proto.coin === 7 && coin === 13;
})()`);
const globalCoin = add('var coin=13;0');
say('PAGE-BOX PB ! S" HEX : HALF-FULL BEGIN IC> @ IC0 @ - IC-END @ IC0 @ - 1 RSHIFT U< WHILE 1 OWN-IC DROP REPEAT ; HALF-FULL" PB @ GIVE', '');
say(`${hex(globalCoin)} FILE# PB @ SCRIPT> . ${hex(sharedNames)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^0\s+-1 true\s+-1$/, 'shared caches distinguish inherited reads, own writes and globals');
const layers = add('<!doctype html><style>#cover{pointer-events:none}#btn{pointer-events:auto}</style><canvas id=screen style="position:absolute;left:0;top:0;width:200px;height:200px"></canvas><div id=cover style="position:absolute;left:0;top:0;width:200px;height:200px"><div id=pass style="width:100px;height:50px;text-decoration:underline"></div><div id=btn style="width:100px;height:50px"></div></div>');
const through = add(`[getComputedStyle(document.getElementById('pass')).pointerEvents,document.elementFromPoint(20,20).id,document.elementFromPoint(20,70).id].join(',')`);
say(`PAGE-BOX PB ! ${hex(layers)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(through)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^-1 -1 none,screen,btn\s+-1$/, 'pointer-events passes through an inherited overlay and allows an interactive child');
const hitLayers = '<div id=under style="width:160px;height:160px"></div><canvas id=over style="position:absolute;top:0;left:0;width:160px;height:160px"></canvas>';
const hitPage = add('<!doctype html><body style="margin:0">'+hitLayers);
const hitCheck = add(`(() => {
  const el=document.getElementById('over'), at=()=>document.elementFromPoint(20,20).id;
  const a = [at()];
  el.style.pointerEvents='none';
  a.push(at(),getComputedStyle(el).pointerEvents,el.offsetWidth);
  el.style.pointerEvents='';
  a.push(at(),getComputedStyle(el).pointerEvents);
  return a.join();
})()`);
say(`PAGE-BOX PB ! ${hex(hitPage)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . S" D-UPDATE VARIABLE LAID-BEFORE LAYOUTS @ LAID-BEFORE !" PB @ GIVE`, '-1 -1');
say(`${hex(hitCheck)} FILE# PB @ SCRIPT> . S" LAYOUTS @ LAID-BEFORE @ = ." PB @ GIVE PB @ KILL-INSIDE`,
  /^over,under,none,160,over,auto\s+-1 -1$/, 'temporary pointer transparency on a leaf avoids another layout');
const hitPriority = add('<!doctype html><style>#over{pointer-events:auto!important}</style><body style="margin:0">'+hitLayers);
say(`PAGE-BOX PB ! ${hex(hitPriority)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(hitCheck)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^-1 -1 over,over,auto,160,over,auto\s+-1$/, 'important pointer rules retain priority over temporary inline styles');
const hitSelector = add('<!doctype html><style>#over[style*="pointer-events"]{width:80px!important}</style><body style="margin:0">'+hitLayers);
say(`PAGE-BOX PB ! ${hex(hitSelector)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(hitCheck)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^-1 -1 over,under,none,80,over,auto\s+-1$/, 'style selectors can still resize a pointer-transparent leaf');
for (const slow of [0, 1]) {
  say(`PAGE-BOX PB ! S" HEX ${slow} NO-FAST ! 4 NEW-VALUES VARIABLE L L ! 72 %STR L @ 8 + V! HEAP0 @ 1+ %OBJ L @ 10 + V! HEAP# @ >PAGE %MINE L @ 18 + V!" PB @ GIVE`, '');
  say('S" 10 %RAW ALLOC DUP %MINE L @ 20 + V! L @ MARK DRAIN @ 100 AND 0<> ." PB @ GIVE PB @ KILL-INSIDE', '-1',
    `${slow ? 'Forth' : 'ARM64'} collector skips invalid addresses and marks the next child`);
}
say(`PAGE-BOX PB ! S" VARIABLE SAVED-END CODE-END @ SAVED-END ! CODE> @ 14 + CODE-END !" PB @ GIVE ${hex(small)} FILE# PB @ SCRIPT> . S" SAVED-END @ CODE-END !" PB @ GIVE ${hex(small)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`, /too much code[\s\S]*42\s+-1$/, 'exhausted code space reports a JS error and the next compilation recovers');
say(`VARIABLE P1  VARIABLE P2  PAGE-BOX P1 !  PAGE-BOX P2 !  ${hex(R)} FILE# P1 @ SCRIPT> . ${hex(R)} FILE# P2 @ SCRIPT> .  P1 @ KILL-INSIDE  P2 @ KILL-INSIDE`, /^1\.\d+\s+2\s*-1\s+1\.\d+\s+2\s*-1$/, 'a script in each of two pages: what it prints comes out, Math.random differs', s => { const r = s.match(/1\.\d+/g); return r && r[0] !== r[1]; });
const DPAGE = add('<!doctype html><title>Boxed</title><p id=a>one</p><script>console.log("script", document.title); document.getElementById("a").textContent = "two"; addEventListener("keydown", e => console.log("key", e.key)); document.getElementById("a").addEventListener("click", e => e.target.textContent = "tapped"); setTimeout(() => console.log("later"), 0)</script>');
const DQ = add('document.getElementById("a").textContent + " " + document.querySelectorAll("p").length + " " + innerWidth');
const WASM = add(`(() => {
  let limited = false;
  try { __wasmBuffer(8193); } catch (e) { limited = e instanceof RangeError; }
  const b = __wasmBuffer(8192), n = b.byteLength, a = new Uint8Array(b), d = new DataView(b);
  const zero = a[0] === 0 && a[n - 1] === 0;
  a[n - 1] = 71; d.setUint32(4094, 0x12345678, true);
  let bounded = false, single = false;
  try { new Uint32Array(b, 0, 0x40000000); } catch (e) { bounded = e instanceof RangeError; }
  try { __wasmBuffer(1); } catch (e) { single = e instanceof RangeError; }
  return [b instanceof ArrayBuffer, n, a.length, zero, d.getUint8(n - 1), d.getUint32(4094, true), bounded, single, limited].join(" ");
})()`);
const WB = add('<!doctype html><script>0</script>');
// Hold existing JS allocations and the chunks of a download while reserving
// a contiguous result. Touch the ends only, so this also runs in small VMs.
say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . S" HEX : RESERVE DUP LARGE DUP 5A SWAP C! + 1- A5 SWAP C! ;" PB @ GIVE`, '-1 -1');
say('S" 6000000 RESERVE A00000 RESERVE A00000 RESERVE A00000 RESERVE 2000000 RESERVE 2000000 RESERVE WASM-AT @ . WASM-END @ . CANVAS-AT @ . MEMORY + . ERRS @ ." PB @ GIVE PB @ KILL-INSIDE',
  '1A000000 3A000000 3A000000 3C000000 0', 'page heap fits chunked assets and their contiguous copies next to sparse Wasm and canvases');
require('./wasm-stack.js')({ add, say, hex, WB, linkedBytes, growBytes, tailBytes });
const fullCanvas = add(`(() => {
  const src = new OffscreenCanvas(400,658), c = src.getContext('2d');
  c.fillStyle='#00ff00'; c.fillRect(0,0,400,658);
  const dst = document.createElement('canvas');
  dst.width=1080; dst.height=1776;
  const d=dst.getContext('2d');
  d.drawImage(src,0,0,1080,1776);
  return d.getImageData(1078,1774,1,1).data.join(',');
})()`);
say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(fullCanvas)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^-1 -1 0,255,0,255\s+-1$/, 'full phone presentation canvas and guest surface fit together');
say(`: SPARSE PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(WASM)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE ; SPARSE SPARSE`,
  /^-1 -1\s+true 536870912 536870912 true 71 305419896 true true true\s+-1\s+-1 -1\s+true 536870912 536870912 true 71 305419896 true true true\s+-1$/,
  'a sparse 512 MiB ArrayBuffer reads zero across distinct boxes and supports views across pages');
say(`PAGE-BOX P1 !  ${hex(DPAGE)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 0 0 0 P1 @ INPUT> . ${hex(DQ)} FILE# P1 @ SCRIPT> .`, /^-1\s+-1\s+script Boxed\s+later\s+-1\s+two 1 360\s*-1$/, 'the DOM inside: the script of the page runs, changes its tree, and says so');
require("./dom-events.js")({ add, say, hex });
const logPage = add('<!doctype html><body><div id="log" style="display:none">old</div><script>window.pane=document.getElementById("log")</script>');
const appendLog = add('pane.appendChild(document.createTextNode("new")); [pane.scrollHeight,pane.childNodes.length,pane.textContent].join()');
const showLog = add('pane.style.display="block"; pane.scrollHeight>0 && pane.textContent==="oldnew"');
say(`PAGE-BOX PB ! ${hex(logPage)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . 0 0 0 PB @ INPUT> . S" D-UPDATE VARIABLE PREVIOUS EDITS# @ PREVIOUS !" PB @ GIVE`, '-1 -1 -1');
say(`${hex(appendLog)} FILE# PB @ SCRIPT> . S" EDITS# @ PREVIOUS @ = . D-CHANGED? ." PB @ GIVE ${hex(showLog)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^0,2,oldnew\s+-1\s+-1 0\s+true\s+-1$/, 'hidden log updates the DOM without repainting, then lays out when shown');
const rollLog = add(`(() => {
  const live = pane.childNodes, first = pane.firstChild;
  for (let i=0;i<8;i++) {
    pane.appendChild(document.createTextNode("line" + i));
    pane.removeChild(pane.firstChild);
  }
  return [pane.scrollHeight,live.length,first.parentNode === null,pane.textContent].join();
})()`);
const revealLog = add('pane.style.display="block"; pane.scrollHeight>0 && pane.textContent==="line7"');
say(`PAGE-BOX PB ! ${hex(logPage)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . 0 0 0 PB @ INPUT> . S" D-UPDATE VARIABLE PREVIOUS EDITS# @ PREVIOUS !" PB @ GIVE`, '-1 -1 -1');
say(`${hex(rollLog)} FILE# PB @ SCRIPT> . S" EDITS# @ PREVIOUS @ = . D-CHANGED? ." PB @ GIVE ${hex(revealLog)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^0,1,true,line7\s+-1\s+-1 0\s+true\s+-1$/, 'trimming hidden text keeps live children current and defers layout until reveal');
const lastText = add('pane.removeChild(pane.firstChild); pane.childNodes.length');
say(`PAGE-BOX PB ! ${hex(logPage)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . 0 0 0 PB @ INPUT> . S" D-UPDATE VARIABLE PREVIOUS EDITS# @ PREVIOUS !" PB @ GIVE`, '-1 -1 -1');
say(`${hex(lastText)} FILE# PB @ SCRIPT> . S" EDITS# @ PREVIOUS @ = . D-CHANGED? ." PB @ GIVE PB @ KILL-INSIDE`,
  /^0\s+-1\s+0 -1$/, 'removing the last hidden text still invalidates :empty styles');
const statusPage = add('<!doctype html><body><span id="status">ready</span>');
const repeatStatus = add(`(() => {
  const el = document.getElementById("status");
  el.textContent = "ready";
  const text = el.firstChild, obs = new MutationObserver(() => {});
  obs.observe(text, {characterData:true, characterDataOldValue:true});
  text.data = "ready";
  const records = obs.takeRecords();
  obs.disconnect();
  const off = document.createTextNode("old");
  off.data = "new";
  return [records.length, records[0]?.oldValue, off.data].join();
})()`);
const changeStatus = add('document.getElementById("status").firstChild.data="running"');
say(`PAGE-BOX PB ! ${hex(statusPage)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . 0 0 0 PB @ INPUT> . S" D-UPDATE VARIABLE PREVIOUS EDITS# @ PREVIOUS !" PB @ GIVE`, '-1 -1 -1');
say(`${hex(repeatStatus)} FILE# PB @ SCRIPT> . S" EDITS# @ PREVIOUS @ = . D-CHANGED? ." PB @ GIVE`,
  /^1,ready,new\s+-1\s+-1 0$/, 'unchanged status and detached text keep mutations observable without repainting');
say(`${hex(changeStatus)} FILE# PB @ SCRIPT> . S" EDITS# @ PREVIOUS @ = . D-CHANGED? ." PB @ GIVE PB @ KILL-INSIDE`,
  /^running\s+-1\s+0 -1$/, 'a visible text change still requests a new frame');
// A phone key includes both the typed character and the underlying physical key.
const punctPage = add(`<!doctype html><body><input id="keys"><script>
  window.events=[];
  const box=document.getElementById("keys");
  for(const type of ["keydown","keypress","keyup"]) box.addEventListener(type,e=>{
    events.push([type,e.key,e.code,e.keyCode,e.which,e.charCode,e.shiftKey,e.location].join("/"));
  });
  box.focus();
</script>`);
const baseKeys = "0123456789-=[]\\;',./\x60", shiftKeys = ")!@#$%^&*(_+{}|:\"<>?~";
const codes = "Digit0 Digit1 Digit2 Digit3 Digit4 Digit5 Digit6 Digit7 Digit8 Digit9 Minus Equal BracketLeft BracketRight Backslash Semicolon Quote Comma Period Slash Backquote".split(" ");
const vks = [48,49,50,51,52,53,54,55,56,57,189,187,219,221,220,186,222,188,190,191,192];
const expectedKeys = [];
for (const shifted of [false,true]) for (let i = 0; i < baseKeys.length; i++) {
  const key = (shifted ? shiftKeys : baseKeys)[i], ch = key.charCodeAt(0);
  if (shifted) expectedKeys.push('keydown/Shift/ShiftLeft/16/16/0/true/1');
  for (const type of ['keydown','keypress','keyup']) {
    const n = type === 'keypress' ? ch : vks[i];
    expectedKeys.push([type,key,codes[i],n,n,type === 'keypress' ? ch : 0,shifted,0].join('/'));
  }
  if (shifted) expectedKeys.push('keyup/Shift/ShiftLeft/16/16/0/false/1');
}
const checkKeys = add(`(() => {
  const expected=${JSON.stringify(expectedKeys)};
  const i=expected.findIndex((s,i)=>s!==events[i]);
  if(i>=0)return i+" "+events[i];
  return events.length===expected.length && document.getElementById("keys").value===${JSON.stringify(baseKeys+shiftKeys)};
})()`);
say(`PAGE-BOX PB ! ${hex(punctPage)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . 0 0 0 PB @ INPUT> .`, '-1 -1 -1');
for (const group of [baseKeys,shiftKeys]) {
  for(let i=0;i<group.length;i+=7) say([...group.slice(i,i+7)].map(key=>key.charCodeAt(0).toString(16).toUpperCase()+' 0 6 PB @ INPUT> .').join(' '), '-1 -1 -1 -1 -1 -1 -1');
}
say(`${hex(checkKeys)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`, /^true\s+-1$/, 'US punctuation and shifted digits carry physical codes and insert the original characters');
const emptyPane = add('<!doctype html><body><div id="pane" style="color: red;"></div>');
const clearEmpty = add(`(() => {
  const el = document.getElementById("pane");
  const obs = new MutationObserver(() => {});
  obs.observe(el, {childList:true});
  el.innerHTML = "";
  el.textContent = null;
  el.removeAttribute("missing");
  el.style.color = "red";
  return obs.takeRecords().length === 0 && !el.firstChild;
})()`);
const clearReal = add(`(() => {
  const el = document.getElementById("pane");
  el.innerHTML = "<b>item</b>";
  const old = el.firstChild, obs = new MutationObserver(() => {});
  obs.observe(el, {childList:true});
  el.innerHTML = "";
  const list = obs.takeRecords();
  return list.length === 1 && list[0].removedNodes[0] === old && !el.firstChild && !old.parentNode;
})()`);
say(`PAGE-BOX PB ! ${hex(emptyPane)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . 0 0 0 PB @ INPUT> . S" D-UPDATE VARIABLE BEFORE-EMPTY EDITS# @ BEFORE-EMPTY !" PB @ GIVE`, '-1 -1 -1');
say(`${hex(clearEmpty)} FILE# PB @ SCRIPT> . S" EDITS# @ BEFORE-EMPTY @ = . D-CHANGED? ." PB @ GIVE`,
  /^true\s+-1\s+-1 0$/, 'clearing an empty element and repeating an attribute leave the view clean');
say(`${hex(clearReal)} FILE# PB @ SCRIPT> . S" EDITS# @ BEFORE-EMPTY @ <> ." PB @ GIVE PB @ KILL-INSIDE`,
  /^true\s+-1\s+-1$/, 'clearing real children updates the view and delivers one mutation');
// Keep the click itself on the real clock. A slow TCG guest can take more
// than 20 ms just to finish the handler. Arm a distant timer, then advance
// only this page's clock after checking that harvesting leaves it pending.
const replyPage = add(`<!doctype html><body style="margin:0"><div id="status">old</div><script>
  window.afterClick=0;
  addEventListener('click', () => {
    const deadline=performance.now()+80;
    while(performance.now()<deadline){}
    document.getElementById('status').textContent='new';
    setTimeout(()=>afterClick++,60000);
  });
</script>`);
const lateState = add('document.getElementById("status").textContent + "," + afterClick');
say(`PAGE-BOX PB ! ${hex(replyPage)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . 0 0 0 PB @ INPUT> . PB @ PAGE-INPUT-ACK`,
  '-1 -1 -1', 'late reply test starts with an acknowledged paint revision');
say('1 PAGE-HURRY ! 14 14 5 PB @ INPUT> . PB @ PAGE-INPUT-PENDING? .', '0 -1',
  'an input reply may arrive after the viewer deadline');
say('3E8 PB @ PAGE-INPUT-REPLIED? . PB @ PAGE-INPUT-LATE? . 3 PB @ PAGE-WANTS 0= .', '-1 -1 0',
  'the viewer can harvest edits without sending a second input');
say(`${hex(lateState)} FILE# PB @ SCRIPT> . PB @ PAGE-INPUT-ACK 10 PB @ PAGE-INPUT-REPLIED? .`,
  /^new,0\s+-1 0$/, 'reading a late reply keeps the next timer pending');
say(`S" CLOCK 0 40F00000 F+ CLOCK-MS V!" PB @ GIVE 0 0 0 PB @ INPUT> . ${hex(lateState)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^-1 new,1\s+-1$/, 'the next ordinary turn delivers the remaining timer exactly once');

const duePage = add('<!doctype html><script>window.frameRan = 0;</script>');
const dueFrame = add('requestAnimationFrame(() => frameRan++); 1');
const dueResult = add('frameRan');
say(`PAGE-BOX PB ! ${hex(duePage)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . 0 0 0 PB @ INPUT> DROP S" -1 WAKE-AT ! 0 FRAME? ! 0 #WAITS !" PB @ GIVE 0 0 9 PB @ INPUT> . PB @ PAGE-WAKE-DUE? .`,
  '-1 -1 -1 0', 'an idle input report has no earlier deadline');
say(`${hex(dueFrame)} FILE# PB @ SCRIPT> . S" TICKS HZ 3E8 / 20 * - FRAME-AT !" PB @ GIVE 0 0 9 PB @ INPUT> . PB @ PAGE-WAKE-DUE? . ${hex(dueResult)} FILE# PB @ SCRIPT> .`,
  /^1\s+-1 -1 -1 0\s+-1$/, 'an overdue frame is reported without dispatching it');
say(`0 0 0 PB @ INPUT> . 7 PB @ PAGE-WANTS . ${hex(dueResult)} FILE# PB @ SCRIPT> .`,
  /^-1 0 1\s+-1$/, 'the next turn dispatches the reported frame once');
say('S" : INPUT-IN 10 MS 80000000 6B0000C ! REPLIED ;" PB @ GIVE 1 PAGE-HURRY ! 0 0 0 PB @ INPUT> . 3E8 PB @ PAGE-INPUT-REPLIED? . PB @ PAGE-WAKE-DUE? . PB @ KILL-INSIDE',
  '0 -1 -1', 'a late input reply retains its immediate deadline');

const PENDING = add('window.taskRan = 0; setTimeout(() => taskRan++, 0); 1');
const RAN = add('taskRan');
say(`${hex(PENDING)} FILE# P1 @ SCRIPT> . 0 0 9 P1 @ INPUT> . 4 P1 @ PAGE-WANTS 0< . ${hex(RAN)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . ${hex(RAN)} FILE# P1 @ SCRIPT> .`,
  /^1\s+-1 -1 0 0\s+-1 -1 1\s+-1$/, 'a viewer recovering from a missed deadline reads pending work without starting it');
const SCROLL_WANT = add('window.scrollTo(0, 40); 1');
say(`${hex(SCROLL_WANT)} FILE# P1 @ SCRIPT> . 0 0 9 P1 @ INPUT> . 0 P1 @ PAGE-WANTS . 0 0 9 P1 @ INPUT> . 0 P1 @ PAGE-WANTS .`,
  /^1\s+-1 -1 28 -1 -1$/, 'what=9 reports a pending scroll request once instead of clobbering it');
const INFLIGHT = add('window.batchCount = 0; setTimeout(() => batchCount++, 0); setTimeout(() => batchCount++, 0); setTimeout(() => batchCount++, 0); 1');
const BATCHED = add('batchCount');
say(`${hex(INFLIGHT)} FILE# P1 @ SCRIPT> . S" 2 REQ !" P1 @ GIVE 0 0 0 P1 @ INPUT> . S" 0 REQ !" P1 @ GIVE ${hex(BATCHED)} FILE# P1 @ SCRIPT> .`,
  /^1\s+-1 -1 3\s+-1$/, 'RUN-READY keeps batching ready tasks while an earlier fetch is already in flight');
say(`${hex(PENDING)} FILE# P1 @ SCRIPT> . 14 14 1 P1 @ INPUT> . 14 14 3 P1 @ INPUT> . ${hex(RAN)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . ${hex(RAN)} FILE# P1 @ SCRIPT> .`,
  /^1\s+-1 -1 -1 0\s+-1 -1 1\s+-1$/, 'down and up precede a pending timer, which runs on the next ordinary turn');
const coldBody = add('window.warmCalls = 0; window.warmTarget = function(a) { let sum = 0; '
  + Array.from({ length: 112 }, (_, i) => `if (a > ${i}) sum += ${i};`).join(' ')
  + 'warmCalls++; return sum; }; 1');
const warmResult = add('[warmCalls, warmTarget(8), warmCalls, warmTarget(new Uint8Array([8])[0])].join(",")');
const warmInspector = add(`: WARMED? S" warmTarget" TEXT>KEY GLOBAL @ OWN IF DROP @ INFO 18 + @ 'FIRST @ <> ELSE 0 THEN . ;
: QUIET-GAP TICKS HZ - DUP WARM-LAST ! WARM-TURN-AT ! ;`);
say(`S" RESET-WARM" P1 @ GIVE ${hex(warmInspector)} FILE# P1 @ GIVE`, '');
say(`${hex(coldBody)} FILE# P1 @ SCRIPT> . S" QUIET-GAP TICKS WARM-ONE WARMED?" P1 @ GIVE`,
  /^1\s+-1 0$/, 'an expired idle budget leaves the target uncompiled');
say(`S" TICKS HZ 3E8 / 10 * + WARM-ONE WARMED?" P1 @ GIVE`,
  '-1', 'a resolved large function can compile during an idle turn');
say(`${hex(warmResult)} FILE# P1 @ SCRIPT> .`, /^0,28,1,28\s+-1$/,
  'speculative compilation never calls the function or changes its real return value');
const warmListener = add(`window.warmTarget = function(ev) {
  const seen = ev.target === this && ev.type === "click";
  if (seen) warmCalls += 100;
};
window.warmCalls = 0;
window.addEventListener("click", warmTarget);
window.addEventListener("click", warmTarget, true);
1`);
const warmListenerResult = add(`window.removeEventListener("click", warmTarget);
window.removeEventListener("click", warmTarget, true);
warmCalls`);
say(`S" RESET-WARM" P1 @ GIVE ${hex(warmListener)} FILE# P1 @ SCRIPT> . S" WARM-INPUTS @ . WARMED? QUIET-GAP TICKS HZ + WARM-ONE WARMED?" P1 @ GIVE`,
  /^1\s+-1 1 0 -1$/, 'a small input handler is queued once across registrations and compiled on idle');
say(`${hex(warmListenerResult)} FILE# P1 @ SCRIPT> .`, /^0\s+-1$/,
  'preparing an input handler never dispatches an event');
const PORTS = add(`(() => {
  const c = new MessageChannel(), seen = [];
  for (let i = 1; i <= 4; i++) c.port2.postMessage(i);
  setTimeout(() => seen.push("timer"), 0);
  c.port1.onmessage = e => { seen.push(e.data); Promise.resolve().then(() => seen.push("micro")); };
  c.port1.start();
  c.port2.postMessage(5);
  window.portOrder = seen;
  return 1;
})()`);
const ORDER = add('portOrder.join(",")');
// A click on DPAGE can leave a deferred DOM update ahead of this timer.
// Exercise the three-message quota with only the test's own timer due.
say(`PAGE-BOX PB ! ${hex(WB)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . 0 0 0 PB @ INPUT> .`, '-1 -1 -1');
say(`${hex(PORTS)} FILE# PB @ SCRIPT> . : PORT-TURNS 8 FOR 0 0 0 PB @ INPUT> DROP NEXT ; PORT-TURNS ${hex(ORDER)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^1\s+-1\s+1,micro,2,micro,3,micro,timer,4,micro,5,micro\s*-1$/, 'port tasks preserve FIFO and microtasks while overdue timers get a turn');
say(`14 14 5 P1 @ INPUT> . 3 P1 @ PAGE-WANTS 0= .  78 0 6 P1 @ INPUT> . 0 P1 @ PAGE-WANTS . 1 P1 @ PAGE-WANTS . 2 P1 @ PAGE-WANTS . 3 P1 @ PAGE-WANTS .`, /^-1 0\s+key x\s+-1 -1 0 78 [1-9]\d*$/, 'INPUT: a tap and a key go into the page; the key it did not stop comes back');
say('61 QUEUE-PAGE-KEY 62 QUEUE-PAGE-KEY -1 PORT-HELD ! 1 PAGE-HURRY ! P1 @ PAGE-KEY> . 0 PORT-HELD ! P1 @ PAGE-KEY> . P1 @ PAGE-KEY> . PAGE-KEY? .',
  /^0\s+key a\s+-1\s+key b\s+-1 0$/, 'queued keys survive contention and arrive once in order');
say('63 QUEUE-PAGE-KEY CLEAR-PAGE-KEYS P1 @ PAGE-KEY> .', '0', 'cancelled keys stay out of the page');
say('CLEAR-PAGE-TOUCHES 1 2 1 QUEUE-PAGE-TOUCH 3 4 2 QUEUE-PAGE-TOUCH 5 6 2 QUEUE-PAGE-TOUCH 5 6 3 QUEUE-PAGE-TOUCH TOUCH-TAIL @ . 1 TOUCH-SLOT DUP @ . 4 + @ . 2 TOUCH-SLOT 8 + @ .',
  '3 5 6 3', 'adjacent moves collapse to the latest position before release');
say('CLEAR-PAGE-TOUCHES P1 @ PAGE-TOUCH> .', '0', 'a new page cannot receive an old gesture');
say(`4 P1 @ PAGE-WANTS . 5 P1 @ PAGE-WANTS . 6 P1 @ PAGE-WANTS . 7 P1 @ PAGE-WANTS .  0 0 0 P1 @ INPUT> . ${hex(DQ)} FILE# P1 @ SCRIPT> .  P1 @ KILL-INSIDE`, /^-1 -1 0 0\s+-1\s+tapped 1 360\s*-1$/, 'INPUT: a tap and a key go into the page; the key it did not stop, and what else it wants, come back');
const canvas = add('<!doctype html><body style="margin:0"><canvas width=64 height=64></canvas><script>const ctx=document.querySelector("canvas").getContext("2d");ctx.fillStyle="#ff0000";ctx.fillRect(0,0,64,64);</script>');
say(`PAGE-BOX P1 ! ${hex(canvas)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 0 0 0 P1 @ INPUT> . 10 10 1 1 THEIRS 4 P1 @ TILE> . THEIRS @ U. P1 @ KILL-INSIDE`,
  '-1 -1 -1 -1 FF0000FF', 'isolated canvas paints a red pixel through the page renderer');
const offscreen = add(`<!doctype html><body style="margin:0"><canvas width=64 height=64></canvas><script>
  const surface=new OffscreenCanvas(8,8), c=surface.getContext('2d');
  surface.width=32; surface.height=32;
  if(c.canvas===surface && c===surface.getContext('2d')){
    c.fillStyle='#ff0000';c.fillRect(0,0,32,32);
    document.querySelector("canvas").getContext("2d").drawImage(surface,0,0);
  }
</script>`);
say(`PAGE-BOX P1 ! ${hex(offscreen)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 0 0 0 P1 @ INPUT> . 10 10 1 1 THEIRS 4 P1 @ TILE> . THEIRS @ U. P1 @ KILL-INSIDE`,
  '-1 -1 -1 -1 FF0000FF', 'resized OffscreenCanvas draws through the isolated page renderer');
const detached = add(`<!doctype html><body style="margin:0"><script>
  window.bufferCanvas = document.createElement('canvas');
  bufferCanvas.width=64; bufferCanvas.height=64;
  window.bufferInk = bufferCanvas.getContext('2d');
</script>`);
const detachedDraw = add("bufferInk.fillStyle='#00ff00'; bufferInk.fillRect(0,0,64,64);");
const attachCanvas = add("document.body.appendChild(bufferCanvas);");
say(`PAGE-BOX P1 ! ${hex(detached)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 0 0 0 P1 @ INPUT> . VARIABLE BEFORE-CANVAS 3 P1 @ PAGE-WANTS BEFORE-CANVAS !`,
  '-1 -1 -1', 'paint revisions: baseline for a detached canvas');
say(`${hex(detachedDraw)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . 3 P1 @ PAGE-WANTS BEFORE-CANVAS @ = .`,
  /^undefined\s+-1 -1 -1$/, 'detached Canvas2D drawing does not invalidate the page');
say(`${hex(attachCanvas)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . 3 P1 @ PAGE-WANTS BEFORE-CANVAS @ = . 10 10 1 1 THEIRS 4 P1 @ TILE> . THEIRS @ U. P1 @ KILL-INSIDE`,
  /^\[object HTMLCanvasElement\]\s+-1 -1 0 -1 FF00FF00$/, 'attaching the detached canvas invalidates the page and paints its latest pixels');
say(': IF-DAMAGE IF SWAP . . ELSE 0 . THEN ;', '');
const damage = add(`<!doctype html><style>body{margin:0}canvas{display:block}</style><canvas id=one width=64 height=64></canvas><canvas id=two width=64 height=64></canvas><script>
  window.inkOne = document.getElementById('one').getContext('2d');
  window.inkTwo = document.getElementById('two').getContext('2d');
</script>`);
const damageOne = add("inkOne.fillStyle='#ff0000'; inkOne.fillRect(1,10,4,5);");
const damageTwo = add("inkTwo.fillStyle='#00ff00'; inkTwo.fillRect(1,6,4,3);");
const damageGap = add("inkOne.fillRect(1,30,4,3);");
const damageCSS = add("document.body.style.paddingTop='12px'; inkOne.fillRect(1,10,4,5);");
const damageScale = add("inkOne.canvas.style.height='128px';");
say(`PAGE-BOX P1 ! ${hex(damage)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 0 0 0 P1 @ INPUT> . 1 A 1 1 THEIRS 4 P1 @ TILE> . 3 P1 @ PAGE-WANTS P1 @ PAGE-PAINTED`,
  '-1 -1 -1 -1', 'canvas damage: paint the initial layout and acknowledge its revision');
say(`${hex(damageOne)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . P1 @ PAGE-DAMAGE IF-DAMAGE 1 A 1 1 THEIRS 4 P1 @ TILE> . THEIRS @ U.`,
  /^undefined\s+-1 -1 A F -1 FF0000FF$/, 'canvas damage: report only changed rows of a visible one-to-one picture');
say(': BANDS ( box -- ) PAGE-DAMAGE-ROWS ?DUP IF DUP DAMAGE-FIRST SWAP . . DUP DAMAGE-TWO? IF DAMAGE-SECOND SWAP . . ELSE DROP THEN ELSE 0 . THEN ; VARIABLE DAMAGE-OLD 3 P1 @ PAGE-WANTS DAMAGE-OLD !', '');
say(`${hex(damageTwo)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . P1 @ PAGE-DAMAGE IF-DAMAGE 1 46 1 1 THEIRS 4 P1 @ TILE> . THEIRS @ U.`,
  /^undefined\s+-1 -1 A 49 -1 FF00FF00$/, 'canvas damage: keep the enclosing bounds of both unacknowledged edits');
say('P1 @ BANDS DAMAGE-OLD @ P1 @ PAGE-PAINTED 0 0 0 P1 @ INPUT> . P1 @ BANDS',
  'A F 46 49 -1 A F 46 49', 'disjoint canvas damage survives an acknowledgement of the older edit');
say(`${hex(damageGap)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . P1 @ BANDS`,
  /^undefined\s+-1 -1 A 49$/, 'three disjoint edits conservatively retain the enclosing rows');
say('3 P1 @ PAGE-WANTS P1 @ PAGE-PAINTED 0 0 0 P1 @ INPUT> . P1 @ PAGE-DAMAGE IF-DAMAGE',
  '-1 0', 'canvas damage: acknowledged rows are cleared');
say(`${hex(damageCSS)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . P1 @ PAGE-DAMAGE IF-DAMAGE`,
  /^undefined\s+-1 -1 0$/, 'canvas damage: fall back to full repaint after a layout change');
say(`${hex(damageScale)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . 0 0 1 1 THEIRS 4 P1 @ TILE> . 3 P1 @ PAGE-WANTS P1 @ PAGE-PAINTED`,
  /^128px\s+-1 -1 -1$/, 'canvas damage: settle the stretched picture and its new position');
say(`${hex(damageOne)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . P1 @ PAGE-DAMAGE IF-DAMAGE P1 @ KILL-INSIDE`,
  /^undefined\s+-1 -1 1E 2D$/, 'canvas damage: map scaled rows and include neighboring samples');
const repeatedStatusPage = add(`<!doctype html><style>body{margin:0}canvas{display:block}</style>
<canvas id="picture" width="64" height="64"></canvas><input id="visible" type="checkbox">
<div style="display:none"><input id="option" type="checkbox" checked><span id="status"></span></div>
<script>
  window.option = document.getElementById('option');
  window.statusNode = document.getElementById('status');
  window.visibleOption = document.getElementById('visible');
  window.statusInk = document.getElementById('picture').getContext('2d');
  window.updateStatus = () => {
    option.checked = true;
    statusNode.textContent = 'not isolated';
    statusNode.title = 'No COOP/COEP in effect.';
  };
  updateStatus();
</script>`);
const updateStatus = add('updateStatus(); void 0');
const statusPaint = add("statusInk.fillStyle='#a01040'; statusInk.fillRect(1,10,4,5); updateStatus(); void 0");
const checkChange = add('visibleOption.checked = true; visibleOption.checked');
say(`PAGE-BOX P1 ! ${hex(repeatedStatusPage)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 0 0 0 P1 @ INPUT> . 1 A 1 1 THEIRS 4 P1 @ TILE> . 3 P1 @ PAGE-WANTS DUP P1 @ PAGE-PAINTED DAMAGE-OLD !`,
  '-1 -1 -1 -1', 'status damage: initialize the page and acknowledge its paint');
say(`${hex(updateStatus)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . 3 P1 @ PAGE-WANTS DAMAGE-OLD @ - . P1 @ PAGE-DAMAGE IF-DAMAGE`,
  /^undefined\s+-1 -1 0 0$/, 'repeating the same status and checked state requests no repaint');
say(`${hex(statusPaint)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . 3 P1 @ PAGE-WANTS DAMAGE-OLD @ - . P1 @ PAGE-DAMAGE IF-DAMAGE`,
  /^undefined\s+-1 -1 1 A F$/, 'repeating the same status preserves pending bounded canvas damage');
say(`3 P1 @ PAGE-WANTS DUP P1 @ PAGE-PAINTED DAMAGE-OLD ! ${hex(checkChange)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . 3 P1 @ PAGE-WANTS DAMAGE-OLD @ - . P1 @ PAGE-DAMAGE IF-DAMAGE P1 @ KILL-INSIDE`,
  /^true\s+-1 -1 1 0$/, 'changing a visible checkbox still requests repaint');
const blankCanvasPage = add('<!doctype html><title>scale</title>');
const scaleRuns = add(`(() => {
  const canvas=(w,h)=>{const c=document.createElement('canvas'); c.width=w; c.height=h; return c.getContext('2d');};
  const src=canvas(32,24), saved=canvas(360,320), reference=canvas(360,320);
  src.fillStyle='#acb1cf'; src.fillRect(0,0,32,24);
  for(let y=0;y<24;y+=2) { src.fillStyle='#432367'; src.fillRect(0,y,32,1); }
  const render=(ctx,direction,useCache)=>{
    ctx.resetTransform();
    ctx.fillStyle='#4a621b'; ctx.fillRect(0,0,360,320);
    if(!useCache) ctx.getImageData(0,0,1,1);
    ctx.imageSmoothingEnabled=false;
    if(direction<0) ctx.setTransform(1,0,0,-1,0,320);
    ctx.drawImage(src.canvas,2,3,28,18,11,17,322,286);
  };
  for (const direction of [1,-1]) {
    for(let frame=0;frame<4;frame++) {
      src.fillStyle=frame%2 ? '#e1234c' : 'rgba(23,120,40,0.6)';
      src.clearRect(4+frame,3+frame*2,8,4);
      src.fillRect(4+frame,3+frame*2,8,4);
      render(saved,direction,true);
      render(reference,direction,false);
      const a=new Uint32Array(saved.getImageData(0,0,360,320).data.buffer);
      const b=new Uint32Array(reference.getImageData(0,0,360,320).data.buffer);
      for(let i=0;i<a.length;i++) if(a[i]!==b[i]) return [direction,frame,i,a[i],b[i]].join(',');
    }
  }
  return true;
})()`);
say(`PAGE-BOX PB ! ${hex(blankCanvasPage)} FILE# 1 168 PB @ SHOW-INSIDE . PB @ WAKE-PAGE . ${hex(scaleRuns)} FILE# PB @ SCRIPT> . PB @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1$/, 'cached nearest-neighbor runs match decoded pixels after source edits and a flipped transform');

const comparePage = add(`<!doctype html><style>body{margin:0}canvas{display:block}#board{width:126px;height:140px;object-fit:contain}</style>
<canvas id=board width=63 height=64></canvas>
<canvas id=guide width=63 height=64 style="opacity:0"></canvas>
<div style="position:fixed;top:0;left:0;width:10px;height:10px;z-index:1"></div>
<script>
window.ink=document.getElementById('board').getContext('2d');
window.hint=document.getElementById('guide').getContext('2d');
ink.fillStyle='#ff0000';ink.fillRect(0,0,63,64);
</script>`);
const compareDraw = add(`
ink.fillStyle='#ff0000';ink.fillRect(0,0,63,64);
ink.fillStyle='#00ff00';ink.fillRect(0,24,63,5);
hint.fillRect(0,0,63,64);`);
say(`PAGE-BOX P1 ! ${hex(comparePage)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 0 0 0 P1 @ INPUT> . 1 38 1 1 THEIRS 4 P1 @ TILE> . 3 P1 @ PAGE-WANTS P1 @ PAGE-PAINTED`,
  '-1 -1 -1 -1', 'canvas comparison: settle a visible canvas, transparent canvas, and fixed sibling');
say(`${hex(compareDraw)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . P1 @ PAGE-DAMAGE IF-DAMAGE 1 38 1 1 THEIRS 4 P1 @ TILE> . THEIRS @ U.`,
  /^undefined\s+-1 -1 34 43 -1 FF00FF00$/, 'canvas comparison: full redraw with the same pixels outside five source rows, mapped through contain');
say(`3 P1 @ PAGE-WANTS DUP P1 @ PAGE-PAINTED VARIABLE BEFORE-COMPARE BEFORE-COMPARE ! ${hex(compareDraw)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . 3 P1 @ PAGE-WANTS BEFORE-COMPARE @ = . P1 @ PAGE-DAMAGE IF-DAMAGE`,
  /^undefined\s+-1 -1 -1 0$/, 'canvas comparison: repeated full redraw leaves no damage');
const compareSplit = add(`
ink.fillStyle='#ff0000';ink.fillRect(0,0,63,64);
ink.fillStyle='#00ff00';ink.fillRect(0,4,63,3);ink.fillRect(0,24,63,5);ink.fillRect(0,49,63,5);
hint.fillRect(0,0,63,64);`);
say(`${hex(compareSplit)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . P1 @ BANDS 1 10 1 1 THEIRS 4 P1 @ TILE> . THEIRS @ U. 1 6B 1 1 THEIRS 4 P1 @ TILE> . THEIRS @ U.`,
  /^undefined\s+-1 -1 C 17 66 75 -1 FF00FF00 -1 FF00FF00$/,
  'one canvas reports two changed bands through a filtered object-fit scale');
say('3 P1 @ PAGE-WANTS P1 @ PAGE-PAINTED', '');
say(`S" 2D-GIVE-PAST ." P1 @ GIVE ${hex(compareDraw)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . P1 @ PAGE-DAMAGE IF-DAMAGE P1 @ KILL-INSIDE`,
  /^-1\s+undefined\s+-1 -1 6 86$/, 'canvas comparison: freeing the optional snapshot restores conservative damage');
const translated = add(`<!doctype html><style>#base{transform:translate(0px,0px)!important}</style><body style="margin:0">
  <div id=base style="height:100px"></div>
  <canvas id=sprite width=16 height=16 style="position:fixed;left:0;top:0;z-index:2147483000;transform:translate(5px,7px)"></canvas>
  <script>const pen=document.getElementById('sprite').getContext('2d');pen.fillStyle='#ff0000';pen.fillRect(0,0,16,16);</script>`);
const moveSprite = add(`(() => {
  const sprite = document.getElementById('sprite');
  const xy = () => { const b=sprite.getBoundingClientRect(); return [b.left,b.top].join(':'); };
  const result=[xy(),document.elementFromPoint(8,8).id];
  sprite.style.transform='translate(24px, 30px)';
  result.push(xy(),document.elementFromPoint(8,8).id,document.elementFromPoint(25,31).id);
  sprite.style.transform='translate(40px, 50px)';
  result.push(xy(),document.elementFromPoint(41,51).id,sprite.style.transform);
  return result.join('|');
})()`);
const moveFallback = add(`(() => {
  const sprite=document.getElementById('sprite');
  sprite.style.transform='translate(10%, 15px)';
  const b=sprite.getBoundingClientRect(); return b.top===15;
})()`);
say(`PAGE-BOX P1 ! ${hex(translated)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 0 0 0 P1 @ INPUT> . S" D-UPDATE VARIABLE BEFORE-SHIFT LAYOUTS @ BEFORE-SHIFT ! VARIABLE BEFORE-MOVE-EDIT EDITS# @ BEFORE-MOVE-EDIT !" P1 @ GIVE`,
  '-1 -1 -1', 'fixed canvas translation: settle initial layout');
say('3 P1 @ PAGE-WANTS P1 @ PAGE-PAINTED 0 0 0 P1 @ INPUT> .', '-1');
say(`${hex(moveSprite)} FILE# P1 @ SCRIPT> . S" LAYOUTS @ BEFORE-SHIFT @ = . EDITS# @ BEFORE-MOVE-EDIT @ - . 1 OVER# !" P1 @ GIVE 29 33 1 1 THEIRS 4 P1 @ TILE> . THEIRS @ U.`,
  /^5:7\|sprite\|24:30\|base\|sprite\|40:50\|sprite\|translate\(40px, 50px\)\s+-1 -1 2 -1 FF0000FF$/, 'fixed canvas translation updates paint and hit testing without reflow');
say('0 0 0 P1 @ INPUT> . P1 @ PAGE-DAMAGE IF-DAMAGE', '-1 7 42',
  'fixed canvas damage covers the old, intermediate and new rows');
const backUp = add("document.getElementById('sprite').style.transform='translate(25px, 12px)'; true");
say(`3 P1 @ PAGE-WANTS P1 @ PAGE-PAINTED 0 0 0 P1 @ INPUT> . ${hex(backUp)} FILE# P1 @ SCRIPT> . 0 0 0 P1 @ INPUT> . P1 @ PAGE-DAMAGE IF-DAMAGE`,
  /^-1 true\s+-1 -1 C 42$/, 'moving up clears the bottom of the previous sprite after acknowledgement');
say('P1 @ BANDS', 'C 1C 32 42', 'moving a fixed canvas marks its old and new rows without the gap');
say(`${hex(moveFallback)} FILE# P1 @ SCRIPT> . S" LAYOUTS @ BEFORE-SHIFT @ = ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^true\s+-1 0$/, 'fixed canvas translation: percentages still reflow');
const shiftPriority = add('<!doctype html><style>canvas{transform:translate(11px,13px)!important}</style><canvas id=sprite width=16 height=16 style="position:fixed;left:0;top:0;z-index:1"></canvas>');
const shiftOverride = add(`(() => {
  const sprite=document.getElementById('sprite');
  sprite.style.transform='translate(24px, 30px)';
  const b=sprite.getBoundingClientRect(); return b.left===11 && b.top===13;
})()`);
say(`PAGE-BOX P1 ! ${hex(shiftPriority)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . S" D-UPDATE VARIABLE BEFORE-SHIFT LAYOUTS @ BEFORE-SHIFT !" P1 @ GIVE`,
  '-1 -1', 'fixed canvas translation: settle an important stylesheet transform');
say(`${hex(shiftOverride)} FILE# P1 @ SCRIPT> . S" LAYOUTS @ BEFORE-SHIFT @ = ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^true\s+-1 0$/, 'fixed canvas translation: preserve important stylesheet precedence');
// A compiler in front of a parser script must not block the menu on small screens.
const MENU = add(process.env.MENU_HTML ? fs.readFileSync(process.env.MENU_HTML, 'utf8').replace(/<script[^>]+src="https:\/\/app\.rybbit\.io[^>]*><\/script>/g, '') :
  `<!doctype html><script src="https://cdn.tailwindcss.com?plugins=typography"></script>
  <script>document.addEventListener("DOMContentLoaded", () => {
    const menu = document.getElementById("mobile-menu");
    document.getElementById("mobile-menu-button").onclick = () => menu.classList.toggle("hidden");
  });</script><button id="mobile-menu-button">Menu</button><div id="mobile-menu" class="hidden"><a href="/">Home</a></div>`);
const TAPMENU = add('document.getElementById("mobile-menu-button").click(); 0');
const MENUOPEN = add('!document.getElementById("mobile-menu").classList.contains("hidden") && document.getElementById("mobile-menu").getBoundingClientRect().height > 0');
say(': MENU-TURNS 8 FOR 0 0 0 P1 @ INPUT> DROP NEXT ;', '');
say(`PAGE-BOX P1 !  ${hex(MENU)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . MENU-TURNS ${hex(MENUOPEN)} FILE# P1 @ SCRIPT> . ${hex(TAPMENU)} FILE# P1 @ SCRIPT> . 20 MS MENU-TURNS ${hex(MENUOPEN)} FILE# P1 @ SCRIPT> . `, /^-1\s+-1\s+false\s+-1\s+0\s+-1\s+true\s+-1$/, 'native utility styles let a mobile menu initialize and open');
say(`${hex(TAPMENU)} FILE# P1 @ SCRIPT> . MENU-TURNS 190 MS MENU-TURNS ${hex(MENUOPEN)} FILE# P1 @ SCRIPT> . P1 @ KILL-INSIDE`, /^0\s+-1\s+false\s+-1$/, 'the mobile menu closes on a second tap');
// B0 is a lexer word in a real page. A cache clear must start at byte
// 0xB0 and must never pick up bits from the caller's data stack.
const generation = add(`HEX
  : TEST-GENERATION
    1234 WB-CTX ! -1 WB-CTX 0C0 + ! -1 WB-CTX 80BC + !
    68D0C0 SP@ >R WB-GENERATION SP@ R> = . 68D0C0 = .
    WB-CTX 0AC + @ 1000000 = . WB-CTX @ 1234 = .
    WB-CTX 0C0 + @ WB-CTX 80BC + @ OR 0= . WB-CTX 0A0 + @ T-LAST = . ;
  : TEST-WRAP TEST-GENERATION 0FE FOR WB-GENERATION NEXT TEST-GENERATION ; TEST-WRAP`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(generation)} FILE# P1 @ GIVE P1 @ KILL-INSIDE`,
  Array(14).fill('-1').join(' '), 'Wasm target cache clears on first binding and wrap without touching the stack or clock');
const ahead=add(`globalThis.am=new WebAssembly.Module(new Uint8Array([${linkedBytes}]));globalThis.ai=new WebAssembly.Instance(am);0`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(ahead)} FILE# P1 @ SCRIPT> . S" WF-SCANNED @ . WF-AOT# @ ." P1 @ GIVE`,
  /^-1 -1\s+0\s+-1 2 2$/, 'both functions compiled ahead of time before the first call');
const reuse=add('ai.exports.run(1,0,20)===42 && new WebAssembly.Instance(am).exports.mem.buffer!==ai.exports.mem.buffer');
say(`${hex(reuse)} FILE# P1 @ SCRIPT> . S" WF-COUNT @ . WF-SCANNED @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^true\s+-1 2 2$/, 'ahead of time code is shared across instances with separate memory');
const linked=add(`(() => {
  const {run,mem}=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${linkedBytes}]))).exports;
  if(run(1,65531,20)!==42 || run(0,-1,1)!==7)return false;
  for(const address of [65532,-1]) {
    let trapped=false;
    try{run(1,address,1)}catch(e){trapped=e instanceof WebAssembly.RuntimeError}
    if(!trapped)return false;
  }
  if(mem.grow(1)!==1 || run(1,65535,22)!==46)return false;
  const d=new DataView(mem.buffer);
  return d.getInt32(65532,true)===42 && d.getInt32(65536,true)===46 && run(1,2,-4)===-6;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(linked)} FILE# P1 @ SCRIPT> . S" WF-COUNT @ . WM-PC @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 2 0$/, 'one ARM64 word handles nested call, if/else, unaligned memory and bounds traps');
const hostWord=add(`(() => {
  const mod=new WebAssembly.Module(new Uint8Array([${hostBytes}]));
  let hits=0;
  const run=new WebAssembly.Instance(mod,{h:{f(x){hits++;if(x===3)throw 123;return x*2;}}}).exports.run;
  try{run(3);return false;}catch(e){if(e!==123 || hits!==1)return false;}
  return run(10)===42 && hits===3;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(hostWord)} FILE# P1 @ SCRIPT> . S" WF-COUNT @ . WM-PC @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 1 0$/, 'native Wasm calls JS imports, propagates throws once and resumes');
// Keep an i64 live below the loop across two watchdog spills. The loop
// updates an i64 local, then passes the top half through an inlined helper.
// The second export rotates INT64_MIN after an unaligned store/load.
const wideIntBytes=[0,97,115,109,1,0,0,0,1,6,1,96,1,127,1,127,3,4,3,0,0,0,5,3,1,0,1,7,13,2,3,114,117,110,0,1,3,109,101,109,0,2,10,95,3,18,1,1,126,32,0,172,66,33,134,33,1,32,1,66,33,135,167,11,46,1,1,126,66,255,255,255,255,143,207,149,154,18,3,64,32,1,66,128,128,128,128,112,124,33,1,32,0,65,1,107,34,0,13,0,11,32,1,124,66,32,136,167,16,0,11,27,0,32,0,66,128,128,128,128,128,128,128,128,128,127,55,3,0,32,0,41,3,0,66,1,137,167,11];
const wideHostBytes=[0,97,115,109,1,0,0,0,1,6,1,96,1,127,1,127,2,7,1,1,104,1,102,0,0,3,2,1,0,7,7,1,3,114,117,110,0,1,10,24,1,22,0,66,128,128,128,128,128,4,32,0,16,0,173,66,32,134,124,66,32,136,167,11];
const wideInt=add(`(() => {
  const e=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${wideIntBytes}]))).exports;
  if(e.run(2049)!==305417847 || e.run(1)!==305419895 || e.mem(3)!==1)return false;
  try { e.mem(65529); return false; } catch (_) {}
  if(e.mem(65528)!==1)return false;
  // Both the host result and the high half of a live operand contribute.
  const h=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${wideHostBytes}])),
    {h:{f(x){return x*2;}}}).exports;
  return h.run(5)===42 && h.run(-1)===30;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(wideInt)} FILE# P1 @ SCRIPT> . S" WF-AOT# @ . WF-COUNT @ . WM-PC @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 3 4 0$/, 'native mixed i64 locals, memory, watchdog and host spills');
// Float locals, unaligned f64 memory, signed and unsigned conversions,
 // sqrt, round to f32 and compare against zero (including unordered).
const floatBytes=[0,97,115,109,1,0,0,0,1,6,1,96,1,127,1,127,3,4,3,0,0,0,5,3,1,0,1,7,17,3,4,99,97,108,99,0,0,2,108,116,0,1,1,117,0,2,10,81,3,46,2,1,124,1,125,32,0,183,68,0,0,0,0,0,0,2,64,162,33,1,65,1,32,1,57,3,0,65,1,43,3,0,159,182,33,2,32,2,67,0,0,0,63,146,188,11,16,0,32,0,190,187,68,0,0,0,0,0,0,0,0,99,11,15,0,32,0,173,181,67,0,0,0,64,149,140,139,188,11];
const floatWord=add(`(() => {
  const e=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${floatBytes}]))).exports;
  return e.calc(4)===1080033280 && e.u(-1)===1325400064 &&
    e.lt(-1082130432)===1 && e.lt(2143289344)===0;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(floatWord)} FILE# P1 @ SCRIPT> . S" WF-AOT# @ . WM-PC @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 3 0$/, 'native mixed float locals, arithmetic, conversions and NaN comparison');
// Inline (i32, i64, f64) -> i64 inside an (i32) -> i32 entry. Only
// the outer function can use the browser's native calling convention.
const mixedHelperBytes=[0,97,115,109,1,0,0,0,1,13,2,96,3,127,126,124,1,126,96,1,127,1,127,3,3,2,0,1,7,7,1,3,114,117,110,0,1,10,57,2,25,1,1,126,32,1,32,3,124,33,3,32,0,4,126,32,3,32,2,189,133,5,32,3,11,11,29,0,32,0,66,240,189,243,213,137,207,149,154,18,68,0,0,0,0,0,0,248,63,16,0,66,32,136,167,11];
const mixedHelper=add(`(() => {
  const e=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${mixedHelperBytes}]))).exports;
  return e.run(0)===305419896 && e.run(1)===768366200 && e.run(0)===305419896;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(mixedHelper)} FILE# P1 @ SCRIPT> . S" WF-AOT# @ . WF-COUNT @ . WM-PC @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 1 1 0$/, 'native mixed helper preserves i64 and f64 arguments and wide result');
const nativeSwitch=add(`(() => {
  const choose=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${tableBytes}]))).exports.run;
  return choose(0)===2 && choose(1)===1 && choose(-1)===-1;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(nativeSwitch)} FILE# P1 @ SCRIPT> . S" WF-COUNT @ . WM-PC @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 2 0$/, 'native browser switch dispatch');
const nativeLoops=add(`(() => {
  const w=WebAssembly, loop=new w.Instance(new w.Module(new Uint8Array([${loopBytes}]))).exports.run;
  const mod=new w.Module(new Uint8Array([${globalBytes}]));
  const a=new w.Instance(mod).exports,b=new w.Instance(mod).exports;
  let conversions=0;
  const value={valueOf(){ conversions++; return loop(1); }};
  if(loop()!==7 || loop("2")!==10 || loop(2.9)!==10 || loop(value)!==43 || conversions!==1)return false;
  if(loop(4294967298)!==10 || loop(NaN)!==7 || loop(Infinity)!==7 || loop(-0)!==7)return false;
  return loop(4096)===8390663 && loop(-5)===-1 && loop(0, value)===7 && conversions===1 &&
    a.run(1)===5 && a.run(4096)===8197 && a.get()===8197 && b.get()===3;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(nativeLoops)} FILE# P1 @ SCRIPT> . S" WF-COUNT @ . WM-PC @ . WF-BOUNDED C@ . WB-DIRECTS @ . WB-ENTRIES @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 4 0 0 D 0$/, 'direct small exports keep the watchdog, coerce once and isolate instance globals');
// Force the large-module lookup path. A call crosses the 256-function
// boundary and its helper reads and writes global 4096. The caller
// inlines that helper on first use. The other 255 bodies stay cold.
const indexedWord=add(`(() => {
  const b=[0,97,115,109,1,0,0,0,1,5,1,96,0,1,127];
  function section(id,a){let n=a.length;b.push(id);while(n>=128){b.push((n&127)|128);n>>>=7;}b.push(n);for(let i=0;i<a.length;i++)b.push(a[i]);}
  section(3,[129,2,...new Array(257).fill(0)]);
  const globals=[129,32];
  for(let i=0;i<=4096;i++)globals.push(127,1,65,1,11);
  section(6,globals);
  section(7,[1,3,114,117,110,0,0]);
  const bodies=[129,2,5,0,16,128,2,11];
  for(let i=1;i<256;i++)bodies.push(4,0,65,0,11);
  bodies.push(14,0,35,128,32,65,2,106,36,128,32,35,128,32,11);
  section(10,bodies);
  const w=WebAssembly, run=new w.Instance(new w.Module(new Uint8Array(b))).exports.run;
  return run()===3 && run()===5;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(indexedWord)} FILE# P1 @ SCRIPT> . S" WF-SCANNED @ . WF-COUNT @ . WM-PC @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 1 1 0$/, 'lazy native indexed call and large global offset');
const leafWord = add(`(() => {
  const w = WebAssembly;
  const leaf = new Uint8Array([0,97,115,109,1,0,0,0,
    1,6,1,96,1,127,1,127,3,2,1,0,7,7,1,3,97,100,100,0,0,
    10,9,1,7,0,32,0,65,1,106,11]);
  const add = new w.Instance(new w.Module(leaf)).exports.add;
  return add(41) === 42 && add(-42) === -41;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(leafWord)} FILE# P1 @ SCRIPT> . S" WF-COUNT @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 1$/, 'two calls reuse one native Forth word in an isolated page');
const divideWord=add(`(() => {
  const e=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${divBytes}]))).exports;
  for (const f of [e.a,e.b,e.c,e.d]) {
    try { f(7,0); return false; } catch (err) { if (!/zero/.test(err.message)) return false; }
  }
  try { e.a(-2147483648,-1); return false; } catch (err) { if (!/overflow/.test(err.message)) return false; }
  return e.a(-7,3)===-2 && e.b(-7,3)===1431655763 && e.c(-7,3)===-1 &&
    e.d(-7,3)===0 && e.c(-2147483648,-1)===0;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(divideWord)} FILE# P1 @ SCRIPT> . S" WF-COUNT @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 4$/, 'browser traps and recovers on all four compiled i32 division and remainder operations');
// Extra narrow locals keep the caller in the threaded VM. The unexported helper
// updates a global and reads memory. A later bounds trap must leave
// the global increment intact when the threaded caller uses its native word.
const helper=[0,35,0,65,1,106,36,0,32,0,40,2,0,35,0,106,11];
const caller=[1,64,127,32,0,105,26,32,0,65,2,110,16,0,11];
const bridgeBytes=[0,97,115,109,1,0,0,0,...sec(1,1,96,1,127,1,127),
  ...sec(3,2,0,0),...sec(5,1,0,1),...sec(6,1,127,1,65,0,11),
  ...sec(7,2,3,114,117,110,0,1,3,109,101,109,2,0),
  ...sec(10,2,helper.length,...helper,caller.length,...caller)];
new WebAssembly.Module(new Uint8Array(bridgeBytes));
const bridgeWord=add(`(() => {
  const {run,mem}=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${bridgeBytes}]))).exports;
  new Int32Array(mem.buffer)[1]=40;
  if(run(8)!==41 || run(8)!==42)return false;
  try { run(131072); return false; } catch(e) {}
  return run(8)===44;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(bridgeWord)} FILE# P1 @ SCRIPT> . S" WF-COUNT @ . WM-PC @ 0= 0= . WF-LOCALS @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 1 -1 4$/, 'threaded caller reuses a native helper with shared globals and memory');
const atomicBody=[0,32,0,32,1,254,23,2,4,32,0,254,16,2,4,11];
const atomicPair=[0,97,115,109,1,0,0,0,...sec(1,1,96,2,127,127,1,127),
  ...sec(3,1,0),...sec(5,1,3,1,1),...sec(7,1,1,102,0,0),...sec(10,1,atomicBody.length,...atomicBody)];
new WebAssembly.Module(new Uint8Array(atomicPair));
const pair=add(`(() => {
  const {f}=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${atomicPair}]))).exports;
  for(const i of [1,65532,-4]) { try { f(i,12); return false; } catch(e) {} }
  return f(65528,42)===42 && f(0,-2)===-2;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(pair)} FILE# P1 @ SCRIPT> . S" WF-AOT# @ . WM-PC @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 1 0$/, 'ahead of time atomic load/store checks alignment, offset and bounds');
// Store a sign-extended i32, then inspect both halves with i64.clz/ctz.
const atomic64Body=[0,32,0,32,1,172,254,24,3,8,
  32,0,254,17,3,8,121,167,65,8,116,32,0,254,17,3,8,122,167,114,11];
const atomic64Bytes=[0,97,115,109,1,0,0,0,...sec(1,1,96,2,127,127,1,127),
  ...sec(3,1,0),...sec(5,1,3,1,1),...sec(7,1,1,102,0,0),...sec(10,1,atomic64Body.length,...atomic64Body)];
const atomic64Script=`(() => {
  const {f}=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${atomic64Bytes}]))).exports;
  for(const i of [4,65528,-8]) { try { f(i,12); return false; } catch(e) {} }
  return f(65520,-8)===3 && f(0,1)===(63<<8) && f(8,0)===0x4040;
})()`;
const pair64=add(atomic64Script);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(pair64)} FILE# P1 @ SCRIPT> . S" WF-AOT# @ . WM-PC @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 1 0$/, 'native i64 atomic alignment, bounds, leading and trailing zeros');
// The table selects add, compare-exchange, or (by default) exchange.
const atomWord=add(`(() => {
  const b=new Uint8Array([0, 97, 115, 109, 1, 0, 0, 0, 1, 6, 1, 96, 1, 127, 1, 127, 3, 2, 1, 0, 5, 4, 1, 3, 1, 1, 7, 14, 2, 3, 109, 101, 109, 2, 0, 4, 116, 101, 115, 116, 0, 0, 10, 48, 1, 46, 0, 2, 64, 2, 64, 2, 64, 32, 0, 14, 2, 0, 1, 2, 11, 65, 0, 65, 9, 254, 30, 2, 0, 15, 11, 65, 0, 65, 9, 65, 2, 254, 72, 2, 0, 15, 11, 65, 0, 65, 17, 254, 65, 2, 0, 11]);
  const {test,mem}=new WebAssembly.Instance(new WebAssembly.Module(b)).exports;
  return test(0)===0 && test(1)===9 && test(1)===2 && test(-1)===2 && new Int32Array(mem.buffer)[0]===17;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(atomWord)} FILE# P1 @ SCRIPT> . P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1$/, 'branch table and single-agent atomic updates');
// Two integer cases update a local and loop. The default returns through
// an i64 local. Both routes must stay in Forth.
const mixedWord=add(`(() => {
  const b=new Uint8Array([0, 97, 115, 109, 1, 0, 0, 0, 1, 6, 1, 96, 1, 127, 1, 127, 3, 2, 1, 0, 5, 3, 1, 0, 1, 7, 12, 1, 8, 100, 105, 115, 112, 97, 116, 99, 104, 0, 0, 10, 65, 1, 63, 2, 1, 127, 1, 126, 66, 7, 33, 2, 3, 64, 2, 64, 2, 64, 2, 64, 32, 0, 14, 2, 0, 1, 2, 11, 32, 1, 65, 5, 106, 33, 1, 65, 1, 33, 0, 12, 2, 11, 32, 1, 65, 3, 108, 33, 1, 65, 2, 33, 0, 12, 1, 11, 32, 1, 32, 2, 167, 106, 15, 11, 0, 11]);
  const f=new WebAssembly.Instance(new WebAssembly.Module(b)).exports.dispatch;
  return f(0)===22 && f(1)===7 && f(-1)===7;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . S" 0 WX-PC !" P1 @ GIVE ${hex(mixedWord)} FILE# P1 @ SCRIPT> . S" WF-AOT# @ . WX-PC @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 1 0$/, 'mixed switch, i64 local and unreachable guard compile as one ARM64 word');
// Exercise reuse, mixed float widths, unaligned memory, a trap, SIMD and control flow.
const wideWord=add(`(() => {
  const b=new Uint8Array([0,97,115,109,1,0,0,0,1,27,5,96,1,126,1,126,96,2,125,124,1,124,96,1,127,1,126,96,1,127,1,127,96,1,127,1,124,3,6,5,0,1,2,3,4,5,3,1,0,1,7,47,6,6,109,101,109,111,114,121,2,0,4,119,105,100,101,0,0,4,99,97,108,99,0,1,3,109,101,109,0,2,5,108,97,110,101,115,0,3,6,110,101,115,116,101,100,0,4,10,102,5,10,0,32,0,66,3,126,66,127,124,11,14,0,32,0,67,0,0,0,63,148,187,32,1,160,11,14,0,32,0,66,121,55,0,0,32,0,41,0,0,11,32,0,32,0,253,1,3,0,253,12,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,253,142,1,253,24,3,11,26,0,32,0,4,124,68,0,0,0,0,0,0,12,64,5,68,0,0,0,0,0,0,0,192,11,11]);
  const e=new WebAssembly.Instance(new WebAssembly.Module(b)).exports;
  const ok=e.wide(4294967297n)===12884901890n && e.wide(-1n)===-4n &&
    e.calc(5,0.25)===2.75 && e.mem(1)===-7n && e.lanes(1)===0 &&
    e.nested(1)===3.5 && e.nested(0)===-2;
  try { e.mem(65534); } catch(err) { return ok; }
  return false;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(wideWord)} FILE# P1 @ SCRIPT> . S" WX-WORDS @ . WX-CALLS @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 3 5$/, 'compiled mixed words');
// The caller and both signatures are i32. Only the helper's private
// scratch value needs i64, so a register loop would cross JS every trip.
// A dead nop after return leaves this helper to the mixed Forth loop.
const inc64=[1,1,126,32,0,173,66,1,124,34,1,123,26,32,1,167,15,1,11];
const repeat32=[1,1,127,3,64,32,1,16,0,34,1,32,0,73,13,0,11,32,1,11];
const mixedLoopBytes=[0,97,115,109,1,0,0,0,...sec(1,1,96,1,127,1,127),...sec(3,2,0,0),
  ...sec(5,1,0,1),...sec(7,1,1,102,0,1),...sec(10,2,inc64.length,...inc64,repeat32.length,...repeat32)];
const mixedLoop=add(`new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${mixedLoopBytes}]))).exports.f(200)`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(mixedLoop)} FILE# P1 @ SCRIPT> . S" WX-LINKS @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+200\s+-1 C8$/, 'an integer loop calls a helper with i64 locals 200 times inside Forth');
// f loops over two nested i64 calls. The innermost word has an early
// return and a scratch local which must be zero on every invocation.
const nestedBytes=[0,97,115,109,1,0,0,0,1,11,2,96,1,126,1,126,96,1,127,1,126,3,4,3,0,0,1,7,9,2,1,102,0,2,1,103,0,1,10,60,3,22,1,1,126,32,0,80,4,64,0,11,32,0,32,1,124,66,1,124,34,1,15,11,6,0,32,0,16,0,11,28,1,1,126,66,1,33,1,3,64,32,1,16,1,33,1,32,0,65,1,107,34,0,13,0,11,32,1,11];
const nestedRef=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array(nestedBytes))).exports;
const linkedWide=add(`(() => {
  const e=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${nestedBytes}]))).exports;
  try { e.g(0n); return false; } catch (_) {}
  const start=performance.now(), n=e.f(500);
  console.log('nested-ms',Math.round(performance.now()-start));
  return n===${nestedRef.f(500)}n && e.g(-2n)===${nestedRef.g(-2n)}n;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(linkedWide)} FILE# P1 @ SCRIPT> . S" WX-LINKS @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+nested-ms \d+\s+true\s+-1 3EA$/, '1002 raw linked calls including trap recovery');
// Branch index 256 must not alias zero. A negative i32 selects the default.
// Like Wine's dispatcher, the final return has an unreachable constant after it.
const largeSwitch=add(`(() => {
  const b=[0,97,115,109,1,0,0,0,1,6,1,96,1,127,1,127,3,2,1,0,
    5,3,1,0,1,7,5,1,1,102,0,0];
  const labels=new Array(300).fill(0);
  labels[256]=1;
  const body=[1,64,127,2,64,2,64,32,0,14,172,2,...labels,1,11,65,7,15,11,65,9,15,65,127,11];
  const size=n=>[128|(n&127),n>>7];
  b.push(10,...size(body.length+3),1,...size(body.length),...body);
  const f=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array(b))).exports.f;
  return f(0)===7 && f(256)===9 && f(299)===7 && f(300)===9 && f(-1)===9;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(largeSwitch)} FILE# P1 @ SCRIPT> . S" WM-PC @ 0<> . WX-CALLS @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 -1 0$/, 'threaded caller keeps large branch tables in Forth');
// Extra locals keep these functions off the native compiler path. Compare
// unaligned loads with different offsets and exercise trap recovery.
const pairBody=op=>[1,64,127,2,64,65,0,14,172,2,...Array(301).fill(0),11,32,0,41,0,1,32,1,65,1,106,41,0,2,op,11];
const pairEq=pairBody(81),pairNe=pairBody(82);
const pairSized=b=>[128|(b.length&127),b.length>>7,...b];
const pairModule=[0,97,115,109,1,0,0,0,...sec(1,1,96,2,127,127,1,127),...sec(3,2,0,0),
  ...sec(5,1,0,1),...sec(7,3,1,101,0,0,1,110,0,1,1,109,2,0),
  10,...pairSized([2,...pairSized(pairEq),...pairSized(pairNe)])];
const compareLoads=add(`(() => {
  const f=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${pairModule}]))).exports;
  const b=new Uint8Array(f.m.buffer);
  if(f.e(0,16)!==1 || f.n(0,16)!==0)return false;
  b[26]=128;
  if(f.e(0,16)!==0 || f.n(0,16)!==1)return false;
  b[8]=128;b[1]=1;
  if(f.n(0,16)!==1)return false;
  b[19]=1;
  try{f.e(65528,16);return false;}catch(_){}
  try{f.n(0,65526);return false;}catch(_){}
  return f.e(0,16)===1 && f.n(0,16)===0;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(compareLoads)} FILE# P1 @ SCRIPT> . S" WM-PC @ 0<> . WX-CALLS @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 -1 0$/, 'threaded caller compares two i64 loads and traps at either boundary');
// A chain of eight i64 helpers should stay in the Forth dispatch loop.
const chain=[0,97,115,109,1,0,0,0,1,6,1,96,1,126,1,126,3,10,9,...Array(9).fill(0),
  7,5,1,1,102,0,8,10,65,9,7,0,32,0,66,1,124,11,
  ...Array.from({length:8},(_,i)=>[6,0,32,0,16,i,11]).flat()];
const chainResult=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array(chain))).exports.f(41n);
const deepWide=add(`new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${chain}]))).exports.f(41n)===${chainResult}n`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(deepWide)} FILE# P1 @ SCRIPT> . S" WX-LINKS @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 8$/, 'eight nested Wasm calls remain in Forth');
// The cold branch reaches two large helpers. Link the hot sibling first
// so the grandchild cannot exhaust the 1024-instruction budget.
const siblings = (() => {
  const sized = b => b.length < 128 ? [b.length,...b] :
    [128 | (b.length & 127),b.length >> 7,...b];
  const cold = Array(506).fill(1);
  const bodies = [
    [0,...cold,32,0,11],                         // identity
    [0,...cold,32,0,16,0,11],                    // cold chain
    [0,...Array(16).fill(1),32,0,66,1,124,11],   // x + 1
    [0,32,0,80,4,64,32,0,16,1,15,11,32,0,16,2,11]
  ];
  return [0,97,115,109,1,0,0,0,...sec(1,1,96,1,126,1,126),
    ...sec(3,4,0,0,0,0),...sec(7,1,1,102,0,3),10,...sized([4,...bodies.flatMap(sized)])];
})();
const sibRef=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array(siblings))).exports;
const sibTest=add(`new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${siblings}]))).exports.f(41n)===${sibRef.f(41n)}n`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(sibTest)} FILE# P1 @ SCRIPT> . S" WX-LINKS @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 1$/, 'native mixed direct sibling stays linked before cold grandchildren');
// Two large, cold siblings would leave no room for the small helpers.
// Call the same leaf both directly and through a second-level frame.
const lateLeaf = (() => {
  const sized = b => b.length < 128 ? [b.length,...b] :
    [128 | (b.length & 127),b.length >> 7,...b];
  const cold = [0,...Array(510).fill(1),32,0,11];
  const bodies = [cold,cold,[0,32,0,66,1,124,11],[0,32,0,16,2,11],
    [0,32,0,80,4,64,32,0,16,0,16,1,15,11,32,0,16,2,16,3,11]];
  return [0,97,115,109,1,0,0,0,...sec(1,1,96,1,126,1,126),
    ...sec(3,5,0,0,0,0,0),...sec(7,1,1,102,0,4),10,...sized([5,...bodies.flatMap(sized)])];
})();
const lateRef=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array(lateLeaf))).exports;
const lateTest=add(`new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${lateLeaf}]))).exports.f(41n)===${lateRef.f(41n)}n`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(lateTest)} FILE# P1 @ SCRIPT> . S" WX-LINKS @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 3$/, 'late small Wasm leaf stays in Forth at both depths');
// A hot i64 helper takes its host branch only on the first iteration.
// Pad that branch with 260 nops to exceed the former 256-byte link limit.
const rareBytes=[0,97,115,109,1,0,0,0,1,11,2,96,1,126,1,126,96,1,127,1,126,2,9,1,1,104,3,105,110,99,0,0,3,3,2,0,1,7,5,1,1,102,0,2,10,178,2,2,150,2,0,32,0,80,4,64,...Array(260).fill(1),32,0,16,0,15,11,32,0,66,1,124,11,24,1,1,126,3,64,32,1,16,1,33,1,32,0,65,1,107,34,0,13,0,11,32,1,11];
const rareWide=add(`(() => {
  let calls=0;
  const e=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${rareBytes}])),
    {h:{inc(x){calls++;return x+1n;}}}).exports;
  e.f(2); calls=0;
  const start=performance.now(), result=e.f(1000);
  console.log('rare-ms',Math.round(performance.now()-start));
  return result===1000n && calls===1;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(rareWide)} FILE# P1 @ SCRIPT> . S" WX-LINKS @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+rare-ms \d+\s+true\s+-1 3EA$/, 'linked helper resumes after a rare host call');
// Leave an i64 live over direct and indirect i32 calls, including a trap.
const mixedNativeBytes=[0,97,115,109,1,0,0,0,1,14,2,96,2,127,127,1,127,96,3,126,127,127,1,126,3,4,3,0,0,1,4,4,1,112,0,2,7,5,1,1,102,0,2,9,8,1,0,65,0,11,2,0,1,10,38,3,7,0,32,0,32,1,109,11,7,0,32,0,32,1,107,11,20,0,66,2,32,0,167,32,1,16,0,65,2,32,2,17,0,0,172,124,11];
const mixedNative=add(`(() => {
  const e=new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${mixedNativeBytes}]))).exports;
  try { e.f(84n,0,0); return false; } catch (_) {}
  return e.f(84n,2,1)===42n && e.f(84n,2,0)===23n;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(mixedNative)} FILE# P1 @ SCRIPT> . S" WX-NATIVE# @ ." P1 @ GIVE P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1 5$/, 'mixed Wasm calls ARM64 words directly and through a table');
const atomicWide=add(`(() => {
  const b=new Uint8Array([0,97,115,109,1,0,0,0,1,9,2,96,0,1,126,96,0,1,127,3,3,2,0,1,5,4,1,3,1,1,7,19,2,6,98,111,114,114,111,119,0,0,6,110,97,114,114,111,119,0,1,10,52,2,29,0,65,0,66,128,128,128,128,16,254,24,3,0,65,0,66,1,254,38,3,0,26,65,0,254,17,3,0,11,20,0,65,0,65,255,3,65,7,254,74,0,0,26,65,0,254,18,0,0,11]);
  const e=new WebAssembly.Instance(new WebAssembly.Module(b)).exports;
  return e.borrow()===4294967295n && e.narrow()===7;
})()`);
say(`PAGE-BOX P1 ! ${hex(WB)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . ${hex(atomicWide)} FILE# P1 @ SCRIPT> . P1 @ KILL-INSIDE`,
  /^-1 -1\s+true\s+-1$/, 'atomic borrow and narrow compare');
const {displayHost,mountNotepad}=require('../tools/notepad.js');
function typeAndRead(e,memory) {
  const edit=e.get_focus_hwnd(), buf=e.guest_alloc(32);
  if(!edit || !buf)throw new Error("No edit focus or scratch space");
  for(const c of "Fortx\bh")e.send_message(edit,258,c.charCodeAt(0),0);
  const n=e.get_edit_text(edit,buf,32);
  return String.fromCharCode(...new Uint8Array(memory.buffer,e.guest_to_wasm(buf),n));
}
if (process.env.WINE_WASM) {
  const notepad=!!process.env.WINE_NOTEPAD;
  const archive=process.env.WINE_PAK && fs.readFileSync(process.env.WINE_PAK);
  const files=require('../tools/winefiles');
  const binary=add(fs.readFileSync(process.env.WINE_WASM));
  const shell=notepad?fs.readFileSync('tools/notepad.htm','utf8'):'<!doctype html>';
  const html=add(shell+'<script>fetch("module.wasm").then(r=>r.arrayBuffer()).then(b=>globalThis.binary=b)</script>');
  const compile=add('globalThis.mod=new WebAssembly.Module(binary); WebAssembly.Module.exports(mod).length');
  const prepare=add(`(() => {
    const w=WebAssembly, host={memory:new w.Memory({initial:8192,maximum:8192,shared:true})};
    for(const imp of w.Module.imports(mod))if(imp.kind==='function')host[imp.name]=()=>0;
    ${notepad?`globalThis.view=(${displayHost})(host);`:''}
    ${archive?`(${files.mountStartup})((${files})(host,()=>wine.exports),pack);`:''}
    globalThis.env={host}; return host.memory.buffer.byteLength;
  })()`);
  const link=add('globalThis.wine=new WebAssembly.Instance(mod,env); Object.keys(wine.exports).length');
  const run=add('wine.exports.miss_observe_remaining()');
  say(`: FETCH-WASM 2DROP ${hex(binary)} FILE# C8 S" https://example.org/module.wasm" ; ' FETCH-WASM 'BOX-GET !`, '');
  say(`PAGE-BOX P1 ! S" https://example.org/" P1 @ PAGE-ADDRESS! . ${hex(html)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . MENU-TURNS P1 @ GET> . MENU-TURNS`, '-1 -1 -1 -1','fetch the Wine runtime');
  if(archive){
    const index=add(require('../tools/winepak')(archive));
    const fetchPack=add("fetch('pack.bin').then(r=>r.arrayBuffer()).then(b=>globalThis.pack=b);0");
    say(`: FETCH-PACK 2DROP ${hex(index)} FILE# C8 S" https://example.org/pack.bin" ; ' FETCH-PACK 'BOX-GET !`, '');
    say(`${hex(fetchPack)} FILE# P1 @ SCRIPT> . P1 @ GET> . MENU-TURNS`,/^0\s+-1 -1$/,'Wine fetch pack index');
  }
  for(const [step,id,re] of [['compile',compile,/^2\d{3}\s+-1$/],['memory',prepare,/^536870912\s+-1$/],['link',link,/^2\d{3}\s+-1$/],['run',run,/^-?\d+\s+-1$/]])
    say(`${hex(id)} FILE# P1 @ SCRIPT> .`,re,'Wine runtime '+step);
  say('S" WF-AOT# @ 0 > . WF-COUNT @ WF-AOT# @ = . WM-PC @ ." P1 @ GIVE', '-1 -1 0', 'Wine observer uses code compiled ahead of time');
  if(process.env.WINE_EXE) {
    const bytes=fs.readFileSync(process.env.WINE_EXE), exe=add(bytes);
    const optional=bytes.readUInt32LE(60)+24;
    if(bytes.readUInt16LE(optional)!==0x10b)throw new Error("Expected a PE32 executable");
    const entry=bytes.readUInt32LE(optional+28)+bytes.readUInt32LE(optional+16);
    const fetchApp=add("fetch('app.exe').then(r=>r.arrayBuffer()).then(b=>globalThis.exe=new Uint8Array(b));0");
    const load=add("new Uint8Array(env.host.memory.buffer).set(exe,wine.exports.get_staging());wine.exports.load_pe(exe.length)");
    say(`: FETCH-EXE 2DROP ${hex(exe)} FILE# C8 S" https://example.org/app.exe" ; ' FETCH-EXE 'BOX-GET !`, '');
    say(`${hex(fetchApp)} FILE# P1 @ SCRIPT> . P1 @ GET> . MENU-TURNS`,/^0\s+-1 -1$/,'Wine runtime fetch executable');
    say(`${hex(load)} FILE# P1 @ SCRIPT> .`,new RegExp('^'+entry+'\\s+-1$'),'Wine runtime load PE');
    // Same dummy callbacks and batches in both engines. A guest may exit
    // during the second batch when a host service returns zero.
    const reference=new WebAssembly.Module(texts[binary]);
    const host={memory:new WebAssembly.Memory({initial:8192,maximum:8192,shared:true})};
    for(const imp of WebAssembly.Module.imports(reference))if(imp.kind==='function')host[imp.name]=()=>0;
    if(notepad)displayHost(host);
    if(archive)files(host,()=>native)('baseq2/pak0.pak',archive.length,0,archive);
    const native=new WebAssembly.Instance(reference,{host}).exports;
    new Uint8Array(host.memory.buffer).set(bytes,native.get_staging());
    native.load_pe(bytes.length);
    function step(e,n,first){
      if(first)e.init_dx_com_thunks();
      e.run(n);
      return [e.get_eip(),e.get_esp(),e.get_eax(),e.get_ecx(),e.get_edx()].join(',');
    }
    // MoveWindow at block 377 repaints the editor. Give it a separate
    // turn so the phone can finish painting within the script budget.
    const batches=notepad?[1,24,11,32,60,64,64,32,32,32,24,1,32,32,32,32,32,32,32]:
      archive?[1,127,...Array(63).fill(128)]:process.env.WINE_LONG?[1,127,512,1024,1336]:[1,127];
    let requested=0;
    for(const n of batches){
      const first=requested===0;
      requested+=n;
      const expected=step(native,n,first);
      const block=add(`(${step})(wine.exports,${n},${first})`);
      say(`${hex(block)} FILE# P1 @ SCRIPT> .`,new RegExp('^'+expected+'\\s+-1$'),
        'Wine runtime registers match native Wasm after requesting '+(requested===1?'one guest block':requested+' guest blocks'));
    }
    if(notepad) {
      const created=add('view.windows.size>=2 && view.surfaces.size>0 && wine.exports.get_eip()!==0');
      say(`${hex(created)} FILE# P1 @ SCRIPT> .`,/^true\s+-1$/,'Notepad creates two windows with a live graphics surface');
      if(typeAndRead(native,host.memory)!=='Forth')throw new Error('Notepad reference edit failed');
      const mount=add(`globalThis.editor=(${mountNotepad})(wine.exports,env.host.memory,view);editor.ready`);
      say(`${hex(mount)} FILE# P1 @ SCRIPT> . MENU-TURNS`,/^true\s+-1$/,'Notepad paints the attached guest window');
      say('64 64 5 P1 @ INPUT> . MENU-TURNS 1 P1 @ PAGE-WANTS .','-1 -1','tap on the edit control requests the browser keyboard');
      for(const c of 'Fortx\bh')say(`${hex(c.charCodeAt(0))} 0 6 P1 @ INPUT> . MENU-TURNS`,'-1');
      const edit=add('editor.read()');
      say(`${hex(edit)} FILE# P1 @ SCRIPT> .`,/^Forth\s+-1$/,'Notepad accepts browser keys and backspace in the focused edit control');
      const pixels=add('editor.context.getImageData(8,45,60,22).data.some((v,i)=>i%4===0 && v<100)');
      say(`${hex(pixels)} FILE# P1 @ SCRIPT> .`,/^true\s+-1$/,'Notepad paints text inside the edit area');
    }
    if(process.env.WINE_GL){
      const probe=require('../tools/winegl');
      const checkGL=(source,want,label)=>{
        const id=add(source);
        say(`${hex(id)} FILE# P1 @ SCRIPT> .`,new RegExp('^'+want+'\\s+-1$'),'Wine GL '+label);
      };
      checkGL(`globalThis.wg=(${probe})(wine.exports,env.host.memory);wg.setup(false)`,'1','texture upload');
      checkGL('wg.draw(false);wg.sample()','16711680,255','software textured quad');
      checkGL('wg.draw(true);wg.sample()','255,16711680','flipped software textured quad');
      checkGL('wg.setup(true);true','true','enable command stream');
      for(const flip of [false,true]){
        checkGL(`(() => {
          const base=wg.encodeArrays(${flip}), b=env.host.memory.buffer;
          const h=new Uint32Array(b,base,8);
          const step=h[1]===65536 && h[0]===488?19:h[1]===65545 && h[0]===496?29:0;
          if(!step || h[0]!==wine.exports.gl_wat_stream_used() || h[6]!==32)return false;
          const v=new Float32Array(b,base+32,h[5]/4);
          return v[0]===-1 && v[step]===1 && v[7]===${+flip} && v[step+7]===${+!flip};
        })()`,'true','client array positions and texture coordinates, flip='+flip);
      }
    }
  }
  say('P1 @ KILL-INSIDE','');
}
if (process.env.WINE_FIXTURE) require("./wine-home.js")({ add, say, hex });
const RESP = add('<!doctype html><p>responsive</p><script>const q=matchMedia("(width >= 400px)"); q.onchange=e=>console.log("media",e.matches,e.isTrusted); console.log("start",q.matches);</script>');
say(`PAGE-BOX P1 !  ${hex(RESP)} FILE# 1 168 P1 @ SHOW-INSIDE .  P1 @ WAKE-PAGE .  0 0 0 P1 @ INPUT> .  1A4 200 8 P1 @ INPUT> .  1A4 200 8 P1 @ INPUT> .  168 200 8 P1 @ INPUT> .  P1 @ KILL-INSIDE`, /^-1 -1\s+start false\s+-1 media true true\s+-1 -1 media false true\s+-1$/, 'isolated viewport changes only notify on a matching transition');

const BUSY_RAF = add(`<!doctype html><body style="margin:0;background:#fff"><canvas id=c width=64 height=64 style="display:block;width:180px;height:180px"></canvas><div style="height:600px"></div><script>
const c=document.getElementById('c'), ctx=c.getContext('2d'), img=ctx.createImageData(64,64), u32=new Uint32Array(img.data.buffer);
window.frames=0; window.touches=0; window.busyMs=0;
c.addEventListener('pointerdown',()=>{touches++;});
c.addEventListener('pointerup',()=>{touches++;});
function paint(rgba){ u32.fill(rgba>>>0); ctx.putImageData(img,0,0); }
function tick(){
  if(busyMs>0){ const end=performance.now()+busyMs; while(performance.now()<end){} }
  frames++;
  paint(frames&1 ? 0xff332211 : 0xffaa6622);
  requestAnimationFrame(tick);
}
requestAnimationFrame(tick);
</script>`);
const RAF_STATE = add('[frames,touches].join(",")');
say(`PAGE-BOX P1 ! ${hex(BUSY_RAF)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 0 0 0 P1 @ INPUT> . 3 P1 @ PAGE-WANTS P1 @ PAGE-PAINTED P1 @ PAGE-INPUT-ACK`,
  '-1 -1 -1', 'busy rAF canvas page initializes and settles first frame');
say(`S" busyMs=35" P1 @ SCRIPT> DROP\nS" TICKS HZ 3E8 / 20 * - FRAME-AT !" P1 @ GIVE 10 PAGE-HURRY ! 0 0 0 P1 @ INPUT> . P1 @ PAGE-INPUT-PENDING? .`,
  '0 -1', 'busy 35 ms rAF times out at the 16 ms frame deadline and stays pending');
say(`3E8 P1 @ PAGE-INPUT-REPLIED? . P1 @ PAGE-INPUT-LATE? . P1 @ PAGE-WAKE-DUE? . P1 @ PAGE-DAMAGE . SWAP . . 3 P1 @ PAGE-WANTS P1 @ PAGE-PAINTED P1 @ PAGE-INPUT-ACK`,
  '-1 -1 -1 -1 0 B4', 'late rAF reply recovers tight scaled canvas damage rows and immediate wake');
say(`20 20 8 8 THEIRS 20 P1 @ TILE> . THEIRS @ U.`,
  '-1 FFAA6622', 'TILE> paints the scaled 2D canvas through SMOOTH-FAST-V with exact pixels');
say(`S" TICKS HZ 3E8 / 20 * - FRAME-AT !" P1 @ GIVE 10 PAGE-HURRY ! 0 0 0 P1 @ INPUT> . CLEAR-PAGE-TOUCHES 14 14 1 QUEUE-PAGE-TOUCH 14 14 3 QUEUE-PAGE-TOUCH\n3E8 PAGE-HURRY ! P1 @ PAGE-TOUCH> . 3E8 PAGE-HURRY ! P1 @ PAGE-TOUCH> . ${hex(RAF_STATE)} FILE# P1 @ SCRIPT> . P1 @ KILL-INSIDE`,
  /^-1 -1 3,2\s+-1$/, 'touch down and up preempt the next busy rAF frame without starting extra frames');

if (native) {
  const VIEW = add(fs.readFileSync('web/view.fth'));
  const BOXVIEW = add(fs.readFileSync('web/boxview.fth'));
  const BV_STUB = add(`HEX
: U> SWAP U< ; : MAX! DUP @ ROT MAX SWAP ! ; : RAM-ERASE ERASE ; : RAM-MOVE MOVE ;
VARIABLE SCRIPTS 2 SCRIPTS ! VARIABLE JS-AT 0 JS-AT ! VARIABLE JS-ROOM 1000000 JS-ROOM ! VARIABLE AWAKE 0 AWAKE !
VARIABLE LOGIN-LEN 0 LOGIN-LEN ! CREATE LOGIN-HOST 40 ALLOT
: LOGIN-SITE 2DROP 0 ; : FORGET-LOGIN ; : POST-ALLOWED? 2DROP 0 ; : LOGIN-CLEAN? 2DROP 0 ;
: HAS-SCRIPTS? -1 ; : OWN-DISK? 2DROP 0 ; : STORE-INIT 0 ; : STORE-CHOOSE 2DROP ;
VARIABLE STORE-ORIGIN# 0 STORE-ORIGIN# ! VARIABLE STORE-SCOPE 0 STORE-SCOPE !
: STORE-FIND DROP 0 ; : STORE-DATA DROP 0 0 ; : STORE-SAVE DROP 2DROP 0 ;
4000 CONSTANT STORE-LIMIT 4000 CONSTANT STORE-ROOM 4000 CONSTANT NET-ROOM
CREATE STORE-SCRATCH 40 ALLOT CREATE POST-TARGET 100 ALLOT VARIABLE POST-TARGET#
VARIABLE FORM-AT VARIABLE FORM-COUNT : POST-OPEN 2DROP 0 ; : FORM-NOTE ;
CREATE REQ-TEXT-AT 1000 ALLOT : OUT-GET-IN 2DROP 2DROP DROP 0 0 0 0 0 ;
: OVER-NOW ; : HAVE-PAGE ; : NO-PICTURES ; : PICTURE-DONE ; : GET-MINE ; : SIZES 0 ; : PICTURE-NEXT 2DROP 0 ;
: SHOW-PAGE ; : OPEN-URL 2DROP 0 ; : OPEN-TYPED 2DROP 0 ; : BACK-PAGE ;
VARIABLE OPENING? 0 OPENING? ! VARIABLE HASTE 0 HASTE ! VARIABLE TWIN 0 TWIN ! VARIABLE UNMADE 0 UNMADE !
VARIABLE FULL -99 FULL ! VARIABLE CANNOT-GO -98 CANNOT-GO !
: TREE-BESIDE ; : NO-TWIN ; : TRADE ; : ALONE-NOW ; : OTHER-BASE ; : BESIDE? DROP 0 ;
: SETTLED ; : TOP-LINE 0 ; : CANNOT -1 THROW ; : ESCAPED-KEY 1B ;
VARIABLE 'CAME : NO-CAME 0 ; ' NO-CAME 'CAME !
VARIABLE NOTE VARIABLE NOTE# 0 NOTE# ! VARIABLE NEW-ADDRESS VARIABLE NEW-ADDRESS# 0 NEW-ADDRESS# !
CREATE TYPED-ADDRESS 100 ALLOT
VARIABLE IMAGE-REVISION 0 IMAGE-REVISION ! VARIABLE #PICTURES 0 #PICTURES !
: IMAGE-SLOT DROP 0 ; : >IMAGE-TREE ; : >PIXELS ; : >NODE ; : IMAGE-KEY ; : IMAGE-BASE 0 ;
: IMAGE-W ; : >H ; : >W0 ; : >H0 ; : >ASKED ; : >STATE ; 100000 CONSTANT POOL# : PAGE-NOW 0 ;
VARIABLE 'REDRAW VARIABLE BV-REDRAWS 0 BV-REDRAWS ! : BV-MARK 2DROP 1 BV-REDRAWS +! ; ' BV-MARK 'REDRAW !
: #STUCK 0 ; : STUCK-AT DROP 0 0 ; : BURIED? DROP 0 ; : STUCK-BY DROP 0 ; VARIABLE EYE-Y VARIABLE EYE-H VARIABLE OVER#
`);
  say(`${hex(BV_STUB)} FILE# EVALUATE HEX ${hex(VIEW)} FILE# EVALUATE HEX : CSS-XY 0 XY ZOOM @ / 1 XY ZOOM @ / ; ${hex(BOXVIEW)} FILE# EVALUATE HEX`, '');
  say(`1 DOC# ! 1 ZOOM ! 0 VIEW-Y ! 0 FRAME-BUSY ! PAGE-BOX DUP 1 BOX-ON ${hex(BUSY_RAF)} FILE# 1 168 VIEW-BOX @ SHOW-INSIDE . VIEW-BOX @ WAKE-PAGE . 0 0 0 VIEW-BOX @ INPUT> . BOX-TOLD-Y @ . BOX-SYNC @ .`,
    '-1 -1 -1 0 0', 'BOX-ON starts with BOX-TOLD-Y=0 and BOX-SYNC=0');
  // Late rAF timeout recovered by BOX-TURN clears BOX-SYNC without a wasted what=9 turn,
  // and FRAME-BUSY defers new rAF turns while still prioritizing queued touches.
  say(`BOX-WANTS-DO S" busyMs=35" VIEW-BOX @ SCRIPT> DROP\nS" TICKS HZ 3E8 / 20 * - FRAME-AT !" VIEW-BOX @ GIVE BOX-TURN VIEW-BOX @ PAGE-INPUT-PENDING? . BOX-SYNC @ .`,
    '-1 -1', 'BOX-TURN times out on a 35 ms rAF and marks pending + sync');
  say(`BEGIN BOX-TURN VIEW-BOX @ PAGE-INPUT-PENDING? 0= UNTIL BOX-SYNC @ . BOX-TOLD-Y @ .`,
    '0 0', 'recovering a late rAF clears BOX-SYNC and preserves BOX-TOLD-Y without what=9');
  say(`-1 FRAME-BUSY ! TICKS HZ - BOX-TURN-AT ! S" TICKS HZ 3E8 / 20 * - FRAME-AT !" VIEW-BOX @ GIVE BOX-TURN VIEW-BOX @ PAGE-INPUT-PENDING? . ${hex(RAF_STATE)} FILE# VIEW-BOX @ SCRIPT> .`,
    /^0 2,0\s+-1$/, 'FRAME-BUSY yields one turn per busy streak so fast tile sweeps finish without IPC collision');
  say(`14 14 1 QUEUE-PAGE-TOUCH BOX-TURN ${hex(RAF_STATE)} FILE# VIEW-BOX @ SCRIPT> .`,
    /^2,1\s+-1$/, 'queued touch still delivers immediately even while FRAME-BUSY is active');
  say(`S" busyMs=0" VIEW-BOX @ SCRIPT> DROP\nTICKS HZ - BOX-TURN-AT ! S" TICKS HZ 3E8 / 20 * - FRAME-AT !" VIEW-BOX @ GIVE BOX-TURN ${hex(RAF_STATE)} FILE# VIEW-BOX @ SCRIPT> .`,
    /^3,1\s+-1$/, 'sustained FRAME-BUSY does not starve rAF on subsequent turns');
  say(`0 FRAME-BUSY ! 0 BV-REDRAWS ! 10 20 MISSED-ROWS BOX-TURN BOX-LATE @ . BV-REDRAWS @ . ${hex(RAF_STATE)} FILE# VIEW-BOX @ SCRIPT> .`,
    /^0 1 3,1\s+-1$/, 'BOX-LATE retries missed strips immediately before starting another script turn');
  say(`-1 FRAME-BUSY ! TICKS HZ - BOX-TURN-AT ! S" TICKS HZ 3E8 / 20 * - FRAME-AT !" VIEW-BOX @ GIVE BOX-TURN ${hex(RAF_STATE)} FILE# VIEW-BOX @ SCRIPT> .`,
    /^3,1\s+-1$/, 'clearing FRAME-BUSY re-arms the 1-turn grace period for the next busy streak');
  say(`0 FRAME-BUSY ! TICKS HZ - BOX-TURN-AT ! S" TICKS HZ 3E8 / 20 * - FRAME-AT !" VIEW-BOX @ GIVE BOX-TURN ${hex(RAF_STATE)} FILE# VIEW-BOX @ SCRIPT> . BOX-OFF`,
    /^4,1\s+-1$/, 'clearing FRAME-BUSY lets BOX-TURN dispatch the next rAF frame immediately');
}

if (!native) {
// step 3: what a page may ask of the world is judged outside, against the address WE noted for it
const NETPAGE = add('<!doctype html><body style="margin:0"><a href="/b?x=1&amp;y=2">first</a><br><a href="http://192.168.0.1/">second</a><script>console.log("awake")</script>');
const ASKS = [['next.html', 'location.href = "next.html"'], ['home', 'location.href = "http://127.0.0.1:8080/"'], ['again', 'location.reload()'],
  ['get', 'fetch("data.txt").then(r => r.text()).then(t => console.log("got", t), e => console.log("no", e.name))'],
  ['home-get', 'fetch("http://192.168.1.1/x").then(r => console.log("got", r.status), e => console.log("refused", e.name))'],
  ['other-get', 'fetch("https://other.example/x").then(r => r.text()).then(t => console.log("read", t), e => console.log("unread", e.name))']].map(([n, t]) => [n, add(t + '; 0')]);
const A = Object.fromEntries(ASKS);
say(`VARIABLE P3  VARIABLE P4  : J ( a u -- ) P3 @ JUDGED NIP 0= 0= . ;  VARIABLE FU  VARIABLE FN  : FAKE-GET ( url u -- a u code end u ) FN ! FU ! ." asked " FU @ FN @ TYPE SPACE S" hello" C8 FU @ FN @ ;  ' FAKE-GET 'BOX-GET !`, '');
say(`PAGE-BOX P3 !  S" file:///etc/x" P3 @ PAGE-ADDRESS! .  S" b" J  S" https://example.org/a/" P3 @ PAGE-ADDRESS! .  S" b" J  S" https://other.example/" J  S" http://172.32.0.1/" J  S" http://8.8.8.8/" J`, '0 0 -1 -1 -1 -1 -1', 'a page box knows no origin until we give it one; then links of the web are whole');
say(`S" http://192.168.1.1/" J  S" http://10.0.0.1/" J  S" http://127.0.0.1/" J  S" http://0x7f.1/" J  S" http://2130706433/" J  S" http://172.20.1.1/" J  S" http://169.254.169.254/" J  S" http://100.64.0.1/" J  S" http://0.0.0.0/" J  S" http://224.0.0.1/" J`, '0 0 0 0 0 0 0 0 0 0', 'the own network by number is refused, in any way of writing it');
say(`S" http://%31%32%37.0.0.1/" J  S" http://127.1/" J  S" http://0177.0.0.1/" J  S" http://user@10.0.0.1/" J  S" http:\\\\10.0.0.1\\x" J  S" http://10.0.0.1:80/" J  S" //10.0.0.1/x" J  S" HTTP://192.168.0.1./" J`, '0 0 0 0 0 0 0 0', 'odd spellings of the own network are refused, too');
say(`S" http://localhost../" J  S" http://disk../" J  S" http://127.0.0.1../" J  S" http://127.0x00000000000000001/" J  S" http://10.0x00000000000000001/" J  S" http://../" J  S" http://.a.b/" J`, '0 0 0 0 0 0 0', 'empty names between dots, and numbers too long for their kind, are refused');
say(`S" http://localhost/" J  S" http://a.localhost./" J  S" http://router.local/" J  S" http://nas.lan/" J  S" http://x.home.arpa/" J  S" http://printer/" J`, '0 0 0 0 0 0', 'names that lead home are refused');
say(`S" http://198.18.0.1/" J  S" http://198.19.255.1/" J  S" http://192.0.0.8/" J  S" http://198.20.0.1/" J  S" http://192.0.1.1/" J`, '0 0 0 -1 -1', 'benchmark nets and 192.0.0/24 are the own network, their neighbours are not');
say(`S" http://fritz.box/" J  S" http://nas.home/" J  S" http://pc.localdomain/" J  S" http://example.box.com/" J`, '0 0 0 -1', 'routers\' names: .box, .home, .localdomain');
say(`S" http://disk/" J  S" http://here/" J  S" http://[::1]/" J  S" file:///etc/passwd" J  S" javascript:alert(1)" J  S" ftp://example.org/" J  0 0 J`, '0 0 0 0 0 0 0', 'our disk, IPv6, other schemes and nothing are refused');
say(`-1 HOME-HERE !  PAGE-BOX P4 !  S" http://192.168.1.1/" P4 @ PAGE-ADDRESS! .  S" http://192.168.1.1/x" P4 @ JUDGED TYPE  S" http://10.0.0.2/" P4 @ JUDGED TYPE  P4 @ KILL-INSIDE  PAGE-BOX P4 !  S" http://10.0.0.1/" P4 @ JUDGED NIP .  P4 @ KILL-INSIDE`, '-1 http://192.168.1.1/xhttp://10.0.0.2/0', 'a page of the own network may ask it; the next box in its place knows no address');
say(`0 HOME-HERE !  PAGE-BOX P4 !  S" http://192.168.1.1/" P4 @ PAGE-ADDRESS! .  S" http://192.168.1.1/x" P4 @ JUDGED NIP .  P4 @ KILL-INSIDE`, '-1 0', 'but not if the user did not type the way there: HOME-OK');
say(`${hex(NETPAGE)} FILE# 1 168 P3 @ SHOW-INSIDE . P3 @ WAKE-PAGE . 0 0 0 P3 @ INPUT> .  14 8 P3 @ LINK> TYPE SPACE  14 1C P3 @ LINK> . . 14 100 P3 @ LINK> . .`, /^-1 -1\s+awake\s+-1 https:\/\/example\.org\/b\?x=1&y=2 0 0 0 0$/, 'LINK: the link under a finger, whole against our address; one into the home is refused');
say(`${hex(A['next.html'])} FILE# P3 @ SCRIPT> . P3 @ GO> . TYPE  ${hex(A.home)} FILE# P3 @ SCRIPT> . P3 @ GO> . . .  ${hex(A.again)} FILE# P3 @ SCRIPT> . P3 @ GO> . . .  P3 @ GO> . . .`, /^0\s+-1 1 https:\/\/example\.org\/a\/next\.html0\s+-1 -1 0 0 0\s+-1 2 0 0 -1 0 0$/, 'GO: where a script sends the page, judged; into the home it does not go; without a tap it adds nothing to Back');
say('14 8 5 P3 @ INPUT> . P3 @ GO> . TYPE  P3 @ GO> . . .', /^-1 0 https:\/\/example\.org\/b\?x=1&y=2-1 0 0$/, 'GO: a tap on a link is another page');
say(`64 64 3 P3 @ INPUT> .  ${hex(A['next.html'])} FILE# P3 @ SCRIPT> . P3 @ GO> . TYPE`, /^-1\s+0\s+-1 1 https:\/\/example\.org\/a\/next\.html$/, 'GO: a finger that goes, as after scrolling, is no tap: the page is replaced, Back keeps the last');
say(': END ( a u -- ) DUP GET-END# ! GET-END SWAP MOVE  P3 @ MAY-READ? . ;', '');
say(`1 GET-HOW !  S" https://EXAMPLE.org/x" END  S" example.org:443" END  S" http://example.org/" END  S" https://example.org:444/" END  S" https://example.org.evil/" END  2 GET-HOW !  S" https://other.example/" END`, '-1 0 0 0 0 -1', 'a fetch may read only what ends at its own origin; a script runs from anywhere');
say(`${hex(A.get)} FILE# P3 @ SCRIPT> . P3 @ GET> .`, /^0\s+-1 asked https:\/\/example\.org\/a\/data\.txt\s+got hello\s*-1$/, 'GET: a fetch of its own origin goes out with the address we made, and comes back');
say('VARIABLE TRIMMER PAGE-BOX TRIMMER ! S" HEX 55 19FFF000 ! 19FFF000 1 6 ASK . 19FFF000 @ . 7FFF000 1 6 ASK . 19FFF000 2 6 ASK . 8000001 1 6 ASK . 8000000 -1 6 ASK ." TRIMMER @ GIVE TRIMMER @ KILL-INSIDE',
  '-1 0 0 0 0 0', 'a returned heap page faults back as zero and only aligned in-heap ranges are accepted');
const largeFetch = add("fetch('large').then(r=>r.arrayBuffer()).then(b=>{let v=new Uint8Array(b); console.log(b.byteLength,v[0],v[v.length-1])});0");
say(`: BIG-GET 2DROP 3000000 A00000 2DUP ERASE 41 3000000 C! 42 39FFFFF C! C8 S" https://example.org/large" ; ' BIG-GET 'BOX-GET ! ${hex(largeFetch)} FILE# P3 @ SCRIPT> . P3 @ GET> .`,
  /^0\s+-1\s+10485760 65 66\s+-1$/, 'GET: a 10 MiB same-origin file reaches an ArrayBuffer intact');
const keepPart = add("fetch('large').then(r=>r.arrayBuffer()).then(b=>{let a=globalThis.parts||(globalThis.parts=[]);let v=new Uint8Array(b);v[0]=a.length+1;a.push(v);console.log(a.length,a[0][0],v[0],v[v.length-1])});0");
for (let i=1; i<=5; i++) {
  say(`${hex(keepPart)} FILE# P3 @ SCRIPT> . P3 @ GET> .`, new RegExp(`^0\\s+-1\\s+${i} 1 ${i} 66\\s+-1$`),
    'GET: retain ' + i + ' independent 10 MiB buffers across collections');
}
for (const [length, site, reason] of [['C00001', 'example.org', 'too large'], ['A00000', 'other.example', 'another origin']]) {
  say(`: REFUSED-GET 2DROP 3000000 ${length} C8 S" https://${site}/large" ; ' REFUSED-GET 'BOX-GET ! ${hex(A.get)} FILE# P3 @ SCRIPT> . P3 @ GET> .`,
    /^0\s+-1\s+no TypeError\s*-1$/, 'GET: refuse a large response from ' + reason);
}
say(`: HOMEWARD ( url u -- a u code end u ) 2DROP S" secret" C8 S" http://192.168.1.1/admin" ;  ' HOMEWARD 'BOX-GET !  ${hex(A.get)} FILE# P3 @ SCRIPT> . P3 @ GET> .  ' FAKE-GET 'BOX-GET !`, /^0\s+-1\s+no TypeError\s*-1$/, 'GET: what a redirect into the home answers does not go in');
say(`${hex(A['home-get'])} FILE# P3 @ SCRIPT> . P3 @ GET> .  ${hex(A['other-get'])} FILE# P3 @ SCRIPT> . P3 @ GET> .  P3 @ GET> .  P3 @ KILL-INSIDE`, /^0\s+-1\s+refused TypeError\s*-1 0\s+-1 asked https:\/\/other\.example\/x\s+unread TypeError\s*-1 -1$/, 'GET: into the home nothing goes out; what another origin answers a fetch does not go in');
say(`VARIABLE P6  VARIABLE OLD6  PAGE-BOX P6 !  S" https://example.org/a/" P6 @ PAGE-ADDRESS! .  ${hex(NETPAGE)} FILE# 1 168 P6 @ SHOW-INSIDE . P6 @ WAKE-PAGE . 0 0 0 P6 @ INPUT> .`, /^-1 -1 -1\s+awake\s+-1$/, 'GET: a box for the next test');
say(`P6 @ BOX-GEN BOX'S @ DUP OLD6 ! 1+ GET-GEN !  S" fresh" P6 @ ANSWERS> .  P6 @ KILL-INSIDE  PAGE-BOX P6 !  P6 @ BOX-GEN BOX'S @ OLD6 @ = .  P6 @ KILL-INSIDE`, '0 0', 'GET: an answer goes only into the box that asked, not into a newer one with its handle: each has its number');
// the second review: two tasks at the ports, a slow page, a dead handle, seeds
say('VARIABLE P2  PAGE-BOX P1 !  PAGE-BOX P2 !  S" : TILE-IN 1F4 MS -1 6B0003C ! ;" P1 @ GIVE  S" HEX : F 4000 FOR ABABABAB R@ 1- 4 * 6B01000 + ! NEXT ; F" P2 @ GIVE', '');
say('CREATE SMALL 10 ALLOT  CREATE GUARD 4000 ALLOT  GUARD 4000 ERASE  SMALL 10 ERASE  VARIABLE GO-ON  0 GO-ON !  VARIABLE RACED  5 RACED !', '');
say(': CLEAN? ( -- f ) -1 1000 FOR R@ 1- 4 * GUARD + @ 0= AND NEXT ;  : RACER BEGIN PAUSE GO-ON @ UNTIL  0 0 0 0 SMALL 10 P2 @ TILE> RACED ! ;  : PAUSES 64 FOR PAUSE NEXT ;', '');
say("' RACER S\" racer\" RUN-TASK 0= .  -1 GO-ON !  0 0 40 40 3000000 100 P1 @ TILE> .  PAUSES  RACED @ . CLEAN? .  P1 @ KILL-INSIDE  P2 @ KILL-INSIDE", '0 -1 0 -1', 'one port at a time: a second task\'s refused tile waits, and writes nothing of the first one\'s');
const SLOW = add('<!doctype html><p>x</p><script>setTimeout(() => { const t = Date.now(); while (Date.now() - t < 200); console.log("done") }, 0)</script>');
const SPIN = add('setTimeout(() => { for (;;); }, 0); 1');
say(`PAGE-BOX P1 ! ${hex(SLOW)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . : I3 ( -- ok? ticks ) TICKS 14 PAGE-HURRY ! 0 0 0 P1 @ INPUT> SWAP TICKS SWAP - ;`, '-1 -1');
say(': UNTIL-OK ( -- f ) 32 FOR I3 DROP IF R> DROP -1 EXIT THEN NEXT 0 ; : I3-LATE ( -- ) I3 HZ 3E8 / / 40 < . . ;', '');
say('I3-LATE 0 P1 @ PAGE-WANTS . UNTIL-OK .', /^-1 0 -1\s+done\s+-1$/, 'a busy 20 ms port returns without a reply and later resumes to completion');
say(`${hex(SPIN)} FILE# P1 @ SCRIPT> .`, /^1\s+-1$/, 'schedule a new runaway timer after the first callback completes');
say('7D0 P1 @ LIMIT-INSIDE I3-LATE P1 @ I-STATE @ .', '-1 0 0', 'the first slice of a runaway callback returns on the port deadline');
say(': I3S ( -- slices | 0 ) 0 100 FOR P1 @ I-STATE @ IF R> DROP EXIT THEN I3 DROP IF R> 2DROP 0 EXIT THEN 1+ NEXT DROP 0 ;', '');
// Charge the box across a bounded number of port turns. Host wall time
// also includes time when QEMU is descheduled and the guest cannot run.
say('I3S 8 U< 0= . P1 @ I-STATE @ . P1 @ I-RESULT . 0 0 0 P1 @ INPUT> . P1 @ KILL-INSIDE', '-1 3 1 0',
  'repeated port slices reach the watchdog limit and the dead box cannot answer');
say('PAGE-BOX P1 !  P1 @ KILL-INSIDE  CREATE TMP 10 ALLOT  P-ASKED TMP 4 P1 @ BOX> .  TMP P-ASKED 4 P1 @ >BOX .  0 0 0 P1 @ INPUT> .  P1 @ ITS-ADDRESS NIP .', '0 0 0 0', 'the handle of a dead box reaches nothing');
say('A-SEED A-SEED SWAP 41C64E6D * - TICKS - ABS 100000 > .', '-1', 'a seed is not the last one times a number and the clock');
say(': FAKE-HTTP ( url u -- a u ) TYPE SPACE  S" http://127.0.0.1/" \'HOP-OK? @ EXECUTE .  7F000001 \'DIAL-OK? @ EXECUTE .  C0A80101 \'DIAL-OK? @ EXECUTE .  5DB8D822 \'DIAL-OK? @ EXECUTE .  S" https://example.org/z" \'HOP-OK? @ EXECUTE .  S" hi" ;', '');
say("' FAKE-HTTP 'STUB-GET !", '');
say("S\" https://example.org/\" 0 OUT-GET TYPE SPACE . TYPE SPACE  'HOP-OK? @ . 'DIAL-OK? @ .  S\" http://10.0.0.1/\" 0 OUT-GET . 2DROP 2DROP  S\" http://10.0.0.1/\" -1 OUT-GET 2DROP . 2DROP", 'https://example.org/ 0 0 0 -1 -1 https://example.org/end 0 hi 0 0 0 http://10.0.0.1/ -1 -1 -1 -1 -1 0', 'going out for a page: a redirect or an address of the home is refused, unless the page is of the home; the hooks are put back');
say(': LARGE-HTTP 2DROP C8 HTTP-CODE ! 0 WHY# ! ROOM-AT @ 10000 ;  : REGION-RESTORED? ROOM-AT @ 1234 = ROOM# @ 5678 = AND ;  1234 5678 REGION  \' LARGE-HTTP \'STUB-GET !', '');
say('S" https://example.org/script.js" 0 3500000 100000 OUT-GET-IN 2DROP C8 = SWAP 10000 = ROT 3500000 = AND AND . REGION-RESTORED? .  S" http://127.0.0.1/" 0 3500000 100000 OUT-GET-IN . . . . .', '-1 -1 0 0 0 0 0', 'larger public script buffer uses reserved memory, preserves the old region and the network guard');
say(': FAILED-HTTP 2DROP -9 THROW ;  : LARGE-FAIL S" https://example.org/script.js" 0 3500000 100000 OUT-GET-IN 2DROP 2DROP DROP ;  \' FAILED-HTTP \'STUB-GET !  \' LARGE-FAIL CATCH -9 = . REGION-RESTORED? .', '-1 -1', 'the old region is restored on a failed larger request');
say('PAGE-BOX P1 !  S" : INPUT-IN 1B 6B00018 ! -1 6B0003C ! ;" P1 @ GIVE  0 0 0 P1 @ INPUT> . 2 P1 @ PAGE-WANTS .  78 0 6 P1 @ INPUT> . 2 P1 @ PAGE-WANTS .  P1 @ KILL-INSIDE', '-1 0 -1 78', 'a box cannot make up a key: only the one we gave it comes back');
say('PAGE-BOX P1 !  S" : PAGE-IN -5 6B00010 ! 7FFFFFFF 6B00014 ! REPLIED ;  : TILE-IN -1 6B00000 ! 0 6B0003C ! ;" P1 @ GIVE', '');
say(`${hex(PAGES[0])} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ PAGE-SIZE . .  0 0 10 10 THEIRS 40 P1 @ TILE> .`, '-1 100000 0 0', 'a box that lies: its size is cut to what may be, a tile it does not paint is not taken');
say('0 0 0 10 THEIRS 40 P1 @ TILE> . 0 0 4001 1 THEIRS 40 P1 @ TILE> . 0 0 400 400 THEIRS 40 P1 @ TILE> . P1 @ I-STATE @ .', '0 0 0 1', 'sizes of tiles that are not asked for: 0 wide, too wide, more than a tile has');
say('S" : TILE-IN BEGIN AGAIN ;" P1 @ GIVE  3E8 P1 @ LIMIT-INSIDE  0 0 10 10 THEIRS 40 P1 @ TILE> . P1 @ I-STATE @ .', '0 3', 'a box that does not answer dies, and the prompt is ours');
say('P1 @ KILL-INSIDE', '');
// Hardware MMU guard pages for Wasm linear memory (EL1/EL0 QEMU ARM64 only).
const hwLeb = n => n < 128 ? [n] : [128 | (n & 127), ...hwLeb(n >>> 7)];
const hwSec = (id, data) => [id, ...hwLeb(data.length), ...data];
const hwPad = Array(128).fill(1);
const hwChain = [65, 0, 4, 64, 65, 0, 17, 0, 0, 11]; // forces WB-BUILD (WF-CHAIN-ABI = -1, WF-HW? = -1), never WB-AOT!
const hwBody = (...ops) => [...hwLeb(ops.length + hwChain.length + 2), 0, ...hwChain, ...ops, 11];
const hwExtra = Array(256).fill([3, 0, 0, 11]).flat();
const hwExtraTypes = Array(256).fill(0);
// Functions:
// 0: ld8(p)->i32       1: st8(p,v)         2: ld32(p)->i32       3: st32(p,v)
// 4: ld32_off8(p)->i32 5: st32_off8(p,v)   6: ld32_128k(p)->i32  7: copy32(d,s)
// 8: store_then_oob(p,v,q)->i32
// 9: callee_oob(p)->i32 (direct BL target)
// 10: nested_cs(a,b,c,d,p)->i32 (keeps 4 hot locals in callee-saved x11..x14 across BL!)
// 11: atom_ld32(p)->i32  12: atom_add32(p,v)->i32
const hwMod1 = [0, 97, 115, 109, 1, 0, 0, 0,
  ...hwSec(1, [5,
    96, 0, 0,                                  // 0: ()->()
    96, 1, 127, 1, 127,                        // 1: (i32)->i32
    96, 2, 127, 127, 0,                        // 2: (i32,i32)->()
    96, 3, 127, 127, 127, 1, 127,              // 3: (i32,i32,i32)->i32
    96, 5, 127, 127, 127, 127, 127, 1, 127]),  // 4: (5xi32)->i32
  ...hwSec(3, [...hwLeb(13 + 256), 1, 2, 1, 2, 1, 2, 1, 2, 3, 1, 4, 1, 3, ...hwExtraTypes]),
  ...hwSec(4, [1, 112, 0, 1]),                 // 1-slot funcref table for hwChain
  ...hwSec(5, [1, 1, 1, 4]),                   // memory initial=1, max=4
  ...hwSec(7, [14,
    3, 109, 101, 109, 2, 0,                    // "mem"
    3, 108, 100, 56, 0, 0,                     // "ld8"
    3, 115, 116, 56, 0, 1,                     // "st8"
    4, 108, 100, 51, 50, 0, 2,                 // "ld32"
    4, 115, 116, 51, 50, 0, 3,                 // "st32"
    4, 108, 100, 111, 56, 0, 4,                // "ldo8"
    4, 115, 116, 111, 56, 0, 5,                // "sto8"
    5, 108, 100, 49, 50, 56, 0, 6,             // "ld128"
    4, 99, 112, 51, 50, 0, 7,                  // "cp32"
    3, 115, 116, 116, 0, 8,                    // "stt"
    3, 99, 97, 108, 0, 9,                      // "cal"
    4, 110, 101, 115, 116, 0, 10,              // "nest"
    3, 97, 108, 100, 0, 11,                    // "ald"
    4, 97, 97, 100, 100, 0, 12]),              // "aadd"
  ...hwSec(10, [...hwLeb(13 + 256),
    ...hwBody(...hwPad, 32, 0, 45, 0, 0),                                       // 0: i32.load8_u 0
    ...hwBody(...hwPad, 32, 0, 32, 1, 58, 0, 0),                                // 1: i32.store8 0
    ...hwBody(...hwPad, 32, 0, 40, 2, 0),                                       // 2: i32.load 0
    ...hwBody(...hwPad, 32, 0, 32, 1, 54, 2, 0),                                // 3: i32.store 0
    ...hwBody(...hwPad, 32, 0, 40, 2, 8),                                       // 4: i32.load offset=8
    ...hwBody(...hwPad, 32, 0, 32, 1, 54, 2, 8),                                // 5: i32.store offset=8
    ...hwBody(...hwPad, 32, 0, 40, 2, ...hwLeb(0x20000)),                       // 6: i32.load offset=0x20000
    ...hwBody(...hwPad, 32, 0, 32, 1, 40, 2, 0, 54, 2, 0),                      // 7: copy32(dst,src)
    ...hwBody(...hwPad, 32, 0, 32, 1, 54, 2, 0, 32, 2, 40, 2, 0),               // 8: store(p,v); load(q)
    ...hwBody(...hwPad, 32, 0, 40, 2, 0, 65, 1, 106),                           // 9: callee_oob(p)
    ...hwBody(...hwPad,                                                          // 10: nested_cs(a,b,c,d,p)
      32, 0, 32, 1, 106, 32, 2, 106, 32, 3, 106,
      32, 4, 16, 9, 106,
      32, 0, 106, 32, 1, 106, 32, 2, 106, 32, 3, 106),
    ...hwBody(...hwPad, 32, 0, 254, 16, 2, 0),                                  // 11: i32.atomic.load 0
    ...hwBody(...hwPad, 32, 0, 32, 1, 254, 30, 2, 0),                           // 12: i32.atomic.rmw.add(p,v) + 3rd ignored
    ...hwExtra])];
const hwMod0 = [0, 97, 115, 109, 1, 0, 0, 0,
  ...hwSec(1, [3, 96, 0, 0, 96, 1, 127, 1, 127, 96, 2, 127, 127, 0]),
  ...hwSec(3, [...hwLeb(2 + 256), 1, 2, ...hwExtraTypes]),
  ...hwSec(4, [1, 112, 0, 1]),
  ...hwSec(5, [1, 1, 0, 1]),                   // memory initial=0, max=1
  ...hwSec(7, [3, 3, 109, 101, 109, 2, 0, 3, 108, 100, 56, 0, 0, 3, 115, 116, 56, 0, 1]),
  ...hwSec(10, [...hwLeb(2 + 256),
    ...hwBody(...hwPad, 32, 0, 45, 0, 0),
    ...hwBody(...hwPad, 32, 0, 32, 1, 58, 0, 0),
    ...hwExtra])];
const HW_GUARD_TEST = add(`(() => {
  const mustTrap = fn => { try { fn(); return false; } catch (e) { return e instanceof WebAssembly.RuntimeError; } };
  const e = new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${hwMod1}]))).exports;
  window.__hw = e;
  let u8 = new Uint8Array(e.mem.buffer), dv = new DataView(e.mem.buffer);
  // 1. Multi-page demand-zero + JS/Wasm coherence + straddling page 0->1
  if (e.ld32(0) !== 0 || e.ld32(4096) !== 0 || e.ld32(65532) !== 0) return 'zero';
  e.st32(0, 0x11223344); e.st32(4092, 0x55667788); e.st32(65532, 0x12345678);
  if (dv.getUint32(0, true) !== 0x11223344 || dv.getUint32(4092, true) !== 0x55667788 || dv.getUint32(65532, true) !== 0x12345678) return 'w2j';
  dv.setUint32(8192, 0x2468ace0, true); u8[65535] = 0xab;
  if ((e.ld32(8192) >>> 0) !== 0x2468ace0 || e.ld8(65535) !== 0xab) return 'j2w';
  e.cp32(12288, 0);
  if (dv.getUint32(12288, true) !== 0x11223344) return 'cp32';
  // 2. Boundary, straddle, 32-bit wraparound, large offset, copy32 OOB, store-before-trap
  if (!mustTrap(() => e.ld8(65536)) || !mustTrap(() => e.st8(65536, 1))) return 'edge';
  const prevEnd = dv.getUint16(65534, true);
  if (!mustTrap(() => e.ld32(65534)) || !mustTrap(() => e.st32(65534, 0xdeadbeef))) return 'straddle';
  if (dv.getUint16(65534, true) !== prevEnd) return 'straddle-mut';
  dv.setUint32(4, 0x33333333, true);
  if (!mustTrap(() => e.ldo8(-4)) || !mustTrap(() => e.sto8(-4, 0x99999999))) return 'wrap';
  if (dv.getUint32(4, true) !== 0x33333333) return 'wrap-mut';
  if (!mustTrap(() => e.ld128(0))) return 'large-off';
  if (!mustTrap(() => e.cp32(65536, 0)) || !mustTrap(() => e.cp32(0, 65536))) return 'cp32-oob';
  if (!mustTrap(() => e.stt(16, 0x0cafe001, 65536))) return 'stt';
  if (dv.getUint32(16, true) !== 0x0cafe001) return 'stt-commit';
  // 3. Nested BL with callee-saved x11..x14 active -> hardware trap -> clean recovery
  dv.setUint32(32, 100, true);
  if (e.nest(1, 2, 3, 4, 32) !== 121) return 'nest-pre';
  if (!mustTrap(() => e.nest(1, 2, 3, 4, 65536))) return 'nest-trap';
  if (e.nest(5, 6, 7, 8, 32) !== 153) return 'nest-post';
  // 4. memory.grow(2): previously OOB addresses succeed, new boundary traps
  if (e.mem.grow(2) !== 1) return 'grow';
  u8 = new Uint8Array(e.mem.buffer); dv = new DataView(e.mem.buffer);
  if (e.ld32(0) !== 0x11223344 || e.ld32(4092) !== 0x55667788) return 'grow-keep';
  e.st32(65534, 0x0a0b0c0d); e.st32(131072, 0x01020304); e.st32(196604, 0x05060708);
  if (e.ld32(65534) !== 0x0a0b0c0d || e.ld128(0) !== 0x01020304 || dv.getUint32(196604, true) !== 0x05060708) return 'grow-rw';
  if (!mustTrap(() => e.ld8(196608)) || !mustTrap(() => e.ld32(196606))) return 'grow-edge';
  // 5. Atomic misaligned trap + atomic OOB hardware trap + in-bounds atomic RMW
  if (!mustTrap(() => e.ald(2))) return 'atom-align';
  if (!mustTrap(() => e.ald(196608))) return 'atom-oob-ld';
  if (!mustTrap(() => e.aadd(196608, 1, 0))) return 'atom-oob-rmw';
  dv.setUint32(4096, 40, true);
  if (e.aadd(4096, 7, 0) !== 40 || dv.getUint32(4096, true) !== 47) return 'atom-ok';
  // 6. Empty initial=0 memory: offset 0 traps until grow(1)
  const e0 = new WebAssembly.Instance(new WebAssembly.Module(new Uint8Array([${hwMod0}]))).exports;
  if (!mustTrap(() => e0.ld8(0)) || !mustTrap(() => e0.st8(0, 1))) return 'empty-trap';
  if (e0.mem.grow(1) !== 0) return 'empty-grow';
  e0.st8(0, 99);
  if (e0.ld8(0) !== 99 || !mustTrap(() => e0.ld8(65536))) return 'empty-after';
  // Re-bind back to e for COW/DISCARD tests outside
  e.st32(0, 0x01234567);
  return e.ld32(0) === 0x01234567 ? 'pass' : 'rebind';
})()`);
const HW_WRITE1 = add('__hw.st32(0, 0x11111111); __hw.ld32(0).toString(16)');
const HW_WRITE2 = add('const old = __hw.ld32(0); __hw.st32(0, 0x22222222); old.toString(16) + "," + __hw.ld32(0).toString(16)');
const HW_READ0 = add('__hw.ld32(0).toString(16)');
say(`VARIABLE HW1 VARIABLE HW2 PAGE-BOX HW1 ! ${hex(WB)} FILE# 1 168 HW1 @ SHOW-INSIDE . HW1 @ WAKE-PAGE . ${hex(HW_GUARD_TEST)} FILE# HW1 @ SCRIPT> .`,
  /^-1 -1\s+pass\s+-1$/, 'hardware MMU guard pages: coherence, boundaries, straddle, wraparound, large offset, nested BL, grow, atomics and empty memory');
say(`S" HEX WF-HW-GUARD @ . WB-HW-AVAIL @ . WB-HW-ACTIVE @ . WB-WORDS @ 0D U< . WB-DECODED @ ." HW1 @ GIVE HW1 @ 724 + @ 0= .`,
  '-1 -1 -1 0 0 0', 'hardware MMU guard is active inside QEMU page box with live EL1 guard L2 table and chain-compiled words');
// COW isolation: COPY-INSIDE drops guard L2 on parent and child, preventing stale writable COW aliases.
say(`HW1 @ COPY-INSIDE DUP NEW-BOX-SLOT ' BOX-WASM-GUARD 7 OVER PORT HW2 ! HW1 @ 724 + @ . HW2 @ 724 + @ . ${hex(HW_WRITE1)} FILE# HW1 @ SCRIPT> . ${hex(HW_WRITE2)} FILE# HW2 @ SCRIPT> . ${hex(HW_READ0)} FILE# HW1 @ SCRIPT> .`,
  /^0 0 11111111\s+-1 1234567,22222222\s+-1 11111111\s+-1$/, 'COPY-INSIDE drops guard aliases and preserves COW isolation across both boxes');
// DISCARD-INSIDE drops overlapping guard L2 and flushes TLB so next Wasm read faults in zero.
say(`HW1 @ 710 + @ 1 HW1 @ DISCARD-INSIDE . HW1 @ 724 + @ . ${hex(HW_READ0)} FILE# HW1 @ SCRIPT> .`,
  /^-1 0 0\s+-1$/, 'DISCARD-INSIDE drops overlapping guard table and faults fresh zeros into Wasm');
say('HW1 @ KILL-INSIDE HW2 @ KILL-INSIDE', '');
say('THE-PAGE-MOULD @ KILL-INSIDE .INSIDE', /^1  mould/, 'all boxes are gone but the mould of all');
}
}

let failed = 0, good = 0;
const head = Buffer.alloc(8 * texts.length); let at = head.length;
const body = texts.map((t, i) => { head.writeUInt32LE(at, 8 * i); head.writeUInt32LE(t.length, 8 * i + 4); const b = Buffer.concat([t, Buffer.alloc(4 + (-t.length & 3))]); at += b.length; return b; });
(async () => {
  if (native) console.log('macOS ARM64 cooperative page tests' + (quake ? ', software WebGL' : ''));
  const dir = native ? fs.mkdtempSync('build/mac/page-') : '';
  if (native) process.on('exit', () => fs.rmSync(dir, {recursive: true, force: true}));
  const input = native ? dir + '/data' : quake ? 'build/wine-quake2-input.bin' : 'build/pageinside.bin';
  if (quake && at >= 0x10000000) throw new Error('Quake II fixture overlaps the test page pool');
  fs.writeFileSync(input, Buffer.concat([head, ...body]));
  const virt = process.env.VIRT_IMG || 'build/virt.img';
  const kernel = quake && !native ? require('./wine-quake.js').largePoolImage(virt) : virt;
  const cpu = process.env.TCG || process.platform !== 'darwin' || process.arch !== 'arm64' ? ['-cpu', 'cortex-a53'] : ['-cpu', 'host', '-accel', 'hvf'];
  // Let TCG count instructions for timing-sensitive functional tests
  // when host contention would consume the guest's watchdog budget.
  if (process.env.ICOUNT && !process.env.TCG) throw Error('Use TCG=1 with ICOUNT=1');
  if (process.env.ICOUNT) cpu.push('-accel', 'tcg', '-icount', 'shift=0,align=off,sleep=off');
  const q = native ? macOS.pages(dir, input, 0x50000000) : spawn('qemu-system-aarch64', ['-M', 'virt', '-m', quake ? '1024' : '512', ...cpu,
    '-kernel', kernel, '-device', `loader,file=${input},addr=0x50000000,force-raw=on`,
    '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']);
  q.on('close', (c, sig) => { console.log('FAIL the host ended', c, sig, got.slice(-280)); process.exit(1); });
  process.on('exit', () => q.kill('SIGKILL')); for (const s of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.on(s, () => process.exit(1));
  let got = ''; q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d);
  while (!got.includes('\n')) await sleep(5);
  if (!native) await sleep(300);
  // Like test/dom.js, accept TIME in seconds for slow or busy hosts.
  const max = 1000 * (+process.env.TIME || (process.env.TCG ? 300 : 60));
  const steps = [['HEX 50000000 PHYS CONSTANT AT..', ''], ...lines];
  for (let i = 0; i < steps.length; i++) {
    const [l, want, what, also, poll] = steps[i];
    const parts = l.split('\n');
    for (const [j, part] of parts.entries()) {
      // The console answers " .." while compiling a multiline definition.
      // Only the final line has to return to the interpreter with " ok".
      const prompt = j + 1 === parts.length ? / ok\r\n$/ : / (?:ok|\.\.)\r\n$/;
      got = ''; q.stdin.write(part + '\r'); const t = Date.now();
      while (!prompt.test(got) && Date.now() - t < max) {
        await sleep(2);
        if (/ \?( line \S+ )?\r\n$|fault.*\r\n$/.test(got)) {
          const length = got.length;
          await sleep(200);
          if (length === got.length && !prompt.test(got)) break;
        }
      }
      if (!prompt.test(got)) {
        if (Date.now() - t >= max) got += '[no end]';
        break;
      }
    }
    const s = got.replace(parts.at(-1), '').replace(/\r/g, '').replace(/ ok\n$/, '').trim();
    // Only repeat explicit observation steps. Never replay user input.
    if (poll && poll.pending.test(s) && (!also || also(s)) && (!poll.ready || !poll.ready(s)) && poll.remaining > 0) {
      poll.remaining--;
      i--;
      continue;
    }
    if (want === undefined) { console.log('    ', what + ':', s); continue; }
    const ok = (typeof want === 'string' ? s === want : want.test(s)) && (!also || also(s));
    if (!ok || what) { console.log(ok ? 'ok  ' : 'FAIL', what || l.slice(0, 100), ok ? s.replace(/^-1 /, '').replace(/^shown -1 /, '') : '-> ' + JSON.stringify(s.slice(-400))); failed += !ok; good += ok; }
    if (!ok && (quake || !what)) process.exit(1);
  }
  console.log(good, 'good,', failed ? failed + ' failed' : 'none failed'); process.exit(failed ? 1 : 0);
})();
