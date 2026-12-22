\ js.fth: the machine code words of Doom in JavaScript, and its screen. x86.fth and arm64.fth have the same ones.
HEX
: NEW-PAGE ;
140 CONSTANT SCREENW                     \ bytes in a row of the picture, see draw.fth
\ --- arithmetic, 16.16 ---
CODE F*     a b -- Math.imul(a>>16,b)+Math.floor((a&65535)*b/65536) ;
\ the largest number, with the sign, on overflow
CODE F/     a b -- q { const q=Math.abs(a)>>>14>=Math.abs(b)?(a^b)<0?-2147483648:2147483647:a*65536/b } ;
CODE >>     a n -- a>>n ;
CODE S/     a b -- b&&a/b ;
CODE U/     a b -- b&&(a>>>0)/(b>>>0) ;
CODE *      a b -- Math.imul(a,b) ;
CODE W@     a -- D.getUint16(a,true) ;
CODE SW@    a -- D.getInt16(a,true) ;
CODE W!     n a -- { D.setInt16(a,n,true) } ;
\ --- sines and arc tangents, rounded to floats as x86.fth does ---
: FPU-ON ;
CODE SIN-TAN  n -- p q { const a = Math.fround(n * 3.141592657 / 8192), f = x => Math.max(-2147483648, Math.min(2147483647, Math.trunc(x))),
  p = f(Math.fround(Math.sin(a)) * 65536), q = f(Math.fround(Math.tan(a)) * 65536) } ;
CODE ARCTAN   n -- a { const a = Math.fround(Math.atan(n / 2048) / 6.283185314) * 4294967296 } ;
\ --- bytes and pixels ---
CODE FILL   a n c -- { B.fill(c,a,a+n) } ;
CODE COPY   from to n -- { for (; n-- > 0;) B[to++] = B[from++]; } ;
CODE DRAW-COLUMN  pixels map y step to n -- { do { B[to] = B[map + B[pixels + (y >> 16 & 127)]]; to += 320; y = y + step | 0; } while (--n > 0); } ;
CODE DRAW-SPAN  flat map x y dx dy to n -- { do { B[to++] = B[map + B[flat + (y >> 10 & 0xFC0 | x >> 16 & 63)]]; x = x + dx | 0; y = y + dy | 0; } while (--n > 0); } ;
CODE FUZZ-LOOP  map to n i fuzz -- i { do { B[to] = B[map + B[to + (44 - B[fuzz + i]) * 320]]; to += 320; if (++i === 50) i = 0; } while (--n > 0); } ;
CODE DRAW-POST  from to n -- { do { B[to] = B[from++]; to += 320; } while (--n > 0); } ;
CODE SKIP   a end c -- a { while (a>>>0 < end>>>0 && B[a] === c) a++; } ;

\ --- the screen: a picture of bytes, shown from a copy. Doom's were made for a 4:3 screen ---
: FIND-VGA ;   : KEEP-TEXT ;
A000000 CONSTANT SHOWN-PIC
: GRAPHICS ( -- ) SHOWN-PIC FA00 0 FILL  PAL COLOURS !  1 PBYTES !  140 STRIDE !  78 TALL !  C8 HEIGHT !  140 WIDTH !  SHOWN-PIC PIXELS ! ;
: TEXT-MODE ( -- ) 0 TALL !  0 PIXELS ! 0 COLOURS ! ;
CODE PAL!   from -- { for (let i = 0; i < 256; i++) put(0x10B400 + i * 4, B[from + i * 3] | B[from + i * 3 + 1] << 8 | B[from + i * 3 + 2] << 16 | 255 << 24); } ;
