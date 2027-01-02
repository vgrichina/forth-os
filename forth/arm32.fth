\ A32. r4 top, r5 data, r6 return, r8 base, r9 IP, r10 next. Keep lr for bx lr.
: OP,      ( a u -- ) 2DUP NUMBER >R OVER 8 = R> AND IF , 2DROP ELSE DROP ERROR-HOOK THEN ;
: CODE     ['] OP, MACHINE E12FFF1E , REVEAL ;
\ add r1,r8,r4; ldm r5!,{r0,r4}; add r0,r8,r0; bic r0,r0,#15; 1: mcr p15,0,r0,c7,c11,1;
\ add r0,r0,#16; cmp r0,r1; blo 1b; dsb; mcr p15,0,r0,c7,c5,0; dsb; isb
CODE SYNC E0881004 E8B50011 E0880000 E3C0000F EE070F3B E2800010 E1500001 3AFFFFFB F57FF04F
  EE070F15 F57FF04F F57FF06F ;
: CODE CODE LATEST @ HERE SYNC ;
\ ldr r0,[r5],#4; eor r4,r0,r4
CODE XOR E4950004 E0204004 ;
\ ldr r0,[r5],#4; cmp r0,r4; mov r4,#0; mvnlt r4,#0
CODE < E4950004 E1500004 E3A04000 B3E04000 ;
\ ldr r0,[r5],#4; lsl r4,r0,r4
CODE LSHIFT E4950004 E1A04410 ;
\ ldr r0,[r5],#4; lsr r4,r0,r4
CODE RSHIFT E4950004 E1A04430 ;
\ ( lo hi u -- rem quot ) fast for hi=0, otherwise shift in one bit per step. Overflow gives 0 -1.
\ ldr r1,[r5],#4; ldr r0,[r5]; cmp r1,r4; bhs 3f; cmp r1,#0; bne 1f; udiv r2,r0,r4;
\ mls r1,r2,r4,r0; mov r4,r2; b 4f; 1: mov r2,#32; 2: adds r0,r0,r0; adcs r1,r1,r1; cmpcc r1,r4;
\ subcs r1,r1,r4; adc r0,r0,#0; subs r2,r2,#1; bne 2b; mov r4,r0; b 4f; 3: mov r1,#0; mvn r4,#0;
\ 4: str r1,[r5]
CODE UM/MOD E4951004 E5950000 E1510004 2A00000F E3510000 1A000003 E732F410 E0610492 E1A04002
  EA00000B E3A02020 E0900000 E0B11001 31510004 20411004 E2A00000 E2522001 1AFFFFF8
  E1A04000 EA000001 E3A01000 E3E04000 E5851000 ;
\ sub r0,r5,r8; str r4,[r5,#-4]!; mov r4,r0
CODE SP@ E0450008 E5254004 E1A04000 ;
\ add r5,r8,r4; ldr r4,[r5,#-4]
CODE SP! E0885004 E5154004 ;
\ str r4,[r5,#-4]!; sub r4,r6,r8; add r4,r4,#4
CODE RP@ E5254004 E0464008 E2844004 ;
\ ldr r0,[r6]; add r6,r8,r4; str r0,[r6,#-4]!; ldr r4,[r5],#4
CODE RP! E5960000 E0886004 E5260004 E4954004 ;
\ str r4,[r5,#-4]!; mov r4,r8
CODE ORIGIN E5254004 E1A04008 ;
: PHYS ORIGIN - ;
\ str r4,[r5,#-4]!; mrrc p15,1,r4,r0,c14
CODE TICKS E5254004 EC504F1E ;
\ str r4,[r5,#-4]!; mrc p15,0,r4,c14,c0,0
CODE HZ E5254004 EE1E4F10 ;
: MS FOR TICKS BEGIN DUP TICKS SWAP - HZ 0 3E8 UM/MOD NIP U< 0= UNTIL DROP NEXT ;
10B000 CONSTANT VECTORS
: HANDLE ( xt vector -- ) 4 * VECTORS + >R 4 + ORIGIN + R@ 20 + ! E59FF018 R> ! ;  \ ldr pc,[pc,#24]
: HANDLE-ALL 8 FOR DUP R@ 1- HANDLE NEXT DROP ;
\ add r0,r8,r4; mcr p15,0,r0,c12,c0,0; cps #18; mov sp,r0; cps #19; isb; ldr r4,[r5],#4
CODE VBAR! E0880004 EE0C0F10 F1020012 E1A0D000 F1020013 F57FF06F E4954004 ;
: HANDLERS VECTORS DUP 40 + SYNC VECTORS VBAR! ;
\ Short descriptors, domain 0 client. Invalidate boot area before enabling caches.
\ add r0,r8,r4; add r1,r8,#0x200000; sub r2,r8,#4096; 1: mcr p15,0,r2,c7,c6,1; add r2,r2,#16;
\ cmp r2,r1; blo 1b; dsb; mov r1,#0; mcr p15,0,r1,c2,c0,2; mcr p15,0,r0,c2,c0,0; mov r1,#1;
\ mcr p15,0,r1,c3,c0,0; mcr p15,0,r1,c8,c7,0; mcr p15,0,r1,c7,c5,0; dsb; isb;
\ mrc p15,0,r1,c1,c0,0; orr r1,r1,#5; orr r1,r1,#4096; mcr p15,0,r1,c1,c0,0; isb; ldr r4,[r5],#4
CODE MMU E0880004 E2881602 E2482A01 EE072F36 E2822010 E1520001 3AFFFFFB F57FF04F E3A01000
  EE021F50 EE020F10 E3A01001 EE031F10 EE081F17 EE071F15 F57FF04F F57FF06F EE111F10
  E3811005 E3811A01 EE011F10 F57FF06F E4954004 ;
: CORE!   ! ;
