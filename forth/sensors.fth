\ sensors.fth: accelerometer, gyroscope, compass, light, proximity, pressure. They hang
\ on a small computer of their own, an STM32 that runs Google's "nanohub" from its own
\ flash. We only talk to it: 4 wires of SPI that we move by hand, a line that wakes it
\ and one on which it answers. Needs rpm.fth for its power and touch.fth for PIN.
\     ACCEL . . .      z y x in thousandths of g       BALL    a ball that rolls
\ Axes, as in Android, with the phone upright: x to the right, y to the top, z out of
\ the screen. At rest the axis that points up shows +1 g. As we hold it, top to the
\ left, x is up and y is to the left.

\ --- pins: levels in bit 1 of the second register ---
29 CONSTANT HUB-MOSI   2A CONSTANT HUB-MISO   2B CONSTANT HUB-CS     2C CONSTANT HUB-CLK
3B CONSTANT HUB-RUN    3C CONSTANT HUB-BOOT   41 CONSTANT HUB-WAKE   42 CONSTANT HUB-IRQ
: PIN!    ( f pin -- ) PIN 4 + SWAP IF 2 ELSE 0 THEN SWAP ! ;
: OUTPUT  ( f pin -- ) DUP >R PIN! 200 R> PIN ! ;
: HUB-CALLS?  ( -- f ) HUB-IRQ PIN 4 + @ 1 AND 0= ;   \ low: it is awake, or has news
: US      ( n -- ) 14 * TICKS BEGIN 2DUP TICKS SWAP - U< UNTIL 2DROP ;

\ One byte each way, high bit first; read while the clock is high. Pins 29, 2C, 2A
\ movz w1,#1294; movk w1,#FD51,lsl #16; mov w2,#8; mov w4,#2; 1: lsr w3,w22,#6;
\ and w3,w3,#2; str w3,[x1]; str w4,[x1,#30]; ldr w3,[x1,#10]; and w3,w3,#1;
\ str wzr,[x1,#30]; orr w22,w3,w22,lsl #1; subs w2,w2,#1; b.ne 1b; and w22,w22,#FF   ( c -- c )
CODE HUB-BYTE 52825281 72BFAA21 52800102 52800044 53067EC3 121F0063 B9000023 B9003024 B9401023 12000063 B900303F 2A160476 71000442 54FFFEE1 12001ED6 ;

\ --- packets: 31, number 4, command 4, length 1, data, check sum 4 ---
CREATE CRCS 0 , 04C11DB7 , 09823B6E , 0D4326D9 , 130476DC , 17C56B6B , 1A864DB2 , 1E475005 ,
  2608EDB8 , 22C9F00F , 2F8AD6D6 , 2B4BCB61 , 350C9B64 , 31CD86D3 , 3C8EA00A , 384FBDBD ,
: CRC     ( a n -- crc ) \ by cells, the last one filled up with zeros
  >R -1 SWAP BEGIN R@ 0 > WHILE
    DUP @  R@ 4 < IF 1 R@ 8 * LSHIFT 1- AND THEN  ROT XOR
    8 FOR DUP 1C RSHIFT 4 * CRCS + @ SWAP 4 LSHIFT XOR NEXT
  SWAP 4 + R> 4 - >R REPEAT R> 2DROP ;
10D CONSTANT HUB#                  \ it always takes this many bytes, the longest packet
CREATE HUB-OUT 110 ALLOT   CREATE HUB-IN 110 ALLOT
HUB-IN A + CONSTANT HUB-DATA       \ of the answer
: UNALIGNED! ( n a -- ) 4 FOR 2DUP C! 1+ SWAP 8 RSHIFT SWAP NEXT 2DROP ;
: UNALIGNED@ ( a -- n ) 0 4 FOR OVER R@ 1- + C@ SWAP 8 LSHIFT OR NEXT NIP ;
VARIABLE HUB-SEQ
: PACK    ( a n command -- )
  HUB-OUT 110 ERASE  31 HUB-OUT C!  1 HUB-SEQ +!  HUB-SEQ @ HUB-OUT 1+ UNALIGNED!
  HUB-OUT 5 + UNALIGNED!  DUP HUB-OUT 9 + C!  DUP >R HUB-OUT A + SWAP MOVE
  HUB-OUT R@ A + CRC  HUB-OUT R> A + + DUP >R UNALIGNED!
  R> 4 + HUB-OUT HUB# + OVER - FOR FF OVER C! 1+ NEXT DROP ;
: HUB-READ ( a n -- ) FOR FF HUB-BYTE OVER C! 1+ NEXT DROP ;
: PACKET? ( ms -- n | -1 ) \ waits for a packet; n: length of its data
  4B00 * TICKS >R BEGIN FF HUB-BYTE 31 = 0= WHILE
    DUP TICKS R@ - U< IF R> 2DROP -1 EXIT THEN REPEAT R> 2DROP
  31 HUB-IN C!  HUB-IN 1+ 9 HUB-READ  HUB-IN 9 + C@ DUP HUB-DATA SWAP 4 + HUB-READ
  HUB-IN OVER A + CRC  OVER HUB-DATA + UNALIGNED@ = 0= IF DROP -1 THEN ;
: ANSWERS? ( n -- n | -1 ) \ is it for our packet, and no refusal?
  DUP 0< 0= IF HUB-IN 1+ UNALIGNED@ HUB-SEQ @ =  HUB-IN 5 + UNALIGNED@ 1 3 WITHIN 0= AND
    0= IF DROP -1 THEN THEN ;
: HUB-TRY ( -- n | -1 )
  0 HUB-WAKE PIN!  64 US  TICKS BEGIN HUB-CALLS? 0= IF TICKS OVER - HZ U< ELSE 0 THEN WHILE REPEAT DROP
  0 HUB-CS PIN! 1E US  HUB-OUT HUB# FOR COUNT HUB-BYTE DROP NEXT DROP
  A PACKET? ANSWERS?
  DUP 0< 0= IF HUB-IN 5 + UNALIGNED@ 0= IF DROP 46 PACKET? ANSWERS? THEN THEN  \ after an ACK
  1 HUB-WAKE PIN!  1 HUB-CS PIN! 64 US ;
VARIABLE HUB-FAILS
: HUB-ASK ( a n command -- n | -1 ) \ the answer is at HUB-DATA
  PACK  A FOR HUB-TRY DUP 0< 0= IF R> DROP EXIT THEN DROP  1 HUB-FAILS +!  2 MS NEXT -1 ;

\ --- power and start, as the stock kernel does it ---
\ BOOT stays low: high, the hub would start in its flash loader instead.
4CHARS lsmd CONSTANT LSMD'         \ mode of an LDO, 1: normal
: NO-HUB  ( a u -- ) ERROR-HOOK ;
: HUB-RAIL ( uV id -- ) >R  LDOA R@ REG-ON  LDOA R> RPM[ 1 LSMD' RPM, ]RPM  AND 0= IF
  S" no power for the sensors" NO-HUB THEN ;
: HUB-POWER ( -- ) \ LDO 18 for the sensors, LDO 19 and switch 2 for the hub
  15146 PMIC@ 15246 PMIC@ AND 18146 PMIC@ AND 80 AND IF EXIT THEN
  2DC6C0 12 HUB-RAIL  1B7740 13 HUB-RAIL
  VSA 2 SWITCH-ON 0= IF S" no power for the hub" NO-HUB THEN  A MS ;
CREATE HUB-VERSION 0 , 0 , 0 ,     \ 2 bytes each: hardware type, version, loader, system; 4: variant
VARIABLE HUB-READY
VARIABLE WATCHED                   \ bit n: sensor n is on
CREATE NEWS 2 ,                    \ the line shall also tell of plain samples
: HUB-ON  ( -- )
  HUB-POWER  0 HUB-BOOT OUTPUT 0 HUB-RUN OUTPUT  1 HUB-CS OUTPUT 1 HUB-WAKE OUTPUT
  0 HUB-MOSI OUTPUT 0 HUB-CLK OUTPUT  340 HUB-MOSI PIN ! 340 HUB-CLK PIN !
  0 HUB-MISO PIN !  3 HUB-IRQ PIN !  1 MS  1 HUB-RUN PIN!  2EE MS  0 HUB-SEQ ! 0 WATCHED !
  0 0 1000 HUB-ASK C = 0= IF S" the sensor hub is silent" NO-HUB THEN
  HUB-DATA HUB-VERSION C MOVE  NEWS 1 1082 HUB-ASK DROP  1 HUB-READY ! ;

\ --- numbers: the hub sends floats, we like integers ---
: >>64    ( lo hi n -- n )
  DUP 1 < IF 2DROP EXIT THEN
  DUP 20 < IF 2DUP 20 SWAP - LSHIFT >R NIP RSHIFT R> OR EXIT THEN
  20 - DUP 1F > IF 2DROP DROP 0 ELSE RSHIFT NIP THEN ;
: F>FIX   ( float m -- n ) \ times m / 1000
  OVER 17 RSHIFT FF AND ?DUP 0= IF 2DROP 0 EXIT THEN
  A2 SWAP - >R  OVER 7FFFFF AND 800000 OR UM* R> >>64  SWAP 0< IF NEGATE THEN ;
: S16@    ( a -- n ) DUP C@ SWAP 1+ C@ 8 LSHIFT OR DUP 7FFF > IF 10000 - THEN ;

\ Kinds of sensors: number, samples in 1024 seconds (FFFFFF01: when it changes), factor
CREATE KINDS
  1 , C800 , 65F8C ,               \ acceleration, 50 a second; m/s2 to 1/1000 g
  6 , C800 , DFCFC79 ,             \ rotation: rad/s to 1/1000 degree/s
  8 , C800 , 3E8000 ,              \ magnetic field: uT to nT
  A , 2800 , 64000 ,               \ pressure: hPa to Pa
  B , 1400 , 3E8000 ,              \ temperature in the pressure sensor: 1/1000 degree C
  C , 1400 , 3E8000 ,              \ light: 1/1000 lux
  D , 1400 , A000 ,                \ proximity: cm to mm; it only knows near, 0, and far
  1C , FFFFFF01 , 0 ,              \ which way up: a small number
  1D , FFFFFF01 , 0 ,              \ magnet at the edge, as in a cover
  0 ,
: KIND    ( type -- a | 0 ) >R KINDS BEGIN DUP @ WHILE
    DUP @ R@ = IF R> DROP EXIT THEN C + REPEAT DROP R> DROP 0 ;
CREATE READINGS 400 ALLOT  READINGS 400 ERASE    \ per type x, y, z, how many so far
: READING ( type -- a ) 3F AND 10 * READINGS + ;

\ --- events: type + 200, time 8, then samples: 4 bytes of time (in the first one how
\ many there are), 1 or 3 values. Several events may come in a packet. ---
VARIABLE SAMPLES   VARIABLE BIASED   VARIABLE SENSOR
: 3AXES?  ( type -- f ) DUP 20 < IF 1 SWAP LSHIFT 3E4142 AND ELSE DROP 0 THEN ;
: SHORT?    ( type -- type | 0 ) DUP 20 = OVER 3B = OR AND ;
: SIZE    ( type -- n ) DUP SHORT? IF DROP A ELSE 3AXES? IF 10 ELSE 8 THEN THEN ;
: FLOATS  ( a type n -- ) \ converts n values
  >R DUP KIND DUP IF 8 + @ THEN SWAP READING R> FOR  ( a m r )
    >R OVER UNALIGNED@ OVER DUP IF F>FIX ELSE DROP THEN R@ !
  SWAP 4 + SWAP R> 4 + NEXT 2DROP DROP ;
: SHORTS  ( a m type -- ) \ 3 integers of 16 bits, times m / 100
  READING 3 FOR  >R OVER S16@ OVER * 100 / R@ !  SWAP 2 + SWAP R> 4 + NEXT 2DROP DROP ;
: TAKE-SAMPLE  ( a type -- ) \ raw acceleration is 2048 to a g, raw magnetism 16 to a uT
  DUP 20 = IF DROP 7D 1 DUP >R SHORTS ELSE DUP 3B = IF DROP 3E80 8 DUP >R SHORTS ELSE
    DUP >R DUP 3AXES? IF 3 ELSE 1 THEN FLOATS THEN THEN
  1 R> READING C + +! ;
: DIGEST  ( a n -- )
  OVER + >R BEGIN DUP 10 + R@ > 0= WHILE
    DUP UNALIGNED@ 200 - DUP SENSOR !  1 80 WITHIN 0= IF DROP R> DROP EXIT THEN
    DUP E + C@ DUP 2 AND IF 2 RSHIFT ELSE DROP -1 THEN BIASED !  \ one is no sample
    C + DUP C@ DUP SAMPLES !  0= IF 4 + THEN
    0 BEGIN DUP SAMPLES @ < WHILE
      DUP BIASED @ = 0= IF OVER 4 + SENSOR @ TAKE-SAMPLE THEN
    1+ SWAP SENSOR @ SIZE + SWAP REPEAT DROP
  REPEAT DROP R> DROP ;
CREATE HUB-TIME 0 , 0 ,
: HUB-POLL ( -- f ) \ fetches what there is; false if nothing
  HUB-CALLS? 0= IF 0 EXIT THEN  TICKS 34 UM* HUB-TIME 4 + ! HUB-TIME !
  HUB-TIME 8 1090 HUB-ASK DUP 1 < IF DROP 0 EXIT THEN  HUB-DATA SWAP DIGEST -1 ;

\ --- for everybody ---
CREATE HUB-SET 300 , 0 , 0 , 0 , 0 ,     \ event, delay 8, rate, type and what to do
: SENSOR! ( on? type -- )
  DUP KIND 4 + @ HUB-SET C + !  2DUP SWAP 100 * OR HUB-SET 10 + !
  HUB-SET 14 1091 HUB-ASK 1 = HUB-DATA C@ AND 0= IF S" the hub refuses" NO-HUB THEN
  1 SWAP LSHIFT WATCHED @ OVER -1 XOR AND  ROT ROT SWAP IF OR ELSE DROP THEN WATCHED ! ;
: SENSE-ON   ( type -- ) \ switches it on, once
  HUB-READY @ 0= IF HUB-ON THEN
  1 OVER LSHIFT WATCHED @ AND 0= IF 1 OVER SENSOR! THEN DROP ;
: SENSE   ( type -- a ) \ the latest values; waits for the first
  DUP SENSE-ON
  TICKS BEGIN BEGIN HUB-POLL 0= UNTIL
    OVER READING C + @ 0= IF TICKS OVER - 2 SECONDS U< ELSE 0 THEN WHILE REPEAT DROP
  READING DUP C + @ 0= IF S" no reading" NO-HUB THEN ;
: 3@      ( a -- x y z ) DUP @ SWAP 4 + DUP @ SWAP 4 + @ ;
: ACCEL   ( -- x y z ) 1 SENSE 3@ ;      \ 1/1000 g
CREATE GYRO-ZERO 0 , 0 , 0 ,       \ what it shows while nothing turns: some degrees a second
: GYRO    ( -- x y z ) \ 1/1000 degree a second
  6 SENSE  GYRO-ZERO 3 FOR OVER @ OVER @ - ROT 4 + ROT 4 + NEXT 2DROP ;
: SENSE-NEW   ( type -- a ) \ waits for a new sample
  DUP SENSE C + @ SWAP BEGIN 2DUP SENSE C + @ = 0= UNTIL NIP READING ;
: AT-REST ( -- ) \ leave the phone alone for a second: finds GYRO-ZERO
  0 0 0 40 FOR 6 SENSE-NEW 3@ >R >R >R ROT R> + ROT R> + ROT R> + NEXT
  40 / GYRO-ZERO 8 + !  40 / GYRO-ZERO 4 + !  40 / GYRO-ZERO ! ;
: COMPASS ( -- x y z ) 8 SENSE 3@ ;      \ nT
: PRESSURE ( -- n ) A SENSE @ ;          \ Pa
: WARMTH  ( -- n ) B SENSE @ ;           \ 1/1000 degree C, inside the phone
: LIGHT   ( -- n ) C SENSE @ ;           \ 1/1000 lux
: NEARBY  ( -- n ) D SENSE @ ;           \ mm: 0 something is at the earpiece, 32 nothing
\ Which way up, as the hub sees it: 0 upright, 1 top to the left, 2 upside down, 3 top to
\ the right; -1 until it was held up once. Lying flat changes nothing.
: LAST    ( type -- n | -1 ) \ for those that speak only when something changes
  DUP SENSE-ON BEGIN HUB-POLL 0= UNTIL  READING DUP C + @ IF @ ELSE DROP -1 THEN ;
: FACING  ( -- n ) 1C LAST ;
: MAGNET  ( -- n ) 1D LAST ;             \ the switch for covers with a magnet
: .SENSORS
  DECIMAL CR ." acceleration " ACCEL ROT . SWAP . .  ." mg" CR
  ." rotation " GYRO ROT . SWAP . .  ." mdeg/s" CR  ." field " COMPASS ROT . SWAP . . ." nT" CR
  ." pressure " PRESSURE . ." Pa" CR  ." inside " WARMTH . ." mC" CR
  ." light " LIGHT . ." mlx" CR  ." proximity " NEARBY . ." mm" CR HEX ;

\ --- BALL rolls to where the screen is low; green while it lies level. A key ends it ---
\ Positions are as we hold the phone: across 0..77F, down 0..437.
50 CONSTANT ROUND                  \ half of its size
: BALL-LINE    ( across down n rgb -- ) \ n pixels downwards; a pixel is 3 bytes
  >R >R  437 SWAP - R@ - 1+ 3 * SWAP STRIDE @ * + FB @ +  R> R> SWAP 1- FOR
    2DUP SWAP ! SWAP 3 + SWAP NEXT  3 FOR 2DUP SWAP C! 8 RSHIFT SWAP 1+ SWAP NEXT 2DROP ;
: SQ-ROOT    ( n -- n ) 0 BEGIN 1+ 2DUP DUP * < UNTIL 1- NIP ;
CREATE CURVE ROUND 8 * ALLOT       \ half its height at each step across
: CURVES  ROUND 2* FOR ROUND DUP * R@ ROUND - DUP * - SQ-ROOT 1 MAX  R@ 1- 4 * CURVE + ! NEXT ;
CURVES
VARIABLE INK
: SLICE   ( across down i -- )
  DUP 4 * CURVE + @ >R  ROT + ROUND -  SWAP R@ -  R> 2* INK @ BALL-LINE ;
: DISC    ( across down rgb -- ) INK ! ROUND 2* FOR 2DUP R@ 1- SLICE NEXT 2DROP ;
CREATE ACROSS 0 , 0 ,   CREATE DOWN 0 , 0 ,      \ where, how fast; in 1/256 pixel
: ROLL    ( pull lo hi a -- ) \ one step of one direction, with friction and walls
  >R ROT 3 * 4 / R@ 4 + @ + DUP 40 / - R@ 4 + !  R@ 4 + @ R@ +!
  2DUP R@ @ MIN MAX  DUP R@ @ = 0= IF R@ 4 + @ NEGATE 3 * 4 / R@ 4 + ! THEN
  R> ! 2DROP ;
: BALL-AT   ( -- across down ) ACROSS @ 8 RSHIFT DOWN @ 8 RSHIFT ;
: SMALL?  ( n -- f ) ABS 1E < ;
: .TILT   ( x y z -- ) \ x is up, y left, z towards you, in 1/1000 g
  2 0 AT DECIMAL ." x " ROT . ."  y " SWAP . ."  z " . ."  facing " FACING . 6 SPACES HEX ;
: BALL-STEP    ( x y -- ) \ one step, 30 a second
  BEGIN SENDING? WHILE REPEAT  1 BUSY !  BALL-AT 0 DISC
  DUP ROUND 8 LSHIFT 780 ROUND - 8 LSHIFT ACROSS ROLL
  OVER ROUND 2B + 8 LSHIFT 438 ROUND - 8 LSHIFT DOWN ROLL
  SMALL? SWAP SMALL? AND IF 00C040 ELSE E08020 THEN >R BALL-AT R> DISC  SEND 0 BUSY ! ;
: CENTER  3C000 ACROSS ! 21C00 DOWN !  0 ACROSS 4 + ! 0 DOWN 4 + ! ;
: BALL    ( -- ) CENTER PAGE
  0 BEGIN 1+  1 SENSE-NEW 3@ DROP BALL-STEP  DUP 1F AND 0= IF ACCEL .TILT THEN  INKEY UNTIL DROP
  BEGIN SENDING? WHILE REPEAT BALL-AT 0 DISC PAGE ;
