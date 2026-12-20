\ x86.fth: the machine code words of Doom for 32-bit x86. arm64.fth has the same ones.
\ EBX is the top of the stack, ESP the rest, EDI the base that addresses count from.
\ CODE adds jmp ecx; ESI, EBP and ECX must survive.
HEX
: NEW-PAGE 1000 HERE FFF AND - ALLOT ;   \ QEMU is slow if data is next to code
NEW-PAGE
140 CONSTANT SCREENW                     \ bytes in a row of the picture, see draw.fth
\ --- arithmetic ---
\ pop eax; imul ebx; shrd eax,edx,16; mov ebx,eax
CODE F*   58 F7EB 0FACD010 89C3 ;
\ FixedDiv: the largest number, with the sign, on overflow
\ pop eax; push ecx; mov edx,eax; sar edx,31; mov ecx,eax; xor ecx,edx; sub ecx,edx;
\ shr ecx,14; mov edx,ebx; neg edx; cmovs edx,ebx; cmp ecx,edx; pop ecx; jae 1f;
\ mov edx,eax; sar edx,16; shl eax,16; idiv ebx; mov ebx,eax; jmp ecx;
\ 1: xor ebx,eax; sar ebx,31; xor ebx,7FFFFFFF
CODE F/   58 51 89C2 C1FA1F 89C1 31D1 29D1 C1E90E 89DA F7DA 0F48D3 39D1 59 730E
  89C2 C1FA10 C1E010 F7FB 89C3 FFE1 31C3 C1FB1F 81F3FFFFFF7F ;
\ mov eax,ecx; mov ecx,ebx; pop ebx; sar ebx,cl; jmp eax   ( n count -- n ) keeps the sign
CODE >>   89C8 89D9 5B D3FB FFE0 ;
\ pop eax; test ebx,ebx; jz 1f; cdq; idiv ebx; mov ebx,eax; 1:   as C divides; by 0 gives 0
CODE S/   58 85DB 7405 99 F7FB 89C3 ;
\ pop eax; imul ebx,eax
CODE *    58 0FAFD8 ;
\ 16 bits: unsigned, signed, store
CODE W@   0FB71C1F ;
CODE SW@  0FBF1C1F ;
CODE W!   58 6689041F 5B ;
\ pop eax; test ebx,ebx; jz 1f; xor edx,edx; div ebx; mov ebx,eax; 1:  ( u u -- u ) by 0 gives 0
CODE U/   58 85DB 7406 31D2 F7F3 89C3 ;

\ --- time, as arm64.fth of the system has it ---
\ rdtsc; shrd eax,edx,6; push ebx; mov ebx,eax   ( -- n ) rising
CODE TICKS 0F31 0FACD006 53 89C3 ;

\ --- sines and arc tangents, in doubles ---
CODE FPU-ON DBE3 ;
\ ( n -- sine tangent ) of a = n pi / 8192, rounded to a float
\ push ebx; fninit; fild [esp]; push pi/8192; fmul qword [esp]; fstp dword [esp];
\ fld dword [esp]; fsincos; fdivr st0,st1; fstp dword [esp]; mov dword [esp+4],65536.0;
\ fmul dword [esp+4]; fld dword [esp]; fmul dword [esp+4]; mov word [esp+4],0F7F;
\ fldcw [esp+4] (cut off); fistp dword [esp]; fistp dword [esp+8]; pop ebx; pop eax
CODE SIN-TAN
  53 DBE3 DB0424 68FB21393F 689759B954 DC0C24 D91C24 D90424 D9FB D8F9 D91C24
  C744240400008047 D84C2404 D90424 D84C2404 66C74424047F0F D96C2404 DB1C24 DB5C2408 5B 58 ;
\ ( n -- angle ) whose tangent is n/2048
\ push ebx; fninit; fild [esp]; push 2048; fild [esp]; fpatan; push 2pi; fdiv qword [esp];
\ fstp dword [esp]; fld dword [esp]; push 2^32; fmul dword [esp]; mov word [esp+8],0F7F;
\ fldcw [esp+8]; fistp qword [esp]; mov ebx,[esp]; add esp,20
CODE ARCTAN
  53 DBE3 DB0424 6800080000 DB0424 D9F3 68FB211940 689759B954 DC3424 D91C24 D90424
  680000804F D80C24 66C74424087F0F D96C2408 DF3C24 8B1C24 83C414 ;

\ --- bytes and pixels ---
\ movzx ebx,bl; imul eax,ebx,01010101; mov edx,ecx; pop ecx; pop ebx; push edi; add edi,ebx;
\ mov ebx,ecx; shr ecx,2; rep stosd; mov ecx,ebx; and ecx,3; rep stosb; pop edi; pop ebx;
\ jmp edx   ( a n c -- )
CODE FILL
  0FB6DB 69C301010101 89CA 59 5B 57 01DF 89CB C1E902 F3AB 89D9 83E103 F3AA 5F 5B FFE2 ;
\ ( from to n -- ) bytes, upwards; none if n is negative
\ mov eax,ecx; mov ecx,ebx; pop edx; pop ebx; test ecx,ecx; jle 1f; push esi; push edi;
\ lea esi,[edi+ebx]; add edi,edx; rep movsb; pop edi; pop esi; 1: pop ebx; jmp eax
CODE COPY 89C8 89D9 5A 5B 85C9 7E0B 56 57 8D341F 01D7 F3A4 5F 5E 5B FFE0 ;
\ ( pixels map y step to n -- ) down a column; pixel y>>10h, and y wraps after 80
\ push esi; push edi; push ebp; push ecx; mov esi,[esp+32]; add esi,edi; mov edx,[esp+28];
\ add edx,edi; add edi,[esp+16]; mov ebp,[esp+20]; mov ecx,[esp+24]; 1: mov eax,ecx;
\ shr eax,16; and eax,7F; movzx eax,byte [esi+eax]; mov al,[edx+eax]; mov [edi],al;
\ add edi,320; add ecx,ebp; dec ebx; jg 1b; pop ecx; pop ebp; pop edi; pop esi;
\ add esp,20; pop ebx
CODE DRAW-COLUMN
  56 57 55 51 8B742420 01FE 8B54241C 01FA 037C2410 8B6C2414 8B4C2418
  89C8 C1E810 83E07F 0FB60406 8A0402 8807 81C740010000 01E9 4B 7FE4
  59 5D 5F 5E 83C414 5B ;
\ ( flat map x y xstep ystep to n -- ) along a row; pixel (y>>10h & 3F) * 40 + (x>>10h & 3F)
\ push esi; push edi; push ebp; push ecx; push ebx; mov esi,[esp+44]; add esi,edi;
\ mov edx,[esp+40]; add edx,edi; add edi,[esp+20]; mov ecx,[esp+36]; mov ebp,[esp+32];
\ 1: mov eax,ebp; shr eax,10; and eax,FC0; mov ebx,ecx; shr ebx,16; and ebx,3F; or eax,ebx;
\ movzx eax,byte [esi+eax]; mov al,[edx+eax]; stosb; add ecx,[esp+28]; add ebp,[esp+24];
\ dec dword [esp]; jg 1b; pop ebx; pop ecx; pop ebp; pop edi; pop esi; add esp,28; pop ebx
CODE DRAW-SPAN
  56 57 55 51 53 8B74242C 01FE 8B542428 01FA 037C2414 8B4C2424 8B6C2420
  89E8 C1E80A 25C00F0000 89CB C1EB10 83E33F 09D8 0FB60406 8A0402 AA 034C241C 036C2418
  FF0C24 7FD7 5B 59 5D 5F 5E 83C41C 5B ;
\ ( map to n i FUZZ -- i' ) shadow: darkens what is there, taken from the row below (+) or above
\ push esi; push edi; push ecx; lea esi,[edi+ebx]; mov edx,[esp+24]; add edx,edi;
\ mov ebx,[esp+12]; mov ecx,[esp+16]; add edi,[esp+20]; 1: movzx eax,byte [esi+ebx]; neg eax;
\ add eax,'+'+1; imul eax,eax,320; movzx eax,byte [edi+eax]; mov al,[edx+eax]; mov [edi],al;
\ add edi,320; inc ebx; cmp ebx,50; jne 2f; xor ebx,ebx; 2: dec ecx; jg 1b; pop ecx; pop edi;
\ pop esi; add esp,16
CODE FUZZ-LOOP
  56 57 51 8D341F 8B542418 01FA 8B5C240C 8B4C2410 037C2414
  0FB6041E F7D8 83C02C 69C040010000 0FB60407 8A0402 8807 81C740010000
  43 83FB32 7502 31DB 49 7FD7 59 5F 5E 83C410 ;
\ ( from to n -- ) pixels down the screen as they are
\ push esi; push edi; mov esi,[esp+12]; add esi,edi; add edi,[esp+8]; 1: lodsb; mov [edi],al;
\ add edi,320; dec ebx; jg 1b; pop edi; pop esi; add esp,8; pop ebx
CODE DRAW-POST 56 57 8B74240C 01FE 037C2408 AC 8807 81C740010000 4B 7FF4 5F 5E 83C408 5B ;
\ ( a end c -- a' ) past the bytes c, at most to end
\ pop edx; pop eax; 1: cmp eax,edx; jae 2f; cmp [edi+eax],bl; jne 2f; inc eax; jmp 1b;
\ 2: mov ebx,eax
CODE SKIP 5A 58 39D0 7308 381C07 7503 40 EBF4 89C3 ;
NEW-PAGE

\ How many there are in a second, from the timer chip, which counts 1234DE a second.
\ If the computer under QEMU is busy a span only gets too long, so the shortest counts
: A-SPAN   ( -- hz )
  TICKS PIT BEGIN DUP PIT - FFFF AND DUP B000 < WHILE DROP REPEAT      ( ticks pit passed )
  NIP TICKS ROT - 1234DE UM* ROT UM/MOD NIP ;
: CLOCK-RATE ( -- hz ) -1 8 FOR A-SPAN 2DUP U< IF DROP ELSE NIP THEN NEXT ;
CLOCK-RATE CONSTANT HZ
