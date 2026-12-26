// Native WebGL port and presentation counters for the optional Wine fixture.
module.exports = ({ add, say, hex, file }) => {
  const soft = require('node:fs').readFileSync('test/gpusoft.fth', 'latin1')
    .split(/^(?=\\ --- after glslcpu)/m);
  const gpu = [add(soft[0]), ...'glsl64 glslpre glsl glsla4 glslgpu webgl glslcpu'.split(' ').map(file),
    add(soft[1]), add('GLSL-ALONE')];
  for (const i of gpu) say(`${hex(i)} FILE# EVALUATE HEX`, '');
  say(`${hex(file('wasm'))} FILE# EVALUATE HEX ${hex(file('waops'))} FILE# EVALUATE HEX`, '');
  say(`VARIABLE P1 : MENU-TURNS 8 FOR 0 0 0 P1 @ INPUT> DROP NEXT ;
    VARIABLE DOC# VARIABLE APP-DOC VARIABLE 'APP-DRAWERS VARIABLE 'APP-CLOSE : STILL? -1 ;
    1 OPENED# ! VARIABLE AWAKE VARIABLE JS-AT VARIABLE JS-ROOM 4800000 JS-AT ! 4000000 JS-ROOM !
    600000 CONSTANT NET-ROOM 80000 CONSTANT STORE-ROOM 20000 CONSTANT STORE-LIMIT`, '');
  say(`${hex(file('glserver'))} FILE# EVALUATE HEX ${hex(file('glcalls'))} FILE# EVALUATE HEX`, '');
  const gameplay = process.env.WINE_QUAKE_GAMEPLAY === '1';
  const counters = add(`HEX
VARIABLE WINE-DRAWS VARIABLE WINE-SWAPS VARIABLE WINE-OP
${gameplay ? `
\\ Reserve dedicated test scratch between the pool counts and host JS.
4200000 CONSTANT WINE-FRAME
VARIABLE WINE-HAS-FRAME VARIABLE WINE-FRAME-DRAWS VARIABLE WINE-LAST-DRAWS
: WINE-SNAPSHOT ( -- )
  0 WINE-HAS-FRAME !
  WINE-DRAWS @ WINE-LAST-DRAWS @ - WINE-FRAME-DRAWS !
  WINE-DRAWS @ WINE-LAST-DRAWS !
  WG-SIZE? 1E0 = SWAP 280 = AND 0= IF EXIT THEN
  1 BG-ARG @ 12C000 = 0= IF EXIT THEN
  BG-ARGS @ DUP BG-DATA = IF DROP BG-WRITE @ THEN
  WINE-FRAME 12C000 BG-OWNER @ BOX> WINE-HAS-FRAME ! ;
: WINE-PIXELS ( -- )
  WINE-HAS-FRAME @ IF
    CR ." wine-rgb "
    12 FOR 12 R@ - A * 96 + 280 * 4 * WINE-FRAME + 118 +
      29 FOR DUP @ FFFFFF AND U. 28 + NEXT DROP
    NEXT CR
  THEN ;
` : ''}
: WINE-ARRAYS WG-DRAWARRAYS 1 WINE-DRAWS +! ;
: WINE-ELEMENTS WG-DRAWELEMENTS 1 WINE-DRAWS +! ;
: WINE-PORT ( context op box -- ok? )
  OVER >R BG-PORT DUP IF R@ FF AND 1 BG-COUNT @ 1+ WITHIN IF
    R@ FF AND 1- 10 * BG-TABLE + @ ['] WG-PIXELS = IF 1 WINE-SWAPS +! ${gameplay ? 'WINE-SNAPSHOT' : ''} THEN
  THEN THEN R> DROP ;
: GL-COUNT ( real-xt wrapper-xt -- )
  SWAP WINE-OP !
  BG-COUNT @ FOR R@ 1- 10 * BG-TABLE + DUP @ WINE-OP @ = IF OVER SWAP ! ELSE DROP THEN NEXT DROP ;
' WG-DRAWARRAYS ' WINE-ARRAYS GL-COUNT
' WG-DRAWELEMENTS ' WINE-ELEMENTS GL-COUNT
`);
  say(`${hex(counters)} FILE# EVALUATE HEX`, '');
  const drivers = ['glclient', 'glcalls', 'domgl'].map(f => `${hex(file(f))} FILE# X @ GIVE`).join(' ');
  say(` : WINE-GL-IN X ! ${drivers} S" HEX -1 WEBGL-ROOM !" X @ GIVE X @ BG-ADMIT ['] WINE-PORT 7 X @ PORT ;`.trim(), '');
};

// virt.img stores the boot Forth as text. Keep every source offset and the
// production image intact, reserving only the upper half of test RAM.
module.exports.largePoolImage = function (file) {
  const fs = require('node:fs'), image = fs.readFileSync(file), text = image.toString('latin1');
  const match = /^: BOARD'S  \( -- \) .* POOL ;$/m.exec(text);
  // Current virtual boards keep only 128 MiB worth of reference counts
  // in their dictionary. Reserve the larger count table below JS scratch.
  const counts = text.includes('LOW-COUNTS COUNTS !') ? '3F00000 COUNTS ! ' : '';
  const board = ": BOARD'S  ( -- ) " + counts + "60000000 PHYS 20000000 POOL ;";
  if (!match || match[0].length < board.length)
    throw new Error("The virtual boot image has no compatible BOARD'S definition. Run ./build.sh.");
  image.write(board.padEnd(match[0].length), match.index, 'latin1');
  // The baseline emulator image uses a seven-digit pool limit. Borrow a
  // following space so that updating it preserves the image offsets.
  const cap = 'C000000 CONSTANT POOL-MAX\nCREATE USERS POOL-MAX C RSHIFT ALLOT ';
  const at = text.indexOf(cap);
  if (at >= 0) image.write('20000000 CONSTANT POOL-MAX\nCREATE USERS POOL-MAX C RSHIFT ALLOT', at, 'latin1');
  else if (!text.includes('20000000 CONSTANT POOL-MAX'))
    throw new Error('The virtual boot image does not support a 512 MiB pool. Run ./build.sh.');
  const kernel = 'build/wine-quake2-virt.img';
  fs.writeFileSync(kernel, image);
  return kernel;
};
