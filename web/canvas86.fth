\ canvas86.fth: the few float words of canvas2d.fth, on an x86. All others are in canvaspl.fth. See canvas64.fth.
\ EBX top of stack, ESP rest, ECX must stay. Results are rounded to 53 bits and then to 24, which is the same as at once.
HEX
\ ( ~a ~b -- ~c )
\   push ebx; fld dword ptr [esp+4]; fadd dword ptr [esp]; fstp dword ptr [esp+4]; pop ebx; pop ebx
CODE ~+ 53D9442404D80424 D95C24045B5B ;
\   push ebx; fld dword ptr [esp+4]; fsub dword ptr [esp]; fstp dword ptr [esp+4]; pop ebx; pop ebx
CODE ~- 53D9442404D82424 D95C24045B5B ;
\   push ebx; fld dword ptr [esp+4]; fmul dword ptr [esp]; fstp dword ptr [esp+4]; pop ebx; pop ebx
CODE ~* 53D9442404D80C24 D95C24045B5B ;
\   push ebx; fld dword ptr [esp+4]; fdiv dword ptr [esp]; fstp dword ptr [esp+4]; pop ebx; pop ebx
CODE ~/ 53D9442404D83424 D95C24045B5B ;
\ ( ~a ~b -- f )
\   push ebx; fld dword ptr [esp]; fcomp dword ptr [esp+4]; fnstsw ax; sahf; pop ebx; pop ebx; seta bl; movzx ebx,bl; neg ebx
CODE ~< 53D90424D85C2404 DFE09E5B5B0F97C3 0FB6DBF7DB ;
\ ( ~a -- ~b )
\   push ebx; fld dword ptr [esp]; fsqrt; fstp dword ptr [esp]; pop ebx
CODE ~SQRT 53D90424D9FAD91C 245B ;
\ ( n -- ~a )
\   push ebx; fild dword ptr [esp]; fstp dword ptr [esp]; pop ebx
CODE N>~ 53DB0424D91C245B ;
\ ( ~a -- n ) the next integer below, if it fits
\   push ebx; fld dword ptr [esp]; push 0x67F; fldcw word ptr [esp]; fistp dword ptr [esp+4]; mov dword ptr [esp],0x27F; fldcw
\   word ptr [esp]; pop ebx; pop ebx
CODE ~>LOW 53D90424687F0600 00D92C24DB5C2404 C704247F020000D9 2C245B5B ;
: ~>N ( ~a -- n ) \ at most what fits, 0 for NaN
  DUP 7FFFFFFF AND  DUP 7F800000 > IF 2DROP 0 EXIT THEN  4F000000 < IF ~>LOW EXIT THEN  0< IF 80000000 ELSE 7FFFFFFF THEN ;
\ ( -- ) 53 bits, no traps
\   fninit; push 0x27F; fldcw word ptr [esp]; pop eax
CODE ~ON DBE3687F020000D9 2C2458 ;
: K-FAST ( -- ) ~ON ;
