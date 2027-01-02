\ grid.fth: display: grid, for layout.fth, which has the flex boxes. Needs layout.fth; places.fth comes next.
\ Known: columns of px, %, fr, auto, minmax(), repeat() also with auto-fill and auto-fit, lines and spans, gaps, items put beside each other
\ in turn. Not: names of lines and areas, heights of rows other than by what is in them, dense.
HEX
-1 OF-PAGE !
\ The frame is that of tables, with what we know of a column, 40 at most; the items are those of flex boxes: 0 node, 4 column, 8 row, C and 10
\ how many of them, 14 its record, 18 height with margins, 1C the most it could use
40 CONSTANT MAX-COLS
2C CONSTANT TEMPLATE               \ so many columns have been said
30 CONSTANT G-MAP                  \ a byte for each place: is it taken?
34 CONSTANT #G-ROWS
38 CONSTANT G-ROWS                 \ their heights, later where they begin
3C CONSTANT ONLY-M                 \ we are only asked how wide it is
: MIN-V    ( i -- a ) SPAN-OF ;    \ as the page says it, see css.fth
: MAX-V    ( i -- a ) CELL-AT ;
: +COL     ( min max -- ) #COLS T@ DUP MAX-COLS < IF TUCK MAX-V ! MIN-V !  1 #COLS T+! ELSE DROP 2DROP THEN ;
: SURE     ( v -- n -1 | 0 ) \ its pixels, if they do not depend on what is in it
  DUP V-UNIT DUP 0= OVER A > OR SWAP 3 = ONLY-M T@ AND OR IF DROP 0 EXIT THEN  DUP V-UNIT 3 = IF V-NUM CW @ 186A0 SCALE ELSE AS-PX THEN 0 MAX -1 ;
VARIABLE G-T
: TRACK    ( i -- min max ) 8 * G-T @ + 10 + DUP @ SWAP 4 + @ ;
: TRACK-W  ( i -- w ) TRACK SURE IF NIP ELSE SURE 0= IF 0 THEN THEN  GAP T@ + 1 MAX ;
: REPEATS  ( -- n ) \ so often fit those of auto-fill
  ONLY-M T@ IF 1 EXIT THEN  CW @ GAP T@ +  0  G-T @ @ FOR                                  ( room each )
    R@ 1- DUP G-T @ 4 + @ - G-T @ 8 + @ U< IF TRACK-W + ELSE TRACK-W ROT SWAP - SWAP THEN NEXT  1 MAX SWAP 0 MAX SWAP / 1 MAX MAX-COLS MIN ;
: TRACKS-IN ( n -- ) \ the columns the page asks for
  ?DUP 0= IF EXIT THEN  LONG G-T !  0 BEGIN DUP G-T @ @ < WHILE
    DUP G-T @ 4 + @ = G-T @ 8 + @ AND IF
      REPEATS FOR DUP G-T @ 8 + @ FOR DUP TRACK +COL 1+ NEXT DROP NEXT  G-T @ 8 + @ +
    ELSE DUP TRACK +COL 1+ THEN REPEAT DROP ;
: SIGNED   ( c -- n ) 80 XOR 80 - ;
: FROM-LINE ( line count -- n ) OVER 0< IF + 1+ ELSE DROP 1- THEN 0 MAX ;
: SPOT     ( prop count -- first how-many ) \ first is -1: anywhere
  >R  DUP S@ SIGNED SWAP 1+ S@                                                         ( from to ; count )
  DUP 40 80 WITHIN IF 40 - 1 MAX SWAP DUP IF R@ FROM-LINE ELSE DROP -1 THEN SWAP ELSE
  DUP 0= IF DROP DUP IF R@ FROM-LINE ELSE DROP -1 THEN 1 ELSE
    SIGNED R@ FROM-LINE SWAP ?DUP IF R@ FROM-LINE 2DUP < IF SWAP THEN TUCK - 1 MAX ELSE 1- 0 MAX 1 THEN THEN THEN R> DROP ;
VARIABLE G-NEXT                    \ the column of the next one, if all stand beside each other
: G-ITEM,  ( n -- )
  20 BORROW >R  DUP R@ ! STYLE-AT
  .AT TEMPLATE T@ SPOT  OVER 0< IF G-NEXT @ 0< 0= IF NIP G-NEXT @ SWAP DUP G-NEXT +! THEN THEN
  OVER 0< IF MAX-COLS MIN ELSE SWAP MAX-COLS 1- MIN SWAP OVER MAX-COLS SWAP - MIN THEN  R@ C + ! R@ 4 + !
  .AT 2 + 0 SPOT R@ 10 + ! R> 8 + !  1 #ITEMS +! ;
: G-ITEMS, ( -- )
  #KIDS @ MAX-COLS < .FLEX S@ 10 AND AND IF 0 ELSE -1 THEN G-NEXT !
  0 BEGIN DUP #KIDS @ < WHILE DUP KID DUP ITEM? IF G-ITEM, ELSE ONLY-M T@ IF DROP ELSE ?HOLDER THEN THEN 1+ REPEAT DROP ;
: ALL-ITEMS ( xt -- ) 0 I1 ! #ITEMS @ I2 !  EACH-ITEM ;

\ --- which goes where ---
: SPOT-AT  ( column row -- a ) #COLS T@ * + G-MAP T@ + ;
: FREE?    ( item column row -- f )
  SPOT-AT OVER C + @ ROT 10 + @ FOR                                                    ( a columns )
    2DUP FOR COUNT IF R> R> 2DROP DROP 2DROP 0 EXIT THEN NEXT DROP  SWAP #COLS T@ + SWAP NEXT 2DROP -1 ;
: TAKES    ( item column row -- )
  ROT >R  2DUP R@ 8 + ! R@ 4 + !  DUP R@ 10 + @ + #G-ROWS T@ MAX #G-ROWS T!
  SPOT-AT R@ 10 + @ FOR DUP R> R@ SWAP >R C + @ FOR 1 OVER C! 1+ NEXT DROP #COLS T@ + NEXT DROP R> DROP ;
VARIABLE G-X   VARIABLE G-Y        \ here the next goes, if there is room
: IN-ROW   ( item -- ) \ first those that say their row
  DUP 8 + @ 0< IF DROP EXIT THEN  DUP 4 + @ 0< IF
    0 BEGIN OVER C + @ OVER + #COLS T@ < IF 2DUP OVER 8 + @ FREE? 0= ELSE 0 THEN WHILE 1+ REPEAT  OVER 4 + ! THEN
  DUP 4 + @ OVER 8 + @ TAKES ;
: IN-TURN-ITS ( item -- )
  DUP 8 + @ 0< 0= IF DROP EXIT THEN
  DUP 4 + @ DUP 0< 0= IF  DUP G-X @ < IF 1 G-Y +! THEN G-X !  BEGIN DUP G-X @ G-Y @ FREE? 0= WHILE 1 G-Y +! REPEAT ELSE DROP
    BEGIN DUP C + @ G-X @ + #COLS T@ > IF 0 G-X ! 1 G-Y +! THEN  DUP G-X @ G-Y @ FREE? 0= WHILE 1 G-X +! REPEAT THEN
  DUP G-X @ G-Y @ TAKES  C + @ G-X +! ;
VARIABLE G-SUM   VARIABLE G-MOST   VARIABLE G-LINES
: COUNTS   ( item -- ) \ how many columns and rows can there be? A row is passed by only if something is in it, or once for each item
  DUP C + @ G-SUM +!  DUP 4 + @ 0 MAX OVER C + @ + G-MOST @ MAX G-MOST !  10 + @ 2* 2 + G-LINES +! ;
: PUT-ALL  ( -- )
  0 G-SUM ! 0 G-MOST ! 80 G-LINES !  ['] COUNTS ALL-ITEMS
  .COLUMNS SW@ ?DUP IF LONG C + @ G-SUM @ G-MOST @ MAX 1 MAX #COLS T@ < AND IF G-SUM @ G-MOST @ MAX 1 MAX #COLS T! THEN THEN   \ auto-fit: no empty ones
  BEGIN #COLS T@ G-MOST @ 1 MAX MAX-COLS MIN < WHILE C0000000 DUP +COL REPEAT
  G-LINES @ #COLS T@ * 3 + -4 AND DUP BORROW DUP G-MAP T! SWAP ERASE
  0 #G-ROWS T!  0 G-X ! 0 G-Y !  ['] IN-ROW ALL-ITEMS  ['] IN-TURN-ITS ALL-ITEMS ;

\ --- how wide are the columns? LEAST-W: what they need, in the end what they get; MOST-W: what they could use; WANT-W: their fr ---
: BY-INSIDE? ( i -- f ) \ do we have to measure what is in it?
  DUP MIN-V @ SURE IF DROP MAX-V @ DUP V-UNIT 0= IF DROP ONLY-M T@ ELSE SURE IF DROP 0 ELSE -1 THEN THEN EXIT THEN
  MAX-V @ DUP V-UNIT 0=  SWAP C0000000 = .SPREAD S@ 0= AND OR  #COLS T@ 1 = AND ONLY-M T@ 0= AND 0= ;    \ one column gets it all
: LEAST-ITS ( n least -- least ) \ STY is that of n
  .WIDE FIXED? IF NIP EXIT THEN  .HOW S@ 2 AND IF 2DROP 0 EXIT THEN
  .MIN-WIDE GIVEN? IF 2DROP .MIN-WIDE LEN OUTSIDE EXIT THEN  SWAP REPLACED? .MAX-WIDE GIVEN? .MAX-WIDE FIXED? 0= AND AND IF DROP 0 THEN ;
: M-ITEM   ( item -- )
  0 OVER 14 + !  0 OVER 1C + !  STY @ SWAP  0 OVER C + @ FOR OVER 4 + @ R@ + 1- BY-INSIDE? OR NEXT IF
    >R  R@ @ MEASURE  R@ @ STYLE-AT  MARGINS-X + R@ 1C + !  R@ @ SWAP LEAST-ITS MARGINS-X + R> 14 + ! ELSE DROP THEN  STY ! ;
VARIABLE G-ARRAY   VARIABLE G-FOR
: GROWS-BY ( i -- f ) \ does it grow for what is in it?
  G-ARRAY @ ['] LEAST-W = IF MIN-V @ ELSE MAX-V @ DUP V-UNIT 0= IF DROP ONLY-M T@ EXIT THEN THEN SURE IF DROP 0 ELSE -1 THEN ;
: ROOM-FOR ( item need -- ) \ the columns of this item together
  OVER C + @ 1- GAP T@ * -  OVER C + @ FOR OVER 4 + @ R@ + 1- G-ARRAY @ EXECUTE @ - NEXT          ( item missing )
  DUP 1 < IF 2DROP EXIT THEN  0 G-FOR !  OVER C + @ FOR OVER 4 + @ R@ + 1- GROWS-BY 1 AND G-FOR +! NEXT
  OVER C + @ FOR OVER 4 + @ R@ + 1- DUP GROWS-BY IF OVER G-FOR @ / DUP >R SWAP G-ARRAY @ EXECUTE +! R> - -1 G-FOR +! ELSE DROP THEN NEXT 2DROP ;
VARIABLE ONES?
: FITS-ITEM ( item -- )
  DUP C + @ 1 = ONES? @ = 0= IF DROP EXIT THEN
  ['] LEAST-W G-ARRAY !  DUP DUP 14 + @ ROOM-FOR  ['] MOST-W G-ARRAY !  DUP 1C + @ ROOM-FOR ;
: ALL-COLS ( xt -- ) \ xt ( i -- )
  >R 0 BEGIN DUP #COLS T@ < WHILE DUP R@ EXECUTE 1+ REPEAT DROP R> DROP ;
: AS-SAID  ( i -- )
  >R  R@ MIN-V @ SURE 0= IF 0 THEN R@ LEAST-W !  R@ MAX-V @ DUP V-UNIT 0= IF V-NUM 1 MAX F4240 MIN R@ WANT-W ! 0 ELSE 0 R@ WANT-W ! SURE 0= IF 0 THEN THEN R> MOST-W ! ;
: NOT-LESS ( i -- ) DUP LEAST-W @ SWAP MOST-W DUP @ ROT MAX SWAP ! ;
: G-GAPS   ( -- n ) #COLS T@ 1- GAP T@ * ;
VARIABLE G-SPARE                    \ pixels that are still to be given away
: CAN-GROW? ( i -- f ) DUP WANT-W @ 0= SWAP DUP MOST-W @ SWAP LEAST-W @ > AND ;
: HOW-MANY  ( xt -- n ) OF !  0 #COLS T@ FOR R@ 1- OF @ EXECUTE 1 AND + NEXT ;
VARIABLE G-STEP
: GROW-ONE ( i -- ) DUP CAN-GROW? IF  DUP MOST-W @ OVER LEAST-W @ - G-STEP @ MIN G-SPARE @ MIN  DUP NEGATE G-SPARE +!  SWAP LEAST-W +! ELSE DROP THEN ;
: BY-FR?   ( i -- f ) WANT-W @ 0 > ;
: STRETCHES? ( i -- f ) MAX-V @ C0000000 = ;
: EVEN-MORE ( i -- ) DUP STRETCHES? IF G-SPARE @ G-STEP @ /  DUP NEGATE G-SPARE +!  -1 G-STEP +!  SWAP LEAST-W +! ELSE DROP THEN ;
VARIABLE FRS
: FR+      ( i -- ) DUP BY-FR? IF WANT-W @ FRS +! ELSE DROP THEN ;
: NOT-FR   ( i -- ) DUP BY-FR? IF DROP ELSE LEAST-W @ NEGATE G-SPARE +! THEN ;
: TOO-BIG? ( i -- ) \ what is in it needs more than its part: then it does not share
  DUP BY-FR? IF  DUP WANT-W @ G-SPARE @ FRS @ 3E8 MAX SCALE  OVER LEAST-W @ < IF 0 SWAP WANT-W ! -1 G-STEP ! ELSE DROP THEN ELSE DROP THEN ;
: GET-FR   ( i -- )
  DUP BY-FR? IF  DUP WANT-W @  DUP G-SPARE @ FRS @ SCALE  DUP NEGATE G-SPARE +!  SWAP NEGATE FRS +!  SWAP LEAST-W ! ELSE DROP THEN ;
: SQUEEZED ( i -- ) \ all get narrower, so that they can be read without moving the page
  LEAST-W DUP @  DUP G-SPARE @ FRS @ 1 MAX SCALE  DUP NEGATE G-SPARE +!  SWAP NEGATE FRS +!  SWAP ! ;
: SUM-W    ( -- n ) 0 #COLS T@ FOR R@ 1- LEAST-W @ + NEXT ;
: G-WIDTHS ( -- )
  ['] AS-SAID ALL-COLS  ['] M-ITEM ALL-ITEMS  -1 ONES? ! ['] FITS-ITEM ALL-ITEMS  0 ONES? ! ['] FITS-ITEM ALL-ITEMS  ['] NOT-LESS ALL-COLS
  ONLY-M T@ IF EXIT THEN
  CW @ G-GAPS - 0 MAX ROOM-X T!  ROOM-X T@ SUM-W - G-SPARE !
  BEGIN G-SPARE @ 0 > IF ['] CAN-GROW? HOW-MANY ELSE 0 THEN ?DUP WHILE G-SPARE @ SWAP / 1 MAX G-STEP ! ['] GROW-ONE ALL-COLS REPEAT
  ['] BY-FR? HOW-MANY IF
    BEGIN 0 G-STEP !  0 FRS ! ['] FR+ ALL-COLS  ROOM-X T@ G-SPARE ! ['] NOT-FR ALL-COLS  G-SPARE @ 0 MAX G-SPARE !  ['] TOO-BIG? ALL-COLS G-STEP @ 0= UNTIL
    FRS @ ?DUP IF 3E8 < IF G-SPARE @ FRS @ 3E8 SCALE G-SPARE ! THEN  ['] GET-FR ALL-COLS THEN
  ELSE .SPREAD S@ 0= G-SPARE @ 0 > AND IF ['] STRETCHES? HOW-MANY ?DUP IF G-STEP ! ['] EVEN-MORE ALL-COLS THEN THEN THEN
  SUM-W DUP ROOM-X T@ > FITTED @ AND IF FRS !  ROOM-X T@ G-SPARE !  ['] SQUEEZED ALL-COLS ELSE DROP THEN ;
: START-IT ( i -- ) CX @ OVER START-X !  LEAST-W @ GAP T@ + CX +! ;
: G-STARTS ( -- )
  CX @ >R  CW @ G-GAPS - SUM-W - 0 MAX
  .SPREAD S@ DUP 3 = IF DROP #COLS T@ 1- ?DUP IF / GAP T+! ELSE DROP THEN ELSE ?DUP IF 2 = IF ELSE 2 / THEN ELSE DROP 0 THEN CX +! THEN
  ['] START-IT ALL-COLS  R> CX ! ;

\ --- the items ---
: G-ROW    ( i -- a ) 4 * G-ROWS T@ + ;
: ITS-X    ( -- how ) .SELF-X S@ ?DUP IF 1- ELSE HOST-NODE @ STYLE-OF .CROSS-X + C@ THEN ;
: LAY-G    ( item -- )
  >R  CX @ CW @ HOST-H @  0 HOST-H !
  R@ 4 + @ DUP START-X @ CX !  R@ C + @ + 1- DUP START-X @ SWAP LEAST-W @ + CX @ - CW !
  R@ @ STYLE-AT  R@ @ ITS-X IF FIT-W ELSE BLOCK-W THEN  R@ @ STYLE-AT                 ( w )
  R@ @ OVER LAY-APART  R@ @ STYLE-AT  A-FROM @ R@ 14 + !  A-H @ 0 MARGIN + 2 MARGIN + R@ 18 + !
  ITS-X DUP 0= OVER 2 = OR IF DROP BLOCK-X ELSE  CW @ ROT - MARGINS-X - 0 MAX SWAP 1 = IF 2 / THEN CX @ + 3 MARGIN + THEN
  A-FROM @ LAID> @ ROT 0 MOVED  HOST-H ! CW ! CX !  R> DROP ;
VARIABLE G-IT
: ROW-FOR  ( item -- ) \ the rows of this item together
  DUP 10 + @ 1 = ONES? @ = 0= IF DROP EXIT THEN  DUP G-IT !
  DUP 18 + @  OVER 10 + @ 1- G-MOST @ * -  OVER 10 + @ FOR OVER 8 + @ R@ + 1- G-ROW @ - NEXT NIP                    ( missing )
  G-IT @ 10 + @ BEGIN DUP WHILE OVER 0 > WHILE  2DUP / >R  1- R> OVER G-IT @ 8 + @ + G-ROW  OVER SWAP +!  ROT SWAP - SWAP REPEAT THEN 2DROP ;
: PLACE-G  ( item -- )
  >R  R@ @ STYLE-AT  R@ 8 + @ DUP G-ROW @  SWAP R@ 10 + @ + G-ROW @ G-MOST @ -  OVER - R@ 18 + @ -                       ( y slack )
  .SELF S@ ?DUP IF 1- ELSE HOST-NODE @ STYLE-OF .CROSS + C@ THEN
  DUP 0= IF .HIGH SW@ AUTO = R@ @ PICTURE? 0= AND IF OVER R@ 14 + @ C + +! THEN THEN
  DUP 1 = IF DROP 2 / ELSE 3 = 0= IF DROP 0 THEN THEN + 0 MARGIN +  R> 14 + @ DUP END-OF ROT 0 SWAP MOVED ;
VARIABLE G-RT   VARIABLE G-RROOM   VARIABLE G-RFRS   VARIABLE G-RSPARE
: ROW-TRACK ( i -- min max ) 8 * G-RT @ + 10 + DUP @ SWAP 4 + @ ;
: ROW-SURE  ( v -- n -1 | 0 )
  DUP V-UNIT DUP 0= OVER A > OR IF 2DROP 0 EXIT THEN
  DUP 3 = IF DROP G-RROOM @ 0 > IF V-NUM G-RROOM @ 186A0 SCALE 0 MAX -1 ELSE DROP 0 THEN EXIT THEN
  DROP AS-PX 0 MAX -1 ;
: G-ROW-TRACKS ( -- )
  G-RT @ 0= IF EXIT THEN
  2C FR@ PADS-Y - 0 MAX G-RROOM !
  0 BEGIN DUP G-RT @ @ < WHILE
    DUP >R ROW-TRACK
    ROW-SURE IF R@ G-ROW DUP @ ROT MAX SWAP ! THEN
    ROW-SURE IF R@ G-ROW DUP @ ROT MAX SWAP ! THEN
    R> 1+ REPEAT DROP ;
: G-HEIGHTS ( -- ) \ G-MOST: the gap between rows
  .ROWS SW@ ?DUP IF LONG DUP G-RT ! @ #G-ROWS T@ MAX #G-ROWS T! ELSE 0 G-RT ! THEN
  #G-ROWS T@ 1+ 4 * DUP BORROW DUP G-ROWS T! SWAP ERASE  .GAP-Y SW@ 4000 - G-MOST !
  -1 ONES? ! ['] ROW-FOR ALL-ITEMS  0 ONES? ! ['] ROW-FOR ALL-ITEMS
  G-ROW-TRACKS
  2C FR@ PADS-Y -  #G-ROWS T@ 1- G-MOST @ * -  #G-ROWS T@ FOR R@ 1- G-ROW @ - NEXT      \ a higher box has higher rows
  DUP 0 > G-RT @ AND IF
    G-RSPARE !  0 G-RFRS !
    G-RT @ @ FOR R@ 1- ROW-TRACK NIP DUP V-UNIT 0= IF V-NUM 1 MAX F4240 MIN G-RFRS +! ELSE DROP THEN NEXT
    G-RFRS @ IF
      0 BEGIN DUP G-RT @ @ < WHILE
        DUP ROW-TRACK NIP DUP V-UNIT 0= IF
          V-NUM 1 MAX F4240 MIN DUP G-RSPARE @ G-RFRS @ SCALE
          DUP NEGATE G-RSPARE +!  SWAP NEGATE G-RFRS +!  OVER G-ROW +!
        ELSE DROP THEN 1+ REPEAT DROP
    ELSE G-RSPARE @
      #G-ROWS T@ BEGIN DUP WHILE OVER 0 > WHILE 2DUP / DUP >R OVER 1- G-ROW +! 1- SWAP R> - SWAP REPEAT THEN 2DROP
    THEN
  ELSE
    #G-ROWS T@ BEGIN DUP WHILE OVER 0 > WHILE 2DUP / DUP >R OVER 1- G-ROW +! 1- SWAP R> - SWAP REPEAT THEN 2DROP
  THEN
  Y @ 0 BEGIN DUP #G-ROWS T@ < WHILE DUP G-ROW >R R@ @ ROT DUP R> ! + G-MOST @ + SWAP 1+ REPEAT G-ROW ! ;
: G-START  ( only? -- ) \ STY is that of the grid
  TB @ C40 ERASE  ONLY-M T!  .GAP SW@ 4000 - GAP T!  .COLUMNS SW@ TRACKS-IN  #COLS T@ TEMPLATE T!
  ROOF @ ITEMS !  0 #ITEMS !  STY @ >R G-ITEMS, R> STY !  PUT-ALL  G-WIDTHS ;
: GRID     ( -- )
  TB+ >R >R  0 G-START  #ITEMS @ IF
    G-STARTS  ['] LAY-G ALL-ITEMS
    HOST-NODE @ STYLE-AT  G-HEIGHTS  ['] PLACE-G ALL-ITEMS  #G-ROWS T@ G-ROW @ G-MOST @ - Y ! THEN  R> R> TB- ;
' GRID 'GRID !
: M-GRID   ( -- ) \ to M-PEN and M-WORD, as if it was one word
  TB+ >R >R  -1 G-START  G-GAPS SUM-W OVER + M-WORD +!
  0 0 0 #COLS T@ FOR                                                                  ( gaps sum fr of-one )
    R@ 1- DUP MOST-W @ SWAP WANT-W @ ?DUP IF  >R 3E8 R@ SCALE MAX SWAP R> + SWAP ELSE >R ROT R> + ROT ROT THEN NEXT
  7FFF MIN SWAP 3E8 SCALE 7FFF MIN + + M-PEN +!  R> R> TB- ;
' M-GRID 'M-GRID !
0 OF-PAGE !
DECIMAL
