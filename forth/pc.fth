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

\ Optional monochrome VGA palette. Keep the original DAC entries for a live
\ return to classic, including the attribute controller's palette mapping.
10 BUFFER THEME-DAC-INDEX 30 BUFFER THEME-DAC-RGB
: THEME-PC-ATTR ( color -- dac )
  3DA PC@ DROP 3C0 PC! 3C1 PC@ 3DA PC@ DROP 20 3C0 PC! ;
: THEME-PC-SAVE
  10 FOR 10 R@ - DUP THEME-PC-ATTR DUP ROT THEME-DAC-INDEX + C! 3C7 PC!
    10 R@ - 3 * THEME-DAC-RGB + 3 FOR 3C9 PC@ OVER C! 1+ NEXT DROP NEXT ;
: THEME-PC-PAPER
  THEME-PC-SAVE 10 FOR 10 R@ - DUP THEME-DAC-INDEX + C@ 3C8 PC!
    DUP 0= SWAP 1 = OR 3F AND DUP 3C9 PC! DUP 3C9 PC! 3C9 PC! NEXT ;
: THEME-PC-CLASSIC
  10 FOR 10 R@ - DUP THEME-DAC-INDEX + C@ 3C8 PC!
    3 * THEME-DAC-RGB + 3 FOR COUNT 3C9 PC! NEXT DROP NEXT ;
: THEME-PC-REFRESH PAPER-THEME @ IF THEME-PC-PAPER ELSE THEME-PC-CLASSIC THEN ;
' THEME-PC-REFRESH THEME-REDRAW !
