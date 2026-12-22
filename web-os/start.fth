\ start.fth: the last file. With a disk its sys/init.fth loads the rest, see fat.fth
: DOWNLOAD ( "path" -- ) \ to the computer's own disk
  PARSE-NAME RESOLVE FETCH  WANT @ WANT# @ GIVE ;
: ESC?     ( -- f ) 0 64 FOR INKEY 1B = OR DUP 0= IF 1 MS THEN NEXT ;
: START
  MOUNT ." Esc: without the disk's programs" CR
  DISK-STATE @ 3 = IF ." Another page has the disk, or the browser keeps nothing: changes will be lost" CR THEN
  ESC? IF ." INCLUDE sys/init.fth loads them, FRESH-DISK gives up all changes" CR EXIT THEN
  S" sys/init.fth" INCLUDED ;
: MAIN     PLATFORM TYPE CR DISK? SEAL IF START THEN DECIMAL QUIT ;
MAIN
