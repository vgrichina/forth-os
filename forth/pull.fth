\ pull.fth: Nexus 5X: sends parts of the storage to tools/pull.js over USB, as they are.
\ After emmc.fth. A piece of 20000 bytes goes out as 10 bytes: BLK!, its sector, its length
\ or 0 if it is all zeros, its CRC-32; then the bytes. They never are on the screen.
HEX
LATEST @                           \ all but the last two words gets hidden
3A3E000 PHYS CONSTANT ANNOUNCE     \ uncached, for the controller
20040 BUFFER PIECE-ROOM
PIECE-ROOM 3F + -40 AND CONSTANT PIECE  \ starts a cache line, so the card writes it itself
\ ldr w1,[x23],#4; add x1,x20,x1; mov x0,#0; 1: ldp x2,x3,[x1],#16; orr x2,x2,x3;
\ orr x0,x0,x2; subs w22,w22,#16; b.hi 1b; orr x0,x0,x0,lsr #32; mov w22,w0
\ ( a u -- 0 if all is )
CODE ANY-BITS B84046E1 8B010281 D2800000 A8C10C22 AA030042 AA020000 710042D6 54FFFF88 AA408000 2A0003F6 ;

\ The line's own transfers are short. This gives the controller a whole piece at once
: ALL-SENT ( -- )
  TICKS BEGIN POLL 3 ACTIVE? @ 0= SAID> @ SENT> @ = AND 0= WHILE
    LINKED @ 0=  OVER TICKS SWAP - HZ 5 * U< 0=  OR IF 3 CANCEL S" the computer does not read" ERROR THEN
  REPEAT DROP ;
: BULK    ( a u -- ) \ in memory, not in the cache
  ALL-SENT  SWAP ORIGIN + DMA 30 + !  0 DMA 34 + !  DMA 38 + !  C13 DMA 3C + !  DSB
  0 DMA 30 + ORIGIN + 6 3 COMMAND 10 RSHIFT 7F AND 80 OR 3 ACTIVE? ! ;

VARIABLE AT-SECTOR   VARIABLE TO-GO
: PIECE#  ( -- u ) TO-GO @ 100 MIN 9 LSHIFT ;              \ bytes in the next piece
: GET-PIECE ( -- ) AT-SECTOR @ PIECE PIECE# MMC-READ ;
: ONWARD  ( -- ) PIECE# 9 RSHIFT DUP AT-SECTOR +! NEGATE TO-GO +! ;
: SEND-SECTORS ( sector sectors -- )
  TO-GO ! AT-SECTOR !  BEGIN TO-GO @ WHILE
    ALL-SENT GET-PIECE
    214B4C42 ANNOUNCE !  AT-SECTOR @ ANNOUNCE 4 + !
    PIECE PIECE# ANY-BITS IF PIECE# ELSE 0 THEN ANNOUNCE 8 + !
    PIECE PIECE# CRC32 ANNOUNCE C + !
    ANNOUNCE 10 BULK  ANNOUNCE 8 + @ IF PIECE PIECE# BULK THEN  ONWARD
  REPEAT ALL-SENT ;
: SUM-SECTORS ( sector sectors -- crc ) \ CRC-32 of them all, read once more
  TO-GO ! AT-SECTOR !  -1 BEGIN TO-GO @ WHILE
    GET-PIECE PIECE PIECE# CRC-ON ONWARD REPEAT -1 XOR ;
S" SEND-SECTORS" FIND !
