\ The stitcher's test: every word below runs threaded and as machine code, with all
\ triples of some numbers, or one in EVERY, and must give the same. It comes after
\ native64.fth or native86.fth, which have the CPU's own part.
HEX
: CELLS-OF ( xt -- xt' ) 4 - @ ;
CREATE NUMBERS 0 , 1 , -1 , 2 , 7 , 1F , FF , 1000 , 12345 , 7FFFFFFF , 80000000 , -12345678 , 110004 ,
: N#      ( n -- number ) 4 * NUMBERS + @ ;
CREATE AREA 100 ALLOT
: WIPE    AREA 100 ERASE ;
VARIABLE MARK   VARIABLE SUM   VARIABLE BAD#   VARIABLE #TESTS
VARIABLE X1   VARIABLE X2   VARIABLE X3
: HASH    ( x -- ) SUM @ 5 LSHIFT SUM @ 1B RSHIFT OR XOR 12345 + SUM ! ;
: RUN     ( xt -- ) \ leaves a number for what it did to the stacks
  RP@ SUM !  >R  SP@ MARK !  5A5A X1 @ X2 @ X3 @ R> EXECUTE
  RP@ SUM @ - SUM !  BEGIN SP@ MARK @ < WHILE HASH REPEAT ;
: TEST    ( xt -- )
  1 #TESTS +!  WIPE
  895 EVERY / FOR
    R@ EVERY * 1-  D U/MOD D U/MOD  N# X1 ! N# X2 ! N# X3 !
    DUP CELLS-OF RUN SUM @ >R  DUP RUN R> SUM @ = 0= IF
      ." differs: " LATEST @ .ID ." after " X1 @ U. X2 @ U. X3 @ U. CR  1 BAD# +!
      DROP R> DROP EXIT THEN
  NEXT DROP ;
: T;      [COMPILE] ; LATEST @ 4 + @ TEST ; IMMEDIATE
VARIABLE V  VARIABLE W  
: FIELD   ( offset "name" -- offset+4 ) HEADER COMPILE LIT DUP , COMPILE + COMPILE EXIT 4 + ;
0 FIELD F.A FIELD F.B FIELD F.C DROP
: CRC     0 100 FOR 1F * AREA R@ 1- + C@ + NEXT ;
: UNLESS  COMPILE 0= [COMPILE] IF ; IMMEDIATE
0 VP !  400000 DP !                \ there is more room here
NATIVE-ON
: N1  + T;             : N2  - T;            : N3  SWAP OVER AND OR T;
: N4  XOR 0= T;        : N5  ROT ROT T;      : N6  2DUP < IF SWAP THEN T;
: N7  2DUP U< IF - ELSE + THEN T;            : N8  UM* XOR T;
: N9  = IF 1 ELSE 2 THEN T;                  : N10 > 5 AND T;
: N11 0< IF NEGATE THEN T;                   : N12 MIN MAX T;
: N13 12345 + 1000 - 800000 - -5 + T;        : N14 7 * SWAP 8 * + T;
: N15 FF AND SWAP FF00 AND OR T;             : N16 -4 AND SWAP 7FFFFFFF AND T;
: N17 3 LSHIFT SWAP 5 RSHIFT T;              : N18 1F AND LSHIFT T;
: N19 DUP IF 1+ ELSE DROP 7 THEN T;          : N20 ?DUP IF + THEN T;
: N21 >R >R R@ R> R@ R> T;                   : N22 >R + R@ XOR R> - T;
: N23 0 A FOR R@ + NEXT T;                   : N24 0 7 FOR R@ 2 AND IF R@ + THEN NEXT T;
: N25 7 AND 0 SWAP FOR OVER + NEXT T;        : N26 FF AND 0 SWAP BEGIN DUP WHILE SWAP OVER + SWAP 1- REPEAT DROP T;
: N27 FF AND BEGIN 1- DUP 0< UNTIL T;        : N28 V ! V @ V @ + T;
: N29 V ! W ! V @ W @ V C@ W 1+ C@ T;        : N30 AREA SWAP 3C AND + ! CRC WIPE T;
: N31 AREA F.B ! AREA F.C ! AREA F.B @ AREA F.C @ - T;
: N32 FF AND AREA + C! CRC WIPE T;
: N33 MYF* T;  : N34 MY/ T;  : N35 MIX T;  : N36 CLZ T;  : N37 SUM3 T;
: N38 AREA ! AREA 2W@ AREA 2 + 2W@ T;        : N39 S" hello" + C@ T;
: N40 DUP 3 = IF ." " THEN S" a" NIP T;      : N41 /MOD T;   : N42 / T;  : N43 U/MOD T;
: FACT DUP 2 < IF DROP 1 ELSE DUP 1- RECURSE * THEN ;
: N44 F AND FACT T;                          : N45 ['] N1 EXECUTE T;
: N46 ['] + EXECUTE ['] XOR EXECUTE T;       : N47 DUP 1 AND IF ['] N2 ELSE ['] WITHIN THEN EXECUTE T;
: THROWS THROW 5 ;
: N48 ['] THROWS CATCH NIP T;                : N49 1 AND IF ['] N48 EXECUTE ELSE DROP THEN T;
: N50 8 FOR DUP R@ = IF R> DROP EXIT THEN NEXT 1+ T;
: N51 UNLESS 1 ELSE 2 THEN T;                : N52 = 0= SWAP 0= 0= T;
: N53 < >R 2DUP R> T;                        : N54 5 3 < 5 3 > 2 2 = 7 3 - 80000000 1 + T;
: N55 DROP DROP SWAP DROP 5 T;               : N56 0 * SWAP 1 * T;
: N57 DUP 80000001 AND SWAP FFFFFF0F AND T;  : N58 FFFF0000 OR SWAP 10 OR T;
: N59 WITHIN T;                              : N60 DUP DUP DUP OVER OVER 2DUP 2DUP + + + + + T;
: N61 1 2 3 4 5 6 7 8 9 A B C 2DROP 2DROP + + T;
: N62 DUP 1000 = SWAP FFF U< T;              : N63 -1 = SWAP -2 > T;
: N64 BEGIN DUP FF > WHILE 1 RSHIFT DUP 13 = IF EXIT THEN REPEAT T;
: N65 ABS SWAP ABS T;                        : N66 2DUP > ROT ROT = OR T;
: N67 DUP >R 0< IF R> NEGATE ELSE R> THEN T; : N68 4 + 8 + C - T;
: N69 S" 3 + " EVALUATE T;                    : N70 1 AND IF S" xy" ELSE S" z" THEN OVER C@ ROT DROP T;
\ jumps out of an IF, and code behind them that no jump reached before: not data
: OUT>    COMPILE BRANCH HERE 0 , SWAP ; IMMEDIATE
: N71 1 AND IF OUT> ELSE 5 + THEN 7 + THEN T;
: N72 1 AND IF 3 + OUT> 9 + THEN DUP 2 AND IF OUT> ELSE 5 XOR THEN 7 + THEN 1+ THEN T;
