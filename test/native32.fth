HEX
1 CONSTANT EVERY
50000000 PHYS CONSTANT NOWHERE
\ ldr r0,[r5],#4; eor r0,r0,r4,asr #3; mul r4,r0,r0
CODE MIX E4950004 E02001C4 E0040090 ;
\ clz r4,r4
CODE CLZ E16F4F14 ;
\ ldr r0,[r5],#4; smull r1,r2,r0,r4; lsr r4,r1,#16; orr r4,r4,r2,lsl #16
CODE MYF* E4950004 E0C21490 E1A04821 E1844802 ;
\ ldr r0,[r5],#4; sdiv r4,r0,r4
CODE MY/ E4950004 E714F410 ;
\ ldrsh r4,[r8,r4]
CODE 2W@ E19840F4 ;
\ ldm r5!,{r0,r1}; add r0,r0,r1; add r4,r0,r4
CODE SUM3 E8B50003 E0800001 E0804004 ;
\ ldr r0,[r5],#4; add r0,r8,r0; mov r1,#0; cmp r4,#0; beq 2f; 1: strb r1,[r0],#1; subs r4,r4,#1; bne 1b; 2: ldr r4,[r5],#4
CODE ZERO32 E4950004 E0880000 E3A01000 E3540000 0A000002 E4C01001 E2544001 1AFFFFFC E4954004 ;

\ add r0,r8,r4; mov r1,#256; mov r2,#31; mov r4,#0; 1: subs r1,r1,#1; ldrb r3,[r0,r1]; mla r4,r2,r4,r3; bne 1b
CODE CRC32 E0880004 E3A01C01 E3A0201F E3A04000 E2511001 E7D03001 E0243492 1AFFFFFB ;

\ AREA in native.fth is rewritten for every triple. Keep it off QEMU's code pages.
HERE FFF + -1000 AND DP !
