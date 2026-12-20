\ world.fth: the eye, and the faces of the level that it can see.
HEX
VECTOR EYE                               \ where it is
VECTOR ANGLES                            \ degrees: down, to the left, tilted
VECTOR V-AHEAD  VECTOR V-RIGHT  VECTOR V-UP      \ its directions
VECTOR FORWARD  VECTOR ASIDE  VECTOR ALOFT         \ those of the last ANGLE-VECTORS
VARIABLE NOW                             \ the time in the level, seconds
VARIABLE STEP-TIME                       \ how long this picture takes
\ 1 / tan of half the angle of view. The original's 90 degrees across on a screen 4 wide and 3
\ high are 74 from top to bottom, and 106 across on this one, 16 wide and 9 high
CREATE ZOOM-X F# 0.75 ,   CREATE ZOOM-Y F# 1.3333333 ,

\ --- angles to vectors ---
VARIABLE SP'  VARIABLE CP'  VARIABLE SY'  VARIABLE CY'  VARIABLE SR'  VARIABLE CR'
: TURN     ( degrees sine cosine -- ) >R >R RADIANS SINCOS R> R> ROT SWAP ! ! ;
: ANGLE-VECTORS ( angles -- )            \ to AHEAD, ASIDE (right) and ALOFT
  DUP @ SP' CP' TURN  DUP 4 + @ SY' CY' TURN  8 + @ SR' CR' TURN
  CP' @ CY' @ F*  CP' @ SY' @ F*  SP' @ FNEGATE  FORWARD V!
  CR' @ SY' @ F*  SR' @ SP' @ F* CY' @ F* F-
  SR' @ SP' @ F* SY' @ F* CR' @ CY' @ F* F+ FNEGATE  SR' @ CP' @ F* FNEGATE  ASIDE V!
  CR' @ SP' @ F* CY' @ F* SR' @ SY' @ F* F+
  CR' @ SP' @ F* SY' @ F* SR' @ CY' @ F* F-  CR' @ CP' @ F*  ALOFT V! ;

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
  ANGLES ANGLE-VECTORS  FORWARD V-AHEAD V>V  ASIDE V-RIGHT V>V  ALOFT V-UP V>V
  V-UP ZOOM-Y @ 0 ROW!  V-RIGHT ZOOM-X @ FNEGATE 1 ROW!
  V-AHEAD DEPTH-A 2 ROW!  VIEWED 38 + DUP @ DEPTH-B F+ SWAP !  V-AHEAD 1.0 3 ROW! ;

: ZOOM!    ( 1/tan -- ) DUP ZOOM-X !  F# 1.7777778 F* ZOOM-Y ! ;
: AS-READ  ( n -- n' )                   \ its digits as decimal ones, whatever BASE it was typed in
  DUP IF BASE @ U/MOD RECURSE A * + THEN ;
: FOV      ( degrees -- )                \ across: 90 FOV typed while it runs. 106 is the usual
  AS-READ A MAX AA MIN S>F RADIANS F# 0.5 F* SINCOS SWAP F/ ZOOM! ;

\ --- what is outside of the view ---
40 TABLE FRUSTUM                         \ 4 planes through the eye that look inwards
: PLANE!   ( vector zoom i -- ) 10 * FRUSTUM + >R  V-AHEAD R@ V*+  R@ EYE V. R> C + ! ;
: FRUSTUM! ( -- )
  V-RIGHT ZOOM-X @ 0 PLANE!  V-RIGHT ZOOM-X @ FNEGATE 1 PLANE!  V-UP ZOOM-Y @ 2 PLANE!
  V-UP ZOOM-Y @ FNEGATE 3 PLANE! ;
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
VECTOR VIEWPOINT                         \ the eye, as the level or the door sees it
VARIABLE INDICES#                        \ how many indices all of them need
: FACING?  ( eye surf -- f ) DUP S.BACK @ SWAP S.PLANE @ ROT SWAP ABOVE F0< NEGATE = ;
: SHOW-FACE ( surf -- )
  DUP S.TEXTURE @ T.KIND @ 0= IF
    DUP GLOW-OF OVER S.GLOW @ = IF #LIT @ IF DUP SPOTTED? ELSE 0 THEN ELSE -1 THEN IF DUP RELIGHT THEN THEN
  DUP S.CORNERS @ 2 - 3 * OVER S.TEXTURE @ 2DUP T.COUNT +!  SWAP INDICES# +!   ( surf texture )
  DUP T.CHAIN @ 2 PICK S.CHAIN !  T.CHAIN ! ;
: MARK-FACE ( surf -- )
  DUP S.SEEN @ PICTURE# @ = IF DROP EXIT THEN  PICTURE# @ OVER S.SEEN !
  VIEWPOINT OVER FACING? IF SHOW-FACE ELSE DROP THEN ;
: MARK-LEAF ( leaf -- )
  DUP LEAF-HIDDEN? IF DROP EXIT THEN
  DUP 14 + W@ 2* MARKS + SWAP 16 + W@ FOR
    DUP W@ /SURF * SURFS + MARK-FACE 2 + NEXT DROP ;
: MARK-BYTE ( bits leaf -- ) \ 8 leaves from this one on
  BEGIN OVER WHILE OVER 1 AND IF DUP MARK-LEAF THEN  1C + SWAP 1 RSHIFT SWAP REPEAT 2DROP ;
: MARK-WORLD ( -- )
  EYE 0 LEAF-AT DUP VIEW-LEAF @ = IF DROP ELSE DUP VIEW-LEAF ! UNPACK-VIS THEN
  VIS-BYTES @ FOR R@ 1- VISIBLE + C@  R@ 1- 8 * 1+ 1C * LEAFS + MARK-BYTE NEXT ;

\ ( box plane -- 1 | 2 | 3 ) 1: some of the box is before the plane, 2: some of it behind
\ ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x22; ldr d0,[x0]; ldr s1,[x0,#8]; ldur d2,[x0,#C];
\ ldr s3,[x0,#14]; ldr d4,[x1]; ldp s5,s6,[x1,#8]; fmul v0.2s,v0.2s,v4.2s;
\ fmul v2.2s,v2.2s,v4.2s; fmul s1,s1,s5; fmul s3,s3,s5; fmax v16.2s,v0.2s,v2.2s;
\ fmin v17.2s,v0.2s,v2.2s; fmax s18,s1,s3; fmin s19,s1,s3; faddp s16,v16.2s; faddp s17,v17.2s;
\ fadd s16,s16,s18; fadd s17,s17,s19; fcmp s16,s6; cset w0,ge; fcmp s17,s6; cset w1,mi;
\ orr w22,w0,w1,lsl #1
CODE SIDES
  B84046E0 8B000280 8B160281 FD400000 BD400801 FC40C002 BD401403 FD400024 2D411825 2E24DC00
  2E24DC42 1E250821 1E250863 0E22F410 0EA2F411 1E234832 1E235833 7E30DA10 7E30DA31 1E322A10
  1E332A31 1E262200 1A9FB7E0 1E262220 1A9F57E1 2A010416 ;
: BOX-SEEN? ( node -- f ) \ is a leaf that BOX touches in VISIBLE?
  DUP 0< IF -2 SWAP - DUP 0< IF DROP 0 EXIT THEN
    DUP 3 RSHIFT VISIBLE + C@ SWAP 7 AND RSHIFT 1 AND EXIT THEN
  18 * NODES + BOX OVER @ 14 * PLANES + SIDES        ( node sides )
  DUP 1 AND IF OVER 4 + SW@ RECURSE IF 2DROP 1 EXIT THEN THEN
  2 AND IF 6 + SW@ RECURSE ELSE DROP 0 THEN ;

\ --- light that moves and flickers ---
100 TABLE STYLE-TEXTS                    \ of 40 styles: a letter each 10th of a second, z is bright
: ZLEN     ( a -- n ) DUP BEGIN DUP C@ WHILE 1+ REPEAT SWAP - ;
: FLICKER  ( -- )
  40 FOR R@ 1- 4 * STYLE-TEXTS + @ ?DUP IF DUP ZLEN ?DUP IF
      NOW @ F# 10 F* F>S SWAP U/MOD DROP + C@ 61 - 16 * ELSE DROP 100 THEN
    R@ 1- 4 * GLOW + ! THEN NEXT ;
: NEW-LIGHT ( key -- light ) \ in the place of one with the same key, or of a dead one
  LIGHT-LIST  #LIGHTS FOR R@ 1- /LIGHT * LIGHT-LIST +    ( key best light )
    DUP L.DIES @ NOW @ F< IF SWAP DROP DUP THEN
    2 PICK OVER L.KEY @ = 3 PICK AND IF NIP R> DROP DUP 1 >R THEN DROP NEXT
  DUP /LIGHT 0 FILL  SWAP OVER L.KEY ! ;
: LIGHTS-NOW ( -- )
  0 #LIT !  #LIGHTS FOR R@ 1- /LIGHT * LIGHT-LIST +
    DUP L.DIES @ NOW @ F< 0= IF
      DUP L.RADIUS @ OVER L.DECAY @ STEP-TIME @ F* F-  DUP F0< IF 2DROP ELSE
      OVER L.RADIUS ! DUP LIT-BY #LIT @ 4 * + ! 1 #LIT +! DROP THEN ELSE DROP THEN NEXT ;

\ --- what moves by itself: textures that take turns, and water ---
VARIABLE OTHER-FRAME                     \ of the door
: IMAGE-NOW ( texture -- image )
  DUP OTHER-FRAME @ IF T.ALT ELSE T.MAIN THEN @  ?DUP 0= IF DUP T.MAIN @ THEN
  ?DUP IF NIP NOW @ F# 5 F* F>S OVER @ U/MOD DROP 1+ 4 * + @ THEN T.IMAGE @ ;
100 TABLE WAVES                          \ 8 + 8 sin, twice around
: WAVES!   100 FOR R@ 1- S>F F# 0.0490873852 F* SINCOS DROP F# 8 F* F# 8 F+ F>S R@ 1- WAVES + C! NEXT ;
WAVES!
\ ( from colors line to waves -- ) 80 x 80 pixels of a texture of 40 x 40, each taken from a
\ place that swings: add x5,x20,x22; ldp w4,w2,[x23],#8; ldp w1,w0,[x23],#8; ldr w22,[x23],#4;
\ add x0,x20,x0; add x1,x20,x1; add x4,x20,x4; mov w6,#0; 1: ldrb w7,[x5,w6,uxtw]; mov w8,#0;
\ mov x9,x4; 2: ldrb w10,[x5,w8,uxtw]; add w10,w10,w6; and w10,w10,#3F; add w11,w8,w7;
\ and w11,w11,#3F; orr w10,w11,w10,lsl #6; ldrb w10,[x0,w10,uxtw]; ldr w10,[x1,w10,uxtw #2];
\ str w10,[x9],#4; add w8,w8,#1; cmp w8,#80; b.lo 2b; add x4,x4,w2,uxtw; add w6,w6,#1;
\ cmp w6,#80; b.lo 1b
CODE WARP
  8B160285 28C10AE4 28C102E1 B84046F6 8B000280 8B010281 8B040284 52800006 386648A7 52800008
  AA0403E9 386848AA 0B06014A 1200154A 0B07010B 1200156B 2A0A196A 386A480A B86A582A B800452A
  11000508 7102011F 54FFFEA3 8B224084 110004C6 710200DF 54FFFDC3 ;
: WARPED   ( texture -- ) \ once a picture
  DUP T.WARPED @ PICTURE# @ = IF DROP EXIT THEN  PICTURE# @ OVER T.WARPED !
  DUP T.FROM @ DUP 18 + @ + SOLID  ROT 0 SWAP T.IMAGE @ LEVEL NIP NIP SWAP
  NOW @ F# 20 F* F>S 7F AND WAVES + WARP ;

\ --- the sky: two pictures on a flat dome around the eye, which move past each other ---
18 CONSTANT DOME-COLS   0C CONSTANT DOME-ROWS    \ its parts
DOME-COLS 1+ DOME-ROWS 1+ * CONSTANT #DOME
#DOME 14 * TABLE DOME                    \ direction x y z, and the place in the picture
: DOME-POINT ( a i -- )
  DOME-COLS 1+ U/MOD  S>F F# 3.14159265 F* DOME-ROWS S>F F/ F# 1.5707963 F- SINCOS  ( a around height flat )
  ROT S>F F# 6.2831853 F* DOME-COLS S>F F/ SINCOS  2 PICK F* >R F* R>          ( a z y x )
  SWAP ROT 3 PICK V!
  DUP V@ F# 3 F* DUP F* SWAP DUP F* F+ SWAP DUP F* F+ FSQRT F# 2.953125 SWAP F/     ( a f )
  2DUP OVER @ F* SWAP C + !  OVER 4 + @ F* SWAP 10 + ! ;
: DOME!    #DOME FOR R@ 1- DUP 14 * DOME + SWAP DOME-POINT NEXT ;   DOME!
VARIABLE DOME-INDICES
: SKY-INIT ( -- ) \ the triangles; in the arena
  DOME-COLS DOME-ROWS * 18 * ROOM-FOR DUP DOME-INDICES !
  DOME-COLS DOME-ROWS * FOR R@ 1- DOME-COLS U/MOD DOME-COLS 1+ * +     ( to corner )
    DUP 2 PICK !  DUP 1+ 2 PICK 4 + !  DUP DOME-COLS + 1+ 2 PICK 8 + !
    DUP 1+ 2 PICK C + !  DUP DOME-COLS + 2 + 2 PICK 10 + !  DOME-COLS + 1+ OVER 14 + !  18 + NEXT DROP ;
VARIABLE SLID                            \ how far the layer has moved
: FAR-AWAY ( a axis -- f ) 4 * SWAP OVER + @ F# 128 F* SWAP EYE + @ F+ ;
: DOME-LAYER ( image speed -- )
  NOW @ F* DUP FLOOR S>F F- SLID !  USE  #DOME 20 * FRESH DUP MESH
  DOME #DOME FOR  SWAP >R                ( a ; to )
    DUP 0 FAR-AWAY OVER 1 FAR-AWAY 2 PICK 2 FAR-AWAY  3 PICK C + @ SLID @ F+  4 PICK 10 + @ SLID @ F+
    0 0 -1 R> VERTEX!  SWAP 14 + NEXT 2DROP
  DOME-INDICES @ DOME-COLS DOME-ROWS * 6 * BATCH ;

\ --- drawing them, a batch for each texture ---
: DRAW-CHAIN ( to texture -- to' ) \ to: room for indices
  OVER >R  DUP T.CHAIN @ ROT SWAP BEGIN  ( texture to surf ; its first index )
    SWAP OVER S.FIRST @ 2 PICK S.CORNERS @ ROT FAN
    SWAP S.CHAIN @ DUP 0= UNTIL DROP
  SWAP R> OVER T.COUNT @ BATCH  0 OVER T.CHAIN !  0 SWAP T.COUNT ! ;
: DRAW-SKY ( to texture -- to' )
  0 DEPTH 1 BACKS SHADED  SKY-BACK @ F# 0.0625 DOME-LAYER
  1 BLEND SKY-FRONT @ F# 0.125 DOME-LAYER
\ Its faces are drawn too, with no color, so that they hide what is behind them
  WORLD-MESH @ MESH PLAIN 0 TINT 1 DEPTH 0 BACKS DRAW-CHAIN  -1 TINT 0 BLEND ;
: DRAW-KIND ( to kind -- to' )
  #TEXTURES FOR TEXTURE-LIST R@ 1- /TEXTURE * +          ( to kind texture )
    DUP T.KIND @ 2 PICK = OVER T.CHAIN @ 0= 0= AND IF
      OVER 1 = IF SWAP >R DRAW-SKY R> ELSE
        OVER IF DUP WARPED SHADED ELSE LIGHTMAPPED THEN
        DUP IMAGE-NOW USE SWAP >R DRAW-CHAIN R> THEN
    ELSE DROP THEN NEXT DROP ;
: DRAW-FACES ( -- ) \ all that SHOW-FACE put into chains
  INDICES# @ DUP 0= IF DROP EXIT THEN
  4 * FRESH  WORLD-MESH @ MESH  ATLAS @ LIGHTS
  1 DRAW-KIND 0 DRAW-KIND 2 DRAW-KIND DROP  0 INDICES# ! ;
VARIABLE THINGS                          \ draws all but the level
: RENDER   ( -- ) \ a picture, without showing it
  VIEW! FRUSTUM!  EYE VIEWPOINT V>V  0 0 0 SHIFTED V!  0 OTHER-FRAME !
  FLICKER LIGHTS-NOW  1 PICTURE# +!  0 INDICES# !  MARK-WORLD
  0 CLEAR  VIEWED PLACE  1 DEPTH  0 BACKS  DRAW-FACES  THINGS @ ?DUP IF EXECUTE THEN ;
