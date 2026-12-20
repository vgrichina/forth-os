\ layout.fth: where everything goes, see ../BROWSER.md. Needs html.fth, letters.fth and css.fth.
\   360 LAYOUT .BOXES .LINES       of the page that PARSE has made; the number is the width in pixels of CSS
\   PAGE-W PAGE-H   y h PAINT-LIST   x y LINK-AT-XY   node NODE-Y
\ All in pixels of the glass, ZOOM for one of CSS. What cannot be done as the page says is done so that it can be read:
\ grids are stacks of blocks, positions are left out, too wide boxes get narrower.
HEX
NATIVE-ON
\ --- what comes out: records of 14 bytes, in the order in which they are drawn ---
\ 0 node (3 bytes) and kind (1), 4 y, 8 x, A w (2 each), then kind 0, a box: C height, 10 the first record after all in it.
\ 1 text: C its place in the page, 10 how long; 2 a picture: as a box; 3 the mark of a list item: C its number
VARIABLE BOXES                     \ the first; they end at LAID>
VARIABLE WIDEST   VARIABLE PAGE-END
: PAGE-W   ( -- n ) WIDEST @ ;
: PAGE-H   ( -- n ) PAGE-END @ ;
: KIND     ( rec -- n ) 3 + C@ ;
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
CREATE NOW-AT 80 ALLOT
: AT:      ( "names ;" -- ) \ a cell for each
  NOW-AT BEGIN >IN @ PARSE-NAME DROP C@ 3B = 0= WHILE >IN ! DUP CONSTANT 4 + REPEAT 2DROP ;
AT: Y M+ M- CX CW HOST FLOATS0 UNSET0 RUNS0 RUNS> PEN LINE? LINE-X LINE-W BLANK? TRAIL SHIFT B-RUN B-TO B-W B-PEN B-BLANK B-FROM BASE1 DECOS0 ITEM# WAIT0 ;
\ Y: here goes the next, if the margins M+ and M- come to it. CX CW: left and width of the block we are in, HOST its node
\ PEN: how far the line is; LINE? it has begun, at LINE-X, LINE-W wide. BLANK?: a blank more does not count, TRAIL its width
\ SHIFT: letters go up by this, for sup. B-: where the line can be broken. BASE1: base line of the last line
68 CONSTANT /NOW
VARIABLE APART                     \ the margins of the next box do not join those of what is in it
VARIABLE FITTED   -1 FITTED !      \ too wide boxes get narrower
VARIABLE 'PICTURE                  \ ( node -- w h ) of the picture itself in pixels of CSS, 0 0 if not known
: NO-PICTURE DROP 0 0 ;   ' NO-PICTURE 'PICTURE !

\ --- lengths of the style in STY ---
: USE      ( n -- ) STYLE-OF STY ! ;
: SHOWN    ( n -- display ) STYLE-OF .SHOW + C@ ;
: PART     ( value whole -- n ) OVER C000 < IF DROP 4000 - ELSE OVER FFFD > IF 2DROP 0 ELSE SWAP E000 - SWAP 640 SCALE THEN THEN ;
: LEN      ( prop -- n ) SW@ CW @ PART ;       \ percent are of the width of the block we are in; 0 if it is auto
: FIXED?   ( prop -- f ) SW@ C000 < ;
: GIVEN?   ( prop -- f ) SW@ FFFE < ;
: BORDER-W ( side -- n ) .BORDER + S@ DUP 80 AND IF 7F AND ELSE DROP 0 THEN ;     \ 0 top, 1 right, 2 bottom, 3 left
: PADDED   ( side -- n ) DUP BORDER-W SWAP 2* .PADDING + LEN 0 MAX + ;            \ with the border
: PADS-X   ( -- n ) 1 PADDED 3 PADDED + ;
: PADS-Y   ( -- n ) 0 PADDED 2 PADDED + ;
: MARGIN   ( side -- n ) 2* .MARGIN + LEN ;
: OUTSIDE  ( w -- w' ) \ a width or height as given, to that with the border
  .HOW S@ 1 AND 0= IF PADS-X + ELSE PADS-X MAX THEN ;
: CLAMPED  ( w -- w ) \ with min-width and max-width; w with the border
  .MAX-WIDE GIVEN? IF .MAX-WIDE LEN OUTSIDE MIN THEN  .MIN-WIDE GIVEN? IF .MIN-WIDE LEN OUTSIDE MAX THEN ;
: HIGH     ( prop -- n ) \ the same for a height; 0 if it is not given in pixels
  DUP FIXED? IF SW@ 4000 - .HOW S@ 1 AND 0= IF PADS-Y + ELSE PADS-Y MAX THEN ELSE DROP 0 THEN ;

\ --- letters of the style in STY ---
VARIABLE FACE#   VARIABLE SIZE#   VARIABLE TALL#   VARIABLE UP#  \ from the base line to the top of the letters, of the line
VARIABLE UP-LINE   VARIABLE DOWN-LINE
: LETTERS  ( -- )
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
CREATE WAITS 100 ALLOT   VARIABLE #WAITS        \ floats in such boxes: node, CX, CW, HOST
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
: RUN      ( i -- a ) 28 * RUNS @ + ;
: LAST-RUN ( -- a ) RUNS> @ 1- RUN ;
: RUNS?    ( -- f ) RUNS> @ RUNS0 @ > ;
: NO-BREAK ( -- ) -1 B-RUN ! ;
CREATE DECOS DEEPEST 4 + 4 * ALLOT   VARIABLE #DECOS        \ elements in the line that have a box, and are open
: FRESH-LINE ( -- ) RUNS0 @ RUNS> !  0 PEN !  0 LINE? !  -1 BLANK? !  0 TRAIL !  NO-BREAK ;
: HOST-LETTERS ( -- ) HOST @ USE LETTERS ;
: START-LINE ( -- )
  LINE? @ 0= IF SETTLE  -1 LINE? !  Y @ LEFT-AT DUP LINE-X !  Y @ RIGHT-AT SWAP - 0 MAX LINE-W ! THEN ;
VARIABLE BASE   VARIABLE UPMOST   VARIABLE DOWNMOST   VARIABLE DX   VARIABLE USED
VARIABLE RN                        \ the part we look at
: R.       ( offset -- n ) RN @ + @ ;
: R!       ( n offset -- ) RN @ + ! ;
: PART#    ( i -- ) RUNS0 @ + RUN RN ! ;
: STRUT?   ( n -- f ) \ do the letters of the block itself count? Not on old pages, if there are others
  QUIRKS @ IF FOR R@ 1- PART# 20 R. 2 < 10 R. AND IF R> DROP 0 EXIT THEN NEXT ELSE DROP THEN -1 ;
: HEIGHTS  ( n -- ) \ of the first n parts
  DUP STRUT? IF UP-LINE @ DOWN-LINE @ ELSE -1000 DUP THEN DOWNMOST ! UPMOST !
  DUP FOR R@ 1- PART#  20 R. 2 < 24 R. 0= AND IF 14 R. UPMOST @ MAX UPMOST !  18 R. DOWNMOST @ MAX DOWNMOST ! THEN NEXT
  FOR R@ 1- PART#  20 R. 1 = IF  14 R. 18 R. +                                         \ those at the top or the bottom
      24 R. 1 = IF DUP UPMOST @ - DOWNMOST @ MAX DOWNMOST ! THEN  24 R. 2 = IF DUP DOWNMOST @ - UPMOST @ MAX UPMOST ! THEN DROP THEN NEXT ;
: TOP-OF   ( -- y ) \ of this part
  24 R. 1 = IF Y @ 14 R. + ELSE 24 R. 2 = IF BASE @ DOWNMOST @ + 18 R. - ELSE BASE @ THEN THEN 1C R. + ;
: OUT-PART ( -- )
  20 R. 1 = IF 4 R. 8 R. C R. DX @ + TOP-OF MOVED EXIT THEN
  0 R. STYLE-OF .HIDDEN + C@ IF EXIT THEN
  20 R. 2 = IF 24 R. IF USED @ C R. - 10 R! THEN
    0 R. 0 BASE @ 1C R. + C R. DX @ + 10 R. RECORD,  14 R. 18 R. + OVER C + !  LAID> @ SWAP 10 + ! EXIT THEN
  4 R. 8 R. < IF 0 R. 1 BASE @ 1C R. + C R. DX @ + 10 R. RECORD,  4 R. OVER C + !  8 R. 4 R. - SWAP 10 + ! THEN ;
: OUT-LINE ( n -- ) \ the first n parts are a line, USED wide
  STY @ >R HOST-LETTERS  DUP HEIGHTS  Y @ UPMOST @ + BASE !
  .ALIGN S@ DUP 0= IF ELSE LINE-W @ USED @ - 0 MAX SWAP 1 > IF 2 / THEN THEN LINE-X @ + DX !
  0 BEGIN 2DUP > WHILE DUP PART# OUT-PART 1+ REPEAT 2DROP
  BASE @ DUP BASE1 ! DOWNMOST @ + Y !  0 LINE? !  R> STY ! LETTERS ;
: PART+    ( node from to w kind -- ) \ one more at PEN
  RUNS> @ RUNS# 1- > IF RUNS? IF PEN @ TRAIL @ - USED ! RUNS> @ RUNS0 @ - OUT-LINE FRESH-LINE START-LINE THEN THEN
  RUNS> @ RUNS# 1- MIN RUN RN !  RN @ RUNS @ - 28 / 1+ RUNS> !
  20 R! 10 R! 8 R! 4 R! 0 R!  PEN @ C R!  0 24 R!
  UP-LINE @ SHIFT @ + 14 R!  DOWN-LINE @ SHIFT @ - 18 R!  UP# @ SHIFT @ + NEGATE 1C R! ;
: OPEN-DECO ( node -- ) \ the box of an element in the line
  STY @ >R DUP USE LETTERS  DUP 0 0 0 2 PART+  1 24 R!
  0 PADDED UP# @ + SHIFT @ + DUP NEGATE 1C R!  14 R!  TALL# @ UP# @ - 2 PADDED + SHIFT @ - 18 R!  DROP  R> STY ! LETTERS ;
: REOPEN   ( n -- ) \ the first n of them, in a new line
  0 BEGIN 2DUP > WHILE DUP DECOS0 @ + 4 * DECOS + @ OPEN-DECO 1+ REPEAT 2DROP ;
: END-LINE ( -- )
  LINE? @ IF PEN @ TRAIL @ - USED !  RUNS? IF LAST-RUN RN ! 20 R. 0= IF 10 R. TRAIL @ - 10 R! THEN THEN  RUNS> @ RUNS0 @ - OUT-LINE THEN  FRESH-LINE  #DECOS @ DECOS0 @ - REOPEN ;
: NEW-LINE ( -- ) START-LINE END-LINE ;                  \ also an empty one
: MARK     ( blank -- ) \ here the line may be broken; the blank is not needed then
  RUNS? IF RUNS> @ 1- DUP B-RUN ! RUN RN !  B-BLANK !  8 R. B-TO !  10 R. B-W !  PEN @ B-PEN !  0 B-FROM ! ELSE DROP THEN ;
VARIABLE KEPT   VARIABLE MOVED-BY
: BREAK-LINE ( -- ) \ there. What comes after goes behind the parts and back again
  B-PEN @ DUP USED !  B-BLANK @ + MOVED-BY !  0 KEPT !
  RUNS# RUN  B-RUN @ RUN RN !  B-FROM @ IF  RN @ OVER 28 CELLS>  1 KEPT !
    B-FROM @ OVER 4 + !  10 R. B-W @ - B-BLANK @ - OVER 10 + !  C R. B-W @ + B-BLANK @ + OVER C + ! THEN DROP
  20 R. 0= IF B-TO @ 8 R! B-W @ 10 R! THEN
  RUNS> @ B-RUN @ - 1-  B-RUN @ 1+ RUN  KEPT @ RUNS# + RUN  ROT DUP KEPT +!  28 * CELLS>
  PEN @ >R  BLANK? @ >R  TRAIL @ >R  B-RUN @ 1+ RUNS0 @ - OUT-LINE  FRESH-LINE
  #DECOS @ DECOS0 @ -  KEPT @ FOR RUNS# R@ + 1- RUN RN !  20 R. 2 = 24 R. AND IF 1- THEN NEXT REOPEN
  0 BEGIN DUP KEPT @ < WHILE  DUP RUNS# + RUN RN !  C R. MOVED-BY @ - C R!
    RN @ RUNS> @ RUN 28 CELLS>  RUNS> @ 1+ RUNS# MIN RUNS> !  1+ REPEAT DROP
  R> TRAIL !  R> BLANK? !  R> MOVED-BY @ - PEN !  START-LINE ;

\ --- letters into the line ---
CREATE WHAT-TEXT 1C ALLOT           \ kept aside too while waiting floats are laid out
WHAT-TEXT CONSTANT TEXT-NODE   WHAT-TEXT 4 + CONSTANT SPACES   WHAT-TEXT 8 + CONSTANT T>   WHAT-TEXT C + CONSTANT WW   WHAT-TEXT 10 + CONSTANT CAPITALS
: WRAPS?   ( -- f ) SPACES @ DUP 0= SWAP 3 < 0= OR ;
: PUT      ( from to w -- )
  DUP >R  RUNS? IF LAST-RUN RN !  0 R. TEXT-NODE @ = 20 R. 0= AND ELSE 0 THEN IF
    RN @ 10 + +!  8 R!  RUNS> @ 1- B-RUN @ = B-FROM @ 0= AND IF B-FROM ! ELSE DROP THEN
  ELSE >R >R TEXT-NODE @ SWAP R> R> 0 PART+ THEN  R> PEN +! ;
: TOO-WIDE? ( w -- f ) PEN @ + LINE-W @ > ;
: MAKE-ROOM ( w -- ) \ for something so wide
  START-LINE BEGIN DUP TOO-WIDE? WHILE
    B-RUN @ 0< 0= IF BREAK-LINE ELSE
    RUNS? 0= Y @ NEXT-FLOAT-END Y @ > AND IF Y @ NEXT-FLOAT-END Y !  0 LINE? ! START-LINE ELSE DROP EXIT THEN THEN REPEAT DROP ;
: A-WORD   ( from to w -- ) DUP MAKE-ROOM PUT  0 BLANK? !  0 TRAIL ! ;
: A-BLANK  ( from to -- )
  BLANK? @ IF 2DROP EXIT THEN
  RUNS? IF LAST-RUN RN !  0 R. TEXT-NODE @ = 20 R. 0= AND ELSE 0 THEN 0= IF OVER TEXT-NODE @ SWAP DUP 0 0 PART+ THEN
  NIP 20 WIDTH-OF  WRAPS? IF DUP MARK THEN  DUP TRAIL !  -1 BLANK? !
  LAST-RUN RN !  DUP 10 R. + 10 R!  PEN +!  8 R! ;
: BLANK    ( c -- f ) 21 < ;
: ALONE?   ( c -- f ) 2E80 FFA0 WITHIN ;                  \ Chinese and the like: a line may be broken beside each
: AS-SHOWN ( c -- c' ) \ with text-transform; CAPITALS 3 is for the first letter of a word
  CAPITALS @ IF DUP LETTER? IF CAPITALS @ 2 = IF LOW ELSE CAPITALS @ 1 = WW @ 0= OR IF UPC THEN THEN THEN THEN ;
: UNDRAWN? ( c -- f ) DUP AD = OVER 200B 2010 WITHIN OR SWAP FEFF = OR ;
: LETTERS> ( -- ) \ a word from T>
  T> @ DUP  0 WW !                                                                     ( start here )
  BEGIN DUP STOP @ < WHILE
    DUP CHAR+ DUP BLANK OVER AND IF 2DROP  SWAP OVER WW @ A-WORD T> ! EXIT THEN        ( start here next c )
    DUP ALONE? WW @ AND IF 2DROP  SWAP OVER WW @ A-WORD T> ! WRAPS? IF 0 MARK THEN EXIT THEN
    DUP 0= OVER UNDRAWN? OR IF 0 ELSE DUP AS-SHOWN WIDTH-OF THEN                       ( start here next c w )
    DUP WW @ + CW @ > FITTED @ AND WRAPS? AND WW @ AND IF 2DROP DROP SWAP OVER WW @ A-WORD T> ! 0 MARK EXIT THEN
    WW +!  DUP 2D = OVER 2013 2015 WITHIN OR >R OVER T> @ - 1 > R> AND SWAP DUP ALONE? SWAP 200B = OR OR IF
      NIP SWAP OVER WW @ A-WORD T> ! WRAPS? IF 0 MARK THEN EXIT THEN
    NIP REPEAT  SWAP OVER WW @ A-WORD T> ! ;
: LINE-END ( from to -- ) 2DROP NEW-LINE ;
: STRING   ( a u how -- ) \ into the lines, as letters of TEXT-NODE and the style in STY
  HOW !  OVER + STOP !  T> !  LETTERS  .SPACES S@ SPACES !  .CAPITALS S@ CAPITALS !
  BEGIN T> @ STOP @ < WHILE
    T> @ DUP CHAR+ DUP BLANK OVER AND IF                                               ( from to c )
      OVER T> !
      SPACES @ DUP 1 = SWAP 3 = OR IF
        DUP A = IF DROP LINE-END ELSE
        START-LINE 0 BLANK? !
        9 = IF 2DROP  20 WIDTH-OF 8 * PEN @ OVER MOD - PEN +!  0 0 0 0 0 PART+ ELSE 20 WIDTH-OF PUT  WRAPS? IF 0 MARK THEN THEN THEN
      ELSE A = SPACES @ 4 = AND IF LINE-END ELSE A-BLANK THEN THEN
    ELSE 2DROP DROP LETTERS> THEN REPEAT ;
: TEXT     ( n -- ) DUP TEXT-NODE !  DUP USE  DUP TEXT-OF ROT FLAGS-OF 1 AND STRING ;

\ --- how wide is it? The least, where nothing but a word fits in a line, and the most, with all in one line ---
VARIABLE M-PEN   VARIABLE M-MOST   VARIABLE M-WORD   VARIABLE M-LEAST   VARIABLE M-TRAIL
VARIABLE BUDGET                    \ letters we may still measure: elements in each other measure again and again
VARIABLE 'M-WALK                   \ ( first end -- )
: M-BREAK  ( -- ) M-WORD @ M-LEAST @ MAX M-LEAST !  0 M-WORD ! ;
: M-END    ( -- ) M-BREAK  M-PEN @ M-TRAIL @ - M-MOST @ MAX M-MOST !  0 M-PEN !  -1 BLANK? !  0 M-TRAIL ! ;
: M-ADD    ( w -- ) DUP M-PEN +! M-WORD +! ;
: M-BLANK  ( -- ) 20 WIDTH-OF DUP M-PEN +!  WRAPS? IF M-TRAIL ! M-BREAK ELSE M-WORD +! THEN  -1 BLANK? ! ;
: M-LETTER ( c -- )
  DUP BLANK IF SPACES @ DUP 1 = SWAP 2 > OR IF A = IF M-END EXIT THEN  SPACES @ 4 = BLANK? @ AND 0= IF M-BLANK THEN
    ELSE DROP BLANK? @ 0= IF M-BLANK THEN THEN EXIT THEN
  DUP UNDRAWN? IF DROP EXIT THEN  0 BLANK? !  0 M-TRAIL !
  DUP ALONE? IF M-BREAK THEN  DUP AS-SHOWN WIDTH-OF DUP WW ! M-ADD  DUP 2D = SWAP ALONE? OR WRAPS? AND IF M-BREAK THEN ;
: M-STRING ( a u how -- )
  OVER NEGATE BUDGET +!  BUDGET @ 0< IF 2DROP DROP 100 M-ADD EXIT THEN
  LETTERS .SPACES S@ SPACES !  .CAPITALS S@ CAPITALS !  0 WW !  ['] M-LETTER DECODED ;
: ATTR#    ( n name u default -- n ) \ a number; not below 0
  >R ATTR-OF IF DUP IF OVER C@ 30 3A WITHIN ELSE 0 THEN IF ['] A-NUMBER READING 3E8 / R> DROP ELSE 2DROP R> THEN ELSE R> THEN ;
: TYPE?    ( n str u -- f ) ROT S" type" ATTR-OF IF 2SWAP IS? ELSE 2DROP 0 THEN ;

\ --- pictures and forms ---
VARIABLE PW   VARIABLE PH   VARIABLE RW   VARIABLE RH           \ size here; that of the picture itself, in pixels of CSS, 0 0 if not known
: BY-RATIO ( -- ) RW @ IF PW @ RH @ RW @ SCALE PH ! THEN ;
: NO-WIDER ( w auto? -- ) OVER PW @ < IF SWAP PW ! IF BY-RATIO THEN ELSE 2DROP THEN ;
: PICTURE-SIZE ( n -- w h )
  DUP S" width" 0 ATTR# RW !  DUP S" height" 0 ATTR# RH !  RW @ 0= RH @ 0= OR IF DUP 'PICTURE @ EXECUTE RH ! RW ! THEN
  .HIGH FIXED? IF .HIGH HIGH PADS-Y - ELSE -1 THEN PH !  .WIDE GIVEN? IF .WIDE LEN OUTSIDE PADS-X - ELSE -1 THEN PW !
  PW @ 0< IF PH @ 0< IF RW @ ZOOM @ * PW !  RH @ ZOOM @ * PH !  RW @ 0= IF TAG-OF T svg = IF SIZE# @ DUP PW ! PH ! THEN ELSE DROP THEN
      ELSE DROP RH @ IF PH @ RW @ RH @ SCALE ELSE PH @ THEN PW ! THEN
    ELSE DROP PH @ 0< IF 0 PH ! BY-RATIO THEN THEN
  .MAX-WIDE GIVEN? IF .MAX-WIDE LEN OUTSIDE PADS-X - .HIGH FIXED? 0= NO-WIDER THEN
  .MAX-HIGH FIXED? IF .MAX-HIGH HIGH PADS-Y - DUP PH @ < IF PH !  .WIDE GIVEN? 0= RH @ AND IF PH @ RW @ RH @ SCALE PW ! THEN ELSE DROP THEN THEN
  FITTED @ IF CW @ PADS-X - 0 MAX -1 NO-WIDER THEN  PW @ PH @ ;
: VALUE-OF ( n -- a u ) \ what stands in the input
  DUP S" checkbox" TYPE? OVER S" radio" TYPE? OR IF DROP S" " EXIT THEN
  DUP S" value" ATTR-OF IF ROT DROP EXIT THEN  DUP S" placeholder" ATTR-OF IF ROT DROP EXIT THEN
  DUP S" submit" TYPE? IF DROP S" Submit" EXIT THEN  S" reset" TYPE? IF S" Reset" ELSE S" " THEN ;
: BUTTON?  ( n -- f ) DUP S" submit" TYPE? OVER S" button" TYPE? OR SWAP S" reset" TYPE? OR ;
: LINE-H   ( -- n ) UP-LINE @ DOWN-LINE @ + ;
: ALONE-M  ( xt -- least most ) \ of what it measures
  M-PEN @ >R M-MOST @ >R M-WORD @ >R M-LEAST @ >R M-TRAIL @ >R BLANK? @ >R
  0 M-PEN ! 0 M-MOST ! 0 M-WORD ! 0 M-LEAST ! 0 M-TRAIL ! -1 BLANK? !  EXECUTE M-END  M-LEAST @ M-MOST @
  R> BLANK? ! R> M-TRAIL ! R> M-LEAST ! R> M-WORD ! R> M-MOST ! R> M-PEN ! ;
VARIABLE WHICH                     \ the node ALONE-M is for
: M-VALUE  ( -- ) WHICH @ VALUE-OF 2 M-STRING ;
: M-OPTIONS ( -- ) WHICH @ DUP NEXT-OF SWAP BEGIN 2DUP > WHILE DUP TAG-OF T #text = IF DUP TEXT-OF 0 M-STRING M-END THEN 1+ REPEAT 2DROP ;
: FORM-SIZE ( n -- w h )
  LETTERS  DUP WHICH !  DUP TAG-OF
  DUP T textarea = IF DROP  DUP S" cols" 14 ATTR# 30 WIDTH-OF *  SWAP S" rows" 2 ATTR# LINE-H * ELSE
  T select = IF DROP ['] M-OPTIONS ALONE-M NIP 14 ZOOM @ * + LINE-H ELSE
  DUP BUTTON? IF DROP ['] M-VALUE ALONE-M NIP ELSE S" size" 14 ATTR# SIZE# @ * 8D 100 SCALE THEN LINE-H THEN THEN
  .HIGH FIXED? IF DROP .HIGH HIGH PADS-Y - THEN  .WIDE GIVEN? IF NIP .WIDE LEN OUTSIDE PADS-X - SWAP THEN
  SWAP .MAX-WIDE GIVEN? IF .MAX-WIDE LEN OUTSIDE PADS-X - MIN THEN  FITTED @ IF CW @ PADS-X - 0 MAX MIN THEN SWAP ;
: PICTURE? ( n -- f ) TAG-OF IN{ img svg embed } ;
: FORM?    ( n -- f ) TAG-OF IN{ input select textarea } ;
: REPLACED? ( n -- f ) TAG-OF IN{ img svg embed input select textarea } ;
: OWN-SIZE ( n -- w h ) DUP PICTURE? IF PICTURE-SIZE ELSE FORM-SIZE THEN ;
: LIKE-LETTERS? ( n -- f ) \ a picture of which we know nothing: its alt text
  DUP TAG-OF T img = IF DUP USE PICTURE-SIZE OR 0= ELSE DROP 0 THEN ;

\ --- elements measured: with the border, without margins. STY is that of the element ---
VARIABLE 'M-TABLE   VARIABLE 'M-FLEX         \ ( n -- ) to M-LEAST and M-MOST
VARIABLE M-DEPTH
: M-INSIDE ( -- )
  WHICH @  DUP TAG-OF T #text = IF DUP TEXT-OF ROT FLAGS-OF 1 AND M-STRING EXIT THEN
  DUP SHOWN DUP @TABLE = SWAP @INLINE-TABLE = OR IF 'M-TABLE @ EXECUTE EXIT THEN
  DUP SHOWN B D WITHIN .FLEX S@ 1 AND 0= AND IF 'M-FLEX @ EXECUTE EXIT THEN
  DUP CHILD SWAP NEXT-OF 'M-WALK @ EXECUTE ;
: MEASURE-IN ( n -- least most ) \ whatever width it should have
  M-DEPTH @ 20 > IF DROP 0 100 EXIT THEN  1 M-DEPTH +!
  DUP >R WHICH ! ['] M-INSIDE ALONE-M  R> USE  PADS-X + SWAP PADS-X + SWAP  -1 M-DEPTH +! ;
: MEASURE  ( n -- least most )
  DUP USE  DUP REPLACED? IF OWN-SIZE DROP PADS-X + DUP EXIT THEN
  .WIDE FIXED? IF DROP .WIDE LEN OUTSIDE CLAMPED DUP EXIT THEN
  MEASURE-IN CLAMPED SWAP CLAMPED SWAP ;
: MARGINS-X ( -- n ) 1 MARGIN 3 MARGIN + ;
: M-TEXT   ( n -- ) DUP USE DUP TEXT-OF ROT FLAGS-OF 1 AND M-STRING ;
: M-ONE    ( n -- )
  DUP TAG-OF  DUP T #text = IF DROP M-TEXT EXIT THEN
  DUP 4 < IF 2DROP EXIT THEN  T br = IF DROP M-END EXIT THEN  DUP USE
  .SHOW S@ 0= IF DROP EXIT THEN
  DUP LIKE-LETTERS? IF S" alt" ATTR-OF IF 2 M-STRING THEN EXIT THEN
  .SHOW S@ @INLINE = .FLOAT S@ 0= AND OVER REPLACED? 0= AND IF
    MARGINS-X PADS-X + M-ADD  DUP CHILD SWAP NEXT-OF 'M-WALK @ EXECUTE EXIT THEN
  .FLOAT S@ 0= .SHOW S@ DUP @INLINE = OVER @INLINE-BLOCK = OR SWAP B > OR 0= AND IF           \ a block
    M-END  MEASURE MARGINS-X TUCK + M-MOST @ MAX M-MOST !  + M-LEAST @ MAX M-LEAST ! EXIT THEN
  M-BREAK MEASURE MARGINS-X TUCK +  M-PEN +!  + M-LEAST @ MAX M-LEAST !  0 BLANK? ! 0 M-TRAIL ! ;
: FLAT     ( first end xt -- ) \ only the texts in them
  >R SWAP BEGIN 2DUP > WHILE
    DUP TAG-OF T #text = IF DUP R@ EXECUTE 1+ ELSE  DUP TAG-OF 4 < IF 1+ ELSE  DUP SHOWN IF 1+ ELSE NEXT-OF THEN THEN THEN REPEAT 2DROP R> DROP ;
VARIABLE LEVEL#                    \ so many boxes are in each other: the stacks have an end
30 CONSTANT LEVELS
: DEEPER   ( xt -- ) 1 LEVEL# +! EXECUTE -1 LEVEL# +! ;
: M-WALK   ( first end -- )
  LEVEL# @ LEVELS > IF ['] M-TEXT FLAT EXIT THEN
  1 LEVEL# +!  BEGIN 2DUP < WHILE >R DUP M-ONE NEXT-OF R> REPEAT 2DROP  -1 LEVEL# +! ;
' M-WALK 'M-WALK !
: FIT-W    ( n -- w ) \ width with the border of what is as wide as it needs; STY is set
  DUP USE  DUP REPLACED? IF OWN-SIZE DROP PADS-X + EXIT THEN
  .WIDE GIVEN? IF DROP .WIDE LEN OUTSIDE ELSE MEASURE CW @ MARGINS-X - MIN MAX THEN CLAMPED  FITTED @ IF CW @ DUP MARGINS-X - MAX MIN THEN ;

\ --- boxes. What each needs until it is done is in a frame of 40 bytes ---
VARIABLE F
: F@       ( offset -- n ) F @ + @ ;
: F!       ( n offset -- ) F @ + ! ;
: F+       ( -- old roof ) F @ ROOF @  40 BORROW F ! ;
: F-       ( old roof -- ) ROOF ! F ! ;
VARIABLE 'WALK                     \ ( first end -- ) lay out these nodes
VARIABLE 'TABLE   VARIABLE 'FLEX   \ ( n -- ) the inside of them
: INSIDE   ( n -- )
  DUP TAG-OF T #text = IF TEXT EXIT THEN                                               \ straight in a flex box
  DUP REPLACED? IF
      DUP PICTURE? IF DROP EXIT THEN
      DUP USE  DUP OWN-SIZE NIP Y @ + >R
      DUP TAG-OF T input = IF DUP TEXT-NODE ! VALUE-OF DUP IF 2 STRING ELSE 2DROP THEN ELSE DUP CHILD SWAP NEXT-OF 'WALK @ EXECUTE THEN
      END-LINE  R> Y @ MAX Y ! EXIT THEN
  LEVEL# @ LEVELS > 0= IF  DUP SHOWN DUP @TABLE = OVER @INLINE-TABLE = OR IF DROP 'TABLE @ DEEPER EXIT THEN
    B D WITHIN IF 'FLEX @ DEEPER EXIT THEN THEN
  DUP CHILD SWAP NEXT-OF 'WALK @ EXECUTE ;
: LIST?    ( n -- f ) TAG-OF IN{ ol ul menu dir } ;
80000000 CONSTANT NOWHERE
: MARK-OF  ( n -- ) \ the disc or number of a list item, once its inside is done; the record of its box is at C F@
  DUP USE  .MARK S@ 8 = IF DROP EXIT THEN
  C F@ Y-OF NOWHERE = IF NEW-LINE THEN                                                 \ an empty one
  C F@ 14 + BEGIN DUP LAID> @ U< IF DUP KIND 1 = 0= ELSE 0 THEN WHILE 14 + REPEAT       \ its first letters
  DUP LAID> @ U< IF DUP Y-OF SWAP NODE-AT USE LETTERS UP# @ + ELSE DROP C F@ Y-OF  OVER USE LETTERS  0 PADDED + UP-LINE @ + THEN
  OVER USE LETTERS UP# @ -                                                             ( n y )
  3 SWAP CX @ SIZE# @ 3 * 8 / - 0 RECORD,  ITEM# @ SWAP C + ! ;
: BOX      ( n x w -- ) \ at Y; margins are up to who calls
  F+ >R >R  8 F! 4 F! 0 F!  APART @ 10 F!  0 APART !
  CX @ 14 F!  CW @ 18 F!  HOST @ 1C F!  FLOATS0 @ 20 F!  DECOS0 @ 24 F!  ITEM# @ 30 F!  SHIFT @ 34 F!
  0 F@ USE  LAID> @ C F!
  0 F@  DUP PICTURE? 2 AND  NOWHERE 4 F@ 8 F@ RECORD, UNSET,
  0 PADDED DUP 10 F@ OR IF SETTLE THEN Y +!  2 PADDED 28 F!
  .MIN-HIGH HIGH .HIGH HIGH MAX  0 F@ SHOWN @TD = IF DROP 0 THEN  0 F@ PICTURE? IF DROP 0 F@ OWN-SIZE NIP PADS-Y + THEN 2C F!
  .HOW S@ 2 AND .HIGH SW@ 4000 = .MAX-HIGH SW@ 4000 = OR AND 38 F!                      \ closed: there is something in it, but not to see
  4 F@ 3 PADDED + CX !  8 F@ PADS-X - 0 MAX CW !  0 F@ HOST !
  #DECOS @ DECOS0 !  0 SHIFT !  10 F@ IF #FLOATS @ FLOATS0 ! THEN
  0 F@ LIST? IF 0 F@ S" start" 1 ATTR# 1- ITEM# ! THEN
  .INDENT SW@ 4000 -  FRESH-LINE PEN !
  38 F@ 0= IF 0 F@ INSIDE THEN  END-LINE
  0 F@ SHOWN @TD = QUIRKS @ AND IF 0 M+ ! THEN
  10 F@ IF SETTLE  Y @ 3 FLOATS-END Y !  FLOATS0 @ #FLOATS ! THEN
  0 F@ SHOWN @ITEM = IF 0 F@ MARK-OF THEN
  14 F@ CX !  18 F@ CW !  1C F@ HOST !  20 F@ FLOATS0 !  24 F@ DECOS0 !  30 F@ ITEM# !  34 F@ SHIFT !
  28 F@ 2C F@ OR IF SETTLE THEN
  C F@  DUP Y-OF NOWHERE = IF 0 ELSE Y @ 28 F@ + OVER Y-OF - 2C F@ MAX  2DUP SWAP Y-OF + Y ! THEN
  OVER C + !  LAID> @ SWAP 10 + !  FRESH-LINE  R> R> F- ;

: CROSSED  ( -- n ) \ align-items, in a flex column
  HOST @ STYLE-OF DUP .SHOW + C@ B D WITHIN OVER .FLEX + C@ 1 AND AND IF .CROSS + C@ ELSE DROP 0 THEN ;
: BLOCK-W  ( n -- w ) \ with the border
  DUP SHOWN DUP @TABLE = SWAP @INLINE-TABLE = OR OVER REPLACED? OR .WIDE SW@ FFFE = OR CROSSED OR IF FIT-W EXIT THEN  DROP
  .WIDE GIVEN? IF .WIDE LEN OUTSIDE ELSE CW @ MARGINS-X - PADS-X MAX THEN CLAMPED  FITTED @ IF CW @ DUP MARGINS-X - MAX MIN THEN ;
: AUTO?    ( side -- f ) 2* .MARGIN + SW@ AUTO = ;
: BLOCK-X  ( w -- x )
  CW @ SWAP - MARGINS-X - 0 MAX                                                        ( free )
  3 AUTO? IF 1 AUTO? IF 2 / THEN ELSE  1 AUTO? 0= HOST @ STYLE-OF .ALIGN + C@ 3 = AND IF 2 / ELSE CROSSED DUP 1 = IF DROP 2 / ELSE 3 = 0= IF DROP 0 THEN THEN THEN THEN  CX @ + 3 MARGIN + ;
: BESIDE-FLOATS ( x w fixed? -- x w ) \ a box with its own inside goes beside floats if it can, else below
  #FLOATS @ FLOATS0 @ = IF DROP EXIT THEN  SETTLE
  IF BEGIN Y @ RIGHT-AT Y @ LEFT-AT - OVER <  Y @ NEXT-FLOAT-END Y @ > AND WHILE Y @ NEXT-FLOAT-END Y ! REPEAT
    SWAP Y @ LEFT-AT MAX SWAP
  ELSE OVER + Y @ RIGHT-AT MIN SWAP Y @ LEFT-AT MAX SWAP OVER - 0 MAX THEN ;
: CLEAR-TO ( sides -- )
  ?DUP IF HERE-Y SWAP FLOATS-END DUP HERE-Y > IF SETTLE Y ! ELSE DROP THEN THEN ;
: ITS-OWN? ( -- f ) \ do floats and margins of what is in it stay in it? Of STY
  .SHOW S@ DUP 5 = OVER B = OR OVER D = OR SWAP C = OR .HOW S@ 2 AND OR HOST @ 0= OR  HOST @ SHOWN B D WITHIN OR ;
: IN-CELL? ( -- f ) QUIRKS @ HOST @ TAG-OF IN{ td th } AND ;
: FIRST?   ( n -- f ) HOST @ BEGIN 1+ 2DUP > WHILE DUP TAG-OF DUP 3 > SWAP T #text = IF DROP DUP BLANK-NODE? 0= THEN IF 2DROP 0 EXIT THEN REPEAT 2DROP -1 ;
: BLOCK    ( n -- )
  END-LINE  >R  R@ USE  .CLEAR S@ CLEAR-TO  IN-CELL? IF R@ FIRST? ELSE 0 THEN 0= IF 0 MARGIN MARGIN+ THEN
  .SHOW S@ @ITEM = IF R@ S" value" ITEM# @ 1+ ATTR# ITEM# ! THEN
  R@ BLOCK-W  R@ USE  DUP BLOCK-X SWAP                                                 ( x w )
  ITS-OWN? IF .WIDE GIVEN? .SHOW S@ @TABLE = OR R@ REPLACED? OR BESIDE-FLOATS -1 ELSE 0 THEN APART !
  R@ ROT ROT BOX  R> USE 2 MARGIN MARGIN+ ;

\ --- what is laid out by itself, and then put somewhere ---
VARIABLE A-FROM   VARIABLE A-TO   VARIABLE A-H   VARIABLE A-BASE   VARIABLE A-W
: LAY-APART ( n w -- ) \ its records start at A-FROM; w with the border
  ROOF @ >R  /NOW BORROW DUP >R NOW-AT SWAP /NOW CELLS>  LAID> @ >R  DUP >R
  0 Y ! 0 M+ ! 0 M- ! 0 CX ! 0 SHIFT ! NOWHERE BASE1 !  #FLOATS @ FLOATS0 !  #UNSET @ UNSET0 !  RUNS> @ RUNS0 !  #DECOS @ DECOS0 !
  #WAITS @ WAIT0 !  -1 APART !  OVER HOST !  0 SWAP BOX  SETTLE  Y @ A-H !  BASE1 @ A-BASE !  LAID> @ A-TO !
  R> A-W !  R> A-FROM !  R> NOW-AT /NOW CELLS>  R> ROOF ! ;
VARIABLE FL-W   VARIABLE FL-H   VARIABLE FL-Y
: FLOAT    ( n -- )
  LINE? @ 0= #UNSET @ UNSET0 @ > AND #WAITS @ 10 < AND IF WAIT EXIT THEN
  >R  R@ USE  R@ R@ FIT-W LAY-APART  R@ USE
  A-W @ MARGINS-X + FL-W !  A-H @ 0 MARGIN + 2 MARGIN + FL-H !
  LINE? @ IF Y @ FL-W @ TOO-WIDE? IF HOST-LETTERS LINE-H + R@ USE THEN ELSE HERE-Y THEN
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
  STY @ >R CX @ >R CW @ >R HOST @ >R  HOW @ WHAT-TEXT 14 + !  STOP @ WHAT-TEXT 18 + !
  ROOF @ DUP >R  1C BORROW DUP >R WHAT-TEXT SWAP 1C CELLS> DROP  WAIT0 @ #WAITS @ OVER - FOR                                          ( i )
    DUP 10 * WAITS + DUP 4 + @ CX !  DUP 8 + @ CW !  DUP C + @ HOST !  @ FLOAT 1+ NEXT DROP  WAIT0 @ #WAITS !
  R> WHAT-TEXT 1C CELLS>  R> ROOF !  WHAT-TEXT 14 + @ HOW !  WHAT-TEXT 18 + @ STOP !
  R> HOST ! R> CW ! R> CX ! R> STY ! LETTERS ;
' FLOATS-WAITED 'FLOAT !
: LINE-WRAPS? ( -- f ) HOST @ STYLE-OF .SPACES + C@ SPACES !  WRAPS? ;
: RAISED   ( -- n ) \ by vertical-align: sub or super
  .RISE S@ DUP 1 = IF DROP SIZE# @ 6 * 19 / 1+ NEGATE ELSE 2 = IF SIZE# @ 2 * 5 / 1+ ELSE 0 THEN THEN ;
: IN-LINE  ( n -- ) \ a box in the line: a picture, a button, an inline-block
  >R  R@ USE  R@ R@ FIT-W LAY-APART  R@ USE LETTERS
  LINE-WRAPS? BLANK? @ 0= AND IF 0 MARK THEN  A-W @ MARGINS-X + MAKE-ROOM  R@ USE LETTERS
  R@ A-FROM @ A-TO @ A-W @ MARGINS-X + DUP >R 1 PART+  R> PEN +!  3 MARGIN C R. + C R!
  A-H @ 0 MARGIN + 2 MARGIN +                                                          ( height )
  R@ REPLACED? A-BASE @ NOWHERE = OR .HOW S@ 2 AND OR IF DUP ELSE A-BASE @ 0 MARGIN + THEN                          ( height up )
  R@ FORM? IF DROP 0 MARGIN 0 PADDED + UP-LINE @ + THEN
  .RISE S@ DUP 3 = IF DROP 1 24 R! ELSE DUP 5 = IF DROP 2 24 R! ELSE 4 = IF DROP DUP 2 / SIZE# @ 2 RSHIFT + ELSE RAISED + THEN THEN THEN
  SHIFT @ +  DUP 14 R!  DUP NEGATE 0 MARGIN + 1C R!  - 18 R!
  0 BLANK? !  0 TRAIL !  R> DROP  LINE-WRAPS? IF 0 MARK THEN ;
: ANY-BOX? ( -- f ) .BACK STY @ + @ FF000000 = 0=  0 BORDER-W 1 BORDER-W 2 BORDER-W 3 BORDER-W OR OR OR 0= 0= OR ;
: CLOSE-DECO ( node -- )
  -1 #DECOS +!  RUNS> @ RUNS0 @ - FOR R@ 1- PART#  20 R. 2 = 24 R. AND IF DUP 0 R. = IF PEN @ C R. - 10 R!  0 24 R! THEN THEN NEXT DROP ;
: INLINE   ( n -- )
  DUP USE LETTERS  SHIFT @ >R  RAISED SHIFT +!  3 MARGIN PEN +!
  ANY-BOX? #DECOS @ DEEPEST < AND DUP >R IF DUP OPEN-DECO  DUP #DECOS @ 4 * DECOS + !  1 #DECOS +! THEN
  PADS-X IF START-LINE THEN  3 PADDED PEN +!  DUP CHILD OVER NEXT-OF 'WALK @ EXECUTE
  DUP USE LETTERS  1 PADDED PEN +!  R> IF DUP CLOSE-DECO THEN  1 MARGIN PEN +!  R> SHIFT !  DROP ;
: NODE-IN  ( n -- )
  DUP TAG-OF  DUP T #text = IF DROP TEXT EXIT THEN  4 < IF DROP EXIT THEN
  DUP USE  .SHOW S@ 0= IF DROP EXIT THEN
  DUP TAG-OF T br = IF DROP .CLEAR S@ NEW-LINE CLEAR-TO EXIT THEN  DUP TAG-OF T wbr = IF DROP 0 MARK EXIT THEN
  DUP LIKE-LETTERS? IF DUP TEXT-NODE !  S" alt" ATTR-OF IF 2 STRING THEN EXIT THEN
  .FLOAT S@ IF FLOAT EXIT THEN
  .SHOW S@ DUP @INLINE = IF DROP DUP REPLACED? IF IN-LINE ELSE INLINE THEN EXIT THEN
  DUP @INLINE-BLOCK = SWAP B > OR IF IN-LINE ELSE BLOCK THEN ;
: WALK     ( first end -- )
  LEVEL# @ LEVELS > IF ['] TEXT FLAT EXIT THEN
  1 LEVEL# +!  BEGIN 2DUP < WHILE >R DUP NODE-IN NEXT-OF R> REPEAT 2DROP  -1 LEVEL# +! ;
' WALK 'WALK !

\ --- tables. What is known of the columns, 80 at most, is in a frame of C40 bytes ---
80 CONSTANT COLS#
VARIABLE TB
: T@       ( offset -- n ) TB @ + @ ;
: T!       ( n offset -- ) TB @ + ! ;
0 CONSTANT #COLS   4 CONSTANT GAP   8 CONSTANT COL   C CONSTANT ROW-Y   10 CONSTANT ROW-H   14 CONSTANT REST   18 CONSTANT JOINED
: COLUMN   ( i array -- a ) SWAP 4 * + TB @ + ;
: LEAST    ( i -- a ) 40 COLUMN ;                      \ width, at first only what it must have
: MOST     ( i -- a ) 240 COLUMN ;
: WANT     ( i -- a ) 440 COLUMN ;                     \ 0 nothing, 1 it has a width, below 0 percent, -10 for each
: SPAN     ( i -- a ) 640 COLUMN ;                     \ so many rows more a cell from above goes on
: CELL     ( i -- a ) 840 COLUMN ;                     \ the record of the cell that begins there, until its last row is done
: START    ( i -- a ) A40 COLUMN ;
: T+       ( -- old roof ) TB @ ROOF @  C40 BORROW DUP C40 ERASE TB ! ;
: T-       ( old roof -- ) ROOF ! TB ! ;
VARIABLE ROW-NODE                  \ <tr> of the row, or 0
: FOR-ROWS ( table xt -- ) \ xt ( first end -- ) gets the nodes of a row
  >R DUP NEXT-OF SWAP CHILD  BEGIN 2DUP > WHILE                                        ( end n )
    DUP TAG-OF 4 < IF NEXT-OF ELSE  DUP SHOWN
    DUP 0= OVER @CAP = OR IF DROP NEXT-OF ELSE  DUP @ROWGROUP = IF DROP CHILD ELSE
    @TR = IF DUP ROW-NODE !  DUP CHILD OVER NEXT-OF R@ EXECUTE NEXT-OF ELSE
      0 ROW-NODE !  OVER R@ EXECUTE DUP THEN THEN THEN THEN REPEAT  2DROP R> DROP ;      \ cells without a row
: T+!      ( n offset -- ) TB @ + +! ;
1C CONSTANT WIDE   20 CONSTANT MORE-ROWS   24 CONSTANT TASK                             \ of the cell we are at
: FOR-CELLS ( first end xt -- ) \ xt ( n -- ), its column is at COL, WIDE columns wide
  TASK T!  0 COL T!  BEGIN 2DUP < WHILE
    OVER TAG-OF 3 > IF OVER SHOWN IF
      BEGIN COL T@ COLS# < IF COL T@ SPAN @ ELSE 0 THEN WHILE -1 COL T@ SPAN +!  1 COL T+! REPEAT
      COL T@ COLS# < IF
        OVER S" colspan" 1 ATTR# 1 MAX COLS# COL T@ - MIN WIDE T!  OVER S" rowspan" 1 ATTR# 1- DUP 0< IF DROP 7FFF THEN MORE-ROWS T!
        COL T@ WIDE T@ + #COLS T@ MAX #COLS T!  OVER TASK T@ EXECUTE
        WIDE T@ FOR MORE-ROWS T@ COL T@ SPAN !  1 COL T+! NEXT THEN THEN THEN
    >R NEXT-OF R> REPEAT 2DROP
  BEGIN COL T@ COLS# < WHILE COL T@ SPAN DUP @ 0 > IF -1 SWAP +! ELSE DROP THEN  1 COL T+! REPEAT ;
VARIABLE OF
: SUM      ( from count xt -- n ) OF !  0 SWAP FOR OVER R@ + 1- OF @ EXECUTE @ + NEXT NIP ;     \ of these columns; xt is LEAST or MOST
: AT-LEAST ( n xt -- ) \ the columns of this cell have to be n wide together
  COL T@ WIDE T@ ROT SUM -  WIDE T@ 1- GAP T@ * -
  DUP 0 > IF  OF @ >R  COL T@ WIDE T@ ['] MOST SUM WIDE T@ +  R> OF !                   ( missing weights )
    WIDE T@ FOR  COL T@ R@ + 1- >R  2DUP R@ MOST @ 1+ SWAP SCALE                       \ the wider ones get more
      SWAP R@ MOST @ 1+ - SWAP  DUP R> OF @ EXECUTE +!  ROT SWAP - SWAP NEXT DROP THEN DROP ;
: M-CELL   ( n -- )
  DUP USE  JOINED T@ IF 3 BORDER-W NEGATE GAP T@ MIN GAP T! THEN
  DUP MEASURE-IN  CLAMPED SWAP CLAMPED SWAP  ROT USE                                    ( least most )
  .WIDE FIXED? IF DROP DUP .WIDE LEN OUTSIDE MAX THEN
  WIDE T@ 1 = IF  .WIDE FIXED? COL T@ WANT @ 0= AND IF 1 COL T@ WANT ! THEN
    .WIDE GIVEN? .WIDE FIXED? 0= AND IF E000 .WIDE SW@ - COL T@ WANT @ MIN COL T@ WANT ! THEN THEN
  ['] MOST AT-LEAST  ['] LEAST AT-LEAST ;
: M-ROW    ( first end -- ) ['] M-CELL FOR-CELLS ;
: GAPS     ( -- n ) GAP T@ #COLS T@ 1+ * GAP T@ 0< IF GAP T@ 2* - THEN ;
: COLUMNS  ( n -- ) \ find out about them
  DUP USE .COLLAPSE S@ DUP JOINED T! IF 0 ELSE .GRID SW@ 4000 - THEN GAP T!
  ['] M-ROW FOR-ROWS  0 BEGIN DUP COLS# < WHILE 0 OVER SPAN ! DUP LEAST @ OVER MOST DUP @ ROT MAX SWAP ! 1+ REPEAT DROP ;
: M-TABLE  ( n -- )
  T+ >R >R  COLUMNS  0 #COLS T@ ['] MOST SUM
  #COLS T@ FOR R@ 1- WANT @ DUP 0< IF R@ 1- MOST @ 640 ROT NEGATE SCALE 4000 MIN MAX ELSE DROP THEN NEXT              \ percent of what?
  GAPS + M-MOST !  0 #COLS T@ ['] LEAST SUM GAPS + M-LEAST !  R> R> T- ;
' M-TABLE 'M-TABLE !
28 CONSTANT ROOM-X
VARIABLE FOR-WHICH
: SHARE    ( all? which weight -- ) \ what is left goes to the columns for which ( i -- f ) says so, as weight ( i -- n ) says;
  OF ! FOR-WHICH !  0 #COLS T@ FOR R@ 1- FOR-WHICH @ EXECUTE IF R@ 1- OF @ EXECUTE + THEN NEXT    ( all? sum )     \ not more than that, if not all?
  SWAP REST T@ 0 MAX SWAP 0= IF OVER MIN THEN                                          ( sum amount )
  #COLS T@ FOR OVER 0 > IF R@ 1- FOR-WHICH @ EXECUTE IF
    R@ 1- OF @ EXECUTE >R  2DUP SWAP R@ ROT ROT SCALE                                  ( sum amount part ; weight )
    ROT R> - ROT ROT  DUP R@ 1- LEAST +!  DUP NEGATE REST T+!  - THEN THEN NEXT 2DROP ;
: PERCENT? WANT @ 0< ;   : SET-COL? WANT @ 0 > ;   : FREE-COL? WANT @ 0= ;   : ANY-COL? DROP -1 ;
: TO-MOST  ( i -- n ) DUP MOST @ SWAP LEAST @ - 0 MAX ;
: TO-PERCENT ( i -- n ) DUP WANT @ NEGATE ROOM-X T@ SWAP 640 SCALE SWAP LEAST @ - 0 MAX ;
: ITS-MOST MOST @ ;   : ITS-LEAST LEAST @ 1+ ;
: COL-WIDTHS ( -- ) \ LEAST becomes the width
  CW @ GAPS - DUP ROOM-X T!  0 #COLS T@ ['] LEAST SUM - REST T!
  0 ['] PERCENT? ['] TO-PERCENT SHARE  0 ['] SET-COL? ['] TO-MOST SHARE  0 ['] FREE-COL? ['] TO-MOST SHARE
  -1 ['] FREE-COL? ['] ITS-MOST SHARE  -1 ['] ANY-COL? ['] ITS-LEAST SHARE
  CX @ GAP T@ 0 MAX +  0 BEGIN DUP #COLS T@ < WHILE 2DUP START !  SWAP OVER LEAST @ + GAP T@ + SWAP 1+ REPEAT 2DROP ;
: L-CELL   ( n -- )
  COL T@ WIDE T@ + 1- DUP START @ SWAP LEAST @ +  COL T@ START @ -  OVER >R  LAY-APART R>                              ( n )
  USE  MORE-ROWS T@ 0= IF .HIGH HIGH ROW-H T@ MAX ROW-H T! THEN
  A-FROM @ DUP COL T@ CELL !  LAID> @ COL T@ START @ ROW-Y T@ MOVED ;
: EACH-DONE ( xt -- ) \ xt ( rec -- ) for each cell whose last row this is
  OF !  #COLS T@ FOR R@ 1- CELL @ ?DUP IF R@ 1- SPAN @ 0= IF OF @ EXECUTE ELSE DROP THEN THEN NEXT ;
: NEEDS    ( rec -- ) DUP Y-OF SWAP H-OF + ROW-Y T@ - ROW-H T@ MAX ROW-H T! ;
: FILLED   ( rec -- ) \ it gets as high as its row, and what is in it goes where vertical-align says
  ROW-Y T@ ROW-H T@ + OVER Y-OF -  OVER H-OF -                                         ( rec more )
  OVER NODE-AT STYLE-OF .RISE + C@ DUP 4 = IF DROP DUP 2 / ELSE 5 = IF DUP ELSE 0 THEN THEN                        ( rec more dy )
  >R OVER C + +!  DUP 14 + SWAP END-OF 0 R> MOVED ;
: FORGET-DONE ( -- ) #COLS T@ FOR R@ 1- SPAN @ 0= IF 0 R@ 1- CELL ! THEN NEXT ;
: L-ROW    ( first end -- )
  Y @ ROW-Y T!  0 ROW-H T!
  ROW-NODE @ DUP IF USE .HIGH HIGH ROW-H T!  ROW-NODE @ 0 ROW-Y T@ CX @ GAP T@ 0 MAX + CW @ GAP T@ 0 MAX 2* - RECORD, THEN >R
  ['] L-CELL FOR-CELLS  ['] NEEDS EACH-DONE  ['] FILLED EACH-DONE  FORGET-DONE
  R> ?DUP IF ROW-H T@ OVER C + !  LAID> @ SWAP 10 + ! THEN
  ROW-Y T@ ROW-H T@ + GAP T@ + Y ! ;
: TABLE    ( n -- )
  DUP DUP NEXT-OF SWAP CHILD BEGIN 2DUP > WHILE                                         \ captions
    DUP TAG-OF 3 > IF DUP SHOWN @CAP = IF DUP BLOCK THEN THEN NEXT-OF REPEAT 2DROP
  SETTLE FRESH-LINE  T+ >R >R  DUP COLUMNS  #COLS T@ IF
    GAP T@ 0 MAX Y +!  COL-WIDTHS  ['] L-ROW FOR-ROWS
    COLS# FOR 0 R@ 1- SPAN ! NEXT  Y @ GAP T@ - ROW-Y T!  0 ROW-H T!  ['] FILLED EACH-DONE         \ rows that are missing
    GAP T@ 0< IF GAP T@ NEGATE Y +! THEN
  ELSE DROP THEN  FRESH-LINE  R> R> T- ;
' TABLE 'TABLE !

\ --- flex boxes: items of 20 bytes ---
\ 0 node, 4 width with margins, 8 the least of it, C grows, 10 shrinks, 14 its record, 18 height with margins
VARIABLE ITEMS   VARIABLE #ITEMS   VARIABLE FGAP
VARIABLE I1   VARIABLE I2   VARIABLE FREE   VARIABLE WEIGHTS    \ the line has items I1 to I2 - 1
VARIABLE FX   VARIABLE LH   VARIABLE AIR   VARIABLE #AUTO   VARIABLE BOX-CROSS
: ITEM     ( i -- a ) 1+ 20 * ITEMS @ SWAP - ;
: ITEM?    ( n -- f ) DUP TAG-OF DUP T #text = IF DROP BLANK-NODE? 0= ELSE 4 < IF DROP 0 ELSE SHOWN THEN THEN ;
: ITEM,    ( n -- )
  20 BORROW >R  DUP R@ !  DUP MEASURE  SWAP R@ 8 + !  SWAP                              ( most n )
  USE  .BASIS GIVEN? IF DROP .BASIS LEN OUTSIDE ELSE .WIDE GIVEN? IF DROP .WIDE LEN OUTSIDE THEN THEN CLAMPED
  FITTED @ IF CW @ MARGINS-X - MIN THEN  R@ 8 + @ .HOW S@ 2 AND IF DROP 0 THEN OVER MIN MARGINS-X + R@ 8 + !  MARGINS-X + R@ 4 + !
  .GROW S@ R@ C + !  .SHRINK S@ R@ 10 + !  0 R@ 14 + !  0 R> 18 + !  1 #ITEMS +! ;
: ITEMS,   ( n -- ) DUP NEXT-OF SWAP CHILD BEGIN 2DUP > WHILE DUP ITEM? IF DUP ITEM, THEN NEXT-OF REPEAT 2DROP ;
: EACH-ITEM ( xt -- ) \ xt ( item -- )
  >R I1 @ BEGIN DUP I2 @ < WHILE DUP ITEM R@ EXECUTE 1+ REPEAT DROP R> DROP ;
: TAKEN    ( item -- ) 4 + @ NEGATE FREE +! ;
: FREE-NOW ( -- ) CW @ I2 @ I1 @ - 1- FGAP @ * - FREE !  ['] TAKEN EACH-ITEM ;
: WEIGHT   ( item -- n ) FREE @ 0< IF DUP 10 + @ SWAP 4 + @ * ELSE C + @ THEN ;
: WEIGHT+  ( item -- ) WEIGHT WEIGHTS +! ;
: CHANGE   ( item -- )
  >R  FREE @ R@ WEIGHT WEIGHTS @ SCALE  R@ 4 + @ +  R@ 8 + @ MAX  R@ @ USE MARGINS-X - CLAMPED MARGINS-X + R> 4 + ! ;
: FLEXED   ( -- ) \ what is left goes to those who grow, what is missing comes from those who shrink
  3 FOR FREE-NOW  0 WEIGHTS !  ['] WEIGHT+ EACH-ITEM  WEIGHTS @ FREE @ 0= 0= AND IF ['] CHANGE EACH-ITEM THEN NEXT ;
: LAY-ITEM ( item -- )
  >R  R@ @ USE  R@ @  R@ 4 + @ MARGINS-X - 0 MAX LAY-APART  A-FROM @ R@ 14 + !
  R@ @ USE  A-H @ 0 MARGIN + 2 MARGIN + R> 18 + ! ;
: LAY-ITEMS ( -- ) I2 @ I1 @ 2DUP BEGIN 2DUP > WHILE DUP ITEM LAY-ITEM 1+ REPEAT 2DROP I1 ! I2 ! ;
: TALLEST  ( item -- ) 18 + @ LH @ MAX LH ! ;
: AUTOS    ( item -- ) @ USE 3 AUTO? 1 AUTO? + NEGATE #AUTO +! ;
: SPREAD   ( -- ) \ where the first goes and how much is between them
  FREE @ 0 MAX  0 AIR !  #AUTO @ IF #AUTO @ / #AUTO ! 0 ELSE
  .SPREAD S@  DUP 1 = IF DROP 2 / ELSE  DUP 2 = IF DROP ELSE  DUP 0= IF NIP ELSE
    I2 @ I1 @ -  OVER 3 = IF NIP 1- 1 MAX / AIR ! 0 ELSE  SWAP 4 = IF / DUP AIR ! 2 / ELSE 1+ / DUP AIR ! THEN THEN THEN THEN THEN THEN
  CX @ + FX ! ;
: PLACE-ITEM ( item -- )
  >R  R@ @ USE  3 AUTO? IF #AUTO @ FX +! THEN
  LH @ R@ 18 + @ -  BOX-CROSS @ DUP 0= IF .HIGH SW@ AUTO = R@ @ PICTURE? 0= AND IF OVER R@ 14 + @ C + +! THEN THEN        ( slack cross )
  DUP 1 = IF DROP 2 / ELSE 3 = 0= IF DROP 0 THEN THEN  Y @ + 0 MARGIN + >R
  R> R@ 14 + @ DUP END-OF ROT FX @ 3 MARGIN + SWAP MOVED
  1 AUTO? IF #AUTO @ FX +! THEN  R> 4 + @ FGAP @ + AIR @ + FX +! ;
: FLEX-LINE ( i j -- )
  I2 ! I1 !  FLEXED LAY-ITEMS FREE-NOW  0 #AUTO !  ['] AUTOS EACH-ITEM  0 LH !  ['] TALLEST EACH-ITEM
  HOST @ USE  .CROSS S@ BOX-CROSS !  I1 @ 0= I2 @ #ITEMS @ = AND IF .HIGH HIGH .MIN-HIGH HIGH MAX PADS-Y - LH @ MAX LH ! THEN
  SPREAD  ['] PLACE-ITEM EACH-ITEM  LH @ Y +!  HOST @ USE ;
: LINE-TO  ( wrap? i -- j ) \ so many fit
  SWAP 0= IF DROP #ITEMS @ EXIT THEN
  CW @ SWAP BEGIN DUP ITEM 4 + @ ROT SWAP - FGAP @ - SWAP 1+  DUP #ITEMS @ < IF 2DUP ITEM 4 + @ < 0= ELSE 0 THEN WHILE REPEAT NIP ;
: FLEX-ROWS ( -- )
  0 #ITEMS @ FOR R@ 1- ITEM 8 + @ + FGAP @ + NEXT FGAP @ - CW @ >  .FLEX S@ 2 AND OR     \ better two lines than too wide
  0 BEGIN DUP #ITEMS @ < WHILE
    DUP IF FGAP @ Y +! THEN  2DUP LINE-TO  SWAP OVER FLEX-LINE REPEAT 2DROP ;
: FLEX-COLUMN ( n -- )
  -1 SWAP DUP NEXT-OF SWAP CHILD BEGIN 2DUP > WHILE                                      ( first? end n )
    DUP ITEM? IF  ROT 0= IF SETTLE FGAP @ Y +! THEN 0 ROT ROT  DUP BLOCK SETTLE THEN NEXT-OF REPEAT 2DROP DROP ;
: FLEX     ( n -- )
  SETTLE FRESH-LINE  ITEMS @ >R #ITEMS @ >R FGAP @ >R ROOF @ DUP >R ITEMS !  0 #ITEMS !
  DUP USE .GAP SW@ 4000 - FGAP !
  .FLEX S@ 1 AND IF FLEX-COLUMN ELSE DUP ITEMS, USE FLEX-ROWS THEN
  R> ROOF ! R> FGAP ! R> #ITEMS ! R> ITEMS !  FRESH-LINE ;
' FLEX 'FLEX !
: M-FLEX   ( n -- )
  DUP USE .GAP SW@ 4000 - SWAP  .FLEX S@ 2 AND SWAP  DUP NEXT-OF SWAP CHILD BEGIN 2DUP > WHILE                          ( gap wrap? end n )
    >R >R  R> R@ SWAP >R  DUP ITEM? IF
      MEASURE MARGINS-X + M-PEN +!  MARGINS-X + M-WORD +!  OVER M-PEN +!  DUP IF M-BREAK ELSE OVER M-WORD +! THEN ELSE DROP THEN
    R> R> NEXT-OF REPEAT 2DROP DROP NEGATE DUP M-PEN +! M-WORD +! ;
' M-FLEX 'M-FLEX !

\ --- the page ---
40 CONSTANT CHUNK                  \ records; of each chunk of them we keep where it starts and ends on the page
VARIABLE CHUNKS   VARIABLE #CHUNKS
VARIABLE LAST-NODE                 \ STY and LETTERS are for this one
: OF-REC   ( rec -- ) NODE-AT DUP LAST-NODE @ = IF DROP ELSE DUP LAST-NODE ! USE LETTERS THEN ;
: REC-H    ( rec -- h ) DUP KIND 1 AND IF OF-REC TALL# @ ELSE H-OF THEN ;
: REC-END  ( rec -- y ) DUP Y-OF SWAP REC-H + ;
VARIABLE TOPMOST   VARIABLE LOWEST
: A-CHUNK  ( from to -- ) \ what they cover
  7FFFFFFF TOPMOST !  NOWHERE LOWEST !
  BEGIN 2DUP < WHILE SWAP
    DUP REC-END LOWEST @ MAX LOWEST !  DUP Y-OF TOPMOST @ MIN TOPMOST !  DUP X-OF OVER W-OF + WIDEST @ MAX WIDEST !  14 + SWAP REPEAT 2DROP
  TOPMOST @ L, LOWEST @ L, ;
: INDEX    ( -- )
  -1 LAST-NODE !  LAID> @ DUP CHUNKS !  BOXES @ BEGIN 2DUP > WHILE
    2DUP CHUNK 14 * + MIN  2DUP 8 ROOM? A-CHUNK  NIP REPEAT 2DROP  LAID> @ CHUNKS @ - 3 RSHIFT #CHUNKS ! ;
: LAY-ALL  ( -- )
  0 BOXES !  0 CHUNKS !  STYLES  LAID> @ 3 + -4 AND DUP LAID> ! BOXES !
  NOW-AT 80 ERASE  VW @ ZOOM @ * DUP CW ! WIDEST !
  2000 BUDGET !  0 M-DEPTH !  0 LEVEL# !  0 #FLOATS !  0 #UNSET !  0 #WAITS !  0 #DECOS !  0 APART !  400 200 * BUDGET !
  RUNS# 2* 28 * BORROW RUNS !  FRESH-LINE
  1 #NODES @ WALK  END-LINE SETTLE ;
VARIABLE LISTS                     \ records to paint start here
VARIABLE PAPER                     \ the node whose background is that of the whole page, or -1: white
: FIND-PAPER ( -- ) \ <html> or <body>
  -1 PAPER !  0 BEGIN 1+ DUP #NODES @ < WHILE
    DUP TAG-OF IN{ html body } IF DUP STYLE-OF .BACK + @ FE000000 AND 0= IF PAPER ! EXIT THEN  DUP TAG-OF T body = IF DROP EXIT THEN THEN REPEAT DROP ;
: LAYOUT   ( css-width -- )
  1 MAX 2000 MIN VW !  ['] LAY-ALL CATCH DUP FULL = 0= AND THROW                        \ no more room: the page ends there
  WEB-END -4 AND ROOF !  Y @ PAGE-END !
  BOXES @ ?DUP IF LAID> @ SWAP - 14 / 14 * BOXES @ + LAID> !  ['] INDEX CATCH DROP ELSE TREE-END DUP LAID> ! DUP BOXES ! CHUNKS ! 0 #CHUNKS ! THEN
  LAID> @ LISTS !  BOXES @ TREE-END = IF -1 PAPER ! ELSE FIND-PAPER THEN ;
: FOR-BOXES ( xt -- ) \ xt ( rec -- )
  >R BOXES @ BEGIN DUP CHUNKS @ < WHILE DUP R@ EXECUTE 14 + REPEAT DROP R> DROP ;
: .BOX     ( rec -- )
  DUP KIND 1 AND IF DROP EXIT THEN
  DUP NODE-AT DUP . DUP TAG-OF T #text = IF DROP ." #text" ELSE NAME-OF TYPE THEN SPACE  DUP X-OF .  DUP Y-OF .  DUP W-OF .  H-OF . CR ;
: .BOXES   ( -- ) ['] .BOX FOR-BOXES ;
: .LINE    ( rec -- ) \ y x w h and the text
  DUP KIND 1 = IF DUP Y-OF .  DUP X-OF .  DUP W-OF .  DUP REC-H .  DUP H-OF SWAP END-OF TYPE CR ELSE DROP THEN ;
: .LINES   ( -- ) -1 LAST-NODE ! ['] .LINE FOR-BOXES ;
VARIABLE BEST
: NODE-Y   ( node -- y ) \ its place, or that of the next one that has one
  7FFFFFFF BEST !  PAGE-H SWAP  BOXES @ BEGIN DUP CHUNKS @ < WHILE
    2DUP NODE-AT SWAP < 0= IF DUP NODE-AT BEST @ < IF DUP NODE-AT BEST !  ROT DROP DUP Y-OF ROT ROT THEN THEN 14 + REPEAT 2DROP ;
: LINK-OF  ( node -- node | 0 ) \ the link it is in
  DUP BEGIN DUP 0 > WHILE
    DUP TAG-OF T a = IF 2DUP NEXT-OF < IF DUP S" href" ATTR-OF IF 2DROP NIP EXIT THEN THEN THEN 1- REPEAT 2DROP 0 ;
: LINK-AT-XY ( x y -- node | 0 )
  -1 LAST-NODE !  0 BEST !  BOXES @ BEGIN DUP CHUNKS @ < WHILE                            ( x y rec )
    2DUP Y-OF < 0= IF 2DUP REC-END < IF
      >R OVER R@ X-OF < 0= IF OVER R@ X-OF R@ W-OF + < IF R@ NODE-AT LINK-OF ?DUP IF BEST ! THEN THEN THEN R> THEN THEN
    14 + REPEAT 2DROP DROP BEST @ ;

\ --- what is to be painted: records of 20 bytes behind the boxes, the letters down from the end ---
VARIABLE OUT   VARIABLE #OUT       \ the last one
VARIABLE FIRST-Y   VARIABLE LAST-Y
: O!       ( n offset -- ) OUT @ + ! ;
: OUT,     ( x y w h color kind -- )
  20 OUT +!  20 ROOM?  20 LAID> +!  1 #OUT +!  0 O!  14 O!  10 O!  C O!  8 O!  4 O!  0 18 O!  0 1C O! ;
: A-COLOR? ( color -- f ) FE000000 AND 0= ;
: FILL,    ( x y w h color -- ) \ only what is in the strip
  DUP A-COLOR? 0= IF DROP 2DROP 2DROP EXIT THEN >R
  ROT SWAP OVER +  LAST-Y @ MIN SWAP FIRST-Y @ MAX SWAP OVER -                          ( x w y h )
  DUP 0 > IF ROT SWAP R> 1 OUT, ELSE 2DROP 2DROP R> DROP THEN ;
: TINT     ( side -- color ) DUP BORDER-W IF 4 * .TINT + STY @ + @ DUP FF000000 = IF DROP .INK STY @ + @ THEN ELSE DROP FE000000 THEN ;
: ALL-ALIKE? ( -- f ) \ are the four borders?
  3 FOR R@ BORDER-W 0 BORDER-W = R@ TINT 0 TINT = AND 0= IF R> DROP 0 EXIT THEN NEXT -1 ;
VARIABLE BX   VARIABLE BY   VARIABLE BW   VARIABLE BH
: EDGES    ( -- )
  ALL-ALIKE? IF 0 TINT A-COLOR? IF BX @ BY @ BW @ BH @ 0 TINT 4 OUT, 0 BORDER-W 1C O! THEN EXIT THEN
  BX @ BY @ BW @ 0 BORDER-W 0 TINT FILL,  BX @ BY @ BH @ + 2 BORDER-W - BW @ 2 BORDER-W 2 TINT FILL,
  BX @ BY @ 3 BORDER-W BH @ 3 TINT FILL,  BX @ BW @ + 1 BORDER-W - BY @ 1 BORDER-W BH @ 1 TINT FILL, ;
: RIM      ( side -- n ) \ border and padding; percent: never mind
  DUP BORDER-W SWAP 2* .PADDING + DUP FIXED? IF SW@ 4000 - 0 MAX + ELSE DROP THEN ;
: PAINT-BOX ( rec -- )
  DUP X-OF BX ! DUP Y-OF BY ! DUP W-OF BW ! DUP H-OF BH !
  DUP NODE-AT PAPER @ = .HOW S@ 8 AND OR 0= IF BX @ BY @ BW @ BH @ .BACK STY @ + @ FILL, THEN
  0 BORDER-W 1 BORDER-W OR 2 BORDER-W OR 3 BORDER-W OR IF EDGES THEN
  DUP KIND 2 = IF
    BX @ 3 RIM +  BY @ 0 RIM +  BW @ 3 RIM - 1 RIM - 0 MAX  BH @ 0 RIM - 2 RIM - 0 MAX  0 3 OUT,  NODE-AT 18 O! ELSE DROP THEN ;
VARIABLE LET>   VARIABLE LETS      \ where the next letter goes, and the first
: FOR-LETTERS ( n -- ) 2* 7 + -4 AND BORROW DUP LET> ! LETS ! ;
: LET,     ( c -- ) LET> @ W!  2 LET> +! ;
: LETTER,  ( c -- ) \ blanks in a row are one
  DUP BLANK IF DROP 0 WW !  SPACES @ 1 AND 0=  LET> @ LETS @ = IF 0 ELSE LET> @ 2 - W@ 20 = THEN AND 0= IF 20 LET, THEN EXIT THEN
  DUP UNDRAWN? IF DROP ELSE AS-SHOWN DUP FFFF > IF DROP FFFD THEN LET, 1 WW ! THEN ;
: OUT-LETTERS ( x y w -- ) TALL# @ .INK STY @ + @ 2 OUT,  FACE# @ OUT @ 1+ C!  SIZE# @ OUT @ 2 + W!  LETS @ 18 O!  LET> @ LETS @ - 1 RSHIFT 1C O! ;
: RULED    ( rec up -- ) \ a line over or under its letters, so far from the base line
  >R  DUP X-OF  OVER Y-OF UP# @ + R> - ROT W-OF  SIZE# @ 7 + E / 1 MAX  .INK STY @ + @ FILL, ;
: PAINT-TEXT ( rec -- )
  DUP END-OF DUP 0= IF 2DROP EXIT THEN FOR-LETTERS  0 WW !  .SPACES S@ SPACES !  .CAPITALS S@ CAPITALS !
  DUP NODE-AT DUP TAG-OF T #text = IF FLAGS-OF 1 AND ELSE DROP 2 THEN                  ( rec how )
  OVER H-OF ROT DUP >R END-OF ROT ['] LETTER, DECODED  R>
  DUP X-OF OVER Y-OF ROT DUP >R W-OF OUT-LETTERS  R>
  .LINED S@ DUP 1 AND IF OVER SIZE# @ 8 / 1 MAX NEGATE RULED THEN  2 AND IF SIZE# @ 4 / RULED ELSE DROP THEN ;
: DIGITS,  ( n -- ) A /MOD ?DUP IF RECURSE THEN 30 + LET, ;
: LETTERS, ( n -- ) 1- 1A /MOD ?DUP IF RECURSE THEN 61 + LET, ;
CREATE ROMANS 3E8 , 6D , 384 , 6D63 , 1F4 , 64 , 190 , 6463 , 64 , 63 , 5A , 6378 , 32 , 6C , 28 , 6C78 , A , 78 , 9 , 7869 , 5 , 76 , 4 , 7669 , 1 , 69 ,
: ROMAN,   ( n -- ) \ lower case; two letters in a cell are in their order
  ROMANS BEGIN OVER WHILE 2DUP @ < IF 8 + ELSE
    DUP 4 + @ DUP FF > IF DUP 8 RSHIFT LET, FF AND THEN LET,  SWAP OVER @ - SWAP THEN REPEAT 2DROP ;
: BIG      ( -- ) LETS @ BEGIN DUP LET> @ < WHILE DUP W@ UPC OVER W! 2 + REPEAT DROP ;
: PAINT-MARK ( rec -- )
  30 FOR-LETTERS  DUP H-OF .MARK S@                                                    ( rec n mark )
  DUP 3 < IF NIP DUP 0= IF DROP 2022 ELSE 1 = IF 25CB ELSE 25A0 THEN THEN LET, ELSE
    OVER 1 F9F WITHIN 0= IF DROP 3 THEN
    DUP 3 = IF DROP DUP 0< IF 2D LET, NEGATE THEN DIGITS, ELSE
    DUP >R 6 < IF LETTERS, ELSE ROMAN, THEN R> 1 AND IF BIG THEN THEN  2E LET, THEN
  0 LETS @ BEGIN DUP LET> @ < WHILE DUP W@ WIDTH-OF ROT + SWAP 2 + REPEAT DROP          ( rec w )
  OVER X-OF OVER - ROT Y-OF ROT OUT-LETTERS ;
: PAINT-REC ( rec -- )
  DUP Y-OF LAST-Y @ < 0= IF DROP EXIT THEN  DUP REC-END FIRST-Y @ > 0= IF DROP EXIT THEN
  DUP OF-REC  .HIDDEN S@ IF DROP EXIT THEN
  DUP KIND DUP 1 = IF DROP PAINT-TEXT ELSE 3 = IF PAINT-MARK ELSE PAINT-BOX THEN THEN ;
: PAINT-CHUNK ( rec -- ) CHUNK FOR DUP CHUNKS @ < IF DUP PAINT-REC 14 + THEN NEXT DROP ;
: PAPER-COLOR ( -- color ) PAPER @ 0< IF FFFFFF ELSE PAPER @ STYLE-OF .BACK + @ THEN ;
: PAINT-ALL ( -- )
  0 FIRST-Y @ PAGE-W LAST-Y @ FIRST-Y @ - PAPER-COLOR 1 OUT,
  0 BEGIN DUP #CHUNKS @ < WHILE
    DUP 8 * CHUNKS @ + DUP @ LAST-Y @ < SWAP 4 + @ FIRST-Y @ > AND IF DUP CHUNK 14 * * BOXES @ + PAINT-CHUNK THEN 1+ REPEAT DROP ;
: PAINT-LIST ( y h -- a n )
  OVER + LAST-Y !  FIRST-Y !  LISTS @ DUP LAID> ! 20 - OUT !  0 #OUT !  WEB-END -4 AND ROOF !  -1 LAST-NODE !
  ['] PAINT-ALL CATCH DUP FULL = 0= AND THROW  LISTS @ #OUT @ ;
NATIVE-OFF
DECIMAL
