\ math.fth: arithmetic with IEEE floats in cells, as in Quake's files and its QuakeC, and
\ with vectors, which are addresses of 3 floats. Machine code for AArch64. This Quake is
\ written from id Software's source (WinQuake, GPL version 2), so quake/ is under it too.
\ W22 is the top of the stack, X23 the rest, X20 the base that addresses count from.
HEX
\ allows floating point: mov x0,#300000; msr cpacr_el1,x0; isb
CODE FPU-ON D2A00600 D5181040 D5033FDF ;
FPU-ON

\ --- floats. A pop comes first where there is one, as stitch.fth can join it to a push ---
\ ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fadd s0,s0,s1; fmov w22,s0
CODE F+ B84046E0 1E270000 1E2702C1 1E212800 1E260016 ;
\ ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fsub s0,s0,s1; fmov w22,s0
CODE F- B84046E0 1E270000 1E2702C1 1E213800 1E260016 ;
\ ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fmul s0,s0,s1; fmov w22,s0
CODE F* B84046E0 1E270000 1E2702C1 1E210800 1E260016 ;
\ ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fdiv s0,s0,s1; fmov w22,s0
CODE F/ B84046E0 1E270000 1E2702C1 1E211800 1E260016 ;
\ ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fcmp s0,s1; csetm w22,mi
CODE F< B84046E0 1E270000 1E2702C1 1E212000 5A9F53F6 ;
\ ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fcmp s0,s1; csetm w22,eq
CODE F= B84046E0 1E270000 1E2702C1 1E212000 5A9F13F6 ;
\ ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fmin s0,s0,s1; fmov w22,s0
CODE FMIN B84046E0 1E270000 1E2702C1 1E215800 1E260016 ;
\ ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fmax s0,s0,s1; fmov w22,s0
CODE FMAX B84046E0 1E270000 1E2702C1 1E214800 1E260016 ;
\ fmov s0,w22; fsqrt s0,s0; fmov w22,s0
CODE FSQRT 1E2702C0 1E21C000 1E260016 ;
\ ( n -- f ): scvtf s0,w22; fmov w22,s0
CODE S>F 1E2202C0 1E260016 ;
\ ( f -- n ) toward 0, as C: fmov s0,w22; fcvtzs w22,s0
CODE F>S 1E2702C0 1E380016 ;
\ ( f -- n ): fmov s0,w22; fcvtms w22,s0
CODE FLOOR 1E2702C0 1E300016 ;
\ ( f -- n ): fmov s0,w22; fcvtps w22,s0
CODE CEIL 1E2702C0 1E280016 ;
: FNEGATE  80000000 XOR ;
: FABS     7FFFFFFF AND ;
: F>       SWAP F< ;
: F0<      0 F< ;
: F0=      2* 0= ;                       \ 0 and -0
3F800000 CONSTANT 1.0
: TENTHS   ( f n -- f ) FOR 41200000 F/ NEXT ;
VARIABLE PLACES                          \ behind the point, or -1 before it
: DIGITS   ( a u -- n )
  -1 PLACES !  0 SWAP FOR                ( a n )
    SWAP COUNT DUP 2E = IF DROP SWAP 0 PLACES ! ELSE
      30 - ROT A * +  PLACES @ 1+ IF 1 PLACES +! THEN THEN
  NEXT NIP ;
: F#       ( "number" -- f ) \ F# -12.5 is a float in the source, always decimal
  PARSE-NAME OVER C@ 2D = DUP >R IF STEP THEN
  DIGITS S>F PLACES @ 0 MAX TENTHS  R> IF FNEGATE THEN
  STATE @ IF [COMPILE] LITERAL THEN ; IMMEDIATE

\ --- angles in radians, in doubles ---
\ ( f -- sine cosine ) less its whole turns, exp(ia) = 1 + ia/1 (1 + ia/2 (1 + ia/3 ( ...:
\ fmov s0,w22; fcvt d0,s0; ldr d1,2f; fdiv d2,d0,d1; frintn d2,d2; fmsub d0,d2,d1,d0; mov w0,#1A;
\ fmov d1,#1.0; fmov d4,d1; movi d2,#0; 1: scvtf d3,w0; fdiv d3,d0,d3; fmsub d5,d3,d2,d4;
\ fmul d2,d3,d1; fmov d1,d5; subs w0,w0,#1; b.ne 1b; fcvt s2,d2; fcvt s1,d1; str s2,[x23,#-4]!;
\ fmov w22,s1; ret; 2: .quad 0x401921FB54442D18
CODE SINCOS
  1E2702C0 1E22C000 5C000281 1E611802 1E644042 1F418040 52800340 1E6E1001 1E604024 2F00E402
  1E620003 1E631803 1F429065 1E610862 1E6040A1 71000400 54FFFF41 1E624042 1E624021 BC1FCEE2
  1E260036 D65F03C0 54442D18 401921FB ;
\ ( y x -- angle ) with t the smaller by the larger and z = tt/(1+tt): z/t (1 + 2/3 z (1 + 4/5 z
\ (1 + ...: ldr s0,[x23],#4; fmov s1,w22; fcvt d0,s0; fcvt d1,s1; fabs d2,d0; fabs d3,d1;
\ fmin d4,d2,d3; fmax d5,d2,d3; fcmp d5,#0.0; b.eq 3f; fdiv d4,d4,d5; fmov d7,#1.0;
\ fmul d5,d4,d4; fadd d6,d5,d7; fdiv d4,d4,d6; fdiv d5,d5,d6; fmov d6,d7; mov w0,#3C; 1:
\ scvtf d16,w0; add w1,w0,#1; scvtf d17,w1; fdiv d16,d16,d17; fmul d16,d16,d5;
\ fmadd d6,d6,d16,d7; subs w0,w0,#2; b.ne 1b; fmul d4,d4,d6; ldr d5,4f; fadd d6,d5,d5;
\ fcmp d2,d3; b.ls 2f; fsub d4,d5,d4; 2: fcmp d1,#0.0; b.ge 3f; fsub d4,d6,d4; 3: fcmp d0,#0.0;
\ fneg d5,d4; fcsel d4,d5,d4,mi; fcvt s4,d4; fmov w22,s4; ret; 4: .quad 0x3FF921FB54442D18
CODE FATAN2
  BC4046E0 1E2702C1 1E22C000 1E22C021 1E60C002 1E60C023 1E635844 1E634845 1E6020A8 54000340
  1E651884 1E6E1007 1E640885 1E6728A6 1E661884 1E6618A5 1E6040E6 52800780 1E620010 11000401
  1E620031 1E711A10 1E650A10 1F501CC6 71000800 54FFFF21 1E660884 5C0001C5 1E6528A6 1E632040
  54000049 1E6438A4 1E602028 5400004A 1E6438C4 1E602008 1E614085 1E644CA4 1E624084 1E260096
  D65F03C0 54442D18 3FF921FB ;
: RADIANS  ( degrees -- f ) 3C8EFA35 F* ;
: DEGREES  ( radians -- f ) 42652EE1 F* ;

\ --- vectors ---
\ ( a -- x y z ): add x0,x20,x22; ldp w1,w2,[x0]; ldr w22,[x0,#8]; stp w2,w1,[x23,#-8]!
CODE V@ 8B160280 29400801 B9400816 29BF06E2 ;
\ ( x y z a -- ): add x0,x20,x22; ldp w3,w2,[x23],#8; ldp w1,w22,[x23],#8; stp w1,w2,[x0];
\ str w3,[x0,#8]
CODE V! 8B160280 28C10AE3 28C15AE1 29000801 B9000803 ;
\ ( from to -- ): ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x22; ldr x2,[x0]; ldr w3,[x0,#8];
\ str x2,[x1]; str w3,[x1,#8]; ldr w22,[x23],#4
CODE V>V B84046E0 8B000280 8B160281 F9400002 B9400803 F9000022 B9000823 B84046F6 ;
\ ( a b to -- ): ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; add x2,x20,x22; ldr d0,[x0];
\ ldr s1,[x0,#8]; ldr d2,[x1]; ldr s3,[x1,#8]; fadd v0.2s,v0.2s,v2.2s; fadd s1,s1,s3;
\ str d0,[x2]; str s1,[x2,#8]; ldr w22,[x23],#4
CODE V+
  28C102E1 8B000280 8B010281 8B160282 FD400000 BD400801 FD400022 BD400823 0E22D400 1E232821
  FD000040 BD000841 B84046F6 ;
\ ( a b to -- ): ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; add x2,x20,x22; ldr d0,[x0];
\ ldr s1,[x0,#8]; ldr d2,[x1]; ldr s3,[x1,#8]; fsub v0.2s,v0.2s,v2.2s; fsub s1,s1,s3;
\ str d0,[x2]; str s1,[x2,#8]; ldr w22,[x23],#4
CODE V-
  28C102E1 8B000280 8B010281 8B160282 FD400000 BD400801 FD400022 BD400823 0EA2D400 1E233821
  FD000040 BD000841 B84046F6 ;
\ ( a f b to -- ) to = a * f + b: ldp w1,w2,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0;
\ add x1,x20,x1; add x3,x20,x22; fmov s4,w2; ldr d0,[x0]; ldr s1,[x0,#8]; ldr d2,[x1];
\ ldr s3,[x1,#8]; fmla v2.2s,v0.2s,v4.s[0]; fmadd s3,s1,s4,s3; str d2,[x3]; str s3,[x3,#8];
\ ldr w22,[x23],#4
CODE V*+
  28C10AE1 B84046E0 8B000280 8B010281 8B160283 1E270044 FD400000 BD400801 FD400022 BD400823
  0F841002 1F040C23 FD000062 BD000863 B84046F6 ;
\ ( a f to -- ): ldp w2,w0,[x23],#8; add x0,x20,x0; add x3,x20,x22; fmov s4,w2; ldr d0,[x0];
\ ldr s1,[x0,#8]; fmul v0.2s,v0.2s,v4.s[0]; fmul s1,s1,s4; str d0,[x3]; str s1,[x3,#8];
\ ldr w22,[x23],#4
CODE V*
  28C102E2 8B000280 8B160283 1E270044 FD400000 BD400801 0F849000 1E240821 FD000060 BD000861
  B84046F6 ;
\ ( a b -- f ): ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x22; ldp s0,s1,[x0]; ldr s2,[x0,#8];
\ ldp s3,s4,[x1]; ldr s5,[x1,#8]; fmul s0,s0,s3; fmadd s0,s1,s4,s0; fmadd s0,s2,s5,s0;
\ fmov w22,s0
CODE V.
  B84046E0 8B000280 8B160281 2D400400 BD400802 2D401023 BD400825 1E230800 1F040020 1F050040
  1E260016 ;
\ ( a b to -- ) cross product: ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; add x2,x20,x22;
\ ldp s0,s1,[x0]; ldr s2,[x0,#8]; ldp s3,s4,[x1]; ldr s5,[x1,#8]; fmul s6,s1,s5;
\ fmsub s6,s2,s4,s6; fmul s7,s2,s3; fmsub s7,s0,s5,s7; fmul s16,s0,s4; fmsub s16,s1,s3,s16;
\ stp s6,s7,[x2]; str s16,[x2,#8]; ldr w22,[x23],#4
CODE VX
  28C102E1 8B000280 8B010281 8B160282 2D400400 BD400802 2D401023 BD400825 1E250826 1F049846
  1E230847 1F059C07 1E240810 1F03C030 2D001C46 BD000850 B84046F6 ;
\ ( point plane -- f ) how far: point . normal - the 4th float there: ldr w0,[x23],#4;
\ add x0,x20,x0; add x1,x20,x22; ldp s0,s1,[x0]; ldr s2,[x0,#8]; ldp s3,s4,[x1];
\ ldp s5,s6,[x1,#8]; fmul s0,s0,s3; fmadd s0,s1,s4,s0; fmadd s0,s2,s5,s0; fsub s0,s0,s6;
\ fmov w22,s0
CODE ABOVE
  B84046E0 8B000280 8B160281 2D400400 BD400802 2D401023 2D411825 1E230800 1F040020 1F050040
  1E263800 1E260016 ;
: VLENGTH  ( a -- f ) DUP V. FSQRT ;
: VUNIT    ( a -- length ) \ makes its length 1, or leaves it 0
  DUP VLENGTH DUP F0= IF NIP ELSE 2DUP 1.0 SWAP F/ OVER V* NIP THEN ;
: ALL+     ( x y z f -- x y z ) >R R@ F+ ROT R@ F+ ROT R> F+ ROT ;
\ ( a b to -- ) 4 x 4 matrices, 4 columns each: first b, then a: ldp w1,w0,[x23],#8;
\ add x0,x20,x0; add x1,x20,x1; add x2,x20,x22; ldp q0,q1,[x0]; ldp q2,q3,[x0,#20]; mov w3,#4; 1:
\ ldr q4,[x1],#10; fmul v5.4s,v0.4s,v4.s[0]; fmla v5.4s,v1.4s,v4.s[1]; fmla v5.4s,v2.4s,v4.s[2];
\ fmla v5.4s,v3.4s,v4.s[3]; str q5,[x2],#10; subs w3,w3,#1; b.ne 1b; ldr w22,[x23],#4
CODE M*M
  28C102E1 8B000280 8B010281 8B160282 AD400400 AD410C02 52800083 3CC10424 4F849005 4FA41025
  4F841845 4FA41865 3C810445 71000463 54FFFF21 B84046F6 ;
\ --- whole numbers ---
\ ( .. n -- .. x ) 0 is the top: ldr w22,[x23,w22,uxtw #2]
CODE PICK B8765AF6 ;
\ ( n n -- n ): ldr w0,[x23],#4; mul w22,w0,w22
CODE * B84046E0 1B167C16 ;
\ ( n n -- n ) as C divides: ldr w0,[x23],#4; sdiv w22,w0,w22
CODE S/ B84046E0 1AD60C16 ;
\ ( n count -- n ) keeps the sign: ldr w0,[x23],#4; asr w22,w0,w22
CODE >> B84046E0 1AD62816 ;
\ ( a -- u ): add w0,w20,w22; ldrh w22,[x0]
CODE W@ 0B160280 79400016 ;
\ ( a -- n ) with its sign: add w0,w20,w22; ldrsh w22,[x0]
CODE SW@ 0B160280 79C00016 ;
\ ( n a -- ) 2 bytes: ldr w0,[x23],#4; add x1,x20,x22; strh w0,[x1]; ldr w22,[x23],#4
CODE W! B84046E0 8B160281 79000020 B84046F6 ;
\ ( a n c -- ): ldp w1,w0,[x23],#8; add x0,x20,x0; b 2f; 1: strb w22,[x0],#1; 2: subs w1,w1,#1;
\ b.ge 1b; ldr w22,[x23],#4
CODE FILL 28C102E1 8B000280 14000002 38001416 71000421 54FFFFCA B84046F6 ;
\ ( from to n -- ) bytes, upwards: mov w2,w22; ldp w1,w0,[x23],#8; ldr w22,[x23],#4;
\ add x0,x20,x0; add x1,x20,x1; b 2f; 1: ldrb w3,[x0],#1; strb w3,[x1],#1; 2: subs w2,w2,#1;
\ b.ge 1b
CODE COPIED
  2A1603E2 28C102E1 B84046F6 8B000280 8B010281 14000003 38401403 38001423 71000442 54FFFFAA ;
: +F!      ( f a -- ) DUP >R @ F+ R> ! ;
: 2SWAP    ( a b c d -- c d a b ) ROT >R ROT R> ;
