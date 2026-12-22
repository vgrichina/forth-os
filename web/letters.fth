\ letters.fth: letters of any size, smooth, each as wide as it needs. For layout.fth and paint.fth.
\   ADVANCE ( unicode face size -- w )   RISE ( face size -- n )   TALL-AS ( face size -- n )
\   GLYPH-OF ( unicode face size -- g )  its picture, good until the next call, see "pictures"
\   FONT+   ( a u which -- ok? )         from now on a TrueType font that stays at a; which: 0 usual, 1 bold, 2 for face 4
\   EMOJI+  ( a u -- ok? )  EMOJI# ( unicode -- i | -1 )  EMOJI-AT ( i -- a )      pictures of emoji in color, see "emoji"
\ Face: 1 bold, 2 italic, 4 all as wide as each other. Size: pixels, the em of CSS, 100 at most. Without a TrueType font
\ they come from the 8 x 16 letters of the PC. Italic ones are leaned, bold ones smeared if their font is missing.
HEX
: TO-PC?    ( -- ) \ text.fth has these; a test may go without
  S" TO-PC" FIND 0= IF S" : TO-PC DUP 7F > IF DROP 3F THEN ;" EVALUATE THEN
  S" LONGER" FIND 0= IF S" : LONGER DROP 0 ;" EVALUATE THEN ;  TO-PC?
NATIVE-ON
\ --- where things are: widths, slots for pictures, fonts, then pictures ---
2800000 CONSTANT WIDTHS-AT         \ 400 times: key, width
WIDTHS-AT 2000 + CONSTANT SLOTS    \ 400 addresses of pictures, or 0
SLOTS 1000 + CONSTANT FONTS-AT     \ a place for fonts; the pictures come behind the last one
297F000 CONSTANT LETTERS-END
VARIABLE GLYPHS                    \ where the pictures start, and where the next one goes
VARIABLE GLYPH>   VARIABLE #GLYPHS
: NO-INK    ( a u -- ) 3 + 2 RSHIFT FOR 0 OVER ! 4 + NEXT DROP ;
: FORGET-GLYPHS ( -- ) SLOTS 1000 NO-INK  GLYPHS @ GLYPH> !  0 #GLYPHS ! ;
: FORGET-LETTERS ( -- ) WIDTHS-AT 2000 NO-INK  FORGET-GLYPHS ;
: FONTS-TO  ( a -- ) 3 + -4 AND GLYPHS ! FORGET-LETTERS ;     \ fonts take all up to a
FONTS-AT FONTS-TO
VARIABLE UC   VARIABLE FACE   VARIABLE EM                       \ the letter we are at, its size
: KEY-OF    ( unicode face size -- key )
  1 MAX 100 MIN DUP EM !  13 LSHIFT SWAP 7 AND DUP FACE ! 10 LSHIFT OR  SWAP FFFF AND DUP UC ! OR ;
: SLOT-OF   ( key -- 0..3FF ) DUP A RSHIFT XOR DUP 9 RSHIFT XOR 3FF AND ;

\ --- TrueType: numbers have the high byte first ---
: BE16      ( a -- n ) COUNT 8 LSHIFT SWAP C@ OR ;
: BES       ( a -- n ) BE16 DUP 7FFF > IF 10000 - THEN ;
: BE32      ( a -- n ) DUP BE16 10 LSHIFT SWAP 2 + BE16 OR ;
CREATE FONT-LIST 90 ALLOT  FONT-LIST 90 NO-INK                  \ 3 records of 30
VARIABLE TT                        \ the one in use. Its cells:
: F-MAP     ( -- a ) TT @ ;         \ the table that has letters' numbers, 0: no font
: F-GLYF    ( -- a ) TT @ 4 + ;     \ the outlines, and
: F-LOCA    ( -- a ) TT @ 8 + ;     \ where each starts there
: F-LONG    ( -- a ) TT @ C + ;     \ in 4 bytes?
: F-HMTX    ( -- a ) TT @ 10 + ;    \ widths
: F-WIDE    ( -- a ) TT @ 14 + ;    \ how many; the others are as the last one
: F-EM      ( -- a ) TT @ 18 + ;    \ font units in an em
: F-UP      ( -- a ) TT @ 1C + ;    \ from the base line to the top, and
: F-DOWN    ( -- a ) TT @ 20 + ;    \ to the bottom
: F-ALL     ( -- a ) TT @ 24 + ;    \ how many outlines
: RECORD    ( which -- ) 30 * FONT-LIST + TT ! ;
VARIABLE FILE
: TABLE     ( tag u -- a | 0 )
  DROP FILE @ 4 + BE16 FOR FILE @ C + R@ 1- 10 * +  2DUP 4 SAME? IF NIP 8 + BE32 FILE @ + R> DROP EXIT THEN DROP NEXT DROP 0 ;
: LETTER-MAP ( -- a | 0 ) \ of format 4, for 16 bit unicodes
  S" cmap" TABLE DUP 0= IF EXIT THEN
  DUP 2 + BE16 FOR DUP R@ 1- 8 * + 4 +  DUP BE16 1 = IF DROP ELSE
    4 + BE32 OVER + DUP BE16 4 = IF NIP R> DROP EXIT THEN DROP THEN NEXT DROP 0 ;
: FONT+     ( a u which -- ok? )
  RECORD  0 F-MAP !  FORGET-LETTERS  1000 < IF DROP 0 EXIT THEN  DUP FILE !
  BE32 DUP 10000 = SWAP 74727565 = OR 0= IF 0 EXIT THEN         \ 1.0, or "true"
  S" glyf" TABLE F-GLYF !  S" loca" TABLE F-LOCA !  S" hmtx" TABLE F-HMTX !
  S" head" TABLE  S" hhea" TABLE  S" maxp" TABLE  2DUP AND 0= IF 2DROP DROP 0 EXIT THEN
  4 + BE16 F-ALL !  DUP 4 + BES F-UP !  DUP 6 + BES NEGATE F-DOWN !  22 + BE16 F-WIDE !
  ?DUP 0= IF 0 EXIT THEN  DUP 12 + BE16 F-EM !  32 + BE16 F-LONG !
  F-GLYF @ 0= F-LOCA @ 0= OR F-HMTX @ 0= OR F-EM @ 0= OR F-WIDE @ 0= OR IF 0 EXIT THEN
  LETTER-MAP DUP F-MAP ! 0= 0= ;
\ The map has four lists, a number for each range of letters: its end, its start, what to add, and where a list
\ of numbers is, as a distance from here, or 0
VARIABLE RANGES                    \ bytes of each list
: GLYPH#    ( unicode -- n | 0 )
  F-MAP @ 6 + BE16 RANGES !  F-MAP @ E +                          ( unicode at )
  RANGES @ 1 RSHIFT BEGIN DUP WHILE >R 2DUP BE16 > WHILE 2 + R> 1- REPEAT
    R> DROP  2 + RANGES @ +  2DUP BE16 < IF 2DROP 0 EXIT THEN     ( unicode start-at )
    DUP RANGES @ + BE16 >R  DUP RANGES @ 2* + DUP BE16 DUP IF     ( unicode start-at offset-at offset )
      + SWAP BE16 ROT SWAP - 2* + BE16 DUP 0= IF R> DROP EXIT THEN ELSE 2DROP DROP THEN  R> + FFFF AND EXIT
  THEN DROP 2DROP 0 ;
: SMEARED?  ( -- f ) \ select the font for FACE. Is it one that is not bold, but should be?
  FACE @ 4 AND IF 2 RECORD F-MAP @ 0= IF 0 RECORD F-MAP @ IF 0 RECORD THEN THEN FACE @ 1 AND EXIT THEN
  FACE @ 1 AND IF 1 RECORD F-MAP @ IF 0 EXIT THEN THEN  0 RECORD  FACE @ 1 AND ;
: SCALED    ( units -- pixels ) EM @ * F-EM @ DUP >R 2 / + R> / ;
: TT-WIDTH  ( glyph# -- w ) F-WIDE @ 1- MIN 4 * F-HMTX @ + BE16 SCALED ;

\ --- the 8 x 16 letters, put side by side if one takes several, as ... ---
VARIABLE LEFTMOST   VARIABLE COLS   VARIABLE SPARE              \ the last: 1/100 of a column after each letter
: ROWS-OR   ( c -- bits ) 10 * FONT + 0 10 FOR OVER C@ OR SWAP 1+ SWAP NEXT NIP ;
: COLUMNS   ( c -- ) \ which ones count
  140 SPARE !  0 LEFTMOST !  FACE @ 4 AND IF DROP 8 COLS ! 0 SPARE ! EXIT THEN
  DUP 30 3A WITHIN IF DROP 7 COLS ! EXIT THEN                   \ digits stand in columns
  ROWS-OR DUP 0= IF DROP 3 COLS ! EXIT THEN
  BEGIN DUP 80 AND 0= WHILE 1 LEFTMOST +! 2* REPEAT
  0 COLS ! BEGIN FF AND DUP WHILE 1 COLS +! 2* REPEAT DROP ;
: PC-WIDTH  ( c -- n ) COLUMNS COLS @ 8 LSHIFT SPARE @ + ;      \ in 1/100 of a column
\ Columns are narrower than rows are high: an em is 10 of them, or E rows
VARIABLE EMOJIS   VARIABLE EMOJIS#   VARIABLE #EMOJIS   0 #EMOJIS !     \ see "emoji": the file, its length, how many are in it
: BOXED?    ( -- f ) \ UC is what no font here has, as little pictures and Chinese: there will be an empty box, as wide as high
  UC @ DUP 3F = IF DROP 0 EXIT THEN  DUP LONGER IF 2DROP 0 EXIT THEN  TO-PC 3F = ;
: PC-ADVANCE ( -- w )
  BOXED? IF EM @  UC @ F000 - #EMOJIS @ U< IF 5 * 4 / THEN EXIT THEN                \ emoji are 1.25 em wide, as in Noto's
  UC @ LONGER ?DUP IF 0 SWAP FOR >R COUNT PC-WIDTH R> + NEXT NIP ELSE UC @ TO-PC DUP IF PC-WIDTH THEN THEN
  EM @ * 800 + C RSHIFT ;

: ADVANCE   ( unicode face size -- w )
  KEY-OF DUP SLOT-OF 8 * WIDTHS-AT +  2DUP @ = IF NIP 4 + @ EXIT THEN  SWAP OVER !
  SMEARED? DROP  F-MAP @ IF UC @ GLYPH# ELSE 0 THEN ?DUP IF TT-WIDTH ELSE PC-ADVANCE THEN  DUP ROT 4 + ! ;

: PC-UP     ( -- n ) EM @ C * 7 + E / ;
: PC-DOWN   ( -- n ) EM @ 10 * 7 + E / PC-UP - ;   \ round the whole 16-row cell once
: UP        ( -- n ) F-MAP @ IF F-UP @ SCALED ELSE PC-UP THEN ;
: DOWN      ( -- n ) F-MAP @ IF F-DOWN @ SCALED ELSE PC-DOWN THEN ;
: FACE-OF   ( face size -- ) 0 ROT ROT KEY-OF DROP SMEARED? DROP ;
: RISE      ( face size -- n ) FACE-OF UP ;
: TALL-AS   ( face size -- n ) FACE-OF UP DOWN + ;

\ --- pictures: cells key, left and top inside the line of letters, width, height; then a byte a pixel, FF is ink ---
VARIABLE G                         \ the one being made
: G-LEFT    ( g -- a ) 4 + ;
: G-TOP     ( g -- a ) 8 + ;
: G-W       ( g -- a ) C + ;
: G-H       ( g -- a ) 10 + ;
: G-INK     ( g -- a ) 14 + ;
: W         ( -- n ) G @ G-W @ ;
: H         ( -- n ) G @ G-H @ ;
: LEAN      ( n -- n' ) FACE @ 2 AND IF 33 * 100 / ELSE DROP 0 THEN ;         \ a fifth, for italic ones
VARIABLE THICKER                   \ a bold one, by so many pixels
: THICK     ( -- pixels ) EM @ 18 / 1+ ;
: ROOM-FOR  ( left top w h bytes -- ) \ each pixel. If there is no room it stays empty
  >R G @ G-H !  G @ G-W !  G @ G-TOP !  G @ G-LEFT !
  W H * R> *  DUP G @ G-INK + LETTERS-END > IF DROP 0 G @ G-W ! 0 G @ G-H ! ELSE G @ G-INK SWAP NO-INK THEN ;
: SMEAR     ( n -- ) \ each dot also to n pixels at its right
  FOR  G @ G-INK W H * +  H FOR W 1- FOR                          ( behind the pixel )
      1- DUP C@ OVER 1- C@ MAX OVER C! NEXT 1- NEXT DROP NEXT ;
\ SRC-BITS: 12 rows of 40 bytes, FF where there is ink, with an empty edge around
CREATE SRC-BITS 480 ALLOT   VARIABLE SRC-W                      \ columns used
: SRC-LETTER ( c -- ) \ add it at the right
  DUP COLUMNS  10 * FONT +  COLS @ SRC-W @ + 3D > IF DROP EXIT THEN
  10 FOR COUNT LEFTMOST @ LSHIFT  11 R@ - 40 * SRC-BITS + SRC-W @ + 1+              ( font bits to )
    COLS @ FOR OVER 80 AND IF FF OVER C! THEN 1+ SWAP 2* SWAP NEXT 2DROP NEXT DROP
  COLS @ SPARE @ 0= 0= 1 AND + SRC-W +! ;
VARIABLE SHARP   VARIABLE BLACK   VARIABLE UU   VARIABLE U+   VARIABLE V
: MIXED     ( a u -- n ) SWAP COUNT SWAP C@ ROT DUP >R * SWAP 100 R> - * + 8 RSHIFT ;
: SAMPLE    ( u row -- ink ) \ between four dots; then the edge is made steep, so that it stays sharp when large
  OVER 3E00 U< 0= IF 2DROP 0 EXIT THEN  OVER 8 RSHIFT + SWAP FF AND                 ( a u )
  2DUP MIXED ROT ROT SWAP 40 + SWAP MIXED  V @ * SWAP 100 V @ - * + 8 RSHIFT
  SHARP @ * 3 RSHIFT BLACK @ - 0 MAX FF MIN ;
: PC-ROW    ( to y -- to' )
  DUP H SWAP - LEAN U+ @ * NEGATE U+ @ 2 / + 80 + UU !
  2* 1+ 700 * EM @ / 80 + DUP FF AND V !  8 RSHIFT 10 MIN 40 * SRC-BITS +            ( to row )
  W FOR UU @ OVER SAMPLE >R OVER R> SWAP C!  SWAP 1+ SWAP  U+ @ UU +! NEXT DROP ;
: PC-PICTURE ( -- )
  SRC-BITS 480 NO-INK  0 SRC-W !
  UC @ LONGER ?DUP IF FOR COUNT SRC-LETTER NEXT DROP ELSE UC @ TO-PC ?DUP IF SRC-LETTER THEN THEN
  EM @ 8 * F / 8 MAX DUP SHARP !  10 * 80 - BLACK !  1000 EM @ / U+ !
  PC-DOWN LEAN NEGATE  UP PC-UP -  PC-ADVANCE THICKER @ + PC-UP PC-DOWN + LEAN +  PC-UP PC-DOWN +  1 ROOM-FOR
  G @ G-INK  H FOR H R@ - PC-ROW NEXT DROP  THICKER @ SMEAR ;

: AT-RIM?   ( n size thick -- f ) >R OVER - R@ > 0= SWAP R> < OR ;
: A-BOX     ( -- ) \ for a letter of nobody's, E000 to F8FF, only the room: sites have fonts of their own that draw signs there
  EM @ 3 * 4 / 1 MAX >R  EM @ A /  UP R@ -  EM @ 8 * A / 1 MAX  R> 1 ROOM-FOR
  UC @ E000 F900 WITHIN 0= IF
    W H * FOR R@ 1- W /MOD H EM @ 18 / 1 MAX AT-RIM?  SWAP W EM @ 18 / 1 MAX AT-RIM? OR IF 99 G @ G-INK R@ 1- + C! THEN NEXT THEN ;

\ --- outlines: each line of the edge leaves in the half cells of the row it crosses how much the ink changes there;
\ summed up from the left that is the ink. Each row is crossed 10 times. Places are in 1/100 of a pixel ---
VARIABLE X0   VARIABLE Y0   VARIABLE X1   VARIABLE Y1             \ from, to
VARIABLE SLOPE   VARIABLE XX   VARIABLE CHANGE
: W!        ( n a -- ) 2DUP C! SWAP 8 RSHIFT SWAP 1+ C! ;
: W+!       ( n a -- ) DUP >R W@ + R> W! ;
: CROSS     ( row -- ) \ at XX, in 1/10000 of a pixel
  4 RSHIFT W *  XX @ 0 MAX 10 RSHIFT W 2 - MIN +  2* G @ G-INK +
  XX @ 8 RSHIFT FF AND CHANGE @ *  2DUP SWAP 2 + W+!  CHANGE @ 100 * SWAP - SWAP W+! ;
: FLIP      ( -- ) -1 CHANGE !  X0 @ X1 @ X0 ! X1 !  Y0 @ Y1 @ Y0 ! Y1 ! ;
: ROW-OF    ( y -- row ) 7 + 4 RSHIFT ;                           \ the first crossing not above it
: LINE      ( -- ) \ from 0 to 1
  1 CHANGE !  Y0 @ Y1 @ > IF FLIP THEN
  Y0 @ ROW-OF Y1 @ ROW-OF H 10 * MIN  2DUP < IF                  ( row end )
    X1 @ X0 @ - 1000 * Y1 @ Y0 @ - / SLOPE !
    OVER 10 * 8 + Y0 @ - SLOPE @ * 10 / X0 @ 100 * + XX !
    SWAP BEGIN DUP CROSS  SLOPE @ XX +!  1+ 2DUP > 0= UNTIL THEN 2DROP ;
VARIABLE PEN-X   VARIABLE PEN-Y
: LINE-TO   ( x y -- )
  2DUP Y1 ! X1 !  PEN-X @ X0 !  PEN-Y @ Y0 !  PEN-Y ! PEN-X !  LINE ;
VARIABLE BEND   VARIABLE BX   VARIABLE BY                         \ is there a point that bends the line? Where
VARIABLE AX   VARIABLE AY   VARIABLE PIECES   VARIABLE A#   VARIABLE B#
: BETWEEN   ( from bend to -- n ) \ B# of PIECES on the way
  B# @ DUP * *  SWAP A# @ B# @ * 2* * +  SWAP A# @ DUP * * +  PIECES @ DUP * / ;
: CURVE-TO  ( x y -- )
  PEN-X @ AX !  PEN-Y @ AY !  EM @ 10 / 2 + 8 MIN DUP PIECES !
  FOR R@ 1- A# !  PIECES @ A# @ - B# !  2DUP AY @ BY @ ROT BETWEEN >R AX @ BX @ ROT BETWEEN R> LINE-TO NEXT 2DROP ;
: ON-EDGE   ( x y -- ) BEND @ IF 0 BEND ! CURVE-TO ELSE LINE-TO THEN ;
: MIDDLE    ( a b -- n ) + 2 / ;
: OFF-EDGE  ( x y -- ) \ two of them in a row: the edge goes through the middle
  BEND @ IF 2DUP BY @ MIDDLE SWAP BX @ MIDDLE SWAP CURVE-TO THEN  BY ! BX !  1 BEND ! ;
\ the points of an outline: x y flags; 1 is on the edge
400 CONSTANT POINTS#   CREATE POINTS POINTS# C * ALLOT
: POINT     ( i -- a ) C * POINTS + ;
: POINT@    ( i -- x y ) POINT DUP @ SWAP 4 + @ ;
: ON?       ( i -- f ) POINT 8 + @ 1 AND ;
: HALFWAY   ( i j -- x y ) 2DUP POINT @ SWAP POINT @ MIDDLE ROT ROT POINT 4 + @ SWAP POINT 4 + @ MIDDLE ;
: CONTOUR   ( first last -- )
  2DUP < 0= IF 2DROP EXIT THEN
  OVER ON? IF OVER POINT@ ELSE DUP ON? IF DUP POINT@ ELSE 2DUP HALFWAY THEN THEN      ( first last x y )
  2DUP PEN-Y ! PEN-X !  0 BEND !  >R >R
  1+ SWAP BEGIN 2DUP > WHILE DUP >R POINT@ R@ ON? IF ON-EDGE ELSE OFF-EDGE THEN R> 1+ REPEAT 2DROP
  R> R> ON-EDGE ;
VARIABLE IN>O                      \ the next byte of the font
: O-BYTE    ( -- c ) IN>O @ C@ 1 IN>O +! ;
: O-TWO     ( -- n ) IN>O @ BES 2 IN>O +! ;
VARIABLE DX   VARIABLE DY   VARIABLE ORG-X   VARIABLE ORG-Y      \ moved by, in font units; our first pixel
: FLAGS!    ( n -- ) \ the flags of so many points: 8 says that the same comes again
  0 BEGIN 2DUP > WHILE O-BYTE DUP 8 AND IF O-BYTE 1+ ELSE 1 THEN                ( n i flags times )
    FOR OVER POINTS# < IF 2DUP SWAP POINT 8 + ! THEN SWAP 1+ SWAP NEXT DROP REPEAT 2DROP ;
VARIABLE SHORT   VARIABLE SAME   VARIABLE SUM   VARIABLE CELLS-AT
: STEPS!    ( n short same at -- ) \ x or y of so many points, from the steps between them
  CELLS-AT ! SAME ! SHORT !  0 SUM !  0 SWAP FOR                 ( i )
    DUP POINT 8 + @ DUP SAME @ AND SWAP SHORT @ AND IF O-BYTE SWAP 0= IF NEGATE THEN ELSE IF 0 ELSE O-TWO THEN THEN
    SUM +!  SUM @ OVER C * CELLS-AT @ + !  1+ NEXT DROP ;
: UNITS     ( n -- n' ) EM @ * 100 * F-EM @ / ;                   \ of the font, in 1/100 of a pixel
: MOVED     ( i -- ) \ to where the point is in the picture
  POINT >R  R@ 4 + @ DY @ + UNITS  R@ @ DX @ + UNITS OVER LEAN + ORG-X @ -  R@ !
  ORG-Y @ SWAP - 0 MAX R> 4 + ! ;
: SIMPLE    ( contours ends -- )
  DUP >R OVER 2* + DUP 2 - BE16 1+ SWAP  DUP BE16 + 2 + IN>O !    ( contours points )
  DUP POINTS# > IF 2DROP R> DROP EXIT THEN
  DUP FLAGS!  DUP 2 10 POINTS STEPS!  DUP 4 20 POINTS 4 + STEPS!  FOR R@ 1- MOVED NEXT
  0 SWAP R> SWAP FOR                                              ( first ends )
    DUP BE16 >R SWAP R@ CONTOUR  2 + R> 1+ SWAP NEXT 2DROP ;
: OUTLINE-AT ( glyph# -- a | 0 )
  DUP F-ALL @ U< 0= IF DROP 0 EXIT THEN
  F-LONG @ IF 4 * F-LOCA @ + DUP BE32 SWAP 4 + BE32 ELSE 2* F-LOCA @ + DUP BE16 2* SWAP 2 + BE16 2* THEN
  OVER > IF F-GLYF @ + ELSE DROP 0 THEN ;
VARIABLE DEEP   VARIABLE 'OUTLINE
: ONE-PART  ( a -- a' more? ) \ a letter with its accent: 1 distances of 2 bytes, 8 40 80 sizes, left out; 20 more
  DUP BE16 >R  DUP 2 + BE16 SWAP 4 +                              ( glyph# a )
  R@ 1 AND IF DUP BES OVER 2 + BES ROT 4 + ELSE
    DUP 1+ C@ OVER C@ 2 FOR DUP 7F > IF 100 - THEN SWAP NEXT SWAP ROT 2 + THEN     ( glyph# dx dy a )
  R@ 8 AND IF 2 + THEN  R@ 40 AND IF 4 + THEN  R@ 80 AND IF 8 + THEN
  DX @ >R DY @ >R  >R DY +! DX +!  R> SWAP 'OUTLINE @ EXECUTE  R> DY ! R> DX !  R> 20 AND ;
: OUTLINE   ( glyph# -- )
  OUTLINE-AT DUP 0= DEEP @ 4 > OR IF DROP EXIT THEN
  DUP A + SWAP BES DUP 0< IF DROP  1 DEEP +! BEGIN ONE-PART 0= UNTIL DROP -1 DEEP +!
    ELSE ?DUP IF SWAP SIMPLE ELSE DROP THEN THEN ;
' OUTLINE 'OUTLINE !
VARIABLE TO>                       \ where the next pixel goes
: SUM-UP    ( -- ) \ half cells to bytes, in their place
  G @ G-INK DUP TO> !  H FOR 0 W FOR                              ( from sum )
      OVER W@ DUP 7FFF > IF 10000 - THEN +  SWAP 2 + SWAP
      DUP ABS 4 RSHIFT FF MIN TO> @ C!  1 TO> +! NEXT DROP NEXT DROP ;
: CEIL      ( n -- pixels ) 1000FF + 8 RSHIFT 1000 - ;
: OUTLINED  ( glyph# -- )
  DUP OUTLINE-AT ?DUP 0= IF DROP 0 0 0 0 1 ROOM-FOR EXIT THEN     \ a blank
  DUP 2 + BES UNITS  OVER 4 + BES UNITS LEAN +  CEIL 2 - 100 * ORG-X !        \ its box is in front of the points
  DUP 8 + BES UNITS CEIL 1+ 100 * ORG-Y !
  ORG-X @ 100 /  UP ORG-Y @ 100 / -                               ( glyph# a left top )
  ROT DUP >R 6 + BES UNITS  R@ 8 + BES UNITS LEAN +  ORG-X @ - CEIL 2 + THICKER @ +
  ORG-Y @ R> 4 + BES UNITS - CEIL 1+  2 ROOM-FOR
  W IF 0 DX ! 0 DY ! 0 DEEP ! OUTLINE SUM-UP THICKER @ SMEAR ELSE DROP THEN ;
VARIABLE KEY#
: SLOT      ( -- a ) \ where its picture is, or will be
  KEY# @ SLOT-OF BEGIN DUP 4 * SLOTS + DUP @ DUP IF @ KEY# @ = 0= THEN WHILE DROP 1+ 3FF AND REPEAT NIP ;
: GLYPH-OF  ( unicode face size -- g )
  KEY-OF KEY# !  SLOT @ ?DUP IF EXIT THEN
  #GLYPHS @ 300 >  GLYPH> @ EM @ DUP * 4 * + 1000 + LETTERS-END > OR IF FORGET-GLYPHS THEN
  GLYPH> @ G !  KEY# @ G @ !  SMEARED? IF THICK ELSE 0 THEN THICKER !
  F-MAP @ IF UC @ GLYPH# ELSE 0 THEN ?DUP IF OUTLINED ELSE BOXED? IF A-BOX ELSE PC-PICTURE THEN THEN
  G @ SLOT !  1 #GLYPHS +!  G @ G-INK W H * + 3 + -4 AND GLYPH> !  G @ ;

\ --- emoji: pictures in color from the file of tools/emoji.js. Letter F000 + i is emoji i; AS-SHOWN of layout.fth makes it ---
20 CONSTANT EMOJI-S                \ pixels on a side
CREATE EMOJI-CELL EMOJI-S DUP * 4 * ALLOT   VARIABLE EMOJI-WAS  -1 EMOJI-WAS !           \ the one unpacked, R G B A as paint.fth has them
: EMOJI+    ( a u -- ok? ) \ the file, which stays at a. "EMOJ", count, side; for each: code, start; then the runs
  FORGET-LETTERS  0 #EMOJIS !  -1 EMOJI-WAS !  EMOJIS# ! EMOJIS !  EMOJIS# @ 8 < IF 0 EXIT THEN
  EMOJIS @ @ 4A4F4D45 =  EMOJIS @ 6 + C@ EMOJI-S = AND  EMOJIS @ 4 + W@ DUP 900 < SWAP 3 LSHIFT 8 + EMOJIS# @ U< AND AND
  DUP IF EMOJIS @ 4 + W@ #EMOJIS ! THEN ;
: EMOJI#    ( unicode -- i | -1 ) \ which emoji, if we have it
  DUP 2000 2C00 WITHIN OVER 1EFFF > OR 0= IF DROP -1 EXIT THEN          \ letters, and Chinese, are quickly passed
  #EMOJIS @ FOR DUP R@ 1- 3 LSHIFT EMOJIS @ + 8 + @ = IF DROP R> 1- EXIT THEN NEXT DROP -1 ;
VARIABLE E-FROM   VARIABLE E-END   VARIABLE E-TO        \ runs from, up to; pixels to
EMOJI-CELL EMOJI-S DUP * 4 * + CONSTANT E-STOP
: E-PIXEL   ( -- p ) E-END @ E-FROM @ 4 + U< IF E-END @ E-FROM ! 0 EXIT THEN
  E-FROM @ 3 + C@ 18 LSHIFT  E-FROM @ 2 + C@ 10 LSHIFT OR  E-FROM @ 1+ C@ 8 LSHIFT OR  E-FROM @ C@ OR  4 E-FROM +! ;
: E-RUN     ( n -- ) \ n times the next pixel
  E-PIXEL SWAP 4 * E-STOP E-TO @ - MIN 2 RSHIFT ?DUP IF FOR DUP E-TO @ ! 4 E-TO +! NEXT THEN DROP ;
: E-COPY    ( n -- ) \ n pixels as they are
  4 * E-END @ E-FROM @ - MIN  E-STOP E-TO @ - MIN  0 MAX -4 AND  >R E-FROM @ E-TO @ R@ MOVE  R@ E-FROM +! R> E-TO +! ;
: ITS-RUNS  ( i -- a ) 3 LSHIFT EMOJIS @ + C + @ EMOJIS# @ MIN EMOJIS @ + ;
: EMOJI-AT  ( i -- a ) \ its pixels, EMOJI-S on a side. A run: n below 80 and n+1 pixels, or n and n-7F times one pixel
  DUP EMOJI-WAS @ = IF DROP EMOJI-CELL EXIT THEN  DUP EMOJI-WAS !
  DUP ITS-RUNS E-FROM !  1+ DUP #EMOJIS @ = IF DROP EMOJIS @ EMOJIS# @ + ELSE ITS-RUNS THEN E-END !
  EMOJI-CELL DUP E-TO !  EMOJI-S DUP * 4 * NO-INK
  BEGIN E-FROM @ E-END @ U<  E-TO @ E-STOP U< AND WHILE
    E-FROM @ C@ 1 E-FROM +!  DUP 80 < IF 1+ E-COPY ELSE 7F - E-RUN THEN REPEAT  EMOJI-CELL ;
NATIVE-OFF
