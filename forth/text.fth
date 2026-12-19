\ text.fth: an 80 x 25 text screen at VGA, laid out as on a PC: a character
\ byte, then a color byte.
VARIABLE POS                \ 0..7CF, 7D0 = scroll before the next character
VARIABLE ATTR  7 ATTR !
: AT      ( x y -- ) 50 * + POS ! ;
: PUT     ( c -- ) POS @ 2* VGA + SWAP OVER C! ATTR @ SWAP 1+ C! 1 POS +! ;
: BLANKS  ( pos n -- ) OVER POS ! FOR 20 PUT NEXT POS ! ;
: PAGE    0 7D0 BLANKS ;
: ?SCROLL POS @ 7CF > IF VGA A0 + VGA F00 MOVE 780 50 BLANKS THEN ;
: SCREEN  ( c -- )
  ?SCROLL
  DUP D = IF DROP POS @ DUP 50 MOD - POS ! ELSE
  DUP A = IF DROP 50 POS +! ELSE
  DUP 8 = IF DROP -1 POS +! ELSE PUT THEN THEN THEN ;
