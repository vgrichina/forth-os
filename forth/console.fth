\ console.fth: PC drivers (VGA text, PS/2, COM1, PIT), text I/O and REPL.

\ --- output: screen, mirrored to serial while ECHO is set ---
B8000 PHYS CONSTANT VGA
VARIABLE POS                \ 0..7CF, 7D0 = scroll before the next character
VARIABLE ATTR  7 ATTR !
VARIABLE ECHO  1 ECHO !
VARIABLE TAP                \ word ( c -- ) given a copy of all output, or 0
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

\ --- Ctrl-C ---
VARIABLE HOLD               \ nonzero while a break must wait, as in disk writes
VARIABLE LATE               \ one is waiting
: FAIL    CR 0 STATE ! 0 HOLD ! -1 THROW ;
110800 CONSTANT EVENTS      \ ring of 100 cells: input nobody has asked for yet
VARIABLE IN>   VARIABLE OUT>
VARIABLE STALE              \ ticks since the program last asked for input
VARIABLE CTL                \ Ctrl is down, as of the last event read
: BREAK
  IN> @ OUT> !  0 SHIFT ! 0 CTRL !
  HANDLER @ IF HOLD @ IF 1 LATE ! ELSE 0 LATE ! ." ^C" FAIL THEN THEN ;
: RELEASE HOLD @ 1- 0 MAX DUP HOLD ! 0= LATE @ AND IF BREAK THEN ;
: SAFELY  ( xt -- ) 1 HOLD +! CATCH RELEASE THROW ;  \ run it unbroken
\ An event is a scancode, or 100 + a character from COM1
: DEVICE  ( -- event | 0 )
  3FD PC@ 1 AND IF 3F8 PC@ 100 + ELSE 64 PC@ 1 AND IF 60 PC@ ELSE 0 THEN THEN ;
: WATCH   ( event -- event | 0 )
  DUP 100 < IF DUP 7F AND 1D = IF DUP 80 < CTL ! THEN THEN
  DUP 103 = OVER 2E = CTL @ AND OR IF DROP 0 BREAK THEN ;
: SLOT    ( n -- a ) FF AND 2* 2* EVENTS + ;
: EVENT   ( -- event | 0 )
  0 STALE !
  OUT> @ IN> @ = IF DEVICE WATCH ELSE OUT> @ SLOT @ 1 OUT> +! THEN ;
: TICK    \ runs 18 times a second, between any two words of any program
  1 STALE +!  STALE @ 3 > IF
    BEGIN IN> @ OUT> @ - 100 < IF DEVICE ELSE 0 THEN ?DUP WHILE
      WATCH ?DUP IF IN> @ SLOT ! 1 IN> +! THEN
    REPEAT
  THEN ;

: INKEY   ( -- c | 0 )
  EVENT DUP 100 AND IF FF AND ELSE DUP IF SCAN THEN THEN ;
: CRTC    ( n reg -- ) 3D4 PC! 3D5 PC! ;
: CURSOR  ?SCROLL POS @ DUP F CRTC 8 RSHIFT E CRTC ;
VARIABLE UNGET
: KEY     ( -- c )
  CURSOR UNGET @ 0 UNGET ! BEGIN ?DUP 0= WHILE INKEY REPEAT ;
: PIT     ( -- n ) 0 43 PC! 40 PC@ 40 PC@ 8 LSHIFT OR ;  \ 1.19 MHz, falling
: MS      ( n -- ) FOR PIT BEGIN DUP PIT - FFFF AND 4A9 > UNTIL DROP NEXT ;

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
: BYE     2000 604 PW! BEGIN AGAIN ;   \ QEMU ACPI power off

\ Interpret the rest of the boot text; on error drop into the REPL
: BOOT    PAGE ['] INTERPRET CATCH DROP DECIMAL QUIT ;
BOOT
