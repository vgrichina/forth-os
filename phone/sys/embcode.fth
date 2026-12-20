\ embcode.fth: the machine code of games/embers.fth, for the phone. The PC has its own.
\ Pictures in memory have 512 bytes a row: 96 spare, 320 shown, 96 spare
HEX
\ ( a w h c -- )
\ ldp w3,w2,[x23],#8; ldr w1,[x23],#4; add x1,x20,x1; cmp w3,#0; b.le 3f; 1: mov x4,x1;
\ mov w5,w2; cbz w2,3f; 2: strb w22,[x4],#1; subs w5,w5,#1; b.ne 2b; add x1,x1,#512;
\ subs w3,w3,#1; b.ne 1b; 3: ldr w22,[x23],#4
CODE BOXF
  28C10AE3 B84046E1 8B010281 7100007F 5400014D AA0103E4 2A0203E5 340000E2 38001496 710004A5
  54FFFFC1 91080021 71000463 54FFFF01 B84046F6 ;
\ ( sprite to -- ) 16x16, colour 0 is a hole
\ ldr w1,[x23],#4; add x1,x20,x1; add x2,x20,x22; mov w3,#16; 1: mov x4,#0; 2: ldrb w5,[x1],#1;
\ cbz w5,3f; strb w5,[x2,x4]; 3: add x4,x4,#1; cmp x4,#16; b.ne 2b; add x2,x2,#512;
\ subs w3,w3,#1; b.ne 1b; ldr w22,[x23],#4
CODE STAMP
  B84046E1 8B010281 8B160282 52800203 D2800004 38401425 34000045 38246845 91000484 F100409F
  54FFFF61 91080042 71000463 54FFFEE1 B84046F6 ;
\ ( pb -- ) look up each pixel by its light: map, tables, to, -, rows
\ add x0,x20,x22; ldp w1,w2,[x0]; ldr w3,[x0,#8]; ldr w4,[x0,#16]; add x1,x20,x1; add x2,x20,x2;
\ add x3,x20,x3; 1: mov w5,#320; 2: ldrb w6,[x1],#1; ldrb w7,[x3]; orr w6,w7,w6,lsl #8;
\ ldrb w6,[x2,x6]; strb w6,[x3],#1; subs w5,w5,#1; b.ne 2b; add x1,x1,#320; add x3,x3,#192;
\ subs w4,w4,#1; b.ne 1b; ldr w22,[x23],#4
CODE LIGHTEN
  8B160280 29400801 B9400803 B9401004 8B010281 8B020282 8B030283 52802805 38401426 39400067
  2A0620E6 38666846 38001466 710004A5 54FFFF41 91050021 91030063 71000484 54FFFEA1 B84046F6 ;
: DOUBLE ( from to -- ) DROP  140 F0 200 1 VIEW ;   \ 320x240, from where it is
DECIMAL
