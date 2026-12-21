\ webglcube.fth: a turning cube with a picture on it, drawn with the words of web/webgl.fth and laid on the glass as a page's canvas
\ would be: through WG-IMAGE, over another colour that its empty corners let through. CUBE-GL: until a key. After web/webgl.fth
HEX
VARIABLE C-VS   VARIABLE C-FS   VARIABLE C-PROG   VARIABLE C-BUF   VARIABLE C-TEX   VARIABLE C-TURN   VARIABLE C-PIC   VARIABLE CANVAS#
480 BUFFER CUBE'   VARIABLE CUBE>    1000 BUFFER INK'
: C,F      ( n -- ) FLOAT CUBE> @ !  4 CUBE> +! ;                      \ n: 10000 is 1
CREATE QUAD' 0 C, 1 C, 3 C, 0 C, 3 C, 2 C,                             \ corners of a side: bits s, t
VARIABLE AX'   VARIABLE SGN'
: PLACE'   ( s t axis -- n )                                           \ -1 or 1 in the direction axis: the side's own, s, t
  AX' @ - 3 + 3 MOD  DUP 0= IF DROP 2DROP SGN' @ EXIT THEN  1 = IF DROP SGN' @ * ELSE NIP THEN ;
: CORNER'  ( s t -- )                \ -1 or 1: place, direction, place in the picture
  0 BEGIN DUP 3 < WHILE >R 2DUP R@ PLACE' 10 LSHIFT C,F R> 1+ REPEAT DROP
  0 BEGIN DUP 3 < WHILE DUP AX' @ = IF SGN' @ 10 LSHIFT ELSE 0 THEN C,F 1+ REPEAT DROP
  SWAP 1+ F LSHIFT C,F 1+ F LSHIFT C,F ;
: SIDE'    ( axis sign -- ) SGN' ! AX' !  6 FOR 6 R@ - QUAD' + C@ DUP 1 AND 2* 1- SWAP 1 RSHIFT 2* 1- CORNER' NEXT ;
: CUBE!    ( -- ) CUBE' CUBE> !  3 FOR R@ 1- 1 SIDE' R@ 1- -1 SIDE' NEXT ;
: DOT'     ( x y -- rgba )           \ 20 x 20: squares with a light edge
  2DUP MIN 2 < >R 2DUP MAX 1D > R> OR IF 2DROP FFFFFFFF ELSE XOR 8 AND IF FF2878F0 ELSE FF30B0E0 THEN THEN ;
: DOTS'    ( -- ) 400 FOR R@ 1- DUP 1F AND SWAP 5 RSHIFT DOT' R@ 1- 2 LSHIFT INK' + ! NEXT ;
: V-TEXT   ( -- a u ) S" attribute vec3 p, n; attribute vec2 q; uniform vec4 t; varying vec2 v; varying float l; vec3 r(vec3 a) { a = vec3(a.x * t.x + a.z * t.y, a.y, a.z * t.x - a.x * t.y); return vec3(a.x, a.y * t.z - a.z * t.w, a.y * t.w + a.z * t.z); } void main() { vec3 a = r(p); float w = 4.5 - a.z; gl_Position = vec4(a.xy * 2.4, (9. * w - 28.) / 5., w); v = q; l = .35 + .65 * max(dot(r(n), vec3(.36, .48, .8)), 0.); }" ;
: F-TEXT   ( -- a u ) S" precision mediump float; varying vec2 v; varying float l; uniform sampler2D s; void main() { gl_FragColor = vec4(texture2D(s, v).rgb * l, 1.); }" ;
: SHADER'  ( a u kind -- h ) WG-CREATESHADER >R R@ ROT ROT WG-SHADERSOURCE R@ WG-COMPILESHADER R@ WG-SHADERLOG TYPE R> ;
: ARRAY'   ( n offset a u -- ) C-PROG @ ROT ROT WG-ATTRIBLOCATION >R  R@ WG-ENABLEARRAY  R> ROT ROT 1406 0 ROT 20 SWAP WG-ATTRIBPOINTER ;
: CUBE-START ( w h -- ok? )
  13 WG-NEW DUP CANVAS# ! 0= IF 0 EXIT THEN  CUBE! DOTS'
  WG-CREATEPROGRAM C-PROG !  V-TEXT 8B31 SHADER' C-PROG @ SWAP WG-ATTACHSHADER  F-TEXT 8B30 SHADER' C-PROG @ SWAP WG-ATTACHSHADER
  C-PROG @ WG-LINKPROGRAM  C-PROG @ WG-PROGRAMLOG TYPE  C-PROG @ WG-USEPROGRAM
  WG-CREATEBUFFER C-BUF !  8892 C-BUF @ WG-BINDBUFFER  8892 CUBE' 480 88E4 WG-BUFFERDATA
  3 0 S" p" ARRAY'  3 C S" n" ARRAY'  2 18 S" q" ARRAY'
  WG-CREATETEXTURE C-TEX !  DE1 C-TEX @ WG-BINDTEXTURE  DE1 0 1908 20 20 0 1908 1401 INK' 1000 WG-TEXIMAGE2D  DE1 WG-GENERATEMIPMAP
  C-PROG @ S" t" WG-UNIFORMLOCATION C-TURN !  B71 WG-ENABLE  B44 WG-ENABLE  0 0 0 0 WG-CLEARCOLOR  WG-GETERROR 0= ;
10 BUFFER TURN'
: CUBE-FRAME ( angle -- )            \ 10000: once around
  CANVAS# @ WG-ON  4100 WG-CLEAR
  DUP COS FLOAT TURN' !  DUP SIN FLOAT TURN' 4 + !  5 * 3 RSHIFT DUP COS FLOAT TURN' 8 + !  SIN FLOAT TURN' C + !
  C-PROG @ C-TURN @ TURN' 4 4 WG-UNIFORM  4 0 24 1 WG-DRAWARRAYS  CANVAS# @ WG-FRAME DROP ;
\ --- on the glass ---
40 BUFFER AS-IS   VARIABLE SHEET-AT   CREATE SHEET# 0 , 1 , 2 , 2 , 1 , 3 ,   VARIABLE SHEET#'
: SHEET-CORNER ( x y u v a -- ) >R  R@ 10 + ! R@ C + !  SWAP R@ ! R@ 4 + !  0 R@ 8 + !  -1 R> 1C + ! ;
: SHEET!   ( -- )                    \ -1 .. 1 of the window; 0 1 2 3: its corners
  80 ROOM-FOR DUP SHEET-AT ! 80 ERASE  18 ROOM-FOR DUP SHEET#' ! SHEET# SWAP 18 MOVE
  BF800000 BF800000 0 0 SHEET-AT @ SHEET-CORNER  3F800000 BF800000 3F800000 0 SHEET-AT @ 20 + SHEET-CORNER
  BF800000 3F800000 0 3F800000 SHEET-AT @ 40 + SHEET-CORNER  3F800000 3F800000 3F800000 3F800000 SHEET-AT @ 60 + SHEET-CORNER
  AS-IS 40 ERASE  4 FOR 3F800000 AS-IS R@ 1- 14 * + ! NEXT ;
: ON-GLASS ( rrggbb -- )             \ the canvas in the middle of the glass
  CLEAR  0 DEPTH  4 BLEND  SHADED  CANVAS# @ WG-IMAGE USE  SHEET-AT @ MESH  AS-IS PLACE
  438 WG-SIZE? DROP - 1 RSHIFT  780 WG-SIZE? NIP - 1 RSHIFT  WG-SIZE? WINDOW  SHEET#' @ 6 BATCH ;
VARIABLE FRAMES'
: CUBE-LOOP ( -- )                   \ until a key; so many pictures were it
  0 FRAMES' !  300 300 CUBE-START 0= IF ." no WebGL " EXIT THEN  SHEET!
  TICKS BEGIN KEY? 0= WHILE  FRAMES' @ 100 * CUBE-FRAME  305878 ON-GLASS  NEXT-SHOWN 0= IF ." the GPU stopped " DROP EXIT THEN  1 FRAMES' +! REPEAT KEY DROP
  TICKS SWAP - HZ 3E8 / / FRAMES' @ DECIMAL . ." pictures in " . ." ms " HEX ;
: CUBE-GL  ( a n -- )                \ memory for WG-OPEN
  GPU-OPEN IF WG-OPEN IF ['] CUBE-LOOP OWN WG-TIDY ELSE ." no room " THEN ELSE 2DROP ." no GPU " THEN ;
