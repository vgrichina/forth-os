\ potcode.fth: the machine code of teapot.fth, for the phone. The PC has its own.
HEX
\ asr w22,w22,#10
CODE SAR10 130A7ED6 ;
\ asr w22,w22,#12
CODE SAR12 130C7ED6 ;
\ ( n a -- )
\ ldr w0,[x23],#4; strh w0,[x20,x22]; ldr w22,[x23],#4
CODE W!    B84046E0 78366A80 B84046F6 ;
\ ( points count mx -- ) draws every point into BUF. At mx: 5 rows of 3 (right, up, depth, light,
\ highlight) and BUF, which is 200000 too high, for the PC. A point is a place and a normal, 3
\ cells each
\ add x1,x20,x22; ldp w2,w0,[x23],#8; add x0,x20,x0; ldr w3,[x1,#60]; sub w3,w3,#0x200,lsl #12;
\ add x3,x20,x3; 1: ldp w4,w5,[x0,#12]; ldr w6,[x0,#20]; ldp w7,w8,[x1,#24]; ldr w9,[x1,#32];
\ mul w10,w4,w7; madd w10,w5,w8,w10; madd w10,w6,w9,w10; asr w10,w10,#12; cmp w10,#250; b.gt 9f;
\ ldp w11,w12,[x0]; ldr w13,[x0,#8]; mul w10,w11,w7; madd w10,w12,w8,w10; madd w10,w13,w9,w10;
\ asr w10,w10,#12; add w10,w10,#2,lsl #12; add w10,w10,#2808; ldp w7,w8,[x1]; ldr w9,[x1,#8];
\ mul w14,w11,w7; madd w14,w12,w8,w14; madd w14,w13,w9,w14; asr w14,w14,#12; mov w15,#484;
\ mul w14,w14,w15; mov w15,#160; madd w14,w10,w15,w14; sdiv w14,w14,w10; cmp w14,#319; b.hs 9f;
\ ldp w7,w8,[x1,#12]; ldr w9,[x1,#20]; mul w15,w11,w7; madd w15,w12,w8,w15; madd w15,w13,w9,w15;
\ asr w15,w15,#12; mov w16,#-484; mul w15,w15,w16; mov w16,#96; madd w15,w10,w16,w15;
\ sdiv w15,w15,w10; cmp w15,#199; b.hs 9f; mov w16,#320; madd w14,w15,w16,w14;
\ add x14,x3,x14,lsl #2; add x15,x14,#1280; lsl w10,w10,#8; ldp w16,w17,[x14]; cmp w10,w16;
\ b.lo 2f; cmp w10,w17; b.lo 2f; ldp w16,w17,[x15]; cmp w10,w16; b.lo 2f; cmp w10,w17; b.hs 9f;
\ 2: ldp w7,w8,[x1,#36]; ldr w9,[x1,#44]; mul w16,w4,w7; madd w16,w5,w8,w16; madd w16,w6,w9,w16;
\ asr w16,w16,#12; bic w16,w16,w16,asr #31; mov w17,#169; mul w16,w16,w17; asr w16,w16,#10;
\ add w16,w16,#22; ldp w7,w8,[x1,#48]; ldr w9,[x1,#56]; mul w17,w4,w7; madd w17,w5,w8,w17;
\ madd w17,w6,w9,w17; asr w17,w17,#12; sub w17,w17,#820; bic w17,w17,w17,asr #31;
\ mul w17,w17,w17; mov w7,#152; mul w17,w17,w7; add w16,w16,w17,asr #16; mov w17,#255;
\ cmp w16,w17; csel w16,w16,w17,le; add w10,w10,w16; ldp w7,w8,[x14]; cmp w10,w7;
\ csel w7,w10,w7,lo; cmp w10,w8; csel w8,w10,w8,lo; stp w7,w8,[x14]; ldp w7,w8,[x15]; cmp w10,w7;
\ csel w7,w10,w7,lo; cmp w10,w8; csel w8,w10,w8,lo; stp w7,w8,[x15]; 9: add x0,x0,#24;
\ subs w2,w2,#1; b.ne 1b; ldr w22,[x23],#4
CODE CLOUD
  8B160281 28C102E2 8B000280 B9403C23 51480063 8B030283 29419404 B9401406 29432027 B9402029
  1B077C8A 1B0828AA 1B0928CA 130C7D4A 7103E95F 54000B2C 2940300B B940080D 1B077D6A 1B08298A
  1B0929AA 130C7D4A 1140094A 112BE14A 29402027 B9400829 1B077D6E 1B08398E 1B0939AE 130C7DCE
  52803C8F 1B0F7DCE 5280140F 1B0F394E 1ACA0DCE 7104FDDF 54000882 2941A027 B9401429 1B077D6F
  1B083D8F 1B093DAF 130C7DEF 12803C70 1B107DEF 52800C10 1B103D4F 1ACA0DEF 71031DFF 540006E2
  52802810 1B1039EE 8B0E086E 911401CF 53185D4A 294045D0 6B10015F 54000103 6B11015F 540000C3
  294045F0 6B10015F 54000063 6B11015F 54000502 2944A027 B9402C29 1B077C90 1B0840B0 1B0940D0
  130C7E10 0AB07E10 52801531 1B117E10 130A7E10 11005A10 29462027 B9403829 1B077C91 1B0844B1
  1B0944D1 130C7E31 510CD231 0AB17E31 1B117E31 52801307 1B077E31 0B914210 52801FF1 6B11021F
  1A91D210 0B10014A 294021C7 6B07015F 1A873147 6B08015F 1A883148 290021C7 294021E7 6B07015F
  1A873147 6B08015F 1A883148 290021E7 91006000 71000442 54FFF381 B84046F6 ;
: SHOW-BUF ( buf -- ) 140 C8 500 4 VIEW ;       \ of each cell the low byte
DECIMAL
