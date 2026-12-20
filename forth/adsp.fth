\ adsp.fth: Nexus 5X: starts the audio processor, an "ADSP", with the phone's own signed
\ firmware, and talks to it through channels in shared memory. After rpm.fth, emmc.fth,
\ ext4.fth and files.fth. DSP-ON starts it, once until the phone restarts.
HEX

\ --- the secure world checks the firmware and lets the processor go ---
\ mov w0,w22; ldp w1,w4,[x23]; ldp w3,w2,[x23,#8]; mov x5,#0; mov x6,#0; 1: smc #0;
\ cmp x0,#1 (interrupted: again); b.eq 1b; str w0,[x23,#12]!; mov w22,w1
\ SMC3 ( a b c kinds function -- error result )
CODE SMC3
  2A1603E0 294012E1 29410AE3 D2800005 D2800006 D4000003 F100041F 54FFFFC0 B800CEE0 2A0103F6 ;
: FW-CALL  ( a b c kinds command -- ok? ) \ those that the stock kernel makes; a 1: ADSP
  2000200 OR SMC3 2DUP OR IF ." secure: " U. . 0 ELSE 2DROP -1 THEN ;
: FW-INIT  ( physical -- ok? ) 1 SWAP 0 82 1 FW-CALL ;      \ the signed list of pieces
: FW-AREA  ( physical u -- ok? ) 1 ROT ROT 3 2 FW-CALL ;
: FW-START ( -- ok? ) 1 0 0 1 5 FW-CALL ;
: FW-STOP  ( -- ok? ) 1 0 0 1 6 FW-CALL ;

\ --- the memory that the device tree keeps for it ---
7400000 CONSTANT FW-AT             \ physical, A blocks of 2 MB
1400000 CONSTANT FW-MOST
CODE FORGET-MAP D5033F9F D508871F D5033F9F D5033FDF ;   \ dsb sy; tlbi vmalle1; dsb sy; isb
: FW-MAP   709 FW-AT A BLOCKS FORGET-MAP ;
: FW-UNMAP FW-AT 15 RSHIFT 8 * 1FF000 + 50 ERASE FORGET-MAP ;    \ then it is not ours
\ ldr w0,[x23],#4; add x0,x20,x0; 1: cbz w22,2f; strb wzr,[x0],#1; sub w22,w22,#1; b 1b;
\ 2: ldr w22,[x23],#4
\ ZERO ( a u -- )
CODE ZERO B84046E0 8B000280 34000096 3800141F 510006D6 17FFFFFD B84046F6 ;

\ --- the firmware: an ELF file in pieces, adsp.mdt with its headers and adsp.bNN ---
3AC0000 PHYS CONSTANT MDT          \ uncached; only the secure world reads it
VARIABLE FW-LOW   VARIABLE FW-HIGH   VARIABLE FW-P   VARIABLE FW-A
: PIECE    ( i -- a ) 20 * MDT 1C + @ + MDT + ;  \ kind, -, -, address, in file, size, flags
: PIECES#  ( -- n ) MDT 2C + W@ ;
: LOADED?  ( piece -- f ) DUP @ 1 =  OVER 18 + @ 18 RSHIFT 7 AND 2 = 0= AND  SWAP 14 + @ 0= 0= AND ;
: FW-SPAN  ( -- ) \ the addresses that the pieces want
  -1 FW-LOW ! 0 FW-HIGH !
  PIECES# FOR R@ 1- PIECE DUP LOADED? IF
    DUP 18 + @ 8000000 AND 0= IF S" it wants its own place" ERROR THEN
    DUP C + @ DUP FW-LOW @ U< IF DUP FW-LOW ! THEN
    OVER 14 + @ + DUP FW-HIGH @ SWAP U< IF DUP FW-HIGH ! THEN DROP
  THEN DROP NEXT
  FW-HIGH @ FW-LOW @ - FFF + -1000 AND FW-HIGH !        \ now its size
  FW-HIGH @ FW-MOST 1+ U< 0= IF S" firmware too big" ERROR THEN ;
CREATE FW-NAME S" vendor/firmware/adsp.b00" S,
: FW-PATH  ( i -- a u ) A U/MOD 30 + FW-NAME 16 + C! 30 + FW-NAME 17 + C! FW-NAME 18 ;
: FITS?    ( offset u most -- f ) ROT 2DUP U< IF 2DROP DROP 0 EXIT THEN - SWAP U< 0= ;
: FW-PIECE ( i -- ) \ put it in its place, and nowhere else; what is not in the file is 0
  DUP PIECE FW-P !  FW-P @ C + @ FW-LOW @ -
  DUP FW-P @ 14 + @ FW-MOST FITS?  0 FW-P @ 10 + @ FW-P @ 14 + @ FITS? AND
  0= IF S" a piece outside its memory" ERROR THEN  FW-AT + PHYS FW-A !
  FW-P @ 10 + @ DUP >R IF
    FW-PATH FW-A @ R@ LOAD-FILE R@ = 0= IF S" firmware piece" ERROR THEN
  ELSE DROP THEN  FW-A @ R@ +  FW-P @ 14 + @ R> -  ZERO ;
: CORE-UP  ( -- ok? ) \ corner 6 for the digital rail S1, as the stock kernel while it starts
  SMPA 1 RPM[ 1 SWEN' RPM, 6 [ 4CHARS corn ] LITERAL RPM, ]RPM ;

\ --- memory for both of us ---
\ The secure world resets the phone when the ADSP reads memory that is not opened to it.
\ So, as the stock kernel does for its audio heap, once: 1 the ADSP, 3 to read and write.
\ mov w0,w22; ldp w1,w5,[x23]; ldp w4,w3,[x23,#8]; ldr w2,[x23,#16]; mov x6,#0; 1: smc #0;
\ cmp x0,#1; b.eq 1b; str w0,[x23,#16]!; mov w22,w1
\ SMC4 ( a b c d kinds function -- error result )
CODE SMC4
  2A1603E0 294016E1 29410EE4 B94012E2 D2800006 D4000003 F100041F 54FFFFC0 B8010EE0 2A0103F6 ;
15000000 CONSTANT HEAP             \ physical, 2 blocks of 2 MB; nothing else may be shared
VARIABLE HEAP-OPEN
: HEAP-ON  ( -- ok? )
  HEAP-OPEN @ IF -1 EXIT THEN  709 HEAP 2 BLOCKS FORGET-MAP
  HEAP 400000 1 3 4 200020B SMC4 2DUP OR IF ." secure: " U. . 0 ELSE 2DROP -1 THEN
  DUP HEAP-OPEN ! ;

VARIABLE DSP-RUNS
: DSP-LOAD ( -- ok? )
  HEAP-ON 0= IF 0 EXIT THEN
  S" vendor/firmware/adsp.mdt" MDT 8000 LOAD-FILE 0< IF ." no firmware " 0 EXIT THEN
  MDT @ 464C457F = 0= IF ." not ELF " 0 EXIT THEN
  FW-SPAN  CORE-UP 0= IF 0 EXIT THEN  DSB
  3AC0000 FW-INIT 0= IF 0 EXIT THEN
  FW-AT FW-HIGH @ FW-AREA 0= IF 0 EXIT THEN
  FW-MAP  PIECES# 0 BEGIN 2DUP > WHILE DUP PIECE LOADED? IF DUP FW-PIECE THEN 1+ REPEAT 2DROP
  DSB FW-UNMAP  FW-START DUP DSP-RUNS ! ;

\ --- what we share with it: a partition of the shared memory, $PRT ---
\ 20 of header, then items: mark A5A5 + type * 10000, size, two paddings, 0, data
\ The modem has the same: modemqmi.fth sets PART-AT, CH-KIND and BELL for it, and back
VARIABLE PART-AT
VARIABLE CH-KIND  1 CH-KIND !            \ kind of channel: 1 the ADSP's, 0 the modem's
VARIABLE BELL  100 BELL !          \ the bit that interrupts the other side
: PART-OF  ( processor -- ok? ) \ what it shares with us, processor 0
  SMEM @ 0= IF SMEM-ON 0= IF DROP 0 EXIT THEN THEN
  SMEM @ 1FF000 + DUP @ 434F5424 = 0= IF 2DROP 0 EXIT THEN   \ $TOC, a list at the end
  DUP 8 + @ 20 MIN SWAP 20 + SWAP FOR          ( processor entry )
    2DUP C + @ DUP 10 RSHIFT + FFFF AND = IF   \ two halves, one of them 0
      NIP @ SMEM @ + PART-AT ! R> DROP  PART-AT @ @ 54525024 = EXIT THEN
  30 + NEXT 2DROP 0 ;
: FIND-PART ( -- ok? ) 2 PART-OF ;
: SHARED   ( type -- a u | 0 0 )
  10 LSHIFT A5A5 OR >R  PART-AT @ 20 +
  BEGIN DUP PART-AT @ DUP C + @ + U< WHILE
    DUP @ FFFF AND A5A5 = 0= IF DROP R> DROP 0 0 EXIT THEN
    DUP 8 + @ 10 RSHIFT OVER + 10 +            ( item data )
    OVER @ R@ = IF R> DROP SWAP DUP 4 + @ SWAP 8 + @ FFFF AND - EXIT THEN
    SWAP 4 + @ +
  REPEAT DROP R> DROP 0 0 ;
: .SHARED  ( -- ) \ types and sizes
  PART-AT @ 20 + BEGIN DUP PART-AT @ DUP C + @ + U< WHILE
    DUP @ 10 RSHIFT U. DUP 4 + @ U. CR  DUP 8 + @ 10 RSHIFT OVER 4 + @ + + 10 +
  REPEAT DROP ;

\ --- channels in it, each with a name ---
\ Each side has: state, bytes: 3 lines of a modem, ring, I wrote, I read, state changed, no
\ interrupts please; then where its data was read and written up to: 14 in all
VARIABLE CHAN                      \ the one in use: ours, its, our data, its data, size
: CH-US    ( -- a ) CHAN @ @ ;
: CH-IT    ( -- a ) CHAN @ 4 + @ ;
: CH#      ( -- n ) CHAN @ 10 + @ ;
: DSP-TELL ( -- ) DSB BELL @ F900D008 PHYS ! ;
VARIABLE WAITS  HZ 2* WAITS !      \ ticks: how long we wait for the other side, 2 seconds
: DSP-WAIT ( xt -- f ) \ until it gives true, for that long at most
  TICKS >R BEGIN PET DUP EXECUTE IF R> 2DROP -1 EXIT THEN TICKS R@ - WAITS @ U< 0= UNTIL R> 2DROP 0 ;
: CH-WHOLE ( n -- n | -1 ) \ its name appears first, its state and ring only later
  DUP E + SHARED NIP 28 =  OVER 152 + SHARED NIP 0= 0= AND 0= IF DROP -1 THEN ;
: CH-FIND  ( a u -- n | -1 ) \ in the list of 40 channels
  D SHARED DROP DUP 0= IF NIP NIP 1- EXIT THEN
  40 FOR ( a u entry )
    >R 2DUP R@ SWAP SAME? IF DUP R@ + C@ 0= R@ 18 + @ FF AND CH-KIND @ = AND ELSE 0 THEN
    IF 2DROP R> 14 + @ R> DROP CH-WHOLE EXIT THEN  R> 20 +
  NEXT 2DROP DROP -1 ;
: CH-STATE ( n -- ) \ 0 closed, 1 opening, 2 open
  DUP 2 = 1 AND CH-US 4 + 3 FOR 2DUP C! 1+ NEXT 2DROP  CH-US !  1 CH-US A + C!  DSP-TELL ;
: CH-READY? ( -- f ) CH-IT @ DUP 1 = SWAP 2 = OR ;
: CH-OPEN? ( -- f ) CH-IT @ 2 = ;
: CH-OPEN  ( a u channel -- ok? ) \ channel: 14 bytes
  CHAN !  CH-FIND DUP 0< IF DROP 0 EXIT THEN
  DUP E + SHARED DROP DUP CHAN @ ! 14 + CHAN @ 4 + !
  152 + SHARED 2 / DUP CHAN @ 10 + !  OVER CHAN @ 8 + !  + CHAN @ C + !
  CH-US @ 2 = CH-IT @ 2 = AND IF -1 EXIT THEN
  0 CH-IT C + !  0 CH-US 10 + !  0 CH-US B + C!  1 CH-STATE
  ['] CH-READY? DSP-WAIT IF 2 CH-STATE ['] CH-OPEN? DSP-WAIT ELSE 0 THEN ;

\ --- packets: 5 cells, of which the first is the size of what follows ---
VARIABLE CH>                       \ how far we have written
: CH-PUT   ( a u -- )
  FOR COUNT CHAN @ 8 + @ CH> @ + C!  CH> @ 1+ DUP CH# = IF DROP 0 THEN CH> ! NEXT DROP ;
: CH-ROOM  ( -- n ) CH-US C + @ CH-US 10 + @ - 1- DUP 0< IF CH# + THEN ;
CREATE CH-HEAD 0 , 0 , 0 , 0 , 0 ,
: CH-SEND  ( a u -- )
  DUP 14 + TICKS >R BEGIN DUP CH-ROOM > WHILE
    TICKS R@ - WAITS @ U< 0= IF S" the other side does not listen" ERROR THEN REPEAT R> 2DROP
  CH-US 10 + @ CH> !  DUP CH-HEAD !  CH-HEAD 14 CH-PUT  CH-PUT
  DSB CH> @ CH-US 10 + !  DSB 1 CH-US 8 + C!  DSP-TELL ;
: CH-LEFT  ( -- n ) CH-IT 10 + @ CH-IT C + @ - DUP 0< IF CH# + THEN ;
: CH-LEFT? ( -- f ) CH-LEFT 0= 0= ;
: CH-GET   ( a u -- ) \ waits for what is not there yet
  FOR CH-LEFT 0= IF ['] CH-LEFT? DSP-WAIT 0= IF S" half a packet" ERROR THEN THEN
    CHAN @ C + @ CH-IT C + @ + C@ OVER C! 1+
    CH-IT C + @ 1+ DUP CH# = IF DROP 0 THEN CH-IT C + !
  NEXT DROP ;
1000 BUFFER PACKET
: CH-PACKET ( -- u | 0 ) \ the next one, if any, to PACKET
  0 CH-IT 8 + C!  CH-LEFT 14 < IF 0 EXIT THEN
  PACKET 14 CH-GET  PACKET @ DUP 1001 U< 0= IF S" packet too big" ERROR THEN
  PACKET OVER CH-GET  DSB 1 CH-US 9 + C! DSP-TELL ;

14 BUFFER ROUTER-CH   14 BUFFER AUDIO-CH
: DSP-UP?  ( -- f ) FIND-PART IF S" apr_audio_svc" CH-FIND 0< 0= ELSE 0 THEN ;
: DSP-ON   ( -- ok? ) \ load, start, and wait for its channel for sound
  DSP-RUNS @ 0= IF DSP-LOAD 0= IF 0 EXIT THEN THEN
  5 FOR ['] DSP-UP? DSP-WAIT IF R> DROP S" apr_audio_svc" AUDIO-CH CH-OPEN EXIT THEN NEXT 0 ;
