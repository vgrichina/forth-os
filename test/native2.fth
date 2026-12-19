\ The rest of the stitcher's test: deep recursion, TICK, CATCH, loops that Ctrl-C must stop
HEX : LOOPING BEGIN AGAIN ;  : STRAY NOWHERE V ! 1 V @ ! ;
' STRAY CATCH . ." LOOP?" ' LOOPING CATCH . CR
: DOWN ?DUP IF 1- RECURSE 1+ ELSE 0 THEN ;
1000 DOWN ." deep " . CR
: WAITS 0 STALE ! BEGIN STALE @ 2 > UNTIL ;  WAITS ." ticks " STALE @ 3 = . CR
: THROWER 5 FOR R@ 2 = IF 7 THROW THEN NEXT ;  : MIDDLE 1 2 3 THROWER 2DROP DROP ;
: CATCHER 9 FOR 64 ['] MIDDLE CATCH NIP + R@ 5 = IF R> + EXIT THEN NEXT 0 ;
CATCHER ." catch " . .S CR
: SAYS ." in " S" line" TYPE SPACE ;  SAYS SAYS CR
: FIND3 ( -- n ) 10 FOR R@ 3 = IF R> EXIT THEN NEXT 0 ;  FIND3 ." exit " . CR
: NEST 3 FOR 3 FOR R@ U. NEXT R@ U. NEXT ; NEST CR
VARIABLE VV  ' NEST VV !  : VIA VV @ EXECUTE ['] SAYS EXECUTE ['] DUP EXECUTE ; 8 VIA . . CR
: ENDLESS BEGIN 1 VV +! AGAIN ; 0 VV !
." LOOP?" ' ENDLESS CATCH . VV @ 1000 > . CR
: LOOPS2 BEGIN BEGIN VV @ 0= UNTIL AGAIN ; ." LOOP?" 0 VV ! ' LOOPS2 CATCH . CR
\ A program that is gone leaves neither its pieces nor its place for code
: AGAIN3  ( -- ) \ three times the same one
  3 FOR DP @ >R LATEST @ >R
    S" : OLD 1 ; #PIECE BIG D503201F ; : MANY OLD OLD + ; CREATE ROOMY 3000 ALLOT : LAST MANY MANY + 1 + ;" EVALUATE
    S" LAST ROOMY 3000 ERASE LAST + . " EVALUATE
  R> LATEST ! R> DP ! NEXT ;
NATIVE-OFF  : BIG ;  NATIVE-ON  AGAIN3 CR
\ A stack that runs away, which only the PC can tell
: OVERFLOWS S" : FOREVER 1 RECURSE DROP ; ' FOREVER CATCH . : DEEPER 1 >R RECURSE R> DROP ; ' DEEPER CATCH ." EVALUATE ;
: ?OVERFLOWS ARCH @ 1 = IF OVERFLOWS THEN ;  ?OVERFLOWS CR ." the end" CR
