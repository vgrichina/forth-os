\ nc.fth: a Norton Commander lookalike.

\ --- panels: two 1 MB areas. Fields, sorted record pointers, records ---
VARIABLE P  200000 P !
: OTHER   P @ 100000 XOR P ! ;
: DIR     P @ ;             \ cluster
: CUR     P @ 4 + ;         \ selected file
: TOP     P @ 8 + ;         \ first file shown
: N       P @ C + ;
: X0      P @ 10 + ;        \ left edge
: PATH    P @ 20 + ;
: REC     ( i -- a ) 2* 2* P @ + 200 + ;
: THIS    ( -- rec ) CUR @ REC @ ;

: INSERT  ( entry -- ) \ insert in order; skips dot files, keeps ..
  NAME C@ 0= IF DUP SHORT THEN
  NAME W@ DUP FF AND 2E = SWAP 2E2E = 0= AND  N @ FFF > OR IF DROP EXIT THEN
  N @ 80 * P @ + 8000 + >R
  R@ 60 + 20 MOVE  NAME R@ 1+ 5E MOVE  0 R@ 5F + C!
  R@ 6B + C@ 10 AND IF NAME C@ 2E = IF 1 ELSE 2 THEN ELSE 3 THEN R@ C!
  N @ BEGIN DUP IF R@ OVER 1- REC @ BEFORE? ELSE 0 THEN WHILE
    DUP 1- REC @ OVER REC ! 1-
  REPEAT R> SWAP REC !  1 N +! ;
: READDIR
  0 CUR ! 0 TOP ! 0 N !  DIR @ BUF CHAIN 0 SWAP !  NAME 400 ERASE
  BUF BEGIN DUP C@ WHILE
    DUP C@ E5 = 0= IF
      DUP B + C@ DUP F = IF DROP DUP LONG ELSE
        8 AND 0= IF DUP INSERT THEN NAME 400 ERASE
      THEN
    THEN 20 +
  REPEAT DROP ;
: GO      ( n -- ) \ move the selection, scroll to keep it visible
  CUR @ + N @ 1- MIN 0 MAX CUR !
  TOP @ CUR @ MIN CUR @ 35 - MAX TOP ! ;
: CHDIR   ( rec -- ) \ then select the directory we came from
  DIR @ SWAP
  DUP C@ 1 = IF PATH Z + BEGIN 1- DUP C@ 5C = UNTIL 0 SWAP C!
  ELSE DUP 1+ Z 1+  PATH Z + 5C OVER C! 1+  SWAP MOVE THEN
  CLUSTER DIR !  READDIR
  N @ FOR DUP R@ 1- REC @ CLUSTER = IF R@ 1- CUR ! THEN NEXT DROP  0 GO ;

\ --- drawing ---
VARIABLE HOT                \ drawing the active panel?
: COLOR   ATTR ! ;
: PAT     ( x y -- ) SWAP X0 @ + SWAP AT ;
: FIT     ( z width -- ) FOR DUP C@ ?DUP IF PUT 1+ ELSE SPACE THEN NEXT DROP ;
: BAR     ( y pattern -- ) \ pattern bytes: left, fill, divider, right
  SWAP 0 SWAP PAT  DUP 18 RSHIFT PUT
  3 FOR C FOR DUP 10 RSHIFT PUT NEXT DUP R@ 1 = 0= 8 AND RSHIFT PUT NEXT DROP ;
: .PATH   PATH Z TYPE PATH 2 + C@ 0= IF 5C PUT THEN ;
: .2      ( n base -- ) U/MOD .DIGIT .DIGIT ;
: .FILE   ( slot -- )
  DUP TOP @ + DUP N @ < IF
    DUP CUR @ = HOT @ AND IF 30 ELSE DUP REC @ C@ 3 = IF 1B ELSE 1F THEN THEN
    COLOR REC @ 1+ SWAP 12 /MOD D * 1+ SWAP 2 + PAT C FIT
  ELSE 2DROP THEN ;
: .INFO   ( rec -- ) \ name, size, date
  1B COLOR 1 15 PAT  DUP 1+ 14 FIT
  DUP C@ 1 = IF S" UP--DIR" ELSE DUP C@ 2 = IF S" SUB-DIR" ELSE 0 0 THEN THEN
  ?DUP IF 10 PUT TYPE 11 PUT ELSE DROP DUP SIZE 9 U.R THEN SPACE
  78 + W@ DUP 1F AND A .2 2D PUT  DUP 5 RSHIFT F AND A .2 2D PUT
  9 RSHIFT 50 + 64 MOD A .2 ;
: PANEL   ( active -- )
  HOT !  1B COLOR  0 C9CDD1BB BAR  13 FOR R@ BA20B3BA BAR NEXT
  14 C7C4C1B6 BAR  15 BA2020BA BAR  16 C8CDCDBC BAR
  1E COLOR 3 FOR R@ D * 8 - 1 PAT ." Name" NEXT
  HOT @ IF 30 ELSE 1B THEN COLOR
  26 PATH Z NIP - 2 MAX 1 RSHIFT 0 PAT SPACE .PATH SPACE
  36 FOR R@ 1- .FILE NEXT  N @ IF THIS .INFO THEN ;
: KEYBAR  \ gray labels do nothing yet
  S" Help  Menu  View  Edit  Copy  RenMovMkdir DeletePullDnQuit  " DROP
  0 18 AT A FOR
    7 COLOR B R@ - 2 U.R  R@ 8 = R@ 1 = OR IF 30 ELSE 38 THEN COLOR
    DUP 6 TYPE 6 +
  NEXT DROP ;
: SHOW
  DECIMAL 0 ECHO !  OTHER 0 PANEL OTHER -1 PANEL KEYBAR
  7 COLOR 730 50 BLANKS .PATH 3E PUT ;
: CMOS    ( reg -- bcd ) 70 PC! 71 PC@ ;
: CLOCK   POS @ ATTR @ 30 COLOR 4B 0 AT 4 CMOS 10 .2 3A PUT 2 CMOS 10 .2
          ATTR ! POS ! ;

\ --- viewer ---
VARIABLE K                  \ last key
VARIABLE END                \ of the text at BUF
: K?      ( c -- f ) K @ = ;
: TEXTROW ( a y -- a' )
  0 SWAP AT  POS @ 50 + >R
  BEGIN DUP END @ < IF COUNT ELSE A THEN DUP A = 0= WHILE
    POS @ R@ < IF 20 MAX PUT ELSE DROP THEN
  REPEAT DROP R> DROP ;
: FWD     ( a -- a' )
  DUP BEGIN DUP END @ < IF COUNT A = ELSE -1 THEN UNTIL
  DUP END @ < IF NIP ELSE DROP THEN ;
: BACK    ( a -- a' )
  1- BEGIN DUP BUF > IF DUP 1- C@ A = 0= ELSE 0 THEN WHILE 1- REPEAT BUF MAX ;
: VIEW    ( a u -- ) \ arrows and PgUp/PgDn; any other key leaves
  OVER + END !
  BEGIN
    1B COLOR PAGE DUP 19 FOR 19 R@ - TEXTROW NEXT DROP 7D0 POS !
    0 F CRTC 8 E CRTC       \ cursor off screen
    BEGIN INKEY ?DUP UNTIL K !
    C8 K? IF BACK THEN  D0 K? IF FWD THEN
    C9 K? IF 18 FOR BACK NEXT THEN  D1 K? IF 18 FOR FWD NEXT THEN
    C8 K? D0 K? OR C9 K? OR D1 K? OR 0=
  UNTIL DROP ;

\ --- actions ---
: PAUSE   0 ECHO ! CR 70 COLOR ."  Press any key " 7 COLOR KEY DROP ;
: RUN     ( a u -- ) \ run text on a clean screen, whatever it does
  DECIMAL 1 ECHO ! 7 COLOR PAGE
  ['] EVALUATE CATCH DROP  S0 SP! 0 STATE ! PAUSE ;
: LOAD    ( rec -- a u )
  DUP SIZE DUP 400000 > OVER 0< OR IF S" TOO BIG" ERROR THEN
  DUP IF SWAP CLUSTER BUF CHAIN DROP ELSE NIP THEN BUF SWAP ;
: DIR?    ( -- f ) THIS C@ 3 < ;
: OPEN
  DIR? IF THIS CHDIR EXIT THEN
  THIS LOAD  THIS 1+ Z + 4 - S" .fth" SAME? IF
    DP @ >R LATEST @ >R RUN R> LATEST ! R> DP !   \ forget its words
  ELSE VIEW THEN ;
: LOOK    DIR? IF THIS CHDIR ELSE THIS LOAD VIEW THEN ;
: TRY     ( xt -- ) N @ IF CATCH IF PAUSE THEN ELSE DROP THEN ;
: COMMAND K @ UNGET ! TIB 100 ACCEPT ?DUP IF TIB SWAP RUN THEN ;
: BY      ( key n -- ) SWAP K? AND GO ;
: START   ( x -- ) X0 ! 0 DIR ! 3A43 PATH ! READDIR ;  \ 3A43 = "C:"
: NC
  MOUNT OTHER 28 START OTHER 0 START
  BEGIN
    SHOW CURSOR BEGIN CLOCK INKEY ?DUP UNTIL K !
    C8 -1 BY  D0 1 BY  CB -12 BY  CD 12 BY
    C9 -36 BY  D1 36 BY  C7 -1000 BY  CF 1000 BY
    9 K? IF OTHER THEN
    D K? IF ['] OPEN TRY THEN
    BD K? IF ['] LOOK TRY THEN
    K @ 20 7F WITHIN IF COMMAND THEN
  C4 K? UNTIL
  7 COLOR PAGE 1 ECHO ! ;

." forth-os x86" CR
: MAIN    DISK? IF NC THEN DECIMAL QUIT ;
MAIN
