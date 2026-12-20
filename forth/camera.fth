\ camera.fth: the front camera of a Nexus 5X, an OV5693, here with 1280 x 960 pixels 29 times
\ a second. Needs rpm.fth and gpu.fth; load it after NATIVE-ON. What to type:
\     CAMERA      live on the screen until a key or a tap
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
\ First what its maker gave to Linux
CREATE EYE-SETUP
  3016F0 , 3017F0 , 3018F0 , 302201 , 302844 , 309802 , 309919 , 309A02 , 309B01 ,
  309C00 , 30A0D2 , 30A201 , 30B200 , 30B383 , 30B403 , 30B504 , 30B601 , 308001 ,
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
  4D03F5 , 4D040C , 4D05CC , 48370A , 500320 , 501300 , 584201 , 58432B , 584401 ,
  584592 , 584601 , 58478F , 584801 , 58490C , 5E100C , 382000 , 38211E , 504114 ,

\ then ours: of the middle 2560 x 1920 each two by two make one. 2688 ticks of 160 MHz a line and
\ 2078 lines are 28.7 a second, as measured
  380000 , 380120 , 380200 , 380312 , 38040A , 380520 , 380607 , 380792 , 380805 ,
  380900 , 380A03 , 380BC0 , 380C0A , 380D80 , 380E08 , 380F1E , 381000 , 381100 ,
  381200 , 381300 , 381431 , 381531 , 382001 , 382101 , 0 ,
VARIABLE EYE-LIGHT   4000 EYE-LIGHT !  \ lines that a pixel collects light, times the gain, 10 is 1
: EXPOSE    ( -- )                 \ first longer, up to nearly the whole picture, then louder
  EYE-LIGHT @ 40 MAX 7D000 MIN DUP EYE-LIGHT !
  DUP 4 RSHIFT 816 MIN >R  R@ /  350B EYE!  0 350A EYE!
  R@ 4 LSHIFT FF AND 3502 EYE!  R@ 4 RSHIFT FF AND 3501 EYE!  R> C RSHIFT 3500 EYE! ;
: EYE-START ( pattern -- )         \ 0 the world, 80 bars
  EYE-ID 5690 = S" This is no OV5693" ?EYE
  EYE-SETUP BEGIN DUP @ WHILE DUP @ DUP FF AND SWAP 8 RSHIFT EYE! 4 + REPEAT DROP
  5E00 EYE!  EXPOSE  10 EYE-LIT+  1 100 EYE! ;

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
-1 CONSTANT INSIDE                 \ instead of a sensor's pattern
: EYE-ON    ( pattern -- )
  CSI-ON VFE-ON EYE-VIEW WAY-ON
  DUP INSIDE = IF DROP GENERATOR SET-LIST ELSE PHY-ON EYE-WAKE EYE-START THEN ;
: SILENT    ( -- ) 0 100 EYE! ;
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
\ Lines of blue green blue green .., then green red green red .. Averages of some of it:
VARIABLE BLUES   VARIABLE GREENS   VARIABLE REDS
: MEANS     ( picture -- )
  0 BLUES !  0 GREENS !  0 REDS !
  3C FOR 40 FOR  DUP C@ BLUES +!  DUP 1+ C@ GREENS +!  DUP EYE-LINE + 1+ C@ REDS +!  19 + NEXT
  EYE-LINE F * + NEXT DROP
  BLUES @ F00 / BLUES !  GREENS @ F00 / GREENS !  REDS @ F00 / REDS ! ;
4 CONSTANT BLACK                   \ what no light gives: 10 of 10 bits, see 4009, without the lowest two
\ Colors: a byte to a byte, through a curve as screens want it, with more or less blue and red so
\ that all is grey on average. TONES has a cell for each blue, each red, each sum of two greens.
1000 BUFFER TONES
100 BUFFER CURVE
VARIABLE BLUE-GAIN   VARIABLE RED-GAIN   \ 100 is 1
: CURVE!    ( -- )                 \ the root of n * FF
  0 100 FOR  100 R@ - FF *  BEGIN OVER 1+ DUP * OVER > 0= WHILE SWAP 1+ SWAP REPEAT DROP
    DUP 100 R@ - CURVE + C!  NEXT DROP  100 BLUE-GAIN !  100 RED-GAIN ! ;
: TONE      ( n gain -- c ) SWAP BLACK - 0 MAX * 8 RSHIFT FF MIN CURVE + C@ ;
: TONES!    ( -- )
  100 FOR R@ 1-  DUP BLUE-GAIN @ TONE 10 LSHIFT FF000000 OR  OVER 4 * TONES + !
    DUP RED-GAIN @ TONE  SWAP 4 * TONES 400 + + ! NEXT
  200 FOR R@ 1-  DUP 1 RSHIFT 100 TONE 8 LSHIFT  SWAP 4 * TONES 800 + + ! NEXT ;
: BALANCE   ( mean gain -- )       \ half of the way each time
  >R  GREENS @ BLACK - 1 MAX 100 *  SWAP BLACK - 1 MAX /  80 MAX 400 MIN  R@ @ + 1 RSHIFT R> ! ;
: ADJUST    ( picture -- )         \ the color of the light, and how much of it
  MEANS  BLUES @ BLUE-GAIN BALANCE  REDS @ RED-GAIN BALANCE  TONES!
  EYE-LIGHT @ DUP 38 * GREENS @ BLACK - 1 MAX /  OVER 2* MIN  OVER 1 RSHIFT MAX
  SWAP 2DUP - ABS OVER 8 / > IF DROP EYE-LIGHT ! EXPOSE ELSE 2DROP THEN ;
\ Every pixel of the result is made of the four around its lower right corner, which always are
\ a blue, a red and two greens. So 10 bytes, 5 of each line, give 4 pixels.
\ ldp w3,w2,[x23],#8; ldr w1,[x23],#4; add x1,x20,x1; add x2,x20,x2; add x3,x20,x3; add x4,x20,x22;
\ add x5,x4,#400; add x6,x4,#800; mov w7,#320; ldrb w8,[x1]; ldrb w9,[x2];
\ 1: ldrb w10,[x1,#1]; ldrb w11,[x2,#1]; ldrb w12,[x1,#2]; ldrb w13,[x2,#2]; ldr w8,[x4,x8,lsl #2];
\ add w9,w9,w10; ldr w9,[x6,x9,lsl #2]; ldr w11,[x5,x11,lsl #2]; add w10,w10,w13; ldr w10,[x6,x10,lsl #2];
\ ldr w12,[x4,x12,lsl #2]; orr w8,w8,w9; orr w8,w8,w11; orr w10,w10,w12; orr w10,w10,w11;
\ stp w8,w10,[x3],#8; ldrb w14,[x1,#3]; ldrb w15,[x2,#3]; ldrb w8,[x1,#5]!; ldrb w9,[x2,#5]!;
\ add w13,w13,w14; ldr w13,[x6,x13,lsl #2]; ldr w15,[x5,x15,lsl #2]; add w14,w14,w9;
\ ldr w14,[x6,x14,lsl #2]; ldr w16,[x4,x8,lsl #2]; orr w13,w13,w12; orr w13,w13,w15; orr w14,w14,w16;
\ orr w14,w14,w15; stp w13,w14,[x3],#8; subs w7,w7,#1; b.ne 1b; ldr w22,[x23],#4   ( blues reds to tones -- )
CODE DEVELOP-LINE
  28C10AE3 B84046E1 8B010281 8B020282 8B030283 8B160284 91100085 91200086 52802807 39400028
  39400049 3940042A 3940044B 3940082C 3940084D B8687888 0B0A0129 B86978C9 B86B78AB 0B0D014A
  B86A78CA B86C788C 2A090108 2A0B0108 2A0C014A 2A0B014A 28812868 39400C2E 39400C4F 38405C28
  38405C49 0B0E01AD B86D78CD B86F78AF 0B0901CE B86E78CE B8687890 2A0C01AD 2A0F01AD 2A1001CE
  2A0F01CE 2881386D 710004E7 54FFFC01 B84046F6 ;
500 CONSTANT EYE-W   EYE-LINES 1- CONSTANT EYE-H
: DEVELOP   ( picture to -- )      \ EYE-W x EYE-H pixels of r g b FF
  EYE-H FOR  2DUP  OVER EYE-LINE +  EYE-H R@ - 1 AND IF ROT ROT ELSE SWAP THEN  TONES DEVELOP-LINE
  EYE-W 4 * +  SWAP EYE-LINE + SWAP NEXT 2DROP ;

\ --- on the screen ---
ARENA CONSTANT EYE-SHOWN
VARIABLE EYE-TURN                  \ 1 and 2 turn it over, one way and the other
: EYE-CORNER ( x y -- )            \ each -1 or 1; the sensor's lines run along the long side
  2DUP >R >R  0< 1 AND SWAP 0< 2 AND OR  EYE-TURN @ XOR
  DUP 1 AND FF * SWAP 2 AND 7F80 * OR  0 SWAP  R> 7F * R> 5F * CORNER, ;
: EYE-CORNERS ( -- )
  CORNERS AT> !  -1 -1 EYE-CORNER -1 1 EYE-CORNER 1 -1 EYE-CORNER  1 -1 EYE-CORNER -1 1 EYE-CORNER 1 1 EYE-CORNER ;
: SHOW-EYE  ( -- )
  0 CLEAR  -1 BACKS  EYE-SHOWN EYE-W EYE-H TEXTURE  CORNERS 6 TRIANGLES  NEXT-SHOWN S" The GPU" ?EYE ;
VARIABLE EYE-SHOWS
: WATCH     ( -- )                 \ new light takes two pictures to arrive, so only every fourth
  0 EYE-SHOWS !  BEGIN
    EYE-NEXT  EYE-SHOWS @ 3 AND 0= IF DUP ADJUST THEN  EYE-SHOWN DEVELOP SHOW-EYE
  1 EYE-SHOWS +!  INKEY UNTIL ;
: LIVE.     ( -- ) 0 EYE-ON WATCH ;
: LIVE      ( -- ) ['] LIVE. THEN-OFF ;
: CAMERA    ( -- )
  GPU-OPEN S" The GPU does not start" ?EYE  CURVE! EYE-CORNERS  ['] LIVE OWN ;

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
: GLANCE.   ( -- )                 \ average blue, green, red; the light; times the bus was too slow
  CURVE!  0 EYE-LOST !  0 EYE-ON  20 FOR EYE-NEXT R@ 3 AND IF DROP ELSE ADJUST THEN NEXT
  EYE-NEXT MEANS  BLUES @ U. GREENS @ U. REDS @ U. CR EYE-LIGHT @ U. EYE-LOST @ U. ;
: GLANCE    ( -- ) ['] GLANCE. THEN-OFF ;
