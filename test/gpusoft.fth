\ gpusoft.fth: in place of forth/gpu.fth for tests off the phone, as gpulist.fth, but it draws: it reads what webgl.fth tells the
\ GPU, registers and packets, and draws at once with glslcpu.fth into the same memory: points, lines, triangles, indices, attributes of
\ floats, textures (level 0 only), depth, stencil, blending, culling, a box, colors that are masked; what it does not do it says once. Two parts: this before glsl*.fth, the second after glslcpu.fth and webgl.fth; then
\ GLSL-ALONE hides that part with the others
HEX
10000 BUFFER SOFT-REGS   : SOFT-REG. ( r -- a ) 3FFF AND 2 LSHIFT SOFT-REGS + ;
VARIABLE SOFT-LEFT   VARIABLE SOFT-REG'   VARIABLE SOFT-CMD   40 BUFFER SOFT-PKT   VARIABLE SOFT-PKT#   VARIABLE 'SOFT-PACKET
: SOFT-NOTHING ;   ' SOFT-NOTHING 'SOFT-PACKET !
: >GPU ( n -- )                      \ type 0: registers from SOFT-REG' on; type 3: a command, its first 10 cells kept
  SOFT-LEFT @ 0= IF  DUP 10 RSHIFT 3FFF AND 1+ SOFT-LEFT !  DUP C0000000 AND IF 8 RSHIFT FF AND SOFT-CMD ! 0 SOFT-PKT# ! ELSE FFFF AND SOFT-REG' ! -1 SOFT-CMD ! THEN EXIT THEN
  -1 SOFT-LEFT +!  SOFT-CMD @ 0< IF SOFT-REG' @ SOFT-REG. ! 1 SOFT-REG' +! EXIT THEN
  SOFT-PKT# @ 10 < IF SOFT-PKT# @ 2 LSHIFT SOFT-PKT + ! ELSE DROP THEN  1 SOFT-PKT# +!  SOFT-LEFT @ 0= IF 'SOFT-PACKET @ EXECUTE THEN ;
: GPU-REGS  ( n register -- ) SWAP 1- 10 LSHIFT OR >GPU ;
: GPU-CMD   ( n command -- ) 8 LSHIFT SWAP 1- 10 LSHIFT OR C0000000 OR >GPU ;
: GPU-AT    ( a -- ) ORIGIN + >GPU ;
: GPU-ROOM ; : STILL     ( -- ) 1 26 GPU-CMD 0 >GPU ;
: GPU-SAY   ( n register -- ) 1 SWAP GPU-REGS >GPU ;
: SAY-ALL   ( a n -- ) FOR DUP 4 + @ OVER @ GPU-SAY 8 + NEXT DROP ;
: CELLS>GPU ( a n -- ) FOR DUP @ >GPU 4 + NEXT DROP ;
VARIABLE PIXELS 19 PIXELS ! VARIABLE DEEP 0 DEEP ! CREATE DEPTH-MODES 0 , 80000036 , 80000032 ,
8100000 CONSTANT ARENA' VARIABLE ARENA> ARENA' ARENA> !
: ROOM-FOR ARENA> @ SWAP 3F + -40 AND ARENA> +! ;
: .PIXELS 28 + ; : IMAGE 2DROP 2DROP 80 ROOM-FOR DUP 80 ERASE DUP 40 + OVER .PIXELS ! ;
: GPU-GO ; : RING-ROOM? -1 ; VARIABLE NOTE' : GPU-NOTE NOTE' ; VARIABLE FENCE# : FENCE 1 FENCE# +! FENCE# @ NOTE' ! ; : GPU-IDLE? -1 ;
VARIABLE STRANGER VARIABLE OPENED# VARIABLE BROAD VARIABLE HIGH : CANVAS HIGH ! BROAD ! ;
A000000 CONSTANT WIDE-ROOM 2000000 CONSTANT WIDE-ROOM#
CODE POUR 2A1603E2 28C102E1 B84046F6 8B000280 8B010281 71010042 54000103 AD400400 AD410C02 91010000 AD000420 AD010C22 91010021 17FFFFF8 31010042 540000A0 38401403 38001423 71000442 54FFFFA1 ;

\ --- after glslcpu.fth, glslgpu.fth and webgl.fth ---
HEX
VARIABLE NOTED
: NOTE     ( a u bit -- ) DUP NOTED @ AND IF DROP 2DROP EXIT THEN NOTED @ OR NOTED ! ." GPUSOFT: " TYPE CR ;
: R@REG    ( r -- n ) SOFT-REG. @ ;
: SOFT-TARGET ( -- )
  -1 CLIPPED !  CE0 R@REG DUP FFFF AND WIDE ! 10 RSHIFT HIGH !  20A6 R@REG ORIGIN - TARGET !  20A5 R@REG C RSHIFT PITCH !
  2008 R@REG 2009 R@REG F- F>N  200A R@REG 200B R@REG F- F>N  2009 R@REG 40000000 F* F>N  200B R@REG 40000000 F* F>N  VIEW 4!
  209D R@REG DUP FFFF AND SWAP 10 RSHIFT  209C R@REG DUP FFFF AND 1+ SWAP 10 RSHIFT 1+  BOX 4!
  20A4 R@REG 18 RSHIFT F AND COLMASK !  2101 R@REG DUP 4 RSHIFT 7 AND ZFUNC !  DUP 4 AND ZWRITE !  2 AND
  2103 R@REG -4 AND DUP IF ORIGIN - THEN DUP DEPTHS !  0= 0= 2104 R@REG 5 LSHIFT 2 RSHIFT PITCH @ = AND  DUP >R AND DEPTH? !  -1 Z24 !
  2106 R@REG R> AND STENCIL !  210B R@REG SREFS !  210C R@REG SREFS 4 + !
  20A8 R@REG BLEND !  4 FOR 4 R@ - DUP 2* 20F1 + R@REG SWAP 2 LSHIFT RGBAS 20 + + ! NEXT
  2078 R@REG DUP 3 AND CULL !  4 AND 0= 0= CCW ! ;
: SOFT-UNITS ( -- )                  \ images of webgl.fth, as GLSL-IMAGE got them, for glslcpu.fth
  10 FOR R@ 1- DUP SEEN. @ SWAP UNIT. >R  R@ 20 ERASE  ?DUP IF
    DUP 10 + @ ORIGIN - R@ !  DUP 4 + @ DUP 7FFF AND R@ 4 + !  F RSHIFT 7FFF AND R@ 8 + !  DUP 8 + @ 9 RSHIFT R@ 18 + !
    DUP C + @ 3FFFF AND C LSHIFT R@ 1C + !  DUP 20 + @ DUP 5 RSHIFT 7 AND R@ 10 + !  DUP 8 RSHIFT 7 AND R@ 14 + !                     ( image sampler )
    DUP 1 RSHIFT 1 AND  OVER 2 RSHIFT 2 AND OR  SWAP 1 AND 3 LSHIFT OR  OVER 24 + @ 2000 AND 0= 4 AND OR  8000 OR
    OVER @ C RSHIFT F0 AND OR  SWAP @ FFF0 AND 10 LSHIFT OR R@ C + !  THEN R> DROP NEXT ;
: SOFT-ATTRS ( -- )                  \ attribute k: floats at a, stride, how many; others are not read
  10 FOR R@ 1- DUP SOURCE' SWAP ATTR.                                  ( source attr )
    OVER @ 0= IF NIP 0 SWAP ! ELSE
    OVER C + @ FFFF AND DUP 8 RSHIFT SWAP FF AND OVER 2 LSHIFT = OVER 1 5 WITHIN AND 0= IF DROP 0 S" only floats are read" 10 NOTE THEN
    OVER 8 + ! OVER 8 + @ OVER 4 + !  SWAP @ OVER 8 + @ 0= IF DROP 0 THEN SWAP !  THEN NEXT ;
: SOFT-PROGRAM ( -- c ) PG @ DUP 24 + @ 0= IF DUP CPU-PROGRAM DROP THEN ;
CREATE SOFT-MODES -1 , 0 , 1 , 3 , 4 , 6 , 5 , 2 , -1 , 0 ,         \ the GPU's kind of primitive to WebGL's mode
: SOFT-MODE ( n -- mode | -1 ) DUP 9 > IF DROP -1 ELSE 2 LSHIFT SOFT-MODES + @ THEN  DUP 0< IF S" an unknown primitive" 20 NOTE THEN ;
: SOFT-DRAW ( -- )
  SOFT-CMD @ 38 = 0= IF EXIT THEN  SOFT-PKT# @ DUP 3 = SWAP 6 = OR 0= IF S" a draw of another size" 40 NOTE EXIT THEN
  SOFT-PKT 4 + @ 1 > IF S" instances: only the first" 80 NOTE THEN
  SOFT-PKT @ 7F AND SOFT-MODE DUP 0< IF DROP EXIT THEN  SOFT-TARGET SOFT-ATTRS SOFT-UNITS
  SOFT-PKT# @ 6 = IF SOFT-PKT 10 + @ ORIGIN - SOFT-PKT @ A RSHIFT 3 AND 0 ELSE 0 0 FIRST' @ THEN  >R ISHIFT ! INDEXED ! R>
  SOFT-PKT 8 + @ SOFT-PROGRAM CPU-DRAW ;
' SOFT-DRAW 'SOFT-PACKET !
