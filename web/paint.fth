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
VARIABLE R-X   VARIABLE R-Y   VARIABLE R-W   VARIABLE R-H       \ what a record says
VARIABLE CUT-X   VARIABLE CUT-Y                                 \ so much is missing at the left and at the top
: CUT       ( at size all -- missing at' size' ) \ to 0 .. all
  >R 3FFFFFFF MIN OVER + R@ MIN 0 MAX  OVER 0 MIN NEGATE ROT 0 MAX R> MIN ROT OVER - 0 MAX ;
: AREA      ( x y w h -- f ) \ of the page, to BOX. Is any of it to be seen?
  ROT AT-Y @ - SWAP ALL-H @ CUT BOX-H ! SWAP CUT-Y !  BOX-LINE @ * >R
  SWAP AT-X @ - SWAP ALL-W @ CUT BOX-W ! SWAP CUT-X !  4 * R> + TO @ + BOX !
  BOX-W @ 0= BOX-H @ 0= OR 0= ;
: AS-INK    ( color -- cell ) DUP 10 RSHIFT FF AND  OVER FF00 AND OR  SWAP FF AND 10 LSHIFT OR  FF000000 OR ;
VARIABLE ALPHA#    FF ALPHA# !     \ of FILL-AREA
: INK!      ( color -- ) \ 00RRGGBB; the highest byte: how much one sees through it
  DUP 18 RSHIFT FF XOR ALPHA# !  AS-INK BOX-INK ! ;
1000 CONSTANT COV#   CREATE COV COV# ALLOT                       \ how much ink, for one row
: SAME-INK  ( c n -- ) COV SWAP COV# MIN FOR 2DUP C! 1+ NEXT 2DROP ;
: COV-ROWS  ( rows -- ) BOX-H !  COV BOX-FROM !  0 BOX-PITCH !  BOX-W @ COV# MIN BOX-W !  BOX 'BLEND @ EXECUTE ;    \ all as COV
: TINT-PLAIN ( box -- ) DROP BOX-FROM @ BOX-W @ SAME-INK BOX-H @ COV-ROWS ;
VARIABLE 'TINT  ' TINT-PLAIN 'TINT !
: FILL-AREA ( x y w h -- )
  AREA IF ALPHA# @ DUP FF = IF DROP BOX 'FILL @ EXECUTE ELSE
    BOX-FROM ! BOX-W @ COV# MIN BOX-W ! BOX 'TINT @ EXECUTE THEN THEN ;

\ --- round corners. OUTER is the box, SH-INNER what a border leaves of it: w, h, radius ---
CREATE OUTER C ALLOT   CREATE SH-INNER C ALLOT   VARIABLE CORNERS   \ 1 top left, 2 top right, 4 bottom right, 8 bottom left
VARIABLE SH-X   VARIABLE SH-Y   VARIABLE RING                    \ where that box is; how thick the border is, 0: it is full
: OFF-MID   ( at size r -- d side ) \ twice how far a pixel's middle is outside the middle of the circle; 0: not there. side 0: the first
  >R  OVER R@ < IF DROP R> SWAP - 2* 1- 0 EXIT THEN  R> - - 2* 1+ 0 MAX 1 ;
: COVER     ( x y shape -- c ) \ how much of this pixel is in it, FF: all
  >R  2DUP R@ 4 + @ U< SWAP R@ @ U< AND 0= IF 2DROP R> DROP 0 EXIT THEN
  R@ 4 + @ R@ 8 + @ OFF-MID  ROT R@ @ R@ 8 + @ OFF-MID  ROT 2* OR                       ( dy dx which )
  2 LSHIFT 4821 SWAP RSHIFT CORNERS @ AND F AND 0= IF 2DROP R> DROP FF EXIT THEN
  2DUP 0= SWAP 0= OR IF 2DROP R> DROP FF EXIT THEN  DUP * SWAP DUP * +
  R> 8 + @ >R  R@ 2* 1+ DUP * SWAP - FF * R> 3 LSHIFT / 0 MAX FF MIN ;
VARIABLE DASH-ON   VARIABLE DASH-P   0 DASH-P !     \ 0: solid; else dash length and period in pixels
VARIABLE D-X   VARIABLE D-Y   VARIABLE D-T   VARIABLE D-END
: DASH-SET ( raw -- thickness )
  DUP 4000 AND IF FF AND DUP 3 * DUP DASH-ON ! 2* DASH-P ! EXIT THEN
  DUP 8000 AND IF FF AND DUP DUP DASH-ON ! 2* DASH-P ! EXIT THEN
  FF AND 0 DASH-P ! ;
: DASH-H   ( x y w h -- )
  DASH-P @ 0= IF FILL-AREA EXIT THEN
  D-T !  SWAP D-Y !  OVER + D-END !
  BEGIN DUP D-END @ < WHILE
    DUP D-Y @  OVER D-END @ SWAP - DASH-ON @ MIN  D-T @ FILL-AREA
    DASH-P @ +
  REPEAT DROP ;
: DASH-V   ( x y w h -- )
  DASH-P @ 0= IF FILL-AREA EXIT THEN
  >R D-T ! SWAP D-X !  R> OVER + D-END !
  BEGIN DUP D-END @ < WHILE
    DUP D-END @ SWAP - DASH-ON @ MIN >R  D-X @ OVER D-T @ R> FILL-AREA
    DASH-P @ +
  REPEAT DROP ;
: DASH-ARC? ( x y -- f ) \ x y relative to SH-X SH-Y
  DASH-P @ 0= IF 2DROP -1 EXIT THEN
  OUTER 4 + @ 2 / >R  DUP R@ < IF ELSE OUTER 4 + @ 1- SWAP - THEN  R> DROP
  SWAP OUTER @ 2 / >R  DUP R@ < IF ELSE OUTER @ 1- SWAP - THEN  R> DROP
  OUTER 8 + @ SWAP - + 0 MAX  65 * 7 RSHIFT  DASH-P @ MOD  DASH-ON @ < ;
: COV-AT    ( x y -- c ) \ of the page
  SH-Y @ - SWAP SH-X @ - SWAP  2DUP DASH-ARC? 0= IF 2DROP 0 EXIT THEN  2DUP OUTER COVER
  RING @ ?DUP IF >R ROT R@ - ROT R> - SH-INNER COVER - 0 MAX ELSE NIP NIP THEN  ALPHA# @ DUP FF = IF DROP ELSE * FF / THEN ;
: SHAPE!    ( radius ring -- ) \ for R-X R-Y R-W R-H; the corners are in the bits from 10000
  RING !  DUP 10 RSHIFT CORNERS !  FFFF AND 3FF MIN R-W @ R-H @ MIN 2 / MIN 0 MAX OUTER 8 + !  R-X @ SH-X !  R-Y @ SH-Y !
  R-W @ DUP OUTER ! RING @ 2* - 0 MAX SH-INNER !  R-H @ DUP OUTER 4 + ! RING @ 2* - 0 MAX SH-INNER 4 + !  OUTER 8 + @ RING @ - 0 MAX SH-INNER 8 + ! ;
VARIABLE EDGE                      \ so large are the four parts with the corners
VARIABLE P-X   VARIABLE P-Y        \ the first pixel of a row, on the page
: ROW-AT    ( -- ) CUT-X @ P-X +!  CUT-Y @ P-Y +! ;
: COV-PLAIN ( -- ) \ to COV for the BOX-W pixels from P-X P-Y
  COV P-X @ BOX-W @ COV# MIN FOR 2DUP P-Y @ COV-AT SWAP C! 1+ SWAP 1+ SWAP NEXT 2DROP ;
VARIABLE 'COV-ROW  ' COV-PLAIN 'COV-ROW !
: COV-ROW ( -- ) DASH-P @ IF COV-PLAIN ELSE 'COV-ROW @ EXECUTE THEN ;
: CORNER    ( x y -- )
  2DUP P-Y ! P-X !  EDGE @ DUP AREA IF ROW-AT
    BOX-H @ FOR COV-ROW 1 COV-ROWS  BOX-LINE @ BOX +!  1 P-Y +! NEXT THEN ;
: ALL-CORNERS ( -- )
  R-X @ R-Y @ CORNER  R-X @ R-W @ + EDGE @ - R-Y @ CORNER
  R-X @ R-Y @ R-H @ + EDGE @ - CORNER  R-X @ R-W @ + EDGE @ - R-Y @ R-H @ + EDGE @ - CORNER ;
: ROUND-FILL ( radius -- )
  0 DASH-P !  0 SHAPE!  OUTER 8 + @ EDGE !  ALL-CORNERS
  R-X @ R-Y @ EDGE @ + R-W @ R-H @ EDGE @ 2* - FILL-AREA
  R-X @ EDGE @ + R-Y @ R-W @ EDGE @ 2* - EDGE @ FILL-AREA  R-X @ EDGE @ + R-Y @ R-H @ + EDGE @ - R-W @ EDGE @ 2* - EDGE @ FILL-AREA ;
: ROUND-FRAME ( radius thickness -- )
  R-W @ R-H @ MIN 2 / MIN DUP >R SHAPE!  OUTER 8 + @ R@ MAX R-W @ R-H @ MIN 2 / MIN EDGE !  ALL-CORNERS
  R-X @ EDGE @ + R-Y @ R-W @ EDGE @ 2* - R@ DASH-H  R-X @ EDGE @ + R-Y @ R-H @ + R@ - R-W @ EDGE @ 2* - R@ DASH-H
  R-X @ R-Y @ EDGE @ + R@ R-H @ EDGE @ 2* - DASH-V  R-X @ R-W @ + R@ - R-Y @ EDGE @ + R> R-H @ EDGE @ 2* - DASH-V
  0 DASH-P ! ;

\ Pictures and gradients are drawn row by row, and what is outside or seen through them is mixed back
CREATE ROW-WAS COV# 2* ALLOT
: MIXED?    ( -- f ) ALPHA# @ FF = 0=  OUTER 8 + @ 0= 0= CORNERS @ 0= 0= AND  OR  BOX-W @ COV# 2 / > 0= AND ;
: CELLS-TO  ( from to n -- ) FOR OVER @ OVER ! 4 + SWAP 4 + SWAP NEXT 2DROP ;
VARIABLE 'OP-COPY  ' CELLS-TO 'OP-COPY !
: ROW-ROUND? ( -- f ) ALPHA# @ FF = 0=  P-Y @ SH-Y @ - DUP OUTER 8 + @ <  SWAP OUTER 4 + @ OUTER 8 + @ - < 0= OR OR ;
: KEEP-ROW  ( to -- ) ROW-WAS BOX-W @ 'OP-COPY @ EXECUTE ;
: MIX2      ( back front c -- p ) \ two of the three at once
  DUP 7 RSHIFT + >R  2DUP FF00FF AND R@ * SWAP FF00FF AND 100 R@ - * + 8 RSHIFT FF00FF AND ROT ROT
  FF00 AND 8 RSHIFT R@ * SWAP FF00 AND 8 RSHIFT 100 R> - * + FF00 AND OR FF000000 OR ;
: ROW-BACK-PLAIN ( to back cov count -- )
  FOR DUP C@ DUP FF = IF DROP ELSE
    HOW ! >R 2DUP @ SWAP @ HOW @ MIX2 ROT DUP >R ! R> SWAP R> THEN
    1+ >R 4 + SWAP 4 + SWAP R> NEXT 2DROP DROP ;
VARIABLE 'ROW-BACK  ' ROW-BACK-PLAIN 'ROW-BACK !
: ROW-BACK  ( to -- ) COV-ROW  ROW-WAS COV BOX-W @ 'ROW-BACK @ EXECUTE ;

\ --- the records ---
VARIABLE THIN
: FRAME     ( thickness -- )
  DUP R-W @ MIN R-H @ MIN THIN !
  R-X @ R-Y @ R-W @ THIN @ DASH-H   R-X @ R-Y @ R-H @ + THIN @ - R-W @ THIN @ DASH-H
  R-X @ R-Y @ THIN @ R-H @ DASH-V   R-X @ R-W @ + THIN @ - R-Y @ THIN @ R-H @ DASH-V  0 DASH-P !  DROP ;
: LETTER    ( g -- )
  >R  R-X @ R@ G-LEFT @ +  R-Y @ R@ G-TOP @ +  R@ G-W @  R@ G-H @  AREA IF
    R@ G-W @ DUP BOX-PITCH !  CUT-Y @ * CUT-X @ + R@ G-INK + BOX-FROM !  BOX 'BLEND @ EXECUTE THEN  R> DROP ;
VARIABLE R-FACE   VARIABLE R-SIZE
VARIABLE 'AN-EMOJI                 \ ( a -- ) see PIXELS-ON
: A-LETTER  ( unicode face size -- ) >R OVER F000 - DUP #EMOJIS @ U< IF EMOJI-AT 'AN-EMOJI @ EXECUTE 2DROP R> DROP EXIT THEN DROP R> GLYPH-OF LETTER ;
: LETTERS   ( a count -- )
  FOR  R-X @ R-SIZE @ - AT-X @ ALL-W @ + > IF R> 2DROP EXIT THEN                \ the rest is beyond the right edge
    DUP W@ R-FACE @ R-SIZE @
    R-X @ R-SIZE @ 2* + AT-X @ < 0= IF >R 2DUP R@ A-LETTER R> THEN ADVANCE R-X +!  2 + NEXT DROP ;

\ --- pictures: R G B A, the colors already times A, of any size. They fill R-W R-H; larger ones are smooth ---
VARIABLE 'PIXELS                   \ ( node -- a w h | 0 ) if we have them
: NO-PIXELS DROP 0 ;   ' NO-PIXELS 'PIXELS !
VARIABLE S-FROM   VARIABLE S-WIDE  \ the first pixel, and how many in a row
VARIABLE S-X   VARIABLE S-Y   VARIABLE S-W   VARIABLE S-H       \ the part that is shown
VARIABLE SAMPLE-X   VARIABLE X-STEP   VARIABLE Y-AT   VARIABLE Y-STEP     \ there, in 1/10000 of a pixel
: FITTED-IN ( fit -- ) \ 1: the box is full, the rest cut off; 2, 3: all of it is in the box; 0: stretched
  DUP 1 = IF DROP
    S-H @ R-W @ * R-H @ / 1 MAX S-W @ MIN  S-W @ R-H @ * R-W @ / 1 MAX S-H @ MIN
    S-H @ OVER - 2 / S-Y ! S-H !  S-W @ OVER - 2 / S-X ! S-W ! EXIT THEN
  IF S-W @ R-H @ * S-H @ / 1 MAX R-W @ MIN  S-H @ R-W @ * S-W @ / 1 MAX R-H @ MIN
    R-H @ OVER - 2 / R-Y +! R-H !  R-W @ OVER - 2 / R-X +! R-W ! THEN ;
\ Layout and source ranges for picture damage, using the same fit as PICTURE.
: PAINT-PICTURE-ROWS ( rec source-width source-height -- y height source-y source-height )
  S-H ! S-W !  0 DUP S-X ! DUP S-Y ! R-X !
  DUP OF-REC  DUP Y-OF 0 RIM + R-Y !
  DUP W-OF 3 RIM - 1 RIM - 0 MAX R-W !
  H-OF 0 RIM - 2 RIM - 0 MAX R-H !
  R-W @ 1- FFFF U< R-H @ 1- FFFF U< AND IF
    .HOW S@ 4 RSHIFT 3 AND FITTED-IN
    R-Y @ R-H @ S-Y @ S-H @
  ELSE 0 0 0 0 THEN ;
: STEPS     ( from size to missing -- at step ) >R SWAP 10 LSHIFT SWAP /  SWAP 10 LSHIFT OVER R> * + OVER 1 RSHIFT +  SWAP ;
: OVER!     ( to p -- )
  DUP 18 RSHIFT DUP FF = IF DROP SWAP ! EXIT THEN  DUP 0= IF 2DROP DROP EXIT THEN
  DUP 7 RSHIFT + 100 SWAP - >R  OVER @ DUP FF00FF AND R@ * 8 RSHIFT FF00FF AND  SWAP 8 RSHIFT FF00FF AND R> * FF00FF00 AND OR + FF000000 OR SWAP ! ;
: SOURCE-ROW ( y -- a ) S-WIDE @ * 4 * S-FROM @ + ;
: NEAREST-PLAIN ( to -- ) \ a row
  Y-AT @ 10 RSHIFT SOURCE-ROW  SAMPLE-X @  BOX-W @ FOR                                  ( to row x )
    2DUP 10 RSHIFT 4 * + @ >R  X-STEP @ +  ROT DUP R> OVER! 4 + ROT ROT NEXT 2DROP DROP ;
VARIABLE 'NEAREST-ROW  ' NEAREST-PLAIN 'NEAREST-ROW !
VARIABLE FLIP-X?   0 FLIP-X? !
: NEAREST ( to -- ) FLIP-X? @ IF NEAREST-PLAIN ELSE 'NEAREST-ROW @ EXECUTE THEN ;
VARIABLE MUCH   VARIABLE ROW1   VARIABLE ROW2   VARIABLE DEEPER   VARIABLE LEFT1   VARIABLE RIGHT1   VARIABLE LAST-X
CREATE PICTURE-ROW-ARGS 24 ALLOT
: PICTURE-ROW-STEPS ( -- )
  SAMPLE-X @ PICTURE-ROW-ARGS 18 + ! X-STEP @ PICTURE-ROW-ARGS 1C + ! BOX-W @ PICTURE-ROW-ARGS 20 + ! ;
: NEAREST-ROW-ARGS ( to -- a )
  PICTURE-ROW-ARGS ! Y-AT @ 10 RSHIFT SOURCE-ROW PICTURE-ROW-ARGS 4 + !
  PICTURE-ROW-STEPS PICTURE-ROW-ARGS ;
: SMOOTH-ROW-ARGS ( to -- a )
  PICTURE-ROW-ARGS ! ROW1 @ PICTURE-ROW-ARGS 4 + ! ROW2 @ PICTURE-ROW-ARGS 8 + ! DEEPER @ PICTURE-ROW-ARGS C + !
  S-X @ 10 LSHIFT PICTURE-ROW-ARGS 10 + ! S-X @ S-W @ + 1- PICTURE-ROW-ARGS 14 + !
  PICTURE-ROW-STEPS PICTURE-ROW-ARGS ;
: BETWEEN2  ( p q n -- p' ) \ n of 100 is q; two colors at once
  MUCH !  2DUP FF00FF AND MUCH @ * SWAP FF00FF AND 100 MUCH @ - * + 8 RSHIFT FF00FF AND ROT ROT
  8 RSHIFT FF00FF AND MUCH @ * SWAP 8 RSHIFT FF00FF AND 100 MUCH @ - * + FF00FF00 AND OR ;
: FROM-TWO  ( x -- p ) 4 * DUP ROW1 @ + @ SWAP ROW2 @ + @ DEEPER @ BETWEEN2 ;
: HALF-LESS ( at first -- at' ) 10 LSHIFT SWAP 8000 - MAX ;
: SMOOTH-PLAIN ( to -- ) \ a row, each from the four around it
  -1 LAST-X !
  SAMPLE-X @  BOX-W @ FOR                                                               ( to x )
    DUP S-X @ HALF-LESS DUP 10 RSHIFT DUP LAST-X @ = IF DROP ELSE
      DUP LAST-X !  DUP FROM-TWO LEFT1 !  1+ S-X @ S-W @ + 1- MIN FROM-TWO RIGHT1 ! THEN
    8 RSHIFT FF AND LEFT1 @ RIGHT1 @ ROT BETWEEN2  ROT DUP >R SWAP OVER! R> 4 + SWAP X-STEP @ + NEXT 2DROP ;
VARIABLE 'SMOOTH-ROW  ' SMOOTH-PLAIN 'SMOOTH-ROW !
: SMOOTH    ( to -- )
  Y-AT @ S-Y @ HALF-LESS DUP 8 RSHIFT FF AND DEEPER !
  10 RSHIFT DUP SOURCE-ROW ROW1 !  1+ S-Y @ S-H @ + 1- MIN SOURCE-ROW ROW2 !
  FLIP-X? @ IF SMOOTH-PLAIN ELSE 'SMOOTH-ROW @ EXECUTE THEN ;
: PIXELS-ON ( a w h fit -- )
  >R S-H ! DUP S-W ! S-WIDE ! S-FROM !  0 S-X ! 0 S-Y !  R> FITTED-IN
  R-X @ R-Y @ R-W @ R-H @ AREA 0= IF EXIT THEN
  S-X @ S-W @ R-W @ CUT-X @ STEPS X-STEP ! SAMPLE-X !
  FLIP-X? @ IF
    X-STEP @ NEGATE X-STEP !
    S-X @ S-W @ + 10 LSHIFT  X-STEP @ CUT-X @ * +  X-STEP @ 2 / +  SAMPLE-X !
  THEN
  S-Y @ S-H @ R-H @ CUT-Y @ STEPS Y-STEP ! Y-AT !
  R-X @ P-X ! R-Y @ P-Y ! ROW-AT  MIXED?
  BOX @ BOX-H @ FOR                                                                     ( mixed? to )
    OVER IF ROW-ROUND? ELSE 0 THEN DUP >R IF DUP KEEP-ROW THEN
    DUP X-STEP @ ABS Y-STEP @ MIN 10000 < IF SMOOTH ELSE NEAREST THEN  R> IF DUP ROW-BACK THEN
    1 P-Y +!  Y-STEP @ Y-AT +!  BOX-LINE @ + NEXT 2DROP ;
: AN-EMOJI  ( a -- ) \ an em on a side, in the middle of its 1.25 em, and of the letters' height
  R-X @ >R R-Y @ >R R-W @ >R R-H @ >R  R-SIZE @ DUP R-W ! R-H !  R-SIZE @ 8 / R-X +!  R-FACE @ R-SIZE @ TALL-AS R-SIZE @ - 2 / R-Y +!
  \ A preceding rounded background does not clip the glyph itself.
  0 0 SHAPE! EMOJI-S DUP 0 PIXELS-ON  R> R-H ! R> R-W ! R> R-Y ! R> R-X ! ;   ' AN-EMOJI 'AN-EMOJI !
: ITS-SHAPE ( record -- ) DUP 14 + @ 8 RSHIFT FF AND FF XOR ALPHA# !  1C + @ 0 SHAPE! ;
: PICTURE   ( record -- ) \ or its gray place
  DUP ITS-SHAPE  R-W @ 1- FFFF U< R-H @ 1- FFFF U< AND IF DUP 18 + @ 'PIXELS @ EXECUTE ?DUP IF >R ROT 14 + @ 3 AND R> SWAP PIXELS-ON EXIT THEN THEN
  14 + @ 8 AND IF EXIT THEN                                    \ a canvas on which nothing was drawn
  EEEEEE INK! R-X @ R-Y @ R-W @ R-H @ FILL-AREA  BBBBBB INK! 1 FRAME ;
CREATE ALL-OF 14 ALLOT             \ TO AT-X AT-Y ALL-W ALL-H as PAINT-TO was given them
: AREA>     ( a -- ) TO @ OVER !  AT-X @ OVER 4 + !  AT-Y @ OVER 8 + !  ALL-W @ OVER C + !  ALL-H @ SWAP 10 + ! ;
: >AREA     ( a -- ) DUP @ TO !  DUP 4 + @ AT-X !  DUP 8 + @ AT-Y !  DUP C + @ ALL-W !  10 + @ ALL-H ! ;
: NARROW    ( -- ) \ nothing beside R-X R-Y R-W R-H is touched
  AT-X @ >R  R-X @ R@ MAX DUP AT-X !  R-X @ R-W @ + ALL-W @ R@ + MIN OVER - 0 MAX ALL-W !  R> - 4 * TO +!
  AT-Y @ >R  R-Y @ R@ MAX DUP AT-Y !  R-Y @ R-H @ + ALL-H @ R@ + MIN OVER - 0 MAX ALL-H !  R> - BOX-LINE @ * TO +! ;

\ What a box with round corners cuts off: the pixels in its corners are kept, and mixed back when no more is cut to it
VARIABLE KEPT-AT   0 KEPT-AT !     \ 0, or where, 4 bytes each
VARIABLE BACK?   CREATE CLIP-BOX 14 ALLOT                        \ x y w h, radius and corners
: ONE-KEPT  ( x y a -- )
  >R  2DUP P-Y ! P-X !  EDGE @ DUP AREA IF ROW-AT
    BOX @ R@  BOX-H @ FOR                                                               ( to kept )
      BACK? @ IF COV-ROW  2DUP COV BOX-W @ 'ROW-BACK @ EXECUTE
      ELSE 2DUP BOX-W @ 'OP-COPY @ EXECUTE THEN
      BOX-W @ 4 * +  SWAP BOX-LINE @ + SWAP  1 P-Y +! NEXT 2DROP THEN R> DROP ;
: ALL-KEPT  ( -- )
  R-X @ >R R-Y @ >R R-W @ >R R-H @ >R  CLIP-BOX DUP @ R-X ! DUP 4 + @ R-Y ! DUP 8 + @ R-W ! DUP C + @ R-H !  FF ALPHA# !
  10 + @ 0 SHAPE!  OUTER 8 + @ EDGE !  4 FOR
    R@ 1- DUP 1 AND IF R-W @ EDGE @ - ELSE 0 THEN R-X @ +  OVER 2 AND IF R-H @ EDGE @ - ELSE 0 THEN R-Y @ +
    ROT EDGE @ DUP * 4 * * KEPT-AT @ + ONE-KEPT NEXT  R> R-H ! R> R-W ! R> R-Y ! R> R-X ! ;
: CLIP-END  ( -- ) KEPT-AT @ IF -1 BACK? !  ALL-KEPT  0 KEPT-AT ! THEN ;
: ONLY-IN   ( record -- )
  CLIP-END  ALL-OF >AREA NARROW
  DUP 18 + @ FFFF AND 1 400 WITHIN OVER 1C + @ AND IF
    DUP 4 + CLIP-BOX 4 CELLS-TO  DUP 18 + @ CLIP-BOX 10 + !  1C + @ KEPT-AT !  0 BACK? ! ALL-KEPT ELSE DROP THEN ;

\ --- a picture behind a box; the record after it says where: x y w h, 14: once ---
CREATE AREA0 14 ALLOT   VARIABLE B-A   VARIABLE B-W   VARIABLE B-H   VARIABLE ONCE?   VARIABLE TILES#
: BEHIND    ( record -- )
  DUP 30 + @ 1 7FFF WITHIN OVER 2C + @ 1 7FFF WITHIN AND 0= IF DROP EXIT THEN
  DUP 18 + @ 'PIXELS @ EXECUTE ?DUP 0= IF DROP EXIT THEN  B-H ! B-W ! B-A !
  AREA0 AREA>  NARROW  ALL-W @ 0= ALL-H @ 0= OR IF DROP AREA0 >AREA EXIT THEN
  DUP ITS-SHAPE  20 +  DUP 14 + @ DUP 4 AND ONCE? ! 20 AND FLIP-X? !  DUP C + @ R-W !  DUP 10 + @ R-H !  400 TILES# !
  DUP 4 + @ SWAP 8 + @                                                                 ( x y )
  ONCE? @ 0= IF AT-Y @ OVER - R-H @ MOD DUP 0< IF R-H @ + THEN AT-Y @ SWAP - NIP
    SWAP AT-X @ OVER - R-W @ MOD DUP 0< IF R-W @ + THEN AT-X @ SWAP - NIP SWAP THEN
  BEGIN DUP R-Y !  OVER
    BEGIN R-X !  B-A @ B-W @ B-H @ 0 PIXELS-ON  -1 TILES# +!
      R-X @ R-W @ +  ONCE? @ 0=  TILES# @ 0 > AND  OVER AT-X @ ALL-W @ + < AND WHILE REPEAT DROP
    R-H @ +  ONCE? @ 0=  TILES# @ 0 > AND  OVER AT-Y @ ALL-H @ + < AND WHILE REPEAT 2DROP  0 FLIP-X? !  AREA0 >AREA ;

\ --- gradients: 18: 1, sides (0: by angle), number of colors, x and y of its direction (2 each); each color and its place ---
CREATE COLORS 400 ALLOT            \ fallback / default 256-stop LUT
VARIABLE GRAD-LUT   COLORS GRAD-LUT !
8 CONSTANT G-LUT-SLOTS
G-LUT-SLOTS 400 * BUFFER G-LUTS
CREATE G-LUT-TAGS G-LUT-SLOTS 10 * ALLOT   G-LUT-TAGS G-LUT-SLOTS 10 * ERASE
VARIABLE G-LUT-NEXT   0 G-LUT-NEXT !
VARIABLE G-AT   VARIABLE G-X   VARIABLE G-Y   VARIABLE G-T
VARIABLE G-LUT-N   VARIABLE G-LUT-H1   VARIABLE G-LUT-H2   VARIABLE G-LUT-C0
: G-STOP    ( i -- a ) 8 * G-AT @ + 10 + ;
: SEEN-OF   ( color -- alpha ) 18 RSHIFT FF XOR ;
: G-MIX     ( c1 c2 part -- pixel ) \ part of FF is c2; a color one does not see has that of the other
  >R  OVER SEEN-OF 0= IF NIP DUP FF000000 OR SWAP THEN  DUP SEEN-OF 0= IF DROP DUP FF000000 OR THEN
  OVER SEEN-OF OVER SEEN-OF OVER - R@ * FF / +  ROT AS-INK ROT AS-INK R> MIX2      ( alpha ink )
  OVER >R  0 SWAP ROT MIX2 FFFFFF AND  R> 18 LSHIFT OR ;
: G-COLOR   ( place -- pixel )
  0 BEGIN DUP 1+ G-AT @ 8 + @ < IF 2DUP 1+ G-STOP 4 + @ < 0= ELSE 0 THEN WHILE 1+ REPEAT          ( place i )
  2DUP G-STOP 4 + @ <  OVER 1+ G-AT @ 8 + @ = OR IF NIP G-STOP @ DUP 0 G-MIX EXIT THEN
  DUP >R G-STOP 4 + @ - FF *  R@ 1+ G-STOP 4 + @ R@ G-STOP 4 + @ - /  R@ G-STOP @ R> 1+ G-STOP @ ROT G-MIX ;
: G-LUT-BUILD ( dst -- )
  FF ALPHA# @ >R ALPHA# !
  100 FOR R@ 1- 186A0 * FF / G-COLOR OVER R@ 1- 4 * + ! NEXT
  DROP R> ALPHA# ! ;
: G-LUT-HASH ( n -- )
  DUP G-LUT-N !  DUP 811C9DC5 XOR G-LUT-H1 !  DUP 9E3779B9 XOR G-LUT-H2 !
  G-AT @ 10 + DUP @ G-LUT-C0 !
  SWAP FOR
    DUP @ DUP G-LUT-H1 @ XOR 1000193 * G-LUT-H1 !  G-LUT-H2 @ + 85EBCA6B * G-LUT-H2 !
    DUP 4 + @ DUP G-LUT-H1 @ XOR 1000193 * G-LUT-H1 !  G-LUT-H2 @ XOR G-LUT-H2 !
    8 +
  NEXT DROP ;
: G-LUT-TAG ( i -- a ) 4 LSHIFT G-LUT-TAGS + ;
: G-LUT!    ( -- ) \ 8-slot cache keyed by stop count, double hash of all stops, and stop 0
  G-AT @ 8 + @ DUP 1 41 WITHIN 0= IF DROP COLORS DUP GRAD-LUT ! G-LUT-BUILD EXIT THEN
  G-LUT-HASH
  G-LUT-SLOTS FOR
    R@ 1- G-LUT-TAG DUP @ G-LUT-N @ 1+ = IF
      DUP 4 + @ G-LUT-H1 @ = OVER 8 + @ G-LUT-H2 @ = AND SWAP C + @ G-LUT-C0 @ = AND IF
        R> 1- 400 * G-LUTS + GRAD-LUT ! EXIT THEN
    ELSE DROP THEN
  NEXT
  G-LUT-NEXT @ DUP 1+ 7 AND G-LUT-NEXT !
  DUP 400 * G-LUTS + DUP GRAD-LUT ! G-LUT-BUILD
  G-LUT-TAG  G-LUT-N @ 1+ OVER !  G-LUT-H1 @ OVER 4 + !  G-LUT-H2 @ OVER 8 + !  G-LUT-C0 @ SWAP C + ! ;
: SIGNED    ( n -- n' ) FFFF AND DUP 8000 AND IF 10000 - THEN ;
: SHORTER   ( n -- n' ) 1000 * R-W @ R-H @ MAX / ;
: DIRECTION ( -- ) \ to G-X G-Y; into a corner: so that the middle color is in the two others
  G-AT @ 4 + @ ?DUP IF
      DUP A AND IF DUP 5 AND IF R-H @ SHORTER ELSE 1000 THEN OVER 8 AND IF NEGATE THEN ELSE 0 THEN G-X !
      DUP 5 AND IF DUP A AND IF R-W @ SHORTER ELSE 1000 THEN SWAP 1 AND IF NEGATE THEN ELSE DROP 0 THEN G-Y !
    ELSE G-AT @ C + @ DUP SIGNED G-X !  10 RSHIFT SIGNED G-Y ! THEN
  G-X @ ABS R-W @ * G-Y @ ABS R-H @ * + 40 / 1 MAX  G-X @ 40000 * OVER / G-X !  G-Y @ 40000 * SWAP / G-Y ! ;
: G-ROW-ARGS ( to t -- to t gx colors count ) G-X @ GRAD-LUT @ BOX-W @ ;
: G-ROW-PLAIN ( to t -- )
  G-X @ 0= IF
    0 MAX FFFFFF MIN 10 RSHIFT 4 * GRAD-LUT @ + @
    DUP 18 RSHIFT DUP 0= IF 2DROP DROP EXIT THEN
    FF = IF SWAP BOX-W @ FOR 2DUP ! 4 + NEXT 2DROP EXIT THEN
    BOX-W @ FOR 2DUP OVER! SWAP 4 + SWAP NEXT 2DROP EXIT
  THEN
  BOX-W @ FOR 2DUP 0 MAX FFFFFF MIN 10 RSHIFT 4 * GRAD-LUT @ + @ OVER! G-X @ + SWAP 4 + SWAP NEXT 2DROP ;
VARIABLE 'G-ROW  ' G-ROW-PLAIN 'G-ROW !
: G-ROW     ( to t -- ) 'G-ROW @ EXECUTE ;
VARIABLE RG-CX   VARIABLE RG-CY   VARIABLE RG-SX   VARIABLE RG-SY   VARIABLE RG-NY2   VARIABLE RG-Y   VARIABLE RG-FX   VARIABLE RG-OUTER
: RG-ROOT8  ( u -- 0..255 ) \ integer sqrt for u < 0x10000
  DUP FE01 < 0= IF DROP FF EXIT THEN
  0 8 FOR DUP 1 R@ 1- LSHIFT + DUP DUP * >R ROT DUP R> < IF NIP ELSE ROT DROP THEN SWAP NEXT NIP ;
CREATE RG-SQRT 400 ALLOT
: RG-SQRT-INIT ( -- ) 400 FOR R@ 1- DUP 6 LSHIFT RG-ROOT8 SWAP RG-SQRT + C! NEXT ;
RG-SQRT-INIT
: RG-ROW    ( to fx -- )
  BOX-W @ FOR
    DUP ABS 8 RSHIFT DUP 100 < IF
      DUP * RG-NY2 @ + DUP FE01 < IF 6 RSHIFT RG-SQRT + C@ 2 LSHIFT GRAD-LUT @ + @ ELSE DROP RG-OUTER @ THEN
    ELSE DROP RG-OUTER @ THEN
    DUP 18 RSHIFT IF ROT DUP >R SWAP OVER! R> 4 + SWAP ELSE DROP SWAP 4 + SWAP THEN
    RG-SX @ +
  NEXT 2DROP ;
: RADIAL-GRADED ( -- )
  G-AT @ 4 + @ >R
  R@ 80000 AND IF
    R@ SIGNED 10 /  DUP 0< IF R-W @ + THEN
  ELSE R@ FFFF AND  R-W @ * 3E8 / THEN  RG-CX !
  G-AT @ C + @ FFFF AND  R-H @ * 3E8 / RG-CY !
  R@ 40000 AND IF
    G-AT @ C + @ 10 RSHIFT  8 + 4 RSHIFT 1 MAX  DUP
  ELSE
    R@ 20000 AND IF
      R-W @ RG-CX @ - RG-CX @ MIN 1 MAX  R-H @ RG-CY @ - RG-CY @ MIN 1 MAX
    ELSE
      R-W @ RG-CX @ - RG-CX @ MAX 1 MAX  R-H @ RG-CY @ - RG-CY @ MAX 1 MAX
    THEN
    R@ 10000 AND IF R@ 20000 AND IF MIN ELSE MAX THEN DUP THEN
  THEN  R> DROP
  10000 SWAP / 1 MAX RG-SY !  10000 SWAP / 1 MAX RG-SX !
  GRAD-LUT @ 3FC + @ RG-OUTER !
  R-X @ P-X !  R-Y @ P-Y !  ROW-AT
  CUT-Y @ RG-Y !  CUT-X @ RG-CX @ - RG-SX @ * RG-FX !
  BOX @ MIXED?  BOX-H @ FOR                                                             ( to mixed? )
    RG-Y @ RG-CY @ - RG-SY @ * ABS 8 RSHIFT 100 MIN DUP * RG-NY2 !
    RG-NY2 @ FE01 < RG-OUTER @ 18 RSHIFT OR IF
      DUP IF ROW-ROUND? ELSE 0 THEN IF
        OVER KEEP-ROW  OVER RG-FX @ RG-ROW  OVER ROW-BACK
      ELSE OVER RG-FX @ RG-ROW THEN
    THEN
    1 P-Y +!  1 RG-Y +!  SWAP BOX-LINE @ + SWAP
  NEXT 2DROP ;
: GRADED    ( record -- )
  R-W @ 1 20000 WITHIN R-H @ 1 20000 WITHIN AND 0= IF DROP EXIT THEN
  DUP 18 + @ G-AT !  ITS-SHAPE  R-X @ R-Y @ R-W @ R-H @ AREA 0= IF EXIT THEN
  G-LUT!  G-AT @ @ 3 = IF RADIAL-GRADED EXIT THEN
  DIRECTION
  CUT-X @ 2* 1+ R-W @ - G-X @ *  CUT-Y @ 2* 1+ R-H @ - G-Y @ * + -2 AND 2 / 800000 + G-T !  R-X @ P-X !  R-Y @ P-Y !  ROW-AT
  BOX @ MIXED? BOX-H @ FOR                                                              ( to mixed? )
    DUP IF ROW-ROUND? ELSE 0 THEN IF OVER KEEP-ROW OVER G-T @ G-ROW OVER ROW-BACK ELSE
      OVER G-T @ G-ROW THEN
    1 P-Y +!  G-Y @ G-T +!  SWAP BOX-LINE @ + SWAP NEXT 2DROP ;

\ --- a shadow: 18 radius, 1C how soft. The box in the record after it hides its middle ---
VARIABLE SOFT
: PROFILE   ( d -- 0..100 ) \ d pixels inside of an edge
  SOFT @ + DUP 1 < IF DROP 0 EXIT THEN
  DUP SOFT @ 2* < 0= IF DROP 100 EXIT THEN
  80 * SOFT @ / DUP DUP * SWAP 2* 300 SWAP - * 10 RSHIFT ;
: BESIDE    ( at size -- 0..100 ) OVER - 1- PROFILE SWAP PROFILE + 100 - 0 MAX ;
VARIABLE HID-X VARIABLE HID-W VARIABLE HID-Y VARIABLE HID-H VARIABLE LAST-F
VARIABLE SHADE-W VARIABLE SHADE-LEFT
: SHADE-SCALE ( from to factor n -- )
  >R MUCH ! R> FOR OVER C@ MUCH @ * 10 RSHIFT OVER C! 1+ SWAP 1+ SWAP NEXT 2DROP ;
VARIABLE 'SHADE-SCALE  ' SHADE-SCALE 'SHADE-SCALE !
: SHADE-RUN ( -- n ) \ Full vertical coverage repeats until the next edge of the shadow or hidden box.
  CUT-Y @ SOFT @ < IF 1 EXIT THEN
  R-H @ SOFT @ - CUT-Y @ - DUP 0 > 0= IF DROP 1 EXIT THEN
  CUT-Y @ HID-Y @ - DUP HID-H @ U< IF HID-H @ SWAP - ELSE NEGATE THEN
  DUP 0 > IF MIN ELSE DROP THEN
  SHADE-LEFT @ MIN ;
: SHADE-SPAN ( x w -- )
  DUP 0= IF 2DROP EXIT THEN BOX-W ! DUP 4 * BOX +! COV + BOX-FROM !
  BOX 'BLEND @ EXECUTE ;
: SHADE-EDGES ( -- left right )
  HID-X @ 0 MAX SHADE-W @ MIN DUP SHADE-W @ SWAP -
  HID-W @ HID-X @ 0 MIN + 0 MAX MIN OVER + ;
: SHADE-BAND ( factor-and-hidden rows -- )
  BOX-H ! DUP FFF AND ALPHA# @ * DUP 0= IF 2DROP EXIT THEN
  OVER LAST-F @ = IF DROP ELSE OVER LAST-F ! ROW-WAS COV ROT SHADE-W @ 'SHADE-SCALE @ EXECUTE THEN
  0 BOX-PITCH ! BOX @ >R
  1000 AND HID-W @ 0 > AND IF
    SHADE-EDGES SWAP 0 SWAP SHADE-SPAN
    R@ BOX ! DUP SHADE-W @ SWAP - SHADE-SPAN
  ELSE 0 SHADE-W @ SHADE-SPAN THEN R> BOX ! ;
VARIABLE SR-CX   VARIABLE SR-CY   VARIABLE SR-HW   VARIABLE SR-HH   VARIABLE SR-R   VARIABLE SR-ROUT   VARIABLE SR-S   VARIABLE SR-NY2
: SHADE-ROUND ( radius -- )
  FFFF AND  R-W @ R-H @ MIN 2 / MIN  SR-R !
  R-X @ R-W @ 2 / + SR-CX !  R-Y @ R-H @ 2 / + SR-CY !
  R-W @ 2 / SR-R @ - 0 MAX SR-HW !  R-H @ 2 / SR-R @ - 0 MAX SR-HH !
  SR-R @ SOFT @ + 1 MAX DUP SR-ROUT !  10000 SWAP / 1 MAX SR-S !
  R-X @ SOFT @ - R-Y @ SOFT @ - R-W @ SOFT @ 2* + R-H @ SOFT @ 2* + AREA 0= IF EXIT THEN
  R-X @ SOFT @ - CUT-X @ + P-X !  R-Y @ SOFT @ - CUT-Y @ + P-Y !
  BOX-W @ COV# MIN BOX-W !  BOX-H @ FOR
    P-Y @ SR-CY @ - ABS SR-HH @ - 0 MAX  SR-S @ * 8 RSHIFT 100 MIN DUP * SR-NY2 !
    COV P-X @ BOX-W @ FOR
      DUP SR-CX @ - ABS SR-HW @ - 0 MAX  SR-S @ * 8 RSHIFT DUP 100 < IF
        DUP * SR-NY2 @ + DUP FE01 < IF
          6 RSHIFT RG-SQRT + C@  SR-ROUT @ * 8 RSHIFT  SR-R @ SWAP - PROFILE  ALPHA# @ * 8 RSHIFT FF MIN
        ELSE DROP 0 THEN
      ELSE DROP 0 THEN
      ROT SWAP OVER C! 1+ SWAP 1+
    NEXT 2DROP
    1 COV-ROWS  BOX-LINE @ BOX +!  1 P-Y +!
  NEXT ;
: SHADED    ( record -- )
  DUP 1C + @ ?DUP 0= IF 18 + @ ROUND-FILL EXIT THEN SOFT !
  DUP 18 + @ FFFF AND SOFT @ < 0= IF 18 + @ SHADE-ROUND EXIT THEN
  R-X @ SOFT @ - R-Y @ SOFT @ - R-W @ SOFT @ 2* + R-H @ SOFT @ 2* + AREA 0= IF DROP EXIT THEN
  BOX-W @ COV# MIN SHADE-W ! CUT-X @ SOFT @ - CUT-X ! CUT-Y @ SOFT @ - CUT-Y !
  ROW-WAS SHADE-W @ FOR SHADE-W @ R@ - CUT-X @ + R-W @ BESIDE FF MIN OVER C! 1+ NEXT DROP
  DUP 18 + @ FFFF AND >R DUP 24 + @ R@ + R-X @ - CUT-X @ - HID-X ! DUP 2C + @ R> 2* - 0 MAX HID-W !
  DUP 28 + @ R-Y @ - HID-Y ! 30 + @ HID-H ! -1 LAST-F ! BOX-H @ SHADE-LEFT !
  BEGIN SHADE-LEFT @ WHILE
    CUT-Y @ R-H @ BESIDE CUT-Y @ HID-Y @ - HID-H @ U< IF 1000 OR THEN
    SHADE-RUN DUP >R SHADE-BAND R> DUP BOX-LINE @ * BOX +! DUP CUT-Y +! NEGATE SHADE-LEFT +!
  REPEAT ;
: DRAW      ( record -- )
  DUP 4 + @ R-X !  DUP 8 + @ R-Y !  DUP C + @ R-W !  DUP 10 + @ R-H !
  DUP 14 + @ INK!  DUP C@
  DUP 1 = IF OVER 18 + @ ?DUP IF ROUND-FILL ELSE R-X @ R-Y @ R-W @ R-H @ FILL-AREA THEN THEN
  DUP 2 = IF OVER 1+ C@ R-FACE !  OVER 2 + W@ R-SIZE !  OVER DUP 18 + @ SWAP 1C + @ LETTERS THEN
  DUP 3 = IF OVER DUP 14 + @ 4 AND IF BEHIND ELSE PICTURE THEN THEN
  DUP 4 = IF OVER DUP 1C + @ DASH-SET SWAP 18 + @ ?DUP IF SWAP ROUND-FRAME ELSE FRAME THEN THEN
  DUP 5 = IF OVER ONLY-IN THEN  DUP 6 = IF OVER GRADED THEN  7 = IF SHADED ELSE DROP THEN ;
\ --- opacity: save the backdrop, draw the group normally, then mix the two once ---
VARIABLE OP-ROOM   VARIABLE OP-BASE   VARIABLE OP-DEPTH   VARIABLE OP-MAX
VARIABLE OP-ALPHA  VARIABLE OP-BYTES  VARIABLE OP-PIXELS  CREATE OP-FALLBACK 1000 ALLOT
CREATE OP-FRAMES 1000 ALLOT
VARIABLE OP-LIST   VARIABLE OP-COUNT  CREATE OP-AREA 14 ALLOT
VARIABLE OP-X      VARIABLE OP-Y      VARIABLE OP-WIDE  VARIABLE OP-HIGH
: OP-FRAME ( depth -- a ) 4 * OP-FRAMES + ;
: OP-THIS ( -- record ) OP-DEPTH @ 1- OP-FRAME @ ;
: OP-JOIN ( left top right bottom record -- )
  >R R@ 10 + @ MAX R@ 10 + ! R@ C + @ MAX R@ C + !
  R@ 8 + @ MIN R@ 8 + ! R> 4 + DUP @ ROT MIN SWAP ! ;
: OP-BOUNDS ( record -- left top right bottom )
  \ Text may overhang its layout box in any direction.
  DUP C@ 2 = IF DROP AT-X @ AT-Y @ AT-X @ ALL-W @ + AT-Y @ ALL-H @ + EXIT THEN
  DUP C@ 7 = IF DUP 1C + @ ELSE 0 THEN >R
  DUP 4 + @ R@ - OVER 8 + @ R@ -
  ROT DUP C + @ OVER 4 + @ + R@ + SWAP DUP 10 + @ SWAP 8 + @ + R> + ;
: OP-SCAN-DRAW ( record -- )
  DUP C@ 5 = OP-DEPTH @ 0= OR IF DROP EXIT THEN OP-BOUNDS OP-THIS OP-JOIN ;
: OP-SCAN-OPEN ( record -- )
  DUP 18 + @ OP-BASE ! DUP 1C + @ OP-ROOM !
  DUP OP-DEPTH @ OP-FRAME ! 1 OP-DEPTH +! OP-DEPTH @ OP-MAX @ MAX OP-MAX !
  7FFFFFFF OVER 4 + ! 7FFFFFFF OVER 8 + ! -80000000 OVER C + ! -80000000 SWAP 10 + ! ;
: OP-SCAN-CLOSE ( -- )
  OP-DEPTH @ 0= IF EXIT THEN  OP-THIS -1 OP-DEPTH +!
  OP-DEPTH @ IF DUP 4 + @ OVER 8 + @ ROT DUP C + @ SWAP 10 + @ OP-THIS OP-JOIN ELSE DROP THEN ;
: OP-SCAN ( a n -- )
  0 OP-DEPTH ! 0 OP-MAX ! 0 OP-ROOM !
  FOR DUP C@ DUP 8 = IF DROP DUP OP-SCAN-OPEN ELSE 9 = IF OP-SCAN-CLOSE ELSE DUP OP-SCAN-DRAW THEN THEN
    20 + NEXT DROP BEGIN OP-DEPTH @ WHILE OP-SCAN-CLOSE REPEAT ;
: OP-SLOT ( -- a ) OP-DEPTH @ OP-BYTES @ * OP-BASE @ + ;
: OP-RESET ( -- ) CLIP-END ALL-OF >AREA ;
: OP-REGION ( record -- f )
  DUP 4 + @ OVER C + @ OVER > 0= IF 2DROP 0 EXIT THEN DROP
  DUP 8 + @ OVER 10 + @ OVER > 0= IF 2DROP 0 EXIT THEN DROP
  DUP 4 + @ OVER C + @ OVER - >R
  OVER 8 + @ ROT 10 + @ OVER - R> SWAP AREA ;
: OP-OPEN ( record -- )
  OP-RESET
  DUP OP-DEPTH @ OP-FRAME ! OP-REGION IF
    BOX @ OP-SLOT BOX-H @ FOR 2DUP BOX-W @ 'OP-COPY @ EXECUTE BOX-W @ 4 * + SWAP BOX-LINE @ + SWAP NEXT 2DROP
  THEN 1 OP-DEPTH +! ;
: OP-MIX-ROW ( to back alpha width -- )
  SWAP OP-ALPHA ! FOR OVER >R 2DUP @ SWAP @ OP-ALPHA @ MIX2 R> ! 4 + SWAP 4 + SWAP NEXT 2DROP ;
VARIABLE 'OP-MIX  ' OP-MIX-ROW 'OP-MIX !
: OP-CLOSE ( -- )
  OP-RESET OP-DEPTH @ 0= IF EXIT THEN  OP-THIS -1 OP-DEPTH +!
  DUP OP-REGION IF 14 + C@ OP-ALPHA ! ELSE DROP EXIT THEN
  BOX @ OP-SLOT BOX-H @ FOR 2DUP OP-ALPHA @ BOX-W @ 'OP-MIX @ EXECUTE
    BOX-W @ 4 * + SWAP BOX-LINE @ + SWAP NEXT 2DROP ;
\ An invisible group contributes no pixels. Skip the entire subtree,
\ including nested groups, but end the preceding clip as OP-OPEN would.
VARIABLE OP-HIDDEN
: OP-RECORD ( record -- )
  DUP C@ OP-HIDDEN @ IF
    DUP 8 = IF 1 OP-HIDDEN +! THEN 9 = IF -1 OP-HIDDEN +! THEN DROP EXIT
  THEN
  DUP 8 = IF DROP DUP 14 + C@ IF OP-OPEN ELSE DROP OP-RESET 1 OP-HIDDEN ! THEN EXIT THEN
  9 = IF DROP OP-CLOSE ELSE DRAW THEN ;
: OP-PAPER? ( -- f ) \ the first record can initialize the whole destination
  OP-COUNT @ 0= IF 0 EXIT THEN
  OP-LIST @ DUP C@ 1 = OVER 17 + C@ 0= AND OVER 18 + @ 0= AND 0= IF DROP 0 EXIT THEN
  DUP 4 + @ DUP AT-X @ > IF 2DROP 0 EXIT THEN
  OVER C + @ + AT-X @ ALL-W @ + < IF DROP 0 EXIT THEN
  DUP 8 + @ DUP AT-Y @ > IF 2DROP 0 EXIT THEN
  SWAP 10 + @ + AT-Y @ ALL-H @ + < 0= ;
VARIABLE PAINT-AFTER-NODE  0 PAINT-AFTER-NODE !
VARIABLE PAINT-AFTER-BG    0 PAINT-AFTER-BG !
VARIABLE OP-SEEN
: PAINT-AFTER-MATCH? ( record -- f )
  DUP C@ 3 = OVER 18 + @ PAINT-AFTER-NODE @ = AND
  SWAP 14 + @ DUP -4 AND 8 = SWAP 3 AND 1 = 0= AND AND ;
: OP-DRAW ( -- )
  ALL-OF AREA>  0 KEPT-AT ! 0 OP-DEPTH !
  PAINT-AFTER-NODE @ IF
    FF ALPHA# !  PAINT-AFTER-BG @ BOX-INK !  AT-X @ AT-Y @ ALL-W @ ALL-H @ FILL-AREA
    0 OP-HIDDEN !  0 OP-SEEN !
    OP-LIST @ OP-COUNT @ FOR
      OP-SEEN @ IF DUP OP-RECORD ELSE DUP PAINT-AFTER-MATCH? IF -1 OP-SEEN ! THEN THEN
      20 +
    NEXT DROP
  ELSE
    OVER# @ 0= OP-PAPER? 0= AND IF FFFFFF INK!  AT-X @ AT-Y @ ALL-W @ ALL-H @ FILL-AREA THEN
    0 OP-HIDDEN ! OP-LIST @ OP-COUNT @ FOR DUP OP-RECORD 20 + NEXT DROP
  THEN
  CLIP-END BEGIN OP-DEPTH @ WHILE OP-CLOSE REPEAT ;
: OP-TILE ( -- )
  OP-AREA >AREA OP-X @ 4 * OP-Y @ BOX-LINE @ * + TO +!
  OP-X @ AT-X +! OP-Y @ AT-Y +! OP-WIDE @ ALL-W ! OP-HIGH @ ALL-H !
  ALL-W @ ALL-H @ * 4 * OP-BYTES ! OP-DRAW ;
: OP-TILES ( -- )
  OP-ROOM @ OP-MAX @ 4 * < IF OP-FALLBACK OP-BASE ! 1000 OP-ROOM ! THEN
  OP-ROOM @ OP-MAX @ / 4 / OP-PIXELS !
  OP-AREA AREA> 0 OP-Y !
  BEGIN OP-Y @ OP-AREA 10 + @ < WHILE
    OP-AREA C + @ OP-PIXELS @ MIN DUP OP-WIDE ! OP-PIXELS @ SWAP / OP-AREA 10 + @ OP-Y @ - MIN OP-HIGH !
    0 OP-X ! BEGIN OP-X @ OP-AREA C + @ < WHILE
      OP-WIDE @ OP-AREA C + @ OP-X @ - MIN OP-WIDE ! OP-TILE OP-WIDE @ OP-X +! REPEAT
    OP-HIGH @ OP-Y +! REPEAT ;
: PAINT-TO  ( a line w h x y -- )
  AT-Y ! AT-X ! ALL-H ! ALL-W ! BOX-LINE ! TO !
  ALL-W @ 1 < ALL-H @ 1 < OR IF EXIT THEN
  AT-Y @ ALL-H @ PAINT-LIST OP-COUNT ! OP-LIST ! OP-LIST @ OP-COUNT @ OP-SCAN
  OP-MAX @ IF OP-TILES ELSE OP-DRAW THEN ;
NATIVE-OFF
