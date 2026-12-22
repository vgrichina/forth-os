\ x86.fth: machine code words for 32-bit x86.

\ The hex is in pairs of digits, with no comments
: BYTES,   ( a u -- )
  DUP 1 AND OVER 0= OR IF ERROR-HOOK THEN
  BEGIN DUP WHILE
    OVER 2 NUMBER 0= IF DROP ERROR-HOOK THEN C, STEP STEP
  REPEAT 2DROP ;
: CODE     ['] BYTES, MACHINE FF C, E1 C, REVEAL ;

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
\ mov edx,ecx; mov ecx,ebx; pop esi; add esi,edi; push edi; rep movsb;
\ pop edi; mov eax,[edi+4]; mov [ebp],eax; jmp edx   ( a u -- )
CODE BECOME 89CA 89D9 5E 01FE 57 F3A4 5F 8B4704 894500 FFE2 ;
: PHYS    200000 - ;   \ physical address to offset; wraps below the base
B8000 PHYS CONSTANT VGA     \ text screen, for text.fth
\ The core may be written until SEAL
: CORE!   ! ;
