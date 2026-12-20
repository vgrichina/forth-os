\ mic.fth: Nexus 5X: the microphones, for tests: does our own sound come out of the speaker?
\     SOUND-ON .   3 MIC-ON .   1F4 RECORD .   0 1F4 LEVEL . .   370 0 1F4 STRENGTH .   MIC-OFF
\ Android hears calls with 1, and with 3 when the speaker is on. Needs sound64.fth.
\ The phone lies where people talk. So: record only while a test runs, 5 seconds at most;
\ the samples stay in memory, and out go only numbers that cannot hold speech: LEVEL, and
\ STRENGTH at the frequencies of our own tones. MIC-OFF overwrites what was recorded,
\ switches the microphone off and looks whether it is.
HEX
VARIABLE MIC                       \ 0 or 2: the registers of each are a step apart
: BIAS    ( register -- register ) MIC @ 6 * + ;
: DEC     ( register -- register ) MIC @ 8 * + ;
: MIC-BIT ( -- mask ) 1 MIC @ LSHIFT ;
: MIC-POWER ( -- )                 \ 3 V inside, from that 1.8 V for the microphone, as stock
  6D 110 CDC-MUST  80 80 110 CDC-SET  1 MS
  60 129 BIAS CDC-MUST  MIC @ 20 * 16 OR 7E 12B BIAS CDC-SET  24 12C BIAS CDC!
  80 80 128 BIAS CDC-SET  80 80 12B BIAS CDC-SET  5 MS
  0 MIC @ IF E 4B ELSE E0 4A THEN CDC-SET  MIC @ 1 MAX DUP 4A CDC-SET ; \ its clock: 4.8 MHz
: MIC-PATH ( -- )                  \ one bit at 4.8 MHz to 16 at 48 kHz, 0 dB, to the bus
  1 1 222 DEC CDC-SET  MIC-BIT DUP 302 CDC-SET  0 MIC-BIT 302 CDC-SET
  11 31 223 DEC CDC-SET  1 3 MIC @ 2* DUP >R LSHIFT SWAP R> LSHIFT SWAP 393 CDC-SET
  4 4 30C CDC-SET  MIC-BIT DUP 30A CDC-SET
  0 8 223 DEC CDC-SET  0 221 DEC CDC!  0 1 222 DEC CDC-SET  48 MIC @ + 3A9 CDC! ;

\ --- over the bus, channel 86, from the codec's output 7 (port 6) to the ADSP ---
86 CONSTANT MIC-CH   4001 CONSTANT MIC-PORT
: MIC-LINK ( -- ok? )
  MIC-CH MIC-PORT AFE-ON 0= IF 0 EXIT THEN
  40 32 PORTS @ PART!  40 118 PORTS @ PART!  0 119 PORTS @ PART!  5 56 PORTS @ PART!
  FF 2 2C SL[ CODEC @ SL, 6 SL, MIC-CH SL, TID, ]SL-OK IF MIC-CH CH-ON ELSE 0 THEN ;
VARIABLE MIC-LIVE
: MIC-ON  ( 1|3 -- ok? )
  1- 2 AND MIC !  SOUND-LIVE @ 0= IF ." SOUND-ON first " 0 EXIT THEN
  MIC-LIVE @ IF ." MIC-OFF first " 0 EXIT THEN
  -1 MIC-LIVE !  MIC-POWER MIC-PATH MIC-LINK
  12C MS  0 30 223 DEC CDC-SET ;   \ it has settled: let pass what is above 4 Hz, not 150

\ --- recording: pieces of memory that the ADSP fills ---
HEAP 100000 + CONSTANT HEARD       \ physical
75300 CONSTANT HEARD#   8000 CONSTANT CATCH#     \ 5 seconds; a third of one
VARIABLE HEARD-ID   VARIABLE HEARER   VARIABLE CATCHES   VARIABLE MIC-COPP  -1 MIC-COPP !
: ASM-IN[ ( opcode -- ) >R 7 201 R> APR[ ;       \ session 2, stream 1
: MIC-STREAM ( -- ok? )
  10DB4 ASM-IN[ 0 A, 0 A, 10C68 A, 10DA5 A, 10 AH, 0 AH, ]APR DUP HEARER ! 0= IF 0 EXIT THEN
  8 0 10325 APR[ 1 A, 1 A, 2 AH, 1 AH, MIC-COPP @ AH, 0 AH, ]APR 0= IF 0 EXIT THEN
  10C10 ASM-IN[ 10DA3 A, 1C A, 0 A, 14 A, 1 AH, 10 AH, BB80 A, 1 AH, 0 AH, 3 A, 0 A, ]APR ;
: CATCHER ( a u n -- ) >R SWAP 10DAC ASM-IN[ A, 0 A, HEARD-ID @ A, A, R> A, ]SEND ;
: DEAF    ( -- )
  HEARER @ IF 0 HEARER ! 10BCD ASM-IN[ ]APR DROP THEN
  HEARD-ID @ UNMAP 0 HEARD-ID !  MIC-COPP @ COPP-OFF -1 MIC-COPP ! ;
: LISTEN  ( ms -- ok? )            \ starts; LISTENED waits for the end
  MIC-LIVE @ 0= IF DROP 0 EXIT THEN
  DEAF  0 CAUGHT !  0 CATCHES !  2 MIC-PORT COPP-ON MIC-COPP !  HEARD 80000 MAP HEARD-ID !
  MIC-COPP @ 0< HEARD-ID @ 0= OR IF DROP DEAF 0 EXIT THEN
  MIC-STREAM 0= IF DROP DEAF 0 EXIT THEN
  60 * HEARD# MIN HEARD SWAP BEGIN DUP WHILE ( a u )
    2DUP CATCH# MIN CATCHES @ CATCHER  1 CATCHES +!
    DUP CATCH# MIN DUP >R - SWAP R> + SWAP REPEAT 2DROP
  10DAA ASM-IN[ 0 A, 0 A, 0 A, ]APR ;
: ALL-CAUGHT? ( -- f ) AUDIO-GET DROP CAUGHT @ CATCHES @ = ;
: LISTENED ( -- ok? ) 3 FOR ['] ALL-CAUGHT? DSP-WAIT DROP NEXT  ALL-CAUGHT? DEAF ;
: RECORD  ( ms -- ok? ) LISTEN IF LISTENED ELSE 0 THEN ;
: MIC-OFF ( -- )
  DEAF  HEARD PHYS 80000 ERASE DSB  MIC-LIVE @ 0= IF EXIT THEN
  1 1 222 DEC CDC-SET  MIC-CH CH-OFF  MIC-PORT AFE-OFF  0 3A9 CDC!
  0 MIC-BIT 30A CDC-SET  8 8 223 DEC CDC-SET
  0 3 4A CDC-SET  0 80 12B BIAS CDC-SET  0 80 128 BIAS CDC-SET  0 80 110 CDC-SET
  4A CDC@ 3 AND  12B BIAS CDC@ 80 AND OR  30A CDC@ OR IF S" the microphone stays on" ERROR THEN
  0 MIC-LIVE ! ;

\ --- what it heard, from a time on, for a time, both in ms ---
: WITHIN-IT ( from ms -- a n ) 30 * SWAP 60 * HEARD PHYS + SWAP ;
: HEARD@  ( a -- n ) W@ DUP 7FFF > IF 10000 - THEN ;
: ROOT    ( n -- n ) 0 BEGIN 1+ 2DUP DUP * < UNTIL 1- NIP ;
VARIABLE PEAK   CREATE POWER 0 , 0 ,
: LEVEL   ( from ms -- mean peak ) \ mean: the root of the mean square
  WITHIN-IT DUP >R  0 PEAK ! 0 POWER ! 0 POWER 4 + !
  FOR DUP HEARD@ ABS DUP PEAK @ MAX PEAK !  DUP * DUP POWER +!
    POWER @ SWAP U< IF 1 POWER 4 + +! THEN  2 + NEXT DROP
  POWER @ POWER 4 + @ R> UM/MOD NIP ROOT PEAK @ ;
CREATE SINES 1000 ALLOT            \ 400 to a turn, 4000 is 1; off by 0.1 % at most
: SINE    ( n -- n ) \ of the first half: a parabola, and its square
  200 OVER - * 4 /  DUP E66 * 4000 / 319A + * 4000 / ;
: ALL-SINES 200 FOR R@ 1- DUP SINE 2DUP SWAP 4 * SINES + !  NEGATE SWAP 200 + 4 * SINES + ! NEXT ;
ALL-SINES
VARIABLE TURN   VARIABLE SUM-S   VARIABLE SUM-C  \ where the tone is, 100000000 is a turn
: TIMES   ( sample angle -- n ) 3FF AND 4 * SINES + @ * 1000 / ;
: LENGTH  ( x y -- n ) \ of the arrow that goes there
  2DUP MAX 4000 > IF 2 / SWAP 2 / RECURSE 2* ELSE DUP * SWAP DUP * + ROOT THEN ;
: STRENGTH ( Hz from ms -- n )     \ of that tone, a tenth of a sample's step; a second at most
  WITHIN-IT  ROT 0 SWAP BB80 UM/MOD NIP  0 TURN ! 0 SUM-S ! 0 SUM-C !   ( a n step )
  OVER 14 / >R  SWAP FOR           ( a step )
    OVER HEARD@ TURN @ 16 RSHIFT  2DUP TIMES SUM-S +!  100 + TIMES SUM-C +!
    DUP TURN +!  SWAP 2 + SWAP NEXT 2DROP
  SUM-S @ ABS SUM-C @ ABS R> DUP >R / SWAP R> / LENGTH 4 / ;
