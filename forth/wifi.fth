\ wifi.fth: the QCA6174, Nexus 5X. Needs rpm.fth, pcie.fth; NATIVE-ON makes it faster.
\ The chip is a computer of its own: we give it board data and a firmware, then talk to
\ that through rings of messages in memory. After Linux's ath10k.
HEX

\ --- memory that nothing caches: 80000 bytes ---
\     0 rings, 400 per pipe   2000 buffers of pipe 0   3000 of 4   7000 of 7
\  7800 ring of received frames, 7A00 its index        8000 of 3   10000 of 1
\ 30000 of 2                  40000 received frames    70000 frames to send
3A40000 PHYS CONSTANT WIFI-RAM
: BUS      ( a -- address for the chip ) ORIGIN + ;
: CELLS>   ( from to n -- ) FOR OVER @ OVER ! 4 + SWAP 4 + SWAP NEXT 2DROP ;
: WIPE     ( a cells -- ) FOR 0 OVER ! 4 + NEXT DROP ;
: ROUND4   ( n -- n ) 3 + -4 AND ;
: PATIENCE ( xt ms -- f ) \ until it gives true, or the time is over
  FOR DUP EXECUTE IF R> 2DROP -1 EXIT THEN 1 MS NEXT DROP 0 ;

\ --- registers ---
: WL     ( offset -- a ) WLAN + ;
: WL!    ( n offset -- ) WL ! DSB ;

\ --- pipes: "copy engines". 0 3 4 take messages to the chip, 1 2 bring some, 7 does both ---
\ Entry i of a ring always has buffer i. An entry: address, length + number * 40000
CREATE PIPE-TABLE                       \ entries, bytes per buffer, where the buffers are
  10 , 100 , 2000 ,   40 , 800 , 10000 ,  20 , 800 , 30000 ,  10 , 800 , 8000 ,
  40 , 100 , 3000 ,   0 , 0 , 0 ,         0 , 0 , 0 ,         2 , 800 , 7000 ,
: SLOTS  ( pipe -- n ) C * PIPE-TABLE + @ ;
: SLOT-SIZE     ( pipe -- bytes ) C * PIPE-TABLE + 4 + @ ;
: AROUND   ( i pipe -- i ) SLOTS 1- AND ;
: PIPE-BUF ( i pipe -- a ) DUP SLOT-SIZE ROT * SWAP C * PIPE-TABLE + 8 + @ + WIFI-RAM + ;
: CE       ( pipe register -- a ) SWAP 400 * + 34400 + WL ;
: OUT-RING ( pipe -- a ) 400 * WIFI-RAM + ;       \ from us to the chip
: IN-RING  ( pipe -- a ) OUT-RING 200 + ;
CREATE NEXT-IN 20 ALLOT                           \ per pipe: the entry to look at
: NEXT-IN? ( pipe -- a ) 4 * NEXT-IN + ;

: PIPE-OFF ( pipe -- )
  >R 0 R@ 4 CE !  0 R@ C CE !  0 R@ 0 CE !  0 R@ 8 CE !
  1 0 R@ 2C CE BITS!  0 R> 34 CE ! ;              \ it need not interrupt us
: OUT-ON   ( pipe -- )
  >R R@ OUT-RING R@ SLOTS 2* WIPE
  R@ OUT-RING BUS R@ 0 CE !  R@ SLOTS R@ 4 CE !  R@ SLOTS R@ 4C CE !
  1FFFF R@ SLOT-SIZE R> 10 CE BITS! ;
: IN-ON    ( pipe -- )
  >R R@ IN-RING R@ SLOTS 2* WIPE
  R@ IN-RING BUS R@ 8 CE !  R@ SLOTS R@ C CE !  R@ SLOTS R@ 50 CE !
  20000 0 R@ 10 CE BITS!
  R@ 48 CE @ R@ AROUND R> NEXT-IN? ! ;
: PIPES-ON ( -- )
  8 FOR R@ 1- PIPE-OFF NEXT  0 OUT-ON 3 OUT-ON 4 OUT-ON 7 OUT-ON  1 IN-ON 2 IN-ON 7 IN-ON ;

\ to the chip
: OUT-BUF  ( pipe -- a ) DUP 3C CE @ OVER AROUND SWAP PIPE-BUF ;     \ the next one to send
: OUT-IDLE? ( pipe -- f ) DUP 44 CE @ OVER 3C CE @ XOR SWAP AROUND 0= ;
: OUT-FULL? ( pipe -- f ) DUP 3C CE @ 1+ OVER 44 CE @ XOR SWAP AROUND 0= ;
: OUT!     ( bus n number pipe -- )
  >R 12 LSHIFT OR  R@ 3C CE @ R@ AROUND  DUP 8 * R@ OUT-RING +      ( bus n i entry )
  ROT OVER 4 + !  ROT SWAP !  DSB  1+ R@ AROUND R> 3C CE ! DSB ;
: OUT      ( n number pipe -- ) DUP >R OUT-BUF BUS ROT ROT R> OUT! ;
\ from the chip; it says how long a message is once it is there
: IN!      ( bus pipe -- ) \ room for one more
  >R R@ 40 CE @ R@ AROUND  DUP 8 * R@ IN-RING +  0 OVER 4 + !  ROT SWAP !  DSB
  1+ R@ AROUND R> 40 CE ! DSB ;
: POST     ( pipe -- ) DUP 40 CE @ OVER AROUND OVER PIPE-BUF BUS SWAP IN! ;
: IN?      ( pipe -- n ) DUP NEXT-IN? @ 8 * SWAP IN-RING + 4 + @ FFFF AND ;
: IN-BUF   ( pipe -- a ) DUP NEXT-IN? @ SWAP PIPE-BUF ;
: READ-IT     ( pipe -- ) \ done with it
  DUP NEXT-IN? @ 8 * OVER IN-RING + 4 + 0 SWAP !
  DUP NEXT-IN? @ 1+ OVER AROUND SWAP NEXT-IN? ! ;

\ --- the chip's memory, by pipe 7, which copies between any two addresses ---
: COPIED?  ( -- f ) 7 OUT-IDLE? 7 IN? 0= 0= AND ;
: CARRY     ( from to n -- ok? ) SWAP 7 IN!  0 7 OUT!  ['] COPIED? 64 PATIENCE  7 READ-IT ;
: ITS      ( address for its CPU -- for the pipes )
  3A000 WL @ 7FF AND 15 LSHIFT  OVER 100000 U< 0= 100000 AND OR  SWAP FFFFF AND OR ;
7000 WIFI-RAM + CONSTANT PASSING                  \ on its way
: PEEK-IT  ( address -- n ) ITS PASSING BUS 4 CARRY IF PASSING @ ELSE -1 THEN ;
: POKE-IT  ( a address bytes -- ok? ) \ at most 800
  >R SWAP PASSING R@ 3 + 4 / CELLS>  ITS PASSING BUS SWAP R> CARRY ;
VARIABLE ONE
: POKE1    ( n address -- ok? ) SWAP ONE ! ONE SWAP 4 POKE-IT ;

\ --- reset ---
: AWAKE?   ( -- f ) 80000 WL @ 7 AND 3 = ;
: WAKE     ( -- ok? ) 1 80004 WL! ['] AWAKE? 64 PATIENCE ;
: READY?   ( -- f ) 7FC00 3A008 WL!  3A028 WL @ DUP -1 = 0= SWAP 3 AND 0= 0= AND ;
: ITS-ROM  ( -- ok? ) \ until what it starts with is up: 2; 1 is a crash
  ['] READY? 12C PATIENCE  0 3A008 WL!  7FC00 3A014 WL!  3A028 WL @ 3 AND 2 = AND ;
: RESET-CPU ( -- ) 0 3A028 WL!  0 40 800 WL BITS! ;
: RESET-CHIP ( -- ok? )
  0 1 80008 WL BITS! 14 MS  1 0 80008 WL BITS! 14 MS  WAKE 0= IF 0 EXIT THEN
  ITS-ROM 0= IF 0 EXIT THEN
  14 MS RESET-CPU PIPES-ON ITS-ROM DROP
  4 0 850 WL BITS!  0 1 800 WL BITS! A MS 1 0 800 WL BITS!
  RESET-CPU PIPES-ON ITS-ROM ;

\ --- which messages go through which pipe ---
\ number, 2 to it 1 from it, entries, most bytes, 0 0
CREATE ITS-PIPES
  0 , 2 , 20 , 100 , 0 , 0 ,   1 , 1 , 20 , 800 , 0 , 0 ,   2 , 1 , 40 , 800 , 0 , 0 ,
  3 , 2 , 20 , 800 , 0 , 0 ,   4 , 2 , 100 , 100 , 0 , 0 ,  5 , 2 , 20 , 800 , 0 , 0 ,
  6 , 3 , 20 , 1000 , 0 , 0 ,
\ service, direction, pipe: 1 control, 100 WMI, commands and events, 300 HTT, data
CREATE ITS-SERVICES
  104 , 2 , 3 ,  104 , 1 , 2 ,  102 , 2 , 3 ,  102 , 1 , 2 ,  101 , 2 , 3 ,  101 , 1 , 2 ,
  103 , 2 , 3 ,  103 , 1 , 2 ,  100 , 2 , 3 ,  100 , 1 , 2 ,  1 , 2 , 0 ,    1 , 1 , 1 ,
  FE00 , 2 , 0 , FE00 , 1 , 1 , 300 , 2 , 4 ,  300 , 1 , 1 ,  0 , 0 , 0 ,
: HOST     ( offset -- address ) 400800 + ;       \ where it looks for our wishes
: CONFIGURE ( -- ok? )
  F8 HOST PEEK-IT >R
  ITS-PIPES R@ PEEK-IT A8 POKE-IT
  ITS-SERVICES R@ 4 + PEEK-IT CC POKE-IT AND
  R@ 20 + PEEK-IT -2 AND R> 20 + POKE1 AND        \ no low power state of the link
  100 HOST PEEK-IT 6D8A0009 OR 100 HOST POKE1 AND \ memory for code: 9 banks
  CC HOST PEEK-IT 10 OR CC HOST POKE1 AND         \ go on
  0 2000 3A000 WL BITS! ;

\ --- BMI: simple commands that its ROM understands ---
VARIABLE BMI#
: BMI,     ( n -- ) 0 OUT-BUF BMI# @ + ! 4 BMI# +! ;
: BMI[     ( command -- ) 0 BMI# ! BMI, ;
: BMI-SENT? ( -- f ) 0 OUT-IDLE? ;
: ]BMI     ( -- ok? ) BMI# @ 0 0 OUT ['] BMI-SENT? BB8 PATIENCE ;
: BMI-IN?  ( -- f ) 1 IN? ;
: ]BMI?    ( -- a n | 0 0 ) \ with an answer
  1 POST ]BMI IF ['] BMI-IN? BB8 PATIENCE IF 1 IN-BUF 1 IN? 1 READ-IT EXIT THEN THEN 0 0 ;
VARIABLE CHIP-VERSION
: TARGET?  ( -- ok? ) 8 BMI[ ]BMI? C = IF 4 + @ CHIP-VERSION ! -1 ELSE DROP 0 THEN ;
: BMI@     ( address -- n ) 2 BMI[ BMI, 4 BMI, ]BMI? 4 = IF @ ELSE DROP -1 THEN ;
: BMI!     ( n address -- ok? ) 3 BMI[ BMI, 4 BMI, BMI, ]BMI ;
: BMI-DATA ( a n -- ) ROUND4 >R 0 OUT-BUF BMI# @ + R@ 4 / CELLS> R> BMI# +! ;
: RUN-IT   ( n address -- result ) 4 BMI[ BMI, BMI, ]BMI? 4 = IF @ ELSE DROP -1 THEN ;

: WIFI-CHIP ( -- ok? ) \ power and link, only once per boot; reset, and a first talk
  PCIE-STEP @ 5 < IF PCIE-ON 0= IF 0 EXIT THEN THEN  WAKE 0= IF 0 EXIT THEN
  RESET-CHIP 0= IF 0 EXIT THEN  CONFIGURE 0= IF 0 EXIT THEN  TARGET? ;

\ --- its firmware ---
CREATE PARTS 18 ALLOT                             \ three times address, length: the board's data,
: FWPART     ( i -- a ) 8 * PARTS + ;               \ a small program that reads its fuses, the firmware
: FWPART!    ( a n i -- ) FWPART DUP >R 4 + ! R> ! ;
: FWPART@    ( i -- a n ) FWPART DUP @ SWAP 4 + @ ;
: BUNDLED  ( file number -- a n ) \ ath10k has the last two in one: number, length, data
  SWAP C + BEGIN 2DUP @ = 0= WHILE DUP 4 + @ ROUND4 + 8 + REPEAT NIP DUP 8 + SWAP 4 + @ ;
: UNBUNDLE ( file -- ) DUP 4 BUNDLED 1 FWPART! 3 BUNDLED 2 FWPART! ;
VARIABLE BMI-TO
: UPLOAD   ( a n address -- ok? ) \ plain
  BMI-TO ! BEGIN DUP WHILE
    3 BMI[ BMI-TO @ BMI,  2DUP F4 MIN DUP ROUND4 BMI,  DUP BMI-TO +!  BMI-DATA
    ]BMI 0= IF 2DROP 0 EXIT THEN
    DUP F4 MIN DUP >R - SWAP R> + SWAP
  REPEAT 2DROP -1 ;
: UNPACK   ( a n address -- ok? ) \ it uncompresses this itself
  D BMI[ BMI, ]BMI 0= IF 2DROP 0 EXIT THEN
  BEGIN DUP WHILE
    E BMI[ 2DUP F8 MIN DUP ROUND4 BMI, BMI-DATA ]BMI 0= IF 2DROP 0 EXIT THEN
    DUP F8 MIN DUP >R - SWAP R> + SWAP
  REPEAT 2DROP  D BMI[ 0 BMI, ]BMI ;
: WISHES   ( -- ok? ) \ how we want it
  2 0 HOST BMI!  10 HOST BMI@ 2208 OR 10 HOST BMI! AND  0 44 HOST BMI! AND
  0 104 HOST BMI! AND  3E BC HOST BMI! AND ;
VARIABLE FUSES                                    \ what the small program said. ath10k ignores it
: WIFI-LOAD ( -- ok? )
  WISHES 0= IF 0 EXIT THEN
  0 FWPART@ 54 HOST BMI@ UPLOAD 1 58 HOST BMI! AND 0= IF 0 EXIT THEN
  1 FWPART@ 1234 UNPACK 0= IF 0 EXIT THEN  0 1234 RUN-IT FUSES !
  2 FWPART@ 1234 UNPACK  0 14 HOST BMI! AND  1 BMI[ ]BMI AND ;

\ --- HTC: messages to its services, which take so many as we have credits for ---
\ 8 bytes before each: service's number, 1 tell me of credits (2 from it: some at the end),
\ length in 2 bytes, length of what is at the end, a counter, 0 0
VARIABLE WMI-EID   VARIABLE HTT-EID   VARIABLE CREDITS   VARIABLE CREDIT-SIZE
CREATE HEARD 800 ALLOT   VARIABLE HEARD#          \ the message we waited for
VARIABLE AWAITED                                   \ its number; 80000000 + for HTC's own
: KEEP     ( a n number -- )
  AWAITED @ = IF 800 MIN DUP HEARD# ! HEARD SWAP ROUND4 4 / CELLS> 0 AWAITED ! ELSE 2DROP THEN ;
VARIABLE ON-HTT                                   \ xt ( a n -- ) for a message about data
VARIABLE ON-WMI                                   \ xt ( a n number -- ) for an event
: CREDITED ( a n -- )
  4 / FOR DUP C@ WMI-EID @ = IF DUP 1+ C@ CREDITS +! THEN 4 + NEXT DROP ;
: LAST-PART ( a n -- )
  OVER + >R BEGIN DUP R@ U< WHILE
    DUP C@ 1 = IF DUP 4 + OVER 1+ C@ CREDITED THEN DUP 1+ C@ 4 + +
  REPEAT DROP R> DROP ;
: MESSAGE  ( pipe -- )
  IN-BUF >R  R@ @ 10 RSHIFT 7F8 MIN
  R@ @ 200 AND IF R@ 4 + C@ 2DUP - R@ + 8 + OVER LAST-PART - THEN
  R@ 8 + SWAP  DUP 4 < IF 2DROP R> DROP EXIT THEN  R> C@
  DUP 0= IF DROP OVER @ FFFF AND 80000000 OR KEEP EXIT THEN
  DUP WMI-EID @ = IF DROP OVER @ FFFFFF AND >R 4 - SWAP 4 + SWAP R> ON-WMI @ EXECUTE EXIT THEN
  HTT-EID @ = ON-HTT @ AND ?DUP IF EXECUTE ELSE 2DROP THEN ;
: TAKE-ALL   ( -- ) \ all that has come
  BEGIN 0  2 FOR R@ IN? IF R@ MESSAGE R@ READ-IT R@ POST DROP -1 THEN NEXT  0= UNTIL ;
: HEAR-IT     ( ms -- ok? ) \ until what is AWAITED has come
  FOR TAKE-ALL AWAITED @ 0= IF R> DROP -1 EXIT THEN 1 MS NEXT 0 ;

: CTRL[    ( -- ) 0 BMI# ! 0 BMI, 0 BMI, ;        \ in the buffers BMI had
: ]CTRL    ( number wanted, or 0 -- ok? )
  DUP IF 80000000 OR THEN AWAITED !
  BMI# @ 8 - 10 LSHIFT 0 OUT-BUF !  BMI# @ 0 0 OUT ['] BMI-SENT? 64 PATIENCE ;
: CONNECT  ( flags service -- eid | 0 )
  CTRL[ 10 LSHIFT 2 OR BMI, BMI,  3 ]CTRL 0= IF 0 EXIT THEN
  3E8 HEAR-IT 0= IF 0 EXIT THEN  HEARD 4 + C@ IF 0 ELSE HEARD 5 + C@ THEN ;
: HTC-ON   ( -- ok? )
  ON-WMI @ 0= IF ['] KEEP ON-WMI ! THEN  0 ON-HTT !  0 WMI-EID !  0 HTT-EID !
  80000001 AWAITED !  2 FOR R@ SLOTS 1- FOR R> R@ SWAP >R POST NEXT NEXT
  1388 HEAR-IT 0= IF 0 EXIT THEN
  HEARD @ 10 RSHIFT CREDITS !  HEARD 4 + @ FFFF AND CREDIT-SIZE !
  8 300 CONNECT DUP HTT-EID ! 0= IF 0 EXIT THEN
  CREDITS @ 8 LSHIFT 100 CONNECT DUP WMI-EID ! 0= IF 0 EXIT THEN
  1 AWAITED !  CTRL[ 5 BMI, 0 BMI, 0 BMI,  AWAITED @ 0 ]CTRL SWAP AWAITED ! ;

\ --- WMI: commands and events. A number, then things of: length, tag * 10000, data ---
VARIABLE CMD#   VARIABLE CMD-SEQ
: W,       ( n -- ) 3 OUT-BUF CMD# @ + ! 4 CMD# +! ;
: ZEROS    ( n -- ) FOR 0 W, NEXT ;
: ROOM?    ( -- f ) TAKE-ALL 3 OUT-FULL? 0= CREDITS @ 0 > AND ;
: CMD[     ( number -- ) ['] ROOM? 3E8 PATIENCE DROP  0 CMD# ! 0 W, 0 W, W, ;
: TAG[     ( tag -- where ) CMD# @ SWAP 10 LSHIFT W, ;
: ]TAG     ( where -- ) CMD# @ OVER - 4 - SWAP 3 OUT-BUF + DUP @ ROT OR SWAP ! ;
: CMD-COST ( -- credits ) CMD# @ CREDIT-SIZE @ 1- + CREDIT-SIZE @ / ;
: PAID?    ( -- f ) TAKE-ALL CREDITS @ CMD-COST < 0= ;
: ]CMD     ( -- ok? )
  ['] PAID? 3E8 PATIENCE 0= IF 0 EXIT THEN  CMD-COST NEGATE CREDITS +!
  CMD# @ 8 - 10 LSHIFT 100 OR WMI-EID @ OR 3 OUT-BUF !
  CMD-SEQ @ FF AND 8 LSHIFT 3 OUT-BUF 4 + !  1 CMD-SEQ +!
  CMD# @ WMI-EID @ 3 OUT -1 ;
VARIABLE EV   VARIABLE EV#                        \ the event at hand
: TLV      ( tag -- a n | 0 0 ) \ the first such thing in it
  >R EV @ BEGIN DUP EV @ EV# @ + U< WHILE
    DUP @ 10 RSHIFT R@ = IF R> DROP DUP 4 + SWAP @ FFFF AND EXIT THEN
    DUP @ FFFF AND 4 + +
  REPEAT DROP R> DROP 0 0 ;
: HEARD-IT ( -- ) HEARD EV ! HEARD# @ EV# ! ;
CREATE WE-NEED                                    \ most as ath10k has it
  4 , 21 , 4 , 4 , 2 , 42 , 10 , 7 , 7 , 64 , 64 , 64 , 28 , 1 , 4 , 4 , 4 , 8 , 0 , 0 , 0 ,
  400 , 20 , 0 , 0 , 0 , 0 , 2 , 420 , 2 , 1 , 20 , 2 , 5 , 16 , 6 , 0 , 1 , 1 , 0 , 0 , 0 , 0 , 200 ,
CREATE OUR-MAC 8 ALLOT
VARIABLE CHUNKS                                   \ how many pieces of our memory it wanted
: WMI-ON   ( -- ok? ) \ after its first event: tells our wishes, and gets its address
  1388 HEAR-IT 0= IF 0 EXIT THEN  HEARD-IT
  20 TLV 50 U< IF DROP 0 EXIT THEN 48 + @ CHUNKS !
  CHUNKS @ IF 0 EXIT THEN                         \ this firmware wants none
  1 CMD[ 4A TAG[ 1000000 W, 35 W, 5F414351 W, 4C4D W, 3 ZEROS ]TAG
    4B TAG[ WE-NEED 2C FOR DUP @ W, 4 + NEXT DROP ]TAG  12 TAG[ ]TAG
  2 AWAITED ! ]CMD 0= IF 0 EXIT THEN  1388 HEAR-IT 0= IF 0 EXIT THEN
  HEARD-IT 23 TLV 24 U< IF DROP 0 EXIT THEN
  DUP 20 + @ SWAP 18 + OUR-MAC 2 CELLS>  0= ;

\ --- networks nearby ---
\ each: address 8, channel, strength over the noise, length of name, name 20, secrecy 1 any 2 RSN
\ (WPA2) with a password and AES, which cipher it uses for all, times heard
28 CONSTANT #NETS                                 \ at most
CREATE NETS #NETS 40 * ALLOT
CREATE BEACON 800 ALLOT   VARIABLE BEACON#        \ the frame at hand
: NET      ( i -- a ) 40 * NETS + ;
: SAME-MAC? ( a1 a2 -- f ) 2DUP @ SWAP @ = ROT ROT 4 + @ SWAP 4 + @ XOR FFFF AND 0= AND ;
: NET-OF   ( address -- a | 0 ) \ its entry, or an empty one
  #NETS 0 BEGIN 2DUP > WHILE                      ( address max i )
    DUP NET 3C + @ 0= IF NET NIP NIP EXIT THEN
    >R OVER R@ NET SAME-MAC? IF 2DROP R> NET EXIT THEN R> 1+
  REPEAT 2DROP DROP 0 ;
: TAGGED   ( from number -- a n | 0 0 ) \ from there in the frame: number, length, data, ...
  SWAP BEACON + BEGIN DUP 2 + BEACON BEACON# @ + U< WHILE
    2DUP C@ = IF NIP DUP 2 + SWAP 1+ C@ 2DUP + BEACON BEACON# @ + SWAP U< IF 2DROP 0 0 THEN EXIT THEN
    DUP 1+ C@ + 2 +
  REPEAT 2DROP 0 0 ;
VARIABLE SUITE-END
: SUITE?   ( a kind -- a' f ) \ a count, then that many of 00 0F AC kind: is this one there?
  SWAP DUP C@ SWAP 2 + SWAP  0 SWAP  10 MIN       ( kind a f n )
  FOR OVER 4 + SUITE-END @ SWAP U< 0= IF OVER 3 + C@ >R >R OVER R> SWAP R> = OR THEN SWAP 4 + SWAP NEXT
  ROT DROP ;
: RSN      ( a n -- cipher for all | 0 ) \ 0 if it isn't a password with AES
  DUP 14 < IF 2DROP 0 EXIT THEN  OVER + SUITE-END !
  DUP 5 + C@ >R  6 + 4 SUITE? SWAP 2 SUITE? NIP AND R> AND ;
: NET!     ( channel strength -- ) \ notes what a beacon or answer says
  BEACON 10 + NET-OF DUP 0= IF 2DROP DROP EXIT THEN >R
  BEACON 10 + R@ 2 CELLS>  R@ C + !  R@ 8 + !  1 R@ 3C + +!
  24 0 TAGGED 20 MIN DUP IF OVER C@ IF
    DUP R@ 10 + !  R@ 14 + SWAP FOR OVER C@ OVER C! 1+ SWAP 1+ SWAP NEXT 2DROP
  ELSE 2DROP THEN ELSE 2DROP THEN
  BEACON 22 + C@ 10 AND 0= 0= 1 AND  24 30 TAGGED RSN DUP R@ 38 + !  IF 2 OR THEN R> 34 + ! ;
: MGMT-FRAME ( -- ) \ a management frame: strength and channel, then itself
  2C TLV 18 < IF DROP EXIT THEN DUP 14 + @ 29 AND IF DROP EXIT THEN
  DUP >R 10 + @ 800 MIN BEACON# !
  11 TLV BEACON# @ < IF DROP R> DROP EXIT THEN
  BEACON BEACON# @ ROUND4 4 / CELLS>
  BEACON C@ DUP 80 = SWAP 50 = OR IF R@ @ R@ 4 + @ NET! THEN R> DROP ;
VARIABLE ON-FRAME                                 \ xt ( -- ) for other frames, or 0
VARIABLE SCANNING
: SCAN-EVENT ( -- ) 24 TLV IF @ 52 AND IF 0 SCANNING ! THEN ELSE DROP THEN ;
: WMI-EVENT  ( a n number -- )
  >R 2DUP EV# ! EV !
  R@ 7001 = IF MGMT-FRAME ON-FRAME @ ?DUP IF EXECUTE THEN THEN
  R@ 3001 = IF SCAN-EVENT THEN  R> KEEP ;

CREATE BANDS  96C , 5 , B ,  143C , 14 , 8 ,  157C , 14 , B ,  1671 , 14 , 5 ,  \ MHz, step, how many
VARIABLE DO-CHANNEL                               \ xt ( MHz -- )
: CHANNELS ( xt -- )
  DO-CHANNEL !  BANDS 4 FOR
    DUP @ OVER 8 + @ FOR DUP DO-CHANNEL @ EXECUTE OVER 4 + @ + NEXT DROP C +
  NEXT DROP ;
: CHANNEL, ( MHz -- ) \ 11b/g at 2.4 GHz; above channel 11 never speak first
  50 TAG[ SWAP DUP W, DUP W, 0 W, DUP 1000 U< 1 AND SWAP 99E > 80 AND OR W, 282800 W, 2800 W, ]TAG ;
: CHANNELS! ( -- ok? ) 3003 CMD[ 4F TAG[ 23 W, ]TAG 12 TAG[ ['] CHANNEL, CHANNELS ]TAG ]CMD ;
: STATION  ( -- ok? ) \ we are one
  5001 CMD[ 56 TAG[ 0 W, 2 W, 0 W, OUR-MAC @ W, OUR-MAC 4 + @ W, ]TAG ]CMD ;
: LISTEN-ALL ( -- ok? ) \ starts going through the channels, only listening, 150 ms on each
  -1 SCANNING !
  3001 CMD[ 4D TAG[ A001 W, A001 W, 0 W, 1 W, 15F W, 32 W, 96 W, 32 W, 1F4 W, 0 W, 0 W, 0 W,
    4E20 W, 5 W, 21 W,  0 W, 23 W, 1 W, 0 W, 0 W, 3 W, 4 ZEROS ]TAG
  10 TAG[ ['] W, CHANNELS ]TAG  13 TAG[ ]TAG  13 TAG[ -1 W, FFFF W, ]TAG  11 TAG[ ]TAG ]CMD ;
: WIFI-SCAN ( -- networks ) \ takes 6 seconds
  NETS #NETS 10 * WIPE  LISTEN-ALL 0= IF 0 EXIT THEN
  2EE0 FOR TAKE-ALL SCANNING @ IF 1 MS THEN NEXT
  0 #NETS FOR R@ 1- NET 3C + @ IF 1+ THEN NEXT ;
: WIFI-BOOT ( -- ok? ) \ the three PARTS set before
  WIFI-CHIP 0= IF 0 EXIT THEN  WIFI-LOAD 0= IF 0 EXIT THEN
  ['] WMI-EVENT ON-WMI !  HTC-ON 0= IF 0 EXIT THEN  WMI-ON ;
: TWINS?   ( net net -- f ) \ the same secrecy and name: two doors to one network
  2DUP 34 + @ SWAP 34 + @ = >R  10 + SWAP 10 + R>
  9 FOR >R OVER @ OVER @ = R> AND >R 4 + SWAP 4 + SWAP R> NEXT NIP NIP ;
: BETTER?  ( i j -- f ) NET SWAP NET 2DUP TWINS? >R C + @ SWAP C + @ < R> AND ;
: STRONGEST ( i -- i' ) #NETS FOR R@ 1- 2DUP BETTER? IF NIP ELSE DROP THEN NEXT ;
: NET-TALKS ( -- a ) \ what else sends output over USB, see remote.fth
  S" TALKING" FIND ?DUP 0= IF S" ECHO" FIND THEN 4 + @ EXECUTE ;
NET-TALKS CONSTANT NET-TALK
: .NETS    ( -- ) \ each network once: number, channel, strength, secrecy, name: on the screen only, not over USB
  ECHO @ NET-TALK @ 0 ECHO ! 0 NET-TALK !  #NETS 0 BEGIN 2DUP > WHILE
    DUP NET DUP 3C + @ 0= 0= OVER 10 + @ 0= 0= AND >R OVER DUP STRONGEST = R> AND IF  \ heard, and with a name
      OVER 3 U.R SPACE  DUP 8 + @ 4 U.R SPACE  DUP C + @ 4 U.R SPACE  DUP 34 + @ DUP 2 AND IF DROP ." WPA2 " ELSE IF ." other" ELSE ." open " THEN THEN
      SPACE DUP 14 + SWAP 10 + @ TYPE CR ELSE DROP THEN
  1+ REPEAT 2DROP NET-TALK ! ECHO ! ;
