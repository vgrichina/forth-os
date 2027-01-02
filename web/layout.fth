\ layout.fth: where everything goes, see ../BROWSER.md. Needs html.fth, letters.fth and css.fth.
\   360 LAYOUT .BOXES .LINES       of the page that PARSE has made; the number is the width in pixels of CSS
\   PAGE-W PAGE-H   y h PAINT-LIST   x y LINK-AT-XY   node NODE-Y
\ All in pixels of the glass, ZOOM for one of CSS. What cannot be done as the page says is done so that it can be read:
\ too wide boxes get narrower. Grids are in grid.fth, what has a position in places.fth.
HEX
-1 OF-PAGE !
NATIVE-ON
\ --- what comes out: records of 14 bytes, in the order in which they are drawn ---
\ 0 node (3 bytes) and kind (1), 4 y, 8 x, A w (2 each), then kind 0, a box: C height, 10 the first record after all in it.
\ 1 text: C its place in the page, 10 how long; 2 a picture: as a box; 3 the mark of a list item: C its number;
\ 4 here an absolute box would be if it says nothing: afterwards a text without letters
VARIABLE BOXES   VARIABLE BOXES>   \ the first; behind the last
VARIABLE WIDEST   VARIABLE PAGE-END
: PAGE-W   ( -- n ) WIDEST @ ;
: PAGE-H   ( -- n ) PAGE-END @ ;
: KIND-OF     ( rec -- n ) 3 + C@ ;
: NODE-AT  ( rec -- n ) @ FFFFFF AND ;
: X-OF     ( rec -- x ) 8 + W@ 8000 XOR 8000 - ;
: W-OF     ( rec -- w ) A + W@ ;
: Y-OF     ( rec -- y ) 4 + @ ;
: H-OF     ( rec -- h ) C + @ ;
: END-OF   ( rec -- rec' ) 10 + @ ;
: RECORD,  ( node kind y x w -- rec ) \ two cells are still to be filled
  14 ROOM?  0 MAX FFFF MIN >R  7FFF MIN -8000 MAX FFFF AND R> 10 LSHIFT OR >R >R 18 LSHIFT OR
  LAID> @ SWAP L, R> L, R> L, 0 L, 0 L, ;
: MOVED    ( from to dx dy -- ) \ these records
  2DUP OR 0= IF 2DROP 2DROP EXIT THEN
  >R >R BEGIN 2DUP < WHILE SWAP  DUP X-OF R@ + 7FFF MIN -8000 MAX OVER 8 + W!
    R> R@ SWAP >R OVER 4 + +!  14 + SWAP REPEAT 2DROP R> R> 2DROP ;

\ --- where we are: this all is kept aside while something is laid out apart ---
80 PAGE-ROOM STATE-AT
: KEPT-CELLS:      ( "names ;" -- ) \ a cell for each
  STATE-AT BEGIN >IN @ PARSE-NAME DROP C@ 3B = 0= WHILE >IN ! DUP CONSTANT 4 + REPEAT 2DROP ;
KEPT-CELLS: Y M+ M- CX CW HOST-NODE FLOATS0 UNSET0 RUNS0 RUNS> PEN LINE? LINE-X LINE-W AFTER-BLANK? TRAIL SHIFTED-BY B-RUN B-TO B-W B-PEN B-BLANK B-FROM BASE1 DECOS0 ITEM# WAIT0
HOST-H RAISED-BY ;
\ Y: here goes the next, if the margins M+ and M- come to it. CX CW: left and width of the block we are in, HOST-NODE its node
\ PEN: how far the line is; LINE? it has begun, at LINE-X, LINE-W wide. BLANK?: a blank more does not count, TRAIL its width
\ SHIFTED-BY: letters go up by this, for sup; RAISED-BY: the same, but the line does not mind. HOST-H: the block's height inside, if it is known
\ B-: where the line can be broken. BASE1: base line of the last line
70 CONSTANT /NOW
VARIABLE APART                     \ the margins of the next box do not join those of what is in it
VARIABLE HIGH-IS                   \ 0, or how high the next box is, with its border
VARIABLE FITTED   -1 FITTED !      \ too wide boxes get narrower
VARIABLE 'PICTURE                  \ ( node -- w h ) of the picture itself in pixels of CSS, 0 0 if not known
: NO-PICTURE DROP 0 0 ;   ' NO-PICTURE 'PICTURE !

\ --- lengths of the style in STY ---
: STYLE-AT ( n -- ) STYLE-OF STY ! ;
: DISPLAY-OF    ( n -- display ) STYLE-OF .SHOW + C@ ;
: FLOWS?   ( n -- f ) STYLE-OF DUP .SHOW + C@ 0= 0= SWAP .PLACE + C@ 2 4 WITHIN 0= AND ;       \ is it to be seen, and in the flow?
: PART-OF-LINE     ( value whole -- n ) OVER C000 < IF DROP 4000 - ELSE OVER FFFD > IF 2DROP 0 ELSE SWAP E000 - SWAP 640 SCALE THEN THEN ;
: LEN      ( prop -- n ) SW@ CW @ PART-OF-LINE ;       \ percent are of the width of the block we are in; 0 if it is auto
: FIXED?   ( prop -- f ) SW@ C000 < ;
: GIVEN?   ( prop -- f ) SW@ FFFE < ;
: SHIFTS?  ( -- f ) .MOVE STY @ + @ 40004000 = 0= ;
VARIABLE SORT?                     \ the order of painting is not that of the page, or something is cut off
: ?SORT    ( -- ) .PLACE S@ .HOW S@ 44 AND OR SHIFTS? OR .OPAQUE S@ FF < OR IF -1 SORT? ! THEN ;
: BORDER-W ( side -- n ) .BORDER + S@ DUP 80 AND IF 7F AND ELSE DROP 0 THEN ;     \ 0 top, 1 right, 2 bottom, 3 left
: PADDED   ( side -- n ) DUP BORDER-W SWAP 2* .PADDING + LEN 0 MAX + ;            \ with the border
: PADS-X   ( -- n ) 1 PADDED 3 PADDED + ;
: PADS-Y   ( -- n ) 0 PADDED 2 PADDED + ;
: MARGIN   ( side -- n ) 2* .MARGIN + LEN ;
: OUTSIDE  ( w -- w' ) \ a width or height as given, to that with the border
  .HOW S@ 1 AND 0= IF PADS-X + ELSE PADS-X MAX THEN ;
: CLAMPED  ( w -- w ) \ with min-width and max-width; w with the border
  .MAX-WIDE GIVEN? IF .MAX-WIDE LEN OUTSIDE MIN THEN  .MIN-WIDE GIVEN? IF .MIN-WIDE LEN OUTSIDE MAX THEN ;
: HIGH?    ( prop -- f ) SW@ DUP C000 <  SWAP FFFE < HOST-H @ 0= 0= AND OR ;       \ percent only if we know of what
: ROW-HIGH     ( prop -- n ) \ the same for a height; 0 if it is not given
  DUP HIGH? IF SW@ HOST-H @ PART-OF-LINE .HOW S@ 1 AND 0= IF PADS-Y + ELSE PADS-Y MAX THEN ELSE DROP 0 THEN ;
: RATIO-H  ( w -- h ) \ border-box height from border-box width and .RATIO (nonzero)
  .HOW S@ 1 AND IF 400 .RATIO SW@ SCALE PADS-Y MAX ELSE PADS-X - 0 MAX 400 .RATIO SW@ SCALE PADS-Y + THEN
  .MAX-HIGH HIGH? IF .MAX-HIGH ROW-HIGH MIN THEN  .MIN-HIGH ROW-HIGH MAX ;
: RATIO-W  ( h -- w ) \ border-box width from border-box height and .RATIO (nonzero)
  .HOW S@ 1 AND IF .RATIO SW@ 400 SCALE PADS-X MAX ELSE PADS-Y - 0 MAX .RATIO SW@ 400 SCALE PADS-X + THEN CLAMPED ;

\ --- letters of the style in STY ---
VARIABLE FACE#   VARIABLE SIZE#   VARIABLE TALL#   VARIABLE UP#  \ from the base line to the top of the letters, of the line
VARIABLE UP-LINE   VARIABLE DOWN-LINE
: LETTERS-OF  ( -- )
  .FACE S@ FACE# !  .SIZE SW@ 8 + 4 RSHIFT 1 MAX SIZE# !
  FACE# @ SIZE# @ TALL-AS TALL# !  FACE# @ SIZE# @ RISE UP# !
  .LEAD SW@ DUP 0= IF DROP TALL# @ ELSE DUP 8000 < 0= IF 7FFF AND .SIZE SW@ 1000 SCALE THEN THEN                ( height )
  DUP TALL# @ - 1000 + 2 / 800 - UP# @ +  DUP UP-LINE !  - DOWN-LINE ! ;
: WIDTH-OF ( c -- w ) FACE# @ SIZE# @ ADVANCE ;

\ --- floats: side, the x where they end, from y, to y ---
CREATE FLOATS 1000 ALLOT   VARIABLE #FLOATS
: LEFT-AT  ( y -- x ) \ where the place between the floats begins
  CX @ SWAP  #FLOATS @ FLOATS0 @ - FOR R@ FLOATS0 @ + 1- 10 * FLOATS +                ( x y float )
    DUP @ 1 = IF 2DUP 8 + @ < 0= >R 2DUP C + @ < R> AND IF 4 + @ ROT MAX SWAP ELSE DROP THEN ELSE DROP THEN NEXT DROP ;
: RIGHT-AT ( y -- x )
  CX @ CW @ + SWAP  #FLOATS @ FLOATS0 @ - FOR R@ FLOATS0 @ + 1- 10 * FLOATS +
    DUP @ 2 = IF 2DUP 8 + @ < 0= >R 2DUP C + @ < R> AND IF 4 + @ ROT MIN SWAP ELSE DROP THEN ELSE DROP THEN NEXT DROP ;
: FLOATS-END ( y sides -- y' ) \ below the floats of 1: the left, 2: the right, 3: both
  SWAP #FLOATS @ FLOATS0 @ - FOR R@ FLOATS0 @ + 1- 10 * FLOATS +  ROT 2DUP SWAP @ AND IF ROT ROT C + @ MAX ELSE ROT ROT DROP THEN NEXT NIP ;
: NEXT-FLOAT-END ( y -- y' ) \ the first end after y, or y
  0 #FLOATS @ FLOATS0 @ - FOR R@ FLOATS0 @ + 1- 10 * FLOATS + C + @                   ( y best end )
    >R OVER R@ < IF DUP 0= OVER R@ > OR IF DROP R@ THEN THEN R> DROP NEXT  ?DUP IF NIP THEN ;

\ --- margins: they join until something stands between them. Boxes that have no place yet wait on a list ---
CREATE UNSET DEEPEST 4 + 4 * ALLOT   VARIABLE #UNSET
: MARGIN+  ( n -- ) DUP 0< IF M- @ MIN M- ! ELSE M+ @ MAX M+ ! THEN ;
: HERE-Y   ( -- y ) Y @ M+ @ + M- @ + ;
CREATE WAITS 100 ALLOT   VARIABLE #WAITS        \ floats in such boxes: node, CX, CW, HOST-NODE
VARIABLE 'FLOAT                    \ ( node -- )
: WAIT     ( n -- ) #WAITS @ 10 * WAITS + CX 4 + OVER 8 + 8 CELLS>  CX @ OVER 4 + ! ! 1 #WAITS +! ;
: SETTLE   ( -- ) \ what comes now stands here
  HERE-Y Y !  0 M+ ! 0 M- !
  BEGIN #UNSET @ UNSET0 @ > WHILE -1 #UNSET +!  Y @ #UNSET @ 4 * UNSET + @ 4 + ! REPEAT
  #WAITS @ WAIT0 @ > IF 'FLOAT @ EXECUTE THEN ;
: UNSET,   ( rec -- ) #UNSET @ DEEPEST 3 + > IF SETTLE Y @ SWAP 4 + ! ELSE #UNSET @ 4 * UNSET + ! 1 #UNSET +! THEN ;

\ --- a line: its parts of 28 bytes wait until it is full ---
\ 0 node, 4 from, 8 to, C x, 10 width, 14 up, 18 down: how high the line has to be for it, 1C its top from the base line, 20 kind:
\ 0 letters of the text from .. to; 1 records from .. to, laid out apart; 2 box of an element in the line. 24 of that: it goes on;
\ of 1: 1 at the top of the line, 2 at the bottom
400 CONSTANT RUNS#
VARIABLE RUNS                      \ room for them, and for some that go to the next line
: RUN-AT ( i -- a ) 28 * RUNS @ + ;
: LAST-RUN ( -- a ) RUNS> @ 1- RUN-AT ;
: RUNS?    ( -- f ) RUNS> @ RUNS0 @ > ;
: NO-BREAK ( -- ) -1 B-RUN ! ;
CREATE DECOS DEEPEST 4 + 4 * ALLOT   VARIABLE #DECOS        \ elements in the line that have a box, and are open
: FRESH-LINE ( -- ) RUNS0 @ RUNS> !  0 PEN !  0 LINE? !  -1 AFTER-BLANK? !  0 TRAIL !  NO-BREAK ;
: HOST-LETTERS ( -- ) HOST-NODE @ STYLE-AT LETTERS-OF ;
: START-LINE ( -- )
  LINE? @ 0= IF SETTLE  -1 LINE? !  Y @ LEFT-AT DUP LINE-X !  Y @ RIGHT-AT SWAP - 0 MAX LINE-W ! THEN ;
VARIABLE BASELINE   VARIABLE UPMOST   VARIABLE DOWNMOST   VARIABLE DX   VARIABLE USED
VARIABLE RN-AT                        \ the part we look at
: RN.       ( offset -- n ) RN-AT @ + @ ;
: RN!       ( n offset -- ) RN-AT @ + ! ;
: PART#    ( i -- ) RUNS0 @ + RUN-AT RN-AT ! ;
: STRUT?   ( n -- f ) \ do the letters of the block itself count? Not on old pages, if there are others
  QUIRKS @ IF FOR R@ 1- PART# 20 RN. 2 < 10 RN. AND IF R> DROP 0 EXIT THEN NEXT ELSE DROP THEN -1 ;
: HEIGHTS  ( n -- ) \ of the first n parts
  DUP STRUT? IF UP-LINE @ DOWN-LINE @ ELSE -1000 DUP THEN DOWNMOST ! UPMOST !
  DUP FOR R@ 1- PART#  20 RN. 2 < 24 RN. 0= AND IF 14 RN. UPMOST @ MAX UPMOST !  18 RN. DOWNMOST @ MAX DOWNMOST ! THEN NEXT
  FOR R@ 1- PART#  20 RN. 1 = IF  14 RN. 18 RN. +                                         \ those at the top or the bottom
      24 RN. 1 = IF DUP UPMOST @ - DOWNMOST @ MAX DOWNMOST ! THEN  24 RN. 2 = IF DUP DOWNMOST @ - UPMOST @ MAX UPMOST ! THEN DROP THEN NEXT ;
: TOP-OF   ( -- y ) \ of this part
  24 RN. 1 = IF Y @ 14 RN. + ELSE 24 RN. 2 = IF BASELINE @ DOWNMOST @ + 18 RN. - ELSE BASELINE @ THEN THEN 1C RN. + ;
: OUT-PART ( -- )
  20 RN. 1 = IF 4 RN. 8 RN. C RN. DX @ + TOP-OF MOVED EXIT THEN
  0 RN. STYLE-OF .HIDDEN + C@ IF EXIT THEN
  20 RN. 2 = IF 24 RN. IF USED @ C RN. - 10 RN! THEN
    0 RN. 0 BASELINE @ 1C RN. + C RN. DX @ + 10 RN. RECORD,  14 RN. 18 RN. + OVER C + !  LAID> @ SWAP 10 + ! EXIT THEN
  4 RN. 8 RN. < IF 0 RN. 1 BASELINE @ 1C RN. + C RN. DX @ + 10 RN. RECORD,  4 RN. OVER C + !  8 RN. 4 RN. - SWAP 10 + ! THEN ;
: OUT-LINE ( n -- ) \ the first n parts are a line, USED wide
  STY @ >R HOST-LETTERS  DUP HEIGHTS  Y @ UPMOST @ + BASELINE !
  .ALIGN S@ DUP 0= IF ELSE LINE-W @ USED @ - 0 MAX SWAP 1 > IF 2 / THEN THEN LINE-X @ + DX !
  0 BEGIN 2DUP > WHILE DUP PART# OUT-PART 1+ REPEAT 2DROP
  BASELINE @ DUP BASE1 ! DOWNMOST @ + Y !  0 LINE? !  R> STY ! LETTERS-OF ;
: PART+    ( node from to w kind -- ) \ one more at PEN
  RUNS> @ RUNS# 1- > IF RUNS? IF PEN @ TRAIL @ - USED ! RUNS> @ RUNS0 @ - OUT-LINE FRESH-LINE START-LINE THEN THEN
  RUNS> @ RUNS# 1- MIN RUN-AT RN-AT !  RN-AT @ RUNS @ - 28 / 1+ RUNS> !
  20 RN! 10 RN! 8 RN! 4 RN! 0 RN!  PEN @ C RN!  0 24 RN!
  UP-LINE @ SHIFTED-BY @ + 14 RN!  DOWN-LINE @ SHIFTED-BY @ - 18 RN!  UP# @ SHIFTED-BY @ + RAISED-BY @ + NEGATE 1C RN! ;
: OPEN-DECO ( node -- ) \ the box of an element in the line
  STY @ >R DUP STYLE-AT LETTERS-OF  DUP 0 0 0 2 PART+  1 24 RN!
  0 PADDED UP# @ + SHIFTED-BY @ + DUP RAISED-BY @ + NEGATE 1C RN!  14 RN!  TALL# @ UP# @ - 2 PADDED + SHIFTED-BY @ - 18 RN!  DROP  R> STY ! LETTERS-OF ;
: REOPEN   ( n -- ) \ the first n of them, in a new line
  0 BEGIN 2DUP > WHILE DUP DECOS0 @ + 4 * DECOS + @ OPEN-DECO 1+ REPEAT 2DROP ;
: END-LINE ( -- )
  LINE? @ IF PEN @ TRAIL @ - USED !  RUNS? IF LAST-RUN RN-AT ! 20 RN. 0= IF 10 RN. TRAIL @ - 10 RN! THEN THEN  RUNS> @ RUNS0 @ - OUT-LINE THEN  FRESH-LINE  #DECOS @ DECOS0 @ - REOPEN ;
: NEW-LINE ( -- ) START-LINE END-LINE ;                  \ also an empty one
: MARKED     ( blank -- ) \ here the line may be broken; the blank is not needed then
  RUNS? IF RUNS> @ 1- DUP B-RUN ! RUN-AT RN-AT !  B-BLANK !  8 RN. B-TO !  10 RN. B-W !  PEN @ B-PEN !  0 B-FROM ! ELSE DROP THEN ;
VARIABLE KEPT   VARIABLE MOVED-BY
: BREAK-LINE ( -- ) \ there. What comes after goes behind the parts and back again
  B-PEN @ DUP USED !  B-BLANK @ + MOVED-BY !  0 KEPT !
  RUNS# RUN-AT  B-RUN @ RUN-AT RN-AT !  B-FROM @ IF  RN-AT @ OVER 28 CELLS>  1 KEPT !
    B-FROM @ OVER 4 + !  10 RN. B-W @ - B-BLANK @ - OVER 10 + !  C RN. B-W @ + B-BLANK @ + OVER C + ! THEN DROP
  20 RN. 0= IF B-TO @ 8 RN! B-W @ 10 RN! THEN
  RUNS> @ B-RUN @ - 1-  B-RUN @ 1+ RUN-AT  KEPT @ RUNS# + RUN-AT  ROT DUP KEPT +!  28 * CELLS>
  PEN @ >R  AFTER-BLANK? @ >R  TRAIL @ >R  B-RUN @ 1+ RUNS0 @ - OUT-LINE  FRESH-LINE
  #DECOS @ DECOS0 @ -  KEPT @ FOR RUNS# R@ + 1- RUN-AT RN-AT !  20 RN. 2 = 24 RN. AND IF 1- THEN NEXT REOPEN
  0 BEGIN DUP KEPT @ < WHILE  DUP RUNS# + RUN-AT RN-AT !  C RN. MOVED-BY @ - C RN!
    RN-AT @ RUNS> @ RUN-AT 28 CELLS>  RUNS> @ 1+ RUNS# MIN RUNS> !  1+ REPEAT DROP
  R> TRAIL !  R> AFTER-BLANK? !  R> MOVED-BY @ - PEN !  START-LINE ;

\ --- letters into the line ---
1C PAGE-ROOM WHAT-TEXT           \ kept aside too while waiting floats are laid out
WHAT-TEXT CONSTANT TEXT-NODE   WHAT-TEXT 4 + CONSTANT SPACES-OF   WHAT-TEXT 8 + CONSTANT T>   WHAT-TEXT C + CONSTANT WW   WHAT-TEXT 10 + CONSTANT CAPITALS
: WRAPS?   ( -- f ) SPACES-OF @ DUP 0= SWAP 3 < 0= OR ;
: PUT-TEXT      ( from to w -- )
  DUP >R  RUNS? IF LAST-RUN RN-AT !  0 RN. TEXT-NODE @ = 20 RN. 0= AND ELSE 0 THEN IF
    RN-AT @ 10 + +!  8 RN!  RUNS> @ 1- B-RUN @ = B-FROM @ 0= AND IF B-FROM ! ELSE DROP THEN
  ELSE >R >R TEXT-NODE @ SWAP R> R> 0 PART+ THEN  R> PEN +! ;
: TOO-WIDE? ( w -- f ) PEN @ + LINE-W @ > ;
: MAKE-ROOM ( w -- ) \ for something so wide
  START-LINE BEGIN DUP TOO-WIDE? WHILE
    B-RUN @ 0< 0= IF BREAK-LINE ELSE
    RUNS? 0= Y @ NEXT-FLOAT-END Y @ > AND IF Y @ NEXT-FLOAT-END Y !  0 LINE? ! START-LINE ELSE DROP EXIT THEN THEN REPEAT DROP ;
: A-WORD   ( from to w -- ) DUP MAKE-ROOM PUT-TEXT  0 AFTER-BLANK? !  0 TRAIL ! ;
: A-BLANK  ( from to -- )
  AFTER-BLANK? @ IF 2DROP EXIT THEN
  RUNS? IF LAST-RUN RN-AT !  0 RN. TEXT-NODE @ = 20 RN. 0= AND ELSE 0 THEN 0= IF OVER TEXT-NODE @ SWAP DUP 0 0 PART+ THEN
  NIP 20 WIDTH-OF  WRAPS? IF DUP MARKED THEN  DUP TRAIL !  -1 AFTER-BLANK? !
  LAST-RUN RN-AT !  DUP 10 RN. + 10 RN!  PEN +!  8 RN! ;
: BLANK-W    ( c -- f ) 21 < ;
: ALONE?   ( c -- f ) 2E80 FFA0 WITHIN ;                  \ Chinese and the like: a line may be broken beside each
: AS-SHOWN ( c -- c' ) \ with text-transform; CAPITALS 3 is for the first letter of a word
  CAPITALS @ IF DUP LETTER? IF CAPITALS @ 2 = IF LOW ELSE CAPITALS @ 1 = WW @ 0= OR IF UPC THEN THEN THEN THEN
  DUP EMOJI# DUP 0< IF DROP DUP F000 F900 WITHIN OVER FFFF > OR IF DROP FFFF THEN ELSE NIP F000 + THEN ;   \ emoji of letters.fth; no font here has the rest, see BOXED?
: UNDRAWN? ( c -- f ) \ what only says how the one before it is to look, or where a line may end
  DUP 200B < IF AD = EXIT THEN  DUP 2010 < OVER FE00 FE10 WITHIN OR OVER FEFF = OR OVER 1F3FB 1F400 WITHIN OR SWAP E0000 E1000 WITHIN OR ;
: LETTERS> ( -- ) \ a word from T>
  T> @ DUP  0 WW !                                                                     ( start here )
  BEGIN DUP STOP @ < WHILE
    DUP CHAR+ DUP BLANK-W OVER AND IF 2DROP  SWAP OVER WW @ A-WORD T> ! EXIT THEN        ( start here next c )
    DUP ALONE? WW @ AND IF 2DROP  SWAP OVER WW @ A-WORD T> ! WRAPS? IF 0 MARKED THEN EXIT THEN
    DUP 0= OVER UNDRAWN? OR IF 0 ELSE DUP AS-SHOWN WIDTH-OF THEN                       ( start here next c w )
    DUP WW @ + CW @ > FITTED @ AND WRAPS? AND WW @ AND IF 2DROP DROP SWAP OVER WW @ A-WORD T> ! 0 MARKED EXIT THEN
    WW +!  DUP 2D = OVER 2013 2015 WITHIN OR >R OVER T> @ - 1 > R> AND SWAP DUP ALONE? SWAP 200B = OR OR IF
      NIP SWAP OVER WW @ A-WORD T> ! WRAPS? IF 0 MARKED THEN EXIT THEN
    NIP REPEAT  SWAP OVER WW @ A-WORD T> ! ;
: LINE-END ( from to -- ) 2DROP NEW-LINE ;
: STRING   ( a u how -- ) \ into the lines, as letters of TEXT-NODE and the style in STY
  HOW !  OVER + STOP !  T> !  LETTERS-OF  .SPACES S@ SPACES-OF !  .CAPITALS S@ CAPITALS !
  BEGIN T> @ STOP @ < WHILE  BREATH
    T> @ DUP CHAR+ DUP BLANK-W OVER AND IF                                               ( from to c )
      OVER T> !
      SPACES-OF @ DUP 1 = SWAP 3 = OR IF
        DUP A = IF DROP LINE-END ELSE
        START-LINE 0 AFTER-BLANK? !
        9 = IF 2DROP  20 WIDTH-OF 8 * PEN @ OVER MOD - PEN +!  0 0 0 0 0 PART+ ELSE 20 WIDTH-OF PUT-TEXT  WRAPS? IF 0 MARKED THEN THEN THEN
      ELSE A = SPACES-OF @ 4 = AND IF LINE-END ELSE A-BLANK THEN THEN
    ELSE 2DROP DROP LETTERS> THEN REPEAT ;
: TEXT-IN     ( n -- ) DUP TEXT-NODE !  DUP STYLE-AT  DUP TEXT-OF ROT FLAGS-OF 1 AND STRING ;

\ --- how wide is it? The least, where nothing but a word fits in a line, and the most, with all in one line ---
VARIABLE M-PEN   VARIABLE M-MOST   VARIABLE M-WORD   VARIABLE M-LEAST   VARIABLE M-TRAIL
VARIABLE BUDGET                    \ letters we may still measure: elements in each other measure again and again
VARIABLE 'M-WALK                   \ ( first end -- )
: M-BREAK  ( -- ) M-WORD @ M-LEAST @ MAX M-LEAST !  0 M-WORD ! ;
: M-END    ( -- ) M-BREAK  M-PEN @ M-TRAIL @ - M-MOST @ MAX M-MOST !  0 M-PEN !  -1 AFTER-BLANK? !  0 M-TRAIL ! ;
: M-ADD    ( w -- ) DUP M-PEN +! M-WORD +! ;
: M-BLANK  ( -- ) 20 WIDTH-OF DUP M-PEN +!  WRAPS? IF M-TRAIL ! M-BREAK ELSE M-WORD +! THEN  -1 AFTER-BLANK? ! ;
: M-LETTER ( c -- )
  DUP BLANK-W IF SPACES-OF @ DUP 1 = SWAP 2 > OR IF A = IF M-END EXIT THEN  SPACES-OF @ 4 = AFTER-BLANK? @ AND 0= IF M-BLANK THEN
    ELSE DROP AFTER-BLANK? @ 0= IF M-BLANK THEN THEN EXIT THEN
  DUP UNDRAWN? IF DROP EXIT THEN  0 AFTER-BLANK? !  0 M-TRAIL !
  DUP ALONE? IF M-BREAK THEN  DUP AS-SHOWN WIDTH-OF DUP WW ! M-ADD  DUP 2D = SWAP ALONE? OR WRAPS? AND IF M-BREAK THEN ;
: M-STRING ( a u how -- )
  OVER NEGATE BUDGET +!  BUDGET @ 0< IF 2DROP DROP 100 M-ADD EXIT THEN
  LETTERS-OF .SPACES S@ SPACES-OF !  .CAPITALS S@ CAPITALS !  0 WW !  ['] M-LETTER DECODED ;
: ATTR#    ( n name u default -- n ) \ a number; not below 0
  >R ATTR-OF IF DUP IF OVER C@ 30 3A WITHIN ELSE 0 THEN IF ['] A-NUMBER READING-IT 3E8 / R> DROP ELSE 2DROP R> THEN ELSE R> THEN ;
: TYPE?    ( n str u -- f ) ROT S" type" ATTR-OF IF 2SWAP IS? ELSE 2DROP 0 THEN ;

\ --- pictures and forms ---
VARIABLE PW   VARIABLE PH   VARIABLE RW   VARIABLE RH           \ size here; that of the picture itself, in pixels of CSS, 0 0 if not known
: BY-RATIO ( -- ) .RATIO SW@ ?DUP IF PW @ 400 ROT SCALE PH ! EXIT THEN  RW @ IF PW @ RH @ RW @ SCALE PH ! THEN ;
: NO-WIDER ( w auto? -- ) OVER PW @ < IF SWAP PW ! IF BY-RATIO THEN ELSE 2DROP THEN ;
: PICTURE-SIZE ( n -- w h )
  DUP TAG-OF IN{ canvas video } 1 AND >R  DUP S" width" 12C R@ * ATTR# RW !  DUP S" height" 96 R> * ATTR# RH !
  RW @ 0= RH @ 0= OR  .HIGH HIGH? .WIDE GIVEN? AND 0= AND IF DUP 'PICTURE @ EXECUTE RH ! RW ! THEN
  .HIGH HIGH? IF .HIGH ROW-HIGH PADS-Y - ELSE -1 THEN PH !  .WIDE GIVEN? IF .WIDE LEN OUTSIDE PADS-X - ELSE -1 THEN PW !
  PW @ 0< IF PH @ 0< IF RW @ ZOOM @ * PW !  RH @ ZOOM @ * PH !  RW @ 0= IF TAG-OF T svg = IF SIZE# @ DUP PW ! PH ! THEN ELSE DROP THEN
      ELSE DROP .RATIO SW@ ?DUP IF PH @ SWAP 400 SCALE ELSE RH @ IF PH @ RW @ RH @ SCALE ELSE PH @ THEN THEN PW ! THEN
    ELSE DROP PH @ 0< IF 0 PH ! BY-RATIO THEN THEN
  .MAX-WIDE GIVEN? IF .MAX-WIDE LEN OUTSIDE PADS-X - .HIGH HIGH? 0= NO-WIDER THEN
  .MAX-HIGH FIXED? IF .MAX-HIGH ROW-HIGH PADS-Y - DUP PH @ < IF PH !  .WIDE GIVEN? 0= IF .RATIO SW@ ?DUP IF PH @ SWAP 400 SCALE PW ! ELSE RH @ IF PH @ RW @ RH @ SCALE PW ! THEN THEN THEN ELSE DROP THEN THEN
  FITTED @ IF CW @ PADS-X - 0 MAX -1 NO-WIDER THEN  PW @ PH @ ;
\ Keep password glyph records independent of the source text. The paint list
\ can retain this constant string; only its length varies with the input.
CREATE PASSWORD-MASK 100 ALLOT
: MASK-INIT ( -- ) PASSWORD-MASK 100 FOR 2A OVER C! 1+ NEXT DROP ; MASK-INIT
VARIABLE MASK#
: MASK-LETTER ( c -- ) DROP MASK# @ 1+ FF MIN MASK# ! ;
: MASKED-VALUE ( n a u -- a u )
  ROT S" password" TYPE? IF 0 MASK# ! 2 ['] MASK-LETTER DECODED PASSWORD-MASK MASK# @ THEN ;
: VALUE-OF ( n -- a u ) \ what stands in the input. =v is from a program, see D-VALUE!
  DUP S" checkbox" TYPE? OVER S" radio" TYPE? OR IF CHECKED? IF S" x" ELSE S" " THEN EXIT THEN
  DUP S" =v" ATTR-OF IF MASKED-VALUE EXIT THEN
  DUP S" value" ATTR-OF IF MASKED-VALUE EXIT THEN  DUP S" placeholder" ATTR-OF IF ROT DROP EXIT THEN
  DUP S" submit" TYPE? IF DROP S" Submit" EXIT THEN  S" reset" TYPE? IF S" Reset" ELSE S" " THEN ;
: BUTTON?  ( n -- f ) DUP S" submit" TYPE? OVER S" button" TYPE? OR SWAP S" reset" TYPE? OR ;
: LINE-H   ( -- n ) UP-LINE @ DOWN-LINE @ + ;
: ALONE-M  ( xt -- least most ) \ of what it measures
  M-PEN @ >R M-MOST @ >R M-WORD @ >R M-LEAST @ >R M-TRAIL @ >R AFTER-BLANK? @ >R
  0 M-PEN ! 0 M-MOST ! 0 M-WORD ! 0 M-LEAST ! 0 M-TRAIL ! -1 AFTER-BLANK? !  EXECUTE M-END  M-LEAST @ M-MOST @
  R> AFTER-BLANK? ! R> M-TRAIL ! R> M-LEAST ! R> M-WORD ! R> M-MOST ! R> M-PEN ! ;
VARIABLE WHICH                     \ the node ALONE-M is for
: M-VALUE  ( -- ) WHICH @ VALUE-OF 2 M-STRING ;
: M-OPTIONS ( -- ) WHICH @ DUP NEXT-OF SWAP BEGIN 2DUP > WHILE DUP TAG-OF T #text = IF DUP TEXT-OF 0 M-STRING M-END THEN 1+ REPEAT 2DROP ;
: FORM-SIZE ( n -- w h )
  LETTERS-OF  DUP WHICH !  DUP TAG-OF
  DUP T textarea = IF DROP  DUP S" cols" 14 ATTR# 30 WIDTH-OF *  SWAP S" rows" 2 ATTR# LINE-H * ELSE
  T select = IF DROP ['] M-OPTIONS ALONE-M NIP 14 ZOOM @ * + LINE-H ELSE
  DUP BUTTON? IF DROP ['] M-VALUE ALONE-M NIP ELSE S" size" 14 ATTR# SIZE# @ * 8D 100 SCALE THEN LINE-H THEN THEN
  .HIGH HIGH? IF DROP .HIGH ROW-HIGH PADS-Y - THEN  .WIDE GIVEN? IF NIP .WIDE LEN OUTSIDE PADS-X - SWAP THEN
  SWAP .MAX-WIDE GIVEN? IF .MAX-WIDE LEN OUTSIDE PADS-X - MIN THEN  FITTED @ IF CW @ PADS-X - 0 MAX MIN THEN SWAP ;
: PICTURE? ( n -- f ) TAG-OF IN{ img svg embed canvas video } ;
: FORM?    ( n -- f ) TAG-OF IN{ input select textarea } ;
: REPLACED? ( n -- f ) TAG-OF IN{ img svg embed canvas video input select textarea } ;
: OWN-SIZE ( n -- w h ) DUP PICTURE? IF PICTURE-SIZE ELSE FORM-SIZE THEN ;
: LIKE-LETTERS? ( n -- f ) \ a picture of which we know nothing: its alt text
  DUP TAG-OF T img = IF DUP STYLE-AT DUP PICTURE-SIZE OR IF DROP 0 ELSE
    S" alt" ATTR-OF IF NIP 0= 0= ELSE -1 THEN THEN ELSE DROP 0 THEN ;  \ empty alt is a zero-size replaced box

\ --- elements measured: with the border, without margins. STY is that of the element ---
VARIABLE 'M-TABLE   VARIABLE 'M-FLEX         \ ( n -- ) to M-LEAST and M-MOST
VARIABLE M-DEPTH
: M-INSIDE ( -- )
  WHICH @  DUP TAG-OF T #text = IF DUP TEXT-OF ROT FLAGS-OF 1 AND M-STRING EXIT THEN
  DUP DISPLAY-OF DUP @TABLE = SWAP @INLINE-TABLE = OR IF 'M-TABLE @ EXECUTE EXIT THEN
  DUP DISPLAY-OF B D WITHIN .FLEX S@ 1 AND 0= AND IF 'M-FLEX @ EXECUTE EXIT THEN
  DUP CHILD SWAP NEXT-OF 'M-WALK @ EXECUTE ;
: MEASURE-IN ( n -- least most ) \ whatever width it should have
  M-DEPTH @ 20 > IF DROP 0 100 EXIT THEN  1 M-DEPTH +!
  HOST-H @ >R 0 HOST-H !  DUP >R WHICH ! ['] M-INSIDE ALONE-M  R> R> HOST-H ! STYLE-AT  PADS-X + SWAP PADS-X + SWAP  -1 M-DEPTH +! ;
: MEASURE  ( n -- least most )
  DUP STYLE-AT  DUP REPLACED? IF OWN-SIZE DROP PADS-X + DUP EXIT THEN
  .WIDE FIXED? IF DROP .WIDE LEN OUTSIDE CLAMPED DUP EXIT THEN
  .WIDE GIVEN? 0= .HIGH FIXED? AND .RATIO SW@ AND IF DROP .HIGH ROW-HIGH RATIO-W DUP EXIT THEN
  MEASURE-IN CLAMPED SWAP CLAMPED SWAP ;
: MARGINS-X ( -- n ) 1 MARGIN 3 MARGIN + ;
: M-TEXT   ( n -- ) DUP STYLE-AT DUP TEXT-OF ROT FLAGS-OF 1 AND M-STRING ;
: M-ONE    ( n -- )
  BREATH  DUP TAG-OF  DUP T #text = IF DROP M-TEXT EXIT THEN
  DUP 4 < IF 2DROP EXIT THEN  T br = IF DROP M-END EXIT THEN  DUP STYLE-AT
  .SHOW S@ 0= IF DROP EXIT THEN
  .SHOW S@ @CONTENTS = IF DUP CHILD SWAP NEXT-OF 'M-WALK @ EXECUTE EXIT THEN
  OUT? IF DROP EXIT THEN
  DUP LIKE-LETTERS? IF S" alt" ATTR-OF IF 2 M-STRING THEN EXIT THEN
  .SHOW S@ @INLINE = .FLOAT S@ 0= AND OVER REPLACED? 0= AND IF
    MARGINS-X PADS-X + M-ADD  DUP CHILD SWAP NEXT-OF 'M-WALK @ EXECUTE EXIT THEN
  .FLOAT S@ 0= .SHOW S@ DUP @INLINE = OVER @INLINE-BLOCK = OR SWAP B > OR 0= AND IF           \ a block
    M-END  MEASURE MARGINS-X TUCK + M-MOST @ MAX M-MOST !  + M-LEAST @ MAX M-LEAST ! EXIT THEN
  M-BREAK MEASURE MARGINS-X TUCK +  M-PEN +!  + M-LEAST @ MAX M-LEAST !  0 AFTER-BLANK? ! 0 M-TRAIL ! ;
: FLAT     ( first end xt -- ) \ only the texts in them
  >R SWAP BEGIN 2DUP > WHILE
    DUP TAG-OF T #text = IF DUP R@ EXECUTE 1+ ELSE  DUP TAG-OF 4 < IF 1+ ELSE  DUP DISPLAY-OF IF 1+ ELSE NEXT-OF THEN THEN THEN REPEAT 2DROP R> DROP ;
VARIABLE LEVEL#                    \ so many boxes are in each other: the stacks have an end
30 CONSTANT MAX-LEVELS
: GO-DEEPER   ( xt -- ) 1 LEVEL# +! EXECUTE -1 LEVEL# +! ;
: M-WALK   ( first end -- )
  LEVEL# @ MAX-LEVELS > IF ['] M-TEXT FLAT EXIT THEN
  1 LEVEL# +!  BEGIN 2DUP < WHILE >R DUP M-ONE NEXT-OF R> REPEAT 2DROP  -1 LEVEL# +! ;
' M-WALK 'M-WALK !
: FIT-W    ( n -- w ) \ width with the border of what is as wide as it needs; STY is set
  DUP STYLE-AT  DUP REPLACED? IF OWN-SIZE DROP PADS-X + EXIT THEN
  .WIDE GIVEN? IF DROP .WIDE LEN OUTSIDE ELSE .HIGH HIGH? .RATIO SW@ AND IF DROP .HIGH ROW-HIGH RATIO-W ELSE MEASURE CW @ MARGINS-X - MIN MAX THEN THEN CLAMPED  FITTED @ IF CW @ DUP MARGINS-X - MAX MIN THEN ;

\ --- boxes. What each needs until it is done is in a frame of 48 bytes ---
VARIABLE FR
: FR@      ( offset -- n ) FR @ + @ ;
: FR!      ( n offset -- ) FR @ + ! ;
: FR+      ( -- old roof ) FR @ ROOF @  48 BORROW FR ! ;
: FR-      ( old roof -- ) ROOF ! FR ! ;
VARIABLE 'WALK-NODES                     \ ( first end -- ) lay out these nodes
VARIABLE 'TABLE   VARIABLE 'FLEX   \ ( n -- ) the inside of them
: INSIDE   ( n -- )
  DUP TAG-OF T #text = IF TEXT-IN EXIT THEN                                               \ straight in a flex box
  DUP REPLACED? IF
      DUP PICTURE? IF DROP EXIT THEN
      DUP STYLE-AT  DUP OWN-SIZE NIP Y @ + >R
      DUP TAG-OF T input = OVER S" =v" HAS-ATTR? OR IF DUP TEXT-NODE ! VALUE-OF DUP IF 2 STRING ELSE 2DROP THEN ELSE DUP CHILD SWAP NEXT-OF 'WALK-NODES @ EXECUTE THEN
      END-LINE  R> Y @ MAX Y ! EXIT THEN
  LEVEL# @ MAX-LEVELS > 0= IF  DUP DISPLAY-OF DUP @TABLE = OVER @INLINE-TABLE = OR IF DROP 'TABLE @ GO-DEEPER EXIT THEN
    B D WITHIN IF 'FLEX @ GO-DEEPER EXIT THEN THEN
  DUP CHILD SWAP NEXT-OF 'WALK-NODES @ EXECUTE ;
: LIST?    ( n -- f ) TAG-OF IN{ ol ul menu dir } ;
80000000 CONSTANT NOWHERE
: MARK-OF  ( n -- ) \ the disc or number of a list item, once its inside is done; the record of its box is at C FR@
  DUP STYLE-AT  .MARK S@ 8 = IF DROP EXIT THEN
  C FR@ Y-OF NOWHERE = IF NEW-LINE THEN                                                 \ an empty one
  C FR@ 14 + BEGIN DUP LAID> @ U< IF DUP KIND-OF 1 = 0= ELSE 0 THEN WHILE 14 + REPEAT       \ its first letters
  DUP LAID> @ U< IF DUP Y-OF SWAP NODE-AT STYLE-AT LETTERS-OF UP# @ + ELSE DROP C FR@ Y-OF  OVER STYLE-AT LETTERS-OF  0 PADDED + UP-LINE @ + THEN
  OVER STYLE-AT LETTERS-OF UP# @ -                                                             ( n y )
  3 SWAP CX @ SIZE# @ 3 * 8 / - 0 RECORD,  ITEM# @ SWAP C + ! ;
: GIVEN-BY ( prop -- n ) \ top, right, bottom, left
  .INSET - DUP .INSET + SW@  SWAP 2 AND IF CW @ ELSE HOST-H @ THEN PART-OF-LINE ;
: EITHER   ( prop -- n ) \ from the start side, or up to the end side
  DUP GIVEN? IF GIVEN-BY ELSE .INSET - 4 XOR .INSET + DUP GIVEN? IF GIVEN-BY NEGATE ELSE DROP 0 THEN THEN ;
: PUSHED   ( rec -- ) \ what is in it goes where position: relative and transform say
  DUP Y-OF NOWHERE = SHIFTS? .PLACE S@ 1 = OR 0= OR IF DROP EXIT THEN  >R
  R@ LAID> @  .PLACE S@ 1 = IF .INSET 6 + EITHER .INSET EITHER ELSE 0 0 THEN                 ( from to dx dy )
  .MOVE 2 + SW@ R@ H-OF PART-OF-LINE +  SWAP .MOVE SW@ R> W-OF PART-OF-LINE + SWAP MOVED ;
: IN-CLOSE ( h -- h' ) \ overflow: hidden cuts what is more
  .HOW S@ 40 AND 0 FR@ DISPLAY-OF @TD = 0= AND 0= IF EXIT THEN
  3C FR@ .HIGH HIGH? OR .RATIO SW@ 0= 0= OR IF DROP 2C FR@ THEN  .MAX-HIGH HIGH? IF .MAX-HIGH ROW-HIGH MIN .MIN-HIGH ROW-HIGH MAX THEN ;
: BOX      ( n x w -- ) \ at Y; margins are up to who calls
  FR+ >R >R  8 FR! 4 FR! 0 FR!  APART @ 10 FR!  0 APART !  HIGH-IS @ 3C FR!  0 HIGH-IS !  HOST-H @ 40 FR!  RAISED-BY @ 44 FR!
  CX @ 14 FR!  CW @ 18 FR!  HOST-NODE @ 1C FR!  FLOATS0 @ 20 FR!  DECOS0 @ 24 FR!  ITEM# @ 30 FR!  SHIFTED-BY @ 34 FR!
  0 FR@ STYLE-AT  LAID> @ C FR!
  0 FR@  DUP PICTURE? 2 AND  NOWHERE 4 FR@ 8 FR@ RECORD, UNSET,
  0 PADDED DUP 10 FR@ OR IF SETTLE THEN Y +!  2 PADDED 28 FR!
  .MIN-HIGH ROW-HIGH .HIGH ROW-HIGH MAX
  .HIGH HIGH? 0= 3C FR@ 0= AND .RATIO SW@ 0= 0= AND 0 FR@ PICTURE? 0= AND 0 FR@ DISPLAY-OF @TD = 0= AND IF DROP 8 FR@ RATIO-H THEN
  0 FR@ DISPLAY-OF @TD = IF DROP 0 THEN  0 FR@ PICTURE? IF DROP 0 FR@ OWN-SIZE NIP PADS-Y + THEN  3C FR@ ?DUP IF NIP THEN 2C FR!
  .HOW S@ 42 AND 2 = .HIGH SW@ 4000 = .MAX-HIGH SW@ 4000 = OR AND 38 FR!                      \ retain clipped children for scrollHeight
  .HIGH HIGH? 3C FR@ OR .RATIO SW@ 0= 0= 0 FR@ DISPLAY-OF @TD = 0= AND OR IF 2C FR@ PADS-Y - 0 MAX ELSE 0 THEN HOST-H !  0 RAISED-BY !
  4 FR@ 3 PADDED + CX !  8 FR@ PADS-X - 0 MAX CW !  0 FR@ HOST-NODE !
  #DECOS @ DECOS0 !  0 SHIFTED-BY !  10 FR@ IF #FLOATS @ FLOATS0 ! THEN
  0 FR@ LIST? IF 0 FR@ S" start" 1 ATTR# 1- ITEM# ! THEN
  .INDENT SW@ 4000 -  FRESH-LINE PEN !
  38 FR@ 0= IF 0 FR@ INSIDE THEN  END-LINE
  0 FR@ DISPLAY-OF @TD = QUIRKS @ AND IF 0 M+ ! THEN
  10 FR@ IF SETTLE  Y @ 3 FLOATS-END Y !  FLOATS0 @ #FLOATS ! THEN
  0 FR@ DISPLAY-OF @ITEM = IF 0 FR@ MARK-OF THEN
  14 FR@ CX !  18 FR@ CW !  1C FR@ HOST-NODE !  20 FR@ FLOATS0 !  24 FR@ DECOS0 !  30 FR@ ITEM# !  34 FR@ SHIFTED-BY !  40 FR@ HOST-H !  44 FR@ RAISED-BY !
  28 FR@ 2C FR@ OR IF SETTLE THEN  0 FR@ STYLE-AT
  ?SORT  C FR@  DUP Y-OF NOWHERE = IF 0 ELSE Y @ 28 FR@ + OVER Y-OF - 2C FR@ MAX IN-CLOSE  2DUP SWAP Y-OF + Y ! THEN
  OVER C + !  LAID> @ OVER 10 + !  PUSHED  FRESH-LINE  R> R> FR- ;

: CROSSED  ( -- n ) \ align-items or its own align-self, in a flex column
  HOST-NODE @ STYLE-OF DUP .SHOW + C@ B D WITHIN OVER .FLEX + C@ 1 AND AND IF .SELF S@ ?DUP IF 1- NIP ELSE .CROSS + C@ THEN ELSE DROP 0 THEN ;
: BLOCK-W  ( n -- w ) \ with the border
  DUP DISPLAY-OF DUP @TABLE = SWAP @INLINE-TABLE = OR OVER REPLACED? OR .WIDE SW@ FFFE = OR CROSSED OR IF FIT-W EXIT THEN  DROP
  .WIDE GIVEN? IF .WIDE LEN OUTSIDE ELSE .HIGH HIGH? .RATIO SW@ AND IF .HIGH ROW-HIGH RATIO-W ELSE CW @ MARGINS-X - PADS-X MAX THEN THEN CLAMPED  FITTED @ IF CW @ DUP MARGINS-X - MAX MIN THEN ;
: AUTO?    ( side -- f ) 2* .MARGIN + SW@ AUTO = ;
: BLOCK-X  ( w -- x )
  CW @ SWAP - MARGINS-X - 0 MAX                                                        ( free )
  3 AUTO? IF 1 AUTO? IF 2 / THEN ELSE 1 AUTO? IF DROP 0 ELSE
    HOST-NODE @ STYLE-OF .ALIGN + C@ 3 = IF 2 / ELSE CROSSED DUP 1 = IF DROP 2 / ELSE 3 = 0= IF DROP 0 THEN THEN THEN THEN THEN  CX @ + 3 MARGIN + ;
: BESIDE-FLOATS ( x w fixed? -- x w ) \ a box with its own inside goes beside floats if it can, else below
  #WAITS @ WAIT0 @ > IF SETTLE THEN
  #FLOATS @ FLOATS0 @ = IF DROP EXIT THEN  SETTLE
  IF BEGIN Y @ RIGHT-AT Y @ LEFT-AT - OVER <  Y @ NEXT-FLOAT-END Y @ > AND WHILE Y @ NEXT-FLOAT-END Y ! REPEAT
    SWAP Y @ LEFT-AT MAX SWAP
  ELSE OVER + Y @ RIGHT-AT MIN SWAP Y @ LEFT-AT MAX SWAP OVER - 0 MAX THEN ;
: CLEAR-TO ( sides -- )
  ?DUP IF #WAITS @ WAIT0 @ > IF SETTLE THEN  HERE-Y SWAP FLOATS-END DUP HERE-Y > IF SETTLE Y ! ELSE DROP THEN THEN ;
: ITS-OWN? ( -- f ) \ do floats and margins of what is in it stay in it? Of STY
  .SHOW S@ DUP 5 = OVER B = OR OVER D = OR SWAP C = OR .HOW S@ 2 AND OR .FLEX S@ 20 AND OR HOST-NODE @ 0= OR  HOST-NODE @ DISPLAY-OF B D WITHIN OR ;
: IN-CELL? ( -- f ) QUIRKS @ HOST-NODE @ TAG-OF IN{ td th } AND ;
: FIRST?   ( n -- f ) HOST-NODE @ BEGIN 1+ 2DUP > WHILE DUP TAG-OF DUP 3 > SWAP T #text = IF DROP DUP BLANK-NODE? 0= THEN IF 2DROP 0 EXIT THEN REPEAT 2DROP -1 ;
: BLOCK    ( n -- )
  END-LINE  >R  R@ STYLE-AT  .CLEAR S@ CLEAR-TO  IN-CELL? IF R@ FIRST? ELSE 0 THEN 0= IF 0 MARGIN MARGIN+ THEN
  .SHOW S@ @ITEM = IF R@ S" value" ITEM# @ 1+ ATTR# ITEM# ! THEN
  R@ BLOCK-W  R@ STYLE-AT  DUP BLOCK-X SWAP                                                 ( x w )
  ITS-OWN? IF .WIDE GIVEN? .SHOW S@ @TABLE = OR R@ REPLACED? OR BESIDE-FLOATS -1 ELSE 0 THEN APART !
  R@ ROT ROT BOX  R> STYLE-AT 2 MARGIN MARGIN+ ;

\ --- what is laid out by itself, and then put somewhere ---
VARIABLE A-FROM   VARIABLE A-TO   VARIABLE A-H   VARIABLE A-BASE   VARIABLE A-W
: LAY-APART ( n w -- ) \ its records start at A-FROM; w with the border
  ROOF @ >R  /NOW BORROW DUP >R STATE-AT SWAP /NOW CELLS>  LAID> @ >R  DUP >R
  0 Y ! 0 M+ ! 0 M- ! 0 CX ! 0 SHIFTED-BY ! NOWHERE BASE1 !  #FLOATS @ FLOATS0 !  #UNSET @ UNSET0 !  RUNS> @ RUNS0 !  #DECOS @ DECOS0 !
  #WAITS @ WAIT0 !  -1 APART !  OVER HOST-NODE !  0 SWAP BOX  SETTLE  Y @ A-H !  BASE1 @ A-BASE !  LAID> @ A-TO !
  R> A-W !  R> A-FROM !  R> STATE-AT /NOW CELLS>  R> ROOF ! ;
VARIABLE FL-W   VARIABLE FL-H   VARIABLE FL-Y
: FLOAT-BOX    ( n -- )
  LINE? @ 0= #UNSET @ UNSET0 @ > AND #WAITS @ 10 < AND IF WAIT EXIT THEN
  >R  R@ STYLE-AT  R@ R@ FIT-W LAY-APART  R@ STYLE-AT
  A-W @ MARGINS-X + FL-W !  A-H @ 0 MARGIN + 2 MARGIN + FL-H !
  LINE? @ IF Y @ FL-W @ TOO-WIDE? IF HOST-LETTERS LINE-H + R@ STYLE-AT THEN ELSE HERE-Y THEN
  .CLEAR S@ ?DUP IF FLOATS-END THEN
  #FLOATS @ FLOATS0 @ > IF #FLOATS @ 1- 10 * FLOATS + 8 + @ MAX THEN                    \ not above the one before
  BEGIN DUP RIGHT-AT OVER LEFT-AT - FL-W @ < OVER DUP NEXT-FLOAT-END < AND WHILE NEXT-FLOAT-END REPEAT FL-Y !
  FL-Y @ .FLOAT S@ 2 = IF RIGHT-AT FL-W @ - ELSE LEFT-AT THEN                            ( x )
  DUP A-FROM @ LAID> @ ROT 3 MARGIN + FL-Y @ 0 MARGIN + MOVED
  FL-H @ 0 > #FLOATS @ FF < AND IF
    #FLOATS @ 10 * FLOATS + >R  .FLOAT S@ DUP R@ !  1 = IF FL-W @ + THEN R@ 4 + !  FL-Y @ R@ 8 + !  FL-Y @ FL-H @ + R> C + !  1 #FLOATS +!
  ELSE DROP THEN  R> DROP
  LINE? @ IF Y @ LEFT-AT LINE-X !  Y @ RIGHT-AT LINE-X @ - 0 MAX LINE-W ! THEN ;
: FLOATS-WAITED ( -- )
  STY @ >R CX @ >R CW @ >R HOST-NODE @ >R  HOW @ WHAT-TEXT 14 + !  STOP @ WHAT-TEXT 18 + !
  ROOF @ DUP >R  1C BORROW DUP >R WHAT-TEXT SWAP 1C CELLS> DROP  WAIT0 @ #WAITS @ OVER - FOR                                          ( i )
    DUP 10 * WAITS + DUP 4 + @ CX !  DUP 8 + @ CW !  DUP C + @ HOST-NODE !  @ FLOAT-BOX 1+ NEXT DROP  WAIT0 @ #WAITS !
  R> WHAT-TEXT 1C CELLS>  R> ROOF !  WHAT-TEXT 14 + @ HOW !  WHAT-TEXT 18 + @ STOP !
  R> HOST-NODE ! R> CW ! R> CX ! R> STY ! LETTERS-OF ;
' FLOATS-WAITED 'FLOAT !
: LINE-WRAPS? ( -- f ) HOST-NODE @ STYLE-OF .SPACES + C@ SPACES-OF !  WRAPS? ;
: RAISED   ( -- n ) \ by vertical-align: sub or super
  .RISE S@ DUP 1 = IF DROP SIZE# @ 6 * 19 / 1+ NEGATE ELSE 2 = IF SIZE# @ 2 * 5 / 1+ ELSE 0 THEN THEN ;
: IN-LINE  ( n -- ) \ a box in the line: a picture, a button, an inline-block
  >R  R@ STYLE-AT  R@ R@ FIT-W LAY-APART  R@ STYLE-AT LETTERS-OF
  LINE-WRAPS? AFTER-BLANK? @ 0= AND IF 0 MARKED THEN  A-W @ MARGINS-X + MAKE-ROOM  R@ STYLE-AT LETTERS-OF
  R@ A-FROM @ A-TO @ A-W @ MARGINS-X + DUP >R 1 PART+  R> PEN +!  3 MARGIN C RN. + C RN!
  A-H @ 0 MARGIN + 2 MARGIN +                                                          ( height )
  R@ REPLACED? A-BASE @ NOWHERE = OR .HOW S@ 2 AND R@ TAG-OF IN{ button } 0= AND OR IF DUP ELSE A-BASE @ 0 MARGIN + THEN                          ( height up )
  R@ FORM? IF DROP 0 MARGIN 0 PADDED + UP-LINE @ + THEN
  .RISE S@ DUP 3 = IF DROP 1 24 RN! ELSE DUP 5 = IF DROP 2 24 RN! ELSE 4 = IF DROP DUP 2 / SIZE# @ 2 RSHIFT + ELSE RAISED + THEN THEN THEN
  SHIFTED-BY @ +  DUP 14 RN!  DUP RAISED-BY @ + NEGATE 0 MARGIN + 1C RN!  - 18 RN!
  0 AFTER-BLANK? !  0 TRAIL !  R> DROP  LINE-WRAPS? IF 0 MARKED THEN ;
: ANY-BOX? ( -- f ) .BACK STY @ + @ FF000000 = 0=  .IMAGE SW@ .SHADOW SW@ OR 0= 0= OR  0 BORDER-W 1 BORDER-W 2 BORDER-W 3 BORDER-W OR OR OR 0= 0= OR .PLACE S@ OR ;
: CLOSE-DECO ( node -- )
  -1 #DECOS +!  RUNS> @ RUNS0 @ - FOR R@ 1- PART#  20 RN. 2 = 24 RN. AND IF DUP 0 RN. = IF PEN @ C RN. - 10 RN!  0 24 RN! THEN THEN NEXT DROP ;
: INLINE   ( n -- )
  DUP STYLE-AT LETTERS-OF  SHIFTED-BY @ >R  RAISED SHIFTED-BY +!  3 MARGIN PEN +!
  RAISED-BY @ >R  ?SORT  .PLACE S@ 1 = IF .INSET EITHER NEGATE RAISED-BY +! THEN
  ANY-BOX? #DECOS @ DEEPEST < AND DUP >R IF DUP OPEN-DECO  DUP #DECOS @ 4 * DECOS + !  1 #DECOS +! THEN
  PADS-X IF START-LINE THEN  3 PADDED PEN +!  DUP CHILD OVER NEXT-OF 'WALK-NODES @ EXECUTE
  DUP STYLE-AT LETTERS-OF  1 PADDED PEN +!  R> IF DUP CLOSE-DECO THEN  1 MARGIN PEN +!  R> RAISED-BY !  R> SHIFTED-BY !  DROP ;
VARIABLE #ABS                      \ boxes that wait to be placed
: HOLDER,  ( n -- ) \ an absolute or fixed one: here it would be
  1 #ABS +!  LINE? @ IF 4  .CLEAR S@ 4 = IF Y @ LINE-X @ PEN @ + ELSE Y @ LINE-H + CX @ THEN 0 RECORD, DROP
  ELSE 4 HERE-Y CX @ 0 RECORD,  FR @ IF C FR@ Y-OF NOWHERE = ELSE 0 THEN IF UNSET, ELSE DROP THEN THEN ;
: NODE-IN  ( n -- )
  BREATH  DUP TAG-OF  DUP T #text = IF DROP TEXT-IN EXIT THEN  4 < IF DROP EXIT THEN
  DUP STYLE-AT  .SHOW S@ 0= IF DROP EXIT THEN
  .SHOW S@ @CONTENTS = IF DUP CHILD SWAP NEXT-OF 'WALK-NODES @ EXECUTE EXIT THEN
  OUT? IF HOLDER, EXIT THEN
  DUP TAG-OF T br = IF DROP .CLEAR S@ NEW-LINE CLEAR-TO EXIT THEN  DUP TAG-OF T wbr = IF DROP 0 MARKED EXIT THEN
  DUP LIKE-LETTERS? IF DUP TEXT-NODE !  S" alt" ATTR-OF IF 2 STRING THEN EXIT THEN
  .FLOAT S@ IF FLOAT-BOX EXIT THEN
  .SHOW S@ DUP @INLINE = IF DROP DUP REPLACED? IF IN-LINE ELSE INLINE THEN EXIT THEN
  DUP @INLINE-BLOCK = SWAP B > OR IF IN-LINE ELSE BLOCK THEN ;
: WALK-NODES     ( first end -- )
  LEVEL# @ MAX-LEVELS > IF ['] TEXT-IN FLAT EXIT THEN
  1 LEVEL# +!  BEGIN 2DUP < WHILE >R DUP NODE-IN NEXT-OF R> REPEAT 2DROP  -1 LEVEL# +! ;
' WALK-NODES 'WALK-NODES !

\ --- tables. What is known of the columns, 80 at most, is in a frame of C40 bytes ---
80 CONSTANT COLS#
VARIABLE TB
: T@       ( offset -- n ) TB @ + @ ;
: T!       ( n offset -- ) TB @ + ! ;
0 CONSTANT #COLS   4 CONSTANT GAP   8 CONSTANT COL   C CONSTANT ROW-Y   10 CONSTANT ROW-H   14 CONSTANT REST   18 CONSTANT ONE-BORDER
: COL-AT   ( i array -- a ) SWAP 4 * + TB @ + ;
: LEAST-W    ( i -- a ) 40 COL-AT ;                      \ width, at first only what it must have
: MOST-W     ( i -- a ) 240 COL-AT ;
: WANT-W     ( i -- a ) 440 COL-AT ;                     \ 0 nothing, 1 it has a width, below 0 percent, -10 for each
: SPAN-OF     ( i -- a ) 640 COL-AT ;                     \ so many rows more a cell from above goes on
: CELL-AT     ( i -- a ) 840 COL-AT ;                     \ the record of the cell that begins there, until its last row is done
: START-X    ( i -- a ) A40 COL-AT ;
: TB+       ( -- old roof ) TB @ ROOF @  C40 BORROW DUP C40 ERASE TB ! ;
: TB-       ( old roof -- ) ROOF ! TB ! ;
VARIABLE ROW-NODE                  \ <tr> of the row, or 0
2C CONSTANT ROW-GROUP-REC  30 CONSTANT ROW-GROUP-END  34 CONSTANT ROW-GROUPS
: END-ROW-GROUP ( -- )
  ROW-GROUP-REC T@ ?DUP IF
    LAID> @ OVER 10 + !  DUP 14 + LAID> @ < IF Y @ GAP T@ - OVER Y-OF - 0 MAX ELSE 0 THEN
    SWAP C + !  0 ROW-GROUP-REC T! THEN ;
: PAST-ROW-GROUP ( n -- )
  ROW-GROUP-REC T@ IF ROW-GROUP-END T@ < 0= IF END-ROW-GROUP THEN ELSE DROP THEN ;
: START-ROW-GROUP ( n -- ) \ only in the layout pass; the measure pass walks the same rows
  ROW-GROUPS T@ ROW-GROUP-REC T@ 0= AND IF
    DUP NEXT-OF ROW-GROUP-END T!  0 Y @ CX @ GAP T@ 0 MAX + CW @ GAP T@ 0 MAX 2* - RECORD, ROW-GROUP-REC T!
  ELSE DROP THEN ;
: FOR-ROWS ( table xt -- ) \ xt ( first end -- ) gets the nodes of a row
  >R DUP NEXT-OF SWAP CHILD  BEGIN 2DUP > WHILE                                        ( end n )
    DUP PAST-ROW-GROUP
    DUP TAG-OF 4 < IF NEXT-OF ELSE  DUP DISPLAY-OF
    DUP 0= OVER @CAP = OR IF DROP NEXT-OF ELSE  DUP @CONTENTS = IF DROP CHILD ELSE  DUP @ROWGROUP = IF DROP DUP START-ROW-GROUP CHILD ELSE
    @TR = IF DUP ROW-NODE !  DUP CHILD OVER NEXT-OF R@ EXECUTE NEXT-OF ELSE
      0 ROW-NODE !  OVER R@ EXECUTE DUP THEN THEN THEN THEN THEN REPEAT  2DROP END-ROW-GROUP R> DROP ;      \ cells without a row
: T+!      ( n offset -- ) TB @ + +! ;
1C CONSTANT COLS-WIDE   20 CONSTANT MORE-ROWS   24 CONSTANT TASK                             \ of the cell we are at
: FOR-CELLS ( first end xt -- ) \ xt ( n -- ), its column is at COL, COLS-WIDE columns wide
  TASK T!  0 COL T!  BEGIN 2DUP < WHILE
    OVER TAG-OF 3 > IF OVER FLOWS? IF
      BEGIN COL T@ COLS# < IF COL T@ SPAN-OF @ ELSE 0 THEN WHILE -1 COL T@ SPAN-OF +!  1 COL T+! REPEAT
      COL T@ COLS# < IF
        OVER S" colspan" 1 ATTR# 1 MAX COLS# COL T@ - MIN COLS-WIDE T!  OVER S" rowspan" 1 ATTR# 1- DUP 0< IF DROP 7FFF THEN MORE-ROWS T!
        COL T@ COLS-WIDE T@ + #COLS T@ MAX #COLS T!  OVER TASK T@ EXECUTE
        COLS-WIDE T@ FOR MORE-ROWS T@ COL T@ SPAN-OF !  1 COL T+! NEXT THEN THEN THEN
    >R NEXT-OF R> REPEAT 2DROP
  BEGIN COL T@ COLS# < WHILE COL T@ SPAN-OF DUP @ 0 > IF -1 SWAP +! ELSE DROP THEN  1 COL T+! REPEAT ;
VARIABLE OF
: SUM      ( from count xt -- n ) OF !  0 SWAP FOR OVER R@ + 1- OF @ EXECUTE @ + NEXT NIP ;     \ of these columns; xt is LEAST-W or MOST-W
: AT-LEAST ( n xt -- ) \ the columns of this cell have to be n wide together
  COL T@ COLS-WIDE T@ ROT SUM -  COLS-WIDE T@ 1- GAP T@ * -
  DUP 0 > IF  OF @ >R  COL T@ COLS-WIDE T@ ['] MOST-W SUM COLS-WIDE T@ +  R> OF !                   ( missing weights )
    COLS-WIDE T@ FOR  COL T@ R@ + 1- >R  2DUP R@ MOST-W @ 1+ SWAP SCALE                       \ the wider ones get more
      SWAP R@ MOST-W @ 1+ - SWAP  DUP R> OF @ EXECUTE +!  ROT SWAP - SWAP NEXT DROP THEN DROP ;
: M-CELL   ( n -- )
  DUP STYLE-AT  ONE-BORDER T@ IF 3 BORDER-W NEGATE GAP T@ MIN GAP T! THEN
  DUP MEASURE-IN  CLAMPED SWAP CLAMPED SWAP  ROT STYLE-AT                                    ( least most )
  .WIDE FIXED? IF DROP DUP .WIDE LEN OUTSIDE MAX THEN
  COLS-WIDE T@ 1 = IF  .WIDE FIXED? COL T@ WANT-W @ 0= AND IF 1 COL T@ WANT-W ! THEN
    .WIDE GIVEN? .WIDE FIXED? 0= AND IF E000 .WIDE SW@ - COL T@ WANT-W @ MIN COL T@ WANT-W ! THEN THEN
  ['] MOST-W AT-LEAST  ['] LEAST-W AT-LEAST ;
: M-ROW    ( first end -- ) ['] M-CELL FOR-CELLS ;
: GAPS     ( -- n ) GAP T@ #COLS T@ 1+ * GAP T@ 0< IF GAP T@ 2* - THEN ;
: COLUMNS  ( n -- ) \ find out about them
  DUP STYLE-AT .COLLAPSE S@ DUP ONE-BORDER T! IF 0 ELSE .GRID SW@ 4000 - THEN GAP T!
  ['] M-ROW FOR-ROWS  0 BEGIN DUP COLS# < WHILE 0 OVER SPAN-OF ! DUP LEAST-W @ OVER MOST-W DUP @ ROT MAX SWAP ! 1+ REPEAT DROP ;
: M-TABLE  ( n -- )
  TB+ >R >R  COLUMNS  0 #COLS T@ ['] MOST-W SUM
  #COLS T@ FOR R@ 1- WANT-W @ DUP 0< IF R@ 1- MOST-W @ 640 ROT NEGATE SCALE 4000 MIN MAX ELSE DROP THEN NEXT              \ percent of what?
  GAPS + M-MOST !  0 #COLS T@ ['] LEAST-W SUM GAPS + M-LEAST !  R> R> TB- ;
' M-TABLE 'M-TABLE !
28 CONSTANT ROOM-X
VARIABLE FOR-WHICH
: SHARE    ( all? which weight -- ) \ what is left goes to the columns for which ( i -- f ) says so, as weight ( i -- n ) says;
  OF ! FOR-WHICH !  0 #COLS T@ FOR R@ 1- FOR-WHICH @ EXECUTE IF R@ 1- OF @ EXECUTE + THEN NEXT    ( all? sum )     \ not more than that, if not all?
  SWAP REST T@ 0 MAX SWAP 0= IF OVER MIN THEN                                          ( sum amount )
  #COLS T@ FOR OVER 0 > IF R@ 1- FOR-WHICH @ EXECUTE IF
    R@ 1- OF @ EXECUTE >R  2DUP SWAP R@ ROT ROT SCALE                                  ( sum amount part ; weight )
    ROT R> - ROT ROT  DUP R@ 1- LEAST-W +!  DUP NEGATE REST T+!  - THEN THEN NEXT 2DROP ;
: PERCENT? WANT-W @ 0< ;   : SET-COL? WANT-W @ 0 > ;   : FREE-COL? WANT-W @ 0= ;   : ANY-COL? DROP -1 ;
: TO-MOST  ( i -- n ) DUP MOST-W @ SWAP LEAST-W @ - 0 MAX ;
: TO-PERCENT ( i -- n ) DUP WANT-W @ NEGATE ROOM-X T@ SWAP 640 SCALE SWAP LEAST-W @ - 0 MAX ;
: ITS-MOST MOST-W @ ;   : ITS-LEAST LEAST-W @ 1+ ;
: COL-WIDTHS ( -- ) \ LEAST-W becomes the width
  CW @ GAPS - DUP ROOM-X T!  0 #COLS T@ ['] LEAST-W SUM - REST T!
  0 ['] PERCENT? ['] TO-PERCENT SHARE  0 ['] SET-COL? ['] TO-MOST SHARE  0 ['] FREE-COL? ['] TO-MOST SHARE
  -1 ['] FREE-COL? ['] ITS-MOST SHARE  -1 ['] ANY-COL? ['] ITS-LEAST SHARE
  CX @ GAP T@ 0 MAX +  0 BEGIN DUP #COLS T@ < WHILE 2DUP START-X !  SWAP OVER LEAST-W @ + GAP T@ + SWAP 1+ REPEAT 2DROP ;
: L-CELL   ( n -- )
  COL T@ COLS-WIDE T@ + 1- DUP START-X @ SWAP LEAST-W @ +  COL T@ START-X @ -  OVER >R  LAY-APART R>                              ( n )
  STYLE-AT  MORE-ROWS T@ 0= IF .HIGH ROW-HIGH ROW-H T@ MAX ROW-H T! THEN
  A-FROM @ DUP COL T@ CELL-AT !  LAID> @ COL T@ START-X @ ROW-Y T@ MOVED ;
: EACH-DONE ( xt -- ) \ xt ( rec -- ) for each cell whose last row this is
  OF !  #COLS T@ FOR R@ 1- CELL-AT @ ?DUP IF R@ 1- SPAN-OF @ 0= IF OF @ EXECUTE ELSE DROP THEN THEN NEXT ;
: NEEDS    ( rec -- ) DUP Y-OF SWAP H-OF + ROW-Y T@ - ROW-H T@ MAX ROW-H T! ;
: FILLED   ( rec -- ) \ it gets as high as its row, and what is in it goes where vertical-align says
  ROW-Y T@ ROW-H T@ + OVER Y-OF -  OVER H-OF -                                         ( rec more )
  OVER NODE-AT STYLE-OF .RISE + C@ DUP 4 = IF DROP DUP 2 / ELSE 5 = IF DUP ELSE 0 THEN THEN                        ( rec more dy )
  >R OVER C + +!  DUP 14 + SWAP END-OF 0 R> MOVED ;
: FORGET-DONE ( -- ) #COLS T@ FOR R@ 1- SPAN-OF @ 0= IF 0 R@ 1- CELL-AT ! THEN NEXT ;
: L-ROW    ( first end -- )
  Y @ ROW-Y T!  0 ROW-H T!
  ROW-NODE @ DUP IF STYLE-AT .HIGH ROW-HIGH ROW-H T!  ROW-NODE @ 0 ROW-Y T@ CX @ GAP T@ 0 MAX + CW @ GAP T@ 0 MAX 2* - RECORD, THEN >R
  ['] L-CELL FOR-CELLS  ['] NEEDS EACH-DONE  ['] FILLED EACH-DONE  FORGET-DONE
  R> ?DUP IF ROW-H T@ OVER C + !  LAID> @ SWAP 10 + ! THEN
  ROW-Y T@ ROW-H T@ + GAP T@ + Y ! ;
: TABLE    ( n -- )
  DUP DUP NEXT-OF SWAP CHILD BEGIN 2DUP > WHILE                                         \ captions
    DUP TAG-OF 3 > IF DUP DISPLAY-OF @CAP = IF DUP BLOCK THEN THEN NEXT-OF REPEAT 2DROP
  SETTLE FRESH-LINE  TB+ >R >R  DUP COLUMNS  #COLS T@ IF
    GAP T@ 0 MAX Y +!  COL-WIDTHS  -1 ROW-GROUPS T!  ['] L-ROW FOR-ROWS
    COLS# FOR 0 R@ 1- SPAN-OF ! NEXT  Y @ GAP T@ - ROW-Y T!  0 ROW-H T!  ['] FILLED EACH-DONE         \ rows that are missing
    GAP T@ 0< IF GAP T@ NEGATE Y +! THEN
  ELSE DROP THEN  FRESH-LINE  R> R> TB- ;
' TABLE 'TABLE !

\ --- flex boxes: items of 20 bytes ---
\ 0 node, 4 width with margins, 8 the least of it, C grows, 10 shrinks, 14 its record, 18 height with margins, 1C width without them at first
CREATE F-NOW 20 ALLOT              \ one box may be in another
F-NOW CONSTANT ITEMS   F-NOW 4 + CONSTANT #ITEMS   F-NOW 8 + CONSTANT FGAP   F-NOW C + CONSTANT FGAP-Y
F-NOW 10 + CONSTANT KIDS   F-NOW 14 + CONSTANT #KIDS   F-NOW 18 + CONSTANT I1   F-NOW 1C + CONSTANT I2
: F+       ( -- old ) 20 BORROW F-NOW OVER 20 CELLS> ;
: F-       ( old -- ) DUP F-NOW 20 CELLS> 20 + ROOF ! ;
VARIABLE FREE-W   VARIABLE SHARES    \ the line has items I1 to I2 - 1
VARIABLE FLEX-X   VARIABLE LH   VARIABLE AIR   VARIABLE #AUTO   VARIABLE BOX-CROSS
: ITEM     ( i -- a ) 1+ 20 * ITEMS @ SWAP - ;
: ITEM?    ( n -- f ) DUP TAG-OF DUP T #text = IF DROP BLANK-NODE? 0= ELSE 4 < IF DROP 0 ELSE FLOWS? THEN THEN ;
: ?HOLDER  ( n -- ) \ of a flex box
  DUP TAG-OF 3 > IF DUP STYLE-AT .SHOW S@ OUT? AND IF HOLDER, EXIT THEN THEN DROP ;
: KID      ( i -- n ) 1+ 4 * KIDS @ SWAP - @ ;
: BY-ORDER ( -- ) \ those with the same order stay as they were
  ROOF @ >R  #KIDS @ 4 * BORROW  DUP  100 0 BEGIN 2DUP > WHILE >R SWAP                      ( list 100 to ; order )
      0 BEGIN DUP #KIDS @ < WHILE DUP KID DUP STYLE-OF .ORDER + C@ R@ = IF ROT TUCK ! 4 + SWAP ELSE DROP THEN 1+ REPEAT DROP
    SWAP R> 1+ REPEAT 2DROP DROP                                                       ( list )
  #KIDS @ FOR #KIDS @ R@ - 2DUP 4 * + @ SWAP 1+ 4 * KIDS @ SWAP - ! NEXT DROP  R> ROOF ! ;
: KIDS+    ( order? first end -- order? ) \ collect children, flattening display: contents
  LEVEL# @ MAX-LEVELS > IF 2DROP EXIT THEN  1 LEVEL# +!
  SWAP BEGIN 2DUP > WHILE                                                                      ( order? end n )
    DUP TAG-OF 3 > IF DUP DISPLAY-OF @CONTENTS = ELSE 0 THEN IF
      SWAP >R DUP >R  DUP CHILD SWAP NEXT-OF RECURSE  R> NEXT-OF R> SWAP
    ELSE
      DUP TAG-OF DUP 3 > SWAP T #text = IF DROP DUP BLANK-NODE? 0= THEN IF
        DUP 4 BORROW !  1 #KIDS +!  DUP STYLE-OF .ORDER + C@ 80 = 0= IF >R >R 1+ R> R> THEN THEN
      NEXT-OF
    THEN REPEAT 2DROP  -1 LEVEL# +! ;
: KIDS,    ( n -- ) \ what is straight in it, as order says
  ROOF @ KIDS !  0 #KIDS !  0 SWAP DUP CHILD SWAP NEXT-OF KIDS+  IF BY-ORDER THEN ;
: ITEM-LEAST ( n least -- n least ) \ it may get smaller than its width, but not than what is in it
  OVER STYLE-AT .MIN-WIDE GIVEN? IF
    .MIN-WIDE LEN DUP 0 > .WIDE GIVEN? 0= AND .BASIS GIVEN? 0= AND
    .SPACES S@ DUP 0= SWAP 3 < 0= OR AND IF OUTSIDE MAX ELSE OUTSIDE NIP THEN EXIT THEN
  .WIDE FIXED? IF OVER REPLACED? 0= IF DROP DUP MEASURE-IN DROP CLAMPED THEN THEN ;
: ITEM,    ( n -- )
  20 BORROW >R  DUP R@ !  DUP MEASURE ROT ROT ITEM-LEAST R@ 8 + !                              ( most n )
  STYLE-AT  .BASIS GIVEN? IF DROP .BASIS LEN OUTSIDE ELSE .WIDE GIVEN? IF DROP .WIDE LEN OUTSIDE THEN THEN CLAMPED
  FITTED @ IF CW @ MARGINS-X - MIN THEN  R@ 8 + @ .HOW S@ 2 AND .MIN-WIDE GIVEN? 0= AND IF DROP 0 THEN OVER MIN MARGINS-X + R@ 8 + !  DUP R@ 1C + !  MARGINS-X + R@ 4 + !
  .GROW S@ R@ C + !  .SHRINK S@ R@ 10 + !  0 R@ 14 + !  0 R> 18 + !  1 #ITEMS +! ;
: ITEMS,   ( -- ) ROOF @ ITEMS !  0 #ITEMS !  0 BEGIN DUP #KIDS @ < WHILE DUP KID DUP ITEM? IF ITEM, ELSE ?HOLDER THEN 1+ REPEAT DROP ;
: EACH-ITEM ( xt -- ) \ xt ( item -- )
  >R I1 @ BEGIN DUP I2 @ < WHILE DUP ITEM R@ EXECUTE 1+ REPEAT DROP R> DROP ;
: TAKEN    ( item -- ) 4 + @ NEGATE FREE-W +! ;
: FREE-NOW ( -- ) CW @ I2 @ I1 @ - 1- FGAP @ * - FREE-W !  ['] TAKEN EACH-ITEM ;
: WEIGHT   ( item -- n ) FREE-W @ 0< IF DUP 4 + @ OVER 8 + @ > IF DUP 10 + @ SWAP 1C + @ * ELSE DROP 0 THEN ELSE C + @ THEN ;
: WEIGHT+  ( item -- ) WEIGHT SHARES +! ;
: CHANGE-BY   ( item -- )
  >R  FREE-W @ R@ WEIGHT SHARES @ SCALE  R@ 4 + @ +  R@ 8 + @ MAX  R@ @ STYLE-AT MARGINS-X - CLAMPED MARGINS-X + R> 4 + ! ;
: FLEXED   ( -- ) \ what is left goes to those who grow, what is missing comes from those who shrink
  8 FOR FREE-NOW  0 SHARES !  ['] WEIGHT+ EACH-ITEM  SHARES @ FREE-W @ 0= 0= AND IF ['] CHANGE-BY EACH-ITEM THEN NEXT ;
: LAY-ITEM ( item -- )
  >R  R@ @ STYLE-AT  R@ @  R@ 4 + @ MARGINS-X - 0 MAX LAY-APART  A-FROM @ R@ 14 + !
  R@ @ STYLE-AT  A-H @ 0 MARGIN + 2 MARGIN + R> 18 + ! ;
: BACKWARD ( xt -- ) \ as EACH-ITEM, the last first
  >R I2 @ BEGIN DUP I1 @ > WHILE 1- DUP ITEM R@ EXECUTE REPEAT DROP R> DROP ;
: LAY-ITEMS ( -- ) I2 @ I1 @ 2DUP BEGIN 2DUP > WHILE DUP ITEM LAY-ITEM 1+ REPEAT 2DROP I1 ! I2 ! ;
: TALLEST  ( item -- ) 18 + @ LH @ MAX LH ! ;
: AUTOS    ( item -- ) @ STYLE-AT 3 AUTO? 1 AUTO? + NEGATE #AUTO +! ;
VARIABLE AUTO-USED   VARIABLE AUTO-DONE
: AUTO-SPACE ( -- n ) \ cumulative shares rounded to pixels, so no free space is lost
  1 AUTO-USED +! FREE-W @ 0 MAX AUTO-USED @ #AUTO @ SCALE DUP AUTO-DONE @ - SWAP AUTO-DONE ! ;
: SPREAD   ( -- ) \ where the first goes and how much is between them
  FREE-W @ 0 MAX  0 AIR !  0 AUTO-USED ! 0 AUTO-DONE !  #AUTO @ IF DROP 0 ELSE
  .SPREAD S@  .FLEX S@ 4 AND IF DUP 3 < IF 2 SWAP - THEN THEN  DUP 1 = IF DROP 2 / ELSE  DUP 2 = IF DROP ELSE  DUP 0= IF NIP ELSE
    I2 @ I1 @ -  OVER 3 = IF NIP 1- 1 MAX / AIR ! 0 ELSE  SWAP 4 = IF / DUP AIR ! 2 / ELSE 1+ / DUP AIR ! THEN THEN THEN THEN THEN THEN
  CX @ + FLEX-X ! ;
\ A flex item can receive its final height after its children were laid out.
\ Pass the extra height through single-line flex rows and growing column items.
VARIABLE 'FLEX-TALLER
: FLEX-BOX? ( rec -- f ) KIND-OF -3 AND 0= ;
: FLEX-NEXT ( rec -- rec' ) DUP FLEX-BOX? IF END-OF ELSE 14 + THEN ;
: FLEX-GROW ( rec -- n ) DUP FLEX-BOX? IF NODE-AT STYLE-AT .GROW S@ ELSE DROP 0 THEN ;
: GROW-FLEX-ROW ( rec -- )
  DUP FLEX-BOX? 0= IF DROP EXIT THEN  DUP NODE-AT DUP STYLE-AT
  .SELF S@ ?DUP IF 1- ELSE 8 FR@ THEN
  DUP 0= IF DROP .HIGH SW@ AUTO = SWAP PICTURE? 0= AND IF 4 FR@ 'FLEX-TALLER @ EXECUTE ELSE DROP THEN EXIT THEN
  NIP DUP 1 = IF DROP 4 FR@ 2 / ELSE 3 = IF 4 FR@ ELSE 0 THEN THEN >R
  DUP END-OF 0 R> MOVED ;
: GROW-FLEX-COL ( rec -- )
  10 FR@ IF DUP DUP FLEX-NEXT 0 10 FR@ MOVED THEN
  DUP FLEX-GROW ?DUP IF
    4 FR@ OVER C FR@ SCALE
    SWAP NEGATE C FR @ + +!  DUP NEGATE 4 FR @ + +!  DUP 10 FR @ + +!
    'FLEX-TALLER @ EXECUTE
  ELSE DROP THEN ;
: TALLER-FLEX ( rec dh -- )
  DUP 0= IF 2DROP EXIT THEN
  STY @ >R  2DUP SWAP C + +!  OVER NODE-AT STYLE-AT
  .SHOW S@ B D WITHIN .FLEX S@ A AND 0= AND 0= IF 2DROP R> STY ! EXIT THEN
  FR+ >R >R  4 FR!  0 FR!  .CROSS S@ 8 FR!  0 C FR!  0 10 FR!
  .FLEX S@ 1 AND 14 FR!
  0 FR@ DUP END-OF SWAP 14 +  14 FR@ IF
    2DUP BEGIN 2DUP > WHILE DUP FLEX-GROW C FR @ + +! FLEX-NEXT REPEAT 2DROP
    C FR@ 0= IF 2DROP R> R> FR- R> STY ! EXIT THEN
  THEN
  BEGIN 2DUP > WHILE DUP 14 FR@ IF GROW-FLEX-COL ELSE GROW-FLEX-ROW THEN FLEX-NEXT REPEAT
  2DROP R> R> FR- R> STY ! ;
' TALLER-FLEX 'FLEX-TALLER !
: PLACE-ITEM ( item -- )
  >R  R@ @ STYLE-AT  3 AUTO? IF AUTO-SPACE FLEX-X +! THEN
  LH @ R@ 18 + @ -  .SELF S@ ?DUP IF 1- ELSE BOX-CROSS @ THEN  DUP 0= IF .HIGH SW@ AUTO = R@ @ PICTURE? 0= AND IF OVER R@ 14 + @ SWAP TALLER-FLEX THEN THEN        ( slack cross )
  DUP 1 = IF DROP 2 / ELSE 3 = 0= IF DROP 0 THEN THEN  Y @ + 0 MARGIN + >R
  R> R@ 14 + @ DUP END-OF ROT FLEX-X @ 3 MARGIN + SWAP MOVED
  1 AUTO? IF AUTO-SPACE FLEX-X +! THEN  R> 4 + @ FGAP @ + AIR @ + FLEX-X +! ;
: FLEX-LINE ( i j -- )
  I2 ! I1 !  FLEXED LAY-ITEMS FREE-NOW  0 #AUTO !  ['] AUTOS EACH-ITEM  0 LH !  ['] TALLEST EACH-ITEM
  HOST-NODE @ STYLE-AT  .CROSS S@ BOX-CROSS !  I1 @ 0= I2 @ #ITEMS @ = AND IF 2C FR@ PADS-Y - LH @ MAX LH ! THEN
  SPREAD  ['] PLACE-ITEM .FLEX S@ 4 AND IF BACKWARD ELSE EACH-ITEM THEN  LH @ Y +!  HOST-NODE @ STYLE-AT ;
: LINE-TO  ( wrap? i -- j ) \ so many fit
  SWAP 0= IF DROP #ITEMS @ EXIT THEN
  CW @ SWAP BEGIN DUP ITEM 4 + @ ROT SWAP - FGAP @ - SWAP 1+  DUP #ITEMS @ < IF 2DUP ITEM 4 + @ < 0= ELSE 0 THEN WHILE REPEAT NIP ;
: FLEX-ROWS ( -- )
  0 #ITEMS @ FOR R@ 1- ITEM 8 + @ + FGAP @ + NEXT FGAP @ - CW @ >  .FLEX S@ 2 AND OR     \ better two lines than too wide
  0 BEGIN DUP #ITEMS @ < WHILE
    DUP IF FGAP-Y @ Y +! THEN  2DUP LINE-TO  SWAP OVER FLEX-LINE REPEAT 2DROP ;
\ a column is laid out as any blocks are; then what is left of a given height goes to those that grow, or between them
: COL-ITEM ( n -- ) #ITEMS @ IF SETTLE FGAP-Y @ Y +! THEN  20 BORROW DUP 20 ERASE >R  LAID> @ R@ 14 + !  DUP R> !  1 #ITEMS +!  BLOCK SETTLE ;
: COL-WANTS ( item -- ) @ STYLE-AT  0 AUTO? 2 AUTO? + NEGATE #AUTO +!  .GROW S@ SHARES +! ;
: PLACE-C  ( item -- ) \ FLEX-X is how far it goes down
  >R  R@ @ STYLE-AT  0 AUTO? #AUTO @ AND IF AIR @ FLEX-X +! THEN
  R@ 14 + @ DUP LAID> @ < IF DUP DUP END-OF 0 FLEX-X @ MOVED ELSE DROP 0 THEN              ( rec )
  #AUTO @ IF DROP 2 AUTO? ELSE  SHARES @ IF .GROW S@ FREE-W @ OVER SHARES @ SCALE  SWAP NEGATE SHARES +!  DUP NEGATE FREE-W +!  DUP FLEX-X +!
    SWAP ?DUP IF SWAP TALLER-FLEX ELSE DROP THEN 0 ELSE DROP -1 THEN THEN IF AIR @ FLEX-X +! THEN  R> DROP ;
: FILL-COLUMN ( y -- ) \ the first item stood at y
  2C FR@ PADS-Y -  Y @ ROT - -  DUP 1 < #ITEMS @ 0= OR IF DROP EXIT THEN  DUP Y +!  FREE-W !
  HOST-NODE @ STYLE-AT  .SPREAD S@ >R  0 I1 !  #ITEMS @ I2 !  0 #AUTO ! 0 SHARES ! 0 AIR ! 0 FLEX-X !  ['] COL-WANTS EACH-ITEM
  #AUTO @ IF FREE-W @ #AUTO @ / AIR ! ELSE SHARES @ 0= IF
    R@ 1 = IF FREE-W @ 2 / FLEX-X ! THEN  R@ 2 = IF FREE-W @ FLEX-X ! THEN  R@ 3 = IF FREE-W @ #ITEMS @ 1- 1 MAX / AIR ! THEN
    R@ 4 = IF FREE-W @ #ITEMS @ / DUP AIR ! 2 / FLEX-X ! THEN  R@ 5 = IF FREE-W @ #ITEMS @ 1+ / DUP AIR ! FLEX-X ! THEN THEN THEN
  R> DROP  ['] PLACE-C EACH-ITEM  HOST-NODE @ STYLE-AT ;
: FLEX-COLUMN ( -- )
  Y @  ROOF @ ITEMS !  0 #ITEMS !  .FLEX S@ 4 AND >R
  0 BEGIN DUP #KIDS @ < WHILE DUP R@ IF #KIDS @ 1- SWAP - THEN KID DUP ITEM? IF COL-ITEM ELSE ?HOLDER THEN 1+ REPEAT DROP
  R> DROP  FILL-COLUMN ;
VARIABLE 'GRID   VARIABLE 'M-GRID            \ ( -- ) see grid.fth
: ITS-BASE ( -- ) \ in a line it stands on the first line of its first item
  #ITEMS @ 0= IF EXIT THEN  0 ITEM 14 + @ BEGIN DUP LAID> @ < WHILE
    DUP KIND-OF 1 = OVER 10 + @ AND IF DUP Y-OF SWAP NODE-AT STYLE-AT LETTERS-OF UP# @ + BASE1 !  HOST-LETTERS EXIT THEN 14 + REPEAT DROP ;
: FLEX     ( n -- )
  SETTLE FRESH-LINE  F+ >R  DUP KIDS,  STYLE-AT  .GAP SW@ 4000 - FGAP !  .GAP-Y SW@ 4000 - FGAP-Y !
  .FLEX S@ DUP 8 AND IF DROP 'GRID @ EXECUTE ELSE  1 AND IF FLEX-COLUMN ELSE  STY @ ITEMS, STY !  FLEX-ROWS THEN THEN
  ITS-BASE  R> F-  FRESH-LINE ;
' FLEX 'FLEX !
: M-FLEX   ( n -- )
  F+ >R  DUP KIDS, STYLE-AT
  .FLEX S@ 8 AND IF 'M-GRID @ EXECUTE R> F- EXIT THEN
  .GAP SW@ 4000 - FGAP !  .FLEX S@ 2 AND  0 BEGIN DUP #KIDS @ < WHILE                          ( wrap? i )
    DUP KID DUP ITEM? IF
      MEASURE MARGINS-X + M-PEN +!  MARGINS-X + M-WORD +!  FGAP @ M-PEN +!  OVER IF M-BREAK ELSE FGAP @ M-WORD +! THEN
    ELSE DROP THEN 1+ REPEAT 2DROP
  FGAP @ NEGATE DUP M-PEN +! M-WORD +!  R> F- ;
' M-FLEX 'M-FLEX !
NATIVE-OFF
0 OF-PAGE !
DECIMAL
