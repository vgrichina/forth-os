\ race.fth: a Mandelbrot set by one core, then by all that are up, with the times.
\     1 CORE-ON .  2 CORE-ON .  3 CORE-ON .  RACE
\ On the phone it is drawn on the panel, 540 x 960 points of 2 x 2 pixels; else in memory.
HEX
\ ( cx cy n -- left ) z = zz + c until |z| > 2 or n times; numbers have 28 binary places
\ ldp w1,w0,[x23],#8; sxtw x0,w0; sxtw x1,w1; mov x3,#0; mov x4,#0; 1: mul x5,x3,x3;
\ mul x6,x4,x4; add x7,x5,x6; lsr x7,x7,#58; cbnz x7,2f; mul x4,x3,x4; asr x4,x4,#27;
\ add x4,x4,x1; sub x5,x5,x6; asr x5,x5,#28; add x3,x5,x0; subs w22,w22,#1; b.ne 1b; 2:
CODE ITERATE 28C102E1 93407C00 93407C21 D2800003 D2800004 9B037C65 9B047C86 8B0600A7 D37AFCE7 B5000127 9B047C64 935BFC84 8B010084 CB0600A5 935CFCA5 8B0000A3 710006D6 54FFFE81 ;
VARIABLE PICTURE                      \ address of the picture
VARIABLE LINE-BYTES
VARIABLE NEXT-LINE
VARIABLE LINES-DONE
CCCCD CONSTANT POINT-STEP            \ 3 wide
: RGB!     ( rgb a -- ) 2DUP C!  SWAP 8 RSHIFT SWAP 1+ 2DUP C!  SWAP 8 RSHIFT SWAP 1+ C! ;
: HUE    ( left -- rgb ) ?DUP IF FF AND DUP 3 * FF AND 8 LSHIFT OVER 7 * FF AND OR SWAP B * FF AND 10 LSHIFT OR ELSE 0 THEN ;
: DOT   ( line i -- line ) \ one point
  1- >R  DUP POINT-STEP * 23333333 -  R@ 10E - POINT-STEP *  100 ITERATE HUE
  OVER LINE-BYTES @ * 2* PICTURE @ + R> 6 * + 2DUP RGB! 2DUP 3 + RGB!
  LINE-BYTES @ + 2DUP RGB! 3 + RGB! ;
: DRAW-LINES ( core -- ) DROP
  BEGIN NEXT-LINE CLAIM DUP 3C0 < WHILE
    21C FOR R@ DOT NEXT DROP  LINES-DONE CLAIM DROP
  REPEAT DROP ;
: TIMED-MS ( xt -- ms ) TICKS >R EXECUTE TICKS R> - HZ 3E8 / U/MOD NIP ;
: BY-ONE   0 NEXT-LINE ! 0 LINES-DONE !  0 DRAW-LINES ;
: BY-ALL   0 NEXT-LINE ! 0 LINES-DONE !  ['] DRAW-LINES EVERYWHERE ;
: SUM-OF   ( -- n ) 0 PICTURE @ LINE-BYTES @ 780 * 4 / FOR DUP @ ROT DUP 5 LSHIFT + + SWAP 4 + NEXT DROP ;
: RACE     DECIMAL ['] BY-ONE TIMED-MS . ." ms alone, " ['] BY-ALL TIMED-MS . ." ms with " #UP . ." more" CR HEX ;
