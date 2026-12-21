\ rpmbro.fth: strictly READ-ONLY QSEE listeners (RPMB 0x2000, Time 0x000B, SSD 0x3000) for Nexus 5X.
\ After emmc.fth, fdecryp.fth, qsee.fth. Never mutates eMMC User Data Area or RPMB flash:
\   - Rejects RPMB_WRITE (0x103) and SSD_WRITE (0x203).
\   - Allows RPMB_READ (0x102) ONLY for JEDEC AUTH_DATA_READ (0x0004) or GET_WRITE_COUNTER (0x0002),
\     ONLY after switching EXT_CSD[179] to partition 3 (RPMB) and verifying EXT_CSD[179] readback == 3,
\     and unconditionally restores User Data Area (0) inside CATCH cleanup.
HEX

F9824900 PHYS CONSTANT R-SDC
: R-SDC@ ( off -- n ) R-SDC + @ ;
: R-SDC! ( n off -- ) R-SDC + ! ;

\ Uncached buffers inside QSEE-MAP's 2 MiB window (QSEE-BASE = 0x17000000):
: R-TBUF ( -- a ) QSEE-BASE @ 10000 + ;            \ Time 0x000B listener buffer (20 KiB)
: R-RBUF ( -- a ) QSEE-BASE @ 15000 + ;            \ RPMB 0x2000 listener buffer (20 KiB)
: R-SBUF ( -- a ) QSEE-BASE @ 1A000 + ;            \ SSD  0x3000 listener buffer (20 KiB)
: R-DESC ( -- a ) QSEE-BASE @ 30000 + ;            \ ADMA2 descriptor (8B)
: R-EXT  ( -- a ) QSEE-BASE @ 31000 + ;            \ EXT_CSD 512B bounce
: R-REQ  ( -- a ) QSEE-BASE @ 32000 + ;            \ RPMB 512B read-request frame
: R-RSP  ( -- a ) QSEE-BASE @ 34000 + ;            \ RPMB response frames (up to 32 KiB)

VARIABLE R-MASK   VARIABLE R-WANT   VARIABLE R-ORIG   VARIABLE R-CNT   VARIABLE R-LST#
VARIABLE QSEE-UTC   69460000 QSEE-UTC !            \ default UTC seconds (Dec 2025) if clock not set

: R-AWAIT ( mask val a -- f )
  SWAP R-WANT !  SWAP R-MASK !  TICKS
  BEGIN OVER @ R-MASK @ AND R-WANT @ = IF 2DROP -1 EXIT THEN
    TICKS OVER - HZ U< 0= UNTIL 2DROP 0 ;

: R-CMD ( arg cmd mode -- ok? )
  3 0 24 R-SDC + R-AWAIT 0= IF 2DROP DROP 0 EXIT THEN
  -1 30 R-SDC!  ROT 8 R-SDC!  SWAP 10 LSHIFT OR C R-SDC!
  8001 1 30 R-SDC + R-AWAIT ;

: R-READY ( -- ok? )
  100003 100000 24 R-SDC + R-AWAIT 0= IF 0 EXIT THEN
  100 FOR
    10000 D1A 0 R-CMD 0= IF R> DROP 0 EXIT THEN
    10 R-SDC@ DUP 80 AND IF DROP R> DROP 0 EXIT THEN
    1F00 AND 900 = IF R> DROP -1 EXIT THEN  1 MS
  NEXT 0 ;

: R-DMA ( phys bytes -- )
  DUP 10 LSHIFT 23 OR R-DESC !  SWAP R-DESC 4 + !
  DSB  R-DESC QSEE-PHYS 58 R-SDC!  0 5C R-SDC!
  9 RSHIFT 10 LSHIFT 200 OR 4 R-SDC! ;

: R-EXTCSD ( -- ok? )
  R-EXT QSEE-PHYS 200 R-DMA
  0 83A 13 R-CMD 0= IF 0 EXIT THEN
  8002 2 30 R-SDC + R-AWAIT  DSB ;

: R-SWITCH ( part-cfg -- ok? )
  8 LSHIFT 03B30000 OR 61B 0 R-CMD 0= IF 0 EXIT THEN  R-READY ;

: R-DO-XFER ( -- ok? )
  1 171A 0 R-CMD 0= IF 0 EXIT THEN                          \ CMD23(1), reliable-write=0
  R-REQ QSEE-PHYS 200 R-DMA
  0 193A 23 R-CMD 0= IF 0 EXIT THEN                         \ CMD25(0) to RPMB controller (part 3)
  8002 2 30 R-SDC + R-AWAIT 0= IF 0 EXIT THEN  DSB
  R-READY 0= IF 0 EXIT THEN
  R-CNT @ 171A 0 R-CMD 0= IF 0 EXIT THEN                    \ CMD23(num_frames)
  R-RSP QSEE-PHYS R-CNT @ 9 LSHIFT R-DMA
  0 123A 33 R-CMD 0= IF 0 EXIT THEN                         \ CMD18(0) read num_frames from RPMB
  8002 2 30 R-SDC + R-AWAIT 0= IF 0 EXIT THEN  DSB  R-READY ;

\ Strictly read-only JEDEC RPMB read: validates req_type in {0x0004, 0x0002} and EXT_CSD[179]==3.
: RPMB-READ-RO ( num-frames -- ok? )
  DUP 1 28 WITHIN 0= IF DROP 0 EXIT THEN  R-CNT !
  R-REQ 1FE + C@ 0=  R-REQ 1FF + C@ DUP 4 = SWAP 2 = OR AND 0= IF 0 EXIT THEN
  1 HOLD +!
  R-EXTCSD 0= IF RELEASE 0 EXIT THEN
  R-EXT B3 + C@ F8 AND DUP R-ORIG !
  3 OR R-SWITCH 0= IF RELEASE 0 EXIT THEN
  R-EXTCSD 0=  R-EXT B3 + C@ 7 AND 3 = 0= OR IF
    R-ORIG @ R-SWITCH DROP RELEASE 0 EXIT THEN
  ['] R-DO-XFER CATCH  IF 0 THEN
  R-ORIG @ R-SWITCH DROP                                    \ always restore User Data Area (0)
  R-EXTCSD DROP  RELEASE ;

: RPMB-HANDLE ( -- st )
  R-RBUF @
  DUP 101 = IF DROP                                         \ RPMB_INIT (read-only EXT_CSD)
    R-EXTCSD 0= IF -1 R-RBUF 8 + ! 0 EXIT THEN
    R-RBUF 4 + @ >R  R-RBUF 40 WIPE
    101 R-RBUF !  R@ 1 MAX R-RBUF 4 + !  0 R-RBUF 8 + !
    R-EXT A8 + C@ 9 LSHIFT R-RBUF C + !                     \ EXT_CSD[168] << 9
    R-EXT DE + C@ R-RBUF 10 + !                             \ EXT_CSD[222]
    R> 2 = IF 3 R-RBUF 14 + ! THEN  0 EXIT THEN
  DUP 102 = IF DROP                                         \ RPMB_READ (read-only)
    R-RBUF 4 + @  R-RBUF 8 + @  R-RBUF C + @                ( nframes reqlen reqoff )
    OVER 200 =  OVER 200 + 5000 U< AND 0= IF
      DROP 2DROP  -1 R-RBUF 4 + !  0 R-RBUF 8 + !  0 EXIT THEN
    R-RBUF + R-REQ 200 BYTES  DROP                          ( nframes )
    DUP RPMB-READ-RO 0= IF
      DROP  R-REQ 200 WIPE  R-RSP 5000 WIPE
      102 R-RBUF !  -1 R-RBUF 4 + !  0 R-RBUF 8 + !  0 R-RBUF C + !  0 EXIT THEN
    9 LSHIFT >R                                             ( R: nbytes )
    102 R-RBUF !  0 R-RBUF 4 + !  R@ R-RBUF 8 + !  10 R-RBUF C + !
    R-RSP R-RBUF 10 + R> BYTES
    R-REQ 200 WIPE  R-RSP 5000 WIPE  0 EXIT THEN
  DUP 104 = IF DROP                                         \ RPMB_PART_CFG -> default layout
    104 R-RBUF !  -1 R-RBUF 4 + !  0 R-RBUF 8 + !  0 EXIT THEN
  DUP 103 = IF DROP                                         \ RPMB_WRITE -> REJECTED (read-only)
    103 R-RBUF !  -1 R-RBUF 4 + !  0 R-RBUF 8 + !  0 R-RBUF C + !  0 EXIT THEN
  DROP -1 ;

: TIME-HANDLE ( -- st )
  R-TBUF @
  DUP 302 = OVER 305 = OR IF DROP                           \ TIME_GET_UTC_SEC / HLOS_UTC
    R-TBUF 10 WIPE  QSEE-UTC @ R-TBUF 4 + !  0 EXIT THEN
  DUP 303 = IF DROP                                         \ TIME_GET_SYSTIME
    R-TBUF 30 WIPE  1 R-TBUF 10 + !  7D R-TBUF 18 + !  0 EXIT THEN
  DUP 304 = IF DROP                                         \ TIME_GET_TIME_MS (u64 at +4)
    R-TBUF 10 WIPE  QSEE-UTC @ 3E8 UM*
    R-TBUF 8 + !  R-TBUF 4 + !  0 EXIT THEN
  DUP 306 = IF DROP  R-TBUF 8 WIPE  0 EXIT THEN             \ TIME_END
  DROP -1 ;

: SSD-HANDLE ( -- st )
  R-SBUF @
  DUP 202 = IF DROP                                         \ SSD_READ (8 KiB from GPT "ssd")
    S" ssd" PARTITION 10 U< IF DROP -1 R-SBUF 4 + ! 0 R-SBUF 8 + ! 0 EXIT THEN
    R-SBUF C + 2000 DRIVE-READ
    202 R-SBUF !  0 R-SBUF 4 + !  2000 R-SBUF 8 + !  0 EXIT THEN
  DUP 203 = IF DROP                                         \ SSD_WRITE -> REJECTED (read-only)
    203 R-SBUF !  -1 R-SBUF 4 + !  0 R-SBUF 8 + !  0 EXIT THEN
  DROP -1 ;

: QSEE-DISPATCH ( id -- st )
  1 R-LST# +!
  DUP 2000 = IF DROP RPMB-HANDLE EXIT THEN
  DUP    B = IF DROP TIME-HANDLE EXIT THEN
  DUP 3000 = IF DROP SSD-HANDLE  EXIT THEN
  DROP -1 ;

VARIABLE QSEE-LST-UP   0 QSEE-LST-UP !

: QSEE-LISTEN-ON ( -- ok? )
  QSEE-LST-UP @ IF -1 EXIT THEN
  0 R-LST# !  R-TBUF 15000 WIPE
  ['] QSEE-DISPATCH 'QSEE-LST !
  B    R-TBUF QSEE-PHYS 5000 QSEE-REG
  2000 R-RBUF QSEE-PHYS 5000 QSEE-REG AND
  3000 R-SBUF QSEE-PHYS 5000 QSEE-REG AND
  DUP QSEE-LST-UP ! ;

: QSEE-LISTEN-OFF ( -- )
  0 'QSEE-LST !  0 QSEE-LST-UP !
  B QSEE-UNREG DROP  2000 QSEE-UNREG DROP  3000 QSEE-UNREG DROP
  R-TBUF 15000 WIPE ;

' QSEE-LISTEN-ON 'QSEE-LST-ON !
