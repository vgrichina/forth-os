\ world.fth: the eye, and the faces of the level that it can see.
HEX
VECTOR EYE                               \ where it is
VECTOR ANGLES                            \ degrees: down, to the left, tilted
VECTOR V-AHEAD  VECTOR V-RIGHT  VECTOR V-UP
F# 0.75 CONSTANT ZOOM-X                  \ 1 / tan of half the angle of view; high as wide
F# 1.3333 CONSTANT ZOOM-Y                \ times 16/9

\ --- angles to vectors ---
VARIABLE SP'  VARIABLE CP'  VARIABLE SY'  VARIABLE CY'  VARIABLE SR'  VARIABLE CR'
: TURN     ( degrees sine cosine -- ) >R >R RADIANS SINCOS R> R> ROT SWAP ! ! ;
: ANGLE-VECTORS  ( angles -- )                 \ to FORWARD, RIGHT and UP
  DUP @ SP' CP' TURN  DUP 4 + @ SY' CY' TURN  8 + @ SR' CR' TURN
  CP' @ CY' @ F*  CP' @ SY' @ F*  SP' @ FNEGATE  V-AHEAD V!
  CR' @ SY' @ F*  SR' @ SP' @ F* CY' @ F* F-
  SR' @ SP' @ F* SY' @ F* CR' @ CY' @ F* F+ FNEGATE  SR' @ CP' @ F* FNEGATE  V-RIGHT V!
  CR' @ SP' @ F* CY' @ F* SR' @ SY' @ F* F+
  CR' @ SP' @ F* SY' @ F* SR' @ CY' @ F* F-  CR' @ CP' @ F*  V-UP V! ;

\ --- the matrix ---
\ The panel is upright and its top is to the left as the phone is held: what is up for the
\ player is the panel's right, and his right is its bottom. Visible from 4 to 1000 ahead
40 TABLE VIEWED
F# 1.00196 CONSTANT DEPTH-A   F# -8.0078 CONSTANT DEPTH-B     \ z = A w + B
: ROW!     ( vector zoom i -- ) \ one line of it: zoom * (vector . (point - EYE))
  4 * VIEWED + >R
  OVER EYE V. OVER F* FNEGATE R@ 30 + !
  3 FOR OVER R@ 1- 4 * + @ OVER F*  R> R@ SWAP >R  R@ 1- 10 * + ! NEXT R> DROP 2DROP ;
: VIEW!    ( -- )
  ANGLES ANGLE-VECTORS  V-UP ZOOM-Y 0 ROW!  V-RIGHT ZOOM-X FNEGATE 1 ROW!
  V-AHEAD DEPTH-A 2 ROW!  VIEWED 38 + DUP @ DEPTH-B F+ SWAP !  V-AHEAD 1.0 3 ROW! ;

\ --- what is outside of the view ---
40 TABLE FRUSTUM                         \ 4 planes through the eye that look inwards
: PLANE!   ( vector zoom i -- ) 10 * FRUSTUM + >R  V-AHEAD R@ V*+  R@ EYE V. R> C + ! ;
: FRUSTUM! ( -- )
  V-RIGHT ZOOM-X 0 PLANE!  V-RIGHT ZOOM-X FNEGATE 1 PLANE!  V-UP ZOOM-Y 2 PLANE!  V-UP ZOOM-Y FNEGATE 3 PLANE! ;
\ ( box planes n -- f ) all of the box, 2 times x y z, behind one of the planes?:
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; ldr d0,[x0]; ldr s1,[x0,#8]; ldur d2,[x0,#C];
\ ldr s3,[x0,#14]; mov v0.d[1],v1.d[0]; mov v2.d[1],v3.d[0]; 1: ldr q4,[x1],#10;
\ fmul v5.4s,v0.4s,v4.4s; fmul v6.4s,v2.4s,v4.4s; fmax v5.4s,v5.4s,v6.4s; mov s6,v5.s[1];
\ mov s7,v5.s[2]; fadd s5,s5,s6; fadd s5,s5,s7; mov s7,v4.s[3]; fcmp s5,s7; b.mi 2f;
\ subs w22,w22,#1; b.ne 1b; ret; 2: mov w22,#-1
CODE OUTSIDE?
  28C102E1 8B000280 8B010281 FD400000 BD400801 FC40C002 BD401403 6E180420 6E180462 3CC10424
  6E24DC05 6E24DC46 4E26F4A5 5E0C04A6 5E1404A7 1E2628A5 1E2728A5 5E1C0487 1E2720A0 54000084
  710006D6 54FFFE81 D65F03C0 12800016 ;
\ ( a to -- ) 6 numbers of 16 bits to floats: ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x22;
\ ldr d0,[x0]; ldr s1,[x0,#8]; sxtl v0.4s,v0.4h; sxtl v1.4s,v1.4h; scvtf v0.4s,v0.4s;
\ scvtf v1.4s,v1.4s; str q0,[x1]; str d1,[x1,#10]; ldr w22,[x23],#4
CODE UNPACK
  B84046E0 8B000280 8B160281 FD400000 BD400801 0F10A400 0F10A421 4E21D800 4E21D821 3D800020
  FD000821 B84046F6 ;
18 TABLE BOX
: LEAF-HIDDEN? ( leaf -- f ) 8 + BOX UNPACK  BOX FRUSTUM 4 OUTSIDE? ;

\ --- what the eye's leaf can see: a bit for each leaf but the first, runs of 0 packed ---
400 TABLE VISIBLE                        \ unpacked
VARIABLE VIEW-LEAF
VARIABLE VIS-BYTES
: UNPACK-VIS ( leaf -- )
  SUBMODELS 34 + @ 7 + 3 RSHIFT DUP VIS-BYTES !
  SWAP 4 + @ DUP -1 = IF DROP VISIBLE SWAP FF FILL EXIT THEN
  VISDATA + VISIBLE ROT OVER + >R        ( from to ; end )
  BEGIN DUP R@ U< WHILE
    OVER C@ ?DUP IF OVER C! 1+ SWAP 1+ SWAP
    ELSE OVER 1+ C@ 2DUP 0 FILL + SWAP 2 + SWAP THEN
  REPEAT R> DROP 2DROP ;

\ --- its faces, each in the chain of its texture ---
VARIABLE PICTURE#
VARIABLE INDICES#                        \ how many indices all of them need
: FACING?  ( eye surf -- f ) DUP S.BACK @ SWAP S.PLANE @ ROT SWAP ABOVE F0< NEGATE = ;
: SHOW-FACE ( surf -- )
  DUP S.GLOW @ OVER S.TEXTURE @ T.KIND @ 0= IF OVER GLOW-OF = 0= IF DUP RELIGHT THEN ELSE DROP THEN
  DUP S.CORNERS @ 2 - 3 * OVER S.TEXTURE @ 2DUP T.COUNT +!  SWAP INDICES# +!   ( surf texture )
  DUP T.CHAIN @ 2 PICK S.CHAIN !  T.CHAIN ! ;
: MARK-FACE ( surf -- )
  DUP S.SEEN @ PICTURE# @ = IF DROP EXIT THEN  PICTURE# @ OVER S.SEEN !
  EYE OVER FACING? IF SHOW-FACE ELSE DROP THEN ;
: MARK-LEAF ( leaf -- )
  DUP LEAF-HIDDEN? IF DROP EXIT THEN
  DUP 14 + W@ 2* MARKS + SWAP 16 + W@ FOR
    DUP W@ /SURF * SURFS + MARK-FACE 2 + NEXT DROP ;
: MARK-BYTE ( bits leaf -- ) \ 8 leaves from this one on
  BEGIN OVER WHILE OVER 1 AND IF DUP MARK-LEAF THEN  1C + SWAP 1 RSHIFT SWAP REPEAT 2DROP ;
: MARK-WORLD ( -- )
  EYE 0 LEAF-AT DUP VIEW-LEAF @ = IF DROP ELSE DUP VIEW-LEAF ! UNPACK-VIS THEN
  VIS-BYTES @ FOR R@ 1- VISIBLE + C@  R@ 1- 8 * 1+ 1C * LEAFS + MARK-BYTE NEXT ;

\ --- drawing them, a batch for each texture ---
: DRAW-CHAIN ( to texture -- to' ) \ to: room for indices
  DUP T.CHAIN @ ?DUP 0= IF DROP EXIT THEN
  OVER T.IMAGE @ USE  OVER T.KIND @ IF SHADED ELSE LIGHTMAPPED THEN
  2 PICK >R  ROT SWAP BEGIN              ( texture to surf ; its first index )
    SWAP OVER S.FIRST @ 2 PICK S.CORNERS @ ROT FAN
    SWAP S.CHAIN @ DUP 0= UNTIL DROP
  SWAP R> OVER T.COUNT @ BATCH  0 OVER T.CHAIN !  0 SWAP T.COUNT ! ;
: DRAW-WORLD ( -- )
  WORLD-MESH @ MESH  ATLAS @ LIGHTS
  INDICES# @ 4 * FRESH  TEXTURE-LIST @ #TEXTURES @ FOR
    DUP >R DRAW-CHAIN R> /TEXTURE + NEXT 2DROP ;
: RENDER   ( -- ) \ a picture, without showing it
  VIEW! FRUSTUM!  1 PICTURE# +!  0 INDICES# !  MARK-WORLD
  0 CLEAR  VIEWED PLACE  1 DEPTH  0 BACKS  DRAW-WORLD ;
