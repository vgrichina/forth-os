\ crypto64.fth: machine code for the slow parts of crypto.fth, on ARM. Load it right after that.
\   QUICK ( -- ) all of it that this CPU has; done when this is loaded. PLAIN goes back to Forth
\   CPU-HAS U.  tells what it has: with 1 in bits 12 to 15 SHA-256, with 2 in bits 4 to 7 AES and PMULL.
\ The arithmetic takes 64 bits at a time and works on every ARMv8. Again nothing depends on secrets but values:
\ no jumps, no addresses. The vector registers keep what was last in them.
HEX

\ M-PRODUCT ( a b modulus -- carry ) to its place for products, up to once the modulus too much
\ add x3,x20,x22; ldr w1,[x23],#4; ldr w0,[x23],#4; add x1,x20,x1; add x0,x20,x0
\ ldp w6,w4,[x3]; ldr x5,[x3,#8]; ldr w7,[x3,#16]; add x6,x20,x6; add x7,x20,x7; lsr w4,w4,#1; mov w3,w4; mov x9,x7
\ 0: str xzr,[x9],#8; subs w3,w3,#1; b.ne 0b; mov x8,#0; mov w3,w4
\ 1: ldr x9,[x1],#8; ldr x10,[x0]; ldr x13,[x7]; mul x11,x10,x9; umulh x12,x10,x9; adds x11,x11,x13; cinc x12,x12,cs
\ mul x10,x11,x5; ldr x13,[x6]; mul x14,x13,x10; umulh x13,x13,x10; adds x14,x14,x11; cinc x13,x13,cs; mov x14,#1
\ 2: ldr x15,[x0,x14,lsl #3]; ldr x16,[x7,x14,lsl #3]; mul x11,x15,x9; umulh x15,x15,x9
\ adds x11,x11,x16; cinc x15,x15,cs; adds x11,x11,x12; cinc x12,x15,cs
\ ldr x15,[x6,x14,lsl #3]; mul x16,x15,x10; umulh x15,x15,x10
\ adds x11,x11,x16; cinc x15,x15,cs; adds x11,x11,x13; cinc x13,x15,cs
\ add x15,x7,x14,lsl #3; stur x11,[x15,#-8]; add x14,x14,#1; cmp x14,x4; b.ne 2b
\ adds x12,x12,x13; cset x13,cs; adds x12,x12,x8; cinc x8,x13,cs; str x12,[x15]; subs w3,w3,#1; b.ne 1b; mov w22,w8
CODE M-PRODUCT
  8B160283 B84046E1 B84046E0 8B010281 8B000280 29401066 F9400465 B9401067 8B060286 8B070287 53017C84 2A0403E3
  AA0703E9 F800853F 71000463 54FFFFC1 D2800008 2A0403E3 F8408429 F940000A F94000ED 9B097D4B 9BC97D4C AB0D016B
  9A8C358C 9B057D6A F94000CD 9B0A7DAE 9BCA7DAD AB0B01CE 9A8D35AD D280002E F86E780F F86E78F0 9B097DEB 9BC97DEF
  AB10016B 9A8F35EF AB0C016B 9A8F35EC F86E78CF 9B0A7DF0 9BCA7DEF AB10016B 9A8F35EF AB0D016B 9A8F35ED 8B0E0CEF
  F81F81EB 910005CE EB0401DF 54FFFDA1 AB0D018C 9A9F37ED AB08018C 9A8D35A8 F90001EC 71000463 54FFFB01 2A0803F6 ;

\ M-SUM ( a b modulus -- carry ) the same for a + b
\ add x3,x20,x22; ldr w1,[x23],#4; ldr w0,[x23],#4; add x1,x20,x1; add x0,x20,x0
\ ldr w4,[x3,#4]; ldr w7,[x3,#16]; add x7,x20,x7; lsr w4,w4,#1; adds xzr,xzr,xzr
\ 1: ldr x9,[x0],#8; ldr x10,[x1],#8; adcs x9,x9,x10; str x9,[x7],#8; sub w4,w4,#1; cbnz w4,1b; cset w22,cs
CODE M-SUM
  8B160283 B84046E1 B84046E0 8B010281 8B000280 B9400464 B9401067 8B070287 53017C84 AB1F03FF F8408409 F840842A
  BA0A0129 F80084E9 51000484 35FFFF64 1A9F37F6 ;

\ M-REDUCE ( carry to modulus -- ) from there, less the modulus if that is not below 0
\ add x3,x20,x22; ldr w2,[x23],#4; ldr w8,[x23],#4; add x2,x20,x2
\ ldp w6,w4,[x3]; ldr w7,[x3,#16]; add x6,x20,x6; add x7,x20,x7; lsr w4,w4,#1; mov w3,w4; mov x9,x7; mov x11,x2; cmp xzr,xzr
\ 1: ldr x12,[x9],#8; ldr x13,[x6],#8; sbcs x12,x12,x13; str x12,[x11],#8; sub w3,w3,#1; cbnz w3,1b; sbcs x8,x8,xzr
\ 2: ldr x12,[x7],#8; ldr x13,[x2]; csel x12,x13,x12,cs; str x12,[x2],#8; sub w4,w4,#1; cbnz w4,2b; ldr w22,[x23],#4
CODE M-REDUCE
  8B160283 B84046E2 B84046E8 8B020282 29401066 B9401067 8B060286 8B070287 53017C84 2A0403E3 AA0703E9 AA0203EB
  EB1F03FF F840852C F84084CD FA0D018C F800856C 51000463 35FFFF63 FA1F0108 F84084EC F940004D 9A8C21AC F800844C
  51000484 35FFFF64 B84046F6 ;

\ M-LESS ( a b to modulus -- ) a - b, and the modulus if that is below 0
\ add x3,x20,x22; ldr w2,[x23],#4; ldr w1,[x23],#4; ldr w0,[x23],#4; add x2,x20,x2; add x1,x20,x1; add x0,x20,x0
\ ldp w6,w4,[x3]; add x6,x20,x6; lsr w4,w4,#1; mov w3,w4; mov x7,x2; cmp xzr,xzr
\ 1: ldr x9,[x0],#8; ldr x10,[x1],#8; sbcs x9,x9,x10; str x9,[x7],#8; sub w3,w3,#1; cbnz w3,1b; csetm x8,cc; adds xzr,xzr,xzr
\ 2: ldr x9,[x2]; ldr x10,[x6],#8; and x10,x10,x8; adcs x9,x9,x10; str x9,[x2],#8; sub w4,w4,#1; cbnz w4,2b; ldr w22,[x23],#4
CODE M-LESS
  8B160283 B84046E2 B84046E1 B84046E0 8B020282 8B010281 8B000280 29401066 8B060286 53017C84 2A0403E3 AA0203E7
  EB1F03FF F8408409 F840842A FA0A0129 F80084E9 51000463 35FFFF63 DA9F23E8 AB1F03FF F9400049 F84084CA 8A08014A
  BA0A0129 F8008449 51000484 35FFFF44 B84046F6 ;

\ M-INVERSE ( modulus -- ) -1 / modulus for 64 bits
\ add x3,x20,x22; ldr w0,[x3]; ldr x0,[x20,x0]; mov x1,x0; mov w2,#5; mov x5,#2
\ 1: msub x4,x0,x1,x5; mul x1,x1,x4; subs w2,w2,#1; b.ne 1b; neg x1,x1; str x1,[x3,#8]; ldr w22,[x23],#4
CODE M-INVERSE
  8B160283 B9400060 F8606A80 AA0003E1 528000A2 D2800045 9B019404 9B047C21 71000442 54FFFFA1 CB0103E1 F9000461
  B84046F6 ;
: FAST-M* ( a b to -- ) >R MODULUS M-PRODUCT R> MODULUS M-REDUCE ;
: FAST-M+ ( a b to -- ) >R MODULUS M-SUM R> MODULUS M-REDUCE ;
: FAST-M- ( a b to -- ) MODULUS M-LESS ;
: FAST-INV ( -- ) MODULUS M-INVERSE ;

\ CPU-HAS ( -- n ) ID_AA64ISAR0_EL1: AES in bits 4 to 7 (2: PMULL too), SHA-256 in C to F
\ str w22,[x23,#-4]!; mrs x22,id_aa64isar0_el1; mov w22,w22
CODE CPU-HAS B81FCEF6 D5380616 2A1603F6 ;

\ V-ON ( -- ) allows the vector registers, on this core
\ mov x0,#0x300000; msr cpacr_el1,x0; isb
CODE V-ON D2A00600 D5181040 D5033FDF ;

\ SHA-BLOCKS ( state a n constants -- )
\ add x3,x20,x22; ldr w2,[x23],#4; ldr w1,[x23],#4; ldr w0,[x23],#4; ldr w22,[x23],#4; add x1,x20,x1; add x0,x20,x0
\ cbz w2,9f; ld1 {v0.4s,v1.4s},[x0]
\ 1: ld1 {v4.16b-v7.16b},[x1],#64; rev32 v4.16b,v4.16b; rev32 v5.16b,v5.16b; rev32 v6.16b,v6.16b; rev32 v7.16b,v7.16b
\ mov v2.16b,v0.16b; mov v3.16b,v1.16b; mov x4,x3; mov w5,#16
\ 2: ldr q16,[x4],#16; add v16.4s,v16.4s,v4.4s; mov v17.16b,v2.16b; sha256h q2,q3,v16.4s; sha256h2 q3,q17,v16.4s
\ sha256su0 v4.4s,v5.4s; sha256su1 v4.4s,v6.4s,v7.4s; mov v17.16b,v4.16b; mov v4.16b,v5.16b; mov v5.16b,v6.16b; mov v6.16b,v7.16b
\ mov v7.16b,v17.16b; subs w5,w5,#1; b.ne 2b; add v0.4s,v0.4s,v2.4s; add v1.4s,v1.4s,v3.4s; subs w2,w2,#1; b.ne 1b
\ st1 {v0.4s,v1.4s},[x0]
\ 9:
CODE SHA-BLOCKS
  8B160283 B84046E2 B84046E1 B84046E0 B84046F6 8B010281 8B000280 340003C2 4C40A800 4CDF2024 6E200884 6E2008A5
  6E2008C6 6E2008E7 4EA01C02 4EA11C23 AA0303E4 52800205 3CC10490 4EA48610 4EA21C51 5E104062 5E105223 5E2828A4
  5E0760C4 4EA41C91 4EA51CA4 4EA61CC5 4EA71CE6 4EB11E27 710004A5 54FFFE61 4EA28400 4EA38421 71000442 54FFFCC1
  4C00A800 ;

\ AES-BLOCKS ( schedule a n nonce -- ) counts on in the nonce's last cell
\ add x4,x20,x22; ldr w2,[x23],#4; ldr w1,[x23],#4; ldr w0,[x23],#4; ldr w22,[x23],#4; add x1,x20,x1; add x0,x20,x0
\ add x3,x0,#0x50; ld1 {v16.16b-v19.16b},[x3],#64; ld1 {v20.16b-v23.16b},[x3],#64; ld1 {v24.16b-v26.16b},[x3]
\ ldr q0,[x4]; ldr w5,[x4,#12]; cbz w2,9f
\ 1: rev w6,w5; mov v0.s[3],w6; add w5,w5,#1; mov v1.16b,v0.16b
\ aese v1.16b,v16.16b; aesmc v1.16b,v1.16b; aese v1.16b,v17.16b; aesmc v1.16b,v1.16b; aese v1.16b,v18.16b; aesmc v1.16b,v1.16b
\ aese v1.16b,v19.16b; aesmc v1.16b,v1.16b; aese v1.16b,v20.16b; aesmc v1.16b,v1.16b; aese v1.16b,v21.16b; aesmc v1.16b,v1.16b
\ aese v1.16b,v22.16b; aesmc v1.16b,v1.16b; aese v1.16b,v23.16b; aesmc v1.16b,v1.16b; aese v1.16b,v24.16b; aesmc v1.16b,v1.16b
\ aese v1.16b,v25.16b; eor v1.16b,v1.16b,v26.16b; ldr q2,[x1]; eor v2.16b,v2.16b,v1.16b; str q2,[x1],#16; subs w2,w2,#1; b.ne 1b
\ str w5,[x4,#12]
\ 9: movi v1.2d,#0
CODE AES-BLOCKS
  8B160284 B84046E2 B84046E1 B84046E0 B84046F6 8B010281 8B000280 91014003 4CDF2070 4CDF2074 4C406078 3DC00080
  B9400C85 340003E2 5AC008A6 4E1C1CC0 110004A5 4EA01C01 4E284A01 4E286821 4E284A21 4E286821 4E284A41 4E286821
  4E284A61 4E286821 4E284A81 4E286821 4E284AA1 4E286821 4E284AC1 4E286821 4E284AE1 4E286821 4E284B01 4E286821
  4E284B21 6E3A1C21 3DC00022 6E211C42 3C810422 71000442 54FFFC81 B9000C85 6F00E401 ;

\ GHASH-BLOCKS ( schedule a n sum -- ) the bits turned round, so that x^128 is 87
\ add x3,x20,x22; ldr w2,[x23],#4; ldr w1,[x23],#4; ldr w0,[x23],#4; ldr w22,[x23],#4; add x1,x20,x1; add x0,x20,x0; cbz w2,9f
\ ldr q0,[x3]; rev64 v0.16b,v0.16b; ext v0.16b,v0.16b,v0.16b,#8; rbit v0.16b,v0.16b
\ ldr q1,[x0,#0x40]; rev64 v1.16b,v1.16b; ext v1.16b,v1.16b,v1.16b,#8; rbit v1.16b,v1.16b
\ mov w4,#0x87; dup v7.2d,x4; ext v2.16b,v1.16b,v1.16b,#8; movi v16.2d,#0
\ 1: ldr q3,[x1],#16; rbit v3.16b,v3.16b; eor v0.16b,v0.16b,v3.16b
\ pmull v4.1q,v0.1d,v1.1d; pmull2 v5.1q,v0.2d,v1.2d; pmull v3.1q,v0.1d,v2.1d; pmull2 v6.1q,v0.2d,v2.2d; eor v3.16b,v3.16b,v6.16b
\ ext v6.16b,v16.16b,v3.16b,#8; eor v4.16b,v4.16b,v6.16b; ext v6.16b,v3.16b,v16.16b,#8; eor v5.16b,v5.16b,v6.16b
\ pmull2 v6.1q,v5.2d,v7.2d; ext v3.16b,v6.16b,v16.16b,#8; eor v5.16b,v5.16b,v3.16b; ext v3.16b,v16.16b,v6.16b,#8
\ eor v4.16b,v4.16b,v3.16b; pmull v6.1q,v5.1d,v7.1d; eor v0.16b,v4.16b,v6.16b; subs w2,w2,#1; b.ne 1b
\ rbit v0.16b,v0.16b; rev64 v0.16b,v0.16b; ext v0.16b,v0.16b,v0.16b,#8; str q0,[x3]
\ 9:
CODE GHASH-BLOCKS
  8B160283 B84046E2 B84046E1 B84046E0 B84046F6 8B010281 8B000280 340004C2 3DC00060 4E200800 6E004000 6E605800
  3DC01001 4E200821 6E014021 6E605821 528010E4 4E080C87 6E014022 6F00E410 3CC10423 6E605863 6E231C00 0EE1E004
  4EE1E005 0EE2E003 4EE2E006 6E261C63 6E034206 6E261C84 6E104066 6E261CA5 4EE7E0A6 6E1040C3 6E231CA5 6E064203
  6E231C84 0EE7E0A6 6E261C80 71000442 54FFFD81 6E605800 4E200800 6E004000 3D800060 ;

\ V-WIPE ( -- ) enables SIMD if needed and clears vector registers used for crypto (v0..v7, v16..v31)
CODE V-WIPE
  D2A00600 D5181040 D5033FDF
  6F00E400 6F00E401 6F00E402 6F00E403 6F00E404 6F00E405 6F00E406 6F00E407 6F00E410 6F00E411 6F00E412 6F00E413
  6F00E414 6F00E415 6F00E416 6F00E417 6F00E418 6F00E419 6F00E41A 6F00E41B 6F00E41C 6F00E41D 6F00E41E 6F00E41F ;

\ ESSIV-ENC64 ( schedule lo hi addr -- ) ARMv8 CE AES-256 IV + 512B AES-128-CBC encrypt
CODE ESSIV-ENC64
  8B160281 28C10EE4 28C15AE0 8B000280 6F00E400 4E041C60 4E0C1C80 910FC002 4CDF2050 4CDF2054 4CDF2058 4C40605C
  4E284A00 4E286800 4E284A20 4E286800 4E284A40 4E286800 4E284A60 4E286800 4E284A80 4E286800 4E284AA0 4E286800
  4E284AC0 4E286800 4E284AE0 4E286800 4E284B00 4E286800 4E284B20 4E286800 4E284B40 4E286800 4E284B60 4E286800
  4E284B80 4E286800 4E284BA0 6E3E1C00 910D0002 4CDF2050 4CDF2054 4C406058 52800405 3DC00021 6E211C00 4E284A00
  4E286800 4E284A20 4E286800 4E284A40 4E286800 4E284A60 4E286800 4E284A80 4E286800 4E284AA0 4E286800 4E284AC0
  4E286800 4E284AE0 4E286800 4E284B00 4E286800 4E284B20 6E3A1C00 3C810420 710004A5 54FFFD01 ;

\ ESSIV-DEC64 ( schedule lo hi addr -- ) ARMv8 CE AES-256 IV + 512B AES-128-CBC decrypt
CODE ESSIV-DEC64
  8B160281 28C10EE4 28C15AE0 8B000280 6F00E400 4E041C60 4E0C1C80 910FC002 4CDF2050 4CDF2054 4CDF2058 4C40605C
  4E284A00 4E286800 4E284A20 4E286800 4E284A40 4E286800 4E284A60 4E286800 4E284A80 4E286800 4E284AA0 4E286800
  4E284AC0 4E286800 4E284AE0 4E286800 4E284B00 4E286800 4E284B20 4E286800 4E284B40 4E286800 4E284B60 4E286800
  4E284B80 4E286800 4E284BA0 6E3E1C00 910D0002 4CDF2050 4CDF2054 4C406058 4E287A31 4E287A52 4E287A73 4E287A94
  4E287AB5 4E287AD6 4E287AF7 4E287B18 4E287B39 52800405 3DC00022 4EA21C41 4E285B41 4E287821 4E285B21 4E287821
  4E285B01 4E287821 4E285AE1 4E287821 4E285AC1 4E287821 4E285AA1 4E287821 4E285A81 4E287821 4E285A61 4E287821
  4E285A41 4E287821 4E285A21 6E301C21 6E201C21 4EA21C40 3C810421 710004A5 54FFFCC1 ;

: FAST-SHA ( state a n -- ) V-ON K256 SHA-BLOCKS ;
: FAST-CTR ( schedule a n -- ) V-ON GCM-IV AES-BLOCKS ;
: FAST-GHASH ( schedule a n -- ) V-ON G-ACC GHASH-BLOCKS ;
: FAST-ESSIV-ENC ( schedule lo hi addr -- ) V-ON ESSIV-ENC64 V-WIPE ;
: FAST-ESSIV-DEC ( schedule lo hi addr -- ) V-ON ESSIV-DEC64 V-WIPE ;
: QUICK    ( -- )
  PLAIN  ['] FAST-M* 'M* !  ['] FAST-M+ 'M+ !  ['] FAST-M- 'M- !  ['] FAST-INV 'M-INV !
  CPU-HAS F000 AND IF ['] FAST-SHA 'BLOCKS256 ! THEN
  CPU-HAS F0 AND DUP IF
    ['] FAST-CTR 'CTR !  ['] FAST-ESSIV-ENC 'ESSIV-ENC !  ['] FAST-ESSIV-DEC 'ESSIV-DEC !
  THEN  10 > IF ['] FAST-GHASH 'GHASH ! THEN ;
QUICK
