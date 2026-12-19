\ bsp.fth: levels, and the boxes of ammunition, which are small ones. The parts of the file
\ are used where they are in the PAK; made from them are the textures' images, a vertex
\ for each corner of a face, and one large lightmap for all faces.
HEX
\ --- the parts of the file in use, and what was made of it ---
44 TABLE LUMPS                           \ addresses of 0F parts; the surfaces; the file
: LUMP     ( n "name" -- ) 4 * LUMPS + HEADER COMPILE LIT , COMPILE @ COMPILE EXIT ;
0 LUMP ENTITIES   1 LUMP PLANES     2 LUMP TEXTURES   3 LUMP VERTEXES   4 LUMP VISDATA
5 LUMP NODES      6 LUMP TEXINFO    7 LUMP FACES      8 LUMP LIGHTDATA  9 LUMP CLIPNODES
A LUMP LEAFS      B LUMP MARKS      C LUMP EDGE-LIST      D LUMP SURFEDGES  E LUMP SUBMODELS
F LUMP SURFS     10 LUMP BSP
: LUMP#    ( n size -- count ) SWAP 8 * 8 + BSP + @ SWAP U/MOD NIP ;
: >BSP     ( parts -- ) LUMPS 44 COPIED ;  \ use this one

0 CELL: T.IMAGE CELL: T.W CELL: T.H      \ in pixels
  CELL: T.KIND                           \ 0 a wall, 1 sky, 2 water, slime, lava or a teleporter
  CELL: T.CHAIN CELL: T.COUNT            \ its faces in this picture, and their indices
CONSTANT /TEXTURE
0 CELL: S.SEEN                           \ the number of the last picture that had it
  CELL: S.CHAIN                          \ the next with this texture
  CELL: S.TEXTURE CELL: S.PLANE CELL: S.BACK   \ back: it looks the other way than its plane
  CELL: S.FIRST CELL: S.CORNERS          \ in WORLD-MESH
  CELL: S.INFO                           \ texinfo: 2 times x y z offset, texture, flags
  2 CELLS: S.MIN  2 CELLS: S.SIZE        \ where the lightmap starts, in pixels of the texture; its size
  CELL: S.PLACE                          \ in the atlas, x + y * 400
  CELL: S.STYLES CELL: S.LIGHT           \ 4 bytes; their samples in the file, or 0
  CELL: S.GLOW                           \ the light it was drawn with
CONSTANT /SURF

\ --- textures ---
VARIABLE TEXTURE-LIST   VARIABLE #TEXTURES
: KIND-OF     ( name -- n ) DUP C@ 2A = IF DROP 2 ELSE S" sky" ROT SWAP SAME? 1 AND THEN ;
: MIPTEX   ( a texture -- ) \ a: name, width and height, where 4 sizes of it are
  OVER KIND-OF OVER T.KIND !  OVER 10 + @ OVER T.W !  OVER 14 + @ OVER T.H !
  DUP T.W @ OVER T.H @ 4 0 IMAGE DUP 0= IF S" arena full" FATAL THEN OVER T.IMAGE !
  4 FOR OVER DUP R@ 1- 4 * 18 + + @ +  SOLID R@ 1-  3 PICK T.IMAGE @ INKED NEXT 2DROP ;
: LOAD-TEXTURES
  TEXTURES @ DUP #TEXTURES ! DUP /TEXTURE * GRAB TEXTURE-LIST !
  FOR R@ 4 * TEXTURES + @ DUP -1 = IF DROP ELSE
    TEXTURES + R@ 1- /TEXTURE * TEXTURE-LIST @ + MIPTEX THEN NEXT ;

\ --- the lightmap: one of 400 x 400 bytes. Faces of the same height share a row ---
VARIABLE ATLAS                           \ the image
VARIABLE ATLAS-AT   VARIABLE ATLAS-LINE  \ where it is, bytes a line
VARIABLE ATLAS-Y                         \ free from here down
200 TABLE SHELVES                        \ for each height x and y in its last row
: ATLAS-INIT
  400 400 1 11 IMAGE DUP ATLAS !  0 SWAP LEVEL ATLAS-LINE ! 2DROP ATLAS-AT !  ;
: ATLAS-CLEAR 0 ATLAS-Y !  40 FOR 400 R@ 1- 8 * SHELVES + ! NEXT ;
: RESERVE  ( w h -- place )
  DUP 8 * SHELVES + >R                   ( w h ; shelf )
  OVER R@ @ + 400 > IF 0 R@ ! ATLAS-Y @ R@ 4 + !  DUP ATLAS-Y +!
    ATLAS-Y @ 400 > IF S" lightmap full" FATAL THEN THEN
  DROP R@ @ DUP ROT + R@ !  R> 4 + @ A LSHIFT + ;

\ --- light: samples are 1 for each 10 pixels of the texture, up to 4 layers ---
\ ( samples cells n scale -- ) adds samples * scale: mov w3,w22; ldp w2,w1,[x23],#8;
\ ldp w0,w22,[x23],#8; add x0,x20,x0; add x1,x20,x1; 1: ldrb w4,[x0],#1; ldr w5,[x1];
\ madd w5,w4,w3,w5; str w5,[x1],#4; subs w2,w2,#1; b.ne 1b
CODE LIGHTEN
  2A1603E3 28C106E2 28C15AE0 8B000280 8B010281 38401404 B9400025 1B031485 B8004425 71000442
  54FFFF61 ;
\ ( cells to w h line -- ) a 100th of each, FF at most, as bytes: mov w4,w22; ldp w3,w2,[x23],#8;
\ ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1; 1: mov w5,w2; mov x6,x1; 2:
\ ldr w7,[x0],#4; lsr w7,w7,#8; cmp w7,#FF; csinv w7,w7,wzr,ls; strb w7,[x6],#1; subs w5,w5,#1;
\ b.ne 2b; add x1,x1,x4; subs w3,w3,#1; b.ne 1b
CODE LIGHT!
  2A1603E4 28C10AE3 28C102E1 B84046F6 8B000280 8B010281 2A0203E5 AA0103E6 B8404407 53087CE7
  7103FCFF 5A9F90E7 380014C7 710004A5 54FFFF41 8B040021 71000463 54FFFEA1 ;
400 TABLE GLOW                           \ how bright each style is now: 108 is normal
: STEADY   100 FOR 108 R@ 1- 4 * GLOW + ! NEXT ;   STEADY
1200 TABLE GLEAM                         \ the light of one face being made, up to 21 x 21
: GLOW-OF  ( surf -- n ) \ changes when one of its styles does
  S.STYLES @ 0 4 FOR 8 LSHIFT OVER FF AND DUP FF = IF DROP ELSE 4 * GLOW + @ + THEN
    SWAP 8 RSHIFT SWAP NEXT NIP ;
: RELIGHT  ( surf -- )
  DUP GLOW-OF OVER S.GLOW !
  DUP S.SIZE @ OVER S.SIZE 4 + @ * >R  GLEAM R@ 4 * 0 FILL
  DUP S.LIGHT @ ?DUP IF  OVER S.STYLES   ( surf samples styles ; n )
    BEGIN DUP C@ FF = 0=  OVER 4 PICK S.STYLES 4 + U< AND WHILE
      OVER GLEAM R@ 3 PICK C@ 4 * GLOW + @ LIGHTEN  1+ SWAP R@ + SWAP
    REPEAT 2DROP THEN R> DROP
  GLEAM OVER S.PLACE @ DUP A RSHIFT ATLAS-LINE @ * SWAP 3FF AND + ATLAS-AT @ +
  2 PICK S.SIZE @ 3 PICK S.SIZE 4 + @ ATLAS-LINE @ LIGHT! DROP ;

\ --- vertices, as gpu.fth wants them ---
\ ( x y z u v s t color a -- a' ) the next place: add x0,x20,x22; ldp w8,w7,[x23],#8;
\ ldp w6,w5,[x23],#8; ldp w4,w3,[x23],#8; ldp w2,w1,[x23],#8; stp w1,w2,[x0]; stp w3,w4,[x0,#8];
\ stp w5,w6,[x0,#10]; stp w7,w8,[x0,#18]; add w22,w22,#20
CODE VERTEX!
  8B160280 28C11EE8 28C116E6 28C10EE4 28C106E2 29000801 29011003 29021805 29032007 110082D6 ;
\ ( first n to -- to' ) the indices of a polygon: first, first + i, first + i + 1:
\ ldp w1,w0,[x23],#8; add x2,x20,x22; sub w1,w1,#2; add w3,w1,w1,lsl #1; add w22,w22,w3,lsl #2;
\ add w3,w0,#1; 1: stp w0,w3,[x2],#8; add w3,w3,#1; str w3,[x2],#4; subs w1,w1,#1; b.gt 1b
CODE FAN
  28C102E1 8B160282 51000821 0B010423 0B030AD6 11000403 28810C40 11000463 B8004443 71000421
  54FFFF8C ;
\ --- faces: plane and side, first edge, number of edges, texinfo, styles, light ---
VARIABLE WORLD-MESH                      \ the vertices of all files
VARIABLE MESH>   VARIABLE VERTEX#        \ the next one, and its number
: MESH-INIT 140000 ROOM-FOR DUP 0= IF S" arena full" FATAL THEN DUP WORLD-MESH ! MESH> ! 0 VERTEX# ! ;
VARIABLE THE-FACE   VARIABLE THE-SURF
: FACE-CORNER ( i -- vertex ) \ a negative edge goes from its second end to the first
  THE-FACE @ 4 + @ + 4 * SURFEDGES + @  DUP 0< IF NEGATE 4 * 2 + ELSE 4 * THEN
  EDGE-LIST + W@ C * VERTEXES + ;
: ALONG    ( vertex axis -- f ) \ 0 s or 1 t: place in the texture, in pixels
  10 * THE-SURF @ S.INFO @ +  2DUP V. SWAP C + @ F+ NIP ;
VARIABLE LOWEST   VARIABLE HIGHEST
: EXTENT   ( axis -- )
  F# 999999 DUP LOWEST ! FNEGATE HIGHEST !
  THE-SURF @ S.CORNERS @ FOR
    R@ 1- FACE-CORNER OVER ALONG DUP LOWEST @ FMIN LOWEST ! HIGHEST @ FMAX HIGHEST ! NEXT
  4 * THE-SURF @ S.MIN +  LOWEST @ F# 16 F/ FLOOR  HIGHEST @ F# 16 F/ CEIL OVER - 1+  ( a first n )
  2 PICK 8 + !  10 * SWAP ! ;
: IN-TEXTURE ( vertex axis -- f ) \ 1.0 is all of it; water repeats every 40 pixels
  DUP >R ALONG  THE-SURF @ S.TEXTURE @ DUP T.KIND @ IF DROP 40 ELSE R@ 4 * + T.W @ THEN S>F F/ R> DROP ;
: IN-ATLAS ( vertex axis -- f )
  DUP >R ALONG  THE-SURF @ S.MIN R@ 4 * + @ S>F F-
  THE-SURF @ S.PLACE @ R> IF A RSHIFT ELSE 3FF AND THEN 10 * 8 + S>F F+  F# 16384 F/ ;
: ALL-CORNERS ( -- )
  THE-SURF @ S.CORNERS @ 0 BEGIN 2DUP > WHILE
    DUP FACE-CORNER >R  R@ V@  R@ 0 IN-TEXTURE R@ 1 IN-TEXTURE
    R@ 0 IN-ATLAS R> 1 IN-ATLAS  -1 MESH> @ VERTEX! MESH> !  1 VERTEX# +!
  1+ REPEAT 2DROP ;
: A-FACE   ( face surf -- )
  THE-SURF ! DUP THE-FACE !
  DUP SW@ 14 * PLANES + THE-SURF @ S.PLANE !  DUP 2 + SW@ THE-SURF @ S.BACK !
  DUP 8 + SW@ THE-SURF @ S.CORNERS !  VERTEX# @ THE-SURF @ S.FIRST !
  DUP A + SW@ 28 * TEXINFO + DUP THE-SURF @ S.INFO !  20 + @ /TEXTURE * TEXTURE-LIST @ + THE-SURF @ S.TEXTURE !
  DUP C + @ THE-SURF @ S.STYLES !  10 + @ DUP -1 = IF DROP ELSE LIGHTDATA + THE-SURF @ S.LIGHT ! THEN
  THE-SURF @ S.TEXTURE @ T.KIND @ 0= IF
    0 EXTENT 1 EXTENT  THE-SURF @ S.SIZE @ THE-SURF @ S.SIZE 4 + @ RESERVE THE-SURF @ S.PLACE !  THE-SURF @ RELIGHT THEN
  ALL-CORNERS ;
: #FACES   ( -- n ) 7 14 LUMP# ;
: LOAD-FACES
  #FACES /SURF * GRAB LUMPS 3C + !
  0 BEGIN DUP #FACES < WHILE DUP 14 * FACES + OVER /SURF * SURFS + A-FACE 1+ REPEAT DROP ;

: LOAD-BSP ( a -- parts ) \ a file in the PAK
  DUP @ 1D = 0= IF S" not a level" FATAL THEN
  DUP LUMPS 40 + !  F FOR DUP R@ 1- 8 * 4 + + @ OVER + R@ 1- 4 * LUMPS + ! NEXT DROP
  LOAD-TEXTURES LOAD-FACES
  44 GRAB LUMPS OVER 44 COPIED ;

\ --- where a point is ---
: LEAF-AT  ( point node -- leaf ) \ its address; nodes: plane, 2 children (-1 - n: leaf n) ..
  BEGIN 18 * NODES + 2DUP @ 14 * PLANES + ABOVE F0< 2 AND + 4 + SW@ DUP 0< UNTIL
  NIP -1 XOR 1C * LEAFS + ;
