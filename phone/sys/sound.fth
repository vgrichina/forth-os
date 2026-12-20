\ sound.fth: the PC's sound card as sys/mod.fth expects it, on the phone: made from
\ sound64.fth and mix64.fth, which are in the boot image.
HEX
: PIECES-TAKEN ( -- n ) PCM-LEFT DROP PLAYED @ ;
: PIECES-SENT  ( -- n ) QUEUED @ ;
4000 BUFFER SLOT                   \ one tick of sound, mono
80 BUFFER ENDS                     \ for each of the last 32 ticks, what PIECES-SENT was after it
VARIABLE QHEAD   VARIABLE NABM     \ the next tick; is there sound?
: SOUND-INIT ( -- f )
  ENDS 80 ERASE  0 QHEAD !
  SOUND-ON IF BB80 1 PCM-ON ELSE 0 THEN DUP NABM ! ;
: QUEUED   ( -- n ) PIECES-TAKEN 0 20 FOR OVER R@ 1- 4 * ENDS + @ < IF 1+ THEN NEXT NIP ;
: PLAYED   ( -- i ) QHEAD @ QUEUED 1 MAX - 1F AND ;
: SUBMIT   ( frames -- )
  2* SLOT SWAP PCM  PIECES-SENT QHEAD @ 4 * ENDS + !  QHEAD @ 1+ 1F AND QHEAD ! ;
: PCM-STOP ;                       \ what is queued, an eighth of a second, plays on
: ZERO     ( a cells -- ) 4 * ERASE ;
: BMOVE    ( from to u -- ) MOVE ;

\ --- the rest of the PC ---
: SPK      ( n -- ) DROP ;         \ there is no PC speaker
DECIMAL
