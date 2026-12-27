\ Host words for test/js262.js and test/jsspeed.js over USB.
\ The JS heap starts at 8 MiB and ends at 72 MiB at most. DATA starts at 73 MiB.
HEX
VARIABLE JST-BOX  0 JST-BOX !
VARIABLE JST-RESULT
: JST-NEED ( ok -- ) 0= IF S" The JS test process did not answer" ERROR THEN ;
: JST-CLOSE ( -- ) JST-BOX @ 0 JST-BOX ! ?DUP IF KILL-INSIDE THEN ;
: JST-TELL ( a u -- )
  JST-BOX @ TELL-INSIDE JST-NEED
  \ Deadline cases can span multiple watchdog periods. Give the system normal turns.
  JST-BOX @ AWAIT-INSIDE 1 = JST-NEED ;
: JST-EVAL ( a u -- )
  JST-TELL 4880000 JST-RESULT 4 JST-BOX @ BOX> JST-NEED JST-RESULT @ THROW ;
: JST-FILE ( path u -- ) RESOLVE FETCH JST-EVAL ;
: JST-OPEN ( -- )
  JST-BOX @ 0= JST-NEED 5100000 BROWSER-INSIDE DUP JST-BOX ! JST-NEED
  186A0 JST-BOX @ LIMIT-INSIDE
  S" HEX : TEST-PROMPT BEGIN S0 SP! 200000 DUP 100000 HEAR ['] EVALUATE CATCH 4880000 ! AGAIN ; TEST-PROMPT" JST-TELL ;
\ TAP and SERIAL preserve the control bytes in the existing JS protocol
\ as hex digits through the printable console of an isolated process.
: JST-TEST ( -- )
  S" HEX 4900000 CONSTANT DATA 1 INSIDE? ! MEMORY DROP JS-CODE-LIMIT ! : TEST-ROOM HERE 40000 + 800000 U< 0= IF -1 THROW THEN ; TEST-ROOM" JST-EVAL
  S" /web/jstest.dat" RESOLVE FETCH DUP 800001 U< JST-NEED 4900000 SWAP JST-BOX @ >BOX JST-NEED
  S" : TEST-DIGIT F AND DUP A U< IF 30 ELSE 37 THEN + SERIAL ; : TEST-CHAR DUP 4 RSHIFT TEST-DIGIT TEST-DIGIT ; ' TEST-CHAR TAP ! 0 ECHO !" JST-EVAL
  ." JST+" S" /web/jstest.fth" JST-FILE CR ;
