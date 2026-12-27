\ jshost.fth: what others use to give JavaScript their own things: functions, properties, host objects. See JS.md
HEX
\ --- text to and from outside, UTF-8 ---
ROOT TX0   ROOT TX1   ROOT TX2   ROOT TX3                  \ the last four stay
: U,      ( c -- ) U-AT @ C! 1 U-AT +! ;
: UTF8,   ( c -- )
  DUP 80 < IF U, EXIT THEN  DUP 800 < IF DUP 6 RSHIFT 0C0 OR U, ELSE
    DUP 10000 < IF DUP C RSHIFT E0 OR U, ELSE DUP 12 RSHIFT F0 OR U, DUP C RSHIFT 3F AND 80 OR U, THEN  DUP 6 RSHIFT 3F AND 80 OR U, THEN
  3F AND 80 OR U, ;
: STAYS   ( a -- ) TX2 @ TX3 !  TX1 @ TX2 !  TX0 @ TX1 !  TX0 ! ;
: CHARS>U ( s i -- c n ) \ the character there, and how many of the text it is
  OVER WIDE? 0= IF CHAR@ 1 EXIT THEN
  2DUP SWAP PAIR? IF 2DUP CHAR@ 3FF AND A LSHIFT 10000 + ROT ROT 1+ CHAR@ 3FF AND + 2 ELSE CHAR@ 1 THEN ;
: UTF8-SIZE ( s -- n )
  DUP WIDE? 0= IF
    DUP LEN TUCK SWAP C + SWAP                         ( bytes addr len )
    FOR DUP C@ 7 RSHIFT ROT + SWAP 1+ NEXT DROP EXIT
  THEN
  0 0 ROT >R BEGIN DUP R@ LEN U< WHILE                 ( bytes i )
    R@ OVER CHARS>U ROT + >R                           ( bytes c )
    DUP 80 < IF DROP 1 ELSE DUP 800 < IF DROP 2 ELSE 10000 U< IF 3 ELSE 4 THEN THEN THEN
    + R>                                              ( bytes i )
  REPEAT DROP R> DROP ;
: LATIN-ASCII? ( s -- f ) \ flat, one byte per character
  DUP C + SWAP LEN BEGIN DUP 4 U< 0= WHILE
    OVER @ 80808080 AND IF 2DROP 0 EXIT THEN  4 - SWAP 4 + SWAP
  REPEAT FOR DUP C@ 80 AND IF R> 2DROP 0 EXIT THEN 1+ NEXT DROP -1 ;
: S>TEXT  ( s -- a u )
  FLAT DUP WIDE? 0= IF DUP LATIN-ASCII? IF
    \ Keep the same independent, rooted buffer as for general UTF-8.
    DUP LEN DUP 14 + %RAW ALLOC DUP STAYS 10 + SWAP
    2DUP >R >R ROT C + -ROT BYTES R> R> EXIT THEN THEN
  DUP LEN 3 * 14 + DUP 400 U> IF DROP DUP UTF8-SIZE 14 + THEN  \ size large buffers from the actual text
  %RAW ALLOC DUP STAYS 10 + DUP U-AT ! SWAP                                             ( a s )
  0 BEGIN 2DUP SWAP LEN U< WHILE 2DUP CHARS>U SWAP UTF8, + REPEAT 2DROP  U-AT @ OVER - ;
: V>TEXT  ( v -- a u ) V>S S>TEXT ;
: TEXT>V  ( a u -- v ) UTF8>S S>V ;
: TEXT>KEY ( a u -- key ) UTF8>S S>KEY ;
: INT>V   ( n -- v ) %INT ;
: V>INT   ( v -- n ) >JS POPINT ;
: V>FLOAT ( v -- f ) >JS POPNUM V>F F>32 ;                 \ the bits of a 32-bit float
: FLOAT>V ( f -- v ) 32>F F>V ;

: BYTES-OF ( v -- a n kind | 0 ) \ kind: 1 int8 2 uint8 3 clamped 4 int16 5 uint16 6 int32 7 uint32 8 float32 9 float64 A ArrayBuffer
  %OBJ = 0= IF DROP 0 EXIT THEN  DUP 14 + @ OVER LENGTH ROT DUP C@                                          ( a n o what )
  DUP %BUFFER = SWAP %VIEW = OR IF DROP A EXIT THEN  DUP C@ %TYPED = 0= IF DROP 2DROP 0 EXIT THEN
  18 + @ TUCK TSHIFTS + C@ LSHIFT SWAP 1+ ;

\ --- values that stay: an array; what is free in it is linked ---
ROOT KEEPS   VARIABLE KEEP-FREE
: KEPT-AT ( h -- a ) 1- DUP KEEPS @ DUP IF LENGTH THEN U< 0= IF S" JS: this is not kept" ERROR THEN  8 * KEEPS @ ELEMS + 8 + ;
: KEEP    ( v -- h )
  KEEPS @ 0= IF 0 NEW-ARRAY KEEPS !  0 KEEP-FREE ! THEN
  KEEP-FREE @ ?DUP IF DUP KEPT-AT @ KEEP-FREE ! ELSE UNDEF KEEPS @ APPEND KEEPS @ LENGTH THEN  >R R@ KEPT-AT V! R> ;
: KEPT    ( h -- v ) KEPT-AT V@ ;
: UNKEEP  ( h -- ) KEEP-FREE @ %INT 2PICK KEPT-AT V!  KEEP-FREE ! ;

\ --- functions and properties made here. An object o is a value ---
: METHOD  ( a u n xt o -- )
  DROP >R SWAP 2SWAP TEXT>KEY                             ( xt n key )
  DUP >R NAME-OF 0 NEW-NATIVE O>V R> %WEC R> DEFINE ;
: ACCESSOR ( a u 'get 'set o -- ) \ 'set may be 0
  DROP >R 2SWAP TEXT>KEY >R  18 %ACC ALLOC                ( 'get 'set pair  R: o key )
  2 OVER 4 + !  UNDEF 2PICK 10 + V!  R> SWAP >R           ( 'get 'set key  R: o pair )
  SWAP ?DUP IF 1 2PICK NAME-OF 0 NEW-NATIVE O>V R@ 10 + V! THEN
  SWAP 0 2PICK NAME-OF 0 NEW-NATIVE O>V R@ 8 + V!  R> %MINE ROT %C %GS OR %E OR R> DEFINE ;
: PROPERTY ( a u v o -- ) DROP >R 2SWAP TEXT>KEY %WEC R> DEFINE ;
: PROPERTY@ ( a u o -- v ) >JS TEXT>KEY GETV JS> ;

\ --- host objects: 10 a cell of the owner, 18 its class. A class: 0 prototype, 4 parent, 8 'more, C 'gone, 10 'get, 14 'set ---
CREATE HCLASSES 100 20 * ALLOT   VARIABLE #HC
: ILLEGAL ( -- ) S" Illegal constructor" JS-TYPEERROR ;
: HOST-CLASS ( parent|0 a u -- class ) \ it takes over the parent's words
  #HC @ 100 = IF S" JS: too many classes" ERROR THEN  #HC @ 20 * HCLASSES + >R 1 #HC +!  R@ 20 ERASE
  ROT DUP IF DUP R@ 20 BYTES THEN DUP R@ 4 + !  ?DUP IF @ ELSE OBJECT-PROTO @ THEN 4 OBJECT-WITH DUP R@ !                    ( a u proto )
  DUP MAKE-PROTO  >R 2DUP A>S S>V R@ $TAG @ %C PUT  R> ROT ROT  >R >R ['] ILLEGAL 0 R> R> CLASS-AS                           ( f )
  R@ 4 + @ ?DUP IF @ $CONSTRUCTOR @ SWAP OWN IF DROP @ OVER SET-PROTO THEN THEN DROP R> ;
: CLASS-PROTO ( class -- v ) @ O>V ;
: CLASS-LIFE ( 'more 'gone class -- ) TUCK C + ! 8 + ! ;
: HOST-INDEX ( 'get 'set class -- ) TUCK 14 + ! 10 + ! ;
ROOT HOSTS                         \ all of these objects; does not keep them
VARIABLE HO-N   VARIABLE HO-C
: HO-HASH ( n class -- h ) XOR 9E3779B1 * DUP F RSHIFT XOR ;
: HASH-HOST ( o -- h ) DUP 10 + @ SWAP 18 + @ HO-HASH ;
: HOST-AT ( n class -- a|0 ) \ where in the table is the object of n?
  HO-C ! HO-N !  HOSTS @ DUP 0= IF EXIT THEN  HO-N @ HO-C @ HO-HASH BEGIN                         ( t h )
    OVER 4 + @ 1- AND  2DUP 4 * + 10 + DUP @ DUP WHILE    ( t h a o )
    DUP 1 > IF DUP 10 + @ HO-N @ = SWAP 18 + @ HO-C @ = AND IF NIP NIP EXIT THEN DROP ELSE 2DROP THEN 1+ REPEAT  2DROP 2DROP 0 ;
: HOST    ( n class -- v ) \ always the same object for the same n
  2DUP HOST-AT ?DUP IF NIP NIP @ DUP GREY O>V EXIT THEN
  HOSTS @ 0= IF 100 TABLE HOSTS ! THEN
  DUP @ 2 2 ROOT-SHAPE  OVER 10 + @ 2PICK 14 + @ OR IF 10 OVER SFLAGS FLAG! THEN  2 %HOST MADE    ( n class o )
  >R %INT R@ 18 + V!  %INT R@ 10 + V!  ['] HASH-HOST T-HASH !  HOSTS ROOMY  R@ HOSTS @ PUT-IN  R> O>V ;
: HOST-GONE ( n class -- ) HOST-AT ?DUP IF 0 OVER @ 18 + !  1 SWAP ! THEN ;
: HOST?   ( v class -- n -1 | 0 )
  >R %OBJ = IF DUP C@ %HOST = ELSE 0 THEN 0= IF DROP R> DROP 0 EXIT THEN
  DUP 18 + @ BEGIN DUP WHILE DUP R@ = IF DROP R> DROP 10 + @ -1 EXIT THEN 4 + @ REPEAT  R> 2DROP DROP 0 ;
: THIS-HOST ( class -- n ) THIS ROT HOST? 0= IF S" Illegal invocation" JS-TYPEERROR THEN ;
\ a key as HOST-INDEX gets it: a number, or below 0: a name
: KEY-FOR ( key -- key' ) DUP INDEX? IF KEY>I ELSE 1 RSHIFT -1 XOR THEN ;
: KEY-TEXT ( key' -- a u ) -1 XOR 2* S>TEXT ;
: HOST-GET ( key o -- v -1 | 0 )
  DUP 18 + @ DUP IF 10 + @ THEN  2PICK DUP INDEX? IF DROP ELSE C@ %SYMBOL = IF DROP 0 THEN THEN   ( key o xt )
  ?DUP IF >R 10 + @ SWAP KEY-FOR R> EXECUTE ELSE 2DROP 0 THEN ;
: HOST-SET ( key o -- f ) \ the value is on the JS stack
  DUP 18 + @ DUP IF 14 + @ THEN  2PICK DUP INDEX? IF DROP ELSE C@ %SYMBOL = IF DROP 0 THEN THEN
  ?DUP IF >R 10 + @ SWAP KEY-FOR >R >R TOP V@ R> R> R> EXECUTE ELSE 2DROP 0 THEN ;
' HOST-GET 'HOST-GET !   ' HOST-SET 'HOST-SET !

\ --- how long they live. 'more ( n -- ) is told that the object of n lives, and says HOST-LIVE for those that have to live with it;
\ 'gone ( n -- ) that it is gone. Both run no script and make nothing ---
: HOST-LIVE ( n class -- ) HOST-AT ?DUP IF @ MARK THEN ;
VARIABLE 'HOST-ROOTS   ' NO-WAIT 'HOST-ROOTS !             \ ( -- ) says it for those that live anyway
: SCAN-HOST ( o -- ) DUP 18 + @ ?DUP IF 8 + @ ?DUP IF SWAP 10 + @ SWAP EXECUTE EXIT THEN THEN DROP ;
: MARK-HOSTS ( -- ) HCLASSES #HC @ FOR DUP @ ?MARK 20 + NEXT DROP  'HOST-ROOTS @ EXECUTE ;
: FORGET-HOSTS ( -- )
  HOSTS @ ?DUP IF DUP 4 + @ FOR DUP R@ 4 * C + + @ DUP 1 > IF DUP @ 100 AND IF DROP ELSE
    DUP 18 + @ DUP IF C + @ THEN ?DUP IF SWAP 10 + @ SWAP EXECUTE ELSE DROP THEN THEN ELSE DROP THEN NEXT FORGET-IN THEN ;
' SCAN-HOST 'SCAN-HOST !   ' MARK-HOSTS 'MARK-HOSTS !   ' FORGET-HOSTS 'FORGET-HOSTS !
: JS-GLOBAL ( -- v ) GLOBAL @ O>V ;
: JS-OBJECT ( -- v ) NEW-OBJECT O>V ;
