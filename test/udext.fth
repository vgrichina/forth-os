\ Test images only. ramfat.js stores each file contiguously. Read the mock disk
\ directly from the FAT image so the normal GPT and ext4 reader see every byte.
DECIMAL
VARIABLE UX-BASE VARIABLE UX-SIZE
: UX-READ ( sector dst bytes -- )
  >R SWAP DUP UX-SIZE @ 512 / U< 0= IF S" bad sector" ERROR THEN
  512 * DUP UX-SIZE @ SWAP - R@ U< IF S" long read" ERROR THEN
  UX-BASE @ + SWAP R> MOVE ;
: UX-INIT
  S" mock.img" RESOLVE DUP 28 + @ UX-SIZE !
  CLUSTER 2 - CLUS# @ * DATA @ + 512 * DISK + UX-BASE !
  0 #PARTS ! ['] UX-READ DRIVE ! ;
9001 BUFFER UX-BYTES
: UX-PATH S" sample/media/sample/data.bin" ;
: UX-CHECK
  UX-PATH FILE-SIZE 9001 = 0= IF S" file size" ERROR THEN
  UX-PATH UX-BYTES 9000 LOAD-FILE -1 = 0= IF S" short buffer" ERROR THEN
  UX-PATH UX-BYTES 9001 LOAD-FILE 9001 = 0= IF S" file read" ERROR THEN
  9001 FOR 9001 R@ - DUP UX-BYTES + C@ SWAP 13 * 7 + 255 AND = 0= IF S" bytes" ERROR THEN NEXT
  S" sample/media/missing" FILE-SIZE -1 = 0= IF S" missing" ERROR THEN
  ." ext4 verified 9001 bytes" CR ;

\ Drop the cached synthetic GPT before returning to the previous drive.
: UX-WITH ( xt -- )
  DRIVE @ >R UX-INIT CATCH R> DRIVE ! 0 #PARTS ! THROW ;
: UX-TEST ['] UX-CHECK UX-WITH ;
