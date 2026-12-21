\ reside.fth: keeps the words of a driver when the program that loaded it ends. The commander
\ forgets a program's words, but a radio chip takes long to start, and goes on
\ writing to memory. There are houses of 1 MB each from 2A00000, above Quake and below the
\ screen: 0 is Wi-Fi's, 1 Bluetooth's. House 2 is the browser's, 8 MB behind the screen. Who lives there is noted in the first sector of the
\ disk: that is in memory, too, and fresh after each boot.
HEX
: HOUSE    ( n -- a ) DUP 2 = IF DROP 4000000 ELSE 100000 * 2A00000 + THEN ;
: HOUSE-SIZE ( n -- u ) 2 = IF 800000 ELSE 100000 THEN ;
: NOTE-OF  ( n -- a ) 4 * 40 + DISK + ;       \ LATEST there, or 0
VARIABLE HOUSE#   VARIABLE LIST   VARIABLE LIST-END
CREATE WAY 28 ALLOT                           \ /dir/name.fth
: WAY+     ( a u -- ) WAY COUNT + SWAP DUP WAY C@ + WAY C! MOVE ;
: MOVE-ONE ( a u -- )
  0 WAY C!  S" /" WAY+  LIST @ DUP BEGIN COUNT 20 = UNTIL 1- OVER - WAY+  S" /" WAY+
  2DUP TYPE SPACE  WAY+  S" .fth" WAY+  WAY COUNT INCLUDED  -1 SEEN ! ;
\ They see only words older than the disk, as the commander's mean something else
: MOVE-ALL ( -- )
  S" DISK-AT" FIND @ LATEST !  -1 SEEN !  NATIVE-ON
  HOUSE# @ HOUSE DUP DP !  HOUSE# @ HOUSE-SIZE ERASE
  LIST @ BEGIN COUNT 20 = UNTIL BEGIN DUP LIST-END @ < WHILE
    DUP BEGIN COUNT 20 = UNTIL SWAP 2DUP - 1- MOVE-ONE REPEAT DROP ;
: HOUSE-IN  ( a u house -- ) \ a, u: "dir file file ", a space after each
  HOUSE# !  OVER + LIST-END ! LIST !  HOUSE# @ NOTE-OF @ IF EXIT THEN
  ." Loading: "  DP @ >R LATEST @ >R
  ['] MOVE-ALL CATCH DUP 0= IF LATEST @ HOUSE# @ NOTE-OF ! THEN
  NATIVE-OFF  R> LATEST ! R> DP !  -1 SEEN !  HEX CR THROW ;
: HOUSE-CALL    ( a u house -- ) \ runs a word there
  LATEST @ >R  NOTE-OF @ LATEST !  -1 SEEN !  FIND  R> LATEST !  -1 SEEN !  4 + @ EXECUTE ;
