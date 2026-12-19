\ claude.fth: CLAUDE draw me a tree
\ Sends the line to Claude Code on the host over COM2, which answers in
\ text and by running Forth right here. Esc stops it while it is thinking,
\ Ctrl-C also while it runs something.
\ From the host: text to print, E code F to run, 6 to blink
\ the top right corner, 4 at the end.
\ From here: the question and a newline, results ending in 4, 1B to stop.
HEX
: RX?     2FD PC@ 1 AND ;
: RX      2F8 PC@ ;
: TX      ( c -- ) BEGIN 2FD PC@ 20 AND UNTIL 2F8 PC! ;
: TEXT>   ( c -- ) DUP 20 < IF DUP A = 0= IF DROP EXIT THEN THEN TX ;
113000 CONSTANT CODE-BUF
VARIABLE CODE#
: GET     ( -- ) \ code up to F
  0 CODE# ! BEGIN BEGIN RX? UNTIL RX DUP F = 0= WHILE
    CODE-BUF CODE# @ + C!  1 CODE# +!
  REPEAT DROP ;
: CHECKED EVAL ?STACK ;
: DO-CODE \ run it, with output copied to the host
  GET  DECIMAL ['] TEXT> TAP !
  CODE-BUF CODE# @ ['] CHECKED CATCH IF S0 SP! THEN
  0 TAP ! 0 STATE ! DECIMAL 4 TX ;
: .SCREEN \ for code run by Claude: the screen text, to the host only
  TAP @ IF 7D0 FOR
    7D0 R@ - DUP 50 MOD 0= IF A TX THEN  2* VGA + C@ 20 MAX TX
  NEXT THEN ;
: HEAR    ( c -- )
  DUP E = IF DROP DO-CODE ELSE
  DUP 6 = IF DROP VGA 9F + DUP C@ 70 XOR SWAP C! ELSE EMIT THEN THEN ;
: HUSH    1B TX 3E8 FOR BEGIN RX? WHILE RX DROP REPEAT 1 MS NEXT ;
: TALK
  BEGIN
    RX? IF RX DUP 4 = IF DROP EXIT THEN HEAR THEN
  INKEY 1B = UNTIL  HUSH CR ." Stopped" CR ;
: CLAUDE
  A PARSE  2FD PC@ FF = IF 2DROP ." No COM2" CR EXIT THEN
  FOR COUNT TX NEXT DROP A TX
  ['] TALK CATCH ?DUP IF 0 TAP ! HUSH THROW THEN ;
DECIMAL
