\ glsl.fth: compiles the shaders of WebGL 1, GLSL ES 1.00, to a list of operations on single floats. glslcpu.fth runs
\ that list on the CPU, for tests; glsla4.fth makes code for the phone's GPU of it. Needs glsl64.fth and
\ glslpre.fth (text, preprocessor, values). The words for others:
\
\   GLSL-OPEN    ( a n -- )            it may use this memory, 200000 bytes or more; forgets all shaders and programs
\   GLSL-COMPILE ( a u kind -- s | 0 ) the text of a vertex shader (kind 0) or a fragment shader (1). 0: GLSL-LOG says why
\   GLSL-LOG     ( -- a u )            the message, as getShaderInfoLog or getProgramInfoLog wants it, or nothing
\   GLSL-LINK    ( vs fs -- p | 0 )    both as a program
\   GLSL-FIND    ( a u class p -- base type | -1 0 )   class 2: uniform, "lights[1].color" too; 4: attribute
\   GLSL-EACH    ( xt class p -- )     xt ( record -- ) for every one: getActiveUniform, getActiveAttrib
\   GLSL-NAME    ( record -- a u )     GLSL-TYPE ( record -- type ) see below    GLSL-BASE ( record -- n )
\ A uniform's numbers are floats at n UNIFORM-AT ( n p -- a ), n from GLSL-BASE, a cell each, column by column; ints and
\ bools too, and a sampler is the float of its unit. An attribute's base is 4 times its number (a matrix has more numbers).
\ Precision may be omitted. The Adreno WebGL driver exposes zero vertex texture units.
\ GLSL-COST ( s -- n ) operations for a pixel at most: loops have fixed limits, so every shader ends, and we know when.
\
\ How: the preprocessor makes a list of tokens. The parser goes through it once and calls each function where it is used, by
\ parsing its body there again. A value is known by who computes it, so a variable is only a slot that says who has its value
\ now; `if` computes both ways and selects. Vectors, matrices, structs and arrays are many slots. Loops with fixed limits
\ (WebGL 1 allows no others) are unrolled, or stay loops if that is too much. All floats: an int is a float without a fraction.
\ The text is hostile: tokens, macros, names, slots, depth, operations and work are limited, and each table is checked.
HEX  NATIVE-ON

\ --- the parser's hands ---
VARIABLE P                           \ the token where we are
: ADVANCE  ( -- ) C P +!  1 LABOUR  P @ DUP 8 + @ ?DUP IF LINE ! THEN  DUP @ 1 = IF 4 + @ NEAR ! ELSE DROP THEN ;
: SIGN     ( -- tv | 0 ) P @ @ 4 = IF P @ 4 + @ ELSE 0 THEN ;
: NAME?    ( -- id | 0 ) P @ @ 1 = IF P @ 4 + @ ELSE 0 THEN ;
: NEXT-IS? ( kind -- f ) P @ C + @ = ;
: IS       ( tv -- f ) SIGN = DUP IF ADVANCE THEN ;
: NEED     ( tv -- ) IS 0= IF S" syntax error" OOPS THEN ;
: SAYS     ( id -- f ) NAME? = DUP IF ADVANCE THEN ;
: A-NAME   ( -- id ) NAME? DUP 0= IF S" syntax error: no name" OOPS THEN ADVANCE ;

VARIABLE SYM>   VARIABLE LOCAL0   VARIABLE GLOBALS   VARIABLE INSIDE     \ in a function?
: SYM.     ( i -- a ) 5 LSHIFT SYMBOLS + ;
: ADD-SYM  ( name kind type slot flags -- ) \ kind 1: variable, 2: struct; flag 1: not to be changed
  SYM> @ 7F0 UP-TO SYM. >R  R@ 10 + !  R@ C + !  R@ 8 + !  R@ 4 + !  R> !
  1 SYM> +!  INSIDE @ 0= IF SYM> @ DUP GLOBALS ! LOCAL0 ! THEN ;
: LOOKUP   ( id -- sym | 0 )
  SYM> @ BEGIN DUP LOCAL0 @ > WHILE 1- 2DUP SYM. @ = IF NIP SYM. EXIT THEN REPEAT DROP
  GLOBALS @ BEGIN DUP WHILE 1- 2DUP SYM. @ = IF NIP SYM. EXIT THEN REPEAT NIP ;

\ The numbers of an expression lie in REFS, its type is on the stack
VARIABLE VS>
: REF.     ( i -- a ) 2 LSHIFT REFS + ;     : REF       ( i -- value ) REF. @ ;
: PLACE.   ( i -- a ) 2 LSHIFT PLACES + ;
: FROM     ( value slot -- ) VS> @ 1FF0 UP-TO DUP PLACE. ROT SWAP ! REF. !  1 VS> +! ;
: PUSH     ( value -- ) -1 FROM ;           : POP       ( -- value ) -1 VS> +!  VS> @ REF ;
: SLIDE    ( from n to -- )          \ n numbers go there and are the last
  2DUP + VS> !  SWAP FOR OVER REF OVER REF. !  OVER PLACE. @ OVER PLACE. !  1+ SWAP 1+ SWAP NEXT 2DROP ;
: SETTLE   ( n to -- ) OVER VS> @ SWAP - ROT ROT SLIDE ;
: UNPLACED ( type -- type ) DUP SIZE FOR -1 VS> @ R@ - PLACE. ! NEXT ;
: PUSH-VAR ( slot n flags -- )
  1 AND IF FOR DUP VALUE @ PUSH 1+ NEXT ELSE FOR DUP VALUE @ OVER FROM 1+ NEXT THEN DROP ;
: ?SCALAR  ( type base -- ) 1 VEC = 0= IF S" wrong type" OOPS THEN ;

\ --- operators ---
VARIABLE 'F   VARIABLE N1   VARIABLE N2   VARIABLE X1   VARIABLE X2
: EACH     ( type1 type2 xt -- )     \ for each pair of numbers; one alone goes with all
  'F !  SIZE N2 !  SIZE N1 !  VS> @ N2 @ - DUP X2 !  N1 @ - X1 !
  N1 @ N2 @ MAX DUP FOR
    DUP R@ -  DUP N1 @ 1 = IF DROP 0 THEN X1 @ + REF  SWAP N2 @ 1 = IF DROP 0 THEN X2 @ + REF  'F @ EXECUTE PUSH NEXT
  X1 @ SETTLE ;
VARIABLE I1   VARIABLE S1   VARIABLE I2   VARIABLE S2
: PRODUCT  ( i1 step1 i2 step2 n -- value ) \ sum of products
  >R S2 ! I2 ! S1 ! I1 !  0 R> FOR  I1 @ REF I2 @ REF FMUL FADD  S1 @ I1 +!  S2 @ I2 +! NEXT ;
: DOT'     ( type -- ) SIZE >R  VS> @ R@ 2* -  DUP 1 OVER R@ + 1 R> PRODUCT  SWAP VS> ! PUSH ;
VARIABLE R1   VARIABLE C1   VARIABLE R2   VARIABLE C2   VARIABLE COL   VARIABLE ROW   VARIABLE BOTTOM
: TIMES    ( type1 type2 -- type )   \ at least one is a matrix; a vector on the left lies down
  DUP ROWS R2 !  COLUMNS C2 !  DUP ROWS R1 !  COLUMNS C1 !  C1 @ 1 = IF R1 @ C1 ! 1 R1 ! THEN
  C1 @ R2 @ = 0= IF S" sizes do not fit in *" OOPS THEN
  VS> @ R2 @ C2 @ * - R1 @ C1 @ * - BOTTOM !
  0 COL !  BEGIN COL @ C2 @ < WHILE  0 ROW !  BEGIN ROW @ R1 @ < WHILE
    BOTTOM @ ROW @ + R1 @  COL @ R2 @ * R1 @ C1 @ * + BOTTOM @ + 1  C1 @ PRODUCT PUSH  1 ROW +! REPEAT  1 COL +! REPEAT
  R1 @ C2 @ * BOTTOM @ SETTLE  1 R1 @ 1 = IF C2 @ VEC ELSE R1 @ VEC C2 @ 1- C LSHIFT + THEN ;
: ?ALIKE   ( type1 type2 -- type )   \ the type of the result, or it is an error
  2DUP = IF DROP EXIT THEN  2DUP XOR FF AND IF 0 ELSE OVER SIZE 1 = OVER SIZE 1 = OR THEN  0= IF S" wrong types" OOPS THEN
  OVER SIZE 1 = IF NIP ELSE DROP THEN ;
: ?NUMBERS ( type -- type ) DUP DUP BASE-OF 1- 2 U< 0= SWAP LENGTH OR IF S" wrong type" OOPS THEN ;
: ARITH    ( type1 sign type2 -- type )
  ?NUMBERS ROT ?NUMBERS ROT ROT
  OVER TOK * = IF NIP  2DUP COLUMNS SWAP COLUMNS MAX 1 > IF OVER SIZE 1 = OVER SIZE 1 = OR 0= IF TIMES EXIT THEN THEN  2DUP ['] FMUL EACH ?ALIKE EXIT THEN
  SWAP >R  2DUP ?ALIKE DROP  2DUP R>
  DUP TOK + = IF DROP ['] FADD ELSE  DUP TOK - = IF DROP ['] FSUB ELSE
  TOK / = 0= IF S" this operator is reserved" OOPS THEN  DUP BASE-OF 2 = IF ['] IDIV ELSE ['] FDIV THEN THEN THEN EACH ?ALIKE ;
: COMPARE  ( type1 sign type2 -- type )
  ROT 2DUP = 0= IF S" wrong types" OOPS THEN  DUP SIZE 1 = 0= OVER BASE-OF 2 > OR IF S" wrong type" OOPS THEN  ROT
  DUP TOK < = IF DROP ['] LESS ELSE DUP TOK > = IF DROP ['] MORE ELSE TOK <= = IF ['] LESS= ELSE ['] MORE= THEN THEN THEN EACH BOOL' ;
VARIABLE ANY
: ALL'     ( n f -- ) ANY !  POP SWAP 1- FOR POP ANY @ IF OR' ELSE AND' THEN NEXT PUSH ;     \ the last n numbers, all true, or with f: any
: EQUALS   ( type1 type2 -- )
  2DUP = 0= IF S" wrong types" OOPS THEN  DUP BASE-OF 3 = IF ['] XOR' ELSE ['] OTHER' THEN  OVER SIZE >R EACH  R> -1 ALL'  POP NOT' PUSH ;

\ --- parts of values ---
: ELEMENT  ( type -- type' n )       \ what an index gives, and how many there are
  DUP LENGTH ?DUP IF SWAP FFFF AND SWAP EXIT THEN  DUP STRUCT? OVER SIZE 1 = OR IF S" nothing to index" OOPS THEN
  DUP COLUMNS 1 > IF DUP FFF AND 1000 OR SWAP COLUMNS ELSE DUP BASE-OF 1 VEC SWAP ROWS THEN ;
VARIABLE FIRST-ONE   VARIABLE EACH#   VARIABLE MANY   VARIABLE INDEX   VARIABLE IN-LOOP
: UNIFORM-AT? ( c -- f )             \ is number c of every element the next uniform?
  FIRST-ONE @ +  EACH# @ 11 U< OVER REF OP@ #UNI = AND 0= IF DROP 0 EXIT THEN  DUP REF BITS
  MANY @ FOR OVER REF DUP OP@ #UNI = OVER 1 AND 0= AND 0= IF 2DROP R> 2DROP 0 EXIT THEN BITS OVER = 0= IF 2DROP R> DROP 0 EXIT THEN
    EACH# @ + SWAP EACH# @ + SWAP NEXT 2DROP -1 ;
VARIABLE AT
: CHOSEN   ( c -- value )            \ number c of element INDEX
  DUP UNIFORM-AT? IF
    FIRST-ONE @ REF BITS OVER C LSHIFT OR MANY @ EACH# @ * 11 LSHIFT OR >R DROP
    INDEX @ 0 MAX' MANY @ 1- N>F >CONST MIN' EACH# @ N>F >CONST FMUL 0 0 R> #UNI-AT SHARED EXIT THEN
  FIRST-ONE @ + DUP AT ! REF  MANY @ 1- FOR
    EACH# @ AT +!  INDEX @ MANY @ R@ - N>F >CONST LESS  SWAP AT @ REF SELECT NEXT ;
: CHOOSE   ( n size index -- )       \ n elements of so many numbers become one
  INDEX ! EACH# ! MANY !  VS> @ MANY @ EACH# @ * - FIRST-ONE !
  INDEX @ CONSTANT? IF
    INDEX @ BITS F>N DUP MANY @ U< 0= IF IN-LOOP @ TRIALS @ OR 0= IF S" index out of range" OOPS THEN 0 MAX MANY @ 1- MIN THEN
    EACH# @ * FIRST-ONE @ + EACH# @ FIRST-ONE @ SLIDE EXIT THEN
  FIRST-ONE @ PLACE. @ -1 = IF -1 ELSE -2 THEN  EACH# @ FOR EACH# @ R@ - CHOSEN OVER FROM NEXT DROP
  EACH# @ FIRST-ONE @ SETTLE ;
: LETTER#  ( c -- 0..3 | -1 )
  C FOR DUP S" xrsygtzbpwaq" DROP R@ 1- + C@ = IF DROP R> 1- 3 / EXIT THEN NEXT DROP -1 ;
: ?FIELD   ( f -- ) IF S" no such field" OOPS THEN ;
: SWIZZLE  ( type name -- type' )
  OVER ROWS 1 = ?FIELD  OVER COLUMNS 1 > ?FIELD  OVER LENGTH ?FIELD
  OVER ROWS DUP R2 !  VS> @ SWAP - BOTTOM !  SPELLED DUP C2 !  DUP 4 > ?FIELD
  FOR COUNT LETTER# DUP R2 @ U< 0= ?FIELD  BOTTOM @ + DUP REF SWAP PLACE. @ FROM NEXT DROP
  C2 @ BOTTOM @ SETTLE  BASE-OF C2 @ VEC ;
: FIELD.   ( i -- a ) C * FIELDS + ;
: FIELD    ( type name -- type' )
  OVER STRUCT? 0= IF SWIZZLE EXIT THEN  OVER LENGTH ?FIELD
  OVER STRUCT. DUP @ SWAP 4 + @ FOR ( type name i )
    2DUP FIELD. @ = IF NIP FIELD.  SWAP SIZE VS> @ SWAP - >R  DUP 8 + @ R@ + SWAP 4 + @ DUP SIZE ROT SWAP R> SLIDE  R> DROP EXIT THEN
    1+ NEXT -1 ?FIELD ;

\ --- constructors ---
: CONVERT  ( value from to -- value' )  \ bases
  2DUP = IF 2DROP EXIT THEN  DUP 3 = IF 2DROP FALSE OTHER' EXIT THEN
  OVER 3 = IF 2DROP ONE FALSE SELECT EXIT THEN  2 = IF DROP #TRUNC OP1 ELSE DROP THEN ;
VARIABLE TS>
: ARG-TYPE. ( i -- a ) 2 LSHIFT ARG-TYPES + ;
: ARG-TYPE, ( type -- ) TS> @ 3F0 UP-TO ARG-TYPE. !  1 TS> +! ;
: ARGS#    ( t0 -- n ) TS> @ SWAP - ;
: CONVERTED ( t0 v0 base -- )        \ all arguments to this base
  C1 !  I1 !  BEGIN DUP TS> @ < WHILE
    DUP ARG-TYPE. @  DUP BASE-OF 1- 3 U< 0= OVER LENGTH OR IF S" wrong type in a constructor" OOPS THEN
    DUP SIZE FOR  I1 @ REF OVER BASE-OF C1 @ CONVERT I1 @ REF. !  1 I1 +! NEXT DROP  1+ REPEAT DROP ;
: CONSTRUCT ( type t0 v0 -- type )
  BOTTOM !  AT !  DUP STRUCT? IF
    DUP STRUCT. DUP 4 + @ AT @ ARGS# = 0= IF S" wrong number of fields" OOPS THEN  @
    AT @ ARGS# FOR DUP FIELD. 4 + @ TS> @ R@ - ARG-TYPE. @ = 0= IF S" wrong type of a field" OOPS THEN 1+ NEXT DROP UNPLACED EXIT THEN
  AT @ ARGS# 0= OVER BASE-OF 1- 3 U< 0= OR IF S" constructor without arguments" OOPS THEN
  DUP BASE-OF AT @ BOTTOM @ ROT CONVERTED
  DUP ROWS R1 !  DUP COLUMNS C1 !  TS> @ 1- ARG-TYPE. @  DUP ROWS R2 !  DUP COLUMNS C2 !
  AT @ ARGS# 1 = IF  C1 @ C2 @ MIN 1 > OVER SIZE 1 = OR IF           \ one number, or a matrix of a matrix
    SIZE 1 = BOTTOM @ REF  0 COL !  BEGIN COL @ C1 @ < WHILE  0 ROW !  BEGIN ROW @ R1 @ < WHILE       ( type one? value )
      OVER IF COL @ ROW @ = C1 @ 1 = OR IF DUP ELSE 0 THEN ELSE
      COL @ C2 @ < ROW @ R2 @ < AND IF COL @ R2 @ * ROW @ + BOTTOM @ + REF ELSE COL @ ROW @ = IF ONE ELSE 0 THEN THEN THEN PUSH
    1 ROW +! REPEAT 1 COL +! REPEAT  2DROP R1 @ C1 @ * BOTTOM @ SETTLE EXIT THEN THEN
  SIZE VS> @ BOTTOM @ - SWAP - R1 @ C1 @ * < 0=  VS> @ BOTTOM @ - R1 @ C1 @ * < OR IF S" wrong number of numbers in a constructor" OOPS THEN
  BOTTOM @ R1 @ C1 @ * + VS> !  UNPLACED ;

\ --- textures ---
VARIABLE STAGE                       \ 0: vertices, 1: pixels
VARIABLE LOD   VARIABLE HOW
\ Bits 0 through 3 select projection, explicit LOD, cube and gradients.
CREATE TEXTURES  0 C, 1 C, 2 C, 3 C, 4 C, 6 C, 2 C, 3 C, 6 C, 8 C, 9 C, C C,
: ?TEXTURE ( f -- ) IF S" wrong arguments of a texture function" OOPS THEN ;
: TEX-GROUP ( a b c -- value ) 0 #TEX-ARGS SHARED ;
: TEX-GRADIENT ( slot -- value )
  DUP REF OVER 1+ REF ROT 2 + HOW @ 4 AND IF REF ELSE DROP 0 THEN TEX-GROUP ;
: TEX-EXTRA ( -- value )
  HOW @ 4 AND IF BOTTOM @ 3 + REF ELSE 0 THEN LOD @
  HOW @ 8 AND IF
    BOTTOM @ R2 @ + 1+ DUP TEX-GRADIENT SWAP HOW @ 4 AND IF 3 ELSE 2 THEN + TEX-GRADIENT 0 TEX-GROUP
  ELSE 0 THEN TEX-GROUP ;
: TEXTURE  ( name t0 v0 -- type )
  BOTTOM !  AT !  KW texture2D - DUP 6 U< 0= GLSL-ENABLED @ 2 AND 0= AND IF S" texture LOD extension is disabled" OOPS THEN
  TEXTURES + C@ HOW !  0 LOD !
  HOW @ 8 AND IF
    AT @ ARGS# 4 = 0= ?TEXTURE
    1 HOW @ 4 AND IF 3 ELSE 2 THEN VEC DUP AT @ 2 + ARG-TYPE. @ = SWAP AT @ 3 + ARG-TYPE. @ = AND 0= ?TEXTURE
  ELSE
    AT @ ARGS# DUP 2 - 2 U< 0= ?TEXTURE  3 = IF TS> @ 1- ARG-TYPE. @ FLOAT' = 0= ?TEXTURE VS> @ 1- REF LOD ! ELSE HOW @ 2 AND ?TEXTURE THEN
  THEN
  AT @ ARG-TYPE. @ 1104 - HOW @ 4 AND 0= 0= BIT = 0= ?TEXTURE
  AT @ 1+ ARG-TYPE. @ DUP ROWS R2 !  1 R2 @ VEC = 0= ?TEXTURE
  R2 @ HOW @ 1 AND IF 3 - 2 U< ELSE HOW @ 4 AND IF 3 ELSE 2 THEN = THEN 0= ?TEXTURE
  BOTTOM @ REF DUP OP@ #SAMPLER = IF BITS ELSE DROP TRIALS @ IF 0 ELSE C THROW THEN THEN       \ which one is known if loops are unrolled
  HOW @ 8 AND IF 30000 ELSE HOW @ 2 AND IF 20000 ELSE STAGE @ 0= IF 0 LOD ! 20000 ELSE AT @ ARGS# 3 = IF 10000 ELSE 0 THEN THEN THEN THEN +
  HOW @ 4 AND IF 100000 + THEN >R
  BOTTOM @ 1+ REF  BOTTOM @ 2 + REF  HOW @ 1 AND IF BOTTOM @ R2 @ + REF FRCP SWAP OVER FMUL ROT ROT FMUL SWAP THEN
  HOW @ C AND IF TEX-EXTRA ELSE LOD @ THEN  R> #TEX SHARED
  BOTTOM @ VS> !  4 FOR DUP 0 0 4 R@ - #PART SHARED PUSH NEXT DROP 1401 ;

\ --- functions ---
CREATE SINGLES #FLOOR C, #ABS C, #SIGN C, E C, F C, #EXP2 C, 11 C, 12 C, 13 C, #DDX C, 19 C,     \ floor .. dFdy
VARIABLE V0   VARIABLE T0   VARIABLE FN   VARIABLE RET-AT   VARIABLE RET-TYPE   VARIABLE LOOP#   VARIABLE CHECKING
CREATE KEEP  V0 , T0 , FN , RET-AT , RET-TYPE , GEN , P , SYM> , LOCAL0 , SLOT> , IN-LOOP , INSIDE , LINE , VS> , TS> , MS> , FRAMES , NESTED ,
  PATH , LOOP# , 0 ,
VARIABLE #SAVED
: SAVED    ( -- a ) #SAVED @ 60 UP-TO 60 * AREA @ 14B800 + + ;
: SAVE     ( -- ) SAVED KEEP BEGIN DUP @ WHILE 2DUP @ @ SWAP !  4 + SWAP 4 + SWAP REPEAT 2DROP  1 #SAVED +! ;
: RESTORE  ( -- ) -1 #SAVED +!  SAVED KEEP BEGIN DUP @ WHILE 2DUP @ SWAP @ SWAP !  4 + SWAP 4 + SWAP REPEAT 2DROP ;
VARIABLE NEW-GEN
: FUNC.    ( i -- a ) 5 LSHIFT FUNCS + ;
: PARAM.   ( i -- a ) C * PARAMS + ;
VARIABLE #FUNCS   VARIABLE #PARAMS
: GENERAL  ( f t0 -- )               \ what G has to be for these arguments: the biggest
  FLOAT' NEW-GEN !  OVER 8 + @ FOR ( f t )
    OVER DUP C + @ SWAP 8 + @ + R@ - PARAM. @ 110E = IF DUP ARG-TYPE. @ DUP SIZE NEW-GEN @ SIZE > IF NEW-GEN ! ELSE DROP THEN THEN  1+ NEXT 2DROP ;
: FITS'    ( type parameter -- f )
  DUP 110E = IF DROP DUP NEW-GEN @ = OVER FLOAT' = OR SWAP BASE-OF 1 = AND ELSE = THEN ;
: MATCH    ( f t0 -- f )
  OVER 8 + @ OVER ARGS# = 0= IF 2DROP 0 EXIT THEN  2DUP GENERAL
  OVER 8 + @ FOR  OVER DUP C + @ SWAP 8 + @ + R@ - PARAM. @ OVER ARG-TYPE. @ SWAP FITS' 0= IF 2DROP R> DROP 0 EXIT THEN  1+ NEXT 2DROP -1 ;
: FIND-FN  ( name t0 -- f | 0 )
  #FUNCS @ BEGIN DUP WHILE 1-  >R OVER R@ FUNC. @ = IF R@ FUNC. OVER MATCH IF 2DROP R> FUNC. EXIT THEN THEN R> REPEAT NIP NIP ;
: UNKNOWN  ( -- value ) 0 0 0 -1 #IN FRESH ;
: UNKNOWNS ( type -- ) DUP SIZE FOR DUP BASE-OF 4 - 2 U< IF 0 0 0 0 #SAMPLER FRESH ELSE UNKNOWN THEN PUSH NEXT DROP ;
VARIABLE 'STATEMENTS
: BIND     ( -- )                    \ the parameters of FN are variables with the arguments' values
  V0 @ X1 !  0 ROW !  BEGIN ROW @ FN @ 8 + @ < WHILE
    FN @ C + @ ROW @ + PARAM.  DUP @ REAL  T0 @ ROW @ + ARG-TYPE. @ SIZE N1 !  DUP SIZE DUP N2 !  SLOTS X2 !
    OVER 4 + @ 2 = N2 @ FOR DUP IF 0 ELSE N1 @ 1 = IF 0 ELSE N2 @ R@ - THEN X1 @ + REF THEN  X2 @ N2 @ + R@ - VALUE ! NEXT DROP
    SWAP 8 + @ 1 ROT X2 @ 0 ADD-SYM  N1 @ X1 +!  1 ROW +! REPEAT ;
: GIVE-BACK ( -- )                   \ out and inout
  V0 @ X1 !  RET-AT @ RET-TYPE @ SIZE + X2 !  0 ROW !  BEGIN ROW @ FN @ 8 + @ < WHILE
    FN @ C + @ ROW @ + PARAM.  DUP @ REAL SIZE  SWAP 4 + @ 1 > IF DUP FOR X2 @ OVER + R@ - VALUE @  OVER X1 @ + R@ - PLACE. @ SLOT! NEXT THEN
    X2 +!  T0 @ ROW @ + ARG-TYPE. @ SIZE X1 +!  1 ROW +! REPEAT ;
: BODY     ( f t0 v0 -- )            \ parse it for these arguments, after SAVE
  V0 !  T0 !  FN !  NEW-GEN @ GEN !  FN @ 4 + @ REAL DUP RET-TYPE !  SIZE DUP SLOTS DUP RET-AT !
  SWAP FOR 0 OVER VALUE ! 1+ NEXT DROP  SYM> @ LOCAL0 !  1 INSIDE !  0 IN-LOOP !  BIND
  FN @ 10 + @ DUP 0= IF S" function without a body" OOPS THEN P !  TOK { NEED  'STATEMENTS @ EXECUTE ;
: RUNNING? ( f -- f' )
  FN @ OVER = IF DROP -1 EXIT THEN  #SAVED @ BEGIN DUP WHILE 1- 2DUP 60 * AREA @ 14B800 + + 8 + @ = IF 2DROP -1 EXIT THEN REPEAT NIP ;
: INLINE   ( f t0 v0 -- type )
  DEEPER  ROT DUP RUNNING? IF S" recursion" OOPS THEN
  CHECKING @ OVER 18 + @ 0= AND IF SWAP VS> ! NIP 4 + @ DUP UNKNOWNS -1 NESTED +! EXIT THEN
  ROT ROT SAVE BODY GIVE-BACK  FALSE #RETURNED SLOT!  #KILLED VALUE @ NOT' #LIVE SLOT!
  RET-AT @ RET-TYPE @ V0 @ RESTORE  -1 NESTED +!  VS> !  SWAP OVER SIZE 1 PUSH-VAR ;
: ARG      ( t0 i -- type ) + ARG-TYPE. @ ;
: ?ARGS    ( f -- ) 0= IF S" no such function, or not for these types" OOPS THEN ;
: CHANGE   ( type v xt -- type )     \ each number from v
  'F !  I1 !  DUP SIZE FOR I1 @ REF 'F @ EXECUTE I1 @ REF. !  -1 I1 @ PLACE. !  1 I1 +! NEXT ;
: SINGLE   ( value -- value' ) HOW @ DUP #ABS = IF DROP ABS' ELSE OP1 THEN ;
: BUILT-IN ( name t0 v0 -- type )
  >R  DUP ARGS# 0= 0= ?ARGS  OVER KW texture2D - C U< IF R> TEXTURE EXIT THEN
  DUP 0 ARG SWAP DUP ARGS# 1 = IF DROP                                 ( name type )
    OVER KW floor - B U< IF DUP BASE-OF 1 = ?ARGS  SWAP KW floor - SINGLES + C@ DUP HOW !
      #DDX - 2 U< IF STAGE @ GLSL-ENABLED @ 1 AND AND 0= IF S" derivative extension is disabled" OOPS THEN THEN
      R> ['] SINGLE CHANGE EXIT THEN
    DUP BASE-OF 3 = OVER SIZE 1 > AND ?ARGS
    OVER KW not = IF NIP R> ['] NOT' CHANGE EXIT THEN  R> DROP
    SIZE OVER KW any = IF -1 ELSE OVER KW all = ?ARGS 0 THEN ALL' DROP BOOL' EXIT THEN
  R> DROP  DUP ARGS# 2 = ?ARGS  1 ARG  ROT                             ( type1 type2 name )
  DUP KW min = OVER KW max = OR IF KW min = IF ['] MIN' ELSE ['] MAX' THEN >R  2DUP ?ALIKE BASE-OF 1 = ?ARGS  2DUP R> EACH ?ALIKE EXIT THEN
  ROT ROT 2DUP = ?ARGS DROP SWAP                                       ( type name )
  DUP KW dot = IF DROP DUP BASE-OF 1 = ?ARGS DOT' FLOAT' EXIT THEN
  DUP KW matrixCompMult = IF DROP DUP DUP ['] FMUL EACH EXIT THEN
  DUP KW lessThan - 6 U< ?ARGS  OVER BASE-OF 4 < ?ARGS
  KW lessThan -  DUP 4 < IF OVER BASE-OF 3 < ?ARGS THEN
  DUP 0= IF DROP ['] LESS ELSE  DUP 1 = IF DROP ['] LESS= ELSE  DUP 2 = IF DROP ['] MORE ELSE  DUP 3 = IF DROP ['] MORE= ELSE
  4 = OVER BASE-OF 3 = IF IF ['] SAME-BOOL ELSE ['] XOR' THEN ELSE IF ['] SAME' ELSE ['] OTHER' THEN THEN THEN THEN THEN THEN
  >R DUP DUP R> EACH  ROWS 3 SWAP VEC ;
: CALL     ( name t0 v0 -- type )
  >R 2DUP FIND-FN ?DUP IF NIP NIP TS> @ OVER 8 + @ - R> INLINE ELSE R> BUILT-IN THEN ;

\ --- expressions ---
VARIABLE 'ASSIGN
: ASSIGN   ( -- type ) 'ASSIGN @ EXECUTE ;
: EXPRESSION ( -- type ) ASSIGN BEGIN TOK , IS WHILE SIZE NEGATE VS> +! ASSIGN REPEAT ;
: ARGUMENTS ( -- t0 v0 )             \ after the (
  TS> @ VS> @  TOK ) IS IF EXIT THEN  BEGIN ASSIGN ARG-TYPE, TOK , IS WHILE REPEAT  TOK ) NEED ;
: MADE     ( type -- type ) TOK ( NEED  TS> @ >R  ARGUMENTS CONSTRUCT  R> TS> ! ;
: #TYPES   ( -- n ) FN @ ?DUP IF 18 + @ ELSE OURS @ THEN IF 13 ELSE 12 THEN ;
: PRIMARY  ( -- type )
  P @ @  DUP 2 = IF DROP P @ 4 + @ >CONST PUSH ADVANCE FLOAT' EXIT THEN
  3 = IF P @ 4 + @ N>F >CONST PUSH ADVANCE INT' EXIT THEN
  TOK ( IS IF EXPRESSION TOK ) NEED EXIT THEN
  A-NAME  DUP KW true = IF DROP TRUE PUSH BOOL' EXIT THEN  DUP KW false = IF DROP FALSE PUSH BOOL' EXIT THEN
  DUP KW void - #TYPES U< IF KW void - 2 LSHIFT TYPES + @ REAL MADE EXIT THEN
  SIGN TOK ( = IF
    DUP LOOKUP ?DUP IF DUP 4 + @ 2 = IF NIP 8 + @ MADE EXIT THEN DROP THEN
    ADVANCE  TS> @ >R  ARGUMENTS CALL  R> TS> ! EXIT THEN
  LOOKUP DUP 0= IF S" undeclared identifier" OOPS THEN  DUP 4 + @ 1 = 0= IF S" not a variable" OOPS THEN
  DUP C + @ OVER 8 + @ DUP >R SIZE ROT 10 + @ PUSH-VAR R> ;
: OLD-PLACES ( type -- v ) SIZE VS> @ SWAP - ;
: BY-ONE   ( type step -- type )     \ ++ and --, on what is there
  OVER BASE-OF 1- 2 U< 0= IF S" wrong type" OOPS THEN
  OVER OLD-PLACES I1 !  OVER SIZE FOR DUP I1 @ REF FADD I1 @ PLACE. @ SLOT!  1 I1 +! NEXT DROP ;
: POSTFIX  ( -- type )
  PRIMARY BEGIN
    TOK [ IS IF EXPRESSION 2 ?SCALAR POP TOK ] NEED  SWAP ELEMENT  ROT >R OVER SIZE R> CHOOSE -1 ELSE
    TOK . IS IF A-NAME FIELD -1 ELSE
    TOK ++ IS IF ONE BY-ONE UNPLACED -1 ELSE
    TOK -- IS IF ONE MINUS BY-ONE UNPLACED -1 ELSE 0 THEN THEN THEN THEN WHILE REPEAT ;
: UNARY    ( -- type )
  DEEPER
  TOK - IS IF RECURSE ?NUMBERS DUP OLD-PLACES ['] MINUS CHANGE ELSE
  TOK + IS IF RECURSE ?NUMBERS UNPLACED ELSE
  TOK ! IS IF RECURSE 3 ?SCALAR POP NOT' PUSH BOOL' ELSE
  SIGN TOK ++ = SIGN TOK -- = OR IF SIGN TOK ++ = ADVANCE >R RECURSE R> IF ONE ELSE ONE MINUS THEN OVER OLD-PLACES >R BY-ONE
    R> OVER SIZE FOR DUP PLACE. @ DUP 0< 0= IF VALUE @ OVER REF. ! ELSE DROP THEN 1+ NEXT DROP UNPLACED
  ELSE POSTFIX THEN THEN THEN THEN  -1 NESTED +! ;
: APPLY    ( type1 sign type2 -- type )
  OVER TOK ^^ = IF NIP 3 ?SCALAR 3 ?SCALAR POP POP XOR' PUSH BOOL' EXIT THEN
  OVER TOK == = IF NIP EQUALS BOOL' EXIT THEN  OVER TOK != = IF NIP EQUALS POP NOT' PUSH BOOL' EXIT THEN
  OVER BINDING 8 = IF COMPARE ELSE ARITH THEN ;
VARIABLE 'BINARY
: SHORT    ( or? -- )                \ && and ||: the right side runs only if the left one, a number already, lets it
  POP SWAP  2DUP >R >R  IF NOT' THEN OPEN  R> R> 2DUP >R >R NIP
  IF 2 ELSE 4 THEN 'BINARY @ EXECUTE 3 ?SCALAR POP  R> R> IF OR' ELSE AND' THEN >R  OTHERWISE CLOSE  R> PUSH ;
: BINARY   ( binding -- type )
  UNARY SWAP BEGIN SIGN BINDING 2DUP > OVER 0= OR 0= WHILE             \ type binding theirs
    SIGN ADVANCE  DUP TOK && = OVER TOK || = OR IF NIP TOK || = ROT 3 ?SCALAR SHORT BOOL' SWAP
    ELSE SWAP 1+ RECURSE >R >R SWAP R> R> APPLY SWAP THEN
  REPEAT 2DROP ;
' BINARY 'BINARY !
: TERNARY  ( -- type )
  1 BINARY  TOK ? IS 0= IF EXIT THEN
  3 ?SCALAR POP DUP >R OPEN  ASSIGN >R OTHERWISE  TOK : NEED ASSIGN  R> 2DUP = 0= IF S" both sides of : need the same type" OOPS THEN DROP
  >R CLOSE R> R> HOW !  DUP SIZE DUP N1 !  2* VS> @ SWAP - I1 !
  N1 @ FOR HOW @ I1 @ REF I1 @ N1 @ + REF SELECT PUSH  1 I1 +! NEXT  N1 @ I1 @ N1 @ - SETTLE UNPLACED ;
: STORE    ( type -- type )          \ the last numbers go to the places of those before
  DUP OLD-PLACES DUP I2 !  OVER SIZE DUP N1 ! - I1 !  N1 @ FOR I2 @ REF I1 @ PLACE. @ SLOT!  1 I1 +!  1 I2 +! NEXT
  N1 @ I1 @ N1 @ - SETTLE UNPLACED ;
: ASSIGNMENT ( -- type )
  TERNARY  SIGN TOK = = IF ADVANCE RECURSE 2DUP = 0= IF S" wrong type in an assignment" OOPS THEN DROP STORE EXIT THEN
  SIGN DUP TOK += = OVER TOK -= = OR OVER TOK *= = OR OVER TOK /= = OR 0= IF DROP EXIT THEN
  FF AND ADVANCE  OVER DUP OLD-PLACES SWAP SIZE FOR DUP REF PUSH 1+ NEXT DROP                       ( type sign )
  OVER SWAP RECURSE ARITH  OVER = 0= IF S" wrong type in an assignment" OOPS THEN STORE ;
' ASSIGNMENT 'ASSIGN !
: CONST-VALUE ( base -- bits ) TERNARY SWAP ?SCALAR POP DUP CONSTANT? 0= IF S" must be a constant" OOPS THEN BITS ;

\ --- declarations ---
: QUALIFIERS ( -- flags )            \ 1 const, 2 uniform, 4 attribute, 8 varying, 10 invariant, 20 precision
  0 BEGIN NAME? KW const - DUP 8 U< WHILE 5 MIN 1 SWAP LSHIFT OR ADVANCE REPEAT DROP ;
VARIABLE #FIELDS   VARIABLE #STRUCTS   VARIABLE IN-STRUCT
: ARRAY?   ( type -- type' )         \ [n] after a name
  TOK [ IS IF DUP LENGTH OVER 0= OR IF S" no array of this" OOPS THEN
    2 CONST-VALUE F>N DUP 1- 1000 U< 0= IF S" bad length of an array" OOPS THEN 10 LSHIFT OR  TOK ] NEED THEN ;
VARIABLE 'STRUCT
: TYPE'    ( -- type )               \ qualifiers of precision may come before it
  QUALIFIERS 1F AND IF S" syntax error" OOPS THEN
  NAME? DUP KW void - #TYPES U< IF KW void - 2 LSHIFT TYPES + @ REAL ADVANCE EXIT THEN
  DUP KW struct = IF DROP ADVANCE 'STRUCT @ EXECUTE EXIT THEN
  LOOKUP DUP IF DUP 4 + @ 2 = 0= IF DROP 0 THEN THEN  DUP 0= IF S" syntax error: no type" OOPS THEN 8 + @ ADVANCE ;
: STRUCT   ( -- type )               \ after the word
  SIGN TOK { = IF 0 ELSE A-NAME THEN  #STRUCTS @ 3F UP-TO  1 #STRUCTS +!
  DUP C * STRUCTS + #FIELDS @ OVER !  0 OVER 4 + !  0 OVER 8 + !  >R  10 + 1 VEC                      \ name type; the struct on R
  IN-STRUCT @ IF S" a struct in a struct" OOPS THEN  1 IN-STRUCT !  TOK { NEED
  BEGIN TYPE' DUP 0= IF S" no field of this" OOPS THEN
    BEGIN A-NAME OVER ARRAY?  #FIELDS @ 3F0 UP-TO FIELD. >R  SWAP R@ !  DUP R@ 4 + !  SIZE  R> R@ 8 + @ SWAP 8 + !
      R@ 8 + @ + 1FF0 UP-TO R@ 8 + !  1 R@ 4 + +!  1 #FIELDS +!  TOK , IS WHILE REPEAT DROP
    TOK ; NEED  TOK } IS UNTIL
  0 IN-STRUCT !  R> DROP  SWAP ?DUP IF OVER 2 SWAP 0 0 ADD-SYM THEN ;
' STRUCT 'STRUCT !
: INITIAL  ( flags type -- )         \ its numbers
  TOK = IS IF  DUP LENGTH IF S" no value for an array" OOPS THEN  TERNARY OVER = 0= IF S" wrong type of a value" OOPS THEN
    DUP OLD-PLACES SWAP SIZE ROT 1 AND IF FOR DUP REF CONSTANT? 0= IF S" must be a constant" OOPS THEN 1+ NEXT DROP ELSE 2DROP THEN
  ELSE SWAP 1 AND IF S" a constant needs a value" OOPS THEN  SIZE FOR 0 PUSH NEXT THEN ;
: NEW-VAR  ( name type flags -- )    \ its numbers are the last ones
  >R DUP SIZE DUP SLOTS  OVER VS> @ SWAP - DUP VS> !  ROT FOR 2DUP REF SWAP VALUE !  1+ SWAP 1+ SWAP NEXT DROP
  OVER SIZE -  >R 1 SWAP R> R> 1 AND ADD-SYM ;
: ?VAR     ( type -- type ) DUP BASE-OF DUP 0= SWAP 4 - 2 U< OR IF S" no variable of this type" OOPS THEN ;
: DECLARE  ( type flags -- )         \ after the type: names, with values. "float, a" is one, too
  TOK , IS DROP  BEGIN 2DUP A-NAME >R SWAP ARRAY? ?VAR  2DUP INITIAL  R> ROT ROT SWAP NEW-VAR  TOK , IS WHILE REPEAT 2DROP TOK ; NEED ;

\ --- statements ---
VARIABLE 'STATEMENT
: STATEMENT ( -- ) 'STATEMENT @ EXECUTE ;
: IN-SCOPE ( xt -- ) SYM> @ >R SLOT> @ >R EXECUTE R> SLOT> ! R> SYM> ! ;
: STATEMENTS ( -- )                  \ up to the }, which stays. If not all pixels go on, the rest is an if
  BEGIN TOK } SIGN = 0= WHILE
    P @ @ 0= IF S" } missing" OOPS THEN  STATEMENT
    #LIVE VALUE @ DUP TRUE = TOK } SIGN = OR IF DROP ELSE DEEPER OPEN RECURSE OTHERWISE CLOSE -1 NESTED +! EXIT THEN
  REPEAT ;
' STATEMENTS 'STATEMENTS !
: IF'      ( -- )
  TOK ( NEED EXPRESSION 3 ?SCALAR POP TOK ) NEED
  OPEN ['] STATEMENT IN-SCOPE OTHERWISE  KW else SAYS IF ['] STATEMENT IN-SCOPE THEN CLOSE ;
: STOP     ( flag -- ) TRUE SWAP SLOT!  FALSE #LIVE SLOT! ;
: RETURN'  ( -- )
  TOK ; SIGN = IF 0 ELSE EXPRESSION THEN  RET-TYPE @ = 0= IF S" wrong type of return" OOPS THEN
  RET-TYPE @ SIZE DUP VS> @ SWAP - SWAP FOR DUP REF  RET-AT @ RET-TYPE @ SIZE + R@ - SLOT!  1+ NEXT DROP
  RET-TYPE @ SIZE NEGATE VS> +!  #RETURNED STOP ;
: GO-ON    ( -- value )              \ neither returned nor killed
  #RETURNED VALUE @ #KILLED VALUE @ OR' NOT' ;

\ for (int i = 0; i < 9; i++): all numbers are constants, so we know how often
: .LOOP    ( n -- a ) 4 * LOOP# @ 40 * LOOPS + + ;
0 CONSTANT #START  1 CONSTANT #TEST  2 CONSTANT #LIMIT  3 CONSTANT #STEP  4 CONSTANT #VAR  5 CONSTANT #BODY  6 CONSTANT #END
7 CONSTANT #TIMES  8 CONSTANT #OPS   9 CONSTANT #FROM   A CONSTANT #TO    B CONSTANT #HEAD
: HOLDS?   ( bits -- f )
  #LIMIT .LOOP @  #TEST .LOOP @
  DUP TOK < = IF DROP F< EXIT THEN   DUP TOK > = IF DROP SWAP F< EXIT THEN  DUP TOK <= = IF DROP SWAP F< 0= EXIT THEN
  DUP TOK >= = IF DROP F< 0= EXIT THEN  TOK == = IF = ELSE = 0= THEN ;
: COUNTED  ( -- )
  0 #START .LOOP @ BEGIN DUP HOLDS? WHILE #STEP .LOOP @ F+ SWAP 1+ DUP 10000 > IF S" this loop is too long" OOPS THEN SWAP REPEAT
  DROP #TIMES .LOOP ! ;
: ?FOR     ( f -- ) 0= IF S" only loops as for (int i = 0; i < 9; i++) are allowed" OOPS THEN ;
: HEADER'  ( -- )                    \ after for
  TOK ( NEED  QUALIFIERS DROP  NAME? DUP KW int = SWAP KW float = OR ?FOR  TYPE' >R
  A-NAME TOK = NEED  R@ BASE-OF CONST-VALUE #START .LOOP !  TOK ; NEED
  1 SLOTS #VAR .LOOP !  DUP 1 R@ #VAR .LOOP @ 1 ADD-SYM
  NAME? OVER = ?FOR ADVANCE  SIGN DUP BINDING 7 - 2 U< ?FOR #TEST .LOOP !  ADVANCE  R@ BASE-OF CONST-VALUE #LIMIT .LOOP !  TOK ; NEED
  SIGN DUP TOK ++ = SWAP TOK -- = OR IF SIGN ADVANCE  OVER NAME? = ?FOR ADVANCE  TOK ++ = IF 1.0 ELSE BF800000 THEN ELSE
  NAME? OVER = ?FOR ADVANCE  SIGN ADVANCE
    DUP TOK ++ = IF DROP 1.0 ELSE DUP TOK -- = IF DROP BF800000 ELSE
    DUP TOK += = IF DROP R@ BASE-OF CONST-VALUE ELSE  TOK -= = ?FOR  R@ BASE-OF CONST-VALUE 80000000 XOR THEN THEN THEN THEN
  #STEP .LOOP !  R> 2DROP  TOK ) NEED  P @ #BODY .LOOP !  COUNTED ;
: ONCE     ( -- ) #BODY .LOOP @ P !  1 IN-LOOP +!  ['] STATEMENT IN-SCOPE  -1 IN-LOOP +! ;
VARIABLE EXTRA                       \ operations of loops inside
: TRIED    ( -- )                    \ which variables change, how many operations; and it finds the end
  0 EXTRA !  NODE> @  1 TRIALS +!  1 FRAMES +!  FRAMES @ 1 = IF 0 LOG> ! THEN  LOG> @
  UNKNOWN #VAR .LOOP @ SLOT!  ONCE  P @ #END .LOOP !
  COLLECT #FROM .LOOP !  MS> @ #TO .LOOP !  -1 FRAMES +!  -1 TRIALS +!
  NODE> @ OVER - EXTRA @ + #OPS .LOOP !  0 EXTRA !  BACK-TO ;
: UNROLLED ( -- )
  #START .LOOP @ #TIMES .LOOP @ FOR
    DUP >CONST #VAR .LOOP @ SLOT!  #LIVE VALUE @ FALSE = 0= IF
      #LIVE VALUE @ OPEN ONCE OTHERWISE CLOSE  GO-ON #BROKEN VALUE @ NOT' AND' #LIVE SLOT! THEN
    #STEP .LOOP @ F+ NEXT DROP ;
: HOLDS'   ( value -- value' )       \ HOLDS?, as an operation
  #LIMIT .LOOP @ >CONST  #TEST .LOOP @
  DUP TOK < = IF DROP LESS EXIT THEN   DUP TOK > = IF DROP MORE EXIT THEN   DUP TOK <= = IF DROP LESS= EXIT THEN
  DUP TOK >= = IF DROP MORE= EXIT THEN  TOK == = IF SAME' ELSE OTHER' THEN ;
: CHANGED  ( i -- slot a ) 3 LSHIFT MERGES + DUP @ SWAP 4 + ;    \ what TRIED found; the cell is free for the PHI
: LOOPED   ( -- )
  #START .LOOP @ >CONST #VAR .LOOP @ SLOT!
  0 0 0 #TIMES .LOOP @ #LOOP FRESH #HEAD .LOOP !
  #FROM .LOOP @ BEGIN DUP #TO .LOOP @ < WHILE  DUP CHANGED OVER VALUE @ 0 0 #HEAD .LOOP @ #PHI FRESH DUP ROT !  SWAP SLOT!  1+ REPEAT DROP
  TRUE #LIVE SLOT!  FALSE #BROKEN SLOT!  FALSE #RETURNED SLOT!  FALSE #KILLED SLOT!  ONCE
  #VAR .LOOP @ VALUE @ #STEP .LOOP @ >CONST FADD DUP #VAR .LOOP @ SLOT!  HOLDS'  GO-ON AND'  #BROKEN VALUE @ NOT' AND'  PATH @ AND'
  #FROM .LOOP @ BEGIN DUP #TO .LOOP @ < WHILE  DUP CHANGED @ SWAP VALUE @ SWAP NODE 8 + !  1+ REPEAT DROP
  0 0 #HEAD .LOOP @ #UNTIL FRESH DROP
  #FROM .LOOP @ BEGIN DUP #TO .LOOP @ < WHILE  DUP CHANGED @ 0 0 #HEAD .LOOP @ #LAST FRESH SWAP SLOT!  1+ REPEAT DROP ;
: BIG?     ( n -- f ) #TIMES .LOOP @ #OPS .LOOP @ 1+ UM* IF 2DROP -1 ELSE U< THEN ;
: LOOP-IT  ( -- )                    \ as a loop if it is big; if that does not go, unrolled anyway
  300 BIG? 0= #TIMES .LOOP @ 2 < OR IF UNROLLED EXIT THEN
  1 FRAMES +!  FRAMES @ 1 = IF 0 LOG> ! THEN  LOG> @ NODE> @ #SAVED @  SAVE
  ['] LOOPED CATCH ?DUP IF
    DUP C = 0= IF THROW THEN DROP  3000 BIG? IF S" an index changes in a loop too big to unroll" OOPS THEN
    1+ #SAVED ! RESTORE  BACK-TO  COLLECT MS> !  UNROLLED
  ELSE #SAVED ! 2DROP THEN  -1 FRAMES +! ;
: FOR'     ( -- )
  LOOP# @ 1+ 1E UP-TO LOOP# !  SYM> @ >R SLOT> @ >R  HEADER' EXTRA @ >R TRIED R> EXTRA !
  TRIALS @ IF                                                          \ somebody else is trying us: only what changes
    #FROM .LOOP @ BEGIN DUP #TO .LOOP @ < WHILE  UNKNOWN OVER CHANGED DROP SLOT!  1+ REPEAT DROP
    300 BIG? IF #OPS .LOOP @ ELSE #OPS .LOOP @ #TIMES .LOOP @ * THEN EXTRA +!
  ELSE #TIMES .LOOP @ IF LOOP-IT THEN THEN
  FALSE #BROKEN SLOT!  GO-ON #LIVE SLOT!  #END .LOOP @ P !  #FROM .LOOP @ MS> !
  R> SLOT> ! R> SYM> !  -1 LOOP# +! ;

: SKIP;    ( -- ) BEGIN TOK ; IS 0= WHILE P @ @ 0= IF S" ; missing" OOPS THEN ADVANCE REPEAT ;
: TYPE?    ( -- f )                  \ does a declaration begin here?
  NAME? DUP KW const - 8 U< OVER KW struct = OR IF DROP -1 EXIT THEN
  1 NEXT-IS?  4 NEXT-IS? P @ 10 + @ TOK , = AND  OR 0= IF DROP 0 EXIT THEN  DUP KW void - #TYPES U< IF DROP -1 EXIT THEN
  LOOKUP DUP IF 4 + @ 2 = THEN ;
: ONE-STATEMENT ( -- )
  TOK { IS IF ['] STATEMENTS IN-SCOPE TOK } NEED EXIT THEN  TOK ; IS IF EXIT THEN
  KW if SAYS IF IF' EXIT THEN  KW for SAYS IF FOR' EXIT THEN  KW return SAYS IF RETURN' TOK ; NEED EXIT THEN
  KW break SAYS IF IN-LOOP @ 0= IF S" break outside of a loop" OOPS THEN #BROKEN STOP TOK ; NEED EXIT THEN
  KW continue SAYS IF IN-LOOP @ 0= IF S" continue outside of a loop" OOPS THEN FALSE #LIVE SLOT! TOK ; NEED EXIT THEN
  KW discard SAYS IF STAGE @ 0= IF S" discard in a vertex shader" OOPS THEN #KILLED STOP TOK ; NEED EXIT THEN
  NAME? DUP KW while = SWAP KW do = OR IF 0 ?FOR THEN  KW precision SAYS IF SKIP; EXIT THEN
  TYPE? IF QUALIFIERS DUP 1E AND IF S" only outside of functions" OOPS THEN  TYPE' SWAP
    OVER 0= IF S" no variable of this type" OOPS THEN  TOK ; IS IF 2DROP ELSE DECLARE THEN EXIT THEN
  EXPRESSION SIZE NEGATE VS> +!  TOK ; NEED ;
: STATEMENT' DEEPER ONE-STATEMENT -1 NESTED +! ;
' STATEMENT' 'STATEMENT !

\ --- globals. The interface goes to the memory that stays, a record for each name:
\ 0 bytes, 4 class (2 uniform, 4 attribute, 8 varying), 8 type, C base, 10 length of the name, 14 the name ---
: KEEP,    ( n -- ) KEPT> @ DUP 4 + KEPT-END @ U< 0= IF S" no memory left for shaders" OOPS THEN !  4 KEPT> +! ;
: KEEP-TEXT ( a u -- ) DUP KEPT> @ + 8 + KEPT-END @ U< 0= IF S" no memory left for shaders" OOPS THEN
  DUP >R KEPT> @ SWAP MOVE  0 KEPT> @ R@ + C!  R> 3 + -4 AND KEPT> +! ;
120 BUFFER TITLE   VARIABLE TITLE#   VARIABLE CLASS
: TITLE+   ( a u -- ) DUP TITLE# @ + 100 UP-TO DROP  TITLE TITLE# @ + SWAP DUP TITLE# +! MOVE ;
: DIGITS,  ( n -- ) A U/MOD ?DUP IF RECURSE THEN 30 + TITLE TITLE# @ + C! 1 TITLE# +! ;
: RECORD,  ( type base -- )
  TITLE# @ 17 + -4 AND KEEP,  CLASS @ KEEP,  SWAP KEEP, KEEP,  TITLE# @ KEEP,  TITLE TITLE# @ KEEP-TEXT ;
: RECORDS, ( type base -- base' )    \ structs in pieces, as WebGL names them: lights[1].color
  1 LABOUR  OVER STRUCT? 0= IF 2DUP RECORD, SWAP SIZE + EXIT THEN  TITLE# @ >R
  OVER LENGTH ?DUP IF 0 SWAP FOR                                       ( type base i )
      R> R@ TITLE# ! >R  S" [" TITLE+ DUP DIGITS, S" ]" TITLE+  >R OVER FFFF AND SWAP RECURSE R> 1+ NEXT DROP
  ELSE OVER STRUCT. DUP @ SWAP 4 + @ FOR                               ( type base field )
      R> R@ TITLE# ! >R  S" ." TITLE+ DUP FIELD. @ SPELLED TITLE+  DUP >R FIELD. 4 + @ SWAP RECURSE R> 1+ NEXT DROP THEN
  R> TITLE# !  NIP ;
VARIABLE U>   VARIABLE A>   VARIABLE V>     \ numbers of uniforms and varyings, fours of attributes
100 BUFFER OUT-SLOTS                 \ of the vertex shader's varyings
: UNIFORMS ( type -- )               \ push them
  DUP LENGTH 1 MAX FOR  FFFF AND DUP STRUCT? IF
      DUP STRUCT. DUP @ SWAP 4 + @ FOR DUP FIELD. 4 + @ RECURSE 1+ NEXT DROP
    ELSE DUP ROWS OVER COLUMNS * FOR
      0 0 0 U> @ FFF UP-TO 4 PICK BASE-OF 4 - 2 U< IF #SAMPLER ELSE #UNI THEN SHARED OVER BASE-OF 3 = IF FALSE OTHER' THEN PUSH  1 U> +! NEXT THEN NEXT DROP ;
: A-UNIFORM ( name type -- ) DUP 0= IF ?VAR THEN  DUP U> @ RECORDS, DROP  DUP UNIFORMS 1 NEW-VAR ;
: INPUTS   ( first n -- ) FOR 0 0 0 3 PICK #IN SHARED PUSH 1+ NEXT DROP ;
: ?REALS   ( type -- type ) DUP BASE-OF 1 = 0= IF S" attributes and varyings are floats" OOPS THEN ;
: AN-ATTRIBUTE ( name type -- )
  ?REALS  STAGE @ OVER LENGTH OR IF S" wrong place for an attribute" OOPS THEN
  DUP A> @ 4 * RECORD,  DUP COLUMNS FOR  A> @ F UP-TO 4 * OVER ROWS INPUTS  1 A> +! NEXT  1 NEW-VAR ;
: A-VARYING ( name type -- )
  ?REALS  DUP V> @ RECORD,  V> @ I2 !  DUP SIZE V> @ + 40 UP-TO V> !
  STAGE @ IF I2 @ OVER SIZE INPUTS 1 ELSE
    SLOT> @ I1 !  DUP SIZE FOR 0 PUSH  I1 @ I2 @ 2 LSHIFT OUT-SLOTS + !  1 I1 +!  1 I2 +! NEXT  0 THEN NEW-VAR ;
: INTERFACE ( type flags -- )
  E AND DUP CLASS !  DUP 2 = IF DROP ['] A-UNIFORM ELSE DUP 4 = IF DROP ['] AN-ATTRIBUTE ELSE
    8 = 0= IF S" syntax error" OOPS THEN ['] A-VARYING THEN THEN  SWAP
  TOK , IS DROP  BEGIN DUP A-NAME  0 TITLE# !  DUP SPELLED TITLE+  SWAP ARRAY?  3 PICK EXECUTE  TOK , IS WHILE REPEAT 2DROP  TOK ; NEED ;

: CHECK-IT ( f -- )                  \ compile a function for arguments that we do not know, only for its errors
  SAVE  1 TRIALS +!  1 CHECKING !  1 FRAMES +!  0 LOG> !  NODE> @ SWAP  FLOAT' NEW-GEN !
  TS> @ VS> @  2 PICK DUP C + @ SWAP 8 + @ FOR DUP PARAM. @ DUP ARG-TYPE, UNKNOWNS 1+ NEXT DROP  BODY  P @ SWAP
  0 COLLECT MS> !  BACK-TO  RESTORE P !  -1 TRIALS +!  0 CHECKING ! ;
: PAST-IT  ( -- )                    \ to the } of this {
  0 BEGIN P @ @ 0= IF S" } missing" OOPS THEN  SIGN TOK { = IF 1+ THEN  SIGN TOK } = IF 1- THEN  DUP WHILE ADVANCE REPEAT DROP ;
: SAME-PARAMS? ( f f' -- f )
  OVER @ OVER @ = 2 PICK 8 + @ 2 PICK 8 + @ = AND 0= IF 2DROP 0 EXIT THEN
  OVER 8 + @ >R  C + @ SWAP C + @ R> FOR OVER PARAM. @ OVER PARAM. @ = 0= IF 2DROP R> DROP 0 EXIT THEN 1+ SWAP 1+ SWAP NEXT 2DROP -1 ;
: DECLARED ( f -- f' )               \ if its head was there before, that one
  #FUNCS @ 1- BEGIN DUP WHILE 1-  2DUP FUNC. DUP 18 + @ IF 2DROP 0 ELSE SAME-PARAMS? THEN IF NIP FUNC.  -1 #FUNCS +! EXIT THEN REPEAT DROP ;
: FUNCTION ( type -- )
  A-NAME  #FUNCS @ FF UP-TO FUNC. >R  1 #FUNCS +!  R@ !  R@ 4 + !  0 R@ 8 + !  #PARAMS @ R@ C + !  0 R@ 10 + !  OURS @ R@ 18 + !
  TOK ( NEED  NAME? KW void = 1 NEXT-IS? 0= AND IF ADVANCE THEN  TOK ) IS 0= IF
    BEGIN  QUALIFIERS DROP  KW in SAYS IF 1 ELSE KW out SAYS IF 2 ELSE KW inout SAYS IF 3 ELSE 1 THEN THEN THEN
      TYPE' DUP 0= IF ?VAR THEN  NAME? DUP IF ADVANCE THEN  SWAP ARRAY?  #PARAMS @ 3F0 UP-TO PARAM.   \ how name type a
      DUP >R !  R@ 8 + !  R> 4 + !  1 #PARAMS +!  1 R@ 8 + +!  TOK , IS WHILE REPEAT  TOK ) NEED THEN
  R> DECLARED  TOK ; IS IF DROP EXIT THEN
  SIGN TOK { = 0= IF S" syntax error" OOPS THEN  DUP 10 + @ IF S" this function exists already" OOPS THEN  P @ OVER 10 + !
  OURS @ IF DROP PAST-IT ELSE CHECK-IT THEN  TOK } NEED ;
: NEXT-SIGN ( -- tv | 0 ) P @ C + DUP @ 4 = IF 4 + @ ELSE DROP 0 THEN ;
: GLOBAL   ( -- )
  0 INSIDE !  TOK ; IS IF EXIT THEN  KW precision SAYS IF SKIP; EXIT THEN
  QUALIFIERS  DUP 10 = NEXT-SIGN TOK ; = NEXT-SIGN TOK , = OR AND IF DROP SKIP; EXIT THEN
  TYPE'  TOK ; IS IF 2DROP EXIT THEN  NEXT-SIGN TOK ( = IF NIP FUNCTION EXIT THEN
  SWAP DUP E AND IF INTERFACE ELSE DECLARE THEN ;

\ --- what the language brings along. G: float, vec2, vec3 or vec4, whatever the biggest argument is ---
: |        ( "line" -- ) A PARSE S, A C, ;
CREATE OUR-TEXT
| #define GL_ES 1
| #define __VERSION__ 100
| #define GL_FRAGMENT_PRECISION_HIGH 1
| const int gl_MaxVertexAttribs=16; const int gl_MaxVertexUniformVectors=240; const int gl_MaxVaryingVectors=15;
| const int gl_MaxVertexTextureImageUnits=0; const int gl_MaxCombinedTextureImageUnits=16; const int gl_MaxTextureImageUnits=16;
| const int gl_MaxFragmentUniformVectors=224; const int gl_MaxDrawBuffers=1;
| G radians(G x){return x*.01745329252;} G degrees(G x){return x*57.295779513;}
| G ceil(G x){return -floor(-x);}
| G fract(G x){return x-floor(x);} G mod(G x,G y){return x-y*floor(x/y);}
| G clamp(G x,G a,G b){return min(max(x,a),b);} G mix(G a,G b,G t){return a+(b-a)*t;}
| G step(G e,G x){return G(greaterThanEqual(x,G(e)));}
| G smoothstep(G a,G b,G x){G t=min(max((x-a)/(b-a),0.),1.);return t*t*(3.-2.*t);}
| G exp(G x){return exp2(x*1.4426950409);} G log(G x){return log2(x)*.6931471806;} G pow(G x,G y){return exp2(y*log2(x));}
| G tan(G x){return sin(x)/cos(x);}
| G acos(G x){G a=abs(x),r=sqrt(max(1.-a,0.))*(1.5707288+a*(-.2121144+a*(.0742610-a*.0187293)));
|  return mix(r,3.1415927-r,G(lessThan(x,G(0.))));}
| G asin(G x){return 1.5707963-acos(x);}
| G atan(G y,G x){G a=abs(x),b=abs(y),t=min(a,b)/max(max(a,b),1e-30),s=t*t,
|  r=t*(.9999793+s*(-.3326756+s*(.1938925+s*(-.1173503+s*(.0536814-s*.0121323)))));
|  r=mix(r,1.5707963-r,G(greaterThan(b,a))); r=mix(r,3.1415927-r,G(lessThan(x,G(0.)))); return mix(r,-r,G(lessThan(y,G(0.))));}
| G atan(G y){return atan(y,G(1.));}
| float length(G a){return sqrt(dot(a,a));} float distance(G a,G b){return length(a-b);}
| G normalize(G a){return a*inversesqrt(dot(a,a));}
| vec3 cross(vec3 a,vec3 b){return a.yzx*b.zxy-a.zxy*b.yzx;}
| G faceforward(G n,G i,G r){return dot(r,i)<0.?n:-n;} G reflect(G i,G n){return i-2.*dot(n,i)*n;}
| G refract(G i,G n,float e){float d=dot(n,i),k=1.-e*e*(1.-d*d);return k<0.?G(0.):e*i-(e*d+sqrt(k))*n;}
| G fwidth(G x){return abs(dFdx(x))+abs(dFdy(x));}
HERE OUR-TEXT - CONSTANT OUR-TEXT#

\ --- a whole shader ---
: OURS-DONE ( -- )                   \ variables that every shader has
  STAGE @ IF
    0 PUSH 0 PUSH 0 PUSH 0 PUSH  KW gl_FragColor 1401 0 NEW-VAR
    KW gl_FragData 1 11401 SLOT> @ 4 - 0 ADD-SYM
    100 4 INPUTS KW gl_FragCoord 1401 1 NEW-VAR  104 1 INPUTS KW gl_FrontFacing BOOL' 1 NEW-VAR
    105 2 INPUTS KW gl_PointCoord 1201 1 NEW-VAR
  ELSE 0 PUSH 0 PUSH 0 PUSH 0 PUSH KW gl_Position 1401 0 NEW-VAR  0 PUSH KW gl_PointSize FLOAT' 0 NEW-VAR THEN ;
VARIABLE OUTPUT                      \ slot of gl_Position, before gl_PointSize, or gl_FragColor
: RESULT   ( value n -- ) >R 0 0 R> #RESULT FRESH DROP ;
: RESULTS  ( slot first n -- ) FOR OVER VALUE @ OVER RESULT 1+ SWAP 1+ SWAP NEXT 2DROP ;
: PARSED   ( -- )                    \ from tokens to nodes
  0 #FUNCS ! 0 #PARAMS ! 0 #STRUCTS ! 0 #FIELDS ! 0 IN-STRUCT ! 0 SYM> ! 0 LOCAL0 ! 0 GLOBALS ! 0 INSIDE ! 0 FN ! 0 U> ! 0 A> ! 0 V> !
  0 VS> ! 0 TS> ! 0 MS> ! 0 LOG> ! 0 FRAMES ! 0 TRIALS ! 0 CHECKING ! 0 #SAVED ! 0 NESTED ! 0 LOOP# ! 0 IN-LOOP ! 0 STAMP !
  STAMPS 8000 ERASE  FIRST-NODES  TRUE PATH !  110E GEN !  FLOAT' NEW-GEN !
  TRUE 0 VALUE !  FALSE 1 VALUE !  FALSE 2 VALUE !  FALSE 3 VALUE !  4 SLOT> !
  TOKENS P !  1 OURS !  BEGIN P @ OUTPUT @ U< WHILE GLOBAL REPEAT  0 OURS !  SLOT> @ OUTPUT !  OURS-DONE
  1 LINE !  BEGIN P @ @ WHILE GLOBAL REPEAT
  KW main TS> @ FIND-FN DUP 0= IF S" main is missing" OOPS THEN  DUP 4 + @ OVER 18 + @ OR IF S" main is not void" OOPS THEN
  TS> @ VS> @ INLINE DROP
  OUTPUT @ 0 STAGE @ IF 4 RESULTS  #KILLED VALUE @ DUP FALSE = IF DROP ELSE 0 0 0 #KILL FRESH DROP THEN
  ELSE 4 RESULTS  OUTPUT @ 4 + VALUE @ DUP FALSE = IF DROP ELSE 4 RESULT THEN  V> @ BEGIN DUP WHILE 1- DUP 2 LSHIFT OUT-SLOTS + @ VALUE @ OVER 8 + RESULT REPEAT DROP THEN ;

\ --- only what is needed, in the memory that stays: 14 bytes for a node: op a b c d ---
VARIABLE AGAIN
: USED     ( value -- a ) NODE 1C + ;
: WANT     ( value -- ) USED DUP @ IF DROP ELSE 1 SWAP ! 1 AGAIN ! THEN ;
: IN-LOOP? ( op -- f ) DUP #PHI = OVER #UNTIL = OR SWAP #LAST = OR ;
: WANTED   ( -- )                    \ marks what the results need
  NODE> @ FOR 0 R@ 1- 2* USED ! NEXT  0 WANT
  BEGIN 0 AGAIN !  NODE> @ FOR R@ 1- 2*                                ( value )
      DUP OP@ DUP #RESULT = OVER #KILL = OR IF OVER USED 1 SWAP ! THEN
      #UNTIL = IF DUP NODE 10 + @ USED @ IF 1 OVER USED ! THEN THEN
      DUP USED @ IF DUP NODE  DUP 4 + @ WANT  DUP 8 + @ WANT  DUP C + @ WANT  DUP @ IN-LOOP? IF DUP 10 + @ WANT THEN DROP THEN DROP
  NEXT AGAIN @ WHILE REPEAT ;
: RENAMED  ( value -- value' ) DUP 1 AND SWAP NODE 18 + @ 2* OR ;
: TIMES-UP ( a b -- n ) UM* IF DROP -1 THEN 7FFFFFFF OVER U< IF DROP 7FFFFFFF THEN ;
VARIABLE COST   VARIABLE OFTEN
40 CONSTANT HEAD#                    \ a shader: 0 stage 4 how many nodes 8 where C records 10 their end 14 numbers of uniforms
: NUMBERED ( -- n )                  \ 18 of varyings 1C operations at most 20 attributes 24 what glsla4.fth made
  0 COST !  1 OFTEN !  0 0 BEGIN DUP NODE> @ < WHILE                   ( new i )
    DUP 2* USED @ IF
      2DUP 2* NODE 18 + !  SWAP 1+ SWAP  DUP 2* NODE DUP @             ( new i node op )
      DUP #LOOP = IF OFTEN @ 2 PICK 14 + !  OVER 10 + @ OFTEN @ TIMES-UP OFTEN ! THEN
      DUP #UNTIL = IF OVER 10 + @ NODE 14 + @ OFTEN ! THEN
      DUP 40 < SWAP #TEX = OR IF COST @ OFTEN @ + 7FFFFFFF OVER U< IF DROP 7FFFFFFF THEN COST ! THEN  DROP THEN
    1+ REPEAT DROP ;
: PACKED   ( records -- s )
  WANTED NUMBERED  KEPT> @ >R  STAGE @ KEEP,  DUP KEEP,  R@ HEAD# + KEEP,  SWAP KEEP,  R@ KEEP,  U> @ KEEP,  V> @ KEEP,  COST @ KEEP,
  A> @ KEEP,  7 FOR 0 KEEP, NEXT  DROP
  0 BEGIN DUP NODE> @ < WHILE  DUP 2* DUP USED @ IF NODE
      DUP @ KEEP,  DUP 4 + @ RENAMED KEEP,  DUP 8 + @ RENAMED KEEP,  DUP C + @ RENAMED KEEP,
      DUP 10 + @ SWAP @ IN-LOOP? IF RENAMED THEN KEEP, ELSE DROP THEN  1+ REPEAT DROP  R> ;

\ --- the words for others ---
200 BUFFER MESSAGE   VARIABLE MESSAGE#   0 MESSAGE# !
: MESSAGE+ ( a u -- ) 1F0 MESSAGE# @ - 0 MAX MIN  DUP >R MESSAGE MESSAGE# @ + SWAP MOVE  R> MESSAGE# +! ;
: MESSAGE. ( n -- ) A U/MOD ?DUP IF RECURSE THEN 30 + MESSAGE# @ MESSAGE + C! 1 MESSAGE# +! ;
: GLSL-LOG ( -- a u ) MESSAGE MESSAGE# @ ;
: GLSL-OPEN ( a n -- )
  FLOATS-ON  DUP AREA# < IF S" too little memory for shaders" ERROR THEN  OVER + KEPT-END !  DUP AREA !  AREA# + KEPT> ! ;
VARIABLE TEXT-A   VARIABLE TEXT-U
: COMPILED ( -- s )
  KEPT> @  0 #NAMES !  HEADS 1000 ERASE  0 #TOKENS !  0 #MACROS !  0 MT> !  0 MT0 !  0 WORK !  0 NESTED !  0 LINE !  0 NEAR !
  KEYS BEGIN DUP C@ WHILE COUNT 2DUP INTERN DROP + REPEAT DROP
  1 OURS !  OUR-TEXT OUR-TEXT# TOKENIZE  #TOKENS @ C * TOKENS + OUTPUT !
  GLSL-AVAILABLE @ 1 AND IF S" #define GL_OES_standard_derivatives 1" TOKENIZE THEN
  GLSL-AVAILABLE @ 2 AND IF S" #define GL_EXT_shader_texture_lod 1" TOKENIZE THEN
  0 GLSL-ENABLED !  0 OURS !  1 LINE !  TEXT-A @ TEXT-U @ TOKENIZE  0 TV !  TOKEN,  PARSED PACKED ;
: COMPLAIN ( a u -- )
  S" ERROR: 0:" MESSAGE+ LINE @ MESSAGE.  S" : '" MESSAGE+  NEAR @ ?DUP IF SPELLED 40 MIN MESSAGE+ THEN  S" ' : " MESSAGE+  MESSAGE+
  S"  " MESSAGE+  A MESSAGE MESSAGE# @ + 1- C! ;
: GLSL-COMPILE-EXT ( a u kind available -- s | 0 )
  GLSL-AVAILABLE ! STAGE !  TEXT-U !  TEXT-A !  0 MESSAGE# !  KEPT> @ >R
  ['] COMPILED CATCH ?DUP IF
    R> KEPT> !  DUP 11 = IF DROP OOPS-A @ OOPS-U @ ELSE C = 0= IF -1 THROW THEN S" this index must be a constant" THEN COMPLAIN 0
  ELSE R> DROP THEN ;
: GLSL-COMPILE ( a u kind -- s | 0 ) 3 GLSL-COMPILE-EXT ;
: GLSL-COST ( s -- n ) 1C + @ ;

\ A program: 0 and 4 its shaders, 8 how many numbers of uniforms, C records 10 their end, 14 the uniforms, 18 and 1C the program's number
\ for each of a shader's, 20 the vertex shader's varying for each of the fragment shader's, 24.. for who runs it
VARIABLE PROGRAM   VARIABLE UNIFORM#
: GLSL-NAME ( record -- a u ) DUP 14 + SWAP 10 + @ ;
: GLSL-TYPE ( record -- type ) 8 + @ ;
: GLSL-BASE ( record -- n ) C + @ ;
: RECORD?  ( a u class from to -- record | 0 )
  CLASS !  >R >R NU ! NA ! R> R>  BEGIN DUP CLASS @ < WHILE            \ class record
    2DUP 4 + @ = IF DUP GLSL-NAME NU @ = IF NA @ NU @ SAME ELSE DROP 0 THEN IF NIP EXIT THEN THEN  DUP @ + REPEAT 2DROP 0 ;
: LINK-OOPS ( record a u -- ) 0 MESSAGE# !  MESSAGE+  GLSL-NAME MESSAGE+  11 THROW ;
: ZEROS,   ( n -- a ) KEPT> @ SWAP FOR 0 KEEP, NEXT ;
: MAP!     ( n i map -- ) SWAP 2 LSHIFT + ! ;
: RECORDS. ( s -- end first ) DUP 10 + @ SWAP C + @ ;
: COPY-RECORD ( record base -- record' )
  KEPT> @ >R  OVER @ KEEP,  OVER 4 + @ KEEP,  OVER GLSL-TYPE KEEP,  KEEP,  GLSL-NAME DUP KEEP, KEEP-TEXT  R> ;
: ADD-UNIFORMS ( s map -- )          \ those of one shader; the other's may be the same
  SWAP RECORDS. BEGIN 2DUP > WHILE                                     \ map end record
    DUP 4 + @ 2 = IF
      DUP GLSL-NAME 2 PROGRAM @ C + @ KEPT> @ RECORD? ?DUP IF
        2DUP GLSL-TYPE SWAP GLSL-TYPE = 0= IF DROP S" different types of uniform " LINK-OOPS THEN
      ELSE DUP UNIFORM# @ COPY-RECORD  OVER GLSL-TYPE SIZE UNIFORM# +! THEN
      GLSL-BASE I2 !  DUP GLSL-BASE I1 !  DUP GLSL-TYPE SIZE FOR I2 @ I1 @ 4 PICK MAP!  1 I1 +!  1 I2 +! NEXT
    THEN DUP @ + REPEAT 2DROP DROP ;
: READS?   ( record s -- f )         \ does a shader read this input?
  DUP 8 + @ SWAP 4 + @ FOR ( record node )
    DUP @ #IN = IF 2DUP 10 + @ OVER GLSL-BASE - SWAP GLSL-TYPE SIZE U< IF 2DROP R> DROP -1 EXIT THEN THEN  14 + NEXT 2DROP 0 ;
: ADD-VARYINGS ( vs fs -- )
  DUP RECORDS. BEGIN 2DUP > WHILE                                      \ vs fs end record
    DUP 4 + @ 8 = IF
      DUP GLSL-NAME 8 6 PICK RECORDS. SWAP RECORD? ?DUP IF
        2DUP GLSL-TYPE SWAP GLSL-TYPE = 0= IF DROP S" different types of varying " LINK-OOPS THEN
        GLSL-BASE I2 !  DUP GLSL-BASE I1 !  DUP GLSL-TYPE SIZE FOR I2 @ I1 @ PROGRAM @ 20 + @ MAP!  1 I1 +!  1 I2 +! NEXT
      ELSE DUP 3 PICK READS? IF S" the vertex shader has no varying " LINK-OOPS THEN THEN
    THEN DUP @ + REPEAT 2DROP 2DROP ;
: ADD-ATTRIBUTES ( s -- ) RECORDS. BEGIN 2DUP > WHILE DUP 4 + @ 4 = IF DUP DUP GLSL-BASE COPY-RECORD DROP THEN DUP @ + REPEAT 2DROP ;
: LINKED   ( vs fs -- p )
  KEPT> @ PROGRAM !  0 UNIFORM# !  OVER KEEP,  DUP KEEP,  E ZEROS, DROP
  OVER 14 + @ ZEROS, PROGRAM @ 18 + !  DUP 14 + @ ZEROS, PROGRAM @ 1C + !  40 ZEROS, PROGRAM @ 20 + !
  KEPT> @ PROGRAM @ C + !
  OVER PROGRAM @ 18 + @ ADD-UNIFORMS  DUP PROGRAM @ 1C + @ ADD-UNIFORMS  OVER ADD-ATTRIBUTES  KEPT> @ PROGRAM @ 10 + !
  UNIFORM# @ DUP PROGRAM @ 8 + !  1+ ZEROS, PROGRAM @ 14 + !  ADD-VARYINGS  PROGRAM @ ;
: GLSL-LINK ( vs fs -- p | 0 )
  0 MESSAGE# !  KEPT> @ >R  ['] LINKED CATCH DUP IF
    DUP 11 = 0= IF THROW THEN  DROP 2DROP  MESSAGE# @ 0= IF OOPS-A @ OOPS-U @ MESSAGE+ THEN  R> KEPT> ! 0 ELSE DROP R> DROP THEN ;
: UNIFORM-AT ( n p -- a ) 14 + @ SWAP 2 LSHIFT + ;
: GLSL-EACH ( xt class p -- )        \ xt ( record -- )
  RECORDS. BEGIN 2DUP > WHILE  DUP 4 + @ 3 PICK = IF DUP 4 PICK EXECUTE THEN  DUP @ + REPEAT 2DROP 2DROP ;
: LAST-INDEX ( a u -- a u' n | a u -1 )  \ [n] taken off
  0 I1 !  1 S1 !  2DUP 1- + C@ 5D = 0= IF -1 EXIT THEN  1-
  BEGIN DUP IF 2DUP 1- + C@ ELSE 0 THEN DUP DIGIT? WHILE 30 - S1 @ * I1 +!  S1 @ A * S1 !  1- REPEAT
  5B = IF 1- I1 @ ELSE -1 THEN ;
: GLSL-FIND ( a u class p -- base type | -1 0 ) \ also "lights[2].color" and "steps[3]", whose type is an array of the rest
  PROGRAM !  C1 !  2DUP C1 @ PROGRAM @ RECORDS. SWAP RECORD? ?DUP IF NIP NIP DUP GLSL-BASE SWAP GLSL-TYPE EXIT THEN
  LAST-INDEX DUP ROW !  0< IF 2DROP -1 0 EXIT THEN
  C1 @ PROGRAM @ RECORDS. SWAP RECORD? DUP IF
    DUP GLSL-TYPE LENGTH ROW @ - DUP 0 > IF
      10 LSHIFT OVER GLSL-TYPE FFFF AND OR SWAP GLSL-BASE OVER FFFF AND SIZE ROW @ * + SWAP EXIT THEN DROP THEN DROP -1 0 ;
NATIVE-OFF
