\ bt.fth: the Bluetooth half of the QCA6174, Nexus 5X. Needs rpm.fth, and files.fth for the firmware.
\     BT-UP .          power, speed, firmware of the phone's Android, reset: -1 if all went well
\     4 SECS BLE-SCAN  looks for low energy devices, and asks each for its name
\     .STRENGTHS       how strong each is; .DEVICES shows names, too, on the phone's screen only
\ What it sends is scan requests, from a random address, and the inquiry of classic Bluetooth, which has
\ no address at all. It never connects or pairs, and never tells the phone's own address.
\ It hangs on a serial port, UART 2 of BLSP 2, and speaks HCI, the commands of every Bluetooth
\ chip. After Qualcomm's msm_serial_hs.c, bluetooth-power.c and hw_rome.c, and the device tree.
HEX

\ --- the serial port: no interrupts, no DMA ---
F995E000 PHYS CONSTANT BT-UART
: BT@      ( register -- n ) BT-UART + @ ;
: BT!      ( n register -- ) BT-UART + ! DSB ;
: BT-GCC!  ( n offset -- ) GCC + ! DSB ;
\ In 1/1000 s. TICKS starts over every 223 s, so nothing here may wait longer
: MS-SINCE    ( ticks -- ms ) TICKS SWAP - HZ 3E8 / U/MOD NIP ;
: SECS     ( n -- ms ) 3E8 * ;
: BT-TILL  ( mask register ms -- ok? ) \ one of these bits is 1
  TICKS >R BEGIN >R 2DUP BT@ AND IF R> R> 2DROP 2DROP -1 EXIT THEN R>
    DUP R@ MS-SINCE < UNTIL R> 2DROP 2DROP 0 ;

\ Speeds: the chip's number for it, then of our clock, 16 times as fast: source and divider, M, N, and
\ the port's own divider. All are in the stock driver's table; the last, the stock speed, needs
\ a higher voltage of the whole processor than 32 MHz do, and we do not ask who set which
CREATE BT-SPEEDS
   0 , 2101 , C0 , 3D09 , CC ,           \ 115200 bits per second: as it wakes up
   B , 2109 ,  2 ,    F , FF ,           \ 1 million
   E ,  118 ,  0 ,    0 , FF ,           \ 3 million
VARIABLE BT-SPEED                        \ which one, 0 to 2
VARIABLE BT-FAST   1 BT-FAST !           \ the one to change to
: BT-RATE    ( field -- n ) 4 * BT-SPEED @ 14 * + BT-SPEEDS + @ ;
: BT-AWAKE ( -- ok? ) \ clocks of the port and its bus: without them a look at a register hangs all
  GCC 1484 + @ 8000 OR 1484 BT-GCC!  A44 CLOCK DSB
  40 FOR GCC A44 + @ GCC 944 + @ OR 80000000 AND 0= IF R> DROP -1 EXIT THEN 1 MS NEXT 0 ;
: BT-CLOCK ( -- ) \ their speed
  1 BT-RATE A50 BT-GCC!  2 BT-RATE A54 BT-GCC!
  3 BT-RATE DUP IF 2 BT-RATE - -1 XOR THEN A58 BT-GCC!  3 BT-RATE DUP IF -1 XOR THEN A5C BT-GCC!
  GCC A4C + @ 1 OR A4C BT-GCC!  1 GCC A4C + SETTLE ;        \ take it over
: BT-READY  ( on? -- ) \ may it send? on 1: the port says so itself, while there is room
  IF F0 0 BT! ELSE 70 0 BT! E0 A8 BT! THEN ;
: BT-PORT  ( -- ok? ) \ 8 bits, no parity; both sides wait if the other is not ready
  BT-AWAKE 0= IF 0 EXIT THEN
  0 B0 BT!  A A8 BT!  0 3C BT!  70 0 BT!  74 4 BT!          \ no interrupts; off
  4 BT-RATE A0 BT!  BT-CLOCK                                \ in this order
  10 A8 BT! 20 A8 BT! 30 A8 BT! 40 A8 BT! 70 A8 BT! 80 A8 BT!  \ forget all
  37 C8 BT!  1F 18 BT!  0 1C BT!  0 20 BT!
  20 3C BT!  FFFFFF 34 BT!  500 A8 BT!                      \ one byte per read
  5 A8 BT!  1 BT-READY  D0 A8 BT!  -1 ;                     \ on, and only then ready

VARIABLE BT-LOST                         \ bytes that nobody fetched in time
: BT-BYTE  ( ms -- c | -1 )
  TICKS >R BEGIN
    A4 BT@ DUP 10 AND IF 1 BT-LOST +! 30 A8 BT! THEN
    1 AND IF R> 2DROP 140 BT@ FF AND EXIT THEN
  DUP R@ MS-SINCE > 0= UNTIL R> 2DROP -1 ;
: BT-SEND  ( a n -- ok? ) \ a: on a cell
  8 A4 3E8 BT-TILL 0= IF 2DROP 0 EXIT THEN                  \ all before is out
  300 A8 BT!  DUP 40 BT!  40 BT@ DROP
  3 + 4 / FOR  4 A4 3E8 BT-TILL 0= IF R> 2DROP 0 EXIT THEN
    DUP @ 100 BT!  4 + NEXT DROP -1 ;

\ --- power ---
VARIABLE BT-UP?                          \ with firmware, ready for commands
: BT-PINS  ( config -- ) 4 FOR DUP 2C R@ + PIN ! NEXT DROP DSB ;  \ 2D out, 2E in, 2F they, 30 we are ready
: BT-POWER ( -- ok? )
  1B7740 LDOA 1E REG-ON DROP             \ the crystal, shared with Wi-Fi, as is the next one
  2 C841 PMIC!  11 C840 PMIC!  80 C846 PMIC!  5 MS          \ pin 9 of the PMIC: the main supply
  16 D140 PMIC!  2 D141 PMIC!  2 D145 PMIC!  80 D146 PMIC!  \ pin 18: 32 kHz
  10 D240 PMIC!  2 D241 PMIC!  80 D246 PMIC!  32 MS         \ pin 19: off
  1C8 BT-PINS  0 BT-SPEED !  BT-PORT  11 D240 PMIC!  32 MS ;  \ on
: BT-OFF   ( -- ) \ the supply stays, Wi-Fi may need it
  0 BT-UP? !  10 D240 PMIC!  64 MS  BT-AWAKE IF A A8 BT! THEN  0 BT-PINS  GCC A44 + @ -2 AND A44 BT-GCC! ;

\ --- what it says: packets of type 4, "events": code, length, data ---
CREATE BT-EVENT 108 ALLOT
CREATE BT-OWN   108 ALLOT                \ the last of Qualcomm's own
VARIABLE BT-JUNK                         \ bytes that are no event
: EV@      ( i -- c ) BT-EVENT + C@ ;
: BT-HEAR  ( ms -- code | 0 ) \ the next one; 0: none came
  BEGIN DUP BT-BYTE DUP 4 = 0= WHILE
    DUP 0< IF 2DROP 0 EXIT THEN  FE = 0= IF 1 BT-JUNK +! THEN  REPEAT 2DROP
  2 0 BEGIN 2DUP > WHILE                 ( length so far )
    40 BT-BYTE DUP 0< IF 2DROP DROP 1 BT-JUNK +! 0 EXIT THEN
    OVER BT-EVENT + C!  1+  DUP 2 = IF NIP 1 EV@ 2 + SWAP THEN REPEAT 2DROP  0 EV@ ;

\ --- what a number says. Lists: number, text, comma; what comes first counts more ---
\ Numbers of the Bluetooth SIG: companies, and from FC00 on the services they have registered
: IS       ( n -- ) DUP C, 8 RSHIFT C,  HERE 0 C,  2C PARSE ROT 2DUP C! DROP S, ;
: WHAT-IS  ( n list -- a | 0 ) \ a counted text
  BEGIN DUP W@ WHILE 2DUP W@ = IF NIP 2 + EXIT THEN  2 + COUNT + REPEAT 2DROP 0 ;
CREATE MAKERS
   4C IS Apple,         6 IS Microsoft,   75 IS Samsung,      E0 IS Google,      18E IS Google,
   87 IS Garmin,       9E IS Bose,       12D IS Sony,         57 IS Harman,       CC IS Beats,
   C4 IS LG,           65 IS HP,         27D IS Huawei,      38F IS Xiaomi,      171 IS Amazon,
   67 IS GN,           89 IS GN,          55 IS Plantronics, 494 IS Sennheiser,  103 IS Bang & Olufsen,
  5A7 IS Sonos,       65A IS Marshall,   4AD IS Shure,       7C9 IS Skullcandy,  CC2 IS Anker,
   6B IS Polar,        D1 IS Polar,       9F IS Suunto,      304 IS Oura,        2B2 IS Oura,
  3FF IS Withings,    1DA IS Logitech,   553 IS Nintendo,    55D IS Valve,       60F IS Signify,
  1AB IS Meta,        58E IS Meta,       22B IS Tesla,       67C IS Tile,        8C3 IS Chipolo,
  CCB IS Nothing,     72F IS OnePlus,    837 IS vivo,        9C6 IS Honor,       A12 IS Dyson,
 FEED IS Tile,       FEEC IS Tile,      FD84 IS Tile,       FE33 IS Chipolo,    FE65 IS Chipolo,
 FD5A IS Samsung,    FE9F IS Google,    FE95 IS Xiaomi,     FE07 IS Sonos,      FEBE IS Bose,
 0 C, 0 C,
\ Appearances in steps of 40, with a few finer ones; 8000 + class of a classic device; services
CREATE THINGS
   83 IS laptop,       87 IS tablet,     3C1 IS keyboard,    3C2 IS mouse,       3C4 IS gamepad,
  841 IS speaker,     941 IS earbud,     942 IS headset,     943 IS headphones,   40 IS phone,
   80 IS computer,     C0 IS watch,      100 IS clock,       140 IS display,     180 IS remote control,
  1C0 IS glasses,     200 IS tag,        240 IS key ring,    280 IS media player, 300 IS thermometer,
  340 IS heart rate sensor,              380 IS blood pressure meter,            3C0 IS input device,
  440 IS step sensor, 480 IS bicycle sensor,                 540 IS sensor,      580 IS light,
  7C0 IS light,       840 IS audio device,                   880 IS audio source, 940 IS audio device,
  8C0 IS vehicle,     A40 IS hearing aid, C80 IS scales,
 FEED IS tag,        FEEC IS tag,       FD84 IS tag,        FE33 IS tag,        FE65 IS tag,
 FD5A IS tag,        FCB2 IS tag,       FEAA IS beacon,     FD6F IS contact tracing,
 180D IS heart rate sensor,             1816 IS bicycle sensor,                 1818 IS bicycle sensor,
 1814 IS step sensor,                   1826 IS fitness machine,                1809 IS thermometer,
 181D IS scales,     181A IS climate sensor,                1812 IS input device,
 1854 IS hearing aid,                   184E IS audio device,                   1850 IS audio device,
 1853 IS audio device,                  1844 IS audio device,
 8001 IS computer,   8002 IS phone,     8003 IS network device,                 8004 IS audio or video device,
 8005 IS input device,                  8006 IS printer or camera,              8007 IS wearable,
 8008 IS toy,        8009 IS health device,                 180F IS device with battery,
 0 C, 0 C,

\ --- devices nearby: a list without gaps ---
80 CONSTANT #BLE   VARIABLE BLES#        \ at most, and now
\ 0 address, 6 its kind, 8 strength, C when last heard, 10 maker, 14 what it is: counted texts, or 0
\ 18 is the name complete?, 19 name, counted and clean
CREATE BLES  #BLE 1+ 40 * ALLOT
: BLE      ( i -- a ) 40 * BLES + ;
: BLE-SAME? ( a1 a2 -- f ) 7 FOR OVER R@ 1- + C@ OVER R@ 1- + C@ = 0= IF R> 2DROP DROP 0 EXIT THEN NEXT 2DROP -1 ;
: BLE-OF   ( address+kind -- a | 0 ) \ its entry, perhaps a new one at the end
  0 BEGIN DUP BLES# @ < WHILE 2DUP BLE BLE-SAME? IF NIP BLE EXIT THEN  1+ REPEAT
  DUP #BLE = IF 2DROP 0 EXIT THEN  1 BLES# +!  BLE >R  R@ 40 ERASE  R@ 7 MOVE  R> ;
: BLE-DROP ( i -- ) -1 BLES# +!  BLES# @ OVER - SWAP BLE DUP 40 + SWAP ROT 40 * MOVE ;
VARIABLE BLE-OLD   7530 BLE-OLD !        \ not heard for so many ms: gone
: BLE-AGE  ( -- ) BLES# @ FOR R@ 1- BLE C + @ MS-SINCE BLE-OLD @ > IF R@ 1- BLE-DROP THEN NEXT ;
: BLE-UP   ( i -- ) \ changes places with the one before
  BLE >R  #BLE BLE R@ OVER 40 MOVE  R@ 40 - R@ 40 MOVE  R> 40 - 40 MOVE ;
: BLE-SORT ( -- ) \ the strongest first; equal ones stay as they are
  0 BEGIN DUP BLES# @ < WHILE
    DUP BEGIN DUP IF DUP BLE 8 + @ OVER 1- BLE 8 + @ > ELSE 0 THEN WHILE DUP BLE-UP 1- REPEAT DROP
  1+ REPEAT DROP ;
\ The strength goes up and down by 10 dB even if nothing moves. So we keep a mean: 8 * (dBm + 128), 0 not known
: HEARD    ( strength ble -- ) \ as it comes, a signed byte; 7F: not known
  TICKS OVER C + !  8 + >R  80 XOR DUP FF = IF DROP ELSE
    2* R@ @ ?DUP 0= IF DUP 4 * THEN DUP 2 RSHIFT - + R@ ! THEN R> DROP ;
: DBM      ( ble -- n | 7F ) 8 + @ ?DUP IF 3 RSHIFT 80 - ELSE 7F THEN ;

VARIABLE AD-END   VARIABLE AD-OF
: KNOWN    ( a | 0 field -- ) \ remember it, if it stands before what we have
  AD-OF @ + >R  ?DUP IF R@ @ ?DUP IF MIN THEN R@ ! THEN R> DROP ;
: MAKER    ( n -- ) MAKERS WHAT-IS 10 KNOWN ;
: THING    ( n -- ) THINGS WHAT-IS 14 KNOWN ;
: NAME+    ( c -- ) \ no control characters, no blanks in front; of UTF-8 one sign each, E2 is mostly a '
  DUP 7E > IF DUP C0 < IF DROP EXIT THEN  E2 = IF 27 ELSE 2E THEN THEN
  AD-OF @ 19 + >R  DUP R@ C@ IF 1F ELSE 20 THEN >  R@ C@ 1C < AND
  IF R@ C@ 1+ DUP R@ C!  R@ + C! ELSE DROP THEN  R> DROP ;
: AD-NAME  ( a n complete? -- ) \ a short form does not replace the whole one
  DUP AD-OF @ 18 + C@ < IF 2DROP DROP EXIT THEN  ROT ROT
  0 AD-OF @ 19 + C!  FOR COUNT NAME+ NEXT DROP  AD-OF @ 19 + C@ 0= 0= AND AD-OF @ 18 + C! ;
: AD-FIELD ( a n kind -- )
  DUP -2 AND 8 = IF 1 AND AD-NAME EXIT THEN
  DUP -2 AND 2 = IF DROP 1 RSHIFT FOR DUP W@ DUP MAKER THING  2 + NEXT DROP EXIT THEN     \ services
  OVER 2 < IF 2DROP DROP EXIT THEN
  DUP 16 = IF 2DROP W@ DUP MAKER THING EXIT THEN                            \ what a service says
  DUP 19 = IF 2DROP W@ DUP THING  -40 AND THING EXIT THEN                   \ appearance
  FF = 0= IF 2DROP EXIT THEN                                                \ a company's own
  3 > IF DUP @ 1502004C = IF DROP FEAA THING EXIT THEN THEN  W@ MAKER ;     \ iBeacons: anybody's
: AD-FIELDS ( a n ble -- ) \ each: length, kind, data. The first that is broken ends it
  AD-OF !  OVER + AD-END !
  BEGIN DUP AD-END @ < WHILE
    COUNT 2DUP + AD-END @ > OVER 0= OR IF 2DROP EXIT THEN
    2DUP + >R  1- SWAP COUNT ROT SWAP AD-FIELD  R> REPEAT DROP ;
CREATE BLE-WHO 8 ALLOT
: ADVERT   ( -- ) \ event 3E, 2: count, then kind, kind of address, address, length, data, strength
  2 EV@ 2 = 0= IF EXIT THEN                                \ the answer to a scan request looks the same
  3 EV@ BT-EVENT 4 + BEGIN OVER WHILE    ( reports a )
    BT-EVENT 1 EV@ 2 + + OVER -  DUP A < IF 2DROP DROP EXIT THEN
    OVER 8 + C@ A + < IF 2DROP EXIT THEN
    DUP 2 + BLE-WHO 6 MOVE  DUP 1+ C@ BLE-WHO 6 + C!
    BLE-WHO BLE-OF ?DUP IF >R  DUP 8 + COUNT 2DUP R@ AD-FIELDS  + C@ R> HEARD THEN
    DUP 8 + C@ + A +  SWAP 1- SWAP REPEAT 2DROP ;
: FOUND    ( -- ) \ 22, 2F, of classic ones: count, then address, 2 bytes, class, clock, strength; 2F: fields
  2 EV@ 1 EV@ E / MIN BT-EVENT 3 + SWAP FOR                ( a )
    DUP BLE-WHO 6 MOVE  0 BLE-WHO 6 + C!
    BLE-WHO BLE-OF ?DUP IF >R
      DUP E + 0 EV@ 2F = IF BT-EVENT 1 EV@ 2 + + OVER - ELSE 0 THEN R@ AD-FIELDS
      DUP 9 + C@ 1F AND 8000 OR THING  DUP D + C@ R> HEARD THEN
  E + NEXT DROP ;

\ --- commands: 1, number, length, data ---
CREATE BT-OUT 110 ALLOT   VARIABLE BT-TO
: B,       ( c -- ) BT-TO @ C! 1 BT-TO +! ;
: BS,      ( a n -- ) DUP >R BT-TO @ SWAP MOVE R> BT-TO +! ;
VARIABLE BT-ASKED                        \ the command's number
: BT[      ( command -- ) BT-OUT BT-TO !  1 B,  DUP BT-ASKED !  DUP B, 8 RSHIFT B,  0 B, ;
: ]BT      ( -- ok? ) BT-TO @ BT-OUT - DUP 4 - BT-OUT 3 + C!  BT-OUT SWAP BT-SEND ;
VARIABLE BT-STATUS                       \ 0 good; else the chip's reason; -1 no answer
: BT-NEWS ( kind -- bits ) \ 2: the command is done. 1: an event of Qualcomm's own came
  DUP FF = IF DROP BT-EVENT BT-OWN 108 MOVE 1 EXIT THEN
  DUP 3E = IF DROP ADVERT 0 EXIT THEN
  DUP 22 = OVER 2F = OR IF DROP FOUND 0 EXIT THEN
  DUP E = IF DROP 3 EV@ 4 EV@ 8 LSHIFT OR  BT-ASKED @ OVER 0= IF FC00 < 0= ELSE = DUP THEN
    SWAP DROP IF 5 EV@ BT-STATUS ! 2 ELSE 0 THEN EXIT THEN
  F = IF 2 EV@ DUP BT-STATUS ! 0= IF 0 ELSE 2 THEN ELSE 0 THEN ;
: BT-AWAIT    ( bits -- ok? ) \ until all these came
  -1 BT-STATUS !  BEGIN DUP WHILE
    7D0 BT-HEAR DUP 0= IF 2DROP 0 EXIT THEN  BT-NEWS -1 XOR AND REPEAT DROP -1 ;
: ]HCI     ( -- ok? ) ]BT DUP IF DROP 2 BT-AWAIT BT-STATUS @ 0= AND THEN ;
: BT-FLUSH ( -- ) BEGIN 5 BT-HEAR WHILE REPEAT ;

\ --- starting it ---
: OWN@     ( i -- n ) BT-OWN + DUP C@ SWAP 1+ C@ 8 LSHIFT OR ;
VARIABLE BT-ROM   VARIABLE BT-SOC        \ 302 and 44: revision 3.2
: BT-VERSION ( -- ok? )
  FC00 BT[ 19 B, ]BT 0= IF 0 EXIT THEN  3 BT-AWAIT 0= IF 0 EXIT THEN
  3 BT-OWN + C@ DUP 19 = SWAP 2 = OR 0= IF 0 EXIT THEN  A OWN@ BT-ROM !  C OWN@ BT-SOC ! -1 ;
: BT-FASTER ( -- ok? ) \ it changes at once, and answers at the new speed
  BT-FAST @ DUP BT-SPEED @ = IF DROP -1 EXIT THEN
  0 BT-READY  FC48 BT[ DUP 14 * BT-SPEEDS + @ B, ]BT 0= IF DROP 0 EXIT THEN
  8 A4 3E8 BT-TILL 0= IF DROP 0 EXIT THEN  1 MS
  BT-SPEED ! BT-PORT 0= IF 0 EXIT THEN
  3 BT-AWAIT DUP IF DROP 2 BT-OWN + W@ 192 = THEN ;

\ Firmware goes over in pieces of F3 bytes, as it is. Newer patches want no answers but one at the end
2B40000 CONSTANT BT-FILE                 \ 80000 bytes, in the house of phone/sys/reside.fth, where no game comes
VARIABLE BT-LEFT                         \ bytes to go
VARIABLE BT-KIND                         \ 0 settings, 1 a patch, 2 a newer one
: BT-PIECE ( a n -- ok? ) FC00 BT[ 1E B, DUP B, BS, ]BT ;
: BT-DUE   ( -- bits ) \ what comes after a piece
  BT-KIND @ 0= IF 3 EXIT THEN  BT-LEFT @ 0= IF 1 ELSE BT-KIND @ 2 = IF 0 ELSE 3 THEN THEN ;
: BT-LIKED? ( -- f ) 3 BT-OWN + C@ 4 =  4 BT-OWN + C@ 0= AND ;
: BT-LOAD  ( n patch? -- ok? ) \ of BT-FILE
  IF BT-FILE E + C@ 3 = 1 AND 1+ ELSE 0 THEN BT-KIND !  BT-LEFT !  BT-FILE
  BEGIN BT-LEFT @ WHILE
    BT-LEFT @ F3 MIN DUP NEGATE BT-LEFT +!  2DUP + >R BT-PIECE R> SWAP 0= IF DROP 0 EXIT THEN
    BT-DUE ?DUP IF BT-AWAIT DUP IF DROP BT-LIKED? THEN 0= IF DROP 0 EXIT THEN THEN
  REPEAT DROP -1 ;
\ Settings: 4 bytes, then each a number (2), a length (2), 8 we skip, data
: SETTING  ( number n -- a | 0 )
  BT-FILE + SWAP >R  BT-FILE 4 + BEGIN 2DUP C + > WHILE     ( end a )
    DUP W@ R@ = IF NIP C + R> DROP EXIT THEN  DUP 2 + W@ + C + REPEAT 2DROP R> DROP 0 ;
: MASKED   ( mask a -- ) DUP IF DUP C@ ROT AND SWAP C! ELSE 2DROP THEN ;
: AWAKE!   ( n -- ) \ in our copy: the speed we use, and no sleep, which would need a protocol of its own
  >R  7F 11 R@ SETTING MASKED  FE 1B R@ SETTING MASKED
  11 R> SETTING ?DUP IF 0 BT-RATE SWAP 2 + C! THEN ;
: BT-FIRMWARE ( -- ok? )
  S" vendor/firmware/btfw32.tlv" BT-FILE 80000 LOAD-FILE
  DUP 10 < IF DROP 0 EXIT THEN  BT-FILE C@ 1 = 0= IF DROP 0 EXIT THEN
  -1 BT-LOAD 0= IF 0 EXIT THEN
  S" vendor/firmware/btnv32.bin" BT-FILE 80000 LOAD-FILE
  DUP 10 < IF DROP 0 EXIT THEN  BT-FILE C@ 2 = 0= IF DROP 0 EXIT THEN
  DUP AWAKE!  0 BT-LOAD ;
: BT-RESET ( -- ok? ) C03 BT[ ]HCI ;

VARIABLE BT-STEP                         \ how far it came, for the case that it fails
: BT-HELLO ( -- ok? ) \ power and version only
  0 BT-UP? !  1 BT-STEP !  BT-POWER 0= IF 0 EXIT THEN
  2 BT-STEP !  BT-FLUSH  BT-VERSION ;
: BT-START ( -- ok? ) \ then firmware
  3 BT-STEP !  BT-ROM @ 302 = 0= IF 0 EXIT THEN
  4 BT-STEP !  BT-FASTER 0= IF 0 EXIT THEN
  5 BT-STEP !  BT-FIRMWARE 0= IF 0 EXIT THEN
  6 BT-STEP !  BT-RESET 0= IF 0 EXIT THEN  7 BT-STEP !  1 BT-UP? ! -1 ;
: BT-UP    ( -- ok? ) BT-UP? @ IF -1 EXIT THEN  BT-HELLO DUP IF DROP BT-START THEN ;
VARIABLE HCI-VERSION                     \ 6: Bluetooth 4.0, 7: 4.1, 8: 4.2
: BT-VERSION? ( -- ok? ) 1001 BT[ ]HCI 6 EV@ HCI-VERSION ! ;

\ --- listening and asking ---
: BLE-LISTEN ( on? -- ok? ) 200C BT[ B, 0 B, ]HCI ;
: BLE-MASK ( -- ok? ) \ a new random address for what we send, of the kind that nobody can resolve: 00 on top
  2018 BT[ ]HCI 0= IF 0 EXIT THEN  B EV@ 3F AND BT-EVENT B + C!
  2005 BT[ BT-EVENT 6 + 6 BS, ]HCI ;
: BLE-ON   ( -- ok? ) \ half of the time, so that Wi-Fi has the antenna, too
  0 BLES# !  0 BLE-LISTEN DROP           \ while it scans it takes no address
  C01 BT[ 7 FOR FF B, NEXT 3F B, ]HCI    \ events, with those of low energy
  2001 BT[ 1F B, 7 FOR 0 B, NEXT ]HCI AND
  C45 BT[ 2 B, ]HCI DROP                 \ classic ones: with strength and name
  BLE-MASK AND IF
    200B BT[ 1 B,  60 B, 0 B,  30 B, 0 B,  1 B, 0 B, ]HCI  \ ask, 1E of 3C ms, from the random address
    DUP IF DROP 1 BLE-LISTEN THEN ELSE 0 THEN ;
: SEEK     ( -- ) \ 5 s of inquiry: classic ones that want to be found answer, and say their names
  401 BT[ 33 B, 8B B, 9E B, 4 B, 0 B, ]BT DROP ;
: BLE-OFF  ( -- ) 402 BT[ ]HCI DROP  0 BLE-LISTEN DROP ;
: BLE-DO   ( ms -- ) BT-HEAR ?DUP IF BT-NEWS DROP THEN ;    \ one event, if one comes by then
: BLE-FOR  ( ms -- ) TICKS BEGIN 14 BLE-DO 2DUP MS-SINCE > 0= UNTIL 2DROP ;
: BLE-SCAN ( ms -- devices | -1 )
  BLE-ON 0= IF DROP -1 EXIT THEN  ['] BLE-FOR CATCH BLE-OFF THROW  BLE-SORT BLES# @ ;
: .DBM     ( n -- ) DUP 7F = IF DROP ."    ? " EXIT THEN
  DUP 0< IF ."  -" NEGATE ELSE ."   " THEN BASE @ DECIMAL SWAP 2 U.R SPACE BASE ! ;
: .STRENGTHS ( -- ) BLES# @ FOR BLES# @ R@ - BLE DBM .DBM NEXT CR ;
: .BAR     ( strength -- ) DUP 7F = IF DROP -64 THEN  64 + 0 MAX 4 / 10 MIN DUP FOR DB EMIT NEXT 10 SWAP - SPACES ;
: .REST    ( -- ) 50 POS @ 50 MOD - SPACES ;                \ of the line
: .KIND    ( ble -- ) \ only what it says itself: "Garmin watch", "Apple device", "tag"
  DUP 10 + @ ?DUP IF COUNT TYPE SPACE THEN
  DUP 14 + @ ?DUP IF COUNT TYPE ELSE DUP 10 + @ IF ." device" THEN THEN DROP ;
: .BLE     ( ble -- ) \ strength, bar, name, kind
  ATTR @ >R  DUP DBM DUP .DBM .BAR SPACE
  DUP 19 + COUNT ?DUP IF F ATTR ! TYPE 2 SPACES ELSE DROP THEN  7 ATTR ! .KIND  .REST R> ATTR ! ;
: BT-TALKS ( -- a ) \ what else sends output over USB, see remote.fth
  S" TALKING" FIND ?DUP 0= IF S" ECHO" FIND THEN 4 + @ EXECUTE ;
BT-TALKS CONSTANT BT-TALK
: .DEVICES ( -- ) \ muted over USB: names are other people's
  ECHO @ BT-TALK @  0 ECHO ! 0 BT-TALK !  BLES# @ FOR BLES# @ R@ - BLE .BLE NEXT  BT-TALK ! ECHO ! ;
