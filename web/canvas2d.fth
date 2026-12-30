\ canvas2d.fth: the drawing behind CanvasRenderingContext2D, for scripts. Load it behind css.fth, letters.fth, then
\ canvas64.fth (needs paint64.fth), or canvas86.fth or canvasjs.fth and canvaspl.fth; then path2d.fth.
\ Numbers from scripts are ~: the bits of a 32-bit float, one cell each. Any bits may come: what is no number, or not
\ finite, does nothing, as the standard says; far away is cut off; nothing is written beside a canvas. Counts, sizes and
\ numbers of modes are whole. Addresses never come from a script: texts, lists and pixels are those of the caller.
\   K-ROOM ( a n -- )            once: the memory for all canvases, 4.5 MB for the work and 4 bytes a pixel for each
\   K-NEW ( w h -- k | 0 )       a canvas; up to 1F00 on a side, else 0 x 0 without pixels. K-SIZE ( w h k -- ok? ) again, empty
\   K-ON ( k -- )                all words below are for this one     K-GONE ( k -- )  gives it back
\   K-PIXELS ( k -- a w h )      its pixels: R G B A, the colors times A, as pictures of the page; a stays until K-SIZE
\   K-CHANGED ( -- x y w h -1 | 0 )  what has changed since the last time
\   K-SAVE K-RESTORE K-RESET ( -- )
\   K-SHIFT ( ~x ~y -- )  K-SCALE ( ~x ~y -- )  K-TURN ( ~angle -- )  K-TRANSFORM ( ~a ~b ~c ~d ~e ~f -- )  K-SET-TRANSFORM the same
\   K-MATRIX ( -- a ) 6 floats   K-INVERSE ( -- f ) the way back in K-INV
\   K-BEGIN K-SHUT ( -- )  K-MOVE K-LINE ( ~x ~y -- )  K-QUAD ( ~x1 ~y1 ~x ~y -- )  K-CURVE ( ~x1 ~y1 ~x2 ~y2 ~x ~y -- )
\   K-ARC ( ~x ~y ~r ~from ~to back? -- )  K-ELLIPSE ( ~x ~y ~rx ~ry ~turn ~from ~to back? -- )  K-ARCTO ( ~x1 ~y1 ~x2 ~y2 ~r -- )
\   K-RECT ( ~x ~y ~w ~h -- )    K-ROUND-RECT ( ~x ~y ~w ~h radii -- )  at radii 8 floats: rx ry from the left top clockwise
\   K-ASIDE K-BACK               for a Path2D: between them there is another path, empty at first; see there
\   K-FILL K-CLIP ( odd? -- )    odd?: evenodd    K-STROKE ( -- )    K-FILL-RECT K-CLEAR-RECT K-STROKE-RECT ( ~x ~y ~w ~h -- )
\   K-IN-PATH? ( ~x ~y odd? -- f )  K-IN-STROKE? ( ~x ~y -- f )
\   K-WIDTH K-MITER K-DASH-FROM K-ALPHA ( ~ -- )   K-CAP ( 0 butt 1 round 2 square -- )   K-CORNER-AS ( 0 miter 1 round 2 bevel -- )
\   K-DASH ( a n -- )            n floats, up to 1C      K-SMOOTH ( f -- )
\   K-STYLE ( a u which -- )     a color of CSS; which: 0 fills, 1 strokes    K-COLOR ( rgba which -- )  the same as a number, for
\   K-CSS-COLOR ( a u -- rgba -1 | 0 )  a cache of colors: R is the lowest byte, not times A
\   K-LINEAR ( ~x0 ~y0 ~x1 ~y1 -- s | 0 )  K-RADIAL ( ~x0 ~y0 ~r0 ~x1 ~y1 ~r1 -- s | 0 )  K-STOP ( ~offset rgba s -- )
\   K-PATTERN ( a w h how -- s | 0 )  how: 2 repeat to the right, 4 down; copies the pixels    K-PATTERN-AS ( ~a .. ~f s -- )
\   K-PAINT! ( s which -- )      uses it. K-LET-GO ( s -- ) when the script has no hold of it any more
\   K-OP-NAMED ( a u -- )        globalCompositeOperation; K-OP-IS ( n -- ) by number, see there. The four for hue, saturation,
\                                color and luminosity are missing
\   K-SHADOW ( rgba ~blur ~x ~y -- )
\   K-DRAW ( a w h ~sx ~sy ~sw ~sh ~dx ~dy ~dw ~dh -- )  drawImage from pixels as those of K-PIXELS, also our own
\   K-GET ( to x y w h -- )      getImageData, w * h * 4 bytes. K-PUT ( from w h x y dx dy dw dh -- )  putImageData, all whole numbers
\   K-FONT ( a u -- ) of CSS     K-ALIGN ( 0 left 1 center 2 right -- )  K-BASE-LINE ( 0 alphabetic .. see there -- )
\   K-TEXT K-STROKE-TEXT ( a n ~x ~y ~max -- )  n times 16 bits; max: infinity for none    K-MEASURE ( a n -- ~w )
\ To the glass, in canvas mode: the hook 'PIXELS of paint.fth ( node -- a w h | 0 ) gives what K-PIXELS says for a canvas, so it
\ is a picture as any other; K-ON K-CHANGED says which strip to paint again. In GL mode the tiles of tiles.fth
\ are painted by the same words, so that works at once; cheaper is an image of its own for the canvas: w h 1 10 GL-IMAGE, and
\ of what K-CHANGED says only the rows y .. y + h copied to where 0 image GL-LEVEL ( -- a w h line ) says.
\ One drawing at a time: no word here says PAUSE, and they must not be called from two tasks or cores at once.
HEX  NATIVE-ON

\ --- what a drawing is made of ---
: K-MIN!    ( n a -- ) DUP @ ROT MIN SWAP ! ;
: K-MAX!    ( n a -- ) DUP @ ROT MAX SWAP ! ;
VARIABLE K-LEFT   VARIABLE K-TOP   VARIABLE K-WIDE   VARIABLE K-ROWS      \ the part being drawn, and how much of each pixel:
VARIABLE K-COV   VARIABLE K-COV-LINE   VARIABLE K-SPAN-AT   VARIABLE K-SOLID        \ bytes, a line of them; spans or 0; all of it?
VARIABLE K-INK-NOW   VARIABLE K-SOURCE   VARIABLE K-SHARE       \ a pixel; or a word ( x y n -- pixels ), and how much of them
VARIABLE K-OP   CREATE K-MODE-NOW 8 ALLOT                       \ the mode, and it for K-BLEND
\ those 6 bytes are 0 or FF, here as 6 bits: over in out atop, the same for the destination, lighter copy xor multiply screen
CREATE K-MODES 15 C, 2 C, 3 C, 16 C, 7 C, 10 C, 14 C, 13 C, 5 C, 1 C, 17 C, 37 C, 29 C, ALIGN
CREATE K-LIGHTER FF C, 0 C, FF C, 0 C, 0 C, 0 C, ALIGN
-1 K-OP !
: K-OP!     ( mode -- ) DUP K-OP @ = IF DROP EXIT THEN  DUP K-OP !  DUP D < IF K-MODES + C@ 6 FOR DUP R@ 1- RSHIFT 1 AND NEGATE K-MODE-NOW R@ + 1- C! NEXT THEN DROP ;
: K-WIDE-OP? ( -- f ) 1 K-OP @ LSHIFT 2A6 AND ;                  \ does it change what is beside the drawing, too?
: K-PIXEL   ( x y -- a ) K-W * + 2 LSHIFT K-BITS + ;
: K-PREMUL  ( rgba share -- pixel ) OVER 18 RSHIFT * K-/FF  SWAP FF000000 OR SWAP K-PART ;
\ --- gradients and patterns: how often held, kind 1 linear 2 radial 3 pattern, 8: numbers, 20 stops, 24 table, 28 stops ---
\ A gradient has the numbers x0 y0 x1 y1 or x0 y0 r0 x1 y1 r1; a pattern its pixels, w, h, 2 again and again to the right
\ 4 downwards, and at 28 the way back of its own matrix
CREATE K-WAY 18 ALLOT              \ from the canvas to a gradient or a picture, as a matrix
CREATE K-WAY0 18 ALLOT   CREATE K-MOVES 18 ALLOT
CREATE K-ROUNDS 34 ALLOT           \ of K-ROUND
CREATE K-PICKS 2C ALLOT            \ of K-PICK
CREATE K-RAMPS 20 ALLOT            \ of K-RAMP
VARIABLE K-G                       \ the gradient or pattern
: K-G@      ( n -- v ) K-G @ + @ ;
: K-THEN    ( m -- ) \ K-WAY, and then m
  K-WAY K-WAY0 6 K-COPY  DUP K-LINEAR-M 4 K-COPY  0 0 K-LINEAR-M 10 + K-PT!
  K-WAY0 K-PT@ K-TURNED K-WAY K-PT!  K-WAY0 8 + K-PT@ K-TURNED K-WAY 8 + K-PT!  K-WAY0 10 + K-PT@ K-3RD K-MAP K-WAY 10 + K-PT! DROP ;
: K-MOVES!  ( ~a ~d ~e ~f -- m ) K-MOVES 10 + K-PT!  0 SWAP K-MOVES 8 + K-PT!  0 K-MOVES K-PT!  K-MOVES ;
: K-HERE    ( x y -- ~X ~Y ) \ where the middle of this pixel comes from
  SWAP N>~ 3F000000 ~+ SWAP N>~ 3F000000 ~+ K-WAY K-MAP ;
\ A vertical gradient has one sample per row, also after a transform
\ whose horizontal step is zero. Use the same table lookup as K-GRADE.
: K-LINE-ROW ( x y n -- pixels )
  >R K-HERE DROP K-P-ROW @ SWAP
  K-WAY @ ~ABS 0= IF 1 SWAP 0 24 K-G@ K-GRADE K-P-ROW @ DUP @ SWAP R> K-FLOOD
  ELSE R> SWAP K-WAY @ 24 K-G@ K-GRADE THEN K-P-ROW @ ;
: K-ROUND-ROW ( x y n -- pixels ) >R K-HERE K-ROUNDS K-PT! K-P-ROW @ R> K-ROUNDS K-ROUND K-P-ROW @ ;
: K-16.16   ( ~ -- n ) 47800000 ~* ~>N ;
: K-AGAIN   ( ~u ~size -- ~u' ) 2DUP ~/ ~>N N>~ ~* ~- ;
: K-PICK-START ( x y -- )
  K-HERE  K-PICKS 28 + @ 4 AND IF K-PICKS 24 + @ 1+ N>~ K-AGAIN THEN  K-16.16 K-PICKS 4 + !
  K-PICKS 28 + @ 2 AND IF K-PICKS 20 + @ 1+ N>~ K-AGAIN THEN  K-16.16 K-PICKS ! ;
: K-SAMPLED ( n -- pixels ) K-P-ROW @ SWAP K-PICKS K-PICK K-P-ROW @ ;
: K-PICK-ROW ( x y n -- pixels ) >R K-PICK-START R> K-SAMPLED ;
VARIABLE K-SAMPLE-X   VARIABLE K-SAMPLE-Y   VARIABLE K-SAMPLE-N   VARIABLE K-SAMPLE-OPAQUE
VARIABLE K-SRC-OPAQUE   0 K-SRC-OPAQUE !
VARIABLE K-DRAW-OPAQUE  0 K-DRAW-OPAQUE !
NATIVE-OFF
\ Canvas header cell 50 holds K-RAW-BITS when every pixel is known to have alpha = FF.
\ Verifying against the live buffer address and pixel 0 catches untracked K-RESET / K-SIZE.
: K-OPAQUE? ( k -- f )
  DUP 50 + @ ?DUP 0= IF DROP 0 EXIT THEN
  OVER @ = 0= IF DROP 0 EXIT THEN
  DUP 3C + @ IF 38 + @ FF000000 U< 0= EXIT THEN
  @ @ FF000000 U< 0= ;
: K-MARK-OPAQUE ( k -- ) DUP @ SWAP 50 + ! ;
: K-UNOPAQUE ( k -- ) 0 SWAP 50 + ! ;
: K-SYNC-OPAQUE ( -- ) K-NOW @ DUP K-OPAQUE? 0= IF K-UNOPAQUE ELSE DROP THEN ;
: K-FULL-RECT? ( -- f ) K-LEFT @ K-TOP @ OR 0= K-WIDE @ K-W = AND K-ROWS @ K-H = AND ;
NATIVE-ON
: K-REPEAT-ROW ( x y n -- pixels )
  \ The sampler's output stays in K-P-ROW while coverage and global alpha are full.
  K-SOLID @ 0= IF -1 K-SAMPLE-N ! 0 K-SAMPLE-OPAQUE ! K-PICK-ROW EXIT THEN
  >R K-PICK-START
  K-PICKS 4 + @ 10 K-ASR
  DUP K-SAMPLE-Y @ =  K-PICKS @ K-SAMPLE-X @ = AND  R@ K-SAMPLE-N @ = AND IF
    DROP R> DROP K-P-ROW @ EXIT
  THEN K-SAMPLE-Y !  K-PICKS @ K-SAMPLE-X !  R@ K-SAMPLE-N !  R> K-SAMPLED
  K-DRAW-OPAQUE @ K-PICKS 28 + @ 8 AND 0= AND IF -1 ELSE DUP K-SAMPLE-N @ K-OPAQUE-ROW? THEN K-SAMPLE-OPAQUE ! ;
VARIABLE K-DX   VARIABLE K-DY      \ from here to there in a picture that is not turned or scaled
: K-SAME-ROW ( x y n -- pixels ) \ the picture's own, if all of them are there
  K-3RD K-DX @ + DUP K-PICKS 18 + @ < 0= ROT ROT OVER + K-PICKS 20 + @ 1+ > 0= ROT AND            ( x y n f )
  K-3RD K-DY @ + DUP K-PICKS 1C + @ < 0= SWAP K-PICKS 24 + @ > 0= AND AND 0= IF K-PICK-ROW EXIT THEN
  DROP K-DY @ + K-PICKS 1C + @ - K-PICKS 14 + @ *  SWAP K-DX @ + K-PICKS 18 + @ - 2 LSHIFT +  K-PICKS 10 + @ + ;
: K-NEAR?   ( ~ a -- f ) \ hardly beside a whole number? That goes there
  OVER 3F000000 ~+ ~>N DUP ROT ! N>~ ~- ~ABS 3B000000 < ;
: K-ALIKE?  ( -- f ) \ does K-WAY only move, by whole pixels?
  K-WAY @ 3F800000 = K-WAY C + @ 3F800000 = AND  K-WAY 4 + @ K-WAY 8 + @ OR ~ABS 0= AND 0= IF 0 EXIT THEN
  K-WAY 10 + K-PT@ 2DUP ~ABS SWAP ~ABS ~MAX 49000000 > IF 2DROP 0 EXIT THEN  K-DY K-NEAR? SWAP K-DX K-NEAR? AND ;
NATIVE-OFF
VARIABLE K-HOW
: K-PICTURE ( a w x0 y0 x1 y1 how -- ) \ K-SOURCE is this part of a picture, w pixels in a row; K-WAY is set
  K-HOW !  K-PICKS 24 + ! K-PICKS 20 + ! K-PICKS 1C + ! K-PICKS 18 + !
  4 * DUP K-PICKS 14 + !  K-PICKS 1C + @ * + K-PICKS 18 + @ 4 * + K-PICKS 10 + !
  K-WAY @ K-16.16 K-PICKS 8 + !  K-WAY 4 + @ K-16.16 K-PICKS C + !
  K-ALIKE? DUP K-SMOOTHS @ 0= OR 1 AND K-HOW @ OR K-PICKS 28 + !
  IF ['] K-SAME-ROW ELSE ['] K-PICK-ROW THEN K-SOURCE ! ;

\ the table: 100 pixels, each for the middle of its part of 0 .. 1
CREATE K-FROM 10 ALLOT   CREATE K-UNTIL 10 ALLOT   VARIABLE K-SLOPE
: K-FLOATS  ( rgba a -- ) SWAP 4 FOR 2DUP FF AND N>~ SWAP ! 8 RSHIFT SWAP 4 + SWAP NEXT 2DROP ;
: K-STOP-AT ( i -- a ) 8 * 28 + K-G @ + ;
: K-ENTRY   ( i -- 0..100 ) K-STOP-AT @ 43800000 ~* 3F000000 ~+ ~>N ;
: K-BETWEEN-STOPS ( i -- ) \ from stop i to the next one
  DUP K-ENTRY OVER 1+ K-ENTRY OVER - DUP 1 < IF 2DROP DROP EXIT THEN >R SWAP                     ( first i )
  DUP K-STOP-AT 4 + @ K-FROM K-FLOATS  DUP 1+ K-STOP-AT 4 + @ K-UNTIL K-FLOATS
  DUP K-STOP-AT @ OVER 1+ K-STOP-AT @ OVER ~- 43800000 ~* 3F800000 SWAP ~/ K-SLOPE !             ( first i ~at )
  43800000 ~* K-3RD N>~ 3F000000 ~+ SWAP ~- NIP                                                  ( first ~steps )
  4 FOR R@ 1- 4 * DUP K-UNTIL + @ OVER K-FROM + @ ~- K-SLOPE @ ~*  DUP K-3RD K-RAMPS + 10 + !     ( .. i ~step )
      K-3RD ~* OVER K-FROM + @ ~+ SWAP K-RAMPS + ! NEXT DROP
  4 * 24 K-G@ + R> K-RAMPS K-RAMP ;
: K-LAST-STOP ( -- i ) 20 K-G@ 1- ;
: K-TABLED  ( -- f ) \ makes the table of K-G if there is none
  24 K-G@ IF -1 EXIT THEN  20 K-G@ 0= IF 0 EXIT THEN  400 K-GRAB DUP K-G @ 24 + ! 0= IF 0 EXIT THEN
  0 K-STOP-AT 4 + @ FF K-PREMUL 24 K-G@ 0 K-ENTRY K-FLOOD
  K-LAST-STOP 0 BEGIN 2DUP > WHILE DUP K-BETWEEN-STOPS 1+ REPEAT 2DROP
  K-LAST-STOP K-STOP-AT 4 + @ FF K-PREMUL  K-LAST-STOP K-ENTRY DUP 4 * 24 K-G@ + 100 ROT - K-FLOOD  -1 ;
: K-NEW-STYLE ( kind -- style | 0 ) 130 K-GRAB DUP IF DUP 130 K-CLEAN 1 OVER ! SWAP OVER 4 + ! ELSE NIP THEN ;
: K-LINEAR  ( ~x0 ~y0 ~x1 ~y1 -- style | 0 ) 4 K-ARGS IF 1 K-NEW-STYLE DUP IF K-ARG OVER 8 + 4 K-COPY THEN ELSE 0 THEN ;
: K-RADIAL  ( ~x0 ~y0 ~r0 ~x1 ~y1 ~r1 -- style | 0 )
  6 K-ARGS K2 ~0< K5 ~0< OR 0= AND IF 2 K-NEW-STYLE DUP IF K-ARG OVER 8 + 6 K-COPY THEN ELSE 0 THEN ;
: K-STOP    ( ~offset rgba style -- ) \ up to 20 of them, in any order
  DUP 0= IF 2DROP DROP EXIT THEN  K-G !  SWAP DUP K-FINITE? 0= OVER ~0< OR 3F800000 K-3RD ~< OR 20 K-G@ 1F > OR 4 K-G@ 2 > OR IF 2DROP EXIT THEN
  24 K-G@ K-FREE 0 K-G @ 24 + !
  20 K-G@ BEGIN DUP IF 2DUP 1- K-STOP-AT @ ~< ELSE 0 THEN WHILE DUP 1- K-STOP-AT OVER K-STOP-AT 2 K-COPY 1- REPEAT      ( rgba ~at i )
  K-STOP-AT DUP >R ! R> 4 + !  1 K-G @ 20 + +! ;
: K-PATTERN ( a w h how -- style | 0 ) \ a copy of these pixels. how: 2 again and again to the right, 4 downwards
  >R  2DUP 1- K-MOST U< SWAP 1- K-MOST U< AND 0= IF R> 2DROP 2DROP 0 EXIT THEN
  3 K-NEW-STYLE DUP 0= IF R> DROP NIP NIP NIP EXIT THEN  K-G !                                    ( a w h )
  2DUP * 4 * K-GRAB DUP 0= IF 2DROP 2DROP K-G @ K-FREE R> DROP 0 EXIT THEN  K-G @ 8 + !
  2DUP K-G @ 10 + ! K-G @ C + !  * 8 K-G@ SWAP K-COPY  R> 6 AND K-G @ 14 + !
  3F800000 K-G @ 28 + !  3F800000 K-G @ 34 + !  K-G @ ;
: K-PATTERN-AS ( ~a ~b ~c ~d ~e ~f style -- ) \ its own matrix
  K-G !  6 K-ARGS 4 K-G@ 3 = AND IF K-MATRIX K-NEW-M 6 K-COPY  K-ARG K-MATRIX 6 K-COPY
    K-INVERSE IF K-INV K-G @ 28 + 6 K-COPY THEN  K-NEW-M K-MATRIX 6 K-COPY THEN ;
: K-PAINT!  ( style which -- ) \ fills or strokes with it from now on
  8 * K-STYLES + 4 + OVER K-HELD  DUP @ K-LET-GO ! ;
: K-LINEAR-SET ( -- f )
  10 K-G@ 14 K-G@ 8 K-G@ C K-G@ K-PT- 2DUP K-SQUARED 43800000 SWAP ~/ DUP K-FINITE? 0= IF DROP 2DROP 0 EXIT THEN    ( dx dy s )
  K-PT*  2DUP 8 K-G@ C K-G@ K-DOT ~NEG K-MOVES 10 + ! 0 K-MOVES 14 + !
  0 K-MOVES 8 + K-PT!  0 K-MOVES K-PT!  K-MOVES K-THEN  ['] K-LINE-ROW K-SOURCE !  -1 ;
: K-RADIAL-SET ( -- f )
  3F800000 DUP 8 K-G@ ~NEG C K-G@ ~NEG K-MOVES! K-THEN  K-WAY K-PT@ K-ROUNDS 8 + K-PT!
  14 K-G@ 18 K-G@ 8 K-G@ C K-G@ K-PT- 2DUP K-ROUNDS 10 + K-PT!  10 K-G@ K-ROUNDS 18 + !  1C K-G@ 10 K-G@ ~- K-ROUNDS 1C + !
  K-SQUARED DUP K-ROUNDS 1C + @ DUP ~* 2DUP ~+ DUP 0= IF 2DROP 2DROP 0 EXIT THEN  >R ~-           ( all a )
  DUP ~ABS R> 358637BD ~* ~< IF DROP K-ROUNDS 1C + DUP @ 3F800054 ~* DUP ROT ! DUP ~* ~- ELSE NIP THEN     \ as wide as far away
  DUP K-ROUNDS 20 + !  3F800000 SWAP ~/ DUP K-FINITE? 0= IF DROP 0 EXIT THEN  K-ROUNDS 24 + !
  K-ROUNDS 18 + K-PT@ OVER ~* K-ROUNDS 28 + ! DUP ~* K-ROUNDS 2C + !  24 K-G@ K-ROUNDS 30 + !  ['] K-ROUND-ROW K-SOURCE ! -1 ;
: K-STYLED  ( style -- f ) \ to K-SOURCE. Is there anything to see?
  K-G !  K-INVERSE 0= IF 0 EXIT THEN  K-INV K-WAY 6 K-COPY
  4 K-G@ 3 = IF K-G @ 28 + K-THEN  8 K-G@ C K-G@ 0 0 C K-G@ 1- 10 K-G@ 1- 14 K-G@ DUP 6 = 0= 8 AND OR K-PICTURE -1 EXIT THEN
  K-TABLED DUP IF DROP 4 K-G@ 1 = IF K-LINEAR-SET ELSE K-RADIAL-SET THEN THEN ;

\ --- the modes D to 15, pixel by pixel: overlay darken lighten dodge burn hard-light soft-light difference exclusion ---
NATIVE-ON
VARIABLE K-SA   VARIABLE K-DA      \ source and destination: how much there is, and a color of them
VARIABLE K-SC   VARIABLE K-DC
: K-HARD    ( s d sa da -- n ) \ all in FF * FF
  >R >R  OVER 2* R@ > 0= IF * 2* R> R> 2DROP ELSE R@ ROT - R> SWAP 2* ROT R@ SWAP - * SWAP R> * SWAP - THEN ;
: K-DODGE   ( -- n )
  K-DC @ 0= IF 0 EXIT THEN  K-SC @ K-SA @ < 0= IF K-SA @ K-DA @ * EXIT THEN
  K-DC @ K-SA @ * K-SA @ K-SC @ - / K-DA @ MIN K-SA @ * ;
: K-BURN    ( -- n )
  K-DC @ K-DA @ < 0= IF K-SA @ K-DA @ * EXIT THEN  K-SC @ 0= IF 0 EXIT THEN
  K-DA @ K-DC @ - K-SA @ * K-SC @ / K-DA @ MIN K-DA @ SWAP - K-SA @ * ;
: K-SOFT    ( -- n )
  K-DA @ 0= IF 0 EXIT THEN  K-DC @ N>~ K-DA @ N>~ ~/  K-SC @ 2* N>~ K-SA @ N>~ ~/ 3F800000 ~-      ( cb 2cs-1 )
  DUP ~0< IF OVER 3F800000 OVER ~- ~* ~* ELSE
    OVER 3E800000 OVER ~< IF ~SQRT ELSE DUP DUP 41800000 ~* 41400000 ~- ~* 40800000 ~+ ~* THEN K-3RD ~- ~* THEN
  ~+ K-SA @ K-DA @ * N>~ ~* 3F000000 ~+ ~>N 0 MAX K-SA @ K-DA @ * MIN ;
: K-MIXED   ( -- n )
  K-OP @ D = IF K-DC @ K-SC @ K-DA @ K-SA @ K-HARD EXIT THEN  K-OP @ 12 = IF K-SC @ K-DC @ K-SA @ K-DA @ K-HARD EXIT THEN
  K-OP @ 10 = IF K-DODGE EXIT THEN  K-OP @ 11 = IF K-BURN EXIT THEN  K-OP @ 13 = IF K-SOFT EXIT THEN
  K-SC @ K-DA @ * K-DC @ K-SA @ *                                                                ( s d )
  K-OP @ E = IF MIN EXIT THEN  K-OP @ F = IF MAX EXIT THEN  K-OP @ 14 = IF - ABS EXIT THEN  + K-SC @ K-DC @ * 2* - ;
: K-EACH    ( to from n -- )
  FOR DUP 3 + C@ DUP K-SA ! IF  OVER 3 + C@ K-DA !
      3 FOR DUP R@ + 1- C@ K-SC !  OVER R@ + 1- C@ K-DC !
        K-MIXED K-SC @ FF K-DA @ - * + K-DC @ FF K-SA @ - * + K-/FF FF MIN K-3RD R@ + 1- C! NEXT
      K-SA @ K-DA @ + K-SA @ K-DA @ * K-/FF - K-3RD 3 + C! THEN
    4 + SWAP 4 + SWAP NEXT 2DROP ;
: K-PUT-ROW ( to from n -- ) K-OP @ DUP 0= IF DROP K-OVER ELSE D < IF K-MODE-NOW K-BLEND ELSE K-EACH THEN THEN ;
VARIABLE K-X   VARIABLE K-Y   VARIABLE K-N   VARIABLE K-COV-NOW     \ a row
: K-PIXELS-OF ( -- a ) \ what comes there, from K-SOURCE or all of one color; it may be changed if it is in K-P-ROW
  K-SOURCE @ ?DUP IF >R K-X @ K-Y @ K-N @ R> EXECUTE ELSE K-INK-NOW @ K-P-ROW @ K-N @ K-FLOOD K-P-ROW @ THEN ;
: K-SHARED? ( -- f ) K-SOURCE @ 0= 0= K-SHARE @ FF = 0= AND ;
: K-SOME    ( a -- a' ) \ only so much of them as the pixels are covered
  K-SHARED? K-SOLID @ 0= OR IF
    K-P-ROW @ 2DUP = IF 2DROP ELSE K-N @ K-COPY THEN
    K-SOLID @ 0= IF K-P-ROW @ K-COV-NOW @ K-N @ K-TIMES THEN
    K-SHARED? IF K-P-ROW @ K-M-ROW @ K-N @ K-TIMES THEN  K-P-ROW @ THEN ;
: K-IN-MASK ( x y mask -- a ) >R R@ 8 + @ - R@ C + @ * SWAP R@ 4 + @ - + R> 20 + + ;
: K-SPAN@   ( i -- first n ) \ what of row i there is
  K-SPAN-AT @ ?DUP IF SWAP 2 LSHIFT + DUP W@ SWAP 2 + W@ OVER - 0 MAX ELSE DROP 0 K-WIDE @ THEN ;
: K-COV-AT  ( i -- a ) K-COV-LINE @ * K-COV @ + ;
: K-BYTES   ( from to n -- ) >R 2DUP R@ 2 RSHIFT K-COPY  R@ -4 AND + SWAP R@ -4 AND + SWAP R> 3 AND MOVE ;
: K-BESIDE  ( i mask -- cov in-mask ) \ of row i, K-N of them
  >R DUP K-SPAN@ K-N !  2DUP SWAP K-COV-AT + ROT ROT  K-LEFT @ + SWAP K-TOP @ + R> K-IN-MASK ;
: K-UNDER-MASK ( -- ) \ the clip takes some of the coverage away
  K-ROWS @ FOR R@ 1- K-MASK @ K-BESIDE K-N @ K-MASKED NEXT ;
: K-WHOLE-ROW ( i -- ) \ for a mode that changes all inside the clip
  K-LEFT @ K-X ! DUP K-TOP @ + K-Y ! K-WIDE @ K-N !
  K-C-ROW @ K-N @ K-CLEAN  DUP K-SPAN@ ?DUP IF >R SWAP K-COV-AT OVER + SWAP K-C-ROW @ + R> K-BYTES ELSE 2DROP THEN
  K-C-ROW @ K-COV-NOW !  K-PIXELS-OF K-SOME  K-X @ K-Y @ K-PIXEL SWAP                             ( to from )
  K-MASK @ 0= IF K-N @ K-PUT-ROW EXIT THEN
  OVER K-T-ROW @ K-N @ K-COPY  K-T-ROW @ SWAP K-N @ K-PUT-ROW                                   \ where half is in the clip, half of both
  K-X @ K-Y @ K-MASK @ K-IN-MASK K-C-ROW @ K-N @ K-BYTES  K-T-ROW @ K-C-ROW @ K-N @ K-TIMES
  K-C-ROW @ K-N @ 3 + 2 RSHIFT FOR DUP @ -1 XOR OVER ! 4 + NEXT DROP
  DUP K-C-ROW @ K-N @ K-TIMES  K-T-ROW @ K-N @ K-LIGHTER K-BLEND ;
: K-PART-ROW ( i -- )
  DUP K-SPAN@ DUP K-N ! IF  DUP K-LEFT @ + K-X !  OVER K-COV-AT + K-COV-NOW !  K-TOP @ + K-Y !
    K-DRAW-OPAQUE @ K-SOLID @ AND K-OP @ 0= AND K-SHARE @ FF = AND K-MASK @ 0= AND
    K-SOURCE @ ['] K-PICK-ROW = AND IF
      K-X @ K-Y @ K-PICK-START  K-X @ K-Y @ K-PIXEL K-N @ K-PICKS K-PICK EXIT
    THEN
    K-PIXELS-OF K-SOME K-X @ K-Y @ K-PIXEL
    K-SOURCE @ ['] K-REPEAT-ROW = K-SAMPLE-OPAQUE @ AND IF K-N @ K-COPY ELSE SWAP K-N @ K-PUT-ROW THEN
  ELSE 2DROP THEN ;
CREATE K-INK-BOX 20 ALLOT
: K-DAMAGE ( -- ) \ remember for K-CHANGED
  K-LEFT @ K-NEWS K-MIN!  K-TOP @ K-NEWS 4 + K-MIN!  K-LEFT @ K-WIDE @ + K-NEWS 8 + K-MAX!  K-TOP @ K-ROWS @ + K-NEWS C + K-MAX! ;
: K-TOUCHED ( -- ) K-NOW @ K-FORGET-SCALE K-DAMAGE ;
: K-BOXED   ( color -- box ) \ the part, for K-INK and K-FILLED
  K-LEFT @ K-TOP @ K-PIXEL K-INK-BOX !  K-W 4 * K-INK-BOX 4 + !  K-WIDE @ K-INK-BOX 8 + !  K-ROWS @ K-INK-BOX C + !  K-INK-BOX 10 + !  K-INK-BOX ;
VARIABLE K-ST-LAST-Y   VARIABLE K-ST-LAST-DST   VARIABLE K-ST-OPQ
CREATE K-ST-BOX 3C ALLOT
: K-STRETCH-XT S" K-STRETCH-NN" FIND DUP IF 4 + @ THEN ;
K-STRETCH-XT CONSTANT 'K-STRETCH-NN
: K-STRETCH-FAST? ( -- f )
  'K-STRETCH-NN 0= K-DRAW-OPAQUE @ 0= OR IF 0 EXIT THEN
  K-LEFT @ K-TOP @ K-PIXEL K-ST-BOX !  K-W 4 * K-ST-BOX 4 + !
  K-WIDE @ K-ST-BOX 8 + !  K-ROWS @ K-ST-BOX C + !  K-TOP @ K-ST-BOX 10 + !
  K-WAY C + @ K-ST-BOX 14 + !  K-WAY 14 + @ K-ST-BOX 18 + !
  K-PICKS @ K-ST-BOX 1C + !  K-PICKS 8 + @ K-ST-BOX 20 + !
  K-PICKS 10 + K-ST-BOX 24 + 6 K-COPY
  K-ST-BOX 'K-STRETCH-NN EXECUTE ;
: K-STRETCH-BAND ( -- )
  K-LEFT @ K-TOP @ K-PICK-START
  K-STRETCH-FAST? IF EXIT THEN
  K-PICKS 4 + @ 10 K-ASR 1 XOR K-ST-LAST-Y !  0 K-ST-OPQ !
  K-LEFT @ K-TOP @ K-PIXEL
  K-ROWS @ FOR
    K-ROWS @ R@ - K-TOP @ +
    N>~ 3F000000 ~+ K-WAY C + @ ~* K-WAY 14 + @ ~+ K-16.16
    DUP K-PICKS 4 + !  10 K-ASR
    DUP K-ST-LAST-Y @ = IF
      DROP K-ST-OPQ @ IF K-ST-LAST-DST @ OVER K-WIDE @ K-COPY ELSE DUP K-P-ROW @ K-WIDE @ K-OVER THEN
    ELSE
      K-ST-LAST-Y !
      K-DRAW-OPAQUE @ IF
        DUP K-WIDE @ K-PICKS K-PICK  DUP K-ST-LAST-DST !  -1 K-ST-OPQ !
      ELSE
        K-P-ROW @ K-WIDE @ K-PICKS K-PICK
        K-P-ROW @ K-WIDE @ K-OPAQUE-ROW? DUP K-ST-OPQ ! IF
          K-P-ROW @ OVER K-WIDE @ K-COPY  DUP K-ST-LAST-DST !
        ELSE DUP K-P-ROW @ K-WIDE @ K-OVER THEN
      THEN
    THEN
    K-W 4 * +
  NEXT DROP ;
: K-PAINT-BAND ( -- )
  K-OP @ IF K-NOW @ K-UNOPAQUE ELSE K-SYNC-OPAQUE THEN
  K-TOUCHED  K-SHARED? IF K-SHARE @ K-M-ROW @ K-WIDE @ K-SAME THEN
  K-WIDE-OP? IF K-ROWS @ FOR R@ 1- K-WHOLE-ROW NEXT EXIT THEN
  K-MASK @ IF K-UNDER-MASK THEN
  K-SOLID @ K-OP @ 0= AND K-SHARE @ FF = AND K-MASK @ 0= AND
  K-SOURCE @ ['] K-REPEAT-ROW = AND K-PICKS 28 + @ 1 = AND IF K-STRETCH-BAND EXIT THEN
  K-SOURCE @ K-OP @ OR IF K-ROWS @ FOR R@ 1- K-PART-ROW NEXT EXIT THEN
  K-INK-NOW @ K-BOXED  K-COV @ K-INK-BOX 14 + !  K-COV-LINE @ K-INK-BOX 18 + !  K-SPAN-AT @ K-INK-BOX 1C + !  K-INK ;
: K-PREPARE ( which -- f ) \ 0 what fills, 1 what strokes: is there anything to draw?
  8 * K-STYLES + >R  K-MODE @ K-OP!  K-ALPHAS @ K-SHARE !  0 K-SOLID !  0 K-SOURCE !
  R@ @ K-SHARE @ K-PREMUL K-INK-NOW !  R> 4 + @ ?DUP IF K-STYLED EXIT THEN  K-INK-NOW @ K-WIDE-OP? OR 0= 0= ;

\ --- edges to pixels ---
CREATE K-REGION 10 ALLOT           \ left top right bottom: nothing is drawn beside it
CREATE K-AREA 10 ALLOT             \ what of it the edges reach
CREATE K-BOUNDS 18 ALLOT           \ left top right bottom of the edges in 1/100 of a pixel; where the next goes, where no more
CREATE K-R-BOX 1C ALLOT            \ see K-RASTER
VARIABLE 'K-LAY   VARIABLE K-MORE-ROWS   VARIABLE K-NEW-MASK
: K-BAND    ( edges odd? -- edges odd? )
  K-SHEET# K-COV-LINE @ / K-MORE-ROWS @ MIN DUP K-ROWS ! K-R-BOX 14 + !  K-TOP @ K-R-BOX 10 + !
  OVER K-EDGES @ SWAP K-R-BOX K-RASTER  DUP K-INKS @ K-COV-LINE @ ROT K-R-BOX K-SUM  'K-LAY @ EXECUTE
  K-ROWS @ K-TOP +!  K-ROWS @ NEGATE K-MORE-ROWS +! ;
: K-REACHED ( -- ) \ the part of K-REGION with edges
  K-REGION K-AREA 4 K-COPY  K-BOUNDS @ 8 K-ASR K-AREA K-MAX!  K-BOUNDS 4 + @ 8 K-ASR K-AREA 4 + K-MAX!
  K-BOUNDS 8 + @ FF + 8 K-ASR K-AREA 8 + K-MIN!  K-BOUNDS C + @ FF + 8 K-ASR K-AREA C + K-MIN! ;
: K-RENDER  ( edges odd? whole? lay -- ) \ the edges in K-EDGES, each band of rows with lay; whole: also where there are none
  'K-LAY !  IF K-REGION K-AREA 4 K-COPY ELSE K-REACHED THEN
  K-AREA @ K-LEFT !  K-AREA 4 + @ K-TOP !  K-AREA 8 + @ K-LEFT @ - K-WIDE !  K-AREA C + @ K-TOP @ - K-MORE-ROWS !
  K-WIDE @ 1 < K-MORE-ROWS @ 1 < OR IF 2DROP EXIT THEN
  K-SHEET @ K-R-BOX !  K-WIDE @ 18 + -8 AND DUP K-R-BOX 4 + !  K-COV-LINE !
  K-WIDE @ K-R-BOX 8 + !  K-LEFT @ K-R-BOX C + !  K-SPANS @ K-R-BOX 18 + !
  K-INKS @ K-COV !  K-SPANS @ K-SPAN-AT !  0 K-SOLID !
  BEGIN K-BAND K-MORE-ROWS @ 1 < UNTIL 2DROP ;
NATIVE-OFF
\ Edges that go very far away: cut to what is less than 8000 pixels away; beyond the left and the right side go upright ones
45F9C000 CONSTANT K-MUCH
CREATE K-E 10 ALLOT                \ x y x y
VARIABLE K-LIMIT   VARIABLE K-CUT
: K-E@      ( n -- ~ ) K-E + @ ;
: K-BEYOND? ( n -- f ) K-E@ K-LIMIT @ DUP 0< 0= IF SWAP THEN ~< ;
: K-SPLIT   ( n -- ) \ 0: where y is, when x is at the limit; 4: the other way
  >R K-LIMIT @ R@ K-E@ ~-  R@ 8 + K-E@ R@ K-E@ ~- ~/  R> 4 XOR >R  R@ 8 + K-E@ R@ K-E@ ~- ~*  R> K-E@ ~+ K-CUT ! ;
: K-E,      ( ~x ~y ~x ~y -- ) K-BOUNDS K-EDGE, DROP ;
: K-SIDE    ( ~limit -- done? ) \ the left or the right one
  K-LIMIT !  0 K-BEYOND? 8 K-BEYOND?  2DUP AND IF 2DROP K-LIMIT @ 4 K-E@ K-LIMIT @ C K-E@ K-E, -1 EXIT THEN
  OVER OR 0= IF DROP 0 EXIT THEN  0 K-SPLIT
  IF K-LIMIT @ 4 K-E@ K-LIMIT @ K-CUT @ K-E, K-E ELSE K-LIMIT @ K-CUT @ K-LIMIT @ C K-E@ K-E, K-E 8 + THEN
  K-LIMIT @ K-CUT @ ROT K-PT! 0 ;
: K-END-SIDE ( ~limit -- gone? ) \ the upper or the lower one
  K-LIMIT !  4 K-BEYOND? C K-BEYOND?  2DUP AND IF 2DROP -1 EXIT THEN
  OVER OR 0= IF DROP 0 EXIT THEN  4 K-SPLIT  K-CUT @ K-LIMIT @ ROT IF K-E ELSE K-E 8 + THEN K-PT! 0 ;
: K-FAR-EDGE ( -- )
  K-MUCH K-END-SIDE IF EXIT THEN  K-MUCH ~NEG K-END-SIDE IF EXIT THEN
  K-MUCH K-SIDE IF EXIT THEN  K-MUCH ~NEG K-SIDE IF EXIT THEN  K-E K-PT@ K-E 8 + K-PT@ K-E, ;
CREATE K-PART0 8 ALLOT   CREATE K-BEFORE 8 ALLOT
: K-FAR-TO  ( ~x ~y -- ) K-BEFORE K-PT@ K-E K-PT!  2DUP K-E 8 + K-PT!  K-BEFORE K-PT!  K-FAR-EDGE ;
: K-FRESH   ( -- ) 7FFFFFFF DUP K-BOUNDS K-PT! 80000000 DUP K-BOUNDS 8 + K-PT!  K-EDGES @ DUP K-MOST-EDGES 10 * + K-BOUNDS 10 + K-PT! ;
: K-FAR-EDGES ( points n -- )
  K-FRESH  0 0 K-PART0 K-PT! 0 0 K-BEFORE K-PT!
  FOR DUP K-PT@ OVER 1 AND IF K-PART0 K-PT@ K-FAR-TO 2DUP K-PART0 K-PT! K-BEFORE K-PT! ELSE K-FAR-TO THEN 8 + NEXT DROP  K-PART0 K-PT@ K-FAR-TO ;
NATIVE-ON
: K-EDGED   ( points n -- edges ) \ to K-EDGES
  K-FRESH  DUP 0= IF NIP EXIT THEN  2DUP K-EDGES @ K-BOUNDS K-TO-EDGES                             ( points n end )
  K-BOUNDS @ -1F4000 < K-BOUNDS 4 + @ -1F4000 < OR K-BOUNDS 8 + @ 1F4000 > OR K-BOUNDS C + @ 1F4000 > OR
  IF DROP K-FAR-EDGES K-BOUNDS 10 + @ ELSE NIP NIP THEN  K-EDGES @ - 4 RSHIFT ;
\ --- shadows: the shape, or what of the picture is there, three times blurred by a box ---
VARIABLE K-SH                      \ a byte a pixel, K-SH-W in a row, the first one at K-SH-X K-SH-Y
VARIABLE K-SH-W   VARIABLE K-SH-H   VARIABLE K-SH-X   VARIABLE K-SH-Y
VARIABLE K-WIDER   VARIABLE K-BOX#   VARIABLE K-L-IN   VARIABLE K-L-OUT
: K-SHADOW-BAND ( -- )
  K-ROWS @ FOR R@ 1- DUP K-SPAN@ ?DUP IF                                          ( i first n )
      K-N ! DUP K-LEFT @ + K-X !  OVER K-TOP @ + K-Y !  SWAP K-COV-AT +                             ( cov )
      K-Y @ K-SH-Y @ - K-SH-W @ * K-X @ K-SH-X @ - + K-SH @ +                                      ( cov to )
      2DUP K-N @ K-BYTES NIP
      K-SOURCE @ IF K-PIXELS-OF 3 + SWAP K-N @ FOR 2DUP C@ SWAP C@ * K-/FF OVER C! 1+ SWAP 4 + SWAP NEXT DROP THEN DROP
    ELSE 2DROP THEN NEXT ;
: K-BOX-LINE ( n off d -- ) \ of K-L-IN to K-L-OUT: the middle of d bytes from i - off on. They are 0 near both ends
  K-BOX# !  K-L-IN @ K-BOX# @ + 1- SWAP -  K-L-OUT @ ROT  K-BOX# @ 10000 OVER / 1+ K-BLUR  K-L-IN @ K-L-OUT @ K-L-IN ! K-L-OUT ! ;
: K-BLUR-LINE ( a step n -- ) \ through both buffers, thrice
  DUP >R K-3RD K-3RD K-L-IN @ 1 R> K-THREAD                  ( a step n )
  K-WIDER @ DUP 1 AND IF >R DUP R@ 2 / R@ K-BOX-LINE DUP R@ 2 / R@ K-BOX-LINE DUP R@ 2 / R> K-BOX-LINE
    ELSE >R DUP R@ 2 / R@ K-BOX-LINE DUP R@ 2 / 1- R@ K-BOX-LINE DUP R@ 2 / R> 1+ K-BOX-LINE THEN
  >R >R >R K-L-IN @ 1 R> R> R> K-THREAD ;
NATIVE-OFF
VARIABLE K-SH-MORE   VARIABLE K-SH-OX   VARIABLE K-SH-OY      \ how far the blur goes; where the shadow falls
: K-BUFFERS ( a -- a ) DUP K-SH-W @ K-SH-H @ MAX 400 + 2DUP 2* K-CLEAN  OVER + 200 + K-L-OUT !  200 + K-L-IN ! ;
: K-SOFTENED ( room -- ) \ K-WIDER > 1
  K-BUFFERS K-SH-H @ FOR R@ 1- K-SH-W @ * K-SH @ + 1 K-SH-W @ K-BLUR-LINE NEXT
  K-BUFFERS K-SH-W @ FOR R@ 1- K-SH @ + K-SH-W @ K-SH-H @ K-BLUR-LINE NEXT DROP ;
: K-OFF     ( ~ -- n ) 3F000000 ~+ ~>N -4000 MAX 4000 MIN ;
: K-SH-SIDE ( i -- ) \ of axis i, 0 or 4: which part of the shape can have a shadow in the clip
  DUP 0= IF K-SH-OX ELSE K-SH-OY THEN @ >R
  DUP K-CLIPS + @ R@ - K-SH-MORE @ - OVER K-REGION + !  8 + DUP K-CLIPS + @ R> - K-SH-MORE @ + SWAP K-REGION + ! ;
: K-SHADOWED ( edges odd? -- ) \ of the edges in K-EDGES; then all is as before
  K-WIDE-OP? IF 2DROP EXIT THEN
  K-SHADE 4 + @ 43800000 OVER ~< IF DROP 43800000 THEN 3F70624D ~* 3F000000 ~+ ~>N DUP 2 < IF DROP 0 THEN DUP K-WIDER !
  3 * 2 / 3 + K-SH-MORE !  K-SHADE 8 + @ K-OFF K-SH-OX !  K-SHADE C + @ K-OFF K-SH-OY !  0 K-SH-SIDE 4 K-SH-SIDE  K-REACHED
  K-AREA @ K-MOST + K-AREA 8 + K-MIN!
  K-AREA 8 + @ K-AREA @ > K-AREA C + @ K-AREA 4 + @ > AND 0= IF 2DROP EXIT THEN  K-AREA K-REGION 4 K-COPY
  K-AREA @ K-SH-MORE @ - K-SH-X !  K-AREA 4 + @ K-SH-MORE @ - K-SH-Y !
  K-AREA 8 + @ K-SH-MORE @ + K-SH-X @ - K-SH-W !  K-AREA C + @ K-SH-MORE @ + K-SH-Y @ - K-SH-H !
  K-SH-W @ K-SH-H @ * DUP K-SH-W @ K-SH-H @ MAX 400 + 2* + 40 + K-GRAB DUP K-SH ! 0= IF 2DROP DROP EXIT THEN
  K-SH @ OVER K-CLEAN  ROT ROT 0 ['] K-SHADOW-BAND K-RENDER                                        ( n )
  K-WIDER @ IF K-SH @ + 3 + -4 AND K-SOFTENED ELSE DROP THEN
  K-SOURCE @ K-INK-NOW @  K-SHADE @  K-SOURCE @ IF K-SHARE @ ELSE K-INK-NOW @ 18 RSHIFT THEN K-PREMUL K-INK-NOW !  0 K-SOURCE !
  K-SH-OX @ K-SH-X +! K-SH-OY @ K-SH-Y +!                                                        \ now on the canvas
  K-SH-X @ K-CLIPS @ MAX K-LEFT !  K-SH-Y @ K-CLIPS 4 + @ MAX K-TOP !
  K-SH-X @ K-SH-W @ + K-CLIPS 8 + @ MIN K-LEFT @ - K-WIDE !  K-SH-Y @ K-SH-H @ + K-CLIPS C + @ MIN K-TOP @ - K-ROWS !
  K-WIDE @ 0 > K-ROWS @ 0 > AND IF
    K-TOP @ K-SH-Y @ - K-SH-W @ * K-LEFT @ K-SH-X @ - + K-SH @ + K-COV !  K-SH-W @ K-COV-LINE !  0 K-SPAN-AT !  0 K-SOLID !
    K-PAINT-BAND THEN
  K-INK-NOW ! K-SOURCE !  K-SH @ K-FREE ;
: K-SHADOW? ( -- f ) \ is there one to be seen?
  K-SHADE 3 + C@ IF K-SHADE 4 + @ K-SHADE 8 + @ OR K-SHADE C + @ OR ~ABS 0= 0= ELSE 0 THEN ;
: K-SHAPE   ( points n odd? -- ) \ all that is drawn goes through here, or is a rectangle
  >R K-EDGED R>  K-SHADOW? IF 2DUP K-SHADOWED THEN  K-CLIPS K-REGION 4 K-COPY  K-WIDE-OP? ['] K-PAINT-BAND K-RENDER ;
: K-FILL    ( odd? -- ) 0 K-PREPARE IF K-PATH K-PATH# @ ROT K-SHAPE ELSE DROP THEN ;

\ --- upright rectangles ---
CREATE K-RECT4 10 ALLOT            \ left top right bottom in 1/100 of a pixel
CREATE K-QUAD-PTS 20 ALLOT
: K-UPRIGHT? ( -- f ) \ does the matrix keep them so?
  K-MATRIX 4 + @ K-MATRIX 8 + @ OR ~ABS 0=  K-MATRIX @ K-MATRIX C + @ OR ~ABS 0= OR ;
: K-SORTED  ( a -- ) DUP 8 + @ OVER @ 2DUP < IF K-3RD 8 + ! SWAP ! ELSE 2DROP DROP THEN ;      \ the smaller one first
: K-RECT4!  ( ~x ~y ~w ~h -- ) \ on the canvas
  K-4TH K-4TH K-PT+ K-MAPPED K-CELL K-RECT4 C + ! K-CELL K-RECT4 8 + !  K-MAPPED K-CELL K-RECT4 4 + ! K-CELL K-RECT4 !
  K-RECT4 K-SORTED K-RECT4 4 + K-SORTED ;
: K-CUT4    ( -- some? ) \ inside the clip
  K-CLIPS @ 8 LSHIFT K-RECT4 K-MAX!  K-CLIPS 4 + @ 8 LSHIFT K-RECT4 4 + K-MAX!
  K-CLIPS 8 + @ 8 LSHIFT K-RECT4 8 + K-MIN!  K-CLIPS C + @ 8 LSHIFT K-RECT4 C + K-MIN!
  K-RECT4 @ K-RECT4 8 + @ <  K-RECT4 4 + @ K-RECT4 C + @ < AND ;
: K-BYTE-OF ( n -- byte ) DUP 8 RSHIFT - ;                       \ 100 is FF
: K-ENDED   ( from to -- first many ) \ of 0 .. 100 of the first pixel, and of the last one
  OVER 8 RSHIFT OVER FF + 8 RSHIFT 1- = IF SWAP - 100 ELSE FF AND DUP 0= IF DROP 100 THEN SWAP FF AND 100 SWAP - SWAP THEN ;
: K-ZONE    ( rows much -- ) \ below the last one
  SWAP DUP K-ROWS ! 1 < IF DROP EXIT THEN
  DUP 100 = IF DROP K-C-ROW @ ELSE K-BYTE-OF K-INKS @ K-WIDE @ K-SAME  K-INKS @ K-C-ROW @ K-WIDE @ K-MASKED K-INKS @ THEN K-COV !
  K-PAINT-BAND  K-ROWS @ K-TOP +! ;
: K-PLAIN   ( -- color -1 | 0 ) \ is it only to be filled with a color?
  K-SOURCE @ K-INK-NOW @ 18 RSHIFT FF = 0= OR IF 0 EXIT THEN
  K-OP @ 0= IF K-INK-NOW @ -1 EXIT THEN  K-OP @ 6 = IF 0 -1 ELSE 0 THEN ;
: K-FILL-SOLID ( pixel -- )
  K-FULL-RECT? IF
    DUP FF000000 U< IF K-NOW @ K-UNOPAQUE ELSE K-NOW @ K-MARK-OPAQUE THEN
    K-W K-H * 10000 U< 0= IF
      3C K-C @ 0= IF K-NEWS 40 K-C 4 K-COPY THEN
      38 K-C ! -1 3C K-C ! K-DAMAGE EXIT
    THEN
  ELSE
    DUP FF000000 U< IF K-NOW @ K-UNOPAQUE ELSE K-SYNC-OPAQUE THEN
  THEN
  K-BOXED K-FILLED K-TOUCHED ;
\ An integer nearest-neighbor draw on a full uniform backdrop can reuse the previous display.
\ The previous destination survives deferred fills. Any pixel write or materialization invalidates it.
VARIABLE K-HELP                    \ a copy, if a canvas is drawn on itself
VARIABLE K-P-A VARIABLE K-P-W VARIABLE K-P-H
CREATE K-SCALE-NOW 40 ALLOT CREATE K-SCALE-WAS 40 ALLOT
VARIABLE K-LAST-SCALE-ROW VARIABLE K-SCALE-ROW-DIRTY
VARIABLE K-SCALE-GAP-Y VARIABLE K-SCALE-GAP-H
\ Each entry is the bottom destination row and the exact sampled source row.
\ Collect the map during the first repeated draw so the initial draw is unchanged.
400 CONSTANT K-SCALE-RUN-LIMIT
CREATE K-SCALE-RUNS K-SCALE-RUN-LIMIT 8 * ALLOT
VARIABLE K-SCALE-RUN#
VARIABLE K-SCALE-OPAQUE
VARIABLE K-BAND-X0 VARIABLE K-BAND-X1
NATIVE-ON
: K-SCALE-RUN ( i -- addr ) 8 * K-SCALE-RUNS + ;
: K-KEEP-SCALE-RUN ( y row -- )
  K-SCALE-RUN# @ K-SCALE-RUN-LIMIT U< IF
    K-SCALE-RUN# @ K-SCALE-RUN >R R@ 4 + ! R> ! 1 K-SCALE-RUN# +!
  ELSE 2DROP THEN ;
: K-SCALE-KEY ( -- )
  K-WAY K-SCALE-NOW 6 K-COPY K-RECT4 K-SCALE-NOW 18 + 4 K-COPY
  K-PICKS 18 + K-SCALE-NOW 28 + 4 K-COPY 38 K-C @ K-SCALE-NOW 38 + ! ;
\ Save just the sampled rectangle. The source can have a different stride on each draw.
: K-SCALE-W ( -- w ) K-PICKS 20 + @ K-PICKS 18 + @ - 1+ ;
: K-SCALE-H ( -- h ) K-PICKS 24 + @ K-PICKS 1C + @ - 1+ ;
: K-SCALE-COUNT ( -- n ) K-SCALE-W K-SCALE-H * ;
: K-SCALE-PAIR ( row -- source saved )
  DUP K-PICKS 14 + @ * K-PICKS 10 + @ + SWAP K-SCALE-W * 4 * K-SCALE-PIXELS @ + ;
: K-REMEMBER-SCALE ( -- )
  0 K-SCALE-GAP-H !
  K-SCALE-COUNT 4 * K-SCALE-CAP @ OVER U< IF
    K-DROP-SCALE DUP K-GRAB-ONCE DUP K-SCALE-PIXELS ! IF K-SCALE-CAP ! ELSE DROP THEN
  ELSE DROP THEN
  K-SCALE-PIXELS @ IF
    K-SCALE-H FOR R@ 1- K-SCALE-PAIR K-SCALE-W K-COPY NEXT
    K-SCALE-NOW K-SCALE-WAS F K-COPY K-NOW @ K-SCALE-CANVAS ! 0 K-SCALE-RUN# ! THEN ;
: K-SCALE-READY? ( -- f )
  3C K-C @ K-OP @ 0= AND K-SHARE @ FF = AND K-HELP @ 0= AND 0= IF 0 EXIT THEN
  K-SOURCE @ ['] K-REPEAT-ROW = K-SCALE-W 0 > AND K-SCALE-H 0 > AND
  K-SCALE-COUNT 80000 U< AND ;       \ cap the optional source snapshot at 2 MiB (covers 640x480 and 800x600)
: K-OPAQUE-SPAN? ( src x0 x1 -- f )
  K-DRAW-OPAQUE @ K-PICKS 28 + @ 8 AND 0= AND IF DROP 2DROP -1 EXIT THEN
  K-PICKS 28 + @ 1 = IF OVER - >R 4 * + R> K-OPAQUE-ROW? ELSE DROP 2DROP 0 THEN ;
: K-COPY-SPAN ( src saved x0 x1 -- src )
  OVER - >R 4 * >R OVER R@ + SWAP R> + R> K-COPY ;
: K-CHANGED-SOURCE? ( row -- f )
  K-SCALE-PAIR 2DUP K-SCALE-W K-DIFF-SPAN DUP 0= IF 2DROP 2DROP 0 EXIT THEN
  K-COPY-SPAN 0 K-SCALE-W K-OPAQUE-SPAN? K-SCALE-OPAQUE ! -1 ;
: K-SCALE-TOUCHED ( y -- )
  \ Changed runs arrive from bottom to top. Pending damage from earlier
  \ draws is already in K-NEWS. Only count gaps with y < its current minimum.
  K-NEWS C + @ IF
    DUP 1+ K-NEWS 4 + @ OVER - DUP K-SCALE-GAP-H @ > IF
      K-SCALE-GAP-H ! K-SCALE-GAP-Y !
    ELSE 2DROP THEN
  THEN
  DUP K-NEWS 4 + K-MIN! 1+ K-NEWS C + K-MAX!
  K-LEFT @ K-NEWS K-MIN! K-LEFT @ K-WIDE @ + K-NEWS 8 + K-MAX! ;
: K-SCALE-COMPOSE ( y -- )
  >R K-LEFT @ R@ K-PIXEL K-SCALE-OPAQUE @ IF
    K-WIDE @ K-PICKS K-PICK
  ELSE
    K-WIDE @ K-SAMPLED K-WIDE @ 38 K-C @ K-OVER-BG
  THEN R> K-SCALE-TOUCHED ;
: K-SCALE-ROW ( y -- )
  DUP >R K-LEFT @ SWAP K-PICK-START
  K-PICKS 4 + @ 10 K-ASR K-PICKS 1C + @ - 0 MAX K-SCALE-H 1- MIN DUP K-LAST-SCALE-ROW @ = IF
    DROP K-SCALE-ROW-DIRTY @ IF K-LEFT @ R@ 1+ K-PIXEL K-LEFT @ R@ K-PIXEL K-WIDE @ K-COPY R@ K-SCALE-TOUCHED THEN
    R> DROP EXIT THEN
  R@ OVER K-KEEP-SCALE-RUN
  DUP K-LAST-SCALE-ROW ! K-CHANGED-SOURCE? DUP K-SCALE-ROW-DIRTY ! IF R@ K-SCALE-COMPOSE THEN R> DROP ;
\ Each cached nearest-neighbour band repeats one source row. Narrow to
\ the differing source columns before expanding the row. For a positive
\ horizontal step the samples for a source interval are contiguous.
: K-BAND-COL ( i -- x ) \ first output column sampling i or later
  DUP 0= IF EXIT THEN K-PICKS 18 + @ + 10 LSHIFT K-PICKS @ -
  0 MAX K-PICKS 8 + @ DUP >R 1- + R> / K-WIDE @ MIN ;
: K-BAND-NARROW ( src -- )
  K-PICKS 28 + @ 1 = K-PICKS 8 + @ 1 10001 WITHIN AND
  K-PICKS @ -20000000 20000000 WITHIN AND 0= IF
    0 K-SCALE-W K-OPAQUE-SPAN? K-SCALE-OPAQUE ! EXIT
  THEN
  K-BAND-X1 @ K-SCALE-W = IF K-WIDE @ ELSE K-BAND-X1 @ K-BAND-COL THEN
  K-BAND-X0 @ K-BAND-COL DUP K-LEFT +! DUP K-PICKS 8 + @ * K-PICKS +!
  - DUP K-WIDE ! IF K-BAND-X0 @ K-BAND-X1 @ K-OPAQUE-SPAN? ELSE DROP 0 THEN K-SCALE-OPAQUE ! ;
: K-PAINT-SCALE-BAND ( bottom before-top -- )
  K-WIDE @ 0= IF 2DROP EXIT THEN
  OVER K-SCALE-COMPOSE
  DUP 1+ K-NEWS 4 + K-MIN!   \ whole run is painted, no gap inside it
  OVER SWAP - 1- OVER 1- K-LEFT @ SWAP K-PIXEL
  ROT K-LEFT @ SWAP K-PIXEL SWAP ROT
  FOR 2DUP K-WIDE @ K-COPY K-W 4 * - NEXT 2DROP ;
: K-SCALE-BAND ( bottom before-top row -- )
  K-SCALE-PAIR 2DUP K-SCALE-W K-DIFF-SPAN DUP 0= IF 2DROP 2DROP 2DROP EXIT THEN
  2DUP K-BAND-X1 ! K-BAND-X0 ! K-COPY-SPAN
  K-LEFT @ >R K-WIDE @ >R
  >R OVER K-LEFT @ SWAP K-PICK-START R>
  K-BAND-NARROW K-PAINT-SCALE-BAND
  R> K-WIDE ! R> K-LEFT ! ;
: K-SCALE-BANDS ( -- )
  K-SCALE-RUN# @ FOR K-SCALE-RUN# @ R@ - DUP K-SCALE-RUN
    DUP @ SWAP 4 + @ ROT 1+ DUP K-SCALE-RUN# @ = IF DROP K-TOP @ 1- ELSE K-SCALE-RUN @ THEN
    SWAP K-SCALE-BAND
  NEXT ;
: K-REPEAT-SCALE? ( -- f )
  K-NOW @ K-SCALE-CANVAS @ = K-SCALE-NOW K-SCALE-WAS F K-ROW= AND 0= IF 0 EXIT THEN
  0 K-SCALE-GAP-H !
  0 3C K-C ! 40 K-C K-NEWS 4 K-COPY -1 K-LAST-SCALE-ROW !
  K-SCALE-RUN# @ 1- K-SCALE-RUN-LIMIT 1- U< IF K-SCALE-BANDS
  ELSE K-ROWS @ FOR K-TOP @ R@ 1- + K-SCALE-ROW NEXT THEN -1 ;
: K-SAME-RECT? ( -- f )
  K-SOURCE @ ['] K-SAME-ROW = K-OP @ 0= AND K-SHARE @ FF = AND 0= IF 0 EXIT THEN
  K-LEFT @ K-DX @ + DUP K-PICKS 18 + @ < 0= SWAP K-WIDE @ + K-PICKS 20 + @ 1+ > 0= AND
  K-TOP @ K-DY @ + DUP K-PICKS 1C + @ < 0= SWAP K-ROWS @ + K-PICKS 24 + @ 1+ > 0= AND AND ;
: K-FILL-BOX ( to pitch w h color -- )
  K-INK-BOX 10 + ! K-INK-BOX C + ! K-INK-BOX 8 + ! K-INK-BOX 4 + ! K-INK-BOX ! K-INK-BOX K-FILLED ;
: K-FILL-FRAME ( color -- )
  >R
  K-TOP @ ?DUP IF R@ K-RAW-BITS ROT K-W * K-FLOOD THEN
  K-H K-TOP @ K-ROWS @ + - ?DUP IF
    R@ K-RAW-BITS K-TOP @ K-ROWS @ + K-W * 4 * + ROT K-W * K-FLOOD
  THEN
  K-LEFT @ ?DUP IF
    K-RAW-BITS K-TOP @ K-W * 4 * + K-W 4 * ROT K-ROWS @ R@ K-FILL-BOX
  THEN
  K-W K-LEFT @ K-WIDE @ + - ?DUP IF
    K-RAW-BITS K-TOP @ K-W * K-LEFT @ + K-WIDE @ + 4 * + K-W 4 * ROT K-ROWS @ R@ K-FILL-BOX
  THEN R> DROP ;
: K-SAME-ADDRS ( -- src dst )
  K-TOP @ K-DY @ + K-PICKS 1C + @ - K-PICKS 14 + @ *
  K-LEFT @ K-DX @ + K-PICKS 18 + @ - 2 LSHIFT + K-PICKS 10 + @ +
  K-RAW-BITS K-TOP @ K-W * K-LEFT @ + 2 LSHIFT + ;
: K-SAME-CONTIG? ( -- f )
  K-WIDE @ K-W = K-PICKS 14 + @ K-W 4 * = AND ;
NATIVE-OFF
: K-SAME-COPY ( -- )
  K-SAME-ADDRS K-SAME-CONTIG? IF K-WIDE @ K-ROWS @ * K-COPY EXIT THEN
  K-ROWS @ FOR 2DUP K-WIDE @ K-COPY K-W 4 * + SWAP K-PICKS 14 + @ + SWAP NEXT 2DROP ;
: K-SAME-BLIT ( -- )
  K-DRAW-OPAQUE @ IF
    3C K-C @ IF
      0 3C K-C ! K-TOUCHED
      38 K-C @ K-FILL-FRAME
      K-SAME-COPY
      K-FULL-RECT? 38 K-C @ FF000000 U< 0= OR IF K-NOW @ K-MARK-OPAQUE ELSE K-NOW @ K-UNOPAQUE THEN EXIT
    THEN
    K-FULL-RECT? 0= IF K-SYNC-OPAQUE THEN
    K-TOUCHED K-SAME-COPY
    K-FULL-RECT? IF K-NOW @ K-MARK-OPAQUE THEN EXIT
  THEN
  3C K-C @ IF
    0 3C K-C ! K-TOUCHED
    38 K-C @ K-FILL-FRAME
    38 K-C @ FF000000 U< IF K-NOW @ K-UNOPAQUE THEN
    38 K-C @ 0= IF K-SAME-COPY EXIT THEN
    K-SAME-ADDRS SWAP K-SAME-CONTIG? IF K-WIDE @ K-ROWS @ * 38 K-C @ K-OVER-BG EXIT THEN
    K-ROWS @ FOR 2DUP K-WIDE @ 38 K-C @ K-OVER-BG K-PICKS 14 + @ + SWAP K-W 4 * + SWAP NEXT 2DROP EXIT
  THEN
  K-SYNC-OPAQUE
  K-TOUCHED K-SAME-ADDRS SWAP K-SAME-CONTIG? IF K-WIDE @ K-ROWS @ * K-OVER EXIT THEN
  K-ROWS @ FOR 2DUP K-WIDE @ K-OVER K-PICKS 14 + @ + SWAP K-W 4 * + SWAP NEXT 2DROP ;
: K-ZONES   ( -- ) \ K-RECT4 with K-SOURCE or K-INK-NOW, if nothing changes beside it and there is no mask
  K-CUT4 0= IF EXIT THEN
  K-RECT4 @ 8 RSHIFT K-LEFT !  K-RECT4 4 + @ 8 RSHIFT K-TOP !  K-RECT4 8 + @ FF + 8 RSHIFT K-LEFT @ - K-WIDE !
  0 K-COV-LINE !  0 K-SPAN-AT !
  K-RECT4 @ K-RECT4 4 + @ OR K-RECT4 8 + @ OR K-RECT4 C + @ OR FF AND 0= IF
    K-RECT4 C + @ 8 RSHIFT K-TOP @ - K-ROWS !  K-PLAIN IF K-FILL-SOLID EXIT THEN
    1 K-SOLID ! K-SAME-RECT? IF K-SAME-BLIT EXIT THEN
    K-SCALE-READY? >R
    R@ IF K-SCALE-KEY K-REPEAT-SCALE? IF R> DROP EXIT THEN THEN
    3C K-C @ K-DRAW-OPAQUE @ AND K-OP @ 0= AND K-SHARE @ FF = AND DUP >R IF
      0 3C K-C ! 38 K-C @ K-FILL-FRAME
    THEN
    FF K-C-ROW @ K-WIDE @ K-SAME  K-C-ROW @ K-COV !  K-PAINT-BAND
    R> IF K-FULL-RECT? 38 K-C @ FF000000 U< 0= OR IF K-NOW @ K-MARK-OPAQUE ELSE K-NOW @ K-UNOPAQUE THEN
    ELSE K-DRAW-OPAQUE @ K-OP @ 0= AND K-SHARE @ FF = AND K-FULL-RECT? AND IF K-NOW @ K-MARK-OPAQUE THEN THEN
    R> IF K-REMEMBER-SCALE THEN EXIT THEN
  FF K-C-ROW @ K-WIDE @ K-SAME
  K-RECT4 @ K-RECT4 8 + @ K-ENDED K-BYTE-OF K-C-ROW @ K-WIDE @ + 1- C!  K-BYTE-OF K-C-ROW @ C@ * K-/FF K-C-ROW @ C!
  K-RECT4 4 + @ K-RECT4 C + @ K-ENDED                                                            ( first last )
  K-RECT4 C + @ FF + 8 RSHIFT K-TOP @ - DUP >R 1 = IF DROP 1 SWAP K-ZONE R> DROP EXIT THEN
  1 K-3RD K-ZONE  R> 2 - 100 K-ZONE  1 SWAP K-ZONE DROP ;
: K-CORNERS ( ~x ~y ~w ~h -- points 4 ) \ on the canvas, shut
  K-4TH K-4TH K-PT+  K-ARG 38 + K-PT!  K-ARG 30 + K-PT!
  K-ARG 30 + K-PT@ K-MAPPED K-QUAD-PTS K-PT!  K-ARG 38 + @ K-ARG 34 + @ K-MAPPED K-QUAD-PTS 8 + K-PT!
  K-ARG 38 + K-PT@ K-MAPPED K-QUAD-PTS 10 + K-PT!  K-ARG 30 + @ K-ARG 3C + @ K-MAPPED K-QUAD-PTS 18 + K-PT!
  K-QUAD-PTS 8 FOR DUP @ K-HOLD -2 AND OVER ! 4 + NEXT DROP  K-QUAD-PTS @ 1 OR K-QUAD-PTS !  K-QUAD-PTS 4 + @ 1 OR K-QUAD-PTS 4 + !
  K-QUAD-PTS 4 ;
: K-ANY-RECT ( ~x ~y ~w ~h -- ) \ with what K-PREPARE has set
  K-UPRIGHT? K-MASK @ 0= AND K-WIDE-OP? 0= AND K-SHADOW? 0= AND IF K-RECT4! K-ZONES ELSE K-CORNERS 0 K-SHAPE THEN ;
: K-FILL-RECT ( ~x ~y ~w ~h -- ) 4 K-ARGS IF 0 K-PREPARE IF K0 K1 K2 K3 K-ANY-RECT THEN THEN ;
: K-CLEAR-RECT ( ~x ~y ~w ~h -- )
  4 K-ARGS IF  0 K-PREPARE DROP  0 K-SOURCE ! FF000000 K-INK-NOW ! 6 K-OP!
    K-SHADE @ 0 K-SHADE !  K0 K1 K2 K3  K-UPRIGHT? K-MASK @ 0= AND IF
      K-RECT4!  K-RECT4 4 FOR DUP @ 80 + -100 AND OVER ! 4 + NEXT DROP  K-ZONES ELSE K-ANY-RECT THEN  K-SHADE ! THEN ;    \ whole pixels, as others do

\ --- the clip: a rectangle, and if it is not only that, how much of each pixel is in it, a byte ---
: K-CLIP-BAND ( -- ) K-ROWS @ FOR R@ 1- K-NEW-MASK @ K-BESIDE K-N @ K-BYTES NEXT ;
: K-WHOLE?  ( edges -- f ) \ is it an upright rectangle of whole pixels, or nothing?
  0 K-N !  K-EDGES @ SWAP FOR
    DUP K-PT@ K-3RD 8 + K-PT@ K-PT- 2DUP OR IF 1 K-N +!  0= SWAP 0= OR 0= IF DROP R> DROP 0 EXIT THEN                \ here whole numbers
      DUP K-PT@ OR OVER 8 + K-PT@ OR OR FF AND IF DROP R> DROP 0 EXIT THEN ELSE 2DROP THEN  10 + NEXT DROP  K-N @ 5 < ;
: K-CLIP    ( odd? -- )
  >R K-PATH K-PATH# @ K-EDGED  K-CLIPS K-REGION 4 K-COPY K-REACHED                               ( edges )
  K-AREA 8 + @ K-AREA @ -  K-AREA C + @ K-AREA 4 + @ -                                            ( edges w h )
  2DUP 1 < SWAP 1 < OR IF 2DROP 0 K-AREA 8 + ! 0 K-AREA ! ELSE
    K-3RD K-WHOLE? IF 2DROP ELSE  2DUP * DUP 60 + K-GRAB DUP K-NEW-MASK ! IF                      ( edges w h n )
        K-NEW-MASK @ SWAP 20 + K-CLEAN  1 K-NEW-MASK @ !  K-AREA K-PT@ K-NEW-MASK @ 4 + K-PT!  K-NEW-MASK @ C + K-PT!   ( edges )
        DUP R@ 0 ['] K-CLIP-BAND K-RENDER  K-REACHED
        K-MASK @ IF K-NEW-MASK @ C + K-PT@ FOR                                                    ( .. w )
            K-AREA @ K-AREA 4 + @ R@ + 1- 2DUP K-NEW-MASK @ K-IN-MASK ROT ROT K-MASK @ K-IN-MASK K-3RD K-MASKED NEXT DROP THEN
        K-MASK @ K-NO-MASK K-NEW-MASK @ K-MASK ! ELSE 2DROP DROP THEN THEN THEN
  DROP R> DROP  K-AREA K-CLIPS 4 K-COPY ;

\ --- strokes: the outline of the line, as a path in K-OUT. It is made on the canvas, but widths, corners and dashes are
\ measured where the matrix comes from. The left side goes up from the start of K-OUT, the right side down from its end ---
CREATE K-NIB 58 ALLOT              \ pairs: where we are; N, D, U of the piece before; of this one; where we began, and N D U there.
: K-NB      ( n -- a ) K-NIB + ;   \ N: half the width to the left, D: forward, both on the canvas; U: the direction, before the matrix
VARIABLE K-HALF                    \ half the width
VARIABLE K-GOING                   \ has it a direction already?
VARIABLE K-DOTTED                  \ only a point, so far
CREATE K-DOT-WAY 8 ALLOT           \ the direction of its ends
VARIABLE K-L0   VARIABLE K-L>   VARIABLE K-R>
: K-OUT-END ( -- a ) K-OUT @ K-MOST-OUT 8 * + ;
: K-L,      ( ~x ~y -- ) K-L> @ DUP 10 + K-R> @ < IF >R K-HOLD -2 AND SWAP K-HOLD -2 AND SWAP R> K-PT! 8 K-L> +! ELSE 2DROP DROP THEN ;
: K-R,      ( ~x ~y -- ) K-R> @ DUP 10 - K-L> @ > IF -8 K-R> +! 8 - >R K-HOLD -2 AND SWAP K-HOLD -2 AND SWAP R> K-PT! ELSE 2DROP DROP THEN ;
: K-P+      ( v -- ~x ~y ) K-PT@ K-NIB K-PT@ K-PT+ ;             \ from where we are
: K-P-      ( v -- ~x ~y ) K-NIB K-PT@ ROT K-PT@ K-PT- ;
VARIABLE K-LEFT-IS                 \ is the left side the one that is outside?
: K-OUTER,  ( ~x ~y -- ) K-LEFT-IS @ IF K-L, ELSE K-R, THEN ;
: K-OUTER   ( v -- ~x ~y ) K-LEFT-IS @ IF K-P+ ELSE K-P- THEN ;
CREATE K-FANNED 48 8 * ALLOT
: K-ROUNDED ( ~cos ~sin -- ) \ from middle + U on, to the outer side; without both ends
  K-NIB K-PT@ K-SPUN K-PT!  K-FAN DUP K-FANNED SWAP K-SPUN 6 K-HOLDS K-SPUN K-SPIN
  2 - 0 MAX K-FANNED 8 + SWAP FOR DUP K-PT@ K-OUTER, 8 + NEXT DROP ;
: K-TURN-90 ( u v -- ) K-PT@ K-SPUN 10 + K-PT! K-PT@ K-SPUN 8 + K-PT!  0 3F800000 K-ROUNDED ;
CREATE K-U 8 ALLOT                 \ the outer N of the piece before
: K-JOIN-ROUND ( ~cos ~sin -- )
  8 K-NB K-PT@ K-LEFT-IS @ 0= IF BF800000 K-PT* THEN K-U K-PT!
  OVER 0< IF  K-U 10 K-NB K-TURN-90  10 K-NB K-P+ K-OUTER,                                         \ first straight on, then the rest
    10 K-NB K-PT@ K-SPUN 8 + K-PT! K-U K-PT@ BF800000 K-PT* K-SPUN 10 + K-PT!  SWAP ~NEG K-ROUNDED
  ELSE K-U K-PT@ K-SPUN 8 + K-PT! 10 K-NB K-PT@ K-SPUN 10 + K-PT!  K-ROUNDED THEN ;
: K-MITER?  ( ~cos -- f ) 3F800000 ~+ K-MITERS @ DUP ~* ~* 40000000 SWAP ~< ;    \ is the tip near enough?
: K-JOIN    ( -- ) \ here, from piece 1 to 2
  18 K-NB K-PT@ 30 K-NB K-PT@ K-DOT  18 K-NB @ 34 K-NB @ ~* 1C K-NB @ 30 K-NB @ ~* ~-            ( cos sin )
  OVER 0< 0= IF 8 K-NB K-PT@ 20 K-NB K-PT@ K-PT- K-SQUARED 3C800000 ~< IF                         \ hardly a corner
      2DROP 8 K-NB K-PT@ 20 K-NB K-PT@ K-PT+ 3F000000 K-PT* K-U K-PT!  K-U K-P+ K-L, K-U K-P- K-R, EXIT THEN THEN
  DUP 0< K-LEFT-IS !                                                                               \ it turns to the right
  K-LEFT-IS @ IF 8 K-NB K-P- K-R, K-NIB K-PT@ K-R, 20 K-NB K-P- K-R, ELSE 8 K-NB K-P+ K-L, K-NIB K-PT@ K-L, 20 K-NB K-P+ K-L, THEN
  8 K-NB K-OUTER K-OUTER,
  OVER 3F780000 ~< 0= K-JOINS @ 0= OR IF  OVER K-MITER? K-3RD 3F780000 ~< 0= OR IF
      DROP 3F800000 ~+ 3F800000 SWAP ~/ >R 8 K-NB K-PT@ 20 K-NB K-PT@ K-PT+ R> K-PT* K-U K-PT!  K-U K-OUTER K-OUTER, ELSE 2DROP THEN
  ELSE K-JOINS @ 1 = IF ~ABS K-JOIN-ROUND ELSE 2DROP THEN THEN
  20 K-NB K-OUTER K-OUTER, ;
: K-AIM     ( ~dx ~dy -- f ) \ N D U of a piece that goes so far on the canvas
  2DUP K-INV @ K-INV 8 + @ K-DOT >R  K-INV 4 + @ K-INV C + @ K-DOT R> SWAP                         ( before the matrix )
  2DUP K-SQUARED ~SQRT 3F800000 SWAP ~/ DUP K-FINITE? 0= IF DROP 2DROP 0 EXIT THEN  K-PT* 2DUP 30 K-NB K-PT!
  K-HALF @ K-PT*  2DUP K-TURNED 28 K-NB K-PT!  ~NEG SWAP K-TURNED 20 K-NB K-PT!  -1 ;
: K-NIB-AT  ( ~x ~y -- ) \ starts a line
  2DUP K-NIB K-PT! 38 K-NB K-PT!  0 K-GOING ! 0 K-DOTTED !  K-L> @ K-L0 ! ;
: K-SET-OUT ( -- ) \ the first piece
  20 K-NB 40 K-NB 6 K-COPY  20 K-NB K-P+ K-L, 20 K-NB K-P- K-R,  1 K-GOING ! ;
: K-NIB-TO  ( ~x ~y -- )
  2DUP K-NIB K-PT@ K-PT- 2DUP K-SQUARED 3727C5AC ~< IF 2DROP 2DROP 1 K-DOTTED ! EXIT THEN
  K-AIM 0= IF 2DROP EXIT THEN  K-GOING @ IF K-JOIN ELSE K-SET-OUT THEN  20 K-NB 8 K-NB 6 K-COPY  K-NIB K-PT! ;
CREATE K-CAP-N 8 ALLOT   CREATE K-CAP-D 8 ALLOT
: K-LID     ( n d ~sign -- ) \ from + N around to - N, on the left side
  DUP >R SWAP K-PT@ ROT K-PT* K-CAP-D K-PT! K-PT@ R> K-PT* K-CAP-N K-PT!  1 K-LEFT-IS !
  K-ENDS @ 2 = IF K-CAP-D K-PT@ K-CAP-N K-PT@ K-PT+ K-U K-PT! K-U K-P+ K-L,  K-CAP-D K-PT@ K-CAP-N K-PT@ K-PT- K-U K-PT! K-U K-P+ K-L, THEN
  K-ENDS @ 1 = IF K-CAP-N K-CAP-D K-TURN-90 K-CAP-D K-P+ K-L,  K-CAP-N K-PT@ BF800000 K-PT* K-CAP-N K-PT!  K-CAP-D K-CAP-N K-TURN-90 THEN ;
: K-RIGHT-SIDE ( -- ) \ behind the left one; it is the way back already
  K-R> @ K-L> @ K-OUT-END K-R> @ - DUP >R 2 RSHIFT K-COPY R> K-L> +!  K-OUT-END K-R> ! ;
: K-STARTS  ( a -- ) DUP K-L> @ < IF DUP @ 1 OR SWAP ! ELSE DROP THEN ;
: K-NIB-END ( -- ) \ a line with two ends
  K-GOING @ 0= IF  K-DOTTED @ K-ENDS @ 0= 0= AND 0= IF EXIT THEN  K-DOT-WAY K-PT@ K-AIM 0= IF EXIT THEN  K-SET-OUT 20 K-NB 8 K-NB 6 K-COPY THEN
  8 K-NB K-P+ K-L, 8 K-NB K-P- K-R,  8 K-NB 10 K-NB 3F800000 K-LID  K-RIGHT-SIDE
  38 K-NB K-PT@ K-NIB K-PT!  40 K-NB 48 K-NB BF800000 K-LID  K-L0 @ K-STARTS ;
: K-NIB-SHUT ( -- ) \ a line that ends where it began: two rings
  38 K-NB K-PT@ K-NIB-TO  K-GOING @ 0= IF K-NIB-END EXIT THEN
  38 K-NB K-PT@ K-NIB K-PT!  40 K-NB 20 K-NB 6 K-COPY K-JOIN  K-L0 @ K-STARTS  K-L> @ K-RIGHT-SIDE K-STARTS ;

VARIABLE K-DASH-I   VARIABLE K-DASH-REST   VARIABLE K-DASHED    \ which dash, how much of it is left; how many we still draw
CREATE K-WALK 8 ALLOT   CREATE K-STEP 8 ALLOT   VARIABLE K-GONE-BY   VARIABLE K-LONG
: K-DASH?   ( -- f ) K-DASH-I @ 1 AND 0= ;
: K-NEXT-DASH ( -- ) K-DASH-I @ 1+ DUP K-DASHES# @ < 0= IF DROP 0 THEN DUP K-DASH-I ! 4 * K-DASHES + @ K-DASH-REST ! ;
: K-DASH-AT ( ~x ~y -- ) \ starts a line
  2DUP K-WALK K-PT!  -1 K-DASH-I ! K-NEXT-DASH
  0 K-DASHES# @ FOR R@ 1- 4 * K-DASHES + @ ~+ NEXT  K-PHASE @ OVER ~/ DUP ~>N N>~ ~- ~*          \ where in the pattern
  40 FOR DUP K-DASH-REST @ ~< 0= IF K-DASH-REST @ ~- K-NEXT-DASH THEN NEXT  K-DASH-REST @ SWAP ~- 0 ~MAX K-DASH-REST !
  K-DASH? IF K-NIB-AT ELSE 2DROP THEN ;
: K-DASH-TO ( ~x ~y -- )
  2DUP K-WALK K-PT@ K-PT- 2DUP K-STEP K-PT!  2DUP K-SQUARED ~ABS IF 2DUP K-DOT-WAY K-PT! THEN
  2DUP K-INV @ K-INV 8 + @ K-DOT >R K-INV 4 + @ K-INV C + @ K-DOT R> K-SQUARED ~SQRT K-LONG !  0 K-GONE-BY !
  BEGIN K-DASH-REST @ K-LONG @ K-GONE-BY @ ~- ~< K-DASHED @ AND WHILE
    -1 K-DASHED +!  K-DASH-REST @ K-GONE-BY @ ~+ K-GONE-BY !
    K-STEP K-PT@ K-GONE-BY @ K-LONG @ ~/ K-PT* K-WALK K-PT@ K-PT+
    K-DASH? IF K-NIB-TO K-NEXT-DASH K-NIB-END ELSE K-NEXT-DASH K-NIB-AT THEN REPEAT
  K-DASH-REST @ K-LONG @ K-GONE-BY @ ~- ~- K-DASH-REST !
  2DUP K-WALK K-PT!  K-DASH? IF K-NIB-TO ELSE 2DROP THEN ;
: K-DASHES? ( -- f ) \ any, that are longer than nothing?
  0 K-DASHES# @ FOR R@ 1- 4 * K-DASHES + @ OR NEXT 0= 0= ;

VARIABLE K-DASHING   VARIABLE K-COUNT
VARIABLE K-PART-Y                  \ the y where the part began: is it shut?
: K-LINE-END ( dashes? -- )
  K-PART-Y @ 1 AND IF IF K-PART0 K-PT@ K-DASH-TO K-DASH? IF K-NIB-END THEN ELSE K-NIB-SHUT THEN
    ELSE IF K-DASH? 0= IF EXIT THEN THEN K-NIB-END THEN ;
: K-LINES   ( points n dashes? -- ) \ outlines all parts
  K-DASHING !  FOR DUP K-PT@                                                                      ( points x y )
    OVER 1 AND IF  R@ K-COUNT @ = 0= IF K-DASHING @ K-LINE-END THEN
      DUP K-PART-Y ! 2DUP K-PART0 K-PT!  1 0 K-TURNED K-DOT-WAY K-PT!  K-DASHING @ IF K-DASH-AT ELSE K-NIB-AT THEN
    ELSE K-DASHING @ IF K-DASH-TO ELSE K-NIB-TO THEN THEN 8 + NEXT DROP  K-DASHING @ K-LINE-END ;
: K-OUTLINE ( points n -- points' n' ) \ of the line along them
  DUP 0= K-INVERSE 0= OR IF 2DROP K-OUT @ 0 EXIT THEN
  K-LINEAR!  K-WIDTHS @ 3F000000 ~* DUP K-HALF ! K-SIZE-UP
  K-OUT @ K-L> !  K-OUT-END K-R> !  4000 K-DASHED !  DUP K-COUNT !  K-DASHES? K-LINES  K-OUT @ K-L> @ OVER - 3 RSHIFT ;
: K-STROKED ( points n -- ) K-OUTLINE 0 K-SHAPE ;
: K-STROKE  ( -- ) 1 K-PREPARE IF K-PATH K-PATH# @ K-STROKED THEN ;
: K-STROKE-RECT ( ~x ~y ~w ~h -- ) 4 K-ARGS IF 1 K-PREPARE IF K0 K1 K2 K3 K-CORNERS K-STROKED THEN THEN ;

\ --- colors from CSS text: #rgb.., rgb() and hsl() here, as scripts make them for each drawing; names from css.fth ---
VARIABLE K-T   VARIABLE K-T#       \ the text that is left
VARIABLE K-UNIT-IS                 \ the character behind the number, or 0
VARIABLE K-BAD                     \ is something in it no number?
: K-PEEK    ( -- c | 0 ) K-T# @ IF K-T @ C@ ELSE 0 THEN ;
: K-SKIP    ( -- ) K-T# @ IF 1 K-T +! -1 K-T# +! THEN ;
: K-DIGIT?  ( -- d -1 | 0 ) K-PEEK 30 - DUP A U< DUP IF K-SKIP ELSE NIP THEN ;
: K-BETWEEN ( -- ) BEGIN K-PEEK DUP 20 = OVER 2C = OR SWAP 2F = OR WHILE K-SKIP REPEAT ;       \ blank , /
: K-NUMBER  ( -- n ) \ in thousandths
  K-BETWEEN  K-PEEK DUP 2D = SWAP 2B = OVER OR IF K-SKIP THEN                                    ( minus? )
  K-PEEK DUP 30 3A WITHIN SWAP 2E = OR 0= IF 1 K-BAD ! THEN
  0 BEGIN K-DIGIT? WHILE SWAP 30D40 MIN A * + REPEAT 3E8 * 0 MAX
  K-PEEK 2E = IF K-SKIP 64 BEGIN K-DIGIT? WHILE OVER * ROT + SWAP A / REPEAT DROP THEN
  K-PEEK 65 = IF K-SKIP K-PEEK 2D = IF DROP 0 THEN K-SKIP BEGIN K-DIGIT? WHILE DROP REPEAT THEN       \ 1e-7
  K-PEEK K-UNIT-IS !  BEGIN K-PEEK DUP 25 = SWAP 61 7B WITHIN OR WHILE K-SKIP REPEAT  SWAP IF NEGATE THEN ;
: K-OF-FF   ( n all -- byte ) >R 0 MAX R@ MIN FF * R@ 2 / + R> / ;     \ how much of FF
: K-SEEN    ( rgb -- rgba ) \ with the fourth number, if there is one
  K-BETWEEN K-PEEK 29 = K-PEEK 0= OR IF FF ELSE K-NUMBER K-UNIT-IS @ 25 = IF 186A0 ELSE 3E8 THEN K-OF-FF THEN 18 LSHIFT OR ;
: K-RGB     ( -- rgba ) 0 3 FOR K-NUMBER K-UNIT-IS @ 25 = IF 186A0 ELSE 3E418 THEN K-OF-FF 18 LSHIFT SWAP 8 RSHIFT OR NEXT 8 RSHIFT K-SEEN ;
VARIABLE K-HUE   VARIABLE K-LIGHT   VARIABLE K-SPREAD
: K-HUE-OF  ( n -- byte ) \ n 0 red, 8 green, 4 blue
  3E8 * K-HUE @ + 2EE0 MOD  DUP BB8 - 2328 ROT - MIN 3E8 MIN -3E8 MAX  K-SPREAD @ * 3E8 / K-LIGHT @ 3E8 * SWAP - F4240 K-OF-FF ;
: K-HSL     ( -- rgba )
  K-NUMBER 57E40 MOD DUP 0< IF 57E40 + THEN 1E / K-HUE !
  K-NUMBER 0 MAX 186A0 MIN 64 /  K-NUMBER 0 MAX 186A0 MIN 64 / DUP K-LIGHT !  DUP 3E8 SWAP - MIN * K-SPREAD !
  4 K-HUE-OF 8 LSHIFT 8 K-HUE-OF OR 8 LSHIFT 0 K-HUE-OF OR K-SEEN ;
: K-TURNED-ROUND ( n -- n' ) \ its 4 bytes
  0 4 FOR 8 LSHIFT OVER FF AND OR SWAP 8 RSHIFT SWAP NEXT NIP ;
: K-NYB     ( c -- n ) UPC 30 - DUP A U< IF EXIT THEN  7 - DUP A 10 WITHIN 0= IF DROP -1 THEN ;
: K-HEX     ( a u -- rgba -1 | 0 ) \ the digits
  DUP 3 = OVER 4 = OR OVER 6 = OR OVER 8 = OR 0= IF 2DROP 0 EXIT THEN
  DUP 5 < K-N !  DUP 3 = OVER 6 = OR IF FF ELSE 0 THEN K-X !  0 SWAP FOR                               ( a n )
    SWAP COUNT K-NYB DUP 0< IF 2DROP DROP R> DROP 0 EXIT THEN  ROT 4 LSHIFT OVER OR K-N @ IF 4 LSHIFT OR ELSE NIP THEN NEXT NIP
  K-X @ IF 8 LSHIFT FF OR THEN  K-TURNED-ROUND -1 ;
VARIABLE K-VALUE
: K-ONE-VALUE ( -- ) VALUE K-VALUE ! ;
: K-CSS-COLOR ( a u -- rgba -1 | 0 )
  BEGIN DUP IF OVER C@ 21 < ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT
  BEGIN DUP IF 2DUP + 1- C@ 21 < ELSE 0 THEN WHILE 1- REPEAT                                        \ no blanks around it
  DUP 3 < IF 2DROP 0 EXIT THEN  2DUP K-T# ! K-T !  0 K-BAD !
  OVER C@ 23 = IF 1- SWAP 1+ SWAP K-HEX EXIT THEN
  OVER S" rgb" SAME? K-3RD S" hsl" SAME? OVER OR IF >R 2DROP R>                                      ( rgb? )
    BEGIN K-PEEK DUP 28 = 0= AND WHILE K-SKIP REPEAT K-SKIP  IF K-RGB ELSE K-HSL THEN  K-BAD @ IF DROP 0 ELSE -1 THEN EXIT THEN DROP
  0 K-VALUE ! ['] K-ONE-VALUE READING-IT  K-VALUE @ DUP V-UNIT 8 = IF FFFFFF AND 8 LSHIFT FF OR
      K-TURNED-ROUND -1 EXIT THEN
  90000000 = IF 0 -1 ELSE 0 THEN ;

\ --- the properties ---
: K-WIDTH   ( ~ -- ) 1 K-ARGS IF 0 K0 ~< IF K0 K-WIDTHS ! THEN THEN ;
: K-MITER   ( ~ -- ) 1 K-ARGS IF 0 K0 ~< IF K0 K-MITERS ! THEN THEN ;
: K-CAP     ( n -- ) K-ENDS ! ;                                  \ 0 butt, 1 round, 2 square
: K-CORNER-AS ( n -- ) K-JOINS ! ;                               \ 0 miter, 1 round, 2 bevel
: K-DASH    ( a n -- ) \ n floats; an odd number of them twice
  DUP 1C > OVER 1 AND IF OVER E > OR THEN IF 2DROP EXIT THEN
  2DUP FOR DUP R@ 1- 4 * + @ DUP K-FINITE? 0= SWAP ~0< OR IF DROP 2DROP R> DROP EXIT THEN NEXT DROP
  2DUP K-DASHES SWAP K-COPY  DUP 1 AND IF 2DUP DUP 4 * K-DASHES + SWAP K-COPY 2* THEN K-DASHES# ! DROP ;
: K-DASH-FROM ( ~ -- ) 1 K-ARGS IF K0 K-PHASE ! THEN ;
: K-ALPHA   ( ~ -- ) 1 K-ARGS IF K0 ~0< 3F800000 K0 ~< OR 0= IF K0 437F0000 ~* 3F000000 ~+ ~>N K-ALPHAS ! THEN THEN ;
: K-OP-IS   ( n -- ) K-MODE ! ;
: K-COLOR   ( rgba which -- ) 8 * K-STYLES + DUP >R ! R> 4 + DUP @ K-LET-GO 0 SWAP ! ;
: K-STYLE   ( a u which -- ) >R K-CSS-COLOR IF R> K-COLOR ELSE R> DROP THEN ;       \ what is no color changes nothing
: K-SMOOTH  ( f -- ) K-SMOOTHS ! ;
: K-SHADOW  ( rgba ~blur ~x ~y -- ) \ blur as the standard means it
  3 K-ARGS K0 ~0< 0= AND IF K-ARG K-SHADE 4 + 3 K-COPY K-SHADE ! ELSE DROP THEN ;
: K-OP-NAMED ( a u -- ) \ what is no mode changes nothing
  2DUP S" source-over0 source-in1 source-out2 source-atop3 destination-over4 destination-in5 destination-out6 destination-atop7 lighter8 copy9 xorA" MAPPED
  IF NIP NIP ELSE
    S" multiply0 screen1 overlay2 darken3 lighten4 color-dodge5 color-burn6 hard-light7 soft-light8 difference9 exclusionA" MAPPED 0= IF EXIT THEN B + THEN
  K-OP-IS ;

\ --- pictures ---
: K7        ( -- ~ ) K-ARG 1C + @ ;
: K-N!      ( ~ i -- ) 4 * K-ARG + ! ;
: K-N@      ( i -- ~ ) 4 * K-ARG + @ ;
: K-FORWARD ( i -- ) \ from i on goes a length, i + 2: not below 0
  DUP 2 + K-N@ ~0< IF DUP K-N@ OVER 2 + K-N@ ~+ OVER K-N!  2 + DUP K-N@ ~NEG SWAP K-N! ELSE DROP THEN ;
VARIABLE K-AXIS
: K-THERE   ( size i -- some? ) \ of the axis i only what the picture has
  K-AXIS !  K-AXIS @ K-FORWARD  K-AXIS @ 4 + K-FORWARD
  N>~ K-AXIS @ K-N@ K-AXIS @ 2 + K-N@ ~+  2DUP ~< IF DROP ELSE NIP THEN                           ( ~end )
  K-AXIS @ K-N@ 0 ~MAX TUCK ~-                                                                  ( ~start ~size )
  0 OVER ~< 0= IF 2DROP 0 EXIT THEN
  K-AXIS @ 6 + K-N@ K-AXIS @ 2 + K-N@ ~/                                                         ( ~start ~size ~factor )
  K-3RD K-AXIS @ K-N@ ~- OVER ~* K-AXIS @ 4 + K-N@ ~+ K-AXIS @ 4 + K-N!
  OVER ~* K-AXIS @ 6 + K-N!  K-AXIS @ 2 + K-N!  K-AXIS @ K-N!  0 K-AXIS @ 6 + K-N@ ~< ;
: K-REUSE-SAMPLES ( -- )
  K-SOURCE @ ['] K-PICK-ROW = K-SMOOTHS @ 0= AND K-MASK @ 0= AND K-SHARE @ FF = AND
  K-OP @ 0= AND K-SHADOW? 0= AND K-WAY 4 + @ K-WAY 8 + @ OR ~ABS 0= AND
  K-WAY C + @ ~ABS 3F800000 U< AND IF
    -1 K-SAMPLE-N ! ['] K-REPEAT-ROW K-SOURCE !
  THEN ;
: K-UP-TO   ( ~start ~size limit -- last ) >R ~+ ~NEG ~>N NEGATE R> MIN 1- ;
: K-DRAW    ( a w h ~sx ~sy ~sw ~sh ~dx ~dy ~dw ~dh -- ) \ this part of these pixels (colors times A, as ours) to there
  K-SRC-OPAQUE @ 0 K-SRC-OPAQUE ! >R
  8 K-ARGS >R  K-P-H ! K-P-W ! K-P-A !  R> K-P-W @ 0 > AND K-P-H @ 0 > AND 0= IF R> DROP EXIT THEN
  K-P-W @ 0 K-THERE K-P-H @ 1 K-THERE AND K-INVERSE AND 0= IF R> DROP EXIT THEN
  K-MODE @ K-OP!  K-ALPHAS @ K-SHARE !  0 K-SOLID !  FF000000 K-INK-NOW !  K-SHARE @ K-WIDE-OP? OR 0= IF R> DROP EXIT THEN
  K-INV K-WAY 6 K-COPY  K2 K6 ~/ K3 K7 ~/  K0 K2 K6 ~/ K4 ~* ~- K1 K3 K7 ~/ K5 ~* ~- K-MOVES! K-THEN
  0 K-HELP !  K-P-A @ K-RAW-BITS = IF
    K1 ~>N DUP >R K1 K3 K-P-H @ K-UP-TO OVER - 1+ K-P-W @ * SWAP K-P-W @ * 4 * K-P-A @ + SWAP     ( from n )
    DUP 4 * K-GRAB DUP K-HELP ! 0= IF 2DROP R> DROP R> DROP EXIT THEN
    K-HELP @ SWAP K-COPY  K-HELP @ R> K-P-W @ * 4 * - K-P-A ! THEN
  K-P-A @ K-P-W @ K0 ~>N K1 ~>N K0 K2 K-P-W @ K-UP-TO K1 K3 K-P-H @ K-UP-TO 0 K-PICTURE K-REUSE-SAMPLES
  R> K-DRAW-OPAQUE !
  K4 K5 K6 K7 K-ANY-RECT  0 K-DRAW-OPAQUE !  K-HELP @ K-FREE ;

\ --- pixels in and out: R G B A, the colors not times A, as ImageData has them ---
CREATE K-G4 10 ALLOT               \ x y w h of it, on the canvas
CREATE K-G5 10 ALLOT               \ left top right bottom of what is on both
: K-TAME    ( n -- n' ) -1000000 MAX 1000000 MIN ;
: K-BOTH    ( x y w h -- f )
  K-TAME K-G4 C + ! K-TAME K-G4 8 + ! K-TAME K-G4 4 + ! K-TAME K-G4 !
  K-G4 @ 0 MAX K-G5 !  K-G4 4 + @ 0 MAX K-G5 4 + !
  K-G4 @ K-G4 8 + @ + K-W MIN K-G5 8 + !  K-G4 4 + @ K-G4 C + @ + K-H MIN K-G5 C + !
  K-G5 8 + @ K-G5 @ > K-G5 C + @ K-G5 4 + @ > AND ;
VARIABLE K-THEIRS   VARIABLE K-THEIR-W
: K-THEIR   ( y -- a ) \ row y of the canvas in the ImageData, whose first pixel is at x y of K-G4
  K-G4 4 + @ - K-THEIR-W @ * K-G5 @ + K-G4 @ - 4 * K-THEIRS @ + ;
: K-ITS-ROWS ( -- first n ) K-G5 4 + @ K-G5 C + @ OVER - ;
: K-ITS-W   ( -- n ) K-G5 8 + @ K-G5 @ - ;
: K-THEIRS! ( from f -- f ) SWAP K-THEIRS ! K-G4 8 + @ K-THEIR-W ! ;
: K-GET     ( to x y w h -- ) \ w * h * 4 bytes; what is beside the canvas is 0
  K-BOTH K-THEIRS!  K-THEIR-W @ 0 MAX K-G4 C + @ 0 MAX * 4 * K-THEIRS @ SWAP K-CLEAN
  IF K-ITS-ROWS FOR DUP R@ + 1- DUP K-G5 @ SWAP K-PIXEL SWAP K-THEIR K-ITS-W K-UNPRE NEXT DROP THEN ;
CREATE K-G6 10 ALLOT               \ of it, only this part: x y w h
: K-ONLY    ( i -- ) \ of axis i, 0 or 4
  K-G6 + DUP 8 + @ 0< IF DUP 8 + @ OVER +! DUP 8 + DUP @ NEGATE SWAP ! THEN                       ( a )
  DUP @ OVER K-G6 - K-G4 + @ + SWAP DUP 8 + @ SWAP K-G6 - K-G5 +                                 ( start n a )
  >R OVER + R@ 8 + K-MIN! R> K-MAX! ;
: K-PUT     ( from w h x y dx dy dw dh -- )
  4 FOR K-TAME R@ 1- 4 * K-G6 + ! NEXT  2SWAP K-BOTH K-THEIRS! 0= IF EXIT THEN  0 K-ONLY 4 K-ONLY
  K-ITS-W 1 < K-ITS-ROWS NIP 1 < OR IF EXIT THEN
  K-ITS-W K-W = K-THEIR-W @ K-W = AND IF
    K-ITS-ROWS >R DUP K-THEIR SWAP 0 SWAP K-PIXEL R> K-W * K-PRE
  ELSE
    K-ITS-ROWS FOR DUP R@ + 1- DUP K-THEIR K-G5 @ ROT K-PIXEL K-ITS-W K-PRE NEXT DROP
  THEN
  K-G5 @ K-G5 4 + @ OR 0= K-ITS-W K-W = AND K-ITS-ROWS NIP K-H = AND IF
    K-RAW-BITS K-W K-H * K-OPAQUE-ROW? IF K-NOW @ K-MARK-OPAQUE ELSE K-NOW @ K-UNOPAQUE THEN
  ELSE K-NOW @ K-UNOPAQUE THEN
  K-G5 K-PT@ K-TOP ! K-LEFT ! K-ITS-W K-WIDE ! K-ITS-ROWS K-ROWS ! DROP K-TOUCHED ;

\ --- is a point in it? ---
VARIABLE K-PX   VARIABLE K-PY
: K-CROSSED ( edge -- n ) \ does it pass to the right of the point? 1 downwards, -1 upwards
  >R R@ 4 + @ K-PY @ > R@ C + @ K-PY @ > = IF R> DROP 0 EXIT THEN
  R@ 8 + @ R@ @ - N>~ K-PY @ R@ 4 + @ - N>~ ~*  K-PX @ R@ @ - N>~ R@ C + @ R@ 4 + @ - N>~ ~*        ( ~a ~b )
  R@ 4 + @ R> C + @ < IF SWAP ~< 1 AND ELSE ~< THEN ;
: K-AROUND? ( edges odd? ~x ~y -- f )
  2 K-ARGS 0= IF 2DROP 0 EXIT THEN  K0 K-CELL K-PX ! K1 K-CELL K-PY !
  >R 0 K-EDGES @ ROT FOR DUP K-CROSSED ROT + SWAP 10 + NEXT DROP  R> IF 1 AND THEN 0= 0= ;
: K-IN-PATH? ( ~x ~y odd? -- f ) >R >R >R K-PATH K-PATH# @ K-EDGED R> R> R> ( edges x y odd ) ROT ROT K-AROUND? ;
: K-IN-STROKE? ( ~x ~y -- f ) >R >R K-PATH K-PATH# @ K-OUTLINE K-EDGED 0 R> R> K-AROUND? ;

\ --- text: with letters.fth. Letters that are only moved come as its pictures, all others as paths ---
: K-FONT-OF ( -- ) \ reads: italic bold 12px/1.5 serif
  0 K-VALUE !  0 K-HOW !  BEGIN VALUE DUP WHILE
    DUP BOLD IF 1 AND K-HOW @ OR K-HOW ! DROP ELSE  DUP S" italic2 oblique2" IN-LIST IF DROP K-HOW @ 2 OR K-HOW ! DROP ELSE
      A-SIZE IF DUP V-NUM SWAP V-UNIT DUP 2 = OVER 4 = OR IF DROP 10 * ELSE 3 = IF 10 * 64 / THEN THEN K-VALUE !
        READ-MORE P@ 2F = IF P+ VALUE DROP THEN
        VALUE V-UNIT A = IF S" mono" FAMILY? S" courier" FAMILY? OR S" consol" FAMILY? OR S" menlo" FAMILY? OR IF K-HOW @ 4 OR K-HOW ! THEN THEN EXIT
      THEN THEN THEN REPEAT DROP ;
: K-FONT    ( a u -- ) \ of CSS; what is none changes nothing
  ['] K-FONT-OF READING-IT  K-VALUE @ DUP 0 > SWAP 3D0900 < AND IF K-VALUE @ N>~ 3A83126F ~* K-EM ! K-HOW @ K-FACE ! THEN ;
: K-ALIGN   ( n -- ) K-ALIGNS ! ;                                \ 0 start or left, 1 center, 2 end or right
: K-BASE-LINE ( n -- ) K-BASE ! ;                                \ 0 alphabetic, 1 top, 2 hanging, 3 middle, 4 ideographic, 5 bottom
: K-LETTER  ( a -- unicode ) W@ DUP 21 < IF DROP 20 THEN ;       \ tabs and ends of lines are blanks
: K-PAIR?   ( unicode -- f ) DC00 E000 WITHIN ;                  \ the second half of one
: K-FACE!   ( size -- bold? ) 20 K-FACE @ ROT KEY-OF DROP SMEARED? ;           \ to TT, FACE, EM
: K-WIDE-OF ( unicode -- ~w ) \ of 1 em; K-FACE! came before
  DUP K-PAIR? IF DROP 0 EXIT THEN  F-MAP @ IF DUP GLYPH# ELSE 0 THEN
  ?DUP IF NIP F-WIDE @ 1- MIN 4 * F-HMTX @ + BE16 N>~ F-EM @ N>~ ~/ ELSE K-FACE @ 100 ADVANCE N>~ 3B800000 ~* 100 K-FACE! DROP THEN ;
: K-MEASURE ( a n -- ~w )
  100 K-FACE! DROP  0 ROT ROT FOR DUP K-LETTER K-WIDE-OF ROT ~+ SWAP 2 + NEXT DROP K-EM @ ~* ;
: K-UP-DOWN ( -- ~up ~down ) \ of the font, in pixels of the text
  100 K-FACE! DROP  F-MAP @ IF F-UP @ N>~ F-EM @ N>~ ~/ F-DOWN @ N>~ F-EM @ N>~ ~/ ELSE 3F5B6DB7 3E924925 THEN
  K-EM @ ~* SWAP K-EM @ ~* SWAP ;
: K-TABLE   ( tag u -- a | 0 ) \ as TABLE of letters.fth, whose name layout.fth takes
  DROP FILE @ 4 + BE16 FOR FILE @ C + R@ 1- 10 * +  2DUP 4 SAME? IF NIP 8 + BE32 FILE @ + R> DROP EXIT THEN DROP NEXT DROP 0 ;
: K-EM-UP   ( -- ~up ) \ the part of the em over the base line, as Chrome cuts it: by the ascent and descent for typography
  100 K-FACE! DROP  F-MAP @ IF S" glyf" K-TABLE F-GLYF @ = IF S" OS/2" K-TABLE ELSE 0 THEN ELSE 0 THEN
  ?DUP IF DUP 44 + BES N>~ SWAP 46 + BES N>~ ~NEG ELSE K-UP-DOWN THEN  OVER ~+ ~/ DUP K-FINITE? 0= IF DROP 3F4CCCCD THEN K-EM @ ~* ;
: K-LOWER   ( -- ~ ) \ how far the base line is below y
  K-BASE @  DUP 0= IF EXIT THEN  DUP 2 = IF DROP K-UP-DOWN DROP 3F4CCCCD ~* EXIT THEN  DUP 4 = IF DROP K-UP-DOWN NIP ~NEG EXIT THEN
  K-EM-UP SWAP  DUP 1 = IF DROP EXIT THEN  3 = IF K-EM @ 3F000000 ~* ELSE K-EM @ THEN ~- ;

\ letters as paths. The matrix leads from halves of a font unit to the canvas
VARIABLE K-VIA-X   VARIABLE K-VIA-Y   VARIABLE K-BENT?   CREATE K-T0 8 ALLOT
VARIABLE K-GX   VARIABLE K-GY      \ moved by, in font units
: K-TWICE   ( i -- x y ) POINT@ K-GY @ + 2* SWAP K-GX @ + 2* SWAP ;
: K-MID     ( x y x y -- x y ) ROT + 2 / >R + 2 / R> ;
: K-VIA     ( x y -- ) >R >R K-VIA-X @ N>~ K-VIA-Y @ N>~ R> N>~ R> N>~ K-QUAD ;
: K-ON-IT   ( x y -- ) K-BENT? @ IF 0 K-BENT? ! K-VIA ELSE N>~ SWAP N>~ SWAP K-LINE THEN ;
: K-OFF-IT  ( x y -- ) K-BENT? @ IF 2DUP K-VIA-X @ K-VIA-Y @ K-MID K-VIA THEN K-VIA-Y ! K-VIA-X !  1 K-BENT? ! ;
: K-CONTOUR ( first last -- )
  2DUP < 0= IF 2DROP EXIT THEN  0 K-BENT? !
  OVER ON? IF OVER K-TWICE ELSE DUP ON? IF DUP K-TWICE ELSE 2DUP K-TWICE ROT K-TWICE K-MID THEN THEN
  2DUP K-T0 K-PT!  N>~ SWAP N>~ SWAP K-MOVE                                                       ( first last )
  1+ SWAP BEGIN 2DUP > WHILE DUP K-TWICE K-3RD ON? IF K-ON-IT ELSE K-OFF-IT THEN 1+ REPEAT 2DROP
  K-BENT? @ IF K-T0 K-PT@ K-ON-IT THEN K-SHUT ;
: K-SIMPLE  ( contours ends -- ) \ as SIMPLE of letters.fth
  DUP >R OVER 2* + DUP 2 - BE16 1+ SWAP  DUP BE16 + 2 + IN>O !
  DUP POINTS# > IF 2DROP R> DROP EXIT THEN
  DUP FLAGS!  DUP 2 10 POINTS STEPS!  4 20 POINTS 4 + STEPS!
  0 SWAP R> SWAP FOR DUP BE16 >R SWAP R@ K-CONTOUR  2 + R> 1+ SWAP NEXT 2DROP ;
VARIABLE 'K-GLYPH   VARIABLE K-NESTED
: K-ONE-PART ( a -- a' more? ) \ as ONE-PART
  DUP BE16 >R  DUP 2 + BE16 SWAP 4 +
  R@ 1 AND IF DUP BES OVER 2 + BES ROT 4 + ELSE
    DUP 1+ C@ OVER C@ 2 FOR DUP 7F > IF 100 - THEN SWAP NEXT SWAP ROT 2 + THEN                    ( glyph# x y a )
  R@ 8 AND IF 2 + THEN  R@ 40 AND IF 4 + THEN  R@ 80 AND IF 8 + THEN
  K-GX @ >R K-GY @ >R  >R K-GY +! K-GX +!  R> SWAP 'K-GLYPH @ EXECUTE  R> K-GY ! R> K-GX !  R> 20 AND ;
: K-GLYPH   ( glyph# -- )
  OUTLINE-AT DUP 0= K-NESTED @ 4 > OR IF DROP EXIT THEN
  DUP A + SWAP BES DUP 0< IF DROP 1 K-NESTED +! BEGIN K-ONE-PART 0= UNTIL DROP -1 K-NESTED +!
    ELSE ?DUP IF SWAP K-SIMPLE ELSE DROP THEN THEN ;
' K-GLYPH 'K-GLYPH !
: K-PC-BLOCK ( x y -- ) \ one dot of the 8 x 16 letters
  N>~ SWAP N>~ SWAP K-ARG K-PT!  3F800000 DUP K-ARG 8 + K-PT! K-4GO ;
: K-PC-GLYPH ( unicode -- )
  DUP TO-PC DUP 0= SWAP 3F = K-3RD 3F = 0= AND OR IF DROP EXIT THEN  TO-PC DUP PC-WIDTH DROP 10 * FONT +          \ none, or nobody's
  10 FOR COUNT LEFTMOST @ LSHIFT  COLS @ FOR DUP 80 AND IF COLS @ R@ - K-3RD FONT - F AND DUP 0= IF 10 + THEN C SWAP - K-PC-BLOCK THEN 2* NEXT
    DROP NEXT DROP ;
CREATE K-TEXT-M 18 ALLOT   CREATE K-OLD-M 18 ALLOT              \ the matrix for letters, and that of the canvas
: K-LETTER-PATH ( unicode ~pen bold? -- )
  >R K-NEW-M 10 + ! 0 K-NEW-M 14 + !  K-TEXT-M K-MATRIX 6 K-COPY                                  ( unicode )
  F-MAP @ IF DUP GLYPH# ELSE 0 THEN  DUP IF K-EM @ F-EM @ 2* N>~ ~/ DUP ELSE K-EM @ 41200000 ~/ K-EM @ 41600000 ~/ THEN
  ~NEG K-NEW-M C + !  DUP K-NEW-M ! 0 K-NEW-M 4 + !  K-FACE @ 2 AND IF 3E4C0000 ~* ELSE DROP 0 THEN K-NEW-M 8 + !  K-BY
  ?DUP IF NIP 0 K-GX ! 0 K-GY ! 0 K-NESTED !  DUP K-GLYPH  R@ IF F-EM @ 18 / K-GX ! DUP K-GLYPH THEN DROP ELSE K-PC-GLYPH THEN R> DROP ;
VARIABLE K-T-A   VARIABLE K-T-N   VARIABLE K-T-LINE   VARIABLE K-PEN   VARIABLE K-T-SIZE     \ letters, how many; stroked?; where; how large
: K-T-PATH  ( -- )
  0 K-PEN !
  K-T-N @ FOR  K-T-A @ K-T-N @ R@ - 2* + K-LETTER  100 K-FACE! OVER K-PEN @ ROT K-LETTER-PATH      ( .. unicode )
    100 K-FACE! DROP K-WIDE-OF K-EM @ ~* K-PEN @ ~+ K-PEN ! NEXT ;
: K-BLIT    ( g x y -- ) \ a picture of letters.fth, its left top there
  2DUP K-CLIPS 4 + @ MAX K-TOP !  K-CLIPS @ MAX K-LEFT !
  K-3RD G-H @ OVER + K-CLIPS C + @ MIN K-TOP @ - K-ROWS !  K-3RD G-W @ K-3RD + K-CLIPS 8 + @ MIN K-LEFT @ - K-WIDE !
  K-WIDE @ 1 < K-ROWS @ 1 < OR IF 2DROP DROP EXIT THEN
  K-TOP @ SWAP - K-3RD G-W @ * SWAP K-LEFT @ SWAP - + OVER G-INK +  SWAP G-W @                     ( ink line )
  0 K-SPAN-AT !  0 K-SOLID !
  K-MASK @ 0= IF K-COV-LINE ! K-COV ! K-PAINT-BAND EXIT THEN                                    \ else the mask would eat it
  K-INKS @ K-COV !  K-ROWS @ 1 K-ROWS !  FOR OVER K-INKS @ K-WIDE @ K-BYTES K-PAINT-BAND  SWAP OVER + SWAP  1 K-TOP +! NEXT 2DROP ;
: K-SIMPLE? ( -- f ) \ can the letters be pictures?
  K-T-LINE @ K-WIDE-OP? OR K-SHADOW? OR IF 0 EXIT THEN
  K-TEXT-M @ DUP K-TEXT-M C + @ = K-TEXT-M 4 + @ K-TEXT-M 8 + @ OR ~ABS 0= AND 0= IF DROP 0 EXIT THEN
  K-EM @ ~* 43800000 OVER ~< OVER 3F800000 ~< OR IF DROP 0 EXIT THEN
  DUP 3F000000 ~+ ~>N DUP K-T-SIZE ! N>~ ~- ~ABS 3D800000 ~< ;
: K-T-PICTURES ( -- )
  K-FACE @ K-T-SIZE @ RISE NEGATE K-TEXT-M 14 + @ 3F000000 ~+ ~>N +  0 K-PEN !                     ( top )
  K-T-N @ FOR  K-T-A @ K-T-N @ R@ - 2* + K-LETTER
    DUP K-PAIR? 0= IF DUP K-FACE @ K-T-SIZE @ GLYPH-OF                                            ( top unicode g )
      DUP G-LEFT @ K-PEN @ K-TEXT-M @ ~* K-TEXT-M 10 + @ ~+ 3F000000 ~+ ~>N +  ( .. g x ) K-4TH K-3RD G-TOP @ + K-BLIT THEN
    100 K-FACE! DROP K-WIDE-OF K-EM @ ~* K-PEN @ ~+ K-PEN ! NEXT DROP ;
: K-TEXT-IN ( a n ~x ~y ~max stroke? -- )
  K-T-LINE !  DUP 7F800000 = IF DROP 7E967699 THEN  3 K-ARGS 0 K2 ~< AND 0= IF 2DROP EXIT THEN
  FFFF MIN K-T-N ! K-T-A !  K-T-LINE @ 1 AND K-PREPARE 0= IF EXIT THEN
  K-MATRIX K-OLD-M 6 K-COPY  K0 K1 K-MAPPED K-MATRIX 10 + K-PT!
  K2  K-T-A @ K-T-N @ K-MEASURE  2DUP ~< IF ~/ ELSE 2DROP 3F800000 THEN                            ( factor )
  K-T-A @ K-T-N @ K-MEASURE OVER ~* K-ALIGNS @ DUP 1 = IF DROP 3F000000 ELSE IF 3F800000 ELSE 0 THEN THEN ~* ~NEG   ( factor ~left )
  K-LOWER K-MAPPED K-MATRIX 10 + K-PT!  K-MATRIX K-PT@ K-3RD K-PT* K-MATRIX K-PT! DROP
  K-MATRIX K-TEXT-M 6 K-COPY
  K-SIMPLE? IF K-OLD-M K-MATRIX 6 K-COPY K-T-PICTURES EXIT THEN
  K-ASIDE K-T-PATH  K-OLD-M K-MATRIX 6 K-COPY  K-PATH K-PATH# @ K-T-LINE @ IF K-STROKED ELSE 0 K-SHAPE THEN K-BACK ;
: K-TEXT    ( a n ~x ~y ~max -- ) 0 K-TEXT-IN ;                  \ n letters of 16 bits at a; max: how wide it may be, or infinity
: K-STROKE-TEXT ( a n ~x ~y ~max -- ) 1 K-TEXT-IN ;
NATIVE-OFF
