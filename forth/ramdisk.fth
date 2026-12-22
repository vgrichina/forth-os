\ ramdisk.fth: a disk of 64 MB in memory for fat.fth, see tools/ramfat.js. The bootloader brings
\ its start in two pieces, and has no room for more. So they move to 30000000, where nobody is.
\ What is written to it is gone when the phone restarts; the phone's storage is not touched.
HEX
: DISK-AT  ( -- a | 0 ) \ its first sector says so
  1F7F000 BEGIN DUP S" FORTH-OS" DROP 8 SAME? 0= WHILE
    1000 + DUP 337F000 U< 0= IF DROP 0 EXIT THEN REPEAT ;
2FF7F000 CONSTANT DISK-HOME        \ offset of 30000000
297F000 CONSTANT CAME-TO           \ offset of 2A00000, where it came: it says if the disk has moved
: MOVE-IN  ( -- a | 0 )
  CAME-TO S" MOVED-IN" DROP 8 SAME? IF DISK-HOME EXIT THEN         \ this part is loaded again
  DISK-AT DUP 0= IF EXIT THEN >R
  705 ORIGIN -200000 AND 30000000 + 7F BLOCKS  FORGET-MAP    \ 64 MB, and behind it the place of store.fth
  705 ORIGIN -200000 AND 4000000 + 5 BLOCKS  FORGET-MAP      \ the browser's house, see phone/sys/reside.fth
  PET  R@ DISK-HOME R@ 14 + @ MOVE
  PET  800000 DISK-HOME R@ 14 + @ +  R@ 10 + @ R> 14 + @ - MOVE  S" MOVED-IN" CAME-TO SWAP MOVE  DISK-HOME ;
MOVE-IN CONSTANT DISK
\ The dictionary goes on where the disk was, with 6.5 MB up to the screen instead of what is left below
\ the stacks. Calls reach 128 MB. The drivers before this stay where one instruction less finds their variables
: MOVE-ON  ( -- ) DISK IF PET 2D00000 67F000 ERASE  2D00000 DP ! THEN ;  MOVE-ON
: SECTOR   ( lba a -- ) SWAP 9 LSHIFT DISK + SWAP 200 MOVE ;
: SECTOR!  ( lba a -- ) SWAP 9 LSHIFT DISK + 200 MOVE ;

\ --- what programs expect of a PC ---
: CRTC     ( n register -- ) 2DROP ;
: PIT      ( -- n ) TICKS ;
\ The clock chip tells the time of clock.fth, and how long the phone has been on until that is known
VARIABLE SECONDS-ON   VARIABLE SINCE-TICK   VARIABLE CLOCK-REG
: ELAPSE   ( -- ) \ TICKS starts over every 223 seconds
  TICKS SINCE-TICK @ - HZ / DUP SECONDS-ON +!  HZ * SINCE-TICK +! ;
: BCD      ( n -- bcd ) A U/MOD 4 LSHIFT + ;
: PC!      ( c port -- ) 70 = IF CLOCK-REG ! ELSE DROP THEN ;
: PC@      ( port -- c )
  71 = 0= IF 0 EXIT THEN  TIME-FROM IF CLOCK-REG @ DIAL BCD EXIT THEN  ELAPSE SECONDS-ON @ 3C /
  CLOCK-REG @ 2 = IF 3C MOD BCD ELSE CLOCK-REG @ 4 = IF 3C / BCD ELSE DROP 1 THEN THEN ;
