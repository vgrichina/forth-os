\ glslgpu.fth: draws with the programs of glsl.fth on the phone's GPU. Needs forth/gpu.fth, glsla4.fth.
\   GLSL-GPU     ( -- )             first, after GPU-OPEN
\   GLSL-READY   ( p -- ok? )       puts the code of both shaders where the GPU sees it, once. 0: GLSL-LOG says why
\   GLSL-SOURCE  ( a bytes stride n type k -- )  attribute k: n numbers at a, stride bytes to those of the next vertex;
\                                   type as in WebGL, 1400 to 1403 and 1406, +10000: normalized
\   GLSL-EVERY   ( n k -- )         after it: attribute k goes on only every n instances
\   GLSL-IMAGE   ( image unit -- )  a picture made by IMAGE for a texture unit; 0: black. unit + 10: for samplerCube
\   GLSL-DRAW    ( mode first n p -- ok? )  mode as in WebGL; into the canvas of gpu.fth, row 0 is the lowest. 0: an attribute
\                                   has too few bytes for so many vertices, and nothing is drawn
\   For webgl.fth: GLSL-CHOOSE GLSL-ENOUGH? GLSL-CODE GLSL-INPUTS GLSL-GO, the parts of GLSL-DRAW
\   GLSL-ALONE   ( -- )             when all is loaded: hides the words that are for these files only
\ What a shader can reach: the SMMU shows the GPU only what GPU-VIEW of gpu.fth maps; code of ours has no loads or stores,
\ constants and registers are on the chip, and vertices are read from the bytes that GLSL-SOURCE got.
\ Registers are those of Mesa's fd4_program.c and fd4_emit.c (MIT license), a4xx.xml has their fields.
HEX  NATIVE-ON
100 BUFFER SOURCES'  : SOURCE' ( k -- a ) 4 LSHIFT SOURCES' + ;          \ address, bytes, bytes to the next, bytes that it reads, format, instances << 10
80 BUFFER BOUND      : SEEN.   ( unit -- a ) 2 LSHIFT BOUND + ;
VARIABLE NO-SOURCE   28 BUFFER NO-IMAGE   28 BUFFER NO-CUBE
VARIABLE 'GPU-ROOM   ' ROOM-FOR 'GPU-ROOM !      \ who gives memory that the GPU sees ( bytes -- a | 0 )
: GPU-MEMORY ( bytes -- a ) 'GPU-ROOM @ EXECUTE DUP 0= IF S" the GPU has no room" OOPS THEN ;
VARIABLE Y-DOWN   -1 Y-DOWN !        \ is row 0 of the target shown on top? For programs made from then on: gl_PointCoord
CREATE FORMATS 3001 , 2801 , 1002 , 1402 , 0 , 0 , 104 ,             \ VFMT4_8_SINT .. of one number, bytes; normalized: 4 more a byte
: FORMAT      ( n type -- x )
  DUP F AND 6 MIN 2 LSHIFT FORMATS + @  DUP 104 = 0= IF OVER 10000 AND IF DUP FF AND A LSHIFT + THEN THEN NIP
  2DUP FF AND * SWAP FF00 AND OR  SWAP 1- 8 LSHIFT + ;
: GLSL-SOURCE ( a bytes stride n type k -- ) SOURCE' >R  FORMAT  R@ C + !  R@ 8 + !  R@ 4 + !  R> ! ;
: GLSL-EVERY  ( n k -- ) SOURCE' C + >R  1FF MIN 10 LSHIFT R@ @ FFFF AND OR R> ! ;
: GLSL-IMAGE  ( image unit -- ) SEEN. ! ;
: GLSL-GPU    ( -- )                 \ after GPU-OPEN: nothing is bound
  SOURCES' 100 ERASE  BOUND 80 ERASE
  80 GPU-MEMORY DUP 80 ERASE DUP NO-SOURCE !  3F800000 OVER C + !  40 + FF000000 OVER !
  NO-IMAGE 28 ERASE  27006880 NO-IMAGE !  8001 NO-IMAGE 4 + !  4000 NO-IMAGE 8 + !  ORIGIN + NO-IMAGE 10 + !  A NO-IMAGE 20 + !  2010 NO-IMAGE 24 + !
  NO-IMAGE NO-CUBE 28 MOVE  47006880 NO-CUBE !  40000 NO-CUBE C + ! ;                          \ all six sides at one place

\ --- once for a program: its cells 30 and 34 say where the list of registers is, 38 and 3C where the code is ---
VARIABLE PG   VARIABLE V'   VARIABLE F'   VARIABLE TOTAL   VARIABLE RUNS   VARIABLE RUN>   VARIABLE FAR
80 BUFFER RUN-LIST                   \ varyings that follow each other in registers and at their place: bits, place
: RUN.     ( i -- a ) 3 LSHIFT RUN-LIST + ;
: REG,     ( n register -- ) KEEP, KEEP, ;                             \ for SAY-ALL
: UPLOAD   ( m -- a )
  DUP 4 + @ 80 * DUP GPU-MEMORY
  SWAP >R SWAP @ OVER R> MOVE ;
: FROM-VS  ( i -- r )                \ the register that a varying comes from; gl_PointCoord has none
  DUP PG @ 4 + @ 18 + @ < IF 2 LSHIFT PG @ 20 + @ + @ 2 LSHIFT 6C + V' @ + @ ELSE DROP FC THEN DUP FC = IF DROP V' @ 64 + @ THEN ;
: RUNS!    ( -- )
  0 RUNS !  0 BEGIN DUP TOTAL @ < WHILE                                ( i )
    DUP FROM-VS  1 BEGIN DUP 4 < 3 PICK 2 PICK + TOTAL @ < AND IF 2 PICK OVER + FROM-VS 2 PICK 2 PICK + = ELSE 0 THEN WHILE 1+ REPEAT
    RUNS @ 10 < 0= IF S" too many varyings" OOPS THEN                  ( i r n )
    SWAP OVER 1 SWAP LSHIFT 1- 9 LSHIFT OR  RUNS @ RUN. !  OVER 8 + RUNS @ RUN. 4 + !  1 RUNS +!  + REPEAT DROP ;
: RUN@     ( i field -- n ) OVER RUNS @ < IF SWAP RUN. + @ ELSE 2DROP 0 THEN ;
: IF-F?    ( flag -- f ) F' @ 1C + @ AND ;                            \ does the pixels' shader want this? see CHIP. in glsla4.fth
: FED#     ( m -- n ) 0 10 FOR OVER 16C + R@ 1- 2 LSHIFT + @ FC = 0= IF 1+ THEN NEXT NIP ;     \ how many attributes it reads
: PLACED?  ( i -- n )                \ of 10 varyings, two bits each: the last two of all are x and y in a point
  0 2 FOR TOTAL @ R@ -  DUP 4 RSHIFT 3 PICK = IF F AND 2*  3 R@ - DUP 2 = Y-DOWN @ 0= AND - SWAP LSHIFT OR ELSE DROP THEN NEXT NIP ;
: F-UNITS  ( -- n ) F' @ 4 + @ ;     : V-UNITS ( -- n ) V' @ 4 + @ ;   \ of 10 instructions
: F-ON     ( -- n ) F-UNITS DUP 40 > IF DROP 0 THEN ;                 \ the chip holds 40 of both; 0: it reads them from memory
: V-ON     ( -- n ) V-UNITS DUP F-ON + 40 > IF DROP 0 THEN ;
: REGISTERS, ( -- )
  V-ON 18 LSHIFT 10042 OR 23C5 REG,  40 F-ON - FAR !        \ constants: 42 times 4 rows for vertices, 3E for pixels
  F-ON 18 LSHIFT 1423E OR FAR @ 11 LSHIFT OR 23C6 REG,
  FAR @ 11 LSHIFT 4200 OR DUP 23C7 REG, DUP 23C8 REG, 23C9 REG,
  FAR @ 19 LSHIFT 420000 OR DUP 22EA REG, DUP 230D REG, DUP 2334 REG, 235B REG,
  7F  V-ON IF 80 OR THEN  F-ON IF 100 OR THEN  V-ON 0= F-ON 0= OR 0= IF 400 OR THEN 22C1 REG,
  V-UNITS 22E5 REG,  F-UNITS 22EF REG,  0 22E0 REG,
  FFC00010 2070 REG,  10 2071 REG,                                      \ points: 1 to FFC wide
  3 23DB REG,  28000240 23C0 REG,
  2 IF-F? IF 6040100 ELSE FCFC0100 THEN 23C1 REG,
  4 IF-F? IF FFF3F008 ELSE FFF3F3F0 THEN 23C2 REG,
  V' @ 8 + @ A LSHIFT 200010 OR 22C4 REG,  V' @ FED# 1A LSHIFT 42 OR 22C5 REG,
  V' @ 64 + @ V' @ 68 + @ 8 LSHIFT OR RUNS @ 14 LSHIFT OR 22C6 REG,
  8 FOR R@ 1- DUP 2* DUP 0 RUN@ SWAP 1+ 0 RUN@ 10 LSHIFT OR SWAP 22C7 + REG, NEXT
  4 FOR R@ 1- 2 LSHIFT 0 4 FOR 8 LSHIFT OVER R@ 1- + 4 RUN@ OR NEXT  SWAP 2 RSHIFT 22D8 + REG, NEXT
  F' @ 8 + @ A LSHIFT 640012 OR 22E8 REG,
  8010003E 2 IF-F? IF 200000 OR THEN 4 IF-F? IF 80000 OR THEN 22E9 REG,
  1000 2 IF-F? IF F OR THEN 4 IF-F? IF 20 OR THEN 20A3 REG,
  TOTAL @ 42001000 OR V' @ 68 + @ FC = 0= IF 200 OR THEN 2140 REG,  TOTAL @ DUP 8 LSHIFT SWAP 10 LSHIFT OR 2141 REG,
  8 FOR 0 2142 R@ + 1- REG,  10 IF-F? IF R@ 1- PLACED? ELSE 0 THEN 214A R@ + 1- REG, NEXT
  TOTAL @ F + 4 RSHIFT DUP 1 > IF 1+ -2 AND THEN 2000000 OR V' @ 68 + @ FC = 0= IF 4000000 OR THEN 21C4 REG, ;
: READIED  ( -- )
  PG @ @ A4-SHADER V' !  PG @ 4 + @ A4-SHADER F' !
  PG @ 4 + @ 18 + @ 10 IF-F? IF 2 + THEN 1 MAX DUP 20 > IF S" too many varyings" OOPS THEN TOTAL !
  RUNS!  V' @ UPLOAD PG @ 38 + !  F' @ UPLOAD PG @ 3C + !
  KEPT> @ PG @ 30 + !  REGISTERS,  KEPT> @ PG @ 30 + @ - 3 RSHIFT PG @ 34 + ! ;
: GLSL-READY ( p -- ok? )
  PG !  0 MESSAGE# !  PG @ 34 + @ IF -1 EXIT THEN         \ 34 is the last that READIED sets; what it took is at 38 3C
  ['] READIED CATCH DUP IF DUP 11 = 0= IF THROW THEN  OOPS-A @ OOPS-U @ MESSAGE+ THEN 0= ;

\ --- each time ---
: CODE'     ( a units kind register -- ) \ where it is, and into the chip if it has room
  3 PICK ORIGIN + SWAP GPU-SAY  OVER IF 2 30 GPU-CMD  SWAP 16 LSHIFT OR >GPU  GPU-AT ELSE 2DROP DROP THEN ;
VARIABLE M'
: CONSTANTS' ( map m uniforms block -- )      \ uniforms, then the numbers that the code needs
  2 PICK M' !  M' @ C + @ 0= IF 2DROP 2DROP EXIT THEN
  M' @ C + @ DUP 4 * 2 + 30 GPU-CMD  16 LSHIFT OR >GPU  1 >GPU         ( map m uniforms )
  NIP TUCK FOR DUP @ PG @ UNIFORM-AT @ >GPU 4 + NEXT DROP              ( uniforms )
  M' @ 10 + @ M' @ 14 + @ FOR DUP @ >GPU 4 + NEXT DROP
  M' @ C + @ 4 * SWAP - M' @ 14 + @ - FOR 0 >GPU NEXT ;
VARIABLE FEEDS   40 BUFFER FEED      \ the attributes that it reads
: FEED.    ( i -- k ) 2 LSHIFT FEED + @ ;
: FED-REG  ( k -- r ) 2 LSHIFT 16C + V' @ + @ ;
: FEED!    ( -- )                    \ the chip wants one at least
  0 FEED !  0 FEEDS !  0 BEGIN DUP FED-REG FC = 0= IF DUP FEEDS @ 2 LSHIFT FEED + !  1 FEEDS +! THEN 1+ DUP 10 = UNTIL DROP  FEEDS @ 1 MAX FEEDS ! ;
: MORE     ( i bit -- bit | 0 ) SWAP 1+ FEEDS @ < AND ;
: EVERY    ( source -- n ) C + @ 10 RSHIFT ;     \ instances, or 0
: FETCH'   ( first i -- )            \ which bytes. A disabled attribute is 0 0 0 1
  DUP 80000 MORE SWAP FEED. SOURCE' >R
  R@ @ 0= IF F OR >GPU  NO-SOURCE @ GPU-AT  10 >GPU  DROP  1 >GPU ELSE
    R@ C + @ FF AND 1- OR  R@ 8 + @ 7 LSHIFT OR  R@ EVERY IF 100000 OR THEN >GPU  R@ EVERY IF DROP 0 ELSE R@ 8 + @ * THEN    ( offset )
    R@ @ OVER + GPU-AT  R@ 4 + @ SWAP - 0 MAX >GPU  R@ EVERY 1 MAX >GPU THEN  R> DROP ;
: DECODE'  ( i -- )                  \ into which registers
  DUP 40000000 MORE  SWAP FEED. DUP FED-REG DUP FC = IF DROP 0 THEN C LSHIFT  SWAP SOURCE' DUP @ IF C + @ ELSE DROP 410 THEN
  DUP FF00 AND 2 RSHIFT  SWAP FF AND 18 LSHIFT OR OR OR 2000001F OR >GPU ;
VARIABLE FIRST'
: FETCH''  ( i -- ) FIRST' @ SWAP FETCH' ;
: EACH-FEED ( cells register xt -- ) \ xt ( i -- )
  >R SWAP FEEDS @ * SWAP GPU-REGS  0 BEGIN DUP FEEDS @ < WHILE DUP R@ SWAP >R EXECUTE R> 1+ REPEAT DROP R> DROP ;
: GLSL-UNIT ( j -- unit )            \ of the fragment shader's sampler j; + 10: for a cube; -1: none
  2 LSHIFT 24 + F' @ + @ DUP 0< SWAP 2 LSHIFT PG @ 1C + @ + @ PG @ UNIFORM-AT @ F>N        ( cube? unit )
  DUP 10 U< IF SWAP 10 AND + ELSE 2DROP -1 THEN ;
: CUBE'?   ( j -- f ) 2 LSHIFT 24 + F' @ + @ 0< ;
: IMAGE'   ( j -- image )
  DUP GLSL-UNIT DUP 0< IF DROP 0 ELSE SEEN. @ THEN  ?DUP IF NIP ELSE CUBE'? IF NO-CUBE ELSE NO-IMAGE THEN THEN ;
: TEXTURES' ( -- )
  F' @ 20 + @ DUP 0= IF DROP EXIT THEN
  DUP 1+ -2 AND DUP 2* 2 + 30 GPU-CMD  DUP 16 LSHIFT 100000 OR >GPU 0 >GPU                   ( n pairs )
  0 BEGIN 2DUP > WHILE  DUP 3 PICK 1- MIN IMAGE' 20 + 2 CELLS>GPU 1+ REPEAT 2DROP            ( n )
  DUP 8 * 2 + 30 GPU-CMD  DUP 16 LSHIFT 100000 OR >GPU 1 >GPU  0 BEGIN 2DUP > WHILE DUP IMAGE' 8 CELLS>GPU 1+ REPEAT 2DROP ;
CREATE PRIMITIVES                    \ points lines loop strip; triangles strip fan
  9 , 2 , 7 , 3 , 4 , 6 , 5 ,
: HOLDS?   ( n source -- f )         \ has it n vertices?
  >R  R@ @ 0= IF R> 2DROP -1 EXIT THEN  R@ 4 + @ R@ C + @ FF AND - DUP 0< IF R> 2DROP DROP 0 EXIT THEN
  R> 8 + @ DUP IF U/MOD NIP > 0= ELSE 2DROP DROP -1 THEN ;
: GLSL-ENOUGH? ( first n instances -- f ) \ for indices: 0, the biggest + 1
  DUP 1000000 U< 0= IF 2DROP DROP 0 EXIT THEN  >R
  OVER OVER OR 1000000 U< 0= IF R> 2DROP DROP 0 EXIT THEN  + 1-  R> 1-
  -1 FEEDS @ FOR R@ 1- FEED. SOURCE'  DUP EVERY ?DUP IF 3 PICK SWAP / ELSE 3 PICK THEN SWAP HOLDS? AND NEXT NIP NIP ;
: GLSL-CHOOSE ( p -- )               \ with it, for all that follows
  PG !  PG @ @ 24 + @ V' !  PG @ 4 + @ 24 + @ F' !  FEED! ;
: GLSL-CODE ( -- )                   \ registers and code; the GPU has to be idle, see STILL
  PG @ 30 + @ PG @ 34 + @ SAY-ALL  PG @ 38 + @ V-ON 220000 22E1 CODE'  PG @ 3C + @ F-ON 320000 22EB CODE' ;
: GLSL-INPUTS ( first -- )
  FIRST' !  PG @ 18 + @ V' @ PG @ @ 14 + @ 200000 CONSTANTS'  PG @ 1C + @ F' @ PG @ 4 + @ 14 + @ 300000 CONSTANTS'  TEXTURES'
  5 2200 GPU-REGS  FEEDS @ DUP 1A LSHIFT OVER 14 LSHIFT OR SWAP 4 * OR A0000 OR >GPU  FCFC0081 >GPU 0 >GPU FC00 >GPU 0 >GPU
  1 228A ['] DECODE' EACH-FEED  4 220A ['] FETCH'' EACH-FEED ;
: PRIMITIVE ( mode -- n ) DUP 0= V' @ 68 + @ FC = 0= AND IF DROP 1 ELSE 7 U/MOD DROP 2 LSHIFT PRIMITIVES + @ THEN ;
: GLSL-GO  ( mode n instances -- ) 3 38 GPU-CMD  ROT PRIMITIVE 80 OR >GPU >GPU >GPU ;
\ A shader that may discard gets its depth test after it. If it also reads gl_FragCoord it has to be told the depth so early (Mesa's
\ FORCE_FRAGZ_TO_FS); without that the GPU stops for good
: GLSL-LATE ( -- n2101 n2073 ) 8 IF-F? IF 2 IF-F? IF 30000 C ELSE 10000 4 THEN ELSE 0 0 THEN ;
: GLSL-DRAW ( mode first n p -- ok? )
  GLSL-CHOOSE  DUP 0= IF 2DROP DROP -1 EXIT THEN
  2DUP 1 GLSL-ENOUGH? 0= IF 2DROP DROP 0 EXIT THEN  SWAP               ( mode n first )
  GPU-ROOM  STILL  0 E8A GPU-SAY 12 E8B GPU-SAY
  F' @ 64 + @ PIXELS @ 3F AND C LSHIFT OR 22F1 GPU-SAY
  GLSL-LATE 2073 GPU-SAY  DEEP @ 4 * DEPTH-MODES + @ OR 2101 GPU-SAY
  GLSL-CODE  GLSL-INPUTS  1 GLSL-GO  -1 ;
: FOR-ALL? ( entry -- f ) DUP 8 + C@ 7F AND 3 < IF DROP 0 EXIT THEN  9 + DUP S" GLSL-" SAME? OVER S" UNIFORM-AT" SAME? OR SWAP S" WG-" SAME? OR ;
: GLSL-ALONE ( -- )
  LATEST @ DUP @ BEGIN DUP BEFORE-GLSL = 0= WHILE DUP FOR-ALL? IF DUP ROT ! DUP THEN @ REPEAT SWAP !
  S" SEEN" FIND ?DUP IF 4 + @ EXECUTE -1 SWAP ! THEN ;              \ load.fth's FIND remembers names
NATIVE-OFF
