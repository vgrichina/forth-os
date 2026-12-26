\ glslpre.fth: the first part of glsl.fth: memory, errors, names, tokens, the preprocessor, values, types, slots.
HEX  NATIVE-ON

\ --- memory: AREA for one compilation, behind it what stays ---
VARIABLE AREA   VARIABLE KEPT>   VARIABLE KEPT-END
: NODES    AREA @ ;                  \ 4000 of 20 bytes: op a b c d, next with the same hash, two for whoever comes later
: TOKENS   AREA @ 80000 + ;          \ 4000 of C bytes: kind value line
: M-TOKENS AREA @ B0000 + ;          \ of macros and their arguments: 2000 of 8 bytes: kind value
: VALUES   AREA @ C0000 + ;          \ of slots: 2000 cells each
: OTHERS   AREA @ C8000 + ;
: STAMPS   AREA @ D0000 + ;
: LOG      AREA @ D8000 + ;          \ 4000 times: slot, its value before
: REFS     AREA @ F8000 + ;          \ the numbers of expressions: who computes them, and the slot they come from, or -1
: PLACES   AREA @ 100000 + ;
: MERGES   AREA @ 108000 + ;         \ 2000 times: slot value
: SYMBOLS  AREA @ 118000 + ;         \ 800 of 20 bytes: name kind type slot flags
: NAMES    AREA @ 128000 + ;         \ 1000 of 10 bytes: address length next macro
: HEADS    AREA @ 138000 + ;         \ of names with the same hash, 400 cells
: BUCKETS  AREA @ 139000 + ;         \ of nodes, 1000 cells
: MACROS   AREA @ 13D000 + ;         \ 400 of 10 bytes: name parameters from to
: FUNCS    AREA @ 141000 + ;         \ 100 of 20 bytes: name type parameters first body busy
: PARAMS   AREA @ 143000 + ;         \ 400 of C bytes: type how name
: FIELDS   AREA @ 146000 + ;         \ 400 of C bytes: name type offset
: STRUCTS  AREA @ 149000 + ;         \ 40 of C bytes: first field, how many, size
: SOURCES  AREA @ 149400 + ;         \ 40 of 14 bytes: where tokens come from: from to up macro arguments
: ARG-TYPES AREA @ 14A000 + ;        \ 400 cells
: LOOPS    AREA @ 14B000 + ;         \ 20 of 40 bytes
14E000 CONSTANT AREA#

\ --- errors ---
VARIABLE LINE   VARIABLE NEAR        \ the last name we saw
VARIABLE OOPS-A   VARIABLE OOPS-U   VARIABLE WORK
: OOPS     ( a u -- ) OOPS-U ! OOPS-A ! 11 THROW ;
: LABOUR   ( n -- ) WORK +!  WORK @ 400000 U< 0= IF S" too much work" OOPS THEN ;
: UP-TO    ( n limit -- n ) OVER U< IF S" shader too big" OOPS THEN ;

\ --- names, each has a number; those that we know have the first ones, in this order ---
: NAME.    ( id -- a ) 4 LSHIFT NAMES + ;
VARIABLE #NAMES   VARIABLE NA   VARIABLE NU
: HASHED   ( a u -- h ) 0 ROT ROT FOR COUNT ROT 1F * + SWAP NEXT DROP 3FF AND ;
: SAME     ( a a' u -- f ) FOR OVER C@ OVER C@ = 0= IF 2DROP R> DROP 0 EXIT THEN 1+ SWAP 1+ SWAP NEXT 2DROP -1 ;
: INTERN   ( a u -- id )
  100 UP-TO  NU ! NA !  NA @ NU @ HASHED 2 LSHIFT HEADS +
  DUP @ BEGIN DUP WHILE
    DUP NAME. DUP 4 + @ NU @ = IF @ NA @ NU @ SAME ELSE DROP 0 THEN IF NIP EXIT THEN
  NAME. 8 + @ REPEAT DROP
  #NAMES @ 1+ FFF UP-TO DUP #NAMES !  NA @ OVER NAME. !  NU @ OVER NAME. 4 + !  OVER @ OVER NAME. 8 + !
  0 OVER NAME. C + !  DUP ROT ! ;
: SPELLED  ( id -- a u ) NAME. DUP @ SWAP 4 + @ ;
: KEYS,    BEGIN PARSE-NAME OVER C@ 2E = 0= WHILE DUP C, S, REPEAT 2DROP ;
CREATE KEYS KEYS,
  void float int bool vec2 vec3 vec4 ivec2 ivec3 ivec4 bvec2 bvec3 bvec4 mat2 mat3 mat4 sampler2D samplerCube G
  floor abs sign inversesqrt sqrt exp2 log2 sin cos dFdx dFdy
  texture2D texture2DProj texture2DLod texture2DProjLod textureCube textureCubeLod
  texture2DLodEXT texture2DProjLodEXT textureCubeLodEXT texture2DGradEXT texture2DProjGradEXT textureCubeGradEXT
  min max dot any all not lessThan lessThanEqual greaterThan greaterThanEqual equal notEqual matrixCompMult
  const uniform attribute varying invariant lowp mediump highp in out inout
  precision struct if else for while do return break continue discard true false
  define undef ifdef ifndef elif endif error pragma extension version line defined __LINE__
  main gl_Position gl_PointSize gl_FragColor gl_FragData gl_FragCoord gl_FrontFacing gl_PointCoord
  GL_OES_standard_derivatives GL_EXT_shader_texture_lod require enable warn disable . 0 C,
: FIND-KEY ( a u -- id )
  NU ! NA !  1 KEYS BEGIN DUP C@ WHILE
    DUP C@ NU @ = IF DUP 1+ NA @ NU @ SAME IF DROP EXIT THEN THEN  COUNT + SWAP 1+ SWAP
  REPEAT 2DROP S" no such key" ERROR ;
: LIT      ( n -- ) STATE @ IF [COMPILE] LITERAL THEN ;
: KW       ( "key" -- id ) PARSE-NAME FIND-KEY LIT ; IMMEDIATE
: TOK      ( "sign" -- n ) PARSE-NAME 0 SWAP FOR OVER R@ 1- + C@ SWAP 8 LSHIFT OR NEXT NIP LIT ; IMMEDIATE   \ < 3C, <= 3D3C

\ --- tokens of the text: kind 0 end, 1 name, 2 float, 3 int, 4 sign, 5 parameter of a macro, 6 end of a # line ---
VARIABLE TEXT>   VARIABLE TEXT-END   VARIABLE FRESH-LINE   VARIABLE FIRST   VARIABLE DIR   VARIABLE TK   VARIABLE TV
: C?       ( -- c | 0 ) TEXT> @ DUP TEXT-END @ U< IF C@ ELSE DROP 0 THEN ;
: C2?      ( -- c | 0 ) TEXT> @ 1+ DUP TEXT-END @ U< IF C@ ELSE DROP 0 THEN ;
: C+       ( -- ) TEXT> @ TEXT-END @ U< IF 1 TEXT> +! THEN ;
: BLANK    ( -- f )                  \ one is skipped
  C? DUP A = IF DROP DIR @ IF 0 EXIT THEN  1 LINE +!  -1 FRESH-LINE !  C+ -1 EXIT THEN
  DUP 2F = C2? 2A = AND IF DROP C+ C+
    BEGIN C? 0= IF S" comment without end" OOPS THEN  C? 2A = C2? 2F = AND 0= WHILE C? A = IF 1 LINE +! THEN C+ REPEAT C+ C+ -1 EXIT THEN
  DUP 2F = C2? 2F = AND IF DROP BEGIN C? DUP A = SWAP 0= OR 0= WHILE C+ REPEAT -1 EXIT THEN
  DUP 5C = C2? A = AND IF DROP C+ C+ 1 LINE +! -1 EXIT THEN
  DUP 20 = SWAP 9 - 5 U< OR DUP IF C+ THEN ;
: DIGIT?   ( c -- f ) 30 - A U< ;
: LETTER?  ( c -- f ) DUP 5F = SWAP 20 OR 61 - 1A U< OR ;
VARIABLE DIGITS   VARIABLE POWER   VARIABLE POINT
: DIGITS+  ( n -- )                  \ n: what a digit adds to the power of ten
  BEGIN C? DIGIT? WHILE  DIGITS @ 5F5E100 U< IF DIGITS @ A * C? 30 - + DIGITS ! DUP ELSE DUP 1+ THEN POWER +!  C+ REPEAT DROP ;
: HEXES+   ( -- ) BEGIN C? 20 OR DUP DIGIT? IF 30 - -1 ELSE 57 - DUP A - 6 U< THEN WHILE DIGITS @ 4 LSHIFT + DIGITS ! C+ REPEAT DROP ;
: LEX-NUMBER ( -- )
  0 DIGITS !  0 POWER !  0 POINT !
  C? 30 = C2? 20 OR 78 = AND IF C+ C+ HEXES+ ELSE  0 DIGITS+  C? 2E = IF C+ -1 POINT ! -1 DIGITS+ THEN THEN
  C? 20 OR 65 = IF C+  -1 POINT !  DIGITS @ POWER @  0 DIGITS ! 0 POWER !
    C? 2D = C? 2D = C? 2B = OR IF C+ THEN  0 DIGITS+  DIGITS @ 40 MIN SWAP IF NEGATE THEN  + POWER ! DIGITS ! THEN
  POINT @ IF DIGITS @ POWER @ -40 MAX 40 MIN DEC>F 2 ELSE DIGITS @ 3 THEN TK ! TV !
  C? LETTER? IF S" bad number" OOPS THEN ;
VARIABLE CH
: IN?      ( c a u -- f ) ROT CH ! FOR COUNT CH @ = IF R> 2DROP -1 EXIT THEN NEXT DROP 0 ;
: PAIR?    ( c c' -- f )             \ do they make one sign?
  DUP 3D = IF DROP S" +-*/=!<>" IN? ELSE OVER = IF S" +-&|^<>" IN? ELSE DROP 0 THEN THEN ;
: LEX      ( -- )
  1 LABOUR  BEGIN BLANK 0= UNTIL  FRESH-LINE @ FIRST !  0 FRESH-LINE !  0 TV !
  C? DUP 0= OVER A = OR IF DROP  TEXT> @ TEXT-END @ U< C? 0= AND IF S" bad character" OOPS THEN  DIR @ IF 6 ELSE 0 THEN TK ! EXIT THEN
  DUP LETTER? IF DROP TEXT> @ BEGIN C? DUP LETTER? SWAP DIGIT? OR WHILE C+ REPEAT
    TEXT> @ OVER - INTERN DUP TV ! NEAR !  1 TK ! EXIT THEN
  DUP DIGIT? OVER 2E = C2? DIGIT? AND OR IF DROP LEX-NUMBER EXIT THEN
  C+  C? 2DUP PAIR? IF C+ 8 LSHIFT OR ELSE DROP THEN TV !  4 TK ! ;

\ --- the preprocessor: a stack of places where tokens come from, below all the text ---
VARIABLE MT>   VARIABLE MT0          \ what is free in M-TOKENS, and where the macros' own end
VARIABLE SX                          \ sources on the stack
VARIABLE GATHERING   VARIABLE BACK   VARIABLE BACK-TV   \ a token put back: its kind + 1
VARIABLE 'DIRECTIVE
VARIABLE IFS   40 BUFFER IF-STATES   \ of each #if: 1 this part counts, 2 not yet, 3 no more
: IF-STATE ( -- a ) IFS @ IF-STATES + ;
: SKIPPING? ( -- f ) IFS @ IF IF-STATE C@ 1 = 0= ELSE 0 THEN ;
: M-TOKEN, ( kind value -- ) MT> @ 1FF0 UP-TO 3 LSHIFT M-TOKENS + DUP ROT SWAP 4 + ! !  1 MT> +! ;
: SOURCE.  ( i -- a ) 14 * SOURCES + ;
: PUSH-SOURCE ( from to up macro arguments -- )
  SX @ 1+ 3F UP-TO DUP SX !  SOURCE. >R  R@ 10 + !  R@ C + !  R@ 8 + !  R@ 4 + !  R> ! ;
: LEX-TEXT ( -- )                    \ with # lines done
  SX @ GATHERING @ OR 0= IF MT0 @ MT> ! THEN
  BEGIN LEX  DIR @ IF 0 ELSE
    TK @ 4 = TV @ 23 = AND FIRST @ AND IF 'DIRECTIVE @ EXECUTE -1 ELSE
    TK @ 0= IF IFS @ IF S" #endif is missing" OOPS THEN 0 ELSE SKIPPING? THEN THEN THEN WHILE REPEAT ;
: RAW      ( -- )                    \ the next token, macros as they are
  BACK @ ?DUP IF 1- TK !  BACK-TV @ TV !  0 BACK ! EXIT THEN  1 LABOUR
  BEGIN SX @ WHILE
    SX @ SOURCE. DUP @ OVER 4 + @ = IF DROP -1 SX +! ELSE
      DUP @ 3 LSHIFT M-TOKENS + DUP @ TK ! 4 + @ TV !  1 OVER +!
      TK @ 5 = 0= IF DROP EXIT THEN
      DUP 10 + @ TV @ 2* + 3 LSHIFT M-TOKENS + SWAP 8 + @ >R  DUP @ SWAP 8 + @ R> 0 0 PUSH-SOURCE THEN
  REPEAT  LEX-TEXT ;
: MACRO?   ( -- m | 0 ) TK @ 1 = IF TV @ NAME. C + @ ELSE 0 THEN ;
: BUSY?    ( m -- f ) SX @ BEGIN DUP WHILE 2DUP SOURCE. C + @ = IF 2DROP -1 EXIT THEN SOURCE. 8 + @ REPEAT 2DROP 0 ;
: SIGN?    ( tv -- f ) TV @ = TK @ 4 = AND ;
\ Arguments: for each two of the M-TOKENS, whose first cells say from and to
VARIABLE ARGS   VARIABLE ARG#   VARIABLE PARENS
: ARG-CELL ( n -- a ) ARGS @ ARG# @ 2* + + 3 LSHIFT M-TOKENS + ;
: GATHER   ( m -- arguments )
  1 GATHERING !  MT> @ ARGS !  20 FOR 0 0 M-TOKEN, NEXT  0 ARG# !  0 PARENS !  MT> @ 0 ARG-CELL !
  BEGIN RAW
    TK @ DUP 0= SWAP 6 = OR IF S" macro without )" OOPS THEN
    TOK ) SIGN? PARENS @ 0= AND 0= WHILE
    TOK , SIGN? PARENS @ 0= AND IF  MT> @ 1 ARG-CELL !  ARG# @ 1+ F UP-TO ARG# !  MT> @ 0 ARG-CELL !
    ELSE  TOK ( SIGN? IF 1 PARENS +! THEN  TOK ) SIGN? IF -1 PARENS +! THEN  TK @ TV @ M-TOKEN, THEN
  REPEAT  MT> @ 1 ARG-CELL !  0 GATHERING !
  4 + @ ARG# @ 1+ = 0= IF ARG# @ 0 ARG-CELL @ MT> @ = 0= OR IF S" wrong number of arguments of a macro" OOPS THEN THEN  ARGS @ ;
: CALL-MACRO ( m -- f )              \ 0: it is only a name, as no ( follows
  DUP 4 + @ 0< IF DUP 8 + @ OVER C + @ ROT SX @ SWAP 0 PUSH-SOURCE -1 EXIT THEN
  RAW TOK ( SIGN? 0= IF TK @ 1+ BACK !  TV @ BACK-TV !  @ TV !  1 TK ! 0 EXIT THEN
  DUP GATHER >R  DUP 8 + @ SWAP DUP C + @ SWAP SX @ SWAP R> PUSH-SOURCE -1 ;
: TOKEN    ( -- )                    \ the next token, macros replaced
  BEGIN RAW MACRO? DUP IF DUP BUSY? IF DROP 0 THEN THEN  ?DUP WHILE CALL-MACRO 0= IF EXIT THEN REPEAT
  TK @ 1 = TV @ KW __LINE__ = AND IF 3 TK ! LINE @ TV ! THEN ;

\ How strongly the signs bind, in #if and in the language
CREATE BINDINGS  TOK || , 1 ,  TOK ^^ , 2 ,  TOK && , 3 ,  TOK | , 4 ,  TOK ^ , 5 ,  TOK & , 6 ,  TOK == , 7 ,  TOK != , 7 ,
  TOK < , 8 ,  TOK > , 8 ,  TOK <= , 8 ,  TOK >= , 8 ,  TOK << , 9 ,  TOK >> , 9 ,  TOK + , A ,  TOK - , A ,
  TOK * , B ,  TOK / , B ,  TOK % , B ,  0 ,
: BINDING  ( tv -- n | 0 ) BINDINGS BEGIN DUP @ WHILE 2DUP @ = IF NIP 4 + @ EXIT THEN 8 + REPEAT 2DROP 0 ;
: BIT      ( f -- 0|1 ) 0= 1+ ;
: IF-OP    ( a b tv -- n )
  DUP TOK || = IF DROP OR 0= 0= BIT EXIT THEN  DUP TOK && = IF DROP 0= SWAP 0= OR 0= BIT EXIT THEN
  DUP TOK | = IF DROP OR EXIT THEN   DUP TOK ^ = IF DROP XOR EXIT THEN   DUP TOK & = IF DROP AND EXIT THEN
  DUP TOK == = IF DROP = BIT EXIT THEN   DUP TOK != = IF DROP = 0= BIT EXIT THEN
  DUP TOK < = IF DROP < BIT EXIT THEN    DUP TOK > = IF DROP > BIT EXIT THEN
  DUP TOK <= = IF DROP > 0= BIT EXIT THEN  DUP TOK >= = IF DROP < 0= BIT EXIT THEN
  DUP TOK << = IF DROP 1F AND LSHIFT EXIT THEN  DUP TOK >> = IF DROP 1F AND RSHIFT EXIT THEN
  DUP TOK + = IF DROP + EXIT THEN   DUP TOK - = IF DROP - EXIT THEN   DUP TOK * = IF DROP * EXIT THEN
  OVER 0= IF S" division by zero in #if" OOPS THEN  DUP TOK / = IF DROP / EXIT THEN  TOK % = IF MOD EXIT THEN
  S" bad sign in #if" OOPS ;
VARIABLE 'IF-EXPR   VARIABLE NESTED
: DEEPER   ( -- ) NESTED @ 1+ DUP 60 = IF S" nested too deep" OOPS THEN NESTED ! ;
: IF-VALUE ( -- n )
  DEEPER  TK @ 3 = IF TV @ TOKEN ELSE
  TK @ 1 = IF TV @ KW defined = IF RAW TOK ( SIGN? DUP IF RAW THEN  MACRO? 0= 0= BIT SWAP IF RAW THEN ELSE 0 THEN TOKEN ELSE
  TOK ( SIGN? IF TOKEN 1 'IF-EXPR @ EXECUTE TOK ) SIGN? 0= IF S" ) missing in #if" OOPS THEN TOKEN ELSE
  TOK ! SIGN? IF TOKEN RECURSE 0= BIT ELSE   TOK - SIGN? IF TOKEN RECURSE NEGATE ELSE
  TOK + SIGN? IF TOKEN RECURSE ELSE   TOK ~ SIGN? IF TOKEN RECURSE -1 XOR ELSE  S" bad #if" OOPS
  THEN THEN THEN THEN THEN THEN THEN  -1 NESTED +! ;
: IF-EXPR  ( binding -- n )
  IF-VALUE BEGIN  OVER TK @ 4 = IF TV @ BINDING ELSE 0 THEN  DUP 0= ROT ROT > OR 0= WHILE
    TV @ DUP BINDING 1+ TOKEN RECURSE SWAP IF-OP REPEAT NIP ;
' IF-EXPR 'IF-EXPR !

VARIABLE #MACROS   40 BUFFER FORMAL   \ the parameters' names
: FORMAL#  ( id n -- i | -1 ) DUP FOR 2DUP R@ - 2 LSHIFT FORMAL + @ = IF NIP R> - EXIT THEN NEXT 2DROP -1 ;
: DEFINE   ( -- )
  LEX TK @ 1 = 0= IF S" bad #define" OOPS THEN  TV @
  #MACROS @ 3FF UP-TO 4 LSHIFT MACROS + >R  1 #MACROS +!  DUP R@ !  -1 R@ 4 + !
  C? 28 = IF LEX LEX  0 R@ 4 + !  TOK ) SIGN? 0= IF
    BEGIN TK @ 1 = 0= IF S" bad #define" OOPS THEN  TV @ R@ 4 + @ F UP-TO 2 LSHIFT FORMAL + !  1 R@ 4 + +!  LEX TOK , SIGN? WHILE LEX REPEAT
    TOK ) SIGN? 0= IF S" bad #define" OOPS THEN THEN THEN
  MT0 @ MT> !  MT> @ R@ 8 + !
  BEGIN LEX TK @ 6 = 0= WHILE
    TK @ TV @  OVER 1 = IF DUP R@ 4 + @ 0 MAX FORMAL# DUP 0< IF DROP ELSE NIP NIP 5 SWAP THEN THEN  M-TOKEN,
  REPEAT  MT> @ DUP MT0 !  R@ C + !  NAME. C + R> SWAP ! ;
: WHOLE-LINE ( -- a u ) TEXT> @ BEGIN C? DUP A = SWAP 0= OR 0= WHILE C+ REPEAT  TEXT> @ OVER - ;
VARIABLE GLSL-AVAILABLE  VARIABLE GLSL-ENABLED
: GLSL-EXTENSION ( -- )
  LEX TV @ DUP KW GL_OES_standard_derivatives = IF DROP 1 ELSE
    DUP KW GL_EXT_shader_texture_lod = IF DROP 2 ELSE KW all = IF 3 ELSE 0 THEN THEN THEN
  LEX TOK : SIGN? 0= IF S" missing extension behavior" OOPS THEN
  LEX TV @ DUP KW disable = IF DROP -1 XOR GLSL-ENABLED @ AND GLSL-ENABLED ! EXIT THEN
  DUP KW require = IF OVER DUP 1 3 WITHIN IF GLSL-AVAILABLE @ AND THEN 1 3 WITHIN 0= IF S" unsupported required extension" OOPS THEN THEN
  DUP KW enable = 2 PICK 3 = AND IF S" all extensions cannot be enabled together" OOPS THEN
  DUP KW enable = OVER KW require = OR SWAP KW warn = OR 0= IF S" unknown extension behavior" OOPS THEN
  GLSL-AVAILABLE @ AND GLSL-ENABLED @ OR GLSL-ENABLED ! ;
: IF-STATE! ( n -- ) IFS @ 0= IF S" #if is missing" OOPS THEN IF-STATE C! ;
: DIRECTIVE ( -- )
  1 DIR !  LEX  TV @ TK @ 1 = AND
  DUP KW if = OVER KW ifdef = OR OVER KW ifndef = OR IF
    SKIPPING? IF 3 ELSE  DUP KW if = IF TOKEN 1 IF-EXPR ELSE LEX MACRO? 0= 0= OVER KW ifndef = XOR THEN IF 1 ELSE 2 THEN THEN
    IFS @ 1+ 3F UP-TO IFS !  IF-STATE! ELSE
  DUP KW else = IF IFS @ IF IF-STATE C@ 2 = IF 1 ELSE 3 THEN ELSE 0 THEN IF-STATE! ELSE
  DUP KW elif = IF IFS @ IF IF-STATE C@ 2 = IF TOKEN 1 IF-EXPR IF 1 ELSE 2 THEN ELSE 3 THEN ELSE 0 THEN IF-STATE! ELSE
  DUP KW endif = IF 0 IF-STATE! -1 IFS +! ELSE
  SKIPPING? 0= IF
    DUP KW define = IF DEFINE ELSE
    DUP KW undef = IF LEX 0 TV @ TK @ 1 = AND NAME. C + ! ELSE
    DUP KW line = IF TOKEN 1 IF-EXPR 1- LINE ! ELSE
    DUP KW error = IF WHOLE-LINE OOPS ELSE
    DUP KW version = IF LEX TV @ 64 = 0= IF S" #version is not 100" OOPS THEN ELSE
    DUP KW extension = IF GLSL-EXTENSION ELSE DUP KW pragma = OVER 0= OR 0= IF S" unknown # line" OOPS
  THEN THEN THEN THEN THEN THEN THEN THEN THEN THEN THEN THEN DROP
  BEGIN TK @ 6 = 0= WHILE LEX REPEAT  0 DIR ! ;
' DIRECTIVE 'DIRECTIVE !

VARIABLE #TOKENS   VARIABLE OURS       \ our own functions are being read; only they know G and BG
: TOKEN,   ( -- ) #TOKENS @ 3FF0 UP-TO C * TOKENS +  TK @ OVER !  TV @ OVER 4 + !  OURS @ IF 0 ELSE LINE @ THEN SWAP 8 + !  1 #TOKENS +! ;
: TOKENIZE ( a u -- )                \ all of the text, and a last token of kind 0
  OVER + TEXT-END !  TEXT> !  -1 FRESH-LINE !  0 IFS !  0 SX !  0 BACK !  0 DIR !  0 GATHERING !
  BEGIN TOKEN TK @ WHILE TOKEN, REPEAT ;

\ --- values: who computes them. A number for one is 2 * node, + 1 for minus the same ---
4 CONSTANT #ADD   5 CONSTANT #MUL   6 CONSTANT #MIN    7 CONSTANT #MAX   8 CONSTANT #MAD   9 CONSTANT #FLOOR   A CONSTANT #TRUNC
B CONSTANT #ABS   C CONSTANT #SIGN  D CONSTANT #RCP    10 CONSTANT #EXP2  14 CONSTANT #SEL  15 CONSTANT #AND  16 CONSTANT #OR
17 CONSTANT #NOT  18 CONSTANT #DDX  1A CONSTANT #MOVE  1B CONSTANT #LT   1C CONSTANT #LE   1D CONSTANT #EQ   1E CONSTANT #NE
\ For TEX, a and b are coordinates. d holds the sampler, sampling mode in
\ bits 16–17 (implicit, bias, LOD, gradients), and bit 20 for a cube.
\ c is the bias/LOD, or an operand group holding z, LOD and both gradient
\ vectors. PART selects channel d of TEX a.
40 CONSTANT #CONST   41 CONSTANT #UNI    42 CONSTANT #IN   43 CONSTANT #SAMPLER   44 CONSTANT #TEX   45 CONSTANT #PART
\ LOOP d: at most so often; PHI a: at first, b: the next time, d: its loop; UNTIL a: once more?, d: loop; LAST a: what a PHI
\ would be after the loop; RESULT a, d: 0-3 place or color, 4 point size, 8.. varyings; KILL a: no pixel; UNI-AT: see below
46 CONSTANT #LOOP    47 CONSTANT #PHI    48 CONSTANT #UNTIL  49 CONSTANT #LAST  4A CONSTANT #RESULT  4B CONSTANT #KILL  4C CONSTANT #UNI-AT
4D CONSTANT #TEX-ARGS                  \ three operand references, or nested groups of three
VARIABLE NODE>                       \ how many
: NODE     ( value -- a ) 1 RSHIFT 5 LSHIFT NODES + ;
: OP@      ( value -- op ) NODE @ ;
VARIABLE NA'  VARIABLE NB'  VARIABLE NC'  VARIABLE ND'  VARIABLE NO'
: NEW      ( bucket -- value )       \ of what is in these; the bucket's address or 0
  NODE> @ 3FF0 UP-TO 5 LSHIFT NODES + >R
  NO' @ R@ !  NA' @ R@ 4 + !  NB' @ R@ 8 + !  NC' @ R@ C + !  ND' @ R@ 10 + !  DUP R@ 18 + !
  ?DUP IF DUP @ R@ 14 + !  NODE> @ SWAP ! THEN  R> DROP  NODE> @ 2* 1 NODE> +! ;
: NODE!    ( a b c d op -- ) NO' ! ND' ! NC' ! NB' ! NA' ! ;
: FRESH    ( a b c d op -- value ) NODE! 0 NEW ;
: SHARED   ( a b c d op -- value )   \ the same as before, if there is one
  NODE!  2 LABOUR  NA' @ 1F * NB' @ + 1F * NC' @ + 1F * ND' @ DUP 11 RSHIFT + + 1F * NO' @ +  DUP C RSHIFT +  FFF AND 2 LSHIFT BUCKETS +
  DUP @ BEGIN DUP WHILE
    DUP 5 LSHIFT NODES +  DUP @ NO' @ = OVER 4 + @ NA' @ = AND OVER 8 + @ NB' @ = AND OVER C + @ NC' @ = AND OVER 10 + @ ND' @ = AND
    IF DROP NIP 2* EXIT THEN  NIP 14 + @ REPEAT DROP  NEW ;
: BACK-TO  ( n -- )                  \ forget the nodes from n
  BEGIN NODE> @ OVER > WHILE -1 NODE> +!  NODE> @ 5 LSHIFT NODES +  DUP 18 + @ ?DUP IF SWAP 14 + @ SWAP ! ELSE DROP THEN REPEAT DROP ;
: CONSTANT? ( value -- f ) OP@ #CONST = ;
: BITS     ( value -- n ) NODE 10 + @ ;
: >CONST   ( bits -- value ) DUP 7FFFFFFF AND 0= IF DROP 0 EXIT THEN  >R 0 0 0 R> #CONST SHARED ;
0 CONSTANT FALSE   2 CONSTANT TRUE   4 CONSTANT ONE     \ the first nodes: 0, which is both, 1 for true, 1.0
3F800000 CONSTANT 1.0   3F000000 CONSTANT 0.5
: MINUS    ( value -- value ) DUP CONSTANT? IF BITS 80000000 XOR >CONST ELSE 1 XOR THEN ;
\ Operations on constants are done at once, by RUN
60 BUFFER FOLD-REGS   40 BUFFER FOLD-CODE   FOLD-CODE 40 ERASE
40 FOLD-CODE 4 + !  10 FOLD-CODE 8 + !  20 FOLD-CODE C + !  30 FOLD-CODE 10 + !
: FOLDED   ( -- value )
  -1 FOLD-REGS SPLAT  NA' @ BITS FOLD-REGS 10 + SPLAT  NB' @ BITS FOLD-REGS 20 + SPLAT  NC' @ BITS FOLD-REGS 30 + SPLAT
  NO' @ FOLD-CODE !  FOLD-CODE FOLD-REGS RUN DROP  FOLD-REGS 40 + @ >CONST ;
: OP3      ( a b c op -- value )
  0 SWAP NODE!  NA' @ CONSTANT? IF NB' @ CONSTANT? IF NC' @ CONSTANT? IF FOLDED EXIT THEN THEN THEN  NA' @ NB' @ NC' @ 0 NO' @ SHARED ;
: OP2      ( a b op -- value ) 0 SWAP OP3 ;
: OP1      ( a op -- value ) 0 0 ROT OP3 ;
: SORTED   ( a b -- a b ) 2DUP > IF SWAP THEN ;
: FADD     ( a b -- value )
  SORTED  OVER 0= IF NIP EXIT THEN  OVER 1 XOR OVER = IF 2DROP 0 EXIT THEN  #ADD OP2 ;
: FSUB     ( a b -- value ) MINUS FADD ;
: FMUL     ( a b -- value )
  SORTED  OVER 0= IF DROP EXIT THEN  OVER ONE = IF NIP EXIT THEN  DUP ONE = IF DROP EXIT THEN
  OVER CONSTANT? IF OVER BITS BF800000 = IF NIP MINUS EXIT THEN THEN
  2DUP XOR 1 AND >R  -2 AND SWAP -2 AND SWAP  SORTED #MUL OP2  R> IF MINUS THEN ;
: FRCP     ( a -- value ) DUP 1 AND >R -2 AND #RCP OP1 R> IF MINUS THEN ;
: FDIV     ( a b -- value ) FRCP FMUL ;
: ABS'     ( a -- value ) -2 AND DUP CONSTANT? IF BITS 7FFFFFFF AND >CONST ELSE #ABS OP1 THEN ;
: IDIV     ( a b -- value )          \ the quotient of ints, half a unit away from the edge, so that 1/b may be a bit off
  >R DUP #SIGN OP1 0.5 >CONST FMUL FADD R> FRCP FMUL #TRUNC OP1 ;
: BOOL?    ( value -- f ) OP@ DUP #LT #NE 1+ WITHIN SWAP #AND #NOT 1+ WITHIN OR ;
: NOT'     ( a -- value )
  DUP OP@ #NOT = IF NODE 4 + @ EXIT THEN  DUP CONSTANT? IF IF FALSE ELSE TRUE THEN EXIT THEN  #NOT OP1 ;
: AND'     ( a b -- value )
  SORTED  2DUP = IF DROP EXIT THEN  OVER FALSE = IF DROP EXIT THEN  OVER TRUE = IF NIP EXIT THEN  #AND OP2 ;
: OR'      ( a b -- value )
  SORTED  2DUP = IF DROP EXIT THEN  OVER FALSE = IF NIP EXIT THEN  OVER TRUE = IF DROP EXIT THEN  #OR OP2 ;
: SELECT   ( c a b -- value )        \ c ? a : b
  ROT  DUP CONSTANT? IF IF DROP ELSE NIP THEN EXIT THEN
  DUP OP@ #NOT = IF NODE 4 + @ ROT ROT SWAP ELSE ROT ROT THEN
  2DUP = IF DROP NIP EXIT THEN  >R OVER R@ = IF R> DROP AND' EXIT THEN  2DUP = IF DROP R> OR' EXIT THEN  R>
  OVER TRUE = IF NIP OR' EXIT THEN   DUP FALSE = IF OVER BOOL? IF DROP AND' EXIT THEN THEN
  DUP TRUE = IF DROP SWAP NOT' OR' EXIT THEN  #SEL OP3 ;
: LESS     ( a b -- value ) #LT OP2 ;   : LESS=   ( a b -- value ) #LE OP2 ;
: MORE     ( a b -- value ) SWAP LESS ; : MORE=   ( a b -- value ) SWAP LESS= ;
: SAME-BOOL ( a b -- value ) DUP NOT' SELECT ;
: SAME'    ( a b -- value ) SORTED #EQ OP2 ;   : OTHER'  ( a b -- value ) SORTED #NE OP2 ;
: XOR'     ( a b -- value ) DUP NOT' SWAP SELECT ;
: MIN'     ( a b -- value ) 2DUP = IF DROP ELSE #MIN OP2 THEN ;
: MAX'     ( a b -- value ) 2DUP = IF DROP ELSE #MAX OP2 THEN ;
: FIRST-NODES ( -- ) BUCKETS 4000 ERASE  0 NODE> !  0 0 0 0 #CONST FRESH DROP  1 >CONST DROP  1.0 >CONST DROP ;

\ --- types in a cell: base + 100 * rows + 1000 * columns + 10000 * length of an array, 0 for none ---
\ base 1 float, 2 int, 3 bool, 4 sampler2D, 5 samplerCube, from 10: a struct. vec3: 1301, mat3: 3301, vec3[2]: 21301
1101 CONSTANT FLOAT'   1102 CONSTANT INT'   1103 CONSTANT BOOL'
CREATE TYPES 0 , FLOAT' , INT' , BOOL' , 1201 , 1301 , 1401 , 1202 , 1302 , 1402 , 1203 , 1303 , 1403 , 2201 , 3301 , 4401 ,
  1104 , 1105 , 110E ,               \ G: a vector or a float; only in our own functions
VARIABLE GEN                         \ what G is
: BASE-OF  ( type -- n ) FF AND ;           : ROWS     ( type -- n ) 8 RSHIFT F AND ;
: COLUMNS  ( type -- n ) C RSHIFT F AND ;   : LENGTH   ( type -- n ) 10 RSHIFT ;
: STRUCT.  ( type -- a ) BASE-OF 10 - C * STRUCTS + ;
: STRUCT?  ( type -- f ) BASE-OF F > ;
: SIZE     ( type -- n )             \ numbers
  DUP STRUCT? IF DUP STRUCT. 8 + @ ELSE DUP ROWS OVER COLUMNS * THEN  SWAP LENGTH 1 MAX * ;
: VEC      ( base rows -- type ) 8 LSHIFT OR 1000 OR ;
: REAL     ( type -- type' ) DUP 110E = IF DROP GEN @ THEN ;

\ --- slots of variables. All changes are noted in LOG, to undo them ---
VARIABLE SLOT>   VARIABLE LOG>   VARIABLE FRAMES   VARIABLE TRIALS   VARIABLE MS>   VARIABLE STAMP
0 CONSTANT #LIVE   1 CONSTANT #BROKEN   2 CONSTANT #RETURNED   3 CONSTANT #KILLED     \ slots that say what runs still
: VALUE    ( slot -- a ) 2 LSHIFT VALUES + ;
: SLOTS    ( n -- first ) SLOT> @ SWAP OVER + 1FF0 UP-TO SLOT> ! ;
: SLOT!    ( value slot -- )         \ -1: not a variable, -2: we do not know which
  DUP 0< IF -1 = IF S" not a variable that can change" OOPS THEN  TRIALS @ IF DROP EXIT THEN  C THROW THEN
  FRAMES @ 0= IF 0 LOG> ! THEN
  LOG> @ 3FF0 UP-TO 3 LSHIFT LOG +  2DUP !  OVER VALUE @ OVER 4 + ! DROP  1 LOG> +!  VALUE ! ;
: MERGE,   ( value slot -- ) MS> @ 1FF0 UP-TO 3 LSHIFT MERGES + DUP ROT SWAP ! 4 + !  1 MS> +! ;
: COLLECT  ( log -- m )              \ undo what was changed since then; the new values go to MERGES from m
  1 STAMP +!  MS> @ SWAP
  BEGIN LOG> @ OVER > WHILE
    -1 LOG> +!  LOG> @ 3 LSHIFT LOG +  DUP @ SWAP 4 + @                \ m log slot old
    OVER SLOT> @ < IF OVER 2 LSHIFT STAMPS + DUP @ STAMP @ = IF DROP ELSE STAMP @ SWAP !  OVER DUP VALUE @ SWAP MERGE, THEN THEN
    SWAP VALUE !
  REPEAT DROP ;

\ --- both ways of an if ---
VARIABLE PATH                        \ when are we here at all?
: CALM     ( -- )                    \ whoever comes here is alive
  #LIVE VALUE @ TRUE = 0= IF TRUE #LIVE SLOT!  FALSE #BROKEN SLOT!  FALSE #RETURNED SLOT!  FALSE #KILLED SLOT! THEN ;
: OPEN     ( condition -- condition path log )
  1 FRAMES +!  PATH @ LOG> @  FRAMES @ 1 = IF DROP 0 DUP LOG> ! THEN
  >R OVER PATH @ AND' PATH !  R>  CALM ;
: OTHERWISE ( condition path log -- condition path log m )
  DUP COLLECT  >R >R  OVER NOT' OVER AND' PATH !  R> R> ;
: MERGE.   ( i -- slot value ) 3 LSHIFT MERGES + DUP @ SWAP 4 + @ ;
VARIABLE WHEN   VARIABLE M1   VARIABLE M2
: FIRST-WAY ( slot -- value )        \ what it is after the first way
  DUP 2 LSHIFT STAMPS + DUP @ STAMP @ = IF 0 SWAP !  2 LSHIFT OTHERS + ELSE DROP VALUE THEN @ ;
: CLOSE    ( condition path log m -- )
  M1 !  COLLECT M2 !  PATH !  WHEN !  1 STAMP +!
  M1 @ BEGIN DUP M2 @ < WHILE  DUP MERGE. OVER 2 LSHIFT OTHERS + !  2 LSHIFT STAMPS + STAMP @ SWAP !  1+ REPEAT DROP
  M2 @ BEGIN DUP MS> @ < WHILE                                         \ what the second way changed
    DUP MERGE. OVER FIRST-WAY SWAP WHEN @ ROT ROT SELECT SWAP SLOT!  1+ REPEAT DROP
  M1 @ BEGIN DUP M2 @ < WHILE                                          \ and what only the first
    DUP MERGE. DROP DUP 2 LSHIFT STAMPS + @ STAMP @ = IF DUP FIRST-WAY OVER VALUE @ WHEN @ ROT ROT SELECT SWAP SLOT! ELSE DROP THEN  1+ REPEAT DROP
  M1 @ MS> !  -1 FRAMES +! ;
NATIVE-OFF
