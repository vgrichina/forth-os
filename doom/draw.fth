\ draw.fth: columns, spans and patches into SCREEN#, and the light tables.
HEX
\ The original is 320 x 200, shown 4 wide and 3 high, so its pixels are higher than wide. A row
\ here has SCREENW of them: on the phone 448, of which its panel shows 427. The pictures of
\ the original go in the middle, and the view goes on at both sides of that
C8 CONSTANT SCREENH
SCREENW CONSTANT VIEWW   A8 CONSTANT VIEWH   \ the view is at the top
54 CONSTANT CENTERY
SCREENW 140 - 1 RSHIFT CONSTANT MARGIN

\ --- inner loops. A color goes through a map: 100 bytes, one step of darkness ---
\ The loops are in arm64.fth and x86.fth. The shadow takes pixels from the row below (+) or above
CREATE FUZZ ROW, +-+-++-++-+++-+++----+--++++-+-++--++----++++-++-+ ALIGN

\ --- light: 10 levels, each a row of maps, the near ones first ---
S" COLORMAP" LUMP# LUMP DROP CONSTANT COLORMAPS  \ 0 as bright as it gets .. 1F black, 20 white
: >MAP     ( n -- map ) 100 * COLORMAPS + ;
C00  TABLE WALL-LIGHTS                   \ 10 rows of 30, by scale
2000 TABLE FLAT-LIGHTS                   \ 10 rows of 80, by distance
200  TABLE ONE-LIGHT                     \ the row that counts while FIXEDMAP is set
VARIABLE FIXEDMAP                        \ a map for all, or 0
VARIABLE EXTRALIGHT                      \ of a shot
: DIM      ( level n -- map ) SWAP F SWAP - 4 * SWAP - 0 MAX 1F MIN >MAP ;
: LIGHT-INIT
  300 FOR R@ 1- 30 U/MOD SWAP  2 S/ DIM  R@ 1- 4 * WALL-LIGHTS + ! NEXT
  800 FOR R@ 1- 80 U/MOD SWAP  A00000 SWAP 1+ 14 LSHIFT F/ C >> 2 S/ DIM  R@ 1- 4 * FLAT-LIGHTS + ! NEXT ;
: ONE-MAP    ( n -- ) \ use map n for everything; 0 for none
  DUP IF >MAP 80 FOR DUP R@ 1- 4 * ONE-LIGHT + ! NEXT THEN FIXEDMAP ! ;
: LIGHT-ROW  ( light table size -- row )
  FIXEDMAP @ IF 2DROP DROP ONE-LIGHT EXIT THEN
  ROT 4 >> EXTRALIGHT @ + 0 MAX F MIN * + ;
: WALL-LIGHT ( light -- row ) WALL-LIGHTS C0 LIGHT-ROW ;
: FLAT-LIGHT ( light -- row ) FLAT-LIGHTS 200 LIGHT-ROW ;

\ --- columns of the view ---
VARIABLE COL-X  VARIABLE COL-STEP        \ where; pixels of the picture to one of the screen
VARIABLE COL-MAP                         \ 0: a shadow
VARIABLE FUZZ-AT                         \ where in FUZZ it goes on
: >SCREEN    ( x y -- a ) SCREENW * + SCREEN# + ;
: COLUMN     ( y top bottom pixels -- ) \ the pixel at y, fixed point, comes to CENTERY
  >R OVER - 1+ DUP 0 > 0= IF 2DROP R> 2DROP EXIT THEN
  R> SWAP >R SWAP DUP >R                 ( y pixels top ; n top )
  CENTERY - COL-STEP @ * ROT +  COL-MAP @ SWAP COL-STEP @
  COL-X @ R> >SCREEN R> DRAW-COLUMN ;
: FUZZ-COLUMN ( top bottom -- ) \ it looks one row up and down
  VIEWH 2 - MIN SWAP 1 MAX SWAP  OVER - 1+ DUP 0 > 0= IF 2DROP EXIT THEN >R
  6 >MAP SWAP COL-X @ SWAP >SCREEN R> FUZZ-AT @ FUZZ FUZZ-LOOP FUZZ-AT ! ;

\ --- patches: pictures with holes, for the status bar, menus and title ---
VARIABLE POST-X  VARIABLE POST-Y
: A-POST     ( post -- )
  POST-Y @ SCREENH CUT DUP 0 > IF >R POST-X @ SWAP >SCREEN R> DRAW-POST ELSE 2DROP DROP THEN ;
: PATCH      ( x y patch -- ) \ x from MARGIN on; the patch says which of its pixels goes there
  DUP >R 6 + SW@ - POST-Y !  R@ 4 + SW@ -  R>
  DUP W@ FOR                             ( left patch )
    OVER R@ 1- + MARGIN + DUP SCREENW U< IF
      POST-X !  R@ 1- OVER PATCH-COLUMN
      BEGIN POST? WHILE DUP A-POST NEXT-POST REPEAT DROP
    ELSE DROP THEN
  NEXT 2DROP ;
