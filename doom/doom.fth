\ doom.fth: loads Doom from the disk of a PC and plays it, see pc.fth for the keys.
\ Wants /doom/doom1.wad, the shareware WAD of tools/getwad.sh, next to the sources.
HEX
: LOAD-WAD \ just over 4 MB, so FETCH will not do; to where IWAD of defs.fth looks
  RAM-KB @ BC00 U< IF S" NEEDS 48 MB" ERROR THEN
  S" /doom/doom1.wad" RESOLVE CLUSTER 1F7F000 CHAIN DROP ;
\ As machine code, if there is stitch.fth. A system saved before it was has threaded code
: STITCHER ( a u -- ) S" NATIVE-ON" FIND IF EVALUATE ELSE 2DROP THEN ;
: FASTER \ and pieces for sar ebx,n and imul ebx,ebx,n
  S" #PIECE >> C1FB F1 ;  #PIECE * 69DB CC ;  NATIVE-ON" STITCHER ;
: PLAY
  LOAD-WAD
  410000 DP !                            \ the dictionary goes here, past this text,
  1C00000 BUF> !                         \ and the sources above the ZONE
  S" INCLUDE /doom/x86.fth FASTER INCLUDE /doom/defs.fth   INCLUDE /doom/trig.fth
     INCLUDE /doom/wad.fth    INCLUDE /doom/map.fth    INCLUDE /doom/draw.fth
     INCLUDE /doom/render.fth INCLUDE /doom/things.fth INCLUDE /doom/info.fth
     INCLUDE /doom/play1.fth  INCLUDE /doom/sound.fth  INCLUDE /doom/play2.fth
     INCLUDE /doom/play3.fth  INCLUDE /doom/play4.fth  INCLUDE /doom/play5.fth
     INCLUDE /doom/hud.fth    INCLUDE /doom/game.fth   INCLUDE /doom/pc.fth     DOOM" EVALUATE ;
\ Doom's tables lie over the two panels of the commander. It can read their files
\ again, but not what is in front of them: directory, path and place on the screen.
\ Doom's words are forgotten, as they are where files are read to
CREATE FRONTS 400 ALLOT
: PLAY-SAFE
  DP @ >R LATEST @ >R
  200000 FRONTS 200 MOVE  300000 FRONTS 200 + 200 MOVE  ['] PLAY CATCH
  FRONTS 200000 200 MOVE  FRONTS 200 + 300000 200 MOVE  0 20000C !  0 30000C !
  S" NATIVE-OFF" STITCHER
  R> LATEST ! R> DP !  DECIMAL THROW ;
PLAY-SAFE
