\ IRQ borrows r10 until the next word boundary. Only the virtual timer is enabled.
\ push {r0,r1}; ldr r0,1f; ldr r1,[r0,#12]; ldr r10,2f; mcr p15,0,r10,c14,c3,0; isb;
\ str r1,[r0,#16]; ldr r10,3f; pop {r0,r1}; subs pc,lr,#4; 1: .word 0; 2: .word 0; 3: .word 0
CODE TIMER E92D0003 E59F001C E590100C E59FA018 EE0EAF13 F57FF06F E5801010 E59FA00C E8BD0003
  E25EF004 00000000 00000000 00000000 ;
\ sub r10,lr,#48; ldr r0,1f; add pc,r10,#8; 1: .word 0
CODE DETOUR E24EA030 E59F0000 E28AF008 00000000 ;
\ mcr p15,0,r4,c14,c3,0; mov r0,#1; mcr p15,0,r0,c14,c3,1; ldr r4,[r5],#4
CODE COUNTDOWN EE0E4F13 E3A00001 EE0E0F33 E4954004 ;
\ cpsie i
CODE EI F1080080 ;
\ cpsid i
CODE DI F10C0080 ;
10A000 CONSTANT BAD
: FAULT ." CPU fault" BAD @ IF
    BAD @ 800 AND IF ." : write to " ELSE ." : read of " THEN BAD 4 + @ PHYS U.
  THEN FAIL ;
\ Data abort supplies DFSR and DFAR. Other vectors set syndrome to zero.
\ mov r0,#0; b 1f; mrc p15,0,r0,c5,c0,0; 1: mrc p15,0,r1,c6,c0,0; cpsid i,#19;
\ mrc p15,0,r2,c12,c0,0; sub r2,r2,#4096; stm r2,{r0,r1}; sub r8,r2,#0x100000; sub r8,r8,#0xa000;
\ sub lr,r8,#0xf00; sub r10,lr,#48; add r5,r8,#0xe8000; add r6,r8,#0xf8000; ldr r9,2f; ldr r3,3f;
\ ldr r4,[r8,r3]; add r4,r4,#1; str r4,[r8,r3]; cmp r4,#8; ldrhs r9,4f; cpsie i; bx r10;
\ 2: .word 0; 3: .word 0; 4: .word 0
CODE OOPS E3A00000 EA000000 EE150F10 EE161F10 F10E0093 EE1C2F10 E2422A01 E8820003 E2428601
  E2488A0A E248EC0F E24EA030 E288593A E288693E E59F901C E59F301C E7984003 E2844001
  E7884003 E3540008 259F900C F1080080 E12FFF1A 00000000 00000000 00000000 ;
: INTERRUPTS
  DI 0 IN> ! 0 OUT> ! 0 CTL ! 0 HOLD ! 0 LATE !
  ['] FAULT ['] OOPS 60 + !  FAULTS ['] OOPS 64 + !  ['] BYE ['] OOPS 68 + !
  ['] TICK ['] DETOUR 10 + !
  GICC ORIGIN + ['] TIMER 2C + !  HZ 12 / ['] TIMER 30 + !
  ['] DETOUR 4 + ORIGIN + ['] TIMER 34 + !
  ['] OOPS HANDLE-ALL  ['] OOPS 8 + 4 HANDLE  ['] TIMER 6 HANDLE
  ['] TIMER HERE SYNC HANDLERS
  20 FOR -1 GICD 17C + R@ 4 * + ! NEXT      \ off with all the loader used
  0 GICD 400 + VTIMER -4 AND + !  1 VTIMER LSHIFT GICD 100 + !
  1 GICD !  FF GICC 4 + !  1 GICC !
  1 COUNTDOWN EI ;
INTERRUPTS
