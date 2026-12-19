\ cp.fth: copy and move files. Needs write.fth.
\   CP readme.txt docs            into a directory, or to a new name
\   MV docs/a.txt b.txt           move or rename
\   MV docs/a.txt .               to the current directory
\ Never overwrites: RM the old file first. Files only, up to 4 MB.
HEX
VARIABLE FROM   VARIABLE FROM#
VARIABLE TO     VARIABLE TO#
: PATHS   ( -- ) \ parse both names
  PARSE-NAME FROM# ! FROM !  PARSE-NAME TO# ! TO !
  TO# @ 0= IF S" FROM TO" ERROR THEN ;
: ISDIR?  ( entry -- f ) B + C@ 10 AND ;
: SOURCE  ( -- entry )
  FROM @ FROM# @ RESOLVE
  DUP ISDIR? IF S" IS A DIRECTORY" ERROR THEN ;
: DEST    ( -- name u ) \ and set WD to its directory
  TO# @ IF TO @ TO# @ PARENT ELSE TO @ WD ! 0 0 THEN  \ no name: TO is a cluster
  DUP 1 = IF OVER C@ 2E = IF DROP 0 THEN THEN   \ . is WD itself
  DUP IF 2DUP FOUND ?DUP IF
    DUP ISDIR? IF CLUSTER WD ! 2DROP 0 0 ELSE DROP THEN
  THEN THEN
  DUP 0= IF 2DROP  WD @ FROM @ FROM# @ PARENT ROT WD ! THEN
  OVER C@ 2E = OVER 3 < AND IF S" BAD NAME" ERROR THEN
  2DUP FOUND IF TYPE S"  EXISTS" ERROR THEN ;
: DO-COPY
  SOURCE FETCH  DUP BUF> +!       \ keep the data clear of directories
  DEST  WD @ CWD !  WRITE-FILE ;
: COPY    ( -- ) \ FROM to TO
  BUF> @ >R CWD @ >R  ['] DO-COPY CATCH  R> CWD ! R> BUF> !  THROW ;
: CP      PATHS COPY ;
: (RENMOV) ( -- ) \ the original goes only after the copy is written
  SOURCE DROP
  FROM @ FROM# @ TARGET DROP 2DROP   \ refuse read-only before copying
  COPY
  FROM @ FROM# @ TARGET REMOVE 2DROP SAVE-DIR ;
: RENMOV  ['] (RENMOV) SAFELY ;
: MV      PATHS RENMOV ;
DECIMAL

