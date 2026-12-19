\ buzz.fth: the vibration motor of the Nexus 5X: `50 BUZZ` for 50 hex ms.
\ The second power chip drives it all by itself. From Linux's qpnp-haptic.c and the settings
\ in msm8992-bullhead-misc.dtsi: 1.8 V, 400 mA, a sine of 230 Hz.
HEX
: MOTOR@  ( register -- n ) 3C000 + PMIC@ ;
: MOTOR!  ( n register -- ) 3C000 + PMIC! ;
: MOTOR-SET ( bits mask register -- ) >R -1 XOR R@ MOTOR@ AND OR R> MOTOR! ;
: MOTOR-OFF ( -- )                \ until it is
  BEGIN 0 80 70 MOTOR-SET  0 80 46 MOTOR-SET  46 MOTOR@ 80 AND 0= UNTIL ;
: MOTOR-TUNES ( 0|80 -- )        \ let it follow the motor's own frequency, or not
  A5 D0 MOTOR!  80 E3 MOTOR-SET ;
: MOTOR-READY ( -- )
  MOTOR-OFF  0 1 4C MOTOR-SET  24 7F 4F MOTOR-SET  0 30 4E MOTOR-SET \ kind, how it finds its frequency, plain on and off
  1E 3E 51 MOTOR-SET  0 1 52 MOTOR-SET  1 7 53 MOTOR-SET             \ 1.8 V, 400 mA, when it is a short circuit
  1 3 56 MOTOR-SET  1 3 58 MOTOR-SET  0 1 4D MOTOR-SET               \ 505 kHz makes a sine
  65 54 MOTOR!  3 F 55 MOTOR-SET  1 1 48 MOTOR-SET  FF 5C MOTOR! ;   \ 4345 us a turn; brakes at the end
: MOTOR-ON ( -- )                \ MOTOR-TUNES 14 ms later, and do not forget MOTOR-OFF
  MOTOR-READY  51 MOTOR@ 3E AND 1E = 0= IF S" the motor's voltage" ERROR THEN
  0 MOTOR-TUNES  80 80 46 MOTOR-SET  80 80 70 MOTOR-SET ;
: BUZZ    ( ms -- )              \ a second at most
  3E8 MIN 14 MAX  MOTOR-ON  14 MS  80 MOTOR-TUNES  14 - ?DUP IF MS THEN  MOTOR-OFF ;
