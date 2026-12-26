\ js86.fth: what the JavaScript engine needs from an x86, see JS.md: values and doubles, these with the x87. The rest is
\ in Forth, jsops.fth. EBX top of stack, ESP rest, EDI base, ECX must stay.
\ TWO: pop eax; push ebx; push eax; fld qword ptr [esp]; add esp,8; pop edx; pop eax; push edx; push eax   (st0 is the second, [esp] the first)
\ ONE: pop eax; push ebx; push eax; fld qword ptr [esp]   GIVE: fstp qword ptr [esp]; pop eax; pop ebx; push eax
HEX  NATIVE-ON
100 BUFFER JCTX                    \ 0 countdown, 4 end of the JS stack, 8 EPOCH, C end of Forth's return stack, 40 slow words
: SLOW!   ( xt n -- ) 4 * JCTX + 40 + ! ;
VARIABLE J-SP   VARIABLE J-FP
: JSP@ J-SP @ ;  : JSP! J-SP ! ;  : FP@ J-FP @ ;  : FP! J-FP ! ;
\ ( a -- ) 53 bits, no traps: fninit; push 0x27F; fldcw [esp]; pop eax; pop ebx
CODE CTX! DBE3687F020000D9 2C24585B ;
\ ( a -- v ): push [edi+ebx]; mov ebx,[edi+ebx+4]
CODE V@ FF341F8B5C1F04 ;
\ ( v a -- ): pop eax; pop edx; mov [edi+ebx],edx; mov [edi+ebx+4],eax; pop ebx
CODE V! 585A89141F89441F 045B ;
: >JS     ( v -- ) J-SP @ V!  8 J-SP +! ;
: JS>     ( -- v ) -8 J-SP +!  J-SP @ V@ ;
\ ( d d -- d ): TWO; fadd qword ptr [esp]; GIVE
CODE F+ 585350DD042483C4 085A585250DC0424 DD1C24585B50 ;
\ TWO; fsubr qword ptr [esp]; GIVE
CODE F- 585350DD042483C4 085A585250DC2C24 DD1C24585B50 ;
\ TWO; fmul qword ptr [esp]; GIVE
CODE F* 585350DD042483C4 085A585250DC0C24 DD1C24585B50 ;
\ TWO; fdivr qword ptr [esp]; GIVE
CODE F/ 585350DD042483C4 085A585250DC3C24 DD1C24585B50 ;
\ ( d d -- f ): TWO; fcomp qword ptr [esp]; fnstsw ax; sahf; pop eax; pop edx; seta bl; movzx ebx,bl; neg ebx
CODE F< 585350DD042483C4 085A585250DC1C24 DFE09E585A0F97C3 0FB6DBF7DB ;
\ ( d d -- f ): TWO; fcomp qword ptr [esp]; fnstsw ax; sahf; pop eax; pop edx; setnp al; sete bl; and bl,al; movzx
\   ebx,bl; neg ebx
CODE F= 585350DD042483C4 085A585250DC1C24 DFE09E585A0F9BC0 0F94C320C30FB6DB F7DB ;
\ ( d -- d ): ONE; fsqrt; GIVE
CODE FSQRT 585350DD0424D9FA DD1C24585B50 ;
\ RND cw: push cw; fldcw [esp]; frndint; mov dword ptr [esp],0x27F; fldcw [esp]; pop eax
\ ONE; RND 0x67F; GIVE
CODE FLOOR 585350DD0424687F 060000D92C24D9FC C704247F020000D9 2C2458DD1C24585B 50 ;
\ ONE; RND 0xA7F; GIVE
CODE FCEIL 585350DD0424687F 0A0000D92C24D9FC C704247F020000D9 2C2458DD1C24585B 50 ;
\ ONE; RND 0xE7F; GIVE
CODE FTRUNC 585350DD0424687F 0E0000D92C24D9FC C704247F020000D9 2C2458DD1C24585B 50 ;
\ ( n -- d ): push ebx; push ebx; fild dword ptr [esp]; GIVE
CODE N>F 5353DB0424DD1C24 585B50 ;
\ ( lo hi -- d ) 64 bits: pop eax; push ebx; push eax; fild qword ptr [esp]; GIVE
CODE L>F 585350DF2C24DD1C 24585B50 ;
\ ( d -- lo hi ) cut off; if it does not fit 0 80000000: ONE; fisttp qword ptr [esp]; pop eax; pop ebx; push eax
CODE F>L 585350DD0424DD0C 24585B50 ;
\ ( d -- bits of a float ): ONE; fstp dword ptr [esp]; pop ebx; pop eax
CODE F>32 585350DD0424D91C 245B58 ;
\ ( bits -- d ): push ebx; push ebx; fld dword ptr [esp]; GIVE
CODE 32>RAW 5353D90424DD1C24 585B50 ;
: 32>F    ( bits -- d ) DUP 7FFFFFFF AND 7F800000 > IF DROP 0 7FF80000 ELSE 32>RAW THEN ;   \ any NaN becomes the usual one
\ ( d d -- d ) the sign of the first: TWO; fld qword ptr [esp]; 1: fprem; fnstsw ax; sahf; jp 1b; fstp st(1); GIVE
CODE FMOD 585350DD042483C4 085A585250DD0424 D9F8DFE09E7AF9DD D9DD1C24585B50 ;
\ ( from to n -- ) n values, upwards: pop edx; pop eax; push esi; push ecx; lea ecx,[ebx+ebx]; push edi; lea
\   esi,[edi+eax]; add edi,edx; rep movsd; pop edi; pop ecx; pop esi; pop ebx
CODE VCOPY 5A5856518D0C1B57 8D340701D7F3A55F 595E5B ;
: ARG-VALUES ( source n -- ) FOR DUP V@ DUP -9 = IF 2DROP 0 -8 THEN >JS 8 + NEXT DROP ;
\ ( v a n -- ) n values v: push esi; push ecx; mov ecx,ebx; mov edx,[esp+8]; add edx,edi; mov eax,[esp+16]; mov
\   esi,[esp+12]; test ecx,ecx; jz 2f; 1: mov [edx],eax; mov [edx+4],esi; add edx,8; dec ecx; jnz 1b; 2: pop ecx; pop
\   esi; add esp,12; pop ebx
CODE VFILL 565189D98B542408 01FA8B4424108B74 240C85C9740B8902 89720483C2084975 F5595E83C40C5B ;
\ ( -- n ): rdtsc; shrd eax,edx,6; push ebx; mov ebx,eax
CODE TICKS 0F310FACD0065389 C3 ;
\ ( -- lo hi ) the same in 64 bits: rdtsc; shrd eax,edx,6; shr edx,6; push ebx; push eax; mov ebx,edx
CODE LTICKS 0F310FACD006C1EA 06535089D3 ;
VARIABLE HZ-IS
: HZ      ( -- n ) HZ-IS @ ;
TICKS A MS TICKS SWAP - 64 * HZ-IS !

\ --- these are short enough in Forth ---
: U>F     ( u -- d ) 0 L>F ;
: F>U     ( d -- u ) F>L DROP ;
: F>INT   ( d -- n -1 | 0 ) \ if it is a 32-bit integer, and not -0
  2DUP F>L DROP >R  R@ N>F  ROT = >R = R> AND  R> SWAP DUP 0= IF NIP THEN ;
: F>N     ( d -- n ) \ cut off, and at most what fits. Too large for F>L (Infinity) gives 80000000 there, so the
  DUP >R F>L OVER 0< OVER = IF DROP R> DROP ELSE 2DROP R> 0< IF 80000000 ELSE 7FFFFFFF THEN THEN ;   \ sign is the double's
\ ( from to n -- ) n bytes, upwards: pop edx; pop eax; push esi; push ecx; mov ecx,ebx; lea esi,[edi+eax]; push edi;
\   lea edi,[edi+edx]; cld; rep movsb; pop edi; pop ecx; pop esi; pop ebx
CODE BYTES 5A58565189D98D34 07578D3C17FCF3A4 5F595E5B ;
\ --- code goes to another place than the dictionary: room.fth has to know ---
VARIABLE OLD-LO   VARIABLE OLD-SPAN
: IN-ROOM  ( from to -- ) DP-LO @ OLD-LO !  DP-SPAN @ OLD-SPAN !  OVER - DP-SPAN !  DP-LO ! ;
: OUT-ROOM ( -- ) OLD-LO @ DP-LO !  OLD-SPAN @ DP-SPAN ! ;
: JIN ;   : JOUT ;                    \ jsjs.fth measures its own stack with these
7D0 CONSTANT NEST#                 \ how deep source may be nested
: FP-ON ;

