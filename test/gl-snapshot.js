#!/usr/bin/env node
// Real EL0/EL1 WebGL IPC on ARM with the simulated Adreno. Run ./build.sh first.
const fs = require('fs');
const { spawn } = require('child_process');
process.chdir(__dirname + '/..');

const readWeb = name => fs.readFileSync('web/' + name + '.fth', 'latin1');
const soft = fs.readFileSync('test/gpusoft.fth', 'latin1').split(/^(?=\\ --- after glslcpu)/m);
const host = [
  soft[0], ...'glsl64 glslpre glsl glsla4 glslgpu webgl glslcpu'.split(' ').map(readWeb),
  soft[1], `-1 SOFT-CACHED-COLORS !
  : WG-CACHE-READS SOFT-COLOR-READS @ ;
  : WG-CACHED-TARGET? STATE-OF COLOR-OWNER @ = ;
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
const snapshotHost = `
4200000 CONSTANT ACTUAL 4400000 CONSTANT EXPECTED
6E00000 CONSTANT GL-OUT 6B00004 CONSTANT CTX-OUT
VARIABLE FRAME-CONTEXT VARIABLE FRAME-BYTES
: CHECK ( f -- ) 0= IF -84 THROW THEN ;
: READ-CONTEXT CTX-OUT GL-RESULT 4 GL-BOX @ BOX> CHECK GL-RESULT @ FRAME-CONTEXT ! ;
: COMPARE-AT ( offset bytes -- )
  FRAME-BYTES ! READ-CONTEXT
  ACTUAL FRAME-BYTES @ GL-BOX @ BOX> CHECK
  EXPECTED FRAME-BYTES @ FRAME-CONTEXT @ WG-PIXELS
  ACTUAL EXPECTED FRAME-BYTES @ SAME? CHECK ;
: COMPARE-FRAME GL-OUT SWAP COMPARE-AT ;
: OLD-SNAPSHOT
  0 EXPECTED FRAME-BYTES @ WM-FILL
  EXPECTED FRAME-BYTES @ FRAME-CONTEXT @ WG-PIXELS
  EXPECTED GL-OUT FRAME-BYTES @ GL-BOX @ >BOX CHECK ;
: NEW-SNAPSHOT
  FRAME-BYTES @ FRAME-CONTEXT @ WG-OPAQUE-ROWS DUP 0= IF -85 THROW THEN
  GL-OUT ROT ROT GL-BOX @ >BOX-ROWS CHECK ;
: TIME-COPIES ( xt -- )
  TICKS >R 40 FOR DUP EXECUTE NEXT DROP TICKS R> - HZ 0F4240 / / U. ;
: COPY-TIMES ['] OLD-SNAPSHOT TIME-COPIES ['] NEW-SNAPSHOT TIME-COPIES ;
: FENCE-CHECKS ( -- )
  -1 WG-EARLY-FENCE !
  23 8 32 WG-NEW DUP 0= 0= CHECK DUP FRAME-CONTEXT ! WG-ON
  3F800000 0 0 3F800000 WG-CLEARCOLOR 4000 WG-CLEAR
  FENCE# @ 1+ >R WG-FLUSH FENCE# @ R@ = CHECK
  WG-FLUSH FENCE# @ R@ = CHECK
  EXPECTED 460 FRAME-CONTEXT @ WG-PIXELS FENCE# @ R> = CHECK
  EXPECTED @ FF0000FF = CHECK
  0 0 3F800000 3F800000 WG-CLEARCOLOR 4000 WG-CLEAR
  FENCE# @ 1+ >R EXPECTED 460 FRAME-CONTEXT @ WG-PIXELS FENCE# @ R> = CHECK
  EXPECTED @ FFFF0000 = CHECK
  FRAME-CONTEXT @ WG-FRAME CHECK
  23 8 12 WG-NEW DUP 0= 0= CHECK DUP >R WG-ON
  0 3F800000 0 3F800000 WG-CLEARCOLOR 4000 WG-CLEAR
  FENCE# @ >R EXPECTED 460 FRAME-CONTEXT @ WG-PIXELS FENCE# @ R> = CHECK
  EXPECTED @ FFFF0000 = CHECK
  R> WG-GONE FRAME-CONTEXT @ WG-GONE 0 WG-EARLY-FENCE ! ;
`;
host.push(snapshotHost);
const scripts = [
  [`HEX : WX-LITERAL ['] LIT , , ;  ' ; CONSTANT WA-SEMIS
     : JS-RANGEERROR 2DROP -55 THROW ; : REQUIRE 0= IF -56 THROW THEN ;`],
  [readWeb('glclient')], [readWeb('glcalls')],
  [`VARIABLE TEST-CTX
    : RED-BLUE ( w h flags -- )
      WG-NEW DUP REQUIRE DUP TEST-CTX ! 6B00004 !
      0 0 3F800000 3F800000 WG-CLEARCOLOR 4000 WG-CLEAR
      WG-SIZE? 1 RSHIFT >R >R 0 0 R> R> WG-SCISSOR
      C11 WG-ENABLE
      3F800000 0 0 3F800000 WG-CLEARCOLOR 4000 WG-CLEAR
      C11 WG-DISABLE ;
    0 0 WG-OPEN REQUIRE 23 8 32 RED-BLUE
    6E00000 460 TEST-CTX @ WG-PIXELS`],
  [`280 1E0 32 RED-BLUE 6E0001F 12C000 TEST-CTX @ WG-PIXELS`],
  [`23 8 13 RED-BLUE 6E00000 460 TEST-CTX @ WG-PIXELS`],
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
  for (let i = 0; i < scripts.length; i++) {
    await line(hex(host.length + i) + ' SOURCE# GL-BOX @ GIVE');
    if (i < 3) continue;
    const wide = i === 4;
    await line(wide ? '6E0001F 12C000 COMPARE-AT' : '460 COMPARE-FRAME');
    console.log(wide ? '640×480 unaligned snapshot rows match' :
      i === 3 ? 'Padded opaque snapshot rows match' : 'Alpha snapshot fallback matches');
    await line('FRAME-CONTEXT @ WG-CACHED-TARGET? .', i === 5 ? '0' : '-1');
    if (i === 3) {
      await line('WG-CACHE-READS U.', '2');
      await line('FRAME-CONTEXT @ WG-ON 0 0 1 1 1908 1401 EXPECTED 4 WG-READPIXELS EXPECTED @ U.', 'FF0000FF');
      await line('WG-CACHE-READS U.', '3');
      await line('FRAME-CONTEXT @ WG-FRAME CHECK NEW-SNAPSHOT 460 COMPARE-FRAME');
      await line('WG-CACHE-READS U.', '5');
      await line('FRAME-CONTEXT @ WG-GONE');
    }
    if (wide) {
      output = '';
      qemu.stdin.write('COPY-TIMES\r');
      const end = Date.now() + 30000;
      while (!/ ok\r\n$/.test(output) && Date.now() < end) await sleep(10);
      const times = /\r?\n([0-9A-F]+) ([0-9A-F]+) +ok/.exec(output);
      if (!times) throw Error('Timing output: ' + output);
      console.log('64 snapshots old/new microseconds:', ...times.slice(1).map(n => parseInt(n, 16)));
    }
  }
  await line('400 201 20 WG-NEW DUP WG-CACHED-TARGET? . WG-GONE', '0');
  await line('FENCE-CHECKS');
  console.log('Readback fences reuse flush and published frame work');
})().catch(e => { console.error(e.message); process.exitCode = 1; }).finally(() => qemu.kill('SIGKILL'));
