\ Run after tools/webgl-times.fth and WPON. HEX 10 WPG-ON records
\ 16 complete readback intervals. WPG. prints counts and stops the hook.
\ WPG-OFF cancels an incomplete window. Decode a saved log with
\ node tools/webgl-ports.js LOG.
\ The operation ID is the one-based row in web/glcalls.fth, or 0 for
\ a flush with no trailing command. Times include queued state replay.
HEX
\ The outer REPL may have rebound TICKS. Use the ARM64 monotonic
\ counter directly, as in forth/arm64.fth.
CODE WPG-CLOCK B81FCEF6 D53BE056 2A1603F6 ;
CREATE WPG-ROWS 610 ALLOT
VARIABLE WPG-LEFT  VARIABLE WPG-FIRST  VARIABLE WPG-FRAMES  VARIABLE WPG-TICK
: WPG-ROW ( op -- row ) C * WPG-ROWS + ;
: WPG-PORT ( context op box -- status )
  OVER >R WPG-CLOCK WPG-TICK ! WPORT
  DUP WPG-LEFT @ 0= 0= AND IF
    R@ FF AND WPC 1+ U< IF
      WPG-FIRST @ 0= IF
        WPG-CLOCK WPG-TICK @ - R@ FF AND WPG-ROW
        DUP 1 SWAP +! DUP 8 + R@ 8 RSHIFT SWAP +! 4 + +!
      THEN
      R@ FF AND 1- WPC U< IF
        R@ FF AND 1- 10 * WPT + @ WPPIX = IF
          WPG-FIRST @ IF 0 WPG-FIRST ! ELSE -1 WPG-LEFT +! 1 WPG-FRAMES +! THEN
        THEN
      THEN
    THEN
  THEN R> DROP ;
: WPG-ON ( frames -- )
  WPBOX @ DUP BOX? SWAP WP-OWNER = AND 0= IF DROP S" Need WPON first" ERROR THEN
  DUP 1- 100 U< WPC 81 U< AND 0= IF DROP S" Bad frame or command count" ERROR THEN
  WPG-LEFT ! -1 WPG-FIRST ! 0 WPG-FRAMES ! WPG-ROWS 610 ERASE
  ['] WPG-PORT 7 WPBOX @ PORT ;
: WPG-OFF
  WPBOX @ DUP BOX? SWAP WP-OWNER = AND IF ['] WPORT 7 WPBOX @ PORT THEN ;
: WPG.
  WPG-LEFT @ IF ." Remaining readbacks " WPG-LEFT @ . CR EXIT THEN
  WPG-OFF
  BASE @ >R DECIMAL
  ." GLFRAMES " WPG-FRAMES @ . HZ . CR
  WPC 1+ FOR WPC 1+ R@ - DUP WPG-ROW DUP @ IF
    ." GLPORT " SWAP . DUP @ . DUP 4 + @ U. 8 + @ . CR
  ELSE 2DROP THEN NEXT R> BASE ! ;
