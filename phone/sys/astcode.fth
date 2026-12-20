\ astcode.fth: the machine code and the display of games/asteroids.fth, for the phone. The PC
\ has its own
HEX
\ asr w22,w22,#4
CODE SAR4  13047ED6 ;
\ asr w22,w22,#7
CODE SAR7  13077ED6 ;
\ asr w22,w22,#10
CODE SAR10 130A7ED6 ;
\ asr w22,w22,#12
CODE SAR12 130C7ED6 ;
\ ( pb -- ) draw a line, wrapping at the edges: x y dx dy (16.16) count hue
\ add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldp w5,w6,[x0,#16]; mov w7,#0xC00000;
\ add x7,x20,x7; add x8,x7,#8,lsl #12; mov w9,#80; mov w10,#128; 1: asr w11,w1,#16;
\ asr w12,w2,#16; add w13,w11,#640; cmp w11,#0; csel w11,w13,w11,lt; subs w13,w11,#640;
\ csel w11,w13,w11,ge; add w13,w12,#400; cmp w12,#0; csel w12,w13,w12,lt; subs w13,w12,#400;
\ csel w12,w13,w12,ge; lsr w13,w12,#4; mul w13,w13,w9; add w13,w13,w11,lsr #3; strb w6,[x8,x13];
\ and w12,w12,#15; add w12,w12,w13,lsl #4; and w11,w11,#7; lsr w11,w10,w11; ldrb w13,[x7,x12];
\ orr w13,w13,w11; strb w13,[x7,x12]; add w1,w1,w3; add w2,w2,w4; subs w5,w5,#1; b.ne 1b;
\ ldr w22,[x23],#4
CODE DOTS
  8B160280 29400801 29411003 29421805 52A01807 8B070287 914020E8 52800A09 5280100A 13107C2B
  13107C4C 110A016D 7100017F 1A8BB1AB 710A016D 1A8BA1AB 1106418D 7100019F 1A8CB1AC 7106418D
  1A8CA1AC 53047D8D 1B097DAD 0B4B0DAD 382D6906 12000D8C 0B0D118C 1200096B 1ACB254B 386C68ED
  2A0B01AD 382C68ED 0B030021 0B040042 710004A5 54FFFCC1 B84046F6 ;
\ ( to bitmap hues -- ) 80x25 cells of 8x16 dots with a colour each, to 640x400 pixels
\ add x0,x20,x22; ldp w1,w2,[x23],#8; add x1,x20,x1; add x2,x20,x2; mov w3,#25; 1: mov w4,#80;
\ 2: ldrb w5,[x0],#1; mov w6,#16; 3: ldrb w7,[x1],#1; mov w8,#8; 4: lsl w7,w7,#1;
\ sbfx w9,w7,#8,#1; and w9,w9,w5; strb w9,[x2],#1; subs w8,w8,#1; b.ne 4b; add x2,x2,#632;
\ subs w6,w6,#1; b.ne 3b; sub x2,x2,#2,lsl #12; sub x2,x2,#2040; subs w4,w4,#1; b.ne 2b;
\ add x2,x2,#2,lsl #12; add x2,x2,#1408; subs w3,w3,#1; b.ne 1b; ldr w22,[x23],#4
CODE EXPAND
  8B160280 28C10AE1 8B010281 8B020282 52800323 52800A04 38401405 52800206 38401427 52800108
  531F78E7 130820E9 0A050129 38001449 71000508 54FFFF61 9109E042 710004C6 54FFFEC1 D1400842
  D11FE042 71000484 54FFFE01 91400842 91160042 71000463 54FFFD61 B84046F6 ;
: INK        ( n -- ) DAC ;             \ the picture's colours, not the text's
: SHOW-FRAME ( -- ) LFB @ BITMAP HUES EXPAND ;
: VECTORS    ( -- ) \ with an empty BITMAP
  SHOW-FRAME  PAL PICTURE  LFB @ 280 190 280 1 VIEW ;
DECIMAL
