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
    SWAP OVER - 2 RSHIFT 3FFFFFF AND 14000000 OR  OVER 4 + CORE!  DUP 4 + SWAP 8 + SYNC
  ELSE SWAP OVER CORE!  0 SWAP 4 + CORE! THEN ;
VARIABLE CONSOLE
VARIABLE TALKING                   \ output goes to USB only
VARIABLE RADIX  A RADIX !          \ base and state between the lines
VARIABLE UNDONE
CREATE TYPED-IN 400 ALLOT             \ a line may start a program that takes lines: 4 deep
VARIABLE TYPED#   VARIABLE NESTED
: TYPED-AT ( -- a ) NESTED @ 100 * TYPED-IN + ;
\ A definition over several lines needs what BEGIN, IF and FOR left on the stack in the line before
CREATE OPEN-ENDS 20 4 * ALLOT   VARIABLE OPEN-ENDS#
\ A line or a file that did not arrive whole: nothing of it runs, nor what follows, up to a pause
: USB-BYTE  ( ticks -- c | -1 ) \ straight from the USB buffer, if one comes in that time
  TICKS SWAP BEGIN POLL 1 STAY ! TAKEN @ GOT @ < 0= WHILE
    2DUP TICKS ROT - U< IF 2DROP -1 EXIT THEN REPEAT  2DROP  2 BUF TAKEN @ + C@  1 TAKEN +! ;
: USB-IGNORE ( -- ) BEGIN HZ 1 RSHIFT USB-BYTE 0< UNTIL  0 ASKING !  S" BAD, ignored" ERROR ;
: USB-TAKE  ( a n sum -- ) \ n bytes to a; # says that the next 64 may come
  >R 1 ASKING !  23 EMIT  0 SWAP FOR                             ( a sum )
    HZ 2* USB-BYTE DUP 0< IF USB-IGNORE THEN
    SWAP DUP 5 LSHIFT + OVER +  >R OVER C! 1+ R>  R@ 1- 3F AND 0= IF PET! 23 EMIT THEN   \ PET!: a large file takes longer than 8 s
  NEXT NIP  0 ASKING !  R> = 0= IF USB-IGNORE THEN ;
\ From tools/port.js: character 1, the text, a blank, \ and a blank, and 4 letters A..P for the sum of the text
: WHOLE-LINE ( a u -- )
  DUP IF OVER C@ 1 = IF  8 - 0 MAX SWAP 1+ SWAP
    2DUP 0 SWAP FOR DUP 5 LSHIFT + OVER C@ + SWAP 1+ SWAP NEXT FFFF AND SWAP    ( a u sum end )
    3 +  0 SWAP 4 FOR COUNT 41 - ROT 4 LSHIFT + SWAP NEXT DROP
    = 0= IF USB-IGNORE THEN THEN THEN  EVALUATE ;
: DO-LINE   ( -- )
  0 0 0 0 0 0 0 0  BASE @ >R  STATE @ >R  TALKING @ >R  SP@ >R
  UNDONE @ IF OPEN-ENDS# @ FOR OPEN-ENDS# @ R@ - 4 * OPEN-ENDS + @ NEXT THEN
  1 TALKING !  RADIX @ BASE !  UNDONE @ STATE !  NATIVE-ON  CR
  TYPED-AT TYPED# @  0 TYPED# !  1 NESTED +!
  ['] WHOLE-LINE CATCH 0= IF STATE @ IF ."  .." ELSE ."  ok" THEN CR THEN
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
  DUP 1 = IF TYPED-AT C! 1 TYPED# ! 0 EXIT THEN                  \ a new line, see WHOLE-LINE
  DUP 20 7F WITHIN TYPED# @ FF < AND IF
    DUP SERIAL  TYPED-AT TYPED# @ + C!  1 TYPED# +!  0 EXIT THEN
  DROP 0 ;
: TYPE-IN     ( -- ) \ the rest of the line, after the blank behind TYPE-IN
  ADV SRC @ >IN @ +  SRC# @ >IN @ - 0 MAX  SRC# @ >IN !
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
