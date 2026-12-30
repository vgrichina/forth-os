\ canvaspl.fth: the inner words of canvas2d.fth in plain Forth, for the CPUs that have no machine code for them: load it
\ behind canvas86.fth or canvasjs.fth. canvas64.fth has the same words, with the same results to the last bit.
HEX  NATIVE-ON
VARIABLE K-A   VARIABLE K-B   VARIABLE K-C   VARIABLE K-D   VARIABLE K-E   VARIABLE K-F
VARIABLE K-I   VARIABLE K-J   VARIABLE K-L   VARIABLE K-M   VARIABLE K-N   VARIABLE K-O
VARIABLE K-X   VARIABLE K-Y   VARIABLE K-U   VARIABLE K-V   VARIABLE K-W   VARIABLE K-Z   VARIABLE K-BOX
: K-AT      ( n -- v ) K-BOX @ + @ ;
: K-MAP     ( ~x ~y m -- ~X ~Y ) \ m: 6 floats a b c d e f; X = a x + c y + e, Y = b x + d y + f
  K-BOX ! K-Y ! K-X !
  0 K-AT K-X @ ~*  8 K-AT K-Y @ ~* ~+ 10 K-AT ~+  4 K-AT K-X @ ~*  C K-AT K-Y @ ~* ~+ 14 K-AT ~+ ;
: K-3RD     ( a b c -- a b c a ) >R OVER R> SWAP ;
: K-4TH     ( a b c d -- a b c d a ) >R K-3RD R> SWAP ;
: K-5TH     ( a b c d e -- a b c d e a ) >R K-4TH R> SWAP ;
: K-ASR     ( n u -- n' ) OVER 0< IF SWAP -1 XOR SWAP RSHIFT -1 XOR ELSE RSHIFT THEN ;         \ with its sign
: K-*/      ( a b c -- n ) \ a * b / c, cut off; c > 0, a >= 0
  >R DUP 0< IF NEGATE UM* R> UM/MOD NIP NEGATE ELSE UM* R> UM/MOD NIP THEN ;

\ --- shapes ---
\ K-RASTER ( edges n box -- ) edges: x y x y in 1/100 of a pixel. box: sheet, cells in a row of it, w, left, top, h, spans.
\ The sheet has a cell for each pixel and 12 more in a row, all 0 before. An edge adds to a row so that the sum of all cells
\ up to a pixel is how much of it lies to the right of the edge, 20000 is all; downwards plus, upwards minus.
\ spans: two halfwords for each row, the first cell that is not 0, and behind the last one.
VARIABLE K-CELLS   VARIABLE K-SPAN   VARIABLE K-MINUS
: K-ADD     ( n a -- ) SWAP K-MINUS @ IF NEGATE THEN SWAP +! ;
: K-SPANNED ( first behind -- ) K-SPAN @ 2 + W@ MAX K-SPAN @ 2 + W!  K-SPAN @ W@ MIN K-SPAN @ W! ;
: K-SLICE   ( xa xb h -- ) \ part of an edge in one row, from left to right, 0 <= xa <= xb <= w
  K-L ! K-B ! K-A !
  K-A @ 8 RSHIFT K-C !  K-B @ FF + 8 RSHIFT 1- K-D !
  K-C @ DUP K-D @ MAX 2 + K-SPANNED
  K-C @ 2 LSHIFT K-CELLS @ +
  K-D @ K-C @ > 0= IF                                            \ in one pixel
    K-A @ K-B @ + K-C @ 9 LSHIFT - K-L @ *  K-L @ 9 LSHIFT OVER -  ROT DUP >R K-ADD  R> 4 + K-ADD EXIT THEN
  K-B @ K-A @ - K-W !  100 K-A @ FF AND - DUP 9 LSHIFT 10000 + K-L @ * K-W @ / K-N !       ( a rest )
  DUP * K-L @ * K-W @ / K-M !  0 K-O !                           \ the first pixel is a triangle
  K-D @ K-C @ - FOR  K-M @ DUP K-O @ - K-3RD K-ADD K-O ! 4 +  K-N @ K-M !  K-L @ 11 LSHIFT K-W @ / K-N +!  NEXT
  K-L @ 9 LSHIFT  K-B @ K-D @ 8 LSHIFT - DUP * K-L @ * K-W @ / -  DUP K-O @ - K-3RD K-ADD  K-L @ 9 LSHIFT SWAP - SWAP 4 + K-ADD ;
: K-ROW-OF  ( x x' h -- ) \ cuts it at the left and at the right
  K-L ! 2DUP > IF SWAP THEN K-B ! K-A !
  K-A @ 0< IF
    K-B @ 1 < IF K-L @ 9 LSHIFT K-CELLS @ K-ADD 0 1 K-SPANNED EXIT THEN
    K-A @ NEGATE K-L @ K-B @ K-A @ - K-*/  DUP NEGATE K-L +!  9 LSHIFT K-CELLS @ K-ADD  0 K-A ! THEN
  K-B @ K-U @ > IF
    K-A @ K-U @ < 0= IF EXIT THEN
    K-U @ K-A @ - K-L @ K-B @ K-A @ - K-*/ K-L !  K-U @ K-B ! THEN
  K-A @ K-B @ K-L @ K-SLICE ;
VARIABLE K-X0   VARIABLE K-Y0   VARIABLE K-X1   VARIABLE K-Y1   VARIABLE K-PER   VARIABLE K-DX   VARIABLE K-DY
: K-ONE     ( edge -- )
  DUP @ C K-AT 8 LSHIFT - K-X0 !  DUP 4 + @ 10 K-AT 8 LSHIFT - K-Y0 !  DUP 8 + @ C K-AT 8 LSHIFT - K-X1 !  C + @ 10 K-AT 8 LSHIFT - K-Y1 !
  K-Y0 @ K-Y1 @ = IF EXIT THEN
  K-Y0 @ K-Y1 @ > DUP K-MINUS ! IF K-Y0 @ K-Y1 @ K-Y0 ! K-Y1 !  K-X0 @ K-X1 @ K-X0 ! K-X1 ! THEN
  K-Y1 @ 1 <  K-Y0 @ K-V @ < 0= OR  K-X0 @ K-U @ < K-X1 @ K-U @ < OR 0= OR IF EXIT THEN
  K-Y1 @ K-Y0 @ - K-DY !  K-X1 @ K-X0 @ - K-DX !  K-DY @ FF > IF 10000 K-DX @ K-DY @ K-*/ ELSE 0 THEN K-PER !
  K-X0 @ 8 LSHIFT  K-Y0 @ 0< IF K-Y0 @ NEGATE 8 LSHIFT K-DX @ K-DY @ K-*/ + 0 K-Y0 ! THEN      ( x in 1/10000 )
  BEGIN K-Y0 @ DUP K-V @ < SWAP K-Y1 @ < AND WHILE
    K-Y0 @ 8 RSHIFT DUP 2 LSHIFT 18 K-AT + K-SPAN !  4 K-AT * 2 LSHIFT 0 K-AT + K-CELLS !
    100 K-Y0 @ FF AND -  K-Y1 @ K-Y0 @ - 2DUP > IF NIP K-X1 @ 8 LSHIFT ELSE
      2DUP = IF DROP K-X1 @ 8 LSHIFT ELSE DROP 2DUP 100 = IF K-PER @ + ELSE OVER 8 LSHIFT K-DX @ K-DY @ K-*/ + THEN THEN THEN  ( x h x' )
    OVER K-Y0 +!  DUP >R 8 K-ASR ROT 8 K-ASR SWAP ROT K-ROW-OF  R> REPEAT DROP ;
: K-RASTER  ( edges n box -- )
  K-BOX !  8 K-AT 8 LSHIFT K-U !  14 K-AT DUP 8 LSHIFT K-V !
  18 K-AT SWAP FOR FFFF OVER ! 4 + NEXT DROP
  FOR DUP K-ONE 10 + NEXT DROP ;

\ K-SUM ( to line odd? box -- ) the sheet of K-RASTER to a byte for each pixel, where the spans say, FF is all of it; the sheet
\ is 0 again. What is beside the spans in the bytes is not written.
: K-BLUR    ( in out n d m -- ) \ bytes: the sum of d bytes up to each of n, times m / 10000
  K-B ! K-A !  0 K-N !  FOR OVER C@ K-N +!  OVER K-A @ - C@ NEGATE K-N +!  K-N @ K-B @ * 8000 + 10 RSHIFT FF MIN OVER C!  1+ SWAP 1+ SWAP NEXT 2DROP ;
: K-THREAD  ( from step to step n -- ) \ n bytes
  SWAP K-A ! ROT K-B !  FOR OVER C@ OVER C!  K-A @ + SWAP K-B @ + SWAP NEXT 2DROP ;
: K-SAME    ( c to n -- ) FOR 2DUP C! 1+ NEXT 2DROP ;            \ n bytes
VARIABLE K-ODD
: K-MUCH    ( sum -- byte )
  ABS K-ODD @ IF 3FFFF AND 40000 OVER - MIN THEN  100 + 9 RSHIFT 100 MIN DUP 8 RSHIFT - ;
: K-SUMMED  ( to cells n -- ) FOR DUP @ K-N +! 0 OVER ! 4 + SWAP K-N @ K-MUCH OVER C! 1+ SWAP NEXT 2DROP ;
: K-SUM     ( to line odd? box -- )
  K-BOX ! K-ODD ! K-L !  18 K-AT K-SPAN !  0 K-AT  14 K-AT FOR                                      ( to cells )
    K-SPAN @ W@ K-A !  K-SPAN @ 2 + W@ K-B !  K-A @ K-B @ < IF
      0 K-N !  2DUP K-A @ 2 LSHIFT + SWAP K-A @ + SWAP  K-B @ K-A @ - 7 + 8 / 8 * K-SUMMED
      K-N @ K-MUCH ?DUP IF K-B @ 8 K-AT < IF K-3RD K-B @ + 8 K-AT K-B @ - K-SAME 8 K-AT K-B ! ELSE DROP THEN THEN  K-B @ 8 K-AT MIN K-B ! THEN
    K-A @ K-B @ < IF K-B @ K-SPAN @ 2 + W! ELSE 0 K-SPAN @ ! THEN
    4 K-SPAN +!  4 K-AT 2 LSHIFT + SWAP K-L @ + SWAP NEXT 2DROP ;

: K-CELL    ( ~ -- n ) 43800000 ~* 3F000000 ~+ ~>N ;             \ to 1/100
: K-GO-ON   ( x y box -- ) >R  DUP R@ 4 + @ MIN R@ 4 + ! R@ C + @ MAX R@ C + !  DUP R@ @ MIN R@ ! R@ 8 + @ MAX R> 8 + ! ;
: K-EDGE!   ( x y x y a -- a' ) >R R@ C + ! R@ 8 + ! R@ 4 + ! R@ ! R> 10 + ;
\ of a path: points of 2 floats, the lowest bit of x begins a new part, and all parts are shut. box: how far they go, left top
\ right bottom
: K-TO-EDGES ( points n edges box -- edges' )
  K-BOX !  0 K-A ! 0 K-B ! 0 K-C ! 0 K-D !  SWAP FOR                                              ( points edges )
    OVER @ K-CELL K-X !  OVER 4 + @ K-CELL K-Y !  K-X @ K-Y @ K-BOX @ K-GO-ON
    OVER @ 1 AND IF K-A @ K-B @ K-C @ K-D @ K-X @ K-C ! K-Y @ K-D ! ELSE K-A @ K-B @ K-X @ K-Y @ THEN K-5TH K-EDGE! NIP
    K-X @ K-A ! K-Y @ K-B !  SWAP 8 + SWAP NEXT NIP
  >R K-A @ K-B @ K-C @ K-D @ R> K-EDGE! ;
: K-FAR?    ( n -- f ) ABS 1F4000 SWAP U< ;
\ one more; behind the box are where it goes and where there is no room any more
: K-EDGE,   ( ~x ~y ~x ~y box -- far? )
  K-BOX !  K-CELL K-Y1 ! K-CELL K-X1 ! K-CELL K-Y0 ! K-CELL K-X0 !
  K-X0 @ K-FAR? K-Y0 @ K-FAR? OR K-X1 @ K-FAR? OR K-Y1 @ K-FAR? OR IF 1 EXIT THEN
  10 K-AT DUP 14 K-AT U< IF
    >R K-X0 @ K-Y0 @ K-X1 @ K-Y1 @ R> K-EDGE! K-BOX @ 10 + !  K-X0 @ K-Y0 @ K-BOX @ K-GO-ON  K-X1 @ K-Y1 @ K-BOX @ K-GO-ON 0 ELSE DROP 0 THEN ;

\ K-SPIN ( to n block -- ) points on an ellipse; block: middle, U, V, cosine and sine where it begins, and of a step; a point
\ is middle + U cos + V sin
: K-ROUND-AT ( n -- ~ ) DUP K-AT  OVER 8 + K-AT 18 K-AT ~* ~+  SWAP 10 + K-AT 1C K-AT ~* ~+ -2 AND ;
: K-SPIN    ( to n block -- )
  K-BOX !  FOR  0 K-ROUND-AT OVER !  4 K-ROUND-AT OVER 4 + !  8 +
    18 K-AT 20 K-AT ~* 1C K-AT 24 K-AT ~* ~-  1C K-AT 20 K-AT ~* 18 K-AT 24 K-AT ~* ~+  K-BOX @ 1C + ! K-BOX @ 18 + ! NEXT DROP ;
\ K-BEND ( to n block -- ) points on a curve; block: a b c d, each for x and y; ((a t + b) t + c) t + d for t = 1/n 2/n ..
: K-BENT    ( n -- ~ ) DUP K-AT K-U @ ~* OVER 8 + K-AT ~+ K-U @ ~* OVER 10 + K-AT ~+ K-U @ ~* SWAP 18 + K-AT ~+ -2 AND ;
: K-BEND    ( to n block -- )
  K-BOX !  3F800000 OVER N>~ ~/ K-V !  0 K-I !
  FOR 1 K-I +! K-I @ N>~ K-V @ ~* K-U !  0 K-BENT OVER !  4 K-BENT OVER 4 + !  8 + NEXT DROP ;

\ --- pixels: R G B A, the colors times A ---
: K-/FF     ( n -- n' ) 80 + DUP 8 RSHIFT + 8 RSHIFT ;           \ rounded
: K-PART    ( p n -- p' ) \ all four times n / FF
  OVER FF00FF AND OVER * 800080 + DUP 8 RSHIFT FF00FF AND + 8 RSHIFT FF00FF AND
  ROT ROT SWAP 8 RSHIFT FF00FF AND * 800080 + DUP 8 RSHIFT FF00FF AND + FF00FF00 AND OR ;
: K-SAT     ( p q -- p' ) \ added, but at most FF
  2DUP FF00FF AND SWAP FF00FF AND + DUP 1000100 AND DUP 8 RSHIFT - OR FF00FF AND
  ROT ROT 8 RSHIFT FF00FF AND SWAP 8 RSHIFT FF00FF AND + DUP 1000100 AND DUP 8 RSHIFT - OR FF00FF AND 8 LSHIFT OR ;
: K-SHOWN   ( to p -- ) \ p over it
  DUP 18 RSHIFT DUP 0= IF 2DROP DROP EXIT THEN  FF XOR ?DUP IF K-3RD @ SWAP K-PART K-SAT THEN SWAP ! ;
\ box: to, its line, w, h, color, how much of it: a byte a pixel, the line there, spans or 0
: K-INK     ( box -- )
  K-BOX !  0 K-AT 14 K-AT  1C K-AT K-SPAN !  C K-AT FOR                                           ( to cov )
    2DUP K-SPAN @ IF K-SPAN @ W@ K-SPAN @ 2 + W@ OVER - 0 MAX  4 K-SPAN +! ELSE 0 8 K-AT THEN     ( .. to cov first n )
    >R DUP >R + SWAP R> 2 LSHIFT + SWAP R> FOR
      DUP C@ ?DUP IF 10 K-AT SWAP K-PART K-3RD SWAP K-SHOWN THEN 1+ SWAP 4 + SWAP NEXT 2DROP
    18 K-AT + SWAP 4 K-AT + SWAP NEXT 2DROP ;
: K-TIMES   ( pixels cov n -- ) FOR OVER @ OVER C@ K-PART K-3RD ! 1+ SWAP 4 + SWAP NEXT 2DROP ;       \ only so much of each
: K-OVER    ( to from n -- ) FOR 2DUP @ K-SHOWN 4 + SWAP 4 + SWAP NEXT 2DROP ;                 \ pixels over others
: K-OVER-BG ( to from n bg -- ) K-A ! FOR K-A @ K-3RD ! 2DUP @ K-SHOWN 4 + SWAP 4 + SWAP NEXT 2DROP ;
\ K-BLEND ( to from n mode -- ) S * A + D * B, mode has 6 bytes: A = Da & m1 ^ m0; B = (Sa & m4 | m3) - (S & m5) ^ m2, for each color
: K-M@      ( i -- n ) K-M @ + C@ ;
: K-BLEND   ( to from n mode -- )
  K-M !  FOR
    OVER 3 + C@ 1 K-M@ AND 0 K-M@ XOR K-A !  DUP 3 + C@ 4 K-M@ AND 3 K-M@ OR K-B !
    4 FOR DUP C@ DUP 5 K-M@ AND K-B @ SWAP - 2 K-M@ XOR FF AND  K-4TH C@ * K-/FF  SWAP K-A @ * K-/FF + FF MIN  K-3RD C!
      1+ SWAP 1+ SWAP NEXT NEXT 2DROP ;
: K-MASKED  ( cov mask n -- ) FOR OVER C@ OVER C@ * K-/FF K-3RD C! 1+ SWAP 1+ SWAP NEXT 2DROP ;        \ bytes, only so much of each
: K-ONTO    ( mask cov n -- ) FOR OVER C@ OVER C@ SWAP OVER FF XOR * K-/FF + K-3RD C! 1+ SWAP 1+ SWAP NEXT 2DROP ;       \ bytes: this, too
: K-FILLED  ( box -- ) K-BOX !  0 K-AT  C K-AT FOR 10 K-AT OVER 8 K-AT FOR 2DUP ! 4 + NEXT 2DROP 4 K-AT + NEXT DROP ;    \ as K-INK, but all of it
: K-COPY    ( from to n -- ) FOR OVER @ OVER ! 4 + SWAP 4 + SWAP NEXT 2DROP ;                  \ n pixels, upwards
: K-ROW= ( a b n -- f )
  FOR 2DUP @ SWAP @ = 0= IF 2DROP R> DROP 0 EXIT THEN 4 + SWAP 4 + SWAP NEXT 2DROP -1 ;
: K-DIFF-SPAN ( a b n -- x0 x1 )
  K-J ! K-B ! K-A ! 0 K-I !
  BEGIN K-I @ K-J @ < IF K-A @ K-I @ 4 * + @ K-B @ K-I @ 4 * + @ = ELSE 0 THEN WHILE
    1 K-I +!
  REPEAT
  K-I @ K-J @ = IF 0 0 EXIT THEN
  BEGIN K-I @ K-J @ < IF K-A @ K-J @ 1- 4 * + @ K-B @ K-J @ 1- 4 * + @ = ELSE 0 THEN WHILE
    -1 K-J +!
  REPEAT
  K-I @ K-J @ ;
: K-OPAQUE-ROW? ( pixels n -- f )
  FOR DUP @ FF000000 U< IF DROP R> DROP 0 EXIT THEN 4 + NEXT DROP -1 ;
: K-PRE     ( from to n -- ) \ n pixels of an ImageData to ours
  FOR OVER @ DUP 18 RSHIFT K-PART FFFFFF AND  K-3RD @ FF000000 AND OR  OVER ! 4 + SWAP 4 + SWAP NEXT 2DROP ;
: K-UNPRE   ( from to n -- ) \ and back
  FOR OVER @ DUP 18 RSHIFT DUP 1- FE U< IF
      K-A !  DUP FF000000 AND  3 FOR OVER R@ 1- 3 LSHIFT RSHIFT FF AND FF * K-A @ 1 RSHIFT + K-A @ / FF MIN R@ 1- 3 LSHIFT LSHIFT OR NEXT NIP
    ELSE DROP THEN  OVER ! 4 + SWAP 4 + SWAP NEXT 2DROP ;

\ --- rows of pixels from gradients and pictures ---
: K-BYTE    ( ~ -- n ) 3F000000 ~+ ~>N 0 MAX FF MIN ;
: K-LEVEL   ( i -- ~ ) 2 LSHIFT DUP K-AT SWAP 10 + K-AT K-U @ ~* ~+ ;
\ K-RAMP ( to n block -- ) block: a color, 4 floats up to 255, and what each step adds
: K-RAMP    ( to n block -- )
  K-BOX !  0 K-I !  FOR
    K-I @ N>~ K-U !  3 K-LEVEL DUP 3B808081 ~* K-V !  K-BYTE
    3 FOR 8 LSHIFT R@ 1- K-LEVEL K-V @ ~* K-BYTE OR NEXT  OVER ! 4 +  1 K-I +! NEXT DROP ;
: K-TABLE   ( ~ table -- p ) SWAP ~>N 0 MAX FF MIN 2 LSHIFT + @ ;
: K-GRADE   ( to n ~t ~dt table -- ) \ colors of a table of 100, number t, t + dt ..
  K-BOX ! K-V ! K-U ! 0 K-I !  FOR  K-I @ N>~ K-V @ ~* K-U @ ~+ K-BOX @ K-TABLE OVER ! 4 +  1 K-I +! NEXT DROP ;
\ K-ROUND ( to n block -- ) the same between two circles. block: x y from the middle of the first; what a step adds; how far it
\ is to the middle of the second, x y; the first radius r and how much longer d the second is; a = x x + y y - d d, 1 / a;
\ r d, r r; the table. The larger t with r + t d >= 0, or nothing
: K-SIZED   ( ~t -- ~t f ) DUP 1C K-AT ~* 18 K-AT ~+ 0 ~< 0= ;
: K-CIRCLE  ( -- p ) \ at K-X K-Y
  K-X @ 10 K-AT ~* K-Y @ 14 K-AT ~* ~+ 28 K-AT ~+ K-B !
  K-B @ DUP ~*  K-X @ DUP ~* K-Y @ DUP ~* ~+ 2C K-AT ~-  20 K-AT ~* ~-
  DUP 0 ~< IF DROP 0 EXIT THEN  ~SQRT 20 K-AT 80000000 AND XOR K-C !
  K-B @ K-C @ ~+ 24 K-AT ~* K-SIZED 0= IF DROP  K-B @ K-C @ ~- 24 K-AT ~* K-SIZED 0= IF DROP 0 EXIT THEN THEN
  43800000 ~* 30 K-AT K-TABLE ;
: K-ROUND   ( to n block -- )
  K-BOX ! 0 K-I !  FOR  K-I @ N>~ DUP 8 K-AT ~* 0 K-AT ~+ K-X !  C K-AT ~* 4 K-AT ~+ K-Y !  K-CIRCLE OVER ! 4 +  1 K-I +! NEXT DROP ;
\ K-PICK ( to n block -- ) from a picture. block: x y in 1/10000 of a pixel, and what a step adds; its first pixel, and the bytes
\ in a row; first and last x y that are there (x y x y); how: 1 the nearest, else between four; 2 again and again to the
\ right, 4 downwards, else the edge goes on; 8 nothing beside it
: K-INSIDE  ( i last again? -- i' ) IF 1+ DUP >R /MOD DROP DUP 0< IF R@ + THEN R> DROP ELSE MIN 0 MAX THEN ;
: K-COL     ( i -- i' ) K-C @ 28 K-AT 2 AND K-INSIDE ;
: K-LINE-AT ( i -- a ) K-D @ 28 K-AT 4 AND K-INSIDE 14 K-AT * 10 K-AT + ;
: K-LERP    ( i -- n ) \ byte i of the four around, K-M K-O above, K-A K-B below
  >R  K-M @ R@ + C@ 100 K-X @ - *  K-O @ R@ + C@ K-X @ * +  100 K-Y @ - *
  K-A @ R@ + C@ 100 K-X @ - *  K-B @ R> + C@ K-X @ * +  K-Y @ * + 8000 + 10 RSHIFT ;
: K-ONE-OF  ( -- p ) \ at K-U K-V
  28 K-AT 8 AND IF
    28 K-AT 1 AND IF 0 ELSE 8000 THEN  28 K-AT 2 AND 0= IF DUP K-U @ + 10 K-ASR 18 K-AT - K-C @ SWAP U< IF DROP 0 EXIT THEN THEN
    28 K-AT 4 AND 0= IF DUP K-V @ + 10 K-ASR 1C K-AT - K-D @ SWAP U< IF DROP 0 EXIT THEN THEN DROP THEN
  K-U @ 10 K-ASR 18 K-AT -  K-V @ 10 K-ASR 1C K-AT -
  28 K-AT 1 AND IF K-LINE-AT SWAP K-COL 2 LSHIFT + @ EXIT THEN                                   ( x y )
  DUP K-LINE-AT SWAP 1+ K-LINE-AT ROT DUP K-COL 2 LSHIFT SWAP 1+ K-COL 2 LSHIFT                 ( above below x x' )
  K-3RD OVER + K-B !  K-4TH + K-O !  DUP ROT + K-A !  + K-M !
  K-U @ 8 RSHIFT FF AND K-X !  K-V @ 8 RSHIFT FF AND K-Y !
  0 4 FOR 8 LSHIFT R@ 1- K-LERP OR NEXT ;
: K-PICK    ( to n block -- )
  K-BOX !  20 K-AT 18 K-AT - K-C !  24 K-AT 1C K-AT - K-D !
  28 K-AT 1 AND IF 0 ELSE 8000 THEN  0 K-AT OVER - K-U !  4 K-AT SWAP - K-V !
  FOR K-ONE-OF OVER ! 4 +  8 K-AT K-U +!  C K-AT K-V +! NEXT DROP ;
NATIVE-OFF
