\ fakemodem.fth: for modem.js: plays the storage, the RPM, the modem's registers
\ and mailbox, its loader, and the modem itself, which also asks for nonsense. PET is called in
\ every loop that waits; there it takes one step.
HEX
VARIABLE STEP  0 STEP !
: FAKE-PET ( -- ) STEP @ ?DUP IF EXECUTE THEN ;
' FAKE-PET ' PET REPLACE
INCLUDE adsp.fth
VARIABLE BAD  0 BAD !
: CHECK    ( f a u -- ) ROT IF ." pass " ELSE ." FAIL " 1 BAD +! THEN TYPE CR ;
: PLACE    ( physical -- offset ) ORIGIN -200000 AND + PHYS ;

\ --- a storage of 8 MB with a partition table; NOISY: it never reads the same twice ---
705 1C000000 ORIGIN -200000 AND + 5 BLOCKS FORGET-MAP
1C000000 PLACE CONSTANT DISC
VARIABLE NOISY  0 NOISY !  VARIABLE #READS
: FAKE-READ ( sector a u -- )
  #READS @ 1+ #READS !  >R SWAP 9 LSHIFT DISC + OVER R> COPY  NOISY @ IF #READS @ SWAP ! ELSE DROP THEN ;
VARIABLE SEED  12345 SEED !
: FILL-DISC ( -- ) DISC 200000 FOR SEED @ 19660D * 3C6EF35F + DUP SEED ! OVER ! 4 + NEXT DROP ;
VARIABLE SLOT
: GPT,     ( first units a u -- ) \ name in UTF-16
  SLOT @ 80 ERASE  1 SLOT @ !
  SLOT @ 38 + SWAP FOR OVER C@ OVER C! 2 + SWAP 1+ SWAP NEXT 2DROP
  OVER + 1- SLOT @ 28 + !  SLOT @ 20 + !  80 SLOT +! ;
: MAKE-GPT ( -- )
  DISC 200 + 4200 ERASE  DISC 400 + SLOT !
  80 C00 S" modemst1" GPT,  C80 C00 S" modemst2" GPT,  1880 100 S" fsc" GPT,  1980 C00 S" fsg" GPT,
  2580 10 S" secret" GPT,
  DISC 200 + >R  20494645 R@ !  54524150 R@ 4 + !  5C R@ C + !  2 R@ 48 + !  80 R@ 50 + !  80 R@ 54 + !
  DISC 400 + 4000 CRC32 R@ 58 + !  R@ 5C CRC32 R> 10 + ! ;
FILL-DISC MAKE-GPT  0 #PARTS !  ' FAKE-READ DRIVE !
DISC 800000 CRC32 CONSTANT DISC-SUM

\ --- the modem's files: a loader, a list, three pieces and one of hashes ---
CREATE ELF 34 100 + ALLOT  ELF 134 ERASE
464C457F ELF !  34 ELF 1C + !  7 ELF 2C + !
: ELF,     ( kind address in-file size flags i -- )
  20 * ELF 34 + + >R  R@ 18 + ! R@ 14 + ! R@ 10 + ! DUP R@ C + ! R@ 8 + ! R> ! ;
0 0 134 0 7000000 0 ELF,           \ kind 0: the list itself
1 7200000 1000 9000 8000005 1 ELF,
1 7000000 3000 3000 8000007 2 ELF,
1 7003000 0 100 2000000 3 ELF,    \ hashes: not to be loaded
1 7400000 800 400000 8000006 4 ELF,
1 D400000 0 0 8000000 5 ELF,      \ two empty ones
1 D400000 0 0 8000000 6 ELF,
VARIABLE MISSING  -1 MISSING !
VARIABLE SLOW  0 SLOW !            \ ms that each piece takes; below 0: and no word of ours runs meanwhile
VARIABLE F-P  VARIABLE F-U  VARIABLE F-AT  VARIABLE F-MAX  VARIABLE F-LAST
: PATTERN  ( a u c -- ) ROT ROT FOR 2DUP C! 1+ NEXT 2DROP ;
: FAKE-FILE ( path u a max -- n | -1 )
  F-MAX ! F-AT ! F-U ! F-P !  F-P @ F-U @ + 1- C@ F-LAST !
  F-LAST @ 74 = IF ELF F-AT @ 134 COPY 134 EXIT THEN                       \ ..mdt
  F-U @ 13 = IF F-AT @ 1000 A5 PATTERN 1000 EXIT THEN                    \ mba.b00
  SLOW @ DUP 0< IF 0 SLOW ! 1 HOLD +! NEGATE MS -1 HOLD +! ELSE ?DUP IF MS THEN THEN
  F-LAST @ 30 - MISSING @ = IF -1 EXIT THEN
  F-AT @ F-MAX @ F-LAST @ PATTERN F-MAX @ ;

\ --- the RPM: agrees, and notes type, id, first value ---
VARIABLE #RPM  CREATE RPMS 400 ALLOT  VARIABLE NO-RPM  -1 NO-RPM !
: FAKE-RPM ( -- ok? )
  #RPM @ NO-RPM @ = IF 0 EXIT THEN
  #RPM @ 3F AND 10 * RPMS + >R  RPM-TYPE @ R@ ! RPM-NUMBER @ R@ 4 + ! RPM-PAIRS 8 + @ R@ 8 + !
  RPM-PAIRS 14 + @ R> C + !  1 #RPM +! -1 ;
' FAKE-RPM ' ]RPM REPLACE
: RPM?     ( n type id value -- f ) >R >R >R 10 * RPMS + DUP @ R> = OVER 4 + @ R> = AND SWAP 8 + @ R> = AND ;

INCLUDE modem.fth
INCLUDE modemqmi.fth
' FAKE-FILE M-READER !

\ --- registers, the ROM and the loader ---
VARIABLE PHASE                     \ 0 off, 1 ROM, 2 loader, 3 list taken, 4 the modem runs
VARIABLE STINGY  VARIABLE BAD-ROM  VARIABLE BAD-SIGN  VARIABLE WRONG
VARIABLE #NOT-OK
: NOT-OK   ( f -- ) 1 #NOT-OK +! 0= IF 1 WRONG +! ."  wrong: " #NOT-OK @ . THEN ;      \ something was done too early or badly
: ONLY?    ( a u c -- f ) ROT ROT FOR 2DUP C@ = 0= IF 2DROP R> DROP 0 EXIT THEN 1+ NEXT 2DROP -1 ;
: LOOK-AT  ( physical blocks -- ) 709 ROT ROT BLOCKS FORGET-MAP ;
: PIECES-THERE? ( -- f )
  MDM-AT 8 LOOK-AT
  9200000 PLACE 1000 31 ONLY?  9201000 PLACE 8000 0 ONLY? AND  9000000 PLACE 3000 32 ONLY? AND
  9003000 PLACE 100 32 ONLY? 0= AND  9400000 PLACE 800 34 ONLY? AND  9400800 PLACE 1000 0 ONLY? AND
  MDM-AT 8 M-UNMAP ;
: UP?      ( -- f ) GCC 1680 + @ 0=  Q6 14 + @ 3 AND 0= AND  Q6 20 + @ 2 AND 0= 0= AND ;
: LOADERS  ( -- )
  180 BEGIN DUP 300 < WHILE DUP M-PORTS + DUP @ IF 1 SWAP 4 + ! ELSE DROP THEN 80 + REPEAT DROP
  GCC 1680 + @ IF PHASE @ IF 0 PHASE ! MBOX 20 ERASE 4 Q6 14 + ! 0 Q6 20 + ! THEN EXIT THEN
  PHASE @ 0= UP? AND IF
    MBOX @ MBA-AT = NOT-OK  Q6 110 + @ 20 = NOT-OK  Q6 30 + @ 30FFFFF = NOT-OK
    GCC 284 + @ 1 AND NOT-OK  GCC 1484 + @ 8000400 AND 8000400 = NOT-OK
    MBA-AT 1 LOOK-AT  MBA-AT PHYS 1000 A5 ONLY? NOT-OK  MBA-AT 1 M-UNMAP
    1 PHASE !  BAD-ROM @ IF 2 ELSE 1 THEN MBOX 4 + ! EXIT THEN
  PHASE @ 1 = MBOX 4 + @ 1 = AND IF 2 PHASE ! 1 MBOX C + ! EXIT THEN
  PHASE @ 1 > PHASE @ 4 < AND MBOX 8 + @ FFFFDEAD = AND IF  STINGY @ IF -9 ELSE 6 THEN MBOX C + ! EXIT THEN
  PHASE @ 2 = MBOX 8 + @ 1 = AND IF
    MBOX 10 + @ PHYS @ 464C457F = NOT-OK  MBOX 18 + @ 0= NOT-OK
    BAD-SIGN @ 1 = IF -5 ELSE 3 PHASE ! 3 THEN MBOX C + ! EXIT THEN
  PHASE @ 3 = MBOX 8 + @ 2 = AND MBOX 18 + @ 40C000 = AND IF
    BAD-SIGN @ 2 = IF -6 MBOX C + ! EXIT THEN
    MBOX 14 + @ MDM-AT = NOT-OK  PIECES-THERE? NOT-OK  4 PHASE ! 4 MBOX C + ! THEN ;

\ --- shared memory ---
6A00000 PLACE CONSTANT SM
: ITEM,    ( type size -- a ) \ in the partition of us and the modem
  SM 20000 + >R  R@ C + @ R@ + >R  SWAP 10 LSHIFT A5A5 OR R@ !  DUP R@ 4 + !  0 R@ 8 + ! 0 R@ C + !
  R@ 10 + SWAP 2DUP ERASE  10 + R> R> SWAP DROP C + +! ;
: MAKE-SM  ( -- )
  701 SM ORIGIN + 1 BLOCKS FORGET-MAP  SM SMEM !  SM 40000 ERASE    \ as SMEM-ON does on the phone
  SM 1FF000 + 100 ERASE  434F5424 SM 1FF000 + !  2 SM 1FF008 + !
  10000 SM 1FF020 + !  20000 SM 1FF02C + !   20000 SM 1FF050 + !  10000 SM 1FF05C + !
  54525024 SM 10000 + !  20 SM 1000C + !   54525024 SM 20000 + !  20 SM 2000C + !  8000 SM 20010 + !
  1 SM D0 1A30 + + !  31000 SM D4 1A30 + + !  10 SM D8 1A30 + + !  5 SM 31000 + !  9 SM 31004 + !   \ its sizes: not the usual ones
  1 SM C0 + !  30000 SM C4 + !  1000 SM C8 + !  0 SMEM-LOCK ! ;  \ the general heap: 55 and 14D are for us to make
CREATE F-CH 14 ALLOT               \ the channel as the modem sees it
VARIABLE F-OPEN
: MAKE-CH  ( -- )
  55 SMEM-ITEM 28 = SWAP 30000 SM + = AND NOT-OK  14D SMEM-ITEM B8 = SWAP 30028 SM + = AND NOT-OK
  SM 3003C + @ 49 = NOT-OK  SM C4 + @ 300E0 = NOT-OK  SM C8 + @ F20 = NOT-OK  SMEM-LOCK @ 0= NOT-OK
  SM 20020 + >R  R@ @ 1ACA5A5 = R@ 4 + @ 158 = AND R@ 8 + @ 4 = AND R@ 10 + @ 504D5324 = AND R@ 14 + @ 101 = AND
  R@ 18 + @ 10000 = AND R> 1C + @ 10 = AND NOT-OK  SM 2000C + @ 188 = NOT-OK
  1B3 158 ITEM, DUP 8 + 1 SWAP !  DUP C + 10010 SWAP !  DUP 14 + S" slave-kernel" ROT SWAP MOVE  DUP 24 + 6 SWAP !  4 + 101 SWAP !
  9 SM 30004 + !                   \ it runs, its channels are ready
  D 800 ITEM, DUP S" IPCRTR" ROT SWAP MOVE  3 OVER 14 + !  0 SWAP 18 + !
  11 28 ITEM, DUP F-CH 4 + ! 14 + DUP F-CH !  1 SWAP !
  155 2000 ITEM, DUP F-CH C + ! 1000 + F-CH 8 + !  1000 F-CH 10 + !  0 F-OPEN ! ;

\ --- the modem talks ---
1000 BUFFER F-IN  1000 BUFFER KEPT  120 BUFFER F-LETTER
VARIABLE F-CONFIRM                 \ ask for a sign to go on
: F-POST   ( a u type port port' -- ) \ from its node 0 to ours
  F-LETTER 1C + ! 1 F-LETTER 18 + ! F-LETTER C + ! F-LETTER 4 + !  1 F-LETTER ! 0 F-LETTER 8 + !
  F-CONFIRM @ F-LETTER 10 + ! 0 F-CONFIRM !
  DUP F-LETTER 14 + !  DUP >R F-LETTER 20 + SWAP MOVE  F-LETTER R> 23 + -4 AND CH-SEND ;
\ Under FLOOD copies are as slow as bytes between such memories were on the phone, 652 ms for 1 MB
VARIABLE FLOOD
: PHONE-SLOW ( u -- ) FLOOD @ IF 640 / MS ELSE DROP THEN ;
: SLOW-MOVE ( from to u -- ) DUP >R FOR OVER C@ OVER C! 1+ SWAP 1+ SWAP NEXT 2DROP R> PHONE-SLOW ;
' SLOW-MOVE ' MOVE REPLACE
: SLOW-COPY ( from to u -- ) DUP >R COPY R> PHONE-SLOW ;
' SLOW-COPY ' COPY40 REPLACE
VARIABLE F-STEP  VARIABLE F-WAITS  VARIABLE F-TXN  VARIABLE F-HELLO  VARIABLE F-FILES  VARIABLE F-GO-ON
VARIABLE F-MODE  VARIABLE STUBBORN  VARIABLE SILENT  VARIABLE F-SIM  VARIABLE F-LOC  VARIABLE F-ONLINE  VARIABLE F-ODD
: RES      ( -- n ) F-IN 2A + @ ;  \ 0, or 1 and the error in the upper half
: EXTRA    ( -- n ) F-IN 31 + @ ;
: F-ASK[   ( message -- ) 1 F-TXN +! F-TXN @ SWAP 0 Q[ ;
: ]F-ASK   ( -- ) 1 F-WAITS ! ]Q 1 700 FILES-PORT F-POST ;
: OPEN,    ( a u -- ) 1 F-ASK[ 1 1 Q, DUP 2 Q, FOR COUNT 1 Q, NEXT DROP ]F-ASK ;
: IO[      ( pieces writes file -- )
  3 F-ASK[ 1 4 VALUE, 2 1 VALUE, 3 1 Q, DUP C * 1+ 2 Q, 1 Q, ;
: IO,      ( unit place units -- ) ROT 4 Q, SWAP 4 Q, 4 Q, ;
: ONE-IO   ( unit place units writes file -- ) 1 ROT ROT IO[ IO, ]F-ASK ;
: ROOM     ( offset -- physical ) OPEN-AT + ;
: NO       ( a u -- ) RES 10001 = ROT ROT CHECK ;
: YES      ( a u -- ) RES 0= ROT ROT CHECK ;
: ODD      ( a u -- ) RES 20001 = ROT ROT CHECK ;
: SAME     ( a b u -- f ) FOR OVER C@ OVER C@ = 0= IF 2DROP R> DROP 0 EXIT THEN 1+ SWAP 1+ SWAP NEXT 2DROP -1 ;
CREATE SCRIPT                      \ pairs: ask, judge; a word of the first half that waits for nothing has 0
: Q1 S" /boot/modem_fs1" OPEN, ;             : A1 S" opens its first partition" YES EXTRA 1 = S" as file 1" CHECK ;
: Q2 S" /boot/secret" OPEN, ;                : A2 S" another partition is refused" NO ;
: Q3 S" /boot/modem_fs" OPEN, ;              : A3 S" half a name is refused" NO ;
: Q4 4 F-ASK[ 1 1 4 VALUE, 180000 2 4 VALUE, ]F-ASK ;  : A4 S" room for files" YES EXTRA OPEN-AT = S" where it is" CHECK ;
: Q5 4 F-ASK[ 1 1 4 VALUE, 180001 2 4 VALUE, ]F-ASK ;  : A5 S" too much room is refused" NO ;
: Q6A 3 0 ROOM 8 0 1 ONE-IO ;                : A6 S" reads" YES 0 ROOM PHYS DISC 10600 + 1000 SAME S" what the storage has" CHECK ;
: Q7 BFF 0 ROOM 2 0 1 ONE-IO ;               : A7 S" beyond the end of the partition is refused" NO ;
: Q8 BFF 0 ROOM 1 0 1 ONE-IO ;               : A8 S" its last unit is read" YES ;
: Q9 FFFFFFFF 0 ROOM 1 0 1 ONE-IO ;          : A9 S" unit -1 is refused" NO ;
: Q10 0 0 ROOM 800001 0 1 ONE-IO ;           : A10 S" a size that wraps is refused" NO ;
: Q11 0 -200 ROOM 1 0 1 ONE-IO ;             : A11 S" a place before its room is refused" NO ;
: Q12 0 17FE01 ROOM 1 0 1 ONE-IO ;           : A12 S" a place beyond its room is refused" NO ;
: Q13 0 0 1 1 1 ONE-IO ;                     : A13 S" writing from address 0 is refused" NO ;
: Q14 C00 COPY-AT ORIGIN + 1 1 1 ONE-IO ;    : A14 S" a write behind the copy is refused" NO ;
: Q15 0 ROOM PHYS 400 EE PATTERN  2 1 1 IO[ 4 0 ROOM 2 IO, 4 180000 ROOM 1 IO, ]F-ASK ;
: A15 S" two pieces, one bad, are refused" NO 0 COPY-SAME? S" and nothing is written" CHECK ;
: Q16 4 0 ROOM 2 1 1 ONE-IO ;                : A16 S" writes" YES 0 COPY-OF 800 + 400 EE ONLY? S" into the copy" CHECK
  DISC 10800 + 400 EE ONLY? 0= S" not into the storage" CHECK ;
: Q17 3 0 ROOM 1 0 2 ONE-IO ;                : A17 S" a file that is not open is refused" NO ;
: Q18 3 0 ROOM 1 0 0 ONE-IO ;                : A18 S" file 0 is refused" NO ;
: Q19 3 0 ROOM 1 0 80000001 ONE-IO ;         : A19 S" a wild file number is refused" NO ;
: Q20 5 0 1 IO[ 4 0 ROOM 2 IO, ]F-ASK ;      : A20 S" fewer pieces than it says: not understood" ODD ;
: Q21 9 F-ASK[ ]F-ASK ;                      : A21 S" an unknown wish: not understood" ODD ;
: Q22 1 F-ASK[ 1 1 Q, 1000 2 Q, 2F 1 Q, ]F-ASK ;  : A22 S" a value longer than the message: not understood" ODD ;
: Q23 0 0 1 IO[ ]F-ASK ;                     : A23 S" no pieces: nothing to do" YES ;
: Q24 5 F-ASK[ 1 1 4 VALUE, ]F-ASK ;         : A24 S" the state of the file" YES ;
: Q25 1 F-CONFIRM ! 2 F-ASK[ 1 1 4 VALUE, ]F-ASK ;  : A25 S" closes" YES F-GO-ON @ S" and the sign to go on came" CHECK ;
: Q26 3 0 ROOM 1 0 1 ONE-IO ;                : A26 S" a closed file is refused" NO ;
: Q27 Q-OUT 3 1 700 FILES-PORT F-POST ;      \ too short for a message
: Q28 1 F-ASK[ 1 1 1 VALUE, ]Q DROP 8 1 700 FILES-PORT F-POST ;      \ its size is wrong
: Q29 1 F-ASK[ ]Q 1 700 4711 F-POST ;        \ to nobody
: Q30 1 F-ASK[ ]Q 9 700 FILES-PORT F-POST ;  \ a letter of no known type
: Q31 F-LETTER 20 ERASE 1 F-LETTER ! 1 F-LETTER 4 + ! -1 F-LETTER 14 + ! F-LETTER 20 CH-SEND ;   \ a size that wraps
: Q32 F-LETTER 8 CH-SEND ;                   \ half a head
CREATE SCRIPT
' Q1 , ' A1 , ' Q2 , ' A2 , ' Q3 , ' A3 , ' Q4 , ' A4 , ' Q5 , ' A5 , ' Q6A , ' A6 , ' Q7 , ' A7 , ' Q8 , ' A8 ,
' Q9 , ' A9 , ' Q10 , ' A10 , ' Q11 , ' A11 , ' Q12 , ' A12 , ' Q13 , ' A13 , ' Q14 , ' A14 , ' Q15 , ' A15 , ' Q16 , ' A16 ,
' Q17 , ' A17 , ' Q18 , ' A18 , ' Q19 , ' A19 , ' Q20 , ' A20 , ' Q21 , ' A21 , ' Q22 , ' A22 , ' Q23 , ' A23 , ' Q24 , ' A24 ,
' Q27 , 0 , ' Q28 , 0 , ' Q29 , 0 , ' Q30 , 0 , ' Q31 , 0 , ' Q32 , 0 , ' Q25 , ' A25 , ' Q26 , ' A26 ,
20 CONSTANT STEPS
CREATE F-NOTE 14 ALLOT
: F-SERVICE ( service port -- )
  F-NOTE 10 + ! 0 F-NOTE C + ! 1 F-NOTE 8 + ! F-NOTE 4 + ! 4 F-NOTE ! F-NOTE 14 4 FFFF FFFF F-POST ;
\ Questions to its services. Each answer repeats number and message
: F-ANSWER[ ( error -- ) F-IN 21 + W@ F-IN 23 + W@ 2 Q[  DUP IF 10 LSHIFT 1 OR THEN 2 4 VALUE, ;
\ OLD: 1 mode and SIM only by the older channel, and that only after it was asked for; 2 it
\ refuses to open it; 4 so, but not any more once it has met our service; 3 both services come once it has met our service for the data engine
VARIABLE OLD  VARIABLE F-PORT  VARIABLE F-BY-OLD  VARIABLE F-IPA  VARIABLE F-CLIENTS
CREATE F-CH2 14 ALLOT   200 BUFFER F-MUX
: MAKE-OLD ( -- ) \ its channel appears
  D MODEM-ITEM DROP 20 + DUP S" DATA5_CNTL" ROT SWAP MOVE  5 OVER 14 + !  0 SWAP 18 + !
  13 28 ITEM, DUP F-CH2 4 + ! 14 + DUP F-CH2 !  1 SWAP !
  157 800 ITEM, DUP F-CH2 C + ! 400 + F-CH2 8 + !  400 F-CH2 10 + ! ;
: MUX-POST ( a u service client -- )
  F-MUX 5 + C! F-MUX 4 + C! 80 F-MUX 3 + C! 1 F-MUX C!  DUP 5 + F-MUX 1+ C! 0 F-MUX 2 + C!
  DUP >R F-MUX 6 + SWAP MOVE  F-CH2 CHAN ! F-MUX R> 6 + CH-SEND ;
: ]F-ANSWER ( -- ) F-BY-OLD @ IF ]Q F-IN 1C + @ 700 - DUP 30 + MUX-POST EXIT THEN  ]Q 1 F-IN 1C + @ MY-PORT F-POST ;
: F-SATS   ( -- ) \ three satellites: 1 with 42.5 dB, 2 with 30, one not heard
  0 25 4 Q[  10 1 Q, 55 2 Q, 3 1 Q,
  -1 4 Q, 1 4 Q, 7 2 Q, 1 1 Q, 3 4 Q, 1 1 Q, 0 4 Q, 0 4 Q, 422A0000 4 Q,
  -1 4 Q, 5 4 Q, 46 2 Q, 1 1 Q, 3 4 Q, 1 1 Q, 0 4 Q, 0 4 Q, 41F00000 4 Q,
  -1 4 Q, 1 4 Q, 9 2 Q, 1 1 Q, 3 4 Q, 1 1 Q, 0 4 Q, 0 4 Q, 0 4 Q,  ]Q 1 710 MY-PORT F-POST ;
: F-ASKED  ( port -- )
  F-IN 23 + W@                     ( port message )
  OVER 702 = IF NIP
    DUP 2D = IF DROP 0 F-ANSWER[ F-MODE @ 1 1 VALUE, ]F-ANSWER EXIT THEN
    2E = IF F-IN 2A + C@ DUP 0= IF 1 F-ONLINE +! THEN  DUP 1 > IF 1 F-ODD +! THEN
      STUBBORN @ IF DROP ELSE F-MODE ! THEN STUBBORN @ F-ANSWER[ ]F-ANSWER EXIT THEN
    1 F-ODD +! EXIT THEN
  OVER 710 = IF NIP
    DUP 4A = F-IN 2A + @ 4 = AND IF F-LOC @ 1 OR F-LOC ! THEN
    DUP 21 = F-IN 2A + @ 2 = AND F-IN 2E + @ 0= AND IF F-LOC @ 2 OR F-LOC ! THEN
    0 F-ANSWER[ ]F-ANSWER  DUP 22 = IF F-LOC @ 4 OR F-LOC ! F-SATS THEN  23 = IF F-LOC @ 8 OR F-LOC ! THEN EXIT THEN
  OVER 72F = IF NIP 20 = F-IN 24 + 1+ W@ 17 = AND F-IN 27 + C@ 10 = AND F-IN 28 + W@ 14 = AND F-IN 2A + C@ 1 = AND F-IN 2B + C@ A = AND
      F-IN 2C + S" DATA5_CNTL" SAME AND  F-IN 36 + @ 4 = AND F-IN 3A + @ 1 = AND NOT-OK
    OLD @ 1 =  OLD @ 4 = F-IPA @ 0= 0= AND OR IF 0 F-ANSWER[ ]F-ANSWER F-PORT @ 0= IF 1 F-PORT ! MAKE-OLD THEN ELSE 30 F-ANSWER[ ]F-ANSWER THEN EXIT THEN
  OVER 70B = IF NIP 2F = IF 0 F-ANSWER[ 10 1 Q, A 2 Q, 0 8 Q, 1 1 Q, F-SIM @ 1 Q, ]F-ANSWER ELSE 1 F-ODD +! THEN EXIT THEN
  OVER 703 = IF NIP DUP 24 = IF DROP 0 F-ANSWER[ 1 1 Q, 6 2 Q, 0 1 Q, 2 1 Q, 2 1 Q, 0 1 Q, 1 1 Q, 8 1 Q, ]F-ANSWER EXIT THEN  4F = IF 0 F-ANSWER[ 14 1 Q, 6 2 Q, C4 1 Q, F6 1 Q, FFA1 2 Q, 64 2 Q, ]F-ANSWER ELSE 1 F-ODD +! THEN EXIT THEN
  2DROP 1 F-ODD +! ;
\ It asks for too much: FLOOD 1 pieces of 1.5 MB, 10 in one wish; 2 all files, 8 wishes
\ at a time, without end; 3 begins a letter and then sends it a byte at a time
VARIABLE F-OUT  VARIABLE F-N  VARIABLE DRIP-AT  VARIABLE F-UNITS
: F-NAME   ( n -- a u ) COPY# COUNT ;
: F-PIECES ( units writes file pieces -- )
  DUP >R ROT ROT IO[ F-UNITS ! R> FOR 0 0 ROOM F-UNITS @ IO, NEXT ]F-ASK ;
: F-FLOOD  ( -- )
  F-OUT @ FLOOD @ 1 = IF 1 ELSE 8 THEN < 0= IF EXIT THEN  1 F-OUT +!  1 F-N +!
  F-N @ 5 < IF F-N @ 1- F-NAME OPEN, EXIT THEN
  FLOOD @ 1 = IF C00 1 1 10 ELSE F-N @ 3 AND 3 = IF 100 ELSE C00 THEN F-N @ 1 AND F-N @ 3 AND 1+ 4 THEN F-PIECES ;
: F-DRIP   ( -- ) \ 400 bytes are promised, one comes every 100 ms
  TICKS DRIP-AT @ - HZ A / U< IF EXIT THEN  TICKS DRIP-AT !
  CH-US 10 + @ CH> !  F-N @ 0= IF 1 F-N ! 400 CH-HEAD ! CH-HEAD 14 CH-PUT ELSE F-NOTE 1 CH-PUT THEN
  DSB CH> @ CH-US 10 + ! ;
: F-HEARS  ( -- )
  F-IN 4 + @ DUP 2 = IF DROP 1 F-HELLO ! EXIT THEN
  DUP 4 = F-IN 24 + @ 31 = AND IF DROP F-IN 28 + @ 101 = F-IN 2C + @ 1 = AND F-IN 30 + @ IPA-PORT = AND NOT-OK
    1 F-IPA !  20 F-ASK[ 10 1 1 VALUE, ]Q 1 731 IPA-PORT F-POST EXIT THEN
  DUP 4 = IF DROP F-IN 24 + @ E = F-IN 28 + @ 1 = AND F-IN 2C + @ 1 = AND F-IN 30 + @ FILES-PORT = AND NOT-OK 1 F-FILES ! EXIT THEN
  DUP 7 = IF DROP F-IN 24 + @ 1 = F-IN 28 + @ FILES-PORT = AND F-GO-ON ! EXIT THEN
  1 = 0= IF 1 F-ODD +! EXIT THEN
  F-IN 1C + @ DUP 731 = IF DROP F-IPA @ 1 = IF F-IN 23 + W@ 20 = RES 0= AND NOT-OK 2 F-IPA !
      23 F-ASK[ ]Q 1 731 IPA-PORT F-POST ELSE RES 10001 = NOT-OK 3 F-IPA !
      OLD @ 3 = IF 2 702 F-SERVICE B 70B F-SERVICE THEN THEN EXIT THEN
  DUP 700 = IF DROP  FLOOD @ IF -1 F-OUT +! EXIT THEN
    F-IN 21 + W@ F-TXN @ = F-WAITS @ AND NOT-OK  0 F-WAITS !
    F-STEP @ 1- 8 * SCRIPT + 4 + @ ?DUP IF EXECUTE ELSE 0 NOT-OK THEN EXIT THEN  F-ASKED ;
\ The older channel: service 0 gives out clients, 32 for 2 and 3B for B, the first time not yet
: F-CLIENT ( -- ) \ 0 number message 2 size 2, then 1 size 2 service
  F-IN 8 + W@ 21 = IF  F-IN A + W@ 0= NOT-OK
    Q-OUT Q> !  1 1 Q, F-IN 7 + C@ 1 Q, 21 2 Q, 15 2 Q, 0 2 4 VALUE, 1 1 Q, B 2 Q, 2 1 Q, 2 1 Q, 1 4 Q, B 1 Q, 1 4 Q,
    Q-OUT Q> @ OVER - 0 0 MUX-POST EXIT THEN
  F-IN 6 + C@ 0= F-IN 8 + W@ 22 = AND F-IN A + W@ 4 = AND F-IN C + C@ 1 = AND NOT-OK
  1 F-CLIENTS +!  Q-OUT Q> !  1 1 Q,  F-IN 7 + C@ 1 Q,  22 2 Q,
  F-CLIENTS @ 3 < IF 7 2 Q, 1F0001 ELSE C 2 Q, 0 THEN 2 4 VALUE,
  F-CLIENTS @ 3 < 0= IF F-IN F + C@ DUP 30 + 8 LSHIFT OR 1 2 VALUE, THEN
  Q-OUT Q> @ OVER - 0 0 MUX-POST ;
: F-OLD    ( -- )
  F-PORT @ 0= IF EXIT THEN
  F-CH2 CHAN !  CH-US @ 1 = IF CH-IT @ IF 2 CH-US ! THEN EXIT THEN  CH-IT @ 2 = 0= IF EXIT THEN
  PACKET KEPT 1000 COPY  CH-PACKET  PACKET F-IN 1000 COPY  KEPT PACKET 1000 COPY
  DUP 0= IF DROP EXIT THEN  F-IN C@ 1 = SWAP 1- F-IN 1+ W@ = AND F-IN 3 + C@ 0= AND NOT-OK
  F-IN 4 + C@ 0= IF F-CLIENT EXIT THEN  F-IN 4 + C@ DUP 30 + F-IN 5 + C@ = NOT-OK
  F-IN 6 + F-LETTER 40 MOVE  F-LETTER F-IN 20 + 40 MOVE  700 + DUP F-IN 1C + !
  1 F-BY-OLD ! F-ASKED 0 F-BY-OLD ! ;
VARIABLE WITH-SCRIPT
: F-TURN   ( -- ) \ it says nothing before it is greeted
  SM 30000 + @ 9 = 0= IF EXIT THEN
  F-CH CHAN !  CH-US @ 1 = IF CH-IT @ IF 2 CH-US ! THEN EXIT THEN
  CH-IT @ 2 = 0= IF EXIT THEN
  F-OPEN @ 0= IF 1 F-OPEN ! F-NOTE 14 ERASE 2 F-NOTE ! F-NOTE 14 2 FFFF FFFF F-POST EXIT THEN
  FLOOD @ 3 = F-FILES @ AND IF F-DRIP EXIT THEN
  PACKET KEPT 1000 COPY  CH-PACKET  PACKET F-IN 1000 COPY  KEPT PACKET 1000 COPY
  IF F-HEARS EXIT THEN
  F-HELLO @ F-FILES @ AND F-WAITS @ 0= FLOOD @ 0= 0= OR AND 0= IF EXIT THEN
  FLOOD @ IF F-FLOOD EXIT THEN
  WITH-SCRIPT @ F-STEP @ STEPS < AND IF F-STEP @ 1 F-STEP +! 8 * SCRIPT + @ EXECUTE EXIT THEN
  F-STEP @ 100 < IF 100 F-STEP !  10 710 F-SERVICE  OLD @ IF 2F 72F F-SERVICE EXIT THEN  SILENT @ 0= IF 2 702 F-SERVICE THEN  B 70B F-SERVICE  3 703 F-SERVICE THEN ;
VARIABLE BUSY  0 BUSY !
: F-ALL    ( -- )
  LOADERS  PHASE @ 4 = IF
    F-CH @ 0= IF MAKE-CH THEN
    CHAN @ >R BELL @ >R  0 BELL !  F-TURN F-OLD  R> BELL ! R> CHAN ! THEN ;
VARIABLE HANG                      \ ms that the program hangs, so that nothing else runs
: FAKE-STEP ( -- ) \ in one go, as it stands for other machines
  BUSY @ IF EXIT THEN  1 HOLD +! 1 BUSY !  F-ALL
  PHASE @ 4 = IF HANG @ 0 HANG ! MS THEN  0 BUSY !  -1 HOLD +! ;
' FAKE-STEP STEP !

\ --- the timer's interrupt: the fake phone has none, its controller is plain memory. But the
\ emulator has one, at 8000000 and 8010000, with the timer as 1B ---
: REAL-TIMER ( -- )
  401 1FE000 ! 600000 1FE004 ! FORGET-MAP
  8010000 ['] TIMER 30 + !  DI ['] TIMER 5 HANDLE  VECTORS DUP 800 + SYNC  1 COUNTDOWN EI
  0 8000418 PHYS !  8000000 8000100 PHYS !  1 8000000 PHYS !  FF 8010004 PHYS !  1 8010000 PHYS ! DSB ;
REAL-TIMER
: FRESH    ( -- ) \ as after a restart of the phone
  1 TAKE-WRITES ! 0 SLOW ! 0 CARD ! 0 FLOOD ! 0 BUSY ! 0 PHASE ! 0 STARTED ! 0 IN-PART ! 0 #RPM ! -1 NO-RPM ! 0 WRONG ! 0 #NOT-OK ! -1 MISSING ! 0 NOISY ! 0 BAD-ROM ! 0 BAD-SIGN ! 0 STINGY ! 0 M-HELD !
  MBOX 20 ERASE  1 GCC 1680 + !  0 GCC 284 + ! 8 GCC 1484 + !  0 M-STATE !  0 Q6 30 + !  4 Q6 14 + ! 0 Q6 20 + !
  F-CH 14 ERASE  0 F-STEP ! 0 F-WAITS ! 0 F-HELLO ! 0 F-FILES ! 0 F-GO-ON ! 0 OLD ! 0 F-PORT ! 0 F-BY-OLD ! 0 F-IPA ! 0 F-CLIENTS ! F-CH2 14 ERASE 0 F-ODD ! 0 F-LOC ! 0 F-ONLINE !
  0 STUBBORN ! 0 SILENT ! 0 F-SIM ! 1 F-MODE ! 0 WITH-SCRIPT ! 0 F-OUT ! 0 F-N ! 0 HANG ! 0 MAY-LISTEN ! 1 SIM-OUT !  MAKE-SM ;
: ALL-OFF? ( -- f ) \ in reset, clocks as before, its rail off
  GCC 1680 + @ 1 =  GCC 284 + @ 0= AND  GCC 1484 + @ 8 = AND  M-STATE @ 0= AND
  #RPM @ 1- SMPA 7 0 RPM? AND  DATA-ON @ 0= AND ;
: CLEAN?   ( -- f ) M-MAP COPY-AT A00000 0 ONLY?  OPEN-AT PHYS OPEN-SIZE 0 ONLY? AND ;
: AFTER    ( -- ) ALL-OFF? S" all is off" CHECK  CLEAN? S" the copies are gone" CHECK
  DISC 800000 CRC32 DISC-SUM = S" the storage is as before" CHECK  WRONG @ 0= S" nothing too early" CHECK
  BELL @ 100 = CH-KIND @ 1 = AND S" the sound's channel is as before" CHECK ;

\ --- the tests ---
: T-POWER FRESH POWER-TEST ALL-OFF? S" power: all off again" CHECK
  0 SMPA 2 1 RPM?  1 SMPA 1 1 RPM? AND  2 LDOA C 1 RPM? AND  3 SMPA 7 1 RPM? AND  4 6766636D 0 1 RPM? AND S" power: in the right order" CHECK
  RPMS C + @ 6 = RPMS 3C + @ F4240 = AND S" power: the right voltages" CHECK
  FRESH 1 NO-RPM ! POWER-TEST #RPM @ 1 = M-STATE @ 0= AND S" power: stops when the RPM refuses" CHECK ;
: T-LOADER FRESH LOADER-TEST ALL-OFF? S" loader: all off again" CHECK WRONG @ 0= S" loader: nothing too early" CHECK
  M-HELD @ 0= S" loader: gives its memory back" CHECK
  FRESH 1 STINGY ! LOADER-TEST ['] LOADER-TEST CATCH 0= 0= S" loader: not twice if it keeps it" CHECK ALL-OFF? S" loader: all off" CHECK
  FRESH 1 BAD-ROM ! LOADER-TEST ALL-OFF? S" loader: also when the ROM refuses" CHECK ;
: T-COPY FRESH COPY-TEST CLEAN? S" copy: gone afterwards" CHECK
  FRESH M-MAP COPIES-IN S" copy: good" CHECK  3 COPY# 20 + @ 20000 = S" copy: the small one" CHECK
  1 NOISY ! COPIES-IN 0= S" copy: refused when two readings differ" CHECK ;
: T-FILES FRESH 1 WITH-SCRIPT ! MODEM-TEST F-STEP @ 100 = S" files: all was asked" CHECK
  ITS-BITS 6 = 1AC MODEM-ITEM DROP DUP C + @ 10010 = SWAP 14 + S" master-kernel" SAME AND AND S" the second greeting" CHECK
  #NOTES @ 7 > S" what changed was noted" CHECK AFTER
  F-ODD @ 0= S" it is asked nothing else" CHECK  F-ONLINE @ 0= S" never online" CHECK ;
: T-LOUD FRESH 0 F-MODE ! MODEM-TEST FIRST-MODE @ 0= F-MODE @ 1 = AND S" online at the start: low power at once" CHECK AFTER ;
: T-STUBBORN FRESH 0 F-MODE ! 1 STUBBORN ! ['] MODEM-TEST CATCH 0= 0= S" it refuses low power: off" CHECK AFTER ;
: T-SILENT FRESH 1 SILENT ! 7D0 MOST-MS ! ['] MODEM-TEST CATCH 0= 0= S" no mode in time: off" CHECK  RESET-AT @ RELEASED @ - >MS 7D0 U< S" within the limit" CHECK  1388 MOST-MS ! AFTER ;
: T-OLD   FRESH 1 OLD ! 0 F-MODE ! MODEM-TEST  F-PORT @ F-MODE @ 1 = AND S" older channel: asked for, low power by it" CHECK
  FIRST-MODE @ 0= F-ONLINE @ 0= AND S" older channel: it said its mode" CHECK  MUX-LIST C@ 2 = MUX-LIST 2 + C@ B = AND S" older channel: which services" CHECK  F-IPA @ 0= S" older channel: nothing more was tried" CHECK
  F-ODD @ 0= S" older channel: nothing odd" CHECK AFTER
  FRESH 3 OLD ! MODEM-TEST F-IPA @ 3 = IPA-ASKED @ 2 = AND S" refused: our data service is offered, says yes to 20 only" CHECK AFTER
  FRESH 2 OLD ! 1388 MOST-MS ! ['] MODEM-TEST CATCH 0= 0= S" neither helps: off" CHECK
  RESET-AT @ RELEASED @ - >MS 1388 U< S" within the limit" CHECK AFTER ;
\ only looking: nothing is ever set, whichever way it goes
VARIABLE S-N  VARIABLE S-A  VARIABLE S-U
: STEP?    ( n a u -- f ) \ was this noted?
  S-U ! S-A ! S-N !  STEP-LIST #STEPS @ FOR
    DUP 4 + @ S-N @ =  OVER C + @ S-U @ = AND IF DUP 8 + @ S-A @ S-U @ SAME IF DROP R> DROP -1 EXIT THEN THEN
  10 + NEXT DROP 0 ;
: LOOKS    ( error? a u -- ) \ run it; its first bytes are the same, nothing was set, all is off
  >R >R >R  F-MODE @ >R  ['] MODEM-LOOK CATCH 0= 0=  F-MODE @ R> = F-ONLINE @ 0= AND F-ODD @ 0= AND S" nothing is set" CHECK
  CORE-SAME? S" the first bytes are the same" CHECK  R> = R> R> CHECK  #STEPS @ S" steps are noted" CHECK AFTER ;
: T-LOOK
  FRESH 0 GCC 1680 + !  1 OLD ! 0 S" look: mode, SIM and network by the older channel" LOOKS
  1 S" its mode: 1 radio off, 0 on" STEP? 1 S" its mode at the end" STEP? AND S" look: the mode" CHECK
  0 S" SIM: 0 none, 1 a card, 2 error" STEP? 0 S" registered: 0 no, 1 yes, 2 searching" STEP? AND 1 S" radios in use" STEP? AND S" look: SIM and network" CHECK
  F-IPA @ 0= S" look: nothing more was tried" CHECK
  ['] MODEM-LOOK CATCH 0= 0= M-STATE @ 0= AND S" look: not twice" CHECK
  FRESH 0 S" look: by the router alone" LOOKS
  FRESH 1 OLD ! 0 F-MODE ! -1 S" look: its radio is on: off at once" LOOKS  UIM? 0= 0 S" places for a SIM" STEP? 0= AND DROP
  MS-UP DROP RESET-AT @ RELEASED @ - >MS DUP .D 7D0 U< S" look: within 2 s" CHECK
  FRESH 1 OLD ! 1 F-SIM ! -1 S" look: a SIM: off at once" LOOKS
  FRESH 4 OLD ! 0 S" look: refused, but not after the data engine's service" LOOKS  30 S" its answer: 0 yes, FFFF none" STEP? S" look: the refusal is noted" CHECK ;
: T-LOOK2
  FRESH 3 OLD ! 0 S" look: by the data engine's service" LOOKS  IPA-ASKED @ 2 = S" look: what it asked there" CHECK
  FRESH 1388 MOST-MS ! 2 OLD ! -1 S" look: nothing helps: off" LOOKS  RESET-AT @ RELEASED @ - >MS DUP .D 1388 U< S" within the limit" CHECK
  FRESH 0 TAKE-WRITES ! 1 WITH-SCRIPT ! -1 S" look: it wants to write" LOOKS
  #WRITTEN @ 0= 1 S" wants to write a file, not answered" STEP? AND S" look: not a byte, no answer" CHECK ;
\ 2 seconds at most, whatever it does
: IN-TIME  ( a u -- ) RELEASED @ RESET-AT @ SWAP - >MS DUP .D ." ms " MOST-MS @ U< ROT ROT CHECK ;
: T-TIME   ( flood hang a u -- ) >R >R  FRESH 1 SILENT ! 7D0 MOST-MS !  HANG ! FLOOD !
  ['] MODEM-TEST CATCH 0= 0= S" it ends with an error" CHECK  R> R> IN-TIME  1388 MOST-MS ! AFTER ;
: T-BIG    1 0 S" wishes for 24 MB each: off in time" T-TIME ;
: T-MANY   2 0 S" wishes for all files without end: off in time" T-TIME ;
: T-DRIP   3 0 S" a letter that comes a byte at a time: off in time" T-TIME ;
: T-HANG   0 FA0 S" our program hangs: the modem is off in time" T-TIME ;
\ The limit of the phone, 8 seconds, with all that can go wrong
: T-EIGHT  ( flood hang slow a u -- ) >R >R  FRESH 1F40 MOST-MS !  1 SILENT !  SLOW ! HANG ! FLOOD !
  ['] MODEM-LOOK CATCH 0= 0= S" 8 s: it ends with an error" CHECK  STRUCK IF ." the second guard " THEN  R> R> IN-TIME  1388 MOST-MS ! AFTER ;
: T-8DRIP  3 0 0 S" 8 s: a letter without end" T-EIGHT ;
: T-8HANG  0 2710 0 S" 8 s: our program hangs" T-EIGHT ;
: T-8SLOW  0 0 BB8 S" 8 s: the pieces load slowly" T-EIGHT ;
: T-8STUCK 0 0 -2328 S" 8 s: a piece never ends" T-EIGHT ;
: T-LOST   FRESH 1F40 MOST-MS ! 1 OLD ! MODEM-LOOK ;
: T-SIGN FRESH 1 BAD-SIGN ! ['] MODEM-TEST CATCH 0= 0= S" a refused list: off" CHECK AFTER
  FRESH 2 BAD-SIGN ! ['] MODEM-TEST CATCH 0= 0= S" a refused piece: off" CHECK AFTER
  FRESH 4 MISSING ! ['] MODEM-TEST CATCH 0= 0= S" a missing piece: off" CHECK PHASE @ 4 < S" and not started" CHECK AFTER ;
: T-WILD FRESH D400000 ELF 34 + 80 + C + ! ['] MODEM-TEST CATCH 0= 0= S" a piece outside its memory: off" CHECK
  7400000 ELF 34 + 80 + C + ! PHASE @ 4 < STARTED @ 0= AND S" and not started" CHECK AFTER
  FRESH 7202000 ELF 34 + 80 + C + ! ['] MODEM-TEST CATCH 0= 0= S" pieces that overlap: off" CHECK 7400000 ELF 34 + 80 + C + ! AFTER ;
: T-GUARDS FRESH 0 SIM-OUT ! ['] MODEM-TEST CATCH 0= 0= #RPM @ 0= AND S" SIM not out: nothing happens" CHECK
  FRESH ['] START-MODEM CATCH 0= 0= #RPM @ 0= AND S" not without its guard: nothing happens" CHECK
  FRESH 1 NOISY ! ['] MODEM-TEST CATCH 0= 0= #RPM @ 0= AND S" bad copies: nothing happens" CHECK
  FRESH 5 ['] CELLS CATCH 0= 0= #RPM @ 0= AND S" no leave to listen: nothing happens" CHECK SP@ DROP ;
: T-GPS FRESH 2 SATELLITES F-LOC @ F = S" GPS: alone, satellites only, on, off" CHECK STRONGEST @ 2A = S" GPS: the strongest" CHECK AFTER
  FRESH 0 F-MODE ! 2 ['] SATELLITES CATCH 0= 0= F-LOC @ 0= AND S" GPS: not if it came up online" CHECK AFTER ;
: T-CELLS FRESH 1 MAY-LISTEN ! 2 CELLS F-ONLINE @ 1 = F-MODE @ 1 = AND S" cells: online once, then low power" CHECK AFTER
  FRESH 1 MAY-LISTEN ! 1 F-SIM ! 2 ['] CELLS CATCH 0= 0= F-ONLINE @ 0= AND S" cells: never with a SIM" CHECK AFTER ;
