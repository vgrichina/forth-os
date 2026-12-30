\ jsrun.fth: what the code of a script calls besides the fast words: functions, classes, loops over things. See JS.md
HEX
800 CONSTANT %FIELDS               \ a class: its objects get fields
\ --- functions and their surroundings ---
: JFUNC   ( info env -- ) NEW-FUNC O>V >JS ;
: JHOME   ( -- ) TOP @ 2ND V@ ROT 20 + V! ;                \ object function -> the same: super is the prototype of this object
: ENV-NEW ( n -- env ) DUP FFFF > IF S" too many variables" JS-RANGEERROR THEN  DUP 8 * 8 + %ENV ALLOC  SWAP 10 LSHIFT OVER FLAG! ;
: ENV#    ( env -- n ) @ 10 RSHIFT ;
: JNEWENV ( outer n -- ) DUP ENV-NEW >R  >R 0 %UNDEF R> R@ 8 + SWAP VFILL  R@ 4 + !  R> %MINE >JS ;
: JCOPYENV ( -- ) TOP @ DUP ENV# DUP ENV-NEW >R  >R DUP 8 + R> R@ 8 + SWAP VCOPY  4 + @ R@ 4 + !  R> %MINE TOP V! ;
: JHOLE   ( -- ) 0 %HOLE >JS ;
: JTHIS   ( -- ) \ a function that is not strict: this is an object
  FP@ 8 + >R  R@ V@ DUP %OBJ = IF R> DROP 2DROP EXIT THEN
  2DUP NULLISH? IF 2DROP GLOBAL @ ELSE >OBJECT THEN O>V R> V! ;
VARIABLE ARGS-V  0 ,   VARIABLE REST-V  0 ,               \ made before the frame
: TAKE-ARGS ( n from o -- ) \ the arguments from there on are its elements
  >R - DUP NEW-VALUES R@ C + !  JSP@ OVER 8 * - R> ELEMS 8 + ROT VCOPY ;
: JREST   ( n from -- n )
  2DUP - 0 MAX 0 NEW-ARRAY >R DUP R@ 10 + !
  IF 2DUP R@ TAKE-ARGS THEN DROP R> O>V REST-V V! ;
\ The rest local names GC-traced parameter slots until it is read.
\ The low four bits record how many of those slots were supplied.
0F CONSTANT REST-ROOM   4 CONSTANT REST-BITS
-A CONSTANT %VIRTUAL-REST
: JREST-SMALL ( n from -- n )
  2DUP - 0 MAX DUP REST-ROOM U> IF DROP JREST EXIT THEN
  OVER 2 + REST-BITS LSHIFT OR %VIRTUAL-REST REST-V V! DROP ;
: REST-SLOTS ( encoded -- address n ) DUP REST-BITS RSHIFT 8 * FP@ + SWAP REST-ROOM AND ;
: REST-ARRAY ( encoded -- v )
  REST-SLOTS DUP NEW-ARRAY >R R@ ELEMS 8 + SWAP VCOPY R> O>V ;
: JREST-LOCAL@ ( slot -- )
  8 * FP@ + DUP V@ DUP %VIRTUAL-REST = IF
    DROP SWAP >R REST-ARRAY 2DUP R> V!
  ELSE ROT DROP THEN >JS ;
NAME: $APPLY apply
ROOT ORIGINAL-APPLY
: SET-REST-APPLY ( -- )
  $APPLY @ FUNCTION-PROTO @ OWN IF DROP V@ %OBJ = IF ORIGINAL-APPLY ! ELSE DROP THEN THEN ;
: ORIGINAL-APPLY? ( -- flag )
  JSP@ 18 - V@ %OBJ = SWAP ORIGINAL-APPLY @ = AND 2ND V@ FUNC? AND ;
: REST-ARGUMENTS ( address n -- n )
  DUP 8 * JSP@ + JCTX 4 + @ U> IF TOO-DEEP THEN DUP >R ARG-VALUES R> ;
: QUICK?  ( o -- f ) \ an array with all elements in one block, nothing special
  DUP ARRAY? IF DUP SHAPE SFLAGS @ 7 AND 0= OVER ELEMS @ 0< 0= AND SWAP DUP LENGTH SWAP ELEMS 4 + @ U> 0= AND ELSE DROP 0 THEN ;
: DENSE-ARGS? ( a -- f ) \ holes need a lookup along the prototype chain
  DUP QUICK? 0= IF DROP 0 EXIT THEN
  DUP LENGTH 7FFF U> IF DROP 0 EXIT THEN
  DUP ELEMS 0C + SWAP LENGTH FOR
    DUP @ %HOLE = IF R> 2DROP 0 EXIT THEN 8 +
  NEXT DROP -1 ;
: JPAIR-APPLY ( -- ) \ method, target, receiver, array -> result
  JS> ORIGINAL-APPLY? IF
    2DUP NULLISH? IF 2DROP JROT JDROP 0 JCALL EXIT THEN
    DUP %OBJ = IF OVER ARRAY? IF OVER LENGTH 0F U> 0= IF
      OVER DENSE-ARGS? IF DROP JROT JDROP DUP ELEMS 8 + SWAP LENGTH REST-ARGUMENTS JCALL EXIT THEN
    THEN THEN THEN
  THEN >JS 2 JCALL ;
: JREST-APPLY ( slot -- ) \ selected method, function receiver, this -> result
  DUP 8 * FP@ + V@ %VIRTUAL-REST = IF
    ORIGINAL-APPLY? IF NIP REST-SLOTS JROT JDROP REST-ARGUMENTS JCALL EXIT THEN
  THEN DROP JREST-LOCAL@ JPAIR-APPLY ;
NAME: $INCLUDES includes
ROOT ARRAY-INCLUDES
CREATE INC-CACHE 0 , 0 ,
: INCLUDES-AT    ( -- a ) INC-CACHE ;
: INCLUDES-STAMP ( -- a ) INC-CACHE 4 + ;
: SET-ARRAY-INCLUDES ( -- )
  0 INCLUDES-AT !
  $INCLUDES @ ARRAY-PROTO @ OWN IF
    DROP V@ %OBJ = IF ARRAY-INCLUDES ! ELSE DROP THEN
  THEN ;
: ORIGINAL-INCLUDES? ( a -- flag ) V@ %OBJ = SWAP ARRAY-INCLUDES @ = AND ;
: STANDARD-INCLUDES? ( -- flag )
  ARRAY-INCLUDES @ 0= IF 0 EXIT THEN
  \ Like a prototype read cache, read the value from a remembered slot.
  \ A replacement can overwrite the slot without a structural change.
  INCLUDES-AT @ IF INCLUDES-STAMP @ JCTX 8 + @ = IF INCLUDES-AT @ ORIGINAL-INCLUDES? EXIT THEN THEN
  ARRAY-SHAPE @ PROTO @ DUP 0= IF EXIT THEN
  DUP PROXY? OVER ASKS? OR IF DROP 0 EXIT THEN
  $INCLUDES @ SWAP OWN IF
    %GS AND IF DROP 0 ELSE DUP INCLUDES-AT ! JCTX 8 + @ INCLUDES-STAMP ! ORIGINAL-INCLUDES? THEN
  ELSE 0 THEN ;
NAME: $STARTSWITH startsWith
ROOT STRING-STARTS
CREATE STARTS-CACHE 0 , 0 ,
: STARTS-AT    ( -- a ) STARTS-CACHE ;
: STARTS-STAMP ( -- a ) STARTS-CACHE 4 + ;
: SET-STRING-STARTS ( -- )
  0 STARTS-AT !
  $STARTSWITH @ STRING-PROTO @ OWN IF
    DROP V@ %OBJ = IF STRING-STARTS ! ELSE DROP THEN
  THEN ;
: ORIGINAL-STARTS? ( a -- flag ) V@ %OBJ = SWAP STRING-STARTS @ = AND ;
: STANDARD-STARTS? ( -- flag )
  STRING-STARTS @ 0= IF 0 EXIT THEN
  STARTS-AT @ IF STARTS-STAMP @ JCTX 8 + @ = IF STARTS-AT @ ORIGINAL-STARTS? EXIT THEN THEN
  STRING-PROTO @ DUP 0= IF EXIT THEN
  DUP PROXY? OVER ASKS? OR IF DROP 0 EXIT THEN
  $STARTSWITH @ SWAP OWN IF
    %GS AND IF DROP 0 ELSE DUP STARTS-AT ! JCTX 8 + @ STARTS-STAMP ! ORIGINAL-STARTS? THEN
  ELSE 0 THEN ;
: JSTRING-STARTS-LITERAL ( -- ) \ receiver prefix -> bool or fallback method call
  STANDARD-STARTS? DROP
  JSWAP JDUP $STARTSWITH @ GETV JSWAP JROT 1 JCALL ;
: STRING-LIST-INCLUDES? ( string array -- flag )
  DUP LENGTH >R ELEMS 8 + R@ 8 * + R> FOR
    8 - 2DUP @ SAME-TEXT? IF 2DROP R> DROP -1 EXIT THEN
  NEXT 2DROP 0 ;
: LITERAL-LIST-SLOW ( -- retry ) 1 ;
: JSTRING-LIST-INCLUDES ( -- ) \ private blueprint and search value -> boolean
  JS-PREFER JS-LITERAL-LIST LITERAL-LIST-SLOW 0= IF EXIT THEN
  TOP 4 + @ %STR = IF TOP @ 2ND @ STRING-LIST-INCLUDES? ELSE 0 THEN J2DROP JBOOL ;
ROOT ARRAY-VALUES                  \ the built-in function that makes an array's iterator
: JARGS   ( n -- n )
  NEW-OBJECT 4000000 OVER FLAG! >R  DUP IF DUP 0 R@ TAKE-ARGS THEN  DUP %INT R@ $LENGTH @ %WC PUT
  ARRAY-VALUES @ O>V R@ $ITERATOR @ %WC PUT  R> O>V ARGS-V V! ;
\ A missing argument can inherit a getter whose receiver is the arguments object.
: JARGS-READ ( n needed -- n )
  OVER U> IF JARGS ELSE UNDEF ARGS-V V! THEN ;
: JARG-GET ( slot*4+index -- ) \ materialized when an indexed argument was not passed
  DUP 2 RSHIFT LOCAL@ 3 AND JINT JAT ;
: JARG-AT ( slot*4+index -- )
  DUP 2 RSHIFT 8 * FP@ + 4 + @ %UNDEF = IF 3 AND 2 + LOCAL@ ELSE JARG-GET THEN ;
: JARGSV  ( -- ) ARGS-V V@ >JS ;   : JRESTV ( -- ) REST-V V@ >JS ;
: ARGS-OF ( -- n ) \ array -> its elements, as arguments
  JS> DROP DUP LENGTH OVER ELEMS 4 + @ UMIN  DUP 8 * JSP@ + JCTX 4 + @ > IF S" Too many arguments" JS-RANGEERROR THEN
  DUP >R SWAP ELEMS 8 + SWAP ARG-VALUES R> ;
: JAPPLY  ( -- ) ARGS-OF JCALL ;                           \ function this array -> result
: JNEWA   ( -- ) ARGS-OF JNEW ;                            \ function hole array -> object

\ --- literals ---
: JARRAY  ( n -- ) \ n values -> array
  DUP NEW-ARRAY >R  DUP 8 * NEGATE JSP+  JSP@ OVER R@ ELEMS 8 + SWAP VCOPY DROP  R> O>V >JS ;
: JAPPEND ( -- ) TOP V@ 2ND @ APPEND JDROP ;               \ array value -> array
: JOBJECT ( n -- ) OBJECT-PROTO @ SWAP 4 MAX 20 MIN OBJECT-WITH O>V >JS ;
: JKEY    ( -- ) TOP>KEY KEY>V >JS ;                      \ as the name of a property
: V>KEY   ( v -- key ) %SYM = 0= IF S>KEY THEN ;           \ of a string or symbol
: NAME-OF ( key -- s ) \ for a function
  DUP INDEX? 0= IF DUP C@ %SYMBOL = IF 4 + @ ?DUP IF S" [" A>S SWAP CONCAT S" ]" S+ ELSE $EMPTY @ THEN EXIT THEN THEN KEY>S ;

: JNAMED  ( where -- ) \ object key function -> the same: the function has no name yet
  JSWAP JKEY JSWAP  2ND V@ V>KEY NAME-OF SWAP ACC-NAME S>V                   ( name )
  $NAME @ TOP @ OWN IF DROP V@ $EMPTY @ S>V V= IF $NAME @ %C TOP @ DEFINE EXIT THEN THEN 2DROP ;
: JDEF    ( attr -- ) >R JSWAP TOP>KEY >R JS> R> R> TOP @ DEFINE ;          \ object key value -> object
: PAIR-FOR ( key o -- pair ) \ getter and setter: a new one, or a copy
  18 %ACC ALLOC >R  2 R@ 4 + !  UNDEF R@ 8 + V!  UNDEF R@ 10 + V!
  OWN IF %GS AND IF @ 8 + R@ 8 + 2 VCOPY ELSE DROP THEN THEN R> ;
: JDEFACC ( attr where -- ) \ object key function -> object; where: 8 getter, 10 setter
  SWAP >R >R  JSWAP TOP>KEY  DUP 2ND @ PAIR-FOR           ( key pair )
  JS> 2PICK R> + V!  %MINE ROT R> %GS OR TOP @ DEFINE ;
: SET-PROTO ( proto|0 o -- ) \ the caller has looked whether it may
  DUP SHAPE PROTO @ 2PICK = IF 2DROP EXIT THEN
  OVER BEGIN DUP WHILE 2DUP = IF S" Cyclic __proto__ value" JS-TYPEERROR THEN SHAPE PROTO @ REPEAT DROP
  \ OF-ITS-OWN retires this receiver's cached shape. Only a prototype
  \ can change the lookup result for a different receiver.
  OVER IF OVER MAKE-PROTO THEN  DUP TOUCH DUP OF-ITS-OWN SHAPE PROTO HP! ;
: JPROTO  ( -- ) \ object value -> object: { __proto__: value }
  JS> DUP %OBJ = IF DROP TOP @ SET-PROTO ELSE NULL V= IF 0 TOP @ SET-PROTO THEN THEN ;

\ --- which names has an object? In order: numbers, then as they were made ---
VARIABLE OK-HOW                    \ 1 only those to be seen, 2 text, 4 symbols
VARIABLE OK-TO                     \ an array
VARIABLE SO-A   VARIABLE SO-N   VARIABLE SO-G   VARIABLE SO-X
: SO      ( i -- a ) 4 * SO-A @ + ;
: SIFT    ( i -- ) DUP SO @ SO-X !
  BEGIN DUP SO-G @ < IF 0 ELSE DUP SO-G @ - SO @ SO-X @ U> THEN WHILE DUP SO-G @ - SO @ OVER SO ! SO-G @ - REPEAT  SO SO-X @ SWAP ! ;
: SORT-U  ( a n -- ) \ numbers without sign
  DUP SO-G ! SO-N ! SO-A !  BEGIN SO-G @ 5 * B U/MOD NIP DUP SO-G ! ?DUP WHILE  BEGIN DUP SO-N @ U< WHILE DUP SIFT 1+ REPEAT DROP REPEAT
  1 SO-G ! 1 BEGIN DUP SO-N @ U< WHILE DUP SIFT 1+ REPEAT DROP ;
: +KEY    ( key -- ) KEY>V OK-TO @ APPEND ;
: SEEN?   ( attr -- f ) OK-HOW @ 1 AND 0= SWAP %E AND OR 0<> ;

VARIABLE OK-SYMS                   \ was there a symbol?
: WANTED? ( key -- f ) DUP PRIVATE? IF DROP 0 ELSE C@ %SYMBOL = IF 4 OK-SYMS ! 4 ELSE 2 THEN OK-HOW @ AND THEN ;
: IN-TABLE-KEYS ( o -- ) \ indexes that are in the table, sorted
  SHAPE KTABLE @  DUP C + @ 4 * 10 + %RAW ALLOC 10 + SWAP                   ( list table )
  0 SWAP DUP 10 + SWAP 4 + @ FOR                          ( list n entry )
    DUP @ INDEX? IF DUP 4 + @ 18 RSHIFT SEEN? IF DUP @ 3PICK 3PICK 4 * + !  SWAP 1+ SWAP THEN THEN 8 + NEXT DROP
  2DUP SORT-U  FOR DUP @ +KEY 4 + NEXT DROP ;
: ELEM-KEYS ( o -- )
  DUP C@ %TYPED = IF 10 + @ 0 BEGIN 2DUP > WHILE DUP 2* 1+ +KEY 1+ REPEAT 2DROP EXIT THEN
  DUP C@ %BOXED = IF DUP 14 + @ %STR = IF DUP 10 + @ LEN 0 BEGIN 2DUP > WHILE DUP 2* 1+ +KEY 1+ REPEAT 2DROP  0 SEEN? IF $LENGTH @ +KEY THEN THEN THEN
  DUP ELEMS 0 BEGIN 2DUP SWAP 4 + @ U< WHILE 2DUP 8 * + C + @ %HOLE = 0= IF DUP 2* 1+ +KEY THEN 1+ REPEAT 2DROP
  DUP SHAPE SFLAGS @ 4 AND IF IN-TABLE-KEYS ELSE DROP THEN ;
: NAMED-KEYS ( o -- )
  SHAPE DUP PLACES @ DUP 8 * 10 + %RAW ALLOC 10 +         ( sh n list )     \ key and attributes by place
  2PICK KTABLE @ ?DUP IF DUP 10 + SWAP 4 + @ FOR          ( sh n list entry )
      DUP @ DUP INDEX? 0= SWAP 2 > AND IF DUP @ OVER 4 + @ FFFFFF AND 8 * 3PICK + 2DUP !  4 + SWAP DROP OVER 4 + @ 18 RSHIFT SWAP ! THEN 8 + NEXT DROP
  ELSE 2PICK BEGIN DUP BEFORE @ WHILE                     ( sh n list s )
      DUP NEWKEY @ OVER PLACE @ FFFFFF AND 8 * 3PICK + !  DUP PLACE @ 18 RSHIFT OVER PLACE @ FFFFFF AND 8 * 3PICK + 4 + !  BEFORE @ REPEAT DROP THEN
  SWAP FOR DUP @ ?DUP IF DUP WANTED? 2PICK 4 + @ SEEN? AND IF +KEY ELSE DROP THEN THEN 8 + NEXT 2DROP ;
: OWN-KEYS ( o how -- array )
  OK-HOW !  0 NEW-ARRAY OK-TO !  $LENGTH @ OVER COMPLETE? DROP  0 OK-SYMS !
  OK-HOW @ DUP 2 AND IF OVER ELEM-KEYS  DUP 3 AND OK-HOW ! OVER NAMED-KEYS ELSE 4 OK-SYMS ! THEN
  5 AND DUP 4 AND OK-SYMS @ AND IF OK-HOW ! NAMED-KEYS ELSE 2DROP THEN  OK-TO @ ;
: CHAIN-HAS? ( key from to -- f ) \ does an object before the last one have it?
  BEGIN 2DUP = 0= OVER AND WHILE >R 2DUP OWN IF 2DROP 2DROP R> DROP -1 EXIT THEN  SHAPE PROTO @ R> REPEAT 2DROP DROP 0 ;
VARIABLE KN-O   VARIABLE KN-P   VARIABLE KN-K
: MORE-KEYS ( -- ) \ those of the prototype KN-P that nobody before it has
  KN-P @ 3 OWN-KEYS KN-K !  0 BEGIN DUP KN-K @ LENGTH < WHILE
    DUP 8 * KN-K @ ELEMS + 8 + V@ OVER S>KEY KN-O @ KN-P @ CHAIN-HAS? IF 2DROP ELSE TOP @ APPEND THEN 1+ REPEAT DROP ;
: PROXIED ( op -- f ) \ value -> value': by a function of jsproxy.fth, if it is a Proxy
  TOP V@ OBJECT? IF TOP @ PROXY? ELSE 0 THEN IF PROXY-FN 2 PICKV 1 CALL JNIP -1 ELSE DROP 0 THEN ;
: JKEYS   ( -- ) \ value -> array of the names that for-in goes through
  TOP V@ NULLISH? IF 0 NEW-ARRAY O>V TOP V! EXIT THEN  C PROXIED IF EXIT THEN
  TOP V@ >OBJECT DUP KN-O !  DUP O>V TOP V!  DUP 3 OWN-KEYS O>V >JS
  BEGIN SHAPE PROTO @ DUP WHILE DUP KN-P ! MORE-KEYS REPEAT DROP  JNIP ;
: JCOPYPROPS ( -- ) \ object source -> object with all that can be seen of the source, too
  TOP V@ NULLISH? IF JDROP EXIT THEN  D PROXIED DROP  TOP V@ >OBJECT O>V TOP V!  TOP @ 7 OWN-KEYS O>V >JS  0 BEGIN DUP TOP @ LENGTH < WHILE
    DUP 8 * TOP @ ELEMS + 8 + V@ >JS  2 PICKV JOVER JAT   ( i ; object source keys key value )
    JS> TOP>KEY %WEC JSP@ 18 - @ DEFINE  1+ REPEAT DROP J2DROP ;
: ITEM@   ( i o -- v ) ELEMS SWAP 8 * + 8 + V@ ;               \ of an array without holes
: CLONE   ( v -- v' ) \ a new copy of a literal of constants, as jsgen's BUILD made it: arrays and plain objects of data
  DUP %OBJ = 0= IF EXIT THEN DROP
  DUP C@ %ARRAY = IF 0 NEW-ARRAY >R
    0 BEGIN 2DUP SWAP LENGTH < WHILE 2DUP SWAP ITEM@ RECURSE R@ APPEND 1+ REPEAT 2DROP R> O>V EXIT THEN
  DUP 3 OWN-KEYS NEW-OBJECT >R                            ( o keys )
  0 BEGIN 2DUP SWAP LENGTH < WHILE
    2DUP SWAP ITEM@ DROP S>KEY >R  2PICK R@ SWAP OWN 2DROP V@  RECURSE R> %WEC R@ DEFINE 1+ REPEAT
  2DROP DROP R> O>V ;
: JCLONE  ( -- ) TOP V@ CLONE TOP V! ;                     \ blueprint -> a new one
: JOBJREST ( n -- ) \ object n keys -> a new object with all but these
  NEW-OBJECT O>V >JS  DUP 1+ PICKV JCOPYPROPS  JS> DROP SWAP              ( new n )
  FOR TOP>KEY OVER REMOVE DROP NEXT  O>V TOP V! ;

\ --- going through things. A loop has two values in the frame: an array, and an integer: where we are in it; or an iterator and its next.
\ That is a %MINE, not an object, while the iterator has to be told if a throw ends the loop ---
: NOT-ITERABLE ( v -- ) SAY-WHAT S"  is not iterable" S+ THROW-TYPEERROR ;
: PAIR?   ( i s -- f ) \ two halves of one character?
  2DUP LEN 1- < IF 2DUP SWAP CHAR@ FC00 AND D800 = ROT ROT SWAP 1+ CHAR@ FC00 AND DC00 = AND ELSE 2DROP 0 THEN ;
VARIABLE CH-S   VARIABLE CH-A
: CHARS-OF ( s -- array )
  FLAT CH-S !  0 NEW-ARRAY CH-A !  0 BEGIN DUP CH-S @ LEN U< WHILE
    DUP CH-S @ PAIR? IF 2 1 NEW-TEXT  CH-S @ 2PICK 2* + C + @ OVER C + !  S>V CH-A @ APPEND 2 +
    ELSE CH-S @ OVER CHAR@ CHAR>S S>V CH-A @ APPEND 1+ THEN
  REPEAT DROP CH-A @ ;
: LISTED? ( v -- f ) DUP %OBJ = IF DROP C@ DUP %ARRAY = SWAP %TYPED = OR ELSE 2DROP 0 THEN ;
: IT-START ( a -- ) \ value -> ; the two values at a
  >R  TOP 4 + @ %STR = IF JS> DROP CHARS-OF O>V R@ V!  0 %INT R> 8 + V! EXIT THEN
  TOP V@ NULLISH? IF TOP V@ NOT-ITERABLE THEN
  JDUP $ITERATOR @ GETV
  TOP V@ ARRAY-VALUES @ O>V V= IF 2ND V@ LISTED? IF JDROP JS> R@ V!  0 %INT R> 8 + V! EXIT THEN THEN
  TOP V@ CALLABLE? 0= IF 2ND V@ NOT-ITERABLE THEN
  JOVER 0 CALL JNIP  TOP V@ OBJECT? 0= IF S" The iterator is not an object" JS-TYPEERROR THEN
  JDUP $NEXT @ GETV  JS> R@ 8 + V!  JS> R> V! ;
: IT-END  ( a -- ) UNDEF 2PICK V!  0 %INT ROT 8 + V! ;
: IT-LIST ( a -- f ) \ the next element of an array: pushes it
  DUP V@ %OBJ = 0= IF 2DROP 0 EXIT THEN                   ( a o )
  OVER 8 + @ OVER 10 + @ U< 0= IF DROP IT-END 0 EXIT THEN
  1 2PICK 8 + +!  SWAP 8 + @ 1-                           ( o i )
  OVER ELEMS 2DUP 4 + @ U< IF OVER 8 * + 8 + V@ DUP %HOLE = 0= IF >JS 2DROP -1 EXIT THEN 2DROP ELSE DROP THEN  ( o i )
  SWAP O>V >JS 2* 1+ GETV -1 ;
: IT-NEXT ( a -- f ) \ pushes the next value, if there is one
  DUP C + @ %INT = IF IT-LIST EXIT THEN  DUP C + @ %MINE = IF %OBJ OVER C + ! THEN
  DUP 8 + V@ >JS DUP V@ >JS 0 CALL  TOP V@ OBJECT? 0= IF S" Iterator result is not an object" JS-TYPEERROR THEN
  JDUP $DONE @ GETV JS> TRUTH IF JDROP IT-END 0 ELSE $VALUE @ GETV  %MINE SWAP C + ! -1 THEN ;
: IT-CLOSE ( a -- ) \ we leave before its end
  DUP C + @ %INT = IF IT-END EXIT THEN
  DUP V@ >JS IT-END  JDUP $RETURN @ GETV TOP V@ NULLISH? IF J2DROP ELSE JSWAP 0 CALL
    TOP V@ OBJECT? 0= IF S" The result of return() is not an object" JS-TYPEERROR THEN JDROP THEN ;
VARIABLE CL-A   VARIABLE 'GUARD
: CLOSE-IT ( -- 0 ) CL-A @ IT-CLOSE 0 ;
: CLOSE-OPEN ( a -- ) \ something was thrown: all iterators from there on in the JS stack end, the last one first
  JSP@ BEGIN 2DUP U< WHILE 8 -
    DUP 4 + @ %MINE = IF DUP @ C@ %FUNC = IF
      DUP 8 - CL-A !  THROWN V@ >JS  JSP@ ['] CLOSE-IT 'GUARD @ EXECUTE DROP  JS> THROWN V! THEN THEN
  REPEAT 2DROP ;
: GUARD-SLOW ( a xt -- n ) \ -1: it threw, THROWN has it; else what xt says. All in the JS stack from a on belongs to xt
  SWAP >R JSP@ >R FP@ >R ARGC# @ >R  CATCH DUP JS-THROWS = IF DROP
    UNDEF NEWT V!  R> ARGC# ! R> FP! R> R> CLOSE-OPEN JSP!  WANT-GC @ 1 = IF COLLECT THEN  -1   \ new.target; memory ran out: catch frees it
  ELSE THROW  R> R> R> R> 2DROP 2DROP THEN ;
: GUARD-RECOVER ( code boundary jsp fp argc -- -1 )
  >R >R >R OVER JS-THROWS <> IF DROP THROW THEN
  NIP UNDEF NEWT V!
  R> R> R> ARGC# ! FP! SWAP CLOSE-OPEN JSP!
  WANT-GC @ 1 = IF COLLECT THEN -1 ;
: GUARD-THREAD-XT ( -- xt|0 ) S" JS-GUARD-RESUME" FIND DUP IF 4 + @ THEN ;
CREATE GUARD-THREAD GUARD-THREAD-XT ,
CREATE GUARD-CONSTANTS
  HANDLER , SRC , SRC# , >IN , GUARD-THREAD , ' GUARD-SLOW 4 + , ' GUARD-RECOVER 4 + ,
: GUARD-PORTABLE ( a xt constants -- n ) DROP GUARD-SLOW ;
: GUARD ( a xt -- n ) GUARD-CONSTANTS JS-PREFER JS-GUARD-CORE GUARD-PORTABLE ;
' GUARD 'GUARD !
: SLOT    ( n -- a ) 8 * FP@ + ;
: JTRY-RESET ( -- ) FP@ @ INFO DUP @ SWAP 4 + @ + 3 + SLOT JSP! ;
: JTRY    ( slot xt -- n ) \ the body of a try shares our frame, from slot on places are its own
  SWAP SLOT SWAP GUARD DUP -1 = IF JTRY-RESET THEN ;               \ nothing is in between there
: JITER   ( slot -- ) SLOT IT-START ;
: JNEXT   ( slot -- f ) SLOT IT-NEXT ;
: JITEM   ( slot -- ) JNEXT 0= IF JUNDEF THEN ;
: JCLOSE  ( slot -- ) SLOT IT-CLOSE ;
: JITREST ( slot -- ) 0 NEW-ARRAY O>V >JS  BEGIN DUP JNEXT WHILE JAPPEND JSAFE REPEAT DROP ;
\ A default iterator over an array with no holes has no calls or getters
\ between its elements. Copy one bounded span before returning to JS.
VARIABLE SPREAD-SOURCE   VARIABLE SPREAD-DEST   VARIABLE SPREAD-COUNT
: SPREAD-PACKED? ( a -- f )
  DUP C + @ %INT = 0= IF DROP 0 EXIT THEN
  @ DUP ARRAY? 0= IF DROP 0 EXIT THEN
  DUP LENGTH DUP SPREAD-COUNT !  DUP 0= IF 2DROP -1 EXIT THEN
  DUP 100 U< 0= IF 2DROP 0 EXIT THEN
  OVER ELEMS 4 + @ OVER U< IF 2DROP 0 EXIT THEN DROP SPREAD-SOURCE !
  SPREAD-SOURCE @ ELEMS 8 + SPREAD-COUNT @ FOR
    DUP 4 + @ %HOLE = IF DROP R> DROP 0 EXIT THEN 8 + NEXT DROP -1 ;
: SPREAD-COPY ( a -- )
  8 - @ DUP SPREAD-DEST ! DUP LENGTH SPREAD-COUNT @ + SWAP MORE-ELEMS
  SPREAD-DEST @ DUP LENGTH >R ELEMS 8 + R@ 8 * + DUP SPREAD-COUNT @ GREY-VALUES
  SPREAD-SOURCE @ ELEMS 8 + SWAP SPREAD-COUNT @ VCOPY
  R> SPREAD-COUNT @ + SPREAD-DEST @ 10 + ! SPREAD-DEST @ TOUCH ;
: SPREAD-START ( -- a )  \ replace the iterable with its two iterator slots
  JS> JUNDEF JUNDEF 2ND ROT ROT >JS DUP IT-START ;
: SPREAD-REST ( a -- )
  BEGIN DUP IT-NEXT WHILE JS> 2PICK 8 - @ APPEND JSAFE REPEAT DROP J2DROP ;
: JSPREAD ( -- ) \ array iterable -> array with all of it
  SPREAD-START DUP SPREAD-PACKED? IF SPREAD-COUNT @ IF SPREAD-COPY ELSE DROP THEN J2DROP EXIT THEN
  SPREAD-REST ;
: SPREAD-LIST ( a -- a' ) \ insert a temporary array before the live iterator
  >R 0 NEW-ARRAY O>V R@ V@ R@ 8 + V@ >JS
  R@ 8 + V! R@ V! R> 8 + ;
: SPREAD-ARGS ( -- n )
  SPREAD-START DUP SPREAD-PACKED? 0= IF SPREAD-LIST SPREAD-REST ARGS-OF EXIT THEN
  SPREAD-COUNT @ 8 * OVER + DUP JCTX 4 + @ > IF S" Too many arguments" JS-RANGEERROR THEN
  >R SPREAD-COUNT @ IF SPREAD-SOURCE @ ELEMS 8 + SWAP SPREAD-COUNT @ VCOPY ELSE DROP THEN
  R> JSP! SPREAD-COUNT @ ;
: JSPREAD-CALL ( -- ) SPREAD-ARGS JCALL ;
: JSPREAD-NEW ( -- ) SPREAD-ARGS JNEW ;
: JLIST   ( slot -- ) \ array -> ; we go through it
  SLOT >R JS> R@ V!  0 %INT R> 8 + V! ;

\ --- classes ---
: PARENTS ( -- proto|0 ) \ what comes behind extends, or a hole -> the function that ours inherits from
  TOP 4 + @ %HOLE = IF FUNCTION-PROTO @ O>V TOP V! OBJECT-PROTO @ EXIT THEN
  TOP V@ NULL V= IF FUNCTION-PROTO @ O>V TOP V! 0 EXIT THEN
  TOP V@ FUNC? IF TOP @ INFO MAKER? ELSE 0 THEN 0= IF TOP V@ SAY-WHAT S"  is not a constructor, a class cannot extend it" S+ THROW-TYPEERROR THEN
  JDUP $PROTOTYPE @ GETV JS> DUP %OBJ = IF DROP EXIT THEN
  NULL V= 0= IF S" Class extends value does not have valid prototype property" JS-TYPEERROR THEN 0 ;
: JCLASS  ( info env -- ) \ parent or hole -> constructor prototype
  PARENTS 4 OBJECT-WITH >R  NEW-FUNC 2000000 OVER FLAG!  JS> DROP OVER SET-PROTO                 ( f )
  DUP INFO 24 + @ %INT 2PICK $LENGTH @ %C PUT  DUP INFO 20 + @ ?DUP 0= IF $EMPTY @ THEN S>V 2PICK $NAME @ %C PUT
  R@ O>V 2PICK $PROTOTYPE @ 0 PUT  DUP O>V R@ $CONSTRUCTOR @ %WC PUT  R@ O>V 2PICK 20 + V!
  O>V >JS  R> O>V >JS ;
\ the fields of an object: the constructor has a list: key, and a function that makes the value, or undefined
: JFIELD  ( -- ) \ constructor prototype key function -> constructor prototype
  JSP@ 20 - @ 28 +  DUP V@ %MINE = IF DUP 4 + @ ELSE DROP 0 0 THEN          ( a list n )
  DUP 2 + NEW-VALUES >R  DUP IF 2DUP SWAP 8 + R@ 8 + ROT VCOPY THEN  NIP    ( a n )
  2ND SWAP 8 * R@ + 8 + 2 VCOPY  R> %MINE ROT V!  J2DROP ;
: JFIELDS ( -- ) \ object constructor -> object
  0 BEGIN TOP @ 28 + V@ %MINE = IF 4 + @ ELSE DROP 0 THEN OVER > WHILE      ( i )
    DUP 8 * TOP @ 28 + @ + 8 +  1 PICKV  DUP V@ >JS       ( i a ; object constructor object key )
    8 + V@ DUP %UNDEF = IF >JS ELSE >JS 2 PICKV 0 CALL THEN  %WEC JDEF JDROP  2 + REPEAT DROP JDROP ;
: JSTATIC ( -- ) \ constructor key function -> constructor; key: a hole for a block
  TOP 4 + @ %UNDEF = 0= IF 2 PICKV 0 CALL THEN  2ND 4 + @ %HOLE = IF J2DROP ELSE %WEC JDEF THEN ;
: JCLASSCHECK ( -- ) \ pushes new.target
  JNEWT TOP 4 + @ %UNDEF = IF S" Class constructor " A>S FP@ @ INFO 20 + @ ?DUP IF CONCAT THEN
    S"  cannot be invoked without 'new'" S+ THROW-TYPEERROR THEN ;
: JPARENT ( -- ) \ constructor -> the one of its parent
  TOP @ SHAPE PROTO @ ?DUP IF O>V ELSE UNDEF THEN TOP V! ;
: JSUPER  ( n -- ) \ parent hole arguments new.target -> object
  JS> OBJECT? 0= IF S" super() needs new" JS-TYPEERROR THEN JSP@ @ CONSTRUCT ;
: JSUPERA ( -- ) JS> 2DUP OBJECT? 0= IF S" super() needs new" JS-TYPEERROR THEN DROP >R ARGS-OF R> CONSTRUCT ;
: JBIND   ( -- ) \ object, this until now -> object
  TOP 4 + @ %HOLE = 0= IF S" Super constructor may only be called once" 3 'JS-ERROR @ EXECUTE THEN JDROP ;
: JSUPERGET ( -- ) \ this home key -> value
  TOP>KEY  JS> DUP %OBJ = 0= IF S" super is not possible here" JS-TYPEERROR THEN DROP SHAPE PROTO @ GET-FROM ;

\ --- questions about the last value; it stays ---
: JNULLISH? ( -- f ) TOP V@ NULLISH? ;
: JUNDEF? ( -- f ) TOP 4 + @ %UNDEF = ;
: JHOLE!? ( key -- ) JS> NIP %HOLE = IF NOT-YET THEN DROP ;                \ before writing: may it be written?
: JHOME@  ( -- ) FP@ @ 20 + V@ >JS ;                    \ of the function that runs
: JCHECKOBJ ( -- ) JNULLISH? IF S" Cannot destructure '" A>S TOP V@ SAY-WHAT CONCAT S" ' as it is undefined or null" S+ THROW-TYPEERROR THEN ;
: JPICK   ( n -- ) PICKV ;
ROOT POW-FUNC   VARIABLE 'MATHS    \ in jsmath.fth
: POWER   ( x n -- z ) \ x a double, n whole and not negative
  0 3FF00000 ROT BEGIN DUP WHILE                          ( x z n )
    DUP 1 AND IF >R 2OVER F* R> THEN  1 RSHIFT DUP IF >R 2SWAP 2DUP F* 2SWAP R> THEN REPEAT DROP 2NIP ;
: JPOW    ( -- ) \ exact by multiplying, or else as fdlibm does it
  12 BIGOP? IF EXIT THEN  NUMBERS  TOP V@ %INT = IF DUP 0< 0= IF
      2ND V@ V>F 2DUP 2DUP FLOOR F= ROT ROT 3PICK POWER                     ( n whole? z )
      ROT IF 2DUP FABS 0 43400000 F< ELSE 0 THEN 3PICK 3 < OR IF F>V 2ND V! JDROP DROP EXIT THEN 2DROP THEN THEN DROP
  POW-FUNC @ 0= IF 'MATHS @ EXECUTE THEN
  JS> JS> POW-FUNC @ O>V >JS JUNDEF >JS >JS 2 CALL ;
: NO-BIGS ( -- ) S" BigInt is not supported" JS-SYNTAXERROR ;
VARIABLE 'BIGS   ' NO-BIGS 'BIGS !  \ jsbig.fth's loader
: JBIG    ( -- ) BIG-OP @ 0= IF 'BIGS @ EXECUTE THEN  14 BIG1 ;            \ the text of a literal like 10n -> its BigInt
VARIABLE 'REGEXP                   \ in jsregexp.fth
: JREGEXP ( -- ) 'REGEXP @ EXECUTE ;
: JRESULT ( -- ) \ value this -> what the constructor of a derived class returns
  2ND V@ OBJECT? IF JDROP EXIT THEN  2ND 4 + @ %UNDEF = 0= IF S" Derived constructors may only return object or undefined" JS-TYPEERROR THEN
  TOP 4 + @ %HOLE = IF S" Must call super constructor before accessing 'this' or returning" JS-REFERENCEERROR THEN  JNIP ;
