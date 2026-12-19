\ wad.fth: lumps of the WAD, and the textures put together from patches.
HEX

\ --- names: 8 letters in capitals, filled up with zeros ---
CREATE NAME 8 ALLOT
: >NAME    ( a u -- ) \ a zero ends it, as in the WAD
  NAME 8 0 FILL  8 MIN 0 BEGIN 2DUP > WHILE              ( a u i )
    >R OVER R@ + C@ DUP 0= IF R> 2DROP 2DROP EXIT THEN
    UPC NAME R@ + C!  R> 1+
  REPEAT 2DROP DROP ;
: NAMED?   ( a -- f ) DUP @ NAME @ = IF 4 + @ NAME 4 + @ = ELSE DROP 0 THEN ;

: LUMPS    ( -- n ) WAD 4 + @ ;
: ENTRY    ( n -- a ) 10 * WAD 8 + @ + WAD + ;       \ offset, size, name
: LUMP     ( n -- a size ) ENTRY DUP @ WAD + SWAP 4 + @ ;
: FIND-LUMP ( -- n | -1 ) \ the one called NAME, the last if there are more
  LUMPS BEGIN 1- DUP 0< IF EXIT THEN DUP ENTRY 8 + NAMED? UNTIL ;
: LUMP#    ( a u -- n | -1 ) >NAME FIND-LUMP ;
: LUMP:    ( "lump" "name" -- ) \ a constant with its number
  PARSE-NAME LUMP# CONSTANT ;
: MUST     ( n -- n ) DUP 0< IF S" not in the WAD: " TYPE NAME 8 ERROR-HOOK THEN ;

\ --- flats: 40 x 40 bytes each, by rows. Their numbers count from F_START on ---
LUMP: F_START FLATS                      \ lump number
100 4 * TABLE FLAT-NOW                   \ which flat to show for each
: FLAT#    ( a u -- n ) LUMP# MUST FLATS - ;
: >FLAT    ( n -- a ) 4 * FLAT-NOW + @ FLATS + LUMP DROP ;

\ --- textures ---
\ Each is put together once: 80 bytes for every column, also if it is less high.
\ A patch column is a run of posts: start, length, a byte, the pixels, a byte; FF ends it
0 FIELD X.DEF                            \ name, width, height and patches in the WAD
  FIELD X.MASK FIELD X.HEIGHT            \ of column numbers; fixed point
  FIELD X.PIXELS FIELD X.POSTS           \ posts: where each column is in the WAD
CONSTANT /TEXTURE
400 4 * TABLE TEXTURE-NOW                \ which texture to show for each
VARIABLE #TEXTURES  VARIABLE TEXTURES
: >TEXTURE ( n -- a ) /TEXTURE * TEXTURES @ + ;
: TEXTURE# ( a u -- n | -1 )
  OVER C@ 2D = IF 2DROP 0 EXIT THEN
  >NAME 0 BEGIN DUP #TEXTURES @ < WHILE DUP >TEXTURE @ NAMED? IF EXIT THEN 1+ REPEAT DROP -1 ;

: POST?    ( post -- post f ) DUP C@ FF = 0= ;
: NEXT-POST ( post -- post' ) DUP 1+ C@ + 4 + ;
: CUT      ( post y height -- from y' n ) \ what is inside 0..height of a post in a patch at y
  >R OVER C@ +  SWAP 2DUP 1+ C@ + R> MIN >R              ( y' post ; end )
  3 + OVER 0 MIN -  SWAP 0 MAX  R> OVER - ;
VARIABLE TEX  VARIABLE AT-Y              \ texture being made; the patch's top in it
VARIABLE TALL  VARIABLE TO               \ its height in pixels; the column's first pixel
: POST>TEXTURE ( post -- ) \ above the top the original cuts off the end, not the start:
  DUP AT-Y @ TALL @ CUT >R  NIP SWAP 3 + SWAP  TO @ + R> COPY ;    \ TEKWALL1 counts on it
400 TABLE COVER                          \ how many patches there are in each column
: COLUMN>TEXTURE ( posts column -- )
  DUP COVER + DUP C@ 1+ SWAP C!
  DUP 80 * TEX @ X.PIXELS @ + TO !  4 * TEX @ X.POSTS @ + OVER SWAP !
  BEGIN POST? WHILE DUP POST>TEXTURE NEXT-POST REPEAT DROP ;
: PATCH-COLUMN ( column patch -- posts ) DUP ROT 4 * + 8 + @ + ;
: PATCH>TEXTURE ( x patch -- )
  0 BEGIN 2DUP SWAP W@ < WHILE           ( x patch column )
    >R OVER R@ + DUP TEX @ X.DEF @ C + W@ U< IF OVER R@ SWAP PATCH-COLUMN SWAP COLUMN>TEXTURE ELSE DROP THEN
  R> 1+ REPEAT 2DROP DROP ;
: FINISH   ( column -- ) \ repeat it down to 80 if it is short. With only one patch it
  \ starts at the top, wherever the patch should be: the sky counts on this
  DUP COVER + C@ 1 = IF 0 AT-Y ! DUP 4 * TEX @ X.POSTS @ + @ OVER COLUMN>TEXTURE THEN
  80 * TEX @ X.PIXELS @ +  DUP TALL @ +  80 TALL @ - COPY ;
VARIABLE PNAMES
: MAKE-TEXTURE ( definition texture -- )
  COVER 400 0 FILL  TEX !  DUP TEX @ X.DEF !
  DUP C + W@  DUP 80 * ALLOC TEX @ X.PIXELS !  DUP 4 * ALLOC TEX @ X.POSTS !
  1 BEGIN 2* 2DUP < UNTIL 2 S/ 1- TEX @ X.MASK ! DROP          \ a power of 2 that fits, less 1
  DUP E + W@ DUP TALL !  10 LSHIFT TEX @ X.HEIGHT !
  DUP 16 + OVER 14 + W@ FOR              ( definition patches )
    DUP 2 + SW@ AT-Y !  DUP SW@ OVER 4 + W@ 8 * PNAMES @ + 8 LUMP# MUST LUMP DROP PATCH>TEXTURE
  A + NEXT DROP
  C + W@ FOR R@ 1- FINISH NEXT ;
: WAD-INIT
  100 FOR R@ 1- DUP 4 * FLAT-NOW + ! NEXT
  400 FOR R@ 1- DUP 4 * TEXTURE-NOW + ! NEXT
  S" PNAMES" LUMP# LUMP DROP 4 + PNAMES !
  S" TEXTURE1" LUMP# LUMP DROP  DUP @ DUP #TEXTURES !  DUP /TEXTURE * ALLOC TEXTURES !
  FOR DUP R@ 4 * + @ OVER +  R@ 1- >TEXTURE MAKE-TEXTURE NEXT DROP ;
\ A column of pixels. Numbers of columns wrap around
: TEXTURE-COLUMN ( column texture -- a ) >TEXTURE DUP X.MASK @ ROT AND 80 * SWAP X.PIXELS @ + ;
