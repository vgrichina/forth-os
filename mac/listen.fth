\ A hosted page waits for its next message between evaluations.
HEX 0 VP ! ' IDLE 'PAUSE !
\ Unlike the physical board this VM has no timer interrupt. Yield while
\ waiting so the parent can observe a page deadline during MS.
: MS ( n -- ) HZ 3E8 / * TICKS + BEGIN TICKS OVER - 0< WHILE PAUSE REPEAT DROP ;
: INSIDE R0 RP! BEGIN S0 SP! 200000 DUP 100000 HEAR ['] EVALUATE CATCH DROP AGAIN ;
400000 DP ! FIND-ROOM NATIVE-ON INSIDE
