\ teapot.fth: the Utah teapot, in 320x200 VGA graphics or in text mode.
\ Tab switches between the two, arrows steer, Space pauses, Esc quits.
\ A z-buffered cloud of points; the per-point loop is x86 code.
HEX
CODE SAR10 C1FB0A ;                  \ n / 1024, rounding down
CODE SAR12 C1FB0C ;                  \ n / 4096
CODE W! 58 6689043B 5B ;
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

\ --- CLOUD ( points count mx -- ) draws every point into BUF ---
: HX    \ lay down hex bytes up to ;
  BEGIN PARSE-NAME OVER C@ 59 = 0= WHILE
    BEGIN DUP WHILE OVER 2 NUMBER 0= IF DROP ERROR-HOOK THEN C, STEP STEP
    REPEAT 2DROP
  REPEAT 2DROP ;
: FAR,  ( -- a ) HERE 0 , ;
: LAND  ( a -- ) HERE OVER - 4 - SWAP ! ;
HEX
: CELL, ( p m -- ) \ edx = [esi+p] * [ebx+m]; eax += edx
  8B C, 56 C, SWAP C,  0F C, AF C, 53 C, C,  01 C, D0 C, ;
: DOT,  ( p m -- ) \ eax = (vector at esi+p . row at ebx+m) / 4096
  31 C, C0 C,  2DUP CELL,  4 + SWAP 4 + SWAP 2DUP CELL,
  4 + SWAP 4 + SWAP CELL,  C1 C, F8 C, 0C C, ;
\ esi = point, ebx = mx, edi = BUF, ebp = count, ecx = depth from the eye
HEADER CLOUD ' NATIVE ,
  HX 58 5A 56 57 51 55 01FB 8D343A 89C5 8B7B3C ;
  HERE
  C 18 DOT,  HX 3DFA000000 0F8F ; FAR,            \ faces away: skip
  0 18 DOT,  HX 05F82A0000 89C1 ;                 \ depth + 11000
  0 0 DOT,   HX 69C0E4010000 69D1A0000000 01D0 99 F7F9 3D3F010000 0F83 ; FAR,
             HX 894348 ;                          \ column
  0 C DOT,   HX 69C01CFEFFFF 6BD160 01D0 99 F7F9 3DC7000000 0F83 ; FAR,
  HX 69C040010000 034348 8D1487 C1E108 ;
  HX 3B0A 7219 3B4A04 7214 3B8A00050000 720C                                    3B8A04050000 0F83 ; FAR,
  HX 895348 ;
  C 24 DOT,  HX 85C0 7902 31C0 69C0A9000000 C1F80A 83C016 50 ;  \ diffuse
  C 30 DOT,  HX 2D34030000 7902 31C0 0FAFC0 69C098000000 C1F810 ; \ highlight
  HX 5A 01D0 3DFF000000 7E05 B8FF000000 01C8 8B5348
     3B02 7302 8902  3B4204 7303 894204
     3B8200050000 7306 898200050000  3B8204050000 7306 898204050000 ;
  LAND LAND LAND LAND
  HX 83C618 4D 0F85 ; HERE 4 + - ,
  HX 5D 59 5F 5E 5B FFE1 ; ALIGN
\ ( a n x -- ) store x in n cells
CODE FILL 58 5A 57 51 8D3C17 89C1 89D8 F3AB 59 5F 5B ;
\ ( buf a -- ) low bytes of 64000 cells to the graphics screen
CODE BLIT 5A 56 57 51 8D3417 8D3C1F B9803E0000
  8A660C 8A4608 C1E010 8A6604 8A06 AB 83C610 49 75EB 59 5F 5E 5B ;
A0000 PHYS CONSTANT GRAPH

\ --- VGA registers: misc, 5 sequencer, 25 CRTC, 9 graphics, 21 attribute ---
CREATE GREGS HX 63  03010F000E
  5F4F508254 80BF1F0041 0000000000 009C8E8F28 4096B9A3FF
  0000000000 40050FFF  0001020304 0506070809 0A0B0C0D0E 0F41000F0000 ;
CREATE TREGS 40 ALLOT                \ the text mode we came from
CREATE FONT 2000 ALLOT
CREATE COLORS 300 ALLOT
: FLIP  3DA PC@ DROP ;
: GET   ( a n port -- a+n ) SWAP 0 SWAP FOR ( a port i )
    2DUP SWAP PC!  >R 2DUP 1+ PC@ SWAP C! SWAP 1+ SWAP R> 1+ NEXT 2DROP ;
: SET   ( a n port -- a+n ) SWAP 0 SWAP FOR
    2DUP SWAP PC!  >R OVER C@ OVER 1+ PC! SWAP 1+ SWAP R> 1+ NEXT 2DROP ;
: REGS@ ( a -- )
  3CC PC@ OVER C! 1+  5 3C4 GET  19 3D4 GET  9 3CE GET
  15 FOR FLIP 15 R@ - 3C0 PC! 3C1 PC@ OVER C! 1+ NEXT DROP
  FLIP 20 3C0 PC! ;
: REGS! ( a -- )
  11 3D4 PC! 3D5 PC@ 7F AND 3D5 PC!
  COUNT 3C2 PC!  5 3C4 SET  19 3D4 SET  9 3CE SET
  FLIP 15 FOR 15 R@ - 3C0 PC! COUNT 3C0 PC! NEXT DROP
  20 3C0 PC! ;
: SEQ!  ( v i -- ) 3C4 PC! 3C5 PC! ;
: GC!   ( v i -- ) 3CE PC! 3CF PC! ;
: PLANE2 4 2 SEQ! 7 4 SEQ! 2 4 GC! 0 5 GC! 4 6 GC! ;  \ where the font is
: SAVE-TEXT
  TREGS REGS@  PLANE2 GRAPH FONT 2000 MOVE  TREGS REGS!
  0 3C7 PC! COLORS 300 FOR 3C9 PC@ OVER C! 1+ NEXT DROP ;
: TEXT-MODE
  TREGS REGS!  PLANE2 FONT GRAPH 2000 MOVE  TREGS REGS!
  0 3C8 PC! COLORS 300 FOR COUNT 3C9 PC! NEXT DROP  7 ATTR ! PAGE ;
DECIMAL

\ --- copper: shade 1..255 ---
: OUT   ( n -- ) 63 MIN 969 PC! ;
: COPPER ( i -- ) DUP IF
    DUP 20 * 64 U/ 4 + OUT  DUP DUP * 1150 U/ OUT
    DUP DUP * 255 U/ * 1350 U/ OUT
  ELSE DROP 2 OUT 3 OUT 9 OUT THEN ;
: DAC   ( i -- reg ) DUP 6 = IF DROP 20 ELSE DUP 7 > IF 48 + THEN THEN ;
VARIABLE GFX
: SHOW-GFX  1 GFX !
  GREGS REGS!  GRAPH 16000 0 FILL
  0 968 PC!  256 FOR 256 R@ - COPPER NEXT ;
: SHOW-TEXT 0 GFX !
  TEXT-MODE  15 ATTR !
  0 24 AT ."  Tab: graphics   arrows: spin and tilt   space: pause   Esc: quit"
  32 10 CRTC                                         \ no cursor
  FLIP 48 960 PC! TREGS 56 + C@ 247 AND 960 PC!      \ no blinking
  16 FOR R@ 1- DUP DAC 968 PC! 17 * COPPER NEXT ;
: SHADE ( a -- 0..15 ) C@ 241 * SAR12 ;
: BLOCKS \ every 4th pixel as half blocks, 80x48
  VGA BUF 5120 + 24 FOR 80 FOR
      DUP SHADE OVER 5120 + SHADE 16 * + 256 * 223 + >R OVER R> SWAP W!
      16 + SWAP 2 + SWAP
    NEXT 8960 + NEXT 2DROP ;

\ --- the show ---
: RENDER VIEW BUF 64000 2147483392 FILL  PTS PT> @ PTS - 24 U/ MX CLOUD ;
: DRAW  RENDER GFX @ IF BUF GRAPH BLIT ELSE BLOCKS THEN ;
VARIABLE PAUSED  VARIABLE LAST
: PACE BEGIN LAST @ PIT - 65535 AND 39000 > STALE @ OR UNTIL PIT LAST ! ;
: STEER ( c -- )
  DUP 203 = IF -2 SPEED +! THEN  DUP 205 = IF 2 SPEED +! THEN
  DUP 200 = IF TILT @ 12 + 256 MIN TILT ! THEN
  DUP 208 = IF TILT @ 12 - -256 MAX TILT ! THEN
  DUP 9 = IF GFX @ IF SHOW-TEXT ELSE SHOW-GFX THEN THEN
  32 = IF PAUSED @ 0= PAUSED ! THEN ;
: SHOW  SHOW-GFX
  BEGIN DRAW PACE  PAUSED @ 0= IF SPEED @ SPIN +! THEN
    INKEY DUP 27 = 0= WHILE STEER REPEAT DROP ;
: INIT  BUILD  BUF 2097152 + MX 60 + !
  60 SPIN ! 80 TILT ! 6 SPEED ! 0 PAUSED ! ;
: TEAPOT
  7 ATTR ! PAGE ." Making the teapot..." CR
  ." Tab: text or graphics   arrows: spin and tilt   space: pause   Esc: quit"
  INIT SAVE-TEXT ['] SHOW CATCH TEXT-MODE THROW ;

TEAPOT
