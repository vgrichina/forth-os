\ menu.fth: the menu, and the loop in which all of it runs.
HEX
\ --- the menu: choose with a tap, or with the arrows and Enter; m, or the corner above on the
\ right, opens it ---
VARIABLE FLIGHT?                         \ flying, not playing
VARIABLE LEAVING                         \ Quit has been chosen
VARIABLE LINE-NOW                           \ the chosen line
VARIABLE LEVEL#                          \ 0 start, 1 to 8 e1m1 to e1m8
CREATE E1MX RAW 65 31 6D 30 ;
: LEVEL>   ( -- a u ) LEVEL# @ DUP IF 30 + E1MX 3 + C! E1MX 4 ELSE DROP S" start" THEN ;
: SKILL>   ( -- a u ) THE-SKILL @ DUP 0= IF DROP S" easy" EXIT THEN  DUP 1 = IF DROP S" normal" EXIT THEN
  2 = IF S" hard" ELSE S" nightmare" THEN ;
: BEGIN-AT ( a u -- ) 0 FLIGHT? !  0 MENU? !  NEW-GAME ;
: DO-GO-ON 0 MENU? ! ;
: DO-NEW   S" start" BEGIN-AT ;
: DO-SKILL THE-SKILL @ 1+ 3 AND THE-SKILL ! ;
: DO-LEVEL LEVEL> BEGIN-AT ;
: DO-FLY   LEVEL> LIFT-OFF 1 FLIGHT? ! 0 MENU? ! ;
: DO-QUIT  1 LEAVING ! ;
CREATE CHOICES ' DO-GO-ON , ' DO-NEW , ' DO-SKILL , ' DO-LEVEL , ' DO-FLY , ' DO-QUIT ,
: OTHER-ONE   ( step -- ) \ the skill or the level, with left and right
  S" misc/menu3.wav" CLICKS
  LINE-NOW @ 2 = IF THE-SKILL @ + 3 AND THE-SKILL ! EXIT THEN
  LINE-NOW @ 3 5 WITHIN IF LEVEL# @ + 9 + 9 U/MOD DROP LEVEL# ! ELSE DROP THEN ;
: CHOSEN   S" misc/menu2.wav" CLICKS  LINE-NOW @ 4 * CHOICES + @ EXECUTE ;
: AT-TAP   ( -- ) \ at the right end of a line: the next level
  TAP-Y @ 38 - DUP 0< IF DROP EXIT THEN  1C / DUP 5 > IF DROP EXIT THEN  LINE-NOW !
  LINE-NOW @ 3 5 WITHIN TAP-X @ F8 > AND IF 1 OTHER-ONE ELSE CHOSEN THEN ;
: MENU-STEP ( -- )
  CHOICE @ ?DUP 0= IF EXIT THEN  0 CHOICE !
  DUP 100 = IF DROP AT-TAP EXIT THEN  1-
  DUP 2 U< IF S" misc/menu1.wav" CLICKS  2* 1- LINE-NOW @ + 6 + 6 U/MOD DROP LINE-NOW ! EXIT THEN
  DUP 4 U< IF 2* 5 - OTHER-ONE EXIT THEN  5 > IF CHOSEN THEN ;
: .CHOICE  ( a u n -- ) \ the chosen one is bright
  DUP LINE-NOW @ = IF -1 ELSE FF909090 THEN INK !  1C * 3C + >R 20 ROT ROT R> ROT ROT WRITE ;
: .MENU    ( -- )
  B0000000 TINGE  FLAT  10 LETTER-SIZE !  -20 20 PLAQUE# DRAW-PIC
  S" Go on" 0 .CHOICE  S" New game" 1 .CHOICE
  S" Skill:" 2 .CHOICE 90 74 SKILL> WRITE
  S" Level:" 3 .CHOICE 90 90 LEVEL> WRITE  F8 90 S" >" WRITE
  S" Fly in" 4 .CHOICE 90 AC LEVEL> WRITE  F8 AC S" >" WRITE
  S" Quit" 5 .CHOICE  8 LETTER-SIZE ! ;
: .MARKS   ( -- ) \ where the thumbs go
  60FFFFFF INK !  152 8 S" menu" WRITE  152 78 S" fire" WRITE  152 C8 S" jump" WRITE ;

\ --- the loop ---
: EVERYTHING ( -- ) \ for THINGS
  DRAW-ALL  FLIGHT? @ 0= IF HUD MENU? @ OVER? @ OR 0= IF .MARKS THEN THEN  MENU? @ IF .MENU THEN ;
: THINK    MENU? @ IF MENU-STEP ELSE FLIGHT? @ IF WORLD-STEP ELSE GAME-STEP THEN THEN ;
: PICTURE  FLIGHT? @ IF RENDER ELSE SEE THEN ;
: ROUNDS   \ PET tells the watchdog, if it runs, that all is well
  BEGIN CHARS TOUCH SECONDS!  ['] THINK THINKING TIMED
    ['] PICTURE DRAWING TIMED  ['] SHOW-IT SHOWING TIMED  ['] SOUNDS SOUNDING TIMED  1 FRAMES +!  PET LEAVING @ UNTIL ;
: GO-ON    ( -- ) \ until Quit or Ctrl-C
  0 LEAVING !  TAPS @ >R 0 TAPS !  ['] EVERYTHING THINGS !  TICKS DUP THEN-WAS ! SINCE-WHEN ! 0 FRAMES !
  ['] ROUNDS ['] OWN CATCH  R> TAPS !  THROW ;
: FLY      ( a u -- ) LIFT-OFF 1 FLIGHT? ! GO-ON ;       \ S" e1m3" FLY
: PLAY
  GPU-OPEN 0= IF ." The GPU does not start" CR EXIT THEN
  LOAD-PICS  SPEAKER  TICKS  S" start" NEW-GAME  TICKS SWAP - HZ 3E8 / U/MOD NIP
  DECIMAL ." Level loaded in " . ." ms" CR HEX  1 MENU? !  1 LINE-NOW !
  WERE 18 FF FILL  GO-ON ;                \ a finger that is still down from before does not count
