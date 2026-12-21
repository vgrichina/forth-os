\ tasks.fth: the words of forth/tasks.fth for the VM in JavaScript. Its machine code runs on JavaScript's own stack, which
\ nobody can leave and take up again. So here a task runs on top of the main program: RUN-TASK comes back when it has
\ ended, and in each of its PAUSEs the main program has its turn, which is one call of 'MEANWHILE. Hence one task at most,
\ and at the prompt it is done before you see the next ok.
HEX
VARIABLE 'MEANWHILE                         \ ( -- ) a piece of what the main program does while a task runs
VARIABLE TASKS#   0 TASKS# !
VARIABLE THE-TASK   0 THE-TASK !             \ its number, or 0
VARIABLE STOPPING                          \ 1: to be stopped
VARIABLE FELL   0 FELL !                     \ what was thrown in the main program's turn: it gets that after the task
VARIABLE TASK-XT   VARIABLE TASK-TURNS   CREATE TASK-NAME 14 ALLOT
5707 CONSTANT STOPPED
: TASK?    ( n -- f ) DUP THE-TASK @ = AND 0= 0= ;
: ASK-STOP ( n -- ) TASK? STOPPING @ 0= AND IF 1 STOPPING ! THEN ;
: MAIN-TURN ( -- ) LATE @ IF BREAK THEN  'MEANWHILE @ ?DUP IF EXECUTE THEN ;
: ?STOPPING ( -- )
  STOPPING @ ?DUP IF  1 HASTE !  1 = IF 1000 STOPPING ! STOPPED THROW THEN  -1 STOPPING +! THEN ;
: NEXT-TASK ( -- )
  TASK# @ 0= ASKING @ OR IF EXIT THEN
  TASK# @ >R BASE @ >R HOLD @ >R HASTE @ >R STATE @ >R
  0 TASK# ! DECIMAL 0 HOLD ! 0 HASTE ! 0 STATE !  1 TASK-TURNS +!
  ['] MAIN-TURN CATCH ?DUP IF FELL !  THE-TASK @ ASK-STOP THEN
  R> STATE ! R> HASTE ! R> HOLD ! R> BASE ! R> TASK# !  HOLD @ 0= IF ?STOPPING THEN ;
' NEXT-TASK 'PAUSE !
: A-TASK   ( -- ) THE-TASK @ TASK# !  0 HOLD !  0 HASTE !  TASK-XT @ EXECUTE ;
: RUN-TASK ( xt name u -- n | 0 )
  THE-TASK @ IF 2DROP DROP 0 EXIT THEN
  10 MIN DUP TASK-NAME C! TASK-NAME 1+ SWAP MOVE  TASK-XT !  1 TASKS# +! TASKS# @ THE-TASK !  0 STOPPING ! 0 TASK-TURNS ! 0 FELL !
  HOLD @ >R HASTE @ >R BASE @ >R
  ['] A-TASK CATCH  R> BASE ! R> HASTE ! R> HOLD !  0 TASK# !  0 THE-TASK !
  DUP 0= OVER STOPPED = OR IF DROP ELSE CR ." Task " TASK-NAME COUNT TYPE ."  ended: " . CR THEN
  FELL @ 0 FELL ! THROW  TASKS# @ ;
: STOP-TASK ( n -- ) \ from the main program's turn it can only be asked to
  DUP IF DUP TASK# @ = IF STOPPED THROW THEN THEN  ASK-STOP ;
: .TASKS   ( -- )
  ." 0 main program" TASK# @ IF ."  waits" ELSE ."  runs" THEN CR
  THE-TASK @ ?DUP IF . TASK-NAME COUNT TYPE TASK# @ IF ."  runs" ELSE ."  waits" THEN ." , turns: " TASK-TURNS @ U. CR THEN ;
