\ fat.fth: ATA disk (primary master, polled) and reading FAT16/FAT32.

\ --- disk ---
: DISK?   ( -- f ) E0 1F6 PC! 1F7 PC@ C0 AND 40 = ;
: DRQ     BEGIN 1F7 PC@ DUP 21 AND IF S" DISK" ERROR THEN 88 AND 8 = UNTIL ;
: ATA     ( lba command -- ) \ start a one sector transfer
  SWAP 1 1F2 PC!  DUP 1F3 PC!  DUP 8 RSHIFT 1F4 PC!  DUP 10 RSHIFT 1F5 PC!
  18 RSHIFT E0 OR 1F6 PC!  1F7 PC!  DRQ ;
: SECTOR  ( lba a -- )
  1 HOLD +!  SWAP 20 ATA  80 FOR 1F0 P@ OVER ! 4 + NEXT DROP  RELEASE ;
VARIABLE IO  ' SECTOR IO !  \ write.fth swaps this to turn reads into writes
: SECTORS ( lba a n -- a' )
  FOR 2DUP IO @ EXECUTE 200 + SWAP 1+ SWAP NEXT NIP ;

\ --- volume ---
110000 CONSTANT SEC         \ sector buffer, above the stacks
VARIABLE CACHED             \ FAT sector now in SEC
VARIABLE FAT32              \ flag
VARIABLE FAT   VARIABLE ROOT   VARIABLE ROOT#   VARIABLE DATA   \ in sectors
VARIABLE CLUS# VARIABLE ROOTC  \ sectors per cluster, FAT32 root cluster
VARIABLE FATS  VARIABLE LIMIT  \ copies of the FAT, last cluster + 1
: MOUNT
  0 DUP SEC SECTOR
  SEC C@ EB = 0= IF DROP SEC 1C6 + @ DUP SEC SECTOR THEN  \ first partition
  SEC B + W@ 200 = 0=  SEC 3A + C@ 32 = OR IF S" FAT16/32" ERROR THEN
  DUP SEC 13 + W@ ?DUP 0= IF SEC 20 + @ THEN + LIMIT !    \ end sector
  SEC E + W@ +  DUP FAT !  SEC 10 + C@ FATS !
  SEC 16 + W@  DUP 0= FAT32 !  ?DUP 0= IF SEC 24 + @ THEN
  SEC 10 + C@ * +  DUP ROOT !
  SEC 11 + W@ 4 RSHIFT  DUP ROOT# !  + DATA !
  SEC D + C@ CLUS# !  LIMIT @ DATA @ - CLUS# @ / 2 + LIMIT !
  SEC 2C + @ FAT32 @ AND ROOTC !  0 CACHED ! ;
: LINK    ( cluster -- next )
  2* FAT32 @ IF 2* THEN  200 U/MOD FAT @ +
  DUP CACHED @ = IF DROP ELSE 0 CACHED ! DUP SEC SECTOR CACHED ! THEN
  SEC + FAT32 @ IF @ FFFFFFF AND ELSE W@ THEN ;
: LIVE?   ( cluster -- f ) 2 FAT32 @ IF FFFFFF0 ELSE FFF0 THEN WITHIN ;
\ Clusters with the top bit set are 64 KB of the boot image: the ROM files
: CHAIN   ( cluster a -- end ) \ read a whole file or directory; 0 = root
  OVER 0< IF SWAP 7FFFFFFF AND OVER 10000 MOVE 10000 + EXIT THEN
  SWAP ?DUP 0= IF ROOTC @ THEN
  ?DUP 0= IF ROOT @ SWAP ROOT# @ SECTORS EXIT THEN
  BEGIN DUP LIVE? WHILE
    SWAP OVER 2 - CLUS# @ * DATA @ + SWAP CLUS# @ SECTORS SWAP LINK
  REPEAT DROP ;

\ --- directory entries ---
VARIABLE BUF>  400000 BUF> !
: BUF     BUF> @ ;          \ where the next file or directory goes
: CLUSTER ( entry -- n ) DUP 1A + W@ SWAP 14 + W@ 10 LSHIFT OR ;
: Z       ( z -- a u ) DUP BEGIN COUNT 0= UNTIL 1- OVER - ;
111000 CONSTANT NAME        \ name being assembled
VARIABLE NAME>
: LOWER   DUP 41 5B WITHIN 20 AND + ;
: PART    ( a n -- ) \ append without blanks
  FOR COUNT DUP 20 > IF LOWER NAME> @ C! 1 NAME> +! ELSE DROP THEN NEXT DROP ;
: SHORT   ( entry -- ) \ 8.3 name
  NAME NAME> !  DUP 8 PART  8 +
  DUP C@ 20 > IF S" ." PART THEN  3 PART ;
: UCS     ( i -- offset ) \ of character i in a long name entry
  DUP 2* 1+ OVER 4 > 3 AND + SWAP A > 2 AND + ;
: LONG    ( entry -- ) \ 13 UTF-16 characters, at 1.. E.. 1C..
  DUP C@ 3F AND 1- D * NAME +
  D FOR
    OVER D R@ - UCS + W@
    DUP FF > IF FFFF = 0= 3F AND THEN  OVER C! 1+
  NEXT 2DROP ;
VARIABLE VISIT
VARIABLE DIR-END            \ of the directory EACH read into BUF
: NAMED   ( entry -- )
  NAME C@ 0= IF DUP SHORT THEN  VISIT @ EXECUTE  NAME 400 ERASE ;
: EACH    ( cluster xt -- ) \ call xt ( entry -- ) with NAME set
  VISIT ! NAME 400 ERASE
  DUP 0= IF ROM NAMED THEN  BUF CHAIN DUP DIR-END ! 0 SWAP !
  BUF BEGIN DUP C@ WHILE
    DUP C@ E5 = 0= IF
      DUP B + C@ DUP F = IF DROP DUP LONG ELSE
        8 AND IF NAME 400 ERASE ELSE DUP NAMED THEN
      THEN
    THEN 20 +
  REPEAT DROP ;

\ --- files by path: sys/nc.fth, ../x.fth, /rom/boot.fth ---
VARIABLE CWD                \ cluster that relative paths start from
VARIABLE WD   VARIABLE WANT   VARIABLE WANT#   VARIABLE HIT
: MATCH   ( entry -- )
  NAME Z WANT# @ = IF WANT @ WANT# @ SAME? IF DUP HIT ! THEN ELSE DROP THEN DROP ;
: FOUND   ( a u -- entry | 0 ) \ in directory WD
  WANT# ! WANT ! 0 HIT !  WD @ ['] MATCH EACH  HIT @ ;
: LOOKUP  ( a u -- entry )
  FOUND DUP 0= IF WANT @ WANT# @ ERROR THEN ;
: PARENT  ( path u -- name u ) \ and set WD to its directory
  CWD @ WD !
  BEGIN 2DUP BEGIN DUP IF OVER C@ 2F = 0= ELSE 0 THEN WHILE STEP REPEAT
  DUP WHILE                 \ ( path rest ) rest starts at the slash
    ROT OVER - >R ROT R>  DUP IF LOOKUP CLUSTER ELSE 2DROP 0 THEN WD !  STEP
  REPEAT 2DROP ;
: RESOLVE ( path u -- entry ) PARENT LOOKUP ;
: FETCH   ( entry -- a u ) \ read a file into BUF
  DUP 1C + @ DUP 400000 > OVER 0< OR IF S" TOO BIG" ERROR THEN
  DUP IF SWAP CLUSTER BUF CHAIN DROP ELSE NIP THEN BUF SWAP ;
: EVAL    ( a u -- ) \ evaluate text that may itself be in BUF
  BUF >R DUP BUF> +!  ['] EVALUATE CATCH  R> BUF> ! THROW ;
: INCLUDED ( a u -- ) RESOLVE FETCH EVAL ;
: INCLUDE  PARSE-NAME INCLUDED ;

\ --- a system saved by sys/save.fth: an image like this one, up to HERE ---
\ mov edx,ecx; mov ecx,ebx; pop esi; add esi,edi; push edi; rep movsb;
\ pop edi; mov eax,[edi+4]; mov [ebp],eax; jmp edx   ( a u -- )
CODE BECOME 89CA 89D9 5E 01FE 57 F3A4 5F 8B4704 894500 FFE2 ;
: ?RESUME \ replace ourselves with it, if there is one
  S" sys/system.img" PARENT FOUND ?DUP IF
    FETCH  OVER @ 48545246 =  >R OVER 8 + @ OVER = R> AND   \ FRTH, size
    0= IF S" system.img" ERROR THEN
    OVER 18 + 18 SWAP 8 MOVE            \ keep what the VM found
    DI UNGUARD  ['] BECOME SEC 40 MOVE  SEC EXECUTE \ from a copy, as we get overwritten
  THEN ;

\ Everything else is on the disk
: ESC?    ( -- f ) \ pressed within a second?
  0 3E8 FOR INKEY 1B = OR DUP 0= IF 1 MS THEN NEXT ;
: START
  MOUNT ." Esc: ROM only" CR
  ESC? IF SEAL ." INCLUDE sys/init.fth loads the rest" CR EXIT THEN
  ?RESUME S" sys/init.fth" INCLUDED ;
: MAIN    ." forth-os x86" CR DISK? IF START ELSE SEAL THEN DECIMAL QUIT ;
MAIN
