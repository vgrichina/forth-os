\ glslcpu.fth: runs the shaders of glsl.fth on the CPU, with a small rasterizer, to test them without a GPU. Not for users.
\   CPU-PROGRAM ( p -- c )              makes it ready
\   CPU-DRAW ( mode first n c -- )      4 triangles, 5 a strip, 6 a fan, into TARGET: WIDE x HIGH RGBA, the lowest line first
\ ATTR. and UNIT. say where attributes and textures are.
\ For more than a test, CLIPPED on: VIEW x y w h, BOX x0 y0 x1 y1 (x1 y1 not), PITCH pixels a line, ZFUNC as WebGL's - 200,
\ ZWRITE, COLMASK bits r g b a. Off: all of the target, depth LESS and written, all colors.
HEX  NATIVE-ON
VARIABLE TARGET   VARIABLE DEPTHS   VARIABLE WIDE   VARIABLE HIGH   VARIABLE DEPTH?
VARIABLE CLIPPED   10 BUFFER VIEW   10 BUFFER BOX   VARIABLE PITCH   VARIABLE ZFUNC   VARIABLE ZWRITE   VARIABLE COLMASK
: 4!       ( x y w h a -- ) >R R@ C + ! R@ 8 + ! R@ 4 + ! R> ! ;
: 4@       ( a -- x y w h ) DUP >R @ R@ 4 + @ R@ 8 + @ R> C + @ ;
: UNCLIPPED ( -- ) CLIPPED @ IF EXIT THEN  0 0 WIDE @ HIGH @ BOX 4!  BOX 4@ VIEW 4!  WIDE @ PITCH !  1 ZFUNC !  -1 ZWRITE !  F COLMASK ! ;
100 BUFFER ATTRS   : ATTR. ( n -- a ) 4 LSHIFT ATTRS + ;     \ address of floats, bytes to the next vertex, how many floats
200 BUFFER UNITS   : UNIT. ( n -- a ) 5 LSHIFT UNITS + ;     \ address of RGBA, width, height, linear?, wrap s, wrap t
\ --- one shader: 0 code 4 registers 8 what kills a pixel or -1  C the shader  10 inputs 450 results: which register ---
VARIABLE MAPPED   VARIABLE X>        \ the program's numbers of our uniforms; the next free register
: REG      ( value -- r ) DUP 1 RSHIFT 1+ 4 LSHIFT SWAP 1F LSHIFT OR ;
: REGS     ( n -- r ) X> @ SWAP 4 LSHIFT X> +! ;
: MAP.     ( value -- a ) 2* TOKENS + ;
: OP,      ( op to a b c back -- ) >R >R >R >R SWAP KEEP, KEEP, R> KEEP, R> KEEP, R> KEEP, R> KEEP, ;
: MOVE,    ( from to -- ) 1A SWAP ROT 0 0 0 OP, ;
: PACKED.  ( value s -- a ) 8 + @ SWAP 1 RSHIFT 14 * + ;
VARIABLE NOW   VARIABLE NOW-S
: LOOP-END, ( until -- )             \ all the PHIs get their next values at once
  10 + @ DUP >R  0 BEGIN 1+ 2DUP 2* + NOW-S @ PACKED. @ #PHI = 0= UNTIL 1-     ( loop phis )
  DUP REGS SWAP  0 BEGIN 2DUP > WHILE                                  ( loop temps n i )
    3 PICK OVER 1+ 2* + NOW-S @ PACKED. 8 + @ REG  3 PICK 2 PICK 4 LSHIFT + MOVE,  1+ REPEAT DROP
  0 BEGIN 2DUP > WHILE  2 PICK OVER 4 LSHIFT +  4 PICK 2 PICK 1+ 2* + REG MOVE,  1+ REPEAT 2DROP 2DROP
  R> ;
: INSTRUCTION, ( cs value a -- cs value a )
  DUP @  DUP 40 < IF OVER >R  2 PICK REG  R@ 4 + @ REG  R@ 8 + @ REG  R> C + @ REG  0 OP, EXIT THEN
  DUP #IN = IF DROP OVER REG  OVER 10 + @ 2 LSHIFT 4 PICK 10 + + !  EXIT THEN
  DUP #RESULT = IF DROP DUP 4 + @ REG  OVER 10 + @ 2 LSHIFT 4 PICK 450 + + !  EXIT THEN
  DUP #KILL = IF DROP DUP 4 + @ REG  3 PICK 8 + !  EXIT THEN
  DUP #TEX = IF DROP >R  4 REGS DUP 2 PICK MAP. !  1 SWAP R@ 4 + @ REG  R@ 8 + @ REG  R@ C + @ REG  R@ 10 + @ OP,  R> EXIT THEN
  DUP #PART = IF DROP DUP 4 + @ MAP. @  OVER 10 + @ 4 LSHIFT +  2 PICK REG MOVE,  EXIT THEN
  DUP #UNI-AT = IF DROP >R  2 OVER REG  R@ 4 + @ REG 0 0 R@ 10 + @ OP,  R> EXIT THEN
  DUP #LAST = IF DROP DUP 4 + @ REG 2 PICK REG MOVE,  EXIT THEN
  DUP #LOOP = IF DROP OVER REG 22 SWAP 0 0 0 0 OP,  KEPT> @ 2 PICK MAP. !  EXIT THEN
  DUP #PHI = IF DROP DUP 4 + @ REG 2 PICK REG MOVE,  KEPT> @ OVER 10 + @ MAP. !  EXIT THEN
  DUP #UNTIL = IF DROP DUP LOOP-END, >R  23 R@ REG  2 PICK 4 + @ REG  0 0  KEPT> @ 18 + R> MAP. @ - OP,  EXIT THEN  DROP ;
: CPU-SHADER ( s -- cs )
  KEPT> @ >R  DUP NOW-S !  164 ZEROS, DROP  -1 R@ 8 + !  DUP R@ C + !  KEPT> @ R@ !  DUP 4 + @ 1+ 4 LSHIFT X> !
  0 BEGIN OVER 4 + @ OVER > WHILE  R@ OVER 2* DUP NOW-S @ PACKED. INSTRUCTION, 2DROP DROP  1+ REPEAT 2DROP
  0 0 0 0 0 0 OP,  KEPT> @ F + -10 AND KEPT> !  KEPT> @ R@ 4 + !  X> @ 2 RSHIFT ZEROS, DROP  R> ;
: READY    ( p map cs -- )           \ constants and uniforms to their registers
  DUP 4 + @ -1 SWAP SPLAT  C OVER + @ 4 + @ 0 BEGIN 2DUP > WHILE       ( p map cs n i )
    DUP 2* DUP REG 4 PICK 4 + @ +  SWAP 4 PICK C + @ PACKED.           ( p map cs n i register node )
    DUP @ #CONST = IF 10 + @ SWAP SPLAT ELSE
    DUP @ #UNI = IF 10 + @ 2 LSHIFT 5 PICK + @ 6 PICK UNIFORM-AT @ SWAP SPLAT ELSE 2DROP THEN THEN  1+ REPEAT 2DROP DROP 2DROP ;

\ --- textures ---
: FFLOOR   ( f -- n ) DUP F>N SWAP OVER N>F F< + ;
: FABS     ( f -- f ) 7FFFFFFF AND ;
: -F       ( f -- f ) 80000000 XOR ;
VARIABLE TU   VARIABLE FACE   10 BUFFER MIXED   VARIABLE TX   VARIABLE TY   VARIABLE FX   VARIABLE FY
: MOD'     ( i n -- i ) SWAP OVER MOD DUP 0< IF + ELSE NIP THEN ;
: WRAP     ( i n mode -- i )         \ 0 repeat 1 clamp 2 mirror
  DUP 1 = IF DROP 1- MIN 0 MAX EXIT THEN  0= IF MOD' EXIT THEN
  SWAP OVER 2* MOD'  2DUP > IF NIP ELSE SWAP 2* 1- SWAP - THEN ;
: TEXEL+   ( x y weight -- )
  ROT TU @ 4 + @ TU @ 10 + @ WRAP  ROT TU @ 8 + @ TU @ 14 + @ WRAP  FACE @ TU @ 8 + @ * +  TU @ 4 + @ * + 2 LSHIFT TU @ @ +   ( weight a )
  0 BEGIN 2DUP + C@ N>F 3B808081 F* 3 PICK F* OVER 2 LSHIFT MIXED + DUP @ ROT F+ SWAP !  1+ DUP 4 = UNTIL 2DROP DROP ;
: SAMPLE   ( s t -- )                \ to MIXED
  MIXED 10 ERASE  TU @ 8 + @ N>F F*  SWAP TU @ 4 + @ N>F F*            ( v u )
  TU @ C + @ 0= IF FFLOOR SWAP FFLOOR 1.0 TEXEL+ EXIT THEN
  0.5 F- DUP FFLOOR DUP TX ! N>F F- FX !  0.5 F- DUP FFLOOR DUP TY ! N>F F- FY !
  TX @ TY @ 1.0 FX @ F- 1.0 FY @ F- F* TEXEL+     TX @ 1+ TY @ FX @ 1.0 FY @ F- F* TEXEL+
  TX @ TY @ 1+ 1.0 FX @ F- FY @ F* TEXEL+         TX @ 1+ TY @ 1+ FX @ FY @ F* TEXEL+ ;
VARIABLE CX   VARIABLE CY   VARIABLE CZ
: INTO     ( sc tc ma -- s t ) DUP >R F/ 1.0 F+ 0.5 F*  SWAP R> F/ 1.0 F+ 0.5 F* SWAP ;
: CUBE     ( x y z -- s t )          \ and the FACE
  CZ ! CY ! CX !
  CX @ FABS CY @ FABS F< 0= CX @ FABS CZ @ FABS F< 0= AND IF
    CX @ 0< IF 1 FACE ! CZ @ ELSE 0 FACE ! CZ @ -F THEN CY @ -F CX @ FABS INTO EXIT THEN
  CY @ FABS CZ @ FABS F< 0= IF
    CX @ CY @ 0< IF 3 FACE ! CZ @ -F ELSE 2 FACE ! CZ @ THEN CY @ FABS INTO EXIT THEN
  CZ @ 0< IF 5 FACE ! CX @ -F ELSE 4 FACE ! CX @ THEN CY @ -F CZ @ FABS INTO ;

\ --- running ---
VARIABLE CS   VARIABLE CI   VARIABLE CP   VARIABLE LANE#
: LANE.    ( r -- a ) 7FFFFFFF AND CS @ 4 + @ + LANE# @ 2 LSHIFT + ;
: LANE     ( r -- f ) DUP LANE. @ SWAP 0< IF -F THEN ;
: MAPPED@  ( n -- f ) 2 LSHIFT MAPPED @ + @ CP @ UNIFORM-AT @ ;
: ARG'     ( i -- f ) 2 LSHIFT CI @ + 8 + @ LANE ;
: TEXTURED ( -- )
  CI @ 14 + @ DUP FFFF AND MAPPED@ F>N 0 MAX F MIN UNIT. TU !  0 FACE !  100000 AND  TU @ @ 0= IF DROP MIXED 10 ERASE 1.0 MIXED C + ! ELSE
    IF 0 ARG' 1 ARG' 2 ARG' CUBE ELSE 0 ARG' 1 ARG' THEN SAMPLE THEN
  4 FOR MIXED 4 R@ - 2 LSHIFT + @  CI @ 4 + @ 4 R@ - 4 LSHIFT + LANE. ! NEXT ;
: AT-INDEX ( -- ) CI @ 14 + @ DUP FFF AND SWAP C RSHIFT 1F AND +  0 ARG' F>N + MAPPED@  CI @ 4 + @ LANE. ! ;
: SHADE    ( cs -- )
  CS !  CS @ @ BEGIN CS @ 4 + @ RUN DUP @ WHILE
    DUP CI !  4 FOR 4 R@ - LANE# !  CI @ @ 1 = IF TEXTURED ELSE AT-INDEX THEN NEXT  18 + REPEAT DROP ;

\ --- triangles, without clipping: inside is where the three weights, linear in x and y of the screen, are not below 0
\ (Olano, Greer: Triangle scan conversion using 2D homogeneous coordinates, 1997) ---
VARIABLE VCS   VARIABLE FCS
24 BUFFER EDGES                      \ for each vertex: weight = a x + b y + c
C BUFFER VERTEX#
800 BUFFER PLANES   VARIABLE PLANES> \ of varyings: register, a b c
: VOUT     ( n i -- f ) LANE# !  VCS @ CS !  2 LSHIFT VCS @ 450 + + @ LANE ;
: THIRD    ( i -- i ) DUP 2 > IF 3 - THEN ;
: CROSS    ( i -- )                  \ of the two others
  DUP C * EDGES + >R  DUP 1+ THIRD SWAP 2 + THIRD                      ( j k )
  2DUP 1 SWAP VOUT SWAP 3 SWAP VOUT F*  2 PICK 2 PICK 3 SWAP VOUT SWAP 1 SWAP VOUT F* SWAP F- R@ !
  2DUP 3 SWAP VOUT SWAP 0 SWAP VOUT F*  2 PICK 2 PICK 0 SWAP VOUT SWAP 3 SWAP VOUT F* SWAP F- R@ 4 + !
  2DUP 0 SWAP VOUT SWAP 1 SWAP VOUT F*  2 PICK 2 PICK 1 SWAP VOUT SWAP 0 SWAP VOUT F* SWAP F- R> 8 + !  2DROP ;
VARIABLE DET
: PLANE    ( n k -- f )              \ coefficient k of the plane of result n
  2 LSHIFT EDGES + >R  0 3 FOR ( n sum ) OVER 3 R@ - VOUT  R> R@ SWAP >R  3 R@ - C * + @ F* F+ NEXT NIP R> DROP ;
VARIABLE PX   VARIABLE PY   VARIABLE SX   VARIABLE SY   10 BUFFER SPAN      \ where a triangle may be: x0 y0 x1 y1
: NDC      ( p v0 size -- f ) >R - N>F 0.5 F+ R> N>F F/ 40000000 F* 1.0 F- ;
: ALONG    ( a -- f ) DUP @ SX @ F* OVER 4 + @ SY @ F* F+ SWAP 8 + @ F+ ;
10 BUFFER INSIDE4   10 BUFFER Z4
40 BUFFER WEIGHTS                    \ planes of 1/w and z/w
: LANE-XY  ( i -- )
  DUP LANE# !  DUP 1 AND PX @ + SWAP 1 RSHIFT PY @ +                   ( x y )
  VIEW 4 + @ VIEW C + @ NDC SWAP  VIEW @ VIEW 8 + @ NDC SX ! SY ! ;
: FRAG!    ( f d -- ) 2 LSHIFT FCS @ 10 + + @ ?DUP IF LANE. ! ELSE DROP THEN ;
: PIXEL-IN ( i -- )
  DUP LANE-XY  EDGES ALONG 0< EDGES C + ALONG 0< OR EDGES 18 + ALONG 0< OR 0=
  WEIGHTS ALONG 0 OVER F< ROT AND  WEIGHTS 10 + ALONG DUP FABS 1.0 SWAP F< 0= ROT AND       ( i 1/w z f )
  SWAP 1.0 F+ 0.5 F* SWAP
  LANE# @ 1 AND PX @ + BOX @ BOX 8 + @ WITHIN AND  LANE# @ 1 RSHIFT PY @ + BOX 4 + @ BOX C + @ WITHIN AND
  3 PICK 2 LSHIFT INSIDE4 + !  DUP 3 PICK 2 LSHIFT Z4 + !              ( i 1/w z )
  FCS @ CS !  102 FRAG!  DUP 103 FRAG!
  LANE# @ 1 AND PX @ + N>F 0.5 F+ 100 FRAG!  LANE# @ 1 RSHIFT PY @ + N>F 0.5 F+ 101 FRAG!  DET @ 0< 1+ 104 FRAG!
  1.0 SWAP F/  PLANES BEGIN DUP PLANES> @ < WHILE  2DUP 4 + ALONG F*  OVER @ LANE. !  10 + REPEAT 2DROP DROP ;
: BYTE     ( f -- n ) DUP 0< IF DROP 0 THEN 437F0000 F* 0.5 F+ F>N FF MIN 0 MAX ;
: PASS?    ( new old -- f ) 2DUP < IF 2DROP 1 ELSE = IF 2 ELSE 4 THEN THEN ZFUNC @ AND ;   \ floats of 0 to 1 compare as whole numbers
: PIXEL-OUT ( i -- )
  DUP LANE# !  DUP 2 LSHIFT INSIDE4 + @ 0= IF DROP EXIT THEN
  FCS @ 8 + @ DUP -1 = IF DROP ELSE LANE IF DROP EXIT THEN THEN
  DUP 1 RSHIFT PY @ + PITCH @ * OVER 1 AND PX @ + + 2 LSHIFT           ( i offset )
  DEPTH? @ IF OVER 2 LSHIFT Z4 + @ OVER DEPTHS @ + 2DUP @ PASS? 0= IF 2DROP 2DROP EXIT THEN ZWRITE @ IF ! ELSE 2DROP THEN THEN
  NIP TARGET @ +  4 FOR 4 R@ - DUP 2 LSHIFT FCS @ 450 + + @ LANE BYTE  1 ROT LSHIFT COLMASK @ AND IF OVER C! ELSE DROP THEN 1+ NEXT DROP ;
: QUAD     ( -- )
  4 FOR 4 R@ - PIXEL-IN NEXT  INSIDE4 DUP @ OVER 4 + @ OR OVER 8 + @ OR SWAP C + @ OR IF
    FCS @ SHADE  4 FOR 4 R@ - PIXEL-OUT NEXT THEN ;
: FETCH    ( -- )                    \ attributes of the three vertices
  VCS @ CS !  4 FOR 4 R@ - DUP LANE# !  2 MIN 2 LSHIFT VERTEX# + @     ( vertex )
    40 FOR 40 R@ - 2 LSHIFT DUP VCS @ 10 + + @ ?DUP IF                 ( vertex offset r )
      SWAP DUP 4 RSHIFT ATTR.  SWAP 2 RSHIFT 3 AND                     ( vertex r attr k )
      2DUP SWAP 8 + @ < 2 PICK @ 0= 0= AND IF 2 LSHIFT OVER @ + SWAP 4 + @ 3 PICK * + @ ELSE NIP 3 = IF 1.0 ELSE 0 THEN THEN SWAP LANE. !
    ELSE DROP THEN NEXT DROP NEXT ;
: ON-SCREEN ( a i -- n )            \ pixel of vertex i on axis a, x or y
  2DUP VOUT SWAP 3 SWAP VOUT F/ 1.0 F+  SWAP 2 LSHIFT VIEW + DUP 8 + @ N>F ROT F* 0.5 F* F>N SWAP @ + ;
: SPAN!    ( -- )                    \ the box; less where all three are in front
  BOX 4@ SPAN 4!  -1 3 FOR 3 R@ 1- VOUT 0 SWAP F< AND NEXT 0= IF EXIT THEN
  2 FOR R@ 1-  DUP 0 ON-SCREEN OVER 1 ON-SCREEN 2DUP MIN >R MAX OVER 2 ON-SCREEN SWAP OVER MAX SWAP R> MIN       ( a hi lo )
    1- 2 PICK 2 LSHIFT SPAN + DUP >R @ MAX R> !  2 + SWAP 2 LSHIFT SPAN 8 + + DUP >R @ MIN R> ! NEXT ;
: TRIANGLE ( a b c -- )
  VERTEX# 8 + ! VERTEX# 4 + ! VERTEX# !  FETCH  VCS @ SHADE  0 CROSS 1 CROSS 2 CROSS
  0 3 FOR 0 3 R@ - VOUT  EDGES 3 R@ - C * + @ F* F+ NEXT DUP DET ! FABS 1E3CE508 F< IF EXIT THEN
  9 FOR EDGES R@ 1- 2 LSHIFT + DUP @ DET @ F/ SWAP ! NEXT
  3 FOR EDGES 3 R@ - 2 LSHIFT + DUP @ OVER C + @ F+ SWAP 18 + @ F+  WEIGHTS 3 R@ - 2 LSHIFT + !
    2 3 R@ - PLANE WEIGHTS 10 + 3 R@ - 2 LSHIFT + ! NEXT
  PLANES PLANES> !  40 FOR 40 R@ - 2 LSHIFT DUP FCS @ 10 + + @ ?DUP IF ( offset r )
      PLANES> @ !  CP @ 20 + @ + @ 8 +  3 FOR DUP 3 R@ - PLANE  PLANES> @ 4 3 R@ - 2 LSHIFT + + ! NEXT DROP  10 PLANES> +!
    ELSE DROP THEN NEXT
  SPAN!  SPAN 4 + @ -2 AND PY ! BEGIN PY @ SPAN C + @ < WHILE  SPAN @ -2 AND PX ! BEGIN PX @ SPAN 8 + @ < WHILE
    CP @ 28 + @ MAPPED ! QUAD  2 PX +! REPEAT 2 PY +! REPEAT ;
\ A program made ready, in its last cells: 24 vertex shader 28 the map of the fragment shader's uniforms 2C fragment shader
: CPU-PROGRAM ( p -- c )
  DUP @ CPU-SHADER OVER 24 + !  DUP 4 + @ CPU-SHADER OVER 2C + !  DUP 1C + @ OVER 28 + ! ;
: CPU-DRAW ( mode first n c -- )
  UNCLIPPED  DUP CP !  DUP 24 + @ VCS !  2C + @ FCS !
  CP @ CP @ 18 + @ VCS @ READY  CP @ CP @ 1C + @ FCS @ READY           ( mode first n )
  2 PICK 4 = IF 3 / FOR CP @ 18 + @ MAPPED !  DUP DUP 1+ DUP 1+ TRIANGLE 3 + NEXT 2DROP EXIT THEN
  2 - 0 MAX 0 BEGIN 2DUP > WHILE                                       ( mode first n i )
    CP @ 18 + @ MAPPED !  3 PICK 6 = IF 2 PICK DUP 2 PICK + 1+ DUP 1+ ELSE 2 PICK OVER + OVER 1 AND IF DUP 1+ SWAP DUP 2 + ELSE DUP 1+ DUP 1+ THEN THEN
    TRIANGLE 1+ REPEAT 2DROP 2DROP ;
NATIVE-OFF
