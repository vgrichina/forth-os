\ fat.fth: ATA disk (primary master, polled) and read-only FAT16/FAT32.

\ --- disk ---
: DISK?   ( -- f ) E0 1F6 PC! 1F7 PC@ C0 AND 40 = ;
: DRQ     BEGIN 1F7 PC@ DUP 21 AND IF S" DISK" ERROR THEN 88 AND 8 = UNTIL ;
: SECTOR  ( lba a -- )
  SWAP 1 1F2 PC!  DUP 1F3 PC!  DUP 8 RSHIFT 1F4 PC!  DUP 10 RSHIFT 1F5 PC!
  18 RSHIFT E0 OR 1F6 PC!  20 1F7 PC!  DRQ
  80 FOR 1F0 P@ OVER ! 4 + NEXT DROP ;
: SECTORS ( lba a n -- a' ) FOR 2DUP SECTOR 200 + SWAP 1+ SWAP NEXT NIP ;

\ --- volume ---
110000 CONSTANT SEC         \ sector buffer, above the stacks
VARIABLE CACHED             \ FAT sector now in SEC
VARIABLE FAT32              \ flag
VARIABLE FAT   VARIABLE ROOT   VARIABLE ROOT#   VARIABLE DATA   \ in sectors
VARIABLE CLUS# VARIABLE ROOTC  \ sectors per cluster, FAT32 root cluster
: MOUNT
  0 DUP SEC SECTOR
  SEC C@ EB = 0= IF DROP SEC 1C6 + @ DUP SEC SECTOR THEN  \ first partition
  SEC B + W@ 200 = 0=  SEC 3A + C@ 32 = OR IF S" FAT16/32" ERROR THEN
  SEC E + W@ +  DUP FAT !
  SEC 16 + W@  DUP 0= FAT32 !  ?DUP 0= IF SEC 24 + @ THEN
  SEC 10 + C@ * +  DUP ROOT !
  SEC 11 + W@ 4 RSHIFT  DUP ROOT# !  + DATA !
  SEC D + C@ CLUS# !  SEC 2C + @ FAT32 @ AND ROOTC !  0 CACHED ! ;
: LINK    ( cluster -- next )
  2* FAT32 @ IF 2* THEN  200 U/MOD FAT @ +
  DUP CACHED @ = IF DROP ELSE DUP CACHED ! SEC SECTOR THEN
  SEC + FAT32 @ IF @ FFFFFFF AND ELSE W@ THEN ;
: LIVE?   ( cluster -- f ) 2 FAT32 @ IF FFFFFF0 ELSE FFF0 THEN WITHIN ;
: CHAIN   ( cluster a -- end ) \ read a whole file or directory; 0 = root
  SWAP ?DUP 0= IF ROOTC @ THEN
  ?DUP 0= IF ROOT @ SWAP ROOT# @ SECTORS EXIT THEN
  BEGIN DUP LIVE? WHILE
    SWAP OVER 2 - CLUS# @ * DATA @ + SWAP CLUS# @ SECTORS SWAP LINK
  REPEAT DROP ;

\ --- directory records, 80 bytes: class, name (0-terminated), raw entry ---
\ class: 1 = "..", 2 = directory, 3 = file, so comparing bytes sorts them
: CLUSTER ( rec -- n ) DUP 7A + W@ SWAP 74 + W@ FAT32 @ AND 10 LSHIFT OR ;
: SIZE    ( rec -- n ) 7C + @ ;
: Z       ( z -- a u ) DUP BEGIN COUNT 0= UNTIL 1- OVER - ;
: BEFORE? ( rec rec -- f )
  BEGIN 2DUP C@ UPC SWAP C@ UPC OVER = AND WHILE 1+ SWAP 1+ SWAP REPEAT
  C@ UPC SWAP C@ UPC > ;

400000 CONSTANT BUF         \ the last file or directory read
111000 CONSTANT NAME        \ name being assembled
VARIABLE NAME>
: LOWER   DUP 41 5B WITHIN 20 AND + ;
: PART    ( a n -- ) \ append without blanks
  FOR COUNT DUP 20 > IF LOWER NAME> @ C! 1 NAME> +! ELSE DROP THEN NEXT DROP ;
: SHORT   ( entry -- ) \ 8.3 name
  NAME NAME> !  DUP 8 PART  8 +
  DUP C@ 20 > IF S" ." PART THEN  3 PART ;
: LONG    ( entry -- ) \ 13 UTF-16 characters, at 1.. E.. 1C..
  DUP C@ 3F AND 1- D * NAME +
  D FOR
    OVER D R@ - DUP 2* 1+ OVER 4 > 3 AND + SWAP A > 2 AND + + W@
    DUP FF > IF FFFF = 0= 3F AND THEN  OVER C! 1+
  NEXT 2DROP ;
