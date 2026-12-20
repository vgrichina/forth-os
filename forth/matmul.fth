\ matmul.fth: int8 matrix times many vectors, for neural networks, on 1 to 4 Cortex-A53.
\     w rows cols to PACK-WEIGHTS          weights as the kernel eats them, WEIGHTS-SIZE bytes
\     x stride steps cols to PACK-STEPS    the same for the vectors ("steps" of time), STEPS-SIZE bytes
\     s steps w out stride MULTIPLY        all cores: 32 bit sums, out + stride * step has those of one step
\ Before it: cores.fth. Weights and steps are -127 to 127. out gets steps and rows rounded up to a multiple
\ of 4. To pack is cheap for the steps; weights are packed once, or lie packed in a file.
\
\ Packed: always 4 rows (or steps) together, 16 columns of the first, of the second, third, fourth, then
\ the next 16 columns. Columns are filled up with 0 to a multiple of 32, rows to one of 4. Weights have a
\ head: 0 rows, 4 columns (filled up), 8 how far from here the numbers are (a multiple of 64), C bits of each, 8 or
\ 4, then from 10 on a byte for each 4 rows: their period. With 4 bits, -8 to 7, a byte has a column in its
\ lower half and the one 16 further in the upper, as in GGUF's Q4_0, but with a sign; a core unpacks its chunk.
\
\ The kernel does 4 rows x 4 steps. It adds products in 16 bits, as multiplying and adding is one instruction,
\ SMLAL, and widens the sums now and then, which costs as much as 256 multiplications. How seldom depends on the
\ weights alone: those that meet in a lane may be 258 together, without signs, as 258 * 127 < 32768. Each turn
\ of 16 columns brings 2 for each lane. PERIOD finds, when they are packed, after how many turns, 1, 2, 4, 8 or
\ 16, the sums of these 4 rows must be widened. So the results are exact, and small weights are fast: with 4 bits
\ always 16, with 5, 6, 7 at least 8, 4, 2. Clocks for 16 multiplications, expected: 4.5, 3.5, 3, 2.8, 2.6.
\ What an A53 does at once (measured): a multiplication and LDR X, or LDR D and INS, but no multiplication
\ and LDR D. So the upper halves ride to general registers beside the multiplications: an idea of
\ XNNPACK's qs8-gemm 2x8c8-aarch64-neon-mlal-cortex-a53 and ruy's Kernel8bitNeonA55ish (BSD, Apache 2.0).
\ Long 16 bit sums for small weights: also in llama.cpp, ggml-cpu/arch/arm/repack.cpp at 80d05b1e (MIT).
HEX
NATIVE-ON
\ mov x0,#0x300000; msr cpacr_el1,x0; isb: a job may use the vector registers, see ray.fth
CODE NEON-ON D2A00600 D5181040 D5033FDF ;
\ ( steps w out stride period periods groups next -- ) 4 rows by "groups" times 4 steps, each "periods" times
\ "period" turns of 16 columns. While the first two groups are done the next 4 rows are fetched from RAM, at next.
\ v0-15: 16 bit sums, 4 rows of each step. v16-19: the 32 bit sums of a step. v20-23: 16 columns of the 4 rows,
\ v24-27: of the 4 steps. x6-x13: upper halves. At 1 a period's first turn, at 2 the others, at 3 widening
\ ldp w14,w15,[x23]; ldp w17,w3,[x23,#8]; ldp w2,w1,[x23,#16]; ldr w0,[x23,#24]; add x5,x20,x22; add x0,x20,x0;
\ add x22,x20,x1; add x2,x20,x2; str w14,[x23,#24]; mov w14,#2; 4: mov x1,x22; mov w4,w15; movi v16-19.4s,#0;
\ ldp q20,q21,[x1]; ldp q22,q23,[x1,#32]; ldr x13,[x1,#56]; ldp q24,q25,[x0]; ldr q26,[x0,#32]; 1:
\ smull v0.8h,v20.8b,v24.8b; ldr x6,[x0,#56]; smull v1-3.8h,v21-23.8b,v24.8b; ldr d27,[x0,#48];
\ ins v23.d[1],x13; smlal2 v0.8h,v20.16b,v24.16b; add x0,x0,#64; smlal2 v1.8h,v21.16b,v24.16b; ldr x7,[x0,#8];
\ smlal2 v2-3.8h,v22-23.16b,v24.16b; smull v4-5.8h,v20-21.8b,v25.8b; prfm pldl1keep,[x5];
\ smull v6.8h,v22.8b,v25.8b; add x5,x5,#32; smull v7.8h,v23.8b,v25.8b; ldr d24,[x0,#0]; ins v27.d[1],x6;
\ smlal2 v4-5.8h,v20-21.16b,v25.16b; ldr x8,[x0,#24]; smlal2 v6-7.8h,v22-23.16b,v25.16b;
\ smull v8-9.8h,v20-21.8b,v26.8b; ldr x9,[x0,#40]; smull v10-11.8h,v22-23.8b,v26.8b; add x1,x1,#64;
\ ldr d25,[x0,#16]; ins v24.d[1],x7; smlal2 v8-9.8h,v20-21.16b,v26.16b; ldr x10,[x1,#8];
\ smlal2 v10-11.8h,v22-23.16b,v26.16b; ldr x11,[x1,#24]; smull v12-13.8h,v20-21.8b,v27.8b; ldr x12,[x1,#40];
\ smull v14-15.8h,v22-23.8b,v27.8b; ldr x13,[x1,#56]; ldr d26,[x0,#32]; ins v25.d[1],x8;
\ smlal2 v12-13.8h,v20-21.16b,v27.16b; subs w16,w17,#1; smlal2 v14-15.8h,v22-23.16b,v27.16b; ldr d20,[x1,#0];
\ ins v26.d[1],x9; ldr d21,[x1,#16]; ins v20.d[1],x10; ldr d22,[x1,#32]; ins v21.d[1],x11; ldr d23,[x1,#48];
\ ins v22.d[1],x12; b.eq 3f; 2: smlal v0.8h,v20.8b,v24.8b; ldr x6,[x0,#56]; smlal v1-3.8h,v21-23.8b,v24.8b;
\ ldr d27,[x0,#48]; ins v23.d[1],x13; smlal2 v0.8h,v20.16b,v24.16b; add x0,x0,#64; smlal2 v1.8h,v21.16b,v24.16b;
\ ldr x7,[x0,#8]; smlal2 v2-3.8h,v22-23.16b,v24.16b; smlal v4-5.8h,v20-21.8b,v25.8b; prfm pldl1keep,[x5];
\ smlal v6.8h,v22.8b,v25.8b; add x5,x5,#32; smlal v7.8h,v23.8b,v25.8b; ldr d24,[x0,#0]; ins v27.d[1],x6;
\ smlal2 v4-5.8h,v20-21.16b,v25.16b; ldr x8,[x0,#24]; smlal2 v6-7.8h,v22-23.16b,v25.16b;
\ smlal v8-9.8h,v20-21.8b,v26.8b; ldr x9,[x0,#40]; smlal v10-11.8h,v22-23.8b,v26.8b; add x1,x1,#64;
\ ldr d25,[x0,#16]; ins v24.d[1],x7; smlal2 v8-9.8h,v20-21.16b,v26.16b; ldr x10,[x1,#8];
\ smlal2 v10-11.8h,v22-23.16b,v26.16b; ldr x11,[x1,#24]; smlal v12-13.8h,v20-21.8b,v27.8b; ldr x12,[x1,#40];
\ smlal v14-15.8h,v22-23.8b,v27.8b; ldr x13,[x1,#56]; ldr d26,[x0,#32]; ins v25.d[1],x8;
\ smlal2 v12-13.8h,v20-21.16b,v27.16b; subs w16,w16,#1; smlal2 v14-15.8h,v22-23.16b,v27.16b; ldr d20,[x1,#0];
\ ins v26.d[1],x9; ldr d21,[x1,#16]; ins v20.d[1],x10; ldr d22,[x1,#32]; ins v21.d[1],x11; ldr d23,[x1,#48];
\ ins v22.d[1],x12; b.ne 2b; 3: saddlp v0-15.4s,v0-15.8h; addp v0-14.4s,v0-14.4s,v1-15.4s; subs w4,w4,#1;
\ addp v0-12.4s,v0-12.4s,v2-14.4s; add v16-19.4s,v16-19.4s,v0-12.4s; b.ne 1b; str q16,[x2]; add x2,x2,x3;
\ str q17,[x2]; add x2,x2,x3; str q18,[x2]; add x2,x2,x3; str q19,[x2]; add x2,x2,x3; subs w14,w14,#1;
\ csel x5,x5,x0,gt; ldr w6,[x23,#24]; subs w6,w6,#1; str w6,[x23,#24]; b.ne 4b; ldr w22,[x23,#28];
\ add x23,x23,#32
CODE 4X4
 29403EEE 29410EF1 294206E2 B9401AE0 8B160285 8B000280 8B010296 8B020282 B9001AEE 5280004E AA1603E1 2A0F03E4
  4F000410 4F000411 4F000412 4F000413 AD405434 AD415C36 F9401C2D AD406418 3DC0081A 0E38C280 F9401C06 0E38C2A1
  0E38C2C2 0E38C2E3 FD40181B 4E181DB7 4E388280 91010000 4E3882A1 F9400407 4E3882C2 4E3882E3 0E39C284 0E39C2A5
  F98000A0 0E39C2C6 910080A5 0E39C2E7 FD400018 4E181CDB 4E398284 4E3982A5 F9400C08 4E3982C6 4E3982E7 0E3AC288
  0E3AC2A9 F9401409 0E3AC2CA 0E3AC2EB 91010021 FD400819 4E181CF8 4E3A8288 4E3A82A9 F940042A 4E3A82CA 4E3A82EB
  F9400C2B 0E3BC28C 0E3BC2AD F940142C 0E3BC2CE 0E3BC2EF F9401C2D FD40101A 4E181D19 4E3B828C 4E3B82AD 71000630
  4E3B82CE 4E3B82EF FD400034 4E181D3A FD400835 4E181D54 FD401036 4E181D75 FD401837 4E181D96 540007E0 0E388280
  F9401C06 0E3882A1 0E3882C2 0E3882E3 FD40181B 4E181DB7 4E388280 91010000 4E3882A1 F9400407 4E3882C2 4E3882E3
  0E398284 0E3982A5 F98000A0 0E3982C6 910080A5 0E3982E7 FD400018 4E181CDB 4E398284 4E3982A5 F9400C08 4E3982C6
  4E3982E7 0E3A8288 0E3A82A9 F9401409 0E3A82CA 0E3A82EB 91010021 FD400819 4E181CF8 4E3A8288 4E3A82A9 F940042A
  4E3A82CA 4E3A82EB F9400C2B 0E3B828C 0E3B82AD F940142C 0E3B82CE 0E3B82EF F9401C2D FD40101A 4E181D19 4E3B828C
  4E3B82AD 71000610 4E3B82CE 4E3B82EF FD400034 4E181D3A FD400835 4E181D54 FD401036 4E181D75 FD401837 4E181D96
  54FFF861 4E602800 4E602821 4E602842 4E602863 4E602884 4E6028A5 4E6028C6 4E6028E7 4E602908 4E602929 4E60294A
  4E60296B 4E60298C 4E6029AD 4E6029CE 4E6029EF 4EA1BC00 4EA3BC42 4EA5BC84 4EA7BCC6 4EA9BD08 4EABBD4A 4EADBD8C
  4EAFBDCE 71000484 4EA2BC00 4EA6BC84 4EAABD08 4EAEBD8C 4EA08610 4EA48631 4EA88652 4EAC8673 54FFEC61 3D800050
  8B030042 3D800051 8B030042 3D800052 8B030042 3D800053 8B030042 710005CE 9A80C0A5 B9401AE6 710004C6 B9001AE6
  54FFE941 B9401EF6 910082F7 ;
\ ( a periods period -- n ) the most that meets in a lane, of 4 rows
\ ldp w2,w0,[x23]; add x0,x20,x0; movi v7.8h,#0; movi v6.16b,#0; 1: mov w1,w22; movi v0-3.8h,#0; 2:
\ ldp q16,q17,[x0],#32; ldp q18,q19,[x0],#32; sabal v0-3.8h,v16-19.8b,v6.8b; sabal2 v0-3.8h,v16-19.16b,v6.16b;
\ subs w1,w1,#1; b.ne 2b; umax v0-2.8h,v0-2.8h,v1-3.8h; umax v7.8h,v7.8h,v0-2.8h; subs w2,w2,#1; b.ne 1b;
\ umaxv h7,v7.8h; fmov w22,s7; add x23,x23,#8
CODE LANES
 294002E2 8B000280 4F008407 4F00E406 2A1603E1 4F008400 4F008401 4F008402 4F008403 ACC14410 ACC14C12 0E265200
  0E265221 0E265242 0E265263 4E265200 4E265221 4E265242 4E265263 71000421 54FFFEA1 6E616400 6E636442 6E6064E7
  6E6264E7 71000442 54FFFD41 6E70A8E7 1E2600F6 910022F7 ;
\ ( from stride n to -- ) 4 rows, n * 16 columns of each
\ ldp w4,w1,[x23]; ldr w0,[x23,#8]; add x5,x20,x22; add x0,x20,x0; add x1,x0,w1,sxtw; sub x2,x1,x0;
\ add x3,x1,x2; add x2,x3,x2; 1: ldr q0,[x0],#16; ldr q1,[x1],#16; ldr q2,[x3],#16; ldr q3,[x2],#16;
\ stp q0,q1,[x5],#32; stp q2,q3,[x5],#32; subs w4,w4,#1; b.ne 1b; ldr w22,[x23,#12]; add x23,x23,#16
CODE PACK16
 294006E4 B9400AE0 8B160285 8B000280 8B21C001 CB000022 8B020023 8B020062 3CC10400 3CC10421 3CC10462 3CC10443
  AC8104A0 AC810CA2 71000484 54FFFF21 B9400EF6 910042F7 ;
\ ( from n to -- ) n times 64 bytes of 4 bits to 128 of 8, and back
\ ldp w1,w0,[x23]; add x0,x20,x0; add x2,x20,x22; 1: ldp q0,q1,[x0],#32; ldp q2,q3,[x0],#32;
\ shl v4.16b,v0.16b,#4; shl v5.16b,v1.16b,#4; shl v6.16b,v2.16b,#4; shl v7.16b,v3.16b,#4; sshr v0.16b,v0.16b,#4;
\ sshr v1.16b,v1.16b,#4; sshr v2.16b,v2.16b,#4; sshr v3.16b,v3.16b,#4; sshr v4.16b,v4.16b,#4;
\ sshr v5.16b,v5.16b,#4; sshr v6.16b,v6.16b,#4; sshr v7.16b,v7.16b,#4; stp q4,q5,[x2],#32; stp q6,q7,[x2],#32;
\ stp q0,q1,[x2],#32; stp q2,q3,[x2],#32; subs w1,w1,#1; b.ne 1b; ldr w22,[x23,#8]; add x23,x23,#12
CODE UNPACK4
 294002E1 8B000280 8B160282 ACC10400 ACC10C02 4F0C5404 4F0C5425 4F0C5446 4F0C5467 4F0C0400 4F0C0421 4F0C0442
  4F0C0463 4F0C0484 4F0C04A5 4F0C04C6 4F0C04E7 AC811444 AC811C46 AC810440 AC810C42 71000421 54FFFDA1 B9400AF6
  910032F7 ;
\ ldp w1,w0,[x23]; add x0,x20,x0; add x2,x20,x22; 1: ldp q0,q1,[x0],#32; ldp q2,q3,[x0],#32; ldp q4,q5,[x0],#32;
\ ldp q6,q7,[x0],#32; sli v0.16b,v4.16b,#4; sli v1.16b,v5.16b,#4; sli v2.16b,v6.16b,#4; sli v3.16b,v7.16b,#4;
\ stp q0,q1,[x2],#32; stp q2,q3,[x2],#32; subs w1,w1,#1; b.ne 1b; ldr w22,[x23,#8]; add x23,x23,#12
CODE PACK8>4
 294002E1 8B000280 8B160282 ACC10400 ACC10C02 ACC11404 ACC11C06 6F0C5480 6F0C54A1 6F0C54C2 6F0C54E3 AC810440
  AC810C42 71000421 54FFFEA1 B9400AF6 910032F7 ;

\ --- packing ---
: UP4      ( n -- n ) 3 + -4 AND ;
: UP32     ( n -- n ) 1F + -20 AND ;
: STEPS-SIZE ( rows cols -- bytes ) UP32 SWAP UP4 * ;
: HEAD-SIZE  ( rows -- bytes ) UP4 2 RSHIFT 10 + 3F + -40 AND ;
: WEIGHTS-SIZE ( rows cols -- bytes ) OVER HEAD-SIZE >R STEPS-SIZE R> + ;
VARIABLE PK-FROM  VARIABLE PK-STRIDE  VARIABLE PK-ROWS  VARIABLE PK-COLS  VARIABLE PK-TO
: PACK-ROW ( row -- )                \ also if it is short: 16 bytes at a time, the rest is 0
  DUP PK-STRIDE @ * PK-FROM @ +  SWAP DUP 3 AND 10 * SWAP 2 RSHIFT PK-COLS @ UP32 4 * * + PK-TO @ +
  PK-COLS @ BEGIN DUP 0 > WHILE
    >R 2DUP R@ 10 MIN MOVE  40 + SWAP 10 + SWAP  R> 10 -
  REPEAT DROP 2DROP ;
: PACK-4   ( group -- )
  DUP 4 * 4 + PK-ROWS @ >  PK-COLS @ 1F AND OR IF
    PK-COLS @ UP32 4 * 2DUP * PK-TO @ + SWAP ERASE
    4 * PK-ROWS @ OVER - 4 MIN FOR DUP R@ 1- + PACK-ROW NEXT DROP
  ELSE
    DUP 4 * PK-STRIDE @ * PK-FROM @ + SWAP  PK-COLS @ 4 * * PK-TO @ +
    PK-STRIDE @ SWAP PK-COLS @ 4 RSHIFT SWAP PACK16 THEN ;
: PACK-STEPS ( x stride steps cols to -- )
  PK-TO ! PK-COLS ! PK-ROWS ! PK-STRIDE ! PK-FROM !  NEON-ON
  PK-ROWS @ UP4 2 RSHIFT FOR R@ 1- PACK-4 NEXT ;
: NUMBERS  ( w -- a ) DUP 8 + @ + ;
VARIABLE PK-W
: MAY-WAIT? ( a period -- f )     \ may 4 rows have it?
  PK-COLS @ UP32 4 RSHIFT SWAP 2DUP 1- AND IF 2DROP DROP 0 ELSE SWAP OVER U/MOD NIP SWAP LANES 103 < THEN ;
: PERIOD   ( a -- n ) 1 BEGIN 2DUP 2* MAY-WAIT? OVER 10 < AND WHILE 2* REPEAT NIP ;
: NOTE-PERIOD ( group -- ) DUP PK-COLS @ UP32 4 * * PK-TO @ + PERIOD  SWAP PK-W @ 10 + + C! ;
: PACK-WEIGHTS ( x rows cols to -- )
  PK-W !  DUP UP32 PK-W @ 4 + !  OVER PK-W @ !  OVER HEAD-SIZE PK-W @ 8 + !  8 PK-W @ C + !
  SWAP OVER PK-W @ NUMBERS PACK-STEPS  PK-ROWS @ UP4 2 RSHIFT FOR R@ 1- NOTE-PERIOD NEXT ;
: >4BITS   ( w to -- )               \ packed weights of -8 to 7 take half the room
  OVER DUP NUMBERS SWAP - 3 + 2 RSHIFT FOR OVER R@ 1- 4 * + @ OVER R@ 1- 4 * + ! NEXT  4 OVER C + !
  SWAP DUP @ UP4 OVER 4 + @ * 7 RSHIFT  SWAP NUMBERS SWAP ROT NUMBERS PACK8>4 ;

\ --- sharing the work ---
\ RAM is slow, so 4 rows stay in the first cache of a core for a block of steps, and a core claims a
\ chunk of rows, which stays in the second cache until all steps are done, then the next chunk.
VARIABLE M-IN  VARIABLE M-OUT  VARIABLE M-STRIDE  VARIABLE M-W   \ what MULTIPLY got
VARIABLE GROUP-SIZE                  \ bytes of 4 rows, and of 4 steps
VARIABLE #GROUPS                     \ of 4 steps
VARIABLE AT-ONCE                     \ groups of 4 steps in a block
VARIABLE ROWS-EACH                   \ groups of 4 rows
VARIABLE CLAIMED                     \ chunks
VARIABLE L1-BYTES 5000 L1-BYTES !    \ for a block of steps, beside two groups of rows
VARIABLE ROOM4                       \ L2-BYTES for each core to unpack to, only for weights of 4 bits
VARIABLE L2-BYTES 10000 L2-BYTES !   \ for a chunk
: STEPS-OF ( block:rows -- block ) 10 RSHIFT ;
: ROWS-OF  ( block:rows -- rows ) FFFF AND ;   \ counted in groups of 4
: 4ROWS    ( w block:rows -- )       \ by a block of steps; w is where the weights would begin
  >R  R@ ROWS-OF GROUP-SIZE @ * +  R> OVER GROUP-SIZE @ + >R >R        ( these 4 rows; the next are at >R )
  R@ STEPS-OF AT-ONCE @ * GROUP-SIZE @ * M-IN @ +  SWAP
  R@ STEPS-OF AT-ONCE @ * 4 * M-STRIDE @ *  R@ ROWS-OF 10 * +  M-OUT @ +  M-STRIDE @
  M-W @ 10 + R@ ROWS-OF + C@  GROUP-SIZE @ 6 RSHIFT OVER U/MOD NIP
  #GROUPS @ R> STEPS-OF AT-ONCE @ * - AT-ONCE @ MIN  R> 4X4 ;
: UP/      ( n d -- n ) SWAP OVER + 1- SWAP U/MOD NIP ;
: #BLOCKS  ( -- n ) #GROUPS @ AT-ONCE @ UP/ ;
: ROWS4    ( -- n ) M-W @ @ UP4 2 RSHIFT ;
: #ROWS    ( first -- n ) ROWS4 SWAP - ROWS-EACH @ MIN ;
: CHUNK-W  ( core first -- w )       \ as 4ROWS wants them, unpacked if need be
  M-W @ C + @ 8 = IF 2DROP M-W @ NUMBERS EXIT THEN
  SWAP ROWS-EACH @ GROUP-SIZE @ * * ROOM4 @ +  SWAP 2DUP GROUP-SIZE @ * - >R
  DUP GROUP-SIZE @ 1 RSHIFT * M-W @ NUMBERS +  SWAP #ROWS GROUP-SIZE @ * 7 RSHIFT  ROT UNPACK4 R> ;
: CHUNK-JOB ( core chunk -- )        \ all steps by its rows
  ROWS-EACH @ *  SWAP OVER CHUNK-W SWAP  #BLOCKS FOR
    2DUP DUP #ROWS FOR 2DUP R> R@ SWAP >R 1- 10 LSHIFT OR 4ROWS 1+ NEXT 2DROP
  NEXT 2DROP ;
: MULTIPLY-JOB ( core -- )
  NEON-ON  BEGIN CLAIMED CLAIM DUP ROWS-EACH @ * ROWS4 < WHILE OVER SWAP CHUNK-JOB REPEAT 2DROP ;
: SET-UP   ( s steps w out stride -- )
  M-STRIDE ! M-OUT ! M-W !  UP4 2 RSHIFT #GROUPS ! M-IN !  M-W @ 4 + @ 4 * GROUP-SIZE !
  L1-BYTES @ GROUP-SIZE @ U/MOD NIP 1 MAX AT-ONCE !
  L2-BYTES @ GROUP-SIZE @ U/MOD NIP 1 MAX ROWS-EACH !  0 CLAIMED ! ;
: MULTIPLY ( s steps w out stride -- ) SET-UP  ['] MULTIPLY-JOB EVERYWHERE ;
NATIVE-OFF
