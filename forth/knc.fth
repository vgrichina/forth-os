\ Kindle commander additions, included into the main commander before PANES.
HEX
VARIABLE KNC-DRAG-Y VARIABLE KNC-DRAGGED VARIABLE KNC-TAP-ID
: KNC-TOUCH
  E0 K? IF 0 KNC-DRAGGED ! TY @ KNC-DRAG-Y !
    TAP-CELL @ 50 MOD 28 / 28 * X0 @ = 0= IF OTHER 1 KNC-TAP-ID +! THEN EXIT THEN
  E1 K? IF KNC-DRAG-Y @ TY @ - 2E / DUP IF GO 1 KNC-DRAGGED ! 1 KNC-TAP-ID +! TY @ KNC-DRAG-Y ! ELSE DROP THEN EXIT THEN
  E2 K? IF KNC-DRAGGED @ 0= IF F1 THEN EXIT THEN
  E3 K? IF -3 GO THEN E4 K? IF 3 GO THEN
  1 KNC-TAP-ID +! ;
: KNC-HELP
  7 COLOR PAGE 0 1 AT ." File commander" CR CR
  ." Tap a file to select, tap again to open." CR
  ." Drag the panel or use the arrow keys to scroll." CR
  ." F3 View   F4 Edit   F5 Copy   F6 Rename / Move" CR
  ." F7 New directory   F8 Delete   F9 Menu" CR
  ." F10 Quit to console. Ctrl-O returns to panels." CR
  ." Esc or any key returns." 7CF POS ! KEY E0 = IF BEGIN KEY E2 = UNTIL THEN ;
: KNC-ASK ( a u -- n ) KVIEW-PROMPT ;
: KNC-MKDIR
  S" Directory name: " KNC-ASK DUP 0 > IF DIR @ CWD ! KVIEW-INPUT SWAP KNC-CREATE-DIR REFRESH ELSE DROP THEN ;
: KNC-DELETE
  THIS C@ 1 = IF EXIT THEN
  7 COLOR 730 50 BLANKS ." Delete " THIS 1+ Z TYPE ." ? y/N " KEY DUP 59 = SWAP 79 = OR IF
    DIR @ CWD ! THIS 1+ Z DIR? IF KNC-REMOVE-DIR ELSE ['] DISCARD SAFELY THEN REFRESH THEN ;
: KNC-MENU-ROW ( a u row -- )
  >R 16 R@ AT 24 SPACES 16 R@ AT B3 PUT SPACE TYPE 39 R> AT B3 PUT ;
: KNC-MENU-EDGE ( row -- ) 16 SWAP AT 24 FOR C4 PUT NEXT ;
: KNC-MENU
  7 COLOR 1 KNC-MENU-EDGE S" Commander menu" 2 KNC-MENU-ROW
  S" 1 Help" 3 KNC-MENU-ROW S" 2 View" 4 KNC-MENU-ROW
  S" 3 Edit" 5 KNC-MENU-ROW S" 4 Copy" 6 KNC-MENU-ROW
  S" 5 Rename / Move" 7 KNC-MENU-ROW S" 6 Mkdir" 8 KNC-MENU-ROW
  S" 7 Delete" 9 KNC-MENU-ROW S" 8 Quit" A KNC-MENU-ROW B KNC-MENU-EDGE
  7CF POS ! KEY DUP E0 = IF DROP BEGIN KEY E2 = UNTIL
    TAP-CELL @ 50 U/MOD 3 - SWAP 16 3A WITHIN OVER 8 U< AND IF 31 + ELSE DROP 0 THEN THEN
  DUP 31 39 WITHIN IF 31 - DUP 0= IF DROP BB ELSE DUP 7 = IF DROP C4 ELSE BC + THEN THEN K ! ELSE DROP 0 K ! THEN ;
