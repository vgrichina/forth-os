\ watchdog.fth: first of the drivers in an image. A hang ends in the bootloader after 8 seconds.
\ Variables and buffers go in the dictionary from here on: the system area is too small.
0 VP !
HEX
: WDOG! ( n register -- ) F9017000 + PHYS ! ;
: GUARD ( -- ) 0 8 WDOG!  30000 10 WDOG!  40000 14 WDOG!  1 4 WDOG!  1 8 WDOG!  1 4 WDOG! ;

\ --- who feeds it ---
\ What shows that the system goes on: PAUSE (each wait, each turn of a script, each BREATH of what takes long), a program that
\ asks for input, each file INCLUDEd, each word made, each millisecond of MS (a wait that ends, as Wi-Fi has for seconds). Not TICK, which polls the buttons and USB also while a program
\ hangs: its PET is none. Before, TICK fed the dog until 256 events waited unread, which a busy program and a few typed
\ lines reach in seconds: then the dog bit 8 s later, in the middle of work. And a true hang without input never bit
' PET! 'ALIVE !
: PET-IF  ( -- ) STALE @ 3 > ASKING @ AND IF EXIT THEN PET! ;      \ asked for input, but not by the program: TICK
' PET-IF ' PET  SWAP OVER CORE!  0 SWAP 4 + CORE!                  \ as REPLACE, which comes later
: WAIT-MS ( n -- ) FOR PET! TICKS BEGIN DUP TICKS SWAP - HZ 0 3E8 UM/MOD NIP U< 0= UNTIL DROP NEXT ;   \ MS: a wait that ends, as Wi-Fi's
' WAIT-MS ' MS  SWAP OVER CORE!  0 SWAP 4 + CORE!

\ --- last words ---
\ The phone restarts with no word on the screen in three ways: the dog bites, after 7 s without a PET; BYE, from the power key or
\ a minute alone; BYE from trap.fth's OOPS, at the 8th fault without a KEY in between (the browser asks for none). Each writes
\ a note into the place that Linux keeps for ramoops, physical 1FF00000, which a reset leaves as it is: not cached, so that
\ it is in the RAM then. The next boot shows it and keeps it in LAST-BITE; .BITE shows it again. Cells: 'BITE', ticks since the
\ last PET, TASK#, STATE, how many places, which way (0 the dog, 1 BYE, 2 faults); the last fault as BAD has it, 20 bytes; then
\ up to 9 places, 24 bytes each: an address and the name of the word it is in (of the browser's house only the address)
CODE MAP-NOW D5033F9F D508871F D5033F9F D5033FDF ;   \ dsb sy; tlbi vmalle1; dsb sy; isb
709 ORIGIN -200000 AND 1FE00000 + 1 BLOCKS  MAP-NOW     \ of the RAM: so in QEMU too
ORIGIN -200000 AND 1FF00000 + PHYS CONSTANT BITE-AT   45544942 CONSTANT 'BITE'
CREATE LAST-BITE 200 ALLOT   0 LAST-BITE !
VARIABLE NOTED   VARIABLE N-AT
: NOTE-NAME  ( a at -- ) \ of the word that a is in
  >R  DUP 4000000 U< IF LATEST @ BEGIN 2DUP U< WHILE @ REPEAT  2DUP - 8000 U< IF NIP 8 + COUNT 3F AND ELSE 2DROP S" ?" THEN
  ELSE DROP S" (house)" THEN     \ ?: far from any word we know, as in a program of the disk
  1C MIN DUP R@ C! R> 1+ SWAP MOVE ;
: NOTE-PLACE ( a -- )
  BITE-AT 10 + @ 9 < IF DUP N-AT @ !  N-AT @ 4 + NOTE-NAME  24 N-AT +!  1 BITE-AT 10 + +! ELSE DROP THEN ;
: NOTE-STACK ( a -- ) \ what of the return stack from a on is a place in code
  18 FOR DUP 140000 U< OVER 3 AND 0= AND IF DUP @ CALL-AT ?DUP IF NOTE-PLACE THEN THEN 4 + NEXT DROP ;
: NOTE-START ( way -- )
  BITE-AT 200 ERASE  BITE-AT 14 + !  TICKS PETTED @ - BITE-AT 4 + !  TASK# @ BITE-AT 8 + !  STATE @ BITE-AT C + !
  BAD BITE-AT 18 + 20 MOVE  BITE-AT 38 + N-AT ! ;
: NOTE-BITE  ( -- ) 0 NOTE-START  RP@ NOTE-STACK  'BITE' BITE-AT ! ;
: NOTE-BYE   ( -- )
  FAULTS @ 7 > IF 2 NOTE-START  BAD C + @ ?DUP IF 4 - NOTE-PLACE THEN  BAD 8 + @ PHYS DUP 0< IF DROP ELSE NOTE-PLACE THEN  BAD 14 + @ PHYS
  ELSE 1 NOTE-START RP@ THEN  NOTE-STACK  'BITE' BITE-AT ! ;
: DOG-TOCK   ( -- ) \ in each TICK
  TICKS PETTED @ - HZ 7 * U< IF 0 NOTED ! EXIT THEN
  NOTED @ IF EXIT THEN  1 NOTED !  ['] NOTE-BITE CATCH DROP ;
: LAST-WORDS ( -- ) ['] NOTE-BYE CATCH DROP ;
: .BITE ( -- )
  LAST-BITE @ 'BITE' = 0= IF ." Nothing noted before the last restart" EXIT THEN  BASE @ >R HEX  LAST-BITE 14 + @
  DUP 0= IF ." The watchdog bit" THEN  DUP 1 = IF ." BYE: the power key, or a minute alone" THEN
  2 = IF ." BYE after 8 faults; the last: " LAST-BITE 18 + @ U. ." at " LAST-BITE 1C + @ U. THEN
  ."  after " LAST-BITE 4 + @ 0 HZ A / UM/MOD NIP DECIMAL U. HEX ." tenths of a second without PET; task " LAST-BITE 8 + @ U.
  LAST-BITE C + @ IF ." compiling" THEN  ." in:"
  LAST-BITE 10 + @ ?DUP IF LAST-BITE 38 + SWAP FOR CR DUP @ U. DUP 4 + COUNT TYPE 24 + NEXT DROP THEN  R> BASE ! ;
: BITTEN ( -- ) \ at boot: the note of the last time, if there is one
  BITE-AT @ 'BITE' = IF BITE-AT LAST-BITE 200 MOVE  0 BITE-AT !  CR .BITE CR THEN ;
BITTEN  TICKS PETTED !  ' DOG-TOCK 'TOCK !  ' LAST-WORDS 'LAST-WORDS !
GUARD
