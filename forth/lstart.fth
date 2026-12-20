\ SA_NODEFER. SIGNAL discards the kernel frame, restores the original Linux
\ sp and VM registers, and enters here with the signal number.
: RECOVER
  DUP 2 = IF ." ^C" ELSE
    DUP 4 = OVER 7 = OR OVER 8 = OR OVER B = OR IF ." CPU fault" ELSE BYE THEN
  THEN CR  S0 SP! 0 HANDLER ! 0 STATE ! 0 ASKING ! 0 HOLD ! DECIMAL QUIT ;
: LINUX   ['] RECOVER SAVEVM TRAPS RAWTTY PLATFORM TYPE CR DECIMAL QUIT ;
0 VP ! LINUX
