\ native.fth: makes ARM machine code of colon definitions. After NATIVE-ON a
\ definition is first compiled as always, to cells, so every IMMEDIATE word works.
\ Then ; translates the cells. The result is a word that starts with NATIVE, like a
\ CODE word, so threaded code can call it; its cells stay in front of it:
\   cells .. EXIT | FEEDF00D | address of the cells | xt: NATIVE | machine code
\
\ Registers are the VM's: W22 top of stack, X23 and X24 the stacks, X20 base. X30
\ is kept on the return stack by words that call others. W0..W15 hold items in
\ between, W16 and W17 (10, 11 in hex) are scratch. The timer sets W27: loops look
\ at it, and then let TICK run, so Ctrl-C stops any loop that is not CODE.
\
\ What differs from threaded code: a word cannot reach its caller's return address
\ with R>, an address in a register must not be below the base (a constant may), and
\ TICK runs only in loops and in threaded words.

VARIABLE NATIVE?                   \ nonzero: ; translates
: NATIVE-ON  1 NATIVE? ! ;
: NATIVE-OFF 0 NATIVE? ! ;
LATEST @                           \ all from here to PUBLIC gets hidden

\ --- two stacks of items whose values the code has not put in place yet ---
\ Below them is the stack in memory, at its pointer + OFF. An item has three cells:
\   0 n 0   a constant        10+cc a b   true if register a compares so with b
\   1 r 0   in register r     20+cc a n   with a constant
\   2 r n   register + n
\ HOME tells which place in memory a register was loaded from, so it need not be
\ stored there again. EPOCH makes all that invalid at once.
CREATE DATA 400 ALLOT              \ bottom, top, off, register, homes 10, items 100
CREATE RETS 400 ALLOT
DATA 400 ERASE  17 DATA C + !  RETS 400 ERASE  18 RETS C + !
VARIABLE S                         \ the one in use
VARIABLE EPOCH  1000000 EPOCH !
: DS      DATA S ! ;
: RS      RETS S ! ;
: BOT     S @ ;
: TOP     S @ 4 + ;
: OFF     S @ 8 + ;
: HOME    ( r -- a ) 4 * S @ + 10 + ;
: TOP1    ( -- item ) TOP @ C - ;
: TOP2    ( -- item ) TOP @ 18 - ;
: ITEM@   ( item -- k x y ) DUP @ SWAP 4 + DUP @ SWAP 4 + @ ;
: ITEM!   ( k x y item -- ) >R R@ 8 + ! R@ 4 + ! R> ! ;
: PUSH    ( k x y -- ) TOP @ ITEM!  C TOP +! ;
: POP     ( -- k x y ) -C TOP +!  TOP @ ITEM@ ;
: POP#    ( -- x ) POP DROP NIP ;
: PUSH#   ( n -- ) 0 SWAP 0 PUSH ;
: PUSHR   ( r -- ) 1 SWAP 0 PUSH ;

\ --- registers ---
: USES    ( mask item -- mask )
  DUP @ 0= IF DROP EXIT THEN
  DUP @ 10 20 WITHIN IF DUP >R 8 + @ 1 SWAP LSHIFT OR R> THEN
  4 + @ 1 SWAP LSHIFT OR ;
: USED    ( mask stack -- mask )
  DUP 4 + @ SWAP @ BEGIN 2DUP = 0= WHILE >R SWAP R@ USES SWAP R> C + REPEAT 2DROP ;
: BUSY-ONES ( -- mask ) 0 DATA USED RETS USED ;
: FRESH   ( r -- r ) DUP 4 * 0 OVER DATA + 10 + !  0 SWAP RETS + 10 + ! ;
: NEW     ( -- r )
  BUSY-ONES 0 BEGIN OVER 1 AND WHILE 1+ SWAP 1 RSHIFT SWAP REPEAT NIP
  DUP F > IF S" out of registers" ERROR-HOOK THEN FRESH ;
: DEST    ( -- r ) BUSY-ONES 400000 AND IF NEW ELSE 16 FRESH THEN ;

\ --- instructions ---
: RN      ( i r -- i ) 5 LSHIFT OR ;
: RM      ( i r -- i ) 10 LSHIFT OR ;
: IMM     ( i n -- i ) A LSHIFT OR ;
: CONST,  ( n r -- ) \ movz, movn or movz and movk
  OVER 10000 U< IF SWAP RN 52800000 OR , EXIT THEN
  OVER -1 XOR 10000 U< IF SWAP -1 XOR RN 12800000 OR , EXIT THEN
  2DUP SWAP 10 RSHIFT RN 52A00000 OR ,
  OVER FFFF AND ?DUP IF RN 72800000 OR , DROP ELSE 2DROP THEN ;
: MOV,    ( from to -- ) 2DUP = IF 2DROP ELSE 2A0003E0 OR SWAP RM , THEN ;
VARIABLE D#   VARIABLE N#   VARIABLE R#
: +IMM    ( r i n -- r' i ) OVER >R IMM SWAP RN D# @ OR ,  D# @ R> ;
: PLUS,   ( r n d -- ) \ d = r + n
  D# !  DUP ABS 1000000 U< IF
    DUP 0< IF NEGATE 51000000 ELSE 11000000 THEN  SWAP N# !
    N# @ C RSHIFT ?DUP IF SWAP 400000 OR SWAP +IMM FFBFFFFF AND THEN
    N# @ FFF AND ?DUP IF +IMM THEN 2DROP
  ELSE
    OVER D# @ = IF 10 ELSE D# @ THEN R# !
    R# @ CONST,  B000000 SWAP RN R# @ RM D# @ OR ,
  THEN ;
: IMM?    ( n -- f ) \ can cmp or cmn have it?
  DUP ABS 1000 U< SWAP DUP FFF AND 0= SWAP 1000000 U< AND OR ;
: CMP,    ( k x y -- cc )
  ROT DUP >R 20 < IF 6B00001F SWAP RM ELSE
    DUP 0< IF NEGATE 3100001F ELSE 7100001F THEN SWAP
    DUP FFF > IF C RSHIFT SWAP 400000 OR SWAP THEN IMM
  THEN SWAP RN , R> F AND ;
: INTO    ( k x y r -- ) \ the item's value in r
  >R ROT
  DUP 0= IF 2DROP R> CONST, EXIT THEN
  DUP 1 = IF 2DROP R> MOV, EXIT THEN
  DUP 2 = IF DROP R> PLUS, EXIT THEN
  ROT ROT CMP, 1 XOR C LSHIFT 5A9F03E0 OR R> OR , ;      \ csetm
: ANY     ( k x y scratch -- r ) \ in its own register, the zero one, or scratch
  >R ROT
  DUP 1 = IF 2DROP R> DROP EXIT THEN
  DUP 0= IF 2DROP DUP IF R@ CONST, R> ELSE R> 2DROP 1F THEN EXIT THEN
  ROT ROT R@ INTO R> ;
: SOLID   ( item -- ) \ give it a register
  DUP @ 1 = IF DROP EXIT THEN
  NEW R# !  DUP >R ITEM@ R# @ DUP >R INTO  1 R> 0 R> ITEM! ;

\ --- between items and memory ---
: SLOT,   ( i off r -- ) >R 1FF AND C LSHIFT OR S @ C + @ RN R> OR , ;
: UNDER   ( -- ) \ get one more from memory, below the others
  NEW R# !  B8400000 OFF @ R# @ SLOT,  OFF @ EPOCH @ + R# @ HOME !  4 OFF +!
  -C BOT +!  1 R# @ 0 BOT @ ITEM! ;
: NEED    ( n -- ) C * BEGIN DUP TOP @ BOT @ - > WHILE UNDER REPEAT DROP ;
: SPILL   ( n -- ) \ all but the n on top to memory, and set the pointer
  C * TOP @ SWAP - >R
  BEGIN BOT @ R@ < WHILE
    BOT @ ITEM@ 10 ANY R# !  -4 OFF +!
    OFF @ EPOCH @ + R# @ HOME @ = 0= IF
      BOT @ C + R@ = OFF @ 0= 0= AND IF B8000C00 OFF @ R# @ SLOT, 0 OFF !
      ELSE B8000000 OFF @ R# @ SLOT, THEN
    THEN  C BOT +!
  REPEAT R> DROP
  OFF @ ?DUP IF
    DUP 0< IF NEGATE D1000000 ELSE 91000000 THEN SWAP IMM
    S @ C + @ SWAP OVER RN OR ,  0 OFF !
  THEN ;
: EMPTY   ( stack -- ) S !  S @ 280 + DUP BOT ! TOP !  0 OFF ! ;
: CLEAN   1000 EPOCH +!  RETS EMPTY  DATA EMPTY  16 PUSHR ;
: FLUSH   \ everything where the VM has it
  RS 0 SPILL  DS TOP @ BOT @ = IF
    OFF @ IF B8400000 OFF @ 16 SLOT, 4 OFF +! 0 SPILL ELSE B8400400 4 16 SLOT, THEN
  ELSE 1 SPILL POP 16 INTO THEN CLEAN ;
: TIDY    \ do not let too much pile up
  DATA 4 + @ DATA @ - RETS 4 + @ + RETS @ - 54 >  DATA 8 + @ RETS 8 + @ MAX C0 > OR IF FLUSH THEN ;

\ --- opcodes ---
: DUP,    1 NEED TOP1 @ 1 > IF TOP1 SOLID THEN TOP1 ITEM@ PUSH ;
: OVER,   2 NEED TOP2 @ 1 > IF TOP2 SOLID THEN TOP2 ITEM@ PUSH ;
: SWAP,   2 NEED TOP1 ITEM@ TOP2 ITEM@ TOP1 ITEM! TOP2 ITEM! ;
: DROP,   TOP @ BOT @ = IF 4 OFF +! ELSE POP 2DROP DROP THEN ;
: >R,     1 NEED POP RS PUSH DS ;
: R>,     RS 1 NEED POP DS PUSH ;
: R@,     R>, DUP, >R, ;
: RESULT  ( i -- ) DEST SWAP OVER OR , PUSHR ;
: OP2     ( i -- ) POP 11 ANY RM  POP 10 ANY RN  RESULT ;
: BOTH?   ( -- f ) 2 NEED TOP1 @ TOP2 @ OR 0= ;      \ constants
: FOLD    ( xt -- ) POP# >R POP# R> ROT EXECUTE PUSH# ;
: CONST2  ( -- ) TOP2 @ 0= IF SWAP, THEN ;           \ a constant second goes on top
: +,
  BOTH? IF ['] + FOLD EXIT THEN  CONST2
  TOP1 @ IF B000000 OP2 EXIT THEN
  POP#  TOP1 @ 2 = 0= IF TOP1 SOLID THEN
  TOP1 8 + @ + DUP TOP1 8 + !  IF 2 ELSE 1 THEN TOP1 ! ;
: -,
  BOTH? IF ['] - FOLD EXIT THEN
  TOP1 @ 0= IF TOP1 4 + DUP @ NEGATE SWAP ! +, ELSE 4B000000 OP2 THEN ;
: RUN     ( n -- start length | 0 0 ) \ of its ones, if they are all together
  DUP 0= IF 0 EXIT THEN  0 SWAP BEGIN DUP 1 AND 0= WHILE 1 RSHIFT SWAP 1+ SWAP REPEAT
  DUP DUP 1+ AND IF 2DROP 0 0 EXIT THEN
  0 SWAP BEGIN ?DUP WHILE 1 RSHIFT SWAP 1+ SWAP REPEAT ;
: MASK?   ( n -- bits -1 | 0 ) \ as the immediate of a logical instruction
  DUP 1+ 2 U< IF DROP 0 EXIT THEN
  DUP 80000001 AND 80000001 = DUP >R IF -1 XOR THEN RUN
  DUP 0= IF R> DROP NIP EXIT THEN
  R> IF SWAP OVER + SWAP 20 SWAP - THEN
  1- A LSHIFT SWAP NEGATE 1F AND 10 LSHIFT OR -1 ;
: LOGIC   ( xt i -- )
  BOTH? IF DROP FOLD EXIT THEN NIP CONST2
  TOP1 @ 0= IF TOP1 4 + @ MASK? IF
    OR 8000000 +  POP# DROP POP 10 ANY RN RESULT EXIT THEN THEN OP2 ;
: COMPARE ( xt cc -- )
  BOTH? IF DROP FOLD EXIT THEN NIP
  TOP2 @ 0= IF SWAP, DUP 1 > IF DUP A < IF B ELSE 7 THEN XOR THEN THEN
  DUP TOP1 @ OR TOP1 4 + @ OR 0= TOP2 @ F > AND IF   \ a flag = 0: the opposite
    DROP POP# DROP TOP1 @ 1 XOR TOP1 ! EXIT THEN
  TOP1 @ 0= TOP1 4 + @ IMM? AND IF 20 ELSE TOP1 SOLID 10 THEN +  TOP2 SOLID
  POP# POP# SWAP PUSH ;
: UM*,
  2 NEED  9BA07C10 POP 11 ANY RM POP 10 ANY RN ,
  DEST 10 OVER MOV, PUSHR  D360FE00 RESULT ;
\ Loads and stores are given in the form with a constant offset, address in X0
: AT,     ( i -- i ) \ with the address on the stack
  TOP1 @ IF POP 10 ANY SWAP FEFFFFFF AND 206800 OR 14 RN SWAP RM EXIT THEN
  POP# N# !
  DUP 1E RSHIFT 1 SWAP LSHIFT 1- N# @ AND 0=  N# @ 1000000 U< AND IF
    91400290 N# @ C RSHIFT IMM ,
    DUP 1E RSHIFT N# @ FFF AND SWAP RSHIFT IMM
  ELSE N# @ 10 CONST, B100290 , THEN 10 RN ;         \ add w16,w20,w16
: LOAD    ( i -- ) 1 NEED AT, RESULT ;
: STORE   ( i -- ) 2 NEED AT, POP 11 ANY OR , ;

\ --- labels: per cell of the body, a flag and the code's address ---
\ Flag: 1 = a branch goes here, 2 = also from below, 4 = the address is known.
\ Until it is, the address is the last jump to here, which has the distance to the
\ one before in place of its offset.
180000 CONSTANT LABELS             \ as much as it takes, up to
1C0000 CONSTANT LOOPS              \ places where a loop looks at the timer
VARIABLE IP   VARIABLE FROM   VARIABLE TO   VARIABLE LAB   VARIABLE LAB>
VARIABLE LIVE                      \ 0: no way to get here
VARIABLE LEVEL                     \ of words compiled in place of a call
VARIABLE LOOP>
VARIABLE CALLED                    \ X30 is changed
: LABEL   ( a -- label ) FROM @ - 2* LAB @ + ;
: AIM     ( offset jump -- )
  DUP >R @ 7C000000 AND 14000000 = IF 3FFFFFF AND FC000000
  ELSE 7FFFF AND 5 LSHIFT FF00001F THEN R@ @ AND OR R> ! ;
: AIM@    ( jump -- offset )
  @ DUP 7C000000 AND 14000000 = IF 3FFFFFF AND ELSE 5 RSHIFT 7FFFF AND THEN ;
: LAND    ( jump -- ) \ it and those before it come here
  BEGIN ?DUP WHILE
    DUP AIM@ SWAP  HERE OVER - 2 RSHIFT OVER AIM
    SWAP ?DUP IF 4 * - ELSE DROP 0 THEN
  REPEAT ;
: PLACE   ( label -- )
  LIVE @ IF FLUSH ELSE CLEAN THEN  1 LIVE !
  DUP 4 + @ LAND  HERE OVER 4 + !  DUP @ 4 OR OVER !
  @ 2 AND IF HERE LOOP> @ ! 4 LOOP> +!  3500001B , 1 CALLED ! THEN ;    \ cbnz w27
: JUMP,   ( i to -- )
  LABEL DUP >R @ 4 AND IF R@ 4 + @ HERE - 2 RSHIFT
  ELSE R@ 4 + @ ?DUP IF HERE SWAP - 2 RSHIFT ELSE 0 THEN  HERE R@ 4 + !  R@ @ 1 OR R@ ! THEN
  SWAP , HERE 4 - AIM  R> DROP ;
: GOTO    ( to -- ) FLUSH 14000000 SWAP JUMP, 0 LIVE ! ;
: ALLSOLID ( stack n -- ) \ no comparisons left but in the top n
  C * OVER 4 + @ SWAP - SWAP @
  BEGIN 2DUP > WHILE DUP @ F > IF DUP SOLID THEN C + REPEAT 2DROP ;
: STAYS?  ( r -- f ) \ FLUSH leaves it alone
  16 = 0= TOP @ BOT @ = 0= IF TOP1 @ 1 = TOP1 4 + @ 16 = AND OR THEN ;
: GOTO0   ( to -- ) \ if the top is 0
  >R  1 NEED
  TOP1 @ 0= IF POP# R> SWAP IF DROP ELSE GOTO THEN EXIT THEN
  TOP1 @ 2 = IF TOP1 SOLID THEN  TOP1 @ 1 = IF 21 TOP1 ! THEN
  RETS 0 ALLSOLID DATA 1 ALLSOLID
  POP ( k r n )
  ROT DUP 1 OR 21 = IF >R OVER STAYS? OVER 0= AND R> SWAP ELSE 0 THEN IF
    NIP 1 AND IF 34000000 ELSE 35000000 THEN OR >R FLUSH R>     \ cbz, cbnz
  ELSE ROT ROT CMP, >R FLUSH R> 1 XOR 54000000 OR THEN
  R> JUMP, ;

\ --- calls ---
CODE BACK B840471E ;               \ ldr w30,[x24],#4
\ Any xt, in w17, from machine code: a word that starts with NATIVE runs at once,
\ for another the VM is told to go on at BACK after it
\ cmp w17,#64; b.lo 1f; add x0,x20,x17; ldr w1,[x0],#4; cmp w1,#5; b.ne 1f; br x0;
\ 1: str w30,[x24,#-4]!; sub x30,x20,#F00; ldr w21,BACK; mov w0,w17;
\ sub x1,x30,#28; br x1 (dispatch)
CODE ENTER 7101023F 540000C3 8B110280 B8404401 7100143F 54000041 D61F0000
  B81FCF1E D13C029E 18000095 2A1103E0 D100A3C1 D61F0020 00000000 ;
' BACK ' ENTER 38 + !
\ str w30,[x24,#-4]!; mov w27,#0; sub x30,x20,#F00; ldr w21,BACK; br x25
CODE LET-TICK B81FCF1E 5280001B D13C029E 18000055 D61F0320 00000000 ;
' BACK ' LET-TICK 18 + !
' BACK HERE SYNC
D65F03C0 CONSTANT RET
FEEDF00D CONSTANT MAGIC
: BL,     ( xt -- ) 4 + HERE - 2 RSHIFT 3FFFFFF AND 94000000 OR ,  1 CALLED ! ;
: CALL,   ( xt -- ) FLUSH DUP @ 5 = IF BL, ELSE 11 CONST, ['] ENTER BL, THEN ;
: EXECUTE, 1 NEED POP 11 INTO FLUSH ['] ENTER BL, ;

\ A CODE word that only computes W22 from W22, and from W0 if its first instruction
\ pops that, can do so in other registers
: CLASS   ( i -- n ) 18 RSHIFT 1F AND ;
: RM?     ( i -- f ) DUP CLASS 13 = 0= SWAP 5FE00000 AND 5AC00000 = 0= AND ;
: PART    ( i shift -- r ) RSHIFT 1F AND ;
: KIND?   ( i -- f ) \ one that computes with registers
  DUP CLASS DUP A = OVER B = OR OVER 1A = OR SWAP 1B = OR IF 1FE00000 AND 1A400000 = 0= EXIT THEN
  DUP CLASS 13 = SWAP 60800000 AND DUP 0= SWAP 40000000 = OR AND ;       \ sbfm, ubfm
VARIABLE ZERO?                     \ W0 has a value
: GOOD    ( r -- f ) DUP 16 = OVER 1F = OR SWAP 0= ZERO? @ AND OR ;
: GOOD?   ( i -- f )
  DUP KIND? OVER 5 PART GOOD AND
  OVER RM? IF OVER 10 PART GOOD AND THEN
  OVER CLASS 1B = IF OVER A PART GOOD AND THEN
  SWAP 1F AND DUP 0= IF 1 ZERO? ! THEN  GOOD AND ;
: PURE?   ( a popped? -- f ) \ the instructions from a up to RET
  ZERO? !  5 FOR
    DUP 4 + @ RET = >R                  \ only the last one sets W22
    DUP @ GOOD?  OVER @ 1F AND 16 = R@ = AND 0= IF DROP R> DROP R> DROP 0 EXIT THEN
    R> IF DROP R> DROP -1 EXIT THEN  4 +
  NEXT DROP 0 ;
VARIABLE A#   VARIABLE B#          \ what W0 and W22 are now
: MAPPED  ( r -- r ) DUP 0= IF DROP A# @ ELSE DUP 16 = IF DROP B# @ THEN THEN ;
: CHANGE  ( i shift -- i ) 2DUP PART DUP MAPPED XOR SWAP LSHIFT XOR ;
: REDO    ( a -- ) \ the instructions from a on
  BEGIN
    DUP @ 5 CHANGE  DUP RM? IF 10 CHANGE THEN  DUP CLASS 1B = IF A CHANGE THEN
  OVER 4 + @ RET = 0= WHILE
    DUP 1F AND 0= IF 10 OR  10 A# ! THEN ,  4 +
  REPEAT NIP -20 AND RESULT ;
: SHIFT?  ( i -- 0 | 1 left | 2 right | 3 signed right )
  DUP FFFFF3FF AND 1AD62016 = SWAP A RSHIFT 3 AND 1+ 3 AND AND ;
: SHIFT   ( n kind -- i ) \ by n
  SWAP 1F AND SWAP
  DUP 1 = IF DROP DUP NEGATE 1F AND 10 LSHIFT SWAP 1F XOR A LSHIFT OR 53000000 OR
  ELSE 2 = IF 53007C00 ELSE 13007C00 THEN SWAP RM THEN ;
: BINARY  ( xt -- )
  BOTH? IF FOLD EXIT THEN
  DUP 8 + @  OVER C + @ RET = AND  ( xt i )
  DUP 1B167C16 = IF CONST2 THEN
  TOP1 @ 0= IF
    DUP SHIFT? ?DUP IF NIP NIP POP# SWAP SHIFT POP 10 ANY RN RESULT EXIT THEN
    DUP 1B167C16 = IF TOP1 4 + @ RUN 1 = IF        \ * by a power of 2
      NIP NIP POP# DROP 1 SHIFT POP 10 ANY RN RESULT EXIT THEN DROP THEN
  THEN DROP
  POP 11 ANY B# !  POP 10 ANY A# !  8 + REDO ;
: UNARY   ( xt -- ) 1 NEED POP 11 ANY B# !  4 + REDO ;
: FIXED?  ( i -- f ) \ depends on where it is, or leaves
  DUP 1C000000 AND 14000000 = OVER 18 RSHIFT D5 = 0= AND
  OVER 3B000000 AND 18000000 = OR  SWAP 1F000000 AND 10000000 = OR ;
: COPY    ( xt -- -1 | xt 0 ) \ the instructions of a short word
  4 + DUP 7 FOR DUP @ RET = IF R> DROP
      FLUSH BEGIN 2DUP = 0= WHILE OVER @ , SWAP 4 + SWAP REPEAT 2DROP -1 EXIT THEN
    DUP @ FIXED? IF R> DROP DROP 4 - 0 EXIT THEN  4 + NEXT DROP 4 - 0 ;
: ACCESS? ( i like -- f ) OVER 3F7FFFFF AND = SWAP 1E RSHIFT 3 = 0= AND ;
: CODE-WORD ( xt -- )
  DUP ['] RP@ = IF DROP FLUSH B81FCEF6 , 4B140316 , EXIT THEN    \ sub w22,w24,w20
  DUP ['] RP! = IF DROP FLUSH 8B160298 , B84046F6 , EXIT THEN
  DUP 4 + @
  DUP B84046E0 = IF DROP
    DUP 8 + @ 6B16001F =  OVER C + @ FFFF0FFF AND 5A9F03F6 = AND  OVER 10 + @ RET = AND IF
      2 NEED  DUP C + @ C RSHIFT F AND 1 XOR COMPARE EXIT THEN
    DUP 8 + 1 PURE? IF BINARY EXIT THEN
  ELSE B160280 = IF
    DUP C + @ RET = IF DUP 8 + @ 39400016 ACCESS? IF 8 + @ -20 AND LOAD EXIT THEN THEN
    DUP 8 + @ 28C15AE1 =  OVER C + @ 3FFFFFFF AND 39000001 = AND  OVER 10 + @ RET = AND IF
      C + @ -20 AND STORE EXIT THEN
  ELSE DUP 4 + 0 PURE? IF UNARY EXIT THEN THEN THEN
  COPY 0= IF CALL, THEN ;

\ --- a word without loops that is short enough replaces its calls ---
E CONSTANT SHORT
VARIABLE FAR   VARIABLE DEEP   VARIABLE SELF
: ODD?    ( p cell -- f ) \ the cell at p forbids it
  DUP SELF @ = OVER ['] RP@ = OR OVER ['] RP! = OR IF 2DROP -1 EXIT THEN
  DUP 2 = OVER 3 = OR IF
    OVER 4 + @ >R  OVER R@ U< 0=                      \ a loop
    SWAP 2 = IF OVER 8 + FAR @ SWAP U< OR THEN        \ a string
    R> FAR @ MAX FAR !  NIP EXIT THEN
  NIP  DUP A = IF 1 DEEP +! THEN  DUP B = IF -1 DEEP +! THEN
  C = DEEP @ 0= AND  DEEP @ 0< OR ;                  \ touches the caller's return stack
: SPAN    ( cells xt -- end | 0 )
  SELF !  DUP FAR !  0 DEEP !
  SHORT FOR
    DUP @  DUP 0= IF OVER FAR @ U< 0= IF DROP 4 + R> DROP EXIT THEN THEN
    2DUP ODD? IF 2DROP R> DROP 0 EXIT THEN
    DUP 0= 0= SWAP 4 < AND IF 4 + THEN  4 +
  NEXT DROP 0 ;

\ --- cell by cell ---
VARIABLE FRAME                     \ X30 is on the return stack
: EXIT,
  LEVEL @ 1 = IF FLUSH FRAME @ IF B840471E , THEN RET , 0 LIVE !
  ELSE IP @ TO @ = 0= IF TO @ GOTO THEN THEN ;
: AND,    ['] AND A000000 LOGIC ;
: OR,     ['] OR 2A000000 LOGIC ;
: =,      ['] = 0 COMPARE ;
: U<,     ['] U< 3 COMPARE ;
: @,      B9400000 LOAD ;
: !,      B9000000 STORE ;
: C@,     39400000 LOAD ;
: C!,     39000000 STORE ;
: NEVER   S" cannot translate" ERROR-HOOK ;
CREATE OPS ' EXIT, , ' NEVER , ' NEVER , ' NEVER , ' EXECUTE, , ' NEVER ,
' DUP, , ' DROP, , ' SWAP, , ' OVER, , ' >R, , ' R>, , ' R@, , ' +, , ' -, , ' UM*, ,
' AND, , ' OR, , ' =, , ' U<, , ' @, , ' !, , ' C@, , ' C!, ,
VARIABLE 'WALK
: CALLS   ( xt -- )
  DUP ['] XOR = IF 4A000000 LOGIC EXIT THEN
  DUP @ 5 = IF
    DUP 8 - @ MAGIC = 0= IF CODE-WORD EXIT THEN
    DUP 4 - @ ?DUP 0= IF CALL, EXIT THEN
  ELSE DUP THEN                    ( xt cells )
  2DUP SWAP SPAN ?DUP IF ROT DROP 'WALK @ EXECUTE ELSE DROP CALL, THEN ;
: OPERAND ( -- n ) IP @ @ 4 IP +! ;
: STRING? ( to -- f ) \ a branch just before IP jumps over data, not code
  IP @ U< 0=  IP @ LABEL @ 0= AND ;
: CELL,   ( cell -- )
  DUP 2 = IF DROP OPERAND DUP STRING? IF IP ! ELSE LIVE @ IF GOTO ELSE DROP THEN THEN EXIT THEN
  LIVE @ 0= IF 2 OR 3 = IF 4 IP +! THEN EXIT THEN
  TIDY
  DUP 1 = IF DROP OPERAND PUSH# EXIT THEN
  DUP 3 = IF DROP OPERAND GOTO0 EXIT THEN
  DUP 18 < IF 4 * OPS + @ EXECUTE ELSE CALLS THEN ;
: MARK    ( to -- ) \ a branch just before IP goes there
  DUP IP @ U< IF 3 ELSE 1 THEN SWAP LABEL DUP @ ROT OR SWAP ! ;
: SCAN    \ find the labels
  BEGIN IP @ TO @ U< WHILE
    OPERAND DUP 1 = IF DROP 4 IP +! ELSE
    DUP 1 OR 3 = IF 2 = OPERAND SWAP OVER STRING? AND IF IP ! ELSE MARK THEN
    ELSE DROP THEN THEN
  REPEAT FROM @ IP ! ;
: ?PLACE  ( a -- ) LABEL DUP @ IF PLACE ELSE DROP THEN ;
: WALK    ( from to -- )
  IP @ >R FROM @ >R TO @ >R LAB @ >R  1 LEVEL +!
  TO !  DUP FROM ! IP !
  LAB> @ LAB !  TO @ FROM @ - 2* 8 +  LAB @ OVER ERASE  LAB> +!
  SCAN  BEGIN IP @ TO @ U< WHILE IP @ ?PLACE OPERAND CELL, REPEAT  TO @ ?PLACE
  -1 LEVEL +!  LAB @ LAB> !  R> LAB ! R> TO ! R> FROM ! R> IP ! ;
' WALK 'WALK !

\ --- whole words ---
VARIABLE BODY   VARIABLE BODY>     \ its cells
VARIABLE START#                    \ the new xt
: GENERATE ( frame -- )
  FRAME !  START# @ DP !  5 ,  0 CALLED !  0 LEVEL !  1 LIVE !
  LABELS LAB> !  LOOPS LOOP> !  CLEAN
  FRAME @ IF B81FCF1E , THEN  BODY @ BODY> @ WALK
  LOOPS BEGIN DUP LOOP> @ U< WHILE      \ off the path: let TICK run, go back
    DUP @  HERE OVER - 2 RSHIFT OVER AIM  ['] LET-TICK BL,
    4 + HERE - 2 RSHIFT 3FFFFFF AND 14000000 OR ,  4 +
  REPEAT DROP ;
: TRANSLATE ( entry cells -- ) \ from BODY to BODY>; cells: 0 if they will not stay
  MAGIC , ,  HERE START# !
  BODY @ BEGIN DUP BODY> @ U< WHILE     \ recursion goes to the new one
    DUP @ BODY @ = IF START# @ OVER ! THEN
    DUP @ 1 OR 3 = IF 4 + THEN  4 +     \ but a jump to its start stays
  REPEAT DROP
  1 GENERATE  CALLED @ 0= IF 0 GENERATE THEN
  START# @ SWAP 4 + !  START# @ HERE SYNC ;

\ FAST name: translate a word that is there already, for its old callers too
: FAST    ( "name" -- )
  PARSE-NAME FIND DUP 4 + @ BODY !
  DUP LATEST @ BEGIN 2DUP @ = 0= WHILE @ REPEAT BODY> ! DROP
  0 TRANSLATE  START# @ BODY @ !  0 BODY @ 4 + ! ;
: ;
  [COMPILE] ;  NATIVE? @ IF
    LATEST @ DUP 4 + @ DUP BODY ! HERE BODY> ! TRANSLATE THEN ; IMMEDIATE
S" FAST" FIND !                    \ hides the rest
