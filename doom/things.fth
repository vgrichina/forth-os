\ things.fth: sprites, gratings and the weapon: r_things.c. Then RENDER, all of it together.
HEX

\ --- pictures: for every sprite, frame (A..) and direction (0..7) the lump ---
8000 CONSTANT FLIPPED                    \ added to the lump if it is to be mirrored
1D   CONSTANT #FRAMES
VARIABLE FRAMES                          \ shorts; 0 where there is none
VARIABLE NAMES                           \ of the sprites, 4 letters each
: FRAME>   ( sprite frame -- a ) SWAP #FRAMES * + 10 * FRAMES @ + ;
: INSTALL  ( letters lump sprite -- ) \ letters: frame and direction, which is 0 if it is for all
  ROT DUP C@ 41 - DUP #FRAMES U< 0= IF 2DROP 2DROP EXIT THEN
  SWAP 1+ C@ 30 - >R FRAME> R>           ( lump a direction )
  ?DUP IF 1- 7 AND 2* + W! ELSE 8 FOR 2DUP R@ 1- 2* + W! NEXT 2DROP THEN ;
\ info.fth comes after this file, so its words are looked up when needed
: LATER    ( a u -- n ) 2DUP FIND DUP 0= IF DROP ERROR-HOOK THEN NIP NIP 4 + @ EXECUTE ;
: SPRITES-INIT
  S" SPRNAMES" LATER NAMES !  S" #SPRITES" LATER  DUP #FRAMES 10 * * ALLOC FRAMES !
  S" S_START" LUMP#  BEGIN 1+ DUP ENTRY 4 + @ WHILE          ( #sprites lump )
    OVER FOR DUP ENTRY 8 + @  R@ 1- 4 * NAMES @ + @ = IF
      DUP ENTRY C + OVER R@ 1- INSTALL
      DUP ENTRY E + C@ IF DUP ENTRY E + OVER FLIPPED + R@ 1- INSTALL THEN
    THEN NEXT
  REPEAT 2DROP ;

\ --- vissprites: the things in view ---
0 FIELD VS.X1 FIELD VS.X2                \ columns
  FIELD VS.X FIELD VS.Y FIELD VS.Z FIELD VS.TOP   \ where it stands, and its highest point
  FIELD VS.PATCH FIELD VS.MID            \ pixel at eye height
  FIELD VS.SCALE FIELD VS.STEP           \ and pixels per column, negative if mirrored
  FIELD VS.START                         \ pixel in column X1
  FIELD VS.MAP                           \ 0: a shadow
CONSTANT /VISSPRITE
100 CONSTANT #VISSPRITES
#VISSPRITES 1+ /VISSPRITE * TABLE VISSPRITES    \ the last one is scratch
VARIABLE VS                              \ the next free one
: EDGE     ( x -- column ) VS @ VS.SCALE @ F* MIDDLE + 10 >> ;
: SHAPE    ( lump x scale step -- f ) \ x to the right of the eye; fills in the columns. 0: not in view
  VS @ >R  R@ VS.STEP !  R@ VS.SCALE !
  SWAP DUP FLIPPED AND SWAP 7FFF AND LUMP DROP  DUP R@ VS.PATCH !    ( x flip patch )
  ROT OVER 4 + SW@ 10 LSHIFT -           ( flip patch left )
  DUP EDGE R@ VS.X1 !  OVER W@ 10 LSHIFT + EDGE 1- R@ VS.X2 !        ( flip patch )
  SWAP IF W@ 10 LSHIFT 1-  R@ VS.STEP @ NEGATE R@ VS.STEP ! ELSE DROP 0 THEN R@ VS.START !
  R@ VS.X1 @ 0< IF R@ VS.X1 @ R@ VS.STEP @ * NEGATE R@ VS.START +!  0 R@ VS.X1 ! THEN
  R@ VS.X2 @ VIEWW 1- MIN R@ VS.X2 !  R@ VS.X1 @ R> VS.X2 @ > 0= ;
: SHADE    ( shadow? frame map -- map' )
  ROT IF 2DROP 0 EXIT THEN  SWAP 8000 AND IF DROP 0 >MAP THEN  FIXEDMAP @ ?DUP IF NIP THEN ;
: PROJECT  ( thing -- ) \ LIGHTS is its sector's row
  >R  R@ M.X @ VIEWX @ -  R@ M.Y @ VIEWY @ -                         ( dx dy )
  2DUP VIEWSIN @ F* SWAP VIEWCOS @ F* +  DUP 40000 < IF 2DROP R> 2DROP EXIT THEN
  >R VIEWCOS @ F* SWAP VIEWSIN @ F* SWAP -  R>                       ( x distance )
  OVER ABS OVER 2 LSHIFT > IF 2DROP R> DROP EXIT THEN
  R@ M.SPRITE @ R@ M.FRAME @ 7FFF AND #FRAMES 1- MIN FRAME>
  R@ M.X @ R@ M.Y @ >ANGLE R@ M.ANGLE @ - 90000000 + 1D RSHIFT 2* + W@   ( x distance lump )
  ?DUP 0= IF 2DROP R> DROP EXIT THEN
  ROT ROT PROJECTION SWAP F/ 10000 OVER F/ SHAPE 0= IF R> DROP EXIT THEN
  R@ M.X @ VS @ VS.X !  R@ M.Y @ VS @ VS.Y !  R@ M.Z @ DUP VS @ VS.Z !
  VS @ VS.PATCH @ 6 + SW@ 10 LSHIFT +  DUP VS @ VS.TOP !  VIEWZ @ - VS @ VS.MID !
  R@ M.FLAGS @ 40000 AND  R> M.FRAME @  LIGHTS @ VS @ VS.SCALE @ C >> 2F MIN CELL@  SHADE VS @ VS.MAP !
  VS @ VISSPRITES #VISSPRITES /VISSPRITE * + U< IF /VISSPRITE VS +! THEN ;
: FIND-THINGS
  VISSPRITES VS !  0 BEGIN DUP #SEEN @ < WHILE
    SEEN OVER CELL@ DUP S.LIGHT @ WALL-LIGHT LIGHTS !
    S.THINGS @ BEGIN ?DUP WHILE DUP PROJECT M.SNEXT @ REPEAT
  1+ REPEAT DROP ;

\ --- drawing things with holes ---
/COLS TABLE BOTTOM-CLIP  /COLS TABLE TOP-CLIP  \ a[x] for one sprite
80808080 CONSTANT UNKNOWN                \ in them: nothing hides it so far
VARIABLE SHOWN-FROM  VARIABLE SHOWN-TO   \ the a[x] in use: last row above, first below
VARIABLE POST-MID                        \ pixel of the patch at eye height, fixed
VARIABLE POST-SCALE  VARIABLE POST-TOP   \ rows per pixel; row of the first pixel
: STRETCH  ( mid scale -- ) 2DUP POST-SCALE ! POST-MID !  F* CENTERYF SWAP - POST-TOP ! ;
: DRAW-POSTS ( posts -- ) \ in column COL-X
  BEGIN POST? WHILE
    DUP C@ POST-SCALE @ * POST-TOP @ +                       ( post top )
    OVER 1+ C@ POST-SCALE @ * OVER +  1- 10 >>  SHOWN-TO @ COL-X @ CELL@ 1- MIN
    SWAP FFFF + 10 >>  SHOWN-FROM @ COL-X @ CELL@ 1+ MAX  SWAP   ( post first last )
    COL-MAP @ IF >R >R DUP C@ 10 LSHIFT POST-MID @ SWAP -  OVER 3 +  R> SWAP R> SWAP COLUMN
    ELSE FUZZ-COLUMN THEN
  NEXT-POST REPEAT DROP ;
: DRAW-VIS ( vs -- )
  >R  R@ VS.MAP @ COL-MAP !  R@ VS.STEP @ ABS COL-STEP !  R@ VS.MID @ R@ VS.SCALE @ STRETCH
  R@ VS.START @  R@ VS.X1 @ BEGIN DUP R@ VS.X2 @ > 0= WHILE  ( pixel x )
    DUP COL-X !  OVER 10 >> R@ VS.PATCH @ 2DUP W@ U< IF PATCH-COLUMN DRAW-POSTS ELSE 2DROP THEN
    SWAP R@ VS.STEP @ + SWAP
  1+ REPEAT R> DROP 2DROP ;

\ --- gratings: textures with holes, in the middle of a wall with two sides ---
: DRAW-GRATING ( drawseg x1 x2 -- ) \ only the columns not drawn yet
  X2 ! X1 ! >R
  R@ DS.SEG @ DUP SEG !  DUP G.BACK @ BACK !  DUP G.SIDE @ WSIDE !
  DUP G.FRONT @ DUP FRONT !  SWAP SEG-LIGHT LIGHTS !
  R@ DS.BOTTOMS @ SHOWN-TO !  R@ DS.TOPS @ SHOWN-FROM !
  WSIDE @ D.MID @ NOW DUP MIDTEX !  SEG @ G.LINE @ L.FLAGS @ 10 AND IF
    TALLNESS  FRONT @ S.FLOOR @ BACK @ S.FLOOR @ MAX +
  ELSE DROP FRONT @ S.CEIL @ BACK @ S.CEIL @ MIN THEN  VIEWZ @ - ROWOFF + MIDY !
  X1 @ R@ DS.X1 @ - R@ DS.STEP @ * R@ DS.SCALE1 @ + SCALE !
  X1 @ BEGIN DUP X2 @ > 0= WHILE
    DUP COL-X !  DUP 4 * R@ DS.MASKED @ +  DUP @ DUP MAXINT = IF 2DROP ELSE      ( x a column )
      MAXINT ROT !
      LIGHTS @ SCALE @ C >> 2F MIN CELL@ COL-MAP !  -1 SCALE @ U/ COL-STEP !  MIDY @ SCALE @ STRETCH
      MIDTEX @ >TEXTURE DUP X.MASK @ ROT AND 4 * SWAP X.POSTS @ + @ ?DUP IF DRAW-POSTS THEN
    THEN
    R@ DS.STEP @ SCALE +!
  1+ REPEAT R> 2DROP ;

\ --- sprites, the far ones first ---
: HIDE     ( from to -- ) \ columns X1 to X2, where nothing nearer does
  X1 @ BEGIN DUP X2 @ > 0= WHILE         ( from to x )
    2DUP CELL@ UNKNOWN = IF >R OVER R@ CELL@ OVER R@ CELL! R> THEN
  1+ REPEAT 2DROP DROP ;
: BEHIND?  ( vs drawseg -- f ) \ the thing is farther than the wall: it may be hidden
  >R DUP VS.SCALE @  R@ DS.SCALE1 @ R@ DS.SCALE2 @ ORDER   ( vs scale low high ; drawseg )
  ROT DUP >R < IF 2DROP R> R> 2DROP 0 EXIT THEN
  R> < 0= IF R> 2DROP -1 EXIT THEN
  R> DS.SEG @ DUP G.V2 @ SWAP G.V1 @ >R                      ( vs v2 ; v1 )
  SWAP DUP VS.X @ R@ V.X @ -  SWAP VS.Y @ R@ V.Y @ -         ( v2 dx dy ; v1 )
  ROT DUP V.X @ R@ V.X @ -  SWAP V.Y @ R> V.Y @ -  SIDE ;
: CLIP-BY  ( vs drawseg -- ) \ what that wall does to the sprite
  2DUP BEHIND? IF
    SWAP >R DUP DS.SIL @                 ( drawseg sil ; vs )
    OVER DS.BELOW @ R@ VS.Z @ >   IF DUP 1 AND IF OVER DS.BOTTOMS @ BOTTOM-CLIP HIDE THEN THEN
    OVER DS.ABOVE @ R> VS.TOP @ < IF DUP 2 AND IF OVER DS.TOPS @ TOP-CLIP HIDE THEN THEN
    2DROP
  ELSE NIP DUP DS.MASKED @ IF X1 @ X2 @ DRAW-GRATING ELSE DROP THEN THEN ;
: DRAW-SPRITE ( vs -- )
  BOTTOM-CLIP /COLS 80 FILL  TOP-CLIP /COLS 80 FILL
  DS @ BEGIN DUP DRAWSEGS U> WHILE /DRAWSEG -                ( vs drawseg )
    2DUP DS.X1 @ SWAP VS.X1 @ MAX X1 !  2DUP DS.X2 @ SWAP VS.X2 @ MIN X2 !
    X1 @ X2 @ > 0= IF 2DUP CLIP-BY THEN
  REPEAT DROP
  DUP VS.X1 @ X1 !  DUP VS.X2 @ X2 !     \ the rest of it is free
  ALL-ROWS BOTTOM-CLIP HIDE  NO-ROWS TOP-CLIP HIDE
  BOTTOM-CLIP SHOWN-TO !  TOP-CLIP SHOWN-FROM !  DRAW-VIS ;
VARIABLE BEST
: FARTHEST ( -- vs | 0 ) \ of those not drawn
  MAXINT BEST !  0 VISSPRITES BEGIN DUP VS @ U< WHILE
    DUP VS.SCALE @ BEST @ < IF NIP DUP DUP VS.SCALE @ BEST ! THEN
  /VISSPRITE + REPEAT DROP ;

\ --- the weapon ---
: DRAW-WEAPON ( psprite row -- ) \ row of maps
  LIGHTS !  DUP PS.STATE @ ?DUP 0= IF DROP EXIT THEN
  DUP >R @ R@ 4 + @ 7FFF AND FRAME> W@ ?DUP 0= IF R> 2DROP EXIT THEN                ( psprite lump ; state )
  OVER PS.X @ A00000 -  10000 10000 SHAPE 0= IF R> 2DROP EXIT THEN
  PS.Y @ 648000 SWAP -  VS @ VS.PATCH @ 6 + SW@ 10 LSHIFT +  VS @ VS.MID !
  PLAYER P.POWERS 8 + @ DUP 80 > SWAP 8 AND OR  R> 4 + @  LIGHTS @ 2F CELL@  SHADE VS @ VS.MAP !
  NO-ROWS SHOWN-FROM !  ALL-ROWS SHOWN-TO !  VS @ DRAW-VIS ;

\ --- everything ---
: RENDER   ( -- ) \ what PLAYER sees
  PLAYER P.MO @ DUP M.X @ VIEWX !  DUP M.Y @ VIEWY !  M.ANGLE @ VIEWANGLE !  PLAYER P.VIEWZ @ VIEWZ !
  PLAYER P.EXTRALIGHT @ EXTRALIGHT !  PLAYER P.FIXEDCOLORMAP @ ONE-MAP
  RENDER-LEVEL  FIND-THINGS
  BEGIN FARTHEST ?DUP WHILE DUP DRAW-SPRITE MAXINT SWAP VS.SCALE ! REPEAT
  DS @ BEGIN DUP DRAWSEGS U> WHILE /DRAWSEG -
    DUP DS.MASKED @ IF DUP DUP DS.X1 @ OVER DS.X2 @ DRAW-GRATING THEN
  REPEAT DROP
  PLAYER P.MO @ M.SUBSECTOR @ SS.SECTOR @ S.LIGHT @ WALL-LIGHT
  PLAYER P.PSPRITES 2DUP SWAP DRAW-WEAPON  /PSPRITE + SWAP DRAW-WEAPON ;
: RENDER-INIT ( -- )
  WAD-INIT LIGHT-INIT VIEW-INIT LEVEL-INIT SPRITES-INIT
  S" SKY1" TEXTURE# SKYTEXTURE !  ZP @ KEEP ! ;
