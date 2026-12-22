\ tiles.fth: the page on the GPU. It lies there in tiles, pictures of 168 x 100 pixels that PAINT-TO has drawn;
\ to scroll and to zoom only moves them. After view.fth. The words GL-.. are those of gpu.fth, on the phone, or of its twin
\ web-os/sys/gpu.fth, in a page: see gl.fth. BROWSE-GPU is BROWSE-FB with another xt for VIEWER.
HEX  NATIVE-ON
168 CONSTANT TILE-W   100 CONSTANT TILE-H    \ 3 side by side; a line of them is a multiple of 20 bytes
24 CONSTANT #TILES                           \ 13.3 MB; the bar at the bottom has 3.3 more
VARIABLE FEW   4 FEW !                       \ at most so many new ones in a picture,
VARIABLE PATIENCE   HZ A0 / PATIENCE !       \ and none is begun after so long: scrolling goes on
CREATE TILES #TILES 20 * ALLOT
: TILE     ( i -- t ) 20 * TILES + ;
: .IMAGE ; : .COL 4 + ; : .ROW 8 + ; : .ZOOM C + ;   \ of which zoom, 0: it is empty
: .PAGE 10 + ; : .USED 14 + ; : .STALE 18 + ;        \ the last picture that wanted it, 1 less if beside the glass; shown, but to be drawn anew
VARIABLE NOW                                 \ number of this picture, times 2
VARIABLE COL   VARIABLE ROW
: ALIVE?   ( t -- f ) DUP .PAGE @ PAGE# @ =  SWAP .ZOOM @ 0= 0= AND ;
: FRESH?   ( t -- f ) DUP .ZOOM @ ZOOM @ =  SWAP .PAGE @ PAGE# @ = AND ;
: THERE?   ( t -- f ) DUP .ROW @ ROW @ =  OVER .COL @ COL @ = AND  SWAP FRESH? AND ;
: FIND-TILE ( -- t | 0 ) #TILES FOR R@ 1- TILE THERE? IF R> 1- TILE EXIT THEN NEXT 0 ;
: OLDER    ( t1 t2 -- t ) OVER 0= IF NIP EXIT THEN 2DUP .USED @ SWAP .USED @ < IF SWAP THEN DROP ;
: FREE-TILE    ( -- t | 0 )                      \ the one not wanted for longest
  0 #TILES FOR R@ 1- TILE DUP .USED @ NOW @ 1- < IF OLDER ELSE DROP THEN NEXT ;

\ --- which are wanted: those on the glass, then as many rows as there is room for, all but one of them ahead ---
VARIABLE TOP-ROW   VARIABLE ON-ROWS          \ on the glass
VARIABLE LEFT-COL  VARIABLE ON-COLS   VARIABLE SPARE-ROWS
VARIABLE DOWNWARD  -1 DOWNWARD !   VARIABLE FURTHEST
: FLOOR    ( n size -- n ) OVER 0< IF SWAP 1+ SWAP / 1- ELSE / THEN ;
: ROWS-IN  ( from length size -- first n ) >R OVER + 1- R@ FLOOR  SWAP R> FLOOR  SWAP OVER - 1+ ;
: UNSCALED ( n -- n ) 10 LSHIFT SCALE @ 1- + SCALE @ / ;    \ so many of the page's pixels are on the glass
: TILED-H   ( -- n ) GLASS-H BAR-H - UNSCALED ;
: ROWS     ( -- n ) PAGE-H GLASS-H MAX 1- TILE-H / 1+ ;
: COLS     ( -- n ) PAGE-W GLASS-W MAX 1- TILE-W / 1+ ;
: WITHIN-IT ( first n all -- first n ) >R OVER + R> MIN SWAP 0 MAX SWAP OVER - 0 MAX ;
: ?TURNED  ( -- ) \ a finger that trembles does not turn it: that takes the height of a tile
  VIEW-Y @ FURTHEST @ -  DOWNWARD @ 0= IF NEGATE THEN
  DUP 0< IF NEGATE TILE-H > IF DOWNWARD @ 0= DOWNWARD ! ELSE EXIT THEN ELSE DROP THEN  VIEW-Y @ FURTHEST ! ;
: LOOK-WHERE ( -- )
  ?TURNED  VIEW-Y @ TILED-H TILE-H ROWS-IN ROWS WITHIN-IT ON-ROWS ! TOP-ROW !
  VIEW-X @ GLASS-W UNSCALED TILE-W ROWS-IN COLS WITHIN-IT ON-COLS ! LEFT-COL !
  #TILES ON-COLS @ 1 MAX / ON-ROWS @ - 0 MAX SPARE-ROWS ! ;
: BESIDE   ( n ahead? -- row ) DOWNWARD @ = IF TOP-ROW @ ON-ROWS @ + + ELSE TOP-ROW @ 1- SWAP - THEN ;
: NTH-ROW  ( i -- row )                      \ in the order of wanting
  DUP ON-ROWS @ < IF TOP-ROW @ + EXIT THEN
  ON-ROWS @ -  DUP 0= OVER 1+ SPARE-ROWS @ < OR IF -1 ELSE DROP 0 0 THEN BESIDE ;
: ALL-WANTED ( xt -- )
  ON-ROWS @ SPARE-ROWS @ + DUP FOR
    DUP R@ - NTH-ROW DUP ROW !  0 ROWS WITHIN IF
      ON-COLS @ FOR LEFT-COL @ R@ + 1- COL ! OVER EXECUTE NEXT THEN NEXT 2DROP ;

\ --- to make them ---
VARIABLE MADE   VARIABLE ALL-MADE            \ in this picture; ever
VARIABLE FPS-TILE-MADE  VARIABLE FPS-DIRECT-MADE
VARIABLE BEGUN  VARIABLE TILE-TIME           \ how long the last one took
VARIABLE PAPER                               \ its first pixel: what is shown where there is no tile yet
VARIABLE HOLES#                              \ places on the glass without one
: ON-GLASS? ( -- f ) ROW @ TOP-ROW @ - ON-ROWS @ U< ;
: STAMP    ( t -- ) NOW @ ON-GLASS? 0= + SWAP .USED ! ;
: KEEP-IT  ( -- ) FIND-TILE ?DUP IF STAMP THEN ;
: PAINT-TILE ( t -- )
  TICKS >R >R  0 R@ .ZOOM !                  \ an error on the way leaves it empty
  0 R@ .IMAGE @ GL-LEVEL ROT ROT  COL @ TILE-W *  ROW @ TILE-H *  PAINT-PAGE
  0 R@ .IMAGE @ GL-LEVEL 2DROP DROP @ PAPER !
  COL @ R@ .COL !  ROW @ R@ .ROW !  PAGE# @ R@ .PAGE !  R@ STAMP  0 R@ .STALE !  ZOOM @ R> .ZOOM !
  ON-GLASS? IF 1 FPS-TILE-MADE ! THEN  1 MADE +!  1 ALL-MADE +!  TICKS R> - TILE-TIME ! ;
: TIME?    ( -- f ) MADE @ DUP 0= SWAP FEW @ <  TICKS BEGUN @ - PATIENCE @ U< AND OR ;
: MAKE-IT  ( -- )
  FIND-TILE  DUP IF DUP .STALE @ 0= IF DROP EXIT THEN  DUP .STALE @ 2 = ON-GLASS? AND IF PAINT-TILE EXIT THEN ELSE DROP FREE-TILE THEN
  DUP IF TIME? IF PAINT-TILE EXIT THEN -1 MORE ! THEN  DROP ;
: ?HOLE    ( -- ) ON-GLASS? IF FIND-TILE 0= IF 1 HOLES# +! THEN THEN ;
VARIABLE TILES-PAGE   VARIABLE TILES-DOC                 \ PAGE# and DOC# of the last picture
: ?RELAID  ( -- ) \ the same page laid out anew, as after a script changed it: its tiles stay on the glass, marked 2,
  PAGE# @ TILES-PAGE @ =  DOC# @ TILES-DOC @ = AND IF EXIT THEN    \ and those there are drawn anew in one picture, so nothing blinks
  DOC# @ TILES-DOC @ = IF #TILES FOR R@ 1- TILE DUP .PAGE @ TILES-PAGE @ = IF PAGE# @ OVER .PAGE !  2 SWAP .STALE ! ELSE DROP THEN NEXT THEN
  PAGE# @ TILES-PAGE !  DOC# @ TILES-DOC ! ;
VARIABLE OVER-ZOOM   VARIABLE OVER-PAGE   VARIABLE OVER-X       \ of what is the picture of all that stays on the glass; 0: none
: REPAINT  ( y h -- )                        \ this strip of the page has changed; the old one is shown meanwhile
  0 OVER-ZOOM !  TILE-H ROWS-IN #TILES FOR
    OVER R@ 1- TILE .ROW @ SWAP - OVER U< IF -1 R@ 1- TILE .STALE ! THEN NEXT 2DROP ;

\ --- to show them: 2 triangles each, in pixels of the glass from its upper left corner ---
VARIABLE CORNER>   VARIABLE INDEX>   VARIABLE CORNER#
VARIABLE BAR-DEEP                              \ how much of the image's height, a float
VARIABLE DEEP0                                 \ and what is above it
VARIABLE X0  VARIABLE Y0  VARIABLE X1  VARIABLE Y1     \ 10000 is a pixel
: CORNER!  ( x y u v -- )
  CORNER> @ 20 + DUP CORNER> !  20 - >R  R@ 10 + !  R@ C + !  GL-FLOAT R@ 4 + !  GL-FLOAT R@ !
  0 R@ 8 + !  0 R@ 14 + !  0 R@ 18 + !  -1 R> 1C + ! ;
CREATE TWO-TRIANGLES 0 , 1 , 2 , 2 , 1 , 3 ,
: RECTANGLE ( image -- ) GL-USE
  X0 @ Y0 @ 0 DEEP0 @ CORNER!  X1 @ Y0 @ 3F800000 DEEP0 @ CORNER!  X0 @ Y1 @ 0 BAR-DEEP @ CORNER!  X1 @ Y1 @ 3F800000 BAR-DEEP @ CORNER!
  6 FOR R@ 1- 4 *  DUP TWO-TRIANGLES + @ CORNER# @ +  SWAP INDEX> @ + ! NEXT
  INDEX> @ 6 GL-BATCH  18 INDEX> +!  4 CORNER# +! ;
40 BUFFER GLASS
: 2/F      ( n -- float ) 40000000 SWAP / GL-FLOAT 6800000 - ;    \ 2 / n
: GLASS!   ( -- ) GLASS 40 ERASE
  GLASS-W 2/F GLASS !  GLASS-H 2/F 80000000 OR GLASS 14 + !
  BF800000 GLASS 30 + !  3F800000 GLASS 34 + !  3F800000 GLASS 3C + ! ;
: ZOOMED   ( n t -- n ) .ZOOM @ DUP ZOOM @ = IF DROP ELSE >R ZOOM @ UM* R> UM/MOD NIP THEN ;
: ACROSS!  ( t -- ) >R  R@ .COL @ TILE-W *  DUP R@ ZOOMED SWAP TILE-W + R> ZOOMED  VIEW-X @ - X1 !  VIEW-X @ - X0 ! ;
: DOWN!    ( t -- ) >R  R@ .ROW @ TILE-H *  DUP R@ ZOOMED SWAP TILE-H + R> ZOOMED  VIEW-Y @ - Y1 !  VIEW-Y @ - Y0 ! ;
: TO-SCALE ( a -- ) DUP @ SCALE @ * SWAP ! ;
: SHOW-TILE ( t -- )
  DUP ACROSS! DUP DOWN!
  X1 @ 1 <  X0 @ GLASS-W UNSCALED < 0= OR  Y1 @ 1 < OR  Y0 @ TILED-H < 0= OR IF DROP EXIT THEN
  X0 TO-SCALE X1 TO-SCALE Y0 TO-SCALE Y1 TO-SCALE  .IMAGE @ RECTANGLE ;
: SHOW-ALL ( fresh? -- )
  #TILES FOR R@ 1- TILE DUP ALIVE? IF 2DUP FRESH? = IF SHOW-TILE ELSE DROP THEN ELSE DROP THEN NEXT DROP ;
VARIABLE BAR-IMAGE   VARIABLE BAR-SEEN
: SHOW-BAR ( -- )
  BAR-H 0= IF EXIT THEN
  BAR# @ BAR-SEEN @ = 0= IF BAR# @ BAR-SEEN !  0 BAR-IMAGE @ GL-LEVEL NIP NIP PAINT-BAR THEN
  0 X0 !  GLASS-W 10 LSHIFT X1 !  GLASS-H 10 LSHIFT Y1 !  GLASS-H BAR-H - 10 LSHIFT Y0 !  
  BAR-H 10 LSHIFT BAR-MOST / GL-FLOAT BAR-DEEP !  BAR-IMAGE @ RECTANGLE ;
\ --- what stays on the glass while the page goes by lies in one more image, one below the other, and goes over the tiles.
\ It may be transparent: painted on white and on black it tells how much ---
800 CONSTANT OVER-H   3C0 CONSTANT HALF        \ its height; so many rows are painted at a time: two such parts fit in the ring, which nobody needs now
VARIABLE OVER-IMAGE                            \ made when the first page wants it, 8.8 MB
CREATE OVER-ROWS 40 8 * ALLOT                  \ for each: the first row in the image, how many
VARIABLE O-Y   VARIABLE O-H   VARIABLE O-ROW   VARIABLE MUCH-INK
: SEE-THROUGH ( on-white on-black -- pixel )
  DUP 8 RSHIFT FF AND ROT 8 RSHIFT FF AND - FF +                                      ( black alpha )
  DUP FF < 0= IF DROP EXIT THEN  DUP 1 < IF 2DROP 0 EXIT THEN  MUCH-INK !
  0 3 FOR 8 LSHIFT OVER R@ 1- 8 * RSHIFT FF AND FF * MUCH-INK @ / FF MIN OR NEXT NIP MUCH-INK @ 18 LSHIFT OR ;
: ON-COLOR ( color a -- )
  2DUP O-H @ GLASS-W * FOR 2DUP ! 4 + NEXT 2DROP  NIP RING-LINE GLASS-W O-H @ VIEW-X @ O-Y @ 'PAINT-TO @ EXECUTE ;
: OVER-PART ( -- ) \ O-H rows
  -1 RING ON-COLOR  FF000000 RING HALF RING-LINE * + ON-COLOR
  0 OVER-IMAGE @ GL-LEVEL NIP NIP  DUP O-ROW @ * ROT + SWAP  0 BEGIN DUP O-H @ < WHILE     ( to line i )
    >R OVER R@ RING-LINE * RING +  GLASS-W FOR                                        ( to from )
      DUP @ OVER HALF RING-LINE * + @ SEE-THROUGH  ROT DUP >R ! R> 4 + SWAP 4 + NEXT 2DROP
    SWAP OVER + SWAP  R> 1+ REPEAT 2DROP DROP
  0 OVER-IMAGE @ GL-LEVEL 2DROP 2DROP ;       \ once more: it may have been fetched half painted, for the frame before
: ALL-OUT  ( -- ) 0 O-ROW !  OVER-ROWS 200 ERASE ;
: PAINT-ONE ( i -- ) \ as far as there is room
  OVER# !  0 R-ZOOM !  BAR# @ 1- R-BAR !
  OVER# @ STUCK-AT SWAP OVER# @ STUCK-BY - O-Y !  OVER-H O-ROW @ - MIN                  ( h )
  OVER# @ 1- 8 * OVER-ROWS +  O-ROW @ OVER !  2DUP 4 + ! DROP
  BEGIN DUP WHILE  DUP HALF MIN O-H !  OVER-PART  O-H @ DUP O-ROW +!  DUP O-Y +! - REPEAT DROP  0 OVER# ! ;
VARIABLE SEEN#   VARIABLE LACK   VARIABLE LEAST   \ rows in use now; the uppermost without all its rows; the lowest that has some
: PAINT-ALL-OVER ( -- ) \ the uppermost first
  0 SEEN# !  0 LACK !  0 LEAST !  #STUCK @ FOR
    R@ STUCK-AT OVER + VIEW-Y @ > SWAP VIEW-Y @ TILED-H + < AND  R@ BURIED? 0= AND IF  R@ 1- 8 * OVER-ROWS + 4 +          ( its rows )
      DUP @ 0= O-ROW @ OVER-H < AND IF R@ PAINT-ONE THEN
      @ DUP SEEN# +!  DUP IF R@ LEAST ! THEN  R@ STUCK-AT NIP < LACK @ 0= AND IF R@ LACK ! THEN THEN NEXT ;
: PAINT-OVER ( -- )
  OVER-IMAGE @ 0= IF GLASS-W OVER-H 1 10 GL-IMAGE OVER-IMAGE ! THEN
  OVER-ZOOM @ ZOOM @ =  OVER-PAGE @ PAGE# @ = AND  OVER-X @ VIEW-X @ =  SCALE @ 10000 = 0= OR AND 0= IF
    ZOOM @ OVER-ZOOM !  PAGE# @ OVER-PAGE !  VIEW-X @ OVER-X !  ALL-OUT THEN
  PAINT-ALL-OVER  LACK @ IF  LACK @ LEAST @ >  SEEN# @ O-ROW @ < OR IF ALL-OUT PAINT-ALL-OVER THEN THEN ;
: ROW-DEEP ( row -- float ) 10 LSHIFT OVER-H / GL-FLOAT ;
: SHOW-OVER ( -- )
  #STUCK @ 0= IF EXIT THEN  PAINT-OVER  1 GL-BLEND
  0 BEGIN DUP #STUCK @ < WHILE  DUP 8 * OVER-ROWS + >R  1+
    R@ 4 + @ OVER BURIED? 0= AND IF
      DUP STUCK-AT DROP VIEW-Y @ - DUP Y0 ! R@ 4 + @ + Y1 !  OVER-X @ VIEW-X @ - DUP X0 ! GLASS-W + X1 !
      X0 TO-SCALE X1 TO-SCALE Y0 TO-SCALE Y1 TO-SCALE
      R@ @ DUP ROW-DEEP DEEP0 !  R@ 4 + @ + ROW-DEEP BAR-DEEP !  OVER-IMAGE @ RECTANGLE THEN  R> DROP REPEAT DROP
  0 DEEP0 !  0 GL-BLEND ;
: BACKWARDS ( rgb -- bgr ) DUP FF AND 10 LSHIFT OVER FF00 AND OR SWAP 10 RSHIFT FF AND OR ;
: NO-MORE-TILES ;  VARIABLE 'ON-TILES   ' NO-MORE-TILES 'ON-TILES !     \ ( -- ) drawn over the tiles, under what sticks: gltiles.fth
VARIABLE ON-TILES#   0 ON-TILES# !          \ at most so many RECTANGLEs of it
: SHOW-TILES ( -- )                          \ for VIEWER: the page at VIEW-X VIEW-Y and SCALE
  ?STAYS ?RELAID  2 NOW +!  0 MORE !  0 MADE !  0 FPS-TILE-MADE !  0 FPS-DIRECT-MADE !  0 HOLES# !  TICKS BEGUN !
  VIEW-Y @ EYE-Y !  TILED-H EYE-H !  LOOK-WHERE  ['] KEEP-IT ALL-WANTED  ['] MAKE-IT ALL-WANTED  ['] ?HOLE ALL-WANTED
  3F800000 BAR-DEEP !  PAPER @ BACKWARDS GL-CLEAR  GL-SHADED GLASS GL-PLACE
  #TILES 1+ #STUCK @ + ON-TILES# @ + DUP 80 * GL-FRESH DUP CORNER> ! GL-MESH  18 * GL-FRESH INDEX> !  0 CORNER# !
  HOLES# @ IF 0 SHOW-ALL THEN                \ those of the zoom before are better than nothing
  -1 SHOW-ALL  'ON-TILES @ EXECUTE  SHOW-OVER  SHOW-BAR
  GL-SHOWN 0= IF S" The GPU hangs" ERROR THEN  FPS-TILE-MADE @ FPS-DIRECT-MADE @ OR FPS-PRESENT ;
: POOL     ( -- )                            \ GPU-OPEN has given back all images
  -1 PAPER !  0 NOW !  -1 TILES-DOC !  0 OVER-IMAGE !  0 OVER-ZOOM !  0 FURTHEST !  -1 DOWNWARD !  GLASS!
  #TILES FOR TILE-W TILE-H 1 10 GL-IMAGE  R@ 1- TILE  DUP 20 ERASE  -1 OVER .USED !  .IMAGE ! NEXT
  GLASS-W BAR-MOST 1 30 GL-IMAGE BAR-IMAGE !  BAR# @ 1- BAR-SEEN ! ;
NATIVE-OFF
: BY-TILES ( -- ) ['] REPAINT 'REDRAW !  ['] SHOW-TILES VIEWER ;
: BROWSE-GPU ( -- )
  GL-OPEN 0= IF ." The GPU does not start" CR EXIT THEN  POOL  ['] BY-TILES GL-OWN ;
