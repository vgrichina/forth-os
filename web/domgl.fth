\ domgl.fth: getContext("webgl") for scripts, and a WebGL 2 subset when the host backend supports it. Load it after dom.fth and
\ domcanvas.fth; webgl.fth and the glsl files before the js files, as some names are in both. See ../BROWSER.md, "Scripts".
\ A context is a host object, its number an entry here; buffers, textures .. are host objects whose number is the handle of
\ webgl.fth, which checks kind, context and life of each. When the script no longer knows one, WG-LET-GO lets it go.
\ Each word takes its numbers from the script first (they may run a script themselves), then says which context it means.
\ After each turn of the scripts a new picture goes to the canvas: into the pixels of a canvas of canvas2d.fth, so it is a
\ picture of the page as any other.
\   WEBGL-AT WEBGL-ROOM   memory for WG-OPEN, 400000 bytes or more; whoever loads this says it. 0: no WebGL. -1: the twin of
\                         web-os, which needs none
HEX  NATIVE-OFF
VARIABLE WEBGL-AT   VARIABLE WEBGL-ROOM   0 WEBGL-ROOM !
VARIABLE OPEN?   0 OPEN? !            \ on this page: 0 not yet, -1 open, 1 it failed
VARIABLE C-GL   VARIABLE C-GL2   VARIABLE C-LOC   CREATE C-OBJECTS 9 4 * ALLOT        \ classes: contexts, places of uniforms, objects 1 to 8
: CLASS#    ( kind -- class ) 4 * C-OBJECTS + @ ;
VARIABLE EVENTS   VARIABLE TYPED  \ kept: functions of GL-JS

\ --- contexts: 0 node, 4 c of webgl.fth or 0 once it is lost, 8 flags (40: WebGL 2), C canvas of canvas2d.fth or 0, 10 state: 1 the
\ script was told that it is lost, 2 it may come back, 4 getError said so; 14 age, 18 w, 1C h ---
20 CONSTANT MOST-GL   CREATE GLS MOST-GL 20 * ALLOT   VARIABLE AGE   0 AGE !
: ENTRY     ( n -- e ) 20 * GLS + ;          : ENTRY# ( e -- n ) GLS - 5 RSHIFT ;
CREATE LATE-K MOST-GL 4 * ALLOT   LATE-K MOST-GL 4 * ERASE     \ for each: the canvas's pixels are older than the GPU's frame
: LATE-K'   ( e -- a ) ENTRY# 4 * LATE-K + ;
: GL-HOST? ( v -- n -1 | 0 )
  2DUP C-GL @ HOST? IF >R 2DROP R> -1 EXIT THEN C-GL2 @ ?DUP IF HOST? ELSE 2DROP 0 THEN ;
: GL-CLASS ( e -- class ) 8 + @ 40 AND IF C-GL2 @ ELSE C-GL @ THEN ;
: THIS-E    ( -- e ) THIS GL-HOST? 0= IF S" Illegal invocation" JS-TYPEERROR THEN ENTRY ;
: THIS-GL   ( -- ) THIS-E 4 + @ WG-ON ;
: NODE-E    ( node -- e | 0 ) MOST-GL FOR R@ 1- ENTRY 2DUP @ = IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;
: FREE-E    ( -- e | 0 ) 0 NODE-E ;
: OPEN-GL   ( -- ok? )
  OPEN? @ 0= IF WEBGL-ROOM @ ?DUP IF -1 = IF 0 0 ELSE WEBGL-AT @ WEBGL-ROOM @ THEN WG-OPEN IF -1 ELSE 1 THEN ELSE 1 THEN OPEN? ! THEN
  OPEN? @ -1 = ;
: OLDEST    ( -- e | 0 ) 0 -1 MOST-GL FOR R@ 1- ENTRY DUP 4 + @ IF DUP 14 + @ 2PICK U< IF NIP NIP DUP 14 + @ ELSE DROP THEN ELSE DROP THEN NEXT DROP ;
: LIVE#     ( -- n ) 0 MOST-GL FOR R@ 1- ENTRY 4 + @ 0= 0= - NEXT ;
: NEW-C     ( w h flags -- c | 0 ) \ when all 8 are taken, the oldest is lost
  3DUP WG-NEW ?DUP IF NIP NIP NIP EXIT THEN  LIVE# 8 < IF 2DROP DROP 0 EXIT THEN
  OLDEST ?DUP 0= IF 2DROP DROP 0 EXIT THEN  DUP 4 + @ WG-GONE  0 SWAP 4 + !  WG-NEW ;
: K-AGAIN   ( e -- ) DUP 4 + @ WG-ON  C + @ ?DUP IF DUP K-UNOPAQUE >R WG-SIZE? R> K-SIZE DROP THEN ;       \ its pixels: empty, as large

\ --- what the script gives: argument i ---
: W>N       ( v -- n ) DUP NUMBER? 0= IF >JS POPNUM THEN DUP %INT = IF DROP ELSE F>BITS THEN ;      \ GLenum, GLint: modulo 2^32
: W-ARG     ( i -- n ) ARG W>N ;
: W-ARGS    ( from n -- .. ) OVER + SWAP BEGIN 2DUP > WHILE DUP >R W-ARG SWAP R> 1+ REPEAT 2DROP ;
: Z-ARG     ( i -- n ) ARG DUP %INT = IF DROP ELSE V>INT THEN ;                                           \ sizes and offsets: at most what fits
: SIDE-ARG  ( i -- n ) Z-ARG 1 MAX 1000 MIN ;
: WRONG     ( -- ) S" parameter is not of the type that WebGL wants" JS-TYPEERROR ;
: H-ARG     ( i kind -- h ) >R ARG 2DUP NULLISH? IF 2DROP R> DROP 0 EXIT THEN  R> CLASS# HOST? 0= IF WRONG THEN ;
: O-ARG     ( i kind -- h ) >R ARG R> CLASS# HOST? 0= IF WRONG THEN ;          \ not null
400 CONSTANT MOST-LOCS   CREATE LOCS MOST-LOCS 8 * ALLOT   VARIABLE #LOCS      \ program, l
: LOC-AT    ( n -- a ) 8 * LOCS + ;
: L-ARG     ( i -- program l ) \ null: nothing happens
  ARG 2DUP NULLISH? IF 2DROP 0 -1 EXIT THEN  C-LOC @ HOST? 0= IF WRONG THEN  LOC-AT DUP @ SWAP 4 + @ ;
: GL-FLOAT-ARG  ( i -- f ) ARG DUP NUMBER? 0= IF >JS POPNUM THEN V>F F>32 ;

\ --- lists and bytes: a Float32Array or Int32Array is read where it is; a plain array of numbers is copied ---
1000 CONSTANT MOST-U   CREATE UB MOST-U 4 * ALLOT                          \ numbers for uniforms
: ELEM@     ( o i -- v ) OVER ELEMS 4 + @ OVER U> IF 8 * SWAP ELEMS + 8 + V@ ELSE 2DROP UNDEF THEN ;
: ARRAY-V?  ( v -- o -1 | 0 ) %OBJ = IF DUP ARRAY? IF -1 EXIT THEN THEN DROP 0 ;
VARIABLE L-INT
: ITEM#     ( o i -- x ) ELEM@ DUP NUMBER? 0= IF 2DROP 0 EXIT THEN  L-INT @ IF W>N ELSE V>FLOAT THEN ;   \ no number: 0
: LIST      ( i int? -- a n ) \ a list of numbers, n cells: floats, or whole if int?
  L-INT !  ARG 2DUP BYTES-OF ?DUP IF L-INT @ IF 6 ELSE 8 THEN = IF 2SWAP 2DROP 2 RSHIFT EXIT THEN 2DROP THEN
  ARRAY-V? 0= IF WRONG THEN  DUP LENGTH MOST-U MIN DUP >R FOR DUP R@ 1- ITEM# R@ 1- 4 * UB + ! NEXT DROP UB R> ;
: BUF       ( v -- a u kind | 0 ) BYTES-OF ;                             \ the bytes of a typed array

\ --- what the script gets ---
400 CONSTANT MOST-ANS   CREATE ANS MOST-ANS ALLOT   VARIABLE ANS-K   VARIABLE ANS-N
: U>V       ( u -- v ) DUP 0< IF DUP 15 LSHIFT SWAP 7FFFFFFF AND B RSHIFT 41E00000 OR ELSE INT>V THEN ;     \ the bits of the double
: H>V       ( h -- v ) ?DUP 0= IF NULL EXIT THEN  DUP WG-KIND? ?DUP IF CLASS# HOST ELSE DROP NULL THEN ;
: ONE>V     ( x kind -- v ) DUP 1 = IF DROP INT>V EXIT THEN  DUP 2 = IF DROP FLOAT>V EXIT THEN  DUP 3 = IF DROP BOOL>V EXIT THEN
  5 = IF H>V ELSE DROP NULL THEN ;
: TYPED?    ( -- f ) ANS-K @ 3 < TYPED @ 0= 0= AND ;
: ANSWER>V  ( kind n -- v ) \ see webgl.fth
  OVER 4 = IF NIP WG-ANSWER SWAP TEXT>V EXIT THEN  OVER 0= IF 2DROP NULL EXIT THEN
  MOST-ANS 4 / MIN ANS-N ! ANS-K !  WG-ANSWER ANS ANS-N @ 4 * MOVE
  ANS-K @ 10 AND 0= IF ANS @ ANS-K @ ONE>V EXIT THEN  ANS-K @ F AND ANS-K !
  TYPED? IF TYPED @ KEPT >JS JUNDEF ANS-K @ INT>V >JS THEN
  0 BEGIN DUP ANS-N @ < WHILE DUP 4 * ANS + @ ANS-K @ ONE>V >JS 1+ REPEAT DROP  ANS-N @ JARRAY
  TYPED? IF 2 JS-CALL 0= IF JTHROW THEN THEN JS> ;
: GL-OBJECT ( h kind -- v )
  CLASS# OVER WG-LOST? 0= AND IF HOST ELSE 2DROP NULL THEN ;                \ none from a lost context
CREATE ORPHANS 100 8 * ALLOT   VARIABLE #ORPHANS                            \ those that were bound when they were let go
: LET-GO    ( h kind -- ) 2DUP WG-LET-GO IF 2DROP EXIT THEN  #ORPHANS @ 100 = IF 2DROP EXIT THEN  #ORPHANS @ 8 * ORPHANS + TUCK 4 + ! !  1 #ORPHANS +! ;
: RETRY     ( -- ) \ unless a script has got it back
  #ORPHANS @ 0 #ORPHANS !  0 BEGIN 2DUP > WHILE DUP 8 * ORPHANS + DUP @ SWAP 4 + @ 2DUP CLASS# HOST-AT IF 2DROP ELSE LET-GO THEN 1+ REPEAT 2DROP ;

\ --- compile each fixed WebGL signature into a JS host method ---
: GL-LIT,   ( n -- ) ['] LIT , , ;
: GL-ARG,   ( i c -- )
  DUP 2E = IF 2DROP EXIT THEN                              \ .: count but ignore the argument
  SWAP GL-LIT,
  DUP 69 = IF DROP ['] W-ARG , EXIT THEN                   \ i: number modulo 2^32
  DUP 7E = IF DROP ['] GL-FLOAT-ARG , EXIT THEN                \ ~: single precision
  DUP 3F = IF DROP ['] F-ARG , EXIT THEN                   \ ?: boolean
  DUP 7A = IF DROP ['] Z-ARG , EXIT THEN                   \ z: size or offset
  DUP 78 = IF DROP ['] T-ARG , EXIT THEN                   \ x: text
  DUP 6C = IF DROP ['] L-ARG , EXIT THEN                   \ l: uniform location
  DUP 70 = IF DROP 4 GL-LIT, ['] O-ARG , EXIT THEN         \ p: program
  DUP 73 = IF DROP 3 GL-LIT, ['] O-ARG , EXIT THEN          \ s: shader
  30 - GL-LIT, ['] H-ARG , ;                               \ digit: nullable object of the given kind
: GL-RESULT, ( c -- )
  DUP 2D = IF DROP ['] UNDEF , EXIT THEN
  DUP 6E = IF DROP ['] INT>V , EXIT THEN
  DUP 3F = IF DROP ['] BOOL>V , EXIT THEN
  DUP 6B = IF DROP ['] ANSWER>V , EXIT THEN
  DUP 73 = IF DROP ['] TEXT>V , EXIT THEN
  30 - GL-LIT, ['] GL-OBJECT , ;
: GL-ARGS,  ( a n -- )
  DUP IF DUP GL-LIT, ['] NEEDS , THEN
  0 BEGIN 2DUP > WHILE DUP >R 2PICK OVER + C@ GL-ARG, R> 1+ REPEAT 2DROP DROP ;
: GL-ENTRY  ( a u n -- ) HERE LIB @ @ ,  LATEST @ 4 + @ ,  SWAP , 0 ,  LIB @ !  DUP C, S, ALIGN ;     \ see ENTRY of jslib.fth
: GL:       ( "name letters result word" -- )
  PARSE-NAME PARSE-NAME PARSE-NAME PARSE-NAME FIND DUP 0= IF S" GL: no such word" ERROR THEN 4 + @ >R
  DROP C@ >R  OVER C@ 2D = IF DROP 0 THEN
  S" : GL." EVALUATE  2DUP GL-ARGS, ['] THIS-GL , R> R> , GL-RESULT, S" ;" EVALUATE
  NIP GL-ENTRY ;
: UN        ( p l x1 .. xn n kind -- ) >R DUP >R FOR R@ 1- 4 * UB + ! NEXT UB R> R> WG-UNIFORM ;
: U1F 1 1 UN ;   : U2F 2 2 UN ;   : U3F 3 3 UN ;   : U4F 4 4 UN ;   : U1I 1 11 UN ;   : U2I 2 12 UN ;   : U3I 3 13 UN ;   : U4I 4 14 UN ;
: VA1 0 0 3F800000 WG-VERTEXATTRIB ;   : VA2 0 3F800000 WG-VERTEXATTRIB ;   : VA3 3F800000 WG-VERTEXATTRIB ;
: BLEND-EQ DUP WG-BLENDEQUATION ;   : BLEND-F 2DUP WG-BLENDFUNC ;   : DRAW-A 1 WG-DRAWARRAYS ;   : DRAW-E 1 WG-DRAWELEMENTS ;
: S-FUNC >R >R >R 408 R> R> R> WG-STENCILFUNC ;   : S-MASK 408 SWAP WG-STENCILMASK ;   : S-OP >R >R >R 408 R> R> R> WG-STENCILOP ;
: DEL1 1 WG-DELETE ;  : DEL2 2 WG-DELETE ;  : DEL3 3 WG-DELETE ;  : DEL4 4 WG-DELETE ;  : DEL5 5 WG-DELETE ;  : DEL6 6 WG-DELETE ;  : DEL7 7 WG-DELETE ;  : DEL8 8 WG-DELETE ;
: IS1 1 WG-IS? ;  : IS2 2 WG-IS? ;  : IS3 3 WG-IS? ;  : IS4 4 WG-IS? ;  : IS5 5 WG-IS? ;  : IS6 6 WG-IS? ;  : IS7 7 WG-IS? ;  : IS8 8 WG-IS? ;
: OFFSET?   ( i name -- n ) DUP 8645 = IF WG-ATTRIB? DROP WG-ANSWER @ ELSE 2DROP 500 WG-ERROR! 0 THEN ;
: NO-FORMAT 2DROP 2DROP 2DROP 500 WG-ERROR! ;   : NO-FORMAT' DROP NO-FORMAT ;      \ we have no compressed textures

LIB: GL-LIB
GL: activeTexture i - WG-ACTIVETEXTURE          GL: attachShader ps - WG-ATTACHSHADER
GL: bindAttribLocation pix - WG-BINDATTRIBLOCATION   GL: bindBuffer i1 - WG-BINDBUFFER
GL: bindFramebuffer i5 - WG-BINDFRAMEBUFFER    GL: bindRenderbuffer i6 - WG-BINDRENDERBUFFER   GL: bindTexture i2 - WG-BINDTEXTURE
GL: blendColor ~~~~ - WG-BLENDCOLOR             GL: blendEquation i - BLEND-EQ   GL: blendEquationSeparate ii - WG-BLENDEQUATION
GL: blendFunc ii - BLEND-F                      GL: blendFuncSeparate iiii - WG-BLENDFUNC
GL: checkFramebufferStatus i n WG-CHECKFRAMEBUFFERSTATUS   GL: clear i - WG-CLEAR   GL: clearColor ~~~~ - WG-CLEARCOLOR
GL: clearDepth ~ - WG-CLEARDEPTH   GL: clearStencil i - WG-CLEARSTENCIL   GL: colorMask ???? - WG-COLORMASK
GL: compileShader s - WG-COMPILESHADER   GL: compressedTexImage2D iiiiii. - NO-FORMAT   GL: compressedTexSubImage2D iiiiiii. - NO-FORMAT'
GL: copyTexImage2D iiiiiiii - WG-COPYTEXIMAGE2D   GL: copyTexSubImage2D iiiiiiii - WG-COPYTEXSUBIMAGE2D
GL: createBuffer - 1 WG-CREATEBUFFER   GL: createFramebuffer - 5 WG-CREATEFRAMEBUFFER   GL: createProgram - 4 WG-CREATEPROGRAM
GL: createRenderbuffer - 6 WG-CREATERENDERBUFFER   GL: createShader i 3 WG-CREATESHADER   GL: createTexture - 2 WG-CREATETEXTURE
GL: cullFace i - WG-CULLFACE   GL: deleteBuffer 1 - DEL1   GL: deleteTexture 2 - DEL2   GL: deleteShader 3 - DEL3
GL: deleteProgram 4 - DEL4   GL: deleteFramebuffer 5 - DEL5   GL: deleteRenderbuffer 6 - DEL6
GL: depthFunc i - WG-DEPTHFUNC   GL: depthMask ? - WG-DEPTHMASK   GL: depthRange ~~ - WG-DEPTHRANGE   GL: detachShader ps - WG-DETACHSHADER
GL: disable i - WG-DISABLE   GL: disableVertexAttribArray i - WG-DISABLEARRAY   GL: drawArrays iii - DRAW-A   GL: drawElements iiiz - DRAW-E
GL: enable i - WG-ENABLE   GL: enableVertexAttribArray i - WG-ENABLEARRAY   GL: finish - - WG-FINISH   GL: flush - - WG-FLUSH
GL: framebufferRenderbuffer iii6 - WG-FRAMEBUFFERRENDERBUFFER   GL: framebufferTexture2D iii2i - WG-FRAMEBUFFERTEXTURE2D
GL: frontFace i - WG-FRONTFACE   GL: generateMipmap i - WG-GENERATEMIPMAP   GL: getAttachedShaders p k WG-ATTACHED
GL: getAttribLocation px n WG-ATTRIBLOCATION   GL: getBufferParameter ii k WG-BUFFER?
GL: getFramebufferAttachmentParameter iii k WG-ATTACHMENT?   GL: getProgramParameter pi k WG-PROGRAM?
GL: getProgramInfoLog p s WG-PROGRAMLOG   GL: getRenderbufferParameter ii k WG-RENDERBUFFER?   GL: getShaderParameter si k WG-SHADER?
GL: getShaderInfoLog s s WG-SHADERLOG   GL: getShaderSource s s WG-SOURCE?   GL: getTexParameter ii k WG-TEXPARAMETER?
GL: getVertexAttrib ii k WG-ATTRIB?   GL: getVertexAttribOffset ii n OFFSET?   GL: hint ii - WG-HINT
GL: isBuffer 1 ? IS1   GL: isTexture 2 ? IS2   GL: isShader 3 ? IS3   GL: isProgram 4 ? IS4   GL: isFramebuffer 5 ? IS5
GL: isRenderbuffer 6 ? IS6   GL: isEnabled i ? WG-ENABLED?   GL: lineWidth ~ - WG-LINEWIDTH   GL: linkProgram p - WG-LINKPROGRAM
GL: pixelStorei ii - WG-PIXELSTOREI   GL: polygonOffset ~~ - WG-POLYGONOFFSET   GL: renderbufferStorage iiii - WG-RENDERBUFFERSTORAGE
GL: sampleCoverage ~? - WG-SAMPLECOVERAGE   GL: scissor iiii - WG-SCISSOR   GL: shaderSource sx - WG-SHADERSOURCE
GL: stencilFunc iii - S-FUNC   GL: stencilFuncSeparate iiii - WG-STENCILFUNC   GL: stencilMask i - S-MASK
GL: stencilMaskSeparate ii - WG-STENCILMASK   GL: stencilOp iii - S-OP   GL: stencilOpSeparate iiii - WG-STENCILOP
GL: texParameterf iii - WG-TEXPARAMETER   GL: texParameteri iii - WG-TEXPARAMETER
GL: uniform1f l~ - U1F   GL: uniform2f l~~ - U2F   GL: uniform3f l~~~ - U3F   GL: uniform4f l~~~~ - U4F
GL: uniform1i li - U1I   GL: uniform2i lii - U2I   GL: uniform3i liii - U3I   GL: uniform4i liiii - U4I
GL: useProgram 4 - WG-USEPROGRAM   GL: validateProgram p - WG-VALIDATEPROGRAM
GL: vertexAttrib1f i~ - VA1   GL: vertexAttrib2f i~~ - VA2   GL: vertexAttrib3f i~~~ - VA3   GL: vertexAttrib4f i~~~~ - WG-VERTEXATTRIB
GL: vertexAttribPointer iii?iz - WG-ATTRIBPOINTER   GL: viewport iiii - WG-VIEWPORT
GL: _createVertexArray - 7 WG-CREATEVERTEXARRAY  GL: _bindVertexArray 7 - WG-BINDVERTEXARRAY
GL: _deleteVertexArray 7 - DEL7  GL: _isVertexArray 7 ? IS7
GL: _createVertexArray2 - 8 WG-CREATEVERTEXARRAY  GL: _bindVertexArray2 8 - WG-BINDVERTEXARRAY
GL: _deleteVertexArray2 8 - DEL8  GL: _isVertexArray2 8 ? IS8
GL: _arraysInstanced iiii - WG-DRAWARRAYS   GL: _elementsInstanced iiizi - WG-DRAWELEMENTS   GL: _divisor ii - WG-ATTRIBDIVISOR
GL: _lose - - WG-LOSE   GL: _extensions - s WG-EXTENSIONS

\ --- and those that do more ---
: GL-PARAMETER 1 NEEDS 0 W-ARG THIS-GL DUP >R WG-GETPARAMETER                  \ the masks are unsigned
  OVER 1 = R> DUP B93 = OVER B98 = OR OVER 8CA4 = OR SWAP 8CA5 = OR AND IF 2DROP WG-ANSWER @ U>V ELSE ANSWER>V THEN ;   1 M: getParameter
: FREE-LOC  ( -- n | -1 )
  #LOCS @ ?DUP IF FOR R@ 1- LOC-AT @ 0= IF R> 1- EXIT THEN NEXT THEN  #LOCS @ DUP MOST-LOCS < IF 1 #LOCS +! ELSE DROP -1 THEN ;
: LOC>V     ( program l -- v ) \ the same object for the same place
  DUP -1 = IF 2DROP NULL EXIT THEN
  #LOCS @ ?DUP IF FOR R@ 1- LOC-AT DUP @ 3PICK = SWAP 4 + @ 2PICK = AND IF 2DROP R> 1- C-LOC @ HOST EXIT THEN NEXT THEN
  FREE-LOC DUP 0< IF DROP 2DROP 505 WG-ERROR! NULL EXIT THEN  >R R@ LOC-AT 4 + ! R@ LOC-AT ! R> C-LOC @ HOST ;
: GL-PLACE 2 NEEDS 0 4 O-ARG 1 T-ARG THIS-GL 2PICK >R WG-UNIFORMLOCATION R> SWAP LOC>V ;   2 M: getUniformLocation
: GL-UNIFORM? 2 NEEDS 0 4 O-ARG 1 L-ARG THIS-GL ROT 2PICK = 0= IF 2DROP 502 WG-ERROR! NULL EXIT THEN  WG-UNIFORM? ANSWER>V ;   2 M: getUniform
: UV        ( kind -- v ) >R 2 NEEDS 0 L-ARG 1 R@ A > LIST THIS-GL R> WG-UNIFORM UNDEF ;     \ (place, list)
: GL-U1FV 1 UV ;   2 M: uniform1fv     : GL-U2FV 2 UV ;   2 M: uniform2fv     : GL-U3FV 3 UV ;   2 M: uniform3fv
: GL-U4FV 4 UV ;   2 M: uniform4fv     : GL-U1IV 11 UV ;   2 M: uniform1iv    : GL-U2IV 12 UV ;   2 M: uniform2iv
: GL-U3IV 13 UV ;   2 M: uniform3iv    : GL-U4IV 14 UV ;   2 M: uniform4iv
: UM        ( kind -- v ) >R 3 NEEDS 0 L-ARG 1 F-ARG 2 0 LIST THIS-GL ROT IF 2DROP 2DROP R> DROP 501 WG-ERROR! ELSE R> WG-UNIFORM THEN UNDEF ;
: GL-M2 22 UM ;   3 M: uniformMatrix2fv     : GL-M3 23 UM ;   3 M: uniformMatrix3fv     : GL-M4 24 UM ;   3 M: uniformMatrix4fv
: VAV       ( n -- v ) \ (index, list)
  >R 2 NEEDS 0 W-ARG 1 0 LIST THIS-GL  DUP R@ < IF 2DROP DROP R> DROP 501 WG-ERROR! UNDEF EXIT THEN  DROP
  DUP @  R@ 1 > IF OVER 4 + @ ELSE 0 THEN  R@ 2 > IF 2PICK 8 + @ ELSE 0 THEN  R> 3 > IF 3PICK C + @ ELSE 3F800000 THEN
  >R >R >R NIP R> R> R> WG-VERTEXATTRIB UNDEF ;
: GL-VA1 1 VAV ;   2 M: vertexAttrib1fv    : GL-VA2 2 VAV ;   2 M: vertexAttrib2fv
: GL-VA3 3 VAV ;   2 M: vertexAttrib3fv    : GL-VA4 4 VAV ;   2 M: vertexAttrib4fv
: GL-DATA 3 NEEDS 0 W-ARG 2 W-ARG                                               \ (target, size or bytes, usage)
  1 ARG NIP DUP %OBJ = SWAP %NULL = OR IF 1 ARG 2DUP NULLISH? IF 2DROP 0 -1 ELSE BUF ?DUP 0= IF WRONG THEN DROP THEN ELSE 0 1 Z-ARG THEN
  ROT THIS-GL WG-BUFFERDATA UNDEF ;   3 M: bufferData
: GL-SUBDATA 3 NEEDS 0 W-ARG 1 Z-ARG 2 ARG BUF ?DUP 0= IF WRONG THEN DROP THIS-GL WG-BUFFERSUBDATA UNDEF ;   3 M: bufferSubData
: PIX-ARG   ( i type -- a u ) \ pixels: null is 0 0; an array of the wrong kind -1 0
  >R ARG 2DUP NULLISH? IF 2DROP R> DROP 0 0 EXIT THEN  BUF ?DUP 0= IF WRONG THEN
  R> DUP 1401 = IF DROP DUP 2 = SWAP 3 = OR ELSE DUP 8033 = OVER 8034 = OR SWAP 8363 = OR IF 5 = ELSE DROP -1 THEN THEN
  0= IF 2DROP -1 0 THEN ;
: PIXELS?   ( a u -- a u f ) THIS-GL OVER -1 = IF 502 WG-ERROR! 0 ELSE -1 THEN ;
: GL-TEXIMAGE 9 NEEDS 0 8 W-ARGS 8 OVER PIX-ARG PIXELS? IF WG-TEXIMAGE2D ELSE 2DROP 2DROP 2DROP 2DROP 2DROP THEN UNDEF ;   9 M: _texImage
: GL-TEXSUB 9 NEEDS 0 8 W-ARGS 8 OVER PIX-ARG PIXELS? IF WG-TEXSUBIMAGE2D ELSE 2DROP 2DROP 2DROP 2DROP 2DROP THEN UNDEF ;   9 M: _texSubImage
: GL-READ 7 NEEDS 0 6 W-ARGS 6 OVER PIX-ARG PIXELS? IF
    WG-READPIXELS ELSE 2DROP 2DROP 2DROP 2DROP THEN UNDEF ;   7 M: readPixels
: SOURCE    ( i -- a w h premul? ) \ argument i: a canvas or picture of the page; or the bytes of ImageData, w h behind them
  DUP ARG C-NODE CLASS-AT HOST? IF DROP ARG A-SOURCE DUP 0= IF 0 0 THEN -1 EXIT THEN
  DUP 1+ Z-ARG OVER 2 + Z-ARG 2DUP PIXELS# >R ROT ARG BUF ?DUP 0= IF WRONG THEN DROP R> < IF S" too few bytes" JS-RANGEERROR THEN ROT ROT 0 ;
: GL-PICTURE 8 NEEDS 0 5 W-ARGS 5 SOURCE THIS-GL WG-TEXPICTURE UNDEF ;   8 M: _picture              \ (target level inner format type source w h)
: GL-SUBPICTURE 9 NEEDS 0 6 W-ARGS 6 SOURCE THIS-GL WG-TEXSUBPICTURE UNDEF ;   9 M: _subPicture   \ (target level x y format type source w h)
: GL-ACTIVE 3 NEEDS 0 F-ARG >R 1 4 O-ARG 2 W-ARG THIS-GL R> IF WG-ACTIVEUNIFORM ELSE WG-ACTIVEATTRIB THEN     \ (uniform?, program, i)
  2SWAP DUP 0= IF 2DROP 2DROP NULL EXIT THEN  TEXT>V >JS SWAP INT>V >JS INT>V >JS 3 JARRAY JS> ;   3 M: _active
: GL-PRECISION 2 NEEDS 0 2 W-ARGS THIS-GL SWAP DUP 8B30 = SWAP 8B31 = OR 0= OVER 8DF0 - 6 U< 0= OR IF DROP 500 WG-ERROR! NULL EXIT THEN
  WG-LOST? IF DROP NULL EXIT THEN  WG-PRECISION >R >R INT>V >JS R> INT>V >JS R> INT>V >JS 3 JARRAY JS> ;   2 M: _precision
: GL-EXTENSION 1 NEEDS 0 T-ARG THIS-GL WG-EXTENSION BOOL>V ;   1 M: _extension
: GL-ATTRIBUTES THIS-E DUP 4 + @ ?DUP 0= IF DROP -1 ELSE WG-ON WG-LOST? IF DROP -1 ELSE 8 + @ THEN THEN INT>V ;   0 M: _attributes
: MAY-RENEW ( e -- f ) DUP 4 + @ ?DUP IF WG-ON WG-LOST? 0= IF DROP 502 WG-ERROR! 0 EXIT THEN THEN DROP -1 ;
: RENEW     ( e -- f ) \ a new context for it, if the script cancelled the event that it was lost
  DUP 10 + @ 3 AND 3 = 0= IF DROP 0 EXIT THEN  DUP 18 + @ OVER 1C + @ 2PICK 8 + @ NEW-C ?DUP 0= IF DROP 0 EXIT THEN
  OVER 4 + !  0 OVER 10 + !  1 AGE +! AGE @ OVER 14 + !  DUP K-AGAIN  @ CANVAS-NEW -1 ;
: GL-RESTORE 0 F-ARG THIS-E SWAP IF RENEW ELSE MAY-RENEW THEN BOOL>V ;   1 M: _restore         \ (now?)
: GL-LOST?  THIS-GL WG-LOST? BOOL>V ;   0 M: isContextLost
: GL-ERROR  THIS-E DUP 4 + @ IF THIS-GL WG-GETERROR DUP 9242 = IF OVER 10 + DUP @ 4 OR SWAP ! THEN NIP INT>V EXIT THEN
  10 + DUP @ 4 AND IF DROP 0 ELSE DUP @ 4 OR SWAP ! 9242 THEN INT>V ;   0 M: getError
: GL-WIDE   THIS-GL WG-SIZE? DROP INT>V ;   G: drawingBufferWidth
: GL-HIGH   THIS-GL WG-SIZE? NIP INT>V ;   G: drawingBufferHeight

LIB: GL-ROOT
: GL-CONTEXT \ (canvas, w, h, flags): a new context, or null
  4 NEEDS 0 N-ARG 1 SIDE-ARG 2 SIDE-ARG 3 W-ARG
  OPEN-GL 0= IF 2DROP 2DROP NULL EXIT THEN  FREE-E ?DUP 0= IF 2DROP 2DROP NULL EXIT THEN  >R
  2PICK R@ 18 + !  OVER R@ 1C + !  DUP R@ 8 + !  NEW-C ?DUP 0= IF DROP R> DROP NULL EXIT THEN
  R@ 4 + !  R@ !  0 R@ 10 + !  1 AGE +! AGE @ R@ 14 + !  CANVAS-ROOM @ IF WG-SIZE? K-MAKE ELSE 0 THEN R@ C + !
  R> DUP GL-CLASS SWAP ENTRY# SWAP HOST ;   4 M: context
: GL-SIZE   \ (context, w, h): canvas.width or height was set
  3 NEEDS 1 SIDE-ARG 2 SIDE-ARG  0 ARG GL-HOST? 0= IF 2DROP UNDEF EXIT THEN  ENTRY >R
  2DUP R@ 1C + ! R@ 18 + !  R@ 4 + @ ?DUP IF WG-ON WG-SIZE R@ K-AGAIN ELSE 2DROP THEN  R> @ CANVAS-NEW UNDEF ;   3 M: size
: GL-EVENTS 0 ARG KEEP EVENTS ! UNDEF ;   1 M: events
: GL-TYPED  0 ARG KEEP TYPED ! UNDEF ;   1 M: typed

TEXT{ GL-JS
(function ($, proto, proto2) { "use strict";
const G = globalThis, O = Object, C = proto.constructor, own = {}; for (const k of O.getOwnPropertyNames(proto)) if (k[0] === "_") { own[k.slice(1)] = proto[k]; delete proto[k]; }
const def = (o, k, value) => O.defineProperty(o, k, { value, enumerable: true }), lost = proto.isContextLost;
// The constants of WebGL 1, from its IDL: name=value in hex, or one more than the one before
let n = 0; for (const w of `DEPTH_BUFFER_BIT=100 STENCIL_BUFFER_BIT=400 COLOR_BUFFER_BIT=4000 POINTS=0 LINES LINE_LOOP LINE_STRIP TRIANGLES TRIANGLE_STRIP TRIANGLE_FAN
  ZERO=0 ONE SRC_COLOR=300 ONE_MINUS_SRC_COLOR SRC_ALPHA ONE_MINUS_SRC_ALPHA DST_ALPHA ONE_MINUS_DST_ALPHA DST_COLOR ONE_MINUS_DST_COLOR SRC_ALPHA_SATURATE
  FUNC_ADD=8006 BLEND_EQUATION=8009 BLEND_EQUATION_RGB=8009 FUNC_SUBTRACT=800A FUNC_REVERSE_SUBTRACT BLEND_EQUATION_ALPHA=883D BLEND_DST_RGB=80C8 BLEND_SRC_RGB BLEND_DST_ALPHA BLEND_SRC_ALPHA
  CONSTANT_COLOR=8001 ONE_MINUS_CONSTANT_COLOR CONSTANT_ALPHA ONE_MINUS_CONSTANT_ALPHA BLEND_COLOR ARRAY_BUFFER=8892 ELEMENT_ARRAY_BUFFER ARRAY_BUFFER_BINDING ELEMENT_ARRAY_BUFFER_BINDING
  STREAM_DRAW=88E0 STATIC_DRAW=88E4 DYNAMIC_DRAW=88E8 BUFFER_SIZE=8764 BUFFER_USAGE CURRENT_VERTEX_ATTRIB=8626 FRONT=404 BACK FRONT_AND_BACK=408
  TEXTURE_2D=DE1 CULL_FACE=B44 BLEND=BE2 DITHER=BD0 STENCIL_TEST=B90 SCISSOR_TEST=C11 POLYGON_OFFSET_FILL=8037 SAMPLE_ALPHA_TO_COVERAGE=809E SAMPLE_COVERAGE=80A0
  NO_ERROR=0 INVALID_ENUM=500 INVALID_VALUE INVALID_OPERATION OUT_OF_MEMORY=505 INVALID_FRAMEBUFFER_OPERATION CW=900 CCW
  LINE_WIDTH=B21 ALIASED_POINT_SIZE_RANGE=846D ALIASED_LINE_WIDTH_RANGE CULL_FACE_MODE=B45 FRONT_FACE DEPTH_RANGE=B70 DEPTH_TEST DEPTH_WRITEMASK DEPTH_CLEAR_VALUE DEPTH_FUNC
  STENCIL_CLEAR_VALUE=B91 STENCIL_FUNC STENCIL_VALUE_MASK STENCIL_FAIL STENCIL_PASS_DEPTH_FAIL STENCIL_PASS_DEPTH_PASS STENCIL_REF STENCIL_WRITEMASK
  STENCIL_BACK_FUNC=8800 STENCIL_BACK_FAIL STENCIL_BACK_PASS_DEPTH_FAIL STENCIL_BACK_PASS_DEPTH_PASS STENCIL_BACK_REF=8CA3 STENCIL_BACK_VALUE_MASK STENCIL_BACK_WRITEMASK
  VIEWPORT=BA2 SCISSOR_BOX=C10 COLOR_CLEAR_VALUE=C22 COLOR_WRITEMASK UNPACK_ALIGNMENT=CF5 PACK_ALIGNMENT=D05 MAX_TEXTURE_SIZE=D33 MAX_VIEWPORT_DIMS=D3A SUBPIXEL_BITS=D50
  RED_BITS=D52 GREEN_BITS BLUE_BITS ALPHA_BITS DEPTH_BITS STENCIL_BITS POLYGON_OFFSET_UNITS=2A00 POLYGON_OFFSET_FACTOR=8038 TEXTURE_BINDING_2D=8069
  SAMPLE_BUFFERS=80A8 SAMPLES SAMPLE_COVERAGE_VALUE SAMPLE_COVERAGE_INVERT COMPRESSED_TEXTURE_FORMATS=86A3 DONT_CARE=1100 FASTEST NICEST GENERATE_MIPMAP_HINT=8192
  BYTE=1400 UNSIGNED_BYTE SHORT UNSIGNED_SHORT INT UNSIGNED_INT FLOAT DEPTH_COMPONENT=1902 ALPHA=1906 RGB RGBA LUMINANCE LUMINANCE_ALPHA
  UNSIGNED_SHORT_4_4_4_4=8033 UNSIGNED_SHORT_5_5_5_1 UNSIGNED_SHORT_5_6_5=8363 FRAGMENT_SHADER=8B30 VERTEX_SHADER MAX_VERTEX_ATTRIBS=8869
  MAX_VERTEX_UNIFORM_VECTORS=8DFB MAX_VARYING_VECTORS MAX_FRAGMENT_UNIFORM_VECTORS MAX_COMBINED_TEXTURE_IMAGE_UNITS=8B4D MAX_VERTEX_TEXTURE_IMAGE_UNITS=8B4C MAX_TEXTURE_IMAGE_UNITS=8872
  SHADER_TYPE=8B4F DELETE_STATUS=8B80 COMPILE_STATUS LINK_STATUS VALIDATE_STATUS ATTACHED_SHADERS=8B85 ACTIVE_UNIFORMS ACTIVE_ATTRIBUTES=8B89 SHADING_LANGUAGE_VERSION=8B8C CURRENT_PROGRAM
  NEVER=200 LESS EQUAL LEQUAL GREATER NOTEQUAL GEQUAL ALWAYS KEEP=1E00 REPLACE INCR DECR INVERT=150A INCR_WRAP=8507 DECR_WRAP VENDOR=1F00 RENDERER VERSION
  NEAREST=2600 LINEAR NEAREST_MIPMAP_NEAREST=2700 LINEAR_MIPMAP_NEAREST NEAREST_MIPMAP_LINEAR LINEAR_MIPMAP_LINEAR TEXTURE_MAG_FILTER=2800 TEXTURE_MIN_FILTER TEXTURE_WRAP_S TEXTURE_WRAP_T
  TEXTURE=1702 TEXTURE_CUBE_MAP=8513 TEXTURE_BINDING_CUBE_MAP TEXTURE_CUBE_MAP_POSITIVE_X TEXTURE_CUBE_MAP_NEGATIVE_X TEXTURE_CUBE_MAP_POSITIVE_Y TEXTURE_CUBE_MAP_NEGATIVE_Y
  TEXTURE_CUBE_MAP_POSITIVE_Z TEXTURE_CUBE_MAP_NEGATIVE_Z MAX_CUBE_MAP_TEXTURE_SIZE=851C ACTIVE_TEXTURE=84E0 REPEAT=2901 CLAMP_TO_EDGE=812F MIRRORED_REPEAT=8370
  FLOAT_VEC2=8B50 FLOAT_VEC3 FLOAT_VEC4 INT_VEC2 INT_VEC3 INT_VEC4 BOOL BOOL_VEC2 BOOL_VEC3 BOOL_VEC4 FLOAT_MAT2 FLOAT_MAT3 FLOAT_MAT4 SAMPLER_2D=8B5E SAMPLER_CUBE=8B60
  VERTEX_ATTRIB_ARRAY_ENABLED=8622 VERTEX_ATTRIB_ARRAY_SIZE VERTEX_ATTRIB_ARRAY_STRIDE VERTEX_ATTRIB_ARRAY_TYPE VERTEX_ATTRIB_ARRAY_NORMALIZED=886A VERTEX_ATTRIB_ARRAY_POINTER=8645
  VERTEX_ATTRIB_ARRAY_BUFFER_BINDING=889F IMPLEMENTATION_COLOR_READ_TYPE=8B9A IMPLEMENTATION_COLOR_READ_FORMAT LOW_FLOAT=8DF0 MEDIUM_FLOAT HIGH_FLOAT LOW_INT MEDIUM_INT HIGH_INT
  FRAMEBUFFER=8D40 RENDERBUFFER RGB8=8051 RGBA4=8056 RGB5_A1 RGBA8=8058 RGB565=8D62 DEPTH_COMPONENT16=81A5 STENCIL_INDEX8=8D48 DEPTH_STENCIL=84F9
  RENDERBUFFER_WIDTH=8D42 RENDERBUFFER_HEIGHT RENDERBUFFER_INTERNAL_FORMAT RENDERBUFFER_RED_SIZE=8D50 RENDERBUFFER_GREEN_SIZE RENDERBUFFER_BLUE_SIZE RENDERBUFFER_ALPHA_SIZE
  RENDERBUFFER_DEPTH_SIZE RENDERBUFFER_STENCIL_SIZE FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE=8CD0 FRAMEBUFFER_ATTACHMENT_OBJECT_NAME FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL
  FRAMEBUFFER_ATTACHMENT_TEXTURE_CUBE_MAP_FACE COLOR_ATTACHMENT0=8CE0 DEPTH_ATTACHMENT=8D00 STENCIL_ATTACHMENT=8D20 DEPTH_STENCIL_ATTACHMENT=821A NONE=0
  FRAMEBUFFER_COMPLETE=8CD5 FRAMEBUFFER_INCOMPLETE_ATTACHMENT FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT FRAMEBUFFER_INCOMPLETE_DIMENSIONS=8CD9 FRAMEBUFFER_UNSUPPORTED=8CDD
  FRAMEBUFFER_BINDING=8CA6 RENDERBUFFER_BINDING MAX_RENDERBUFFER_SIZE=84E8
  UNPACK_FLIP_Y_WEBGL=9240 UNPACK_PREMULTIPLY_ALPHA_WEBGL CONTEXT_LOST_WEBGL UNPACK_COLORSPACE_CONVERSION_WEBGL BROWSER_DEFAULT_WEBGL`.split("\n").join(" ").split(" ")) if (w) {
  const [k, v] = w.split("="); n = v === undefined ? n + 1 : parseInt(v, 16); def(proto, k, n); def(C, k, n); if (proto2) def(proto2.constructor, k, n); }
for (let i = 0; i < 32; i++) { def(proto, "TEXTURE" + i, 0x84C0 + i); def(C, "TEXTURE" + i, 0x84C0 + i); if (proto2) def(proto2.constructor, "TEXTURE" + i, 0x84C0 + i); }
const key = {}, illegal = k => { if (k !== key) throw new TypeError("Illegal constructor"); };
class WebGLActiveInfo { #a; constructor(k, a) { illegal(k); this.#a = a; } get name() { return this.#a[0]; } get size() { return this.#a[1]; } get type() { return this.#a[2]; } }
class WebGLShaderPrecisionFormat { #a; constructor(k, a) { illegal(k); this.#a = a; } get rangeMin() { return this.#a[0]; } get rangeMax() { return this.#a[1]; } get precision() { return this.#a[2]; } }
class WebGLContextEvent extends G.Event { #m; constructor(type, o = {}) { super(type, o); this.#m = String(o.statusMessage ?? ""); } get statusMessage() { return this.#m; } }
for (const [k, value] of O.entries({ WebGLActiveInfo, WebGLShaderPrecisionFormat, WebGLContextEvent })) O.defineProperty(G, k, { value, writable: true, configurable: true });
const EXT = { ANGLE_instanced_arrays: gl => ({ VERTEX_ATTRIB_ARRAY_DIVISOR_ANGLE: 0x88FE, drawArraysInstancedANGLE: (m, f, c, n) => own.arraysInstanced.call(gl, m, f, c, n),
    drawElementsInstancedANGLE: (m, c, t, o, n) => own.elementsInstanced.call(gl, m, c, t, o, n), vertexAttribDivisorANGLE: (i, d) => own.divisor.call(gl, i, d) }),
  OES_vertex_array_object: gl => ({ VERTEX_ARRAY_BINDING_OES: 0x85B5, createVertexArrayOES: () => own.createVertexArray.call(gl),
    bindVertexArrayOES: a => own.bindVertexArray.call(gl, a), deleteVertexArrayOES: a => own.deleteVertexArray.call(gl, a), isVertexArrayOES: a => own.isVertexArray.call(gl, a) }),
  EXT_blend_minmax: () => ({ MIN_EXT: 0x8007, MAX_EXT: 0x8008 }), EXT_shader_texture_lod: () => ({}),
  OES_standard_derivatives: () => ({ FRAGMENT_SHADER_DERIVATIVE_HINT_OES: 0x8B8B }), OES_element_index_uint: () => ({}),
  WEBGL_lose_context: gl => ({ loseContext() { own.lose.call(gl); }, restoreContext() { if (own.restore.call(gl, false)) G.setTimeout(() => {
    if (own.restore.call(gl, true)) gl.canvas.dispatchEvent(new WebGLContextEvent("webglcontextrestored")); }, 0); } }) }, exts = new WeakMap();
const overload = () => { throw new TypeError("Failed to execute on 'WebGLRenderingContext': No function was found that matched the signature provided."); };
const picture = (gl, f, a, p) => { if (p instanceof G.ImageData) return f.call(gl, ...a, p.data, p.width, p.height); if (G.ImageBitmap && p instanceof G.ImageBitmap) p = p.of;
  if (!(p instanceof G.HTMLImageElement || p instanceof G.HTMLCanvasElement)) overload(); f.call(gl, ...a, p, 0, 0); };
const methods = (o, from) => { for (const k of O.getOwnPropertyNames(from)) O.defineProperty(o, k, O.getOwnPropertyDescriptor(from, k)); };
methods(proto, {
  texImage2D(...a) { if (a.length >= 9) return own.texImage.apply(this, a); if (a.length !== 6) overload(); picture(this, own.picture, a.slice(0, 5), a[5]); },
  texSubImage2D(...a) { if (a.length >= 9) return own.texSubImage.apply(this, a); if (a.length !== 7) overload(); picture(this, own.subPicture, a.slice(0, 6), a[6]); },
  getActiveAttrib(...a) { const r = own.active.call(this, false, ...a); return r && new WebGLActiveInfo(key, r); },
  getActiveUniform(...a) { const r = own.active.call(this, true, ...a); return r && new WebGLActiveInfo(key, r); },
  getShaderPrecisionFormat(...a) { const r = own.precision.apply(this, a); return r && new WebGLShaderPrecisionFormat(key, r); },
  getContextAttributes() { const f = own.attributes.call(this); return f < 0 ? null : { alpha: !!(f & 1), antialias: false, depth: !!(f & 2), desynchronized: false,
    failIfMajorPerformanceCaveat: false, powerPreference: "default", premultipliedAlpha: !!(f & 16), preserveDrawingBuffer: !!(f & 32), stencil: !!(f & 4), xrCompatible: false }; },
  getSupportedExtensions() { const s = own.extensions.call(this); return lost.call(this) ? null : s.split(" "); },
  getExtension(name) { if (!arguments.length) throw new TypeError("1 argument required"); name = String(name).toLowerCase();
    const k = O.keys(EXT).find(e => e.toLowerCase() === name); if (!k || !own.extension.call(this, k)) return null;
    let m = exts.get(this); if (!m) exts.set(this, m = {}); return m[k] ??= EXT[k](this); },
  get drawingBufferColorSpace() { return "srgb"; }, set drawingBufferColorSpace(v) { }, get unpackColorSpace() { return "srgb"; }, set unpackColorSpace(v) { },
  makeXRCompatible() { return Promise.resolve(); } });
$.events(c => { const e = new WebGLContextEvent("webglcontextlost", { cancelable: true }); c.canvas.dispatchEvent(e); return e.defaultPrevented; });
$.typed((k, a) => k === 1 ? new G.Int32Array(a) : new G.Float32Array(a));
const GL = "\x01gl", num = (n, k, d) => { const v = parseInt(n.getAttribute(k), 10); return v >= 0 ? v : d; }, CP = G.HTMLCanvasElement.prototype, getWas = CP.getContext;
const flags = o => { o = o == null ? {} : O(o); const on = k => o[k] === undefined || !!o[k]; return (on("alpha") ? 1 : 0) | (on("depth") ? 2 : 0) | (o.stencil ? 4 : 0) | (on("premultipliedAlpha") ? 16 : 0) | (o.preserveDrawingBuffer ? 32 : 0); };
if (proto2) {
  for (const k of O.getOwnPropertyNames(proto)) if (k !== "constructor") O.defineProperty(proto2, k, O.getOwnPropertyDescriptor(proto, k));
  for (const [k, v] of O.entries({ VERTEX_ARRAY_BINDING: 0x85B5, VERTEX_ATTRIB_ARRAY_DIVISOR: 0x88FE })) { def(proto2, k, v); def(proto2.constructor, k, v); }
  methods(proto2, { createVertexArray: own.createVertexArray2, bindVertexArray: own.bindVertexArray2, deleteVertexArray: own.deleteVertexArray2,
    isVertexArray: own.isVertexArray2, drawArraysInstanced: own.arraysInstanced, drawElementsInstanced: own.elementsInstanced, vertexAttribDivisor: own.divisor });
}
const makeContext = (what, n, o, two = false) => {
  const c = n[GL]; if (what) { if (c) $.size(c, num(n, "width", 300), num(n, "height", 150)); return; } if (c) return c;
  const d = $.context(n, num(n, "width", 300), num(n, "height", 150), flags(o) | (two ? 64 : 0)); if (!d) return null; O.defineProperty(n, GL, { value: d }); O.defineProperty(d, "canvas", { value: n, enumerable: true }); return d;
};
O.defineProperty(CP, "getContext", { value: function getContext(kind, o) { kind = String(kind);
  const two = kind === "webgl2"; if (two || kind === "webgl" || kind === "experimental-webgl") {
    if (this["\x012d"] || (two && !proto2)) return null;
    const c = this[GL]; if (c && (two !== (proto2 !== null && c instanceof proto2.constructor))) return null;
    return makeContext(0, this, o, two);
  } return this[GL] ? null : getWas.call(this, kind, o); }, writable: true, configurable: true });
return makeContext;
})
}TEXT

\ --- with the page ---
: CTX-GONE  ( n -- ) ENTRY DUP 4 + @ ?DUP IF WG-GONE THEN  DUP C + @ ?DUP IF K-GONE THEN  20 ERASE ;
: LOC-GONE  ( n -- ) LOC-AT 0 OVER ! 0 SWAP 4 + ! ;
: GONE1 1 LET-GO ;  : GONE2 2 LET-GO ;  : GONE3 3 LET-GO ;  : GONE4 4 LET-GO ;  : GONE5 5 LET-GO ;  : GONE6 6 LET-GO ;  : GONE7 7 LET-GO ;  : GONE8 8 LET-GO ;
: GL-CLASSES ( -- )
  0 S" WebGLRenderingContext" HOST-CLASS C-GL !  0 C-GL2 !
  WG-WEBGL2? IF 0 S" WebGL2RenderingContext" HOST-CLASS C-GL2 ! THEN
  0 S" WebGLUniformLocation" HOST-CLASS C-LOC !  0 S" WebGLObject" HOST-CLASS >R
  R@ S" WebGLBuffer" HOST-CLASS  R@ S" WebGLTexture" HOST-CLASS  R@ S" WebGLShader" HOST-CLASS  R@ S" WebGLProgram" HOST-CLASS
  R@ S" WebGLFramebuffer" HOST-CLASS  R@ S" WebGLRenderbuffer" HOST-CLASS  R@ S" WebGLVertexArrayObjectOES" HOST-CLASS  7 FOR R@ 4 * C-OBJECTS + ! NEXT
  C-GL2 @ IF R@ S" WebGLVertexArrayObject" HOST-CLASS C-OBJECTS 20 + ! THEN R> DROP
  GL-LIB C-GL @ CLASS-PROTO DROP INSTALL  ['] SAME-LIFE ['] CTX-GONE C-GL @ CLASS-LIFE  ['] SAME-LIFE ['] LOC-GONE C-LOC @ CLASS-LIFE
  ['] SAME-LIFE ['] GONE1 1 CLASS# CLASS-LIFE  ['] SAME-LIFE ['] GONE2 2 CLASS# CLASS-LIFE  ['] SAME-LIFE ['] GONE3 3 CLASS# CLASS-LIFE
  ['] SAME-LIFE ['] GONE4 4 CLASS# CLASS-LIFE  ['] SAME-LIFE ['] GONE5 5 CLASS# CLASS-LIFE  ['] SAME-LIFE ['] GONE6 6 CLASS# CLASS-LIFE
  ['] SAME-LIFE ['] GONE7 7 CLASS# CLASS-LIFE
  C-GL2 @ IF ['] SAME-LIFE ['] CTX-GONE C-GL2 @ CLASS-LIFE  ['] SAME-LIFE ['] GONE8 8 CLASS# CLASS-LIFE THEN ;
VARIABLE GL-DRAWERS   VARIABLE GL-DRAWN   VARIABLE GL-PIXELS   VARIABLE GL-END
: FORGET-GL ( -- ) OPEN? @ -1 = IF WG-TIDY THEN  0 OPEN? !  GLS MOST-GL 20 * ERASE  LATE-K MOST-GL 4 * ERASE  0 #LOCS !  0 #ORPHANS !  0 EVENTS !  0 TYPED ! ;
: GL-BEGINS ( -- ) \ with a page that has scripts
  GL-DRAWERS @ EXECUTE  FORGET-GL  WEBGL-ROOM @ 0= IF EXIT THEN  GL-CLASSES
  GL-JS DUP 4 + SWAP @ ['] JS-RUN WITH-SCRIPT 0= IF COMPLAINED EXIT THEN
  JUNDEF NEW-OBJECT GL-ROOT OVER INSTALL O>V >JS  C-GL @ CLASS-PROTO >JS  C-GL2 @ ?DUP IF CLASS-PROTO ELSE NULL THEN >JS
  3 ['] JS-CALL WITH-SCRIPT 0= IF COMPLAINED EXIT THEN  JS> KEEP S" webgl" +CONTEXT ;
: TELL-LOST ( e -- ) \ once: the event, and its context goes
  DUP 10 + @ 1 AND IF DROP EXIT THEN  DUP 10 + DUP @ 1 OR SWAP !  DUP 4 + @ ?DUP IF WG-GONE THEN  0 OVER 4 + !
  EVENTS @ 0= IF DROP EXIT THEN  EVENTS @ KEPT >JS JUNDEF  DUP DUP GL-CLASS SWAP ENTRY# SWAP HOST >JS
  1 ['] JS-CALL WITH-SCRIPT IF JS> TRUTH IF DUP 10 + DUP @ 2 OR SWAP ! THEN ELSE COMPLAINED THEN DROP ;
\ Each frame is copied into the canvas's pixels, as the page's other pictures, and its lines of the glass are painted again: 4 MB
\ for a canvas of 1008 x 1008, in 26 ms, and as long again for the tiles. Unless gltiles.fth draws the frame from the GPU's memory
\ itself (GL-DIRECT and 'DIRECT): then the copy waits until a script wants the pixels, for drawImage, createPattern or texImage2D
VARIABLE GL-DIRECT   0 GL-DIRECT !    \ -1: may it be drawn straight
: NOT-DIRECT ( -- f ) 0 ;   VARIABLE 'DIRECT   ' NOT-DIRECT 'DIRECT !     \ ( -- f ) with the viewer that runs now?
: DIRECT?   ( -- f ) GL-DIRECT @ IF 'DIRECT @ EXECUTE ELSE 0 THEN ;
: ANY-ENTRY ( e -- f ) DROP -1 ;  VARIABLE 'DIRECT-ENTRY  ' ANY-ENTRY 'DIRECT-ENTRY !
: DIRECT-ENTRY? ( e -- f ) DIRECT? IF 'DIRECT-ENTRY @ EXECUTE ELSE DROP 0 THEN ;
: COPY-BACK ( e -- ) \ the frame into the canvas's pixels
  0 OVER LATE-K' !  DUP 4 + @ ?DUP 0= IF DROP EXIT THEN  WG-ON
  DUP C + @ ?DUP IF
    DUP >R K-PIXELS * 4 * DUP WG-SIZE? * 4 * = IF
      2PICK 4 + @ WG-PIXELS
      DUP 8 + @ 1 AND 0= R@ @ 0<> AND IF
        R@ @ @ FF000000 U< 0= IF R@ K-MARK-OPAQUE ELSE R@ K-UNOPAQUE THEN
      ELSE R@ K-UNOPAQUE THEN
    ELSE 2DROP R@ K-UNOPAQUE THEN R> DROP
  THEN DROP ;
: FLUSH-DETACHED? ( -- lost? )
  WG-IDLE-ACTION DUP 1 = IF DROP 0 EXIT THEN
  IF
    WG-FLUSH WG-REMEMBER-FLUSH IF 0 ELSE WG-LOST? THEN EXIT
  THEN
  WG-LOST? IF -1 EXIT THEN WG-FLUSH WG-REMEMBER-FLUSH DROP 0 ;
: SHOW      ( e -- ) \ what was drawn in this turn
  DUP @ 0= IF DROP EXIT THEN  DUP 4 + @ ?DUP 0= IF TELL-LOST EXIT THEN  WG-ON
  \ A detached preserving canvas has no compositor consumer. The live
  \ drawing buffer stays readable, and can become a frame if attached later.
  DUP @ LAID-AT 0< OVER 8 + @ 20 AND 0<> AND IF
    FLUSH-DETACHED? IF TELL-LOST ELSE DROP THEN EXIT
  THEN
  WG-LOST? IF TELL-LOST EXIT THEN
  DUP 4 + @ WG-FRAME 0= IF DROP EXIT THEN
  DUP @ LAID-AT 0< IF -1 SWAP LATE-K' ! EXIT THEN
  DUP DIRECT-ENTRY? IF FPS-ENABLED @ IF DUP @ FPS-CANVAS-BOX IF 2 FPS-CANVAS THEN THEN
    -1 SWAP LATE-K' !  -1 MORE ! EXIT THEN
  DUP COPY-BACK  @ CANVAS-NEW ;
: GL-SHOWN  ( -- ) GL-DRAWN @ EXECUTE  OPEN? @ -1 = 0= IF EXIT THEN  MOST-GL FOR R@ 1- ENTRY SHOW NEXT  RETRY ;
: LAID-E    ( n -- e | 0 ) \ the painter numbers the nodes of the tree that is laid out, the entries keep handles
  MOST-GL FOR R@ 1- ENTRY 2DUP @ LAID-AT = IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;
: GL-PIXELS? ( n -- a w h | 0 ) \ for a script copied first if they are behind; the compositor handles direct canvases
  SOURCING @ 0 SOURCING ! SWAP  DUP LAID-E ?DUP 0= IF NIP GL-PIXELS @ EXECUTE EXIT THEN  NIP                ( asked e )
  SWAP IF DUP LATE-K' @ IF DUP COPY-BACK THEN
  ELSE \ Do not paint a second, possibly stale copy under a transparent GPU layer.
    DUP DIRECT-ENTRY? IF DUP 4 + @ ?DUP IF WG-IMAGE IF DROP 0 EXIT THEN THEN THEN
    DUP LATE-K' @ IF DUP COPY-BACK THEN
  THEN
  C + @ DUP IF K-PIXELS DUP 0= IF 2DROP DROP 0 THEN THEN ;
: GL-SOURCE ( node -- a w h | 0 )
  NODE-E ?DUP 0= IF 0 EXIT THEN
  DUP 4 + @ 0= IF DROP 0 EXIT THEN
  DUP COPY-BACK C + @ ?DUP IF DUP K-OPAQUE? 2D-SRC-OPAQUE ! CANVAS-SOURCE-PIXELS ELSE 0 THEN ;
' GL-SOURCE 'GL-SOURCE !
: GL-ENDS   ( -- ) GL-END @ EXECUTE  FORGET-GL ;
'DRAWERS @ GL-DRAWERS !   ' GL-BEGINS 'DRAWERS !   'DRAWN @ GL-DRAWN !   ' GL-SHOWN 'DRAWN !
'PIXELS @ GL-PIXELS !   ' GL-PIXELS? 'PIXELS !   'DOM-END @ GL-END !   ' GL-ENDS 'DOM-END !
DECIMAL
