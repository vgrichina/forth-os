\ glass.fth: shows the text screen on the phone's display, held sideways with
\ the top to the left: 80 x 25 cells of 18 x 2B pixels. Then the buttons.

CREATE PALETTE
0 , AA , AA00 , AAAA , AA0000 , AA00AA , AA5500 , AAAAAA ,
555555 , 5555FF , 55FF55 , 55FFFF , FF5555 , FF55FF , FFFF55 , FFFFFF ,

\ Draw one, stretched. PEN: address of its top left; steps right and down;
\ width and height; letter; foreground and background
20 BUFFER PEN
\ add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldp w5,w6,[x0,#10];
\ ldp w7,w8,[x0,#18]; mov w9,#0;
\ 1: lsl w10,w9,#4; udiv w10,w10,w5; ldrb w10,[x6,x10]; mov w11,w1; mov w12,#0;
\ 2: lsl w13,w12,#3; udiv w13,w13,w4; add w13,w13,#18; lsl w13,w10,w13;
\ tst w13,#80000000; csel w13,w7,w8,ne; strb w13,[x11]; lsr w13,w13,#8;
\ strb w13,[x11,#1]; lsr w13,w13,#8; strb w13,[x11,#2]; add w11,w11,w2;
\ add w12,w12,#1; cmp w12,w4; b.lo 2b; add w1,w1,w3; add w9,w9,#1;
\ cmp w9,w5; b.lo 1b; ldr w22,[x23],#4   ( pen -- )
CODE GLYPH
  8B160280 29400801 29411003 29421805 29432007 52800009
  531C6D2A 1AC5094A 386A68CA 2A0103EB 5280000C
  531D718D 1AC409AD 110061AD 1ACD214D 720101BF 1A8810ED 3900016D 53087DAD
  3900056D 53087DAD 3900096D 0B02016B 1100058C 6B04019F 54FFFE43
  0B030021 11000529 6B05013F 54FFFD23 B84046F6 ;
STRIDE @ PEN 4 + !  BYTES @ NEGATE PEN 8 + !  18 PEN C + !  2B PEN 10 + !
: INKS    ( color -- rgb ) F AND 4 * PALETTE + @ ;
: DRAW    ( cell i -- ) \ cell: character + color * 100
  50 U/MOD 2B * 435 SWAP - BYTES @ *  SWAP 18 * STRIDE @ * +  FB @ + ORIGIN + PEN !
  DUP FF AND 10 * FONT + ORIGIN + PEN 14 + !
  8 RSHIFT DUP INKS PEN 18 + !  4 RSHIFT INKS PEN 1C + !  PEN GLYPH ;

\ --- what is where ---
\ The keyboard, see keys.fth, covers the lines from EDGE down. Above it are the
\ lines that end with the cursor's.
2 CONSTANT TALL                    \ lines per row of keys
19 TALL 5 * - 50 * CONSTANT EDGES  \ EDGE while there is a keyboard
VARIABLE EDGE  7D0 EDGE !
VARIABLE SKIP                      \ cells hidden above the top
11C000 CONSTANT KEYTEXT            \ laid out as VGA
: CELL    ( i -- cell )
  DUP EDGE @ < IF
    SKIP @ + DUP 2* VGA + W@ PAPER-COLORS SWAP POS @ =
    IF PAPER-THEME @ IF FF00 ELSE 7700 THEN XOR THEN     \ the cursor
  ELSE 2* KEYTEXT + W@ THEN ;

\ Draw the cells that changed, 30 times a second at most
119000 CONSTANT SHOWN              \ what is on the display, a cell each
VARIABLE BUSY
VARIABLE SCANNED                   \ SENT only changes when a cell changed
: FRAME
  BUSY @  SENDING? OR  TICKS SENT @ - HZ 1E / U< OR
  TICKS SCANNED @ - HZ 1E / U< OR IF EXIT THEN  1 BUSY !
  POS @ 7CF MIN 50 / 1+ 50 * EDGE @ - 0 MAX SKIP !
  0 7D0 FOR
    R@ 1- DUP CELL  OVER 4 * SHOWN + 2DUP @ = IF 2DROP DROP ELSE
      OVER SWAP ! SWAP DRAW DROP 1
    THEN
  NEXT IF SEND THEN  TICKS SCANNED !  0 BUSY ! ;
: ALL-CHANGED SHOWN 1F40 FOR FF OVER C! 1+ NEXT DROP ;  ALL-CHANGED
' ALL-CHANGED THEME-REDRAW !

\ --- buttons: power resets; volume shows or hides the keyboard ---
VARIABLE STAY                      \ else a minute resets too, in case all is stuck
VARIABLE BUTTONS                   \ 1 power, 2 volume up, 4 volume down
VARIABLE ARMED                     \ power has been seen up
: BUTTON
  PET FRAME  810 PMIC@ 0 MAX 3 AND  C208 PMIC@ 1 AND 0= 4 AND OR  DUP BUTTONS !
  DUP 1 AND IF ARMED @ IF BYE THEN ELSE 1 ARMED ! THEN
  DUP 2 AND IF EDGES EDGE ! THEN  DUP 4 AND IF 7D0 EDGE ! THEN
  6 AND IF 1 STAY ! THEN
  STAY @ TICKS BORN @ - 3C SECONDS U< OR 0= IF BYE THEN ;
: CURSOR  ?SCROLL ;
