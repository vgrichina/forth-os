\ guide.fth: what forth-os is and how it works, in nine chapters, each with a demo that runs here.
\ A program with pictures: 640 x 480 in 32 bit colour through sys/vga.fth and sys/mouse.fth, as
\ paint.fth has them, so it is the same on the phone, the PC (QEMU's standard VGA) and in web-os.
\ The letters are those of the text screen, smoothed where they are larger. Fingers and clicks
\ press what is drawn and drag the text. Keys: 1-9 a chapter, n p turn pages, t tries, arrows
\ scroll, q goes back, x leaves. What the demos print also goes to the unseen text screen, where
\ test/guide.js reads it.
DECIMAL
LATEST @ CONSTANT BELOW-GUIDE        \ what a file that a demo loads may see: not our words
INCLUDE /sys/vga.fth
VARIABLE MX   VARIABLE MY   VARIABLE MBTN   VARIABLE CHR       \ for mouse.fth
: KEY-EVENT ( event -- ) \ a scancode, or 256 + a character
  ?DUP IF DUP 256 < IF SCAN ELSE 255 AND THEN ?DUP IF CHR ! THEN THEN ;
INCLUDE /sys/mouse.fth

\ --- words that only some machines have ---
VARIABLE SPARE                       \ in place of SEEN, the phone's cache of FIND
: OR-MINE  ( a u xt -- xt' ) >R FIND ?DUP IF 4 + @ R> DROP ELSE R> THEN ;
S" SEEN" ' SPARE OR-MINE CONSTANT 'SEEN
: HAS?     ( a u -- f ) FIND 0= 0= ;
: RENEW-FIND ( -- ) -1 'SEEN EXECUTE ! ;
S" MOUSE!" HAS? CONSTANT ARROW?      \ the PC: it shows no pointer but ours

\ --- the design, which everything below keeps to ---
\ Space: an 8 px grid. Margins 16, gaps 8 or 16; the sidebar 168 wide, the page 440 wide at 184.
\ Colour: a calm dark base (C-BG, C-SIDE, cards C-CARD-T to C-CARD), greys for text (C-TEXT,
\ C-PARA, C-DIM), one accent (C-BLUE) for what is to be pressed first, and a colour for each
\ chapter, used as a tint: its icon, its tile, its caption. The demos' pictures may use them all.
\ Shape: corners round everywhere: 6 small boxes, 9 buttons, 12 cards. Cards have a soft shadow and
\ a light from above (a gradient); few lines, much room.
\ Type: title 32, heading 24, body 16, caption 16 in C-DIM; letters proportional and smoothed, but
\ fixed width for code and what programs print. Icons: lines of one width with round ends, drawn
\ from a few words each (M move, L line, A arc, C circle, R box, N lift) on a grid of 24.
\ Motion: pages slide in and slow down (ease-out); what is pressed darkens, what a mouse is over
\ lights up; the chapter shown has a tinted bar.
HEX
0F131D CONSTANT C-BG    151A27 CONSTANT C-SIDE  1D2435 CONSTANT C-CARD  2B3550 CONSTANT C-LINE
232B40 CONSTANT C-CARD-T  181D2B CONSTANT C-SIDE-T  101420 CONSTANT C-SIDE-B  000000 CONSTANT C-SHADE
E9EDF5 CONSTANT C-TEXT  C3CAD8 CONSTANT C-PARA  7E889C CONSTANT C-DIM   0A0D14 CONSTANT C-INK
4F8CFF CONSTANT C-BLUE  FFB547 CONSTANT C-GOLD  3DDC84 CONSTANT C-GREEN FF6B6B CONSTANT C-RED
B07CFF CONSTANT C-VIOLET 2EC4D6 CONSTANT C-TEAL FFFFFF CONSTANT C-WHITE 1A4FD6 CONSTANT C-LINK
DCE6FF CONSTANT C-LINK-BG  1B2C5A CONSTANT C-NAVY  2A3F7A CONSTANT C-NAVY2
3A4766 CONSTANT C-FRAME1   4A5A80 CONSTANT C-FRAME2
C00000 CONSTANT BACK                 \ 640 x 480: all is drawn here, SHOW puts it on the screen
D2C000 CONSTANT BODY                 \ 440 x 1000: the text of a chapter, to scroll through
DECIMAL
184 CONSTANT IX   70 CONSTANT IY   440 CONSTANT IW   150 CONSTANT IH   \ a chapter's picture
358 CONSTANT DH                      \ a demo has IX IY IW DH
VARIABLE NOW                         \ frames since the start, 30 a second
VARIABLE I#                          \ the one of many being drawn
VARIABLE SD                          \ how many of them

\ --- pixels: into BACK, or into BODY, inside a clip ---
VARIABLE CANVAS   VARIABLE PITCH   VARIABLE CW   VARIABLE CH
VARIABLE KL0X   VARIABLE KL0Y   VARIABLE KL1X   VARIABLE KL1Y
: CLIP     ( x y w h -- ) >R >R 2DUP KL0Y ! KL0X ! SWAP R> + KL1X ! R> + KL1Y ! ;
: NO-CLIP  ( -- ) 0 0 CW @ CH @ CLIP ;
: ON-BACK  ( -- ) BACK CANVAS ! 640 PITCH ! 640 CW ! 480 CH ! NO-CLIP ;
: ON-BODY  ( -- ) BODY CANVAS ! 440 PITCH ! 440 CW ! 1000 CH ! NO-CLIP ;
: PX       ( x y -- a ) PITCH @ * + 2* 2* CANVAS @ + ;
: IN?      ( x y -- f ) KL0Y @ KL1Y @ WITHIN SWAP KL0X @ KL1X @ WITHIN AND ;
: PLOT     ( c x y -- ) 2DUP IN? IF PX ! ELSE 2DROP DROP THEN ;
HEX
: MIX      ( c1 c2 a -- c ) \ a/256 of c1, the rest of c2
  >R  OVER FF00FF AND R@ *  OVER FF00FF AND 100 R@ - * + 8 RSHIFT FF00FF AND
  ROT FF00 AND R@ *  ROT FF00 AND 100 R> - * + 8 RSHIFT FF00 AND OR ;
DECIMAL
: BLEND    ( c a x y -- ) 2DUP IN? 0= IF 2DROP 2DROP EXIT THEN  PX >R R@ @ SWAP MIX R> ! ;
VARIABLE RX0   VARIABLE RY0   VARIABLE RX1   VARIABLE RY1
: BOX!     ( x y w h -- ) \ its part inside the clip
  >R >R DUP KL0Y @ MAX RY0 ! R> R> ROT + KL1Y @ MIN RY1 !  OVER + KL1X @ MIN RX1 !  KL0X @ MAX RX0 ! ;
: RECT     ( x y w h c -- ) >R BOX!  RX1 @ RX0 @ - 0 MAX RX1 !
  RY0 @ BEGIN DUP RY1 @ < WHILE  RX0 @ OVER PX RX1 @ R@ FILLC 1+ REPEAT DROP R> DROP ;
\ round things have soft edges: a pixel is mixed by how much of it is inside
VARIABLE CX0   VARIABLE CY0   VARIABLE RAD   VARIABLE OUT2   VARIABLE IN2   VARIABLE DDY   VARIABLE COLR
: COVER    ( d2 -- a ) OUT2 @ SWAP - 256 * OUT2 @ IN2 @ - / 0 MAX 256 MIN ;
: DISC     ( cx cy r c -- )
  COLR ! 1 MAX RAD ! CY0 ! CX0 !  RAD @ 2* 1+ DUP * OUT2 !  RAD @ 2* 1- DUP * IN2 !
  RAD @ 2* 3 + FOR R@ RAD @ 2 + - DDY !
    RAD @ 2* 3 + FOR R@ RAD @ 2 + -
      DUP DUP * DDY @ DUP * + 4 * COVER ?DUP IF COLR @ SWAP ROT CX0 @ + DDY @ CY0 @ + BLEND ELSE DROP THEN
    NEXT NEXT ;
\ boxes with round corners, row by row: a colour from top to bottom, and ALPHA/256 of it mixed in
VARIABLE ALPHA   256 ALPHA !
VARIABLE EX0   VARIABLE EX1   VARIABLE EY0   VARIABLE EY1     \ a part not to draw: under a card
: NO-EXCL  ( -- ) 0 EX0 ! 0 EX1 ! 0 EY0 ! 0 EY1 ! ;  NO-EXCL
VARIABLE SPY   VARIABLE SPC
: BLENDS   ( x0 x1 -- ) OVER - FOR DUP SPY @ PX DUP @ SPC @ SWAP ALPHA @ MIX SWAP ! 1+ NEXT DROP ;
: SPAN1    ( x0 x1 -- ) \ of row SPY in colour SPC, inside the clip
  KL1X @ MIN SWAP KL0X @ MAX SWAP  2DUP < 0= IF 2DROP EXIT THEN
  ALPHA @ 255 > IF OVER - SWAP SPY @ PX SWAP SPC @ FILLC ELSE BLENDS THEN ;
: SPAN     ( x0 x1 -- ) SPY @ EY0 @ EY1 @ WITHIN IF
    OVER EX0 @ MIN OVER EX0 @ MIN SPAN1  EX1 @ MAX SWAP EX1 @ MAX SWAP SPAN1 EXIT THEN  SPAN1 ;
VARIABLE GX0   VARIABLE GY0   VARIABLE GWW   VARIABLE GHH   VARIABLE GR   VARIABLE GC0   VARIABLE GC1
VARIABLE GJ   VARIABLE GDY
: ROW-C    ( j -- c ) GC1 @ GC0 @ ROT 256 * GHH @ 1 MAX / MIX ;
: CORNER-PX ( x dx -- ) \ dx and GDY: twice the way from the middle of the corner
  DUP * GDY @ DUP * + COVER  ALPHA @ * 256 /  ?DUP IF SPC @ SWAP ROT SPY @ BLEND ELSE DROP THEN ;
: G-ROW    ( -- ) GY0 @ GJ @ + SPY !  SPY @ KL0Y @ KL1Y @ WITHIN 0= IF EXIT THEN  GJ @ ROW-C SPC !
  GJ @ GR @ < IF GJ @ GR @ - 2* 1+ GDY ! ELSE
    GJ @ GHH @ GR @ - < IF 0 GDY ! ELSE GJ @ GHH @ GR @ - - 2* 1+ GDY ! THEN THEN
  GDY @ 0= IF GX0 @ DUP GWW @ + SPAN EXIT THEN
  GR @ FOR GR @ R@ -  DUP GX0 @ + SWAP GR @ - 2* 1+ CORNER-PX
    R@ 1-  DUP GX0 @ GWW @ + GR @ - + SWAP 2* 1+ CORNER-PX NEXT
  GX0 @ GR @ + GX0 @ GWW @ + GR @ - SPAN ;
: GRRECT   ( x y w h r c-top c-bottom -- ) \ round corners, and a colour that changes downward
  GC1 ! GC0 !  GR ! GHH ! GWW ! GY0 ! GX0 !  GR @ GHH @ 2 / MIN GWW @ 2 / MIN 0 MAX GR !
  GR @ 2* 1+ DUP * OUT2 !  GR @ 2* 1- 0 MAX DUP * IN2 !
  GHH @ FOR GHH @ R@ - GJ ! G-ROW NEXT ;
: RRECT    ( x y w h r c -- ) DUP GRRECT ;
VARIABLE SHX   VARIABLE SHY   VARIABLE SHW   VARIABLE SHH   VARIABLE SHR   VARIABLE SE
: SHADOW   ( x y w h r -- ) \ soft, around and mostly below; what the card will cover is left out
  SHR ! SHH ! SHW ! SHY ! SHX !
  SHX @ EX0 ! SHX @ SHW @ + EX1 ! SHY @ EY0 ! SHY @ SHH @ + EY1 !
  3 FOR R@ 2* 1- SE !  50 R@ 10 * - ALPHA !
    SHX @ SE @ -  SHY @ SE @ - R@ 2* +  SHW @ SE @ 2* +  SHH @ SE @ 2* +  SHR @ SE @ +  C-SHADE RRECT NEXT
  256 ALPHA ! NO-EXCL ;
: LIT      ( c -- c' ) C-WHITE SWAP 30 MIX ;      \ the top of a gradient: a little lighter
VARIABLE C4X   VARIABLE C4Y   VARIABLE C4W   VARIABLE C4H
: CARD     ( x y w h -- ) C4H ! C4W ! C4Y ! C4X !  C4X @ C4Y @ C4W @ C4H @ 12 SHADOW
  C4X @ C4Y @ C4W @ C4H @ 12 C-CARD-T C-CARD GRRECT ;
: TILE     ( x y w h -- ) 10 C-CARD-T C-CARD GRRECT ;     \ a card without a shadow, to draw often
VARIABLE LX   VARIABLE LY   VARIABLE LDX   VARIABLE LDY   VARIABLE LN
: LINE     ( x0 y0 x1 y1 c -- ) \ two pixels wide
  COLR !  >R >R 2DUP LY ! LX ! R> R>  ROT - LDY !  SWAP - LDX !  LDX @ ABS LDY @ ABS MAX 1 MAX LN !
  LN @ 1+ FOR LN @ R@ 1- -  DUP LDX @ * LN @ / LX @ +  SWAP LDY @ * LN @ / LY @ +  2 2 COLR @ RECT NEXT ;
: ARROW    ( x0 y0 x1 y1 c -- ) DUP >R LINE  LX @ LDX @ + LY @ LDY @ + 4 R> DISC ;
: BEAD-ON  ( -- ) \ a dot that runs along the last line
  LX @ LDX @ NOW @ 30 MOD * 30 / +  LY @ LDY @ NOW @ 30 MOD * 30 / +  4 C-GOLD DISC ;
VARIABLE QX   VARIABLE QY   VARIABLE QD
: DOT2     ( dx dy -- ) CY0 @ + SWAP CX0 @ + SWAP 2 2 COLR @ RECT ;
: 4DOTS    ( a b -- ) 2DUP DOT2  2DUP NEGATE DOT2  SWAP NEGATE SWAP 2DUP DOT2  NEGATE DOT2 ;
: CIRCLE   ( cx cy r c -- ) \ a ring, two pixels wide
  COLR ! RAD ! CY0 ! CX0 !  0 QX ! RAD @ QY ! 1 RAD @ - QD !
  BEGIN QX @ QY @ > 0= WHILE  QX @ QY @ 4DOTS  QY @ QX @ 4DOTS
    QD @ 0< IF QX @ 2* 3 + QD +! ELSE QX @ QY @ - 2* 5 + QD +! -1 QY +! THEN  1 QX +! REPEAT ;
: PULSE    ( -- a ) NOW @ 8 * 511 AND DUP 255 > IF 511 SWAP - THEN ;   \ 0 .. 255 and back

\ --- letters: 8 x 16 as they are; larger ones sampled between four dots, then steeper ---
VARIABLE TC   VARIABLE TX   VARIABLE TY   VARIABLE SC   VARIABLE GW   VARIABLE GH
VARIABLE GX   VARIABLE GY   VARIABLE CHG   VARIABLE SI   VARIABLE SJ   VARIABLE SFX   VARIABLE SFY
: GLYPH    ( c -- a ) 32 * FNT + ;
: CHAR1    ( c -- ) GLYPH TY @ GY !
  16 FOR DUP C@ TX @ GX !  8 FOR DUP 128 AND IF TC @ GX @ GY @ PLOT THEN 2* 1 GX +! NEXT DROP  1+ 1 GY +! NEXT DROP
  8 TX +! ;
: BIT      ( i j -- 0 | 256 ) OVER 8 U< OVER 16 U< AND IF CHG @ + C@ 128 ROT RSHIFT AND IF 256 ELSE 0 THEN ELSE 2DROP 0 THEN ;
: SPLIT8   ( n -- i f ) 256 + DUP 8 RSHIFT 1- SWAP 255 AND ;
: ROWMIX   ( j -- n ) >R SI @ R@ BIT 256 SFX @ - *  SI @ 1+ R> BIT SFX @ * + ;
: INK@     ( x y -- a ) \ how much of that pixel of the letter is ink
  2* 1+ 2048 * GH @ / 128 - SPLIT8 SFY ! SJ !   2* 1+ 1024 * GW @ / 128 - SPLIT8 SFX ! SI !
  SJ @ ROWMIX 256 SFY @ - *  SJ @ 1+ ROWMIX SFY @ * +  16 RSHIFT  128 - SC @ * 16 / 128 + 0 MAX 256 MIN ;
: CHARS    ( c -- ) GLYPH CHG !
  GH @ FOR GH @ R@ - GY !  GW @ FOR GW @ R@ - GX !
    GX @ GY @ INK@ ?DUP IF TC @ SWAP GX @ TX @ + GY @ TY @ + BLEND THEN NEXT NEXT  GW @ TX +! ;
\ proportional: each letter as wide as its ink and 2 more; a blank 5. PROP 0: 8 each, for code
CREATE GLEFT 256 ALLOT   CREATE GADV 256 ALLOT   VARIABLE PROP   1 PROP !
: LEFT-OF  ( bits -- n ) 0 BEGIN 2DUP 128 SWAP RSHIFT AND 0= WHILE 1+ REPEAT NIP ;
: RIGHT-OF ( bits -- n ) 7 BEGIN 2DUP 128 SWAP RSHIFT AND 0= WHILE 1- REPEAT NIP ;
: METRICS  ( -- ) \ of the letters in FNT; the PC has them only once SHOWING runs
  256 FOR 256 R@ - DUP >R  0 SWAP GLYPH 16 FOR DUP C@ ROT OR SWAP 1+ NEXT DROP
    ?DUP IF DUP LEFT-OF SWAP RIGHT-OF OVER - 3 + ELSE 0 5 THEN  R@ GADV + C! R> GLEFT + C! NEXT ;
: ADV      ( c -- px ) PROP @ IF GADV + C@ SC @ * 8 + 16 / ELSE DROP SC @ 2 / THEN ;
: LSH      ( c -- px ) PROP @ IF GLEFT + C@ SC @ * 16 / ELSE DROP 0 THEN ;
: +TXT     ( a u -- ) FOR COUNT  TX @ >R  DUP LSH NEGATE TX +!
    DUP SC @ 16 = IF CHAR1 ELSE CHARS THEN  ADV R> + TX ! NEXT DROP ;
: TXT      ( a u x y c sc -- ) \ sc/16 times as large as 8 x 16
  DUP SC ! DUP GH ! 2 / GW !  TC ! TY ! TX !  +TXT ;
: TEXT     ( a u x y c -- ) 16 TXT ;
: WIDTH$   ( a u sc -- px ) SC ! 0 ROT ROT FOR COUNT ADV ROT + SWAP NEXT DROP ;
VARIABLE CSC   VARIABLE CWD   VARIABLE CXX
: CENTRE   ( a u x w sc -- a u x' ) \ where the text starts, to be in the middle of x .. x+w
  CSC ! CWD ! CXX !  2DUP CSC @ WIDTH$ CWD @ SWAP - 2 / CXX @ + ;
: MONO     ( a u x y c -- ) 0 PROP ! TEXT 1 PROP ! ;    \ fixed width, for code
CREATE NB 16 ALLOT   VARIABLE NA
: NUM$     ( n base -- a u ) >R  DUP 0< SWAP ABS  NB 16 + NA !
  BEGIN R@ U/MOD SWAP DUP 9 > IF 7 + THEN 48 +  -1 NA +! NA @ C!  ?DUP 0= UNTIL R> DROP
  IF 45 -1 NA +! NA @ C! THEN  NA @ NB 16 + NA @ - ;
: N$       ( n -- a u ) 10 NUM$ ;
: H$       ( n -- a u ) 16 NUM$ ;
: C$       ( c -- a u ) NB C! NB 1 ;
: NAME$    ( entry -- a u ) 8 + COUNT 63 AND ;
VARIABLE KX   VARIABLE KY   VARIABLE KW   VARIABLE KH   VARIABLE KBG   VARIABLE KFG
: BOXT     ( a u x y w h bg fg -- ) \ a box with a text in its middle
  KFG ! KBG ! KH ! KW ! KY ! KX !  KX @ KY @ KW @ KH @ 6 KBG @ RRECT
  KX @ KW @ 16 CENTRE  KY @ KH @ 16 - 2 / +  KFG @ TEXT ;
: CHIP     ( a u x y bg fg -- ) >R >R >R >R 2DUP 16 WIDTH$ 16 + R> R> ROT 24 R> R> BOXT ;
VARIABLE FX0   VARIABLE FY0   VARIABLE FLIM   VARIABLE FLEFT   VARIABLE FBOT
: FLOW-AT  ( x y w bottom -- ) FBOT ! >R FY0 ! DUP FX0 ! FLEFT ! R> FLEFT @ + FLIM ! ;
VARIABLE PW
VARIABLE FA   VARIABLE FN   VARIABLE FWS
: FITS     ( a u -- n ) \ how many letters fit in PW
  FN ! FA ! 16 SC ! 0 FWS !
  0 BEGIN DUP FN @ < IF DUP FA @ + C@ ADV FWS @ + DUP FWS ! PW @ > 0= ELSE 0 THEN WHILE 1+ REPEAT ;
: FLOW     ( a u bg fg -- ) \ chips one after the other, in the place FLOW-AT gave
  >R >R  FLIM @ FLEFT @ - 16 - PW ! 2DUP FITS NIP  2DUP 16 WIDTH$ 16 + FX0 @ + FLIM @ > IF FLEFT @ FX0 ! 32 FY0 +! THEN
  FY0 @ FBOT @ > IF 2DROP R> R> 2DROP EXIT THEN
  2DUP FX0 @ FY0 @ R> R> CHIP  16 WIDTH$ 24 + FX0 +! ;
VARIABLE GLX   VARIABLE GLY
: GLOW     ( x y -- ) \ a star on the dark
  GLY ! GLX !  GLX @ GLY @ 24 C-GOLD C-INK 60 MIX DISC  GLX @ GLY @ 17 C-GOLD C-INK 130 MIX DISC
  GLX @ GLY @ 11 C-GOLD DISC ;

\ --- lists: lines of text, each with its length before it, and 255 at the end ---
: STR,     ( a u -- ) DUP C, HERE SWAP DUP ALLOT MOVE ;
: END,     ( -- ) 255 C, ;
: |        ( "line" -- ) PEEK 10 = IF 0 C, EXIT THEN 10 PARSE STR, ;   \ PARSE would skip the end of an empty one
: SKIP     ( a -- a' ) COUNT + ;
: NTH      ( a n -- a' ) FOR SKIP NEXT ;
: ITEM$    ( list n -- a u ) NTH COUNT ;

\ --- icons: lines with round ends on a grid of 24, of any size: round pens stamped into a mask ---
\ M x y move, L x y line, A x y r from to: an arc, the angles in 64ths of a turn, 0 to the right and
\ 16 down; C x y r a circle; R x y w h r a box with round corners; N lifts the pen.
CREATE ICONS
| R 6 6 12 12 2 M 9 2 L 9 5 M 15 2 L 15 5 M 9 19 L 9 22 M 15 19 L 15 22 M 2 9 L 5 9 M 2 15 L 5 15 M 19 9 L 22 9 M 19 15 L 22 15 R 10 10 4 4 1
| R 4 3 16 5 2 R 4 10 16 5 2 R 4 17 16 5 2
| N A 12 12 9 36 56 L 23 10 M 23 4 L 23 10 L 17 10 N A 12 12 9 4 24 L 1 14 M 1 20 L 1 14 L 7 14
| M 8 14 L 8 5 A 10 5 2 32 64 L 12 12 L 16 12 A 16 14 2 48 64 L 18 14 L 18 17 A 12 17 6 0 16 L 10 23 L 5 18 L 5 15 L 8 14 N A 10 5 5 40 56
| M 3 19 L 3 6 L 9 6 L 11 8 L 21 8 L 21 19 L 3 19
| M 9 2 L 9 7 M 15 2 L 15 7 M 6 7 L 18 7 L 18 11 A 12 11 6 0 32 L 6 7 M 12 17 L 12 22
| C 12 12 9 M 3 12 L 21 12 N A 3 12 13 57 71 N A 21 12 13 25 39
| M 12 2 L 22 7 L 12 12 L 2 7 L 12 2 M 2 12 L 12 17 L 22 12 M 2 17 L 12 22 L 22 17
| N A 17 3 7 32 16 A 17 17 7 48 32 A 3 17 7 64 48 A 3 3 7 16 0 M 19 15 L 19 21 M 16 18 L 22 18 M 20 4
| M 3 11 L 12 3 L 21 11 M 5 9 L 5 21 L 19 21 L 19 9 M 10 21 L 10 15 L 14 15 L 14 21
| M 9 21 L 5 21 L 5 3 L 9 3 M 16 7 L 21 12 L 16 17 M 21 12 L 9 12
| M 15 5 L 8 12 L 15 19
| M 9 5 L 16 12 L 9 19
| M 7 4 L 19 12 L 7 20 L 7 4
| M 20 12 L 4 12 M 11 5 L 4 12 L 11 19
END,
9 CONSTANT I-HOME   10 CONSTANT I-LEAVE   11 CONSTANT I-PREV   12 CONSTANT I-NEXT
13 CONSTANT I-TRY   14 CONSTANT I-BACK
CREATE MASK 4096 ALLOT   VARIABLE MW               \ up to 64 x 64, a byte of ink for each pixel
VARIABLE IS   VARIABLE PR   VARIABLE PNX   VARIABLE PNY   VARIABLE UP   \ 1/16 px: a unit, the pen
VARIABLE STX   VARIABLE STY   VARIABLE SX0   VARIABLE SX1   VARIABLE SY1   VARIABLE SYY
: STAMP    ( X Y -- ) \ the round pen, in 1/16 px
  STY ! STX !  STX @ PR @ - 8 - 16 / 0 MAX SX0 !  STX @ PR @ + 8 + 16 / MW @ 1- MIN SX1 !
  STY @ PR @ + 8 + 16 / MW @ 1- MIN SY1 !  STY @ PR @ - 8 - 16 / 0 MAX SYY !
  BEGIN SYY @ SY1 @ > 0= WHILE
    SX0 @ BEGIN DUP SX1 @ > 0= WHILE
      DUP 16 * 8 + STX @ - DUP *  SYY @ 16 * 8 + STY @ - DUP * +  PR @ DUP * -  8 * PR @ / 128 SWAP - 0 MAX 255 MIN
      ?DUP IF OVER SYY @ MW @ * + MASK + DUP C@ ROT MAX SWAP C! THEN 1+ REPEAT DROP
    1 SYY +! REPEAT ;
VARIABLE SGX   VARIABLE SGY   VARIABLE SGDX   VARIABLE SGDY   VARIABLE SGN
: SEG      ( X Y -- ) \ from the pen to there
  PNY @ - SGDY ! PNX @ - SGDX !  PNX @ SGX ! PNY @ SGY !  SGDX @ ABS SGDY @ ABS MAX 6 / 1+ SGN !
  SGN @ 1+ FOR SGN @ R@ 1- -  DUP SGDX @ * SGN @ / SGX @ +  SWAP SGDY @ * SGN @ / SGY @ +  STAMP NEXT
  SGX @ SGDX @ + PNX !  SGY @ SGDY @ + PNY ! ;
: PEN      ( X Y -- ) UP @ IF 2DUP STAMP PNY ! PNX ! 0 UP ! ELSE SEG THEN ;
: U>F      ( u -- f ) IS @ * 32 + ;                \ 2 px of room around
: PT       ( u v -- ) >R U>F R> U>F PEN ;
CREATE QSIN 0 , 25 , 50 , 74 , 98 , 121 , 142 , 162 , 181 , 198 , 213 , 226 , 237 , 245 , 251 , 255 , 256 ,
: SIN64    ( a -- s ) 63 AND 16 /MOD  DUP 1 AND IF SWAP 16 SWAP - SWAP THEN  SWAP 4 * QSIN + @  SWAP 2 AND IF NEGATE THEN ;
: COS64    ( a -- c ) 16 + SIN64 ;
VARIABLE ACX   VARIABLE ACY   VARIABLE AR
: ARC-PT   ( a -- X Y ) DUP COS64 AR @ * IS @ * 256 / ACX @ U>F +  SWAP SIN64 AR @ * IS @ * 256 / ACY @ U>F + ;
: ARC      ( x y r a0 a1 -- ) >R >R AR ! ACY ! ACX ! R> R>  2DUP < IF 1 ELSE -1 THEN >R
  SWAP BEGIN DUP ARC-PT PEN  2DUP = 0= WHILE R@ + REPEAT 2DROP R> DROP ;
VARIABLE RPX   VARIABLE RPY   VARIABLE RPW   VARIABLE RPH   VARIABLE RPR
: RPATH    ( x y w h r -- ) RPR ! RPH ! RPW ! RPY ! RPX !  1 UP !
  RPX @ RPR @ + RPY @ PT  RPX @ RPW @ + RPR @ - RPY @ PT  RPX @ RPW @ + RPR @ - RPY @ RPR @ + RPR @ 48 64 ARC
  RPX @ RPW @ + RPY @ RPH @ + RPR @ - PT  RPX @ RPW @ + RPR @ - RPY @ RPH @ + RPR @ - RPR @ 0 16 ARC
  RPX @ RPR @ + RPY @ RPH @ + PT  RPX @ RPR @ + RPY @ RPH @ + RPR @ - RPR @ 16 32 ARC
  RPX @ RPY @ RPR @ + PT  RPX @ RPR @ + RPY @ RPR @ + RPR @ 32 48 ARC ;
VARIABLE IA   VARIABLE IU
: SKIP-B   ( -- ) BEGIN IU @ IF IA @ C@ 32 = ELSE 0 THEN WHILE 1 IA +! -1 IU +! REPEAT ;
: INUM     ( -- n ) SKIP-B  0 BEGIN IU @ IF IA @ C@ 48 58 WITHIN ELSE 0 THEN WHILE
    10 * IA @ C@ 48 - +  1 IA +! -1 IU +! REPEAT ;
: ICMD     ( -- c | 0 ) SKIP-B IU @ IF IA @ C@ 1 IA +! -1 IU +! ELSE 0 THEN ;
: ICON-RUN ( a u -- ) IU ! IA !  1 UP !
  BEGIN ICMD ?DUP WHILE
    DUP 77 = IF 1 UP ! INUM INUM PT THEN  DUP 76 = IF INUM INUM PT THEN  DUP 78 = IF 1 UP ! THEN
    DUP 65 = IF INUM INUM INUM INUM INUM ARC THEN  DUP 67 = IF 1 UP ! INUM INUM INUM 0 64 ARC THEN
    DUP 82 = IF INUM INUM INUM INUM INUM RPATH THEN  DROP REPEAT ;
VARIABLE ICC   VARIABLE IX0   VARIABLE IY0
: ICON     ( n x y size colour -- ) \ its box at x y, size square
  ICC ! 60 MIN DUP 16 * 24 / IS ! 4 + MW !  IY0 ! IX0 !  MASK MW @ DUP * ERASE  IS @ 9 * 8 / 14 MAX PR !
  ICONS SWAP ITEM$ ICON-RUN
  MW @ FOR MW @ R@ - SYY !  MW @ FOR MW @ R@ -  DUP SYY @ MW @ * + MASK + C@ ?DUP IF
      ICC @ SWAP ROT IX0 @ + 2 - SYY @ IY0 @ + 2 - BLEND ELSE DROP THEN NEXT NEXT ;
: TINT     ( c -- c' ) C-CARD 56 MIX ;          \ a chapter's colour, as the ground of its icon
VARIABLE TLS
: ICON-TILE ( n x y size colour -- ) \ an icon on a tile of its colour, half as large again
  ICC ! TLS ! IY0 ! IX0 !  IX0 @ IY0 @ TLS @ DUP 2 / + DUP TLS @ 3 / ICC @ TINT RRECT
  IX0 @ TLS @ 4 / + IY0 @ TLS @ 4 / + TLS @ ICC @ ICON ;

\ --- what a finger or a click may press: x y w h key ---
CREATE ZONES 32 20 * ALLOT   VARIABLE #Z   VARIABLE Z0   VARIABLE ZX   VARIABLE ZY   VARIABLE ZI
: ZONE     ( x y w h key -- ) #Z @ 32 < 0= IF 2DROP 2DROP DROP EXIT THEN
  #Z @ 20 * ZONES + >R  R@ 16 + ! R@ 12 + ! R@ 8 + ! R@ 4 + ! R> !  1 #Z +! ;
: ZONE-AT  ( x y -- key | 0 ) \ the newest zone there; ZI is which, or -1
  ZY ! ZX !  -1 ZI !  0 #Z @ FOR R@ 1- 20 * ZONES + >R
    ZX @ R@ @ - R@ 8 + @ U<  ZY @ R@ 4 + @ - R@ 12 + @ U< AND IF
      ?DUP 0= IF R@ 16 + @  R@ ZONES - 20 / ZI ! THEN THEN R> DROP NEXT ;
VARIABLE BX   VARIABLE BY   VARIABLE BW   VARIABLE BK   VARIABLE BC   VARIABLE BI   VARIABLE BIR
: BUTTON-I ( icon a u x y w key colour -- ) \ 34 high, a light from above, an icon (or -1) and a text
  BC ! BK ! BW ! BY ! BX !  BX @ BY @ BW @ 34 BK @ ZONE  BX @ BY @ BW @ 34 9 BC @ LIT BC @ GRRECT
  ROT DUP BI ! 0< IF BX @ BW @ 16 CENTRE BY @ 9 + C-WHITE TEXT EXIT THEN
  2DUP 16 WIDTH$ 24 +  BW @ SWAP - 2 / BX @ +   ( a u x )
  BIR @ IF >R 2DUP R@ BY @ 9 + C-WHITE TEXT  16 WIDTH$ R> + 6 + BI @ SWAP BY @ 8 + 18 C-WHITE ICON
  ELSE >R BI @ R@ BY @ 8 + 18 C-WHITE ICON  R> 24 + BY @ 9 + C-WHITE TEXT THEN ;
: BUTTON   ( a u x y w key colour -- ) >R >R >R >R >R -1 ROT ROT R> R> R> R> R> BUTTON-I ;

\ --- the screen, the pointer and the keys ---
: SPOT     ( c x y -- ) 2DUP 480 U< SWAP 640 U< AND IF 640 * + 2* 2* LFB @ + ! ELSE 2DROP DROP THEN ;
VARIABLE PN
: POINTER  ( -- ) 12 FOR 12 R@ - GY !  GY @ 2 / 1+ PN !  PN @ FOR
    R@ 1 = R@ PN @ = OR GY @ 11 = OR IF 0 ELSE C-WHITE THEN  PN @ R@ - MX @ + MY @ GY @ + SPOT NEXT NEXT ;
S" FINGERS" HAS? 0= CONSTANT HOVERS      \ a mouse, which can be over a thing without pressing it
: OVERLAY  ( c a -- ) \ mixed into what is shown of zone ZI
  CANVAS @ >R KL0X @ >R KL0Y @ >R KL1X @ >R KL1Y @ >R  LFB @ CANVAS ! 0 0 640 480 CLIP  ALPHA ! >R
  ZI @ 20 * ZONES + DUP @ OVER 4 + @ ROT DUP 8 + @ SWAP 12 + @  DUP 40 > IF 12 ELSE 9 THEN  R> RRECT
  256 ALPHA !  R> KL1Y ! R> KL1X ! R> KL0Y ! R> KL0X ! R> CANVAS ! ;
VARIABLE WAS
: FEEL     ( -- ) \ what is pressed darkens; what the mouse is over lights up
  MX @ MY @ ZONE-AT DROP  ZI @ 0< IF EXIT THEN
  MBTN @ IF WAS @ IF 0 72 OVERLAY THEN EXIT THEN  HOVERS IF C-WHITE 16 OVERLAY THEN ;
: SHOW     ( -- ) BACK LFB @ 307200 CPY  FEEL  ARROW? IF POINTER THEN ;

\ --- a new page slides in over the one on the screen, and slows down at the end ---
CREATE ROWT 1888 ALLOT
VARIABLE SLIDE                       \ 1: the next frame slides in from the right, -1 from the left
: LPX      ( x y -- a ) 640 * + 2* 2* LFB @ + ;
VARIABLE DD   VARIABLE DD0   VARIABLE YY
: SLID     ( -- ) \ one row
  0 YY @ PX 0 YY @ LPX 168 CPY
  SLIDE @ 0 > IF 168 DD @ + DD0 @ - YY @ LPX ROWT 472 DD @ - CPY  ROWT 168 YY @ LPX 472 DD @ - CPY
    168 YY @ PX 640 DD @ - YY @ LPX DD @ CPY
  ELSE 168 DD0 @ + YY @ LPX ROWT 472 DD @ - CPY  ROWT 168 DD @ + YY @ LPX 472 DD @ - CPY
    640 DD @ - YY @ PX 168 YY @ LPX DD @ CPY THEN ;
: SLIDE-IN ( -- ) ON-BACK 0 DD !     \ 8 frames; the way left is (1 - t) cubed: ease-out
  8 FOR DD @ DD0 !  R@ 1- DUP DUP * * 472 * 512 / 472 SWAP - DD !
    480 FOR 480 R@ - YY ! SLID NEXT  39773 PACE NEXT  0 SLIDE ! ;
VARIABLE DOWN-X   VARIABLE DOWN-Y   VARIABLE DRAG   VARIABLE CLICK-X   VARIABLE CLICK-Y
VARIABLE SCR   VARIABLE GOAL   VARIABLE GRAB   VARIABLE BODY-H     \ the text of a chapter, scrolled
: POLL     ( -- ) 0 CHR ! 0 STALE !
  100 FOR INPUT? 0= IF R> DROP EXIT THEN  CHR @ IF R> DROP EXIT THEN
    MBTN @ 0= WAS @ 0= = 0= IF R> DROP EXIT THEN NEXT ;
: FRAME-AFTER ( ticks -- key | 0 ) \ shows what is drawn; a key, the key of what was pressed, or 187 and CLICK-X Y
  SLIDE @ IF DROP SLIDE-IN ELSE SHOW PACE THEN  1 NOW +!  POLL
  CHR @ ?DUP IF EXIT THEN
  MBTN @ IF WAS @ 0= IF 1 WAS ! MX @ DOWN-X ! MY @ DOWN-Y ! 0 DRAG ! SCR @ GRAB ! THEN
    MX @ DOWN-X @ - ABS MY @ DOWN-Y @ - ABS MAX 12 > IF 1 DRAG ! THEN 0 EXIT THEN
  WAS @ 0= IF 0 EXIT THEN  0 WAS !  DRAG @ IF 0 EXIT THEN
  DOWN-X @ DUP CLICK-X !  DOWN-Y @ DUP CLICK-Y !  ZONE-AT ?DUP 0= IF 187 THEN ;
: FRAME    ( -- key | 0 ) 39773 FRAME-AFTER ;    \ 30 a second
: LOWER    ( c -- c ) DUP 65 91 WITHIN 32 AND + ;
: MEANING  ( c -- c ) \ keys as the letters of the buttons
  DUP 205 = OVER 209 = OR OVER 32 = OR IF DROP 110 EXIT THEN    \ Right PgDn space: n
  DUP 203 = OVER 201 = OR IF DROP 112 EXIT THEN                 \ Left PgUp: p
  DUP 13 = IF DROP 116 EXIT THEN  DUP 27 = IF DROP 113 EXIT THEN  LOWER ;   \ Enter: t, Esc: q
VARIABLE OLD-TAP
: MUTE     ( -- ) TAP @ OLD-TAP ! 0 TAP ! ;      \ what follows goes to the text screen only
: UNMUTE   ( -- ) OLD-TAP @ TAP ! ;
: .HEX     ( n -- ) BASE @ >R HEX U. R> BASE ! ;

\ --- the book: for each chapter its picture, demo, colour, names, what the demo does, and lines ---
CREATE BOOK 9 4 * ALLOT   VARIABLE #CH   0 #CH !
: TRYING   ( "line" -- ) 10 PARSE STR, ;
: CHAPTER  ( art demo colour "short| title" -- ) #CH @ IF END, THEN ALIGN
  HERE #CH @ 4 * BOOK + !  1 #CH +!  ROT , SWAP , ,  124 PARSE STR,  10 PARSE STR, ;
: REC      ( n -- a ) 4 * BOOK + @ ;
: SHORT$   ( n -- a u ) REC 12 + COUNT ;
: TITLE$   ( n -- a u ) REC 12 + 1 ITEM$ ;
: TRYING$  ( n -- a u ) REC 12 + 2 ITEM$ ;
: HUE      ( n -- c ) REC 8 + @ ;

\ --- text that wraps ---
VARIABLE PX0   VARIABLE PY   VARIABLE PC   VARIABLE P#   \ where, colour, letters
: BREAK-AT ( a u -- n ) \ how much of it goes on a line: up to a blank
  2DUP FITS DUP P# ! 2DUP = IF NIP NIP EXIT THEN NIP
  BEGIN 2DUP + C@ 32 = OVER 0= OR 0= WHILE 1- REPEAT NIP  ?DUP 0= IF P# @ THEN ;
: PARA     ( a u -- ) BEGIN DUP 0 > WHILE 2DUP BREAK-AT >R OVER R@ PX0 @ PY @ PC @ TEXT 18 PY +!
    R@ - SWAP R> + SWAP  DUP IF OVER C@ 32 = IF 1- SWAP 1+ SWAP THEN THEN REPEAT 2DROP ;
: WRAP     ( a u x y w c -- ) PC ! PW ! PY ! PX0 ! PARA ;

\ --- the sidebar ---
VARIABLE AT#                         \ the chapter shown; -1 the contents, -2 leave
VARIABLE WAS#   VARIABLE EY
: ENTRY    ( i -- ) DUP I# !  38 * 76 + EY !
  I# @ AT# @ = IF 8 EY @ 152 34 9 I# @ HUE C-SIDE 40 MIX RRECT  8 EY @ 9 + 3 16 1 I# @ HUE RRECT THEN
  8 EY @ 152 34 I# @ 49 + ZONE
  I# @ 18 EY @ 5 + 16 I# @ HUE ICON-TILE
  I# @ SHORT$ 52 EY @ 9 + I# @ AT# @ = IF C-WHITE ELSE C-PARA THEN TEXT ;
: SIDEBAR  ( -- ) 0 0 168 480 0 C-SIDE-T C-SIDE-B GRRECT
  S" forth-os" 16 16 C-DIM TEXT  S" Guide" 16 32 C-WHITE 32 TXT
  9 FOR 9 R@ - ENTRY NEXT
  I-HOME S" Home" 8 438 74 104 C-LINE BUTTON-I  I-LEAVE S" Leave" 86 438 74 120 C-LINE BUTTON-I ;
: SCREEN!  ( -- ) ON-BACK 0 #Z ! 0 BIR ! SIDEBAR  168 0 472 480 C-BG RECT ;

\ --- a chapter's text, made once into BODY, then shown from SCR on ---
: BODY-LINE ( a u -- )
  DUP 0= IF 2DROP 10 PY +! EXIT THEN
  OVER C@ 42 = IF 2 - SWAP 2 + SWAP 6 PY +! 0 PY @ C-TEXT 24 TXT 30 PY +! EXIT THEN    \ * a heading
  OVER C@ 32 = IF 0 PY @ 440 18 C-CARD RECT 8 PY @ 1+ C-TEAL MONO 18 PY +! EXIT THEN   \ code
  0 PY @ 440 C-PARA WRAP 6 PY +! ;
: RENDER   ( n -- ) ON-BODY  BODY 440000 C-BG FILLC
  S" Try it:" 0 0 C-GOLD TEXT  DUP TRYING$ 64 0 376 C-GOLD WRAP  6 PY +!
  REC 12 + 3 NTH BEGIN DUP C@ 255 = 0= WHILE DUP COUNT BODY-LINE SKIP REPEAT DROP
  PY @ 1000 MIN BODY-H !  ON-BACK  0 SCR ! 0 GOAL ! ;
: MOST     ( -- n ) BODY-H @ 190 - 0 MAX ;
: SCROLLED ( -- ) \ toward GOAL, a third of the way each frame; a finger drags it
  DRAG @ WAS @ AND DOWN-Y @ 226 > AND DOWN-Y @ 424 < AND DOWN-X @ 176 > AND IF
    GRAB @ DOWN-Y @ MY @ - + DUP GOAL ! SCR ! THEN
  GOAL @ 0 MAX MOST MIN GOAL !  SCR @ 0 MAX MOST MIN SCR !
  GOAL @ SCR @ - ?DUP IF DUP 3 / ?DUP IF NIP ELSE 0< IF -1 ELSE 1 THEN THEN SCR +! THEN ;
: BODY-NOW ( -- ) 190 FOR 190 R@ - DUP SCR @ + 1760 * BODY + SWAP 184 SWAP 230 + PX 440 CPY NEXT
  628 230 6 190 C-BG RECT  MOST IF 629 230 4 190 2 C-CARD RRECT
    629 SCR @ 150 * MOST / 230 + 4 40 2 C-DIM RRECT THEN ;

: GO       ( n dir -- ) SLIDE ! AT# ! ;
: COMMON   ( key -- key | 0 ) \ the keys of the sidebar
  DUP 49 58 WITHIN IF 49 - DUP AT# @ < IF -1 ELSE 1 THEN GO 0 EXIT THEN
  DUP 104 = IF DROP -1 -1 GO 0 EXIT THEN  DUP 120 = IF DROP -2 0 GO 0 EXIT THEN ;

\ --- a demo: a page of its own, words that are forgotten after it, and no error that leaves the guide ---
VARIABLE LEAVE-BY                    \ a key of the sidebar that ended a demo, for the page to do
VARIABLE KEY#
: DEMO-PAGE ( a u -- ) \ its title
  PAGE MUTE ." Try it: " 2DUP TYPE CR UNMUTE
  SCREEN!  AT# @ IX 14 26 AT# @ HUE ICON-TILE
  S" Try it" IX 52 + 12 C-GOLD TEXT  IX 52 + 30 C-WHITE 24 TXT
  I-BACK S" Back" IX 438 110 27 C-LINE BUTTON-I  #Z @ Z0 !  SLIDE @ 0= IF 1 SLIDE ! THEN ;
: SIDE-KEY? ( k -- f ) DUP 49 58 WITHIN OVER 104 = OR SWAP 120 = OR ;
: ASK      ( -- key ) FRAME MEANING DUP SIDE-KEY? IF DUP LEAVE-BY ! THEN ;
: DONE?    ( key -- f ) 113 = LEAVE-BY @ 0= 0= OR ;
: WAIT     ( -- ) BEGIN ASK DONE? UNTIL ;
: CLEAR    ( -- ) 168 IY 8 - 472 DH 16 + C-BG RECT  Z0 @ #Z ! ;    \ with the shadows
CREATE CON 24 72 * ALLOT   VARIABLE CON#   VARIABLE CON-X      \ what was printed: a ring of lines
: CON-LINE ( i -- a ) 24 MOD 72 * CON + ;
: CON-NL   ( -- ) 1 CON# +! 0 CON-X !  CON# @ CON-LINE 72 ERASE ;
: CON-CLEAR ( -- ) CON 24 72 * ERASE 0 CON# ! 0 CON-X ! ;
: CON-C    ( c -- ) DUP 10 = IF DROP CON-NL EXIT THEN  DUP 13 = IF DROP EXIT THEN
  DUP 8 = IF DROP CON-X @ 1- 0 MAX CON-X ! EXIT THEN
  CON-X @ 71 > IF CON-NL THEN  CON# @ CON-LINE CON-X @ + C!  1 CON-X +! ;
: -ZEROS   ( a u -- a u' ) BEGIN DUP IF 2DUP + 1- C@ 0= ELSE 0 THEN WHILE 1- REPEAT ;
: CON$     ( i -- a u ) CON-LINE 72 -ZEROS ;
: CON-FIRST ( -- i ) CON# @ 23 - 0 MAX ;
: CAPTURE  ( xt -- ) CON-CLEAR ['] CON-C TAP ! CATCH 0 TAP ! THROW ;
VARIABLE CBX   VARIABLE CBY   VARIABLE CBW   VARIABLE CBH   VARIABLE CN   VARIABLE CROW
: CON-BOX  ( x y w h -- ) \ the newest lines that fit
  CBH ! CBW ! CBY ! CBX !  CBX @ CBY @ CBW @ CBH @ 10 C-INK RRECT
  CBH @ 16 - 18 / CON# @ 1+ MIN 23 MIN CN !
  CN @ FOR  CN @ R@ - CROW !  CON# @ R@ 1- - CON$ CBW @ 16 - 8 / MIN
    OVER C@ 62 = IF C-TEAL ELSE C-PARA THEN >R  CBX @ 8 + CBY @ 8 + CROW @ 18 * +  R> MONO NEXT ;
: CON>TEXT ( -- ) MUTE CON# @ CON-FIRST - 1+ FOR CON# @ R@ 1- - CON$ TYPE CR NEXT UNMUTE ;
: SHOWN    ( a -- ) POS @ 80 MOD IF CR THEN ." > " COUNT TYPE CR ;
: RUN-TEXT ( a u -- ) ['] EVALUATE CATCH IF 2DROP 0 STATE ! ."  (that was an error)" THEN ;
: SCRIPT   ( a -- ) BEGIN DUP C@ 255 = 0= WHILE DUP SHOWN DUP COUNT RUN-TEXT SKIP REPEAT DROP ;
: HIDDEN   ( xt -- ) \ run it where the words of the guide cannot be seen
  LATEST @ >R  BELOW-GUIDE LATEST !  RENEW-FIND  CATCH  R> LATEST !  RENEW-FIND  THROW ;
: STOPPED  ( n -- ) >R  S" The demo stopped" DEMO-PAGE
  S" An error ended it, and was caught: error" IX IY 20 + C-PARA TEXT  R> N$ IX IY 44 + C-RED 32 TXT
  S" The guide goes on. q or Back goes back." IX IY 96 + C-DIM TEXT  WAIT ;
: TRY      ( xt -- )
  0 LEAVE-BY !  TAP @ >R  LATEST @ >R DP @ >R
  CATCH ?DUP IF 0 STATE ! 0 TAP ! ['] STOPPED CATCH IF DROP THEN THEN
  R> DP ! R> LATEST ! R> TAP !  RENEW-FIND  DECIMAL 0 ECHO ! ;

\ ====== the pictures of the chapters, drawn anew each frame inside their card ======
CREATE STEPS
| VM hex
| core.fth
| boot text
| init.fth
| nc.fth
END,
CREATE MEM-NAMES
| hdr
| core
| stack
| rstk
| vars
| tasks
| panels
END,
CREATE MEM-AT
| 0
| 40
| F0000
| 100000
| 108000
| 120000
| 200000
END,
HEX
CREATE SEGS  1E , 68 , 32 , 32 , 32 , 3C , 50 ,
CREATE SEG-C 7E889C , 4F8CFF , FFB547 , FF9F47 , 2EC4D6 , B07CFF , 3DDC84 ,
DECIMAL
VARIABLE BEAD   VARIABLE SEGX
: ART1     ( -- ) NOW @ 3 * 336 MOD BEAD !
  5 FOR 5 R@ - I# !  STEPS I# @ ITEM$  IX 16 + I# @ 84 * +  IY 14 +  76 30
    BEAD @ 42 + 84 / I# @ = IF C-BLUE C-WHITE ELSE C-LINE C-PARA THEN BOXT NEXT
  BEAD @ IX 54 + + IY 50 + 4 C-GOLD DISC
  S" memory, as offsets from the image base (PC)" IX 16 + IY 62 + C-DIM TEXT
  IX 16 + SEGX !  7 FOR 7 R@ - I# !
    SEGX @ IY 84 + I# @ 4 * SEGS + @ 2 - 26  I# @ NOW @ 20 / 7 MOD = IF C-WHITE ELSE I# @ 4 * SEG-C + @ THEN RECT
    MEM-NAMES I# @ ITEM$ SEGX @ 3 + IY 89 + C-INK TEXT
    MEM-AT I# @ ITEM$ SEGX @ IY 112 + I# @ 1 AND 14 * + C-DIM TEXT
    I# @ 4 * SEGS + @ SEGX +! NEXT ;
CREATE TOKS2
| 2
| 3
| +
| 4
| *
| .
END,
CREATE SAYS2
| A line of Forth runs word by word.
| 2 goes on the stack.
| 3 goes on top of it.
| + takes two and leaves 5.
| 4 goes on top.
| * takes two and leaves 20.
| . takes 20 and prints it.
END,
CREATE ST2   0 , 0 , 0 ,  1 , 2 , 0 ,  2 , 2 , 3 ,  1 , 5 , 0 ,  2 , 5 , 4 ,  1 , 20 , 0 ,  0 , 0 , 0 ,
VARIABLE K2   VARIABLE DROPY   VARIABLE TOPQ
: ART2     ( -- ) NOW @ 24 / 9 MOD 6 MIN K2 !
  6 FOR 6 R@ - I# !  TOKS2 I# @ ITEM$  IX 16 + I# @ 40 * +  IY 16 +
    I# @ 1+ K2 @ = IF C-GOLD C-INK ELSE I# @ K2 @ < IF C-LINE C-DIM ELSE C-BG C-TEXT THEN THEN CHIP NEXT
  SAYS2 K2 @ ITEM$ IX 16 + IY 56 + C-TEXT TEXT
  K2 @ 6 = IF S" prints" IX 16 + IY 90 + C-DIM TEXT  S" 20" IX 72 + IY 80 + C-GOLD 32 TXT THEN
  S" the stack" IX 300 + IY 16 + C-DIM TEXT
  0 DROPY !  K2 @ IF K2 @ 12 * ST2 + @  K2 @ 1- 12 * ST2 + @ > IF 26 NOW @ 24 MOD 4 * - 0 MAX DROPY ! THEN THEN
  K2 @ 12 * ST2 + @ SD !  SD @ FOR SD @ R@ - I# !
    K2 @ 12 * ST2 + I# @ 1+ 4 * + @ N$  IX 300 +  IY IH + 44 - I# @ 30 * -
    I# @ 1+ SD @ = DUP TOPQ ! IF DROPY @ - THEN  110 26  TOPQ @ IF C-GOLD C-INK ELSE C-LINE C-TEXT THEN BOXT NEXT ;
VARIABLE PH3
: ART3     ( -- ) NOW @ 90 / 1 AND PH3 !
  S" TWICE" IX 16 + IY 50 + 100 34 C-BLUE C-WHITE BOXT
  S" HELLO" IX 200 + IY 18 + 100 34 PH3 @ IF C-BG C-DIM ELSE C-LINE C-TEXT THEN BOXT
  S" HI" IX 200 + IY 82 + 100 34 PH3 @ IF C-VIOLET C-WHITE ELSE C-BG C-DIM THEN BOXT
  PH3 @ IF IX 116 + IY 67 + IX 196 + IY 99 + C-GOLD ARROW BEAD-ON
    S" ' HI ' HELLO REPLACE" IX 16 + IY 122 + C-GOLD TEXT  S" hi hi" IX 316 + IY 91 + C-TEXT TEXT
  ELSE IX 116 + IY 67 + IX 196 + IY 35 + C-GOLD ARROW BEAD-ON
    S" : TWICE HELLO HELLO ;" IX 16 + IY 122 + C-TEAL TEXT  S" hello hello" IX 316 + IY 27 + C-TEXT TEXT THEN ;
HEX
CREATE VGA16 000000 , 0000AA , 00AA00 , 00AAAA , AA0000 , AA00AA , AA5500 , AAAAAA ,
  555555 , 5555FF , 55FF55 , 55FFFF , FF5555 , FF55FF , FFFF55 , FFFFFF ,
DECIMAL
: ART4     ( -- )
  16 FOR 16 R@ - I# !  IX 16 + I# @ 25 * +  IY 14 +  22 22  I# @ 4 * VGA16 + @ RECT NEXT
  S" 16 colours; a cell is a letter and a colour" IX 16 + IY 42 + C-DIM TEXT
  IX 16 + IY 66 + 36 68 VGA16 4 + @ RECT
  65 GLYPH IY 68 + GY !  16 FOR DUP C@ IX 18 + GX !  8 FOR DUP 128 AND IF GX @ GY @ 4 4 C-GOLD RECT THEN
    2* 4 GX +! NEXT DROP  1+ 4 GY +! NEXT DROP
  S" AT moves, ATTR colours," IX 64 + IY 72 + C-PARA TEXT  S" PUT and TYPE write." IX 64 + IY 92 + C-PARA TEXT
  IX 350 + IY 96 + NOW @ 30 MOD 3 * 2 / 6 + C-TEAL C-CARD 256 NOW @ 30 MOD 8 * - 0 MAX MIX CIRCLE
  IX 350 + IY 96 + 8 C-TEAL DISC  S" a finger" IX 318 + IY 122 + C-DIM TEXT ;
CREATE CHAIN 2 , 3 , 9 , 10 , 16 , 23 ,
: IN-CHAIN ( j -- p | -1 ) -1 SWAP 6 FOR DUP R@ 1- 4 * CHAIN + @ = IF NIP R@ 1- SWAP THEN NEXT DROP ;
VARIABLE PX5   VARIABLE SEL5
: PANEL5   ( x sel -- ) SEL5 ! PX5 !  PX5 @ IY 12 + 96 108 6 C-NAVY RRECT
  6 FOR 6 R@ - I# !  PX5 @ 6 + IY 18 + I# @ 16 * + 84 14  I# @ SEL5 @ = IF C-TEAL ELSE C-NAVY2 THEN RECT
    PX5 @ 12 + IY 23 + I# @ 16 * +  I# @ 13 * 29 MOD 30 +  4 C-PARA RECT NEXT ;
: ART5     ( -- ) IX 16 + NOW @ 15 / 6 MOD PANEL5  IX 120 + 5 NOW @ 15 / 6 MOD - PANEL5
  24 FOR 24 R@ - I# !  IX 240 + I# @ 6 MOD 28 * +  IY 14 + I# @ 6 / 26 * +  22 22
    I# @ IN-CHAIN DUP 0< IF DROP C-BG ELSE NOW @ 10 / 8 MOD < IF C-GOLD ELSE C-LINE THEN THEN RECT NEXT
  S" two panels" IX 16 + IY 124 + C-DIM TEXT  S" FAT: a chain of clusters" IX 240 + IY 124 + C-DIM TEXT ;
CREATE PARTS6
| GPU
| Wi-Fi
| Bluetooth
| Camera
| Sound
| Mic
| Speech
| Sensors
| Cores
| Storage
END,
: ART6     ( -- ) 10 FOR 10 R@ - I# !  PARTS6 I# @ ITEM$  IX 16 + I# @ 5 MOD 84 * +  IY 16 + I# @ 5 / 50 * +  80 40
    I# @ NOW @ 12 / 10 MOD = IF C-GREEN C-INK ELSE C-LINE C-TEXT THEN BOXT NEXT
  S" every driver is Forth, loaded one by one" IX 16 + IY 122 + C-DIM TEXT ;
CREATE STAGES
| fetch
| HTML
| CSS
| layout
| paint
| tiles
END,
: ART7     ( -- ) 6 FOR 6 R@ - I# !  STAGES I# @ ITEM$  IX 16 + I# @ 70 * +  IY 14 +  62 24
    NOW @ 2* 420 MOD 35 + 70 / I# @ = IF C-BLUE C-WHITE ELSE C-LINE C-TEXT THEN BOXT NEXT
  NOW @ 2* 420 MOD IX 16 + +  IY 44 +  4 C-GOLD DISC
  IX 16 + IY 54 + 408 86 6 C-LINE RRECT    S" browser" IX 24 + IY 58 + C-DIM TEXT
  IX 30 + IY 76 + 380 62 6 C-FRAME1 RRECT  S" page" IX 38 + IY 80 + C-PARA TEXT
  IX 44 + IY 98 + 352 36 6 C-FRAME2 RRECT  S" box at EL0" IX 52 + IY 108 + C-TEXT TEXT
  IX 200 + IY 104 + 130 24 6 C-VIOLET C-GOLD PULSE 2 / MIX RRECT  S" script" IX 241 + IY 108 + C-WHITE TEXT ;
CREATE LANES
| main
| task 1
| task 2
END,
CREATE LANE-C  HEX 4F8CFF , 2EC4D6 , B07CFF , DECIMAL
VARIABLE LANE8   VARIABLE SLOTX
: ART8     ( -- ) 3 FOR 3 R@ - I# !  LANES I# @ ITEM$ IX 16 + IY 22 + I# @ 40 * + C-TEXT TEXT
    IX 90 + IY 16 + I# @ 40 * + 334 28 C-BG RECT NEXT
  IX 90 + IY 16 + 334 108 CLIP
  13 FOR 13 R@ - I# !  I# @ NOW @ 2* 30 / + 3 MOD LANE8 !  I# @ 30 * NOW @ 2* 30 MOD - IX 90 + + SLOTX !
    SLOTX @ IY 18 + LANE8 @ 40 * +  26 24  LANE8 @ 4 * LANE-C + @ RECT
    SLOTX @ 28 + IY 30 + LANE8 @ 40 * + 3 C-GOLD DISC NEXT
  IX 8 + IY 8 + IW 16 - IH 16 - CLIP
  S" PAUSE hands the turn on, round and round" IX 16 + IY 126 + C-DIM TEXT ;
\ the small demos draw with these too
VARIABLE SEED
: RANDOM   ( n -- 0..n-1 ) SEED @ 1103515245 * 12345 + DUP SEED ! 16 RSHIFT 32767 AND SWAP MOD ;
: DISTANCE ( dx dy -- d ) ABS SWAP ABS 2DUP MAX >R MIN 2 / R> + ;    \ roughly, and without a root
CREATE PAL64 256 ALLOT
CREATE KEYC  HEX 1D2B64 , 2EC4D6 , FFB547 , FF6B6B , B07CFF , 1D2B64 , DECIMAL
: PAL64!   ( -- ) 64 FOR 64 R@ - I# !
    I# @ 16 / 4 * KEYC + DUP 4 + @ SWAP @ I# @ 15 AND 16 * MIX  I# @ 4 * PAL64 + ! NEXT ;  PAL64!
VARIABLE RCX   VARIABLE RCY   VARIABLE AX   VARIABLE AY   VARIABLE ABW   VARIABLE ABH   VARIABLE AT0   VARIABLE BYY
: RIPPLE-AREA ( x y bw bh t -- ) \ rings of colour around RCX RCY, in blocks of 8 x 8
  AT0 ! ABH ! ABW ! AY ! AX !
  ABH @ FOR ABH @ R@ - BYY !  ABW @ FOR ABW @ R@ -
    DUP 8 * 4 + AX @ + RCX @ -  BYY @ 8 * 4 + AY @ + RCY @ -  DISTANCE 2 / AT0 @ - 63 AND 4 * PAL64 + @
    >R 8 * AX @ + BYY @ 8 * AY @ + 8 8 R> RECT NEXT NEXT ;
: BOB      ( -- n ) PULSE 16 / ;
: ART9     ( -- ) IX 80 + RCX ! IY 66 + RCY !  IX 16 + IY 16 + 16 13 NOW @ 2* RIPPLE-AREA
  IX 156 + IY 16 + 128 104 C-INK RECT  IX 220 + IY 76 + BOB - GLOW  97 C$ IX 216 + IY 68 + BOB - C-INK TEXT
  IX 296 + IY 16 + 128 104 C-INK RECT  NOW @ 15 / 100 MOD N$ IX 296 + 128 32 CENTRE IY 52 + C-GOLD 32 TXT
  S" Ripples" IX 16 + IY 124 + C-PARA TEXT  S" Catch" IX 156 + IY 124 + C-PARA TEXT
  S" Counter" IX 296 + IY 124 + C-PARA TEXT ;

\ ====== the demos ======
\ --- 1: this machine ---
: #WORDS   ( -- n ) 0 LATEST @ BEGIN ?DUP WHILE SWAP 1+ SWAP @ REPEAT ;
: #MINE    ( -- n ) 0 LATEST @ BEGIN DUP BELOW-GUIDE = OVER 0= OR 0= WHILE SWAP 1+ SWAP @ REPEAT DROP ;
: STAT     ( a u a2 u2 x y w -- ) \ a name and a value, in a card
  KW ! KY ! KX !  KX @ KY @ KW @ 62 CARD
  DUP 12 * KW @ 24 - > IF KX @ 12 + KY @ 34 + C-WHITE TEXT ELSE KX @ 12 + KY @ 30 + C-WHITE 24 TXT THEN
  KX @ 12 + KY @ 10 + C-DIM TEXT ;
: MACHINE-NOW ( -- ) S" This machine, now" DEMO-PAGE
  MUTE ." PLATFORM says           " PLATFORM TYPE CR ." HERE, the next word at  " HERE .HEX CR
  ." words in the dictionary " #WORDS . CR ." the newest six: " LATEST @ 6 FOR DUP .ID @ NEXT DROP CR UNMUTE
  S" PLATFORM says" PLATFORM IX IY IW STAT
  S" HERE, the next word at" HERE H$ IX IY 72 + 214 STAT
  S" read-only up to" SEALED @ ?DUP IF H$ ELSE S" nothing sealed" THEN IX 226 + IY 72 + 214 STAT
  S" words in the dictionary" #WORDS N$ IX IY 144 + 214 STAT
  IX 226 + IY 144 + 214 62 CARD  S" of them the guide's own" IX 238 + IY 154 + C-DIM TEXT
  IX 238 + IY 182 + 140 10 C-LINE RECT  IX 238 + IY 182 + #MINE 140 * #WORDS 1 MAX / 2 MAX 10 C-GOLD RECT
  #MINE N$ IX 386 + IY 179 + C-GOLD TEXT
  S" The newest six, on top: a program's words go there, and go when it ends." IX IY 218 + IW C-PARA WRAP
  IX IY 260 + IW 480 FLOW-AT  LATEST @ 6 FOR DUP NAME$ C-LINE C-TEXT FLOW @ NEXT DROP
  S" Numbers in hex are offsets from the image base." IX IY 330 + C-DIM TEXT  WAIT ;

\ --- 2: Forth, a word at a time, with the stack drawn ---
CREATE EXAMPLES
| 2 3 + 4 *
| : SQUARE DUP * ; 7 SQUARE .
| 1 2 3 ROT
| 65 EMIT 66 EMIT 67 EMIT
END,
CREATE EX-NAMES
| 2 3 + 4 *
| SQUARE
| ROT
| EMIT
END,
CREATE LINE$ 64 ALLOT   VARIABLE LINE#   VARIABLE TP   VARIABLE TOK0   VARIABLE RUNNING
VARIABLE STEP-AT   VARIABLE TYPING   VARIABLE GREW   VARIABLE D0   VARIABLE BEFORE
CREATE STK 64 ALLOT   VARIABLE #STK
: MARK-STACK ( -- ) SP@ D0 ! ;
: DEPTH#   ( -- n ) SP@ D0 @ SWAP - 4 / ;    \ how many since MARK-STACK
: SNAP     ( -- ) \ the top 16 into STK, the top last
  DEPTH# 16 MIN 0 MAX DUP #STK !  FOR STK R@ 1- 4 * + ! NEXT  #STK @ FOR #STK @ R@ - 4 * STK + @ NEXT ;
: CLEAR-STACK ( -- ) BEGIN DEPTH# 0 > WHILE DROP REPEAT  BEGIN DEPTH# 0< WHILE 0 REPEAT ;
: CH@      ( -- c ) LINE$ TP @ + C@ ;
: MORE?    ( -- f ) TP @ LINE# @ < ;
: SKIP-BL  ( -- ) BEGIN MORE? IF CH@ 33 < ELSE 0 THEN WHILE 1 TP +! REPEAT ;
: TO-BL    ( -- ) BEGIN MORE? IF CH@ 32 > ELSE 0 THEN WHILE 1 TP +! REPEAT ;
: TO-SEMI  ( -- ) BEGIN MORE? IF CH@ 59 = 0= ELSE 0 THEN WHILE 1 TP +! REPEAT  MORE? IF 1 TP +! THEN ;
: TOKEN    ( -- start u ) \ a word, or a definition from : to ;
  SKIP-BL TP @  MORE? IF CH@ 58 = IF TO-SEMI ELSE TO-BL THEN THEN  TP @ OVER - ;
: MIRROR-STACK ( -- ) MUTE CR ." stack: " #STK @ FOR #STK @ R@ - 4 * STK + @ . NEXT UNMUTE ;
: STEP     ( -- ) DEPTH# BEFORE !  TOKEN DUP 0= IF 2DROP 0 RUNNING ! EXIT THEN
  OVER TOK0 !  SWAP LINE$ + SWAP  CON-X @ IF CR ELSE MUTE CR UNMUTE THEN ." > " 2DUP TYPE SPACE  RUN-TEXT
  BEGIN DEPTH# 0< WHILE 0 REPEAT  DEPTH# BEFORE @ > GREW !  SNAP  NOW @ STEP-AT !  MIRROR-STACK ;
: START    ( -- ) 0 TP ! -1 TOK0 ! 1 RUNNING ! NOW @ STEP-AT ! CON-CLEAR ;
: EXAMPLE  ( n -- ) EXAMPLES SWAP ITEM$ 63 MIN DUP LINE# ! LINE$ SWAP MOVE START ;
: TYPE-KEY ( -- ) KEY# @ 27 = IF 0 TYPING ! EXIT THEN
  KEY# @ 13 = IF 0 TYPING ! START EXIT THEN
  KEY# @ 8 = IF LINE# @ 1- 0 MAX LINE# ! EXIT THEN
  KEY# @ 32 127 WITHIN LINE# @ 60 < AND IF KEY# @ LINE$ LINE# @ + C! 1 LINE# +! THEN ;
: FORTH-KEY ( -- ) KEY# @ 0= IF EXIT THEN  TYPING @ IF TYPE-KEY 0 KEY# ! EXIT THEN
  KEY# @ MEANING DUP SIDE-KEY? IF DUP LEAVE-BY ! THEN KEY# !
  KEY# @ 97 101 WITHIN IF CLEAR-STACK KEY# @ 97 - EXAMPLE THEN
  KEY# @ 121 = IF 1 TYPING ! 0 LINE# ! 0 RUNNING ! -1 TOK0 ! THEN ;
: DRAW-TOKENS ( -- ) TP @ >R  0 TP !
  BEGIN TOKEN DUP WHILE  OVER TOK0 @ = IF C-GOLD C-INK ELSE OVER TOK0 @ < IF C-LINE C-DIM ELSE C-CARD C-TEXT THEN THEN
    >R >R SWAP LINE$ + SWAP R> R> FLOW REPEAT 2DROP  R> TP ! ;
: DRAW-STK ( -- ) #STK @ 0= IF S" empty" IX 296 + IY 150 + C-LINE TEXT EXIT THEN
  #STK @ 7 MIN SD !  SD @ FOR SD @ R@ - I# !
    #STK @ SD @ - I# @ + 4 * STK + @ N$  IX 296 +  IY DH + 30 - I# @ 30 * -
    I# @ 1+ SD @ = DUP TOPQ ! IF GREW @ IF 30 NOW @ STEP-AT @ - 6 * - 0 MAX - THEN THEN
    144 26  TOPQ @ IF C-GOLD C-INK ELSE C-LINE C-TEXT THEN BOXT NEXT ;
: DRAW-FORTH ( -- ) CLEAR
  4 FOR 4 R@ - I# !  EX-NAMES I# @ ITEM$ IX I# @ 88 * + IY 84 97 I# @ + C-LINE BUTTON NEXT
  S" Type" IX 352 + IY 84 121 C-BLUE BUTTON
  TYPING @ IF S" Type Forth; Enter runs it, Esc stops." IX IY 42 + C-DIM TEXT
    IX IY 62 + IW 30 8 C-INK RRECT  LINE$ LINE# @ IX 8 + IY 69 + C-TEXT MONO
    NOW @ 16 AND IF IX 8 + LINE# @ 8 * + IY 69 + 8 16 C-GOLD RECT THEN
  ELSE S" a b c d: an example, y: your own line." IX IY 42 + C-DIM TEXT
    IX IY 62 + IW 480 FLOW-AT DRAW-TOKENS THEN
  IX IY 124 + 280 234 CON-BOX  S" the stack" IX 296 + IY 124 + C-DIM TEXT  DRAW-STK ;
: FORTH-NOW ( -- ) S" Forth, word by word" DEMO-PAGE
  0 0 0 0 0 0 0 0 MARK-STACK  0 RUNNING ! 0 TYPING ! 0 LINE# ! 0 #STK ! -1 TOK0 ! CON-CLEAR  ['] CON-C TAP !
  MUTE ." a b c d: an example, y: your own line" CR UNMUTE
  BEGIN DRAW-FORTH  RUNNING @ IF NOW @ STEP-AT @ - 15 > IF STEP THEN THEN
    FRAME KEY# ! FORTH-KEY  KEY# @ DONE? UNTIL
  CLEAR-STACK 2DROP 2DROP 2DROP 2DROP  0 TAP ! ;

\ --- 3: the live system ---
CREATE LIVE
| SOURCE-OF INCLUDED
| SOURCE-OF MEANING
END,
CREATE SWAPPED
| : HELLO ." hello " ;   : TWICE HELLO HELLO ;   TWICE
| : HI ." hi, swapped in place " ;   ' HI ' HELLO REPLACE   TWICE
| CHANGES
END,
: LIVE-RUN ( -- ) LIVE SCRIPT ;
: MAYBE    ( a u -- ) 2DUP HAS? IF EVALUATE ELSE 2DROP THEN ;
: SWAP-RUN ( -- ) \ compiled to machine code, TWICE would have HELLO in it, and keep it
  S" NATIVE-OFF" MAYBE  SWAPPED SCRIPT  ARROW? 0= IF S" NATIVE-ON" MAYBE THEN ;
: LIVE-NOW ( -- ) S" The source of every word" DEMO-PAGE
  ['] LIVE-RUN CAPTURE
  S" Swap a word >" IX 290 + 438 150 110 C-BLUE BUTTON  #Z @ Z0 !
  IX IY IW DH CON-BOX
  BEGIN ASK KEY# ! KEY# @ 110 = KEY# @ DONE? OR UNTIL  KEY# @ 110 = 0= IF EXIT THEN
  S" A word swapped in place" DEMO-PAGE  ['] SWAP-RUN CAPTURE
  S" TWICE" IX IY 34 + 100 34 C-BLUE C-WHITE BOXT
  S" HELLO" IX 160 + IY 4 + 100 34 C-CARD C-DIM BOXT  IX 166 + IY 21 + IX 254 + IY 21 + C-RED LINE
  S" HI" IX 160 + IY 64 + 100 34 C-VIOLET C-WHITE BOXT
  IX 100 + IY 51 + IX 156 + IY 80 + C-GOLD ARROW
  S" TWICE was compiled" IX 290 + IY 10 + C-PARA TEXT  S" before; now it says" IX 290 + IY 30 + C-PARA TEXT
  S" hi, as HELLO does." IX 290 + IY 50 + C-PARA TEXT
  IX IY 110 + IW DH 110 - CON-BOX  WAIT ;

\ --- 4: fingers, clicks and keys ---
CREATE RINGS 96 ALLOT   VARIABLE RING#   CREATE CAPS 8 ALLOT   VARIABLE #CAPS   VARIABLE TX4   VARIABLE TY4
: RING!    ( x y -- ) RING# @ 8 MOD 12 * RINGS + >R  R@ 4 + ! R@ !  NOW @ 1 MAX R> 8 + !  1 RING# +! ;
: DRAW-RINGS ( -- ) 8 FOR R@ 1- 12 * RINGS + >R
    R@ 8 + @ IF NOW @ R@ 8 + @ - DUP 40 < IF
      R@ @ R@ 4 + @ ROT DUP 3 * 4 + SWAP C-TEAL C-CARD ROT 6 * 256 SWAP - 0 MAX MIX CIRCLE
    ELSE DROP THEN THEN R> DROP NEXT ;
: TOUCHED  ( x y -- ) 2DUP TY4 ! TX4 ! RING!
  MUTE CR ." finger or click at x " TX4 @ . ." y " TY4 @ . UNMUTE ;
: PRESSED  ( c -- ) #CAPS @ 8 MOD CAPS + C! 1 #CAPS +!
  MUTE CR ." key " KEY# @ . KEY# @ 32 127 WITHIN IF 39 EMIT KEY# @ EMIT 39 EMIT THEN UNMUTE ;
: DRAW-TOUCH ( -- ) CLEAR  IX IY IW 280 CARD
  S" Tap or click anywhere in here, or press keys." IX 16 + IY 12 + C-DIM TEXT
  IX 4 + IY 4 + IW 8 - 272 CLIP  DRAW-RINGS  MBTN @ IF MX @ MY @ 12 C-GOLD DISC THEN  NO-CLIP
  TX4 @ IF S" x" IX IY 292 + C-DIM TEXT  TX4 @ N$ IX 14 + IY 288 + C-WHITE 24 TXT
    S" y" IX 90 + IY 292 + C-DIM TEXT  TY4 @ N$ IX 104 + IY 288 + C-WHITE 24 TXT THEN
  #CAPS @ 8 MIN SD !  SD @ FOR SD @ R@ - I# !
    #CAPS @ SD @ - I# @ + 8 MOD CAPS + C@ DUP 32 127 WITHIN IF C$ ELSE N$ THEN
    IX I# @ 50 * + IY 322 + 44 34 I# @ 1+ SD @ = IF C-GOLD C-INK ELSE C-LINE C-TEXT THEN BOXT NEXT ;
: SCREEN-NOW ( -- ) S" Fingers, clicks and keys" DEMO-PAGE
  RINGS 96 ERASE 0 RING# ! 0 #CAPS ! 0 TX4 ! 0 TY4 !
  MUTE ." Tap or click anywhere, or press keys" CR UNMUTE
  BEGIN DRAW-TOUCH FRAME KEY# !
    KEY# @ 187 = IF CLICK-X @ CLICK-Y @ TOUCHED 0 KEY# ! THEN
    KEY# @ IF KEY# @ MEANING DUP SIDE-KEY? IF DUP LEAVE-BY ! THEN DONE? 0= IF KEY# @ PRESSED THEN THEN
  KEY# @ IF KEY# @ MEANING DONE? ELSE 0 THEN UNTIL ;

\ --- 5: a file ---
VARIABLE SIZE
: FIRST-LINES ( a u n -- ) \ of a text
  >R BEGIN DUP 0 > R@ 0 > AND WHILE OVER C@ DUP 10 = IF 13 EMIT R> 1- >R THEN EMIT 1- SWAP 1+ SWAP REPEAT 2DROP R> DROP ;
: READ-ME  ( -- ) ." > S" 34 EMIT ."  /readme.txt" 34 EMIT ."  RESOLVE FETCH" CR
  S" /readme.txt" RESOLVE FETCH  DUP SIZE !  ." It has " DUP . ." bytes. Its first lines:" CR  15 FIRST-LINES ;
: FILES-NOW ( -- ) S" A file of the disk, read by fat.fth" DEMO-PAGE  ['] READ-ME CAPTURE
  IX IY IW 70 CARD  IX 16 + IY 12 + 36 46 C-TEXT RECT  IX 40 + IY 12 + 12 12 C-CARD RECT
  IX 22 + IY 30 + 24 2 C-DIM RECT  IX 22 + IY 38 + 24 2 C-DIM RECT  IX 22 + IY 46 + 16 2 C-DIM RECT
  S" /readme.txt" IX 70 + IY 12 + C-WHITE 24 TXT
  SIZE @ N$ IX 70 + IY 42 + C-GOLD TEXT  S"  bytes, found by RESOLVE, read by FETCH" +TXT
  IX IY 80 + IW 250 CON-BOX
  S" Nothing was written: WRITE and RM change the disk." IX IY 340 + C-DIM TEXT  WAIT ;

\ --- 6: drivers ---
CREATE DRIVERS \ a word that the driver defines, and what it is
| GPU-OPEN gpu.fth: Adreno 418
| SOUND-ON sound64.fth: speaker
| VOICE-ON voice.fth: microphone
| ACCEL sensors.fth: tilt, light
| BUZZ buzz.fth: vibration
| ON-CORE cores.fth: other cores
| LOAD-FILE files.fth: phone storage
| START-INSIDE inside.fth: EL0 boxes
| RUN-TASK tasks.fth: tasks
| SFX mix64.fth: game sounds
END,
: SPLIT    ( a u -- rest u' word u" ) \ at the first blank
  2DUP BEGIN DUP IF OVER C@ 32 = 0= ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT  ROT OVER - >R ROT R> ;
: .DRIVERS ( -- ) DRIVERS BEGIN DUP C@ 255 = 0= WHILE
    DUP COUNT SPLIT 2DUP HAS? IF ."   here     " ELSE ."   not here " THEN TYPE TYPE CR SKIP REPEAT DROP ;
VARIABLE DX6   VARIABLE DY6
: DRAW-DRIVERS ( -- ) CLEAR  10 FOR 10 R@ - I# !
    I# @ 2 MOD 226 * IX + DX6 !  I# @ 2 / 62 * IY + DY6 !  DX6 @ DY6 @ 214 54 TILE
    NOW @ STEP-AT @ - I# @ 4 * > IF
      DRIVERS I# @ ITEM$ SPLIT 2DUP HAS? >R  DX6 @ 14 + DY6 @ 8 + R@ IF C-TEAL ELSE C-DIM THEN TEXT
      1- SWAP 1+ SWAP DX6 @ 14 + DY6 @ 28 + C-PARA TEXT
      DX6 @ DY6 @ 8 + 4 38 R@ IF C-GREEN ELSE C-LINE THEN RECT
      R> IF S" here" C-GREEN ELSE S" not here" C-DIM THEN >R  2DUP 16 WIDTH$ DX6 @ 206 + SWAP -  DY6 @ 8 +  R> TEXT
    ELSE S" looking..." DX6 @ 14 + DY6 @ 18 + C-LINE TEXT THEN NEXT
  S" Only names were looked up: nothing was turned on." IX IY 318 + C-DIM TEXT ;
: DRIVERS-NOW ( -- ) S" Which drivers are here" DEMO-PAGE
  MUTE .DRIVERS ."   Only names were looked up: nothing was turned on." CR UNMUTE
  NOW @ STEP-AT !  BEGIN DRAW-DRIVERS ASK DONE? UNTIL ;

\ --- 7: the browser ---
CREATE WEB-SCRIPT
| INCLUDE /web/html.fth
| S" /web/start.htm" RESOLVE FETCH PARSE
| S" h1" SELECT EACH .TEXT CR
| S" a" SELECT EACH .HREF
END,
: WEB-RUN  ( -- ) WEB-SCRIPT ['] SCRIPT HIDDEN ;
: MARK?    ( a u c1 c2 -- f ) \ a line > S" c1c2 ...
  >R >R 7 < IF DROP R> R> 2DROP 0 EXIT THEN  DUP C@ 62 = SWAP 5 + DUP C@ R> = SWAP 1+ C@ R> = AND AND ;
VARIABLE MODE7   VARIABLE H1-AT   VARIABLE LINKS-AT
: PARTS    ( -- ) \ the lines that the h1 and the links printed
  -1 H1-AT ! -1 LINKS-AT ! 0 MODE7 !
  CON# @ CON-FIRST - 1+ FOR CON# @ R@ 1- - I# !
    I# @ CON$ 104 49 MARK? IF 1 MODE7 ! ELSE I# @ CON$ 97 34 MARK? IF 2 MODE7 ! ELSE
    I# @ CON$ DUP 0= IF 2DROP ELSE DROP C@ 62 = 0= IF
      MODE7 @ 1 = IF I# @ H1-AT ! 0 MODE7 ! THEN
      MODE7 @ 2 = LINKS-AT @ 0< AND IF I# @ LINKS-AT ! THEN THEN THEN THEN THEN NEXT ;
: WORDS-OF ( a u -- ) BEGIN DUP 0 > WHILE OVER C@ 33 < IF 1- SWAP 1+ SWAP ELSE
    SPLIT C-LINK-BG C-LINK FLOW THEN REPEAT 2DROP ;
: LINKS    ( -- ) LINKS-AT @ 0< IF EXIT THEN
  CON# @ LINKS-AT @ - 1+ FOR CON# @ R@ 1- - CON$  DUP IF OVER C@ 62 = IF 2DROP ELSE WORDS-OF THEN ELSE 2DROP THEN NEXT ;
: DRAW-WEB ( -- ) CLEAR  IX IY IW 200 CARD
  IX 18 + IY 16 + 5 C-RED DISC  IX 34 + IY 16 + 5 C-GOLD DISC  IX 50 + IY 16 + 5 C-GREEN DISC
  IX 66 + IY 6 + IW 76 - 20 6 C-INK RRECT  S" /web/start.htm" IX 76 + IY 8 + C-DIM TEXT
  IX 8 + IY 32 + IW 16 - 160 C-WHITE RECT
  H1-AT @ 0< 0= IF H1-AT @ CON$ 24 MIN IX 20 + IY 42 + C-INK 32 TXT THEN
  IX 20 + IY 92 + IW 40 - IY 160 + FLOW-AT LINKS
  IX IY 210 + IW DH 210 - CON-BOX ;
: WEB-NOW  ( -- ) S" The browser's HTML parser" DEMO-PAGE
  0 WD ! S" web" FOUND 0= IF S" This disk has no /web: the phone and web-os have it." IX IY 20 + C-PARA TEXT
    MUTE ." This disk has no /web: the phone and web-os have it." CR UNMUTE  WAIT EXIT THEN
  IX IY IW 60 CARD  S" Parsing /web/start.htm ..." IX 16 + IY 22 + C-TEXT TEXT  SLIDE @ IF SLIDE-IN ELSE SHOW THEN 0 PACE
  ['] WEB-RUN CAPTURE  32 MODE640  PARTS      \ html.fth's memory lies over our pictures: all anew
  S" The browser's HTML parser" DEMO-PAGE  0 SLIDE ! CON>TEXT  DRAW-WEB  WAIT ;

\ --- 8: design patterns ---
VARIABLE FOUND#   VARIABLE BIGGEST   VARIABLE TURNS   VARIABLE JOB   VARIABLE CHECKED   VARIABLE CORE-OK   VARIABLE ENDED
: PRIME?   ( n -- f ) 2 BEGIN 2DUP DUP * < 0= WHILE 2DUP MOD 0= IF 2DROP 0 EXIT THEN 1+ REPEAT 2DROP -1 ;
: PRIMES   ( -- ) \ the task: PAUSE after each number
  2 BEGIN DUP CHECKED ! DUP PRIME? IF 1 FOUND# +! DUP BIGGEST ! THEN 1+ PAUSE DUP 20000 > UNTIL DROP ;
: .PRIMES  ( -- ) MUTE CR ." the task found " FOUND# @ . ." primes, the newest " BIGGEST @ .
  ." ; the guide had " TURNS @ . ." turns" UNMUTE ;
: CORE-WRITE ( -- ) ['] DUP @ ['] DUP ! ;    \ the same value back: nothing changes, even where nothing guards it
: NUMBER-AT ( n a u x -- ) \ a name, and a number below it
  >R R@ IY 226 + C-DIM TEXT  N$ R> IY 248 + C-WHITE 24 TXT ;
: DRAW-TASK ( -- ) CLEAR
  IX IY IW 64 CARD  S" > ' DUP @ ' DUP !    the same value back" IX 16 + IY 10 + C-TEAL TEXT
  CORE-OK @ IF S" Refused: the core is read-only here." C-GREEN ELSE S" Nothing stopped it: no guard here." C-GOLD THEN
  >R IX 16 + IY 36 + R> TEXT
  IX IY 76 + IW 130 CARD  S" guide" IX 16 + IY 98 + C-TEXT TEXT  S" primes" IX 16 + IY 134 + C-TEXT TEXT
  IX 90 + IY 92 + 334 28 C-BG RECT  IX 90 + IY 128 + 334 28 C-BG RECT
  ENDED @ 0= IF IX 90 + IY 90 + 334 70 CLIP
    12 FOR 12 R@ - I# !  I# @ NOW @ 4 * 30 / + 1 AND LANE8 !
      I# @ 30 * NOW @ 4 * 30 MOD - IX 90 + +  IY 92 + LANE8 @ 36 * +  26 28  LANE8 @ IF C-TEAL ELSE C-BLUE THEN RECT NEXT
    NO-CLIP THEN
  S" each PAUSE hands the turn to the other" IX 16 + IY 170 + C-DIM TEXT
  IX IY 216 + IW 100 CARD
  FOUND# @ S" primes found" IX 16 + NUMBER-AT  BIGGEST @ S" the newest" IX 160 + NUMBER-AT
  TURNS @ S" guide's turns" IX 300 + NUMBER-AT
  IX 16 + IY 290 + 408 8 C-LINE RECT  IX 16 + IY 290 + CHECKED @ 408 * 20000 / 408 MIN 8 C-GOLD RECT
  ENDED @ IF S" The task is over. A key meanwhile stops it." C-GOLD ELSE S" A key stops the task (ASK-STOP)." C-DIM THEN
  >R IX IY 330 + R> TEXT ;
: MEANWHILE ( -- ) \ the guide's turn: it shows, and a key stops the task
  1 TURNS +!  TURNS @ 127 AND 0= IF DRAW-TASK 0 FRAME-AFTER IF JOB @ ASK-STOP THEN THEN ;
: PATTERNS-NOW ( -- ) S" The read-only core, and a task" DEMO-PAGE
  ['] CORE-WRITE CATCH CORE-OK !
  MUTE ." > ' DUP @ ' DUP !      into the core, the same value back" CR
  CORE-OK @ IF ."   Refused, and the error was caught: the core is read-only here."
  ELSE ."   Nothing stopped it: this machine does not guard its core." THEN CR
  ." > ' PRIMES S" 34 EMIT ."  primes" 34 EMIT ."  RUN-TASK" CR UNMUTE
  0 TURNS !  0 FOUND# !  0 BIGGEST !  0 JOB !  0 CHECKED !  0 ENDED !
  DRAW-TASK SLIDE @ IF SLIDE-IN THEN
  ['] MEANWHILE 'MEANWHILE !       \ web-os: the task runs to its end on top of us
  ['] PRIMES S" primes" RUN-TASK JOB !  MUTE CR .TASKS UNMUTE
  BEGIN JOB @ TASK? WHILE MEANWHILE PAUSE REPEAT  0 'MEANWHILE !  1 ENDED !  .PRIMES
  MUTE CR ." The task is over. A key meanwhile would have stopped it (ASK-STOP)." UNMUTE
  BEGIN DRAW-TASK ASK DONE? UNTIL ;

\ --- 9: small demos ---
: RIPPLES  ( -- ) \ rings of colour out of a point that a tap moves, until a key
  S" Ripples" DEMO-PAGE  IX 220 + RCX ! IY 176 + RCY !
  MUTE ." Ripples: a tap moves the middle, a key ends them" CR UNMUTE
  BEGIN IX IY 55 44 NOW @ 2* RIPPLE-AREA  FRAME DUP 187 = IF DROP CLICK-X @ RCX ! CLICK-Y @ RCY ! 0 THEN UNTIL ;
VARIABLE STAR-X   VARIABLE STAR-Y   VARIABLE STAR-KEY   VARIABLE CAUGHT   VARIABLE ROUND   VARIABLE T0
: NEW-STAR ( -- ) IW 80 - RANDOM IX 40 + + STAR-X !  DH 80 - RANDOM IY 40 + + STAR-Y !  26 RANDOM 97 + STAR-KEY !
  MUTE CR ." star at x " STAR-X @ . ." y " STAR-Y @ . ." key " STAR-KEY @ EMIT UNMUTE ;
: SKY      ( -- ) IX IY IW DH 12 C-INK RRECT  24 FOR R@ 97 * 440 MOD IX + R@ 61 * 358 MOD IY + 2 2 C-DIM RECT NEXT ;
: DRAW-STAR ( -- ) SKY  STAR-X @ STAR-Y @ BOB - GLOW  STAR-KEY @ C$ STAR-X @ 4 - STAR-Y @ 8 - BOB - C-INK TEXT
  S" caught " IX 14 + IY 10 + C-DIM TEXT  CAUGHT @ N$ +TXT  S"  of " +TXT  ROUND @ N$ +TXT ;
: HIT?     ( k -- f ) DUP 187 = IF DROP CLICK-X @ STAR-X @ - ABS 30 < CLICK-Y @ STAR-Y @ - ABS 30 < AND
  ELSE STAR-KEY @ = THEN ;
: CATCH-STAR ( -- ) S" Catch the star: tap it, or its letter" DEMO-PAGE
  0 CAUGHT ! 0 ROUND ! NOW @ T0 ! NEW-STAR
  BEGIN DRAW-STAR FRAME KEY# !
    KEY# @ 27 = IF 10 ROUND ! ELSE KEY# @ IF KEY# @ HIT? IF 1 CAUGHT +! THEN
      1 ROUND +! ROUND @ 10 < IF NEW-STAR THEN THEN THEN
  ROUND @ 9 > UNTIL
  NOW @ T0 @ - 30 / T0 !
  MUTE CR ." You caught " CAUGHT @ . ." of 10 in about " T0 @ . ." seconds." UNMUTE
  SKY  CAUGHT @ N$ IX IW 64 CENTRE IY 60 + C-GOLD 64 TXT
  S" of 10 caught" IX 172 + IY 136 + C-TEXT TEXT
  S" in about " IX 140 + IY 160 + C-DIM TEXT  T0 @ N$ +TXT  S"  seconds" +TXT
  S" q or Back goes back" IX 144 + IY 300 + C-DIM TEXT
  BEGIN FRAME DUP 27 = SWAP 113 = OR UNTIL ;
VARIABLE COUNT#   VARIABLE SEEN#
: DRAW-COUNT ( -- ) SKY
  COUNT# @ N$ IX IW 64 CENTRE IY 90 + C-GOLD 64 TXT
  S" taps and keys" IX 168 + IY 170 + C-DIM TEXT
  COUNT# @ 20 MIN ?DUP IF FOR R@ 1- 21 * IX 20 + + IY 230 + 8 C-TEAL DISC NEXT THEN
  S" q or Back ends it" IX 152 + IY 300 + C-DIM TEXT
  MUTE CR ." taps and keys: " COUNT# @ . UNMUTE ;
: COUNTER  ( -- ) \ each tap or key counts
  S" A counter" DEMO-PAGE  0 COUNT# ! -1 SEEN# !
  BEGIN COUNT# @ SEEN# @ = 0= IF DRAW-COUNT COUNT# @ SEEN# ! THEN FRAME KEY# !
    KEY# @ DUP 27 = SWAP 113 = OR IF 1 ELSE KEY# @ IF 1 COUNT# +! THEN 0 THEN UNTIL ;
CREATE DEMO-NAMES
| Ripples
| Catch
| Counter
END,
CREATE DEMO-SAYS
| rings of colour
| ten stars
| taps and keys
END,
CREATE DKEYS 114 , 115 , 99 ,
VARIABLE DK#
: DRAW-DEMOS ( -- ) CLEAR
  3 FOR 3 R@ - I# !  I# @ 148 * IX + BX !
    BX @ IY 140 220 CARD  BX @ IY 140 220 I# @ 4 * DKEYS + @ ZONE
    BX @ 8 + IY 8 + 124 100 C-INK RECT
    DEMO-NAMES I# @ ITEM$ BX @ 12 + IY 120 + C-WHITE 24 TXT
    DEMO-SAYS I# @ ITEM$ BX @ 12 + IY 154 + C-DIM TEXT
    I# @ 4 * DKEYS + @ C$ BX @ 12 + IY 186 + C-GOLD TEXT  S"  key, or tap" +TXT NEXT
  IX 70 + RCX ! IY 56 + RCY !  IX 10 + IY 10 + 15 12 NOW @ 2* RIPPLE-AREA
  IX 218 + IY 58 + BOB - GLOW
  NOW @ 15 / 100 MOD N$ IX 304 + 124 32 CENTRE IY 42 + C-GOLD 32 TXT
  S" r, s or c, or tap a card. q goes back." IX IY 240 + C-DIM TEXT ;
: DEMOS-PAGE ( -- ) S" Small demos" DEMO-PAGE
  MUTE ." r ripples, s catch the star, c a counter, q back" CR UNMUTE ;
: DEMOS-BACK ( -- ) DEMOS-PAGE -1 SLIDE ! ;
: DEMOS-NOW ( -- ) DEMOS-PAGE
  BEGIN DRAW-DEMOS ASK DK# !
    DK# @ 114 = IF RIPPLES DEMOS-BACK THEN  DK# @ 115 = IF CATCH-STAR DEMOS-BACK THEN
    DK# @ 99 = IF COUNTER DEMOS-BACK THEN
  DK# @ DONE? UNTIL ;

\ ====== the text ======
' ART1 ' MACHINE-NOW C-BLUE CHAPTER What it is| What this is, how it boots
TRYING Shows this machine: its name, HERE, its words.
| * One small system, four machines
| A Nexus 5X phone, started from RAM: nothing is flashed. A PC and an ARM board in QEMU. A web page or Node, where the CPU is JavaScript. A Kindle port is beginning. Everything from the boot loader up is in this repository.
| * How one image boots
| vm/<cpu>.hex is the boot loader and a virtual machine of 24 opcodes, written as hex with the assembly in comments. It has no drivers at all.
| forth/core.fth is the dictionary, compiler and interpreter, the same everywhere. tools/cross.js puts it and a boot text into one image.
| At start the core compiles the boot text: CODE words, the language, console, screen, keys, disk. Then sys/init.fth on the disk loads the rest, and the commander.
| * Memory
| The bar above is the PC, as offsets from the image base; DESIGN.md has the phone's. Below each stack is a missing page: a runaway stack is an error, not a crash.
' ART2 ' FORTH-NOW C-VIOLET CHAPTER Forth| Forth in two minutes
TRYING Runs a line word by word, with the stack drawn.
| * The stack
| Numbers go on a stack. Words take theirs from it and leave their results there.
|   2 3 + .        2 and 3 go on, + adds: 5
|   7 DUP * .      DUP copies the top: 49
| SWAP OVER DROP ROT move things; @ and ! read and write memory. HEX and DECIMAL say how numbers are read and printed.
| * Words
| Everything is a word in the dictionary, + and . as much as the commander. A line is read word by word: a word that is found runs, anything else has to be a number.
|   : SQUARE ( n -- n*n ) DUP * ;   7 SQUARE .
| A colon makes a new word, a semicolon ends it. ( ... ) is a comment: by custom what the word takes and leaves. IF ELSE THEN, BEGIN UNTIL, BEGIN WHILE REPEAT and n FOR .. NEXT are control.
| * Compiled
| A word is a list of cells: a number below 64 is an opcode of the VM, any other a word to call. After NATIVE-ON, stitch.fth pastes ready pieces of machine code together, 10 to 50 times as fast.
' ART3 ' LIVE-NOW C-TEAL CHAPTER Live system| The live system
TRYING Shows the source of words, then swaps one in place.
| * The prompt is always there
| On the phone a line typed over USB runs whenever the running program asks for input: a game can be looked at and changed while it plays. No program may take the serial line for its own keys. Ctrl-C stops any program.
| * The source of every word (source.fth)
|   SOURCE-OF X           its text, comments, file
|   CHANGES               what was typed or replaced
|   PUT-BACK X            writes X into its file
|   ' NEW ' OLD REPLACE   OLD does what NEW does
| REPLACE works for all callers of OLD at once, also for those compiled already.
| * So the way to work is
| Try a word at the prompt, look at what it did, change it in place, then PUT-BACK and fetch the file into git. A restart throws away state somebody may be using: boot again only when the boot system changed.
' ART4 ' SCREEN-NOW C-GOLD CHAPTER Touch & text| Screen, text and touch
TRYING Draws where your finger, click or key lands.
| * One text screen everywhere
| Programs write to an 80 x 25 text screen in memory, a letter and a colour for each cell, as on a PC: AT moves, ATTR is the colour, PUT and TYPE write, PAGE clears. VGA shows it on the PC, glass.fth on the phone, the page in web-os.
| * Pixels
| sys/vga.fth gives every machine the same picture of 640 x 480 in memory: 32 MODE640, then a cell 00rrggbb for each pixel at LFB. PACE keeps the time and on the phone sends the picture to the panel. This guide draws everything so: boxes, round corners, smoothed letters.
| * Fingers and keys
| touch.fth reads the touch chip. In a picture sys/mouse.fth makes a finger, or the mouse of the PC or the web page, into MX MY MBTN. keys.fth draws a keyboard on the glass; the volume keys show it.
| * Tiles
| The browser can paint a page into tiles on the GPU (web/tiles.fth): scrolling and zooming then only move tiles painted once.
' ART5 ' FILES-NOW C-GREEN CHAPTER Files| Commander, files, RAM disk
TRYING Reads /readme.txt with the words of fat.fth.
| * The commander (disk/sys/nc.fth)
| Two panels, as Norton Commander had. Enter, or a second tap, opens a file: a .fth file runs and its words are forgotten when it ends, anything else is shown. F5 copies, F6 moves, F10 gives the REPL.
|   INCLUDE x.fth   runs a file and keeps its words
|   WRITE a.txt hi  makes a file; RM, CP, MV
| * Files
| fat.fth reads and writes FAT16 and FAT32 with long names; the boot image holds just what reads a disk. The PC has disk.img, the phone a FAT disk of 64 MB in memory, web-os one in the page's memory.
| The phone's own storage is read with emmc.fth and ext4.fth, and never written.
| * Editing
| There is no text editor: words are changed at the prompt with SOURCE-OF, REPLACE and PUT-BACK.
' ART6 ' DRIVERS-NOW C-RED CHAPTER Drivers| Drivers on the phone
TRYING Looks up a word of each driver: is it here?
| * Every driver is Forth
| Written from the source of Linux, Mesa and others. Display, touch, buttons and the USB serial line are in the boot image; the others load one by one, and one that fails is left out (parts.fth, SAFE-MODE.md).
|   GPU       Adreno 418: triangles, textures, depth
|   Wi-Fi     WPA2, then DHCP, DNS and TCP
|   Sound     speaker, mixer, microphone, vibration
|   Camera    both cameras, live on the screen
|   Sensors   tilt, compass, pressure, light
|   Cores     the four small cores run Forth jobs
|   Storage   eMMC, ext4 and FAT, read only
| Firmware comes from the phone's own Android partitions. Stock voltages and clocks; nothing is ever flashed.
' ART7 ' WEB-NOW C-BLUE CHAPTER Web browser| The web browser
TRYING Parses /web/start.htm and draws what it found.
| * A line of stages (BROWSER.md)
| Each stage leaves plain data in memory: fetch over TCP, TLS 1.3, HTTP and gzip; the HTML parser makes nodes; CSS gives styles; layout places boxes; paint makes a list, then pixels or GPU tiles. Pictures: PNG, JPEG, GIF, WebP, SVG.
| * Scripts (JS.md)
| JavaScript is compiled to Forth: a function becomes a colon definition without a name, which the stitcher turns into machine code like any word. Pages use the DOM, canvas and WebGL, whose shaders are compiled too.
| * The page in a box (ISOLATION.md)
| A script can run in a box at EL0 with a page table of its own, so that a bug in a compiler hurts only the box: the frames in the picture above.
' ART8 ' PATTERNS-NOW C-VIOLET CHAPTER Patterns| Design patterns
TRYING A write into the core, then a task beside the guide.
| * One read-only core, and copies of your own
| SEAL makes all up to HERE read-only: a write there is an error that names the address, and nothing changes. A box (inside.fth) shares the pages of the one it was copied from until it writes to one.
| * Tasks that take turns (tasks.fth)
| The turn goes on only in PAUSE, so between two PAUSEs nobody needs a lock. KEY and the network say PAUSE. Other cores get words through ON-CORE and EVERYWHERE.
|   ' JOB S" name" RUN-TASK   .TASKS   STOP-TASK
| * Words swapped in place
| REPLACE changes a running program; houses of words (reside.fth) keep Wi-Fi and the browser loaded between programs.
| * No assembler, no C
| Machine code is hex with the assembly in comments. test/*.js run each part in QEMU or Node and play the hardware they lack; canvas, WebGL and pictures are compared with what Chrome draws.
' ART9 ' DEMOS-NOW C-TEAL CHAPTER Demos| Small demos
TRYING Ripples, catching stars, and a counter.
| * Three small programs
| Ripples: rings of colour from a point; a tap moves it. Catch: ten stars, tap each or press its letter. Counter: counts taps and keys.
| They use the words of this file only: RECT, DISC, TEXT and FRAME. So they run the same on the phone, the PC and in web-os. On the phone SOURCE-OF RIPPLES over USB shows one while the guide runs.
| * More, from the commander
| paint.fth, mandel.fth, teapot.fth, orbs.fth, the games, and on the phone the beer, the compass, Doom and Quake.
END,

\ ====== the contents and the pages ======
: DRAW-HOME ( -- ) SCREEN!  S" A guide to forth-os" IX 16 C-WHITE 32 TXT
  S" Nine chapters, each with a demo that runs here." IX 56 C-DIM TEXT
  9 FOR 9 R@ - I# !  I# @ 3 MOD 152 * IX + BX !  I# @ 3 / 112 * 88 + BY !
    BX @ BY @ 136 100 CARD  BX @ BY @ 136 100 I# @ 49 + ZONE
    I# @ BX @ 16 + BY @ 14 + 24 I# @ HUE ICON-TILE
    I# @ 1+ N$ BX @ 112 + BY @ 16 + C-DIM TEXT
    I# @ SHORT$ BX @ 16 + BY @ 66 + C-WHITE TEXT NEXT
  S" Tap a card or press 1-9; n and p turn pages." IX 432 C-DIM TEXT ;
: HOME-MIRROR ( -- ) PAGE MUTE ." GUIDE to forth-os" CR 9 FOR 9 R@ - DUP 1+ . TITLE$ TYPE CR NEXT UNMUTE ;
: HOME     ( -- ) AT# @ WAS# !  DRAW-HOME HOME-MIRROR
  BEGIN FRAME MEANING ?DUP IF COMMON ?DUP IF
      DUP 110 = OVER 116 = OR IF 0 1 GO THEN  113 = IF -2 0 GO THEN THEN THEN
  AT# @ WAS# @ = 0= UNTIL ;
: HEADLINE ( a u x y -- ) \ a title: 32 high if it fits, else 24
  >R >R 2DUP 32 WIDTH$ 640 16 - R@ - > IF R> R> 4 + C-WHITE 24 TXT ELSE R> R> C-WHITE 32 TXT THEN ;
: DRAW-CHAPTER ( -- ) SCREEN!
  AT# @ IX 12 32 AT# @ HUE ICON-TILE
  S" Chapter " IX 64 + 12 AT# @ HUE TEXT  AT# @ 1+ N$ +TXT  S"  of 9" +TXT
  AT# @ TITLE$ IX 64 + 30 HEADLINE  IX IY IW IH CARD
  I-PREV S" Prev" IX 438 100 112 C-LINE BUTTON-I  I-TRY S" Try it" IX 110 + 438 220 116 C-BLUE BUTTON-I
  1 BIR !  I-NEXT S" Next" IX 340 + 438 100 110 C-LINE BUTTON-I  0 BIR ! ;
: ART-NOW  ( -- ) IX 8 + IY 8 + IW 16 - IH 16 - CLIP  IX IY IW IH 12 C-CARD-T C-CARD GRRECT
  AT# @ REC @ EXECUTE  NO-CLIP ;
: CHAPTER-MIRROR ( -- ) PAGE MUTE ." GUIDE  " AT# @ 1+ . ." of 9 : " AT# @ TITLE$ TYPE CR
  ." Try it: " AT# @ TRYING$ TYPE CR UNMUTE ;
: DEMO     ( -- ) AT# @ REC 4 + @ TRY  LEAVE-BY @ ?DUP IF COMMON DROP THEN
  AT# @ WAS# @ = IF AT# @ RENDER DRAW-CHAPTER CHAPTER-MIRROR -1 SLIDE ! THEN ;
: PAGE-KEY ( key -- ) COMMON ?DUP 0= IF EXIT THEN
  DUP 110 = IF AT# @ 1+ DUP 9 = IF DROP -1 -1 ELSE 1 THEN GO THEN
  DUP 112 = IF AT# @ 1- -1 GO THEN
  DUP 113 = IF -1 -1 GO THEN
  DUP 116 = IF DEMO THEN
  DUP 200 = IF -54 GOAL +! THEN  208 = IF 54 GOAL +! THEN ;
: CHAPTER-PAGE ( -- ) AT# @ WAS# !  AT# @ RENDER DRAW-CHAPTER CHAPTER-MIRROR  ART-NOW BODY-NOW
  BEGIN ART-NOW SCROLLED BODY-NOW  FRAME MEANING ?DUP IF PAGE-KEY THEN  AT# @ WAS# @ = 0= UNTIL ;
: GUIDE-APP ( -- ) NEED-VGA  1 25 20 49 S" BackPrevTry Next" PAD  32 MODE640  MOUSE-ON  METRICS
  320 MX ! 240 MY ! 0 MBTN ! 0 WAS !  -1 AT# ! 0 SLIDE !  ON-BACK
  BEGIN AT# @ 0< IF HOME ELSE CHAPTER-PAGE THEN  AT# @ -2 = UNTIL  MOUSE-OFF ;
: GUIDE    ( -- ) PIT SEED !  ['] GUIDE-APP SHOWING ;
GUIDE
