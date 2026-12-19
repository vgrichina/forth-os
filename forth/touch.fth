\ touch.fth: the touch screen, a Synaptics RMI4 chip on an I2C bus whose two
\ wires we move by hand: pin 6 is data, pin 7 the clock.

\ A pin is either pulled low by us or let go, and then a resistor pulls it up
: PIN     ( n -- a ) 10 * FD511000 PHYS + ;
: LOW     ( pin -- ) 203 SWAP PIN ! ;
: HIGH    ( pin -- ) 3 SWAP PIN ! ;
: PIN?    ( pin -- 0 | 1 ) PIN 4 + @ 1 AND ;
: RISE    7 HIGH 100 FOR 7 PIN? IF R> DROP EXIT THEN NEXT ;  \ the chip may hold it
: START   6 HIGH RISE 6 LOW 7 LOW ;
: STOP    6 LOW RISE 6 HIGH ;
: BIT!    ( f -- ) IF 6 HIGH ELSE 6 LOW THEN RISE 7 LOW ;
: BIT@    ( -- 0 | 1 ) 6 HIGH RISE 6 PIN? 7 LOW ;
: BYTE!   ( c -- ok? ) 8 FOR DUP 80 AND BIT! 2* NEXT DROP BIT@ 0= ;
: BYTE@   ( last? -- c ) 0 8 FOR 2* BIT@ + NEXT SWAP BIT! ;

: CHIP    ( register -- ok? ) START 40 BYTE! IF BYTE! ELSE DROP 0 THEN ;
: CHIP!   ( c register -- ) CHIP IF BYTE! THEN DROP STOP ;
: CHIP@   ( a n register -- ok? )
  CHIP IF START 41 BYTE! ELSE 0 THEN 0= IF 2DROP STOP 0 EXIT THEN
  FOR R@ 1 = BYTE@ OVER C! 1+ NEXT DROP STOP -1 ;
: CALM    0 6 PIN 4 + ! 0 7 PIN 4 + !  6 HIGH 7 HIGH  80 E CHIP! ;  \ E: we are set up

\ Two fingers of 8 bytes: state (0 = up), x, y, strength, width, height, where x
\ goes up from the bottom and y to the right as the phone is held
CREATE FINGERS 10 ALLOT
: LOOK    ( -- ok? ) FINGERS 10 6 CHIP@ ;
VARIABLE LOOKING  ' LOOK LOOKING !     \ a test puts its own word here
VARIABLE TAPS                          \ word ( -- event | 0 ), see keys.fth
