\ Inspect a live browser page from the outer Nexus REPL. All output decimal.
\ Pause boundaries only, never guest memory or registers holding guest data.
\ forth/inside.fth RUN-INSIDE uses 4 ms slices in AWAIT-*.
HEX
VARIABLE PS-BOX VARIABLE PS-VIEW VARIABLE PS-OLD VARIABLE PS-STAMP VARIABLE PS-N
1000 CONSTANT PS-MAX
CREATE PS-LOG PS-MAX 20 * ALLOT
0 PS-BOX ! 0 PS-OLD ! 0 PS-N !
: PS@ ( offset -- n ) PS-BOX @ + @ ;
: PS-REASON ( -- code )
  404 PS@ IF 2 EXIT THEN                 \ HEAR, or the page has ended
  140 PS@ 1 = IF 1 EXIT THEN              \ timer
  140 PS@ 0= 40 PS@ 2 = AND IF 3 EXIT THEN  \ IDLE on port 2
  4 ;                                    \ other port or interrupt
: PS-NOTE ( -- )
  PS-N @ PS-MAX U< 0= IF EXIT THEN
  PS-BOX @ ?DUP 0= IF EXIT THEN
  PS-VIEW @ @ = 0= IF 0 PS-BOX ! EXIT THEN
  418 PS@ IF EXIT THEN                   \ never count a half-finished run
  470 PS@ PS-STAMP @ = IF EXIT THEN      \ same exit seen more than once
  PS-N @ 20 * PS-LOG + >R
  TICKS R@ ! 470 PS@ DUP PS-STAMP ! R@ 4 + !
  428 PS@ R@ 8 + ! 460 PS@ R@ C + ! 424 PS@ R@ 10 + !
  PS-REASON R@ 14 + ! ALONE? R@ 18 + ! PS-N @ R> 1C + !
  1 PS-N +! ;
: PS-PAUSE PS-NOTE PS-OLD @ EXECUTE ;
: PS-OFF
  0 PS-BOX ! 'PAUSE @ ['] PS-PAUSE = IF PS-OLD @ 'PAUSE ! 0 PS-OLD ! THEN ;
: PS-ON
  PS-OFF PS-OLD @ IF S" Remove the newer pause hook first" ERROR THEN
  S" VIEW-BOX" WEB-RUN DUP PS-VIEW ! @ DUP BOX? 0= IF DROP S" No foreground page" ERROR THEN
  DUP 470 + @ PS-STAMP ! PS-BOX ! 0 PS-N !
  'PAUSE @ PS-OLD ! ['] PS-PAUSE 'PAUSE ! ;
: PS-SHOW
  PS-OFF BASE @ >R DECIMAL ." CLOCK64 " HZ . PS-N @ . CR
  PS-N @ FOR ." T64 " PS-N @ R@ - 20 * PS-LOG + 8 FOR DUP @ . 4 + NEXT DROP CR NEXT R> BASE ! ;
