#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const { run, CPU } = require('./paint');

// Use with TCG=1 ICOUNT=1 and --bench for instruction-counted upload trials.
if (process.env.ICOUNT && !process.env.TCG) throw Error('Use TCG=1 with ICOUNT=1');
if (process.env.ICOUNT) CPU.arm.qemu.push('-accel', 'tcg', '-icount', 'shift=0,align=off,sleep=off');
const words = ['test/gpulist.fth', 'web/glsl64.fth', 'web/glslpre.fth',
  'web/glsl.fth', 'web/glsla4.fth', 'web/glslgpu.fth', 'web/webgl.fth'];
const constants = String.raw`HEX
: CHECK ( f -- ) 0= IF S" WebGL upload test" ERROR THEN ;
: GPU-TEST-OPEN ( -- ) 2000000 1800000 WG-OPEN CHECK ;
: FREE? ( a bytes -- f ) PAGES SWAP WIDE-ROOM - C RSHIFT LAST-USED 0< ;
: RETIRE ( bytes -- a ) DUP ROOM DUP >R SWAP GIVE-BACK R> ;
: TEST-CONTEXT ( -- ) 40 30 33 WG-NEW DUP CHECK WG-ON ;
VARIABLE TEST-BUFFER
: TEST-BIND ( -- ) WG-CREATEBUFFER DUP CHECK DUP TEST-BUFFER ! 8892 SWAP WG-BINDBUFFER ;
: STORAGE ( -- addr ) TEST-BUFFER @ OBJ 10 + @ ;
`;
const regression = String.raw`
VARIABLE FIRST
VARIABLE SECOND
VARIABLE THIRD
: FENCE-WRAP ( -- )
  GPU-TEST-OPEN  FFFFFFFE FENCE# !  FENCE# @ NOTE' !
  1 RETIRE FIRST !  FENCE
  1001 RETIRE SECOND !  1 FENCE# +!
  SWEEP  FIRST @ 1 FREE? CHECK  SECOND @ 1001 FREE? 0= CHECK
  FENCE# @ NOTE' !  SWEEP  SECOND @ 1001 FREE? CHECK  LATE# @ 0= CHECK ;
: QUEUE-WRAP ( -- )
  GPU-TEST-OPEN  0 FENCE# !  0 NOTE' !
  1 RETIRE DROP  FENCE SWEEP
  1 RETIRE FIRST !  3FE FOR 1 RETIRE DROP NEXT  1 RETIRE SECOND !
  LATE# @ 400 = CHECK  FIRST @ 1 FREE? 0= CHECK  SECOND @ 1 FREE? 0= CHECK
  1 RETIRE THIRD !
  LATE# @ 1 = CHECK  FIRST @ 1 FREE? CHECK  SECOND @ 1 FREE? CHECK  THIRD @ 1 FREE? 0= CHECK
  FENCE SWEEP  THIRD @ 1 FREE? CHECK  LATE# @ 0= CHECK ;
: STREAM-COPY ( -- )
  GPU-TEST-OPEN  0 FENCE# ! 0 NOTE' ! TEST-CONTEXT TEST-BIND
  8892 DATA 40 88E0 WG-BUFFERDATA  WG-GETERROR 0= CHECK
  STORAGE FIRST !  DUE TEST-BUFFER @ OBJ 1C + !
  8892 DATA 40 + 40 88E8 WG-BUFFERDATA  WG-GETERROR 0= CHECK
  STORAGE SECOND !  FIRST @ SECOND @ = 0= CHECK
  DUE TEST-BUFFER @ OBJ 1C + !
  8892 0 40 88E4 WG-BUFFERDATA  WG-GETERROR 0= CHECK
  STORAGE THIRD !  FIRST @ THIRD @ = 0= CHECK  SECOND @ THIRD @ = 0= CHECK
  FIRST @ 40 FREE? 0= CHECK  SECOND @ 40 FREE? 0= CHECK
  FIRST @ @ A5A5A5A5 = CHECK  FIRST @ 3C + @ A5A5A5A5 = CHECK
  SECOND @ @ 5A5A5A5A = CHECK  SECOND @ 3C + @ 5A5A5A5A = CHECK
  THIRD @ @ 0= CHECK  THIRD @ 3C + @ 0= CHECK
  8892 8764 WG-BUFFER?  2DROP WG-ANSWER @ 40 = CHECK
  8892 8765 WG-BUFFER?  2DROP WG-ANSWER @ 88E4 = CHECK
  FENCE SWEEP  FIRST @ 40 FREE? CHECK  SECOND @ 40 FREE? CHECK  THIRD @ 40 FREE? 0= CHECK ;
FENCE-WRAP  QUEUE-WRAP  STREAM-COPY
: REUSE-FRESH ( -- )
  GPU-TEST-OPEN 0 FENCE# ! 0 NOTE' ! TEST-CONTEXT TEST-BIND
  8892 DATA 40 88E0 WG-BUFFERDATA STORAGE FIRST !
  DUE TEST-BUFFER @ OBJ 1C + !
  8892 0 DATA 40 + 40 WG-BUFFERSUBDATA STORAGE SECOND !
  FIRST @ SECOND @ = 0= CHECK
  8892 DATA 40 88E0 WG-BUFFERDATA STORAGE SECOND @ = CHECK
  FIRST @ 40 FREE? 0= CHECK  FIRST @ @ A5A5A5A5 = CHECK
  SECOND @ @ A5A5A5A5 = CHECK  WG-GETERROR 0= CHECK ;
: REUSE-CHECK-ROOM ( -- )
  GPU-TEST-OPEN 0 FENCE# ! 0 NOTE' ! TEST-CONTEXT TEST-BIND
  1000 RETIRE FIRST ! FENCE SWEEP
  FIRST @ WIDE-ROOM - C RSHIFT NEXT-PAGE !
  1000 ROOM FIRST @ = CHECK  12345678 FIRST @ !
  8892 DATA 40 88E0 WG-BUFFERDATA  WG-GETERROR 0= CHECK
  STORAGE FIRST @ = 0= CHECK  FIRST @ @ 12345678 = CHECK ;
REUSE-FRESH REUSE-CHECK-ROOM
." PASS fresh backing reuse and stale range rejection" CR
." PASS fence rollover, full retirement queue, and upload preservation" CR BYE`;
const benchmark = String.raw`
CREATE SIZES 40 , 120 , 55C , 300 , 1000 , 1310 , 2668 , 80 ,
CREATE TOUCHED 4000 ALLOT
VARIABLE COUNT-PAGES
VARIABLE DELAY
: TOUCH ( a bytes -- ) PAGES SWAP WIDE-ROOM - C RSHIFT TOUCHED + SWAP FOR 1 OVER C! 1+ NEXT DROP ;
: PAGE-COUNT ( -- n ) 0 TOUCHED 4000 FOR DUP C@ ROT + SWAP 1+ NEXT DROP ;
: PART ( slot -- )
  7 AND 4 * SIZES + @ >R 8892 DATA R@ 88E0 WG-BUFFERDATA
  COUNT-PAGES @ IF STORAGE R@ TOUCH THEN
  R> DROP  DUE TEST-BUFFER @ OBJ 1C + ! ;
: FRAME ( -- )
  31 FOR R@ 1- PART NEXT
  1 FENCE# +! FENCE# @ DELAY @ - 0 MAX NOTE' ! ;
: READY ( delay -- )
  DELAY ! GPU-TEST-OPEN  0 FENCE# ! 0 NOTE' ! TEST-CONTEXT TEST-BIND ;
: BATCH ( -- ) 20 FOR FRAME NEXT  WG-GETERROR 0= CHECK ;
: TRIAL ( delay -- )
  READY  0 COUNT-PAGES ! TICKS >R BATCH TICKS R> - ." timing " DELAY @ U. U. CR ;
: FOOTPRINT ( delay -- )
  READY  TOUCHED 4000 ERASE -1 COUNT-PAGES ! BATCH ." pages " DELAY @ U. PAGE-COUNT U. CR ;
: TRIALS 5 FOR  1 TRIAL  2 TRIAL  0 TRIAL NEXT ;
TRIALS
1 FOOTPRINT  2 FOOTPRINT  0 FOOTPRINT
." hz " HZ U. CR BYE`;

async function main() {
  const timed = process.argv.includes('--bench');
  const bytes = timed ? Buffer.alloc(0x2668, 0x75)
    : Buffer.concat([Buffer.alloc(0x40, 0xa5), Buffer.alloc(0x40, 0x5a)]);
  const output = await run('arm', timed ? 'webgl-upload-time' : 'webgl-upload-retirement',
    words, constants + (timed ? benchmark : regression), bytes, 120000);
  if (timed) {
    assert.equal((output.match(/^timing /gm) || []).length, 15, output);
    assert.equal((output.match(/^pages /gm) || []).length, 3, output);
    assert.match(output, /^hz [0-9A-F]+/m, output);
  } else {
    assert.match(output, /^PASS fence rollover, full retirement queue, and upload preservation$/m, output);
    assert.match(output, /^PASS fresh backing reuse and stale range rejection$/m, output);
  }
  console.log(output.trim());
}

main().catch(error => { console.error(error); process.exitCode = 1; });
