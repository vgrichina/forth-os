\ Headerless AES-128-CBC-ESSIV:SHA256 partition. Load after web/crypto.fth.
\ Backends ( relative-sector buf -- ) transfer one 512-byte sector or THROW.
\ Single caller. No integrity check. Keep this separate from authenticated EV images.
DECIMAL
VARIABLE EB-COUNT VARIABLE EB-GET VARIABLE EB-PUT
CREATE EB-KEY ESSIV-SIZE ALLOT
CREATE EB-BUF 512 ALLOT
: EB-CLOSE ( -- )
  0 EB-COUNT ! 0 EB-GET ! 0 EB-PUT !
  EB-KEY ESSIV-SIZE WIPE EB-BUF 512 WIPE ;
EB-CLOSE
: EB-OPEN ( sectors key16 get-xt put-xt -- )
  EB-CLOSE >R >R OVER 0= IF -750 THROW THEN
  R@ 0= IF -750 THROW THEN
  EB-KEY ESSIV-KEY R> EB-GET ! R> EB-PUT ! EB-COUNT ! ;
: EB-CHECK ( sector bytes -- )
  DUP 0< IF -751 THROW THEN
  511 + 9 RSHIFT SWAP DUP EB-COUNT @ U< 0= IF -751 THROW THEN
  EB-COUNT @ SWAP - SWAP U< IF -751 THROW THEN ;
: EB-FETCH ( sector dst n -- )
  >R >R DUP EB-BUF EB-GET @ EXECUTE
  EB-KEY SWAP 0 EB-BUF ESSIV-DECRYPT EB-BUF R> R> MOVE ;
: EB-STORE ( sector src n -- )
  EB-BUF SWAP MOVE DUP EB-KEY SWAP 0 EB-BUF ESSIV-ENCRYPT
  EB-BUF EB-PUT @ EXECUTE ;
VARIABLE EB-BLOCK
: EB-TRANSFER ( sector addr bytes -- )
  BEGIN DUP WHILE
    >R 2DUP R@ 512 MIN EB-BLOCK @ EXECUTE
    R> DUP 512 MIN - >R 512 + SWAP 1+ SWAP R>
  REPEAT DROP 2DROP ;
: EB-IO ( sector buf bytes xt -- )
  EB-BLOCK ! ['] EB-TRANSFER CATCH DUP IF >R DROP 2DROP EB-CLOSE R> THROW THEN DROP
  EB-BUF 512 WIPE ;
: EB-READ ( sector dst bytes -- )
  >R OVER R@ EB-CHECK R> ['] EB-FETCH EB-IO ;
: EB-WRITE ( sector src bytes -- )
  EB-PUT @ 0= IF -752 THROW THEN
  DUP 511 AND IF -753 THROW THEN
  >R OVER R@ EB-CHECK R> ['] EB-STORE EB-IO ;
