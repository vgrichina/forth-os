\ teapot.fth: the Utah teapot, in 320x200 VGA graphics or in text mode.
\ Tab switches between the two, arrows steer, Space pauses, Esc quits.
\ A z-buffered cloud of points; the per-point loop is in sys/potcode.fth.
INCLUDE /sys/vga.fth
INCLUDE /sys/potcode.fth
HEX
C00000 CONSTANT BUF                  \ scratch: 320x200 cells, depth*256+shade
BUF 40000 + CONSTANT PTS             \ then points: x y z nx ny nz
DECIMAL
VARIABLE PT>
: P,    ( n -- ) PT> @ ! 4 PT> +! ;
: CELLS 2* 2* ;
: U/    U/MOD NIP ;

\ --- sine: 1024 steps per turn, 4096 = 1 ---
CREATE SINES 4096 ALLOT
: HALF  ( i -- s ) 512 OVER - * DUP 16384 * 327680 ROT - U/ ;
: FILL-SINES 1024 FOR
    R@ 1- DUP 511 > IF 512 - HALF NEGATE ELSE HALF THEN
    R@ 1- CELLS SINES + !
  NEXT ;
: SIN   ( a -- n ) 1023 AND CELLS SINES + @ ;
: COS   256 + SIN ;

\ --- cubic Bezier at T (0..1024), leaving the tangent in TAN ---
VARIABLE T  VARIABLE TAN
: LP    ( a b -- n ) OVER - T @ * SAR10 + ;
: BEZ   ( a -- n )
  >R R@ @ R@ 4 + @ LP  R@ 4 + @ R@ 8 + @ LP  R@ 8 + @ R> 12 + @ LP
  >R DUP R> LP >R LP R>  2DUP SWAP - TAN !  LP ;
: MID   ( i n -- ) SWAP 1024 * 512 - SWAP U/ T ! ;

\ --- normals: scale N to length 1000 ---
CREATE N 12 ALLOT
: BIG   N @ ABS N 4 + @ ABS MAX N 8 + @ ABS MAX ;
: SCALE ( m d -- ) 3 FOR
    OVER R@ 1- CELLS N + DUP >R @ * OVER / R> !
  NEXT 2DROP ;
: SQ    DUP * ;
: SQRT  ( n -- r ) 1300 4 FOR 2DUP U/ + 2 U/ 1 MAX NEXT NIP ;
: UNIT  1000 BIG 1 MAX SCALE
  1000 N @ SQ N 4 + @ SQ + N 8 + @ SQ + SQRT SCALE ;

\ --- body and lid: curves turned about the z axis ---
VARIABLE CV  VARIABLE RR  VARIABLE ZZ  VARIABLE STEPS  VARIABLE ANG
: TURN, ( r -- ) DUP ANG @ COS * SAR12 P, ANG @ SIN * SAR12 P, ;
: RING  RR @ 2* 11 U/ 8 + STEPS !  STEPS @ FOR
    R@ 1024 * STEPS @ U/ ANG !
    RR @ TURN, ZZ @ P,  N @ TURN, N 8 + @ P,
  NEXT ;
: LATHE ( curve -- ) \ steps, 4 radii, 4 heights
  CV ! CV @ @ FOR
    R@ CV @ @ MID
    CV @ 4 + BEZ RR ! TAN @ N 8 + !  0 N 4 + !
    CV @ 20 + BEZ 1550 - ZZ ! TAN @ NEGATE N !
    UNIT RING
  NEXT ;
CREATE KNOB  40 ,    0 ,  800 ,    0 ,  200 , 3150 , 3150 , 2850 , 2700 ,
CREATE LID   46 ,  200 ,  400 , 1300 , 1300 , 2700 , 2550 , 2550 , 2400 ,
CREATE RIM   14 , 1400 , 1338 , 1438 , 1500 , 2400 , 2531 , 2531 , 2400 ,
CREATE SIDE  60 , 1500 , 1750 , 2000 , 2000 , 2400 , 1875 , 1350 ,  900 ,
CREATE LOWER 44 , 2000 , 2000 , 1500 , 1500 ,  900 ,  450 ,  225 ,  150 ,
CREATE BASE1 56 , 1500 , 1500 , 1425 ,    0 ,  150 ,   75 ,    0 ,    0 ,

\ --- handle and spout: tubes between curve A and curve B, half width W ---
CREATE VAL 20 ALLOT   CREATE DER 20 ALLOT
: VL    CELLS VAL + @ ;
: DR    CELLS DER + @ ;
: CURVE ( i -- ) DUP 16 * CV @ + 8 + BEZ
  OVER CELLS VAL + !  TAN @ SWAP CELLS DER + ! ;
VARIABLE S  VARIABLE H  VARIABLE G
VARIABLE X  VARIABLE Y  VARIABLE Z
VARIABLE XU VARIABLE YU VARIABLE ZU  VARIABLE XV VARIABLE YV VARIABLE ZV
: MIX   ( a b -- n ) OVER - S @ * SAR10 + ;
: CROSS ( a b c d -- n ) * >R * R> - ;
: SPOT
  T @ DUP * SAR10 3072 T @ 2* - * SAR10 S !
  1024 T @ - T @ * SAR10 DUP 2* G ! 3 * H !
  0 VL 2 VL MIX X !  1 VL 3 VL MIX Z !  4 VL H @ * SAR10 Y !
  2 VL 0 VL - G @ * SAR10 XU !  3 VL 1 VL - G @ * SAR10 ZU !
  1024 T @ 2* - 4 VL * SAR10 YU !
  0 DR 2 DR MIX XV !  1 DR 3 DR MIX ZV !  4 DR H @ * SAR10 YV !
  YU @ ZV @ ZU @ YV @ CROSS N !
  ZU @ XV @ XU @ ZV @ CROSS N 4 + !
  XU @ YV @ YU @ XV @ CROSS N 8 + !
  UNIT
  X @ 0 VL 2 VL + 2 / - N @ *  Y @ N 4 + @ * +
  Z @ 1 VL 3 VL + 2 / - N 8 + @ * +  0< IF -1 1 SCALE THEN ;
: SPOT, ( sign -- )
  X @ P, DUP Y @ * P, Z @ 1550 - P,  N @ P, N 4 + @ * P, N 8 + @ P, ;
: TUBE  ( a -- ) \ steps along, steps around, then Ax Az Bx Bz W
  CV ! CV @ @ FOR
    R@ CV @ @ MID  5 FOR R@ 1- CURVE NEXT
    CV @ 4 + @ FOR R@ CV @ 4 + @ MID  SPOT 1 SPOT, -1 SPOT, NEXT
  NEXT ;
CREATE HANDLE1 64 , 28 ,
  -1600 , -2300 , -2700 , -2700 ,  2025 , 2025 , 2025 , 1800 ,
  -1500 , -2500 , -3000 , -3000 ,  2250 , 2250 , 2250 , 1800 ,
  300 , 300 , 300 , 300 ,
CREATE HANDLE2 64 , 28 ,
  -2700 , -2700 , -2500 , -2000 ,  1800 , 1575 , 1125 ,  900 ,
  -3000 , -3000 , -2650 , -1900 ,  1800 , 1350 ,  938 ,  600 ,
  300 , 300 , 300 , 300 ,
CREATE SPOUT1 84 , 54 ,
  1700 , 2600 , 2300 , 2700 ,  1425 , 1425 , 2100 , 2400 ,
  1700 , 3100 , 2400 , 3300 ,   600 ,  825 , 2025 , 2400 ,
  660 , 660 , 250 , 250 ,
CREATE SPOUT2 16 , 28 ,
  2700 , 2800 , 2900 , 2800 ,  2400 , 2475 , 2475 , 2400 ,
  3300 , 3525 , 3450 , 3200 ,  2400 , 2494 , 2513 , 2400 ,
  250 , 250 , 150 , 150 ,
: BUILD PTS PT> !  FILL-SINES
  KNOB LATHE LID LATHE RIM LATHE SIDE LATHE LOWER LATHE BASE1 LATHE
  HANDLE1 TUBE HANDLE2 TUBE SPOUT1 TUBE SPOUT2 TUBE ;

\ --- view: screen axes, light and highlight directions in pot space ---
\ MX and the cells after it are read by CLOUD at fixed distances
CREATE MX 80 ALLOT
MX 12 + CONSTANT MU   MX 24 + CONSTANT MD
MX 36 + CONSTANT ML   MX 48 + CONSTANT MH
VARIABLE SPIN  VARIABLE TILT  VARIABLE SPEED
VARIABLE WR  VARIABLE WU  VARIABLE WD
: 3!    ( x y z a -- ) >R R@ 8 + ! R@ 4 + ! R> ! ;
: AIM   ( right up depth a -- ) >R WD ! WU ! WR ! R>
  3 FOR R@ 1- CELLS >R
    MX R@ + @ WR @ *  MU R@ + @ WU @ * +  MD R@ + @ WD @ * +  1000 /
    OVER R> + !
  NEXT DROP ;
: SMUL  ( a b -- n ) * SAR12 ;
: VIEW
  SPIN @ COS  SPIN @ SIN NEGATE  0  MX 3!
  SPIN @ SIN TILT @ SIN SMUL  SPIN @ COS TILT @ SIN SMUL  TILT @ COS  MU 3!
  SPIN @ SIN TILT @ COS SMUL  SPIN @ COS TILT @ COS SMUL
  TILT @ SIN NEGATE  MD 3!
  -500 600 -620 ML AIM  -278 333 -900 MH AIM ;

\ --- copper: shade 1..255 ---
: OUT   ( n -- ) 63 MIN DAC, ;
: COPPER ( i -- ) DUP IF
    DUP 20 * 64 U/ 4 + OUT  DUP DUP * 1150 U/ OUT
    DUP DUP * 255 U/ * 1350 U/ OUT
  ELSE DROP 2 OUT 3 OUT 9 OUT THEN ;
VARIABLE GFX
: SHOW-GFX  1 GFX !
  MODE320  0 DAC  256 FOR 256 R@ - COPPER NEXT ;
: SHOW-TEXT 0 GFX !
  TEXT-MODE  7 ATTR ! PAGE  15 ATTR !
  0 24 AT ."  Tab: graphics   arrows: spin and tilt   space: pause   Esc: quit"
  32 10 CRTC                                         \ no cursor
  BRIGHT
  16 FOR R@ 1- DUP INK 17 * COPPER NEXT ;
: SHADE ( a -- 0..15 ) C@ 241 * SAR12 ;
: BLOCKS \ every 4th pixel as half blocks, 80x48
  VGA BUF 5120 + 24 FOR 80 FOR
      DUP SHADE OVER 5120 + SHADE 16 * + 256 * 223 + >R OVER R> SWAP W!
      16 + SWAP 2 + SWAP
    NEXT 8960 + NEXT 2DROP ;

\ --- the show ---
: RENDER VIEW BUF 64000 2147483392 FILLC  PTS PT> @ PTS - 24 U/ MX CLOUD ;
: DRAW  RENDER GFX @ IF BUF SHOW-BUF ELSE BLOCKS THEN ;
VARIABLE PAUSED
: STEER ( c -- )
  DUP 203 = IF -2 SPEED +! THEN  DUP 205 = IF 2 SPEED +! THEN
  DUP 200 = IF TILT @ 12 + 256 MIN TILT ! THEN
  DUP 208 = IF TILT @ 12 - -256 MAX TILT ! THEN
  DUP 9 = IF GFX @ IF SHOW-TEXT ELSE SHOW-GFX THEN THEN
  32 = IF PAUSED @ 0= PAUSED ! THEN ;
: SHOW  SHOW-GFX
  BEGIN DRAW 39000 PACE  PAUSED @ 0= IF SPEED @ SPIN +! THEN
    INKEY DUP 27 = 0= WHILE STEER REPEAT DROP ;
: INIT  BUILD  BUF 2097152 + MX 60 + !
  60 SPIN ! 80 TILT ! 6 SPEED ! 0 PAUSED ! ;
: TEAPOT
  7 ATTR ! PAGE ." Making the teapot..." CR
  ." Tab: text or graphics   arrows: spin and tilt   space: pause   Esc: quit"
  INIT ['] SHOW SHOWING ;

1 15 0 57 S" Esc Tab     Stop" PAD
TEAPOT
