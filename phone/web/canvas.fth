\ canvas.fth: the page in pixels on the phone's panel, held upright. BROWSE-FB shows the page we have. After
\ view.fth; web-os/sys/canvas.fth does the same in a page.
HEX  NATIVE-ON
\ ( from to rows -- ) pixels of R G B X to a panel's of B G R, 16 at a time: nothing caches its memory, so no reads
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; cbz w22,3f; 1: mov w3,#67
\ 2: ld4 {v0.16b-v3.16b},[x0],#64; mov v4.16b,v2.16b; mov v5.16b,v1.16b; mov v6.16b,v0.16b
\ st3 {v4.16b-v6.16b},[x1],#48; subs w3,w3,#1; b.ne 2b; then 8 more the same way; subs w22,w22,#1; b.ne 1b
\ 3: ldr w22,[x23],#4
CODE PIXELS>PANEL
  28C102E1 8B000280 8B010281 34000216 52800863 4CDF0000 4EA21C44 4EA11C25 4EA01C06 4C9F4024 71000463 54FFFF41
  0CDF0000 0EA21C44 0EA11C25 0EA01C06 0C9F4024 710006D6 54FFFE41 B84046F6 ;
NATIVE-OFF
VARIABLE SENT-IN                   \ ticks it took
: ROWS>     ( row n -- ) OVER ROW-AT ROT STRIDE @ * FB @ + ROT PIXELS>PANEL ;
: TO-PANEL  ( -- )
  BEGIN SENDING? WHILE PET REPEAT  TICKS
  R-H @ VIEW-Y @ OVER MOD -                                     ( ticks rows to the end of the ring )
  0 OVER ROWS>  DUP R-H @ OVER - ROWS> DROP  R-H @ BAR-H ROWS>  SEND  TICKS SWAP - SENT-IN ! ;
' TO-PANEL 'TO-GLASS !

VARIABLE #DOWN                     \ fingers
VARIABLE WEB-TOUCH-AT
: FINGER>   ( i -- ) \ if it is down, to TOUCHES
  8 * FINGERS + DUP C@ 3 AND IF
    #DOWN @ 8 * TOUCHES + OVER 1+ W@ OVER !  SWAP 3 + W@ SWAP 4 + !  1 #DOWN +! ELSE DROP THEN ;
: LOOK-VIEW ( -- ok? ) \ in place of LOOK-TAP and LOOK-PAGE; the keyboard of the text screen sees nobody
  TICKS WEB-TOUCH-AT @ - HZ 3E8 / F * U< IF -1 EXIT THEN
  TICKS WEB-TOUCH-AT !
  LOOK DUP IF 0 #DOWN ! 0 FINGER> 1 FINGER> 0 FINGERS C! 0 FINGERS 8 + C! THEN ;
: DOWN#     ( -- n ) LOOK-VIEW DROP #DOWN @ ;    \ sample now, even if the keyboard has not been polled
VARIABLE VOLUME                    \ its buttons turn pages
: PANEL-IDLE ( -- )
  TCP-DO
  BUTTONS @ 6 AND DUP VOLUME SAME! IF DROP EXIT THEN  DUP 2 = IF C9 DO-KEY THEN  4 = IF D1 DO-KEY THEN ;
: HANDS-ON  ( xt -- )
  0 #DOWN !  0 WEB-TOUCH-AT !  LOOKING @ >R  ['] LOOK-VIEW LOOKING !  CATCH  R> LOOKING !  0 #DOWN !  THROW ;
' DOWN# 'TOUCH !   ' PANEL-IDLE 'IDLE !   ' HANDS-ON 'HANDS !

: BY-CPU    ( -- ) ['] SHOW-CANVAS VIEWER ;
: BROWSE-FB ( -- ) 1 BUSY !  ['] BY-CPU CATCH  ALL-CHANGED 0 BUSY !  THROW ;

\ --- fonts of Android, which are only read; without them the letters are those of the text screen ---
VARIABLE FONT>                     \ where the next one goes
: A-FONT    ( path u which -- )
  >R FONT> @ LETTERS-END 40000 - OVER - LOAD-FILE  DUP 1000 < IF DROP R> DROP EXIT THEN
  FONT> @ OVER R> FONT+ IF 3 + -4 AND FONT> +! ELSE DROP THEN ;
: FONTS     ( -- )
  FONTS-AT FONT> !
  S" system/fonts/Roboto-Regular.ttf" 0 A-FONT  S" system/fonts/Roboto-Bold.ttf" 1 A-FONT
  S" system/fonts/DroidSansMono.ttf" 2 A-FONT  FONT> @ FONTS-TO ;
: ?FONTS    ( -- ) FONT> @ 0= IF ['] FONTS CATCH IF FONTS-AT FONTS-TO THEN THEN ;
0 FONT> !
DECIMAL
