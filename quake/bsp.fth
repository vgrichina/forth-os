\ bsp.fth: levels, and the boxes of ammunition, which are small ones. The parts of the file
\ are used where they are in the PAK; made from them are the textures' images, a vertex
\ for each corner of a face, and one large lightmap for all faces.
HEX
\ --- the parts of the file in use, and what was made of it ---
50 TABLE LUMPS                           \ addresses of 0F parts; then what was made of them
: LUMP     ( n "name" -- ) 4 * LUMPS + HEADER COMPILE LIT , COMPILE @ COMPILE EXIT ;
0 LUMP ENTITIES   1 LUMP PLANES     2 LUMP TEXTURES   3 LUMP VERTEXES   4 LUMP VISDATA
5 LUMP NODES      6 LUMP TEXINFO    7 LUMP FACES      8 LUMP LIGHTDATA  9 LUMP CLIPNODES
A LUMP LEAFS      B LUMP MARKS      C LUMP EDGE-LIST      D LUMP SURFEDGES  E LUMP SUBMODELS
F LUMP SURFS     10 LUMP BSP        11 LUMP TEXTURE-LIST              12 LUMP #TEXTURES  13 LUMP HULL0
: LUMP#    ( n size -- count ) SWAP 8 * 8 + BSP + @ SWAP U/MOD NIP ;
: >BSP     ( parts -- ) LUMPS 50 COPIED ;  \ use this one

0 CELL: T.IMAGE CELL: T.W CELL: T.H      \ in pixels
  CELL: T.KIND                           \ 0 a wall, 1 sky, 2 water, slime, lava or a teleporter
  CELL: T.FROM                           \ in the PAK
  CELL: T.MAIN CELL: T.ALT               \ other pictures that take turns: how many, then textures; or 0
  CELL: T.WARPED                         \ the last picture that moved the water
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
: KIND-OF     ( name -- n ) DUP C@ 2A = IF DROP 2 ELSE S" sky" ROT SWAP SAME? 1 AND THEN ;
: NEW-IMAGE ( w h levels kind -- image ) IMAGE DUP 0= IF S" arena full" FATAL THEN ;
200000 CONSTANT SCRATCH                  \ 200000 bytes for a moment
VARIABLE SKY-BACK   VARIABLE SKY-FRONT   \ images, the second with holes
: HALF-SKY ( from colors image -- ) \ the sky is 2 pictures of 80 x 80, side by side
  >R SWAP 80 FOR DUP R@ 1- 100 * +  SCRATCH R@ 1- 80 * + 80 COPIED NEXT DROP
  SCRATCH SWAP 0 R> INKED ;
: SKY!     ( pixels -- )
  80 80 1 0 NEW-IMAGE SKY-BACK !  80 80 1 0 NEW-IMAGE SKY-FRONT !
  DUP 80 + SOLID SKY-BACK @ HALF-SKY
  SOLID @ SWAP DUP 80 + C@ 4 * SOLID + @ FFFFFF AND SOLID !      \ 0 is clear, with a color like the back's
  SOLID SKY-FRONT @ HALF-SKY  SOLID ! ;
: MIPTEX   ( a texture -- ) \ a: name, width and height, where 4 sizes of it are
  2DUP T.FROM !  OVER KIND-OF OVER T.KIND !  OVER 10 + @ OVER T.W !  OVER 14 + @ OVER T.H !
  DUP T.KIND @ 1 = IF DROP DUP 18 + @ + SKY! EXIT THEN
  DUP T.KIND @ IF 80 80 1 0 NEW-IMAGE SWAP T.IMAGE ! DROP EXIT THEN      \ see WARP
  DUP T.W @ OVER T.H @ 4 0 NEW-IMAGE OVER T.IMAGE !
  4 FOR OVER DUP R@ 1- 4 * 18 + + @ +  SOLID R@ 1-  3 PICK T.IMAGE @ INKED NEXT 2DROP ;
\ Those with names like +0light take turns with +1light .. +9light, or as long as their entity
\ has another frame, +alight .. +jlight
: SAME-Z?  ( a a' -- f ) \ texts that end with 0
  BEGIN OVER C@ OVER C@ = WHILE OVER C@ 0= IF 2DROP -1 EXIT THEN 1+ SWAP 1+ REPEAT 2DROP 0 ;
: NAMED    ( name -- texture | 0 )
  #TEXTURES FOR R@ 1- /TEXTURE * TEXTURE-LIST +  DUP T.FROM @ ?DUP IF
    2 PICK SAME-Z? IF NIP R> DROP EXIT THEN THEN DROP NEXT DROP 0 ;
: TURN#    ( name char -- list | 0 ) \ how many and which, from the char on
  SWAP SCRATCH 10 COPIED  2C GRAB        ( char list )
  BEGIN OVER SCRATCH 1+ C!  SCRATCH NAMED ?DUP WHILE
    OVER @ 1+ 2 PICK !  OVER DUP @ 4 * + !  SWAP 1+ SWAP REPEAT
  NIP DUP @ 0= IF DROP 0 THEN ;
: TURNS!   ( texture -- )
  DUP T.FROM @ ?DUP IF DUP C@ 2B = IF
    2DUP 30 TURN# SWAP T.MAIN !  61 TURN# OVER T.ALT ! ELSE DROP THEN THEN DROP ;
: LOAD-TEXTURES
  TEXTURES @ DUP LUMPS 48 + ! DUP /TEXTURE * GRAB LUMPS 44 + !
  FOR R@ 4 * TEXTURES + @ DUP -1 = IF DROP ELSE
    TEXTURES + R@ 1- /TEXTURE * TEXTURE-LIST + MIPTEX THEN NEXT
  #TEXTURES FOR R@ 1- /TEXTURE * TEXTURE-LIST + TURNS! NEXT ;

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
  S.STYLES @ 0 4 FOR A LSHIFT OVER FF AND DUP FF = IF DROP ELSE 4 * GLOW + @ + THEN
    SWAP 8 RSHIFT SWAP NEXT NIP ;
\ Lights that move. One at distance d from a face's plane makes a spot there of radius - d
20 CONSTANT #LIGHTS
0 3 CELLS: L.AT CELL: L.RADIUS CELL: L.DIES CELL: L.DECAY CELL: L.LEAST CELL: L.KEY CONSTANT /LIGHT
#LIGHTS /LIGHT * TABLE LIGHT-LIST
#LIGHTS 4 * TABLE LIT-BY   VARIABLE #LIT \ those that shine now, see LIGHTS-NOW
VECTOR SHIFTED                           \ where the level or the door is that is being drawn
VECTOR FROM-HERE                         \ a light's place as the door sees it
\ ( s t strength least cells w h -- ) adds strength - distance, where that is more than least;
\ distance = long + short / 2: mov w7,w22; ldp w6,w5,[x23],#8; ldp w4,w3,[x23],#8;
\ ldp w2,w1,[x23],#8; ldr w22,[x23],#4; add x5,x20,x5; 1: mov w8,w1; mov w9,w6; cmp w2,#0;
\ cneg w10,w2,lt; 2: cmp w8,#0; cneg w11,w8,lt; cmp w10,w11; csel w12,w10,w11,gt;
\ csel w13,w11,w10,gt; add w12,w12,w13,lsr #1; sub w12,w3,w12; ldr w13,[x5]; cmp w12,w4;
\ add w14,w13,w12,lsl #8; csel w13,w14,w13,gt; str w13,[x5],#4; sub w8,w8,#10; subs w9,w9,#1;
\ b.ne 2b; sub w2,w2,#10; subs w7,w7,#1; b.ne 1b
CODE SPOTTED
  2A1603E7 28C116E6 28C10EE4 28C106E2 B84046F6 8B050285 2A0103E8 2A0603E9 7100005F 5A82A44A
  7100011F 5A88A50B 6B0B015F 1A8BC14C 1A8AC16D 0B4D058C 4B0C006C B94000AD 6B04019F 0B0C21AE
  1A8DC1CD B80044AD 51004108 71000529 54FFFE41 51004042 710004E7 54FFFD61 ;
: REACH    ( light surf -- f ) \ how much is left of its radius at the plane
  OVER L.AT SHIFTED FROM-HERE V-  FROM-HERE SWAP S.PLANE @ ABOVE FABS  SWAP L.RADIUS @ SWAP F- ;
: AXIS-AT  ( point surf axis -- f ) \ 0 s or 1 t: its place in the texture, in pixels
  10 * SWAP S.INFO @ +  2DUP V. SWAP C + @ F+ NIP ;
8 TABLE SPOT-ST   VARIABLE SPOT-LEAST
: SPOT!    ( light surf -- )
  2DUP REACH F>S >R                      \ FROM-HERE has the light; now onto the plane
  OVER L.LEAST @ F>S SPOT-LEAST !  DUP S.PLANE @ FROM-HERE OVER ABOVE FNEGATE FROM-HERE FROM-HERE V*+
  2 FOR FROM-HERE OVER R@ 1- AXIS-AT F>S  OVER S.MIN R@ 1- 4 * + @ -  R@ 1- 4 * SPOT-ST + ! NEXT
  SPOT-ST @ SPOT-ST 4 + @  R> SPOT-LEAST @  GLEAM 5 PICK S.SIZE DUP @ SWAP 4 + @ SPOTTED  2DROP ;
: SPOTS    ( surf -- ) #LIT @ FOR
  R@ 1- 4 * LIT-BY + @ 2DUP SWAP REACH F0< IF DROP ELSE OVER SPOT! THEN NEXT DROP ;
: SPOTTED? ( surf -- f ) \ does a light reach it?
  #LIT @ FOR R@ 1- 4 * LIT-BY + @ OVER REACH F0< 0= IF R> 2DROP -1 EXIT THEN NEXT DROP 0 ;
: RELIGHT  ( surf -- )
  DUP GLOW-OF OVER S.GLOW !
  DUP S.SIZE @ OVER S.SIZE 4 + @ * >R  GLEAM R@ 4 * 0 FILL
  DUP S.LIGHT @ ?DUP IF  OVER S.STYLES   ( surf samples styles ; n )
    BEGIN DUP C@ FF = 0=  OVER 4 PICK S.STYLES 4 + U< AND WHILE
      OVER GLEAM R@ 3 PICK C@ 4 * GLOW + @ LIGHTEN  1+ SWAP R@ + SWAP
    REPEAT 2DROP THEN R> DROP
  #LIT @ IF DUP SPOTTED? IF DUP SPOTS  -1 OVER S.GLOW ! THEN THEN    \ again in the next picture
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
  THE-SURF @ SWAP AXIS-AT ;
VARIABLE LOWEST   VARIABLE HIGHEST
: EXTENT   ( axis -- )
  F# 999999 DUP LOWEST ! FNEGATE HIGHEST !
  THE-SURF @ S.CORNERS @ FOR
    R@ 1- FACE-CORNER OVER ALONG DUP LOWEST @ FMIN LOWEST ! HIGHEST @ FMAX HIGHEST ! NEXT
  4 * THE-SURF @ S.MIN +  LOWEST @ F# 16 F/ FLOOR  HIGHEST @ F# 16 F/ CEIL OVER - 1+  ( a first n )
  2 PICK 8 + !  10 * SWAP ! ;
: IN-TEXTURE ( vertex axis -- f ) \ 1.0 is all of it; the water that WARP makes is 80 wide
  DUP >R ALONG  THE-SURF @ S.TEXTURE @ DUP T.KIND @ IF DROP 80 ELSE R@ 4 * + T.W @ THEN S>F F/ R> DROP ;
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
  DUP A + SW@ 28 * TEXINFO + DUP THE-SURF @ S.INFO !  20 + @ /TEXTURE * TEXTURE-LIST +
  THE-SURF @ S.TEXTURE !
  DUP C + @ THE-SURF @ S.STYLES !  10 + @ DUP -1 = IF DROP ELSE LIGHTDATA + THE-SURF @ S.LIGHT ! THEN
  THE-SURF @ S.TEXTURE @ T.KIND @ 0= IF
    0 EXTENT 1 EXTENT  THE-SURF @ S.SIZE @ THE-SURF @ S.SIZE 4 + @ RESERVE THE-SURF @ S.PLACE !  THE-SURF @ RELIGHT THEN
  ALL-CORNERS ;
: #FACES   ( -- n ) 7 14 LUMP# ;
: LOAD-FACES
  #FACES /SURF * GRAB LUMPS 3C + !
  0 BEGIN DUP #FACES < WHILE DUP 14 * FACES + OVER /SURF * SURFS + A-FACE 1+ REPEAT DROP ;

\ What a point can hit are clipnodes: a plane, 2 children of 2 bytes, negative if it ends there:
\ -1 air, -2 a wall, -3 water .. The file has them for 2 sizes of boxes; for points they are the nodes
: HULL0!   ( -- )
  5 18 LUMP# DUP 8 * GRAB DUP LUMPS 4C + !  NODES ROT FOR            ( to node )
    2DUP @ SWAP !  2 FOR R@ 2* 2DUP + 2 + SW@ DUP 0< IF -1 XOR 1C * LEAFS + @ THEN
      3 PICK 2 PICK + 2 + W! DROP NEXT
    18 + SWAP 8 + SWAP NEXT 2DROP ;
: LOAD-BSP ( a -- parts ) \ a file in the PAK
  DUP @ 1D = 0= IF S" not a level" FATAL THEN
  DUP LUMPS 40 + !  F FOR DUP R@ 1- 8 * 4 + + @ OVER + R@ 1- 4 * LUMPS + ! NEXT DROP
  LOAD-TEXTURES LOAD-FACES
  HULL0! 50 GRAB LUMPS OVER 50 COPIED ;

\ --- where a point is ---
: LEAF-AT  ( point node -- leaf ) \ its address; nodes: plane, 2 children (-1 - n: leaf n) ..
  BEGIN 18 * NODES + 2DUP @ 14 * PLANES + ABOVE F0< 2 AND + 4 + SW@ DUP 0< UNTIL
  NIP -1 XOR 1C * LEAFS + ;
