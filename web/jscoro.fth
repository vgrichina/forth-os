\ jscoro.fth: JavaScript functions that stop and go on: generators and async ones. See JS.md
\ While one of them waits, its frame lies in the heap, in an object ( %GENERATOR ):
\ 10 where it goes on: 1 it has not started, -1 it runs, -2 it is through; 18 a block with the frame; 20 the function;
\ 28 for the library; 30 how many values the frame has. The function's word is entered at its start again; it and the words of its try
\ jump by G-STATE to the right place (jsgen.fth: TABLE,). On Forth's stacks there is nothing of it at such a place
HEX
VARIABLE G-STATE   0 G-STATE !     \ where to go on; 0 in all other calls
VARIABLE G-MODE                    \ what for: 0 next, 1 throw, 2 return
VARIABLE G-SENT   0 ,              \ and with what
VARIABLE G-WHAT                    \ why it stopped: 0 yield, 1 await, 2 yield* (the result is made already), 3 it is through
: INFO-SLOT ( f n -- a ) SWAP INFO @ + SLOT ;              \ place behind the parameters: 2 the caller's frame, 3 our object
: SAVE-FRAME ( o -- ) \ from FP to here
  JSP@ FP@ - 3 RSHIFT                                     ( o n )
  OVER 18 + @ DUP IF 4 + @ THEN OVER U< IF 2DUP NEW-VALUES %MINE ROT 18 + V! THEN
  OVER 18 + @ DUP 8 + SWAP 4 + @ GREY-VALUES   \ what it had may live on only in black things now
  DUP %INT 3PICK 30 + V!  SWAP 18 + @ 8 + SWAP            ( to n )
  FP@ 2PICK 2PICK VCOPY  OVER 8 - 4 + @ OVER - >R  8 * + UNDEF ROT R> VFILL ;
: JCORO   ( proto|0 -- ) \ makes the object: -> object
  5 5 ROOT-SHAPE 5 %GENERATOR MADE >R  1 %INT R@ 10 + V!  UNDEF R@ 18 + V!  FP@ V@ R@ 20 + V!  UNDEF R@ 28 + V!  0 %INT R@ 30 + V!
  R@ O>V FP@ @ 3 INFO-SLOT V!  R@ SAVE-FRAME  R> O>V >JS ;
: JGEN    ( -- ) \ -> object. 28 is null in those of async functions, until they are used
  FP@ @ INFO IFLAGS %ASYNC AND >R  FP@ @ PROTO-FOR ?DUP 0= IF R@ IF AGEN-PROTO ELSE GEN-PROTO THEN @ THEN JCORO  R> IF NULL TOP @ 28 + V! THEN ;
ROOT ASYNC-START   VARIABLE 'PROMISES                      \ in jsasync.fth: JavaScript that lets it run and gives a promise
: JASYNC  ( -- ) \ -> promise
  0 JCORO  ASYNC-START @ 0= IF 'PROMISES @ EXECUTE THEN  JS> ASYNC-START @ O>V >JS JUNDEF >JS 1 JCALL ;
VARIABLE G-VALUE   0 ,
: JSTOP   ( state what -- ) \ value -> the same: here we stop
  G-WHAT !  JS> G-VALUE V!  FP@ @ 3 INFO-SLOT @ >R  %INT R@ 10 + V!  R> SAVE-FRAME  G-VALUE V@ >JS ;

: ENTER-AT ( n xt -- ) EXECUTE ;                \ JIN is at the start of its TABLE, after the threaded return address
: RESUME  ( o mode -- ) \ value -> value: goes on until it stops again. A function with 10 of -2 is through
  G-MODE !  JS> G-SENT V!  DUP 20 + @ INFO >R             ( o   R: info )
  DUP 30 + @ DUP R@ 8 + @ + 8 * JSP@ + JCTX 4 + @ >  RP@ JCTX C + @ U< OR IF TOO-DEEP THEN                     ( o n )
  OVER 18 + @ 8 + JSP@ 2PICK VCOPY  JSP@ SWAP 8 * JSP+    ( o frame )
  FP@ OVER R@ @ 2 + 8 * + !  FP!  DUP 10 + @ G-STATE !  -1 OVER 10 + !                                        ( o )
  0 R> 18 + @ ['] ENTER-AT CATCH ?DUP IF >R 2DROP -2 SWAP 10 + !  0 G-STATE !  R> THROW THEN
  DUP 10 + @ -1 = IF 3 G-WHAT !  -2 OVER 10 + !  UNDEF 2PICK 18 + V! THEN DROP ;
: JSENT   ( -- return? ) \ -> what was sent to us
  0 G-STATE !  G-SENT V@ >JS  G-MODE @ 1 = IF JTHROW THEN  G-MODE @ 2 = ;
: JGOT    ( -- ) 0 G-STATE !  G-SENT V@ >JS ;
: JLOST   ( -- ) S" this function cannot go on" JS-TYPEERROR ;

\ --- yield* : below what we get there are the iterator and its next ---
: JDEL0   ( -- ) \ iterable -> iterator next undefined
  JDUP $ITERATOR @ GETV  TOP V@ CALLABLE? 0= IF 2ND V@ NOT-ITERABLE THEN  JOVER 0 CALL JNIP
  TOP V@ OBJECT? 0= IF S" The iterator is not an object" JS-TYPEERROR THEN  JDUP $NEXT @ GETV  JUNDEF  0 G-MODE ! ;
ROOT FROM-SYNC                     \ in jsasync.fth: a usual iterator -> one that gives promises
: JADEL0  ( -- ) \ the same for yield* in an async generator
  JDUP $ASYNCITERATOR @ GETV  TOP V@ NULLISH? 0= IF
    TOP V@ CALLABLE? 0= IF 2ND V@ NOT-ITERABLE THEN  JOVER 0 CALL JNIP
    TOP V@ OBJECT? 0= IF S" The iterator is not an object" JS-TYPEERROR THEN  JDUP $NEXT @ GETV  JUNDEF  0 G-MODE ! EXIT THEN
  JDROP JDEL0 JDROP JDROP  FROM-SYNC @ 0= IF 'PROMISES @ EXECUTE THEN
  JS> FROM-SYNC @ O>V >JS JUNDEF >JS 1 CALL  JDUP $NEXT @ GETV  JUNDEF ;
NAME: $THROW throw
: JDEL    ( -- f ) \ iterator next value -> iterator next mode result. 0: we are to return, and it need not know: .. value
  G-MODE @ DUP >R 0= IF 1 PICKV ELSE 2 PICKV R@ 1 = IF $THROW ELSE $RETURN THEN @ GETV THEN                    ( .. value f )
  TOP V@ NULLISH? IF
    R> 2 = IF JDROP 0 EXIT THEN  JDROP JDROP JOVER $RETURN @ GETV TOP V@ NULLISH? IF JDROP ELSE 2 PICKV 0 CALL THEN
    S" The iterator does not provide a 'throw' method" JS-TYPEERROR THEN
  3 PICKV 2 PICKV 1 CALL  JNIP R> JINT JSWAP -1 ;
: JDEL?   ( -- n ) \ iterator next mode result -> iterator next x. 0 it goes on: x is the result; 1 it is through: x is the value; 2 and we return it
  TOP V@ OBJECT? 0= IF S" Iterator result is not an object" JS-TYPEERROR THEN
  JDUP $DONE @ GETV JS> TRUTH IF $VALUE @ GETV 2ND @ 2 = IF 2 ELSE 1 THEN ELSE 0 THEN JNIP ;
: JVALUE  ( -- ) $VALUE @ GETV ;                          \ result -> its value

\ --- for await: three values in the frame, the third: 0 a real one, 1 it has only a usual iterator, 2 and that is through ---
: JAITER  ( slot -- ) \ value ->
  SLOT >R  TOP V@ NULLISH? IF TOP V@ NOT-ITERABLE THEN  JDUP $ASYNCITERATOR @ GETV
  TOP V@ NULLISH? IF JDROP R@ IT-START 1 %INT R> 10 + V! EXIT THEN
  TOP V@ CALLABLE? 0= IF 2ND V@ NOT-ITERABLE THEN  JOVER 0 CALL JNIP
  TOP V@ OBJECT? 0= IF S" The iterator is not an object" JS-TYPEERROR THEN
  JDUP $NEXT @ GETV  JS> R@ 8 + V!  JS> R@ V!  0 %INT R> 10 + V! ;
: JANEXT  ( slot -- ) \ -> what to wait for
  SLOT DUP 10 + @ IF DUP IT-NEXT IF DROP ELSE JUNDEF 2 SWAP 10 + ! THEN EXIT THEN
  DUP C + @ %MINE = IF %OBJ OVER C + ! THEN  DUP 8 + V@ >JS V@ >JS 0 CALL ;
: JADONE  ( slot -- f ) \ what came -> value. 0: there is none any more
  SLOT DUP 10 + @ ?DUP IF NIP 1 = DUP 0= IF JDROP THEN EXIT THEN
  TOP V@ OBJECT? 0= IF S" Iterator result is not an object" JS-TYPEERROR THEN
  JDUP $DONE @ GETV JS> TRUTH IF JDROP IT-END 0 ELSE JVALUE %MINE SWAP C + ! -1 THEN ;
: JACLOSE ( slot -- ) \ -> what to wait for
  SLOT DUP 10 + @ IF IT-CLOSE JUNDEF EXIT THEN
  DUP V@ >JS IT-END  JDUP $RETURN @ GETV TOP V@ NULLISH? IF JNIP ELSE JSWAP 0 CALL THEN ;
