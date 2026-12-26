\ Nexus 5X, after preparing a Run app with WebGL. WPON observes port 7
\ and panel submissions. WPOFF removes the hooks. WPINIT restarts a sample.
\ WP. prints readbacks, panel updates after fresh readback, elapsed ms,
\ panel updates per second x 1000 and rejected calls. The panel count is
\ an upper bound on distinct game frames, not a measure of their content.
\ HEX 10 WPLIST prints the last 16 readbacks. Columns in decimal:
\ number, interval ms, draws, GL port trips, GL ms, draw ms, readback ms,
\ cumulative rejected calls, ms until a panel update (-1 if none yet), opaque source wait ms,
\ opaque copy ms (0 if it used the fallback).
HEX
S" BG-TABLE" WEB-RUN CONSTANT WPT
S" BG-COUNT" WEB-RUN @ CONSTANT WPC
S" BG-PORT" WEB-XT CONSTANT WPGL
S" WG-PIXELS" WEB-XT CONSTANT WPPIX
S" WG-DRAWARRAYS" WEB-XT CONSTANT WPAR
S" WG-DRAWELEMENTS" WEB-XT CONSTANT WPEL
S" 'TO-GLASS" WEB-RUN CONSTANT WP-GLASS
S" BG-SNAPSHOT-WAIT" WEB-RUN CONSTANT WP-WAIT
S" BG-SNAPSHOT-COPY" WEB-RUN CONSTANT WP-COPY
VARIABLE WP# VARIABLE WPD VARIABLE WPN VARIABLE WPG VARIABLE WPS
VARIABLE WPF VARIABLE WPERR VARIABLE WP0 VARIABLE WPBOX
VARIABLE WP-OLD VARIABLE WP-SHOWN VARIABLE WP-SEEN VARIABLE WP-START
CREATE WPM 1000 ALLOT  CREATE WPRM 400 ALLOT  0 WPBOX !
: WP-TIME ( -- ms ) SINCE-ON 3E8 * + ;
: WPROW ( i -- a ) 7F AND 20 * WPM + ;
: WPROW2 ( i -- a ) 7F AND 8 * WPRM + ;
: WPF0 0 WPD ! 0 WPN ! 0 WPG ! 0 WPS ! WP-TIME WPF ! ;
: WPINIT 0 WP# ! 0 WPERR ! 0 WP-SHOWN ! 0 WP-SEEN ! WPF0 WPF @ WP-START ! ;
: WPSWAP
  WP# @ WPROW2 >R WP-WAIT @ R@ ! WP-COPY @ R> 4 + !
  WP# @ WPROW >R WP-TIME WPF @ - R@ ! WPD @ R@ 4 + ! WPN @ R@ 8 + !
  WPG @ R@ C + ! WPS @ R@ 10 + ! TICKS WP0 @ - R@ 14 + !
  WPERR @ R@ 18 + ! -1 R> 1C + ! 1 WP# +! WPF0 ;
: WPORT ( context op box -- ok? )
  OVER >R TICKS WP0 ! WPGL EXECUTE
  DUP IF TICKS WP0 @ - WPG +! 1 WPN +!
    R@ FF AND 1- WPC U< IF R@ FF AND 1- 10 * WPT + @
      DUP WPAR = OVER WPEL = OR IF 1 WPD +! TICKS WP0 @ - WPS +! THEN
      WPPIX = IF WPSWAP THEN
    THEN
  ELSE 1 WPERR +! THEN R> DROP ;
: WP-OWNER ( -- box ) S" BG-OWNER" WEB-RUN @ ;
: WP-PANEL
  WP-OLD @ EXECUTE WP# @ WP-SEEN @ = IF EXIT THEN
  WPBOX @ WP-OWNER = IF WP# @ WP-SEEN ! 1 WP-SHOWN +!
    WP-TIME WPF @ - WP# @ 1- WPROW 1C + ! THEN ;
: WPOFF
  WPBOX @ 0= IF EXIT THEN
  WP-GLASS @ ['] WP-PANEL = IF WP-OLD @ WP-GLASS ! THEN
  WP-OWNER WPBOX @ = WPBOX @ BOX? AND IF WPGL 7 WPBOX @ PORT THEN
  0 WPBOX ! ;
: WPON
  WPOFF WP-OWNER DUP BOX? 0= IF DROP S" No WebGL app" ERROR THEN
  WPBOX ! WPINIT WP-GLASS @ WP-OLD ! ['] WP-PANEL WP-GLASS ! ['] WPORT 7 WPBOX @ PORT ;
: WPMS HZ 3E8 / U/MOD NIP . ;
: WP. BASE @ >R DECIMAL WP# @ . WP-SHOWN @ . WP-TIME WP-START @ - DUP .
  1 MAX WP-SHOWN @ F4240 UM* ROT UM/MOD NIP . WPERR @ . CR R> BASE ! ;
: WPLIST ( n -- )
  BASE @ >R DECIMAL WP# @ MIN 80 MIN 0 MAX FOR WP# @ R@ - DUP 1+ . DUP WPROW2 >R WPROW >R
    R@ @ . R@ 4 + @ . R@ 8 + @ . R@ C + @ WPMS R@ 10 + @ WPMS
    R@ 14 + @ WPMS R@ 18 + @ . R> 1C + @ . R@ @ WPMS R> 4 + @ WPMS CR NEXT R> BASE ! ;
