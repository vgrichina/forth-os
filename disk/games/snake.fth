\ Snake: arrows steer, Esc quits. The screen itself is the game board.
HEX
CREATE TRAIL 2000 ALLOT
VARIABLE HEAD VARIABLE STEP VARIABLE LEN VARIABLE T VARIABLE DEAD
: CHAR@   ( pos -- c ) 2* VGA + C@ ;
: DRAW    ( c color pos -- ) POS ! ATTR ! PUT ;
: SPOT    ( t -- a ) 7FF AND 2* 2* TRAIL + ;
: FOOD    BEGIN PIT 7D0 MOD DUP CHAR@ 20 = 0= WHILE DROP REPEAT 4 C ROT DRAW ;
: WALLS   7 ATTR ! PAGE
  50 FOR B2 8 R@ 1- DRAW B2 8 R@ 77F + DRAW NEXT
  19 FOR B2 8 R@ 1- 50 * DRAW B2 8 R@ 50 * 1- DRAW NEXT ;
: TURN    ( step -- ) DUP STEP @ + IF STEP ! ELSE DROP THEN ;
: STEER
  INKEY DUP C8 = IF -50 TURN THEN DUP D0 = IF 50 TURN THEN
  DUP CB = IF -1 TURN THEN DUP CD = IF 1 TURN THEN
  1B = IF 1 DEAD ! THEN ;
: MOVE    \ look at what is ahead, then draw the head and erase the tail
  STEP @ HEAD +!  HEAD @ CHAR@
  DUP 4 = IF 4 LEN +! FOOD ELSE DUP 20 = 0= IF 1 DEAD ! THEN THEN DROP
  DB A HEAD @ DRAW  HEAD @ T @ SPOT !
  T @ LEN @ < 0= IF 20 7 T @ LEN @ - SPOT @ DRAW THEN  1 T +! ;
: SNAKE
  WALLS FOOD 428 HEAD ! 1 STEP ! 8 LEN ! 0 T ! 0 DEAD !
  BEGIN STEER MOVE 50 MS DEAD @ UNTIL
  E ATTR ! 21 C AT ."  GAME OVER, length " DECIMAL LEN @ . ;
SNAKE
