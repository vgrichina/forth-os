\ js.fth: JavaScript for Forth, the words that others use. See JS.md
HEX
\ --- opening ---
VARIABLE RP-ROOM   C800 RP-ROOM !  \ of Forth's return stack a script may use so much
VARIABLE RUNS                      \ how many JS-RUN and JS-CALL are open
VARIABLE LIMIT                     \ ms for each from outside
: MARK-CODE ( -- ) \ names in the lists of the parser and code generator, see jsparse.fth
  LIST0 @ BEGIN DUP LIST> @ U< WHILE DUP @ DUP 1 AND IF DROP ELSE -10 AND ?MARK THEN 4 + REPEAT DROP
  ARGS-V MARK-V REST-V MARK-V ;
: NEW-SYMBOL ( a u -- s ) A>S 8 %SYMBOL ALLOC TUCK 4 + ! ;
: SET-SYMBOLS ( -- )
  S" Symbol.iterator" NEW-SYMBOL $ITERATOR !  S" Symbol.toPrimitive" NEW-SYMBOL $TOPRIMITIVE !
  S" Symbol.hasInstance" NEW-SYMBOL $HASINSTANCE !  S" Symbol.toStringTag" NEW-SYMBOL $TAG !
  S" Symbol.asyncIterator" NEW-SYMBOL $ASYNCITERATOR ! ;
: AREAS   ( n -- ) \ of all the memory: for code and what belongs to it
  DUP 3 RSHIFT DUP SPACE-FOR DUP CODE0 ! DUP CODE> ! + CODE-END !
  5 RSHIFT  DUP SPACE-FOR DUP IC0 ! DUP IC> ! OVER + IC-END !  DUP SPACE-FOR DUP INFO0 ! DUP INFO> ! OVER + INFO-END !
  DUP SPACE-FOR DUP ARENA ! DUP ARENA> ! OVER + ARENA-END !
  1 RSHIFT DUP SPACE-FOR DUP CONST0 ! DUP CONST> ! OVER + CONST-END !  DUP SPACE-FOR DUP LIST0 ! DUP LIST> ! + LIST-END !
  4000 SPACE-FOR MEMO !  0 CODE-LATEST ! ;
: SET-CORE ( -- ) \ what has to be there before anything else
  UNDEF THROWN V!  UNDEF NEWT V!  UNDEF ARGS-V V!  UNDEF REST-V V!  UNDEF TMPV V!  ['] MARK-CODE 'MARK-CODE !
  0 NEW-VALUES EMPTY !  400 TABLE ATOMS !  100 TABLE SHAPES !  SET-NAMES  OUT 0 A>S ATOM $EMPTY !  SET-SYMBOLS SET-KEYWORDS
  0 4 OBJECT-WITH OBJECT-PROTO !  NEW-OBJECT DUP GLOBAL ! MAKE-PROTO  0 4 OBJECT-WITH DUP LEXICALS ! MAKE-PROTO
  \ the prototype of all functions is one itself
  OBJECT-PROTO @ 4 4 ROOT-SHAPE FUNC-SHAPE !  ['] NOTHING-DONE 0 $EMPTY @ 0 NEW-NATIVE DUP FUNCTION-PROTO !  4 4 ROOT-SHAPE FUNC-SHAPE !
  NEW-OBJECT ARRAY-PROTO !  ARRAY-PROTO @ 1 0 ROOT-SHAPE $LENGTH @ %W ADD-NAME ARRAY-SHAPE !  0 NEW-ARRAY ARRAY-PROTO !
  ARRAY-PROTO @ 1 0 ROOT-SHAPE $LENGTH @ %W ADD-NAME ARRAY-SHAPE !
  NEW-OBJECT STRING-PROTO !  NEW-OBJECT NUMBER-PROTO !  NEW-OBJECT BOOLEAN-PROTO !  NEW-OBJECT SYMBOL-PROTO ! ;
: RUN-TEXT ( s -- ) NEW-SCRIPT 0 NEW-FUNC O>V >JS JUNDEF 0 JCALL ;
: PRELUDES ( -- ) \ jspre.fth
  NEW-OBJECT THEM !  HELP-LIB HELPER TEXT-LIB HELPER  MORE-LIB HELPER
  PRELUDE DUP @ SWAP 4 + SWAP A>S DUP PRE-TEXT ! RUN-TEXT JUNDEF THEM @ O>V >JS 1 JCALL JDROP ;
VARIABLE INSIDE?   0 INSIDE? !     \ 1: this runs in forth/inside.fth, where the CPU's own registers are not ours
: JS-OPEN ( a n -- )
  0 #HC !  INSIDE? @ 0= IF FP-ON THEN  JCTX CTX!  DUP >R OPEN-HEAP R> AREAS OPEN-PAGES  SET-TENS SET-SLOW  0 STOP-IT !  0 MS-LEFT !  0 RUNS !  0 STRESS !  RP@ RP-ROOM @ - JCTX C + !
  ['] RAISE 'JS-ERROR !  ['] FULL 'NO-MEMORY !  1 JCTX !  1 JCTX 8 + !  TICKS T-LAST !  SET-CORE SET-LIB PRELUDES ;

\ --- running ---
: END-RUN ( n sp fp -- f ) \ what CATCH said
  -1 RUNS +!  ROT DUP 0= IF 2DROP DROP -1 EXIT THEN
  SWAP FP!  DUP JS-THROWS = IF OVER ['] CLOSE-OPEN CATCH IF DROP THEN THEN  SWAP JSP!
  DUP JS-THROWS = IF DROP JTHROWN 0 EXIT THEN
  DUP TOO-LONG = IF DROP S" the script was stopped" A>S S>V >JS 0 EXIT THEN  THROW ;
: START-RUN ( -- ) RUNS @ 0= IF SP@ SP-FROM ! RP@ RP-FROM !  RP@ RP-ROOM @ - JCTX C + !  LIMIT @ MS-LEFT !  0 STOP-IT !  0 ARGC# !  UNDEF NEWT V!  TICKS T-LAST ! THEN  1 RUNS +! ;
: JS-CALL ( n -- f ) \ function this arguments -> result
  START-RUN  DUP 2 + 8 * JSP@ SWAP - >R FP@ >R  ['] JCALL CATCH DUP IF NIP THEN  R> R> SWAP END-RUN ;
: JS-RUN  ( a u -- f ) \ the text of a script -> its result
  START-RUN  JSP@ >R FP@ >R  UTF8>S ['] RUN-TEXT CATCH DUP IF NIP THEN  R> R> SWAP END-RUN ;
: JS-STOP ( -- ) 1 STOP-IT !  1 JCTX ! ;
: JS-LIMIT ( ms -- ) LIMIT ! ;
: ERROR>S ( v -- s ) \ String(v), whatever that does
  OVER OVER OBJECT? 0= IF SAY-WHAT EXIT THEN  $STRING-FUNCTION @ O>V >JS JUNDEF >JS 1 JS-CALL IF JS> DROP ELSE JDROP S" error" A>S THEN ;
: JS-ERROR ( v -- a u ) ERROR>S S>TEXT ;                   \ for the console
: JS-SAY  ( v -- ) ERROR>S SHOW ;
: JS-CLOSE ( -- ) \ nothing of it is needed any more
  0 RUNS !  0 #HC !  JCTX 40 ERASE  ROOTS @ BEGIN ?DUP WHILE 0 OVER ! 4 + @ REPEAT ;
: JS.     ( a u -- ) \ runs it and shows what came out
  JS-RUN 0= IF ." threw " THEN JS> JS-SAY CR ;
