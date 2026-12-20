\ model.fth: what stands and moves in the level: doors (parts of the level), boxes (small
\ levels), creatures and weapons (.mdl), pictures that face the eye (.spr), and dots.
HEX
0 CELL: M.KIND                           \ 0 of a level, 1 .mdl, 2 .spr
  3 CELLS: M.MINS  3 CELLS: M.MAXS       \ its box
  CELL: M.NAME
  CELL: M.PARTS CELL: M.SUB              \ 0: LUMPS of its level, and which submodel, 40 bytes
  CELL: M.FLAGS                          \ 1: leaves smoke and the like, see TRAIL
  CELL: M.SIZE                           \ 1: 3 scales, then 3 offsets, in the file
  CELL: M.SKINS CELL: M.#SKINS           \ images
  CELL: M.POINTS CELL: M.#POINTS         \ C bytes: number of the vertex, u, v
  CELL: M.INDICES CELL: M.#INDICES
  CELL: M.FRAMES CELL: M.#FRAMES         \ 10 bytes: how many take turns, seconds for each, the first, bytes between;
CONSTANT /MODEL                          \ 2: an image, 4 cells in the file: left, up, width, height

\ --- creatures. A vertex is 4 bytes, x y z and one of A2 directions, for the light ---
CREATE NORMALS RAW                       \ 7F is 1
  BD 00 6C C8 1E 6E DB 00 79 D9 40 67 EB 21 79 00 00 7F 00 6C 43 ED 5B 57 13 5B 57 00 43 6C
  27 40 67 43 00 6C 25 00 79 38 1E 6E 15 21 79 A9 13 5B 99 27 40 B5 36 57 94 43 00 92 38 1E
  A5 57 13 A9 4B 36 C1 67 27 E2 6E 38 CA 57 4B A5 57 ED C1 67 D9 BD 6C 00 00 6C BD E2 6E C8
  00 79 DB DF 79 EB 00 7F 00 00 79 25 DF 79 15 1E 6E 38 21 79 15 40 67 27 1E 6E C8 21 79 EB
  40 67 D9 6C 43 00 5B 57 13 5B 57 ED 43 6C 00 36 57 4B 6E 38 1E 57 4B 36 67 27 40 57 13 5B
  4B 36 57 79 25 00 7F 00 00 79 15 21 6C BD 00 79 DB 00 6E C8 1E 79 EB 21 67 D9 40 57 ED 5B
  6C 00 43 6E 38 E2 67 27 C1 79 15 DF 43 00 94 57 13 A5 57 ED A5 6C 00 BD 67 D9 C1 6E C8 E2
  79 EB DF 13 5B A9 27 40 99 36 57 B5 38 1E 92 4B 36 A9 57 4B CA ED 5B A9 D9 40 99 00 43 94
  BD 00 94 C8 1E 92 DB 00 87 EB 21 87 00 00 81 25 00 87 15 21 87 C8 E2 92 D9 C1 99 EB DF 87
  00 94 BD ED A5 A9 13 A5 A9 00 BD 94 27 C1 99 38 E2 92 15 DF 87 1E 92 C8 40 99 D9 36 A9 B5
  5B A9 ED 57 B5 CA 4B CA A9 00 87 DB 00 81 00 21 87 EB 00 94 43 00 87 25 1E 92 38 21 87 15
  40 99 27 5B A9 13 43 94 00 E2 92 C8 C1 99 D9 DF 87 EB 94 BD 00 A5 A9 ED A5 A9 13 BD 94 00
  C1 99 27 E2 92 38 DF 87 15 92 C8 1E 99 D9 40 A9 B5 36 A9 ED 5B C8 E2 6E B5 CA 57 D9 C1 67
  ED A5 57 CA A9 4B EB DF 79 38 E2 6E 15 DF 79 27 C1 67 13 A5 57 00 BD 6C 36 A9 4B 4B CA 57
  57 B5 36 87 25 00 87 15 21 81 00 00 94 00 43 87 DB 00 87 EB 21 92 38 E2 87 15 DF 99 27 C1
  92 C8 E2 87 EB DF 99 D9 C1 A9 13 A5 A9 ED A5 94 00 BD A9 4B CA B5 36 A9 CA 57 B5 CA A9 B5
  B5 CA A9 A9 B5 CA ;
A2 4 * CONSTANT /TONES
/TONES 10 * TABLE SHADES                 \ light from above ahead on each direction, for 10 turns; 100 is 1
: SIGNED   ( a -- f ) C@ DUP 80 AND 2* - S>F F# 127 F/ ;
: SHADE    ( normal turn -- n )
  S>F F# -0.392699082 F* SINCOS          ( a s c )
  2 PICK SIGNED F*  SWAP 2 PICK 1+ SIGNED F* F+  SWAP 2 + SIGNED F+  F# 0.70710678 F*
  DUP F0< IF F# 0.3 F* THEN 1.0 F+ F# 256 F* F>S ;
: SHADES!  10 FOR A2 FOR  R@ 1- 3 * NORMALS +  R> R@ SWAP >R 1-
    2DUP SHADE SWAP /TONES * SHADES + R@ 1- 4 * + ! DROP NEXT NEXT ;
SHADES!
\ ( shades light to -- ) colors: gray, shade * light / 100, FF at most: add x2,x20,x22;
\ ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; mov w3,#A2; mov w7,#101;
\ movk w7,#1,lsl #10; 1: ldr w4,[x0],#4; mul w4,w4,w1; lsr w4,w4,#8; cmp w4,#FF;
\ csinv w4,w4,wzr,ls; and w4,w4,#FF; mul w4,w4,w7; orr w4,w4,#FF000000; str w4,[x2],#4;
\ subs w3,w3,#1; b.ne 1b
CODE TONES
  8B160282 28C102E1 B84046F6 8B000280 52801443 52802027 72A00027 B8404404 1B017C84 53087C84
  7103FC9F 5A9F9084 12001C84 1B077C84 32081C84 B8004444 71000463 54FFFEC1 ;
\ ( points vertices n tones to -- ) makes GPU vertices: add x4,x20,x22; ldp w3,w2,[x23],#8;
\ ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1; add x3,x20,x3; 1:
\ ldp w5,w6,[x0],#8; ldr w7,[x0],#4; ldr s0,[x1,w5,uxtw #2]; fmov w8,s0; lsr w8,w8,#18;
\ ldr w8,[x3,w8,uxtw #2]; uxtl v0.8h,v0.8b; uxtl v0.4s,v0.4h; ucvtf v0.4s,v0.4s; mov v0.s[3],w6;
\ str q0,[x4],#10; stp w7,wzr,[x4],#8; stp wzr,w8,[x4],#8; subs w2,w2,#1; b.ne 1b
CODE POSE
  8B160284 28C10AE3 28C102E1 B84046F6 8B000280 8B010281 8B030283 28C11805 B8404407 BC655820
  1E260008 53187D08 B8685868 2F08A400 2F10A400 6E21D800 4E1C1CC0 3C810480 28817C87 2881209F
  71000442 54FFFE41 ;
VARIABLE MODEL                           \ being loaded, or drawn
VARIABLE MDL                             \ its file: 30 skins, their width and height, 3C vertices, triangles, frames
VARIABLE SEAMS                           \ C bytes for each vertex: on the seam?, x and y in the skin
VARIABLE AHEAD>                          \ what is read next in the file
: M@       ( n -- x ) MDL @ + @ ;
: ADD-POINT ( vertex back -- ) \ back: one on the seam is half a skin further to the right
  MODEL @ M.POINTS @ MODEL @ M.#POINTS @ C * + >R  1 MODEL @ M.#POINTS +!
  OVER R@ !  SWAP C * SEAMS @ +          ( back seam ; point )
  DUP 4 + @ ROT IF 34 M@ 2 U/MOD NIP + THEN S>F F# 0.5 F+  34 M@ S>F F/  R@ 4 + !
  8 + @ S>F F# 0.5 F+  38 M@ S>F F/  R> 8 + ! ;
: POINT-FOR ( vertex back -- n ) \ SCRATCH has their numbers, or -1
  2DUP SWAP 2* + 4 * SCRATCH +  DUP @ -1 = IF
    MODEL @ M.#POINTS @ OVER !  >R ADD-POINT R> ELSE NIP NIP THEN @ ;
: LOAD-SKINS ( -- )
  30 M@ DUP MODEL @ M.#SKINS !  4 * GRAB MODEL @ M.SKINS !
  30 M@ 0 BEGIN 2DUP > WHILE             ( all n ) \ each: 0, then the pixels
    34 M@ 38 M@ 1 10 NEW-IMAGE  AHEAD> @ 4 + SOLID 0 3 PICK INKED  OVER 4 * MODEL @ M.SKINS @ + !
    34 M@ 38 M@ * 4 + AHEAD> +!  1+ REPEAT 2DROP ;
: LOAD-TRIANGLES ( -- ) \ 10 bytes: in front?, 3 vertices
  SCRATCH 3C M@ 8 * FF FILL  3C M@ 18 * GRAB MODEL @ M.POINTS !
  40 M@ 3 * DUP MODEL @ M.#INDICES !  4 * ROOM-FOR DUP 0= IF S" arena full" FATAL THEN DUP MODEL @ M.INDICES !
  40 M@ FOR                              ( to )
    3 FOR AHEAD> @ 4 R@ - 4 * + @        ( to vertex )
      DUP C * SEAMS @ + @ 0= 0=  AHEAD> @ @ 0= AND 1 AND  POINT-FOR OVER ! 4 + NEXT
    10 AHEAD> +! NEXT DROP ;
: LOAD-FRAMES ( -- ) \ each: 0, box 8, name 10, vertices; or 1, how many, box 8, their times, that many
  44 M@ DUP MODEL @ M.#FRAMES !  10 * GRAB DUP MODEL @ M.FRAMES !  44 M@ FOR    ( to )
    3C M@ 4 * 18 + OVER C + !
    AHEAD> @ @ IF AHEAD> @ 4 + @ OVER !  AHEAD> @ 10 + @ OVER 4 + !  DUP @ 4 * 10 + AHEAD> +!
      ELSE 1 OVER ! 1.0 OVER 4 + !  4 AHEAD> +! THEN
    AHEAD> @ 18 + OVER 8 + !  DUP @ OVER C + @ * AHEAD> +!  10 + NEXT DROP ;
: LOAD-MDL ( file model -- )
  MODEL ! MDL !  1 MODEL @ M.KIND !  4C M@ MODEL @ M.FLAGS !  MDL @ 8 + MODEL @ M.SIZE !
  F# -16 DUP DUP MODEL @ M.MINS V!  F# 16 DUP DUP MODEL @ M.MAXS V!
  MDL @ 54 + AHEAD> !  LOAD-SKINS  AHEAD> @ SEAMS !  3C M@ C * AHEAD> +!  LOAD-TRIANGLES LOAD-FRAMES ;

\ --- pictures ---
: LOAD-SPR ( file model -- ) \ 4: version, kind, radius, width, height, frames, .. 24: each 0, left, up, width, height, pixels
  MODEL ! MDL !  2 MODEL @ M.KIND !  8 M@ MODEL @ M.FLAGS !
  10 M@ S>F F# 0.5 F* DUP 14 M@ S>F F# 0.5 F*  MODEL @ M.MAXS V!
  MODEL @ M.MAXS F# -1 MODEL @ M.MINS V*
  18 M@ DUP MODEL @ M.#FRAMES !  8 * GRAB MODEL @ M.FRAMES !  MDL @ 24 + AHEAD> !
  18 M@ 0 BEGIN 2DUP > WHILE             ( all n )
    AHEAD> @ DUP C + @ SWAP 10 + @ 1 10 NEW-IMAGE          ( all n image )
    AHEAD> @ 14 + SEE-THROUGH 0 3 PICK INKED
    OVER 8 * MODEL @ M.FRAMES @ +  SWAP OVER !  AHEAD> @ 4 + SWAP 4 + !
    AHEAD> @ DUP C + @ SWAP 10 + @ * 14 + AHEAD> +!  1+ REPEAT 2DROP ;

\ --- parts of levels ---
VARIABLE WORLD                           \ its LUMPS
: A-PART   ( sub parts model -- ) >R  R@ M.PARTS !  DUP R@ M.SUB !  0 R@ M.KIND !
  DUP V@ F# -1 ALL+ R@ M.MINS V!    \ 1 larger all around
  C + V@ 1.0 ALL+ R> M.MAXS V! ;
: ENDS?    ( name a u -- f ) ROT DUP ZLEN + OVER - SWAP SAME? ;
: LOAD-MODEL ( name model -- ) \ name ends with 0; *7 is part 7 of the level
  2DUP M.NAME !  OVER C@ 2A = IF
    SWAP 1+ WORTH NIP F>S 40 * SUBMODELS + WORLD @ ROT A-PART EXIT THEN
  OVER DUP ZLEN FILE DROP SWAP           ( name file model )
  2 PICK S" .mdl" ENDS? IF LOAD-MDL
    S" progs/flame" SAME? IF 100 MODEL @ M.FLAGS +! THEN EXIT THEN       \ flames are bright
  2 PICK S" .spr" ENDS? IF LOAD-SPR DROP EXIT THEN
  ROT DROP SWAP LOAD-BSP DUP >BSP  SUBMODELS SWAP ROT A-PART  WORLD @ >BSP ;

\ --- drawing: what, where and how ---
VECTOR IT-AT  VECTOR IT-TURNED           \ its place and angles
VARIABLE IT-FRAME  VARIABLE IT-SKIN
VARIABLE IT-LIGHT                        \ at least that
40 TABLE STANCE                          \ its matrix: 4 columns
40 TABLE IN-VIEW                          \ and that of the eye
: PLACE-IT STANCE 3C + 1.0 SWAP !  VIEWED STANCE IN-VIEW M*M  IN-VIEW PLACE ;
: IT-HIDDEN? ( -- f )
  IT-AT MODEL @ M.MINS BOX V+  IT-AT MODEL @ M.MAXS BOX C + V+
  BOX FRUSTUM 4 OUTSIDE? IF -1 ELSE 0 BOX-SEEN? 0= THEN ;

\ How light it is at a point: a ray goes down to the first face and looks at its samples
VECTOR RAY                               \ its x and y stay the same
: RAY-SIDE ( z plane -- f ) SWAP RAY 8 + ! RAY SWAP ABOVE ;
: LIGHT-SAMPLE   ( surf s t -- light ) \ s and t count samples
  2 PICK S.LIGHT @ 0= IF 2DROP DROP 0 EXIT THEN
  2 PICK S.SIZE @ * + OVER S.LIGHT @ +   ( surf a )
  0 4 FOR  2 PICK S.STYLES 4 R@ - + C@ DUP FF = IF DROP ELSE
      4 * GLOW + @ 2 PICK C@ * + THEN
    2 PICK S.SIZE DUP @ SWAP 4 + @ *  ROT + SWAP NEXT
  NIP NIP 8 RSHIFT ;
: FACE-LIGHT ( surf -- light | -1 )
  DUP S.TEXTURE @ T.KIND @ IF DROP -1 EXIT THEN
  2 FOR RAY OVER R@ 1- AXIS-AT F>S OVER S.MIN R@ 1- 4 * + @ -  4 >>  DUP 2 PICK S.SIZE R@ 1- 4 * + @ U< 0= IF
    2DROP R@ 1 = IF DROP THEN R> DROP -1 EXIT THEN SWAP NEXT    ( t s surf )
  ROT ROT SWAP LIGHT-SAMPLE ;
: NODE-LIGHT ( node -- light | -1 ) \ of one of the faces in its plane
  DUP 14 + W@ /SURF * SURFS +  SWAP 16 + W@ FOR
    DUP FACE-LIGHT DUP 0< 0= IF NIP R> DROP EXIT THEN DROP /SURF + NEXT DROP -1 ;
: RAY-LIGHT ( z1 z2 node -- light | -1 )
  DUP 0< IF 2DROP DROP -1 EXIT THEN
  18 * NODES + >R  R@ @ 14 * PLANES +    ( z1 z2 plane ; node )
  2 PICK OVER RAY-SIDE  ROT ROT OVER SWAP RAY-SIDE ROT SWAP        ( z1 z2 front back )
  OVER F0< OVER F0< = IF DROP F0< 2 AND R> + 4 + SW@ RECURSE EXIT THEN
  OVER F0< 2 AND >R  OVER SWAP F- F/     ( z1 z2 part ; node side )
  OVER 3 PICK F- F* 2 PICK F+  ROT OVER  ( z2 mid z1 mid )
  R> R@ OVER >R + 4 + SW@ RECURSE        ( z2 mid light )
  DUP 0< 0= IF NIP NIP R> R> 2DROP EXIT THEN DROP
  DUP RAY 8 + !  R> R@ SWAP >R NODE-LIGHT
  DUP 0< 0= IF NIP NIP R> R> 2DROP EXIT THEN DROP
  SWAP  R> 2 XOR R> + 4 + SW@ RECURSE ;
: LIGHT-AT ( point -- light )
  DUP RAY V>V  8 + @ DUP F# 2048 F- 0 RAY-LIGHT 0 MAX ;

: DRAW-MDL ( -- )
  MODEL @ M.SIZE @ >R
  IT-TURNED V@ ROT FNEGATE ROT ROT BOX V!  BOX ANGLE-VECTORS      \ up is the other way than for the eye
  FORWARD R@ @ STANCE V*  ASIDE R@ 4 + @ FNEGATE STANCE 10 + V*  ALOFT R@ 8 + @ STANCE 20 + V*
  FORWARD R@ C + @ IT-AT STANCE 30 + V*+  ASIDE R@ 10 + @ FNEGATE STANCE 30 + DUP V*+
  ALOFT R> 14 + @ STANCE 30 + DUP V*+  PLACE-IT
  IT-AT LIGHT-AT IT-LIGHT @ MAX  #LIT @ FOR  R@ 1- 4 * LIT-BY + @      ( light source )
    DUP L.AT IT-AT BOX V-  L.RADIUS @ BOX VLENGTH F- F>S 0 MAX + NEXT
  DUP 80 MIN C0 SWAP - MIN  MODEL @ M.FLAGS @ 100 AND IF DROP 100 THEN  A3 * 7 RSHIFT    \ FF/C8 of it
  IT-TURNED 4 + @ F# 0.0444444 F* F>S F AND /TONES * SHADES + SWAP SCRATCH TONES
  IT-SKIN @ DUP MODEL @ M.#SKINS @ U< AND 4 * MODEL @ M.SKINS @ + @ USE  SHADED
  IT-FRAME @ DUP MODEL @ M.#FRAMES @ U< AND 10 * MODEL @ M.FRAMES @ +            ( frame )
  NOW @ OVER 4 + @ F/ F>S OVER @ U/MOD DROP OVER C + @ * SWAP 8 + @ +            ( vertices )
  MODEL @ M.#POINTS @ 20 * FRESH DUP MESH >R
  MODEL @ M.POINTS @ SWAP MODEL @ M.#POINTS @ SCRATCH R> POSE
  MODEL @ M.INDICES @ MODEL @ M.#INDICES @ BATCH ;

: DRAW-PART ( -- )
  IT-AT SHIFTED V>V  EYE IT-AT VIEWPOINT V-  IT-FRAME @ OTHER-FRAME !
  MODEL @ M.PARTS @ DUP WORLD @ = 0= DUP >R IF >BSP ELSE DROP THEN
  MODEL @ M.SUB @ DUP 38 + @ /SURF * SURFS + SWAP 3C + @ FOR
    VIEWPOINT OVER FACING? IF DUP SHOW-FACE THEN /SURF + NEXT DROP
  1.0 0 0 STANCE V!  0 1.0 0 STANCE 10 + V!  0 0 1.0 STANCE 20 + V!  IT-AT STANCE 30 + V>V
  PLACE-IT DRAW-FACES  R> IF WORLD @ >BSP THEN ;

CREATE QUAD 0 , 1 , 2 , 0 , 2 , 3 ,
VECTOR CORNER-AT
: SPR-CORNER ( to right up u v -- to' )
  >R >R  S>F ALOFT SWAP IT-AT CORNER-AT V*+  S>F ASIDE SWAP CORNER-AT CORNER-AT V*+
  CORNER-AT V@ R> S>F R> S>F 0 0 -1 8 PICK VERTEX! NIP ;
: DRAW-SPR ( -- )
  MODEL @ M.FLAGS @ 3 = IF IT-TURNED ANGLE-VECTORS ELSE V-RIGHT ASIDE V>V V-UP ALOFT V>V THEN
  VIEWED PLACE  1 BACKS 1 HOLES SHADED
  IT-FRAME @ DUP MODEL @ M.#FRAMES @ U< AND 8 * MODEL @ M.FRAMES @ +  DUP @ USE  4 + @ >R
  80 FRESH DUP MESH                      ( to ; left up width height )
  R@ @                R@ 4 + @ R@ C + @ -  0 1 SPR-CORNER
  R@ @                R@ 4 + @             0 0 SPR-CORNER
  R@ @ R@ 8 + @ +     R@ 4 + @             1 0 SPR-CORNER
  R@ @ R@ 8 + @ +     R@ 4 + @ R> C + @ -  1 1 SPR-CORNER DROP
  18 FRESH QUAD OVER 18 COPIED 6 BATCH  0 BACKS 0 HOLES ;
: DRAW-IT  ( model -- )
  DUP 0= IF DROP EXIT THEN  MODEL !  IT-HIDDEN? IF EXIT THEN
  MODEL @ M.KIND @ DUP 0= IF DROP DRAW-PART EXIT THEN  1 = IF DRAW-MDL ELSE DRAW-SPR THEN ;

\ --- dots: sparks, smoke, blood ---
0 3 CELLS: P.AT  3 CELLS: P.SPEED  CELL: P.DIES CELL: P.RAMP CELL: P.INK CELL: P.KIND CONSTANT /DOT
800 CONSTANT MANY
MANY 1+ /DOT * TABLE DOTS   VARIABLE #DOTS
0 CONSTANT STAYS-PUT  1 CONSTANT FALLS  2 CONSTANT BURNS  3 CONSTANT BURSTS  4 CONSTANT BURSTS2
5 CONSTANT SPLATS  6 CONSTANT SPLATS2    \ kinds
CREATE RAMP1 RAW 6F 6D 6B 69 67 65 63 61 ;       \ the colors of fire as it dies
CREATE RAMP2 RAW 6F 6E 6D 6C 6B 6A 68 66 ;
CREATE RAMP3 RAW 6D 6B 06 05 04 03 ;
VARIABLE SEED
: RND      ( n -- 0..n-1 ) SEED @ 41C64E6D * 3039 + DUP SEED !  10 RSHIFT SWAP U/MOD DROP ;
: RNDF     ( -- f ) 8000 RND S>F F# 32767 F/ ;                  \ 0 to 1.0
: NEW-DOT  ( seconds kind -- dot ) \ the last place is for those that are too many
  #DOTS @ DUP MANY < IF 1 #DOTS +! THEN /DOT * DOTS + >R
  R@ /DOT 0 FILL  R@ P.KIND !  NOW @ F+ R@ P.DIES !  R> ;
: SPREAD   ( vector n half to -- ) \ each of the 3 and a random part: 0..n-1 less half
  3 FOR 3 PICK @  3 PICK RND 3 PICK - S>F F+ OVER !  4 + >R >R >R 4 + R> R> R> NEXT 2DROP 2DROP ;
VECTOR ZERO-VECTOR
: BURST    ( at -- ) \ a rocket explodes
  400 FOR  5 S>F R@ 1 AND IF BURSTS ELSE BURSTS2 THEN NEW-DOT
    6F OVER P.INK !  4 RND S>F OVER P.RAMP !
    2DUP P.AT 20 10 ROT SPREAD  ZERO-VECTOR 200 100 3 PICK P.SPEED SPREAD DROP NEXT DROP ;
: SPLAT    ( at -- ) \ a tarbaby
  400 FOR  1.0 9 RND 8 AND S>F F# 0.05 F* F+ R@ 1 AND IF SPLATS ELSE SPLATS2 THEN NEW-DOT
    6 RND R@ 1 AND IF 42 ELSE 96 THEN + OVER P.INK !
    2DUP P.AT 20 10 ROT SPREAD  ZERO-VECTOR 200 100 3 PICK P.SPEED SPREAD DROP NEXT DROP ;
: SPRAY    ( at dir color n -- )
  DUP 400 = IF 2DROP DROP BURST EXIT THEN
  FOR  5 RND S>F F# 0.1 F* FALLS NEW-DOT           ( at dir color dot )
    OVER F8 AND 8 RND + OVER P.INK !
    3 PICK OVER P.AT 10 8 ROT SPREAD  2 PICK F# 15 2 PICK P.SPEED V* DROP NEXT 2DROP DROP ;
: OUTWARD  ( dot x y z -- ) \ its speed: that way, 32 to 71 (hex) a second
  3 PICK P.SPEED V!  P.SPEED DUP VUNIT DROP DUP 40 RND 32 + S>F ROT V* ;
: LAVA-SPLASH ( at -- )
  400 FOR  20 RND S>F F# 0.02 F* F# 2 F+ FALLS NEW-DOT  8 RND E0 + OVER P.INK !   ( at dot )
    R@ 1- 1F AND 10 - 8 * 8 RND + S>F  R@ 1- 5 RSHIFT 10 - 8 * 8 RND + S>F        ( at dot x y )
    3 PICK @ 2 PICK F+  4 PICK 4 + @ 2 PICK F+  5 PICK 8 + @ 40 RND S>F F+  5 PICK P.AT V!
    F# 256 OUTWARD NEXT DROP ;
: TELEPORT-SPLASH ( at -- ) \ 8 x 8 x 0E, 4 apart
  380 FOR  8 RND S>F F# 0.02 F* F# 0.2 F+ FALLS NEW-DOT  8 RND 7 + OVER P.INK !
    R@ 1- 7 AND 4 * 10 -  R@ 1- 3 RSHIFT 7 AND 4 * 10 -  R@ 1- 6 RSHIFT 4 * 18 -  ( at dot i j k )
    4 PICK @ 3 PICK 4 RND + S>F F+  5 PICK 4 + @ 3 PICK 4 RND + S>F F+  6 PICK 8 + @ 3 PICK 4 RND + S>F F+
    6 PICK P.AT V!  S>F >R SWAP S>F SWAP S>F SWAP R> OUTWARD NEXT DROP ;
VECTOR TRAIL-AT   VECTOR TRAIL-BY   VARIABLE TRACERS
: TRACER   ( color -- ) \ a dot to the left and the next to the right
  F# 0.5 STAYS-PUT NEW-DOT  TRACERS @ 4 AND 2* ROT + OVER P.INK !  1 TRACERS +!
  TRAIL-AT OVER P.AT V>V
  TRAIL-BY 4 + @ F# 30 F* TRAIL-BY @ F# -30 F*  TRACERS @ 1 AND 0= IF FNEGATE SWAP FNEGATE SWAP THEN
  0 3 PICK P.SPEED V! DROP ;
: PUFF     ( n half ink ramp seconds kind -- )
  NEW-DOT >R  S>F R@ P.RAMP !  R@ P.INK !  TRAIL-AT ROT ROT R> P.AT SPREAD ;
: TRAIL    ( from to kind -- ) \ 0 rocket 1 grenade 2 blood 3 5 tracers 4 a little blood 6 the one of vores
  >R OVER TRAIL-BY V-  TRAIL-AT V>V  R> DUP 4 = IF F# 6 ELSE F# 3 THEN
  TRAIL-BY VUNIT SWAP F/ CEIL 40 MIN FOR ( kind )
    DUP 2 < IF 6 3 4 RND 3 PICK 2* + DUP RAMP3 + C@ SWAP F# 2 BURNS PUFF THEN
    DUP 2 = OVER 4 = OR IF 6 3 4 RND 43 + 0 F# 2 FALLS PUFF THEN
    DUP 3 = IF 34 TRACER THEN  DUP 5 = IF E6 TRACER THEN
    DUP 6 = IF 10 8 4 RND 98 + 0 F# 0.3 STAYS-PUT PUFF THEN
    TRAIL-AT TRAIL-BY TRAIL-AT V+ NEXT DROP ;

: FASTER   ( dot part -- ) SWAP P.SPEED SWAP OVER DUP V*+ ;         \ by this part of its speed
: COOL     ( dot rate ramp length -- ) \ the next color, or the end of it
  S>F >R >R  STEP-TIME @ F* OVER P.RAMP @ F+  R> OVER F>S + C@      ( dot ramp' ink )
  OVER R> F< IF 2 PICK P.INK ! SWAP P.RAMP ! ELSE 2DROP 0 SWAP P.DIES ! THEN ;
: FALL     ( dot sign -- ) \ a 20th of what falls on people
  STEP-TIME @ F* F# 40 F* SWAP P.SPEED 8 + +F! ;
: MOVE-DOT ( dot -- )
  DUP P.SPEED STEP-TIME @ 2 PICK P.AT DUP V*+
  DUP P.KIND @ DUP 0= IF 2DROP EXIT THEN
  DUP BURNS = IF DROP DUP F# 5 RAMP3 6 COOL 1.0 FALL EXIT THEN
  DUP BURSTS = IF OVER F# 10 RAMP1 8 COOL  OVER STEP-TIME @ F# 4 F* FASTER THEN
  DUP BURSTS2 = IF OVER F# 15 RAMP2 8 COOL  OVER STEP-TIME @ FNEGATE FASTER THEN
  DUP SPLATS = IF OVER STEP-TIME @ F# 4 F* FASTER THEN
  SPLATS2 = IF DUP P.SPEED 8 + @ OVER STEP-TIME @ F# -4 F* FASTER OVER P.SPEED 8 + ! THEN
  F# -1 FALL ;
: MOVE-DOTS ( -- )
  #DOTS @ FOR R@ 1- /DOT * DOTS +
    DUP P.DIES @ NOW @ F< IF
      #DOTS @ 1- DUP #DOTS ! /DOT * DOTS + SWAP /DOT COPIED     \ the last one takes its place
    ELSE MOVE-DOT THEN NEXT ;
VARIABLE DOT-IMAGE   VARIABLE COUNTED    \ a round dot; indices 0 1 2 .., for all dots
CREATE ROUND RAW 06 0F 0F 06 ;
: DOTS-INIT ( -- ) \ in the arena
  8 8 1 10 NEW-IMAGE DOT-IMAGE !  0 DOT-IMAGE @ LEVEL NIP NIP 40 FOR    ( a line )
    R@ 1- 8 U/MOD  DUP 4 < IF DUP ROUND + C@ 2 PICK RSHIFT 1 AND ELSE 0 THEN IF -1 ELSE FFFFFF THEN
    ROT 4 * ROT 3 PICK * + 3 PICK + ! NEXT 2DROP
  MANY C * ROOM-FOR DUP COUNTED !  MANY 3 * FOR R@ 1- DUP 4 * 2 PICK + ! NEXT DROP ;
44 TABLE DOT-VIEW                        \ the eye, where it looks, the sides of a dot's triangle; colors
\ ( dots n view to -- ) 3 vertices for each. It is larger far away: from 20 on by .004 a unit:
\ add x3,x20,x22; ldp w2,w1,[x23],#8; ldp w0,w22,[x23],#8; add x0,x20,x0; add x2,x20,x2;
\ ldp q16,q17,[x2]; ldp q18,q19,[x2,#20]; ldr w4,[x2,#40]; add x4,x20,x4; fmov s20,#20.0;
\ fmov s21,#1.0; fmov s22,#4.0; mov w5,#3E8; ucvtf s23,w5; fdiv s22,s22,s23; 1: ldr q0,[x0];
\ mov v0.s[3],wzr; fsub v4.4s,v0.4s,v16.4s; fmul v4.4s,v4.4s,v17.4s; faddp v4.4s,v4.4s,v4.4s;
\ faddp s5,v4.2s; fmadd s6,s5,s22,s21; fcmp s5,s20; fcsel s5,s21,s6,lt;
\ fmul v6.4s,v18.4s,v5.s[0]; fmul v7.4s,v19.4s,v5.s[0]; fadd v6.4s,v6.4s,v0.4s;
\ fadd v7.4s,v7.4s,v0.4s; mov v6.s[3],v21.s[0]; fmov w6,s21; ldr w5,[x0,#20];
\ ldr w5,[x4,w5,uxtw #2]; str q0,[x3],#10; stp wzr,wzr,[x3],#8; stp wzr,w5,[x3],#8;
\ str q6,[x3],#10; stp wzr,wzr,[x3],#8; stp wzr,w5,[x3],#8; str q7,[x3],#10; stp w6,wzr,[x3],#8;
\ stp wzr,w5,[x3],#8; add x0,x0,#28; subs w1,w1,#1; b.ne 1b
CODE DOT-MESH
  8B160283 28C106E2 28C15AE0 8B000280 8B020282 AD404450 AD414C52 B9404044 8B040284 1E269014
  1E2E1015 1E221016 52807D05 1E2300B7 1E371AD6 3DC00000 4E1C1FE0 4EB0D404 6E31DC84 6E24D484
  7E30D885 1F1654A6 1E3420A0 1E26BEA5 4F859246 4F859267 4E20D4C6 4E20D4E7 6E1C06A6 1E2602A6
  B9402005 B8655885 3C810460 28817C7F 2881147F 3C810466 28817C7F 2881147F 3C810467 28817C66
  2881147F 9100A000 71000421 54FFFC81 ;
: DRAW-DOTS ( -- )
  #DOTS @ DUP 0= IF DROP EXIT THEN
  EYE DOT-VIEW V>V  V-AHEAD DOT-VIEW 10 + V>V  SOLID DOT-VIEW 40 + !
  V-UP F# 1.5 DOT-VIEW 20 + V*  V-RIGHT F# 1.5 DOT-VIEW 30 + V*
  DOTS OVER DOT-VIEW 3 PICK 60 * FRESH DUP MESH DOT-MESH
  VIEWED PLACE  2 DEPTH 1 BLEND 1 BACKS SHADED DOT-IMAGE @ USE
  COUNTED @ SWAP 3 * BATCH  1 DEPTH 0 BLEND 0 BACKS ;
