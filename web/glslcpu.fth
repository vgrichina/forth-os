\ glslcpu.fth: runs the shaders of glsl.fth on the CPU, with a small rasterizer, to test them without a GPU. Not for users.
\   CPU-PROGRAM ( p -- c )              makes it ready
\   CPU-DRAW ( mode first n c -- )      mode as WebGL's: 0 points .. 6 a fan, into TARGET: WIDE x HIGH RGBA, the lowest line first
\ ATTR. and UNIT. say where attributes and textures are.
\ For more than a test, CLIPPED on: VIEW x y w h, BOX x0 y0 x1 y1 (x1 y1 not), PITCH pixels a line, ZFUNC as WebGL's - 200,
\ ZWRITE, COLMASK bits r g b a, INDEXED (1 << ISHIFT bytes each), CULL 1 front 2 back, CCW, BLEND as register BLEND_CONTROL, KONST,
\ STENCIL as STENCIL_CONTROL with SREFS front, back as STENCILREFMASK, Z24: depth 24 bits, stencil the high byte. Off: all of the
\ target, depth LESS and written, all colors, no indices, nothing left out, no blending, no stencil, depth as a float.
\ Points and lines are drawn as two triangles each: a square, and a parallelogram one pixel high (or wide) as GL's diamond rule.
HEX  NATIVE-ON
VARIABLE TARGET   VARIABLE DEPTHS   VARIABLE WIDE   VARIABLE HIGH   VARIABLE DEPTH?
VARIABLE CLIPPED   10 BUFFER VIEW   10 BUFFER BOX   VARIABLE PITCH   VARIABLE ZFUNC   VARIABLE ZWRITE   VARIABLE COLMASK
VARIABLE INDEXED   VARIABLE ISHIFT   VARIABLE CULL   VARIABLE CCW   VARIABLE BLEND   VARIABLE STENCIL   8 BUFFER SREFS   VARIABLE Z24
: 4!       ( x y w h a -- ) >R R@ C + ! R@ 8 + ! R@ 4 + ! R> ! ;
: 4@       ( a -- x y w h ) DUP >R @ R@ 4 + @ R@ 8 + @ R> C + @ ;
: UNCLIPPED ( -- ) CLIPPED @ IF EXIT THEN  0 0 WIDE @ HIGH @ BOX 4!  BOX 4@ VIEW 4!  WIDE @ PITCH !  1 ZFUNC !  -1 ZWRITE !  F COLMASK !
  0 INDEXED !  0 CULL !  -1 CCW !  0 BLEND !  0 STENCIL !  0 Z24 ! ;
100 BUFFER ATTRS   : ATTR. ( n -- a ) 4 LSHIFT ATTRS + ;     \ address, stride, components, GPU format (0 for floats)
200 BUFFER UNITS   : UNIT. ( n -- a ) 5 LSHIFT UNITS + ;     \ address of RGBA, width, height, linear?, wrap s, wrap t, bytes of a line, of a side
UNITS 200 ERASE                      \ (0: as wide, as high); linear? 1, + swizzle << 10 as the GPU's (0: r g b a), + 8000 and the
                                     \ rest: 2 linear when smaller, 4 mipmaps, 8 between levels, levels - 1 << 4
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
: TEX-EXTRA? ( flags -- f ) DUP 100000 AND SWAP 30000 AND 30000 = OR ;
: TEX-GROUP. ( value -- a ) NOW-S @ PACKED. ;
: TEX-GROUP, ( tuple -- ) TEX-GROUP. 3 FOR DUP 4 + @ REG KEEP, 4 + NEXT DROP ;
\ Two extra instruction slots keep z, LOD and both gradient vectors.
: TEX-ARGS, ( tex -- )
  C + @ TEX-GROUP. DUP 4 + @ REG KEEP, DUP 8 + @ REG KEEP,
  C + @ TEX-GROUP. DUP 4 + @ TEX-GROUP, 8 + @ TEX-GROUP,
  4 FOR 0 KEEP, NEXT ;
: INSTRUCTION, ( cs value a -- cs value a )
  DUP @  DUP 40 < IF OVER >R  2 PICK REG  R@ 4 + @ REG  R@ 8 + @ REG  R> C + @ REG  0 OP, EXIT THEN
  DUP #IN = IF DROP OVER REG  OVER 10 + @ 2 LSHIFT 4 PICK 10 + + !  EXIT THEN
  DUP #RESULT = IF DROP DUP 4 + @ REG  OVER 10 + @ 2 LSHIFT 4 PICK 450 + + !  EXIT THEN
  DUP #KILL = IF DROP DUP 4 + @ REG  3 PICK 8 + !  EXIT THEN
  DUP #TEX = IF DROP >R  4 REGS DUP 2 PICK MAP. !  1 SWAP R@ 4 + @ REG  R@ 8 + @ REG
    R@ 10 + @ TEX-EXTRA? IF 0 ELSE R@ C + @ REG THEN R@ 10 + @ OP,
    R@ 10 + @ TEX-EXTRA? IF R@ TEX-ARGS, THEN R> EXIT THEN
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
: LINE-B   ( -- n ) TU @ 18 + @ ?DUP 0= IF TU @ 4 + @ 2 LSHIFT THEN ;
: FACE-B   ( -- n ) TU @ 1C + @ ?DUP 0= IF LINE-B TU @ 8 + @ * THEN ;
VARIABLE LW   VARIABLE LH   VARIABLE LLINE   VARIABLE LAT   VARIABLE MIPW   \ of the level that is read
: LINE-K   ( k -- n ) LINE-B SWAP ?DUP IF RSHIFT 20 MAX THEN ;     \ as webgl.fth lays levels out
: LEVEL!   ( k -- )
  TU @ @ LAT !  0 BEGIN 2DUP > WHILE  DUP LINE-K  TU @ 8 + @ 2 PICK RSHIFT 1 MAX * LAT +!  1+ REPEAT DROP
  TU @ 4 + @ OVER RSHIFT 1 MAX LW !  TU @ 8 + @ OVER RSHIFT 1 MAX LH !  LINE-K LLINE ! ;
: TEXEL+   ( x y weight -- )
  MIPW @ F*  ROT LW @ TU @ 10 + @ WRAP  ROT LH @ TU @ 14 + @ WRAP  LLINE @ * SWAP 2 LSHIFT +  FACE @ FACE-B * +  LAT @ +   ( weight a )
  0 BEGIN 2DUP + C@ N>F 3B808081 F* 3 PICK F* OVER 2 LSHIFT MIXED + DUP @ ROT F+ SWAP !  1+ DUP 4 = UNTIL 2DROP DROP ;
: SAMPLE'  ( s t linear? -- )        \ of the level, added to MIXED
  >R  LH @ N>F F*  SWAP LW @ N>F F*  R> 0= IF FFLOOR SWAP FFLOOR 1.0 TEXEL+ EXIT THEN    ( v u )
  0.5 F- DUP FFLOOR DUP TX ! N>F F- FX !  0.5 F- DUP FFLOOR DUP TY ! N>F F- FY !
  TX @ TY @ 1.0 FX @ F- 1.0 FY @ F- F* TEXEL+     TX @ 1+ TY @ FX @ 1.0 FY @ F- F* TEXEL+
  TX @ TY @ 1+ 1.0 FX @ F- FY @ F* TEXEL+         TX @ 1+ TY @ 1+ FX @ FY @ F* TEXEL+ ;
VARIABLE LOD'   VARIABLE SS   VARIABLE TT   VARIABLE LIN'   18 BUFFER QS
: FLOG2    ( f -- f ) DUP 1 < IF DROP C2C80000 EXIT THEN  DUP 17 RSHIFT 7F - N>F  SWAP 7FFFFF AND 3F800000 OR 1.0 F-
  DUP 3EB1758E F* 3FAC5D64 SWAP F- F* F+ ;
: ONE-LEVEL ( k weight -- ) MIPW ! LEVEL! SS @ TT @ LIN' @ SAMPLE' ;
: SAMPLE   ( s t -- )                \ to MIXED
  TT ! SS !  MIXED 10 ERASE
  TU @ C + @  DUP 8000 AND 0= LOD' @ 1 < OR IF 1 AND LIN' ! 0 1.0 ONE-LEVEL EXIT THEN
  DUP 2 AND LIN' !  DUP 4 AND 0= IF DROP 0 1.0 ONE-LEVEL EXIT THEN
  DUP 4 RSHIFT F AND SWAP 8 AND IF
    LOD' @ FFLOOR 2DUP > 0= IF DROP 1.0 ONE-LEVEL EXIT THEN NIP
    LOD' @ OVER N>F F-  2DUP 1.0 SWAP F- ONE-LEVEL  SWAP 1+ SWAP ONE-LEVEL EXIT THEN
  LOD' @ 0.5 F+ FFLOOR MIN 1.0 ONE-LEVEL ;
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
: SQ       ( f -- f ) DUP F* ;
: SPAN2    ( lane -- f ) 3 LSHIFT QS + DUP @ QS @ F- TU @ 4 + @ N>F F* SQ  SWAP 4 + @ QS 4 + @ F- TU @ 8 + @ N>F F* SQ F+ ;
: GRAD-SPAN ( ds dt -- f )
  TU @ 8 + @ N>F F* SQ SWAP TU @ 4 + @ N>F F* SQ F+ ;
: TEX-ARG ( i -- f ) 2 LSHIFT CI @ 18 + + @ LANE ;
VARIABLE CUBE-S VARIABLE CUBE-T VARIABLE MAJOR
VARIABLE GR-X VARIABLE GR-Y VARIABLE GR-Z
: PROJECT-GRAD ( -- sc tc d-ma ma )
  FACE @ DUP 0= IF DROP GR-Z @ -F GR-Y @ -F GR-X @ CX @ EXIT THEN
  DUP 1 = IF DROP GR-Z @ GR-Y @ -F GR-X @ -F CX @ -F EXIT THEN
  DUP 2 = IF DROP GR-X @ GR-Z @ GR-Y @ CY @ EXIT THEN
  DUP 3 = IF DROP GR-X @ GR-Z @ -F GR-Y @ -F CY @ -F EXIT THEN
  4 = IF GR-X @ GR-Y @ -F GR-Z @ CZ @ ELSE GR-X @ -F GR-Y @ -F GR-Z @ -F CZ @ -F THEN ;
: CUBE-GRAD ( dx dy dz -- ds dt )
  GR-Z ! GR-Y ! GR-X ! PROJECT-GRAD MAJOR !
  >R CUBE-T @ DUP F+ 1.0 F- R@ F* F- MAJOR @ F/ 0.5 F*
  SWAP CUBE-S @ DUP F+ 1.0 F- R> F* F- MAJOR @ F/ 0.5 F* SWAP ;
: GRAD-LOD ( span-x span-y -- ) MAX FLOG2 0.5 F* LOD' ! ;
: LOD      ( -- )                    \ log2 of texels a pixel, from the quad: lanes 1 and 2 against 0
  LANE# @  3 FOR 3 R@ - DUP LANE# ! 3 LSHIFT QS + 0 ARG' OVER ! 1 ARG' SWAP 4 + ! NEXT  LANE# !
  1 SPAN2 2 SPAN2 MAX FLOG2 0.5 F* LOD' ! ;
: SWIZZLED ( c -- f )                \ 0 .. 3 a channel, 4 nothing, 5 all
  TU @ C + @ 10 RSHIFT ?DUP IF SWAP 3 * 4 + RSHIFT 7 AND DUP 4 < IF 2 LSHIFT MIXED + @ ELSE 5 = IF 1.0 ELSE 0 THEN THEN EXIT THEN
  2 LSHIFT MIXED + @ ;
: TEXTURED ( -- )
  CI @ 14 + @ DUP FFFF AND MAPPED@ F>N 0 MAX F MIN UNIT. TU !  0 FACE !
  TU @ @ 0= IF DROP MIXED 10 ERASE 1.0 MIXED C + ! ELSE
    DUP 100000 AND IF 30000 AND >R 0 ARG' 1 ARG' 0 TEX-ARG CUBE
      0 LOD' ! R@ 20000 = IF 1 TEX-ARG LOD' ! THEN
      R@ 30000 = IF OVER CUBE-S ! DUP CUBE-T !
        2 TEX-ARG 3 TEX-ARG 4 TEX-ARG CUBE-GRAD GRAD-SPAN
        5 TEX-ARG 6 TEX-ARG 7 TEX-ARG CUBE-GRAD GRAD-SPAN GRAD-LOD THEN R> DROP
    ELSE
      30000 AND DUP 30000 = IF DROP 2 TEX-ARG 3 TEX-ARG GRAD-SPAN 5 TEX-ARG 6 TEX-ARG GRAD-SPAN GRAD-LOD ELSE
        DUP 20000 = IF DROP 2 ARG' LOD' ! ELSE LOD 10000 = IF 2 ARG' LOD' @ F+ LOD' ! THEN THEN
      THEN 0 ARG' 1 ARG'
    THEN SAMPLE
  THEN
  4 FOR 4 R@ - SWIZZLED  CI @ 4 + @ 4 R@ - 4 LSHIFT + LANE. ! NEXT ;
: AT-INDEX ( -- ) CI @ 14 + @ DUP FFF AND SWAP C RSHIFT 1F AND +  0 ARG' F>N + MAPPED@  CI @ 4 + @ LANE. ! ;
: SHADE    ( cs -- )
  CS !  CS @ @ BEGIN CS @ 4 + @ RUN DUP @ WHILE
    DUP CI !  4 FOR 4 R@ - LANE# !  CI @ @ 1 = IF TEXTURED ELSE AT-INDEX THEN NEXT
    DUP @ 1 = IF DUP 14 + @ TEX-EXTRA? IF 30 + THEN THEN 18 + REPEAT DROP ;

\ --- triangles, without clipping: inside is where the three weights, linear in x and y of the screen, are not below 0
\ (Olano, Greer: Triangle scan conversion using 2D homogeneous coordinates, 1997) ---
VARIABLE VCS   VARIABLE FCS   VARIABLE FRONT   VARIABLE POSED   30 BUFFER POS     \ corners of points and lines: x y z w
24 BUFFER EDGES                      \ for each vertex: weight = a x + b y + c
C BUFFER VERTEX#
800 BUFFER PLANES   VARIABLE PLANES> \ of varyings: register, a b c
: VOUT     ( n i -- f ) POSED @ IF OVER 4 < IF 4 LSHIFT SWAP 2 LSHIFT + POS + @ EXIT THEN THEN  LANE# !  VCS @ CS !  2 LSHIFT VCS @ 450 + + @ LANE ;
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
10 BUFFER INSIDE4   10 BUFFER Z4   VARIABLE POINTING   VARIABLE PSIZE   VARIABLE PX0   VARIABLE PY1
: EDGE-IN  ( a -- f )                \ on the edge: if it is left or below, so two triangles share no pixel
  DUP ALONG DUP 7FFFFFFF AND IF NIP 0< 0= EXIT THEN DROP  DUP @ DUP 7FFFFFFF AND IF NIP 0< 0= EXIT THEN DROP  4 + @ 0< 0= ;
40 BUFFER WEIGHTS                    \ planes of 1/w and z/w
: LANE-XY  ( i -- )
  DUP LANE# !  DUP 1 AND PX @ + SWAP 1 RSHIFT PY @ +                   ( x y )
  VIEW 4 + @ VIEW C + @ NDC SWAP  VIEW @ VIEW 8 + @ NDC SX ! SY ! ;
: FRAG!    ( f d -- ) 2 LSHIFT FCS @ 10 + + @ ?DUP IF LANE. ! ELSE DROP THEN ;
: PIXEL-IN ( i -- )
  DUP LANE-XY  EDGES EDGE-IN EDGES C + EDGE-IN AND EDGES 18 + EDGE-IN AND
  WEIGHTS ALONG 0 OVER F< ROT AND  WEIGHTS 10 + ALONG DUP FABS 1.0 SWAP F< 0= ROT AND       ( i 1/w z f )
  SWAP 1.0 F+ 0.5 F* SWAP
  LANE# @ 1 AND PX @ + BOX @ BOX 8 + @ WITHIN AND  LANE# @ 1 RSHIFT PY @ + BOX 4 + @ BOX C + @ WITHIN AND
  3 PICK 2 LSHIFT INSIDE4 + !  DUP 3 PICK 2 LSHIFT Z4 + !              ( i 1/w z )
  FCS @ CS !  102 FRAG!  DUP 103 FRAG!
  LANE# @ 1 AND PX @ + N>F 0.5 F+ 100 FRAG!  LANE# @ 1 RSHIFT PY @ + N>F 0.5 F+ 101 FRAG!  FRONT @ 1 AND 104 FRAG!
  POINTING @ IF LANE# @ 1 AND PX @ + N>F 0.5 F+ PX0 @ F- PSIZE @ F/ 105 FRAG!  PY1 @ LANE# @ 1 RSHIFT PY @ + N>F 0.5 F+ F- PSIZE @ F/ 106 FRAG! THEN
  1.0 SWAP F/  PLANES BEGIN DUP PLANES> @ < WHILE  2DUP 4 + ALONG F*  OVER @ LANE. !  10 + REPEAT 2DROP DROP ;
: BYTE     ( f -- n ) DUP 0< IF DROP 0 THEN 437F0000 F* 0.5 F+ F>N FF MIN 0 MAX ;
: PASS?    ( new old func -- f ) >R 2DUP < IF 2DROP 1 ELSE = IF 2 ELSE 4 THEN THEN R> AND ;   \ floats of 0 to 1 compare as whole numbers
30 BUFFER RGBAS                      \ floats: the shader's r g b a, the target's, the constant
: CH       ( c base -- f ) SWAP 2 LSHIFT + RGBAS + @ ;
: 0..1     ( f -- f ) DUP 0< IF DROP 0 THEN 3F800000 MIN ;
: FACTOR   ( c i -- f )              \ the GPU's: 0 1, 4 source colour, 5 1 - it, 6 source alpha .. 10 saturated
  DUP 2 < IF NIP IF 1.0 ELSE 0 THEN EXIT THEN
  DUP 10 = IF DROP 3 = IF 1.0 ELSE 3 0 CH 1.0 3 10 CH F- MIN THEN EXIT THEN
  4 - DUP >R 2 AND IF DROP 3 THEN  R@ 2 RSHIFT 4 LSHIFT CH  R> 1 AND IF 1.0 SWAP F- THEN ;
: BLENDED  ( c -- f )                \ equations 0 + 1 source - target 2 target - source 3 min 4 max
  BLEND @ OVER 3 = IF 10 RSHIFT THEN >R
  R@ 5 RSHIFT 7 AND DUP 2 > IF R> DROP >R  DUP 0 CH SWAP 10 CH  R> 3 = IF MIN ELSE MAX THEN EXIT THEN DROP
  DUP R@ 1F AND FACTOR OVER 0 CH F*  SWAP R@ 8 RSHIFT 1F AND OVER SWAP FACTOR SWAP 10 CH F*
  R> 5 RSHIFT 7 AND DUP 0= IF DROP F+ ELSE 1 = IF F- ELSE SWAP F- THEN THEN ;
: COLOR-OUT ( a -- )
  4 FOR 4 R@ - DUP 2 LSHIFT FCS @ 450 + + @ LANE 0..1 SWAP 2 LSHIFT RGBAS + ! NEXT
  BLEND @ IF 4 FOR DUP 4 R@ - + C@ N>F 3B808081 F*  4 R@ - 2 LSHIFT RGBAS 10 + + ! NEXT THEN
  4 FOR 4 R@ -  BLEND @ IF DUP BLENDED ELSE DUP 2 LSHIFT RGBAS + @ THEN BYTE
    1 2 PICK LSHIFT COLMASK @ AND IF 2 PICK 2 PICK + C! ELSE DROP THEN DROP NEXT DROP ;
VARIABLE ZA   VARIABLE SCTL   VARIABLE SRM   \ the pixel's depth; stencil fields and ref mask of the side seen
: SIDE!    ( -- ) STENCIL @ 8 RSHIFT SREFS  FRONT @ 0= STENCIL @ 2 AND 0= 0= AND IF SWAP C RSHIFT SWAP 4 + THEN @ SRM ! SCTL ! ;
: S@'      ( -- n ) ZA @ 3 + C@ ;
: S-PASS?  ( -- f ) SRM @ DUP 8 RSHIFT AND FF AND  S@' SRM @ 8 RSHIFT AND FF AND  SCTL @ 7 AND PASS? ;
: S-OP     ( at -- )                 \ field: 3 the stencil fails, 9 the depth, 6 none
  SCTL @ SWAP RSHIFT 7 AND  S@' SWAP  ?DUP 0= IF DROP EXIT THEN
  DUP 1 = IF 2DROP 0 ELSE DUP 2 = IF 2DROP SRM @ ELSE DUP 3 = IF DROP 1+ FF MIN ELSE DUP 4 = IF DROP 1- 0 MAX ELSE
  DUP 5 = IF DROP -1 XOR ELSE 6 = IF 1+ ELSE 1- THEN THEN THEN THEN THEN THEN
  SRM @ 10 RSHIFT FF AND  DUP >R AND  S@' R> -1 XOR AND OR  ZA @ 3 + C! ;
: PIXEL-OUT ( i -- )
  DUP LANE# !  DUP 2 LSHIFT INSIDE4 + @ 0= IF DROP EXIT THEN
  FCS @ 8 + @ DUP -1 = IF DROP ELSE LANE IF DROP EXIT THEN THEN
  DUP 1 RSHIFT PY @ + PITCH @ * OVER 1 AND PX @ + + 2 LSHIFT           ( i offset )
  DUP DEPTHS @ + ZA !
  STENCIL @ 1 AND IF SIDE! S-PASS? 0= IF 3 S-OP 2DROP EXIT THEN THEN
  DEPTH? @ IF OVER 2 LSHIFT Z4 + @  Z24 @ IF 4B7FFFFF F* 0.5 F+ F>N FFFFFF MIN THEN
    DUP ZA @ @ Z24 @ IF FFFFFF AND THEN ZFUNC @ PASS? 0= IF DROP STENCIL @ 1 AND IF 9 S-OP THEN 2DROP EXIT THEN
    ZWRITE @ IF Z24 @ IF ZA @ @ FF000000 AND OR THEN ZA @ ! ELSE DROP THEN THEN
  STENCIL @ 1 AND IF 6 S-OP THEN
  NIP TARGET @ + COLOR-OUT ;
: QUAD     ( -- )
  4 FOR 4 R@ - PIXEL-IN NEXT  INSIDE4 DUP @ OVER 4 + @ OR OVER 8 + @ OR SWAP C + @ OR IF
    FCS @ SHADE  4 FOR 4 R@ - PIXEL-OUT NEXT THEN ;
: VX       ( i -- vertex ) INDEXED @ ?DUP 0= IF EXIT THEN  SWAP ISHIFT @ LSHIFT +  ISHIFT @ ?DUP IF 1 = IF W@ ELSE @ THEN ELSE C@ THEN ;
\ Decode a component from the same vertex format as the Adreno fetcher.
: ATTR-F ( vertex attr component -- f )
  OVER C + @ >R
  R@ 1000 < IF 4 * ELSE R@ 2800 < IF 2 * THEN THEN
  >R DUP 4 + @ ROT * SWAP @ + R> +
  R@ 1000 < IF R> DROP @ EXIT THEN
  R@ 2800 < IF W@ ELSE C@ THEN
  R> DUP 1000 = OVER 1800 = OR IF SWAP DUP 8000 AND IF 10000 - THEN SWAP THEN
  DUP 3000 = OVER 3400 = OR IF SWAP DUP 80 AND IF 100 - THEN SWAP THEN
  SWAP N>F SWAP
  DUP 1800 = IF DROP 46FFFE00 F/ DUP BF800000 F< IF DROP BF800000 THEN EXIT THEN
  DUP 1C00 = IF DROP 477FFF00 F/ EXIT THEN
  DUP 2C00 = IF DROP 437F0000 F/ EXIT THEN
  3400 = IF 42FE0000 F/ DUP BF800000 F< IF DROP BF800000 THEN THEN ;
: FETCH    ( -- )                    \ attributes of the three vertices
  VCS @ CS !  4 FOR 4 R@ - DUP LANE# !  2 MIN 2 LSHIFT VERTEX# + @ VX  ( vertex )
    40 FOR 40 R@ - 2 LSHIFT DUP VCS @ 10 + + @ ?DUP IF                 ( vertex offset r )
      SWAP DUP 4 RSHIFT ATTR.  SWAP 2 RSHIFT 3 AND                     ( vertex r attr k )
      2DUP SWAP 8 + @ < 2 PICK @ 0= 0= AND IF 3 PICK ROT ROT ATTR-F ELSE NIP 3 = IF 1.0 ELSE 0 THEN THEN SWAP LANE. !
    ELSE DROP THEN NEXT DROP NEXT ;
: ON-SCREEN ( a i -- n )            \ pixel of vertex i on axis a, x or y
  2DUP VOUT SWAP 3 SWAP VOUT F/ 1.0 F+  SWAP 2 LSHIFT VIEW + DUP 8 + @ N>F ROT F* 0.5 F* F>N SWAP @ + ;
: SPAN!    ( -- )                    \ the box; less where all three are in front
  BOX 4@ SPAN 4!  -1 3 FOR 3 R@ 1- VOUT 0 SWAP F< AND NEXT 0= IF EXIT THEN
  2 FOR R@ 1-  DUP 0 ON-SCREEN OVER 1 ON-SCREEN 2DUP MIN >R MAX OVER 2 ON-SCREEN SWAP OVER MAX SWAP R> MIN       ( a hi lo )
    1- 2 PICK 2 LSHIFT SPAN + DUP >R @ MAX R> !  2 + SWAP 2 LSHIFT SPAN 8 + + DUP >R @ MIN R> ! NEXT ;
: CORNERS  ( a b c -- ) CP @ 18 + @ MAPPED !  VERTEX# 8 + ! VERTEX# 4 + ! VERTEX# !  FETCH  VCS @ SHADE ;
: RASTER   ( -- )                    \ of the three corners
  0 CROSS 1 CROSS 2 CROSS
  0 3 FOR 0 3 R@ - VOUT  EDGES 3 R@ - C * + @ F* F+ NEXT DUP DET ! FABS 1E3CE508 F< IF EXIT THEN
  DET @ 0< 0= CCW @ = FRONT !  POSED @ IF -1 FRONT ! ELSE CULL @ FRONT @ IF 1 ELSE 2 THEN AND IF EXIT THEN THEN
  9 FOR EDGES R@ 1- 2 LSHIFT + DUP @ DET @ F/ SWAP ! NEXT
  3 FOR EDGES 3 R@ - 2 LSHIFT + DUP @ OVER C + @ F+ SWAP 18 + @ F+  WEIGHTS 3 R@ - 2 LSHIFT + !
    2 3 R@ - PLANE WEIGHTS 10 + 3 R@ - 2 LSHIFT + ! NEXT
  PLANES PLANES> !  40 FOR 40 R@ - 2 LSHIFT DUP FCS @ 10 + + @ ?DUP IF ( offset r )
      PLANES> @ !  CP @ 20 + @ + @ 8 +  3 FOR DUP 3 R@ - PLANE  PLANES> @ 4 3 R@ - 2 LSHIFT + + ! NEXT DROP  10 PLANES> +!
    ELSE DROP THEN NEXT
  SPAN!  SPAN 4 + @ -2 AND PY ! BEGIN PY @ SPAN C + @ < WHILE  SPAN @ -2 AND PX ! BEGIN PX @ SPAN 8 + @ < WHILE
    CP @ 28 + @ MAPPED ! QUAD  2 PX +! REPEAT 2 PY +! REPEAT ;
: TRIANGLE ( a b c -- ) 0 POSED ! CORNERS RASTER ;
: POS!     ( x y z w i -- ) 4 LSHIFT POS + >R R@ C + ! R@ 8 + ! R@ 4 + ! R> ! ;
VARIABLE HX   VARIABLE HY   10 BUFFER PA   10 BUFFER PB                 \ half the size, across the screen; x y z w of the ends
: AT'      ( i a -- ) 0 POSED !  4 FOR 4 R@ - 2 PICK VOUT OVER 4 R@ - 2 LSHIFT + ! NEXT 2DROP ;
: OFF      ( f h s -- f ) 0< IF F- ELSE F+ THEN ;
: CORNER   ( sx sy p i -- ) >R >R
  R@ @ HX @ R@ C + @ F* 3 PICK OFF  R@ 4 + @ HY @ R@ C + @ F* 3 PICK OFF  R@ 8 + @ R> C + @  R> POS!  2DROP ;
: ACROSS   ( f size -- pixel ) >R PA C + @ F/ 1.0 F+ R> 2 LSHIFT VIEW + DUP 8 + @ N>F ROT F* 0.5 F* SWAP @ N>F F+ ;
: POINT    ( v -- )                  \ a square of gl_PointSize, 1 if it has none
  DUP DUP CORNERS  0 PA AT'  PA C + @ 1 < IF EXIT THEN
  4 2 LSHIFT VCS @ 450 + + @ IF 4 0 VOUT ELSE 1.0 THEN 3F800000 MAX 43C80000 MIN PSIZE !
  PSIZE @ VIEW 8 + @ N>F F/ HX !  PSIZE @ VIEW C + @ N>F F/ HY !
  PA @ 0 ACROSS PSIZE @ 0.5 F* F- PX0 !  PA 4 + @ 1 ACROSS PSIZE @ 0.5 F* F+ PY1 !  -1 POINTING !
  -1 -1 PA 0 CORNER  1 -1 PA 1 CORNER  1 1 PA 2 CORNER  -1 POSED ! RASTER
  1 1 PA 1 CORNER  -1 1 PA 2 CORNER  RASTER  0 POINTING ! ;
: SEGMENT  ( a b -- )                \ a parallelogram, a pixel across the longer way
  2DUP SWAP DUP ROT CORNERS  0 PA AT'  2 PB AT'  PA C + @ 1 < PB C + @ 1 < OR IF 2DROP EXIT THEN
  PB @ PB C + @ F/ PA @ PA C + @ F/ F- VIEW 8 + @ N>F F* FABS  PB 4 + @ PB C + @ F/ PA 4 + @ PA C + @ F/ F- VIEW C + @ N>F F* FABS
  F< IF 1.0 VIEW 8 + @ N>F F/ HX ! 0 HY ! ELSE 0 HX ! 1.0 VIEW C + @ N>F F/ HY ! THEN
  -1 -1 PA 0 CORNER  1 1 PA 1 CORNER  1 1 PB 2 CORNER  -1 POSED ! RASTER
  OVER SWAP DUP CORNERS  -1 -1 PA 0 CORNER  1 1 PB 1 CORNER  -1 -1 PB 2 CORNER  -1 POSED ! RASTER  DROP ;
\ A program made ready, in its last cells: 24 vertex shader 28 the map of the fragment shader's uniforms 2C fragment shader
: CPU-PROGRAM ( p -- c )
  DUP @ CPU-SHADER OVER 24 + !  DUP 4 + @ CPU-SHADER OVER 2C + !  DUP 1C + @ OVER 28 + ! ;
: CPU-DRAW ( mode first n c -- )
  UNCLIPPED  DUP CP !  DUP 24 + @ VCS !  2C + @ FCS !  0 POINTING !
  CP @ CP @ 18 + @ VCS @ READY  CP @ CP @ 1C + @ FCS @ READY           ( mode first n )
  2 PICK 0= IF FOR DUP POINT 1+ NEXT 2DROP EXIT THEN
  2 PICK 1 = IF 1 RSHIFT FOR DUP DUP 1+ SEGMENT 2 + NEXT 2DROP EXIT THEN
  2 PICK 4 < IF  DUP 2 < IF 2DROP DROP EXIT THEN
    2DUP 1- FOR DUP DUP 1+ SEGMENT 1+ NEXT DROP  ROT 2 = IF OVER + 1- SWAP SEGMENT ELSE 2DROP THEN EXIT THEN
  2 PICK 4 = IF 3 / FOR CP @ 18 + @ MAPPED !  DUP DUP 1+ DUP 1+ TRIANGLE 3 + NEXT 2DROP EXIT THEN
  2 - 0 MAX 0 BEGIN 2DUP > WHILE                                       ( mode first n i )
    CP @ 18 + @ MAPPED !  3 PICK 6 = IF 2 PICK DUP 2 PICK + 1+ DUP 1+ ELSE 2 PICK OVER + OVER 1 AND IF DUP 1+ SWAP DUP 2 + ELSE DUP 1+ DUP 1+ THEN THEN
    TRIANGLE 1+ REPEAT 2DROP 2DROP ;
NATIVE-OFF
