\ load.fth: loads Doom from the ramdisk: the WAD, then Forth sources, see
\ tools/ramdisk.js: for each its length, a name of 10 letters, the text, up to a 0.
: SOURCES ( -- a | 0 )
  1F7F000 BEGIN DUP @ 44415749 = 0= WHILE     \ IWAD
    1000 + DUP 337F000 U< 0= IF DROP 0 EXIT THEN REPEAT
  DUP 8 + @ OVER 4 + @ 10 * +  F + -10 AND + ;
: SAY-AT  ( a u i -- ) \ grey letters on the panel itself, from cell i on
  SWAP FOR >R COUNT 800 + R@ DRAW R> 1+ NEXT 2DROP ;
\ --- a faster FIND ---
\ Going through 2000 names for each word takes the phone many seconds, so a table
\ finds them by a sum of their letters
4000 CONSTANT #SLOTS                      \ the browser with its scripts has more than 2000 hex names
CREATE NAME-TABLE #SLOTS 4 * ALLOT       \ dictionary entries, or 0
VARIABLE SEEN  -1 SEEN !                 \ LATEST when it was filled
VARIABLE SEEN-LINK                       \ the link of that entry before a possible hide
VARIABLE NO-SLOT                         \ a full table: names that do not fit are not found, rather than a search without end
NATIVE-ON
: NAME     ( entry -- a u ) 9 + DUP 1- C@ 3F AND ;
: HIDDEN?  ( entry -- f ) 8 + C@ 40 AND ;
: NAMED?   ( entry -- f ) NAME DUP TMP# @ = IF TMP @ SWAP SAME? ELSE 2DROP 0 THEN ;
: NAME-SUM ( a u -- n ) 0 SWAP FOR DUP 5 LSHIFT + OVER C@ UPC + SWAP 1+ SWAP NEXT NIP ;
: NAME-SLOT ( a u -- slot ) \ where it is, or an empty one for it
  2DUP TMP# ! TMP !  NAME-SUM
  #SLOTS FOR #SLOTS 1- AND DUP 4 * NAME-TABLE + DUP @ DUP IF NAMED? ELSE 0= THEN
    IF NIP R> DROP EXIT THEN DROP 1+ NEXT  DROP 0 NO-SLOT ! NO-SLOT ;
\ A file can hide its private words by linking its last entry to the
\ previous dictionary head. LATEST stays put, but earlier hits are stale.
: INDEXED? ( entry -- f )
  DUP SEEN @ = IF DUP IF @ SEEN-LINK @ = ELSE DROP -1 THEN ELSE DROP 0 THEN ;
: FILL-IN  ( entry -- ) \ it and those before it, oldest first; all if SEEN is gone
  DUP INDEXED? IF DROP EXIT THEN
  DUP 0= IF DROP NAME-TABLE #SLOTS 4 * ERASE EXIT THEN
  DUP @ RECURSE
  DUP HIDDEN? IF DROP ELSE DUP NAME NAME-SLOT ! THEN ;
VARIABLE 'ORDERED-FIND  0 'ORDERED-FIND !
: ROOT-FIND ( a u head -- entry | 0 )
  DUP HIDDEN? IF @ THEN         \ the word being defined
  DUP INDEXED? IF DROP ELSE DUP FILL-IN DUP IF DUP @ SEEN-LINK ! THEN SEEN ! THEN  NAME-SLOT @ ;
: LOOKUP   ( a u -- entry | 0 )
  'ORDERED-FIND @ ?DUP IF EXECUTE ELSE LATEST @ ROOT-FIND THEN ;
: CELLS-OF ( entry -- a ) NAME + 3 + -4 AND ;   \ which its old callers run
: SWITCH   ( entry -- ) ['] LOOKUP OVER 4 + !  CELLS-OF  ['] LOOKUP OVER !  0 SWAP 4 + ! ;
S" FIND" FIND SWITCH
FAST \  FAST (  FAST UNUMBER  FAST HEADER  FAST ERASE
: ?FAST-INT  PLATFORM E = IF S" forth-os arm64" DROP E SAME? 0= ELSE DROP -1 THEN IF S" FAST INTERPRET" EVALUATE THEN ;  ?FAST-INT
NATIVE-OFF

\ For doom/main.fth, as Doom has its own STRIDE and SHOWN
: ROW-BYTES STRIDE @ ;
: PANEL-ROW ( n -- a ) ROW-BYTES * FB @ + ;
: DOOM
  SOURCES ?DUP 0= IF ." No WAD" CR EXIT THEN
  400000 DP !  NATIVE-ON
  BEGIN DUP @ WHILE
    HEX  DUP 4 + 10 TYPE  DUP >R 14 + R@ @ EVALUATE  R> DUP @ + 17 + -4 AND
    -1 SEEN !                            \ a file may hide words
  REPEAT DROP CR  NATIVE-OFF  S" PLAY" FIND 4 + @ EXECUTE ;
