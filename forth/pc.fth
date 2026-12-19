\ pc.fth: PC drivers: cursor, PS/2, COM1, PIT.

: PLATFORM S" forth-os x86" ;

\ --- cursor and COM1 ---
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
