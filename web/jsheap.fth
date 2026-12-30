\ jsheap.fth: the memory of the JavaScript engine: values, allocation, the collector. See JS.md.
\ A value ( v ) is two cells on Forth's stack, lo hi. hi says what it is; all from -5 to -2 have an address in lo.
HEX
-1 CONSTANT %INT   -2 CONSTANT %OBJ   -3 CONSTANT %STR    -4 CONSTANT %SYM   -5 CONSTANT %MINE
-6 CONSTANT %BOOL  -7 CONSTANT %NULL  -8 CONSTANT %UNDEF  -9 CONSTANT %HOLE
: UNDEF   ( -- v ) 0 %UNDEF ;
: HOLE    ( -- v ) 0 %HOLE ;
: NULL    ( -- v ) 0 %NULL ;
: TRUE    ( -- v ) 1 %BOOL ;
: FALSE   ( -- v ) 0 %BOOL ;
: DOUBLE? ( hi -- f ) -10 U< ;
: NUMBER? ( hi -- f ) DUP -10 U< SWAP %INT = OR ;
: POINTER? ( hi -- f ) 5 + 4 U< ;
: 2SWAP   ( a b c d -- c d a b ) >R ROT ROT R> ROT ROT ;
: 2OVER   ( a b c d -- a b c d a b ) >R >R 2DUP R> R> 2SWAP ;
: 2NIP    ( a b c d -- c d ) 2SWAP 2DROP ;
: 0<>     ( n -- f ) 0= 0= ;
: <>      ( a b -- f ) = 0= ;
: -ROT    ( a b c -- c a b ) ROT ROT ;
: TUCK    ( a b -- b a b ) SWAP OVER ;
: U>      ( a b -- f ) SWAP U< ;
: UMIN    ( a b -- n ) 2DUP U< IF DROP ELSE NIP THEN ;
: 2PICK   ( a b c -- a b c a ) >R OVER R> SWAP ;
: JSP+    ( n -- ) JSP@ + JSP! ;
: TOP     ( -- a ) JSP@ 8 - ;              \ the last value of the JS stack
: 2ND     ( -- a ) JSP@ 10 - ;
: SHR     ( n k -- n ) OVER 0< IF SWAP -1 XOR SWAP RSHIFT -1 XOR ELSE RSHIFT THEN ;     \ with its sign

\ --- things in the heap. Their first cell: kind, 100 marked, 200 to be looked at again, bits 16 to 23 values in it, 24.. flags ---
1 CONSTANT %LATIN    \ text: 4 length, 8 hash, C the characters, 1 byte each
2 CONSTANT %WIDE     \ the same with 2 bytes each
3 CONSTANT %ROPE     \ 4 length, 8 left, C right; 0 once it was made flat, and left is the text
5 CONSTANT %SYMBOL   \ 4 its text or 0
6 CONSTANT %SHAPE    \ see jsval.fth
7 CONSTANT %TABLE
8 CONSTANT %VALUES   \ 4 how many, 8 the values
9 CONSTANT %ENV      \ 4 the one outside, 8 the variables, as many as bits 16 to 31 say
A CONSTANT %RAW      \ bytes from 10 on, 4 how many
B CONSTANT %ACC      \ getter and setter: 4 2, 8 the values
10 CONSTANT %PLAIN   \ from here on objects: 4 shape, 8 OVER: more properties, C elements, 10 values
11 CONSTANT %ARRAY   \ 10 length, a value
12 CONSTANT %FUNC    \ 10 xt, 14 info, 18 environment, 20 home, 28 this or fields

\ --- pages of 4 KB. PT: 0 free, 1.. a size, 100 not swept yet, 10000000 a large thing with so many pages, 20000000 the rest of it ---
\ of a large thing, and how far it is behind the first ---
F CONSTANT #SIZES
CREATE GC-STATE
  0 , 0 , 0 , 0 ,                                          \ +00 MARKING, +04 ALIVE, +08 ALLOC-SLOW, +0C HEAP0
  10 , 20 , 30 , 40 , 50 , 60 , 80 , 0A0 , 0C0 , 100 , 140 , 180 , 200 , 300 , 400 , 0 , \ +10 SIZES (0x40)
  0A4 ALLOT                                                \ +50 FREES (0x40), +90 CLASSES (0x44), +D4..F0 (0x20)
GC-STATE 50 + 0A4 ERASE
GC-STATE      CONSTANT MARKING                             \ a collection in steps is under way: things are born marked, stores grey what they overwrite
GC-STATE 04 + CONSTANT ALIVE                               \ bytes found alive
GC-STATE 08 + CONSTANT ALLOC-SLOW                          \ fallback allocator native entry
GC-STATE 0C + CONSTANT HEAP0
GC-STATE 10 + CONSTANT SIZES
GC-STATE 50 + CONSTANT FREES                               \ free cells per size, linked by their second cell
GC-STATE 90 + CONSTANT CLASSES                             \ of a size / 10
GC-STATE 0D4 + CONSTANT PT0
GC-STATE 0D8 + CONSTANT MS0                                \ things marked whose contents were not looked at
GC-STATE 0DC + CONSTANT MS>
GC-STATE 0E0 + CONSTANT MS-END
GC-STATE 0E4 + CONSTANT LOST                               \ there was no room for some: they have 200
GC-STATE 0E8 + CONSTANT HEAP-BYTES
GC-STATE 0EC + CONSTANT STRESS                             \ for tests: collect at each safe point, and spoil what is free
GC-STATE 0F0 + CONSTANT GC-STEPS                           \ 0: all in one stop; -1 in steps of about 1 ms; n (tests): steps of n things
-1 GC-STEPS !
VARIABLE HEAP#
VARIABLE NEAR                      \ where to look for a free page next
VARIABLE SINCE                     \ bytes given out since the last collection
VARIABLE ENOUGH                    \ and when it is time for one
VARIABLE WANT-GC                   \ it is: 1 all of it now, 2 a step
VARIABLE SWEEPING   0 SWEEPING !  \ a collection in steps sweeps what is left of the last one, before it marks
VARIABLE 'GC-FINISH                    \ ( -- ) ends the marking at once
VARIABLE #GCS
: >PAGE   ( p -- a ) C LSHIFT HEAP0 @ + ;
: PAGE-OF ( a -- p ) HEAP0 @ - C RSHIFT ;
: PT      ( p -- a ) 4 * PT0 @ + ;
: PNEXT   ( p -- a ) HEAP# @ + PT ;       \ the next page of the same size, + 1
: SIZE-OF ( class -- n ) 4 * SIZES + @ ;
: SET-CLASSES ( -- ) 41 FOR R@ 1-  0 BEGIN 2DUP SIZE-OF 4 RSHIFT > WHILE 1+ REPEAT  SWAP CLASSES + C! NEXT ;   SET-CLASSES
CREATE TODO  #SIZES 4 * ALLOT              \ pages to sweep, + 1
CREATE DONE  #SIZES 4 * ALLOT              \ the others
VARIABLE 'NO-MEMORY                        \ throws
: NO-MEMORY ( -- ) 'NO-MEMORY @ EXECUTE ;

: RUN-AT? ( k p -- f ) \ k free pages?
  2DUP + HEAP# @ U> IF 2DROP 0 EXIT THEN
  SWAP FOR DUP PT @ IF DROP R> DROP 0 EXIT THEN 1+ NEXT DROP -1 ;
: LOOK    ( k from to -- p -1 | 0 )
  >R BEGIN DUP R@ U< WHILE
    DUP PT @ ?DUP IF FFFFFFF OVER AND SWAP 10000000 AND IF + ELSE DROP 1+ THEN
    ELSE 2DUP RUN-AT? IF NIP R> DROP -1 EXIT THEN 1+ THEN
  REPEAT R> DROP 2DROP 0 ;
\ Keep large source strings and buffers at the high end so that small, long-lived
\ objects do not split the holes left behind when a script finishes loading.
10 CONSTANT HIGH-RUN
: LOOK-DOWN ( k end -- p -1 | 0 )
  0 >R
  BEGIN DUP WHILE
    1- DUP PT @ ?DUP IF
      DUP 20000000 AND IF FFFFFFF AND - ELSE DROP THEN R> DROP 0 >R
    ELSE
      R> 1+ DUP >R 2PICK = IF R> DROP NIP -1 EXIT THEN
    THEN
  REPEAT R> DROP NIP ;
\ In a large heap keep a contiguous upper half for multi-MiB buffers.
\ Fall back to the whole heap if the lower region fills.
: LOOK-HIGH ( k -- p -1 | 0 )
  HEAP# @ 9000 U< 0= OVER 400 U< AND IF
    DUP HEAP# @ 1 RSHIFT LOOK-DOWN IF NIP -1 EXIT THEN
  THEN HEAP# @ LOOK-DOWN ;
VARIABLE PAGE-LOW                       \ no page below it is free
: FIND-RUN ( k -- p -1 | 0 )
  DUP 1 = IF PAGE-LOW @ HEAP# @ LOOK DUP IF OVER 1+ PAGE-LOW ! THEN EXIT THEN
  DUP HIGH-RUN U< 0= IF LOOK-HIGH EXIT THEN
  DUP NEAR @ HEAP# @ LOOK IF NIP -1 ELSE 0 HEAP# @ LOOK THEN ;
: COUNT-IT ( n -- ) SINCE +!  SINCE @ MARKING @ SWEEPING @ OR IF 4000 ELSE ENOUGH @ THEN U> IF 2 WANT-GC ! 1 JCTX ! THEN ;   \ a step each 16 KB

: THREAD-ON ( a class -- ) 4 * FREES + 2DUP @ SWAP 4 + ! ! ;
: SPOIL   ( a class -- ) STRESS @ IF SIZE-OF 3 RSHIFT 1- >R 8 + >R BADBAD BADBAD R> R> VFILL ELSE 2DROP THEN ;
VARIABLE SW-P   VARIABLE SW-C   VARIABLE SW-SIZE   VARIABLE SW-LIVE
: DEAD    ( a -- ) 0 OVER !  DUP SW-C @ SPOIL  SW-C @ THREAD-ON ;
S" SWEEP-FAST" FIND CONSTANT SWEEP-FAST?
: SWEEP-PAGE ( p class -- ) \ dead cells go to the list of their size; if none is alive the page is free
  DUP SW-C ! SIZE-OF SW-SIZE !  SW-P !  0 SW-LIVE !  SW-C @ 4 * FREES + @ >R
  SWEEP-FAST? STRESS @ 0= AND IF
    SW-P @ >PAGE SW-SIZE @ 1000 OVER U/MOD NIP R@ SWEEP-FAST? 4 + @ EXECUTE
    SW-LIVE ! SW-C @ 4 * FREES + !
  ELSE
    SW-P @ >PAGE 1000 SW-SIZE @ U/MOD NIP FOR
      DUP @ DUP 100 AND IF 100 - OVER ! 1 SW-LIVE +! ELSE DROP DUP DEAD THEN  SW-SIZE @ +
    NEXT DROP
  THEN
  SW-LIVE @ IF R> DROP  SW-C @ 4 * DONE + DUP @ SW-P @ PNEXT !  SW-P @ 1+ SWAP !  SW-C @ 1+ SW-P @ PT !
    1000 SW-LIVE @ SW-SIZE @ * - COUNT-IT
  ELSE R> SW-C @ 4 * FREES + !  0 SW-P @ PT !  SW-P @ PAGE-LOW @ UMIN PAGE-LOW ! THEN ;
: SWEEP-ONE ( class -- f ) \ a page that waits for it, if there is one
  DUP 4 * TODO + DUP @ ?DUP 0= IF 2DROP 0 EXIT THEN
  1- DUP PNEXT @ ROT !  SWAP SWEEP-PAGE -1 ;
VARIABLE LG-AT   -1 LG-AT !         \ the next page where a large thing may be dead, or -1: they are all swept
S" JS-ZERO" FIND CONSTANT JS-ZERO?
: ZERO-MEM ( a u -- ) JS-ZERO? IF JS-ZERO? 4 + @ EXECUTE ELSE ERASE THEN ;
: LARGE-ONE ( -- f ) \ sweeps the large thing at LG-AT, or steps over a page that is none: more to do?
  LG-AT @ DUP 0< IF DROP 0 EXIT THEN  DUP HEAP# @ U< 0= IF DROP -1 LG-AT ! 0 EXIT THEN
  DUP PT @ DUP 10000000 AND IF  FFFFFFF AND ( p k )
    OVER >PAGE DUP @ DUP 100 AND IF 100 - SWAP ! ELSE 2DROP 2DUP SWAP PT SWAP 4 * ZERO-MEM  OVER PAGE-LOW @ UMIN PAGE-LOW ! THEN +
  ELSE DROP 1+ THEN  LG-AT ! -1 ;
: SWEEP-LARGE ( -- ) BEGIN LARGE-ONE 0= UNTIL ;
: SWEEP-ALL ( -- ) SWEEP-LARGE #SIZES FOR BEGIN R@ 1- SWEEP-ONE 0= UNTIL NEXT ;
: NEED-RUN ( k -- p )
  DUP FIND-RUN IF NIP EXIT THEN  MARKING @ IF 'GC-FINISH @ EXECUTE THEN  SWEEP-ALL  FIND-RUN 0= IF NO-MEMORY THEN ;
: NEW-PAGE ( class -- )
  1 NEED-RUN  SW-P !  SW-C !
  SW-C @ 1+ SW-P @ PT !  SW-C @ 4 * DONE + DUP @ SW-P @ PNEXT !  SW-P @ 1+ SWAP !
  SW-P @ >PAGE  1000 SW-C @ SIZE-OF U/MOD NIP FOR DUP DEAD SW-C @ SIZE-OF + NEXT DROP  1000 COUNT-IT ;
: REFILL  ( class -- )
  BEGIN DUP 4 * FREES + @ 0= WHILE DUP SWEEP-ONE 0= IF DUP NEW-PAGE THEN REPEAT DROP ;
: LARGE   ( n -- a )
  DUP 10000000 U> IF NO-MEMORY THEN  DUP COUNT-IT  FFF + C RSHIFT DUP NEED-RUN   ( k p )
  OVER HIGH-RUN U< IF 2DUP + NEAR ! THEN  OVER 10000000 OR OVER PT !
  SWAP 1- FOR 20000000 R@ OR OVER R@ + PT ! NEXT  >PAGE ;
: SPACE-OF ( a -- n ) PAGE-OF PT @ DUP 10000000 AND IF C LSHIFT ELSE FF AND 1- SIZE-OF THEN ;
: BLACK?  ( a -- f ) \ made now, is it marked? While marking all are; while large ones wait for LG-AT, those after it
  MARKING @ IF DROP -1 EXIT THEN  PAGE-OF DUP PT @ 10000000 AND 0= LG-AT @ 0< OR IF DROP 0 EXIT THEN  LG-AT @ U< 0= ;
: ALLOC   ( n kind -- a ) \ at least n bytes, all 0 but the first cell
  >R  DUP 400 U> IF DUP F + -10 AND SWAP LARGE ELSE
    F + 4 RSHIFT CLASSES + C@ DUP 4 * FREES +  DUP @ 0= IF OVER REFILL THEN
    DUP @ DUP 4 + @ ROT !  SWAP SIZE-OF SWAP THEN                          ( size a )
  SWAP 3 RSHIFT OVER >R >R >R 0 0 R> R> VFILL R>  R> OVER BLACK? IF 100 OR OVER SPACE-OF ALIVE +! THEN OVER ! ;

\ The ARM allocator can use an existing free cell without going through
\ refill, page accounting or the generic clearing loop.
: FAST-ALLOCATION ( -- )
  S" ARM-ALLOC" FIND 0<> ['] ALLOC @ 5 = AND IF ['] ALLOC 4 + ALLOC-SLOW ! S" : ALLOC ARM-ALLOC ;" EVALUATE THEN ;
FAST-ALLOCATION

\ --- marking ---
: MS-TOP  ( -- a ) STRESS @ GC-STEPS @ AND IF MS0 @ 100 + ELSE MS-END @ THEN ;   \ tests in steps fill it soon, and must find again what it lost
VARIABLE ROOTS   0 ROOTS !         \ variables with an address in the heap, or 0
: ROOT    ( "name" -- ) CREATE HERE 0 , ROOTS @ , ROOTS ! ;
: IN-PAGES? ( a -- f ) HEAP0 @ - HEAP# @ C LSHIFT U< ;
\ Check the address before touching a header, even when the value has a pointer tag.
: MARK    ( a -- )
  DUP F AND IF DROP EXIT THEN DUP IN-PAGES? 0= IF DROP EXIT THEN
  DUP @ DUP 100 AND IF 2DROP EXIT THEN  2DUP 100 OR SWAP !  OVER SPACE-OF ALIVE +!
  FF AND 3 < IF DROP EXIT THEN
  MS> @ MS-TOP U< IF MS> @ ! 4 MS> +! ELSE DUP @ 200 OR SWAP ! 1 LOST ! THEN ;
: FAST-MARK ( -- )
  S" ARM-MARK" FIND 0<> IF S" : MARK ARM-MARK ;" EVALUATE THEN ;
FAST-MARK
: ?MARK   ( a|0 -- ) ?DUP IF MARK THEN ;
: MARK-VALUES ( a n -- ) FOR DUP 4 + @ POINTER? IF DUP @ ?MARK THEN 8 + NEXT DROP ;
: MARK-LIST ( a -- ) DUP 8 + SWAP 4 + @ MARK-VALUES ;
CREATE SCANS 10 4 * ALLOT          \ for each kind below 10 who marks what it has ( a -- )
: SCANS!  ( xt kind -- ) 4 * SCANS + ! ;
' DROP DUP 4 SCANS! DUP %RAW SCANS! DUP %TABLE SCANS! DROP
: SCAN-ROPE ( a -- ) DUP 8 + @ ?MARK C + @ ?MARK ;                       ' SCAN-ROPE %ROPE SCANS!
: SCAN-SYMBOL ( a -- ) 4 + @ ?MARK ;                                     ' SCAN-SYMBOL %SYMBOL SCANS!
' MARK-LIST %VALUES SCANS!   ' MARK-LIST %ACC SCANS!
: SCAN-ENV ( a -- ) DUP 4 + @ ?MARK  DUP 8 + SWAP @ 10 RSHIFT MARK-VALUES ;   ' SCAN-ENV %ENV SCANS!
: SCAN-OBJECT ( a -- )
  DUP 4 + @ ?MARK  DUP 8 + @ ?MARK  DUP C + @ ?MARK  DUP 10 + SWAP @ 10 RSHIFT FF AND MARK-VALUES ;
1C CONSTANT %HOST                  \ an object with something of others in it, see jshost.fth
VARIABLE 'SCAN-HOST                \ ( a -- )
: SCAN    ( a -- ) DUP @ FF AND DUP F > IF %HOST = IF DUP 'SCAN-HOST @ EXECUTE THEN SCAN-OBJECT ELSE 4 * SCANS + @ EXECUTE THEN ;
VARIABLE GC-BUDGET                    \ how many things DRAIN-SOME may still look at
: DRAIN-FORTH ( -- ) BEGIN MS> @ MS0 @ U> GC-BUDGET @ AND WHILE -1 GC-BUDGET +!  -4 MS> +!  MS> @ @ SCAN REPEAT ;
S" DRAIN-FAST" FIND CONSTANT DRAIN-FAST?   \ js64.fth has it in machine code, for all kinds but the rare ones; its xt is read late
CREATE GCB 28 ALLOT   0 GCB 18 + !  \ for it: HEAP0 PT0 MS0 MS> MS-END ALIVE LOST SIZES GC-BUDGET heap bytes
VARIABLE NO-FAST  0 NO-FAST !   \ for tests: the one in Forth
: DRAIN-SOME ( n -- ) GC-BUDGET !  DRAIN-FAST? 0= NO-FAST @ OR IF DRAIN-FORTH EXIT THEN
  BEGIN HEAP0 @ GCB !  PT0 @ GCB 4 + !  MS0 @ GCB 8 + !  MS> @ GCB C + !  MS-TOP GCB 10 + !  ALIVE @ GCB 14 + !  SIZES GCB 1C + !
    GC-BUDGET @ GCB 20 + !  HEAP# @ C LSHIFT GCB 24 + !  GCB DRAIN-FAST? 4 + @ EXECUTE  GCB 20 + @ GC-BUDGET !
    GCB C + @ MS> !  GCB 14 + @ ALIVE !  GCB 18 + @ IF 1 LOST !  0 GCB 18 + ! THEN
  ?DUP WHILE SCAN  GC-BUDGET @ IF -1 GC-BUDGET +! THEN REPEAT ;
: DRAIN   ( -- ) -1 DRAIN-SOME ;
: RESCUE  ( a -- ) DUP @ 200 AND IF DUP @ 200 - OVER ! SCAN DRAIN ELSE DROP THEN ;
VARIABLE EACH-XT
: EACH-CELL ( a size -- ) \ in a page
  1000 OVER U/MOD NIP FOR 2DUP >R >R DROP EACH-XT @ EXECUTE R> R> TUCK + SWAP NEXT 2DROP ;
: EACH-THING ( xt -- ) \ ( a -- ) with every cell and every large thing
  EACH-XT !  0 BEGIN DUP HEAP# @ U< WHILE
    DUP PT @ DUP 10000000 AND IF OVER >PAGE EACH-XT @ EXECUTE  FFFFFFF AND + ELSE
      ?DUP IF 1- SIZE-OF OVER >PAGE SWAP EACH-CELL THEN 1+ THEN
  REPEAT DROP ;
VARIABLE 'MARK-MORE                \ ( -- ) what other files keep; and forget what only they still know
VARIABLE 'FORGET-DEAD
VARIABLE JS0                       \ where the JS stack starts
\ Forth's own stacks may have addresses, too, also ones into the middle, and other numbers: all is alive that they could mean
VARIABLE SP-FROM   VARIABLE RP-FROM \ where a script began
: MARK-MAYBE ( x -- )
  HEAP0 @ - DUP HEAP# @ C LSHIFT U< 0= IF DROP EXIT THEN  DUP C RSHIFT DUP PT @                   ( offset p k )
  DUP 30000000 AND IF DUP 20000000 AND IF FFFFFFF AND - ELSE DROP THEN >PAGE MARK DROP EXIT THEN
  DUP 0= IF 2DROP DROP EXIT THEN
  FF AND 1- SIZE-OF >R >PAGE SWAP FFF AND R@ U/MOD NIP                      ( page i )
  DUP 1+ R@ * 1000 > IF R> 2DROP DROP EXIT THEN  R> * + DUP @ IF MARK ELSE DROP THEN ;
: MARK-STACK ( from to -- ) BEGIN 2DUP U< WHILE OVER @ MARK-MAYBE SWAP 4 + SWAP REPEAT 2DROP ;
: MARK-ROOTS ( -- )
  JS0 @ JSP@ OVER - 3 RSHIFT MARK-VALUES  SP@ SP-FROM @ MARK-STACK  RP@ RP-FROM @ MARK-STACK
  ROOTS @ BEGIN ?DUP WHILE DUP @ ?MARK 4 + @ REPEAT  'MARK-MORE @ EXECUTE ;
\ A collection in steps marks what was alive when it began (the roots then), and what is made meanwhile. A store into
\ the heap that overwrites an address gives it to MARK first (V! HP! GREY-VALUES), so nothing that was reachable then
\ is lost by being moved behind what is marked already. Pages are swept after it, when they are needed
VARIABLE NO-BARRIER  0 NO-BARRIER ! \ for tests, which must fail then
: GREYING ( -- a ) JCTX 10 + ;      \ -1 while stores must grey; machine code looks there, too
: GC-START ( -- ) SWEEP-ALL  0 ALIVE !  0 LOST !  MS0 @ MS> !  0 SWEEPING !  1 MARKING !  NO-BARRIER @ 0= GREYING !  MARK-ROOTS ;
VARIABLE RS-AT   -1 RS-AT !         \ the next page of a search in steps for what the full mark stack lost, or -1
: GC-END  ( -- ) RS-AT @ 0< 0= IF 1 LOST ! THEN  -1 RS-AT !  \ a search that GC-FINISH cuts short is done again here, at once
  BEGIN LOST @ WHILE 0 LOST ! ['] RESCUE EACH-THING REPEAT
  'FORGET-DEAD @ EXECUTE  0 LG-AT !  0 PAGE-LOW !  0 MARKING !  0 GREYING !
  #SIZES FOR R@ 1- 4 * DUP DONE + DUP @ SWAP 0 SWAP !  OVER TODO + !  FREES + 0 SWAP ! NEXT
  0 SINCE !  1 #GCS +!
  HEAP# @ C LSHIFT ALIVE @ - 1 RSHIFT  ALIVE @ 100000 MAX UMIN 10000 MAX
  \ A sparse heap can have much more address space than physical RAM.
  HEAP# @ 9000 U< 0= IF 800000 UMIN THEN ENOUGH ! ;
: GC-FINISH  ( -- ) MARKING @ 0= IF GC-START THEN DRAIN GC-END  GC-STEPS @ 0= IF SWEEP-LARGE THEN ;
: SOON    ( -- t ) GC-STEPS @ 0< IF HZ 3E8 / ELSE -1 THEN TICKS + ;   \ when a step ends: in 1 ms; for tests in steps of n, after one page
: A-WHILE ( -- ) SOON BEGIN 80 DRAIN-SOME  MS> @ MS0 @ = OVER TICKS - 0< OR UNTIL DROP ;
: SWEPT?  ( -- f ) \ sweeps for a while: are all pages swept, so that marking may begin?
  SOON  BEGIN LARGE-ONE WHILE DUP TICKS - 0< IF DROP 0 EXIT THEN REPEAT  #SIZES FOR BEGIN R@ 1- SWEEP-ONE WHILE DUP TICKS - 0< IF DROP R> DROP 0 EXIT THEN REPEAT NEXT DROP -1 ;
: RESCUE1 ( a -- ) DUP @ 200 AND IF DUP @ 200 - OVER ! SCAN ELSE DROP THEN ;
: RESCUE-SOME ( -- f ) \ looks for what was lost a while, a page at a time: is none left?
  RS-AT @ 0< IF LOST @ 0= IF -1 EXIT THEN  0 LOST !  0 RS-AT ! THEN  ['] RESCUE1 EACH-XT !
  SOON  RS-AT @ BEGIN DUP HEAP# @ U< WHILE
    DUP PT @ DUP 10000000 AND IF OVER >PAGE RESCUE1  FFFFFFF AND + ELSE   \ a large thing made since the last step may cover RS-AT:
      DUP 20000000 AND IF DROP 1+ ELSE ?DUP IF 1- SIZE-OF OVER >PAGE SWAP EACH-CELL THEN 1+ THEN THEN   \ its other pages are none of small things
    BEGIN MS> @ MS0 @ = 0= WHILE 80 DRAIN-SOME OVER TICKS - 0< IF RS-AT ! DROP 0 EXIT THEN REPEAT
    OVER TICKS - 0< IF RS-AT ! DROP 0 EXIT THEN
  REPEAT 2DROP -1 RS-AT !  0 ;
: GC-STEP    ( -- ) 0 SINCE !  MARKING @ 0= IF 1 SWEEPING !  SWEPT? IF GC-START THEN EXIT THEN
  GC-STEPS @ DUP 0< IF DROP A-WHILE ELSE DRAIN-SOME THEN  MS> @ MS0 @ = IF RESCUE-SOME IF GC-END THEN THEN ;
\ the barrier. Outside a collection in steps it costs a test
: GREY    ( a|0 -- ) GREYING @ IF ?MARK ELSE DROP THEN ;              \ what a weak table gives back
: HP!     ( a|0 addr -- ) GREYING @ IF DUP @ ?MARK THEN ! ;           \ a field of the heap with an address or 0
\ V! from here on: all files after this one store values with the barrier. Only into the pages: what a value in a block
\ is, is right. The JS stack and the constants were roots when it began; a place above JSP may hold an old address
: V!      ( v a -- ) GREYING @ IF DUP IN-PAGES? IF DUP 4 + @ POINTER? IF DUP @ ?MARK THEN THEN THEN V! ;
VARIABLE 'V!-SLOW   0 'V!-SLOW !
: FAST-V! ( -- )
  S" ARM-V!" FIND 0<> ['] V! @ 5 = AND IF ['] V! 4 + 'V!-SLOW ! S" : V! ARM-V! ;" EVALUATE THEN ;
FAST-V!
: GREY-VALUES ( a n -- ) GREYING @ IF MARK-VALUES ELSE 2DROP THEN ; \ before they are overwritten
VARIABLE GC-WORST   VARIABLE GC-ALL     \ TICKS the longest stop took, and all together
: GC-TIMED   ( xt -- ) TICKS >R EXECUTE  TICKS R> - DUP GC-ALL +!  GC-WORST @ MAX GC-WORST ! ;
: ALL-NOW ( -- ) ['] GC-FINISH GC-TIMED ;   ' ALL-NOW 'GC-FINISH !   \ when memory runs out while marking: a stop, too
: COLLECT ( -- ) \ only at a safe point
  WANT-GC @ 1 = GC-STEPS @ 0= OR IF ['] GC-FINISH ELSE ['] GC-STEP THEN GC-TIMED  0 WANT-GC ! ;

\ --- the memory: JS stack, mark stack, then other places, then pages ---
VARIABLE FREE-AT   VARIABLE FREE-END
: SPACE-FOR ( n -- a ) \ for good
  FREE-AT @ SWAP FFF + -1000 AND FREE-AT +!  FREE-AT @ FREE-END @ U> IF S" JS: too little memory" ERROR THEN ;
40000 CONSTANT STACK#              \ 32768 values
: OPEN-HEAP ( a n -- )
  JCTX 40 ERASE  'V!-SLOW @ JCTX 20 + !  GC-STATE JCTX 24 + !  OVER + -1000 AND FREE-END !  FFF + -1000 AND FREE-AT !
  STACK# SPACE-FOR DUP JS0 !  DUP JSP! DUP FP!  STACK# + 800 - JCTX 4 + !
  40000 SPACE-FOR DUP MS0 ! DUP MS> !  40000 + MS-END !
  ROOTS @ BEGIN ?DUP WHILE 0 OVER ! 4 + @ REPEAT
  FREES #SIZES 4 * ERASE  TODO #SIZES 4 * ERASE  DONE #SIZES 4 * ERASE ;
: OPEN-PAGES ( -- ) \ all that is left
  FREE-END @ FREE-AT @ - 1008 U/MOD NIP 1- DUP HEAP# ! C LSHIFT HEAP-BYTES !
  FREE-AT @ PT0 !  PT0 @ HEAP# @ 8 * ZERO-MEM  PT0 @ HEAP# @ 8 * + FFF + -1000 AND HEAP0 !
  0 NEAR !  0 PAGE-LOW !  0 SINCE !  0 WANT-GC !  0 SWEEPING !  0 MARKING !  -1 LG-AT !  -1 RS-AT !  0 #GCS !  0 GC-WORST !  0 GC-ALL !  HEAP# @ C LSHIFT 1 RSHIFT 400000 UMIN ENOUGH ! ;
