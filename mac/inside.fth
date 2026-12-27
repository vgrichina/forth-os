\ Cooperative transport for the browser protocol. See mac/pages.c.
\ Contexts share one trusted development process. No privileged execution.
HEX
\ @records
: MAC-OP ( arg id op -- result ) 1E EXECUTE ;
CREATE MAC-SLOTS 2800 ALLOT
: INSIDE# ( n -- box | 0 ) DUP 1 9 WITHIN IF 4 * BOXES + @ ELSE DROP 0 THEN ;
: GIVE-BACK ( box -- )
  DUP I# @ DUP 4 * BOXES + 0 SWAP ! 0 SWAP 2 MAC-OP DROP 500 ERASE ;
: KILL-INSIDE ( box -- )
  DUP BOX? IF DUP I-IN @ IF 4 SWAP I-STATE ! ELSE GIVE-BACK THEN ELSE DROP THEN ;
CREATE MAC-RANGE C ALLOT
: MAC-COPY ( page-addr local-addr n box op -- flag )
  >R DUP BOX? 0= IF 2DROP 2DROP R> DROP 0 EXIT THEN
  I# @ SWAP MAC-RANGE 8 + ! >R MAC-RANGE 4 + ! MAC-RANGE !
  MAC-RANGE R> R> MAC-OP ;
: BOX> ( a to n box -- f ) 3 MAC-COPY ;
: >BOX ( from a n box -- f ) >R >R SWAP R> R> 4 MAC-COPY ;
: DISCARD-INSIDE ( a pages box -- f )
  >R OVER FFF AND OVER 1 1001 WITHIN 0= OR IF 2DROP R> DROP 0 EXIT THEN
  C LSHIFT 0 SWAP R> 5 MAC-COPY ;
\ @ports
: ONCE ( when box -- now )
  >R R@ DUP I# @ 1 MAC-OP DROP TICKS R@ 470 + ! R@ ASKS
  TICKS DUP R@ 470 + @ - R@ I-WORK +! SWAP OVER - DUP R@ I-LEFT +!
  R@ I-STATE @ 1 = IF DROP ELSE NEGATE R@ I-BUSY +! THEN R> SPENT ;
\ @turns
: RUN-INSIDE ( ms box -- state )
  DUP BOX? 0= IF 2DROP 4 EXIT THEN DUP I-IN @ IF 2DROP 0 EXIT THEN
  >R MS> R@ I-LEFT ! 1 R@ I-IN ! R@ ['] GOES CATCH DUP IF NIP 5 R@ DIES THEN
  0 R@ I-IN ! R@ I-STATE @ DUP 4 = IF R@ GIVE-BACK THEN R> DROP SWAP THROW ;
\ @messages
: OTHERS PAUSE ;
\ @wait
: MAC-CONTEXT ( n id -- box | 0 )
  OVER SWAP 0 MAC-OP DUP 0= IF NIP EXIT THEN
  DUP 1- 500 * MAC-SLOTS + >R R@ 500 ERASE
  DUP R@ I# ! 4 * BOXES + R@ SWAP ! R@ I-END ! 2000000 R@ I-DICT ! R> ;
: BROWSER-INSIDE ( n -- box | 0 )
  0 MAC-CONTEXT DUP IF DUP AWAIT-INSIDE 1 = 0= IF KILL-INSIDE 0 THEN THEN ;
: LARGER-INSIDE ( n box -- box' | 0 )
  DUP BOX? 0= IF 2DROP 0 EXIT THEN DUP I-STATE @ 1 = 0= IF 2DROP 0 EXIT THEN
  >R R@ I-END @ MAX R@ I# @ MAC-CONTEXT DUP IF
    1 OVER I-STATE ! R@ I-EAR OVER I-EAR 8 MOVE
  THEN R> DROP ;
: COPY-INSIDE ( box -- box' | 0 ) 0 SWAP LARGER-INSIDE ;
: MOULD THE-MOULD @ DUP BOX? IF EXIT THEN DROP 2000000 BROWSER-INSIDE DUP THE-MOULD ! ;
: .INSIDE 8 FOR R@ INSIDE# ?DUP IF DUP I# @ . DUP I-STATE @ . I-RESULT . CR THEN NEXT ;
