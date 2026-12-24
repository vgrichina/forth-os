#!/usr/bin/env node
// Native WebGL extension registration, atomic validation and A4xx blend encoding.
const assert = require('node:assert/strict');
const { run } = require('./paint.js');

const files = ['test/gpulist.fth', 'web/glsl64.fth', 'web/glslpre.fth', 'web/glsl.fth',
  'web/glsla4.fth', 'web/glslgpu.fth', 'web/webgl.fth'];

run('arm', 'webgl-minmax', files, `
VARIABLE FIRST
: CHECK ( flag -- ) 0= IF ." FAIL " BYE THEN ;
: EQUATIONS? ( rgb alpha -- ) .BLEND-EQ 4 + S@ = SWAP .BLEND-EQ S@ = AND CHECK ;
: TRY-MINMAX ( -- )
  2000000 1800000 WG-OPEN CHECK
  40 40 33 WG-NEW DUP CHECK FIRST !
  8007 8006 WG-BLENDEQUATION WG-GETERROR 500 = CHECK
  8006 8008 WG-BLENDEQUATION WG-GETERROR 500 = CHECK
  8006 8006 EQUATIONS?
  S" ext_BLEND_MinMax" WG-EXTENSION CHECK
  8007 8008 WG-BLENDEQUATION WG-GETERROR 0= CHECK
  8007 8008 EQUATIONS?
  0 0 0 0 WG-BLENDFUNC  BE2 WG-ENABLE
  BLENDS 1810161 = CHECK
  0 RING> ! SAY-COLORS
  RING @ 20A8 = CHECK  RING 4 + @ 1810161 = CHECK
  8006 8007 WG-BLENDEQUATION BLENDS 1610000 = CHECK
  8008 8006 WG-BLENDEQUATION BLENDS 181 = CHECK
  8007 8009 WG-BLENDEQUATION WG-GETERROR 500 = CHECK
  8008 8006 EQUATIONS?
  302 303 1 0 WG-BLENDFUNC  800A 800B WG-BLENDEQUATION BLENDS 410726 = CHECK
  40 40 33 WG-NEW CHECK
  8008 8007 WG-BLENDEQUATION WG-GETERROR 500 = CHECK
  8006 8006 EQUATIONS?
  FIRST @ WG-ON 8008 8007 WG-BLENDEQUATION WG-GETERROR 0= CHECK
  8008 8007 EQUATIONS?
  ." MINMAX OK " ;
TRY-MINMAX WG-EXTENSIONS TYPE CR BYE
`).then(output => {
  assert.match(output, /MINMAX OK .* EXT_blend_minmax\s/);
  console.log('Native WebGL EXT_blend_minmax passed');
}).catch(error => {
  console.error(error);
  process.exitCode = 1;
});
