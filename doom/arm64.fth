\ arm64.fth: the machine code words of Doom for AArch64. x86.fth has the same ones.
\ W22 is the top of the stack, X23 the rest, X20 the base that addresses count from.
HEX
1C0 CONSTANT SCREENW                     \ bytes in a row of the picture: 448, see draw.fth
\ --- arithmetic ---
\ ldr w0,[x23],#4; smull x0,w0,w22; ubfx x22,x0,#16,#32
CODE F*   B84046E0 9B367C00 D350BC16 ;
\ FixedDiv: the largest number, with the sign, on overflow
CODE F/   B84046E0 4A160003 7100001F 5A805401 710002DF 5A9656C2 530E7C24 6B02009F
  540000E2 93407C00 D370BC00 93407EC2 9AC20C00 2A0003F6 D65F03C0 131F7C60 52007816 ;
\ ldr w0,[x23],#4; asr w22,w0,w22   ( n count -- n ) keeps the sign
CODE >>   B84046E0 1AD62816 ;
\ ldr w0,[x23],#4; sdiv w22,w0,w22  as C divides
CODE S/   B84046E0 1AD60C16 ;
\ ldr w0,[x23],#4; mul w22,w0,w22
CODE *    B84046E0 1B167C16 ;
\ 16 bits: unsigned, signed, store
CODE W@   0B160280 79400016 ;
CODE SW@  0B160280 79C00016 ;
CODE W!   0B160280 28C15AE1 79000001 ;
\ ( a n c -- )
CODE FILL 28C102E1 0B000280 34000081 38001416 71000421 54FFFFC1 B84046F6 ;
\ ldr w0,[x23],#4; udiv w22,w0,w22   ( u u -- u ) by 0 gives 0
CODE U/ B84046E0 1AD60816 ;

\ --- sines and arc tangents, in doubles ---
\ mov x0,#300000; msr cpacr_el1,x0; isb   allows floating point
CODE FPU-ON D2A00600 D5181040 D5033FDF ;
\ ( n -- sine tangent ) of a = n pi / 8192. exp(ia) = 1 + ia/1 (1 + ia/2 (1 + ia/3 ( ...
\ scvtf d0,w22; ldr d1,pi/8192; fmul d0,d0,d1; fcvt s0,d0; fcvt d0,s0; mov w0,#40;
\ fmov d1,#1; fmov d4,d1; movi d2,#0; 1: scvtf d3,w0; fdiv d3,d0,d3;
\ fmsub d5,d3,d2,d4; fmul d2,d3,d1; fmov d1,d5; subs w0,w0,#1; b.ne 1b;
\ fcvtzs w0,d2,#16; str w0,[x23,#-4]!; fdiv d2,d2,d1; fcvt s2,d2; fcvtzs w22,s2,#16
CODE SIN-TAN
  1E6202C0 5C0002A1 1E610800 1E624000 1E22C000 52800500 1E6E1001 1E604024
  2F00E402 1E620003 1E631803 1F429065 1E610862 1E6040A1 71000400 54FFFF41
  1E58C040 B81FCEE0 1E611842 1E624042 1E18C056 D65F03C0 54B95997 3F3921FB ;
\ ( n -- angle ) With x = n/2048 and y = xx/(1+xx): atan x = y/x (1 + 2/3 y (1 + 4/5 y (1 + 6/7 y ...
\ scvtf d0,w22,#11; fmov d1,#1; fmov d4,d1; fmul d3,d0,d0; fadd d2,d3,d1;
\ fdiv d0,d0,d2; fdiv d3,d3,d2; mov w0,#120; 1: scvtf d2,w0; fmul d4,d4,d2;
\ add w1,w0,#1; scvtf d2,w1; fdiv d4,d4,d2; fmadd d4,d4,d3,d1; subs w0,w0,#2;
\ b.ne 1b; ldr d2,2pi; fmul d0,d0,d4; fdiv d0,d0,d2; fcvt s0,d0; fcvtzu w22,s0,#32
CODE ARCTAN
  1E42D6C0 1E6E1001 1E604024 1E600803 1E612862 1E621800 1E621863 52800F00
  1E620002 1E620884 11000401 1E620022 1E621884 1F430484 71000800 54FFFF21
  5C0000C2 1E640800 1E621800 1E624000 1E198016 D65F03C0 54B95997 401921FB ;

\ --- bytes and pixels ---
\ mov w2,w22; ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add w0,w20,w0; add w1,w20,w1;
\ b 2f; 1: ldrb w3,[x0],#1; strb w3,[x1],#1; 2: subs w2,w2,#1; b.ge 1b
\ ( from to n -- ) bytes, upwards; none if n is negative
CODE COPY
  2A1603E2 28C102E1 B84046F6 0B000280 0B010281 14000003 38401403 38001423 71000442 54FFFFAA ;
\ ( pixels map y step to n -- ) down a column; pixel y>>10h, and y wraps after 80
\ mov w6,w22; ldp w5,w4,[x23],#8; ldp w3,w2,[x23],#8; ldp w1,w22,[x23],#8;
\ add w5,w20,w5; add w2,w20,w2; add w1,w20,w1; 1: ubfx w7,w3,#16,#7; ldrb w7,[x1,x7];
\ ldrb w7,[x2,x7]; strb w7,[x5]; add x5,x5,#448; add w3,w3,w4; subs w6,w6,#1; b.gt 1b
CODE DRAW-COLUMN
  2A1603E6 28C112E5 28C10AE3 28C15AE1 0B050285 0B020282 0B010281 53105867
  38676827 38676847 390000A7 910700A5 0B040063 710004C6 54FFFF2C ;
\ ( flat map x y xstep ystep to n -- ) along a row; pixel (y>>10h & 3F) * 40 + (x>>10h & 3F)
\ mov w8,w22; ldp w7,w6,[x23],#8; ldp w5,w4,[x23],#8; ldp w3,w2,[x23],#8; ldp w1,w22,[x23],#8;
\ add w7,w20,w7; add w2,w20,w2; add w1,w20,w1; 1: ubfx w9,w3,#16,#6; ubfx w10,w4,#16,#6;
\ add w9,w9,w10,lsl #6; ldrb w9,[x1,x9]; ldrb w9,[x2,x9]; strb w9,[x7],#1; add w3,w3,w5;
\ add w4,w4,w6; subs w8,w8,#1; b.gt 1b
CODE DRAW-SPAN
  2A1603E8 28C11AE7 28C112E5 28C10AE3 28C15AE1 0B070287 0B020282 0B010281 53105469 5310548A
  0B0A1929 38696829 38696849 380014E9 0B050063 0B060084 71000508 54FFFEEC ;
\ ( map to n i FUZZ -- i' ) shadow: darkens what is there, taken from the row below (+) or above
\ add w5,w20,w22; ldp w22,w4,[x23],#8; ldp w3,w2,[x23],#8; add w3,w20,w3; add w2,w20,w2;
\ mov w6,#448; mov w9,#'+' + 1; 1: ldrb w7,[x5,x22]; sub w7,w9,w7; smull x7,w7,w6;
\ ldrb w7,[x3,x7]; ldrb w7,[x2,x7]; strb w7,[x3]; add x3,x3,#448; add w22,w22,#1;
\ cmp w22,#50; csel w22,wzr,w22,eq; subs w4,w4,#1; b.gt 1b
CODE FUZZ-LOOP
  0B160285 28C112F6 28C10AE3 0B030283 0B020282 52803806 52800589 387668A7 4B070127 9B267CE7
  38676867 38676847 39000067 91070063 110006D6 7100CADF 1A9603F6 71000484 54FFFEAC ;
\ ( from to n -- ) pixels down the screen as they are
\ mov w2,w22; ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add w0,w20,w0; add w1,w20,w1;
\ 1: ldrb w3,[x0],#1; strb w3,[x1]; add x1,x1,#448; subs w2,w2,#1; b.gt 1b
CODE DRAW-POST
  2A1603E2 28C102E1 B84046F6 0B000280 0B010281 38401403 39000023 91070021 71000442 54FFFF8C ;
\ ( a end c -- a' ) past the bytes c, at most to end
\ ldp w1,w0,[x23],#8; b 2f; 1: add w0,w0,#1; 2: cmp w0,w1; b.hs 3f; ldrb w2,[x20,x0];
\ cmp w2,w22; b.eq 1b; 3: mov w22,w0
CODE SKIP
  28C102E1 14000002 11000400 6B01001F 54000082 38606A82 6B16005F 54FFFF60 2A0003F6 ;
