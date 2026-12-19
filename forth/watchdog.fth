\ watchdog.fth: first of the drivers in an image. A hang ends in the bootloader after 8 seconds.
\ Variables and buffers go in the dictionary from here on: the system area is too small.
0 VP !
HEX
: WDOG! ( n register -- ) F9017000 + PHYS ! ;
: GUARD ( -- ) 0 8 WDOG!  30000 10 WDOG!  40000 14 WDOG!  1 4 WDOG!  1 8 WDOG!  1 4 WDOG! ;
GUARD
