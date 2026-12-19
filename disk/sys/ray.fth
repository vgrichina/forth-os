\ ray.fth: ray tracer, 640x480 true colour, with words to describe a scene.
\ See orbs.fth for an example. Numbers may be whole or like -1.5; y is up and
\ z goes away from the viewer. Write 0.2, as .2 is a word of the commander.
\   SCENE                     start an empty scene
\   x y z EYE   x y z TARGET   n ZOOM
\   x y z SUN   r g b SUNLIGHT      where the sun is, its colour
\   r g b ZENITH   r g b HORIZON    sky colours, 0 to 1
\   MATERIAL name             a new material, also selected; name selects it
\   PAINT                     go on with an unnamed copy of the material
\     r g b RGB   degrees RAINBOW   n GLOSS   n MIRROR   n METAL   n GLASS
\     (GLASS takes the refractive index, the others 0 to 1)
\   x y z radius SPHERE       x y z w h d BOX   x y z = middle of its bottom
\   y FLOOR   TILES           TILES makes every other tile this material
\   degrees radius POLAR ( -- x z )   for loops
\   RENDER                    draw it; a key stops or leaves
\ Needs QEMU's standard VGA, an FPU, and write.fth for P!
HEX
\ --- floats: 32 bits, in ordinary cells ---
CODE FINIT DBE3 ;
CODE S>F   53 DB0424 D91C24 5B ;
CODE F>S   53 D90424 DB1C24 5B ;            \ rounds to nearest
CODE F+    53 D9442404 D80424 5B D91C24 5B ;
CODE F-    53 D9442404 D82424 5B D91C24 5B ;
CODE F*    53 D9442404 D80C24 5B D91C24 5B ;
CODE F/    53 D9442404 D83424 5B D91C24 5B ;
CODE FSQRT 53 D90424 D9FA D91C24 5B ;
CODE FSIN  53 D90424 D9FE D91C24 5B ;
CODE FCOS  53 D90424 D9FF D91C24 5B ;
CODE FNEG  81F300000080 ;

\ --- vectors: addresses of 3 floats ---
\ DOT ( a b -- f )
CODE DOT
  58 D90407 D80C1F D9440704 D84C1F04 DEC1 D9440708 D84C1F08 DEC1
  53 D91C24 5B ;
\ V+* ( a b f dst -- ) dst = a + b*f
CODE V+*
  D90424 58 5A 58
  D90417 D8C9 D80407 D91C1F  D9441704 D8C9 D8440704 D95C1F04
  D9441708 D8C9 D8440708 D95C1F08 DDD8 5B ;
\ V*V ( a b dst -- ) each part by its own;  V! ( from to -- )
CODE V*V
  5A 58 D90407 D80C17 D91C1F  D9440704 D84C1704 D95C1F04
  D9440708 D84C1708 D95C1F08 5B ;
CODE V!  
  58 8B1407 89141F 8B540704 89541F04 8B540708 89541F08 5B ;
\ UNIT ( a -- ) makes the length 1
CODE UNIT
  D9041F D8C8 D9441F04 D8C8 DEC1 D9441F08 D8C8 DEC1 D9FA D9E8 DEF1
  D9041F D8C9 D91C1F D9441F04 D8C9 D95C1F04 D9441F08 D8C9 D95C1F08 DDD8 5B ;

\ --- nearest hit ---
\ Ray: 0 origin, 12 direction (length 1), 24 nearest distance, 28 object.
\ Objects are 64 bytes: 28 kind (0 sphere, 1 box, 2 floor), 32 material,
\ sphere: 0 centre, 12 radius squared; box: 0 low corner, 16 high corner.
\ Positive floats compare like integers. All three: ( objects count ray -- )
CODE BALLS
  5A 58 56 01FB 8D3407 83EC04
  85D2 0F8484000000
  D906 D823 D94604 D86304 D94608 D86308
  D9C0 D84B14 D9C2 D84B10 DEC1 D9C3 D84B0C DEC1
  D9CB D8C8 D9CA D8C8 DEC2 D8C8 DEC1 D8660C
  D9C1 D8C8 DEE1 D91424 F644240380 7533
  D9FA D9C1 D8E1 D91C24 8B0424 3D6F12833A 7D11
  D9C1 D8C1 D91C24 8B0424 3D6F12833A 7C0F
  3B4318 7D0A 894318 89F0 29F8 89431C
  DDD8 DDD8 83C640 4A E974FFFFFF
  83C404 5E 5B ;
CODE SLABS
  5A 58 56 51 01FB 8D3407
  85D2 0F8465000000
  B903000000 D94318 686F12833A D90424 58
  D906 D823 D8730C D94610 D823 D8730C
  DBF1 7302 D9C9 DBF3 DBC3 DDDB DBF1 DAC1 DDD9
  83C604 83C304 E2D7
  83EB0C DBF1 7317 50 D91424 58 3D6F12833A 7E0B
  894318 8D46F4 29F8 89431C
  DDD8 DDD8 83C634 4A E993FFFFFF
  59 5E 5B ;
CODE FILL  58 5A 51 57 8D3C17 89C1 89D8 F3AB 5F 59 5B ;  \ ( a cells n -- )
CODE PW@   89DA 66ED 0FB7D8 ;
DECIMAL

\ --- numbers with a point: caught where an unknown word would be an error ---
VARIABLE FN   VARIABLE FS   VARIABLE FD   VARIABLE FG   VARIABLE OLDERR
: >FLOAT  ( a u -- f flag )
  0 FN ! 0 FD ! 1 FS !  OVER C@ 45 = DUP FG ! IF STEP THEN
  BEGIN DUP WHILE
    OVER C@ DUP 46 = IF DROP 1 FD +! ELSE
      48 - DUP 10 U< 0= IF DROP 2DROP 0 0 EXIT THEN
      FN @ 10 * + FN !  FD @ IF FS @ 10 * FS ! THEN
    THEN STEP
  REPEAT 2DROP
  FN @ S>F FS @ S>F F/ FG @ IF FNEG THEN  FD @ 1 = ;
: POINTS  ( a u -- f )
  2DUP >FLOAT IF NIP NIP STATE @ IF [COMPILE] LITERAL THEN
  ELSE DROP OLDERR @ DUP 'ERR ! EXECUTE THEN ;
: FLOATS  'ERR @ ['] POINTS = 0= IF 'ERR @ OLDERR ! ['] POINTS 'ERR ! THEN ;
: -FLOATS 'ERR @ ['] POINTS = IF OLDERR @ 'ERR ! THEN ;
: >F      ( n | f -- f ) \ no useful float looks like a small integer
  DUP 2* 0= IF DROP 0 EXIT THEN  DUP ABS 1000000 < IF S>F THEN ;
: V3!     ( x y z a -- ) >R >F R@ 8 + ! >F R@ 4 + ! >F R> ! ;
FLOATS FINIT

\ --- the scene ---
: VECTOR  CREATE 0 , 0 , 0 , ;
VECTOR ZERO3   VECTOR EYE3   VECTOR TO3   VECTOR SUN3   VECTOR SUNC
VECTOR ZEN3    VECTOR HOR3   VARIABLE ZOOM1
128 CONSTANT MAXS   32 CONSTANT MAXB
CREATE SPHERES MAXS 64 * ALLOT   VARIABLE #S
CREATE BOXES   MAXB 64 * ALLOT   VARIABLE #B
CREATE GROUND  64 ALLOT          VARIABLE FLOOR?   VARIABLE FLOORY
VARIABLE MAT                     \ the selected material, 8 cells:
                                 \ 0 colour, 12 mirror, 16 gloss, 20 glass, 24 metal?
: MAT,    ( -- a ) HERE 32 ALLOT DUP 32 ERASE .8 OVER ! .8 OVER 4 + ! .8 OVER 8 + ! ;
: MATERIAL ( "name" -- )
  ALIGN MAT, DUP MAT !  HEADER COMPILE LIT , COMPILE MAT COMPILE ! COMPILE EXIT ;
: PAINT   ALIGN MAT @ MAT, DUP MAT ! 32 MOVE ;
: RGB     MAT @ V3! ;
: MIRROR  >F MAT @ 12 + ! ;
: GLOSS   >F MAT @ 16 + ! ;
: GLASS   >F MAT @ 20 + ! ;
: METAL   MIRROR 1 MAT @ 24 + ! ;
: RADIANS ( degrees -- f ) >F .01745329 F* ;
: POLAR   ( degrees radius -- x z )
  >F SWAP RADIANS 2DUP FCOS F* ROT ROT FSIN F* ;
: WAVE3   ( degrees -- 0..1 ) RADIANS FCOS .5 F* .5 F+ DUP F* ;
: RAINBOW ( degrees -- )
  >F DUP WAVE3 SWAP DUP 120. F- WAVE3 SWAP 240. F- WAVE3 RGB ;
: EYE     EYE3 V3! ;
: TARGET  TO3 V3! ;
: ZOOM    >F ZOOM1 ! ;
: SUN     SUN3 V3! SUN3 UNIT ;
: SUNLIGHT SUNC V3! ;
: ZENITH  ZEN3 V3! ;
: HORIZON HOR3 V3! ;
: SPHERE  ( x y z r -- )
  #S @ MAXS = IF S" TOO MANY SPHERES" ERROR THEN
  #S @ 64 * SPHERES + >R 1 #S +!
  >F DUP F* R@ 12 + !  R@ V3!  0 R@ 28 + !  MAT @ R> 32 + ! ;
: BOX     ( x y z w h d -- )
  #B @ MAXB = IF S" TOO MANY BOXES" ERROR THEN
  #B @ 64 * BOXES + >R 1 #B +!
  R@ 16 + V3!  R@ V3!                       \ place and size, for now
  R@ @     R@ 16 + @ .5 F* 2DUP F- R@ !      F+ R@ 16 + !
  R@ 4 + @ R@ 20 + @ F+ R@ 20 + !
  R@ 8 + @ R@ 24 + @ .5 F* 2DUP F- R@ 8 + !  F+ R@ 24 + !
  1 R@ 28 + !  MAT @ R> 32 + ! ;
: FLOOR   ( y -- )
  >F FLOORY ! 1 FLOOR? !  2 GROUND 28 + !
  MAT @ DUP GROUND 32 + ! GROUND 36 + ! ;
: TILES   MAT @ GROUND 36 + ! ;
: SCENE
  0 #S ! 0 #B ! 0 FLOOR? !  ALIGN MAT, MAT !
  0 2 -8 EYE  0 1 0 TARGET  1.5 ZOOM
  -3 4 -4 SUN  1.1 1. .9 SUNLIGHT  .1 .25 .7 ZENITH  .7 .8 .9 HORIZON  FLOATS ;

\ --- tracing: one 128 byte frame for each bounce ---
\ a frame starts with its ray, then point, normal and resulting colour
6 CONSTANT BOUNCES
CREATE FRAMES BOUNCES 2 + 128 * ALLOT
VARIABLE FR
: D.      FR @ 12 + ;   : P.  FR @ 32 + ;   : N.  FR @ 44 + ;
: C.      FR @ 56 + ;   : M.  FR @ 72 + ;   \ material
: COS.    FR @ 68 + ;   : IN. FR @ 76 + ;   : K.  FR @ 80 + ;
: KID.D   FR @ 140 + ;  : KID.C FR @ 184 + ;
VECTOR DZ                        \ zenith - horizon
VECTOR AMB   VECTOR LIT3   CREATE SHADOW 32 ALLOT
.001 CONSTANT NEAR   1000000000. CONSTANT FAR3
VARIABLE 'TRACE
: SEEK    ( ray -- )
  >R FAR3 R@ 24 + !  0 R@ 28 + !
  SPHERES #S @ R@ BALLS  BOXES #B @ R@ SLABS
  FLOOR? @ IF
    FLOORY @ R@ 4 + @ F- R@ 16 + @ F/
    DUP NEAR > OVER R@ 24 + @ < AND
    IF R@ 24 + ! GROUND R@ 28 + ! ELSE DROP THEN
  THEN R> DROP ;
: P32     ( f -- f^32 ) DUP F* DUP F* DUP F* DUP F* DUP F* ;
: SKY     \ a gradient and a glow around the sun
  HOR3 DZ D. 4 + @ DUP 0< IF DROP 0 THEN FSQRT C. V+*
  D. SUN3 DOT DUP 0 > IF
    P32 DUP P32 4. F* SWAP .3 F* F+ C. SUNC ROT C. V+*
  ELSE DROP THEN ;
: FACE    ( object -- ) \ normal of the side of a box nearest to P.
  ZERO3 N. V!  FAR3                         ( object best )
  3 FOR
    OVER R@ 1- 4 * + @      P. R@ 1- 4 * + @ F- 2147483647 AND 2DUP > IF
      NIP ZERO3 N. V! -1. N. R@ 1- 4 * + ! ELSE DROP THEN
    OVER R@ 1- 4 * + 16 + @ P. R@ 1- 4 * + @ F- 2147483647 AND 2DUP > IF
      NIP ZERO3 N. V! 1. N. R@ 1- 4 * + ! ELSE DROP THEN
  NEXT 2DROP ;
: SURFACE \ point, normal facing the ray, material
  FR @ D. FR @ 24 + @ P. V+*
  FR @ 28 + @  DUP 32 + @ M. !
  DUP 28 + @
  DUP 0= IF OVER P. SWAP -1. N. V+* N. UNIT THEN
  DUP 1 = IF OVER FACE THEN
      2 = IF
    0 N. ! 1. N. 4 + ! 0 N. 8 + !
    P. @ F>S P. 8 + @ F>S + 1 AND IF DUP 36 + @ M. ! THEN
  THEN DROP
  D. N. DOT DUP 0< 0= DUP IN. ! IF ZERO3 N. -1. N. V+* ELSE FNEG THEN COS. ! ;
: SHINE   ( -- f ) \ sunlight arriving here
  N. SUN3 DOT DUP 0 > 0= IF DROP 0 EXIT THEN
  P. SHADOW V!  SUN3 SHADOW 12 + V!  SHADOW SEEK
  SHADOW 28 + @ ?DUP IF 32 + @ 20 + @ IF .6 F* ELSE DROP 0 THEN THEN ;
: SHOOT   \ trace KID.D from here; the answer is in KID.C
  P. FR @ 128 + V!  128 FR +!  'TRACE @ EXECUTE  -128 FR +! ;
: DEEP?   ( -- f ) FR @ FRAMES BOUNCES 128 * + < 0= ;
: BOUNCE  D. N. COS. @ 2. F* KID.D V+* ;
: FRESNEL ( r0 -- f ) \ more reflection at a flat angle
  1. COS. @ F- DUP 0< IF DROP 0 THEN DUP DUP F* DUP F* F*  OVER 1. SWAP F- F* F+ ;
: SPARKLE ( strength -- ) \ the sun's highlight; wants BOUNCE done
  KID.D SUN3 DOT DUP 0 > IF
    P32 DUP F* F* 2. F* C. SUNC ROT C. V+*
  ELSE 2DROP THEN ;
: SOLID
  SHINE                                     ( sunlight )
  ZERO3 AMB N. 4 + @ .35 F* .65 F+ LIT3 V+*
  LIT3 SUNC ROT DUP >R LIT3 V+*  M. @ LIT3 C. V*V  BOUNCE
  M. @ 12 + @  M. @ 16 + @ .25 F* F+        ( base reflection )
  DUP IF FRESNEL THEN K. !
  DEEP? 0= K. @ .02 > AND IF
    SHOOT  M. @ 24 + @ IF KID.C M. @ KID.C V*V THEN
    ZERO3 C. 1. K. @ F- C. V+*  C. KID.C K. @ C. V+*  BOUNCE
  THEN
  R> IF M. @ 16 + @ SPARKLE THEN ;
VARIABLE ETA
: CLEAR3  \ glass: what is behind it, bent, and a reflection
  ZERO3 C. V!  DEEP? IF HOR3 C. V! EXIT THEN
  M. @ 20 + @ IN. @ 0= IF 1. SWAP F/ THEN ETA !
  1. 1. COS. @ DUP F* F- ETA @ DUP F* F* F-
  DUP 0< IF DROP BOUNCE SHOOT KID.C C. V! EXIT THEN   \ total reflection
  FSQRT ETA @ COS. @ F* SWAP F- >R
  ZERO3 D. ETA @ KID.D V+*  KID.D N. R> KID.D V+*  SHOOT
  IN. @ IF KID.C C. V! EXIT THEN
  .04 FRESNEL K. !
  KID.C M. @ KID.C V*V  C. KID.C 1. K. @ F- C. V+*
  BOUNCE SHOOT  C. KID.C K. @ C. V+*
  BOUNCE .8 SPARKLE ;
: HAZE    \ far things fade into the horizon
  FR @ 24 + @ DUP F* DUP 1600. F+ F/ >R
  ZERO3 C. 1. R@ F- C. V+*  C. HOR3 R> C. V+* ;
: TRACE   \ the colour seen along D. into C.
  FR @ SEEK  FR @ 28 + @ 0= IF SKY EXIT THEN
  SURFACE  M. @ 20 + @ IF CLEAR3 ELSE SOLID THEN
  FR @ 28 + @ 28 + @ 2 = IF HAZE THEN ;
' TRACE 'TRACE !

\ --- camera ---
VECTOR AHEAD   VECTOR ASIDE   VECTOR ABOVE
: AIM
  TO3 EYE3 -1. AHEAD V+*  AHEAD UNIT
  AHEAD 8 + @ ASIDE !  0 ASIDE 4 + !  AHEAD @ FNEG ASIDE 8 + !  ASIDE UNIT
  AHEAD 4 + @ ASIDE 8 + @ F* ABOVE !
  AHEAD 8 + @ ASIDE @ F* AHEAD @ ASIDE 8 + @ F* F- ABOVE 4 + !
  AHEAD 4 + @ ASIDE @ F* FNEG ABOVE 8 + !
  ZERO3 AHEAD ZOOM1 @ AHEAD V+*
  ZEN3 HOR3 -1. DZ V+*  HOR3 ZEN3 1. AMB V+*  ZERO3 AMB .4 AMB V+* ;
: LEVEL   ( a -- 0..255 ) @ DUP 0< IF DROP 0 THEN FSQRT 255. F* F>S 255 MIN ;
: COLOUR  ( fx fy -- rgb ) \ what a point of the screen shows
  FRAMES FR !  EYE3 FR @ V!
  240. SWAP F- 240. F/ >R  320. F- 240. F/ >R
  AHEAD ASIDE R> D. V+*  D. ABOVE R> D. V+*  D. UNIT
  TRACE C. LEVEL 16 LSHIFT C. 4 + LEVEL 8 LSHIFT OR C. 8 + LEVEL OR ;

\ --- display: QEMU's 32 bit mode, placed clear of the text screen's font ---
CREATE REGS 64 ALLOT
VARIABLE PIXELS                  \ 0 until the card is found
: VBE!    ( n reg -- ) 462 PW! 463 PW! ;
: FIND-VGA
  32 FOR
    R@ 1- 11 LSHIFT -2147483648 OR DUP 3320 P! 3324 P@ 286331444 = IF
      16 + 3320 P! 3324 P@ -16 AND PHYS 327680 + PIXELS !
    ELSE DROP THEN
  NEXT
  PIXELS @ 0= IF S" NEEDS THE QEMU STANDARD VGA" ERROR THEN ;
VARIABLE PORT   VARIABLE KEPT
: KEEP-REGS ( n port a -- ) \ index port, with the data port after it
  KEPT ! PORT !  FOR
    R@ 1- PORT @ PC!  PORT @ 1+ PC@ KEPT @ R@ + 1- C!
  NEXT ;
: PUT-REGS ( n port a -- )
  KEPT ! PORT !  DUP FOR
    DUP R@ - DUP PORT @ PC!  KEPT @ + C@ PORT @ 1+ PC!
  NEXT DROP ;
: GRAPHICS
  FIND-VGA
  5 964 REGS KEEP-REGS  9 974 REGS 8 + KEEP-REGS  25 980 REGS 20 + KEEP-REGS
  0 4 VBE!  640 1 VBE!  480 2 VBE!  32 3 VBE!
  193 4 VBE!  0 8 VBE!  128 9 VBE!          \ on, linear, memory kept
  PIXELS @ 307200 1052688 FILL ;
: TEXT
  0 4 VBE!  17 980 PC! REGS 37 + C@ 127 AND 981 PC!
  5 964 REGS PUT-REGS  9 974 REGS 8 + PUT-REGS  25 980 REGS 20 + PUT-REGS ;
: PIXEL   ( x y -- a ) 640 * + 4 * PIXELS @ + ;

\ --- drawing: coarse squares, then finer, then smooth the edges ---
VARIABLE PX   VARIABLE PY   VARIABLE SQ   VARIABLE STOP?
: SQUARE  ( rgb -- )
  SQ @ FOR PX @ PY @ R@ 1- + PIXEL OVER SQ @ SWAP FILL NEXT DROP ;
: KNOWN?  ( -- f ) \ drawn by the pass before
  PX @ PY @ OR  SQ @ 2* 1- AND 0=  SQ @ 16 < AND ;
: PASS    ( square -- )
  SQ !  0 PY !
  BEGIN PY @ 480 < STOP? @ 0= AND WHILE
    0 PX !
    BEGIN PX @ 640 < WHILE
      KNOWN? 0= IF PX @ S>F PY @ S>F COLOUR SQUARE THEN  SQ @ PX +!
    REPEAT
    SQ @ PY +!  INKEY STOP? !
  REPEAT ;
: DIFFER? ( rgb rgb -- f )
  0 3 FOR
    >R 2DUP 255 AND SWAP 255 AND - ABS R> +
    ROT 8 RSHIFT ROT 8 RSHIFT ROT
  NEXT NIP NIP 40 > ;
VARIABLE RB   VARIABLE GG        \ sums of red and blue, of green
: SAMPLE  ( dx dy -- )
  PY @ S>F F+ SWAP PX @ S>F F+ SWAP COLOUR
  DUP 16711935 AND RB +!  65280 AND GG +! ;
: SMOOTH  \ 4 rays for a pixel unlike its neighbours
  0 PY !
  BEGIN PY @ 479 < STOP? @ 0= AND WHILE
    0 PX !
    BEGIN PX @ 639 < WHILE
      PX @ PY @ PIXEL DUP @  OVER 4 + @ OVER DIFFER?
      SWAP >R OVER 2560 + @ R> DIFFER? OR IF
        0 RB ! 0 GG !
        -.25 -.25 SAMPLE  .25 -.25 SAMPLE  -.25 .25 SAMPLE  .25 .25 SAMPLE
        RB @ 2 RSHIFT 16711935 AND GG @ 2 RSHIFT 65280 AND OR SWAP !
      ELSE DROP THEN
      1 PX +!
    REPEAT
    1 PY +!  INKEY STOP? !
  REPEAT ;
: PAINTING 16 PASS 8 PASS 4 PASS 2 PASS 1 PASS SMOOTH ;
: PICTURE PAINTING STOP? @ 0= IF BEGIN INKEY UNTIL THEN ;
: RENDER
  -FLOATS FINIT AIM 0 STOP? !
  GRAPHICS ['] PICTURE CATCH TEXT THROW ;
-FLOATS
