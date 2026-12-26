\ canvas64.fth: machine code for canvas2d.fth, on ARM. Load it before that. canvas86.fth and canvasjs.fth have the float words,
\ canvaspl.fth all others in plain Forth; they give the same pixels, see test/canvas2d.js.
\ W22 top of stack, X23 rest, X20 base. D255: urshr t,x,#8; raddhn x,x,t is x / 255, rounded.
HEX
\ --- floats of 32 bits, one cell each ---
\ ( ~a ~b -- ~c )
\   ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fadd s0,s0,s1; fmov w22,s0
CODE ~+ B84046E0 1E270000 1E2702C1 1E212800 1E260016 ;
\   ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fsub s0,s0,s1; fmov w22,s0
CODE ~- B84046E0 1E270000 1E2702C1 1E213800 1E260016 ;
\   ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fmul s0,s0,s1; fmov w22,s0
CODE ~* B84046E0 1E270000 1E2702C1 1E210800 1E260016 ;
\   ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fdiv s0,s0,s1; fmov w22,s0
CODE ~/ B84046E0 1E270000 1E2702C1 1E211800 1E260016 ;
\ ( ~a ~b -- f )
\   ldr w0,[x23],#4; fmov s0,w0; fmov s1,w22; fcmp s0,s1; csetm w22,mi
CODE ~< B84046E0 1E270000 1E2702C1 1E212000 5A9F53F6 ;
\ ( ~a -- ~b )
\   fmov s0,w22; fsqrt s0,s0; fmov w22,s0
CODE ~SQRT 1E2702C0 1E21C000 1E260016 ;
\ ( n -- ~a )
\   scvtf s0,w22; fmov w22,s0
CODE N>~ 1E2202C0 1E260016 ;
\ ( ~a -- n ) the next integer below; at most what fits, 0 for NaN
\   fmov s0,w22; fcvtms w22,s0
CODE ~>N 1E2702C0 1E300016 ;
\ ( ~x ~y m -- ~X ~Y ) m: 6 floats a b c d e f; X = a x + c y + e, Y = b x + d y + f
\   add x0,x20,x22; ldp s2,s3,[x0]; ldp s4,s5,[x0,#8]; ldp s6,s7,[x0,#16]; ldp s1,s0,[x23],#4; fmul s16,s2,s0; fmul s17,s4,s1;
\   fadd s16,s16,s17; fadd s16,s16,s6; fmul s18,s3,s0; fmul s19,s5,s1; fadd s18,s18,s19; fadd s18,s18,s7; str s16,[x23]; fmov
\   w22,s18
CODE K-MAP 8B160280 2D400C02 2D411404 2D421C06 2CC082E1 1E200850 1E210891 1E312A10 1E262A10 1E200872 1E2108B3 1E332A52
  1E272A52 BD0002F0 1E260256 ;
\ ( a b c -- a b c a )
\   ldr w0,[x23,#4]; str w22,[x23,#-4]!; mov w22,w0
CODE K-3RD B94006E0 B81FCEF6 2A0003F6 ;
\ ( a b c d -- a b c d a )
\   ldr w0,[x23,#8]; str w22,[x23,#-4]!; mov w22,w0
CODE K-4TH B9400AE0 B81FCEF6 2A0003F6 ;
\ ( n u -- n' ) with its sign
\   ldr w0,[x23],#4; asr w22,w0,w22
CODE K-ASR B84046E0 1AD62816 ;
: K-CELL    ( ~ -- n ) 43800000 ~* 3F000000 ~+ ~>N ;             \ to 1/100
\ --- shapes ---
\ ( edges n box -- ) leaves in the sheet what each edge changes, see canvaspl.fth. X19 .. X30 wait in D16 to D22, X1 .. X4 in
\ D24 to D27
\   ldp w2,w1,[x23],#8; ldr w0,[x23],#4; fmov d22,x0; add x0,x20,x22; add x1,x20,x1; fmov d16,x19; fmov d17,x21; fmov d18,x26;
\   fmov d19,x28; fmov d20,x29; fmov d21,x30; ldp w3,w4,[x0]; ldp w5,w6,[x0,#8]; ldp w7,w8,[x0,#16]; ldr w9,[x0,#24]; add
\   x3,x20,x3; add x9,x20,x9; lsl w4,w4,#2; lsl w5,w5,#8; lsl w6,w6,#8; lsl w7,w7,#8; mov w10,#0xffff; mov x11,x9; mov w12,w8;
\   20: str w10,[x11],#4; subs w12,w12,#1; b.ne 20b; lsl w8,w8,#8; 1: subs w2,w2,#1; b.lt 19f; ldp w10,w11,[x1],#8; ldp
\   w12,w13,[x1],#8; sub w10,w10,w6; sub w11,w11,w7; sub w12,w12,w6; sub w13,w13,w7; mov w14,#1; cmp w11,w13; b.eq 1b; b.lt
\   2f; mov w15,w10; mov w10,w12; mov w12,w15; mov w15,w11; mov w11,w13; mov w13,w15; mov w14,#-1; 2: cmp w13,#0; b.le 1b; cmp
\   w11,w8; b.ge 1b; cmp w10,w5; ccmp w12,w5,#8,ge; b.ge 1b; sub w15,w13,w11; sub w16,w12,w10; sxtw x16,w16; sbfiz
\   x10,x10,#8,#32; sbfiz x12,x12,#8,#32; mov x17,#0; cmp w15,#256; b.lt 3f; lsl x17,x16,#16; sdiv x17,x17,x15; 3: lsl
\   x16,x16,#8; fmov d23,x16; tbz w11,#31,4f; neg w19,w11; mul x19,x16,x19; sdiv x19,x19,x15; add x10,x10,x19; mov w11,#0; 4:
\   cmp w11,w8; ccmp w11,w13,#0,lt; b.ge 1b; and w19,w11,#255; mov w21,#256; sub w21,w21,w19; sub w19,w13,w11; cmp w19,w21;
\   b.gt 5f; mov w21,w19; mov x26,x12; b 7f; 5: cmp w21,#256; b.ne 6f; add x26,x10,x17; b 7f; 6: fmov x16,d23; mul
\   x26,x16,x21; sdiv x26,x26,x15; add x26,x10,x26; 7: lsr w19,w11,#8; add w11,w11,w21; asr x28,x10,#8; asr x29,x26,#8; mov
\   x10,x26; cmp w28,w29; b.le 8f; mov w30,w28; mov w28,w29; mov w29,w30; 8: umaddl x26,w19,w4,x3; add x19,x9,x19,lsl #2; tbz
\   w28,#31,10f; cmp w29,#0; b.gt 9f; mul w0,w21,w14; lsl w0,w0,#9; ldr w30,[x26]; add w30,w30,w0; str w30,[x26]; ldrh
\   w0,[x19,#2]; mov w30,#1; cmp w0,w30; csel w0,w0,w30,hi; lsl w0,w0,#16; str w0,[x19]; b 4b; 9: neg w0,w28; mul w0,w0,w21;
\   sub w30,w29,w28; udiv w0,w0,w30; sub w21,w21,w0; mul w0,w0,w14; lsl w0,w0,#9; ldr w30,[x26]; add w30,w30,w0; str
\   w30,[x26]; mov w28,#0; 10: cmp w29,w5; b.le 11f; cmp w28,w5; b.ge 4b; sub w0,w5,w28; mul w0,w0,w21; sub w30,w29,w28; udiv
\   w21,w0,w30; mov w29,w5; 11: lsr w0,w28,#8; add w30,w29,#255; lsr w30,w30,#8; sub w30,w30,#1; ldrh w22,[x19]; cmp w0,w22;
\   csel w22,w0,w22,lo; strh w22,[x19]; cmp w0,w30; csel w22,w0,w30,ge; add w22,w22,#2; ldrh w16,[x19,#2]; cmp w22,w16; csel
\   w22,w22,w16,hi; strh w22,[x19,#2]; add x26,x26,x0,lsl #2; cmp w30,w0; b.gt 13f; add w22,w28,w29; lsl w16,w0,#9; sub
\   w22,w22,w16; mul w22,w22,w21; lsl w16,w21,#9; sub w16,w16,w22; cmp w14,#0; cneg w22,w22,lt; cneg w16,w16,lt; ldp
\   w0,w30,[x26]; add w0,w0,w16; add w30,w30,w22; stp w0,w30,[x26]; b 4b; 13: fmov d24,x1; fmov d25,x2; fmov d26,x3; fmov
\   d27,x4; sub w1,w29,w28; and w2,w28,#255; mov w3,#256; sub w2,w3,w2; lsl w3,w2,#9; add w3,w3,#16,lsl #12; mul w3,w3,w21;
\   udiv w3,w3,w1; mul w2,w2,w2; mul w2,w2,w21; udiv w2,w2,w1; lsl w4,w21,#17; udiv w4,w4,w1; sub w16,w29,w30,lsl #8; mul
\   w16,w16,w16; mul w16,w16,w21; udiv w16,w16,w1; lsl w22,w21,#9; sub w16,w22,w16; sub w30,w30,w0; mov w0,#0; 14: sub
\   w1,w2,w0; cmp w14,#0; cneg w1,w1,lt; ldr w28,[x26]; add w28,w28,w1; str w28,[x26],#4; mov w0,w2; subs w30,w30,#1; b.eq
\   15f; b.lt 16f; mov w2,w3; add w3,w3,w4; b 14b; 15: mov w2,w16; b 14b; 16: mov w2,w22; cmn w30,#2; b.ne 14b; fmov x1,d24;
\   fmov x2,d25; fmov x3,d26; fmov x4,d27; b 4b; 19: fmov x19,d16; fmov x21,d17; fmov x26,d18; fmov x28,d19; fmov x29,d20;
\   fmov x30,d21; fmov x22,d22
CODE K-RASTER 28C106E2 B84046E0 9E670016 8B160280 8B010281 9E670270 9E6702B1 9E670352 9E670393 9E6703B4 9E6703D5 29401003
  29411805 29422007 B9401809 8B030283 8B090289 531E7484 53185CA5 53185CC6 53185CE7 529FFFEA AA0903EB 2A0803EC B800456A
  7100058C 54FFFFC1 53185D08 71000442 540017CB 28C12C2A 28C1342C 4B06014A 4B07016B 4B06018C 4B0701AD 5280002E 6B0D017F
  54FFFEC0 5400010B 2A0A03EF 2A0C03EA 2A0F03EC 2A0B03EF 2A0D03EB 2A0F03ED 1280000E 710001BF 54FFFD8D 6B08017F 54FFFD4A
  6B05015F 7A45A188 54FFFCEA 4B0B01AF 4B0A0190 93407E10 93787D4A 93787D8C D2800011 710401FF 5400006B D370BE11 9ACF0E31
  D378DE10 9E670217 36F800CB 4B0B03F3 9B137E13 9ACF0E73 8B13014A 5280000B 6B08017F 7A4DB160 54FFFA4A 12001D73 52802015
  4B1302B5 4B0B01B3 6B15027F 5400008C 2A1303F5 AA0C03FA 14000009 710402BF 54000061 8B11015A 14000005 9E6602F0 9B157E1A
  9ACF0F5A 8B1A015A 53087D73 0B15016B 9348FD5C 9348FF5D AA1A03EA 6B1D039F 5400008D 2A1C03FE 2A1D03FC 2A1E03FD 9BA40E7A
  8B130933 36F8035C 710003BF 540001AC 1B0E7EA0 53175800 B940035E 0B0003DE B900035E 79400660 5280003E 6B1E001F 1A9E8000
  53103C00 B9000260 17FFFFD2 4B1C03E0 1B157C00 4B1C03BE 1ADE0800 4B0002B5 1B0E7C00 53175800 B940035E 0B0003DE B900035E
  5280001C 6B0503BF 5400010D 6B05039F 54FFF86A 4B1C00A0 1B157C00 4B1C03BE 1ADE0815 2A0503FD 53087F80 1103FFBE 53087FDE
  510007DE 79400276 6B16001F 1A963016 79000276 6B1E001F 1A9EA016 11000AD6 79400670 6B1002DF 1A9082D6 79000676 8B000B5A
  6B0003DF 540001EC 0B1D0396 53175810 4B1002D6 1B157ED6 53175AB0 4B160210 710001DF 5A96A6D6 5A90A610 29407B40 0B100000
  0B1603DE 29007B40 17FFFF9E 9E670038 9E670059 9E67007A 9E67009B 4B1C03A1 12001F82 52802003 4B020062 53175843 11404063
  1B157C63 1AC10863 1B027C42 1B157C42 1AC10842 530F3AA4 1AC10884 4B1E23B0 1B107E10 1B157E10 1AC10A10 53175AB6 4B1002D0
  4B0003DE 52800000 4B000041 710001DF 5A81A421 B940035C 0B01039C B800475C 2A0203E0 710007DE 540000A0 540000CB 2A0303E2
  0B040063 17FFFFF4 2A1003E2 17FFFFF2 2A1603E2 31000BDF 54FFFDE1 9E660301 9E660322 9E660343 9E660364 17FFFF6E 9E660213
  9E660235 9E66025A 9E66027C 9E66029D 9E6602BE 9E6602D6 ;
\ ( to line odd? box -- ) the sheet to a byte for each pixel, where the spans say; it is empty again
\   add x0,x20,x22; ldp w3,w2,[x23],#8; ldp w1,w22,[x23],#8; add x1,x20,x1; ldp w4,w5,[x0]; ldr w6,[x0,#8]; ldp
\   w7,w8,[x0,#20]; add x4,x20,x4; add x8,x20,x8; lsl w5,w5,#2; movi v31.2d,#0; movi v30.4s,#4,lsl #16; movi v29.4s,#1; sub
\   v29.4s,v30.4s,v29.4s; movi v28.8h,#1,lsl #8; 1: ldrh w9,[x8]; ldrh w10,[x8,#2]; cmp w9,w10; b.hs 8f; add x11,x4,x9,lsl #2;
\   add x12,x1,x9; sub w13,w10,w9; movi v7.2d,#0; 2: ldp q0,q1,[x11]; stp q31,q31,[x11],#32; ext v2.16b,v31.16b,v0.16b,#12;
\   add v0.4s,v0.4s,v2.4s; ext v2.16b,v31.16b,v0.16b,#8; add v0.4s,v0.4s,v2.4s; add v0.4s,v0.4s,v7.4s; dup v7.4s,v0.s[3]; ext
\   v2.16b,v31.16b,v1.16b,#12; add v1.4s,v1.4s,v2.4s; ext v2.16b,v31.16b,v1.16b,#8; add v1.4s,v1.4s,v2.4s; add
\   v1.4s,v1.4s,v7.4s; dup v7.4s,v1.s[3]; abs v0.4s,v0.4s; abs v1.4s,v1.4s; cbz w3,3f; and v0.16b,v0.16b,v29.16b; sub
\   v2.4s,v30.4s,v0.4s; umin v0.4s,v0.4s,v2.4s; and v1.16b,v1.16b,v29.16b; sub v2.4s,v30.4s,v1.4s; umin v1.4s,v1.4s,v2.4s; 3:
\   sqrshrn v0.4h,v0.4s,#9; sqrshrn2 v0.8h,v1.4s,#9; umin v0.8h,v0.8h,v28.8h; ushr v2.8h,v0.8h,#8; sub v0.8h,v0.8h,v2.8h; xtn
\   v0.8b,v0.8h; str d0,[x12],#8; subs w13,w13,#8; b.gt 2b; umov w14,v0.b[7]; cbz w14,5f; cmp w10,w6; b.hs 5f; dup
\   v0.8b,v0.b[7]; add x13,x1,x6; mov w10,w6; 4: str d0,[x12],#8; cmp x12,x13; b.lo 4b; 5: cmp w10,w6; csel w10,w10,w6,lo; cmp
\   w9,w10; b.hs 8f; strh w10,[x8,#2]; b 9f; 8: str wzr,[x8]; 9: add x8,x8,#4; add x4,x4,x5; add x1,x1,x2; subs w7,w7,#1; b.ne
\   1b
CODE K-SUM 8B160280 28C10AE3 28C15AE1 8B010281 29401404 B9400806 2942A007 8B040284 8B080288 531E74A5 6F00E41F 4F00449E
  4F00043D 6EBD87DD 4F00A43C 79400109 7940050A 6B0A013F 540006A2 8B09088B 8B09002C 4B09014D 6F00E407 AD400560 AC817D7F
  6E0063E2 4EA28400 6E0043E2 4EA28400 4EA78400 4E1C0407 6E0163E2 4EA28421 6E0143E2 4EA28421 4EA78421 4E1C0427 4EA0B800
  4EA0B821 340000E3 4E3D1C00 6EA087C2 6EA26C00 4E3D1C21 6EA187C2 6EA26C21 0F179C00 4F179C20 6E7C6C00 6F180402 6E628400
  0E212800 FC008580 710021AD 54FFFC2C 0E0F3C0E 3400012E 6B06015F 540000E2 0E0F0400 8B06002D 2A0603EA FC008580 EB0D019F
  54FFFFC3 6B06015F 1A86314A 6B0A013F 54000062 7900050A 14000002 B900011F 91001108 8B050084 8B020021 710004E7 54FFF861 ;
\ ( points n edges box -- edges' ) of a path; box: how far they go, left top right bottom
\   add x3,x20,x22; ldp w2,w1,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x2,x20,x2; ldp d4,d5,[x3]; movi v7.2s,#0x43,lsl
\   #24; mov w5,#0x43800000; dup v7.2s,w5; movi v6.2s,#0x3f,lsl #24; movi v1.2d,#0; movi v2.2d,#0; 1: subs w1,w1,#1; b.lt 4f;
\   ldr w5,[x0]; ldr d0,[x0],#8; fmul v0.2s,v0.2s,v7.2s; fadd v0.2s,v0.2s,v6.2s; fcvtms v0.2s,v0.2s; smin v4.2s,v4.2s,v0.2s;
\   smax v5.2s,v5.2s,v0.2s; tbz w5,#0,2f; stp d1,d2,[x2],#16; fmov d2,d0; b 3f; 2: stp d1,d0,[x2],#16; 3: fmov d1,d0; b 1b; 4:
\   stp d1,d2,[x2],#16; stp d4,d5,[x3]; sub w22,w2,w20
CODE K-TO-EDGES 8B160283 28C106E2 B84046E0 8B000280 8B020282 6D401464 0F026467 52A87005 0E040CA7 0F0167E6 6F00E401 6F00E402
  71000421 540001EB B9400005 FC408400 2E27DC00 0E26D400 0E21B800 0EA06C84 0EA064A5 36000085 6C810841 1E604002 14000002
  6C810041 1E604001 17FFFFF1 6C810841 6D001464 4B140056 ;
\ ( ~x ~y ~x ~y box -- far? ) one more; behind the box are where it goes and where there is no room any more
\   add x0,x20,x22; ldr q0,[x23],#16; mov w5,#0x43800000; dup v7.4s,w5; movi v6.4s,#0x3f,lsl #24; fmul v0.4s,v0.4s,v7.4s; fadd
\   v0.4s,v0.4s,v6.4s; fcvtms v0.4s,v0.4s; sqabs v1.4s,v0.4s; umaxv s1,v1.4s; fmov w1,s1; mov w22,#1; movz w2,#0x1f,lsl #16;
\   movk w2,#0x4000; cmp w1,w2; b.hi 1f; mov w22,#0; rev64 v0.4s,v0.4s; ext v0.16b,v0.16b,v0.16b,#8; ldp w1,w2,[x0,#16]; cmp
\   w1,w2; b.hs 1f; add x3,x20,x1; str q0,[x3]; add w1,w1,#16; str w1,[x0,#16]; ext v2.16b,v0.16b,v0.16b,#8; smin
\   v3.2s,v0.2s,v2.2s; smax v4.2s,v0.2s,v2.2s; ldp d5,d6,[x0]; smin v5.2s,v5.2s,v3.2s; smax v6.2s,v6.2s,v4.2s; stp d5,d6,[x0];
\   1:
CODE K-EDGE, 8B160280 3CC106E0 52A87005 4E040CA7 4F0167E6 6E27DC00 4E26D400 4E21B800 4EA07801 6EB0A821 1E260021 52800036
  52A003E2 72880002 6B02003F 54000248 52800016 4EA00800 6E004000 29420801 6B02003F 54000182 8B010283 3D800060 11004021
  B9001001 6E004002 0EA26C03 0EA26404 6D401805 0EA36CA5 0EA464C6 6D001805 ;
\ ( to n block -- ) points on an ellipse; block: middle, U, V, cosine and sine where it begins, and of a step; a point is
\ middle + U cos + V sin
\   add x3,x20,x22; ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; ldp d0,d1,[x3]; ldr d2,[x3,#16]; ldp s4,s5,[x3,#24];
\   ldp s6,s7,[x3,#32]; 1: subs w1,w1,#1; b.lt 2f; fmul v3.2s,v1.2s,v4.s[0]; fadd v3.2s,v0.2s,v3.2s; fmul
\   v16.2s,v2.2s,v5.s[0]; fadd v3.2s,v3.2s,v16.2s; bic v3.2s,#1; str d3,[x0],#8; fmul s16,s4,s6; fmul s17,s5,s7; fmul
\   s18,s5,s6; fmul s19,s4,s7; fsub s4,s16,s17; fadd s5,s18,s19; b 1b; 2: stp s4,s5,[x3,#24]
CODE K-SPIN 8B160283 28C102E1 B84046F6 8B000280 6D400460 FD400862 2D431464 2D441C66 71000421 540001CB 0F849023 0E23D403
  0F859050 0E30D463 2F001423 FC008403 1E260890 1E2708B1 1E2608B2 1E270893 1E313A04 1E332A45 17FFFFF2 2D031464 ;
\ ( to n block -- ) points on a curve; block: a b c d, each for x and y; ((a t + b) t + c) t + d for t = 1/n 2/n ..
\   add x3,x20,x22; ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; ldp d0,d1,[x3]; ldp d2,d3,[x3,#16]; scvtf s4,w1; fmov
\   s5,#1.0; fdiv s4,s5,s4; fmov s6,s5; 1: subs w1,w1,#1; b.lt 2f; fmul s7,s6,s4; fmul v16.2s,v0.2s,v7.s[0]; fadd
\   v16.2s,v16.2s,v1.2s; fmul v16.2s,v16.2s,v7.s[0]; fadd v16.2s,v16.2s,v2.2s; fmul v16.2s,v16.2s,v7.s[0]; fadd
\   v16.2s,v16.2s,v3.2s; bic v16.2s,#1; str d16,[x0],#8; fadd s6,s6,s5; b 1b; 2:
CODE K-BEND 8B160283 28C102E1 B84046F6 8B000280 6D400460 6D410C62 1E220024 1E2E1005 1E2418A4 1E2040A6 71000421 5400018B
  1E2408C7 0F879010 0E21D610 0F879210 0E22D610 0F879210 0E23D610 2F001430 FC008410 1E2528C6 17FFFFF4 ;
\ --- pixels: R G B A, the colors times A ---
: K-/FF     ( n -- n' ) 80 + DUP 8 RSHIFT + 8 RSHIFT ;           \ rounded
\ ( p n -- p' ) all four times n / FF
\   ldr w0,[x23],#4; fmov s0,w0; dup v1.8b,w22; umull v0.8h,v0.8b,v1.8b; urshr v2.8h,v0.8h,#8; raddhn v0.8b,v0.8h,v2.8h; fmov
\   w22,s0
CODE K-PART B84046E0 1E270000 0E010EC1 2E21C000 6F182402 2E224000 1E260016 ;
: K-FILLED  ( box -- ) FILL-FAST ;                               \ box: to, its line, w, h, color; paint64.fth has it
\ ( box -- ) box: to, its line, w, h, color, how much of it: a byte a pixel, the line there, spans or 0
\   add x0,x20,x22; ldr w22,[x23],#4; mov x17,x30; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldp w5,w6,[x0,#16]; ldp w7,w8,[x0,#24];
\   add x1,x20,x1; add x6,x20,x6; dup v27.4s,w5; dup v16.8b,v27.b[0]; dup v17.8b,v27.b[1]; dup v18.8b,v27.b[2]; dup
\   v19.8b,v27.b[3]; lsr w9,w5,#24; sub w9,w9,#255; 1: mov w10,#0; mov w11,w3; cbz w8,2f; add x12,x20,x8; ldrh w10,[x12]; ldrh
\   w11,[x12,#2]; add w8,w8,#4; 2: subs w11,w11,w10; b.ls 7f; add x12,x1,x10,lsl #2; add x13,x6,x10; subs w11,w11,#8; b.lt 5f;
\   3: ldr d0,[x13],#8; fmov x14,d0; cbz x14,4f; cmn x14,#1; ccmp w9,#0,#0,eq; b.ne 12f; stp q27,q27,[x12]; b 4f; 12: ld4
\   {v4.8b,v5.8b,v6.8b,v7.8b},[x12]; bl 9f; st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x12]; 4: add x12,x12,#32; subs w11,w11,#8; b.ge 3b;
\   5: adds w11,w11,#8; b.eq 7f; 6: ldr b0,[x13],#1; umov w14,v0.b[0]; cbz w14,13f; ld4 {v4.b,v5.b,v6.b,v7.b}[0],[x12]; bl 9f;
\   st4 {v4.b,v5.b,v6.b,v7.b}[0],[x12]; 13: add x12,x12,#4; subs w11,w11,#1; b.ne 6b; 7: add x1,x1,x2; add x6,x6,x7; subs
\   w4,w4,#1; b.ne 1b; mov x30,x17; b 10f; 9: umull v20.8h,v0.8b,v16.8b; umull v21.8h,v0.8b,v17.8b; umull v22.8h,v0.8b,v18.8b;
\   umull v23.8h,v0.8b,v19.8b; urshr v24.8h,v20.8h,#8; raddhn v20.8b,v20.8h,v24.8h; urshr v24.8h,v21.8h,#8; raddhn
\   v21.8b,v21.8h,v24.8h; urshr v24.8h,v22.8h,#8; raddhn v22.8b,v22.8h,v24.8h; urshr v24.8h,v23.8h,#8; raddhn
\   v23.8b,v23.8h,v24.8h; mvn v25.8b,v23.8b; umull v4.8h,v4.8b,v25.8b; umull v5.8h,v5.8b,v25.8b; umull v6.8h,v6.8b,v25.8b;
\   umull v7.8h,v7.8b,v25.8b; urshr v24.8h,v4.8h,#8; raddhn v4.8b,v4.8h,v24.8h; urshr v24.8h,v5.8h,#8; raddhn
\   v5.8b,v5.8h,v24.8h; urshr v24.8h,v6.8h,#8; raddhn v6.8b,v6.8h,v24.8h; urshr v24.8h,v7.8h,#8; raddhn v7.8b,v7.8h,v24.8h;
\   add v4.8b,v4.8b,v20.8b; add v5.8b,v5.8b,v21.8b; add v6.8b,v6.8b,v22.8b; add v7.8b,v7.8b,v23.8b; ret; 10:
CODE K-INK 8B160280 B84046F6 AA1E03F1 29400801 29411003 29421805 29432007 8B010281 8B060286 4E040CBB 0E010770 0E030771
  0E050772 0E070773 53187CA9 5103FD29 5280000A 2A0303EB 340000A8 8B08028C 7940018A 7940058B 11001108 6B0A016B 540003C9
  8B0A082C 8B0A00CD 7100216B 540001EB FC4085A0 9E66000E B400012E B10005DF 7A400920 54000061 AD006D9B 14000004 0C400184
  94000016 0C000184 9100818C 7100216B 54FFFE6A 3100216B 54000140 3C4015A0 0E013C0E 3400008E 0D602184 9400000B 0D202184
  9100118C 7100056B 54FFFF01 8B020021 8B0700C6 71000484 54FFFAE1 AA1103FE 1400001F 2E30C014 2E31C015 2E32C016 2E33C017
  6F182698 2E384294 6F1826B8 2E3842B5 6F1826D8 2E3842D6 6F1826F8 2E3842F7 2E205AF9 2E39C084 2E39C0A5 2E39C0C6 2E39C0E7
  6F182498 2E384084 6F1824B8 2E3840A5 6F1824D8 2E3840C6 6F1824F8 2E3840E7 0E348484 0E3584A5 0E3684C6 0E3784E7 D65F03C0 ;
\ ( pixels cov n -- ) only so much of each
\   ldp w1,w0,[x23],#8; mov w2,w22; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1; mov x17,x30; subs w2,w2,#8; b.lt 2f; 1:
\   ld4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]; ldr d0,[x1],#8; bl 9f; st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0],#32; subs w2,w2,#8; b.ge 1b;
\   2: adds w2,w2,#8; b.eq 4f; 3: ld4 {v4.b,v5.b,v6.b,v7.b}[0],[x0]; ldr b0,[x1],#1; bl 9f; st4
\   {v4.b,v5.b,v6.b,v7.b}[0],[x0],#4; subs w2,w2,#1; b.ne 3b; 4: mov x30,x17; b 10f; 9: umull v4.8h,v4.8b,v0.8b; umull
\   v5.8h,v5.8b,v0.8b; umull v6.8h,v6.8b,v0.8b; umull v7.8h,v7.8b,v0.8b; urshr v24.8h,v4.8h,#8; raddhn v4.8b,v4.8h,v24.8h;
\   urshr v24.8h,v5.8h,#8; raddhn v5.8b,v5.8h,v24.8h; urshr v24.8h,v6.8h,#8; raddhn v6.8b,v6.8h,v24.8h; urshr v24.8h,v7.8h,#8;
\   raddhn v7.8b,v7.8h,v24.8h; ret; 10:
CODE K-TIMES 28C102E1 2A1603E2 B84046F6 8B000280 8B010281 AA1E03F1 71002042 540000EB 0C400004 FC408420 9400000E 0C9F0004
  71002042 54FFFF6A 31002042 540000E0 0D602004 3C401420 94000006 0DBF2004 71000442 54FFFF61 AA1103FE 1400000E 2E20C084
  2E20C0A5 2E20C0C6 2E20C0E7 6F182498 2E384084 6F1824B8 2E3840A5 6F1824D8 2E3840C6 6F1824F8 2E3840E7 D65F03C0 ;
\ ( to from n -- ) pixels over others
\   ldp w1,w0,[x23],#8; mov w2,w22; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1; mov x17,x30; subs w2,w2,#8; b.lt 2f; 1:
\   ld4 {v20.8b,v21.8b,v22.8b,v23.8b},[x1],#32; fmov x3,d23; cbz x3,5f; cmn x3,#1; b.eq 6f; ld4
\   {v4.8b,v5.8b,v6.8b,v7.8b},[x0]; bl 9f; st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]; b 5f; 6: st4
\   {v20.8b,v21.8b,v22.8b,v23.8b},[x0]; 5: add x0,x0,#32; subs w2,w2,#8; b.ge 1b; 2: adds w2,w2,#8; b.eq 4f; 3: ld4
\   {v20.b,v21.b,v22.b,v23.b}[0],[x1],#4; ld4 {v4.b,v5.b,v6.b,v7.b}[0],[x0]; bl 9f; st4 {v4.b,v5.b,v6.b,v7.b}[0],[x0],#4; subs
\   w2,w2,#1; b.ne 3b; 4: mov x30,x17; b 10f; 9: mvn v25.8b,v23.8b; umull v4.8h,v4.8b,v25.8b; umull v5.8h,v5.8b,v25.8b; umull
\   v6.8h,v6.8b,v25.8b; umull v7.8h,v7.8b,v25.8b; urshr v24.8h,v4.8h,#8; raddhn v4.8b,v4.8h,v24.8h; urshr v24.8h,v5.8h,#8;
\   raddhn v5.8b,v5.8h,v24.8h; urshr v24.8h,v6.8h,#8; raddhn v6.8b,v6.8h,v24.8h; urshr v24.8h,v7.8h,#8; raddhn
\   v7.8b,v7.8h,v24.8h; uqadd v4.8b,v4.8b,v20.8b; uqadd v5.8b,v5.8b,v21.8b; uqadd v6.8b,v6.8b,v22.8b; uqadd
\   v7.8b,v7.8b,v23.8b; ret; 10:
CODE K-OVER 28C102E1 2A1603E2 B84046F6 8B000280 8B010281 AA1E03F1 71002042 540001CB 0CDF0034 9E6602E3 B4000103 B100047F
  540000A0 0C400004 94000011 0C000004 14000002 0C000014 91008000 71002042 54FFFE8A 31002042 540000E0 0DFF2034 0D602004
  94000006 0DBF2004 71000442 54FFFF61 AA1103FE 14000013 2E205AF9 2E39C084 2E39C0A5 2E39C0C6 2E39C0E7 6F182498 2E384084
  6F1824B8 2E3840A5 6F1824D8 2E3840C6 6F1824F8 2E3840E7 2E340C84 2E350CA5 2E360CC6 2E370CE7 D65F03C0 ;
\ ( to from n mode -- ) S * A + D * B, mode has 6 bytes: A = Da & m1 ^ m0; B = (Sa & m4 | m3) - (S & m5) ^ m2, for each color
\   add x3,x20,x22; ldp w2,w1,[x23],#8; ldp w0,w22,[x23],#8; add x0,x20,x0; add x1,x20,x1; mov x17,x30; ld1r {v24.8b},[x3],#1;
\   ld1r {v25.8b},[x3],#1; ld1r {v26.8b},[x3],#1; ld1r {v27.8b},[x3],#1; ld1r {v28.8b},[x3],#1; ld1r {v29.8b},[x3]; subs
\   w2,w2,#8; b.lt 2f; 1: ld4 {v20.8b,v21.8b,v22.8b,v23.8b},[x1],#32; ld4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]; bl 9f; st4
\   {v4.8b,v5.8b,v6.8b,v7.8b},[x0],#32; subs w2,w2,#8; b.ge 1b; 2: adds w2,w2,#8; b.eq 4f; 3: ld4
\   {v20.b,v21.b,v22.b,v23.b}[0],[x1],#4; ld4 {v4.b,v5.b,v6.b,v7.b}[0],[x0]; bl 9f; st4 {v4.b,v5.b,v6.b,v7.b}[0],[x0],#4; subs
\   w2,w2,#1; b.ne 3b; 4: mov x30,x17; b 10f; 9: and v30.8b,v7.8b,v25.8b; eor v30.8b,v30.8b,v24.8b; and v31.8b,v23.8b,v28.8b;
\   orr v31.8b,v31.8b,v27.8b; and v2.8b,v20.8b,v29.8b; sub v2.8b,v31.8b,v2.8b; eor v2.8b,v2.8b,v26.8b; umull
\   v3.8h,v20.8b,v30.8b; umull v2.8h,v4.8b,v2.8b; urshr v1.8h,v3.8h,#8; raddhn v3.8b,v3.8h,v1.8h; urshr v1.8h,v2.8h,#8; raddhn
\   v2.8b,v2.8h,v1.8h; uqadd v4.8b,v3.8b,v2.8b; and v2.8b,v21.8b,v29.8b; sub v2.8b,v31.8b,v2.8b; eor v2.8b,v2.8b,v26.8b; umull
\   v3.8h,v21.8b,v30.8b; umull v2.8h,v5.8b,v2.8b; urshr v1.8h,v3.8h,#8; raddhn v3.8b,v3.8h,v1.8h; urshr v1.8h,v2.8h,#8; raddhn
\   v2.8b,v2.8h,v1.8h; uqadd v5.8b,v3.8b,v2.8b; and v2.8b,v22.8b,v29.8b; sub v2.8b,v31.8b,v2.8b; eor v2.8b,v2.8b,v26.8b; umull
\   v3.8h,v22.8b,v30.8b; umull v2.8h,v6.8b,v2.8b; urshr v1.8h,v3.8h,#8; raddhn v3.8b,v3.8h,v1.8h; urshr v1.8h,v2.8h,#8; raddhn
\   v2.8b,v2.8h,v1.8h; uqadd v6.8b,v3.8b,v2.8b; and v2.8b,v23.8b,v29.8b; sub v2.8b,v31.8b,v2.8b; eor v2.8b,v2.8b,v26.8b; umull
\   v3.8h,v23.8b,v30.8b; umull v2.8h,v7.8b,v2.8b; urshr v1.8h,v3.8h,#8; raddhn v3.8b,v3.8h,v1.8h; urshr v1.8h,v2.8h,#8; raddhn
\   v2.8b,v2.8h,v1.8h; uqadd v7.8b,v3.8b,v2.8b; ret; 10:
CODE K-BLEND 8B160283 28C106E2 28C15AE0 8B000280 8B010281 AA1E03F1 0DDFC078 0DDFC079 0DDFC07A 0DDFC07B 0DDFC07C 0D40C07D
  71002042 540000EB 0CDF0034 0C400004 9400000E 0C9F0004 71002042 54FFFF6A 31002042 540000E0 0DFF2034 0D602004 94000006
  0DBF2004 71000442 54FFFF61 AA1103FE 1400002E 0E391CFE 2E381FDE 0E3C1EFF 0EBB1FFF 0E3D1E82 2E2287E2 2E3A1C42 2E3EC283
  2E22C082 6F182461 2E214063 6F182441 2E214042 2E220C64 0E3D1EA2 2E2287E2 2E3A1C42 2E3EC2A3 2E22C0A2 6F182461 2E214063
  6F182441 2E214042 2E220C65 0E3D1EC2 2E2287E2 2E3A1C42 2E3EC2C3 2E22C0C2 6F182461 2E214063 6F182441 2E214042 2E220C66
  0E3D1EE2 2E2287E2 2E3A1C42 2E3EC2E3 2E22C0E2 6F182461 2E214063 6F182441 2E214042 2E220C67 D65F03C0 ;
\ ( cov mask n -- ) bytes, only so much of each
\   ldp w1,w0,[x23],#8; mov w2,w22; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1; subs w2,w2,#8; b.lt 2f; 1: ldr d0,[x0];
\   ldr d1,[x1],#8; umull v0.8h,v0.8b,v1.8b; urshr v2.8h,v0.8h,#8; raddhn v0.8b,v0.8h,v2.8h; str d0,[x0],#8; subs w2,w2,#8;
\   b.ge 1b; 2: adds w2,w2,#8; b.eq 4f; 3: ldr b0,[x0]; ldr b1,[x1],#1; umull v0.8h,v0.8b,v1.8b; urshr v2.8h,v0.8h,#8; raddhn
\   v0.8b,v0.8h,v2.8h; str b0,[x0],#1; subs w2,w2,#1; b.ne 3b; 4:
CODE K-MASKED 28C102E1 2A1603E2 B84046F6 8B000280 8B010281 71002042 5400012B FD400000 FC408421 2E21C000 6F182402 2E224000
  FC008400 71002042 54FFFF2A 31002042 54000120 3D400000 3C401421 2E21C000 6F182402 2E224000 3C001400 71000442 54FFFF21 ;
\ ( mask cov n -- ) bytes: this, too
\   ldp w1,w0,[x23],#8; mov w2,w22; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1; subs w2,w2,#8; b.lt 2f; 1: ldr d0,[x0];
\   ldr d1,[x1],#8; mvn v3.8b,v1.8b; umull v0.8h,v0.8b,v3.8b; urshr v2.8h,v0.8h,#8; raddhn v0.8b,v0.8h,v2.8h; add
\   v0.8b,v0.8b,v1.8b; str d0,[x0],#8; subs w2,w2,#8; b.ge 1b; 2: adds w2,w2,#8; b.eq 4f; 3: ldr b0,[x0]; ldr b1,[x1],#1; mvn
\   v3.8b,v1.8b; umull v0.8h,v0.8b,v3.8b; urshr v2.8h,v0.8h,#8; raddhn v0.8b,v0.8h,v2.8h; add v0.8b,v0.8b,v1.8b; str
\   b0,[x0],#1; subs w2,w2,#1; b.ne 3b; 4:
CODE K-ONTO 28C102E1 2A1603E2 B84046F6 8B000280 8B010281 71002042 5400016B FD400000 FC408421 2E205823 2E23C000 6F182402
  2E224000 0E218400 FC008400 71002042 54FFFEEA 31002042 54000160 3D400000 3C401421 2E205823 2E23C000 6F182402 2E224000
  0E218400 3C001400 71000442 54FFFEE1 ;
\ ( in out n d m -- ) bytes: the sum of d bytes up to each of n, times m / 10000. X4 the sum, X5 what leaves
\   ldp w4,w3,[x23],#8; ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; sub x5,x0,x4; mov w4,#0; cbz w3,3f; mov w9,#255; 1:
\   ldrb w6,[x0],#1; ldrb w7,[x5],#1; add w4,w4,w6; sub w4,w4,w7; mul w8,w4,w22; add w8,w8,#8,lsl #12; lsr w8,w8,#16; cmp
\   w8,w9; csel w8,w8,w9,lo; strb w8,[x1],#1; subs w3,w3,#1; b.ne 1b; 3: ldr w22,[x23],#4
CODE K-BLUR 28C10EE4 28C102E1 8B000280 8B010281 CB040005 52800004 340001C3 52801FE9 38401406 384014A7 0B060084 4B070084
  1B167C88 11402108 53107D08 6B09011F 1A893108 38001428 71000463 54FFFEA1 B84046F6 ;
\ ( from step to step n -- ) n bytes
\   ldp w3,w2,[x23],#8; ldp w1,w0,[x23],#8; add x0,x20,x0; add x2,x20,x2; mov w4,w22; ldr w22,[x23],#4; cbz w4,3f; 1: ldrb
\   w5,[x0]; add x0,x0,x1; strb w5,[x2]; add x2,x2,x3; subs w4,w4,#1; b.ne 1b; 3:
CODE K-THREAD 28C10AE3 28C102E1 8B000280 8B020282 2A1603E4 B84046F6 340000E4 39400005 8B010000 39000045 8B030042 71000484
  54FFFF61 ;
\ ( c to n -- ) n bytes
\   ldp w0,w1,[x23],#8; mov w2,w22; ldr w22,[x23],#4; add x0,x20,x0; dup v0.16b,w1; subs w2,w2,#16; b.lt 2f; 1: str
\   q0,[x0],#16; subs w2,w2,#16; b.ge 1b; 2: adds w2,w2,#16; b.eq 4f; 3: strb w1,[x0],#1; subs w2,w2,#1; b.ne 3b; 4:
CODE K-SAME 28C106E0 2A1603E2 B84046F6 8B000280 4E010C20 71004042 5400008B 3C810400 71004042 54FFFFCA 31004042 54000080
  38001401 71000442 54FFFFC1 ;
\ ( from to n -- ) n pixels, upwards
\   ldp w1,w0,[x23],#8; mov w2,w22; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1; subs w2,w2,#8; b.lt 2f; 1: ldp
\   q0,q1,[x0],#32; stp q0,q1,[x1],#32; subs w2,w2,#8; b.ge 1b; 2: adds w2,w2,#8; b.eq 4f; 3: ldr w3,[x0],#4; str w3,[x1],#4;
\   subs w2,w2,#1; b.ne 3b; 4:
\ ( pixels n -- f ) A row is opaque if its minimum unsigned packed pixel is at least FF000000.
\ Load eight at a time, combining pairs with AND before reducing. Check the tail without reading past it.
CODE K-OPAQUE-ROW? B84046E0 8B000280 2A1603E1 12800016 52BFE002 7100203F 54000143 ACC10400 4E211C00 6EB1A800
  1E260003 6B02007F 54000163 51002021 7100203F 54FFFF02 34000101 B8404403 6B02007F 54000083 71000421 54FFFF81
  14000002 2A1F03F6 ;
CODE K-COPY 28C102E1 2A1603E2 B84046F6 8B000280 8B010281 71002042 540000AB ACC10400 AC810420 71002042 54FFFFAA 31002042
  540000A0 B8404403 B8004423 71000442 54FFFFA1 ;
\ ( from to n -- ) n pixels of an ImageData to ours
\   ldp w1,w0,[x23],#8; mov w2,w22; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1; subs w2,w2,#8; b.lt 2f; mov x17,x30; 1:
\   ld4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0],#32; bl 9f; st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x1],#32; subs w2,w2,#8; b.ge 1b; mov
\   x30,x17; 2: adds w2,w2,#8; b.eq 10f; mov x17,x30; 3: ld4 {v4.b,v5.b,v6.b,v7.b}[0],[x0],#4; bl 9f; st4
\   {v4.b,v5.b,v6.b,v7.b}[0],[x1],#4; subs w2,w2,#1; b.ne 3b; mov x30,x17; b 10f; 9: fmov x3,d7; cmn x3,#1; b.eq 5f; umull
\   v4.8h,v4.8b,v7.8b; umull v5.8h,v5.8b,v7.8b; umull v6.8h,v6.8b,v7.8b; urshr v24.8h,v4.8h,#8; raddhn v4.8b,v4.8h,v24.8h;
\   urshr v24.8h,v5.8h,#8; raddhn v5.8b,v5.8h,v24.8h; urshr v24.8h,v6.8h,#8; raddhn v6.8b,v6.8h,v24.8h; 5: ret; 10:
CODE K-PRE 28C102E1 2A1603E2 B84046F6 8B000280 8B010281 71002042 5400010B AA1E03F1 0CDF0004 9400000F 0C9F0024 71002042
  54FFFF8A AA1103FE 31002042 540002C0 AA1E03F1 0DFF2004 94000006 0DBF2024 71000442 54FFFF81 AA1103FE 1400000E 9E6600E3
  B100047F 54000140 2E27C084 2E27C0A5 2E27C0C6 6F182498 2E384084 6F1824B8 2E3840A5 6F1824D8 2E3840C6 D65F03C0 ;
\ ( from to n -- ) and back
\   ldp w1,w0,[x23],#8; mov w2,w22; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1; mov w9,#255; 1: subs w2,w2,#1; b.lt 4f;
\   ldr w3,[x0],#4; lsr w4,w3,#24; cbz w4,2f; cmp w4,#255; b.eq 2f; lsr w5,w4,#1; and w6,w3,#255; madd w6,w6,w9,w5; udiv
\   w6,w6,w4; cmp w6,w9; csel w6,w6,w9,lo; ubfx w7,w3,#8,#8; madd w7,w7,w9,w5; udiv w7,w7,w4; cmp w7,w9; csel w7,w7,w9,lo;
\   ubfx w8,w3,#16,#8; madd w8,w8,w9,w5; udiv w8,w8,w4; cmp w8,w9; csel w8,w8,w9,lo; orr w3,w6,w7,lsl #8; orr w3,w3,w8,lsl
\   #16; orr w3,w3,w4,lsl #24; 2: str w3,[x1],#4; b 1b; 4:
CODE K-UNPRE 28C102E1 2A1603E2 B84046F6 8B000280 8B010281 52801FE9 71000442 5400036B B8404403 53187C64 340002C4 7103FC9F
  54000280 53017C85 12001C66 1B0914C6 1AC408C6 6B0900DF 1A8930C6 53083C67 1B0914E7 1AC408E7 6B0900FF 1A8930E7 53105C68
  1B091508 1AC40908 6B09011F 1A893108 2A0720C3 2A084063 2A046063 B8004423 17FFFFE5 ;
\ --- rows of pixels from gradients and pictures ---
\ ( to n block -- ) block: a color, 4 floats up to 255, and what each step adds
\   add x3,x20,x22; ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; ldp q0,q1,[x3]; movi v2.2d,#0; fmov v3.4s,#1.0; movi
\   v4.4s,#0x3f,lsl #24; mov w4,#0x8081; movk w4,#0x3b80,lsl #16; fmov s5,w4; 1: subs w1,w1,#1; b.lt 2f; fmul
\   v6.4s,v1.4s,v2.4s; fadd v6.4s,v0.4s,v6.4s; fmul s7,s5,v6.s[3]; mov v16.16b,v6.16b; fmul v6.4s,v6.4s,v7.s[0]; ins
\   v6.s[3],v16.s[3]; fadd v6.4s,v6.4s,v4.4s; fcvtms v6.4s,v6.4s; sqxtun v6.4h,v6.4s; uqxtn v6.8b,v6.8h; str s6,[x0],#4; fadd
\   v2.4s,v2.4s,v3.4s; b 1b; 2:
CODE K-RAMP 8B160283 28C102E1 B84046F6 8B000280 AD400460 6F00E402 4F03F603 4F0167E4 52901024 72A77004 1E270085 71000421
  540001CB 6E22DC26 4E26D406 5FA698A7 4EA61CD0 4F8790C6 6E1C6606 4E24D4C6 4E21B8C6 2E6128C6 2E2148C6 BC004406 4E23D442
  17FFFFF2 ;
\ ( to n ~t ~dt table -- ) colors of a table of 100, number t, t + dt ..
\   add x3,x20,x22; ldp s1,s0,[x23],#8; ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; movi v2.2d,#0; fmov s3,#1.0; mov
\   v2.s[1],v3.s[0]; fmov s3,#2.0; mov v2.s[2],v3.s[0]; fmov s3,#3.0; mov v2.s[3],v3.s[0]; fmov v3.4s,#4.0; dup v0.4s,v0.s[0];
\   movi v5.2d,#0; movi v6.4s,#255; 1: fmul v4.4s,v2.4s,v1.s[0]; fadd v4.4s,v4.4s,v0.4s; fcvtms v4.4s,v4.4s; smax
\   v4.4s,v4.4s,v5.4s; smin v4.4s,v4.4s,v6.4s; fadd v2.4s,v2.4s,v3.4s; fmov x4,d4; mov x6,v4.d[1]; and x5,x4,#255; lsr
\   x4,x4,#32; and x7,x6,#255; lsr x6,x6,#32; ldr w5,[x3,x5,lsl #2]; ldr w4,[x3,x4,lsl #2]; ldr w7,[x3,x7,lsl #2]; ldr
\   w6,[x3,x6,lsl #2]; subs w1,w1,#4; b.lt 2f; stp w5,w4,[x0],#8; stp w7,w6,[x0],#8; b.ne 1b; b 3f; 2: adds w1,w1,#4; b.eq 3f;
\   str w5,[x0],#4; subs w1,w1,#1; b.eq 3f; str w4,[x0],#4; subs w1,w1,#1; b.eq 3f; str w7,[x0]; 3:
CODE K-GRADE 8B160283 2CC102E1 28C102E1 B84046F6 8B000280 6F00E402 1E2E1003 6E0C0462 1E201003 6E140462 1E211003 6E1C0462
  4F00F603 4E040400 6F00E405 4F0707E6 4F819044 4E20D484 4E21B884 4EA56484 4EA66C84 4E23D442 9E660084 4E183C86 92401C85
  D360FC84 92401CC7 D360FCC6 B8657865 B8647864 B8677867 B8667866 71001021 540000AB 28811005 28811807 54FFFD81 1400000A
  31001021 54000100 B8004405 71000421 540000A0 B8004404 71000421 54000040 B9000007 ;
\ ( to n block -- ) the same between two circles, see canvaspl.fth
\   add x3,x20,x22; ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; ldp q16,q17,[x3]; ldp q18,q19,[x3,#32]; mov
\   w4,v19.s[0]; add x3,x20,x4; movi v2.2d,#0; fmov s3,#1.0; mov v2.s[1],v3.s[0]; fmov s3,#2.0; mov v2.s[2],v3.s[0]; fmov
\   s3,#3.0; mov v2.s[3],v3.s[0]; fmov v3.4s,#4.0; movi v5.2d,#0; movi v6.4s,#255; dup v20.4s,v16.s[0]; dup v21.4s,v16.s[1];
\   dup v22.4s,v17.s[2]; dup v23.4s,v18.s[2]; dup v24.4s,v18.s[3]; movi v25.4s,#0x43,lsl #24; mov w4,#0x43800000; dup
\   v25.4s,w4; movi v26.4s,#0x80,lsl #24; dup v27.4s,v18.s[0]; and v26.16b,v26.16b,v27.16b; 1: fmul v0.4s,v2.4s,v16.s[2]; fadd
\   v0.4s,v0.4s,v20.4s; fmul v1.4s,v2.4s,v16.s[3]; fadd v1.4s,v1.4s,v21.4s; fadd v2.4s,v2.4s,v3.4s; fmul v4.4s,v0.4s,v17.s[0];
\   fmul v7.4s,v1.4s,v17.s[1]; fadd v4.4s,v4.4s,v7.4s; fadd v4.4s,v4.4s,v23.4s; fmul v0.4s,v0.4s,v0.4s; fmul
\   v1.4s,v1.4s,v1.4s; fadd v0.4s,v0.4s,v1.4s; fsub v0.4s,v0.4s,v24.4s; fmul v1.4s,v4.4s,v4.4s; fmul v0.4s,v0.4s,v18.s[0];
\   fsub v1.4s,v1.4s,v0.4s; fcmge v28.4s,v1.4s,#0.0; fsqrt v1.4s,v1.4s; eor v1.16b,v1.16b,v26.16b; fadd v0.4s,v4.4s,v1.4s;
\   fmul v0.4s,v0.4s,v18.s[1]; fsub v1.4s,v4.4s,v1.4s; fmul v1.4s,v1.4s,v18.s[1]; fmul v4.4s,v0.4s,v17.s[3]; fadd
\   v4.4s,v4.4s,v22.4s; fcmge v29.4s,v4.4s,#0.0; fmul v4.4s,v1.4s,v17.s[3]; fadd v4.4s,v4.4s,v22.4s; fcmge v30.4s,v4.4s,#0.0;
\   bit v1.16b,v0.16b,v29.16b; orr v29.16b,v29.16b,v30.16b; and v28.16b,v28.16b,v29.16b; fmul v4.4s,v1.4s,v25.4s; fcvtms
\   v4.4s,v4.4s; smax v4.4s,v4.4s,v5.4s; smin v4.4s,v4.4s,v6.4s; fmov x4,d4; mov x6,v4.d[1]; and x5,x4,#255; lsr x4,x4,#32;
\   and x7,x6,#255; lsr x6,x6,#32; ldr s0,[x3,x5,lsl #2]; ldr s1,[x3,x4,lsl #2]; ldr s4,[x3,x7,lsl #2]; ldr s7,[x3,x6,lsl #2];
\   ins v0.s[1],v1.s[0]; ins v0.s[2],v4.s[0]; ins v0.s[3],v7.s[0]; and v0.16b,v0.16b,v28.16b; subs w1,w1,#4; b.lt 2f; str
\   q0,[x0],#16; b.ne 1b; b 3f; 2: add w1,w1,#4; cbz w1,3f; 4: str s0,[x0],#4; ext v0.16b,v0.16b,v0.16b,#4; subs w1,w1,#1;
\   b.ne 4b; 3:
CODE K-ROUND 8B160283 28C102E1 B84046F6 8B000280 AD404470 AD414C72 0E043E64 8B040283 6F00E402 1E2E1003 6E0C0462 1E201003
  6E140462 1E211003 6E1C0462 4F00F603 6F00E405 4F0707E6 4E040614 4E0C0615 4E140636 4E140657 4E1C0658 4F026479 52A87004
  4E040C99 4F04641A 4E04065B 4E3B1F5A 4F909840 4E34D400 4FB09841 4E35D421 4E23D442 4F919004 4FB19027 4E27D484 4E37D484
  6E20DC00 6E21DC21 4E21D400 4EB8D400 6E24DC81 4F929000 4EA0D421 6EA0C83C 6EA1F821 6E3A1C21 4E21D480 4FB29000 4EA1D481
  4FB29021 4FB19804 4E36D484 6EA0C89D 4FB19824 4E36D484 6EA0C89E 6EBD1C01 4EBE1FBD 4E3D1F9C 6E39DC24 4E21B884 4EA56484
  4EA66C84 9E660084 4E183C86 92401C85 D360FC84 92401CC7 D360FCC6 BC657860 BC647861 BC677864 BC667867 6E0C0420 6E140480
  6E1C04E0 4E3C1C00 71001021 5400008B 3C810400 54FFF961 14000007 11001021 340000A1 BC004400 6E002000 71000421 54FFFFA1 ;
\ ( to n block -- ) from a picture, see canvaspl.fth. 5: the number in W5 or W6 to one that is there; 6: outside, for a
\ pattern that ends
\   add x3,x20,x22; ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; cbz w1,9f; mov x17,x30; fmov d20,x19; fmov d21,x26;
\   fmov d22,x28; ldp w4,w5,[x3]; fmov s16,w4; fmov s17,w5; ldp w6,w7,[x3,#8]; ldp w8,w9,[x3,#16]; ldp w10,w11,[x3,#24]; ldp
\   w12,w13,[x3,#32]; ldr w14,[x3,#40]; add x8,x20,x8; sub w12,w12,w10; sub w13,w13,w11; tbnz w14,#0,1f; mov w2,#32768; sub
\   w4,w4,w2; sub w5,w5,w2; 1: tst w14,#6; b.ne 11f; and w28,w14,#1; mov w19,w1; sbfiz x3,x10,#16,#32; sxtw x2,w4; sub
\   x2,x2,x3; add w3,w12,w28; lsl x3,x3,#16; cmp x2,x3; b.hs 11f; cbz w6,12f; tbnz w6,#31,13f; sub w3,w3,w2; sub w3,w3,#1;
\   udiv w16,w3,w6; b 14f; 13: neg w16,w6; udiv w16,w2,w16; 14: add w16,w16,#1; cmp w16,w19; csel w19,w16,w19,lo; 12: sbfiz
\   x3,x11,#16,#32; sxtw x15,w5; sub x15,x15,x3; add w3,w13,w28; lsl x3,x3,#16; cmp x15,x3; b.hs 11f; cbz w7,15f; tbnz
\   w7,#31,16f; sub w3,w3,w15; sub w3,w3,#1; udiv w16,w3,w7; b 17f; 16: neg w16,w7; udiv w16,w15,w16; 17: add w16,w16,#1; cmp
\   w16,w19; csel w19,w16,w19,lo; 15: sub w1,w1,w19; madd w4,w19,w6,w4; madd w5,w19,w7,w5; lsr w3,w15,#16; umaddl x3,w3,w9,x8;
\   tbz w14,#0,31f; 30: lsr w26,w15,#16; umaddl x3,w26,w9,x8; lsr w26,w2,#16; ldr w28,[x3,x26,lsl #2]; str w28,[x0],#4; add
\   w2,w2,w6; add w15,w15,w7; subs w19,w19,#1; b.ne 30b; b 35f; 31: ubfx w28,w15,#8,#8; dup v4.8b,w28; cbnz w7,33f; 32: lsr
\   w26,w2,#16; add x16,x3,x26,lsl #2; ldr d0,[x16]; ldr d1,[x16,x9]; ubfx w26,w2,#8,#8; add w2,w2,w6; dup v6.8h,w26; shll
\   v2.8h,v0.8b,#8; umlsl v2.8h,v0.8b,v4.8b; umlal v2.8h,v1.8b,v4.8b; ushll v3.4s,v2.4h,#8; umlsl v3.4s,v2.4h,v6.4h; umlal2
\   v3.4s,v2.8h,v6.8h; rshrn v3.4h,v3.4s,#16; xtn v3.8b,v3.8h; str s3,[x0],#4; subs w19,w19,#1; b.ne 32b; b 35f; 33: lsr
\   w26,w15,#16; umaddl x3,w26,w9,x8; lsr w26,w2,#16; add x3,x3,x26,lsl #2; ldr d0,[x3]; ldr d1,[x3,x9]; ubfx w26,w2,#8,#8;
\   ubfx w28,w15,#8,#8; dup v4.8b,w28; dup v6.8h,w26; add w2,w2,w6; add w15,w15,w7; shll v2.8h,v0.8b,#8; umlsl
\   v2.8h,v0.8b,v4.8b; umlal v2.8h,v1.8b,v4.8b; ushll v3.4s,v2.4h,#8; umlsl v3.4s,v2.4h,v6.4h; umlal2 v3.4s,v2.8h,v6.8h; rshrn
\   v3.4h,v3.4s,#16; xtn v3.8b,v3.8h; str s3,[x0],#4; subs w19,w19,#1; b.ne 33b; 35: cbnz w1,1b; b 36f; 11: asr w2,w4,#16; sub
\   w2,w2,w10; asr w3,w5,#16; sub w3,w3,w11; tbz w14,#3,20f; tbnz w14,#0,21f; add w15,w4,#8,lsl #12; asr w15,w15,#16; sub
\   w15,w15,w10; add w16,w5,#8,lsl #12; asr w16,w16,#16; sub w16,w16,w11; b 22f; 21: mov w15,w2; mov w16,w3; 22: tbnz
\   w14,#1,23f; cmp w15,w12; b.hi 24f; 23: tbnz w14,#2,20f; cmp w16,w13; b.ls 20f; 24: str wzr,[x0],#4; b 8f; 20: tbz
\   w14,#0,3f; bl 5f; bl 6f; madd w3,w3,w9,wzr; add x3,x8,x3; ldr w2,[x3,x2,lsl #2]; str w2,[x0],#4; b 8f; 3: add w15,w2,#1;
\   add w16,w3,#1; bl 5f; bl 6f; fmov s6,w2; fmov s7,w3; mov w2,w15; mov w3,w16; bl 5f; bl 6f; fmov w15,s6; fmov w16,s7; madd
\   w16,w16,w9,wzr; add x16,x8,x16; madd w3,w3,w9,wzr; add x3,x8,x3; ldr s0,[x16,x15,lsl #2]; ldr s1,[x16,x2,lsl #2]; ldr
\   s2,[x3,x15,lsl #2]; ldr s3,[x3,x2,lsl #2]; ubfx w2,w4,#8,#8; dup v4.8b,w2; mov w15,#256; sub w2,w15,w2; dup v5.8h,w2; uxtl
\   v0.8h,v0.8b; mul v0.4h,v0.4h,v5.4h; umlal v0.8h,v1.8b,v4.8b; uxtl v2.8h,v2.8b; mul v2.4h,v2.4h,v5.4h; umlal
\   v2.8h,v3.8b,v4.8b; ubfx w2,w5,#8,#8; dup v4.4h,w2; sub w2,w15,w2; dup v5.4h,w2; umull v0.4s,v0.4h,v5.4h; umlal
\   v0.4s,v2.4h,v4.4h; rshrn v0.4h,v0.4s,#16; xtn v0.8b,v0.8h; str s0,[x0],#4; 8: add w4,w4,w6; add w5,w5,w7; subs w1,w1,#1;
\   b.ne 1b; 36: mov x30,x17; fmov x19,d20; fmov x26,d21; fmov x28,d22; b 9f; 5: tbnz w14,#1,51f; cmp w2,#0; csel
\   w2,w2,wzr,ge; cmp w2,w12; csel w2,w2,w12,le; ret; 51: fmov s18,w15; add w15,w12,#1; fmov s19,w16; sdiv w16,w2,w15; msub
\   w2,w16,w15,w2; add w15,w2,w15; cmp w2,#0; csel w2,w2,w15,ge; fmov w15,s18; fmov w16,s19; ret; 6: tbnz w14,#2,61f; cmp
\   w3,#0; csel w3,w3,wzr,ge; cmp w3,w13; csel w3,w3,w13,le; ret; 61: fmov s18,w15; add w15,w13,#1; fmov s19,w16; sdiv
\   w16,w3,w15; msub w3,w16,w15,w3; add w15,w3,w15; cmp w3,#0; csel w3,w3,w15,ge; fmov w15,s18; fmov w16,s19; ret; 9:
CODE K-PICK 8B160283 28C102E1 B84046F6 8B000280 34001DA1 AA1E03F1 9E670274 9E670355 9E670396 29401464 1E270090 1E2700B1
  29411C66 29422468 29432C6A 2944346C B940286E 8B080288 4B0A018C 4B0B01AD 3700008E 52900002 4B020084 4B0200A5 721F05DF
  54000CC1 120001DC 2A0103F3 93707D43 93407C82 CB030042 0B1C0183 D370BC63 EB03005F 54000BA2 34000166 37F800A6 4B020063
  51000463 1AC60870 14000003 4B0603F0 1AD00850 11000610 6B13021F 1A933213 93707D63 93407CAF CB0301EF 0B1C01A3 D370BC63
  EB0301FF 54000962 34000167 37F800A7 4B0F0063 51000463 1AC70870 14000003 4B0703F0 1AD009F0 11000610 6B13021F 1A933213
  4B130021 1B061264 1B071665 53107DE3 9BA92063 3600016E 53107DFA 9BA92343 53107C5A B87A787C B800441C 0B060042 0B0701EF
  71000673 54FFFF01 1400002E 53083DFC 0E010F84 35000287 53107C5A 8B1A0870 FD400200 FC696A01 53083C5A 0B060042 4E020F46
  2E213802 2E24A002 2E248022 2F18A443 2E66A043 6E668043 0F108C63 0E212863 BC004403 71000673 54FFFDE1 14000018 53107DFA
  9BA92343 53107C5A 8B1A0863 FD400060 FC696861 53083C5A 53083DFC 0E010F84 4E020F46 0B060042 0B0701EF 2E213802 2E24A002
  2E248022 2F18A443 2E66A043 6E668043 0F108C63 0E212863 BC004403 71000673 54FFFD41 35FFF361 1400004C 13107C82 4B0A0042
  13107CA3 4B0B0063 3618026E 3700010E 1140208F 13107DEF 4B0A01EF 114020B0 13107E10 4B0B0210 14000003 2A0203EF 2A0303F0
  3708006E 6B0C01FF 54000088 371000AE 6B0D021F 54000069 B800441F 14000031 3600010E 94000038 94000048 1B097C63 8B030103
  B8627862 B8004402 14000029 1100044F 11000470 9400002F 9400003F 1E270046 1E270067 2A0F03E2 2A1003E3 94000029 94000039
  1E2600CF 1E2600F0 1B097E10 8B100110 1B097C63 8B030103 BC6F7A00 BC627A01 BC6F7862 BC627863 53083C82 0E010C44 5280200F
  4B0201E2 4E020C45 2F08A400 0E659C00 2E248020 2F08A442 0E659C42 2E248062 53083CA2 0E020C44 4B0201E2 0E020C45 2E65C000
  2E648040 0F108C00 0E212800 BC004400 0B060084 0B0700A5 71000421 54FFE9E1 AA1103FE 9E660293 9E6602BA 9E6602DC 14000023
  370800CE 7100005F 1A9FA042 6B0C005F 1A8CD042 D65F03C0 1E2701F2 1100058F 1E270213 1ACF0C50 1B0F8A02 0B0F004F 7100005F
  1A8FA042 1E26024F 1E260270 D65F03C0 371000CE 7100007F 1A9FA063 6B0D007F 1A8DD063 D65F03C0 1E2701F2 110005AF 1E270213
  1ACF0C70 1B0F8E03 0B0F006F 7100007F 1A8FA063 1E26024F 1E260270 D65F03C0 ;
\ Rounding to the nearest
\ ( -- )
\   msr fpcr,xzr
CODE ~ON D51B441F ;
: K-FAST ( -- ) V-ON ~ON ;                                        \ V-ON is in paint64.fth
