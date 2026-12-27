\ Evaluated in the same isolated browser page after the last sample.
\ The active Wasm module, compiled JS bodies and visible Forth dictionary.
HEX
: WSP-RANGES
  ." R64 " CODE0 @ U. CODE> @ U. INFO> @ INFO0 @ - INFO# / U.
  WB-AHEAD @ 0= WB-MAP @ 0= OR 0= IF WF-FUNC# @ ELSE 0 THEN U.
  WB-WORDS @ U. ERRS @ U. CR ;
: WSP-JS ( info -- ) DUP IFLAGS %NATIVE AND IF DROP EXIT THEN
  DUP 18 + @ DUP CODE0 @ CODE> @ WITHIN 0= IF 2DROP EXIT THEN
  ." J64 " U. DUP 2C + @ U. DUP 10 + @ U. DUP 14 + @ U.
  20 + @ ?DUP IF KEY>S S>TEXT 40 MIN TYPE THEN CR ;
: WSP-J ( start n -- )
  SWAP INFO# * INFO0 @ + SWAP FOR DUP INFO> @ U< 0= IF DROP R> DROP EXIT THEN
  DUP WSP-JS INFO# + NEXT DROP ;
\ BEGIN-CELLS puts each nested body on CODE-LATEST before the final
\ function word. Only that last word has an INFO entry.
: WSP-H ( from count -- )
  FOR DUP 0= IF DROP R> DROP EXIT THEN
    ." H64 " DUP 4 + @ U. CR @
  NEXT ." NEXT64 " U. CR ;
: WSP-HEAD ( ref -- xt|0 )
  DUP 0< IF 7FFFFFFF AND DUP WF-COUNT @ U< IF 10 * WF-HANDLES + @ ELSE DROP 0 THEN ELSE DROP 0 THEN ;
: WSP-WASM ( id -- )
  DUP 4 * WB-AHEAD @ + @ WSP-HEAD ?DUP IF ." F64 " U. U. CR EXIT THEN
  DUP WB-DESC DUP 4 + @ WSP-HEAD ?DUP IF NIP ." F64 " U. U. CR EXIT THEN
  @ DUP 0< IF 7FFFFFFF AND DUP WB-WORDS @ U< IF 4 * WB-WORDLIST + @ @ ." W64 " U. U. CR EXIT THEN THEN 2DROP ;
: WSP-W ( start n -- ) FOR DUP WF-FUNC# @ U< 0= IF DROP R> DROP EXIT THEN
  DUP WSP-WASM 1+ NEXT DROP ;
\ WF-TABLE emits CMP, B.HS default, ADR, ADD, BR x16, then N+1 B slots.
\ Inspect the instruction sequence only after the timed sample has ended.
: WSP-TABLE? ( adr -- )
  DUP 4 - @ FF00001F AND 54000002 =
  OVER 4 + @ FFE0FFFF AND 8B204A10 = AND OVER 8 + @ D61F0200 = AND IF
    DUP 4 - @ 5 RSHIFT 7FFFF AND 4 -
    DUP 5 WF-CODE-MAX WITHIN IF
      ." BT64 " SWAP 8 - U. U. CR EXIT THEN DROP
  THEN DROP ;
: WSP-TABLES ( -- )
  CODE> @ CODE0 @ - 14 U< IF EXIT THEN
  CODE0 @ 8 + CODE> @ 8 - OVER - 4 / FOR
    DUP @ 10000070 = IF DUP WSP-TABLE? THEN 4 +
  NEXT DROP ;
: WSP-N ( from count -- )
  FOR DUP 0= IF DROP R> DROP EXIT THEN ." N64A " DUP 4 + @ U.
  DUP 8 + COUNT 3F AND TYPE CR @ NEXT ." NEXT64 " U. CR ;
