\ js.fth: JavaScript for Forth, the words that others use. See JS.md
HEX
\ --- opening ---
VARIABLE RP-ROOM   C800 RP-ROOM !  \ of Forth's return stack a script may use so much
VARIABLE RUNS                      \ how many JS-RUN and JS-CALL are open
VARIABLE LIMIT                     \ ms for each from outside
: MARK-CODE ( -- ) \ names in the lists of the parser and code generator, see jsparse.fth
  LIST0 @ BEGIN DUP LIST> @ U< WHILE DUP @ DUP 1 AND IF DROP ELSE -10 AND ?MARK THEN 4 + REPEAT DROP
  ARGS-V MARK-V REST-V MARK-V
  PARSE-MARK @ IF ARENA @ ARENA> @ MARK-STACK LEX LEX 40 + MARK-STACK THEN ;
: NEW-SYMBOL ( a u -- s ) A>S 8 %SYMBOL ALLOC TUCK 4 + ! ;
: SET-SYMBOLS ( -- )
  S" Symbol.iterator" NEW-SYMBOL $ITERATOR !  S" Symbol.toPrimitive" NEW-SYMBOL $TOPRIMITIVE !
  S" Symbol.hasInstance" NEW-SYMBOL $HASINSTANCE !  S" Symbol.toStringTag" NEW-SYMBOL $TAG !
  S" Symbol.asyncIterator" NEW-SYMBOL $ASYNCITERATOR !  S" Symbol.match" NEW-SYMBOL $MATCH ! ;
VARIABLE JS-CODE-LIMIT  C00000 JS-CODE-LIMIT !
VARIABLE INSIDE?   0 INSIDE? !     \ 1: this runs in forth/inside.fth, where the CPU's own registers are not ours
VARIABLE JS-PAGES-AT   0 JS-PAGES-AT !
: AREAS   ( n -- ) \ of all the memory: for code and what belongs to it
  DUP 2 RSHIFT ARCH @ 1 = JS-PAGES-AT @ OR IF OVER 3 RSHIFT + THEN
  \ Only the dictionary below the box data area can execute inside a box. Leave the rest for heap pages.
  INSIDE? @ IF JS-CODE-LIMIT @ FREE-AT @ - MIN THEN
  DUP SPACE-FOR DUP CODE0 ! DUP CODE> ! + CODE-END !  \ x86 stitches into separate pages
  5 RSHIFT  DUP DUP 1 RSHIFT + DUP SPACE-FOR DUP IC0 ! DUP IC> ! + IC-END !
  DUP 2* DUP SPACE-FOR DUP INFO0 ! DUP INFO> ! + INFO-END !
  DUP 4 * DUP SPACE-FOR DUP ARENA ! DUP ARENA> ! + ARENA-END !
  1 RSHIFT DUP SPACE-FOR DUP CONST0 ! DUP CONST> ! OVER + CONST-END !  DUP SPACE-FOR DUP LIST0 ! DUP LIST> ! + LIST-END !
  4000 SPACE-FOR MEMO !  400 SPACE-FOR DUP NAME-CONSTS ! 400 ERASE  C00 SPACE-FOR DUP NAME-ICS ! C00 ERASE  0 CODE-LATEST ! ;
: BOXED   ( v -- o ) OBJECT-PROTO @ 1 1 ROOT-SHAPE 1 %BOXED MADE >R R@ 10 + V! R> ;
: SET-CORE ( -- ) \ what has to be there before anything else
  UNDEF THROWN V!  UNDEF NEWT V!  UNDEF ARGS-V V!  UNDEF REST-V V!  UNDEF TMPV V!  ['] MARK-CODE 'MARK-CODE !
  0 NEW-VALUES EMPTY !  400 TABLE ATOMS !  100 TABLE SHAPES !  SET-NAMES  OUT 0 A>S ATOM $EMPTY !  SET-SYMBOLS SET-KEYWORDS
  0 4 OBJECT-WITH OBJECT-PROTO !  NEW-OBJECT DUP GLOBAL ! MAKE-PROTO  0 4 OBJECT-WITH DUP LEXICALS ! MAKE-PROTO
  \ the prototype of all functions is one itself
  OBJECT-PROTO @ 4 4 ROOT-SHAPE FUNC-SHAPE !  ['] NOTHING-DONE 0 $EMPTY @ 0 NEW-NATIVE DUP FUNCTION-PROTO !  4 4 ROOT-SHAPE FUNC-SHAPE !
  NEW-OBJECT ARRAY-PROTO !  ARRAY-PROTO @ 1 0 ROOT-SHAPE $LENGTH @ %W ADD-NAME ARRAY-SHAPE !  0 NEW-ARRAY ARRAY-PROTO !
  ARRAY-PROTO @ 1 0 ROOT-SHAPE $LENGTH @ %W ADD-NAME ARRAY-SHAPE !
  $EMPTY @ S>V BOXED STRING-PROTO !  0 %INT BOXED NUMBER-PROTO !  0 %BOOL BOXED BOOLEAN-PROTO !  NEW-OBJECT SYMBOL-PROTO ! ;

: PRELUDES ( -- ) \ jspre.fth
  NEW-OBJECT THEM !  HELP-LIB HELPER TEXT-LIB HELPER  MORE-LIB HELPER
  PRELUDE OURS SET-ARRAY-INCLUDES SET-REST-APPLY  LIBS @ RUN-LIBS  SET-STRING-STARTS SET-LAZIES ;
\ Isolated pages may keep their object heap above the fixed DOM and network buffers.
VARIABLE JS-PAGES-END
: JS-OPEN ( a n -- )
  RESET-WARM  0 #HC !  INSIDE? @ 0= IF FP-ON THEN  JCTX CTX!  DUP >R OPEN-HEAP R> AREAS
  JS-PAGES-AT @ ?DUP IF FREE-AT ! JS-PAGES-END @ FREE-END ! THEN
  OPEN-PAGES  SET-TENS SET-SLOW  0 STOP-IT !  0 MS-LEFT !  0 RUNS !  0 STRESS !  RP@ RP-ROOM @ - JCTX C + !
  ['] RAISE 'JS-ERROR !  ['] FULL 'NO-MEMORY !  1 JCTX !  1 JCTX 8 + !  TICKS T-LAST !  0 PARSE-MARK ! SP@ SP-FROM ! RP@ RP-FROM ! SET-CORE SET-LIB PRELUDES ;

\ --- running ---
: END-RUN ( n sp fp -- f ) \ what CATCH said
  -1 RUNS +!  ROT DUP 0= IF 2DROP DROP -1 EXIT THEN
  SWAP FP!  DUP JS-THROWS = IF OVER ['] CLOSE-OPEN CATCH IF DROP THEN THEN  SWAP JSP!
  DUP JS-THROWS = IF DROP JTHROWN 0 EXIT THEN
  DUP TOO-LONG = IF DROP S" the script was stopped" A>S S>V >JS 0 EXIT THEN  THROW ;
: START-RUN ( -- ) RUNS @ 0= IF SP@ SP-FROM ! RP@ RP-FROM !  RP@ RP-ROOM @ - JCTX C + !  LIMIT @ MS-LEFT !  0 STOP-IT !  0 ARGC# !  UNDEF NEWT V!  TICKS T-LAST !  WANT-GC @ 1 = IF COLLECT THEN THEN  1 RUNS +! ;   \ memory ran out before: free it now
: JS-CALL ( n -- f ) \ function this arguments -> result
  START-RUN  DUP 2 + 8 * JSP@ SWAP - >R FP@ >R  ['] JCALL CATCH DUP IF NIP THEN  R> R> SWAP END-RUN ;
: RUN-STRING ( s -- f ) \ after START-RUN, with a JS string already in the heap
  JSP@ >R FP@ >R  ['] RUN-TEXT CATCH DUP IF NIP THEN  R> R> SWAP END-RUN ;
: JS-RUN  ( a u -- f ) \ the text of a script -> its result
  START-RUN UTF8>S RUN-STRING ;
: JS-JOBS ( -- ) \ what waits for the end of a script: promises, async functions. Call it after each JS-RUN and JS-CALL from outside
  RUN-JOBS @ ?DUP IF RUNS @ IF DROP ELSE O>V >JS JUNDEF 0 JS-CALL IF JDROP ELSE
    DROP-JOBS @ ?DUP IF O>V >JS JUNDEF 0 JS-CALL DROP JDROP THEN  JS> 'JS-THREW @ EXECUTE THEN THEN THEN ;   \ stopped: the jobs are dropped
: JS-STOP ( -- ) 1 STOP-IT !  1 JCTX ! ;
: JS-LIMIT ( ms -- ) LIMIT ! ;
: ERROR>S ( v -- s ) \ String(v), whatever that does
  OVER OVER OBJECT? 0= IF SAY-WHAT EXIT THEN  $STRING-FUNCTION @ O>V >JS JUNDEF >JS 1 JS-CALL IF JS> DROP ELSE JDROP S" error" A>S THEN ;
: WHERE>S ( v s -- s ) \ and where it was made, if that is known
  WHERE-FN @ 0= IF NIP NIP EXIT THEN  >R >R >R WHERE-FN @ O>V >JS JUNDEF R> R> >JS 1 JS-CALL JS> ROT                 ( v f )
  IF 2DUP %STR = NIP IF DROP R> S"  (" S+ SWAP CONCAT S" )" S+ EXIT THEN THEN 2DROP R> ;
: JS-ERROR ( v -- a u ) 2DUP ERROR>S WHERE>S S>TEXT ;      \ for the console
: JS-SAY  ( v -- ) ERROR>S SHOW ;
: JS-CLOSE ( -- ) \ nothing of it is needed any more
  0 RUNS !  0 #HC !  JCTX 40 ERASE  ROOTS @ BEGIN ?DUP WHILE 0 OVER ! 4 + @ REPEAT ;
: JS.     ( a u -- ) \ runs it and shows what came out
  JS-RUN 0= IF ." threw " THEN JS> JS-SAY CR ;
