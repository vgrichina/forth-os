\ clock.fth: the date and time. The phone starts without them: somebody has to tell, see time.fth and
\ tools/time.js. From then on the CPU's counter goes on, which never stops or wraps.
\   NOW ( -- seconds since 1970, UTC | 0 if unknown )   unsigned: good until 2106
\   .DATE                        here and now, as 2026-12-20 09:01:02 +01:00
\   60 TIME-ZONE  -480 TIME-ZONE (decimal)   minutes east of Greenwich; 0 at the start
\   TIME-FROM ( -- 0 unknown | 1 from the computer over USB | 2 from the net )
HEX
6B271A80 CONSTANT BUILT                           \ no earlier date is true; phone/build.sh puts its own here
VARIABLE ZONE   VARIABLE TIME-KIND   0 ZONE !  0 TIME-KIND !
VARIABLE TIME-S   VARIABLE TIME-MS                \ when the counter was 0: seconds since 1970 and ms
: TIME-FROM ( -- n ) TIME-KIND @ ;
: TIME-ZONE ( minutes -- ) ZONE ! ;
\ ms and seconds since power-on. x0 cntvct, x1 cntfrq / 1000, x0 / x1 is ms, all in 64 bits
: COUNTER  ( -- a u )
  ARCH @ 2 = IF S" CODE SINCE-ON B81FCEF6 D53BE040 D53BE001 52807D02 9AC20821 9AC10800 9AC20803 9B028064 B81FCEE4 2A0303F6 ;"
  ELSE S" : SINCE-ON TICKS HZ 3E8 / U/MOD NIP 3E8 U/MOD ;" THEN ;
COUNTER EVALUATE                                  \ ( -- ms seconds )
: T+       ( ms s ms s -- ms s ) ROT + >R + DUP 3E7 > IF 3E8 - R> 1+ ELSE R> THEN ;
: T-       ( ms s ms s -- ms s ) ROT SWAP - >R - DUP 0< IF 3E8 + R> 1- ELSE R> THEN ;
: IT-IS    ( ms s from -- ) \ now
  TIME-KIND !  SINCE-ON T-  TIME-S ! TIME-MS ! ;
: NOW-MS   ( -- ms s ) TIME-MS @ TIME-S @ SINCE-ON T+ ;
: NOW      ( -- s | 0 ) TIME-FROM IF NOW-MS NIP ELSE 0 THEN ;
: USB-TIME ( seconds minutes -- ) \ the computer's time and zone
  OVER BUILT U< IF 2DROP ." older than this system" CR ELSE TIME-ZONE 0 SWAP 1 IT-IS THEN ;

\ --- the calendar. Years begin in March here, so that leap days come last; four of them have 5B5 days ---
: YMD      ( days since 1970 -- y m d ) \ right until February 2100
  29F + 5B5 U/MOD 2 LSHIFT 7B0 + SWAP             ( year day )
  DUP 5B4 / OVER SWAP - 16D / DUP >R 16D * - SWAP R> + SWAP
  DUP 5 * 2 + 99 / DUP >R  99 * 2 + 5 / - 1+      ( year d ; month from March )
  R> DUP A < IF 3 + ELSE 9 - ROT 1+ ROT ROT THEN SWAP ;
: HERE-NOW ( -- second-of-day days ) NOW ZONE @ 3C * + 15180 U/MOD ;
: DIAL     ( register -- n ) \ numbered as in a PC's clock chip: 0 s, 2 min, 4 h, 7 day, 8 month, 9 year
  HERE-NOW ROT >R  R@ 7 < IF DROP R@ IF 3C / THEN  R> 4 = IF 3C / ELSE 3C MOD THEN EXIT THEN
  NIP YMD  R@ 7 = IF R> DROP NIP NIP EXIT THEN  DROP R> 8 = IF NIP ELSE DROP 64 MOD THEN ;
: .00      ( n -- ) A /MOD 30 + EMIT 30 + EMIT ;
: .DATE    ( -- )
  TIME-FROM 0= IF ." the date is not known" EXIT THEN
  14 .00 9 DIAL .00 ." -" 8 DIAL .00 ." -" 7 DIAL .00 SPACE  4 DIAL .00 ." :" 2 DIAL .00 ." :" 0 DIAL .00 SPACE
  ZONE @ ?DUP 0= IF ." UTC" EXIT THEN  DUP 0< IF ." -" NEGATE ELSE ." +" THEN 3C /MOD .00 ." :" .00 ;
