\ paicode.fth: the machine code of paint.fth, for the phone. The PC has its own.
\ Pictures in memory are 640 bytes a row
HEX
\ ( a max c -- n ) how many bytes are c; RUN<> are not; RUN< backwards
\ ldp w1,w0,[x23],#8; add x0,x20,x0; mov w2,#0; 1: cmp w2,w1; b.ge 2f; ldrb w3,[x0],#1;
\ cmp w3,w22,uxtb; b.ne 2f; add w2,w2,#1; b 1b; 2: mov w22,w2
CODE RUN=
  28C102E1 8B000280 52800002 6B01005F 540000CA 38401403 6B36007F 54000061 11000442 17FFFFFA
  2A0203F6 ;
\ ldp w1,w0,[x23],#8; add x0,x20,x0; mov w2,#0; 1: cmp w2,w1; b.ge 2f; ldrb w3,[x0],#1;
\ cmp w3,w22,uxtb; b.eq 2f; add w2,w2,#1; b 1b; 2: mov w22,w2
CODE RUN<>
  28C102E1 8B000280 52800002 6B01005F 540000CA 38401403 6B36007F 54000060 11000442 17FFFFFA
  2A0203F6 ;
\ ldp w1,w0,[x23],#8; add x0,x20,x0; mov w2,#0; 1: cmp w2,w1; b.ge 2f; ldrb w3,[x0],#-1;
\ cmp w3,w22,uxtb; b.ne 2f; add w2,w2,#1; b 1b; 2: mov w22,w2
CODE RUN<
  28C102E1 8B000280 52800002 6B01005F 540000CA 385FF403 6B36007F 54000061 11000442 17FFFFFA
  2A0203F6 ;
\ ( from to w h -- )
\ ldp w3,w2,[x23],#8; ldr w1,[x23],#4; add x1,x20,x1; add x2,x20,x2; cmp w22,#0; b.le 3f;
\ cbz w3,3f; 1: mov x4,#0; 2: ldrb w5,[x1,x4]; strb w5,[x2,x4]; add x4,x4,#1; cmp w4,w3; b.ne 2b;
\ add x1,x1,#640; add x2,x2,#640; subs w22,w22,#1; b.ne 1b; 3: ldr w22,[x23],#4
CODE BLT
  28C10AE3 B84046E1 8B010281 8B020282 710002DF 5400018D 34000163 D2800004 38646825 38246845
  91000484 6B03009F 54FFFF81 910A0021 910A0042 710006D6 54FFFEE1 B84046F6 ;
\ ( from to w h -- ) each pixel becomes 4x4
\ ldp w3,w2,[x23],#8; ldr w1,[x23],#4; add x1,x20,x1; add x2,x20,x2; mov w6,#0x01010101;
\ 1: mov x4,#0; 2: ldrb w5,[x1,x4]; mul w5,w5,w6; add x7,x2,x4,lsl #2; str w5,[x7];
\ str w5,[x7,#640]; str w5,[x7,#1280]; str w5,[x7,#1920]; add x4,x4,#1; cmp w4,w3; b.ne 2b;
\ add x1,x1,#640; add x2,x2,#2560; subs w22,w22,#1; b.ne 1b; ldr w22,[x23],#4
CODE BLT4
  28C10AE3 B84046E1 8B010281 8B020282 3200C3E6 D2800004 38646825 1B067CA5 8B040847 B90000E5
  B90280E5 B90500E5 B90780E5 91000484 6B03009F 54FFFEE1 910A0021 91280042 710006D6 54FFFE41
  B84046F6 ;
\ ( a w h c -- )
\ ldp w3,w2,[x23],#8; ldr w1,[x23],#4; add x1,x20,x1; cmp w3,#0; b.le 3f; cbz w2,3f;
\ 1: mov x4,#0; 2: strb w22,[x1,x4]; add x4,x4,#1; cmp w4,w2; b.ne 2b; add x1,x1,#640;
\ subs w3,w3,#1; b.ne 1b; 3: ldr w22,[x23],#4
CODE BOXF
  28C10AE3 B84046E1 8B010281 7100007F 5400014D 34000122 D2800004 38246836 91000484 6B02009F
  54FFFFA1 910A0021 71000463 54FFFF21 B84046F6 ;
\ ( pb -- ) copy w x h, but not one colour: from to w h that-colour ink
\ add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldp w5,w6,[x0,#16]; add x1,x20,x1;
\ add x2,x20,x2; and w5,w5,#255; 1: mov x7,#0; 2: ldrb w8,[x1,x7]; cmp w8,w5; b.eq 3f; cmp w6,#0;
\ csel w8,w8,w6,lt; strb w8,[x2,x7]; 3: add x7,x7,#1; cmp w7,w3; b.ne 2b; add x1,x1,#640;
\ add x2,x2,#640; subs w4,w4,#1; b.ne 1b; ldr w22,[x23],#4
CODE MASK
  8B160280 29400801 29411003 29421805 8B010281 8B020282 12001CA5 D2800007 38676828 6B05011F
  54000080 710000DF 1A86B108 38276848 910004E7 6B0300FF 54FFFF01 910A0021 910A0042 71000484
  54FFFE61 B84046F6 ;
DECIMAL
