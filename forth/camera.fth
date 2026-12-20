\ camera.fth: the front camera of a Nexus 5X, an OV5693, here with 1280 x 960 pixels 29 times
\ a second. Needs rpm.fth and gpu.fth; load it after NATIVE-ON. What to type:
\     CAMERA      live on the screen. A tap on the left or the right half, or - and +: darker, brighter; volume,
\                 or < and >: less, more color; a tap below, or any other key: the end. It says both in percent:
\                 EYE-BRIGHT and EYE-COLOR, which can be set before, too
\     EYE-ID?     the sensor's number: 5690
\     RAMP?       a pattern made inside the phone's processor: does the way to memory work?
\     BARS?       color bars made by the sensor: does its cable work?
\     GLANCE      how bright it is, as numbers
\ Each switches all off again, also after an error. Nothing is ever stored or sent.
\ The way: sensor, two pairs of wires, CSIPHY 2, CSID 2, ISPIF, VFE 0, memory. The VFE could
\ make the picture, too, but here it only writes the bytes as they come. The CPU makes colors
\ of them and the GPU enlarges them. Facts from the stock kernel (camera_v2, clock-mmss-8992.c,
\ the device tree) and from Linux's ov5693.c and camss.
HEX

FDA00000 PHYS CONSTANT CAM         \ offsets: 8800 CSID, A000 ISPIF, B400 PHY, C000 CCI, 10000 VFE, 44000 SMMU
: CAM@      ( offset -- n ) CAM + @ ;
: CAM!      ( n offset -- ) CAM + ! DSB ;
-140000 CONSTANT CAM-CC            \ the clocks of the multimedia part
14000000 CONSTANT EYE-RAM          \ physical, 4 MB: a picture, at 200000 another, at 3FC000 a page table
640 CONSTANT EYE-LINE              \ bytes of a line: 4 pixels are 4 bytes and one with their lowest bits
3C0 CONSTANT EYE-LINES
EYE-LINE EYE-LINES * CONSTANT EYE#

: LIST[     ( -- a ) HERE 0 , ;                 \ then: value register , ,
: ]LIST     ( a -- ) HERE OVER - 4 - 3 RSHIFT SWAP ! ;
VARIABLE EACH                                   \ what to do with each pair
: EACH-PAIR ( list xt -- ) EACH !  DUP @ SWAP 4 + SWAP FOR DUP 4 + @ OVER @ EACH @ EXECUTE 8 + NEXT DROP ;
: SET-LIST  ( list -- ) ['] CAM! EACH-PAIR ;
: ?EYE      ( ok? a u -- ) ROT IF 2DROP ELSE ERROR THEN ;
VARIABLE BITS-OF   VARIABLE BITS-AT
: BITS-ON?  ( -- f ) BITS-AT @ CAM@ BITS-OF @ AND ;
: BITS-OFF? ( -- f ) BITS-ON? 0= ;
: COMES     ( bits offset -- f ) BITS-AT ! BITS-OF !  ['] BITS-ON? RPM-WAIT ;  \ 1/2 second at most
: GOES      ( bits offset -- f ) BITS-AT ! BITS-OF !  ['] BITS-OFF? RPM-WAIT ;

\ --- power and clocks, at rates of the stock kernel ---
CREATE EYE-RATES LIST[             \ source (0 crystal, 1 800 MHz) * 100 + 2 * divider - 1
  1 3300 , ,  1 33C0 , ,                                    \ CCI and the sensor: 19.2 MHz
  105 3090 , ,  105 3100 , ,  105 3160 , ,  105 31C0 , ,    \ CSID 0 to 3: 267 MHz
  107 3060 , ,  104 3600 , ,  104 3620 , ,  ]LIST           \ the PHY's timer: 200, both VFEs: 320 MHz
\ Buses, CCI, sensor, ISPIF; five for each CSID, as a reset of the ISPIF needs all; the PHY's
\ timer
CREATE EYE-GATES
  3484 , 348C , 3494 , 3348 , 3344 , 33E4 , 3224 ,  30B4 , 30BC , 30C4 , 30D4 , 30E4 ,
  3124 , 3128 , 3134 , 3144 , 3154 ,  3184 , 3188 , 3194 , 31A4 , 31B4 ,
  31E4 , 31E8 , 31F4 , 3204 , 3214 ,  3084 ,
HERE EYE-GATES - 4 / CONSTANT #EYE-GATES
CREATE VFE-GATES 36A8 , 36AC , 36B8 , 36BC ,  3704 , 3714 ,   \ the last two are VFE to CSI
: EYE-RATE  ( setting register -- )
  CAM-CC + >R  R@ 4 + CAM@ FFFFC8E0 AND OR R@ 4 + CAM!  R@ CAM@ 1 OR R@ CAM!
  1 R> GOES S" a clock's rate" ?EYE ;
: GATE-ON   ( bits register -- ) CAM-CC + >R  R@ CAM@ OR R@ CAM!  80000000 R> GOES S" a clock" ?EYE ;
: GATES-ON  ( bits a n -- ) FOR 2DUP @ GATE-ON 4 + NEXT 2DROP ;
: GATES-OFF ( a n -- ) FOR DUP @ CAM-CC + DUP CAM@ -2 AND SWAP CAM! 4 + NEXT DROP ;
: POWER-ON  ( register -- ) 4000 - GPU-SWITCH S" the camera's power" ?EYE ;
: POWER-OFF ( register -- ) CAM-CC + DUP CAM@ 1 OR SWAP CAM! ;
VARIABLE EYE-LIT                   \ what may be on: 1 clocks, 2 VFE, 4 sensor, 8 the way, 10 the sensor sends
: EYE-LIT+  ( n -- ) EYE-LIT @ OR EYE-LIT ! ;
: EYE-LIT?  ( n -- f ) EYE-LIT @ AND ;
: CSI-ON    ( -- )                 \ corner 6 for the digital rail S1, as adsp.fth; it stays
  SMPA 1 RPM[ 1 SWEN' RPM, 6 [ 4CHARS corn ] LITERAL RPM, ]RPM S" the voltage" ?EYE
  CAM-CC 100 + CAM@ 1 OR CAM-CC 100 + CAM!  80000000 CAM-CC COMES S" the 800 MHz clock" ?EYE
  1 EYE-LIT+  34A0 POWER-ON  EYE-RATES ['] EYE-RATE EACH-PAIR  1 EYE-GATES #EYE-GATES GATES-ON ;
: VFE-ON    ( -- )                 \ 6000: its memories, too
  2 EYE-LIT+  36A4 POWER-ON  6001 VFE-GATES 4 GATES-ON  1 VFE-GATES 10 + 2 GATES-ON ;

\ --- CCI, the cameras' I2C ---
\ It takes commands in queues. Ours is the second bus, at 100 kHz: queue 0 at 500 writes, 1 at
\ 600 reads. The sensor is number 36; a memory at 50 is none of our business.
: CCI!      ( n register -- ) C000 + CAM! ;
CREATE CCI-TIMES LIST[
  680058 C200 , ,  690077 C204 , ,  D0054 C208 , ,  74 C20C , ,  63 C210 , ,  7FFF7FF7 CC04 , ,  ]LIST
60EE6000 CONSTANT CCI-FAILS
VARIABLE CCI-SAID
: CCI-CLEAR ( -- ) CC0C CAM@ DUP CCI-SAID ! C08 CCI!  1 C00 CCI!  0 C00 CCI! ;
: CCI-RESET ( -- )
  7FFF7FF7 C04 CCI!  F73F3F7 4 CCI!  1000000 CC0C COMES S" the camera's bus" ?EYE
  CCI-CLEAR  CCI-TIMES SET-LIST ;
VARIABLE CCI-Q   500 CCI-Q !
: CCI,      ( command -- ) CCI-Q @ 10 + CCI! ;
\ A read says it is done before its queue is empty. Who then adds the next one gets an error (200000) at the
\ next write, so wait
: CCI[      ( queue -- )
  -1 CCI-Q @ C004 + GOES S" the camera's queue" ?EYE  100 * 500 + CCI-Q !  361 CCI,  6 CCI, ;   \ who; nobody else in between
: ]CCI      ( answer start -- )    \ the bit that says it is done; the bit that starts it
  7 CCI,  CCI-Q @ 500 = IF 108 CCI, THEN
  CCI-Q @ C004 + CAM@ CCI-Q @ CCI!  8 CCI!
  CCI-FAILS OR CC0C COMES  CCI-CLEAR  CCI-SAID @ CCI-FAILS AND 0= AND
  DUP 0= IF CCI-SAID @ CCI-RESET CCI-SAID ! THEN S" The sensor does not answer" ?EYE ;
: >CCI      ( register command -- n ) OVER FF AND 10 LSHIFT OR SWAP FF00 AND OR ;
: EYE@      ( register -- c )
  1 CCI[  2B >CCI CCI,  1A CCI,  1000 8 ]CCI
  C21C CAM@ 1 = S" The sensor's answer" ?EYE  C218 CAM@ 8 RSHIFT FF AND ;
: EYE!      ( c register -- ) 0 CCI[  39 >CCI SWAP 18 LSHIFT OR CCI,  10000 4 ]CCI ;

\ --- the sensor ---
\ Its three supplies are its own. The PHY's, L2, is the display's, too: on, and not ours. Pins:
\ F its clock, 13 and 14 the bus, 68 its reset.
: EYE-PIN   ( config pin -- ) PIN ! DSB ;
: EYE-LIVES ( 0 | 2 -- ) 68 PIN 4 + ! DSB  200 68 EYE-PIN ;
: EYE-LOADS ( mA -- ok? ) DUP LDOA 1D REG-LOAD  OVER LDOA A REG-LOAD AND  SWAP LDOA E REG-LOAD AND ;
: EYE-WAKE  ( -- )
  0 EYE-LIVES  4 EYE-LIT+  4 13 EYE-PIN  4 14 EYE-PIN  4 F EYE-PIN
  2AB980 LDOA 1D REG-ON  1B7740 LDOA A REG-ON AND  124F80 LDOA E REG-ON AND
  64 EYE-LOADS AND S" the sensor's supplies" ?EYE  5 MS  2 EYE-LIVES  14 MS  CCI-RESET ;
: EYE-SLEEP ( -- )
  0 EYE-LIVES  1 F EYE-PIN  0 13 EYE-PIN  0 14 EYE-PIN
  0 EYE-LOADS DROP  LDOA E REG-OFF DROP  LDOA A REG-OFF DROP  LDOA 1D REG-OFF DROP ;
: EYE-ID    ( -- n ) 300A EYE@ 8 LSHIFT 300B EYE@ OR ;
\ Register * 100 + value, to a 0. Linux writes 1 to 103, a reset, before; pin 68 does that here.
\ First what its maker gave to Linux, but for 30B3 and 4837, the speed of its wires and the time of a byte. They
\ were 83 and A, 838 Mbit/s a wire: for minutes at a time, while it warms up, some packets then came spoilt.
\ At 60 and E, 614 Mbit/s, none did, at the very same time
CREATE EYE-SETUP
  3016F0 , 3017F0 , 3018F0 , 302201 , 302844 , 309802 , 309919 , 309A02 , 309B01 ,
  309C00 , 30A0D2 , 30A201 , 30B200 , 30B360 , 30B403 , 30B504 , 30B601 , 308001 ,
  310421 , 310600 , 340601 , 350307 , 350B40 , 36010A , 360238 , 361280 , 362054 ,
  3621C7 , 36220F , 362510 , 363055 , 3631F4 , 363200 , 363334 , 363402 , 364D0D ,
  364FDD , 366004 , 366210 , 3663F1 , 366500 , 366620 , 366700 , 366A80 , 3680E0 ,
  368100 , 370042 , 370114 , 3702A0 , 3703D8 , 370478 , 370502 , 370A00 , 370B20 ,
  370C0C , 370D11 , 370E00 , 370F40 , 371000 , 371A1C , 371B05 , 371C01 , 371EA1 ,
  371F0C , 372100 , 372410 , 372600 , 372A01 , 373010 , 373822 , 3739E5 , 373A50 ,
  373B02 , 373C41 , 373F02 , 374042 , 374102 , 374218 , 374301 , 374402 , 374710 ,
  374C04 , 3751F0 , 375200 , 375300 , 3754C0 , 375500 , 37561A , 375800 , 37590F ,
  376B44 , 375C04 , 377410 , 377600 , 377F08 , 378022 , 37810C , 37842C , 37851E ,
  378FF5 , 3791B0 , 379500 , 379664 , 379711 , 379830 , 379941 , 379A07 , 379BB0 ,
  379C0C , 3A0406 , 3A0514 , 3E0720 , 400008 , 400104 , 400408 , 400620 , 400824 ,
  400910 , 405800 , 4101B2 , 430731 , 451105 , 451201 , 481F30 , 48262C , 4D02FD ,
  4D03F5 , 4D040C , 4D05CC , 48370E , 500320 , 501300 , 584201 , 58432B , 584401 ,
  584592 , 584601 , 58478F , 584801 , 58490C , 5E100C , 382000 , 38211E , 504114 ,

\ then ours: of the middle 2560 x 1920 each two by two make one. 2688 ticks of 160 MHz a line and
\ 2078 lines are 28.7 a second, as measured
  380000 , 380120 , 380200 , 380312 , 38040A , 380520 , 380607 , 380792 , 380805 ,
  380900 , 380A03 , 380BC0 , 380C0A , 380D80 , 380E08 , 380F1E , 381000 , 381100 ,
  381200 , 381300 , 381431 , 381531 , 382001 , 382101 , 0 ,
\ Light, for both cameras: lines that a pixel collects it, times the sensor's gain, times ours. First longer, up
\ to a whole picture; then louder, 4 times; then longer pictures, up to three; then as loud as it goes
VARIABLE LASTING   VARIABLE EYE-LOUD   VARIABLE DIGITAL    \ 1, 10 and 100 is 1
: MOST      ( lines loudest -- light ) * C * ;
: SHARE     ( light lines loudest -- )
  >R  OVER 40 / OVER MAX  SWAP 3 * MIN  OVER 4 RSHIFT MIN LASTING !
  DUP LASTING @ / 10 MAX R> MIN EYE-LOUD !
  10 *  LASTING @ EYE-LOUD @ * 4 RSHIFT /  100 MAX 400 MIN DIGITAL ! ;
VARIABLE EYE-LIGHT   4000 EYE-LIGHT !  \ 10 is one line
VARIABLE EYE-LONG                  \ lines of a picture now
: EYE-LONG! ( n -- ) DUP EYE-LONG !  DUP FF AND 380F EYE!  8 RSHIFT 380E EYE! ;
: EXPOSE    ( -- )                 \ a picture is always longer than its light
  EYE-LIGHT @ 816 F8 SHARE  LASTING @ DUP 816 > IF 8 + FF OR ELSE DROP 81E THEN
  DUP EYE-LONG @ > IF DUP EYE-LONG! THEN  EYE-LOUD @ 350B EYE!  0 350A EYE!
  LASTING @ DUP 4 LSHIFT FF AND 3502 EYE!  DUP 4 RSHIFT FF AND 3501 EYE!  C RSHIFT 3500 EYE!
  DUP EYE-LONG @ < IF DUP EYE-LONG! THEN DROP ;
: EYE-START ( pattern -- )         \ 0 the world, 80 bars
  EYE-ID 5690 = S" This is no OV5693" ?EYE
  EYE-SETUP BEGIN DUP @ WHILE DUP @ DUP FF AND SWAP 8 RSHIFT EYE! 4 + REPEAT DROP
  5E00 EYE!  81E EYE-LONG !  EXPOSE  10 EYE-LIT+  1 100 EYE! ;

\ --- the way to memory ---
\ The VFE reaches memory through a unit (SMMU) that forgets all without power, and then lets all pass.
\ The secure firmware sets up the GPU's, but does not know this one (number 13) here. So we do it, as the
\ stock kernel does for the units that the firmware leaves to it: streams 0 and 1 go to context 0, any
\ other is an error. The context has one table of 1 MB entries, for our 4 MB and nothing else.
CREATE EYE-SMMU LIST[
  0 44068 , ,  0 44070 , ,  80000000 44800 , ,  80000001 44804 , ,  0 44808 , ,  0 4480C , ,
  0 44C00 , ,  0 44C04 , ,  101A203 45000 , ,
  3 46000 , ,  FFFFF 4604C , ,  1555 46060 , ,  0 46514 , ,  4 46540 , ,  4 4656C , ,  2400 460AC , ,
  8040 4615C , ,  2400 4620C , ,  8012 462BC , ,  0 46314 , ,  0 46394 , ,  12 46414 , ,  5A 46494 , ,
  0 46008 , ,  0 4600C , ,  0 46010 , ,  0 46014 , ,
  0 4C000 , ,  0 4C004 , ,  0 4C060 , ,  0 4C05C , ,  0 4C03C , ,  2 4C038 , ,  0 4C030 , ,
  0 4C028 , ,  0 4C034 , ,  70000000 4C004 , ,  EYE-RAM 3FC000 + 4C020 , ,  0 4C610 , ,  0 4C7F0 , ,  ]LIST
\ ldr w1,[x23],#4; add x1,x20,x1; 1: dc civac,x1; add x1,x1,#64; subs w22,w22,#64; b.hi 1b;
\ dsb sy; ldr w22,[x23],#4   ( a u -- ) the CPU forgets what it knows of it
CODE FORGET-ALL B84046E1 8B010281 D50B7E21 91010021 710102D6 54FFFFA8 D5033F9F B84046F6 ;
: EYE-VIEW  ( -- )
  705 EYE-RAM 2 BLOCKS DSB 1 MS    \ cached, or the CPU would read too slowly
  EYE-RAM 3FC000 + PHYS  DUP 4000 ERASE
  EYE-RAM 14 RSHIFT 4 FOR 2DUP R@ 1- + DUP 14 LSHIFT 30C02 OR ROT ROT 4 * + ! NEXT DROP
  4000 FORGET-ALL
  EYE-SMMU SET-LIST  1 44074 GOES  44800 CAM@ 80000000 = AND  45000 CAM@ 101A203 = AND
  1 4C7F4 GOES AND S" the camera's SMMU" ?EYE
  1043 4C000 CAM!  200512 44000 CAM! ;          \ from now on it checks

\ PHY: two lanes of data and the clock, each a block of 40, the pieces off and on again
CREATE PHY-SETUP LIST[
  1 B5EC , ,  1 B5F4 , ,  F B544 , ,  0 B540 , ,
  10 B404 , ,  17 B408 , ,  3F B5AC , ,  3F B5CC , ,  0 B428 , ,  17 B41C , ,
  10 B444 , ,  17 B448 , ,  3F B5B0 , ,  3F B5D0 , ,  4 B468 , ,  17 B45C , ,
  10 B484 , ,  17 B488 , ,  3F B5B4 , ,  3F B5D4 , ,  8 B4A8 , ,  17 B49C , ,  ]LIST
CREATE PHY-REST LIST[
  0 B404 , ,  0 B428 , ,  0 B41C , ,  0 B444 , ,  0 B468 , ,  0 B45C , ,  0 B484 , ,  0 B4A8 , ,  0 B49C , ,
  0 B504 , ,  0 B544 , ,  ]LIST
: PICK-2    ( offset -- ) DUP CAM@ -10 AND 2 OR SWAP CAM! ;   \ the second source of clock
: PHY-ON    ( -- ) 40 PICK-2  1 B540 CAM! 5 MS 0 B540 CAM!  PHY-SETUP SET-LIST ;
\ CSID: 2 lanes 0 and 2 of PHY 2, packets of kind 2B (10 bits a pixel), written as they are.
\ ISPIF: CSID 2 to the first of the VFE's ways without processing, RDI 0
CREATE CSID-SETUP LIST[ 43201 8804 , ,  4000F 8808 , ,  2B 8810 , ,  23 8820 , ,  ]LIST
CREATE ISPIF-SETUP LIST[
  40 A200 , ,  A493249 A208 , ,  2493249 A20C , ,  1249 A210 , ,  -1 A230 , ,  -1 A234 , ,  -1 A238 , ,
  1 A01C , ,  AAAAAAAA A248 , ,  AAAAAAAA A24C , ,  20 A244 , ,  1 A264 , ,  ]LIST
\ VFE: priorities on the bus as in the device tree, then writer 0: whole pictures from RDI 0, to
\ two addresses in turn, 200 x 8 bytes a line
CREATE VFE-SETUP LIST[
  AAA9AAA9 102C4 , ,  AAA9AAA9 102C8 , ,  AAA9AAA9 102CC , ,  AAA9AAA9 102D0 , ,  AAA9AAA9 102D4 , ,
  AAA9AAA9 102D8 , ,  AAA9AAA9 102DC , ,  1AAA9 102E0 , ,  103 10C18 , ,
  10000001 10050 , ,  E00001F1 10028 , ,  -1 1002C , ,
  EYE-RAM 10070 , ,  EYE-RAM 200000 + 10074 , ,  7C 10078 , ,  1FF 1007C , ,
  EYE-LINE 8 / 10 LSHIFT  EYE-LINES 1- 4 LSHIFT OR 3 OR 10084 , ,  -1 10088 , ,  -1 1008C , ,
  500 10058 , ,  10007 102E8 , ,  3 1006C , ,  1 1004C , ,  2 10378 , ,  ]LIST
: VFE-CLEAR ( -- ) -1 10030 CAM!  -1 10034 CAM!  1 10024 CAM! ;
: WAY-ON    ( -- )
  8 EYE-LIT+  80000000 10028 CAM!  VFE-CLEAR  1FF 1000C CAM!  80000000 10038 COMES S" the VFE" ?EYE  VFE-CLEAR
  FE0F1FFF A008 CAM!  8000000 A21C COMES S" the ISPIF" ?EYE
  7FFF 880C CAM!  800 8868 COMES S" the CSID" ?EYE  800 8860 CAM!
  28 PICK-2  ISPIF-SETUP SET-LIST  CSID-SETUP SET-LIST
  10 FOR CCCC1111 R@ 4 * 10BD4 + CAM! NEXT
  10974 CAM@ 1 OR 10974 CAM!  VFE-SETUP SET-LIST
  FFFFFDFF A248 CAM! ;             \ open the gate with the next picture
: WAY-OFF   ( -- )                 \ first the gate, then the VFE ends what it writes
  A06436 88A0 CAM!  FFFFFEFF A248 CAM!  PHY-REST SET-LIST
  80000000 10028 CAM!  100 1002C CAM!  7FFFFFFF 10030 CAM!  FEFFFEFF 10034 CAM!  1 10024 CAM!
  1 102C0 CAM!  100 1003C COMES DROP  0 102C0 CAM! ;
\ In the CSID: lines of bytes that count up. They come on four lanes whatever we have: with two, every other
\ byte is lost, the packets' heads too, so no line and no picture ever ends and the VFE writes on and on
CREATE GENERATOR LIST[
  32103 8804 , ,  FE7FE000 88A4 , ,  EYE-LINE 10 LSHIFT EYE-LINES OR 88AC , ,  2B 88B0 , ,  0 88B4 , ,  A06437 88A0 , ,  ]LIST

\ --- all on, all off ---
: SILENT    ( -- ) 0 100 EYE! ;
-1 CONSTANT INSIDE                 \ instead of a sensor's pattern
: EYE-ON    ( pattern -- )
  CSI-ON VFE-ON EYE-VIEW WAY-ON
  DUP INSIDE = IF DROP GENERATOR SET-LIST ELSE PHY-ON EYE-WAKE EYE-START THEN ;
: EYE-OFF   ( -- )                 \ what did not come on is not touched: that could hang
  10 EYE-LIT? IF ['] SILENT CATCH DROP 32 MS THEN
  8 EYE-LIT? IF WAY-OFF THEN  4 EYE-LIT? IF EYE-SLEEP THEN
  2 EYE-LIT? IF VFE-GATES 6 GATES-OFF 36A4 POWER-OFF THEN
  1 EYE-LIT? IF EYE-GATES #EYE-GATES GATES-OFF 34A0 POWER-OFF THEN  0 EYE-LIT ! ;
: THEN-OFF  ( xt -- ) CATCH EYE-OFF THROW ;

\ --- pictures ---
VARIABLE EYE-LOST                  \ times that a bus was too slow
: EYE-NEXT  ( -- a )               \ the newest picture, waiting for it if need be
  100 10038 COMES 0= IF
    ." CSID " 8868 CAM@ U. ." ISPIF " A21C CAM@ U. ." VFE " 10038 CAM@ U. 1003C CAM@ U.
    0 S" No picture comes" ?EYE THEN
  1003C CAM@ FE00 AND IF 1 EYE-LOST +! THEN  VFE-CLEAR
  10268 CAM@ 1 AND IF 0 ELSE 200000 THEN EYE-RAM + PHYS  DUP EYE# FORGET-ALL ;
\ What both cameras look for in some of a picture. Averages, black taken away, 10 for each step of 10 bits:
VARIABLE BLUES   VARIABLE GREENS   VARIABLE REDS
10 CONSTANT BLACK                  \ what no light gives, see 4009
\ How bright it looks: the average after two curves. What screens want, near enough: 1 - .421 u - .269 u^2
\ - .138 u^8 - .335 u^32 with u = 1 - 1/64 - x. Then, as phones do, more contrast below the middle and less in
\ the light: y + y^2 (1 - y) / 2. 7FFF is 1
1000 BUFFER LOOKS                  \ a cell for each step of 10 bits
VARIABLE LOOKED
: OF-ONE    ( a b -- a*b ) * F RSHIFT ;
: LESS      ( y u k -- y-k*u u ) OVER OF-ONE >R SWAP R> - SWAP ;
: SQUARED   ( u -- u*u ) DUP OF-ONE ;
: CURVED    ( x -- y )
  7DFF SWAP - 0 MAX  7FFF SWAP 35E1 LESS  SQUARED 227A LESS
  SQUARED SQUARED 11B7 LESS  SQUARED SQUARED 2AEE LESS DROP ;
: TONED     ( y -- y' ) DUP SQUARED 2DUP OF-ONE - 1 RSHIFT + ;
: LOOKS!    ( -- ) 400 FOR R@ 1- DUP 5 LSHIFT CURVED TONED SWAP 4 * LOOKS + ! NEXT ;
LOOKS!
\ What color the light has: the average of what is nearly grey, judged by what is known so far; all of it if that
\ is too little. Then a lawn or a red wall does not turn the rest
VARIABLE GREYS   C BUFFER GREY     \ how many; blue, green, red
VARIABLE BLUE-GAIN   VARIABLE RED-GAIN   \ 100 is 1
: GREY?     ( g c gain -- f ) @ * 8 RSHIFT OVER - ABS 3 * > ;
: LOOK-AT   ( b g r -- )           \ one place
  DUP REDS +!  0 MAX >R  DUP GREENS +!  0 MAX  OVER BLUES +!  SWAP 0 MAX SWAP
  DUP DIGITAL @ * 8 RSHIFT 3FF MIN 4 * LOOKS + @ LOOKED +!
  DUP 4 > OVER 380 < AND IF
    2DUP SWAP BLUE-GAIN GREY?  OVER R@ RED-GAIN GREY? AND IF
      1 GREYS +!  OVER GREY +!  DUP GREY 4 + +!  R@ GREY 8 + +! THEN THEN
  R> DROP 2DROP ;
: LOOK-FRESH ( -- ) 0 BLUES !  0 GREENS !  0 REDS !  0 LOOKED !  0 GREYS !  GREY C ERASE ;
: MEAN!     ( variable -- ) DUP @ F0 / 1 MAX SWAP ! ;
: LOOKED-AT ( -- )                 \ after F00 places
  GREYS @ F0 < IF BLUES @ GREY !  GREENS @ GREY 4 + !  REDS @ GREY 8 + ! THEN
  BLUES MEAN!  GREENS MEAN!  REDS MEAN! ;
: BALANCE   ( least most mean gain -- ) \ a quarter of the way each time
  >R @ 1 MAX  GREY 4 + @ 0 MAX 100 * SWAP /  MIN MAX  R@ @ 3 * + 2 + 2 RSHIFT R> ! ;
\ A picture is to be 45 % bright on average, if EYE-BRIGHT is 100 %. A change by as much as the look is wrong goes
\ half of the way, as twice the light looks only 1.4 times as bright
VARIABLE EYE-BRIGHT   64 EYE-BRIGHT !
VARIABLE EYE-COLOR    6E EYE-COLOR !
: RELIGHT   ( light most -- light' )
  SWAP  EYE-BRIGHT @ 94 * 7000 MIN 100 *  LOOKED @ F00 / 1 MAX /  80 MAX 200 MIN
  DUP 100 - ABS 10 < IF DROP ELSE UM* 100 UM/MOD NIP THEN  MIN 40 MAX ;
\ What a sensor calls red is partly green .. A table of 6: how much of red above green and of blue above green,
\ 1000 is 1, has to be added to green for red, for green, for blue. EYE-COLOR pulls all to their grey or away from it
: GREY-OF   ( a -- n ) DUP @ 2*  OVER 8 + @ 5 * +  SWAP 10 + @ + 8 / ;
: COLORED-BY ( table i -- n )
  2DUP 4 * + @ >R  1 AND 4 * + GREY-OF  R> OVER - EYE-COLOR @ * 64 / + ;
: HALF!     ( n a -- ) 2DUP C! 1+ SWAP 8 RSHIFT SWAP C! ;
: COLORS!   ( table to -- ) 6 FOR  OVER R@ 1- COLORED-BY  OVER R@ 1- 2* + HALF!  NEXT 2DROP ;
\ Where it is so dark that color is mostly noise there is less of it: full at 2^-n of the light. Only as much as
\ the gain asks for
: FULL-AT   ( most -- n ) EYE-LOUD @ DIGITAL @ * 8 RSHIFT  DUP 3F >  OVER 80 > +  SWAP 180 > + + ;

\ Lines of blue green blue green .., then green red green red ..
: TEN       ( group n -- 10 bits ) 2DUP + C@ 2 LSHIFT  SWAP 2* ROT 4 + C@ SWAP RSHIFT 3 AND OR BLACK - ;
: MEANS     ( picture -- )
  LOOK-FRESH
  3C FOR 40 FOR  DUP 0 TEN  OVER 1 TEN  ROT DUP >R EYE-LINE + 1 TEN  LOOK-AT  R> 19 + NEXT
  EYE-LINE F * + NEXT DROP  LOOKED-AT ;

\ A pixel alone is noisy, in the dark most of all. So each has an average over time, KNOWN, 16 bits, as it
\ is to look: 7FFF is full. A new picture adds an eighth of the difference, but all of it where something
\ moved: where four neighbors together differ by more than noise does.
EYE-RAM 400000 + CONSTANT KNOWN-AT \ physical; only the CPU uses it
KNOWN-AT PHYS CONSTANT KNOWN
A00 CONSTANT KNOWN-LINE
CREATE FILM                        \ for LEARN-LINE: which bytes a pixel is made of, and at 40 the curve
  1FF00FF , 3FF02FF , 6FF05FF , 8FF07FF ,  FF04FF04 , FF04FF04 , FF09FF09 , FF09FF09 ,
  40006 , 2 , 40006 , 2 ,  C000C0 , C000C0 , C000C0 , C000C0 ,  227A35E1 , 2AEE11B7 ,
\ For lines with blue, then for those with red: 0 gains of even and odd pixels, 1000 is 1; 8 what the gains make
\ of black, away from 7DFF; 10 noise of four, dark; how much less in full light; least part of the difference
40 BUFFER KINDS
VARIABLE EYE-FRESH                 \ the averages are still to begin
\ For PAINT-LINE: 0 how soon colors are full; 10 how much color. An OV5647's, the sensor next to ours with a published
\ tuning (libcamera, BSD), at 4700 K, fitted for use after the curve
20 BUFFER PAINTS
CREATE EYE-COLORS  1ED1 , -733 ,  -A7B , -750 ,  -370 , 22C8 ,
: PAIR      ( low high -- n ) 10 LSHIFT OR ;
: TWICE     ( low high a -- ) >R PAIR DUP R@ ! R> 4 + ! ;
: KIND!     ( noise even odd a -- )
  >R  2DUP 4 LSHIFT SWAP 4 LSHIFT SWAP R@ TWICE  2DUP 2* 7DFF + SWAP 2* 7DFF + SWAP R@ 8 + TWICE
  + * 9 RSHIFT  DUP 3 * 2 RSHIFT PAIR R@ 10 + !  EYE-FRESH @ IF 7FFF ELSE 1000 THEN R> 14 + ! ;
VARIABLE OURS                      \ DIGITAL, but no gain may be 8
: OURS*     ( gain -- gain' ) OURS @ * 8 RSHIFT ;
: OURS!     ( -- noise ) 7FF00 BLUE-GAIN @ RED-GAIN @ MAX 100 MAX /  DIGITAL @ MIN OURS !  EYE-LOUD @ 11 * 458 + ;
: FILM!     ( -- )
  OURS!  DUP BLUE-GAIN @ OURS* OURS @ KINDS KIND!  OURS @ RED-GAIN @ OURS* KINDS 20 + KIND!
  5 FULL-AT PAINTS !  EYE-COLORS PAINTS 10 + COLORS! ;
: EYE-AFRESH ( -- ) 160 BLUE-GAIN !  160 RED-GAIN !  -1 EYE-FRESH !
  705 KNOWN-AT 2 BLOCKS DSB 1 MS ;
: ADJUST    ( picture -- )         \ the color of the light, between a lamp's and the sky's, and how much of it
  MEANS  E0 320 GREY BLUE-GAIN BALANCE  C8 200 GREY 8 + RED-GAIN BALANCE
  EYE-LIGHT @ 816 F8 MOST RELIGHT  DUP EYE-LIGHT @ = IF DROP ELSE EYE-LIGHT ! EXPOSE THEN ;

\ 16 pixels at a time; the curve is the first of LOOKS, 1/64 as noise goes below black. At black it is 8 times as steep as a
\ line; the root is without limit and shows each step of the dark. Vectors are 8h if nothing else is said:
\ ldp w2,w1,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x1; add x2,x20,x2; add x4,x20,x22;
\ ldp q8,q9,[x4]; ldp q10,q11,[x4,#32]; ldr d15,[x4,#64]; ldp d12,d13,[x2]; ldr d3,[x2,#16];
\ dup v12.2d,v12.d[0]; dup v13.2d,v13.d[0]; mvni v14,#128,lsl #8; dup v31,v3.h[0]; dup v30,v3.h[1];
\ dup v29,v3.h[2]; mov x3,x1; mov x5,#10; mov w7,#80; movi v26,#0; GET; GO-ON;
\ GET: the next 16 and how they differ from what is known, in v23 and v22; what is written for v0 and
\   v2 v4 v23 goes for v1 and v3 v5 v22, too: ld1 {v0.16b},[x0],x5; ldp q21,q20,[x3],#32;
\   tbl v2.16b,{v0.16b},v8.16b; tbl v4.16b,{v0.16b},v9.16b; ushl v4,v4,v10; bit v2.16b,v4.16b,v11.16b;
\   ushr v2,v2,#1; sqrdmulh v2,v2,v12; sqshl v2,v2,#3; uqsub v0,v13,v2; umin v0,v0,v14;
\   sqrdmulh v4,v0,v15.h[0]; sqrdmulh v0,v0,v0; sub v23,v14,v4; sqrdmulh v4,v0,v15.h[1]; sqrdmulh v0,v0,v0;
\   sub v23,v23,v4; sqrdmulh v0,v0,v0; sqsub v23,v23,v21; sqrdmulh v4,v0,v15.h[2]; sqrdmulh v0,v0,v0;
\   sqsub v23,v23,v4; sqrdmulh v0,v0,v0; sqrdmulh v0,v0,v15.h[3]; sqsub v23,v23,v0
\ GO-ON: mov v28,v26; mov v27,v23; mov v26,v22; mov v25,v21; mov v24,v20
\ 1: GET; ext v0,v28,v27,#14; ext v1,v27,v26,#14; ext v2,v27,v26,#2; ext v3,v26,v23,#2; ext v4,v27,v26,#4;
\ ext v5,v26,v23,#4; sqrdmulh v6,v25,v30; sqrdmulh v7,v24,v30; then again each for two: sqadd v0,v0,v27;
\ sqadd v2,v2,v4; sub v6,v31,v6; sqadd v0,v0,v2; sqabs v0,v0; uqsub v0,v0,v6; sqshl v0,v0,#4; smax v0,v0,v29;
\ sqrdmulh v0,v0,v27; add v25,v25,v0; stp q25,q24,[x1],#32 amid GO-ON; subs w7,w7,#1; b.ne 1b;
\ ldr w22,[x23],#4   ( line known kind film -- )
CODE LEARN-LINE
  28C106E2 B84046E0 8B000280 8B010281 8B020282 8B160284 AD402488 AD412C8A FD40208F 6D40344C FD400843 4E08058C
  4E0805AD 6F04A40E 4E02047F 4E06047E 4E0A047D AA0103E3 D2800145 52800A07 4F00E41A 4CC57000 4CC57001 ACC15075
  4E080002 4E080023 4E090004 4E090025 6E6A4484 6E6A44A5 6EAB1C82 6EAB1CA3 6F1F0442 6F1F0463 6E6CB442 6E6CB463
  4F137442 4F137463 6E622DA0 6E632DA1 6E6E6C00 6E6E6C21 4F4FD004 4F4FD025 6E60B400 6E61B421 6E6485D7 6E6585D6
  4F5FD004 4F5FD025 6E60B400 6E61B421 6E6486F7 6E6586D6 6E60B400 6E61B421 4E752EF7 4E742ED6 4F6FD004 4F6FD025
  6E60B400 6E61B421 4E642EF7 4E652ED6 6E60B400 6E61B421 4F7FD000 4F7FD021 4E602EF7 4E612ED6 4EBA1F5C 4EB71EFB
  4EB61EDA 4EB51EB9 4EB41E98 4CC57000 4CC57001 ACC15075 4E080002 4E080023 4E090004 4E090025 6E6A4484 6E6A44A5
  6EAB1C82 6EAB1CA3 6F1F0442 6F1F0463 6E6CB442 6E6CB463 4F137442 4F137463 6E622DA0 6E632DA1 6E6E6C00 6E6E6C21
  4F4FD004 4F4FD025 6E60B400 6E61B421 6E6485D7 6E6585D6 4F5FD004 4F5FD025 6E60B400 6E61B421 6E6486F7 6E6586D6
  6E60B400 6E61B421 4E752EF7 4E742ED6 4F6FD004 4F6FD025 6E60B400 6E61B421 4E642EF7 4E652ED6 6E60B400 6E61B421
  4F7FD000 4F7FD021 4E602EF7 4E612ED6 6E1B7380 6E1A7361 6E1A1362 6E171343 6E1A2364 6E172345 6E7EB726 6E7EB707
  4E7B0C00 4E7A0C21 4E640C42 4E650C63 6E6687E6 6E6787E7 4E620C00 4E630C21 4E607800 4E607821 6E662C00 6E672C21
  4F147400 4F147421 4E7D6400 4E7D6421 6E7BB400 6E7AB421 4EBA1F5C 4EB71EFB 4E608739 4E618718 4EB61EDA AC816039
  4EB51EB9 4EB41E98 710004E7 54FFF581 B84046F6 ;

\ Every pixel of the result lies where four of the sensor's meet. Its red and its blue are the averages of
\ the four nearest, its green of the two nearest. Of color it gets how much red and blue are above
\ the green of the eight around, so that edges have no colored dots, as much as PAINTS says; at last the second
\ curve of LOOKS. 16 pixels at a time, the even and the odd ones apart; all are 8h:
\ ldp w5,w4,[x23],#8; ldp w3,w2,[x23],#8; ldr w1,[x23],#4; add x1,x20,x1 .. add x5,x20,x5; add x6,x20,x22;
\ ld1r {v12},[x6]; ldr q13,[x6,#16]; movi v31,#0; sub x1,x1,#16 .. sub x4,x4,#16; mov w7,#79; NEXT; KEEP; NEXT; KEEP;
\ NEXT: ld2 {v16,v17},[x1],#32; ld2 {v18,v19},[x2],#32; ld2 {v20,v21},[x3],#32; ld2 {v22,v23},[x4],#32;
\   shadd v8,v16,v18; shadd v9,v21,v23; shadd v10,v17,v19; shadd v11,v20,v22    blue, red, green, green
\ KEEP: mov v6,v1; mov v7,v2; mov v0,v8; mov v1,v9; mov v2,v10; mov v3,v11; mov v4,v19; mov v5,v22
\ 1: NEXT; ext v16,v0,v8,#2; ext v17,v6,v1,#14; ext v18,v1,v9,#2; shadd v24,v0,v16; shadd v25,v1,v17;
\ shadd v26,v1,v18; ext v16,v7,v2,#14; ext v17,v3,v11,#2; ext v18,v2,v10,#2; shadd v16,v16,v2;
\ shadd v17,v17,v3; shadd v18,v18,v2; ext v20,v5,v22,#2; shadd v27,v16,v17; shadd v28,v18,v17;
\ shadd v29,v4,v5; shadd v30,v4,v20; KEEP;     v24 blue, v25 v26 red, v27 v28 green of eight, v29 v30 of two
\ sqshl v16,v27,v12; sqsub v25,v25,v27; sqsub v26,v26,v28; sqsub v20,v24,v27; sqsub v21,v24,v28;
\ smax v16,v16,v31; sqrdmulh v25,v25,v16 and so v26 v20 v21; COLOR v16 0, v17 2, v18 4 of v25 v20 v29;
\ COLOR v22 0, v24 2, v27 4 of v26 v21 v30; for these six: smax v,v,v31, TONE v v25 v26, sqrshrun v.8b,v,#7;
\ COLOR v n of r b g: sqrdmulh v,r,v13.h[n]; sqrdmulh v19,b,v13.h[n+1]; sqadd v,v,v19; sqshl v,v,#3; sqadd v,v,g
\ TONE v w t: sqrdmulh w,v,v; sqrdmulh t,w,v; sub w,w,t; ssra v,w,#1
\ zip1 v20.16b,v16.16b,v22.16b; zip1 v21.16b,v17.16b,v24.16b; zip1 v22.16b,v18.16b,v27.16b;
\ movi v23.16b,#255; st4 {v20.16b-v23.16b},[x5],#64; subs w7,w7,#1; b.ne 1b; ldr w22,[x23],#4
\ Of four lines of averages, two with blue and two with red, the outer one of each first
\ ( blue blue red red to paints -- )
CODE PAINT-LINE
  28C112E5 28C10AE3 B84046E1 8B010281 8B020282 8B030283 8B040284 8B050285 8B160286 4D40C4CC 3DC004CD 4F00841F
  D1004021 D1004042 D1004063 D1004084 528009E7 4CDF8430 4CDF8452 4CDF8474 4CDF8496 4E720608 4E7706A9 4E73062A
  4E76068B 4EA11C26 4EA21C47 4EA81D00 4EA91D21 4EAA1D42 4EAB1D63 4EB31E64 4EB61EC5 4CDF8430 4CDF8452 4CDF8474
  4CDF8496 4E720608 4E7706A9 4E73062A 4E76068B 4EA11C26 4EA21C47 4EA81D00 4EA91D21 4EAA1D42 4EAB1D63 4EB31E64
  4EB61EC5 4CDF8430 4CDF8452 4CDF8474 4CDF8496 4E720608 4E7706A9 4E73062A 4E76068B 6E081010 6E0170D1 6E091032
  4E700418 4E710439 4E72043A 6E0270F0 6E0B1071 6E0A1052 4E620610 4E630631 4E620652 6E1610B4 4E71061B 4E71065C
  4E65049D 4E74049E 4EA11C26 4EA21C47 4EA81D00 4EA91D21 4EAA1D42 4EAB1D63 4EB31E64 4EB61EC5 4E6C4F70 4E7B2F39
  4E7C2F5A 4E7B2F14 4E7C2F15 4E7F6610 6E70B739 6E70B75A 6E70B694 6E70B6B5 4F4DD330 4F5DD293 4E730E10 4F137610
  4E7D0E10 4F6DD331 4F7DD293 4E730E31 4F137631 4E7D0E31 4F4DDB32 4F5DDA93 4E730E52 4F137652 4E7D0E52 4F4DD356
  4F5DD2B3 4E730ED6 4F1376D6 4E7E0ED6 4F6DD358 4F7DD2B3 4E730F18 4F137718 4E7E0F18 4F4DDB5B 4F5DDAB3 4E730F7B
  4F13777B 4E7E0F7B 4E7F6610 4E7F6631 4E7F6652 4E7F66D6 4E7F6718 4E7F677B 6E70B619 6E70B73A 6E7A8739 4F1F1730
  6E71B639 6E71B73A 6E7A8739 4F1F1731 6E72B659 6E72B73A 6E7A8739 4F1F1732 6E76B6D9 6E76B73A 6E7A8739 4F1F1736
  6E78B719 6E78B73A 6E7A8739 4F1F1738 6E7BB779 6E7BB73A 6E7A8739 4F1F173B 2F098E10 2F098E31 2F098E52 2F098ED6
  2F098F18 2F098F7B 4E163A14 4E183A35 4E1B3A56 4F07E7F7 4C9F00B4 710004E7 54FFF1A1 B84046F6 ;
4F0 CONSTANT EYE-W   3B4 CONSTANT EYE-H  \ not the borders; and the sensor's last line differs from the others
: KNOWN+    ( n -- a ) KNOWN-LINE * KNOWN + ;
VARIABLE ODD   VARIABLE PAINT>     \ where the result goes on
: ROW       ( line n -- line a ) ODD @ XOR OVER + KNOWN+ ;
: PAINT     ( line -- )            \ from it and the three after it
  DUP 1 AND 3 * ODD !  0 ROW SWAP 2 ROW SWAP 3 ROW SWAP 1 ROW NIP  PAINT> @ PAINTS PAINT-LINE
  EYE-W 4 * PAINT> +! ;
CODE VECTORS-ON D2A00600 D5181040 D5033FDF ;    \ mov x0,#300000; msr cpacr_el1,x0; isb
: DEVELOP   ( picture to -- )      \ EYE-W x EYE-H pixels of r g b FF
  PAINT> !  VECTORS-ON FILM!  0 EYE-FRESH !
  0 EYE-H 3 + FOR
    DUP >R  2DUP KNOWN+  R> 1 AND 5 LSHIFT KINDS + FILM LEARN-LINE
    DUP 3 < 0= IF DUP 3 - PAINT THEN
  1+ SWAP EYE-LINE + SWAP NEXT 2DROP ;

\ --- on the screen ---
ARENA CONSTANT EYE-SHOWN
\ 1 turns left and right over, 2 up and down. With the phone held sideways, at 1 the front camera is a mirror, and
\ what the rear one sees is as it is
VARIABLE EYE-TURN   1 EYE-TURN !
: EYE-CORNER ( x y -- )            \ each -1 or 1; the sensor's lines run along the long side
  2DUP >R >R  0< 1 AND SWAP 0< 2 AND OR  EYE-TURN @ XOR
  DUP 1 AND FF * SWAP 2 AND 7F80 * OR  0 SWAP  R> 7F * R> 5F * CORNER, ;
: EYE-CORNERS ( -- )
  CORNERS AT> !  -1 -1 EYE-CORNER -1 1 EYE-CORNER 1 -1 EYE-CORNER  1 -1 EYE-CORNER -1 1 EYE-CORNER 1 1 EYE-CORNER ;
\ For a moment, small, at the lower edge: how bright, how colored, where to tap
ARENA 500000 + CONSTANT EYE-SIGN   \ 40 x 40 pixels
VARIABLE EYE-SIGNS                 \ in so many pictures more
: PERCENT   ( n a -- ) DIGIT DIGIT OVER IF DIGIT THEN 2DROP ;
: EYE-SIGN! ( -- )
  EYE-SIGN 4000 ERASE  S" light" EYE-SIGN LETTERS  EYE-BRIGHT @ EYE-SIGN E0 + PERCENT
  S" color" EYE-SIGN 1000 + LETTERS  EYE-COLOR @ EYE-SIGN 10E0 + PERCENT
  S" - tap +" EYE-SIGN 2000 + LETTERS  S"   end" EYE-SIGN 3000 + LETTERS  5A EYE-SIGNS ! ;
: SIGN-CORNERS ( -- )              \ after EYE-CORNERS
  0 FF00 83 F0 CORNER,  0 FFFF 83 10 CORNER,  0 0 BC F0 CORNER,
  0 0 BC F0 CORNER,  0 FFFF 83 10 CORNER,  0 FF BC 10 CORNER, ;
: SHOW-PICTURE ( a w h -- )
  0 CLEAR  -1 BACKS  TEXTURE  CORNERS 6 TRIANGLES
  EYE-SIGNS @ IF -1 EYE-SIGNS +!  EYE-SIGN 40 40 TEXTURE  CORNERS 48 + 6 TRIANGLES THEN
  NEXT-SHOWN S" The GPU" ?EYE ;
: SHOW-EYE  ( -- ) EYE-SHOWN EYE-W EYE-H SHOW-PICTURE ;
\ Volume repeats as long as it is pressed
: EYE-KEY   ( key -- key' )        \ fingers and buttons as keys
  DUP BB = 0= IF EXIT THEN DROP
  BUTTONS @ 6 AND ?DUP IF  EYE-SIGNS @ 56 > IF DROP 0 ELSE 2 AND IF 3E ELSE 3C THEN THEN EXIT THEN
  TAP-CELL @ DUP 5F0 < IF 50 MOD 28 < IF 2D ELSE 2B THEN ELSE DROP 1B THEN ;
: EYE-STEP  ( n variable -- 0 ) >R  R@ @ + 0 MAX 12C MIN R> !  EYE-SIGN! 0 ;
: EYE-ENDS? ( -- key | 0 )
  INKEY EYE-KEY
  DUP 2B = OVER 3D = OR IF DROP A EYE-BRIGHT EYE-STEP EXIT THEN  DUP 2D = IF DROP -A EYE-BRIGHT EYE-STEP EXIT THEN
  DUP 3E = OVER 2E = OR IF DROP A EYE-COLOR EYE-STEP EXIT THEN  DUP 3C = OVER 2C = OR IF DROP -A EYE-COLOR EYE-STEP THEN ;
: EYE-SAYS  ( -- ) BASE @ DECIMAL CR EYE-BRIGHT @ U. ." EYE-BRIGHT !  " EYE-COLOR @ U. ." EYE-COLOR !" CR BASE ! ;
\ If the wires lose a line, all below it moves up, red and blue change places: coloured noise. The CSID
\ counts spoilt packets; such a picture is left out, unless a second brought no better one
VARIABLE SPOILT  VARIABLE LEFT-OUT  VARIABLE EYE-SHOWS
: GOOD?     ( -- flag )
  8898 CAM@ SPOILT @ OVER SPOILT ! =  LEFT-OUT @ 1B > OR  DUP IF 0 LEFT-OUT ! ELSE 1 LEFT-OUT +! THEN ;
: WATCH     ( -- )                 \ new light takes two pictures to arrive, so only every fourth
  0 EYE-SHOWS !  0 LEFT-OUT !  0 SPOILT !  BEGIN
    EYE-NEXT  GOOD? IF
      EYE-SHOWS @ 3 AND 0= IF DUP ADJUST THEN  EYE-SHOWN DEVELOP SHOW-EYE  1 EYE-SHOWS +!
    ELSE DROP THEN
  EYE-ENDS? UNTIL ;
: LIVE.     ( -- ) 0 EYE-ON WATCH ;
: LIVE      ( -- ) ['] LIVE. THEN-OFF ;
: CAMERA    ( -- )
  GPU-OPEN S" The GPU does not start" ?EYE  EYE-AFRESH EYE-CORNERS SIGN-CORNERS EYE-SIGN!  ['] LIVE OWN  EYE-SAYS ;

\ --- trying it, step by step; only numbers ---
: ID.       ( -- ) CSI-ON EYE-WAKE EYE-ID U. ;
: EYE-ID?   ( -- ) ['] ID. THEN-OFF ;
: RAMP.     ( -- )                 \ and how many bytes are one more than that before: about 177000
  INSIDE EYE-ON  EYE-NEXT DROP EYE-NEXT  DUP 10 FOR COUNT U. NEXT DROP  CR
  0 SWAP EYE# 1- FOR COUNT 1+ FF AND OVER C@ = IF SWAP 1+ SWAP THEN NEXT DROP U. ;
: RAMP?     ( -- ) ['] RAMP. THEN-OFF ;
: BARS.     ( -- )                 \ blue, green, red in the middle of each bar
  80 EYE-ON  4 FOR EYE-NEXT DROP NEXT  EYE-NEXT EYE-LINE 1E0 * + 64 +
  8 FOR DUP C@ U. DUP 1+ C@ U. DUP EYE-LINE + 1+ C@ U. CR  C8 + NEXT DROP ;
: BARS?     ( -- ) ['] BARS. THEN-OFF ;
\ Averages of blue, green, red; gains of blue and red; light, lines, gain, ours; looks, of 7FFF; slow buses
: .LIGHT    ( light -- )
  BLUES @ U. GREENS @ U. REDS @ U. CR  BLUE-GAIN @ U. RED-GAIN @ U. CR
  U. LASTING @ U. EYE-LOUD @ U. DIGITAL @ U. CR  LOOKED @ F00 / U. EYE-LOST @ U. ;
: GLANCE.   ( -- )
  EYE-AFRESH  0 EYE-LOST !  0 EYE-ON  40 FOR EYE-NEXT R@ 3 AND IF DROP ELSE ADJUST THEN NEXT
  EYE-NEXT MEANS  EYE-LIGHT @ .LIGHT ;
: GLANCE    ( -- ) ['] GLANCE. THEN-OFF ;
