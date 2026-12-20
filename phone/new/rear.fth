\ The rear camera, live. Nothing is stored. Keys and taps as in camera.fth. It uses what the front one, camera.fth, is made of.
\ A Sony IMX377, 2 x 2 pixels made one, then 2 x 2 colors made one: 1008 x 752 on the screen.
\ What to type, the harmless first:
\     REAR-ID?     the sensor's answer: 32
\     REAR-RAMP?   lines of bytes that count up, made in the phone's processor
\     REAR-WIRES?  packets from the sensor, and how many of them were damaged on the four wires
\     REAR-SIZE?   bytes of a picture
\     REAR-GLANCE  how bright it is, as numbers
\     REAR         live
\ There is no REAR-BARS?: no public source says how to ask this sensor for a pattern.
\ The lens motor, its supply L23, the memory at 51 and the distance meter at 29 (7 bits) on the same bus
\ are left alone: the lens stays where its springs hold it.
\ The way: sensor, four pairs, CSIPHY 0, CSID 0, ISPIF, VFE 0, memory. Pins, supplies and bus: bullhead's
\ device tree. Number and clock: LG's and HTC's published device trees for the same sensor. Registers:
\ Ambarella's imx377 driver (GPL), 2 x 2 pixels made one, 12 bits, at 24 MHz.
NATIVE-ON
INCLUDE /sys/camera.fth
HEX

16000000 CONSTANT REAR-RAM         \ physical, 16 MB: two pictures, and at F00000 a page table out of the VFE's reach
500000 CONSTANT REAR#              \ room for a picture
\ Found on the phone: the sensor sends 2052 x 1520 pixels, 3078 bytes a line, filled up to 3080. The first 24 of
\ a line are dark ones for comparison, so 2028 show something. Eight more packets a picture are of another kind
C08 CONSTANT REAR-PITCH   5F0 CONSTANT REAR-LINES
VARIABLE REAR-LIT                  \ what may be on: 1 PLL, 2 gates, 4 sensor, 8 PHY, 10 it sends, 20 pattern
: REAR-LIT+ ( n -- ) REAR-LIT @ OR REAR-LIT ! ;
: REAR-LIT? ( n -- f ) REAR-LIT @ AND ;

\ --- clocks: 24 MHz is MMPLL4's 960 / 10 / 4 ---
CAM-CC 90 + CONSTANT PLL4
: PLL4-ON   ( -- )                 \ if it runs already, it must be at 960 and stays on
  1B7740 LDOA C REG-ON S" the PLL's supply" ?EYE
  PLL4 CAM@ 80000000 AND IF  PLL4 4 + CAM@ 32 = S" MMPLL4 has another rate" ?EYE  EXIT THEN
  1 REAR-LIT+
  32 PLL4 4 + CAM!  0 PLL4 8 + CAM!  0 PLL4 C + CAM!  PLL4 10 + CAM@ -10 AND 1000001 OR PLL4 10 + CAM!
  PLL4 CAM@ 2 OR DUP PLL4 CAM! 1 MS  4 OR DUP PLL4 CAM!
  80000000 PLL4 COMES S" MMPLL4" ?EYE  1 OR PLL4 CAM! ;
: PLL4-OFF  ( -- ) PLL4 CAM@ -2 AND DUP PLL4 CAM! 1 MS  -7 AND PLL4 CAM! ;
CREATE REAR-GATES  3384 , 3024 ,   \ the sensor's clock, PHY 0's timer
: REAR-CLOCKS ( -- )
  PLL4-ON  1 CAM-CC 3368 + CAM!  -4 CAM-CC 336C + CAM!  -5 CAM-CC 3370 + CAM!  2313 3360 EYE-RATE
  107 3000 EYE-RATE  2 REAR-LIT+  1 REAR-GATES 2 GATES-ON ;

\ --- the bus: the first of the CCI's two, queues at 300 and 400; the sensor is number 1A ---
CREATE REAR-TIMES LIST[
  680058 C100 , ,  690077 C104 , ,  D0054 C108 , ,  74 C10C , ,  63 C110 , ,  ]LIST
18000EE6 CONSTANT REAR-FAILS
: REAR-RESET ( -- ) CCI-RESET REAR-TIMES SET-LIST ;
: REAR[     ( queue -- )
  -1 CCI-Q @ C004 + GOES S" the camera's queue" ?EYE  100 * 300 + CCI-Q !  1A1 CCI, 6 CCI, ;
: ]REAR     ( answer start -- )
  7 CCI,  CCI-Q @ 300 = IF 108 CCI, THEN  CCI-Q @ C004 + CAM@ CCI-Q @ CCI!  8 CCI!
  REAR-FAILS OR CC0C COMES  CCI-CLEAR  CCI-SAID @ REAR-FAILS AND 0= AND
  DUP 0= IF CCI-SAID @ REAR-RESET CCI-SAID ! THEN S" The rear sensor does not answer" ?EYE ;
: REAR@     ( register -- c )
  1 REAR[  2B >CCI CCI,  1A CCI,  1 2 ]REAR
  C11C CAM@ 1 = S" The rear sensor's answer" ?EYE  C118 CAM@ 8 RSHIFT FF AND ;
: REAR!     ( c register -- ) 0 REAR[  39 >CCI SWAP 18 LSHIFT OR CCI,  10 1 ]REAR ;

\ --- the sensor ---
\ Pins: D its clock, 11 and 12 the bus, 5C reset, 5B standby. Supplies L3 1.2 V, switch LVS1 1.8, L17 2.7 V
\ serve only the rear camera, its memory and the distance meter. The order is HTC's for this sensor.
VARIABLE REAR-STANDBY  2 REAR-STANDBY !    \ its level while the sensor works: 2 high, as HTC; 0 low
: PIN-OUT   ( 0 | 2 pin -- ) DUP >R PIN 4 + ! DSB  200 R> EYE-PIN ;
: REAR-LOADS ( mA -- ok? ) DUP LDOA 3 REG-LOAD  SWAP LDOA 11 REG-LOAD AND ;
: REAR-WAKE ( -- )
  0 5C PIN-OUT  REAR-STANDBY @ 5B PIN-OUT  4 REAR-LIT+  4 11 EYE-PIN  4 12 EYE-PIN
  124F80 LDOA 3 REG-ON 1 MS  VSA 1 SWITCH-ON AND 1 MS  2932E0 LDOA 11 REG-ON AND  64 REAR-LOADS AND
  S" the rear sensor's supplies" ?EYE  5 MS  4 D EYE-PIN 1 MS  2 5C PIN-OUT  14 MS  REAR-RESET ;
: REAR-SLEEP ( -- )
  0 5C PIN-OUT  0 5B PIN-OUT  1 D EYE-PIN  0 11 EYE-PIN  0 12 EYE-PIN
  0 REAR-LOADS DROP  LDOA 11 REG-OFF DROP  VSA 1 REG-OFF DROP  LDOA 3 REG-OFF DROP ;
: REAR-ID   ( -- n ) 3044 REAR@ 8 LSHIFT 3045 REAR@ OR ;   \ 32 is its black level after a reset
\ Register * 100 + value; FFFFnn waits nn ms. First the PLLs
CREATE REAR-SETUP
  3120F0 , 312100 , 312990 , 312202 , 312A02 , 312300 , 312400 , 312501 , 312702 , 312D02 ,
  300320 , 314500 , 351072 , 351100 , 35280F , 35290F , 352A0F , 352B0F , 35380F ,
  353913 , 353C01 , 357D07 , 357F07 , 358004 , 358360 , 358701 , 30574A , 3058F6 ,
  305900 , 306B04 , 320263 , 320300 , 323664 , 323700 , 337F64 , 338000 , 338D64 ,
  338E00 , 380A0A , 382B16 , 304E02 , 33040B , 330500 , 33060B , 330700 , 355300 ,
  355400 , 355500 , 355600 , 355700 , 355800 , 355900 , 355A00 , 35900B , 359100 ,
  35BA0F , 366A0C , 366B0B , 366C07 , 366D00 , 366E00 , 366F00 , 367000 , 367100 ,
  367200 , 367300 , 3674DF , 367500 , 3676A7 , 367701 , 368700 , 375C02 , 300016 ,
  301802 , 339901 , 310B11 , 3A5600 , FFFF0A , 310B00 , FFFF01 , 300004 , FFFF0A ,
  308000 , 308100 , 308200 , 308300 , 308400 , 308500 , 308600 , 308700 , 309500 ,
  309600 , 309700 , 309800 , 309900 , 309A00 , 309B00 , 309C00 , 30BC00 , 30BD00 ,
  30BE00 , 30BF00 , 30C000 , 30C100 , 30C200 , 30C300 , 30C400 , 30C500 , 30C600 ,
  30C700 , 30C800 , 30C900 , 30CA00 , 30CB00 , 30CC00 , 301A00 ,
\ 2028 x 1520 and edges. A line is 260 ticks of 72 MHz; 9240 of them, instead of 3080, make 30 pictures a second
  3004A2 , 300525 , 300600 , 3007A0 , 307E00 , 307F00 , 306800 , 312FF4 , 313005 ,
  3131F0 , 313205 , 3A4104 , 30D000 , 30D100 , 30DA02 , 30EE01 , 30F504 , 30F601 ,
  30F718 , 30F824 , 30F900 ,
  304510 ,                         \ black as the front sensor's, so that BLACK is right for both
  0 ,
2418 CONSTANT REAR-FRAME
VARIABLE REAR-LIGHT  10000 REAR-LIGHT !    \ see SHARE
: REAR-HALF! ( n register -- ) OVER FF AND OVER REAR!  1+ SWAP 8 RSHIFT SWAP REAR! ;
: REAR-EXPOSE ( -- )               \ the sensor counts the lines without light; its gain is 800 / (800 - register), up to 22
  REAR-LIGHT @ REAR-FRAME 8 - 168 SHARE  1 302D REAR!      \ these together
  LASTING @ 8 + REAR-FRAME MAX DUP 30F7 REAR-HALF!  LASTING @ - 300B REAR-HALF!
  800 8000 EYE-LOUD @ / - 3009 REAR-HALF!  0 302D REAR! ;
: REAR-START ( -- )
  REAR-ID 32 = S" This is no IMX377" ?EYE
  REAR-SETUP BEGIN DUP @ WHILE DUP @ DUP FF AND SWAP 8 RSHIFT DUP FFFF = IF DROP MS ELSE REAR! THEN 4 + REPEAT DROP
  REAR-EXPOSE  10 REAR-LIT+  10 3001 REAR!  0 30F4 REAR! ;
: REAR-SILENT ( -- ) 1 30F4 REAR! ;

\ --- the way ---
REAR-RAM F00000 + CONSTANT REAR-TABLE
: REAR-VIEW ( -- )                 \ after EYE-VIEW: a table with our two pictures and nothing else
  705 REAR-RAM 8 BLOCKS DSB 1 MS   REAR-TABLE PHYS DUP 4000 ERASE
  A FOR  REAR-RAM 14 RSHIFT R@ 1- +  2DUP 4 * +  SWAP 14 LSHIFT 30C02 OR SWAP ! NEXT
  4000 FORGET-ALL
  REAR-TABLE 4C020 CAM!  0 4C610 CAM!  0 4C7F0 CAM!  1 4C7F4 GOES S" the camera's SMMU" ?EYE ;
: PICK-0    ( offset -- ) DUP CAM@ -10 AND SWAP CAM! ;
CREATE REAR-CSID LIST[ 43203 8004 , ,  F 8008 , ,  2C 8010 , ,  33 8020 , ,  ]LIST   \ 4 lanes of PHY 0, 12 bits a pixel
: REAR-WAY  ( -- )                 \ after WAY-ON, before anything comes
  7FFF 800C CAM!  800 8068 COMES S" the CSID" ?EYE  800 8060 CAM!
  28 PICK-0  0 A244 CAM!  REAR-CSID SET-LIST
  REAR-RAM 10070 CAM!  REAR-RAM REAR# + 10074 CAM!
  REAR-PITCH 8 / 10 LSHIFT  REAR-LINES 1- 4 LSHIFT OR 3 OR 10084 CAM! ;
\ PHY 0: the clock is the second of five blocks; how the others line up is the stock kernel's sum
CREATE REAR-LANES  0 , 4 , 28 , 18 , 8 ,
: LANE      ( on? block -- )       \ block 1 to 5
  1- >R  DUP 10 AND R@ 40 * AC04 + CAM!  DUP 17 AND R@ 40 * AC08 + CAM!  3F R@ 4 * ADAC + CAM!  3F R@ 4 * ADCC + CAM!
  IF R@ 4 * REAR-LANES + @ 17 ELSE 0 0 THEN  R@ 40 * AC1C + CAM!  R> 40 * AC28 + CAM! ;
: REAR-PHY  ( -- )
  30 PICK-0  8 REAR-LIT+  1 AD40 CAM! 5 MS 0 AD40 CAM!  1 ADEC CAM!  1 ADF4 CAM!  3F AD44 CAM!  5 FOR -1 R@ LANE NEXT ;
: PHY-OFF   ( -- ) 5 FOR 0 R@ LANE NEXT  0 AD44 CAM! ;
: REAR-PATTERN ( -- )              \ lines of C02 bytes, not a multiple of 8
  20 REAR-LIT+  32103 8004 CAM!  FE7FE000 80A4 CAM!  C02 10 LSHIFT REAR-LINES OR 80AC CAM!  2C 80B0 CAM!  0 80B4 CAM!
  A06437 80A0 CAM! ;

\ --- all on, all off ---
: REAR-ON   ( pattern? -- )
  CSI-ON REAR-CLOCKS VFE-ON EYE-VIEW REAR-VIEW WAY-ON REAR-WAY
  IF REAR-PATTERN ELSE REAR-PHY REAR-WAKE REAR-START THEN ;
: REAR-OFF  ( -- )                 \ the front camera's EYE-OFF ends the rest of the way and the clocks
  10 REAR-LIT? IF ['] REAR-SILENT CATCH DROP 32 MS THEN
  20 REAR-LIT? IF A06436 80A0 CAM! 32 MS THEN
  8 REAR-LIT? IF PHY-OFF THEN  4 REAR-LIT? IF REAR-SLEEP THEN
  2 REAR-LIT? IF REAR-GATES 2 GATES-OFF THEN  1 REAR-LIT? IF PLL4-OFF THEN
  0 REAR-LIT !  EYE-OFF ;
: REAR-THEN-OFF ( xt -- ) CATCH REAR-OFF THROW ;

\ --- pictures ---
: REAR-NEXT ( -- a )
  100 10038 COMES 0= IF
    ." CSID " 8068 CAM@ U. ." ISPIF " A21C CAM@ U. ." VFE " 10038 CAM@ U. 1003C CAM@ U.
    0 S" No picture comes" ?EYE THEN
  1003C CAM@ FE00 AND IF 1 EYE-LOST +! THEN  VFE-CLEAR
  10268 CAM@ 1 AND IF 0 ELSE REAR# THEN REAR-RAM + PHYS  DUP REAR# FORGET-ALL ;
\ Lines of red green red green .., then green blue green blue ..; two pixels are 3 bytes: upper 8 bits
\ of each, then the lowest. A cell of four pixels makes one of the 1008 x 752 shown, 30 pixels and 8 lines from the edge
3F0 CONSTANT REAR-W   2F0 CONSTANT REAR-H
: REAR-FIRST ( picture -- a ) REAR-PITCH 8 * + 2D + ;
: FIRST-TEN  ( a -- n ) DUP C@ 2 LSHIFT  SWAP 2 + C@ 2 RSHIFT 3 AND OR BLACK - ;
: SECOND-TEN ( a -- n ) DUP 1+ C@ 2 LSHIFT  SWAP 2 + C@ 6 RSHIFT OR BLACK - ;
: REAR-MEANS ( picture -- )        \ 60 x 64 cells
  REAR-FIRST  LOOK-FRESH
  3C FOR 40 FOR  DUP REAR-PITCH + SECOND-TEN  OVER SECOND-TEN  ROT DUP >R FIRST-TEN  LOOK-AT  R> 30 + NEXT
  REAR-PITCH 18 * + C00 - NEXT DROP  LOOKED-AT ;
: REAR-ADJUST ( picture -- )       \ as ADJUST
  REAR-MEANS  100 300 GREY BLUE-GAIN BALANCE  120 380 GREY 8 + RED-GAIN BALANCE
  REAR-LIGHT @ REAR-FRAME 8 - 168 MOST RELIGHT  DUP REAR-LIGHT @ = IF DROP ELSE REAR-LIGHT ! REAR-EXPOSE THEN ;
: REAR-AFRESH ( -- ) 1C0 BLUE-GAIN !  200 RED-GAIN !  -1 EYE-FRESH ! ;
\ For CELLS: 0 black, gains of red, green, blue, 1000 is 1; 8 where the curve begins, A how soon colors are full, C noise
\ and how much less in full light; 10 how much color: an IMX378's, the next newer sensor, at 4500 K (libcamera, BSD);
\ 1C least part of the difference; 20 the curve. See KINDS and FILM
30 BUFFER REAR-FILM
CREATE REAR-COLORS  1785 , -2D8 ,  -5DB , -862 ,  -91 , 19A4 ,
REAR-RAM A00000 + PHYS CONSTANT REAR-KNOWN   \ averages over time, 17A0 bytes a line; out of the VFE's reach
: REAR-FILM! ( -- )
  OURS! OURS* 1 RSHIFT DUP 3 * 2 RSHIFT PAIR REAR-FILM C + !
  200  RED-GAIN @ OURS* 4 LSHIFT PAIR REAR-FILM !  OURS @ 4 LSHIFT  BLUE-GAIN @ OURS* 4 LSHIFT PAIR REAR-FILM 4 + !
  7DFF  7 FULL-AT PAIR REAR-FILM 8 + !  REAR-COLORS REAR-FILM 10 + COLORS!
  EYE-FRESH @ IF 7FFF ELSE 1000 THEN REAR-FILM 1C + !  0 EYE-FRESH !  FILM 40 + REAR-FILM 20 + 8 MOVE ;
\ 16 cells at a time, as on a line: black, gains, less color in the dark, color, the first curve, average, the second.
\ ldp w5,w3,[x23],#8; ldp w2,w1,[x23],#8; add x1,x20,x1 .. add x3,x20,x3; add x5,x20,x5; add x4,x20,x22;
\ ldp q12,q13,[x4]; ldr q15,[x4,#32]; movi v31,#0; dup v28,v12.h[0]; dup v27,v12.h[4]; dup v29,v12.h[5];
\ mvni v26,#128,lsl #8; dup v10,v12.h[6]; dup v11,v13.h[6]; movi v14.16b,#15; mov w7,#63;
\ 1: ld3 {v0.16b-v2.16b},[x1],#48; ld3 {v3.16b-v5.16b},[x2],#48; and v6.16b,v2.16b,v14.16b; ushr v7.16b,v2.16b,#4;
\ and v8.16b,v5.16b,v14.16b; ushr v9.16b,v5.16b,#4; EIGHT to v18 v20 v22; EIGHT with ushll2 to v19 v21 v23;
\ ldp q0,q1,[x5]; ldp q2,q3,[x5,#32]; ldp q4,q5,[x5,#64]; sqsub v18,v18,v0 .. sqsub v23,v23,v5; for v16 of v18 v20 v22 v2
\ and for v17 of v19 v21 v23 v3: shadd v,a,c; shadd v,v,b; rev32 v24,v; shadd v,v,v24; rev64 v24.4s,v.4s;
\   shadd v,v,v24; sqabs v,v    how much four cells together differ; sqrdmulh v24,d,v12.h[7]; sub v24,v10,v24;
\   uqsub v,v,v24; sqshl v,v,#4; smax v,v,v11; then sqrdmulh v18,v18,v16; add v18,v18,v0 .. sqrdmulh v23,v23,v17; add v23,v23,v5;
\ stp q18,q19,[x5],#32; stp q20,q21,[x5],#32; stp q22,q23,[x5],#32; TONE v18 .. v23 with v24 v25, see PAINT-LINE;
\ sqrshrun v16.8b,v18,#7; sqrshrun2 v16.16b,v19,#7; so v17 of v20 v21, v18 of v22 v23; movi v19.16b,#255;
\ st4 {v16.16b-v19.16b},[x3],#64; subs w7,w7,#1; b.ne 1b; ldr w22,[x23],#4
\ EIGHT: ushll v16,v0.8b,#7; ushll v30,v6.8b,#3; orr v16,v16,v30; so v17 of v1 v7, v24 of v3 v8, v25 of v4 v9;
\   uhadd v17,v17,v24; for v16 v17 v25 and n 1 2 3: uqsub v,v,v28; sqrdmulh v,v,v12.h[n]; sqshl v,v,#3;
\   sqshl v30,v17,v29; sqsub v16,v16,v17; sqsub v25,v25,v17; sqrdmulh v16,v16,v30; sqrdmulh v25,v25,v30;
\   COLOR as in PAINT-LINE, of v16 v25 v17; for each: smax v,v,v31; uqsub v,v27,v; then the curve as in LEARN-LINE
\ ( reds blues to known film -- )
CODE CELLS
  28C10EE5 28C106E2 8B010281 8B020282 8B030283 8B050285 8B160284 AD40348C 3DC0088F 4F00841F 4E02059C 4E12059B
  4E16059D 6F04A41A 4E1A058A 4E1A05AB 4F00E5EE 528007E7 4CDF4020 4CDF4043 4E2E1C46 6F0C0447 4E2E1CA8 6F0C04A9
  2F0FA410 2F0BA4DE 4EBE1E10 2F0FA431 2F0BA4FE 4EBE1E31 2F0FA478 2F0BA51E 4EBE1F18 2F0FA499 2F0BA53E 4EBE1F39
  6E780631 6E7C2E10 4F5CD210 4F137610 6E7C2E31 4F6CD231 4F137631 6E7C2F39 4F7CD339 4F137739 4E7D4E3E 4E712E10
  4E712F39 6E7EB610 6E7EB739 4F4DD212 4F5DD33E 4E7E0E52 4F137652 4E710E52 4F6DD214 4F7DD33E 4E7E0E94 4F137694
  4E710E94 4F4DDA16 4F5DDB3E 4E7E0ED6 4F1376D6 4E710ED6 4E7F6652 6E722F72 4F4FD25E 6E7E8758 6E72B652 4F5FD25E
  6E7E8718 6E72B652 6E72B652 4F6FD25E 6E7E8718 6E72B652 6E72B652 4F7FD25E 4E7E2F12 4E7F6694 6E742F74 4F4FD29E
  6E7E8758 6E74B694 4F5FD29E 6E7E8718 6E74B694 6E74B694 4F6FD29E 6E7E8718 6E74B694 6E74B694 4F7FD29E 4E7E2F14
  4E7F66D6 6E762F76 4F4FD2DE 6E7E8758 6E76B6D6 4F5FD2DE 6E7E8718 6E76B6D6 6E76B6D6 4F6FD2DE 6E7E8718 6E76B6D6
  6E76B6D6 4F7FD2DE 4E7E2F16 6F0FA410 6F0BA4DE 4EBE1E10 6F0FA431 6F0BA4FE 4EBE1E31 6F0FA478 6F0BA51E 4EBE1F18
  6F0FA499 6F0BA53E 4EBE1F39 6E780631 6E7C2E10 4F5CD210 4F137610 6E7C2E31 4F6CD231 4F137631 6E7C2F39 4F7CD339
  4F137739 4E7D4E3E 4E712E10 4E712F39 6E7EB610 6E7EB739 4F4DD213 4F5DD33E 4E7E0E73 4F137673 4E710E73 4F6DD215
  4F7DD33E 4E7E0EB5 4F1376B5 4E710EB5 4F4DDA17 4F5DDB3E 4E7E0EF7 4F1376F7 4E710EF7 4E7F6673 6E732F73 4F4FD27E
  6E7E8758 6E73B673 4F5FD27E 6E7E8718 6E73B673 6E73B673 4F6FD27E 6E7E8718 6E73B673 6E73B673 4F7FD27E 4E7E2F13
  4E7F66B5 6E752F75 4F4FD2BE 6E7E8758 6E75B6B5 4F5FD2BE 6E7E8718 6E75B6B5 6E75B6B5 4F6FD2BE 6E7E8718 6E75B6B5
  6E75B6B5 4F7FD2BE 4E7E2F15 4E7F66F7 6E772F77 4F4FD2FE 6E7E8758 6E77B6F7 4F5FD2FE 6E7E8718 6E77B6F7 6E77B6F7
  4F6FD2FE 6E7E8718 6E77B6F7 6E77B6F7 4F7FD2FE 4E7E2F17 AD4004A0 AD410CA2 AD4214A4 4E602E52 4E612E73 4E622E94
  4E632EB5 4E642ED6 4E652EF7 4E760650 4E740610 6E600A18 4E780610 4EA00A18 4E780610 4E607A10 4F7CD858 6E788558
  6E782E10 4F147610 4E6B6610 4E770671 4E750631 6E600A38 4E780631 4EA00A38 4E780631 4E607A31 4F7CD878 6E788558
  6E782E31 4F147631 4E6B6631 6E70B652 4E608652 6E71B673 4E618673 6E70B694 4E628694 6E71B6B5 4E6386B5 6E70B6D6
  4E6486D6 6E71B6F7 4E6586F7 AC814CB2 AC8154B4 AC815CB6 6E72B658 6E72B719 6E798718 4F1F1712 6E73B678 6E73B719
  6E798718 4F1F1713 6E74B698 6E74B719 6E798718 4F1F1714 6E75B6B8 6E75B719 6E798718 4F1F1715 6E76B6D8 6E76B719
  6E798718 4F1F1716 6E77B6F8 6E77B719 6E798718 4F1F1717 2F098E50 6F098E70 2F098E91 6F098EB1 2F098ED2 6F098EF2
  4F07E7F3 4C9F0070 710004E7 54FFDF61 B84046F6 ;
: REAR-DEVELOP ( picture to -- )
  VECTORS-ON REAR-FILM!  SWAP REAR-FIRST SWAP  REAR-H FOR
    2DUP OVER REAR-PITCH + SWAP  REAR-H R@ - 17A0 * REAR-KNOWN + REAR-FILM CELLS
    REAR-W 4 * +  SWAP REAR-PITCH 2* + SWAP NEXT 2DROP ;

\ --- on the screen ---
: SHOW-REAR ( -- ) EYE-SHOWN REAR-W REAR-H SHOW-PICTURE ;
: REAR-WATCH ( -- )
  0 EYE-SHOWS !  BEGIN
    REAR-NEXT  EYE-SHOWS @ 3 AND 0= IF DUP REAR-ADJUST THEN  EYE-SHOWN REAR-DEVELOP SHOW-REAR
  1 EYE-SHOWS +!  EYE-ENDS? UNTIL ;
: REAR-LIVE. ( -- ) 0 REAR-ON REAR-WATCH ;
: REAR-LIVE ( -- ) ['] REAR-LIVE. REAR-THEN-OFF ;
: REAR      ( -- ) GPU-OPEN S" The GPU does not start" ?EYE  REAR-AFRESH EYE-CORNERS SIGN-CORNERS EYE-SIGN!
  ['] REAR-LIVE OWN  EYE-SAYS ;

\ --- trying it, step by step; only numbers ---
: REAR-ID.  ( -- ) CSI-ON REAR-CLOCKS REAR-WAKE REAR-ID U. ;
: REAR-ID?  ( -- ) ['] REAR-ID. REAR-THEN-OFF ;
\ The end of a line and the start of the next: after the 10th byte six more fill it up to 8, then it goes on
\ with 2. Then how many bytes are one more than that before
: REAR-RAMP. ( -- )
  -1 REAR-ON  REAR-NEXT DROP REAR-NEXT  DUP BF8 + 18 FOR COUNT U. NEXT DROP  CR
  0 SWAP C02 REAR-LINES * 1- FOR COUNT 1+ FF AND OVER C@ = IF SWAP 1+ SWAP THEN NEXT DROP U. ;
: REAR-RAMP? ( -- ) ['] REAR-RAMP. REAR-THEN-OFF ;
\ Packets, damaged heads, damaged packets; the same 8 pictures later; then the last packet's head (kind 2C, and
\ the bytes of a line), one with pixels, and what the CSID complains about
: PACKETS.  ( -- ) 8090 CAM@ U. 8094 CAM@ U. 8098 CAM@ U. CR ;
: REAR-WIRES. ( -- )
  0 REAR-ON  REAR-NEXT DROP  PACKETS.  8 FOR REAR-NEXT DROP NEXT  PACKETS.  8078 CAM@ U. 8070 CAM@ U. 8068 CAM@ U. ;
: REAR-WIRES? ( -- ) ['] REAR-WIRES. REAR-THEN-OFF ;
: PAINT     ( a -- ) DUP REAR# 4 / FOR 55555555 OVER ! 4 + NEXT DROP  REAR# FORGET-ALL ;
: EXTENT    ( a -- u )             \ how many bytes until only paint follows
  REAR# BEGIN DUP IF 1- 2DUP + C@ 55 = ELSE 0 THEN WHILE REPEAT  NIP 1+ ;
: REAR-SIZE. ( -- )                \ pictures arrive while it paints: wait for whole new ones
  0 REAR-ON  REAR-NEXT DROP  REAR-RAM PHYS PAINT  REAR-RAM REAR# + PHYS PAINT
  4 FOR REAR-NEXT DROP NEXT  REAR-NEXT EXTENT U.  REAR-NEXT EXTENT U. ;
: REAR-SIZE? ( -- ) ['] REAR-SIZE. REAR-THEN-OFF ;
: REAR-GLANCE. ( -- )              \ see .LIGHT
  REAR-AFRESH  0 EYE-LOST !  0 REAR-ON  40 FOR REAR-NEXT R@ 3 AND IF DROP ELSE REAR-ADJUST THEN NEXT
  REAR-NEXT REAR-MEANS  REAR-LIGHT @ .LIGHT ;
: REAR-GLANCE ( -- ) ['] REAR-GLANCE. REAR-THEN-OFF ;
NATIVE-OFF
0 ECHO !  REAR
