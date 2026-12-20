\ What the phone feels. Lay it down, turn it, cover the earpiece, go upstairs. A tap leaves.
INCLUDE /sys/light.fth
DECIMAL
VARIABLE HUE   VARIABLE FULL   VARIABLE LINE>   VARIABLE SHARE
: .N       ( n width -- ) \ to the right
  OVER DUP 0< 1 AND SWAP ABS BEGIN 10 / SWAP 1+ SWAP DUP 0= UNTIL DROP - 0 MAX SPACES . ;
: CELLS.   ( f -- ) IF HUE @ ATTR ! 219 ELSE 8 ATTR ! 250 THEN PUT ;
: SWINGS.  ( v -- ) \ 0 is in the middle
  17 * FULL @ / -17 MAX 17 MIN SHARE !
  35 FOR 18 R@ -  DUP 0= IF DROP 7 ATTR ! 179 PUT ELSE
    SHARE @ 0< IF SHARE @ 0 WITHIN ELSE 1 SHARE @ 1+ WITHIN THEN CELLS. THEN NEXT ;
: FILLS.   ( n -- ) SHARE !  35 FOR 35 R@ - SHARE @ < CELLS. NEXT ;
: AT-LINE  ( line -- ) DUP LINE> !  14 SWAP AT  15 ATTR ! ;
: AXIS     ( v char hue -- )
  HUE !  LINE> @ AT-LINE  7 ATTR ! EMIT  15 ATTR ! DUP 8 .N  SPACE SWINGS.  1 LINE> +! ;
: AXES     ( x y z full line -- )
  LINE> ! FULL !  >R >R  120 12 AXIS  R> 121 10 AXIS  R> 122 9 AXIS ;
: MARGIN   ( line -- ) 62 SWAP AT 15 ATTR ! ;
: ?SENSE   ( xt line -- ) \ one that does not answer only loses its line
  AT-LINE CATCH IF LINE> @ AT-LINE 12 ATTR ! ." no answer" 40 SPACES THEN ;

\ --- the last ten seconds of the tilt ---
: PLOT     ( v hue -- )
  ATTR !  5 * 1100 / 5 SWAP - 0 MAX 9 MIN  2 /MOD 19 + 77 SWAP AT  IF 220 ELSE 223 THEN PUT ;
: TRACE    ( x y z -- )
  5 FOR R@ 18 + 160 * VGA + 4 + DUP 2 + SWAP 150 MOVE  77 R@ 18 + AT 8 ATTR ! R@ 3 = IF 196 ELSE 32 THEN PUT NEXT
  9 PLOT 10 PLOT 12 PLOT ;

\ --- line by line ---
: TILT     ACCEL  >R 2DUP R@ TRACE R>  1000 2 AXES ;
: TURNS    GYRO 1000 / >R 1000 / >R 1000 / R> R>  250 6 AXES ;
VARIABLE LONG
: ROOT.    ( n -- n ) 0 BEGIN 1+ 2DUP DUP * < UNTIL 1- NIP ;
: FIELD    COMPASS 1000 / >R 1000 / >R 1000 / R> R>
  >R 2DUP DUP * SWAP DUP * + R@ DUP * + ROOT. LONG ! R>  100 10 AXES
  10 MARGIN LONG @ 3 .N ." uT in all"
  11 MARGIN LONG @ 20 70 WITHIN IF 10 ATTR ! ." as the earth's  " ELSE 14 ATTR ! ." metal or magnet" THEN ;
VARIABLE AIR   VARIABLE AIR0           \ 1/16 Pa, smoothed
: HEIGHT   PRESSURE 16 * AIR @ 0= IF DUP AIR ! DUP AIR0 ! THEN  AIR @ - 16 / AIR +!
  AIR0 @ AIR @ - 192 /  DUP 9 .N SPACE  10 FULL !  11 HUE ! SWINGS.
  14 MARGIN ." m  " AIR @ 1600 / . ." hPa " ;
: BITS     ( n -- n ) 0 SWAP BEGIN DUP WHILE 1 RSHIFT SWAP 1+ SWAP REPEAT DROP ;
: BRIGHT   DECIMAL  LIGHT DUP 10000 < DUP >R IF DUP ELSE DUP 1000 / THEN 9 .N SPACE  14 HUE !
  BITS 35 * 27 / 35 MIN FILLS.  15 MARGIN R> IF ." 1/1000 lux" ELSE ." lux       " THEN ;
: NEAR.    NEARBY IF ."  nothing at the earpiece       " ELSE 12 ATTR ! ."  SOMETHING AT THE EARPIECE    " THEN
  15 ATTR ! MAGNET 1 = IF ." magnet at the edge" THEN ;
\ The gauge lends its memory only after a second or so: we ask, go on, and look again
VARIABLE NEXT-LOOK   VARIABLE ASKED
: PEEK     ( address -- n ) GAUGE-AT ! GAUGE-READ GAUGE-CELL @ ;
: TENTHS.  ( n -- ) 10 /MOD 0 U.R ." ." 0 U.R SPACE ;
: BORROWED
  17 MARGIN  1484 PEEK DUP 8 RSHIFT 65535 AND GAUGE-MILLI . ." mV "
  24 RSHIFT  1488 PEEK 255 AND 8 LSHIFT OR GAUGE-SIGN GAUGE-MILLI . ." mA "
  16 MARGIN 1360 PEEK 16 RSHIFT 625 * 1000 / 2730 - TENTHS. ." C inside " ;
: POWER
  ASKED @ IF 16 GAUGE-REG PMI@ 1 AND IF 0 ASKED ! ['] BORROWED CATCH GAUGE-DONE THROW THEN EXIT THEN
  TICKS NEXT-LOOK @ - 0< IF EXIT THEN  5 HZ * TICKS + NEXT-LOOK !
  BATTERY-FULL DUP 9 .N SPACE  35 * 100 / 10 HUE ! FILLS.
  1 ASKED !  128 128 64 GAUGE-REG PMI-SET ;
: LABELS   PAGE  0 0 AT 112 ATTR !  ."   SENSORS" 57 SPACES ." a tap leaves  "
  11 ATTR !  2 2 AT ." tilt"  2 6 AT ." rotation"  2 10 AT ." magnetism"  2 14 AT ." air"  2 15 AT ." light"
  2 16 AT ." near"  2 17 AT ." battery"
  8 ATTR !  2 3 AT ." 1/1000 g"  2 7 AT ." degrees/s"  2 11 AT ." uT"  2 24 AT ." the last seconds of the tilt" ;
: MONITOR  0 ECHO !  LABELS  0 AIR !  0 ASKED !  TICKS NEXT-LOOK !
  BEGIN DECIMAL
    ['] TILT 2 ?SENSE  ['] TURNS 6 ?SENSE  ['] FIELD 10 ?SENSE  ['] HEIGHT 14 ?SENSE
    ['] BRIGHT 15 ?SENSE  ['] NEAR. 16 ?SENSE  ['] POWER 17 ?SENSE
  INKEY UNTIL  ASKED @ IF GAUGE-DONE THEN  7 ATTR ! PAGE ;
HEX
MONITOR
