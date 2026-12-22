#!/usr/bin/env node
// Actual Forth transport and HWTCON code, with Linux calls recorded by the JS VM.
const fs = require('fs'), {execFileSync: run, spawnSync} = require('child_process');
const paper = fs.readFileSync('forth/paper.fth', 'utf8');
const driver = paper.slice(0, paper.indexOf('14 BUFFER PEN')) + paper.slice(paper.indexOf('40 BUFFER KDRV-SQUARE'));
const expected = [
  [16, 16, 64, 64, 1, 0, 1, 0x1000, 0],
  [62, 16, 1200, 46, 3, 0, 2, 0x1000, 0],
  [0, 0, 1236, 1648, 2, 1, 3, 0x1000, 0],
  [0, 0, 60, 56, 6, 0, 4, 0x1000, 2],
  [1640, 1230, 6, 8, 1, 0, 5, 0x1000, 0],
  [16, 16, 1200, 46, 1, 0, 124, 0x1000, 0],
  [62, 16, 1200, 46, 3, 0, 125, 0x1000, 0],
  [16, 16, 1200, 1610, 2, 1, 126, 0x1000, 0],
  [16, 104, 80, 138, 3, 0, 127, 0x1000, 0],
  [16, 16, 1200, 46, 1, 0, 128, 0x1000, 0],
  [16, 16, 64, 64, 1, 0, 124, 0x1000, 0],
  [16, 16, 64, 64, 1, 0, 125, 0x1000, 0],
].map(fields => {
  const bytes = Buffer.alloc(96);
  fields.forEach((n, i) => bytes.writeUInt32LE(n, 4*i));
  bytes.writeUInt32LE(1, 0x50);
  bytes.writeUInt32LE(2, 0x54);
  return [...bytes];
});
const stub = `HEX
VARIABLE IDLE VARIABLE TOUCH-ONLY
: PTR ; : PHYS ;
CODE TICKS -- (J.time||0) ;
CODE MS n -- { J.time=(J.time||0)+n; } ;
CODE OPEN z flags -- 7 { if(flags!==2||String.fromCharCode(...B.slice(z,B.indexOf(0,z)))!=='/dev/fb0') throw Error('fb open'); } ;
: CLOSE DROP ;
: WRITE NIP NIP ;
CODE IOCTL const a=pop(),req=pop(),fd=pop();
  if(fd!==7) throw Error('KDRV fd');
  if(req===0x4600) { for(const [off,n] of [[0,1236],[4,1648],[8,1248],[12,3296],[16,0],[20,0],[24,8],[28,1],[136,3]]) M[(a+off)>>2]=n; push(0); }
  else if(req===0x4602) { M[(a+20)>>2]=4113408; M[(a+44)>>2]=1248; push(0); }
  else {
    const calls=J.kdrvCalls||0,step=calls%3,idx=Math.floor(calls/3),vectors=${JSON.stringify(expected)},marker=vectors[idx].slice(24,28);
    if(req!==[0x4060462e,0x40044637,0xc008462f|0][step]) throw Error('KDRV ioctl sequence');
    const want=step===0?vectors[idx]:[...marker,...(step===2?[0,0,0,0]:[])];
    if(a%4 || ((req>>>16)&0x3fff)!==want.length) throw Error('KDRV ioctl size/alignment');
    for(let i=0;i<want.length;i++) if(B[a+i]!==want[i]) throw Error('KDRV ioctl bytes '+idx+'/'+step+'/'+i);
    if(step===2) M[(a+4)>>2]=1;
    (J.events ||= []).push(['ioctl',idx,step]); J.kdrvCalls=calls+1;
    push(idx===11&&step===2?-5:step===1?10:0);
  } ;
CODE SYSCALL const nr=pop(),args=Array.from({length:6},()=>pop()).reverse();
  const [a,b,c,d,e,f]=args; let ret=0;
  const events=J.events ||= [];
  if(nr===0xc0) { const shared=d===1; if(a||c!==3||f||b!==(shared?4113408:2056704)||e!==(shared?7:-1)||d!==(shared?1:0x22)) throw Error('mmap args'); events.push(['map',shared]); ret=0x800000; }
  else if(nr===0xb4) { if(a!==7||b!==0x800000||c!==2056704||d||e||f) throw Error('pread args'); events.push(['pread']); ret=c; }
  else if(nr===0xb5) { if(a!==7||d||f) throw Error('pwrite args'); if(c===64) { if(B.slice(b,b+c).some(x=>x)) throw Error('square pixels'); } else if(b!==0x800000+e) throw Error('row source'); events.push(['write',e,c]); ret=c; }
  else if(nr===0x14) ret=123;
  else if(nr===0x68) { if(a||c||M[b>>2]||M[(b+4)>>2]||M[(b+8)>>2]!==2||M[(b+12)>>2]) throw Error('timer args'); events.push(['timer']); }
  else if(nr===2) { events.push(['fork']); ret=99; }
  else if(nr===0x72) { if(a!==99||c!==1||d||e||f) throw Error('wait4 args'); M[b>>2]=0; ret=J.waitSuccess?99:0; }
  else if(nr===0x25) { if(a!==99||b!==9) throw Error('kill args'); events.push(['kill']); }
  else throw Error('unexpected syscall '+nr);
  push(ret); ;
: SYS3 >R 0 0 0 R> SYSCALL ;
CODE KDRV-CALLS -- (J.kdrvCalls||0) ;
CODE KDRV-WAIT-SUCCESS J.waitSuccess=true; ;
CODE KDRV-WAIT-STALL J.waitSuccess=false; ;
`;
const recorded = [];
const ioctl = idx => {for(let step=0;step<3;step++) recorded.push(['ioctl',idx,step]);};
for(let i=0;i<5;i++) ioctl(i);
recorded.push(['map',false],['pread'],['write',16*1248,46*1248]); ioctl(5);
recorded.push(['write',62*1248,46*1248]); ioctl(6);
recorded.push(['write',16*1248,1610*1248]); ioctl(7);
recorded.push(['write',16*1248,138*1248]); ioctl(8);
recorded.push(['map',true]); ioctl(9);
recorded.push(['timer']);
for(let y=16;y<80;y++) recorded.push(['write',y*1248+16,64]);
ioctl(10); ioctl(11);
recorded.push(['fork'],['fork'],['kill']);
const check = `CODE KDRV-VERIFY { const want=${JSON.stringify(recorded)}; const got=J.events; if(JSON.stringify(got)!==JSON.stringify(want)) {const i=want.findIndex((e,i)=>JSON.stringify(e)!==JSON.stringify(got[i])); throw Error('KDRV event '+i+' expected '+JSON.stringify(want[i])+' got '+JSON.stringify(got[i])+' lengths '+want.length+'/'+got.length); } } ;
: KDRV-ASSERT 0= IF S" KDRV assertion" ERROR THEN SP@ S0 = 0= IF S" KDRV stack" ERROR THEN ;
DECIMAL
7 FB-FD !
16 16 64 64 1 0 KDRV-BUILD KDRV-ASSERT HWTCON
16 62 1200 46 3 0 KDRV-BUILD KDRV-ASSERT HWTCON
0 0 1236 1648 2 1 KDRV-BUILD KDRV-ASSERT HWTCON
-4 -8 64 64 6 0 KDRV-BUILD KDRV-ASSERT HWTCON
1230 1640 2147483647 2147483647 1 0 KDRV-BUILD KDRV-ASSERT HWTCON
1235 0 64 64 1 0 KDRV-BUILD 0= KDRV-ASSERT
0 1647 64 64 1 0 KDRV-BUILD 0= KDRV-ASSERT
-64 0 64 64 1 0 KDRV-BUILD 0= KDRV-ASSERT
0 0 -64 64 1 0 KDRV-BUILD 0= KDRV-ASSERT
0 0 64 0 1 0 KDRV-BUILD 0= KDRV-ASSERT
2147483647 0 2147483647 64 1 0 KDRV-BUILD 0= KDRV-ASSERT
MARKER @ 5 = KDRV-ASSERT
KDRV-CALLS 15 = KDRV-ASSERT KDRV-PENDING @ 0= KDRV-ASSERT
-1 MARKER ! 16 16 64 64 1 0 KDRV-BUILD KDRV-ASSERT MARKER @ 1 = KDRV-ASSERT
SEND @ ' FBINK = KDRV-ASSERT
PAPER-BACKEND DIRECT PAPER-SENDER SEND @ ' HWTCON = KDRV-ASSERT
MAP-PAPER 0 1 1 REQUEST 1 1 3 REQUEST 0 35 2 REQUEST
104 PAPER-LEFT ! 184 PAPER-RIGHT ! 0 3 3 PAPER-REQUEST
PAPER-BACKEND FBINK PAPER-SENDER SEND @ ' FBINK = KDRV-ASSERT
PAPER-BACKEND EIPS PAPER-SENDER SEND @ ' EIPS = KDRV-ASSERT
DIRECT
' KDRV-MMAP CATCH 0< KDRV-ASSERT
0 FB ! KDRV-MMAP MAP-PAPER 0 1 1 REQUEST
0 FB ! KDRV-PWRITE 0 KDRV-SEEDED !
KDRV-FIRST-DRAW 0 KDRV-TRACE !
16 16 64 64 1 0 KDRV-BUILD KDRV-ASSERT
' HWTCON CATCH 0< KDRV-ASSERT KDRV-PENDING @ 1 = KDRV-ASSERT
' HWTCON CATCH 0< KDRV-ASSERT KDRV-CALLS 36 = KDRV-ASSERT
0 KDRV-PENDING ! 0 KDRV-SEEDED !
KDRV-WAIT-SUCCESS KDRV-FIRST KDRV-PENDING @ 0= KDRV-ASSERT
' KDRV-FIRST CATCH 0< KDRV-ASSERT
0 KDRV-FIRST-RAN ! KDRV-WAIT-STALL
TICKS ' KDRV-FIRST CATCH 0< SWAP TICKS SWAP - 2000 = AND KDRV-ASSERT
KDRV-PENDING @ 1 = KDRV-ASSERT ' DIRECT CATCH 0< KDRV-ASSERT
KDRV-VERIFY
." KDRV passed: 36 ioctl calls, 64 square writes, 2 mapping modes, 2000 ms deadline" CR BYE
`;
fs.writeFileSync('build/kdrvchk.fth', stub + driver + check);
run('node', ['tools/cross.js', 'build/kdrv-test.img', ...'core boot js lang'.split(' ').map(f => 'forth/'+f+'.fth'),
  'web-os/host.fth', 'forth/text.fth', 'forth/font.fth', 'web-os/screen.fth', 'forth/console.fth', 'build/kdrvchk.fth']);
const result = spawnSync('node', ['vm/js.js', 'build/kdrv-test.img'], {input:'', timeout:30000, encoding:'utf8'});
console.log(result.stdout || '');
if (result.stderr) console.error(result.stderr);
if (result.error) throw result.error;
if (result.status || !result.stdout.includes('KDRV passed: 36 ioctl calls, 64 square writes, 2 mapping modes, 2000 ms deadline')) throw Error('KDRV failed');
