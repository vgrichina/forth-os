\ wlan.fth: joins a wireless network, Nexus 5X: open ones, and WPA2 with a password
\ and AES. Needs wifi.fth, wpa.fth. The chip encrypts, but we do the talk about keys.
\ It speaks the old rates only, up to 54 Mbit/s: no 802.11n or ac yet.
HEX

\ --- messages about data: "HTT", pipe 4 ---
VARIABLE HTT#
: H,       ( n -- ) 4 OUT-BUF HTT# @ + ! 4 HTT# +! ;
: HTT-ROOM? ( -- f ) 4 OUT-FULL? 0= ;
: HTT[     ( -- ) ['] HTT-ROOM? 3E8 PATIENCE DROP 0 HTT# ! 0 H, 0 H, ;
: ]HTT     ( -- ) HTT# @ 8 - 10 LSHIFT HTT-EID @ OR 4 OUT-BUF !  HTT# @ HTT-EID @ 4 OUT ;

\ --- received frames: we post empty buffers in a ring, it fills them in its own order ---
\ It writes 168 bytes on each before the frame itself; at 4 are what went wrong
3F CONSTANT #POSTED                               \ always less than half the ring of 80
: RX-RING  ( -- a ) WIFI-RAM 7800 + ;
: RX-INDEX ( -- a ) WIFI-RAM 7A00 + ;
: POST-RX  ( a -- ) \ an empty one
  0 OVER 4 + !  BUS RX-INDEX @ 4 * RX-RING + ! DSB  RX-INDEX @ 1+ 7F AND RX-INDEX ! DSB ;
VARIABLE HTT-VERSION   VARIABLE SENT-OK   VARIABLE PEER   VARIABLE RX-BAD   VARIABLE MANAGED
CREATE INCOMING 800 ALLOT                           \ a received one: from 18 on as it was sent:
VARIABLE INCOMING#                                  \ AA AA 3 0 0 0, type, data
VARIABLE ON-PACKET                                \ xt ( a n type -- ) after that header
VARIABLE ON-EAPOL                                 \ xt ( a n -- ) about keys
: PACKET-IN ( a n -- ) \ a frame in uncached memory
  7F0 MIN DUP INCOMING# !  INCOMING SWAP ROUND4 4 / CELLS>
  INCOMING# @ 20 < INCOMING 18 + @ 3AAAA = 0= OR IF EXIT THEN
  INCOMING 20 + INCOMING# @ 20 -  INCOMING 1E + C@ 8 LSHIFT INCOMING 1F + C@ OR
  DUP 888E = IF DROP ON-EAPOL ELSE ON-PACKET THEN
  @ ?DUP IF EXECUTE ELSE 2DROP THEN ;
: RX-ONE   ( bus length -- )
  OVER PHYS WIFI-RAM 40000 + - DUP 0< SWAP 2FFFF > OR IF 2DROP 1 RX-BAD +! EXIT THEN
  SWAP PHYS SWAP OVER 4 + @ DUP 0< SWAP 78030000 AND 0= AND   ( a length good? )
  IF OVER 168 + SWAP PACKET-IN ELSE DROP 1 RX-BAD +! THEN POST-RX ;
: HTT-EVENT ( a n -- )
  DROP DUP C@
  DUP 0= IF OVER @ 8 RSHIFT FFFF AND HTT-VERSION ! THEN
  DUP 3 = IF OVER @ 10 RSHIFT PEER ! THEN
  DUP 7 = IF OVER 2 + C@ SENT-OK +! THEN
  DUP E = IF OVER 8 + @ DUP MANAGED ! 0= IF 1 SENT-OK +! THEN THEN  \ a management frame: 0 is sent
  12 = IF DUP 6 + C@ OVER 7 + C@ 8 LSHIFT OR SWAP 8 + SWAP
    FOR DUP @ OVER 4 + @ FFFF AND RX-ONE 8 + NEXT THEN DROP ;
: HTT-ON   ( -- ok? ) \ once
  ['] HTT-EVENT ON-HTT !  -1 HTT-VERSION !  HTT[ 0 H, ]HTT
  3E8 FOR TAKE-ALL HTT-VERSION @ -1 = IF 1 MS THEN NEXT  HTT-VERSION @ 8 RSHIFT 3 = 0= IF 0 EXIT THEN
  RX-RING 81 WIPE  #POSTED FOR R@ 1- 800 * 40000 + WIFI-RAM + POST-RX NEXT
  HTT[ 102 H, RX-INDEX BUS H, RX-RING BUS H, 7800080 H, RX-INDEX @ 10 LSHIFT FFFF OR H,
    5A004A H, 25001B H, 1A0004 H, C0007 H, 20001 H, ]HTT -1 ;

\ --- frames to send: 20 buffers in turn. First its address and length, at 10 the frame ---
VARIABLE TX-SLOT   VARIABLE TX-AT
: TX-BUF   ( -- a ) TX-SLOT @ 1F AND 800 * 70000 + WIFI-RAM + ;
: T,       ( c -- ) TX-AT @ C! 1 TX-AT +! ;
: T,,      ( n -- ) DUP 8 RSHIFT T, T, ;          \ two bytes, high one first
: T,S      ( a n -- ) FOR COUNT T, NEXT DROP ;
: MAC,     ( a -- ) 6 T,S ;
CREATE BSSID 8 ALLOT                              \ the access point we talk to
VARIABLE SEQUENCE
: TX[      ( to type -- ) \ type: the first two bytes, low one first
  TX-BUF 10 + TX-AT !  DUP T, 8 RSHIFT T, 0 T,, BSSID MAC, OUR-MAC MAC, MAC,
  SEQUENCE @ 4 LSHIFT DUP T, 8 RSHIFT T, 1 SEQUENCE +! ;
: ]TX      ( flags -- ) \ flags: 21 or 25 and kind * 10000
  TX-AT @ TX-BUF 10 + - >R                        \ length
  TX-BUF 10 + BUS TX-BUF !  R@ TX-BUF 4 + !  0 TX-BUF 8 + !  0 TX-BUF C + !
  HTT[ DUP FFFF AND 8 LSHIFT 1 OR SWAP 10 RSHIFT 6 LSHIFT 800 OR 10 LSHIFT OR H,
  TX-SLOT @ 1F AND 10 LSHIFT R@ OR H,
  TX-BUF BUS H,  FFFF H,
  TX-BUF 10 + R> 34 MIN 3 + 4 / FOR DUP @ H, 4 + NEXT DROP ]HTT  1 TX-SLOT +! ;
VARIABLE KEYED                                    \ nonzero once the chip has our keys
: DATA[    ( to type -- ) \ type as in Ethernet
  SWAP KEYED @ IF 4108 ELSE 108 THEN TX[ AAAA T,, 300 T,, 0 T,, T,, ;
: ]DATA    ( -- ) KEYED @ IF 100021 ELSE 100025 THEN ]TX ;
\ A management frame goes whole: where its list would be, is itself
: ]MANAGE  ( -- )
  TX-AT @ TX-BUF 10 + - >R  TX-BUF 10 + R@ + 3 FOR 0 OVER C! 1+ NEXT DROP
  HTT[ C406501 H,  TX-SLOT @ 1F AND 10 LSHIFT R@ OR H,  TX-BUF 10 + BUS H,  FFFF H,
  TX-BUF 10 + R> 34 MIN 3 + 4 / FOR DUP @ H, 4 + NEXT DROP ]HTT  1 TX-SLOT +! ;

\ --- joining: "authentication", then "association" ---
VARIABLE JOINING                                  \ entry of the network, see NET
VARIABLE AUTH   VARIABLE ASSOC   VARIABLE AID     \ what it answered: 0 is good, -1 nothing yet
VARIABLE THROWN                                     \ why it threw us out
: SAID-AT   ( offset -- n ) BEACON + DUP C@ SWAP 1+ C@ 8 LSHIFT OR ;
: JOIN-FRAME ( -- )
  BEACON 4 + OUR-MAC SAME-MAC? 0= BEACON A + BSSID SAME-MAC? 0= OR IF EXIT THEN
  BEACON C@
  DUP B0 = IF 1C SAID-AT AUTH ! THEN
  DUP 10 = IF 1A SAID-AT ASSOC ! 1C SAID-AT 3FFF AND AID ! THEN
  DUP C0 = SWAP A0 = OR IF 18 SAID-AT THROWN ! THEN ;
: UNTIL-SET ( variable ms -- f ) \ while it is -1
  FOR TAKE-ALL DUP @ -1 = 0= IF R> 2DROP -1 EXIT THEN 1 MS NEXT DROP 0 ;
: MHZ      ( channel -- n ) DUP E = IF DROP 9B4 EXIT THEN DUP F < IF 967 ELSE 1388 THEN SWAP 5 * + ;
: OLD?     ( -- f ) JOINING @ 8 + @ F < ;         \ 2.4 GHz
: TUNE-IN     ( -- ok? ) \ its channel
  5003 CMD[ 58 TAG[ 0 W, 0 W, 64 W, 1 W, 0 W, 9 ZEROS 4 ZEROS ]TAG
    50 TAG[ JOINING @ 8 + @ MHZ DUP W, W, 0 W, OLD? 1 AND W, 282800 W, 2800 W, ]TAG  12 TAG[ ]TAG
  5001 AWAITED ! ]CMD 0= IF 0 EXIT THEN  BB8 HEAR-IT 0= IF 0 EXIT THEN
  HEARD-IT 28 TLV 10 < IF DROP 0 ELSE C + @ 0= THEN ;  \ status: 0 is good
: BSSID,   ( -- ) BSSID @ W, BSSID 4 + @ W, ;
: PEER!    ( value number -- ok? ) 6004 CMD[ 64 TAG[ 0 W, BSSID, SWAP W, SWAP W, ]TAG ]CMD ;
: WITH-IT  ( -- ok? ) \ tells the chip whom we will talk to
  -1 PEER !  6001 CMD[ 61 TAG[ 0 W, BSSID, 0 W, ]TAG ]CMD DROP  PEER BB8 UNTIL-SET ;
CREATE OLD-RATES 82 C, 84 C, 8B C, 96 C, C C, 12 C, 18 C, 24 C, 30 C, 48 C, 60 C, 6C C,
: RATES    ( -- a n ) OLD-RATES OLD? IF C ELSE 4 + 8 THEN ;
: SUITE,   ( kind -- ) 0 T, FAC T,, T, ;
: RSN,     ( -- ) \ which secrecy we choose
  3014 T,, 100 T,, JOINING @ 38 + @ SUITE,  100 T,, 4 SUITE,  100 T,, 2 SUITE,  0 T,, ;
: ?SAFE    ( -- f ) JOINING @ 34 + @ ;
: SAY-AUTH ( -- ok? )
  -1 AUTH !  8 FOR
    BSSID B0 TX[ 0 T,, 100 T,, 0 T,, ]MANAGE
    AUTH 1F4 UNTIL-SET IF R> DROP AUTH @ 0= EXIT THEN
  NEXT 0 ;
: SAY-ASSOC ( -- ok? )
  -1 ASSOC !  8 FOR
    BSSID 0 TX[ ?SAFE IF 31 ELSE 21 THEN T, 4 T,  A00 T,,
    0 T, JOINING @ 10 + @ DUP T, JOINING @ 14 + SWAP T,S
    1 T, 8 T, RATES DROP 8 T,S  RATES 8 - DUP IF 32 T, DUP T, SWAP 8 + SWAP T,S ELSE 2DROP THEN
    ?SAFE IF RSN, THEN ]MANAGE
    ASSOC 1F4 UNTIL-SET IF R> DROP ASSOC @ 0= EXIT THEN
  NEXT 0 ;
: WB,   ( a n -- ) \ in a command
  ROUND4 4 / FOR DUP C@ OVER 1+ C@ 8 LSHIFT OR OVER 2 + C@ 10 LSHIFT OR OVER 3 + C@ 18 LSHIFT OR W, 4 + NEXT DROP ;
: ASSOCIATED ( -- ok? ) \ tells the chip
  6005 CMD[ 65 TAG[ BSSID, 0 W, 1 W, AID @ W, ?SAFE IF 5 ELSE 1 THEN W, 421 W, A W, 4 ZEROS 1 W, 0 W,
    OLD? 1 AND W, 0 W, 0 W, RATES NIP W, 0 W, ]TAG
    11 TAG[ RATES WB, ]TAG 11 TAG[ ]TAG  66 TAG[ 4 ZEROS ]TAG ]CMD
  5005 CMD[ 5C TAG[ 0 W, AID @ W, BSSID, ]TAG ]CMD AND  1 FF PEER! AND ;

\ --- the four messages that make the keys ---
\ EAPOL: 2 3, length, 2, info, length of key, counter 8, random number 20 (at 11), then 20,
\ a sum 10 (at 51), length, data (at 63)
CREATE EAPOL 800 ALLOT   VARIABLE EAPOL#          \ as received
CREATE SNONCE 20 ALLOT   CREATE PTK 40 ALLOT      \ 10 to sign, 10 to unwrap, 10 for the chip
CREATE PTK-TEXT 4C ALLOT                          \ both addresses, both random numbers
CREATE EAPOL-OUT 80 ALLOT   VARIABLE EAPOL-OUT#   CREATE SUM 14 ALLOT
CREATE GTK 60 ALLOT                               \ as it came
: EAPOL-IN ( a n -- ) 7F0 MIN DUP EAPOL# ! EAPOL SWAP ROUND4 4 / CELLS> ;
: LESS?    ( a1 a2 n -- f ) \ as numbers, first byte highest
  FOR OVER C@ OVER C@ 2DUP = IF 2DROP 1+ SWAP 1+ SWAP ELSE < R> DROP NIP NIP EXIT THEN NEXT 2DROP 0 ;
: BOTH     ( a1 a2 n to -- ) \ the lower one first
  >R >R 2DUP R@ LESS? 0= IF SWAP THEN  OVER R> R@ SWAP DUP >R BYTES> NIP  R> R> OVER + SWAP BYTES> ;
: PTK!     ( -- )
  BSSID OUR-MAC 6 PTK-TEXT BOTH  EAPOL 11 + SNONCE 20 PTK-TEXT C + BOTH
  PMK 20 S" Pairwise key expansion" PTK-TEXT 4C PTK 3 PRF ;
CREATE OUR-RSN 16 ALLOT
: OUR-RSN! ( -- ) TX-AT @ OUR-RSN TX-AT ! RSN, TX-AT ! ;
: R!       ( c offset -- ) EAPOL-OUT + C! ;
: SIGN     ( a n -- ) PTK 10 HMAC[ SHA-BYTES SUM ]HMAC ;
: REPLY!   ( info data? -- ) \ builds and sends it
  EAPOL-OUT 80 BLANK  2 0 R! 3 1 R!  IF OUR-RSN EAPOL-OUT 63 + 16 BYTES> 16 62 R! 79 ELSE 63 THEN EAPOL-OUT# !
  EAPOL-OUT# @ 4 - 3 R!  2 4 R!  DUP 8 RSHIFT 5 R! DUP 6 R!
  EAPOL 9 + EAPOL-OUT 9 + 8 BYTES>  10A = IF SNONCE EAPOL-OUT 11 + 20 BYTES> THEN
  EAPOL-OUT EAPOL-OUT# @ SIGN  SUM EAPOL-OUT 51 + 10 BYTES>
  BSSID 888E DATA[ EAPOL-OUT EAPOL-OUT# @ T,S ]DATA ;
: SIGNED?  ( -- f )
  EAPOL 51 + EAPOL-OUT 10 BYTES>  EAPOL 51 + 10 BLANK  EAPOL EAPOL 2 + C@ 8 LSHIFT EAPOL 3 + C@ OR 4 + 7F0 MIN SIGN
  -1 10 FOR EAPOL-OUT R@ 1- + C@ SUM R@ 1- + C@ = AND NEXT ;
: INFO     ( -- n ) EAPOL 5 + C@ 8 LSHIFT EAPOL 6 + C@ OR ;
VARIABLE GTK-AT                                   \ in GTK: 0 0 F AC 1, number, 0, key
: GTK?     ( n -- f ) \ unwrapped n bytes hold it?
  GTK SWAP OVER + SWAP                            ( end a )
  BEGIN 2DUP 8 + SWAP U< WHILE
    DUP C@ DD = OVER 2 + BE@ FAC01 = AND IF GTK-AT ! DROP -1 EXIT THEN DUP 1+ C@ + 2 + REPEAT 2DROP 0 ;
: GTK!     ( -- ok? )
  EAPOL 61 + C@ IF 0 EXIT THEN  EAPOL 62 + C@ DUP 60 > IF DROP 0 EXIT THEN
  >R PTK 10 + EAPOL 63 + R@ GTK UNWRAP  R> 8 - SWAP IF GTK? ELSE DROP 0 THEN ;
VARIABLE KEY-INDEX   VARIABLE KEY-GROUP   VARIABLE CIPHER   VARIABLE KEY-SIZE
: KEY!     ( a n cipher group? number -- ok? ) \ gives one to the chip
  KEY-INDEX ! KEY-GROUP ! CIPHER ! KEY-SIZE !
  5009 CMD[ 60 TAG[ 0 W, BSSID, KEY-INDEX @ W, KEY-GROUP @ W, CIPHER @ W, E ZEROS
    KEY-SIZE @ W, CIPHER @ 2 = 8 AND DUP W, W, ]TAG
    11 TAG[ SWAP KEY-SIZE @ WB, ]TAG
  5003 AWAITED ! ]CMD IF 3E8 HEAR-IT ELSE 0 THEN ;
VARIABLE JOINED
: GROUP-KEY ( -- ok? ) \ WPA2's old cipher, 2, has two sums that go the other way around
  GTK-AT @ 8 +  JOINING @ 38 + @ 2 = IF 20 2 ELSE 10 4 THEN  1 GTK-AT @ 6 + C@ 3 AND KEY! ;
: ANSWER-KEYS ( -- ) \ to what came
  INFO 7 AND 2 = 0= IF EXIT THEN
  INFO 188 AND 88 = IF PTK! 10A -1 REPLY! EXIT THEN                     \ 1st: 2nd
  SIGNED? 0= IF EXIT THEN
  INFO 1C8 AND 1C8 = IF GTK! 0= IF EXIT THEN                            \ 3rd: 4th
    30A 0 REPLY!  JOINED @ IF EXIT THEN  14 MS TAKE-ALL  PTK 20 + 10 4 0 0 KEY! GROUP-KEY AND
    IF 1 3 PEER! DROP -1 KEYED ! -1 JOINED ! THEN EXIT THEN
  INFO 388 AND 380 = IF GTK! IF 302 0 REPLY! GROUP-KEY DROP THEN THEN ; \ a new one for all

\ --- real random numbers: the chip has a source of noise ---
: NOISE    ( -- n ) F9BFF004 PHYS BEGIN DUP @ 1 AND UNTIL 4 - @ ;
: SNONCE!  ( -- ) 0 2000 1484 GCC + BITS! DSB 1 MS  8 FOR NOISE SNONCE R@ 1- 4 * + ! NEXT ;

: WLAN-DO  ( -- ) \ whatever has come; call it often
  TAKE-ALL  EAPOL# @ IF ANSWER-KEYS 0 EAPOL# ! THEN ;
: WELL?    ( -- f ) 3A028 WL @ 3 AND 2 = ;        \ 1: its firmware crashed, as when nobody takes its messages
: WLAN-ON  ( -- ok? ) \ after WIFI-BOOT, once; it hears nothing before HTT-ON
  ['] JOIN-FRAME ON-FRAME !  ['] EAPOL-IN ON-EAPOL !
  HTT-ON CHANNELS! AND STATION AND
  5008 CMD[ 5F TAG[ 0 W, 30 W, 1 W, ]TAG ]CMD AND
  9001 CMD[ 6C TAG[ 0 W, 0 W, ]TAG ]CMD AND ;
: WLAN-LEAVE ( -- )
  JOINING @ 0= IF EXIT THEN
  BSSID C0 TX[ 300 T,, ]MANAGE 32 MS TAKE-ALL
  5007 CMD[ 5E TAG[ 0 W, ]TAG ]CMD  5006 CMD[ 5D TAG[ 0 W, ]TAG 5002 AWAITED ! ]CMD 2DROP 3E8 HEAR-IT DROP
  6002 CMD[ 62 TAG[ 0 W, BSSID, ]TAG ]CMD DROP  0 JOINING !  0 KEYED ! 0 JOINED ! ;
CREATE LAST-NET 40 ALLOT                          \ entry of the one we joined last
: WLAN-AGAIN ( -- why ) \ joins that, with the key in PMK; 0 is success
  WLAN-LEAVE  LAST-NET DUP JOINING !  BSSID 2 CELLS>  BSSID 4 + DUP @ FFFF AND SWAP !
  ?SAFE IF ?SAFE 2 AND 0= IF 9 EXIT THEN OUR-RSN! SNONCE! THEN
  0 KEYED ! 0 JOINED ! 0 EAPOL# ! -1 THROWN !
  TUNE-IN 0= IF 1 EXIT THEN  WITH-IT 0= IF 2 EXIT THEN
  SAY-AUTH 0= IF 3 EXIT THEN  SAY-ASSOC 0= IF 4 EXIT THEN
  ASSOCIATED 0= IF 5 EXIT THEN  ?SAFE 0= IF -1 JOINED ! 0 EXIT THEN
  1388 FOR WLAN-DO JOINED @ IF R> DROP 0 EXIT THEN PAUSE 1 MS NEXT 6 ;
: WLAN-JOIN ( password n entry -- why )
  DUP LAST-NET 10 CELLS>  34 + @ 2 AND IF LAST-NET 14 + LAST-NET 10 + @ PMK! ELSE 2DROP THEN  WLAN-AGAIN ;

\ --- from the phone's own storage: the firmware of the installed Android. Needs files.fth ---
1000000 CONSTANT WIFI-FILES                       \ where they go, 100000 each
: GET-PART ( path n i -- ok? )
  DUP >R 14 LSHIFT WIFI-FILES + DUP >R 100000 LOAD-FILE  R> OVER R> FWPART! 0 > ;
: ANDROID-PARTS ( -- ok? )
  S" vendor/firmware/bdwlan30.bin" 0 GET-PART  S" vendor/firmware/otp30.bin" 1 GET-PART AND
  S" vendor/firmware/qwlan30.bin" 2 GET-PART AND ;
