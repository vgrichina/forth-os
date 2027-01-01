\ jsarm.fth: cells of a JavaScript function to ARM64 code. The last file of the engine to load, for ARM only. See JS.md
\ stitch.fth can do it, too, one word after the other. Here values stay in registers from one word to the next, and what
\ is known of a value needs no check. All checks are at the place where the value is used; one that fails jumps to "cold"
\ code behind the function, which gives the same operands to a word that can do everything, and comes back.
\ X4-X8 X12 X13 D2-D7 D16-D23 hold values, X14 X15 the limits: from X14 on it is an integer, below X15 a double.
\ X0-X3 X9-X11 X16 X17 D0 D1 only within one operation. The cells and all tables lie where stitch.fth has its own.
LATEST @                           \ all from here on is hidden at the end
HEX
\ --- for the code: words with values in X0 X1, IC in W17 ---
\ w16: which slow word * 256 + how many arguments + 8 if W17 goes to Forth's stack + 16 the result is a flag there, + 32 none.
\   All registers that code uses stay, and lie on the return stack meanwhile, where the collector takes for alive whatever
\   could be an object. Some hold what is long dead, so the JS stack is no place for them: str w30,[x24,#-4]!; stp
\   x4,x5,[x24,#-64]!; stp x6,x7,[x24,#16]; stp x8,x12,[x24,#32]; str x13,[x24,#48]; stp d2,d3,[x24,#-112]!; stp
\   d4,d5,[x24,#16]; stp d6,d7,[x24,#32]; stp d16,d17,[x24,#48]; stp d18,d19,[x24,#64]; stp d20,d21,[x24,#80]; stp
\   d22,d23,[x24,#96]; str w16,[x24,#-4]!; stp x0,x1,[x26]; stp x2,x3,[x26,#16]; and x9,x16,#7; add x26,x26,x9,lsl #3; tbz
\   w16,#3,1f; str w22,[x23,#-4]!; mov w22,w17; 1: lsr w9,w16,#8; add x9,x29,x9,lsl #2; ldr w17,[x9,#64]; add x17,x20,x17; blr
\   x17; ldr w16,[x24],#4; tbnz w16,#5,3f; tbz w16,#4,2f; mov w0,w22; ldr w22,[x23],#4; b 3f; 2: ldr x0,[x26,#-8]!; 3: ldp
\   d4,d5,[x24,#16]; ldp d6,d7,[x24,#32]; ldp d16,d17,[x24,#48]; ldp d18,d19,[x24,#64]; ldp d20,d21,[x24,#80]; ldp
\   d22,d23,[x24,#96]; ldp d2,d3,[x24],#112; ldp x6,x7,[x24,#16]; ldp x8,x12,[x24,#32]; ldr x13,[x24,#48]; ldp
\   x4,x5,[x24],#64; mov x14,#0xffffffff00000000; mov x15,#0xfffffff000000000; ldr w30,[x24],#4
CODE RSLOW B81FCF1E A9BC1704 A9011F06 A9023308 F9001B0D 6DB90F02 6D011704 6D021F06 6D034710 6D044F12 6D055714 6D065F16
  B81FCF10 A9000740 A9010F42 92400A09 8B090F5A 36180070 B81FCEF6 2A1103F6 53087E09 8B090BA9 B9404131 8B110291 D63F0220
  B8404710 372800D0 36200090 2A1603E0 B84046F6 14000002 F85F8F40 6D411704 6D421F06 6D434710 6D444F12 6D455714 6D465F16
  6CC70F02 A9411F06 A9423308 F9401B0D A8C41704 B2607FEE B25C6FEF B840471E ;
\ Same as RSLOW when no double registers have been allocated in this function.
CODE RSLOW-X B81FCF1E A9BC1704 A9011F06 A9023308 F9001B0D B81FCF10 A9000740 A9010F42 92400A09 8B090F5A 36180070 B81FCEF6
  2A1103F6 53087E09 8B090BA9 B9404131 8B110291 D63F0220 B8404710 372800D0 36200090 2A1603E0 B84046F6 14000002 F85F8F40
  A9411F06 A9423308 F9401B0D A8C41704 B2607FEE B25C6FEF B840471E ;
\ R+, R-, R*, R/, RLT, RGT, R<=, R>=, R===, R==, R>D, RAT, RAT!, RTRUE live in js64.fth.
\ X0 receiver, W17 cache offset. Read either way and guard inherited values with the epoch.
\ See tools/js-property-cache.s for the readable ARM64 source.
CODE RGET D360FC02 8B204283 8B110281 3100085F 540001E0 31000C5F 54000120 3100045F 54000120 3100405F 540000E3 3100185F
  54000401 52800042 14000006 52800062 14000004 52800022 14000002 B9400462 2940A829 6B09005F 540000C0 91007021 2940A829
  34000269 6B09005F 54000221 37F8012A 3780006A F86A6860 D65F03C0 B9400863 8B030283 12003D4A F86A6860 D65F03C0 B9401022
  B9400BA9 6B09005F 54000081 B9400C2A F86A6A80 D65F03C0 52828130 B940BBA9 8B090289 D61F0120 ;
\ X0 blueprint string array, X1 search value, W2 len-mask, W3 c0-mask -> X0 %BOOL. See tools/js-literal-list.s.
CODE R-LITERAL-LIST
  D360FC30 31000E1F 540005E1 8B214289 B940052A 71007D5F 528003F0 1A903150 1AD02450 36000510 39400130 7100061F
  540000A1 3400008A 39403131 1AD12471 36000431 8B204282 29418C50 7100807F 54000488 34000383 91003129 8B304282
  91002042 51000463 F8635850 EB01021F 54000300 8B30428B B9400571 6B0A023F 54000201 385F4130 39400171 7100061F
  7A410A20 54000261 340001CA 9100316B 5100054A 386A4930 386A4971 6B11021F 54000061 35FFFF6A 14000006 B85F812A
  35FFFD23 928000A0 D3607C00 D65F03C0 928000A0 D3607C00 B2400000 D65F03C0 52854050 B940BBA9 8B090289 D61F0120 ;
\ R-STARTS-LITERAL lives in js64.fth.
\ X0 receiver, X1 value and W17 cache offset. Both ways use the ordinary barrier on greying.
CODE RSET B94013A9 35000429 D360FC02 8B204283 8B11028B 3100085F 54000381 B9400462 2940A969 6B09005F 540000C0 9100716B
  2940A969 340002A9 6B09005F 54000261 37F0012A 3780006A F82A6861 D65F03C0 B9400863 8B030283 12003D4A F82A6861 D65F03C0
  B9401162 B9400BA9 6B09005F 540000C1 12003D4A F82A6861 B9400D62 B9000462 D65F03C0 5282C150 B940BBA9 8B090289 D61F0120 ;
\ W17: where a value is that a store overwrites while the collector greys. GREY-AT (slow word 38) gets it; RSLOW keeps the
\   pools, X0-X3 and X9-X11 X16 X17 are lost: SLOWI(38,40)
CODE RGREY
  8B314289 29402D2A 1100156B 7100117F 54000202 B94027A9 8B294289 B9400D2B B940E930 4B0B014B 72000D5F 7A500162
  54000102 8B2A4289 B940012B 374000AB 5284C510 B940BBA9 8B090289 D61F0120 ;
: SAFE+   ( -- ) BEGIN -1 UNTIL SAFE ;                     \ the head of a loop is where Forth looks after its timer
1D CONSTANT #AT!   1F CONSTANT #GLOBAL!   20 CONSTANT #NUM   21 CONSTANT #NEG   22 CONSTANT #INV   23 CONSTANT #SAFE   24 CONSTANT #HOLE?   25 CONSTANT #HOLE!?
: GREY-AT ( a -- ) DUP 4 + @ POINTER? IF @ GREY ELSE DROP THEN ;   26 CONSTANT #GREY-AT   ' GREY-AT #GREY-AT SLOW!
27 CONSTANT #ARG-GET   ' JARG-GET #ARG-GET SLOW!
28 CONSTANT #NUMERIC   ' JNUMERIC #NUMERIC SLOW!
29 CONSTANT #STD-INC   ' STANDARD-INCLUDES? #STD-INC SLOW!
2A CONSTANT #STR-LIST  ' JSTRING-LIST-INCLUDES #STR-LIST SLOW!
2B CONSTANT #STARTS-LIT ' JSTRING-STARTS-LITERAL #STARTS-LIT SLOW!
' JAT! #AT! SLOW!   ' RSLOW 1E SLOW!   ' JGLOBAL! #GLOBAL! SLOW!   ' JNUM #NUM SLOW!   ' JNEG #NEG SLOW!   ' J~ #INV SLOW!   ' SAFE+ #SAFE SLOW!   ' JHOLE? #HOLE? SLOW!   ' JHOLE!? #HOLE!? SLOW!
\ a word of the core or in cells, its xt in w17, see THREAD in stitch64.fth
CODE BACK B840471E ;
CODE THREAD 7101023F 540000C3 8B110280 B8404401 7100143F 54000041 D61F0000 B81FCF1E D13C029E 18000095 2A1103E0 D100A3C1
  D61F0020 00000000 ;
' BACK ' THREAD 38 + !   ' BACK HERE SYNC

\ --- instructions: registers, then the code of the instruction ---
: I2,     ( d n code -- ) SWAP 1F AND 5 LSHIFT OR SWAP 1F AND OR , ;
: I3,     ( d n m code -- ) SWAP 1F AND 10 LSHIFT OR I2, ;
: MV,     ( d n -- ) 2DUP = IF 2DROP ELSE 1F SWAP AA000000 I3, THEN ;
: BOX,    ( d n -- ) B2607C00 I2, ;                        \ orr d,n,#ffffffff00000000: 32 bits as an integer of JS
: HI,     ( x -- ) 9 SWAP D360FC00 I2, ;                   \ lsr x9,x,#32
: IS,     ( n -- ) A LSHIFT 3100013F OR , ;                \ cmn w9,#n: is hi -n?
: CMPX,   ( n m -- ) 1F -ROT EB000000 I3, ;
: CMPW,   ( n m -- ) 1F -ROT 6B000000 I3, ;
: CMPI,   ( n imm -- ) A LSHIFT 7100001F OR SWAP 5 LSHIFT OR , ;            \ cmp w,#imm
: ADDI,   ( d n imm -- ) A LSHIFT 91000000 OR I2, ;
: ADDR,   ( d w -- ) 14 SWAP 8B204000 I3, ;                \ add d,x20,w,uxtw
: LDW,    ( t n off -- ) 8 LSHIFT B9400000 OR I2, ;
: STW,    ( t n off -- ) 8 LSHIFT B9000000 OR I2, ;
: LDX,    ( t n off -- ) 7 LSHIFT F9400000 OR I2, ;
: STX,    ( t n off -- ) 7 LSHIFT F9000000 OR I2, ;
: LDD,    ( t n off -- ) 7 LSHIFT FD400000 OR I2, ;
: STD,    ( t n off -- ) 7 LSHIFT FD000000 OR I2, ;
: MOVW,   ( r n -- )
  DUP 10000 U< IF 5 LSHIFT OR 52800000 OR , EXIT THEN  DUP -1 XOR 10000 U< IF -1 XOR 5 LSHIFT OR 12800000 OR , EXIT THEN
  2DUP 10 RSHIFT 5 LSHIFT OR 52A00000 OR ,  FFFF AND ?DUP IF 5 LSHIFT OR 72800000 OR , ELSE DROP THEN ;
VARIABLE MOP
: HALF,   ( r half shift -- r ) OVER IF 15 LSHIFT SWAP 5 LSHIFT OR OVER OR MOP @ OR , F2800000 MOP ! ELSE 2DROP THEN ;
VARIABLE LIMITS?                   \ are X14 and X15 right?
: MOVX,   ( r lo hi -- ) \ movz or movn for one half, movk for others that need it
  DUP -1 = LIMITS? @ AND IF OVER 1000 U< IF DROP A LSHIFT OR 910001C0 OR , EXIT THEN THEN   \ add r,x14,#lo
  DUP -1 = IF DROP  2DUP -1 XOR FFFF AND 5 LSHIFT OR 92800000 OR ,
    10 RSHIFT DUP FFFF = IF 2DROP ELSE 5 LSHIFT OR F2A00000 OR , THEN EXIT THEN
  2DUP %UNDEF = SWAP 0= AND IF 2DROP B25D73E0 OR , EXIT THEN
  2DUP OR 0= IF 2DROP D2800000 OR , EXIT THEN
  D2800000 MOP !  >R DUP FFFF AND SWAP >R 0 HALF, R> 10 RSHIFT 1 HALF, R> DUP FFFF AND SWAP >R 2 HALF, R> 10 RSHIFT 3 HALF, DROP ;
: ADRP,   ( r a -- ) C RSHIFT HERE C RSHIFT - DUP 3 AND 1D LSHIFT SWAP 2 RSHIFT 7FFFF AND 5 LSHIFT OR OR 90000000 OR , ;
: VM-ADDR, ( r a -- ) 2DUP ADRP, FFF AND OVER SWAP ADDI, ;
: BL,     ( xt -- ) 4 + HERE - 2 RSHIFT 3FFFFFF AND 94000000 OR , ;

\ --- jumps. Until its target is known, a jump has the distance to the one before it that goes there, too ---
0 CONSTANT EQ   1 CONSTANT NE   2 CONSTANT HS   3 CONSTANT LO   6 CONSTANT VS   8 CONSTANT HI   9 CONSTANT LS
A CONSTANT GE   B CONSTANT LT   C CONSTANT GT   D CONSTANT LE
14000000 CONSTANT B%   54000000 CONSTANT BC%               \ b; b.eq, + a condition for others
: AIMED   ( distance code -- i ) DUP B% = IF SWAP 3FFFFFF AND ELSE SWAP 7FFFF AND 5 LSHIFT THEN OR ;
: TO,     ( to code -- ) SWAP HERE - 2 RSHIFT SWAP AIMED , ;
: LINK,   ( code a -- ) \ a: the last one
  DUP @ ?DUP IF HERE SWAP - 2 RSHIFT ELSE 0 THEN  HERE ROT !  SWAP AIMED , ;
: LAND    ( last -- ) \ all of them arrive here
  BEGIN DUP WHILE  DUP DUP @ DUP FC000000 AND B% = IF B% ELSE DUP FF00001F AND THEN >R                   ( a a i )
    R@ B% = IF 3FFFFFF AND ELSE 5 RSHIFT 7FFFF AND THEN  ?DUP IF 4 * - ELSE DROP 0 THEN SWAP             ( before a )
    HERE OVER - 2 RSHIFT R> AIMED SWAP ! REPEAT DROP ;

\ --- what is known of a value: bits for what it may be ---
1 CONSTANT %I   2 CONSTANT %D   4 CONSTANT %S   8 CONSTANT %O   10 CONSTANT %BO   20 CONSTANT %NIL   40 CONSTANT %ELSE   80 CONSTANT %H
100 CONSTANT %BIG   200 CONSTANT %LOW                      \ with %I: it may be the largest, the smallest integer
301 CONSTANT %INTS   303 CONSTANT %NUM   3FF CONSTANT %ANY
: ONLY?   ( kinds these -- f ) -1 XOR AND 0= ;
: KIND-OF ( v -- kinds )
  DUP -1 = IF DROP DUP 7FFFFFFF = IF DROP 101 ELSE 80000000 = IF 201 ELSE 1 THEN THEN EXIT THEN NIP
  DUP DOUBLE? IF DROP %D EXIT THEN  DUP %OBJ = IF DROP %O EXIT THEN  DUP %STR = IF DROP %S EXIT THEN  DUP %BOOL = IF DROP %BO EXIT THEN
  DUP %UNDEF = OVER %NULL = OR IF DROP %NIL EXIT THEN  %HOLE = IF %H ELSE %ELSE THEN ;
\ a value: 0 kinds, 4 where: 0 on the JS stack, 1 in X, 2 in W without its other half, 3 in D (register + 20), 4 a constant,
\ 5 still in the frame; 8 the register, or the constant's address, C the constant, 14 its place in the frame + 1
18 CONSTANT V#
CREATE VA V# ALLOT   CREATE VB V# ALLOT   CREATE VC V# ALLOT   CREATE VR V# ALLOT
: WHERE   4 + ;   : REG 8 + ;   : CON C + ;   : PL 14 + ;
: IN-R?   ( v -- f ) WHERE @ DUP 0<> SWAP 4 < AND ;
: INT?    ( v -- f ) @ %INTS ONLY? ;

\ --- tables: their own pages in the dictionary, only while a function is made. Not at a fixed place: on the phone
\ the page tables lie at 1FD000 ---
8000 CONSTANT CELLS#MAX            \ bytes of cells; a longer function stays as cells
HERE FFF + -1000 AND DP !  HERE CONSTANT CELLS0   CELLS#MAX ALLOT
HERE CONSTANT LABELS0   CELLS#MAX 2* 10 + ALLOT   \ for each cell: its place in the code, or the last jump to it; the kinds of all locals there + 1 placed + 2 a label
HERE CONSTANT KINDS0   8000 ALLOT  HERE CONSTANT KINDS1   \ those kinds: a cell for each local
HERE CONSTANT LOCALS   300 CONSTANT LOCALS#                \ now
LOCALS C00 + CONSTANT USES   LOCALS D00 + CONSTANT HOLDS   LOCALS E00 + CONSTANT RAW?   \ registers: how many need it, the local in it + 1, only 32 bits
LOCALS F00 + CONSTANT VIEW-HINTS  \ a view kind + 1 attached to a register value
LOCALS 1000 + CONSTANT ANYS        \ kinds of locals where nothing is known
LOCALS 1C00 + CONSTANT EXAMPLES    \ a view kind + 1 per sampled parameter, 0 if absent
LOCALS 2000 + CONSTANT SV0   A8 CONSTANT SV#MAX            \ the end of the JS stack
\ cold code: 0 last jump there, 4 its place, or -1: needed, 8 where it goes on, C word, 10 IC, 14 how many values, 18 what the result is, 1C where, 20 values
LOCALS 3000 + CONSTANT COLD0   68 CONSTANT COLD#   LOCALS 5D80 + CONSTANT COLD1
LOCALS 6000 + CONSTANT LOCAL-SAMPLES  \ sampled object address per local
LOCALS 6C00 + CONSTANT REG-SAMPLES    \ sampled object address per register
LOCALS 7000 + CONSTANT SW-PATCHES     \ jump table patches: entry, label-off, table
LOCALS A000 + FFF + -1000 AND DP !   \ code goes on in a page of its own
VARIABLE N-LOCALS   VARIABLE KINDS>   VARIABLE CHANGED
VARIABLE SV#   VARIABLE COLD>   VARIABLE NOW               \ the cold code of what we do now
VARIABLE DEAD                      \ nobody gets here
VARIABLE CC                        \ the condition that is Forth's flag, or -1
VARIABLE FC#   CREATE FC 20 ALLOT  \ constants on Forth's stack
VARIABLE FIX-L   VARIABLE FIX-K    \ if CC holds, this local + 1 is not of this kind
VARIABLE IC
: USE     ( r -- a ) 4 * USES + ;   : HOLD ( r -- a ) 4 * HOLDS + ;   : RAW ( r -- a ) 4 * RAW? + ;
: LOCAL-K ( n -- a ) 4 * LOCALS + ;
: SV      ( i -- v ) V# * SV0 + ;

\ --- registers ---
CREATE XPOOL 4 C, 5 C, 6 C, 7 C, 8 C, C C, D C, 0 C,
CREATE DPOOL 22 C, 23 C, 24 C, 25 C, 26 C, 27 C, 30 C, 31 C, 32 C, 33 C, 34 C, 35 C, 36 C, 37 C, 0 C,
VARIABLE LAST-R   VARIABLE USED-D
: FREE#   ( pool -- n ) 0 SWAP BEGIN DUP C@ DUP WHILE USE @ 0= IF SWAP 1+ SWAP THEN 1+ REPEAT 2DROP ;
: EMPTY-R ( pool -- r|0 ) BEGIN DUP C@ DUP WHILE DUP USE @ OVER HOLD @ OR 0= IF NIP EXIT THEN DROP 1+ REPEAT NIP ;
: OLD-R   ( pool -- r ) \ prefer evicting a cached local over a cached env pointer
  DUP BEGIN DUP C@ DUP WHILE DUP USE @ 0= OVER LAST-R @ = 0= AND OVER HOLD @ 1000 U< AND IF NIP NIP EXIT THEN DROP 1+ REPEAT 2DROP
  BEGIN DUP BEGIN DUP C@ DUP WHILE DUP USE @ 0= OVER LAST-R @ = 0= AND IF NIP NIP EXIT THEN DROP 1+ REPEAT 2DROP
    LAST-R @ 0= IF S" JS: no register" ERROR THEN 0 LAST-R ! AGAIN ;
: TAKE    ( pool -- r ) DUP DPOOL = IF 1 USED-D ! THEN DUP EMPTY-R ?DUP IF NIP ELSE OLD-R THEN  DUP LAST-R !  0 OVER HOLD !  0 OVER VIEW-HINTS + C!  0 OVER 4 * REG-SAMPLES + !  1 OVER USE ! ;
: FREED   ( v -- ) DUP IN-R? IF -1 SWAP REG @ USE +! ELSE DROP THEN ;
: FIND-R  ( pl pool -- r|0 ) BEGIN DUP C@ DUP WHILE 2PICK OVER HOLD @ = IF NIP NIP EXIT THEN DROP 1+ REPEAT NIP NIP ;
: LOSE-L  ( pl -- ) 38 FOR DUP R@ 1- HOLD @ = IF 0 R@ 1- HOLD ! THEN NEXT DROP ;
: LOSE    ( -- ) HOLDS 100 JS-ZERO  0 LIMITS? ! ;            \ somebody else had the registers
VARIABLE ENV0#   VARIABLE ENV0-PIN?   VARIABLE HAS-ENTER?   VARIABLE ENTERED?
: ENV0,   ( -- ) D 1C 0 LDW, D D ADDR, D D 18 LDW, D D ADDR, ;
: LIMITS, ( -- ) LIMITS? @ 0= IF B2607FEE , B25C6FEF , ENV0-PIN? @ ENTERED? @ AND IF ENV0, THEN 1 LIMITS? ! THEN ;

\ --- values ---
: IN-FRAME ( t v -- t 28 offset ) PL @ 1- 8 * 1C SWAP ;
: LOADED  ( v -- ) \ from the frame. What is an integer or a double for sure comes as that, without a check
  DUP WHERE @ 5 = 0= IF DROP EXIT THEN  >R  R@ @ %D =     ( double )
  R@ PL @ OVER IF DPOOL ELSE XPOOL THEN FIND-R ?DUP IF 1 OVER USE +! ELSE                       ( double r )
    DUP IF DPOOL ELSE XPOOL THEN TAKE  R@ PL @ OVER HOLD !  R@ INT? OVER RAW !
    OVER IF DUP R@ IN-FRAME LDD, ELSE DUP R@ IN-FRAME R@ INT? IF LDW, ELSE LDX, THEN THEN THEN
  DUP R@ REG !  SWAP IF DROP 3 ELSE RAW @ IF 2 ELSE 1 THEN THEN R> WHERE ! ;
: X,      ( v r -- ) \ into this register, as JS has it
  SWAP DUP WHERE @                                        ( r v where )
  DUP 1 = IF DROP REG @ MV, EXIT THEN  DUP 2 = IF DROP REG @ BOX, EXIT THEN  DUP 3 = IF DROP REG @ 9E660000 I2, EXIT THEN
  4 = IF CON DUP @ SWAP 4 + @ MOVX, EXIT THEN  IN-FRAME LDX, ;
: IN-X    ( v r -- r' ) OVER WHERE @ 1 = IF DROP REG @ ELSE TUCK X, THEN ;  \ in some register, this one if need be
: POP-V   ( v -- )
  SV# @ IF -1 SV# +!  SV# @ SV OVER V# BYTES ELSE %ANY OVER ! 0 OVER WHERE ! 0 OVER PL ! THEN
  DUP WHERE @ IF DROP ELSE XPOOL TAKE  DUP 1A F85F8C00 I2,  OVER REG ! 1 SWAP WHERE ! THEN ;               \ ldr x,[x26,#-8]!
: STORED  ( i -- ) SV DUP FREED 0 OVER WHERE ! 0 SWAP PL ! ;
: STP,    ( r r -- ) A LSHIFT OR A8810340 OR , ;           \ stp x,x,[x26],#16
: FLUSH   ( -- ) \ all on the JS stack
  0 BEGIN DUP SV# @ < WHILE  DUP SV WHERE @ IF
    DUP SV 9 IN-X  OVER 1+ SV# @ < IF OVER 1+ SV A IN-X STP, DUP STORED 1+ ELSE 1A F8008400 I2, THEN  DUP STORED THEN 1+ REPEAT DROP ;
: PUSH-V  ( v -- ) SV# @ SV#MAX = IF FLUSH 0 SV# ! THEN  SV# @ SV V# BYTES  1 SV# +! ;
: IS      ( kinds where r v -- ) >R  R@ REG !  R@ WHERE !  R@ !  0 R> PL ! ;
: NEW-R   ( kinds where -- r ) DUP 3 = IF DPOOL ELSE XPOOL THEN TAKE DUP >R VR IS R> ;               \ VR is there
: PUSH-C  ( v a -- ) >R 2DUP VR CON 4 + ! VR CON !  KIND-OF 4 R> VR IS  VR PUSH-V ;
: COPY    ( v -- ) DUP IN-R? IF 1 OVER REG @ USE +! THEN PUSH-V ;

\ --- cold code ---
: JUMPS,  ( condition -- ) BC% OR NOW @ LINK, ;            \ to the cold code of this operation
: NEW-COLD ( -- a ) COLD> @ DUP COLD# JS-ZERO  COLD# COLD> +! ;
: BEGINS  ( -- ) NEW-COLD NOW ! ;
: ENDS-AS ( what n how r -- ) \ the operation is complete, here it goes on
  NOW @ >R  R@ 1C + ! R@ 18 + ! R@ 14 + ! R@ C + !  IC @ R@ 10 + ! 0 IC !  HERE R@ 8 + !
  VA R@ 20 + V# BYTES VB R@ 38 + V# BYTES VC R> 50 + V# BYTES ;
: ENDS-VR ( what n -- ) VR WHERE @ VR REG @ ENDS-AS ;
: FLAGS,  ( condition -- ) \ so that it holds if W0 is -1, and not if it is 0
  DUP GT = OVER NE = OR IF DROP 6B0003FF , EXIT THEN      \ cmp wzr,w0
  DUP EQ = OVER LE = OR IF DROP 31000400 , EXIT THEN    \ adds w0,w0,#1
  GE = IF 2A2003E0 , THEN 7100001F , ;                     \ mvn w0,w0 if it is >=; cmp w0,#0
: CALL-W  ( what -- ) DUP 10000 U< IF 10 SWAP MOVW, USED-D @ IF ['] RSLOW ELSE ['] RSLOW-X THEN THEN BL, ;
: CALL-FORTH, ( xt -- ) DUP 40 < IF 0 ELSE DUP @ 5 = THEN IF BL, ELSE 11 SWAP MOVW, ['] THREAD BL, THEN ;
: >D,     ( d x -- ) 9E670000 I2, ;   : W>D, ( d w -- ) 1E620000 I2, ;
: D>I,    ( x d -- ) \ cut off, else to the operation's cold code: fcvtzs x,d; cmp x,#1; ccmn x,#1,#1,vc (V if not)
  OVER SWAP 9E780000 I2,  5 LSHIFT DUP F100041F OR , BA417801 OR , ;
: BACK,   ( a -- ) 8 + @ ?DUP IF B% TO, THEN ;
\ --- numbers that turn out to be of the other kind: X as a double, or as 32 bits. 1C: result * 100 + X, 10: the operation or 0 ---
: PARTS   ( a -- r x ) 1C + @ DUP 8 RSHIFT SWAP FF AND ;
: ELSE,   ( a condition -- ) SWAP 10 + @ 4 + @ SWAP BC% OR TO, ;
: FROM-INT ( a -- ) DUP 10 + @ IF DUP PARTS NIP E CMPX, DUP LO ELSE, THEN  DUP PARTS W>D, BACK, ;
: TO-BITS ( a -- ) DUP PARTS NIP F CMPX, DUP HS ELSE,  DUP PARTS NIP 0 SWAP >D,  DUP PARTS DROP 0 D>I, DUP VS ELSE,  BACK, ;
: ARGS-X, ( a -- ) DUP 14 + @ FOR DUP R@ 1- V# * 20 + + R@ 1- X, NEXT DROP ;
: PUSH-F, ( n -- ) B81FCEF6 , 16 SWAP MOVW, ;              \ str w22,[x23,#-4]!
: MORE-ROOM? ( -- ) HERE 1000 + CODE-END @ U> IF S" too much code" JS-RANGEERROR THEN ;
VARIABLE COLD-J
: IC@A    ( a off -- ) SWAP C + @ FFF AND + 0 SWAP B SWAP LDW, ;
: SUB-COLD ( kind -- a ) NEW-COLD TUCK 18 + !  -1 NOW @ 4 + !  NOW @ OVER 10 + ! ;
: COLD-SET-EXTRA ( a -- )
  7202041F , DUP NE ELSE,  A A 8 LDW,  A A ADDR,  12003C00 ,  BACK, ;
: COLD-GET-OWN ( a -- )
  0 0 CMPI, 0 COLD-J ! LT BC% OR COLD-J LINK,
  A A 8 LDW,  A A ADDR,  12003C00 ,  DUP BACK,
  COLD-J @ LAND  DUP 10 IC@A  2 1D 8 LDW,  0 2 CMPW,  DUP NE ELSE,
  DUP C IC@A  AA1403EA ,  BACK, ;
: COLD-GET-PROTO ( a -- )
  7140401F , 0 COLD-J ! LO BC% OR COLD-J LINK,
  A A 8 LDW,  A A ADDR,  12003C00 ,  COLD-J @ LAND  BACK, ;
: COLD-TLEN ( a -- )
  0 A 39400000 I2,  0 1E CMPI,  DUP NE ELSE,
  2 TYPED-LEN-VER VM-ADDR,  0 2 0 LDW,  2 TYPED-LEN-VER @ MOVW,  0 2 CMPW,  DUP NE ELSE,
  0 A 18 LDW,  0 9 CMPI,  DUP HS ELSE,
  2 TYPED-SHAPES @ ELEMS 8 + MOVW,  2 2 ADDR,
  0 2 0 F8605800 I3,  9 0 CMPW,  DUP NE ELSE,
  0 A 10 LDW,  DUP 1C + @ 0 BOX,  BACK, ;
: COLD-GET-PIC ( a -- )
  DUP 20 IC@A  9 0 CMPW,  DUP NE ELSE,
  DUP 24 IC@A  7140401F ,  0 COLD-J ! LO BC% OR COLD-J LINK,
  0 0 CMPI,  DUP GE ELSE,
  DUP 2C IC@A  2 1D 8 LDW,  0 2 CMPW,  DUP NE ELSE,
  DUP 28 IC@A  AA1403EA ,  COLD-J @ LAND  BACK, ;
: COLD-SET-PIC ( a -- )
  DUP 20 IC@A  9 0 CMPW,  DUP NE ELSE,
  DUP 24 IC@A  7140401F ,  DUP HS ELSE,  BACK, ;
: COLD-WRAP ( a -- )
  DUP ARGS-X,  DUP C + @ CALL-W
  1 OVER 5C + @ MOVW,  1 1 BOX,
  DUP 10 + @ CALL-W
  DUP 1C + @ 1F 0 2A000000 I3,  BACK, ;
: COLD-GREY ( a -- )
  11 OVER 1C + @ 14 CB000000 I3,
  DUP 10 + @ DUP 1000 U< IF 11 11 ROT A LSHIFT 11000000 OR I2, ELSE A SWAP MOVW, 0B0A0231 , THEN
  ['] RGREY BL,  BACK, ;
: COLD-TRUTH-OBJ ( a -- )
  9 6 CMPI,  DUP NE ELSE,
  A OVER 1C + @ ADDR,  9 A 39400000 I2,  9 1F CMPI,  DUP EQ ELSE,  BACK, ;
: DO-COLD ( a -- )
  DUP @ OVER 4 + @ OR 0= IF DROP EXIT THEN  MORE-ROOM?  DUP @ LAND  HERE OVER 4 + !
  DUP 18 + @ DUP 5 = IF DROP FROM-INT EXIT THEN  DUP 6 = IF DROP TO-BITS EXIT THEN
  DUP 8 = IF DROP COLD-SET-EXTRA EXIT THEN  DUP 9 = IF DROP COLD-GET-OWN EXIT THEN
  DUP A = IF DROP COLD-GET-PROTO EXIT THEN  DUP B = IF DROP COLD-TLEN EXIT THEN
  DUP C = IF DROP COLD-GET-PIC EXIT THEN  DUP D = IF DROP COLD-SET-PIC EXIT THEN
  DUP E = IF DROP COLD-WRAP EXIT THEN  DUP F = IF DROP COLD-GREY EXIT THEN
  DUP 10 = IF DROP COLD-TRUTH-OBJ EXIT THEN
  7 = IF DUP 10 + @ PUSH-F, DUP C + @ CALL-FORTH, BACK, EXIT THEN     \ a Forth call with one constant operand
  DUP ARGS-X,  DUP 10 + @ ?DUP IF 11 SWAP MOVW, THEN  DUP C + @ CALL-W
  DUP 1C + @ OVER 18 + @                                  ( a r how )
  DUP 1 = IF OVER 0 MV, THEN  DUP 2 = IF OVER 1F 0 2A000000 I3, THEN
  DUP 3 = IF ['] R>D BL, OVER 0 1E604000 I2, THEN  4 = IF FLAGS, ELSE DROP THEN  BACK, ;
: COLDS   ( -- ) COLD0 BEGIN DUP COLD> @ U< WHILE DUP DO-COLD COLD# + REPEAT DROP  COLD0 COLD> ! ;
VARIABLE OVER-IT
: ROOMY   ( -- ) \ before an operation: registers and cold code for it. In the middle would be too late: cold code does not run that
  XPOOL FREE# 3 < DPOOL FREE# 4 < OR IF FLUSH THEN
  COLD> @ COLD1 400 - U< 0= IF 0 OVER-IT ! B% OVER-IT LINK, COLDS OVER-IT @ LAND THEN  LIMITS, ;
: 1OP     ( -- ) ROOMY VA POP-V VA LOADED ;
: 2OPS    ( -- ) ROOMY VB POP-V VA POP-V VA LOADED VB LOADED ;
VARIABLE HELD#   CREATE HELDS 20 ALLOT
: HELD    ( r -- ) HELD# @ 4 * HELDS + ! 1 HELD# +! ;      \ until the end of the operation
: DONE    ( -- ) BEGIN HELD# @ WHILE -1 HELD# +! -1 HELD# @ 4 * HELDS + @ USE +! REPEAT ;
: 1DONE   ( -- ) DONE VA FREED ;   : 2DONE 1DONE VB FREED ;
: IN-D    ( v d -- d' ) \ a number as a double, in this register if need be
  OVER WHERE @ 3 = IF DROP REG @ EXIT THEN
  OVER PL @ ?DUP IF DPOOL FIND-R ?DUP IF NIP NIP 1 OVER USE +! DUP HELD EXIT THEN THEN
  OVER WHERE @ 4 = IF SWAP DUP CON 4 + @ -1 = IF CON @ 9 SWAP MOVW, DUP 9 W>D, ELSE REG @ 9 OVER ADRP, OVER 9 ROT FFF AND LDD, THEN EXIT THEN
  OVER @ %NUM ONLY? 2PICK PL @ AND IF DROP DPOOL TAKE DUP HELD OVER PL @ OVER HOLD ! THEN               \ a copy for later
  >R  DUP INT? IF REG @ R@ SWAP W>D, R> EXIT THEN
  DUP @ %D = IF REG @ R@ SWAP >D, R> EXIT THEN
  DUP REG @ F CMPX,  NEW-COLD                             ( v a )
  5 OVER 18 + !  R@ 100 * 2PICK REG @ + OVER 1C + !  OVER @ %NUM ONLY? 0= IF -1 NOW @ 4 + ! NOW @ OVER 10 + ! THEN
  HS BC% OR OVER LINK,  R@ ROT REG @ >D,  HERE SWAP 8 + !  R> ;
: IN-W    ( v r -- r' ) \ an integer, or on to cold code
  OVER WHERE @ 4 = IF TUCK SWAP CON @ MOVW, ELSE DROP DUP INT? 0= IF DUP REG @ E CMPX, LO JUMPS, THEN REG @ THEN ;
: AS-BITS ( v r -- r' ) \ any number as & | ^ see it
  OVER WHERE @ 4 = IF OVER INT? IF IN-W EXIT THEN THEN  OVER INT? IF DROP REG @ EXIT THEN
  OVER @ %D = IF SWAP 0 IN-D OVER SWAP D>I, VS JUMPS, EXIT THEN
  SWAP DUP REG @ E CMPX,  NEW-COLD                        ( r v a )
  6 OVER 18 + !  2PICK 100 * 2PICK REG @ + OVER 1C + !  -1 NOW @ 4 + ! NOW @ OVER 10 + !
  LO BC% OR OVER LINK,  2PICK 1F 3PICK REG @ 2A000000 I3,  HERE SWAP 8 + !  DROP ;

\ --- the words: each handler gets the constants that its word wants ---
CREATE HANDLERS C00 ALLOT   HANDLERS C00 ERASE              \ 100 times xt, handler, how many constants
: FIND-H  ( xt -- a ) DUP 2 RSHIFT OVER + BEGIN FF AND DUP C * HANDLERS + DUP 4 + @ WHILE  2PICK OVER @ = 0= WHILE DROP 1+ REPEAT THEN
  NIP NIP ;
: FOR:    ( n "word" -- ) ' DUP FIND-H TUCK ! LATEST @ 4 + @ OVER 4 + ! 8 + ! ;                          \ the last word is its handler
VARIABLE THIS                      \ the word
: C1      ( -- n ) -1 FC# +! FC# @ 4 * FC + @ ;
: C2      ( -- a b ) C1 C1 SWAP ;
: F-REAL  ( -- ) 0 BEGIN DUP FC# @ < WHILE DUP 4 * FC + @ PUSH-F, 1+ REPEAT DROP 0 FC# ! ;
: ANY-WORD ( -- ) F-REAL FLUSH  THIS @ CALL-FORTH,  LOSE 0 SV# ! ;
: ANYS!   ( n u -- ) FOR %ANY OVER R@ 1- + LOCAL-K ! NEXT DROP ;
: SLOT+1  FC# @ 1- 4 * FC + @ 2 ANYS! ANY-WORD ;           \ it writes to two places in the frame
0 FOR: JITER   0 FOR: JNEXT   0 FOR: JCLOSE   0 FOR: JITEM   0 FOR: JLIST   0 FOR: JITREST
: H-THIS  1 1 ANYS! ANY-WORD ;   0 FOR: JTHIS
: H-TRY
  0 N-LOCALS @ ANYS!
  FC# @ 2 - 4 * FC + @ 200 U< 0= IF ANY-WORD EXIT THEN
  C2 >R >R  F-REAL FLUSH
  B81FCEF6 ,  CB140389 ,  R> 8 * ?DUP IF 9 9 ROT ADDI, THEN  B81FCEE9 ,
  9 R> MOVW,  B81FCEE9 ,  16 GUARD-CONSTANTS MOVW,  ['] JS-GUARD-CORE BL,
  310006DF ,  0 OVER-IT ! NE BC% OR OVER-IT LINK,
  ['] JTRY-RESET CALL-FORTH,  OVER-IT @ LAND  LOSE 0 SV# ! ;   2 FOR: JTRY

VARIABLE IP
VARIABLE END                       \ of its cells
: LABEL   ( off -- a ) 2* LABELS0 + ;
\ --- arithmetic ---
: BOTH-X? ( -- f ) VA WHERE @ 1 = VA INT? 0= AND  VB WHERE @ 1 = VB INT? 0= AND  AND ;
: 2IN-W   ( -- r1 r2 )
  BOTH-X? IF 9 VA REG @ VB REG @ 8A000000 I3,  9 E CMPX, LO JUMPS,  VA REG @ VB REG @
  ELSE VA 1 IN-W VB 2 IN-W THEN ;
VARIABLE OP                        \ the instruction
VARIABLE RK                        \ kinds of the result, if we do not know it better
: IMM?    ( v -- n -1 | 0 ) DUP WHERE @ 4 = IF CON @ DUP 1000 U< DUP 0= IF NIP THEN ELSE DROP 0 THEN ;
: WRAP-NEXT? ( -- mask enc slow -1 | 0 )
  IP @ 10 + END @ U< 0= IF 0 EXIT THEN
  IP @ LABEL 4 + @ 2 AND IF 0 EXIT THEN
  IP @ CELLS0 +
  DUP @ ['] LIT = OVER 8 + @ ['] JINT = AND 0= IF DROP 0 EXIT THEN
  DUP C + @ DUP ['] J| = IF
    DROP 4 + @ DUP 0= IF 0 602 -1 EXIT THEN DROP 0 EXIT
  THEN
  ['] J& = IF 4 + @ DUP JS-LOG-IMM32 IF 502 -1 EXIT THEN DROP ELSE DROP THEN 0 ;
VARIABLE W-ENC
: WRAP+-  ( what code mask enc slow -- )
  IC !  W-ENC !  DUP VC CON !
  IC @ 502 = SWAP 7FFFFFFF U< AND IF 1 ELSE %INTS THEN 2 NEW-R >R
  20000000 - OP !  W-ENC @ IF 9 ELSE R@ THEN >R
  VB IMM? IF VA 1 IN-W SWAP A LSHIFT OP @ 6000000 + OR R> -ROT I2,
  ELSE OP @ B000000 = IF VA IMM? ELSE 0 THEN IF VB 1 IN-W SWAP A LSHIFT 11000000 OR R> -ROT I2,
  ELSE 2IN-W R> -ROT OP @ I3, THEN THEN
  W-ENC @ ?DUP IF R@ 9 ROT 12000000 OR I2, THEN
  2 E R> ENDS-AS  10 IP +! ;
\ 1: they are integers, 2: doubles, 0: something else. A guess, if both are unknown
: PATH    ( guess -- n )
  VA @ %NUM AND 0= VB @ %NUM AND 0= OR IF DROP 0 EXIT THEN  VA @ %D = VB @ %D = OR IF DROP 2 EXIT THEN
  VA INT? VB INT? OR IF DROP 1 THEN ;
: NUMS?   ( -- f ) VA @ VB @ OR %NUM ONLY? ;
: BY-CALL ( what kinds -- ) VA 0 X, VB 1 X, SWAP CALL-W  1 NEW-R 0 MV, 2DONE VR PUSH-V ;
: SURE?   ( edge -- f ) \ by 1, and VA is an integer that is not at this edge
  VA @ AND 0= VA INT? AND VB IMM? IF 1 = ELSE 0 THEN AND ;
: INT+-   ( what n edge code -- ) \ adds or subs with registers
  2PICK 2 = IF WRAP-NEXT? IF >R >R >R NIP NIP R> R> R> WRAP+- EXIT THEN THEN
  OP !  DUP SURE? IF 1 OR 2 NEW-R  VA 1 IN-W  OP @ 6000400 + I2,            \ no overflow: a comparison before said so
  ELSE DROP
    VB IMM? IF VA 1 IN-W SWAP A LSHIFT OP @ 6000000 + OR 9 -ROT I2,
    ELSE OP @ 2B000000 = IF VA IMM? ELSE 0 THEN IF VB 1 IN-W SWAP A LSHIFT 31000000 OR 9 -ROT I2,
    ELSE 2IN-W 9 -ROT OP @ I3, THEN THEN
    VS JUMPS,  RK @ 1 NEW-R 9 BOX, THEN ENDS-VR ;
: DBL2    ( what n code -- )
  OP !  VA 0 IN-D VB 1 IN-D  RK @ %NUM = IF %D 3 NEW-R -ROT OP @ I3, ELSE 0 -ROT OP @ I3, RK @ 1 NEW-R 0 9E660000 I2, THEN ENDS-VR ;
: PUT2    ( -- ) 2DONE VR PUSH-V ;
: BIG-PAIR? ( -- f ) VA @ VB @ AND %O AND ;   \ both could be BigInts or become them through ToPrimitive
\ Two unknown values may both be BigInts. Check their number tags on the
\ fast path and keep a tagged result for the other path through R+.
: H+      2OPS BEGINS  BIG-PAIR? IF 30F ELSE NUMS? IF %NUM ELSE 307 THEN THEN RK !
  1 PATH ?DUP 0= IF ['] R+ VA @ %S = VB @ %S = OR IF %S ELSE RK @ THEN BY-CALL EXIT THEN
  1 = IF ['] R+ 2 %BIG 2B000000 INT+- ELSE ['] R+ 2 1E602800 DBL2 THEN PUT2 ;   0 FOR: J+
: H-      2OPS BEGINS  BIG-PAIR? IF 30B ELSE %NUM THEN RK !  1 PATH ?DUP 0= IF ['] R- RK @ BY-CALL EXIT THEN
  1 = IF ['] R- 2 %LOW 6B000000 INT+- ELSE ['] R- 2 1E603800 DBL2 THEN PUT2 ;   0 FOR: J-
: ABOVE0? ( v -- f ) DUP WHERE @ 4 = IF CON @ 0 > ELSE DROP 0 THEN ;
: INT*    2IN-W 2DUP 9 -ROT 9B207C00 I3, EB29C13F , NE JUMPS,  \ smull x9,..; cmp x9,w9,sxtw
  VA ABOVE0? VB ABOVE0? OR IF 2DROP ELSE
    \ With integer inputs a zero product is +0 unless one input is negative.
    35000089 , 0 -ROT 2A000000 I3, 0 0 CMPI, LT JUMPS,    \ cbnz w9,+16; orr w0,a,b
  THEN  RK @ 1 NEW-R 9 BOX, ['] R* 2 ENDS-VR ;
: H*      2OPS BEGINS BIG-PAIR? IF 30B ELSE %NUM THEN RK !
  1 PATH ?DUP 0= IF ['] R* RK @ BY-CALL EXIT THEN
  1 = IF INT* ELSE ['] R* 2 1E600800 DBL2 THEN PUT2 ;   0 FOR: J*
: H/      2OPS BEGINS  BIG-PAIR? IF 30B ELSE %NUM THEN RK !  2 PATH 0= IF ['] R/ RK @ BY-CALL ELSE ['] R/ 2 1E601800 DBL2 PUT2 THEN ;   0 FOR: J/
: H%      2OPS BEGINS  BIG-PAIR? IF 30B ELSE %NUM THEN RK !  1 PATH 1 = 0=  VB WHERE @ 4 = VB ABOVE0? 0= AND OR IF 402 RK @ BY-CALL EXIT THEN
  VA 1 IN-W VB 2 IN-W                                     ( a b )
  OVER 0 CMPI, LT JUMPS,  VB ABOVE0? 0= IF DUP 0 CMPI, LE JUMPS, THEN
  9 2PICK 2PICK 1AC00800 I3,  SWAP A LSHIFT 1B008000 OR 9 -ROT 9 -ROT I3,   \ udiv w9,a,b; msub w9,w9,b,a
  RK @ 1 NEW-R 9 BOX,  402 2 ENDS-VR PUT2 ;   0 FOR: J%
: ONE     ( -- ) 1 VB ! 4 VB WHERE ! 1 VB CON ! -1 VB CON 4 + ! 0 VB REG ! 0 VB PL ! ;
: 1NUM    ( -- ) \ one value; a constant that is no integer goes to a register
  1OP  VA WHERE @ 4 = VA INT? 0= AND IF XPOOL TAKE VA OVER X, VA REG ! 1 VA WHERE ! THEN  BEGINS ;
: PUT1    ( -- ) 1DONE VR PUSH-V ;
: BIG-UNARY, ( what -- ) VA 0 X, CALL-W 30B 1 NEW-R 0 MV, PUT1 ;
: STEP1   ( what edge code double -- )
  1NUM VA @ %NUM AND 0= IF 2DROP DROP BIG-UNARY, EXIT THEN
  VA @ %O AND IF 30B ELSE %NUM THEN RK ! ONE
  VA @ %D = IF OP ! 2DROP DROP  VA 0 IN-D 1E6E1001 ,  %D 3 NEW-R SWAP 1 OP @ I3, ELSE DROP 1 -ROT INT+- THEN PUT1 ;
: H++     B01 %BIG 2B000000 1E602800 STEP1 ;   0 FOR: J++
: H--     C01 %LOW 6B000000 1E603800 STEP1 ;   0 FOR: J--
: H-NEG   1NUM  VA @ %NUM AND 0= IF 2101 BIG-UNARY, EXIT THEN VA @ %D = IF VA 0 IN-D %D 3 NEW-R SWAP 1E614000 I2, PUT1 EXIT THEN
  VA 1 IN-W  DUP 0 CMPI, EQ JUMPS,  9 1F ROT 6B000000 I3, VS JUMPS,
  VA @ %O AND IF 30B ELSE %NUM THEN 1 NEW-R 9 BOX,  2101 1 ENDS-VR PUT1 ;   0 FOR: JNEG
: H-NUM   1NUM  VA @ %NUM ONLY? IF VA PUSH-V EXIT THEN
  VA REG @ DUP F CMPX,  DUP 5 LSHIFT FA4E2002 OR , LO JUMPS,  %NUM 1 NEW-R SWAP MV,  2001 1 ENDS-VR PUT1 ;   0 FOR: JNUM    \ ccmp x,x14,#2,hs
: H-NUMERIC 1NUM  VA @ %NUM ONLY? IF VA PUSH-V EXIT THEN
  VA REG @ DUP F CMPX,  DUP 5 LSHIFT FA4E2002 OR , LO JUMPS,
  VA @ %O AND IF 30B ELSE %NUM THEN 1 NEW-R SWAP MV,  2801 1 ENDS-VR PUT1 ;   0 FOR: JNUMERIC
: H~      1NUM VA @ %NUM AND 0= IF 2201 BIG-UNARY, EXIT THEN
  VA 1 AS-BITS  VA @ %O AND IF 9 1F ROT 2A200000 I3, %INTS %O OR 1 NEW-R 9 BOX,
  ELSE %INTS 2 NEW-R 1F ROT 2A200000 I3, THEN  2201 1 ENDS-VR PUT1 ;   0 FOR: J~
: MASK?   ( v -- f ) DUP WHERE @ 4 = SWAP INT? AND ;       \ an integer that we know
: SMALL?  ( v -- f ) DUP MASK? IF CON @ 7FFFFFFF U< ELSE DROP 0 THEN ;
: BIT-IMM? ( -- v enc -1 | 0 )
  BIG-PAIR? OP @ 10000000 AND OR IF 0 EXIT THEN
  VB MASK? IF VB CON @ JS-LOG-IMM32 IF VA SWAP -1 EXIT THEN THEN
  VA MASK? IF VA CON @ JS-LOG-IMM32 IF VB SWAP -1 EXIT THEN THEN 0 ;
: BIT-OP  ( what kinds code -- )
  BEGINS  OP ! RK !  BIG-PAIR? IF %INTS %O OR RK ! THEN
  2 PATH 0= IF RK @ BY-CALL EXIT THEN
  BIT-IMM? IF SWAP 1 AS-BITS RK @ 2 NEW-R SWAP ROT OP @ 8000000 + OR I2,  2 ENDS-VR PUT2 EXIT THEN
  BOTH-X? IF 2IN-W ELSE VA 1 AS-BITS VB 2 AS-BITS THEN
  \ AS-BITS sends objects to the original operation. A BigInt returned
  \ there must survive the join in a full X register, including its tag.
  RK @ %O AND IF 9 -ROT OP @ I3, RK @ 1 NEW-R 9 BOX,
  ELSE RK @ 2 NEW-R -ROT OP @ I3, THEN  2 ENDS-VR PUT2 ;
: SHIFT   ( what code by-a-constant kinds -- ) \ the third adds how far
  2OPS  VB MASK? VA @ %NUM AND 0<> AND IF RK ! NIP BEGINS  VA 1 AS-BITS RK @ 2 NEW-R SWAP ROT I2, 2 ENDS-VR PUT2
  ELSE DROP DROP %INTS SWAP BIT-OP THEN ;
: BY#     ( -- n ) SV# @ IF SV# @ 1- SV DUP MASK? IF CON @ 1F AND EXIT THEN DROP THEN 0 ;                \ how far is it, if we know
: BY-KIND ( n -- kinds ) IF 1 ELSE %INTS THEN ;            \ from 1 on: neither the largest nor the smallest integer
: H&      2OPS 502 VA SMALL? VB SMALL? OR BY-KIND 0A000000 BIT-OP ;   0 FOR: J&
: H|      2OPS VB MASK? VB CON @ 0= AND IF
    VA INT? IF VA PUSH-V EXIT THEN
    VA @ %NUM AND IF BEGINS VA 1 AS-BITS %INTS 2 NEW-R 1F ROT 2A000000 I3, 602 2 ENDS-VR PUT2 EXIT THEN
  THEN 602 %INTS 2A000000 BIT-OP ;   0 FOR: J|
: H^      2OPS 702 %INTS 4A000000 BIT-OP ;   0 FOR: J^
: H<<     802 1AC02000 BY# DUP NEGATE 1F AND 10 LSHIFT 1F ROT - A LSHIFT OR 53000000 OR %INTS SHIFT ;   0 FOR: J<<
: H>>     902 1AC02800 BY# DUP 10 LSHIFT 13007C00 OR SWAP BY-KIND SHIFT ;   0 FOR: J>>
: H>>>    BY# ?DUP IF A02 1AC02400 ROT 10 LSHIFT 53007C00 OR 1 SHIFT EXIT THEN
  2OPS BEGINS  2 PATH 0= IF A02 %NUM BY-CALL EXIT THEN     \ from 2^31 on it is a double
  VA 1 AS-BITS VB 2 AS-BITS 9 -ROT 1AC02400 I3,  9 0 CMPI, LT JUMPS,  %NUM 1 NEW-R 9 BOX,  A02 2 ENDS-VR PUT2 ;   0 FOR: J>>>

\ --- comparisons leave a condition, the next word jumps on it ---
: CC!     ( condition -- ) CC !  0 FIX-L ! ;
: FIXES   ( condition -- ) \ of two integers: a < b, so a is not the largest one
  NOW @ @ IF DROP EXIT THEN  DUP LT = OVER LE = VB SMALL? AND OR IF DROP %BIG ELSE
    DUP GT = SWAP GE = VB SMALL? AND OR IF %LOW ELSE EXIT THEN THEN FIX-K !  VA PL @ FIX-L ! ;
: COMPARE ( what condition -- )
  BEGINS  1 PATH ?DUP 0= IF VA 0 X, VB 1 X, SWAP CALL-W DUP FLAGS, 2DONE CC! EXIT THEN
  1 = IF VB IMM? IF VA 1 IN-W SWAP CMPI, ELSE 2IN-W CMPW, THEN  DUP CC! DUP FIXES
  ELSE VA 0 IN-D VB 1 IN-D  2PICK DUP LT = SWAP LE = OR IF SWAP ROT 7 XOR -ROT THEN                      \ b > a: NaN gives false
    0 -ROT 1E602000 I3,  DUP CC! THEN
  2 SWAP 4 SWAP ENDS-AS 2DONE ;
: H<      2OPS ['] RLT LT COMPARE ;   0 FOR: J<    : H> 2OPS ['] RGT GT COMPARE ;   0 FOR: J>
: H<=     2OPS ['] R<= LE COMPARE ;   0 FOR: J<=   : H>= 2OPS ['] R>= GE COMPARE ;   0 FOR: J>=
: NIL?,   ( v -- ) 9 SWAP 1 IN-X D360FC00 I2,  11002129 , 9 1 CMPI, ;       \ add w9,w9,#8: undefined 0, null 1
: H===    2OPS  VA @ 30F AND 0= VB @ 30F AND 0= OR IF VA 0 IN-X VB 1 IN-X CMPX, 2DONE EQ CC! ELSE ['] R=== EQ COMPARE THEN ;   0 FOR: J===
: H==     2OPS  VB @ %NIL = IF VA ELSE VA @ %NIL = IF VB ELSE ['] R== EQ COMPARE EXIT THEN THEN NIL?, 2DONE LS CC! ;   0 FOR: J==
: H-NULL? 1OP VA NIL?, VA PUSH-V LS CC! ;   0 FOR: JNULLISH?
: H-UNDEF? 1OP VA 1 IN-X HI, 8 IS, VA PUSH-V EQ CC! ;   0 FOR: JUNDEF?
: H-TYPEOF-IS
  C1 >R  1OP  VA 1 IN-X
  R@ 0 = IF HI, 8 IS, R> DROP 1DONE EQ CC! EXIT THEN
  R@ 1 = IF HI, 6 IS, R> DROP 1DONE EQ CC! EXIT THEN
  R@ 2 = IF DUP F CMPX, 5 LSHIFT FA4E2002 OR , R> DROP 1DONE HS CC! EXIT THEN
  R@ 3 = IF HI, 3 IS, R> DROP 1DONE EQ CC! EXIT THEN
  R@ 4 = IF HI, 4 IS, R> DROP 1DONE EQ CC! EXIT THEN
  R@ 6 = IF
    DUP HI, 7 IS, 0 OVER-IT ! EQ BC% OR OVER-IT LINK,
    2 IS, NE BC% OR OVER-IT LINK,
    A SWAP ADDR, 9 A 39400000 I2, 9 12 CMPI, 7A5F1924 , 1A9F07E9 , 9 1 CMPI,
    OVER-IT @ LAND R> DROP 1DONE EQ CC! EXIT THEN
  DUP HI, 2 IS, 0 OVER-IT ! NE BC% OR OVER-IT LINK,
  A SWAP ADDR, 9 A 39400000 I2, 9 R> 5 = IF 12 ELSE 1F THEN CMPI,
  OVER-IT @ LAND 1DONE EQ CC! ;   1 FOR: JTYPEOF-IS
: H-STD-INC
  ROOMY BEGINS
  9 INC-CACHE VM-ADDR,  29400129 ,  9 0 CMPI, EQ JUMPS,
  1 1D 8 LDW,  0 1 CMPW, NE JUMPS,
  1 ARRAY-INCLUDES VM-ADDR,  1 1 0 LDW,
  9 9 ADDR,  0 9 0 LDX,  0 HI, 2 IS,  0 0 1 7A400000 I3,
  2910 0 4 EQ ENDS-AS  EQ CC! ;   0 FOR: STANDARD-INCLUDES?
: LIST-MASKS ( array -- len-mask c0-mask )
  0 0 ROT DUP LENGTH >R ELEMS 8 + R> FOR
    DUP @ >R
    ROT 1 R@ LEN 1F UMIN LSHIFT OR
    ROT R@ C@ %LATIN = R@ LEN 0<> AND IF 1 R@ C + C@ 1F AND LSHIFT OR ELSE DROP -1 THEN
    R> DROP ROT 8 +
  NEXT DROP ;
: H-STR-LIST
  2OPS VA 0 X, VB 1 X,
  VA WHERE @ 4 = IF VA CON @ LIST-MASKS 3 SWAP MOVW, 2 SWAP MOVW, ELSE 2 -1 MOVW, 3 -1 MOVW, THEN
  ['] R-LITERAL-LIST BL,  %BO 1 NEW-R 0 MV,  2DONE VR PUSH-V ;   0 FOR: JSTRING-LIST-INCLUDES
: H-STARTS-LIT
  2OPS BEGINS
  9 STARTS-CACHE VM-ADDR,  29400129 ,  9 0 CMPI, EQ JUMPS,
  1 1D 8 LDW,  0 1 CMPW, NE JUMPS,
  1 STRING-STARTS VM-ADDR,  1 1 0 LDW,
  9 9 ADDR,  0 9 0 LDX,  0 HI, 2 IS,  0 0 1 7A400000 I3, NE JUMPS,
  VA 0 X, VB 1 X, ['] R-STARTS-LITERAL BL,
  F100001F , EQ JUMPS,
  %ANY 1 NEW-R 0 MV,  2B02 2 ENDS-VR PUT2 ;   0 FOR: JSTRING-STARTS-LITERAL
: PUSH-F  ( n -- ) FC# @ 7 = IF F-REAL THEN  FC# @ 4 * FC + ! 1 FC# +! ;    \ a constant for Forth
: H-TRUTH 1OP
  VA WHERE @ 4 = IF VA CON DUP @ SWAP 4 + @ TRUTH PUSH-F EXIT THEN
  VA @ %D = IF 0 VA 0 IN-D 1E60C000 I2, 1E602008 , 1DONE GT CC! EXIT THEN   \ fabs d0,d; fcmp d0,#0.0: NaN is false, too
  VA @ 331 ONLY? IF VA REG @ 0 CMPI, 1DONE NE CC! EXIT THEN
  VA @ %O = IF BEGINS  A VA REG @ ADDR,  9 A 39400000 I2,  9 1F CMPI, EQ JUMPS,
    ['] RTRUE 1 4 NE ENDS-AS 1DONE NE CC! EXIT THEN
  BEGINS  VA REG @ DUP HI,  11002129 ,  9 2 CMPI,  7A478924 ,               \ UNDEF/NULL/BOOL/INT straight-line
  10 SUB-COLD  OVER OVER 1C + !  NE BC% OR OVER LINK,
  SWAP 0 CMPI,  HERE SWAP 8 + !
  ['] RTRUE 1 4 NE ENDS-AS 1DONE NE CC! ;   0 FOR: JTRUTH
: FLAG-CC ( -- ) CC @ 0< IF 710002DF , B84046F6 , NE CC! THEN ;             \ a flag on Forth's stack: cmp w22,#0; ldr w22,[x23],#4
: CC-FLAG ( -- ) CC @ 0< 0= IF B81FCEF6 , CC @ 1 XOR C LSHIFT 5A9F03F6 OR ,  -1 CC! THEN ;               \ csetm w22,condition
: H-BOOL  FC# @ IF ROOMY C1 1 AND %BOOL 0 PUSH-C EXIT THEN  CC @ 0< IF ANY-WORD EXIT THEN
  XPOOL FREE# 2 < IF FLUSH THEN  CC @ 1 XOR C LSHIFT 9A9F07E9 OR ,          \ cset x9,condition
  %BO 1 NEW-R DUP 0 %BOOL MOVX, DUP 9 AA000000 I3,  VR PUSH-V -1 CC! ;   0 FOR: JBOOL
: H-0=    FC# @ IF C1 0= PUSH-F ELSE FLAG-CC CC @ 1 XOR CC! THEN ;   0 FOR: 0=
: H-=     FC# @ 0= IF ANY-WORD EXIT THEN  9 C1 MOVW, 16 9 CMPW, B84046F6 , EQ CC! ;   0 FOR: =
: H-DUP   F-REAL B81FCEF6 , ;   0 FOR: DUP                 \ in front of n =
: H-DROPF FC# @ IF C1 DROP ELSE B84046F6 , THEN ;   0 FOR: DROP

\ --- values from here to there ---
VARIABLE LN                        \ a local
: H-INT   C1 -1 0 PUSH-C ;   1 FOR: JINT
: H-CONST C1 DUP V@ ROT PUSH-C ;   1 FOR: JCONST
: H-UNDEF 0 %UNDEF 0 PUSH-C ;   0 FOR: JUNDEF   : H-HOLE 0 %HOLE 0 PUSH-C ;   0 FOR: JHOLE
: H@      C1 DUP LOCAL-K @ 5 0 VR IS  1+ VR PL !  VR PUSH-V ;   1 FOR: LOCAL@
: NO-COPIES ( -- ) \ LN changes: who is still in the frame gets a register
  SV# @ FOR R@ 1- SV DUP PL @ LN @ 1+ = IF DUP LOADED 0 SWAP PL ! ELSE DROP THEN NEXT  LN @ 1+ LOSE-L  LN @ 2000 + LOSE-L ;
: SAMPLE-OBJ ( v -- o|0 )
  DUP WHERE @ 1 = IF DUP REG @ 4 * REG-SAMPLES + @ ?DUP IF NIP EXIT THEN THEN
  PL @ ?DUP IF 1- DUP LOCALS# U< IF 4 * LOCAL-SAMPLES + @ EXIT THEN DROP THEN 0 ;
: TYPED   ( v -- kind+1 | 0 )
  DUP WHERE @ 1 = IF DUP REG @ VIEW-HINTS + C@ ?DUP IF NIP EXIT THEN THEN
  PL @ ?DUP IF 1- EXAMPLES + C@ ELSE 0 THEN ;
: H!      C1 LN !  ROOMY VA POP-V NO-COPIES VA LOADED      \ into the frame at once: what a register has is only a copy
  VA WHERE @ 3 = IF VA REG @ 1C LN @ 8 * STD, ELSE
    VA WHERE @ 2 = LN @ LOCAL-K @ %INTS ONLY? AND IF VA REG @ 1C LN @ 8 * STW,                           \ its other half is right already
    ELSE VA 9 IN-X 1C LN @ 8 * STX, THEN THEN
  VA @ LN @ LOCAL-K !
  LN @ LOCALS# U< IF
    LN @ EXAMPLES + DUP C@ 0= IF VA TYPED SWAP C! ELSE DROP THEN
    LN @ 4 * LOCAL-SAMPLES + DUP @ 0= IF VA SAMPLE-OBJ SWAP ! ELSE DROP THEN
  THEN
  VA IN-R? IF LN @ 1+ VA REG @ HOLD !  VA WHERE @ 2 = VA REG @ RAW ! THEN  VA FREED ;   1 FOR: LOCAL!
: DROPS   ( -- ) SV# @ IF -1 SV# +!  SV# @ SV DUP WHERE @ IF FREED EXIT THEN DROP THEN D100235A , ;      \ sub x26,x26,#8
: H-DROP  DROPS ;   0 FOR: JDROP   : H-2DROP DROPS DROPS ;   0 FOR: J2DROP
: B-A     ( -- ) ROOMY VB POP-V VA POP-V ;
: H-JDUP  ROOMY VA POP-V VA COPY VA PUSH-V ;   0 FOR: JDUP
: H-SWAP  B-A VB PUSH-V VA PUSH-V ;   0 FOR: JSWAP
: H-OVER  B-A VA COPY VB PUSH-V VA PUSH-V ;   0 FOR: JOVER
: H-2DUP  B-A VA COPY VB COPY VA PUSH-V VB PUSH-V ;   0 FOR: J2DUP
: H-NIP   B-A VA FREED VB PUSH-V ;   0 FOR: JNIP
: H-ROT   ROOMY VC POP-V VB POP-V VA POP-V VB PUSH-V VC PUSH-V VA PUSH-V ;   0 FOR: JROT
: H-UNROT ROOMY VC POP-V VB POP-V VA POP-V VC PUSH-V VA PUSH-V VB PUSH-V ;   0 FOR: JUNROT
: NO-HOLE ( what -- ) \ key -> ; throws if the value is one
  C1 IC !  VA @ %H AND IF BEGINS  VA 1 IN-X HI, 9 IS, EQ JUMPS,  1 0 0 ENDS-AS
    VA @ 37F AND VA !  VA PL @ ?DUP IF 1- LOCAL-K DUP @ 37F AND SWAP ! THEN ELSE DROP 0 IC ! THEN ;
: H-HOLE? 1OP 2409 NO-HOLE VA PUSH-V ;   1 FOR: JHOLE?   : H-HOLE!? 1OP 2509 NO-HOLE 1DONE ;   1 FOR: JHOLE!?

\ --- variables that other functions use, too ---
: IN-OUTER ( level -- ) 9 1C 0 LDW, 9 9 ADDR, 9 9 18 LDW, 9 9 ADDR,  FOR 9 9 4 LDW, 9 9 ADDR, NEXT ;
: FAR?    ( -- f ) FC# @ 2 - 4 * FC + @ 7FF8 U< 0= ;       \ no instruction has room for it
\ While the collector greys (JCTX+16), a store into the heap gives what it overwrites to the barrier first
: GREYING, ( -- ) A 1D 10 LDW,  3500000A NOW @ LINK, ;            \ cbnz w10, cold
VARIABLE EV-R
: ENV-R   ( level -- r ) \ cache immutable outer environment pointer (X13 pinned for level 0, else XPOOL)
  DUP 0= ENV0-PIN? @ AND IF DROP D EXIT THEN
  DUP 1000 + XPOOL FIND-R ?DUP IF NIP 1 OVER USE +! DUP HELD EXIT THEN
  DUP 1 = ENV0-PIN? @ AND IF D ELSE
    DUP IF DUP 1- 1000 + XPOOL FIND-R DUP IF 1 OVER USE +! DUP HELD THEN ELSE 0 THEN
  THEN
  XPOOL TAKE DUP HELD EV-R !
  ?DUP IF EV-R @ SWAP 4 LDW, EV-R @ DUP ADDR,
  ELSE
    EV-R @ 1C 0 LDW, EV-R @ DUP ADDR, EV-R @ DUP 18 LDW, EV-R @ DUP ADDR,
    DUP FOR EV-R @ DUP 4 LDW, EV-R @ DUP ADDR, NEXT
  THEN
  1000 + EV-R @ HOLD !  EV-R @ ;
: MINE-R  ( slot -- r ) \ cache local environment pointer in XPOOL (HOLD = 0x2000 + slot)
  DUP 2000 + XPOOL FIND-R ?DUP IF NIP 1 OVER USE +! DUP HELD EXIT THEN
  XPOOL TAKE DUP HELD >R  R@ 1C 2PICK 8 * LDW,  R@ R@ ADDR,  2000 + R@ HOLD !  R> ;
: STORE-ENV ( off r -- )
  A 1D 10 LDW,  NEW-COLD >R
  F R@ 18 + !  OVER R@ 10 + !  DUP R@ 1C + !  3500000A R@ LINK,
  HERE R> 8 + !
  SWAP >R  VA WHERE @ 3 = IF VA REG @ SWAP R> STD, ELSE VA 1 IN-X SWAP R> STX, THEN 1DONE ;
: H-VAR@  FAR? IF ANY-WORD EXIT THEN  ROOMY C2 MINE-R  %ANY 1 NEW-R  SWAP ROT LDX,  DONE VR PUSH-V ;   2 FOR: JVAR@
: H-VAR!  FAR? IF ANY-WORD EXIT THEN  1OP C2 MINE-R STORE-ENV ;   2 FOR: JVAR!
: VIEW-KIND ( v -- kind+1 | 0 )
  %OBJ = IF DUP C@ %TYPED = IF 18 + @ 1+ EXIT THEN THEN DROP 0 ;
: HINT!   ( lo hi r -- )
  SWAP %OBJ = IF 2DUP 4 * REG-SAMPLES + !  SWAP %OBJ VIEW-KIND SWAP VIEW-HINTS + C! ELSE 2DROP THEN ;
: FREE-VAL ( off level -- v -1 | 0 )
  EXAMPLE-ENV @ 0= IF 2DROP 0 EXIT THEN
  EXAMPLE-ENV @ SWAP FOR DUP IF DUP C@ %ENV = IF 4 + @ ELSE DROP 0 THEN THEN NEXT
  DUP IF DUP C@ %ENV = IF 2DUP ENV# 8 * 8 + U< IF + V@ -1 EXIT THEN THEN THEN 2DROP 0 ;
: H-FREE@ FAR? IF ANY-WORD EXIT THEN
  ROOMY C2 2DUP FREE-VAL IF >R >R ENV-R %ANY 1 NEW-R R> R> 2PICK HINT!
  ELSE ENV-R %ANY 1 NEW-R THEN
  SWAP ROT LDX,  DONE VR PUSH-V ;   2 FOR: JFREE@
: H-FREE! FAR? IF ANY-WORD EXIT THEN  1OP C2 ENV-R STORE-ENV ;   2 FOR: JFREE!

\ --- properties. X10: the object, X11: near what the place remembers, see >IC in jsval.fth ---
: ?OBJ    ( v -- ) DUP 3 IN-X  SWAP @ %O = 0= IF DUP HI, 2 IS, NE JUMPS, THEN  A SWAP ADDR, ;
: IC@,    ( t offset -- ) IC @ FFF AND + B SWAP LDW, ;
: SHAPE,  ( v -- ) \ own writable inline property straight-line; way-1 PIC and overflow in cold stubs
  ?OBJ  9 A 4 LDW,  B IC @ ADRP,  0 4 IC@,  9 0 CMPW,
  D SUB-COLD  IC @ OVER C + !  NE BC% OR OVER LINK,
  0 8 IC@,  7140401F ,  8 SUB-COLD  HS BC% OR OVER LINK,
  HERE SWAP 8 + !  HERE SWAP 8 + ! ;
: GET-SHAPE, ( -- )
  VA @ %O = IF VA ?OBJ 9 A 4 LDW, EXIT THEN
  VA 3 IN-X DUP HI, 2 IS, NE JUMPS, A SWAP ADDR, 9 A 4 LDW, ;
: TYPED-LEN-OK? ( -- f )
  TYPED-PROTO @ 0= TYPED-SHAPES @ 0= OR IF 0 EXIT THEN
  $LENGTH @ TYPED-PROTO @ OWN 0= IF 0 EXIT THEN
  %GS AND 0= IF DROP 0 EXIT THEN
  @ 8 + V@ 2DUP FUNC? 0= IF 2DROP 0 EXIT THEN DROP
  INFO DUP C + @ %NATIVE AND SWAP 10 + @ ['] T-LENGTH = AND 0= IF 0 EXIT THEN
  9 FOR
    R@ 1- KIND-PROTO DUP SHAPE PROTO @ TYPED-PROTO @ <> IF DROP R> DROP 0 EXIT THEN
    $LENGTH @ SWAP OWN IF 2DROP R> DROP 0 EXIT THEN
  NEXT -1 ;
: GET-SLOT, ( proto? -- )
  GET-SHAPE,
  VA TYPED DUP 0<> IC @ @ $LENGTH @ = AND TYPED-LEN-OK? AND IF
    1- 8 * TYPED-SHAPES @ ELEMS + 8 + @ >R  DROP
    0 A 39400000 I2,  0 1E CMPI, NE JUMPS,
    0 R> MOVW,  9 0 CMPW, NE JUMPS,
    2 TYPED-LEN-VER VM-ADDR,  0 2 0 LDW,  2 TYPED-LEN-VER @ MOVW,  0 2 CMPW, NE JUMPS,
    0 A 10 LDW,  %ANY 1 NEW-R 0 BOX,  EXIT
  ELSE DROP THEN
  B IC @ ADRP, 0 4 IC@, 9 0 CMPW,
  IC @ @ $LENGTH @ = TYPED-LEN-OK? AND IF B SUB-COLD  -1 OVER 4 + ! ELSE 0 THEN
  C SUB-COLD  OVER ?DUP IF OVER 10 + ! THEN  IC @ OVER C + !  NE BC% OR OVER LINK,
  0 8 IC@,  ROT IF
    0 0 CMPI,  A SUB-COLD  GE BC% OR OVER LINK,
    0 10 IC@,  2 1D 8 LDW,  0 2 CMPW, NE JUMPS,  0 C IC@,  AA1403EA ,
  ELSE
    7140401F ,  9 SUB-COLD  IC @ OVER C + !  HS BC% OR OVER LINK,
  THEN
  HERE SWAP 8 + !  HERE SWAP 8 + !
  %ANY 1 NEW-R DUP A 0 F8606800 I3,
  SWAP ?DUP IF TUCK 1C + !  HERE SWAP 8 + ! ELSE DROP THEN ;
VARIABLE PK-LO   VARIABLE PK-HI
: PEEK-GET ( -- kind )
  VA SAMPLE-OBJ ?DUP IF IC @ @ SWAP PEEK-PROP ?DUP IF >R PK-HI ! PK-LO ! R> EXIT THEN THEN 0 ;
: GET,    ( -- ) \ VA -> VR
  BEGINS VA @ %O AND IF
    PEEK-GET DUP 2 = GET-SLOT,
    IF PK-LO @ PK-HI @ VR REG @ HINT! THEN
    ['] RGET 1 ENDS-VR
  ELSE VA 0 X, 11 IC @ MOVW, 0 IC ! ['] RGET CALL-W %ANY 1 NEW-R 0 MV, THEN ;
: H-GET   C1 IC !  1OP GET, PUT1 ;   1 FOR: JGET
: H-GETM  C1 IC !  1OP GET,
  DONE VR PUSH-V VA PUSH-V ;   1 FOR: JGETM      \ the method, and the object stays
: FROM,   ( v x-code -- reg code ) \ to store: what register, and str x or d
  OVER WHERE @ 3 = IF 4000000 OR SWAP REG @ SWAP ELSE SWAP 2 IN-X SWAP THEN ;
: H-SET   C1 IC !  2OPS BEGINS GREYING,  VA SHAPE,  VB F8206800 FROM, >R A 0 R> I3,  ['] RSET 2 0 0 ENDS-AS
  FN-INFO IFLAGS %STRICT AND IF VA PL @ ?DUP IF 1- LOCAL-K %O SWAP ! THEN THEN  1DONE VB PUSH-V ;   1 FOR: JSET
: NOW?    ( -- ) \ has nothing changed since? X11 is the place
  B IC @ ADRP,  0 10 IC@,  2 1D 8 LDW,  0 2 CMPW, NE JUMPS, ;
: H-GLOBAL@ C1 IC !  ROOMY BEGINS NOW?  0 C IC@,  %ANY 1 NEW-R DUP 14 0 F8606800 I3,  HI, 9 IS, EQ JUMPS,
  IC @ @ PEEK-GLOBAL IF VR REG @ HINT! THEN
  1708 0 ENDS-VR  37F VR ! VR PUSH-V ;
  1 FOR: JGLOBAL@
: H-GLOBAL! C1 IC !  1OP BEGINS GREYING, NOW?  0 8 IC@,  34000000 NOW @ LINK,  0 C IC@,  VA F8206800 FROM, >R 14 0 R> I3,
  1F09 1 0 0 ENDS-AS DONE VA PUSH-V ;   1 FOR: JGLOBAL!

\ --- elements ---
: INDEX,  ( v -- r ) \ a double may be one, too: fcvtzs w1,d; scvtf d1,w1; fcmp d,d1
  DUP @ %D = IF 0 IN-D  1 OVER 1E780000 I2,  1 1 W>D,  0 SWAP 1 1E602000 I3, NE JUMPS,  1 ELSE 1 IN-W THEN ;
: ARRAY-ELEMENT, ( index -- ) \ with X10 as receiver: X11 + 8 is its place
  B A C LDW, B B ADDR,  0 B 4 LDW,  DUP 0 CMPW, HS JUMPS,  B B ROT 8B204C00 I3, ; \ add x11,x11,w,uxtw #3
: ELEMENT, ( -- ) VB INDEX, VA ?OBJ ARRAY-ELEMENT, ;
: NUMBER? ( v -- f ) @ %NUM AND 0<> ;
\ Sampled views only choose the code to emit. It still checks the receiver, kind and current length.
: VIEW-RANGE, ( index kind -- index ) \ known typed array at X10; X11 gets its current backing address
  0 A 18 LDW, 29422D49 ,  0 SWAP CMPI,                   \ ldp w9,w11,[x10,#16]
  2 OVER 9 7A400000 I3, HS JUMPS, B B ADDR, ;           \ ccmp wi,w9,#2,eq: C on wrong kind or index >= length
: TYPED,  ( kind -- r )
  VB INDEX, VA ?OBJ 39400149 , 9 1E CMPI, NE JUMPS, SWAP VIEW-RANGE, ;
CREATE VIEW-LOADS
  38E04800 , 38604800 , 38604800 , 78E05800 , 78605800 , B8605800 , B8605800 ,
CREATE VIEW-STORES
  38204800 , 38204800 , 38204800 , 78205800 , 78205800 , B8205800 , B8205800 ,
: U32-RESULT, ( -- ) \ W9 the unsigned word; a value with bit 31 set is a double
  37F 1 NEW-R 9 BOX, 36F80069 ,
  0 9 1E630000 I2, VR REG @ 0 9E660000 I2, ;
: T@,     ( kind -- )
  DUP TYPED, SWAP DUP 7 U< IF
    >R  9 B ROT R@ 4 * VIEW-LOADS + @ I3,
    R> 6 = IF U32-RESULT, ELSE 37F 1 NEW-R 9 BOX, THEN EXIT
  THEN
  7 = IF 0 B ROT BC605800 I3, 0 0 1E22C000 I2, ELSE 0 B ROT FC605800 I3, THEN
  1E602000 , VS JUMPS,  %ANY 1 NEW-R 0 9E660000 I2, ;   \ NaNs use the ordinary read
: T-WRITE? ( kind+1 -- f )
  DUP 3 = IF DROP VC INT? VC WHERE @ 1 = OR ELSE DROP VC NUMBER? THEN ;
: T!,     ( kind -- ) \ Numeric storage does not need the collector's pointer barrier.
  DUP TYPED, SWAP DUP 7 U< IF
    >R R@ 2 = IF VC 2 IN-W DUP FF CMPI, HI JUMPS, ELSE VC 2 AS-BITS THEN
    B ROT R> 4 * VIEW-STORES + @ I3, EXIT
  THEN
  7 = IF VC 0 IN-D 0 SWAP 1E624000 I2,  0 B ROT BC205800 I3, ELSE VC 0 IN-D B ROT FC205800 I3, THEN ;
NAME: $U32-VIEW Uint32Array
VARIABLE U32-SITES
VARIABLE OTHER-ARRAY   VARIABLE INDEX-DONE
: U32-CANDIDATE? ( -- f )
  FN @ C + @ BEGIN DUP WHILE DUP .A $U32-VIEW @ = IF DROP -1 EXIT THEN 1C + @ REPEAT ;
: U32-OR-ARRAY, ( -- index ) \ inline the common view kind, leaving other receivers to the ordinary paths
  VB INDEX, VA ?OBJ  39400149 , 9 1E CMPI,
  0 OTHER-ARRAY ! NE BC% OR OTHER-ARRAY LINK,
  6 VIEW-RANGE, ;
: ARRAY-AT, ( -- ) VR REG @ DUP B 8 LDX, HI, 9 IS, EQ JUMPS, ;
: ELSE-ARRAY, ( -- ) 0 INDEX-DONE ! B% INDEX-DONE LINK, OTHER-ARRAY @ LAND ;
: U32-AT, ( -- )
  U32-OR-ARRAY, DUP 9 B ROT B8605800 I3,                    \ ldr w9,[x11,wi,uxtw #2]
  U32-RESULT, ELSE-ARRAY, ARRAY-ELEMENT, ARRAY-AT, INDEX-DONE @ LAND ;
: T@-WRAP, ( kind mask enc slow -- )
  IC !  W-ENC !  DUP VC CON !
  IC @ 502 = SWAP 7FFFFFFF U< AND IF 1 ELSE %INTS THEN 2 NEW-R >R
  DUP TYPED, SWAP >R  9 B ROT R> 4 * VIEW-LOADS + @ I3,
  W-ENC @ ?DUP IF R@ 9 ROT 12000000 OR I2, ELSE R@ 1F 9 2A000000 I3, THEN
  ['] RAT 2 E R> ENDS-AS  10 IP +! ;
: H-AT    2OPS  VB NUMBER? VA @ %O AND AND 0= IF ['] RAT 37F BY-CALL EXIT THEN
  BEGINS VA TYPED ?DUP IF
    1- DUP 6 U< IF WRAP-NEXT? IF T@-WRAP, PUT2 EXIT THEN THEN
    T@,
  ELSE U32-SITES @ IF U32-AT, ELSE ELEMENT, 37F 1 NEW-R DROP ARRAY-AT, THEN THEN
  VA TYPED 0= IF VA SAMPLE-OBJ ?DUP IF DUP ARRAY? IF ELEMS ?DUP IF DUP 4 + @ IF 8 + V@ VR REG @ HINT! ELSE DROP THEN THEN ELSE DROP THEN THEN THEN
  ['] RAT 2 ENDS-VR PUT2 ;   0 FOR: JAT
: H-ARG-AT ( -- )
  ROOMY C1 DUP 2 RSHIFT DUP 800 U< 0= IF DROP PUSH-F ANY-WORD EXIT THEN
  BEGINS 8 * 4 + 9 1C ROT LDW, 8 IS, NE JUMPS,
  DUP 3 AND 2 + 8 * >R %ANY 1 NEW-R 1C R> LDX,
  IC ! 2708 0 ENDS-VR VR PUSH-V ;   1 FOR: JARG-AT
: ARRAY-AT!, ( -- )
  2 B 0 LDW, 2 0 CMPI, LT JUMPS,                           \ frozen
  9 B 8 LDX, 9 HI, 9 IS, EQ JUMPS,                         \ a hole: there may be a setter
  VC WHERE @ 3 = IF VC REG @ B 8 STD, ELSE VC 2 IN-X B 8 STX, THEN ;
: U32-AT!, ( -- )
  U32-OR-ARRAY, DUP VC 2 AS-BITS B ROT B8205800 I3,         \ an unboxed numeric store has no heap pointers
  ELSE-ARRAY, 9 1D 10 LDW, 35000009 NOW @ LINK,             \ the barrier check must keep the receiver in X10
  ARRAY-ELEMENT, ARRAY-AT!, INDEX-DONE @ LAND ;
: H-AT!   ROOMY VC POP-V VB POP-V VA POP-V  VC LOADED VB LOADED VA LOADED  BEGINS
  VB NUMBER? VA @ %O AND AND IF
    VA TYPED ?DUP IF DUP T-WRITE? IF 1- T!, ELSE DROP B% NOW @ LINK, THEN ELSE
      U32-SITES @ VC NUMBER? AND IF U32-AT!, ELSE GREYING, ELEMENT, ARRAY-AT!, THEN
    THEN ELSE B% NOW @ LINK, THEN  ['] RAT! 3 0 0 ENDS-AS  2DONE VC PUSH-V ;   0 FOR: JAT!

\ --- calls ---
\ Direct frame setup for native Forth bodies. See tools/js-native-call.s.
CODE NATIVE-CALL-ARM B9400FA8 8B284288 EB08031F 540004E3 B94007A8 8B284288 EB08035F 54000468 CB364F46 B85F00C7
  D10040C6 8B274287 B94014E7 8B274287 B94010E7 8B274287 B94000E8 7100151F 54000301 2942ABA9 B8694A8B B86A4A8C
  4B140388 29BE231E 2901330B B8294A96 B82A4A88 AA0603FC B84046F6 910010E7 D63F00E0 28C106E0 29005B80 9100239A
  2A0103F6 2942ABA9 2941330B B8294A8B B82A4A8C 28C2231E 8B28429C D65F03C0 B9401FB1 8B314291 D61F0220 ;
' NATIVE-CALL-ARM NATIVE-ENTRY !
: H-CALL  C1 F-REAL
  DUP 2 + SV# @ OVER U< 0= IF SV# @ SWAP - SV DUP WHERE @ IF 0 X, ['] RCALL ELSE DROP ['] JCALL THEN ELSE DROP ['] JCALL THEN
  >R FLUSH  DUP PUSH-F,  SV# @ OVER 2 + - 0 MAX SV# !  DROP R> BL, LOSE  %ANY 0 0 VR IS VR PUSH-V ;   1 FOR: JCALL
: H-ARGS-READ
  C1 F-REAL FLUSH  BEGINS  16 OVER CMPI, LO JUMPS,
  \ All indexed arguments were passed. Leave the count and skip allocating the object.
  A ARGS-V ADRP,  9 0 %UNDEF MOVX,
  ARGS-V FFF AND DUP 7 AND IF A A ROT ADDI, 0 THEN  9 A ROT STX,
  IC ! ['] JARGS-READ 0 7 0 ENDS-AS  LOSE 0 SV# ! ;   1 FOR: JARGS-READ
\ Checked tail calls for fn.apply(receiver, virtualRest / pair). ARM-PAIR-CALL lives in js64.fth.
CREATE ARM-REST-PATHS ORIGINAL-APPLY , ' JREST-APPLY 4 + ,
CODE ARM-REST-CALL 8B364F80 29400801 3100285F 54000501 B9400162 B8624A82 297D0F40 3100087F 7A420000 54000441 A97F0B40 D360FC09
  3100093F 540003C1 8B20428C 39400189 7100493F 54000341 12000C23 D1002349 8B030D29 B94007AA 8B0A028A EB0A013F 54000268
  A93E8B40 D100235A 2A0303F6 34000163 53047C21 8B214F81 B25D73E9 F8408420 D360FC0A 3100255F 9A800120 F8008740 71000463
  54FFFF41 B9401191 8B314291 91001231 D61F0220 B9400571 8B314291 D61F0220 ;
: H-REST-APPLY
  F-REAL FLUSH
  ['] JREST-APPLY @ 5 = IF B ARM-REST-PATHS VM-ADDR, ['] ARM-REST-CALL BL,
  ELSE ['] JREST-APPLY CALL-FORTH, THEN
  LOSE 0 SV# ! ;   0 FOR: JREST-APPLY
CREATE ARM-PAIR-PATHS ORIGINAL-APPLY , ' JPAIR-APPLY 4 + ,
: H-PAIR-APPLY
  F-REAL FLUSH
  ['] JPAIR-APPLY @ 5 = IF B ARM-PAIR-PATHS VM-ADDR, ['] ARM-PAIR-CALL BL,
  ELSE ['] JPAIR-APPLY CALL-FORTH, THEN
  LOSE 0 SV# ! ;   0 FOR: JPAIR-APPLY
: REST-PAD, ( from -- from )
  \ The real count is already in REST-V. Supply undefined up to the
  \ declared frame size so H-ENTER can also handle shorter lists.
  DUP REST-ROOM + A SWAP MOVW,  6B16014A ,
  0 OVER-IT ! EQ BC% OR OVER-IT LINK,
  9 0 %UNDEF MOVX,
  3600004A , F8008749 ,
  7100094A , LO BC% OR OVER-IT LINK,
  HERE >R A8812749 , 7100094A , R> HS BC% OR TO,
  OVER-IT @ LAND  DUP REST-ROOM + 16 SWAP MOVW, ;
: H-REST-SMALL
  FC# @ 1- 4 * FC + @ 1000 REST-ROOM - U< 0= IF ANY-WORD EXIT THEN
  C1 F-REAL FLUSH  BEGINS 16 OVER REST-ROOM + CMPI, HI JUMPS,
  DUP IF DUP A LSHIFT 710002C9 OR , 1A9F2129 , 9 ELSE 16 THEN >R    \ max(argc - from, 0)
  DUP 2 + REST-BITS LSHIFT A SWAP MOVW,  9 A R> 2A000000 I3,      \ encode the first slot and count
  A %VIRTUAL-REST MOVW,  B REST-V VM-ADDR,  29002969 ,              \ stp w9,w10,[x11]
  REST-PAD, IC ! ['] JREST-SMALL 0 7 0 ENDS-AS  LOSE 0 SV# ! ;   1 FOR: JREST-SMALL
: H-RESTV ROOMY  9 REST-V VM-ADDR, %ANY 1 NEW-R 9 0 LDX, VR PUSH-V ;   0 FOR: JRESTV
: H-ENTER \ how many on Forth's stack: the frame, if it is as many as declared. Else JENTER does it
  C1 DUP @ DUP FF0 8 / U< 0= IF DROP PUSH-F ANY-WORD -1 ENTERED? ! EXIT THEN                                      ( info params )
  BEGINS  16 OVER CMPI, NE JUMPS,  B84046F6 ,             \ ldr w22,[x23],#4
  CB140389 , 9 9 BOX,                                     \ sub x9,x28,x20: the caller's frame, an integer
  DUP 8 * 10 + A LSHIFT D100035C OR ,  F8008749 ,         \ sub x28,x26,#n; str x9,[x26],#8
  3 + N-LOCALS @ SWAP - DUP IF A 0 %UNDEF MOVX, THEN
  DUP 11 U< IF DUP 1 RSHIFT FOR A8812B4A , NEXT 1 AND IF F800874A , THEN    \ stp x10,x10,[x26],#16; str x10,[x26],#8
  ELSE 9 SWAP MOVW, F800874A , 71000529 , HERE 8 - NE BC% OR TO, THEN       \ subs w9,w9,#1
  DEPTH# @ 4 + 8 * DUP 1000 U< IF 9 1A ROT ADDI, ELSE 9 SWAP MOVW, 8B090349 , THEN   \ how far the JS stack may grow
  29402FAA , B B ADDR,  9 B CMPX,                         \ ldp w10,w11,[x29]: watchdog and JS stack limit
  NOW @ >R BEGINS  HI JUMPS,  B 1D C LDW, B B ADDR,  18 B CMPX, LO JUMPS,  1B20 0 0 0 ENDS-AS
  BEGINS  7100054A , A 1D 0 STW, LE JUMPS,  2320 0 0 0 ENDS-AS              \ subs w10,w10,#1
  R> NOW ! IC ! ['] JENTER 0 7 0 ENDS-AS  0 LIMITS? !  -1 ENTERED? ! ;   1 FOR: JENTER
: H-SAFE  ROOMY BEGINS  0 1D 0 LDW, 71000400 , 0 1D 0 STW, LE JUMPS,  2320 0 0 0 ENDS-AS ;
: NOTHING ( -- ) 0 SV# ! 0 FC# ! -1 CC! USES 100 JS-ZERO LOSE ;
: H-RET   1OP  VA 0 IN-X 1C 0 STX,  1 1C C1 4 * LDW,  9100239A , 1C 1 ADDR,  0 ENTERED? !  NOTHING ;   1 FOR: JRET     \ add x26,x28,#8
: H-EXIT  F-REAL FLUSH B840471E , D65F03C0 ,  NOTHING 1 DEAD ! ;   0 FOR: EXIT                           \ ldr w30,[x24],#4; ret

\ --- jumps and their targets ---
: KINDS   ( label -- a|0 ) 4 + @ -4 AND ;
: OPERAND ( -- n ) IP @ CELLS0 + @ 4 IP +! ;
: MERGE   ( label -- ) \ our kinds of locals to those of all others who come there. If the code there is made already, once more
  DUP KINDS ?DUP 0= IF
    KINDS> @ N-LOCALS @ 4 * + KINDS1 U> IF ANYS ELSE KINDS> @ DUP N-LOCALS @ 4 * + KINDS> !  LOCALS OVER N-LOCALS @ 4 * BYTES THEN
    OVER 4 + @ OR OVER 4 + !  4 + @ 1 AND IF 1 CHANGED ! THEN EXIT THEN                                  ( label kinds )
  N-LOCALS @ FOR  R@ 1- LOCAL-K @ OVER R@ 1- 4 * + 2DUP @ OR OVER @ OVER = IF DROP 2DROP ELSE            ( label kinds k a new )
    SWAP ! DROP  OVER 4 + @ 1 AND IF 1 CHANGED ! THEN THEN NEXT 2DROP ;
: READY   ( -- ) F-REAL FLUSH LIMITS, ;                    \ for a jump. This changes no flags
: GOES    ( off code -- )
  SWAP LABEL DUP MERGE  DUP 4 + @ 1 AND IF @ SWAP TO, ELSE LINK, THEN ;
VARIABLE SKIP-LBL
: CSEL-VAL ( n r -- r' ) OVER IF TUCK SWAP MOVW, ELSE 2DROP 1F THEN ;
: TERNARY? ( false-off -- f )
  CC @ 0< IF DROP 0 EXIT THEN
  DUP IP @ 14 + <> IF DROP 0 EXIT THEN
  IP @ 20 + END @ U< 0= IF DROP 0 EXIT THEN
  IP @ LABEL 4 + @ 2 AND IF DROP 0 EXIT THEN
  DUP LABEL @ IF DROP 0 EXIT THEN
  IP @ 20 + LABEL @ IF DROP 0 EXIT THEN
  DROP IP @ CELLS0 +
  DUP @ ['] LIT = OVER 8 + @ ['] JINT = AND OVER C + @ ['] BRANCH = AND
  OVER 10 + @ IP @ 20 + = AND OVER 14 + @ ['] LIT = AND OVER 1C + @ ['] JINT = AND 0= IF DROP 0 EXIT THEN
  DUP 4 + @ SWAP 18 + @
  XPOOL FREE# 1 < IF FLUSH THEN
  OVER -1 KIND-OF OVER -1 KIND-OF OR 2 NEW-R >R
  2DUP 1 = SWAP 0= AND IF 2DROP R> CC @ C LSHIFT 1A9F07E0 OR OR , ELSE
    2DUP 0= SWAP 1 = AND IF 2DROP R> CC @ 1 XOR C LSHIFT 1A9F07E0 OR OR , ELSE
      SWAP 9 CSEL-VAL SWAP A CSEL-VAL  R> -ROT CC @ C LSHIFT 1A800000 OR I3,
  THEN THEN
  20 IP +!  IP @ LABEL SKIP-LBL !  -1 CC!  VR PUSH-V  -1 ;
: H-BRANCH OPERAND CC-FLAG READY B% GOES  NOTHING 1 DEAD ! ;   0 FOR: BRANCH
: H-0BRANCH OPERAND  FC# @ IF C1 IF DROP ELSE READY B% GOES NOTHING 1 DEAD ! THEN EXIT THEN
  DUP TERNARY? IF DROP EXIT THEN
  FLAG-CC READY  CC @ 1 XOR BC% OR GOES
  FIX-L @ ?DUP IF 1- LOCAL-K DUP @ FIX-K @ -1 XOR AND SWAP ! THEN  -1 CC! ;   0 FOR: 0BRANCH
: H-LIT   OPERAND PUSH-F ;   0 FOR: LIT
: PLACE   ( label -- ) \ here
  DUP SKIP-LBL @ = IF DROP 0 SKIP-LBL ! EXIT THEN
  DUP 4 + @ 2 AND 0= IF DROP EXIT THEN
  DEAD @ IF DUP KINDS 0= IF DROP EXIT THEN ELSE CC-FLAG READY DUP MERGE THEN
  NOTHING 1 LIMITS? !  -1 ENTERED? !  DUP @ LAND  HERE OVER !  1 OVER 4 + DUP @ ROT OR SWAP !
  KINDS LOCALS N-LOCALS @ 4 * BYTES  0 DEAD ! ;

\ --- a function ---
: EATS-CC? ( xt -- f ) DUP ['] 0= = OVER ['] 0BRANCH = OR SWAP ['] JBOOL = OR ;
: OPERAND? ( xt -- f ) DUP ['] LIT = OVER ['] BRANCH = OR SWAP ['] 0BRANCH = OR ;
: SCAN    ( -- ) \ where are labels?
  LABELS0 END @ 2* 8 + JS-ZERO  0 ENV0# !  0 HAS-ENTER? !  0 IP ! BEGIN IP @ END @ U< WHILE
    OPERAND
    DUP ['] JENTER = IF 1 HAS-ENTER? ! THEN
    DUP ['] JFREE@ = OVER ['] JFREE! = OR IF
      IP @ C U< 0= IF IP @ C - CELLS0 + DUP @ ['] LIT = SWAP 4 + @ 0= AND IF 1 ENV0# +! THEN THEN
    THEN
    DUP OPERAND? IF OPERAND SWAP ['] LIT = IF DROP ELSE W0 @ - DUP IP @ 4 - CELLS0 + !  2 SWAP LABEL 4 + ! THEN ELSE DROP THEN REPEAT
  ENV0# @ 1 > ENV0-PIN? !  ENV0-PIN? @ IF 0 ELSE D THEN XPOOL 6 + C! ;

\ --- small speculative translations ---
\ Consume at most 136 cells. Keep the emitted code inside the room
\ reserved for one CELL. No pending register state or cold records.
VARIABLE PAT-START   VARIABLE SKIP-FAST
: MUST-MATCH ( flag -- ) 0= IF -479 THROW THEN ;
: PAT-NEXT ( -- word ) IP @ END @ U< IP @ PAT-START @ - 220 U< AND MUST-MATCH OPERAND ;
: EXPECT-XT ( word -- ) PAT-NEXT = MUST-MATCH ;
: EXPECT-LIT  ( -- n ) ['] LIT EXPECT-XT PAT-NEXT ;
: EXPECT-SLOT ( xt -- i ) EXPECT-LIT DUP N-LOCALS @ U< MUST-MATCH SWAP EXPECT-XT ;
: ON-MISS, ( cc -- ) BC% OR SKIP-FAST LINK, ;
: TRY-FAST ( xt -- ) \ A failed match rewinds the speculative code. Runtime misses reach the ordinary code.
  0 SKIP-FAST ! IP @ >R HERE >R CATCH R> SWAP
  ?DUP IF SWAP DP ! DUP -479 <> IF THROW THEN ELSE SKIP-FAST @ LAND THEN DROP R> IP ! ;

\ --- guarded Uint32Array maps ---
\ Recognise i < n, t = src[i], dst[base+i] = bitwise expression in t,
\ i++. No calls, conversions of objects or other effects between checks.
\ The original loop still follows in full. A failed guard reaches it with the
\ frame unchanged, just after the ordinary JSAFE.
\ Input i, end and base in W1-W3. X4/X5 point at the two views. W6
\ counts down, W7 keeps the input and W16 holds an optional boolean.
VARIABLE ROW-END    VARIABLE ROW-OWN
VARIABLE ROW-I      VARIABLE ROW-T     VARIABLE ROW-SP     VARIABLE ROW-MIN
: ROW-INDEX ( -- ) ['] LOCAL@ EXPECT-SLOT ROW-I @ = MUST-MATCH ;
: ROW-INPUT ( i -- ) DUP ROW-I @ <> SWAP ROW-T @ <> AND MUST-MATCH ;
: ROW-LOAD, ( r -- local|-1 )
  EXPECT-LIT PAT-NEXT DUP ['] LOCAL@ = IF DROP DUP N-LOCALS @ U< MUST-MATCH TUCK 1C SWAP 8 * LDX, EXIT THEN
  ['] LIT = MUST-MATCH DUP 8000 U< OVER 7 AND 0= AND MUST-MATCH
  PAT-NEXT DUP 5 U< MUST-MATCH ['] JFREE@ EXPECT-XT IN-OUTER 9 SWAP LDX, -1 ;
: ROW-NAT, ( r -- ) DUP E CMPX, LO ON-MISS, 0 CMPI, LT ON-MISS, ;
: ROW-OBJ, ( r -- ) DUP HI, 2 IS, NE ON-MISS, DUP ADDR, ;
: ROW-VIEW, ( r end -- ) \ actual Uint32Array and the whole range fits
  >R DUP ROW-OBJ, 9 OVER 39400000 I2, 9 1E CMPI, NE ON-MISS,
  9 OVER 18 LDW, 9 6 CMPI, NE ON-MISS, 9 OVER 10 LDW, R> 9 CMPW, HI ON-MISS,
  DUP DUP 14 LDW, DUP ADDR, ;
: ROW-OPTION, ( -- ) \ Only an IC hit for plain data or a cached miss. See GET-SLOT,.
  A ROW-LOAD, ROW-INPUT A ROW-OBJ, EXPECT-LIT ['] JGET EXPECT-XT B SWAP VM-ADDR,
  9 A 4 LDW, 0 B 4 LDW, 9 0 CMPW, NE ON-MISS, 0 B 8 LDW,
  7140401F , 0 ROW-OWN ! LO BC% OR ROW-OWN LINK,
  0 0 CMPI, GE ON-MISS, 0 B 10 LDW, 11 1D 8 LDW, 0 11 CMPW, NE ON-MISS,
  0 B C LDW, AA1403EA , ROW-OWN @ LAND 10 A 0 F8606800 I3,
  10 HI, 6 IS, 0 ROW-OWN ! EQ BC% OR ROW-OWN LINK, 8 IS, NE ON-MISS, 10 0 MOVW, ROW-OWN @ LAND
  ['] JTRUTH EXPECT-XT ['] 0BRANCH EXPECT-XT ;
: ROW-OP ( xt -- op )
  DUP ['] J& = IF DROP 0A000000 EXIT THEN  DUP ['] J| = IF DROP 2A000000 EXIT THEN
  DUP ['] J^ = IF DROP 4A000000 EXIT THEN  DUP ['] J<< = IF DROP 1AC02000 EXIT THEN
  DUP ['] J>> = IF DROP 1AC02800 EXIT THEN  ['] J>>> = MUST-MATCH 1AC02400 ;
: ROW-STEP, ( xt -- ) \ expression stack in W8-W13. Keep the unmodified input in W7.
  DUP ['] LIT = IF DROP ROW-SP @ DUP E U< MUST-MATCH PAT-NEXT PAT-NEXT
    DUP ['] LOCAL@ = IF DROP ROW-T @ = MUST-MATCH 7 MV, ELSE ['] JINT = MUST-MATCH MOVW, THEN
    1 ROW-SP +! EXIT THEN
  ROW-OP >R ROW-SP @ ROW-MIN @ - 2 < 0= MUST-MATCH
  -1 ROW-SP +! ROW-SP @ 1- DUP DUP 1+ R> I3, ;
: ROW-PREFIX, ( -- ) \ optional selection of two pure bitwise expressions
  PAT-NEXT >R BEGIN PAT-NEXT DUP ['] BRANCH <> WHILE ROW-STEP, REPEAT DROP
  ROW-SP @ 9 = MUST-MATCH PAT-NEXT R> IP @ = MUST-MATCH
  9 ROW-MIN ! BEGIN IP @ OVER U< WHILE PAT-NEXT ROW-STEP, REPEAT
  IP @ = MUST-MATCH ROW-SP @ A = MUST-MATCH 8 ROW-MIN ! 9 ROW-SP !
  7100021F , 1A891108 , ;                              \ cmp w16,#0, csel w8,w8,w9,ne
: ROW-RANGES, ( -- )
  ['] LOCAL@ EXPECT-SLOT DUP ROW-I ! 1 1C ROT 8 * LDX, 2 ROW-LOAD,
  ['] J< EXPECT-XT ['] 0BRANCH EXPECT-XT PAT-NEXT ROW-END !
  4 ROW-LOAD, ROW-INDEX ['] JAT EXPECT-XT ['] LOCAL! EXPECT-SLOT DUP ROW-I @ <> MUST-MATCH ROW-T !
  ROW-INPUT ROW-INPUT 5 ROW-LOAD, ROW-INPUT
  1 ROW-NAT, 2 ROW-NAT, 1 2 CMPW, GE ON-MISS,
  3 ROW-LOAD, DUP ROW-I @ = IF DROP 3 0 MOVW, ELSE \ base+i
    ROW-INPUT 3 ROW-NAT, ROW-INDEX ['] J+ EXPECT-XT THEN
  4 2 ROW-VIEW, 0B030040 , 5 0 ROW-VIEW,                \ end+base fits in an unsigned word
  8B214884 , 0B030020 , 8B2048A5 , ;                   \ source+i*4, destination+(i+base)*4
: ROW-COUNT, ( -- ) \ Process no more than the remaining JSAFE budget. This iteration was charged.
  4B010046 , 0 1D 0 LDW, 6 0 CMPW, 1A8090C6 ,          \ w6 = min(end-i, budget)
  6 4 CMPI, LO ON-MISS,
  4B060000 , 11000400 , 0 1D 0 STW, 0B060021 , ;       \ budget -= count-1, i += count
: ROW-TAIL ( -- )
  ['] JDROP EXPECT-XT ROW-INDEX ['] J++ EXPECT-XT ['] LOCAL! EXPECT-SLOT ROW-I @ = MUST-MATCH
  ['] BRANCH EXPECT-XT PAT-NEXT PAT-START @ = MUST-MATCH IP @ ROW-END @ = MUST-MATCH ;
: ROW-EMIT ( -- )
  ROW-RANGES,
  IP @ 18 + END @ U< MUST-MATCH IP @ CELLS0 + 14 + @ ['] JGET = DUP IF ROW-OPTION, THEN
  ROW-COUNT, HERE SWAP B8404487 ,                       \ ldr w7,[x4],#4
  8 ROW-SP ! 8 ROW-MIN ! IF ROW-PREFIX, THEN
  BEGIN PAT-NEXT DUP ['] JAT! <> WHILE ROW-STEP, REPEAT DROP
  ROW-SP @ 9 = MUST-MATCH ROW-TAIL
  B80044A8 , 710004C6 , NE BC% OR TO,                   \ str w8,[x5],#4, subs w6,w6,#1; b.ne
  1 1 BOX, 1 1C ROW-I @ 8 * STX,
  8 7 BOX, 36F80067 , 1E6300E0 , 9E660008 ,             \ U32-RESULT, for the last input
  8 1C ROW-T @ 8 * STX,  ENV0-PIN? @ IF ENV0, THEN  PAT-START @ LABEL @ B% TO, ;
VARIABLE PAL-U8   VARIABLE PAL-BAIL   VARIABLE PAL-DONE
: SKIP-HOLE ( -- )
  IP @ C + END @ U< IF IP @ CELLS0 + DUP @ ['] LIT = SWAP 8 + @ ['] JHOLE? = AND IF 0C IP +! THEN THEN ;
: PAL-LOAD, ( r -- local|-1 )
  EXPECT-LIT PAT-NEXT
  DUP ['] LOCAL@ = IF DROP DUP N-LOCALS @ U< MUST-MATCH TUCK 1C SWAP 8 * LDX, SKIP-HOLE EXIT THEN
  DUP ['] JGLOBAL@ = IF
    DROP B SWAP VM-ADDR, 0 B 10 LDW, 9 1D 8 LDW, 0 9 CMPW, NE ON-MISS,
    0 B C LDW, 14 0 F8606800 I3, -1 EXIT THEN
  ['] LIT = MUST-MATCH DUP 8000 U< OVER 7 AND 0= AND MUST-MATCH
  PAT-NEXT DUP 5 U< MUST-MATCH ['] JFREE@ EXPECT-XT IN-OUTER 9 SWAP LDX, SKIP-HOLE -1 ;
: PAL-END, ( -- )
  IP @ 8 + END @ U< MUST-MATCH
  IP @ CELLS0 + 8 + @ ['] JINT = IF
    EXPECT-LIT PAT-NEXT DROP DUP 0< 0= MUST-MATCH 2 SWAP MOVW, EXIT THEN
  2 PAL-LOAD, DROP
  IP @ C + END @ U< IF
    IP @ CELLS0 + DUP @ ['] LIT = OVER 8 + @ ['] JGET = AND IF
      4 + @ @ $LENGTH @ = TYPED-LEN-OK? AND MUST-MATCH
      0C IP +!
      2 ROW-OBJ,  9 2 4 LDW,
      0 2 39400000 I2,  0 1E CMPI, NE ON-MISS,
      7 TYPED-LEN-VER VM-ADDR,  0 7 0 LDW,  7 TYPED-LEN-VER @ MOVW,  0 7 CMPW, NE ON-MISS,
      0 2 18 LDW,  0 9 CMPI, HS ON-MISS,
      7 TYPED-SHAPES @ ELEMS 8 + MOVW,  7 7 ADDR,
      0 7 0 F8605800 I3,  9 0 CMPW, NE ON-MISS,
      2 2 10 LDW, EXIT
    THEN DROP THEN
  2 ROW-NAT, ;
: PAL-EMIT ( -- ) \ Guarded palette copy: for (i < end) dst[base+i] = pal[src[i]]
  ['] LOCAL@ EXPECT-SLOT DUP ROW-I ! 1 1C ROT 8 * LDX, SKIP-HOLE
  PAL-END, ['] J< EXPECT-XT ['] 0BRANCH EXPECT-XT PAT-NEXT ROW-END !
  5 PAL-LOAD, ROW-I @ <> MUST-MATCH
  3 PAL-LOAD, DUP ROW-I @ = IF DROP 3 0 MOVW, ELSE
    ROW-I @ <> MUST-MATCH 3 ROW-NAT, ROW-INDEX ['] J+ EXPECT-XT THEN
  8 PAL-LOAD, ROW-I @ <> MUST-MATCH
  4 PAL-LOAD, ROW-I @ <> MUST-MATCH
  ROW-INDEX ['] JAT EXPECT-XT ['] JAT EXPECT-XT ['] JAT! EXPECT-XT ROW-TAIL
  1 ROW-NAT, 1 2 CMPW, GE ON-MISS,
  2B030040 , VS ON-MISS,
  5 0 ROW-VIEW,
  8 ROW-OBJ, 9 8 39400000 I2, 9 1E CMPI, NE ON-MISS,
  9 8 18 LDW, 9 6 CMPI, NE ON-MISS, 29422D0A , B B ADDR,
  4 ROW-OBJ, 9 4 39400000 I2, 9 1E CMPI, NE ON-MISS,
  0 4 18 LDW, 9 4 10 LDW, 2 9 CMPW, HI ON-MISS,
  4B010046 , D 1D 0 LDW, 6 D CMPW, 1A8681A6 , 6 4 CMPI, LO ON-MISS, C 6 MV,
  4 4 14 LDW, 4 4 ADDR, 0B030027 , 8B2748A5 ,
  0 PAL-BAIL !  0 PAL-DONE !
  0 4 CMPI, 0 PAL-U8 ! NE BC% OR PAL-U8 LINK,
  8B214484 ,
  HERE 78402487 , 7 A CMPW, HS BC% OR PAL-BAIL LINK, B8675968 , B80044A8 , 710004C6 , NE BC% OR TO,
  B% PAL-DONE LINK,
  PAL-U8 @ LAND
  0 1 CMPI, NE ON-MISS, 8B214084 ,
  HERE 38401487 , 7 A CMPW, HS BC% OR PAL-BAIL LINK, B8675968 , B80044A8 , 710004C6 , NE BC% OR TO,
  PAL-DONE @ LAND
  4B0C01AD , 110005AD , D 1D 0 STW, 0B0C0021 , 1 1 BOX, 1 1C ROW-I @ 8 * STX,
  ENV0-PIN? @ IF ENV0, THEN  PAT-START @ LABEL @ B% TO,
  PAL-BAIL @ LAND
  4B060187 , 4B0701AD , D 1D 0 STW, 0B070021 , 1 1 BOX, 1 1C ROW-I @ 8 * STX, ;
: H-ROW   ( -- )
  H-SAFE FC# @ SV# @ OR IF EXIT THEN
  IP @ 4 - DUP PAT-START ! LABEL 4 + @ 3 AND 3 <> IF EXIT THEN
  IP @ 20 + END @ U< 0= IF EXIT THEN IP @ CELLS0 + 8 + @ ['] LOCAL@ <> IF EXIT THEN
  HERE DUP ['] ROW-EMIT TRY-FAST HERE = IF ['] PAL-EMIT TRY-FAST THEN
  HERE <> ENV0-PIN? @ AND IF ENV0, THEN ;   0 FOR: JSAFE

\ --- proper tail call for a strict function returning f.apply(receiver, rest) ---
\ A plain captured target, an inherited data slot and the original apply
\ are required. Leave argc and all arguments in their incoming slots.
\ The ordinary wrapper handles misses, user getters and pending safe points.
: FORWARD-THIS ( -- tag|0 ) \ replace the receiver with null or undefined, or keep this
  PAT-NEXT DUP ['] JUNDEF = IF DROP %UNDEF EXIT THEN
  ['] LIT = MUST-MATCH PAT-NEXT PAT-NEXT DUP ['] LOCAL@ = IF DROP 1 = MUST-MATCH 0 EXIT THEN
  ['] JCONST = MUST-MATCH V@ %NULL = SWAP 0= AND MUST-MATCH %NULL ;
: FORWARD, ( -- )
  EXPECT-LIT 0= MUST-MATCH ['] JREST-SMALL EXPECT-XT EXPECT-LIT FN-INFO = MUST-MATCH ['] JENTER EXPECT-XT
  ['] JRESTV EXPECT-XT ['] LOCAL! EXPECT-SLOT FN-PARAMS 3 + = MUST-MATCH
  EXPECT-LIT DUP 8000 U< OVER 7 AND 0= AND MUST-MATCH EXPECT-LIT DUP 5 U< MUST-MATCH ['] JFREE@ EXPECT-XT
  CB364F4D , B85F01A9 ,                                   \ x13 addresses arg 0, w9 is the forwarding closure
  9 9 ADDR, 9 9 18 LDW, 9 9 ADDR, FOR 9 9 4 LDW, 9 9 ADDR, NEXT
  0 9 ROT LDX, 0 HI, 2 IS, NE ON-MISS, 1 0 ADDR, 9 1 39400000 I2, 9 12 CMPI, NE ON-MISS,
  \ A lexical reference can have a TDZ check. The function guard also rejects a hole.
  EXPECT-LIT PAT-NEXT DUP ['] JHOLE? = IF 2DROP EXPECT-LIT PAT-NEXT THEN
  ['] JGETM = MUST-MATCH B SWAP VM-ADDR,
  FORWARD-THIS EXPECT-LIT FN-PARAMS 3 + = MUST-MATCH ['] JREST-APPLY EXPECT-XT
  EXPECT-LIT FN-PARAMS 2 + 2* = MUST-MATCH ['] JRET EXPECT-XT ['] EXIT EXPECT-XT
  9 1 4 LDW, 2 B 4 LDW, 9 2 CMPW, NE ON-MISS, 2 B 8 LDW, 2 0 CMPI, GE ON-MISS,
  2 B 10 LDW, 3 1D 8 LDW, 2 3 CMPW, NE ON-MISS, 2 B C LDW, 2 14 2 F8606800 I3,
  2 HI, 2 IS, NE ON-MISS, 3 ORIGINAL-APPLY VM-ADDR, 3 3 0 LDW, 2 3 CMPW, NE ON-MISS,
  10 1D 0 LDW, 10 1 CMPI, LE ON-MISS, 51000610 , 10 1D 0 STW,
  ?DUP IF 2 0 ROT MOVX, F81F81A2 , THEN
  F81F01A0 , B840471E , ['] JCALL 4 + B% TO, ;             \ replace callee and return to our caller
: TRY-FORWARD ( -- )
  END @ 70 U< IF EXIT THEN CELLS0 8 + @ ['] JREST-SMALL <> IF EXIT THEN
  FN-INFO IFLAGS %STRICT AND 0= IF EXIT THEN
  0 PAT-START ! MORE-ROOM? ['] FORWARD, TRY-FAST ;

\ --- frameless integer expressions in a strict return ---
\ Preserve the argument stack until every guard succeeds. A miss replays
\ the whole expression through the ordinary code, so only read data slots.
VARIABLE RET-SP  VARIABLE RET-WRAP
: RET-GET, ( r -- )
  A D 8 LDX, A ROW-OBJ, EXPECT-LIT ['] JGET EXPECT-XT B SWAP VM-ADDR,
  9 A 4 LDW, C B 4 LDW, 9 C CMPW, NE ON-MISS, C B 8 LDW,
  7140419F , HS ON-MISS, A C F8606800 I3, ;     \ own data offset below 65536
: BIT-OP? ( xt -- flag )
  DUP ['] J& = OVER ['] J| = OR OVER ['] J^ = OR
  OVER ['] J<< = OR OVER ['] J>> = OR SWAP ['] J>>> = OR ;
: RET-NUM, ( r -- )
  DUP 8 CMPX, IP @ END @ U< IF IP @ CELLS0 + @ BIT-OP? IF
    \ The next instruction consumes this number as bits. Accept a double
    \ in the same range as AS-BITS. Other additions need an exact i32.
    HERE >R HS BC% OR , B25C6FE9 , DUP 9 CMPX, HS ON-MISS,
    DUP 0 SWAP >D, 0 D>I, VS ON-MISS, R> LAND EXIT
  THEN THEN DROP LO ON-MISS, ;
: RET-LOCAL, ( r i -- )
  DUP 1 = IF DROP DUP RET-GET, ELSE
    DUP 2 FN-PARAMS 2 + WITHIN MUST-MATCH OVER D ROT 8 * LDX,
  THEN RET-NUM, ;
: RET-BINARY, ( xt -- )
  RET-SP @ 2 < 0= MUST-MATCH -1 RET-SP +!
  >R RET-SP @ 1- DUP DUP 1+
  R@ ['] J+ = R@ ['] J- = OR IF
    R> ['] J+ = IF 2B000000 ELSE 6B000000 THEN I3,
    RET-WRAP @ 0= IF VS ON-MISS, THEN EXIT
  THEN
  R@ ROW-OP I3, R> ['] J>>> = RET-WRAP @ 0= AND IF RET-SP @ 1- 0 CMPI, LT ON-MISS, THEN ;
: RET-STEP, ( -- end? )
  PAT-NEXT DUP ['] LIT <> IF RET-BINARY, 0 EXIT THEN DROP
  PAT-NEXT PAT-NEXT DUP ['] JRET = IF DROP FN-PARAMS 2 + 2* = MUST-MATCH -1 EXIT THEN
  RET-SP @ 8 U< MUST-MATCH
  DUP ['] LOCAL@ = IF DROP RET-SP @ SWAP RET-LOCAL, ELSE
    ['] JINT = MUST-MATCH RET-SP @ SWAP MOVW,
  THEN 1 RET-SP +! 0 ;
: RET-EXPR, ( -- )
  EXPECT-LIT FN-INFO = MUST-MATCH ['] JENTER EXPECT-XT
  16 FN-PARAMS CMPI, NE ON-MISS,
  FN-PARAMS 2 + 8 * A LSHIFT D100034D OR ,      \ sub x13,x26,#incoming bytes
  8 1F BOX,                                    \ lower bound for a tagged i32
  \ For a final signed bit operation the low 32 bits suffice throughout.
  \ This bounded expression cannot add enough i32 values to lose precision.
  \ Predict the last op from the two returns and verify its position below.
  END @ 28 - CELLS0 + @ DUP ['] J>>> <> SWAP BIT-OP? AND RET-WRAP !
  0 RET-SP ! BEGIN RET-STEP, UNTIL RET-SP @ 1 = MUST-MATCH ['] EXIT EXPECT-XT
  RET-WRAP @ IF IP @ 14 + END @ = MUST-MATCH THEN
  \ The same JS and return stack limits as H-ENTER, including its saved FP.
  9 1A DEPTH# @ 5 + 8 * ADDI, 29402FAA , B B ADDR, 9 B CMPX, HI ON-MISS,
  B 1D C LDW, B B ADDR, 18 B CMPX, LO ON-MISS,
  A 1 CMPI, LE ON-MISS, 5100054A , A 1D 0 STW,
  B84046F6 , 0 0 BOX, 0 D 0 STX, 1A D 8 ADDI, B840471E , D65F03C0 , ;
: TRY-RET ( -- )
  END @ 34 0B1 WITHIN 0= IF EXIT THEN CELLS0 8 + @ ['] JENTER <> IF EXIT THEN
  FN-PARAMS 1 9 WITHIN 0= IF EXIT THEN N-LOCALS @ FN-PARAMS 3 + <> IF EXIT THEN
  FN-INFO IFLAGS %STRICT AND 0= IF EXIT THEN
  0 PAT-START ! MORE-ROOM? ['] RET-EXPR, TRY-FAST ;

\ --- O(1) dense integer switch jump table ---
VARIABLE SW-P>   VARIABLE SW-SLOT   VARIABLE SW-N   VARIABLE SW-MIN   VARIABLE SW-MAX
VARIABLE SW-DEF  VARIABLE SW-SPAN   VARIABLE SW-ADR VARIABLE SW-TBL   VARIABLE SW-DISP
VARIABLE SW-NONINT   VARIABLE SW-DEFJ
: SW-PATCH! ( entry label table -- )
  SW-P> @ LOCALS A000 + U< IF SW-P> @ >R R@ 8 + ! R@ 4 + ! R> ! C SW-P> +! ELSE DROP 2DROP THEN ;
: PATCH-SWITCHES ( -- )
  SW-PATCHES BEGIN DUP SW-P> @ U< WHILE
    DUP 4 + @ LABEL @ OVER 8 + @ - OVER @ !  C + REPEAT DROP ;
: SW-CASE? ( off -- f )
  DUP 2C + END @ U< 0= IF DROP 0 EXIT THEN
  DUP CELLS0 +
  DUP @ ['] LIT = OVER 4 + @ SW-SLOT @ = AND OVER 8 + @ ['] LOCAL@ = AND
  OVER C + @ ['] LIT = AND OVER 14 + @ ['] JINT = AND OVER 18 + @ ['] J=== = AND
  OVER 1C + @ ['] 0BRANCH = AND OVER 24 + @ ['] BRANCH = AND
  SWAP 20 + @ ROT 2C + = AND ;
: TRY-SWITCH ( -- f )
  FC# @ SV# @ OR CC @ 0< 0= OR IF 0 EXIT THEN
  IP @ 2C + END @ U< 0= IF 0 EXIT THEN
  IP @ CELLS0 + DUP @ ['] LIT = OVER 8 + @ ['] LOCAL@ = AND OVER 18 + @ ['] J=== = AND 0= IF DROP 0 EXIT THEN
  4 + @ DUP N-LOCALS @ U< 0= IF DROP 0 EXIT THEN  SW-SLOT !
  0 SW-N !  7FFFFFFF SW-MIN !  80000000 SW-MAX !
  IP @ BEGIN DUP SW-CASE? WHILE
    DUP CELLS0 + 10 + @ DUP SW-MIN @ MIN SW-MIN !  SW-MAX @ MAX SW-MAX !
    1 SW-N +!  2C +
  REPEAT
  SW-N @ 4 < OVER 8 + END @ U< 0= OR IF DROP 0 EXIT THEN
  DUP CELLS0 + @ ['] BRANCH <> IF DROP 0 EXIT THEN
  SW-MAX @ SW-MIN @ - DUP 100 U> IF 2DROP 0 EXIT THEN  SW-SPAN !
  SW-P> @ SW-SPAN @ 1+ C * + LOCALS A000 + U< 0= IF DROP 0 EXIT THEN
  HERE SW-SPAN @ 1+ 4 * + 100 + CODE-END @ U< 0= IF DROP 0 EXIT THEN
  DUP CELLS0 + 4 + @ SW-DEF !  >R
  READY
  SW-SLOT @ LOCAL-K @ %INTS ONLY? >R
  SW-SLOT @ 1+ XPOOL FIND-R ?DUP IF
    R@ OVER RAW @ AND IF 0 1F ROT 2A000000 I3, ELSE 0 SWAP MV, THEN
  ELSE 0 1C SW-SLOT @ 8 * R@ IF LDW, ELSE LDX, THEN THEN
  R@ 0= IF 0 E CMPX,  0 SW-NONINT !  LO BC% OR SW-NONINT LINK, THEN
  HERE SW-DISP !
  SW-MIN @ DUP 0= IF DROP 9 1F 0 2A000000 I3, ELSE
    DUP 1 1000 WITHIN IF A LSHIFT 51000009 OR , ELSE 9 SWAP MOVW, 4B090009 , THEN
  THEN
  9 SW-SPAN @ CMPI,  0 SW-DEFJ !  HI BC% OR SW-DEFJ LINK,
  HERE SW-ADR !  0 ,  B8A9594B ,  8B0B014A ,  D61F0140 ,
  R> 0= IF
    SW-NONINT @ LAND  0 F CMPX,  HS BC% OR SW-DEFJ LINK,
    9E670000 ,  1E780000 ,  1E620001 ,  1E612000 ,  SW-DISP @ EQ BC% OR TO,
  THEN
  SW-DEFJ @ LAND  SW-DEF @ B% GOES
  HERE SW-TBL !
  SW-TBL @ SW-ADR @ - 2 RSHIFT 5 LSHIFT 1000000A OR SW-ADR @ !
  SW-SPAN @ 1+ FOR SW-DEF @ , NEXT
  R@ BEGIN DUP IP @ U> WHILE
    2C - DUP CELLS0 + DUP 28 + @ SWAP 10 + @ SW-MIN @ - 4 * SW-TBL @ + !
  REPEAT DROP
  SW-SPAN @ 1+ FOR
    R@ 1- 4 * SW-TBL @ + DUP @ DUP LABEL MERGE SW-TBL @ SW-PATCH!
  NEXT
  R> 8 + IP !  NOTHING 1 DEAD !  -1 ;

: CELL    ( xt -- ) \ one word
  DUP EATS-CC? 0= IF CC-FLAG THEN  DUP THIS !  FIND-H DUP 4 + @ ?DUP IF SWAP 8 + @ FC# @ > 0= IF EXECUTE EXIT THEN THEN DROP ANY-WORD ;
: PASS    ( -- )
  W0 @ DP !  5 , B81FCF1E ,                                \ str w30,[x24,#-4]!
  NOTHING  HAS-ENTER? @ 0= ENTERED? !  0 USED-D ! 0 DEAD ! 0 CHANGED ! 0 IP ! 0 HELD# ! 0 SKIP-LBL ! COLD0 COLD> !  SW-PATCHES SW-P> !  0 N-LOCALS @ ANYS!
  TRY-FORWARD TRY-RET
  BEGIN IP @ END @ U< WHILE
    MORE-ROOM?  IP @ LABEL PLACE  DEAD @ 0= IF TRY-SWITCH IF ELSE OPERAND CELL DEAD @ IF COLDS THEN THEN
    ELSE OPERAND OPERAND? IF OPERAND DROP THEN THEN REPEAT
  END @ LABEL PLACE DEAD @ 0= IF H-EXIT THEN  PATCH-SWITCHES  COLDS ;
: AGAIN-FROM-0 ( -- ) 0 BEGIN DUP END @ U< WHILE 0 OVER LABEL !  DUP LABEL 4 + DUP @ -2 AND SWAP !  4 + REPEAT DROP ;
: CODE-THERE? ( -- f ) 0 BEGIN DUP END @ U< WHILE DUP LABEL DUP @ 0<> SWAP 4 + @ 1 AND 0= AND IF DROP 0 EXIT THEN 4 + REPEAT DROP -1 ;
: AS-CELLS ( -- ) CELLS0 W0 @ END @ BYTES  W0 @ END @ + DP !  SEMIS EXECUTE ;   \ a jump to nowhere: we failed, cells don't
: ARM     ( -- ) \ what END-CELLS does for a word that starts at W0
  AT-OFF DUP CELLS#MAX U< 0= SLOT# @ LOCALS# U< 0= OR CORO? OR IF DROP SEMIS EXECUTE EXIT THEN   \ generators: TABLE, behind EXIT
  U32-CANDIDATE? U32-SITES !
  EXAMPLES 400 JS-ZERO  LOCAL-SAMPLES C00 JS-ZERO
  EXAMPLE-THIS @ ?DUP IF DUP LOCAL-SAMPLES 4 + ! %OBJ VIEW-KIND EXAMPLES 1+ C! THEN
  FN-INFO @ EXAMPLE# @ MIN 0 MAX 3FD MIN FOR
    R@ 1- 8 * EXAMPLE @ + V@ %OBJ = IF
      DUP R@ 1+ DUP LOCALS# U< IF 4 * LOCAL-SAMPLES + ! ELSE 2DROP THEN
      %OBJ VIEW-KIND R@ 1+ EXAMPLES + C!
    ELSE DROP THEN
  NEXT
  END !  W0 @ CELLS0 END @ BYTES  SLOT# @ N-LOCALS !  KINDS0 KINDS> !  LOCALS# FOR %ANY R@ 1- 4 * ANYS + ! NEXT  SCAN
  0 BEGIN PASS CHANGED @ WHILE AGAIN-FROM-0
    1+ DUP 6 = IF KINDS0 BEGIN DUP KINDS> @ U< WHILE %ANY OVER ! 4 + REPEAT DROP THEN REPEAT DROP         \ enough: nothing is known
  CODE-THERE? 0= IF AS-CELLS EXIT THEN  W0 @ HERE SYNC ;
' ARM 'TRANSLATE !
: JS-ARM  ;                        \ nothing between this one and jsgen.fth is found from now on
S" JS-ARM" FIND !
