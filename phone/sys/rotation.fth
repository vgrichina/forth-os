\ Physical panel coordinates are portrait, with (0,0) at the earpiece on the left.
\ Quarter turns of the phone counterclockwise. Gravity points up on a resting sensor.
DECIMAL
VARIABLE TURN# VARIABLE TURN-NEXT VARIABLE TURN-SINCE VARIABLE TURN-LAST
VARIABLE TURN-AUTO VARIABLE TURN-HELD
: TALL? TURN# @ 1 AND 0= ;
: FACE-UP ( x y -- turn )
  2DUP ABS SWAP ABS - DUP 180 > IF DROP NIP DUP ABS 550 > IF 0< IF 2 ELSE 0 THEN EXIT THEN
  ELSE -180 < IF DROP DUP ABS 550 > IF 0< IF 3 ELSE 1 THEN EXIT THEN
    ELSE 2DROP TURN# @ EXIT THEN THEN DROP TURN# @ ;
: SCREEN-XY ( physical-x physical-y -- x y )
  TURN# @ DUP 0= IF DROP EXIT THEN DUP 1 = IF DROP SWAP 1079 SWAP - EXIT THEN
  2 = IF 1919 SWAP - SWAP 1079 SWAP - SWAP EXIT THEN 1919 SWAP - SWAP ;
: ROTATED? ( -- flag ) \ keep the last attitude when flat, on a diagonal or during a gesture
  TURN-AUTO @ 0= TURN-HELD @ OR TICKS TURN-LAST @ - HZ 10 / U< OR IF 0 EXIT THEN
  TICKS TURN-LAST ! ['] ACCEL CATCH IF 0 TURN-AUTO ! 0 EXIT THEN
  DROP FACE-UP DUP TURN-NEXT @ = 0= IF TURN-NEXT ! TICKS TURN-SINCE ! 0 EXIT THEN
  DUP TURN# @ = TICKS TURN-SINCE @ - HZ 5 / U< OR IF DROP 0 EXIT THEN TURN# ! -1 ;
