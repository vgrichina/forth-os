\ js64.fth: the fast words of the JavaScript engine for ARM64, see JS.md. js86.fth and jsjs.fth have the same words.
\ X26 end of the JS stack, X28 frame, X29 JCTX: counters and the slow words. A value is one X register: hi says what
\ it is, -1 integer -2 object -3 string; `cmn w,#n` asks for -n. A word that cannot do it leaves all as it was and jumps to
\ its slow word, SLOW n: ldr w17,[x29,#64+4*n]; add x17,x20,x17; br x17. The slow word returns to our caller.
\ NUM x,d: the number in x as a double, or on to 9: lsr x9,x,#32; cmn w9,#1; b.eq 7f; cmn w9,#16; b.hs 9f; fmov d,x; b 8f;
\ 7: scvtf d,w; 8:   POPV22: ldr w22,[x23],#4   PUSH22: str w22,[x23,#-4]!
HEX  NATIVE-ON
100 BUFFER JCTX                    \ 0 countdown, 4 end of the JS stack, 8 EPOCH, C end of Forth's return stack, 40 slow words
: SLOW!   ( xt n -- ) 4 * JCTX + 40 + SWAP 4 + SWAP ! ;

\ --- registers ---
\ ( -- a ): str w22,[x23,#-4]!; sub w22,w26,w20
CODE JSP@ B81FCEF6 4B140356 ;
\ ( a -- ): add x26,x20,x22; ldr w22,[x23],#4
CODE JSP! 8B16029A B84046F6 ;
\ ( -- lo hi ) TICKS in 64 bits: str w22,[x23,#-4]!; mrs x0,cntvct_el0; str w0,[x23,#-4]!; lsr x22,x0,#32
CODE LTICKS B81FCEF6 D53BE040 B81FCEE0 D360FC16 ;
\ ( -- a ): str w22,[x23,#-4]!; sub w22,w28,w20
CODE FP@ B81FCEF6 4B140396 ;
\ ( a -- ): add x28,x20,x22; ldr w22,[x23],#4
CODE FP! 8B16029C B84046F6 ;
\ ( a -- ) and the usual rounding: add x29,x20,x22; ldr w22,[x23],#4; msr fpcr,xzr
CODE CTX! 8B16029D B84046F6 D51B441F ;
\ lets this core count with doubles; only outside of forth/inside.fth, which has done it: mov x0,#0x300000; msr
\   cpacr_el1,x0; isb
CODE FP-ON D2A00600 D5181040 D5033FDF ;
\ --- values ---
\ ( a -- v ): add x0,x20,x22; ldp w1,w22,[x0]; str w1,[x23,#-4]!
CODE V@ 8B160280 29405801 B81FCEE1 ;
\ ( v a -- ): add x0,x20,x22; ldp w1,w2,[x23],#8; stp w2,w1,[x0]; ldr w22,[x23],#4
CODE V! 8B160280 28C10AE1 29000402 B84046F6 ;
\ ( v -- ): ldr w0,[x23],#4; stp w0,w22,[x26],#8; ldr w22,[x23],#4
CODE >JS B84046E0 28815B40 B84046F6 ;
\ ( -- v ): str w22,[x23,#-4]!; ldp w0,w22,[x26,#-8]!; str w0,[x23,#-4]!
CODE JS> B81FCEF6 29FF5B40 B81FCEE0 ;
\ ( from to n -- ) n values, upwards: ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; 1: cbz w22,2f; ldr x2,[x0],#8;
\   str x2,[x1],#8; sub w22,w22,#1; b 1b; 2: ldr w22,[x23],#4
CODE VCOPY 28C102E1 8B000280 8B010281 340000B6 F8408402 F8008422 510006D6 17FFFFFC B84046F6 ;
\ ( v a n -- ) n values v: ldp w1,w3,[x23],#8; ldr w2,[x23],#4; orr x2,x2,x3,lsl #32; add x1,x20,x1; 1: cbz w22,2f;
\   str x2,[x1],#8; sub w22,w22,#1; b 1b; 2: ldr w22,[x23],#4
CODE VFILL 28C10EE1 B84046E2 AA038042 8B010281 34000096 F8008422 510006D6 17FFFFFD B84046F6 ;
\ --- doubles on Forth's stack ---
\ TWO: ldp w0,w1,[x23],#8; ldr w2,[x23]; orr x0,x0,x22,lsl #32; orr x2,x2,x1,lsl #32; fmov d1,x0; fmov d0,x2   ONE: the same for d0
\ GIVE: fmov x0,d0; str w0,[x23]; lsr x22,x0,#32
\ ( d d -- d ): TWO; fadd d0,d0,d1; GIVE
CODE F+ 28C106E0 B94002E2 AA168000 AA018042 9E670001 9E670040 1E612800 9E660000 B90002E0 D360FC16 ;
\ TWO; fsub d0,d0,d1; GIVE
CODE F- 28C106E0 B94002E2 AA168000 AA018042 9E670001 9E670040 1E613800 9E660000 B90002E0 D360FC16 ;
\ TWO; fmul d0,d0,d1; GIVE
CODE F* 28C106E0 B94002E2 AA168000 AA018042 9E670001 9E670040 1E610800 9E660000 B90002E0 D360FC16 ;
\ TWO; fdiv d0,d0,d1; GIVE
CODE F/ 28C106E0 B94002E2 AA168000 AA018042 9E670001 9E670040 1E611800 9E660000 B90002E0 D360FC16 ;
\ ( d d -- f ): TWO; add x23,x23,#4; fcmp d0,d1; csetm w22,mi
CODE F< 28C106E0 B94002E2 AA168000 AA018042 9E670001 9E670040 910012F7 1E612000 5A9F53F6 ;
\ ( d d -- f ): TWO; add x23,x23,#4; fcmp d0,d1; csetm w22,eq
CODE F= 28C106E0 B94002E2 AA168000 AA018042 9E670001 9E670040 910012F7 1E612000 5A9F13F6 ;
\ ( d -- d ): ONE; fsqrt d0,d0; GIVE
CODE FSQRT B94002E0 AA168000 9E670000 1E61C000 9E660000 B90002E0 D360FC16 ;
\ ONE; frintm d0,d0; GIVE
CODE FLOOR B94002E0 AA168000 9E670000 1E654000 9E660000 B90002E0 D360FC16 ;
\ ONE; frintp d0,d0; GIVE
CODE FCEIL B94002E0 AA168000 9E670000 1E64C000 9E660000 B90002E0 D360FC16 ;
\ ONE; frintz d0,d0; GIVE
CODE FTRUNC B94002E0 AA168000 9E670000 1E65C000 9E660000 B90002E0 D360FC16 ;
\ ( n -- d ): scvtf d0,w22; sub x23,x23,#4; GIVE
CODE N>F 1E6202C0 D10012F7 9E660000 B90002E0 D360FC16 ;
\ ( u -- d ): ucvtf d0,w22; sub x23,x23,#4; GIVE
CODE U>F 1E6302C0 D10012F7 9E660000 B90002E0 D360FC16 ;
\ ( d -- n ) cut off, and at most what fits: ONE; add x23,x23,#4; fcvtzs w22,d0
CODE F>N B94002E0 AA168000 9E670000 910012F7 1E780016 ;
\ ( d -- u ): ONE; add x23,x23,#4; fcvtzu w22,d0
CODE F>U B94002E0 AA168000 9E670000 910012F7 1E790016 ;
\ ( d -- n -1 | 0 ) if it is a 32-bit integer, and not -0: ONE; fcvtzs w1,d0; scvtf d1,w1; fmov x2,d1; cmp x2,x0;
\   csetm w22,eq; str w1,[x23]; b.eq 1f; add x23,x23,#4; 1:
CODE F>INT B94002E0 AA168000 9E670000 1E780001 1E620021 9E660022 EB00005F 5A9F13F6 B90002E1 54000040 910012F7 ;
\ ( d -- bits of a float ): ONE; add x23,x23,#4; fcvt s0,d0; fmov w22,s0
CODE F>32 B94002E0 AA168000 9E670000 910012F7 1E624000 1E260016 ;
\ ( bits -- d ) any NaN becomes the usual one: fmov s0,w22; fcvt d0,s0; fcmp d0,d0; b.vc 1f; mov
\   x0,#0x7ff8000000000000; fmov d0,x0; 1: sub x23,x23,#4; GIVE
CODE 32>F 1E2702C0 1E22C000 1E602000 54000067 D2EFFF00 9E670000 D10012F7 9E660000 B90002E0 D360FC16 ;
\ ( d d -- d ) as % does: the sign of the first. x - trunc(x/y)*y without rounding, until it is less than y: TWO; fabs
\   d1,d1; fabs d2,d0; fmov d6,d0; fsub d3,d2,d2; fcmp d3,#0.0; b.ne 4f; fcmp d1,#0.0; b.eq 4f; b.vs 4f; 1: fcmp
\   d2,d1; b.lt 3f; fdiv d3,d2,d1; frintz d3,d3; 2: fmsub d4,d3,d1,d2; fcmp d4,#0.0; b.ge 5f; fmov x0,d3; sub
\   x0,x0,#1; fmov d3,x0; frintz d3,d3; b 2b; 5: fmov d2,d4; b 1b; 4: fdiv d2,d3,d3; b 6f; 3: fmov x0,d6; fmov x1,d2;
\   and x0,x0,#0x8000000000000000; orr x1,x1,x0; fmov d2,x1; 6: fmov d0,d2; GIVE
CODE FMOD 28C106E0 B94002E2 AA168000 AA018042 9E670001 9E670040 1E60C021 1E60C002 1E604006 1E623843 1E602068 54000241
  1E602028 54000200 540001E6 1E612040 540001EB 1E611843 1E65C063 1F418864 1E602088 540000CA 9E660060 D1000400 9E670003
  1E65C063 17FFFFF9 1E604082 17FFFFF3 1E631862 14000006 9E6600C0 9E660041 92410000 AA000021 9E670022 1E604040 9E660000
  B90002E0 D360FC16 ;
\ --- the JS stack: what the code of a function is made of ---
\ ( n -- ) push local n: ldr x0,[x28,x22,lsl #3]; str x0,[x26],#8; ldr w22,[x23],#4
CODE LOCAL@ F8767B80 F8008740 B84046F6 ;
\ ldr x0,[x28]; HOLE 1; str x0,[x26],#8
#PIECE LOCAL@ F9400380 00000001 F8008740 ;
\ ( n -- ) pop into it: ldr x0,[x26,#-8]!; str x0,[x28,x22,lsl #3]; ldr w22,[x23],#4
CODE LOCAL! F85F8F40 F8367B80 B84046F6 ;
\ ldr x0,[x26,#-8]!; str x0,[x28]; HOLE 1
#PIECE LOCAL! F85F8F40 F9000380 00000001 ;
\ ( n -- ) and leave it: ldr x0,[x26,#-8]; str x0,[x28,x22,lsl #3]; ldr w22,[x23],#4
CODE LOCAL= F85F8340 F8367B80 B84046F6 ;
\ ldr x0,[x26,#-8]; str x0,[x28]; HOLE 1
#PIECE LOCAL= F85F8340 F9000380 00000001 ;
\ ( n -- ) push an integer: orr x0,x22,#0xffffffff00000000; str x0,[x26],#8; ldr w22,[x23],#4
CODE JINT B2607EC0 F8008740 B84046F6 ;
\ mov x0,#0xffffffff00000000; add x0,x0,#0; HOLE 1; str x0,[x26],#8
#PIECE JINT B2607FE0 91000000 00000001 F8008740 ;
\ ( a -- ) push the value there: ldr x0,[x20,x22]; str x0,[x26],#8; ldr w22,[x23],#4
CODE JCONST F8766A80 F8008740 B84046F6 ;
\ .long 0x90000001; HOLE 2; add x1,x1,#0; HOLE 3; ldr x0,[x1]; str x0,[x26],#8
#PIECE JCONST 90000001 00000002 91000021 00000003 F9400020 F8008740 ;
\ push undefined: mov x0,#~0x800000000; add x0,x0,#1; str x0,[x26],#8
CODE JUNDEF 92C00100 91000400 F8008740 ;
\ sub x26,x26,#8
CODE JDROP D100235A ;
\ ldr x0,[x26,#-8]; str x0,[x26],#8
CODE JDUP F85F8340 F8008740 ;
\ ldr x0,[x26,#-16]; str x0,[x26],#8
CODE JOVER F85F0340 F8008740 ;
\ ldp x0,x1,[x26,#-16]; stp x0,x1,[x26],#16
CODE J2DUP A97F0740 A8810740 ;
\ ldp x0,x1,[x26,#-16]; stp x1,x0,[x26,#-16]
CODE JSWAP A97F0740 A93F0341 ;
\ ldr x0,[x26,#-8]!; str x0,[x26,#-8]
CODE JNIP F85F8F40 F81F8340 ;
\ ( a b c -- b c a ): ldp x0,x1,[x26,#-24]; ldr x2,[x26,#-8]; stp x1,x2,[x26,#-24]; str x0,[x26,#-8]
CODE JROT A97E8740 F85F8342 A93E8B41 F81F8340 ;
\ ( a b c -- c a b ): ldp x0,x1,[x26,#-24]; ldr x2,[x26,#-8]; stp x2,x0,[x26,#-24]; str x1,[x26,#-8]
CODE JUNROT A97E8740 F85F8342 A93E8342 F81F8341 ;
\ ( d -- lo hi ) cut off, 64 bits, at most what fits: ONE; fcvtzs x0,d0; str w0,[x23]; lsr x22,x0,#32
CODE F>L B94002E0 AA168000 9E670000 9E780000 B90002E0 D360FC16 ;
\ ( lo hi -- d ): ldr w0,[x23]; orr x0,x0,x22,lsl #32; scvtf d0,x0; GIVE
CODE L>F B94002E0 AA168000 9E620000 9E660000 B90002E0 D360FC16 ;
\ --- arithmetic: two integers, else two numbers, else the slow word ---
\ BOTH: ldp x0,x1,[x26,#-16]; and x2,x0,x1; lsr x2,x2,#32; cmn w2,#1; b.ne 1f
\ INT: orr x2,x2,#ffffffff00000000; str x2,[x26,#-16]; sub x26,x26,#8; ret   DBL: str d0,[x26,#-16]; sub x26,x26,#8; ret
\ BOTH; adds w2,w0,w1; b.vs 1f; INT; 1: NUM x0,w0,d0; NUM x1,w1,d1; fadd d0,d0,d1; DBL; 9: SLOW 0
CODE J+ A97F0740 8A010002 D360FC42 3100045F 540000E1 2B010002 540000A6 B2607C42 F81F0342 D100235A D65F03C0 D360FC09
  3100053F 540000A0 3100413F 54000202 9E670000 14000002 1E620000 D360FC29 3100053F 540000A0 3100413F 54000102 9E670021
  14000002 1E620021 1E612800 FC1F0340 D100235A D65F03C0 B94043B1 8B110291 D61F0220 ;
\ BOTH; subs w2,w0,w1; b.vs 1f; INT; 1: NUM x0,w0,d0; NUM x1,w1,d1; fsub d0,d0,d1; DBL; 9: SLOW 1
CODE J- A97F0740 8A010002 D360FC42 3100045F 540000E1 6B010002 540000A6 B2607C42 F81F0342 D100235A D65F03C0 D360FC09
  3100053F 540000A0 3100413F 54000202 9E670000 14000002 1E620000 D360FC29 3100053F 540000A0 3100413F 54000102 9E670021
  14000002 1E620021 1E613800 FC1F0340 D100235A D65F03C0 B94047B1 8B110291 D61F0220 ;
\ -0 is a double, so 0 goes that way: BOTH; smull x2,w0,w1; cmp x2,w2,sxtw; b.ne 1f; cbz w2,1f; mov w2,w2; INT; 1: NUM
\   x0,w0,d0; NUM x1,w1,d1; fmul d0,d0,d1; DBL; 9: SLOW 2
CODE J* A97F0740 8A010002 D360FC42 3100045F 54000141 9B217C02 EB22C05F 540000E1 340000C2 2A0203E2 B2607C42 F81F0342
  D100235A D65F03C0 D360FC09 3100053F 540000A0 3100413F 54000202 9E670000 14000002 1E620000 D360FC29 3100053F 540000A0
  3100413F 54000102 9E670021 14000002 1E620021 1E610800 FC1F0340 D100235A D65F03C0 B9404BB1 8B110291 D61F0220 ;
\ an integer if it comes out even: BOTH; cbz w1,1f; sdiv w2,w0,w1; msub w3,w2,w1,w0; cbnz w3,1f; cbz w0,1f; cmn w1,#1;
\   b.eq 1f; INT; 1: NUM x0,w0,d0; NUM x1,w1,d1; fdiv d0,d0,d1; DBL; 9: SLOW 3
CODE J/ A97F0740 8A010002 D360FC42 3100045F 54000181 34000161 1AC10C02 1B018043 35000103 340000E0 3100043F 540000A0
  B2607C42 F81F0342 D100235A D65F03C0 D360FC09 3100053F 540000A0 3100413F 54000202 9E670000 14000002 1E620000 D360FC29
  3100053F 540000A0 3100413F 54000102 9E670021 14000002 1E620021 1E611800 FC1F0340 D100235A D65F03C0 B9404FB1 8B110291
  D61F0220 ;
\ only integers from 0 on, by more than 0: BOTH; tbnz w0,#31,1f; cmp w1,#0; b.le 1f; udiv w2,w0,w1; msub w2,w2,w1,w0;
\   INT; 1: SLOW 4
CODE J% A97F0740 8A010002 D360FC42 3100045F 54000141 37F80120 7100003F 540000ED 1AC10802 1B018042 B2607C42 F81F0342
  D100235A D65F03C0 B94053B1 8B110291 D61F0220 ;
\ BITS x,w: as a 32-bit integer, doubles too, up to 2^63
\ BITS x,w: lsr x9,x,#32; cmn w9,#1; b.eq 7f; cmn w9,#16; b.hs 9f; fmov d0,x; fcvtzs x,d0; cmp x,#1; ccmn x,#1,#0,vc; b.vs 9f; 7:
\ ldp x0,x1,[x26,#-16]; BITS x0,w0; BITS x1,w1; and w2,w0,w1; INT; 9: SLOW 5
CODE J& A97F0740 D360FC09 3100053F 54000100 3100413F 540002A2 9E670000 9E780000 F100041F BA417800 54000206 D360FC29
  3100053F 54000100 3100413F 54000162 9E670020 9E780001 F100043F BA417820 540000C6 0A010002 B2607C42 F81F0342 D100235A
  D65F03C0 B94057B1 8B110291 D61F0220 ;
\ ldp x0,x1,[x26,#-16]; BITS x0,w0; BITS x1,w1; orr w2,w0,w1; INT; 9: SLOW 6
CODE J| A97F0740 D360FC09 3100053F 54000100 3100413F 540002A2 9E670000 9E780000 F100041F BA417800 54000206 D360FC29
  3100053F 54000100 3100413F 54000162 9E670020 9E780001 F100043F BA417820 540000C6 2A010002 B2607C42 F81F0342 D100235A
  D65F03C0 B9405BB1 8B110291 D61F0220 ;
\ ldp x0,x1,[x26,#-16]; BITS x0,w0; BITS x1,w1; eor w2,w0,w1; INT; 9: SLOW 7
CODE J^ A97F0740 D360FC09 3100053F 54000100 3100413F 540002A2 9E670000 9E780000 F100041F BA417800 54000206 D360FC29
  3100053F 54000100 3100413F 54000162 9E670020 9E780001 F100043F BA417820 540000C6 4A010002 B2607C42 F81F0342 D100235A
  D65F03C0 B9405FB1 8B110291 D61F0220 ;
\ ldp x0,x1,[x26,#-16]; BITS x0,w0; BITS x1,w1; lsl w2,w0,w1; INT; 9: SLOW 8
CODE J<< A97F0740 D360FC09 3100053F 54000100 3100413F 540002A2 9E670000 9E780000 F100041F BA417800 54000206 D360FC29
  3100053F 54000100 3100413F 54000162 9E670020 9E780001 F100043F BA417820 540000C6 1AC12002 B2607C42 F81F0342 D100235A
  D65F03C0 B94063B1 8B110291 D61F0220 ;
\ ldp x0,x1,[x26,#-16]; BITS x0,w0; BITS x1,w1; asr w2,w0,w1; INT; 9: SLOW 9
CODE J>> A97F0740 D360FC09 3100053F 54000100 3100413F 540002A2 9E670000 9E780000 F100041F BA417800 54000206 D360FC29
  3100053F 54000100 3100413F 54000162 9E670020 9E780001 F100043F BA417820 540000C6 1AC12802 B2607C42 F81F0342 D100235A
  D65F03C0 B94067B1 8B110291 D61F0220 ;
\ 2^31 and more is a double: ldp x0,x1,[x26,#-16]; BITS x0,w0; BITS x1,w1; lsr w2,w0,w1; tbnz w2,#31,1f; INT; 1: ucvtf
\   d0,w2; DBL; 9: SLOW 10
CODE J>>> A97F0740 D360FC09 3100053F 54000100 3100413F 54000342 9E670000 9E780000 F100041F BA417800 540002A6 D360FC29
  3100053F 54000100 3100413F 54000202 9E670020 9E780001 F100043F BA417820 54000166 1AC12402 37F800A2 B2607C42 F81F0342
  D100235A D65F03C0 1E630040 FC1F0340 D100235A D65F03C0 B9406BB1 8B110291 D61F0220 ;
\ add 1 to a number: ldr x0,[x26,#-8]; lsr x2,x0,#32; cmn w2,#1; b.ne 1f; adds w2,w0,#1; b.vs 1f; orr
\   x2,x2,#0xffffffff00000000; str x2,[x26,#-8]; ret; 1: SLOW 11
CODE J++ F85F8340 D360FC02 3100045F 540000C1 31000402 54000086 B2607C42 F81F8342 D65F03C0 B9406FB1 8B110291 D61F0220 ;
\ take 1 away: ldr x0,[x26,#-8]; lsr x2,x0,#32; cmn w2,#1; b.ne 1f; subs w2,w0,#1; b.vs 1f; orr
\   x2,x2,#0xffffffff00000000; str x2,[x26,#-8]; ret; 1: SLOW 12
CODE J-- F85F8340 D360FC02 3100045F 540000C1 71000402 54000086 B2607C42 F81F8342 D65F03C0 B94073B1 8B110291 D61F0220 ;
\ --- comparisons leave a flag on Forth's stack. a < b is asked as b > a, so that NaN gives false ---
\ PUSHF: str w22,[x23,#-4]!; sub x26,x26,#16
\ ( -- f ): BOTH; cmp w1,w0; b 2f; 1: NUM x0,w0,d0; NUM x1,w1,d1; fcmp d1,d0; 2: PUSHF; csetm w22,gt; ret; 9: SLOW 13
CODE J< A97F0740 8A010002 D360FC42 3100045F 54000061 6B00003F 14000012 D360FC09 3100053F 540000A0 3100413F 54000222
  9E670000 14000002 1E620000 D360FC29 3100053F 540000A0 3100413F 54000122 9E670021 14000002 1E620021 1E602020 B81FCEF6
  D100435A 5A9FD3F6 D65F03C0 B94077B1 8B110291 D61F0220 ;
\ ( -- f ): BOTH; cmp w0,w1; b 2f; 1: NUM x0,w0,d0; NUM x1,w1,d1; fcmp d0,d1; 2: PUSHF; csetm w22,gt; ret; 9: SLOW 14
CODE J> A97F0740 8A010002 D360FC42 3100045F 54000061 6B01001F 14000012 D360FC09 3100053F 540000A0 3100413F 54000222
  9E670000 14000002 1E620000 D360FC29 3100053F 540000A0 3100413F 54000122 9E670021 14000002 1E620021 1E612000 B81FCEF6
  D100435A 5A9FD3F6 D65F03C0 B9407BB1 8B110291 D61F0220 ;
\ ( -- f ): BOTH; cmp w1,w0; b 2f; 1: NUM x0,w0,d0; NUM x1,w1,d1; fcmp d1,d0; 2: PUSHF; csetm w22,ge; ret; 9: SLOW 15
CODE J<= A97F0740 8A010002 D360FC42 3100045F 54000061 6B00003F 14000012 D360FC09 3100053F 540000A0 3100413F 54000222
  9E670000 14000002 1E620000 D360FC29 3100053F 540000A0 3100413F 54000122 9E670021 14000002 1E620021 1E602020 B81FCEF6
  D100435A 5A9FB3F6 D65F03C0 B9407FB1 8B110291 D61F0220 ;
\ ( -- f ): BOTH; cmp w0,w1; b 2f; 1: NUM x0,w0,d0; NUM x1,w1,d1; fcmp d0,d1; 2: PUSHF; csetm w22,ge; ret; 9: SLOW 16
CODE J>= A97F0740 8A010002 D360FC42 3100045F 54000061 6B01001F 14000012 D360FC09 3100053F 540000A0 3100413F 54000222
  9E670000 14000002 1E620000 D360FC29 3100053F 540000A0 3100413F 54000122 9E670021 14000002 1E620021 1E612000 B81FCEF6
  D100435A 5A9FB3F6 D65F03C0 B94083B1 8B110291 D61F0220 ;
\ ( -- f ): BOTH; cmp w0,w1; b 2f; 1: NUM x0,w0,d0; NUM x1,w1,d1; fcmp d0,d1; 2: PUSHF; csetm w22,eq; ret; 9: SLOW 17
CODE J=== A97F0740 8A010002 D360FC42 3100045F 54000061 6B01001F 14000012 D360FC09 3100053F 540000A0 3100413F 54000222
  9E670000 14000002 1E620000 D360FC29 3100053F 540000A0 3100413F 54000122 9E670021 14000002 1E620021 1E612000 B81FCEF6
  D100435A 5A9F13F6 D65F03C0 B94087B1 8B110291 D61F0220 ;
\ ( -- f ): BOTH; cmp w0,w1; b 2f; 1: NUM x0,w0,d0; NUM x1,w1,d1; fcmp d0,d1; 2: PUSHF; csetm w22,eq; ret; 9: SLOW 18
CODE J== A97F0740 8A010002 D360FC42 3100045F 54000061 6B01001F 14000012 D360FC09 3100053F 540000A0 3100413F 54000222
  9E670000 14000002 1E620000 D360FC29 3100053F 540000A0 3100413F 54000122 9E670021 14000002 1E620021 1E612000 B81FCEF6
  D100435A 5A9F13F6 D65F03C0 B9408BB1 8B110291 D61F0220 ;
\ ( -- f ) is it true? Integers and booleans here: ldr x0,[x26,#-8]; lsr x1,x0,#32; cmn w1,#1; b.eq 1f; cmn w1,#6;
\   b.eq 1f; SLOW 19; 1: sub x26,x26,#8; str w22,[x23,#-4]!; cmp w0,#0; csetm w22,ne
CODE JTRUTH F85F8340 D360FC01 3100043F 540000C0 3100183F 54000080 B9408FB1 8B110291 D61F0220 D100235A B81FCEF6
  7100001F 5A9F03F6 ;
\ ( f -- ) push true or false: mov x0,#~0x600000000; sub x0,x0,w22,sxtw; add x0,x0,#1; str x0,[x26],#8; ldr
\   w22,[x23],#4
CODE JBOOL 92C000C0 CB36C000 91000400 F8008740 B84046F6 ;
\ --- properties: the cell on Forth's stack is the memory of this place, see >IC in jsval.fth ---
\ 0 name, 4 shape, 8 where: offset in the object, 10000+ in OVER, bit 31 on a prototype, bit 30 new; C address or new shape, 10 EPOCH
\ SHAPE: ldr x0,[x26,#k]; lsr x2,x0,#32; add x0,x20,w0,uxtw; add x1,x20,x22; ldp w3,w4,[x1,#4]; cmn w2,#2; b.ne 5f; ldr w2,[x0,#4]; 6: cmp w2,w3; b.ne 9f
\ ( ic -- ) object -> value. A string has shape 3: SHAPE -8; tbnz w4,#31,2f; tbnz w4,#16,3f; ldr x0,[x0,x4]; 1: str
\   x0,[x26,#-8]; ldr w22,[x23],#4; ret; 3: ldr w0,[x0,#8]; add x0,x20,x0; and w4,w4,#0xffff; ldr x0,[x0,x4]; b 1b; 2:
\   ldr w2,[x1,#16]; ldr w3,[x29,#8]; cmp w2,w3; b.ne 9f; ldr w4,[x1,#12]; ldr x0,[x20,x4]; b 1b; 5: cmn w2,#3; mov
\   w2,#3; b.eq 6b; 9: SLOW 20
CODE JGET F85F8340 D360FC02 8B204280 8B160281 29409023 3100085F 540002C1 B9400402 6B03005F 540002C1 37F80164 378000A4
  F8646800 F81F8340 B84046F6 D65F03C0 B9400800 8B000280 12003C84 F8646800 17FFFFF9 B9401022 B9400BA3 6B03005F 540000E1
  B9400C24 F8646A80 17FFFFF2 31000C5F 52800062 54FFFD40 B94093B1 8B110291 D61F0220 ;
\ ( ic -- ) object -> its method, object: SHAPE -8; tbnz w4,#31,2f; tbnz w4,#16,3f; ldr x0,[x0,x4]; 1: ldr
\   x1,[x26,#-8]; stp x0,x1,[x26,#-8]; add x26,x26,#8; ldr w22,[x23],#4; ret; 3: ldr w0,[x0,#8]; add x0,x20,x0; and
\   w4,w4,#0xffff; ldr x0,[x0,x4]; b 1b; 2: ldr w2,[x1,#16]; ldr w3,[x29,#8]; cmp w2,w3; b.ne 9f; ldr w4,[x1,#12]; ldr
\   x0,[x20,x4]; b 1b; 5: cmn w2,#3; mov w2,#3; b.eq 6b; 9: SLOW 21
CODE JGETM F85F8340 D360FC02 8B204280 8B160281 29409023 3100085F 54000301 B9400402 6B03005F 54000301 37F801A4 378000E4
  F8646800 F85F8341 A93F8740 9100235A B84046F6 D65F03C0 B9400800 8B000280 12003C84 F8646800 17FFFFF7 B9401022 B9400BA3
  6B03005F 540000E1 B9400C24 F8646A80 17FFFFF0 31000C5F 52800062 54FFFD00 B94097B1 8B110291 D61F0220 ;
\ ( ic -- ) object value -> value. While the collector greys (JCTX+16), the slow word does it, with the barrier: ldr
\   w9,[x29,#16]; cbnz w9,9f; SHAPE -16; ldr x5,[x26,#-8]; tbnz w4,#30,2f; tbnz w4,#16,3f; str x5,[x0,x4]; 1: str
\   x5,[x26,#-16]; sub x26,x26,#8; ldr w22,[x23],#4; ret; 3: ldr w0,[x0,#8]; add x0,x20,x0; and w4,w4,#0xffff; str
\   x5,[x0,x4]; b 1b; 2: ldr w2,[x1,#16]; ldr w3,[x29,#8]; cmp w2,w3; b.ne 9f; and w4,w4,#0xffff; str x5,[x0,x4]; ldr
\   w2,[x1,#12]; str w2,[x0,#4]; b 1b; 5:; 9: SLOW 22
CODE JSET B94013A9 35000429 F85F0340 D360FC02 8B204280 8B160281 29409023 3100085F 54000341 B9400402 6B03005F 540002E1 F85F8345 37F00184
  378000C4 F8246805 F81F0345 D100235A B84046F6 D65F03C0 B9400800 8B000280 12003C84 F8246805 17FFFFF8 B9401022 B9400BA3
  6B03005F 540000C1 12003C84 F8246805 B9400C22 B9000402 17FFFFEF B9409BB1 8B110291 D61F0220 ;
\ ( ic -- ) push a global variable: ldr its address, if nothing moved, and no hole: add x1,x20,x22; ldr w2,[x1,#16];
\   ldr w3,[x29,#8]; cmp w2,w3; b.ne 9f; ldr w4,[x1,#12]; ldr x0,[x20,x4]; lsr x2,x0,#32; cmn w2,#9; b.eq 9f; str
\   x0,[x26],#8; ldr w22,[x23],#4; ret; 9: SLOW 23
CODE JGLOBAL@ 8B160281 B9401022 B9400BA3 6B03005F 54000121 B9400C24 F8646A80 D360FC02 3100245F 54000080 F8008740
  B84046F6 D65F03C0 B9409FB1 8B110291 D61F0220 ;
\ --- elements ---
\ ELEM k: object x0 at k, index w1 behind it: ldp x0,x1,[x26,#k]; lsr x2,x1,#32; cmn w2,#1; b.ne 9f; lsr x2,x0,#32; cmn w2,#2; b.ne 9f;
\ add x0,x20,w0,uxtw; ldr w3,[x0,#12]; add x3,x20,x3; ldp w5,w4,[x3]; cmp w1,w4; b.hs 5f; add x3,x3,w1,uxtw #3
\ object index -> value. 5: a typed array? 16 length, 20 where, 24 kind: 0 to 2 bytes, 3 4 16 bits, 5 6 32, 7 8 floats:
\   ELEM -16; ldr x0,[x3,#8]; lsr x2,x0,#32; cmn w2,#9; b.eq 9f; 1: str x0,[x26,#-16]; sub x26,x26,#8; ret; 5: ldrb
\   w2,[x0]; cmp w2,#30; b.ne 9f; ldp w3,w4,[x0,#16]; cmp w1,w3; b.hs 9f; add x4,x20,x4; ldr w2,[x0,#24]; cmp w2,#7;
\   b.eq 2f; b.hi 3f; cmp w2,#5; b.eq 6f; b.hi 9f; cmp w2,#3; b.hs 9f; ldrb w0,[x4,w1,uxtw]; cbnz w2,8f; sxtb w0,w0;
\   8: orr x0,x0,#0xffffffff00000000; b 1b; 6: ldr w0,[x4,w1,uxtw #2]; b 8b; 2: ldr s0,[x4,w1,uxtw #2]; fcvt d0,s0; b
\   4f; 3: ldr d0,[x4,w1,uxtw #3]; 4: fcmp d0,d0; b.vs 9f; fmov x0,d0; b 1b; 9: SLOW 24
CODE JAT A97F0740 D360FC22 3100045F 54000621 D360FC02 3100085F 540005C1 8B204280 B9400C03 8B030283 29401065 6B04003F
  54000122 8B214C63 F9400460 D360FC02 3100245F 54000460 F81F0340 D100235A D65F03C0 39400002 7100785F 540003A1 29421003
  6B03003F 54000342 8B040284 B9401802 71001C5F 540001C0 54000208 7100145F 54000120 54000248 71000C5F 54000202 38614880
  35000042 13001C00 B2607C00 17FFFFE9 B8615880 17FFFFFD BC615880 1E22C000 14000002 FC615880 1E602000 54000066 9E660000
  17FFFFDF B940A3B1 8B110291 D61F0220 ;
\ object index value -> value. In place of an element, or in a typed array of 32 bits or doubles; while the collector
\   greys, the slow word with the barrier: ldr w9,[x29,#16]; cbnz w9,9f; ELEM -24; tbnz
\   w5,#31,9f; ldr x0,[x3,#8]; ldr x5,[x26,#-8]; lsr x2,x0,#32; cmn w2,#9; b.eq 9f; str x5,[x3,#8]; 1: str
\   x5,[x26,#-24]; sub x26,x26,#16; ret; 5: ldrb w2,[x0]; cmp w2,#30; b.ne 9f; ldp w3,w4,[x0,#16]; cmp w1,w3; b.hs 9f;
\   add x4,x20,x4; ldr w2,[x0,#24]; ldr x5,[x26,#-8]; cmp w2,#7; b.lo 2f; NUM x5,w5,d0; cmp w2,#7; b.hi 3f; fcvt
\   s0,d0; str s0,[x4,w1,uxtw #2]; b 1b; 3: str d0,[x4,w1,uxtw #3]; b 1b; 2: lsr x9,x5,#32; cmn w9,#1; b.ne 9f; cmp
\   w2,#5; b.lo 4f; str w5,[x4,w1,uxtw #2]; b 1b; 4: cmp w2,#1; b.hi 9f; strb w5,[x4,w1,uxtw]; b 1b; 9: SLOW 25
CODE JAT! B94013A9 350007C9 A97E8740 D360FC22 3100045F 54000741 D360FC02 3100085F 540006E1 8B204280 B9400C03 8B030283 29401065 6B04003F
  54000182 8B214C63 37F805E5 F9400460 F85F8345 D360FC02 3100245F 54000540 F9000465 F81E8345 D100435A D65F03C0 39400002
  7100785F 54000461 29421003 6B03003F 54000402 8B040284 B9401802 F85F8345 71001C5F 54000203 D360FCA9 3100053F 540000A0
  3100413F 540002C2 9E6700A0 14000002 1E6200A0 71001C5F 54000088 1E624000 BC215880 17FFFFE6 FC215880 17FFFFE4 D360FCA9
  3100053F 54000121 7100145F 54000063 B8215885 17FFFFDD 7100045F 54000068 38214885 17FFFFD9 B940A7B1 8B110291 D61F0220
  ;
\ --- calls ---
\ ( n -- ) function this n arguments -> result: the function's word gets n: sub x0,x26,x22,lsl #3; ldr x0,[x0,#-16];
\   lsr x1,x0,#32; cmn w1,#2; b.ne 9f; add x0,x20,w0,uxtw; ldrb w1,[x0]; cmp w1,#18; b.ne 9f; ldr w17,[x0,#16]; add
\   x17,x20,x17; add x17,x17,#4; br x17; 9: SLOW 26
CODE JCALL CB160F40 F85F0000 D360FC01 3100083F 54000121 8B204280 39400001 7100483F 540000A1 B9401011 8B110291 91001231
  D61F0220 B940ABB1 8B110291 D61F0220 ;
\ ( n info -- ) the frame: missing arguments, those too many, the caller's frame, locals. info: parameters, locals, most in between:
\   add x1,x20,x22; ldp w0,w22,[x23],#8; ldp w2,w3,[x1]; ldr w8,[x1,#8]; mov x7,#~0x800000000; add x7,x7,#1; subs
\   w4,w2,w0; b.eq 3f; b.lo 2f; 1: str x7,[x26],#8; subs w4,w4,#1; b.ne 1b; b 3f; 2: add x26,x26,w4,sxtw #3; 3: sub
\   x5,x28,x20; orr x5,x5,#0xffffffff00000000; sub x28,x26,x2,lsl #3; sub x28,x28,#16; str x5,[x26],#8; 4: cbz w3,5f;
\   str x7,[x26],#8; sub w3,w3,#1; b 4b; 5: add x0,x26,x8,lsl #3; ldp w1,w2,[x29]; add x2,x20,x2; cmp x0,x2; b.hi 9f;
\   ldr w2,[x29,#12]; add x2,x20,x2; cmp x24,x2; b.lo 9f; subs w1,w1,#1; str w1,[x29]; b.le 8f; ret; 8: SLOW 28; 9:
\   SLOW 27
CODE JENTER 8B160281 28C15AE0 29400C22 B9400828 92C00107 910004E7 6B000044 540000E0 540000A3 F8008747 71000484
  54FFFFC1 14000002 8B24CF5A CB140385 B2607CA5 CB020F5C D100439C F8008745 34000083 F8008747 51000463 17FFFFFD 8B080F40
  29400BA1 8B020282 EB02001F 54000188 B9400FA2 8B020282 EB02031F 54000103 71000421 B90003A1 5400004D D65F03C0 B940B3B1
  8B110291 D61F0220 B940AFB1 8B110291 D61F0220 ;
\ ( n -- ) back: the result goes where the function was; n: 2 * the place of the caller's frame: ldr x0,[x26,#-8]; str
\   x0,[x28]; ldr w1,[x28,x22,lsl #2]; add x26,x28,#8; add x28,x20,x1; ldr w22,[x23],#4
CODE JRET F85F8340 F9000380 B8767B81 9100239A 8B01029C B84046F6 ;
\ ldr x0,[x26,#-8]; str x0,[x28]; ldr w1,[x28]; HOLE 1; add x26,x28,#8; add x28,x20,x1
#PIECE JRET F85F8340 F9000380 B9400381 00000001 9100239A 8B01029C ;
\ the head of a loop: is something to be done?: ldr w0,[x29]; subs w0,w0,#1; str w0,[x29]; b.le 1f; ret; 1: SLOW 28
CODE JSAFE B94003A0 71000400 B90003A0 5400004D D65F03C0 B940B3B1 8B110291 D61F0220 ;
\ ( from to n -- ) n bytes, upwards: ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; 1: subs w22,w22,#8; b.lo 2f;
\   ldr x2,[x0],#8; str x2,[x1],#8; b 1b; 2: adds w22,w22,#8; b.eq 4f; 3: ldrb w2,[x0],#1; strb w2,[x1],#1; subs
\   w22,w22,#1; b.ne 3b; 4: ldr w22,[x23],#4
CODE BYTES 28C102E1 8B000280 8B010281 710022D6 54000083 F8408402 F8008422 17FFFFFC 310022D6 540000A0 38401402 38001422
  710006D6 54FFFFA1 B84046F6 ;
VARIABLE OLD-LO   VARIABLE OLD-SPAN
: IN-ROOM  ( from to -- ) \ code goes there: room.fth has to know. bl reaches 128 MB
  OVER ['] F+ - ABS 7000000 > IF S" JS: too far from the dictionary" ERROR THEN
  DP-LO @ OLD-LO !  DP-SPAN @ OLD-SPAN !  OVER - DP-SPAN !  DP-LO ! ;
: OUT-ROOM ( -- ) OLD-LO @ DP-LO !  OLD-SPAN @ DP-SPAN ! ;
7D0 CONSTANT NEST#                 \ how deep source may be nested

\ ( block -- a|0 ) the marking of jsheap.fth: takes things from the mark stack and marks what they have, until it is empty or
\   the budget is spent (0) or one is of a kind for Forth's SCAN (host, shape, table, other). block: 0 HEAP0, 4 PT0, 8 MS0, C
\   MS>, 10 MS-END, 14 ALIVE, 18 LOST, 1C SIZES, 20 budget, 24 heap bytes; MS> ALIVE and what is left of the budget come back
\   there, 1 in LOST if there was no room on the mark stack. X1 the block, W2 HEAP0, X3 the page table, W4 MS0, W5 MS>, W6
\   MS-END, W7 ALIVE, W8 the budget, X9 SIZES, X13 the thing, W12 how many values: stp x4,x5,[x24,#-64]!; stp x6,x7,[x24,#16];
\   stp x8,x12,[x24,#32]; stp x13,x30,[x24,#48]; add x1,x20,w22,uxtw; ldp w2,w3,[x1]; add x3,x20,w3,uxtw; ldp w4,w5,[x1,#8];
\   ldp w6,w7,[x1,#16]; ldr w9,[x1,#28]; add x9,x20,w9,uxtw; ldr w8,[x1,#32]; 10: cmp w5,w4; b.ls 30f; cbz w8,30f; sub
\   w8,w8,#1; sub w5,w5,#4; ldr w17,[x20,w5,uxtw]; add x13,x20,w17,uxtw; ldr w11,[x13]; and w11,w11,#0xff; cmp w11,#0x10; b.lo
\   12f; cmp w11,#0x1c; b.eq 31f; ldr w0,[x13,#4]; M; ldr w0,[x13,#8]; M; ldr w0,[x13,#12]; M; ldr w12,[x13]; ubfx
\   w12,w12,#16,#8; add x13,x13,#16; b 20f; 12: cmp w11,#8; b.eq 13f; cmp w11,#11; b.eq 13f; cmp w11,#9; b.eq 14f; cmp w11,#3;
\   b.eq 15f; cmp w11,#5; b.eq 16f; cmp w11,#4; b.eq 10b; cmp w11,#10; b.eq 10b; b 31f; 13: ldr w12,[x13,#4]; add x13,x13,#8;
\   b 20f; 14: ldr w0,[x13,#4]; M; ldr w12,[x13]; lsr w12,w12,#16; add x13,x13,#8; b 20f; 15: ldr w0,[x13,#8]; M; ldr
\   w0,[x13,#12]; M; b 10b; 16: ldr w0,[x13,#4]; M; b 10b; 20: cbz w12,10b; ldr w16,[x13,#4]; add w16,w16,#5; cmp w16,#4; b.hs
\   21f; ldr w0,[x13]; M; 21: add x13,x13,#8; sub w12,w12,#1; b 20b; 30: mov w17,#0; 31: mov w22,w17; str w5,[x1,#12]; str
\   w7,[x1,#20]; str w8,[x1,#32]; ldp x6,x7,[x24,#16]; ldp x8,x12,[x24,#32]; ldp x13,x30,[x24,#48]; ldp x4,x5,[x24],#64; b
\   99f; 90: sub w16,w0,w2; ldr w11,[x1,#36]; cmp w16,w11; b.hs 92f; tst w0,#15; b.ne 92f;
\   add x10,x20,w0,uxtw; ldr w11,[x10]; tbnz w11,#8,92f; orr w11,w11,#0x100; str w11,[x10];
\   lsr w16,w16,#12; ldr w16,[x3,w16,uxtw #2]; tbz w16,#28,91f; lsl w16,w16,#12; b 93f; 91: and w16,w16,#0xff; sub
\   w16,w16,#1; ldr w16,[x9,w16,uxtw #2]; 93: add w7,w7,w16; and w11,w11,#0xff; cmp w11,#3; b.lo 92f; cmp w5,w6; b.hs 94f; str
\   w0,[x20,w5,uxtw]; add w5,w5,#4; 92: ret; 94: ldr w11,[x10]; orr w11,w11,#0x200; str w11,[x10]; mov w16,#1; str
\   w16,[x1,#24]; ret; 99: nop
CODE DRAIN-FAST A9BC1704 A9011F06 A9023308 A9037B0D 8B364281 29400C22 8B234283 29411424 29421C26 B9401C29 8B294289 B9402028
  6B0400BF 54000809 340007E8 51000508 510010A5 B8654A91 8B31428D B94001AB 12001D6B 7100417F 540001A3 7100717F 540006C0
  B94005A0 9400003D B94009A0 9400003B B9400DA0 94000039 B94001AC 53105D8C 910041AD 14000021 7100217F 540001C0 71002D7F
  54000180 7100257F 540001A0 71000D7F 54000220 7100157F 54000280 7100117F 54FFFBC0 7100297F 54FFFB80 1400001D B94005AC
  910021AD 1400000F B94005A0 94000021 B94001AC 53107D8C 910021AD 14000009 B94009A0 9400001B B9400DA0 94000019 17FFFFCD
  B94005A0 94000016 17FFFFCA 34FFF92C B94005B0 11001610 7100121F 54000062 B94001A0 9400000E 910021AD 5100058C 17FFFFF7
  52800011 2A1103F6 B9000C25 B9001427 B9002028 A9411F06 A9423308 A9437B0D A8C41704 14000023 4B020010 B940242B 6B0B021F 54000302 72000C1F 540002C1
  8B20428A B940014B 3740026B 3218016B B900014B 530C7E10 B8705870 36E00070 53144E10 14000004 12001E10 51000610 B8705930 0B1000E7
  12001D6B 71000D7F 540000A3 6B0600BF 54000082 B8254A80 110010A5 D65F03C0 B940014B 3217016B B900014B 52800030 B9001830
  D65F03C0 D503201F ;
