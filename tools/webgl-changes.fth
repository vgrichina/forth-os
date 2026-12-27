\ Optional Nexus 5X probe after webgl-times.fth and WPON.
\ For the 640x480 Quake II viewport on the portrait 1080x1920 panel.
\ WPV-ON starts a window. WPV-INIT restarts it. WPV. prints, in decimal,
\ sampled submissions, changed submissions, total changed sites, scan ms.
\ WPV-OFF before WPOFF. The first readback of each window is partial.
\ Sample the first panel submission after each fresh readback. Compare
\ green bytes at 32x32 points inside the game, above its status display.
\ A match can miss small changes. No framebuffer copy or USB per frame.
HEX
CREATE WPV-PREV 400 ALLOT
VARIABLE WPV-DIFF VARIABLE WPV-SITES VARIABLE WPV-CHANGED
VARIABLE WPV-SAMPLES VARIABLE WPV-COST
: WPV-SCAN ( -- changes )
  0 WPV-DIFF ! WPV-PREV FB @ STRIDE @ 12C * + 31 +
  20 FOR DUP >R 20 FOR
    OVER C@ OVER C@ = 0= IF 1 WPV-DIFF +! THEN
    2DUP C@ SWAP C! 60 + SWAP 1+ SWAP
  NEXT DROP R> STRIDE @ 16 * + NEXT 2DROP WPV-DIFF @ ;
: WPV-PANEL
  WP-SEEN @ >R WP-PANEL R> WP-SEEN @ = IF EXIT THEN
  WP-TIME >R WPV-SCAN WP-SEEN @ 1 = IF DROP R> DROP EXIT THEN
  1 WPV-SAMPLES +! DUP IF 1 WPV-CHANGED +! THEN WPV-SITES +!
  WP-TIME R> - WPV-COST +! ;
: WPV-INIT
  WPV-SCAN DROP 0 WPV-SAMPLES ! 0 WPV-CHANGED ! 0 WPV-SITES ! 0 WPV-COST ! WPINIT ;
: WPV-ON
  WP-GLASS @ ['] WP-PANEL = 0= IF S" Need WPON first" ERROR THEN
  WPV-INIT ['] WPV-PANEL WP-GLASS ! ;
: WPV.
  BASE @ >R DECIMAL ." SAMPLES " WPV-SAMPLES @ . WPV-CHANGED @ .
  WPV-SITES @ . WPV-COST @ . CR R> BASE ! ;
: WPV-OFF WP-GLASS @ ['] WPV-PANEL = IF ['] WP-PANEL WP-GLASS ! THEN ;
