\ glsla4.fth: machine code for the shaders of glsl.fth, for an Adreno 4xx. No GPU is needed for that; glslgpu.fth draws.
\   A4-SHADER ( s -- m )    its code, made once; THROWs 11 as OOPS does if it is too big
\ The instruction set is ir3: words of 64 bits in seven categories. Encodings, delays and the marks (ss) (sy) (jp) (ei) are
\ as in Mesa 20.1, src/freedreno/ir3: instr-a3xx.h, ir3_delay.c, ir3_legalize.c (MIT license).
\ Steps: each operation becomes instructions that use as many registers as they like; instructions change places so that
\ fewer have to wait; registers are given out; nops and marks go in between. There is no load, store or call among the
\ instructions, so a shader reaches its registers, its constants and what its samplers show, and nothing else.
HEX  NATIVE-ON

\ --- tables, in the memory of the compiler, which is free then ---
: USES.    ( value -- a ) 1 RSHIFT 2 LSHIFT AREA @ + ;                 \ how many use it
: USER.    ( value -- a ) USES. 10000 + ;                              \ one who does; of a texture: which parts, a bit each
: HOME.    ( value -- a ) USES. 20000 + ;                              \ the operand where it is
: UNIT-SLOT ( reg -- a ) FFFF AND 2 RSHIFT 4 LSHIFT AREA @ + 30000 + ;
\ A gradient input spans several virtual groups. Its extra slots point
\ back to the first one so their scalar registers stay consecutive.
: UNIT.    ( reg -- a ) UNIT-SLOT DUP @ DUP 0< IF -1 XOR UNIT-SLOT NIP ELSE DROP THEN ;
: UNIT-PART ( reg -- n ) DUP UNIT-SLOT @ DUP 0< IF -1 XOR - ELSE DROP 3 AND THEN ;
: INSTR.   ( i -- a ) 5 LSHIFT AREA @ + 50000 + ;                      \ bits to, three from, more bits, how many to, flags
: ORDER.   ( i -- a ) 2 LSHIFT AREA @ + 90000 + ;
: AVAIL.   ( reg -- a ) FFFF AND 2 LSHIFT AREA @ + 98000 + ;                    \ since when it is there, 4 times, and who made it
: COPIES.  ( n -- a ) 3 LSHIFT AREA @ + B8000 + ;                      \ of constants: register, when
: LITERAL. ( n -- a ) 2 LSHIFT AREA @ + C0000 + ;
: REPEAT.  ( loop -- a ) 2 LSHIFT AREA @ + C4000 + ;
: BUSY.    ( r -- a ) 2 LSHIFT AREA @ + C6000 + ;                      \ until when
: WRITTEN. ( r -- a ) 2 LSHIFT AREA @ + C6400 + ;
: MARKS.   ( r -- a ) 2 LSHIFT AREA @ + C6800 + ;                      \ 1 wait with (ss) to read or write 2 to write 4 with (sy)
: GROUP.   ( i -- a ) 2 LSHIFT AREA @ + C6C00 + ;                      \ results, four each
: CODE.    ( i -- a ) 3 LSHIFT AREA @ + D0000 + ;

\ An operand: a register (4 * unit + part), or a number and flags: 1 constant, 2 immediate, 4 minus, 8 absolute as in the
\ instructions but 4 bits higher; then
: TUCK      ( a b -- b a b ) SWAP OVER ;
200000 CONSTANT NONE   100000 CONSTANT FIXED   500000 CONSTANT INDEXED \ a register of the chip; constant n + a0.x
FIXED F0 + CONSTANT HALF0   FIXED F4 + CONSTANT A0   FIXED F8 + CONSTANT P0
: REG?     ( s -- f ) 730000 AND 0= ;       : CONST?    ( s -- f ) 10000 AND ;     : SIGNED?   ( s -- f ) C0000 AND ;
VARIABLE SHADER'   VARIABLE CHIP   VARIABLE I>   VARIABLE UNIT>   VARIABLE FENCED   VARIABLE LITERALS   VARIABLE LOOP>
: NODE.    ( value -- a ) 1 RSHIFT 14 * SHADER' @ 8 + @ + ;
: OPERAND  ( value -- s ) DUP HOME. @ SWAP 1 AND 12 LSHIFT XOR ;
: NEW-REGS ( n -- reg )
  UNIT> @ 1FF0 UP-TO 2 LSHIFT
  OVER 3 + 2 RSHIFT DUP UNIT> +!
  1- ?DUP IF FOR DUP -1 XOR OVER R@ 2 LSHIFT + UNIT-SLOT ! NEXT THEN
  2DUP UNIT-SLOT !  -1 OVER UNIT. 8 + !  -1 OVER UNIT. C + !
  SWAP FOR -1 OVER R@ 1- + AVAIL. ! NEXT ;
: FIXED-REGS ( n r -- reg )          \ those that have something at the start
  OVER NEW-REGS TUCK UNIT. C + !  SWAP FOR 0 OVER R@ 1- + AVAIL. ! NEXT  -1 OVER UNIT. 4 + ! ;
: EMIT,    ( to s1 s2 s3 bits -- )
  I> @ 1FF0 UP-TO INSTR. >R  R@ !  R@ 10 + !  R@ C + !  R@ 8 + !  R@ 4 + !  0 R@ 14 + !  1 R@ 18 + !  FENCED @ R> 1C + !  1 I> +! ;
: OP,      ( s1 s2 s3 bits -- reg )
  >R >R >R >R  1 NEW-REGS  I> @ OVER UNIT. 4 + !  DUP R> R> R> R> EMIT, ;
: MOVE,    ( s to -- )               \ mov, or absneg.f if it has a sign
  SWAP DUP SIGNED? IF 40D00000 ELSE 20044000 THEN  NONE NONE ROT EMIT, ;
: COPY     ( s -- reg ) 1 NEW-REGS  I> @ OVER UNIT. 4 + !  DUP >R MOVE, R> ;
: IN-REG   ( s -- s ) \ no constant; a copy made a moment ago does
  DUP CONST? 0= IF EXIT THEN  DUP FFFF AND DUP COPIES.                 ( s n a )
  I> @ OVER 4 + @ - 40 U< 0= IF SWAP 10000 + COPY OVER !  I> @ OVER 4 + ! ELSE NIP THEN  @ SWAP C0000 AND OR ;
: BARE     ( s -- reg ) IN-REG DUP SIGNED? IF COPY THEN ;
: OP2      ( s1 s2 op -- reg )       \ op: number, and the condition of a comparison 100 times
  >R  2DUP AND CONST? IF IN-REG THEN  NONE  R@ FF AND 15 LSHIFT  R> 8 RSHIFT 10 LSHIFT OR 40100000 OR OP, ;
: OP1      ( s op -- reg ) NONE SWAP OP2 ;
: OP3      ( s1 s2 s3 op -- reg ) \ 7 mad.f32 9 sel.b32
  >R >R IN-REG R>  2 PICK OVER AND CONST? IF IN-REG THEN  R> 17 LSHIFT 60000000 + OP, ;
: MAD      ( a b c -- reg ) OVER CONST? IF >R SWAP R> THEN 7 OP3 ;
: OP4      ( s op -- reg ) >R IN-REG NONE NONE R> 15 LSHIFT 80100000 + OP, ;
: LITERAL' ( n -- s )                \ any 32 bits as a constant, behind the uniforms
  0 BEGIN DUP LITERALS @ < WHILE  2DUP LITERAL. @ = IF NIP SHADER' @ 14 + @ + 10000 + EXIT THEN 1+ REPEAT
  FF0 UP-TO TUCK LITERAL. !  1 LITERALS +!  SHADER' @ 14 + @ + FF0 UP-TO 10000 + ;

\ --- from operations to instructions ---
\ What we make, 200 bytes: 0 code 4 its length in 16 instructions 8 registers C constants, of 4 numbers 10 literals
\ 14 how many 18 instructions 1C flags: 1 textures or derivatives, 2 gl_FragCoord, 4 gl_FrontFacing, 8 discard, 10 gl_PointCoord
\ 20 how many samplers 24.. their uniforms, a cube +80000000  64 where the place or color is 68 point size  6C.. varyings, 16C.. attributes; or FC
: CHIP.    ( offset -- a ) CHIP @ + ;
: FLAG     ( n -- ) 1C CHIP. @ OR 1C CHIP. ! ;
VARIABLE ND   VARIABLE NV   VARIABLE A0-HAS   VARIABLE WAITING   VARIABLE STAGE'
: ARG      ( i -- s ) 2 LSHIFT ND @ + @ OPERAND ;
: HOME!    ( s -- ) NV @ HOME. ! ;
\ A product that only one sum needs is computed there
: FUSES?   ( -- f )
  NV @ USES. @ 1 = 0= IF 0 EXIT THEN  NV @ USER. @ NODE.  DUP @ 4 = 0= IF DROP 0 EXIT THEN
  DUP 4 + @ SWAP 8 + @  OVER 1 RSHIFT NV @ 1 RSHIFT = IF NIP ELSE DROP THEN  HOME. @ -1 = 0= ;
: SUM      ( -- reg )
  ND @ 4 + @ ND @ 8 + @  DUP HOME. @ -1 = IF SWAP THEN                 ( value value )
  OVER HOME. @ -1 = IF >R DUP NODE. DUP 4 + @ OPERAND ROT 1 AND 12 LSHIFT XOR  SWAP 8 + @ OPERAND  R> OPERAND MAD
  ELSE OPERAND SWAP OPERAND SWAP 0 OP2 THEN ;
: MOVABLE? ( value -- f ) \ computed for one user, who may say where to
  DUP 1 AND IF DROP 0 EXIT THEN  DUP USES. @ 1 = SWAP NODE. @ DUP 40 < SWAP 0 > AND AND ;
: INTO     ( value reg -- )
  OVER MOVABLE? IF  OVER HOME. @ UNIT. 4 + @ INSTR. 4 + OVER SWAP !  SWAP HOME. !
  ELSE SWAP OPERAND SWAP MOVE, THEN ;
: SINE     ( s op -- reg )           \ the chip wants an angle from -pi to pi
  >R  3E22F983 LITERAL' 3F000000 LITERAL' MAD  DUP 9 OP1 40000 OR 0 OP2  40C90FDB LITERAL' 40490FDB LITERAL' 40000 OR MAD  R> OP4 ;
: PLAIN    ( s -- s ) DUP SIGNED? IF COPY THEN ;
: SAMPLER# ( uniform -- j )
  0 BEGIN DUP 20 CHIP. @ < WHILE 2DUP 2 LSHIFT 24 + CHIP. @ = IF NIP EXIT THEN 1+ REPEAT
  DUP 10 < 0= IF S" too many textures" OOPS THEN  TUCK 2 LSHIFT 24 + CHIP. !  1 20 CHIP. +! ;
: PIXEL-ONLY ( -- ) STAGE' @ 0= IF S" no textures in vertex shaders here" OOPS THEN 1 FLAG ;
: SLOPE    ( op -- ) PIXEL-ONLY  >R 1 ARG BARE NONE NONE R> 16 LSHIFT A0001100 + OP, HOME!  1 I> @ 1- INSTR. 14 + ! ;
: TEX-MODE ( -- n ) ND @ 10 + @ 10 RSHIFT 3 AND ;
: CUBE-TEX? ( -- f ) ND @ 10 + @ 100000 AND ;
: TEX-ARGS ( -- a ) ND @ C + @ NODE. ;
: GRADIENT, ( group reg -- ) OVER 4 + @ OVER INTO  OVER 8 + @ OVER 1+ INTO
  CUBE-TEX? IF SWAP C + @ SWAP 2 + INTO ELSE 2DROP THEN ;
: SAMPLE,  ( -- )
  PIXEL-ONLY  ND @ 10 + @ >R
  TEX-MODE 3 = IF CUBE-TEX? IF A ELSE 8 THEN ELSE CUBE-TEX? IF 3 ELSE 2 THEN THEN DUP NEW-REGS
  ND @ 4 + @ OVER INTO  ND @ 8 + @ OVER 1+ INTO  CUBE-TEX? IF TEX-ARGS 4 + @ OVER 2 + INTO THEN
  TEX-MODE 3 = IF
    \ samgq reads derivatives starting four registers after the coordinates.
    CUBE-TEX? 0= IF 0 OVER 2 + INTO THEN  0 OVER 3 + INTO
    TEX-ARGS C + @ NODE. DUP 4 + @ NODE. 2 PICK 4 + GRADIENT,
    8 + @ NODE. OVER CUBE-TEX? IF 7 ELSE 6 THEN + GRADIENT,
  THEN
  4 NEW-REGS DUP HOME!  SWAP  NONE  3                                  ( n to reg lod op )
  TEX-MODE DUP 1 3 WITHIN IF >R 2DROP CUBE-TEX? IF TEX-ARGS 8 + @ OPERAND ELSE 3 ARG THEN BARE R> 3 +
  ELSE 3 = IF DROP 6 THEN THEN
  16 LSHIFT  NV @ USER. @ 8 LSHIFT OR  R@ 100000 AND 4 RSHIFT OR  A0001000 OR  NONE SWAP EMIT,
  I> @ 1- INSTR. >R  8 LSHIFT R@ 1C + +!  4 R@ 18 + !  R> R> DUP FFFF AND SWAP 100000 AND B LSHIFT OR SAMPLER# 2200000 * 1+ SWAP 14 + ! ;
: LOOK-UP  ( -- )                    \ a uniform whose number is computed; it was kept in its array
  1 FENCED !  ND @ 4 + @ A0-HAS @ = 0= IF  ND @ 4 + @ A0-HAS !
    HALF0 1 ARG PLAIN NONE NONE 20050000 EMIT,  A0 HALF0 NONE NONE 20110000 EMIT, THEN
  ND @ 10 + @ DUP FFF AND SWAP C RSHIFT 1F AND + INDEXED OR COPY HOME!  0 FENCED ! ;
: LABEL,   ( loop -- ) 1 FENCED !  NONE NONE NONE NONE 0 EMIT,  I> @ 1- INSTR.  SWAP OVER 14 + !  1001 SWAP 1C + !  0 FENCED !  -1 A0-HAS ! ;
\ Its form is the one that Mesa ends with, too (ir3.c, resolve_jumps: "br !p0.x, #2; jump" becomes one br p0.x back): the block of LABEL, and
\ the one after the branch are jump targets, (jp), and p0.x is there 6 instructions before.
: BACK,    ( -- )                    \ the end of a loop: new values for all PHIs at once, then back
  1 FENCED !  P0 1 ARG IN-REG 20000 NONE 42B50000 EMIT,  ND @ 10 + @ DUP >R
  BEGIN 2 + DUP NODE. @ #PHI = WHILE  DUP NODE. 8 + @ DUP NODE. DUP @ #PHI = SWAP 10 + @ R@ = AND   ( phi b f )
    IF OPERAND COPY ELSE OPERAND THEN OVER USER. ! REPEAT DROP
  R@ BEGIN 2 + DUP NODE. @ #PHI = WHILE  DUP USER. @ OVER HOME. @ MOVE, REPEAT DROP
  NONE NONE NONE NONE 800000 EMIT,  I> @ 1- INSTR.  R> HOME. @ OVER 14 + !  2001 SWAP 1C + !  0 FENCED !  -1 A0-HAS ! ;
: RESULT,  ( -- )
  ND @ 10 + @ DUP 2 RSHIFT GROUP.  DUP @ 0< IF
    OVER 4 = IF 1 ELSE  OVER 8 < IF 4 ELSE  SHADER' @ 18 + @ 2 PICK -4 AND 8 - - 4 MIN THEN THEN NEW-REGS OVER ! THEN
  @ SWAP 3 AND +  ND @ 4 + @ SWAP INTO ;
: KILL,    ( -- ) 8 FLAG  1 FENCED !  P0 1 ARG IN-REG 20000 NONE 42B50000 EMIT,  NONE NONE NONE NONE 2800000 EMIT,  0 FENCED ! ;
CREATE SIMPLE                        \ operations 6 to 1E: how, which instruction. 0: see LOWER
  20001 , 20002 , 0 , 10009 , 1000D , 50006 , 10004 , 40000 , 40001 , 40006 , 40003 , 40002 , 60004 , 60005 , 0 , 2001C , 2001D , 0 , 7000E , 7000F ,
  0 , 20005 , 20105 , 20405 , 20505 ,
CREATE SIMPLE                        \ operations 6 to 1E: how, which instruction. 0: see LOWER
  20001 , 20002 , 0 , 10009 , 1000D , 50006 , 10004 , 40000 , 40001 , 40006 , 40003 , 40002 , 60004 , 60005 , 0 , 2001C , 2001D , 0 , 7000E , 7000F ,
  0 , 20005 , 20105 , 20405 , 20505 ,
: LOWER    ( -- )                    \ one operation
  ND @ @
  DUP #PHI = 0= IF WAITING @ DUP -1 = IF DROP ELSE LABEL, -1 WAITING ! THEN THEN
  DUP 6 - 19 U< IF DUP 6 - 2 LSHIFT SIMPLE + @ ?DUP IF NIP
    DUP FFFF AND 1 ARG ROT 10 RSHIFT                                   ( op s how )
    DUP 1 = IF DROP SWAP OP1 HOME! EXIT THEN  DUP 2 = IF DROP 2 ARG ROT OP2 HOME! EXIT THEN
    DUP 4 = IF DROP SWAP OP4 HOME! EXIT THEN  DUP 5 = IF DROP -40001 AND 80000 OR SWAP OP1 HOME! EXIT THEN
    6 = IF SWAP SINE HOME! EXIT THEN  DROP SLOPE EXIT THEN THEN
  DUP 4 = IF DROP SUM HOME! EXIT THEN
  DUP 5 = IF DROP FUSES? IF -1 ELSE 1 ARG 2 ARG 3 OP2 THEN HOME! EXIT THEN
  DUP 14 = IF DROP 2 ARG PLAIN 1 ARG 3 ARG PLAIN 9 OP3 HOME! EXIT THEN
  DUP 17 = IF DROP 1 ARG IN-REG 20000 415 OP2 HOME! EXIT THEN
  DUP #CONST = IF DROP ND @ 10 + @ LITERAL' HOME! EXIT THEN
  DUP #UNI = IF DROP ND @ 10 + @ FF0 UP-TO 10000 + HOME! EXIT THEN
  DUP #TEX = IF DROP SAMPLE, EXIT THEN
  DUP #PART = IF DROP ND @ 4 + @ HOME. @ ND @ 10 + @ + HOME! EXIT THEN
  DUP #LOOP = IF DROP LOOP> @ 3F0 UP-TO DUP HOME! WAITING !  1 LOOP> +! EXIT THEN
  DUP #PHI = IF DROP 1 FENCED ! 1 ARG COPY HOME! 0 FENCED ! EXIT THEN
  DUP #UNTIL = IF DROP BACK, EXIT THEN
  DUP #LAST = IF DROP 1 ARG HOME! EXIT THEN
  DUP #RESULT = IF DROP RESULT, EXIT THEN
  DUP #KILL = IF DROP KILL, EXIT THEN
  #UNI-AT = IF LOOK-UP THEN ;

\ What is in registers at the start: attributes from r0 on; r0.xy where in the triangle, r0.z which side, r1 gl_FragCoord
VARIABLE BARY   VARIABLE SPOT   VARIABLE LAST-BARY   VARIABLE FED
: INPUT,   ( d -- )                  \ all of them come first
  STAGE' @ 0= IF DUP 2 RSHIFT 2 LSHIFT 16C + CHIP.  DUP @ 0< IF       ( d a )
      4 FED @ 28 UP-TO FIXED-REGS OVER !  4 FED +! THEN  @ SWAP 3 AND + HOME! EXIT THEN
  DUP 104 > IF 10 FLAG  105 - SHADER' @ 18 + @ + THEN
  DUP 100 < IF 1 FENCED !  20000 OR BARY @ NONE 47300000 OP, HOME!  0 FENCED !  I> @ LAST-BARY ! EXIT THEN
  DUP 104 = IF DROP 4 FLAG  1 2 FIXED-REGS 20001 11 OP2 HOME! EXIT THEN
  2 FLAG  SPOT @ 0< IF 4 4 FIXED-REGS SPOT ! THEN  100 - SPOT @ OVER + SWAP 2 < IF NONE NONE 200C4000 OP, 3D800000 LITERAL' 3 OP2 THEN HOME! ;
: EACH-NODE ( xt -- ) >R  0 BEGIN SHADER' @ 4 + @ OVER > WHILE DUP 2* DUP NV ! NODE. ND ! R@ SWAP >R EXECUTE R> 1+ REPEAT DROP R> DROP ;
: NOTE     ( -- )                    \ who uses what
  ND @ @ #PART = IF 1 ND @ 10 + @ LSHIFT ND @ 4 + @ USER. DUP @ ROT OR SWAP ! ELSE
    3 FOR ND @ R@ 2 LSHIFT + @  1 OVER USES. +!  DUP NODE. @ #TEX = IF DROP ELSE NV @ SWAP USER. ! THEN NEXT THEN ;
: INPUTS   ( -- ) ND @ @ #IN = IF ND @ 10 + @ DUP 0< IF DROP 0 LITERAL' HOME! ELSE INPUT, THEN THEN ;
: LOWERED  ( -- )
  0 I> !  0 UNIT> !  0 LITERALS !  0 LOOP> !  0 FENCED !  0 FED !  0 LAST-BARY !  -1 SPOT !  -1 A0-HAS !  -1 WAITING !
  0 USES. SHADER' @ 4 + @ 4 * 2DUP ERASE  SWAP 10000 + SWAP ERASE  40 FOR -1 R@ 1- GROUP. ! NEXT  1000 FOR -1000 R@ 1- COPIES. 4 + ! NEXT
  STAGE' @ IF 2 0 FIXED-REGS BARY ! THEN
  ['] NOTE EACH-NODE  ['] INPUTS EACH-NODE
  STAGE' @ IF LAST-BARY @ 0= IF 1 FENCED ! 20000 BARY @ NONE 47300000 OP, DROP 0 FENCED ! I> @ LAST-BARY ! THEN
    8000 LAST-BARY @ 1- INSTR. +! THEN                                 \ (ei): no more inputs after this one
  ['] LOWER EACH-NODE ;

\ --- order: of the next instructions, the one that has to wait least. A fenced one changes places with nobody ---
VARIABLE WINDOW   VARIABLE NOW   VARIABLE LOW   VARIABLE BEST   VARIABLE BEST-I   VARIABLE CAT   VARIABLE ORDER>
: DELAY    ( maker third? -- n )     \ between two instructions; for who waits with (ss) and (sy) a guess
  OVER 0= IF NIP CAT @ 3 = AND IF 1 ELSE CAT @ DUP 0= SWAP 3 > OR IF 6 ELSE 3 THEN THEN ELSE DROP 1 = IF 8 ELSE 18 THEN THEN ;
: WAIT     ( reg third? -- n )
  SWAP DUP REG? 0= IF 2DROP 0 EXIT THEN  AVAIL. @ DUP -1 = IF 2DROP 10000 EXIT THEN
  DUP 3 AND ROT DELAY SWAP 2 RSHIFT + NOW @ - 0 MAX ;
: SUM?     ( instr -- f ) @ F800000 AND 3800000 = ;                    \ mad.f32 takes its third number later
: FROM#    ( instr -- n ) 1C + @ 8 RSHIFT F AND 1 MAX ;                 \ registers of its first source
: WAITS    ( instr -- n )
  DUP @ 1D RSHIFT CAT !  DUP C + @ 0 WAIT  OVER 10 + @ 2 PICK SUM? WAIT MAX  SWAP DUP FROM# SWAP 8 + @ SWAP
  FOR DUP R@ 1- + 0 WAIT ROT MAX SWAP NEXT DROP ;
: DONE?    ( i -- f ) INSTR. 1C + @ 2 AND ;
: MAKER    ( instr -- n ) @ 1D RSHIFT DUP 4 = IF DROP 1 ELSE 5 = 2 AND THEN ;
: NEXT-ONE ( -- )
  10000 BEST !  LOW @ BEGIN                                            ( i )
    DUP DONE? 0= IF  DUP INSTR. 1C + @ 1 AND IF DUP LOW @ = IF DUP BEST-I !  DUP INSTR. WAITS BEST ! THEN DROP EXIT THEN
      DUP INSTR. WAITS DUP BEST @ < IF BEST ! DUP BEST-I ! ELSE DROP THEN THEN
  1+ DUP I> @ < OVER LOW @ WINDOW @ + < AND BEST @ AND 0= UNTIL DROP ;
: SCHEDULE ( -- )
  0 LOW !  0 ORDER> !  0 NOW !
  BEGIN BEGIN LOW @ I> @ < IF LOW @ DONE? ELSE 0 THEN WHILE 1 LOW +! REPEAT  LOW @ I> @ < WHILE
    NEXT-ONE  BEST-I @ DUP ORDER> @ ORDER. !  1 ORDER> +!  INSTR.      ( instr )
    2 OVER 1C + +!  BEST @ 1+ NOW +!
    DUP 4 + @ DUP REG? IF OVER 18 + @ FOR NOW @ 2 LSHIFT 2 PICK MAKER OR  OVER R@ 1- + AVAIL. ! NEXT THEN 2DROP
  REPEAT ;

\ --- registers: 30 of them ---
VARIABLE AT'   VARIABLE TOP
: TOUCH    ( s -- ) DUP REG? IF UNIT. AT' @ OVER 4 + @ MIN OVER 4 + !  AT' @ SWAP 8 + ! ELSE DROP THEN ;
: ROUND    ( from -- )               \ what a loop finds at its start and uses must live to its end
  UNIT> @ FOR R@ 1- 2 LSHIFT UNIT-SLOT DUP @ 0< IF DROP ELSE
    2DUP 4 + @ > OVER 8 + @ 3 PICK < 0= AND IF AT' @ OVER 8 + ! THEN DROP THEN NEXT DROP ;
: LIVES    ( -- )
  UNIT> @ FOR R@ 1- 2 LSHIFT UNIT-SLOT DUP @ 0< IF DROP ELSE DUP C + @ 0< IF 7FFFFFFF ELSE -1 THEN SWAP 4 + ! THEN NEXT
  0 AT' !  BEGIN AT' @ ORDER> @ < WHILE  AT' @ ORDER. @ INSTR.
    DUP 8 + @ TOUCH  DUP C + @ TOUCH  DUP 10 + @ TOUCH  DUP 4 + @ TOUCH
    DUP 1C + @ DUP 1000 AND IF DROP 14 + @ AT' @ SWAP REPEAT. ! ELSE 2000 AND IF 14 + @ REPEAT. @ ROUND ELSE DROP THEN THEN  1 AT' +! REPEAT
  40 FOR R@ 1- GROUP. @ DUP 0< IF DROP ELSE UNIT. 7FFFFFFF SWAP 8 + ! THEN NEXT ;
: OCCUPY   ( unit -- ) DUP @ OVER C + @ + TOP @ MAX TOP !  DUP @ FOR DUP 8 + @ OVER C + @ R@ 1- + BUSY. ! NEXT DROP ;
: FREE?    ( n r -- f ) SWAP FOR DUP R@ 1- + BUSY. @ AT' @ > IF R> 2DROP 0 EXIT THEN NEXT DROP -1 ;
: GIVE     ( unit -- )
  0 BEGIN 2DUP SWAP @ SWAP FREE? 0= WHILE  1+  2DUP SWAP @ + 30 > IF S" too many registers" OOPS THEN REPEAT  OVER C + !  OCCUPY ;
: REGISTERS ( -- )
  LIVES  0 TOP !  30 FOR -1 R@ 1- BUSY. ! NEXT
  UNIT> @ FOR R@ 1- 2 LSHIFT UNIT-SLOT DUP @ 0< OVER C + @ 0< OR IF DROP ELSE OCCUPY THEN NEXT
  0 AT' !  BEGIN AT' @ ORDER> @ < WHILE
    AT' @ ORDER. @ INSTR. 4 + @ DUP REG? IF UNIT. DUP C + @ 0< IF GIVE ELSE DROP THEN ELSE DROP THEN  1 AT' +! REPEAT ;

\ --- the code ---
VARIABLE CODE>   VARIABLE CYCLE   VARIABLE NOPS   VARIABLE SS   VARIABLE SY
: WORD,    ( low high -- )
  CODE> @ FE0 < 0= IF S" too many instructions" OOPS THEN  CODE> @ CODE. DUP >R 4 + ! R> !  1 CODE> +!  1 CYCLE +! ;
: WHICH    ( s -- r ) DUP REG? IF DUP UNIT. C + @ SWAP UNIT-PART + ELSE FFFF AND THEN ;
: NUMBER   ( s -- n ) DUP HALF0 = OVER NONE = OR IF DROP 0 ELSE WHICH THEN ;
: BITS     ( s -- 16bits ) DUP NUMBER SWAP 4 RSHIFT F000 AND OR ;
: ON-CHIP? ( s -- f ) DUP REG? SWAP FF0000 AND FIXED = OR ;
: READS    ( s third? -- )           \ what must come before
  OVER FF0000 AND INDEXED = IF 2DROP A0 0 THEN  OVER ON-CHIP? 0= IF 2DROP EXIT THEN  SWAP WHICH       ( third? r )
  DUP MARKS. @ DUP 1 AND SS @ OR SS !  4 AND SY @ OR SY !
  DUP WRITTEN. @ ROT 0 SWAP DELAY +  SWAP F4 = IF 3 + THEN  CYCLE @ - NOPS @ MAX NOPS ! ;
: WRITES   ( s -- ) DUP ON-CHIP? 0= IF DROP EXIT THEN  WHICH MARKS. @ DUP 3 AND SS @ OR SS !  4 AND SY @ OR SY ! ;
: UNMARK   ( mask -- ) 30 FOR DUP R@ 1- MARKS. DUP @ ROT AND SWAP ! NEXT DROP ;
: A4-SYNC     ( high -- high )          \ with the marks that it needs
  SS @ IF 1000 OR -4 UNMARK 0 SS ! THEN  SY @ IF 10000000 OR -5 UNMARK 0 SY ! THEN ;
: WAIT,    ( high -- ) -1 SS ! -1 SY ! A4-SYNC 0 SWAP WORD, ;
: NOPS,    ( -- )                    \ texture instructions have no (ss), a nop before has it
  CAT @ 5 = SS @ AND IF 1 NOPS @ MAX NOPS ! THEN
  NOPS @ 0 > IF  NOPS @ 1- 8 LSHIFT  CAT @ 5 = SS @ AND IF 1000 OR -4 UNMARK 0 SS ! THEN  0 SWAP WORD,  NOPS @ 1- CYCLE +! THEN ;
VARIABLE MARK'
: MARK     ( s n bit -- )            \ registers, and what to do before they are used
  MARK' !  SWAP DUP ON-CHIP? 0= IF 2DROP EXIT THEN  WHICH SWAP FOR DUP R@ 1- + MARKS. DUP @ MARK' @ OR SWAP ! NEXT DROP ;
: LOW-BITS ( instr -- n )
  CAT @ 0= IF DUP 1C + @ 2000 AND IF 14 + @ REPEAT. @ CODE> @ - FFFFF AND ELSE DROP 0 THEN EXIT THEN
  DUP 8 + @ CAT @ 1 = IF NIP DUP FF0000 AND INDEXED = IF FFF AND C00 OR ELSE NUMBER THEN EXIT THEN
  CAT @ 5 = IF NUMBER 2* OVER C + @ NUMBER 9 LSHIFT OR SWAP 14 + @ OR EXIT THEN
  BITS  CAT @ 4 = IF NIP EXIT THEN  CAT @ 2 = IF SWAP C + @ BITS 10 LSHIFT OR EXIT THEN
  OVER C + @ 40000 AND C LSHIFT OR  SWAP 10 + @ DUP 40000 AND D LSHIFT SWAP -40001 AND BITS 10 LSHIFT OR OR ;
: HIGH-BITS ( instr -- n )
  DUP @  OVER 4 + @ NUMBER OR  CAT @ 1 = IF OVER 8 + @ FF0000 AND 10000 = 200000 AND OR THEN
  CAT @ 3 = IF OVER C + @ NUMBER F LSHIFT OR THEN  NIP ;
: PUT,     ( instr -- )
  DUP 1C + @ 1000 AND IF 14 + @ REPEAT. CODE> @ SWAP !  8000000 WAIT, EXIT THEN
  0 NOPS !  CODE> @ 0= DUP SS ! SY !  DUP @ 1D RSHIFT CAT !  CAT @ 0= IF P0 0 READS THEN
  DUP 8 + @ OVER FROM# FOR DUP R@ 1- + 0 READS NEXT DROP  DUP C + @ 0 READS  DUP 10 + @ OVER SUM? READS
  DUP 4 + @ OVER 18 + @ FOR DUP R@ 1- + WRITES NEXT DROP
  NOPS,  DUP LOW-BITS OVER HIGH-BITS A4-SYNC WORD,
  CAT @ 3 > IF  DUP 8 + @ OVER FROM# 2 MARK  DUP C + @ 1 2 MARK  DUP 4 + @ OVER 18 + @ CAT @ 4 = IF 1 ELSE 4 THEN MARK
  ELSE DUP 4 + @ DUP ON-CHIP? IF CYCLE @ SWAP WHICH WRITTEN. ! ELSE DROP THEN THEN
  1C + @ 2000 AND IF 8000000 WAIT, THEN ;
: ENCODE   ( -- )
  0 CODE> !  0 CYCLE !  100 FOR 0 R@ 1- MARKS. ! -100 R@ 1- WRITTEN. ! NEXT
  0 BEGIN DUP ORDER> @ < WHILE DUP ORDER. @ INSTR. PUT, 1+ REPEAT DROP
  0 WAIT,  0 3000000 WORD,  CODE> @ 18 CHIP. !  BEGIN CODE> @ F AND WHILE 0 0 WORD, REPEAT ;

: KEEP-ALL ( from cells -- a ) KEPT> @ ROT ROT FOR DUP @ KEEP, 4 + NEXT DROP ;
: PLACE'   ( reg -- r ) DUP 0< IF DROP FC ELSE WHICH THEN ;
: MADE     ( -- )
  80 ZEROS, CHIP !  10 FOR -1 R@ 1- 2 LSHIFT 16C + CHIP. ! NEXT
  LOWERED SCHEDULE REGISTERS ENCODE
  0 CODE. CODE> @ 2* KEEP-ALL 0 CHIP. !  CODE> @ 4 RSHIFT 4 CHIP. !  TOP @ 3 + 2 RSHIFT 8 CHIP. !
  SHADER' @ 14 + @ LITERALS @ + 3 + 2 RSHIFT  STAGE' @ IF F8 ELSE 108 THEN UP-TO  C CHIP. !  LITERALS @ DUP 14 CHIP. !  0 LITERAL. SWAP KEEP-ALL 10 CHIP. !
  0 GROUP. @ PLACE' 64 CHIP. !  1 GROUP. @ PLACE' 68 CHIP. !
  40 FOR R@ 1- DUP 2 RSHIFT 2 + GROUP. @ DUP 0< IF DROP FC ELSE OVER 3 AND + WHICH THEN SWAP 2 LSHIFT 6C + CHIP. ! NEXT
  10 FOR R@ 1- 2 LSHIFT 16C + CHIP. DUP @ PLACE' SWAP ! NEXT ;
: A4-SHADER ( s -- m )
  DUP 24 + @ ?DUP IF NIP EXIT THEN  DUP SHADER' !  DUP @ STAGE' !  KEPT> @ >R
  10 WINDOW !  ['] MADE CATCH ?DUP IF 11 = 0= IF -1 THROW THEN  R@ KEPT> !  1 WINDOW !  ['] MADE CATCH ?DUP IF R> KEPT> ! THROW THEN THEN
  R> DROP  CHIP @ SWAP OVER SWAP 24 + ! ;
NATIVE-OFF
