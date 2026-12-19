\ boot.fth: compiled from source at every boot.
\ Until the REPL is up an error just hangs, as there is no console.

: HEX     16 BASE ! ;
: DECIMAL 10 BASE ! ;
HEX

\ --- x86 machine code: the only CPU-specific part of this file ---
\ On entry EBX = top of stack, ESP = rest of it, EDI = base, ECX = the
\ VM's EXIT. EAX EDX are free. End with FF E1 = jmp ecx.
: CODE     HEADER [ ' NATIVE ] LITERAL , ;
: END-CODE ALIGN ;

CODE XOR     ( a b -- n )
  58 C,                     \ pop eax
  31 C, C3 C,               \ xor ebx, eax
  FF C, E1 C,
END-CODE
CODE <       ( a b -- f )
  58 C,                     \ pop eax
  39 C, D8 C,               \ cmp eax, ebx
  0F C, 9C C, C3 C,         \ setl bl
  0F C, B6 C, DB C,         \ movzx ebx, bl
  F7 C, DB C,               \ neg ebx
  FF C, E1 C,
END-CODE
CODE LSHIFT  ( n count -- n )
  89 C, C8 C,               \ mov eax, ecx
  89 C, D9 C,               \ mov ecx, ebx
  5B C,                     \ pop ebx
  D3 C, E3 C,               \ shl ebx, cl
  FF C, E0 C,               \ jmp eax
END-CODE
CODE RSHIFT  ( n count -- n )
  89 C, C8 C,               \ mov eax, ecx
  89 C, D9 C,               \ mov ecx, ebx
  5B C,                     \ pop ebx
  D3 C, EB C,               \ shr ebx, cl
  FF C, E0 C,               \ jmp eax
END-CODE
CODE UM/MOD  ( lo hi u -- rem quot ) \ overflow or u=0 gives 0 -1
  5A C,                     \ pop edx
  58 C,                     \ pop eax
  39 C, DA C,               \ cmp edx, ebx
  73 C, 07 C,               \ jae +7
  F7 C, F3 C,               \ div ebx
  52 C,                     \ push edx
  89 C, C3 C,               \ mov ebx, eax
  FF C, E1 C,
  6A C, 00 C,               \ push 0
  83 C, CB C, FF C,         \ or ebx, -1
  FF C, E1 C,
END-CODE
CODE SP@     ( -- a )
  89 C, E0 C,               \ mov eax, esp
  53 C,                     \ push ebx
  89 C, C3 C,               \ mov ebx, eax
  29 C, FB C,               \ sub ebx, edi
  FF C, E1 C,
END-CODE
CODE SP!     ( a -- )
  8D C, 64 C, 1F C, FC C,   \ lea esp, [edi+ebx-4]
  5B C,                     \ pop ebx
  FF C, E1 C,
END-CODE
CODE RP!     ( a -- )       \ keeps our own return address on top
  8B C, 45 C, 00 C,         \ mov eax, [ebp]
  8D C, 6C C, 1F C, FC C,   \ lea ebp, [edi+ebx-4]
  89 C, 45 C, 00 C,         \ mov [ebp], eax
  5B C,                     \ pop ebx
  FF C, E1 C,
END-CODE
CODE PC@     ( port -- byte )
  89 C, DA C,               \ mov edx, ebx
  EC C,                     \ in al, dx
  0F C, B6 C, D8 C,         \ movzx ebx, al
  FF C, E1 C,
END-CODE
CODE PC!     ( byte port -- )
  89 C, DA C,               \ mov edx, ebx
  58 C,                     \ pop eax
  EE C,                     \ out dx, al
  5B C,                     \ pop ebx
  FF C, E1 C,
END-CODE
CODE PW!     ( word port -- )
  89 C, DA C,               \ mov edx, ebx
  58 C,                     \ pop eax
  66 C, EF C,               \ out dx, ax
  5B C,                     \ pop ebx
  FF C, E1 C,
END-CODE

\ --- control flow ---
: IF      [ ' 0BRANCH ] LITERAL , HERE 0 , ; IMMEDIATE
: THEN    HERE SWAP ! ; IMMEDIATE
: ELSE    [ ' BRANCH ] LITERAL , HERE 0 , SWAP HERE SWAP ! ; IMMEDIATE
: BEGIN   HERE ; IMMEDIATE
: UNTIL   [ ' 0BRANCH ] LITERAL , , ; IMMEDIATE
: AGAIN   [ ' BRANCH ] LITERAL , , ; IMMEDIATE
: WHILE   [ ' 0BRANCH ] LITERAL , HERE 0 , SWAP ; IMMEDIATE
: REPEAT  [ ' BRANCH ] LITERAL , , HERE SWAP ! ; IMMEDIATE
: RECURSE LATEST @ 4 + @ , ; IMMEDIATE

\ --- basics ---
: 0=      0 = ;
: 0<      0 < ;
: >       SWAP < ;
: 1+      1 + ;
: 1-      1 - ;
: NEGATE  0 SWAP - ;
: ABS     DUP 0< IF NEGATE THEN ;
: NIP     SWAP DROP ;
: ROT     >R SWAP R> SWAP ;
: 2DUP    OVER OVER ;
: 2DROP   DROP DROP ;
: *       UM* DROP ;
: U/MOD   0 SWAP UM/MOD ;
: /MOD    2DUP XOR >R OVER >R ABS SWAP ABS SWAP U/MOD
          R> 0< IF SWAP NEGATE SWAP THEN
          R> 0< IF NEGATE THEN ;
: /       /MOD NIP ;
: MOD     /MOD DROP ;

\ --- text parsing ---
: PARSE   \ ( char -- a u ) up to char, after one space
  1 >IN +!  >R  SRC @ >IN @ +  0
  BEGIN >IN @ SRC# @ U< IF 2DUP + C@ R@ = 0= ELSE 0 THEN
  WHILE 1+  1 >IN +! REPEAT
  1 >IN +!  R> DROP ;

\ --- defining words ---
: ALLOT    ( n -- ) DP +! ;
: CREATE   HEADER [ ' LIT ] LITERAL , HERE 8 + , [ ' EXIT ] LITERAL , ;
: VARIABLE CREATE 0 , ;
: CONSTANT ( n -- ) HEADER [ ' LIT ] LITERAL , , [ ' EXIT ] LITERAL , ;

F0000  CONSTANT S0
100000 CONSTANT R0

\ --- serial driver: COM1, polled ---
: EMIT    BEGIN 3FD PC@ 20 AND UNTIL 3F8 PC! ;
: KEY     BEGIN 3FD PC@ 1 AND UNTIL 3F8 PC@ ;

\ --- text output ---
: CR      D EMIT A EMIT ;
: SPACE   20 EMIT ;
: TYPE    ( a u -- )
  BEGIN DUP WHILE OVER C@ EMIT 1- SWAP 1+ SWAP REPEAT 2DROP ;
: S,      ( a u -- )
  BEGIN DUP WHILE OVER C@ C, 1- SWAP 1+ SWAP REPEAT 2DROP ;
: SLIT,   ( a u -- ) \ compile an inline string
  [ ' BRANCH ] LITERAL , HERE 0 , ROT ROT
  DUP >R S, ALIGN  HERE OVER !
  4 + [ ' LIT ] LITERAL , ,  [ ' LIT ] LITERAL , R> , ;
: S"      22 PARSE STATE @ IF SLIT, THEN ; IMMEDIATE
: ."      22 PARSE STATE @ IF SLIT, [ ' TYPE ] LITERAL , ELSE TYPE THEN ; IMMEDIATE

: (U.)    ( u -- )
  BASE @ U/MOD DUP IF RECURSE ELSE DROP THEN
  DUP A < IF 30 ELSE 37 THEN + EMIT ;
: U.      (U.) SPACE ;
: .       DUP 0< IF 2D EMIT NEGATE THEN U. ;
: .S      SP@ S0 BEGIN 4 - 2DUP > 0= WHILE DUP 4 - @ . REPEAT 2DROP ;
: WORDS   LATEST @
  BEGIN DUP WHILE DUP 9 + OVER 8 + C@ 3F AND TYPE SPACE @ REPEAT DROP ;

\ --- REPL ---
: ACCEPT  ( a max -- n )
  >R 0
  BEGIN KEY DUP D = OVER A = OR 0= WHILE
    DUP 8 = OVER 7F = OR IF
      DROP DUP IF 1- 8 EMIT SPACE 8 EMIT THEN
    ELSE OVER R@ U< IF
      DUP EMIT >R 2DUP + R> SWAP C! 1+
    ELSE DROP THEN THEN
  REPEAT
  DROP NIP R> DROP ;

CREATE TIB 100 ALLOT
: ?STACK  SP@ S0 SWAP U< IF S" STACK" 'ERR @ EXECUTE THEN ;
: QUIT
  R0 RP!
  BEGIN
    TIB 100 ACCEPT CR  TIB SWAP EVALUATE ?STACK
    STATE @ IF ."  .." ELSE ."  ok" THEN CR
  AGAIN ;
: ERROR   ( a u -- ) TYPE ."  ?" CR  0 STATE !  S0 SP!  QUIT ;
' ERROR 'ERR !

: BYE     2000 604 PW! BEGIN AGAIN ;   \ QEMU ACPI power off

DECIMAL
." forth-os x86" CR
QUIT
