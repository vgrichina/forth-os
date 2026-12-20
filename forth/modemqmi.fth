\ modemqmi.fth: Nexus 5X: starts the modem and talks to it, after modem.fth. Receive only.
\ It asks for its files, which it gets from copies in RAM, and it offers services, of which
\ we ask: 2 its operating mode, 10 the GPS receiver, B the SIM, 3 the networks in the air.
\     MODEM-TEST                     start, ask for the mode, low power, is there a SIM, off
\     MODEM-LOOK                     only reads: which way leads to its mode, SIM and network
\                                    service; sets no mode, and is off at once if the radio is on
\     n SATELLITES                   for n seconds, in low power
\ Both want 1 SIM-OUT ! first: SIM taken out, phone in a metal box for the first start.
\     n CELLS                        see below: a decision of its own
\ Sources: the stock kernel (smd.c, ipc_router), linux-msm's rmtfs, libqmi's tables.
HEX
VARIABLE SIM-OUT  0 SIM-OUT !

\ --- the channel: that of adsp.fth, with the modem's partition and bell ---
14 BUFFER MODEM-CH
VARIABLE IN-PART
VARIABLE BEGUN                     \ when the last piece was announced: from then on it can run
: .D       ( n -- ) BASE @ SWAP DECIMAL . BASE ! ;
: >MS      ( ticks -- ms ) HZ 3E8 / / ;
: MS-UP    ( -- ms ) TICKS BEGUN @ - >MS ;
\ What happened when: ms, a number, a text
40 CONSTANT MOST-STEPS   MOST-STEPS 10 * BUFFER STEP-LIST   VARIABLE #STEPS  0 #STEPS !
: M-STEP   ( n a u -- )
  #STEPS @ MOST-STEPS < 0= IF 2DROP DROP EXIT THEN
  #STEPS @ 10 * STEP-LIST + >R  R@ C + !  R@ 8 + !  R@ 4 + !  MS-UP R> !  1 #STEPS +! ;
: .STEPS   ( -- ) \ in ms after its program began
  STEP-LIST #STEPS @ FOR DUP @ .D ." ms " DUP 8 + @ OVER C + @ TYPE ." : " DUP 4 + @ U. CR 10 + NEXT DROP ;
VARIABLE M-BY  0 M-BY !                \ ms after the start by which all must be answered, or 0
: TIME-LEFT ( -- ms ) M-BY @ MS-UP - 0 MAX ;
: PATIENCE ( -- ms ) M-BY @ IF TIME-LEFT 7D0 MIN ELSE 7D0 THEN ;
: WITH-MODEM ( xt -- ) \ the ADSP's settings are back afterwards, also after an error
  WAITS @ >R  PATIENCE HZ 3E8 / * WAITS !  CHAN @ >R PART-AT @ >R CH-KIND @ >R BELL @ >R  0 CH-KIND !  1000 BELL !  IN-PART @ PART-AT !  MODEM-CH CHAN !
  CATCH  R> BELL ! R> CH-KIND ! R> PART-AT ! R> CHAN ! R> WAITS ! THROW ;
\ New items in the shared memory, as smem_alloc does it, under lock 3 of those in hardware.
\ Its head has at C4 where free room starts and at C8 how much there is
FD484180 PHYS CONSTANT SMEM-LOCK
: LOCKED?  ( -- f ) 1 SMEM-LOCK ! DSB SMEM-LOCK @ 1 = ;
: SMEM-NEW ( n u -- ) \ u a multiple of 8; what is there already stays
  ['] LOCKED? 64 M-WAIT 0= IF S" the shared memory is locked" ERROR THEN
  OVER 10 * D0 + SMEM @ + >R  NIP           ( u )
  R@ @ 0= OVER SMEM @ C8 + @ 1+ U< AND IF
    SMEM @ C4 + @ 2DUP R@ 4 + !  R@ 8 + !   \ where, how long
    SMEM @ + OVER ERASE DSB  1 R@ ! DSB
    DUP SMEM @ C4 + +!  NEGATE SMEM @ C8 + +! DSB
  ELSE DROP THEN  R> DROP  0 SMEM-LOCK ! DSB ;
\ A cell of state for each part, and for each of them and each reader which bits ring. How
\ many of both the bootloader has noted in item 1A3, else 3 and 8. We want 49 of the modem's
: SIZES    ( -- readers parts ) 1A3 SMEM-ITEM 8 U< IF DROP 3 8 ELSE DUP @ SWAP 4 + @ THEN ;
: EVEN     ( cells -- bytes ) 1+ 2 / 8 * ;
: GREETING ( -- )
  SMEM @ 0= IF SMEM-ON 0= IF S" no shared memory" ERROR THEN THEN
  SIZES 2DUP 20 U< SWAP 20 U< AND 0= IF S" an odd greeting" ERROR THEN
  DUP EVEN 55 SWAP SMEM-NEW  * EVEN 14D SWAP SMEM-NEW
  55 SMEM-ITEM SIZES NIP EVEN = 0= SWAP 0= OR  14D SMEM-ITEM SIZES * EVEN = 0= SWAP 0= OR OR IF S" no room for a greeting" ERROR THEN
  49 14D SMEM-ITEM DROP SIZES DROP 4 * + ! DSB ;
\ The second greeting, "SMP2P": an item of ours and one of its own in the part of the shared
\ memory that is only for us two. Head: $SMP, version and kinds, from and to, room for 10
\ entries and how many are used, flags; then entries: a name of 10 and a cell of bits
: MODEM-PART? ( -- f ) IN-PART @ 0= IF PART-AT @ >R  1 PART-OF IF PART-AT @ IN-PART ! THEN  R> PART-AT ! THEN  IN-PART @ 0= 0= ;
: MODEM-ITEM ( type -- a u | 0 0 ) PART-AT @ >R  IN-PART @ PART-AT !  SHARED  R> PART-AT ! ;
: PART-NEW ( type u -- ) \ as alloc_item_secure does it; what is there already stays
  OVER MODEM-ITEM NIP IF 2DROP EXIT THEN
  ['] LOCKED? 64 M-WAIT 0= IF S" the shared memory is locked" ERROR THEN
  DUP 7 + -8 AND  IN-PART @ 10 + @ IN-PART @ C + @ - OVER 10 + U< IF 2DROP DROP ELSE
    IN-PART @ DUP C + @ + >R  R@ OVER 10 + ERASE       ( type u room )
    DUP R@ 4 + !  DUP ROT - R@ 8 + !  SWAP 10 LSHIFT A5A5 OR R> ! DSB
    10 + IN-PART @ C + +! DSB
  THEN  0 SMEM-LOCK ! DSB ;
: RING-2   ( -- ) DSB 4000 F900D008 PHYS ! ;
: GREETING-2 ( -- )
  MODEM-PART? 0= IF EXIT THEN  1AC 154 PART-NEW  1AC MODEM-ITEM 154 < IF DROP EXIT THEN
  504D5324 OVER !  10000 OVER 8 + !  10 OVER C + !  0 OVER 10 + ! DSB  101 SWAP 4 + ! RING-2 ;
: GREET-2  ( -- ) \ when its item is there, agree on the kinds and add our entry, of bits 0: do not stop
  IN-PART @ 0= IF EXIT THEN  1B3 MODEM-ITEM 14 < IF DROP EXIT THEN  4 + @    ( its kinds )
  DUP FF AND 1 = OVER 200 U< AND 0= IF DROP EXIT THEN
  1AC MODEM-ITEM 154 < IF 2DROP EXIT THEN  DUP C + @ 10 = 0= IF 2DROP EXIT THEN >R
  R@ 4 + !  7473616D R@ 14 + !  6B2D7265 R@ 18 + !  656E7265 R@ 1C + !  6C R@ 20 + !  DSB   \ master-kernel
  10010 R> C + ! RING-2 ;
: ITS-BITS ( -- n | -1 ) \ slave-kernel: 1 it failed, 2 ready, 4 power and clocks are its own now, 8 stopped
  IN-PART @ 0= IF -1 EXIT THEN  1B3 MODEM-ITEM 154 < IF DROP -1 EXIT THEN
  14 + 10 FOR DUP @ 76616C73 = IF 10 + @ R> DROP EXIT THEN 14 + NEXT DROP -1 ;
\ Bits that say how far each side is, ours and then its: 1 it runs, 8 its channels are ready
: GREET    ( -- )
  SMEM @ 0= IF EXIT THEN
  55 SMEM-ITEM 8 U< IF DROP EXIT THEN >R
  R@ 4 + @ 1 AND IF
    R@ @ 1 OR R@ 4 + @ 8 AND OR  DUP R@ @ = IF DROP ELSE R@ ! DSB 2000 F900D008 PHYS ! THEN
  THEN R> DROP ;

\ --- letters: a head of 8 cells, then the text ---
\ version 1, type, from node and port, please confirm, size, to node and port. We are node 1
120 BUFFER LETTER
VARIABLE MDM-NODE
: POST     ( a u type port node port -- ) \ from a port of ours
  LETTER 1C + ! LETTER 18 + ! LETTER C + ! LETTER 4 + !
  1 LETTER !  1 LETTER 8 + !  0 LETTER 10 + !
  100 MIN DUP LETTER 14 + !  DUP >R LETTER 20 + SWAP MOVE  LETTER R> 23 + -4 AND CH-SEND ;
CREATE NOTICE 14 ALLOT             \ what the routers tell each other
: NOTIFY   ( a b c d kind -- )
  NOTICE ! NOTICE 10 + ! NOTICE C + ! NOTICE 8 + ! NOTICE 4 + !
  NOTICE 14 NOTICE @ FFFF MDM-NODE @ FFFF POST ;
5000 CONSTANT FILES-PORT   4000 CONSTANT MY-PORT   5001 CONSTANT IPA-PORT

\ --- the services that it offers ---
40 CONSTANT MOST-SERVICES
MOST-SERVICES 10 * BUFFER SERVICES  VARIABLE #SERVICES     \ number, node, port, ms
: SERVICE  ( number -- a | 0 )
  SERVICES #SERVICES @ FOR 2DUP @ = IF NIP R> DROP EXIT THEN 10 + NEXT 2DROP 0 ;
: SERVICE+ ( a -- ) \ number, instance, node, port
  #SERVICES @ MOST-SERVICES < OVER @ SERVICE 0= AND 0= IF DROP EXIT THEN
  #SERVICES @ 10 * SERVICES + >R  MS-UP R@ C + !  DUP @ R@ !  DUP 8 + @ R@ 4 + !  C + @ R> 8 + !  1 #SERVICES +! ;

\ --- messages, "QMI": kind, number 2, message 2, size 2, then values: type, size 2, value ---
100 BUFFER Q-OUT   VARIABLE Q>
: Q,       ( n bytes -- ) FOR DUP Q> @ C! 1 Q> +! 8 RSHIFT NEXT DROP ;
: Q[       ( number message kind -- ) Q-OUT Q> !  1 Q,  SWAP 2 Q,  2 Q,  0 2 Q, ;
: VALUE,   ( n type bytes -- ) SWAP 1 Q,  DUP 2 Q,  Q, ;
: ]Q       ( -- a u )
  Q> @ Q-OUT - DUP 7 - DUP Q-OUT 5 + C! 8 RSHIFT Q-OUT 6 + C!  Q-OUT SWAP ;
VARIABLE IN-AT   VARIABLE IN#      \ the values of what came
: OPENED   ( a u -- ok? ) \ is it a message?
  DUP 7 < IF 2DROP 0 EXIT THEN  7 - IN# !  DUP 7 + IN-AT !  5 + W@ IN# @ = ;
VARIABLE V#
: VALUE-OF ( type -- a u | 0 0 )
  >R IN-AT @ IN# @ BEGIN DUP 2 > WHILE              ( a left )
    OVER 1+ W@ 3 + V# !  V# @ OVER > IF 2DROP R> DROP 0 0 EXIT THEN
    OVER C@ R@ = IF DROP 3 + V# @ 3 - R> DROP EXIT THEN
    V# @ - SWAP V# @ + SWAP
  REPEAT 2DROP R> DROP 0 0 ;
: CELL-OF  ( type -- n ok? ) VALUE-OF 4 = IF @ -1 ELSE DROP 0 0 THEN ;
: BYTE-OF  ( type -- n | -1 ) VALUE-OF IF C@ ELSE DROP -1 THEN ;

\ --- its files ---
\ Each answer is an error, 0 none, 1 no, 2 not understood, and perhaps a value of type 10.
\ It reads and writes in units of 200 between a copy and OPEN-AT; nothing else is touched
VARIABLE M-ANSWER   VARIABLE ANSWER#
20 C * BUFFER WISHES               \ the first 20: ms when it came and when it was done, which
VARIABLE TAKE-WRITES  0 TAKE-WRITES !      \ may it write to our copies in RAM? If not, no answer, only a note
VARIABLE #ASKED   VARIABLE #REFUSED   VARIABLE #WRITTEN
: FILE-NAMED ( a u -- i | -1 )
  DUP IF 2DUP 1- + C@ 0= IF 1- THEN THEN            \ perhaps with a 0 at the end
  4 FOR R@ 1- COPY# DUP C@ >R 1+ R> ( a u a' u' ) >R OVER R> = IF
      >R 2DUP R> SWAP SAME? ELSE DROP 0 THEN
    IF 2DROP R> 1- EXIT THEN NEXT 2DROP -1 ;
: OPEN-FILE ( -- error )
  1 VALUE-OF DUP 0= IF 2DROP 2 EXIT THEN  FILE-NAMED DUP 0< IF DROP 1 EXIT THEN
  DUP COPY# 20 + @ 0= IF DROP 1 EXIT THEN
  1 OVER COPY# 28 + !  1+ M-ANSWER ! 4 ANSWER# ! 0 ;
: CALLER   ( -- i error ) \ it names a file by the number that it got
  1 CELL-OF 0= IF 2 EXIT THEN  1- DUP 4 U< 0= IF 1 EXIT THEN  DUP COPY# 28 + @ 0= 1 AND ;
: CLOSE-FILE ( -- error ) CALLER DUP IF NIP EXIT THEN  0 ROT COPY# 28 + ! ;
: GIVE-ROOM ( -- error )
  2 CELL-OF 0= IF DROP 2 EXIT THEN  OPEN-SIZE 1+ U< 0= IF 1 EXIT THEN
  OPEN-AT M-ANSWER ! 8 ANSWER# ! 0 ;
: FILE-STATE ( -- error ) CALLER NIP DUP 0= IF 0 M-ANSWER ! 1 ANSWER# ! THEN ;
VARIABLE IO-FILE   VARIABLE IO-WRITES
: IO-FITS? ( a -- f ) \ first unit, place in memory, units
  DUP @ OVER 8 + @ IO-FILE @ COPY# 20 + @ 9 RSHIFT FITS?  OVER 8 + @ OPEN-SIZE 9 RSHIFT 1+ U< AND
  IF DUP 4 + @ OPEN-AT - SWAP 8 + @ 9 LSHIFT OPEN-SIZE FITS? ELSE DROP 0 THEN ;
: M-IO       ( a -- )
  DUP @ 9 LSHIFT IO-FILE @ COPY-OF +  OVER 4 + @ PHYS  ROT 8 + @ 9 LSHIFT >R
  IO-WRITES @ IF SWAP R@ #WRITTEN +! THEN  R> M-COPY DSB ;
: MOVE-FILE ( -- error ) \ first look at all pieces, then move them
  CALLER DUP IF NIP EXIT THEN DROP IO-FILE !
  2 BYTE-OF DUP 2 U< 0= IF DROP 2 EXIT THEN IO-WRITES !
  3 VALUE-OF DUP 0= IF 2DROP 2 EXIT THEN  OVER C@ C * 1+ = 0= IF DROP 2 EXIT THEN
  DUP COUNT FOR DUP IO-FITS? 0= IF R> 2DROP DROP 1 EXIT THEN C + NEXT DROP
  COUNT FOR DUP M-IO C + NEXT DROP 0 ;
: FILE-ASKED ( message -- error )
  DUP 1 = IF DROP OPEN-FILE EXIT THEN   DUP 2 = IF DROP CLOSE-FILE EXIT THEN
  DUP 3 = IF DROP MOVE-FILE EXIT THEN   DUP 4 = IF DROP GIVE-ROOM EXIT THEN
  5 = IF FILE-STATE ELSE 2 THEN ;
: FILE-WISH ( a u -- ) \ a request; the answer goes back to where it came from
  OVER >R OPENED R> SWAP 0= OVER C@ OR IF DROP EXIT THEN        ( a )
  #ASKED @ 1F MIN C * WISHES + >R  MS-UP R@ !  DUP 3 + W@ R@ 8 + !
  1 #ASKED +!  0 ANSWER# !
  DUP 3 + W@ 3 =  2 BYTE-OF 1 = AND  TAKE-WRITES @ 0= AND IF
    DROP R> DROP  1 S" wants to write a file, not answered" M-STEP EXIT THEN
  DUP 1+ W@ OVER 3 + W@ 2 Q[  3 + W@ FILE-ASKED  MS-UP R> 4 + !
  DUP IF 1 #REFUSED +! 0 ANSWER# ! 10 LSHIFT 1 OR THEN  2 4 VALUE,
  ANSWER# @ IF M-ANSWER @ 10 ANSWER# @ VALUE, THEN
  ]Q 1 FILES-PORT PACKET 8 + @ PACKET C + @ POST ;

\ --- questions to it ---
VARIABLE ASKING#   VARIABLE ASKED-OF   VARIABLE M-ANSWERED   VARIABLE REFUSAL
VARIABLE NEWS-TO  0 NEWS-TO !      \ ( message -- ) for what it tells unasked
: FROM-IT? ( node port -- f ) \ is it from the one that we asked?
  ASKED-OF @ DUP IF >R R@ 8 + @ = SWAP R> 4 + @ = AND ELSE DROP 2DROP 0 THEN ;
: M-REPLY    ( a u node port -- )
  FROM-IT? >R OVER C@ >R OVER >R OPENED R> R> ROT 0= IF 2DROP R> DROP EXIT THEN    ( a kind )
  DUP 4 = IF DROP R> DROP 3 + W@ NEWS-TO @ ?DUP IF EXECUTE ELSE DROP THEN EXIT THEN
  2 = SWAP 1+ @ ASKING# @ = AND R> AND IF -1 M-ANSWERED ! THEN ;

\ --- a service of ours for the engine for data, "IPA", in name only ---
\ Stock offers it and the modem registers there. We say yes to that (20) and no to all
\ else. We do not ask the modem to set the engine up (21): ours is not prepared for it
VARIABLE IPA-ASKED   VARIABLE IPA-FIRST   VARIABLE IPA-AT   \ how many, the first message, when
: IPA-WISH ( a u -- )
  OVER >R OPENED R> SWAP 0= OVER C@ OR IF DROP EXIT THEN        ( a )
  DUP 3 + W@  IPA-ASKED @ 0= IF DUP IPA-FIRST ! MS-UP IPA-AT ! THEN  1 IPA-ASKED +!  DUP S" asks our service for the data engine" M-STEP
  SWAP 1+ W@ OVER 2 Q[  20 = IF 0 ELSE 10001 THEN 2 4 VALUE,
  ]Q 1 IPA-PORT PACKET 8 + @ PACKET C + @ POST ;

\ --- the older way to ask: a second channel, for services that the router does not know ---
\ A letter there: 1, size 2 of what follows, 0, service, client, message. Client numbers come
\ from its service 0, whose messages have a number of one byte. Such a service stands in
\ SERVICES with node -1 and its client as port, so that ASK[ ]ASK finds the way
14 BUFFER MUX-CH                   \ as MODEM-CH
VARIABLE MUX-ON                    \ may we look for it?
VARIABLE MUX-MS                    \ when it was open, or 0
VARIABLE MUX-LAST                  \ when we asked last for a client
VARIABLE MUX-NO                    \ the last refusal
VARIABLE MUX-SEEN                  \ when its name was there
80 BUFFER MUX-LIST                 \ how many services it says it has, then their numbers
100 BUFFER MUX-OUT   VARIABLE MUX-N   10 BUFFER MUX-NOTE
: MUX-SEND ( a u service client -- ) \ only with its channel in CHAN
  MUX-OUT 5 + C!  MUX-OUT 4 + C!  0 MUX-OUT 3 + C!  1 MUX-OUT C!
  F0 MIN DUP 5 + DUP MUX-OUT 1+ C! 8 RSHIFT MUX-OUT 2 + C!  DUP >R MUX-OUT 6 + SWAP MOVE  MUX-OUT R> 6 + CH-SEND ;
CREATE CLIENT-WISH 0 , 0 , 0 ,     \ 0, number, message 22, size 4, type 1, size 1, service
: CLIENT-FOR ( service -- )
  DUP SERVICE IF DROP EXIT THEN  MUX-N @ 1+ FF AND 2 MAX DUP MUX-N !
  CLIENT-WISH 1+ C!  22 CLIENT-WISH 2 + C!  4 CLIENT-WISH 4 + C!  1 CLIENT-WISH 6 + C!  1 CLIENT-WISH 7 + C!
  CLIENT-WISH 9 + C!  CLIENT-WISH A 0 0 MUX-SEND ;
CREATE LIST-WISH 210100 , 0 ,      \ 0, number 1, message 21, size 0: which services are there?
: LIST-IN  ( -- ) \ a count, then 5 each: the number and two versions
  1 VALUE-OF DUP 0= IF 2DROP EXIT THEN  OVER C@ 5 * 1+ = 0= IF DROP EXIT THEN
  COUNT 7F MIN DUP MUX-LIST C!  MUX-LIST 1+ SWAP
  FOR OVER C@ OVER C! 1+ SWAP 5 + SWAP NEXT 2DROP ;
: CLIENT-IN ( u -- ) \ an answer of service 0
  5 - PACKET 5 + SWAP OPENED 0= IF EXIT THEN
  PACKET 6 + C@ 1 = PACKET 8 + W@ 21 = AND IF LIST-IN EXIT THEN
  PACKET 6 + C@ 1 = PACKET 8 + W@ 22 = AND 0= IF EXIT THEN
  2 VALUE-OF 4 = IF @ ELSE DROP 1 THEN ?DUP IF DUP MUX-NO @ = IF DROP ELSE DUP MUX-NO ! S" gives no client" M-STEP THEN EXIT THEN
  1 VALUE-OF 2 = 0= IF DROP EXIT THEN
  COUNT DUP 2 = OVER B = OR OVER 3 = OR 0= IF 2DROP EXIT THEN
  MUX-NOTE !  C@ MUX-NOTE C + !  -1 MUX-NOTE 8 + !  MUX-NOTE SERVICE+ ;
: MUX-IN   ( u -- )
  DUP D <  PACKET C@ 1 = 0= OR  OVER 1- PACKET 1+ W@ = 0= OR IF DROP EXIT THEN
  PACKET 4 + C@ 0= IF CLIENT-IN EXIT THEN
  PACKET 4 + C@ ASKED-OF @ DUP IF @ = ELSE 2DROP 0 THEN 0= IF DROP EXIT THEN
  6 - PACKET 6 + SWAP -1 PACKET 5 + C@ M-REPLY ;
: MUX-TURN ( -- ) \ under WITH-MODEM
  MUX-ON @ 0= IF EXIT THEN  MUX-CH CHAN !
  MUX-MS @ 0= IF
    S" DATA5_CNTL" CH-FIND 0< IF EXIT THEN  MUX-SEEN @ 0= IF MS-UP MUX-SEEN !  0 S" DATA5_CNTL is there" M-STEP THEN  WAITS @ HZ 4 / MIN WAITS !
    S" DATA5_CNTL" MUX-CH CH-OPEN 0= IF EXIT THEN  MS-UP MUX-MS !  0 S" DATA5_CNTL is open" M-STEP ." older channel after " MS-UP .D ." ms "
    LIST-WISH 6 0 0 MUX-SEND THEN
  10 BEGIN DUP IF CH-PACKET DUP IF MUX-IN M-ANSWERED @ 0= THEN ELSE 0 THEN WHILE 1- REPEAT DROP
  TICKS MUX-LAST @ - HZ 5 / U< 0= IF TICKS MUX-LAST !  2 CLIENT-FOR  B CLIENT-FOR  3 CLIENT-FOR THEN ;

\ --- what comes ---
VARIABLE M-HEARD                     \ letters so far
VARIABLE M-TOLD                      \ has it heard of our file service?
: CONTROL  ( type -- )
  DUP 2 = IF DROP PACKET 8 + @ MDM-NODE !  0 0 0 0 2 NOTIFY
    M-TOLD @ 0= IF 1 M-TOLD ! E 1 1 FILES-PORT 4 NOTIFY THEN EXIT THEN
  DUP 5 = PACKET 14 + @ 14 = AND IF DROP  PACKET 24 + @ S" takes back service" M-STEP EXIT THEN
  4 = PACKET 14 + @ 14 = AND IF PACKET 24 + SERVICE+ THEN ;
: ONE      ( -- f ) \ see to one letter
  CH-PACKET DUP 0= IF EXIT THEN
  DUP 20 < IF DROP -1 EXIT THEN  1 M-HEARD +!
  20 - PACKET 14 + @ U< PACKET @ 1 = 0= OR IF -1 EXIT THEN
  PACKET 10 + @ 1 AND IF PACKET 1C + @ PACKET 18 + @   \ it waits for a sign to go on
    SWAP 0 0 7 NOTIFY THEN
  PACKET 4 + @ DUP 1 = 0= IF CONTROL -1 EXIT THEN DROP
  PACKET 20 + PACKET 14 + @  PACKET 1C + @
  DUP FILES-PORT = IF DROP FILE-WISH -1 EXIT THEN  DUP IPA-PORT = IF DROP IPA-WISH -1 EXIT THEN
  MY-PORT = IF PACKET 8 + @ PACKET C + @ M-REPLY ELSE 2DROP THEN -1 ;
VARIABLE M-LINKED
: TALK     ( -- ) \ open the channel when it appears, then see to letters, up to the answer
  M-LINKED @ 0= IF
    IN-PART @ 0= IF MODEM-PART? 0= IF EXIT THEN  IN-PART @ PART-AT ! THEN
    S" IPCRTR" CH-FIND 0< IF EXIT THEN
    S" IPCRTR" MODEM-CH CH-OPEN 0= IF EXIT THEN  -1 M-LINKED !  ." channel after " MS-UP .D ." ms " THEN
  10 BEGIN DUP IF ONE M-ANSWERED @ 0= AND ELSE 0 THEN WHILE 1- REPEAT DROP ;

\ --- how far it got: what changes in some places, with the time; we only read them ---
\ 0 our state, 1 its state, 2 free room of all, 3 and 4 of us two, 5 a crash note,
\ 6 its bits above, 7 what waits for us at the interrupt controller: 1000000 its watchdog,
\ 2000000 a channel, 4000000 its state, 8000000 the second greeting
\ 8 how many channels it has made; 9 the same controller about the data engine, "IPA": 1000 its
\ pipes, 2000 itself. Its own registers we leave alone: without its clock a look there hangs us
: CHANNELS ( -- a ) D MODEM-ITEM DROP ;
: W-CHANS  ( -- n ) IN-PART @ DUP IF DROP 0 CHANNELS ?DUP IF 40 FOR DUP C@ IF SWAP 1+ SWAP THEN 20 + NEXT DROP THEN THEN ;
: W-IPA    ( -- n ) GICD 228 + @ 3000 AND ;
: .CHANNELS ( -- ) \ their names, in the order it made them
  IN-PART @ IF CHANNELS ?DUP IF ." its channels: " 40 FOR DUP C@ IF
    DUP 14 FOR DUP C@ DUP 1F > OVER 7F < AND IF EMIT ELSE DROP THEN 1+ NEXT DROP SPACE THEN 20 + NEXT DROP CR THEN THEN ;
: W-OURS   ( -- n ) 55 SMEM-ITEM DROP @ ;
: W-ITS    ( -- n ) 55 SMEM-ITEM DROP 4 + @ ;
: W-ROOM   ( -- n ) SMEM @ C4 + @ ;
: W-PART   ( -- n ) IN-PART @ DUP IF C + @ THEN ;
: W-PART2  ( -- n ) IN-PART @ DUP IF 10 + @ THEN ;
: W-CRASH  ( -- n ) 1A5 SMEM-ITEM NIP ;
: W-RINGS  ( -- n ) GICD 204 + @ F000000 AND ;
CREATE WATCHES ' W-OURS , ' W-ITS , ' W-ROOM , ' W-PART , ' W-PART2 , ' W-CRASH , ' ITS-BITS , ' W-RINGS , ' W-CHANS , ' W-IPA ,
A CONSTANT #WATCHES   #WATCHES 4 * BUFFER WERE   40 CONSTANT MOST-NOTES   MOST-NOTES C * BUFFER M-NOTES   VARIABLE #NOTES
\ Its three ways to the memory say when they are idle. For each 100 ms: looks, and how often busy
280 BUFFER LOOKS                   \ looks and three times busy, 28 times
VARIABLE HEAP-WAS
: NOTES-0  ( -- ) 0 #NOTES !  WERE #WATCHES FOR 5A5A5A5A OVER ! 4 + NEXT DROP  LOOKS 280 ERASE  W-ROOM HEAP-WAS ! ;
: M-BUSY?    ( -- )
  MS-UP 64 / 27 MIN 10 * LOOKS + 1 OVER +!
  M-PORTS 188 + @ 1 AND 0= 1 AND OVER 4 + +!  M-PORTS 208 + @ 1 AND 0= 1 AND OVER 8 + +!
  M-PORTS 288 + @ 1 AND 0= 1 AND SWAP C + +! ;
: M-WATCH    ( -- )
  SMEM @ 0= IF EXIT THEN  M-BUSY?
  #WATCHES FOR R@ 1- DUP 4 * WATCHES + @ EXECUTE          ( which value )
    OVER 4 * WERE + 2DUP @ = IF 2DROP DROP ELSE
      OVER SWAP !  #NOTES @ MOST-NOTES < IF
        #NOTES @ C * M-NOTES + >R  R@ 8 + !  R@ 4 + !  MS-UP R> !  1 #NOTES +!
      ELSE 2DROP THEN THEN NEXT ;
: .NOTES   ( -- ) \ numbers only, but the crash note: where in its program it stopped
  ." ms, which, value:" CR  M-NOTES #NOTES @ FOR DUP @ .D DUP 4 + @ . DUP 8 + @ U. ."  | " C + NEXT DROP CR
  ." each 100 ms: looks, ways busy:" CR
  LOOKS 28 FOR DUP @ IF DUP @ U. DUP 4 + @ U. DUP 8 + @ U. DUP C + @ U. ." | " THEN 10 + NEXT DROP CR
  ." new for all:" 1E8 FOR R@ 1- 10 * D0 + SMEM @ + DUP @ SWAP 4 + @ HEAP-WAS @ U< 0= AND IF R@ 1- U. THEN NEXT CR
  IN-PART @ IF ." between us, type and size:" CR PART-AT @ >R IN-PART @ PART-AT ! .SHARED R> PART-AT ! THEN
  1A5 SMEM-ITEM 50 MIN FOR DUP C@ DUP 1F > OVER 7F < AND IF EMIT ELSE DROP THEN 1+ NEXT DROP CR ;
: SERVE    ( -- ) PET GREET GREET-2 M-WATCH  ['] TALK WITH-MODEM  ['] MUX-TURN WITH-MODEM ;

\ --- starting it ---
VARIABLE STARTED  0 STARTED !      \ once until the phone restarts: the channels do not start again
VARIABLE ADMITTED                  \ all signatures were good
: LIST-OK? ( -- f ) MBA-SAYS DUP 3 = SWAP 0< OR ;
: ADD-UP   ( i -- ) M-PIECE 14 + @ MBOX 18 + @ + MBOX 18 + ! DSB ;
VARIABLE M-GUARDED  0 M-GUARDED !      \ only under MODEM-RUN, which switches off whatever happens
: ?SIM-OUT ( -- ) SIM-OUT @ 0= IF S" the SIM out and the metal box first, then 1 SIM-OUT !" ERROR THEN ;
: START-MODEM ( -- )
  ?SIM-OUT  M-GUARDED @ 0= IF S" only with MODEM-RUN" ERROR THEN
  STARTED @ IF S" only once until the phone restarts" ERROR THEN
  0 ADMITTED ! 0 M-LINKED ! 0 M-TOLD ! 0 M-HEARD ! 0 #SERVICES ! 0 #ASKED ! 0 #REFUSED ! 0 #WRITTEN ! 0 M-ANSWERED !
  0 #STEPS ! 0 MUX-ON ! 0 MUX-MS ! 0 MUX-SEEN ! 0 MUX-LIST C! 0 MUX-LAST ! 0 MUX-N ! 0 MUX-NO ! 0 IPA-ASKED ! 0 IPA-FIRST ! 0 IPA-AT ! 0 ASKED-OF !
  GREETING GREETING-2 NOTES-0  MBA-IN M-READ-LIST  M-POWER DUP IF DROP 1 DATA-ON ! 124F8 M-DATA THEN DUP IF DROP LOADER THEN
  0= IF S" no start" ERROR THEN
  0 MBOX 18 + !  OPEN-AT OPEN-SIZE + MBOX 10 + ! DSB  1 MBOX 8 + ! DSB
  ['] LIST-OK? 2710 M-WAIT DROP  MBA-SAYS 3 = 0= IF .MBOX S" the list of pieces is refused" ERROR THEN
  709 MDM-AT 32 BLOCKS FORGET-MAP  ['] M-LOAD M-ALL  DSB MDM-AT 32 M-UNMAP
  1 STARTED !  0 M-NEXT M-PLACE MBOX 14 + ! DSB  2 MBOX 8 + ! DSB
  ['] ADD-UP M-ALL  TICKS BEGUN ! ;
\ The mailbox is the loader's: after its 4 we do not look any more
: ?MODEM   ( -- ) ADMITTED @ IF EXIT THEN  MBA-SAYS DUP 0< IF .MBOX S" a piece is refused" ERROR THEN
  4 = IF 4 M-STATE ! MS-UP 1+ ADMITTED ! ." admitted after " MS-UP .D ." ms " THEN ;
: SERVE-FOR ( xt ms -- f ) \ until it gives true
  HZ 3E8 / * TICKS + >R
  BEGIN ?MODEM SERVE DUP EXECUTE IF R> 2DROP -1 EXIT THEN TICKS R@ - 0< 0= UNTIL R> 2DROP 0 ;

\ --- asking ---
VARIABLE M-TURN
: ASK[     ( message -- )
  M-TURN @ 1+ FFFF AND M-TURN !  DUP 10 LSHIFT M-TURN @ OR ASKING# !  M-TURN @ SWAP 0 Q[ ;
: ASK-POST ( -- )
  ASKED-OF @ 4 + @ -1 = IF MUX-CH CHAN !  ]Q ASKED-OF @ @ ASKED-OF @ 8 + @ MUX-SEND EXIT THEN
  ]Q 1 MY-PORT ASKED-OF @ 4 + @ ASKED-OF @ 8 + @ POST ;
: M-ANSWERED? ( -- f ) M-ANSWERED @ ;
: ]ASK     ( service -- ok? )
  0 M-ANSWERED !  SERVICE DUP ASKED-OF ! DUP 0= IF EXIT THEN DROP
  ['] ASK-POST WITH-MODEM
  ['] M-ANSWERED? PATIENCE SERVE-FOR 0= IF 0 ASKED-OF ! FFFF REFUSAL ! 0 EXIT THEN
  2 VALUE-OF 4 = IF @ ELSE DROP 1 THEN  DUP 10 RSHIFT REFUSAL !  FFFF AND 0= ;

\ --- its operating mode: 0 online, 1 low power: no radio, 2 factory test, 3 offline ---
\ All from its release to its reset in MOST-MS, 500 ms of them for switching it off: modem.fth
: MODE?    ( -- mode | -1 ) 2D ASK[ 2 ]ASK IF 1 BYTE-OF ELSE -1 THEN ;
: LOW-POWER ( -- ok? ) \ set it, and believe only what it then says itself
  2E ASK[ 1 1 1 VALUE, 2 ]ASK DROP
  5 FOR MODE? 1 = IF R> DROP -1 EXIT THEN PATIENCE IF 64 MS THEN NEXT 0 ;
: DMS?     ( -- f ) 2 SERVICE ;
: UIM?     ( -- f ) B SERVICE ;
VARIABLE FIRST-MODE
\ On this phone stock reaches mode and SIM by the older channel, and that channel is only there
\ after service 2F was asked to open it: message 20 with the channel's name, 4 for "inside the
\ phone", 1 for the first. Stock names pipes for data as well: we want none. Each step has its
\ time, so that the log tells which of them helped
: DPM?     ( -- f ) 2F SERVICE ;
: DMS/DPM? ( -- f ) DMS? DPM? OR ;
: OPEN-PORT ( -- ok? )
  20 ASK[ 10 1 Q, 14 2 Q, 1 1 Q, A 1 Q, S" DATA5_CNTL" FOR COUNT 1 Q, NEXT DROP 4 4 Q, 1 4 Q, 2F ]ASK ;
: DMS-IN   ( ms -- f ) TIME-LEFT MIN 1 MAX ['] DMS? SWAP SERVE-FOR ;
: OFFER-IPA ( -- ) 31 101 1 IPA-PORT 4 NOTIFY ;
: OLDER-WAY ( -- )
  ['] DMS/DPM? TIME-LEFT 1 MAX SERVE-FOR DROP  DMS? DPM? 0= OR IF EXIT THEN  1F4 DMS-IN IF EXIT THEN
  ." asks for the older channel at " MS-UP .D ." ms: " OPEN-PORT IF ." yes " ELSE ." refused: " REFUSAL @ U. THEN
  1 MUX-ON !  5DC DMS-IN IF EXIT THEN
  ." IPA offered at " MS-UP .D ." ms "  ['] OFFER-IPA WITH-MODEM ;
: QUIETEN  ( -- ) \ the first thing after the start
  MOST-MS @ 1F4 - BEGUN @ RELEASED @ - >MS -  1 MAX M-BY !  OLDER-WAY  TIME-LEFT DMS-IN 0= IF S" it does not offer its mode in time" ERROR THEN
  ." mode service after " MS-UP .D ." ms "  MODE? DUP FIRST-MODE ! ." mode " . ." after " MS-UP .D ." ms "
  FIRST-MODE @ 1 = 0= IF LOW-POWER 0= IF S" it does not go to low power" ERROR THEN
    ." low power after " MS-UP .D ." ms " THEN CR ;

\ --- only looking: how do we get to its mode, its SIM and its network service? ---
\ Nothing is set: no mode, no network. If it says that its radio is on, or that there is a SIM,
\ it is switched off at once. Asking service 2F for the channel and naming a service for the
\ data engine are the only things that are more than a question
: FIRST-BOOT? ( -- f ) \ has the modem not run since the phone started?
  SMEM @ 0= IF SMEM-ON 0= IF 0 EXIT THEN THEN
  55 SMEM-ITEM IF 4 + @ 0= ELSE DROP -1 THEN ;       \ not its reset: after a boot that is 0, as if it ran
: OPEN-TRY ( -- ) 0 S" we ask 2F to open DATA5_CNTL" M-STEP  OPEN-PORT DROP  REFUSAL @ S" its answer: 0 yes, FFFF none" M-STEP ;
: FIND-DMS ( -- f )
  1 MUX-ON !  ['] DMS/DPM? TIME-LEFT 1 MAX SERVE-FOR DROP  DMS? IF -1 EXIT THEN  DPM? 0= IF 0 EXIT THEN
  1F4 DMS-IN IF -1 EXIT THEN  OPEN-TRY
  REFUSAL @ IF 1F4 ELSE 7D0 THEN DMS-IN IF -1 EXIT THEN
  0 S" we name a service for the data engine" M-STEP  ['] OFFER-IPA WITH-MODEM
  3E8 DMS-IN IF -1 EXIT THEN  MUX-SEEN @ 0= IF OPEN-TRY THEN  TIME-LEFT DMS-IN ;
: LOOK-MODE ( -- ) \ 0 online, 1 low power, 2 test, 3 offline, 4 to 6 going down, 7 low power that stays
  MODE? DUP FIRST-MODE ! DUP S" its mode: 1 radio off, 0 on" M-STEP
  DUP 0< IF DROP REFUSAL @ S" it does not say its mode" M-STEP S" no mode: off" ERROR THEN
  0= IF S" its radio is on: off" ERROR THEN ;
VARIABLE CARD
: LOOK-SIM ( -- ) \ two bytes of the answer, nothing else is looked at
  ['] UIM? TIME-LEFT 7D0 MIN SERVE-FOR 0= IF 0 S" no SIM service" M-STEP EXIT THEN
  2F ASK[ B ]ASK 0= IF REFUSAL @ S" no answer about the SIM" M-STEP EXIT THEN
  10 VALUE-OF 9 > 0= IF DROP 0 S" no SIM state" M-STEP EXIT THEN
  8 + DUP C@ S" places for a SIM" M-STEP  1+ C@ DUP CARD ! S" SIM: 0 none, 1 a card, 2 error" M-STEP
  CARD @ 1 = IF S" a SIM: off" ERROR THEN ;
: NAS?     ( -- f ) 3 SERVICE ;
: LOOK-NET ( -- ) \ again two bytes: is it registered, how many kinds of radio are in use
  ['] NAS? TIME-LEFT 7D0 MIN SERVE-FOR 0= IF 0 S" no network service" M-STEP EXIT THEN
  24 ASK[ 3 ]ASK 0= IF REFUSAL @ S" no answer about the network" M-STEP EXIT THEN
  1 VALUE-OF 4 > 0= IF DROP 0 S" no network state" M-STEP EXIT THEN
  DUP C@ S" registered: 0 no, 1 yes, 2 searching" M-STEP  4 + C@ S" radios in use" M-STEP ;
: NEVER    ( -- f ) 0 ;
: M-STAY     ( seconds mode -- ) \ serve it, and look each second whether the mode is what we want
  >R BEGIN DUP WHILE  1388 GUARDS  ['] NEVER 3E8 SERVE-FOR DROP
    MODE? R@ = 0= IF S" the mode has changed" ERROR THEN 1- REPEAT DROP R> DROP ;
: MODEM-ON ( -- ) \ its files first: without good copies it must not start
  ?SIM-OUT  M-MAP COPIES-IN 0= IF S" its partitions were not read twice the same" ERROR THEN
  START-MODEM QUIETEN ;
: .TRAFFIC ( -- ) \ numbers only
  ." on for " RESET-AT @ RELEASED @ - >MS .D ." ms, its program for " RESET-AT @ BEGUN @ - >MS .D ." ms" STRUCK IF ." , THE SECOND GUARD STRUCK" THEN CR
  ." states " 55 SMEM-ITEM DROP DUP @ U. 4 + @ U. ." channel " M-LINKED @ . ." crash note " 1A5 SMEM-ITEM SWAP DROP U.
  ." services: " SERVICES #SERVICES @ FOR DUP @ U. ." at " DUP C + @ .D 10 + NEXT DROP CR
  ." ports: " SERVICES #SERVICES @ FOR DUP 8 + @ U. 10 + NEXT DROP CR
  ." older channel seen " MUX-SEEN @ .D ." open " MUX-MS @ .D ." offers " MUX-LIST COUNT FOR COUNT U. NEXT DROP ." refusal " MUX-NO @ U. ." IPA asked " IPA-ASKED @ .D ." first " IPA-FIRST @ U. ." at " IPA-AT @ .D CR
  ." file wishes: " WISHES #ASKED @ 20 MIN FOR DUP @ .D DUP 4 + @ .D DUP 8 + @ U. ." | " C + NEXT DROP CR
  ." letters " M-HEARD @ U. ." services " #SERVICES @ U. ." file wishes " #ASKED @ U.
  ." refused " #REFUSED @ U. ." bytes written to RAM " #WRITTEN @ U. CR ;
: .LOG     ( -- ) .STEPS .TRAFFIC .NOTES .CHANNELS ;       \ can be asked for again
\ Run it; then, whatever happened: off, look whether the storage is as before, forget all copies
: MODEM-RUN ( xt -- )
  0 M-BY !  1 M-GUARDED !                \ the guard can strike in the middle of WITH-MODEM: so here again
  WAITS @ >R  CHAN @ >R  PART-AT @ >R  CH-KIND @ >R  BELL @ >R
  GUARDED-CATCH  R> BELL !  R> CH-KIND !  R> PART-AT !  R> CHAN !  R> WAITS !  >R  0 M-GUARDED !  0 NEWS-TO !  M-SURELY-OFF  MDM-AT 32 M-UNMAP
  STARTED @ IF CR .LOG .COPIES THEN  ['] M-FORGET CATCH DROP  R> THROW ;
: .SIM     ( -- ) \ how many places for a card, and the state of the first: 0 empty, 1 a card, 2 an error
  ['] UIM? TIME-LEFT SERVE-FOR 0= IF ." no SIM service in time" CR EXIT THEN
  2F ASK[ B ]ASK 0= IF ." no answer about the SIM" CR EXIT THEN
  10 VALUE-OF 9 > IF 8 + DUP C@ ." SIM places " . 1+ C@ ." state " . ELSE DROP ." no SIM state" THEN CR ;
: FIRST-RUN ( -- ) MODEM-ON .SIM ;
\ How long the pieces take to load, with the modem off: that time counts above
: LOAD-TIME ( -- )
  M-STATE @ M-HELD @ OR IF S" restart the phone first" ERROR THEN
  M-MAP M-READ-LIST  709 MDM-AT 32 BLOCKS FORGET-MAP  TICKS ['] M-LOAD M-ALL TICKS SWAP - >MS
  MDM-AT 32 M-UNMAP  .D ." ms" CR ;
: MODEM-TEST ( -- ) ['] FIRST-RUN MODEM-RUN ;
: M-LOOK   ( -- )
  FIRST-BOOT? 0= IF S" the modem has run already: restart the phone" ERROR THEN
  ?SIM-OUT  M-MAP COPIES-IN 0= IF S" its partitions were not read twice the same" ERROR THEN
  START-MODEM  MOST-MS @ 1F4 - BEGUN @ RELEASED @ - >MS -  1 MAX M-BY !
  FIND-DMS 0= IF S" no mode service in time" ERROR THEN
  LOOK-MODE LOOK-SIM LOOK-NET  MODE? S" its mode at the end" M-STEP ;
\ The first bytes of the system, which a stray write to address 0 would hit
VARIABLE CORE-WAS
: CORE-SAME? ( -- f ) 0 90 CRC32 CORE-WAS @ = ;
: LOOK-ONCE ( -- ) ['] M-LOOK MODEM-RUN ;
: MODEM-LOOK ( -- )
  0 90 CRC32 CORE-WAS !  ['] LOOK-ONCE CATCH  ." the system's first 90 bytes: " CORE-SAME? .SAME CR  THROW ;

\ --- satellites: strengths only. Never asked: the position ---
: >INT     ( float -- n ) \ for 0 and up
  DUP 0< IF DROP 0 EXIT THEN  DUP 17 RSHIFT 96 SWAP - DUP 18 U< IF
    SWAP 7FFFFF AND 800000 OR SWAP RSHIFT ELSE 2DROP 0 THEN ;
VARIABLE STRONGEST
: .SAT     ( a -- ) \ 1C each: valid, system, number 2, health 1, state, orbit 1, height, direction, dB
  DUP 18 + @ >INT ?DUP 0= IF DROP EXIT THEN  DUP STRONGEST @ MAX STRONGEST !
  SWAP DUP 4 + @ DUP 1 = IF DROP ." GPS " ELSE 5 = IF ." GLONASS " ELSE ." other " THEN THEN
  8 + W@ .D ." : " .D ." dB  " ;
: SAT-NEWS ( message -- )
  25 = 0= IF EXIT THEN  10 VALUE-OF DUP IF OVER C@ 1C * 1+ = ELSE DROP DROP 0 0 THEN
  IF COUNT DUP .D ." known, heard: " FOR DUP .SAT 1C + NEXT DROP CR ELSE DROP THEN ;
10 CONSTANT LOC
: LOC-SAYS ( ok? -- ) 0= IF ." refused: " REFUSAL @ . S" GPS" ERROR THEN ;
: LOC?     ( -- f ) LOC SERVICE ;
: GPS-ON   ( -- )
  ['] LOC? 2710 SERVE-FOR 0= IF S" no GPS service" ERROR THEN  0 STRONGEST !  ['] SAT-NEWS NEWS-TO !
  4A ASK[ 4 1 4 VALUE, LOC ]ASK LOC-SAYS        \ alone: no help from a network
  21 ASK[ 2 1 8 VALUE, LOC ]ASK LOC-SAYS        \ tell of satellites, of nothing else
  22 ASK[ 1 1 1 VALUE, 1 10 4 VALUE, 1 12 4 VALUE, 3E8 13 4 VALUE, LOC ]ASK LOC-SAYS ;
: GPS-OFF  ( -- ) 23 ASK[ 1 1 1 VALUE, LOC ]ASK DROP ;
VARIABLE SECONDS#
\ If it came up online, the radio was on for a moment: then not here, but back to the user
: SAT-RUN  ( -- )
  MODEM-ON  0 M-BY !  4E20 GUARDS  FIRST-MODE @ 1 = 0= IF S" it started with its radio on: stop and think" ERROR THEN
  GPS-ON SECONDS# @ 1 M-STAY  1388 GUARDS GPS-OFF ." strongest " STRONGEST @ .D ." dB" CR ;
: SATELLITES ( seconds -- ) SECONDS# ! ['] SAT-RUN MODEM-RUN ;

\ --- the networks in the air: NOT part of the normal path, a decision of its own ---
\ In low power there is nothing to hear. So this asks for mode 0, "online", where the modem
\ could also send. Without a SIM the standard (3GPP TS 23.122, 3.5) lets it only listen, unless
\ somebody makes an emergency call, which nothing here can. That this firmware keeps to it is
\ not proven: use it only with the user's yes. It wants 1 MAY-LISTEN ! each time
VARIABLE MAY-LISTEN  0 MAY-LISTEN !
: NO-SIM?  ( -- f ) \ it must say itself that its one place for a card is empty
  2F ASK[ B ]ASK IF 10 VALUE-OF 9 > IF 8 + W@ 1 = EXIT THEN DROP THEN 0 ;   \ 1 place, state 0
: DBM      ( type offset bytes -- ) \ a signed strength, if it is there
  >R SWAP VALUE-OF IF + R> 1 = IF C@ 80 XOR 80 - ELSE W@ 8000 XOR 8000 - THEN .D ." dBm "
  ELSE 2DROP R> DROP ." - " THEN ;
: .SIGNALS ( -- )
  4F ASK[ 3 ]ASK 0= IF ." no signal report" CR EXIT THEN
  ." GSM " 12 0 1 DBM ." 3G " 13 0 1 DBM ." LTE " 14 2 2 DBM CR ;
: UIM-THERE? ( -- f ) B SERVICE 3 SERVICE AND ;
: ONLINE   ( -- ) 2E ASK[ 0 1 1 VALUE, 2 ]ASK 0= IF S" it stays in low power" ERROR THEN ;
: CELLS-RUN ( -- )
  MAY-LISTEN @ 0= IF S" this needs the user's yes, see modemqmi.fth" ERROR THEN  0 MAY-LISTEN !
  MODEM-ON  0 M-BY !  4E20 GUARDS  ['] UIM-THERE? 2710 SERVE-FOR 0= IF S" no SIM or network service" ERROR THEN
  NO-SIM? 0= IF S" it does not say that the SIM is out" ERROR THEN
  ONLINE  SECONDS# @ BEGIN DUP WHILE  1F40 GUARDS  ['] NEVER 3E8 SERVE-FOR DROP  .SIGNALS
    NO-SIM? 0= IF S" a SIM" ERROR THEN  1- REPEAT DROP  LOW-POWER DROP ;
: CELLS    ( seconds -- ) SECONDS# ! ['] CELLS-RUN MODEM-RUN ;
