\ A32 backend for stitch.fth. r7 carries an xt, lr is the native return address.
LATEST @
VARIABLE N# VARIABLE JOIN
\ movw / movt split the immediate between bits 19:16 and 11:0.
: HALF, ( n op -- ) OVER FFF AND OR SWAP F000 AND 4 LSHIFT OR , ;
: CONST, ( n reg -- ) C LSHIFT >R DUP E3000000 R@ OR HALF,
  10 RSHIFT ?DUP IF E3400000 R@ OR HALF, THEN R> DROP ;
\ 0 inserts a literal, 1 patches an immediate under 256.
: PASTE ( a end -- f )
  BEGIN 2DUP U< WHILE OVER @
    DUP 0= IF DROP N# @ 4 CONST, ELSE
    DUP 1 = IF DROP N# @ DUP 100 U< 0= IF DROP 2DROP 0 EXIT THEN
      HERE 4 - DUP @ ROT OR SWAP ! ELSE , THEN THEN
    SWAP 4 + SWAP
  REPEAT 2DROP -1 ;
: SLOT 10 * F00 - DUP BEGIN DUP @ E12FFF1A = 0= WHILE 4 + REPEAT ;
\ Leave CODE words with possible PC operands or branches in place.
: CODE? 4 + DUP 8 FOR
    DUP @ E12FFF1E = IF R> DROP EXIT THEN
    DUP @ DUP 0E000000 AND 0A000000 =
    OVER F0000 AND F0000 = OR OVER F000 AND F000 = OR
    SWAP F AND F = OR IF R> DROP 2DROP 0 EXIT THEN 4 + NEXT 2DROP 0 ;
: POP? 0 ; : JOINED ; : TAIL ;
\ mov r4,#0 then conditional mvn r4,#0. Branch on the opposite condition.
8 CONSTANT /FLAG
: FLAG? DUP 8 - @ E3A04000 = SWAP 4 - @ FFFFFFF AND 3E04000 = AND ;
: INVERT HERE 4 - DUP @ 10000000 XOR SWAP ! ;
: COND HERE 4 + @ 1C RSHIFT 1 XOR ;
0 CONSTANT ROOM  E CONSTANT ALWAYS
: JUMP 1C LSHIFT A000000 OR , ;  \ b<cond>
: DISP ( to pc -- ) - 2 RSHIFT FFFFFF AND ;
: AIM 4 - >R R@ 8 + DISP R@ @ OR R> ! ;
\ ldr lr,[r6],#4
CODE BACK E496E004 ;
\ Enter native xt directly. Otherwise arrange for EXIT to resume at BACK.
\ cmp r7,#64; blo 1f; add r0,r8,r7; ldr r1,[r0],#4; cmp r1,#5; bxeq r0; 1: str lr,[r6,#-4]!;
\ sub lr,r8,#0xf00; ldr r9,2f; mov r0,r7; sub pc,lr,#40; 2: .word 0
CODE THREAD E3570040 3A000003 E0880007 E4901004 E3510005 012FFF10 E526E004 E248EC0F E59F9004
  E1A00007 E24EF028 00000000 ;
' BACK ' THREAD 30 + !
\ str lr,[r6,#-4]!; sub lr,r8,#0xf00; ldr r9,1f; bx r10; 1: .word 0
CODE LET-TICK E526E004 E248EC0F E59F9000 E12FFF1A 00000000 ;
' BACK ' LET-TICK 14 + !
' BACK HERE SYNC
: ENTER, E526E004 , ;  \ str lr,[r6,#-4]!
: LEAVE, E496E004 , ;  \ ldr lr,[r6],#4
: RET, E12FFF1E , ;    \ bx lr
: BL, HERE 4 + DISP EB000000 OR , ;  \ bl xt+4
: XT, 7 CONST, ;
\ sub r0,r8,#f00; sub r0,r0,#48; cmp r10,r0; beq +8
: TICK?, E2480C0F , E2400030 , E15A0000 , 0A000000 , ['] LET-TICK BL, ;

VARIABLE PIECES  0 PIECES !        \ each: link, after a constant?, cell, end, code
: PIECE   ( kind "cell" "hex ;" -- )
  ALIGN HERE >R  PIECES @ , ,  >IN @ ' , >IN !  0 ,  ['] OP, MACHINE  HERE R@ C + !  R> PIECES ! ;
: #PIECE  1 PIECE ;                \ for a cell after a constant
: PIECE   0 PIECE ;
PIECE LIT E5254004 00000000 ;  \ str r4,[r5,#-4]!;.word 0
PIECE EXECUTE E1A07004 E4954004 ;  \ mov r7,r4;ldr r4,[r5],#4
PIECE 0BRANCH E3540000 E3A04000 13E04000 ;  \ cmp r4,#0;mov r4,#0;mvnne r4,#0
PIECE = E4950004 E1500004 E3A04000 03E04000 ;  \ ldr r0,[r5],#4;cmp r0,r4;mov r4,#0;mvneq r4,#0
PIECE U< E4950004 E1500004 E3A04000 33E04000 ;  \ ldr r0,[r5],#4;cmp r0,r4;mov r4,#0;mvnlo r4,#0
PIECE RP@ E5254004 E0464008 ;  \ str r4,[r5,#-4]!;sub r4,r6,r8
PIECE RP! E0886004 E4954004 ;  \ add r6,r8,r4;ldr r4,[r5],#4
PIECE NEGATE E2644000 ;  \ rsb r4,r4,#0
#PIECE + E2844000 00000001 ;  \ add r4,r4,#0;.word 1
#PIECE - E2444000 00000001 ;  \ sub r4,r4,#0;.word 1
#PIECE AND E2044000 00000001 ;  \ and r4,r4,#0;.word 1
#PIECE = E3540000 00000001 E3A04000 03E04000 ;  \ cmp r4,#0;.word 1;mov r4,#0;mvneq r4,#0
