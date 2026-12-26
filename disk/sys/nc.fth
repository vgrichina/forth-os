\ nc.fth: a Norton Commander lookalike. Loaded by init.fth.
HEX

\ --- directory records, 80 bytes: class, name (0-terminated), raw entry ---
\ class: 1 = "..", 2 = directory, 3 = file, so comparing bytes sorts them
: ENTRY   ( rec -- entry ) 60 + ;
: BEFORE? ( rec rec -- f )
  BEGIN 2DUP C@ UPC SWAP C@ UPC OVER = AND WHILE 1+ SWAP 1+ SWAP REPEAT
  C@ UPC SWAP C@ UPC > ;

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
  NAME W@ DUP FF AND 2E = SWAP 2E2E = 0= AND  N @ FFF > OR IF DROP EXIT THEN
  N @ 80 * P @ + 8000 + >R
  R@ ENTRY 20 MOVE  NAME R@ 1+ 5E MOVE  0 R@ 5F + C!
  R@ ENTRY B + C@ 10 AND IF NAME C@ 2E = IF 1 ELSE 2 THEN ELSE 3 THEN R@ C!
  N @ BEGIN DUP IF R@ OVER 1- REC @ BEFORE? ELSE 0 THEN WHILE
    DUP 1- REC @ OVER REC ! 1-
  REPEAT R> SWAP REC !  1 N +! ;
: READDIR 0 CUR ! 0 TOP ! 0 N ! DIR @ ['] INSERT EACH ;
: GO      ( n -- ) \ move the selection, scroll to keep it visible
  CUR @ + N @ 1- MIN 0 MAX CUR !
  TOP @ CUR @ MIN CUR @ 35 - MAX TOP ! ;
60 BUFFER PICKED
: REFRESH \ files may have changed: stay on the same name, or else the same place
  0 DIRTY !  2 FOR  0 PICKED C!
    N @ IF THIS 1+ PICKED 5F MOVE THEN  CUR @ READDIR GO
    N @ FOR R@ 1- REC @ 1+ PICKED 5F SAME? IF R@ 1- CUR ! THEN NEXT  0 GO  OTHER NEXT ;
: CHDIR   ( rec -- ) \ then select the directory we came from
  DIR @ SWAP
  DUP C@ 1 = IF PATH Z + BEGIN 1- DUP C@ 5C = UNTIL 0 SWAP C!
  ELSE DUP 1+ Z 1+  PATH Z + 5C OVER C! 1+  SWAP MOVE THEN
  ENTRY CLUSTER DIR !  READDIR
  N @ FOR DUP R@ 1- REC @ ENTRY CLUSTER = IF R@ 1- CUR ! THEN NEXT DROP  0 GO ;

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
  ?DUP IF 10 PUT TYPE 11 PUT ELSE DROP DUP ENTRY 1C + @ 9 U.R THEN SPACE
  ENTRY 18 + W@ DUP 1F AND A .2 2D PUT  DUP 5 RSHIFT F AND A .2 2D PUT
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
    7 COLOR B R@ - 2 U.R  R@ 8 = R@ 1 = OR R@ 5 7 WITHIN OR IF 30 ELSE 38 THEN COLOR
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
VARIABLE POINT              \ word for F1, which fingers count as on the phone, or 0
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

\ --- user screen: what programs and the REPL print, kept under the panels ---
112000 CONSTANT USER
VARIABLE USERPOS
: KEEP    VGA USER FA0 MOVE POS @ USERPOS ! ;
: RESTORE USER VGA FA0 MOVE USERPOS @ POS ! 7 COLOR 1 ECHO ! DECIMAL ;
: ANY-KEY 0 ECHO ! CR 70 COLOR ."  Press any key " 7 COLOR KEY DROP ;
: SAY     ( a u -- ) \ the command about to run, as if typed there
  RESTORE POS @ 50 MOD IF CR THEN .PATH 3E EMIT TYPE CR ;
: GUARDED EVAL ?STACK ;
: RUN     ( a u -- )
  DIR @ CWD !  ['] GUARDED CATCH IF S0 SP! THEN  0 STATE !
  7 COLOR KEEP ANY-KEY REFRESH ;

\ --- actions ---
: DIR?    ( -- f ) THIS C@ 3 < ;
: LOAD    ( -- a u ) \ a file of the store is described: it may have 100 MB
  EXTRA-ROOT @ IF DIR @ EXTRA-ROOT @ CLUSTER = IF THIS ENTRY EXTRA-ROOT 4 + @ EXECUTE EXIT THEN THEN  DIR @ WD !  THIS 1+ Z LOOKUP FETCH ;   \ it may have been written since READDIR
: OPEN
  DIR? IF THIS CHDIR EXIT THEN
  THIS 1+ Z + 4 - S" .fth" SAME? IF
    THIS 1+ Z SAY  DP @ >R LATEST @ >R
    LOAD RUN  R> LATEST ! R> DP !   \ forget its words
  ELSE LOAD VIEW THEN ;
: LOOK    DIR? IF THIS CHDIR ELSE LOAD VIEW THEN ;
: ASK     ( verb u -- f ) \ set FROM and TO for cp.fth; false = cancelled
  DIR @ CWD !  THIS 1+ Z FROM# ! FROM !  SOURCE DROP
  7 COLOR 730 50 BLANKS TYPE  FROM @ FROM# @ 14 MIN TYPE
  ."  to (Enter = other panel, Esc = cancel): "
  KEY DUP 1B = IF DROP 0 EXIT THEN  UNGET !
  TIB 100 ACCEPT DUP TO# !  IF TIB ELSE OTHER DIR @ OTHER THEN TO !  -1 ;
: COPY-TO S" Copy " ASK IF COPY REFRESH THEN ;
: MOVE-TO S" Move " ASK IF RENMOV REFRESH THEN ;
: TRY     ( xt -- ) N @ IF CATCH IF ANY-KEY REFRESH THEN ELSE DROP THEN ;
: COMMAND K @ UNGET ! TIB 100 ACCEPT ?DUP IF TIB SWAP 2DUP SAY RUN THEN ;
: BY      ( key n -- ) SWAP K? AND GO ;
: F1       POINT @ ?DUP IF EXECUTE THEN ;
: PANES
  BEGIN
    SHOW CURSOR BEGIN CLOCK  DIRTY @ IF REFRESH SHOW CURSOR THEN  INKEY ?DUP UNTIL K !
    BB K? IF F1 THEN
    C8 -1 BY  D0 1 BY  CB -12 BY  CD 12 BY
    C9 -36 BY  D1 36 BY  C7 -1000 BY  CF 1000 BY
    9 K? IF OTHER THEN
    D K? IF ['] OPEN TRY THEN
    BD K? IF ['] LOOK TRY THEN
    BF K? IF ['] COPY-TO TRY THEN
    C0 K? IF ['] MOVE-TO TRY THEN
    K @ 20 7F WITHIN IF ['] COMMAND CATCH DROP THEN
  C4 K? F K? OR UNTIL ;     \ F10 or Ctrl-O; Ctrl-C works too
: NC      KEEP REFRESH ['] PANES CATCH DROP RESTORE ;

: START   ( x -- ) X0 ! 0 DIR ! 3A43 PATH ! READDIR ;  \ 3A43 = "C:"
: HOME    200000 P ! OTHER 28 START OTHER 0 START ;
HOME
' NC PANELS !               \ Ctrl-O in the REPL comes back here
DECIMAL
