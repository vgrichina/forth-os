\ sound.fth: the PC's sound card as sys/mod.fth expects it, in a page: made from pcm.fth. A tick of
\ sound is one piece, and the last 20 (hex) are remembered, as the screen shows what is being heard.
HEX
4000 BUFFER SLOT                   \ one tick of sound
80 BUFFER ENDS                     \ for each of the last 20 ticks, what SOUND-IN was after it
VARIABLE QHEAD   VARIABLE NABM     \ the next tick; is there sound?
: SOUND-INIT ( -- f ) BB80 2 PCM-ON  F000 PCM-AHEAD !  ENDS 80 ERASE  0 QHEAD !  DUP NABM ! ;
: QUEUED   ( -- n ) SOUND-IN 4 + @ 0 20 FOR OVER R@ 1- 4 * ENDS + @ < IF 1+ THEN NEXT NIP ;
: PLAYED   ( -- i ) QHEAD @ QUEUED 1 MAX - 1F AND ;
: SUBMIT   ( frames -- ) 4 * SLOT SWAP PCM  SOUND-IN @ QHEAD @ 4 * ENDS + !  QHEAD @ 1+ 1F AND QHEAD ! ;
: PCM-STOP ;                       \ what is queued, an eighth of a second, plays on
: ZERO     ( a cells -- ) 0 FILLC ;
: BMOVE    ( from to u -- ) MOVE ;
: MIX      MIX-STEREO ;
: SPK      ( n -- ) DROP ;
DECIMAL
