\ The page end of the host's cooperative bridge. Same ports as inside.fth.
: ASK ( x y port -- answer ) 1E EXECUTE ;
: PLATFORM S" inside" ;
100 BUFFER SAYING VARIABLE SAYING# 0 SAYING# !
: SAY-IT SAYING# @ IF SAYING SAYING# @ 0 SAYING# ! 3 ASK DROP THEN ;
: SERIAL DUP SAYING SAYING# @ + C! 1 SAYING# +! A = SAYING# @ 100 = OR IF SAY-IT THEN ;
: SCREEN DROP ; : PAGE ; : CURSOR ;
: IDLE SAY-IT 0 0 2 ASK DROP ;
: DEVICE IDLE 0 ;
: BYE SAY-IT 0 0 0 ASK DROP ;
: HEAR ( a max -- n ) SAY-IT 1 ASK ;
: MEMORY ( -- a n ) 110004 @ 110000 @ OVER - ;
