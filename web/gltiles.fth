\ gltiles.fth: a WebGL canvas without the copy. With GL-DIRECT on, as it is here, domgl.fth no longer copies each frame into the
\ canvas (WG-PIXELS, 4 MB for the cube at 3 pixels a CSS pixel) nor paints its tiles again; tiles.fth draws the picture of the context
\ (WG-IMAGE) over the canvas's box instead, colors times alpha; under it the painter puts the last pixels copied, never an empty box.
\ A script that wants the pixels (drawImage, createPattern, texImage2D from the canvas) gets them copied then. The cube: 7 frames a second with the copy, 29 without.
\ Only while the viewer is that of tiles.fth: in canvas mode it is the copy. After tiles.fth and domgl.fth; off:   0 GL-DIRECT !
\ Not yet: border and padding of the canvas (the picture fills its whole box).
HEX  NATIVE-ON
: AT-BOX?  ( node -- f ) LAID-AT DUP 0 > IF DUP 1+ 0 BOXED? ELSE DROP 0 THEN ;     \ U-LEFT .. U-DOWN, pixels of the page
: GLASS-BOX ( -- ) U-LEFT @ VIEW-X @ - X0 !  U-RIGHT @ VIEW-X @ - X1 !  U-TOP @ VIEW-Y @ - Y0 !  U-DOWN @ VIEW-Y @ - Y1 !
  X0 TO-SCALE X1 TO-SCALE Y0 TO-SCALE Y1 TO-SCALE ;
: OVER-GL  ( e -- ) DUP 4 + @ DUP IF WG-IMAGE THEN ?DUP 0= IF DROP EXIT THEN  SWAP @ AT-BOX? IF
    FPS-PENDING @ 2 AND IF FPS-VISIBLE? IF 2 FPS-DIRECT-MADE ! THEN THEN GLASS-BOX RECTANGLE ELSE DROP THEN ;
: GL-OVER  ( -- )                    \ its lowest line comes first: v from 1 at the top to 0
  DIRECT? OPEN? @ -1 = AND 0= IF EXIT THEN  4 GL-BLEND  3F800000 DEEP0 !  0 BAR-DEEP !
  MOST-GL FOR R@ 1- ENTRY OVER-GL NEXT  0 DEEP0 !  3F800000 BAR-DEEP !  0 GL-BLEND ;
: BY-TILES? ( -- f ) 'SHOW @ ['] SHOW-TILES = ;
' GL-OVER 'ON-TILES !   MOST-GL ON-TILES# !   ' BY-TILES? 'DIRECT !   -1 GL-DIRECT !
NATIVE-OFF  DECIMAL
