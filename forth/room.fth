\ room.fth: the dictionary must not grow over what lies behind it. ALLOT , and C, look, and HEADER in
\ source.fth does. If it is full, that is an error with the word's name, and the word is gone again.
HEX
\ Where a dictionary may be, from and to: below the stacks; a game's own place; the houses of Wi-Fi and
\ Bluetooth, see phone/sys/reside.fth; the hardware page's; the phone's big one, see ramdisk.fth; the browser's house
\ A PC with enough RAM has no phone framebuffer here, so its large dictionary runs up to the browser.
CREATE ROOMS 0 , E0000 ,  400000 , 2A00000 ,  2A00000 , 2B00000 ,  2B00000 , 2C00000 ,  2C00000 , 2D00000 ,
  2D00000 , 337F000 ARCH @ 1 = RAM-KB @ 10400 U< 0= AND C81000 AND + ,  4000000 , 4800000 ,  0 , 0 ,
VARIABLE DP-LO                     \ where the one starts that we are in
VARIABLE DP-SPAN   0 DP-SPAN !     \ its size but the last 100 bytes, so that all who look stop there; 0: none
: FIND-ROOM ( -- ) \ where is HERE? A program may have set DP
  0 DP-SPAN !  ROOMS BEGIN DUP 4 + @ WHILE
    HERE OVER @ -  OVER DUP 4 + @ SWAP @ - U< IF DUP @ DP-LO !  DUP 4 + @ SWAP @ - 100 - DP-SPAN ! EXIT THEN
  8 + REPEAT DROP ;
: FITS?     ( n -- f ) HERE DP-LO @ -  DUP DP-SPAN @ U< IF + DP-SPAN @ U< ELSE 2DROP 0 THEN ;
: NO-ROOM?  ( n -- f ) DUP FITS? IF DROP 0 ELSE FIND-ROOM FITS? 0= THEN ;
: FORGET-IT ( -- ) LATEST @ DP-LO @ - DP-SPAN @ 100 + U< IF LATEST @ DUP @ LATEST ! DP ! THEN ;
: TOO-FULL  ( a u forget? -- ) >R TYPE SPACE  R> IF FORGET-IT THEN  S" does not fit, the dictionary is full" ERROR ;
: FULL      ( forget? -- ) LATEST @ 8 + COUNT 3F AND ROT TOO-FULL ;
: MADE?     ( -- f ) LATEST @ 4 + @  DUP @ 1 =  SWAP DUP 4 + @ SWAP C + =  AND ;   \ with CREATE
: SWAP-IN   ( old new -- ) OVER !  0 SWAP 4 + ! ;      \ REPLACE, as long as no word is machine code
' ALLOT  ' C,  ' ,
: ,         ( n -- ) HERE DP-LO @ - DP-SPAN @ U< 0= IF 4 NO-ROOM? IF -1 FULL THEN THEN  HERE ! 4 DP +! ;
: C,        ( c -- ) HERE DP-LO @ - DP-SPAN @ U< 0= IF 1 NO-ROOM? IF -1 FULL THEN THEN  HERE C! 1 DP +! ;
: ALLOT     ( n -- ) DUP NO-ROOM? IF MADE? FULL THEN  DP +! ;
' , SWAP-IN  ' C, SWAP-IN  ' ALLOT SWAP-IN
