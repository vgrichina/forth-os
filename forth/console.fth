\ console.fth: text I/O, Ctrl-C, numbers and the REPL. The drivers before it
\ supply SCREEN SERIAL PAGE CURSOR DEVICE MS BYE and PLATFORM.

\ --- output: screen, mirrored to serial while ECHO is set ---
VARIABLE ECHO  1 ECHO !
VARIABLE TAP                \ word ( c -- ) given a copy of all output, or 0
: EMIT    TAP @ ?DUP IF OVER SWAP EXECUTE THEN  ECHO @ IF DUP SERIAL THEN SCREEN ;
: CR      D EMIT A EMIT ;
: SPACE   20 EMIT ;
: SPACES  0 MAX FOR SPACE NEXT ;
: TYPE    ( a u -- ) FOR COUNT EMIT NEXT DROP ;
: ."      22 PARSE STATE @ IF SLIT, COMPILE TYPE ELSE TYPE THEN ; IMMEDIATE

\ --- input: ASCII, or 80 + scancode for other keys (C8 = up, C4 = F10) ---
: ROW,    PARSE-NAME S, ;
CREATE KEYMAP
0 C, 1B C, ROW, 1234567890-= 8 C, 9 C, ROW, qwertyuiop[] D C, 0 C,
ROW, asdfghjkl;'` 0 C, ROW, \zxcvbnm,./ 0 C, 2A C, 0 C, 20 C,
0 C, 1B C, ROW, !@#$%^&*()_+ 8 C, 9 C, ROW, QWERTYUIOP{} D C, 0 C,
ROW, ASDFGHJKL:"~ 0 C, ROW, |ZXCVBNM<>? 0 C, 2A C, 0 C, 20 C,
VARIABLE SHIFT              \ 0 or 3A, the size of one map
VARIABLE CTRL
: SCAN    ( scancode -- c | 0 ) \ the E0 prefix counts as a key release
  DUP 7F AND DUP 2A = SWAP 36 = OR IF 80 AND 0= 3A AND SHIFT ! 0 EXIT THEN
  DUP 7F AND 1D = IF 80 AND 0= CTRL ! 0 EXIT THEN
  DUP 7F > IF DROP 0 EXIT THEN
  DUP 3A < IF SHIFT @ + KEYMAP + C@ CTRL @ IF 1F AND THEN ELSE 80 + THEN ;

\ --- more programs than one, see tasks.fth ---
VARIABLE 'PAUSE             \ whoever waits, or computes for long, says PAUSE: then the others have a turn
VARIABLE 'ALIVE             \ what says to a watchdog that the system makes progress: PAUSE, each file INCLUDEd, each word made
: ALIVE   'ALIVE @ ?DUP IF EXECUTE THEN ;
: PAUSE   ALIVE  'PAUSE @ ?DUP IF EXECUTE THEN ;
VARIABLE TASK#              \ who runs; 0: the main program, whose are the keys
VARIABLE HASTE              \ who runs is to come to an end: nothing is worth waiting for any more

\ --- Ctrl-C ---
VARIABLE HOLD               \ nonzero while a break must wait, as in disk writes
VARIABLE LATE               \ one is waiting
: FAIL    CR 0 STATE ! 0 HOLD ! -1 THROW ;
110800 CONSTANT EVENTS      \ ring of 100 cells: input nobody has asked for yet
VARIABLE IN>   VARIABLE OUT>
VARIABLE STALE              \ ticks since the program last asked for input
VARIABLE ASKING             \ somebody is moving input: another TICK must not
VARIABLE CTL                \ Ctrl is down, as of the last event read
VARIABLE 'TOCK              \ more for each TICK, as watchdog.fth's note before a bite
: BREAK
  IN> @ OUT> !  0 SHIFT ! 0 CTRL !  0 ASKING !
  HANDLER @ IF HOLD @ TASK# @ OR IF 1 LATE ! ELSE 0 LATE ! ." ^C" FAIL THEN THEN ;
: RELEASE HOLD @ 1- 0 MAX DUP HOLD ! 0= LATE @ AND IF BREAK THEN ;
: SAFELY  ( xt -- ) 1 HOLD +! CATCH RELEASE THROW ;  \ run it unbroken
\ An event from DEVICE is a scancode, or 100 + a character from the serial line
: WATCH   ( event -- event | 0 )
  DUP 100 < IF DUP 7F AND 1D = IF DUP 80 < CTL ! THEN THEN
  DUP 103 = OVER 2E = CTL @ AND OR IF DROP 0 BREAK THEN ;
: SLOT    ( n -- a ) FF AND 2* 2* EVENTS + ;
: EVENT   ( -- event | 0 )
  1 ASKING !  0 STALE !
  OUT> @ IN> @ = IF DEVICE 0 ASKING ! WATCH
  ELSE OUT> @ SLOT @ 1 OUT> +! 0 ASKING ! THEN ;
: TICK    \ runs 18 times a second, between any two words of any program
  1 STALE +!  STALE @ 3 > ASKING @ 0= AND IF
    1 ASKING !  BEGIN IN> @ OUT> @ - 100 < IF DEVICE ELSE 0 THEN ?DUP WHILE
      WATCH ?DUP IF IN> @ SLOT ! 1 IN> +! THEN
    REPEAT  0 ASKING !
  THEN
  LATE @ IF TASK# @ IF HOLD @ ASKING @ OR 0= HANDLER @ AND IF     \ Ctrl-C is for the main program
    1 LATE +!  LATE @ A > IF 1 LATE ! ." ^C" FAIL THEN THEN THEN THEN    \ which has had no turn for half a second
  'TOCK @ ?DUP IF EXECUTE THEN ;

: INKEY   ( -- c | 0 )
  EVENT DUP 100 AND IF FF AND ELSE DUP IF SCAN THEN THEN ;
VARIABLE UNGET
VARIABLE FAULTS             \ since the last key, see trap.fth
: KEY     ( -- c )
  CURSOR UNGET @ 0 UNGET ! BEGIN ?DUP 0= WHILE PAUSE INKEY REPEAT 0 FAULTS ! ;

\ --- numbers ---
: .DIGIT  ( n -- ) DUP A < IF 30 ELSE 37 THEN + EMIT ;
: U.R     ( u width -- )
  1- >R BASE @ U/MOD R> OVER IF RECURSE ELSE NIP SPACES THEN .DIGIT ;
: U.      0 U.R SPACE ;
: .       DUP 0< IF 2D EMIT NEGATE THEN U. ;
: .S      SP@ S0 BEGIN 4 - 2DUP > 0= WHILE DUP 4 - @ . REPEAT 2DROP ;
: .ID     ( entry -- ) 8 + COUNT 3F AND TYPE SPACE ;
: WORDS   LATEST @ BEGIN DUP WHILE DUP .ID @ REPEAT DROP ;

\ --- REPL ---
: ACCEPT  ( a max -- n )
  >R 0 BEGIN KEY DUP F = IF THROW THEN DUP D = OVER A = OR 0= WHILE
    DUP 8 = OVER 7F = OR IF
      DROP DUP IF 1- 8 EMIT SPACE 8 EMIT THEN
    ELSE OVER R@ < OVER 20 7F WITHIN AND IF
      DUP EMIT >R 2DUP + R> SWAP C! 1+
    ELSE DROP THEN THEN
  REPEAT DROP NIP R> DROP ;
100 BUFFER TIB
: .LINE   1 SRC @ >IN @ FOR COUNT A = IF SWAP 1+ SWAP THEN NEXT DROP
          ."  line " . ;
: ERROR   ( a u -- ) TYPE ."  ?" SRC @ TIB = 0= IF .LINE THEN FAIL ;
' ERROR 'ERR !
: ?STACK  SP@ S0 SWAP U< IF ." STACK ?" FAIL THEN ;
: LINE    TIB 100 ACCEPT CR TIB SWAP EVALUATE ?STACK
          STATE @ IF ."  .." ELSE ."  ok" THEN CR ;
VARIABLE PANELS             \ what Ctrl-O (F) runs, once the commander is loaded
: QUIT
  R0 RP! BEGIN  1 ECHO ! 0 TAP !
    ['] LINE CATCH ?DUP IF
      F = IF PANELS @ ?DUP IF EXECUTE THEN ELSE S0 SP! THEN
    THEN
  AGAIN ;

\ Interpret the rest of the boot text; on error drop into the REPL
: BOOT    PAGE ['] INTERPRET CATCH DROP DECIMAL QUIT ;
BOOT
