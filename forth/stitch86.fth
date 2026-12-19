\ stitch86.fth: pieces of x86 machine code for stitch.fth, which comes after this.
\ EBX top of stack, ESP rest, EBP return stack, EDI base, ECX return address. A piece
\ may use EAX and EDX, but if it leaves the stack alone it must not touch EAX.
LATEST @                           \ stitch.fth hides all from here on

VARIABLE N#                        \ the constant that goes into a piece
VARIABLE JOIN                      \ where the last push is, if it may still go, or 0
\ --- pasting. In a piece FFF3 is the push of EBX that may go, CC stands for the
\ constant, F1 for its low byte, and 58 to 5B must not be anything but pop ---
: JOINED  89 JOIN @ C!  D8 JOIN @ 1+ C!  0 JOIN ! ;    \ the push becomes mov eax,ebx
: PASTE   ( a end -- f )
  BEGIN 2DUP U< WHILE
    OVER C@
    DUP CC = IF DROP N# @ , ELSE
    DUP F1 = IF DROP N# @ C, ELSE
    DUP 58 5C WITHIN JOIN @ 0= 0= AND IF               \ a pop after it: mov from eax
      JOINED 58 - ?DUP IF 89 C, C0 + C, THEN
    ELSE DUP FF = IF HERE JOIN ! THEN C, THEN THEN THEN
    SWAP 1+ SWAP
  REPEAT 2DROP -1 ;
: SLOT    ( opcode -- a end ) \ up to the jmp
  10 * FFF00 - DUP BEGIN DUP C@ DUP E9 = SWAP EB = OR 0= WHILE 1+ REPEAT ;
: JMP?    ( a -- f ) DUP C@ FF = SWAP 1+ C@ F8 AND E0 = AND ;    \ jmp register
: AFTER   ( a -- entry ) \ the dictionary entry behind it
  HERE SWAP LATEST @ BEGIN 2DUP U< WHILE ROT DROP DUP ROT ROT @ REPEAT 2DROP ;
: CODE?   ( xt -- a end | 0 ) \ can the CODE word be copied? Not if it is long or leaves early
  4 + DUP AFTER 5 -  4 FOR DUP W@ E1FF = 0= IF 1+ THEN NEXT
  DUP W@ E1FF = 0= >R  2DUP SWAP - 1F > R> OR IF 2DROP 0 EXIT THEN
  OVER BEGIN 2DUP 2 - SWAP 2 - U< WHILE DUP JMP? IF 2DROP DROP 0 EXIT THEN 1+ REPEAT DROP ;
: POP?    ( a -- a' f ) DUP C@ 58 = IF 1+ -1 ELSE 0 THEN ;
: TAIL    \ if the copy ends with a jmp by another register, put that in ECX instead
  HERE 2 - JMP? IF 89 HERE 2 - C!  HERE 1- DUP C@ 7 AND 8 * C1 + SWAP C! THEN ;

\ --- flags: what a comparison ends with: setcc bl; movzx ebx,bl; neg ebx ---
8 CONSTANT /FLAG
: FLAG?   ( a -- f ) DUP 4 - @ DBF7DBB6 =  SWAP 8 - @ FFFFF0FF AND FC3900F = AND ;
: INVERT  HERE 7 - DUP C@ 1 XOR SWAP C! ;
: COND    ( -- condition ) HERE 1+ C@ 11 XOR ;         \ for a jump if it is 0, once removed

\ --- jumps and calls ---
0 CONSTANT ALWAYS
: JUMP    ( condition -- ) ?DUP IF F C, C, ELSE E9 C, THEN 0 , ;
: AIM     ( to end -- ) DUP >R - R> 4 - ! ;            \ the jump that ends there
CODE BACK 8B4D00 83C504 ;          \ mov ecx,[ebp]; add ebp,4
\ Any xt, in edx: a word that starts with NATIVE runs at once; for another the VM is told
\ to go on at BACK after it
\ cmp edx,64; jb 1f; cmp dword [edi+edx],5; jne 1f; lea eax,[edi+edx+4]; jmp eax;
\ 1: sub ebp,4; mov [ebp],ecx; mov esi,BACK; mov eax,edx; mov edx,dispatch; jmp edx
CODE THREAD 83FA40 720C 833C1705 7506 8D441704 FFE0
  83ED04 894D00 BE00000000 89D0 BAC6001000 FFE2 ;
' BACK ' THREAD 1C + !
\ sub ebp,4; mov [ebp],ecx; mov esi,BACK; mov edx,next; jmp edx
CODE LET-TICK 83ED04 894D00 BE00000000 BAC0001000 FFE2 ;
' BACK ' LET-TICK B + !
: ENTER,  8904ED83 , 4D C, 0 C, ;  \ sub ebp,4; mov [ebp],ecx
: LEAVE,  83004D8B , C5 C, 4 C, ;  \ mov ecx,[ebp]; add ebp,4
: RET,    FF C, E1 C, ;            \ jmp ecx
: BL,     ( xt -- ) B9 C, HERE 200009 + ,  E9 C, HERE - , ;      \ mov ecx,the end of this; jmp
: XT,     ( xt -- ) BA C, , ;      \ in edx
\ cmp byte [next],8B; je +10: the timer has put a jump there, see guard.fth
: TICK?,  C03D80 , 748B0010 , A C, ['] LET-TICK BL, ;
: SYNC    2DROP ;
2000 CONSTANT ROOM                 \ QEMU translates a page again after a write to it

\ --- the pieces ---
VARIABLE PIECES  0 PIECES !        \ each: link, after a constant?, cell, end, code
: PIECE   ( kind "cell" "hex ;" -- )
  ALIGN HERE >R  PIECES @ , ,  >IN @ ' , >IN !  0 ,  ['] BYTES, MACHINE  HERE R@ C + !  R> PIECES ! ;
: #PIECE  1 PIECE ;                \ for a cell after a constant
: PIECE   0 PIECE ;
PIECE LIT     FFF3 BB CC ;                   \ push; mov ebx,n
PIECE DUP     FFF3 ;
PIECE SWAP    5A FFF3 89D3 ;                 \ pop edx; push; mov ebx,edx
PIECE OVER    8B1424 FFF3 89D3 ;             \ mov edx,[esp]; push; mov ebx,edx
PIECE R>      FFF3 8B5D00 83C504 ;           \ push; mov ebx,[ebp]; add ebp,4
PIECE R@      FFF3 8B5D00 ;
PIECE UM*     58 F7E3 89C3 FFF3 89D3 ;       \ pop eax; mul ebx; mov ebx,eax; push; mov ebx,edx
PIECE 0BRANCH 85DB 0F95C3 0FB6DB F7DB ;      \ test ebx,ebx; setne ..
PIECE EXECUTE 89DA 5B ;                      \ mov edx,ebx; pop ebx
PIECE NIP     58 ;                           \ pop eax
PIECE ROT     58 5A 50 FFF3 89D3 ;           \ pop eax; pop edx; push eax; push; mov ebx,edx
PIECE NEGATE  F7DB ;
PIECE RP@     FFF3 89EB 29FB ;               \ push; mov ebx,ebp; sub ebx,edi
PIECE RP!     8D2C1F 5B ;                    \ lea ebp,[edi+ebx]; pop ebx
#PIECE +      81C3 CC ;                      \ add ebx,n
#PIECE -      81EB CC ;
#PIECE AND    81E3 CC ;
#PIECE OR     81CB CC ;
#PIECE XOR    81F3 CC ;
#PIECE =      81FB CC 0F94C3 0FB6DB F7DB ;   \ cmp ebx,n; sete ..
#PIECE <      81FB CC 0F9CC3 0FB6DB F7DB ;
#PIECE U<     81FB CC 0F92C3 0FB6DB F7DB ;
#PIECE LSHIFT C1E3 F1 ;
#PIECE RSHIFT C1EB F1 ;
#PIECE @      FFF3 8B9F CC ;                 \ push; mov ebx,[edi+n]
#PIECE C@     FFF3 0FB69F CC ;
#PIECE !      899F CC 5B ;                   \ mov [edi+n],ebx; pop ebx
#PIECE C!     889F CC 5B ;
