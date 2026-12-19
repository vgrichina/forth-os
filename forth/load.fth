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
2000 CONSTANT #SLOTS
CREATE NAME-TABLE #SLOTS 4 * ALLOT       \ dictionary entries, or 0
VARIABLE SEEN  -1 SEEN !                 \ LATEST when it was filled
NATIVE-ON
: NAME     ( entry -- a u ) 9 + DUP 1- C@ 3F AND ;
: HIDDEN?  ( entry -- f ) 8 + C@ 40 AND ;
: NAMED?   ( entry -- f ) NAME DUP TMP# @ = IF TMP @ SWAP SAME? ELSE 2DROP 0 THEN ;
: NAME-SUM ( a u -- n ) 0 SWAP FOR DUP 5 LSHIFT + OVER C@ UPC + SWAP 1+ SWAP NEXT NIP ;
: NAME-SLOT ( a u -- slot ) \ where it is, or an empty one for it
  2DUP TMP# ! TMP !  NAME-SUM
  BEGIN #SLOTS 1- AND DUP 4 * NAME-TABLE + DUP @ DUP IF NAMED? ELSE 0= THEN
    IF NIP EXIT THEN DROP 1+ AGAIN ;
: FILL-IN  ( entry -- ) \ it and those before it, oldest first; all if SEEN is gone
  DUP SEEN @ = IF DROP EXIT THEN
  DUP 0= IF DROP NAME-TABLE #SLOTS 4 * ERASE EXIT THEN
  DUP @ RECURSE
  DUP HIDDEN? IF DROP ELSE DUP NAME NAME-SLOT ! THEN ;
: LOOKUP   ( a u -- entry | 0 )
  LATEST @ DUP HIDDEN? IF @ THEN         \ the word being defined
  DUP SEEN @ = IF DROP ELSE DUP FILL-IN SEEN ! THEN  NAME-SLOT @ ;
: SWITCH   0 ['] FIND 4 + !  ['] LOOKUP ['] FIND ! ;  SWITCH
FAST SAME?  FAST PARSE-NAME  FAST \  FAST (  FAST UNUMBER  FAST INTERPRET  FAST HEADER  FAST ERASE
NATIVE-OFF

\ For doom/main.fth, as Doom has its own STRIDE and SHOWN
: ROW-BYTES STRIDE @ ;
: PANEL-ROW ( n -- a ) ROW-BYTES * FB @ + ;
: ALL-CHANGED SHOWN 1F40 FOR FF OVER C! 1+ NEXT DROP ;
\ The first file is native.fth again: the compiler, translated by itself, is faster
: DOOM
  SOURCES ?DUP 0= IF ." No WAD" CR EXIT THEN
  400000 DP !
  BEGIN DUP @ WHILE
    HEX S" NATIVE-ON" EVALUATE          \ the newest one
    DUP 4 + 10 TYPE  DUP >R 14 + R@ @ EVALUATE  R> DUP @ + 17 + -4 AND
    -1 SEEN !                            \ a file may hide words
    NATIVE-OFF                           \ the old one, which the new ; also runs
  REPEAT DROP CR  S" PLAY" FIND 4 + @ EXECUTE ;
