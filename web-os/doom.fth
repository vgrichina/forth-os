\ Doom, the shareware: arrows turn and walk, Shift runs, < and > step aside, F or Ctrl fires, Space or E
\ opens, 1 to 7 take a weapon, Esc is the menu, F10 ends it. The same sources as on the PC and the phone;
\ doom/js.fth is the machine code. The WAD is not on this disk, see sys/data.fth.
INCLUDE /sys/data.fth
HEX
2800000 CONSTANT ASIDE               \ meanwhile the two panels of the commander are here: Doom writes over them
VARIABLE BEGAN   VARIABLE OLDEST
: FILES    ( -- a u ) S" js defs trig wad map draw render things info play1 sound play2 play3 play4 play5 hud game pc " ;
: WORD-END ( a -- a' ) BEGIN COUNT 20 = UNTIL 1- ;
CREATE PATH$ 20 ALLOT                \ /doom/NAME.fth
: ADD      ( a u to -- to' ) 2DUP + >R SWAP MOVE R> ;
: LOAD-ONE ( a u -- )
  2DUP TYPE SPACE  PATH$ >R  S" /doom/" R> ADD ADD  S" .fth" ROT ADD  PATH$ SWAP OVER - INCLUDED ;
: LOAD-ALL ( -- )
  FILES OVER + SWAP BEGIN 2DUP > WHILE
    DUP WORD-END 2DUP OVER - LOAD-ONE  NIP 1+ REPEAT 2DROP ;
\ In the PC's places: dictionary from 410000, WAD, and sources above the zone. Doom must not see the words
\ of the commander, as many mean something else there: only what is older
: PLAY-IT  ( -- )
  ." Doom is loading: "  TICKS BEGAN !  1F7F000 800000 S" doom1.wad" DATA-FILE
  410000 DP !  1C00000 BUF> !  OLDEST @ LATEST !  NATIVE-ON
  LOAD-ALL  NATIVE-OFF  TICKS BEGAN @ - HZ 3E8 / / DECIMAL . ." ms " HEX
  S" DOOM" FIND 4 + @ EXECUTE ;
: PLAY-SAFE
  S" DRIVERS-END" FIND OLDEST !  DP @ >R LATEST @ >R  BUF> @ >R
  200000 ASIDE 200000 CARRY  ['] PLAY-IT CATCH  ASIDE 200000 200000 CARRY
  NATIVE-OFF  PCM-LIVE @ IF PCM-OFF THEN
  R> BUF> !  R> LATEST ! R> DP !  DECIMAL THROW ;
PLAY-SAFE
