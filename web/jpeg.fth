\ jpeg.fth: JPEG pictures to pixels, baseline and progressive, gray or in colors. After png.fth, whose rows it uses.
\   a u JPEG-OPEN ( -- w h | 0 0 )    as PNG-OPEN; then PNG-FOR; then   to JPEG-DRAW ( -- ok? )
\ A picture is blocks of 8 x 8 waves. If it is shown small only the long waves count, and a block gives 4 x 4, 2 x 2 or 1
\ pixel. Of a baseline one a row of blocks is in memory at a time. A progressive one brings its waves bit by bit, so all of
\ them stay in SPARE, 2 bytes for each: 3 bytes a pixel if the colors have half the size, 6 if not.
\ Not read: CMYK, 12 bits, arithmetic coding, color profiles. EXIF says how a photo is to be turned.
HEX  NATIVE-ON
BENCH CONSTANT Q-TABLES                      \ 4 of 40 cells, in the order of the file
Q-TABLES 400 + CONSTANT COMPS                \ 3 records, see below
COMPS 6C0 + CONSTANT H-TABLES                \ 8, first those for the mean of a block
H-TABLES 5000 + CONSTANT WAVES               \ 8 x 8 cells, 0 between blocks
WAVES 100 + CONSTANT CLAMP                   \ 400 bytes: n modulo 400 is 0 .. FF, or the nearest of these
CLAMP 400 + CONSTANT SHARES                  \ 4 times 100 cells: Cr to red, Cb to blue, both to green
SHARES 1000 + CONSTANT WIDE-ROWS             \ 3 of 4010 bytes
: ZEROS    ( a u -- ) 3 + 2 RSHIFT FOR 0 OVER ! 4 + NEXT DROP ;

\ --- Y, Cb or Cr: a record of cells, and from 40 on for each wave its place in WAVES and its factor ---
VARIABLE COMP   VARIABLE #COMPS
: COMP!    ( i -- ) 240 * COMPS + COMP ! ;
: .WHICH COMP @ ;  : .ACROSS COMP @ 4 + ;  : .DOWN COMP @ 8 + ;  : .Q COMP @ C + ;       \ blocks in a unit
: .MEANS COMP @ 10 + ;  : .OTHERS COMP @ 14 + ;  : .LAST COMP @ 18 + ;                  \ its trees; the mean of the block before
: .ALONE-W COMP @ 1C + ;  : .ALONE-H COMP @ 20 + ;  : .BLOCKS-W COMP @ 24 + ;         \ blocks if it comes alone; those in memory
: .WAVES COMP @ 28 + ;  : .PLANE COMP @ 2C + ;  : .WIDE COMP @ 30 + ;                 \ all its waves; its pixels, bytes in a line
VARIABLE UNIT-W   VARIABLE UNIT-H   VARIABLE UNITS-W   VARIABLE UNITS-H               \ blocks in a unit; units in the picture
VARIABLE J-EACH      VARIABLE J-LEFT             \ restart after so many units, 0: never; left until then
VARIABLE BY-BITS   VARIABLE JFIF?   VARIABLE RGB?   VARIABLE J-TURN                \ progressive? 1: not to be turned

\ --- bits, the highest first, up to the next marker ---
VARIABLE J-BITS   VARIABLE J-BIT#   VARIABLE J-PAST          \ from the top; how many; bytes we made up behind the end
: J-BYTE   ( -- c )
  PNG> @ PNG-END @ U< IF PNG> @ C@ DUP FF = 0= IF 1 PNG> +! EXIT THEN
    PNG> @ 1+ PNG-END @ U< IF PNG> @ 1+ C@ 0= IF 2 PNG> +! EXIT THEN THEN DROP THEN
  1 J-PAST +!  J-PAST @ 4 > IF BAD-PNG THEN  0 ;
: J-FILL   ( -- ) \ now there are 19 at least
  BEGIN J-BIT# @ 19 < WHILE J-BYTE 18 J-BIT# @ - LSHIFT J-BITS @ OR J-BITS !  8 J-BIT# +! REPEAT ;
: J-PASS   ( n -- ) DUP NEGATE J-BIT# +!  J-BITS @ SWAP LSHIFT J-BITS ! ;
: J-TAKE   ( n -- bits ) DUP IF J-FILL J-BITS @ 20 ROT DUP >R - RSHIFT R> J-PASS THEN ;
: J-VALUE  ( n -- v ) DUP J-TAKE 1 ROT LSHIFT  2DUP 1 RSHIFT < IF - 1+ ELSE DROP THEN ;     \ the lower half is below 0

\ --- trees: for 9 bits symbol * 100 + length; at 800 the symbols; by length, at 900 the first 16 bits that are longer, at 948
\ what is to add to a code ---
VARIABLE TREE-AT   VARIABLE A-CODE   VARIABLE SYM#   VARIABLE CODE-LONG
: J-LIMIT    ( length -- a ) 4 * TREE-AT @ + 900 + ;
: SHORT-ONE ( -- ) \ for all 9 bits that begin with A-CODE
  SYM# @ TREE-AT @ + 800 + C@ 8 LSHIFT CODE-LONG @ OR  1 9 CODE-LONG @ - LSHIFT DUP >R A-CODE @ * 4 * TREE-AT @ +
  R> FOR 2DUP ! 4 + NEXT 2DROP ;
: A-TREE   ( a u -- a' u' )
  DUP 10 > SURE  OVER C@ DUP EC AND 0= SURE  DUP F AND SWAP 2 RSHIFT OR A00 * H-TABLES + TREE-AT !
  TREE-AT @ A00 ZEROS  0 A-CODE !  0 SYM# !  1 CODE-LONG !
  OVER 0 SWAP 10 FOR 1+ DUP C@ ROT + SWAP NEXT DROP                         ( a u symbols )
  DUP 101 < SURE  2DUP 11 + < 0= SURE  >R  OVER 11 + TREE-AT @ 800 + R@ MOVE
  10 FOR  SYM# @ A-CODE @ - CODE-LONG @ J-LIMIT 48 + !
    OVER CODE-LONG @ + C@ FOR CODE-LONG @ A < IF A-CODE @ CODE-LONG @ RSHIFT 0= SURE SHORT-ONE THEN  1 A-CODE +!  1 SYM# +! NEXT
    A-CODE @ R@ 1- LSHIFT  DUP 10000 > 0= SURE  CODE-LONG @ J-LIMIT !  A-CODE @ 2* A-CODE !  1 CODE-LONG +! NEXT
  R> 11 + DUP >R - SWAP R> + SWAP ;
: LONG-ONE ( tree -- symbol )
  TREE-AT !  9 BEGIN 1+ DUP 11 < SURE  J-BITS @ 10 RSHIFT OVER J-LIMIT @ < UNTIL                       ( length )
  J-BITS @ 20 ROT DUP >R - RSHIFT  R@ J-LIMIT 48 + @ + FF AND TREE-AT @ + 800 + C@  R> J-PASS ;
: J-SYMBOL ( tree -- symbol )
  J-FILL  J-BITS @ 17 RSHIFT 4 * OVER + @ DUP IF NIP DUP FF AND J-PASS 8 RSHIFT ELSE DROP LONG-ONE THEN ;

\ --- blocks: from bits to waves ---
VARIABLE LAST-K                              \ the last wave that is not 0
CREATE ZIGZAG \ the order of the waves
  0 C, 1 C, 8 C, 10 C, 9 C, 2 C, 3 C, A C, 11 C, 18 C, 20 C, 19 C, 12 C, B C, 4 C, 5 C, C C, 13 C, 1A C, 21 C, 28 C, 30 C, 29 C, 22 C,
  1B C, 14 C, D C, 6 C, 7 C, E C, 15 C, 1C C, 23 C, 2A C, 31 C, 38 C, 39 C, 32 C, 2B C, 24 C, 1D C, 16 C, F C, 17 C, 1E C, 25 C, 2C C, 33 C,
  3A C, 3B C, 34 C, 2D C, 26 C, 1F C, 27 C, 2E C, 35 C, 3C C, 3D C, 36 C, 2F C, 37 C, 3E C, 3F C,
VARIABLE J-PIECE                               \ a block gives so many pixels in a line: 8 4 2 1
CREATE SCALES \ for each J-PIECE, in 1/1000: the square root of 2 times the cosine of k / 16 turns; what the steps below want
  1000 , 1631 , 14E8 , 12D0 , 1000 , C92 , 8A9 , 46A ,   1000 , 16A1 , 1000 , 16A1 , 0 , 0 , 0 , 0 ,
  1000 , 1000 , 0 , 0 , 0 , 0 , 0 , 0 ,   1000 , 0 , 0 , 0 , 0 , 0 , 0 , 0 ,
: J-SCALE    ( i -- n ) 4 * SCALES + 0 J-PIECE @ 8 = 0= IF 20 + J-PIECE @ 4 = 0= IF 20 + J-PIECE @ 2 = 0= IF 20 + THEN THEN THEN + @ ;
: FACTORS  ( -- ) \ of COMP
  40 FOR  R@ 1- ZIGZAG + C@  DUP 7 AND J-SCALE OVER 3 RSHIFT J-SCALE * C RSHIFT                          ( place scale )
    R@ 1- 4 * .Q @ + @ *  SWAP 4 * WAVES +  R@ 1- 8 * COMP @ + 40 + DUP >R ! R> 4 + ! NEXT ;
: WAVE!    ( n k -- ) 8 * COMP @ + 40 + DUP 4 + @ ROT * 80000040 + 7 RSHIFT 1000000 - SWAP @ ! ;     \ now in 1/20
: A-BLOCK  ( -- ) \ of COMP, to WAVES
  .MEANS @ J-SYMBOL DUP 10 < SURE J-VALUE .LAST +!  .LAST @ 0 WAVE!  0 LAST-K !
  1 BEGIN DUP 40 < WHILE  .OTHERS @ J-SYMBOL                                                          ( k run,size )
    DUP F AND IF  SWAP OVER 4 RSHIFT + DUP 40 < SURE DUP LAST-K !  SWAP F AND J-VALUE OVER WAVE! 1+
    ELSE F0 = IF 10 + ELSE DROP 40 THEN THEN REPEAT DROP ;

\ --- from waves to pixels, by columns, then by rows: the fast steps of Arai, Agui and Nakajima ---
CREATE IN 20 ALLOT   IN CONSTANT I0   IN 4 + CONSTANT I1   IN 8 + CONSTANT I2   IN C + CONSTANT I3
IN 10 + CONSTANT I4   IN 14 + CONSTANT I5   IN 18 + CONSTANT I6   IN 1C + CONSTANT I7
VARIABLE P0   VARIABLE P1   VARIABLE P2   VARIABLE P3   VARIABLE Q0   VARIABLE Q1   VARIABLE Q2   VARIABLE Q3
: *800     ( n m -- n' ) * 80000400 + B RSHIFT 100000 - ;    \ times m / 800
: J-STEPS8   ( -- 8 numbers )
  I2 @ I6 @ 2DUP + DUP >R ROT ROT - B50 *800 R> - Q1 !  Q0 !                 \ first the even ones
  I0 @ I4 @ 2DUP + DUP Q0 @ + P0 ! Q0 @ - P3 !  - DUP Q1 @ + P1 ! Q1 @ - P2 !
  I1 @ I7 @ 2DUP - Q2 ! +  I5 @ I3 @ 2DUP - Q3 ! +  2DUP + DUP Q0 !  ROT ROT - B50 *800 Q1 !          ( Q0 )
  Q2 @ Q3 @ + EC8 *800 DUP Q3 @ 14E8 *800 -  ROT - DUP Q3 !  Q1 @ SWAP - DUP Q1 !                    ( z Q1 )
  SWAP - Q2 @ 8A9 *800 + Q2 !
  P0 @ Q0 @ +  P1 @ Q3 @ +  P2 @ Q1 @ +  P3 @ Q2 @ -  P3 @ Q2 @ +  P2 @ Q1 @ -  P1 @ Q3 @ -  P0 @ Q0 @ - ;
: J-STEPS4   ( -- 4 numbers )
  I0 @ I2 @ 2DUP + P0 ! - P1 !  I1 @ 764 *800 I3 @ 310 *800 + Q0 !  I1 @ 310 *800 I3 @ 764 *800 - Q1 !
  P0 @ Q0 @ +  P1 @ Q1 @ +  P1 @ Q1 @ -  P0 @ Q0 @ - ;
: J-STEPS2   ( -- 2 numbers ) I0 @ I1 @ 2DUP + ROT ROT - ;
: J-STEPS    ( -- the numbers ) J-PIECE @ DUP 8 = IF DROP J-STEPS8 EXIT THEN  DUP 4 = IF DROP J-STEPS4 EXIT THEN  2 = IF J-STEPS2 ELSE I0 @ THEN ;
: >PIXEL   ( n -- c ) 8080 + 8 RSHIFT 3FF AND CLAMP + C@ ;
VARIABLE OUT   VARIABLE W-ROW                \ where the block goes; a row of waves
: TO-PIXELS ( -- )
  LAST-K @ 0= IF WAVES @ >PIXEL 0 WAVES !  OUT @ J-PIECE @ FOR 2DUP J-PIECE @ FOR 2DUP C! 1+ NEXT 2DROP .WIDE @ + NEXT 2DROP EXIT THEN
  WAVES J-PIECE @ FOR
    J-PIECE @ FOR DUP R@ 1- 5 LSHIFT + @ IN R@ 1- 4 * + ! NEXT
    I1 @ I2 @ OR I3 @ OR I4 @ OR I5 @ OR I6 @ OR I7 @ OR IF >R J-STEPS R>  J-PIECE @ FOR SWAP OVER R@ 1- 5 LSHIFT + ! NEXT
    ELSE I0 @ J-PIECE @ FOR 2DUP SWAP R@ 1- 5 LSHIFT + ! NEXT DROP THEN  4 + NEXT DROP
  WAVES W-ROW !  J-PIECE @ FOR
    J-PIECE @ FOR W-ROW @ R@ 1- 4 * + DUP @ IN R@ 1- 4 * + ! 0 SWAP ! NEXT
    J-STEPS  J-PIECE @ FOR >PIXEL OUT @ R@ 1- + C! NEXT  20 W-ROW +!  .WIDE @ OUT +! NEXT ;

\ --- blocks of a picture that comes bit by bit: its waves wait at .WAVES ---
VARIABLE W-AT                                \ those of this block, 2 bytes each, in the order of the file
VARIABLE FROM-K   VARIABLE TO-K              \ a scan has these waves,
VARIABLE J-LOW   VARIABLE J-MORE?                \ from this bit on; not their first bits?
VARIABLE J-RUN                                 \ so many blocks without more
VARIABLE J-NEW
: J-KEEP     ( n k -- ) 2* W-AT @ + 2DUP C! SWAP 8 RSHIFT SWAP 1+ C! ;
: J-KEPT     ( k -- n ) 2* W-AT @ + W@ DUP 7FFF > IF 10000 - THEN ;
: MEAN     ( -- )
  J-MORE? @ IF 1 J-TAKE IF 0 J-KEPT 1 J-LOW @ LSHIFT OR 0 J-KEEP THEN EXIT THEN
  .MEANS @ J-SYMBOL DUP 10 < SURE J-VALUE .LAST +!  .LAST @ J-LOW @ LSHIFT 0 J-KEEP ;
: FIRST-BITS ( -- )
  J-RUN @ IF -1 J-RUN +! EXIT THEN
  FROM-K @ BEGIN DUP TO-K @ > 0= WHILE  .OTHERS @ J-SYMBOL                                            ( k run,size )
    DUP F AND IF  SWAP OVER 4 RSHIFT + DUP 40 < SURE  SWAP F AND J-VALUE J-LOW @ LSHIFT OVER J-KEEP 1+
    ELSE 4 RSHIFT DUP F = IF + 1+ ELSE DUP J-TAKE 1 ROT LSHIFT + 1- J-RUN ! DROP EXIT THEN THEN REPEAT DROP ;
: NEXT-BIT ( k -- ) \ of a wave that is there
  1 J-TAKE 0= IF DROP EXIT THEN  DUP J-KEPT DUP ABS 1 J-LOW @ LSHIFT AND IF 2DROP EXIT THEN
  1 J-LOW @ LSHIFT OVER 0< IF NEGATE THEN + SWAP J-KEEP ;
: OVER-SOME ( k zeros -- k' ) \ and puts J-NEW behind them
  BEGIN OVER TO-K @ > IF DROP EXIT THEN
    OVER J-KEPT IF OVER NEXT-BIT ELSE DUP 0= IF DROP J-NEW @ IF J-NEW @ OVER J-KEEP THEN 1+ EXIT THEN 1- THEN  SWAP 1+ SWAP AGAIN ;
: NEW-ONES ( k -- k' )
  BEGIN DUP TO-K @ > 0= WHILE  .OTHERS @ J-SYMBOL DUP 4 RSHIFT SWAP F AND                             ( k run size )
    IF 1 J-LOW @ LSHIFT 1 J-TAKE 0= IF NEGATE THEN J-NEW ! ELSE  0 J-NEW !  DUP F = 0= IF DUP J-TAKE 1 ROT LSHIFT + J-RUN ! EXIT THEN THEN
    OVER-SOME REPEAT ;
: MORE-BITS ( -- )
  FROM-K @ J-RUN @ 0= IF NEW-ONES THEN
  J-RUN @ IF BEGIN DUP TO-K @ > 0= WHILE DUP J-KEPT IF DUP NEXT-BIT THEN 1+ REPEAT -1 J-RUN +! THEN DROP ;
: ALL-BITS ( -- ) MEAN FIRST-BITS ;          \ one color at a time, but not bit by bit
: A-WAVE   ( k -- ) DUP J-KEPT DUP IF OVER WAVE! LAST-K @ MAX LAST-K ! ELSE 2DROP THEN ;
: ITS-WAVES ( -- ) 0 LAST-K !  20 FOR R@ 1- 2* DUP 2* W-AT @ + @ IF DUP A-WAVE 1+ A-WAVE ELSE DROP THEN NEXT ;       \ to WAVES

NATIVE-OFF   \ what is not done for each pixel need not be fast, but small
\ --- the head ---
: J-MARK   ( -- n | 0 ) \ the next marker; 0: the end
  BEGIN PNG-END @ PNG> @ - 2 < IF 0 EXIT THEN  PNG> @ C@ FF = PNG> @ 1+ C@ DUP 0= SWAP FF = OR 0= AND 0= WHILE 1 PNG> +! REPEAT
  PNG> @ 1+ C@ 2 PNG> +! ;
: SEGMENT> ( -- a u )
  PNG-END @ PNG> @ - 2 < 0= SURE  PNG> @ DUP NUM2 DUP 1 > SURE  2DUP + DUP PNG-END @ > 0= SURE PNG> !  2 - SWAP 2 + SWAP ;
: Q-TABLE  ( a u -- a' u' )
  OVER C@ DUP EC AND 0= SURE  DUP 4 RSHIFT 1+ SWAP 3 AND 100 * Q-TABLES +                           ( a u bytes table )
  >R 2DUP 6 LSHIFT 1+ < 0= SURE  ROT 1+ SWAP R>                                                     ( u a bytes table )
  40 FOR >R  2DUP 1 = IF C@ ELSE NUM2 THEN R@ !  SWAP OVER + SWAP  R> 4 + NEXT DROP                 ( u a' bytes )
  6 LSHIFT 1+ ROT SWAP - ;
VARIABLE X-AT   VARIABLE X#   VARIABLE X-LOW?
: X2       ( at -- n ) DUP X# @ 1- U< 0= IF DROP 0 EXIT THEN  X-AT @ + X-LOW? @ IF W@ ELSE NUM2 THEN ;
: X4       ( at -- n ) DUP X2 SWAP 2 + X2 X-LOW? @ IF SWAP THEN SWAP 10 LSHIFT OR ;
: EXIF     ( a u -- ) \ entries of 12 bytes: 112 says how the camera was held
  DUP 10 < IF 2DROP EXIT THEN  OVER NUM4 45786966 = 0= IF 2DROP EXIT THEN
  6 - X# ! 6 + DUP X-AT !  C@ 49 = X-LOW? !  4 X4 DUP X2 FOR                                        ( list )
    DUP R@ 1- C * + 2 +  DUP X2 112 = IF 8 + X2 DUP 1- 8 U< IF J-TURN ! ELSE DROP THEN ELSE DROP THEN NEXT DROP ;
: HEADS    ( -- n ) \ reads all up to a frame, C0 to C2, a scan, DA, or the end, 0
  BEGIN J-MARK  DUP 0= OVER D9 = OR IF DROP 0 EXIT THEN  DUP DA = OVER C0 C3 WITHIN OR IF EXIT THEN
    DUP D0 D9 WITHIN OVER 1 = OR IF DROP ELSE
      DUP C4 = OVER C8 = OR 0= OVER C0 D0 WITHIN AND IF S" a rare kind of JPEG picture" COMPLAIN THEN
      SEGMENT> ROT                                                                                  ( a u n )
      DUP DB = IF DROP BEGIN DUP WHILE Q-TABLE REPEAT ELSE
      DUP C4 = IF DROP BEGIN DUP WHILE A-TREE REPEAT ELSE
      DUP 0DD = IF DROP DUP 1 > SURE OVER NUM2 J-EACH ! ELSE
      DUP E0 = IF DROP DUP 3 > IF OVER NUM4 4A464946 = IF -1 JFIF? ! THEN THEN ELSE
      DUP E1 = IF DROP 2DUP EXIF ELSE
      EE = IF DUP B > IF OVER NUM4 41646F62 = IF OVER B + C@ 0= RGB? ! THEN THEN THEN THEN THEN THEN THEN THEN 2DROP THEN AGAIN ;
: SWAPPED  ( a b -- ) 2DUP @ >R @ SWAP ! R> SWAP ! ;
: PARTS-OF ( n size -- n' ) SWAP OVER + 1- SWAP / ;       \ rounded up
: FRAME>   ( a u -- )
  DUP 8 > SURE  OVER C@ 8 = OVER 1 AND AND SURE  OVER 1+ NUM2 PNG-H !  OVER 3 + NUM2 PNG-W !  SWAP 5 + COUNT #COMPS !              ( u a )
  PNG-W @ 1- 4000 U< PNG-H @ 1- 4000 U< AND SURE  PNG-W @ PNG-H @ * 4000000 > IF S" a picture that is too large" COMPLAIN THEN
  #COMPS @ DUP 1 = SWAP 3 = OR 0= IF S" a picture in four colors" COMPLAIN THEN
  SWAP #COMPS @ 3 * 6 + < 0= SURE                                                                   ( a )
  0 UNIT-W !  0 UNIT-H !  0  #COMPS @ FOR  #COMPS @ R@ - COMP!                                      ( a blocks )
    OVER C@ .WHICH !  OVER 1+ C@ DUP F AND .DOWN ! 4 RSHIFT .ACROSS !  OVER 2 + C@ DUP 4 < SURE 100 * Q-TABLES + .Q !
    #COMPS @ 1 = IF 1 .DOWN ! 1 .ACROSS ! THEN  .DOWN @ 1- 4 U< .ACROSS @ 1- 4 U< AND SURE
    .DOWN @ .ACROSS @ * +  .DOWN @ UNIT-H @ MAX UNIT-H !  .ACROSS @ UNIT-W @ MAX UNIT-W !  SWAP 3 + SWAP NEXT  B < SURE
  JFIF? @ IF 0 RGB? ! THEN  9 - DUP C@ OVER 3 + C@ 8 LSHIFT OR SWAP 6 + C@ 10 LSHIFT OR 424752 = IF -1 RGB? ! THEN
  PNG-W @ UNIT-W @ 8 * PARTS-OF UNITS-W !  PNG-H @ UNIT-H @ 8 * PARTS-OF UNITS-H !
  #COMPS @ FOR R@ 1- COMP!  PNG-W @ .ACROSS @ * UNIT-W @ PARTS-OF 8 PARTS-OF .ALONE-W !  PNG-H @ .DOWN @ * UNIT-H @ PARTS-OF 8 PARTS-OF .ALONE-H !
    UNITS-W @ .ACROSS @ * .BLOCKS-W ! NEXT ;
: TO-FRAME ( -- )
  BENCH WIDE-ROWS OVER - ZEROS  0 J-EACH !  0 JFIF? !  0 RGB? !  1 J-TURN !
  J-MARK D8 = SURE  HEADS DUP DA < AND DUP SURE  C2 = BY-BITS !  SEGMENT> FRAME>
  J-TURN @ DUP TURNS ! 4 > IF PNG-W PNG-H SWAPPED THEN ;
: JPEG-OPEN ( a u -- w h | 0 0 ) ['] TO-FRAME OPENED ;

\ --- a scan: which colors come, and how ---
CREATE J-SCAN C ALLOT   VARIABLE #SCAN         \ numbers of colors
: SCAN>    ( -- )
  SEGMENT> OVER C@ DUP 1- #COMPS @ U< SURE DUP #SCAN !  2* 4 + < 0= SURE  1+                        ( a )
  #SCAN @ FOR  0 #COMPS @ FOR R@ 1- COMP! OVER C@ .WHICH @ = IF DROP R@ THEN NEXT                      ( a which )
    DUP SURE 1- DUP COMP! #SCAN @ R@ - 4 * J-SCAN + !
    1+ COUNT DUP CC AND 0= SURE  DUP 4 RSHIFT A00 * H-TABLES + .MEANS !  3 AND 4 + A00 * H-TABLES + .OTHERS ! NEXT
  COUNT FROM-K !  COUNT TO-K !  C@ DUP F AND J-LOW ! 4 RSHIFT J-MORE? !
  BY-BITS @ 0= IF 1 FROM-K ! 3F TO-K ! 0 J-LOW ! 0 J-MORE? ! EXIT THEN
  J-LOW @ E <  FROM-K @ IF #SCAN @ 1 = AND FROM-K @ TO-K @ > 0= AND TO-K @ 40 < AND ELSE TO-K @ 0= AND THEN SURE ;

NATIVE-ON
\ --- units: some blocks of each color ---
VARIABLE U-X   VARIABLE U-Y   VARIABLE 'BLOCK \ where we are; what to do for each block
VARIABLE ALONE?                              \ if one color comes alone a unit is one block of it
VARIABLE B-X   VARIABLE B-DOWN               \ block in the row; in the unit
: J-FRESH  ( -- ) 0 J-BITS ! 0 J-BIT# ! 0 J-PAST ! 0 J-RUN !  J-EACH @ J-LEFT !  3 FOR R@ 1- COMP! 0 .LAST ! NEXT ;
: RESTART? ( -- )
  J-EACH @ 0= IF EXIT THEN  J-LEFT @ 0= IF J-MARK D0 D8 WITHIN SURE J-FRESH THEN  -1 J-LEFT +! ;
: A-UNIT   ( -- )
  #SCAN @ FOR  #SCAN @ R@ - 4 * J-SCAN + @ COMP!
    ALONE? @ IF U-X @ B-X ! 0 B-DOWN ! 'BLOCK @ EXECUTE ELSE
    0 B-DOWN !  .DOWN @ FOR  U-X @ .ACROSS @ * B-X !  .ACROSS @ FOR 'BLOCK @ EXECUTE 1 B-X +! NEXT  1 B-DOWN +! NEXT THEN NEXT ;
: UNIT-ROW ( units -- ) 0 U-X ! FOR RESTART? A-UNIT 1 U-X +! NEXT ;
: BLOCK-OUT ( -- ) B-DOWN @ J-PIECE @ * .WIDE @ * B-X @ J-PIECE @ * + .PLANE @ + OUT ! ;
: SHOWN-NOW ( -- ) A-BLOCK BLOCK-OUT TO-PIXELS ;
: OUR-WAVES ( -- ) U-Y @ ALONE? @ 0= IF .DOWN @ * B-DOWN @ + THEN .BLOCKS-W @ * B-X @ + 7 LSHIFT .WAVES @ + W-AT ! ;
: MEANS-IN ( -- ) OUR-WAVES MEAN ;   : FIRST-IN ( -- ) OUR-WAVES FIRST-BITS ;   : MORE-IN ( -- ) OUR-WAVES MORE-BITS ;   : ALL-IN ( -- ) OUR-WAVES ALL-BITS ;
: SHOWN-THEN ( -- ) OUR-WAVES ITS-WAVES BLOCK-OUT TO-PIXELS ;

\ --- rows of pixels ---
VARIABLE IN-ROW                              \ which one of the unit
VARIABLE Y-ROW   VARIABLE CB-ROW   VARIABLE CR-ROW   VARIABLE Y-NOW
VARIABLE TO-W   VARIABLE J-BEFORE
: WIDER    ( from to -- ) \ twice as wide, between the neighbors
  TO-W !  PNG-W @ 1+ 1 RSHIFT  2DUP + DUP 1- C@ SWAP C!  OVER C@ J-BEFORE !                            ( from n )
  FOR COUNT DUP 3 *  DUP J-BEFORE @ + 1+ 2 RSHIFT TO-W @ C!  SWAP J-BEFORE !                            ( from 3c )
    OVER C@ + 2 + 2 RSHIFT TO-W @ 1+ C!  2 TO-W +! NEXT DROP ;
: STRETCHED ( from to -- ) PNG-W @ FOR OVER R@ 1- .ACROSS @ * UNIT-W @ / + C@ OVER R@ 1- + C! NEXT 2DROP ;
: FULL-ROW ( i -- a ) \ of that color, as wide as the picture
  DUP 4010 * WIDE-ROWS + SWAP COMP!  .PLANE @ IN-ROW @ .DOWN @ * UNIT-H @ / .WIDE @ * +             ( to from )
  .ACROSS @ UNIT-W @ = IF NIP EXIT THEN  OVER .ACROSS @ 2* UNIT-W @ = IF WIDER ELSE STRETCHED THEN ;
: J-BRIGHT   ( share -- c ) Y-NOW @ + 3FF AND CLAMP + C@ ;
: JPEG-ROW ( -- ) \ to PIXELS
  0 FULL-ROW  #COMPS @ 1 = IF PIXELS PNG-W @ FOR OVER C@ 10101 * FF000000 OR OVER ! 4 + SWAP 1+ SWAP NEXT 2DROP EXIT THEN
  1- Y-ROW !  1 FULL-ROW 1- CB-ROW !  2 FULL-ROW 1- CR-ROW !
  RGB? @ IF PNG-W @ FOR Y-ROW @ R@ + C@ CB-ROW @ R@ + C@ 8 LSHIFT OR CR-ROW @ R@ + C@ 10 LSHIFT OR FF000000 OR R@ 1- 4 * PIXELS + ! NEXT EXIT THEN
  PNG-W @ FOR  Y-ROW @ R@ + C@ Y-NOW !  CR-ROW @ R@ + C@ 4 * SHARES +  CB-ROW @ R@ + C@ 4 * SHARES 400 + +      ( cr cb )
    2DUP 800 + @ SWAP 800 + @ + 10 RSHIFT J-BRIGHT 8 LSHIFT  SWAP @ J-BRIGHT 10 LSHIFT OR  SWAP @ J-BRIGHT OR
    FF000000 OR R@ 1- 4 * PIXELS + ! NEXT ;
: ROWS-OUT ( -- ) \ of a row of units
  UNIT-H @ J-PIECE @ * FOR ROW-Y @ PNG-H @ < IF UNIT-H @ J-PIECE @ * R@ - IN-ROW !  A-ROW  1 ROW-Y +! THEN NEXT ;
: NUMBERS  ( -- ) \ CLAMP and SHARES, in 1/10000
  400 FOR R@ 1- DUP DUP FF > IF 300 < IF FF ELSE 0 THEN THEN SWAP CLAMP + C! NEXT
  100 FOR R@ 81 - SHARES R@ 1- 4 * +  OVER 166E9 * 8000 + 10 RSHIFT OVER !  OVER 1C5A2 * 8000 + 10 RSHIFT OVER 400 + !
    OVER -B6D2 * 8000 + OVER 800 + !  SWAP -581A * SWAP C00 + ! NEXT ;

\ --- the picture ---
: SIZED    ( n -- n' ) J-PIECE @ * 8 PARTS-OF ;
: ENOUGH?  ( -- f ) \ just what is wanted, or twice as much: to make 5 pixels of 6 gives ugly steps
  PNG-W @ SIZED PNG-H @ SIZED  2DUP MAKE-H @ - SWAP MAKE-W @ - OR 0= ROT ROT  MAKE-H @ 2* < SWAP MAKE-W @ 2* < OR 0= OR ;
: FIT      ( -- ) 1 BEGIN DUP J-PIECE !  DUP 8 < ENOUGH? 0= AND WHILE 2* REPEAT DROP  PNG-W @ SIZED PNG-W !  PNG-H @ SIZED PNG-H ! ; \ not more than will do
: J-SHOWN    ( xt -- ) \ unit by unit, all colors together
  'BLOCK !  0 ALONE? !
  #COMPS @ DUP #SCAN ! FOR R@ 1- DUP 4 * J-SCAN + !  R@ 1- COMP!  FACTORS
    .BLOCKS-W @ J-PIECE @ * 4 + .WIDE !  .WIDE @ .DOWN @ * J-PIECE @ * DUP SPARE, DUP .PLANE ! SWAP ZEROS NEXT
  UNITS-H @ FOR UNITS-H @ R@ - U-Y !  UNITS-W @ UNIT-ROW PAUSE ROWS-OUT PAUSE NEXT ;
: KEPT-SCAN ( -- )
  J-FRESH  #SCAN @ 1 = ALONE? !
  BY-BITS @ 0= IF ['] ALL-IN ELSE FROM-K @ 0= IF ['] MEANS-IN ELSE J-MORE? @ IF ['] MORE-IN ELSE ['] FIRST-IN THEN THEN THEN 'BLOCK !
  J-SCAN @ COMP!  0 U-Y !  ALONE? @ IF .ALONE-W @ .ALONE-H @ ELSE UNITS-W @ UNITS-H @ THEN FOR DUP UNIT-ROW PAUSE 1 U-Y +! NEXT DROP ;
: ALL-SCANS ( -- ) \ 100 at most, so that nobody keeps us busy for ever
  #COMPS @ FOR R@ 1- COMP!  .BLOCKS-W @ UNITS-H @ * .DOWN @ * 7 LSHIFT 4 + DUP SPARE, DUP .WAVES ! SWAP ZEROS NEXT
  100 FOR KEPT-SCAN HEADS DUP 0= IF R> 2DROP EXIT THEN DA = SURE SCAN> NEXT BAD-PNG ;
VARIABLE T-FROM   VARIABLE T-X   VARIABLE T-Y         \ from a pixel to that at its right, to that below
: TURN-IN? ( bits -- f ) TURNS @ RSHIFT 1 AND ;
: TURNED   ( to -- ) \ the pixels there, by TURNS: 2 mirrored, 3 upside down, 6 to the right, and the like
  MAKE-W @ MAKE-H @ * 2DUP DUP 4 * SPARE, DUP T-FROM ! SWAP CELLS+ 2DROP DROP
  4 T-X !  MAKE-W @ 4 * T-Y !
  18C TURN-IN? IF MAKE-W @ 1- 4 * T-FROM +!  -4 T-X ! THEN
  D8 TURN-IN? IF MAKE-H @ 1- T-Y @ * T-FROM +!  T-Y @ NEGATE T-Y ! THEN
  TURNS @ 4 > IF T-X T-Y SWAPPED  MAKE-W MAKE-H SWAPPED THEN
  MAKE-H @ FOR T-FROM @ MAKE-W @ FOR 2DUP @ SWAP ! T-X @ + SWAP 4 + SWAP NEXT DROP  T-Y @ T-FROM +! PAUSE NEXT DROP ;
: TO-MEMORY ( to -- to )
  TURNS @ 4 > IF PNG-W PNG-H SWAPPED  MAKE-W MAKE-H SWAPPED THEN
  FIT NUMBERS IN 20 ZEROS  DUP ['] JPEG-ROW ROWS-TO
  HEADS DA = SURE SCAN>
  BY-BITS @ 0= #SCAN @ #COMPS @ = AND IF J-FRESH ['] SHOWN-NOW ELSE ALL-SCANS 0 J-EACH ! ['] SHOWN-THEN THEN J-SHOWN
  TURNS @ 1 = 0= IF DUP TURNED THEN ;
: JPEG-DRAW ( to -- ok? ) ['] TO-MEMORY FINE? NIP ;
NATIVE-OFF
DECIMAL
