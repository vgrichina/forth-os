\ PC primary master, after ide.fth, sys/write.fth and essblock.fth.
\ Use only a dedicated, unmounted extent. The caller supplies its bounds.
DECIMAL
VARIABLE EB-BASE
: EB-IDE-GET ( sector dst -- ) SWAP EB-BASE @ + SWAP SECTOR ;
: EB-IDE-PUT ( sector src -- ) SWAP EB-BASE @ + SWAP SECTOR! ;
: EB-IDE ( first sectors key16 writable? -- )
  EB-CLOSE >R >R
  OVER 268435456 U< 0= IF -751 THROW THEN
  OVER 268435456 SWAP - OVER U< IF -751 THROW THEN
  SWAP EB-BASE ! R> ['] EB-IDE-GET R> IF ['] EB-IDE-PUT ELSE 0 THEN EB-OPEN ;
