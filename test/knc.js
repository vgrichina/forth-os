#!/usr/bin/env node
// Actual Kindle FAT, commander, viewer/editor and input words on the JS VM.
// A private byte buffer substitutes for fb0. Capture the sent framebuffer.
const fs = require('fs'), {execFileSync: run} = require('child_process'), zlib = require('zlib');
const write = (name, body) => (fs.writeFileSync(name, body), name);
run('node', ['tools/elf32.js']);
const mouse = require('./kmouse-fixture');
const paper = fs.readFileSync('forth/paper.fth','utf8');
const render = paper.slice(paper.indexOf('14 BUFFER PEN'), paper.indexOf('40 BUFFER KDRV-SQUARE')).replace(/^CODE GLYPH .*$/m,
  'CODE GLYPH p -- { const a=at(p), stride=at(p+4), font=at(p+8), ink=at(p+12), bg=at(p+16); for(let y=0;y<46;y++) for(let x=0;x<15;x++) B[a+y*stride+x]= B[font+Math.floor(y/3)] & (128>>(x>>1)) ? ink : bg; } ;')
  .replace(/: PAPER .*$/m,'');
const stub = `HEX
0 VP !
VARIABLE FB 1000000 FB ! VARIABLE STRIDE 4E0 STRIDE !
VARIABLE IDLE VARIABLE SEND VARIABLE REQUEST-WAVE
: PAPER-SENDER ; : HWTCON ;
: PTR ;
: KNC-NOOP ;
' KNC-NOOP SEND !
CODE COPY-ROWS p n -- { B.copyWithin(p+0x200000,p,p+n); } ;
: FB-SYNC UPDATE @ STRIDE @ * FB @ + UPDATE C + @ STRIDE @ * COPY-ROWS ;
: KDRV-REFRESH FB-SYNC SEND @ EXECUTE ;
CODE TICKS -- performance.now()|0 ;
: RAW BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE NUMBER DROP C, REPEAT 2DROP ;
CODE READ fd a n -- got { if(!J.mouse) { J.mouse=Uint8Array.from([${[...mouse.events]}]); J.mouseAt=0; } const part=J.mouse.subarray(J.mouseAt,J.mouseAt+n); B.set(part,a); J.mouseAt+=part.length; const got=part.length; } ;
: KKEY-PIXEL 4E0 * + FB @ + 200000 + C@ ;
: KNC-KEY ( scan -- ) 0 UNGET !  IN> @ SLOT ! 1 IN> +! ;
CODE KNC-SNAPSHOT a n -- { const name=String.fromCharCode(...B.slice(a,a+n)); tell('process.getBuiltinModule("fs").writeFileSync('+JSON.stringify('build/'+name+'.raw')+', Buffer.from(new Uint8Array(mem,0x1200000,1248*1648)))'); } ;
`;
const request = paper.slice(paper.indexOf(': PAPER-REGION?'),paper.indexOf('14 BUFFER PEN'));
const builder = paper.slice(paper.indexOf('60 BUFFER UPDATE'),paper.indexOf('VARIABLE SEND'));
const evdev = fs.readFileSync('forth/evdev.fth','utf8').split('\\ Probe only event devices')[0];
const ldisk = fs.readFileSync('forth/ldisk.fth','utf8').split(': LOPEN')[0]
  .replace(/: SECTOR  .*\n: SECTOR! .*\n/, 'CODE SECTOR lba a -- { B.copyWithin(a,0x2000000+lba*512,0x2000000+(lba+1)*512); } ;\nCODE SECTOR! lba a -- { B.copyWithin(0x2000000+lba*512,a,a+512); } ;\n');
const check = `DESK DECIMAL
VARIABLE KNC-TESTS
: KNC-TEST 1 KNC-TESTS +! 0= IF KNC-TESTS @ . S" KNC test" ERROR THEN
  SP@ S0 = 0= IF S" KNC stack" ERROR THEN ;
: KNC-PRESS ( x y -- scan ) TY ! TX ! 1 DOWN ! TOUCH-KEY ;
: KNC-LIFT 0 DOWN ! TOUCH-KEY ;
VARIABLE KNC-NAME VARIABLE KNC-NAME#
: KNC-SELECT ( a n -- )
  KNC-NAME# ! KNC-NAME !
  N @ FOR R@ 1- REC @ 1+ Z KNC-NAME# @ = IF
    KNC-NAME @ KNC-NAME# @ SAME? IF R@ 1- CUR ! 0 GO R> DROP EXIT THEN
  ELSE DROP THEN NEXT S" KNC name" ERROR ;
: KNC-CHECK
  KEYBOARD THEME-PAPER SHOW 2000 POS ! FRAME
  S" commander" KNC-SNAPSHOT
  N @ 4 > KNC-TEST
  MARKER @ SHOW 2000 POS ! FRAME MARKER @ = KNC-TEST
  1 PAPER-BAR-ACTIVE ! 1 PAPER-TOUCH-MODE !
  410 1140 KNC-PRESS 0= KNC-TEST
  KNC-LIFT 62 = KNC-TEST
  61 110 KNC-PRESS 480 = KNC-TEST
  KNC-LIFT 482 = KNC-TEST
  480 K ! KNC-TOUCH 482 K ! KNC-TOUCH
  S" example" KNC-CREATE-DIR REFRESH
  S" example" RESOLVE ISDIR? 0= 0= KNC-TEST
  S" example" KNC-REMOVE-DIR REFRESH 0 WD ! S" example" FOUND 0= KNC-TEST
  S" CP hello.fth knccopy.fth" EVALUATE 0 WD ! S" knccopy.fth" LOOKUP FETCH DROP C@ 92 = KNC-TEST
  S" MV knccopy.fth kncmove.fth" EVALUATE 0 WD ! S" knccopy.fth" FOUND 0= KNC-TEST
  S" kncmove.fth" LOOKUP FETCH DROP C@ 92 = KNC-TEST
  306 KNC-KEY KNC-MENU K @ 189 = KNC-TEST
  S" RM kncmove.fth" EVALUATE REFRESH
  0 WD ! S" readme.txt" LOOKUP FETCH KVIEW-INIT
  KVIEW-START @ KVIEW-NEXT KVIEW-START @ > KNC-TEST
  KVIEW-START @ KVIEW-NEXT KVIEW-PREV KVIEW-START @ = KNC-TEST
  3 KVIEW-LINE KVIEW-TOP @ KVIEW-START @ > KNC-TEST
  S" Ctrl-O" KVIEW-QUERY SWAP MOVE 6 KVIEW-Q# ! KVIEW-FIND
  KVIEW-TOP @ KVIEW-START @ > KNC-TEST
  KVIEW-DRAW FRAME S" viewer" KNC-SNAPSHOT
  KVIEW-START @ KVIEW-TOP ! 100 900 KNC-PRESS 255 AND KVIEW-KEY DROP
  KNC-LIFT 255 AND KVIEW-KEY DROP KVIEW-TOP @ KVIEW-START @ > KNC-TEST
  KVIEW-START @ KVIEW-TOP ! 100 400 KNC-PRESS 255 AND KVIEW-KEY DROP
  300 TY ! TOUCH-KEY 255 AND KVIEW-KEY DROP KNC-LIFT 255 AND KVIEW-KEY DROP
  KVIEW-TOP @ KVIEW-START @ KVIEW-NEXT KVIEW-NEXT = KNC-TEST
  188 KVIEW-KEY DROP KVIEW-WRAP @ 0= KNC-TEST
  188 KVIEW-KEY DROP KVIEW-WRAP @ 0= 0= KNC-TEST
  27 KVIEW-KEY KNC-TEST
  S" readme.txt" LOOKUP FETCH KEDIT-INIT KEDIT-DRAW FRAME
  S" editor" KNC-SNAPSHOT
  81 KEDIT-AT 1 = KNC-TEST
  1 CARET ! 0 KEDIT-ANCHOR ! KEDIT-COPY KEDIT-CLIP# @ 1 = KNC-TEST
  KEDIT-CUT DOCUMENT C@ 111 = KNC-TEST
  KEDIT-PASTE DOCUMENT C@ 102 = KNC-TEST
  33 KEDIT-ADD DOCUMENT 1+ C@ 33 = KNC-TEST
  KEDIT-DRAW 31 62 KNC-PRESS 255 AND KEDIT-KEY 91 TX ! TOUCH-KEY 255 AND KEDIT-KEY
  KNC-LIFT 255 AND KEDIT-KEY KEDIT-LOW 1 = KEDIT-HIGH 5 = AND KNC-TEST
  S" abc" S" kncedit.txt" WRITE-FILE REFRESH S" kncedit.txt" KNC-SELECT
  376 KNC-KEY 60 KNC-KEY EDIT-FILE
  0 WD ! S" kncedit.txt" LOOKUP FETCH 4 = SWAP C@ 120 = AND KNC-TEST
  1 ECHO ! KNC-TESTS @ . ." KNC tests passed" CR
  ;
KNC-CHECK
${mouse.lines}
SHOW 2000 POS ! 1 PAPER-POINTER ! 60 PAPER-POINTER-X ! 120 PAPER-POINTER-Y ! FRAME S" mouse" KNC-SNAPSHOT
BYE
`;
const img='build/knc-test.img';
run('node', ['tools/cross.js',img,...'core boot js lang'.split(' ').map(f=>`forth/${f}.fth`),
  'web-os/host.fth','build/ltext.fth','forth/font.fth','web-os/screen.fth','forth/console.fth',
  write('build/kncpap.fth',builder+stub+request+render), 'build/keycaps.fth',write('build/knc-ev.fth',evdev),
  write('build/kncdisk.fth',ldisk), 'build/fat.fth',
  write('build/kncdesk.fth',fs.readFileSync('forth/desk.fth','utf8').split(': KINDLE')[0]),
  write('build/kncchk.fth',check)]);
const fd=fs.openSync(img,'r+');
fs.writeSync(fd,fs.readFileSync('build/ldisk'),0,fs.statSync('build/ldisk').size,0x2000000);
fs.closeSync(fd);
const result = require('child_process').spawnSync('node',['vm/js.js',img],{input:'',timeout:45000,encoding:'utf8'});
console.log(result.stdout || '');
if(result.stderr) console.error(result.stderr);
if(result.error) throw result.error;
if(result.status || !result.stdout.includes('28 KNC tests passed') || !result.stdout.includes('11 KMOUSE tests passed')) throw Error('KNC failed');
// PNG, 8-bit grayscale, no external tools.
function chunk(name, data) {
  const type=Buffer.from(name), body=Buffer.concat([type,data]);
  let crc=0xffffffff;
  for(const byte of body) {
    crc^=byte;
    for(let i=0;i<8;i++) crc=(crc>>>1)^((crc&1)?0xedb88320:0);
  }
  const header=Buffer.alloc(4), footer=Buffer.alloc(4);
  header.writeUInt32BE(data.length); footer.writeUInt32BE((crc^0xffffffff)>>>0);
  return Buffer.concat([header,body,footer]);
}
function png(name, out=name, top=0, h=1648) {
  const pixels=fs.readFileSync('build/'+name+'.raw'), w=1236;
  const rows=Buffer.alloc((w+1)*h,255), head=Buffer.alloc(13);
  head.writeUInt32BE(w); head.writeUInt32BE(h,4); head[8]=8;
  for(let y=0;y<h;y++) {
    rows[y*(w+1)]=0;
    pixels.copy(rows,y*(w+1)+1,(y+top)*1248,(y+top)*1248+w);
  }
  fs.writeFileSync('build/'+out+'.png',Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',head),chunk('IDAT',zlib.deflateSync(rows)),chunk('IEND',Buffer.alloc(0))]));
}
png('commander'); png('viewer'); png('editor'); png('editor','keybar',1120,506); png('mouse');
