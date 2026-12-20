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

\ The vector registers are allowed on each core by itself
\ mov x0,#0x300000; msr cpacr_el1,x0; isb
CODE V-ON D2A00600 D5181040 D5033FDF ;
: QUICK-PAINT ( -- ) V-ON  ['] FILL-FAST 'FILL !  ['] BLEND-FAST 'BLEND ! ;
QUICK-PAINT
