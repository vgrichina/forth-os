\ paint.fth: draws what is in PAINT-LIST, see layout.fth, into memory, with the letters of letters.fth.
\   PAINT-TO ( a line w h x y -- )  the page's rectangle at x y: 4 bytes a pixel, R G B FF, `line` bytes from one line
\                                   to the next; a and line are multiples of 4
\ All is cut to that rectangle, so that a page can be drawn in strips or in tiles.
HEX  NATIVE-ON
\ --- the two inner parts work on BOX, cells: to, its line, w, h, color, from, its line. w and h are not 0 ---
CREATE BOX 1C ALLOT
: BOX-LINE  ( -- a ) BOX 4 + ;
: BOX-W     ( -- a ) BOX 8 + ;
: BOX-H     ( -- a ) BOX C + ;
: BOX-INK   ( -- a ) BOX 10 + ;                                  \ as 4 bytes in memory
: BOX-FROM  ( -- a ) BOX 14 + ;                                  \ a byte a pixel, FF is all ink
: BOX-PITCH ( -- a ) BOX 18 + ;
: FILL-PLAIN ( box -- )
  @ BOX-H @ FOR  BOX-INK @ OVER BOX-W @ FOR 2DUP ! 4 + NEXT 2DROP  BOX-LINE @ + NEXT DROP ;
VARIABLE HOW                       \ much ink
: MIX-BYTE  ( to from -- )
  C@ HOW @ *  OVER C@ FF HOW @ - * +  DUP 80 + 8 RSHIFT + 80 + 8 RSHIFT  SWAP C! ;             \ / FF, rounded
: MIX       ( to ink -- )
  DUP FF = IF DROP BOX-INK @ SWAP ! EXIT THEN  HOW !
  4 FOR DUP R@ 1- + BOX-INK R@ 1- + MIX-BYTE NEXT DROP ;
: BLEND-PLAIN ( box -- )
  @ BOX-FROM @  BOX-H @ FOR                                     ( to from )
    2DUP BOX-W @ FOR DUP C@ ?DUP IF >R OVER R> MIX THEN  1+ SWAP 4 + SWAP NEXT 2DROP
    BOX-PITCH @ + SWAP BOX-LINE @ + SWAP NEXT 2DROP ;
VARIABLE 'FILL    ' FILL-PLAIN 'FILL !
VARIABLE 'BLEND   ' BLEND-PLAIN 'BLEND !                         \ others for some CPUs, see paint64.fth

\ --- cutting ---
VARIABLE TO   VARIABLE ALL-W   VARIABLE ALL-H   VARIABLE AT-X   VARIABLE AT-Y              \ what PAINT-TO was given
VARIABLE CUT-X   VARIABLE CUT-Y                                 \ so much is missing at the left and at the top
: CUT       ( at size all -- missing at' size' ) \ to 0 .. all
  >R 3FFFFFFF MIN OVER + R@ MIN 0 MAX  OVER 0 MIN NEGATE ROT 0 MAX R> MIN ROT OVER - 0 MAX ;
: AREA      ( x y w h -- f ) \ of the page, to BOX. Is any of it to be seen?
  ROT AT-Y @ - SWAP ALL-H @ CUT BOX-H ! SWAP CUT-Y !  BOX-LINE @ * >R
  SWAP AT-X @ - SWAP ALL-W @ CUT BOX-W ! SWAP CUT-X !  4 * R> + TO @ + BOX !
  BOX-W @ 0= BOX-H @ 0= OR 0= ;
: INK!      ( color -- ) \ 00RRGGBB
  DUP 10 RSHIFT FF AND  OVER FF00 AND OR  SWAP FF AND 10 LSHIFT OR  FF000000 OR  BOX-INK ! ;
: FILL-AREA ( x y w h -- ) AREA IF BOX 'FILL @ EXECUTE THEN ;

\ --- the records ---
VARIABLE R-X   VARIABLE R-Y   VARIABLE R-W   VARIABLE R-H   VARIABLE THIN
: FRAME     ( thickness -- )
  DUP R-W @ MIN R-H @ MIN THIN !
  R-X @ R-Y @ R-W @ THIN @ FILL-AREA   R-X @ R-Y @ R-H @ + THIN @ - R-W @ THIN @ FILL-AREA
  R-X @ R-Y @ THIN @ R-H @ FILL-AREA   R-X @ R-W @ + THIN @ - R-Y @ THIN @ R-H @ FILL-AREA DROP ;
: LETTER    ( g -- )
  >R  R-X @ R@ G-LEFT @ +  R-Y @ R@ G-TOP @ +  R@ G-W @  R@ G-H @  AREA IF
    R@ G-W @ DUP BOX-PITCH !  CUT-Y @ * CUT-X @ + R@ G-INK + BOX-FROM !  BOX 'BLEND @ EXECUTE THEN  R> DROP ;
VARIABLE R-FACE   VARIABLE R-SIZE
: LETTERS   ( a count -- )
  FOR  R-X @ R-SIZE @ - AT-X @ ALL-W @ + > IF R> 2DROP EXIT THEN                \ the rest is beyond the right edge
    DUP W@ R-FACE @ R-SIZE @
    R-X @ R-SIZE @ 2* + AT-X @ < 0= IF >R 2DUP R@ GLYPH-OF LETTER R> THEN ADVANCE R-X +!  2 + NEXT DROP ;

\ --- pictures: R G B A, the colors already times A, of any size. They fill R-W R-H; larger ones are smooth ---
VARIABLE 'PIXELS                   \ ( node -- a w h | 0 ) if we have them
: NO-PIXELS DROP 0 ;   ' NO-PIXELS 'PIXELS !
VARIABLE S-FROM   VARIABLE S-WIDE  \ the first pixel, and how many in a row
VARIABLE S-X   VARIABLE S-Y   VARIABLE S-W   VARIABLE S-H       \ the part that is shown
VARIABLE X-AT   VARIABLE X-STEP   VARIABLE Y-AT   VARIABLE Y-STEP     \ there, in 1/10000 of a pixel
: FITTED-IN ( fit -- ) \ 1: the box is full, the rest cut off; 2, 3: all of it is in the box; 0: stretched
  DUP 1 = IF DROP
    S-H @ R-W @ * R-H @ / 1 MAX S-W @ MIN  S-W @ R-H @ * R-W @ / 1 MAX S-H @ MIN
    S-H @ OVER - 2 / S-Y ! S-H !  S-W @ OVER - 2 / S-X ! S-W ! EXIT THEN
  IF S-W @ R-H @ * S-H @ / 1 MAX R-W @ MIN  S-H @ R-W @ * S-W @ / 1 MAX R-H @ MIN
    R-H @ OVER - 2 / R-Y +! R-H !  R-W @ OVER - 2 / R-X +! R-W ! THEN ;
: STEPS     ( from size to missing -- at step ) >R SWAP 10 LSHIFT SWAP /  SWAP 10 LSHIFT OVER R> * + OVER 1 RSHIFT +  SWAP ;
: OVER!     ( to p -- )
  DUP 18 RSHIFT DUP FF = IF DROP SWAP ! EXIT THEN  DUP 0= IF 2DROP DROP EXIT THEN
  DUP 7 RSHIFT + 100 SWAP - >R  OVER @ DUP FF00FF AND R@ * 8 RSHIFT FF00FF AND  SWAP 8 RSHIFT FF00FF AND R> * FF00FF00 AND OR + FF000000 OR SWAP ! ;
: SOURCE-ROW ( y -- a ) S-WIDE @ * 4 * S-FROM @ + ;
: NEAREST   ( to -- ) \ a row
  Y-AT @ 10 RSHIFT SOURCE-ROW  X-AT @  BOX-W @ FOR                                  ( to row x )
    2DUP 10 RSHIFT 4 * + @ >R  X-STEP @ +  ROT DUP R> OVER! 4 + ROT ROT NEXT 2DROP DROP ;
VARIABLE MUCH   VARIABLE ROW1   VARIABLE ROW2   VARIABLE DEEPER   VARIABLE LEFT1   VARIABLE RIGHT1   VARIABLE LAST-X
: BETWEEN2  ( p q n -- p' ) \ n of 100 is q; two colors at once
  MUCH !  2DUP FF00FF AND MUCH @ * SWAP FF00FF AND 100 MUCH @ - * + 8 RSHIFT FF00FF AND ROT ROT
  8 RSHIFT FF00FF AND MUCH @ * SWAP 8 RSHIFT FF00FF AND 100 MUCH @ - * + FF00FF00 AND OR ;
: FROM-TWO  ( x -- p ) 4 * DUP ROW1 @ + @ SWAP ROW2 @ + @ DEEPER @ BETWEEN2 ;
: HALF-LESS ( at first -- at' ) 10 LSHIFT SWAP 8000 - MAX ;
: SMOOTH    ( to -- ) \ a row, each from the four around it
  Y-AT @ S-Y @ HALF-LESS DUP 8 RSHIFT FF AND DEEPER !
  10 RSHIFT DUP SOURCE-ROW ROW1 !  1+ S-Y @ S-H @ + 1- MIN SOURCE-ROW ROW2 !  -1 LAST-X !
  X-AT @  BOX-W @ FOR                                                               ( to x )
    DUP S-X @ HALF-LESS DUP 10 RSHIFT DUP LAST-X @ = IF DROP ELSE
      DUP LAST-X !  DUP FROM-TWO LEFT1 !  1+ S-X @ S-W @ + 1- MIN FROM-TWO RIGHT1 ! THEN
    8 RSHIFT FF AND LEFT1 @ RIGHT1 @ ROT BETWEEN2  ROT DUP >R SWAP OVER! R> 4 + SWAP X-STEP @ + NEXT 2DROP ;
: PIXELS-ON ( a w h fit -- )
  >R S-H ! DUP S-W ! S-WIDE ! S-FROM !  0 S-X ! 0 S-Y !  R> FITTED-IN
  R-X @ R-Y @ R-W @ R-H @ AREA 0= IF EXIT THEN
  S-X @ S-W @ R-W @ CUT-X @ STEPS X-STEP ! X-AT !  S-Y @ S-H @ R-H @ CUT-Y @ STEPS Y-STEP ! Y-AT !
  BOX @ BOX-H @ FOR DUP X-STEP @ Y-STEP @ MIN 10000 < IF SMOOTH ELSE NEAREST THEN  Y-STEP @ Y-AT +!  BOX-LINE @ + NEXT DROP ;
: PICTURE   ( record -- ) \ or its gray place
  R-W @ 1- FFFF U< R-H @ 1- FFFF U< AND IF DUP 18 + @ 'PIXELS @ EXECUTE ?DUP IF >R ROT 14 + @ R> SWAP PIXELS-ON EXIT THEN THEN
  DROP  EEEEEE INK! R-X @ R-Y @ R-W @ R-H @ FILL-AREA  BBBBBB INK! 1 FRAME ;
CREATE ALL-OF 14 ALLOT             \ TO AT-X AT-Y ALL-W ALL-H as PAINT-TO was given them
: ONLY-IN   ( -- ) \ R-X R-Y R-W R-H: nothing beside it is touched by the records after this one
  ALL-OF 4 + @ >R  R-X @ R@ MAX DUP AT-X !  R-X @ R-W @ + ALL-OF C + @ R@ + MIN OVER - 0 MAX ALL-W !  R> - 4 *            ( bytes )
  ALL-OF 8 + @ >R  R-Y @ R@ MAX DUP AT-Y !  R-Y @ R-H @ + ALL-OF 10 + @ R@ + MIN OVER - 0 MAX ALL-H !  R> - BOX-LINE @ * +  ALL-OF @ + TO ! ;
: DRAW      ( record -- )
  DUP 4 + @ R-X !  DUP 8 + @ R-Y !  DUP C + @ R-W !  DUP 10 + @ R-H !
  DUP 14 + @ INK!  DUP C@
  DUP 1 = IF R-X @ R-Y @ R-W @ R-H @ FILL-AREA THEN
  DUP 2 = IF OVER 1+ C@ R-FACE !  OVER 2 + W@ R-SIZE !  OVER DUP 18 + @ SWAP 1C + @ LETTERS THEN
  DUP 3 = IF OVER PICTURE THEN
  DUP 5 = IF ONLY-IN THEN
  4 = IF 1C + @ FRAME ELSE DROP THEN ;
: PAINT-TO  ( a line w h x y -- )
  AT-Y ! AT-X ! ALL-H ! ALL-W ! BOX-LINE ! TO !
  TO @ ALL-OF !  AT-X @ ALL-OF 4 + !  AT-Y @ ALL-OF 8 + !  ALL-W @ ALL-OF C + !  ALL-H @ ALL-OF 10 + !
  OVER# @ 0= IF FFFFFF INK!  AT-X @ AT-Y @ ALL-W @ ALL-H @ FILL-AREA THEN                 \ what stays on the glass goes over the page
  AT-Y @ ALL-H @ PAINT-LIST FOR DUP DRAW 20 + NEXT DROP ;
NATIVE-OFF
