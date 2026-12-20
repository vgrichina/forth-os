\ stitch64.fth: pieces of ARM machine code for stitch.fth, which comes after this.
\ W22 top of stack, X23 rest, X24 return stack, X20 base, X30 return address. A piece
\ may use W0, W1 and W17, but if it leaves the stack alone it must not touch W0.
LATEST @                           \ stitch.fth hides all from here on

VARIABLE N#                        \ the constant that goes into a piece
VARIABLE JOIN                      \ where the last push is, if it may still go, or 0
\ --- what a constant is in an instruction: ( n -- bits f ) to OR in, and does it fit ---
: IMM12   DUP A LSHIFT SWAP 1000 U< ;
: PAGES   DUP C RSHIFT HERE 4 - C RSHIFT -             \ PAGES and LOW12 or LOW/4: an address, in two halves.
          DUP 3 AND 1D LSHIFT SWAP 2 RSHIFT 7FFFF AND 5 LSHIFT OR  SWAP 8000000 U< ;   \ adrp counts from here
: LOW12   FFF AND A LSHIFT -1 ;
: LOW/4   DUP FFF AND 8 LSHIFT SWAP 3 AND 0= ;
: LEFT    1F AND DUP NEGATE 1F AND 10 LSHIFT SWAP 1F XOR A LSHIFT OR -1 ;
: RIGHT   1F AND 10 LSHIFT -1 ;
: ONES    DUP DUP 1+ AND 0= OVER 1+ 2 U< 0= AND >R     \ 1, 3, 7 .. for AND
          0 SWAP BEGIN 1 RSHIFT DUP WHILE SWAP 400 + SWAP REPEAT DROP R> ;
CREATE HOLES ' IMM12 , ' PAGES , ' LOW12 , ' LOW/4 , ' LEFT , ' RIGHT , ' ONES ,
: CONST,  ( n r -- ) \ movz, movn or movz and movk
  OVER 10000 U< IF SWAP 5 LSHIFT OR 52800000 OR , EXIT THEN
  OVER -1 XOR 10000 U< IF SWAP -1 XOR 5 LSHIFT OR 12800000 OR , EXIT THEN
  OVER 10 RSHIFT 5 LSHIFT OVER OR 52A00000 OR ,
  SWAP FFFF AND 5 LSHIFT OR 72800000 OR , ;
: HOLE    ( kind -- f ) \ put N# into the instruction before; 0: mov w22,N# comes here
  ?DUP IF 4 * HOLES + 4 - @ N# @ SWAP EXECUTE SWAP HERE 4 - DUP @ ROT OR SWAP !
  ELSE N# @ 16 CONST, -1 THEN ;

\ --- pasting ---
B84046E0 CONSTANT POP              \ ldr w0,[x23],#4
: JOINED  2A1603E0 JOIN @ !  0 JOIN ! ;                \ the push becomes mov w0,w22
: PASTE   ( a end -- f ) \ 0: the constant does not fit
  BEGIN 2DUP U< WHILE
    OVER @
    DUP 8 U< IF HOLE 0= IF 2DROP 0 EXIT THEN
    ELSE DUP -20 AND POP = JOIN @ 0= 0= AND IF         \ a pop after it: mov from w0
      JOINED 1F AND ?DUP IF 2A0003E0 OR , THEN
    ELSE DUP B81FCEF6 = IF HERE JOIN ! THEN , THEN THEN
    SWAP 4 + SWAP
  REPEAT 2DROP -1 ;
: SLOT    ( opcode -- a end ) 10 * F00 - DUP BEGIN DUP @ D61F0320 = 0= WHILE 4 + REPEAT ;
: FIXED?  ( i -- f ) \ depends on where it is, or jumps
  DUP 1C000000 AND 14000000 = OVER 18 RSHIFT D5 = 0= AND
  OVER 3B000000 AND 18000000 = OR  SWAP 1F000000 AND 10000000 = OR ;
: CODE?   ( xt -- a end | 0 ) \ can the CODE word be copied?
  4 + DUP 8 FOR
    DUP @ D65F03C0 = IF R> DROP EXIT THEN
    DUP @ FIXED? IF R> DROP 2DROP 0 EXIT THEN  4 + NEXT 2DROP 0 ;
: POP?    ( a -- a' f ) DUP @ POP = IF 4 + -1 ELSE 0 THEN ;
: TAIL    ;                        \ nothing to change at the end of the copy

\ --- flags: what a comparison ends with, csetm w22 ---
4 CONSTANT /FLAG
: FLAG?   ( a -- f ) 4 - @ FFFF0FFF AND 5A9F03F6 = ;
: INVERT  HERE 4 - DUP @ 1000 XOR SWAP ! ;
: COND    ( -- condition ) HERE @ C RSHIFT F AND ;     \ for a jump if it is 0, once removed

\ --- jumps and calls ---
0 CONSTANT ROOM                    \ code may be next to data
E CONSTANT ALWAYS
: JUMP    ( condition -- ) 54000000 OR , ;
: AIM     ( to end -- ) \ the jump that ends there
  4 - >R R@ - 2 RSHIFT 7FFFF AND 5 LSHIFT R@ @ OR R> ! ;
CODE BACK B840471E ;               \ ldr w30,[x24],#4
\ Any xt, in w17: a word that starts with NATIVE runs at once; for another the VM is told
\ to go on at BACK after it
\ cmp w17,#64; b.lo 1f; add x0,x20,x17; ldr w1,[x0],#4; cmp w1,#5; b.ne 1f; br x0;
\ 1: str w30,[x24,#-4]!; sub x30,x20,#F00; ldr w21,BACK; mov w0,w17;
\ sub x1,x30,#28; br x1 (dispatch)
CODE THREAD 7101023F 540000C3 8B110280 B8404401 7100143F 54000041 D61F0000
  B81FCF1E D13C029E 18000095 2A1103E0 D100A3C1 D61F0020 00000000 ;
' BACK ' THREAD 38 + !
\ str w30,[x24,#-4]!; mov w27,#0; sub x30,x20,#F00; ldr w21,BACK; br x25
CODE LET-TICK B81FCF1E 5280001B D13C029E 18000055 D61F0320 00000000 ;
' BACK ' LET-TICK 18 + !
' BACK HERE SYNC
: ENTER,  B81FCF1E , ;             \ str w30,[x24,#-4]!
: LEAVE,  B840471E , ;             \ ldr w30,[x24],#4
: RET,    D65F03C0 , ;
: BL,     ( xt -- ) 4 + HERE - 2 RSHIFT 3FFFFFF AND 94000000 OR , ;
: XT,     ( xt -- ) 11 CONST, ;    \ in w17
: TICK?,  3400005B , ['] LET-TICK BL, ;                \ cbz w27,+8; the timer sets W27

\ --- the pieces. 1 to 7 is a hole of HOLES for the instruction before it, 0 a constant ---
VARIABLE PIECES  0 PIECES !        \ each: link, after a constant?, cell, end, code
: PIECE   ( kind "cell" "hex ;" -- )
  ALIGN HERE >R  PIECES @ , ,  >IN @ ' , >IN !  0 ,  ['] OP, MACHINE  HERE R@ C + !  R> PIECES ! ;
: #PIECE  1 PIECE ;                \ for a cell after a constant
: PIECE   0 PIECE ;
PIECE LIT     B81FCEF6 00000000 ;                      \ push; mov w22,n
PIECE SWAP    B84046E1 B81FCEF6 2A0103F6 ;             \ pop w1; push; mov w22,w1
PIECE OVER    B94002E1 B81FCEF6 2A0103F6 ;             \ ldr w1,[x23]; push; mov w22,w1
PIECE UM*     B84046E0 9BB67C16 B81FCEF6 D360FED6 ;    \ pop w0; umull x22,w0,w22; push; lsr x22,x22,#32
PIECE @       0B160296 B94002D6 ;                      \ add w22,w20,w22; ldr w22,[x22]
PIECE C@      0B160296 394002D6 ;
PIECE !       B84046E0 0B160281 B9000020 B84046F6 ;    \ pop w0; add w1,w20,w22; str w0,[x1]; pop w22
PIECE C!      B84046E0 0B160281 39000020 B84046F6 ;
PIECE 0BRANCH 710002DF 5A9F03F6 ;                      \ cmp w22,#0; csetm w22,ne
PIECE EXECUTE 2A1603F1 B84046F6 ;                      \ mov w17,w22; pop w22
PIECE NIP     B84046E0 ;                               \ pop w0
PIECE ROT     B84046E0 B84046E1 B81FCEE0 B81FCEF6 2A0103F6 ;   \ pop w0; pop w1; push w0; push; mov w22,w1
PIECE NEGATE  4B1603F6 ;                               \ neg w22,w22
PIECE RP@     B81FCEF6 4B140316 ;                      \ push; sub w22,w24,w20
PIECE RP!     8B160298 B84046F6 ;                      \ add x24,x20,x22; pop w22
#PIECE +      110002D6 00000001 ;                      \ add w22,w22,n
#PIECE -      510002D6 00000001 ;
#PIECE AND    120002D6 00000007 ;
#PIECE =      710002DF 00000001 5A9F13F6 ;             \ cmp w22,n; csetm w22,eq
#PIECE <      710002DF 00000001 5A9FA3F6 ;
#PIECE U<     710002DF 00000001 5A9F23F6 ;
#PIECE LSHIFT 530002D6 00000005 ;                      \ lsl w22,w22,n
#PIECE RSHIFT 53007ED6 00000006 ;
#PIECE @      B81FCEF6 90000016 00000002 B94002D6 00000004 ;   \ push; adrp x22,n; ldr w22,[x22,n]
#PIECE C@     B81FCEF6 90000016 00000002 394002D6 00000003 ;
#PIECE !      90000001 00000002 B9000036 00000004 B84046F6 ;   \ adrp x1,n; str w22,[x1,n]; pop w22
#PIECE C!     90000001 00000002 39000036 00000003 B84046F6 ;
