\ scripts.fth: memory for the scripts of a page, on the phone: 39 MB behind the browser's house. After dom.fth.
\ Their machine code calls ours, and a call reaches 128 MB. There are 6 MB free there, up to 5000000. Then comes what the firmware
\ has, which we never map; its addresses are free, though. So 32 MB from 2E000000, below the disk, are shown at 5000000. PHYS is wrong
\ for them: a device must not be told such an address. No page without scripts touches any of it.
HEX  NATIVE-OFF
: SHOW-AT  ( from at n -- ) \ as BLOCKS, for another address than their own. Both count from the start of the memory
  FOR 2DUP 15 RSHIFT 1FF AND 8 * 1FF000 +  SWAP ORIGIN -200000 AND + 705 OR SWAP !  200000 + SWAP 200000 + SWAP NEXT 2DROP ;
S" WEBGL-ROOM" MAYBE CONSTANT 'WEBGL-ROOM   S" WEBGL-AT" MAYBE CONSTANT 'WEBGL-AT      \ domgl.fth, if the phone has a GPU
: ROOM-FOR-SCRIPTS ( -- )  \ 32 MB for scripts, the rest up to 7000000 for 2D canvases. WebGL:
  4A00000 DUP 3 SHOW-AT  2E000000 5000000 10 SHOW-AT  FORGET-MAP          \ the last 4 MB of this house, if it is that empty
  4800000 JS-AT !  2000000 JS-ROOM !  6800000 CANVAS-AT !  7000000 ORIGIN 1FFFFF AND - 6800000 - CANVAS-ROOM !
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
