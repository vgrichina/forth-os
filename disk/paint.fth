\ paint.fth: FORTH PAINT, a 640x480, 256 colour paint program with a mouse.
\ Left button paints in the first colour, right button in the second. Keys:
\  D draw  L line  B box  O oval  F fill  A airbrush  P pick  G grab brush
\  T text  / symmetry  M magnify  C colour cycling  U undo  K clear  S save
\  R read a picture  [ ] brush size  Tab brush in its own or the first colour
\  1-6 less or more red, green, blue in the first colour   Esc quit
\ Box and Oval again: filled or outline. Grab cuts a brush out of the picture;
\ the second colour is see-through in it, and the right button also erases.
\ Without a mouse: arrows move, Space is the left button. Magnified, the
\ arrows scroll. Pictures are 8 bit BMP files. Needs QEMU's standard VGA.
\ The machine code is in sys/paicode.fth. Written by Claude in the box.
INCLUDE /sys/vga.fth
INCLUDE /sys/paicode.fth
HEX
\ --- memory ---
C00000 CONSTANT CANVAS           \ 568x464 is used
C50000 CONSTANT BEFORE           \ the picture as it was, for undo
CA0000 CONSTANT BRUSH
CF0000 CONSTANT SPARE
D40000 CONSTANT FILEBUF
DC0000 CONSTANT SEEDS            \ places still to fill
E44000 CONSTANT PB
E45000 CONSTANT UNDER            \ what the pointer covers
DECIMAL
568 CONSTANT PW   464 CONSTANT PH   128 CONSTANT MAXB
: BYTES, ( n -- ) FOR PARSE-NAME NUMBER DROP C, NEXT ;

: AT-LFB  ( x y -- a ) 640 * + LFB @ + ;

\ --- colours: 16 as in text mode, 16 greys, 14 ramps of 16 ---
CREATE PAL 768 ALLOT
CREATE BASE16 48 BYTES,
  0 0 0  0 0 42  0 42 0  0 42 42  42 0 0  42 0 42  42 21 0  42 42 42
  21 21 21  21 21 63  21 63 21  21 63 63  63 21 21  63 21 63  63 63 21  63 63 63
CREATE HUES 42 BYTES,
  58 8 6  60 28 4  52 32 18  60 52 6  36 54 8  8 48 12  6 46 34
  8 48 56  14 34 60  10 16 56  28 14 56  42 14 58  58 12 48  58 18 30
VARIABLE RAMP   VARIABLE TURNS   VARIABLE CYCLING
: SHADE   ( base shade -- n )
  DUP 10 < IF 2 + * 11 / ELSE 9 - OVER 63 SWAP - * 7 / + 63 MIN THEN ;
: MAKE-PALETTE
  BASE16 PAL 48 MOVE
  16 FOR R@ 1- 4 * 2 + PAL 48 + R@ 1- 3 * + 3 FOR 2DUP C! 1+ NEXT 2DROP NEXT
  224 FOR R@ 1- 3 FOR ( n )
      DUP 4 RSHIFT 3 * R@ 1- + HUES + C@  OVER 15 AND SHADE
      OVER 32 + 3 * R@ 1- + PAL + C!
  NEXT DROP NEXT ;
: DAC!    ( from to -- ) DAC 3 * PAL + 3 FOR COUNT DAC, NEXT DROP ;
: SHOW-PALETTE 256 FOR R@ 1- DUP DAC! NEXT ;
: TURN-RAMP
  16 FOR RAMP @ R@ 1- TURNS @ + 15 AND +  RAMP @ R@ 1- + DAC! NEXT ;

\ --- state ---
VARIABLE FG VARIABLE BG VARIABLE INK VARIABLE TOOL
VARIABLE SIZE VARIABLE BRW VARIABLE BRH VARIABLE CUSTOM VARIABLE CLEAR-COLOUR
VARIABLE SOLIDB VARIABLE SOLIDO VARIABLE SYM
VARIABLE ZOOMED VARIABLE VX VARIABLE VY      \ magnified?, its corner
VARIABLE MX VARIABLE MY VARIABLE CX VARIABLE CY
VARIABLE SX VARIABLE SY VARIABLE LX VARIABLE LY
VARIABLE DX0 VARIABLE DY0 VARIABLE DX1 VARIABLE DY1  \ changed area
VARIABLE DOWN VARIABLE LASTB VARIABLE MBTN VARIABLE CHR VARIABLE CHANGED
VARIABLE SEED  PIT 1+ SEED !
: PICK2   ( ... n -- x ) 4 * SP@ + @ ;      \ 0 is the top
: RANDOM  ( n -- 0..n-1 )
  SEED @ 1103515245 * 12345 + DUP SEED ! 16 RSHIFT SWAP U/MOD DROP ;
: Z       ( -- n ) ZOOMED @ IF 4 ELSE 1 THEN ;
: ON      ( x y -- a ) 640 * + CANVAS + ;

\ --- changed area, and getting it to the screen ---
: UNCHANGED PW DX0 ! PH DY0 ! 0 DX1 ! 0 DY1 ! ;
: TOUCH   ( x y w h -- )
  >R >R  DUP DY0 @ MIN DY0 !  OVER DX0 @ MIN DX0 !
  SWAP R> + DX1 @ MAX DX1 !  R> + DY1 @ MAX DY1 ! ;
: ALL     0 0 PW PH TOUCH ;
VARIABLE RX VARIABLE RY VARIABLE RW VARIABLE RH
: FLUSH
  DX0 @ VX @ MAX RX !  DX1 @ VX @ PW Z / + MIN RX @ - RW !
  DY0 @ VY @ MAX RY !  DY1 @ VY @ PH Z / + MIN RY @ - RH !
  RW @ 0 > RH @ 0 > AND IF
    RX @ RY @ ON  RX @ VX @ - Z * RY @ VY @ - Z * 16 + AT-LFB  RW @ RH @
    ZOOMED @ IF BLT4 ELSE BLT THEN THEN ;
: RESTORE \ put back the changed area as it was before
  DX1 @ DX0 @ - DUP 0 > IF
    DX0 @ DY0 @ ON DUP CANVAS - BEFORE + SWAP ROT DY1 @ DY0 @ - BLT ELSE DROP THEN ;
: KEEP-UNDO CANVAS BEFORE 74240 CPY 1 CHANGED ! ;
: UNDO    CANVAS SPARE 74240 CPY  BEFORE CANVAS 74240 CPY  SPARE BEFORE 74240 CPY ALL ;

\ --- painting ---
VARIABLE PX VARIABLE PY VARIABLE PBW VARIABLE PBH VARIABLE PSRC
: STAMP   ( x y -- ) \ the brush, with its middle here
  BRH @ 2 / - PY !  BRW @ 2 / - PX !  BRW @ PBW ! BRH @ PBH !  BRUSH PSRC !
  PX @ 0< IF PX @ PBW +! PSRC @ PX @ - PSRC ! 0 PX ! THEN
  PY @ 0< IF PY @ PBH +! PY @ 640 * NEGATE PSRC +! 0 PY ! THEN
  PBW @ PW PX @ - MIN PBW !  PBH @ PH PY @ - MIN PBH !
  PBW @ 0 > PBH @ 0 > AND IF
    PSRC @ PB !  PX @ PY @ ON PB 4 + !  PBW @ PB 8 + !  PBH @ PB 12 + !
    CLEAR-COLOUR @ PB 16 + !  INK @ PB 20 + !  PB MASK
    PX @ PY @ PBW @ PBH @ TOUCH THEN ;
: MX'     ( x -- x ) PW 1- SWAP - ;
: MY'     ( y -- y ) PH 1- SWAP - ;
: PLOT    ( x y -- )
  SYM @ IF 2DUP SWAP MX' SWAP STAMP  2DUP MY' STAMP  2DUP MY' SWAP MX' SWAP STAMP THEN
  STAMP ;
: BAR     ( x y w h -- ) \ filled, cut off at the edges
  RH ! RW ! RY ! RX !
  RX @ 0< IF RX @ RW +! 0 RX ! THEN  RY @ 0< IF RY @ RH +! 0 RY ! THEN
  RW @ PW RX @ - MIN RW !  RH @ PH RY @ - MIN RH !
  RW @ 0 > RH @ 0 > AND IF
    RX @ RY @ ON RW @ RH @ INK @ 0< IF FG @ ELSE INK @ THEN BOXF
    RX @ RY @ RW @ RH @ TOUCH THEN ;
VARIABLE BX VARIABLE BY VARIABLE BW VARIABLE BH
: BARS    ( x y w h -- ) BH ! BW ! BY ! BX !
  BX @ BY @ BW @ BH @ BAR
  SYM @ IF PW BX @ - BW @ -  BY @ BW @ BH @ BAR
    BX @ PH BY @ - BH @ - BW @ BH @ BAR
    PW BX @ - BW @ - PH BY @ - BH @ - BW @ BH @ BAR THEN ;
VARIABLE X1 VARIABLE Y1 VARIABLE ADX VARIABLE ADY VARIABLE SGX VARIABLE SGY VARIABLE ERR
VARIABLE X0 VARIABLE Y0
: SGN     ( n -- -1|1 ) 0< IF -1 ELSE 1 THEN ;
: NEXT-INK \ colour cycling paints through the ramp
  CYCLING @ TOOL @ 0= AND INK @ 15 > AND IF
    INK @ 240 AND INK @ 1+ 15 AND OR INK ! THEN ;
: LINE-TO ( x0 y0 x1 y1 -- ) \ without its first point
  Y1 ! X1 ! Y0 ! X0 !
  X1 @ X0 @ - DUP ABS ADX ! SGN SGX !  Y1 @ Y0 @ - DUP ABS NEGATE ADY ! SGN SGY !
  ADX @ ADY @ + ERR !
  BEGIN X0 @ X1 @ = Y0 @ Y1 @ = AND 0= WHILE
    ERR @ 2*
    DUP ADY @ < 0= IF ADY @ ERR +! SGX @ X0 +! THEN
        ADX @ > 0= IF ADX @ ERR +! SGY @ Y0 +! THEN
    X0 @ Y0 @ PLOT  NEXT-INK
  REPEAT ;
: STROKE  ( x0 y0 x1 y1 -- ) >R >R 2DUP PLOT R> R> LINE-TO ;


\ --- shapes ---
: ISQRT   ( n -- r ) 20000 BEGIN 2DUP / OVER + 2 / 2DUP > WHILE NIP REPEAT DROP NIP ;
: ACROSS  ( d a b -- w ) \ half width at d from the middle of an oval
  >R SWAP DUP * R@ DUP * SWAP - 0 MAX 1024 * ISQRT * R> 32 * DUP 2 / >R SWAP R> + SWAP / ;
VARIABLE OA VARIABLE OB
: PLOT4   ( x y -- )
  2DUP SY @ + SWAP SX @ + SWAP PLOT  2DUP SY @ SWAP - SWAP SX @ + SWAP PLOT
  2DUP SY @ + SWAP SX @ SWAP - SWAP PLOT  SY @ SWAP - SWAP SX @ SWAP - SWAP PLOT ;
: OVAL    \ its middle is where the button went down
  CX @ SX @ - ABS OA !  CY @ SY @ - ABS OB !
  OA @ 0= OB @ 0= OR IF SX @ OA @ - SY @ OB @ - SX @ OA @ + SY @ OB @ + STROKE EXIT THEN
  SOLIDO @ IF
    OB @ 1+ FOR R@ 1- DUP OA @ OB @ ACROSS ( y w )
      SX @ OVER - 2 PICK2 SY @ + 2 PICK2 2* 1+ 1 BARS
      OVER IF SX @ OVER - 2 PICK2 SY @ SWAP - 2 PICK2 2* 1+ 1 BARS THEN 2DROP NEXT
  ELSE
    OB @ 1+ FOR R@ 1- DUP OA @ OB @ ACROSS SWAP PLOT4 NEXT
    OA @ 1+ FOR R@ 1- DUP OB @ OA @ ACROSS PLOT4 NEXT
  THEN ;
: CORNERS ( -- x y w h ) \ of the rectangle being dragged
  SX @ CX @ MIN SY @ CY @ MIN SX @ CX @ - ABS 1+ SY @ CY @ - ABS 1+ ;
: BOX     SOLIDB @ IF CORNERS BARS ELSE
    SX @ SY @ CX @ SY @ STROKE  CX @ SY @ CX @ CY @ STROKE
    CX @ CY @ SX @ CY @ STROKE  SX @ CY @ SX @ SY @ STROKE THEN ;
: FRAME   \ dotted, to show what will be grabbed
  CORNERS RH ! RW ! RY ! RX !  RX @ RY @ RW @ RH @ TOUCH
  RW @ FOR R@ 4 AND IF 15 ELSE 0 THEN DUP RX @ R@ 1- + RY @ ON C!
    RX @ R@ 1- + RY @ RH @ + 1- ON C! NEXT
  RH @ FOR R@ 4 AND IF 15 ELSE 0 THEN DUP RX @ RY @ R@ 1- + ON C!
    RX @ RW @ + 1- RY @ R@ 1- + ON C! NEXT ;
VARIABLE SP VARIABLE OLDC VARIABLE FILLC VARIABLE P VARIABLE PEND VARIABLE FY
: SEED,   ( x y -- ) SP @ 4 + ! SP @ ! 8 SP +! ;
: SEED-ROW ( x n y -- ) \ one seed for each run of the old colour
  DUP 0 PH WITHIN 0= IF 2DROP DROP EXIT THEN  FY !
  OVER + PEND ! P !
  BEGIN P @ PEND @ < WHILE
    P @ FY @ ON PEND @ P @ - OLDC @ RUN<> P +!
    P @ PEND @ < IF P @ FY @ SEED,
      P @ FY @ ON PEND @ P @ - OLDC @ RUN= P +! THEN
  REPEAT ;
: FLOOD   ( x y -- )
  INK @ 0< IF FG @ ELSE INK @ THEN FILLC !  2DUP ON C@ OLDC !
  OLDC @ FILLC @ = IF 2DROP EXIT THEN
  SEEDS SP !  SEED,
  BEGIN SP @ SEEDS > WHILE
    0 STALE !  -8 SP +!  SP @ @ SP @ 4 + @ ( x y )
    2DUP ON C@ OLDC @ = IF
      2DUP ON 2 PICK2 1+ OLDC @ RUN< 1- ROT SWAP - SWAP ( left y )
      2DUP ON PW 3 PICK2 - OLDC @ RUN= ( left y n )
      >R 2DUP ON R@ 1 FILLC @ BOXF  2DUP R@ 1 TOUCH
      2DUP 1- R@ SWAP SEED-ROW  1+ R> SWAP SEED-ROW
    ELSE 2DROP THEN
  REPEAT ;
: SPRAY   10 FOR SIZE @ 3 * 8 + DUP 2* RANDOM OVER - OVER 2* RANDOM 2 PICK2 - ( r dx dy )
    2DUP DUP * SWAP DUP * + 3 PICK2 DUP * > IF 2DROP ELSE
      CY @ + SWAP CX @ + SWAP CUSTOM @ IF PLOT ELSE 1 1 BARS THEN THEN DROP
    NEXT-INK NEXT ;

\ --- brushes ---
: ROUND   ( size -- ) \ make a round brush
  1 MAX 60 MIN DUP SIZE ! DUP BRW ! BRH !  0 CUSTOM ! 0 CLEAR-COLOUR !
  SIZE @ FOR R@ 1- SIZE @ FOR
    DUP 2* SIZE @ - 1+ DUP *  R@ 2* SIZE @ - 1- DUP * +  SIZE @ DUP * > 1+
    OVER 640 * R@ 1- + BRUSH + C! NEXT DROP NEXT ;
VARIABLE TINTED
: GRAB    CORNERS DUP BRH ! SWAP DUP BRW ! SWAP
  >R >R 2DUP ON BRUSH R> R> BLT 2DROP
  1 CUSTOM ! 0 TINTED ! BG @ CLEAR-COLOUR !
  DOWN @ 2 = IF BG @ INK ! CORNERS BAR THEN  0 TOOL ! ;

\ --- panel and title ---
VARIABLE GINK VARIABLE GPAPER
: GLYPH   ( c to ink paper -- ) \ paper below 0 leaves what is there
  GPAPER ! GINK ! SWAP 255 AND 32 * FNT +
  16 FOR COUNT 8 FOR ( to row bits )
      DUP 128 AND IF GINK @ ELSE GPAPER @ THEN
      DUP 0< IF DROP ELSE 3 PICK2 8 + R@ - C! THEN 2* NEXT DROP
    SWAP 640 + SWAP NEXT 2DROP ;
VARIABLE LTO VARIABLE LINK1 VARIABLE LPAPER
: LABEL   ( a u x y ink paper -- ) LPAPER ! LINK1 ! AT-LFB LTO !
  FOR COUNT LTO @ LINK1 @ LPAPER @ GLYPH 8 LTO +! NEXT DROP ;
: UI      ( x y w h colour -- ) >R >R >R AT-LFB R> R> R> BOXF ;
16 CONSTANT #TOOLS
CREATE NAMES  ROW, DRAWLINEBOX~OVALFILLAIR~PICKGRABTEXTSYM~ZOOMCYCLUNDOCLR~SAVEREAD ALIGN
CREATE LAB 4 ALLOT
: LIT?    ( button -- f )
  DUP 9 < IF TOOL @ = EXIT THEN  DUP 9 = IF DROP SYM @ EXIT THEN
  DUP 10 = IF DROP ZOOMED @ EXIT THEN  11 = CYCLING @ AND ;
: BUTTON  ( n -- )
  DUP 4 * NAMES + LAB 4 MOVE  4 FOR LAB R@ 1- + DUP C@ 126 = IF 32 SWAP C! ELSE DROP THEN NEXT
  DUP 2 = SOLIDB @ AND OVER 3 = SOLIDO @ AND OR IF 254 LAB 3 + C! THEN
  DUP 1 AND 36 * PW + BX !  DUP 2 / 24 * 16 + BY !  LIT?
  BX @ BY @ 36 24 0 UI
  BX @ 1+ BY @ 1+ 34 22 4 PICK2 IF 1 ELSE 15 THEN UI
  BX @ 2 + BY @ 2 + 33 21 4 PICK2 IF 1 ELSE 8 THEN UI
  BX @ 2 + BY @ 2 + 32 20 4 PICK2 IF 1 ELSE 7 THEN UI
  LAB 4 BX @ 2 + BY @ 4 + 4 PICK2 IF 15 ELSE 0 THEN -1 LABEL DROP ;
CREATE SIZES 1 C, 3 C, 5 C, 9 C, 16 C, 30 C,
: SHOW-INKS
  PW 232 72 40 7 UI  PW 4 + 236 64 32 BG @ UI  PW 20 + 242 32 20 0 UI
  PW 21 + 243 30 18 FG @ UI ;
: SHOW-PANEL
  PW 16 72 464 7 UI  #TOOLS FOR R@ 1- BUTTON NEXT
  6 FOR R@ 1- 12 * PW + BX !  BX @ 209 11 22 SIZES R@ 1- + C@ SIZE @ = CUSTOM @ 0= AND IF 15 ELSE 8 THEN UI
    BX @ 6 + R@ - 220 R@ - R@ 2* 1- R@ 2* 1- 0 UI NEXT
  SHOW-INKS
  256 FOR R@ 1- DUP 7 AND 9 * PW +  OVER 8 / 6 * 272 +  9 6 4 PICK2 UI DROP NEXT ;
: SAY     ( a u -- ) 0 0 584 16 7 UI  4 0 0 -1 LABEL ;
CREATE NUMB 8 ALLOT
: 3DIGITS ( n x -- ) >R 0 MAX 10 U/MOD 10 U/MOD 48 + NUMB C! 48 + NUMB 1+ C! 48 + NUMB 2 + C!
  NUMB 3 R> 0 0 7 LABEL ;
: PLACE   CX @ 584 3DIGITS CY @ 612 3DIGITS ;
: HELLO   S" FORTH PAINT   [ ] size  Tab own colours  U undo  Esc quit" SAY ;
: SHOW-TOP 0 0 640 16 7 UI HELLO ;

\ --- pointer: a cross of black and white, over a copy of what it hides ---
VARIABLE SHOWN VARIABLE UX VARIABLE UY
: HIDE    SHOWN @ IF UNDER UX @ UY @ AT-LFB 17 17 BLT 0 SHOWN ! THEN ;
: SPOT    ( x y n -- ) >R OVER 0 640 WITHIN OVER 0 480 WITHIN AND IF
    AT-LFB R> 1 AND IF 15 ELSE 0 THEN SWAP C! ELSE 2DROP R> DROP THEN ;
: POINTER HIDE  MX @ 8 - 0 MAX 623 MIN UX !  MY @ 8 - 0 MAX 463 MIN UY !
  UX @ UY @ AT-LFB UNDER 17 17 BLT  1 SHOWN !
  6 FOR MX @ R@ 2 + + MY @ R@ SPOT  MX @ R@ 2 + - MY @ R@ SPOT
        MX @ MY @ R@ 2 + + R@ SPOT  MX @ MY @ R@ 2 + - R@ SPOT NEXT ;

\ --- mouse and keys ---
CREATE KD 128 ALLOT ALIGN   VARIABLE TYPING
: KEY-EVENT ( event -- ) \ an OS event: scancode, or 256 + a character
  DUP 0= IF DROP EXIT THEN  DUP 256 < 0= IF 255 AND CHR ! EXIT THEN
  DUP 127 AND KD + OVER 128 < SWAP C!  SCAN CHR ! ;
INCLUDE /sys/mouse.fth
: BUTTONS ( -- n ) KD 57 + C@ TYPING @ 0= AND IF 1 ELSE MBTN @ THEN ;
: POLL    \ until a key, a change of the buttons, or nothing more
  0 STALE ! 0 CHR !  200 FOR
    CHR @ BUTTONS LASTB @ = 0= OR IF R> DROP EXIT THEN
    INPUT? 0= IF R> DROP EXIT THEN NEXT ;

\ --- files: 8 bit BMP ---
CREATE FNAME 64 ALLOT   VARIABLE FN#   VARIABLE FOPEN
: SET-NAME ( a u -- ) DUP FN# ! FNAME SWAP MOVE ;
: ASK-NAME ( a u -- f ) \ edit the name after this question
  0 LASTB !
  BEGIN 2DUP SAY  FNAME FN# @ 120 0 0 -1 LABEL  FN# @ 8 * 120 + 12 8 2 4 UI
    BEGIN POLL MBTN @ LASTB ! CHR @ 0= WHILE 11930 PACE REPEAT
    CHR @ DUP 27 = IF DROP 2DROP 0 EXIT THEN
    DUP 13 = OVER 10 = OR 0= WHILE
    0 FOPEN !
    DUP 8 = OVER 127 = OR IF DROP FN# @ 1- 0 MAX FN# ! ELSE
      DUP 33 127 WITHIN FN# @ 40 < AND IF FNAME FN# @ + C! 1 FN# +! ELSE DROP THEN THEN
  REPEAT DROP 2DROP FN# @ 0 > ;
: EXISTS? ( -- entry | 0 ) FNAME FN# @ PARENT FOUND ;
: D!      ( n offset -- ) FILEBUF + ! ;
: BMP     ( -- a u ) \ the picture as a file
  FILEBUF 1078 ERASE  66 FILEBUF C! 77 FILEBUF 1+ C!
  264630 2 D!  1078 10 D!  40 14 D!  PW 18 D!  PH 22 D!
  524289 26 D!  263552 34 D!  2835 38 D!  2835 42 D!  256 46 D!
  256 FOR R@ 1- 3 * PAL +  R@ 1- 4 * FILEBUF + 54 +  ( from to )
    OVER C@ 255 * 63 / OVER 2 + C!  OVER 1+ C@ 255 * 63 / OVER 1+ C!
    SWAP 2 + C@ 255 * 63 / SWAP C! NEXT
  PH FOR R@ 1- 640 * CANVAS +  PH R@ - PW * FILEBUF + 1078 + PW 4 / CPY NEXT
  FILEBUF 264630 ;
: (SAVE)  BMP FNAME FN# @ WRITE-FILE ;
VARIABLE IW VARIABLE IH VARIABLE ID VARIABLE FLIPPED
: (READ)  EXISTS? DUP 0= IF DROP S" NO FILE" ERROR THEN FETCH ( a u )
  OVER W@ 19778 = 0= IF S" NOT BMP" ERROR THEN
  OVER 28 + W@ 8 = 0= 2 PICK2 30 + @ OR IF S" NOT 8 BIT" ERROR THEN
  OVER 18 + @ IW ! OVER 22 + @ DUP 0< FLIPPED ! ABS IH !  OVER 10 + @ ID !
  IW @ 1 < IH @ 1 < OR  ID @ IW @ 3 + -4 AND IH @ * + 2 PICK2 > OR IF S" BAD BMP" ERROR THEN
  DROP
  256 FOR DUP 14 + @ OVER + 14 + R@ 1- 4 * +  R@ 1- 3 * PAL +  ( a from to )
    OVER 2 + C@ 4 / OVER C!  OVER 1+ C@ 4 / OVER 1+ C!  SWAP C@ 4 / SWAP 2 + C! NEXT
  KEEP-UNDO  CANVAS 640 PH BG @ BOXF
  ID @ +  IH @ PH MIN FOR ( pixels )
    DUP FLIPPED @ IF R@ 1- ELSE IH @ R@ - THEN IW @ 3 + -4 AND * +
    0 R@ 1- ON IW @ PW MIN 1 BLT NEXT DROP ;
: DISK    ( xt -- failed? ) \ with the mouse off meanwhile
  MOUSE-OFF CATCH MOUSE-ON  POS @ 1999 MIN POS ! ;
: ASK     ( a u -- f ) 1 TYPING ! ASK-NAME 0 TYPING ! 0 KD 57 + C! ;
: SAVE-PICTURE
  S" Save as:" ASK 0= IF HELLO EXIT THEN
  ['] EXISTS? CATCH IF S" No such directory" SAY EXIT THEN
  FOPEN @ 0= AND IF
    S" That file exists. Replace it? Y or N" SAY
    BEGIN POLL CHR @ 0= WHILE MBTN @ LASTB ! 11930 PACE REPEAT
    CHR @ 95 AND 89 = 0= IF HELLO EXIT THEN THEN
  S" Saving..." SAY
  ['] (SAVE) DISK IF S" Could not save" ELSE 0 CHANGED ! 1 FOPEN ! S" Saved" THEN SAY ;
: READ-PICTURE
  S" Read file:" ASK 0= IF HELLO EXIT THEN
  S" Reading..." SAY
  ['] (READ) DISK IF S" Not found, or not an 8 bit BMP" SAY EXIT THEN
  1 FOPEN ! 0 CHANGED ! SHOW-PALETTE SHOW-PANEL ALL S" Here it is" SAY ;

\ --- what the mouse does on the picture ---
VARIABLE TX VARIABLE TLEFT
: CHOOSE-INK
  DOWN @ 2 = IF BG @ ELSE CUSTOM @ TINTED @ 0= AND IF -1 ELSE FG @ THEN THEN INK ! ;
: TAKE    CX @ CY @ ON C@ DOWN @ 2 = IF BG ELSE FG THEN !
  FG @ 240 AND RAMP ! SHOW-INKS ;
: RUBBER? ( -- f ) TOOL @ DUP 1 4 WITHIN SWAP 7 = OR DOWN @ AND ;
: RUBBER  \ draw it again from scratch
  RESTORE
  TOOL @ 1 = IF SX @ SY @ CX @ CY @ STROKE THEN
  TOOL @ 2 = IF BOX THEN  TOOL @ 3 = IF OVAL THEN  TOOL @ 7 = IF FRAME THEN ;
: START
  0 TYPING !  CHOOSE-INK  CX @ DUP SX ! LX !  CY @ DUP SY ! LY !
  TOOL @ 6 = IF TAKE EXIT THEN
  KEEP-UNDO
  TOOL @ 0= IF CX @ CY @ PLOT THEN
  RUBBER? IF RUBBER THEN
  TOOL @ 4 = IF CX @ CY @ FLOOD THEN
  TOOL @ 8 = IF 1 TYPING ! CX @ DUP TX ! TLEFT ! S" Type. Enter: next line, Esc: done" SAY THEN ;
: DRAG
  TOOL @ 5 = IF SPRAY EXIT THEN
  CX @ LX @ = CY @ LY @ = AND IF EXIT THEN
  TOOL @ 6 = IF TAKE THEN
  TOOL @ 0= IF LX @ LY @ CX @ CY @ LINE-TO THEN
  RUBBER? IF RUBBER THEN
  CX @ LX ! CY @ LY ! ;
: STOP    TOOL @ 7 = IF RESTORE GRAB SHOW-PANEL THEN ;
: TYPED   ( c -- )
  DUP 27 = IF DROP 0 TYPING ! HELLO EXIT THEN
  DUP 13 = OVER 10 = OR IF DROP TLEFT @ TX ! 16 SY +! EXIT THEN
  SY @ 0 PH 15 - WITHIN 0= IF DROP EXIT THEN
  DUP 8 = OVER 127 = OR IF DROP TX @ TLEFT @ > IF -8 TX +!
      TX @ SY @ ON DUP CANVAS - BEFORE + SWAP 8 16 BLT  TX @ SY @ 8 16 TOUCH THEN EXIT THEN
  DUP 32 127 WITHIN TX @ PW 7 - < AND IF
    TX @ SY @ ON INK @ 0< IF FG @ ELSE INK @ THEN -1 GLYPH
    TX @ SY @ 8 16 TOUCH 8 TX +! ELSE DROP THEN ;

\ --- commands: the buttons, and the keys in the same order ---
: LOOK-AT ( x y -- ) \ corner of the magnified part
  PH Z / DUP >R 2 / - 0 MAX PH R> - MIN VY !
  PW Z / DUP >R 2 / - 0 MAX PW R> - MIN VX !  ALL ;
: ZOOM    ZOOMED @ 0= 1 AND ZOOMED !
  ZOOMED @ IF CX @ CY @ LOOK-AT ELSE 0 VX ! 0 VY ! ALL THEN ;
: CYCLE   CYCLING @ 1 XOR CYCLING !  FG @ 240 AND RAMP ! 0 TURNS ! SHOW-PALETTE ;
: COMMAND ( n -- )
  DUP 9 < IF
    DUP TOOL @ = IF DUP 2 = IF SOLIDB @ 1 XOR SOLIDB ! THEN
      DUP 3 = IF SOLIDO @ 1 XOR SOLIDO ! THEN THEN  TOOL ! SHOW-PANEL EXIT THEN
  DUP 9  = IF SYM @ 1 XOR SYM ! THEN
  DUP 10 = IF ZOOM THEN
  DUP 11 = IF CYCLE THEN
  DUP 12 = IF UNDO THEN
  DUP 13 = IF KEEP-UNDO CANVAS 640 PH BG @ BOXF ALL THEN
  DUP 14 = IF SAVE-PICTURE THEN
      15 = IF READ-PICTURE THEN  SHOW-PANEL ;
: PANEL   ( -- ) \ a click there
  0 TYPING !
  MY @ 16 - DUP 0< IF DROP EXIT THEN
  DUP 192 < IF 24 / 2* MX @ PW - 36 / + COMMAND EXIT THEN
  DUP 216 < IF DROP MX @ PW - 12 / SIZES + C@ ROUND SHOW-PANEL EXIT THEN
  256 - DUP 0< OVER 191 > OR IF DROP EXIT THEN
  6 / 8 * MX @ PW - 9 / 7 MIN +
  MBTN @ 2 = IF BG ! ELSE FG ! 1 TINTED !  FG @ 240 AND RAMP ! THEN
  CYCLING @ IF SHOW-PALETTE THEN SHOW-INKS ;
: MIX     ( key -- ) \ 1..6: red, green, blue down and up
  49 - DUP 1 AND 2* 1- SWAP 2 / FG @ 3 * + PAL +
  DUP C@ ROT + 0 MAX 63 MIN SWAP C!  FG @ DUP DAC!
  S" Colour      red     green     blue" SAY
  FG @ 60 3DIGITS FG @ 3 * PAL + DUP C@ 132 3DIGITS DUP 1+ C@ 212 3DIGITS 2 + C@ 284 3DIGITS ;
: KEY!    ( c -- )
  DUP 91 = IF SIZE @ 1- ROUND SHOW-PANEL THEN  DUP 93 = IF SIZE @ 1+ ROUND SHOW-PANEL THEN
  DUP 9 = IF TINTED @ 1 XOR TINTED ! THEN
  DUP 49 55 WITHIN IF MIX EXIT THEN
  DUP 97 123 WITHIN IF 32 - THEN
  S" DLBOFAPGT/MCUKSR" FOR 2DUP R@ 1- + C@ = IF 2DROP R> 1- COMMAND EXIT THEN NEXT 2DROP ;

\ --- main loop ---
VARIABLE QUITTING VARIABLE HOLDING VARIABLE PAINT-TICKS
: ARROWS  ( -- dx dy ) KD 77 + C@ KD 75 + C@ - KD 80 + C@ KD 72 + C@ - ;
: STEER   ARROWS 2DUP OR 0= IF 2DROP 0 HOLDING ! EXIT THEN
  1 HOLDING +!
  ZOOMED @ IF HOLDING @ 5 MOD 1 = IF
      4 * VY @ + PH 4 / 2 / + SWAP 4 * VX @ + PW 4 / 2 / + SWAP LOOK-AT ELSE 2DROP THEN
  ELSE HOLDING @ 12 / 1+ 6 MIN >R
    R@ * MY @ + 0 MAX 479 MIN MY !  R> * MX @ + 0 MAX 639 MIN MX ! THEN ;
: WHERE   MX @ PW 1- MIN Z / VX @ +  PW 1- MIN CX !
  MY @ 16 - 0 MAX PH 1- MIN Z / VY @ +  PH 1- MIN CY ! ;
VARIABLE OLDX VARIABLE OLDY
: TURN    \ one step; QUITTING is 2 when it is time to leave
  POLL STEER WHERE
  CHR @ ?DUP IF  HIDE
    TYPING @ IF TYPED ELSE
      DUP 27 = IF DROP CHANGED @ 0= IF 2 ELSE QUITTING @ 1+ THEN QUITTING !
        QUITTING @ 1 = IF S" Picture not saved. Esc again to quit" SAY THEN
      ELSE 0 QUITTING ! DOWN @ IF DROP ELSE KEY! THEN THEN THEN THEN
  BUTTONS LASTB @ OVER LASTB !                     ( now before )
  2DUP 0= SWAP AND IF HIDE
    MX @ PW < MY @ 15 > AND IF OVER DOWN ! START ELSE MX @ PW < 0= IF PANEL THEN THEN
  ELSE DOWN @ IF OVER IF DRAG ELSE HIDE STOP 0 DOWN ! THEN THEN THEN 2DROP
  MX @ OLDX @ - MY @ OLDY @ - OR DX1 @ OR SHOWN @ 0= OR IF
    HIDE FLUSH PLACE POINTER MX @ OLDX ! MY @ OLDY !
    RUBBER? 0= IF UNCHANGED THEN THEN
  CYCLING @ IF 1 PAINT-TICKS +! PAINT-TICKS @ 7 MOD 0= IF 1 TURNS +! TURN-RAMP THEN THEN ;
: FRESH
  MAKE-PALETTE  KD 128 ERASE  CANVAS 640 PH 0 BOXF  CANVAS BEFORE 74240 CPY
  15 FG ! 0 BG ! 0 TOOL ! 0 SOLIDB ! 0 SOLIDO ! 0 SYM ! 0 ZOOMED ! 0 VX ! 0 VY !
  0 CYCLING ! 0 TINTED ! 0 CHANGED ! 0 FOPEN ! 0 TYPING ! 0 DOWN ! 0 LASTB ! 0 MBTN !
  0 QUITTING ! 0 SHOWN ! 0 RAMP ! 284 MX ! 248 MY ! 5 ROUND
  S" /picture.bmp" SET-NAME UNCHANGED ALL ;
: BEGIN-SCREEN 8 MODE640 SHOW-PALETTE SHOW-TOP SHOW-PANEL MOUSE-ON ;
: SESSION BEGIN-SCREEN BEGIN TURN 11930 PACE QUITTING @ 2 < 0= UNTIL ;
: SAFE    ['] SESSION CATCH MOUSE-OFF THROW ;
: PAINT   NEED-VGA FRESH ['] SAFE SHOWING ;
1 28 21 15 S" Esc Ret Y   Tab " PAD
PAINT

