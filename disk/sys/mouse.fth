\ mouse.fth: the mouse and the keys of paint.fth, which includes this, on a PC. The phone has
\ its own. Polled: EVENT would take the mouse's bytes for keys, so read the ports
DECIMAL
VARIABLE MN   CREATE MB 4 ALLOT
: READY   5000 FOR 100 PC@ 2 AND 0= IF R> DROP EXIT THEN NEXT ;
: CMD     ( c -- ) READY 100 PC! ;
: ANSWER  5000 FOR 100 PC@ 33 AND 33 = IF 96 PC@ DROP R> DROP EXIT THEN NEXT ;
: MOUSE!  ( c -- ) 0 STALE ! 212 CMD READY 96 PC! ANSWER ;
: MOUSE-ON  0 STALE ! 168 CMD 246 MOUSE! 244 MOUSE! 0 MN ! ;
: MOUSE-OFF 245 MOUSE! 167 CMD 0 MBTN ! ;
: MOUSE-BYTE ( b -- )
  MN @ 0= IF DUP 8 AND 0= IF DROP EXIT THEN THEN
  MB MN @ + C!  1 MN +!  MN @ 3 = IF 0 MN !
    MB 1+ C@ MB C@ 16 AND IF 256 - THEN MX @ + 0 MAX 639 MIN MX !
    MB 2 + C@ MB C@ 32 AND IF 256 - THEN MY @ SWAP - 0 MAX 479 MIN MY !
    MB C@ 3 AND DUP 3 = IF DROP 1 THEN MBTN ! THEN ;
: INPUT?  ( -- f ) \ take one byte, if there is one
  OUT> @ IN> @ = 0= IF OUT> @ SLOT @ 1 OUT> +! KEY-EVENT -1 EXIT THEN
  1021 PC@ 1 AND IF 1016 PC@ 256 + WATCH KEY-EVENT -1 EXIT THEN
  100 PC@ DUP 1 AND 0= IF DROP 0 EXIT THEN
  32 AND IF 96 PC@ MOUSE-BYTE ELSE 96 PC@ WATCH KEY-EVENT THEN -1 ;
