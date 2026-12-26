\ jsjs.fth: what the JavaScript engine needs from the VM in JavaScript, see JS.md. js64.fth and js86.fth have the same words.
\ J.f and J.i are one double and its two cells; J.F is all memory as doubles, for values, which lie on multiples of 8.
HEX  NATIVE-ON
100 BUFFER JCTX                    \ 0 countdown, 4 end of the JS stack, 8 EPOCH, C end of Forth's return stack, 40 slow words
: SLOW!   ( xt n -- ) 4 * JCTX + 40 + ! ;
CODE SETUP J.f = new Float64Array(1); J.i = new Int32Array(J.f.buffer); J.sp = 0; J.fp = 0;
  J.d = (lo, hi) => { J.i[0] = lo; J.i[1] = hi; return J.f[0]; };
  J.is = x => { if (x !== x) x = NaN; J.f[0] = x; } ;
SETUP
CODE LTICKS -- performance.now()*1000%4294967296 performance.now()*1000/4294967296 ;       \ TICKS in 64 bits
CODE JSP@ -- J.sp ;
CODE JSP! a -- { J.sp=a } ;
CODE FP@ -- J.fp ;
CODE FP! a -- { J.fp=a } ;
CODE CTX! a -- ;
CODE V@ a -- M[a>>2] M[a+4>>2] ;
CODE V! lo hi a -- { M[a>>2]=lo; M[a+4>>2]=hi; } ;
CODE >JS lo hi -- { M[J.sp>>2]=lo; M[J.sp+4>>2]=hi; J.sp+=8; } ;
CODE JS> -- M[J.sp>>2] M[J.sp+4>>2] { J.sp-=8; } ;
CODE F+ a b c d -- J.i[0] J.i[1] { J.is(J.d(a,b)+J.d(c,d)); } ;
CODE F- a b c d -- J.i[0] J.i[1] { J.is(J.d(a,b)-J.d(c,d)); } ;
CODE F* a b c d -- J.i[0] J.i[1] { J.is(J.d(a,b)*J.d(c,d)); } ;
CODE F/ a b c d -- J.i[0] J.i[1] { J.is(J.d(a,b)/J.d(c,d)); } ;
CODE FMOD a b c d -- J.i[0] J.i[1] { J.is(J.d(a,b)%J.d(c,d)); } ;
CODE F< a b c d -- -(J.d(a,b)<J.d(c,d)) ;
CODE F= a b c d -- -(J.d(a,b)===J.d(c,d)) ;
CODE FSQRT a b -- J.i[0] J.i[1] { J.is(Math.sqrt(J.d(a,b))); } ;
CODE FLOOR a b -- J.i[0] J.i[1] { J.is(Math.floor(J.d(a,b))); } ;
CODE FCEIL a b -- J.i[0] J.i[1] { J.is(Math.ceil(J.d(a,b))); } ;
CODE FTRUNC a b -- J.i[0] J.i[1] { J.is(Math.trunc(J.d(a,b))); } ;
CODE N>F a -- J.i[0] J.i[1] { J.is(a); } ;
CODE L>F a b -- J.i[0] J.i[1] { J.is(b*4294967296+(a>>>0)); } ;
CODE F>L a b -- J.i[0] J.i[1] { let x=Math.trunc(J.d(a,b)); if(x!==x)x=0;
  if(x>=2**63){J.i[0]=-1;J.i[1]=0x7FFFFFFF;} else if(x<-(2**63)){J.i[0]=0;J.i[1]=-0x80000000;}
  else { const h=Math.floor(x/4294967296); J.i[0]=x-h*4294967296|0; J.i[1]=h|0; } } ;
CODE F>32 a b -- J.i[0] { new Float32Array(J.f.buffer)[0]=J.d(a,b); } ;
CODE 32>F n -- J.i[0] J.i[1] { J.i[0]=n; J.is(new Float32Array(J.f.buffer)[0]); } ;
CODE VCOPY a b n -- { M.copyWithin(b>>2,a>>2,(a>>2)+2*n); } ;
CODE ARG-VALUES a n -- { for(let i=a>>2,e=i+2*n;i<e;i+=2){let tag=M[i+1]|0;M[J.sp>>2]=tag===-9?0:M[i];M[(J.sp>>2)+1]=tag===-9?-8:tag;J.sp+=8;} } ;
CODE VFILL lo hi a n -- { for(let i=a>>2,e=i+2*n;i<e;i+=2){M[i]=lo;M[i+1]=hi;} } ;
CODE U>F n -- J.i[0] J.i[1] { J.is(n>>>0); } ;
CODE F>U a b -- J.d(a,b)>>>0 ;
CODE F>N a b -- Math.max(-0x80000000,Math.min(0x7FFFFFFF,Math.trunc(J.d(a,b))||0)) ;
CODE F>INT const x=J.d(at(s),t); if (Object.is(x|0,x)) { put(s,x|0); t=-1; } else { s+=4; t=0; } ;
CODE BYTES a b n -- { B.copyWithin(b,a,a+n) } ;
CODE RP@ -- r ;                        \ as before, but one that the stitcher can paste
CODE RP+ n -- { r+=n; } ;
: JIN      ( -- ) -20 RP+ ;            \ JavaScript's own stack cannot be measured: each call of a script takes 32 bytes of ours,
: JOUT     ( -- ) 20 RP+ ;             \ that is where it ends
VARIABLE OLD-LO   VARIABLE OLD-SPAN  \ as in js86.fth
: IN-ROOM  ( from to -- ) DP-LO @ OLD-LO !  DP-SPAN @ OLD-SPAN !  OVER - DP-SPAN !  DP-LO ! ;
: OUT-ROOM ( -- ) OLD-LO @ DP-LO !  OLD-SPAN @ DP-SPAN ! ;

320 CONSTANT NEST#                 \ how deep source may be nested: the host's stack is what ends
: FP-ON ;
