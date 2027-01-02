\ places.fth: the second half of layout.fth: boxes with a position, what is painted over what, the page as a whole, and what
\ paint.fth has to paint. Needs layout.fth.
HEX
-1 OF-PAGE !
NATIVE-ON
\ --- absolute and fixed boxes: laid out when all else has its place, their records come behind the others ---
VARIABLE LEVELS   VARIABLE LV      \ a walk through the tree keeps 20 bytes for each level: 0 the first node after it, 4 the node around
: LEVEL    ( offset -- a ) LV @ 20 * + LEVELS @ + ;    \ that holds absolute boxes; the others see LAYER-IT
: FOR-NODES ( xt -- ) \ xt ( n -- ) for all that can be seen; what it puts into the level counts for all in it
  DEEPEST 10 + 20 * BORROW LEVELS !  LEVELS @ 20 ERASE  #NODES @ LEVELS @ !  0 LV !
  1 BEGIN DUP #NODES @ < WHILE  BREATH
    BEGIN DUP 0 LEVEL @ < 0= LV @ AND WHILE -1 LV +! REPEAT
    LV @ DEEPEST E + < IF 0 LEVEL DUP 20 + 20 CELLS> 1 LV +! THEN  DUP NEXT-OF 0 LEVEL !
    2DUP SWAP EXECUTE  DUP TAG-OF 3 > IF DUP DISPLAY-OF 0= ELSE 0 THEN IF NEXT-OF ELSE 1+ THEN REPEAT 2DROP ;
VARIABLE NOTES                     \ 0, or 8 bytes for each node: the record of its box; the node that holds it, later its layer (2) and clip (2)
: NOTE-OF  ( n -- a ) 8 * NOTES @ + ;
: TAKE-NOTES ( -- ) #NODES @ 8 * DUP BORROW DUP NOTES ! SWAP NAUGHTS ;
: BOXES-IN ( from to -- ) \ notes these records
  SWAP BEGIN 2DUP > WHILE  BREATH
    DUP KIND-OF 5 AND 0= IF DUP NODE-AT NOTE-OF DUP @ IF DROP ELSE OVER SWAP ! THEN THEN 14 + REPEAT 2DROP ;
: HOLDS?   ( -- f ) .SHOW S@ @CONTENTS = IF 0 EXIT THEN  .PLACE S@ SHIFTS? OR ;               \ absolute boxes in it are placed in its box
: AROUND-IT ( n -- ) \ for FOR-NODES
  4 LEVEL @ OVER NOTE-OF 4 + !  DUP TAG-OF 3 > IF DUP STYLE-AT HOLDS? IF DUP 4 LEVEL ! THEN THEN DROP ;
NATIVE-OFF                         \ small counts here, it runs seldom
: WINDOW-W ( -- n ) VW @ ZOOM @ * ;   : WINDOW-H ( -- n ) VH ZOOM @ * ;
: COVERS?  ( w h -- f ) WINDOW-H 7 * 8 / > SWAP WINDOW-W 7 * 8 / > AND ;                     \ nearly all of the window
VARIABLE HX   VARIABLE HY   VARIABLE HW   VARIABLE HH   \ the box inside the border of what holds it
VARIABLE SX   VARIABLE SY   VARIABLE FLOW-END   VARIABLE FLOW-H                              \ where it would be; the records and the height of the rest
: HELD-IN  ( n -- )
  0 HX ! 0 HY ! WINDOW-W HW ! WINDOW-H HH !  DUP DUP STYLE-OF .PLACE + C@ 3 = IF 2DROP EXIT THEN DROP
  BEGIN NOTE-OF 4 + @ DUP WHILE DUP NOTE-OF @ ?DUP IF  SWAP STYLE-AT
      DUP X-OF 3 BORDER-W + HX !  DUP Y-OF 0 BORDER-W + HY !
      DUP W-OF 3 BORDER-W - 1 BORDER-W - 0 MAX HW !  H-OF 0 BORDER-W - 2 BORDER-W - 0 MAX HH ! EXIT THEN
    REPEAT DROP ;
: SIDE?    ( side -- f ) 2* .INSET + GIVEN? ;
: SIDE     ( side -- n ) DUP SIDE? IF 2* .INSET + GIVEN-BY ELSE DROP 0 THEN ;
: OPPOSITE ( side -- side ) 2 XOR ;
: ABS-W    ( n -- w )
  .WIDE GIVEN? IF DROP .WIDE LEN OUTSIDE CLAMPED 4000 MIN EXIT THEN
  DUP REPLACED? 0= 1 SIDE? 3 SIDE? AND AND IF DROP HW @ 1 SIDE - 3 SIDE - MARGINS-X - PADS-X MAX CLAMPED EXIT THEN
  HW @ 1 SIDE - 3 SIDE -  3 SIDE? 1 SIDE? OR 0= IF SX @ HX @ - 0 MAX - THEN 0 MAX CW !
  FITTED @ >R  0 FITTED !  FIT-W 4000 MIN  R> FITTED !  HW @ CW ! ;
: ABS-H    ( n -- h | 0 ) \ if top and bottom say it
  REPLACED? .HIGH HIGH? OR 0 SIDE? 2 SIDE? AND 0= OR IF 0 EXIT THEN
  HH @ 0 SIDE - 2 SIDE - 0 MARGIN - 2 MARGIN -  .MAX-HIGH HIGH? IF .MAX-HIGH ROW-HIGH MIN THEN  .MIN-HIGH ROW-HIGH MAX 1 MAX ;
: ALONG    ( static first size whole side -- place ) \ side is 3, left, or 0, top
  >R SWAP  R@ SIDE? 0= IF                                                              ( static first whole size )
    R@ OPPOSITE SIDE? IF - + NIP R@ OPPOSITE DUP SIDE SWAP MARGIN + - ELSE 2DROP DROP R@ MARGIN + THEN R> DROP EXIT THEN
  R@ OPPOSITE SIDE? IF  - R@ SIDE - R@ MARGIN - R@ OPPOSITE DUP SIDE SWAP MARGIN + - 0 MAX                  ( static first free )
    R@ AUTO? IF R@ OPPOSITE AUTO? IF 2 / THEN ELSE DROP 0 THEN ELSE 2DROP 0 THEN
  + NIP R@ SIDE + R> MARGIN + ;
: PLACE-ONE ( rec -- )
  1 OVER 3 + C!  DUP X-OF SX !  DUP Y-OF SY !  NODE-AT >R
  R@ HELD-IN  R@ STYLE-AT  HW @ CW !  HH @ HOST-H !  R@ ABS-W  R@ STYLE-AT  R@ ABS-H HIGH-IS !  R@ SWAP LAY-APART
  R@ STYLE-AT  .PLACE S@ 3 =  .ZED SW@ 1- 7FFF U< 0= AND  A-W @ A-H @ COVERS? AND  FLOW-H @ WINDOW-H > AND IF   \ something over all of the page:
    A-FROM @ LAID> !  R> DROP EXIT THEN                                                                    \ better without it
  A-FROM @ LAID> @  SX @ HX @ A-W @ HW @ 3 ALONG  SY @ HY @ A-H @ HH @ 0 ALONG  MOVED
  A-FROM @ LAID> @ BOXES-IN  R> DROP ;
: PLACE-ALL ( -- )
  LAID> @ FLOW-END !  Y @ FLOW-H !  #ABS @ 0= IF EXIT THEN
  TAKE-NOTES  ['] AROUND-IT FOR-NODES  BOXES @ LAID> @ BOXES-IN
  BOXES @ BEGIN DUP LAID> @ < WHILE DUP KIND-OF 4 = IF DUP PLACE-ONE THEN 14 + REPEAT DROP ;

NATIVE-ON
VARIABLE LAST-NODE                 \ STY and LETTERS-OF are for this one
: OF-REC   ( rec -- ) NODE-AT DUP LAST-NODE @ = IF DROP ELSE DUP LAST-NODE ! STYLE-AT LETTERS-OF THEN ;
: REC-H    ( rec -- h ) DUP KIND-OF 1 AND IF OF-REC TALL# @ ELSE H-OF THEN ;
: REC-END  ( rec -- y ) DUP Y-OF SWAP REC-H + ;

\ --- the order of painting. Each box with a position is a layer, and lies by z-index in the layer around that has one ---
400 CONSTANT LAYERS#   40 CONSTANT STUCK#
VARIABLE LAYERS   VARIABLE #LAYERS \ 28 bytes: 0 node, 4 z, 8 the next one in the same, C the first one in it, 10 stuck,
: LAYER    ( i -- a ) 28 * LAYERS @ + ;                  \ 14 records of its box and 18 of the rest: how many, then where to, 1C how deep
                                                     \ 20 nearest opacity group; 24 its parent group and alpha in bits 10..17
VARIABLE CLIPS    VARIABLE #CLIPS  \ 14 bytes: x y x y, what is outside is not to be seen; 0: all is; 10 radius and corners
: CLIP     ( i -- a ) 14 * CLIPS @ + ;
VARIABLE STUCKS   VARIABLE #STUCK  \ 18 bytes: what stays on the glass: 0: 0 at the top, 1 at the bottom, 2 sticky; 4 its first line and
: STUCK    ( i -- a ) 1- 18 * STUCKS @ + ;               \ 8 its end as if the page was not scrolled; for 2: C + EYE-Y so far it is moved, 10 at most;
                                                         \ 14 x and width, if one sees nothing through it
VARIABLE EYE-Y    VARIABLE EYE-H   \ what is on the glass: view.fth says it
: STUCK-BY ( i -- dy ) \ so far down
  STUCK DUP @ 0= IF DROP EYE-Y @ EXIT THEN  DUP @ 1 = IF DROP EYE-Y @ EYE-H @ ?DUP IF + WINDOW-H - THEN EXIT THEN
  DUP C + @ EYE-Y @ + 0 MAX SWAP 10 + @ MIN ;
: NEW-LAYER ( n z -- i )
  #LAYERS @ LAYER >R  R@ 28 ERASE  R@ 4 + !  R@ !  8 LEVEL @ LAYER 10 + @ R@ 10 + !
  8 LEVEL @ LAYER 20 + @ DUP R@ 20 + !
  .OPAQUE S@ FF < IF .OPAQUE S@ 10 LSHIFT OR R@ 24 + ! #LAYERS @ R@ 20 + ! ELSE DROP THEN
  14 LEVEL @ LAYER DUP 1C + @ 1+ R@ 1C + !  C +
  BEGIN DUP @ DUP IF LAYER DUP 4 + @ R@ 4 + @ > IF DROP 0 ELSE 8 + THEN THEN DUP WHILE NIP REPEAT DROP
  DUP @ R> 8 + !  #LAYERS @ DUP ROT !  1 #LAYERS +! ;
: NEW-STUCK ( far most kind -- ) \ for the layer 8 LEVEL
  1 #STUCK +!  #STUCK @ DUP 8 LEVEL @ LAYER 10 + !  STUCK >R  R@ ! R@ 10 + ! R@ C + !  0 R@ 14 + !  7FFFFFFF R@ 4 + !  NOWHERE R> 8 + ! ;
: ?SOLID   ( rec stuck -- rec stuck )
  OVER KIND-OF OVER 14 + @ OR 0= IF  OVER NODE-AT DUP STYLE-OF DUP .BACK + @ FF000000 AND 0=  OVER .OPAQUE + C@ FF = AND  SWAP .CORNERS + C@ 0= AND  SWAP DUP NOTE-OF 4 + W@ LAYER DUP 20 + @ 0= >R @ = AND R> AND IF
    OVER 8 + @ OVER 14 + ! THEN THEN ;
: ?STUCK   ( rec -- )
  #STUCK @ STUCK# < 0= IF DROP EXIT THEN
  .PLACE S@ 3 = IF  .ZED SW@ 1- 7FFF U< OVER DUP W-OF SWAP H-OF COVERS? OR IF DROP EXIT THEN
    DROP 0 0 0 SIDE? 0= 2 SIDE? AND 1 AND NEW-STUCK EXIT THEN
  .PLACE S@ 4 = 0 SIDE? AND  1C LEVEL @ 0= AND  .SHOW S@ DUP @TR = OVER @TD = OR SWAP @ROWGROUP = OR 0= AND
  OVER H-OF 2* WINDOW-H < AND  8 LEVEL @ LAYER 10 + @ 0= AND  18 LEVEL @ AND IF
    WINDOW-H HOST-H !  WINDOW-W CW !  DUP Y-OF 0 SIDE SWAP -  SWAP DUP Y-OF SWAP H-OF + 18 LEVEL @ NOTE-OF @ DUP Y-OF SWAP H-OF + SWAP - 0 MAX  2 NEW-STUCK
  ELSE DROP THEN ;
: ROUND-OF ( w h -- radius ) \ and which corners, from the bit 10000 on; 0: none is round
  .CORNERS S@ DUP 0= IF NIP NIP EXIT THEN ROT ROT  MIN 0 MAX  .ROUND SW@ DUP E000 AND E000 = IF E000 - OVER 640 U*/ ELSE 4000 - THEN
  SWAP 2 / MIN 3FF MIN DUP 1 < IF 2DROP 0 ELSE SWAP 10 LSHIFT OR THEN ;
: LESS-ROUND ( radius n -- radius' ) OVER FFFF AND OVER > IF - ELSE 2DROP 0 THEN ;
: NEW-CLIP ( rec clip -- clip' ) \ what of it is in the box as well
  #CLIPS @ LAYERS# < 0= IF NIP EXIT THEN
  #CLIPS @ CLIP >R  CLIP R@ 14 CELLS>  .HOW S@ SWAP                                    ( how rec ; clip )
  OVER 44 AND 44 = IF DUP W-OF OVER H-OF ROUND-OF 0 BORDER-W LESS-ROUND ?DUP IF R@ 10 + ! THEN THEN
  OVER 4 AND IF  DUP X-OF 3 BORDER-W + R@ @ MAX R@ !  DUP X-OF OVER W-OF + 1 BORDER-W - R@ 8 + @ MIN R@ 8 + ! THEN
  OVER 40 AND IF  DUP Y-OF 0 BORDER-W + R@ 4 + @ MAX R@ 4 + !  DUP Y-OF OVER H-OF + 2 BORDER-W - R@ C + @ MIN R@ C + ! THEN
  2DROP  R> DROP  #CLIPS @ 1 #CLIPS +! ;
: LAYER-IT ( n -- ) \ for FOR-NODES. 8 LEVEL: layer; C: clip; 10: that for absolute boxes; 14: layer with a z-index; 18: the last node with a box;
  DUP TAG-OF 3 > IF  DUP STYLE-AT  .SHOW S@ @CONTENTS = IF
      NOTE-OF 4 +  8 LEVEL @ OVER W!  C LEVEL @ SWAP 2 + W! EXIT THEN
    .PLACE S@ DUP 2 = IF 10 LEVEL @ C LEVEL ! THEN 3 = IF 0 C LEVEL ! THEN
    C LEVEL @ OVER NOTE-OF 6 + W!
    HOLDS? .OPAQUE S@ FF < OR IF #LAYERS @ LAYERS# < IF
      DUP .ZED SW@ DUP IF 8000 - THEN NEW-LAYER 8 LEVEL !  DUP NOTE-OF @ ?DUP IF ?STUCK THEN
      .ZED SW@ .PLACE S@ 2 > OR SHIFTS? OR .OPAQUE S@ FF < OR  8 LEVEL @ LAYER 1C + @ 20 < AND IF 8 LEVEL @ 14 LEVEL ! THEN THEN THEN
    8 LEVEL @ OVER NOTE-OF 4 + W!
    DUP NOTE-OF @ ?DUP IF  OVER 18 LEVEL !
      .HOW S@ 44 AND .SHOW S@ DUP @INLINE = 0= SWAP @TD = 0= AND AND IF C LEVEL @ NEW-CLIP C LEVEL ! ELSE DROP THEN THEN
    HOLDS? IF C LEVEL @ 10 LEVEL ! THEN  .HOW S@ 2 AND IF 1 1C LEVEL ! THEN  DROP
  ELSE NOTE-OF 4 +  8 LEVEL @ OVER W!  C LEVEL @ SWAP 2 + W! THEN ;
: IN-PART  ( rec -- a ) \ of its layer: 14 or 18
  >R  R@ NODE-AT DUP NOTE-OF 4 + W@ LAYER                                              ( node layer )
  SWAP OVER @ OVER = IF DROP -1 ELSE TAG-OF IN{ html body } OVER @ 0= AND THEN
  R> KIND-OF 1 AND 0= AND IF 14 ELSE 18 THEN + ;
: COUNT-IT ( rec -- ) \ and how far the page goes
  1 OVER IN-PART +!  DUP KIND-OF 1 = OVER 10 + @ 0= AND IF DROP EXIT THEN  DUP NODE-AT NOTE-OF 6 + W@ CLIP >R                ( rec ; clip )
  DUP NODE-AT NOTE-OF 4 + W@ LAYER 10 + @ ?DUP IF  STUCK  R> DROP                       ( rec stuck )
    ?SOLID  OVER Y-OF OVER 4 + @ MIN OVER 4 + !  SWAP REC-END OVER 8 + @ MAX SWAP 8 + ! EXIT THEN
  DUP FLOW-END @ < IF -1 ELSE
    DUP REC-END R@ C + @ MIN DUP WINDOW-H > IF PAGE-END @ MAX PAGE-END ! ELSE DROP THEN    \ out of flow adds only scrolling beyond the window
    DUP X-OF WINDOW-W < THEN
  IF DUP X-OF SWAP W-OF + R@ 8 + @ MIN WIDEST @ MAX WIDEST ! ELSE DROP THEN  R> DROP ;
: PLACE-FOR ( to part -- to' ) DUP @ 14 * >R  2DUP ! DROP R> + ;
: IN-TURN  ( to i -- to' ) \ its box, what is below, its own, what is above
  LAYER >R  R@ 14 + PLACE-FOR  R@ C + @                                                 ( to i ; layer )
  BEGIN DUP IF DUP LAYER 4 + @ 0< ELSE 0 THEN WHILE DUP >R RECURSE R> LAYER 8 + @ REPEAT
  SWAP R> 18 + PLACE-FOR SWAP  BEGIN DUP WHILE DUP >R RECURSE R> LAYER 8 + @ REPEAT DROP ;
: SORTED   ( -- ) \ the records, as they are painted
  TAKE-NOTES  LAYERS# 28 * BORROW DUP LAYERS ! 28 ERASE  1 #LAYERS !  LAYERS# 14 * BORROW CLIPS !  1 #CLIPS !
  STUCK# 18 * BORROW STUCKS !  0 #STUCK !  -8000 0 CLIP !  -40000000 0 CLIP 4 + !  10000 0 CLIP 8 + !  3FFFFFFF 0 CLIP C + !  0 0 CLIP 10 + !
  BOXES @ LAID> @ BOXES-IN  ['] LAYER-IT FOR-NODES
  LAID> @ BOXES @ BEGIN 2DUP > WHILE BREATH DUP COUNT-IT 14 + REPEAT 2DROP
  LAID> @ BOXES @ - DUP ROOM?  LAID> @ 0 IN-TURN DROP
  LAID> @ BOXES @ BEGIN 2DUP > WHILE BREATH DUP IN-PART 2DUP @ 14 CELLS> 14 SWAP +! 14 + REPEAT 2DROP
  LAID> @ BOXES @ ROT CELLS> ;
\ --- the page ---
40 CONSTANT CHUNK                  \ records at most; of each chunk of them we keep 14 bytes: where it begins and ends in memory and
VARIABLE CHUNKS   VARIABLE #CHUNKS \ on the page, its clip (10 bits), stuck (7), opacity group (10)
VARIABLE TOPMOST   VARIABLE LOWEST
: CUT-KEY  ( rec -- n ) \ clip, stuck and opacity group
  NOTES @ IF NODE-AT NOTE-OF 4 + DUP 2 + W@ SWAP W@ LAYER DUP 10 + @ A LSHIFT SWAP 20 + @ 11 LSHIFT OR OR ELSE DROP 0 THEN ;
: A-CHUNK  ( from most -- to )
  BREATH  OVER CUT-KEY >R  OVER L, 0 L,  7FFFFFFF TOPMOST !  NOWHERE LOWEST !
  BEGIN 2DUP < WHILE SWAP
    NOTES @ IF DUP CUT-KEY R@ = 0= ELSE 0 THEN IF NIP DUP ELSE
    DUP REC-END LOWEST @ MAX LOWEST !  DUP Y-OF TOPMOST @ MIN TOPMOST !  NOTES @ 0= IF DUP X-OF OVER W-OF + WIDEST @ MAX WIDEST ! THEN
    14 + SWAP THEN REPEAT DROP
  DUP LAID> @ 4 - !  TOPMOST @ REACH @ - L, LOWEST @ REACH @ + L, R> L, ;
: INDEX    ( -- )
  0 #CHUNKS !  LAID> @ DUP CHUNKS !  BOXES @ BEGIN 2DUP > WHILE
    2DUP CHUNK 14 * + MIN  14 ROOM? A-CHUNK REPEAT 2DROP  LAID> @ CHUNKS @ - 14 / #CHUNKS !
  NOTES @ IF #LAYERS @ 4 * ROOM? #LAYERS @ FOR #LAYERS @ R@ - LAYER 24 + @ L, NEXT
    #CLIPS @ 14 * DUP #STUCK @ 18 * DUP >R + ROOM?  CLIPS @ LAID> @ ROT  OVER CLIPS ! DUP LAID> +! CELLS>
    STUCKS @ LAID> @ R>  OVER STUCKS ! DUP LAID> +! CELLS> THEN ;
: LAY-OUT  ( -- ) -1 LAST-NODE !  SORT? @ IF SORTED THEN INDEX ;
VARIABLE LAYOUTS                   \ goes up with each
VARIABLE PASS-ONE   -1 PASS-ONE !  \ a leaf with a temporary inline pointer-events:none
VARIABLE SHIFT-ONE  -1 SHIFT-ONE !
VARIABLE SHIFT-X   VARIABLE SHIFT-Y
VARIABLE SHIFT-CHUNK   VARIABLE SHIFT-STUCK
VARIABLE SHIFT-DX   VARIABLE SHIFT-DY   VARIABLE SHIFT-NODE
: SHIFT-RANGE ( -- first end ) SHIFT-CHUNK @ DUP @ SWAP 4 + @ ;
: SHIFT-BOX? ( n -- f ) \ admit one fixed, unclipped picture and its paint records
  SHIFT-NODE !  0 SHIFT-CHUNK !  0 SHIFT-STUCK !
  #CHUNKS @ CHUNKS @ SWAP FOR
    DUP 10 + @ DUP 3FF AND 0= IF A RSHIFT 7F AND ?DUP IF
      OVER @ NODE-AT SHIFT-NODE @ = IF
        SHIFT-CHUNK @ 0= IF
          STUCK SHIFT-STUCK !  DUP SHIFT-CHUNK !
        ELSE 2DROP R> DROP 0 EXIT THEN
      ELSE DROP THEN
    THEN ELSE DROP THEN 14 + NEXT DROP
  SHIFT-CHUNK @ 0= IF 0 EXIT THEN  SHIFT-RANGE OVER KIND-OF 2 = 0= IF 2DROP 0 EXIT THEN
  BEGIN 2DUP U< WHILE
    OVER NODE-AT SHIFT-NODE @ = 0= IF 2DROP 0 EXIT THEN
    SWAP 14 + SWAP
  REPEAT 2DROP -1 ;
: SHIFT-X-OK? ( rec -- f )
  X-OF DUP -8000 > OVER 7FFF < AND
  SWAP SHIFT-DX @ + DUP -8000 > SWAP 7FFF < AND AND ;
: SHIFT-TO? ( x y n -- f ) \ prepare without modifying anything
  DUP SHIFT-ONE @ = IF DROP SHIFT-X @ SHIFT-Y @ ELSE
    SHIFT-ONE @ -1 = 0= IF DROP 2DROP 0 EXIT THEN
    STYLE-AT .MOVE SW@ .MOVE 2 + SW@
    2DUP MAX C000 U< 0= IF 2DROP 2DROP 0 EXIT THEN
    4000 - SWAP 4000 - SWAP
  THEN
  ROT SWAP - SHIFT-DY !  - SHIFT-DX !
  SHIFT-RANGE BEGIN 2DUP U< WHILE OVER SHIFT-X-OK? 0= IF 2DROP 0 EXIT THEN SWAP 14 + SWAP REPEAT 2DROP -1 ;
: SHIFT-APPLY ( x y n -- )
  SHIFT-ONE ! SHIFT-Y ! SHIFT-X !
  SHIFT-RANGE SHIFT-DX @ SHIFT-DY @ MOVED
  SHIFT-CHUNK @ 8 + SHIFT-DY @ OVER +! 4 + SHIFT-DY @ SWAP +!
  SHIFT-STUCK @ 4 + SHIFT-DY @ OVER +! 4 + SHIFT-DY @ SWAP +!
  SHIFT-STUCK @ 14 + DUP @ IF DUP W@ 8000 XOR 8000 - SHIFT-DX @ + SWAP W! ELSE DROP THEN ;
0 OF-PAGE !   VARIABLE STYLED   0 STYLED !   VARIABLE ALL-NODES   0 ALL-NODES !   -1 OF-PAGE !       \ for change.fth: the styles are there, before
                                   \ BOXES; LINK-AT-XY gives any node that lies there
: LAY-ALL  ( -- )
  0 CHUNKS !  0 SORT? !  0 NOTES !  7FFFFFFF FLOW-END !  0 FLOW-H !
  STYLED @ IF 0 STYLED !  BOXES @ LAID> !  WEB-END -4 AND ROOF ! ELSE  0 BOXES !  STYLES  LAID> @ 3 + -4 AND DUP LAID> ! BOXES ! THEN
  STATE-AT 80 ERASE  WINDOW-W DUP CW ! WIDEST !  WINDOW-H HOST-H !       \ height: 100% of <html> is the window's
  2000 BUDGET !  0 M-DEPTH !  0 LEVEL# !  0 #FLOATS !  0 #UNSET !  0 #WAITS !  0 #DECOS !  0 APART !  0 HIGH-IS !  0 #ABS !  400 200 * BUDGET !
  RUNS# 2* 28 * BORROW RUNS !  FRESH-LINE
  1 #NODES @ WALK-NODES  END-LINE SETTLE  PLACE-ALL ;
VARIABLE PAPER                     \ the node whose background is that of the whole page, or -1: white
: FIND-PAPER ( -- ) \ <html> or <body>
  -1 PAPER !  0 BEGIN 1+ DUP #NODES @ < WHILE
    DUP TAG-OF IN{ html body } IF DUP STYLE-OF DUP .BACK + @ FE000000 U< SWAP .IMAGE + W@ OR IF PAPER ! EXIT THEN  DUP TAG-OF T body = IF DROP EXIT THEN THEN REPEAT DROP ;
: LAYOUT   ( css-width -- )
  OVER-NOW  -1 PASS-ONE !  -1 SHIFT-ONE !  1 LAYOUTS +!  1 MAX 2000 MIN VW !  ['] LAY-ALL CATCH ?FULL          \ no more room: the page ends there
  Y @ FLOW-H @ ?DUP IF NIP THEN PAGE-END !  0 #STUCK !  0 NOTES !
  BOXES @ ?DUP IF LAID> @ SWAP - 14 / 14 * BOXES @ + LAID> !
    BOXES @ BEGIN DUP LAID> @ < WHILE DUP KIND-OF 4 = IF 1 OVER 3 + C! THEN 14 + REPEAT DROP
    WEB-END -4 AND ROOF !  LAID> @ >R  ['] LAY-OUT CATCH ?DUP IF  ?FULL     \ no room to sort them? As they are
      R@ LAID> !  0 NOTES !  0 SORT? !  0 #STUCK !  WEB-END -4 AND ROOF !  ['] LAY-OUT CATCH ?FULL THEN  R> DROP
  ELSE TREE-END DUP LAID> ! DUP BOXES ! CHUNKS ! 0 #CHUNKS ! THEN
  LAID> @ LISTS !  WEB-END -4 AND PAINT-END !  BOXES @ TREE-END = IF -1 PAPER ! ELSE FIND-PAPER THEN ;
: FOR-BOXES ( xt -- ) \ xt ( rec -- )
  >R BOXES @ BEGIN DUP CHUNKS @ < WHILE DUP R@ EXECUTE 14 + REPEAT DROP R> DROP ;
: .BOX     ( rec -- )
  DUP KIND-OF 1 AND IF DROP EXIT THEN
  DUP NODE-AT DUP . DUP TAG-OF T #text = IF DROP ." #text" ELSE NAME-OF TYPE THEN SPACE  DUP X-OF .  DUP Y-OF .  DUP W-OF .  H-OF . CR ;
: .BOXES   ( -- ) ['] .BOX FOR-BOXES ;
: .LETTERS-LINE    ( rec -- ) \ y x w h and the text
  DUP KIND-OF 1 = OVER END-OF AND IF DUP Y-OF .  DUP X-OF .  DUP W-OF .  DUP REC-H .  DUP H-OF SWAP END-OF TYPE CR ELSE DROP THEN ;
: .LINES   ( -- ) -1 LAST-NODE ! ['] .LETTERS-LINE FOR-BOXES ;
VARIABLE BEST-Y
: NODE-Y   ( node -- y ) \ its place, or that of the next one that has one
  7FFFFFFF BEST-Y !  PAGE-H SWAP  BOXES @ BEGIN DUP CHUNKS @ < WHILE
    2DUP NODE-AT SWAP < 0= IF DUP NODE-AT BEST-Y @ < IF DUP NODE-AT BEST-Y !  ROT DROP DUP Y-OF ROT ROT THEN THEN 14 + REPEAT 2DROP ;
: LINK-OF  ( node -- node | 0 ) \ the link it is in
  DUP BEGIN DUP 0 > WHILE
    DUP TAG-OF T a = IF 2DUP NEXT-OF < IF DUP S" href" ATTR-OF IF 2DROP NIP EXIT THEN THEN THEN 1- REPEAT 2DROP 0 ;
VARIABLE TAP-X   VARIABLE TAP-Y   VARIABLE FOUND         \ -1: nothing, 0: something that is no link, or the link
: IN-CLIP? ( key -- f ) \ is what lies there to be seen?
  3FF AND ?DUP 0= IF -1 EXIT THEN  CLIP >R
  TAP-X @ R@ @ < TAP-X @ R@ 8 + @ < 0= OR  TAP-Y @ R@ 4 + @ < OR  TAP-Y @ R> C + @ < 0= OR 0= ;
: LOOK-AT  ( rec -- ) \ is it there, over what was found before?
  TAP-Y @ OVER Y-OF < IF DROP EXIT THEN  TAP-X @ OVER X-OF - OVER W-OF U< 0= IF DROP EXIT THEN
  TAP-Y @ OVER REC-END < 0= IF DROP EXIT THEN  DUP NODE-AT PASS-ONE @ = IF DROP EXIT THEN
  DUP OF-REC  .HIDDEN S@ .LINED S@ 4 AND OR IF DROP EXIT THEN
  ALL-NODES @ IF NODE-AT FOUND ! EXIT THEN
  DUP NODE-AT LINK-OF ?DUP IF FOUND ! DROP EXIT THEN  KIND-OF 1 AND 0= .BACK STY @ + @ FE000000 U< .IMAGE SW@ OR 0= 0= AND IF 0 FOUND ! THEN ;
: LOOK-IN  ( stuck -- ) \ 0: in the page
  >R  #CHUNKS @ CHUNKS @ BEGIN OVER WHILE                                              ( n chunk ; stuck )
    DUP 10 + @ DUP A RSHIFT 7F AND R@ = SWAP IN-CLIP? AND  OVER 8 + @ TAP-Y @ > 0= AND  OVER C + @ TAP-Y @ > AND IF
      DUP 4 + @ OVER @ BEGIN 2DUP > WHILE DUP LOOK-AT 14 + REPEAT 2DROP THEN
    14 + SWAP 1- SWAP REPEAT 2DROP R> DROP ;
: LINK-AT-XY ( x y -- node | 0 )
  -1 LAST-NODE !  -1 FOUND !  SWAP TAP-X !
  #STUCK @ FOR FOUND @ 0< IF DUP R@ STUCK-BY - TAP-Y !  R@ LOOK-IN THEN NEXT
  TAP-Y !  FOUND @ 0< IF 0 LOOK-IN THEN  FOUND @ 0 MAX ;

\ --- what is to be painted: records of 20 bytes behind the boxes, the letters down from the end ---
VARIABLE PAINT>   VARIABLE #PAINT       \ the last one
VARIABLE FIRST-Y   VARIABLE LAST-Y
: O!       ( n offset -- ) PAINT> @ + ! ;
: OUT,     ( x y w h color kind -- )
  20 PAINT> +!  20 ROOM?  20 LAID> +!  1 #PAINT +!  0 O!  14 O!  10 O!  C O!  8 O!  4 O!  0 18 O!  0 1C O! ;
: A-COLOR? ( color -- f ) FE000000 U< ;
: MUCH-OF  ( color -- color' ) \ with the color.s own alpha
  DUP THROUGH DUP 0= IF 2DROP FF000000 ELSE FF XOR 18 LSHIFT SWAP FFFFFF AND OR THEN ;
: ON-GROUND ( color -- color' ) \ as it looks over what is behind the letters
  DUP THROUGH DUP FF = IF DROP EXIT THEN  DUP 0= IF 2DROP FE000000 EXIT THEN  SWAP FFFFFF AND .GROUND STY @ + @ ROT BLENDED ;
: FILL,    ( x y w h color -- ) \ only what is in the strip
  DUP A-COLOR? 0= IF DROP 2DROP 2DROP EXIT THEN >R
  ROT SWAP OVER +  LAST-Y @ MIN SWAP FIRST-Y @ MAX SWAP OVER -                          ( x w y h )
  DUP 0 > IF ROT SWAP R> 1 OUT, ELSE 2DROP 2DROP R> DROP THEN ;
: TINT-OF     ( side -- color ) DUP BORDER-W IF 4 * .TINT + STY @ + @ DUP FF000000 = IF DROP .INK STY @ + @ THEN ON-GROUND ELSE DROP FE000000 THEN ;
: ALL-ALIKE? ( -- f ) \ are the four borders?
  3 FOR R@ BORDER-W 0 BORDER-W = R@ TINT-OF 0 TINT-OF = AND 0= IF R> DROP 0 EXIT THEN NEXT -1 ;
VARIABLE BX   VARIABLE BY   VARIABLE BW   VARIABLE BH
: EDGES-OF    ( -- )
  ALL-ALIKE? IF 0 TINT-OF A-COLOR? IF BX @ BY @ BW @ BH @ 0 TINT-OF 4 OUT,
    0 BORDER-W .PICTURED S@ C0 AND 8 LSHIFT OR 1C O!  BW @ BH @ ROUND-OF 18 O! THEN EXIT THEN
  BX @ BY @ BW @ 0 BORDER-W 0 TINT-OF FILL,  BX @ BY @ BH @ + 2 BORDER-W - BW @ 2 BORDER-W 2 TINT-OF FILL,
  BX @ BY @ 3 BORDER-W BH @ 3 TINT-OF FILL,  BX @ BW @ + 1 BORDER-W - BY @ 1 BORDER-W BH @ 1 TINT-OF FILL, ;
: RIM      ( side -- n ) \ border and padding; percent: never mind
  DUP BORDER-W SWAP 2* .PADDING + DUP FIXED? IF SW@ 4000 - 0 MAX + ELSE DROP THEN ;
\ The damage tracker is loaded after the script engine, which has its own record names.
: REPLACED-RECORD? ( rec -- f ) KIND-OF 2 = ;
: PAINT-TRANSPARENT? ( n -- f ) STYLE-OF .OPAQUE + C@ 0= ;
\ NOTES and LAYERS are layout scratch space. Only the indexed chunk
\ key still belongs to this record after the first paint.
: STUCK-RECORD? ( rec -- f )
  #STUCK @ 0= IF DROP 0 EXIT THEN
  CHUNKS @ #CHUNKS @ FOR
    2DUP 4 + @ U< IF NIP 10 + @ 1FC00 AND 0= 0= R> DROP EXIT THEN
    14 +
  NEXT 2DROP -1 ;
: FILL-ROUND ( x y w h color radius -- ) ?DUP IF >R DUP A-COLOR? IF 1 OUT, R> 18 O! ELSE R> 2DROP 2DROP 2DROP THEN ELSE FILL, THEN ;
VARIABLE OVER#                     \ what PAINT-LIST is for: 0 the page, or one of what is stuck
: SHADE-COLOR ( addr -- color ) 10 + @ DUP 90000001 = IF DROP .INK STY @ + @ ELSE COLOR-CELL THEN MUCH-OF ;
: ONE-SHADOW ( addr -- emitted? )
  DUP 14 + @ IF DROP 0 EXIT THEN
  DUP SHADE-COLOR DUP A-COLOR? 0= IF 2DROP 0 EXIT THEN >R
  DUP 3 SHADE-AT >R
  DUP 0 SHADE-AT BX @ + R@ -  OVER 1 SHADE-AT BY @ + R@ -
  BW @ R@ 2* + 0 MAX  BH @ R> 2* + 0 MAX  R> 7 OUT,
  BW @ BH @ ROUND-OF 18 O!  2 SHADE-AT 0 MAX 200 MIN 1C O!  -1 ;
: SHADOW,  ( -- ) \ all outer shadows, last-to-first, and optional ground fill
  .SHADOW SW@ 0=  OVER# @ OR IF EXIT THEN
  0  .SHADOW SW@ LONG DUP 4 - @ 18 / FOR
    DUP R@ 1- 18 * + ONE-SHADOW ROT OR SWAP
  NEXT DROP
  0= IF EXIT THEN
  .BACK STY @ + @ MUCH-OF FF000000 AND 0= IF EXIT THEN
  BX @ BY @ BW @ BH @ .GROUND STY @ + @ BW @ BH @ ROUND-OF FILL-ROUND ;
VARIABLE IN-OX   VARIABLE IN-OY   VARIABLE IN-SP   VARIABLE IN-COL
: ONE-INSET ( addr -- )
  DUP 14 + @ 0= IF DROP EXIT THEN
  DUP 2 SHADE-AT ZOOM @ 2 * > IF DROP EXIT THEN                  \ skip wide blurred insets that need curved clipping
  DUP SHADE-COLOR DUP A-COLOR? 0= IF 2DROP EXIT THEN IN-COL !
  DUP 0 SHADE-AT IN-OX !  DUP 1 SHADE-AT IN-OY !  3 SHADE-AT IN-SP !
  IN-SP @ 0 > IN-OX @ 0= AND IN-OY @ 0= AND IF                                        \ inset 0 0 0 spread: inner ring
    BX @ BY @ BW @ BH @ IN-COL @ 4 OUT,  IN-SP @ 1C O!  BW @ BH @ ROUND-OF 18 O! EXIT
  THEN
  IN-OY @ 0= IF EXIT THEN                                                             \ horizontal top/bottom bevel
  BW @ BH @ ROUND-OF FFFF AND >R
  BW @ R@ 2* - 0 MAX 0= IF R> DROP EXIT THEN
  IN-OY @ 0 > IF
    BX @ R@ +  BY @  BW @ R> 2* -  IN-OY @ IN-COL @ FILL,
  ELSE
    BX @ R@ +  BY @ BH @ + IN-OY @ +  BW @ R> 2* -  IN-OY @ NEGATE IN-COL @ FILL,
  THEN ;
: INSET-SHADOWS, ( -- )
  .SHADOW SW@ 0=  OVER# @ OR IF EXIT THEN
  .SHADOW SW@ LONG DUP 4 - @ 18 / FOR DUP R@ 1- 18 * + ONE-INSET NEXT DROP ;
VARIABLE 'OWN-SIZE                 \ ( node -- w h ) of the picture behind it, in pixels of its own; 0 0: not known yet
: NO-SIZE  DROP 0 0 ;   ' NO-SIZE 'OWN-SIZE !
VARIABLE PW   VARIABLE PH          \ how large that picture is to be
: LIES-AT  ( room v -- n ) DUP E000 AND E000 = IF E000 - 640 SCALE ELSE NIP 4000 - THEN ;
: HOW-LARGE ( node -- )
  'OWN-SIZE @ EXECUTE  2DUP * 0= IF PH ! PW ! EXIT THEN  4000 MIN ZOOM @ * PH !  4000 MIN ZOOM @ * PW !
  .BACK-W SW@ AUTO = 0= IF
    .BACK-H SW@ AUTO = IF
      BW @ .BACK-W SW@ LIES-AT 1 MAX  DUP PH @ SWAP PW @ U*/ 1 MAX PH !  PW ! EXIT
    THEN
    BW @ .BACK-W SW@ LIES-AT 1 MAX PW !  BH @ .BACK-H SW@ LIES-AT 1 MAX PH ! EXIT
  THEN
  .PICTURED S@ 3 AND DUP 3 = IF BW @ PW ! BH @ PH ! THEN  DUP 1 3 WITHIN IF
    PH @ BW @ PW @ U*/ BH @ < OVER 1 = = IF PW @ BH @ PH @ U*/ 1 MAX PW ! BH @ PH ! ELSE PH @ BW @ PW @ U*/ 1 MAX PH ! BW @ PW ! THEN THEN DROP ;
VARIABLE BG-X   VARIABLE BG-Y   VARIABLE BG-W   VARIABLE BG-H   VARIABLE BG-R
: ONE-BEHIND ( node long-addr pad-clip? -- )
  IF BX @ 3 BORDER-W + BG-X !  BY @ 0 BORDER-W + BG-Y !
     BW @ 3 BORDER-W - 1 BORDER-W - 0 MAX BG-W !  BH @ 0 BORDER-W - 2 BORDER-W - 0 MAX BG-H !
     BW @ BH @ ROUND-OF 0 BORDER-W LESS-ROUND BG-R !
  ELSE BX @ BG-X !  BY @ BG-Y !  BW @ BG-W !  BH @ BG-H !  BW @ BH @ ROUND-OF BG-R ! THEN
  BG-W @ 0= BG-H @ 0= OR IF 2DROP EXIT THEN
  DUP @ DUP 1 = SWAP 3 = OR IF
    NIP  BG-X @ BG-Y @ BG-W @ BG-H @ 0 6 OUT,  18 O!  BG-R @ 1C O! EXIT THEN
  @ 2 = 0= IF DROP EXIT THEN
  BG-X @ BG-Y @ BG-W @ BG-H @ 4 3 OUT,  80000000 OR DUP 18 O!  HOW-LARGE  BG-R @ 1C O!
  BG-X @ BG-W @ PW @ - .BACK-X SW@ LIES-AT +  BG-Y @ BG-H @ PH @ - .BACK-Y SW@ LIES-AT +  PW @ PH @  .PICTURED S@ 24 AND 0 OUT, ;
: BEHIND,  ( node -- ) \ the picture(s) or gradient(s) of the box, bottom to top
  .IMAGE SW@ DUP 0= IF 2DROP EXIT THEN  LONG
  DUP @ 4 = IF
    DUP 4 + @ FOR
      OVER OVER R@ 1- 4 * 8 + + @ DUP FFFF AND LONG SWAP 10000 AND ONE-BEHIND
    NEXT 2DROP EXIT
  THEN  0 ONE-BEHIND ;
: PAINT-BOX ( rec -- )
  DUP X-OF BX ! DUP Y-OF BY ! DUP W-OF BW ! DUP H-OF BH !  SHADOW,
  DUP NODE-AT PAPER @ = IF
    .IMAGE SW@ IF 0 BX ! 0 BY ! PAGE-W BW ! PAGE-H BH ! DUP NODE-AT BEHIND, DUP X-OF BX ! DUP Y-OF BY ! DUP W-OF BW ! DUP H-OF BH ! THEN ELSE
    .HOW S@ 8 AND 0= IF BX @ BY @ BW @ BH @ .BACK STY @ + @ MUCH-OF BW @ BH @ ROUND-OF FILL-ROUND  DUP NODE-AT BEHIND, THEN THEN
  INSET-SHADOWS,
  0 BORDER-W 1 BORDER-W OR 2 BORDER-W OR 3 BORDER-W OR IF EDGES-OF THEN
  DUP KIND-OF 2 = IF
    BX @ 3 RIM +  BY @ 0 RIM +  BW @ 3 RIM - 1 RIM - 0 MAX  BH @ 0 RIM - 2 RIM - 0 MAX  2DUP ROUND-OF >R
    .HOW S@ 4 RSHIFT 3 AND 3 OUT,  R> 0 RIM LESS-ROUND 1C O!
    NODE-AT DUP 18 O!  TAG-OF IN{ canvas video } IF PAINT> @ 14 + DUP @ 8 OR SWAP ! THEN ELSE DROP THEN ;
VARIABLE LET>   VARIABLE LETS      \ where the next letter goes, and the first
: FOR-LETTERS ( n -- ) 2* 7 + -4 AND BORROW DUP LET> ! LETS ! ;
: LET,     ( c -- ) LET> @ W!  2 LET> +! ;
: LETTER,  ( c -- ) \ blanks in a row are one
  DUP BLANK-W IF DROP 0 WW !  SPACES-OF @ 1 AND 0=  LET> @ LETS @ = IF 0 ELSE LET> @ 2 - W@ 20 = THEN AND 0= IF 20 LET, THEN EXIT THEN
  DUP UNDRAWN? IF DROP ELSE AS-SHOWN LET, 1 WW ! THEN ;
: OUT-LETTERS ( x y w -- )
  .INK STY @ + @ ON-GROUND DUP A-COLOR? 0= IF 2DROP 2DROP EXIT THEN  TALL# @ SWAP 2 OUT,  FACE# @ PAINT> @ 1+ C!  SIZE# @ PAINT> @ 2 + W!  LETS @ 18 O!  LET> @ LETS @ - 1 RSHIFT 1C O! ;
: RULED    ( rec up -- ) \ a line over or under its letters, so far from the base line
  >R  DUP X-OF  OVER Y-OF UP# @ + R> - ROT W-OF  SIZE# @ 7 + E / 1 MAX  .INK STY @ + @ ON-GROUND FILL, ;
: PAINT-TEXT ( rec -- )
  DUP END-OF DUP 0= IF 2DROP EXIT THEN FOR-LETTERS  0 WW !  .SPACES S@ SPACES-OF !  .CAPITALS S@ CAPITALS !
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
: TOO-BIG      ( -- ) LETS @ BEGIN DUP LET> @ < WHILE DUP W@ UPC OVER W! 2 + REPEAT DROP ;
: PAINT-MARK ( rec -- )
  30 FOR-LETTERS  DUP H-OF .MARK S@                                                    ( rec n mark )
  DUP 3 < IF NIP DUP 0= IF DROP 2022 ELSE 1 = IF 25CB ELSE 25A0 THEN THEN LET, ELSE
    OVER 1 F9F WITHIN 0= IF DROP 3 THEN
    DUP 3 = IF DROP DUP 0< IF 2D LET, NEGATE THEN DIGITS, ELSE
    DUP >R 6 < IF LETTERS, ELSE ROMAN, THEN R> 1 AND IF TOO-BIG THEN THEN  2E LET, THEN
  0 LETS @ BEGIN DUP LET> @ < WHILE DUP W@ WIDTH-OF ROT + SWAP 2 + REPEAT DROP          ( rec w )
  OVER X-OF OVER - ROT Y-OF ROT OUT-LETTERS ;
: PAINT-REC ( rec -- )
  REACH @ IF DUP KIND-OF 1 AND IF 0 ELSE DUP OF-REC .SHADOW SW@ DUP IF DROP ITS-REACH THEN THEN ELSE 0 THEN >R          ( rec ; reach )
  DUP Y-OF R@ - LAST-Y @ < 0= IF R> 2DROP EXIT THEN  DUP REC-END R> + FIRST-Y @ > 0= IF DROP EXIT THEN
  DUP OF-REC  .HIDDEN S@ IF DROP EXIT THEN
  DUP KIND-OF DUP 1 = IF DROP PAINT-TEXT ELSE 3 = IF PAINT-MARK ELSE PAINT-BOX THEN THEN ;
: PAPER-COLOR ( -- color ) PAPER @ 0< IF FFFFFF ELSE PAPER @ STYLE-OF .GROUND + @ THEN ;
VARIABLE NOW-CUT
: CUT-TO   ( key -- f ) \ the next ones are cut to that. Is something left?
  3FF AND  DUP NOW-CUT @ = IF DROP -1 EXIT THEN  DUP NOW-CUT !
  DUP 0= IF DROP -8000 -40000000 20000 7FFFFFFF 0 5 OUT, -1 EXIT THEN
  CLIP >R  R@ @  R@ 4 + @  R@ 8 + @ R@ @ - 0 MAX  R@ C + @ R@ 4 + @ - 0 MAX             ( x y w h )
  2DUP 0= SWAP 0= OR IF 2DROP 2DROP R> DROP  -1 NOW-CUT ! 0 ELSE 0 5 OUT,
    R> 10 + @ DUP FFFF AND DUP 1 100 WITHIN IF
      DUP DUP * 10 * DUP 20000 + ROOF @ LAID> @ - U< IF BORROW 1C O!  DROP 18 O! ELSE DROP 2DROP THEN
    ELSE 2DROP THEN -1 THEN ;
\ Opacity groups follow stacking contexts; the array after the chunks holds parent and alpha.
VARIABLE FADE-NOW
: FADE-INFO ( i -- a ) 4 * CHUNKS @ + #CHUNKS @ 14 * + ;
: FADE-PARENT ( i -- i' ) FADE-INFO W@ ;
: IN-FADE? ( child parent -- f ) >R BEGIN DUP R@ = IF DROP R> DROP -1 EXIT THEN DUP WHILE FADE-PARENT REPEAT DROP R> DROP 0 ;
: FADE-OPEN ( i -- ) DUP FADE-NOW @ = IF DROP EXIT THEN DUP FADE-PARENT RECURSE
  DUP FADE-NOW ! FADE-INFO @ 10 RSHIFT >R 0 0 0 0 R> 8 OUT, ;
: FADE-TO ( i -- ) DUP FADE-NOW @ = IF DROP EXIT THEN
  BEGIN DUP FADE-NOW @ IN-FADE? 0= WHILE 0 0 0 0 0 9 OUT, FADE-NOW @ FADE-PARENT FADE-NOW ! REPEAT
  FADE-OPEN -1 NOW-CUT ! ;
: PAINT-ALL ( -- )
  OVER# @ 0= IF 0 FIRST-Y @ PAGE-W LAST-Y @ FIRST-Y @ - PAPER-COLOR 1 OUT, THEN  0 NOW-CUT !  0 FADE-NOW !
  #CHUNKS @ CHUNKS @ BEGIN OVER WHILE                                                  ( n chunk )
    DUP 8 + @ LAST-Y @ <  OVER C + @ FIRST-Y @ > AND  OVER 10 + @ A RSHIFT 7F AND OVER# @ = AND IF
      DUP 10 + @ DUP 11 RSHIFT FADE-TO CUT-TO IF DUP 4 + @ OVER @ BEGIN 2DUP > WHILE DUP PAINT-REC 14 + REPEAT 2DROP THEN THEN
    14 + SWAP 1- SWAP REPEAT 2DROP  0 FADE-TO ;
CREATE BLANK-PAGE 20 ALLOT
: PAINT-LIST ( y h -- a n ) \ only white, if this tree is not laid out
  PAINT-END @ 0= IF BLANK-PAGE LAID> !  BLANK-PAGE 20 - PAINT> !  0 #PAINT !  BLANK-PAGE 40 + ROOF !
    >R >R 0 R> 4000 R> FFFFFF 1 OUT,  BLANK-PAGE #PAINT @ EXIT THEN
  OVER + LAST-Y !  FIRST-Y !  LISTS @ DUP LAID> ! 20 - PAINT> !  0 #PAINT !  PAINT-END @ ROOF !  -1 LAST-NODE !
  ['] PAINT-ALL CATCH DUP FULL = 0= AND THROW
  LISTS @ #PAINT @ FOR DUP C@ 8 = IF LAID> @ OVER 18 + ! ROOF @ LAID> @ - 0 MAX OVER 1C + ! THEN 20 + NEXT DROP
  LISTS @ #PAINT @ ;
: STUCK-AT ( i -- y h ) \ where it is on the page now. To paint it take STUCK-BY from y, and put its number into OVER#
  DUP STUCK >R  R@ 4 + @  R@ 8 + @  R> @ 2 < IF WINDOW-H MIN SWAP 0 MAX SWAP THEN  OVER - 0 MAX  ROT STUCK-BY ROT + SWAP ;
VARIABLE B-X   VARIABLE B-Y   VARIABLE B-H
: BURIED?  ( i -- f ) \ headings that stick lie on each other: does one see this one at all?
  DUP STUCK 14 + @ DUP B-X ! 0= IF DROP 0 EXIT THEN  DUP STUCK-AT B-H ! B-Y !
  #STUCK @ SWAP - FOR #STUCK @ R@ - 1+ DUP STUCK 14 + @ B-X @ = IF STUCK-AT B-H @ < 0= SWAP B-Y @ = AND IF R> DROP -1 EXIT THEN ELSE DROP THEN NEXT 0 ;
NATIVE-OFF
0 OF-PAGE !
DECIMAL
