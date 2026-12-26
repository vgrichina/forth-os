\ store.fth: large files, as models for speech, in one piece each in memory, and used where they lie. 190 MB
\ beside the disk, from physical 34000000 to the last block of the first GB. See STORAGE.md.
\   MODELS               what is here       REMOVE name   makes room
\   S" name" MODEL       ( -- a n | 0 0 )   only what has the checksum it should have
\ tools/put.js brings them over USB, web/models.fth over the network. Both do: NEW-MODEL, the bytes, NEW-DONE.
\ Nothing here writes to the phone's storage. sha.fth comes before, parts of web/crypto.fth.
HEX
\   0 and 100000   two headers of 1000. The valid one with the higher number counts, so a change is whole or is not
\         0 FWST, 1, its number, how many entries, CRC-32 of the header with 0 here;  80  entries of 80 each
\         entry: 0 name, 20 version, 30 languages, 40 kind, 50 SHA-256, 70 start, size, 0, 0. The first 50 are as
\         at 30 in the files of tools/weights.js
\   10000          a directory of them for the commander
\   200000         the files, each from a multiple of 100000
DISK-HOME 4000000 + CONSTANT HALL   BE00000 CONSTANT HALL#
: ?HALL    ( -- ) DISK 0= IF S" no disk, so its place is not mapped" ERROR THEN ;  ?HALL      \ ramdisk.fth maps both
: SHA-ON   ( -- ) CPU-HAS F000 AND IF ['] FAST-SHA 'BLOCKS256 ! THEN ;  SHA-ON

\ As FLUSH and CRC32 of emmc.fth: that part may have failed, and its FLUSH is hidden later, then phone.fth has another
CODE TO-RAM B84046E1 8B010281 D50B7E21 91010021 710102D6 54FFFFA8 D5033F9F B84046F6 ;
CODE CRC-ON 28C102E1 8B010281 710022D6 54000083 F8408422 9AC24C00 17FFFFFC 310022D6 540000A0 38401422 1AC24000 710006D6 17FFFFFC 2A0003F6 ;
: CRC32   ( a u -- n ) >R >R -1 R> R> CRC-ON -1 XOR ;

\ --- headers ---
CREATE NO-HEAD 80 ALLOT   NO-HEAD 80 ERASE
CREATE EDIT 1000 ALLOT
: HEAD-SUM ( a -- crc ) DUP 10 + @ >R 0 OVER 10 + !  DUP 1000 CRC32  R> ROT 10 + ! ;
: GOOD?    ( a -- f ) DUP @ 54535746 =  OVER 4 + @ 1 = AND  OVER C + @ 20 U< AND  IF DUP HEAD-SUM SWAP 10 + @ = ELSE DROP 0 THEN ;
VARIABLE HEAD                      \ the one that counts
: FIND-HEAD ( -- )
  HALL GOOD?  HALL 100000 + GOOD?  2DUP AND IF 2DROP HALL 8 + @ HALL 100008 + @ - 0< 0= DUP 0= THEN
  IF DROP HALL 100000 + ELSE IF HALL ELSE NO-HEAD THEN THEN HEAD ! ;
: #MODELS  ( -- n ) HEAD @ C + @ ;
: ITEM     ( i -- entry ) 80 * HEAD @ 80 + + ;
: START    ( entry -- offset ) 70 + @ ;
: LONG     ( entry -- bytes ) 74 + @ ;
: TEXT     ( a most -- a u ) 0 BEGIN 2DUP > IF >R OVER R@ + C@ R> SWAP ELSE 0 THEN WHILE 1+ REPEAT NIP ;
: CALLED?  ( a u entry -- f ) 20 TEXT ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: FIND-ITEM ( a u -- entry | 0 )
  #MODELS FOR 2DUP R@ 1- ITEM CALLED? IF 2DROP R> 1- ITEM EXIT THEN NEXT 2DROP 0 ;

\ --- its directory: EXTRA-ROOT of fat.fth hangs it into the root. Long names, as a model's is no 8.3 ---
HALL 10000 + CONSTANT SHELF        \ 10000, as CHAIN takes so much
CREATE IN-ROOT 20 ALLOT
VARIABLE AT-ENTRY
: ENTRY-IS ( size cluster attributes -- )
  AT-ENTRY @ B + C!  DUP AT-ENTRY @ 1A + C!  DUP 8 RSHIFT AT-ENTRY @ 1B + C!  DUP 10 RSHIFT AT-ENTRY @ 14 + C!  18 RSHIFT AT-ENTRY @ 15 + C!
  AT-ENTRY @ 1C + !  20 AT-ENTRY +! ;
: LONG-NAME ( a u -- )
  DUP C + D / DUP 40 OR SWAP FOR            ( a u mark )
    R@ OR AT-ENTRY @ C!  F AT-ENTRY @ B + C!
    D FOR R@ 1- R> R@ SWAP >R 1- D * + 2DUP > IF >R OVER R> + C@ ELSE DROP 0 THEN
      R@ 1- UCS AT-ENTRY @ + C! NEXT
    20 AT-ENTRY +!  0 NEXT DROP 2DROP ;
: SHORT-IS ( a -- ) AT-ENTRY @ B MOVE ;
: FILL-SHELF ( -- )
  SHELF 10000 ERASE  SHELF AT-ENTRY !  S" ..         " DROP SHORT-IS 0 0 10 ENTRY-IS
  #MODELS FOR R@ 1- ITEM  DUP 20 TEXT LONG-NAME  S" MODEL      " DROP SHORT-IS
    DUP LONG SWAP START HALL + 80000000 OR 1 ENTRY-IS NEXT ;

\ --- checking ---
BE BUFFER TRIED                    \ for each place: 1 its sum was right, 2 it was wrong. Forgotten at a restart
CREATE SUM 20 ALLOT
: SUM-IT   ( a u -- ) \ into SUM
  SHA256-START BEGIN DUP WHILE PET 2DUP 100000 MIN SHA256-ADD  DUP 100000 MIN >R R@ - SWAP R> + SWAP REPEAT 2DROP  SUM SHA256-END ;
: MARK     ( entry -- a ) START 14 RSHIFT TRIED + ;
: SOUND?   ( entry -- f )
  DUP MARK C@ ?DUP 0= IF DUP START HALL + OVER LONG SUM-IT  SUM OVER 50 + 20 SAME? IF 1 ELSE 2 THEN  2DUP SWAP MARK C! THEN
  1 = NIP ;

\ --- a new one ---
VARIABLE NEW-AT   0 NEW-AT !       \ where, or 0: none is on its way
CREATE NEW-ITEM 80 ALLOT   NEW-ITEM 80 ERASE
VARIABLE NEW-GOT                   \ bytes that are here, if they come in order
: WANTED   ( -- a u ) NEW-AT @ ?DUP 0= IF S" NEW-MODEL first" ERROR THEN HALL +  NEW-ITEM LONG ;
: UP-MB    ( n -- n ) FFFFF + -100000 AND ;
: IN-WAY   ( size start -- entry | 0 ) \ of what is there. 200 more: USB brings whole packets
  #MODELS FOR R@ 1- ITEM >R  2DUP + 200 + R@ START >  OVER R@ START R@ LONG + < AND IF 2DROP R> R> DROP EXIT THEN R> DROP NEXT 2DROP 0 ;
: GAP      ( size -- start | 0 )
  DUP HALL# U< 0= IF DROP 0 EXIT THEN
  200000 BEGIN 2DUP IN-WAY ?DUP WHILE NIP DUP START SWAP LONG + UP-MB REPEAT  ( size start )
  SWAP OVER + 200 + HALL# > IF DROP 0 THEN ;
: LETTERS  ( a u -- ) \ all allowed in a name?
  DUP 1- 1F U< 0= IF S" 1 to 31 letters for a name" ERROR THEN
  FOR COUNT DUP 21 7F WITHIN OVER 2E = 0= AND OVER 2F = 0= AND SWAP 5C = 0= AND 0= IF S" a letter that no name may have" ERROR THEN NEXT DROP ;
: HEX-SUM  ( a u to -- ) \ 64 digits
  SWAP 40 = 0= IF S" 64 digits for a sum" ERROR THEN
  20 FOR >R 0 2 FOR OVER C@ DUP 39 > IF 20 OR 57 - ELSE 30 - THEN DUP 10 U< 0= IF S" no digit of a sum" ERROR THEN
    SWAP 4 LSHIFT OR SWAP 1+ SWAP NEXT R@ C! R> 1+ NEXT 2DROP ;
CREATE TRY-ITEM 80 ALLOT
: WRITE-HEAD ( -- ) \ EDIT becomes the one that counts
  54535746 EDIT !  1 EDIT 4 + !  1 EDIT 8 + +!  EDIT HEAD-SUM EDIT 10 + !
  EDIT  HEAD @ HALL = 100000 AND HALL +  DUP >R 1000 MOVE  R> 1000 TO-RAM  FIND-HEAD FILL-SHELF ;
: EDIT-HEAD ( -- ) EDIT 1000 ERASE  HEAD @ EDIT HEAD @ NO-HEAD = IF 80 ELSE 1000 THEN MOVE ;
: DROP-ITEM ( entry -- ) \ from EDIT: the last one takes its place
  HEAD @ - EDIT +  -1 EDIT C + +!  EDIT 80 + EDIT C + @ 80 * +  SWAP OVER >R 80 MOVE  R> 80 ERASE ;
: TIMED    ( ticks -- f ) TICKS SWAP - HZ 2* U< LINKED @ 0= 0= AND ;

\ --- over USB: 20000 bytes at a time straight to their place, while whatever runs waits ---
: LISTEN-FOR ( a n -- ) \ as QUEUE, but whole packets and to any address
  1FF + -200 AND DMA 28 + !  ORIGIN + DMA 20 + !  0 DMA 24 + !  C13 DMA 2C + !  DSB
  0 DMA 20 + ORIGIN + 6 2 COMMAND 10 RSHIFT 7F AND 80 OR 2 ACTIVE? ! ;
: STRAIGHT ( a n -- ok? ) \ a short packet in between ends a transfer: then the next one
  BEGIN DUP WHILE 2DUP LISTEN-FOR
    TICKS BEGIN POLL 2 ACTIVE? @ WHILE DUP TIMED 0= IF 2DROP DROP 2 CANCEL 0 EXIT THEN REPEAT DROP
    DUP 1FF + -200 AND 2 LEFT - OVER MIN  DUP >R - SWAP R> + SWAP REPEAT 2DROP -1 ;
: BYTES-IN ( a n crc -- ) \ a: a multiple of 40. Says # when they may come
  >R  1 ASKING !  2 CANCEL  0 GOT !  7FFFFFFF TAKEN !         \ so FLOW asks for no text meanwhile
  2DUP 200 + TO-RAM  23 EMIT  2DUP STRAIGHT  0 GOT ! 0 TAKEN !
  >R 2DUP 200 + TO-RAM CRC32 R> SWAP R> = AND 0= IF USB-IGNORE THEN  0 ASKING ! ;

\ --- text for the commander's F3 ---
400 BUFFER TALE   VARIABLE TALE#
: T+       ( a u -- ) TALE TALE# @ + SWAP DUP TALE# +! MOVE ;
: T1+      ( c -- ) TALE TALE# @ + C! 1 TALE# +! ;
: TN+      ( n -- ) A U/MOD ?DUP IF RECURSE THEN 30 + T1+ ;
: TX+      ( n -- ) DUP 9 > 27 AND + 30 + T1+ ;
: TLINE    ( a u name u -- ) T+ S" : " T+ T+ A T1+ ;
: TELL     ( directory's entry -- a u )
  CLUSTER 7FFFFFFF AND HALL -  0 TALE# !
  #MODELS FOR R@ 1- ITEM 2DUP START = IF
    DUP 20 TEXT S" Model" TLINE  DUP 40 + 10 TEXT S" Kind" TLINE  DUP 30 + 10 TEXT S" Languages" TLINE  DUP 20 + 10 TEXT S" Version" TLINE
    S" Bytes: " T+ DUP LONG TN+ A T1+  S" SHA-256: " T+
    20 FOR DUP 70 + R@ - C@ DUP 4 RSHIFT TX+ F AND TX+ NEXT A T1+
    DUP MARK C@ DUP 0= IF S" Not checked since the phone has started" ELSE DUP 1 = IF S" Checked" ELSE S" DAMAGED" THEN THEN T+ DROP A T1+
  THEN DROP NEXT DROP  TALE TALE# @ ;

\ --- for everybody ---
: MODELS   ( -- )
  BASE @ DECIMAL  #MODELS DUP 0= IF ." none" CR THEN
  FOR R@ 1- ITEM DUP 20 TEXT DUP >R TYPE 20 R> - SPACES  DUP LONG 400 / 9 U.R ."  KB  "
    DUP 40 + 10 TEXT TYPE SPACE DUP 30 + 10 TEXT TYPE  MARK C@ 2 = IF ."  DAMAGED" THEN CR NEXT  BASE ! ;
: MODEL    ( a u -- a n | 0 0 ) \ the first time since a restart it is checked
  FIND-ITEM DUP IF DUP SOUND? IF DUP START HALL + SWAP LONG ELSE DROP 0 0 THEN ELSE 0 THEN ;
: FORGET-MODEL ( a u -- ) \ programs that use it must have ended
  2DUP FIND-ITEM ?DUP 0= IF ERROR THEN NIP NIP  EDIT-HEAD DROP-ITEM WRITE-HEAD ;
: KEPT?    ( name u sum u -- f ) \ with this sum?
  SUM HEX-SUM FIND-ITEM DUP IF 50 + SUM 20 SAME? THEN ;
: REMOVE   ( "name" -- ) PARSE-NAME FORGET-MODEL ;
: NEW-MODEL ( name u size sum u -- ) \ the sum in 64 digits. The same one again goes on where it was
  TRY-ITEM 80 ERASE  TRY-ITEM 50 + HEX-SUM  TRY-ITEM 74 + !  2DUP LETTERS TRY-ITEM SWAP MOVE
  NEW-AT @ IF TRY-ITEM NEW-ITEM 20 SAME?  TRY-ITEM 50 + NEW-ITEM 50 + 20 SAME? AND  TRY-ITEM LONG NEW-ITEM LONG = AND IF EXIT THEN THEN
  0 NEW-AT !  0 NEW-GOT !  TRY-ITEM LONG 1 < IF S" it is empty" ERROR THEN
  TRY-ITEM LONG GAP ?DUP 0= IF S" the store is full, REMOVE something" ERROR THEN  DUP TRY-ITEM 70 + !  TRY-ITEM NEW-ITEM 80 MOVE  NEW-AT ! ;
: NEW-ABOUT ( version u languages u kind u -- ) 3 FOR NEW-ITEM 10 + R@ 10 * + DUP 10 ERASE SWAP 10 MIN MOVE NEXT ;
: NEW-SIZE ( -- n ) WANTED NIP ;
: NEW-HAS  ( -- n ) NEW-GOT @ ;     \ so many are here
: NEW-OVER ( -- ) 0 NEW-GOT ! ;     \ they come from the start again
: NEW-ADD  ( a u -- ) \ the next bytes
  DUP WANTED NIP NEW-GOT @ - > IF S" more than it should be" ERROR THEN  WANTED DROP NEW-GOT @ +  SWAP DUP NEW-GOT +! MOVE ;
: NEW-PIECE ( n crc -- ) \ the n-th 20000 bytes over USB
  >R 11 LSHIFT WANTED  ROT 2DUP SWAP U< 0= IF S" no such piece" ERROR THEN  DUP >R - 20000 MIN SWAP R> + SWAP R> BYTES-IN ;
: NEW-SUMS ( -- ) \ of what is there now, for tools/put.js: it sends what differs
  BASE @ HEX WANTED BEGIN DUP WHILE PET 2DUP 20000 MIN CRC32 U. DUP 20000 MIN >R R@ - SWAP R> + SWAP REPEAT 2DROP BASE ! ;
: NEW-DONE ( -- ) \ all bytes are there: only with the right sum it gets its name, and takes the place of an older one
  WANTED SUM-IT  SUM NEW-ITEM 50 + 20 SAME? 0= IF 0 NEW-GOT ! S" the checksum is wrong, it is not kept" ERROR THEN
  WANTED TO-RAM                     \ into memory itself: perhaps that survives a restart
  HALL NEW-AT @ + DUP @ 53545746 = IF 50 + NEW-ITEM 20 + 30 MOVE ELSE DROP THEN
  EDIT-HEAD  NEW-ITEM 20 TEXT FIND-ITEM ?DUP IF DROP-ITEM THEN
  EDIT C + @ 1F < 0= IF S" 31 models are the most" ERROR THEN
  NEW-ITEM  EDIT 80 + EDIT C + @ 80 * +  80 MOVE  1 EDIT C + +!  1 NEW-ITEM MARK C!  WRITE-HEAD  0 NEW-AT ! ;

TRIED BE ERASE  FIND-HEAD FILL-SHELF
IN-ROOT 20 ERASE  IN-ROOT AT-ENTRY !  S" STORE      " DROP SHORT-IS  0 SHELF 80000000 OR 10 ENTRY-IS
IN-ROOT EXTRA-ROOT !  ' TELL EXTRA-ROOT 4 + !
S" MODELS" FIND !  -1 SEEN !       \ the words before it are hidden, also from the faster FIND
