\ nctap.fth: fingers for full-screen programs, those that turn ECHO off. Boots into the commander.
HEX
VARIABLE TAP-CELL                  \ where on the text screen
VARIABLE TAP-KEY  3B TAP-KEY !     \ the scancode it counts as: F1
VARIABLE WAS-DOWN
: FINGER-CELL ( -- i ) \ as the phone is held
  437 FINGERS 1+ W@ - 2B / 18 MIN 50 *  FINGERS 3 + W@ 50 * 780 / 4F MIN + ;
: LOOK-TAP ( -- ok? ) \ in place of LOOK; hides from the keyboard what is above it
  ECHO @ BUSY @ 0= OR  BUTTONS @ 6 AND 0= OR 0= IF 3B LATER ! THEN  \ no keyboard to show: volume is a key
  LOOK DUP 0= IF EXIT THEN
  FINGERS C@ 3 AND 0= IF 0 WAS-DOWN ! EXIT THEN
  FINGER-CELL DUP EDGE @ < ECHO @ 0= AND IF
    WAS-DOWN @ 0= IF DUP SKIP @ + TAP-CELL !  TAP-KEY @ LATER !  1 STAY ! THEN  0 FINGERS C!
  THEN DROP  1 WAS-DOWN ! ;
' LOOK-TAP LOOKING !

: COMMANDER ( -- )
  TICKS BEGIN INKEY DROP  LINKED @ OVER TICKS SWAP - HZ 2* U< 0= OR UNTIL DROP  \ let USB in first
  7D0 EDGE !  TICKS SINCE-TICK !
  DISK 0= IF ." no disk " EXIT THEN
  1 CONSOLE !                        \ see remote.fth
  MOUNT  DECIMAL  S" sys/init.fth" INCLUDED ;
