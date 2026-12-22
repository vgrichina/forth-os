\ scripts.fth: memory for the scripts of a page, on the phone: 39 MB behind the browser's house. After dom.fth.
\ Their machine code calls ours, and a call reaches 128 MB. There are 6 MB free there, up to 5000000. Then comes what the firmware
\ has, which we never map; its addresses are free, though. So 32 MB from 2E000000, below the disk, are shown at 5000000. PHYS is wrong
\ for them: a device must not be told such an address. No page without scripts touches any of it.
HEX  NATIVE-OFF
: SHOW-AT  ( from at n -- ) \ as BLOCKS, for another address than their own. Both count from the start of the memory
  FOR 2DUP 15 RSHIFT 1FF AND 8 * 1FF000 +  SWAP ORIGIN -200000 AND + 705 OR SWAP !  200000 + SWAP 200000 + SWAP NEXT 2DROP ;
: ROOM-FOR-SCRIPTS ( -- )
  4A00000 DUP 3 SHOW-AT  2E000000 5000000 10 SHOW-AT  FORGET-MAP
  4800000 JS-AT !  2000000 JS-ROOM !  6800000 CANVAS-AT !  7000000 ORIGIN 1FFFFF AND - 6800000 - CANVAS-ROOM ! ;
ROOM-FOR-SCRIPTS
: EACH     ( "word" -- ) ' FOR-EACH ;       \ the one of html.fth again, for /web.fth: jslex.fth has another
DECIMAL
