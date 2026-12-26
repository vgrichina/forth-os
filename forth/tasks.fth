\ tasks.fth: more programs than one on this core, which take turns. Nobody is interrupted: the turn goes on only in
\ PAUSE, which KEY and all that waits for the network say too. So between two PAUSEs nobody needs a lock.
\     ' JOB S" copy" RUN-TASK ( xt name u -- n | 0 )   JOB runs, at once, up to its first PAUSE. 0: there are 4 already
\     .TASKS                 who there is, who runs, who waits
\     n STOP-TASK            and waits until it is gone: PAUSE throws STOPPED in it, so its CATCH can clean up
\     n TASK? ( -- f )       is it still there?   n ASK-STOP   stops it, too, but does not wait
\ The main program is 0: the prompt, and what is started there. Ctrl-C is for it alone. A task that ends, by itself, by a
\ THROW or a fault, is gone, and nobody else is. One that says no PAUSE for half a second after a Ctrl-C ends by that.
\ A task has its own stacks, CATCH, BASE, STATE, HOLD, text that is interpreted, and 'PAUSE, see OURS. All else there is
\ once. So in a task: no KEY INKEY ACCEPT, no HERE , ALLOT : or other compiling, no QUIT and .S. What it prints goes to
\ USB only, if there is remote.fth. A buffer or a driver that two could use needs one owner: DESIGN.md has the list.
\ A house of words that goes has to stop its tasks before. The jobs of cores.fth are something else: they say no PAUSE,
\ or it does nothing there.
HEX
\ 8000 for each: a missing page, 3 pages data, a missing page, 3 pages return stack, and in its last 100 bytes who it is:
\ 0 the next in the ring, 4 its stacks while it waits, C its number or 0, 10 1: to be stopped, 14 what it runs,
\ 18 turns it had, 1C its name with the length, 30 its own variables, 60..83 phone search order
4 CONSTANT MOST-TASKS
: TASK-AT  ( i -- task ) 8000 * 127F00 + ;
100 BUFFER MAIN-TASK   MAIN-TASK 100 ERASE   MAIN-TASK MAIN-TASK !
VARIABLE RUNNING   MAIN-TASK RUNNING !
VARIABLE TASKS#    0 TASKS# !                \ the last number: none comes twice
: NO-TASKS ( -- ) MOST-TASKS FOR 0 R@ 1- TASK-AT C + ! NEXT ;   NO-TASKS
5707 CONSTANT STOPPED
VARIABLE 'MEANWHILE                         \ ( -- ) only web-os/tasks.fth needs it
: TO-WHOM  ( -- a ) S" TALKING" FIND DUP IF 4 + @ EXECUTE ELSE DROP BASE THEN ;
TO-WHOM CONSTANT USB-ONLY                    \ or BASE, if there is no such thing
CREATE OURS  BASE , SRC , SRC# , >IN , STATE , HANDLER , HOLD , HASTE , TASK# , 'PAUSE ,
USB-ONLY ,
B CONSTANT #OURS
: KEEP-OURS ( -- ) #OURS FOR R@ 1- 4 * DUP OURS + @ @  SWAP RUNNING @ + 30 + ! NEXT ;
: OURS-BACK ( -- ) #OURS FOR R@ 1- 4 * DUP RUNNING @ + 30 + @  SWAP OURS + @ ! NEXT ;

\ --- to change stacks: each word leaves its caller as the other one takes it up ---
: SWITCH-TO ( task -- )
  SP@ RUNNING @ 4 + !  RP@ RUNNING @ 8 + !  DUP RUNNING !  DUP 8 + @ RP!  4 + @ SP! DROP ;
: ALONE?   ( -- f ) RUNNING @ DUP @ = ;
: ENDED    ( n -- ) \ in the task, which is over: it leaves the ring, and nobody comes back here
  DUP 0= OVER STOPPED = OR IF DROP ELSE CR ." Task " RUNNING @ 1C + COUNT TYPE ."  ended: " . CR THEN
  1 ASKING !  RUNNING @ BEGIN DUP @ RUNNING @ = 0= WHILE @ REPEAT  RUNNING @ @ SWAP !
  0 RUNNING @ C + !  RUNNING @ @ SWITCH-TO ;
: FROM-NOTHING ( -- ) 0 STATE !  0 HANDLER !  0 HOLD !  0 HASTE !  0 SRC# !  0 >IN !
  USB-ONLY BASE = 0= IF 1 USB-ONLY ! THEN  RUNNING @ C + @ TASK# ! ;
: LAUNCH-IT ( task -- ) \ as SWITCH-TO, but it begins
  SP@ RUNNING @ 4 + !  RP@ RUNNING @ 8 + !  DUP RUNNING !  DUP RP!  3F00 - SP!
  FROM-NOTHING  0 ASKING !  RUNNING @ 14 + @ CATCH ENDED ;

\ --- PAUSE ---
: OURS?    ( -- f ) \ another core is on other stacks: there PAUSE does nothing
  RP@ RUNNING @ DUP MAIN-TASK = IF DROP F1000 100001 ELSE DUP 3F00 - SWAP 1+ THEN WITHIN ;
: ?DEEP    ( -- ) \ where no page can be missing
  RUNNING @ MAIN-TASK = IF EXIT THEN
  SP@ RUNNING @ 6E00 - U<  RP@ RUNNING @ 2E00 - U< OR IF ." Stack overflow" FAIL THEN ;
: OUR-TURN ( -- ) \ what was left for us meanwhile
  0 ASKING !  1 RUNNING @ 18 + +!  HOLD @ IF EXIT THEN
  TASK# @ 0= IF LATE @ IF BREAK THEN EXIT THEN
  RUNNING @ 10 + DUP @ ?DUP IF  1 HASTE !
    1 = IF 1000 SWAP ! STOPPED THROW THEN  -1 SWAP +!  ELSE DROP THEN ;   \ again after 1000 turns, if it still has not ended
: FORGOTTEN? ( task -- f ) 14 + @ DUP HERE U< 0=  \ but in a house of words, see reside.fth
  SWAP DUP 2A00000 2D00000 WITHIN  SWAP 4000000 4800000 WITHIN OR 0= AND ;
: NEXT-TASK ( -- )
  ALONE? ASKING @ OR IF EXIT THEN  OURS? 0= IF EXIT THEN  ?DEEP
  RUNNING @ @ DUP FORGOTTEN? IF 0 OVER C + !  @ RUNNING @ ! EXIT THEN
  1 ASKING !  KEEP-OURS  SWITCH-TO  OURS-BACK OUR-TURN ;
' NEXT-TASK 'PAUSE !

\ --- to start, to stop, to look ---
: RUN-TASK ( xt name u -- n | 0 )
  0 MOST-TASKS FOR R@ 1- TASK-AT DUP C + @ IF DROP ELSE NIP THEN NEXT
  ?DUP 0= IF 2DROP DROP 0 EXIT THEN  >R
  R@ 100 ERASE  RUNNING @ 60 + R@ 60 + 24 MOVE  10 MIN DUP R@ 1C + C!  R@ 1D + SWAP MOVE  R@ 14 + !
  1 TASKS# +!  TASKS# @ DUP R@ C + !
  RUNNING @ @ R@ !  R@ RUNNING @ !                            \ after us
  1 ASKING !  KEEP-OURS  R> LAUNCH-IT  OURS-BACK OUR-TURN ;
: TASK-OF  ( n -- task | 0 ) \ never the main program
  MAIN-TASK BEGIN @ DUP MAIN-TASK = 0= WHILE 2DUP C + @ = IF NIP EXIT THEN REPEAT 2DROP 0 ;
: TASK?    ( n -- f ) TASK-OF 0= 0= ;
: ASK-STOP ( n -- ) TASK-OF ?DUP IF 10 + DUP @ IF DROP ELSE 1 SWAP ! THEN THEN ;
: STOP-TASK ( n -- )
  DUP IF DUP TASK# @ = IF STOPPED THROW THEN THEN
  BEGIN DUP TASK? WHILE DUP ASK-STOP PAUSE REPEAT DROP ;
: .TASKS   ( -- )
  RUNNING @ BEGIN
    DUP C + @ . DUP 1C + COUNT DUP IF TYPE ELSE 2DROP ." main program" THEN
    DUP RUNNING @ = IF ."  runs" ELSE ."  waits" THEN  DUP 10 + @ IF ." , is to stop" THEN ." , turns: " DUP 18 + @ U. CR
  @ DUP RUNNING @ = UNTIL DROP ;
