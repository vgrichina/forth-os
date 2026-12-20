\ files.fth: files by path, vendor/firmware/a420_pm4.fw, from partitions with ext4 or
\ FAT16 or FAT32, for reading. After ext4.fth.
HEX

\ --- FAT ---
VARIABLE FAT-AT   VARIABLE FAT-ROOT   VARIABLE FAT-ROOT#   VARIABLE FAT-DATA   \ sectors
VARIABLE FAT-BIG                   \ FAT32
: FAT?    ( -- f )
  0 SUPER 200 VOL-READ  SUPER 1FE + W@ AA55 =  SUPER B + W@ 200 = AND  SUPER 10 + C@ 1- 2 U< AND
  0= IF 0 EXIT THEN
  SUPER E + W@ DUP FAT-AT !
  SUPER 16 + W@ DUP 0= FAT-BIG ! ?DUP 0= IF SUPER 24 + @ THEN SUPER 10 + C@ * + DUP FAT-ROOT !
  SUPER 11 + W@ 4 RSHIFT DUP FAT-ROOT# ! + FAT-DATA !  -1 ;
: PER-CLUSTER ( -- sectors ) SUPER D + C@ ;
: LINKED-TO ( cluster -- next | 0 )
  2* FAT-BIG @ IF 2* THEN 1000 U/MOD 8 * FAT-AT @ + META-READ META +
  FAT-BIG @ IF @ FFFFFFF AND DUP FFFFFF7 ELSE W@ DUP FFF7 THEN 2 SWAP WITHIN AND ;
VARIABLE CLUSTER   VARIABLE RUN#
: FAT-RUN ( sector of the file -- sector n ) \ must be asked in order
  0= IF ID @ DUP CLUSTER ! 0= IF FAT-ROOT @ FAT-ROOT# @ EXIT THEN THEN
  CLUSTER @ ?DUP 0= IF 0 0 EXIT THEN
  DUP 2 - PER-CLUSTER * FAT-DATA @ + SWAP  0 RUN# !
  BEGIN PER-CLUSTER RUN# +!  DUP LINKED-TO DUP CLUSTER ! OVER 1+ = WHILE 1+ REPEAT
  DROP RUN# @ ;
\ Long names: 13 letters of UTF-16 per entry, at 1.. E.. 1C.., the last part first
100 BUFFER LETTERS
VARIABLE LONG?                     \ LETTERS has a long name
: PUT-LETTER ( c -- ) LETTERS FILE-NAME# @ FF MIN + C! 1 FILE-NAME# +! ;
: LONG-PART ( a -- )
  DUP C@ 40 AND IF LETTERS 100 ERASE  1 LONG? ! THEN
  DUP C@ 1F AND 1- D * FILE-NAME# !
  D FOR
    D R@ - DUP 2* 1+ OVER 4 > 3 AND + SWAP A > 2 AND + OVER + W@
    DUP 1- FFFE U< 0= IF DROP 0 THEN  DUP 7E > IF DROP 3F THEN PUT-LETTER
  NEXT DROP ;
: SHORT-PART ( a n -- )
  FOR COUNT DUP 20 > IF DUP 41 5B WITHIN 20 AND + PUT-LETTER ELSE DROP THEN NEXT DROP ;
: SHORT-NAME ( a -- )
  LETTERS 100 ERASE  0 FILE-NAME# !  DUP 8 SHORT-PART  8 +
  DUP C@ 20 > IF 2E PUT-LETTER THEN 3 SHORT-PART ;
: FAT-ENTRY ( a -- a' f )
  DUP 20 + SWAP
  DUP C@ DUP 0= SWAP E5 = OR IF DROP 0 LONG? ! 0 EXIT THEN
  DUP B + C@ 3F AND F = IF LONG-PART 0 EXIT THEN
  DUP B + C@ 8 AND IF DROP 0 LONG? ! 0 EXIT THEN
  LONG? @ 0= IF DUP SHORT-NAME THEN  0 LONG? !
  LETTERS DUP FILE-NAME ! 0 BEGIN DUP 100 < IF 2DUP + C@ ELSE 0 THEN WHILE 1+ REPEAT FILE-NAME# ! DROP
  DUP 1A + W@ OVER 14 + W@ FAT-BIG @ AND 10 LSHIFT OR ID !
  DUP 1C + @ SIZE !  B + C@ 10 AND IF 4 ELSE 8 THEN KIND !  -1 ;

\ --- either ---
VARIABLE EXT                       \ flag: the volume is ext4
400000 CONSTANT MOST               \ bytes in a directory; a FAT one does not tell
: OPEN-ENTRY ( -- ) EXT @ IF ID @ EXT-OPEN ELSE KIND @ 4 = IF MOST SIZE ! THEN THEN ;
: OPEN-ROOT ( -- )
  4 KIND !  EXT @ IF 2 ELSE FAT-BIG @ IF SUPER 2C + @ ELSE 0 THEN THEN ID !  OPEN-ENTRY ;
: FILE-RUN EXT @ IF EXT-RUN ELSE FAT-RUN THEN ;
VARIABLE INTO   VARIABLE UNREAD
: SLURP   ( a max -- n ) \ read what is open; n can be less if a FAT chain is short
  SIZE @ MIN DUP UNREAD !  SWAP INTO !  0      ( bytes sector )
  BEGIN UNREAD @ WHILE
    DUP FILE-RUN DUP 0= IF 2DROP DROP UNREAD @ - EXIT THEN
    >R INTO @ R@ 9 LSHIFT UNREAD @ MIN         ( bytes sector from a u )
    DUP INTO +!  DUP NEGATE UNREAD +!
    ROT ?DUP IF ROT ROT VOL-READ ELSE ERASE THEN  R> +
  REPEAT DROP ;
: EACH-FILE ( xt -- ) \ call it for each entry of the open directory
  HERE >R  R@ MOST SLURP R@ + DUP DP ! ALIGN   ( xt end )
  R@ BEGIN 2DUP > WHILE
    EXT @ IF EXT-ENTRY ELSE FAT-ENTRY THEN
    IF >R >R DUP >R EXECUTE R> R> R> THEN      \ it may open others
  REPEAT 2DROP DROP R> DP ! ;

VARIABLE LOOK-A   VARIABLE LOOK-U
10 BUFFER HIT                      \ flag, then ID, KIND, SIZE
: HIT?    ( -- )
  FILE-NAME# @ LOOK-U @ = IF FILE-NAME @ LOOK-A @ LOOK-U @ SAME? IF
    1 HIT !  ID @ HIT 4 + !  KIND @ HIT 8 + !  SIZE @ HIT C + ! THEN THEN ;
: ENTER   ( a u -- f ) \ open this one of the open directory
  KIND @ 4 = 0= IF 2DROP 0 EXIT THEN
  LOOK-U ! LOOK-A !  0 HIT !  ['] HIT? EACH-FILE
  HIT 4 + @ ID !  HIT 8 + @ KIND !  HIT C + @ SIZE !  HIT @ DUP IF OPEN-ENTRY THEN ;
\ Probe only the ext superblock. Do not disturb the active volume or META cache.
400 BUFFER UUID-SUPER
: EXT-ID ( first count -- a u | 0 0 )
  4 U< IF DROP 0 0 EXIT THEN
  2 + UUID-SUPER 400 DRIVE-READ
  UUID-SUPER 38 + W@ EF53 = IF UUID-SUPER 68 + DUP ID-ZERO? 0= IF
    0 UUID-STRING EXIT THEN DROP THEN 0 0 ;
VARIABLE UUID-HIT
: FIND-EXT ( a -- first count | 0 0 ) \ reject ambiguous cloned filesystems
  0 UUID-HIT ! GPT-COUNT FOR R@ 1- GPT-ENTRY ?DUP IF
    DUP PART-SPAN EXT-ID DUP IF
      >R >R OVER R> R> SAME? IF
        UUID-HIT @ IF R> DROP 2DROP 0 0 EXIT THEN DUP UUID-HIT !
      THEN
    ELSE 2DROP THEN DROP
  THEN NEXT DROP UUID-HIT @ ?DUP IF PART-SPAN ELSE 0 0 THEN ;
: VOLUME  ( a u -- f ) \ a partition; Android calls modem firmware
  2DUP S" firmware" ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF 2DROP S" modem" THEN
  2DUP S" UUID=" ID-PREFIX? IF DROP 5 + FIND-EXT ELSE PARTITION THEN
  DUP 0= IF NIP EXIT THEN  VOL# ! VOL !  -1 META# !
  EXT? DUP EXT ! IF -1 ELSE FAT? THEN DUP IF OPEN-ROOT THEN ;
: SPLIT   ( path u -- rest u name u ) \ at the first slash
  BEGIN DUP IF OVER C@ 2F = ELSE 0 THEN WHILE STEP REPEAT
  OVER >R BEGIN DUP IF OVER C@ 2F = 0= ELSE 0 THEN WHILE STEP REPEAT
  OVER R@ - R> SWAP ;
VARIABLE LINKS                     \ followed so far
400 BUFFER PATHS                   \ two paths made from links, in turns
: PATH    ( -- a ) LINKS @ 1 AND 200 * PATHS + ;
: LINK-TO ( -- a u ) \ the text of the open link; short ones are in the inode
  1 LINKS +!  SIZE @ 3C < IF INODE 28 + SIZE @ ELSE PATH 100 SLURP PATH SWAP THEN ;
: FOLLOW  ( rest u -- path u ) \ of links, only those that start with a slash
  LINK-TO >R PATH R@ MOVE  2F PATH R@ + C!
  100 MIN SWAP OVER PATH R@ + 1+ SWAP MOVE  PATH SWAP R> + 1+ ;
: OPEN-PATH ( path u -- f )
  SPLIT VOLUME 0= IF 2DROP 0 EXIT THEN
  BEGIN SPLIT DUP WHILE
    ENTER 0= IF 2DROP 0 EXIT THEN
    KIND @ A = IF FOLLOW  OVER C@ 2F =  LINKS @ 9 < AND IF RECURSE ELSE 2DROP 0 THEN EXIT THEN
  REPEAT 2DROP 2DROP -1 ;

\ --- lists ---
200 BUFFER UPTO   VARIABLE UPTO#   \ the directory being listed
: .ENTRY  ( -- )
  OPEN-ENTRY  SIZE @ KIND @ 8 = AND 9 U.R SPACE SPACE  UPTO UPTO# @ TYPE
  FILE-NAME @ FILE-NAME# @ TYPE  KIND @ 4 = IF 2F EMIT THEN
  KIND @ A = IF ."  -> " LINK-TO TYPE THEN CR ;
: DOTS?   ( -- f ) FILE-NAME @ C@ 2E = FILE-NAME# @ 3 < AND ;
VARIABLE DEEPER
: .TREE   ( -- )
  DOTS? IF EXIT THEN .ENTRY
  KIND @ 4 = UPTO# @ 100 < AND IF
    UPTO# @ >R  FILE-NAME @ UPTO R@ + FILE-NAME# @ MOVE  R@ FILE-NAME# @ + UPTO# !
    2F UPTO UPTO# @ + C! 1 UPTO# +!
    DEEPER @ EACH-FILE  R> UPTO# !
  THEN ;
' .TREE DEEPER !

\ --- for everybody ---
: EXT4-UUID ( label-or-partuuid u -- a u | 0 0 ) PARTITION EXT-ID ;
: FILE-SIZE ( path u -- n | -1 ) \ -1: there is no such file
  0 LINKS !  OPEN-PATH KIND @ 8 = AND IF SIZE @ ELSE -1 THEN ;
: LOAD-FILE ( path u a max -- n | -1 ) \ -1: no such file, or longer than max
  >R >R FILE-SIZE R> R>            ( n a max )
  ROT DUP 0< IF DROP 2DROP -1 EXIT THEN
  2DUP < IF DROP 2DROP -1 EXIT THEN
  DROP SLURP DUP SIZE @ = 0= IF S" damaged file" ERROR THEN ;
: FILES   ( path u -- ) \ list a directory
  0 LINKS !  0 UPTO# !  OPEN-PATH IF ['] .ENTRY EACH-FILE ELSE ." none" CR THEN ;
: ALL-FILES ( path u -- ) \ and those in its directories
  0 LINKS !  0 UPTO# !  OPEN-PATH IF ['] .TREE EACH-FILE ELSE ." none" CR THEN ;
BEFORE-EXT4 S" EXT4-UUID" FIND !
