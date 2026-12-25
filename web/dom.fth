\ dom.fth: scripts in a page: its document, events, timers and requests, for JavaScript. See ../BROWSER.md, "Scripts".
\ After change.fth, the engine (js.fth and its files) and domjs.fth, which is the larger part, in JavaScript; then domout.fth.
\ This half knows the page and the engine only: it may lie behind the wall of forth/inside.fth (ISOLATION.md). domout.fth has
\ the rest, which knows the glass, fingers and keys, the address and the network.
\   SCRIPTS                 0: no script runs, 1: only those of pages on our own disk (so it begins), 2: those of the
\                           network too, but only in a box (boxview.fth; without it none), 3: all here, for tests.   2 SCRIPTS !
\   .CONSOLE                what the scripts have said, and their errors
\ A script never sees an address. A node is a host object with a handle of change.fth, and all words here look at what they get.
\ The engine runs in the main program, not in a task (it needs a deep return stack); the viewer has its turn in each PAUSE, see
\ SCRIPTS-TURN in domout.fth. What a finger, a key, the clock and the network want waits in the loop until no script runs: DOM-TURN there.
\ To the world outside go only a request (ASK-NET), another page (GO-THERE) and the console: each in one place.
HEX  NATIVE-OFF
VARIABLE SCRIPTS   1 SCRIPTS !
VARIABLE JS-AT     VARIABLE JS-ROOM    0 JS-ROOM !         \ memory: whoever loads this file says where. 0: no scripts
600000 CONSTANT NET-ROOM           \ the last of it is for what the network brings
VARIABLE AWAKE     0 AWAKE !       \ do scripts run in this page?
VARIABLE PAGE-FN                   \ kept: the function that domjs.fth gives us
VARIABLE SPENT     2710 SPENT !    \ ms that a script may take
: NET-AT   ( -- a ) JS-AT @ JS-ROOM @ + NET-ROOM - ;
: MAYBE    ( a u -- xt | 0 ) FIND DUP IF 4 + @ THEN ;       \ a word that may not be there yet

\ --- the console: the oldest half goes if it is full ---
4000 CONSTANT LOG-ROOM   CREATE LOG LOG-ROOM ALLOT   VARIABLE LOG#   0 LOG# !
: HOLDS?   ( a u word u -- f ) \ is it somewhere in there?
  >R SWAP R@ - 1+ 0 MAX  R> SWAP FOR >R 2DUP R@ SAME? IF R> R> DROP 2DROP DROP -1 EXIT THEN  SWAP 1+ SWAP R> NEXT  2DROP DROP 0 ;
VARIABLE 'LOGGED   ' 2DROP 'LOGGED !                       \ ( a u -- ) sees each line, for tests
: +LOG     ( a u -- )
  DUP LOG# @ + LOG-ROOM > IF LOG# @ 2 / >R  LOG LOG# @ + R@ - LOG R@ MOVE  R> LOG# ! THEN
  >R LOG LOG# @ + R@ MOVE  R> LOG# +! ;
CREATE NEW-LINE A C, ALIGN
: TO-LOG     ( a u -- ) LOG-ROOM 4 / MIN  2DUP 'LOGGED @ EXECUTE  +LOG  NEW-LINE 1 +LOG ;
: .CONSOLE ( -- ) LOG LOG# @ FOR COUNT DUP A = IF DROP CR ELSE EMIT THEN NEXT DROP ;

\ --- ms since the page came, a double. TICKS starts over after a minute or two, so they are added up ---
VARIABLE CLOCK-LAST   VARIABLE CLOCK-MS   0 ,
: CLOCK    ( -- d ) TICKS DUP CLOCK-LAST @ - SWAP CLOCK-LAST !  U>F HZ N>F F/ 0 408F4000 F*  CLOCK-MS V@ F+ 2DUP CLOCK-MS V! ;
: MS-HERE  ( -- n ) CLOCK F>V V>INT ;

\ --- nodes: the class of each says what it is. D-OWN has its number + 1, so that change.fth does not free the node ---
CREATE NODE-CLASSES 100 4 * ALLOT   VARIABLE #CLASSES
: CLASS-AT  ( i -- class ) 4 * NODE-CLASSES + @ ;
: +CLASS   ( parent|0 a u -- ) HOST-CLASS #CLASSES @ 4 * NODE-CLASSES + !  1 #CLASSES +! ;
0 CONSTANT C-NODE   2 CONSTANT C-TEXT   3 CONSTANT C-COMMENT   4 CONSTANT C-ELEMENT   6 CONSTANT C-DOCUMENT   7 CONSTANT C-DOCTYPE
8 CONSTANT C-FRAGMENT   9 CONSTANT C-SVG   A CONSTANT C-MATH   B CONSTANT C-HTML   C CONSTANT C-UNKNOWN
: BASE-CLASSES ( -- )
  0 #CLASSES !  0 S" Node" +CLASS  0 CLASS-AT S" CharacterData" +CLASS  1 CLASS-AT S" Text" +CLASS  1 CLASS-AT S" Comment" +CLASS
  0 CLASS-AT S" Element" +CLASS  0 CLASS-AT S" Document" +CLASS  5 CLASS-AT S" HTMLDocument" +CLASS  0 CLASS-AT S" DocumentType" +CLASS
  0 CLASS-AT S" DocumentFragment" +CLASS  4 CLASS-AT S" SVGElement" +CLASS  4 CLASS-AT S" MathMLElement" +CLASS  4 CLASS-AT S" HTMLElement" +CLASS
  B CLASS-AT S" HTMLUnknownElement" +CLASS ;
CREATE TAG-CLASSES 800 ALLOT   VARIABLE TAG-CLASSES#       \ class, length, name; domjs.fth fills it
: TAG-CLASS ( a u -- class | 0 )
  TAG-CLASSES TAG-CLASSES# @ OVER + >R BEGIN DUP R@ U< WHILE      ( a u entry )
    2DUP 1+ C@ = IF >R OVER R@ 2 + 2PICK SAME? R> SWAP IF C@ NIP NIP R> DROP EXIT THEN THEN
    DUP 1+ C@ + 2 + REPEAT R> 2DROP 2DROP 0 ;
: DASH?    ( a u -- f ) FOR COUNT 2D = IF R> 2DROP -1 EXIT THEN NEXT DROP 0 ;
: CLASS-FOR ( node -- class )
  DUP D-KIND  DUP 1 = 0= IF NIP DUP 3 = IF DROP C-TEXT EXIT THEN  DUP 8 = IF DROP C-COMMENT EXIT THEN  9 = IF C-DOCUMENT ELSE C-DOCTYPE THEN EXIT THEN DROP
  DUP D-SPACE ?DUP IF NIP 8 = IF C-SVG ELSE C-MATH THEN EXIT THEN
  D-NAME 2DUP TAG-CLASS ?DUP IF NIP NIP ELSE DASH? IF C-HTML ELSE C-UNKNOWN THEN THEN ;
: ITS-CLASS ( node -- i | -1 ) D-OWN DUP IF @ FF AND THEN 1- ;
: IS-A     ( node i -- ) 1+ SWAP D-OWN ! ;
: NODE>V   ( node -- v )
  DUP 0= IF DROP NULL EXIT THEN  DUP ITS-CLASS 0< IF DUP DUP CLASS-FOR IS-A THEN  DUP ITS-CLASS CLASS-AT HOST ;
: N-ARG    ( i -- node ) ARG C-NODE CLASS-AT HOST? 0= IF S" parameter is not of type 'Node'" JS-TYPEERROR THEN ;
: N0-ARG   ( i -- node | 0 ) DUP ARG NULLISH? IF DROP 0 ELSE N-ARG THEN ;
: T-ARG    ( i -- a u ) ARG V>TEXT ;
: I-ARG    ( i -- n ) ARG V>INT ;
: F-ARG    ( i -- f ) ARG TRUTH ;
: ?TEXT    ( a u -1 | 0 -- v ) IF TEXT>V ELSE NULL THEN ;
VARIABLE EDITS#                     \ one more with each change of the tree
: TOUCHED  ( -- ) 1 EDITS# +! ;
: THIS-NODE ( -- node ) C-NODE CLASS-AT THIS-HOST ;
: G-UP     THIS-NODE D-UP NODE>V ;       : G-FIRST  THIS-NODE D-FIRST NODE>V ;   : G-LAST THIS-NODE D-LAST NODE>V ;
: G-NEXT   THIS-NODE D-NEXT NODE>V ;     : G-PREV   THIS-NODE D-PREV NODE>V ;
: G-KIND   THIS-NODE DUP ITS-CLASS C-FRAGMENT = IF DROP B ELSE D-KIND THEN INT>V ;
: G-INSIDE 0 ARG NULLISH? IF FALSE ELSE 0 N-ARG THIS-NODE D-IN? BOOL>V THEN ;
: NODE-GETTERS ( -- )
  C-NODE CLASS-AT CLASS-PROTO >JS
  S" parentNode" ['] G-UP 0 TOP V@ ACCESSOR  S" firstChild" ['] G-FIRST 0 TOP V@ ACCESSOR  S" lastChild" ['] G-LAST 0 TOP V@ ACCESSOR
  S" nextSibling" ['] G-NEXT 0 TOP V@ ACCESSOR  S" previousSibling" ['] G-PREV 0 TOP V@ ACCESSOR  S" nodeType" ['] G-KIND 0 TOP V@ ACCESSOR
  S" contains" 1 ['] G-INSIDE TOP V@ METHOD  JDROP ;

\ --- what domjs.fth has as $: the tree ---
LIB: DOM-LIB
\ AArch64 fast path for bounded, straight-line i32 Wasm functions. Code is
\ emitted into a scratch buffer and published only after the body validates.
HEX
200 CONSTANT WF-CODE-MAX
40 CONSTANT WF-LOCAL-MAX
10 CONSTANT WF-STACK-MAX
200 CONSTANT WF-HANDLE-MAX
40000 CONSTANT WF-ARENA-MAX
WF-CODE-MAX C * 8 + CONSTANT WF-DRAFT-MAX
CREATE WF-DRAFT WF-DRAFT-MAX ALLOT
CREATE WF-LOCALS WF-LOCAL-MAX 4 * ALLOT
CREATE WF-HANDLES WF-HANDLE-MAX C * ALLOT
VARIABLE WF-COUNT    VARIABLE WF-USED
VARIABLE WF-SOURCE   VARIABLE WF-SIZE   VARIABLE WF-PC
VARIABLE WF-WRITE    VARIABLE WF-DEPTH  VARIABLE WF-PARAMS
VARIABLE WF-SLOTS    VARIABLE WF-SHIFT  VARIABLE WF-ENTRY
: WFAST-RESET ( -- ) 0 WF-COUNT ! 0 WF-USED ! ;
' WFAST-RESET +LIB
: WF-REJECT ( -- ) -456 THROW ;
: WF-ASSERT ( f -- ) 0= IF WF-REJECT THEN ;
: WF-BYTE ( -- byte )
  WF-PC @ WF-SIZE @ U< WF-ASSERT
  WF-SOURCE @ WF-PC @ CHAR@ DUP 100 U< WF-ASSERT  1 WF-PC +! ;
: WF-EMIT ( instruction -- )
  WF-WRITE @ DUP WF-DRAFT WF-DRAFT-MAX + U< WF-ASSERT !  4 WF-WRITE +! ;
: WF-PUSH ( -- register )
  WF-DEPTH @ WF-STACK-MAX U< WF-ASSERT  1 WF-DEPTH +! WF-DEPTH @ ;
: WF-TOP ( -- register ) WF-DEPTH @ DUP 0= 0= WF-ASSERT ;
: WF-POP ( -- register ) WF-TOP -1 WF-DEPTH +! ;
: WF-LOCAL ( -- scaled index ) WF-BYTE DUP WF-SLOTS @ U< WF-ASSERT A LSHIFT ;
: WF-S32 ( -- n )
  0 WF-SHIFT ! 0
  BEGIN
    WF-BYTE
    WF-SHIFT @ 1C = IF
      DUP F8 AND DUP 0= SWAP 78 = OR WF-ASSERT
      F AND 1C LSHIFT OR EXIT
    THEN
    DUP 7F AND WF-SHIFT @ LSHIFT ROT OR SWAP
    DUP 80 AND 0= IF
      40 AND IF -1 WF-SHIFT @ 7 + LSHIFT OR THEN EXIT
    THEN
    DROP 7 WF-SHIFT +!
  AGAIN ;
: WF-CONSTANT ( -- )
  WF-S32 WF-PUSH >R
  DUP FFFF AND 5 LSHIFT 52800000 OR R@ OR WF-EMIT
  10 RSHIFT ?DUP IF 5 LSHIFT 72A00000 OR R@ OR WF-EMIT THEN R> DROP ;
: WF-BINARY ( template -- )
  WF-POP 10 LSHIFT OR  WF-TOP DUP 5 LSHIFT OR OR WF-EMIT ;
: WF-UNARY ( template -- )
  WF-TOP DUP 5 LSHIFT OR OR WF-EMIT ;
CREATE WF-ALU
  0B000000 , 4B000000 , 1B007C00 ,
  0 , 0 , 0 , 0 ,
  0A000000 , 2A000000 , 4A000000 , 1AC02000 , 1AC02800 , 1AC02400 , 1AC02C00 , 1AC02C00 ,
CREATE WF-CONDITIONS 0 C, 1 C, B C, 3 C, C C, 8 C, D C, 9 C, A C, 2 C, ALIGN
: WF-BOOL ( cond -- ) 1 XOR C LSHIFT 1A9F07E0 OR WF-TOP OR WF-EMIT ;
: WF-OP ( opcode -- )
  DUP 6A 79 WITHIN IF
    DUP 77 = IF WF-TOP DUP 10 LSHIFT OR 4B0003E0 OR WF-EMIT THEN
    6A - 4 * WF-ALU + @ DUP 0= 0= WF-ASSERT WF-BINARY EXIT
  THEN
  DUP 46 50 WITHIN IF 46 - WF-CONDITIONS + C@ >R
    WF-POP 10 LSHIFT 6B00001F OR WF-TOP 5 LSHIFT OR WF-EMIT R> WF-BOOL EXIT
  THEN
  DUP 41 = IF DROP WF-CONSTANT EXIT THEN
  DUP 20 = IF DROP WF-LOCAL WF-PUSH OR B9400000 OR WF-EMIT EXIT THEN
  DUP 21 = IF DROP WF-LOCAL WF-POP OR B9000000 OR WF-EMIT EXIT THEN
  DUP 22 = IF DROP WF-LOCAL WF-TOP OR B9000000 OR WF-EMIT EXIT THEN
  DUP 1A = IF DROP WF-POP DROP EXIT THEN
  DUP 45 = IF DROP WF-TOP 5 LSHIFT 7100001F OR WF-EMIT 0 WF-BOOL EXIT THEN
  DUP 67 = IF DROP 5AC01000 WF-UNARY EXIT THEN
  DUP 68 = IF DROP 5AC00000 WF-UNARY 5AC01000 WF-UNARY EXIT THEN
  1 = WF-ASSERT ;                                  \ nop
: WF-GENERATE ( -- )
  WF-DRAFT WF-WRITE ! 0 WF-PC ! 0 WF-DEPTH !
  \ Anonymous Forth CODE word ( locals -- i32 ). x0 = base + TOS.
  ['] NATIVE WF-EMIT 8B160280 WF-EMIT
  BEGIN WF-BYTE DUP B = 0= WHILE WF-OP REPEAT DROP
  WF-PC @ WF-SIZE @ = WF-DEPTH @ 1 = AND WF-ASSERT
  2A0103F6 WF-EMIT D65F03C0 WF-EMIT ;
: WF-INTEGER ( argument -- n )
  ARG DUP %INT = WF-ASSERT DROP ;
: WF-NEW ( -- handle )
  ARCH @ 2 = WF-ASSERT
  WF-COUNT @ WF-HANDLE-MAX U< WF-ASSERT
  1 WF-INTEGER DUP WF-LOCAL-MAX 1+ U< WF-ASSERT DUP WF-PARAMS !
  2 WF-INTEGER DUP WF-LOCAL-MAX 1+ U< WF-ASSERT + DUP WF-LOCAL-MAX 1+ U< WF-ASSERT WF-SLOTS !
  0 ARG DUP %STR = WF-ASSERT DROP FLAT DUP WF-SOURCE ! LEN
  DUP 1 WF-CODE-MAX 1+ WITHIN WF-ASSERT WF-SIZE !
  WF-GENERATE
  WF-WRITE @ WF-DRAFT - DUP WF-USED @ + WF-ARENA-MAX U< WF-ASSERT
  CODE> @ 3 + -4 AND DUP >R OVER + CODE-END @ U> 0= WF-ASSERT
  DUP WF-USED +! WF-DRAFT R@ ROT MOVE
  WF-WRITE @ WF-DRAFT - R@ + DUP CODE> !
  R@ SWAP SYNC
  WF-COUNT @ DUP C * WF-HANDLES + >R
  R> R> OVER !  WF-PARAMS @ OVER 4 + ! WF-SLOTS @ SWAP 8 + !
  1 WF-COUNT +! ;
: WF-FILL ( array -- )
  DUP LENGTH WF-ENTRY @ 4 + @ = WF-ASSERT
  ELEMS DUP 4 + @ WF-ENTRY @ 4 + @ U< 0= WF-ASSERT
  8 + WF-ENTRY @ 4 + @ FOR
    R@ 1- DUP 8 * 2PICK + V@ DUP %INT = WF-ASSERT DROP
    SWAP 4 * WF-LOCALS + !
  NEXT DROP ;
: WF-EXEC ( -- n )
  0 WF-INTEGER DUP WF-COUNT @ U< WF-ASSERT C * WF-HANDLES + WF-ENTRY !
  WF-LOCALS WF-ENTRY @ 8 + @ 4 * ERASE
  1 ARG DUP %OBJ = WF-ASSERT DROP DUP ARRAY? WF-ASSERT WF-FILL
  WF-LOCALS WF-ENTRY @ @ EXECUTE ;
: X-WASM-COMPILE ( -- v ) ['] WF-NEW CATCH IF UNDEF ELSE INT>V THEN ; 3 M: wasmCompile
: X-WASM-FAST ( -- v ) ['] WF-EXEC CATCH IF UNDEF ELSE INT>V THEN ; 2 M: wasmFast

\ memory.fill and memory.copy on already sliced byte views. The view
\ lengths bound all accesses, including when the two ranges overlap.
: WM-VIEW ( i -- a n )
  ARG BYTES-OF 2 = 0= IF S" expected a Uint8Array" JS-TYPEERROR THEN ;
NATIVE-ON
VARIABLE WM-BASE   VARIABLE WM-SIZE
\ Numeric operations of the threaded Wasm VM. Cells hold raw i32 bits.
HEX
: WM-NONZERO ( y -- y )
  DUP 0= IF S" integer divide by zero" JS-RANGEERROR THEN ;
: WM-DIVS ( x y -- z )
  WM-NONZERO 2DUP -1 = SWAP 80000000 = AND IF S" integer overflow" JS-RANGEERROR THEN / ;
: WM-DIVU ( x y -- z ) WM-NONZERO U/MOD NIP ;
: WM-REMS ( x y -- z ) WM-NONZERO MOD ;
: WM-REMU ( x y -- z ) WM-NONZERO U/MOD DROP ;
: WM-SHL ( x y -- z ) 1F AND LSHIFT ;
: WM-SHRU ( x y -- z ) 1F AND RSHIFT ;
: WM-SHRS ( x y -- z )
  1F AND >R DUP 0< IF -1 XOR R> RSHIFT -1 XOR ELSE R> RSHIFT THEN ;
: WM-ROTL ( x y -- z ) 1F AND >R DUP R@ LSHIFT SWAP R> NEGATE 1F AND RSHIFT OR ;
: WM-ROTR ( x y -- z ) NEGATE WM-ROTL ;
: WM-LES ( x y -- f ) > 0= ;
: WM-LEU ( x y -- f ) SWAP U< 0= ;
: WM-GES ( x y -- f ) < 0= ;
: WM-GEU ( x y -- f ) U< 0= ;
: WM-GTU ( x y -- f ) SWAP U< ;
: WM-NE ( x y -- f ) = 0= ;
CREATE WM-RELATIONS
  ' = , ' WM-NE , ' < , ' U< , ' > , ' WM-GTU , ' WM-LES , ' WM-LEU , ' WM-GES , ' WM-GEU ,
CREATE WM-OPERATORS
  ' + , ' - , ' * , ' WM-DIVS , ' WM-DIVU , ' WM-REMS , ' WM-REMU ,
  ' AND , ' OR , ' XOR , ' WM-SHL , ' WM-SHRS , ' WM-SHRU , ' WM-ROTL , ' WM-ROTR ,
: WM-ALU ( x y op -- z )
  DUP 46 50 WITHIN IF 46 - 4 * WM-RELATIONS + @ EXECUTE 1 AND EXIT THEN
  DUP 6A 79 WITHIN IF 6A - 4 * WM-OPERATORS + @ EXECUTE EXIT THEN
  S" unsupported i32 binary opcode" JS-RANGEERROR ;
: WM-CLZ ( x -- z )
  DUP 0= IF DROP 20 EXIT THEN  0 SWAP BEGIN DUP 0< 0= WHILE 1 LSHIFT SWAP 1+ SWAP REPEAT DROP ;
: WM-CTZ ( x -- z )
  DUP 0= IF DROP 20 EXIT THEN  0 SWAP BEGIN DUP 1 AND 0= WHILE 1 RSHIFT SWAP 1+ SWAP REPEAT DROP ;
: WM-POPCNT ( x -- z )
  0 SWAP BEGIN DUP WHILE DUP 1- AND SWAP 1+ SWAP REPEAT DROP ;
: WM-UNARY ( x op -- z )
  DUP 45 = IF DROP 0= 1 AND EXIT THEN
  DUP 67 = IF DROP WM-CLZ EXIT THEN
  DUP 68 = IF DROP WM-CTZ EXIT THEN
  DUP 69 = IF DROP WM-POPCNT EXIT THEN
  DUP 0C0 = IF DROP 0FF AND DUP 80 AND IF -100 OR THEN EXIT THEN
  0C1 = IF 0FFFF AND DUP 8000 AND IF -10000 OR THEN EXIT THEN
  S" unsupported i32 unary opcode" JS-RANGEERROR ;
HEX
: WM-ACCESS-WIDTH ( op -- bytes )
  DUP 2C = OVER 2D = OR OVER 3A = OR IF DROP 1 EXIT THEN
  DUP 2E = OVER 2F = OR OVER 3B = OR IF DROP 2 EXIT THEN
  DUP 28 = OVER 36 = OR OVER 0FE10 = OR SWAP 0FE17 = OR IF 4 EXIT THEN
  S" Unsupported WebAssembly memory opcode" JS-RANGEERROR ;
: WM-ACCESS-BOUNDS ( -- ) S" WebAssembly memory access out of bounds" JS-RANGEERROR ;
: WM-EFFECTIVE-ADDRESS ( addr offset width -- p )
  WM-SIZE @ 2DUP U> IF WM-ACCESS-BOUNDS THEN SWAP -
  2DUP U> IF WM-ACCESS-BOUNDS THEN OVER -
  2PICK SWAP U> IF WM-ACCESS-BOUNDS THEN + WM-BASE @ + ;
: WM-LOAD-HALF ( p -- n ) DUP C@ SWAP 1+ C@ 8 LSHIFT OR ;
: WM-ACCESS ( addr value op offset -- result )
  ROT >R SWAP >R R@ WM-ACCESS-WIDTH WM-EFFECTIVE-ADDRESS
  R> R> ROT ROT                                         ( value pointer op )
  DUP 0FE10 = OVER 0FE17 = OR IF
    OVER 3 AND IF S" Unaligned WebAssembly atomic access" JS-RANGEERROR THEN
  THEN
  DUP 28 = OVER 0FE10 = OR IF DROP NIP @ EXIT THEN
  DUP 36 = OVER 0FE17 = OR IF DROP ! 0 EXIT THEN
  DUP 2C = IF DROP NIP C@ 18 SX EXIT THEN
  DUP 2D = IF DROP NIP C@ EXIT THEN
  DUP 2E = IF DROP NIP WM-LOAD-HALF 10 SX EXIT THEN
  DUP 2F = IF DROP NIP WM-LOAD-HALF EXIT THEN
  3A = IF C! ELSE W! THEN 0 ;

\ Threaded i32 functions. All offsets are checked against actual view sizes.
VARIABLE WM-PROG VARIABLE WM-LEN VARIABLE WM-G VARIABLE WM-G#
VARIABLE WM-REGS VARIABLE WM-FRAME VARIABLE WM-PC VARIABLE WM-INST VARIABLE WM-IMM
: WM-CHECK ( f -- ) 0= IF S" invalid Wasm frame" JS-RANGEERROR THEN ;
: WM-WORDS ( i -- a n ) ARG BYTES-OF DUP 6 = SWAP 7 = OR WM-CHECK 2 RSHIFT ;
: WM-CELL ( i -- p ) DUP WM-LEN @ U< WM-CHECK 4 * WM-PROG @ + ;
: WM-GLOBAL ( -- p ) WM-IMM @ DUP WM-G# @ U< WM-CHECK 4 * WM-G @ + ;
: WM-SETFRAME ( index -- ) DUP 0C1 U< WM-CHECK 408 * WM-REGS @ + 8 + WM-FRAME ! ;
: WM-INDEX ( -- index ) WM-FRAME @ WM-REGS @ - 8 - 408 / ;
: WM-SLOT ( i -- a ) 0FF AND 4 * WM-FRAME @ + ;
: WM-DST ( -- a ) WM-INST @ 8 RSHIFT WM-SLOT ;
: WM-X ( -- x ) WM-INST @ 10 RSHIFT WM-SLOT @ ;
: WM-Y ( -- y ) WM-INST @ 18 RSHIFT WM-SLOT @ ;
: WM-JUMP WM-IMM @ WM-PC ! ;
: WM-CALL ( -- handled? )
  WM-IMM @ WM-CELL @ DUP 0= IF EXIT THEN
  DUP WM-CELL @ OVER 1+ WM-CELL @ ( pc args locals )
  OVER 101 U< OVER 101 U< AND WM-CHECK
  2DUP + 101 U< WM-CHECK
  WM-INST @ 8 RSHIFT 0FF AND 2PICK + 101 U< WM-CHECK
  ROT 2 + WM-PC @ WM-FRAME @ 400 + ! WM-PC !
  WM-INST @ 8 RSHIFT 0FF AND WM-FRAME @ 404 + !
  WM-DST WM-INDEX 1+ WM-SETFRAME
  2PICK 4 * WM-FRAME @ SWAP MOVE
  SWAP 4 * WM-FRAME @ + SWAP 4 * ERASE -1 ;
: WM-RETURN ( n -- done? )
  WM-INDEX DUP 0= IF DROP WM-FRAME @ ! -1 EXIT THEN
  1- WM-SETFRAME WM-FRAME @ 400 + @ WM-PC !
  WM-FRAME @ 404 + @ WM-SLOT ! 0 ;
\ Single-agent read/modify/write. Check the address and alignment before
\ changing either memory or the result register.
: WM-RMW ( op -- )
  WM-DST @ WM-IMM @ 4 WM-EFFECTIVE-ADDRESS DUP 3 AND IF WM-ACCESS-BOUNDS THEN
  DUP @ >R SWAP
  DUP 0CD = IF DROP WM-X R@ = IF WM-Y OVER ! THEN
  ELSE 0CB = IF R@ WM-Y + ELSE WM-Y THEN OVER ! THEN
  DROP R> WM-DST ! ;
: WM-FILL ( byte dest n -- )
  >R >R 0FF AND 1010101 * DUP DUP R> R>
  2DUP DUP 7 AND >R + R@ - >R  3 RSHIFT VFILL
  R> R> FOR 2DUP C! 1+ NEXT 2DROP ;
: WM-COPY ( dest src n -- )
  >R 2DUP - R@ U< IF
    R> FOR 2DUP R@ 1- + C@ SWAP R@ 1- + C! NEXT 2DROP
  ELSE SWAP R> BYTES THEN ;
: WM-BULK ( op -- )
  WM-DST @ 0 WM-Y WM-EFFECTIVE-ADDRESS SWAP
  0CE = IF WM-X 0 WM-Y WM-EFFECTIVE-ADDRESS WM-Y WM-COPY
  ELSE WM-X SWAP WM-Y WM-FILL THEN ;
: WM-STEP ( op -- continue? )
  DUP 20 = IF DROP WM-X WM-DST ! -1 EXIT THEN
  DUP 41 = IF DROP WM-IMM @ WM-DST ! -1 EXIT THEN
  DUP 23 = IF DROP WM-GLOBAL @ WM-DST ! -1 EXIT THEN
  DUP 24 = IF DROP WM-Y WM-GLOBAL ! -1 EXIT THEN
  DUP 46 50 WITHIN OVER 6A 79 WITHIN OR IF WM-X WM-Y ROT WM-ALU WM-DST ! -1 EXIT THEN
  DUP 1 = IF DROP -1 EXIT THEN
  DUP 4 = IF DROP WM-Y 0= IF WM-JUMP THEN -1 EXIT THEN
  DUP 0C = IF DROP WM-JUMP -1 EXIT THEN
  DUP 0D = IF DROP WM-Y IF WM-JUMP THEN -1 EXIT THEN
  DUP 0E = IF DROP WM-Y IF WM-X WM-RETURN 0= ELSE -1 THEN EXIT THEN
  DUP 0F = IF DROP WM-Y WM-RETURN 0= EXIT THEN
  DUP 10 = IF DROP WM-CALL EXIT THEN
  DUP 1B = IF DROP WM-Y 0= IF WM-X WM-DST ! THEN -1 EXIT THEN
  DUP 0CA = IF
    DROP WM-INST @ 10 RSHIFT 0FF AND WM-Y 2DUP U< IF DROP ELSE NIP THEN
    WM-IMM @ + WM-CELL @ WM-PC ! -1 EXIT
  THEN
  DUP 0CE 0D0 WITHIN IF WM-BULK -1 EXIT THEN
  DUP 0CB 0CE WITHIN IF WM-RMW -1 EXIT THEN
  DUP 0= IF S" unreachable" JS-RANGEERROR THEN
  DUP 0C8 = IF DROP 0FE10 THEN DUP 0C9 = IF DROP 0FE17 THEN
  DUP 28 3C WITHIN OVER 0FE10 = OR OVER 0FE17 = OR IF
    DUP 36 = OVER 3A = OR OVER 3B = OR OVER 0FE17 = OR >R
    WM-X WM-Y ROT WM-IMM @ WM-ACCESS R> IF DROP ELSE WM-DST ! THEN -1 EXIT
  THEN
  WM-Y SWAP WM-UNARY WM-DST ! -1 ;
: X-WASM-THREAD ( -- v )
  0 WM-WORDS WM-LEN ! WM-PROG !
  1 WM-WORDS 102 0C1 * 2 + U< 0= WM-CHECK WM-REGS !
  2 WM-WORDS WM-G# ! WM-G !
  3 WM-VIEW WM-SIZE ! WM-BASE !
  WM-REGS @ @ WM-PC ! WM-REGS @ 4 + @ WM-SETFRAME
  BEGIN
    400 FOR
      WM-PC @ DUP WM-CELL @ WM-INST ! 1+ WM-CELL @ WM-IMM ! 2 WM-PC +!
      WM-INST @ 0FF AND WM-STEP 0= IF
        WM-PC @ WM-REGS @ ! WM-INDEX WM-REGS @ 4 + !
        WM-INST @ 0FF AND 10 = IF WM-IMM @ ELSE -1 THEN INT>V R> DROP EXIT
      THEN
    NEXT WATCH
  AGAIN ; 4 M: wasmThread
NATIVE-OFF

\ Shared by the threaded loop and the generic interpreter.
: X-WASM-FILL ( -- v ) 1 I-ARG 0 WM-VIEW WM-FILL UNDEF ; 2 M: wasmFill
: X-WASM-COPY ( -- v )
  0 WM-VIEW 1 WM-VIEW ROT OVER = 0= IF S" unequal copy lengths" JS-RANGEERROR THEN
  WM-COPY UNDEF ; 2 M: wasmCopy

\ The network delivers binary data as one-byte strings. Copy them in bulk.
: X-BINARY ( -- v )
  BUFFER-PROTO @ 0= IF LOAD-BYTES THEN
  0 ARG V>S FLAT DUP WIDE? IF DROP UNDEF EXIT THEN
  DUP LEN DUP BUFFER-PROTO @ NEW-BUFFER >R SWAP C + R@ 14 + @ ROT BYTES R> O>V ; 1 M: binary
: X-DOC    D-DOC NODE>V ;   0 M: doc
: X-PART   0 I-ARG DUP 0= IF DROP D-ROOT ELSE 1 = IF D-HEAD ELSE D-BODY THEN THEN NODE>V ;   1 M: part
: X-ELEMENT 1 I-ARG DUP 0< IF DROP C-HTML THEN CLASS-AT 0 T-ARG +CLASS  #CLASSES @ 1- INT>V ;   2 M: element       \ ("HTMLInputElement", class above it or -1)
: X-TAG    \ (name, class): elements of this name are of it
  0 T-ARG  DUP TAG-CLASSES# @ + 7FC > IF S" too many tags" JS-RANGEERROR THEN
  TAG-CLASSES TAG-CLASSES# @ + >R  1 I-ARG R@ C!  DUP R@ 1+ C!  DUP 2 + TAG-CLASSES# +!  R> 2 + SWAP MOVE UNDEF ;   2 M: tag
: X-NAME   0 N-ARG D-NAME TEXT>V ;   1 M: name
: X-SPACE  0 N-ARG D-SPACE INT>V ;   1 M: space
: X-ATTR   0 N-ARG 1 T-ARG D-ATTR@ ?TEXT ;   2 M: attr
: X-ATTRAT 0 N-ARG 1 I-ARG D-ATTR# IF 2DROP TEXT>V ELSE NULL THEN ;   2 M: attrAt
: X-SETATTR 2 T-ARG 0 N-ARG 1 T-ARG D-ATTR! TOUCHED BOOL>V ;   3 M: setAttr
: X-NOATTR 0 N-ARG 1 T-ARG D-ATTR- TOUCHED UNDEF ;   2 M: noAttr
: X-STY    0 N-ARG 1 T-ARG D-STYLE@ ?TEXT ;   2 M: sty
: X-SETSTY 2 T-ARG 0 N-ARG 1 T-ARG D-STYLE! TOUCHED BOOL>V ;   3 M: setSty
: MADE-NODE ( node -- v ) DUP 0= IF S" this page has too many nodes" JS-RANGEERROR THEN NODE>V ;
: X-MAKE   0 T-ARG 1 I-ARG D-NEW NODE>V ;   2 M: make
: X-TEXT   0 T-ARG D-TEXT MADE-NODE ;   1 M: text
: X-COMMENT 0 T-ARG D-COMMENT MADE-NODE ;   1 M: comment
: X-FRAGMENT S" template" 0 D-NEW DUP IF DUP C-FRAGMENT IS-A THEN MADE-NODE ;   0 M: fragment      \ so <tr> may be in it
: X-COPY   0 N-ARG 1 F-ARG D-COPY  DUP IF 0 N-ARG ITS-CLASS C-FRAGMENT = IF DUP C-FRAGMENT IS-A THEN THEN MADE-NODE ;   2 M: copy
: X-PUT    0 N-ARG 1 N-ARG 2 N0-ARG D-PUT TOUCHED BOOL>V ;   3 M: put
: X-OUT    0 N-ARG D-OUT TOUCHED UNDEF ;   1 M: out
: NEXT-IN  ( node root -- node' | 0 ) \ all that is in there, from top to bottom
  OVER D-FIRST ?DUP IF NIP NIP EXIT THEN
  BEGIN 2DUP = IF 2DROP 0 EXIT THEN  OVER D-NEXT ?DUP IF NIP NIP EXIT THEN  SWAP D-UP DUP 0= IF NIP EXIT THEN SWAP AGAIN ;
: NOBODY'S? ( root -- f ) \ has no script a node of this tree?
  DUP BEGIN DUP ITS-CLASS 0< 0= IF 2DROP 0 EXIT THEN  OVER NEXT-IN DUP 0= UNTIL 2DROP -1 ;
: X-EMPTY  0 N-ARG BEGIN DUP D-FIRST ?DUP WHILE DUP D-OUT DUP NOBODY'S? IF D-FREE ELSE DROP THEN REPEAT DROP TOUCHED UNDEF ;   1 M: empty
: X-DATA   0 N-ARG D-TEXT@ TEXT>V ;   1 M: data
: X-SETDATA 1 T-ARG 0 N-ARG D-TEXT! TOUCHED BOOL>V ;   2 M: setData
ROOT GOT                           \ text that comes in pieces
: +GOT     ( a u -- ) UTF8>S GOT @ SWAP CONCAT GOT ! ;
: GOT-ALL  ( -- v ) GOT @ S>V ;
: X-ALL    $EMPTY @ GOT !  0 N-ARG ['] +GOT D-TEXTS GOT-ALL ;   1 M: all
: X-HTML   $EMPTY @ GOT !  0 N-ARG 1 F-ARG ['] +GOT D-AS-HTML GOT-ALL ;   2 M: html
: X-SETHTML 1 T-ARG 0 N-ARG D-HTML! TOUCHED 0= IF S" this page has too many nodes" JS-RANGEERROR THEN UNDEF ;   2 M: setHtml
: X-FIND   \ (root, selector, many?): undefined if we do not know such a selector
  0 N-ARG 1 T-ARG D-SELECT 0= IF DROP UNDEF EXIT THEN
  2 F-ARG 0= IF 0 D-FIND NODE>V EXIT THEN
  0 NEW-ARRAY O>V >JS  0 BEGIN 2DUP D-FIND NIP DUP WHILE DUP NODE>V TOP @ APPEND REPEAT 2DROP JS> ;   3 M: find
: X-FITS   0 N-ARG 1 T-ARG D-SELECT IF D-FITS? BOOL>V ELSE DROP UNDEF THEN ;   2 M: fits
: X-BYID   0 T-ARG DUP IF D-BY-ID ELSE 2DROP 0 THEN NODE>V ;   1 M: byId
VARIABLE NAMES                         \ a class with one object, which has the elements that have an id under their names
: BY-NAME  ( n key -- v -1 | 0 ) NIP DUP 0< 0= IF DROP 0 EXIT THEN  KEY-TEXT DUP IF OVER C@ 3 < ELSE -1 THEN 0= IF D-BY-ID ELSE 2DROP 0 THEN  DUP IF NODE>V -1 THEN ;
: X-NAMES  1 NAMES @ HOST ;   0 M: names
: X-VERSION EDITS# @ INT>V ;   0 M: version

\ --- the layout, and what of it is on the glass ---
: TO-DATE  ( -- ) D-CHANGED? IF ['] D-UPDATE CATCH ?DUP IF DUP CANNOT-GO = IF DROP JS-STOP ELSE THROW THEN THEN THEN ;
: >64      ( n -- ) N>F 0 3F900000 F* F>V >JS ;
: X-BOX    0 N-ARG TO-DATE D-BOX 0= IF 2DROP 2DROP NULL EXIT THEN  >R >R SWAP >64 >64 R> >64 R> >64 4 JARRAY JS> ;   1 M: box
\ Measure descendants separately, so a constrained box can report its overflowing content.
: X-EXTENT 0 N-ARG TO-DATE LAID-AT DUP 0 > IF
    DUP NEXT-OF SWAP 1+ SWAP -1 D-BOUNDS? IF U-RIGHT @ IN-CSS >64 U-DOWN @ IN-CSS >64 2 JARRAY JS> EXIT THEN
  ELSE DROP THEN NULL ;  1 M: extent
: X-UTILITIES BY-CLASSES @ 'CLASSES @ AND BOOL>V ;  0 M: nativeUtilities
: X-SEEN   0 N-ARG 1 T-ARG TO-DATE D-SEEN ?TEXT ;   2 M: seen

\ --- what waits for the loop ---
VARIABLE WAKE-AT   -1 WAKE-AT !    \ ms, -1: no timer
VARIABLE FRAME?   VARIABLE LOOKS?   VARIABLE LOOK-DUE   VARIABLE STEP?   VARIABLE RAPT
VARIABLE GO-HOW    -1 GO-HOW !     \ 0 another page, 1 instead of this one, 2 this one again, 3 the one before
CREATE GO-URL URL-ROOM ALLOT   VARIABLE GO-URL#
: X-NOW    CLOCK F>V ;   0 M: now
: X-WAKE   0 I-ARG WAKE-AT ! UNDEF ;   1 M: wake
: X-FRAME  0 F-ARG FRAME? ! UNDEF ;   1 M: frame
: X-LOOK   0 F-ARG DUP LOOKS? ! LOOK-DUE ! UNDEF ;   1 M: look
: X-STEP   -1 STEP? ! UNDEF ;   0 M: step
: X-RAPT   0 I-ARG RAPT ! UNDEF ;   1 M: rapt
: X-LOG    1 T-ARG TO-LOG UNDEF ;   2 M: log
: X-ADDRESS PAGE-ADDRESS TEXT>V ;   0 M: address
: X-GO     0 T-ARG DUP URL-ROOM > IF 2DROP S" too long an address" JS-RANGEERROR THEN  DUP GO-URL# ! GO-URL SWAP MOVE  1 I-ARG GO-HOW ! UNDEF ;   2 M: go
\ The loader already has a JS string. Keep it instead of encoding and decoding the entire script again.
: X-EVAL   0 ARG V>S START-RUN RUN-STRING 0= IF JTHROW THEN JS> ;   1 M: eval
0 CONSTANT 'MORE        \ jsmore.fth is gone; MORE-IN would now find jpeg.fth's word of that name
S" JS-JOBS" MAYBE CONSTANT 'JOBS
: JOBS     ( -- ) 'JOBS ?DUP IF EXECUTE THEN ;
: X-JOBS   JOBS UNDEF ;   0 M: jobs
S" 'RANDOM" MAYBE CONSTANT 'CHANCE                          \ of crypto.fth: from the hardware. Without it only a guess
VARIABLE GUESS
: CHANCE   ( -- n ) 'CHANCE DUP IF EXECUTE @ DUP IF EXECUTE 0= IF DROP 0 THEN THEN THEN  ?DUP 0= IF GUESS @ 19660D * TICKS + 3C6EF35F + DUP GUESS ! 10 RSHIFT THEN ;
: X-RANDOM CHANCE FF AND INT>V ;   0 M: random

\ --- fields: what is typed into them, and the keyboard on the glass. TYPING is 2 then ---
VARIABLE FIELD-NODE   0 FIELD-NODE !
S" D-VALUE!" MAYBE CONSTANT 'VALUE!   S" D-CHECK!" MAYBE CONSTANT 'CHECK!   S" D-FOCUS!" MAYBE CONSTANT 'FOCUS!
: X-CHECK  'CHECK! IF 1 F-ARG 0 N-ARG 'CHECK! EXECUTE THEN TOUCHED UNDEF ;   2 M: check

\ --- text and bytes: a text with one character for each byte ---
: BYTES>TEXT ( s a -- u ) \ the bytes themselves
  >R FLAT DUP LEN FOR DUP R@ 1- CHAR@ R> R@ OVER >R + 1- C! NEXT LEN R> DROP ;
: X-UTF8   0 ARG V>S FLAT DUP LEN SWAP WIDE? IF DROP 0 ARG EXIT THEN  0 ARG V>S FLAT C + SWAP
  DUP 3 < 0= IF OVER @ FFFFFF AND BFBBEF = IF 3 - SWAP 3 + SWAP THEN THEN TEXT>V ;   1 M: utf8
: X-TOUTF8 0 T-ARG A>S S>V ;   1 M: toUtf8
: X-LATIN  0 ARG BYTES-OF IF A>S S>V ELSE $EMPTY @ S>V THEN ;   1 M: latin

\ --- requests: one at a time, in a task beside the pictures. All that a page may ask of the network goes through ASK-NET, and
\ all that says whether it may see the answer through MAY-SEE? ---
VARIABLE REQ       0 REQ !         \ 0 none, 1 waits, 2 is on its way, 3 is here
VARIABLE REQ-HOW                   \ 1 fetch, 2 a script, 3 a picture, of which only the size is told
CREATE REQ-URL URL-ROOM ALLOT   VARIABLE REQ-URL#   CREATE REQ-METHOD 10 ALLOT   VARIABLE REQ-METHOD#
2000 CONSTANT REQ-HEADS            \ room for its lines
VARIABLE REQ-HEAD#   VARIABLE REQ-BODY   VARIABLE REQ-BODY#
VARIABLE REQ-CODE   VARIABLE REQ-TEXT   VARIABLE REQ-TEXT#   VARIABLE REQ-W   VARIABLE REQ-H
CREATE REQ-END URL-ROOM ALLOT   VARIABLE REQ-END#          \ where the answer came from
VARIABLE REQ-HEADS#                \ of the answer's head, in the same room: name:value, each with an end of line
CREATE REQ-KEPT URL-ROOM ALLOT
: REQ-TEXT-AT ( -- a ) NET-AT 110000 + ;                    \ heads, up to 100000 of a body, then 400000 for the answer
: KEPT-TEXT ( a u to room -- u ) 2PICK < IF S" too long" JS-RANGEERROR THEN SWAP DUP >R MOVE R> ;
: X-SEND   \ (id, method, address, lines, body, how)
  1 T-ARG REQ-METHOD F KEPT-TEXT REQ-METHOD# !  2 T-ARG REQ-URL URL-ROOM KEPT-TEXT REQ-URL# !
  3 T-ARG NET-AT REQ-HEADS KEPT-TEXT REQ-HEAD# !  NET-AT REQ-HEADS + REQ-BODY !
  4 ARG V>S DUP LEN 100000 > IF S" too long a body" JS-RANGEERROR THEN REQ-BODY @ BYTES>TEXT REQ-BODY# !
  5 I-ARG REQ-HOW !  1 REQ ! UNDEF ;   6 M: send

\ --- into the engine, and out of it ---
VARIABLE BUSY      0 BUSY !        \ a script runs
VARIABLE OLD-PAUSE                    \ PAUSE of the others
: PAUSED   ( -- ) OLD-PAUSE @ ?DUP IF EXECUTE THEN ;
VARIABLE 'SCRIPTS-TURN   ' PAUSED 'SCRIPTS-TURN !   \ ( -- ) PAUSE while a script runs; domout.fth: the viewer's turn
\ While the engine makes a word, the dictionary is its room for code. If it pauses then, the others (the viewer, the prompt)
\ get the dictionary as it was, and the engine gets its own back after
VARIABLE O-DP   VARIABLE O-LATEST   VARIABLE O-LO   VARIABLE O-SPAN
: OUTSIDE  ( -- ) DP @ O-DP !  LATEST @ O-LATEST !  DP-LO @ O-LO !  DP-SPAN @ O-SPAN ! ;
: MAKING?  ( -- f ) HERE CODE0 @ CODE-END @ WITHIN ;
: BREATH   ( -- )
  MAKING? 0= IF PAUSE OUTSIDE EXIT THEN
  DP @ LATEST @ DP-LO @ DP-SPAN @  O-DP @ DP !  O-LATEST @ LATEST !  O-LO @ DP-LO !  O-SPAN @ DP-SPAN !
  PAUSE  OUTSIDE  DP-SPAN ! DP-LO ! LATEST ! DP !  NATIVE-ON ;
: WITH-SCRIPT ( .. xt -- .. )
  OUTSIDE  SPENT @ JS-LIMIT  'PAUSE @ OLD-PAUSE !  'SCRIPTS-TURN @ 'PAUSE !  -1 BUSY !  CATCH  0 BUSY !  OLD-PAUSE @ 'PAUSE !  THROW ;
: COMPLAINED ( -- ) \ what was thrown is on the JS stack
  JS> ERROR>S S" Uncaught " A>S SWAP CONCAT S>TEXT TO-LOG ;
: PAGE[    ( what -- ) PAGE-FN @ KEPT >JS JUNDEF INT>V >JS ;               \ then its arguments, then
: MENDS    ( -- ) \ nothing inside comes to its end when a script is stopped: timers and events are put in order
  F PAGE[ 1 ['] JS-CALL WITH-SCRIPT IF JS> 2DROP ELSE COMPLAINED THEN ;
: ]PAGE    ( n -- f ) \ n with the first one. f: what it says
  ['] JS-CALL WITH-SCRIPT IF JS> TRUTH ELSE COMPLAINED MENDS 0 THEN  'JOBS IF ['] JOBS WITH-SCRIPT THEN ;
: TELL     ( what -- ) PAGE[ 1 ]PAGE DROP ;
: REJECTED ( p p r r -- ) \ nobody handles this promise: unhandledrejection, or the console
  PAGE-FN @ 0= IF 2DROP 2DROP EXIT THEN  >R >R >R >R C PAGE[ R> R> >JS R> R> >JS 3 JS-CALL IF JDROP ELSE JS> 2DROP THEN ;   ' REJECTED 'JS-REJECTED !
: ARG,     ( n -- ) INT>V >JS ;

\ --- what fingers and keys want, until no script runs. Three cells each: what, x, y ---
40 CONSTANT MOST-WAIT   CREATE WAITS MOST-WAIT C * ALLOT   VARIABLE #WAITS
: WAIT-AT  ( i -- a ) C * WAITS + ;
: DROP-WAIT ( i -- )
  DUP 1+ WAIT-AT OVER WAIT-AT ROT #WAITS @ SWAP - 1- C * MOVE  -1 #WAITS +! ;
: ROOM-WAIT? ( -- f ) \ when full, make room by dropping the oldest move
  #WAITS @ MOST-WAIT < IF -1 EXIT THEN
  #WAITS @ 0 BEGIN 2DUP > WHILE DUP WAIT-AT @ 2 = IF NIP DROP-WAIT -1 EXIT THEN 1+ REPEAT 2DROP 0 ;
: +WAIT    ( x y what -- ) \ keep the sampled positions between a finger's coming and going
  ROOM-WAIT? 0= IF DROP 2DROP EXIT THEN
  #WAITS @ WAIT-AT SWAP OVER ! SWAP OVER 8 + ! 4 + !  1 #WAITS +! ;
: WAIT-1   ( -- x y what ) \ the first
  WAITS DUP 4 + @ SWAP DUP 8 + @ SWAP @  0 DROP-WAIT ;
: SINCE?    ( ticks ms -- f ) HZ 3E8 / * SWAP TICKS SWAP - U> 0= ;
VARIABLE KEEPS     VARIABLE KEEPS-SINCE                     \ 0: we do not know, 1: the page may move, 2: the script keeps the finger
: LISTENS? ( -- f ) AWAKE @ OPENING? @ 0= AND ;         \ not while another page comes: then only the viewer
: KEY-NAME ( c -- a u | 0 ) \ those that are no letter
  DUP D = OVER A = OR IF DROP S" Enter" EXIT THEN  DUP 8 = OVER 7F = OR IF DROP S" Backspace" EXIT THEN  DUP 1B = IF DROP S" Escape" EXIT THEN
  DUP 9 = IF DROP S" Tab" EXIT THEN  DUP C8 = IF DROP S" ArrowUp" EXIT THEN  DUP D0 = IF DROP S" ArrowDown" EXIT THEN
  DUP CB = IF DROP S" ArrowLeft" EXIT THEN  DUP CD = IF DROP S" ArrowRight" EXIT THEN  DUP C9 = IF DROP S" PageUp" EXIT THEN
  DUP D1 = IF DROP S" PageDown" EXIT THEN  DUP C7 = IF DROP S" Home" EXIT THEN  DUP CF = IF DROP S" End" EXIT THEN  DROP 0 ;
CREATE ONE-KEY 0 ,
VARIABLE 'KEY-LEFT   ' DROP 'KEY-LEFT !                  \ ( c -- ) a key no script took; domout.fth: what the viewer does with it
: SAY-KEY  ( c -- ) \ what a script leaves alone does what it always does
  DUP 7F > OVER 20 < OR OVER 7F = OR IF DUP KEY-NAME DUP 0= IF 2DROP EXIT THEN ELSE DUP ONE-KEY C! ONE-KEY 1 THEN
  6 PAGE[ TEXT>V >JS 2 ]PAGE IF DROP EXIT THEN  'KEY-LEFT @ EXECUTE ;
VARIABLE NO-TAP    0 NO-TAP !      \ a script wanted no more of the finger that has just gone
: SAY-ONE  ( -- )
  WAIT-1 DUP 6 = IF 2DROP SAY-KEY EXIT THEN
  DUP 5 = NO-TAP @ AND IF 2DROP DROP 0 NO-TAP ! EXIT THEN
  DUP 5 = IF PAGE[ SWAP ARG, ARG, 3 ]PAGE DROP EXIT THEN
  4 PAGE[ DUP >R ARG, SWAP ARG, ARG, 0 ARG, 5 ]PAGE  R>                 ( kept? kind )
  0 NO-TAP !  DUP 3 = IF OVER NO-TAP ! THEN
  KEEPS @ IF 2DROP EXIT THEN  SWAP IF DROP 2 KEEPS ! ELSE 2 = IF 1 KEEPS ! THEN THEN ;

\ --- a page begins, and is over ---
: A-LETTER?  ( c -- f ) 20 OR 61 7B WITHIN ;
: ON-THERE? ( a u -- f ) \ is there anything like onclick=
  FOR COUNT 6F = IF DUP C@ 6E = OVER 2 - C@ 21 < AND IF DUP BEGIN 1+ DUP C@ A-LETTER? 0= UNTIL  C@ 3D = IF R> 2DROP -1 EXIT THEN THEN THEN NEXT DROP 0 ;
: HAS-SCRIPTS? ( -- f ) T script FIRST-OF IF -1 ELSE 3 PAGE'S @ 4 PAGE'S @ ON-THERE? THEN ;
VARIABLE EPOCH                     \ one more with each collection
: LIVES    ( node -- ) DUP D-OWN DUP IF @ FF AND DUP IF 1- CLASS-AT HOST-LIVE ELSE 2DROP THEN ELSE 2DROP THEN ;
: EACH-IN  ( root xt -- ) SWAP DUP BEGIN DUP >R 2PICK EXECUTE R> OVER NEXT-IN DUP 0= UNTIL 2DROP DROP ;
: ROOT-OF  ( node -- root ) BEGIN DUP D-UP ?DUP WHILE NIP REPEAT ;
: ALL-ATTACHED ( -- ) 1 EPOCH +!  D-DOC ['] LIVES EACH-IN ;                \ what is in the document lives
: RELATED  ( node -- ) \ and of a tree outside of it all, if one of it does: once for each tree
  ROOT-OF DUP D-DOC = IF DROP EXIT THEN  DUP D-OWN DUP 0= IF 2DROP EXIT THEN
  DUP @ 8 RSHIFT EPOCH @ FFFFFF AND = IF 2DROP EXIT THEN  DUP @ FF AND EPOCH @ 8 LSHIFT OR SWAP !  ['] LIVES EACH-IN ;
: OVER-WITH ( node -- ) \ no script knows it any more
  DUP D-OWN ?DUP 0= IF DROP EXIT THEN  0 SWAP !  ROOT-OF DUP D-DOC = IF DROP EXIT THEN  DUP NOBODY'S? IF D-FREE ELSE DROP THEN ;
: LIVES-OF-NODES ( -- ) #CLASSES @ FOR ['] RELATED ['] OVER-WITH R@ 1- CLASS-AT CLASS-LIFE NEXT  ['] ALL-ATTACHED 'HOST-ROOTS ! ;
: NO-DRAWER ;
VARIABLE 'DRAWERS   ' NO-DRAWER 'DRAWERS !                    \ ( -- ) when a page with scripts begins: domcanvas.fth, and WebGL, bring what
                                                           \ getContext finds. Each does what was in there before it, too
VARIABLE 'DRAWN     ' NO-DRAWER 'DRAWN !                       \ ( -- ) after the scripts of a turn: does the glass have to show something new?
: +CONTEXT ( f a u -- ) \ getContext of that name is this function of a script, KEEP has it; see domcanvas.fth
  E PAGE[ TEXT>V >JS KEPT >JS 3 ]PAGE DROP ;
: SET-PAGE ( -- f ) \ domjs.fth runs; it gives us PAGE-FN
  0 TAG-CLASSES# !  BASE-CLASSES NODE-GETTERS  0 S" WindowProperties" HOST-CLASS NAMES !  ['] BY-NAME 0 NAMES @ HOST-INDEX
  'MORE IF 'MORE WITH-SCRIPT 0= IF COMPLAINED 0 EXIT THEN THEN  DOM-JS DUP 4 + SWAP @ ['] JS-RUN WITH-SCRIPT 0= IF COMPLAINED 0 EXIT THEN
  JUNDEF NEW-OBJECT DOM-LIB OVER INSTALL O>V >JS 1 ['] JS-CALL WITH-SCRIPT 0= IF COMPLAINED 0 EXIT THEN
  JS> KEEP PAGE-FN !  LIVES-OF-NODES  'DRAWERS @ EXECUTE -1 ;
: RESET-ALL ( -- )
  -1 WAKE-AT !  0 FRAME? !  0 LOOKS? !  0 LOOK-DUE !  0 STEP? !  0 RAPT !  -1 GO-HOW !  0 REQ !  0 #WAITS !  0 KEEPS !
  TICKS CLOCK-LAST !  0 0 CLOCK-MS V!  1 EDITS# +! ;

\ --- once in each round of the viewer's loop, alone ---
: ANSWER-ROOM ( -- ) \ collect unreachable script and response strings before a large copy
  RUNS @ IF EXIT THEN  REQ-TEXT# @ 10000 U< IF EXIT THEN
  REQ-TEXT# @ C + FFF + C RSHIFT FIND-RUN IF DROP EXIT THEN
  1 WANT-GC !  COLLECT  SWEEP-ALL ;
: ANSWER-ARGS ( -- )
  7 PAGE[ REQ-CODE @ ARG,  NET-AT REQ-HEADS# @ TEXT>V >JS  REQ-END REQ-END# @ TEXT>V >JS  REQ-TEXT @ REQ-TEXT# @ A>S S>V >JS
  REQ-W @ ARG, REQ-H @ ARG, ;
: ANSWERED ( -- )
  0 REQ !  ANSWER-ROOM  JSP@ >R  ['] ANSWER-ARGS CATCH ?DUP IF
    R@ JSP!  DUP JS-THROWS <> IF R> DROP THROW THEN DROP
    UNDEF THROWN V!  7 PAGE[ 0 ARG,  3 FOR $EMPTY @ S>V >JS NEXT  0 ARG, 0 ARG,
  THEN R> DROP  7 ]PAGE DROP ;
DECIMAL
