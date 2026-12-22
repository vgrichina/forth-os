\ A32 NEON, unaligned normal memory. All addresses are offsets. Forward copy.
\ NFILL ( dst bytes value -- )
\ ldr r2,[r5],#4; ldr r1,[r5],#4; add r1,r8,r1; vdup.8 q0,r4; cmp r2,#16; blo 2f;
\ 1: vst1.8 {d0,d1},[r1]!; sub r2,r2,#16; cmp r2,#16; bhs 1b; 2: cmp r2,#0; beq 4f;
\ 3: strb r4,[r1],#1; subs r2,r2,#1; bne 3b; 4: ldr r4,[r5],#4
CODE NFILL E4952004 E4951004 E0881001 EEE04B10 E3520010 3A000003 F4010A0D E2422010 E3520010
  2AFFFFFB E3520000 0A000002 E4C14001 E2522001 1AFFFFFC E4954004 ;
\ NCOPY ( src dst bytes -- )
\ mov r2,r4; ldr r1,[r5],#4; ldr r0,[r5],#4; add r0,r8,r0; add r1,r8,r1; cmp r2,#16; blo 2f;
\ 1: vld1.8 {d0,d1},[r0]!; vst1.8 {d0,d1},[r1]!; sub r2,r2,#16; cmp r2,#16; bhs 1b; 2: cmp r2,#0;
\ beq 4f; 3: ldrb r3,[r0],#1; strb r3,[r1],#1; subs r2,r2,#1; bne 3b; 4: ldr r4,[r5],#4
CODE NCOPY E1A02004 E4951004 E4950004 E0880000 E0881001 E3520010 3A000004 F4200A0D F4010A0D
  E2422010 E3520010 2AFFFFFA E3520000 0A000003 E4D03001 E4C13001 E2522001 1AFFFFFB
  E4954004 ;
\ GREY ( src dst pixels palette -- ) one index byte 0..15 per pixel, 16 grey bytes.
\ add r4,r8,r4; ldr r2,[r5],#4; ldr r1,[r5],#4; ldr r0,[r5],#4; add r0,r8,r0; add r1,r8,r1;
\ vld1.8 {d0,d1},[r4]; cmp r2,#16; blo 2f; 1: vld1.8 {d2,d3},[r0]!; vtbl.8 d2,{d0,d1},d2;
\ vtbl.8 d3,{d0,d1},d3; vst1.8 {d2,d3},[r1]!; sub r2,r2,#16; cmp r2,#16; bhs 1b; 2: cmp r2,#0;
\ beq 4f; 3: ldrb r3,[r0],#1; and r3,r3,#15; ldrb r3,[r4,r3]; strb r3,[r1],#1; subs r2,r2,#1;
\ bne 3b; 4: ldr r4,[r5],#4
CODE GREY E0884004 E4952004 E4951004 E4950004 E0880000 E0881001 F4240A0F E3520010 3A000006
  F4202A0D F3B02902 F3B03903 F4012A0D E2422010 E3520010 2AFFFFF8 E3520000 0A000005
  E4D03001 E203300F E7D43003 E4C13001 E2522001 1AFFFFF9 E4954004 ;
\ GREY-LINE ( cells dst columns font-row palette -- )
\ VGA character/attribute pairs. font-row is FONT + scanline (0..15).
\ One 8-pixel row per cell. Bit 7 left, low nibble foreground.
\ add r4,r8,r4; ldr r3,[r5],#4; add r3,r8,r3; ldr r2,[r5],#4; ldr r1,[r5],#4; add r1,r8,r1;
\ ldr r0,[r5],#4; add r0,r8,r0; vld1.8 {d0,d1},[r4]; movw r7,#0x4080; movt r7,#0x1020;
\ movw r12,#0x408; movt r12,#0x102; vmov d2,r7,r12; cmp r2,#0; beq 2f; 1: ldrb r7,[r0],#1;
\ ldrb r12,[r0],#1; ldrb r7,[r3,r7,lsl #4]; vdup.8 d3,r7; vtst.8 d3,d3,d2; and r7,r12,#15;
\ lsr r12,r12,#4; vdup.8 d4,r7; vdup.8 d5,r12; vbsl d3,d4,d5; vtbl.8 d3,{d0,d1},d3;
\ vst1.8 {d3},[r1]!; subs r2,r2,#1; bne 1b; 2: ldr r4,[r5],#4
CODE GREY-LINE E0884004 E4953004 E0883003 E4952004 E4951004 E0881001 E4950004 E0880000 F4240A0F
  E3047080 E3417020 E300C408 E340C102 EC4C7B12 E3520000 0A00000D E4D07001 E4D0C001
  E7D37207 EEC37B10 F2033812 E20C700F E1A0C22C EEC47B10 EEC5CB10 F3143115 F3B03903
  F401370D E2522001 1AFFFFF1 E4954004 ;
