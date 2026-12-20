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
\ Needs QEMU's standard VGA and an FPU. The machine code is in raycode.fth
INCLUDE /sys/vga.fth
\ Floats have 32 bits, in ordinary cells; vectors are addresses of 3 floats
INCLUDE /sys/raycode.fth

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

\ --- display ---
: GRAPHICS 32 MODE640  LFB @ 307200 1052688 FILLC ;
: PIXEL   ( x y -- a ) 640 * + 4 * LFB @ + ;

\ --- drawing: coarse squares, then finer, then smooth the edges ---
VARIABLE PX   VARIABLE PY   VARIABLE SQ   VARIABLE STOP?
: LOOK-KEY ( -- ) STOP? @ 0= IF INKEY STOP? ! THEN ;
: GLIMPSE ( -- ) PX @ 63 AND 0= IF LOOK-KEY THEN ; \ often, as a row takes long and a tap does not
: SQUARE  ( rgb -- )
  SQ @ FOR PX @ PY @ R@ 1- + PIXEL OVER SQ @ SWAP FILLC NEXT DROP ;
: KNOWN?  ( -- f ) \ drawn by the pass before
  PX @ PY @ OR  SQ @ 2* 1- AND 0=  SQ @ 16 < AND ;
: PASS    ( square -- )
  SQ !  0 PY !
  BEGIN PY @ 480 < STOP? @ 0= AND WHILE
    0 PX !
    BEGIN PX @ 640 < STOP? @ 0= AND WHILE
      GLIMPSE  KNOWN? 0= IF PX @ S>F PY @ S>F COLOUR SQUARE THEN  SQ @ PX +!
    REPEAT
    SQ @ PY +!  LOOK-KEY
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
    BEGIN PX @ 639 < STOP? @ 0= AND WHILE  GLIMPSE
      PX @ PY @ PIXEL DUP @  OVER 4 + @ OVER DIFFER?
      SWAP >R OVER 2560 + @ R> DIFFER? OR IF
        0 RB ! 0 GG !
        -.25 -.25 SAMPLE  .25 -.25 SAMPLE  -.25 .25 SAMPLE  .25 .25 SAMPLE
        RB @ 2 RSHIFT 16711935 AND GG @ 2 RSHIFT 65280 AND OR SWAP !
      ELSE DROP THEN
      1 PX +!
    REPEAT
    1 PY +!  LOOK-KEY
  REPEAT ;
: PAINTING 16 PASS 8 PASS 4 PASS 2 PASS 1 PASS SMOOTH ;
: PICTURE GRAPHICS PAINTING STOP? @ 0= IF BEGIN INKEY UNTIL THEN ;
: RENDER
  -FLOATS FINIT AIM 0 STOP? !
  NEED-VGA ['] PICTURE SCREENED ;
-FLOATS
