\ jsparse.fth: JavaScript source to a tree, one function at a time. See JS.md
HEX
\ --- what a node can be. Cells: 0 what, 4 a, 8 b, C c, 10 the source up to here, 14 d, 18 e, 1C the reference before ---
1 CONSTANT N-NUM        2 CONSTANT N-STR        3 CONSTANT N-ID         4 CONSTANT N-ARR        5 CONSTANT N-OBJ
6 CONSTANT N-PROP       7 CONSTANT N-FUNC       8 CONSTANT N-CLASS      9 CONSTANT N-TPL        A CONSTANT N-TAGGED
B CONSTANT N-REGEX      C CONSTANT N-GET        D CONSTANT N-AT         E CONSTANT N-PRIV       F CONSTANT N-SUPERGET
10 CONSTANT N-SUPERAT   11 CONSTANT N-CALL      12 CONSTANT N-NEW       13 CONSTANT N-SUPERCALL 14 CONSTANT N-CHAIN
15 CONSTANT N-SPREAD    16 CONSTANT N-UN        17 CONSTANT N-TYPEOF    18 CONSTANT N-DELETE    19 CONSTANT N-VOID
1A CONSTANT N-UPD       1B CONSTANT N-BIN       1C CONSTANT N-CMP       1D CONSTANT N-AND       1E CONSTANT N-OR
1F CONSTANT N-NULLISH   20 CONSTANT N-COND      21 CONSTANT N-ASSIGN    22 CONSTANT N-SEQ       23 CONSTANT N-YIELD
24 CONSTANT N-AWAIT     25 CONSTANT N-CONST     26 CONSTANT N-NOT       27 CONSTANT N-NEG       28 CONSTANT N-POS
29 CONSTANT N-INV       2A CONSTANT N-PRIVIN    2B CONSTANT N-EXPR      2C CONSTANT N-VARS      2D CONSTANT N-DECL
2E CONSTANT N-IF        2F CONSTANT N-FOR       30 CONSTANT N-WHILE     31 CONSTANT N-DO        32 CONSTANT N-FORIN
33 CONSTANT N-FOROF     34 CONSTANT N-BLOCK     35 CONSTANT N-RETURN    36 CONSTANT N-BREAK     37 CONSTANT N-CONT
38 CONSTANT N-THROW     39 CONSTANT N-TRY       3A CONSTANT N-SWITCH    3B CONSTANT N-CASE      3C CONSTANT N-LABEL
3D CONSTANT N-CLASSDECL 3E CONSTANT N-EMPTY
: NODE    ( a b c what -- node )
  20 ROOM >R  R@ !  R@ C + !  R@ 8 + !  R@ 4 + !  TOK-LAST @ R@ 10 + !  R> ;
: N1      ( a what -- node ) 0 0 ROT NODE ;
: N2      ( a b what -- node ) 0 SWAP NODE ;
: .A      4 + @ ;   : .B 8 + @ ;   : .C C + @ ;   : .D 14 + @ ;   : .E 18 + @ ;
: D!      ( x node -- node ) TUCK 14 + ! ;   : E! TUCK 18 + ! ;
: LIST    ( -- list ) 8 ROOM ;

\ --- scopes. 0 outside, 4 variables, 8 kind: 1 function 2 block 3 switch 5 script, C function, 10 how many are captured,
\ 14 local with its environment, 18 its description for functions inside, 1C functions to be made at its start (two cells) ---
\ A variable: 0 next, 4 name, 8 kind, C flags: 1 captured by a function inside, 2 may be used too early, 4 has a place,
\ 10 place, 14 from here on in the source it has its value, 18 scope
\ A function: 0 outside, 4 info, 8 scope, C references, 10 functions inside: two cells, 18 the next of them if we were here before,
\ 1C names it needs from outside: two cells, 24 the last info inside, 28 its own name or 0, 2C parameters: two cells,
\ 34 body: two cells, 3C it is read for the first time
1 CONSTANT V-VAR   2 CONSTANT V-LET   3 CONSTANT V-CONST   4 CONSTANT V-PARAM   5 CONSTANT V-FUNC   6 CONSTANT V-CLASS
7 CONSTANT V-SELF   8 CONSTANT V-CATCH   9 CONSTANT V-SPECIAL
NAME: $THIS this   NAME: $ARGUMENTS arguments   NAME: $NEWTARGET new.target   NAME: $HOME super   NAME: $ACTIVE super()
NAME: $OF of   NAME: $ASYNC async   NAME: $LET let   NAME: $STATIC static   NAME: $YIELD yield   NAME: $AWAIT await
NAME: $IMPLEMENTS implements   NAME: $INTERFACE interface   NAME: $PACKAGE package
NAME: $PRIVATE private   NAME: $PROTECTED protected   NAME: $PUBLIC public
NAME: $PROTO __proto__   NAME: $EVAL eval   NAME: $FIELDS <fields>   NAME: $TARGET target
VARIABLE SCOPE   VARIABLE FN   VARIABLE NO-IN   VARIABLE NESTED   VARIABLE CLASS-STRICT
: DEEPER  ( -- ) NESTED @ NEST# > RP@ JCTX C + @ 800 + < OR IF S" nested too deep" SYNTAX THEN 1 NESTED +! ;
: HIGHER  ( -- ) -1 NESTED +! ;
: FN-INFO ( -- info ) FN @ 4 + @ ;
: FN-FLAGS ( -- n ) FN-INFO IFLAGS ;
: FN-FLAG! ( n -- ) FN-INFO C + FLAG! ;
: IN-STRICT? ( -- f ) FN-FLAGS %STRICT AND CLASS-STRICT @ OR ;
: NEW-SCOPE ( kind -- scope ) 28 ROOM  SCOPE @ OVER !  TUCK 8 + !  FN @ OVER C + ! ;
: OPEN-SCOPE ( kind -- scope ) NEW-SCOPE DUP SCOPE ! ;
: CLOSE-SCOPE ( -- ) SCOPE @ @ SCOPE ! ;
: VAR-IN  ( name scope -- var|0 ) 4 + @ BEGIN DUP WHILE 2DUP 4 + @ = IF NIP EXIT THEN @ REPEAT NIP ;
: NEW-VAR ( name kind scope -- var )
  1C ROOM >R  DUP R@ 18 + !  DUP 4 + @ R@ !  R@ SWAP 4 + !  R@ 8 + !  R@ 4 + !  7FFFFFFF R@ 14 + !  R> ;
: FN-SCOPE ( -- scope ) SCOPE @ BEGIN DUP 8 + @ DUP 1 = SWAP 5 = OR 0= WHILE @ REPEAT ;
: TWICE   ( name -- ) S" Identifier '" A>S SWAP KEY>S CONCAT S" ' has already been declared" S+ 2 THROW-S ;
: LEXICAL? ( kind -- f ) DUP V-LET = OVER V-CONST = OR SWAP V-CLASS = OR ;
: FN-LEVEL? ( scope -- f ) 8 + @ DUP 1 = SWAP 5 = OR ;
: DECLARE-VAR-IN ( name kind -- var ) \ goes to the function; no let on the way may have the name
  SCOPE @ BEGIN                                           ( name kind scope )
    2PICK OVER VAR-IN ?DUP IF 8 + @ LEXICAL? IF 2DROP TWICE THEN THEN
  DUP FN-LEVEL? 0= WHILE @ REPEAT
  2PICK OVER VAR-IN ?DUP IF >R DROP DUP V-FUNC = IF R@ 8 + ! ELSE DROP THEN DROP R> ELSE NEW-VAR THEN ;
: DECLARE ( name kind -- var )
  DUP V-VAR = OVER V-FUNC = SCOPE @ FN-LEVEL? AND OR IF DECLARE-VAR-IN EXIT THEN
  OVER SCOPE @ VAR-IN ?DUP IF 8 + @ V-FUNC = OVER V-FUNC = AND IN-STRICT? 0= AND 0= IF DROP TWICE THEN
    DROP SCOPE @ VAR-IN EXIT THEN
  SCOPE @ NEW-VAR ;
: SPECIAL? ( name -- f )
  DUP $THIS @ = OVER $ARGUMENTS @ = OR OVER $NEWTARGET @ = OR OVER $HOME @ = OR SWAP $ACTIVE @ = OR ;
: RESOLVE ( name scope -- var|0 )
  BEGIN 2DUP VAR-IN ?DUP IF NIP NIP EXIT THEN  DUP FN-LEVEL? 0= WHILE @ REPEAT                  ( name scope )
  DUP C + @ 4 + @ IFLAGS %ARROW AND 0= IF OVER SPECIAL? IF
    OVER $NEWTARGET @ = IF %NEWT OVER C + @ 4 + @ C + FLAG! THEN  V-SPECIAL SWAP NEW-VAR EXIT THEN THEN
  2DUP C + @ 28 + @ = IF V-SELF SWAP NEW-VAR EXIT THEN  2DROP 0 ;
: ID-IN   ( name scope -- node ) 0 N-ID NODE  FN @ C + @ OVER 1C + !  DUP FN @ C + ! ;            \ a reference
: ID      ( name -- node ) SCOPE @ ID-IN ;

\ --- when a function is read: which variable is meant where ---
VARIABLE LIST0   VARIABLE LIST>   VARIABLE LIST-END        \ lists that stay: how many * 2 + 1, then the names; + 2: it has its value
: NEEDS   ( name -- ) \ from outside
  FN @ 1C + DUP @ BEGIN DUP WHILE 2PICK OVER @ = IF 2DROP DROP EXIT THEN NEXT-ONE REPEAT DROP LIST+ ;
: EARLY?  ( pos var -- f ) \ may it be used before it has its value? this, too, before super()
  DUP 8 + @ LEXICAL? IF DUP 18 + @ 8 + @ 3 = SWAP 14 + @ ROT > OR ELSE
  NIP DUP 4 + @ $THIS @ = IF 18 + @ C + @ 4 + @ IFLAGS %DERIVED AND ELSE DROP 0 THEN THEN ;
: MATCH-REFS ( -- )
  FN @ C + @ BEGIN DUP WHILE
    DUP .C 0= IF DUP .A OVER .B RESOLVE DUP IF            ( node var )
        2DUP SWAP 10 + @ SWAP EARLY? IF 2 OVER C + FLAG! 1 2PICK D! DROP THEN  OVER C + !
      ELSE DROP DUP .A NEEDS THEN THEN
  1C + @ REPEAT DROP ;
VARIABLE MC-S   VARIABLE MC-P
: NEED-FLAGS ( name info -- n ) \ 2: it is known that it has its value
  38 + @ ?DUP IF DUP @ 1 RSHIFT FOR 2DUP R@ 4 * + @ DUP -10 AND ROT = IF R> DROP NIP NIP F AND EXIT THEN DROP NEXT DROP THEN DROP 0 ;
: MATCH-CHILD ( scope pos info -- ) \ pos: where it is made, 0 for one at the start of its scope
  38 + @ ?DUP 0= IF 2DROP EXIT THEN  SWAP MC-P !  SWAP MC-S !                                     ( list )
  DUP @ 1 RSHIFT FOR  DUP R@ 4 * +  DUP @ -10 AND  DUP MC-S @ RESOLVE ?DUP IF                     ( list a name var )
      NIP  1 OVER C + FLAG!  MC-P @ SWAP EARLY? 0= 2 AND SWAP FLAG!
    ELSE DUP NEEDS FN-INFO NEED-FLAGS SWAP FLAG! THEN NEXT DROP ;
: MATCH-ALL ( -- ) MATCH-REFS  FN @ 10 + @ BEGIN DUP WHILE EACH DUP 4 + @ OVER 8 + @ ROT @ MATCH-CHILD NEXT-ONE REPEAT DROP ;
: KEEP-NEEDS ( -- list|0 )
  FN @ 1C + @ DUP 0= IF EXIT THEN  0 OVER BEGIN DUP WHILE SWAP 1+ SWAP NEXT-ONE REPEAT DROP       ( first n )
  LIST> @ OVER 1+ 4 * OVER + DUP LIST-END @ U> IF S" too much code" JS-RANGEERROR THEN LIST> !    ( first n list )
  SWAP 2* 1+ OVER !  SWAP OVER 4 + BEGIN OVER WHILE 2DUP SWAP @ SWAP !  4 + SWAP NEXT-ONE SWAP REPEAT 2DROP ;

\ --- functions inside ---
VARIABLE 'BODY                     \ ( what -- ) reads one; what: 0 (parameters) {..}, 1 => is there, 2 x =>, 3 only an expression
400 CONSTANT %SELF                  \ its name is a variable inside it
: FN-OPEN ( info -- )
  40 ROOM >R  FN @ R@ !  DUP R@ 4 + !  DUP 30 + @ R@ 18 + !
  DUP IFLAGS %SELF AND IF DUP 20 + @ R@ 28 + ! THEN DROP  R> FN !  1 OPEN-SCOPE FN @ 8 + ! ;
: NEW-CHILD ( name flags what -- info )
  NEW-INFO >R  R@ 3C + !  IN-STRICT? OR R@ C + !  R@ 20 + !  TOK-POS @ R@ 10 + !  SCRIPT @ R@ 2C + !
  FN @ 24 + @ ?DUP IF 34 + ELSE FN-INFO 30 + THEN R@ SWAP !  R> DUP FN @ 24 + ! ;
: INSIDE  ( name flags what -- info ) \ a function begins here. It is read only the first time
  FN @ 18 + @ ?DUP IF NIP NIP NIP  DUP 34 + @ FN @ 18 + !  DUP 14 + @ P ! NEXT-TOK
  ELSE
    NEW-CHILD  FN @ >R SCOPE @ >R NO-IN @ >R ARENA> @ >R  0 NO-IN !
    DUP FN-OPEN  1 FN @ 3C + !  DUP 3C + @ 'BODY @ EXECUTE  TOK-LAST @ OVER 14 + !  MATCH-ALL KEEP-NEEDS OVER 38 + !
    R> ARENA> ! R> NO-IN ! R> SCOPE ! R> FN !  THEN
  C ROOM >R  DUP R@ !  SCOPE @ R@ 4 + !  DUP 10 + @ R@ 8 + !  R> FN @ 10 + LIST+ ;
: HOISTED ( -- ) FN @ 14 + @ @ 0 SWAP 8 + ! ;              \ the last one is made at the start of its scope

\ --- expressions ---
VARIABLE 'ASSIGN   : ASSIGN  ( -- node ) 'ASSIGN @ EXECUTE ;
VARIABLE 'STATEMENT
: EXPRESSION ( -- node ) ASSIGN BEGIN P" ," TAKE? WHILE ASSIGN N-SEQ N2 REPEAT ;
: INSIDE-IT ( -- node ) NO-IN @ >R 0 NO-IN ! EXPRESSION R> NO-IN ! ;        \ in brackets of some kind
: ASSIGN-INSIDE ( -- node ) NO-IN @ >R 0 NO-IN ! ASSIGN R> NO-IN ! ;
: STR-NODE ( s -- node ) N-STR N1 ;
: TAKE-NAME ( -- atom ) \ any word, also a keyword
  TOK @ 1 = 0= IF S" a name expected" SYNTAX THEN TOKV @ NEXT-TOK ;
: STRICT-ID ( name -- )
  DUP $LET @ = OVER $STATIC @ = OR OVER $YIELD @ = OR OVER $IMPLEMENTS @ = OR OVER $INTERFACE @ = OR
  OVER $PACKAGE @ = OR OVER $PRIVATE @ = OR OVER $PROTECTED @ = OR SWAP $PUBLIC @ = OR
  IF S" a word that strict code must not use" SYNTAX THEN ;
: STRICT-BIND ( name -- )
  DUP STRICT-ID  DUP $EVAL @ = SWAP $ARGUMENTS @ = OR IF S" Unexpected eval or arguments in strict mode" SYNTAX THEN ;
: STRICT-LITERAL ( -- ) IN-STRICT? TOK-LEGACY @ 0<> AND IF S" legacy octal in strict mode" SYNTAX THEN ;
: CHECK-NAME ( -- ) \ may it be a variable?
  TOK @ 1 = 0= IF S" a name expected" SYNTAX THEN
  TOKV @ @ 10 RSHIFT FF AND IF S" a keyword is no variable" SYNTAX THEN
  IN-STRICT? IF TOKV @ STRICT-ID THEN ;
: TAKE-ID ( -- atom ) CHECK-NAME TOKV @ NEXT-TOK ;
: KEY-NODE ( -- node computed? ) \ of a property
  TOK @ 1 = IF TOKV @ NEXT-TOK STR-NODE 0 EXIT THEN
  TOK @ 3 = IF STRICT-LITERAL TOKV @ NEXT-TOK STR-NODE 0 EXIT THEN
  TOK @ 2 = IF STRICT-LITERAL TOKN V@ PRIM>S NEXT-TOK STR-NODE 0 EXIT THEN
  TOK @ 7 = IF 1 CHAR>S TOKV @ CONCAT HIDDEN NEXT-TOK STR-NODE 0 EXIT THEN
  P" [" MUST ASSIGN-INSIDE P" ]" MUST 1 ;

\ --- targets: let [a, {b = 1}] = .. The tree is the same as for an expression ---
: ?STRICT ( name -- ) \ strict code must not write to these
  IN-STRICT? IF STRICT-BIND ELSE DROP THEN ;
: BIND-NAME ( name kind -- node )
  OVER ?STRICT  OVER >R DUP >R DECLARE R> R> SWAP V-VAR = IF ID NIP ELSE SCOPE @ ROT N-ID NODE THEN 1 SWAP E! ;       \ var e in catch (e): the e of catch
: UNNAMED? ( node -- f ) \ a function or class without a name?
  DUP @ N-CLASS = IF DUP .A IF DROP 0 EXIT THEN .D ELSE DUP @ N-FUNC = IF .A ELSE DROP 0 EXIT THEN THEN  20 + @ 0= ;
: NAME-IT ( name node -- ) \ it gets that of its variable
  DUP UNNAMED? IF DUP @ N-CLASS = IF .D ELSE .A THEN 20 + ! ELSE 2DROP THEN ;
: READY   ( -- ) \ the variables declared last have their values from here on
  SCOPE @ 4 + @ BEGIN DUP IF DUP 14 + @ 7FFFFFFF = ELSE 0 THEN WHILE TOK-LAST @ OVER 14 + ! @ REPEAT DROP ;
: OR-ELSE ( target -- node ) P" =" TAKE? IF ASSIGN-INSIDE  OVER @ N-ID = IF OVER .A OVER NAME-IT THEN  0 N-ASSIGN NODE THEN ;
: 3PICK   ( a b c d -- a b c d a ) >R 2PICK R> SWAP ;
: BINDING ( kind -- node )
  DEEPER  P" [" TAKE? IF
    LIST >R BEGIN P" ]" TAKE? 0= WHILE
      P" ," TAKE? IF 0 R@ LIST+ ELSE
        P" ..." TAKE? IF DUP RECURSE N-SPREAD N1 ELSE DUP RECURSE OR-ELSE THEN R@ LIST+  P" ]" IS? 0= IF P" ," MUST THEN THEN
    REPEAT DROP R> @ N-ARR N1 HIGHER EXIT THEN
  P" {" TAKE? IF
    LIST >R BEGIN P" }" TAKE? 0= WHILE
      P" ..." TAKE? IF DUP RECURSE 0 SWAP 20 N-PROP NODE ELSE
        KEY-NODE  P" :" TAKE? IF 2PICK RECURSE ELSE       ( kind key computed )
          DUP IF S" : expected" SYNTAX THEN  OVER .A DUP @ DUP 1000000 AND 0= SWAP 10 RSHIFT FF AND OR IF S" this is no variable" SYNTAX THEN  3PICK BIND-NAME THEN
        OR-ELSE SWAP N-PROP NODE THEN  R@ LIST+
      P" }" IS? 0= IF P" ," MUST THEN
    REPEAT DROP R> @ N-OBJ N1 HIGHER EXIT THEN
  TAKE-ID SWAP BIND-NAME HIGHER ;

\ --- does ( start the parameters of an arrow function? Look for => behind its ), and remember that for all ( on the way ---
VARIABLE MEMO                      \ 1000 cells: ( place * 2 + answer ) + 2
: KNOWN   ( pos -- a ) FFF AND 4 * MEMO @ + ;
VARIABLE PRE                       \ can a regular expression come now?
VARIABLE OPEN                      \ brackets, in the arena: before, sign, place
: PUSH-OPEN ( sign -- ) C ROOM >R  OPEN @ R@ !  R@ 4 + !  TOK-POS @ R@ 8 + !  R> OPEN ! ;
: PRE-WORD? ( -- f ) KW DUP JK-RETURN = OVER JK-TYPEOF = OR OVER JK-CASE = OR OVER JK-IN = OR OVER JK-DELETE = OR OVER JK-VOID = OR
  OVER JK-THROW = OR OVER JK-NEW = OR OVER JK-ELSE = OR OVER JK-DO = OR SWAP JK-INSTANCEOF = OR ;
: LOOK-ON ( -- ) \ until the bracket is closed that is open
  0 OPEN !  1 PRE !  BEGIN
    SIGN DUP P" (" = OVER P" [" = OR OVER P" {" = OR IF PUSH-OPEN 1 PRE ! NEXT-TOK ELSE
    DUP P" )" = OVER P" ]" = OR OVER P" }" = OR IF        ( sign )
      OPEN @ DUP 4 + @ P" $" = IF 2DROP  TOK-POS @ 1+ P ! TEMPLATE-TOK TOK-TAIL @ IF OPEN @ @ OPEN ! THEN 0 PRE ! NEXT-TOK ELSE
        0 PRE !  NEXT-TOK  SWAP P" )" = IF                 ( open )
          P" =>" IS? TOK-NL @ 0= AND 1 AND  OVER 8 + @ 2* OR 2 +  OVER 8 + @ KNOWN ! THEN  @ OPEN ! THEN
      OPEN @ 0= IF EXIT THEN
    ELSE DROP
      TOK @ 0= IF EXIT THEN
      SIGN DUP P" /" = SWAP P" /=" = OR PRE @ AND IF REGEX-TOK 0 PRE ! ELSE
      TOK @ 4 = IF TOK-TAIL @ 0= IF P" $" PUSH-OPEN 1 ELSE 0 THEN PRE ! ELSE
      TOK @ 6 = IF SIGN DUP P" ++" = SWAP P" --" = OR 0= PRE ! ELSE PRE-WORD? PRE ! THEN THEN THEN  NEXT-TOK
    THEN THEN
  AGAIN ;
: ARROW?  ( -- f ) \ at a (
  TOK-POS @ DUP KNOWN @ 2 - DUP 1 RSHIFT 2PICK = IF NIP 1 AND EXIT THEN DROP
  ARENA> @ >R  LEX 40 ROOM DUP >R 40 BYTES  ['] LOOK-ON CATCH DUP JS-THROWS = 0= IF THROW ELSE DROP THEN
  OPEN @ BEGIN DUP WHILE DUP 8 + @ DUP 2* 2 + SWAP KNOWN ! @ REPEAT DROP                        \ never closed: do not look again
  R> LEX 40 BYTES  R> ARENA> !
  DUP KNOWN @ 2 - DUP 1 RSHIFT ROT = AND 1 AND ;
: AHEAD   ( xt -- f ) \ what is behind the word that is there now? xt looks at it as if it were next
  ARENA> @ >R  LEX 40 ROOM DUP >R 40 BYTES  NEXT-TOK EXECUTE  R> LEX 40 BYTES  R> ARENA> ! ;
: PEEKED  ( c -- f ) \ is this the sign behind the word that is there now? => for =
  P @ BEGIN DUP CHAR SPACE? WHILE 1+ REPEAT
  DUP CHAR DUP 2F = IF 2DROP ARENA> @ >R LEX 40 ROOM DUP >R 40 BYTES NEXT-TOK TOK-POS @ R> LEX 40 BYTES R> ARENA> ! DUP CHAR THEN
  2PICK = IF SWAP 3D = IF 1+ CHAR 3E = ELSE DROP -1 THEN ELSE 2DROP 0 THEN ;
: NAME-FAT? ( -- f ) TOK-NL @ 0= TOK @ 1 = AND KW 0= AND IF 3D PEEKED ELSE 0 THEN ;
: PAREN-FAT? ( -- f ) TOK-NL @ 0= P" (" IS? AND IF ARROW? ELSE 0 THEN ;
: FUNCTION-NEXT? ( -- f ) TOK-NL @ 0= KW JK-FUNCTION = AND ;
: KEY-NEXT? ( -- f ) TOK @ DUP 0<> SWAP 6 = 0= AND P" [" IS? OR P" *" IS? OR ;

\ --- values ---
: FUNC-NODE ( info -- node ) SCOPE @ N-FUNC N2 ;

: CHECK-FN-NAME ( info -- info ) DUP IFLAGS %STRICT AND IF DUP 20 + @ ?DUP IF STRICT-BIND THEN THEN ;
: FUNC-EXPR ( flags -- node ) \ behind the word function
  P" *" TAKE? IF %GEN OR THEN  TOK @ 1 = IF TAKE-ID SWAP %SELF OR ELSE 0 SWAP THEN  0 INSIDE DUP IFLAGS %SELF AND IF CHECK-FN-NAME THEN FUNC-NODE ;
: ARGS    ( -- list ) \ behind (
  LIST >R BEGIN P" )" TAKE? 0= WHILE
    P" ..." TAKE? IF ASSIGN-INSIDE N-SPREAD N1 ELSE ASSIGN-INSIDE THEN R@ LIST+  P" )" IS? 0= IF P" ," MUST THEN
  REPEAT R> @ ;
: ARRAY-NODE ( -- node ) \ behind [
  LIST >R BEGIN P" ]" TAKE? 0= WHILE
    P" ," TAKE? IF 0 R@ LIST+ ELSE
      P" ..." TAKE? IF ASSIGN-INSIDE N-SPREAD N1 ELSE ASSIGN-INSIDE THEN R@ LIST+  P" ]" IS? 0= IF P" ," MUST THEN THEN
  REPEAT R> @ N-ARR N1 ;
\ a property of an object or class: a key, or 0, b value, c flags
1 CONSTANT %COMPUTED   2 CONSTANT %GETTER   4 CONSTANT %SETTER   8 CONSTANT %METH   20 CONSTANT %SPREAD
40 CONSTANT %STATIC    80 CONSTANT %FIELD   100 CONSTANT %BLOCK   200 CONSTANT %DEFAULTED
: ACC?    ( flags -- where|0 ) DUP %GETTER AND IF DROP 8 ELSE %SETTER AND IF 10 ELSE 0 THEN THEN ;
: ACC-NAME ( s where -- s ) \ where: 0, 8 getter, 10 setter
  ?DUP IF 8 = IF S" get " ELSE S" set " THEN A>S SWAP CONCAT THEN ;
VARIABLE PF       \ flags of the property
VARIABLE FNF       \ and of its function
: PREFIX? ( atom -- f ) WORD? IF ['] KEY-NEXT? AHEAD ELSE 0 THEN ;
: PREFIXES ( -- )
  $GET @ PREFIX? IF NEXT-TOK %GETTER PF FLAG! THEN  $SET @ PREFIX? IF NEXT-TOK %SETTER PF FLAG! THEN
  $ASYNC @ PREFIX? IF NEXT-TOK %ASYNC FNF FLAG! THEN  P" *" TAKE? IF %GEN FNF FLAG! THEN ;
: KEY-PART ( -- key ) PF @ >R FNF @ >R KEY-NODE R> FNF ! R> OR PF ! ;
: KEY-NAME ( key -- atom|0 ) \ the name of a function that belongs to this key
  DUP @ N-STR = IF .A PF @ ACC? ACC-NAME ATOM ELSE DROP 0 THEN ;
: METHOD-NODE ( key -- key node ) DUP KEY-NAME FNF @ 0 INSIDE FUNC-NODE ;
: PROPERTY ( -- node )
  0 PF ! %METHOD FNF !
  P" ..." TAKE? IF 0 ASSIGN-INSIDE %SPREAD N-PROP NODE EXIT THEN
  PREFIXES  TOK @ 1 = KW 0= AND >R  KEY-PART                               ( key )
  P" (" IS? IF R> DROP PF @ >R METHOD-NODE R> %METH OR N-PROP NODE EXIT THEN
  P" :" TAKE? IF R> DROP PF @ >R ASSIGN-INSIDE  OVER @ N-STR = IF OVER .A OVER NAME-IT THEN  R> N-PROP NODE EXIT THEN
  R> 0= PF @ OR IF S" : expected" SYNTAX THEN
  DUP .A IN-STRICT? IF DUP STRICT-ID THEN ID  P" =" IS? IF OR-ELSE %DEFAULTED ELSE 0 THEN N-PROP NODE ;
: OBJECT-NODE ( -- node ) \ behind {
  LIST >R BEGIN P" }" TAKE? 0= WHILE PROPERTY R@ LIST+  P" }" IS? 0= IF P" ," MUST THEN REPEAT R> @ N-OBJ N1 ;
: TEMPLATE-NODE ( -- node ) \ a: texts, each one and as it was written, b: what is between
  LIST LIST >R >R BEGIN                                   ( R: exprs texts )
    TOKV @ R@ LIST+ TOK-RAW @ R@ LIST+
  TOK-TAIL @ 0= WHILE
    NEXT-TOK INSIDE-IT R> R@ SWAP >R LIST+  P" }" IS? 0= IF S" } expected" SYNTAX THEN  TOK-POS @ 1+ P ! TEMPLATE-TOK
  REPEAT NEXT-TOK R> @ R> @ N-TPL N2 ;

VARIABLE 'POSTFIX   VARIABLE CTOR   VARIABLE CFLAGS   VARIABLE #FIELDS
: SEMI    ( -- ) P" ;" TAKE? IF EXIT THEN  P" }" IS? TOK @ 0= OR TOK-NL @ OR 0= IF S" ; expected" SYNTAX THEN ;
: NOT-MEMBER? ( -- f ) P" (" IS? P" =" IS? OR P" ;" IS? OR P" }" IS? OR ;
: MEMBER  ( name -- name node|0 ) \ of a class. Its constructor goes to CTOR
  0 PF ! %METHOD %STRICT OR FNF !
  $STATIC @ WORD? IF ['] NOT-MEMBER? AHEAD 0= IF NEXT-TOK %STATIC PF !
    P" {" IS? IF 0 FNF @ 6 INSIDE FUNC-NODE 0 SWAP %STATIC %BLOCK OR N-PROP NODE EXIT THEN THEN THEN
  PREFIXES  KEY-PART                                     ( name key )
  P" (" IS? IF
    DUP @ N-STR = IF DUP .A $CONSTRUCTOR @ = PF @ 0= AND IF
      CTOR @ IF S" a class has one constructor" SYNTAX THEN  DROP DUP CFLAGS @ 0 INSIDE CTOR ! 0 EXIT THEN THEN
    PF @ >R METHOD-NODE R> %METH OR N-PROP NODE EXIT THEN
  PF @ >R  R@ %STATIC AND 0= IF 1 #FIELDS +! THEN
  P" =" TAKE? IF DUP KEY-NAME FNF @ 3 INSIDE FUNC-NODE ELSE 0 THEN
  SEMI R> %FIELD OR N-PROP NODE ;
: CLASS-NODE ( -- node ) \ behind the word class. a name, b what it extends, c members, d info of its constructor, e scope
  DEEPER CLASS-STRICT @ >R %STRICT CLASS-STRICT !  2 OPEN-SCOPE >R
  TOK @ 1 = KW 0= AND IF CHECK-NAME TOKV @ DUP STRICT-BIND NEXT-TOK DUP V-CONST DECLARE DROP READY ELSE 0 THEN                ( name )
  JK-EXTENDS KW? IF 'POSTFIX @ EXECUTE ELSE 0 THEN SWAP    ( heritage name )
  CTOR @ >R CFLAGS @ >R #FIELDS @ >R  0 CTOR ! 0 #FIELDS !  %CLASS %STRICT OR 2PICK IF %DERIVED OR THEN CFLAGS !
  P" {" MUST  LIST BEGIN P" }" TAKE? 0= WHILE             ( heritage name list )
    P" ;" TAKE? 0= IF OVER MEMBER NIP ?DUP IF OVER LIST+ THEN THEN REPEAT @
  CTOR @ 0= IF OVER CFLAGS @ 5 INSIDE CTOR ! THEN
  FN @ 3C + @ #FIELDS @ 0<> AND IF #FIELDS @ CTOR @ 28 + +!  800 CTOR @ C + FLAG! THEN
  ROT SWAP N-CLASS NODE  CTOR @ SWAP D!                   ( node )
  R> #FIELDS ! R> CFLAGS ! R> CTOR !  R> SWAP E!  CLOSE-SCOPE R> CLASS-STRICT ! HIGHER ;

40 CONSTANT N-BIG                  \ a BigInt literal: its text
: TAKE-NUM ( -- node ) STRICT-LITERAL TOKN V@ BIG-TOK @ NEXT-TOK IF N-BIG ELSE N-NUM THEN N2 ;
: CONST-NODE ( v -- node ) N-CONST N2 ;
: IS-NEXT  ( f -- f ) DUP IF NEXT-TOK THEN ;
\ --- modules (jsmods.fth): import and export are written down in a list for the linker, 4 values each:
\ 1 imported (undefined: all of it) local: an import;  2 an import of nothing;  3 local name: an export;  5: export * ;
\ 7: here begins a statement;  6 .. spec: that is where those of the statement come from. Behind 6, 3 means: export imported as name ---
3F CONSTANT N-IMPORT               \ a: what import( ) gets, or 0 for import.meta
ROOT MODULE-ROWS                   \ the list, while a module is read for the first time
NAME: $AS as   NAME: $FROM from   NAME: $META meta   NAME: $STAR *default*
: MODULE? ( -- f ) FN-INFO 3C + @ 7 = ;                   \ this function is the body of one
: IN-MODULE? ( -- f ) SCRIPT @ 8 + V@ OBJECT? ;
: ROW-V   ( atom|0 -- ) ?DUP IF S>V ELSE UNDEF THEN MODULE-ROWS @ APPEND ;
: ROW     ( kind a b spec -- ) MODULE-ROWS @ IF >R >R >R %INT MODULE-ROWS @ APPEND R> ROW-V R> ROW-V R> ROW-V ELSE 2DROP 2DROP THEN ;
: ?MODULE ( -- ) MODULE? SCOPE @ FN @ 8 + @ = AND 0= IF S" Cannot use import statement outside a module" SYNTAX THEN  7 0 0 0 ROW ;
: MODULE-NAME ( -- atom ) TOK @ 3 = IF STRICT-LITERAL TOKV @ ATOM NEXT-TOK ELSE TAKE-NAME THEN ;
: AS-NAME ( atom -- atom' ) \ behind a name in { }: as something?
  $AS @ WORD? IF DROP NEXT-TOK MODULE-NAME THEN ;
: SPEC    ( -- ) \ "where" with { type: "json" }; ;
  TOK @ 3 = 0= IF S" a module's name expected" SYNTAX THEN STRICT-LITERAL 6 0 0 TOKV @ ROW NEXT-TOK
  JK-WITH KW? IF P" {" MUST BEGIN P" }" TAKE? 0= WHILE MODULE-NAME DROP P" :" MUST TOK @ 3 = 0= IF S" a string expected" SYNTAX THEN
    STRICT-LITERAL NEXT-TOK P" }" IS? 0= IF P" ," MUST THEN REPEAT THEN SEMI ;
: FROM-SPEC ( -- ) $FROM @ WORD? 0= IF S" from expected" SYNTAX THEN NEXT-TOK SPEC ;
: IMPORTED ( name local -- ) \ a variable that cannot be written
  DUP ?STRICT DUP V-CONST DECLARE  7FFFFFFE OVER 14 + !  40 SWAP C + FLAG!  1 ROT ROT 0 ROW ;
: ID-NAME? ( atom -- atom ) DUP @ DUP 1000000 AND 0= SWAP 10 RSHIFT FF AND OR IF S" this is no variable" SYNTAX THEN ;
: IMPORT-NODE ( -- node ) \ behind import
  ?MODULE  TOK @ 3 = IF 2 0 0 0 ROW SPEC 0 N-EMPTY N1 EXIT THEN
  TOK @ 1 = IF $DEFAULT @ TAKE-ID IMPORTED  P" ," TAKE? ELSE -1 THEN IF
    P" *" TAKE? IF $AS @ WORD? 0= IF S" as expected" SYNTAX THEN NEXT-TOK 0 TAKE-ID IMPORTED ELSE
      P" {" MUST BEGIN P" }" TAKE? 0= WHILE
        MODULE-NAME $AS @ WORD? IF NEXT-TOK TAKE-ID ELSE DUP ID-NAME? THEN IMPORTED
        P" }" IS? 0= IF P" ," MUST THEN REPEAT THEN THEN
  FROM-SPEC 0 N-EMPTY N1 ;
: EXPORTS-SINCE ( var -- ) \ those declared after it
  >R FN @ 8 + @ 4 + @ BEGIN DUP R@ = 0= WHILE 3 OVER 4 + @ DUP 0 ROW @ REPEAT DROP R> DROP ;
VARIABLE 'FUNCTION-NAMED           \ ( flags name -- node )
: DEFAULT-NODE ( -- node ) \ behind export default
  KW JK-FUNCTION = $ASYNC @ WORD? IF ['] FUNCTION-NEXT? AHEAD IF NEXT-TOK -1 ELSE 0 THEN ELSE 0 THEN DUP >R OR IF
    NEXT-TOK R> IF %ASYNC ELSE 0 THEN  P" *" IS? IF NEXT-TOK %GEN OR THEN
    TOK @ 1 = IF TAKE-ID ELSE $DEFAULT @ THEN  DUP 3 SWAP $DEFAULT @ 0 ROW 'FUNCTION-NAMED @ EXECUTE EXIT THEN  R> DROP
  JK-CLASS KW? IF TOK @ 1 = KW 0= AND IF CHECK-NAME TOKV @ 3 OVER $DEFAULT @ 0 ROW V-CLASS BIND-NAME CLASS-NODE READY N-CLASSDECL N2 EXIT THEN
    $STAR @ V-CONST BIND-NAME CLASS-NODE ELSE $STAR @ V-CONST BIND-NAME ASSIGN SEMI THEN
  $DEFAULT @ OVER NAME-IT  READY  V-CONST N-DECL NODE  LIST TUCK LIST+ @ N-VARS N1  3 $STAR @ $DEFAULT @ 0 ROW ;
: EXPORT-NODE ( -- node ) \ behind export
  ?MODULE  JK-DEFAULT KW? IF DEFAULT-NODE EXIT THEN
  P" *" TAKE? IF $AS @ WORD? IF NEXT-TOK 3 0 MODULE-NAME 0 ROW ELSE 5 0 0 0 ROW THEN FROM-SPEC 0 N-EMPTY N1 EXIT THEN
  P" {" TAKE? IF BEGIN P" }" TAKE? 0= WHILE
      MODULE-NAME DUP AS-NAME 3 ROT ROT 0 ROW  P" }" IS? 0= IF P" ," MUST THEN REPEAT
    $FROM @ WORD? IF FROM-SPEC ELSE SEMI THEN 0 N-EMPTY N1 EXIT THEN
  FN @ 8 + @ 4 + @ >R  'STATEMENT @ EXECUTE  R> EXPORTS-SINCE ;
: THE-IMPORT ( k -- node ) JK-IMPORT = IF NEXT-TOK IMPORT-NODE ELSE NEXT-TOK EXPORT-NODE THEN ;
: MODULE-CELL ( name -- a marks -1 | 0 ) \ for the code generator: an import or export of this module
  IN-MODULE? 0= IF DROP 0 EXIT THEN  SCRIPT @ 8 + V@ DROP OWN 0= IF 0 EXIT THEN
  DROP V@ %INT = 0= IF DROP 0 EXIT THEN  DUP -8 AND DUP CONST-CELL? 0= IF 2DROP 0 EXIT THEN
  SWAP 4 AND  OVER 4 + @ %HOLE = 2 AND OR -1 ;
: CELL-VAR? ( var -- f ) \ one of those? Then it has its place
  MODULE? 0= IF DROP 0 EXIT THEN  DUP 18 + @ FN @ 8 + @ = 0= IF DROP 0 EXIT THEN
  DUP 4 + @ SCRIPT @ 8 + V@ DROP OWN 0= IF DROP 0 EXIT THEN  DROP                  ( var a )
  OVER C + DUP @ -2 AND 24 OR SWAP !  DUP V@ DROP -8 AND 2PICK 10 + !
  OVER 8 + @ DUP LEXICAL? 0= IF DROP DUP V@ DROP -8 AND DUP 4 + @ %HOLE = IF UNDEF ROT V! ELSE DROP THEN ELSE
    V-CONST = IF DUP @ 4 OR OVER ! THEN THEN  2DROP -1 ;
: KW-VALUE ( k -- node ) \ begins with a keyword
  NEXT-TOK
  DUP JK-FUNCTION = IF DROP 0 FUNC-EXPR EXIT THEN   DUP JK-THIS = IF DROP $THIS @ ID EXIT THEN
  DUP JK-NULL = IF DROP NULL CONST-NODE EXIT THEN   DUP JK-TRUE = IF DROP TRUE CONST-NODE EXIT THEN
  DUP JK-FALSE = IF DROP FALSE CONST-NODE EXIT THEN   DUP JK-CLASS = IF DROP CLASS-NODE EXIT THEN
  DUP JK-IMPORT = IF DROP
    P" (" TAKE? IF ASSIGN-INSIDE P" ," TAKE? IF P" )" IS? 0= IF ASSIGN-INSIDE DROP P" ," TAKE? DROP THEN THEN P" )" MUST N-IMPORT N1 EXIT THEN
    P" ." MUST $META @ WORD? IN-MODULE? AND 0= IF S" Cannot use 'import.meta' outside a module" SYNTAX THEN NEXT-TOK 0 N-IMPORT N1 EXIT THEN
  DUP JK-EXPORT = IF S" this word is not expected here" SYNTAX THEN
  JK-SUPER = IF
    P" (" TAKE? IF ARGS >R  $THIS @ ID $ACTIVE @ ID $NEWTARGET @ ID N-SEQ N2 R> ROT ROT N-SUPERCALL NODE EXIT THEN        ( a: args, b: this, c: the two )
    P" ." TAKE? IF TAKE-NAME STR-NODE ELSE P" [" MUST INSIDE-IT P" ]" MUST THEN  $THIS @ ID $HOME @ ID N-SUPERAT NODE EXIT THEN
  S" this word is not expected here" SYNTAX ;
: PRIVATE ( atom -- atom ) 1 CHAR>S SWAP CONCAT HIDDEN ;
: PRIMARY ( -- node )
  KW ?DUP IF KW-VALUE EXIT THEN
  TOK @ 1 = IF
    $ASYNC @ WORD? IF ['] FUNCTION-NEXT? AHEAD IF NEXT-TOK NEXT-TOK %ASYNC FUNC-EXPR EXIT THEN THEN
    CHECK-NAME TOKV @ ID NEXT-TOK EXIT THEN
  TOK @ 2 = IF TAKE-NUM EXIT THEN   TOK @ 3 = IF STRICT-LITERAL TOKV @ STR-NODE NEXT-TOK EXIT THEN   TOK @ 4 = IF TEMPLATE-NODE EXIT THEN
  TOK @ 7 = IF TOKV @ PRIVATE STR-NODE NEXT-TOK KW JK-IN = 0= IF S" a private name stands before in" SYNTAX THEN EXIT THEN
  P" (" TAKE? IF INSIDE-IT P" )" MUST EXIT THEN   P" [" TAKE? IF ARRAY-NODE EXIT THEN   P" {" TAKE? IF OBJECT-NODE EXIT THEN
  P" /" IS? P" /=" IS? OR IF REGEX-TOK TOKV @ TOK-RAW @ NEXT-TOK N-REGEX N2 EXIT THEN
  TOK @ IF S" this is not expected here" ELSE S" the script ends too early" THEN SYNTAX ;
: DOT-NAME ( node -- node ) \ behind the point
  TOK @ 7 = IF TOKV @ PRIVATE NEXT-TOK ELSE TAKE-NAME THEN N-GET N2 ;
: ARGUMENTS-ID? ( node -- f )
  DUP @ N-ID = IF .A $ARGUMENTS @ = ELSE DROP 0 THEN ;
: ARGUMENT-INDEX ( node -- i+1 | 0 )
  DUP @ N-NUM = IF 4 + V@ %INT = IF DUP 4 U< IF 1+ EXIT THEN THEN THEN DROP 0 ;
\ Record a possible read on the identifier it uses. Property references
\ used as a call receiver or assignment target need the actual object.
: INDEX-NODE ( object key -- node )
  N-AT N2 DUP .A ARGUMENTS-ID? IF DUP .B ARGUMENT-INDEX OVER .A E! DROP THEN ;
: AS-REFERENCE ( node -- node )
  DUP @ N-AT = IF DUP .A DUP ARGUMENTS-ID? IF 0 SWAP E! THEN DROP THEN ;
: TAILS   ( node calls? -- node ) \ .name [key] (arguments) `template`
  >R 0 >R BEGIN                                           ( node  R: calls? optional )
    P" ." TAKE? IF DOT-NAME -1 ELSE
    P" [" TAKE? IF INSIDE-IT P" ]" MUST INDEX-NODE -1 ELSE
    TOK @ 4 = IF AS-REFERENCE TEMPLATE-NODE N-TAGGED N2 -1 ELSE
    R> R@ SWAP >R 0= IF 0 ELSE
      P" (" TAKE? IF AS-REFERENCE ARGS N-CALL N2 -1 ELSE
      P" ?." TAKE? IF R> DROP 1 >R
        P" (" TAKE? IF AS-REFERENCE ARGS N-CALL N2 ELSE P" [" TAKE? IF INSIDE-IT P" ]" MUST N-AT N2 ELSE DOT-NAME THEN THEN 1 SWAP E! -1
      ELSE 0 THEN THEN THEN THEN THEN THEN
  0= UNTIL R> IF N-CHAIN N1 THEN R> DROP ;
: NEW-NODE ( -- node ) \ behind new
  DEEPER  P" ." TAKE? IF
    FN @ BEGIN DUP 4 + @ IFLAGS %ARROW AND WHILE @ REPEAT 4 + @ 3C + @ 4 = $TARGET @ WORD? 0= OR IF S" new.target is not expected here" SYNTAX THEN
    NEXT-TOK $NEWTARGET @ ID ELSE
    JK-NEW KW? IF RECURSE ELSE PRIMARY THEN 0 TAILS  P" (" TAKE? IF ARGS ELSE 0 THEN N-NEW N2 THEN HIGHER ;
: POSTFIX ( -- node ) JK-NEW KW? IF NEW-NODE ELSE PRIMARY THEN -1 TAILS ;   ' POSTFIX 'POSTFIX !

\ --- operators ---
: SIMPLE? ( node -- f ) AS-REFERENCE DUP @ N-ID = IF DUP .A ?STRICT THEN  @ DUP N-ID = OVER N-GET = OR OVER N-AT = OR SWAP N-SUPERAT = OR ;
: TARGET? ( node -- f ) \ can it be assigned to? Patterns too
  DEEPER DUP SIMPLE? IF DROP -1 ELSE
    DUP @ N-ASSIGN = IF DUP .C IF DROP 0 ELSE .A RECURSE THEN ELSE  DUP @ N-SPREAD = IF .A RECURSE ELSE
    DUP @ N-ARR = IF .A BEGIN DUP WHILE EACH ?DUP IF RECURSE 0= IF DROP HIGHER 0 EXIT THEN THEN NEXT-ONE REPEAT DROP -1 ELSE
    DUP @ N-OBJ = IF .A BEGIN DUP WHILE EACH DUP .C %GETTER %SETTER OR %METH OR AND IF 2DROP HIGHER 0 EXIT THEN
      .B RECURSE 0= IF DROP HIGHER 0 EXIT THEN NEXT-ONE REPEAT DROP -1 ELSE DROP 0 THEN THEN THEN THEN THEN  HIGHER ;
: MUST-BE-SIMPLE ( node -- node ) DUP SIMPLE? 0= IF S" Invalid left-hand side in assignment" SYNTAX THEN ;
: UNQUALIFIED? ( node -- f ) DUP @ N-ID = IF .A DUP $THIS @ <> SWAP $NEWTARGET @ <> AND ELSE DROP 0 THEN ;
: UNARY   ( -- node )
  DEEPER
  SIGN DUP P" !" = IF DROP N-NOT ELSE DUP P" -" = IF DROP N-NEG ELSE DUP P" +" = IF DROP N-POS ELSE DUP P" ~" = IF DROP N-INV ELSE
    P" ++" = IF NEXT-TOK RECURSE MUST-BE-SIMPLE 1 1 N-UPD NODE HIGHER EXIT THEN
    P" --" IS? IF NEXT-TOK RECURSE MUST-BE-SIMPLE -1 1 N-UPD NODE HIGHER EXIT THEN
    KW DUP JK-TYPEOF = IF DROP N-TYPEOF ELSE DUP JK-VOID = IF DROP N-VOID ELSE JK-DELETE = IF N-DELETE ELSE
      $AWAIT @ WORD? FN-FLAGS %ASYNC AND AND IF N-AWAIT ELSE 0 THEN THEN THEN THEN THEN THEN THEN THEN
  ?DUP IF >R NEXT-TOK RECURSE
    R@ N-DELETE = OVER UNQUALIFIED? AND IN-STRICT? AND IF S" Delete of an unqualified identifier in strict mode." SYNTAX THEN
    R@ N-DELETE = IF AS-REFERENCE THEN
    R@ N-NEG = OVER @ N-NUM = AND IF R> DROP DUP 4 + V@ V>F FNEG F>V 2PICK 4 + V! ELSE R> N1 THEN HIGHER EXIT THEN
  POSTFIX  TOK-NL @ 0= IF
    P" ++" TAKE? IF MUST-BE-SIMPLE 1 0 N-UPD NODE ELSE P" --" TAKE? IF MUST-BE-SIMPLE -1 0 N-UPD NODE THEN THEN THEN HIGHER ;
: OP,     ( strength node which "sign" -- ) 8 LSHIFT OR 8 LSHIFT OR  PARSE-NAME PACKED , , ;
: IN-TABLE ( sign table -- n|0 ) BEGIN DUP @ WHILE 2DUP @ = IF NIP 4 + @ EXIT THEN 8 + REPEAT 2DROP 0 ;
CREATE BINARIES
1 N-NULLISH 0 OP, ??   2 N-OR 0 OP, ||   3 N-AND 0 OP, &&   4 N-BIN 6 OP, |   5 N-BIN 7 OP, ^   6 N-BIN 5 OP, &
7 N-CMP 12 OP, ==   7 N-CMP 14 OP, !=   7 N-CMP 11 OP, ===   7 N-CMP 13 OP, !==
8 N-CMP D OP, <   8 N-CMP E OP, >   8 N-CMP F OP, <=   8 N-CMP 10 OP, >=
9 N-BIN 8 OP, <<   9 N-BIN 9 OP, >>   9 N-BIN A OP, >>>   A N-BIN 0 OP, +   A N-BIN 1 OP, -
B N-BIN 2 OP, *   B N-BIN 3 OP, /   B N-BIN 4 OP, %   C N-BIN B OP, **   0 ,
CREATE ASSIGNMENTS       \ which: a binary operator + 1, or 20 and more
1 0 0 OP, =   1 0 1 OP, +=   1 0 2 OP, -=   1 0 3 OP, *=   1 0 4 OP, /=   1 0 5 OP, %=   1 0 6 OP, &=   1 0 7 OP, |=   1 0 8 OP, ^=
1 0 9 OP, <<=   1 0 A OP, >>=   1 0 B OP, >>>=   1 0 C OP, **=   1 N-AND 20 OP, &&=   1 N-OR 20 OP, ||=   1 N-NULLISH 20 OP, ??=   0 ,
: STRENGTH ( n -- n ) FF AND ;   : OP-NODE ( n -- what ) 8 RSHIFT FF AND ;   : OP-WHICH ( n -- op ) 10 RSHIFT ;
: BINARY-OP ( -- n|0 )
  SIGN ?DUP IF BINARIES IN-TABLE EXIT THEN  KW DUP JK-INSTANCEOF = IF DROP 8 N-CMP 8 LSHIFT OR 150000 OR EXIT THEN
  JK-IN = NO-IN @ 0= AND IF 8 N-CMP 8 LSHIFT OR 160000 OR ELSE 0 THEN ;
: BINARY  ( strength -- node ) \ with operators that bind at least so
  UNARY BEGIN BINARY-OP DUP IF DUP STRENGTH 3PICK < 0= ELSE 0 THEN WHILE                          ( strength left n )
    NEXT-TOK  DUP STRENGTH DUP C = 0= IF 1+ THEN DEEPER RECURSE HIGHER  SWAP  DUP OP-WHICH SWAP OP-NODE NODE
  REPEAT DROP NIP ;
: CONDITIONAL ( -- node )
  1 BINARY  P" ?" TAKE? IF ASSIGN-INSIDE P" :" MUST ASSIGN N-COND NODE THEN ;
: YIELD-NODE ( -- node ) \ behind yield
  P" *" TAKE? IF ASSIGN 1 N-YIELD N2 EXIT THEN
  TOK-NL @ P" )" IS? OR P" ]" IS? OR P" }" IS? OR P" ," IS? OR P" ;" IS? OR P" :" IS? OR TOK @ 0= OR IF 0 ELSE ASSIGN THEN 0 N-YIELD N2 ;
: COUNT-THIS ( target -- ) \ this.x = .. : a place in the object
  DUP @ N-GET = IF .A DUP @ N-ID = SWAP .A $THIS @ = AND FN @ 3C + @ AND IF 1 FN-INFO 28 + +! THEN ELSE DROP THEN ;
: ASSIGN1 ( -- node )
  TOK @ 1 = KW 0= AND IF
    3D PEEKED IF 0 %ARROW 2 INSIDE FUNC-NODE EXIT THEN
    $ASYNC @ WORD? IF
      ['] NAME-FAT? AHEAD IF NEXT-TOK 0 %ARROW %ASYNC OR 2 INSIDE FUNC-NODE EXIT THEN
      ['] PAREN-FAT? AHEAD IF NEXT-TOK 0 %ARROW %ASYNC OR 1 INSIDE FUNC-NODE EXIT THEN THEN
    $YIELD @ WORD? FN-FLAGS %GEN AND AND MODULE? 0= AND IF NEXT-TOK YIELD-NODE EXIT THEN THEN
  P" (" IS? IF ARROW? IF 0 %ARROW 1 INSIDE FUNC-NODE EXIT THEN THEN
  CONDITIONAL  SIGN ASSIGNMENTS IN-TABLE ?DUP IF          ( target n )
    OVER DUP 2PICK 10000 U< IF TARGET? ELSE SIMPLE? THEN 0= IF S" Invalid left-hand side in assignment" SYNTAX THEN DROP
    NEXT-TOK ASSIGN                                       ( target n value )
    2PICK @ N-ID = IF 2PICK .A OVER NAME-IT THEN  2PICK COUNT-THIS
    SWAP 8 RSHIFT N-ASSIGN NODE THEN ;
: ASSIGN2 DEEPER ASSIGN1 HIGHER ;   ' ASSIGN2 'ASSIGN !

\ --- statements ---
: STATEMENT ( -- node ) 'STATEMENT @ EXECUTE ;
: STRICT-CLAUSE ( -- node )
  IN-STRICT? IF KW JK-FUNCTION = $ASYNC @ WORD? IF ['] FUNCTION-NEXT? AHEAD OR THEN
    IF S" function declaration in a statement" SYNTAX THEN THEN STATEMENT ;
: STATEMENTS ( -- list ) \ up to } or the end
  LIST >R BEGIN P" }" IS? TOK @ 0= OR 0= WHILE STATEMENT R@ LIST+ REPEAT R> @ ;
: BLOCK-NODE ( -- node ) \ from { to }
  P" {" MUST  2 OPEN-SCOPE  STATEMENTS N-BLOCK N1 E!  CLOSE-SCOPE  P" }" MUST ;
: LET-NEXT? ( -- f ) TOK @ 1 = KW DUP 0= SWAP JK-IN = 0= AND AND P" [" IS? OR P" {" IS? OR ;
: DECL-KIND ( -- kind|0 ) \ takes the word that begins a declaration
  JK-VAR KW? IF V-VAR EXIT THEN  JK-CONST KW? IF V-CONST EXIT THEN
  $LET @ WORD? IF ['] LET-NEXT? AHEAD IF NEXT-TOK V-LET EXIT THEN THEN 0 ;
: DECLARATORS ( kind target|0 -- list )
  LIST >R BEGIN                                           ( kind target )
    ?DUP 0= IF DUP BINDING THEN
    P" =" TAKE? IF ASSIGN OVER @ N-ID = IF OVER .A OVER NAME-IT THEN ELSE
      DUP @ N-ID = 0= 2PICK V-CONST = OR IF S" Missing initializer in declaration" SYNTAX THEN 0 THEN
    2PICK N-DECL NODE R@ LIST+  READY  0 P" ," TAKE? 0= UNTIL 2DROP R> @ ;
: IN-OR-OF ( -- what|0 ) JK-IN KW? IF N-FORIN EXIT THEN  $OF @ WORD? IF NEXT-TOK N-FOROF ELSE 0 THEN ;
: EACH-LOOP ( target what -- node ) \ behind in or of. What it runs over does not see the new variables
  SCOPE @ SWAP >R  DUP @ SCOPE !  INSIDE-IT SWAP SCOPE !  P" )" MUST READY  STRICT-CLAUSE R> NODE ;
: FOR-HEAD ( -- node -1 | init 0 )
  DECL-KIND ?DUP IF
    DUP BINDING IN-OR-OF ?DUP IF >R SWAP 0 SWAP N-DECL NODE R> EACH-LOOP -1 EXIT THEN
    1 NO-IN ! DECLARATORS 0 NO-IN ! N-VARS N1 0 EXIT THEN
  P" ;" IS? IF 0 0 EXIT THEN
  1 NO-IN ! EXPRESSION 0 NO-IN !  IN-OR-OF ?DUP IF
    OVER TARGET? 0= IF S" Invalid left-hand side in for-loop" SYNTAX THEN  EACH-LOOP -1 ELSE N-EXPR N1 0 THEN ;
: FOR-NODE ( -- node ) \ a first b test c step d body e scope; for each: a target b object c body
  2 OPEN-SCOPE >R  $AWAIT @ WORD? FN-FLAGS %ASYNC AND AND IF NEXT-TOK P" (" MUST FOR-HEAD IF DUP @ N-FOROF = IF -1 SWAP D! R> SWAP E! CLOSE-SCOPE EXIT THEN THEN
    S" for await needs of" SYNTAX THEN
  P" (" MUST FOR-HEAD 0= IF              ( init )
    P" ;" MUST  P" ;" IS? IF 0 ELSE EXPRESSION THEN  P" ;" MUST  P" )" IS? IF 0 ELSE EXPRESSION THEN  P" )" MUST
    STRICT-CLAUSE >R N-FOR NODE R> SWAP D! THEN  R> SWAP E! CLOSE-SCOPE ;
: IN-BRACKETS ( -- node ) P" (" MUST EXPRESSION P" )" MUST ;
: TRY-NODE ( -- node ) \ a block b parameter c its block d finally e scope
  BLOCK-NODE  JK-CATCH KW? IF
    2 OPEN-SCOPE >R  P" (" TAKE? IF V-CATCH BINDING P" )" MUST ELSE 0 THEN  BLOCK-NODE R> CLOSE-SCOPE ELSE 0 0 0 THEN
  JK-FINALLY KW? IF BLOCK-NODE ELSE 0 THEN                 ( a b c scope d )
  2PICK OVER OR 0= IF S" catch or finally expected" SYNTAX THEN
  >R >R N-TRY NODE R> SWAP E! R> SWAP D! ;
: SWITCH-NODE ( -- node ) \ a value b list of cases c scope
  IN-BRACKETS  3 OPEN-SCOPE >R  P" {" MUST  LIST BEGIN P" }" TAKE? 0= WHILE
    JK-CASE KW? IF EXPRESSION ELSE JK-DEFAULT KW? 0= IF S" case expected" SYNTAX THEN 0
      OVER @ BEGIN DUP WHILE EACH .A 0= IF S" More than one default clause in switch statement" SYNTAX THEN NEXT-ONE REPEAT DROP THEN  P" :" MUST
    LIST BEGIN KW JK-CASE = KW JK-DEFAULT = OR P" }" IS? OR TOK @ 0= OR 0= WHILE STATEMENT OVER LIST+ REPEAT @
    N-CASE N2 OVER LIST+ REPEAT @  R> N-SWITCH NODE  CLOSE-SCOPE ;
: OUTSIDE-TOO ( name -- node ) \ a function in a block is a var of the function around it, too, from here on, if no let is in the way
  IN-STRICT? SCOPE @ FN-LEVEL? OR IF DROP 0 N-EMPTY N1 EXIT THEN
  SCOPE @ BEGIN @ DUP FN-LEVEL? 0= WHILE                  ( name scope )
    2DUP VAR-IN ?DUP IF 8 + @ LEXICAL? IF 2DROP 0 N-EMPTY N1 EXIT THEN THEN REPEAT
  2DUP VAR-IN ?DUP IF 8 + @ DUP LEXICAL? SWAP V-PARAM = OR IF 2DROP 0 N-EMPTY N1 EXIT THEN ELSE 2DUP V-VAR SWAP NEW-VAR DROP THEN
  OVER ID >R ID-IN R> V-VAR N-DECL NODE LIST TUCK LIST+ @ N-VARS N1 ;
: FUNCTION-NODE ( flags -- node ) \ behind function: a declaration. Its scope makes it at its start
  P" *" TAKE? IF %GEN OR THEN  TAKE-ID 'FUNCTION-NAMED @ EXECUTE ;
: FUNCTION-NAMED ( flags name -- node )
  DUP ?STRICT SWAP OVER V-FUNC DECLARE >R  OVER SWAP DUP >R 0 INSIDE CHECK-FN-NAME HOISTED FUNC-NODE        ( name func )
  R> R> SWAP >R >R  OVER SCOPE @ R> N-ID NODE 1 SWAP E!  SWAP V-FUNC N-DECL NODE  SCOPE @ 1C + LIST+                      ( name )
  R> %GEN %ASYNC OR AND IF DROP 0 N-EMPTY N1 ELSE OUTSIDE-TOO THEN ;   ' FUNCTION-NAMED 'FUNCTION-NAMED !
: LABEL?  ( -- label|0 ) TOK @ 1 = TOK-NL @ 0= AND KW 0= AND IF TAKE-ID ELSE 0 THEN ;
: CLAUSE  ( -- node ) \ of if. A function there is as if it stood in a block
  KW JK-FUNCTION = IN-STRICT? 0= AND IF 2 OPEN-SCOPE STATEMENT LIST TUCK LIST+ @ N-BLOCK N1 E! CLOSE-SCOPE ELSE STRICT-CLAUSE THEN ;
: KW-STATEMENT ( k -- node -1 | k 0 )
  DUP JK-IF = IF DROP NEXT-TOK IN-BRACKETS CLAUSE JK-ELSE KW? IF CLAUSE ELSE 0 THEN N-IF NODE -1 EXIT THEN
  DUP JK-FOR = IF DROP NEXT-TOK FOR-NODE -1 EXIT THEN
  DUP JK-RETURN = IF DROP FN @ 8 + @ 8 + @ 5 = MODULE? OR IF S" Illegal return statement" SYNTAX THEN NEXT-TOK
    P" ;" IS? P" }" IS? OR TOK-NL @ OR TOK @ 0= OR IF 0 ELSE EXPRESSION THEN SEMI N-RETURN N1 -1 EXIT THEN
  DUP JK-VAR = OVER JK-CONST = OR IF DROP DECL-KIND 0 DECLARATORS SEMI N-VARS N1 -1 EXIT THEN
  DUP JK-WHILE = IF DROP NEXT-TOK IN-BRACKETS STRICT-CLAUSE N-WHILE N2 -1 EXIT THEN
  DUP JK-DO = IF DROP NEXT-TOK STRICT-CLAUSE JK-WHILE KW? 0= IF S" while expected" SYNTAX THEN IN-BRACKETS P" ;" TAKE? DROP N-DO N2 -1 EXIT THEN
  DUP JK-BREAK = IF DROP NEXT-TOK LABEL? SEMI N-BREAK N1 -1 EXIT THEN
  DUP JK-CONTINUE = IF DROP NEXT-TOK LABEL? SEMI N-CONT N1 -1 EXIT THEN
  DUP JK-THROW = IF DROP NEXT-TOK TOK-NL @ IF S" Illegal newline after throw" SYNTAX THEN EXPRESSION SEMI N-THROW N1 -1 EXIT THEN
  DUP JK-TRY = IF DROP NEXT-TOK TRY-NODE -1 EXIT THEN
  DUP JK-SWITCH = IF DROP NEXT-TOK SWITCH-NODE -1 EXIT THEN
  DUP JK-FUNCTION = IF DROP NEXT-TOK 0 FUNCTION-NODE -1 EXIT THEN
  DUP JK-CLASS = IF DROP NEXT-TOK CHECK-NAME TOKV @ V-CLASS BIND-NAME CLASS-NODE READY N-CLASSDECL N2 -1 EXIT THEN
  DUP JK-DEBUGGER = IF DROP NEXT-TOK SEMI 0 N-EMPTY N1 -1 EXIT THEN
  DUP JK-IMPORT = IF 28 PEEKED 2E PEEKED OR IF 0 EXIT THEN THEN
  DUP JK-IMPORT = OVER JK-EXPORT = OR IF THE-IMPORT -1 EXIT THEN
  DUP JK-WITH = IF S" with is not supported" SYNTAX THEN  0 ;
: STATEMENT1 ( -- node )
  P" {" IS? IF BLOCK-NODE EXIT THEN  P" ;" TAKE? IF 0 N-EMPTY N1 EXIT THEN
  KW ?DUP IF KW-STATEMENT IF EXIT THEN DROP ELSE TOK @ 1 = IF
    $LET @ WORD? IF DECL-KIND ?DUP IF 0 DECLARATORS SEMI N-VARS N1 EXIT THEN THEN
    $ASYNC @ WORD? IF ['] FUNCTION-NEXT? AHEAD IF NEXT-TOK NEXT-TOK %ASYNC FUNCTION-NODE EXIT THEN THEN
    3A PEEKED IF TAKE-ID NEXT-TOK STRICT-CLAUSE N-LABEL N2 EXIT THEN THEN THEN
  EXPRESSION SEMI N-EXPR N1 ;
: STATEMENT2 WARM-CHECK DEEPER STATEMENT1 HIGHER ;   ' STATEMENT2 'STATEMENT !

\ --- a function: parameters and body ---
: DIRECTIVE-END? ( -- f )
  TOK @ 0= P" }" IS? OR P" ;" IS? OR IF -1 EXIT THEN
  TOK-NL @ 0= IF 0 EXIT THEN
  TOK @ 4 = BINARY-OP 0<> OR SIGN ASSIGNMENTS IN-TABLE 0<> OR
  P" (" IS? OR P" [" IS? OR P" ." IS? OR P" ?." IS? OR P" ?" IS? OR P" ," IS? OR 0= ;
: SCAN-DIRS ( -- f ) 0 BEGIN TOK @ 3 = WHILE
    TOK-ESC @ 0= TOKV @ S" use strict" A>S SAME-TEXT? AND NEXT-TOK
    DIRECTIVE-END? 0= IF DROP EXIT THEN OR P" ;" TAKE? DROP
  REPEAT ;
: DIRECTIVES ( -- )
  TOK @ 3 = IF ARENA> @ >R LEX 40 ROOM DUP >R 40 BYTES SCAN-DIRS R> LEX 40 BYTES R> ARENA> ! IF
    %STRICT FN-FLAG!  FN @ 2C + @ BEGIN DUP WHILE EACH @ N-ID <> IF S" use strict with non-simple parameters" SYNTAX THEN NEXT-ONE REPEAT DROP
  THEN THEN
  IN-STRICT? IF SCOPE @ 4 + @ BEGIN DUP WHILE DUP 8 + @ V-PARAM = IF DUP 4 + @ STRICT-BIND THEN @ REPEAT DROP THEN ;
: PARAMETER ( node -- ) FN @ 2C + LIST+ ;
: PARAMS  ( -- ) \ behind (. length counts up to the first one with a value of its own
  0 BEGIN P" )" TAKE? 0= WHILE
    P" ..." TAKE? IF V-PARAM BINDING N-SPREAD N1 PARAMETER P" )" IS? 0= IF S" the rest is the last parameter" SYNTAX THEN 1 OR ELSE
      V-PARAM BINDING OR-ELSE DUP @ N-ASSIGN = IF SWAP 1 OR SWAP THEN PARAMETER  DUP 0= IF 1 FN-INFO 24 + +! THEN
      P" )" IS? 0= IF P" ," MUST THEN THEN
  REPEAT DROP ;
: PIECE   ( list -- node ) \ try { these } finally { }: a word of its own
  2 NEW-SCOPE >R N-BLOCK N1 R> SWAP E!  0 0 N-TRY NODE  0 N-EMPTY N1 SWAP D! ;
: GROUPS  ( pair -- pair' ) \ each 40 of them become one piece
  LIST SWAP BEGIN DUP WHILE
    DUP 3F FOR DUP 4 + @ ?DUP IF NIP THEN NEXT           ( out first last )
    DUP 4 + @ 0 ROT 4 + !  SWAP PIECE 2PICK LIST+  REPEAT DROP @ ;
: HOW-MANY ( pair -- n ) 0 SWAP BEGIN ?DUP WHILE SWAP 1+ SWAP 4 + @ REPEAT ;
: MAX-STMT ( list -- n )
  0 FN-INFO 10 + @ ROT BEGIN DUP WHILE
    DUP @ 10 + @ SWAP >R DUP ROT - >R SWAP R> MAX SWAP R> NEXT-ONE
  REPEAT 2DROP ;
: CHUNKS  ( list -- list' ) \ a body with much code in it goes to more words than one: a word has room for 40000 bytes
  DUP 0= IF EXIT THEN  DUP 4 + @ 0= IF EXIT THEN
  TOK-LAST @ FN-INFO 10 + @ - DUP 4000 < IF DROP EXIT THEN
  OVER MAX-STMT - 2000 < IF EXIT THEN
  LIST SWAP FN-INFO 10 + @ SWAP                           ( out base pair )
  BEGIN DUP WHILE                                         \ pieces of about 2 KB of source: 24 KB of code at most
    DUP >R  BEGIN DUP 4 + @ DUP IF @ 10 + @ 2PICK - 800 < THEN WHILE NEXT-ONE REPEAT                      ( out base last )
    DUP @ 10 + @ ROT DROP SWAP  DUP NEXT-ONE SWAP 0 SWAP 4 + !  R> PIECE 3PICK LIST+                      ( out base' next )
  REPEAT 2DROP @  BEGIN DUP HOW-MANY 40 > WHILE GROUPS REPEAT ;
: ALL-OF  ( list -- ) CHUNKS FN @ 34 + ! ;
: ONE     ( node -- ) FN @ 34 + LIST+ ;
: BLOCK-BODY ( -- )
  P" {" MUST DIRECTIVES STATEMENTS ALL-OF P" }" MUST
  FN-INFO 3C + @ 3 U< FN-FLAGS %GEN %ASYNC OR %CLASS OR AND 0= AND IF
    FN @ 2C + @ FN @ 34 + @ OR 0= IF %EMPTY-BODY FN-FLAG! THEN
  THEN ;
: ARROW-BODY ( -- ) P" {" IS? IF BLOCK-BODY ELSE ASSIGN N-RETURN N1 ONE THEN ;
: BODY    ( what -- )
  0 FN-INFO 24 + !
  DUP 0= IF DROP P" (" MUST PARAMS BLOCK-BODY EXIT THEN
  DUP 1 = IF DROP P" (" MUST PARAMS P" =>" MUST ARROW-BODY EXIT THEN
  DUP 2 = IF DROP TAKE-ID V-PARAM BIND-NAME PARAMETER 1 FN-INFO 24 + ! P" =>" MUST ARROW-BODY EXIT THEN
  DUP 3 = IF DROP ASSIGN FN-INFO 20 + @ ?DUP IF OVER NAME-IT THEN N-RETURN N1 ONE EXIT THEN
  DUP 4 = OVER 7 = OR IF DROP DIRECTIVES STATEMENTS ALL-OF TOK @ IF S" this is not expected here" SYNTAX THEN EXIT THEN
  6 = IF BLOCK-BODY THEN ;   ' BODY 'BODY !
: READ-FUNCTION ( info -- ) \ makes FN, with tree and scopes, for the code generator
  ARENA @ ARENA> !  0 FN ! 0 SCOPE ! 0 NO-IN ! 0 NESTED ! 0 CLASS-STRICT !  MEMO @ 4000 JS-ZERO
  DUP 2C + @ DUP SCRIPT ! @ SOURCE!
  DUP 10 + @ P !  DUP FN-OPEN  DUP 3C + @ 4 = IF 5 SCOPE @ 8 + !  1 FN @ 3C + ! THEN
  DUP 3C + @ 7 = IF DUP 30 + @ 0= FN @ 3C + ! THEN
  NEXT-TOK  3C + @ BODY  MATCH-ALL ;
: NEW-SCRIPT ( s -- info ) \ a function that runs this text
  FLAT S>V NEW-CONST  UNDEF NEW-CONST DROP  NEW-INFO TUCK 2C + !  4 OVER 3C + ! ;      \ behind it: the names of a module
