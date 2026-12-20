\ remote.fth: Forth over USB whatever runs. A line typed there is evaluated while the program
\ waits for input, and the answer goes back over USB only. So a game can be changed while it is
\ played: look at and set its variables, and swap its words with REPLACE.
\   TYPE-IN text   types the text and Enter at the program instead
\   0 CONSOLE !    all that is typed goes to the program; Ctrl-\ ends that
\ What is left on the stack is dropped after each line.
HEX
\ From now on old does what new does, also where it is compiled already; except in machine code
\ into which the stitcher has copied a short old. new must live as long as old
: REPLACE  ( new old -- )
  DUP @ 5 = IF
    OVER @ 5 = 0= IF S" NOT NATIVE" ERROR THEN
    SWAP OVER - 2 RSHIFT 3FFFFFF AND 14000000 OR  OVER 4 + !  DUP 4 + SWAP 8 + SYNC
  ELSE SWAP OVER !  0 SWAP 4 + ! THEN ;
VARIABLE CONSOLE
VARIABLE TALKING                   \ output goes to USB only
VARIABLE RADIX  A RADIX !          \ base and state between the lines
VARIABLE UNDONE
CREATE TYPED-IN 400 ALLOT             \ a line may start a program that takes lines: 4 deep
VARIABLE TYPED#   VARIABLE NESTED
: TYPED-AT ( -- a ) NESTED @ 100 * TYPED-IN + ;
\ A definition over several lines needs what BEGIN, IF and FOR left on the stack in the line before
CREATE OPEN-ENDS 20 4 * ALLOT   VARIABLE OPEN-ENDS#
: DO-LINE   ( -- )
  0 0 0 0 0 0 0 0  BASE @ >R  STATE @ >R  TALKING @ >R  SP@ >R
  UNDONE @ IF OPEN-ENDS# @ FOR OPEN-ENDS# @ R@ - 4 * OPEN-ENDS + @ NEXT THEN
  1 TALKING !  RADIX @ BASE !  UNDONE @ STATE !  NATIVE-ON  CR
  TYPED-AT TYPED# @  0 TYPED# !  1 NESTED +!
  ['] EVALUATE CATCH 0= IF STATE @ IF ."  .." ELSE ."  ok" THEN CR THEN
  -1 NESTED +!  NATIVE-OFF  STATE @ UNDONE !  BASE @ RADIX !
  STATE @ IF R@ SP@ - 4 / 1- 0 MAX 20 MIN DUP OPEN-ENDS# ! FOR R@ 1- 4 * OPEN-ENDS + ! NEXT THEN
  R> SP!  R> TALKING !  R> STATE !  R> BASE !  2DROP 2DROP 2DROP 2DROP ;
: TO-FORTH ( event -- event | 0 ) \ a character from USB
  DUP 200 AND IF FF AND 100 OR EXIT THEN          \ by TYPE-IN
  CONSOLE @ 0= IF DUP 11C = IF DROP 1 CONSOLE ! 0 THEN EXIT THEN
  FF AND  NESTED @ 3 > IF DROP 0 EXIT THEN
  DUP D = OVER A = OR IF DROP DO-LINE 0 EXIT THEN
  DUP 8 = OVER 7F = OR IF
    DROP TYPED# @ IF -1 TYPED# +!  8 SERIAL 20 SERIAL 8 SERIAL THEN 0 EXIT THEN
  DUP 20 7F WITHIN TYPED# @ FF < AND IF
    DUP SERIAL  TYPED-AT TYPED# @ + C!  1 TYPED# +!  0 EXIT THEN
  DROP 0 ;
: TYPE-IN     ( -- ) \ the rest of the line
  SRC @ >IN @ +  SRC# @ >IN @ - 0 MAX  SRC# @ >IN !
  FOR COUNT 300 OR IN> @ FF AND 4 * EVENTS + !  1 IN> +! NEXT DROP
  30D IN> @ FF AND 4 * EVENTS + !  1 IN> +! ;
\ as in console.fth
: RAW-EVENT ( -- event | 0 )
  1 ASKING !  0 STALE !
  OUT> @ IN> @ = IF DEVICE 0 ASKING ! WATCH
  ELSE OUT> @ FF AND 4 * EVENTS + @  1 OUT> +!  0 ASKING ! THEN ;
: EVENT2   ( -- event | 0 )
  BEGIN RAW-EVENT DUP 100 AND WHILE TO-FORTH ?DUP IF EXIT THEN REPEAT ;
: EMIT2    ( c -- )
  TALKING @ IF SERIAL EXIT THEN
  TAP @ ?DUP IF OVER SWAP EXECUTE THEN  ECHO @ IF DUP SERIAL THEN SCREEN ;
' EVENT2 ' EVENT REPLACE   ' EMIT2 ' EMIT REPLACE
