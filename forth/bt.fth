\ bt.fth: the Bluetooth half of the QCA6174, Nexus 5X. Needs rpm.fth, and files.fth for the firmware.
\     BT-UP .          power, speed, firmware of the phone's Android, reset: -1 if all went well
\     4 SECS BLE-SCAN  listens for low energy devices; it only listens, nothing is sent
\     .STRENGTHS       how strong each is; .DEVICES shows names, too, on the phone's screen only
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

\ --- devices nearby ---
28 CONSTANT #BLE                         \ at most
\ 0 address, 6 its kind, 7 used, 8 strength, C how often heard, 10 length of the name, 14 name
CREATE BLES  #BLE 28 * ALLOT
: BLE      ( i -- a ) 28 * BLES + ;
: BLE-SAME? ( a1 a2 -- f ) 7 FOR OVER R@ 1- + C@ OVER R@ 1- + C@ = 0= IF R> 2DROP DROP 0 EXIT THEN NEXT 2DROP -1 ;
: BLE-OF   ( kind+address -- a | 0 ) \ its entry, perhaps a new one
  0 BEGIN DUP #BLE < WHILE
    DUP BLE 7 + C@ 0= IF BLE >R  R@ 28 ERASE  R@ 7 MOVE  1 R@ 7 + C!  R> EXIT THEN
    2DUP BLE BLE-SAME? IF NIP BLE EXIT THEN  1+ REPEAT 2DROP 0 ;
: BLES#    ( -- n ) 0 #BLE FOR R@ 1- BLE 7 + C@ + NEXT ;
VARIABLE AD-END   VARIABLE AD-OF
: BLE-NAME ( a n ble -- ) \ a, n: fields of length, kind, data; kinds 8 and 9 are a name
  AD-OF !  OVER + AD-END !
  BEGIN DUP AD-END @ < WHILE
    COUNT 2DUP + AD-END @ > OVER 0= OR IF 2DROP EXIT THEN
    OVER C@ -2 AND 8 = IF 2DUP 1- 14 MIN DUP AD-OF @ 10 + !  SWAP 1+ SWAP AD-OF @ 14 + SWAP MOVE THEN
  + REPEAT DROP ;
CREATE BLE-WHO 8 ALLOT
: ADVERT   ( -- ) \ event 3E, 2: count, then kind, kind of address, address, length, data, strength
  2 EV@ 2 = 0= IF EXIT THEN
  3 EV@ BT-EVENT 4 + BEGIN OVER WHILE    ( reports a )
    BT-EVENT 1 EV@ 2 + + OVER -  DUP A < IF 2DROP DROP EXIT THEN
    OVER 8 + C@ A + < IF 2DROP EXIT THEN
    DUP 2 + BLE-WHO 6 MOVE  DUP 1+ C@ BLE-WHO 6 + C!
    BLE-WHO BLE-OF ?DUP IF >R
      1 R@ C + +!  DUP 8 + COUNT 2DUP R@ BLE-NAME  + C@ DUP 7F > IF 100 - THEN R> 8 + ! THEN
    DUP 8 + C@ + A +  SWAP 1- SWAP REPEAT 2DROP ;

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

\ --- listening ---
: BLE-LISTEN ( on? -- ok? ) 200C BT[ B, 0 B, ]HCI ;
: BLE-ON   ( -- ok? ) \ half of the time, so that Wi-Fi has the antenna, too
  BLES #BLE 28 * ERASE
  C01 BT[ 7 FOR FF B, NEXT 3F B, ]HCI    \ events, with those of low energy
  2001 BT[ 1F B, 7 FOR 0 B, NEXT ]HCI AND
  200B BT[ 0 B,  60 B, 0 B,  30 B, 0 B,  0 B, 0 B, ]HCI AND  \ passive, 1E of 3C ms
  DUP IF DROP 1 BLE-LISTEN THEN ;
: BLE-DO   ( ms -- ) BT-HEAR ?DUP IF BT-NEWS DROP THEN ;    \ one event, if one comes by then
: BLE-SCAN ( ms -- devices | -1 )
  BLE-ON 0= IF DROP -1 EXIT THEN
  TICKS >R BEGIN 14 BLE-DO DUP R@ MS-SINCE > 0= UNTIL R> 2DROP  0 BLE-LISTEN DROP  BLES# ;
: .DBM     ( n -- ) DUP 7F = IF DROP ."    ? " EXIT THEN
  DUP 0< IF ."  -" NEGATE ELSE ."   " THEN BASE @ DECIMAL SWAP 2 U.R SPACE BASE ! ;
: .STRENGTHS ( -- ) #BLE FOR #BLE R@ - BLE DUP 7 + C@ IF 8 + @ .DBM ELSE DROP THEN NEXT CR ;
: .BAR     ( strength -- ) DUP 7F = IF DROP -64 THEN  64 + 0 MAX 4 / 14 MIN DUP FOR DB EMIT NEXT 14 SWAP - SPACES ;
: .CLEAN   ( a n -- ) FOR COUNT DUP 20 7F WITHIN 0= IF DROP 2E THEN EMIT NEXT DROP ;
: .BLE     ( ble -- ) \ strength, bar, name
  DUP 8 + @ DUP .DBM .BAR SPACE  DUP 14 + SWAP 10 + @ DUP >R .CLEAN 14 R> - SPACES CR ;
: BT-TALKS ( -- a ) \ what else sends output over USB, see remote.fth
  S" TALKING" FIND ?DUP 0= IF S" ECHO" FIND THEN 4 + @ EXECUTE ;
BT-TALKS CONSTANT BT-TALK
: .DEVICES ( -- ) \ muted over USB: names are other people's
  ECHO @ BT-TALK @  0 ECHO ! 0 BT-TALK !  #BLE FOR #BLE R@ - BLE DUP 7 + C@ IF .BLE ELSE DROP THEN NEXT  BT-TALK ! ECHO ! ;
