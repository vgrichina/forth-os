#!/usr/bin/env node
// Real EL0/EL1 WebGL IPC on ARM with the simulated Adreno. Run ./build.sh first.
const fs = require('fs');
const { spawn } = require('child_process');
process.chdir(__dirname + '/..');

const readWeb = name => fs.readFileSync('web/' + name + '.fth', 'latin1');
const soft = fs.readFileSync('test/gpusoft.fth', 'latin1').split(/^(?=\\ --- after glslcpu)/m);
const host = [
  soft[0], ...'glsl64 glslpre glsl glsla4 glslgpu webgl glslcpu'.split(' ').map(readWeb),
  soft[1], `: WG-TEST-DEVICE-LOSS -1 DEAD ! ;
  : WG-VERIFY-UPLOAD 8892 THE-BUFFER 10 + @ DUP @ 04030201 = SWAP 4 + @ 0D0C0B0A = AND 0= IF -57 THROW THEN ;
  GLSL-ALONE`, readWeb('wasm'), readWeb('waops'),
  `HEX VARIABLE DOC# VARIABLE APP-DOC VARIABLE AWAKE VARIABLE 'APP-DRAWERS VARIABLE 'APP-CLOSE
  VARIABLE JS-AT VARIABLE JS-ROOM 4800000 JS-AT ! 4000000 JS-ROOM ! 1 OPENED# !
  600000 CONSTANT NET-ROOM 80000 CONSTANT STORE-ROOM 20000 CONSTANT STORE-LIMIT
  6B01000 CONSTANT P-TILE VARIABLE FOR-BOX  : FILE> 2DROP ;  : STILL? -1 ;
  CREATE BOX-GEN 24 ALLOT BOX-GEN 24 ERASE
  : BOX# 8 FOR R@ INSIDE# OVER = IF DROP R> 1- EXIT THEN NEXT DROP 8 ;
  : BOX'S SWAP BOX# 4 * + ;
  : GIVE DUP >R TELL-INSIDE 0= IF -1 THROW THEN R> AWAIT-INSIDE 1 = 0= IF -2 THROW THEN ;`,
  readWeb('glserver'), readWeb('glcalls'),
  `VARIABLE GL-REQUESTS VARIABLE GL-BOX
  : COUNT-PORT 1 GL-REQUESTS +! BG-PORT ;
  CREATE GL-RESULT 0 ,
  7000000 MOULD LARGER-INSIDE GL-BOX ! GL-BOX @ BG-ADMIT ' COUNT-PORT 7 GL-BOX @ PORT`,
];
const operations = readWeb('glcalls').split('\n').map(line => / BG[CQW] (WG-\S+)$/.exec(line)?.[1]).filter(Boolean);
const scripts = [
  [`HEX : WX-LITERAL ['] LIT , , ;  ' ; CONSTANT WA-SEMIS
     : JS-RANGEERROR 2DROP -55 THROW ; : REQUIRE 0= IF -56 THROW THEN ;`],
  [readWeb('glclient')], [readWeb('glcalls')],
  [`0 0 WG-OPEN REQUIRE
    2 3 13 WG-NEW DUP REQUIRE CONSTANT FIRST-CTX
    4 5 13 WG-NEW DUP REQUIRE CONSTANT SECOND-CTX
    : FIRST-SIZE WG-SIZE? 3 = SWAP 2 = AND REQUIRE ;
    : SECOND-SIZE WG-SIZE? 5 = SWAP 4 = AND REQUIRE ;
    SECOND-SIZE FIRST-CTX WG-ON FIRST-CTX WG-ON FIRST-SIZE
    SECOND-CTX WG-ON SECOND-SIZE FIRST-CTX WG-ON FIRST-SIZE
    9 9 40 WG-NEW 0= REQUIRE FIRST-SIZE`, 9],
  [`: INVALID-OP 0 0 FF BG-SEND ; ' INVALID-OP CATCH -55 = REQUIRE`, 10],
  [`FIRST-SIZE FIRST-CTX WG-GONE WG-SIZE? OR 0= REQUIRE
    6 7 13 WG-NEW DUP REQUIRE CONSTANT THIRD-CTX
    THIRD-CTX FIRST-CTX = 0= REQUIRE
    FIRST-CTX WG-ON WG-SIZE? OR 0= REQUIRE
    THIRD-CTX WG-ON WG-SIZE? 7 = SWAP 6 = AND REQUIRE
    SECOND-CTX WG-ON SECOND-SIZE`, 17, '0 WG-ON'],
  [`: MANY-STATES 41 FOR C11 WG-ENABLE NEXT ;
    MANY-STATES C11 WG-ENABLED? REQUIRE
    DEAD WG-ENABLE 0 0 -1 10 WG-SCISSOR WG-GETERROR 500 = REQUIRE WG-GETERROR 0= REQUIRE
    C11 WG-DISABLE THIRD-CTX WG-ON C11 WG-ENABLED? 0= REQUIRE
    C11 WG-ENABLE SECOND-CTX WG-ON C11 WG-ENABLED? 0= REQUIRE
    THIRD-CTX WG-ON C11 WG-ENABLED? REQUIRE`, 27],
  [`${(operations.indexOf('WG-DISABLE') + 1).toString(16)} BG-QUEUE ! C11 BG-QUEUE 4 + !
    1 BG-QUEUE 20 + !
    THIRD-CTX 200 7 ASK 0= REQUIRE C11 WG-ENABLED? REQUIRE`, 29],
  [`: LOSS-CHECKS 2 FOR WG-LOST? 0= REQUIRE NEXT ;
    LOSS-CHECKS DEAD WG-ENABLE LOSS-CHECKS WG-GETERROR 500 = REQUIRE
    SECOND-CTX WG-ON LOSS-CHECKS
    WG-LOSE WG-LOST? REQUIRE WG-GETERROR 9242 = REQUIRE WG-GETERROR 0= REQUIRE
    THIRD-CTX WG-ON LOSS-CHECKS`, 38],
  [`THIRD-CTX WG-GONE THIRD-CTX WG-ON WG-LOST? REQUIRE
    6 7 13 WG-NEW DUP REQUIRE CONSTANT FOURTH-CTX LOSS-CHECKS`, 42],
  [`0 0 7 ASK 1 = REQUIRE
    FOURTH-CTX ${(operations.indexOf('WG-LOST?') + 1).toString(16)} 7 ASK 1 = REQUIRE
    0 0 WG-OPEN REQUIRE LOSS-CHECKS
    8892 0 WG-BINDBUFFER LOSS-CHECKS WG-SIZE? 2DROP`, 48],
  [`WG-FLUSH WG-REMEMBER-FLUSH REQUIRE
    WG-IDLE-ACTION 1 = REQUIRE WG-IDLE-ACTION 1 = REQUIRE WG-IDLE-ACTION 1 = REQUIRE
    WG-IDLE-ACTION -1 = REQUIRE
    WG-FLUSH WG-REMEMBER-FLUSH REQUIRE C11 WG-ENABLE WG-IDLE-ACTION 0= REQUIRE
    WG-FLUSH WG-REMEMBER-FLUSH REQUIRE SECOND-CTX WG-ON WG-IDLE-ACTION 0= REQUIRE
    FOURTH-CTX WG-ON WG-IDLE-ACTION 0= REQUIRE WG-SIZE? 2DROP`, 52],
  [`CREATE UPLOAD-FIRST 04030201 , 08070605 , CREATE UPLOAD-SECOND 0D0C0B0A ,
    WG-CREATEBUFFER DUP REQUIRE 8892 SWAP WG-BINDBUFFER
    8892 UPLOAD-FIRST 8 88E0 WG-BUFFERDATA
    8892 8764 WG-BUFFER? 2DROP WG-ANSWER @ 8 = REQUIRE
    8892 4 UPLOAD-SECOND 4 WG-BUFFERSUBDATA WG-GETERROR 0= REQUIRE`, 57],
  [`8892 BG-PACKET ! 7FFFFFFF BG-PACKET 4 + ! 8 BG-PACKET 8 + ! 88E0 BG-PACKET C + !
    FOURTH-CTX ${(operations.indexOf('WG-BUFFERDATA') + 1).toString(16)} 7 ASK 0= REQUIRE`, 58, 'WG-VERIFY-UPLOAD'],
  [`WG-LOST? 0= REQUIRE WG-LOST? REQUIRE WG-GETERROR 9242 = REQUIRE`, 60, 'WG-VERIFY-UPLOAD WG-TEST-DEVICE-LOSS'],
];
const hex = n => '0' + n.toString(16).toUpperCase();
const index = Buffer.alloc((host.length + scripts.length) * 8);
let at = index.length;
const data = [...host, ...scripts.map(([s, count]) => count === undefined ? s : s + ' -1 6B00000 !')].map((s, i) => {
  const b = Buffer.from(s + '\n', 'latin1');
  index.writeUInt32LE(at, 8 * i);
  index.writeUInt32LE(b.length, 8 * i + 4);
  at += b.length;
  return b;
});
fs.mkdirSync('build/gl-port', { recursive: true });
fs.writeFileSync('build/gl-port/source', Buffer.concat([index, ...data]));

const cpu = !process.env.TCG && process.platform === 'darwin' && process.arch === 'arm64'
  ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'];
const qemu = spawn('qemu-system-aarch64', ['-M', 'virt', '-m', '512', ...cpu,
  '-kernel', 'build/virt.img', '-device', 'loader,file=build/gl-port/source,addr=0x50000000,force-raw=on',
  '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']);
let output = '';
qemu.stdout.on('data', d => output += d);
qemu.stderr.on('data', d => output += d);
qemu.on('error', e => { output += e.message; });
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
async function line(text, expected = '') {
  output = '';
  qemu.stdin.write(text + '\r');
  const end = Date.now() + 30000;
  while (!/ ok\r\n$| \?[^\n]*\n$/.test(output) && Date.now() < end) await sleep(10);
  const got = output.replace(/\r/g, '').slice(text.length).trim().replace(/\s+ok$/, ' ok');
  if (got !== (expected + ' ok').trim()) throw Error(text + '\n' + got.slice(-1200));
}
(async () => {
  const end = Date.now() + 30000;
  while (!output.includes('\n') && Date.now() < end) await sleep(25);
  await sleep(300);
  await line('HEX 50000000 PHYS CONSTANT SOURCE-AT : SOURCE# 8 * SOURCE-AT + DUP @ SOURCE-AT + SWAP 4 + @ ;');
  await line('2D00000 DP !');
  for (let i = 0; i < host.length; i++) await line(hex(i) + ' SOURCE# EVALUATE HEX');
  for (const [i, [, count, pre]] of scripts.entries()) {
    if (pre) await line(pre);
    if (count !== undefined) await line('0 GL-RESULT ! GL-RESULT 6B00000 4 GL-BOX @ >BOX .', '-1');
    await line(hex(host.length + i) + ' SOURCE# GL-BOX @ GIVE');
    if (count !== undefined) await line('6B00000 GL-RESULT 4 GL-BOX @ BOX> . GL-RESULT @ . GL-REQUESTS @ U.', '-1 -1 ' + count.toString(16).toUpperCase());
  }
  console.log('WebGL port checks passed for alternating contexts, ordered errors, loss, and recreation.');
})().catch(e => { console.error(e.message); process.exitCode = 1; }).finally(() => qemu.kill('SIGKILL'));
