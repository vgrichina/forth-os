\ quakesoft.fth: the drawing words of forth/gpu.fth that Quake uses, done by the CPU, for
\ tests in QEMU, which has no Adreno. The interface is in quake/PLAN.md. The picture
\ stands upright as the panel does, a quarter of its size each way: 10E x 1E0 pixels of
\ 4 bytes. No mipmaps, and the textures are not smoothed, only the lightmap is.
HEX
10E CONSTANT SOFT-W   1E0 CONSTANT SOFT-H
ORIGIN C0000000 AND CONSTANT SOFT-RAM    \ the start of memory
SOFT-RAM 11000000 OR PHYS CONSTANT SOFT-FAR     \ depth, a float each
SOFT-RAM 11400000 OR PHYS CONSTANT SOFT-PIXELS
SOFT-RAM 11800000 OR PHYS CONSTANT FRESH0
SOFT-RAM 12000000 OR PHYS CONSTANT ARENA0

\ All that a batch needs to know, cells:
CREATE SOFT SOFT-PIXELS , SOFT-FAR , SOFT-W , SOFT-H ,
  0 , 0 , 0 , 0 ,                        \ 10: the texture's address, width and height; the lightmap's
  0 , 0 , 1 , 0 ,                        \ 20: BLEND, DEPTH, BACKS, HOLES
  0 , 3F800000 , 0 , 0 ,                 \ 30: depth = n * [34] + [30]; the lightmap's width
  40 ALLOT                               \ 40: the matrix, for pixels
  0 , 0 , 0 , 0 ,                        \ 80: TINT, 4 floats
\ ( vertices indices n soft -- ) after Olano and Greer: edges from x y w, so nothing has to be
\ clipped: add x0,x20,x22; ldp w3,w2,[x23],#8; ldr w1,[x23],#4; add x1,x20,x1; add x2,x20,x2;
\ ldp q28,q29,[x0,#40]; ldp q30,q31,[x0,#60]; ldp w4,w5,[x0]; add x4,x20,x4; add x5,x20,x5;
\ ldp w6,w7,[x0,#8]; 1: subs w3,w3,#3; b.lt 9f; ldp w8,w9,[x2],#8; ldr w10,[x2],#4;
\ add x8,x1,x8,lsl #5; add x9,x1,x9,lsl #5; add x10,x1,x10,lsl #5; ldr q0,[x8]; ldr q1,[x9];
\ ldr q2,[x10]; mov v16.16b,v31.16b; mov v17.16b,v31.16b; mov v18.16b,v31.16b;
\ fmla v16.4s,v28.4s,v0.s[0]; fmla v16.4s,v29.4s,v0.s[1]; fmla v16.4s,v30.4s,v0.s[2];
\ fmla v17.4s,v28.4s,v1.s[0]; fmla v17.4s,v29.4s,v1.s[1]; fmla v17.4s,v30.4s,v1.s[2];
\ fmla v18.4s,v28.4s,v2.s[0]; fmla v18.4s,v29.4s,v2.s[1]; fmla v18.4s,v30.4s,v2.s[2];
\ ldur q24,[x8,#C]; ldur q25,[x9,#C]; ldur q26,[x10,#C]; ldr s19,[x8,#1C]; ldr s20,[x9,#1C];
\ ldr s21,[x10,#1C]; uxtl v19.8h,v19.8b; uxtl v20.8h,v20.8b; uxtl v21.8h,v21.8b;
\ uxtl v19.4s,v19.4h; uxtl v20.4s,v20.4h; uxtl v21.4s,v21.4h; ucvtf v19.4s,v19.4s;
\ ucvtf v20.4s,v20.4s; ucvtf v21.4s,v21.4s; ldr q11,[x0,#80]; fmul v19.4s,v19.4s,v11.4s;
\ fmul v20.4s,v20.4s,v11.4s; fmul v21.4s,v21.4s,v11.4s; zip1 v4.4s,v16.4s,v17.4s;
\ zip2 v5.4s,v16.4s,v17.4s; zip1 v6.4s,v18.4s,v18.4s; zip2 v7.4s,v18.4s,v18.4s;
\ zip1 v0.2d,v4.2d,v6.2d; zip2 v1.2d,v4.2d,v6.2d; zip1 v2.2d,v5.2d,v7.2d; zip2 v3.2d,v5.2d,v7.2d;
\ mov v0.s[3],v0.s[0]; mov v1.s[3],v1.s[0]; mov v3.s[3],v3.s[0]; ext v4.16b,v0.16b,v0.16b,#4;
\ ext v6.16b,v1.16b,v1.16b,#4; ext v16.16b,v3.16b,v3.16b,#4; mov v4.s[3],v4.s[0];
\ mov v6.s[3],v6.s[0]; mov v16.s[3],v16.s[0]; ext v5.16b,v4.16b,v4.16b,#4;
\ ext v7.16b,v6.16b,v6.16b,#4; ext v17.16b,v16.16b,v16.16b,#4; fmul v12.4s,v6.4s,v17.4s;
\ fmls v12.4s,v16.4s,v7.4s; fmul v13.4s,v16.4s,v5.4s; fmls v13.4s,v4.4s,v17.4s;
\ fmul v14.4s,v4.4s,v7.4s; fmls v14.4s,v6.4s,v5.4s; mov v12.s[3],wzr; mov v13.s[3],wzr;
\ mov v14.s[3],wzr; fmul s15,s0,v12.s[0]; fmla s15,s1,v13.s[0]; fmla s15,s3,v14.s[0];
\ fcmp s15,#0.0; b.eq 1b; b.gt 2f; ldr w8,[x0,#28]; cbz w8,1b; fneg v12.4s,v12.4s;
\ fneg v13.4s,v13.4s; fneg v14.4s,v14.4s; fneg s15,s15; 2: ldr s8,[x0,#34]; fdiv s8,s8,s15;
\ fmul v22.4s,v2.4s,v8.s[0]; ldr s27,[x0,#30]; mov w8,#0; mov w9,w6; mov w10,#0; mov w11,w7;
\ fminv s5,v3.4s; fmov s6,#0.125; fcmp s5,s6; b.lt 3f; fdiv v4.4s,v0.4s,v3.4s;
\ fdiv v5.4s,v1.4s,v3.4s; fminv s6,v4.4s; fmaxv s7,v4.4s; fcvtms w8,s6; fcvtps w9,s7;
\ fminv s6,v5.4s; fmaxv s7,v5.4s; fcvtms w10,s6; fcvtps w11,s7; bic w8,w8,w8,asr #1F;
\ bic w10,w10,w10,asr #1F; cmp w9,w6; csel w9,w9,w6,lt; cmp w11,w7; csel w11,w11,w7,lt; 3:
\ cmp w8,w9; b.ge 1b; 4: cmp w10,w11; b.ge 1b; fmov s6,#0.5; scvtf s4,w8; fadd s4,s4,s6;
\ scvtf s5,w10; fadd s5,s5,s6; mov v16.16b,v14.16b; fmla v16.4s,v12.4s,v4.s[0];
\ fmla v16.4s,v13.4s,v5.s[0]; madd w12,w10,w6,w8; add x13,x5,x12,lsl #2; add x12,x4,x12,lsl #2;
\ sub w14,w9,w8; 5: fcmlt v5.4s,v16.4s,#0.0; umaxv s5,v5.4s; fmov w15,s5; cbnz w15,8f;
\ faddp v6.4s,v16.4s,v16.4s; faddp s6,v6.2s; fcmp s6,#0.0; b.le 8f; fmul v7.4s,v16.4s,v22.4s;
\ mov v7.s[3],wzr; faddp v7.4s,v7.4s,v7.4s; faddp s7,v7.2s; fadd s7,s7,s27; fmov s8,#-1.0;
\ fcmp s7,s8; b.lt 8f; ldr w15,[x0,#24]; cbz w15,6f; ldr s8,[x13]; fcmp s7,s8; b.gt 8f; 6:
\ fmov s8,#1.0; fdiv s6,s8,s6; fmul v17.4s,v16.4s,v6.s[0]; fmul v10.4s,v19.4s,v17.s[0];
\ fmla v10.4s,v20.4s,v17.s[1]; fmla v10.4s,v21.4s,v17.s[2]; fmul v9.4s,v24.4s,v17.s[0];
\ fmla v9.4s,v25.4s,v17.s[1]; fmla v9.4s,v26.4s,v17.s[2]; ldr w15,[x0,#10]; cbz w15,7f;
\ ldr d18,[x0,#14]; scvtf v23.2s,v18.2s; frintm v11.2s,v9.2s; fsub v11.2s,v9.2s,v11.2s;
\ fmul v11.2s,v11.2s,v23.2s; fcvtzs v11.2s,v11.2s; movi v8.2s,#1; sub v8.2s,v18.2s,v8.2s;
\ smin v11.2s,v11.2s,v8.2s; fmov w16,s11; mov w17,v11.s[1]; fmov w22,s18; madd w16,w17,w22,w16;
\ add x15,x20,x15; ldr s11,[x15,x16,lsl #2]; uxtl v11.8h,v11.8b; uxtl v11.4s,v11.4h;
\ ucvtf v11.4s,v11.4s; fmul v10.4s,v10.4s,v11.4s; mov w16,#FF; ucvtf s11,w16;
\ dup v11.4s,v11.s[0]; fdiv v10.4s,v10.4s,v11.4s; ldr w15,[x0,#1C]; cbz w15,7f; add x15,x20,x15;
\ ldr w22,[x0,#38]; scvtf s18,w22; ext v9.16b,v9.16b,v9.16b,#8; fmul v9.2s,v9.2s,v18.s[0];
\ fmov v18.2s,#0.5; fsub v9.2s,v9.2s,v18.2s; frintm v18.2s,v9.2s; fsub v9.2s,v9.2s,v18.2s;
\ fcvtzs v18.2s,v18.2s; fmov w16,s18; mov w17,v18.s[1]; smaddl x16,w17,w22,x16;
\ add x15,x15,w16,sxtw; ldrb w16,[x15]; ldrb w17,[x15,#1]; ucvtf s18,w16; ucvtf s8,w17;
\ fsub s8,s8,s18; fmadd s18,s8,s9,s18; add x15,x15,w22,uxtw; ldrb w16,[x15]; ldrb w17,[x15,#1];
\ ucvtf s11,w16; ucvtf s8,w17; fsub s8,s8,s11; fmadd s11,s8,s9,s11; fsub s11,s11,s18;
\ fmla s18,s11,v9.s[1]; mov w16,#3C000000; fmov s8,w16; fmul s18,s18,s8; mov s11,v10.s[3];
\ fmul v10.4s,v10.4s,v18.s[0]; mov v10.s[3],v11.s[0]; 7: mov w15,#FF; ucvtf s18,w15;
\ dup v18.4s,v18.s[0]; fmin v10.4s,v10.4s,v18.4s; ldr w15,[x0,#2C]; cbz w15,10f; mov w16,#80;
\ ucvtf s8,w16; mov s11,v10.s[3]; fcmp s11,s8; b.lt 8f; 10: ldr w15,[x0,#20]; cbz w15,12f;
\ ldr s11,[x12]; uxtl v11.8h,v11.8b; uxtl v11.4s,v11.4h; ucvtf v11.4s,v11.4s; cmp w15,#2;
\ b.eq 11f; b.gt 13f; mov s23,v10.s[3]; fsub v10.4s,v10.4s,v11.4s; fdiv s23,s23,s18;
\ fmul v10.4s,v10.4s,v23.s[0]; fadd v10.4s,v10.4s,v11.4s; b 12f; 11: fmul v10.4s,v10.4s,v11.4s;
\ fdiv v10.4s,v10.4s,v18.4s; b 12f; 13: fadd v10.4s,v10.4s,v11.4s; fmin v10.4s,v10.4s,v18.4s; 12:
\ fcvtnu v10.4s,v10.4s; xtn v10.4h,v10.4s; xtn v10.8b,v10.8h; str s10,[x12]; ldr w15,[x0,#24];
\ cmp w15,#1; b.ne 8f; str s7,[x13]; 8: fadd v16.4s,v16.4s,v12.4s; add x12,x12,#4;
\ add x13,x13,#4; subs w14,w14,#1; b.ne 5b; add w10,w10,#1; b 4b; 9: ldr w22,[x23],#4
CODE SOFT-BATCH
  8B160280 28C10AE3 B84046E1 8B010281 8B020282 AD42741C AD437C1E 29401404 8B040284 8B050285
  29411C06 71000C63 540020EB 28C12448 B840444A 8B081428 8B091429 8B0A142A 3DC00100 3DC00121
  3DC00142 4EBF1FF0 4EBF1FF1 4EBF1FF2 4F801390 4FA013B0 4F801BD0 4F811391 4FA113B1 4F811BD1
  4F821392 4FA213B2 4F821BD2 3CC0C118 3CC0C139 3CC0C15A BD401D13 BD401D34 BD401D55 2F08A673
  2F08A694 2F08A6B5 2F10A673 2F10A694 2F10A6B5 6E21DA73 6E21DA94 6E21DAB5 3DC0200B 6E2BDE73
  6E2BDE94 6E2BDEB5 4E913A04 4E917A05 4E923A46 4E927A47 4EC63880 4EC67881 4EC738A2 4EC778A3
  6E1C0400 6E1C0421 6E1C0463 6E002004 6E012026 6E032070 6E1C0484 6E1C04C6 6E1C0610 6E042085
  6E0620C7 6E102211 6E31DCCC 4EA7CE0C 6E25DE0D 4EB1CC8D 6E27DC8E 4EA5CCCE 4E1C1FEC 4E1C1FED
  4E1C1FEE 5F8C900F 5F8D102F 5F8E106F 1E2021E8 54FFF6C0 540000EC B9402808 34FFF668 6EA0F98C
  6EA0F9AD 6EA0F9CE 1E2141EF BD403408 1E2F1908 4F889056 BD40301B 52800008 2A0603E9 5280000A
  2A0703EB 6EB0F865 1E281006 1E2620A0 5400022B 6E23FC04 6E23FC25 6EB0F886 6E30F887 1E3000C8
  1E2800E9 6EB0F8A6 6E30F8A7 1E3000CA 1E2800EB 0AA87D08 0AAA7D4A 6B06013F 1A86B129 6B07017F
  1A87B16B 6B09011F 54FFF22A 6B0B015F 54FFF1EA 1E2C1006 1E220104 1E262884 1E220145 1E2628A5
  4EAE1DD0 4F841190 4F8511B0 1B06214C 8B0C08AD 8B0C088C 4B08012E 4EA0EA05 6EB0A8A5 1E2600AF
  3500100F 6E30D606 7E30D8C6 1E2020C8 54000F8D 6E36DE07 4E1C1FE7 6E27D4E7 7E30D8E7 1E3B28E7
  1E3E1008 1E2820E0 54000E8B B940240F 3400008F BD4001A8 1E2820E0 54000DEC 1E2E1008 1E261906
  4F869211 4F91926A 4FB1128A 4F911AAA 4F919309 4FB11329 4F911B49 B940100F 340007AF FC414012
  0E21DA57 0E21992B 0EABD52B 2E37DD6B 0EA1B96B 0F000428 2EA88648 0EA86D6B 1E260170 0E0C3D71
  1E260256 1B164230 8B0F028F BC7079EB 2F08A56B 2F10A56B 6E21D96B 6E2BDD4A 52801FF0 1E23020B
  4E04056B 6E2BFD4A B9401C0F 3400048F 8B0F028F B9403816 1E2202D2 6E094129 0F929129 0F03F412
  0EB2D529 0E219932 0EB2D529 0EA1BA52 1E260250 0E0C3E51 9B364230 8B30C1EF 394001F0 394005F1
  1E230212 1E230228 1E323908 1F094912 8B3641EF 394001F0 394005F1 1E23020B 1E230228 1E2B3908
  1F092D0B 1E32396B 5FA91172 52A78010 1E270208 1E280A52 5E1C054B 4F92914A 6E1C056A 52801FEF
  1E2301F2 4E040652 4EB2F54A B9402C0F 340000CF 52801010 1E230208 5E1C054B 1E282160 540003AB
  B940200F 3400026F BD40018B 2F08A56B 2F10A56B 6E21D96B 710009FF 54000100 5400014C 5E1C0557
  4EABD54A 1E321AF7 4F97914A 4E2BD54A 14000006 6E2BDD4A 6E32FD4A 14000003 4E2BD54A 4EB2F54A
  6E21A94A 0E61294A 0E21294A BD00018A B940240F 710005FF 54000041 BD0001A7 4E2CD610 9100118C
  910011AD 710005CE 54FFEF21 1100054A 17FFFF69 B84046F6 ;
\ ( a n x -- ) n cells: ldp w1,w0,[x23],#8; add x0,x20,x0; 1: str w22,[x0],#4; subs w1,w1,#1;
\ b.ne 1b; ldr w22,[x23],#4
CODE SOFT-FILL 28C102E1 8B000280 B8004416 71000421 54FFFFC1 B84046F6 ;
\ a new mapping is seen: dsb sy; isb
CODE SOFT-SYNC D5033F9F D5033FDF ;
\ --- state ---
: BLEND    SOFT 20 + ! ;
: DEPTH    SOFT 24 + ! ;
: BACKS    SOFT 28 + ! ;
: HOLES    SOFT 2C + ! ;
: DEPTHS   ( near far -- ) \ 0 .. 1 in z from -1 to 1; here near is always 0
  OVER F- SOFT 34 + !  SOFT 34 + @ F+ 1.0 F- SOFT 30 + ! ;
: TINT     ( aabbggrr -- )
  4 FOR DUP 4 R@ - 8 * RSHIFT FF AND S>F F# 255 F/  4 R@ - 4 * SOFT 80 + + ! NEXT DROP ;
\ x' = (x + w) W/2 and y' = (w - y) H/2 in each column
: PLACE    ( a -- )
  SOFT 40 + 4 FOR
    OVER @ 2 PICK C + @ F+ SOFT-W S>F F# 2 F/ F* OVER !
    OVER C + @ 2 PICK 4 + @ F- SOFT-H S>F F# 2 F/ F* OVER 4 + !
    OVER 8 + @ OVER 8 + !  OVER C + @ OVER C + !  10 + SWAP 10 + SWAP
  NEXT 2DROP ;

\ --- images: width, height, levels, kind, then the address of each level ---
VARIABLE ARENA>   VARIABLE FRESH>
: ROOM-FOR ( bytes -- a ) ARENA> @ 3F + -40 AND SWAP OVER + ARENA> ! ;
: FRESH    ( bytes -- a ) FRESH> @ 3F + -40 AND SWAP OVER + FRESH> ! ;
: PIXEL    ( image -- bytes ) C + @ F AND 1 = IF 1 ELSE 4 THEN ;
: IMAGE    ( w h levels kind -- image )
  20 ROOM-FOR >R  R@ C + ! R@ 8 + ! R@ 4 + ! R@ !
  R@ 8 + @ 0 BEGIN 2DUP > WHILE                          ( levels n )
    R@ @ OVER RSHIFT  R@ 4 + @ 2 PICK RSHIFT * R@ PIXEL * ROOM-FOR
    OVER 4 * R@ + 10 + !  1+ REPEAT 2DROP R> ;
: LEVEL    ( n image -- a w h bytes-a-line )
  >R DUP 4 * R@ + 10 + @ SWAP  R@ @ OVER RSHIFT  R@ 4 + @ ROT RSHIFT  OVER R> PIXEL * ;
: PIXELS!  ( from n image -- ) LEVEL * NIP COPIED ;
: INKED    ( from colors n image -- )
  LEVEL DROP * SWAP >R                   ( from colors n ; to )
  BEGIN DUP WHILE 1- 2 PICK OVER + C@ 4 * 2 PICK + @  OVER 4 * R@ + ! REPEAT
  R> 2DROP 2DROP ;
VARIABLE TEXTURE-IN  VARIABLE LIGHT-IN
: USE      TEXTURE-IN ! ;
: LIGHTS   LIGHT-IN ! ;
VARIABLE SHADING                         \ 0 color, 1 and texture, 2 and lightmap
: PLAIN 0 SHADING ! ;   : SHADED 1 SHADING ! ;   : LIGHTMAPPED 2 SHADING ! ;
VARIABLE MESH-AT
: MESH     MESH-AT ! ;
VARIABLE BATCHES                         \ for the curious
VARIABLE CORNERS#
: BATCH    ( indices n -- )
  1 BATCHES +!  DUP CORNERS# +!
  0 SOFT 10 + !  0 SOFT 1C + !
  SHADING @ IF TEXTURE-IN @ DUP 10 + @ SOFT 10 + ! DUP @ SOFT 14 + !  4 + @ SOFT 18 + ! THEN
  SHADING @ 2 = IF LIGHT-IN @ DUP 10 + @ SOFT 1C + ! @ SOFT 38 + ! THEN
  MESH-AT @ ROT ROT SOFT SOFT-BATCH ;

\ --- pictures ---
: CLEAR    ( rrggbb -- )
  DUP FF AND 10 LSHIFT OVER FF00 AND OR SWAP 10 RSHIFT FF AND OR FF000000 OR
  SOFT-PIXELS SOFT-W SOFT-H * ROT SOFT-FILL  SOFT-FAR SOFT-W SOFT-H * 1.0 SOFT-FILL
  0 DEPTH 0 BLEND 0 HOLES -1 BACKS 0 1.0 DEPTHS -1 TINT ;
\ ( from to stride -- ) one row of pixels to 4 rows of the panel, 4 wide, 3 bytes each
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; mov w2,#4; 1: mov x3,x0; mov x4,x1;
\ mov w5,#10E; 2: ldr w6,[x3],#4; rev w6,w6; lsr w6,w6,#8; orr w7,w6,w6,lsl #18; lsr w8,w6,#8;
\ orr w8,w8,w6,lsl #10; lsr w9,w6,#10; orr w9,w9,w6,lsl #8; stp w7,w8,[x4],#8; str w9,[x4],#4;
\ subs w5,w5,#1; b.ne 2b; add x1,x1,w22,uxtw; subs w2,w2,#1; b.ne 1b; ldr w22,[x23],#4
CODE SOFT-ROW
  28C102E1 8B000280 8B010281 52800082 AA0003E3 AA0103E4 528021C5 B8404466 5AC008C6 53087CC6
  2A0660C7 53087CC8 2A064108 53107CC9 2A062129 28812087 B8004489 710004A5 54FFFEA1 8B364021
  71000442 54FFFDE1 B84046F6 ;
: NEXT-SHOWN ( -- ok? ) \ to where the console is
  BEGIN SENDING? WHILE POLL REPEAT
  SOFT-H FOR R@ 1- DUP SOFT-W * 4 * SOFT-PIXELS + SWAP 4 * PANEL-ROW ROW-BYTES SOFT-ROW NEXT
  SEND  FRESH0 FRESH> !  -1 ;
: GPU-OPEN ( -- ok? ) \ 30 MB at 11000000, as the phone has them, in cached memory
  705 SOFT-RAM 11000000 OR 18 BLOCKS SOFT-SYNC  ARENA0 ARENA> !  FRESH0 FRESH> !  -1 ;
: OWN      ( xt -- ) 1 BUSY !  CATCH  ALL-CHANGED 0 BUSY !  THROW ;
