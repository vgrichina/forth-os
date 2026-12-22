\ raycode.fth: the machine code of sys/ray.fth, for the phone. The PC has its own.
HEX
: NEED-VGA  1 ANYWHERE ! ;                  \ a touch anywhere stops the picture or leaves it: left there is a stick else
\ --- floats: 32 bits, in ordinary cells ---
CODE FINIT D2A00600 D5181040 D5033FDF ;    \ mov x0,#300000; msr cpacr_el1,x0; isb
\ scvtf s0,w22; fmov w22,s0
CODE S>F   1E2202C0 1E260016 ;
\ rounds to nearest
\ fmov s0,w22; fcvtns w22,s0
CODE F>S   1E2702C0 1E200016 ;
\ ldr s1,[x23],#4; fmov s0,w22; fadd s0,s1,s0; fmov w22,s0
CODE F+    BC4046E1 1E2702C0 1E202820 1E260016 ;
\ ldr s1,[x23],#4; fmov s0,w22; fsub s0,s1,s0; fmov w22,s0
CODE F-    BC4046E1 1E2702C0 1E203820 1E260016 ;
\ ldr s1,[x23],#4; fmov s0,w22; fmul s0,s1,s0; fmov w22,s0
CODE F*    BC4046E1 1E2702C0 1E200820 1E260016 ;
\ ldr s1,[x23],#4; fmov s0,w22; fdiv s0,s1,s0; fmov w22,s0
CODE F/    BC4046E1 1E2702C0 1E201820 1E260016 ;
\ fmov s0,w22; fsqrt s0,s0; fmov w22,s0
CODE FSQRT 1E2702C0 1E21C000 1E260016 ;
\ eor w22,w22,#0x80000000
CODE FNEG  520102D6 ;
\ as 1 - x*x/(1*2) * (1 - x*x/(3*4) * (1 - ..)), after taking away whole turns
\ fmov s0,w22; fcvt d0,s0; movz x0,#0x2D18; movk x0,#0x5444,lsl #16; movk x0,#0x21FB,lsl #32;
\ movk x0,#0x4019,lsl #48; fmov d1,x0; fdiv d2,d0,d1; frintn d2,d2; fmsub d0,d2,d1,d0;
\ fmul d1,d0,d0; fmov d3,#1.0; fmov d2,d3; mov w0,#19; 1: add w1,w0,#1; mul w1,w0,w1;
\ scvtf d4,w1; fdiv d4,d1,d4; fmsub d2,d4,d2,d3; subs w0,w0,#2; b.gt 1b; fcvt s0,d2; fmov w22,s0
CODE FCOS
  1E2702C0 1E22C000 D285A300 F2AA8880 F2C43F60 F2E80320 9E670001 1E611802 1E644042 1F418040
  1E600801 1E6E1003 1E604062 52800260 11000401 1B017C01 1E620024 1E641824 1F428C82 71000800
  54FFFF4C 1E624040 1E260016 ;
: FSIN  3FC90FDB F- FCOS ;                  \ 90 degrees before
\ --- vectors: addresses of 3 floats ---
\ ( a b -- f )
\ ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x22; ldp s0,s1,[x0]; ldr s2,[x0,#8]; ldp s3,s4,[x1];
\ ldr s5,[x1,#8]; fmul s0,s0,s3; fmadd s0,s1,s4,s0; fmadd s0,s2,s5,s0; fmov w22,s0
CODE DOT
  B84046E0 8B000280 8B160281 2D400400 BD400802 2D401023 BD400825 1E230800 1F040020 1F050040
  1E260016 ;
\ ( a b f dst -- ) dst = a + b*f
\ ldr s3,[x23],#4; ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; add x2,x20,x22; mov w3,#3;
\ 1: ldr s0,[x0],#4; ldr s1,[x1],#4; fmadd s0,s1,s3,s0; str s0,[x2],#4; subs w3,w3,#1; b.ne 1b;
\ ldr w22,[x23],#4
CODE V+*
  BC4046E3 28C102E1 8B000280 8B010281 8B160282 52800063 BC404400 BC404421 1F030020 BC004440
  71000463 54FFFF61 B84046F6 ;
\ ( a b dst -- ) each part by its own; V! ( from to -- )
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; add x2,x20,x22; mov w3,#3; 1: ldr s0,[x0],#4;
\ ldr s1,[x1],#4; fmul s0,s0,s1; str s0,[x2],#4; subs w3,w3,#1; b.ne 1b; ldr w22,[x23],#4
CODE V*V
  28C102E1 8B000280 8B010281 8B160282 52800063 BC404400 BC404421 1E210800 BC004440 71000463
  54FFFF61 B84046F6 ;
\ ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x22; ldp w2,w3,[x0]; ldr w4,[x0,#8]; stp w2,w3,[x1];
\ str w4,[x1,#8]; ldr w22,[x23],#4
CODE V!    B84046E0 8B000280 8B160281 29400C02 B9400804 29000C22 B9000824 B84046F6 ;
\ ( a -- ) makes the length 1
\ add x0,x20,x22; ldp s0,s1,[x0]; ldr s2,[x0,#8]; fmul s3,s0,s0; fmadd s3,s1,s1,s3;
\ fmadd s3,s2,s2,s3; fsqrt s3,s3; fmov s4,#1.0; fdiv s3,s4,s3; fmul s0,s0,s3; fmul s1,s1,s3;
\ fmul s2,s2,s3; stp s0,s1,[x0]; str s2,[x0,#8]; ldr w22,[x23],#4
CODE UNIT
  8B160280 2D400400 BD400802 1E200803 1F010C23 1F020C43 1E21C063 1E2E1004 1E231883 1E230800
  1E230821 1E230842 2D000400 BD000802 B84046F6 ;
\ --- nearest hit: ( objects count ray -- ), see the PC's file ---
\ l = centre - origin, b = l . direction, at b - root(b*b - l*l + radius*radius), or behind that
\ ldp w1,w0,[x23],#8; mov w3,w0; add x0,x20,x0; add x2,x20,x22; cbz w1,9f; mov w5,#0x126F;
\ movk w5,#0x3A83,lsl #16; ldp s16,s17,[x2]; ldp s18,s19,[x2,#8]; ldp s20,s21,[x2,#16];
\ fcvt d16,s16; fcvt d17,s17; fcvt d18,s18; fcvt d19,s19; fcvt d20,s20; fcvt d21,s21;
\ 1: ldp s0,s1,[x0]; ldp s2,s3,[x0,#8]; fcvt d0,s0; fcvt d1,s1; fcvt d2,s2; fcvt d3,s3;
\ fsub d0,d0,d16; fsub d1,d1,d17; fsub d2,d2,d18; fmul d4,d0,d19; fmadd d4,d1,d20,d4;
\ fmadd d4,d2,d21,d4; fmul d5,d0,d0; fmadd d5,d1,d1,d5; fmadd d5,d2,d2,d5; fsub d5,d5,d3;
\ fnmsub d5,d4,d4,d5; fcmp d5,#0.0; b.lt 3f; fsqrt d5,d5; fsub d6,d4,d5; fcvt s6,d6; fmov w6,s6;
\ cmp w6,w5; b.ge 2f; fadd d6,d4,d5; fcvt s6,d6; fmov w6,s6; cmp w6,w5; b.lt 3f;
\ 2: ldr w7,[x2,#24]; cmp w6,w7; b.ge 3f; stp w6,w3,[x2,#24]; 3: add x0,x0,#64; add w3,w3,#64;
\ subs w1,w1,#1; b.ne 1b; 9: ldr w22,[x23],#4
CODE BALLS
  28C102E1 2A0003E3 8B000280 8B160282 34000641 52824DE5 72A75065 2D404450 2D414C52 2D425454
  1E22C210 1E22C231 1E22C252 1E22C273 1E22C294 1E22C2B5 2D400400 2D410C02 1E22C000 1E22C021
  1E22C042 1E22C063 1E703800 1E713821 1E723842 1E730804 1F541024 1F551044 1E600805 1F411425
  1F421445 1E6338A5 1F649485 1E6020A8 5400020B 1E61C0A5 1E653886 1E6240C6 1E2600C6 6B0500DF
  540000CA 1E652886 1E6240C6 1E2600C6 6B0500DF 540000AB B9401847 6B0700DF 5400004A 29030C46
  91010000 11010063 71000421 54FFFB61 B84046F6 ;
\ inside between the nearer and the farther side, for all 3 axes
\ ldp w1,w0,[x23],#8; mov w3,w0; add x0,x20,x0; add x2,x20,x22; cbz w1,9f; mov w5,#0x126F;
\ movk w5,#0x3A83,lsl #16; 1: fmov s4,w5; ldr s5,[x2,#24]; fcvt d4,s4; fcvt d5,s5; mov x6,x0;
\ mov x7,x2; mov w8,#3; 2: ldr s0,[x6]; ldr s1,[x6,#16]; ldr s2,[x7]; ldr s3,[x7,#12];
\ fcvt d0,s0; fcvt d1,s1; fcvt d2,s2; fcvt d3,s3; fsub d0,d0,d2; fdiv d0,d0,d3; fsub d1,d1,d2;
\ fdiv d1,d1,d3; fcmp d1,d0; fcsel d2,d1,d0,ge; fcsel d0,d0,d1,ge; fcmp d2,d5; fcsel d5,d5,d2,ge;
\ fcmp d0,d4; fcsel d4,d4,d0,lt; add x6,x6,#4; add x7,x7,#4; subs w8,w8,#1; b.ne 2b; fcmp d4,d5;
\ b.ge 3f; fcvt s4,d4; fmov w6,s4; cmp w6,w5; b.le 3f; stp w6,w3,[x2,#24]; 3: add x0,x0,#64;
\ add w3,w3,#64; subs w1,w1,#1; b.ne 1b; 9: ldr w22,[x23],#4
CODE SLABS
  28C102E1 2A0003E3 8B000280 8B160282 34000581 52824DE5 72A75065 1E2700A4 BD401845 1E22C084
  1E22C0A5 AA0003E6 AA0203E7 52800068 BD4000C0 BD4010C1 BD4000E2 BD400CE3 1E22C000 1E22C021
  1E22C042 1E22C063 1E623800 1E631800 1E623821 1E631821 1E602020 1E60AC22 1E61AC00 1E652040
  1E62ACA5 1E642000 1E60BC84 910010C6 910010E7 71000508 54FFFD41 1E652080 540000CA 1E624084
  1E260086 6B0500DF 5400004D 29030C46 91010000 11010063 71000421 54FFFB01 B84046F6 ;
DECIMAL
