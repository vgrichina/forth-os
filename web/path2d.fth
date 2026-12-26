\ path2d.fth: what canvas2d.fth stands on: floats, memory, canvases and their states, the matrix, paths. Load it before.
HEX  NATIVE-ON
\ --- floats, and points in memory ---
CREATE K-ARG 40 ALLOT              \ numbers from outside
: K0 K-ARG @ ;  : K1 K-ARG 4 + @ ;  : K2 K-ARG 8 + @ ;  : K3 K-ARG C + @ ;  : K4 K-ARG 10 + @ ;  : K5 K-ARG 14 + @ ;
: K6 K-ARG 18 + @ ;
: ~NEG      ( ~a -- ~b ) 80000000 XOR ;
: ~ABS      ( ~a -- ~b ) 7FFFFFFF AND ;
: ~MAX      ( ~a ~b -- ~c ) 2DUP ~< IF SWAP THEN DROP ;
: ~0<       ( ~a -- f ) 0 ~< ;
: ~2*       ( ~a -- ~b ) DUP ~+ ;
: K-FINITE? ( ~a -- f ) ~ABS 7F800000 < ;
: K-ARGS    ( ~1 .. ~n n -- ok? ) \ to K0 K1 ..; are all of them numbers, and finite?
  1 SWAP FOR SWAP DUP K-FINITE? ROT AND SWAP  R@ 1- 4 * K-ARG + ! NEXT ;
: K-HOLD    ( ~a -- ~b ) DUP ~ABS 4E6E6B28 > IF DUP ~ABS 7F800000 > 0= AND 80000000 AND 4E6E6B28 OR THEN ;      \ at most 10^9, also what is no number
: K-PT@     ( a -- ~x ~y ) DUP @ SWAP 4 + @ ;
: K-PT!     ( ~x ~y a -- ) SWAP OVER 4 + ! ! ;
: K-PT+     ( ~a ~b ~c ~d -- ~a+c ~b+d ) ROT ~+ >R ~+ R> ;
: K-PT-     ( ~a ~b ~c ~d -- ~a-c ~b-d ) ROT SWAP ~- >R ~- R> ;
: K-PT*     ( ~x ~y ~n -- ~xn ~yn ) DUP >R ~* SWAP R> ~* SWAP ;
: K-SQUARED ( ~x ~y -- ~ ) DUP ~* SWAP DUP ~* ~+ ;
\ sine and cosine: the quarter it is in, and a polynomial for the rest
: K-TRIG    ( ~a -- ~cos ~sin )
  DUP ~ABS 4B000000 > IF DROP 0 THEN
  DUP 3F22F983 ~* 3F000000 ~+ ~>N DUP >R N>~ DUP 3FC90000 ~* ROT SWAP ~- SWAP 39FDAA22 ~* ~-      ( rest )
  DUP DUP ~*                                                                                    ( x xx )
  DUP 37CCF5CE ~* BAB60B61 ~+ OVER ~* 3D2AAAA5 ~+ OVER ~* BF000000 ~+ OVER ~* 3F800000 ~+ >R
  DUP B94CA1F9 ~* 3C08839E ~+ OVER ~* BE2AAAA3 ~+ ~* OVER ~* ~+  R> SWAP                        ( cos sin )
  R@ 1 AND IF ~NEG SWAP THEN  R> 2 AND IF ~NEG SWAP ~NEG SWAP THEN ;

\ --- memory: blocks one behind the other in the room we were given; two cells in front of each: its size with them, used? ---
CREATE K-ROW-BOX 14 ALLOT
: K-FLOOD   ( cell to n -- ) \ n times
  ?DUP IF K-ROW-BOX 8 + ! K-ROW-BOX ! K-ROW-BOX 10 + ! 0 K-ROW-BOX 4 + ! 1 K-ROW-BOX C + ! K-ROW-BOX K-FILLED ELSE 2DROP THEN ;
: K-CLEAN   ( a n -- ) 0 ROT ROT 3 + 2 RSHIFT K-FLOOD ;
VARIABLE K-LOW   VARIABLE K-END   VARIABLE K-ROVER
: K-JOINED  ( block -- block ) \ with the free ones behind it
  BEGIN DUP DUP @ + DUP K-END @ < IF DUP 4 + @ 0= ELSE 0 THEN WHILE @ OVER +! REPEAT DROP ;
: K-SEEK    ( n from -- block | 0 )
  BEGIN DUP K-END @ < WHILE
    DUP 4 + @ 0= IF K-JOINED DUP K-ROVER ! 2DUP @ > 0= IF NIP EXIT THEN THEN  DUP @ + REPEAT 2DROP 0 ;
: K-GRAB-ONCE ( n -- a | 0 )
  DUP 20000000 U< 0= IF DROP 0 EXIT THEN  1F + -10 AND
  DUP K-ROVER @ K-SEEK ?DUP 0= IF DUP K-LOW @ K-SEEK ?DUP 0= IF DROP K-LOW @ K-ROVER ! 0 EXIT THEN THEN     ( n block )
  2DUP @ SWAP - DUP 20 < IF DROP NIP ELSE  >R 2DUP ! 2DUP + R> OVER ! 0 SWAP 4 + ! NIP THEN
  1 OVER 4 + !  10 + ;
: K-FREE    ( a | 0 -- ) ?DUP IF 10 - 0 OVER 4 + ! K-ROVER ! THEN ;
\ A single optional snapshot for repeated scaled canvas presentations.
VARIABLE K-SCALE-CANVAS VARIABLE K-SCALE-PIXELS VARIABLE K-SCALE-CAP
: K-DROP-SCALE ( -- )
  K-SCALE-PIXELS @ K-FREE 0 K-SCALE-PIXELS ! 0 K-SCALE-CAP ! 0 K-SCALE-CANVAS ! ;
: K-FORGET-SCALE ( k -- ) K-SCALE-CANVAS @ = IF 0 K-SCALE-CANVAS ! THEN ;
: K-KEEP-ROOM ( -- f ) 0 ;
VARIABLE 'K-GIVE-ROOM   ' K-KEEP-ROOM 'K-GIVE-ROOM !
: K-GRAB ( n -- a | 0 )
  DUP K-GRAB-ONCE ?DUP IF NIP EXIT THEN
  K-SCALE-PIXELS @ IF K-DROP-SCALE DUP K-GRAB-ONCE ?DUP IF NIP EXIT THEN THEN
  'K-GIVE-ROOM @ EXECUTE IF K-GRAB-ONCE ELSE DROP 0 THEN ;

\ Things that are held from more than one side have a count in their first cell
: K-HELD    ( a | 0 -- ) ?DUP IF 1 SWAP +! THEN ;
: K-LET     ( a | 0 -- last? ) DUP IF -1 OVER +! @ 0= THEN ;

\ --- buffers, all of them in the room ---
8000 CONSTANT K-MOST-POINTS   10000 CONSTANT K-MOST-OUT   18010 CONSTANT K-MOST-EDGES
10000 CONSTANT K-SHEET#            \ cells of the sheet; there is a byte for each in K-INKS, too
1F00 CONSTANT K-MOST               \ the longest side of a canvas
VARIABLE K-EDGES   VARIABLE K-SHEET   VARIABLE K-INKS   VARIABLE K-SPANS   VARIABLE K-OUT
VARIABLE K-P-ROW   VARIABLE K-T-ROW   VARIABLE K-C-ROW   VARIABLE K-M-ROW   \ a row of pixels, one more, of coverage, one more

\ --- a canvas, and its state ---
VARIABLE K-NOW                     \ the canvas we draw on. Cells: pixels, w, h, state, SAVEs without memory; the path: points,
: K-C       ( n -- a ) K-NOW @ + ; \ how many fit, how many, where the last part starts, is it shut?; changed: left top right bottom
\ Canvas header 38/3C: a uniform fill waiting to be written, as premultiplied RGBA.
: K-RAW-BITS 0 K-C @ ;
: K-MATERIALIZE ( k -- )
  DUP 3C + @ IF DUP K-FORGET-SCALE 0 OVER 3C + ! DUP 38 + @ OVER @ K-3RD 4 + @ K-4TH 8 + @ * K-FLOOD THEN DROP ;
: K-BITS K-NOW @ K-MATERIALIZE K-RAW-BITS ;  : K-W 4 K-C @ ;  : K-H 8 K-C @ ;  : K-LOST 10 K-C ;
: K-PATH 14 K-C @ ;  : K-PATH-ROOM 18 K-C ;  : K-PATH# 1C K-C ;  : K-PART# 20 K-C ;  : K-IS-SHUT 24 K-C ;  : K-NEWS 28 K-C ;
VARIABLE K-STATE                   \ its state, 100 bytes: the one before; matrix a b c d e f; clip left top right bottom, mask;
: K-S       ( n -- a ) K-STATE @ + ;     \ fill color and style, stroke color and style, shadow color blur x y; alpha, spare, mode;
: K-MATRIX 4 K-S ;  : K-CLIPS 1C K-S ;  : K-MASK 2C K-S ;  : K-STYLES 30 K-S ;  : K-SHADE 40 K-S ;
: K-ALPHAS 50 K-S ;  : K-MODE 58 K-S ;   \ width, ends, joins, miter, how many dashes, where they start; face, size, align, base
: K-WIDTHS 5C K-S ;  : K-ENDS 60 K-S ;  : K-JOINS 64 K-S ;  : K-MITERS 68 K-S ;  : K-DASHES# 6C K-S ;  : K-PHASE 70 K-S ;
: K-FACE 74 K-S ;  : K-EM 78 K-S ;  : K-ALIGNS 7C K-S ;  : K-BASE 80 K-S ;  : K-SMOOTHS 84 K-S ;  : K-DASHES 90 K-S ;    \ line, smooth; dashes
NATIVE-OFF
: K-ROOM    ( a n -- ) \ all that canvases need comes from here: 4 MB and the pixels
  DUP 480000 < IF S" no room for a canvas" ERROR THEN
  K-FAST  SWAP F + -10 AND SWAP 20 - -10 AND  OVER K-LOW ! OVER K-ROVER !  2DUP + K-END !  OVER ! 0 SWAP 4 + !
  0 K-SCALE-PIXELS ! 0 K-SCALE-CAP ! 0 K-SCALE-CANVAS !
  K-MOST-EDGES 10 * 40 + K-GRAB K-EDGES !  K-SHEET# 4 * 40 + K-GRAB DUP K-SHEET ! K-SHEET# 4 * 40 + K-CLEAN
  K-SHEET# 40 + K-GRAB K-INKS !  K-SHEET# 4 / 40 + K-GRAB K-SPANS !  K-MOST-OUT 8 * 40 + K-GRAB K-OUT !
  K-MOST 40 + 4 * K-GRAB K-P-ROW !  K-MOST 40 + 4 * K-GRAB K-T-ROW !  K-MOST 40 + K-GRAB K-C-ROW !  K-MOST 40 + K-GRAB K-M-ROW !
  0 K-NOW ! 0 K-STATE ! ;
: K-ON      ( k -- ) DUP K-NOW ! C + @ K-STATE ! ;
: K-NO-MASK ( mask | 0 -- ) DUP K-LET IF K-FREE ELSE DROP THEN ;
: K-LET-GO  ( style | 0 -- ) \ a gradient or a pattern: one side less that holds it
  DUP K-LET IF DUP DUP 4 + @ 3 = IF 8 ELSE 24 THEN + @ K-FREE K-FREE ELSE DROP THEN ;
: K-DROP-STATE ( -- ) K-MASK @ K-NO-MASK  K-STYLES 4 + @ K-LET-GO  K-STYLES C + @ K-LET-GO ;
: K-FIRST-STATE ( -- ) \ what a new canvas has
  K-STATE @ 100 K-CLEAN  3F800000 K-MATRIX !  3F800000 K-MATRIX C + !  K-W K-CLIPS 8 + !  K-H K-CLIPS C + !
  FF000000 K-STYLES !  FF000000 K-STYLES 8 + !  FF K-ALPHAS !  3F800000 K-WIDTHS !  41200000 K-MITERS !  41200000 K-EM !  1 K-SMOOTHS ! ;
: K-NO-NEWS ( -- ) 7FFFFFFF K-NEWS ! 7FFFFFFF K-NEWS 4 + ! 0 K-NEWS 8 + ! 0 K-NEWS C + ! ;
: K-RESTORE ( -- )
  K-LOST @ IF -1 K-LOST +! EXIT THEN
  0 K-S @ ?DUP IF K-DROP-STATE K-STATE @ K-FREE DUP K-STATE ! C K-C ! THEN ;
: K-SAVE    ( -- )
  K-LOST @ 0= IF 100 K-GRAB ?DUP IF
    K-STATE @ OVER 40 K-COPY  K-STATE @ OVER ! DUP K-STATE ! C K-C !
    K-MASK @ K-HELD  K-STYLES 4 + @ K-HELD  K-STYLES C + @ K-HELD EXIT THEN THEN  1 K-LOST +! ;
: K-BEGIN   ( -- ) 0 K-PATH# ! 0 K-IS-SHUT ! ;
: K-RESET   ( -- ) \ as new, but for the size
  0 K-LOST ! BEGIN 0 K-S @ WHILE K-RESTORE REPEAT  K-DROP-STATE K-FIRST-STATE K-BEGIN
  K-NOW @ K-FORGET-SCALE 0 3C K-C ! K-RAW-BITS K-W K-H * 4 * K-CLEAN  0 K-NEWS ! 0 K-NEWS 4 + ! K-W K-NEWS 8 + ! K-H K-NEWS C + ! ;
: K-SIZE    ( w h k -- ok? ) \ also empties it, as the standard wants. If there is no memory for it, it is 0 x 0
  K-ON  K-RAW-BITS K-FREE  0 0 K-C !  0 4 K-C !  0 8 K-C !
  2DUP K-MOST 1+ U< SWAP K-MOST 1+ U< AND IF 2DUP * ?DUP IF 4 * 40 + K-GRAB ?DUP IF 0 K-C ! 2DUP 8 K-C ! 4 K-C ! THEN THEN THEN
  2DROP K-RESET  K-BITS 0= 0= ;
: K-NEW     ( w h -- k | 0 ) \ the one that K-ON has named stays
  K-NOW @ K-STATE @ >R >R  80 K-GRAB DUP IF DUP 80 K-CLEAN
    100 K-GRAB DUP IF DUP 100 K-CLEAN OVER C + ! DUP >R K-SIZE DROP R> ELSE DROP K-FREE 2DROP 0 THEN ELSE NIP NIP THEN
  R> K-NOW ! R> K-STATE ! ;
: K-MAKE    ( w h -- k | 0 ) K-NEW ;   \ for those after jslex.fth, which names a keyword K-NEW
: K-GONE    ( k -- ) \ gives its memory back
  DUP K-ON K-RESET K-DROP-STATE K-STATE @ K-FREE K-PATH K-FREE K-BITS K-FREE K-FREE 0 K-NOW ! 0 K-STATE ! ;
: K-PIXELS  ( k -- a w h ) DUP K-MATERIALIZE DUP @ OVER 4 + @ ROT 8 + @ ;
: K-CHANGED ( -- x y w h -1 | 0 ) \ what has changed since the last time
  K-NEWS K-PT@  K-NEWS 8 + @ K-NEWS @ -  K-NEWS C + @ K-NEWS 4 + @ -  K-NO-NEWS
  3C K-C @ IF K-NEWS 40 K-C 4 K-COPY THEN
  2DUP 1 < SWAP 1 < OR IF 2DROP 2DROP 0 ELSE -1 THEN ;
NATIVE-ON

\ --- the matrix ---
CREATE K-LINEAR-M 18 ALLOT   CREATE K-INV 18 ALLOT   CREATE K-NEW-M 18 ALLOT
: K-LINEAR! ( -- ) K-MATRIX K-LINEAR-M 4 K-COPY 0 0 K-LINEAR-M 10 + K-PT! ;      \ the same without its move
: K-TURNED  ( ~x ~y -- ~X ~Y ) K-LINEAR-M K-MAP ;
: K-BY      ( -- ) \ matrix by K-NEW-M
  K-LINEAR!  K-NEW-M 10 + K-PT@ K-MATRIX K-MAP K-MATRIX 10 + K-PT!
  K-NEW-M K-PT@ K-TURNED K-MATRIX K-PT!  K-NEW-M 8 + K-PT@ K-TURNED K-MATRIX 8 + K-PT! ;
: K-SHIFT   ( ~x ~y -- ) 2 K-ARGS IF K0 K1 K-MATRIX K-MAP K-MATRIX 10 + K-PT! THEN ;
: K-SCALE   ( ~x ~y -- ) 2 K-ARGS IF K-MATRIX K-PT@ K0 K-PT* K-MATRIX K-PT!  K-MATRIX 8 + K-PT@ K1 K-PT* K-MATRIX 8 + K-PT! THEN ;
: K-TURN    ( ~angle -- )
  1 K-ARGS IF K0 K-TRIG 2DUP K-NEW-M K-PT! ~NEG SWAP K-NEW-M 8 + K-PT! 0 0 K-NEW-M 10 + K-PT! K-BY THEN ;
: K-TRANSFORM ( ~a ~b ~c ~d ~e ~f -- ) 6 K-ARGS IF K-ARG K-NEW-M 6 K-COPY K-BY THEN ;
: K-SET-TRANSFORM ( ~a ~b ~c ~d ~e ~f -- ) 6 K-ARGS IF K-ARG K-MATRIX 6 K-COPY THEN ;
: K-MIX     ( i j k l -- ~ ) \ matrix cells i * j - k * l
  4 * K-MATRIX + @ SWAP 4 * K-MATRIX + @ ~* >R 4 * K-MATRIX + @ SWAP 4 * K-MATRIX + @ ~* R> ~- ;
: K-INVERSE ( -- f ) \ the way back to K-INV, if there is one
  0 3 1 2 K-MIX DUP ~ABS 0= OVER K-FINITE? 0= OR IF DROP 0 EXIT THEN
  3F800000 SWAP ~/ DUP K-FINITE? 0= IF DROP 0 EXIT THEN >R
  K-MATRIX C + @ K-MATRIX 4 + @ ~NEG R@ K-PT* K-INV K-PT!  K-MATRIX 8 + @ ~NEG K-MATRIX @ R@ K-PT* K-INV 8 + K-PT!
  2 5 3 4 K-MIX 1 4 0 5 K-MIX R> K-PT* K-INV 10 + K-PT!  -1 ;
: K-MAPPED  ( ~x ~y -- ~X ~Y ) K-MATRIX K-MAP ;

\ --- the path: points of the canvas, 2 floats each. The lowest bit of x starts a new part, the lowest of y there: it is shut ---
: K-MORE    ( n -- a | 0 ) \ room for so many
  DUP K-PATH# @ + DUP K-MOST-POINTS > IF 2DROP 0 EXIT THEN
  DUP K-PATH-ROOM @ > IF 2* 40 MAX K-MOST-POINTS MIN  DUP 8 * 40 + K-GRAB ?DUP 0= IF 2DROP 0 EXIT THEN           ( n room new )
      K-PATH OVER K-PATH# @ 2* K-COPY  K-PATH K-FREE  14 K-C !  K-PATH-ROOM ! ELSE DROP THEN
  DROP K-PATH K-PATH# @ 8 * + ;
: K-POINT,  ( ~x ~y goes-on? -- ) \ a point of the canvas
  0= 1 AND >R  K-HOLD -2 AND SWAP K-HOLD -2 AND R@ OR SWAP  1 K-MORE ?DUP IF K-PT! ELSE 2DROP R> DROP EXIT THEN
  R> IF K-PATH# @ K-PART# ! 0 K-IS-SHUT ! THEN  1 K-PATH# +! ;
: K-LAST    ( -- ~x ~y ) K-PATH K-PATH# @ 1- 8 * + K-PT@ ;
: K-GOES-ON? ( -- f ) \ is there a part to go on with? One that was shut goes on where it began
  K-PATH# @ 0= IF 0 EXIT THEN  K-IS-SHUT @ IF K-PATH K-PART# @ 8 * + K-PT@ 0 K-POINT, THEN  -1 ;
: K-GO      ( ~x ~y -- ) K-MAPPED 0 K-POINT, ;
: K-TO      ( ~x ~y -- ) K-MAPPED K-GOES-ON? K-POINT, ;
: K-MOVE    ( ~x ~y -- ) 2 K-ARGS IF K0 K1 K-GO THEN ;
: K-LINE    ( ~x ~y -- ) 2 K-ARGS IF K0 K1 K-TO THEN ;
: K-SHUT    ( -- ) K-PATH# @ 0= K-IS-SHUT @ OR 0= IF K-PATH K-PART# @ 8 * + 4 + DUP @ 1 OR SWAP ! 1 K-IS-SHUT ! THEN ;
CREATE K-BENT-BY 20 ALLOT          \ of K-BEND
CREATE K-KNOTS 20 ALLOT            \ from, two that bend, to
: K-KNOT    ( i -- a ) 8 * K-KNOTS + ;
: K-COEFFS  ( n -- ~ ) \ for x, or 4 for y. Gives three times how far the line is from even
  DUP K-KNOTS + >R K-BENT-BY + >R
  R> R@ @ OVER 18 + !  R@ 8 + @ R@ @ ~- 40400000 ~* OVER 10 + !                                       ( to )
  R@ 10 + @ R@ 8 + @ ~- 40400000 ~* OVER 10 + @ ~- OVER 8 + !
  R> DUP 18 + @ SWAP @ ~- OVER 10 + @ ~- OVER 8 + @ ~- OVER !
  DUP @ 40400000 ~* OVER 8 + @ ~+ ~ABS SWAP 8 + @ ~ABS ~MAX ;
: K-HOLDS   ( a n -- ) FOR DUP @ K-HOLD OVER ! 4 + NEXT DROP ;    \ so that sums of a few of them are finite, too
: K-BENDS   ( -- ) \ the curve of K-KNOTS
  0 K-KNOT 8 K-HOLDS
  0 K-COEFFS 4 K-COEFFS ~MAX 40A00000 ~* ~SQRT ~>N 100 MIN 1+
  DUP K-MORE ?DUP IF OVER K-BENT-BY K-BEND K-PATH# +! ELSE DROP THEN ;
: K-CURVE   ( ~x1 ~y1 ~x2 ~y2 ~x ~y -- )
  6 K-ARGS IF  K-GOES-ON? 0= IF K0 K1 K-GO THEN  K-PATH# @ 0= IF EXIT THEN
    K-LAST 0 K-KNOT K-PT!  K0 K1 K-MAPPED 1 K-KNOT K-PT!  K2 K3 K-MAPPED 2 K-KNOT K-PT!  K4 K5 K-MAPPED 3 K-KNOT K-PT!  K-BENDS THEN ;
: K-THIRDS  ( knot -- ~x ~y ) 1 K-KNOT K-PT@ 40000000 K-PT* ROT K-KNOT K-PT@ K-PT+ 3EAAAAAB K-PT* ;
: K-QUADS   ( -- ) 0 K-THIRDS 3 K-THIRDS 2 K-KNOT K-PT! 1 K-KNOT K-PT! K-BENDS ;      \ knot 1 bends both sides
: K-QUAD    ( ~x1 ~y1 ~x ~y -- )
  4 K-ARGS IF  K-GOES-ON? 0= IF K0 K1 K-GO THEN  K-PATH# @ 0= IF EXIT THEN
    K-LAST 0 K-KNOT K-PT!  K0 K1 K-MAPPED 1 K-KNOT K-PT!  K2 K3 K-MAPPED 3 K-KNOT K-PT!  K-QUADS THEN ;

CREATE K-SPUN 28 ALLOT             \ of K-SPIN: middle, U, V, cosine, sine, and those of a step
: K-ARC-TO  ( n -- ) \ so many points
  DUP K-MORE ?DUP IF K-GOES-ON? >R DROP DUP K-MORE ?DUP IF K-SPUN 6 K-HOLDS OVER K-SPUN K-SPIN
      R> 0= IF K-PATH K-PATH# @ 8 * + DUP @ 1 OR SWAP ! K-PATH# @ K-PART# ! 0 K-IS-SHUT ! THEN  K-PATH# +! ELSE R> 2DROP THEN ELSE DROP THEN ;
: K-SWEEP   ( ~from ~to back? -- ~ ) IF SWAP THEN SWAP ~-
  DUP 40C90FDB ~< 0= IF DROP 40C90FDB EXIT THEN  DUP 0 ~< IF DUP 40C90FDB ~/ ~>N N>~ 40C90FDB ~* ~- 0 ~MAX THEN ;
: K-ELLIPSE ( ~x ~y ~rx ~ry ~turn ~from ~to back? -- )
  >R 7 K-ARGS K2 0 ~< K3 0 ~< OR 0= AND 0= IF R> DROP EXIT THEN  K-LINEAR!
  K0 K1 K-MAPPED K-SPUN K-PT!
  K4 K-TRIG 2DUP K2 K-PT* K-TURNED K-SPUN 8 + K-PT!  ~NEG SWAP K3 K-PT* K-TURNED K-SPUN 10 + K-PT!
  K5 K6 R@ K-SWEEP  K5 K-TRIG R> IF ~NEG K-SPUN 10 + DUP K-PT@ BF800000 K-PT* ROT K-PT! THEN K-SPUN 18 + K-PT!       ( sweep )
  K-SPUN 8 + K-PT@ K-SQUARED K-SPUN 10 + K-PT@ K-SQUARED ~MAX K-HOLD ~SQRT ~SQRT OVER ~* ~2* ~>N 3FF MIN 1+            ( sweep n )
  SWAP OVER N>~ ~/ K-TRIG K-SPUN 20 + K-PT!  1+ K-ARC-TO ;
: K-ARC     ( ~x ~y ~r ~from ~to back? -- ) >R >R >R DUP 0 R> R> R> K-ELLIPSE ;
\ A round corner by halves: from middle + U through an angle to middle + U cos + V sin, both given
VARIABLE K-ROUND-R                 \ its radius on the canvas
: K-FAN     ( ~cos ~sin -- n ) \ K-SPUN gets the steps, n points with both ends
  1 >R BEGIN OVER 3F800000 ~+ 3F000000 ~* ~SQRT                                       ( cos sin cos' )
    3F800000 OVER ~- K-ROUND-R @ ~* 3D000000 ~< 0= R@ 40 < AND WHILE  SWAP OVER ~2* ~/ ROT DROP  R> 2* >R REPEAT DROP
  K-SPUN 20 + K-PT!  3F800000 0 K-SPUN 18 + K-PT!  R> 1+ ;
: K-SIZE-UP ( ~r -- ) K-MATRIX K-PT@ K-SQUARED K-MATRIX 8 + K-PT@ K-SQUARED ~MAX ~SQRT ~* K-HOLD K-ROUND-R ! ;
VARIABLE K-TAN   CREATE K-D0 8 ALLOT   CREATE K-D2 8 ALLOT
: K-UNIT    ( ~x ~y -- ~x ~y ) 2DUP K-SQUARED ~SQRT 3F800000 SWAP ~/ K-PT* ;
: K-DOT     ( ~a ~b ~c ~d -- ~ ) ROT ~* ROT ROT ~* ~+ ;
: K-ARCTO   ( ~x1 ~y1 ~x2 ~y2 ~r -- )
  5 K-ARGS K4 0 ~< 0= AND 0= IF EXIT THEN  K-GOES-ON? 0= IF K0 K1 K-GO EXIT THEN
  K-INVERSE 0= IF K0 K1 K-TO EXIT THEN
  K-LAST K-INV K-MAP K0 K1 K-PT- K-UNIT 2DUP K-D0 K-PT!  K2 K3 K0 K1 K-PT- K-UNIT 2DUP K-D2 K-PT!  K-DOT       ( cos )
  DUP K-FINITE? 0= OVER ~ABS 3F7FFFF0 > OR K4 ~ABS 0= OR IF DROP K0 K1 K-TO EXIT THEN
  3F800000 OVER ~+ 3F800000 K-3RD ~- ~/ ~SQRT K4 ~* K-TAN !                             \ from the corner to where the arc starts
  K-LINEAR! K4 K-SIZE-UP
  K-D0 K-PT@ K-D2 K-PT@ K-PT+ K-UNIT  3F800000 K-4TH ~- 3F000000 ~* ~SQRT K4 SWAP ~/ K-PT*  2DUP K0 K1 K-PT+ K-MAPPED K-SPUN K-PT!
  K-D0 K-PT@ K-TAN @ K-PT* 2SWAP K-PT- K-TURNED K-SPUN 8 + K-PT!                       \ the middle to there
  K-D0 K-PT@ K4 ~NEG K-PT* K-TURNED K-SPUN 10 + K-PT!
  DUP ~NEG SWAP DUP ~* 3F800000 SWAP ~- ~SQRT K-FAN K-ARC-TO ;
: K-4GO     ( ~x ~y ~w ~h -- ) \ as K0 to K3
  K0 K1 K-GO  K0 K2 ~+ K1 K-TO  K0 K2 ~+ K1 K3 ~+ K-TO  K0 K1 K3 ~+ K-TO  K-SHUT ;
: K-RECT    ( ~x ~y ~w ~h -- ) 4 K-ARGS IF K-4GO K-GOES-ON? DROP THEN ;
\ K-ROUND-RECT ( ~x ~y ~w ~h radii -- ) radii: 4 times rx ry, floats, from the left top corner clockwise; not below 0
CREATE K-RADII 20 ALLOT   VARIABLE K-FIT
: K-TWO     ( i j ~size -- ) \ two radii are at most that long together
  ~ABS >R 4 * K-RADII + @ SWAP 4 * K-RADII + @ ~+  DUP R@ SWAP ~< IF R@ SWAP ~/ DUP K-FIT @ ~< IF K-FIT ! ELSE DROP THEN ELSE DROP THEN R> DROP ;
: K-LIKE    ( ~a ~b -- ~a' ) 80000000 AND XOR ;                  \ the sign of b
\ U and V are its radii: which of x, y U has, and where they go
: K-CORNER  ( ~x ~y ~ux ~uy ~vx ~vy -- ) K-TURNED K-SPUN 10 + K-PT! K-TURNED K-SPUN 8 + K-PT! K-MAPPED K-SPUN K-PT!  0 3F800000 K-FAN K-ARC-TO ;
VARIABLE K-RX   VARIABLE K-RY
: K-RADIUS  ( i -- ) 8 * K-RADII + K-PT@ K-FIT @ K-PT* K3 K-LIKE K-RY ! K2 K-LIKE K-RX ! ;
: K-ROUND-RECT ( ~x ~y ~w ~h radii -- )
  K-RADII 8 K-COPY  4 K-ARGS 0= IF EXIT THEN  8 FOR R@ 1- 4 * K-RADII + @ DUP K-FINITE? 0= SWAP 0 ~< OR IF R> DROP EXIT THEN NEXT
  3F800000 K-FIT ! 0 2 K2 K-TWO 4 6 K2 K-TWO 1 7 K3 K-TWO 3 5 K3 K-TWO  K-LINEAR!
  0 8 FOR R@ 1- 4 * K-RADII + @ ~MAX NEXT K-SIZE-UP
  0 K-RADIUS K0 K-RX @ ~+ K1 K-GO
  1 K-RADIUS K0 K2 ~+ K-RX @ ~- K1 K-RY @ ~+  0 K-RY @ ~NEG  K-RX @ 0  K-CORNER
  2 K-RADIUS K0 K2 ~+ K-RX @ ~- K1 K3 ~+ K-RY @ ~-  K-RX @ 0  0 K-RY @  K-CORNER
  3 K-RADIUS K0 K-RX @ ~+ K1 K3 ~+ K-RY @ ~-  0 K-RY @  K-RX @ ~NEG 0  K-CORNER
  0 K-RADIUS K0 K-RX @ ~+ K1 K-RY @ ~+  K-RX @ ~NEG 0  0 K-RY @ ~NEG  K-CORNER  K-SHUT  K0 K1 K-GO ;
\ For a Path2D: draws with another path. What is on the stack is the path of the canvas
: K-ASIDE   ( -- path .. 5 cells ) K-PATH K-PATH-ROOM @ K-PATH# @ K-PART# @ K-IS-SHUT @  0 14 K-C ! 0 K-PATH-ROOM ! K-BEGIN ;
: K-BACK    ( path .. 5 cells -- ) K-PATH K-FREE  K-IS-SHUT ! K-PART# ! K-PATH# ! K-PATH-ROOM ! 14 K-C ! ;
NATIVE-OFF
