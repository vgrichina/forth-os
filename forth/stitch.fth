\ stitch.fth: makes machine code of colon definitions, for any CPU. After NATIVE-ON a
\ definition is first compiled as always, to cells, so every IMMEDIATE word works.
\ Then ; pastes the machine code of its cells one after another: the VM's own opcodes and
\ CODE words without their last jump, and pieces from the table in stitch64.fth or
\ stitch86.fth, which comes before this. After each piece the stacks are as the VM has
\ them. The result is a word that starts with NATIVE, so threaded code can call it:
\   cells .. EXIT | FEEDF00D | address of the cells | xt: NATIVE | machine code
\ Three things make it fast:
\   a constant goes into the piece for the cell after it, if there is a #PIECE for that;
\   a pop soon after a push: both become a move between registers, see JOIN;
\   a comparison before IF, WHILE or UNTIL: no flag is made, only the jump.
\ Return addresses are on the return stack, but R> must not take the caller's.

\ --- the last piece ---
VARIABLE LIT>                      \ where it starts, if it is a constant, or 0
VARIABLE JOIN0                     \ JOIN before that
VARIABLE HEAD                      \ where the last label is: jumps come in here
: FORGET  0 JOIN ! 0 LIT> ! ;
180000 CONSTANT P-TAB   VARIABLE P-SEEN   -1 P-SEEN !
: P-HASH  ( cell kind -- slot ) OVER 4 RSHIFT XOR XOR FF AND ;
: P-FILL  ( -- )
  P-TAB 400 ERASE  PIECES @ DUP P-SEEN !
  BEGIN DUP WHILE
    DUP DUP 8 + @ OVER 4 + @ P-HASH
    BEGIN DUP 4 * P-TAB + @ WHILE 1+ FF AND REPEAT
    4 * P-TAB + !  @
  REPEAT DROP ;
: PIECE?  ( cell kind -- cell piece | cell 0 )
  PIECES @ P-SEEN @ = 0= IF P-FILL THEN
  >R DUP R@ P-HASH SWAP
  BEGIN OVER 4 * P-TAB + @ ?DUP WHILE
    2DUP 8 + @ = OVER 4 + @ R@ = AND IF ROT DROP R> DROP EXIT THEN
    DROP SWAP 1+ FF AND SWAP
  REPEAT NIP R> DROP 0 ;
: CODE>   ( piece -- a end ) DUP 14 + @ 4 + SWAP C + @ ;
: SINGLE  ( cell -- )
  0 LIT> !  0 PIECE? ?DUP IF NIP CODE> ELSE SLOT THEN PASTE DROP ;
: LIT,    ( n -- ) N# !  JOIN @ JOIN0 !  HERE 1 SINGLE LIT> ! ;
: FLAG    ( -- f ) HERE HEAD @ = 0=  HERE FLAG? AND ;  \ is one just made?
: WITHDRAW LIT> @ DP !  JOIN0 @ JOIN ! ;                \ the constant
: MERGE   ( cell piece -- f ) \ the cell, with N# in it; 0: that does not fit
  OVER D = N# @ 0= AND IF 2DROP -1 EXIT THEN                     \ 0 +
  OVER 12 = N# @ 0= AND FLAG AND IF INVERT 2DROP -1 EXIT THEN    \ < 0=
  NIP CODE> PASTE ;
: PAIR    ( cell -- f ) \ paste it together with the constant before it, if possible
  LIT> @ IF 1 PIECE? ?DUP IF
    WITHDRAW MERGE DUP IF 0 LIT> ! ELSE WITHDRAW N# @ LIT, THEN EXIT
  THEN THEN DROP 0 ;

\ --- calls ---
VARIABLE BODY   VARIABLE BODY>     \ the cells of the new word
VARIABLE START#                    \ its xt
VARIABLE CALLED                    \ it has calls, so it must save its return address
FEEDF00D CONSTANT MAGIC
: GO      ( xt -- ) BL, 1 CALLED ! FORGET ;
: CALL,   ( xt -- ) DUP @ 5 = IF GO ELSE XT, ['] THREAD GO THEN ;
: COPY    ( xt -- f ) \ paste a CODE word, if that is possible
  CODE? DUP IF
    SWAP JOIN @ IF POP? IF JOINED THEN THEN
    BEGIN 2DUP = 0= WHILE COUNT C, REPEAT 2DROP  TAIL FORGET -1 THEN ;
\ A short word without loops or ELSE that leaves our return stack alone replaces its call
VARIABLE FAR   VARIABLE DEEP   VARIABLE SELF
: NO?     ( a cell -- f ) \ the cell at a forbids it
  SWAP DUP 4 + @ U< 0=  OVER 3 = AND                   \ a loop
  OVER SELF @ = OR  OVER 2 = OR  OVER ['] RP@ = OR  OVER ['] RP! = OR
  OVER A = IF 1 DEEP +! THEN  OVER B = IF -1 DEEP +! THEN
  SWAP C = DEEP @ 0= AND OR  DEEP @ 0< OR ;
: INLINE? ( cells -- cells end | 0 )
  DUP SELF !  DUP FAR !  0 DEEP !  DUP E FOR
    DUP @ DUP 0= IF DROP DUP FAR @ U< IF 2DROP 0 THEN R> DROP EXIT THEN
    2DUP NO? IF R> 2DROP 2DROP 0 EXIT THEN
    DUP 3 = IF OVER 4 + @ FAR @ MAX FAR ! THEN
    DUP 1 = SWAP 3 = OR IF 4 + THEN 4 +          \ LIT and 0BRANCH have an operand
  NEXT 2DROP 0 ;
VARIABLE 'WALK
: WORD,   ( xt -- )
  0 PIECE? ?DUP IF NIP 0 LIT> ! CODE> PASTE DROP EXIT THEN
  DUP BODY @ = IF DROP START# @ GO EXIT THEN           \ RECURSE
  DUP @ 5 = IF
    DUP 8 - @ MAGIC = IF DUP 4 - @ ELSE DUP COPY IF DROP EXIT THEN 0 THEN
  ELSE DUP THEN                    ( xt cells | xt 0 )
  DUP IF INLINE? THEN ?DUP IF ROT DROP 'WALK @ EXECUTE ELSE CALL, THEN ;

\ --- labels: per cell of the body its code address, or first: 0, 1 = jumps come here,
\ 2 = from below. Every jump is listed with its target, and aimed at the end ---
180400 CONSTANT LABELS   VARIABLE LAB   VARIABLE LAB>
1C0000 CONSTANT JUMPS    VARIABLE JUMPS>
VARIABLE FROM   VARIABLE TO   VARIABLE IP   VARIABLE FRAME
: LABEL   ( a -- label ) FROM @ - LAB @ + ;
: OPERAND ( -- n ) IP @ @ 4 IP +! ;
: JUMP,   ( to condition -- ) JUMP  JUMPS> @ !  HERE JUMPS> @ 4 + !  8 JUMPS> +! ;
: STRING? ( to -- f ) \ a branch just before IP jumps over data, not code: there comes LIT with the address of that data
  DUP IP @ U< OVER TO @ U< 0= OR IF DROP 0 EXIT THEN
  DUP @ 1 =  SWAP 4 + @ IP @ = AND  IP @ LABEL @ 0= AND ;
: SCAN    \ find the labels
  BEGIN IP @ TO @ U< WHILE
    OPERAND  DUP 1 = IF 4 IP +! THEN
    DUP 2 = OVER 3 = OR IF
      OPERAND SWAP 2 = OVER STRING? AND IF IP !
      ELSE DUP IP @ U< IF 2 ELSE 1 THEN SWAP LABEL DUP @ ROT MAX SWAP ! THEN
    ELSE DROP THEN
  REPEAT FROM @ IP ! ;
: PLACE   ( a -- )
  LABEL DUP @  HERE ROT !  DUP IF FORGET HERE HEAD ! THEN
  2 = IF TICK?, 1 CALLED ! THEN ;
: CELL,   ( cell -- )
  DUP 0= IF DROP FRAME @ IF LEAVE, THEN RET, EXIT THEN
  DUP 1 = IF DROP OPERAND LIT, EXIT THEN
  DUP 2 = IF DROP OPERAND DUP STRING? IF IP ! ELSE ALWAYS JUMP, THEN EXIT THEN
  DUP 3 = IF
    FLAG IF DROP ELSE SINGLE THEN  /FLAG NEGATE DP +!  COND  7 SINGLE    \ keep the flags, DROP
    OPERAND SWAP JUMP, EXIT THEN
  DUP 4 = IF SINGLE ['] THREAD GO EXIT THEN
  DUP PAIR IF DROP EXIT THEN
  DUP 18 U< IF SINGLE ELSE WORD, THEN ;
VARIABLE ROOM-LIM   -1 ROOM-LIM !   VARIABLE ROOM-OVER   0 ROOM-OVER !
: WALK    ( from to -- )
  IP @ >R FROM @ >R TO @ >R LAB @ >R JUMPS> @ >R
  TO !  DUP FROM ! IP !
  LAB> @ LAB !  TO @ FROM @ - 4 +  LAB @ OVER ERASE  LAB> +!  SCAN
  BEGIN IP @ TO @ U< WHILE
    HERE ROOM-LIM @ U< 0= IF -1 ROOM-OVER ! R> JUMPS> ! LAB @ LAB> ! R> LAB ! R> TO ! R> FROM ! R> IP ! EXIT THEN
    IP @ PLACE OPERAND CELL,
  REPEAT  TO @ PLACE
  BEGIN JUMPS> @ R@ = 0= WHILE
    -8 JUMPS> +!  JUMPS> @ DUP @ LABEL @ SWAP 4 + @ AIM REPEAT R> DROP
  LAB @ LAB> !  R> LAB ! R> TO ! R> FROM ! R> IP ! ;
' WALK 'WALK !

\ --- whole words ---
VARIABLE STITCH?   0 STITCH? !
VARIABLE ENTRY                     \ the word
\ Where a CPU is slow at writes near machine code, ROOM is not 0: then code goes to pages of
\ its own in the dictionary, at least ROOM bytes of them, with data before and behind
VARIABLE ROOM0   VARIABLE ROOM>   VARIABLE ROOM-END   0 ROOM-END !
VARIABLE OWNER   0 OWNER !         \ the first word with code there
VARIABLE KEPT                      \ where the dictionary goes on
VARIABLE LONGEST                   \ the end of the first try in MAKE, which may be longer than the second
: KNOWN?  ( entry -- f ) \ not forgotten?
  LATEST @ BEGIN 2DUP U< WHILE @ REPEAT = ;
PIECES @ CONSTANT PIECES0
VARIABLE P-OK-P  0 P-OK-P !
VARIABLE P-OK-L  0 P-OK-L !
VARIABLE P-OK-N  0 P-OK-N !
: P-REACH? ( -- f )
  PIECES @ P-OK-P @ = 0= IF 0 EXIT THEN
  LATEST @ 5 FOR DUP P-OK-L @ = IF @ P-OK-N @ = R> DROP EXIT THEN DUP 0= IF R> 2DROP 0 EXIT THEN @ NEXT DROP 0 ;
: PIECES? \ forget those of a program that is gone. Each has a hidden word behind its 4 cells
  PIECES @ PIECES0 = IF EXIT THEN
  P-REACH? IF LATEST @ DUP P-OK-L ! @ P-OK-N ! EXIT THEN
  PIECES @ 10 + DUP KNOWN? SWAP 8 + C@ 40 AND AND IF
    PIECES @ P-OK-P !  LATEST @ DUP P-OK-L ! @ P-OK-N ! EXIT THEN
  0 P-OK-P !
  LATEST @ BEGIN DUP PIECES0 U< IF DROP PIECES0 PIECES ! EXIT THEN
    DUP 8 + C@ 40 AND 0= WHILE @ REPEAT  10 - PIECES ! ;
VARIABLE O-OK-O  0 O-OK-O !
VARIABLE O-OK-L  0 O-OK-L !
VARIABLE O-OK-N  0 O-OK-N !
: O-REACH? ( -- f )
  OWNER @ O-OK-O @ = 0= IF 0 EXIT THEN
  LATEST @ 5 FOR DUP O-OK-L @ = IF @ O-OK-N @ = R> DROP EXIT THEN DUP 0= IF R> 2DROP 0 EXIT THEN @ NEXT DROP 0 ;
: OURS?   ( -- f ) \ neither read-only by now nor forgotten, with its owner
  OWNER @ 4 + @ ROOM0 @ ROOM-END @ WITHIN  ROOM0 @ SEALED @ U< 0= AND 0= IF 0 EXIT THEN
  O-REACH? IF LATEST @ DUP O-OK-L ! @ O-OK-N ! -1 EXIT THEN
  OWNER @ KNOWN? DUP IF OWNER @ O-OK-O ! LATEST @ DUP O-OK-L ! @ O-OK-N ! THEN ;
: ENTER   ( size -- ) \ the dictionary goes on in a room with so much space
  DUP ROOM-END @ ROOM> @ - >  OURS? 0= OR IF
    HERE FFF + -1000 AND DUP ROOM0 ! ROOM> !  ENTRY @ OWNER !
    FFF + -1000 AND ROOM MAX ROOM0 @ + DUP ROOM-END !  HERE - ALLOT
  ELSE DROP THEN  HERE KEPT !  ROOM> @ DP ! ;
: GENERATE ( frame -- )
  FRAME !  START# @ DP !  5 ,  0 CALLED !  FORGET  LABELS LAB> !  JUMPS JUMPS> !
  FRAME @ IF ENTER, THEN  BODY @ BODY> @ WALK ;
: MAKE    ( cells -- ) \ from BODY to BODY>; cells: 0 if they will not stay
  ALIGN  MAGIC , ,  HERE START# !
  1 GENERATE  HERE ROOM-LIM @ U< 0= IF -1 ROOM-OVER ! EXIT THEN
  ROOM-OVER @ IF EXIT THEN
  HERE LONGEST !  CALLED @ 0= IF 0 GENERATE THEN  ALIGN ;
: STITCH  ( cells entry -- )
  ENTRY !  PIECES?  ROOM IF
    OURS? ROOM-END @ ROOM> @ - 200 U< 0= AND IF
      HERE KEPT !  ROOM> @ DP !  ROOM-END @ 100 - ROOM-LIM !  0 ROOM-OVER !
      DUP MAKE  -1 ROOM-LIM !
      ROOM-OVER @ 0= IF DROP HERE ROOM> ! KEPT @ DP !  START# @ ENTRY @ 4 + CORE! EXIT THEN
      0 ROOM-OVER !  KEPT @ DP !
    THEN
    HERE  OVER MAKE  LONGEST @ OVER - 3 + SWAP DP !  ENTER        \ once to see how long it is
    MAKE  HERE ROOM> !  KEPT @ DP !
  ELSE MAKE START# @ HERE SYNC THEN  START# @ ENTRY @ 4 + CORE! ;
: FAST-AT ( entry -- )
  DUP ENTRY !  4 + @ DUP @ 5 = IF DROP EXIT THEN  BODY !
  HERE LATEST @ BEGIN ENTRY @ OVER U< WHILE NIP DUP @ REPEAT DROP DUP BODY> !
  BODY @ - 8 U< IF EXIT THEN
  0 ENTRY @ STITCH  START# @ BODY @ CORE!  0 BODY @ 4 + CORE! ;
: ?FAST   ( "name" -- ) PARSE-NAME FIND ?DUP IF FAST-AT THEN ;
\ --- what stays visible ---
: NATIVE-ON  1 STITCH? ! ;
: NATIVE-OFF 0 STITCH? ! ;
: PIECE   PIECES? PIECE ;                  \ programs may have pieces for their CODE words
: #PIECE  PIECES? #PIECE ;
: FAST    ( "name" -- ) \ for a word that is there already, and its old callers too
  PARSE-NAME FIND FAST-AT ;
: ;
  [COMPILE] ;  ALIVE  STITCH? @ IF
    LATEST @ DUP 4 + @ DUP BODY !  HERE BODY> !  SWAP STITCH THEN ; IMMEDIATE
FAST , FAST C, FAST KNOWN? FAST P-HASH FAST P-FILL FAST PIECE? FAST PASTE FAST CODE?
?FAST IMM12 ?FAST PAGES ?FAST LOW12 ?FAST LOW/4 ?FAST LEFT ?FAST RIGHT ?FAST ONES ?FAST CONST, ?FAST HOLE ?FAST FIXED?
FAST JOINED FAST SLOT FAST POP? FAST FLAG? FAST INVERT FAST COND FAST JUMP FAST AIM
FAST ENTER, FAST LEAVE, FAST RET, FAST BL, FAST XT, FAST TICK?,
FAST FORGET FAST CODE> FAST SINGLE FAST LIT, FAST FLAG FAST WITHDRAW FAST MERGE FAST PAIR
FAST GO FAST CALL, FAST COPY FAST NO? FAST INLINE? FAST WORD,
FAST LABEL FAST OPERAND FAST JUMP, FAST STRING? FAST SCAN FAST PLACE FAST CELL, FAST WALK
' WALK 'WALK !
FAST P-REACH? FAST PIECES? FAST O-REACH? FAST OURS? FAST ENTER FAST GENERATE FAST MAKE FAST STITCH
FAST FIND FAST SAME? FAST PARSE-NAME
S" NATIVE-ON" FIND !               \ hides the rest
