\ ext4.fth: the ext4 file system, for reading: 32-bit block numbers, files made of
\ extents. After emmc.fth, or any word ( sector a u -- ) in DRIVE; files.fth is next.
HEX
LATEST @ CONSTANT BEFORE-EXT4      \ files.fth hides all from here on, except a few

\ --- a volume: a partition of the drive ---
VARIABLE VOL   VARIABLE VOL#       \ first sector, sectors
: VOL-READ ( sector a u -- ) \ u bytes of the volume
  >R OVER VOL# @ SWAP U< IF S" beyond the partition" ERROR THEN
  OVER VOL# @ SWAP - R@ 9 RSHIFT R@ 1FF AND IF 1+ THEN U< IF S" beyond the partition" ERROR THEN
  SWAP VOL @ + SWAP R> DRIVE-READ ;
1000 BUFFER META                   \ the last piece of the volume's own tables
VARIABLE META#                     \ its sector, or -1
: META-READ ( sector -- )
  DUP META# @ = IF DROP EXIT THEN  -1 META# !
  DUP META OVER VOL# @ SWAP - 8 MIN 9 LSHIFT VOL-READ  META# ! ;

\ --- what is open, for either file system ---
VARIABLE ID                        \ ext4: number of the inode; FAT: first cluster
VARIABLE KIND                      \ 4 directory, 8 file, A link to another
VARIABLE SIZE                      \ in bytes
VARIABLE FILE-NAME   VARIABLE FILE-NAME#     \ of the directory entry just read

\ --- ext4 ---
400 BUFFER SUPER                   \ the first block of either file system
100 BUFFER INODE                   \ the open one
: EXT?    ( -- f ) \ is it one, without features that we do not know?
  2 SUPER 400 VOL-READ  SUPER 38 + W@ EF53 = 0= IF 0 EXIT THEN
  SUPER 60 + @ FFFFFD39 AND SUPER 18 + @ 2 > OR IF S" this kind of ext4" ERROR THEN -1 ;
: PER-BLOCK ( -- sectors ) 2 SUPER 18 + @ LSHIFT ;
: EXT-OPEN ( inode -- )
  DUP ID !  1- SUPER 28 + @ U/MOD ( index group )
  SUPER 60 + @ 80 AND IF SUPER FE + W@ ELSE 20 THEN *
  PER-BLOCK 9 LSHIFT U/MOD SUPER 14 + @ 1+ + PER-BLOCK * META-READ
  META + 8 + @ PER-BLOCK *         ( index table )
  SWAP SUPER 58 + W@ * 1000 U/MOD 8 * ROT + META-READ  META + INODE 100 MOVE
  INODE W@ C RSHIFT KIND !  INODE 4 + @ SIZE ! ;
VARIABLE WHERE                     \ block of the file
: ITS-ENTRY ( node -- entry | 0 ) \ the last that starts at WHERE or before
  DUP 2 + W@ 0 ROT ROT FOR C + DUP @ WHERE @ > 0= IF NIP DUP THEN NEXT DROP ;
\ Where a file's sector is, and how many follow it there. 0 n: n of zeros; 0 0: the end
: EXT-RUN ( sector of the file -- sector n )
  PER-BLOCK U/MOD NIP WHERE !
  INODE 20 + @ 80000 AND 0= IF S" no extents" ERROR THEN
  INODE 28 + BEGIN
    DUP W@ F30A = 0= IF S" bad extents" ERROR THEN
    DUP ITS-ENTRY SWAP 6 + W@      ( entry depth )
    OVER 0= IF 2DROP 0 PER-BLOCK EXIT THEN
  DUP WHILE DROP 4 + @ PER-BLOCK * META-READ META REPEAT DROP
  DUP 4 + W@ DUP 8000 > IF 8000 - 0 ELSE -1 THEN >R    \ above 8000: not written yet
  WHERE @ ROT DUP >R @ -           ( length passed )
  2DUP > 0= IF 2DROP R> R> 2DROP 0 PER-BLOCK EXIT THEN
  SWAP OVER - PER-BLOCK * SWAP R> 8 + @ + PER-BLOCK * R> AND SWAP ;
\ The next entry of a directory that is in memory. f: it is in use and now in ID ..
: EXT-ENTRY ( a -- a' f )
  DUP @ ID !  DUP 6 + C@ FILE-NAME# !  DUP 8 + FILE-NAME !
  DUP 7 + C@ DUP 1 = IF DROP 8 ELSE DUP 2 = IF DROP 4 ELSE 7 = A AND THEN THEN KIND !
  4 + DUP W@ 8 MAX + 4 -  ID @ 0= 0= ;
