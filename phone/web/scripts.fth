\ scripts.fth: memory for the scripts of a page, on the phone: 39 MB behind the browser's house. After dom.fth.
\ Their machine code calls ours, and a call reaches 128 MB. There are 6 MB free there, up to 5000000. Then comes what the firmware
\ has, which we never map; its addresses are free, though. So 26 MB from physical 2E000000 are shown at 5000000: PHYS is wrong
\ for them, a device must not be told such an address. No page without scripts touches any of it. Not more: at 6A00000 rpm.fth
\ shows the shared memory of the RPM, where the bootloader put it. Once the canvases were shown there too, and their pixels went
\ over the RPM's mail: the phone restarted at once, with no fault and no note (found by a reset, 2026-12-22). So SHOW-AT takes no
\ address that shows something else, and no memory that the stock kernel's device tree keeps. The canvases and the emoji have
\ 32 MB of their own at physical 1C000000, shown where they are, so PHYS is right for them.
HEX  NATIVE-OFF
\ Physical places that are not ours, as the device tree reserves them: removed, peripheral, modem, ramoops. Pairs: from, up to
CREATE NOT-OURS  5000000 , 7200000 ,  7400000 , 9000000 ,  9000000 , F400000 ,  1FF00000 , 1FF40000 ,
4 CONSTANT #NOT-OURS
: OURS?    ( physical n -- ) \ an error if any of it is not ours
  OVER + #NOT-OURS FOR  R@ 1- 8 * NOT-OURS + >R  OVER R@ 4 + @ U<  OVER R@ @ U> AND  R> DROP
    IF 2DROP S" a room of the browser is not ours" ERROR THEN  NEXT 2DROP ;
: SHOWN!   ( entry a -- ) \ unless the address shows something else
  2DUP @ DUP 0= >R 800 OR = R> OR 0= IF 2DROP S" the MMU shows something else there" ERROR THEN  ! ;
\ Like BLOCKS, mark these mappings non-global. An isolated page uses the same
\ virtual addresses for its own data under a different address-space ID.
: SHOW-AT  ( from at n -- ) \ as BLOCKS, for another address than their own. Both count from the start of the memory
  >R OVER R@ 15 LSHIFT OURS? R>
  FOR 2DUP 15 RSHIFT 1FF AND 8 * 1FF000 +  SWAP ORIGIN -200000 AND + F05 OR SWAP SHOWN!  200000 + SWAP 200000 + SWAP NEXT 2DROP ;
S" WEBGL-ROOM" MAYBE CONSTANT 'WEBGL-ROOM   S" WEBGL-AT" MAYBE CONSTANT 'WEBGL-AT      \ domgl.fth, if the phone has a GPU
1C000000 CONSTANT CANVASES-AT   2000000 CONSTANT CANVASES#     \ physical, from the start of the memory
6A00000 ORIGIN -200000 AND +  ORIGIN - CONSTANT WINDOW-END     \ where what 2E000000 to 2FA00000 shows ends
: ROOM-FOR-SCRIPTS ( -- )  \ 32 MB for scripts; the 2D canvases get theirs at 1C000000. WebGL:
  4A00000 DUP 3 SHOW-AT  2E000000 5000000 D SHOW-AT          \ the last 4 MB of this house, if it is that empty; up to the RPM's
  CANVASES-AT DUP CANVASES# 15 RSHIFT SHOW-AT  FORGET-MAP
  4800000 JS-AT !  2000000 JS-ROOM !  CANVASES-AT ORIGIN -200000 AND + PHYS CANVAS-AT !  CANVASES# CANVAS-ROOM !
  JS-AT @ JS-ROOM @ + WINDOW-END U> IF S" the room of the scripts is too big" ERROR THEN
  'WEBGL-ROOM DP @ 43F0000 U< AND IF 4400000 'WEBGL-AT EXECUTE !  400000 'WEBGL-ROOM EXECUTE ! THEN ;
ROOM-FOR-SCRIPTS
\ Emoji: /web/emoji.bin of tools/emoji.js, if it is on the disk, in the last 512 KB of the room of the canvases
80000 CONSTANT EMOJI-ROOM
: EMOJI-FILE ( -- a u ) S" /web/emoji.bin" S" RESOLVE" OLDEST EXECUTE FETCH ;      \ jsval.fth has another LOOKUP
: EMOJI-IN  ( -- )
  ['] EMOJI-FILE CATCH IF EXIT THEN  DUP EMOJI-ROOM > IF 2DROP EXIT THEN
  EMOJI-ROOM NEGATE CANVAS-ROOM +!  CANVAS-AT @ CANVAS-ROOM @ +  SWAP >R  DUP ROT SWAP R@ MOVE  R> EMOJI+ 0= IF EMOJI-ROOM CANVAS-ROOM +! THEN ;
EMOJI-IN
: EACH     ( "word" -- ) ' FOR-EACH ;       \ the one of html.fth again, for /web.fth: jslex.fth has another
DECIMAL
