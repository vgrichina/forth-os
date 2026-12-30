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
VARIABLE EDITS#                     \ changes reported to the viewer
VARIABLE DOM-ONLY#                  \ also invalidate JS collections on a nonvisual insert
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
\ The host creates its message blueprint before page scripts run.
\ Copy its slots, including spill slots, while sharing its immutable shape.
: X-COPY-RECORD ( -- v )
  0 ARG %OBJ <> IF DROP UNDEF EXIT THEN
  DUP C@ %PLAIN <> OVER DICT? OR IF DROP UNDEF EXIT THEN
  DUP SHAPE OVER CAP %PLAIN MADE
  OVER 10 + OVER 10 + 3PICK CAP VCOPY
  OVER 8 + @ ?DUP IF
    DUP 4 + @ DUP NEW-VALUES >R
    SWAP 8 + R@ 8 + ROT VCOPY R> OVER 8 + !
  THEN NIP O>V ;   1 M: copyRecord
\ Validate the internal typed-array brand before reading the backing.
: ATOMIC-ATTACHED ( o -- o )
  DUP 28 + @ ?DUP IF 14 + @ IF EXIT THEN THEN
  S" Cannot access a detached typed array" JS-TYPEERROR ;
: ATOMIC-VIEW ( kinds -- o )
  >R 0 ARG OBJECT? IF
    0 ARG DROP DUP C@ %TYPED = IF DUP 18 + @ 1 SWAP LSHIFT R@ AND IF R> DROP ATOMIC-ATTACHED EXIT THEN THEN DROP
  THEN R> DROP S" Expected an integer typed array" JS-TYPEERROR ;
: ATOMIC-INDEX ( o -- i o ) \ range against the original length
  DUP LENGTH >R
  1 ARG DUP %INT = 0= IF 2DROP 1 ARG>JS POPNUM >INTEGER THEN
  %INT = IF DUP R@ U< IF R> DROP SWAP EXIT THEN THEN
  R> DROP S" Invalid atomic index" JS-RANGEERROR ;
: X-ATOMIC-LOAD 7B ATOMIC-VIEW ATOMIC-INDEX ATOMIC-ATTACHED TYPED@ ;   2 M: load
: X-ATOMIC-STORE
  7B ATOMIC-VIEW ATOMIC-INDEX >R >R
  2 ARG>JS POPNUM >INTEGER 2DUP R> R> ATOMIC-ATTACHED TYPED! ;   3 M: store
: X-ATOMIC-NOTIFY
  20 ATOMIC-VIEW ATOMIC-INDEX 2DROP
  2 ARG 2DUP UNDEF? IF 2DROP ELSE >JS POPNUM 2DROP THEN 0 %INT ;   2 M: notify
' WFAST-RESET +LIB
\ A JS import can compile or run a different module before returning.
\ Mark each entry that borrows the shared Wasm compiler or runner state.
VARIABLE WM-TURN   VARIABLE WM-OTHER
: WM-ENTER 1 WM-TURN +! 1 WM-OTHER +! ;
: WF-INTEGER ( argument -- n )
  ARG DUP %INT = WF-ASSERT DROP ;
: WF-TABLES ( module n -- )
  WF-MOD# ! WF-MOD !
  4 ARG BYTES-OF 7 = WF-ASSERT 2 RSHIFT WF-FUNC# ! WF-TYPEIDS !
  5 ARG BYTES-OF 7 = WF-ASSERT DUP 7 AND 0= WF-ASSERT 3 RSHIFT
  WF-FUNC# @ OVER U< 0= WF-ASSERT WF-FUNC# @ SWAP - WF-NF ! WF-RANGES !
  6 ARG BYTES-OF 2 = WF-ASSERT WF-TYPE# ! WF-SIGS !
  0 WF-IMPORTS ! -1 WF-INDEXED ! -1 WF-HAS-MEM ! ;
: WF-INDEX ( module n index -- ) >R WF-TABLES R> WF-COMPILE ;
CREATE WF-BOUNDED WF-HANDLE-MAX ALLOT
: WF-INSTALL ( -- handle )
  WF-COUNT @ WF-HANDLE-MAX U< WF-ASSERT
  WF-BYTES WF-USED @ + WF-ARENA-MAX U< WF-ASSERT
  CODE> @ WF-ENTRY-ALIGN DUP WF-BYTES + CODE-END @ U> 0= WF-ASSERT
  DUP WF-PUBLISH DUP WF-BYTES + CODE> ! WF-BYTES WF-USED +!
  WF-COUNT @ 10 * WF-HANDLES + 2DUP ! NIP
  WF-G# @ OVER C + ! WF-PARAMS @ OVER 4 + ! WF-SLOTS @ SWAP 8 + !
  WF-COUNT @ DUP WF-BOUNDED + WF-SUSPENDS @ 0= SWAP C! 1 WF-COUNT +! ;
VARIABLE WF-BUSY  0 WF-BUSY !
\ Compile the indexed bodies before a module starts. No instance addresses
\ are baked into a word. A failed body consumes no handle or code space.
VARIABLE WF-AOT# VARIABLE WF-SCANNED
: WF-AOT-RESET 0 WF-AOT# ! 0 WF-SCANNED ! ;
' WF-AOT-RESET +LIB
: WF-ONE ( i -- handle ) WF-COMPILE WF-INSTALL 80000000 OR ;
: WF-AHEAD ( -- )
  ARCH @ 2 = WF-ASSERT WF-BUSY @ 0= WF-ASSERT
  3 ARG BYTES-OF 2 = WF-ASSERT WF-G# ! WF-GT !
  0 ARG BYTES-OF 2 = WF-ASSERT WF-TABLES 2 WF-INTEGER WF-HAS-MEM !
  1 ARG BYTES-OF 7 = WF-ASSERT 2 RSHIFT WF-FUNC# @ = WF-ASSERT
  WF-NF @ BEGIN DUP WF-FUNC# @ U< WHILE
    DUP 3F AND 0= IF WATCH THEN
    WF-COUNT @ WF-HANDLE-MAX U< CODE-END @ CODE> @ - 100000 U< 0= AND 0= IF 2DROP EXIT THEN
    1 WF-SCANNED +! DUP ['] WF-ONE CATCH IF DROP ELSE
      >R 2DUP 4 * + R> SWAP ! 1 WF-AOT# +!
    THEN 1+
  REPEAT 2DROP ;
: X-WASM-AHEAD ( -- v ) WM-ENTER ['] WF-AHEAD CATCH ?DUP IF DUP -456 = IF DROP ELSE THROW THEN THEN UNDEF ; 7 M: wasmAhead
: WF-NEW ( -- handle )
  WF-COUNT @ WF-HANDLE-MAX U< WF-ASSERT
  0 ARG BYTES-OF 2 = WF-ASSERT 1 WF-INTEGER 2 WF-INTEGER
  DUP -1 = IF DROP WF-LINK WF-IMPORTS @ IF WF-HAS-MEM @ 0= WF-ASSERT THEN ELSE
    3 ARG BYTES-OF 2 = WF-ASSERT WF-G# ! WF-GT ! -2 = WF-ASSERT WF-INDEX
  THEN WF-INSTALL ;
: WF-FILL ( array -- )
  DUP LENGTH WF-ENTRY @ 4 + @ = WF-ASSERT
  ELEMS DUP 4 + @ WF-ENTRY @ 4 + @ U< 0= WF-ASSERT
  8 + WF-ENTRY @ 4 + @ FOR
    R@ 1- DUP 8 * 2PICK + V@ DUP %INT = WF-ASSERT DROP
    SWAP 4 * WF-LOCALS + !
  NEXT DROP ;
\ A callback can reenter the browser. Keep this frame intact until it
\ returns. A nested export can still use the threaded runtime.
: WF-JS-HOST ( argv argc import-index -- i32 )
  3 ARG >JS JUNDEF INT>V >JS
  DUP >R FOR DUP @ INT>V >JS 4 + NEXT DROP R> 1+
  -1 WF-BUSY ! ['] JCALL CATCH 0 WF-BUSY ! THROW JS> V>INT ;
: WF-PREPARE ( -- xt )
  WF-BUSY @ 0= WF-ASSERT
  0 WF-INTEGER DUP WF-COUNT @ U< WF-ASSERT 10 * WF-HANDLES + WF-ENTRY !
  0 WF-LOCALS WF-ENTRY @ 8 + @ 4 * WM-FILL
  1 ARG DUP %OBJ = WF-ASSERT DROP DUP ARRAY? WF-ASSERT WF-FILL
  2 ARG BYTES-OF ?DUP IF 2 = WF-ASSERT ELSE 0 0 THEN WF-MEMORY
  4 ARG BYTES-OF 6 = WF-ASSERT 2 RSHIFT WF-ENTRY @ C + @ = WF-ASSERT
  WF-LOCALS 150 + ! WF-ENTRY @ @ ;
: X-WASM-COMPILE ( -- v ) WM-ENTER ['] WF-NEW CATCH IF UNDEF ELSE INT>V THEN ; 7 M: wasmCompile
: WF-WATCH ( -- )
  -1 WF-BUSY ! ['] WATCH CATCH 0 WF-BUSY ! THROW ;
: WF-ERROR-TEXT ( status -- a u )
  DUP -2 = IF DROP S" integer divide by zero" EXIT THEN
  DUP -3 = IF DROP S" integer overflow" EXIT THEN
  DUP -4 = IF DROP S" Unaligned WebAssembly atomic access" EXIT THEN
  DUP -6 = IF DROP S" invalid conversion to integer" EXIT THEN
  0= IF S" WebAssembly memory access out of bounds" ELSE S" unreachable" THEN ;
: WF-RESULT? ( -- f )
  WF-OK? DUP -1 < IF WF-ERROR-TEXT JS-RANGEERROR THEN ;
: X-WASM-FAST ( -- v )
  WM-ENTER
  ['] WF-PREPARE CATCH IF UNDEF EXIT THEN
  ['] WF-WATCH SWAP ['] WF-JS-HOST SWAP WF-APPLY
  WF-RESULT? 0= IF DROP NULL EXIT THEN INT>V ; 5 M: wasmFast

\ memory.fill and memory.copy on already sliced byte views. The view
\ lengths bound all accesses, including when the two ranges overlap.
: WM-VIEW ( i -- a n )
  ARG BYTES-OF 2 = 0= IF S" expected a Uint8Array" JS-TYPEERROR THEN ;
NATIVE-ON
\ Threaded i32 functions. All offsets are checked against actual view sizes.
VARIABLE WM-PROG VARIABLE WM-LEN
VARIABLE WM-REGS VARIABLE WM-FRAME VARIABLE WM-PC VARIABLE WM-INST VARIABLE WM-IMM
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
\ The high bit distinguishes a native handle from a program offset.
\ Resolve an internal call once, straight from the module's body index.
\ WF-INDEX rejects imports, including those reached through inlining.
: WM-COMPILE ( -- tagged )
  WF-COUNT @ WF-HANDLE-MAX U< WF-ASSERT
  8 ARG BYTES-OF 2 = WF-ASSERT WF-G# ! WF-GT !
  7 ARG BYTES-OF 2 = WF-ASSERT WM-IMM @ WF-INDEX
  WF-INSTALL 80000000 OR DUP WM-IMM @ WM-CELL ! ;
: WM-NO-HOST ( argv argc index -- ) 0 WM-CHECK ;
: WM-APPLY ( -- result )
  WM-BASE @ WM-SIZE @ WF-MEMORY WM-G @ WF-LOCALS 150 + !
  ['] WF-WATCH ['] WM-NO-HOST WF-ENTRY @ @ WF-APPLY
  WF-RESULT? 0= IF WM-ACCESS-BOUNDS THEN ;
: WM-NATIVE ( tagged -- handled? )
  WF-BUSY @ IF DROP 0 EXIT THEN
  7FFFFFFF AND DUP WF-COUNT @ U< WM-CHECK 10 * WF-HANDLES + WF-ENTRY !
  WF-ENTRY @ C + @ WM-G# @ = WM-CHECK
  WF-ENTRY @ 4 + @ DUP WM-INST @ 10 RSHIFT 0FF AND = WM-CHECK
  DUP WM-INST @ 8 RSHIFT 0FF AND + 101 U< WM-CHECK
  0 WF-LOCALS WF-ENTRY @ 8 + @ 4 * WM-FILL
  4 * WM-DST WF-LOCALS ROT WA-BYTES
  WM-APPLY WM-DST ! -1 ;
: WM-RETURN ( n -- done? )
  WM-INDEX DUP 0= IF DROP WM-FRAME @ ! -1 EXIT THEN
  1- WM-SETFRAME WM-FRAME @ 400 + @ WM-PC !
  WM-FRAME @ 404 + @ WM-SLOT ! 0 ;
\ Tail calls reuse the current frame, including its caller's return slot.
\ The table holds function indices. Check its bounds and the signature
\ before looking up the program offset or compiled handle.
VARIABLE WM-OUT
: WM-INDIRECT ( -- )
  9 WM-WORDS WM-Y DUP ROT U< WM-CHECK 4 * + @
  4 WM-WORDS 2PICK SWAP U< WM-CHECK
  OVER 4 * + @ WM-IMM @ = WM-CHECK WM-IMM ! ;
: WM-CALL ( -- handled? )
  WM-IMM @ WM-CELL @ DUP 0= IF
    DROP WF-BUSY @ IF 0 EXIT THEN
    ['] WM-COMPILE CATCH IF 0 EXIT THEN
  THEN
  DUP -1 = IF DROP 0 EXIT THEN
  DUP 0< IF WM-NATIVE DUP IF WM-INST @ 2 AND IF
    DROP WM-DST @ WM-RETURN IF -1 WM-OUT ! 0 ELSE -1 THEN THEN THEN EXIT THEN
  DUP WM-CELL @ OVER 1+ WM-CELL @ ( pc args locals )
  OVER 101 U< OVER 101 U< AND WM-CHECK
  2DUP + 101 U< WM-CHECK
  WM-INST @ 8 RSHIFT 0FF AND 2PICK + 101 U< WM-CHECK
  ROT 2 + WM-INST @ 2 AND IF
    WM-PC ! WM-DST
  ELSE
    WM-PC @ WM-FRAME @ 400 + ! WM-PC !
    WM-INST @ 8 RSHIFT 0FF AND WM-FRAME @ 404 + !
    WM-DST WM-INDEX 1+ WM-SETFRAME
  THEN
  2PICK 4 * WM-FRAME @ SWAP WA-BYTES
  SWAP 4 * WM-FRAME @ + SWAP 4 * 0 ROT ROT WM-FILL -1 ;
\ Single-agent read/modify/write. Check the address and alignment before
\ changing either memory or the result register.
: WM-RMW ( op -- )
  WM-DST @ WM-IMM @ 4 WM-EFFECTIVE-ADDRESS DUP 3 AND IF WM-ACCESS-BOUNDS THEN
  DUP @ >R SWAP
  DUP 0CD = IF DROP WM-X R@ = IF WM-Y OVER ! THEN
  ELSE 0CB = IF R@ WM-Y + ELSE WM-Y THEN OVER ! THEN
  DROP R> WM-DST ! ;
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
  DUP 10 14 WITHIN IF
    1 AND IF WM-INDIRECT THEN
    WM-IMM @ WM-OUT ! WM-CALL DUP IF -1 WM-OUT ! THEN EXIT THEN
  DUP 1B = IF DROP WM-Y 0= IF WM-X WM-DST ! THEN -1 EXIT THEN
  DUP 0CA = IF
    DROP WM-INST @ 8 RSHIFT 0FFFF AND WM-Y 2DUP U< IF DROP ELSE NIP THEN
    WM-IMM @ + WM-CELL @ WM-PC ! -1 EXIT
  THEN
  DUP 0D0 = IF DROP WM-DST @ WM-IMM @ 8 WM-EFFECTIVE-ADDRESS WM-DST 8 WA-BYTES -1 EXIT THEN
  DUP 0D1 = OVER 0D2 = OR IF
    WM-DST >R R@ @ R@ 8 + @ XOR R@ 4 + @ R@ 0C + @ XOR OR 0=
    SWAP 0D2 = XOR 1 AND R> ! -1 EXIT THEN
  DUP 0CE 0D0 WITHIN IF WM-BULK -1 EXIT THEN
  DUP 0CB 0CE WITHIN IF WM-RMW -1 EXIT THEN
  DUP 0= IF S" unreachable" JS-RANGEERROR THEN
  DUP 0C8 = IF DROP 0FE10 THEN DUP 0C9 = IF DROP 0FE17 THEN
  DUP 28 3C WITHIN OVER 0FE10 = OR OVER 0FE17 = OR IF
    DUP 36 = OVER 3A = OR OVER 3B = OR OVER 0FE17 = OR >R
    WM-X WM-Y ROT WM-IMM @ WM-ACCESS R> IF DROP ELSE WM-DST ! THEN -1 EXIT
  THEN
  WM-Y SWAP WM-UNARY WM-DST ! -1 ;
\ At most 31 simple instructions, then one ordinary dispatch. Keep calls,
\ atomics, traps and the watchdog on the common Forth path.
: WM-ACCELERATOR
  S" WM-BURST" FIND IF
    S" : WM-ADVANCE WM-PROG @ WM-LEN @ WM-FRAME @ WM-BASE @ WM-SIZE @ WM-G @ WM-G# @ WM-PC @ WM-BURST WM-PC ! ; 40 CONSTANT WM-QUOTA"
  ELSE S" : WM-ADVANCE ; 400 CONSTANT WM-QUOTA" THEN EVALUATE ;
WM-ACCELERATOR
: X-WASM-THREAD ( -- v )
  WM-ENTER
  0 WM-WORDS WM-LEN ! WM-PROG !
  1 WM-WORDS 102 0C1 * 2 + U< 0= WM-CHECK WM-REGS !
  2 WM-WORDS WM-G# ! WM-G !
  3 WM-VIEW WM-SIZE ! WM-BASE !
  -1 WM-OUT ! WM-REGS @ @ WM-PC ! WM-REGS @ 4 + @ WM-SETFRAME
  BEGIN
    WM-QUOTA FOR WM-ADVANCE
      WM-PC @ DUP WM-CELL @ WM-INST ! 1+ WM-CELL @ WM-IMM ! 2 WM-PC +!
      WM-INST @ 0FF AND WM-STEP 0= IF
        WM-PC @ WM-REGS @ ! WM-INDEX WM-REGS @ 4 + !
        WM-OUT @ INT>V R> DROP EXIT
      THEN
    NEXT WATCH
  AGAIN ; A M: wasmThread
HEX NATIVE-ON

\ waops.fth supplies the raw execution and a standalone ARM64 FP backend.
' JS-RANGEERROR 'WASM-TRAP !
' BYTES 'WF-COPY !
' BYTES 'WA-BYTES !  ' VFILL 'WA-VFILL !
TEXT{ WX-PORTABLE
\ Portable scalar Wasm with the JavaScript engine's common float words.
HEX NATIVE-ON
VARIABLE WXF-LEFT  VARIABLE WXF-RIGHT  VARIABLE WXF-WIDE?
VARIABLE WXF-KIND  VARIABLE WXF-SAT?
: WXF-GET ( a -- f ) WXF-WIDE? @ IF V@ ELSE @ 32>F THEN ;
: WXF-PUT ( f -- ) WXF-WIDE? @ IF WXF-LEFT @ V! ELSE F>32 WXF-LEFT @ ! THEN ;
: WXF-LEFT-F ( -- f ) WXF-LEFT @ WXF-GET ;
: WXF-RIGHT-F ( -- f ) WXF-RIGHT @ WXF-GET ;
: WXF-NOT-EQUAL ( f f -- flag ) F= 0= ;
: WXF-GREATER ( f f -- flag ) 2SWAP F< ;
: WXF-LESS-EQUAL ( f f -- flag ) 2OVER 2OVER F= >R F< R> OR ;
: WXF-GREATER-EQUAL ( f f -- flag ) 2SWAP WXF-LESS-EQUAL ;
CREATE WXF-REL
  ' F= , ' WXF-NOT-EQUAL , ' F< , ' WXF-GREATER , ' WXF-LESS-EQUAL , ' WXF-GREATER-EQUAL ,
: WXF-COMPARE ( i -- )
  DUP 6 < 0= DUP WXF-WIDE? ! IF 6 - THEN 4 * WXF-REL + @ >R
  WXF-LEFT-F WXF-RIGHT-F R> EXECUTE 1 AND WXF-LEFT @ ! ;
: WXF-NEAREST ( f -- f )
  DUP 0< >R FABS 2DUP FLOOR 2SWAP 2OVER F-
  2DUP 0 3FE00000 F= IF 2DROP 2DUP F>L DROP 1 AND ELSE 0 3FE00000 2SWAP F< THEN
  IF 0 3FF00000 F+ THEN R> IF FNEG THEN ;
: WXF-EXTREME ( f f max? -- f )
  >R 2OVER NAN? >R 2DUP NAN? R> OR IF 2DROP 2DROP R> DROP NAN EXIT THEN
  2OVER 2OVER F= IF
    2OVER NIP 0< R> XOR IF 2DROP ELSE 2SWAP 2DROP THEN EXIT THEN
  2OVER 2OVER F< R> XOR IF 2DROP ELSE 2SWAP 2DROP THEN ;
: WXF-MIN ( f f -- f ) 0 WXF-EXTREME ;
: WXF-MAX ( f f -- f ) -1 WXF-EXTREME ;
CREATE WXF-ROUND ' FCEIL , ' FLOOR , ' FTRUNC , ' WXF-NEAREST , ' FSQRT ,
CREATE WXF-ARITH ' F+ , ' F- , ' F* , ' F/ , ' WXF-MIN , ' WXF-MAX ,
: WXF-SIGN-ADDR ( a -- a' ) WXF-WIDE? @ IF 4 + THEN ;
: WXF-OPERATE ( i -- )
  DUP 0= IF DROP WXF-LEFT @ WXF-SIGN-ADDR DUP @ 7FFFFFFF AND SWAP ! EXIT THEN
  DUP 1 = IF DROP WXF-LEFT @ WXF-SIGN-ADDR DUP @ 80000000 XOR SWAP ! EXIT THEN
  DUP 0D = IF DROP
    WXF-RIGHT @ WXF-SIGN-ADDR @ 80000000 AND
    WXF-LEFT @ WXF-SIGN-ADDR DUP @ 7FFFFFFF AND ROT OR SWAP ! EXIT THEN
  DUP 7 < IF 2 - 4 * WXF-ROUND + @ >R WXF-LEFT-F R> EXECUTE WXF-PUT EXIT THEN
  7 - 4 * WXF-ARITH + @ >R WXF-LEFT-F WXF-RIGHT-F R> EXECUTE WXF-PUT ;
: WXF-I64? ( -- flag ) WXF-KIND @ 4 AND ;
: WXF-UNSIGNED? ( -- flag ) WXF-KIND @ 1 AND ;
: WXF-INT! ( lo hi -- )
  WXF-I64? IF WXF-LEFT @ V! ELSE DROP WXF-LEFT @ ! THEN ;
: WXF-TRUNC-HIGH ( -- )
  WXF-SAT? @ 0= IF S" integer overflow" JS-RANGEERROR THEN
  WXF-UNSIGNED? IF -1 -1 WXF-INT! ELSE
    WXF-I64? IF -1 7FFFFFFF ELSE 7FFFFFFF 0 THEN WXF-INT! THEN ;
: WXF-TRUNC-LOW ( -- )
  WXF-SAT? @ 0= IF S" integer overflow" JS-RANGEERROR THEN
  WXF-UNSIGNED? IF 0 0 WXF-INT! ELSE
    WXF-I64? IF 0 80000000 ELSE 80000000 0 THEN WXF-INT! THEN ;
: WXF-INT-CAST ( mode -- )
  DUP WXF-KIND ! 2 AND WXF-WIDE? !
  WXF-LEFT-F FTRUNC
  2DUP NAN? IF 2DROP WXF-SAT? @ 0= IF S" invalid conversion to integer" JS-RANGEERROR THEN 0 0 WXF-INT! EXIT THEN
  WXF-I64? IF 43E00000 ELSE 41E00000 THEN >R
  2DUP 0 WXF-UNSIGNED? IF 0 ELSE R@ 80000000 OR THEN F< IF R> DROP 2DROP WXF-TRUNC-LOW EXIT THEN
  2DUP 0 R> WXF-UNSIGNED? IF 100000 + THEN F< 0= IF 2DROP WXF-TRUNC-HIGH EXIT THEN
  WXF-KIND @ 5 AND 5 = IF
    2DUP 0 43E00000 F< 0= IF 0 43E00000 F- F>L 80000000 OR WXF-INT! EXIT THEN
  THEN F>L WXF-INT! ;
: WXF-SHR1 ( lo hi -- lo' hi' ) DUP 1F LSHIFT ROT 1 RSHIFT OR SWAP 1 RSHIFT ;
: WXF-NEG-LONG ( lo hi -- lo' hi' ) SWAP NEGATE DUP 0= >R SWAP -1 XOR R> IF 1+ THEN ;
: WXF-U64>F ( lo hi -- f )
  DUP 0< IF OVER 1 AND >R WXF-SHR1 SWAP R> OR SWAP L>F 0 40000000 F* ELSE L>F THEN ;
\ Exact integer-to-binary32 conversion, including uint64 near a midpoint.
: WXF-U64>SINGLE ( lo hi -- bits )
  DUP IF DUP WM-CLZ 40 SWAP - ELSE DROP DUP WM-CLZ 20 SWAP - 0 SWAP THEN
  DUP 0= IF DROP 2DROP 0 EXIT THEN
  DUP 1- 7E + 17 LSHIFT >R
  DUP 18 < IF 18 SWAP - NIP LSHIFT R> + EXIT THEN
  18 - 0 SWAP                                           ( lo hi sticky shifts )
  BEGIN DUP 1 > WHILE 1- >R >R OVER 1 AND R> OR >R WXF-SHR1 R> R> REPEAT
  IF >R OVER 1 AND >R WXF-SHR1 DROP DUP 1 AND R> R> ROT OR AND IF 1+ THEN ELSE 2DROP THEN
  R> + ;
: WXF-I64>SINGLE ( lo hi -- bits )
  DUP 0< IF WXF-NEG-LONG WXF-U64>SINGLE 80000000 OR ELSE WXF-U64>SINGLE THEN ;
: WXF-FLOAT-CAST ( i -- )
  DUP 4 = IF DROP WXF-LEFT @ V@ F>32 WXF-LEFT @ ! EXIT THEN
  DUP 9 = IF DROP WXF-LEFT @ @ 32>F WXF-LEFT @ V! EXIT THEN
  DUP 5 < 0= IF 5 - -1 ELSE 0 THEN WXF-WIDE? !
  DUP 2 < IF WXF-LEFT @ @ SWAP IF U>F ELSE N>F THEN WXF-PUT EXIT THEN
  DUP 3 = >R DROP WXF-LEFT @ V@
  WXF-WIDE? @ IF R> IF WXF-U64>F ELSE L>F THEN WXF-PUT EXIT THEN
  R> IF WXF-U64>SINGLE ELSE WXF-I64>SINGLE THEN WXF-LEFT @ ! ;
: WXF-EXTEND ( op -- )
  WXF-LEFT @ @ SWAP
  DUP 0AD = IF DROP 0 WXF-LEFT @ V! EXIT THEN
  DUP 0C2 = IF DROP 0FF AND DUP 80 AND IF -100 OR THEN ELSE
  0C3 = IF 0FFFF AND DUP 8000 AND IF -10000 OR THEN THEN THEN
  DUP 0< WXF-LEFT @ V! ;
: WXF-PORTABLE ( lhs rhs op -- )
  >R WXF-RIGHT ! WXF-LEFT ! R>
  DUP 5B 67 WITHIN IF 5B - WXF-COMPARE EXIT THEN
  DUP 8B 99 WITHIN IF 8B - 0 WXF-WIDE? ! WXF-OPERATE EXIT THEN
  DUP 99 0A7 WITHIN IF 99 - -1 WXF-WIDE? ! WXF-OPERATE EXIT THEN
  0 WXF-SAT? !
  DUP 0A8 0AC WITHIN IF 0A8 - WXF-INT-CAST EXIT THEN
  DUP 0AE 0B2 WITHIN IF 0AA - WXF-INT-CAST EXIT THEN
  DUP 0B2 0BC WITHIN IF 0B2 - WXF-FLOAT-CAST EXIT THEN
  DUP 0AC 0AE WITHIN OVER 0C2 0C5 WITHIN OR IF WXF-EXTEND EXIT THEN
  DUP 0FC00 0FC08 WITHIN IF 0FC00 - -1 WXF-SAT? ! WXF-INT-CAST EXIT THEN
  DUP 0A7 = SWAP 0BC 0C0 WITHIN OR IF EXIT THEN
  S" unsupported numeric opcode" JS-RANGEERROR ;

' WXF-PORTABLE 'WX-FP !
}TEXT
: WX-LOAD-PORTABLE ARCH @ 2 = 0= IF WX-PORTABLE DUP 4 + SWAP @ EVALUATE THEN ;
WX-LOAD-PORTABLE

\ Optional integer/memory burst. Rebind all three views on every resume,
\ including after a call that grows the instance's memory.
CREATE WX-CTX 18 ALLOT
: WX-CONTEXT! ( -- )
  WM-BASE @ WM-SIZE @ WX-CTX WA-V!
  WX-GL @ WX-G# @ WX-CTX 8 + WA-V!
  WM-G @ WM-G# @ WX-CTX 10 + WA-V! ;
: WX-START ( -- )
  0 WM-WORDS 3 RSHIFT WX-SIZE ! WX-CODE !
  1 WM-WORDS 2 RSHIFT DUP 1 > WX-CHECK 1- WX-CAP ! 10 + WX-VAL !
  2 WM-WORDS 2 RSHIFT WX-MAX ! WX-CTRL !
  3 WM-WORDS 2 RSHIFT WX-G# ! WX-GL !
  4 WM-WORDS WM-G# ! WM-G !
  5 WM-VIEW WM-SIZE ! WM-BASE !
  WX-CONTEXT! WX-RESUME ;
\ Each table entry belongs to this page. The page sees only a handle.
\ Compile straight-line bodies with the same colon compiler as ordinary
\ Forth. Only emit known words and LIT data. Never compile page text.
VARIABLE WX-WORDS VARIABLE WX-CALLS VARIABLE WX-LINKS VARIABLE WX-NATIVE#
CREATE WX-XTS 100 4 * ALLOT
: WX-CLEAN 0 WX-WORDS ! 0 WX-CALLS ! 0 WX-LINKS ! 0 WX-NATIVE# ! ;
' WX-CLEAN +LIB
: WX-BUILD ( -- id )
  ARCH @ 2 = WF-ASSERT WX-WORDS @ 100 U< WF-ASSERT
  WX-SIZE @ 2 21 WITHIN WF-ASSERT
  CODE-END @ CODE> @ - 10000 U< 0= WF-ASSERT
  DP @ >R LATEST @ >R STATE @ >R CODE> @ DP ! CODE-LATEST @ LATEST !
  NATIVE-ON CODE0 @ CODE-END @ IN-ROOM ['] WX-COLON CATCH OUT-ROOM
  DUP 0= IF HERE CODE> ! LATEST @ CODE-LATEST ! THEN
  R> STATE ! R> LATEST ! R> DP ! THROW
  WX-WORDS @ 4 * WX-XTS + ! 1 WX-WORDS +! WX-WORDS @ ;
: X-WASM-WORD ( -- v )
  WM-ENTER
  0 WM-WORDS 3 RSHIFT WX-SIZE ! WX-CODE !
  ['] WX-BUILD CATCH IF 0 THEN INT>V ; 1 M: wasmWord
: WX-RUN ( id -- )
  1- DUP WX-WORDS @ U< WX-CHECK 1 WX-CALLS +!
  4 * WX-XTS + @ EXECUTE 0 WX-FP# ! WX-SIZE @ WX-PC ! WX-SAVE ;

\ Linked calls use the argument slots as the child's first locals. Each
\ callee sees only its suffix of the value and control stacks.
\ The continuation belongs to this invocation. Keep only slot counts and
\ instruction indices in it so a JS callback can reenter or move the buffers.
VARIABLE WX-PARENTS VARIABLE WX-ROOT VARIABLE WX-ROOT# VARIABLE WX-FROOT VARIABLE WX-FROOT#
VARIABLE WX-DEPTH
: WX-PARENT ( -- p ) WX-DEPTH @ 5 LSHIFT WX-PARENTS @ + ;
: WX-LINK ( -- )
  WX-DEPTH @ 8 U< WX-CHECK
  WX-SP @ WX-LOC @ - WX-B @ U< 0= WX-CHECK
  WX-INS @ 10 + @ 2 U< WX-CHECK
  WX-PARENT >R
  WX-PC @ R@ ! WX-LOC @ R@ 4 + ! WX-FP# @ R@ 8 + !
  WX-CAP @ R@ 14 + !
  WX-MAX @ R@ 1C + !
  WX-SP @ WX-B @ - DUP WX-INS @ 10 + @ + R> 0C + !
  DUP NEGATE WX-CAP +! 4 LSHIFT WX-VAL +!
  WX-B @ WX-CAP @ WA-U> 0= WX-CHECK
  WX-C @ WX-CAP @ WX-B @ - WA-U> 0= WX-CHECK
  WX-INS @ 10 + @ WX-CAP @ WA-U> 0= WX-CHECK
  WX-B @ WX-C @ + DUP WX-SP ! WX-LOC !
  0 0 WX-VAL @ WX-B @ 4 LSHIFT + WX-C @ 1 LSHIFT VFILL
  WX-FP# @ WX-FRAME WX-CTRL ! WX-FP# @ NEGATE WX-MAX +!
  0 WX-FRAME DUP >R 0 0 R> 2 VFILL DUP WX-LOC @ SWAP ! 8 + WX-INS @ 10 + @ 10 LSHIFT SWAP !
  1 WX-FP# ! WX-A @ WX-PC ! 1 WX-DEPTH +! 1 WX-LINKS +! ;
: WX-OFFSET ( -- slots ) WX-ROOT# @ WX-CAP @ - ;
: WX-REBASE ( -- )
  WX-CAP @ WX-ROOT# @ WA-U> 0= WX-CHECK
  WX-MAX @ WX-FROOT# @ WA-U> 0= WX-CHECK
  WX-OFFSET 4 LSHIFT WX-ROOT @ + WX-VAL !
  WX-FROOT# @ WX-MAX @ - 4 LSHIFT WX-FROOT @ + WX-CTRL !
  WX-LOC @ WX-SP @ WA-U> 0= WX-CHECK WX-SP @ WX-CAP @ WA-U> 0= WX-CHECK
  WX-FP# @ WX-MAX @ WA-U> 0= WX-CHECK ;
: WX-CONTINUE ( -- )
  7 WM-WORDS 43 U< 0= WX-CHECK 0C + WX-PARENTS !
  WX-VAL @ WX-ROOT ! WX-CAP @ WX-ROOT# ! WX-CTRL @ WX-FROOT ! WX-MAX @ WX-FROOT# !
  WX-PARENTS @ 0C - DUP @ DUP 9 U< WX-CHECK DUP WX-DEPTH ! IF
    DUP 4 + @ WX-CAP ! 8 + @ WX-MAX !
    WX-OFFSET NEGATE DUP WX-SP +! WX-LOC +! WX-REBASE
  ELSE DROP THEN ;
: WX-SUSPEND ( -- )
  WX-DEPTH @ WX-PARENTS @ 0C - !
  WX-DEPTH @ IF
    WX-CAP @ WX-PARENTS @ 8 - ! WX-MAX @ WX-PARENTS @ 4 - !
    WX-OFFSET DUP WX-SP +! WX-LOC +! WX-ROOT @ WX-VAL !
  THEN WX-LOC @ WX-STATE 0C + ! WX-SAVE ;
: WX-UNLINK ( -- )
  -1 WX-DEPTH +! WX-PARENT >R
  R@ 0C + @ R@ 14 + @ WX-CAP @ - > IF WX-PEEK WX-VAL @ 10 WA-BYTES THEN
  R@ @ WX-PC ! R@ 4 + @ WX-LOC ! R@ 8 + @ WX-FP# ! R@ 0C + @ WX-SP !
  R@ 14 + @ WX-CAP ! R> 1C + @ WX-MAX ! WX-REBASE ;
\ A mixed body can call an i32 ARM64 word directly. An indirect call
\ reads the live table at dispatch. Leave all operands intact on a miss.
: WX-LOOKUP ( index arg -- cell )
  WM-WORDS WA-2PICK SWAP U< WX-CHECK SWAP 4 * + @ ;
: WX-TARGET ( op -- handle|0 )
  1 AND IF
    WX-PEEK @ 8 WX-LOOKUP DUP 9 WX-LOOKUP WX-A @ = WX-CHECK
    A WX-LOOKUP
  ELSE WX-B @ THEN ;
: WX-NATIVE ( op -- handled? )
  WX-C @ 0= WF-BUSY @ OR IF DROP 0 EXIT THEN
  DUP WX-TARGET DUP 0= IF 2DROP 0 EXIT THEN
  7FFFFFFF AND DUP WF-COUNT @ U< WX-CHECK 10 * WF-HANDLES + WF-ENTRY !
  WF-ENTRY @ C + @ WM-G# @ = WX-CHECK
  1 AND IF WX-POP DROP THEN
  0 WF-LOCALS WF-ENTRY @ 8 + @ 4 * WM-FILL
  WF-ENTRY @ 4 + @ FOR WX-TAKE R@ 1- 4 * WF-LOCALS + ! NEXT
  1 WX-NATIVE# +! WM-APPLY WX-C @ 2 = IF WX-PUT ELSE DROP THEN -1 ;
: WX-REQUEST ( op -- request|0 )
  DUP 10 14 WITHIN IF
    DUP WX-NATIVE IF 2 AND IF 0 WX-FP# ! THEN 0 THEN EXIT THEN
  DUP 40 = OVER 0FC08 0FC0A WITHIN OR IF EXIT THEN
  DUP 10000 = IF DROP WX-LINK ELSE WX-STEP THEN 0 ;
\ At most 63 raw operations followed by one normal Forth dispatch.
: WX-ACCELERATOR
  S" WX-BURST-MEM" FIND IF
    S" : WX-ADVANCE WX-CODE @ WX-SIZE @ WX-VAL @ WX-CAP @ WX-LOC @ WX-CTRL @ WX-MAX @ WX-FP# WX-SP WX-CTX WX-PC @ WX-BURST-MEM WX-PC ! ; 20 CONSTANT WX-QUOTA"
  ELSE S" WX-BURST" FIND IF
    S" : WX-ADVANCE WX-CODE @ WX-SIZE @ WX-VAL @ WX-CAP @ WX-LOC @ WX-CTRL @ WX-MAX @ WX-FP# WX-SP WX-PC @ WX-BURST WX-PC ! ; 20 CONSTANT WX-QUOTA"
  ELSE S" : WX-ADVANCE ; 400 CONSTANT WX-QUOTA" THEN THEN EVALUATE ;
WX-ACCELERATOR
: X-WASM-WIDE ( -- v )
  WM-ENTER
  WX-START 6 WF-INTEGER ?DUP IF WX-RUN 0 INT>V EXIT THEN WX-CONTINUE BEGIN WX-QUOTA FOR
    WX-ADVANCE WX-NEXT WX-REQUEST ?DUP IF WX-SUSPEND INT>V R> DROP EXIT THEN
    WX-FP# @ 0= IF
      WX-DEPTH @ IF WX-UNLINK ELSE WX-SAVE 0 INT>V R> DROP EXIT THEN
    THEN
  NEXT WATCH AGAIN ; B M: wasmWide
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
\ Event paths include the document, the window and standalone EventTargets.
: ON-NODE ( -- node | 0 ) 0 ARG C-NODE CLASS-AT HOST? IF DUP D-HANDLERS? IF EXIT THEN DROP THEN 0 ;
: X-ONATTR ON-NODE ?DUP IF 1 T-ARG D-ATTR@ ?TEXT ELSE NULL THEN ;   2 M: onAttr
: X-HANDLERS ON-NODE BOOL>V ;   1 M: hasHandlers
: X-ATTRAT 0 N-ARG 1 I-ARG D-ATTR# IF 2DROP TEXT>V ELSE NULL THEN ;   2 M: attrAt
\ Revisions used by live collections include detached and invisible edits.
\ The viewer needs a new frame only when change.fth dirtied the page.
: DOM-TOUCHED D-CHANGED? IF TOUCHED ELSE 1 DOM-ONLY# +! THEN ;
: X-SETATTR 2 T-ARG 0 N-ARG 1 T-ARG D-ATTR! DOM-TOUCHED BOOL>V ;   3 M: setAttr
: X-NOATTR 0 N-ARG 1 T-ARG D-ATTR- DOM-TOUCHED UNDEF ;   2 M: noAttr
\ (node, 1 invalid | 0 valid | -1 neither): store the private flag used by rules.fth.
: X-MARK  0 N-ARG 1 I-ARG DUP 0< IF DROP S" =i" D-ATTR- ELSE IF S" 1" ELSE S" 0" THEN ROT S" =i" ATTR-SET DROP THEN TOUCHED UNDEF ;   2 M: mark
: X-STY    0 N-ARG 1 T-ARG D-STYLE@ ?TEXT ;   2 M: sty
VARIABLE 'MOVE-PAINT  ' TOUCHED 'MOVE-PAINT !
: X-SETSTY
  2 T-ARG 0 N-ARG 1 T-ARG D-STYLE! MOVE-PAINT? @ IF 'MOVE-PAINT @ EXECUTE ELSE DOM-TOUCHED THEN BOOL>V ;   3 M: setSty
: MADE-NODE ( node -- v ) DUP 0= IF S" this page has too many nodes" JS-RANGEERROR THEN NODE>V ;
: X-MAKE   0 T-ARG 1 I-ARG D-NEW NODE>V ;   2 M: make
: X-TEXT   0 T-ARG D-TEXT MADE-NODE ;   1 M: text
: X-COMMENT 0 T-ARG D-COMMENT MADE-NODE ;   1 M: comment
: X-FRAGMENT S" template" 0 D-NEW DUP IF DUP C-FRAGMENT IS-A THEN MADE-NODE ;   0 M: fragment      \ so <tr> may be in it
: X-COPY   0 N-ARG 1 F-ARG D-COPY  DUP IF 0 N-ARG ITS-CLASS C-FRAGMENT = IF DUP C-FRAGMENT IS-A THEN THEN MADE-NODE ;   2 M: copy
: X-PUT    0 N-ARG 1 N-ARG 2 N0-ARG D-PUT DOM-TOUCHED BOOL>V ;   3 M: put
: X-OUT    0 N-ARG D-OUT DOM-TOUCHED UNDEF ;   1 M: out
: NEXT-IN  ( node root -- node' | 0 ) \ all that is in there, from top to bottom
  OVER D-FIRST ?DUP IF NIP NIP EXIT THEN
  BEGIN 2DUP = IF 2DROP 0 EXIT THEN  OVER D-NEXT ?DUP IF NIP NIP EXIT THEN  SWAP D-UP DUP 0= IF NIP EXIT THEN SWAP AGAIN ;
: NOBODY'S? ( root -- f ) \ has no script a node of this tree?
  DUP BEGIN DUP ITS-CLASS 0< 0= IF 2DROP 0 EXIT THEN  OVER NEXT-IN DUP 0= UNTIL 2DROP -1 ;
: X-EMPTY  0 N-ARG BEGIN DUP D-FIRST ?DUP WHILE DUP D-OUT DUP NOBODY'S? IF D-FREE ELSE DROP THEN REPEAT DROP TOUCHED UNDEF ;   1 M: empty
: X-DATA   0 N-ARG D-TEXT@ TEXT>V ;   1 M: data
: X-SETDATA 1 T-ARG 0 N-ARG D-TEXT! DOM-TOUCHED BOOL>V ;   2 M: setData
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
: X-VERSION EDITS# @ DOM-ONLY# @ + INT>V ;   0 M: version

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
: X-WARM-INPUT 0 ARG WARM-INPUT UNDEF ;   1 M: warmInput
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
: X-CHECK  'CHECK! IF 1 F-ARG 0 N-ARG 'CHECK! EXECUTE THEN DOM-TOUCHED UNDEF ;   2 M: check

\ --- text and bytes: a text with one character for each byte ---
: BYTES>TEXT ( s a -- u ) \ the bytes themselves
  >R FLAT DUP LEN FOR DUP R@ 1- CHAR@ R> R@ OVER >R + 1- C! NEXT LEN R> DROP ;
: X-UTF8   0 ARG V>S FLAT DUP LEN SWAP WIDE? IF DROP 0 ARG EXIT THEN  0 ARG V>S FLAT C + SWAP
  DUP 3 < 0= IF OVER @ FFFFFF AND BFBBEF = IF 3 - SWAP 3 + SWAP THEN THEN TEXT>V ;   1 M: utf8
: X-TOUTF8 0 T-ARG A>S S>V ;   1 M: toUtf8
: X-LATIN  0 ARG BYTES-OF IF A>S S>V ELSE $EMPTY @ S>V THEN ;   1 M: latin
CREATE B64-DEC 100 ALLOT
: B64-INIT
  B64-DEC 100 FOR FF OVER C! 1+ NEXT DROP
  FE B64-DEC 9 + C!  FE B64-DEC A + C!  FE B64-DEC C + C!  FE B64-DEC D + C!  FE B64-DEC 20 + C!
  FD B64-DEC 3D + C!
  1A FOR 1A R@ - DUP DUP B64-DEC 41 + + C!  DUP 1A + SWAP B64-DEC 61 + + C! NEXT
  A FOR A R@ - DUP 34 + SWAP B64-DEC 30 + + C! NEXT
  3E B64-DEC 2B + C!  3F B64-DEC 2F + C! ;
B64-INIT
VARIABLE B64-N   VARIABLE B64-EQ   VARIABLE B64-DST
NATIVE-ON
: B64-COUNT ( a u -- data -1 | 0 )
  0 B64-N !  0 B64-EQ !
  OVER + SWAP
  BEGIN 2DUP > WHILE
    DUP C@ B64-DEC + C@
    DUP FF = IF 2DROP DROP 0 EXIT THEN
    DUP FE = IF DROP ELSE
      FD = IF 1 B64-N +!  1 B64-EQ +!  B64-EQ @ 2 > IF 2DROP 0 EXIT THEN
      ELSE B64-EQ @ IF 2DROP 0 EXIT THEN  1 B64-N +! THEN
    THEN 1+
  REPEAT 2DROP
  B64-EQ @ IF B64-N @ 3 AND IF 0 EXIT THEN THEN
  B64-N @ B64-EQ @ - DUP 3 AND 1 = IF DROP 0 EXIT THEN -1 ;
: B64-WRITE ( src len dst -- )
  B64-DST !  OVER + B64-N !  >R 0 0
  BEGIN R@ B64-N @ U< WHILE
    R@ C@ B64-DEC + C@
    DUP FD U< IF
      ROT 6 LSHIFT OR  SWAP 6 +
      DUP 7 > IF 8 - 2DUP RSHIFT B64-DST @ C!  1 B64-DST +! THEN
    ELSE DROP THEN
    R> 1+ >R
  REPEAT R> DROP 2DROP ;
NATIVE-OFF
: X-ATOB ( -- v )
  0 ARG V>S FLAT DUP WIDE? IF DROP UNDEF EXIT THEN
  DUP C + SWAP LEN B64-COUNT 0= IF UNDEF EXIT THEN
  3 * 2 RSHIFT 0 NEW-TEXT >R
  0 ARG V>S FLAT DUP C + SWAP LEN R@ C + B64-WRITE
  R> S>V ;   1 M: atob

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
ROOT REQ-LARGE                     \ an isolated fetch filled its final string directly
: ANSWER-ARGS ( -- )
  7 PAGE[ REQ-CODE @ ARG,  NET-AT REQ-HEADS# @ TEXT>V >JS  REQ-END REQ-END# @ TEXT>V >JS
  REQ-LARGE @ ?DUP 0= IF REQ-TEXT @ REQ-TEXT# @ A>S THEN S>V >JS
  REQ-W @ ARG, REQ-H @ ARG, ;
: ANSWERED ( -- )
  0 REQ !  REQ-LARGE @ 0= IF ANSWER-ROOM THEN JSP@ >R  ['] ANSWER-ARGS CATCH 0 REQ-LARGE ! ?DUP IF
    R@ JSP!  DUP JS-THROWS <> IF R> DROP THROW THEN DROP
    UNDEF THROWN V!  7 PAGE[ 0 ARG,  3 FOR $EMPTY @ S>V >JS NEXT  0 ARG, 0 ARG,
  THEN R> DROP  7 ]PAGE DROP ;
DECIMAL
