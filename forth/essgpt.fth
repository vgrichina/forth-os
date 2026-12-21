\ Read-only encrypted partition on the current DRIVE. After files.fth and essblock.fth.
DECIMAL
: EG-META? ( entry -- f )
  PART-TYPE DROP S" 19a710a2-b3ca-11e4-b026-10604b889dcf" SAME? ;
: EG-EXPAND? ( entry -- f )
  PART-TYPE DROP S" 193d1ea4-b3ca-11e4-b075-10604b889dcf" SAME? ;

VARIABLE EG-FIRST VARIABLE EG-COUNT VARIABLE EG-DRIVE VARIABLE EG-ACTIVE
0 EG-ACTIVE !
16 BUFFER EG-SECRET
64 BUFFER EG-PROBE
: EG-EXT? ( -- f ) \ supported block size and a nonempty filesystem fitting this partition
  EG-PROBE 56 + W@ 61267 = EG-PROBE 24 + @ 3 U< AND 0= IF 0 EXIT THEN
  EG-PROBE 4 + @ DUP 0= IF DROP 0 EXIT THEN
  EG-COUNT @ EG-PROBE 24 + @ 1+ RSHIFT SWAP U< 0= ;
: EG-GET ( relative dst -- )
  SWAP EG-FIRST @ + SWAP 512 EG-DRIVE @ EXECUTE ;
: EG-READ ( absolute dst bytes -- )
  >R OVER EG-FIRST @ U< IF
    OVER EG-FIRST @ SWAP - R@ 9 RSHIFT R@ 511 AND IF 1+ THEN U< IF -751 THROW THEN
  ELSE
    OVER EG-FIRST @ - EG-COUNT @ U< IF
      SWAP EG-FIRST @ - SWAP R> EB-READ EXIT THEN
  THEN R> EG-DRIVE @ EXECUTE ;
: EG-RUN ( slot key-provider body -- )
  >R >R GPT-ENTRY DUP 0= IF -760 THROW THEN
  DUP EG-EXPAND? 0= IF -760 THROW THEN
  DUP PART-SPAN DUP 4 U< IF -760 THROW THEN EG-COUNT ! EG-FIRST !
  PART-GUID EG-SECRET R> EXECUTE 0= IF -761 THROW THEN
  EG-COUNT @ EG-SECRET ['] EG-GET 0 EB-OPEN EG-SECRET 16 WIPE
  ['] EG-READ DRIVE ! 0 #PARTS !
  \ Check the ext magic before invoking the caller. CBC provides no authentication.
  2 EG-PROBE 64 EB-READ
  EG-EXT? EG-PROBE 64 WIPE 0= IF -762 THROW THEN
  R> EXECUTE ;
: EG-WITH ( slot key-provider body -- )
  EG-ACTIVE @ EB-COUNT @ OR IF -763 THROW THEN
  -1 EG-ACTIVE ! DRIVE @ EG-DRIVE !
  ['] EG-RUN CATCH DUP IF >R DROP 2DROP R> THEN
  EG-DRIVE @ DRIVE ! 0 #PARTS ! EB-CLOSE EG-SECRET 16 WIPE
  0 EG-ACTIVE ! THROW ;

\ Resolve by GUID each time, even if a disk was repartitioned or slots changed.
36 BUFFER EG-ID
: EG-BY-ID ( guid u key-provider body -- )
  EG-ACTIVE @ IF -763 THROW THEN
  >R >R 36 = 0= IF -760 THROW THEN EG-ID 36 MOVE
  GPT-COUNT FOR R@ 1- GPT-ENTRY ?DUP IF
    PART-GUID DROP EG-ID 36 SAME? IF R> 1- R> R> EG-WITH EXIT THEN
  THEN NEXT -760 THROW ;
