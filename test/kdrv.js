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
  // Key down/up, then a disjoint caret row; a second key and another caret.
  [1350, 16, 1200, 92, 6, 0, 129, 0x1000, 2],
  [1350, 16, 1200, 92, 6, 0, 130, 0x1000, 2],
  [16, 16, 1200, 46, 6, 0, 131, 0x1000, 2],
  [1442, 16, 1200, 92, 6, 0, 132, 0x1000, 2],
  [1442, 16, 1200, 92, 6, 0, 133, 0x1000, 2],
  [16, 16, 1200, 46, 6, 0, 134, 0x1000, 2],
  [246, 16, 1200, 46, 6, 0, 135, 0x1000, 2],
  [1534, 16, 1200, 92, 6, 0, 136, 0x1000, 2],
  [1442, 16, 1200, 184, 6, 0, 137, 0x1000, 2],
  [16, 16, 1200, 1610, 2, 1, 138, 0x1000, 0],
  [16, 16, 64, 64, 1, 0, 124, 0x1000, 0],
  [16, 16, 64, 64, 1, 0, 125, 0x1000, 0],
].map(fields => {
  const bytes = Buffer.alloc(96);
  fields.forEach((n, i) => bytes.writeUInt32LE(n, 4*i));
  bytes.writeUInt32LE(1, 0x50);
  bytes.writeUInt32LE(2, 0x54);
  return [...bytes];
});
const recorded = [];
const send = idx => recorded.push(['ioctl',idx,0],['ioctl',idx,1]);
const fence = idx => recorded.push(['ioctl',idx,2]);
const rows = (idx, top, height) => {recorded.push(['write',top*1248,height*1248]); send(idx);};
send(0); fence(0); send(1); fence(1); send(2); fence(2);
send(3); send(4); fence(3); fence(4);
recorded.push(['map',false],['pread']);
rows(5,16,46); rows(6,62,46); fence(5); fence(6); rows(7,16,1610); fence(7);
rows(8,16,138); fence(8);
recorded.push(['map',true]); send(9); fence(9);
recorded.push(['map',false],['pread']);
rows(10,1350,92); fence(10); rows(11,1350,92); rows(12,16,46);
rows(13,1442,92); fence(13); rows(14,1442,92); fence(12); rows(15,16,46);
rows(16,246,46); // fourth in flight
fence(11); rows(17,1534,92); // cap: oldest
fence(14); fence(17); rows(18,1442,184); // overlaps two different markers
fence(15); fence(16); fence(18); rows(19,16,1610); fence(19);
recorded.push(['timer']);
for(let y=16;y<80;y++) recorded.push(['write',y*1248+16,64]);
send(20); fence(20); send(21); fence(21);
recorded.push(['fork'],['fork'],['kill']);
const sequence = recorded.filter(e=>e[0]==='ioctl').map(e=>e.slice(1));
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
    if(J.fallbackMode) {
      J.fallbackCalls.push(req>>>0);
      if(J.fallbackMode===2 && req===0x40044637) J.time=(J.time||0)+2001;
      const sendFailure=J.fallbackMode===1||J.fallbackMode===4;
      const completionFailure=J.fallbackMode===3&&req===(0xc008462f|0);
      push(sendFailure?-25:completionFailure?-5:0);
    } else {
      const calls=J.kdrvCalls||0, [idx,step]=${JSON.stringify(sequence)}[calls],vectors=${JSON.stringify(expected)},marker=vectors[idx].slice(24,28);
      if(req!==[0x4060462e,0x40044637,0xc008462f|0][step]) throw Error('KDRV ioctl sequence');
      const want=step===0?vectors[idx]:[...marker,...(step===2?[0,0,0,0]:[])];
      if(a%4 || ((req>>>16)&0x3fff)!==want.length) throw Error('KDRV ioctl size/alignment');
      for(let i=0;i<want.length;i++) if(B[a+i]!==want[i]) throw Error('KDRV ioctl bytes '+idx+'/'+step+'/'+i);
      if(step===2) M[(a+4)>>2]=1;
      (J.events ||= []).push(['ioctl',idx,step]); J.kdrvCalls=calls+1;
      push(idx===21&&step===2?-5:step===1?10:0);
    }
  } ;
CODE SYSCALL const nr=pop(),args=Array.from({length:6},()=>pop()).reverse();
  const [a,b,c,d,e,f]=args; let ret=0;
  const events=J.events ||= [];
  if(nr===0xc0) { const shared=d===1; if(a||c!==3||f||b!==(shared?4113408:2056704)||e!==(shared?7:-1)||d!==(shared?1:0x22)) throw Error('mmap args'); events.push(['map',shared]); ret=0x800000; }
  else if(nr===0xb4) { if(a!==7||b!==0x800000||c!==2056704||d||e||f) throw Error('pread args'); events.push(['pread']); ret=c; }
  else if(nr===0xb5) { if(a!==7||d||f) throw Error('pwrite args'); if(c===64) { if(B.slice(b,b+c).some(x=>x)) throw Error('square pixels'); } else if(b!==0x800000+e) throw Error('row source'); events.push(['write',e,c]); ret=c; }
  else if(nr===0x14) ret=123;
  else if(nr===0x21) { if(String.fromCharCode(...B.slice(a,B.indexOf(0,a)))!=="/mnt/us/libkh/bin/fbink"||b||c) throw Error("FBINK access"); ret=J.fallbackMode===2||J.fallbackMode===4?-2:0; }
  else if(nr===0x68) { if(a||c||M[b>>2]||M[(b+4)>>2]||M[(b+8)>>2]!==2||M[(b+12)>>2]) throw Error('timer args'); events.push(['timer']); }
  else if(nr===2) { events.push(['fork']); if(J.fallbackMode) J.fallbackProcesses++; ret=99; }
  else if(nr===0x72) { if(a!==99||c!==(J.fallbackMode?0:1)||d||e||f) throw Error('wait4 args'); M[b>>2]=0; ret=J.fallbackMode||J.waitSuccess?99:0; }
  else if(nr===0x25) { if(a!==99||b!==9) throw Error('kill args'); events.push(['kill']); }
  else throw Error('unexpected syscall '+nr);
  push(ret); ;
: SYS3 >R 0 0 0 R> SYSCALL ;
CODE KDRV-CALLS -- (J.kdrvCalls||0) ;
CODE KDRV-WAIT-SUCCESS J.waitSuccess=true; ;
CODE KDRV-WAIT-STALL J.waitSuccess=false; ;
CODE KDRV-MOCK-FAIL mode -- {J.fallbackMode=mode; J.fallbackCalls=[]; J.fallbackProcesses=0;} ;
CODE KDRV-MOCK-CHECK mode -- {const want=mode===1||mode===4?[0x4060462e]:mode===2?[0x4060462e,0x40044637]:[0x4060462e,0x40044637,0xc008462f]; if(JSON.stringify(J.fallbackCalls)!==JSON.stringify(want)) throw Error("fallback ioctl sequence "+JSON.stringify(J.fallbackCalls)); if(J.fallbackProcesses!==2) throw Error("fallback must retry and remain selected");} ;
`;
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
KDRV-FLIGHT# @ 2 = KDRV-ASSERT KDRV-DRAIN
KDRV-CALLS 15 = KDRV-ASSERT KDRV-PENDING @ 0= KDRV-ASSERT
-1 MARKER ! 16 16 64 64 1 0 KDRV-BUILD KDRV-ASSERT MARKER @ 1 = KDRV-ASSERT
SEND @ ' HWTCON = KDRV-ASSERT
MAP-PAPER PAPER-SENDER SEND @ ' HWTCON = KDRV-ASSERT 0 1 1 REQUEST 1 1 3 REQUEST 0 35 2 REQUEST
104 PAPER-LEFT ! 184 PAPER-RIGHT ! 0 3 3 PAPER-REQUEST
PAPER-BACKEND FBINK PAPER-SENDER SEND @ ' FBINK = KDRV-ASSERT
PAPER-BACKEND EIPS PAPER-SENDER SEND @ ' EIPS = KDRV-ASSERT
DIRECT
' KDRV-MMAP CATCH 0< KDRV-ASSERT
0 FB ! KDRV-MMAP MAP-PAPER 0 1 1 REQUEST
0 FB ! KDRV-PWRITE MAP-PAPER
29 2 6 REQUEST 29 2 6 REQUEST 0 1 6 REQUEST
31 2 6 REQUEST 31 2 6 REQUEST 0 1 6 REQUEST
5 1 6 REQUEST KDRV-FLIGHT# @ 4 = KDRV-ASSERT
33 2 6 REQUEST KDRV-FLIGHT# @ 4 = KDRV-ASSERT
31 4 6 REQUEST KDRV-FLIGHT# @ 3 = KDRV-ASSERT
0 35 2 REQUEST KDRV-FLIGHT# @ 0= KDRV-ASSERT
0 FB ! 0 KDRV-SEEDED !
KDRV-FIRST-DRAW 0 KDRV-TRACE !
16 16 64 64 1 0 KDRV-BUILD KDRV-ASSERT
HWTCON ' KDRV-DRAIN CATCH 0< KDRV-ASSERT KDRV-PENDING @ 1 = KDRV-ASSERT
' HWTCON CATCH 0< KDRV-ASSERT KDRV-CALLS 66 = KDRV-ASSERT
0 KDRV-PENDING ! 0 KDRV-FLIGHT# ! 0 KDRV-SEEDED !
KDRV-WAIT-SUCCESS KDRV-FIRST KDRV-PENDING @ 0= KDRV-ASSERT
' KDRV-FIRST CATCH 0< KDRV-ASSERT
0 KDRV-FIRST-RAN ! KDRV-WAIT-STALL
TICKS ' KDRV-FIRST CATCH 0< SWAP TICKS SWAP - 2000 = AND KDRV-ASSERT
KDRV-PENDING @ 1 = KDRV-ASSERT ' DIRECT CATCH 0< KDRV-ASSERT
KDRV-VERIFY
: KDRV-TEST-SESSION
  0 KDRV-PENDING ! 0 KDRV-FLIGHT# ! 0 KDRV-LAB-LOCK ! 0 PAPER-SENDER-CHECKED !
  0 KDRV-SEEDED ! 0 KDRV-ANNOUNCED ! ['] HWTCON SEND ! MAP-PAPER PAPER-SENDER
  SEND @ ['] HWTCON = KDRV-ASSERT ;
KDRV-TEST-SESSION 1 KDRV-MOCK-FAIL
0 1 3 REQUEST SEND @ ' FBINK = KDRV-ASSERT KDRV-LAB-LOCK @ 1 = KDRV-ASSERT
KDRV-PENDING @ 0= KDRV-ASSERT KDRV-FLIGHT# @ 0= KDRV-ASSERT
0 1 1 REQUEST 1 KDRV-MOCK-CHECK
KDRV-TEST-SESSION 2 KDRV-MOCK-FAIL
0 1 1 REQUEST SEND @ ' EIPS = KDRV-ASSERT KDRV-LAB-LOCK @ 1 = KDRV-ASSERT
0 1 1 REQUEST 2 KDRV-MOCK-CHECK
KDRV-TEST-SESSION 3 KDRV-MOCK-FAIL
0 1 2 REQUEST SEND @ ' FBINK = KDRV-ASSERT KDRV-LAB-LOCK @ 1 = KDRV-ASSERT
0 1 1 REQUEST 3 KDRV-MOCK-CHECK
KDRV-TEST-SESSION 4 KDRV-MOCK-FAIL
0 1 1 REQUEST SEND @ ' EIPS = KDRV-ASSERT KDRV-LAB-LOCK @ 1 = KDRV-ASSERT
0 1 1 REQUEST 4 KDRV-MOCK-CHECK
." KDRV fallback tests passed" CR
." KDRV passed: 66 ioctl calls, 64 square writes, 2 mapping modes, 2000 ms deadline" CR BYE
`;
fs.writeFileSync('build/kdrvchk.fth', stub + driver + check);
run('node', ['tools/cross.js', 'build/kdrv-test.img', ...'core boot js lang'.split(' ').map(f => 'forth/'+f+'.fth'),
  'web-os/host.fth', 'forth/text.fth', 'forth/font.fth', 'web-os/screen.fth', 'forth/console.fth', 'build/kdrvchk.fth']);
const result = spawnSync('node', ['vm/js.js', 'build/kdrv-test.img'], {input:'', timeout:30000, encoding:'utf8'});
console.log(result.stdout || '');
if (result.stderr) console.error(result.stderr);
if (result.error) throw result.error;
for (const reason of ['Paper backend: FBINK - DIRECT send ioctl', 'Paper backend: EIPS - DIRECT wait >2s', 'Paper backend: FBINK - DIRECT completion ioctl', 'Paper backend: EIPS - DIRECT send ioctl']) {
  if (result.stdout.split(reason).length !== 2) throw Error('missing or repeated fallback announcement: '+reason);
}
if (!result.stdout.includes('KDRV fallback tests passed') || result.status || !result.stdout.includes('KDRV passed: 66 ioctl calls, 64 square writes, 2 mapping modes, 2000 ms deadline')) throw Error('KDRV failed');
