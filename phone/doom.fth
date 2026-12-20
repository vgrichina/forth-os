\ Doom. Left half: a stick. Right half: fire, and at the edge Menu, Weapon, Use, Fire.
\ Typed over USB while it runs: WIDE fills the panel, NARROW is 4 by 3, STRETCHED is neither.
\ Menu, Quit comes back here. With a keyboard: arrows, f fires, space opens, Esc is the menu.
HEX
CREATE FRONTS 400 ALLOT              \ of the two panels, as in /doom/doom.fth
VARIABLE BEGAN   VARIABLE OLDEST
: FILES    ( -- a u ) S" arm64 defs trig wad map draw render things info play1 sound play2 play3 play4 play5 hud game main gpudoom " ;
: WORD-END ( a -- a' ) BEGIN COUNT 20 = UNTIL 1- ;
CREATE PATH$ 20 ALLOT                \ /doom/NAME.fth
: ADD      ( a u to -- to' ) 2DUP + >R SWAP MOVE R> ;
: LOAD-ONE ( a u -- )
  2DUP TYPE SPACE
  PATH$ >R  S" /doom/" R> ADD ADD  S" .fth" ROT ADD  PATH$ SWAP OVER - INCLUDED
  -1 SEEN ! ;                        \ a file may hide words, see load.fth
: LOAD-ALL ( -- )
  FILES OVER + SWAP BEGIN 2DUP > WHILE
    DUP WORD-END 2DUP OVER - LOAD-ONE  NIP 1+ REPEAT 2DROP ;
\ In the PC's places: dictionary from 410000, WAD, and sources above the zone. Doom must not
\ see the words of the commander, as many mean something else there: only what is older than the disk
: PLAY-IT  ( -- )
  ." Doom is loading: "  TICKS BEGAN !
  S" /doom/doom1.wad" RESOLVE CLUSTER 1F7F000 CHAIN DROP
  410000 DP !  410000 3F0000 ERASE  1C00000 BUF> !
  OLDEST @ LATEST !  -1 SEEN !  NATIVE-ON
  S" : ROW-BYTES STRIDE @ ;  : PANEL-ROW ROW-BYTES * FB @ + ;
     : SAY-AT SWAP FOR >R COUNT 800 + R@ DRAW R> 1+ NEXT 2DROP ;" EVALUATE
  LOAD-ALL  NATIVE-OFF  TICKS BEGAN @ - HZ 3E8 / / DECIMAL . ." ms " HEX
  S" PLAY" FIND 4 + @ EXECUTE ;
: PLAY-SAFE
  S" DISK-AT" FIND @ OLDEST !  DP @ >R LATEST @ >R
  200000 FRONTS 200 MOVE  300000 FRONTS 200 + 200 MOVE  ['] PLAY-IT CATCH
  FRONTS 200000 200 MOVE  FRONTS 200 + 300000 200 MOVE  0 20000C !  0 30000C !   \ N: their files are gone
  NATIVE-OFF  PCM-LIVE @ IF SFX-OFF THEN
  R> LATEST ! R> DP !  -1 SEEN !  DECIMAL THROW ;
PLAY-SAFE
