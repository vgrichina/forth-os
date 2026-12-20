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
: DRAW      ( record -- )
  DUP 4 + @ R-X !  DUP 8 + @ R-Y !  DUP C + @ R-W !  DUP 10 + @ R-H !
  DUP 14 + @ INK!  DUP C@
  DUP 1 = IF R-X @ R-Y @ R-W @ R-H @ FILL-AREA THEN
  DUP 2 = IF OVER 1+ C@ R-FACE !  OVER 2 + W@ R-SIZE !  OVER DUP 18 + @ SWAP 1C + @ LETTERS THEN
  DUP 3 = IF EEEEEE INK! R-X @ R-Y @ R-W @ R-H @ FILL-AREA  BBBBBB INK! 1 FRAME THEN            \ only its place
  4 = IF 1C + @ FRAME ELSE DROP THEN ;
: PAINT-TO  ( a line w h x y -- )
  AT-Y ! AT-X ! ALL-H ! ALL-W ! BOX-LINE ! TO !
  FFFFFF INK!  AT-X @ AT-Y @ ALL-W @ ALL-H @ FILL-AREA
  AT-Y @ ALL-H @ PAINT-LIST FOR DUP DRAW 20 + NEXT DROP ;
NATIVE-OFF
