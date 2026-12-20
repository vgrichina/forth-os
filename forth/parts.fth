\ parts.fth: the rest of the boot text loads in parts, see SAFE-MODE.md. USB and the keyboard are on before.
\ A line  \ PART name  begins one; what follows on that line is run. If a part fails, its words go, .PARTS
\ says why, and the next one loads. One that needs a missing part fails too, at the first word it lacks.
\ Ctrl-C ends a part that loops.
HEX
\ 0 name, 4 its length, 8: 0 loading, 1 good, 2 failed; C length and 10 start of what it said
CREATE PART-LIST  C 60 * ALLOT   PART-LIST C 60 * ERASE
VARIABLE PART#   VARIABLE BAD#
VARIABLE TEXT-END
: PART-AT  ( i -- a ) 60 * PART-LIST + ;
: THIS     ( -- a ) PART# @ 1- PART-AT ;
: MARK?    ( a -- f ) DUP C@ 5C = IF DUP S" \ PART " SAME?  SWAP 1- C@ A = AND ELSE DROP 0 THEN ;
: MARK     ( a -- a ) \ the next one, or the end
  BEGIN DUP TEXT-END @ < WHILE DUP MARK? IF EXIT THEN 1+ REPEAT ;

\ --- where an error is: the boot files are in C:\rom, as entries of a directory ---
VARIABLE PLACE
: FILE-AT  ( entry -- a ) DUP 14 + W@ 10 LSHIFT SWAP 1A + W@ OR 7FFFFFFF AND ;
: OFFSET   ( entry -- n -1 | 0 ) \ of PLACE in this file
  DUP FILE-AT PLACE @ SWAP -  SWAP 1C + @ OVER SWAP U< DUP 0= IF NIP THEN ;
: .FILE    ( entry -- ) 8 FOR COUNT DUP 20 = IF DROP ELSE EMIT THEN NEXT DROP ;
: .WHERE   ( -- )
  SRC @ >IN @ + 2 - PLACE !  ROM 40 +
  BEGIN DUP C@ WHILE
    DUP OFFSET IF SPACE OVER .FILE ."  line "
      1 SWAP PLACE @ OVER - SWAP FOR COUNT A = IF SWAP 1+ SWAP THEN NEXT DROP
      BASE @ SWAP DECIMAL . BASE !  DROP EXIT THEN
    20 + REPEAT DROP
  1 SRC @ >IN @ FOR COUNT A = IF SWAP 1+ SWAP THEN NEXT DROP ."  line " . ;
' .WHERE ' .LINE REPLACE

\ --- loading ---
: OVERHEAR ( c -- ) \ a blank for control characters
  20 MAX  THIS C + DUP @ DUP 4F < IF 2DUP 1+ SWAP ! + 4 + C! ELSE 2DROP DROP THEN ;
VARIABLE PART-TEXT   VARIABLE PART-END   VARIABLE FLOOR
: RUN-PART ( -- ) PART-TEXT @ PART-END @ OVER - EVALUATE  STATE @ IF S" a definition has no end" ERROR THEN ;
: UNDO     ( dp latest taps looking -- ) LOOKING ! TAPS !  LATEST !  DP !  -1 SEEN !  0 STATE !  0 HOLD ! ;
: LOAD-PART ( a -- a ) \ from a mark to the next
  PET  1 PART# +!  DUP 1+ MARK PART-END !
  7 + DUP THIS !  0 BEGIN 2DUP + C@ 20 > WHILE 1+ REPEAT DUP THIS 4 + !  + PART-TEXT !
  THIS DUP @ SWAP 4 + @ TYPE SPACE  FRAME           \ to be read if it hangs
  DP @ LATEST @ TAPS @ LOOKING @  SP@ FLOOR !
  0 THIS C + !  HEX  ['] OVERHEAR TAP !  ['] RUN-PART CATCH  0 TAP !  NATIVE-OFF
  IF UNDO  2 1 BAD# +! ELSE FLOOR @ SP! 2DROP 2DROP 1 THEN  THIS 8 + !
  HEX POLL PART-END @ ;
: .PARTS   ( -- ) \ what there is
  PART# @ FOR PART# @ R@ - PART-AT
    DUP @ OVER 4 + @ DUP >R TYPE C R> - SPACES
    DUP 8 + @ 2 = IF C ATTR ! ." FAILED " DUP 10 + OVER C + @ TYPE 7 ATTR ! ELSE ." ok" THEN DROP CR NEXT ;
: START-UP ( -- ) \ the rest of the text, then START, which show.fth has
  SRC @ SRC# @ + TEXT-END !
  SRC @ >IN @ + MARK BEGIN DUP TEXT-END @ < WHILE LOAD-PART REPEAT DROP CR
  BAD# @ IF CR .PARTS CR ." Not all has started. Touch or a key goes on, as do 8 seconds." CR FRAME
    TICKS BEGIN INKEY FINGERS C@ 3 AND OR OVER TICKS SWAP - HZ 8 * U< 0= OR UNTIL DROP THEN
  S" START" FIND ?DUP IF 4 + @ EXECUTE THEN  DECIMAL QUIT ;
0 VP !
CLOCKS PLUG  KEYS-ON
START-UP
