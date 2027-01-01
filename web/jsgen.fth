\ jsgen.fth: the tree of a JavaScript function to cells of Forth, and ; makes machine code of them. See JS.md
HEX
' ; CONSTANT SEMIS
\ --- cells. A word is made at HERE. Jumps are offsets from its start until it is complete, as it may move ---
VARIABLE CODE0   VARIABLE CODE>   VARIABLE CODE-END        \ where all code goes
VARIABLE W0                        \ where the cells start
VARIABLE RELOCS                    \ list: offsets of the cells that are offsets
28000 CONSTANT CELLS#              \ bytes of cells in one word: the stitcher has room for 40000
: E,      ( cell -- ) HERE W0 @ - CELLS# > IF S" this function is too long" JS-RANGEERROR THEN
  HERE CODE-END @ U< 0= IF S" too much code" JS-RANGEERROR THEN , ;
: ~       ( "word" -- ) ' [COMPILE] LITERAL ['] E, , ; IMMEDIATE            \ puts the word into the code
: ~N      ( n -- ) ['] LIT E, E, ;
: AT-OFF  ( -- off ) HERE W0 @ - ;
: OFF,    ( off -- ) AT-OFF RELOCS @ LIST+ E, ;
: JUMP    ( off -- ) ['] BRANCH E, OFF, ;                  \ back
\ stitch.fth takes what is behind a BRANCH for a string, not code, if no jump before led there. So an earlier one has to
: AHEAD-> ( -- off ) ['] BRANCH E, AT-OFF 0 OFF, ;         \ forward; for LANDS
: UNLESS  ( -- off ) ['] 0BRANCH E, AT-OFF 0 OFF, ;        \ if the flag is 0
: LANDS   ( off -- ) AT-OFF SWAP W0 @ + ! ;
: BEGIN-CELLS ( -- )
  ALIGN HERE 10 + CODE-END @ U> IF S" too much code" JS-RANGEERROR THEN
  HERE LATEST @ , 0 , 0 C, ALIGN HERE OVER 4 + ! LATEST !  HERE W0 !  LIST RELOCS ! ;
VARIABLE 'TRANSLATE   0 'TRANSLATE !   \ jsarm.fth: makes the code itself
: END-CELLS ( -- xt )
  WARM-CHECK  AT-OFF 10 * 400 + CODE-END @ HERE - > IF S" too much code" JS-RANGEERROR THEN
  RELOCS @ @ BEGIN DUP WHILE W0 @ OVER @ W0 @ + +! NEXT-ONE REPEAT DROP
  'TRANSLATE @ ?DUP IF EXECUTE ELSE SEMIS EXECUTE THEN  LATEST @ 4 + @  DUP @ 5 = 0= IF S" this function is too long" JS-RANGEERROR THEN ;
\ --- functions that stop and go on (jscoro.fth): each of their words begins with a look at G-STATE ---
VARIABLE STATES                    \ list: 0 a place to go on, 4 where that is in this word, 8 the last of them there
VARIABLE STATE>                    \ the last one of the function
VARIABLE NESTING                   \ in how many try bodies we are
: CORO?   ( -- f ) FN-INFO IFLAGS %GEN %ASYNC OR AND ;
: HEAD,   ( -- off ) LIST STATES !  CORO? IF ~ G-STATE ~ @ ~ 0= UNLESS ELSE 0 THEN ;
: HERE-ARE ( first last -- ) C ROOM TUCK 8 + ! TUCK ! AT-OFF OVER 4 + ! STATES @ LIST+ ;
: HERE-IS ( state -- ) DUP HERE-ARE ;
: STATE?, ( entry -- ) \ is G-STATE one of these?
  ~ G-STATE ~ @ DUP @ OVER 8 + @ = IF @ ~N ~ = ELSE DUP @ ~N 8 + @ 1+ ~N ~ WITHIN THEN ;
: TABLE,  ( off -- ) \ behind the end of the word: from here to the right place. A try body is entered again before it jumps itself
  CORO? 0= IF DROP EXIT THEN  LANDS  NESTING @ 0= IF ~ DROP ~ JIN THEN
  STATES @ @ BEGIN DUP WHILE EACH DUP STATE?, UNLESS SWAP 4 + @ JUMP LANDS NEXT-ONE REPEAT DROP
  ~ JLOST NESTING @ IF 1 ~N THEN ;
: INNER   ( node xt -- xt' states ) \ a word in the middle of another one: xt makes its cells. Ours move behind it
  W0 @ >R AT-OFF >R RELOCS @ >R STATES @ >R  1 NESTING +!
  BEGIN-CELLS HEAD, >R EXECUTE ['] EXIT E, R> TABLE, END-CELLS  -1 NESTING +!
  STATES @ R> STATES !  R> R> R>  BEGIN-CELLS             ( xt' states relocs n from )
  OVER ALLOT W0 @ 2PICK BYTES DROP RELOCS ! ;

\ --- the frame: 0 the function, 1 this, arguments, the caller's frame, then our places: variables, loops, results ---
VARIABLE SLOT>   VARIABLE SLOT#    \ the next place, and how many there were at most
VARIABLE V-DEPTH   VARIABLE DEPTH#   \ values in between (not DEPTH: Forth has one)
VARIABLE CUR-ENV                   \ the place with the innermost environment, or -1: that of the function
VARIABLE CUR-DESC                  \ what is in it: see DESCRIBE
VARIABLE CTX                       \ what break, continue and return have to pass
VARIABLE RESULT                    \ the place for the value of return, while something is passed
VARIABLE CHAIN                     \ jumps to the end of a?.b
VARIABLE DIRECT-ARGS               \ the implicit arguments binding eligible for indexed reads
\ Strict parameters get separate locals so their original values stay in the argument slots.
: COPY-PARAMS? ( -- f ) DIRECT-ARGS @ 0<> FN-FLAGS %STRICT AND AND ;
: NEW-SLOT ( -- n ) SLOT> @ 1 SLOT> +!  SLOT> @ SLOT# @ MAX SLOT# ! ;
: DEEP    ( n -- ) V-DEPTH ! V-DEPTH @ DEPTH# @ MAX DEPTH# ! ;
: FN-PARAMS ( -- n ) FN-INFO @ ;

\ --- variables. An environment has those that functions inside use, its description their names:
\ how many * 2 + 1, the description of the one outside + 1, then name + 2 may be too early, + 4 const, + 8 own name ---
: GLOBAL-VAR? ( var -- f ) DUP 18 + @ 8 + @ 5 = SWAP 8 + @ V-SPECIAL = 0= AND ;
: MYENV   ( -- env ) FP@ @ 18 + @ ;                        \ the one our function was made in
: OURENV  ( slot -- env ) 8 * FP@ + @ ;                    \ one that it made itself
: OUTER   ( level -- env ) MYENV SWAP FOR 4 + @ NEXT ;
: JFREE@  ( offset level -- ) OUTER + V@ >JS ;             \ push a variable from outside
: JFREE!  ( offset level -- ) OUTER + JS> ROT V! ;         \ value ->
: JVAR@   ( offset slot -- ) OURENV + V@ >JS ;             \ the same for one that a function inside uses, too
: JVAR!   ( offset slot -- ) OURENV + JS> ROT V! ;
: ENV-CODE ( -- ) CUR-ENV @ 0< IF ~ MYENV ELSE CUR-ENV @ ~N ~ OURENV THEN ;
: FREE,   ( x -- ) LIST> @ DUP 4 + LIST-END @ U> IF S" too much code" JS-RANGEERROR THEN ! 4 LIST> +! ;
: VAR-MARKS ( var -- n )
  DUP 8 + @ DUP LEXICAL? 2 AND OVER V-CONST = 4 AND OR SWAP V-SELF = 8 AND OR
  SWAP 4 + @ $THIS @ = FN-FLAGS %DERIVED AND 0<> AND 2 AND OR ;
: DESCRIBE ( scope n -- ) \ and that is the innermost now
  LIST> @ >R  2* 1+ FREE,  CUR-DESC @ 1+ FREE,
  4 + @ BEGIN DUP WHILE DUP C + @ 1 AND IF DUP GLOBAL-VAR? 0= IF DUP 4 + @ OVER VAR-MARKS OR FREE, THEN THEN @ REPEAT DROP
  R> CUR-DESC ! ;
: PLACED  ( n var -- ) 4 OVER C + FLAG! 10 + ! ;
: PLACE-VARS ( scope -- ) \ each variable gets its place, and the environment is made
  0 OVER 4 + @ BEGIN DUP WHILE                            ( scope n var )
    DUP GLOBAL-VAR? 0= IF DUP CELL-VAR? IF ELSE DUP C + @ DUP 1 AND IF DROP 2DUP PLACED SWAP 1+ SWAP ELSE
      4 AND 0= IF NEW-SLOT OVER PLACED THEN THEN THEN THEN @ REPEAT DROP                         ( scope n )
  DUP IF
    2DUP DESCRIBE  ENV-CODE DUP ~N ~ JNEWENV  NEW-SLOT DUP CUR-ENV ! DUP ~N ~ LOCAL!  2PICK 14 + !
  THEN 2DROP ;
: ENV-VAR ( n -- ) 8 * 8 + ~N ;                            \ where it is in its environment
: VAR-ADDR ( var -- ) DUP 10 + @ ENV-VAR  18 + @ 14 + @ ~N ;                                    \ of one that is captured
: JCELL@  ( a -- ) V@ >JS ;           \ a cell of a module changes: not JCONST, which jsarm.fth reads once when it compiles
: CELL-VAR? ( var -- f ) C + @ 20 AND ;                      \ a cell of a module, see jsmods.fth: its address is at 10
: CAPTURED? ( var -- f ) C + @ 21 AND ;
: VIRTUAL-REST? ( var -- f ) C + @ 80 AND ;
: VAR@,   ( var -- )
  DUP CELL-VAR? IF 10 + @ ~N ~ JCELL@ EXIT THEN
  DUP CAPTURED? IF VAR-ADDR ~ JVAR@ EXIT THEN
  DUP 10 + @ ~N VIRTUAL-REST? IF ~ JREST-LOCAL@ ELSE ~ LOCAL@ THEN ;
: VAR!,   ( var -- ) DUP CELL-VAR? IF ~ JS> 10 + @ ~N ~ V! EXIT THEN  DUP CAPTURED? IF VAR-ADDR ~ JVAR! ELSE 10 + @ ~N ~ LOCAL! THEN ;   \ value ->
: EARLY-HOLES ( scope -- ) \ those that may be used too early start with a hole
  4 + @ BEGIN DUP WHILE
    DUP C + @ DUP 3 AND 0<> SWAP 20 AND 0= AND OVER 8 + @ LEXICAL? AND OVER GLOBAL-VAR? 0= AND IF ~ JHOLE DUP VAR!, THEN @ REPEAT DROP ;
\ one from outside our function
VARIABLE FV-NAME
: IN-DESC ( desc -- i marks -1 | 0 )
  DUP @ 1 RSHIFT 0 BEGIN 2DUP > WHILE                     ( desc n i )
    2PICK OVER 4 * + 8 + @ DUP -10 AND FV-NAME @ = IF F AND >R NIP NIP R> -1 EXIT THEN DROP 1+ REPEAT 2DROP DROP 0 ;
: FREE-VAR ( name -- level i marks -1 | 0 )
  FV-NAME !  0 FN-INFO 1C + @ BEGIN DUP WHILE             ( level desc )
    DUP IN-DESC IF 2SWAP DROP ROT ROT -1 EXIT THEN  4 + @ 1- SWAP 1+ SWAP REPEAT 2DROP
  FV-NAME @ MODULE-CELL IF -1 ROT ROT -1 ELSE 0 THEN ;    \ level -1: i is the address of a cell
: FREE@,  ( level i -- ) OVER 0< IF NIP ~N ~ JCELL@ ELSE ENV-VAR ~N ~ JFREE@ THEN ;   \ level -1: i is the address of a cell
: FREE!,  ( level i -- ) OVER 0< IF NIP ~ JS> ~N ~ V! ELSE ENV-VAR ~N ~ JFREE! THEN ;  \ value -> ; a cell is no part of the heap
: KEY,    ( name -- ) KEEP-NAME ~N ;                          \ it stays as a constant
: NEW-IC, ( name -- ) S>KEY 0 NEW-IC ~N ;
: GET-IC, ( name -- ) S>KEY 400 NEW-IC ~N ;
: SET-IC, ( name -- ) S>KEY 800 NEW-IC ~N ;
VARIABLE UNCHECKED   0 UNCHECKED !   \ super() writes this for the first time
: HOLE,   ( name xt -- ) UNCHECKED @ IF 2DROP ELSE SWAP KEY, E, THEN ;
: ID@,    ( node -- )
  DUP .C ?DUP IF                                          ( node var )
    DUP GLOBAL-VAR? IF DROP .A NEW-IC, ~ JGLOBAL@ EXIT THEN
    VAR@,  DUP .D IF .A ['] JHOLE? HOLE, ELSE DROP THEN EXIT THEN
  .A DUP $UNDEFINED @ = IF DROP ~ JUNDEF EXIT THEN
  FREE-VAR IF >R FREE@,  R> 2 AND IF FV-NAME @ FN-INFO NEED-FLAGS 2 AND 0= IF FV-NAME @ ['] JHOLE? HOLE, THEN THEN EXIT THEN
  FV-NAME @ NEW-IC, ~ JGLOBAL@ ;
: SELF-SET, ( -- ) IN-STRICT? IF ~ JCONST-ERROR ELSE ~ JDROP THEN ;         \ f = 1 inside of function f
: ID!,    ( node -- ) \ value ->
  DUP .C ?DUP IF
    DUP GLOBAL-VAR? IF                                    ( node var )
      OVER .E 0<> SWAP 8 + @ V-VAR = 0= AND SWAP .A NEW-IC,  IF ~ JLET! ELSE ~ JGLOBAL! ~ JDROP THEN EXIT THEN
    OVER .E IF VAR!, DROP EXIT THEN
    DUP 8 + @ V-CONST = IF 2DROP ~ JCONST-ERROR EXIT THEN  DUP 8 + @ V-SELF = IF 2DROP SELF-SET, EXIT THEN
    OVER .D UNCHECKED @ 0= AND IF DUP VAR@, OVER .A ['] JHOLE!? HOLE, THEN  VAR!, DROP EXIT THEN
  .A FREE-VAR IF                                          ( level i marks )
    DUP 4 AND IF DROP 2DROP ~ JCONST-ERROR EXIT THEN  DUP 8 AND IF DROP 2DROP SELF-SET, EXIT THEN
    2 AND UNCHECKED @ 0= AND IF FV-NAME @ FN-INFO NEED-FLAGS 2 AND 0= IF 2DUP FREE@, FV-NAME @ ['] JHOLE!? HOLE, THEN THEN
    FREE!, EXIT THEN
  FV-NAME @ NEW-IC, ~ JGLOBAL! ~ JDROP ;

\ --- expressions: each leaves one value on the JS stack ---
CREATE GENS 48 4 * ALLOT           \ ( node -- ) for each kind of node
: GEN     ( what -- ) LATEST @ 4 + @ SWAP 4 * GENS + ! ;   \ the last word is for this
: RAW-EXPR ( node -- ) DUP @ 4 * GENS + @ EXECUTE ;
: EXPR    ( node -- ) DEEPER V-DEPTH @ >R RAW-EXPR R> 1+ DEEP HIGHER ;
: DROPPED ( -- ) -1 V-DEPTH +! ;                             \ a value less
VARIABLE 'EFFECT   : EFFECT ( node -- ) 'EFFECT @ EXECUTE ;                 \ nobody needs its value
VARIABLE 'COND     : COND   ( node -- ) 'COND @ EXECUTE DROPPED ;           \ a flag on Forth's stack instead
: CONST,V ( v -- ) \ push it
  DUP %INT = IF DROP ~N ~ JINT EXIT THEN  DUP %UNDEF = IF 2DROP ~ JUNDEF EXIT THEN  NEW-CONST ~N ~ JCONST ;
: G-NUM   4 + V@ CONST,V ;   N-NUM GEN   : G-CONST G-NUM ; N-CONST GEN
: G-STR   .A S>V CONST,V ;   N-STR GEN   : G-BIG 4 + V@ CONST,V ~ JBIG ;   N-BIG GEN
: G-ID    ID@, ;   N-ID GEN
: ITEMS   ( list -- ) BEGIN DUP WHILE EACH ?DUP IF EXPR ELSE ~ JHOLE V-DEPTH @ 1+ DEEP THEN NEXT-ONE REPEAT DROP ;
: SPREADS? ( list -- f ) BEGIN DUP WHILE EACH ?DUP IF @ N-SPREAD = IF DROP -1 EXIT THEN THEN NEXT-ONE REPEAT ;
: LENGTH-OF ( list -- n ) 0 SWAP BEGIN DUP WHILE SWAP 1+ SWAP NEXT-ONE REPEAT DROP ;
VARIABLE 'APPENDS   VARIABLE 'PROPS
: ARRAY,  ( list -- ) \ the first ones together, the others one by one
  0 SWAP BEGIN DUP IF OVER 20 < ELSE 0 THEN DUP IF DROP EACH ?DUP IF @ N-SPREAD = 0= ELSE -1 THEN THEN WHILE            ( n list )
    EACH ?DUP IF EXPR ELSE ~ JHOLE V-DEPTH @ 1+ DEEP THEN  SWAP 1+ SWAP NEXT-ONE REPEAT
  SWAP DUP ~N ~ JARRAY  NEGATE 1+ V-DEPTH +!  'APPENDS @ EXECUTE ;
: REST?   ( list list xt -- list 0 | -1 ) \ a word long already: the rest of a literal goes to a word of its own. A script may have one of 100 KB
  AT-OFF 10000 U> CORO? 0= AND IF INNER DROP E, DROP -1 ELSE 2DROP 0 THEN ;
: APPENDS ( list -- ) \ array -> array
  BEGIN DUP WHILE  DUP 'APPENDS @ REST? IF EXIT THEN  EACH ?DUP 0= IF ~ JHOLE ~ JAPPEND ELSE
    DUP @ N-SPREAD = IF .A EXPR ~ JSPREAD ELSE EXPR ~ JAPPEND THEN DROPPED THEN NEXT-ONE REPEAT DROP ;   ' APPENDS 'APPENDS !
\ Candidates have their enclosing environment assigned and already passed
\ syntax checking. Keep only bounded-size bodies and no heap pointers.
80 CONSTANT WARM-TOTAL
2000 CONSTANT %WARM-SEEN
4000 CONSTANT %WARM-INPUT
CREATE WARM-PENDING WARM-TOTAL 4 * ALLOT
CREATE WARM-HANDLERS 40 4 * ALLOT
VARIABLE WARM-INPUTS
VARIABLE WARM-COUNT
VARIABLE WARM-LAST
VARIABLE WARM-BYTES
VARIABLE WARM-TURN-AT
VARIABLE WARM-ENABLED
VARIABLE WARM-FAILED
: WARM-BODY-SIZE ( info -- n ) DUP 14 + @ SWAP 10 + @ - ;
: WARM-LAZY? ( info -- f )
  DUP 18 + @ 'FIRST @ = SWAP IFLAGS %GEN %ASYNC OR %NATIVE OR AND 0= AND ;
\ EventTarget can point out a small, hot function that the size heuristic
\ would miss. As with the general queue, keep its stable code info only.
: WARM-INPUT ( v -- )
  2DUP FUNC? 0= IF 2DROP EXIT THEN DROP DUP PROXY? IF DROP EXIT THEN
  INFO DUP WARM-LAZY? 0= IF DROP EXIT THEN
  DUP IFLAGS %WARM-INPUT AND WARM-INPUTS @ 40 U< 0= OR IF DROP EXIT THEN
  DUP WARM-BODY-SIZE 60 10001 WITHIN 0= IF DROP EXIT THEN
  DUP C + %WARM-INPUT SWAP FLAG!
  WARM-INPUTS @ 4 * WARM-HANDLERS + ! 1 WARM-INPUTS +! ;
: WARM-SLOT ( -- a|0 )
  WARM-COUNT @ DUP WARM-TOTAL U< IF 1 WARM-COUNT +! 4 * WARM-PENDING + EXIT THEN DROP
  WARM-TOTAL FOR R@ 1- 4 * WARM-PENDING + DUP @ ?DUP IF
    18 + @ 'FIRST @ <> IF R> DROP EXIT THEN DROP
  ELSE R> DROP EXIT THEN NEXT 0 ;
: WARM-QUEUE ( info -- )
  WARM-TIMER @ IF DROP EXIT THEN
  DUP WARM-BODY-SIZE 800 10001 WITHIN 0= IF DROP EXIT THEN
  DUP WARM-LAZY? 0= OVER IFLAGS %WARM-SEEN AND OR IF DROP EXIT THEN
  WARM-SLOT ?DUP IF
    OVER C + %WARM-SEEN SWAP FLAG! !
  ELSE DROP THEN ;
: RESET-WARM ( -- )
  0 WARM-COUNT ! 0 WARM-INPUTS ! 0 WARM-BYTES ! 0 WARM-TIMER ! 0 WARM-FAILED !
  -1 WARM-ENABLED ! TICKS DUP WARM-TURN-AT ! WARM-LAST ! ;
: FUNC,   ( info -- ) \ the function made from it here
  CUR-DESC @ OVER 1C + !  DUP WARM-QUEUE  ~N ENV-CODE ~ JFUNC ;
: G-FUNC  .A FUNC, ;   N-FUNC GEN
: PLAIN-KEY? ( node -- f ) \ a name, and no index
  DUP @ N-STR = IF .A S>KEY INDEX? 0= ELSE DROP 0 THEN ;
\ A literal of 16 constants or more is data: made once as a blueprint, each time copied (CLONE). Code would be 20 times longer
: LEAVES  ( node -- n ) \ how many constants; -1: something else is in it
  DUP @ DUP N-NUM = OVER N-STR = OR SWAP N-CONST = OR IF DROP 1 EXIT THEN
  DUP @ N-NOT = IF .A @ N-NUM = IF 1 ELSE -1 THEN EXIT THEN
  DUP @ N-ARR = IF .A 0 SWAP BEGIN DUP WHILE EACH          ( n list item|0 )
      DUP IF DUP @ N-SPREAD = IF DROP 0 THEN THEN  ?DUP 0= IF 2DROP -1 EXIT THEN
      RECURSE DUP 0< IF NIP NIP EXIT THEN  ROT + SWAP NEXT-ONE REPEAT DROP EXIT THEN
  DUP @ N-OBJ = IF .A 0 SWAP BEGIN DUP WHILE EACH          ( n list prop )
      DUP .C 22F AND IF DROP 2DROP -1 EXIT THEN  DUP .A PLAIN-KEY? 0= IF DROP 2DROP -1 EXIT THEN
      DUP .A .A $PROTO @ SAME-TEXT? IF DROP 2DROP -1 EXIT THEN
      .B RECURSE DUP 0< IF NIP NIP EXIT THEN  ROT + SWAP NEXT-ONE REPEAT DROP EXIT THEN
  DROP -1 ;
: BUILD   ( node -- v )
  DUP @ N-NUM = OVER @ N-CONST = OR IF 4 + V@ EXIT THEN  DUP @ N-STR = IF .A S>V EXIT THEN
  DUP @ N-NOT = IF .A 4 + V@ TRUTH 0= 0= 1+ %BOOL EXIT THEN
  DUP @ N-ARR = IF .A 0 NEW-ARRAY >R BEGIN DUP WHILE EACH RECURSE R@ APPEND NEXT-ONE REPEAT DROP R> O>V EXIT THEN
  .A NEW-OBJECT >R BEGIN DUP WHILE EACH DUP .B RECURSE ROT .A .A S>KEY %WEC R@ DEFINE NEXT-ONE REPEAT DROP R> O>V ;
: DATA?   ( node -- node f ) DUP LEAVES 10 < 0= ;
: G-ARR   DATA? IF BUILD CONST,V ~ JCLONE ELSE .A ARRAY, THEN ;   N-ARR GEN
: METHOD, ( node -- ) EXPR ~ JHOME ;                       \ object -> object function
: NAMED,  ( prop -- prop ) \ object key function -> the same. If the key was not known when this was read, the function gets its name now
  DUP .B ?DUP IF UNNAMED? IF DUP .C ACC? ~N ~ JNAMED THEN THEN ;
: PROPS   ( list -- ) \ object -> object
  BEGIN DUP WHILE  DUP 'PROPS @ REST? IF EXIT THEN  EACH      ( list prop )
    DUP .C %SPREAD AND IF .B EXPR ~ JCOPYPROPS DROPPED ELSE
    DUP .C %DEFAULTED AND IF S" Invalid shorthand property initializer" SYNTAX THEN
    DUP .C %METH AND IF
      DUP .B METHOD,  DUP .A EXPR ~ JSWAP  NAMED, .C ACC? ?DUP IF %E %C OR ~N ~N ~ JDEFACC ELSE %WEC ~N ~ JDEF THEN DROPPED DROPPED ELSE
    DUP .A @ N-STR = IF DUP .A .A $PROTO @ SAME-TEXT? ELSE 0 THEN IF .B EXPR ~ JPROTO DROPPED ELSE
    DUP .A PLAIN-KEY? IF ~ JDUP V-DEPTH @ 1+ DEEP DUP .B EXPR .A .A S>KEY OWN-IC 1 OVER 18 + ! ~N ~ JSET ~ JDROP DROPPED DROPPED ELSE
      DUP .A EXPR DUP .C %COMPUTED AND IF ~ JKEY THEN DUP .B EXPR NAMED, DROP %WEC ~N ~ JDEF DROPPED DROPPED
    THEN THEN THEN THEN NEXT-ONE REPEAT DROP ;   ' PROPS 'PROPS !
: G-OBJ   DATA? IF BUILD CONST,V ~ JCLONE EXIT THEN  .A DUP LENGTH-OF ~N ~ JOBJECT  V-DEPTH @ 1+ DEEP  PROPS ;   N-OBJ GEN
: G-TPL   ( node -- ) \ texts and values, one after the other
  DUP .A SWAP .B  0 >R BEGIN                              ( texts exprs )
    SWAP EACH S>V CONST,V V-DEPTH @ 1+ DEEP  NEXT-ONE NEXT-ONE SWAP  R> 1+ >R  DUP WHILE EACH EXPR NEXT-ONE R> 1+ >R REPEAT 2DROP
  R> DUP 1 = IF DROP ELSE ~N ~ JCONCAT THEN ;   N-TPL GEN
: G-SPREAD S" ... is not expected here" SYNTAX ;   N-SPREAD GEN
: G-REGEX DUP .A S>V CONST,V .B S>V CONST,V ~ JREGEXP ;   N-REGEX GEN
: ?END    ( node -- ) \ a?.b: is the value before it undefined or null? Then that is the end of the chain
  .E IF ~ JNULLISH? UNLESS  ~ JDROP ~ JUNDEF AHEAD-> CHAIN @ LIST+  LANDS THEN ;
: ?END2   ( node -- ) \ the same for a?.(): function this
  .E IF ~ JOVER ~ JNULLISH? ~ JDROP UNLESS  ~ J2DROP ~ JUNDEF AHEAD-> CHAIN @ LIST+  LANDS THEN ;
: LAND-ALL ( list -- ) @ BEGIN DUP WHILE EACH LANDS NEXT-ONE REPEAT DROP ;
: G-CHAIN CHAIN @ >R LIST CHAIN !  .A EXPR  CHAIN @ LAND-ALL R> CHAIN ! ;   N-CHAIN GEN
: G-GET   DUP .A EXPR DUP ?END .B GET-IC, ~ JGET ;   N-GET GEN
: DIRECT-ARG ( receiver -- index+1 | 0 )
  DIRECT-ARGS @ ?DUP IF
    OVER @ N-ID = IF OVER .C = IF .E EXIT THEN ELSE DROP THEN
  THEN DROP 0 ;
: G-AT
  DUP .A DIRECT-ARG ?DUP IF 1- SWAP .A .C 10 + @ 2 LSHIFT OR ~N ~ JARG-AT EXIT THEN
  DUP .A EXPR DUP ?END  DUP .B PLAIN-KEY? IF .B .A GET-IC, ~ JGET ELSE .B EXPR ~ JAT THEN ;   N-AT GEN
: G-SUPERAT DUP .B EXPR DUP .C EXPR .A EXPR ~ JSUPERGET ;   N-SUPERAT GEN
: CALLEE  ( node -- ) \ function this
  DUP @ N-GET = IF DUP .A EXPR DUP ?END .B GET-IC, ~ JGETM ELSE  DUP @ N-AT = IF DUP .A EXPR DUP ?END .B EXPR ~ JATM ELSE
  DUP @ N-SUPERAT = IF DUP EXPR .B EXPR ELSE EXPR ~ JUNDEF THEN THEN THEN ;
: ARGS,   ( list -- n -1 | 0 ) \ how many, or an array if there is ... among them
  DUP SPREADS? IF ARRAY, 0 ELSE DUP ITEMS LENGTH-OF -1 THEN ;
: SOLE-SPREAD ( list -- spread | 0 )
  DUP IF DUP NEXT-ONE 0= IF EACH NIP DUP IF DUP @ N-SPREAD = IF EXIT THEN THEN THEN THEN DROP 0 ;
NAME: $CALL $call
: G-CALL-NORMAL  \ in jspre.fth $call(f, this, ..) is just that
  SCRIPT @ @ @ 2000000 AND IF DUP .A @ N-ID = IF DUP .A .A $CALL @ = IF .B DUP ITEMS LENGTH-OF 2 - ~N ~ JCALL EXIT THEN THEN THEN
  V-DEPTH @ >R  DUP .A CALLEE R@ 2 + DEEP  DUP ?END2  .B DUP SOLE-SPREAD ?DUP IF NIP .A EXPR ~ JSPREAD-CALL ELSE ARGS, IF ~N ~ JCALL ELSE ~ JAPPLY THEN THEN R> DROP ;
\ Calls on private string literal arrays can use the builtin directly.
\ Decide before evaluating the argument, in case property lookup would
\ call a getter or the argument changes Array.prototype.includes.
: STRING-ARRAY? ( node -- flag )
  DUP @ N-ARR <> IF DROP 0 EXIT THEN
  .A BEGIN DUP WHILE EACH ?DUP 0= IF DROP 0 EXIT THEN
    @ N-STR <> IF DROP 0 EXIT THEN NEXT-ONE REPEAT DROP -1 ;
: INCLUDES-LITERAL ( call -- array|0 )
  DUP .E IF DROP 0 EXIT THEN
  DUP .B DUP LENGTH-OF 1 <> IF 2DROP 0 EXIT THEN
  @ @ N-ID <> IF DROP 0 EXIT THEN
  .A DUP @ N-GET <> OVER .E OR IF DROP 0 EXIT THEN
  DUP .B $INCLUDES @ SAME-TEXT? 0= IF DROP 0 EXIT THEN
  .A DUP STRING-ARRAY? 0= IF DROP 0 THEN ;
: G-INCLUDES ( call array -- )
  V-DEPTH @ >R ~ STANDARD-INCLUDES? UNLESS >R
  BUILD CONST,V V-DEPTH @ 1+ DEEP
  DUP .B @ EXPR ~ JSTRING-LIST-INCLUDES DROPPED
  AHEAD-> R> LANDS R@ DEEP >R G-CALL-NORMAL R> LANDS R> DROP ;
\ Keep the ordinary property lookup and evaluate thisArg before inspecting
\ the rest binding. The runtime can forward only an unescaped virtual rest.
: APPLY-PAIR? ( call -- f )
  DUP .E IF DROP 0 EXIT THEN
  DUP .A DUP @ N-GET <> OVER .E OR IF 2DROP 0 EXIT THEN
  .B $APPLY @ SAME-TEXT? 0= IF DROP 0 EXIT THEN
  .B DUP LENGTH-OF 2 <> IF DROP 0 EXIT THEN SPREADS? 0= ;
: REST-APPLY-SLOT ( list -- slot|-1 )
  NEXT-ONE @ DUP @ N-ID <> IF DROP -1 EXIT THEN
  .C DUP 0= IF DROP -1 EXIT THEN
  DUP VIRTUAL-REST? 0= IF DROP -1 EXIT THEN 10 + @ ;
: G-APPLY ( call -- )
  V-DEPTH @ >R DUP .A CALLEE R@ 2 + DEEP
  .B DUP REST-APPLY-SLOT DUP 0< IF DROP ITEMS ~ JPAIR-APPLY
  ELSE >R @ EXPR V-DEPTH @ 1+ DEEP R> ~N ~ JREST-APPLY THEN R> DROP ;
: STARTS-LITERAL ( call -- lit|0 )
  DUP .E IF DROP 0 EXIT THEN
  DUP .B DUP LENGTH-OF 1 <> IF 2DROP 0 EXIT THEN
  @ DUP @ N-STR <> IF 2DROP 0 EXIT THEN
  SWAP .A DUP @ N-GET <> OVER .E OR IF 2DROP 0 EXIT THEN
  .B $STARTSWITH @ SAME-TEXT? 0= IF DROP 0 THEN ;
: G-STARTS ( call lit -- )
  V-DEPTH @ >R
  SWAP .A .A EXPR  .A S>V CONST,V  R@ 2 + DEEP  ~ JSTRING-STARTS-LITERAL DROPPED
  R> V-DEPTH ! ;
: G-CALL ( call -- )
  DUP APPLY-PAIR? IF G-APPLY EXIT THEN
  DUP INCLUDES-LITERAL ?DUP IF G-INCLUDES EXIT THEN
  DUP STARTS-LITERAL ?DUP IF G-STARTS ELSE G-CALL-NORMAL THEN ; N-CALL GEN
: G-NEW   V-DEPTH @ >R  DUP .A EXPR ~ JUNDEF R@ 2 + DEEP  .B DUP SOLE-SPREAD ?DUP IF NIP .A EXPR ~ JSPREAD-NEW ELSE ARGS, IF ~N ~ JNEW ELSE ~ JNEWA THEN THEN R> DROP ;   N-NEW GEN
: G-SUPERCALL \ a arguments b this c the constructor and new.target
  DUP .C .A EXPR ~ JPARENT ~ JUNDEF V-DEPTH @ 1+ DEEP
  DUP .A ARGS, IF OVER .C .B EXPR ~N ~ JSUPER ELSE DUP .C .B EXPR ~ JSUPERA THEN
  1 UNCHECKED !  DUP .B ID@, ~ JBIND  ~ JDUP DUP .B ID!,  0 UNCHECKED !  .C .A EXPR ~ JFIELDS ;   N-SUPERCALL GEN
VARIABLE TP-A   VARIABLE TP-R   NAME: $RAW raw
: TEMPLATE-OF ( texts -- v ) \ the array for a tagged template: one for this place
  0 NEW-ARRAY TP-A !  0 NEW-ARRAY TP-R !
  BEGIN DUP WHILE EACH S>V TP-A @ APPEND NEXT-ONE EACH S>V TP-R @ APPEND NEXT-ONE REPEAT DROP
  TP-R @ O>V TP-A @ $RAW @ 0 PUT  TP-A @ O>V ;
: G-TAGGED V-DEPTH @ >R  DUP .A CALLEE R> 2 + DEEP  .B DUP .A TEMPLATE-OF CONST,V V-DEPTH @ 1+ DEEP
  .B DUP ITEMS LENGTH-OF 1+ ~N ~ JCALL ;   N-TAGGED GEN

\ --- operators ---
CREATE BIN-WORDS ' J+ , ' J- , ' J* , ' J/ , ' J% , ' J& , ' J| , ' J^ , ' J<< , ' J>> , ' J>>> , ' JPOW ,
: BIN,    ( which -- ) 4 * BIN-WORDS + @ E, ;
CREATE CMP-WORDS ' J< , ' J> , ' J<= , ' J>= , ' J=== , ' J== , ' J=== , ' J== , ' INSTANCE? , ' HAS? ,
: UNKNOWN? ( node -- f ) \ a name that may not exist?
  DUP @ N-ID = 0= IF DROP 0 EXIT THEN  DUP .C ?DUP IF NIP GLOBAL-VAR? EXIT THEN  .A FREE-VAR IF 2DROP DROP 0 ELSE -1 THEN ;
: TYPEOF-TAG ( node -- which -1 | 0 )
  DUP @ N-STR <> IF DROP 0 EXIT THEN  .A
  8 FOR R@ 1- 4 * TYPEOF-ATOMS + @ @ OVER SAME-TEXT? IF DROP R> 1- -1 EXIT THEN NEXT DROP 0 ;
: TYPEOF-OPERAND, ( node -- )
  .A DUP UNKNOWN? IF .A NEW-IC, ~ JTYPEOF@ ELSE EXPR THEN ;
: CMP,    ( node -- ) \ a flag
  DUP .C 11 15 WITHIN IF
    DUP .A @ N-TYPEOF = IF DUP .B TYPEOF-TAG IF
      >R DUP .A TYPEOF-OPERAND, R> ~N ~ JTYPEOF-IS .C 13 - 2 U< IF ~ 0= THEN DROPPED EXIT THEN THEN
    DUP .B @ N-TYPEOF = IF DUP .A TYPEOF-TAG IF
      >R DUP .B TYPEOF-OPERAND, R> ~N ~ JTYPEOF-IS .C 13 - 2 U< IF ~ 0= THEN DROPPED EXIT THEN THEN
  THEN
  DUP .A EXPR DUP .B EXPR  .C DUP D - 4 * CMP-WORDS + @ E,  13 - 2 U< IF ~ 0= THEN  DROPPED DROPPED ;
: G-CMP   CMP, ~ JBOOL ;   N-CMP GEN
: G-NOT   .A COND ~ 0= ~ JBOOL ;   N-NOT GEN
: G-NEG   .A EXPR ~ JNEG ;   N-NEG GEN
: G-POS   .A EXPR ~ JNUM ;   N-POS GEN
: G-INV   .A EXPR ~ J~ ;   N-INV GEN
: G-VOID  .A EFFECT ~ JUNDEF ;   N-VOID GEN
: G-TYPEOF TYPEOF-OPERAND, ~ JTYPEOF ;   N-TYPEOF GEN
: G-DELETE
  .A  DUP @ N-GET = IF DUP .A EXPR .B S>V CONST,V ~ JDELETE EXIT THEN
  DUP @ N-AT = IF DUP .A EXPR .B EXPR ~ JDELETE EXIT THEN
  DUP UNQUALIFIED? IF DROP 0 ELSE EFFECT -1 THEN ~N ~ JBOOL ;   N-DELETE GEN
: TEST,   ( kind -- off ) \ of && || ??: the value stays and that is all, or we go on without it
  DUP N-AND = IF DROP ~ JDUP ~ JTRUTH ELSE N-OR = IF ~ JDUP ~ JTRUTH ~ 0= ELSE ~ JNULLISH? THEN THEN UNLESS ~ JDROP DROPPED ;
: G-LOGIC DUP .A EXPR DUP @ TEST, SWAP .B EXPR LANDS ;   N-AND GEN   : G-OR G-LOGIC ; N-OR GEN   : G-?? G-LOGIC ; N-NULLISH GEN
\ conditions jump: && || ! need no value then
VARIABLE 'IF-TRUE
: JF1     ( node list -- )
  OVER @ N-NOT = IF SWAP .A SWAP 'IF-TRUE @ EXECUTE EXIT THEN
  OVER @ N-AND = IF OVER .A OVER RECURSE  SWAP .B SWAP RECURSE EXIT THEN
  OVER @ N-OR = IF LIST >R  OVER .A R@ 'IF-TRUE @ EXECUTE  SWAP .B SWAP RECURSE  R> LAND-ALL EXIT THEN
  SWAP COND UNLESS SWAP LIST+ ;
: IF-FALSE ( node list -- ) DEEPER JF1 HIGHER ;            \ is it false? Then a jump, for LAND-ALL
: JT1     ( node list -- )
  OVER @ N-NOT = IF SWAP .A SWAP IF-FALSE EXIT THEN
  OVER @ N-OR = IF OVER .A OVER RECURSE  SWAP .B SWAP RECURSE EXIT THEN
  OVER @ N-AND = IF LIST >R  OVER .A R@ IF-FALSE  SWAP .B SWAP RECURSE  R> LAND-ALL EXIT THEN
  SWAP COND ~ 0= UNLESS SWAP LIST+ ;
: IF-TRUE ( node list -- ) DEEPER JT1 HIGHER ;   ' IF-TRUE 'IF-TRUE !
: G-COND  LIST >R  DUP .A R@ IF-FALSE  DUP .B EXPR DROPPED AHEAD-> R> LAND-ALL  SWAP .C EXPR LANDS ;   N-COND GEN
: BITS-EXPR ( node -- )
  \ Bitwise operators already use a literal Number modulo 2^32. An
  \ unchosen branch and every nonliteral keep their original behavior.
  DUP @ N-NUM = IF 4 + V@ V>BITS ~N ~ JINT V-DEPTH @ 1+ DEEP EXIT THEN
  DUP @ N-COND = IF DEEPER LIST >R DUP .A R@ IF-FALSE
    DUP .B RECURSE DROPPED AHEAD-> R> LAND-ALL SWAP .C RECURSE LANDS HIGHER EXIT THEN
  EXPR ;
: BIN-EXPR ( node op -- ) 5 B WITHIN IF BITS-EXPR ELSE EXPR THEN ;
: G-BIN DUP .C >R DUP .A R@ BIN-EXPR .B R@ BIN-EXPR R> BIN, ;   N-BIN GEN
: G-SEQ   DUP .A EFFECT .B EXPR ;   N-SEQ GEN
: GOES-OUT ( -- ) \ of all the words of the function, with the value it stops with
  NESTING @ IF 1 ~N ELSE FN-PARAMS 2 + 2* ~N ~ JRET THEN ['] EXIT E, ;
: STOP,   ( what -- ) \ value -> . The code that follows runs when it goes on
  1 STATE> +!  STATE> @ ~N ~N ~ JSTOP GOES-OUT  STATE> @ HERE-IS ;
: AWAIT,  ( -- ) 1 STOP, ~ JSENT ~ DROP ;                  \ value -> value
: ASYNC?  ( -- f ) FN-FLAGS %ASYNC AND ;
VARIABLE 'RETURN,                  \ ( -- ) value -> : return
: SENT,   ( -- ) \ -> value, or a return comes from outside
  ~ JSENT UNLESS  ASYNC? IF AWAIT, THEN 'RETURN, @ EXECUTE LANDS ;
: G-AWAIT .A EXPR AWAIT, ;   N-AWAIT GEN
: G-YIELD \ a value b *
  DUP .A ?DUP IF EXPR ELSE ~ JUNDEF THEN  .B 0= IF ASYNC? IF AWAIT, THEN 0 STOP, SENT, EXIT THEN
  ASYNC? IF ~ JADEL0 ELSE ~ JDEL0 THEN  V-DEPTH @ 3 + DEEP  AT-OFF >R
  ~ JDEL UNLESS  ASYNC? IF AWAIT, THEN  ~ JDEL?  ~ DUP UNLESS  ~ JNIP ~ JNIP 2 ~N ~ = UNLESS  AHEAD->        ( no-return goes-on ended return )
  3PICK LANDS ~ JNIP ~ JNIP  LANDS 'RETURN, @ EXECUTE  SWAP LANDS ~ DROP  ASYNC? IF ~ JVALUE 0 ELSE 2 THEN STOP, ~ JGOT  R> JUMP  LANDS DROP ;   N-YIELD GEN

\ --- what can be assigned to: first what is needed to get there, then its old value on top, or a new one is put in ---
: REF,    ( node -- )
  DUP @ N-ID = IF DROP EXIT THEN  DUP @ N-GET = IF .A EXPR EXIT THEN  DUP @ N-AT = IF DUP .A EXPR .B EXPR EXIT THEN  DUP .B EXPR .A EXPR ;
: REF@,   ( node -- ) \ and it stays
  DUP @ N-ID = IF ID@, EXIT THEN  DUP @ N-GET = IF ~ JDUP .B GET-IC, ~ JGET EXIT THEN
  ~ J2DUP DUP @ N-AT = IF DROP ~ JAT ELSE .C EXPR ~ JSWAP ~ JSUPERGET THEN ;
: REF!,   ( node -- ) \ .. value -> value
  DUP @ N-ID = IF ~ JDUP ID!, EXIT THEN  DUP @ N-GET = IF .B SET-IC, ~ JSET EXIT THEN  DROP ~ JAT! ;
: UNREF,  ( node -- ) \ .. value -> value, nothing is changed
  @ DUP N-ID = IF DROP EXIT THEN  ~ JNIP N-GET = 0= IF ~ JNIP THEN ;
: STEP,   ( node -- ) .B 0< IF ~ J-- ELSE ~ J++ THEN ;
: G-UPD   \ a target b 1 or -1 c before?
  DUP .A REF,  DUP .A REF@,  V-DEPTH @ 3 + DEEP  DUP .C IF DUP STEP, .A REF!, EXIT THEN
  ~ JNUMERIC  DUP .A @ DUP N-ID = IF DROP ~ JDUP DUP STEP, .A ID!, EXIT THEN
  N-GET = IF ~ JSWAP ~ JOVER ELSE ~ JUNROT 2 ~N ~ PICKV THEN  DUP STEP, .A REF!, ~ JDROP ;   N-UPD GEN
VARIABLE 'TARGET!   : TARGET!, ( node -- ) 'TARGET! @ EXECUTE ;             \ value ->
: G-ASSIGN \ a target b value c: 0, or a kind of node, and above a binary operator + 1
  DUP .C ?DUP 0= IF
    DUP .A @ DUP N-ARR = SWAP N-OBJ = OR IF DUP .B EXPR ~ JDUP .A TARGET!, ELSE DUP .A REF, DUP .B EXPR .A REF!, THEN EXIT THEN
  OVER .A REF,  OVER .A REF@, V-DEPTH @ 1+ DEEP             ( node c )
  DUP FF AND IF FF AND TEST, >R  DUP .B EXPR DUP .A REF!,  AHEAD-> R> LANDS SWAP .A UNREF, LANDS
  ELSE 8 RSHIFT 1- OVER .B EXPR BIN, .A REF!, THEN ;   N-ASSIGN GEN
: EFFECT1 ( node -- )
  DUP @ N-UPD = IF
    DUP .A @ N-ID = IF DUP .A ID@, DUP STEP, .A ID!, EXIT THEN
    V-DEPTH @ >R DUP .A REF, DUP .A REF@, V-DEPTH @ 3 + DEEP DUP STEP, .A REF!, ~ JDROP R> DEEP EXIT THEN
  DUP @ N-ASSIGN = OVER .C 0= AND IF DUP .A @ N-ID = IF V-DEPTH @ >R DUP .B EXPR R> DEEP .A ID!, EXIT THEN THEN
  DUP @ N-SEQ = IF DUP .A EFFECT .B EFFECT EXIT THEN
  V-DEPTH @ >R EXPR ~ JDROP R> DEEP ;   ' EFFECT1 'EFFECT !
: COND1   ( node -- ) \ DEPTH is one too many afterwards, as if it were a value
  DUP @ N-CMP = IF CMP, V-DEPTH @ 1+ DEEP EXIT THEN
  DUP @ N-NOT = IF .A RECURSE ~ 0= EXIT THEN
  EXPR ~ JTRUTH ;   : COND2 DEEPER COND1 HIGHER ;   ' COND2 'COND !

\ --- patterns: value -> ---
: ARR-TARGET ( node -- )
  SLOT> @ SWAP  NEW-SLOT NEW-SLOT DROP  DUP ~N ~ JITER  SWAP .A BEGIN DUP WHILE                    ( old slot list )
    EACH ?DUP 0= IF OVER ~N ~ JITEM ~ JDROP ELSE
      DUP @ N-SPREAD = IF 2PICK ~N ~ JITREST .A TARGET!, ELSE 2PICK ~N ~ JITEM TARGET!, THEN THEN NEXT-ONE REPEAT DROP
  ~N ~ JCLOSE  SLOT> ! ;
: OBJ-TARGET ( node -- ) \ the value stays on the JS stack below; for a rest all other keys go behind it
  ~ JCHECKOBJ  V-DEPTH @ 1+ DEEP  .A DUP BEGIN DUP WHILE EACH                 ( first list prop )
    DUP .C %SPREAD AND IF
      ~ JDUP  2PICK BEGIN 2DUP @ = 0= WHILE EACH .A EXPR NEXT-ONE REPEAT DROP  2PICK LENGTH-OF 1- ~N ~ JOBJREST  V-DEPTH @ 1+ DEEP
    ELSE DUP .A PLAIN-KEY? OVER .C %COMPUTED AND 0= AND IF ~ JDUP DUP .A .A GET-IC, ~ JGET ELSE ~ JDUP DUP .A EXPR ~ JAT THEN
      V-DEPTH @ 1+ DEEP THEN
    .B TARGET!, NEXT-ONE REPEAT 2DROP  ~ JDROP DROPPED ;
: TARGET1 ( node -- )
  DUP @ N-ID = IF ID!, EXIT THEN  DUP @ N-ARR = IF ARR-TARGET EXIT THEN  DUP @ N-OBJ = IF OBJ-TARGET EXIT THEN
  DUP @ N-ASSIGN = IF ~ JUNDEF? UNLESS  ~ JDROP OVER .B EXPR DROPPED  LANDS .A TARGET!, EXIT THEN
  V-DEPTH @ >R DUP REF,  DUP @ N-GET = IF ~ JSWAP ELSE ~ JROT THEN  REF!, ~ JDROP R> DEEP ;
: TARGET2 DEEPER TARGET1 HIGHER ;   ' TARGET2 'TARGET! !

\ --- statements ---
\ What is around us, the innermost first: 0 the next one, 4 kind: 1 a loop, 2 something with a name, 3 switch, 4 the body of try;
\ 8 jumps to its end, 10 to where it goes on, both lists; 18 name, 1C a place + 1 with an iterator to close, 20 ways out of a try
: STAT ( node -- ) WARM-CHECK DEEPER RAW-EXPR HIGHER ;
: OPEN-CTX ( kind -- ctx ) 28 ROOM  CTX @ OVER !  TUCK 4 + !  DUP CTX ! ;
: CLOSE-CTX ( -- ) CTX @ @ CTX ! ;
: SCOPED  ( node scope xt -- ) \ xt with the node, inside of the scope
  SLOT> @ >R CUR-ENV @ >R CUR-DESC @ >R  >R DUP PLACE-VARS DUP EARLY-HOLES
  1C + @ BEGIN DUP WHILE EACH DUP .B EXPR .A                                ( node list id )
    DUP .C GLOBAL-VAR? IF .A KEY, ~ DECLARE-FUNCTION ELSE ID!, THEN DROPPED NEXT-ONE REPEAT DROP
  R> EXECUTE  R> CUR-DESC ! R> CUR-ENV ! R> SLOT> ! ;
: FINISH  ( -- ) \ value -> : the function returns it
  FN-FLAGS %DERIVED AND IF $THIS @ FN @ 8 + @ RESOLVE VAR@, ~ JRESULT THEN  FN-PARAMS 2 + 2* ~N ~ JRET ['] EXIT E, ;
: CLOSE,  ( place+1 -- ) DUP 0< IF NEGATE 1- ~N ~ JACLOSE AWAIT, ~ JDROP ELSE 1- ~N ~ JCLOSE THEN ;         \ below 0: of for await
VARIABLE WO-T   VARIABLE WO-W
: WAY-OUT ( target what ctx -- code ) \ out of a try: the same one is used again
  20 + >R  WO-W ! WO-T !  2 R@ @ BEGIN DUP WHILE          ( code list )
    EACH DUP @ WO-T @ = SWAP 4 + @ WO-W @ = AND IF R> 2DROP EXIT THEN  NEXT-ONE SWAP 1+ SWAP REPEAT DROP
  8 ROOM  WO-T @ OVER !  WO-W @ OVER 4 + !  R> LIST+ ;
: LEAVE,  ( target what -- ) \ what: 1 return, 2 to the end of the target, 3 to where it goes on
  CTX @ BEGIN                                             ( target what ctx )
    DUP 0= IF 2DROP DROP RESULT @ ~N ~ LOCAL@ FINISH EXIT THEN
    DUP 3PICK = IF
      OVER 2 = IF DUP 1C + @ ?DUP IF CLOSE, THEN 8 ELSE 10 THEN + 0 ~N UNLESS SWAP LIST+ 2DROP EXIT THEN
    DUP 4 + @ 4 = IF WAY-OUT ~N ['] EXIT E, EXIT THEN
    DUP 1C + @ ?DUP IF CLOSE, THEN  @ AGAIN ;
: PASSING? ( -- f ) \ does return have to do something on its way?
  CTX @ BEGIN DUP WHILE DUP 4 + @ 4 = OVER 1C + @ OR IF DROP -1 EXIT THEN @ REPEAT ;
: RETURN, ( -- ) PASSING? IF RESULT @ ~N ~ LOCAL! 0 1 LEAVE, ELSE FINISH THEN ;   ' RETURN, 'RETURN, !        \ value ->
: S-RETURN .A ?DUP IF EXPR DROPPED FN-FLAGS %GEN %ASYNC OR AND %GEN %ASYNC OR = IF AWAIT, THEN ELSE ~ JUNDEF THEN  RETURN, ;   N-RETURN GEN
: BREAK-TARGET ( name|0 -- ctx )
  CTX @ BEGIN DUP WHILE                                   ( name ctx )
    OVER IF DUP 18 + @ 2PICK = ELSE DUP 4 + @ 1 AND THEN IF NIP EXIT THEN @ REPEAT  S" break without its loop or label" SYNTAX ;
: CONT-TARGET ( name|0 -- ctx ) \ with a name: the loop right inside of it
  0 CTX @ BEGIN DUP WHILE                                 ( name loop ctx )
    2PICK IF DUP 18 + @ 3PICK = IF DROP DUP IF NIP EXIT THEN 0 ELSE DUP 4 + @ 1 = IF NIP DUP THEN @ THEN
    ELSE DUP 4 + @ 1 = IF NIP NIP EXIT THEN @ THEN REPEAT  S" continue without its loop" SYNTAX ;
: S-BREAK .A BREAK-TARGET 2 LEAVE, ;   N-BREAK GEN
: S-CONT  .A CONT-TARGET 3 LEAVE, ;   N-CONT GEN
: S-EXPR  .A FN @ 8 + @ 8 + @ 5 = IF EXPR RESULT @ ~N ~ LOCAL! DROPPED ELSE EFFECT THEN ;   N-EXPR GEN
: S-EMPTY DROP ;   N-EMPTY GEN
: S-THROW .A EXPR ~ JTHROW DROPPED ;   N-THROW GEN
: STATS   ( list -- ) BEGIN DUP WHILE EACH STAT NEXT-ONE REPEAT DROP ;
: S-BLOCK DUP .A SWAP .E ['] STATS SCOPED ;   N-BLOCK GEN
: S-VARS  .A BEGIN DUP WHILE EACH                         ( list decl )
    DUP .B IF DUP .B EXPR .A TARGET!, DROPPED ELSE DUP .C V-LET = IF ~ JUNDEF .A TARGET!, ELSE DROP THEN THEN NEXT-ONE REPEAT DROP ;   N-VARS GEN
: S-IF    LIST >R  DUP .A R@ IF-FALSE  DUP .B STAT  .C ?DUP IF AHEAD-> R> LAND-ALL >R STAT R> LANDS ELSE R> LAND-ALL THEN ;   N-IF GEN
: ENDS    ( -- ) CTX @ 8 + LAND-ALL CLOSE-CTX ;            \ those who break arrive here
: GOES-ON ( -- ) CTX @ 10 + LAND-ALL ;
: LOOP-CTX ( -- ) 1 OPEN-CTX DROP ;
: S-WHILE LOOP-CTX  AT-OFF >R ~ JSAFE  LIST >R DUP .A R@ IF-FALSE  .B STAT GOES-ON  R> R> JUMP LAND-ALL ENDS ;   N-WHILE GEN
: S-DO    LOOP-CTX  AT-OFF >R ~ JSAFE DUP .A STAT GOES-ON  LIST TUCK SWAP .B SWAP IF-FALSE  R> JUMP LAND-ALL ENDS ;   N-DO GEN
: FOR-CODE ( node -- )
  LOOP-CTX  DUP .A ?DUP IF STAT THEN  AT-OFF >R ~ JSAFE  LIST >R  DUP .B ?DUP IF R@ IF-FALSE THEN                               ( node )
  DUP .D STAT GOES-ON  DUP .E 14 + @ ?DUP IF DUP ~N ~ LOCAL@ ~ JCOPYENV ~N ~ LOCAL! THEN  .C ?DUP IF EFFECT THEN
  R> R> JUMP LAND-ALL  ENDS ;
: S-FOR   DUP .E ['] FOR-CODE SCOPED ;   N-FOR GEN
: EACH-BODY ( node -- ) \ value -> : it goes to the variable, and one time round
  DUP .A DUP @ N-DECL = IF .A THEN TARGET!, DROPPED .C STAT ;
: ANY-RESULT ( -- was ) RESULT @ DUP 0< IF NEW-SLOT RESULT ! THEN ;         \ return may need a place for its value
: EACH-CODE ( node xt -- ) \ xt makes the start: what it runs over ->
  SLOT> @ >R ANY-RESULT >R  >R  LOOP-CTX NEW-SLOT NEW-SLOT DROP             ( node slot )
  OVER .B EXPR DROPPED  R> EXECUTE  AT-OFF >R ~ JSAFE  DUP ~N ~ JNEXT UNLESS >R DROP  V-DEPTH @ 1+ DEEP
  DUP .E ['] EACH-BODY SCOPED  GOES-ON R> R> JUMP LANDS ENDS  R> RESULT ! R> SLOT> ! ;
: OF-START ( slot -- slot ) DUP 1+ CTX @ 1C + !  DUP ~N ~ JITER ;   : IN-START ~ JKEYS DUP ~N ~ JLIST ;
: AWAIT-CODE ( node -- ) \ for await
  SLOT> @ >R ANY-RESULT >R  LOOP-CTX NEW-SLOT NEW-SLOT NEW-SLOT 2DROP       ( node slot )
  OVER .B EXPR DROPPED  DUP 1+ NEGATE CTX @ 1C + !  DUP ~N ~ JAITER  AT-OFF >R ~ JSAFE
  DUP ~N ~ JANEXT AWAIT, DUP ~N ~ JADONE UNLESS >R DROP  V-DEPTH @ 1+ DEEP
  DUP .E ['] EACH-BODY SCOPED  GOES-ON R> R> JUMP LANDS ENDS  R> RESULT ! R> SLOT> ! ;
: S-FOROF DUP .D IF AWAIT-CODE ELSE ['] OF-START EACH-CODE THEN ;   N-FOROF GEN
: S-FORIN ['] IN-START EACH-CODE ;   N-FORIN GEN
: S-LABEL 2 OPEN-CTX OVER .A SWAP 18 + !  .B STAT ENDS ;   N-LABEL GEN
: SWITCH-CODE ( node -- ) \ first all questions, then all answers. d: of the switch, where its value is; of a case, the jump to it
  3 OPEN-CTX DROP  DUP .B BEGIN DUP WHILE EACH            ( node cases case )
    DUP .A ?DUP IF 3PICK .D ~N ~ LOCAL@ V-DEPTH @ 1+ DEEP EXPR ~ J=== DROPPED DROPPED UNLESS AHEAD-> 2PICK D! DROP LANDS THEN DROP NEXT-ONE REPEAT DROP
  AHEAD-> OVER .B BEGIN DUP WHILE EACH .A 0= IF           ( node jump cases )
    OVER 0< IF S" more than one default" SYNTAX THEN  SWAP OVER @ D! DROP -1 SWAP THEN NEXT-ONE REPEAT DROP
  DUP 0< IF DROP ELSE CTX @ 8 + LIST+ THEN
  .B BEGIN DUP WHILE EACH DUP .D LANDS .B STATS NEXT-ONE REPEAT DROP  ENDS ;
: S-SWITCH
  SLOT> @ >R NEW-SLOT  OVER .A EXPR DROPPED  DUP ~N ~ LOCAL!  SWAP D!  DUP .C ['] SWITCH-CODE SCOPED  R> SLOT> ! ;   N-SWITCH GEN

\ --- try: its body is a word of its own that leaves a number: 0, -1 if something was thrown, 1 if the function stops here, or which way out it takes ---
: DISPATCH ( ways -- ) \ the number is on Forth's stack
  @ 2 SWAP BEGIN DUP WHILE  ~ DUP OVER ~N ~ = UNLESS  ~ DROP OVER @ DUP @ SWAP 4 + @ LEAVE,  LANDS  SWAP 1+ SWAP NEXT-ONE REPEAT 2DROP ~ DROP ;
: SAFELY  ( node xt -- ways ) \ xt makes the body
  4 OPEN-CTX >R INNER CLOSE-CTX  @ DUP IF 7FFFFFFF 0 2PICK                 \ its places are one after the other: the word itself goes on there
    BEGIN DUP WHILE EACH >R ROT R@ @ MIN ROT R> 8 + @ MAX ROT NEXT-ONE REPEAT DROP HERE-ARE THEN       ( xt states )
  SWAP SLOT> @ ~N ~N ~ JTRY  IF ~ DUP 1 ~N ~ = UNLESS ~ DROP GOES-OUT LANDS THEN  R> 20 + ;
: TRY-BODY ( node -- ) .A STAT 0 ~N ;
: CATCH-CODE ( node -- ) ~ JTHROWN DUP .B ?DUP IF TARGET!, ELSE ~ JDROP THEN .C STAT ;
: TRY-CATCH ( node -- )
  DUP ['] TRY-BODY SAFELY >R  ~ DUP -1 ~N ~ = UNLESS  ~ DROP SWAP DUP .E ['] CATCH-CODE SCOPED  AHEAD-> SWAP LANDS  R> DISPATCH LANDS ;
: TRY-CATCH0 TRY-CATCH 0 ~N ;
: S-TRY
  SLOT> @ >R ANY-RESULT >R  DUP .D 0= IF TRY-CATCH ELSE
    DUP DUP .C IF ['] TRY-CATCH0 ELSE ['] TRY-BODY THEN SAFELY SWAP         ( ways node )
    NEW-SLOT NEW-SLOT                                     ( ways node number thrown )
    ~ JINT OVER ~N ~ LOCAL!  ~ JTHROWN DUP ~N ~ LOCAL!  ROT .D STAT         ( ways number thrown )
    SWAP ~N ~ LOCAL@ ~ JS> ~ DROP  ~ DUP -1 ~N ~ = UNLESS SWAP ~N ~ LOCAL@ ~ JTHROW LANDS  DISPATCH THEN
  R> RESULT ! R> SLOT> ! ;   N-TRY GEN

\ --- classes ---
: MEMBER-KEY ( prop -- ) DUP .A ?DUP IF EXPR .C %COMPUTED AND IF ~ JKEY THEN ELSE DROP ~ JHOLE V-DEPTH @ 1+ DEEP THEN ;
: FIELD,  ( prop -- ) \ object -> object key function
  DUP .B ?DUP IF METHOD, ELSE ~ JUNDEF V-DEPTH @ 1+ DEEP THEN  MEMBER-KEY ~ JSWAP ;
: STATIC? ( prop -- f ) .C DUP %STATIC AND SWAP %FIELD %BLOCK OR AND 0<> AND ;
: MEMBER, ( prop -- ) \ constructor prototype -> the same
  DUP .C %FIELD AND IF FIELD, ~ JFIELD ELSE
    DUP .C %STATIC AND >R  R@ IF ~ JSWAP THEN
    DUP .B METHOD,  DUP MEMBER-KEY ~ JSWAP  NAMED, .C ACC? ?DUP IF %C ~N ~N ~ JDEFACC ELSE %WC ~N ~ JDEF THEN  R> IF ~ JSWAP THEN THEN ;
: CLASS-CODE ( node -- )
  DUP .B ?DUP IF EXPR ELSE ~ JHOLE V-DEPTH @ 1+ DEEP THEN   \ the parent
  DUP .D CUR-DESC @ OVER 1C + ! ~N ENV-CODE ~ JCLASS  V-DEPTH @ DUP 1+ DEEP >R
  DUP .C BEGIN DUP WHILE EACH DUP STATIC? IF DROP ELSE MEMBER, THEN R@ 1+ DEEP NEXT-ONE REPEAT DROP
  DUP .E 4 + @ ?DUP IF ~ JOVER VAR!, THEN
  .C BEGIN DUP WHILE EACH DUP STATIC? IF ~ JSWAP FIELD, ~ JSTATIC ~ JSWAP ELSE DROP THEN R@ 1+ DEEP NEXT-ONE REPEAT DROP
  R> DEEP ~ JDROP ;
: G-CLASS DUP .E ['] CLASS-CODE SCOPED ;   N-CLASS GEN
: S-CLASS DUP .B EXPR .A TARGET!, DROPPED ;   N-CLASSDECL GEN

\ --- a whole function ---
: SPECIAL, ( name -- ) \ push what it is at the start
  DUP $THIS @ = IF DROP FN-FLAGS %DERIVED AND IF ~ JHOLE ELSE 1 ~N ~ LOCAL@ THEN EXIT THEN
  DUP $NEWTARGET @ = IF DROP ~ JNEWT EXIT THEN  DUP $ARGUMENTS @ = IF DROP ~ JARGSV EXIT THEN
  $HOME @ = IF ~ JHOME@ ELSE 0 ~N ~ LOCAL@ THEN ;
: FN-VARS ( -- var ) FN @ 8 + @ 4 + @ ;
: OWN-PLACE ( var -- n|-1 ) \ in the frame there is already this, and the function
  DUP 8 + @ V-SELF = IF DROP 0 EXIT THEN  DUP 8 + @ V-SPECIAL = 0= IF DROP -1 EXIT THEN
  4 + @ DUP $THIS @ = IF DROP 1 ELSE $ACTIVE @ = IF 0 ELSE -1 THEN THEN ;
: PRE-PLACES ( -- ) \ variables that are in the frame from the start stay there, if no function inside uses them
  FN-VARS BEGIN DUP WHILE DUP CAPTURED? 0= IF DUP OWN-PLACE DUP 0< IF DROP ELSE OVER PLACED THEN THEN @ REPEAT DROP
  COPY-PARAMS? IF EXIT THEN
  2 FN @ 2C + @ BEGIN DUP WHILE EACH DUP @ N-ID = IF .C DUP CAPTURED? IF DROP ELSE 2PICK SWAP PLACED THEN ELSE DROP THEN
    NEXT-ONE SWAP 1+ SWAP REPEAT 2DROP ;
: SPECIALS ( -- )
  FN-FLAGS %CLASS AND IF ~ JCLASSCHECK $NEWTARGET @ FN @ 8 + @ VAR-IN ?DUP IF VAR!, ELSE ~ JDROP THEN THEN
  FN-VARS BEGIN DUP WHILE
    DUP 8 + @ DUP V-SPECIAL = SWAP V-SELF = OR IF
      DUP 4 + @ $NEWTARGET @ = FN-FLAGS %CLASS AND AND 0= IF
      DUP CAPTURED? OVER OWN-PLACE 0< OR OVER 4 + @ $THIS @ = FN-FLAGS %DERIVED AND AND OR IF
        DUP 4 + @ OVER 8 + @ V-SELF = IF DROP 0 ~N ~ LOCAL@ ELSE SPECIAL, THEN DUP VAR!, THEN THEN THEN @ REPEAT DROP ;
: PARAMS, ( -- )
  2 FN @ 2C + @ BEGIN DUP WHILE EACH                      ( place list node )
    DUP @ N-ID = IF .C DUP CAPTURED? COPY-PARAMS? OR OVER 8 + @ V-FUNC = 0= AND IF 2PICK ~N ~ LOCAL@ VAR!, ELSE DROP THEN
    ELSE DUP @ N-SPREAD = IF ~ JRESTV .A TARGET!, ELSE 2PICK ~N ~ LOCAL@ TARGET!, THEN THEN
    NEXT-ONE SWAP 1+ SWAP REPEAT 2DROP ;
: GLOBALS, ( -- ) \ a script declares all of its variables first
  FN-VARS BEGIN DUP WHILE DUP GLOBAL-VAR? IF
    DUP 4 + @ KEY,  DUP 8 + @ DUP LEXICAL? IF V-CONST = IF %E ELSE %W %E OR THEN ~N ~ DECLARE-LET ELSE DROP ~ DECLARE-VAR THEN THEN @ REPEAT DROP ;
: FN-KIND ( -- n ) FN-INFO 3C + @ ;
: DERIVED-DEFAULT ( -- ) \ constructor(...args) { super(...args) }
  ~ JCLASSCHECK NEW-SLOT DUP ~N ~ LOCAL!  0 ~N ~ LOCAL@ ~ JPARENT ~ JUNDEF ~ JRESTV  ~N ~ LOCAL@ ~ JSUPERA  0 ~N ~ LOCAL@ ~ JFIELDS ;
: STARTS, ( -- ) GOES-OUT 1 HERE-IS ~ JSENT ~ DROP ~ JDROP ;               \ object or promise -> : its caller gets that, and the rest comes later
: INSIDES ( node -- ) DROP
  GLOBALS, SPECIALS  FN-FLAGS %FIELDS AND FN-FLAGS %DERIVED AND 0= AND IF 1 ~N ~ LOCAL@ 0 ~N ~ LOCAL@ ~ JFIELDS ~ JDROP THEN
  PARAMS,  FN-FLAGS %GEN AND IF ~ JGEN STARTS, THEN  FN @ 34 + @ STATS  FN-KIND 4 = IF RESULT @ ~N ~ LOCAL@ ELSE ~ JUNDEF THEN FINISH ;
: USES?   ( name -- f ) FN @ 8 + @ VAR-IN 0<> ;
: PLAIN-PARAMS ( -- n rest? ) \ how many there are
  0 FN @ 2C + @ BEGIN DUP WHILE EACH @ N-SPREAD = IF DROP -1 EXIT THEN NEXT-ONE SWAP 1+ SWAP REPEAT ;
\ Only simple synchronous bindings can keep argument slots without a
\ rest array or interaction with an arguments object or new.target.
: VIRTUAL-REST-VAR ( -- var|0 )
  FN-FLAGS %GEN %ASYNC OR %CLASS OR %NEWT OR AND IF 0 EXIT THEN
  $ARGUMENTS @ USES? IF 0 EXIT THEN
  FN @ 2C + @ BEGIN DUP WHILE EACH
    DUP @ N-SPREAD = IF
      NIP .A DUP @ N-ID <> IF DROP 0 EXIT THEN
      .C DUP CAPTURED? OVER 8 + @ V-PARAM <> OR IF DROP 0 THEN EXIT
    THEN
    @ N-ID <> IF DROP 0 EXIT THEN NEXT-ONE
  REPEAT ;
10 CONSTANT %ARG-PARAM             \ this binding was already seen in the parameter scan
: DIRECT-PARAMS? ( -- f )
  FN @ 2C + @ BEGIN DUP WHILE EACH
    DUP @ N-ID <> IF 2DROP 0 EXIT THEN
    .C DUP C + @ %ARG-PARAM 21 OR AND OVER 8 + @ V-PARAM <> OR IF 2DROP 0 EXIT THEN
    %ARG-PARAM SWAP C + FLAG! NEXT-ONE
  REPEAT DROP -1 ;
: NEEDS-EVAL? ( -- f )
  FN @ 1C + @ BEGIN DUP WHILE EACH $EVAL @ = IF DROP -1 EXIT THEN NEXT-ONE REPEAT DROP 0 ;
\ With every read supplied, the slots are private. In a simple sloppy
\ function they are also the live parameter bindings.
: ARGUMENT-READS ( -- n )
  0 DIRECT-ARGS !
  FN-KIND FN-FLAGS %GEN %ASYNC OR %CLASS OR %ARROW OR AND OR IF 0 EXIT THEN
  $ARGUMENTS @ FN @ 8 + @ VAR-IN ?DUP 0= IF 0 EXIT THEN
  DUP 8 + @ V-SPECIAL <> OVER CAPTURED? OR IF DROP 0 EXIT THEN
  NEEDS-EVAL? IF DROP 0 EXIT THEN DIRECT-PARAMS? 0= IF DROP 0 EXIT THEN
  0 FN @ C + @ BEGIN DUP WHILE                          ( var needed ref )
    DUP .A $EVAL @ = IF 2DROP DROP 0 EXIT THEN
    DUP .C 3PICK = IF DUP .E DUP 0= IF 2DROP 2DROP 0 EXIT THEN ROT MAX SWAP THEN
    1C + @
  REPEAT DROP DUP IF SWAP DIRECT-ARGS ! ELSE NIP THEN ;
: FUNCTION-CODE ( -- )
  FN-FLAGS %DERIVED AND IF $THIS @ FN @ 8 + @ RESOLVE DROP THEN
  ARGUMENT-READS >R
  PLAIN-PARAMS IF
    DUP ~N VIRTUAL-REST-VAR ?DUP IF 80 SWAP C + FLAG! ~ JREST-SMALL REST-ROOM + ELSE ~ JREST THEN
  THEN R@ MAX FN-INFO !          \ keep any directly read extra arguments in the frame
  FN-KIND 5 = FN-FLAGS %DERIVED AND AND IF 0 ~N ~ JREST THEN
  R> ?DUP IF ~N ~ JARGS-READ ELSE $ARGUMENTS @ USES? IF ~ JARGS THEN THEN
  FN-INFO ~N ~ JENTER  FN-PARAMS 3 + DUP SLOT> ! SLOT# !  0 V-DEPTH ! 0 DEPTH# !  -1 CUR-ENV !  FN-INFO 1C + @ CUR-DESC !  0 CTX !  CORO? IF NEW-SLOT DROP THEN
  FN-KIND 5 = FN-FLAGS %DERIVED AND AND IF DERIVED-DEFAULT 0 ~N FN-PARAMS DROP ~ DROP 4 ~N ~ JRET EXIT THEN
  FN-KIND 4 = IF NEW-SLOT ELSE -1 THEN RESULT !
  FN-FLAGS %STRICT %ARROW OR AND 0= $THIS @ USES? AND IF ~ JTHIS THEN
  PRE-PLACES  FN-FLAGS %GEN %ASYNC OR AND %ASYNC = IF ~ JASYNC STARTS, THEN  0 FN @ 8 + @ ['] INSIDES SCOPED ;
\ Do not publish code past the speculative quota, even if the last
\ function emitted more code than its source size suggested.
: WARM-CODE-LIMIT ( -- )
  WARM-TIMER @ 0= IF EXIT THEN
  HERE CODE-END @ 100000 - U> IF -461 THROW THEN
  HERE CODE> @ - DUP 20000 U> SWAP WARM-BYTES @ + 80000 U> OR IF -461 THROW THEN ;
: GENERATE ( info -- xt ) \ at HERE
  READ-FUNCTION 0 NESTING ! 1 STATE> !  BEGIN-CELLS HEAD, >R FUNCTION-CODE R> TABLE, END-CELLS WARM-CODE-LIMIT  SLOT# @ FN-PARAMS - 3 - FN-INFO 4 + !  DEPTH# @ 4 + FN-INFO 8 + ! ;
VARIABLE CODE-LATEST               \ our words are not among those that Forth finds
: COMPILE ( info -- ) \ its word is made. If that fails, nothing has changed. NATIVE-ON stays
  WARM-TIMER @ 0= IF TICKS WARM-LAST ! THEN
  DP @ >R LATEST @ >R STATE @ >R             \ ; ends with STATE 0
  CODE> @ DP ! CODE-LATEST @ LATEST ! NATIVE-ON  CODE0 @ CODE-END @ IN-ROOM  DUP ['] GENERATE CATCH                       ( info xt 0 | info ? n )
  OUT-ROOM  DUP 0= IF HERE CODE> ! LATEST @ CODE-LATEST ! THEN  R> STATE ! R> LATEST ! R> DP !
  THROW  SWAP 18 + ! ;
\ Compile no more than one queued body on an ordinary idle turn.
\ Leave the code uncompiled on failure. Reserve room for demand compilation.
: WARM-ERROR ( a u which -- ) DROP 2DROP -460 THROW ;
: WARM-OOM ( -- ) 1 WANT-GC ! -460 THROW ;
: WARM-PICK ( -- info|0 )
  BEGIN WARM-INPUTS @ WHILE
    -1 WARM-INPUTS +! WARM-INPUTS @ 4 * WARM-HANDLERS + @
    DUP WARM-LAZY? IF EXIT THEN DROP
  REPEAT
  0 0 WARM-COUNT @ FOR
    R@ 1- 4 * WARM-PENDING + DUP @ DUP IF
      DUP 18 + @ 'FIRST @ = IF
        WARM-BODY-SIZE 2PICK OVER U< IF ROT DROP ROT DROP ELSE 2DROP THEN
      ELSE DROP 0 SWAP ! THEN
    ELSE 2DROP THEN
  NEXT DROP ?DUP IF DUP @ SWAP 0 SWAP ! ELSE 0 THEN ;
: WARM-ONE ( ticks -- )
  WARM-ENABLED @ 0= WARM-FAILED @ 8 U< 0= OR IF DROP EXIT THEN
  WANT-GC @ IF DROP EXIT THEN
  WARM-BYTES @ 60000 U< 0= CODE-END @ CODE> @ - 100000 U< OR IF DROP EXIT THEN
  TICKS WARM-LAST @ - HZ 2 / U< IF DROP EXIT THEN
  TICKS WARM-TURN-AT @ - HZ 3E8 / 10 * U< IF DROP EXIT THEN
  DUP TICKS - HZ 3E8 / 8 * < IF DROP EXIT THEN
  TICKS WARM-TURN-AT !
  WARM-PICK ?DUP 0= IF DROP EXIT THEN
  \ A large body can take two frames on an A53. Allow one extra
  \ 24 ms slice after a half-second of quiet, once per idle turn.
  DUP WARM-BODY-SIZE 4000 U< 0= IF SWAP HZ 3E8 / 18 * + SWAP THEN
  SWAP 1 OR WARM-TIMER !
  'JS-ERROR @ >R ['] WARM-ERROR 'JS-ERROR !
  'NO-MEMORY @ >R ['] WARM-OOM 'NO-MEMORY !
  CODE> @ >R
  SP-FROM @ >R RP-FROM @ >R SP@ SP-FROM ! RP@ RP-FROM !
  ['] COMPILE CATCH IF DROP 1 WARM-FAILED +! THEN
  R> RP-FROM ! R> SP-FROM !
  0 WARM-TIMER ! TICKS WARM-TURN-AT !
  CODE> @ R> - WARM-BYTES +! R> 'NO-MEMORY ! R> 'JS-ERROR ! ;
\ (its first word is in 'FIRST, see NEW-INFO)
VARIABLE EXAMPLE-ENV   VARIABLE EXAMPLE   VARIABLE EXAMPLE#   VARIABLE EXAMPLE-THIS
\ the arguments of the first call: jsarm.fth may look at them. EXAMPLE# is 0 but
\ in that call, also when COMPILE fails, so it never counts arguments of an older stack
: COMPILE-FIRST ( n -- ) \ the word of a function that was never called
  DUP 2 + 8 * JSP@ SWAP - @                               ( n f )
  DUP INFO DUP 18 + @ 'FIRST @ = IF
    OVER 18 + @ EXAMPLE-ENV !  2PICK DUP EXAMPLE# ! 8 * JSP@ SWAP - DUP EXAMPLE !
    8 - V@ %OBJ = IF ELSE DROP 0 THEN EXAMPLE-THIS !
    DUP ['] COMPILE CATCH  0 EXAMPLE# !  0 EXAMPLE-ENV !  0 EXAMPLE-THIS !  THROW
  THEN 18 + @ SWAP 10 + !  JCALL ;   ' COMPILE-FIRST 'FIRST !
