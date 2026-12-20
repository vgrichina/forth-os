\ nn.fth: networks that listen. The layers of a Conformer from a file of weights, on all cores that are up.
\     a NET-MEMORY !                 free memory, first: for the packed weights and what lies between the layers
\     file LOAD-NET                  of tools/weights.js, where it lies in memory; it must stay there
\     samples n HEAR ( -- a u )      16 bits, 16000 a second: the text
\     .LAPS                          where the time went
\ Before it: cores.fth, matmul.fth. Memory comes from NET-MEMORY alone: for tiny-eco 10 MB, and while it hears
\ 1 MB more for each second. A recording has up to 160 s.
\
\ Between layers there are floats: a row for each step of time, each filled up with 0s to 4 numbers. Matrices
\ are int8: each row gets a scale of its own, MULTIPLY makes the sums, and they become floats again. A float is
\ one cell; Forth only hands them to the kernels. A layer is found by its name in the file. New kinds of network
\ need a new HEAR, and perhaps a layer; nothing here knows sizes but ECO.
HEX
NATIVE-ON
LATEST @                             \ names up to NET-MEMORY get hidden
\ mov x0,#0x300000; msr cpacr_el1,x0; isb; msr fpcr,xzr: vectors and usual rounding
CODE FLOATS-ON D2A00600 D5181040 D5033FDF D51B441F ;
\ ( n -- float ) 1 / square root: scvtf s0,w22; fsqrt s0,s0; fmov s1,#1.0; fdiv s0,s1,s0; fmov w22,s0
CODE 1/SQRT 1E2202C0 1E21C000 1E2E1001 1E201820 1E260016 ;

\ ( ... n -- ... x ) the n-th below, 0 is the top one: ldr w22,[x23,w22,uxtw #2]
CODE PICK B8765AF6 ;

\ --- kernels. n is a multiple of 4; the last argument is where the result goes ---
\ EXPK is the constants of EXP, e^v0: v24 = 42B00000, v25 = C2AE0000, v26 = 3FB8AA3B, v27 = 3F318000,
\ v28 = B95E8083, v29 = 39506967, v30 = 3AB743CE, v31 = 3C088908, v20 = 3D2AA9C1, v21 = 3E2AAAAA, v22 = 3F000000, v23 = 3F800000. EXP:
\ fmin v0.4s,v0.4s,v24.4s; fmax v0.4s,v0.4s,v25.4s; fmul v1.4s,v0.4s,v26.4s; fcvtns v2.4s,v1.4s; frintn v1.4s,v1.4s;
\ fmls v0.4s,v1.4s,v27.4s; fmls v0.4s,v1.4s,v28.4s; mov v3.16b,v30.16b; fmla v3.4s,v29.4s,v0.4s; mov v1.16b,v31.16b;
\ fmla v1.4s,v3.4s,v0.4s; mov v3.16b,v20.16b; fmla v3.4s,v1.4s,v0.4s; mov v1.16b,v21.16b; fmla v1.4s,v3.4s,v0.4s;
\ mov v3.16b,v22.16b; fmla v3.4s,v1.4s,v0.4s; fmul v1.4s,v0.4s,v0.4s; fadd v0.4s,v0.4s,v23.4s; fmla
\ v0.4s,v3.4s,v1.4s; shl v2.4s,v2.4s,#23; add v0.4s,v0.4s,v2.4s;
\ ( x n to -- scale ) as int8, the largest 127: number = int8 * scale
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x2,x20,x22; mov x3,x0; mov w4,w1; movi v0.4s,#0; 1: ldr q1,[x3],#16; fabs
\ v1.4s,v1.4s; fmax v0.4s,v0.4s,v1.4s; subs w4,w4,#4; b.gt 1b; fmaxv s0,v0.4s; mov w9,#0x42FE0000; fmov s1,w9; fdiv
\ s2,s0,s1; fdiv s3,s1,s0; movi v4.4s,#0; fcmp s0,#0.0; fcsel s3,s4,s3,eq; 2: ldr q1,[x0],#16; fmul
\ v1.4s,v1.4s,v3.s[0]; fcvtns v1.4s,v1.4s; sqxtn v1.4h,v1.4s; sqxtn v1.8b,v1.8h; str s1,[x2],#4; subs w1,w1,#4; b.gt
\ 2b; fmov w22,s2;
CODE QUANT
 28C102E1 8B000280 8B160282 AA0003E3 2A0103E4 4F000400 3CC10461 4EA0F821 4E21F400 71001084 54FFFF8C 6E30F800
  52A85FC9 1E270121 1E211802 1E201823 4F000404 1E202008 1E230C83 3CC10401 4F839021 4E21A821 0E614821 0E214821
  BC004441 71001021 54FFFF2C 1E260056 ;
\ ( sums n scales bias scale out -- ) sum * scales * scale + bias
\ ldp w4,w3,[x23],#8; ldp w2,w1,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x2,x20,x2; add x3,x20,x3; add
\ x5,x20,x22; dup v4.4s,w4; 1: ldr q0,[x0],#16; ldr q1,[x2],#16; scvtf v0.4s,v0.4s; ldr q2,[x3],#16; fmul
\ v1.4s,v1.4s,v4.4s; fmla v2.4s,v0.4s,v1.4s; str q2,[x5],#16; subs w1,w1,#4; b.gt 1b; ldr w22,[x23],#4;
CODE SUMS>FLOATS
 28C10EE4 28C106E2 B84046E0 8B000280 8B020282 8B030283 8B160285 4E040C84 3CC10400 3CC10441 4E21D800 3CC10462
  6E24DC21 4E21CC02 3C8104A2 71001021 54FFFF0C B84046F6 ;
\ ( x w n out -- ) out + x * w
\ ldp w1,w2,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x2,x20,x2; add x3,x20,x22; 1: ldr q0,[x0],#16; ldr
\ q1,[x2],#16; ldr q2,[x3]; fmla v2.4s,v0.4s,v1.4s; str q2,[x3],#16; subs w1,w1,#4; b.gt 1b; ldr w22,[x23],#4;
CODE MUL-ADD
 28C10AE1 B84046E0 8B000280 8B020282 8B160283 3CC10400 3CC10441 3DC00062 4E21CC02 3C810462 71001021 54FFFF4C
  B84046F6 ;
\ ( x factor n out -- ) out + x * factor
\ ldp w1,w2,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x3,x20,x22; dup v1.4s,w2; 1: ldr q0,[x0],#16; ldr q2,[x3];
\ fmla v2.4s,v0.4s,v1.4s; str q2,[x3],#16; subs w1,w1,#4; b.gt 1b; ldr w22,[x23],#4;
CODE ADD-SCALED
 28C10AE1 B84046E0 8B000280 8B160283 4E040C41 3CC10400 3DC00062 4E21CC02 3C810462 71001021 54FFFF6C B84046F6 ;
\ ( x n -- ) what is below 0 becomes 0
\ ldr w0,[x23],#4; add x0,x20,x0; movi v1.4s,#0; 1: ldr q0,[x0]; fmax v0.4s,v0.4s,v1.4s; str q0,[x0],#16; subs
\ w22,w22,#4; b.gt 1b; ldr w22,[x23],#4;
CODE RELU
 B84046E0 8B000280 4F000401 3DC00000 4E21F400 3C810400 710012D6 54FFFF8C B84046F6 ;
\ ( x n gain bias out -- ) mean 0, variance 1, then * gain + bias
\ ldp w3,w2,[x23],#8; ldp w1,w0,[x23],#8; add x0,x20,x0; add x2,x20,x2; add x3,x20,x3; add x4,x20,x22; scvtf s7,w1;
\ mov x5,x0; mov w6,w1; movi v0.4s,#0; 1: ldr q1,[x5],#16; fadd v0.4s,v0.4s,v1.4s; subs w6,w6,#4; b.gt 1b; faddp
\ v0.4s,v0.4s,v0.4s; faddp s0,v0.2s; fdiv s0,s0,s7; dup v0.4s,v0.s[0]; mov x5,x0; mov w6,w1; movi v2.4s,#0; 2: ldr
\ q1,[x5],#16; fsub v1.4s,v1.4s,v0.4s; fmla v2.4s,v1.4s,v1.4s; subs w6,w6,#4; b.gt 2b; faddp v2.4s,v2.4s,v2.4s;
\ faddp s2,v2.2s; fdiv s2,s2,s7; mov w9,#0xC5AC; movk w9,#0x3727,lsl #16; fmov s3,w9; fadd s2,s2,s3; fsqrt s2,s2;
\ fmov s3,#1.0; fdiv s2,s3,s2; 3: ldr q1,[x0],#16; ldr q3,[x2],#16; fsub v1.4s,v1.4s,v0.4s; ldr q4,[x3],#16; fmul
\ v3.4s,v3.4s,v2.s[0]; fmla v4.4s,v1.4s,v3.4s; str q4,[x4],#16; subs w1,w1,#4; b.gt 3b; ldr w22,[x23],#4;
CODE NORM
 28C10AE3 28C102E1 8B000280 8B020282 8B030283 8B160284 1E220027 AA0003E5 2A0103E6 4F000400 3CC104A1 4E21D400
  710010C6 54FFFFAC 6E20D400 7E30D800 1E271800 4E040400 AA0003E5 2A0103E6 4F000402 3CC104A1 4EA0D421 4E21CC22
  710010C6 54FFFF8C 6E22D442 7E30D842 1E271842 5298B589 72A6E4E9 1E270123 1E232842 1E21C042 1E2E1003 1E221862
  3CC10401 3CC10443 4EA0D421 3CC10464 4F829063 4E23CC24 3C810484 71001021 54FFFF0C B84046F6 ;
\ ( a b n out -- ) a * sigmoid of b, that is a / (1 + e^-b). With a = b: swish
\ ldp w1,w2,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x2,x20,x2; add x3,x20,x22; EXPK; 1: ldr q0,[x2],#16; fneg
\ v0.4s,v0.4s; EXP; fadd v0.4s,v0.4s,v23.4s; ldr q4,[x0],#16; frecpe v1.4s,v0.4s; frecps v2.4s,v0.4s,v1.4s; fmul
\ v1.4s,v1.4s,v2.4s; frecps v2.4s,v0.4s,v1.4s; fmul v1.4s,v1.4s,v2.4s; fmul v1.4s,v1.4s,v4.4s; str q1,[x3],#16; subs
\ w1,w1,#4; b.gt 1b; ldr w22,[x23],#4;
CODE GATE
 28C10AE1 B84046E0 8B000280 8B020282 8B160283 52800009 72A85609 4E040D38 52800009 72B855C9 4E040D39 52954769
  72A7F709 4E040D3A 52900009 72A7E629 4E040D3B 52901069 72B72BC9 4E040D3C 528D2CE9 72A72A09 4E040D3D 528879C9
  72A756E9 4E040D3E 52912109 72A78109 4E040D3F 52953829 72A7A549 4E040D34 52955549 72A7C549 4E040D35 52800009
  72A7E009 4E040D36 52800009 72A7F009 4E040D37 3CC10440 6EA0F800 4EB8F400 4E39F400 6E3ADC01 4E21A822 4E218821
  4EBBCC20 4EBCCC20 4EBE1FC3 4E20CFA3 4EBF1FE1 4E20CC61 4EB41E83 4E20CC23 4EB51EA1 4E20CC61 4EB61EC3 4E20CC23
  6E20DC01 4E37D400 4E21CC60 4F375442 4EA28400 4E37D400 3CC10404 4EA1D801 4E21FC02 6E22DC21 4E21FC02 6E22DC21
  6E24DC21 3C810461 71001021 54FFFBCC B84046F6 ;
\ ( x n -- ) e^x, and all together 1
\ ldr w0,[x23],#4; add x0,x20,x0; mov x1,x0; mov w2,w22; ldr q5,[x1]; 1: ldr q0,[x1],#16; fmax v5.4s,v5.4s,v0.4s;
\ subs w2,w2,#4; b.gt 1b; fmaxv s5,v5.4s; dup v5.4s,v5.s[0]; EXPK; mov x1,x0; mov w2,w22; movi v4.4s,#0; 2: ldr
\ q0,[x1]; fsub v0.4s,v0.4s,v5.4s; EXP; fadd v4.4s,v4.4s,v0.4s; str q0,[x1],#16; subs w2,w2,#4; b.gt 2b; faddp
\ v4.4s,v4.4s,v4.4s; faddp s4,v4.2s; fmov s1,#1.0; fdiv s4,s1,s4; 3: ldr q0,[x0]; fmul v0.4s,v0.4s,v4.s[0]; str
\ q0,[x0],#16; subs w22,w22,#4; b.gt 3b; ldr w22,[x23],#4;
CODE SOFTMAX
 B84046E0 8B000280 AA0003E1 2A1603E2 3DC00025 3CC10420 4E20F4A5 71001042 54FFFFAC 6E30F8A5 4E0404A5 52800009
  72A85609 4E040D38 52800009 72B855C9 4E040D39 52954769 72A7F709 4E040D3A 52900009 72A7E629 4E040D3B 52901069
  72B72BC9 4E040D3C 528D2CE9 72A72A09 4E040D3D 528879C9 72A756E9 4E040D3E 52912109 72A78109 4E040D3F 52953829
  72A7A549 4E040D34 52955549 72A7C549 4E040D35 52800009 72A7E009 4E040D36 52800009 72A7F009 4E040D37 AA0003E1
  2A1603E2 4F000404 3DC00020 4EA5D400 4EB8F400 4E39F400 6E3ADC01 4E21A822 4E218821 4EBBCC20 4EBCCC20 4EBE1FC3
  4E20CFA3 4EBF1FE1 4E20CC61 4EB41E83 4E20CC23 4EB51EA1 4E20CC61 4EB61EC3 4E20CC23 6E20DC01 4E37D400 4E21CC60
  4F375442 4EA28400 4E20D484 3C810420 71001042 54FFFCAC 6E24D484 7E30D884 1E2E1001 1E241824 3DC00000 4F849000
  3C810400 710012D6 54FFFF8C B84046F6 ;
\ ( x rows stride count n factor out -- ) each row times x, times factor; rows by 4
\ ldp w6,w5,[x23],#8; ldp w4,w3,[x23],#8; ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; add x2,x20,x22; sxtw
\ x3,w3; dup v16.4s,w6; 1: add x10,x1,x3; add x11,x10,x3; add x12,x11,x3; mov x13,x0; mov x14,x1; mov w15,w5; movi
\ v0.4s,#0; movi v1.4s,#0; movi v2.4s,#0; movi v3.4s,#0; 2: ldr q4,[x13],#16; ldr q5,[x14],#16; ldr q6,[x10],#16;
\ ldr q7,[x11],#16; fmla v0.4s,v4.4s,v5.4s; ldr q17,[x12],#16; fmla v1.4s,v4.4s,v6.4s; fmla v2.4s,v4.4s,v7.4s; fmla
\ v3.4s,v4.4s,v17.4s; subs w15,w15,#4; b.gt 2b; faddp v0.4s,v0.4s,v1.4s; faddp v2.4s,v2.4s,v3.4s; faddp
\ v0.4s,v0.4s,v2.4s; fmul v0.4s,v0.4s,v16.4s; str q0,[x2],#16; add x1,x1,x3,lsl #2; subs w4,w4,#4; b.gt 1b; ldr
\ w22,[x23],#4;
CODE DOTS
 28C116E6 28C10EE4 28C102E1 8B000280 8B010281 8B160282 93407C63 4E040CD0 8B03002A 8B03014B 8B03016C AA0003ED
  AA0103EE 2A0503EF 4F000400 4F000401 4F000402 4F000403 3CC105A4 3CC105C5 3CC10546 3CC10567 4E25CC80 3CC10591
  4E26CC81 4E27CC82 4E31CC83 710011EF 54FFFECC 6E21D400 6E23D442 6E22D400 6E30DC00 3C810440 8B030821 71001084
  54FFFC8C B84046F6 ;
\ ( shares rows stride count n out -- ) the sum of all rows, each times its share
\ ldp w5,w4,[x23],#8; ldp w3,w1,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x1; add x2,x20,x22; sxtw x3,w3;
\ 1: cmp w5,#16; b.lt 3f; mov x10,x0; mov x11,x1; mov w12,w4; movi v0.4s,#0; movi v1.4s,#0; movi v2.4s,#0; movi
\ v3.4s,#0; 2: ld1r {v16.4s},[x10],#4; ldp q4,q5,[x11]; ldp q6,q7,[x11,#32]; add x11,x11,x3; fmla
\ v0.4s,v4.4s,v16.4s; fmla v1.4s,v5.4s,v16.4s; fmla v2.4s,v6.4s,v16.4s; fmla v3.4s,v7.4s,v16.4s; subs w12,w12,#1;
\ b.ne 2b; stp q0,q1,[x2],#32; stp q2,q3,[x2],#32; add x1,x1,#64; subs w5,w5,#16; b.ne 1b; b 5f; 3: mov x10,x0; mov
\ x11,x1; mov w12,w4; movi v0.4s,#0; 4: ld1r {v16.4s},[x10],#4; ldr q4,[x11]; add x11,x11,x3; fmla
\ v0.4s,v4.4s,v16.4s; subs w12,w12,#1; b.ne 4b; str q0,[x2],#16; add x1,x1,#16; subs w5,w5,#4; b.gt 3b; 5: ldr
\ w22,[x23],#4;
CODE MIX
 28C112E5 28C106E3 B84046E0 8B000280 8B010281 8B160282 93407C63 710040BF 5400030B AA0003EA AA0103EB 2A0403EC
  4F000400 4F000401 4F000402 4F000403 4DDFC950 AD401564 AD411D66 8B03016B 4E30CC80 4E30CCA1 4E30CCC2 4E30CCE3
  7100058C 54FFFEE1 AC810440 AC810C42 91010021 710040A5 54FFFD21 1400000F AA0003EA AA0103EB 2A0403EC 4F000400
  4DDFC950 3DC00164 8B03016B 4E30CC80 7100058C 54FFFF61 3C810440 91004021 710010A5 54FFFE6C B84046F6 ;
\ ( x turns n out -- ) pairs a b turned by the pairs cos sin: a * cos - b * sin, a * sin + b * cos. n by 8
\ ldp w1,w2,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x2,x20,x2; add x3,x20,x22; 1: ld2 {v0.4s,v1.4s},[x0],#32;
\ ld2 {v2.4s,v3.4s},[x2],#32; fmul v4.4s,v0.4s,v2.4s; fmul v5.4s,v0.4s,v3.4s; fmls v4.4s,v1.4s,v3.4s; fmla
\ v5.4s,v1.4s,v2.4s; st2 {v4.4s,v5.4s},[x3],#32; subs w1,w1,#8; b.gt 1b; ldr w22,[x23],#4;
CODE TURN
 28C10AE1 B84046E0 8B000280 8B020282 8B160283 4CDF8800 4CDF8842 6E22DC04 6E23DC05 4EA3CC24 4E22CC25 4C9F8864
  71002021 54FFFF0C B84046F6 ;
\ ( x turns n y -- ) a, b: the halves of x, n pairs each. y: a + b, (a - b) turned, for each pair
\ ldp w1,w2,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x2,x20,x2; add x3,x20,x22; add x4,x0,w1,uxtw #3; 1: ld2
\ {v0.4s,v1.4s},[x0],#32; ld2 {v2.4s,v3.4s},[x4],#32; ld2 {v4.4s,v5.4s},[x2],#32; fadd v16.4s,v0.4s,v2.4s; fadd
\ v17.4s,v1.4s,v3.4s; fsub v0.4s,v0.4s,v2.4s; fsub v1.4s,v1.4s,v3.4s; fmul v18.4s,v0.4s,v4.4s; fmul
\ v19.4s,v0.4s,v5.4s; fmls v18.4s,v1.4s,v5.4s; fmla v19.4s,v1.4s,v4.4s; st4 {v16.4s,v17.4s,v18.4s,v19.4s},[x3],#64;
\ subs w1,w1,#4; b.gt 1b; ldr w22,[x23],#4;
CODE FFT-STEP
 28C10AE1 B84046E0 8B000280 8B020282 8B160283 8B214C04 4CDF8800 4CDF8882 4CDF8844 4E22D410 4E23D431 4EA2D400
  4EA3D421 6E24DC12 6E25DC13 4EA5CC32 4E24CC33 4C9F0870 71001021 54FFFE6C B84046F6 ;
\ ( x n out -- ) a * a + b * b of n pairs
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x2,x20,x22; 1: ld2 {v0.4s,v1.4s},[x0],#32; fmul v0.4s,v0.4s,v0.4s; fmla
\ v0.4s,v1.4s,v1.4s; str q0,[x2],#16; subs w1,w1,#4; b.gt 1b; ldr w22,[x23],#4;
CODE POWERS
 28C102E1 8B000280 8B160282 4CDF8800 6E20DC00 4E21CC20 3C810440 71001021 54FFFF6C B84046F6 ;
\ ( x n least -- ) the logarithm, of least if a number is below it
\ ldp w1,w0,[x23],#8; add x0,x20,x0; dup v16.4s,w22; v17 = 3F3504F3; v18 = 3F800000; v19 = 3F317218; v20 = 3D9021BB;
\ v21 = BDEBD1B8; v22 = 3DEF251A; v23 = BDFE5D4F; v24 = 3E11E9BF; v25 = BE2AAE50; v26 = 3E4CCEAC; v27 = BE7FFFFC;
\ v28 = 3EAAAAAA; 1: ldr q0,[x0]; fmax v0.4s,v0.4s,v16.4s; sub v1.4s,v0.4s,v17.4s; sshr v1.4s,v1.4s,#23; shl
\ v2.4s,v1.4s,#23; sub v0.4s,v0.4s,v2.4s; scvtf v1.4s,v1.4s; fsub v0.4s,v0.4s,v18.4s; mov v2.16b,v21.16b; fmla
\ v2.4s,v20.4s,v0.4s; mov v3.16b,v22.16b; fmla v3.4s,v2.4s,v0.4s; mov v2.16b,v23.16b; fmla v2.4s,v3.4s,v0.4s; mov
\ v3.16b,v24.16b; fmla v3.4s,v2.4s,v0.4s; mov v2.16b,v25.16b; fmla v2.4s,v3.4s,v0.4s; mov v3.16b,v26.16b; fmla
\ v3.4s,v2.4s,v0.4s; mov v2.16b,v27.16b; fmla v2.4s,v3.4s,v0.4s; mov v3.16b,v28.16b; fmla v3.4s,v2.4s,v0.4s; fmul
\ v4.4s,v0.4s,v0.4s; fmul v3.4s,v3.4s,v0.4s; fmul v3.4s,v3.4s,v4.4s; movi v5.4s,#0x3F,lsl #24; fmls
\ v3.4s,v4.4s,v5.4s; fadd v0.4s,v0.4s,v3.4s; fmla v0.4s,v1.4s,v19.4s; str q0,[x0],#16; subs w1,w1,#4; b.gt 1b; ldr
\ w22,[x23],#4;
CODE LOGS
 28C102E1 8B000280 4E040ED0 52809E69 72A7E6A9 4E040D31 52800009 72A7F009 4E040D32 528E4309 72A7E629 4E040D33
  52843769 72A7B209 4E040D34 529A3709 72B7BD69 4E040D35 5284A349 72A7BDE9 4E040D36 528BA9E9 72B7BFC9 4E040D37
  529D37E9 72A7C229 4E040D38 5295CA09 72B7C549 4E040D39 5299D589 72A7C989 4E040D3A 529FFF89 72B7CFE9 4E040D3B
  52955549 72A7D549 4E040D3C 3DC00000 4E30F400 6EB18401 4F290421 4F375422 6EA28400 4E21D821 4EB2D400 4EB51EA2
  4E20CE82 4EB61EC3 4E20CC43 4EB71EE2 4E20CC62 4EB81F03 4E20CC43 4EB91F22 4E20CC62 4EBA1F43 4E20CC43 4EBB1F62
  4E20CC62 4EBC1F83 4E20CC43 6E20DC04 6E20DC63 6E24DC63 4F0167E5 4EA5CC83 4E23D400 4E33CC20 3C810400 71001021
  54FFFBEC B84046F6 ;
\ ( from n out -- ) 16 bits with sign, 32768 becomes 1
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x2,x20,x22; 1: ldr d0,[x0],#8; sshll v0.4s,v0.4h,#0; scvtf v0.4s,v0.4s,#15;
\ str q0,[x2],#16; subs w1,w1,#4; b.gt 1b; ldr w22,[x23],#4;
CODE SAMPLES>FLOATS
 28C102E1 8B000280 8B160282 FC408400 0F10A400 4F31E400 3C810440 71001021 54FFFF6C B84046F6 ;
\ ( from n to -- )
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x2,x20,x22; 1: ldr q0,[x0],#16; str q0,[x2],#16; subs w1,w1,#4; b.gt 1b;
\ ldr w22,[x23],#4;
CODE COPIED
 28C102E1 8B000280 8B160282 3CC10400 3C810440 71001021 54FFFFAC B84046F6 ;
\ ( a n -- )
\ ldr w0,[x23],#4; add x0,x20,x0; movi v0.4s,#0; 1: str q0,[x0],#16; subs w22,w22,#4; b.gt 1b; ldr w22,[x23],#4;
CODE CLEARED
 B84046E0 8B000280 4F000400 3C810400 710012D6 54FFFFCC B84046F6 ;

\ --- memory ---
VARIABLE FREE-AT                     \ what is free begins here
: ROOM-FOR ( bytes -- a ) FREE-AT @ 3F + -40 AND SWAP OVER + FREE-AT ! ;
: STRIDE   ( n -- bytes ) 3 + -4 AND 4 * ;   \ from row to row
: FOURS    ( n -- n ) 3 + -4 AND ;
VARIABLE SCRATCHES                   \ 4000 for each of 6 cores
: SCRATCH  ( core -- a ) 4000 * SCRATCHES @ + ;

\ --- the file: see tools/weights.js ---
VARIABLE NET   VARIABLE PACKED       \ PACKED: for each tensor where its packed weights are, or 0
: HASHED   ( hash a u -- hash ) FOR COUNT ROT 21 * + SWAP NEXT DROP ;
: NAMED    ( a u -- hash ) 1505 ROT ROT HASHED ;
: #TENSORS ( -- n ) NET @ 8 + @ ;
: ENTRY    ( hash -- a | 0 )
  NET @ C0 + #TENSORS FOR 2DUP @ = IF NIP R> DROP EXIT THEN 20 + NEXT 2DROP 0 ;
: TENSOR   ( hash -- a ) ENTRY DUP 0= IF S" a layer is missing in the file" ERROR THEN ;
: NUMBERS-OF ( entry -- a ) 10 + @ NET @ + ;
: FLOATS-OF ( hash -- a ) TENSOR NUMBERS-OF ;
: PACKED-OF ( entry -- a ) NET @ C0 + - 3 RSHIFT PACKED @ + ;
: PACK-NET ( -- )
  #TENSORS 4 * ROOM-FOR PACKED !  NET @ C0 +  #TENSORS FOR
    DUP 4 + @ 1 = IF
      DUP 8 + @ OVER C + @ 2DUP WEIGHTS-SIZE ROOM-FOR    ( e rows cols to )
      3 PICK OVER SWAP PACKED-OF !  3 PICK NUMBERS-OF 3 PICK 3 PICK 3 PICK PACK-WEIGHTS  2DROP DROP
    ELSE 0 OVER PACKED-OF ! THEN 20 + NEXT DROP ;

\ --- time ---
VARIABLE LAPPED   CREATE LAPS 20 ALLOT
: LAP      ( kind -- ) TICKS DUP LAPPED @ -  SWAP LAPPED !  SWAP 4 * LAPS + +! ;   \ since the last one
: .LAP     ( kind a u -- ) CR TYPE SPACE 4 * LAPS + @ HZ 3E8 / U/MOD NIP U. ." ms" ;
: ALL-LAPS ( -- )
  BASE @ DECIMAL  0 S" sound to log-mel" .LAP  1 S" two convolutions at the start" .LAP  2 S" matrices: to int8" .LAP
  3 S" matrices: products" .LAP  4 S" matrices: to floats" .LAP  5 S" attention without its matrices" .LAP
  6 S" depthwise convolution" .LAP  7 S" norms, swish, sums" .LAP  CR BASE ! ;

\ --- a word for each step of time, on all cores ---
VARIABLE EACH-XT   VARIABLE #EACH   VARIABLE NEXT-ONE
: EACH-JOB ( core -- )
  FLOATS-ON BEGIN NEXT-ONE CLAIM DUP #EACH @ < WHILE OVER EACH-XT @ EXECUTE REPEAT 2DROP ;
: EACH     ( n xt -- ) EACH-XT ! #EACH ! 0 NEXT-ONE !  ['] EACH-JOB EVERYWHERE ;   \ xt ( i core -- )

\ --- matrices ---
VARIABLE D-IN   VARIABLE D-OUT   VARIABLE D-STEPS   VARIABLE D-COLS   VARIABLE D-ROWS
VARIABLE D-BYTES   VARIABLE D-SCALES   VARIABLE D-GAINS   VARIABLE D-BIAS
: >BYTES   ( i core -- )
  DROP DUP D-COLS @ STRIDE * D-IN @ +  D-COLS @ FOURS  2 PICK D-COLS @ FOURS * D-BYTES @ +  QUANT
  SWAP 4 * D-SCALES @ + ! ;
: >FLOATS  ( i core -- )
  DROP DUP D-ROWS @ STRIDE * D-OUT @ +  DUP D-ROWS @ FOURS D-GAINS @ D-BIAS @   ( i out out n gains bias )
  5 PICK 4 * D-SCALES @ + @  5 PICK SUMS>FLOATS 2DROP ;
: DENSE    ( in name steps out -- )  \ out = in * weights + bias
  D-OUT !  D-STEPS !  SWAP D-IN !  FREE-AT @ >R  7 LAP
  DUP TENSOR DUP 8 + @ D-ROWS !  DUP C + @ D-COLS !  DUP 14 + @ NET @ + D-GAINS !  PACKED-OF @
  SWAP S" .bias" HASHED ENTRY DUP IF NUMBERS-OF ELSE DROP D-ROWS @ STRIDE ROOM-FOR DUP D-ROWS @ CLEARED THEN D-BIAS !
  D-STEPS @ FOURS 4 * ROOM-FOR D-SCALES !  D-STEPS @ D-COLS @ FOURS * ROOM-FOR D-BYTES !
  D-STEPS @ D-COLS @ STEPS-SIZE ROOM-FOR
  D-STEPS @ ['] >BYTES EACH
  D-BYTES @ D-COLS @ FOURS D-STEPS @ D-COLS @ 4 PICK PACK-STEPS  2 LAP
  D-STEPS @ ROT D-OUT @ D-ROWS @ STRIDE MULTIPLY  3 LAP
  D-STEPS @ ['] >FLOATS EACH  4 LAP
  R> FREE-AT ! ;

\ --- a network's state: STEPS rows of WIDTH numbers at X; Y and Z are for work, up to 4 * WIDTH wide ---
VARIABLE X   VARIABLE Y   VARIABLE Z   VARIABLE STEPS   VARIABLE WIDTH   VARIABLE PREFIX
: LAYER    ( a u -- name ) PREFIX @ ROT ROT HASHED ;
: ROW      ( i a -- a ) SWAP WIDTH @ STRIDE * + ;
VARIABLE N-GAIN   VARIABLE N-BIAS   VARIABLE N-OUT
: NORM-ROW ( i core -- ) DROP DUP X @ ROW WIDTH @ N-GAIN @ N-BIAS @ 4 PICK N-OUT @ ROW NORM DROP ;
: NORMED   ( name out -- )           \ of X
  N-OUT !  DUP S" .weight" HASHED FLOATS-OF N-GAIN !  S" .bias" HASHED FLOATS-OF N-BIAS !  STEPS @ ['] NORM-ROW EACH ;
VARIABLE G-WIDTH                     \ of the rows at Z
: SWISH-ROW ( i core -- ) DROP G-WIDTH @ STRIDE * Z @ + DUP G-WIDTH @ FOURS 2 PICK GATE ;
: SWISH    ( width -- ) G-WIDTH !  STEPS @ ['] SWISH-ROW EACH ;
VARIABLE A-FROM   VARIABLE A-SHARE
: ADD-ROW  ( i core -- ) DROP DUP A-FROM @ ROW A-SHARE @ WIDTH @ 3 PICK X @ ROW ADD-SCALED DROP ;
: ADDED    ( from share -- ) A-SHARE ! A-FROM !  STEPS @ ['] ADD-ROW EACH  7 LAP ;   \ to X
3F800000 CONSTANT ONE   3F000000 CONSTANT HALF

\ --- the parts of a Conformer block ---
: FEED     ( norm a b -- )           \ names: wider, swish, back; half of it is added
  ROT Y @ NORMED  SWAP Y @ SWAP STEPS @ Z @ DENSE
  WIDTH @ 4 * SWISH  Z @ SWAP STEPS @ Y @ DENSE  Y @ HALF ADDED ;
VARIABLE HEADS   VARIABLE H-WIDTH   VARIABLE H-FACTOR   VARIABLE TURNS
: PART     ( step head which -- a )  \ which: 0 question, 1 key, 2 value; at Z
  HEADS @ * + H-WIDTH @ 4 * *  SWAP WIDTH @ 3 * STRIDE * + Z @ + ;
: TURN-ROW ( i core -- )             \ questions and keys, by their place in time
  DROP HEADS @ 2* FOR DUP R@ 1- 0 PART  OVER H-WIDTH @ 4 * * TURNS @ +  H-WIDTH @  2 PICK TURN NEXT DROP ;
: LEAST    ( scores -- )             \ behind the last step nothing is heard
  STEPS @ FOURS STEPS @ - FOR F149F2CA OVER STEPS @ R@ + 1- 4 * + ! NEXT DROP ;
: LOOK-ROW ( i core -- )
  SCRATCH  HEADS @ FOR               ( i scores )
    OVER R@ 1- 0 PART  0 R@ 1- 1 PART  WIDTH @ 3 * STRIDE  STEPS @ H-WIDTH @ H-FACTOR @ 6 PICK DOTS
    DUP LEAST  DUP STEPS @ FOURS SOFTMAX
    DUP 0 R@ 1- 2 PART  WIDTH @ 3 * STRIDE  STEPS @ H-WIDTH @  6 PICK Y @ ROW R@ 1- H-WIDTH @ 4 * * +  MIX
  NEXT 2DROP ;
: MAKE-TURNS ( steps -- )            \ each row is the one before, turned by one step
  H-WIDTH @ 4 * * ROOM-FOR TURNS !
  H-WIDTH @ 1 RSHIFT FOR ONE R@ 1- 8 * TURNS @ + 2DUP ! 4 + 0 SWAP ! DROP NEXT ;
: FILL-TURNS ( steps -- )
  1- TURNS @ SWAP FOR  DUP S" rotary" NAMED FLOATS-OF H-WIDTH @  3 PICK H-WIDTH @ 4 * +  TURN  H-WIDTH @ 4 * + NEXT DROP ;
: ATTEND   ( norm qkv o -- )         \ names
  ROT Y @ NORMED  SWAP Y @ SWAP STEPS @ Z @ DENSE
  STEPS @ ['] TURN-ROW EACH  STEPS @ ['] LOOK-ROW EACH  5 LAP
  Y @ SWAP STEPS @ Z @ DENSE  Z @ ONE ADDED ;
VARIABLE K-WEIGHTS   VARIABLE K-BIAS   VARIABLE K-PLACES
: GLU-ROW  ( i core -- )             \ the second half of Z's row says how much of the first goes on
  DROP DUP WIDTH @ 2* STRIDE * Z @ +  DUP WIDTH @ 4 * +  WIDTH @  3 PICK Y @ ROW GATE DROP ;
: DEEP-ROW ( i core -- )             \ each number from those of its channel nearby in time
  DROP DUP Z @ ROW  K-BIAS @ WIDTH @ 2 PICK COPIED
  K-PLACES @ FOR                     ( i out )
    OVER R@ 1- + K-PLACES @ 1 RSHIFT -  DUP STEPS @ U< IF
      Y @ ROW  R@ 1- WIDTH @ 4 * * K-WEIGHTS @ +  WIDTH @ 3 PICK MUL-ADD
    ELSE DROP THEN
  NEXT 2DROP ;
: CONVOLVE ( norm pw1 dw pw2 -- )    \ names
  >R >R  SWAP Y @ NORMED  Y @ SWAP STEPS @ Z @ DENSE  STEPS @ ['] GLU-ROW EACH  7 LAP
  R> DUP S" .bias" HASHED FLOATS-OF K-BIAS !  TENSOR DUP 8 + @ K-PLACES !  NUMBERS-OF K-WEIGHTS !
  STEPS @ ['] DEEP-ROW EACH  6 LAP  WIDTH @ SWISH
  Z @ R> STEPS @ Y @ DENSE  Y @ ONE ADDED ;

\ --- pictures: rows of C-HIGH places with channels each; 3 x 3 places become one, every second one ---
VARIABLE C-IN   VARIABLE C-STEPS   VARIABLE C-HIGH   VARIABLE C-EACH   VARIABLE C-OUT   VARIABLE CHANNELS   VARIABLE C-XT
: FROM-ONE ( in weights out -- ) >R SWAP @ CHANNELS @ R> ADD-SCALED ;     \ one channel becomes many
: EACH-OWN ( in weights out -- ) CHANNELS @ SWAP MUL-ADD ;                \ each channel for itself
: C-PLACE  ( out row place -- )      \ the 9, if they are in the picture
  9 FOR
    2DUP 2* R@ 1- 3 U/MOD DROP + 1-  SWAP 2* R@ 1- 3 U/MOD NIP + 1-   ( out row place x y )
    DUP C-STEPS @ U< 2 PICK C-HIGH @ U< AND IF
      C-HIGH @ * + C-EACH @ * C-IN @ +  R@ 1- CHANNELS @ STRIDE * K-WEIGHTS @ +  4 PICK C-XT @ EXECUTE
    ELSE 2DROP THEN
  NEXT 2DROP DROP ;
: C-ROW    ( row core -- )
  DROP C-HIGH @ 1+ 1 RSHIFT FOR
    DUP C-HIGH @ 1+ 1 RSHIFT * R@ 1- + CHANNELS @ STRIDE * C-OUT @ +  ( row out )
    K-BIAS @ CHANNELS @ 2 PICK COPIED  DUP 2 PICK R@ 1- C-PLACE  DROP
  NEXT DROP ;
: HALVED   ( in steps high name xt -- out )   \ to (steps + 1) / 2 and (high + 1) / 2
  C-XT !  DUP S" .bias" HASHED FLOATS-OF K-BIAS !  TENSOR DUP C + @ CHANNELS !  NUMBERS-OF K-WEIGHTS !
  C-HIGH !  C-STEPS !  C-IN !  C-XT @ ['] FROM-ONE = IF 4 ELSE CHANNELS @ STRIDE THEN C-EACH !
  C-STEPS @ 1+ 1 RSHIFT  DUP C-HIGH @ 1+ 1 RSHIFT * CHANNELS @ STRIDE * ROOM-FOR C-OUT !  ['] C-ROW EACH  C-OUT @ ;
VARIABLE R-WIDTH   VARIABLE R-AT
: RELU-ROW ( i core -- ) DROP R-WIDTH @ 4 * * R-AT @ + R-WIDTH @ RELU ;
: RELUS    ( a steps width -- ) R-WIDTH ! SWAP R-AT ! ['] RELU-ROW EACH ;

\ --- sound: each 160 samples the logarithm of the power in some bands of frequency ---
VARIABLE SOUND   VARIABLE #SOUND   VARIABLE BANDS   VARIABLE MEL
VARIABLE M-WINDOW   VARIABLE M-TURNS   VARIABLE M-BANK   VARIABLE M-MUL   VARIABLE M-ADD
CREATE ORDER 404 ALLOT               \ where FFT-STEP leaves frequency k: its 9 bits backwards
: BACKWARDS ( n -- n ) 0 9 FOR 2* OVER 1 AND + SWAP 1 RSHIFT SWAP NEXT NIP ;
: FILL-ORDER ( -- ) 101 FOR R@ 1- DUP BACKWARDS 4 * SWAP 4 * ORDER + ! NEXT ;
FILL-ORDER
: >SOUND   ( samples n -- )          \ as floats, 200 more at each end, as in a mirror
  DUP #SOUND !  DUP 19C + STRIDE ROOM-FOR 320 + SOUND !  FOURS SOUND @ SAMPLES>FLOATS
  C8 FOR  SOUND @ R@ 4 * + @  SOUND @ R@ 4 * - !
    SOUND @ #SOUND @ 1- 4 * +  DUP R@ 4 * - @  SWAP R@ 4 * + !  NEXT ;
: FRAME    ( i -- a ) A0 * C8 - 4 * SOUND @ + ;
: MEL-ROW  ( i core -- )
  SCRATCH  DUP 800 CLEARED  OVER FRAME M-WINDOW @ 190 3 PICK 2000 + DUP >R  DUP 190 CLEARED MUL-ADD  R>   ( i a b )
  190 FOR DUP R@ 1- 4 * + @  2 PICK R@ 1- 8 * + ! NEXT
  OVER 1000 +                        ( i a b to ) \ now from a to a + 1000, and so on
  NIP 9 FOR  OVER  9 R@ - 800 * M-TURNS @ +  100  3 PICK FFT-STEP  SWAP NEXT      ( i result other )
  OVER 200 2 PICK POWERS  NIP        ( i powers )
  DUP 2000 + SWAP OVER 104 CLEARED     ( i row powers )
  101 FOR DUP R@ 1- 4 * ORDER + @ + @  2 PICK R@ 1- 4 * + ! NEXT DROP
  DUP M-BANK @ 410 BANDS @ 104 ONE 6 PICK 800 + DOTS  800 +      ( i bands )
  DUP BANDS @ 2EDBE6FF LOGS
  SWAP BANDS @ STRIDE * MEL @ +  M-ADD @ BANDS @ 2 PICK COPIED  M-MUL @ SWAP BANDS @ SWAP MUL-ADD ;
: >MEL     ( samples n -- a steps )
  >SOUND  S" mel.window" NAMED FLOATS-OF M-WINDOW !  S" mel.turns" NAMED FLOATS-OF M-TURNS !
  S" mel.bank" NAMED TENSOR DUP 8 + @ BANDS ! NUMBERS-OF M-BANK !
  S" mel.mul" NAMED FLOATS-OF M-MUL !  S" mel.add" NAMED FLOATS-OF M-ADD !
  #SOUND @ A0 U/MOD NIP 1+  DUP BANDS @ STRIDE * ROOM-FOR MEL !  DUP ['] MEL-ROW EACH  MEL @ SWAP ;

\ --- letters: the best piece of each step, once; 0 is none ---
: F<       ( a b -- f )              \ floats as whole numbers: below 0 the order is the other way round
  DUP 0< IF 7FFFFFFF XOR THEN SWAP DUP 0< IF 7FFFFFFF XOR THEN SWAP < ;
: BEST     ( a n -- i ) 0 SWAP FOR 2DUP 4 * + @  2 PICK R@ 1- 4 * + @ F< IF DROP R@ 1- THEN NEXT NIP ;
CREATE HEARD 400 ALLOT   VARIABLE HEARD#
: PIECE,   ( i -- )
  S" pieces" NAMED FLOATS-OF SWAP FOR COUNT + NEXT COUNT
  DUP HEARD# @ + 400 > IF 2DROP EXIT THEN  DUP >R HEARD HEARD# @ + SWAP MOVE R> HEARD# +! ;
: >TEXT    ( scores steps n -- a u )
  0 HEARD# !  0 SWAP ROT FOR         ( scores last n )
    2 PICK OVER BEST  DUP 1 > IF DUP 3 PICK = 0= IF DUP PIECE, THEN THEN
    ROT DROP SWAP  ROT OVER STRIDE + ROT ROT
  NEXT 2DROP DROP  HEARD HEARD# @ ;

\ --- tiny-eco: two convolutions, 4 blocks, 8 at half the speed, 4 ---
VARIABLE FROM-X   VARIABLE FROM-STEPS
: POOL-ROW ( i core -- )             \ the mean of two steps; the last one twice if it is alone
  DROP DUP X @ ROW DUP WIDTH @ CLEARED  SWAP 2* DUP FROM-X @ ROW HALF WIDTH @ 4 PICK ADD-SCALED
  1+ FROM-STEPS @ 1- MIN FROM-X @ ROW HALF WIDTH @ 3 PICK ADD-SCALED DROP ;
: TWICE-ROW ( i core -- ) DROP DUP 1 RSHIFT FROM-X @ ROW ONE WIDTH @ 3 PICK X @ ROW ADD-SCALED DROP ;
: BLOCK    ( n -- )                  \ its names begin so
  S" encoder.blocks." NAMED SWAP A U/MOD ?DUP IF 30 + ROT 21 * + SWAP THEN 30 + SWAP 21 * +  2E SWAP 21 * + PREFIX !
  S" n1" LAYER S" ff1.a" LAYER S" ff1.b" LAYER FEED
  S" n2" LAYER S" att.qkv" LAYER S" att.o" LAYER ATTEND
  S" n3" LAYER S" conv.pw1" LAYER S" conv.dw" LAYER S" conv.pw2" LAYER CONVOLVE
  S" n4" LAYER S" ff2.a" LAYER S" ff2.b" LAYER FEED
  S" n5" LAYER X @ NORMED  7 LAP ;
: BLOCKS   ( from n -- ) FOR DUP BLOCK 1+ NEXT DROP ;
: ENCODE   ( mel steps -- scores steps )
  50 S" encoder.sub.conv.conv.0" NAMED ['] FROM-ONE HALVED  C-STEPS @ 1+ 1 RSHIFT
  2DUP A00 RELUS  28 S" encoder.sub.conv.conv.2" NAMED ['] EACH-OWN HALVED  C-STEPS @ 1+ 1 RSHIFT STEPS !  1 LAP
  STEPS @ 14 * FOURS 40 STRIDE * ROOM-FOR  SWAP OVER  S" encoder.sub.conv.conv.3" NAMED STEPS @ 14 * ROT DENSE
  DUP STEPS @ 500 RELUS
  A0 WIDTH !  4 HEADS !  28 H-WIDTH !  28 1/SQRT H-FACTOR !
  STEPS @ FOURS WIDTH @ STRIDE * ROOM-FOR X !  STEPS @ FOURS WIDTH @ 4 * STRIDE * DUP ROOM-FOR Y ! ROOM-FOR Z !
  STEPS @ MAKE-TURNS  STEPS @ FILL-TURNS
  S" encoder.sub.out" NAMED STEPS @ X @ DENSE
  0 4 BLOCKS
  X @ FROM-X !  STEPS @ FROM-STEPS !  STEPS @ 1+ 1 RSHIFT STEPS !  STEPS @ WIDTH @ STRIDE * ROOM-FOR X !
  STEPS @ ['] POOL-ROW EACH  4 8 BLOCKS
  X @ FROM-X @ X ! FROM-X !  FROM-STEPS @ STEPS !  STEPS @ ['] TWICE-ROW EACH  C 4 BLOCKS
  X @ S" encoder.head" NAMED STEPS @ Z @ DENSE  Z @ STEPS @ ;
: LISTEN   ( samples n -- a u ) >MEL  0 LAP  ENCODE  100 >TEXT ;

\ --- all before this gets hidden ---
FREE-AT CONSTANT NET-MEMORY
: LOAD-NET ( file -- )
  DUP @ 53545746 = OVER 4 + @ 2 = AND 0= IF DROP S" no file of weights" ERROR THEN
  NET !  18000 ROOM-FOR SCRATCHES !  FLOATS-ON  PACK-NET ;
: HEAR     ( samples n -- a u )
  DUP 271000 > IF 2DROP S" longer than 160 s" ERROR THEN  DUP 190 < IF DROP 0 EXIT THEN
  LAPS 20 ERASE  TICKS LAPPED !  FLOATS-ON  FREE-AT @ >R  ['] LISTEN CATCH  R> FREE-AT !  THROW ;
: .LAPS    ( -- ) ALL-LAPS ;
S" NET-MEMORY" FIND !  -1 SEEN !
NATIVE-OFF
