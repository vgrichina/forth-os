\ render.fth: walls, floors and ceilings: r_main.c, r_bsp.c, r_segs.c and r_plane.c.
\ The tree of nodes gives the walls from near to far. Walls are drawn at once; each
\ leaves in CEIL-CLIP and FLOOR-CLIP what is still free, and notes down what it
\ leaves open for floors (planes) and what may hide sprites (drawsegs).
HEX
: CELL!   ( n a i -- ) 4 * + ! ;        \ a[i] = n
: CELL@    ( a i -- n ) 4 * + @ ;

\ --- the eye, and tables between columns and angles ---
VARIABLE VIEWX  VARIABLE VIEWY  VARIABLE VIEWZ  VARIABLE VIEWANGLE
VARIABLE VIEWSIN  VARIABLE VIEWCOS
A00000 CONSTANT PROJECTION               \ 320 columns are 90 degrees
VIEWW F LSHIFT CONSTANT MIDDLE           \ the middle column, fixed
CENTERY 10 LSHIFT CONSTANT CENTERYF
40000000 CONSTANT ANG90   80000000 CONSTANT ANG180
4000 TABLE ANGLE>X                       \ column for a fine angle, 0 = 90 degrees to the right
VIEWW 4 * CONSTANT /COLS                \ a cell for each column
/COLS 4 + TABLE X>ANGLE                       \ angle of each column's left edge, 0 = ahead
/COLS TABLE X-STRETCH                    \ 1/cos of that
2A0  TABLE Y-SLOPE                       \ distance of a floor seen in row y, for height 1
VARIABLE CLIPANGLE                       \ half of what the view covers
: >COLUMN  ( fine -- x ) \ 0..VIEWW, or one beyond that on either side
  FINETANGENT DUP 20000 > IF DROP -1 EXIT THEN  DUP -20000 < IF DROP VIEWW 1+ EXIT THEN
  PROJECTION C00 FINETANGENT F/ F*  MIDDLE SWAP - FFFF + 10 >> -1 MAX VIEWW 1+ MIN ;
: VIEW-INIT
  1000 FOR R@ 1- DUP >COLUMN SWAP 4 * ANGLE>X + ! NEXT
  0 VIEWW 1+ FOR                         \ from the right: the first angle that is not beyond x
    BEGIN DUP ANGLE>X SWAP CELL@ R@ 1- > WHILE 1+ REPEAT
    DUP 13 LSHIFT ANG90 - R@ 1- 4 * X>ANGLE + !
  NEXT DROP
  1000 FOR R@ 1- 4 * ANGLE>X + DUP @ 0 MAX VIEWW MIN SWAP ! NEXT
  X>ANGLE @ CLIPANGLE !
  VIEWW FOR 10000 X>ANGLE R@ 1- CELL@ 13 RSHIFT FINECOSINE ABS F/  R@ 1- 4 * X-STRETCH + ! NEXT
  VIEWH FOR PROJECTION R@ 1- CENTERY - 10 LSHIFT 8000 + ABS F/  R@ 1- 4 * Y-SLOPE + ! NEXT ;

: >ANGLE   ( x y -- angle ) VIEWY @ - SWAP VIEWX @ - SWAP ANGLE-OF ;
: DISTANCE ( x y -- fixed )
  VIEWY @ - ABS  SWAP VIEWX @ - ABS  2DUP > IF SWAP THEN   ( less more )
  DUP 0= IF NIP EXIT THEN
  SWAP OVER F/ 5 >> TANTOANGLE ANG90 + 13 RSHIFT FINESINE F/ ;

\ --- planes: all of the view that shows floor or ceiling of one height, flat and light ---
0 FIELD PL.HEIGHT FIELD PL.PIC FIELD PL.LIGHT FIELD PL.MIN FIELD PL.MAX
  VIEWW 2 RSHIFT 1+ FIELDS PL.TOPS  VIEWW 2 RSHIFT 1+ FIELDS PL.BOTTOMS  \ bytes, for columns -1 .. VIEWW
CONSTANT /PLANE
: TOP      ( x plane -- a ) PL.TOPS + 1+ ;     \ first row; FF: not in this column
: BOTTOM   ( x plane -- a ) PL.BOTTOMS + 1+ ;  \ last row
200 CONSTANT #PLANES                     \ when they are all taken, the next ones share a spare
#PLANES 1+ /PLANE * TABLE PLANES
VARIABLE PLANE-END                       \ the next free one
VARIABLE X1  VARIABLE X2                 \ columns of the piece of wall being drawn

: ALIKE?   ( a b n -- f ) \ n cells
  FOR OVER R@ 1- CELL@ OVER R@ 1- CELL@ = 0= IF R> DROP 2DROP 0 EXIT THEN NEXT 2DROP -1 ;
: ADD-PLANE ( plane min max -- plane ) \ the one at PLANE-END; its first three fields are set
  ROT >R  R@ PL.MAX !  R@ PL.MIN !  -1 R@ TOP VIEWW 2 + FF FILL
  R@ PLANES #PLANES /PLANE * + U< IF /PLANE PLANE-END +! THEN R> ;
: FIND-PLANE ( height pic light -- plane )
  OVER SKYFLAT @ = IF DROP NIP 0 SWAP 0 THEN
  PLANE-END @ >R  R@ PL.LIGHT !  R@ PL.PIC !  R@ PL.HEIGHT !     \ so the search ends there
  PLANES BEGIN DUP R@ 3 ALIKE? 0= WHILE /PLANE + REPEAT
  R> OVER = IF VIEWW -1 ADD-PLANE THEN ;
: FREE-PLANE ( plane -- plane' ) \ itself if nothing is in columns X1 to X2 yet, or a new one
  >R  R@ PL.MIN @ X1 @ MAX R@ TOP  R@ PL.MAX @ X2 @ MIN 1+ R@ TOP
  DUP >R FF SKIP R> U< IF
    R> PLANE-END @ SWAP OVER C COPY  X1 @ X2 @ ADD-PLANE
  ELSE
    R@ PL.MIN @ X1 @ MIN R@ PL.MIN !  R@ PL.MAX @ X2 @ MAX R@ PL.MAX !  R>
  THEN ;

\ --- drawsegs: pieces of wall that were drawn, and how they hide sprites ---
0 FIELD DS.SEG FIELD DS.X1 FIELD DS.X2 FIELD DS.SCALE1 FIELD DS.SCALE2 FIELD DS.STEP
  FIELD DS.SIL                           \ 1: hides below a height, 2: above one
  FIELD DS.BELOW FIELD DS.ABOVE          \ the heights
  FIELD DS.BOTTOMS FIELD DS.TOPS         \ a[x]: first row hidden from below, last from above
  FIELD DS.MASKED                        \ a[x]: texture column of a grating, or 0
CONSTANT /DRAWSEG
7FFFFFFF CONSTANT MAXINT   80000000 CONSTANT MININT
/DRAWSEG 400 * TABLE DRAWSEGS            \ a wall too many is not drawn
VARIABLE DS                              \ the next free one
80000 TABLE OPENINGS   VARIABLE OPENING  \ room for the a[x] above
/COLS TABLE CEIL-CLIP  /COLS TABLE FLOOR-CLIP  \ last row taken from above, first from below
/COLS TABLE NO-ROWS    /COLS TABLE ALL-ROWS    \ -1 and VIEWH

\ --- a piece of wall ---
VARIABLE SEG   VARIABLE FRONT   VARIABLE BACK     \ back: 0 or the sector behind
VARIABLE ANGLE1                          \ of the seg's first end, seen from the eye
VARIABLE WSIDE  VARIABLE PEG             \ its side; the line's flags
VARIABLE NORMAL VARIABLE DIST  VARIABLE OFFSET   \ the wall's line: direction and distance of its nearest point
VARIABLE SCALE  VARIABLE SCALE-STEP
VARIABLE MIDTEX VARIABLE TOPTEX VARIABLE LOWTEX  VARIABLE MASKED
VARIABLE MIDY   VARIABLE TOPY   VARIABLE LOWY    \ pixel of them that is at eye height
VARIABLE WTOP   VARIABLE WBOTTOM VARIABLE WHIGH  VARIABLE WLOW   \ heights of front and back
VARIABLE MARKCEIL  VARIABLE MARKFLOOR
VARIABLE CEILPLANE VARIABLE FLOORPLANE
VARIABLE LIGHTS                          \ row of maps
CREATE TOPROW 8 ALLOT  CREATE BOTTOMROW 8 ALLOT   \ screen rows of the heights, 20.12, and
CREATE HIGHROW 8 ALLOT CREATE LOWROW 8 ALLOT      \ what to add for the next column
: ROW!     ( height row -- )
  >R 4 >>  DUP SCALE @ F* CENTERYF 4 >> SWAP - R@ !  SCALE-STEP @ F* NEGATE R> 4 + ! ;
: ROW+     ( row -- ) DUP 4 + @ SWAP +! ;

VARIABLE TEXCOL  VARIABLE YL  VARIABLE YH  VARIABLE CC  VARIABLE FC
: MARK     ( top bottom plane -- )
  >R 2DUP > IF 2DROP R> DROP EXIT THEN  COL-X @ R@ BOTTOM C!  COL-X @ R> TOP C! ;
: PIECE    ( y top bottom texture -- ) TEXCOL @ SWAP TEXTURE-COLUMN COLUMN ;
: WALL-COLUMN ( x -- )
  DUP COL-X !  4 * DUP CEIL-CLIP + CC !  FLOOR-CLIP + FC !
  TOPROW @ FFF + C >>  CC @ @ 1+ MAX YL !
  MARKCEIL @ IF CC @ @ 1+  YL @ FC @ @ MIN 1-  CEILPLANE @ MARK THEN
  BOTTOMROW @ C >>  FC @ @ 1- MIN YH !
  MARKFLOOR @ IF YH @ CC @ @ MAX 1+  FC @ @ 1-  FLOORPLANE @ MARK THEN
  MIDTEX @ TOPTEX @ OR LOWTEX @ OR MASKED @ OR IF
    X>ANGLE COL-X @ CELL@ VIEWANGLE @ + NORMAL @ - ANG90 + 13 RSHIFT FINETANGENT
    OFFSET @ SWAP DIST @ F* - 10 >> TEXCOL !
    LIGHTS @ SCALE @ C >> 2F MIN CELL@ COL-MAP !
    -1 SCALE @ U/ COL-STEP !
  THEN
  MIDTEX @ IF
    MIDY @ YL @ YH @ MIDTEX @ PIECE
    VIEWH CC @ !  -1 FC @ !
  ELSE
    TOPTEX @ IF
      HIGHROW @ C >> FC @ @ 1- MIN       ( bottom )
      DUP YL @ < IF DROP YL @ 1- ELSE DUP >R TOPY @ YL @ ROT TOPTEX @ PIECE R> THEN CC @ !
    ELSE MARKCEIL @ IF YL @ 1- CC @ ! THEN THEN
    LOWTEX @ IF
      LOWROW @ FFF + C >> CC @ @ 1+ MAX  ( top )
      DUP YH @ > IF DROP YH @ 1+ ELSE DUP >R LOWY @ SWAP YH @ LOWTEX @ PIECE R> THEN FC @ !
    ELSE MARKFLOOR @ IF YH @ 1+ FC @ ! THEN THEN
    MASKED @ IF TEXCOL @ MASKED @ COL-X @ CELL! THEN
  THEN
  SCALE-STEP @ SCALE +!  TOPROW ROW+  BOTTOMROW ROW+  HIGHROW ROW+  LOWROW ROW+ ;

\ --- what a piece of wall looks like: r_segs.c ---
: SCALE-AT ( x -- scale ) \ of the wall in column x
  X>ANGLE SWAP CELL@  DUP ANG90 + 13 RSHIFT FINESINE DIST @ F*       ( angle den )
  SWAP VIEWANGLE @ + NORMAL @ - ANG90 + 13 RSHIFT FINESINE PROJECTION F*  ( den num )
  2DUP 10 >> > IF SWAP F/ 100 MAX 400000 MIN ELSE 2DROP 400000 THEN ;
: PLACE    ( -- ) \ DIST, OFFSET and the scales
  SEG @ G.ANGLE @ ANG90 + NORMAL !
  SEG @ G.V1 @ DUP V.X @ SWAP V.Y @ DISTANCE                         ( hyp )
  NORMAL @ ANGLE1 @ - DUP ABS DUP ANG90 U< 0= IF DROP ANG90 THEN     ( hyp turn a )
  ANG90 OVER - 13 RSHIFT FINESINE >R ROT DUP R> F* DIST !            ( turn a hyp )
  SWAP 13 RSHIFT FINESINE F*  SWAP 0< 0= IF NEGATE THEN
  WSIDE @ D.XOFF @ + SEG @ G.OFFSET @ + OFFSET !
  X1 @ SCALE-AT DUP SCALE !  X2 @ SCALE-AT                          ( scale1 scale2 )
  2DUP SWAP - X2 @ X1 @ - S/ SCALE-STEP !    \ 0 for a single column
  DS @ >R  R@ DS.SCALE2 !  R@ DS.SCALE1 !  SCALE-STEP @ R> DS.STEP ! ;
: NOW      ( texture -- texture' ) TEXTURE-NOW SWAP CELL@ ;
: TALLNESS ( texture -- fixed ) >TEXTURE X.HEIGHT @ ;
: ROWOFF   ( -- fixed ) WSIDE @ D.YOFF @ ;
: LOOKS    ( sil below above bottoms tops -- ) \ how it hides sprites
  DS @ >R  R@ DS.TOPS !  R@ DS.BOTTOMS !  R@ DS.ABOVE !  R@ DS.BELOW !  R> DS.SIL ! ;
: ONE-SIDED
  -1 MARKFLOOR !  -1 MARKCEIL !
  WSIDE @ D.MID @ DUP NOW MIDTEX !
  PEG @ 10 AND IF TALLNESS WBOTTOM @ + ELSE DROP WTOP @ THEN ROWOFF + MIDY !
  3 MAXINT MININT NO-ROWS ALL-ROWS LOOKS ;
: DIFFER?  ( pic-a pic-b -- f ) \ or the light does
  @ SWAP @ = 0=  FRONT @ S.LIGHT @ BACK @ S.LIGHT @ = 0= OR ;
: TWO-SIDED
  BACK @ S.CEIL @ VIEWZ @ - WHIGH !  BACK @ S.FLOOR @ VIEWZ @ - WLOW !
  0 0 0 0 0 LOOKS  DS @ >R
  WBOTTOM @ WLOW @ > IF 1 R@ DS.SIL ! FRONT @ S.FLOOR @ R@ DS.BELOW !
  ELSE WLOW @ 0 > IF 1 R@ DS.SIL ! MAXINT R@ DS.BELOW ! THEN THEN
  WTOP @ WHIGH @ < IF 2 R@ DS.SIL +! FRONT @ S.CEIL @ R@ DS.ABOVE !
  ELSE WHIGH @ 0< IF 2 R@ DS.SIL +! MININT R@ DS.ABOVE ! THEN THEN
  WHIGH @ WBOTTOM @ > 0= DUP IF
    NO-ROWS R@ DS.BOTTOMS !  MAXINT R@ DS.BELOW !  R@ DS.SIL DUP @ 1 OR SWAP ! THEN
  WLOW @ WTOP @ < 0= DUP IF
    ALL-ROWS R@ DS.TOPS !  MININT R@ DS.ABOVE !  R@ DS.SIL DUP @ 2 OR SWAP ! THEN
  OR                                     ( shut ; drawseg )
  FRONT @ S.CEILPIC @ SKYFLAT @ =  BACK @ S.CEILPIC @ SKYFLAT @ = AND IF WHIGH @ WTOP ! THEN
  DUP WLOW @ WBOTTOM @ = 0= OR  FRONT @ S.FLOORPIC BACK @ S.FLOORPIC DIFFER? OR MARKFLOOR !
      WHIGH @ WTOP @ = 0= OR    FRONT @ S.CEILPIC  BACK @ S.CEILPIC  DIFFER? OR MARKCEIL !
  WHIGH @ WTOP @ < IF
    WSIDE @ D.TOP @ DUP NOW TOPTEX !
    PEG @ 8 AND IF DROP WTOP @ ELSE TALLNESS WHIGH @ + THEN ROWOFF + TOPY ! THEN
  WLOW @ WBOTTOM @ > IF
    WSIDE @ D.BOTTOM @ NOW LOWTEX !
    PEG @ 10 AND IF WTOP @ ELSE WLOW @ THEN ROWOFF + LOWY ! THEN
  WSIDE @ D.MID @ IF OPENING @ X1 @ 4 * - DUP MASKED ! R@ DS.MASKED !
    X2 @ X1 @ - 1+ 4 * OPENING +! THEN
  R> DROP ;
: SAVE-CLIP ( clip -- a ) \ a copy of columns X1 to X2 that can be indexed the same way
  X1 @ 4 * + OPENING @  X2 @ X1 @ - 1+ 4 *  DUP >R COPY
  OPENING @ X1 @ 4 * -  R> OPENING +! ;
: SAVE-CLIPS
  DS @ >R  R@ DS.SIL @ MASKED @ IF DROP 3 THEN
  DUP 2 AND IF R@ DS.TOPS @    0= IF CEIL-CLIP SAVE-CLIP R@ DS.TOPS ! THEN THEN
      1 AND IF R@ DS.BOTTOMS @ 0= IF FLOOR-CLIP SAVE-CLIP R@ DS.BOTTOMS ! THEN THEN
  MASKED @ IF
    R@ DS.SIL @ 2 AND 0= IF MININT R@ DS.ABOVE ! THEN
    R@ DS.SIL @ 1 AND 0= IF MAXINT R@ DS.BELOW ! THEN  3 R@ DS.SIL !
  THEN R> DROP ;
: SEG-LIGHT ( sector seg -- row ) \ walls along the axes differ a little, for contrast
  SWAP S.LIGHT @ SWAP G.LINE @ L.SLOPE @
  DUP 0= IF DROP 10 - ELSE 1 = IF 10 + THEN THEN WALL-LIGHT ;
: WALL     ( start stop -- ) \ draw the open columns start to stop of SEG
  X2 ! X1 !
  DS @ DRAWSEGS /DRAWSEG 400 * + = IF EXIT THEN
  OPENING @ OPENINGS 80000 /COLS 3 * - + U< 0= IF EXIT THEN
  SEG @ G.SIDE @ WSIDE !  SEG @ G.LINE @ L.FLAGS DUP @ DUP PEG ! 100 OR SWAP !  \ 100: seen, for a map
  PLACE
  0 MIDTEX !  0 TOPTEX !  0 LOWTEX !  0 MASKED !
  FRONT @ S.CEIL @ VIEWZ @ - WTOP !  FRONT @ S.FLOOR @ VIEWZ @ - WBOTTOM !
  DS @ >R  SEG @ R@ DS.SEG !  X1 @ R@ DS.X1 !  X2 @ R@ DS.X2 !  0 R> DS.MASKED !
  BACK @ IF TWO-SIDED ELSE ONE-SIDED THEN
  FRONT @ SEG @ SEG-LIGHT LIGHTS !
  FRONT @ S.FLOOR @ VIEWZ @ < 0= IF 0 MARKFLOOR ! THEN
  FRONT @ S.CEIL @ VIEWZ @ > 0= FRONT @ S.CEILPIC @ SKYFLAT @ = 0= AND IF 0 MARKCEIL ! THEN
  WTOP @ TOPROW ROW!  WBOTTOM @ BOTTOMROW ROW!  WHIGH @ HIGHROW ROW!  WLOW @ LOWROW ROW!
  MARKCEIL @ IF CEILPLANE @ FREE-PLANE CEILPLANE ! THEN
  MARKFLOOR @ IF FLOORPLANE @ FREE-PLANE FLOORPLANE ! THEN
  X1 @ BEGIN DUP X2 @ > 0= WHILE DUP WALL-COLUMN 1+ REPEAT DROP
  SAVE-CLIPS  /DRAWSEG DS +! ;

\ --- which columns: r_bsp.c ---
VIEWW TABLE SHUT                         \ a byte for each column, 1: there is a wall all the way
: SPAN-END ( x end c -- x' ) >R SHUT + SWAP SHUT + SWAP R> SKIP SHUT - ;   \ past the c
: OPEN-WALLS ( x1 x2 -- ) \ the wall goes from x1 up to x2: draw what can be seen of it
  >R BEGIN R@ 1 SPAN-END DUP R@ < WHILE DUP R@ 0 SPAN-END  SWAP OVER 1- WALL REPEAT R> 2DROP ;
: U>       SWAP U< ;
: CUT-ANGLE ( a span -- a' out? ) \ a from one edge of the view towards the other, at most all of it
  OVER CLIPANGLE @ 2* U> IF SWAP CLIPANGLE @ 2* - U> 0= CLIPANGLE @ 2* SWAP ELSE DROP 0 THEN ;
: ANGLE>COLUMN ( a -- x ) ANG90 + 13 RSHIFT ANGLE>X SWAP CELL@ ;
: COLUMNS  ( a1 a2 -- x1 x2 ) \ from angles to the left and right; the same if not in view
  2DUP - >R  CLIPANGLE @ SWAP - R@ CUT-ANGLE ROT CLIPANGLE @ + R> CUT-ANGLE   ( a2 out a1 out )
  ROT OR IF 2DROP 0 0 EXIT THEN
  CLIPANGLE @ - ANGLE>COLUMN SWAP  CLIPANGLE @ SWAP - ANGLE>COLUMN ;
: SOLID?   ( -- f ) \ nothing can be seen through SEG
  BACK @ DUP 0= IF 0= EXIT THEN
  DUP S.CEIL @ FRONT @ S.FLOOR @ > 0=  SWAP S.FLOOR @ FRONT @ S.CEIL @ < 0= OR ;
: NOTHING? ( -- f ) \ both sides are the same: floor, ceiling, flats, light
  FRONT @ BACK @ 5 ALIKE?  SEG @ G.SIDE @ D.MID @ 0= AND ;
: ADD-LINE ( seg -- )
  DUP SEG !  DUP G.V1 @ DUP V.X @ SWAP V.Y @ >ANGLE DUP ANGLE1 !
  SWAP G.V2 @ DUP V.X @ SWAP V.Y @ >ANGLE                  ( a1 a2 )
  2DUP - 0< IF 2DROP EXIT THEN           \ seen from behind
  VIEWANGLE @ - SWAP VIEWANGLE @ - SWAP COLUMNS
  2DUP = IF 2DROP EXIT THEN
  SEG @ G.BACK @ BACK !
  SOLID? IF 2DUP OPEN-WALLS OVER - SWAP SHUT + SWAP 1 FILL EXIT THEN
  NOTHING? IF 2DROP ELSE OPEN-WALLS THEN ;

\ For where the eye is to a box, 3 x 4 ways: x and y of its left and right corner
CREATE CORNERS ROW, 30213020312000002021000031300000203121312130 ALIGN
: BOX@     ( box a -- fixed ) C@ 30 - CELL@ ;
: CORNER   ( box a -- angle ) 2DUP BOX@ ROT ROT 1+ BOX@ >ANGLE VIEWANGLE @ - ;
: VISIBLE? ( box -- f )
  DUP @ VIEWY @ > 0= IF 0 ELSE DUP 4 + @ VIEWY @ < IF 4 ELSE 8 THEN THEN
  OVER 8 + @ VIEWX @ < IF OVER C + @ VIEWX @ > IF 1 ELSE 2 THEN + THEN
  DUP 5 = IF 2DROP -1 EXIT THEN
  4 * CORNERS + 2DUP CORNER ROT ROT 2 + CORNER             ( a1 a2 )
  2DUP - 0< IF 2DROP -1 EXIT THEN
  COLUMNS SWAP OVER 1 SPAN-END > ;

2000 TABLE SEEN  VARIABLE #SEEN          \ sectors in view, near ones first, for their things
: SUBSECTOR ( n -- )
  >SUBSECTOR DUP SS.SECTOR @ DUP FRONT !  >R
  R@ S.FLOOR @ VIEWZ @ < IF R@ S.FLOOR @ R@ S.FLOORPIC @ R@ S.LIGHT @ FIND-PLANE FLOORPLANE ! THEN
  R@ S.CEIL @ VIEWZ @ >  R@ S.CEILPIC @ SKYFLAT @ = OR
    IF R@ S.CEIL @ R@ S.CEILPIC @ R@ S.LIGHT @ FIND-PLANE CEILPLANE ! THEN
  R@ S.VALID @ VALIDCOUNT @ = 0= #SEEN @ 800 < AND IF
    VALIDCOUNT @ R@ S.VALID !  R@ SEEN #SEEN @ CELL!  1 #SEEN +! THEN
  R> DROP
  DUP SS.FIRST @ SWAP SS.#SEGS @ FOR DUP ADD-LINE /SEG + NEXT DROP ;
: WALK     ( node -- ) \ the near side, then the far one if any of it can be seen
  DUP 8000 AND IF 7FFF AND SUBSECTOR EXIT THEN
  >NODE >R  VIEWX @ VIEWY @ R@ SIDE-OF
  DUP 4 * R@ N.KIDS + @ RECURSE
  1 XOR  DUP 10 * R@ N.BOX + VISIBLE? IF 4 * R> N.KIDS + @ RECURSE ELSE R> 2DROP THEN ;

\ --- floors, ceilings and sky: r_plane.c ---
VARIABLE FLAT  VARIABLE RISE             \ being drawn: pixels; height from the eye
VARIABLE FROM-X  VARIABLE FAR           \ a span: first column, distance
VARIABLE XBASE  VARIABLE YBASE           \ step from pixel to pixel at distance 1
4 VIEWH * TABLE SPAN-START               \ first column of the piece in each row
: ROW-SPAN ( y stop -- ) \ draw row y from its start up to stop
  OVER SPAN-START SWAP CELL@ DUP FROM-X !  - >R
  DUP FROM-X @ SWAP >SCREEN >R           ( y ; n to )
  Y-SLOPE SWAP CELL@ RISE @ F* FAR !
  FLAT @  LIGHTS @ FAR @ 14 >> 7F MIN CELL@                          ( flat map )
  X-STRETCH FROM-X @ CELL@ FAR @ F*  X>ANGLE FROM-X @ CELL@ VIEWANGLE @ + 13 RSHIFT
  2DUP FINECOSINE F* VIEWX @ +  ROT ROT FINESINE F* VIEWY @ + NEGATE  ( flat map x y )
  XBASE @ FAR @ F*  YBASE @ FAR @ F*  R> R> DRAW-SPAN ;
VARIABLE T1  VARIABLE B1  VARIABLE T2  VARIABLE B2
: ROWS     ( x plane -- ) \ column x-1 has rows T1..B1, x has T2..B2: end some spans, start others
  2DUP TOP DUP 1- C@ T1 ! C@ T2 !  OVER SWAP BOTTOM DUP 1- C@ B1 ! C@ B2 !
  BEGIN T1 @ T2 @ <  T1 @ B1 @ > 0= AND WHILE T1 @ OVER ROW-SPAN  1 T1 +! REPEAT
  BEGIN B1 @ B2 @ >  B1 @ T1 @ < 0= AND WHILE B1 @ OVER ROW-SPAN -1 B1 +! REPEAT
  BEGIN T2 @ T1 @ <  T2 @ B2 @ > 0= AND WHILE DUP SPAN-START T2 @ CELL!  1 T2 +! REPEAT
  BEGIN B2 @ B1 @ >  B2 @ T2 @ < 0= AND WHILE DUP SPAN-START B2 @ CELL! -1 B2 +! REPEAT DROP ;
: DRAW-FLAT ( plane -- )
  DUP PL.PIC @ >FLAT FLAT !  DUP PL.HEIGHT @ VIEWZ @ - ABS RISE !  DUP PL.LIGHT @ FLAT-LIGHT LIGHTS !
  >R R@ PL.MIN @ BEGIN DUP R@ PL.MAX @ 1+ > 0= WHILE DUP R@ ROWS 1+ REPEAT R> 2DROP ;
: SKY-COLUMN ( x plane -- )
  OVER COL-X !  2DUP TOP C@ >R  BOTTOM C@ R> SWAP 640000 ROT ROT    ( y top bottom )
  X>ANGLE COL-X @ CELL@ VIEWANGLE @ + 16 RSHIFT SKYTEXTURE @ TEXTURE-COLUMN COLUMN ;
: DRAW-SKY ( plane -- )
  10000 COL-STEP !  0 >MAP COL-MAP !
  >R R@ PL.MIN @ BEGIN DUP R@ PL.MAX @ > 0= WHILE DUP R@ SKY-COLUMN 1+ REPEAT R> 2DROP ;
: DRAW-PLANES
  PLANES BEGIN DUP PLANE-END @ U< WHILE
    DUP PL.PIC @ SKYFLAT @ = IF DUP DRAW-SKY ELSE DUP DRAW-FLAT THEN
  /PLANE + REPEAT DROP ;

\ --- a frame ---
VARIABLE SIDES#                          \ columns at each side that nobody sees: not drawn
: SIDES!   ( n -- ) \ what hides sprites above hides all of them there
  SIDES# !  VIEWW FOR  VIEWH ALL-ROWS R@ 1- CELL!
    R@ 1- SIDES# @ -  VIEWW SIDES# @ 2* -  U< IF -1 ELSE VIEWH THEN  NO-ROWS R@ 1- CELL! NEXT ;
: RENDER-LEVEL \ all but the things, seen from VIEWX VIEWY VIEWZ VIEWANGLE
  1 VALIDCOUNT +!
  VIEWANGLE @ 13 RSHIFT DUP FINESINE VIEWSIN !  FINECOSINE VIEWCOS !
  VIEWANGLE @ ANG90 - 13 RSHIFT DUP FINECOSINE PROJECTION F/ XBASE !
  FINESINE PROJECTION F/ NEGATE YBASE !
  PLANES PLANE-END !  DRAWSEGS DS !  OPENINGS OPENING !  0 #SEEN !
  SHUT VIEWW 1 FILL  SHUT SIDES# @ +  VIEWW SIDES# @ 2* -  0 FILL
  NO-ROWS CEIL-CLIP /COLS COPY  ALL-ROWS FLOOR-CLIP /COLS COPY
  #NODES @ 1- WALK  DRAW-PLANES ;
: LEVEL-INIT
  S" F_SKY1" FLAT# SKYFLAT !  PLANES #PLANES 1+ /PLANE * 0 FILL  MARGIN SIDES! ;
