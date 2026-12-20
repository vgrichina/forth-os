\ models.fth: fetches models by name into the store of forth/store.fth. For programs of the commander, after reside.fth:
\ the network lives in house 0, with web/http.fth.
\   CATALOG          what /sys/models.txt knows, and what of it is here
\   GET-MODEL name   fetches it. After a break the same again goes on where it was, as long as the phone stays on
\   FROM http://192.168.0.2:8000/    from there instead of their addresses; tools/models.js serves them on the Mac. FROM - ends it
\ It does not matter who sends a file: it gets its name only if it has the SHA-256 that stands in models.txt.
HEX
: NET:     ( .. word u -- .. ) 0 HOUSE-CALL ;

\ --- the list: 8 words a line, # begins a remark ---
CREATE FIELDS 40 ALLOT                             \ where they are, how long
: FIELD    ( i -- a u ) 8 * FIELDS + DUP @ SWAP 4 + @ ;
: FIELDS?  ( a u -- f ) \ splits a line
  OVER + SWAP 8 FOR
    BEGIN 2DUP > IF DUP C@ 21 < ELSE 0 THEN WHILE 1+ REPEAT  DUP 8 R@ - 8 * FIELDS + !
    DUP BEGIN ROT ROT 2DUP > IF DUP C@ 20 > ELSE 0 THEN WHILE 1+ ROT REPEAT    ( start end a )
    ROT OVER SWAP - 8 R@ - 8 * FIELDS + 4 + ! NEXT 2DROP
  7 FIELD NIP 0= 0=  0 FIELD DROP C@ 23 = 0= AND ;
: ONE-LINE ( end a -- end a' a u ) DUP >R BEGIN 2DUP > IF DUP C@ A = 0= ELSE 0 THEN WHILE 1+ REPEAT  DUP R@ - >R 1+ R> R> SWAP ;
VARIABLE ON-ROW
: ROWS     ( xt -- ) \ with FIELD for each
  ON-ROW !  S" /sys/models.txt" RESOLVE FETCH OVER + SWAP
  BEGIN 2DUP > WHILE ONE-LINE FIELDS? IF ON-ROW @ EXECUTE THEN REPEAT 2DROP ;
: DIGITS   ( a u -- n ) 0 ROT ROT FOR COUNT 30 - ROT A * + SWAP NEXT DROP ;
: PADDED   ( a u width -- ) OVER - >R TYPE R> SPACES ;
: .MB      ( n -- ) 186A0 / A U/MOD 4 U.R ." ." U. ." MB " ;
: .ROW     ( -- )
  0 FIELD 10 PADDED SPACE  4 FIELD DIGITS .MB  2 FIELD 9 PADDED  3 FIELD 6 PADDED  6 FIELD B PADDED
  0 FIELD 5 FIELD KEPT? IF ." is here" THEN CR ;
: CATALOG  ( -- ) BASE @ DECIMAL ['] .ROW ROWS BASE ! ;

\ --- one request ---
CREATE URL 400 ALLOT   VARIABLE URL#
: URL+     ( a u -- ) URL# @ OVER + 400 > IF S" the address is too long" ERROR THEN  URL URL# @ + SWAP DUP URL# +! MOVE ;
: URL-N    ( n -- ) A U/MOD ?DUP IF RECURSE THEN 30 + URL URL# @ + C! 1 URL# +! ;
CREATE NEARBY 80 ALLOT   VARIABLE NEARBY#   0 NEARBY# !
: FROM!    ( a u -- ) DUP 2 < IF 2DROP 0 NEARBY# ! EXIT THEN 80 MIN DUP NEARBY# ! NEARBY SWAP MOVE ;
: FROM     ( "address" -- ) PARSE-NAME FROM! ;
VARIABLE FIRST   VARIABLE SINCE   VARIABLE SINCE-GOT   VARIABLE SAID
: .HOW     ( -- ) \ how far, how fast, how long still; twice a second
  TICKS SAID @ - HZ 1 RSHIFT U< IF EXIT THEN  TICKS SAID !
  BASE @ DECIMAL  D EMIT ." "  NEW-HAS .MB ." of" NEW-SIZE .MB
  NEW-HAS SINCE-GOT @ -  TICKS SINCE @ - HZ / ?DUP IF / DUP 400 / 6 U.R ."  KB/s " ?DUP IF NEW-SIZE NEW-HAS - SWAP / 5 U.R ."  s left " THEN
    TICKS SINCE @ - HZ 1E * U< 0= IF TICKS SINCE ! NEW-HAS SINCE-GOT ! THEN ELSE DROP THEN  BASE ! ;
: STARTS-AT ( -- n ) \ bytes 123-
  S" content-range" S" HTTP-FIELD" NET: 6 - 0 MAX SWAP 6 + SWAP 0 ROT ROT FOR COUNT 30 - DUP A U< 0= IF 2DROP R> DROP EXIT THEN ROT A * + SWAP NEXT DROP ;
: BEGINS   ( -- ) \ the first piece of an answer: does it fit to what we have?
  0 FIRST !  S" HTTP-CODE" NET: @
  DUP CE = IF DROP STARTS-AT NEW-HAS = IF EXIT THEN S" it sends another part than we asked for" ELSE
  C8 = IF NEW-OVER EXIT THEN S" the server does not have it" THEN S" COMPLAIN" NET: ;
: ARRIVES  ( a u -- ) FIRST @ IF BEGINS THEN NEW-ADD .HOW ;
: ASK-ONCE ( -- )
  S" GET" URL URL# @ S" HTTP[" NET:
  URL# @ >R S" bytes=" URL+ NEW-HAS URL-N S" -" URL+  URL R@ + URL# @ R@ - S" range" S" +HEAD" NET:  R> URL# !
  1 FIRST !  ['] ARRIVES S" GET-ON" NET: 0= IF CR S" WHY" NET: TYPE CR THEN ;

\ --- until all is here ---
VARIABLE TRIES                     \ how many more without any progress
: WAIT-A-BIT ( -- ) TICKS BEGIN S" WLAN-DO" NET: TICKS OVER - HZ U< 0= UNTIL DROP  S" ONLINE?" NET: DROP ;
: ALL-OF-IT ( -- )
  TICKS DUP SINCE ! HZ - SAID !  NEW-HAS SINCE-GOT !  5 TRIES !
  BEGIN NEW-HAS NEW-SIZE < WHILE
    NEW-HAS >R ASK-ONCE  NEW-HAS R> > IF 5 ELSE TRIES @ 1- THEN TRIES !
    NEW-HAS NEW-SIZE < IF
      TRIES @ 0= IF S" I give up. What is here stays: the same again goes on" ERROR THEN  ." Once more." CR WAIT-A-BIT THEN
  REPEAT  HZ NEGATE SAID +! .HOW CR ;
VARIABLE WANT-IT   VARIABLE WANT-IT#
: THIS-ROW? ( -- ) WANT-IT# @ 0 FIELD ROT OVER = IF WANT-IT @ SWAP SAME? IF FIELDS HERE 40 MOVE THEN ELSE 2DROP THEN ;
: YES?     ( -- f ) ." y or n? " S" NET-KEY" NET: DUP EMIT CR 20 OR 79 = ;
: GET-ONE  ( name u -- )
  WANT-IT# ! WANT-IT !  0 HERE !  ['] THIS-ROW? ROWS  HERE @ 0= IF WANT-IT @ WANT-IT# @ ERROR THEN  HERE FIELDS 40 MOVE
  0 FIELD 5 FIELD KEPT? IF ." It is here already." CR EXIT THEN
  .ROW  4 FIELD DIGITS DUP 1312D00 > TALKING @ 0= AND IF YES? 0= IF DROP EXIT THEN THEN
  >R 0 FIELD R> 5 FIELD NEW-MODEL  1 FIELD 2 FIELD 3 FIELD NEW-ABOUT
  0 URL# !  NEARBY# @ IF NEARBY NEARBY# @ URL+ 0 FIELD URL+ ELSE
    7 FIELD DUP 1 = IF S" only from a computer nearby: FROM http://.../" ERROR THEN URL+ THEN
  NEW-HAS ?DUP IF ." There are" .MB ." already." CR THEN
  ALL-OF-IT  ." Checking. " NEW-DONE ." It is right, and ready." CR ;
: GET-MODEL ( "name" -- ) PARSE-NAME GET-ONE ;
