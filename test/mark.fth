\ mark.fth: a marker for the prompt. INCLUDE it, load what you want, then BACK gives the dictionary back as it was
\ before mark.fth, the stitcher's state included. Taking back only LATEST and DP is not safe: the stitcher's list
\ PIECES and its room for code (ROOM0 ROOM> ROOM-END OWNER) would point into the part given back, and when new
\ words come to the same addresses, KNOWN? takes them for the old ones. The names are hidden by later words (emmc.fth
\ has a PIECES of its own), so they are found below PIECES? of stitch.fth. The cache of FIND is emptied, too
HEX
LATEST @ HERE
VARIABLE M-A   VARIABLE M-U
: BELOW    ( a u entry -- entry ) \ the first word with that name below entry, hidden or not
  >R M-U ! M-A ! R> BEGIN @ DUP WHILE DUP 8 + C@ 3F AND M-U @ = IF DUP 9 + M-A @ M-U @ SAME? IF EXIT THEN THEN REPEAT
  ." no " M-A @ M-U @ TYPE -1 THROW ;
: STITCHER ( a u -- addr ) S" PIECES?" FIND DUP 0= IF ." no stitcher" -1 THROW THEN BELOW 4 + @ EXECUTE ;
CREATE M-VARS 14 ALLOT   CREATE M-KEPT 1C ALLOT   \ their addresses; DP, LATEST and their values
: M-VAR    ( i -- a ) 4 * M-VARS + @ ;
: M-FILL   ( latest here -- ) M-KEPT !  M-KEPT 4 + !
  S" PIECES" STITCHER M-VARS !  S" ROOM0" STITCHER M-VARS 4 + !  S" ROOM>" STITCHER M-VARS 8 + !
  S" ROOM-END" STITCHER M-VARS C + !  S" OWNER" STITCHER M-VARS 10 + !
  5 FOR R@ 1- DUP M-VAR @ SWAP 4 * M-KEPT 8 + + ! NEXT ;
M-FILL
: BACK     ( -- ) 5 FOR R@ 1- DUP 4 * M-KEPT 8 + + @ SWAP M-VAR ! NEXT  M-KEPT @ DP !  M-KEPT 4 + @ LATEST !  -1 SEEN ! ;
