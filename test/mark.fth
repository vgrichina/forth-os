\ mark.fth: a marker for the prompt. INCLUDE it, load what you want, then BACK gives the dictionary back as it was
\ before mark.fth, the stitcher's state included. Taking back only LATEST and DP is not safe: the stitcher's list
\ PIECES and its room for code (ROOM0 ROOM> ROOM-END OWNER) would point into the part given back, and when new
\ words come to the same addresses, KNOWN? takes them for the old ones. The names are hidden by later words (emmc.fth
\ has a PIECES of its own). The cache of FIND is emptied, too
HEX
LATEST @ HERE
VARIABLE M-A   VARIABLE M-U
\ stitch.fth unlinks its words: NATIVE-ON links to what came before stitch64.fth. So their heads are looked for in
\ memory below it (heads are not aligned); one counts only if its xt is just behind its head, and what it gives is a
\ cell of memory (variables of the system may be kept apart from their heads)
: STITCHER ( a u -- addr ) M-U ! M-A !  S" NATIVE-ON" FIND DUP 0= IF ." no stitcher" -1 THROW THEN
  DUP 40000 - SWAP BEGIN 1- 2DUP U< WHILE
    DUP 8 + C@ 3F AND M-U @ = IF DUP 9 + M-A @ M-U @ SAME? IF
      NIP DUP 4 + @ OVER - 40 U< IF DUP 4 + @ EXECUTE NIP DUP 3 AND 0= OVER 8000000 U< AND IF EXIT THEN THEN ." not a variable: " M-A @ M-U @ TYPE -1 THROW THEN THEN
  REPEAT ." no " M-A @ M-U @ TYPE -1 THROW ;
CREATE M-VARS 14 ALLOT   CREATE M-KEPT 1C ALLOT   \ their addresses; DP, LATEST and their values
: M-VAR    ( i -- a ) 4 * M-VARS + @ ;
: M-FILL   ( latest here -- ) M-KEPT !  M-KEPT 4 + !
  S" PIECES" STITCHER M-VARS !  S" ROOM0" STITCHER M-VARS 4 + !  S" ROOM>" STITCHER M-VARS 8 + !
  S" ROOM-END" STITCHER M-VARS C + !  S" OWNER" STITCHER M-VARS 10 + !
  5 FOR R@ 1- DUP M-VAR @ SWAP 4 * M-KEPT 8 + + ! NEXT ;
M-FILL
: BACK     ( -- ) M-VARS @ 0= IF ." no mark" EXIT THEN  5 FOR R@ 1- DUP 4 * M-KEPT 8 + + @ SWAP M-VAR ! NEXT  M-KEPT @ DP !  M-KEPT 4 + @ LATEST !  -1 SEEN ! ;
