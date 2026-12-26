\ Process supervisor for trusted core-0 callers. PID 1 is the implicit init.
\ Only this supervisor drives its private boxes. Never use START-INSIDE on one.
\ PID, parent, box (zero once dead), status, reason. PID zero means free.
HEX NATIVE-OFF
10 CONSTANT P-SLOTS
CREATE P-TABLE P-SLOTS 14 * ALLOT  P-TABLE P-SLOTS 14 * ERASE
VARIABLE LAST-PID  1 LAST-PID !
: P-ROW ( slot -- row ) 14 * P-TABLE + ;
: P-LOOK ( pid -- row | 0 ) \ zero searches for a free slot
  P-SLOTS FOR R@ 1- P-ROW 2DUP @ = IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;
: P-FIND ( pid -- row | 0 ) DUP IF P-LOOK THEN ;
: P-COUNT ( -- n ) 0 P-SLOTS FOR R@ 1- P-ROW @ IF 1+ THEN NEXT ;
: P-PARENT ( pid -- parent | 0 ) P-FIND DUP IF 4 + @ THEN ;
: P-LIVE? ( pid -- f ) DUP 1 = IF DROP -1 EXIT THEN P-FIND DUP IF 8 + @ 0= 0= THEN ;
: P-OWNED ( row -- box | 0 ) \ a raw box address can be recycled
  DUP 8 + @ DUP BOX? IF 2DUP I-PID @ SWAP @ = IF NIP EXIT THEN THEN 2DROP 0 ;
: P-BOX ( pid -- box | 0 ) P-FIND DUP IF P-OWNED THEN ;
: P-SEND ( a u pid -- f ) P-BOX ?DUP IF TELL-INSIDE ELSE 2DROP 0 THEN ;
: P-LIMIT ( ms pid -- f ) P-BOX ?DUP IF LIMIT-INSIDE -1 ELSE DROP 0 THEN ;

: P-NEW ( a u parent -- pid fd | 0 0 )
  DUP P-LIVE? 0= LAST-PID @ 7FFFFFFF = OR 0 P-LOOK 0= OR IF DROP 2DROP 0 0 EXIT THEN
  >R MOULD COPY-INSIDE ?DUP 0= IF R> DROP 2DROP 0 0 EXIT THEN
  >R R@ TELL-INSIDE 0= IF R> KILL-INSIDE R> DROP 0 0 EXIT THEN
  LAST-PID @ 1+ DUP PF-ALL PF-NEW DUP 0= IF R> KILL-INSIDE R> DROP NIP 0 EXIT THEN
  OVER LAST-PID ! OVER R@ I-PID ! 0 P-LOOK R> OVER 8 + ! R> OVER 4 + !
  LAST-PID @ SWAP ! ;
: PROC-SPAWN ( a u parent -- pid fd | 0 0 ) ['] P-NEW SAFELY ;

: P-ADOPT ( pid -- )
  P-SLOTS FOR R@ 1- P-ROW 4 + 2DUP @ = IF 1 OVER ! THEN DROP NEXT DROP ;
: P-FINISH ( status reason row -- )
  >R 2DUP R@ @ PF-EXIT R@ 10 + ! R@ C + !
  R@ @ P-ADOPT R@ P-OWNED ?DUP IF KILL-INSIDE THEN 0 R> 8 + ! ;
: P-TERMINATE ( fd -- f )
  PF-TERMINATE PF-GET P-FIND ?DUP IF DUP 8 + @ IF 0 4 ROT P-FINISH -1 EXIT THEN DROP THEN 0 ;
: P-KILL ( fd -- f ) ['] P-TERMINATE SAFELY ;
: P-RESULT ( state box -- status reason )
  I-RESULT SWAP 2 = IF 1 EXIT THEN
  DUP 1 = OVER 3 = OR OVER 4 = OR IF 3 ELSE 2 THEN ;
: P-RUN ( ms pid -- state ) \ invalid -1, runnable 0, waiting 1, zombie 2
  P-FIND ?DUP 0= IF DROP -1 EXIT THEN >R
  R@ 10 + @ IF R> 2DROP 2 EXIT THEN
  R@ P-OWNED ?DUP 0= IF DROP 0 4 R> P-FINISH 2 EXIT THEN
  RUN-INSIDE DUP 2 U< IF R> DROP EXIT THEN
  DUP 4 = IF DROP 0 4 ELSE R@ 8 + @ P-RESULT THEN R> P-FINISH 2 ;
: P-STEP ( ms pid -- state ) ['] P-RUN SAFELY ;
: P-REAP ( row -- status reason )
  DUP C + @ OVER 10 + @ ROT 14 ERASE ;
: P-WAIT ( fd -- status reason ) \ nonblocking, -1 invalid, 0 still live
  PF-WAIT PF-GET P-FIND ?DUP 0= IF 0 -1 EXIT THEN
  DUP 10 + @ IF P-REAP ELSE DROP 0 0 THEN ;
: P-WAIT-ANY ( parent -- pid status reason | 0 0 0 )
  P-SLOTS FOR R@ 1- P-ROW 2DUP 4 + @ = OVER 10 + @ AND IF
    NIP DUP @ SWAP P-REAP R> DROP EXIT THEN DROP NEXT DROP 0 0 0 ;

\ One optional cooperative driver for all managed boxes. Each turn runs
\ at most one 2 ms user slice. Return the task slot when all children wait.
VARIABLE P-CURSOR  0 P-CURSOR !
VARIABLE P-DRIVER  0 P-DRIVER !
: P-READY? ( row -- f )
  DUP 8 + @ 0= IF DROP 0 EXIT THEN
  P-OWNED ?DUP IF I-STATE @ 1 = 0= ELSE -1 THEN ;
: P-TURN ( -- pid | 0 )
  P-SLOTS FOR P-CURSOR @ DUP 1+ P-SLOTS 1- AND P-CURSOR ! P-ROW
    DUP P-READY? IF @ DUP 2 SWAP P-STEP DROP R> DROP EXIT THEN DROP
  NEXT 0 ;
: P-DISPATCH ( -- )
  BEGIN P-TURN WHILE
    TICKS BEGIN PAUSE TICKS OVER - HZ 3E8 / U< 0= UNTIL DROP
  REPEAT ;
: P-START ( -- task | 0 )
  P-DRIVER @ DUP TASK? IF EXIT THEN DROP
  ['] P-DISPATCH S" processes" RUN-TASK DUP P-DRIVER ! ;
: P-STOP ( -- ) P-DRIVER @ STOP-TASK 0 P-DRIVER ! ;
: .PROCESSES ( -- )
  ." PID PPID STATE" CR
  P-SLOTS FOR R@ 1- P-ROW DUP @ IF
    DUP @ . DUP 4 + @ . DUP 10 + @ ?DUP IF
      ." zombie reason " . ." status " DUP C + @ .
    ELSE DUP P-READY? IF ." ready" ELSE ." waiting" THEN THEN CR
  THEN DROP NEXT ;
