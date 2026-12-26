\ paint64.fth: machine code for the two inner parts of paint.fth, on ARM. Load it right after that.
\ It gives the same pixels as FILL-PLAIN and BLEND-PLAIN, see test/paint.js.
HEX
\ FILL-FAST ( box -- ) 8 pixels at a time, the rest one by one
\ add x3,x20,x22; ldp w0,w1,[x3]; add x0,x20,x0; ldp w2,w4,[x3,#8]; ldr w5,[x3,#16]; dup v0.4s,w5
\ mov v1.16b,v0.16b; 1: mov x6,x0; mov w7,w2; subs w7,w7,#8; b.lo 3f; 2: stp q0,q1,[x6],#32; subs w7,w7,#8
\ b.hs 2b; 3: adds w7,w7,#8; b.eq 5f; 4: str w5,[x6],#4; subs w7,w7,#1; b.ne 4b; 5: add x0,x0,x1; subs w4,w4,#1
\ b.ne 1b; ldr w22,[x23],#4
CODE FILL-FAST
  8B160283 29400460 8B000280 29411062 B9401065 4E040CA0 4EA01C01 AA0003E6 2A0203E7 710020E7 54000083 AC8104C0
  710020E7 54FFFFC2 310020E7 54000080 B80044C5 710004E7 54FFFFC1 8B010000 71000484 54FFFE41 B84046F6 ;

\ BLEND-FAST ( box -- ) the same; 8 pixels without ink are passed over
\ add x3,x20,x22; ldp w0,w1,[x3]; add x0,x20,x0; ldp w2,w4,[x3,#8]; ldp w5,w8,[x3,#16]; ldr w9,[x3,#24]
\ add x8,x20,x8; dup v28.4s,w5; dup v16.8b,v28.b[0]; dup v17.8b,v28.b[1]; dup v18.8b,v28.b[2]; dup v19.8b,v28.b[3]
\ 1: mov x6,x0; mov x7,x8; mov w10,w2; subs w10,w10,#8; b.lo 4f; 2: ldr d0,[x7],#8; fmov x11,d0; cbz x11,3f
\ ld4 {v4.8b-v7.8b},[x6]; mvn v1.8b,v0.8b; umull v20.8h,v0.8b,v16.8b; umull v21.8h,v0.8b,v17.8b
\ umull v22.8h,v0.8b,v18.8b; umull v23.8h,v0.8b,v19.8b; umlal v20.8h,v1.8b,v4.8b; umlal v21.8h,v1.8b,v5.8b
\ umlal v22.8h,v1.8b,v6.8b; umlal v23.8h,v1.8b,v7.8b; urshr v24.8h,v20.8h,#8; urshr v25.8h,v21.8h,#8
\ urshr v26.8h,v22.8h,#8; urshr v27.8h,v23.8h,#8; raddhn v4.8b,v20.8h,v24.8h; raddhn v5.8b,v21.8h,v25.8h
\ raddhn v6.8b,v22.8h,v26.8h; raddhn v7.8b,v23.8h,v27.8h; st4 {v4.8b-v7.8b},[x6]; 3: add x6,x6,#32
\ subs w10,w10,#8; b.hs 2b; 4: adds w10,w10,#8; b.eq 7f; 5: ldrb w11,[x7],#1; cbz w11,6f; dup v0.8b,w11
\ mvn v1.8b,v0.8b; ldr s4,[x6]; umull v20.8h,v0.8b,v28.8b; umlal v20.8h,v1.8b,v4.8b; urshr v24.8h,v20.8h,#8
\ raddhn v4.8b,v20.8h,v24.8h; str s4,[x6]; 6: add x6,x6,#4; subs w10,w10,#1; b.ne 5b; 7: add x0,x0,x1
\ add x8,x8,x9; subs w4,w4,#1; b.ne 1b; ldr w22,[x23],#4
CODE BLEND-FAST
  8B160283 29400460 8B000280 29411062 29422065 B9401869 8B080288 4E040CBC 0E010790 0E030791 0E050792 0E070793
  AA0003E6 AA0803E7 2A0203EA 7100214A 54000343 FC4084E0 9E66000B B400028B 0C4000C4 2E205801 2E30C014 2E31C015
  2E32C016 2E33C017 2E248034 2E258035 2E268036 2E278037 6F182698 6F1826B9 6F1826DA 6F1826FB 2E384284 2E3942A5
  2E3A42C6 2E3B42E7 0C0000C4 910080C6 7100214A 54FFFD02 3100214A 540001C0 384014EB 3400012B 0E010D60 2E205801
  BD4000C4 2E3CC014 2E248034 6F182698 2E384284 BD0000C4 910010C6 7100054A 54FFFE81 8B010000 8B090108 71000484
  54FFFA01 B84046F6 ;

\ COPY-OPAQUE-ROW ( to from count -- opaque? ) Copy contiguous fully opaque pixels.
\ Stop before a nonopaque pixel. A scalar retry may rewrite already copied opaque pixels.
CODE COPY-OPAQUE-ROW
  28C102E1 8B204280 8B214281 710022D6 54000163 ACC10420 4E211C02 6F280442 6EB1A842 1E260042 7103FC5F 540001E1
  AC810400 710022D6 54FFFEE2 310022D6 54000100 B8404422 53187C43 7103FC7F 540000C1 B8004402 710006D6 54FFFF41
  12800016 D65F03C0 52800016 ;

\ MIX-OPAQUE-ROWS ( to row1 row2 fraction count -- opaque? ) Vertical bilinear sample.
\ Stop before a nonopaque pixel. A scalar retry may rewrite already copied opaque pixels.
CODE MIX-OPAQUE-ROWS
  28C10AE3 28C102E1 8B204280 8B214281 8B224282 4E020C64 52802004 4B030084 4E020C85 710012D6 540002C3 3CC10420
  3CC10441 4E211C02 6F280442 6EB1A842 1E260043 7103FC7F 54000441 2F08A402 2F08A423 6F08A406 6F08A427 4E659C42
  4E659CC6 4E649462 4E6494E6 0F088440 4F0884C0 3C810400 710012D6 54FFFD82 310012D6 54000220 B8404423 B8404444
  0A040065 53187CA5 7103FCBF 540001A1 1E270060 1E270081 2F08A402 2F08A423 4E659C42 4E649462 0F088440 BC004400
  710006D6 54FFFE21 12800016 D65F03C0 52800016 ;

\ SMOOTH-FAST ( args -- ) bilinear interpolation of four premultiplied pixels, then OVER!, with the same truncation as BETWEEN2.
\ args: to, row1, row2, vertical fraction, first x in 16.16, last source x, x in 16.16, step, count.
\ add x0,x20,x22;  ldp w1,w2,[x0];  ldp w3,w4,[x0,#8];  ldp w5,w6,[x0,#16];  ldp w7,w8,[x0,#24];
\ ldr w9,[x0,#32];  add x1,x20,x1;  add x2,x20,x2;  add x3,x20,x3;  dup v6.8h,w4;  mov w13,#256;
\ sub w13,w13,w4;  dup v7.8h,w13; 1:;  sub w10,w7,#8,lsl #12;  cmp w10,w5;  csel w10,w10,w5,ge;
\ ubfx w11,w10,#8,#8;  lsr w10,w10,#16;  add w12,w10,#1;  cmp w12,w6;  csel w12,w12,w6,le;
\ ldr s0,[x2,w10,uxtw #2];  ldr s1,[x3,w10,uxtw #2];  ldr s2,[x2,w12,uxtw #2];  ldr s3,[x3,w12,uxtw #2];
\ ushll v0.8h,v0.8b,#0;  ushll v1.8h,v1.8b,#0;  ushll v2.8h,v2.8b,#0;  ushll v3.8h,v3.8b,#0;
\ mul v0.8h,v0.8h,v7.8h;  mla v0.8h,v1.8h,v6.8h;  mul v2.8h,v2.8h,v7.8h;  mla v2.8h,v3.8h,v6.8h;
\ ushr v0.8h,v0.8h,#8;  ushr v2.8h,v2.8h,#8;  dup v4.8h,w11;  mov w13,#256;  sub w13,w13,w11;  dup v5.8h,w13;
\ mul v0.8h,v0.8h,v5.8h;  mla v0.8h,v2.8h,v4.8h;  shrn v0.8b,v0.8h,#8;  umov w13,v0.b[3];  cbz w13,3f;
\ cmp w13,#255;  b.eq 2f;  add w13,w13,w13,lsr #7;  mov w14,#256;  sub w13,w14,w13;  dup v4.8h,w13;
\ ldr s1,[x1];  ushll v1.8h,v1.8b,#0;  mul v1.8h,v1.8h,v4.8h;  shrn v1.8b,v1.8h,#8;  umov w14,v1.s[0];
\ umov w13,v0.s[0];  add w13,w13,w14;  orr w13,w13,#0xff000000;  str w13,[x1];  b 3f; 2:;  str s0,[x1]; 3:;
\ add x1,x1,#4;  add w7,w7,w8;  subs w9,w9,#1;  b.ne 1b;
\ ldr w22,[x23],#4
CODE SMOOTH-FAST
  8B160280 29400801 29411003 29421805 29432007 B9402009 8B010281 8B020282 8B030283 4E020C86 5280200D 4B0401AD
  4E020DA7 514020EA 6B05015F 1A85A14A 53083D4B 53107D4A 1100054C 6B06019F 1A86D18C BC6A5840 BC6A5861 BC6C5842
  BC6C5863 2F08A400 2F08A421 2F08A442 2F08A463 4E679C00 4E669420 4E679C42 4E669462 6F180400 6F180442 4E020D64
  5280200D 4B0B01AD 4E020DA5 4E659C00 4E649440 0F088400 0E073C0D 3400024D 7103FDBF 540001E0 0B4D1DAD 5280200E
  4B0D01CD 4E020DA4 BD400021 2F08A421 4E649C21 0F088421 0E043C2E 0E043C0D 0B0E01AD 32081DAD B900002D 14000002
  BD000020 91001021 0B0800E7 71000529 54FFF9A1 B84046F6 ;
: UNIT-SMOOTH ( to -- opaque? )
  SAMPLE-X @ 10 RSHIFT 4 * DUP ROW1 @ + SWAP ROW2 @ +
  2DUP = DEEPER @ 0= OR IF DROP BOX-W @ COPY-OPAQUE-ROW EXIT THEN
  DEEPER @ BOX-W @ MIX-OPAQUE-ROWS ;
: SMOOTH-NATIVE ( to -- )
  X-STEP @ 10000 = SAMPLE-X @ FFFF AND 8000 = AND IF DUP UNIT-SMOOTH IF DROP EXIT THEN THEN
  SMOOTH-ROW-ARGS SMOOTH-FAST ;

\ NEAREST-FAST ( args -- ) a row with integer sampling, using the first source row and x, step and count of PICTURE-ROW-ARGS.
\ add x0,x20,x22;  ldp w1,w2,[x0];  ldp w7,w8,[x0,#24];  ldr w9,[x0,#32];  add x1,x20,x1;  add x2,x20,x2; 1:;
\ lsr w10,w7,#16;  ldr w11,[x2,w10,uxtw #2];  lsr w13,w11,#24;  cbz w13,3f;  cmp w13,#255;  b.eq 2f;
\ add w13,w13,w13,lsr #7;  mov w14,#256;  sub w13,w14,w13;  dup v4.8h,w13;  ldr s1,[x1];  ushll v1.8h,v1.8b,#0;
\ mul v1.8h,v1.8h,v4.8h;  shrn v1.8b,v1.8h,#8;  umov w14,v1.s[0];  add w11,w11,w14;  orr w11,w11,#0xff000000;
\ 2:;  str w11,[x1]; 3:;  add x1,x1,#4;  add w7,w7,w8;  subs w9,w9,#1;  b.ne 1b;
\ ldr w22,[x23],#4
CODE NEAREST-FAST
  8B160280 29400801 29432007 B9402009 8B010281 8B020282 53107CEA B86A584B 53187D6D 340001ED 7103FDBF 54000180
  0B4D1DAD 5280200E 4B0D01CD 4E020DA4 BD400021 2F08A421 4E649C21 0F088421 0E043C2E 0B0E016B 32081D6B B900002B
  91001021 0B0800E7 71000529 54FFFD61 B84046F6 ;
: NEAREST-NATIVE ( to -- )
  X-STEP @ 10000 = IF
    DUP Y-AT @ 10 RSHIFT SOURCE-ROW SAMPLE-X @ 10 RSHIFT 4 * + BOX-W @ COPY-OPAQUE-ROW IF DROP EXIT THEN
  THEN NEAREST-ROW-ARGS NEAREST-FAST ;

\ OP-COPY-FAST ( from to count -- ) copy a saved backdrop, which is disjoint.
CODE OP-COPY-FAST
  28C102E1 8B204280 8B214281 710022D6 540000A3 ACC10400 AC810420 710022D6 54FFFFA2
  310022D6 540000A0 B8404402 B8004422 710006D6 54FFFFA1 B84046F6 ;
\ OP-MIX-FAST ( to back alpha count -- ) MIX2 over a row, four pixels at once.
\ For a = alpha + (alpha >> 7), the channels are (front*a + back*(256-a)) >> 8.
\ W22 counts pixels. The tail uses the same lane arithmetic and stores one pixel.
CODE OP-MIX-FAST
  28C106E2 B84046E0 8B204280 8B214281 0B421C42 52802003 4B020063 4E020C44
  4E020C65 52BFE003 4E040C66 710012D6 54000223 3DC00000 3CC10421 2F08A402
  6F08A403 2F08A427 6F08A430 4E649C42 4E649C63 4E6594E2 4E659603 0F088440
  4F088460 4EA61C00 3C810400 710012D6 54FFFE22 310012D6 54000180 BD400000
  BC404421 2F08A402 2F08A427 4E649C42 4E6594E2 0F088440 4EA61C00 BC004400
  710006D6 54FFFEC1 B84046F6 ;

\ The vector registers are allowed on each core by itself
\ mov x0,#0x300000; msr cpacr_el1,x0; isb
CODE V-ON D2A00600 D5181040 D5033FDF ;
\ Rounded fills, borders and clips. See tools/paint-cover.s.
CODE COVER-FAST
  8B160280 28C10EE1 28C112E2 28C11AE5 28C11EE8 B84046F6 8B070287 8B080288 34000861 52801FF1 52800010 2A0203E9
  2A0303EA AA0703EF 294031EB 6B0B013F 540004E2 6B0C015F 540004A2 B94009ED 6B09016B 4B0A018C 6B0D013F 1A9FB7EE
  1A8BB129 4B0901A9 531F7929 0B0E0529 71000529 5400038D 6B0D015F 1A9FB7EB 1A8CB14A 4B0A01AA 531F794A 0B0B054A
  7100054A 5400028D 0B0B05CE 4A0B01CE 1ACE24CE 3600020E 0B0D01AE 110005CE 1B0E7DCE 1B09B92E 1B0AB94E 710001DF
  540000ED 531D71AD 6B0D01DF 540000CA 1B117DCE 1ACD09CE 14000004 5280000E 14000002 2A1103EE EB0801FF 54000100
  2A0E03F0 34000105 340000F0 4B050049 4B05006A AA0803EF 17FFFFCC 6B0E0210 1A9FC210 1B047E10 1AD10A10 38001410
  11000442 71000421 54FFF801 ;
: COV-FAST ( -- )
  OUTER SH-INNER CORNERS @ RING @ ALPHA# @ P-X @ SH-X @ - P-Y @ SH-Y @ - BOX-W @ COV# MIN COV COVER-FAST ;
: QUICK-PAINT ( -- ) V-ON  ['] COV-FAST 'COV-ROW !  ['] FILL-FAST 'FILL !  ['] BLEND-FAST 'BLEND ! ['] SMOOTH-NATIVE 'SMOOTH-ROW ! ['] NEAREST-NATIVE 'NEAREST-ROW !
  ['] OP-COPY-FAST 'OP-COPY ! ['] OP-MIX-FAST 'OP-MIX ! ;
QUICK-PAINT

\ ( address count -- opaque? ) Nonempty groups of 16 RGBA pixels. A bitwise
\ AND leaves all alpha bits set exactly when every pixel is opaque.
\ ldr w0,[x23],#4; add x0,x20,x0; movi v0.16b,#255
\ 1: ldp q1,q2,[x0],#32; ldp q3,q4,[x0],#32; and v1.16b,v1.16b,v2.16b; and v3.16b,v3.16b,v4.16b
\ and v0.16b,v0.16b,v1.16b; and v0.16b,v0.16b,v3.16b; subs w22,w22,#16; b.ne 1b
\ ushr v0.4s,v0.4s,#24; uminv s0,v0.4s; fmov w22,s0; cmp w22,#255; csetm w22,eq
CODE OPAQUE-16
  B84046E0 8B000280 4F07E7E0 ACC10801 ACC11003 4E221C21 4E241C63 4E211C00
  4E231C00 710042D6 54FFFF21 6F280400 6EB1A800 1E260016 7103FEDF 5A9F13F6 ;
