\ write.fth: file writing for fat.fth, FAT16 and FAT32.
\   WRITE notes.txt any text      the rest of the text becomes the file
\   RM notes.txt
HEX
: 2SWAP   ROT >R ROT R> ;
: W!      ( n a -- ) 2DUP C! 1+ SWAP 8 RSHIFT SWAP C! ;
\ mov edx,ebx; pop eax; out dx,eax; pop ebx
CODE P! 89DA 58 EF 5B ;
: SECTOR! ( lba a -- )
  1 HOLD +!  SWAP 30 ATA  80 FOR DUP @ 1F0 P! 4 + NEXT DROP
  BEGIN 1F7 PC@ DUP 80 AND WHILE DROP REPEAT 21 AND IF S" DISK" ERROR THEN  RELEASE ;
: CHAIN!  ( cluster a -- ) \ CHAIN, but writing; never leave IO set
  ['] SECTOR! IO ! ['] CHAIN CATCH ['] SECTOR IO ! THROW DROP ;

\ --- clusters ---
: LINK!   ( value cluster -- ) \ in every copy of the FAT
  DUP LINK DROP  2* FAT32 @ IF 2* THEN 1FF AND SEC +
  FAT32 @ IF DUP @ F0000000 AND ROT FFFFFFF AND OR SWAP ! ELSE W! THEN
  ROOT @ FAT @ - FATS @ /
  FATS @ FOR DUP R@ 1- * CACHED @ + SEC SECTOR! NEXT DROP ;
VARIABLE HINT  2 HINT !     \ no free cluster below this
: FREE    ( -- cluster )
  BEGIN HINT @ DUP LIMIT @ < 0= IF S" DISK FULL" ERROR THEN
    1 HINT +!  DUP LINK WHILE DROP REPEAT ;
: ALLOC   ( n -- cluster ) \ chain of n, built from its end; 0 if n is 0
  DUP IF FFFFFFF SWAP FOR FREE SWAP OVER LINK! NEXT THEN ;
: UNLINK  ( cluster -- )
  BEGIN DUP LIVE? WHILE DUP LINK 0 ROT LINK! REPEAT DROP 2 HINT ! ;

\ --- the directory in BUF, as EACH left it ---
: UNLIST  ( entry -- ) \ free its clusters and close the gap
  DUP CLUSTER UNLINK  DUP 20 + SWAP
  BEGIN DUP BUF > IF DUP 15 - C@ F = ELSE 0 THEN WHILE 20 - REPEAT
  2DUP - >R  OVER DIR-END @ SWAP - MOVE  DIR-END @ R@ - R> ERASE ;
: GROW    \ one more cluster
  WD @ ?DUP 0= IF ROOTC @ THEN  ?DUP 0= IF S" DIRECTORY FULL" ERROR THEN
  BEGIN DUP LINK DUP LIVE? WHILE NIP REPEAT DROP  1 ALLOC SWAP LINK!
  DIR-END @ CLUS# @ 200 * ERASE ;
VARIABLE DIRTY              \ a directory has changed: the commander looks again
: SAVE-DIR WD @ BUF CHAIN!  1 DIRTY ! ;

\ --- new entries: a long name, plus a hash of it as the 8.3 name ---
20 BUFFER ENT
VARIABLE LEN                \ of the name in NAME
VARIABLE SUM
VARIABLE ENTRY>                \ where entries go
: ALIAS
  0 LEN @ FOR 21 * NAME LEN @ R@ - + C@ UPC + NEXT
  8 FOR DUP F AND DUP A < IF 30 ELSE 37 THEN + ENT R@ + 1- C! 4 RSHIFT NEXT
  DROP  20202020 ENT 8 + !  \ blank extension, "archive" attribute
  0 B FOR DUP 1 AND 7 LSHIFT SWAP 1 RSHIFT + ENT B R@ - + C@ + FF AND NEXT
  SUM ! ;
: RTC     ( reg -- n ) 70 PC! 71 PC@ 10 U/MOD A * + ;
: STAMP
  4 RTC 6 LSHIFT 2 RTC OR 5 LSHIFT ENT 16 + W!
  9 RTC 14 + 4 LSHIFT 8 RTC OR 5 LSHIFT 7 RTC OR ENT 18 + W! ;
: UCHAR   ( i -- utf16 ) \ the name, a 0, then FFFF
  LEN @ - DUP 0< IF LEN @ + NAME + C@ ELSE IF FFFF ELSE 0 THEN THEN ;
: LONG,   ( sequence -- )
  DUP ENTRY> @ C!  3F AND 1- D *
  D FOR D R@ - 2DUP + UCHAR SWAP UCS ENTRY> @ + W! NEXT DROP
  F ENTRY> @ B + W!  SUM @ ENTRY> @ D + C!  0 ENTRY> @ 1A + W!  20 ENTRY> +! ;
: PARTS   ( -- n ) LEN @ C + D / ;
: RESERVE \ find room for the entries at the end
  BUF BEGIN DUP C@ WHILE 20 + REPEAT DUP ENTRY> !
  PARTS 1+ 20 * + DIR-END @ > IF GROW THEN ;
: ENTRY,
  PARTS DUP 40 OR LONG,  1- FOR R@ LONG, NEXT  ENT ENTRY> @ 20 MOVE ;

\ --- files ---
: TARGET  ( path u -- name u entry|0 ) \ refuses ROM and directories
  PARENT WD @ 0< IF S" READ ONLY" ERROR THEN
  DUP 1- 5E U< 0= IF S" BAD NAME" ERROR THEN
  2DUP FOUND DUP IF DUP B + C@ 11 AND IF S" READ ONLY" ERROR THEN THEN ;
: STORE    ( a u path u -- ) \ the data must not be at BUF
  TARGET ?DUP IF UNLIST THEN
  DUP LEN ! NAME 400 ERASE NAME SWAP MOVE
  ENT 20 ERASE ALIAS STAMP RESERVE
  DUP ENT 1C + !
  CLUS# @ 200 * DUP >R + 1- R> / ALLOC
  DUP ENT 1A + W!  DUP 10 RSHIFT ENT 14 + W!
  ?DUP IF SWAP CHAIN! ELSE DROP THEN
  ENTRY, SAVE-DIR ;
: WRITE-FILE ( a u path u -- ) ['] STORE SAFELY ;  \ Ctrl-C waits
: WRITE
  PARSE-NAME  ADV SRC @ >IN @ +  SRC# @ >IN @ - 0 MAX  SRC# @ >IN !
  2SWAP WRITE-FILE ;
: DISCARD ( path u -- )
  TARGET ?DUP 0= IF ERROR THEN UNLIST 2DROP SAVE-DIR ;
: RM      PARSE-NAME ['] DISCARD SAFELY ;
DECIMAL
