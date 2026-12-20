\ Quake. Left half: a stick. Right half: turn; in the corner below, jump; above it, fire; on top,
\ the menu, and Quit in it comes back here. With a keyboard: w a s d, arrows, f, space, m.
HEX
VARIABLE BEGAN   VARIABLE OLDEST
: FILES    ( -- a u ) S" math pak bsp world model vm space rules physics sound client hud main fly menu " ;
: WORD-END ( a -- a' ) BEGIN COUNT 20 = UNTIL 1- ;
CREATE PATH$ 20 ALLOT                \ /quake/NAME.fth
: ADD      ( a u to -- to' ) 2DUP + >R SWAP MOVE R> ;
: LOAD-ONE ( a u -- )
  2DUP TYPE SPACE  PET
  PATH$ >R  S" /quake/" R> ADD ADD  S" .fth" ROT ADD  PATH$ SWAP OVER - INCLUDED
  -1 SEEN ! ;                        \ a file may hide words, see load.fth
: LOAD-ALL ( -- )
  FILES OVER + SWAP BEGIN 2DUP > WHILE
    DUP WORD-END 2DUP OVER - LOAD-ONE  NIP 1+ REPEAT 2DROP ;
: IN-PLACE ( entry -- a ) CLUSTER 2 - CLUS# @ * DATA @ + 9 LSHIFT DISK + ;  \ files are in one piece
\ The PAK stays on the disk. The words go to 800000, above what the commander uses. Quake must not
\ see the words of the commander, as many mean something else there: only those before the disk's
: PLAY-IT  ( -- )
  ." Quake is loading: "  TICKS BEGAN !
  S" /quake/pak0.pak" RESOLVE IN-PLACE
  800000 DP !  OLDEST @ LATEST !  -1 SEEN !  NATIVE-ON
  S" CONSTANT PAK  600000 CONSTANT SCRATCH  19E0000 CONSTANT HUNK  2970000 CONSTANT HUNK-END" EVALUATE
  LOAD-ALL  NATIVE-OFF  TICKS BEGAN @ - HZ 3E8 / / DECIMAL . ." ms" CR HEX
  S" PLAY" FIND 4 + @ EXECUTE ;
: PLAY-SAFE
  S" DISK-AT" FIND @ OLDEST !  DP @ >R LATEST @ >R  ['] PLAY-IT CATCH
  NATIVE-OFF  PCM-LIVE @ IF SFX-OFF THEN
  R> LATEST ! R> DP !  -1 SEEN !  DECIMAL THROW ;
PLAY-SAFE
