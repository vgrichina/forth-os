\ coggfx.fth: the display of cogward.fth, which includes this file: 320x200
\ graphics, and the same picture made of text characters.
\ Draws the same game state with textures, lit floors and smoothed sprites.
\ Its machine code is in sys/cogcode.fth. Written by Claude in the box.
HEX
C00000 CONSTANT GBUF            \ scratch: the next frame, 320x200 bytes
GBUF 10000 + CONSTANT TEXS      \ 16 textures of 64 columns of 64 texels
GBUF 20000 + CONSTANT LUTS      \ 16 light levels, then all white
GBUF 24000 + CONSTANT WORK      \ room to enlarge sprites
GBUF 28000 + CONSTANT ZG        \ wall distance for each column
GBUF 2A000 + CONSTANT PB        \ arguments for the CODE words: not in the
PB 40 + CONSTANT RAY            \ dictionary, as QEMU is slow when data
PB 80 + CONSTANT NP             \ changes next to machine code
PB C0 + CONSTANT QP
PB 100 + CONSTANT CP4
\ A texel is colour + 16 * shade. Shade 15 glows in the dark, 0 is a hole.
INCLUDE /sys/cogcode.fth
DECIMAL

\ --- palette: 16 colours in 16 shades, red when hurt ---
CREATE RGBS
28 C, 25 C, 24 C,  14 C, 17 C, 32 C,  10 C, 40 C, 14 C,   8 C, 34 C, 40 C,
46 C, 16 C, 11 C,  34 C, 20 C, 10 C,  44 C, 27 C,  9 C,  44 C, 45 C, 48 C,
30 C, 30 C, 35 C,  27 C, 33 C, 55 C,  24 C, 60 C, 26 C,  30 C, 60 C, 63 C,
63 C, 16 C, 10 C,  46 C, 29 C, 15 C,  63 C, 49 C, 16 C,  63 C, 63 C, 60 C,
VARIABLE REDDER
: PALETTE ( red? -- ) REDDER !  0 DAC
  256 FOR 256 R@ - DUP 15 AND 3 * RGBS + SWAP 4 RSHIFT ( rgb shade )
    OVER C@ OVER * 14 / REDDER @ IF 18 + THEN 63 MIN DAC,
    OVER 1+ C@ OVER * 14 / REDDER @ IF 2 / THEN 63 MIN DAC,
    SWAP 2 + C@ * 14 / REDDER @ IF 2 / THEN 63 MIN DAC,
  NEXT ;
: MAKE-LUTS
  16 FOR 256 FOR
    R@ 1- DUP 4 RSHIFT DUP 15 = 0= IF
      R> R> SWAP OVER >R >R 1- * 15 / THEN
    16 * SWAP 15 AND +
    R> R> SWAP OVER >R >R 1- 256 * R@ 1- + LUTS + C!
  NEXT NEXT
  256 FOR 255 LUTS 4096 + R@ 1- + C! NEXT ;

\ --- wall textures ---
VARIABLE GU VARIABLE GV VARIABLE BW VARIABLE BH VARIABLE BU VARIABLE BV
VARIABLE ROW
: SH ( colour shade -- texel ) 16 * + ;
: GRAIN ( -- n ) RND 3 AND ;
: BRICK ( colour mortar w h -- texel ) BH ! BW !
  GV @ BH @ /MOD ROW ! BV !
  GU @ ROW @ 1 AND BW @ * 2 / + 63 AND BW @ /MOD 5 * ROW @ 7 * + ROW ! BU !
  BU @ 2 < BV @ 2 < OR IF NIP 4 SH EXIT THEN DROP
  BU @ 2 = BV @ 2 = OR IF 13 SH EXIT THEN
  BU @ 1+ BW @ = BV @ 1+ BH @ = OR IF 6 SH EXIT THEN
  ROW @ 3 AND 7 + GRAIN + SH ;
: RIM ( n -- n ) 63 OVER - MIN ;
: T-STONE 9 1 32 16 BRICK ;
: T-RED   4 8 16 8 BRICK ;
: T-BRASS GU @ RIM GV @ RIM 2DUP MIN 3 < IF MIN 5 * 4 + 6 SWAP SH EXIT THEN
  2DUP 8 - ABS SWAP 8 - ABS + 3 < IF + 13 > IF 14 13 ELSE 14 14 THEN SH EXIT THEN
  + 64 SWAP - DUP 18 < IF DROP 6 7 GRAIN + SH EXIT THEN
  22 < IF 14 14 SH ELSE 14 7 GRAIN + SH THEN ;
: T-DOOR
  GU @ 53 - ABS GV @ 32 - ABS + 4 < IF 14 13 SH EXIT THEN
  GV @ RIM DUP 8 > SWAP 15 < AND IF
    GU @ 15 AND 8 - ABS GV @ RIM 11 - ABS + 2 < IF 7 14 ELSE 7 8 THEN SH EXIT THEN
  GU @ 15 AND 2 < IF 5 4 SH EXIT THEN
  13 GU @ 16 AND 8 / 7 + GRAIN + SH ;
: T-LIFT GU @ RIM 5 < IF 7 GU @ RIM 2* 5 + SH EXIT THEN
  GU @ GV @ + 8 AND IF 10 12 ELSE 2 4 THEN SH ;
: T-FLOOR GU @ 31 AND GV @ 31 AND MIN 0= IF 8 3 SH EXIT THEN
  GU @ GV @ XOR 32 AND IF 8 9 ELSE 0 8 THEN GRAIN + SH ;
: T-CEIL GU @ 31 AND DUP 9 < IF 8 MOD 0= IF 5 4 ELSE 5 8 GRAIN + THEN SH EXIT THEN
  DROP 1 4 GRAIN + SH ;
: TEX ( n -- a ) 4096 * TEXS + ;
VARIABLE TP
: PAINTED ( xt n -- ) TEX TP !
  64 FOR 64 R@ - GU ! 64 FOR 64 R@ - GV !
    DUP EXECUTE TP @ C! 1 TP +! NEXT NEXT DROP ;

\ --- sprites: 16x16 made smooth at 64x64, then embossed ---
VARIABLE EW VARIABLE EF VARIABLE ET VARIABLE EX VARIABLE EY
VARIABLE EP VARIABLE EA VARIABLE EB VARIABLE EC VARIABLE ED
: DOTAT ( x y -- c ) 2DUP OR EW @ U< IF EW @ * + EF @ + C@ ELSE 2DROP 0 THEN ;
: OUT4 ( c dx dy -- ) EY @ 2* + EW @ 2* * + EX @ 2* + ET @ + C! ;
: TWICE ( from to w -- ) EW ! ET ! EF !
  EW @ FOR R@ 1- EY ! EW @ FOR R@ 1- EX !
    EX @ EY @ DOTAT EP !      EX @ EY @ 1- DOTAT EA !
    EX @ 1+ EY @ DOTAT EB !   EX @ 1- EY @ DOTAT EC !
    EX @ EY @ 1+ DOTAT ED !
    EA @ ED @ = EB @ EC @ = OR IF EP @ EP @ EP @ EP @ ELSE
      EC @ EA @ = IF EA @ ELSE EP @ THEN
      EA @ EB @ = IF EB @ ELSE EP @ THEN
      ED @ EC @ = IF EC @ ELSE EP @ THEN
      EB @ ED @ = IF ED @ ELSE EP @ THEN THEN
    1 1 OUT4 0 1 OUT4 1 0 OUT4 0 0 OUT4
  NEXT NEXT ;
VARIABLE GLOWC                   \ red glows too: eyes
: SHADED ( c -- texel )
  DUP 0= IF EXIT THEN
  DUP 11 = OVER 15 = OR OVER 12 = GLOWC @ AND OR IF 15 SH EXIT THEN
  EX @ 2 - EY @ 2 - DOTAT OVER = 0= IF 14 SH EXIT THEN
  EX @ 2 + EY @ 2 + DOTAT OVER = IF 11 ELSE 7 THEN SH ;
: ENLARGE ( sprite n -- ) TEX TP !
  256 FOR DUP R@ 1- + C@ DUP 46 = IF DROP 0 ELSE DIGIT THEN WORK R@ 1- + C! NEXT DROP
  WORK WORK 1024 + 16 TWICE  WORK 1024 + WORK 2048 + 32 TWICE
  WORK 2048 + EF ! 64 EW !
  64 FOR 64 R@ - EX ! 64 FOR 64 R@ - EY !
    EX @ EY @ DOTAT SHADED TP @ C! 1 TP +! NEXT NEXT ;
CREATE SPRS SPR-A , SPR-B , SPR-Z , SPR-D , SPR-G , SPR-H , SPR-V , SPR-F0 , SPR-F1 ,
: MAKE-TEXTURES MAKE-LUTS
  ['] T-STONE 0 PAINTED ['] T-RED 1 PAINTED ['] T-BRASS 2 PAINTED
  ['] T-DOOR 3 PAINTED ['] T-LIFT 4 PAINTED
  ['] T-FLOOR 5 PAINTED ['] T-CEIL 6 PAINTED
  9 FOR R@ 4 < GLOWC ! R@ 1- 4 * SPRS + @ R@ 6 + ENLARGE NEXT ;
: SPRTEX ( sprite -- texture )
  9 FOR DUP R@ 1- 4 * SPRS + @ = IF DROP R> 6 + TEX EXIT THEN NEXT DROP 7 TEX ;

\ --- view: distances and directions here have 4096 for 1 ---
VARIABLE SA4 VARIABLE CA4 VARIABLE FLASH VARIABLE D4
: UDIV U/MOD NIP ;
: SIN4 ( a -- s ) 255 AND DUP 127 > IF 128 - -1 ELSE 1 THEN >R
  DUP 128 SWAP - * DUP 65536 * SWAP 4 * 81920 SWAP - UDIV R> * ;
: PB! ( n i -- ) 4 * PB + ! ;
: RAY@ ( i -- n ) 4 * RAY + @ ;
: RAY! ( n i -- ) 4 * RAY + ! ;
: LIGHT ( d -- level ) FLASH @ SWAP 20000 + UDIV 15 MIN ;
: LUT ( level -- a ) 256 * LUTS + ;
VARIABLE SX4 VARIABLE CX4
: ERASE4 0 FILLC ;
: GFLOOR ( y -- ) \ this many rows below the horizon, and above it
  DUP 4 < IF 88 OVER + 320 * GBUF + 80 ERASE4
    87 SWAP - 320 * GBUF + 80 ERASE4 EXIT THEN
  1114112 OVER 2* 1+ UDIV D4 !
  D4 @ SX4 @ * NEGATE DUP 4 PB!
  DUP 2 / SWAP 160 * - D4 @ CA4 @ * 8 LSHIFT + PX @ 24 LSHIFT + 2 PB!
  D4 @ CX4 @ * DUP 5 PB!
  DUP 2 / SWAP 160 * - D4 @ SA4 @ * 8 LSHIFT + PY @ 24 LSHIFT + 3 PB!
  D4 @ LIGHT LUT 1 PB!
  5 TEX 0 PB! DUP 88 + 320 * GBUF + 6 PB! PB FROW
  6 TEX 0 PB! 87 SWAP - 320 * GBUF + 6 PB! PB FROW ;
: AXIS4 ( pos rd -- sd step delta )
  DUP ABS 4 MAX 16777216 SWAP UDIV >R SWAP 255 AND SWAP
  0< IF R@ * 8 RSHIFT -1 ELSE 256 SWAP - R@ * 8 RSHIFT 1 THEN R> ;
: WALLTEX ( ch -- a )
  DUP 35 = IF DROP 0 TEX EXIT THEN DUP 82 = IF DROP 1 TEX EXIT THEN
  DUP 66 = IF DROP 2 TEX EXIT THEN 68 = IF 3 TEX ELSE 4 TEX THEN ;
: GWALL ( x -- ) DUP >R 2* 319 - 169 * 20 /
  DUP SA4 @ * 4096 / CA4 @ SWAP - RDX !  CA4 @ * 4096 / SA4 @ + RDY !
  PX @ RDX @ AXIS4 2 RAY! 5 RAY! 0 RAY!
  PY @ RDY @ AXIS4 3 RAY! 24 * 6 RAY! 1 RAY!
  PY @ 8 RSHIFT 24 * PX @ 8 RSHIFT + LEVEL + 4 RAY!
  RAY DDA
  7 RAY@ IF 1 RAY@ 3 RAY@ - ELSE 0 RAY@ 2 RAY@ - THEN 128 MAX D4 !
  D4 @ 4 RSHIFT R@ 4 * ZG + !
  7 RAY@ IF PX @ RDX @ ELSE PY @ RDY @ THEN
  D4 @ * 4096 / SWAP 16 * + 4032 AND
  4 RAY@ C@ WALLTEX + 0 PB!
  D4 @ LIGHT 7 RAY@ IF 3 * 2 RSHIFT THEN LUT 1 PB!
  D4 @ 64 * 17 UDIV DUP 3 PB!
  2097152 OVER UDIV 88 MIN               ( step half )
  SWAP OVER * 2097152 SWAP - 2 PB!
  DUP 2* 4 PB!  88 SWAP - 320 * GBUF + R> + 5 PB!  PB VCOL ;
: GWALL2 ( x -- ) \ one ray for two columns, enough for text mode
  DUP GWALL  4 * ZG + DUP @ SWAP 4 + !  1 PB 20 + +!  PB VCOL ;
VARIABLE COARSE
\ SS SL ST SZ as in text mode, but 4 times as large
: GCOL ( x -- )
  DUP 4 * ZG + @ SZ @ > 0= IF DROP EXIT THEN
  DUP SL @ - 64 * SS @ / 64 * SPR @ + 0 PB!  Y0 @ ST @ - SSTEP @ * 2 PB!
  Y0 @ 320 * GBUF + + 5 PB!  PB SCOL2 ;
: GBLIT SS @ 1 MAX DUP SS ! 4194304 SWAP UDIV DUP SSTEP ! 3 PB!
  ST @ 0 MAX Y0 ! ST @ SS @ + 176 MIN Y0 @ - 0 MAX 4 PB!
  SL @ 0 MAX SL @ SS @ + 320 MIN OVER - 0 MAX FOR DUP GCOL 1+ NEXT DROP ;
: GSHOW-OBJ LOOK SPRTEX SPR ! O.Z @ SZ ! 69632 O.Z @ / SS !
  O.L @ 240 * O.Z @ / 160 + SS @ 2 / - SL ! 88 SS @ 2 / - ST !
  O.P @ IF 16 ELSE O.Z @ 16 * LIGHT THEN LUT 1 PB! GBLIT ;
: GSPRITES NOBJ @ FOR R@ 1- OBJ PROJECT O.K @ 0= O.Z @ 64 < OR IF 0 O.Z ! THEN NEXT
  BEGIN FARTHEST BESTZ @ WHILE BEST @ O ! GSHOW-OBJ 0 O.Z ! REPEAT ;
: GFORK COOL @ 4 > IF SPR-F1 88 ELSE SPR-F0 104 THEN ST ! SPRTEX SPR !
  88 SS ! 116 SL ! 0 SZ ! 15 LUT 1 PB! GBLIT ;

\ --- text over the picture ---
VARIABLE TCOL VARIABLE TAT VARIABLE TROW
: GCHAR ( c -- ) 32 * FNT + TAT @ TROW !
  16 FOR COUNT 8 FOR
      DUP 128 AND IF TCOL @ TROW @ 8 + R@ - C! THEN 2*
    NEXT DROP 320 TROW +! NEXT DROP  8 TAT +! ;
: GPUTS ( a u x y colour -- ) TCOL ! 320 * + GBUF + TAT !
  FOR COUNT GCHAR NEXT DROP ;
: GSHADOW ( a u y -- ) >R 40 MIN 2DUP 5 R@ 1+ 0 GPUTS 4 R> 254 GPUTS ;
: GMSG MSGT @ 0= IF EXIT THEN -1 MSGT +!
  MSGU @ 39 > IF
    38 BEGIN DUP MSGA @ + C@ 32 = 0= WHILE 1- REPEAT
    MSGA @ OVER 4 GSHADOW
    1+ DUP MSGA @ + SWAP MSGU @ SWAP - 20 GSHADOW
  ELSE MSGA @ MSGU @ 4 GSHADOW THEN ;
VARIABLE HUDK
CREATE NUMS 4 ALLOT
: GNUM ( n x colour -- ) >R >R 0 MAX 100 U/MOD 10 MOD 48 + NUMS C!
  10 U/MOD 48 + NUMS 1+ C! 48 + NUMS 2 + C!  NUMS 3 R> 180 R> GPUTS ;
: GHUD HP @ 0 MAX AMMO @ 128 * + GEARS @ 65536 * + LVL @ 1048576 * +
  DUP HUDK @ = IF DROP EXIT THEN HUDK !
  24 FOR 200 R@ - 320 * GBUF + 320 R@ 24 = IF 222 ELSE R@ 1 = IF 54 ELSE 81 THEN THEN
    ROT ROT FOR 2DUP C! 1+ NEXT 2DROP NEXT
  S" HP" 8 180 206 GPUTS     HP @ 32 HP @ 30 < IF 252 ELSE 255 THEN GNUM
  S" CHARGE" 72 180 206 GPUTS AMMO @ 128 255 GNUM
  S" GEARS" 168 180 206 GPUTS GEARS @ 48 + NUMS C! NUMS 1 216 180 255 GPUTS
  S" /3" 224 180 255 GPUTS
  S" FLOOR" 256 180 206 GPUTS LVL @ 48 + NUMS C! NUMS 1 304 180 255 GPUTS ;

: GRENDER AIM PA @ SIN4 SA4 ! PA @ 64 + SIN4 CA4 !
  SA4 @ 169 * 160 / SX4 ! CA4 @ 169 * 160 / CX4 !
  COOL @ 5 > IF 450000 ELSE 320000 THEN FLASH !
  88 FOR R@ 1- GFLOOR NEXT  COARSE @ IF 160 FOR R@ 1- 2* GWALL2 NEXT ELSE 320 FOR R@ 1- GWALL NEXT THEN
  ZG 640 + @ ZB 160 + !                      \ for TARGET
  GSPRITES GFORK ;
: GDRAW GRENDER GMSG GHUD
  HURT @ 0= 0= DUP REDDER @ = IF DROP ELSE PALETTE THEN
  GBUF SHOW320 ;
: SHOW-GFX MODE320 0 PALETTE -1 HUDK ! ;


\ --- text mode: the same picture in 80x22 characters ---
\ Each cell gets two of 16 colours, chosen for this game, and one of: full
\ block, shades that mix both, or a half block. Least squared error wins.
CREATE TPAL                      \ replaces the 16 text colours
 0 C,  0 C,  0 C,   7 C,  9 C, 17 C,   6 C, 25 C,  9 C,   8 C, 34 C, 40 C,
31 C, 10 C,  7 C,  18 C, 10 C,  5 C,  41 C, 26 C, 11 C,  41 C, 41 C, 45 C,
16 C, 16 C, 19 C,  17 C, 21 C, 36 C,  24 C, 60 C, 26 C,  30 C, 60 C, 63 C,
63 C, 16 C, 10 C,  27 C, 33 C, 54 C,  63 C, 49 C, 16 C,  63 C, 63 C, 60 C,
HEX
C80000 CONSTANT SOL              \ for 32768 colours: error, best plain colour
CA0000 CONSTANT MIX              \ error, best cell of one mixed colour
CC0000 CONSTANT QUADB            \ 160x44 colour sums, 10 bits each for r g b
CC8000 CONSTANT PACK             \ the 256 graphics colours in that form
CC9000 CONSTANT COMBOS           \ r g b noise cell, for each usable mix
DECIMAL
VARIABLE FGC VARIABLE BGC VARIABLE K4 VARIABLE C>
: TC    ( colour part -- n ) SWAP 3 * + TPAL + C@ ;
: ISQRT ( n -- r ) 0 BEGIN 2DUP DUP 1+ * > WHILE 1+ REPEAT NIP ;
: BLEND ( part -- n ) \ the eye adds light, about the square of the value
  FGC @ OVER TC DUP * K4 @ *  BGC @ ROT TC DUP * 4 K4 @ - * +  4 / ISQRT ;
: NOISE ( -- n ) \ prefer mixes of similar colours, which look smoother
  0 3 FOR FGC @ R@ 1- TC BGC @ R@ 1- TC - DUP * + NEXT
  K4 @ 4 K4 @ - * * 160 / ;
: C>,   ( n -- ) C> @ ! 4 C> +! ;
: COMBO ( fg bg quarters -- ) K4 ! BGC ! FGC !
  0 BLEND C>, 1 BLEND C>, 2 BLEND C>, NOISE C>,
  K4 @ 4 = IF 219 ELSE 175 K4 @ + THEN  BGC @ 16 * FGC @ + 256 * + C>, ;
: PAIRS ( a -- ) 16 FOR DUP R@ 1- = 0= IF
    DUP R@ 1- 1 COMBO  DUP R@ 1- < IF DUP R@ 1- 2 COMBO THEN THEN NEXT DROP ;
: MAKE-COMBOS COMBOS C> !
  16 FOR R@ 1- 0 4 COMBO NEXT  16 FOR R@ 1- PAIRS NEXT ;
: LEVEL5 ( n -- n ) 31 AND DUP IF 2* 1+ THEN ;
: BEST-OF ( count -- cell error ) \ of the first mixes in the list
  NP 16 + ! COMBOS NP 12 + ! NP NEAREST  NP 24 + @ NP 20 + @ ;
: MAKE-CELLS MAKE-COMBOS
  32768 FOR R@ 1-
    DUP 10 RSHIFT LEVEL5 NP !  DUP 5 RSHIFT LEVEL5 NP 4 + !  DUP LEVEL5 NP 8 + !
    4 *  376 BEST-OF 16 LSHIFT OR OVER MIX + !
    16 BEST-OF 8 LSHIFT SWAP 8 RSHIFT 15 AND OR SWAP SOL + ! NEXT
  256 FOR R@ 1- DUP 15 AND 3 * RGBS + SWAP 4 RSHIFT  0 3 FOR ( rgb shade sum )
      1024 * >R OVER C@ OVER * 14 / 63 MIN R> +  ROT 1+ ROT ROT NEXT
    NIP NIP R@ 1- 4 * PACK + ! NEXT ;
: PICTURE ( to -- ) \ GBUF as characters
  CP4 12 + !  QUADB CP4 !  22 CP4 16 + !  80 CP4 20 + !
  GBUF QP !  PACK QP 4 + !  QUADB QP 8 + !  44 QP 12 + !
  QP QUADS CP4 CELLS! ;
: COLOURS ( red? -- ) REDDER !
  16 FOR R@ 1- DUP INK
    DUP 0 TC REDDER @ IF 18 + 63 MIN THEN DAC,
    DUP 1 TC REDDER @ IF 2 / THEN DAC,
        2 TC REDDER @ IF 2 / THEN DAC, NEXT ;
: SHOW-TEXT \ 16 backgrounds instead of blinking, and no gaps between cells
  PAGE BRIGHT NARROW  32 10 CRTC  0 COLOURS ;
: TDRAW 1 COARSE ! GRENDER 0 COARSE !
  HURT @ 0= 0= DUP REDDER @ = IF DROP ELSE COLOURS THEN
  VGA PICTURE HUD ;
