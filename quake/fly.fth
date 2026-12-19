\ fly.fth: FLY shows a level without playing it. The eye flies by itself, from thing to thing
\ that it can see, rather to where it has not been; a finger on the right turns it.
HEX
100 4 * TABLE BEEN                       \ for each entity: how often
VARIABLE GOAL   VECTOR HEADED   VECTOR AWAY \ the entity, the place above it, the way there
: HALVE    ( a -- ) DUP @ F# 0.5 F* SWAP ! ;
: MIDWAY   ( a b to -- ) DUP >R V+  R@ HALVE R@ 4 + HALVE R> 8 + HALVE ;
: AIM-AT   ( ent -- ) \ doors and triggers have only a box
  DUP .ORIGIN VLENGTH F0= IF DUP .ABSMIN SWAP .ABSMAX HEADED MIDWAY ELSE .ORIGIN HEADED V>V F# 24 HEADED 8 + +F! THEN
  HEADED EYE AWAY V- ;
: TIMES-BEEN ( ent -- a ) /ENT U/MOD NIP FF AND 4 * BEEN + ;
: COST     ( ent -- f ) \ how far, and more for each time there
  DUP AIM-AT TIMES-BEEN @ S>F F# 1000 F* AWAY VLENGTH F+ ;
: CLEAR-WAY? ( -- f ) EYE HEADED 1 PLAYER RAY-TO  MET R.PART @ 1.0 F=  MET R.START @ 0= AND ;
: A-PLACE? ( ent -- f ) \ in the air, and another one
  DUP PLAYER = OVER GOAL @ = OR IF DROP 0 EXIT THEN  AIM-AT HEADED CONTENTS -1 = ;
VARIABLE CHEAPEST
: CHOOSE   ( -- ) \ the next GOAL, or 0
  F# 1000000 CHEAPEST !  0 0 BEGIN NEXT-ENT DUP WHILE      ( best ent )
    DUP A-PLACE? IF DUP COST CHEAPEST @ F< IF CLEAR-WAY? IF DUP COST CHEAPEST ! NIP DUP THEN THEN THEN
  REPEAT DROP GOAL ! ;
: TURN-BY  ( from to -- f ) \ the short way round, at most 90 degrees a second
  SWAP F- BEGIN F# 180 OVER F< WHILE F# -360 F+ REPEAT BEGIN DUP F# -180 F< WHILE F# 360 F+ REPEAT
  F# 90 STEP-TIME @ F* DUP >R FMIN R> FNEGATE FMAX ;
: PITCH-OF ( vector -- degrees ) DUP 8 + @ FNEGATE SWAP DUP @ DUP F* SWAP 4 + @ DUP F* F+ FSQRT FATAN2 IN-DEGREES
  F# 25 FMIN F# -25 FMAX ;
: FLY-STEP ( -- )
  GOAL @ 0= IF CHOOSE GOAL @ 0= IF EXIT THEN THEN
  GOAL @ .FREE @ IF 0 GOAL ! EXIT THEN  GOAL @ AIM-AT  AWAY VLENGTH DUP F# 40 F< IF DROP 1 GOAL @ TIMES-BEEN +! CHOOSE EXIT THEN
  FINGERS C@ FINGERS 8 + C@ OR 3 AND 0= IF
    ANGLES 4 + @ AWAY YAW-OF TURN-BY ANGLES 4 + +F!   ANGLES @ AWAY PITCH-OF TURN-BY ANGLES +F! THEN
  AWAY STEP-TIME @ F# 160 F* ROT F/ EYE EYE V*+ ;
: WORLD-STEP ( -- ) \ doors, flames and monsters go on; nobody is there to be seen
  STEP-TIME @ FRAME-TIME !  PHYSICS READ-MAIL  FLY-STEP ;
: KEEPS-FLYING    \ until Ctrl-C
  BEGIN CHARS TOUCH SECONDS!  ['] WORLD-STEP THINKING TIMED
    ['] RENDER DRAWING TIMED  ['] SHOW-IT SHOWING TIMED  1 FRAMES +!  PET AGAIN ;
: OPEN-ALL ( -- ) \ doors stay to be seen, but do not stop the eye
  0 BEGIN NEXT-ENT DUP WHILE DUP .CLASSNAME @ S" door" IS? IF 0 OVER .SOLID ! THEN REPEAT DROP ;
: LIFT-OFF ( a u -- ) \ the level, and the eye where the player would be
  NEW-GAME  0 PLAYING !  PLAYER .ORIGIN EYE V>V  F# 22 EYE 8 + +F!
  0 PLAYER .HEALTH !  0 PLAYER .MODELINDEX !  0 PLAYER .SOLID !  PLAYER 0 RELINK  OPEN-ALL
  BEEN 400 0 FILL  0 GOAL !  ['] DRAW-ALL THINGS ! ;
: FLY      ( a u -- ) \ S" e1m1" FLY
  LIFT-OFF  TAPS @ >R 0 TAPS !  TICKS DUP THEN-WAS ! SINCE-WHEN ! 0 FRAMES !
  ['] KEEPS-FLYING ['] OWN CATCH  R> TAPS !  THROW ;
