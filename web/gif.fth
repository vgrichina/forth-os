\ gif.fth: the first picture of a GIF file to pixels. After png.fth, whose rows it uses, and jpeg.fth (ZEROS).
\   a u GIF-OPEN ( -- w h | 0 0 )    as PNG-OPEN; then PNG-FOR; then   to GIF-DRAW ( -- ok? )
\ Every new code is the last one and the byte behind it, so what it stands for is there already: a code is only a place
\ among the pixels and a length. They are in SPARE, a byte each. Of a file that is cut short we show what there is.
HEX  NATIVE-ON
BENCH CONSTANT G-CODES                       \ 1000 times: where, how many
G-CODES 8000 + CONSTANT G-COLORS             \ 100 of them, as they are shown; 0, nothing, for those that are not there
VARIABLE G-PIXELS   VARIABLE G-DONE          \ the pixels, and how many are there
VARIABLE GIF-X   VARIABLE GIF-Y   VARIABLE GIF-W   VARIABLE GIF-H      \ the place of this picture in the whole
VARIABLE G-LACED?   VARIABLE G-CLEAR         \ rows in four turns? the color that is nothing, or -1
VARIABLE G-KIND                              \ of an extension
: G-TWO    ( a -- n ) COUNT SWAP C@ 8 LSHIFT OR ;
: G-NEXT   ( n -- a ) \ so many bytes of the file
  PNG> @ SWAP  PNG-END @ PNG> @ - OVER < 0= SURE  PNG> +! ;
: G-PALETTE ( flags -- ) \ 80: there is one, 7: how large
  DUP 80 AND 0= IF DROP EXIT THEN  2 SWAP 7 AND LSHIFT DUP 3 * G-NEXT SWAP  G-COLORS 400 ZEROS
  G-COLORS SWAP FOR OVER @ FF000000 OR OVER ! 4 + SWAP 3 + SWAP NEXT 2DROP ;
: G-HEAD   ( -- ) \ up to the packed pixels
  D G-NEXT  DUP NUM4 47494638 = SURE  DUP 6 + G-TWO PNG-W !  DUP 8 + G-TWO PNG-H !  A + C@ G-PALETTE  -1 G-CLEAR !
  BEGIN 1 G-NEXT C@ DUP 2C = 0= WHILE  21 = SURE  1 G-NEXT C@ G-KIND !
    BEGIN 1 G-NEXT C@ DUP WHILE DUP G-NEXT SWAP 3 > G-KIND @ F9 = AND IF DUP C@ 1 AND IF 3 + C@ G-CLEAR ! 0 THEN THEN DROP REPEAT DROP
  REPEAT DROP
  9 G-NEXT  DUP G-TWO GIF-X !  DUP 2 + G-TWO GIF-Y !  DUP 4 + G-TWO GIF-W !  DUP 6 + G-TWO GIF-H !  8 + C@ DUP 40 AND G-LACED? !  G-PALETTE
  GIF-W @ 0= GIF-H @ 0= OR 0= SURE  PNG-W @ GIF-W @ GIF-X @ + MAX PNG-W !  PNG-H @ GIF-H @ GIF-Y @ + MAX PNG-H !
  PNG-W @ 4001 < PNG-H @ 4001 < AND 0= IF S" a picture that is too large" COMPLAIN THEN ;
: GIF-OPEN ( a u -- w h | 0 0 ) ['] G-HEAD OPENED ;

\ --- codes, the lowest bit first, in pieces of up to FF bytes ---
VARIABLE G-REST   VARIABLE G-BITS   VARIABLE G-BIT#   VARIABLE G-SIZE           \ left of the piece; bits; the length of a code now
VARIABLE G-FRESH   VARIABLE G-NEW            \ the code for a fresh start, behind it that for the end; the next new code
VARIABLE G-AT   VARIABLE G-LONG              \ what the last code stands for
: G-BYTE   ( -- c | -1 )
  PNG> @ PNG-END @ U< 0= IF -1 EXIT THEN
  G-REST @ 0= IF PNG> @ C@ DUP 0= IF 1- EXIT THEN G-REST ! 1 PNG> +!  PNG> @ PNG-END @ U< 0= IF -1 EXIT THEN THEN
  PNG> @ C@  1 PNG> +!  -1 G-REST +! ;
: G-CODE   ( -- code )
  BEGIN G-BIT# @ G-SIZE @ < WHILE G-BYTE DUP 0< IF DROP G-FRESH @ 1+ EXIT THEN G-BIT# @ LSHIFT G-BITS +! 8 G-BIT# +! REPEAT
  G-BITS @ DUP G-SIZE @ RSHIFT G-BITS !  1 G-SIZE @ LSHIFT 1- AND  G-SIZE @ NEGATE G-BIT# +! ;
: G-AGAIN  ( -- ) G-FRESH @ 2 + G-NEW !  0 G-LONG !  1 BEGIN 1+ 1 OVER LSHIFT G-FRESH @ > UNTIL G-SIZE ! ;
: G-NEW!   ( -- ) \ the last one and a byte more
  G-LONG @ 0= G-NEW @ FFF > OR IF EXIT THEN
  G-NEW @ 8 * G-CODES + G-AT @ OVER !  G-LONG @ 1+ SWAP 4 + !  1 G-NEW +!  1 G-SIZE @ LSHIFT G-NEW @ = G-SIZE @ C < AND 1 AND G-SIZE +! ;
: G-PUT    ( code -- )
  G-NEW!  G-PIXELS @ G-DONE @ +                                                 ( code to )
  OVER G-FRESH @ < IF 2DUP C! NIP G-AT ! 1 G-LONG ! 1 G-DONE +! EXIT THEN
  SWAP DUP G-NEW @ < SURE  8 * G-CODES + DUP @ SWAP 4 + @ G-LONG !              ( to from )
  OVER G-AT !  SWAP G-LONG @ GIF-W @ GIF-H @ * G-DONE @ - MIN DUP G-DONE +! BYTES> ;
: G-UNPACK ( -- )
  1 G-NEXT C@ DUP 1- 8 U< SURE  1 SWAP LSHIFT G-FRESH !  0 G-REST ! 0 G-BITS ! 0 G-BIT# !  0 G-DONE !
  GIF-W @ GIF-H @ * SPARE, G-PIXELS !  G-AGAIN
  BEGIN G-DONE @ GIF-W @ GIF-H @ * < WHILE G-CODE  G-DONE @ ?PAUSE
    DUP G-FRESH @ - DUP 1 = IF 2DROP EXIT THEN IF G-PUT ELSE DROP G-AGAIN THEN REPEAT ;

: G-ROW#   ( y -- n ) \ as which one it came: first all 8th, then those in the middle, and so on
  G-LACED? @ 0= IF EXIT THEN  DUP 7 AND 0= IF 3 RSHIFT EXIT THEN
  DUP 7 AND 4 = IF 3 RSHIFT GIF-H @ 7 + 3 RSHIFT + EXIT THEN
  DUP 1 AND 0= IF 2 RSHIFT GIF-H @ 7 + 3 RSHIFT + GIF-H @ 3 + 3 RSHIFT + EXIT THEN
  1 RSHIFT GIF-H @ 1+ 1 RSHIFT + ;
: GIF-ROW  ( -- ) \ to PIXELS
  PIXELS PNG-W @ 4 * ZEROS  ROW-Y @ GIF-Y @ - DUP GIF-H @ U< 0= IF DROP EXIT THEN
  G-ROW# GIF-W @ * DUP G-PIXELS @ +  G-DONE @ ROT - 0 MAX GIF-W @ MIN  GIF-X @ 4 * PIXELS + SWAP
  FOR OVER C@ 4 * G-COLORS + @ OVER ! 4 + SWAP 1+ SWAP NEXT 2DROP ;
: G-DRAW   ( to -- to )
  G-UNPACK  G-CLEAR @ 0< 0= IF 0 G-CLEAR @ 4 * G-COLORS + ! THEN
  DUP ['] GIF-ROW ROWS-TO  ALL-ROWS ;
: GIF-DRAW ( to -- ok? ) ['] G-DRAW FINE? NIP ;
NATIVE-OFF
DECIMAL
