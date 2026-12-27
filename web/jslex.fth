\ jslex.fth: JavaScript source to words of the language, one at a time as the parser asks. See JS.md
HEX
: CHOOSE-ZERO
  S" JS-ZERO" FIND 0= IF
    S" : JS-ZERO OVER 3 AND IF ERASE EXIT THEN BEGIN DUP 4 U< 0= WHILE 0 2PICK ! SWAP 4 + SWAP 4 - REPEAT ERASE ;" EVALUATE
  THEN ;  CHOOSE-ZERO
\ --- memory for one function: tree, scopes. It is empty again when the function is compiled ---
VARIABLE ARENA   VARIABLE ARENA>   VARIABLE ARENA-END
: ROOM    ( n -- a ) \ n bytes, all 0
  3 + -4 AND  ARENA> @ SWAP 2DUP + DUP ARENA-END @ U> IF S" this function is too long" JS-RANGEERROR THEN ARENA> !
  OVER >R JS-ZERO R> ;
\ a list: 0 or its first pair ( thing, next ); while it grows a variable has the first, and behind it the last
: LIST+   ( thing list -- ) \ list: two cells
  8 ROOM >R  SWAP R@ !  DUP @ IF R@ OVER 4 + @ 4 + ! ELSE R@ OVER ! THEN  R> SWAP 4 + ! ;
: EACH    ( pair -- pair thing ) DUP @ ;
: NEXT-ONE ( pair -- pair' ) 4 + @ ;

VARIABLE WARM-TIMER
: WARM-CHECK ( -- )
  WARM-TIMER @ ?DUP IF TICKS - 0< IF -461 THROW THEN THEN ;

\ --- the text ---
VARIABLE SCRIPT                    \ which: the address of a constant
VARIABLE S-AT   VARIABLE S-WIDE   VARIABLE S-END
: SOURCE! ( s -- ) FLAT DUP C + S-AT !  DUP WIDE? S-WIDE !  LEN S-END ! ;
: CHAR    ( p -- c ) \ -1 behind the end
  DUP S-END @ U< IF S-WIDE @ IF 2* S-AT @ + W@ ELSE S-AT @ + C@ THEN ELSE DROP -1 THEN ;
\ The state, in one piece so that the parser can look ahead and come back
CREATE LEX 40 ALLOT
LEX CONSTANT P                     \ where we read
LEX 4 +  CONSTANT TOK              \ what is there: 0 the end, 1 a name, 2 number, 3 string, 4 template, 6 a sign, 7 #name
LEX 8 +  CONSTANT TOKV             \ its value: atom, address of a string, the sign's characters as in P"
LEX C +  CONSTANT TOK-NL           \ was a new line before it?
LEX 10 + CONSTANT TOK-POS          \ where it starts
LEX 14 + CONSTANT TOK-LAST         \ where the one before it ended
LEX 18 + CONSTANT TOKN             \ a number, two cells
LEX 20 + CONSTANT TOK-RAW          \ template: its text as it is
LEX 24 + CONSTANT TOK-TAIL         \ template: does it end here?
LEX 2C + CONSTANT TOK-LEGACY       \ a leading zero or an octal escape
LEX 28 + CONSTANT TOK-ESC          \ a name with \u in it is no keyword; a string with \ is no "use strict"
: C0      ( -- c ) P @ CHAR ;
: C1      ( -- c ) P @ 1+ CHAR ;
: P+      ( n -- ) P +! ;
VARIABLE SYNTAX-AT   0 SYNTAX-AT !     \ where the next error is: 1 + the place in the script, for jslib.fth's WHERE-FROM
: SYNTAX  ( a u -- ) A>S P @ 1+ SYNTAX-AT ! 2 THROW-S ;
: PACKED  ( a u -- n ) 0 SWAP FOR 8 LSHIFT OVER R@ 1- + C@ OR NEXT NIP ;
: P"      ( -- n ) \ html.fth has another PARSE
  ADV 0 0 BEGIN PEEK DUP 22 = 0= WHILE OVER LSHIFT ROT OR SWAP 8 + ADV REPEAT 2DROP ADV  STATE @ IF [COMPILE] LITERAL THEN ; IMMEDIATE

: LETTER? ( c -- f ) DUP 20 OR 61 - 1A U< OVER 24 = OR OVER 5F = OR SWAP DUP 7F > SWAP SPACE? 0= AND OR ;
: NAMING? ( c -- f ) DUP DIGIT? SWAP DUP 200C 200E WITHIN SWAP LETTER? OR OR ;
: LINE-END? ( c -- f ) DUP A = OVER D = OR SWAP 2028 202A WITHIN OR ;
: SKIP    ( -- ) \ blanks and comments
  0 TOK-NL !  BEGIN
    C0 DUP 20 = IF DROP 1 P+ -1 ELSE
    DUP LINE-END? IF DROP 1 TOK-NL ! 1 P+ -1 ELSE
    DUP 2F = IF DROP
      C1 2F = IF BEGIN 1 P+ C0 DUP LINE-END? SWAP 0< OR UNTIL -1 ELSE
      C1 2A = IF 2 P+ BEGIN C0 DUP 0< IF S" comment without end" SYNTAX THEN DUP LINE-END? IF 1 TOK-NL ! THEN 2A = C1 2F = AND 0= WHILE 1 P+ REPEAT 2 P+ -1
      ELSE 0 THEN THEN ELSE
    DUP 0< IF DROP 0 ELSE SPACE? DUP IF 1 P+ THEN THEN THEN THEN THEN
  0= UNTIL ;

\ --- names, and text with \ in it: characters go behind the arena, 2 bytes each ---
VARIABLE B>
: B0      ( -- ) ARENA> @ B> ! ;
: B+      ( c -- ) B> @ 8 + ARENA-END @ U> IF S" text too long" SYNTAX THEN  B> @ W! 2 B> +! ;
: B+U     ( code -- ) DUP FFFF > IF 10000 - DUP A RSHIFT D800 + B+ 3FF AND DC00 + THEN B+ ;
: B>S     ( -- s ) \ as a string
  0 ARENA> @ BEGIN DUP B> @ U< WHILE DUP W@ ROT OR SWAP 2 + REPEAT DROP FF >                 ( wide )
  B> @ ARENA> @ - 1 RSHIFT  SWAP NEW-TEXT                 ( s )
  DUP LEN FOR ARENA> @ R@ 1- 2* + W@ OVER R@ 1- CHAR! NEXT ;
: HEX#    ( n -- x ) \ n digits
  0 SWAP FOR C0 AS-DIGIT DUP F > IF S" bad escape" SYNTAX THEN SWAP 4 LSHIFT OR 1 P+ NEXT ;
: U-ESC   ( -- code ) \ behind \u
  C0 7B = IF 1 P+ 0 BEGIN C0 7D = 0= WHILE 4 LSHIFT 1 HEX# OR DUP 10FFFF > IF S" bad escape" SYNTAX THEN REPEAT 1 P+ ELSE 4 HEX# THEN ;
: RANGE>S ( from to -- s ) \ of the source
  OVER -  DUP S-WIDE @ NEW-TEXT >R  S-WIDE @ IF 2* SWAP 2* SWAP THEN  SWAP S-AT @ + SWAP R@ C + SWAP BYTES R> ;
: BYTES-HASH ( a u -- h ) 811C9DC5 SWAP FOR OVER C@ XOR 1000193 * SWAP 1+ SWAP NEXT NIP DUP 0= IF 1+ THEN ;
: CHOOSE-BYTES-HASH
  S" JS-BYTES-HASH" FIND IF S" : BYTES-HASH JS-BYTES-HASH ;" EVALUATE THEN ;
CHOOSE-BYTES-HASH
VARIABLE QA   VARIABLE QU
: A>ATOM  ( a u -- atom ) \ without a new string if there is one
  QU ! QA !  QA @ QU @ BYTES-HASH  BEGIN ATOMS @ 4 + @ 1- AND  DUP 4 * ATOMS @ + 10 + @ DUP WHILE          ( h x )
    DUP 1 > IF DUP C@ %LATIN = OVER @ 4000000 AND 0= AND IF
      DUP C + OVER LEN QA @ QU @ BYTES= IF NIP DUP GREY EXIT THEN THEN THEN DROP 1+ REPEAT 2DROP
  QA @ QU @ A>S ATOM ;
100 CONSTANT TOKEN-LATIN#
: SOURCE-LATIN ( from -- a u -1 | from 0 ) \ a short Latin-1 token in a wide source
  DUP P @ OVER - DUP TOKEN-LATIN# U> IF 2DROP 0 EXIT THEN
  DUP ARENA-END @ ARENA> @ - U> IF 2DROP 0 EXIT THEN
  >R 2* S-AT @ + ARENA> @ R@ FOR
    OVER W@ DUP FF U> IF DROP 2DROP R> R> 2DROP 0 EXIT THEN
    OVER C! 1+ SWAP 2 + SWAP
  NEXT 2DROP DROP ARENA> @ R> -1 ;
: SOURCE-NAME ( from -- atom )
  S-WIDE @ IF
    SOURCE-LATIN IF A>ATOM ELSE P @ RANGE>S ATOM THEN
  ELSE P @ OVER - SWAP S-AT @ + SWAP A>ATOM THEN ;
: SOURCE-RUN ( -- a n wide? )
  P @ DUP S-WIDE @ IF 2* THEN S-AT @ + S-END @ ROT - 0 MAX S-WIDE @ ;
: NAME-PREFIX ( -- from ) P @ ;
: CHOOSE-NAME-PREFIX
  S" JS-NAME-RUN" FIND IF
    S" : NAME-PREFIX P @ SOURCE-RUN JS-NAME-RUN P+ ;" EVALUATE
  THEN ; CHOOSE-NAME-PREFIX
: NAME    ( -- atom ) \ at P
  NAME-PREFIX BEGIN C0 DUP NAMING? WHILE DROP 1 P+ REPEAT         ( from c )
  5C = 0= IF SOURCE-NAME EXIT THEN
  B0 1 TOK-ESC !  BEGIN DUP P @ < WHILE DUP CHAR B+ 1+ REPEAT DROP
  BEGIN C0 DUP NAMING? OVER 5C = OR WHILE  1 P+
    DUP 5C = IF DROP C0 75 = 0= IF S" bad escape" SYNTAX THEN 1 P+ U-ESC DUP NAMING? 0= IF S" bad escape" SYNTAX THEN THEN B+U REPEAT DROP
  B>S ATOM ;

\ --- numbers ---
: B>A     ( -- a u ) \ the same as bytes
  ARENA> @ B> @ OVER - 1 RSHIFT  DUP 0 BEGIN 2DUP U> WHILE  ARENA> @ OVER 2* + C@ OVER ARENA> @ + C! 1+ REPEAT 2DROP ;
: DIGS+   ( radix -- ) BEGIN C0 DUP AS-DIGIT 2PICK < OVER 5F = OR WHILE DUP 5F = IF DROP ELSE B+ THEN 1 P+ REPEAT 2DROP ;
VARIABLE BIG-TOK   VARIABLE NT0    \ a BigInt? Then TOKN is its text. Where the number began
: BIG-LIT ( -- )
  B0 NT0 @ BEGIN DUP P @ < WHILE DUP CHAR DUP 5F = IF DROP ELSE B+ THEN 1+ REPEAT DROP  B>S ATOM S>V TOKN V!  -1 BIG-TOK !  1 P+ ;
: DECIMAL-INT ( -- f ) 0 ;
: CHOOSE-DECIMAL-INT
  S" JS-DECIMAL-RUN" FIND IF
    S" : DECIMAL-INT SOURCE-RUN JS-DECIMAL-RUN DUP 0= IF 2DROP 0 EXIT THEN P @ OVER + CHAR DUP 2E = SWAP LETTER? OR IF 2DROP 0 EXIT THEN P+ %INT TOKN V! -1 ;" EVALUATE
  THEN ; CHOOSE-DECIMAL-INT
: NUMBER-TOK ( -- )
  2 TOK !  0 BIG-TOK !  DECIMAL-INT IF EXIT THEN  P @ NT0 !  B0
  C0 30 = C1 DIGIT? AND TOK-LEGACY !
  C0 30 = IF C1 20 OR DUP 78 = IF DROP 10 ELSE DUP 6F = IF DROP 8 ELSE 62 = 2 AND THEN THEN ELSE 0 THEN  ?DUP IF
    2 P+ DUP DIGS+ B>A DUP 0= IF S" digits missing" SYNTAX THEN ROT RADIX>D DROP
  ELSE
    A DIGS+  C0 2E = IF 2E B+ 1 P+ A DIGS+ THEN
    C0 20 OR 65 = IF P @ 1+ C1 DUP 2B = SWAP 2D = OR IF 1+ THEN CHAR DIGIT? IF
      65 B+ 1 P+ C0 DIGIT? 0= IF C0 B+ 1 P+ THEN A DIGS+ THEN THEN
    B>A OVER + PARSE-DECIMAL DROP
  THEN F>V TOKN V!
  C0 6E = IF BIG-LIT THEN  C0 LETTER? IF S" a name behind a number" SYNTAX THEN ;

\ --- strings, templates, regular expressions ---
: ESCAPE  ( -- ) \ behind a \: one character more in B, or none
  1 TOK-ESC !  C0 1 P+
  DUP 6E = IF DROP A B+ EXIT THEN  DUP 74 = IF DROP 9 B+ EXIT THEN  DUP 72 = IF DROP D B+ EXIT THEN
  DUP 62 = IF DROP 8 B+ EXIT THEN  DUP 66 = IF DROP C B+ EXIT THEN  DUP 76 = IF DROP B B+ EXIT THEN
  DUP 78 = IF DROP 2 HEX# B+ EXIT THEN  DUP 75 = IF DROP U-ESC B+U EXIT THEN
  DUP D = IF DROP C0 A = IF 1 P+ THEN EXIT THEN  DUP LINE-END? IF DROP EXIT THEN
  DUP 30 - A U< IF DUP 30 <> C0 DIGIT? OR IF 1 TOK-LEGACY ! THEN THEN
  DUP 30 - 8 U< IF 30 -  2 FOR C0 30 - 8 U< OVER 20 < AND IF 8 * C0 30 - + 1 P+ THEN NEXT THEN
  DUP 0< IF S" string without end" SYNTAX THEN  B+ ;
: SOURCE-STRING ( from -- s )
  S-WIDE @ IF SOURCE-LATIN IF A>S EXIT THEN P @ RANGE>S >LATIN EXIT THEN
  P @ RANGE>S ;
: STRING-PREFIX ( quote -- ) DROP ;
: CHOOSE-STRING-PREFIX
  S" JS-STRING-RUN" FIND IF S" : STRING-PREFIX >R SOURCE-RUN R> JS-STRING-RUN P+ ;" EVALUATE THEN ;
CHOOSE-STRING-PREFIX
: STRING-TOK ( -- )
  3 TOK ! C0 1 P+ P @ >R DUP STRING-PREFIX
  \ Copy an unescaped literal directly from the source.
  BEGIN C0 2DUP = IF 2DROP R> SOURCE-STRING TOKV ! 1 P+ EXIT THEN
    DUP 0< OVER A = OR OVER D = OR IF S" string without end" SYNTAX THEN
    5C <> WHILE 1 P+ REPEAT
  R> P ! B0 BEGIN C0 2DUP = 0= WHILE
    DUP 0< OVER A = OR OVER D = OR IF S" string without end" SYNTAX THEN
    1 P+ DUP 5C = IF DROP ESCAPE ELSE B+ THEN REPEAT 2DROP 1 P+  B>S TOKV ! ;
: TEMPLATE-TOK ( -- ) \ behind ` or }
  4 TOK !  B0  P @ BEGIN
    C0 DUP 0< IF S" template without end" SYNTAX THEN
    DUP 60 = SWAP 24 = C1 7B = AND OR 0= WHILE
    C0 1 P+ DUP 5C = IF DROP ESCAPE ELSE DUP D = IF DROP A C0 A = IF 1 P+ THEN THEN B+ THEN REPEAT
  P @ RANGE>S TOK-RAW !  C0 60 = TOK-TAIL !  TOK-TAIL @ IF 1 ELSE 2 THEN P+  B>S TOKV ! ;
VARIABLE IN-CLASS
: REGEX-TOK ( -- ) \ the parser wants one where a / is: TOKV text, TOK-RAW flags
  5 TOK !  TOK-POS @ 1+ DUP P !  0 IN-CLASS !  BEGIN
    C0 DUP 0< OVER LINE-END? OR IF S" regular expression without end" SYNTAX THEN
    DUP 2F = IN-CLASS @ 0= AND 0= WHILE                   ( from c )
    DUP 5B = IF 1 IN-CLASS ! THEN  DUP 5D = IF 0 IN-CLASS ! THEN  5C = IF 1 P+ THEN  1 P+ REPEAT DROP
  P @ RANGE>S TOKV !  1 P+ P @ BEGIN C0 NAMING? WHILE 1 P+ REPEAT  P @ RANGE>S TOK-RAW ! ;

\ --- signs: the longest one that there is ---
: SIGNS:  ( n -- ) \ makes ( cell -- f ) from the next n, is it one of them?
  CREATE DUP , FOR PARSE-NAME PACKED , NEXT ;
A SIGNS: SIGNS3 === !== **= <<= >>= >>> ... &&= ||= ??=
16 SIGNS: SIGNS2 => == != <= >= && || ?? ?. ++ -- += -= *= /= %= &= |= ^= << >> **
: SIGN?   ( cell list -- f ) DUP @ FOR 2DUP R@ 4 * + @ = IF 2DROP R> DROP -1 EXIT THEN NEXT 2DROP 0 ;
: PUNCT-TOK ( -- )
  6 TOK !  C0 DUP 7E > IF S" what is this?" SYNTAX THEN
  DUP S" (){}[];,:~" FOR 2DUP C@ = IF 2DROP R> DROP TOKV ! 1 P+ EXIT THEN 1+ NEXT 2DROP
  C1 DUP 7E > OVER 0< OR IF DROP 0 THEN 8 LSHIFT OR       ( 2 )
  P @ 2 + CHAR DUP 7E > OVER 0< OR IF DROP 0 THEN 10 LSHIFT OVER OR         ( 2 3 )
  DUP SIGNS3 SIGN? IF NIP 3 P+  DUP P" >>>" = C0 3D = AND IF DROP P" >>>=" 1 P+ THEN  TOKV ! EXIT THEN DROP
  DUP SIGNS2 SIGN? IF DUP P" ?." = P @ 2 + CHAR DIGIT? AND 0= IF TOKV ! 2 P+ EXIT THEN THEN  FF AND TOKV ! 1 P+ ;
VARIABLE TOK#
VARIABLE PARSE-MARK
: PARSE-GC ( -- ) \ at a token boundary, when no lexer allocation is in flight
  WANT-GC @ IF 1 WANT-GC ! -1 PARSE-MARK ! ['] COLLECT CATCH 0 PARSE-MARK ! THROW THEN ;
: NEXT-TOK ( -- )
  1 TOK# +!  TOK# @ 3FF AND 0= IF PARSE-GC WATCH THEN
  P @ TOK-LAST !  SKIP  P @ TOK-POS !  0 TOK-ESC !  0 TOK-LEGACY !
  C0 DUP LETTER? OVER 5C = OR IF DROP 1 TOK ! NAME TOKV ! EXIT THEN
  DUP DIGIT? IF DROP NUMBER-TOK EXIT THEN  DUP 22 = OVER 27 = OR IF DROP STRING-TOK EXIT THEN
  DUP 60 = IF DROP 1 P+ TEMPLATE-TOK EXIT THEN  DUP 2E = C1 DIGIT? AND IF DROP NUMBER-TOK EXIT THEN
  DUP 23 = IF DROP 1 P+ C0 LETTER? C0 5C = OR 0= IF S" what is this?" SYNTAX THEN 7 TOK ! NAME TOKV ! EXIT THEN
  0< IF 0 TOK ! 0 TOKV ! ELSE PUNCT-TOK THEN ;

\ --- keywords: the atom has its number in bits 16 to 23 ---
VARIABLE KEYWORDS   0 KEYWORDS !   VARIABLE KW#   0 KW# !
: KEYWORD: ( "name" "text" -- ) 1 KW# +! KW# @ CONSTANT  HERE KEYWORDS @ , KW# @ , KEYWORDS !  PARSE-NAME DUP C, S, ALIGN ;
KEYWORD: JK-BREAK break           KEYWORD: JK-CASE case             KEYWORD: JK-CATCH catch           KEYWORD: JK-CLASS class
KEYWORD: JK-CONST const           KEYWORD: JK-CONTINUE continue     KEYWORD: JK-DEBUGGER debugger     KEYWORD: JK-DEFAULT default
KEYWORD: JK-DELETE delete         KEYWORD: JK-DO do                 KEYWORD: JK-ELSE else             KEYWORD: JK-EXPORT export
KEYWORD: JK-EXTENDS extends       KEYWORD: JK-FINALLY finally       KEYWORD: JK-FOR for               KEYWORD: JK-FUNCTION function
KEYWORD: JK-IF if                 KEYWORD: JK-IMPORT import         KEYWORD: JK-IN in                 KEYWORD: JK-INSTANCEOF instanceof
KEYWORD: JK-NEW new               KEYWORD: JK-RETURN return         KEYWORD: JK-SUPER super           KEYWORD: JK-SWITCH switch
KEYWORD: JK-THIS this             KEYWORD: JK-THROW throw           KEYWORD: JK-TRY try               KEYWORD: JK-TYPEOF typeof
KEYWORD: JK-VAR var               KEYWORD: JK-VOID void             KEYWORD: JK-WHILE while           KEYWORD: JK-WITH with
KEYWORD: JK-NULL null             KEYWORD: JK-TRUE true             KEYWORD: JK-FALSE false           KEYWORD: JK-ENUM enum
ROOT KW-ATOMS                      \ so that they stay
: SET-KEYWORDS ( -- )
  KW# @ NEW-VALUES KW-ATOMS !  KEYWORDS @ BEGIN ?DUP WHILE
    DUP 8 + COUNT A>S ATOM  2DUP SWAP 4 + @ 10 LSHIFT OVER FLAG! DROP       ( k atom )
    S>V 2PICK 4 + @ 8 * KW-ATOMS @ + V!  @ REPEAT ;
: KW      ( -- n ) TOK @ 1 = IF TOKV @ @ 10 RSHIFT FF AND TOK-ESC @ 0= AND ELSE 0 THEN ;       \ which keyword is it, or 0
: SIGN    ( -- n ) TOK @ 6 = IF TOKV @ ELSE 0 THEN ;
: IS?     ( sign -- f ) SIGN = ;
: TAKE?   ( sign -- f ) IS? DUP IF NEXT-TOK THEN ;
: MUST    ( sign -- ) DUP IS? IF DROP NEXT-TOK EXIT THEN
  0 OUT# ! BEGIN DUP WHILE DUP FF AND +OUT 8 RSHIFT REPEAT DROP  OUT OUT# @ A>S S"  expected" S+ S"  at " S+ TOK-POS @ %INT DIGITS>S CONCAT 2 THROW-S ;
: KW?     ( keyword -- f ) KW = DUP IF NEXT-TOK THEN ;
: WORD?   ( atom -- f ) TOK @ 1 = IF TOKV @ = TOK-ESC @ 0= AND ELSE DROP 0 THEN ;               \ of, async, let ..
