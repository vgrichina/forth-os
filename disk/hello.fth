\ Press Enter on a .fth file to run it
: STARS ( n -- ) FOR 42 EMIT NEXT CR ;
: TREE  ( n -- ) DUP FOR DUP R@ - DUP 20 SWAP - SPACES 2* 1+ STARS NEXT DROP ;
10 TREE
CR ." Hello from a file!" CR
