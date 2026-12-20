\ vader.fth: the Imperial March on the phone. 1 VADER: the vibration motor, 2 VADER: the
\ speaker, 3 VADER: both; then SOUND-OFF. Needs buzz.fth and sound64.fth.
HEX
CREATE PITCHES  15D , 19F , 1B8 , 20B , 293 , 2BA ,     \ the speaker, Hz: F G# A C E F
\ The motor follows any frequency, 5 us each in a turn here. But measured with the accelerometer
\ it shakes ten times less half an octave away from its own 226 Hz. So its notes are squeezed
\ into 205 to 228 Hz: there higher is stronger
CREATE SHAKES   3D0 , 3AF , 3A2 , 38D , 375 , 36D ,
CREATE MARCH                       \ which note, sixteenths
  2 C, 4 C,  2 C, 4 C,  2 C, 4 C,  0 C, 3 C,  3 C, 1 C,  2 C, 4 C,  0 C, 3 C,  3 C, 1 C,  2 C, 8 C,
  4 C, 4 C,  4 C, 4 C,  4 C, 4 C,  5 C, 3 C,  3 C, 1 C,  1 C, 4 C,  0 C, 3 C,  3 C, 1 C,  2 C, 8 C,
\ Time goes in steps of 100 samples, 11.6 ms; a sixteenth has D
: NOTE#    ( step -- which | -1 )  \ ends 3 steps early, so that equal notes are two
  MARCH 12 FOR
    2DUP 1+ C@ D * < IF  DUP C@ SWAP 1+ C@ D * ROT - 4 < IF DROP -1 THEN  R> DROP EXIT THEN
    DUP 1+ C@ D * NEGATE ROT + SWAP 2 +
  NEXT 2DROP -1 ;
VARIABLE WITH   VARIABLE SHAKING   VARIABLE BEGUN
: MOTOR-AT ( period -- )           \ it takes a new frequency only when it starts
  MOTOR-READY  DUP FF AND 54 MOTOR!  8 RSHIFT F 55 MOTOR-SET
  0 MOTOR-TUNES  80 80 46 MOTOR-SET  80 80 70 MOTOR-SET ;
: SHAKE-NOTE ( which | -1 -- )
  DUP SHAKING @ = IF DROP EXIT THEN  DUP SHAKING !
  DUP 0< IF DROP MOTOR-OFF ELSE 4 * SHAKES + @ MOTOR-AT THEN ;
VARIABLE SENT   VARIABLE INTO
: SING     ( which | -1 -- )       \ one step
  DUP 0< IF DROP 0 ELSE 4 * PITCHES + @ 10000 * 5622 / THEN STEP# !
  INTO @ 100 FOR SAMPLE 2DUP SWAP C!  8 RSHIFT OVER 1+ C!  2 + NEXT INTO ! ;
: SING-ON  ( -- )                  \ four steps, if the speaker has room for more
  SENT @ 350 < IF PCM-ROOM? IF
    NOTE-AT INTO !  4 FOR SENT @ NOTE# SING  1 SENT +! NEXT  NOTE-AT 800 PCM
  THEN THEN ;
0 CONSTANT LAG                     \ steps from PCM to the ear: the microphone hears no difference
: MARCHING ( -- )
  0 SENT !  TICKS BEGUN !
  BEGIN
    PET  WITH @ 2 AND IF SING-ON THEN
    TICKS BEGUN @ - HZ 56 / /
    WITH @ 1 AND IF DUP LAG - DUP 0< IF DROP -1 ELSE NOTE# THEN SHAKE-NOTE THEN
  350 < 0= UNTIL ;
: VADER    ( 1|2|3 -- )
  WITH !  -1 SHAKING !
  WITH @ 2 AND IF SOUND-ON 0= IF EXIT THEN  5622 1 PCM-ON 0= IF EXIT THEN THEN
  ['] MARCHING CATCH  WITH @ 1 AND IF MOTOR-OFF THEN  WITH @ 2 AND IF PCM-END THEN  THROW ;
