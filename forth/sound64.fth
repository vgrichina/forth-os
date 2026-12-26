\ sound64.fth: Nexus 5X: the speaker. Our samples go to the audio processor (ADSP, see
\ adsp.fth), over a bus named SLIMbus to the codec, a WCD9330, and its amplifier. The ADSP
\ owns that bus; we ask it for what we need and set the codec's registers through it.
\     SOUND-ON .   TUNE     -1 if all is well, then a short tune
\     5622 1 PCM-ON .   a u PCM   PCM-END     22050 Hz, mono, 16 bits; PCM waits for room
HEX

: BYTES,  ( n -- ) FOR PARSE-NAME NUMBER DROP C, NEXT ;

\ --- the router: names of services, and the one that turns the bus on ---
\ A message: 1, type, from node, port, 0, size, to node, port (FFFF: the router), data
40 BUFFER MAIL
VARIABLE ITS-NODE   VARIABLE BUS-NODE   VARIABLE BUS-PORT
: ROUTE   ( a u type from node port -- )
  MAIL 1C + ! MAIL 18 + !  MAIL C + !  MAIL 4 + !  1 MAIL !  1 MAIL 8 + !  0 MAIL 10 + !
  DUP MAIL 14 + !  DUP >R MAIL 20 + SWAP MOVE  MAIL R> 23 + -4 AND CH-SEND ;
CREATE HELLO 2 , 0 , 0 , 0 , 0 ,
CREATE MORE  7 , 0 , 0 , 0 , 0 ,
: ROUTER  ( -- type | 0 ) \ see to the next message, if any
  ROUTER-CH CHAN !  CH-PACKET 0= IF 0 EXIT THEN
  PACKET @ 1 = 0= IF ." router version " PACKET @ U. 0 EXIT THEN
  PACKET 4 + @
  DUP 2 = IF PACKET 8 + @ ITS-NODE !  HELLO 14 2 FFFF ITS-NODE @ FFFF ROUTE THEN
  PACKET 10 + @ 1 AND IF                  \ it has sent five and wants to hear that it may go on
    PACKET 18 + @ MORE 4 + !  PACKET 1C + @ MORE 8 + !
    MORE 14 7 FFFF PACKET 8 + @ FFFF ROUTE THEN
  DUP 4 = IF PACKET 24 + @ 301 = IF PACKET 2C + @ BUS-NODE !  PACKET 30 + @ BUS-PORT ! THEN THEN ;
: BUS-PORT? ( -- f ) ROUTER DROP BUS-PORT @ ;
\ A request: 0, number, kind, size, then for each value: type, size, value
CREATE BUS-MASTER 15 BYTES, 00 01 00 20 00 0E 00  01 04 00 00 00 00 00  10 04 00 02 00 00 00
CREATE BUS-POWER   E BYTES, 00 02 00 21 00 07 00  01 04 00 02 00 00 00
VARIABLE ASKED                     \ number of the request, which the answer repeats
: ANSWER? ( -- f ) ROUTER 1 = IF PACKET 20 + C@ 2 =  PACKET 21 + C@ ASKED @ = AND ELSE 0 THEN ;
: BUS-ASK ( a u -- ok? )
  OVER 1+ C@ ASKED !  1 4000 BUS-NODE @ BUS-PORT @ ROUTE  ['] ANSWER? DSP-WAIT DUP IF
    DROP PACKET 27 + C@ 2 = PACKET 2A + W@ 0= AND THEN  DUP 0= IF ." bus request refused " THEN ;

\ --- SLIMbus: messages to it through registers ---
\ First cell: size, type * 20, code * 100, to * 10000; then from byte 3 on what it is about
FE12F000 PHYS CONSTANT SLIM
VARIABLE NGD                       \ where our part of it starts
: NGD@    ( register -- n ) NGD @ + @ ;
: NGD!    ( n register -- ) NGD @ + ! DSB ;
CREATE SL-OUT 28 ALLOT   VARIABLE SL>
CREATE SL-IN 28 ALLOT
VARIABLE SL-ERRORS                 \ how many messages were not taken
: SL[     ( to type code -- )
  8 LSHIFT SWAP 5 LSHIFT OR SWAP 10 LSHIFT OR SL-OUT !  SL-OUT 3 + SL> ! ;
: SL,     ( c -- ) SL> @ C!  1 SL> +! ;
: SL-SENT? ( -- n ) 14 NGD@ AE000000 AND ;
: ]SL     ( -- ok? )
  SL> @ SL-OUT - DUP SL-OUT C@ OR SL-OUT C!
  3 + 4 / 0 BEGIN 2DUP > WHILE 4 * DUP SL-OUT + @ OVER 30 + NGD! 4 / 1+ REPEAT 2DROP
  ['] SL-SENT? DSP-WAIT DROP  SL-SENT? DUP 18 NGD!
  80000000 = DUP 0= IF 1 SL-ERRORS +! THEN ;
VARIABLE BUS-UP                    \ the master has greeted us
: SL-GET  ( -- f ) \ a message for us, to SL-IN
  14 NGD@ 40000000 AND 0= IF 0 EXIT THEN
  70 NGD@ SL-IN !  SL-IN C@ 1F AND 3 + 4 /  1 BEGIN 2DUP > WHILE
    4 * DUP 70 + NGD@ OVER SL-IN + ! 4 / 1+ REPEAT 2DROP  40000000 18 NGD!
  SL-IN @ FFE0 AND C0 = IF FF 6 1 SL[ D9 SL, C5 SL, 1 SL, 1 SL, ]SL BUS-UP ! THEN -1 ;
VARIABLE TID                       \ number of our question, which the answer repeats
: TID,    ( -- ) TID @ 1+ 7F AND DUP TID ! SL, ;
VARIABLE SL-WANT
: SL-ANSWER? ( -- f )
  SL-GET IF SL-IN 1+ C@ SL-WANT @ = SL-IN 3 + C@ TID @ = AND ELSE 0 THEN ;
: SL-ANSWER ( code -- f ) SL-WANT !  ['] SL-ANSWER? DSP-WAIT ;
: ]SL-OK  ( -- ok? ) ]SL DUP IF DROP 25 SL-ANSWER DUP IF DROP SL-IN 4 + C@ 20 AND 0= 0= THEN THEN ;
: BUS-UP? ( -- f ) SL-GET DROP BUS-UP @ ;
: BUS-ON  ( -- ok? )
  S" IPCRTR" ROUTER-CH CH-OPEN 0= IF ." no router " 0 EXIT THEN
  ['] BUS-PORT? DSP-WAIT 0= IF ." no bus service " 0 EXIT THEN
  BUS-MASTER 15 BUS-ASK 0= IF 0 EXIT THEN  BUS-POWER E BUS-ASK 0= IF 0 EXIT THEN
  SLIM DUP @ 10 RSHIFT IF 1000 + THEN NGD !
  FE000000 10 NGD!  8 NGD@ 10000 OR 8 NGD!  1 0 NGD!
  ['] BUS-UP? DSP-WAIT DUP 0= IF ." no bus master " THEN ;
: BUS-FIND ( a -- address | 0 ) \ of the part with this number of 6 bytes
  FF 2 D SL[ TID,  6 FOR COUNT SL, NEXT DROP  ]SL 0= IF 0 EXIT THEN
  E SL-ANSWER IF SL-IN 4 + @ IF SL-IN A + C@ EXIT THEN THEN 0 ;

\ --- the codec: two parts on the bus, its registers and its side of the bus ---
CREATE CODEC-ID 6 BYTES, 00 01 30 01 17 02
CREATE PORTS-ID 6 BYTES, 00 00 30 01 17 02
VARIABLE CODEC   VARIABLE PORTS
: SL-REG, ( register -- ) 800 + 4 LSHIFT 8 OR DUP SL, 8 RSHIFT SL, ;
: PART@   ( register part -- n | -1 )
  0 60 SL[ TID, SL-REG, ]SL IF 64 SL-ANSWER IF SL-IN 4 + C@ EXIT THEN THEN -1 ;
: PART!   ( n register part -- )
  0 68 SL[ SL-REG, SL, ]SL 0= IF S" the codec did not get that" ERROR THEN ;
: CDC@    ( register -- n | -1 ) CODEC @ PART@ ;
: CDC!    ( n register -- ) CODEC @ PART! ;
: CDC-SET ( n mask register -- ) \ only those bits
  >R R@ CDC@ DUP 0< IF S" the codec does not answer" ERROR THEN  OVER -1 XOR AND ROT ROT AND OR R> CDC! ;
: CDC-MUST ( n register -- ) \ for what protects the speaker: look whether it is there
  2DUP CDC!  CDC@ = 0= IF S" a codec register does not hold" ERROR THEN ;
: CDC-FOUND? ( -- f ) CODEC-ID BUS-FIND DUP CODEC ! DUP 0= IF 5 MS THEN ;
: CDC-RAILS ( -- ok? )             \ as the device tree has them
  20CE70 SMPA 5 REG-ON  1B7740 SMPA 4 REG-ON AND  124F80 LDOA B REG-ON AND ;
: CDC-MCLK ( -- ok? ) \ the crystal / 2 comes out of pin 15 of the power chip
  14 CE40 PMIC!  2 CE41 PMIC!  5 CE42 PMIC!  1 CE45 PMIC!  80 CE46 PMIC!  B XO-ON ;
: CDC-RESET ( -- ) 0 44 PIN 4 + !  200 44 PIN !  14 MS  2 44 PIN 4 + !  14 MS ;
: REGS,   ( n -- ) FOR PARSE-NAME NUMBER DROP , NEXT ;
CREATE CDC-FIRST                   \ value * 1000 + register, as the stock driver has them:
  1E REGS, 02000 C3010 E0011 03012 00013 040C0 040C1 040C8 040C9 040D1 040D2 040D3 040D4 040D5 10177 04104 0B2E3 7D2E4 802E5 002FA 00361 00362 00363 00364 00365 3736B 7F36C 003B6 971E2 011E3
: CDC-SETUP ( -- ) \ clock of 9.6 MHz, pins, input 7's 48 kHz; 7D: the filter against DC, too
  1E 0 BEGIN 2DUP > WHILE DUP 4 * CDC-FIRST + @ DUP C RSHIFT SWAP FFF AND CDC! 1+ REPEAT 2DROP
  0 1E4 CDC!  4 4 90 CDC-SET  1 1 3B9 CDC-SET  0 1 3B4 CDC-SET ;
: CDC-ON  ( -- ok? )
  CDC-RAILS 0= IF ." codec power " 0 EXIT THEN  CDC-RESET
  CDC-MCLK 0= IF ." codec clock " 0 EXIT THEN
  ['] CDC-FOUND? DSP-WAIT 0= IF ." no codec " 0 EXIT THEN
  PORTS-ID BUS-FIND DUP PORTS ! 0= IF ." no codec ports " 0 EXIT THEN
  4 3C CDC!  0 34 CDC!  5 MS  1 34 CDC!  3 3C CDC!  3 34 CDC!    \ wakes the digital half
  CDC-SETUP -1 ;

\ --- the bus carries sound: channel 90, from the ADSP to the codec's input 1 (port 10) ---
90 CONSTANT SL-CH
: SL-NOW  ( -- ok? ) FF 2 24 SL[ TID, CODEC @ SL, ]SL-OK ;
: CH-ON   ( channel -- ok? ) \ 48000 samples of 16 bits a second
  FF 2 21 SL[ CODEC @ 1F AND SL, 24 SL, 20 SL, 83 SL, TID, SL, ]SL-OK IF SL-NOW ELSE 0 THEN ;
: CH-OFF  ( channel -- )
  FF 2 23 SL[ CODEC @ 1F AND 80 OR SL, TID, SL, ]SL-OK DUP IF DROP SL-NOW THEN
  0= IF ." the channel stays on the bus " THEN ;
: CH-LINK ( -- ok? )
  1 30 PORTS @ PART!  1 180 PORTS @ PART!  5 40 PORTS @ PART!
  FF 2 2D SL[ CODEC @ SL, 10 SL, SL-CH SL, TID, ]SL-OK 0= IF 0 EXIT THEN
  SL-CH CH-ON ;

\ --- from that input to the speaker ---
VARIABLE LOUD  -10 LOUD !          \ dB, digital: never above 0
: LOUDNESS ( dB -- ) 0 MIN -54 MAX DUP LOUD !  FF AND 2E7 CDC-MUST ;
: BOOST    ( 0|1 -- ) [ 4CHARS bstb ] LITERAL 1 RPM[ [ 4CHARS pcen ] LITERAL RPM, ]RPM
  0= IF S" the speaker's supply" ERROR THEN ;
: CDC-CLOCK ( -- )                 \ reference voltage, then the master clock
  80 80 101 CDC-SET  4 4 101 CDC-SET  1 1 101 CDC-SET  1 MS  0 80 101 CDC-SET
  0 8 108 CDC-SET  40 40 108 CDC-SET  0 40 108 CDC-SET  4 C 108 CDC-SET  1 1 108 CDC-SET  1 MS
  0 2 109 CDC-SET  4 4 109 CDC-SET  1 1 311 CDC-SET  1 MS
  0 1 368 CDC-SET  5 38E CDC!  2 3 3AE CDC-SET                   \ no compander; input 1, 16 bits
  40 40 301 CDC-SET  0 40 301 CDC-SET  40 40 30F CDC-SET ;       \ takes samples before they come, or never
VARIABLE GAIN  3C GAIN !           \ of the amplifier: 4 loudest, C, .. 3C, 44 least, maybe mute
VARIABLE SPEAKER-LIVE              \ only what we switched on gets switched off
: SPEAKER-ON ( -- ) \ the amplifier last, and only after its limits have been read back
  80 80 1A2 CDC-SET
  97 1E2 CDC-MUST  1 1E3 CDC-MUST  GAIN @ 1E0 CDC-MUST  7D 2E4 CDC-MUST
  LOUD @ LOUDNESS  -1 SPEAKER-LIVE !  1 BOOST  80 80 30C CDC-SET  1 1 3F4 CDC-SET  80 80 1DF CDC-SET  2 MS ;
: SPEAKER-OFF ( -- )
  SPEAKER-LIVE @ 0= IF EXIT THEN
  0 80 1DF CDC-SET  1DF CDC@ 80 AND IF S" the speaker stays on" ERROR THEN
  0 1 3F4 CDC-SET  0 80 30C CDC-SET  0 BOOST  0 80 1A2 CDC-SET
  0 SPEAKER-LIVE ! ;

\ --- orders to the ADSP: 14 of head, then what each wants ---
80 BUFFER ORDER   VARIABLE ORDER>
VARIABLE WANTED   VARIABLE ANSWERED   VARIABLE RESULT   VARIABLE REPLY
VARIABLE TOKEN                     \ number of the order, which the answer repeats
VARIABLE QUEUED   VARIABLE PLAYED   \ pieces of sound given, and taken
VARIABLE CAUGHT                    \ pieces recorded, see mic.fth
VARIABLE RING-ID   VARIABLE BAD-PIECES   VARIABLE SILENT
: A,      ( n -- ) ORDER> @ !  4 ORDER> +! ;
: AH,     ( n -- ) DUP ORDER> @ C!  8 RSHIFT ORDER> @ 1+ C!  2 ORDER> +! ;
: APR[    ( service port opcode -- )
  ORDER ORDER> !  DUP WANTED !  1 TOKEN +!  >R  250 AH, 0 AH,
  OVER 500 OR AH, DUP AH,  SWAP 400 OR AH, AH,  TOKEN @ A, R> A, ;
: ]SEND   ( -- )
  AUDIO-CH CHAN !  ORDER> @ ORDER - DUP ORDER 2 + C!  ORDER SWAP CH-SEND ;
: GOT@    ( n -- cell ) \ of what follows the head, which says how long it is itself: 14 or 18
  PACKET C@ 4 RSHIFT 4 * + PACKET + @ ;
: ANSWER  ( reply result -- ) PACKET C + @ TOKEN @ = IF RESULT ! REPLY ! -1 ANSWERED ! ELSE 2DROP THEN ;
: AUDIO-GET ( -- f ) \ see to the next message
  AUDIO-CH CHAN !  CH-PACKET 0= IF 0 EXIT THEN
  PACKET 10 + @
  DUP 10D99 = 8 GOT@ RING-ID @ = AND IF 1 PLAYED +!  C GOT@ IF 1 BAD-PIECES +! THEN THEN
  DUP 10D9A = IF 1 CAUGHT +! THEN
  DUP 10C1C = IF -1 SILENT ! THEN
  DUP 110E8 = IF 0 GOT@ WANTED @ = IF 0 4 GOT@ ANSWER THEN THEN
  DUP 10329 = IF 4 GOT@ FFFF AND 0 GOT@ ANSWER THEN
  10D93 = IF 0 GOT@ 0 ANSWER THEN -1 ;
: ANSWERED? ( -- f ) AUDIO-GET DROP ANSWERED @ ;
: ]APR    ( -- ok? )
  0 ANSWERED !  ]SEND  ['] ANSWERED? DSP-WAIT 0= IF ." no answer to " WANTED @ U. 0 EXIT THEN
  RESULT @ DUP IF ." refused " WANTED @ U. DUP U. THEN 0= ;

4000 CONSTANT AFE-PORT             \ SLIMbus 0, to the codec
: AFE[    ( opcode -- ) >R 4 0 R> APR[ ;
: AFE-ON  ( channel port -- ok? ) \ 16 bits, 48000
  >R 100EF AFE[  R@ AH, 24 AH, 0 A, 0 A, 0 A,  1020C A, 10212 A, 18 AH, 0 AH,
    1 A, 0 AH, 10 AH, 0 AH, 1 AH, A, 0 A, BB80 A, ]APR 0= IF R> DROP 0 EXIT THEN
  100E5 AFE[ R> AH, 0 AH, ]APR ;
: AFE-OFF ( port -- ) 100E6 AFE[ AH, 0 AH, ]APR DROP ;
\ Between a port and a stream the ADSP wants a COPP. PCM and mic use the passthrough topology.
: COPP-OPEN ( 1:out|2:in port topology -- it | -1 )
  >R
  DUP >R 8 SWAP 10326 APR[ 0 AH, AH, R> AH, FFFF AH, R> A, 1 AH, 10 AH, BB80 A, 3 A, 0 A, ]APR
  IF REPLY @ ELSE -1 THEN ;
: COPP-ON ( direction port -- it | -1 ) 10312 COPP-OPEN ;
: COPP-OFF ( it -- ) DUP 0< IF DROP ELSE 8 SWAP 10327 APR[ ]APR DROP THEN ;
: MAP     ( a u -- it | 0 ) \ lets it use our memory; physical, uncached
  7 0 10D92 APR[ 3 AH, 1 AH, 0 A, SWAP A, 0 A, A, ]APR IF REPLY @ ELSE 0 THEN ;
: UNMAP   ( it -- ) ?DUP IF 7 0 10D94 APR[ A, ]APR DROP THEN ;

\ --- samples: a ring of pieces in uncached memory, played in turn ---
HEAP CONSTANT RING                 \ physical; the ADSP may read nothing else of ours
800 CONSTANT PIECE#   8 CONSTANT PIECES-MAX
VARIABLE SOUND-LIVE                \ the way to the speaker is open
VARIABLE COPP  -1 COPP !           \ where it goes: what the ADSP has open for us, if anything
VARIABLE STREAM   VARIABLE PCM-LIVE   VARIABLE PCM-RATE   VARIABLE PCM-CH
: ASM[    ( opcode -- ) >R 7 101 R> APR[ ;     \ session 1, stream 1
: PCM-DONE? ( -- f ) AUDIO-GET DROP SILENT @ ;
: PCM-END ( -- ) \ let all be heard, then give back what we have
  PCM-LIVE @ IF 0 PCM-LIVE !  0 SILENT !  10BDB ASM[ ]SEND
    ['] PCM-DONE? DSP-WAIT 0= IF ." no end of sound " THEN THEN
  STREAM @ IF 0 STREAM !  10BCD ASM[ ]APR DROP THEN
  RING-ID @ UNMAP  0 RING-ID !  COPP @ COPP-OFF  -1 COPP ! ;
: STREAM-FORMAT ( decoder -- ok? )
  10DB3 ASM[ 0 A, 0 AH, 10 AH, 10C68 A, A, ]APR DUP STREAM ! 0= IF 0 EXIT THEN
  8 0 10325 APR[ 0 A, 1 A, 1 AH, 1 AH, COPP @ AH, 0 AH, ]APR ;
: STREAM-RUN ( -- ok? ) 10DAA ASM[ 0 A, 0 A, 0 A, ]APR ;
: PCM-WIPE ( -- ) PCM-LIVE @ 0= STREAM @ 0= AND RING-ID @ 0= AND HEAP-OPEN @ AND IF RING PHYS 4000 ERASE DSB THEN ;
: STREAM-ON ( -- ok? )
  10DA5 STREAM-FORMAT 0= IF 0 EXIT THEN
  10D98 ASM[ 14 A, PCM-CH @ AH, 10 AH, PCM-RATE @ A, 1 AH, 0 AH,
    PCM-CH @ 1 = IF 3 ELSE 201 THEN A, 0 A, ]APR 0= IF 0 EXIT THEN
  STREAM-RUN ;
\ Qualcomm ADM speaker mono MBDRC v2 (apr_audio-v2.h). A single band,
\ compressor bypassed, quarter-scale limiter (Q12) then 2x makeup (Q8).
\ Only the MP3 path uses this topology. Refuse playback on setup error.
: MP3-LIMIT ( -- ok? )
  8 COPP @ 10328 APR[ 0 A, 0 A, 0 A, 5C A, 1070B A, 1070C A, 50 A,
  1 AH, 400 AH, 200 AH, 7EB8 AH, 106 AH, 106 AH,  \ recovery .99, 8 ms lookahead and hold
  0 AH, 0 AH, 1 AH, 0 AH, 4000 AH, 1000 AH,       \ unlinked, DRC off, no delay
  800 AH, 0 AH, 4000000 A, 400000 A, 4000 AH, 0 AH, 0 A,  \ expander
  1000 AH, 0 AH, 4000000 A, 400000 A, 4000 AH,           \ upward compressor
  2400 AH, 0 AH, 0 AH, 4000000 A, 400000 A, 4000 AH, 0 AH, \ downward compressor
  0 A, ]APR 0= IF 0 EXIT THEN                       \ unmuted, padding
  8 COPP @ 10328 APR[ 0 A, 0 A, 0 A, 10 A, 1070B A, 10C07 A, 4 A, 1 A, ]APR ;
: MP3-STREAM ( -- ok? )
  MP3-LIMIT 0= IF 0 EXIT THEN 10BE9 STREAM-FORMAT IF STREAM-RUN ELSE 0 THEN ;
: AUDIO-PATH ( xt topology -- ok? )
  SOUND-LIVE @ 0= IF 2DROP ." SOUND-ON first " 0 EXIT THEN
  PCM-END  0 QUEUED ! 0 PLAYED ! 0 BAD-PIECES !
  1 AFE-PORT ROT COPP-OPEN COPP !  RING 4000 MAP RING-ID !
  COPP @ 0< 0= RING-ID @ 0= 0= AND IF EXECUTE IF -1 DUP PCM-LIVE ! EXIT THEN ELSE DROP THEN PCM-END 0 ;
: AUDIO-ON ( xt -- ok? ) 10312 AUDIO-PATH ;
: PCM-ON ( rate channels -- ok? ) PCM-CH ! PCM-RATE ! ['] STREAM-ON AUDIO-ON ;
: MP3-ON ( -- ok? ) ['] MP3-STREAM 1070D AUDIO-PATH ;
: PCM-LEFT ( -- n ) BEGIN AUDIO-GET 0= UNTIL  QUEUED @ PLAYED @ - ;  \ pieces not yet taken
: PCM-ROOM? ( -- f ) PCM-LEFT PIECES-MAX < ;
: PCM-PIECE ( a u -- ) \ at most PIECE#
  QUEUED @ 7 AND PIECE# * RING + DUP >R PHYS SWAP DUP >R MOVE DSB
  10DAB ASM[ R> R> A, 0 A, RING-ID @ A, A, QUEUED @ A, 0 A, 0 A, 0 A, ]SEND  1 QUEUED +! ;
: PCM     ( a u -- ) \ plays after what is there already; waits only for room
  PCM-LIVE @ 0= IF S" PCM-ON first" ERROR THEN
  BEGIN DUP WHILE
    ['] PCM-ROOM? DSP-WAIT 0= IF S" the sound is stuck" ERROR THEN
    2DUP PIECE# MIN PCM-PIECE  DUP PIECE# MIN DUP >R - SWAP R> + SWAP
  REPEAT 2DROP ;

\ --- all of it ---
: SOUND-ON ( -- ok? )
  SOUND-LIVE @ IF -1 EXIT THEN
  DSP-ON 0= IF ." no ADSP " 0 EXIT THEN
  BUS-ON 0= IF 0 EXIT THEN  CDC-ON 0= IF 0 EXIT THEN  CDC-CLOCK
  SL-CH AFE-PORT AFE-ON 0= IF 0 EXIT THEN
  CH-LINK 0= IF ." no channel on the bus " AFE-PORT AFE-OFF 0 EXIT THEN
  SPEAKER-ON  -1 DUP SOUND-LIVE ! ;
: SOUND-OFF ( -- ) PCM-END SPEAKER-OFF  0 SOUND-LIVE ! SL-CH CH-OFF  AFE-PORT AFE-OFF ;

\ --- a tune: triangle waves ---
VARIABLE WAVE   VARIABLE STEP#
1000 BUFFER NOTE-AT
: SAMPLE  ( -- n ) \ 22050 a second, 10000 a period
  STEP# @ WAVE +!  WAVE @ FFFF AND DUP 7FFF > IF FFFF SWAP - THEN 4000 - ;
: TONE    ( Hz ms -- )
  SWAP 10000 * 5622 / STEP# !  5622 * 3E8 /        ( samples )
  BEGIN DUP 0 > WHILE
    DUP 400 MIN >R  NOTE-AT R@ FOR SAMPLE 2DUP SWAP C!  8 RSHIFT OVER 1+ C!  2 + NEXT DROP
    NOTE-AT R@ 2* PCM  R> -
  REPEAT DROP ;
CREATE NOTES 294 , 34A , 3DC , 528 , 3DC , 528 ,      \ 660 842 988 1320 988 1320 Hz
: TUNE    ( -- )
  5622 1 PCM-ON IF 6 0 BEGIN 2DUP > WHILE DUP 4 * NOTES + @ A0 TONE 1+ REPEAT 2DROP PCM-END THEN ;
