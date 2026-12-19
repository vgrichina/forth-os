\ Mandelbrot set in 8-bit fixed point
: *.  ( a b -- n ) * 256 / ;
VARIABLE CX VARIABLE CY VARIABLE X VARIABLE Y
: ESCAPE ( -- n ) \ iterations left when the point escapes
  0 X ! 0 Y !
  30 BEGIN
    X @ DUP *. Y @ DUP *. 2DUP + 1024 < >R - CX @ +
    X @ Y @ *. 2* CY @ + Y ! X !
    DUP R> AND WHILE 1-
  REPEAT ;
: DRAW
  24 FOR
    80 FOR
      R@ 80 SWAP - 10 * 550 - CX !
      R> R> SWAP OVER >R >R  12 - 26 * CY !
      ESCAPE DUP 15 MOD 1+ ATTR ! IF 219 ELSE 32 THEN PUT
    NEXT
  NEXT 7 ATTR ! ;
PAGE DRAW
