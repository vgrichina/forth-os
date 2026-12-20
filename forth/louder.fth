\ louder.fth: the volume, for all that is played later: 4 LOUDER, -4 LOUDER, in dB. It beeps once.
\ -10 (hex, so 16 dB below full) is the loudest: nothing here protects the speaker from more.
HEX
: BEEP-ONCE ( -- )
  SOUND-LIVE @  SOUND-ON 0= IF S" no sound" ERROR THEN
  5622 1 PCM-ON IF 1B8 96 TONE PCM-END THEN  0= IF SOUND-OFF THEN ;
: LOUDER ( dB -- )
  LOUD @ + -44 MAX -10 MIN LOUD !  SOUND-LIVE @ IF LOUD @ LOUDNESS THEN
  BEEP-ONCE  LOUD @ DUP -10 = IF ." the loudest: " THEN DECIMAL . ." dB" HEX ;
