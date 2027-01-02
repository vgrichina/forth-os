\ svg.fth: SVG pictures, a useful part of them: logos and icons. After css.fth (it reads the values) and jpeg.fth.
\   a u SVG-OPEN ( -- w h | 0 0 )     its size in pixels of CSS; a drawing may be made in any other
\   place SVG-HERE ( -- w h | 0 0 )   the same for an <svg> in the page
\   w h SVG-BOX ( -- )                for a box of so many pixels, then PNG-FOR
\   to SVG-DRAW ( -- ok? )            as PNG-DRAW
\ Known: path rect circle ellipse line polyline polygon g use symbol; viewBox, transform, fill, stroke with its joins and ends,
\ opacity, currentColor; as attributes, in style="", and in <style> for one .class, #id or name. Of a gradient the first color.
\ Not known: text, images, clip paths, masks, patterns, filters, dashes, markers, other selectors, moving ones. A line is as wide in
\ all directions, also after scale(2 1), and opacity counts for each fill and line, not for all of them together.
\ Factors have 16 bits behind the point, coordinates 12, places in the picture 8. The text comes from strangers: each step of the
\ work is paid for from S-WORK, and when that is gone the drawing stays as it is.
HEX  NATIVE-ON
: S*       ( n m -- n*m ) 2DUP XOR >R  ABS SWAP ABS UM* 10 LSHIFT SWAP 10 RSHIFT OR  R> 0< IF NEGATE THEN ;     \ one with 16 bits
: S/       ( n m -- n/m ) \ with 16 bits
  2DUP XOR >R  ABS SWAP ABS SWAP  OVER F RSHIFT OVER U< IF 10000 SWAP U*/ ELSE 2DROP 7FFFFFFF THEN  R> 0< IF NEGATE THEN ;
VARIABLE S-U
: S-ROOT   ( u -- root ) S-U !  0 10 FOR 1 R@ 1- LSHIFT OVER +  S-U @ OVER DUP * U< IF DROP ELSE NIP THEN NEXT ;
: S-SQRT   ( n -- root ) \ with 16 bits
  8 BEGIN OVER 40000000 U< OVER 0= 0= AND WHILE 1- SWAP 2 LSHIFT SWAP REPEAT  SWAP S-ROOT SWAP LSHIFT ;
: S-HALF   ( n -- n' ) 80000000 + 1 RSHIFT 40000000 - ;
: S-FOURTH ( n -- n' ) 80000000 + 4 RSHIFT 8000000 - ;           \ from 12 bits to 8, from 16 to 12
: S-FARTHER ( x y -- n ) ABS SWAP ABS MAX ;
: S-UNIT   ( x y -- x' y' ) \ the same way, but 1 long
  2DUP OR 0= IF EXIT THEN
  BEGIN 2DUP S-FARTHER 4000 < WHILE 2* SWAP 2* SWAP REPEAT
  BEGIN 2DUP S-FARTHER 7FFF > WHILE S-HALF SWAP S-HALF SWAP REPEAT
  2DUP DUP * SWAP DUP * + S-ROOT >R  R@ S/ SWAP R> S/ SWAP ;
: S-SINE   ( degrees -- n ) \ both with 16 bits
  1680000 MOD 1680000 + 1680000 MOD  DUP 10E0000 > IF 1680000 - THEN  DUP 5A0000 > IF B40000 SWAP - THEN
  DUP ABS 477D1A9 UM* NIP  SWAP 0< IF NEGATE THEN                                                  ( x )
  DUP DUP S* >R  10000 R@ 38E S* -  R@ 618 S* S* 10000 SWAP -  R@ CCD S* S* 10000 SWAP -  R> 2AAB S* S* 10000 SWAP - S* ;

NATIVE-OFF   \ what is not done for each pixel need not be fast, but small
\ --- numbers, from the text that css.fth reads ---
VARIABLE S-BAD                     \ something is wrong in a path: it ends there
: S-PAST   ( -- ) PAST-BLANKS P@ 2C = IF P+ PAST-BLANKS THEN ;
: S-DIGITS ( most -- n ) 0 BEGIN P@ 30 - DUP A U< WHILE P+ SWAP A * + OVER MIN REPEAT DROP NIP ;
VARIABLE S-PART   VARIABLE S-OF    \ what is behind the point, in so many parts
: S-TENS   ( n -- n' ) \ 1e5 and 1e-5, but not 1em
  P@ 20 OR 65 = 0= IF EXIT THEN  P2@ DUP 30 3A WITHIN OVER 2B = OR SWAP 2D = OR 0= IF EXIT THEN
  P+ P@ 2D =  P@ 30 < IF P+ THEN  9 S-DIGITS FOR SWAP OVER IF A / ELSE CCCCCC0 MIN A * THEN SWAP NEXT DROP ;
: S-NUMBER ( bits -- n ) \ so many behind the point; 0 and S-BAD if there is none
  S-PAST NUMBER-HERE? 0= IF DROP -1 S-BAD ! 0 EXIT THEN
  P@ DUP 2D = SWAP 2B = OVER OR IF P+ THEN  >R                                                     ( bits ; minus? )
  3FFFFFFF OVER RSHIFT S-DIGITS  0 S-PART !  1 S-OF !                                              ( bits whole )
  P@ 2E = IF P+ BEGIN P@ 30 - DUP A U< WHILE P+  S-OF @ 989680 < IF S-PART @ A * + S-PART ! S-OF @ A * S-OF ! ELSE DROP THEN REPEAT DROP THEN
  OVER LSHIFT  1 ROT LSHIFT S-PART @ SWAP S-OF @ U*/ +                                             ( n )
  S-TENS
  R> IF NEGATE THEN ;

\ --- where we are: each element has its own of these, from the one around it ---
50 CONSTANT S-STATE                \ 6 cells: a point x y is shown at 0 x + 8 y + 10, 4 x + C y + 14
18 CONSTANT .S-FILL   1C CONSTANT .S-LINE          \ colors as in CSS, -1 none, 1000000 that of the text
20 CONSTANT .S-FILLED   24 CONSTANT .S-LINED   28 CONSTANT .S-CLEAR    \ how much of them is seen, of 100, and of all that is in it
2C CONSTANT .S-WIDE   30 CONSTANT .S-ODD   34 CONSTANT .S-ENDS   38 CONSTANT .S-JOINS   3C CONSTANT .S-INK   40 CONSTANT .S-OFF   44 CONSTANT .S-MITER
28 CONSTANT S-DEEPEST   CREATE S-STATES S-STATE S-DEEPEST * ALLOT   VARIABLE S-NOW   VARIABLE S-WORK
: S-S      ( n -- value ) S-NOW @ + @ ;
: S-S!     ( value n -- ) S-NOW @ + ! ;
CREATE S-T 18 ALLOT                \ what is done to a point before that: 6 cells, too
: S-T@     ( n -- value ) S-T + @ ;
: S-BY     ( -- ) \ both together
  4 S-T@ 0 S-T@  2DUP 0 S-S S* SWAP 8 S-S S* + >R  4 S-S S* SWAP C S-S S* + >R
  C S-T@ 8 S-T@  2DUP 0 S-S S* SWAP 8 S-S S* + >R  4 S-S S* SWAP C S-S S* + >R
  14 S-T@ 10 S-T@  2DUP 0 S-S S* SWAP 8 S-S S* + 10 S-S + >R  4 S-S S* SWAP C S-S S* + 14 S-S + 14 S-S!
  R> 10 S-S!  R> C S-S!  R> 8 S-S!  R> 4 S-S!  R> 0 S-S! ;
: S-PLAIN  ( sx sy -- ) S-T 18 ZEROS  S-T C + !  S-T ! ;
: S-SHIFT  ( x y -- ) 10000 10000 S-PLAIN  S-T 14 + !  S-T 10 + !  S-BY ;
VARIABLE S-MX   VARIABLE S-MY
: S-NEAR   ( n -- n ) -3FFFFF MAX 3FFFFF MIN ;
: S-MAP    ( x y -- x' y' ) \ to where it is in the picture
  S-MY ! S-MX !  S-MX @ 0 S-S S* S-MY @ 8 S-S S* + 10 S-S + S-FOURTH S-NEAR  S-MX @ 4 S-S S* S-MY @ C S-S S* + 14 S-S + S-FOURTH S-NEAR ;
CREATE S-ARGS 18 ALLOT   VARIABLE S-ARGS#
: S-ARG    ( n -- value ) DUP S-ARGS# @ < IF 4 * S-ARGS + @ ELSE DROP 0 THEN ;
: S-TURN   ( degrees -- ) DUP 5A0000 + S-SINE DUP S-PLAIN  S-SINE DUP S-T 4 + ! NEGATE S-T 8 + !  S-BY ;
: S-SLANT  ( degrees -- n ) DUP S-SINE SWAP 5A0000 + S-SINE S/ ;
: S-TRANSFORM ( -- )
  0 S-BAD !  BEGIN S-PAST IDENT DUP WHILE  PAST-BLANKS P@ 28 = 0= IF 2DROP EXIT THEN  P+  0 S-ARGS# !
    BEGIN S-PAST P@ DUP 29 = 0= AND S-ARGS# @ 6 < AND WHILE 10 S-NUMBER S-ARGS# @ 4 * S-ARGS + !  1 S-ARGS# +!  S-BAD @ IF 2DROP EXIT THEN REPEAT
    P@ 29 = IF P+ THEN  10000 10000 S-PLAIN
    S" translate0 scale1 rotate2 matrix3 skewx4 skewy5" MAPPED 0= IF EXIT THEN
    DUP 0= IF 0 S-ARG S-FOURTH 1 S-ARG S-FOURTH S-SHIFT ELSE
    DUP 1 = IF 0 S-ARG  S-ARGS# @ 1 > IF 1 S-ARG ELSE DUP THEN S-PLAIN S-BY ELSE
    DUP 2 = IF 1 S-ARG S-FOURTH 2 S-ARG S-FOURTH 2DUP S-SHIFT  0 S-ARG S-TURN  NEGATE SWAP NEGATE SWAP S-SHIFT ELSE
    DUP 3 = IF 6 FOR R@ 1- S-ARG R@ 5 < 0= IF S-FOURTH THEN R@ 1- 4 * S-T + ! NEXT S-BY ELSE
    0 S-ARG S-SLANT OVER 4 = IF S-T 8 + ELSE S-T 4 + THEN !  S-BY THEN THEN THEN THEN DROP REPEAT 2DROP ;

: S-PUSH   ( -- ) S-NOW @ DUP S-STATE + DUP S-STATES S-STATE S-DEEPEST * + = IF 0 S-WORK ! 2DROP ELSE DUP S-NOW ! S-STATE MOVE THEN ;
: S-POP    ( -- ) S-NOW @ S-STATE - S-NOW ! ;

NATIVE-ON
\ --- edges: where one crosses a row, all right of it changes by 1000, up or down. Each row is crossed 16 times.
\ Summed up from the left that says how much of a pixel is in the shape ---
VARIABLE S-SHEET   VARIABLE S-ACROSS                   \ a cell for each pixel, and for one more in each row
VARIABLE S-LEFT   VARIABLE S-RIGHT   VARIABLE S-TOP   VARIABLE S-LOW   \ where edges are, rows in 1/16
VARIABLE S-PX   VARIABLE S-PY      \ where the last one ended
VARIABLE S-X0   VARIABLE S-Y0   VARIABLE S-X1   VARIABLE S-Y1   VARIABLE S-SIGN   VARIABLE S-STEP   VARIABLE S-AT-X
: S-MIN!   ( n a -- ) DUP >R @ MIN R> ! ;
: S-MAX!   ( n a -- ) DUP >R @ MAX R> ! ;
: S-ROW    ( y -- row ) 7 + S-FOURTH ;                 \ the first crossing not above it
: S-NO-EDGES ( -- ) 7FFFFFFF DUP S-LEFT ! S-TOP !  0 S-RIGHT !  0 S-LOW ! ;
: S-CROSS  ( row -- )
  S-AT-X @ 0 MAX  DUP 10 RSHIFT DUP MAKE-W @ < 0= IF 2DROP DROP EXIT THEN                          ( row x column )
  ROT 4 RSHIFT S-ACROSS @ * + 4 * S-SHEET @ +  SWAP 8 RSHIFT FF AND S-SIGN @ *                    ( cell part )
  2DUP SWAP 4 + +!  S-SIGN @ 100 * SWAP - SWAP +! ;
: S-EDGE   ( x y -- ) \ to there
  S-PX @ S-X0 !  S-PY @ S-Y0 !  2DUP S-Y1 ! S-X1 !  S-PY ! S-PX !  -1 S-WORK +!
  S-Y0 @ S-Y1 @ > IF -1 S-X0 @ S-X1 @ S-X0 ! S-X1 !  S-Y0 @ S-Y1 @ S-Y0 ! S-Y1 ! ELSE 1 THEN S-SIGN !
  S-Y0 @ S-ROW 0 MAX  S-Y1 @ S-ROW MAKE-H @ 10 * MIN  2DUP < 0= IF 2DROP EXIT THEN                 ( row end )
  S-X0 @ S-X1 @ MAX S-RIGHT S-MAX!  S-X0 @ S-X1 @ MIN DUP MAKE-W @ 8 LSHIFT < 0= IF DROP 2DROP EXIT THEN  S-LEFT S-MIN!
  DUP S-LOW S-MAX!  OVER S-TOP S-MIN!  OVER - DUP NEGATE S-WORK +!                                 ( row n )
  S-X1 @ S-X0 @ - S-Y1 @ S-Y0 @ - S/ DUP S-FOURTH S-STEP !                                         ( row n slope )
  ROT DUP >R 10 * 8 + S-Y0 @ - 8 LSHIFT S* S-X0 @ 100 * + S-AT-X !  R> SWAP
  FOR DUP S-CROSS 1+ S-STEP @ S-AT-X +! NEXT DROP ;

VARIABLE S-PAGE-END                \ the page's own TXT-END
: S-PAUSE  ( -- ) \ the others may look at the page
  TXT-END @  S-PAGE-END @ TXT-END !  S-WORK @ ?PAUSE  TXT-END ! ;

\ --- the sum: it goes over what is there, and the sheet is empty again ---
VARIABLE S-RB   VARIABLE S-GA   VARIABLE S-SHARE   VARIABLE S-ODD?   VARIABLE S-SUM   VARIABLE S-SEEN
: S-OVER   ( pixel -- )
  >R  100 S-SEEN @ -  R@ @ FF00FF AND OVER * S-RB @ S-SEEN @ * + 800080 + 8 RSHIFT FF00FF AND
  SWAP R@ @ 8 RSHIFT FF00FF AND * S-GA @ S-SEEN @ * + 800080 + FF00FF00 AND OR R> ! ;
: S-SEEN!  ( sum -- )
  ABS  S-ODD? @ IF 1FFF AND DUP 1000 > IF 2000 SWAP - THEN ELSE 1000 MIN THEN  S-SHARE @ * C RSHIFT S-SEEN ! ;
: S-ROW-SUM ( pixel cell n -- )
  0 S-SUM !  0 S-SEEN !
  FOR DUP @ ?DUP IF S-SUM @ + DUP S-SUM ! S-SEEN!  0 OVER ! THEN  4 + SWAP
    S-SEEN @ DUP IF 100 = IF S-RB @ S-GA @ 8 LSHIFT OR OVER ! ELSE DUP S-OVER THEN ELSE DROP THEN  4 + SWAP NEXT 2DROP ;
VARIABLE S-TO                      \ the pixels
VARIABLE S-GRAD?   0 S-GRAD? !     \ vertical linearGradient active for fill
CREATE S-GS 40 ALLOT   VARIABLE S-#GS   VARIABLE S-GY0   VARIABLE S-GYD
VARIABLE S-C1   VARIABLE S-C2   VARIABLE S-F
: S-COLOR! ( rgb -- )
  DUP 1000000 = IF DROP .S-INK S-S THEN
  DUP 10 RSHIFT FF AND OVER FF AND 10 LSHIFT OR S-RB !  8 RSHIFT FF AND FF0000 OR S-GA ! ;
: S-CH     ( shift -- c ) >R  S-C1 @ R@ RSHIFT FF AND  S-C2 @ R> RSHIFT FF AND OVER - S-F @ * 100 / + 0 MAX FF MIN ;
: S-GRAD-AT ( t -- rgb ) \ t in 0..100
  0 BEGIN DUP 1+ S-#GS @ < IF 2DUP 1+ 8 * S-GS + @ < 0= ELSE 0 THEN WHILE 1+ REPEAT
  DUP 1+ S-#GS @ = IF NIP 8 * S-GS + 4 + @ EXIT THEN
  8 * S-GS + >R  R@ @ - 0 MAX 100 * R@ 8 + @ R@ @ - 1 MAX / 100 MIN S-F !
  R@ 4 + @ S-C1 !  R> C + @ S-C2 !
  10 S-CH 10 LSHIFT  8 S-CH 8 LSHIFT OR  0 S-CH OR ;
: S-PAINT  ( color share odd? -- )
  S-ODD? !  .S-CLEAR S-S * 8 RSHIFT S-SHARE !  S-COLOR!
  S-RIGHT @ 0 MAX 8 RSHIFT 2 + MAKE-W @ MIN  S-LEFT @ 0 MAX 8 RSHIFT DUP S-LEFT !  - 0 MAX S-RIGHT !
  S-LOW @ F + 4 RSHIFT S-TOP @ 4 RSHIFT  2DUP - 1 MAX S-GYD !  DUP S-GY0 !
  BEGIN 2DUP > WHILE  S-RIGHT @ NEGATE S-WORK +!  S-PAUSE                                     ( end row )
    S-GRAD? @ IF DUP S-GY0 @ - 100 * S-GYD @ / 100 MIN S-GRAD-AT S-COLOR! THEN
    DUP MAKE-W @ * S-LEFT @ + 4 * S-TO @ +  OVER S-ACROSS @ * S-LEFT @ + 4 * S-SHEET @ +  S-RIGHT @ S-ROW-SUM
    1+ 0 OVER S-ACROSS @ * 1- 4 * S-SHEET @ + ! REPEAT 2DROP  0 S-GRAD? !  S-NO-EDGES ;

\ --- a path: its lines are edges if it is filled, and its points are kept if it has a line around it ---
4000 CONSTANT S-MOST               \ points: x * 2 + 1 for the first of a piece, y * 2 + 1 there if it is closed, and elsewhere if a curve goes on through it
VARIABLE S-POINTS   VARIABLE S-#   VARIABLE S-FIRST-AT   VARIABLE S-FILLS?   VARIABLE S-LINES?
VARIABLE S-CX   VARIABLE S-CY   VARIABLE S-SX   VARIABLE S-SY   \ where we are, and where the piece began
VARIABLE S-HX   VARIABLE S-HY   VARIABLE S-NEW?                 \ the latter in the picture; must a new piece begin?
VARIABLE S-THROUGH   0 S-THROUGH !
: S-KEEP   ( x y first -- )
  S-LINES? @ 0= S-# @ S-MOST = OR IF 2DROP DROP EXIT THEN  ROT 2* OR  S-# @ 8 * S-POINTS @ + SWAP OVER !  4 + SWAP 2* S-THROUGH @ OR SWAP !  1 S-# +! ;
: S-GO     ( x y -- ) 2DUP S-FILLS? @ IF S-EDGE ELSE S-PY ! S-PX ! THEN  0 S-KEEP ;       \ in the picture
: S-BACK   ( -- ) S-FILLS? @ IF S-HX @ S-HY @ S-EDGE THEN ;             \ what is filled is always closed
: S-MOVE   ( x y -- )
  S-BACK  2DUP S-CY ! S-CX !  2DUP S-SY ! S-SX !  S-MAP 2DUP S-HY ! S-HX !  2DUP S-PY ! S-PX !  S-# @ S-FIRST-AT !  1 S-KEEP  0 S-NEW? ! ;
: S-START? ( -- ) S-NEW? @ IF S-CX @ S-CY @ S-MOVE THEN ;
: S-LINE   ( x y -- ) S-START?  2DUP S-CY ! S-CX !  S-MAP S-GO ;
: S-SHUT   ( -- )
  S-START?  S-HX @ S-HY @ S-GO  S-FIRST-AT @ S-# @ < IF S-FIRST-AT @ 8 * S-POINTS @ + 4 + DUP @ 1 OR SWAP ! THEN
  S-SX @ S-CX ! S-SY @ S-CY !  -1 S-NEW? ! ;
: S-FRESH  ( filled? -- ) S-FILLS? !  S-NO-EDGES  0 S-# !  0 DUP S-CX ! DUP S-CY ! DUP S-HX ! DUP S-HY ! DUP S-PX ! S-PY !  -1 S-NEW? ! ;
CREATE S-Q 20 ALLOT                \ a curve: four points in the picture
CREATE S-FACTORS 18 ALLOT          \ for x and for y, of t, of its square and of its cube
VARIABLE S-HOW-WIDE                \ of the line around it
: S-FACTORS! ( q to -- )
  >R  DUP 8 + @ OVER @ - 3 *  DUP R@ !  OVER 10 + @ ROT DUP >R 8 + @ - 3 * OVER - R> SWAP           ( c q b )
  DUP R@ 4 + !  SWAP DUP 18 + @ SWAP @ - SWAP - SWAP - R> 8 + ! ;
: S-AT     ( t q factors -- n ) \ where the curve is after t of it
  SWAP >R >R  DUP DUP R@ 8 + @ S* R@ 4 + @ + S* R> @ + S* R> @ + ;
: S-BEND   ( q -- n ) DUP @ OVER 8 + @ 2* - OVER 10 + @ + ABS  SWAP DUP 8 + @ OVER 10 + @ 2* - SWAP 18 + @ + ABS MAX ;
: S-CURVE  ( x y x y x y -- )
  S-START?  2DUP S-CY ! S-CX !  3 FOR S-MAP R@ 8 * S-Q + ROT OVER ! 4 + ! NEXT  S-PX @ S-Q !  S-PY @ S-Q 4 + !
  S-Q S-FACTORS S-FACTORS!  S-Q 4 + S-FACTORS C + S-FACTORS!
  S-Q S-BEND S-Q 4 + S-BEND MAX  DUP IF S-HOW-WIDE @ + THEN 8 / S-ROOT 2 + 60 MIN                  ( pieces )
  DUP BEGIN 1- DUP WHILE 2DUP - 10000 * ROT DUP >R ROT ROT R> /                                    ( n left t )
    DUP S-Q S-FACTORS S-AT SWAP S-Q 4 + S-FACTORS C + S-AT  1 S-THROUGH ! S-GO 0 S-THROUGH ! REPEAT 2DROP  S-Q 18 + @ S-Q 1C + @ S-GO ;
VARIABLE S-VX   VARIABLE S-VY
: S-THIRDS ( from to -- n ) OVER - AAAB S* + ;
: S-ARCH   ( x y x y -- ) \ a curve with only one point that bends it
  2SWAP S-VY ! S-VX !  2DUP >R >R  S-CX @ S-VX @ S-THIRDS S-CY @ S-VY @ S-THIRDS  2SWAP S-VY @ S-THIRDS SWAP S-VX @ S-THIRDS SWAP  R> R> S-CURVE ;

NATIVE-OFF   \ what is not done for each pixel need not be fast, but small
\ --- parts of an ellipse: a circle 1 large, made wide, turned and moved ---
VARIABLE S-RX   VARIABLE S-RY   VARIABLE S-COS   VARIABLE S-SIN   VARIABLE S-OX   VARIABLE S-OY
VARIABLE S-UX   VARIABLE S-UY   VARIABLE S-KX   VARIABLE S-KY   VARIABLE S-WAY    \ from here to there on it, 1: as the hands of a clock
: S-OUT    ( x y -- x' y' ) \ from the circle
  S-RY @ S* SWAP S-RX @ S*  2DUP S-COS @ S* SWAP S-SIN @ S* - S-OX @ + >R  S-SIN @ S* SWAP S-COS @ S* + S-OY @ + R> SWAP ;
: S-ASIDE  ( x y -- x' y' ) S-WAY @ * NEGATE SWAP S-WAY @ * ;   \ a quarter further
: S-BOW    ( x y k -- ) \ there by one curve; k: how far the points are that bend it
  >R S-KY ! S-KX !  S-UX @ S-UY @ S-ASIDE R@ S* S-UY @ + SWAP R@ S* S-UX @ + SWAP S-OUT
  S-KX @ S-KY @ S-ASIDE R@ S* S-KY @ SWAP - SWAP R> S* S-KX @ SWAP - SWAP S-OUT
  S-KX @ DUP S-UX !  S-KY @ DUP S-UY !  S-OUT S-CURVE ;
: S-QUARTER ( -- ) S-UX @ S-UY @ S-ASIDE 8D63 S-BOW ;
: S-UPRIGHT ( rx ry -- ) S-RY ! S-RX !  10000 S-COS ! 0 S-SIN ! 1 S-WAY !  0 S-UX ! -10000 S-UY ! ;
: S-ELLIPSE ( x y rx ry -- ) S-UPRIGHT S-OY ! S-OX !  S-UX @ S-UY @ S-OUT S-MOVE  4 FOR S-QUARTER NEXT S-SHUT ;
VARIABLE S-GX   VARIABLE S-GY   VARIABLE S-GW   VARIABLE S-GH
: S-RECT   ( rx ry -- ) \ of S-GX and so on
  S-UPRIGHT  S-GX @ S-RX @ + S-GY @ S-MOVE
  4 FOR S-GX @ R@ 3 < IF S-RX @ ELSE S-GW @ S-RX @ - THEN + S-OX !  S-GY @ R@ 1 = R@ 4 = OR IF S-RY @ ELSE S-GH @ S-RY @ - THEN + S-OY !
    S-UX @ S-UY @ S-OUT S-LINE S-QUARTER NEXT S-SHUT ;
VARIABLE S-EX   VARIABLE S-EY   VARIABLE S-BIG   VARIABLE S-HIGH
: S-LONG   ( x y -- n ) 2DUP S-UNIT ROT S* >R S* R> + ;
: S-ARC    ( rx ry rotation large? right? x y -- ) \ around the middle of a circle through both ends
  S-START?  S-GY ! S-GX !  IF 1 ELSE -1 THEN S-WAY !  0= 0= S-BIG !  DUP S-SINE S-SIN !  5A0000 + S-SINE S-COS !  ABS S-RY !  ABS S-RX !
  S-GX @ S-CX @ - S-HALF S-GW !  S-GY @ S-CY @ - S-HALF S-GH !
  S-RX @ 0= S-RY @ 0= OR S-GW @ S-GH @ OR 0= OR IF S-GX @ S-GY @ S-LINE EXIT THEN
  S-GW @ S-COS @ S* S-GH @ S-SIN @ S* + S-RX @ S/ S-EX !  S-GH @ S-COS @ S* S-GW @ S-SIN @ S* - S-RY @ S/ S-EY !     \ half of the way, on the circle
  S-CX @ S-GW @ + S-OX !  S-CY @ S-GH @ + S-OY !
  S-EX @ S-EY @ S-FARTHER 20000 < IF S-EX @ DUP S* S-EY @ DUP S* + ELSE 80000 THEN                 ( its square )
  DUP 10000 > IF DROP S-EX @ S-EY @ S-LONG  DUP S-RX @ S* S-RX !  DUP S-RY @ S* S-RY !  DUP S-EX @ SWAP S/ S-EX !  S-EY @ SWAP S/ S-EY !  0       \ too small: larger
    ELSE 10000 SWAP - S-SQRT THEN  S-BIG @ S-WAY @ 1 = = IF NEGATE THEN S-HIGH !
  S-EX @ S-EY @ S-UNIT S-HIGH @ S* NEGATE SWAP S-HIGH @ S*                                                   ( the middle )
  2DUP S-EY @ + NEGATE S-UY !  S-EX @ + NEGATE S-UX !  2DUP S-EY @ SWAP - S-EY !  S-EX @ SWAP - S-EX !  S-OUT S-OY ! S-OX !
  S-BIG @ IF S-QUARTER S-QUARTER THEN  S-UX @ S-EX @ S* S-UY @ S-EY @ S* + 0< IF S-QUARTER THEN
  S-UX @ S-EY @ S* S-UY @ S-EX @ S* - ABS  S-UX @ S-EX @ S* S-UY @ S-EY @ S* + 10000 + S/           \ of a half, then of a fourth
  DUP DUP S* 10000 + S-SQRT 10000 + S/ 15555 S*  S-EX @ S-EY @ ROT S-BOW  S-GX @ S-CX !  S-GY @ S-CY ! ;

\ --- the commands of a path ---
CREATE S-ARGV 1C ALLOT   CREATE S-CMD 4 ALLOT   VARIABLE S-LX   VARIABLE S-LY   VARIABLE S-BENT     \ the last point that bent something: of a C, or of a Q
: S-G      ( i -- n ) 4 * S-ARGV + @ ;
: S-FLAG   ( -- n ) S-PAST P@ 30 - DUP 2 U< IF P+ ELSE DROP -1 S-BAD ! 0 THEN ;
: S-MIRROR ( kind -- x y ) S-BENT @ = IF S-CX @ 2* S-LX @ - S-CY @ 2* S-LY @ - ELSE S-CX @ S-CY @ THEN ;
: S-BENT!  ( x y kind -- x y ) S-BENT !  2DUP S-LY ! S-LX ! ;
: S-READ   ( n i -- n' ) \ number i of n
  SWAP 7 = IF DUP 3 = OVER 4 = OR IF DROP S-FLAG EXIT THEN 2 = IF 10 ELSE C THEN ELSE DROP C THEN S-NUMBER ;
: S-DO     ( -- ) \ one command; its numbers are read first
  S-CMD 1 S" z0 m2 l2 h1 v1 c6 s4 q4 t2 a7" MAPPED 0= IF -1 S-BAD ! EXIT THEN                       ( n )
  DUP FOR DUP R@ -  2DUP S-READ  SWAP 4 * S-ARGV + !  -1 S-WORK +! NEXT
  S-BAD @ IF DROP EXIT THEN  S-CMD C@ DUP UPC DUP >R = 0= IF                                        ( n ; command )
    R@ 41 = IF S-CX @ S-ARGV 14 + +!  S-CY @ S-ARGV 18 + +! ELSE R@ 56 = IF S-CY @ S-ARGV +! ELSE
    DUP FOR R@ 1- DUP 1 AND IF S-CY ELSE S-CX THEN @ SWAP 4 * S-ARGV + +! NEXT THEN THEN THEN  DROP
  R@ 5A = IF S-SHUT 0 S-BENT ! ELSE
  R@ 4D = IF 0 S-G 1 S-G S-MOVE  S-CMD C@ 1- S-CMD C!  0 S-BENT ! ELSE                              \ more points of an M are lines
  R@ 4C = IF 0 S-G 1 S-G S-LINE  0 S-BENT ! ELSE
  R@ 48 = IF 0 S-G S-CY @ S-LINE  0 S-BENT ! ELSE
  R@ 56 = IF S-CX @ 0 S-G S-LINE  0 S-BENT ! ELSE
  R@ 43 = IF 0 S-G 1 S-G 2 S-G 3 S-G 1 S-BENT! 4 S-G 5 S-G S-CURVE ELSE
  R@ 53 = IF 1 S-MIRROR 0 S-G 1 S-G 1 S-BENT! 2 S-G 3 S-G S-CURVE ELSE
  R@ 51 = IF 0 S-G 1 S-G 2 S-BENT! 2 S-G 3 S-G S-ARCH ELSE
  R@ 54 = IF 2 S-MIRROR 2 S-BENT! 0 S-G 1 S-G S-ARCH ELSE
  0 S-G 1 S-G 2 S-G 3 S-G 4 S-G 5 S-G 6 S-G S-ARC  0 S-BENT ! THEN THEN THEN THEN THEN THEN THEN THEN THEN  R> DROP ;
: S-PATH   ( -- ) \ as far as it makes sense
  0 S-BAD !  0 S-BENT !  BEGIN S-PAST P@ 0= 0= S-BAD @ 0= AND S-WORK @ 0 > AND WHILE
    P@ LETTER? IF P@ S-CMD C! P+ ELSE S-CMD C@ UPC 5A = IF EXIT THEN THEN  S-DO REPEAT ;

\ --- the line around a path: a bar for each piece, and something where two meet, all going around the same way ---
VARIABLE S-HW                      \ half as wide as the line
VARIABLE S-QX   VARIABLE S-QY   VARIABLE S-DX   VARIABLE S-DY   VARIABLE S-FX   VARIABLE S-FY   VARIABLE S-NX   VARIABLE S-NY
40 CONSTANT S-DOTS#   CREATE S-DOTS S-DOTS# 8 * ALLOT   VARIABLE S-#DOTS    \ a round end
: S-PEN    ( x y -- ) S-PY ! S-PX ! ;
: S-NORMAL ( dx dy -- x y ) S-HW @ S* NEGATE SWAP S-HW @ S* ;
: S-BAR    ( x y x y dx dy -- )
  S-NORMAL S-NY ! S-NX !  2SWAP                                                                     ( to from )
  2DUP S-NY @ - SWAP S-NX @ - SWAP S-PEN  S-NY @ + SWAP S-NX @ + SWAP 2DUP S-EDGE                    ( to from+ )
  2SWAP 2DUP S-NY @ + SWAP S-NX @ + SWAP S-EDGE  S-NY @ - SWAP S-NX @ - SWAP S-EDGE
  S-NY @ 2* - SWAP S-NX @ 2* - SWAP S-EDGE ;
: S-DOTS!  ( -- ) \ its corners
  S-HW @ 2 RSHIFT S-ROOT 8 + S-DOTS# MIN DUP S-#DOTS !
  FOR R@ 1680000 S-#DOTS @ U*/ DUP 5A0000 + S-SINE S-HW @ S*  SWAP S-SINE S-HW @ S*  R@ 1- 8 * S-DOTS + ROT OVER ! 4 + ! NEXT ;
: S-DOT    ( x y -- )
  S-QY ! S-QX !  S-DOTS @ S-QX @ + S-DOTS 4 + @ S-QY @ + S-PEN  S-#DOTS @ FOR R@ 1- 8 * S-DOTS + DUP @ S-QX @ + SWAP 4 + @ S-QY @ + S-EDGE NEXT ;
VARIABLE S-JX   VARIABLE S-JY   VARIABLE S-COMMON   VARIABLE S-SOFT?    \ a curve turns there: always round
: S-JOIN   ( x y dx dy dx dy -- ) \ here, from one way to another
  2SWAP S-DY ! S-DX !  2SWAP S-QY ! S-QX !                                                          ( the new one )
  2DUP S-DY @ S* SWAP S-DX @ S* + S-COMMON !
  .S-JOINS S-S 1 = S-SOFT? @ OR S-COMMON @ F000 < AND IF 2DROP S-QX @ S-QY @ S-DOT EXIT THEN                     \ after a small turn a corner is round enough
  2DUP S-DX @ S* SWAP S-DY @ S* - >R  S-NORMAL S-DX @ S-DY @ S-NORMAL                               ( new old ; to which side )
  R> 0 > IF NEGATE SWAP NEGATE SWAP 2SWAP NEGATE SWAP NEGATE SWAP THEN  S-NY ! S-NX ! S-JY ! S-JX !   \ first N, then J
  S-QX @ S-QY @ S-PEN  S-QX @ S-NX @ + S-QY @ S-NY @ + S-EDGE
  .S-JOINS S-S 0= .S-MITER S-S 10000 S-COMMON @ + S* 1FFFF > AND IF
    10000 10000 S-COMMON @ + S/  S-NX @ S-JX @ + OVER S* S-QX @ + SWAP S-NY @ S-JY @ + S* S-QY @ + S-EDGE THEN
  S-QX @ S-JX @ + S-QY @ S-JY @ + S-EDGE  S-QX @ S-QY @ S-EDGE ;
: S-END    ( x y dx dy -- ) \ that way
  .S-ENDS S-S DUP 0= IF DROP 2DROP 2DROP EXIT THEN  1 = IF 2DROP S-DOT EXIT THEN
  S-KY ! S-KX !  2DUP S-KY @ S-HW @ S* + SWAP S-KX @ S-HW @ S* + SWAP  S-KX @ S-KY @ S-BAR ;
VARIABLE S-AX   VARIABLE S-AY   VARIABLE S-WX   VARIABLE S-WY      \ the last point, and the way there
VARIABLE S-EX0   VARIABLE S-EY0   VARIABLE S-EX1   VARIABLE S-EY1   VARIABLE S-TX   VARIABLE S-TY
VARIABLE S-PARTS   VARIABLE S-CLOSED?      \ 1: the piece has its first point, 2: another, 3: one that is elsewhere
: S-HERE   ( -- x y ) S-HX @ S-HY @ ;
: S-DONE   ( -- ) \ with a piece
  S-PARTS @ 2 < IF EXIT THEN
  S-PARTS @ 2 = IF S-HERE 10000 0 S-END  .S-ENDS S-S 2 = IF S-HERE -10000 0 S-END THEN EXIT THEN
  0 S-SOFT? !  S-CLOSED? @ IF S-HERE S-WX @ S-WY @ S-FX @ S-FY @ S-JOIN EXIT THEN
  S-HERE S-FX @ NEGATE S-FY @ NEGATE S-END  S-AX @ S-AY @ S-WX @ S-WY @ S-END ;
\ Lines go on straight or back over themselves, as a closed one of two points does. Nothing is drawn twice then, or its edges
\ would count twice: S-E0 and S-E1 are the ends of the straight part we are on, S-NEXT is the next point
: S-E0     ( -- x y ) S-EX0 @ S-EY0 @ ;  : S-E1 S-EX1 @ S-EY1 @ ;  : S-NEXT S-TX @ S-TY @ ;
: S-AIM    ( x y x y -- ) ROT - >R SWAP - R> S-UNIT S-KY ! S-KX ! ;                      \ S-K: the way from one to the other
: S-FROM   ( x y x y -- along beside ) \ where the second is, seen from the first that way
  ROT - >R SWAP - R>  2DUP S-KY @ S* SWAP S-KX @ S* +  ROT ROT S-KX @ S* SWAP S-KY @ S* - ABS ;
: S-ON-IT? ( x y x y -- f ) S-FROM SWAP DROP 3 < ;
: S-PIECE  ( x y x y -- ) S-KX @ S-KY @ S-BAR ;
: S-ALONG  ( x y -- ) \ the bar from the last point to there, or what is new of it
  S-TY ! S-TX !  S-E0 S-E1 S-AIM  S-KX @ S-KY @ OR IF  S-E0 S-NEXT S-FROM DROP
    DUP 0< IF DROP  S-E1 S-NEXT S-AIM  S-E1 S-E0 S-ON-IT? IF S-E0 S-NEXT S-PIECE  S-NEXT S-EY0 ! S-EX0 ! EXIT THEN
    ELSE S-E0 S-E1 S-FROM DROP > IF  S-E0 S-NEXT S-AIM  S-E0 S-E1 S-ON-IT? IF S-E1 S-NEXT S-PIECE  S-NEXT S-EY1 ! S-EX1 ! EXIT THEN
    ELSE S-E0 S-NEXT S-ON-IT? IF EXIT THEN THEN THEN THEN
  S-AX @ S-EX0 ! S-AY @ S-EY0 !  S-NEXT S-EY1 ! S-EX1 !  S-E0 S-E1 S-AIM S-E0 S-E1 S-PIECE ;
: S-ON     ( x y curve? -- ) \ to the next point; the way to one very near is not to be trusted
  >R  S-PARTS @ 2 MAX S-PARTS !  2DUP S-AY @ - SWAP S-AX @ - SWAP  2DUP S-FARTHER 8 < IF R> DROP 2DROP 2DROP EXIT THEN  S-UNIT S-VY ! S-VX !
  S-PARTS @ 3 = IF S-AX @ S-AY @ S-WX @ S-WY @ S-VX @ S-VY @ S-JOIN ELSE S-VX @ S-FX ! S-VY @ S-FY !  3 S-PARTS ! THEN
  S-VX @ S-WX !  S-VY @ S-WY !  2DUP S-ALONG  S-AY ! S-AX !  R> S-SOFT? ! ;
: S-STROKE ( -- ) \ the edges of the line around what was kept
  S-DOTS!  0 S-PARTS !
  S-POINTS @ S-# @ FOR DUP @ OVER 4 + @ OVER 1 AND IF                                               ( at x y )
      S-DONE  DUP 1 AND S-CLOSED? !  1 S-PARTS !  S-HALF SWAP S-HALF SWAP  2DUP S-HY ! S-HX !  2DUP S-EY0 ! S-EX0 !  2DUP S-EY1 ! S-EX1 !  S-AY ! S-AX !
    ELSE DUP >R S-HALF SWAP S-HALF SWAP R> 1 AND S-ON THEN  8 + NEXT DROP  S-DONE ;

\ --- colors. A gradient is kept as the place of its name, with the highest bit set ---
VARIABLE S-TEXT                    \ where the text starts, up to TXT-END; there may be others who look for a name in it
VARIABLE S-STOP                    \ the color of a stop
: S-COLOR  ( -- color -1 | 0 )
  PAST-BLANKS  P> @ S" url(" STARTS? IF 4 P> +!  PAST-BLANKS P@ 22 = P@ 27 = OR IF P+ THEN  P@ 23 = IF P+ P> @ 80000000 OR -1 ELSE 0 THEN EXIT THEN
  VALUE DUP V-UNIT  DUP 8 = IF DROP FFFFFF AND -1 EXIT THEN  DUP 9 = IF DROP V-NUM IF 1000000 ELSE -1 THEN -1 EXIT THEN
  C = NIP IF -1 -1 ELSE 0 THEN ;
: S-PORTION ( -- n ) \ 0 to 100
  0 S-BAD !  8 S-NUMBER P@ 25 = IF 64 / THEN  S-BAD @ IF DROP 100 THEN  0 MAX 100 MIN ;
VARIABLE S-WHICH
: S-SETS   ( -- ) \ the value of a property is to be read
  S-WHICH @
  DUP 0= IF DROP S-COLOR IF .S-FILL S-S! THEN EXIT THEN
  DUP 1 = IF DROP S-COLOR IF .S-LINE S-S! THEN EXIT THEN
  DUP 2 = IF DROP S-PORTION .S-FILLED S-S! EXIT THEN
  DUP 3 = IF DROP S-PORTION .S-LINED S-S! EXIT THEN
  DUP 4 = IF DROP S-PORTION .S-CLEAR S-S * 8 RSHIFT .S-CLEAR S-S! EXIT THEN
  DUP 5 = IF DROP 0 S-BAD ! C S-NUMBER S-BAD @ IF DROP ELSE .S-WIDE S-S! THEN EXIT THEN
  DUP 6 = IF DROP P@ LOW 65 = .S-ODD S-S! EXIT THEN
  DUP 7 = IF DROP P@ LOW DUP 72 = IF DROP 1 ELSE 73 = 2 AND THEN .S-ENDS S-S! EXIT THEN
  DUP 8 = IF DROP P@ LOW DUP 72 = IF DROP 1 ELSE 62 = 2 AND THEN .S-JOINS S-S! EXIT THEN
  DUP 9 = IF DROP S-COLOR IF FFFFFF OVER U< IF DROP ELSE .S-INK S-S! THEN THEN EXIT THEN
  DUP A = IF DROP P@ LOW DUP 6E = SWAP 68 = OR IF -1 .S-OFF S-S! THEN EXIT THEN
  DUP B = IF DROP S-COLOR IF S-STOP ! THEN EXIT THEN
  C = IF 0 S-BAD ! 8 S-NUMBER 100 MAX 7F00 MIN DUP * .S-MITER S-S! THEN ;
: S-SET    ( value u name u -- )
  S" fill0 stroke1 fill-opacity2 stroke-opacity3 opacity4 stroke-width5 fill-rule6 stroke-linecap7 stroke-linejoin8 color9 displaya visibilitya stop-colorb stroke-miterlimitc"
  MAPPED IF S-WHICH ! ['] S-SETS READING-IT ELSE 2DROP THEN ;
: S-DECLARED ( -- ) \ name: value; and so on, up to a }
  BEGIN PAST-BLANKS P@ DUP 7D = 0= AND WHILE  IDENT PAST-BLANKS P@ 3A = IF P+ PAST-BLANKS THEN
    P> @ S" ;}" TO-ONE P> @ OVER - 2SWAP S-SET  P@ 3B = IF P+ THEN REPEAT ;

\ --- <style>: rules for one name, .class or #id ---
VARIABLE S-CSS   VARIABLE S-CSS#   \ the last one
VARIABLE S-NAME  VARIABLE S-NAME#  VARIABLE S-CLASS  VARIABLE S-CLASS#  VARIABLE S-ID  VARIABLE S-ID#  VARIABLE S-STYLE  VARIABLE S-STYLE#
: S-MINE?  ( -- f ) \ is one of these selectors for the element?
  0 BEGIN PAST-BLANKS
    P@ DUP 2E = IF DROP P+ S-CLASS @ S-CLASS# @ IDENT WORD-IN? ELSE 23 = IF P+ S-ID @ S-ID# @ IDENT IS? ELSE S-NAME @ S-NAME# @ IDENT IS? THEN THEN
    PAST-BLANKS P@ 2C = P@ 7B = OR AND OR  S" ,{" TO-ONE  P@ 2C = WHILE P+ REPEAT ;
: S-RULES  ( -- ) BEGIN PAST-BLANKS P@ WHILE  S-MINE? P@ 7B = AND IF P+ S-DECLARED P@ IF P+ THEN ELSE PAST-BLOCK THEN  -40 S-WORK +! REPEAT ;
VARIABLE S-LONE                    \ the tag ended in />
: S-LOOK   ( a -- a' ) \ the tag there: what it says about how it looks; to its >
  0 S-CLASS# !  0 S-ID# !  0 S-STYLE# !  NAME-AT 2DUP S-NAME# ! S-NAME !  +  0 SLASH !
  BEGIN ATTR+ WHILE  -8 S-WORK +!  AN @ AN# @
    2DUP S" class" IS? IF AV @ S-CLASS ! AV# @ S-CLASS# ! THEN  2DUP S" id" IS? IF AV @ S-ID ! AV# @ S-ID# ! THEN
    2DUP S" style" IS? IF AV @ S-STYLE ! AV# @ S-STYLE# ! THEN
    2DUP S" transform" IS? IF AV @ AV# @ ['] S-TRANSFORM READING-IT THEN  AV @ AV# @ 2SWAP S-SET REPEAT
  SLASH @ S-LONE !  S-CSS# @ IF S-CSS# @ 2 RSHIFT NEGATE S-WORK +!  S-CSS @ S-CSS# @ ['] S-RULES READING-IT THEN
  S-STYLE# @ IF S-STYLE @ S-STYLE# @ ['] S-DECLARED READING-IT THEN ;

\ --- names: href="#name" ---
: S-FIND   ( name u -- a | 0 ) \ the tag with this id
  TXT-END @ S-TEXT @ - 2 RSHIFT NEGATE S-WORK +!  S-ID# ! S-ID !
  S-TEXT @ BEGIN 3C TO-CHAR DUP TXT-END @ < WHILE
    DUP 1+ C> LETTER? IF DUP S" id" ATTR-AT IF S-ID @ S-ID# @ IS? IF EXIT THEN THEN THEN 1+ REPEAT DROP 0 ;
: S-HREF   ( a -- name u | 0 0 ) \ of the tag there
  DUP S" href" ATTR-AT 0= IF S" xlink:href" ATTR-AT 0= IF 0 0 EXIT THEN ELSE ROT DROP THEN
  DUP 2 < IF 2DROP 0 0 ELSE OVER C@ 23 = IF 1- SWAP 1+ SWAP ELSE 2DROP 0 0 THEN THEN ;
: S-NAMED  ( -- ) IDENT S-ID# ! S-ID ! ;
: S-STOP-OFF ( a -- off ) \ 0..100, or -1 if omitted
  S" offset" ATTR-AT 0= IF -1 EXIT THEN  ['] S-PORTION READING-IT ;
: S-FIRST-STOP ( a -- ) \ all stops of <linearGradient> into S-GS, first stop into S-STOP
  0 S-#GS !  0 S-GRAD? !  DUP 3E TO-CHAR 1- C@ 2F = IF DROP EXIT THEN
  DUP S" y2" ATTR-AT IF ['] S-PORTION READING-IT 0 > ELSE 0 THEN S-GRAD? !
  BEGIN 1+ 3C TO-CHAR DUP TXT-END @ < IF
    DUP S" </" STARTS? IF 0 ELSE
    DUP S" <stop" STARTS? IF
      0 S-STOP !  DUP S-LOOK DROP
      DUP S-STOP-OFF DUP 0< IF DROP S-#GS @ IF 100 ELSE 0 THEN THEN
      S-#GS @ DUP 8 < IF 8 * S-GS + TUCK ! S-STOP @ SWAP 4 + !  1 S-#GS +! ELSE 2DROP THEN
      -1
    ELSE -1 THEN THEN
  ELSE 0 THEN WHILE REPEAT DROP
  S-#GS @ IF S-GS 4 + @ S-STOP ! THEN
  S-#GS @ 2 < IF 0 S-GRAD? ! THEN ;
: S-GRADIENT ( color -- color' ) \ none if there is none
  7FFFFFFF AND DUP TXT-END @ SWAP - ['] S-NAMED READING-IT  -1 S-STOP !  S-ID @ S-ID# @
  4 FOR S-FIND DUP 0= S-WORK @ 1 < OR IF R> 2DROP -1 EXIT THEN  DUP S-FIRST-STOP S-STOP @ -1 = 0= IF R> 2DROP S-STOP @ EXIT THEN  S-HREF NEXT 2DROP -1 ;
: S-TRUE   ( color -- color' )
  DUP 1000000 = IF DROP .S-INK S-S EXIT THEN  DUP 0< OVER 1+ AND 0= IF EXIT THEN
  S-LONE @ >R  S-PUSH S-GRADIENT S-POP  R> S-LONE !  DUP 1000000 = IF DROP .S-INK S-S THEN ;

\ --- elements ---
VARIABLE S-AT-TAG   VARIABLE S-VALUE   VARIABLE S-WHOLE
: S-VW     ( -- a ) S-NOW @ 48 + ;   : S-VH ( -- a ) S-NOW @ 4C + ;      \ what 100% is
VARIABLE S-OWN-W   VARIABLE S-OWN-H     \ pixels of CSS
: S-LENGTH ( -- ) 0 S-BAD !  C S-NUMBER S-BAD @ IF DROP EXIT THEN  P@ 25 = IF S-WHOLE @ 64000 SCALE THEN S-VALUE ! ;
: S-GET    ( n whole name u -- n' ) \ an attribute, of whole if it has a %; n if there is none
  2SWAP S-WHOLE ! S-VALUE !  >R >R S-AT-TAG @ R> R> ATTR-AT IF ['] S-LENGTH READING-IT THEN  S-VALUE @ ;
: S-WIDTHS ( name u -- n ) >R >R 0 S-VW @ R> R> S-GET ;
: S-HEIGHTS ( name u -- n ) >R >R 0 S-VH @ R> R> S-GET ;
CREATE S-BOX 10 ALLOT
: S-BOX!   ( -- ) 0 S-BAD !  4 FOR C S-NUMBER 4 R@ - 4 * S-BOX + ! NEXT ;
: S-BOX?   ( -- f ) \ does it have a viewBox?
  S-AT-TAG @ S" viewbox" ATTR-AT 0= IF 0 EXIT THEN  ['] S-BOX! READING-IT  S-BAD @ 0= S-BOX 8 + @ 0 > AND S-BOX C + @ 0 > AND ;
: S-FIT    ( w h -- ) \ all of that box in so much room, in the middle, as large as it goes
  2DUP S-BOX C + @ S/ SWAP S-BOX 8 + @ S/ SWAP                                                      ( w h sx sy )
  S-AT-TAG @ S" preserveAspectRatio" ATTR-AT IF S" none" IS? ELSE 0 THEN 0= IF MIN DUP THEN S-PLAIN
  S-BOX C + @ C S-T@ S* - S-HALF S-T 14 + !  S-BOX 8 + @ 0 S-T@ S* - S-HALF S-T 10 + !  S-BY
  S-BOX @ NEGATE S-BOX 4 + @ NEGATE S-SHIFT  S-BOX 8 + @ S-VW !  S-BOX C + @ S-VH ! ;
VARIABLE S-ROOT?                   \ is this the first tag of all?
VARIABLE S-USED-W   VARIABLE S-USED-H   \ the size that <use> gives
: S-FRAME  ( -- ) \ <svg>, or the <symbol> that is used
  S-ROOT? @ IF 0 S-ROOT? !  MAKE-W @ C LSHIFT MAKE-H @ C LSHIFT  S-BOX? IF S-FIT EXIT THEN
    S-OWN-H @ C LSHIFT DUP S-VH ! S/  SWAP S-OWN-W @ C LSHIFT DUP S-VW ! S/ SWAP S-PLAIN S-BY EXIT THEN
  S" x" S-WIDTHS S" y" S-HEIGHTS S-SHIFT  S-USED-W @ S-VW @ S" width" S-GET  S-USED-H @ S-VH @ S" height" S-GET  S-BOX? IF S-FIT ELSE 2DROP THEN ;
: S-DRAWN  ( kind -- )
  DUP 0= IF DROP S-AT-TAG @ S" d" ATTR-AT IF ['] S-PATH READING-IT THEN EXIT THEN
  DUP 1 = IF DROP S" x" S-WIDTHS S-GX ! S" y" S-HEIGHTS S-GY !  S" width" S-WIDTHS DUP S-GW ! S" height" S-HEIGHTS DUP S-GH !  1 < SWAP 1 < OR IF EXIT THEN
    -1 S-VW @ S" rx" S-GET  -1 S-VH @ S" ry" S-GET  DUP 0< IF DROP DUP THEN  OVER 0< IF NIP DUP THEN
    0 MAX S-GH @ S-HALF MIN SWAP 0 MAX S-GW @ S-HALF MIN SWAP S-RECT EXIT THEN
  DUP 4 < IF S" cx" S-WIDTHS S" cy" S-HEIGHTS ROT 2 = IF 0 S-VW @ S-VH @ + S-HALF S" r" S-GET DUP ELSE S" rx" S-WIDTHS S" ry" S-HEIGHTS THEN
    2DUP 1 < SWAP 1 < OR IF 2DROP 2DROP ELSE S-ELLIPSE THEN EXIT THEN
  DUP 4 = IF DROP S" x1" S-WIDTHS S" y1" S-HEIGHTS S-MOVE S" x2" S-WIDTHS S" y2" S-HEIGHTS S-LINE EXIT THEN
  S-AT-TAG @ S" points" ATTR-AT IF 4D S-CMD C!  ['] S-PATH READING-IT  6 = S-NEW? @ 0= AND IF S-SHUT THEN ELSE DROP THEN ;
\ --- procedural SVG <filter> (<feTurbulence> + <feGaussianBlur> + <feDiffuseLighting> / <feColorMatrix>) ---
VARIABLE TF-TYPE     VARIABLE TF-PX      VARIABLE TF-PY      VARIABLE TF-OCT     VARIABLE TF-SEED
VARIABLE TF-BLUR     VARIABLE TF-LIT     VARIABLE TF-LCOL    VARIABLE TF-SCALE
VARIABLE TF-LX       VARIABLE TF-LY      VARIABLE TF-LZ      VARIABLE TF-GSCALE
VARIABLE TF-K1       VARIABLE TF-K2      VARIABLE TF-HAS-MAT CREATE TF-MAT 50 ALLOT
VARIABLE TF-AZ       VARIABLE TF-EL
NATIVE-OFF
: TF-INT   ( -- n ) 0 S-BAD ! 0 S-NUMBER S-BAD @ IF DROP 0 THEN ;
: TF-8.8   ( -- n ) 0 S-BAD ! 8 S-NUMBER S-BAD @ IF DROP 0 THEN ;
: TF-DEG   ( -- n ) 0 S-BAD ! 10 S-NUMBER S-BAD @ IF DROP 0 THEN ;
: TF-FREQ  ( -- )
  0 S-BAD !  10 S-NUMBER  S-BAD @ IF DROP EXIT THEN
  0 S-BAD !  10 S-NUMBER  S-BAD @ IF DROP DUP THEN
  S-OWN-H @ * 8000 + 10 RSHIFT 1 MAX 200 MIN TF-PY !
  S-OWN-W @ * 8000 + 10 RSHIFT 1 MAX 200 MIN TF-PX ! ;
: TF-MAT-IN ( -- )
  TF-MAT 50 ERASE  14 FOR 0 S-BAD ! 8 S-NUMBER S-BAD @ IF DROP 0 THEN  14 R@ - 4 * TF-MAT + ! NEXT
  1 TF-HAS-MAT !  TF-MAT C + @ DUP 0 > IF TF-GSCALE ! ELSE DROP THEN ;
: TF-LIGHT-IN ( tag -- )
  0 TF-AZ !  0 TF-EL !
  DUP S" azimuth" ATTR-AT IF ['] TF-DEG READING-IT TF-AZ ! THEN
  S" elevation" ATTR-AT IF ['] TF-DEG READING-IT TF-EL ! THEN
  TF-EL @ S-SINE 100 / TF-LZ !
  TF-EL @ 5A0000 + S-SINE
  DUP TF-AZ @ 5A0000 + S-SINE S* 100 / TF-LX !
  TF-AZ @ S-SINE S* 100 / TF-LY ! ;
: TF-PARSE ( a u -- )
  0 TF-TYPE !  10 TF-PX !  10 TF-PY !  1 TF-OCT !  0 TF-SEED !
  0 TF-BLUR !  0 TF-LIT !  0 TF-LCOL !  100 TF-SCALE !
  0 TF-LX !  0 TF-LY !  100 TF-LZ !  100 TF-GSCALE !  0 TF-K1 !  100 TF-K2 !  0 TF-HAS-MAT !
  OVER + SWAP BEGIN 3C TO-CHAR 2DUP > WHILE
    DUP S" <feTurbulence" STARTS? IF
      DUP S" type" ATTR-AT IF IF C@ LOW 74 = 1 AND TF-TYPE ! ELSE DROP THEN THEN
      DUP S" baseFrequency" ATTR-AT IF ['] TF-FREQ READING-IT THEN
      DUP S" numOctaves" ATTR-AT IF ['] TF-INT READING-IT 1 MAX 4 MIN TF-OCT ! THEN
      DUP S" seed" ATTR-AT IF ['] TF-INT READING-IT TF-SEED ! THEN
    THEN
    DUP S" <feGaussianBlur" STARTS? IF 1 TF-BLUR ! THEN
    DUP S" <feColorMatrix" STARTS? IF
      DUP S" values" ATTR-AT IF ['] TF-MAT-IN READING-IT THEN
    THEN
    DUP S" <feDiffuseLighting" STARTS? IF
      1 TF-LIT !
      DUP S" lighting-color" ATTR-AT IF ['] S-COLOR READING-IT IF DUP 1000000 U< IF TF-LCOL ! ELSE DROP THEN THEN THEN
      DUP S" surfaceScale" ATTR-AT IF ['] TF-8.8 READING-IT 0 MAX TF-SCALE ! THEN
    THEN
    DUP S" <feDistantLight" STARTS? IF DUP TF-LIGHT-IN THEN
    DUP S" <feComposite" STARTS? IF
      DUP S" k1" ATTR-AT IF ['] TF-8.8 READING-IT TF-K1 ! THEN
      DUP S" k2" ATTR-AT IF ['] TF-8.8 READING-IT TF-K2 ! THEN
    THEN
    1+
  REPEAT 2DROP ;
NATIVE-ON
VARIABLE TF-W    VARIABLE TF-H    VARIABLE TF-LEN  VARIABLE TF-MAP  VARIABLE TF-DST
VARIABLE TF-CX   VARIABLE TF-CY   VARIABLE TF-PXK  VARIABLE TF-PYK
VARIABLE TF-X0   VARIABLE TF-X1   VARIABLE TF-Y0   VARIABLE TF-Y1   VARIABLE TF-SX   VARIABLE TF-SY
VARIABLE TF-SD   VARIABLE TF-ACC  VARIABLE TF-WT   VARIABLE TF-WSUM
VARIABLE TF-XM   VARIABLE TF-XP   VARIABLE TF-YM   VARIABLE TF-YP
VARIABLE TF-LR   VARIABLE TF-LG   VARIABLE TF-LB   VARIABLE TF-NX   VARIABLE TF-NY   VARIABLE TF-DOT
: TF-HASH  ( ix iy -- -128..127 )
  85EBCA6B * SWAP C2B2AE35 * XOR TF-SD @ XOR
  DUP D RSHIFT XOR  1B873593 *  10 RSHIFT FF AND 80 - ;
: TF-SMOOTH ( f -- s ) DUP 300 OVER 2* - * SWAP * 10 RSHIFT ;
: TF-VAL   ( -- -128..127 )
  TF-X0 @ TF-Y0 @ TF-HASH  TF-X1 @ TF-Y0 @ TF-HASH OVER - TF-SX @ * 100 / +
  TF-X0 @ TF-Y1 @ TF-HASH  TF-X1 @ TF-Y1 @ TF-HASH OVER - TF-SX @ * 100 / +
  OVER - TF-SY @ * 100 / + ;
: TF-PIXEL ( x y -- 0..255 )
  TF-CY ! TF-CX !  0 TF-ACC !  100 TF-WT !  0 TF-WSUM !  TF-PX @ TF-PXK !  TF-PY @ TF-PYK !
  TF-OCT @ FOR
    TF-SEED @ R@ + 9E3779B9 * TF-SD !
    TF-CX @ TF-PXK @ * 8 LSHIFT TF-W @ /  DUP 8 RSHIFT DUP TF-X0 !  1+ TF-PXK @ MOD TF-X1 !  FF AND TF-SMOOTH TF-SX !
    TF-CY @ TF-PYK @ * 8 LSHIFT TF-H @ /  DUP 8 RSHIFT DUP TF-Y0 !  1+ TF-PYK @ MOD TF-Y1 !  FF AND TF-SMOOTH TF-SY !
    TF-VAL  TF-TYPE @ IF ABS 2* FF MIN ELSE 80 + 0 MAX FF MIN THEN
    TF-WT @ * TF-ACC +!  TF-WT @ TF-WSUM +!  TF-WT @ 1 RSHIFT TF-WT !
    TF-PXK @ 2* TF-PXK !  TF-PYK @ 2* TF-PYK !
  NEXT
  TF-ACC @ TF-WSUM @ / 0 MAX FF MIN ;
: TF-H@    ( x y -- h ) TF-W @ * + TF-MAP @ + C@ ;
: TF-BUILD ( -- )
  MAKE-W @ TF-W !  MAKE-H @ TF-H !  TF-W @ TF-H @ * TF-LEN !  S-SHEET @ DUP TF-MAP ! TF-DST !
  0 BEGIN DUP TF-H @ < WHILE
    0 BEGIN DUP TF-W @ < WHILE
      2DUP SWAP TF-PIXEL TF-DST @ C!  1 TF-DST +!  1+
    REPEAT DROP  1+
  REPEAT DROP ;
: TF-BLUR-PASS ( -- )
  S-SHEET @ TF-LEN @ + TF-DST !
  0 BEGIN DUP TF-H @ < WHILE
    DUP TF-CY !
    DUP 1- DUP 0< IF DROP TF-H @ 1- THEN TF-YM !
    DUP 1+ DUP TF-H @ = IF DROP 0 THEN TF-YP !
    0 BEGIN DUP TF-W @ < WHILE
      DUP 1- DUP 0< IF DROP TF-W @ 1- THEN TF-XM !
      DUP 1+ DUP TF-W @ = IF DROP 0 THEN TF-XP !
      DUP TF-CY @ TF-H@ 2 LSHIFT
      TF-XM @ TF-CY @ TF-H@ +  TF-XP @ TF-CY @ TF-H@ +
      OVER TF-YM @ TF-H@ +  OVER TF-YP @ TF-H@ +  3 RSHIFT
      TF-DST @ C!  1 TF-DST +!  1+
    REPEAT DROP  1+
  REPEAT DROP
  S-SHEET @ TF-LEN @ + TF-MAP ! ;
: TF-DIFFUSE ( -- )
  TF-LCOL @ DUP 10 RSHIFT FF AND TF-LR !  DUP 8 RSHIFT FF AND TF-LG !  FF AND TF-LB !
  S-TO @ TF-DST !
  0 BEGIN DUP TF-H @ < WHILE
    DUP TF-CY !
    DUP 1- DUP 0< IF DROP TF-H @ 1- THEN TF-YM !
    DUP 1+ DUP TF-H @ = IF DROP 0 THEN TF-YP !
    0 BEGIN DUP TF-W @ < WHILE
      DUP 1- DUP 0< IF DROP TF-W @ 1- THEN TF-XM !
      DUP 1+ DUP TF-W @ = IF DROP 0 THEN TF-XP !
      TF-XP @ TF-CY @ TF-H@  TF-XM @ TF-CY @ TF-H@ -  NEGATE TF-SCALE @ * 200 / TF-NX !
      DUP TF-YP @ TF-H@  OVER TF-YM @ TF-H@ -  NEGATE TF-SCALE @ * 200 / TF-NY !
      TF-NX @ TF-LX @ *  TF-NY @ TF-LY @ * +  TF-LZ @ 8 LSHIFT +
      TF-NX @ DUP * TF-NY @ DUP * + 10000 + S-ROOT 1 MAX /  0 MAX 100 MIN
      TF-K1 @ IF
        OVER TF-CY @ TF-H@ TF-GSCALE @ * 8 RSHIFT 100 MIN
        TF-K1 @ * 8 RSHIFT TF-K2 @ + * 8 RSHIFT 0 MAX 100 MIN
      THEN  TF-DOT !
      TF-LR @ TF-DOT @ * 8 RSHIFT FF MIN
      TF-LG @ TF-DOT @ * 8 RSHIFT FF MIN 8 LSHIFT OR
      TF-LB @ TF-DOT @ * 8 RSHIFT FF MIN 10 LSHIFT OR
      FF000000 OR  TF-DST @ !  4 TF-DST +!  1+
    REPEAT DROP  1+
  REPEAT DROP ;
: TF-MROW  ( h row -- c )
  TF-MAT + >R  R@ @ R@ 4 + @ + R@ 8 + @ + R@ C + @ + * 100 /  R> 10 + @ +  0 MAX FF MIN ;
: TF-COLORMAT ( -- )
  S-TO @ TF-DST !  TF-MAP @ TF-LEN @ FOR
    DUP C@ DUP TF-ACC !  3C TF-MROW  DUP 0= IF DROP 0 ELSE
      TF-DOT !
      TF-ACC @ 0 TF-MROW TF-DOT @ * 8 RSHIFT
      TF-ACC @ 14 TF-MROW TF-DOT @ * 8 RSHIFT 8 LSHIFT OR
      TF-ACC @ 28 TF-MROW TF-DOT @ * 8 RSHIFT 10 LSHIFT OR
      TF-DOT @ 18 LSHIFT OR
    THEN  TF-DST @ !  4 TF-DST +!  1+
  NEXT DROP ;
NATIVE-OFF
: TF-RENDER ( a u -- )
  TF-PARSE  TF-LIT @ TF-HAS-MAT @ OR 0= IF EXIT THEN
  TF-BUILD  TF-BLUR @ IF TF-BLUR-PASS THEN
  TF-LIT @ IF TF-DIFFUSE ELSE TF-COLORMAT THEN
  S-SHEET @ S-ACROSS @ MAKE-H @ * 4 * ZEROS ;
: S-FILTER? ( -- a u -1 | 0 )
  S-AT-TAG @ S" filter" ATTR-AT 0= IF 0 EXIT THEN
  OVER + SWAP BEGIN 2DUP > IF DUP C@ 23 = 0= ELSE 0 THEN WHILE 1+ REPEAT
  2DUP > 0= IF 2DROP 0 EXIT THEN  1+ TUCK -
  ['] S-NAMED READING-IT  S-ID @ S-ID# @ S-FIND ?DUP 0= IF 0 EXIT THEN
  DUP S" </filter" TO-STRING OVER -
  2DUP S" feTurbulence" CONTAINS? IF -1 ELSE 2DROP 0 THEN ;
: S-SHAPE  ( kind -- )
  S-FILTER? IF TF-RENDER DROP EXIT THEN
  0 S-GRAD? !  .S-FILL S-S S-TRUE  S-GRAD? @ >R  .S-LINE S-S S-TRUE  R> S-GRAD? !  .S-WIDE S-S 1 < IF DROP -1 THEN  ( kind fill line )
  2DUP AND -1 = IF 2DROP DROP EXIT THEN
  DUP 1+ 0= 0= S-LINES? !  .S-WIDE S-S  0 S-S 4 S-S S-LONG 8 S-S C S-S S-LONG + S-HALF S* DUP S-FOURTH S-HOW-WIDE !  S-FOURTH S-HALF 1 MAX S-HW !
  S-LINES? @ 0= IF 0 S-HOW-WIDE ! THEN  OVER 1+ 0= 0= S-FRESH  ROT S-DRAWN  S-BACK                  ( fill line )
  SWAP DUP -1 = IF DROP S-NO-EDGES ELSE .S-FILLED S-S .S-ODD S-S S-PAINT THEN
  DUP -1 = IF DROP ELSE S-STROKE .S-LINED S-S 0 S-PAINT THEN ;
VARIABLE S-FIRST?                  \ is this the one that was asked for, not one in it?
VARIABLE 'S-TREE
: S-USE    ( -- ) \ not the size alone is kept, also the tag we are at
  S-AT-TAG @ S-HREF DUP 0= IF 2DROP EXIT THEN  S-LONE @ >R S-USED-W @ >R S-USED-H @ >R
  S" x" S-WIDTHS S" y" S-HEIGHTS S-SHIFT  S-VW @ DUP S" width" S-GET S-USED-W !  S-VH @ DUP S" height" S-GET S-USED-H !
  S-FIND ?DUP IF 'S-TREE @ EXECUTE THEN  R> S-USED-H ! R> S-USED-W ! R> S-LONE ! ;
: S-TEXT-IN ( a -- a' ) \ behind <style> or <script>, to its end. A style is kept
  1+ PAST-WHITE  S-NAME @ 1+ C@ LOW 74 = 0= IF S" </script" TO-STRING EXIT THEN
  DUP S" <![CDATA[" STARTS? IF 9 + THEN  DUP S-CSS !  S" </style" TO-STRING DUP S-CSS @ - S-CSS# ! ;
: S-KIND   ( first? -- kind ) \ what to do with the tag that was read
  S-NAME @ S-NAME# @ S" path0 rect1 circle2 ellipse3 line4 polyline5 polygon6 g7 a7 switch7 use8 svg9 symbola styleb scriptb" MAPPED 0= IF C THEN
  DUP A = IF DROP 9 C ROT IF DROP ELSE NIP THEN ELSE NIP THEN  DUP B = 0= .S-OFF S-S AND IF DROP 7 THEN ;
: S-ENTER  ( a -- a' ) \ a tag, and what it draws. It stays open if it does not end in />
  S-FIRST? @ >R 0 S-FIRST? !  -40 S-WORK +!  S-PAUSE  S-PUSH  DUP S-AT-TAG !  S-LOOK  R> S-KIND
  DUP 7 < IF DUP S-SHAPE THEN  DUP 8 = IF S-USE THEN  DUP 9 = IF S-FRAME THEN  DUP C = IF -1 .S-OFF S-S! THEN
  B = S-LONE @ 0= AND IF S-TEXT-IN THEN  S-LONE @ IF S-POP THEN ;
: S-TREE   ( a -- ) \ the tag there and all in it
  S-NOW @ >R  -1 S-FIRST? !
  BEGIN DUP S" </" STARTS? IF 1+ S-POP ELSE
      DUP 1+ C> LETTER? IF S-ENTER ELSE COMMENT-AT >R 2DROP R> THEN THEN
    S-NOW @ R@ > S-WORK @ 0 > AND IF 3C TO-CHAR DUP TXT-END @ < ELSE 0 THEN 0= UNTIL DROP  R> S-NOW ! ;
' S-TREE 'S-TREE !

\ --- from outside ---
VARIABLE S-START   VARIABLE S-TEXT-END     \ of the tag <svg>, and where the text ends
VARIABLE S-HERE?   VARIABLE S-INK          \ is it in the page? Then so is the color of the text around it
: S-SIZED  ( -- ) VALUE DUP V-NUM SWAP V-UNIT DUP 1 = OVER 7 = OR IF DROP 3E8 / ELSE DUP 2 = SWAP 4 = OR IF 3F / ELSE DROP 0 THEN THEN S-VALUE ! ;
: S-SIZE   ( name u -- n | 0 ) \ pixels of CSS
  0 S-VALUE !  >R >R S-AT-TAG @ R> R> ATTR-AT IF ['] S-SIZED READING-IT THEN  S-VALUE @ 0 MAX 4000 MIN ;
: S-OPEN   ( a -- w h )
  DUP S-START !  S-AT-TAG !  TXT-END @ S-TEXT-END !  S" width" S-SIZE S" height" S-SIZE              ( w h )
  2DUP 0= SWAP 0= OR S-BOX? AND IF
    2DUP OR 0= IF 2DROP S-BOX 8 + @ S-HALF 800 + B RSHIFT 1 MAX 4000 MIN 0 THEN
    DUP 0= IF DROP DUP S-BOX C + @ S-BOX 8 + @ U*/ 1 MAX 4000 MIN ELSE OVER 0= IF NIP DUP S-BOX 8 + @ S-BOX C + @ U*/ 1 MAX 4000 MIN SWAP THEN THEN THEN
  DUP 0= IF DROP 96 THEN  SWAP ?DUP 0= IF 12C THEN SWAP                                             \ nothing is said: 300 x 150
  2DUP S-OWN-H ! S-OWN-W !  2DUP PNG-H ! PNG-W !  1 TURNS ! ;
: SVG-OPEN ( a u -- w h | 0 0 )
  TXT-END @ >R  OVER + TXT-END !  DUP S-TEXT !  0 S-HERE? !
  BEGIN 3C TO-CHAR DUP TXT-END @ < IF DUP 1+ C> LETTER? 0= ELSE 0 THEN WHILE COMMENT-AT >R 2DROP R> REPEAT
  DUP S" <svg" STARTS? IF S-OPEN ELSE DROP 0 0 THEN  R> TXT-END ! ;
: SVG-HERE ( place -- w h | 0 0 ) THE-PAGE @ S-TEXT !  -1 S-HERE? !  S-OPEN ;
: SVG-BOX  ( w h -- ) \ an <svg> without a viewBox does not grow with its box, but shows more
  S-HERE? @ IF 2DUP ZOOM @ / 1 MAX S-OWN-H !  ZOOM @ / 1 MAX S-OWN-W ! THEN  PNG-H !  PNG-W ! ;
: S-ALL    ( to -- to )
  DUP S-TO !  S-TEXT-END @ TXT-END !  MAKE-W @ 1+ DUP S-ACROSS !  MAKE-H @ * 4 * DUP SPARE, DUP S-SHEET ! SWAP ZEROS  S-MOST 8 * SPARE, S-POINTS !
  S-TO @ MAKE-W @ MAKE-H @ * 4 * ZEROS  4000000 S-WORK !  0 S-CSS# !  -1 S-ROOT? !
  S-STATES DUP S-NOW ! S-STATE ZEROS  10000 DUP 0 S-S! C S-S!  S-HERE? @ IF S-INK @ .S-INK S-S! 1000000 .S-FILL S-S! THEN  -1 .S-LINE S-S!
  100 DUP .S-FILLED S-S! DUP .S-LINED S-S! .S-CLEAR S-S!  1000 .S-WIDE S-S!  100000 .S-MITER S-S!  S-START @ S-TREE ;
: SVG-DRAW ( to -- ok? ) TXT-END @ S-PAGE-END !  ['] S-ALL FINE? NIP  S-PAGE-END @ TXT-END ! ;
NATIVE-OFF
DECIMAL
