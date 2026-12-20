# Doom for forth-os: the contract between the parts

Goal: the shareware episode (E1M1..E1M9) playable on the Nexus 5X, started with
`fastboot boot` alone. All of it is Forth; machine code only as hex `CODE` words
with the assembly in a comment. Original data: build/doom1.wad (md5
f0cefca49926d00903cf57551d901abe, never committed). Reference source:
build/doom-ref/DOOM-master/linuxdoom-1.10 (GPL 2). No sound, demos, savegames or network.

Files, in load order, and who writes them:

| files | owner | provides |
|---|---|---|
| defs.fth | shared, change only by agreement | structures, level arrays, fixed point, ALLOC |
| trig.fth wad.fth map.fth draw.fth render.fth things.fth | RENDER | below |
| info.fth play*.fth hud.fth game.fth | GAME | below |
| main.fth, forth/*, tools/*, build.sh, test/* | PLATFORM | below |

RENDER
- `FINESINE FINECOSINE FINETANGENT ( angle>>13h -- fixed )`, `TANTOANGLE`
- `P>ANGLE2 ( x1 y1 x2 y2 -- angle )`
- `LUMP# ( a u -- n | -1 )`, `LUMP ( n -- a size )`, `LUMPS`; names case-insensitive
- `TEXTURE# ( a u -- n | -1 )` "-" is 0, `FLAT# ( a u -- n )`, and the translation tables
  `TEXTURE-NOW` and `FLAT-NOW` ( cell arrays by number ) for animation and switches
- `RENDER-INIT ( -- )` once; sets KEEP. `LOAD-MAP ( episode map -- )` level arrays, no things
- `IN-SUBSECTOR ( x y -- subsector )`, `SIDE-OF ( x y node -- 0 | 1 )`
- `RENDER ( -- )` the view of PLAYER into SCREEN#, SCREENW x 168, with sprites and weapon
- `PATCH ( x y lump-address -- )` draws a patch, x from MARGIN on, clipped to SCREENW x 200
- `SKYTEXTURE` variable

GAME
- `SPRNAMES` 4 letters each, `#SPRITES`; `STATES` `/STATE` with sprite, frame (8000 = bright),
  tics, action, next; `MOBJINFO`; numbers as in info.h. First thing to deliver.
- `GAME-INIT ( -- )` after RENDER-INIT. `NEW-GAME ( skill episode map -- )`
- `TIC ( -- )` one 35th of a second with the input in CMD; handles level changes,
  death and rebirth, title, menu and intermission
- `DRAW ( -- )` the whole SCREENW x 200 picture for the current state, status bar included
- `PALETTE# ( -- n )` which of PLAYPAL's 14 palettes
- `MENU-KEY ( c -- )` Esc, Enter, arrows as 200.. 208 203 205, Y and N; weapons 1..7
  through `WEAPON-KEY ( n -- )`

PLATFORM
- forth/native.fth: from `NATIVE-ON` on, `:` makes ARM machine code from ordinary
  colon definitions, so the code of the others needs no change to be fast
- the ramdisk of the boot image has the WAD, then the Forth sources behind it
- main.fth: loads the files, runs TIC 35 times a second and DRAW in between, sends
  SCREEN# to the panel turned and enlarged (4 wide, 3 high: 1333 x 1000), touch controls, USB keys

Rules for all: words may not depend on the timer or on `TICK`. No DO/LOOP, no DOES>,
no EXIT from inside FOR without `R> DROP`; `n FOR .. NEXT` counts R@ from n to 1.
Code addresses (xts) can be opcodes below 40, so run them with EXECUTE only.
