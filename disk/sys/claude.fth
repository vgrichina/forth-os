\ claude.fth: talk to Claude Code on the host, over COM2.
\   CLAUDE how do I draw a box?     ask; Esc stops the answer
\   DOIT                            run the Forth code in the last answer
\ The other end is tools/claude.js. Answers end with byte 4, and code in
\ them is between bytes E and F.
HEX
: RX?     2FD PC@ 1 AND ;
: RX      2F8 PC@ ;
: TX      ( c -- ) BEGIN 2FD PC@ 20 AND UNTIL 2F8 PC! ;
113000 CONSTANT CODE-BUF
VARIABLE CODE#
VARIABLE CODING
: HEAR    ( c -- )
  DUP E = IF DROP 0 CODE# ! 1 CODING ! ELSE
  DUP F = IF DROP 0 CODING ! ELSE
    CODING @ IF DUP CODE-BUF CODE# @ + C! 1 CODE# +! THEN EMIT
  THEN THEN ;
: HUSH    1B TX 3E8 FOR BEGIN RX? WHILE RX DROP REPEAT 1 MS NEXT ;
: CLAUDE
  A PARSE  2FD PC@ FF = IF 2DROP ." No COM2" CR EXIT THEN
  0 CODE# ! 0 CODING !  FOR COUNT TX NEXT DROP A TX
  BEGIN
    RX? IF RX DUP 4 = IF DROP EXIT THEN HEAR THEN
  INKEY 1B = UNTIL  HUSH CR ." Stopped" CR ;
: DOIT    DECIMAL CODE-BUF CODE# @ EVAL ;
DECIMAL
