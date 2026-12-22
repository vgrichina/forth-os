#!/usr/bin/env node
// Kernel-free test of the actual Forth keyboard, touch and row refresh logic.
const fs = require('fs'), {execFileSync: run} = require('child_process');
const write = (name, text) => (fs.writeFileSync(name,text), name);
run('node', ['tools/elf32.js']);
const paper = fs.readFileSync('forth/paper.fth','utf8');
const request = paper.slice(paper.indexOf(': PAPER-REGION?'), paper.indexOf('14 BUFFER PEN'));
const render = paper.slice(paper.indexOf('14 BUFFER PEN'), paper.indexOf('40 BUFFER KDRV-SQUARE')).replace(/^CODE GLYPH .*$/m,
  `CODE GLYPH p -- { const a=at(p), stride=at(p+4), font=at(p+8), ink=at(p+12), bg=at(p+16); for(let y=0;y<46;y++) for(let x=0;x<15;x++) B[a+y*stride+x]= B[font+Math.floor(y/3)] & (128>>(x>>1)) ? ink : bg; } ;`)
  .replace(/: PAPER .*$/m,'');
const stub = `HEX
VARIABLE FB 800000 FB ! VARIABLE STRIDE 4E0 STRIDE !
VARIABLE IDLE VARIABLE KDRV-MAP-SHARED
VARIABLE SEND VARIABLE FB-FD
: PTR ;
CODE COPY-ROWS p n -- { B.copyWithin(p+0x200000,p,p+n); } ;
: FB-SYNC UPDATE @ STRIDE @ * FB @ + UPDATE C + @ STRIDE @ * COPY-ROWS ;
: KKEY-RECORD-SEND ;
' KKEY-RECORD-SEND SEND !
CODE TICKS -- performance.now()|0 ;
VARIABLE FBINK-MOCK-EXISTS VARIABLE FBINK-MOCK-CHECKS
CODE FBINK-ACCESS path mode zero nr -- { const end=B.indexOf(0,path); if(String.fromCharCode(...B.slice(path,end))!=='/mnt/us/libkh/bin/fbink'||mode!==0||zero!==0||nr!==33) throw Error("FBInk access: F_OK expected"); } ;
: SYS3 FBINK-ACCESS 1 FBINK-MOCK-CHECKS +! FBINK-MOCK-EXISTS @ IF 0 ELSE -2 THEN ;
CODE PAPER-EXEC name argv -- 0 { const z=a=>String.fromCharCode(...B.slice(a,B.indexOf(0,a))); const args=[]; for(let a=argv;at(a);a+=4) args.push(z(at(a))); if(z(name)!==args.shift()) throw Error('FBInk argv[0]'); const line=z(name).endsWith('/eips') ? 'eips '+args.length+' <'+(args[0]||'')+'> <'+(args[1]||'')+'>' : 'fbink '+args.map(a=>'<'+a+'>').join(' '); J.out=(J.out||'')+line+String.fromCharCode(10); J.flush(); } ;
: PAPER-ERROR ERROR ;
CODE IOCTL fd req a -- 0 {
  const marker=at(a+(req===0x4060462e?24:0));
  const events=J.keyPipe ||= [];
  if(req===0x4060462e) {
    if(at(a+16)!==6||at(a+32)!==2) throw Error('typing must use monochrome A2');
    events.push(['send',marker,at(a),at(a+12)]);
  } else if(req===0x40044637) events.push(['sub',marker]);
  else if(req===(0xc008462f|0)) events.push(['done',marker]);
  else throw Error('unexpected typing ioctl');
} ;
CODE KKEY-PIPE-VERIFY {
  const want=[];
  const send=(m,y,h)=>want.push(['send',m,y,h],['sub',m]);
  const done=m=>want.push(['done',m]);
  send(1,1350,46); send(2,16,46); done(1); send(3,1350,46);
  done(3); send(4,1350,46); done(2); send(5,16,46); done(4); send(6,1350,46);
  done(6); send(7,1350,46); done(5); send(8,16,46); done(7); send(9,1350,46);
  done(8); done(9);
  if(JSON.stringify(J.keyPipe)!==JSON.stringify(want)) throw Error('typing sequence '+JSON.stringify(J.keyPipe));
} ;
DECIMAL
: KKEY-PIXEL 1248 * + FB @ + 2097152 + C@ ;
HEX
: RAW BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE NUMBER DROP C, REPEAT 2DROP ;
: READ 2DROP DROP 0 ;
`;
const sender = paper.slice(paper.indexOf('CREATE EIPS-NAME'),paper.indexOf('VARIABLE STATUS')) +
  paper.slice(paper.indexOf('4 BUFFER KDRV-SUBMISSION'),paper.indexOf(': PAPER-REGION?'));
const builder = paper.slice(paper.indexOf('60 BUFFER UPDATE'),paper.indexOf('VARIABLE SEND'));
const fbink = require('./fbink-fixture');
const fallback = `DECIMAL
: FBINK-FALLBACK
  FB @ >R 0 FB ! PAPER-SENDER R> FB ! SEND @ ['] EIPS = KKEY-TEST
  S" FBINK CASE fallback" FOR COUNT SERIAL NEXT DROP 13 SERIAL 10 SERIAL
  0 1 1 REQUEST 0 1 3 REQUEST 0 1 2 REQUEST
  1 FBINK-MOCK-EXISTS ! PAPER-SENDER SEND @ ['] EIPS = FBINK-MOCK-CHECKS @ 1 = AND KKEY-TEST
  0 PAPER-SENDER-CHECKED ! 0 KDRV-LAB-LOCK ! ;
FBINK-FALLBACK
`;
const key = fs.readFileSync('forth/evdev.fth','utf8').split('\\ Probe only event devices')[0];
const bar = ': COLOR ATTR ! ;\n' + fs.readFileSync('build/nc.fth','utf8').match(/: KEYBAR[^]*?(?=: SHOW)/)[0];
run('node', ['tools/cross.js','build/kkey-test.img', ...'core boot js lang'.split(' ').map(f=>`forth/${f}.fth`),
  'web-os/host.fth','build/ltext.fth','forth/font.fth','web-os/screen.fth','forth/console.fth',
  write('build/kkpaper.fth','HEX\n'+builder+stub+sender+"\n' KKEY-RECORD-SEND SEND !\n"+request+render), 'build/keycaps.fth', write('build/kkev.fth',key+bar),
  write('build/kkcheck.fth', require('./kkey-fixture')+require('./paper-fixture')+fallback+fbink.lines+`DECIMAL
: THEME-TEST
  ['] KKEY-RECORD-SEND SEND ! 7 ATTR ! PAGE 65 PUT
  THEME-PAPER 16 16 KKEY-PIXEL 255 = KKEY-TEST
  31 16 KKEY-PIXEL 0 = KKEY-TEST
  48 ATTR ! 2 0 AT 32 PUT 7 ATTR ! FRAME 46 16 KKEY-PIXEL 0 = KKEY-TEST
  MARKER @ 3100 PAPER-IDLE MARKER @ = KKEY-TEST
  THEME-CLASSIC 16 16 KKEY-PIXEL 0 = KKEY-TEST
  ." 5 theme tests passed" CR ;
THEME-TEST
: KKEY-WORD
  THEME-PAPER 7 ATTR ! PAGE KEYBOARD INVALIDATE FRAME
  1 KDRV-SEEDED ! DIRECT 0 MARKER !
  110 1370 KKEY-DOWN 30 = KKEY-TEST 97 PUT FRAME KKEY-UP
  200 1370 KKEY-DOWN 31 = KKEY-TEST 115 PUT FRAME KKEY-UP
  300 1370 KKEY-DOWN 32 = KKEY-TEST 100 PUT FRAME KKEY-UP
  KDRV-DRAIN KKEY-PIPE-VERIFY
  ." 27 typing ioctl records passed" CR ;
KKEY-WORD BYE
`)]);
const result = require('child_process').spawnSync('node',['vm/js.js','build/kkey-test.img'],{input:'',timeout:30000,encoding:'utf8'});
console.log(result.stdout || '');
if (result.stderr) console.error(result.stderr);
if(result.error) throw result.error;
if(result.status || !result.stdout.includes('46 92 114816 KKEY tests, rows, bytes per press') ||
  !result.stdout.includes('8 46 57408 KKEY bar tests, rows, bytes per press') ||
  !result.stdout.includes('18 PAPER policy tests passed') || !result.stdout.includes('5 theme tests passed') || !result.stdout.includes('27 typing ioctl records passed')) throw Error('KKEY failed');

console.log(fbink.check(result.stdout), 'FBInk/eips argv checks passed');
