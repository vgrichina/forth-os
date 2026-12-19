\ show.fth: what the phone does at the start, and a demo.
: STRAY   1 50000000 PHYS ! ;
: BARS    10 FOR R@ 1- 10 * ATTR ! 4 SPACES NEXT 7 ATTR ! CR ;
: ABOUT
  ." RAM base " ORIGIN U. ." screen " FB @ ORIGIN + U. ." stride " STRIDE @ U.
  ." bytes " BYTES @ U. CR
  ." power chip type " 804 PMIC@ . ." note " 88F PMIC@ . ." reset " 85A PMIC@ . 85B PMIC@ . CR ;
: SHOW    \ until a key comes over USB
  PAGE BARS  ." A stray write: " ['] STRAY CATCH DROP CR
  0 STALE ! TICKS BEGIN DUP TICKS SWAP - 1 SECONDS U< 0= UNTIL DROP
  ." Timer ticks in a busy second: " STALE @ . CR
  BEGIN
    0 8 AT BUTTONS @ DUP 2 AND IF ." VOLUME UP " ELSE A SPACES THEN
    4 AND IF ." VOLUME DOWN" ELSE B SPACES THEN
  INKEY UNTIL CR ;
: .USB    HEX ." USB " C120 U@ U. ." state " C70C U@ U. ." linked " LINKED @ . ." open " OPEN @ . CR DECIMAL ;
: MAIN
  F ATTR !  PLATFORM TYPE 7 ATTR ! CR  ABOUT
  ." USB clocks " 3C4 GCC + @ U. 3C8 GCC + @ U. 3D0 GCC + @ U. 3FC GCC + @ U.
  64 MS FRAME                       \ seen even if the next step hangs
  CLOCKS PLUG CR .USB
  ." Power button: restart. So does a minute without a computer on USB." CR CR
  QUIT ;
0 VP !  0 STATE !  MAIN
