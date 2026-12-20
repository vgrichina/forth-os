HEX
: DESK
  READY @ IF EXIT THEN MOUNT
  S" sys/write.fth" INCLUDED S" sys/cp.fth" INCLUDED
  S" sys/nc.fth" INCLUDED S" sys/tap.fth" INCLUDED S" sys/edit.fth" INCLUDED
  1 READY ! ;
: KINDLE DESK PAPER TOUCH-NAME GRAB KEYBOARD PAGE ." Tap above the keys for panels. BYE closes." CR
  1 TOUCH-ONLY ! ['] INPUT IDLE ! S" NC" EVALUATE ;
HEX
