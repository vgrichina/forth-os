\ boot.fth: the rest of the language, compiled from source at every boot.
\ Until console.fth is loaded an error just hangs, as there is no console.

\ --- control flow ---
: [COMPILE] ' , ; IMMEDIATE                      \ call an immediate word
: [']     ' [COMPILE] LITERAL ; IMMEDIATE
: COMPILE ' [COMPILE] LITERAL ['] , , ; IMMEDIATE  \ compile code that compiles
: BEGIN   HERE ; IMMEDIATE
: IF      COMPILE 0BRANCH HERE 0 , ; IMMEDIATE
: THEN    HERE SWAP ! ; IMMEDIATE
: ELSE    COMPILE BRANCH HERE 0 , SWAP HERE SWAP ! ; IMMEDIATE
: UNTIL   COMPILE 0BRANCH , ; IMMEDIATE
: AGAIN   COMPILE BRANCH , ; IMMEDIATE
: WHILE   [COMPILE] IF SWAP ; IMMEDIATE
: REPEAT  [COMPILE] AGAIN [COMPILE] THEN ; IMMEDIATE
: RECURSE LATEST @ 4 + @ , ; IMMEDIATE
: 1-      1 - ;
\ n FOR ... NEXT runs n times, R@ counts n..1
: FOR     COMPILE >R [COMPILE] BEGIN COMPILE R@ [COMPILE] WHILE ; IMMEDIATE
: NEXT    COMPILE R> COMPILE 1- COMPILE >R [COMPILE] REPEAT
          COMPILE R> COMPILE DROP ; IMMEDIATE

\ --- basics ---
: HEX     16 BASE ! ;
: DECIMAL 10 BASE ! ;
HEX
: 0=      0 = ;
: 1+      1 + ;
: 2*      DUP + ;
: NEGATE  0 SWAP - ;
: NIP     SWAP DROP ;
: ROT     >R SWAP R> SWAP ;
: 2DUP    OVER OVER ;
: 2DROP   DROP DROP ;
: ?DUP    DUP IF DUP THEN ;
: COUNT   ( a -- a+1 c ) DUP 1+ SWAP C@ ;
: W@      @ FFFF AND ;
: WITHIN  ( n lo hi -- f ) OVER - >R - R> U< ;
: *       UM* DROP ;
: MOVE    ( from to u -- ) FOR OVER C@ OVER C! 1+ SWAP 1+ SWAP NEXT 2DROP ;
: ERASE   ( a u -- ) FOR 0 OVER C! 1+ NEXT DROP ;

\ --- defining words ---
: ALLOT    ( n -- ) DP +! ;
: CREATE   HEADER COMPILE LIT HERE 8 + , COMPILE EXIT ;
: CONSTANT ( n -- ) HEADER COMPILE LIT , COMPILE EXIT ;
\ Until SEAL makes the words so far read-only, what they write to is set
\ aside at VP. After it, BUFFER and VARIABLE are in the dictionary as usual.
108040 VP !  108040 FC0 ERASE  0 SEALED !
: BUFFER   ( n -- ) VP @ IF VP @ CONSTANT VP +! ELSE CREATE ALLOT THEN ;
: VARIABLE VP @ IF 4 BUFFER ELSE CREATE 0 , THEN ;
\ CODE name hex ; makes a machine code word. The hex is in pairs of digits,
\ with no comments. The word stays hidden until it is complete.
: CODE     HEADER COMPILE NATIVE  FLAGS C@ 40 OR FLAGS C!
  BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE
    DUP 1 AND OVER 0= OR IF ERROR-HOOK THEN
    BEGIN DUP WHILE
      OVER 2 NUMBER 0= IF DROP ERROR-HOOK THEN C, STEP STEP
    REPEAT 2DROP
  REPEAT 2DROP FF C, E1 C, ALIGN  FLAGS C@ BF AND FLAGS C! ;

\ --- x86: the only CPU-specific part of this file ---
\ EBX = top of stack, ESP = rest, EDI = base, EAX EDX free. CODE appends
\ FFE1 = jmp ecx, the VM's EXIT, so ECX must survive.
\ pop eax; xor ebx,eax
CODE XOR 58 31C3 ;
\ pop eax; cmp eax,ebx; setl bl; movzx ebx,bl; neg ebx
CODE < 58 39D8 0F9CC3 0FB6DB F7DB ;
\ mov eax,ecx; mov ecx,ebx; pop ebx; shl/shr ebx,cl; jmp eax
CODE LSHIFT 89C8 89D9 5B D3E3 FFE0 ;
CODE RSHIFT 89C8 89D9 5B D3EB FFE0 ;
\ ( lo hi u -- rem quot ) overflow or u=0 gives 0 -1
\ pop edx; pop eax; cmp edx,ebx; jae +7; div ebx; push edx; mov ebx,eax;
\ jmp ecx; push 0; or ebx,-1
CODE UM/MOD 5A 58 39DA 7307 F7F3 52 89C3 FFE1 6A00 83CBFF ;
\ mov eax,esp; push ebx; mov ebx,eax; sub ebx,edi
CODE SP@ 89E0 53 89C3 29FB ;
\ lea esp,[edi+ebx-4]; pop ebx
CODE SP! 8D641FFC 5B ;
\ RP@ RP! skip over their own return address
\ push ebx; lea ebx,[ebp+4]; sub ebx,edi
CODE RP@ 53 8D5D04 29FB ;
\ mov eax,[ebp]; lea ebp,[edi+ebx-4]; mov [ebp],eax; pop ebx
CODE RP! 8B4500 8D6C1FFC 894500 5B ;
\ mov edx,ebx; in al,dx; movzx ebx,al
CODE PC@ 89DA EC 0FB6D8 ;
\ mov edx,ebx; in eax,dx; mov ebx,eax
CODE P@ 89DA ED 89C3 ;
\ mov edx,ebx; pop eax; out dx,al/ax; pop ebx
CODE PC! 89DA 58 EE 5B ;
CODE PW! 89DA 58 66EF 5B ;
F0000  CONSTANT S0
100000 CONSTANT R0
: PHYS    200000 - ;   \ physical address to offset; wraps below the base

\ --- arithmetic ---
: >       SWAP < ;
: 0<      0 < ;
: MIN     2DUP > IF SWAP THEN DROP ;
: MAX     2DUP < IF SWAP THEN DROP ;
: ABS     DUP 0< IF NEGATE THEN ;
: U/MOD   0 SWAP UM/MOD ;
: /MOD    2DUP XOR >R OVER >R ABS SWAP ABS SWAP U/MOD
          R> 0< IF SWAP NEGATE SWAP THEN
          R> 0< IF NEGATE THEN ;
: /       /MOD NIP ;
: MOD     /MOD DROP ;

\ --- strings ---
: PARSE   \ ( char -- a u ) up to char, after one space
  ADV >R  SRC @ >IN @ +  0
  BEGIN MORE? IF PEEK R@ = 0= ELSE 0 THEN WHILE 1+ ADV REPEAT
  ADV R> DROP ;
: S,      ( a u -- ) FOR COUNT C, NEXT DROP ;
: SLIT,   ( a u -- ) \ compile an inline string
  COMPILE BRANCH HERE 0 , ROT ROT  DUP >R S, ALIGN  HERE OVER !
  4 + [COMPILE] LITERAL R> [COMPILE] LITERAL ;
: S"      22 PARSE STATE @ IF SLIT, THEN ; IMMEDIATE

\ --- exceptions: CATCH also restores the text being interpreted ---
VARIABLE HANDLER
: CATCH   ( xt -- 0 | n )
  SRC @ >R SRC# @ >R >IN @ >R SP@ >R HANDLER @ >R  RP@ HANDLER !
  EXECUTE  R> HANDLER !  R> R> R> R> 2DROP 2DROP 0 ;
: THROW   ( n -- )
  ?DUP IF
    HANDLER @ RP!  R> HANDLER !  R> SWAP >R SP! DROP R>
    R> >IN ! R> SRC# ! R> SRC !
  THEN ;
