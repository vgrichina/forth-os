\ gpudoom.fth: Doom's picture on the whole panel, by the GPU. Goes after doom/main.fth,
\ whose PLAY it replaces, and needs gpu.fth in the system. The CPU only copies the 448 x
\ 200 bytes; the GPU looks up the colors and makes it as large as the panel. There are two
\ pictures, so that the game goes on while one is on its way to the panel.
HEX
GPU-RAM 50000 + CONSTANT PIXELS#     \ the copy
GPU-RAM 66000 + CONSTANT PALETTE-AT  \ its 100 colors
GPU-RAM 9F80 + CONSTANT ALL-OF-IT    \ two triangles
GPU-RAM 68000 + CONSTANT NAMES       \ what to touch, 40 x 40 pixels
GPU-RAM 6C000 + CONSTANT NAME-CORNERS
\ ( from to n -- ) 10h bytes at a time
\ mov w2,w22; ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1;
\ 1: ldp x3,x4,[x0],#16; stp x3,x4,[x1],#16; subs w2,w2,#16; b.hi 1b
CODE COPY10 2A1603E2 28C102E1 B84046F6 8B000280 8B010281 A8C11003 A8811023 71004042 54FFFFA8 ;
CREATE PALETTE-SHADER                \ see gpu.fth
  2000 , 57309904 ,                  \ (sy)(ss)(rpt1)bary.f (ei)r1.x, (r)0, r0.x
  0 , 500 ,                          \ (rpt5)nop
  9 , A0C01F04 ,                     \ sam r1.x, r1.x, s#0, t#0: n / 255, 0, 0, 1
  2000009 , B0C01F04 ,               \ (sy)sam r1.x, r1.x, s#0, t#1: color n of a row of 100
  0 , 10000000 ,                     \ (sy)nop
  0 , 3000000 ,                      \ end
: PALETTED   ( -- )                  \ use it, and both as textures: the nearest pixel
  SHADERS 180 + 8 PAINTED
  6 30 GPU-CMD 900000 >GPU 0 >GPU  2 FOR 920 >GPU 2010 >GPU NEXT
  12 30 GPU-CMD 900000 >GPU 1 >GPU
  2100B200 >GPU  SCREENW F LSHIFT C8 OR >GPU  SCREENW 9 LSHIFT >GPU  0 >GPU  PIXELS# GPU-AT  0 >GPU 0 >GPU 0 >GPU
  27006880 >GPU  800001 >GPU  80000 >GPU  0 >GPU  PALETTE-AT GPU-AT  0 >GPU 0 >GPU 0 >GPU ;
: PALETTE!   ( n -- )
  300 * S" PLAYPAL" LUMP# LUMP DROP +  PALETTE-AT
  100 FOR OVER DUP C@ OVER 1+ C@ 8 LSHIFT OR SWAP 2 + C@ 10 LSHIFT OR FF000000 OR OVER !
    4 + SWAP 3 + SWAP NEXT 2DROP ;
\ --- the shape of it: a row of the panel is 1080 pixels for 200, so 4.5 for a column are right ---
VARIABLE ZOOM                        \ 10000: all SCREENW columns are as wide as the panel
VARIABLE BARS                        \ pixels left black at each side
: SHAPE!     ( bars zoom columns-not-seen -- ) SIDES! ZOOM ! BARS ! ;
: WIDE       0 10CCD A SHAPE! ;      \ 4.5 each: the panel shows 427, more than the original
: NARROW     F0 10CCD MARGIN SHAPE! ; \ 4.5 each: 320, as the original, 4 wide and 3 high
: STRETCHED  0 16666 MARGIN SHAPE! ; \ 6 each: 320 over all of it, a third too wide
: BETWEEN-BARS ( -- )                \ draw only there; FULL-VIEW ends it
  780 BARS @ - 10 LSHIFT 438 OR 10001 - 209C GPU-SAY  BARS @ 10 LSHIFT 209D GPU-SAY ;
VARIABLE PENDING                     \ a picture the GPU has got, not yet sent
VARIABLE TOP   VARIABLE ROW          \ of one of them: x of its upper edge, v in NAMES
: LEFT,      ( drop -- ) >R 0  ROW @ R@ 3F0 * +  TOP @ R> - 6C CORNER, ;
: RIGHT,     ( drop -- ) >R 0  ROW @ R@ 3F0 * + BF OR  TOP @ R> - 7F CORNER, ;
: NAME,      ( a u row x -- )        \ at the right edge, where doom/main.fth has it
  TOP !  DUP 4000 * ROW !  1000 * NAMES + LETTERS
  10 LEFT, 10 RIGHT, 0 LEFT,  0 LEFT, 10 RIGHT, 0 RIGHT, ;
: PUMP       ( -- )
  PENDING @ IF GPU-IDLE? IF SENDING? 0= IF SWITCH-OVER 0 PENDING ! THEN THEN THEN ;
: WAIT-PUMP  ( -- )
  TICKS BEGIN PENDING @ WHILE POLL PUMP  TICKS OVER - HZ > IF S" The GPU hangs" ERROR-HOOK THEN REPEAT DROP ;
: BLIT       ( -- )
  WAIT-PUMP  PALETTE# DUP COLORS# @ = IF DROP ELSE DUP COLORS# ! PALETTE! THEN
  SCREEN# PIXELS# SCREENW SCREENH * COPY10
  0 CLEAR  PALETTED BETWEEN-BARS  UNTURNED ZOOM @ MATRIX 14 + !  ALL-OF-IT 6 TRIANGLES
  UNTURNED 1 BLEND  NAMES 40 40 TEXTURE  NAME-CORNERS 18 TRIANGLES  FENCE  1 PENDING ! ;
: GPU-LOOP
  BEGIN
    CHARS TOUCH PUMP
    BEGIN NEXT-TIC @ TICKS - 0< 0= WHILE CHARS PUMP REPEAT
    ['] THINK THINKING TIMED  PUMP  ['] DRAW DRAWING TIMED  PUMP
    ['] BLIT BLITTING TIMED  MORE-SOUND  1 FRAMES +!
  QUITTING @ UNTIL ;
: PLAY       ( -- )                  \ until Quit or Ctrl-C
  0 QUITTING !  GPU-OPEN 0= IF ." without the GPU" CR NARROW PLAY EXIT THEN
  SHADERS 180 + 80 ERASE  PALETTE-SHADER SHADERS 180 + 30 MOVE
  ALL-OF-IT AT> !
  0 FF00 81 81 CORNER,  0 FFFF 81 7F CORNER,  0 0 7F 81 CORNER,
  0 0 7F 81 CORNER,  0 FFFF 81 7F CORNER,  0 FF 7F 7F CORNER,
  NAMES 4000 ERASE  NAME-CORNERS AT> !
  S" Menu" 0 61 NAME,  S" Weapon" 1 24 NAME,  S" Use" 2 -19 NAME,  S" Fire" 3 -55 NAME,
  NAMES 1000 FOR DUP @ 90FFFFFF AND OVER ! 4 + NEXT DROP     \ the picture shows through
  -1 COLORS# !  0 PENDING !  TAPS @ >R 0 TAPS !
  TICKS DUP NEXT-TIC ! SINCE !  0 FRAMES !
  ['] GPU-LOOP ['] OWN CATCH  QUIET  R> TAPS !  THROW ;
WIDE
