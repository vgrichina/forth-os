\ glslgpu.fth: on the phone, at the prompt, with gpu.fth and all of web/glsl64 glslpre glsl glsla4 glslgpu loaded and
\ GLSL-ALONE done. Draws the same triangles with the shaders of gpu.fth, made by hand, and with compiled ones, into
\ memory; compares every pixel. Nothing of it is on the screen.
HEX
VARIABLE SEED   VARIABLE V-SHADER   VARIABLE TARGET   VARIABLE OTHER   VARIABLE CORNERS'   VARIABLE NUMBERS'   VARIABLE SKIN   VARIABLE GLOW
200 CONSTANT SIDE   120 CONSTANT HOW-MANY
: RND      ( -- n ) SEED @ 41C64E6D * 3039 + DUP SEED !  10 RSHIFT ;
: NOISY    ( image -- ) .PIXELS @ 400 FOR RND 10 LSHIFT RND OR FF000000 OR OVER ! 4 + NEXT DROP ;
: CORNER,  ( a -- )
  RND 2* FFFF - FLOAT OVER !  RND 2* FFFF - FLOAT OVER 4 + !  RND 8000 - FLOAT OVER 8 + !
  4 FOR RND 2* FLOAT OVER 8 + R@ 4 * + ! NEXT  RND 10 LSHIFT RND OR SWAP 1C + ! ;
CREATE TURNED  10000 , 2000 , 0 , 0 ,  -2000 , F000 , 0 , 0 ,  0 , 0 , 10000 , 4000 ,  1000 , 0 , 0 , 14000 ,
40 BUFFER TURNED-F
CREATE TINTS 80FF60C0 ,
: SETUP    ( -- )                    \ after GPU-OPEN
  1 SEED !  SIDE SIDE 1 0 IMAGE TARGET !  SIDE SIDE 1 0 IMAGE OTHER !
  20 20 1 0 IMAGE DUP SKIN ! NOISY  20 20 1 0 IMAGE DUP GLOW ! NOISY
  HOW-MANY 20 * ROOM-FOR DUP CORNERS' !  HOW-MANY FOR DUP CORNER, 20 + NEXT DROP
  HOW-MANY 4 * ROOM-FOR DUP NUMBERS' !  HOW-MANY FOR HOW-MANY R@ - OVER ! 4 + NEXT DROP
  10 FOR TURNED R@ 1- 4 * + @ FLOAT TURNED-F R@ 1- 4 * + ! NEXT ;
: INTO     ( image -- ) .PIXELS @ ORIGIN + ONTO !  SIDE 4 * PITCH !  1A PIXELS !  SIDE SIDE CANVAS  203050 CLEAR ;
VARIABLE HAND   VARIABLE HAND-DEPTH  \ PLAIN SHADED LIGHTMAPPED
: BY-HAND  ( -- )
  TARGET @ INTO  HAND-DEPTH @ DEPTH  HAND @ EXECUTE  TURNED-F PLACE  TINTS @ TINT  SKIN @ USE GLOW @ LIGHTS
  CORNERS' @ MESH  NUMBERS' @ HOW-MANY BATCH ;
: V-TEXT   S" attribute vec3 p; attribute vec4 t, c; uniform mat4 m; uniform vec4 tint; varying vec4 a, k; void main() { a = t; k = c * tint; gl_Position = m * vec4(p, 1.); }" ;
: F-PLAIN  S" precision mediump float; varying vec4 a, k; void main() { gl_FragColor = k; }" ;
: F-SHADED S" precision mediump float; varying vec4 a, k; uniform sampler2D s; void main() { gl_FragColor = texture2D(s, a.xy) * k; }" ;
: F-LIT    S" precision mediump float; varying vec4 a, k; uniform sampler2D s, l; void main() { vec4 c = texture2D(s, a.xy); gl_FragColor = vec4(c.rgb * texture2D(l, a.zw).r * 2. * k.rgb, c.a * k.a); }" ;
: SAID     ( x -- x ) DUP 0= IF GLSL-LOG TYPE CR THEN ;
: PROGRAM' ( a u -- p ) 1 GLSL-COMPILE SAID  V-TEXT 0 GLSL-COMPILE SAID SWAP GLSL-LINK SAID  DUP GLSL-READY SAID DROP ;
VARIABLE PR
: UNIFORM  ( a u -- a' | 0 ) 2 PR @ GLSL-FIND DROP DUP 0< IF DROP 0 ELSE PR @ UNIFORM-AT THEN ;
: ATTRIB   ( offset n type a u -- ) 4 PR @ GLSL-FIND DROP DUP 0< IF 2DROP 2DROP EXIT THEN 2 RSHIFT >R
  >R >R  CORNERS' @ OVER + SWAP HOW-MANY 20 * SWAP - 20 R> R> R> GLSL-SOURCE ;
3F800000 CONSTANT ONE
: BY-GLSL  ( -- )
  OTHER @ INTO  TINTS @ TINT  HAND-DEPTH @ DEPTH  S" m" UNIFORM ?DUP IF TURNED-F SWAP 40 MOVE THEN
  S" tint" UNIFORM ?DUP IF PLACED 40 + SWAP 10 MOVE THEN  S" l" UNIFORM ?DUP IF ONE SWAP ! THEN
  SKIN @ 0 GLSL-IMAGE GLOW @ 1 GLSL-IMAGE
  0 3 1406 S" p" ATTRIB  C 4 1406 S" t" ATTRIB  1C 4 11401 S" c" ATTRIB
  0 0 SIDE SIDE WINDOW TELL-VIEW  4 0 HOW-MANY PR @ GLSL-DRAW 0= IF ." not drawn " THEN ;
\ The biggest difference of a byte, and how many pixels differ by more than 1
: BYTES-OFF ( x y -- n ) 0 4 FOR >R 2DUP FF AND SWAP FF AND - ABS R> MAX >R 8 RSHIFT SWAP 8 RSHIFT SWAP R> NEXT NIP NIP ;
: COMPARE  ( -- )
  0 0  SIDE SIDE * FOR R@ 1- 4 * DUP TARGET @ .PIXELS @ + @ SWAP OTHER @ .PIXELS @ + @ BYTES-OFF
  DUP 1 > IF ROT 1+ ROT ROT THEN MAX NEXT  ." most " . ." pixels " . ;
: DRAWN    ( -- n ) 0 SIDE SIDE * FOR R@ 1- 4 * OTHER @ .PIXELS @ + @ OTHER @ .PIXELS @ @ = 0= IF 1+ THEN NEXT ;
: TAKES    ( xt -- us ) TICKS >R EXECUTE GPU-SYNC 0= IF ." HANGS " THEN  TICKS R> - 3E8 * HZ 3E8 / U/MOD NIP ;
: ONE-WAY  ( depth -- )
  HAND-DEPTH !  ['] BY-HAND TAKES  ['] BY-GLSL TAKES  ." depth " HAND-DEPTH @ . ." us " SWAP . .  COMPARE  ." drawn " DRAWN . CR ;
: BOTH     ( xt a u -- ) PROGRAM' PR !  HAND !  0 ONE-WAY  1 ONE-WAY ;     \ without depth, and with

\ --- all of the picture: times, and what the chip says about a pixel ---
CREATE ALL-OVER  BF800000 , BF800000 , 40400000 , BF800000 , BF800000 , 40400000 ,
VARIABLE SHEET                       \ a triangle that covers it
: V-SHEET  S" attribute vec2 p; void main() { gl_Position = vec4(p, 0., 1.); }" ;
: SHEET'   ( a u -- )                \ this fragment shader is next
  1 GLSL-COMPILE SAID  V-SHEET 0 GLSL-COMPILE SAID SWAP GLSL-LINK SAID DUP GLSL-READY SAID DROP PR !
  18 ROOM-FOR DUP SHEET ! ALL-OVER SWAP 18 MOVE  OTHER @ INTO  0 0 SIDE SIDE WINDOW TELL-VIEW  GPU-SYNC DROP ;
: COVER    ( -- ) SHEET @ 18 8 2 1406 0 GLSL-SOURCE  4 0 3 PR @ GLSL-DRAW DROP ;
: COVERS   ( -- ) 10 FOR COVER NEXT ;
: SPEED    ( a u -- )                \ microseconds for 16 times all pixels
  SHEET'  ['] COVERS TAKES ." us " . ." cost " PR @ 4 + @ GLSL-COST . ;
: AT-XY'   ( x y -- n ) SIDE * + 4 * OTHER @ .PIXELS @ + @ ;
: F-WHERE  S" precision highp float; void main() { gl_FragColor = vec4(fract(gl_FragCoord.xy), gl_FrontFacing ? 1. : 0., gl_FragCoord.x > 5. && gl_FragCoord.x < 6. && gl_FragCoord.y > 8. && gl_FragCoord.y < 9. ? 1. : 0.); }" ;
: F-FLAT   S" void main() { gl_FragColor = vec4(1., .5, 0., 1.); }" ;
: F-WAVES  S" precision highp float; void main() { vec2 p = gl_FragCoord.xy / 32.; float v = sin(p.x) + sin(p.y + 1.) + sin(length(p - 8.)); gl_FragColor = vec4(.5 + .5 * sin(v), .5 + .5 * cos(v), .5, 1.); }" ;
: F-SET    S" precision highp float; void main() { vec2 c = gl_FragCoord.xy / 200. - vec2(2., 1.3), z = c; float n = 0.; for (int i = 0; i < 200; i++) { if (dot(z, z) > 4.) break; z = vec2(z.x * z.x - z.y * z.y, 2. * z.x * z.y) + c; n++; } gl_FragColor = vec4(n / 200., fract(n / 10.), 0., 1.); }" ;
