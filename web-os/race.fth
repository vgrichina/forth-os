\ A Mandelbrot set by one core, then by all, see demos/race.fth. Each core is a Worker. A key ends it.
INCLUDE /sys/race.fth
HEX
: RACING   ( -- )
  0 ECHO !  PAGE ." By one core, then by all:" CR  CC0 LINE-BYTES !  FB @ PICTURE !  64 MS FRAME
  3 FOR R@ CORE-ON DROP NEXT  RACE  SEND  BEGIN INKEY UNTIL  PAGE ;
RACING
