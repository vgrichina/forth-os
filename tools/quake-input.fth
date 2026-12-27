\ Nexus 5X, Outer Base spawn in the portrait viewer. Load mine-latency,
\ webgl-times, webgl-changes, then this file. With WPON and WPV-ON:
\   DECIMAL 78 120 Q-STRAFE HEX    (left button, 120 ms, plays the game)
\   Q-INPUT.                       (after several frames)
\   Q-STOP WPV-OFF WPOFF           (before leaving the viewer)
\ The right button is x=360. Measure viewer touch to a shifted wall edge.
\ Check that the edge is stationary before the tap. The detector is for
\ this camera position only. It can lose the wall on a large move.
HEX
VARIABLE Q-NDARK
: Q-COLUMN ( x -- sum )
  3 * 1+ FB @ + STRIDE @ 14A * + 0 SWAP
  10 FOR DUP C@ ROT + SWAP STRIDE @ 12 * + NEXT DROP ;
\ First three consecutive columns with mean green below 10, rows 330..600.
: Q-EDGE ( -- x )
  0 Q-NDARK ! 14A BEGIN DUP 3CC U< WHILE
    DUP Q-COLUMN A0 U< IF 1 Q-NDARK +! Q-NDARK @ 3 = IF 2 - EXIT THEN
    ELSE 0 Q-NDARK ! THEN 1+ REPEAT DROP -1 ;
VARIABLE Q-ORIGIN VARIABLE Q-FRAMES CREATE Q-TRACE 200 ALLOT
: Q-ROW ( i -- a ) 10 * Q-TRACE + ;
: Q-SHOW
  WP-SEEN @ >R WPV-PANEL R> WP-SEEN @ = IF EXIT THEN
  MI-STAGE @ 1 = Q-FRAMES @ 20 U< 0= OR IF EXIT THEN
  Q-FRAMES @ Q-ROW >R MI-MS R@ ! WP-SEEN @ R@ 4 + !
  WPV-DIFF @ R@ 8 + ! Q-EDGE R> C + ! 1 Q-FRAMES +! ;
: Q-STOP
  MI-STOP WP-GLASS @ ['] Q-SHOW = IF ['] WPV-PANEL WP-GLASS ! THEN ;
: Q-STRAFE ( x ms -- )
  OVER DUP 4E = SWAP 168 = OR 0= IF 2DROP S" Need left or right button" ERROR THEN
  Q-STOP WP-GLASS @ ['] WPV-PANEL = 0= IF 2DROP S" Need WPV-ON" ERROR THEN
  WPV-INIT Q-EDGE Q-ORIGIN ! 0 Q-FRAMES ! ['] Q-SHOW WP-GLASS !
  1 1 ROT MINE-HOLD MI-X ! 612 MI-Y ! ;
\ TOUCH gives actual release and drain times in ms, then starting x.
\ CHANGE gives ms from touch down, readback number, sites changed and x.
: Q-INPUT.
  BASE @ >R DECIMAL ." TOUCH " MI-UP @ . MI-DRAIN @ . Q-ORIGIN @ . CR
  Q-FRAMES @ FOR ." CHANGE " Q-FRAMES @ R@ - Q-ROW
    DUP @ . DUP 4 + @ . DUP 8 + @ . C + @ . CR NEXT R> BASE ! ;
