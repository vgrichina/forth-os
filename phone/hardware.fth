\ hardware.fth: the parts of the phone, what we know of them, and buttons to try them. Each
\ button loads its driver, runs its command and forgets both. An error only turns its line red.
\ From the prompt: 4 WANTED ! presses the first button of line 2; the lines count from 0.
HEX
\ name | what we know | button | driver | command | button | driver | command
200 CONSTANT PART-SIZE
CREATE PARTS PART-SIZE B * ALLOT   VARIABLE PART#
: PART   ( -- ) \ the rest of the line
  A PARSE 1FC MIN  PART# @ PART-SIZE * PARTS + 2DUP !  4 + SWAP MOVE  1 PART# +! ;
PART display light|works|-|/sys/light.fth|0 BRIGHTER|+|/sys/light.fth|1 BRIGHTER
PART volume|works|-|/sys/louder.fth|-4 LOUDER|+|/sys/louder.fth|4 LOUDER
PART battery, heat|battery works, heat not tried|BATTERY|/sys/light.fth|.BATTERY|HEAT|/sys/heat.fth|: T HOTTEST DUP COLD = IF S" no reading" ERROR THEN DECIMAL . ." C at the hottest place of the chip" ; T
PART sensors|works; all in sensors.fth|TILT||: T DECIMAL ACCEL ROT . SWAP . . ." /1000 g" ; T|LIGHT||: T DECIMAL LIGHT 1000 / . ." lux, " PRESSURE 100 / . ." hPa" ; T
PART sound, motor|works|TUNE||: T SOUND-ON 0= IF S" no sound" ERROR THEN TUNE SOUND-OFF ; T|BUZZ||C8 BUZZ
PART storage, sleep|storage works, sleep not tried|READ||: T S" system/build.prop" FILE-SIZE DUP 0< IF S" not found" ERROR THEN DECIMAL ." build.prop of Android has " . ." bytes" ; T|NAP|/sys/nap.fth|NAP
PART torch, light|not tried; do not look into it|TORCH|/sys/light.fth|1 TORCH-LEVEL ! 1F4 TORCH|COLOUR|/sys/light.fth|FF0000 1F4 LED FF00 1F4 LED FF 1F4 LED
PART NFC|not tried|CHECK|/sys/nfc.fth|: T ['] NFC-ON CATCH NFC-OFF THROW ." it answers" ; T|LISTEN|/sys/nfc.fth|F NFC
PART Bluetooth|not tried; bt.fth lists devices|CHECK|/bt/bt.fth|: T 2FF7F044 @ IF S" bt.fth uses it" ERROR THEN BT-HELLO BT-OFF 0= IF ." step " BT-STEP @ . S" no answer" ERROR THEN ." it answers: " BT-ROM @ U. BT-SOC @ U. ; T|||
PART camera's chip|not tried, could hang: then restart|CHECK|/sys/camera.fth|EYE-ID?|PATTERN|/sys/camera.fth|RAMP?
PART camera's picture|not tried; after the two above|BARS|/sys/camera.fth|BARS?|LIVE|/sys/camera.fth|CAMERA

: FIELD  ( part n -- a u )
  SWAP PART-SIZE * PARTS + DUP 4 + SWAP @ OVER + >R                   ( n a )
  BEGIN OVER WHILE COUNT 7C = IF SWAP 1- SWAP THEN REPEAT NIP
  DUP BEGIN DUP R@ < IF DUP C@ 7C = 0= ELSE 0 THEN WHILE 1+ REPEAT R> DROP OVER - ;

\ --- what came of it ---
CREATE CAME 40 B * ALLOT   CAME 40 B * ERASE   \ count and text: the start of what it said
CREATE WENT 10 ALLOT       WENT 10 ERASE       \ 0 not yet, 1 well, 2 badly
VARIABLE NOW-AT            \ part
VARIABLE WHICH             \ button, 0 or 1
: CAME-AT ( part -- a ) 40 * CAME + ;
: NOTE-IT ( c -- ) \ each character that it prints; one blank at a time
  20 MAX  NOW-AT @ CAME-AT >R
  DUP 20 = IF R@ DUP C@ + C@ 21 < IF DROP R> DROP EXIT THEN THEN
  R@ C@ 33 < IF R@ C@ 1+ DUP R@ C!  R@ + C! ELSE DROP THEN  R> DROP ;

\ --- the screen ---
: LINE-OF ( part -- line ) 2* 2 + ;
: PADDED  ( a u width -- ) OVER - >R TYPE R> 0 MAX SPACES ;
: BUTTON  ( a u col line -- ) \ B wide, two lines high
  2DUP 1+ AT  1 ATTR !  B FOR DF PUT NEXT
  AT  1F ATTR !  B OVER - DUP 1 RSHIFT SPACES >R TYPE R> 1+ 1 RSHIFT SPACES ;
: SHOW-BUTTON ( part which -- )
  2DUP 3 * 2 + FIELD DUP 0= IF 2DROP 2DROP EXIT THEN
  2SWAP C * 38 + SWAP LINE-OF BUTTON ;
: SHOW-STATE ( part -- )
  DUP WENT + C@ DUP 1 = IF 2DROP A ATTR ! S" it works" ELSE
    2 = IF DROP C ATTR ! S" failed" ELSE 7 ATTR ! 1 FIELD THEN THEN 23 PADDED ;
: SHOW-PART ( part -- )
  2 OVER LINE-OF AT  F ATTR !  DUP 0 FIELD 12 PADDED  DUP SHOW-STATE
  2 OVER LINE-OF 1+ AT  B ATTR !  DUP CAME-AT COUNT 34 PADDED
  DUP 0 SHOW-BUTTON 1 SHOW-BUTTON ;
: SHOW-ALL ( -- )
  PAGE  0 0 AT  70 ATTR !  ."   HARDWARE   nothing starts unless you press it" 1F SPACES
  S" LEAVE" 44 0 BUTTON  PART# @ FOR PART# @ R@ - SHOW-PART NEXT ;

\ --- a button ---
\ The driver sees only words older than the disk, as reside.fth says, and lives at 2C00000
: CHORE  ( -- )
  S" DISK-AT" FIND @ LATEST !  -1 SEEN !  2C00000 DUP DP !  100000 ERASE  NATIVE-ON
  NOW-AT @ WHICH @ 3 * 3 + FIELD DUP IF INCLUDED ELSE 2DROP THEN  -1 SEEN !  HEX
  NOW-AT @ WHICH @ 3 * 4 + FIELD EVALUATE ;
: PRESS  ( button -- )
  2 U/MOD NOW-AT ! WHICH !  NOW-AT @ PART# @ < 0= IF EXIT THEN
  NOW-AT @ WHICH @ 3 * 2 + FIELD NIP 0= IF EXIT THEN
  0 NOW-AT @ CAME-AT C!  2 18 AT E ATTR ! ." working ... " 7 ATTR !
  LATEST @ >R DP @ >R  ['] NOTE-IT TAP !  ['] CHORE CATCH  0 TAP !
  NATIVE-OFF  R> DP ! R> LATEST !  -1 SEEN !  HEX  0 ECHO !
  IF 2 ELSE 1 THEN NOW-AT @ WENT + C!
  SHOW-ALL  BEGIN INKEY 0= UNTIL ;        \ what was touched meanwhile does not count
VARIABLE WANTED
: TOUCHED ( cell -- leave? )
  50 U/MOD  DUP 2 < IF DROP 43 > EXIT THEN                  ( col line )
  OVER 38 < IF 2DROP 0 EXIT THEN
  2 - 2 / 2*  SWAP 43 > IF 1+ THEN  WANTED !  0 ;
: HARDWARE ( -- )
  0 ECHO !  -1 WANTED !  SHOW-ALL
  BEGIN WANTED @ DUP 0< IF DROP ELSE -1 WANTED ! PRESS THEN
    INKEY DUP BB = IF DROP TAP-CELL @ TOUCHED ELSE 1B = THEN
  UNTIL 7 ATTR ! PAGE ;
HARDWARE
DECIMAL
