\ The same picture by one core, then by two, three and four, and how long it took. A column has the
\ colour of the core that drew it: each takes the next one when it is done, so nobody waits for another.
\ The cores stay awake afterwards; without work they sleep. A tap ends it.
HEX
NATIVE-ON
\ ( cx cy n -- left ) z = zz + c until |z| > 2 or n times; numbers have 28 binary places, see race.fth
CODE ITERATE 28C102E1 93407C00 93407C21 D2800003 D2800004 9B037C65 9B047C86 8B0600A7 D37AFCE7 B5000127
  9B047C64 935BFC84 8B010084 CB0600A5 935CFCA5 8B0000A3 710006D6 54FFFE81 ;
\ ( from to bytes -- ) ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; 1: ldr x2,[x0],#8; str x2,[x1],#8;
\ subs w22,w22,#8; b.hi 1b; ldr w22,[x23],#4
CODE PUT-LINE 28C102E1 8B000280 8B010281 F8408402 F8008422 710022D6 54FFFFA8 B84046F6 ;
400 CONSTANT DEEPEST
12D773 CONSTANT DOT-STEP             \ 0.0046
3C0 CONSTANT COLUMNS   1EC CONSTANT HIGH    \ points of 2 x 2 pixels; below them are two lines of text
VARIABLE HELPERS                     \ cores with a higher number have a rest
VARIABLE NEXT-COLUMN
CREATE COLUMN-ROOM 4040 ALLOT        \ a column for each core
: ROOM-OF  ( core -- a ) 1000 * COLUMN-ROOM 3F + -40 AND + ;
CREATE TINTS FFFF00 , FF2828 , 28FF28 , 3C8CFF ,       \ red green blue, for core 0 1 2 3
: LIGHT-OF ( tint shift light -- n ) >R RSHIFT FF AND R> * 8 RSHIFT ;
: TINT     ( tint left -- rgb )      \ the longer it took, the lighter; inside it is black
  DUP 0= IF NIP EXIT THEN  DEEPEST SWAP - 6 * 30 + FF MIN >R
  DUP 0 R@ LIGHT-OF  OVER 8 R@ LIGHT-OF 8 LSHIFT OR  SWAP 10 R> LIGHT-OF 10 LSHIFT OR ;
: RGB+     ( rgb a -- a+3 ) 2DUP C!  OVER 8 RSHIFT OVER 1+ C!  SWAP 10 RSHIFT OVER 2 + C!  3 + ;
: COLUMN   ( core column -- )        \ into the core's own memory
  2AC - DOT-STEP * SWAP  DUP 4 * TINTS + @ SWAP ROOM-OF    ( cx tint a )
  HIGH FOR
    >R OVER R> SWAP  R@ F6 - DOT-STEP *  DEEPEST ITERATE
    >R OVER R> TINT  DUP ROT RGB+ RGB+
  NEXT 2DROP DROP ;
: DRAW-COLUMNS ( core -- )
  DUP HELPERS @ > IF DROP EXIT THEN
  BEGIN NEXT-COLUMN CLAIM DUP COLUMNS < WHILE
    2DUP COLUMN  2* STRIDE @ * FB @ + 120 +                ( core to )
    OVER ROOM-OF OVER HIGH 6 * PUT-LINE  OVER ROOM-OF SWAP STRIDE @ + HIGH 6 * PUT-LINE
    DUP 0= IF SENDING? 0= IF SEND THEN THEN                \ only core 0 talks to the display
  REPEAT 2DROP ;
: TIMED    ( helpers -- ms )
  HELPERS !  0 NEXT-COLUMN !  TICKS  ['] DRAW-COLUMNS EVERYWHERE  TICKS SWAP - HZ 3E8 / /  SEND ;
VARIABLE ALONE                       \ ms for one core
CREATE TINT-NAMES 0E C, 0C C, 0A C, 9 C,  \ 0C, as a program may have a word C
: .TIME    ( ms helpers -- )
  DUP 14 * 17 AT  TINT-NAMES OVER + C@ ATTR !  1+ . ." : " DUP . ." ms "
  ALONE @ 64 * SWAP / 64 U/MOD 0 U.R ." ." A U/MOD 0 U.R 0 U.R ."  x" 7 ATTR ! ;
: CORES-DEMO ( -- )
  3 FOR R@ CORE-ON DROP NEXT  0 ECHO !  7D0 EDGE !  PAGE DECIMAL  0 18 AT ." Cores, milliseconds. A tap leaves." 64 MS FRAME
  0 TIMED DUP ALONE ! 0 .TIME
  1 BEGIN DUP #UP 1+ < WHILE DUP TIMED OVER .TIME 1+ REPEAT DROP
  BEGIN INKEY UNTIL  PAGE ALL-CHANGED ;
NATIVE-OFF
CORES-DEMO
