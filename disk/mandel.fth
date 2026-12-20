\ mandel.fth: Mandelbrot set, in 640x480 and 256 colours or in text mode.
\ Tab switches between the two. Arrows move, + and - zoom, 0 starts again,
\ C turns the colours (graphics only), Esc quits. Graphics mode needs QEMU's
\ standard VGA; without it there is only text. Numbers have 28 binary places.
INCLUDE /sys/vga.fth
INCLUDE /sys/mancode.fth
HEX
C00000 CONSTANT PB               \ arguments for DOTS
C01000 CONSTANT ROW              \ one row of colours
DECIMAL

\ --- the view ---
VARIABLE MIDX VARIABLE MIDY VARIABLE STEP1  \ middle, and size of a pixel
VARIABLE DEPTH VARIABLE KEYED VARIABLE GFX VARIABLE TURNS VARIABLE TURNING
1468006 CONSTANT WIDEST
: HOME1   -157286400 MIDX ! 0 MIDY ! WIDEST STEP1 ! 0 DEPTH ! ;
: TRACE   ( dy across count -- ) \ one row: pixels below the middle, step
  PB 12 + !  STEP1 @ * PB 8 + !
  STEP1 @ * MIDY @ + PB 4 + !
  MIDX @ STEP1 @ 320 * - PB !
  DEPTH @ 48 * 256 + PB 16 + !  ROW PB 20 + !  PB DOTS ;
: STOP?   ( -- f ) KEYED @ 0= IF INKEY KEYED ! THEN KEYED @ ;

\ --- graphics ---
VARIABLE PORT   VARIABLE KEPT
: WAVE    ( n -- 0..63 ) \ up and down again in 240
  240 MOD DUP 120 > IF 240 SWAP - THEN DUP * 63 * 14400 / ;
: COLOURS
  0 DAC 48 FOR 0 DAC, NEXT
  240 FOR 240 R@ - TURNS @ +
    DUP 3 * WAVE DAC,  DUP 3 * 40 + WAVE DAC,  3 * 100 + WAVE DAC, NEXT ;
: ROWS    ( first step height -- ) \ later passes fill in between
  KEPT ! PORT !
  BEGIN DUP 480 < STOP? 0= AND WHILE
    DUP 240 - 1 640 TRACE
    KEPT @ FOR ROW OVER R@ 1- + 640 * LFB @ + 160 CPY NEXT
    PORT @ +
  REPEAT DROP ;
: DRAW-GFX 0 8 8 ROWS  4 8 4 ROWS  2 4 2 ROWS  1 2 1 ROWS ;

\ --- text: 80x48 half blocks ---
: SHADE   ( c -- 0..15 ) DUP IF 16 - 15 MOD 1+ THEN ;
CREATE UPPER 80 ALLOT   ALIGN
: DRAW-TEXT
  24 FOR STOP? 0= IF
    24 R@ - 20 * 235 - DUP 8 80 TRACE  ROW UPPER 80 MOVE  10 + 8 80 TRACE
    0 24 R@ - AT
    80 FOR UPPER 80 R@ - + C@ SHADE  ROW 80 R@ - + C@ SHADE 16 * + ATTR !
      223 PUT NEXT
  THEN NEXT
  7 ATTR !  0 24 AT
  S"  Tab: graphics   arrows: move   + -: zoom   0: start again   Esc: quit" FOR
    COUNT PUT NEXT DROP ;

\ --- keys ---
: ENTER   GFX @ IF 8 MODE640 COLOURS ELSE BRIGHT PAGE THEN ;
: SHIFTED ( pixels a -- ) SWAP STEP1 @ * OVER @ + -536870912 MAX 536870912 MIN SWAP ! ;
: CLOSER  STEP1 @ 15 > IF STEP1 @ 2 / STEP1 ! 1 DEPTH +! THEN ;
: FARTHER DEPTH @ IF STEP1 @ 2* WIDEST MIN STEP1 ! -1 DEPTH +! THEN ;
: OBEY    ( c -- redraw? )
  DUP 200 = IF DROP -60 MIDY SHIFTED -1 EXIT THEN
  DUP 208 = IF DROP  60 MIDY SHIFTED -1 EXIT THEN
  DUP 203 = IF DROP -80 MIDX SHIFTED -1 EXIT THEN
  DUP 205 = IF DROP  80 MIDX SHIFTED -1 EXIT THEN
  DUP 43 = OVER 61 = OR IF DROP CLOSER -1 EXIT THEN
  DUP 45 = IF DROP FARTHER -1 EXIT THEN
  DUP 48 = IF DROP HOME1 -1 EXIT THEN
  DUP 9 = IF DROP LFB @ IF TEXT-MODE GFX @ 0= GFX ! ENTER THEN -1 EXIT THEN
  95 AND 67 = IF TURNING @ 0= TURNING ! THEN 0 ;
: WAITING ( -- c ) \ for a key, turning the colours
  BEGIN STOP? 0= WHILE
    TURNING @ GFX @ AND IF 1 TURNS +! COLOURS 30 MS THEN
  REPEAT KEYED @ 0 KEYED ! ;
: EXPLORE ENTER
  BEGIN
    GFX @ IF DRAW-GFX ELSE DRAW-TEXT THEN
    BEGIN WAITING DUP 27 = IF DROP EXIT THEN OBEY UNTIL
  AGAIN ;
: MANDEL  FIND-VGA HOME1 0 KEYED ! 0 TURNS ! 0 TURNING !
  LFB @ 0= 0= GFX !  ['] EXPLORE SHOWING ;
1 46 12 13 S" Esc Col Out In  " PAD
MANDEL

