INCLUDE /sys/vga.fth
VARIABLE MX   VARIABLE MY   VARIABLE MBTN   VARIABLE CHR       \ for mouse.fth
: KEY-EVENT ( event -- ) \ a scancode, or 256 + a character
  ?DUP IF DUP 256 < IF SCAN ELSE 255 AND THEN ?DUP IF CHR ! THEN THEN ;
INCLUDE /sys/mouse.fth
\ --- from disk/guide.fth: pixels, boxes, round things, letters ---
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
VARIABLE CX0   VARIABLE CY0   VARIABLE RAD   VARIABLE OUT2   VARIABLE IN2C   VARIABLE DDY   VARIABLE COLR
: COVER    ( d2 -- a ) OUT2 @ SWAP - 256 * OUT2 @ IN2C @ - / 0 MAX 256 MIN ;
: DISC     ( cx cy r c -- )
  COLR ! 1 MAX RAD ! CY0 ! CX0 !  RAD @ 2* 1+ DUP * OUT2 !  RAD @ 2* 1- DUP * IN2C !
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
  GR @ 2* 1+ DUP * OUT2 !  GR @ 2* 1- 0 MAX DUP * IN2C !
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
VARIABLE TC   VARIABLE TX   VARIABLE TY   VARIABLE SC   VARIABLE GLW   VARIABLE GH
VARIABLE GX   VARIABLE GY   VARIABLE CHG   VARIABLE SI   VARIABLE SJ   VARIABLE SFX   VARIABLE SFY
: GLYPH    ( c -- a ) 32 * FNT + ;
: CHAR1    ( c -- ) GLYPH TY @ GY !
  16 FOR DUP C@ TX @ GX !  8 FOR DUP 128 AND IF TC @ GX @ GY @ PLOT THEN 2* 1 GX +! NEXT DROP  1+ 1 GY +! NEXT DROP
  8 TX +! ;
: BIT      ( i j -- 0 | 256 ) OVER 8 U< OVER 16 U< AND IF CHG @ + C@ 128 ROT RSHIFT AND IF 256 ELSE 0 THEN ELSE 2DROP 0 THEN ;
: SPLIT8   ( n -- i f ) 256 + DUP 8 RSHIFT 1- SWAP 255 AND ;
: ROWMIX   ( j -- n ) >R SI @ R@ BIT 256 SFX @ - *  SI @ 1+ R> BIT SFX @ * + ;
: INK@     ( x y -- a ) \ how much of that pixel of the letter is ink
  2* 1+ 2048 * GH @ / 128 - SPLIT8 SFY ! SJ !   2* 1+ 1024 * GLW @ / 128 - SPLIT8 SFX ! SI !
  SJ @ ROWMIX 256 SFY @ - *  SJ @ 1+ ROWMIX SFY @ * +  16 RSHIFT  128 - SC @ * 16 / 128 + 0 MAX 256 MIN ;
: CHARS    ( c -- ) GLYPH CHG !
  GH @ FOR GH @ R@ - GY !  GLW @ FOR GLW @ R@ - GX !
    GX @ GY @ INK@ ?DUP IF TC @ SWAP GX @ TX @ + GY @ TY @ + BLEND THEN NEXT NEXT  GLW @ TX +! ;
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
  DUP SC ! DUP GH ! 2 / GLW !  TC ! TY ! TX !  +TXT ;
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

\ --- the look: dark, neon, a grid and stars behind ---
HEX
070A14 CONSTANT N-BG     0D1530 CONSTANT N-BG2    13213D CONSTANT N-GRID   2EE6FF CONSTANT N-CYAN
FF3366 CONSTANT N-RED    B07CFF CONSTANT N-VIOLET 3DFFB0 CONSTANT N-GREEN  FFD166 CONSTANT N-GOLD
0C1428 CONSTANT N-PANEL  8FA3C8 CONSTANT N-DIM    E9F4FF CONSTANT N-TEXT
DECIMAL
HEX D2C000 CONSTANT MID DECIMAL                  \ 640 x 480: BACK with what the panels say; each frame starts from it
CREATE SINES  0 , 25 , 50 , 74 , 98 , 121 , 142 , 162 , 181 , 198 , 213 , 226 , 237 , 245 , 251 , 255 ,
  256 , 255 , 251 , 245 , 237 , 226 , 213 , 198 , 181 , 162 , 142 , 121 , 98 , 74 , 50 , 25 ,
  0 , -25 , -50 , -74 , -98 , -121 , -142 , -162 , -181 , -198 , -213 , -226 , -237 , -245 , -251 , -255 ,
  -256 , -255 , -251 , -245 , -237 , -226 , -213 , -198 , -181 , -162 , -142 , -121 , -98 , -74 , -50 , -25 ,
: SIN      ( i -- s ) 63 AND 4 * SINES + @ ;      \ a turn is 64, 256 is 1
: COS      ( i -- s ) 16 + SIN ;
: ON-MID   ( -- ) MID CANVAS ! 640 PITCH ! 640 CW ! 480 CH ! NO-CLIP ;
: ON-LFB   ( -- ) LFB @ CANVAS ! 640 PITCH ! 640 CW ! 480 CH ! NO-CLIP ;
: SKIP$    ( a u n -- a' u' ) >R SWAP R@ + SWAP R> - ;
VARIABLE SEED2   12345 SEED2 !
: RND      ( n -- 0..n-1 ) SEED2 @ 1103515245 * 12345 + DUP SEED2 ! 16 RSHIFT 32767 AND SWAP MOD ;

\ filled discs from rows, fast; a glow is some of them, each with a little more of the colour
VARIABLE FCX   VARIABLE FCY   VARIABLE FR   VARIABLE FR2   VARIABLE FXX   VARIABLE FDY2
: FROW     ( y -- ) SPY !  FCX @ FXX @ -  FCX @ FXX @ + 1+  SPAN1 ;
: FDISC    ( cx cy r c -- ) SPC ! 0 MAX DUP FR ! DUP * FR2 ! FCY ! FCX !  0 FXX !
  FR @ 1+ FOR R@ 1- DUP DUP * FDY2 !
    BEGIN FXX @ 1+ DUP * FDY2 @ + FR2 @ > 0= WHILE 1 FXX +! REPEAT
    DUP FCY @ + FROW  ?DUP IF FCY @ SWAP - FROW THEN NEXT ;
VARIABLE RGX   VARIABLE RGY   VARIABLE RGR   VARIABLE RGC
: RING     ( cx cy r c thick -- ) >R RGC ! RGR ! RGY ! RGX !
  R> FOR RGX @ RGY @ RGR @ R@ 2* + RGC @ CIRCLE NEXT ;

\ the backdrop, once, into BACK: a gradient, a grid that fades upward, stars
: GRADIENT ( -- ) 480 FOR 480 R@ - >R  0 R@ PX 640  N-BG2 N-BG R> 256 * 480 / MIX  FILLC NEXT ;
: GRID     ( -- ) 15 FOR 0 R@ 32 * 640 1  N-GRID N-BG R@ 17 * MIX RECT NEXT
  20 FOR R@ 32 * 0 1 480 N-GRID N-BG 90 MIX RECT NEXT ;
: STARS    ( -- ) 7 SEED2 !  120 FOR  N-TEXT N-BG 30 RND 20 + MIX  640 RND 480 RND PLOT NEXT ;
VARIABLE BX   VARIABLE BY   VARIABLE BW   VARIABLE BH   VARIABLE BC
: BRACKETS ( x y w h c -- ) BC ! BH ! BW ! BY ! BX !
  BX @ BY @ 14 2 BC @ RECT  BX @ BY @ 2 14 BC @ RECT
  BX @ BW @ + 14 - BY @ 14 2 BC @ RECT  BX @ BW @ + 2 - BY @ 2 14 BC @ RECT
  BX @ BY @ BH @ + 2 - 14 2 BC @ RECT  BX @ BY @ BH @ + 14 - 2 14 BC @ RECT
  BX @ BW @ + 14 - BY @ BH @ + 2 - 14 2 BC @ RECT  BX @ BW @ + 2 - BY @ BH @ + 14 - 2 14 BC @ RECT ;
VARIABLE PNX   VARIABLE PNY   VARIABLE PNW   VARIABLE PNH   VARIABLE PNC
: PANEL    ( x y w h c -- ) PNC ! PNH ! PNW ! PNY ! PNX !
  210 ALPHA ! PNX @ PNY @ PNW @ PNH @ 8 N-PANEL RRECT 256 ALPHA !
  PNX @ PNY @ PNW @ PNH @ PNC @ BRACKETS ;
VARIABLE GTA   VARIABLE GTU   VARIABLE GTX   VARIABLE GTY   VARIABLE GTC   VARIABLE GTS
: GLOW-TXT ( a u x y c sc -- ) \ a soft light around it, then the letters
  GTS ! GTC ! GTY ! GTX ! GTU ! GTA !
  GTA @ GTU @ GTX @ 1- GTY @ 1+ GTC @ N-BG 80 MIX GTS @ TXT
  GTA @ GTU @ GTX @ 1+ GTY @ 1+ GTC @ N-BG 80 MIX GTS @ TXT
  GTA @ GTU @ GTX @ GTY @ GTC @ GTS @ TXT ;
: CTR-TXT  ( a u x w y c sc -- ) \ in the middle of x .. x+w
  GTS ! GTC ! GTY !  GTS @ CENTRE GTY @ GTC @ GTS @ TXT ;
: HUD      ( -- ) \ rings and ticks around the core
  170 236 116 N-CYAN N-BG 50 MIX CIRCLE  170 236 138 N-CYAN N-BG 30 MIX CIRCLE
  32 FOR R@ 2* DUP COS 127 * 256 / 170 + SWAP SIN 127 * 256 / 236 + 2 2 N-CYAN N-BG 90 MIX RECT NEXT ;
: BUILD-BACK ( -- ) ON-BACK GRADIENT GRID STARS HUD
  S" CORE//ASSIST" 16 10 N-CYAN 24 GLOW-TXT  S" voice  >  claude  >  forth" 18 40 N-DIM 12 TXT
  332 56 292 84 N-CYAN N-BG 150 MIX PANEL     S" TRANSCRIPT" 346 60 N-CYAN 12 TXT
  332 148 292 140 N-VIOLET N-BG 150 MIX PANEL S" CORE LOG" 346 152 N-VIOLET 12 TXT
  332 296 292 124 N-GREEN N-BG 150 MIX PANEL  S" RESPONSE" 346 300 N-GREEN 12 TXT ;

\ --- text in a box: word by word, a new line where the next would not fit ---
VARIABLE WX0   VARIABLE WXX   VARIABLE WY   VARIABLE WW   VARIABLE WC   VARIABLE WSC   VARIABLE WLH
VARIABLE WBOT  VARIABLE WN    VARIABLE WA
: WLEN     ( a u -- n ) \ up to and with the first blank
  SWAP >R 0 BEGIN 2DUP > WHILE R@ OVER + C@ 32 = IF 1+ NIP R> DROP EXIT THEN 1+ REPEAT NIP R> DROP ;
: WRAP     ( a u x y w c sc lh bottom -- y' ) WBOT ! WLH ! WSC ! WC ! WW ! WY ! DUP WX0 ! WXX !
  BEGIN DUP 0 > WY @ WLH @ + WBOT @ < AND WHILE
    OVER WA !  2DUP WLEN WN !  WA @ WN @ WSC @ WIDTH$         ( a u px )
    WXX @ OVER + WX0 @ WW @ + >  WXX @ WX0 @ > AND IF WX0 @ WXX ! WLH @ WY +! THEN
    WY @ WLH @ + WBOT @ < IF WA @ WN @ WXX @ WY @ WC @ WSC @ TXT THEN  WXX +!
    WN @ SKIP$ REPEAT 2DROP WY @ WLH @ + ;
VARIABLE NBX   VARIABLE NBY   VARIABLE NBW   VARIABLE NBH   VARIABLE NBC
: NBUTTON  ( a u x y w h c -- ) NBC ! NBH ! NBW ! NBY ! NBX !
  NBX @ 1- NBY @ 1- NBW @ 2 + NBH @ 2 + 7 NBC @ N-BG 170 MIX RRECT
  NBX @ 1+ NBY @ 1+ NBW @ 2 - NBH @ 2 - 6 N-PANEL RRECT
  NBX @ NBW @ NBY @ NBH @ 16 - 2 / + NBC @ 16 CTR-TXT ;

\ --- the core, each frame, over MID ---
170 CONSTANT OX   236 CONSTANT OY
VARIABLE OC   VARIABLE ORR   VARIABLE LEVEL
: SWING    ( amp speed -- n ) NOW @ * 8 / SIN * 256 / ;
: HALO     ( -- ) 6 FOR OX OY ORR @ R@ 6 * + OC @ N-BG 7 R@ - 18 * MIX FDISC NEXT ;
: SPHERE   ( -- ) 6 FOR OX 6 R@ - ORR @ * 24 / -  OY 6 R@ - ORR @ * 24 / -  ORR @ R@ * 6 /
  N-TEXT OC @ 6 R@ - 36 * MIX FDISC NEXT ;
VARIABLE DNN   VARIABLE DRR   VARIABLE DSP   VARIABLE DSZ   VARIABLE DCC
: DOT-RING ( n r speed size c -- ) DCC ! DSZ ! DSP ! DRR ! DUP DNN !
  FOR R@ 64 * DNN @ / NOW @ DSP @ * 8 / +  DUP COS DRR @ * 256 / OX +  SWAP SIN DRR @ * 256 / OY +
    DSZ @ DCC @ FDISC NEXT ;
: RIPPLES  ( -- ) 3 FOR NOW @ 2* R@ 20 * + 60 MOD DUP >R ORR @ + 8 +  OX OY ROT  OC @ N-BG 240 R> 4 * - MIX  2 RING NEXT ;
: ORB      ( -- ) DOING @
  DUP 1 = IF DROP N-RED OC !  LEVEL @ 40 * 9000 / 40 MIN 50 + ORR !  HALO SPHERE
    OX OY ORR @ 34 + 4 8 SWING + N-RED 3 RING
    NOW @ 8 AND IF S" MIC ON" 146 118 N-RED TEXT THEN  LEVEL @ 3 * 4 / LEVEL ! EXIT THEN
  DUP 2 = OVER 3 = OR IF DROP N-VIOLET OC !  3 16 SWING 48 + ORR !  HALO SPHERE
    6 ORR @ 28 + 24 4 N-GOLD DOT-RING  10 ORR @ 46 + -12 2 N-VIOLET DOT-RING EXIT THEN
  4 = IF N-GREEN OC !  2 12 SWING 52 + ORR !  HALO SPHERE RIPPLES EXIT THEN
  N-CYAN OC !  5 4 SWING 54 + ORR !  HALO SPHERE  16 ORR @ 26 + 3 2 N-CYAN N-BG 150 MIX DOT-RING ;
VARIABLE WAS   VARIABLE TPX   VARIABLE TPY   VARIABLE TAPPED   VARIABLE WANT   VARIABLE CANCEL   VARIABLE LEAVING
VARIABLE HTX   VARIABLE HTY   VARIABLE HTW   VARIABLE HTH
: EVENTS   ( -- ) 8 FOR INPUT? 0= IF R> DROP EXIT THEN  CHR @ IF R> DROP EXIT THEN NEXT ;
: POLLED   ( -- ) EVENTS
  MBTN @ IF WAS @ 0= IF -1 WAS ! MX @ TPX ! MY @ TPY ! THEN EXIT THEN
  WAS @ IF 0 WAS ! -1 TAPPED ! THEN ;
: HIT?     ( x y w h -- f ) HTH ! HTW ! HTY ! HTX !  TPX @ HTX @ - HTW @ U<  TPY @ HTY @ - HTH @ U< AND ;
: ORB-HIT? ( -- f ) TPX @ OX - DUP *  TPY @ OY - DUP * +  10000 < ;
