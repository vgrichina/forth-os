\ png.fth: PNG pictures to pixels, in the size in which they are shown. After gzip.fth.
\   a u PNG-OPEN ( -- w h | 0 0 )     its size, if all its parts are whole and we can read it; WHY says what is wrong
\   w h PNG-FOR ( -- w' h' )          for that size: the pixels we shall make of it, never more than it has
\   to PNG-DRAW ( -- ok? )            w' * h' * 4 bytes: R G B A, the colors already times A; 0 0 0 0 is nothing
\ All comes from the network, so nothing in it is believed. A row is unpacked, added up to the places it falls on, and
\ forgotten; the memory is at BENCH. Not read: interlaced ones, and more than 400000 pixels (4 million).
HEX  NATIVE-ON
17F8000 CONSTANT BENCH                       \ behind WEB-END and the buffers of text.fth
BENCH 40020 + CONSTANT PIXELS                \ a row of them, each a cell
PIXELS 10004 + CONSTANT TOTALS               \ for each pixel to make: R and B, G and A, how many
800 CONSTANT WIDEST-PNG                      \ pixels to make in a row
TOTALS WIDEST-PNG C * + CONSTANT BENCH-END
CREATE PALETTE 400 ALLOT   VARIABLE #PALETTE
VARIABLE PNG-W   VARIABLE PNG-H   VARIABLE DEPTH   VARIABLE KIND          \ bits; 1: palette, 2: colors, 4: alpha
VARIABLE PNG>    VARIABLE PNG-END   VARIABLE DATA>                        \ DATA>: the first part with pixels
VARIABLE KEY?    CREATE KEYS 0 , 0 , 0 ,                                  \ the one color that is nothing
: NUM2     ( a -- n ) COUNT 8 LSHIFT SWAP C@ OR ;
: NUM4     ( a -- n ) DUP NUM2 10 LSHIFT SWAP 2 + NUM2 OR ;
: BAD-PNG  ( -- ) S" a damaged picture" COMPLAIN ;
: SURE     ( f -- ) 0= IF BAD-PNG THEN ;

\ --- the parts: length, 4 letters, data, check sum ---
: PART>    ( -- a u name ) \ name as a number
  PNG-END @ PNG> @ - DUP B > SURE  C -  PNG> @ NUM4  2DUP U< 0= SURE NIP                ( u )
  PNG> @ 4 +  2DUP SWAP 4 + -1 ROT ROT CRC+ -1 XOR  >R 2DUP 4 + + NUM4 R> = SURE         ( u a )
  2DUP + 8 + PNG> !  DUP 4 + SWAP NUM4 ROT SWAP ;
: LANES    ( -- n ) KIND @ 2 AND 1+ KIND @ 1 AND IF DROP 1 THEN  KIND @ 4 AND IF 1+ THEN ; \ numbers for a pixel
: ROW-SIZE ( -- n ) PNG-W @ LANES * DEPTH @ * 7 + 3 RSHIFT ;
: HEAD     ( a u name -- )
  49484452 = SWAP D = AND SURE
  DUP NUM4 PNG-W !  DUP 4 + NUM4 PNG-H !  8 + COUNT DEPTH !  COUNT KIND !                ( a )
  PNG-W @ 1- 4000 U< PNG-H @ 1- 4000 U< AND IF PNG-W @ PNG-H @ * 400001 < ELSE 0 THEN
  0= IF S" a picture that is too large" COMPLAIN THEN
  KIND @ DUP 0= OVER 3 = OR IF DEPTH @ DUP 1 = OVER 2 = OR OVER 4 = OR SWAP 8 = OR ELSE DEPTH @ 8 = THEN
  DEPTH @ 10 = KIND @ 3 = 0= AND OR  SWAP DUP 7 < SWAP DUP 1 = SWAP 5 = OR 0= AND AND SURE
  DUP C@ OVER 1+ C@ OR 0= SURE  2 + C@ IF S" an interlaced picture" COMPLAIN THEN ;
: COLORS   ( a u -- ) \ the palette
  DUP 301 < SWAP 3 U/MOD SWAP 0= ROT AND SURE  DUP SURE  DUP #PALETTE !
  PALETTE SWAP FOR OVER C@ OVER C!  OVER 1+ C@ OVER 1+ C!  OVER 2 + C@ OVER 2 + C!  FF OVER 3 + C!  4 + SWAP 3 + SWAP NEXT 2DROP ;
: CLEAR-ONES ( a u -- ) \ alpha of the palette, or the color that is nothing
  KIND @ 3 = IF DUP #PALETTE @ > 0= SURE  PALETTE 3 + SWAP FOR >R COUNT R@ C! R> 4 + NEXT 2DROP EXIT THEN
  KIND @ 4 AND 0= SURE  LANES 2* = SURE  -1 KEY? !
  LANES FOR DUP LANES R@ - 2* + NUM2 KEYS LANES R@ - 4 * + ! NEXT DROP ;
: PARTS    ( -- )
  PNG> @ DUP 8 + PNG> !  PNG-END @ OVER - 8 > IF DUP NUM4 89504E47 = SWAP 4 + NUM4 D0A1A0A = AND ELSE DROP 0 THEN
  0= IF S" not a PNG picture" COMPLAIN THEN
  PART> HEAD  0 DATA> !  0 KEY? !  0 #PALETTE !
  BEGIN PNG> @ >R PART>                                                                 ( a u name ; here )
    DUP 49444154 = IF DROP 2DROP  DATA> @ 0= IF R@ DATA> ! THEN ELSE
    DUP 49454E44 = IF DROP 2DROP R> DROP  DATA> @ SURE  KIND @ 3 = IF #PALETTE @ SURE THEN EXIT THEN
    DATA> @ 0= OVER 504C5445 = AND IF DROP COLORS ELSE
    DATA> @ 0= OVER 74524E53 = AND IF DROP CLEAR-ONES ELSE
    20000000 AND SURE 2DROP THEN THEN THEN  R> DROP AGAIN ;                              \ not needed, says its first letter
: PNG-OPEN ( a u -- w h | 0 0 )
  OVER + PNG-END ! PNG> !  0 WHY# !  ['] PARTS CATCH ?DUP IF DUP TROUBLE = 0= IF THROW THEN DROP 0 0 EXIT THEN
  PNG-W @ PNG-H @ ;

VARIABLE MAKE-W    VARIABLE MAKE-H           \ as how many pixels
: PNG-FOR  ( w h -- w' h' ) 1 MAX PNG-H @ MIN DUP MAKE-H !  SWAP 1 MAX PNG-W @ MIN WIDEST-PNG MIN DUP MAKE-W !  SWAP ;

\ --- a row: 8 bytes of nothing, the last one for its filter, then the pixels ---
VARIABLE ROW   VARIABLE ABOVE   VARIABLE LIFT   VARIABLE ROW#   VARIABLE ROW-Y   \ LIFT: from a byte to that above
VARIABLE BACK-BY   VARIABLE ROW-N                                                \ to the pixel at its left; bytes in a row
VARIABLE AT-LEFT   VARIABLE OVER-IT   VARIABLE CORNER
: NEIGHBOR ( -- n ) \ the one that is nearest to what they let expect
  OVER-IT @ CORNER @ - ABS  AT-LEFT @ CORNER @ - ABS  AT-LEFT @ OVER-IT @ + CORNER @ 2* - ABS >R          ( left above ; corner )
  OVER R@ > 0= >R  2DUP > 0= R> AND IF 2DROP R> DROP AT-LEFT @ EXIT THEN  NIP R> > IF CORNER ELSE OVER-IT THEN @ ;
: UNFILTER ( a n filter -- )
  DUP 5 U< SURE
  DUP 0= IF 2DROP DROP EXIT THEN
  DUP 1 = IF DROP FOR DUP BACK-BY @ - C@ OVER C@ + OVER C! 1+ NEXT DROP EXIT THEN
  DUP 2 = IF DROP FOR DUP LIFT @ + C@ OVER C@ + OVER C! 1+ NEXT DROP EXIT THEN
  3 = IF FOR DUP BACK-BY @ - C@ OVER LIFT @ + C@ + 1 RSHIFT OVER C@ + OVER C! 1+ NEXT DROP EXIT THEN
  FOR DUP BACK-BY @ - DUP C@ AT-LEFT ! LIFT @ + C@ CORNER !  DUP LIFT @ + C@ OVER-IT !  NEIGHBOR OVER C@ + OVER C! 1+ NEXT DROP ;

\ --- a row as pixels: cells of R G B A, the colors times A ---
VARIABLE IN>   VARIABLE BIT        \ the next byte, and bits of it already used
: SAMPLE   ( -- n )
  DEPTH @ DUP 8 = IF DROP IN> @ C@ 1 IN> +! EXIT THEN  10 = IF IN> @ NUM2 2 IN> +! EXIT THEN
  IN> @ C@ BIT @ LSHIFT FF AND 8 DEPTH @ - RSHIFT  BIT @ DEPTH @ + DUP 8 = IF DROP 0 1 IN> +! THEN BIT ! ;
: AS-BYTE  ( n -- c ) DEPTH @ DUP 8 = IF DROP EXIT THEN  DUP 10 = IF DROP 8 RSHIFT EXIT THEN  SWAP FF * 1 ROT LSHIFT 1- / ;
: FADED    ( p -- p' ) \ colors times A
  DUP 18 RSHIFT DUP FF = IF DROP EXIT THEN >R
  DUP FF AND R@ * 7F + FF /  OVER 8 RSHIFT FF AND R@ * 7F + FF / 8 LSHIFT OR  SWAP 10 RSHIFT FF AND R@ * 7F + FF / 10 LSHIFT OR  R> 18 LSHIFT OR ;
: GRAYS    ( c a -- p ) 18 LSHIFT SWAP 10101 * OR FADED ;
: RARE     ( -- p ) \ all but the usual kinds
  KIND @ 4 = IF SAMPLE AS-BYTE SAMPLE AS-BYTE GRAYS EXIT THEN
  KIND @ 0= IF SAMPLE DUP KEYS @ = KEY? @ AND IF 0 ELSE FF THEN SWAP AS-BYTE SWAP GRAYS EXIT THEN
  SAMPLE SAMPLE SAMPLE  KIND @ 6 = IF -1 SAMPLE AS-BYTE ELSE                                                ( r g b .. )
    2DUP KEYS 8 + @ = SWAP KEYS 4 + @ = AND KEY? @ AND >R  ROT DUP KEYS @ = R> AND >R ROT ROT R> 0= FF THEN     ( r g b f a )
  AND 8 LSHIFT SWAP AS-BYTE OR 8 LSHIFT SWAP AS-BYTE OR 8 LSHIFT SWAP AS-BYTE OR FADED ;
: EXPAND   ( -- ) \ ROW to PIXELS
  0 BIT !  ROW @ 8 + IN> !  PIXELS
  KIND @ 3 = IF PNG-W @ FOR SAMPLE DUP #PALETTE @ < SURE 4 * PALETTE + @ OVER ! 4 + NEXT DROP EXIT THEN
  DEPTH @ 8 = IF
    KIND @ 2 = KEY? @ 0= AND IF IN> @ PNG-W @ FOR DUP @ FF000000 OR ROT DUP >R ! R> 4 + SWAP 3 + NEXT 2DROP EXIT THEN
    KIND @ 6 = IF IN> @ PNG-W @ FOR DUP @ FADED ROT DUP >R ! R> 4 + SWAP 4 + NEXT 2DROP EXIT THEN THEN
  PNG-W @ FOR RARE OVER ! 4 + NEXT DROP ;

\ --- added up, two colors in a cell: at most F x F pixels for one. If there are more, some are passed over ---
VARIABLE SUM>   VARIABLE DOWN-BY   VARIABLE MADE>   VARIABLE SKIP-X   VARIABLE SKIP-Y
: EVERY    ( all made -- n ) / F / 1+ ;
: MAKE-ROW ( -- )
  MADE> @ TOTALS MAKE-W @ FOR                                                        ( to from )
    DUP 8 + @ >R  DUP @ DUP FFFF AND R@ 1 RSHIFT + R@ /  SWAP 10 RSHIFT R@ 1 RSHIFT + R@ / 10 LSHIFT OR
    OVER 4 + @ DUP FFFF AND R@ 1 RSHIFT + R@ / 8 LSHIFT  SWAP 10 RSHIFT R@ 1 RSHIFT + R> / 18 LSHIFT OR OR
    ROT DUP >R ! R> 4 + SWAP  0 OVER ! 0 OVER 4 + ! 0 OVER 8 + !  C + NEXT DROP MADE> ! ;
: ADD-ROW  ( -- )
  EXPAND  TOTALS SUM> !  0 PIXELS  PNG-W @ 1- SKIP-X @ / 1+ FOR                         ( over from )
    DUP @ SUM> @ >R  DUP FF00FF AND R@ +!  8 RSHIFT FF00FF AND R@ 4 + +!  1 R> 8 + +!  SKIP-X @ 4 * +
    SWAP MAKE-W @ SKIP-X @ * + DUP PNG-W @ < 0= IF PNG-W @ - C SUM> +! THEN SWAP NEXT 2DROP ;
: A-ROW    ( -- ) 
  MAKE-W @ PNG-W @ =  MAKE-H @ PNG-H @ = AND IF EXPAND  PIXELS MADE> @ MAKE-W @ CELLS+ MADE> ! DROP EXIT THEN
  ROW-Y @ SKIP-Y @ U/MOD DROP 0= IF ADD-ROW THEN
  DOWN-BY @ MAKE-H @ + DUP PNG-H @ < 0= IF PNG-H @ - MAKE-ROW THEN DOWN-BY ! ;
: ROW-DONE ( -- )
  ROW @ 7 + DUP C@ 0 ROT C!  ROW @ 8 + ROW-N @ ROT UNFILTER
  A-ROW  PAUSE
  ROW @ ABOVE @ ROW ! ABOVE !  ABOVE @ ROW @ - LIFT !  0 ROW# !  1 ROW-Y +! ;
: ROWS>    ( a u -- ) \ what is unpacked
  BEGIN DUP WHILE  ROW-Y @ PNG-H @ < SURE
    2DUP ROW-N @ 1+ ROW# @ - MIN  DUP >R  ROW @ 7 + ROW# @ + SWAP DUP >R 2 RSHIFT CELLS+ R> 3 AND BYTES>  R@ ROW# +!
    R@ - SWAP R> + SWAP  ROW# @ ROW-N @ > IF ROW-DONE THEN REPEAT 2DROP ;
: PIXELS>  ( -- a u ) \ what is packed
  BEGIN PART> 49444154 = 0= IF 2DROP 0 0 EXIT THEN DUP 0= WHILE 2DROP REPEAT ;
: PNG-DRAW ( to -- ok? )
  MADE> !  BENCH ROW !  BENCH 20010 + ABOVE !  20010 LIFT !  0 ROW# !  0 ROW-Y !  0 DOWN-BY !
  ROW-SIZE ROW-N !  LANES DEPTH @ * 7 + 3 RSHIFT BACK-BY !
  PNG-W @ MAKE-W @ EVERY SKIP-X !  PNG-H @ MAKE-H @ EVERY SKIP-Y !  KIND @ 3 = IF PALETTE 100 FOR DUP @ FADED OVER ! 4 + NEXT DROP THEN
  BENCH 40020 ERASE  TOTALS MAKE-W @ C * ERASE  DATA> @ PNG> !  0 WHY# !
  ['] PIXELS> 'MORE !  ['] ROWS> 'SPILL !  UNPACK-MAX @ >R 7FFFFFFF UNPACK-MAX !
  1 ['] INFLATE CATCH DUP IF NIP THEN  R> UNPACK-MAX !
  ?DUP IF DUP TROUBLE = IF DROP 0 EXIT THEN THROW THEN  ROW-Y @ PNG-H @ =  ROW# @ 0= AND ;
NATIVE-OFF
DECIMAL
