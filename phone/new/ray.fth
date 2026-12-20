\ Mirror balls over a chequered floor, ray traced by 1, 2, 3 and 4 cores. It moves for some seconds,
\ coarse, then stands still and gets finer. A tap takes one more core; a tap on the bottom line, a
\ volume key or any other key leaves. A tile that is being drawn finely has a frame in the colour of
\ its core: each takes the next tile when it is done. Cores once on stay awake; without work they sleep.
HEX
NATIVE-ON
\ The fourth part of a vector is a spare number. Forth says what happens to a ray, machine code does the
\ sums. Between two words all is in memory, as a TICK may use the registers.
\ A job says first: floating point is allowed, and rounds as usual (a core starts with any FPCR)
\ mov x0,#0x300000; msr cpacr_el1,x0; isb; msr fpcr,xzr
CODE FP-ON D2A00600 D5181040 D5033FDF D51B441F ;
FP-ON
\ ( n -- float ) n/10000
\ scvtf s0,w22; mov w0,#10000; scvtf s1,w0; fdiv s0,s0,s1; fmov w22,s0
CODE TENK 1E2202C0 5284E200 1E220001 1E211800 1E260016 ;

\ --- the world: 10 bytes a line. Jobs only read it ---
: 4,       ( a b c d -- ) 4 FOR TENK HERE R@ 1- 4 * + ! NEXT 10 ALLOT ;
HERE 3F + -40 AND DP !  HERE  DECIMAL
\ 4 balls side by side, as all are tried at once: mirror, red, gold, blue
      0 -22000  19000 -26000 4,      \ x, to the right
  12500   8000  21000   5000 4,      \ y, up. The floor is at 0
      0   6000      0 -26000 4,      \ z, away from us
   8000  12500  25000  20000 4,      \ 1 / radius
 -15625  -6400  -1600  -2500 4,      \ -radius * radius
\ colours: blue, green, red, how much it mirrors
    500    400    400   8500 4,
    500    500   7000    400 4,
    800   4500   9000   2500 4,
   8000   3000    600    400 4,
   2600   2600   2700   1000 4,      \ 5 is the floor: between its two colours
   2000   2100   2200      0 4,      \ and how far they are from that
   3700  16000 -70300      0 4,      \ B0 the eye
  -4800   6000  -6400      0 4,      \ C0 where the sun is, length 1
   8000  10000  11500      0 4,      \ D0 its light
   1700   1200    900      0 4,      \ E0 light from everywhere
  -1000  -4500  -5200      0 4,      \ F0 the sky: what the zenith has more than
   8500   7000   6000      0 4,      \ 100 the horizon
HEX  CONSTANT WORLD
\ ( n a -- ) n steps of 1/128 around the y axis, for the x at a and its z: x += z/128, z -= x/128
\ with the new x. That is a circle for ever, without a sine
\ ldr w0,[x23],#4; add x1,x20,x22; ldr s0,[x1]; ldr s1,[x1,#32]; mov w2,#0x3C000000; fmov s2,w2;
\ 1: fmadd s0,s1,s2,s0; fmsub s1,s0,s2,s1; subs w0,w0,#1; b.gt 1b; str s0,[x1]; str s1,[x1,#32];
\ ldr w22,[x23],#4
CODE WHIRL
  B84046E0 8B160281 BD400020 BD402021 52A78002 1E270042 1F020020 1F028401 71000400 54FFFFAC
  BD000020 BD002021 B84046F6 ;

\ --- a ray ---
\ Each core has a room of its own: 0 where the ray starts, with the distance to what it hits; 10 its
\ direction; 20 the point hit; 30 where the sun is; 40 the normal there; 50 the colour; 60 the light
\ collected; 70 how much of what comes now counts; 80 a line of pixels; 1F0 x and 1F4 y of the tile, in
\ half pixels from the middle; 1F8 tiles done
CREATE ROOMS 840 ALLOT
: ROOM-OF  ( core -- ray ) 200 * ROOMS 3F + -40 AND + ;
\ ( dy ray world -- ) from the eye through that pixel, which is 2600 half pixels away
\ ldp w0,w2,[x23],#8; add x0,x20,x0; add x1,x20,x22; ldr d0,[x0,#0x1F0]; dup v1.2s,w2;
\ mov v1.s[0],wzr; add v0.2s,v0.2s,v1.2s; mov w3,#2600; mov v0.s[2],w3; scvtf v0.4s,v0.4s;
\ fmul v1.4s,v0.4s,v0.4s; faddp v1.4s,v1.4s,v1.4s; faddp s1,v1.2s; fsqrt s1,s1; fmov s2,#1.0;
\ fdiv s1,s2,s1; fmul v0.4s,v0.4s,v1.s[0]; ldp q2,q3,[x1,#0xB0]; stp q2,q0,[x0]; str q3,[x0,#0x30];
\ movi v4.4s,#0; fmov v5.4s,#1.0; stp q4,q5,[x0,#0x60]; ldr w22,[x23],#4
CODE AIM
  28C10AE0 8B000280 8B160281 FD40F800 0E040C41 4E041FE1 0EA18400 52814503 4E141C60 4E21D800
  6E20DC01 6E21D421 7E30D821 1E21C021 1E2E1002 1E211841 4F819000 AD458C22 AD000002 3D800C03
  4F000404 4F03F605 AD031404 B84046F6 ;
\ ( ray world -- n ) what it hits first: ball 1 to 4, 5 the floor, 0 the sky
\ With c = centre - start and b = c . direction a ball is at b - root(b*b - c*c + radius*radius). What
\ is behind us is negative, what is missed is no number: both, taken as unsigned integers, are larger
\ than any distance. So the least integer is the answer, if it is below that of 512.0
\ ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x22; ldp q6,q7,[x0]; ldp q0,q1,[x1];
\ ldr q2,[x1,#0x20]; ldr q3,[x1,#0x40]; dup v4.4s,v6.s[0]; fsub v0.4s,v0.4s,v4.4s;
\ dup v4.4s,v6.s[1]; fsub v1.4s,v1.4s,v4.4s; dup v5.4s,v6.s[2]; fsub v2.4s,v2.4s,v5.4s;
\ fmul v5.4s,v0.4s,v7.s[0]; fmla v5.4s,v1.4s,v7.s[1]; fmla v5.4s,v2.4s,v7.s[2];
\ fmla v3.4s,v0.4s,v0.4s; fmla v3.4s,v1.4s,v1.4s; fmla v3.4s,v2.4s,v2.4s; fneg v3.4s,v3.4s;
\ fmla v3.4s,v5.4s,v5.4s; fsqrt v3.4s,v3.4s; fsub v5.4s,v5.4s,v3.4s; fneg s4,s4; mov s7,v7.s[1];
\ fdiv s4,s4,s7; uminv s0,v5.4s; dup v1.4s,v0.s[0]; cmeq v1.4s,v1.4s,v5.4s; xtn v1.4h,v1.4s;
\ fmov x2,d1; clz x2,x2; mov w3,#4; sub w22,w3,w2,lsr #4; fmov w2,s0; fmov w3,s4; cmp w3,w2;
\ csel w2,w3,w2,lo; mov w4,#5; csel w22,w4,w22,lo; mov w3,#0x44000000; cmp w2,w3;
\ csel w22,w22,wzr,lo; str w2,[x0,#12]
CODE NEAREST
  B84046E0 8B000280 8B160281 AD401C06 AD400420 3DC00822 3DC01023 4E0404C4 4EA4D400 4E0C04C4
  4EA4D421 4E1404C5 4EA5D442 4F879005 4FA71025 4F871845 4E20CC03 4E21CC23 4E22CC43 6EA0F863
  4E25CCA3 6EA1F863 4EA3D4A5 1E214084 5E0C04E7 1E271884 6EB1A8A0 4E040401 6EA58C21 0E612821
  9E660022 DAC01042 52800083 4B421076 1E260002 1E260083 6B02007F 1A823062 528000A4 1A963096
  52A88003 6B03005F 1A9F32D6 B9000C02 ;
\ ( n ray world -- ) point, normal and colour. The floor's tiles fade with the distance, or they flicker
\ ldp w0,w2,[x23],#8; add x0,x20,x0; add x1,x20,x22; ldp q0,q1,[x0]; fmla v0.4s,v1.4s,v0.s[3];
\ add x3,x1,#0x40; ldr q3,[x3,x2,lsl #4]; cmp w2,#5; b.eq 5f; add x1,x1,x2,lsl #2; sub x1,x1,#4;
\ mov x4,#16; ld1 {v2.s}[0],[x1],x4; ld1 {v2.s}[1],[x1],x4; ld1 {v2.s}[2],[x1],x4; ldr s4,[x1];
\ fsub v2.4s,v0.4s,v2.4s; fmul v2.4s,v2.4s,v4.s[0]; mov v2.s[3],wzr; b 6f; 5: mov v0.s[1],wzr;
\ movi v2.4s,#0; mov w4,#0x3F800000; mov v2.s[1],w4; fcvtms v4.4s,v0.4s; mov w5,v4.s[0];
\ mov w6,v4.s[2]; eor w5,w5,w6; mov s5,v0.s[3]; mov w4,#0x43800000; fmov s6,w4; fmadd s5,s5,s5,s6;
\ fdiv s5,s6,s5; fneg s6,s5; tst w5,#1; fcsel s5,s5,s6,ne; ldr q4,[x1,#0xA0];
\ fmla v3.4s,v4.4s,v5.s[0]; 6: str q0,[x0,#0x20]; stp q2,q3,[x0,#0x40]; ldr w22,[x23],#4
CODE SURFACE
  28C10AE0 8B000280 8B160281 AD400400 4FA01820 91010023 3CE27863 7100145F 54000180 8B020821
  D1001021 D2800204 0DC48022 0DC49022 4DC48022 BD400024 4EA2D402 4F849042 4E1C1FE2 14000013
  4E0C1FE0 4F000402 52A7F004 4E0C1C82 4E21B804 0E043C85 0E143C86 4A0600A5 5E1C0405 52A87004
  1E270086 1F0518A5 1E2518C5 1E2140A6 720000BF 1E261CA5 3DC02824 4F851083 3D800800 AD020C02
  B84046F6 ;
\ ( sunny? ray world -- ) collect the light of this point and go on as a mirror does; flat rays
\ are mirrored more
\ ldp w0,w2,[x23],#8; add x0,x20,x0; add x1,x20,x22; ldr q1,[x0,#0x10]; ldp q0,q5,[x0,#0x20];
\ ldp q2,q3,[x0,#0x40]; ldp q6,q7,[x0,#0x60]; ldp q16,q17,[x1,#0xD0]; fmul v4.4s,v1.4s,v2.4s;
\ faddp v4.4s,v4.4s,v4.4s; faddp s4,v4.2s; fmul v5.4s,v5.4s,v2.4s; faddp v5.4s,v5.4s,v5.4s;
\ faddp s5,v5.2s; movi v18.4s,#0; fmaxnm s5,s5,s18; fmov s18,w2; and v5.8b,v5.8b,v18.8b;
\ fmov s18,#0.5; fmul s18,s18,v2.s[1]; fmla v17.4s,v17.4s,v18.s[0]; fmla v17.4s,v16.4s,v5.s[0];
\ fmov s18,#1.0; fadd s19,s18,s4; fmul s19,s19,s19; fmul s19,s19,s19; mov s20,v3.s[3];
\ fsub s21,s18,s20; fmadd s19,s19,s21,s20; fsub s21,s18,s19; fmul v3.4s,v3.4s,v17.4s;
\ fmul v3.4s,v3.4s,v7.4s; fmla v6.4s,v3.4s,v21.s[0]; fmul v7.4s,v7.4s,v19.s[0]; fadd s4,s4,s4;
\ fmls v1.4s,v2.4s,v4.s[0]; stp q0,q1,[x0]; stp q6,q7,[x0,#0x60]; ldr w22,[x23],#4
CODE SHADE
  28C10AE0 8B000280 8B160281 3DC00401 AD411400 AD420C02 AD431C06 AD46C430 6E22DC24 6E24D484
  7E30D884 6E22DCA5 6E25D4A5 7E30D8A5 4F000412 1E3268A5 1E270052 0E321CA5 1E2C1012 5FA29252
  4F921231 4F851211 1E2E1012 1E242A53 1E330A73 1E330A73 5E1C0474 1E343A55 1F155273 1E333A55
  6E31DC63 6E27DC63 4F951066 4F9390E7 1E242884 4F845041 AD000400 AD031C06 B84046F6 ;
\ ( ray world -- ) collect the light of the sky, with the sun, whose image on the balls is their gloss
\ ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x22; ldr q1,[x0,#0x10]; ldr q5,[x0,#0x30];
\ ldp q6,q7,[x0,#0x60]; ldr q16,[x1,#0xD0]; ldp q2,q3,[x1,#0xF0]; movi v18.4s,#0;
\ fmul v5.4s,v5.4s,v1.4s; faddp v5.4s,v5.4s,v5.4s; faddp s5,v5.2s; fmaxnm s5,s5,s18;
\ mov s4,v1.s[1]; fmaxnm s4,s4,s18; fsqrt s4,s4; fmla v3.4s,v2.4s,v4.s[0]; mov w2,#5;
\ 1: fmul s5,s5,s5; subs w2,w2,#1; b.ne 1b; fmov s4,#0.25; fmul s4,s4,s5; fmul s5,s5,s5;
\ fmul s5,s5,s5; fmul s5,s5,s5; fmul s5,s5,s5; fmov s18,#8.0; fmadd s4,s5,s18,s4;
\ fmla v3.4s,v16.4s,v4.s[0]; fmla v6.4s,v7.4s,v3.4s; str q6,[x0,#0x60]; ldr w22,[x23],#4
CODE SKY
  B84046E0 8B000280 8B160281 3DC00401 3DC00C05 AD431C06 3DC03430 AD478C22 4F000412 6E21DCA5
  6E25D4A5 7E30D8A5 1E3268A5 5E0C0424 1E326884 1E21C084 4F841043 528000A2 1E2508A5 71000442
  54FFFFC1 1E2A1004 1E250884 1E2508A5 1E2508A5 1E2508A5 1E2508A5 1E241012 1F1210A4 4F841203
  4E23CCE6 3D801806 B84046F6 ;
\ ( ray -- rgb )
\ add x0,x20,x22; ldr q0,[x0,#0x60]; fmov v1.4s,#1.0; fminnm v0.4s,v0.4s,v1.4s; fsqrt v0.4s,v0.4s;
\ movi v1.4s,#255; ucvtf v1.4s,v1.4s; fmul v0.4s,v0.4s,v1.4s; fcvtnu v0.4s,v0.4s; xtn v0.4h,v0.4s;
\ xtn v0.8b,v0.8h; fmov w22,s0; and w22,w22,#0xFFFFFF
CODE COLOUR
  8B160280 3DC01800 4F03F601 4EA1C400 6EA1F800 4F0707E1 6E21D821 6E21DC00 6E21A800 0E612800
  0E212800 1E260016 12005ED6 ;
\ The line of P and the sun at 20 is a ray as well: it is sunny if that hits nothing
: TRACE    ( ray -- rgb )
  3 FOR
    DUP WORLD NEAREST ?DUP IF
      OVER WORLD SURFACE  DUP 20 + WORLD NEAREST 0=  OVER WORLD SHADE
    ELSE DUP WORLD SKY  R> DROP COLOUR EXIT THEN
  NEXT DUP WORLD SKY COLOUR ;

\ --- tiles of 78 x 78 pixels, 10 by 8 ---
VARIABLE GRAIN                       \ a ray for so many pixels, squared: 8 4 2 1
VARIABLE HELPERS                     \ cores with a higher number have a rest
VARIABLE NEXT-TILE
VARIABLE WISH                        \ 1 a tap: one more core; more: leave
CREATE TINTS FFFF00 , FF2828 , 28FF28 , 3C8CFF ,       \ red green blue, for core 0 1 2 3
\ ( rgb a n -- ) n pixels
\ ldp w1,w0,[x23],#8; add x1,x20,x1; lsr w2,w0,#16; 1: strh w0,[x1],#2; strb w2,[x1],#1;
\ subs w22,w22,#1; b.ne 1b; ldr w22,[x23],#4
CODE DOTS 28C102E1 8B010281 53107C02 78002420 38001422 710006D6 54FFFFA1 B84046F6 ;
\ ( from to bytes -- ) ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; 1: ldr x2,[x0],#8;
\ str x2,[x1],#8; subs w22,w22,#8; b.hi 1b; ldr w22,[x23],#4
CODE PUT-LINE 28C102E1 8B000280 8B010281 F8408402 F8008422 710022D6 54FFFFA8 B84046F6 ;
: STRIPE   ( ray -- ) \ a line of the panel, which is a column for us, from below
  78 GRAIN @ / FOR
    R@ 2* 1- GRAIN @ *  OVER WORLD AIM  DUP TRACE
    OVER 80 + R@ 1- GRAIN @ 3 * * +  GRAIN @ DOTS
  NEXT DROP ;
: CORNER   ( ray tile -- to ) \ the first is at the top left; to: on the panel
  70 XOR 10 U/MOD  ROT >R
  DUP 0F0 * 488 - R@ 1F4 + !  OVER 0F0 * 780 - GRAIN @ + R> 1F0 + !
  168 * 168 +  SWAP 78 * STRIDE @ * +  FB @ + ;
: OUTLINE  ( rgb to -- )
  2DUP 78 DOTS  78 FOR 2DUP 2 DOTS  2DUP 162 + 2 DOTS  STRIDE @ + NEXT  STRIDE @ - 78 DOTS ;
: TILE     ( ray to -- )
  78 GRAIN @ / FOR
    OVER STRIPE
    GRAIN @ FOR 2DUP SWAP 80 + SWAP 168 PUT-LINE  STRIDE @ + NEXT
    OVER 1F0 + GRAIN @ 2* SWAP +!
  NEXT 2DROP ;
: LISTEN   ( -- ) \ a wish ends the picture. Only core 0 may do this
  BUTTONS @ 6 AND IF 2 ELSE
    INKEY DUP 0BB = TAP-CELL @ 730 < AND IF DROP 1 ELSE DUP IF 2 OR THEN THEN THEN
  ?DUP IF WISH !  80 NEXT-TILE ! THEN ;
: TILES    ( core -- )
  DUP HELPERS @ > IF DROP EXIT THEN  FP-ON
  BEGIN NEXT-TILE CLAIM DUP 80 < WHILE
    OVER ROOM-OF >R  1 R@ 1F8 + +!  R@ SWAP CORNER     ( core to )
    GRAIN @ 3 < IF OVER 4 * TINTS + @ OVER OUTLINE THEN
    R> SWAP TILE
    DUP 0= IF LISTEN  GRAIN @ 3 < IF SENDING? 0= IF SEND THEN THEN THEN
  REPEAT 2DROP ;

\ --- pictures and times ---
CREATE TIMES 10 ALLOT                \ ticks for a moving picture, with 1 2 3 4 cores
VARIABLE WHOLE                       \ for the finest one
VARIABLE MOVED                       \ when the balls did
CREATE TINT-NAMES 0E C, 0C C, 0A C, 9 C,  \ 0C, as a program may have a word C
: DRAWN    ( -- ) BEGIN SENDING? WHILE REPEAT ;
: SHOW-IT  ( -- ) \ with the text, which FRAME draws only if nobody is BUSY and some time after the last
  DRAWN  TICKS HZ - SENT !  0 BUSY ! FRAME 1 BUSY !  DRAWN SEND ;
: PICTURE  ( grain -- ticks )
  GRAIN !  0 NEXT-TILE !  4 FOR 0 R@ 1- ROOM-OF 1F8 + ! NEXT
  DRAWN  TICKS ['] TILES EVERYWHERE  TICKS SWAP -  SHOW-IT ;
: .MS      ( ticks -- ) 0A * HZ 3E8 / U/MOD NIP 0A U/MOD 0 U.R ." ." 0 U.R ."  ms " ;
: .TIMES   ( -- )
  4 FOR R@ 1-                        ( helpers )
    DUP 14 * 17 AT  TINT-NAMES OVER + C@ ATTR !
    DUP 4 * TIMES + @ ?DUP IF
      OVER 1+ 0 U.R ." : " DUP .MS  TIMES @ 64 * SWAP U/MOD NIP
      64 U/MOD 0 U.R ." ." 0A U/MOD 0 U.R 0 U.R ." x "
    THEN 0 18 AT DUP 3 * POS +!  DUP ROOM-OF 1F8 + @ 3 U.R DROP
  NEXT 7 ATTR !  0C 18 AT
  ."  tiles  " WHOLE @ ?DUP IF ." fine: " .MS ELSE 12 SPACES THEN
  2A 18 AT ." Tap: one more core. Tap here: leave" ;
: MOVE-ON  ( -- ) \ as far as the time that went by, but no jumps
  TICKS MOVED @ - HZ 40 / U/MOD NIP
  DUP 10 > IF DROP 10 TICKS ELSE DUP HZ 40 / * MOVED @ + THEN MOVED !
  ?DUP IF DUP 2* WORLD 8 + WHIRL  WORLD 0C + WHIRL THEN ;
: MOVING   ( -- ) \ 10 times half a second, each with its mean time
  TICKS MOVED !  0A FOR
    0 0 BEGIN MOVE-ON 4 PICTURE  WISH @ IF DROP 2DROP R> DROP EXIT THEN
      + SWAP 1+ SWAP  DUP HZ 2 / > UNTIL               ( pictures ticks )
    SWAP / HELPERS @ 4 * TIMES + !  .TIMES
  NEXT ;
: STANDING ( -- )
  4 FOR 1 R@ 1- LSHIFT PICTURE WISH @ IF DROP R> DROP EXIT THEN WHOLE ! NEXT
  .TIMES SHOW-IT
  TICKS BEGIN LISTEN  DUP TICKS SWAP - HZ 3 * U< 0= WISH @ OR UNTIL DROP ;
: ONE-MORE ( -- ) \ 1 to 3, the small ones; after the last, or if it does not start, one alone
  HELPERS @ 1+ DUP 4 < IF DUP CORE-ON AND ELSE DROP 0 THEN HELPERS !  0 WHOLE ! ;
: RAYS     ( -- )
  0 HELPERS !  0 WHOLE !  TIMES 10 ERASE  FP-ON
  BEGIN
    0 WISH !  MOVING  WISH @ 0= IF STANDING THEN
    WISH @ 1 = IF ONE-MORE THEN
  WISH @ 1 > UNTIL ;
: RAY-DEMO ( -- )
  0 ECHO !  0 TALKING !  7D0 EDGE !  DECIMAL  PAGE .TIMES 64 MS FRAME  1 BUSY !
  ['] RAYS CATCH  0 BUSY !  7D0 EDGE !  7 ATTR !  PAGE ALL-CHANGED  THROW ;
NATIVE-OFF
RAY-DEMO
