\ pc.fth: PC drivers: VGA text, PS/2, COM1, PIT.

: PLATFORM S" forth-os x86" ;

\ --- screen ---
B8000 PHYS CONSTANT VGA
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
: SERIAL  ( c -- ) BEGIN 3FD PC@ 20 AND UNTIL 3F8 PC! ;
: CRTC    ( n reg -- ) 3D4 PC! 3D5 PC! ;
: CURSOR  ?SCROLL POS @ DUP F CRTC 8 RSHIFT E CRTC ;

\ --- keyboard, or else COM1 ---
: DEVICE  ( -- event | 0 )
  3FD PC@ 1 AND IF 3F8 PC@ 100 + ELSE 64 PC@ 1 AND IF 60 PC@ ELSE 0 THEN THEN ;

\ --- timing and power ---
: PIT     ( -- n ) 0 43 PC! 40 PC@ 40 PC@ 8 LSHIFT OR ;  \ 1.19 MHz, falling
: MS      ( n -- ) FOR PIT BEGIN DUP PIT - FFFF AND 4A9 > UNTIL DROP NEXT ;
: BYE     2000 604 PW! BEGIN AGAIN ;   \ QEMU ACPI power off
