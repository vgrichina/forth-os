\ emmc.fth: Nexus 5X: the flash storage, for reading only. An eMMC chip on Qualcomm's
\ version of a standard SD host controller (SDHCI). Then GPT partitions by label or GUID.
\ All commands go through MMC, which knows no command that writes or erases.
HEX
LATEST @                           \ all from here to MMC-READ gets hidden: names are short

F9824900 PHYS CONSTANT SDC
: SDC@    SDC + @ ;
: SDC!    SDC + ! ;
VARIABLE BITS   VARIABLE WANTED
: AWAIT   ( mask value a -- f ) \ until these bits have that value, a second at most
  SWAP WANTED ! SWAP BITS !  TICKS
  BEGIN OVER @ BITS @ AND WANTED @ = IF 2DROP -1 EXIT THEN
  TICKS OVER - HZ U< 0= UNTIL 2DROP 0 ;

\ --- commands ---
VARIABLE AWAKE                     \ the card is set up
: CLEAR   ( -- ) 2C SDC@ 6000000 OR 2C SDC!  6000000 0 2C SDC + AWAIT DROP ;
: ?MMC    ( f -- )
  0= IF 0 AWAKE ! ." command " C SDC@ 18 RSHIFT U. ." status " 30 SDC@ U. CLEAR
    S" eMMC" ERROR THEN ;
\ What we may send, as the controller wants it: number * 100 + kind of answer + 20 if
\ data follows. 0 reset, 1 power up, 2 and 3 identify, 6 set, 7 select, 8 what it can do,
\ C stop, D status, 11 read a block, 12 read blocks
CREATE READS 0 , 102 , 209 , 31A , 61B , 71A , 83A , C1B , D1A , 113A , 123A ,
: KNOWN?  ( command -- f ) 0 B FOR OVER READS R@ 1- 4 * + @ = OR NEXT NIP ;
: HARMLESS? ( argument command -- f )
  DUP KNOWN? 0= IF 2DROP 0 EXIT THEN
  DUP 0= IF DROP 0= EXIT THEN
  61B = 0= IF DROP -1 EXIT THEN    \ 6 may set only bus width B7, timing B9, power class BB:
  DUP FF0000FF AND 3000000 =       \ the card forgets them without power
  SWAP 10 RSHIFT FF AND DUP B7 BC WITHIN AND 1 AND 0= 0= AND ;
VARIABLE MODE                      \ of a transfer; 10, from the card, is always in it
: MMC     ( argument command -- )
  2DUP HARMLESS? 0= IF S" not a read command" ERROR THEN
  3 0 24 SDC + AWAIT ?MMC  -1 30 SDC!  SWAP 8 SDC!
  DUP 20 AND IF MODE @ 10 OR ELSE 0 THEN  SWAP 10 LSHIFT OR C SDC!
  8001 1 30 SDC + AWAIT ?MMC ;
: SET     ( value which -- ) \ and ask how that went
  10 LSHIFT SWAP 8 LSHIFT OR 3000000 OR 61B MMC
  100003 100000 24 SDC + AWAIT ?MMC  10000 D1A MMC  10 SDC@ 80 AND 0= ?MMC ;

\ --- data: the controller takes pieces of 8000 from a list. The list is in uncached memory,
\ and so is a place for data that cannot go straight to where it is wanted
3A00000 PHYS CONSTANT DMA-AT
DMA-AT 3F000 + CONSTANT LIST
20000 CONSTANT CHUNK               \ bytes at DMA-AT
VARIABLE TARGET
: PIECES  ( u -- ) \ list for u bytes
  LIST SWAP TARGET @ ORIGIN + SWAP
  BEGIN ( list address left )
    DUP 8000 MIN 10 LSHIFT  OVER 8001 < IF 23 ELSE 21 THEN OR     \ 2: the last one
    >R ROT R> OVER !  ROT 2DUP SWAP 4 + !
    8000 + SWAP 8 + SWAP ROT 8000 -
  DUP 1 < UNTIL 2DROP DROP ;
: TRANSFER ( argument u command -- ) \ u bytes, whole blocks, to TARGET
  SWAP DUP PIECES DSB  LIST ORIGIN + 58 SDC!  0 5C SDC!
  9 RSHIFT DUP 10 LSHIFT 200 OR 4 SDC!
  1 = IF 13 ELSE 37 THEN MODE !    \ 37: count blocks, and stop the card after them
  MMC  8002 2 30 SDC + AWAIT ?MMC  DSB ;
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; 1: subs w22,w22,#64; b.lo 2f;
\ 4 times ldp, stp x2..x9; b 1b; 2: adds w22,w22,#64; 3: b.eq 4f; ldrb w2,[x0],#1;
\ strb w2,[x1],#1; subs w22,w22,#1; b 3b; 4: ldr w22,[x23],#4   ( from to u -- )
CODE COPY 28C102E1 8B000280 8B010281 710102D6 54000143 A8C10C02 A8C11404 A8C11C06 A8C12408 A8810C22 A8811424 A8811C26 A8812428 17FFFFF6 310102D6 540000A0 38401402 38001422 710006D6 17FFFFFC B84046F6 ;
\ ldr w1,[x23],#4; add x1,x20,x1; 1: dc civac,x1; add x1,x1,#64; subs w22,w22,#64;
\ b.hi 1b; dsb sy; ldr w22,[x23],#4   ( a u -- ) write back and forget
CODE FLUSH B84046E1 8B010281 D50B7E21 91010021 710102D6 54FFFFA8 D5033F9F B84046F6 ;

\ --- setting it up ---
\ The chip's clock controller makes 600 MHz / n for the controller, which can divide it more
: CLOCK-IS ( source divider -- )
  E0000 2C SDC!  SWAP 4D4 GCC + !  1 4D0 GCC + !  1 0 4D0 GCC + AWAIT ?MMC
  8 LSHIFT E0001 OR DUP 2C SDC!  2 2 2C SDC + AWAIT ?MMC  4 OR 2C SDC!  1 MS ;
: 400KHZ  117 40 CLOCK-IS ;
: 50MHZ   117 0 CLOCK-IS ;
: 100MHZ  10B 0 CLOCK-IS ;
200 BUFFER ABILITIES               \ EXT_CSD: what the card can do and how it is set
: FAST-ON
  B30 28 SDC!  2 B7 SET            \ 8 wires
  ABILITIES C4 + C@ 10 AND IF      \ HS200, which below 100 MHz needs no tuning
    2 B9 SET  B34 28 SDC!  100MHZ
  ELSE 1 B9 SET  B34 28 SDC!  50MHZ THEN ;
\ The bootloader leaves the card asleep and the controller in its older, other mode, but
\ clocks, pins and power on. So reset both, as the kernel does
F9824000 PHYS CONSTANT CORE        \ Qualcomm's own registers
: GRANT   ( -- ) \ it asks for bus power and for 1.8 V pins, which are on: say yes
  1 MS CORE DC + @ CORE E4 + !  5 CORE E8 + !  1 MS ;
: RESET-CORE ( -- )
  4C4 CLOCK 4C8 CLOCK  117 4D4 GCC + !  1 4D0 GCC + !  1 0 4D0 GCC + AWAIT ?MMC
  0 CORE 78 + !  CORE @ 80 OR CORE !  80 0 CORE AWAIT ?MMC  1 CORE 78 + !  2001 CORE 78 + !
  GRANT  B00 28 SDC!  GRANT
  10C SDC@ FFC3FCFF AND 18200 OR 10C SDC!  110 SDC@ 2000000 OR 110 SDC!
  1B0 SDC@ FFFFFFF7 AND 1B0 SDC!   \ no delay lines, which only HS400 needs
  100 SDC@ 40000000 OR DUP 100 SDC! 20000000 OR 100 SDC! ;
: MMC-ON  ( -- )
  RESET-CORE  3BF0003 34 SDC!  0 38 SDC!  B10 28 SDC!  400KHZ
  0 0 MMC  5 MS
  C8 BEGIN 40FF8080 102 MMC  10 SDC@ 80000000 AND 0= WHILE
    5 MS 1- DUP ?MMC REPEAT DROP
  0 209 MMC  10000 31A MMC  10000 71A MMC
  DMA-AT TARGET ! 0 200 83A TRANSFER  DMA-AT ABILITIES 200 COPY
  FAST-ON  -1 AWAKE ! ;

: BLOCKS-TO ( sector a u -- )
  SWAP TARGET !  DUP 200 = IF 113A ELSE 123A THEN TRANSFER ;
\ Whole blocks to whole cache lines go there directly, with the lines out of the way
: DIRECT  ( sector a u -- n ) \ n: bytes done
  -200 AND 100000 MIN >R  DUP R@ FLUSH  SWAP OVER R@ BLOCKS-TO  R@ FLUSH  R> ;
: INDIRECT ( sector a u -- n )
  CHUNK MIN >R  SWAP DMA-AT R@ 1FF + -200 AND BLOCKS-TO  DMA-AT SWAP R@ COPY  R> ;
: MMC-READ ( sector a u -- ) \ u bytes from a sector on
  1 HOLD +!  AWAKE @ 0= IF MMC-ON THEN
  BEGIN DUP WHILE >R               ( sector a )
    2DUP R@ OVER 3F AND 0= R@ 1FF > AND IF DIRECT ELSE INDIRECT THEN
    SWAP OVER + ROT ROT  DUP 9 RSHIFT ROT + ROT ROT  R> SWAP -
  REPEAT 2DROP DROP RELEASE ;
S" MMC-READ" FIND !

VARIABLE DRIVE  ' MMC-READ DRIVE ! \ a test puts its own word here
: DRIVE-READ DRIVE @ EXECUTE ;
\ ldp w1,w0,[x23],#8; add x1,x20,x1; 1: subs w22,w22,#8; b.lo 2f; ldr x2,[x1],#8;
\ crc32x w0,w0,x2; b 1b; 2: adds w22,w22,#8; 3: b.eq 4f; ldrb w2,[x1],#1;
\ crc32b w0,w0,w2; subs w22,w22,#1; b 3b; 4: mov w22,w0   ( crc a u -- crc )
CODE CRC-ON 28C102E1 8B010281 710022D6 54000083 F8408422 9AC24C00 17FFFFFC 310022D6 540000A0 38401422 1AC24000 710006D6 17FFFFFC 2A0003F6 ;
: CRC32   ( a u -- n ) >R >R -1 R> R> CRC-ON -1 XOR ;

\ Canonical UUID text, valid until the next conversion. GPT stores the first
\ three fields little endian. Filesystem UUIDs already have display order.
24 BUFFER UUID-TEXT
: UUID-HEX ( n -- c ) F AND DUP A < IF 30 ELSE 61 A - THEN + ;
: UUID-STRING ( bytes gpt? -- a u )
  >R UUID-TEXT 0 BEGIN DUP 10 < WHILE           ( bytes out i )
    DUP 4 = OVER 6 = OR OVER 8 = OR OVER A = OR IF
      SWAP 2D OVER C! 1+ SWAP THEN
    DUP R@ IF DUP 4 < IF 3 XOR ELSE DUP 8 < IF 1 XOR THEN THEN THEN
    >R >R OVER R> SWAP R> + C@                   ( bytes out i byte )
    SWAP >R OVER >R DUP 4 RSHIFT UUID-HEX R@ C!
    UUID-HEX R> 1+ C! 2 + R> 1+
  REPEAT DROP 2DROP R> DROP UUID-TEXT 24 ;
: ID-PREFIX? ( a u prefix n -- f )
  >R SWAP R@ 24 + = IF R> SAME? ELSE R> DROP 2DROP 0 THEN ;
: ID-ZERO? ( a -- f ) 0 4 FOR OVER @ OR SWAP 4 + SWAP NEXT NIP 0= ;

\ --- partitions: 512-byte sectors and 128-byte entries ---
VARIABLE #PARTS 0 #PARTS !
LATEST @
200 BUFFER GPT
4000 BUFFER ENTRIES
VARIABLE GPT-DRIVE
: ENTRY ( i -- entry ) 80 * ENTRIES + ;
: USED? ( entry -- f ) ID-ZERO? 0= ;
: SPAN ( entry -- sector sectors ) DUP 20 + @ SWAP 28 + @ OVER - 1+ ;
: VALID-PART? ( entry -- f )
  DUP USED? 0= IF DROP -1 EXIT THEN
  DUP 10 + ID-ZERO? OVER 24 + @ OR OVER 2C + @ OR IF DROP 0 EXIT THEN
  DUP 20 + @ SWAP 28 + @
  OVER GPT 28 + @ U< OVER GPT 30 + @ SWAP U< OR >R SWAP U< R> OR 0= ;
: DISTINCT? ( a b -- f ) \ no overlapping extents or repeated unique IDs
  DUP USED? 0= IF 2DROP -1 EXIT THEN
  OVER 20 + @ OVER 28 + @ SWAP U<
  >R OVER 28 + @ OVER 20 + @ U< R> OR 0= IF 2DROP 0 EXIT THEN
  10 + SWAP 10 + 4 FOR 2DUP @ SWAP @ = 0= IF R> DROP 2DROP -1 EXIT THEN
    4 + SWAP 4 + SWAP NEXT 2DROP 0 ;
: VALID-TABLE? ( -- f )
  GPT 50 + @ 0 BEGIN 2DUP > WHILE
    DUP ENTRY VALID-PART? 0= IF 2DROP 0 EXIT THEN
    DUP ENTRY USED? IF
      DUP ENTRY OVER FOR DUP R@ 1- ENTRY DISTINCT? 0= IF
        R> DROP DROP 2DROP 0 EXIT THEN NEXT DROP
    THEN 1+ REPEAT 2DROP -1 ;
: GPT-HEADER? ( -- f )
  GPT @ 20494645 = GPT 4 + @ 54524150 = AND
  GPT 8 + @ 10000 = AND GPT C + @ 5C 201 WITHIN AND
  GPT 14 + @ 0= AND GPT 54 + @ 80 = AND GPT 50 + @ 1 81 WITHIN AND
  0= IF 0 EXIT THEN
  GPT 10 + @ 0 GPT 10 + ! GPT GPT C + @ CRC32 OVER GPT 10 + ! = ;
: GPT-LAYOUT? ( -- f ) \ reject LBAs outside the drive interface before any table read
  GPT 1C + @ GPT 24 + @ OR GPT 2C + @ OR GPT 34 + @ OR GPT 4C + @ OR IF 0 EXIT THEN
  GPT 38 + ID-ZERO? IF 0 EXIT THEN
  GPT 30 + @ GPT 28 + @ U< IF 0 EXIT THEN
  GPT 28 + @ 22 U< IF 0 EXIT THEN
  GPT 18 + @ 1 = IF GPT 20 + @ ELSE GPT 18 + @ THEN
  DUP GPT 30 + @ U< SWAP GPT 30 + @ - 21 U< OR IF 0 EXIT THEN
  GPT 50 + @ 3 + 2 RSHIFT >R
  GPT 18 + @ 1 = IF
    GPT 48 + @ 2 U< IF R> DROP 0 EXIT THEN
    GPT 48 + @ GPT 28 + @ U< GPT 28 + @ GPT 48 + @ - R@ U< 0= AND
  ELSE
    GPT 20 + @ 1 =
    GPT 30 + @ GPT 48 + @ U< AND GPT 48 + @ GPT 18 + @ U< AND
    GPT 18 + @ GPT 48 + @ - R@ U< 0= AND
  THEN R> DROP ;
: GPT-AT ( lba last-or-zero -- f )
  >R DUP GPT 200 DRIVE-READ
  GPT-HEADER? SWAP GPT 18 + @ = AND GPT-LAYOUT? AND
  R> ?DUP IF GPT 18 + @ 1 = IF GPT 20 + @ ELSE GPT 18 + @ THEN = AND THEN
  0= IF 0 EXIT THEN
  GPT 48 + @ ENTRIES GPT 50 + @ 80 * DRIVE-READ
  ENTRIES GPT 50 + @ 80 * CRC32 GPT 58 + @ = 0= IF 0 EXIT THEN
  VALID-TABLE? DUP IF DRIVE @ GPT-DRIVE ! GPT 50 + @ #PARTS ! THEN ;
: ?GPT ( -- )
  DRIVE @ GPT-DRIVE @ = #PARTS @ 0= 0= AND IF EXIT THEN
  0 #PARTS ! 1 0 GPT-AT 0= IF S" GPT" ERROR THEN ;
24 BUFFER LABEL
: LABEL-OF ( entry -- a u ) \ its name, from UTF-16
  38 + LABEL 24 FOR OVER W@ OVER C! 1+ SWAP 2 + SWAP NEXT 2DROP
  LABEL 0 BEGIN DUP 24 < IF 2DUP + C@ ELSE 0 THEN WHILE 1+ REPEAT ;
: NAMED-SO? ( a u entry -- a u f )
  LABEL-OF >R OVER R> = IF >R 2DUP R> SWAP SAME? ELSE DROP 0 THEN ;
: GPT-LOAD ( sectors -- ok? ) \ trusted device length allows fallback to the last sector
  0 #PARTS ! DUP 4 U< IF DROP 0 EXIT THEN
  1- 1 OVER GPT-AT IF DROP -1 ELSE DUP GPT-AT THEN ;
: GPT-COUNT ( -- n ) ?GPT #PARTS @ ;
: DISK-GUID ( -- a u ) ?GPT GPT 38 + -1 UUID-STRING ;
: GPT-ENTRY ( index -- entry | 0 ) \ zero based, valid until the next GPT read
  ?GPT DUP #PARTS @ U< IF ENTRY DUP USED? IF EXIT THEN THEN DROP 0 ;
: PART-SPAN ( entry -- first count ) SPAN ;
: PART-TYPE ( entry -- a u ) -1 UUID-STRING ;
: PART-GUID ( entry -- a u ) 10 + -1 UUID-STRING ;
: PARTITIONS ( -- ) \ names, first sectors, sizes in KB
  ?GPT #PARTS @ 0 BEGIN 2DUP > WHILE
    DUP ENTRY DUP USED? IF
      OVER 1+ 3 U.R SPACE DUP SPAN 1 RSHIFT SWAP A U.R SPACE A U.R ."  KB  "
      DUP LABEL-OF TYPE CR
    THEN DROP 1+
  REPEAT 2DROP ;
: PARTITION ( a u -- sector sectors | 0 0 )
  ?GPT 2DUP S" PARTUUID=" ID-PREFIX? IF
    DROP 9 + #PARTS @ FOR
      R@ 1- ENTRY DUP USED? IF
        2DUP PART-GUID SAME? IF NIP R> DROP SPAN EXIT THEN
      THEN DROP
    NEXT DROP 0 0 EXIT
  THEN
  #PARTS @ BEGIN ?DUP WHILE
    1- >R R@ ENTRY USED? IF R@ ENTRY NAMED-SO? IF 2DROP R> ENTRY SPAN EXIT THEN THEN R>
  REPEAT 2DROP 0 0 ;
S" GPT-LOAD" FIND !
