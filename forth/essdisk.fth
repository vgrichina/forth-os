\ Read-only Forth volume in immutable RAM. Load after web/crypto.fth.
\ One fresh random 32-byte key per image. See tools/essdisk.js.
DECIMAL
VARIABLE EV-BASE VARIABLE EV-SIZE VARIABLE EV-DST
ESSIV-SIZE BUFFER EV-KEY
512 BUFFER EV-BUF
: EV-CLOSE ( -- )
  0 EV-SIZE ! 0 EV-BASE ! 0 EV-DST ! EV-KEY ESSIV-SIZE WIPE EV-BUF 512 WIPE ;
EV-CLOSE
: EV-OPEN ( image bytes key -- )
  EV-CLOSE >R
  DUP 544 2147483647 WITHIN 0= IF -740 THROW THEN
  32 - DUP 511 AND IF -740 THROW THEN
  \ Authenticate the entire ciphertext before exposing any sector.
  R@ 32 S" forth-volume-v1/mac" EV-BUF HMAC256
  2DUP EV-BUF 32 ROT >R ROT R> EV-BUF 32 + HMAC256
  2DUP + EV-BUF 32 + 32 EQUAL? 0= IF EV-CLOSE -741 THROW THEN
  R> 32 S" forth-volume-v1/aes" EV-BUF HMAC256
  EV-BUF EV-KEY ESSIV-KEY EV-BUF 512 WIPE EV-SIZE ! EV-BASE ! ;
: EV-READ ( sector dst bytes -- )
  >R SWAP DUP EV-SIZE @ 9 RSHIFT U< 0= IF -742 THROW THEN
  DUP 9 LSHIFT EV-SIZE @ SWAP - R@ U< IF -742 THROW THEN
  SWAP EV-DST ! R> BEGIN DUP WHILE
    OVER 9 LSHIFT EV-BASE @ + EV-BUF 512 MOVE
    OVER EV-KEY SWAP 0 EV-BUF ESSIV-DECRYPT
    DUP 512 MIN DUP >R EV-BUF EV-DST @ ROT MOVE
    R@ EV-DST +! R> - SWAP 1+ SWAP
  REPEAT 2DROP EV-BUF 512 WIPE 0 EV-DST ! ;

\ Run a stack-neutral filesystem operation, then restore the previous drive.
\ Single caller only. Discard cached partition entries on both transitions.
: EV-WITH ( image bytes key xt -- )
  >R EV-OPEN R> DRIVE @ >R 0 #PARTS ! ['] EV-READ DRIVE !
  CATCH R> DRIVE ! 0 #PARTS ! EV-CLOSE THROW ;
