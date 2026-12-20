\ cogcode.fth: the machine code of games/cogward.fth, for the phone. The PC has its own.
HEX
\ ( pb -- ) wall column: texture, light, v, step, count, to
\ add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldp w5,w6,[x0,#16]; add x1,x20,x1;
\ add x2,x20,x2; add x6,x20,x6; cbz w5,2f; 1: lsr w7,w3,#16; ldrb w7,[x1,x7]; ldrb w7,[x2,x7];
\ strb w7,[x6]; add x6,x6,#320; add w3,w3,w4; subs w5,w5,#1; b.ne 1b; 2: ldr w22,[x23],#4
CODE VCOL
  8B160280 29400801 29411003 29421805 8B010281 8B020282 8B060286 34000125 53107C67 38676827
  38676847 390000C7 910500C6 0B040063 710004A5 54FFFF21 B84046F6 ;
\ ( pb -- ) the same, skipping holes
\ add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldp w5,w6,[x0,#16]; add x1,x20,x1;
\ add x2,x20,x2; add x6,x20,x6; cbz w5,3f; 1: lsr w7,w3,#16; ldrb w7,[x1,x7]; cbz w7,2f;
\ ldrb w7,[x2,x7]; strb w7,[x6]; 2: add x6,x6,#320; add w3,w3,w4; subs w5,w5,#1; b.ne 1b;
\ 3: ldr w22,[x23],#4
CODE SCOL2
  8B160280 29400801 29411003 29421805 8B010281 8B020282 8B060286 34000145 53107C67 38676827
  34000067 38676847 390000C7 910500C6 0B040063 710004A5 54FFFF01 B84046F6 ;
\ ( pb -- ) floor row: texture, light, u, v, du, dv, to
\ add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldp w5,w6,[x0,#16]; ldr w7,[x0,#24];
\ add x1,x20,x1; add x2,x20,x2; add x7,x20,x7; mov w8,#320; 1: lsr w9,w3,#26; lsl w9,w9,#6;
\ orr w9,w9,w4,lsr #26; ldrb w9,[x1,x9]; ldrb w9,[x2,x9]; strb w9,[x7],#1; add w3,w3,w5;
\ add w4,w4,w6; subs w8,w8,#1; b.ne 1b; ldr w22,[x23],#4
CODE FROW
  8B160280 29400801 29411003 29421805 B9401807 8B010281 8B020282 8B070287 52802808 531A7C69
  531A6529 2A446929 38696829 38696849 380014E9 0B050063 0B060084 71000508 54FFFEE1 B84046F6 ;
\ ( block -- ) walk a ray to a wall: sdx sdy ddx ddy cell stx sty side
\ add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldp w5,w6,[x0,#16]; ldr w7,[x0,#24];
\ 1: cmp w1,w2; b.ge 2f; add w1,w1,w3; add w5,w5,w6; mov w8,#0; b 3f; 2: add w2,w2,w4;
\ add w5,w5,w7; mov w8,#-1; 3: ldrb w9,[x20,x5]; cmp w9,#0x2e; b.eq 1b; stp w1,w2,[x0];
\ str w5,[x0,#16]; str w8,[x0,#28]; ldr w22,[x23],#4
CODE DDA
  8B160280 29400801 29411003 29421805 B9401807 6B02003F 540000AA 0B030021 0B0600A5 52800008
  14000004 0B040042 0B0700A5 12800008 38656A89 7100B93F 54FFFEA0 29000801 B9001005 B9001C08
  B84046F6 ;

\ --- for text mode ---
\ ( pb -- ) r g b list count; leaves error and cell after them
\ add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldr w5,[x0,#16]; add x4,x20,x4;
\ mov w6,#0x7fffffff; 1: ldp w8,w9,[x4]; ldp w10,w11,[x4,#8]; sub w8,w8,w1; sub w9,w9,w2;
\ sub w10,w10,w3; madd w11,w8,w8,w11; madd w11,w9,w9,w11; madd w11,w10,w10,w11; cmp w11,w6;
\ b.ge 2f; mov w6,w11; ldr w7,[x4,#16]; 2: add x4,x4,#20; subs w5,w5,#1; b.ne 1b;
\ stp w6,w7,[x0,#20]; ldr w22,[x23],#4
CODE NEAREST
  8B160280 29400801 29411003 B9401005 8B040284 12B00006 29402488 29412C8A 4B010108 4B020129
  4B03014A 1B082D0B 1B092D2B 1B0A2D4B 6B06017F 5400006A 2A0B03E6 B9401087 91005084 710004A5
  54FFFE41 29029C06 B84046F6 ;
\ ( pb -- ) add up 2x4 pixels: from, colours, to, rows
\ add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; add x1,x20,x1; add x2,x20,x2; add x3,x20,x3;
\ 1: mov w5,#160; 2: mov w6,#0; mov x7,x1; mov w8,#4; 3: ldrb w9,[x7]; ldrb w10,[x7,#1];
\ ldr w9,[x2,x9,lsl #2]; ldr w10,[x2,x10,lsl #2]; add w6,w6,w9; add w6,w6,w10; add x7,x7,#320;
\ subs w8,w8,#1; b.ne 3b; str w6,[x3],#4; add x1,x1,#2; subs w5,w5,#1; b.ne 2b; add x1,x1,#960;
\ subs w4,w4,#1; b.ne 1b; ldr w22,[x23],#4
CODE QUADS
  8B160280 29400801 29411003 8B010281 8B020282 8B030283 52801405 52800006 AA0103E7 52800088
  394000E9 394004EA B8697849 B86A784A 0B0900C6 0B0A00C6 910500E7 71000508 54FFFF01 B8004466
  91000821 710004A5 54FFFE21 910F0021 71000484 54FFFDA1 B84046F6 ;
\ ( pb -- ) sums, 2 unused, to, rows, columns. The best of a mixed colour (from MIX), upper
\ and lower half, and left and right half. In here 7: sum to index, 8: sum to SOL's cell,
\ 9: how far w9 and w10 are apart
\ mov x17,x30; add x0,x20,x22; ldr w1,[x0]; add x1,x20,x1; ldp w2,w3,[x0,#12]; add x2,x20,x2;
\ mov w15,#0xC80000; add x15,x20,x15; add x16,x15,#0x20,lsl #12; 1: mov w4,#80;
\ 2: ldp w5,w6,[x1]; ldr w7,[x1,#640]; ldr w8,[x1,#644]; add w11,w5,w6; add w12,w7,w8;
\ add w13,w5,w7; add w14,w6,w8; mov w9,w11; mov w10,w12; bl 9f; mov w5,w22; mov w9,w13;
\ mov w10,w14; bl 9f; mov w6,w22; lsr w9,w11,#1; and w9,w9,#0xfffffdff; and w9,w9,#0xfff7ffff;
\ lsr w10,w12,#1; and w10,w10,#0xfffffdff; and w10,w10,#0xfff7ffff; add w9,w9,w10; bl 7f;
\ ldr w9,[x16,x9,lsl #2]; add w8,w5,w9,lsr #16; add w8,w8,w6; and w7,w9,#0xffff; mov w9,w12;
\ bl 8f; mov w10,w9; mov w9,w11; bl 8f; add w0,w9,w10; add w0,w6,w0,lsr #9; cmp w0,w8; b.hs 3f;
\ mov w8,w0; and w9,w9,#15; orr w9,w9,w10,lsl #4; and w9,w9,#255; mov w7,#0xdf;
\ orr w7,w7,w9,lsl #8; 3: mov w9,w14; bl 8f; mov w10,w9; mov w9,w13; bl 8f; add w0,w9,w10;
\ add w0,w5,w0,lsr #9; cmp w0,w8; b.hs 4f; and w9,w9,#15; orr w9,w9,w10,lsl #4; and w9,w9,#255;
\ mov w7,#0xdd; orr w7,w7,w9,lsl #8; 4: strh w7,[x2],#2; add x1,x1,#8; subs w4,w4,#1; b.ne 2b;
\ add x1,x1,#640; subs w3,w3,#1; b.ne 1b; mov x30,x17; ldr w22,[x23],#4; ret;
\ 7: ubfx w22,w9,#5,#5; ubfx w0,w9,#15,#5; orr w22,w22,w0,lsl #5; ubfx w0,w9,#25,#5;
\ orr w9,w22,w0,lsl #10; ret; 8: ubfx w22,w9,#5,#5; ubfx w0,w9,#15,#5; orr w22,w22,w0,lsl #5;
\ ubfx w0,w9,#25,#5; orr w9,w22,w0,lsl #10; ldr w9,[x15,x9,lsl #2]; ret; 9: and w0,w9,#1023;
\ and w22,w10,#1023; sub w0,w0,w22; asr w0,w0,#4; mul w22,w0,w0; ubfx w0,w9,#10,#10;
\ ubfx w7,w10,#10,#10; sub w0,w0,w7; asr w0,w0,#4; madd w22,w0,w0,w22; ubfx w0,w9,#20,#10;
\ ubfx w7,w10,#20,#10; sub w0,w0,w7; asr w0,w0,#4; madd w22,w0,w0,w22; lsr w22,w22,#2
CODE CELLS!
  AA1E03F1 8B160280 B9400001 8B010281 29418C02 8B020282 52A0190F 8B0F028F 914081F0 52800A04
  29401825 B9428027 B9428428 0B0600AB 0B0800EC 0B0700AD 0B0800CE 2A0B03E9 2A0C03EA 94000046
  2A1603E5 2A0D03E9 2A0E03EA 94000042 2A1603E6 53017D69 12167929 120C7929 53017D8A 1216794A
  120C794A 0B0A0129 9400002C B8697A09 0B4940A8 0B060108 12003D27 2A0C03E9 9400002C 2A0903EA
  2A0B03E9 94000029 0B0A0120 0B4024C0 6B08001F 540000E2 2A0003E8 12000D29 2A0A1129 12001D29
  52801BE7 2A0920E7 2A0E03E9 9400001D 2A0903EA 2A0D03E9 9400001A 0B0A0120 0B4024A0 6B08001F
  540000C2 12000D29 2A0A1129 12001D29 52801BA7 2A0920E7 78002447 91002021 71000484 54FFF8A1
  910A0021 71000463 54FFF821 AA1103FE B84046F6 D65F03C0 53052536 530F4D20 2A0016D6 53197520
  2A002AC9 D65F03C0 53052536 530F4D20 2A0016D6 53197520 2A002AC9 B86979E9 D65F03C0 12002520
  12002556 4B160000 13047C00 1B007C16 530A4D20 530A4D47 4B070000 13047C00 1B005816 53147520
  53147547 4B070000 13047C00 1B005816 53027ED6 ;
DECIMAL
