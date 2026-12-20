\ mancode.fth: the machine code of mandel.fth, for the phone. The PC has its own.
HEX
\ ( pb -- ) a row of points: x y step count iterations to
\ The colour is 0 inside the set, else 16 + iterations mod 240
\ add x0,x20,x22; ldp w2,w3,[x0]; ldp w4,w5,[x0,#8]; ldp w6,w1,[x0,#16]; add x1,x20,x1;
\ mov w12,#0x20000000; mov w13,#0x40000000; mov w14,#240; 1: mov w7,#0; mov w8,#0; mov w9,w6;
\ 2: add w10,w7,w12; cmp w10,w13; b.hi 3f; add w10,w8,w12; cmp w10,w13; b.hi 3f; smull x10,w7,w7;
\ lsr x10,x10,#28; smull x11,w8,w8; lsr x11,x11,#28; add w15,w10,w11; cmp w15,w13; b.hi 3f;
\ smull x15,w7,w8; lsr x15,x15,#27; sub w7,w10,w11; add w7,w7,w2; add w8,w15,w3; subs w9,w9,#1;
\ b.ne 2b; 3: mov w10,#0; cbz w9,4f; sub w10,w6,w9; udiv w11,w10,w14; msub w10,w11,w14,w10;
\ add w10,w10,#16; 4: strb w10,[x1],#1; add w2,w2,w4; subs w5,w5,#1; b.ne 1b; ldr w22,[x23],#4
CODE DOTS
  8B160280 29400C02 29411404 29420406 8B010281 52A4000C 52A8000D 52801E0E 52800007 52800008
  2A0603E9 0B0C00EA 6B0D015F 54000248 0B0C010A 6B0D015F 540001E8 9B277CEA D35CFD4A 9B287D0B
  D35CFD6B 0B0B014F 6B0D01FF 54000108 9B287CEF D35BFDEF 4B0B0147 0B0200E7 0B0301E8 71000529
  54FFFDA1 5280000A 340000A9 4B0900CA 1ACE094B 1B0EA96A 1100414A 3800142A 0B040042 710004A5
  54FFFC01 B84046F6 ;
DECIMAL
