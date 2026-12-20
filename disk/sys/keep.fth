\ keep.fth: what source.fth needs of the disk: the files that words came from.
\   SAVE-CHANGES /sys/mine.fth    all that was typed since the start, as a file that can be loaded
HEX
VARIABLE THE-DIR
: .IF-DIR   ( entry -- ) CLUSTER THE-DIR @ =  NAME C@ 2E = 0= AND IF NAME Z TYPE THEN ;
: .DIR      ( cluster -- ) \ its path, from .. to ..
  DUP IF DUP WD ! S" .." FOUND CLUSTER  DUP RECURSE  SWAP THE-DIR !  ['] .IF-DIR EACH ELSE DROP THEN  2F EMIT ;
: .FILE-AT  ( i -- ) FILE# DUP 8 + @ .DIR  14 + COUNT TYPE ;
: READ-FILE ( i -- a u -1 | 0 ) \ and is it still what was loaded?
  FILE# >R  R@ 8 + @ WD !  R@ 14 + COUNT FOUND DUP 0= IF R> DROP EXIT THEN
  FETCH  2DUP SUM-OF R@ 10 + @ =  OVER R> C + @ = AND 0= CHANGED? !  -1 ;
: KEEP-FREE ( -- ) DUMP> @ F + -10 AND BUF> ! ;         \ directories are read behind the new text
: SAVE-FILE ( a u i -- )
  CWD @ >R BUF> @ >R  KEEP-FREE  FILE# DUP 8 + @ CWD !  14 + COUNT
  ['] WRITE-FILE CATCH  R> BUF> ! R> CWD !  THROW ;
' .FILE-AT 'FILE-NAME !   ' READ-FILE 'FILE-TEXT !   ' SAVE-FILE 'FILE-SAVE !
: SAVE-CHANGES ( "path" -- )
  PARSE-NAME  BUF CHANGED-TEXT 2SWAP  BUF> @ >R  KEEP-FREE  ['] WRITE-FILE CATCH  R> BUF> !  THROW ;
DECIMAL
