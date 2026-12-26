\ jsregexp.fth: RegExp. A pattern becomes a program (that is JavaScript), and this is the machine that runs it. See JS.md
HEX
\ --- the machine. It goes on until something does not fit, then back to the last choice that is left ---
\ A program: cells, addresses are bytes from its start. 0 how many registers, 4 how many groups, 8 a set that the first character
\ must be in or 0, C: 1 for whole characters (flags u, v), 2 begins with ^; the first instruction is at 10. A group has two registers: from, to.
\ A set: 8 cells of bits for those below 100, then how many ranges, and first and last of each
\ What there is to go back to, 3 cells each. The last says what: a program address with a place in the text, a range of places
\ ( +40000000 ), one more round of a lazy loop ( +20000000 ), or a register with its old value ( < 0 )
VARIABLE X-PC   VARIABLE X-AT   VARIABLE X-SP   VARIABLE X-REGS   VARIABLE X-TEXT   VARIABLE X-LEN   VARIABLE X-WIDE   VARIABLE X-PROG
VARIABLE X-END   VARIABLE X-BASE   VARIABLE X-DONE   VARIABLE X-S   ROOT X-ROOM
: X-CHAR  ( i -- c ) X-WIDE @ IF 2* X-TEXT @ + W@ ELSE X-TEXT @ + C@ THEN ;
: OPERAND ( -- n ) X-PC @ @ 4 X-PC +! ;
: GO-TO   ( address -- ) X-PROG @ + X-PC ! ;
: REG     ( r -- a ) 2 LSHIFT X-REGS @ + ;
: X-PLACES ( block -- ) \ registers first, then what to go back to
  DUP DUP 4 + @ + 4 + X-END !  10 + DUP X-REGS !  X-PROG @ @ 2 LSHIFT + X-BASE ! ;
: X-GROW  ( -- )
  X-SP @ X-BASE @ -  X-REGS @ 10 -  DUP 4 + @ DUP C00000 > IF S" Maximum call stack size exceeded" JS-RANGEERROR THEN     ( used old n )
  2* DUP 10 + %RAW ALLOC TUCK 4 + !                       ( used old new )
  OVER 10 + OVER 10 + 3PICK 4 + @ BYTES NIP  X-PLACES  X-BASE @ + X-SP ! ;
: X-PUSH  ( a b tag -- ) X-SP @ X-END @ U> IF X-GROW THEN  X-SP @ TUCK ! TUCK 4 + ! 8 + !  C X-SP +! ;          \ at 4 b, at 8 a
: REG!    ( n r -- ) X-SP @ X-BASE @ = 0= IF DUP REG @ OVER 80000000 OR 0 ROT ROT X-PUSH THEN REG ! ;
VARIABLE IS-C   VARIABLE IS-A
: IN-SET? ( c set -- f )
  OVER 100 U< IF OVER 5 RSHIFT 2 LSHIFT + @ SWAP 1F AND RSHIFT 1 AND EXIT THEN
  20 + IS-A ! IS-C !  0 IS-A @ @                          ( low high )        \ the first range that does not end before the character
  BEGIN 2DUP U< WHILE 2DUP + 1 RSHIFT  DUP 3 LSHIFT IS-A @ + 8 + @ IS-C @ < IF ROT DROP 1+ SWAP ELSE NIP THEN REPEAT DROP
  DUP IS-A @ @ U< IF 3 LSHIFT IS-A @ + 4 + @ IS-C @ > 0= ELSE DROP 0 THEN ;
: SURR?   ( c first -- f ) SWAP FC00 AND = ;
: JOIN-UP ( hi lo -- c ) DC00 - SWAP D800 - A LSHIFT + 10000 + ;
: WHOLE   ( i -- c n ) \ the character that begins there, below the end
  DUP X-CHAR DUP D800 SURR? IF OVER 1+ X-LEN @ < IF OVER 1+ X-CHAR DUP DC00 SURR? IF JOIN-UP NIP 2 EXIT THEN DROP THEN THEN NIP 1 ;
: WHOLE<  ( i -- c n ) \ the one that ends there, above 0
  1- DUP X-CHAR DUP DC00 SURR? IF OVER IF OVER 1- X-CHAR DUP D800 SURR? IF SWAP JOIN-UP NIP 2 EXIT THEN DROP THEN THEN NIP 1 ;
: X-SMALL ( c -- c ) DUP 41 5B WITHIN IF 20 OR THEN ;
VARIABLE X-FOLD                    \ 0 the characters as they are, 1 without looking at the size, 3 the same with u
: SAME-ONE? ( c c -- f )
  2DUP = IF 2DROP -1 EXIT THEN  X-FOLD @ DUP 0= IF NIP NIP EXIT THEN
  2 AND IF CAPITAL SMALL SWAP CAPITAL SMALL = EXIT THEN
  DUP CAPITAL DUP 80 < 2PICK 80 < 0= AND IF DROP ELSE NIP THEN SWAP  DUP CAPITAL DUP 80 < 2PICK 80 < 0= AND IF DROP ELSE NIP THEN = ;
: WORD?   ( i -- f ) \ letter, digit or _ . Two more with i and u
  DUP X-LEN @ U< 0= IF DROP 0 EXIT THEN  X-CHAR DUP 5F = OVER 30 3A WITHIN OR OVER X-SMALL 61 7B WITHIN OR
  X-FOLD @ 3 = IF OVER 17F = OR OVER 212A = OR THEN NIP ;
: LINE-END? ( i -- f ) X-CHAR DUP A = OVER D = OR SWAP 2028 - 2 U< OR ;

\ --- the instructions: -- 0, or -1: does not fit ---
: O-CHAR  ( c ) X-AT @ DUP X-LEN @ < IF X-CHAR OPERAND = IF 1 X-AT +! 0 EXIT THEN ELSE DROP THEN -1 ;
: X-SET   ( -- set ) OPERAND X-PROG @ + ;
: O-SET   ( set ) X-AT @ DUP X-LEN @ < IF X-CHAR X-SET IN-SET? IF 1 X-AT +! 0 EXIT THEN ELSE DROP THEN -1 ;
: O-SETU  ( set ) X-AT @ DUP X-LEN @ < IF WHOLE SWAP X-SET IN-SET? IF X-AT +! 0 EXIT THEN THEN DROP -1 ;
: O-CHAR< ( c ) X-AT @ DUP IF 1- X-CHAR OPERAND = IF -1 X-AT +! 0 EXIT THEN ELSE DROP THEN -1 ;
: O-SET<  ( set ) X-AT @ DUP IF 1- X-CHAR X-SET IN-SET? IF -1 X-AT +! 0 EXIT THEN ELSE DROP THEN -1 ;
: O-SETU< ( set ) X-AT @ DUP IF WHOLE< SWAP X-SET IN-SET? IF NEGATE X-AT +! 0 EXIT THEN THEN DROP -1 ;
: O-ELSE  ( address: if this does not work, there ) 0 X-AT @ OPERAND X-PUSH 0 ;
: O-JUMP  ( address ) OPERAND GO-TO 0 ;
: O-SAVE  ( r ) X-AT @ OPERAND REG! 0 ;
: O-FORGET ( from to: the groups inside of a loop begin again )
  OPERAND BEGIN DUP X-PC @ @ < WHILE DUP REG @ -1 = 0= IF -1 OVER REG! THEN 1+ REPEAT DROP 4 X-PC +! 0 ;
: O-ZERO  ( r ) 0 OPERAND REG! 0 ;
: X-HERE  ( -- address ) X-PC @ X-PROG @ - ;
: O-LOOP  ( r min max end lazy: once more? )
  OPERAND REG @  OPERAND OVER > IF DROP C X-PC +! 0 EXIT THEN  OPERAND < 0= IF OPERAND GO-TO 0 EXIT THEN
  OPERAND OPERAND IF 0 X-AT @ X-HERE X-PUSH GO-TO ELSE 0 X-AT @ ROT X-PUSH THEN 0 ;
: O-ROUND ( r ) OPERAND DUP REG @ 1+ OVER REG!  X-AT @ SWAP 1+ REG! 0 ;     \ one more, and where it begins
: O-MOVED? ( r min ) OPERAND DUP 1+ REG @ X-AT @ =  SWAP REG @ OPERAND > AND ;       \ rounds with nothing in them are not wanted
: O-BEGIN X-AT @ 0<> ;
: O-END   X-AT @ X-LEN @ = 0= ;
: O-LBEGIN X-AT @ DUP IF 1- LINE-END? 0= THEN ;
: O-LEND  X-AT @ DUP X-LEN @ = IF DROP 0 ELSE LINE-END? 0= THEN ;
: AT-WORD ( -- f ) OPERAND X-FOLD !  X-AT @ 1- WORD? X-AT @ WORD? = ;
: O-WORD  ( fold ) AT-WORD ;
: O-NOWORD ( fold ) AT-WORD 0= ;
: O-SAME  ( r fold back ) \ what a group found, again
  OPERAND DUP REG @ SWAP 1+ REG @ OVER -  OPERAND X-FOLD !  OPERAND >R                   ( from n   R: back )
  OVER 0< OVER 1 < OR IF R> DROP 2DROP 0 EXIT THEN  DUP WORKED
  X-AT @ R@ IF OVER - THEN                                ( from n at )
  DUP 0< OVER 3PICK + X-LEN @ > OR IF R> 2DROP 2DROP -1 EXIT THEN
  OVER FOR 2PICK R@ 1- + X-CHAR OVER R@ 1- + X-CHAR SAME-ONE? 0= IF R> DROP R> 2DROP 2DROP -1 EXIT THEN NEXT
  R> IF NIP ELSE + THEN X-AT ! DROP 0 ;
: O-LOOK  ( r no end: what follows has to fit here, or must not )
  OPERAND OPERAND OPERAND                                 ( r no end )
  X-AT @ 3PICK 1+ REG!  0 3PICK REG!  X-SP @ X-BASE @ - 3PICK REG !
  SWAP IF 0 X-AT @ ROT X-PUSH ELSE DROP THEN DROP 0 ;
: BACK-REG ( a -- ) DUP 4 + @ SWAP @ 7FFFFFFF AND REG ! ;
: O-LOOKED ( r no: it does )
  OPERAND OPERAND IF REG @ X-BASE @ + BEGIN DUP X-SP @ U< WHILE -C X-SP +! X-SP @ DUP @ 0< IF BACK-REG ELSE DROP THEN REPEAT DROP -1 EXIT THEN
  DUP REG @ X-BASE @ + DUP                                ( r to from )       \ no other way is tried: only old registers stay
  BEGIN DUP X-SP @ U< WHILE DUP @ 0< IF 2DUP SWAP C BYTES SWAP C + SWAP THEN C + REPEAT DROP X-SP !  1+ REG @ X-AT ! 0 ;
: SPAN    ( from to set -- i ) \ as many as are in the set
  >R BEGIN 2DUP < IF OVER X-CHAR R@ IN-SET? ELSE 0 THEN WHILE SWAP 1+ SWAP REPEAT R> 2DROP ;
VARIABLE X-LOW   VARIABLE X-M   VARIABLE X-MIN   VARIABLE X-MAX   VARIABLE X-U
: MANY    ( to tag -- f ) \ it went so far
  OVER X-LOW @ < IF 2DROP -1 EXIT THEN
  OPERAND 0= 2PICK X-LOW @ > AND IF X-LOW @ 2PICK ROT X-HERE OR X-PUSH ELSE DROP THEN  X-AT ! 0 ;
: O-MANY  ( set min max only: as many as there are. only: fewer are of no use )
  X-SET X-AT @ OPERAND OVER + X-LOW !                     ( set from )
  X-LEN @ OVER - OPERAND MIN OVER + ROT SPAN  DUP X-AT @ - WORKED  40000000 MANY ;
: O-MANYU ( the same for whole characters )
  X-SET X-M !  OPERAND X-MIN !  OPERAND X-MAX !  7FFFFFFF X-LOW !  X-AT @ 0                           ( at n )
  BEGIN DUP X-MIN @ = IF OVER X-LOW ! THEN
    DUP X-MAX @ < 2PICK X-LEN @ < AND IF OVER WHOLE SWAP X-M @ IN-SET? ELSE 0 0 THEN WHILE ROT + SWAP 1+ REPEAT
  DROP WORKED  50000000 MANY ;
: ONE-MORE ( at -- at' -1 | 0 )
  DUP X-LEN @ < 0= IF DROP 0 EXIT THEN  X-U @ IF DUP WHOLE SWAP ELSE 1 OVER X-CHAR THEN X-M @ IN-SET? IF + -1 ELSE 2DROP 0 THEN ;
: O-FEW   ( set min max whole: as few as will do )
  X-HERE  X-SET X-M !  OPERAND X-MIN !  OPERAND X-MIN @ - X-MAX !  OPERAND X-U !  X-AT @                ( address at )
  X-MIN @ BEGIN DUP WHILE SWAP ONE-MORE 0= IF 2DROP -1 EXIT THEN SWAP 1- REPEAT DROP
  X-MIN @ WORKED  DUP X-AT !  X-MAX @ IF X-MAX @ SWAP ROT 20000000 OR X-PUSH ELSE 2DROP THEN 0 ;
: O-OK    1 X-DONE ! 0 ;
: O-NEVER -1 ;
: O-PEEK  ( set whole address: no choice here, the next character decides )
  X-SET OPERAND OPERAND  X-AT @ DUP X-LEN @ < IF 2PICK IF WHOLE DROP ELSE X-CHAR THEN 3PICK IN-SET? ELSE DROP 0 THEN IF DROP ELSE GO-TO THEN 2DROP 0 ;
CREATE X-OPS   ' O-OK , ' O-CHAR , ' O-SET , ' O-SETU , ' O-CHAR< , ' O-SET< , ' O-SETU< , ' O-ELSE , ' O-JUMP , ' O-SAVE , ' O-FORGET , ' O-ZERO ,
  ' O-LOOP , ' O-ROUND , ' O-MOVED? , ' O-BEGIN , ' O-END , ' O-LBEGIN , ' O-LEND , ' O-WORD , ' O-NOWORD , ' O-SAME , ' O-LOOK , ' O-LOOKED ,
  ' O-MANY , ' O-MANYU , ' O-FEW , ' O-NEVER , ' O-PEEK ,

: NEXT-FITS? ( at -- f ) \ could the next instruction do something there?
  X-PC @ @ 4 = IF DUP X-LEN @ < IF X-CHAR X-PC @ 4 + @ = ELSE DROP 0 THEN ELSE DROP -1 THEN ;
: FEWER   ( a tag -- f ) \ one character less
  DUP FFFFFFF AND GO-TO  OVER 4 + @ SWAP 10000000 AND IF DUP WHOLE< NIP - ELSE                         ( a at )
    1- BEGIN 2DUP SWAP 8 + @ < 0= IF DUP NEXT-FITS? 0= ELSE 0 THEN WHILE 1- REPEAT THEN
  2DUP SWAP 8 + @ < IF 2DROP 0 EXIT THEN  DUP X-AT !
  2DUP SWAP 8 + @ > IF SWAP 4 + ! C X-SP +! ELSE 2DROP THEN -1 ;
: MORE-OF ( a tag -- f ) \ one more
  DFFFFFFF AND  DUP X-PROG @ + DUP @ X-PROG @ + X-M !  C + @ X-U !  10 + GO-TO
  DUP 4 + @ OVER 8 + @                                    ( a at left )
  BEGIN 1 WORKED >R ONE-MORE 0= IF R> 2DROP 0 EXIT THEN R> 1-  DUP IF OVER NEXT-FITS? 0= ELSE 0 THEN WHILE REPEAT
  OVER X-AT !  DUP IF 2PICK 8 + ! SWAP 4 + ! C X-SP +! ELSE 2DROP DROP THEN -1 ;
: X-BACK  ( -- ) \ to the last choice
  1 WORKED BEGIN  X-SP @ X-BASE @ = IF -1 X-DONE ! EXIT THEN
    -C X-SP +!  X-SP @ DUP @ DUP 0< IF DROP BACK-REG ELSE
      DUP 60000000 AND 0= IF GO-TO 4 + @ X-AT ! EXIT THEN
      DUP 20000000 AND IF MORE-OF ELSE FEWER THEN IF EXIT THEN THEN AGAIN ;
: X-RUN   ( -- f ) 0 X-DONE !  BEGIN X-PC @ @ X-OPS + @ 4 X-PC +! EXECUTE IF X-BACK THEN X-DONE @ UNTIL  X-DONE @ 0 > ;
: X-TRY   ( at -- f ) X-AT !  X-PROG @ @ FOR -1 R@ 1- REG ! NEXT  X-BASE @ X-SP !  10 GO-TO X-RUN ;
: MAY-BEGIN? ( at -- f ) \ below the end. Half of a character may begin one
  X-CHAR DUP D800 SURR? X-PROG @ C + @ 1 AND AND IF DROP -1 ELSE X-PROG @ DUP 8 + @ + IN-SET? THEN ;
: X-FIND  ( at only -- f ) \ a match that begins there; or later, if not only
  X-PROG @ C + @ 2 AND IF DROP DUP IF DROP 0 ELSE X-TRY THEN EXIT THEN
  IF X-TRY EXIT THEN
  BEGIN
    X-PROG @ 8 + @ IF DUP BEGIN DUP X-LEN @ < IF DUP MAY-BEGIN? 0= ELSE 0 THEN WHILE 1+ REPEAT
      TUCK SWAP - WORKED  DUP X-LEN @ < 0= IF DROP 0 EXIT THEN THEN
    DUP X-TRY IF DROP -1 EXIT THEN
    DUP X-LEN @ < WHILE  X-PROG @ C + @ 1 AND IF DUP WHOLE NIP + ELSE 1+ THEN REPEAT DROP 0 ;
ROOT X-SUBJECT   ROOT LAST-S   14 4 * BUFFER LAST-REGS     \ for RegExp.$1
: X-SETUP ( program s -- )
  DUP X-SUBJECT !  DUP C + X-TEXT !  DUP LEN X-LEN !  WIDE? X-WIDE !  X-PROG !
  X-PROG @ @ 2 LSHIFT 400 +  X-ROOM @ DUP IF 4 + @ DUP 20000 > IF DROP 0 THEN THEN  OVER U< IF 1800 + DUP 10 + %RAW ALLOC TUCK 4 + ! X-ROOM ! ELSE DROP THEN
  X-ROOM @ X-PLACES ;

\ --- for the JavaScript. The object: 10 program, 18 source, 20 flags, 28 names of groups, 30 lastIndex ---
NAME: $INDEX index   NAME: $INPUT input   NAME: $GROUPS groups   NAME: $LASTINDEX lastIndex
ROOT REGEXP-PROTO
ROOT RX-SHAPE
LIB: REGEXP-HELP
: PATTERN-SHAPE ( proto -- sh )
  DUP REGEXP-PROTO @ = IF
    RX-SHAPE @ ?DUP IF NIP EXIT THEN
    5 4 ROOT-SHAPE $LASTINDEX @ %W ADD-NAME DUP RX-SHAPE ! EXIT
  THEN 5 4 ROOT-SHAPE $LASTINDEX @ %W ADD-NAME ;
: NEW-PATTERN ( source flags proto -- o ) \ source: a string
  PATTERN-SHAPE 5 %PATTERN MADE >R  UNDEF R@ 10 + V!  %INT R@ 20 + V!  S>V R@ 18 + V!  UNDEF R@ 28 + V!  0 %INT R@ 30 + V!  R> ;
: P-RXNEW \ (new.target, source, flags)
  1 ARG DROP 2 ARG DROP  0 ARG OBJECT? IF 0 ARG DROP PROTO-FOR ?DUP 0= IF REGEXP-PROTO @ THEN ELSE REGEXP-PROTO @ THEN NEW-PATTERN O>V ;   3 M: rxNew
: P-SLOT  1 ARG>N 0 MAX 4 MIN 8 * 0 ARG DROP + 10 + V@ DUP %MINE = IF 2DROP TRUE THEN ;   2 M: slot       \ (pattern, number)
: P-RXSET \ (pattern, source, flags)
  0 ARG DROP >R  UNDEF R@ 10 + V!  1 ARG R@ 18 + V!  2 ARG R> 20 + V! UNDEF ;   3 M: rxSet
: P-RXCODE \ (pattern, program, names)
  1 ARG DROP DUP LENGTH DUP 2 LSHIFT DUP 10 + %RAW ALLOC TUCK 4 + ! >R                                     ( list n )
  FOR DUP R@ 1- SWAP LISTED >JS POPINT R> R@ OVER >R SWAP 1- 2 LSHIFT + 10 + ! NEXT DROP
  R> %MINE 0 ARG DROP 10 + V!  2 ARG 0 ARG DROP 28 + V! UNDEF ;   3 M: rxCode
ROOT X-TEMPLATE
: RX-SAME ( dest template -- )
  2DUP 10 + V@ ROT 10 + V!  28 + V@ ROT 28 + V! ;
: P-RXSAME ( -- v )
  0 ARG DROP 1 ARG DROP DUP 20 + @ 0= IF DUP X-TEMPLATE ! THEN RX-SAME UNDEF ;   2 M: rxSame
: RX-RESULT ( from only-there? -- v )
  X-FIND DUP IF
    X-REGS @ X-ROOM @ 10 + = 0= IF X-REGS @ 10 - X-ROOM ! THEN
    X-SUBJECT @ LAST-S !  14 FOR -1 R@ 1- 2 LSHIFT LAST-REGS + ! NEXT  X-REGS @ LAST-REGS X-PROG @ 4 + @ 1+ A MIN 3 LSHIFT BYTES THEN BOOL>V ;
: P-RXRUN \ (pattern, text, from, only there?)
  0 ARG DROP 10 + @ 10 +  1 ARG DROP FLAT X-SETUP  2 ARG>N 0 MAX X-LEN @ MIN 3 ARG TRUTH RX-RESULT ;   4 M: rxRun
: PART>V  ( from to s -- v ) >R 2DUP OR 0< IF R> DROP 2DROP UNDEF ELSE R> ROT ROT SUBTEXT S>V THEN ;
: REG?    ( r -- n ) DUP X-PROG @ @ U< IF REG @ ELSE DROP -1 THEN ;     \ -1 if there is no such one
: GROUP>V ( n -- v ) 2* DUP REG? SWAP 1+ REG? X-SUBJECT @ PART>V ;
: P-RXPLACE 0 ARG>N REG? %INT ;   1 M: rxPlace
: P-RXGROUP 0 ARG>N GROUP>V ;   1 M: rxGroup
: P-RXCOUNT X-PROG @ 4 + @ %INT ;   0 M: rxCount
: P-RXRESULT \ what exec gives
  X-PROG @ 4 + @ 1+ DUP NEW-ARRAY SWAP FOR R@ 1- GROUP>V 2PICK ELEMS R@ 8 * + V! NEXT >R
  0 REG @ %INT R@ $INDEX @ %WEC PUT  X-SUBJECT @ S>V R@ $INPUT @ %WEC PUT  UNDEF R@ $GROUPS @ %WEC PUT  R> O>V ;   0 M: rxResult
: P-RXLAST 0 ARG>N 0 MAX 9 MIN 3 LSHIFT LAST-REGS + DUP @ SWAP 4 + @ LAST-S @ DUP 0= IF 2DROP DROP $EMPTY @ S>V ELSE PART>V THEN ;   1 M: rxLast
: P-RXSIDE \ (left?) what stood beside it
  LAST-S @ 0= LAST-REGS @ 0< OR IF $EMPTY @ S>V EXIT THEN  0 ARG TRUTH IF 0 LAST-REGS @ ELSE LAST-REGS 4 + @ LAST-S @ LEN THEN LAST-S @ PART>V ;   1 M: rxSide
VARIABLE X-STAMP
: RX-PURE? ( o -- f ) \ plain pattern with unchanged prototype since rxStamp
  DUP C@ %PATTERN = SWAP SHAPE REGEXP-PROTO @ PATTERN-SHAPE = AND  X-STAMP @ JCTX 8 + @ = AND ;
: P-RXPURE 0 ARG DROP RX-PURE? BOOL>V ;   1 M: rxPure
\ Skip the JS conversion and exec path only when neither the subject
\ nor lastIndex can call user code. Keep the normal capture bookkeeping.
: P-RXTEST ( -- v )
  0 ARG %OBJ <> IF DROP UNDEF EXIT THEN
  DUP C@ %PATTERN <> IF DROP UNDEF EXIT THEN
  DUP 20 + @ OVER 34 + @ %INT <> OR OVER 14 + @ %MINE <> OR IF DROP UNDEF EXIT THEN
  DUP RX-PURE? 0= IF DROP UNDEF EXIT THEN
  1 ARG %STR <> IF 2DROP UNDEF EXIT THEN
  SWAP 10 + @ 10 + SWAP FLAT X-SETUP 0 0 RX-RESULT ;   2 M: rxTest
: P-RXSTAMP JCTX 8 + @ X-STAMP ! UNDEF ;   0 M: rxStamp
: P-CANON 0 ARG>N 0 MAX 10FFFF MIN DUP CAPITAL  1 ARG TRUTH IF SMALL ELSE DUP 80 < 2PICK 80 < 0= AND IF DROP DUP THEN THEN NIP %INT ;   2 M: canon     \ (character, u?)
: P-LOADU LOAD-UNICODE UNDEF ;   0 M: loadUnicode
: P-SMALL 0 ARG>N 0 MAX 10FFFF MIN SMALL %INT ;   1 M: small
TEXT{ REGEXPS
(function ($) { "use strict";
const { isObj, fn, toInt, toLen, sub, methods, define, slot, rxRun, rxNew, canon, capital, small, setGlobal, put } = $, RP = $.regexpProto;
const FLAGS = "dgimsuvy", D = 1, G = 2, I = 4, M = 8, DOT = 16, U = 32, V = 64, Y = 128;
const bitsOf = f => { let b = 0; for (let i = 0; i < f.length; i++) { const k = FLAGS.indexOf(f[i]); if (k < 0 || b >> k & 1) return -1; b |= 1 << k; } return b & U && b & V ? -1 : b; };
const textOf = b => { let r = ""; for (let k = 0; k < 8; k++) if (b >> k & 1) r += FLAGS[k]; return r; };

// sets of characters: first and last of each range, in order
const norm = l => { const n = l.length; let ok = true; for (let i = 2; i < n; i += 2) if (l[i] <= l[i - 1] + 1) { ok = false; break; } if (ok) return l;
  const p = []; for (let i = 0; i < n; i += 2) p.push([l[i], l[i + 1]]); p.sort((a, b) => a[0] - b[0]);
  const r = []; for (let i = 0; i < p.length; i++) { const a = p[i][0], b = p[i][1], k = r.length; if (k && a <= r[k - 1] + 1) { if (b > r[k - 1]) r[k - 1] = b; } else r.push(a, b); } return r; };
const invert = (l, max) => { const r = []; let from = 0; for (let i = 0; i < l.length; i += 2) { if (l[i] > from) r.push(from, l[i] - 1); from = l[i + 1] + 1; } if (from <= max) r.push(from, max); return r; };
const both = (a, b) => { const r = []; for (let i = 0, j = 0; i < a.length && j < b.length;) { const lo = a[i] > b[j] ? a[i] : b[j], hi = a[i + 1] < b[j + 1] ? a[i + 1] : b[j + 1]; if (lo <= hi) r.push(lo, hi); if (a[i + 1] < b[j + 1]) i += 2; else j += 2; } return r; };
const inside = (c, l) => { for (let i = 0; i < l.length; i += 2) if (c >= l[i] && c <= l[i + 1]) return true; return false; };
const digits = [48, 57], words = [48, 57, 65, 90, 95, 95, 97, 122], spaces = [9, 13, 32, 32, 160, 160, 5760, 5760, 8192, 8202, 8232, 8233, 8239, 8239, 8287, 8287, 12288, 12288, 65279, 65279], ends = [10, 10, 13, 13, 8232, 8233];
const cased = [65, 0x587, 0x10a0, 0x10ff, 0x13a0, 0x13fd, 0x1c80, 0x1cbf, 0x1d79, 0x1d7d, 0x1e00, 0x1fff, 0x2126, 0x2188, 0x24b6, 0x24e9, 0x2c00, 0x2d2d, 0xa640, 0xa7ff, 0xab53, 0xabbf, 0xff21, 0xff5a];
const odd = [[0xb5, 0x39c, 0x3bc], [0x17f, 83, 115], [0x3c2, 0x3a3, 0x3c3], [0x345, 0x399, 0x3b9, 0x1fbe], [0x3d0, 0x392, 0x3b2], [0x3d1, 0x398, 0x3b8, 0x3f4], [0x3d5, 0x3a6, 0x3c6], [0x3d6, 0x3a0, 0x3c0], [0x3f0, 0x39a, 0x3ba], [0x3f1, 0x3a1, 0x3c1], [0x3f5, 0x395, 0x3b5], [0x1e9b, 0x1e60, 0x1e61], [0x1c4, 0x1c5, 0x1c6], [0x1c7, 0x1c8, 0x1c9], [0x1ca, 0x1cb, 0x1cc], [0x1f1, 0x1f2, 0x1f3], [75, 107, 0x212a], [0xc5, 0xe5, 0x212b], [0x3a9, 0x3c9, 0x2126], [0xdf, 0x1e9e]];
const fold = (l, u) => { // with all that differ from these only in size
  const r = l.slice(), like = (c, d) => { if (canon(c, u) === canon(d, u)) r.push(d, d); };
  for (let i = 0; i < l.length; i += 2) { let a = l[i], b = l[i + 1];
    for (let c = a > 65 ? a : 65; c <= b && c <= 122; c++) if (c <= 90) r.push(c + 32, c + 32); else if (c >= 97) r.push(c - 32, c - 32);
    if (b >= 128) for (let k = 0; k < cased.length; k += 2) for (let c = Math.max(a, cased[k], 128), e = Math.min(b, cased[k + 1]); c <= e; c++) { const p = capital(c), q = small(c); if (p !== c) like(c, p); if (q !== c) like(c, q); }
    for (const o of odd) for (const c of o) if (c >= a && c <= b) for (const d of o) if (d !== c) like(c, d); }
  return norm(r); };

// a pattern as a tree. t: 0 a set s, 1 one after the other, 2 one or the other, 3 group n, 4 more than once, 5 a place, 6 what a group found, 7 looks from here
const parse = (src, flags) => {
  const u = (flags & (U | V)) !== 0, v = (flags & V) !== 0, max = u ? 0x10ffff : 0xffff, n = src.length; let at = 0, i = (flags & I) !== 0, m = (flags & M) !== 0, s = (flags & DOT) !== 0, groups = 0, named = false, total = 0; const names = [], refs = [];
  const fail = why => { throw new SyntaxError("Invalid regular expression: /" + src + "/" + textOf(flags) + ": " + why); };
  for (let k = 0, set = false; k < n; k++) { const c = src[k]; if (c === "\\") k++; else if (set) { if (c === "]") set = false; } else if (c === "[") set = true; else if (c === "(") { if (src[k + 1] !== "?") total++; else if (src[k + 2] === "<" && src[k + 3] !== "=" && src[k + 3] !== "!") { total++; named = true; } } }
  const code = () => { const c = u ? src.codePointAt(at) : src.charCodeAt(at); at += c > 0xffff ? 2 : 1; return c; };
  const one = (l, plain) => ({ t: 0, s: i && !plain ? fold(l, u) : l });
  const hex = k => { let r = 0; for (let j = 0; j < k; j++) { const d = "0123456789abcdef".indexOf((src[at + j] || "!").toLowerCase()); if (d < 0) return -1; r = r * 16 + d; } at += k; return r; };
  const isDigit = c => c >= "0" && c <= "9", number = () => { let r = 0; const a = at; while (isDigit(src[at])) r = r * 10 + +src[at++]; return at === a ? -1 : r; };
  const property = not => { let name = ""; if (src[at] !== "{") fail("Invalid property name"); const e = src.indexOf("}", at); if (e < 0) fail("Invalid property name"); name = src.slice(at + 1, e); at = e + 1; const l = $.unicode(name); if (!l) fail("Invalid property name"); return not ? invert(l, max) : l; };
  const setEscape = c => { // \d and the like: a set, or undefined
    if (c === "d") return digits; if (c === "D") return invert(digits, max); if (c === "s") return spaces; if (c === "S") return invert(spaces, max);
    if (c === "w" || c === "W") { const l = i && u ? fold(words, true) : words; return c === "w" ? l : invert(l, max); }
    if (u && (c === "p" || c === "P")) { at++; const l = property(c === "P"); at--; return l; } };
  const syntax = "^$\\.*+?()[]{}|/";
  const escape = inSet => { // behind \ : a character
    if (at >= n) fail("\\ at end of pattern"); const c = src[at];
    const k = "tnvfr".indexOf(c); if (k >= 0) { at++; return [9, 10, 11, 12, 13][k]; }
    if (c === "c") { const d = src[at + 1] || ""; if (d >= "a" && d <= "z" || d >= "A" && d <= "Z" || inSet && !u && (isDigit(d) || d === "_")) { at += 2; return d.charCodeAt(0) & 31; } if (u) fail("Invalid unicode escape"); return 92; }
    if (c === "0" && !isDigit(src[at + 1])) { at++; return 0; }
    if (c === "x") { at++; const h = hex(2); if (h >= 0) return h; if (u) fail("Invalid escape"); return 120; }
    if (c === "u") { at++; if (u && src[at] === "{") { let r = 0; const e = src.indexOf("}", at); if (e < at + 2) fail("Invalid Unicode escape"); for (at++; at < e;) { const h = hex(1); if (h < 0 || (r = r * 16 + h) > 0x10ffff) fail("Invalid Unicode escape"); } at++; return r; }
      const h = hex(4); if (h < 0) { if (u) fail("Invalid Unicode escape"); return 117; }
      if (u && h >= 0xd800 && h < 0xdc00 && src[at] === "\\" && src[at + 1] === "u") { const a = at; at += 2; const l = hex(4); if (l >= 0xdc00 && l < 0xe000) return (h - 0xd800) * 1024 + l - 0xdc00 + 0x10000; at = a; } return h; }
    if (u) { if (syntax.includes(c) || inSet && (c === "-" || v && "&!#%,:;<=>@`~".includes(c))) { at++; return c.charCodeAt(0); } fail("Invalid escape"); }
    if (c >= "0" && c <= "7") { let r = 0; for (let j = 0; j < 3 && src[at] >= "0" && src[at] <= "7" && r * 8 + +src[at] < 256; j++) r = r * 8 + +src[at++]; return r; }
    if (c === "k" && named && !inSet) fail("Invalid named reference"); return code(); };
  const member = () => { // of a class: a character, or a set
    if (src[at] !== "\\") return code(); at++; const c = src[at], l = setEscape(c); if (l) { at++; return l; } if (c === "b") { at++; return 8; } if (c === "-" && u) { at++; return 45; } return escape(true); };
  const klass = () => { // behind [
    let not = false, l = []; if (src[at] === "^") { not = true; at++; }
    if (v) l = nested(); else for (;;) { if (at >= n) fail("Unterminated character class"); if (src[at] === "]") break; const a = member();
      if (src[at] === "-" && at + 1 < n && src[at + 1] !== "]") { at++; const b = member(); if (isObj(a) || isObj(b)) { if (u) fail("Invalid character class"); l.push(45, 45); for (const x of [a, b]) if (isObj(x)) l.push(...x); else l.push(x, x); } else { if (a > b) fail("Range out of order in character class"); l.push(a, b); } }
      else if (isObj(a)) l.push(...a); else l.push(a, a); }
    at++; l = norm(l); if (i) l = fold(l, u); return not ? invert(l, max) : l; };
  const operand = () => { if (src[at] === "[") { at++; return klass(); } if (src[at] === "\\" && src[at + 1] === "q") { at += 2; if (src[at] !== "{") fail("Invalid escape"); const e = src.indexOf("}", at), l = []; if (e < 0) fail("Invalid character class"); for (const x of src.slice(at + 1, e).split("|")) { if (x.length !== 1) fail("strings in a class are not supported"); l.push(x.charCodeAt(0), x.charCodeAt(0)); } at = e + 1; return norm(l); }
    if ("()[]{}/-|".includes(src[at])) fail("Invalid character in character class"); const a = member(); if (isObj(a)) return a;
    if (src[at] === "-" && src[at + 1] !== "-") { at++; const b = member(); if (isObj(b)) fail("Invalid character class"); if (a > b) fail("Range out of order in character class"); return [a, b]; } return [a, a]; };
  const nested = () => { let l = []; for (let first = true; ; first = false) { if (at >= n) fail("Unterminated character class"); if (src[at] === "]") return l;
      const op = src[at] + src[at + 1]; if (op === "&&" || op === "--") { if (first) fail("Invalid set operation in character class"); at += 2; const b = norm(operand()); l = both(norm(l), op === "&&" ? b : invert(b, max)); } else l = l.concat(operand()); } };
  const name = () => { const e = src.indexOf(">", at); let r = ""; if (e < 0) fail("Invalid capture group name"); while (at < e) { let c = code(); if (c === 92) { if (src[at++] !== "u") fail("Invalid capture group name"); if (src[at] === "{") { const x = src.indexOf("}", at); c = parseInt(src.slice(at + 1, x), 16); at = x + 1; } else c = hex(4); } r += String.fromCodePoint(c); }
    at++; if (!plainName(r)) fail("Invalid capture group name"); return r; };
  const plainName = r => { if (!r || isDigit(r[0])) return false; for (let k = 0; k < r.length; k++) { const c = r.charCodeAt(k); if (c < 128 && !inside(c, words) && c !== 36) return false; } return true; };
  const all = () => { const l = [seq()]; while (src[at] === "|") { at++; l.push(seq()); } return l.length > 1 ? { t: 2, l } : l[0]; };
  const close = () => { if (src[at] !== ")") fail("Unterminated group"); at++; };
  const seq = () => { const l = []; while (at < n && src[at] !== "|" && src[at] !== ")") { const a = term(); if (a) l.push(a); } return l.length === 1 ? l[0] : { t: 1, l }; };
  const look = (k, not, back) => { at += k; const a = all(); close(); return { t: 7, a, not, back }; };
  const term = () => { const c = src[at], before = groups; let a, can = true;
    if (c === "^") { at++; return { t: 5, k: m ? 17 : 15 }; } if (c === "$") { at++; return { t: 5, k: m ? 18 : 16 }; }
    if (c === "(") { if (src[at + 1] !== "?") { at++; const g = ++groups; a = { t: 3, n: g, a: all() }; close(); }
      else { const d = src[at + 2], e = src[at + 3];
        if (d === ":") { at += 3; a = all(); close(); } else if (d === "=" || d === "!") { a = look(3, d === "!", false); can = !u; } else if (d === "<" && (e === "=" || e === "!")) { a = look(4, e === "!", true); can = false; }
        else if (d === "<") { at += 3; const w = name(), g = ++groups; names.push([w, g]); a = { t: 3, n: g, a: all() }; close(); }
        else { at += 2; let on = 0, off = 0, minus = false; for (; at < n && src[at] !== ":" && src[at] !== ")"; at++) { const k = "ims".indexOf(src[at]); if (src[at] === "-" && !minus) minus = true; else if (k < 0 || (on | off) >> k & 1) fail("Invalid group"); else if (minus) off |= 1 << k; else on |= 1 << k; }
          if (src[at] !== ":" || minus && !(on | off)) fail("Invalid group"); at++; const old = [i, m, s]; i = (i || on & 1) && !(off & 1); m = (m || on & 2) && !(off & 2); s = (s || on & 4) && !(off & 4); a = all(); close(); [i, m, s] = old; } } }
    else if (c === "[") { at++; a = { t: 0, s: klass() }; }
    else if (c === ".") { at++; a = { t: 0, s: s ? [0, max] : invert(ends, max) }; }
    else if (c === "\\") { at++; const d = src[at];
      if (d === "b" || d === "B") { at++; return { t: 5, k: d === "b" ? 19 : 20, f: i && u ? 3 : 0 }; }
      const l = setEscape(d); if (l) { at++; a = one(l, d !== "p" && d !== "P"); }
      else if (d >= "1" && d <= "9") { const old = at, k = number(); if (k <= total) { a = { t: 6, n: k, f: i ? u ? 3 : 1 : 0 }; } else { if (u) fail("Invalid escape"); at = old; const x = d >= "8" ? code() : escape(false); a = one([x, x]); } }
      else if (d === "k" && (u || named)) { at++; if (src[at] !== "<") fail("Invalid named reference"); at++; a = { t: 6, n: name(), f: i ? u ? 3 : 1 : 0 }; refs.push(a); }
      else { const x = escape(false); a = one([x, x]); } }
    else if (c === "*" || c === "+" || c === "?") fail("Nothing to repeat");
    else if (c === "{") { if (u) fail("Nothing to repeat"); const old = at; at++; if (braces()) fail("Nothing to repeat"); at = old + 1; a = one([123, 123]); }
    else if (u && (c === "}" || c === "]")) fail("Lone quantifier brackets"); else { const x = code(); a = one([x, x]); }
    let lo, hi; const q = src[at];
    if (q === "*") { lo = 0; hi = 2147483647; at++; } else if (q === "+") { lo = 1; hi = 2147483647; at++; } else if (q === "?") { lo = 0; hi = 1; at++; }
    else if (q === "{") { const old = at; at++; const b = braces(); if (!b) { if (u) fail("Incomplete quantifier"); at = old; return a; } [lo, hi] = b; if (lo > hi) fail("numbers out of order in {} quantifier"); } else return a;
    if (!can) fail("Invalid quantifier"); let lazy = false; if (src[at] === "?") { lazy = true; at++; } return { t: 4, a, lo, hi, lazy, from: before, to: groups }; };
  const braces = () => { const cut = x => x > 2147483647 ? 2147483647 : x; let a = number(), b = a; if (a < 0) return; if (src[at] === ",") { at++; b = src[at] === "}" ? 2147483647 : number(); if (b < 0) return; } if (src[at] !== "}") return; at++; return [cut(a), cut(b)]; };
  const tree = all(); if (at < n) fail("Unmatched ')'"); if (n > 50 && names.length > 500) fail("too many names");
  for (const r of refs) { r.n = names.filter(x => x[0] === r.n).map(x => x[1]); if (!r.n.length) fail("Invalid named capture referenced"); }
  const seen = names.map(x => x[0]); if (names.length > 1 && seen.some((x, k) => seen.indexOf(x) !== k) && !apart(tree, names)) fail("Duplicate capture group name");
  return { tree, groups, names, u }; };
const apart = (tree, names) => { // may groups have the same name? Only in different alternatives
  const nameOf = g => { for (const x of names) if (x[1] === g) return x[0]; }; let ok = true;
  const walk = a => { if (a.t === 3) { const w = nameOf(a.n), r = walk(a.a); if (w !== undefined) { if (r.includes(w)) ok = false; r.push(w); } return r; }
    if (a.t === 1) { const r = []; for (const x of a.l) for (const w of walk(x)) { if (r.includes(w)) ok = false; r.push(w); } return r; }
    if (a.t === 2) { const r = []; for (const x of a.l) for (const w of walk(x)) if (!r.includes(w)) r.push(w); return r; } return a.a ? walk(a.a) : []; };
  walk(tree); return ok; };

// what the machine gets
const least = a => { switch (a.t) { case 0: return 1; case 1: return a.l.reduce((n, x) => Math.min(n + least(x), 1), 0); case 2: return a.l.reduce((n, x) => Math.min(n, least(x)), 1); case 3: return least(a.a); case 4: return a.lo ? least(a.a) : 0; } return 0; };
const first = a => { // the set of characters that one of these begins with, or undefined
  switch (a.t) { case 0: return a.s; case 3: return first(a.a); case 4: return a.lo ? first(a.a) : undefined;
    case 1: { let r; for (const x of a.l) { if (x.t === 5 || x.t === 7) continue; const f = first(x); if (f) return r ? norm(r.concat(f)) : f; if (x.t !== 4 || !(x.lo === 0 && least(x.a))) return; const g = first(x.a); if (!g) return; r = r ? r.concat(g) : g; } return; }
    case 2: { let r = []; for (const x of a.l) { const f = first(x); if (!f) return; r = r.concat(f); } return norm(r); } } };
const generate = ({ tree, groups, u }) => {
  const code = [0, groups, 0, u ? 1 : 0], sets = [], where = Object.create(null); let regs = 2 * groups + 2;
  const setNumber = s => { const k = s.join(); let n = where[k]; if (n === undefined) { n = sets.length; sets.push([s, []]); where[k] = n; } return n; };
  const useSet = s => { sets[setNumber(s)][1].push(code.length); code.push(0); };
  const wide = s => u && s.length > 0 && s[s.length - 1] >= 0xd800, op = (k, ...more) => { code.push(k * 4); for (const x of more) code.push(x); }, here = () => code.length * 4;
  const hole = () => { code.push(0); return code.length - 1; }, fill = h => { code[h] = here(); };
  const only = (a, l) => { const f = first(a); if (f) for (const x of l) { const g = x && first(x); if (!g || both(f, g).length) return; } return f; }; // does the first character say that it must be this one?
  const choice = (f, back) => { if (f && !back) { code.push(28 * 4); useSet(f); code.push(wide(f) ? 1 : 0); } else op(7); return hole(); };
  const gen = (a, back, next) => { if (code.length > 1000000) throw new RangeError("Regular expression too large"); switch (a.t) {
    case 0: { const s = a.s; if (!s.length) op(27); else if (s.length === 2 && s[0] === s[1] && s[0] < (u ? 0xd800 : 0x10000)) op(back ? 4 : 1, s[0]); else { code.push(4 * ((back ? 5 : 2) + (wide(s) ? 1 : 0))); useSet(s); } break; }
    case 1: { const l = a.l; if (back) for (let i = l.length - 1; i >= 0; i--) gen(l[i], back); else for (let i = 0; i < l.length; i++) gen(l[i], back, i + 1 < l.length ? l[i + 1] : next); break; }
    case 2: { const outs = [], l = a.l; for (let i = 0; i < l.length; i++) if (i + 1 < l.length) { const h = choice(only(l[i], l.slice(i + 1)), back); gen(l[i], back, next); op(8); outs.push(hole()); fill(h); } else gen(l[i], back, next); outs.forEach(fill); break; }
    case 3: op(9, 2 * a.n + (back ? 1 : 0)); gen(a.a, back); op(9, 2 * a.n + (back ? 0 : 1)); break;
    case 5: if (a.k >= 19) op(a.k, a.f); else op(a.k); break;
    case 6: for (const n of isObj(a.n) ? a.n : [a.n]) op(21, 2 * n, a.f, back ? 1 : 0); break;
    case 7: { const r = regs; regs += 2; op(22, r, a.not ? 1 : 0); const h = hole(); gen(a.a, a.back); op(23, r, a.not ? 1 : 0); fill(h); break; }
    case 4: { const x = a.a, { lo, hi, lazy } = a; if (hi === 0) break;
      if (x.t === 0 && !back && x.s.length) { const w = wide(x.s);
        if (lazy) { code.push(26 * 4); useSet(x.s); code.push(lo, hi, w ? 1 : 0); }
        else { const f = next && first(next); code.push(w ? 25 * 4 : 24 * 4); useSet(x.s); code.push(lo, hi, f && !both(f, x.s).length ? 1 : 0); } break; }
      const clear = () => { if (a.to > a.from) op(10, 2 * a.from + 2, 2 * a.to + 2); };
      if (lo === 0 && hi === 1 && least(x)) { if (lazy) { op(7); const h = hole(); op(8); const e = hole(); fill(h); clear(); gen(x, back, next); fill(e); } else { const h = choice(only(x, [next]), back); clear(); gen(x, back, next); fill(h); } break; }
      if (lo === 0 && hi === 2147483647 && least(x) && !lazy) { const l = here(), h = choice(only(x, [next]), back); clear(); gen(x, back); op(8, l); fill(h); break; }
      const r = regs, l = (op(11, r), here()); regs += 2; op(12, r, lo, hi); const h = hole(); code.push(lazy ? 1 : 0); op(13, r); clear(); gen(x, back); if (!least(x)) op(14, r, lo); op(8, l); fill(h); break; } } };
  op(9, 0); gen(tree, false); op(9, 1); op(0); code[0] = regs;
  let head = tree; while (head.t === 1 || head.t === 3) head = head.t === 3 ? head.a : head.l.length ? head.l[0] : { t: 0, s: [] }; if (head.t === 5 && head.k === 15) code[3] |= 2;
  const f = first(tree); if (f) sets[setNumber(f)][1].push(2);
  for (const [s, uses] of sets) { for (const p of uses) code[p] = here();
    for (let k = 0; k < 256; k += 32) { let b = 0; for (let i = 0; i < s.length && s[i] < k + 32; i += 2) for (let c = Math.max(s[i], k), e = Math.min(s[i + 1], k + 31); c <= e; c++) b |= 1 << c - k; code.push(b); }
    const more = []; for (let i = 0; i < s.length; i += 2) if (s[i + 1] > 255) more.push(Math.max(s[i], 256), s[i + 1]); code.push(more.length / 2, ...more); }
  return code; };

let known = Object.create(null), count = 0; // patterns that are programs already
const ready = r => { if (slot(r, 0) === undefined) { const source = slot(r, 1), flags = slot(r, 2), key = (flags & (I | M | DOT | U | V)) + "/" + source, old = known[key];
    if (old) $.rxSame(r, old); else {
      // Keep the cached program independent of RegExp.prototype.compile on r.
      const p = parse(source, flags), template = rxNew(undefined, source, flags);
      $.rxCode(template, generate(p), p.names.length ? p.names : undefined);
      if (count++ > 500) { known = Object.create(null); count = 0; }
      known[key] = template; $.rxSame(r, template);
    } } return r; };
const isRx = r => $.isKind(21, r), need = (r, name) => { if (!isRx(r)) throw new TypeError("Receiver is not a RegExp: RegExp.prototype." + name + " called on " + $.say(r)); return r; };
const make = (nt, source, flags) => { const b = bitsOf(flags); if (b < 0) throw new SyntaxError("Invalid flags supplied to RegExp constructor '" + flags + "'"); return ready(rxNew(nt, source, b)); };
const find = (r, s, at, only) => rxRun(ready(r), s, at, only), end = () => $.rxPlace(1);
const exec = (r, s) => { // as the machine sees it: lastIndex and flags count
  const flags = slot(r, 2), moves = (flags & (G | Y)) !== 0, last = toLen(r.lastIndex), at = moves ? last : 0;
  if (at > s.length || !find(r, s, at, (flags & Y) !== 0)) { if (moves) r.lastIndex = 0; return false; }
  if (moves) r.lastIndex = end(); return true; };
const groupsOf = (r, get) => { const names = slot(r, 3); if (names === undefined) return; const o = Object.create(null); for (const [w, n] of names) { const x = get(n); if (!(w in o) || x !== undefined) o[w] = x; } return o; };
const result = r => { const a = $.rxResult(); if (slot(r, 2) & D) { const l = []; for (let i = 0; i < a.length; i++) l.push(a[i] === undefined ? undefined : [$.rxPlace(2 * i), $.rxPlace(2 * i + 1)]); a.indices = l; l.groups = groupsOf(r, n => l[n]); }
  if (slot(r, 3) !== undefined) a.groups = groupsOf(r, n => a[n]); return a; };
const own = (r, s) => { need(r, "exec"); s = String(s); return exec(r, s) ? result(r) : null; };
const step = (r, s) => { // RegExpExec
  const f = r.exec; if (typeof f === "function" && f !== RP_exec) { const x = $call(f, r, s); if (x !== null && !isObj(x)) throw new TypeError("object null is not a function"); return x; } return own(r, s); };
const on = (r, name) => { if (!isObj(r)) throw new TypeError("RegExp.prototype." + name + " called on incompatible receiver " + $.say(r)); return r; };
const after = (s, i, u) => { if (!u || i + 1 >= s.length) return i + 1; const c = s.charCodeAt(i); return c >= 0xd800 && c < 0xdc00 && (s.charCodeAt(i + 1) & 0xfc00) === 0xdc00 ? i + 2 : i + 1; };
const pure = r => { if (!$.isKind(21, r)) return false; if ($.rxPure(r)) return true; for (const [k, d] of mine) { const e = Object.getOwnPropertyDescriptor(RP, k); if (!e || e.value !== d.value || e.get !== d.get) return false; } $.rxStamp(); return $.rxPure(r); };

function RegExp(p = undefined, f = undefined) {
  const like = $.isPattern(p); if (new.target === undefined && like && f === undefined && p.constructor === RegExp) return p;
  let s, b; if (isRx(p)) { s = slot(p, 1); b = f === undefined ? textOf(slot(p, 2)) : String(f); } else if (like) { s = p.source; b = f === undefined ? p.flags : f; } else { s = p; b = f; }
  return make(new.target, s === undefined ? "" : String(s), b === undefined ? "" : String(b)); }
put(RegExp, "prototype", 0, RP); put(RP, "constructor", 5, RegExp); $.getter(RegExp, Symbol.species, Array); $.define(RegExp, "length", { value: 2 });
const flagOf = (k, bit) => ({ get [k]() { if (!isRx(this)) { if (this === RP) return undefined; throw new TypeError("RegExp.prototype." + k + " getter called on non-RegExp object"); } return (slot(this, 2) & bit) !== 0; } });
const parts = [["hasIndices", D], ["global", G], ["ignoreCase", I], ["multiline", M], ["dotAll", DOT], ["unicode", U], ["unicodeSets", V], ["sticky", Y]];
for (const [k, bit] of parts) $.getter(RP, k, flagOf(k, bit));
$.getter(RP, "flags", { get flags() { on(this, "flags"); if (pure(this)) return textOf(slot(this, 2)); let r = ""; for (let i = 0; i < 8; i++) if (this[parts[i][0]]) r += FLAGS[i]; return r; } });
$.getter(RP, "source", { get source() { if (!isRx(this)) { if (this === RP) return "(?:)"; throw new TypeError("RegExp.prototype.source getter called on non-RegExp object"); }
  const s = slot(this, 1); if (!s) return "(?:)"; if (!s.includes("/") && !s.includes("\n") && !s.includes("\r") && !s.includes("\u2028") && !s.includes("\u2029")) return s; let r = "", set = false;
  for (let i = 0; i < s.length; i++) { const c = s[i]; if (c === "\\") { const d = s[++i]; r += d === "\n" ? "\\n" : d === "\r" ? "\\r" : c + (d === undefined ? "" : d); continue; } if (c === "[") set = true; else if (c === "]") set = false; r += c === "/" && !set ? "\\/" : c === "\n" ? "\\n" : c === "\r" ? "\\r" : c === "\u2028" ? "\\u2028" : c === "\u2029" ? "\\u2029" : c; } return r; } });
const each = (r, s, f) => { // all matches of one that is pure and global: f(from, to)
  const u = (slot(r, 2) & (U | V)) !== 0, only = (slot(r, 2) & Y) !== 0; let at = 0; r.lastIndex = 0; ready(r);
  while (at <= s.length && rxRun(r, s, at, only)) { const a = $.rxPlace(0), e = $.rxPlace(1); f(a, e); at = e === a ? after(s, e, u) : e; } };
methods(RP, {
  exec(s) { return own(this, s); },
  test(s) { const hit = $.rxTest(this, s); if (hit !== undefined) return hit;
    on(this, "test"); s = String(s); return pure(this) ? exec(this, s) : step(this, s) !== null; },
  toString() { on(this, "toString"); return "/" + String(this.source) + "/" + String(this.flags); },
  compile(p, f) { need(this, "compile"); if (isRx(p) && f !== undefined) throw new TypeError("Invalid flags"); const n = isRx(p) ? make(undefined, slot(p, 1), textOf(slot(p, 2))) : make(undefined, p === undefined ? "" : String(p), f === undefined ? "" : String(f)); $.rxSet(this, slot(n, 1), slot(n, 2)); this.lastIndex = 0; return ready(this); },
  [Symbol.match](s) { on(this, "@@match"); s = String(s);
    if (pure(this)) { if (!(slot(this, 2) & G)) return exec(this, s) ? result(this) : null; const l = []; each(this, s, (a, e) => { l.push(sub(s, a, e)); }); return l.length ? l : null; }
    const f = String(this.flags); if (!f.includes("g")) return step(this, s); const u = f.includes("u") || f.includes("v"), l = []; this.lastIndex = 0;
    for (;;) { const x = step(this, s); if (x === null) return l.length ? l : null; const w = String(x[0]); l.push(w); if (w === "") this.lastIndex = after(s, toLen(this.lastIndex), u); } },
  [Symbol.matchAll](s) { on(this, "@@matchAll"); s = String(s); const C = species(this), f = String(this.flags), r = new C(this, f), all = f.includes("g"), u = f.includes("u") || f.includes("v"); r.lastIndex = toLen(this.lastIndex);
    let done = false; return $.made(31, undefined, MI, () => { if (done) return { value: undefined, done: true }; const x = step(r, s); if (x === null) { done = true; return { value: undefined, done: true }; } if (!all) done = true; else if (String(x[0]) === "") r.lastIndex = after(s, toLen(r.lastIndex), u); return { value: x, done: false }; }); },
  [Symbol.replace](s, y) { on(this, "@@replace"); s = String(s); const f = typeof y === "function"; if (!f) y = String(y); let r = "", from = 0;
    if (pure(this)) { const flags = slot(this, 2), plain = !f && !y.includes("$"), rx = this;
      const put = (a, e) => { let w = y; if (!plain) { const n = $.rxCount(), g = groupsOf(rx, $.rxGroup), m = sub(s, a, e), l = []; for (let i = 1; i <= n; i++) l.push($.rxGroup(i));
          if (f) { if (n === 0) w = String(y(m, a, s)); else { l.unshift(m); l.push(a, s); if (g !== undefined) l.push(g); w = String($call(apply, y, undefined, l)); } } else w = $.expand(y, m, s, a, l, g); }
        r += sub(s, from, a) + w; from = e; };
      if (flags & G) { if (plain) each(this, s, put); else { const u = (flags & (U | V)) !== 0, only = (flags & Y) !== 0; let at = 0; this.lastIndex = 0; ready(this); while (at <= s.length && rxRun(this, s, at, only)) { const a = $.rxPlace(0), e = $.rxPlace(1); put(a, e); at = e === a ? after(s, e, u) : e; } } }
      else if (exec(this, s)) put($.rxPlace(0), $.rxPlace(1)); return from ? r + s.slice(from) : r + s.slice(from); }
    const flags = String(this.flags), all = flags.includes("g"), u = flags.includes("u") || flags.includes("v"), found = []; if (all) this.lastIndex = 0;
    for (;;) { const x = step(this, s); if (x === null) break; found.push(x); if (!all) break; if (String(x[0]) === "") this.lastIndex = after(s, toLen(this.lastIndex), u); }
    for (const x of found) { const n = Math.max(toLen(x.length) - 1, 0), m = String(x[0]), at = Math.max(Math.min(toInt(x.index), s.length), 0), l = []; for (let i = 1; i <= n; i++) l.push(x[i] === undefined ? undefined : String(x[i]));
      let g = x.groups, w; if (f) { const a = [m, ...l, at, s]; if (g !== undefined) a.push(g); w = String($call(apply, y, undefined, a)); } else { if (g !== undefined) g = Object(g); w = $.expand(y, m, s, at, l, g); }
      if (at >= from) { r += sub(s, from, at) + w; from = at + m.length; } }
    return from >= s.length ? r : r + s.slice(from); },
  [Symbol.search](s) { on(this, "@@search"); s = String(s); if (pure(this)) return find(this, s, 0, (slot(this, 2) & Y) !== 0) ? $.rxPlace(0) : -1;
    const old = this.lastIndex; if (!Object.is(old, 0)) this.lastIndex = 0; const x = step(this, s); if (!Object.is(this.lastIndex, old)) this.lastIndex = old; return x === null ? -1 : x.index; },
  [Symbol.split](s, most) { on(this, "@@split"); s = String(s); const l = [], n = s.length; let p = 0, q = 0;
    if (pure(this) && this.constructor === RegExp && RegExp[Symbol.species] === RegExp) { const top = most === undefined ? 4294967295 : most >>> 0; if (top === 0) return l; ready(this); const u = (slot(this, 2) & (U | V)) !== 0;
      if (n === 0) { if (!rxRun(this, s, 0, true)) l.push(s); return l; }
      while (q < n && rxRun(this, s, q, false)) { const a = $.rxPlace(0), e = $.rxPlace(1); if (a >= n) break; if (e === a && a === p || e === p) { q = after(s, q > a ? q : a, u); if (e === a && a === p) continue; } const c = $.rxCount(), more = []; for (let i = 1; i <= c; i++) more.push($.rxGroup(i));
        l.push(sub(s, p, a)); if (l.length === top) return l; for (const x of more) { l.push(x); if (l.length === top) return l; } p = e; q = e === a ? after(s, e, u) : e; }
      l.push(s.slice(p)); return l; }
    const C = species(this), f = String(this.flags), u = f.includes("u") || f.includes("v"), r = new C(this, f.includes("y") ? f : f + "y"), top = most === undefined ? 4294967295 : most >>> 0; if (top === 0) return l;
    if (n === 0) { if (step(r, s) === null) l.push(s); return l; }
    while (q < n) { r.lastIndex = q; const x = step(r, s); if (x === null) { q = after(s, q, u); continue; } const e = Math.min(toLen(r.lastIndex), n); if (e === p) { q = after(s, q, u); continue; }
      l.push(sub(s, p, q)); if (l.length === top) return l; p = e; const c = Math.max(toLen(x.length) - 1, 0); for (let i = 1; i <= c; i++) { l.push(x[i]); if (l.length === top) return l; } q = p; }
    l.push(s.slice(p)); return l; }
});
const RP_exec = RP.exec, apply = Function.prototype.apply, MI = Object.create(Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]())));
const species = r => { const c = r.constructor; if (c === undefined) return RegExp; if (!isObj(c)) throw new TypeError("The .constructor property is not an object"); const s = c[Symbol.species]; if (s == null) return RegExp; if (!$.maker(s)) throw new TypeError("object.constructor[Symbol.species] is not a constructor"); return s; };
methods(MI, { next() { const f = $.held(31, this, "RegExp String Iterator.prototype.next"); if (typeof f !== "function") throw new TypeError("next method called on incompatible receiver"); return f(); } }); put(MI, Symbol.toStringTag, 4, "RegExp String Iterator");
const mine = ["exec", "flags", "source", ...parts.map(x => x[0])].map(k => [k, Object.getOwnPropertyDescriptor(RP, k)]);
methods(RegExp, { escape(s) { if (typeof s !== "string") throw new TypeError("Input argument must be a string"); let r = ""; const h = c => "\\x" + (c < 16 ? "0" : "") + c.toString(16);
  for (let i = 0; i < s.length; i++) { const c = s.charCodeAt(i), w = s[i]; if (i === 0 && inside(c, [48, 57, 65, 90, 97, 122])) r += h(c); else if (syntax2.includes(w)) r += "\\" + w; else if (c >= 9 && c <= 13) r += "\\" + "tnvfr"[c - 9]; else if (",-=<>#&!%:;@~'`\"".includes(w)) r += h(c); else if (inside(c, spaces) || c >= 0xd800 && c < 0xe000 && !(c < 0xdc00 ? (s.charCodeAt(i + 1) & 0xfc00) === 0xdc00 : i > 0 && (s.charCodeAt(i - 1) & 0xfc00) === 0xd800)) r += c < 256 ? h(c) : "\\u" + c.toString(16).padStart(4, "0"); else r += w; } return r; } });
const syntax2 = "^$\\.*+?()[]{}|/";
const legacy = (names, f) => { for (const k of names) Object.defineProperty(RegExp, k, { get: f, set() {}, configurable: true }); };
for (let i = 1; i < 10; i++) legacy(["$" + i], () => { const x = $.rxLast(i); return x === undefined ? "" : x; });
legacy(["$&", "lastMatch"], () => $.rxLast(0)); legacy(["$`", "leftContext"], () => $.rxSide(true)); legacy(["$'", "rightContext"], () => $.rxSide(false));
$.literal = (s, f) => { const b = bitsOf(f); if (b < 0) throw new SyntaxError("Invalid regular expression flags"); return rxNew(undefined, s, b); };
const tables = { Any: [0, 0x10ffff], ASCII: [0, 127], ASCII_Hex_Digit: [48, 57, 65, 70, 97, 102], White_Space: norm([133, 133, ...spaces.slice(0, -2)]) };
$.unicode = name => { if (tables[name]) return tables[name]; if (!$.unicodeTable) $.loadUnicode(); return tables[name] = $.unicodeTable(name); };
setGlobal("RegExp", RegExp);
})
}TEXT
ROOT RX-LITERAL
: LOAD-REGEXP ( -- )
  S" expand" A>S ATOM THEM @ OWN IF 2DROP ELSE LOAD-TEXTS THEN
  MADE-LIB HELPER  ASYNC-GLOBAL HELPER  REGEXP-HELP HELPER  NEW-OBJECT DUP REGEXP-PROTO ! S" regexpProto" ON-THEM  REGEXPS OURS
  S" literal" A>S ATOM THEM @ OWN IF DROP @ RX-LITERAL ! THEN ;
' LOAD-REGEXP GLOBAL LAZY: RegExp ;
: JREGEXP2 ( -- ) \ source flags -> a new pattern
  RX-LITERAL @ 0= IF LOAD-REGEXP THEN
  TOP @ LEN 0= IF
    2ND @ 0 REGEXP-PROTO @ NEW-PATTERN
    \ A second script can hold the same source at a different address.
    X-TEMPLATE @ ?DUP IF DUP 18 + @ 2ND @ SAME-TEXT? IF OVER SWAP RX-SAME ELSE DROP THEN THEN
    J2DROP O>V >JS EXIT
  THEN RX-LITERAL @ O>V >JS UNDEF >JS 3 PICKV 3 PICKV 2 CALL JNIP JNIP ;
' JREGEXP2 'REGEXP !
