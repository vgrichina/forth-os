\ jsnum.fth: doubles to text and back, exactly, with long integers; see JS.md. A double is ( lo hi ).
HEX
: FNEG    ( d -- d ) 80000000 XOR ;
: FABS    ( d -- d ) 7FFFFFFF AND ;
: NAN     ( -- d ) 0 7FF80000 ;
: INFINITY ( -- d ) 0 7FF00000 ;
: NAN?    ( d -- f ) 7FFFFFFF AND SWAP 0<> IF 1+ THEN 7FF00000 U> ;
: FINITE? ( d -- f ) NIP 7FF00000 AND 7FF00000 <> ;
: F0=     ( d -- f ) 7FFFFFFF AND OR 0= ;
: F>V     ( d -- v ) 2DUP F>INT IF NIP NIP %INT THEN ;    \ integers where possible
: V>F     ( v -- d ) DUP %INT = IF DROP N>F THEN ;        \ of a number
: F>BITS  ( d -- n ) \ as | and the like see it: modulo 2^32
  2DUP FABS 0 43E00000 F< 0= IF 2DUP FINITE? 0= IF 2DROP 0 EXIT THEN 0 41F00000 FMOD THEN  F>L DROP ;

\ --- long integers: how many cells, then these, the low one first. 5F at most ---
180 BUFFER BIG-R   180 BUFFER BIG-S   180 BUFFER BIG-M   180 BUFFER BIG-N   180 BUFFER BIG-T
VARIABLE B-N   VARIABLE B-AT
: B!      ( n b -- ) OVER 0<> 1 AND OVER ! 4 + ! ;
: BCOPY   ( from to -- ) OVER @ 1+ FOR OVER @ OVER ! 4 + SWAP 4 + SWAP NEXT 2DROP ;
: B-LONGER ( n b -- ) DUP @ 5F < IF 1 OVER +! DUP @ 4 * + ! ELSE 2DROP THEN ;
: B*+     ( b n c -- ) \ b * n + c
  SWAP B-N !  OVER 4 + B-AT !  OVER @ FOR                 ( b c )
    B-AT @ @ B-N @ UM*  >R TUCK + TUCK U> 1 AND R> +  SWAP B-AT @ !  4 B-AT +!
  NEXT ?DUP IF SWAP B-LONGER ELSE DROP THEN ;
: B<<     ( b k -- ) \ * 2^k
  1F OVER AND 1 SWAP LSHIFT ROT DUP ROT 0 B*+            ( k b )
  SWAP 5 RSHIFT ?DUP IF OVER @ 0= IF 2DROP EXIT THEN
    2DUP SWAP @ + 5F > IF 2DROP EXIT THEN                 ( b n )
    OVER @ FOR OVER R@ 4 * + @  >R 2DUP R> -ROT  R@ + 4 * + ! NEXT
    2DUP FOR DUP R@ 4 * + 0 SWAP ! NEXT DROP  SWAP +!
  ELSE DROP THEN ;
: B-CMP   ( a b -- n ) \ less, equal, greater: -1 0 1
  2DUP @ SWAP @ SWAP 2DUP = IF DROP ELSE < IF -1 ELSE 1 THEN NIP NIP EXIT THEN
  FOR OVER R@ 4 * + @  OVER R@ 4 * + @  2DUP = IF 2DROP ELSE
    U< IF -1 ELSE 1 THEN NIP NIP R> DROP EXIT THEN NEXT  2DROP 0 ;
: B-CELL  ( b i -- n ) OVER @ OVER < IF 2DROP 0 ELSE 4 * + @ THEN ;
VARIABLE B-I   VARIABLE B-C
: B-      ( a b -- ) \ a - b, a is not less
  1 B-I !  0 B-C !  OVER @ FOR
    OVER B-I @ 4 * + @  OVER B-I @ B-CELL                 ( a b x y )
    2DUP U< >R - DUP B-C @ U< R> OR 1 AND  SWAP B-C @ -  SWAP B-C !
    ROT TUCK B-I @ 4 * + ! SWAP  1 B-I +!
  NEXT DROP  BEGIN DUP @ DUP IF 4 * OVER + @ 0= THEN WHILE -1 OVER +! REPEAT DROP ;
: BIG+    ( a b -- )
  1 B-I !  0 B-C !  2DUP @ SWAP @ - 0 MAX FOR OVER 0 SWAP B-LONGER NEXT
  OVER @ FOR
    OVER B-I @ 4 * + @  OVER B-I @ B-CELL                 ( a b x y )
    OVER + TUCK U> SWAP B-C @ + DUP B-C @ U< ROT OR 1 AND B-C !
    ROT TUCK B-I @ 4 * + ! SWAP  1 B-I +!
  NEXT DROP  B-C @ IF 1 SWAP B-LONGER ELSE DROP THEN ;

\ --- a double to the shortest decimal digits that mean it: Steele and White, Dragon4 ---
CREATE DIGITS 380 ALLOT   VARIABLE #DIG   VARIABLE POINT      \ 0.DIGITS * 10^POINT
: +DIGIT  ( n -- ) 30 + DIGITS #DIG @ + C!  1 #DIG +! ;
VARIABLE F-LO   VARIABLE F-HI   VARIABLE F-E                 \ f * 2^e
: TAKE-APART ( d -- )
  DUP 14 RSHIFT 7FF AND ?DUP IF 433 - F-E ! FFFFF AND 100000 OR ELSE FFFFF AND -432 F-E ! THEN F-HI !  F-LO ! ;
: BF!     ( b -- ) F-LO @ OVER 4 + ! F-HI @ OVER 8 + !  F-HI @ IF 2 ELSE F-LO @ 0<> 1 AND THEN SWAP ! ;
: B10*    ( b n -- ) \ * 10^n
  BEGIN DUP 9 U< 0= WHILE OVER 3B9ACA00 0 B*+ 9 - REPEAT FOR DUP A 0 B*+ NEXT DROP ;
VARIABLE EVEN   VARIABLE M+                                  \ M+ is twice M-?
: R+M     ( -- n ) \ compares R + M+ with S
  BIG-R BIG-T BCOPY  BIG-T BIG-M BIG+  M+ @ IF BIG-T BIG-M BIG+ THEN  BIG-T BIG-S B-CMP ;
: HIGH?   ( -- f ) R+M EVEN @ IF 0< 0= ELSE 0 > THEN ;
: LOW?    ( -- f ) BIG-R BIG-M B-CMP EVEN @ IF 1 < ELSE 0< THEN ;
: SET-RSM ( -- )
  BIG-R BF!  1 BIG-S B!  1 BIG-M B!  F-LO @ 1 AND 0= EVEN !
  F-LO @ 0= F-HI @ 100000 = AND F-E @ -432 > AND 1 AND M+ !
  BIG-R M+ @ 1+ B<<  BIG-S M+ @ 1+ B<<
  F-E @ 0< IF BIG-S F-E @ NEGATE B<< ELSE BIG-R F-E @ B<<  BIG-M F-E @ B<< THEN ;
: BITS-OF ( n -- n ) 0 SWAP BEGIN DUP WHILE 1 RSHIFT SWAP 1+ SWAP REPEAT DROP ;
: ESTIMATE ( -- n ) \ of the power of 10: right, or 1 too small
  F-HI @ IF F-HI @ BITS-OF 20 + ELSE F-LO @ BITS-OF THEN F-E @ + 1-  4D104 * 40000000 + 14 RSHIFT 3FF - ;
: SCALED  ( -- ) \ so that 0 <= R/S < 10
  ESTIMATE DUP POINT !  DUP 0< IF NEGATE BIG-R OVER B10* BIG-M SWAP B10* ELSE BIG-S SWAP B10* THEN
  HIGH? IF 1 POINT +! ELSE BIG-R 1 B10* BIG-M 1 B10* THEN ;
: NEXT-DIGIT ( -- n ) 0 BEGIN BIG-R BIG-S B-CMP 0< 0= WHILE BIG-R BIG-S B- 1+ REPEAT ;
: DRAGON  ( -- )
  SET-RSM SCALED  BEGIN
    NEXT-DIGIT LOW? HIGH? 2DUP OR 0= WHILE 2DROP +DIGIT  BIG-R 1 B10* BIG-M 1 B10*
  REPEAT
  2DUP AND IF 2DROP  BIG-R 1 B<< BIG-R BIG-S B-CMP 0< 0= ELSE NIP THEN  IF 1+ THEN +DIGIT ;
CREATE TENS B8 ALLOT               \ 10^0 to 10^22 are exact
: SET-TENS ( -- ) 0 3FF00000  0 BEGIN DUP 17 < WHILE >R 2DUP R@ 8 * TENS + V!  0 40240000 F* R> 1+ REPEAT DROP 2DROP ;
: TEN^    ( n -- d ) 8 * TENS + V@ ;
: DIGS    ( n -- ) A U/MOD ?DUP IF RECURSE THEN +DIGIT ;
: DIGS-OF ( n k -- ) 1- ?DUP IF >R A U/MOD R> RECURSE THEN +DIGIT ;        \ k digits
: L-DIGITS ( lo hi -- ) 3B9ACA00 UM/MOD ?DUP IF DIGS 9 DIGS-OF ELSE DIGS THEN ;   \ below 2^53
8 BUFFER D-X   8 BUFFER D-Y
: SMALL-ONE ( d -- f ) \ the fast way: is it n / 10^i with n below 10^15?
  2DUP D-X V!  EB1C432D 3F1A36E2 F< IF 0 EXIT THEN                         \ 0.0001
  0 BEGIN DUP D < WHILE
    DUP TEN^ D-X V@ F* D-Y V!  D-Y V@ 26340000 430C6BF5 F< 0= IF DROP 0 EXIT THEN
    D-Y V@ 2DUP FLOOR F= IF
      D-Y V@  2PICK TEN^ F/ D-X V@ F= DUP IF DROP D-Y V@ F>L L-DIGITS  #DIG @ SWAP - POINT ! -1 ELSE NIP THEN EXIT THEN
  1+ REPEAT DROP 0 ;
: STRIP   ( -- ) BEGIN #DIG @ 1 > IF DIGITS #DIG @ + 1- C@ 30 = ELSE 0 THEN WHILE -1 #DIG +! REPEAT ;
: SHORTEST ( d -- ) \ positive, not 0
  0 #DIG !  2DUP SMALL-ONE IF 2DROP ELSE 0 #DIG ! TAKE-APART DRAGON THEN STRIP ;
CREATE OUT 480 ALLOT   VARIABLE OUT#          \ the text is made here
: +OUT    ( c -- ) OUT# @ 480 < IF OUT OUT# @ + C! 1 OUT# +! ELSE DROP THEN ;
: +OUTS   ( a u -- ) FOR COUNT +OUT NEXT DROP ;
: +ZEROS  ( n -- ) 0 MAX FOR 30 +OUT NEXT ;
: +DIGITS ( from n -- ) SWAP DIGITS + SWAP +OUTS ;
: +DECIMAL ( n -- ) A U/MOD ?DUP IF RECURSE THEN 30 + +OUT ;
: +E      ( n -- ) 65 +OUT  DUP 0< IF 2D ELSE 2B THEN +OUT ABS +DECIMAL ;
: SHOW-DIGITS ( -- ) \ as Number.prototype.toString does
  POINT @ DUP 0 > OVER 16 < AND IF
    #DIG @ OVER < IF 0 #DIG @ +DIGITS #DIG @ - +ZEROS EXIT THEN
    0 OVER +DIGITS  #DIG @ OVER > IF 2E +OUT DUP #DIG @ OVER - +DIGITS THEN DROP EXIT THEN
  DUP 1 < OVER -6 > AND IF S" 0." +OUTS NEGATE +ZEROS 0 #DIG @ +DIGITS EXIT THEN
  0 1 +DIGITS  #DIG @ 1 > IF 2E +OUT 1 #DIG @ 1- +DIGITS THEN  1- +E ;
: D>TEXT  ( d -- a u )
  0 OUT# !  2DUP NAN? IF 2DROP S" NaN" EXIT THEN
  2DUP F0= IF 2DROP S" 0" EXIT THEN
  DUP 0< IF 2D +OUT FABS THEN
  2DUP FINITE? IF SHORTEST SHOW-DIGITS ELSE 2DROP S" Infinity" +OUTS THEN  OUT OUT# @ ;
: N>TEXT  ( n -- a u ) 0 OUT# !  DUP 0< IF 2D +OUT NEGATE THEN +DECIMAL OUT OUT# @ ;
: V>DIGITS ( v -- a u ) DUP %INT = IF DROP N>TEXT ELSE D>TEXT THEN ;       \ of a number

\ --- text to double: DIGITS (no point, no leading zeros) * 10^x, rounded right ---
: DIGITS>L ( -- lo hi ) \ of 15 at most
  0 0  0 BEGIN DUP #DIG @ < WHILE >R                                       ( lo hi )
    A * SWAP A UM* ROT +  SWAP DIGITS R@ + C@ 30 - OVER + TUCK U> 1 AND ROT +  R> 1+ REPEAT DROP ;
: BITS-IN ( b -- n ) DUP @ ?DUP IF DUP 1- 20 * ROT ROT 4 * + @ BITS-OF + ELSE DROP 0 THEN ;
VARIABLE Q-LO   VARIABLE Q-HI   VARIABLE Q-E
: DIVIDE  ( -- ) \ Q * 2^Q-E is BIG-R / BIG-S, with 55 or 56 bits
  BIG-R BITS-IN BIG-S BITS-IN - 37 -  -434 MAX  DUP Q-E !                  \ very small ones have fewer
  DUP 0< IF NEGATE BIG-R SWAP B<< ELSE BIG-S SWAP B<< THEN
  0 Q-LO ! 0 Q-HI !  BIG-S 38 B<<  39 FOR
    Q-HI @ 2* Q-LO @ 1F RSHIFT OR Q-HI !  Q-LO @ 2* Q-LO !
    BIG-R BIG-S B-CMP 0< 0= IF BIG-R BIG-S B- 1 Q-LO +! THEN  BIG-R 1 B<<
  NEXT  BIG-R @ IF Q-LO @ 1 OR Q-LO ! THEN ;
: ROUNDED ( -- d ) \ 53 bits, a half, and a bit that says whether there was more
  BEGIN Q-HI @ 800000 U< 0= WHILE
    Q-LO @ DUP 1 AND SWAP 1 RSHIFT OR Q-HI @ 1F LSHIFT OR Q-LO !  Q-HI @ 1 RSHIFT Q-HI !  1 Q-E +! REPEAT
  Q-LO @ 7 AND DUP 3 = SWAP 5 > OR 1 AND                                   ( up )
  Q-LO @ 2 RSHIFT Q-HI @ 1E LSHIFT OR  Q-HI @ 2 RSHIFT                      ( up lo hi )
  DUP 100000 AND IF Q-E @ 434 + DUP 7FE > IF DROP 2DROP DROP INFINITY EXIT THEN 14 LSHIFT + THEN
  >R OVER + DUP 0= ROT AND R> + ;
: DIGITS>D ( x -- d )
  #DIG @ 0= IF DROP 0 0 EXIT THEN
  DUP #DIG @ + DUP 136 > IF 2DROP INFINITY EXIT THEN  -145 < IF DROP 0 0 EXIT THEN
  #DIG @ 10 < OVER ABS 17 < AND IF
    DIGITS>L L>F  ROT DUP 0< IF NEGATE TEN^ F/ ELSE TEN^ F* THEN EXIT THEN
  0 BIG-R !  0 BEGIN DUP #DIG @ < WHILE DIGITS OVER + C@ 30 -  BIG-R @ IF BIG-R A ROT B*+ ELSE BIG-R B! THEN 1+ REPEAT DROP
  1 BIG-S B!  DUP 0< IF NEGATE BIG-S ELSE BIG-R THEN SWAP B10*  DIVIDE ROUNDED ;

VARIABLE T>   VARIABLE T-END       \ the text that is read
: T@      ( -- c ) T> @ DUP T-END @ U< IF C@ ELSE DROP 0 THEN ;
: DIGIT?  ( c -- f ) 30 - A U< ;
VARIABLE T-EXP   VARIABLE T-ANY
: T-DIGITS ( after-point? -- )
  BEGIN T@ DUP DIGIT? WHILE  1 T-ANY !
    DUP 30 = #DIG @ 0= AND IF DROP ELSE
      #DIG @ 190 < IF 30 - +DIGIT ELSE 30 = 0= IF 31 DIGITS 18F + C! THEN 1 T-EXP +! THEN THEN
    DUP T-EXP +!  1 T> +! REPEAT 2DROP ;
: T-EXPONENT ( -- ) \ e+12, if there are digits
  T@ 20 OR 65 = 0= IF EXIT THEN  T> @  1 T> +!  T@ DUP 2D = SWAP 2B = OVER OR IF 1 T> +! THEN     ( was neg )
  T@ DIGIT? 0= IF DROP T> ! EXIT THEN NIP
  0 BEGIN T@ DUP DIGIT? WHILE 30 - SWAP A * + 1869F MIN 1 T> +! REPEAT DROP
  SWAP IF NEGATE THEN T-EXP +! ;
: PARSE-DECIMAL ( a end -- d f ) \ the longest number there; T> is behind it. f: was there any?
  T-END ! T> !  0 #DIG ! 0 T-EXP ! 0 T-ANY !  0 T-DIGITS
  T@ 2E = IF 1 T> +!  -1 T-DIGITS  T-ANY @ 0= IF -1 T> +! THEN THEN
  T-ANY @ IF T-EXPONENT THEN  T-EXP @ DIGITS>D  T-ANY @ ;
