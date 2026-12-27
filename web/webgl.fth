\ webgl.fth: WebGL 1 as Forth words, on the phone's GPU: over glslgpu.fth and gpu.fth. In web-os/sys/webgl.fth the same words
\ are the page's own WebGL. For scripts, but there is nothing of JavaScript here: who binds it makes the objects.
\ Objects are handles, numbers that no address can be made of; 0 is null. Each is checked: kind, context, still there. A wrong
\ one is INVALID_OPERATION, as every other wrong use sets the error that the standard names, and does nothing else.
\ ~ are the bits of a 32-bit float; all other numbers are whole: the constants of WebGL, sizes, places; booleans 0 or not 0.
\ Data is a u, bytes in our memory that the caller has checked; text is a u, too. a = 0: no data, u zeros instead.
\
\ --- contexts, for who shows the page ---
\   WG-OPEN ( a n -- ok? )       once, after GPU-OPEN (GL-OPEN): a n is memory for shaders and tables, 400000 bytes or more.
\                                All contexts of before are gone. Also after the GPU was opened again: until then they are lost
\   WG-WEBGL2? ( -- f )          0 here; web-os may offer a native WebGL 2 context.
\   WG-NEW ( w h flags -- c | 0 )  a context. flags as in getContext: 1 alpha 2 depth 4 stencil 10 premultipliedAlpha
\                                20 preserveDrawingBuffer; the usual is 13. antialias (8) we have not. This also does WG-ON
\   WG-ON ( c -- )               all words further down are for this one; cheap     WG-GONE ( c -- )  the canvas is gone
\   WG-SIZE ( w h -- )           canvas.width or height was set: empty again; smaller than that if there is no room
\   WG-SIZE? ( -- w h )          drawingBufferWidth and Height
\   WG-FRAME ( c -- new? )       when the script's turn is over (requestAnimationFrame or another): what it drew becomes the
\                                picture, if it drew; and the next one starts empty, but with preserveDrawingBuffer
\   WG-IMAGE ( c -- image | 0 )  the picture for GL-USE, RECTANGLE of tiles.fth, no copy: colors times alpha. Its lowest line is
\                                the first: v goes from 1 at the top to 0. Ask again after each WG-FRAME: there are two
\   WG-PIXELS ( to bytes c -- )  the same as w * h * 4 bytes R G B A, the highest line first: for toDataURL, drawImage, the
\                                canvas mode; waits for the GPU. bytes: the room at to; too little is error 502, nothing is written
\   WG-TIDY ( -- )               when a page is closed: all contexts, textures and shaders go
\   WG-ASIDE                     the glass can be drawn at any time between two words here: CLEAR of gpu.fth notices
\
\ --- results that are more than a number ---
\ getParameter and its like answer ( -- kind n ), n numbers at WG-ANSWER: kind 0 null, 1 whole, 2 ~, 3 boolean, 4 text (n
\ bytes there), 5 handle; +10: a list of n (Int32Array, Float32Array, an array of booleans), else n is 1
\
\ --- the calls, named and with arguments as in WebGL ---
\   WG-CREATEBUFFER WG-CREATETEXTURE WG-CREATEPROGRAM WG-CREATEFRAMEBUFFER WG-CREATERENDERBUFFER ( -- h )  WG-CREATESHADER ( type -- h )
\   WG-DELETE ( h kind -- )      kind 1 buffer 2 texture 3 shader 4 program 5 framebuffer 6 renderbuffer 7 vertex array
\   WG-LET-GO ( h kind -- gone? )  nobody knows this object any more: as WG-DELETE, but 0 and nothing if it is bound or part of
\                                a framebuffer; ask again then. Whichever context is on
\   WG-IS? ( h kind -- f )       isBuffer ..; as there, an object that was never bound is none
\   WG-KIND? ( h -- kind | 0 )    what h is, in any context; 0: nothing any more   WG-ERROR! ( code -- )  the script did wrong
\   WG-BINDBUFFER WG-BINDTEXTURE WG-BINDFRAMEBUFFER WG-BINDRENDERBUFFER ( target h -- )   WG-ACTIVETEXTURE ( unit -- )
\   WG-BUFFERDATA ( target a u usage -- )   WG-BUFFERSUBDATA ( target offset a u -- )
\   WG-PIXELSTOREI ( name n -- )
\   WG-TEXIMAGE2D ( target level inner w h border format type a u -- )           a = 0: null
\   WG-TEXSUBIMAGE2D ( target level x y w h format type a u -- )
\   WG-TEXPICTURE ( target level inner format type a w h premul? -- )  from a picture, canvas or ImageData: R G B A, the
\   WG-TEXSUBPICTURE ( target level x y format type a w h premul? -- )   highest line first; premul?: colors are times alpha. They read w * h * 4 bytes at a: the caller knows that so many are there
\   WG-COPYTEXIMAGE2D ( target level inner x y w h border -- )   WG-COPYTEXSUBIMAGE2D ( target level tx ty x y w h -- )
\   WG-TEXPARAMETER ( target name n -- )       texParameteri; for texParameterf make the float whole
\   WG-GENERATEMIPMAP ( target -- )
\   WG-SHADERSOURCE ( h a u -- ) WG-COMPILESHADER ( h -- ) WG-ATTACHSHADER WG-DETACHSHADER ( program shader -- ) WG-LINKPROGRAM
\   WG-USEPROGRAM WG-VALIDATEPROGRAM ( h -- )     WG-SOURCE? WG-SHADERLOG WG-PROGRAMLOG ( h -- a u )
\   WG-SHADER? ( h name -- kind n )  getShaderParameter    WG-PROGRAM? ( h name -- kind n )  getProgramParameter
\   WG-ATTACHED ( program -- kind n )  15, the handles
\   WG-ACTIVEUNIFORM WG-ACTIVEATTRIB ( program i -- a u size type )  u = 0: null
\   WG-BINDATTRIBLOCATION ( program n a u -- )  WG-ATTRIBLOCATION ( program a u -- n | -1 )
\   WG-UNIFORMLOCATION ( program a u -- l | -1 )   l is a number for WG-UNIFORM; it dies with the next WG-LINKPROGRAM
\   WG-UNIFORM ( program l a n kind -- )       n cells at a. kind: 1 to 4 for uniform1f .. uniform4fv, 11 to 14 for uniform1i ..
\                                uniform4iv, 22 23 24 for uniformMatrix2fv ..; program: the one that l was asked from
\   WG-UNIFORM? ( program l -- kind n )        getUniform
\   WG-ENABLEARRAY WG-DISABLEARRAY ( i -- )    WG-VERTEXATTRIB ( i ~x ~y ~z ~w -- )
\   WG-ATTRIBPOINTER ( i size type normalized? stride offset -- )    WG-ATTRIBDIVISOR ( i n -- )
\   WG-ATTRIB? ( i name -- kind n )            getVertexAttrib, with the offset, too
\   WG-ENABLE WG-DISABLE ( cap -- ) WG-ENABLED? ( cap -- f )
\   WG-BLENDCOLOR WG-CLEARCOLOR ( ~r ~g ~b ~a -- ) WG-BLENDEQUATION ( rgb alpha -- ) WG-BLENDFUNC ( srgb drgb salpha dalpha -- )
\   WG-CLEARDEPTH ( ~ -- ) WG-CLEARSTENCIL ( n -- ) WG-COLORMASK ( r g b a -- ) WG-DEPTHMASK ( f -- ) WG-DEPTHFUNC ( func -- )
\   WG-DEPTHRANGE ( ~near ~far -- ) WG-CULLFACE WG-FRONTFACE ( mode -- ) WG-LINEWIDTH ( ~ -- ) WG-POLYGONOFFSET ( ~factor ~units -- )
\   WG-STENCILFUNC ( face func ref mask -- ) WG-STENCILMASK ( face mask -- ) WG-STENCILOP ( face fail zfail zpass -- )
\   WG-SCISSOR WG-VIEWPORT ( x y w h -- )      WG-HINT ( target mode -- )  WG-SAMPLECOVERAGE ( ~ f -- )
\                                face: 404 408 or both; stencilFunc and its like without a face: both
\   WG-RENDERBUFFERSTORAGE ( target format w h -- ) WG-FRAMEBUFFERRENDERBUFFER ( target attachment rtarget h -- )
\   WG-FRAMEBUFFERTEXTURE2D ( target attachment textarget h level -- )  WG-CHECKFRAMEBUFFERSTATUS ( target -- n )
\   WG-CLEAR ( mask -- )  WG-DRAWARRAYS ( mode first n instances -- )  WG-DRAWELEMENTS ( mode n type offset instances -- )
\                                instances: 1 but for the calls of ANGLE_instanced_arrays
\   WG-FLUSH WG-FINISH ( -- )    WG-READPIXELS ( x y w h format type to u -- )  u: the bytes at to; waits for the GPU
\   WG-GETERROR ( -- n )         WG-LOST? ( -- f )  isContextLost
\   WG-GETPARAMETER ( name -- kind n )  WG-TEXPARAMETER? ( target name -- kind n )  WG-BUFFER? ( target name -- kind n )
\   WG-RENDERBUFFER? ( target name -- kind n )  WG-ATTACHMENT? ( target attachment name -- kind n )
\   WG-EXTENSION ( a u -- f )    getExtension: is it there? It is on from then. WG-EXTENSIONS ( -- a u ) all names, spaces between:
\                                OES_element_index_uint OES_standard_derivatives ANGLE_instanced_arrays WEBGL_lose_context
\                                OES_vertex_array_object EXT_blend_minmax EXT_shader_texture_lod;
\   WG-CREATEVERTEXARRAY ( -- h ) WG-BINDVERTEXARRAY ( h -- ) OES_vertex_array_object, with 0 the default array.
\                                WG-LOSE ( -- ) is its loseContext.
\ How a script's values become these numbers is the caller's matter: a long is mod 2^32, a float rounded to 32 bits.
\ Here:  WG-PRECISION ( kind -- min max bits )  getShaderPrecisionFormat, kind 8DF0 to 8DF5
\ Not as others do: no antialiasing; textures are R G B A bytes inside whatever the format; a level of a texture that does not
\ fit to level 0 makes it forget the others; more textures units than 10 or textures in vertex shaders there are none;
\ all declared uniforms are active; a framebuffer needs a colour. A picture that would take the GPU seconds is not drawn: 505.
\
\ Hostile are all numbers and all data. Each index is held against the vertices of its buffer before the GPU sees it, and what
\ it can see is only its own memory: its page table is out of its reach. An object: 100 bytes, see OBJECT.
HEX  NATIVE-ON
\ ( n a bytes -- ) a cell again and again: dup v0.4s,w0; str q0,[x1],#16 ..
CODE WIPE
  B84046E1 B84046E0 4E040C00 8B010281 710042D6 54000063 3C810420 17FFFFFD 310042D6 54000080 B8004420 710012D6 54FFFFC8 B84046F6 ;
\ ( a n shift -- max ) umax of 16 bytes at a time, as 16, 8 or 4 numbers; umaxv; the last ones singly. shift: 0 bytes, 1 of 16 bits, 2 of 32
CODE BIGGEST
  B84046E1 B84046E0 8B000280 52800002 1AD62021 4F000401 71004021 54000143 3CC10400 34000096 370800B6 6E606421 17FFFFFA
  6E206421 17FFFFF8 6EA06421 17FFFFF6 11004021 340001C1 340000B6 370800F6 78402403 51000821 14000006 38401403 51000421
  14000003 B8404403 51001021 6B02007F 1A828062 17FFFFF3 34000096 370800B6 6E70A820 14000004 6E30A820 14000002 6EB0A820
  1E260003 6B02007F 1A828076 ;
\ ( from to pixels -- ) ldrh w2,[x0],#2; ldrb w4,[x0],#1; orr w2,w2,w4,lsl #16; orr w2,w2,#ff000000; str w2,[x1],#4 ..
CODE RGB>RGBA
  28C102E1 8B000280 8B010281 52BFE003 710006D6 540000E3 78402402 38401404 2A044042 2A030042 B8004422 17FFFFF9 B84046F6 ;

\ --- arguments and errors. A word for others takes its arguments off the stack; what it calls finds them as P1 .. PA,
\ and may leave with a THROW of the standard's number ---
40 BUFFER ARG   : ARGS ( x1 .. xn n -- ) FOR R@ 2 LSHIFT ARG + ! NEXT ;
: P1 ARG 4 + @ ;   : P2 ARG 8 + @ ;   : P3 ARG C + @ ;   : P4 ARG 10 + @ ;  : P5 ARG 14 + @ ;
: P6 ARG 18 + @ ;  : P7 ARG 1C + @ ;  : P8 ARG 20 + @ ;  : P9 ARG 24 + @ ;  : PA ARG 28 + @ ;
VARIABLE CTX   0 CTX !               \ the state of the context that is on, or 0
: S@       ( field -- n ) CTX @ + @ ;       : S! ( n field -- ) CTX @ + ! ;   : S. ( field -- a ) CTX @ + ;
VARIABLE AT#   0 AT# !
: CELLS:   ( n "name" -- ) AT# @ CONSTANT  2 LSHIFT AT# +! ;
\ state: from 0 on what starts as START-AS says, the rest 0
2 CELLS: .WH   1 CELLS: .FLAGS   1 CELLS: .GONE   1 CELLS: .ERROR   1 CELLS: .DREW   1 CELLS: .EMPTY   1 CELLS: .FRONT
1 CELLS: .TIMES   1 CELLS: .Z-AT   2 CELLS: .C-AT   10 CELLS: .PICTURE   1 CELLS: .EXT   1 CELLS: .ID
1 CELLS: .SNAP-BACK   1 CELLS: .SNAP-FRONT
AT# @ CONSTANT .STATE
4 CELLS: .CLEAR-C   1 CELLS: .CLEAR-Z   1 CELLS: .CLEAR-S   4 CELLS: .MASK   1 CELLS: .Z-MASK   1 CELLS: .Z-FUNC   2 CELLS: .RANGE
4 CELLS: .BLEND-C   2 CELLS: .BLEND-EQ   4 CELLS: .BLEND-F   1 CELLS: .CULL   1 CELLS: .FACE   1 CELLS: .LINE   2 CELLS: .OFFSET
3 CELLS: .S-FUNC   3 CELLS: .S-FUNC2   2 CELLS: .S-MASK   3 CELLS: .S-OP   3 CELLS: .S-OP2   2 CELLS: .HINT   2 CELLS: .COVER
1 CELLS: .IN-ALIGN   1 CELLS: .OUT-ALIGN   1 CELLS: .FLIP   1 CELLS: .TIMES-A   1 CELLS: .COLORS
4 CELLS: .SCISSOR   4 CELLS: .VIEW   9 CELLS: .ON   1 CELLS: .UNIT   1 CELLS: .VERTICES   1 CELLS: .INDICES   1 CELLS: .TARGET   1 CELLS: .RB
1 CELLS: .PROGRAM   20 CELLS: .TEXTURES   C0 CELLS: .ARRAYS
1 CELLS: .VAO   1 CELLS: .VAO-LIST   81 CELLS: .DEFAULT-VAO
AT# @ CONSTANT STATE#
1.0 CONSTANT ONE
CREATE START-AS                      \ field, how many, what
  .CLEAR-Z , 1 , ONE ,  .MASK , 5 , 1 ,  .Z-FUNC , 1 , 201 ,  .RANGE 4 + , 1 , ONE ,  .BLEND-EQ , 2 , 8006 ,  .BLEND-F , 1 , 1 ,
  .BLEND-F 8 + , 1 , 1 ,  .CULL , 1 , 405 ,  .FACE , 1 , 901 ,  .LINE , 1 , ONE ,  .S-FUNC , 1 , 207 ,  .S-FUNC 8 + , 1 , -1 ,
  .S-FUNC2 , 1 , 207 ,  .S-FUNC2 8 + , 1 , -1 ,  .S-MASK , 2 , -1 ,  .S-OP , 6 , 1E00 ,  .HINT , 2 , 1100 ,  .COVER , 1 , ONE ,
  .IN-ALIGN , 2 , 4 ,  .COLORS , 1 , 9244 ,  .ON 14 + , 1 , 1 ,  0 , 0 , 0 ,

VARIABLE DEAD                        \ the GPU did not end
: ERR      ( code -- ) .ERROR S@ IF DROP ELSE .ERROR S! THEN ;
: ?E       ( f code -- ) SWAP IF THROW ELSE DROP THEN ;
: ?ENUM    ( f -- ) 500 ?E ;   : ?VALUE ( f -- ) 501 ?E ;   : ?OP ( f -- ) 502 ?E ;
: WG-ALIVE? ( -- f )                 \ a status sample, without consuming or creating errors
  CTX @ IF .GONE S@ DEAD @ OR 0= .TIMES S@ OPENED# @ = AND ELSE 0 THEN ;
: LOST?    ( -- f )                  \ and tells it once, as an error
  CTX @ 0= IF -1 EXIT THEN  .GONE S@ IF -1 EXIT THEN
  DEAD @  .TIMES S@ OPENED# @ = 0= OR DUP IF 0 .ERROR S! 9242 ERR 1 .GONE S! THEN ;
: CAUGHT   ( n -- ) DUP 500 - 7 U< OVER 9242 = OR IF ERR ELSE THROW THEN ;
: GUARD    ( xt -- ) LOST? IF DROP ELSE CATCH ?DUP IF CAUGHT THEN THEN ;
: GUARD1   ( xt -- n ) LOST? IF DROP 0 ELSE CATCH ?DUP IF CAUGHT 0 THEN THEN ;
: GUARD2   ( xt -- n1 n2 ) LOST? IF DROP 0 0 ELSE CATCH ?DUP IF CAUGHT 0 0 THEN THEN ;
: IN-LIST? ( n list -- i | -1 )      \ a list ends with 0
  0 BEGIN 2DUP 2 LSHIFT + @ ?DUP WHILE 3 PICK = IF NIP NIP EXIT THEN 1+ REPEAT 2DROP DROP -1 ;
: ?LISTED  ( n list -- i ) IN-LIST? DUP 0< ?ENUM ;

\ --- memory that the GPU sees: WIDE-ROOM in pages of 1000. What it may still read or write is given back later ---
VARIABLE TABLES                      \ of WG-OPEN: objects, a byte for each page, LATE, states, a line of pixels
: PAGE-MAP ( -- a ) TABLES @ 100000 + ;   : LATE. ( i -- a ) C * TABLES @ 104000 + + ;   : STATES ( -- a ) TABLES @ 107000 + ;
: ONE-LINE ( -- a ) TABLES @ 10F000 + ;
113000 CONSTANT TABLES#
VARIABLE LATE-FIRST   VARIABLE LATE#   VARIABLE NEXT-PAGE
VARIABLE WG-RECYCLE-PAGE VARIABLE WG-RECYCLE-END
VARIABLE LOAD   \ estimated operations still in flight, >> A
VARIABLE LOAD-FENCE   VARIABLE LOAD-COVERED   \ the work up to the last presentation fence
: PAGES    ( bytes -- n ) FFF + C RSHIFT 1 MAX ;
: DUE      ( -- fence ) FENCE# @ 1+ ;         \ the number that comes after all that we have said so far
: SETTLED? ( fence -- f ) GPU-NOTE @ SWAP - 0< 0= ;
CODE PIXEL-BARRIER D5033F9F ;
: WAIT-THROUGH ( fence -- )
  TICKS BEGIN OVER SETTLED? 0= WHILE TICKS OVER - HZ 2 LSHIFT U< 0= IF 2DROP -1 DEAD ! 9242 THROW THEN REPEAT 2DROP PIXEL-BARRIER ;
: WAIT-ALL ( -- )
  FENCE FENCE# @ WAIT-THROUGH 0 LOAD ! 0 LOAD-COVERED ! ;
: SUBMITTED? ( fence -- f ) FENCE# @ SWAP - 0< 0= ;
: WAIT-FOR ( fence -- ) SETTLED? 0= IF WAIT-ALL THEN ;
: MARK-PAGES ( page n f -- ) ROT PAGE-MAP + ROT FOR 2DUP C! 1+ NEXT 2DROP ;
: WG-RECYCLE ( page n -- )
  OVER WG-RECYCLE-END @ = IF WG-RECYCLE-END +! DROP
  ELSE OVER + WG-RECYCLE-END ! WG-RECYCLE-PAGE ! THEN ;
: SWEEP    ( -- )
  \ Retirement fences are queued in submission order. Read completion
  \ once and release the prefix covered by that snapshot.
  LATE# @ 0= IF EXIT THEN GPU-NOTE @
  BEGIN
    LATE-FIRST @ LATE. DUP 8 + @ 2 PICK SWAP - 0< IF 2DROP EXIT THEN
    DUP @ SWAP 4 + @ 2DUP 0 MARK-PAGES WG-RECYCLE
    LATE-FIRST @ 1+ 3FF AND LATE-FIRST ! -1 LATE# +!
    LATE# @ 0=
  UNTIL DROP ;
: GIVE-BACK ( a bytes -- )
  OVER 0= IF 2DROP EXIT THEN
  LATE# @ 400 U< 0= IF WAIT-ALL SWEEP LATE# @ 400 U< 0= 505 ?E THEN
  LATE-FIRST @ LATE# @ + 3FF AND LATE. >R
  PAGES R@ 4 + ! WIDE-ROOM - C RSHIFT R@ ! DUE R> 8 + ! 1 LATE# +! ;
: WG-COLOR-XT ( a u -- xt | 0 ) FIND ?DUP IF 4 + @ THEN ;
S" GPU-COLOR-AREA" WG-COLOR-XT CONSTANT COLOR-AREA-XT
S" GPU-COLOR-CLEAN" WG-COLOR-XT CONSTANT COLOR-CLEAN-XT
S" GPU-COLOR-INVALIDATE" WG-COLOR-XT CONSTANT COLOR-INVALIDATE-XT
VARIABLE COLOR-AREA VARIABLE COLOR-END VARIABLE COLOR-SLOT
VARIABLE COLOR-OWNER VARIABLE COLOR-REUSE
VARIABLE WG-CACHED-COLORS -1 WG-CACHED-COLORS !
: RESERVE-COLORS ( -- )
  0 COLOR-AREA ! 0 COLOR-END ! 0 COLOR-SLOT ! 0 COLOR-OWNER ! 0 COLOR-REUSE !
  COLOR-AREA-XT 0= COLOR-CLEAN-XT 0= OR COLOR-INVALIDATE-XT 0= OR IF EXIT THEN
  COLOR-AREA-XT EXECUTE ?DUP 0= IF DROP EXIT THEN
  2DUP + COLOR-END ! DUP 1 RSHIFT COLOR-SLOT ! OVER COLOR-AREA !
  C RSHIFT SWAP WIDE-ROOM - C RSHIFT SWAP 1 MARK-PAGES ;
: READ-CACHED-COLOR ( a bytes -- )
  OVER COLOR-AREA @ COLOR-END @ WITHIN COLOR-AREA @ 0= 0= AND IF COLOR-INVALIDATE-XT EXECUTE ELSE 2DROP THEN ;
: LAST-USED ( n page -- page' | -1 ) \ the last of these pages that is in use
  SWAP BEGIN DUP WHILE 1- 2DUP + PAGE-MAP + C@ IF + EXIT THEN REPEAT 2DROP -1 ;
: FREE-RUN ( n page -- page' | -1 )  \ n free ones, from there on
  BEGIN 2DUP + 4001 < WHILE  2DUP LAST-USED DUP 0< IF DROP NIP EXIT THEN  NIP 1+ REPEAT 2DROP -1 ;
: FIND-RUN ( n -- page | -1 ) DUP NEXT-PAGE @ FREE-RUN DUP 0< IF DROP 0 FREE-RUN ELSE NIP THEN ;
: WG-CLAIM-PAGES ( n page -- a )
  2DUP SWAP 1 MARK-PAGES NIP C LSHIFT WIDE-ROOM + ;
: WG-FIND-ROOM ( n -- a )
  DUP FIND-RUN DUP 0< IF DROP WAIT-ALL SWEEP DUP FIND-RUN THEN DUP 0< 505 ?E
  2DUP + NEXT-PAGE ! WG-CLAIM-PAGES ;
: WG-ROOM-PAGES ( bytes -- n )
  DUP 1- WIDE-ROOM# U< 0= 505 ?E PAGES SWEEP ;
: ROOM ( bytes -- a ) WG-ROOM-PAGES WG-FIND-ROOM ;
: WG-RECYCLED ( n -- page | -1 )
  \ A recent contiguous run keeps streaming allocations near pages that
  \ were just in use. An ordinary allocation can still claim that run.
  DUP WG-RECYCLE-PAGE @ + WG-RECYCLE-END @ > IF DROP -1 EXIT THEN
  WG-RECYCLE-PAGE @ 2DUP LAST-USED 0< 0= IF
    2DROP 0 WG-RECYCLE-PAGE ! 0 WG-RECYCLE-END ! -1 EXIT
  THEN 2DUP + WG-RECYCLE-PAGE ! NIP ;
: WG-BUFFER-ROOM ( bytes -- a )
  WG-ROOM-PAGES DUP WG-RECYCLED DUP 0< IF DROP WG-FIND-ROOM ELSE WG-CLAIM-PAGES THEN ;

\ --- objects: 0 kind 4 whose 8 its handle C was it bound, 10 .. see each kind ---
VARIABLE OBJ>
: OBJ      ( handle -- a ) FFF AND 8 LSHIFT TABLES @ + ;
: LIVE     ( h kind -- a | 0 )
  SWAP DUP 0= IF 2DROP 0 EXIT THEN  DUP OBJ  DUP 8 + @ ROT =  OVER @ 3 PICK = AND  OVER 4 + @ CTX @ = AND IF NIP ELSE 2DROP 0 THEN ;
: OBJECT   ( h kind -- a ) LIVE DUP 0= ?OP ;
: MAKE     ( kind -- a )
  1000 BEGIN DUP 0= 505 ?E  OBJ> @ 1+ FFF AND DUP OBJ> !  DUP 0= SWAP OBJ @ OR WHILE 1- REPEAT DROP
  OBJ> @ OBJ >R  R@ 8 + @ FFFFF000 AND 1000 + 7FFFFFFF AND OBJ> @ OR  R@ 100 ERASE  R@ 8 + !  CTX @ R@ 4 + !  R@ !  R> ;
: HANDLE   ( a -- h ) 8 + @ ;
: KEEP-IN  ( a u field -- )          \ a text; field and the cell after it say where
  >R  R@ @ R@ 4 + @ GIVE-BACK  0 R@ !  0 R@ 4 + !  DUP IF DUP ROOM DUP R@ ! OVER R@ 4 + ! SWAP POUR ELSE 2DROP THEN R> DROP ;

\ Vertex arrays store element binding and the first 20 bytes of each attribute.
\ Generic attribute values and ARRAY_BUFFER remain context state.
204 CONSTANT VAO#
: VAO-STATE ( h -- a ) ?DUP IF 7 OBJECT 10 + @ ELSE .DEFAULT-VAO S. THEN ;
: VAO-ARRAY ( a i -- a' ) 5 LSHIFT + 4 + ;
: VAO-INIT ( a -- ) DUP VAO# ERASE
  10 FOR DUP R@ 1- VAO-ARRAY DUP 4 SWAP 8 + ! 1406 SWAP C + ! NEXT DROP ;
: VAO-SAVE ( a -- ) .INDICES S@ OVER !
  10 FOR .ARRAYS R@ 1- 30 * + S. OVER R@ 1- VAO-ARRAY 20 MOVE NEXT DROP ;
: VAO-LOAD ( a -- ) DUP @ .INDICES S!
  10 FOR DUP R@ 1- VAO-ARRAY .ARRAYS R@ 1- 30 * + S. 20 MOVE NEXT DROP ;
: VAO-REF? ( h a -- f ) DUP @ 2 PICK = IF 2DROP -1 EXIT THEN
  10 FOR 2DUP R@ 1- VAO-ARRAY 4 + @ = IF 2DROP R> DROP -1 EXIT THEN NEXT 2DROP 0 ;
: INACTIVE-REF? ( h -- f )
  .VAO-LIST S@ 0= IF DROP 0 EXIT THEN
  .VAO S@ IF DUP .DEFAULT-VAO S. VAO-REF? IF DROP -1 EXIT THEN THEN
  .VAO-LIST S@ BEGIN DUP WHILE
    DUP HANDLE .VAO S@ = 0= IF DUP 10 + @ ?DUP IF 2 PICK SWAP VAO-REF? IF 2DROP -1 EXIT THEN THEN THEN
  14 + @ REPEAT 2DROP 0 ;
: BUFFER-HELD? ( h -- f )
  DUP .VERTICES S@ = OVER .INDICES S@ = OR IF DROP -1 EXIT THEN
  10 FOR DUP .ARRAYS R@ 1- 30 * + 4 + S@ = IF DROP R> DROP -1 EXIT THEN NEXT INACTIVE-REF? ;
: REAP-BUFFER ( h -- )
  DUP 1 LIVE ?DUP IF DUP 28 + @ IF OVER BUFFER-HELD? 0= IF
    DUP 10 + @ OVER 14 + @ GIVE-BACK 0 OVER ! THEN THEN DROP THEN DROP ;
: VAO-BIND ( h -- )
  DUP .VAO S@ = IF DROP EXIT THEN
  DUP IF DUP 7 OBJECT DUP 10 + @ 0= IF VAO# ROOM DUP VAO-INIT OVER 10 + ! THEN 1 SWAP C + ! THEN
  .VAO S@ VAO-STATE VAO-SAVE  DUP .VAO S! VAO-STATE VAO-LOAD ;
: (BIND-VAO) ( -- ) .EXT S@ 10 AND 0= ?OP P1 VAO-BIND ;
: WG-BINDVERTEXARRAY 1 ARGS ['] (BIND-VAO) GUARD ;
: (CREATE-VAO) ( -- h )
  .EXT S@ 10 AND 0= ?OP 7 MAKE .VAO-LIST S@ OVER 14 + ! DUP .VAO-LIST S! HANDLE ;
: WG-CREATEVERTEXARRAY ['] (CREATE-VAO) GUARD1 ;
: REAP-VAO ( a -- ) DUP @ REAP-BUFFER
  10 FOR DUP R@ 1- VAO-ARRAY 4 + @ REAP-BUFFER NEXT DROP ;
: UNLINK-VAO ( obj -- )
  .VAO-LIST S. BEGIN DUP @ DUP WHILE 2 PICK = IF OVER 14 + @ SWAP ! DROP EXIT THEN @ 14 + REPEAT 2DROP DROP ;
: DELETE-VAO ( obj -- )
  DUP HANDLE .VAO S@ = IF 0 VAO-BIND THEN
  DUP UNLINK-VAO 0 OVER ! 10 + @ ?DUP IF DUP REAP-VAO VAO# GIVE-BACK THEN ;

VARIABLE DIRTY                       \ memory has changed that the GPU may have in its cache
\ --- buffers: 10 where 14 bytes 18 target 1C until when the GPU uses it 20 usage 24 how often changed ---
CREATE BUF-TARGETS 8892 , 8893 , 0 ,
CREATE USAGES 88E0 , 88E4 , 88E8 , 0 ,
: BUF-PLACE ( target -- field ) BUF-TARGETS ?LISTED 2 LSHIFT .VERTICES + ;
: (BIND-BUFFER) ( target h -- )
  P1 BUF-PLACE  P2 IF P2 1 OBJECT  DUP 28 + @ ?OP DUP 18 + @ DUP 0= SWAP P1 = OR 0= ?OP  P1 OVER 18 + !  1 SWAP C + ! THEN  DUP S@ >R  P2 SWAP S!  R> REAP-BUFFER ;
: WG-BINDBUFFER 2 ARGS ['] (BIND-BUFFER) GUARD ;
: THE-BUFFER ( target -- b ) BUF-PLACE S@ 1 OBJECT ;
: FILLED   ( from to u -- )          \ from 0: zeros
  ROT ?DUP IF ROT ROT POUR ELSE 0 ROT ROT 3 + -4 AND DUP IF WIPE ELSE 2DROP DROP THEN THEN  -1 DIRTY ! ;
: (BUFFER-DATA) ( target a u usage -- )
  P4 USAGES ?LISTED DROP  P1 THE-BUFFER >R  P3 0< ?VALUE  P3 WIDE-ROOM# > 505 ?E
  R@ 10 + @ 0=  R@ 14 + @ PAGES P3 PAGES = 0= OR  R@ 1C + @ SETTLED? 0= OR IF
    R@ 10 + @ R@ 14 + @ GIVE-BACK  0 R@ 10 + !  0 R@ 14 + !  P3 1 MAX WG-BUFFER-ROOM R@ 10 + ! GPU-NOTE @ R@ 1C + ! THEN
  P3 R@ 14 + !  P4 R@ 20 + !  1 R@ 24 + +!  P2 R> 10 + @ P3 FILLED ;
: (BUFFER-SUB) ( target offset a u -- )
  P3 0= ?VALUE  P1 THE-BUFFER >R  P2 P4 OR 0< ?VALUE  P2 P4 + DUP 0< SWAP R@ 14 + @ > OR ?VALUE  P4 0= IF R> DROP EXIT THEN
  R@ 1C + @ SETTLED? 0= IF P2 0=  P4 R@ 14 + @ = AND IF
      R@ 14 + @ WG-BUFFER-ROOM  R@ 10 + @ R@ 14 + @ GIVE-BACK  R@ 10 + ! GPU-NOTE @ R@ 1C + ! ELSE WAIT-ALL THEN THEN
  1 R@ 24 + +!  P3 R> 10 + @ P2 + P4 FILLED ;
: WG-BUFFERDATA 4 ARGS ['] (BUFFER-DATA) GUARD ;
: WG-BUFFERSUBDATA 4 ARGS ['] (BUFFER-SUB) GUARD ;
\ The biggest index of a part of a buffer, and what we have found so far: handle, how often changed, kind, from, n, biggest
CREATE FOUND 40 18 * ALLOT   VARIABLE FOUND#   0 FOUND# !
: BIGGEST' ( b shift offset n -- max )
  FOUND# @ 18 * FOUND + 40 FOR                                        ( b shift offset n row )
    4 PICK 8 + @ OVER @ =  5 PICK 24 + @ 2 PICK 4 + @ = AND  4 PICK 2 PICK 8 + @ = AND  3 PICK 2 PICK C + @ = AND  2 PICK 2 PICK 10 + @ = AND
    IF 14 + @ >R 2DROP 2DROP R> R> DROP EXIT THEN
    18 - DUP FOUND < IF DROP FOUND 3F 18 * + THEN NEXT DROP
  FOUND# @ 1+ 3F AND DUP FOUND# ! 18 * FOUND + >R
  3 PICK HANDLE R@ !  3 PICK 24 + @ R@ 4 + !  2 PICK R@ 8 + !  OVER R@ C + !  DUP R@ 10 + !
  SWAP 3 PICK 10 + @ +  SWAP ROT BIGGEST NIP  DUP R> 14 + ! ;

\ --- textures: 10 where 14 target 18 smaller 1C bigger 20 24 wrap 28 bytes 2C bytes of a side 30 levels 34 a line 38 format
\ 3C until when the GPU uses it  40 as IMAGE of gpu.fth has it, 6C w 70 h  80 for each side a bit for each level that is there ---
CREATE FORMATS'  1908 , 1907 , 1909 , 190A , 1906 , 0 ,              \ RGBA RGB LUMINANCE LUMINANCE_ALPHA ALPHA
CREATE TEXEL#  4 C, 3 C, 1 C, 2 C, 1 C, 2 C, 2 C, 2 C,               \ bytes; 5: 565, 6: 4444, 7: 5551
: KIND-OF  ( format type -- kind )
  SWAP FORMATS' ?LISTED  SWAP DUP 1401 = IF DROP EXIT THEN
  DUP 8363 = IF DROP 1 = 0= ?OP 5 EXIT THEN  DUP 8033 = IF DROP 0= 0= ?OP 6 EXIT THEN  DUP 8034 = 0= ?ENUM DROP 0= 0= ?OP 7 ;
: UNIT'    ( unit cube? -- field ) 10 AND + 2 LSHIFT .TEXTURES + ;
: SIDE-OF  ( target -- side ) DUP DE1 = IF DROP 0 ELSE 8515 - DUP 6 U< 0= ?ENUM THEN ;
: CUBE?    ( t -- f ) 14 + @ DE1 = 0= ;
: SIDES    ( t -- n ) CUBE? IF 6 ELSE 1 THEN ;
: (BIND-TEXTURE) ( target h -- )
  P2 IF P2 2 OBJECT DUP C + @ IF DUP 14 + @ P1 = 0= ?OP THEN DROP THEN
  P1 DE1 = 0= DUP IF P1 8513 = 0= ?ENUM THEN  .UNIT S@ SWAP UNIT'
  P2 IF P2 2 OBJECT  P1 OVER 14 + !  1 SWAP C + ! THEN  P2 SWAP S! ;
: WG-BINDTEXTURE 2 ARGS ['] (BIND-TEXTURE) GUARD ;
: (ACTIVE) ( unit -- ) P1 84C0 - DUP 10 U< 0= ?ENUM .UNIT S! ;
: WG-ACTIVETEXTURE 1 ARGS ['] (ACTIVE) GUARD ;
: BOUND-AT ( cube? -- t ) .UNIT S@ SWAP UNIT' S@ 2 OBJECT ;
: THE-TEXTURE ( target -- t ) DUP DE1 = IF DROP 0 ELSE 8513 = 0= ?ENUM -1 THEN BOUND-AT ;
: POWER?   ( n -- f ) DUP 1- AND 0= ;
: LOG2     ( n -- n ) 0 SWAP BEGIN 1 RSHIFT DUP WHILE SWAP 1+ SWAP REPEAT DROP ;
: AT-LEVEL ( n level -- n' ) RSHIFT 1 MAX ;
\ Lines of level 0 are multiples of 80 bytes; each smaller level has half the line, at least 20. So the chip counts: asked it with a
\ picture that has its own places as colors. (Mesa's 80 for all levels belongs to another FETCHSIZE than our 0.)
: LINE'    ( line level -- bytes ) RSHIFT 20 MAX ;
VARIABLE SUM
: LEVELS'  ( line h n -- bytes ) 0 SUM !  FOR 2DUP R@ 1- AT-LEVEL SWAP R@ 1- LINE' * SUM +! NEXT 2DROP SUM @ ;
: NO-STORE ( t -- ) DUP 10 + @ OVER 28 + @ GIVE-BACK  0 OVER 10 + !  0 OVER 28 + !  0 OVER 30 + !  80 + 18 ERASE ;
: NEW-STORE ( w h format t -- )      \ of level 0; all levels, if sizes are powers of 2
  >R R@ NO-STORE  R@ 38 + !  R@ 70 + !  R@ 6C + !  0 R@ 3C + !
  R@ 6C + @ 1F + -20 AND 2 LSHIFT R@ 34 + !
  R@ 6C + @ R@ 70 + @  2DUP POWER? SWAP POWER? AND IF MAX LOG2 1+ ELSE 2DROP 1 THEN R@ 30 + !
  R@ 34 + @ R@ 70 + @ R@ 30 + @ LEVELS'  R@ CUBE? IF FFF + -1000 AND THEN  DUP R@ 2C + !
  R@ SIDES *  DUP ROOM R@ 10 + !  R> 28 + ! ;
: LEVEL-AT ( side level t -- a line )
  >R  R@ 34 + @ OVER LINE'  ROT R@ 2C + @ * R@ 10 + @ +  ROT R@ 34 + @ R@ 70 + @ ROT LEVELS' + SWAP  R> DROP ;
: W-AT     ( level t -- w ) 6C + @ SWAP AT-LEVEL ;   : H-AT ( level t -- h ) 70 + @ SWAP AT-LEVEL ;
VARIABLE TX   VARIABLE SIDE'   VARIABLE LEVEL#   VARIABLE TW   VARIABLE TH   VARIABLE FORMAT'
: MARKS'   ( -- a ) SIDE' @ 2 LSHIFT TX @ 80 + + ;
: THERE'?  ( -- f ) MARKS' @ LEVEL# @ RSHIFT 1 AND ;
: PLACED'  ( target level -- )       \ what the call is about
  LEVEL# !  DUP SIDE-OF SIDE' !  DE1 = 0= BOUND-AT TX !  LEVEL# @ D U< 0= ?VALUE ;
: SAME-SHAPE? ( -- f )
  TX @ 10 + @ 0= 0=  LEVEL# @ TX @ 30 + @ < AND  LEVEL# @ TX @ W-AT TW @ = AND  LEVEL# @ TX @ H-AT TH @ = AND  TX @ 38 + @ FORMAT' @ = AND ;
: READY-TO-FILL ( -- f )             \ TW TH FORMAT': a new level. 0: nothing to fill, as it has no pixels
  TW @ TH @ MAX 1000 LEVEL# @ RSHIFT > TW @ TH @ OR 0< OR ?VALUE
  TX @ CUBE? IF TW @ TH @ = 0= ?VALUE THEN  LEVEL# @ IF TW @ POWER? TH @ POWER? AND 0= ?VALUE THEN
  TW @ TH @ * 0= IF 1 LEVEL# @ LSHIFT -1 XOR MARKS' @ AND MARKS' ! 0 EXIT THEN
  TX @ 3C + @ SETTLED?  SAME-SHAPE? IF
    0= IF TX @ SIDES TX @ 30 + @ * 1 = IF TW @ TH @ FORMAT' @ TX @ NEW-STORE ELSE WAIT-ALL THEN THEN
  ELSE DROP TW @ LEVEL# @ LSHIFT TH @ LEVEL# @ LSHIFT FORMAT' @ TX @ NEW-STORE THEN
  1 LEVEL# @ LSHIFT MARKS' @ OR MARKS' !  -1 ;
: ?PART    ( x y w h -- )            \ does it lie in this level? It gets filled
  THERE'? 0= ?OP  ROT 2DUP OR 0< ?VALUE  + LEVEL# @ TX @ H-AT SWAP U< ?VALUE  2DUP OR 0< ?VALUE  + LEVEL# @ TX @ W-AT SWAP U< ?VALUE
  TX @ 3C + @ WAIT-FOR ;

\ --- pixels of all formats to R G B A ---
: 16@      ( a -- n ) DUP C@ SWAP 1+ C@ 8 LSHIFT OR ;
: 5>8      ( n -- n ) 1F AND DUP 3 LSHIFT SWAP 2 RSHIFT OR ;    : 6>8 ( n -- n ) 3F AND DUP 2 LSHIFT SWAP 4 RSHIFT OR ;
: 4>8      ( n -- n ) F AND 11 * ;
: INK      ( r g b a -- rgba ) 8 LSHIFT OR 8 LSHIFT OR 8 LSHIFT OR ;
: TEXEL    ( a kind -- rgba )
  DUP 0= IF DROP @ EXIT THEN  DUP 2 = IF DROP C@ 10101 * FF000000 OR EXIT THEN  DUP 3 = IF DROP DUP C@ 10101 * SWAP 1+ C@ 18 LSHIFT OR EXIT THEN
  DUP 4 = IF DROP C@ 18 LSHIFT EXIT THEN  SWAP 16@ SWAP  DUP 5 = IF DROP DUP B RSHIFT 5>8 OVER 5 RSHIFT 6>8 ROT 5>8 FF INK EXIT THEN
  6 = IF DUP C RSHIFT 4>8 OVER 8 RSHIFT 4>8 2 PICK 4 RSHIFT 4>8 3 PICK 4>8 INK ELSE
    DUP B RSHIFT 5>8 OVER 6 RSHIFT 5>8 2 PICK 1 RSHIFT 5>8 3 PICK 1 AND FF * INK THEN NIP ;
: PARTS    ( rgba -- r g b ) DUP FF AND OVER 8 RSHIFT FF AND ROT 10 RSHIFT FF AND ;
VARIABLE ALPHA'
: BY-A     ( c -- c ) ALPHA' @ * 80 + DUP 8 RSHIFT + 8 RSHIFT ;
: OVER-A   ( c -- c ) ALPHA' @ DUP IF SWAP FF * OVER 1 RSHIFT + SWAP / FF MIN ELSE NIP THEN ;
: TIMES-A  ( rgba -- rgba ) DUP 18 RSHIFT DUP FF = IF DROP EXIT THEN ALPHA' !  PARTS BY-A >R BY-A >R BY-A R> R> ALPHA' @ INK ;
: UNTIMES  ( rgba -- rgba ) DUP 18 RSHIFT DUP FF = IF DROP EXIT THEN ALPHA' !  PARTS OVER-A >R OVER-A >R OVER-A R> R> ALPHA' @ INK ;
: AS-FORMAT ( rgba i -- rgba )       \ what a texture of format i keeps of it
  DUP 0= IF DROP EXIT THEN  DUP 1 = IF DROP FF000000 OR EXIT THEN  DUP 4 = IF DROP FF000000 AND EXIT THEN
  SWAP DUP FF AND 10101 * SWAP FF000000 AND ROT 2 = IF DROP FF000000 THEN OR ;
VARIABLE KIND'   VARIABLE HOW'   VARIABLE KEEPS'   \ KIND-OF the pixels; 1: times alpha, 2: without it; for AS-FORMAT
: ONE-ROW  ( from to n -- )
  HOW' @ KEEPS' @ OR 0= IF  KIND' @ 0= IF 2 LSHIFT POUR EXIT THEN  KIND' @ 1 = IF RGB>RGBA EXIT THEN THEN
  KIND' @ 1 = IF  ROT ONE-LINE 2 PICK RGB>RGBA  ONE-LINE ROT ROT  0 KIND' ! RECURSE 1 KIND' ! EXIT THEN
  FOR OVER KIND' @ TEXEL  HOW' @ DUP IF 1 = IF TIMES-A ELSE UNTIMES THEN ELSE DROP THEN  KEEPS' @ AS-FORMAT  OVER !
    4 + SWAP KIND' @ TEXEL# + C@ + SWAP NEXT 2DROP ;
VARIABLE STEP'   VARIABLE LINE''
: ALL-ROWS ( from x y w h -- )       \ to the level; the first row is the lowest one, but not with UNPACK_FLIP_Y_WEBGL
  >R >R  SIDE' @ LEVEL# @ TX @ LEVEL-AT LINE'' !  SWAP LINE'' @ * +  SWAP 2 LSHIFT +         ( from to )
  .FLIP S@ IF R> R@ SWAP >R 1- LINE'' @ * +  LINE'' @ NEGATE LINE'' ! THEN
  R> R> FOR ( from to w ) >R 2DUP R@ ONE-ROW  LINE'' @ + SWAP STEP' @ + SWAP R> NEXT 2DROP DROP  -1 DIRTY ! ;
: ?DATA    ( u w h -- )              \ is it enough? STEP': bytes from row to row
  2DUP * 0= IF 2DROP DROP EXIT THEN
  OVER KIND' @ TEXEL# + C@ * >R  NIP 1-  .IN-ALIGN S@ R@ 1- + .IN-ALIGN S@ NEGATE AND DUP STEP' !  * R> + U< ?OP ;
: TX!      ( target level w h format -- ) FORMAT' ! TH ! TW !  TW @ TH @ OR 0< TW @ TH @ MAX 1000 > OR ?VALUE  PLACED' ;
: EMPTIED  ( -- )                    \ the level, all 0
  SIDE' @ LEVEL# @ TX @ LEVEL-AT  LEVEL# @ TX @ H-AT *  0 FORMAT' @ FORMATS' IN-LIST? AS-FORMAT ROT ROT WIPE  -1 DIRTY ! ;
: (TEXIMAGE) ( target level inner w h border format type a u -- )
  P3 FORMATS' IN-LIST? 0< ?VALUE  P6 ?VALUE  P7 P8 KIND-OF KIND' !  P3 P7 = 0= ?OP  P1 P2 P4 P5 P7 TX!
  P9 IF PA P4 P5 ?DATA THEN  READY-TO-FILL 0= IF EXIT THEN
  P9 0= IF EMPTIED EXIT THEN  .TIMES-A S@ HOW' ! 0 KEEPS' !  P9 0 0 P4 P5 ALL-ROWS ;
: WG-TEXIMAGE2D A ARGS ['] (TEXIMAGE) GUARD ;
: (TEXSUBIMAGE) ( target level x y w h format type a u -- )
  P7 P8 KIND-OF KIND' !  P1 P2 PLACED'  P9 0= ?VALUE  P3 P4 P5 P6 ?PART  TX @ 38 + @ P7 = 0= ?OP  PA P5 P6 ?DATA
  P5 P6 * IF .TIMES-A S@ HOW' ! 0 KEEPS' !  P9 P3 P4 P5 P6 ALL-ROWS THEN ;
: WG-TEXSUBIMAGE2D A ARGS ['] (TEXSUBIMAGE) GUARD ;
: PICTURE' ( format type w premul? -- ) \ these are the pixels of a picture
  IF .TIMES-A S@ IF 0 ELSE 2 THEN ELSE .TIMES-A S@ THEN HOW' !  2 LSHIFT STEP' !  OVER SWAP KIND-OF DROP  FORMATS' IN-LIST? KEEPS' !  0 KIND' ! ;
: (TEXPICTURE) ( target level inner format type a w h premul? -- )
  P3 FORMATS' IN-LIST? 0< ?VALUE  P4 P5 P7 P9 PICTURE'  P3 P4 = 0= ?OP  P1 P2 P7 P8 P4 TX!  READY-TO-FILL IF P6 0 0 P7 P8 ALL-ROWS THEN ;
: WG-TEXPICTURE 9 ARGS ['] (TEXPICTURE) GUARD ;
: (TEXSUBPICTURE) ( target level x y format type a w h premul? -- )
  P5 P6 P8 PA PICTURE'  P1 P2 PLACED'  P3 P4 P8 P9 ?PART  TX @ 38 + @ P5 = 0= ?OP  P8 P9 * IF P7 P3 P4 P8 P9 ALL-ROWS THEN ;
: WG-TEXSUBPICTURE A ARGS ['] (TEXSUBPICTURE) GUARD ;
CREATE ALIGNS 1 , 2 , 4 , 8 , 0 ,
: (PIXELSTORE) ( name n -- )
  P1 DUP D05 = SWAP CF5 = OR IF P2 ALIGNS IN-LIST? 0< ?VALUE  P2 P1 CF5 = IF .IN-ALIGN ELSE .OUT-ALIGN THEN S! EXIT THEN
  P1 9240 = IF P2 0= 0= 1 AND .FLIP S! EXIT THEN  P1 9241 = IF P2 0= 0= 1 AND .TIMES-A S! EXIT THEN
  P1 9243 = 0= ?ENUM  P2 DUP 9244 = SWAP 0= OR 0= ?VALUE  P2 .COLORS S! ;
: WG-PIXELSTOREI 2 ARGS ['] (PIXELSTORE) GUARD ;
CREATE FILTERS 2600 , 2601 , 2700 , 2701 , 2702 , 2703 , 0 ,
CREATE WRAPS   2901 , 812F , 8370 , 0 ,
: TEX-FIELD ( t name -- a ) DUP 2800 = IF DROP 1C ELSE DUP 2801 = IF DROP 18 ELSE DUP 2802 = IF DROP 20 ELSE 2803 = 0= ?ENUM 24 THEN THEN THEN + ;
: (TEXPARAMETER) ( target name n -- )
  P1 THE-TEXTURE P2 TEX-FIELD  P3 P2 2802 < IF FILTERS ?LISTED 1 > P2 2800 = AND ?ENUM ELSE WRAPS ?LISTED DROP THEN  P3 SWAP ! ;
: WG-TEXPARAMETER 3 ARGS ['] (TEXPARAMETER) GUARD ;

\ As the GPU wants it: gpu.fth's IMAGE, a4xx.xml of Mesa: TEX_CONST, TEX_SAMP
CREATE SWIZZLES 6880 , A880 , A000 , 6000 , 7240 ,                   \ which of r g b a, 4: 0, 5: 1, by format
: SAMPLER' ( wrap-s wrap-t smaller bigger levels -- sampler0 sampler1 )
  >R  1 AND 2*  OVER 1 AND 3 LSHIFT OR  OVER 2700 < 0= IF OVER 2 AND 1 RSHIFT OR THEN  ( s t smaller n )
  SWAP 2700 < IF 2000 ELSE R@ 1- 10 LSHIFT THEN 10 OR  R> DROP                         ( s t n m )
  >R SWAP WRAPS IN-LIST? 8 LSHIFT OR  SWAP WRAPS IN-LIST? 5 LSHIFT OR  800 OR R> ;
: HEADER!  ( a w h line levels swizzle to -- )  \ to: 28 bytes
  >R  R@ 28 ERASE  27000000 OR SWAP 1- 10 LSHIFT OR R@ !  9 LSHIFT R@ 8 + !  SWAP F LSHIFT OR R@ 4 + !  ORIGIN + R> 10 + ! ;
: MIPS?    ( t -- f ) 18 + @ 2700 < 0= ;
: COMPLETE? ( t -- f )
  >R  R@ 10 + @ 0= IF R> DROP 0 EXIT THEN
  R@ 6C + @ POWER? R@ 70 + @ POWER? AND 0= IF  R@ MIPS? R@ 20 + @ 812F = 0= OR R@ 24 + @ 812F = 0= OR IF R> DROP 0 EXIT THEN THEN
  R@ MIPS? IF 1 R@ 30 + @ LSHIFT 1- ELSE 1 THEN                        ( marks )
  -1 R@ SIDES FOR R> R@ SWAP >R 80 + R@ 1- 2 LSHIFT + @ 2 PICK AND 2 PICK = AND NEXT NIP  R> DROP ;
: IMAGE-OF ( t -- image | 0 )        \ 0: black, by the rules of WebGL
  DUP COMPLETE? 0= IF DROP 0 EXIT THEN  >R
  R@ 10 + @ R@ 6C + @ R@ 70 + @ R@ 34 + @ R@ 30 + @ R@ 38 + @ FORMATS' IN-LIST? 2 LSHIFT SWIZZLES + @ R@ 40 + HEADER!
  R@ CUBE? IF R@ 40 + @ 60000000 XOR R@ 40 + !  R@ 2C + @ C RSHIFT 40000 OR R@ 4C + ! THEN
  R@ 20 + @ R@ 24 + @ R@ 18 + @ R@ 1C + @ R@ 30 + @ SAMPLER' R@ 64 + ! R@ 60 + !  DUE R@ 3C + !  R> 40 + ;

\ --- answers of more than a number ---
400 BUFFER WG-ANSWER   VARIABLE A-KIND   VARIABLE A-MANY
: ANSWERS  ( n kind -- ) A-KIND ! A-MANY ! ;                           \ n numbers are there
: ANSWER   ( x kind -- ) SWAP WG-ANSWER ! 1 SWAP ANSWERS ;
: ANSWER-H ( h -- ) DUP IF 5 ANSWER ELSE DROP 0 0 ANSWERS THEN ;       \ a handle, or null
: ANSWER-T ( a u -- ) 400 MIN DUP 4 ANSWERS WG-ANSWER SWAP MOVE ;
: ASKED    ( xt -- kind n ) 0 0 ANSWERS GUARD A-KIND @ A-MANY @ ;
: TEXT?    ( a u a u -- f ) ROT OVER = IF SAME ELSE 2DROP DROP 0 THEN ;
: YES?     ( n -- 1 | 0 ) 0= 0= 1 AND ;

\ --- shaders: 10 type 14 18 text 1C compiled 20 24 log 28 is deleted 2C how many programs have it ---
: (CREATE)        P1 MAKE HANDLE ;
: (CREATE-TEXTURE) 2 MAKE  2702 OVER 18 + !  2601 OVER 1C + !  2901 OVER 20 + !  2901 OVER 24 + !  HANDLE ;
: (CREATE-SHADER) P1 DUP 8B31 = SWAP 8B30 = OR 0= ?ENUM  3 MAKE  P1 OVER 10 + !  HANDLE ;
: CREATED  ( kind -- h ) 1 ARGS ['] (CREATE) GUARD1 ;
: WG-CREATEBUFFER 1 CREATED ;        : WG-CREATETEXTURE ['] (CREATE-TEXTURE) GUARD1 ;   : WG-CREATEPROGRAM 4 CREATED ;
: WG-CREATEFRAMEBUFFER 5 CREATED ;   : WG-CREATERENDERBUFFER 6 CREATED ;                : WG-CREATESHADER 1 ARGS ['] (CREATE-SHADER) GUARD1 ;
: (SOURCE)  ( h a u -- ) P3 100000 U< 0= ?VALUE  P2 P3 P1 3 OBJECT 14 + KEEP-IN ;
: WG-SHADERSOURCE 3 ARGS ['] (SOURCE) GUARD ;
: (COMPILE) ( h -- )
  P1 3 OBJECT >R  R@ 14 + @ R@ 18 + @  R@ 10 + @ 8B30 = 1 AND
  .EXT S@ DUP 2 AND 1 RSHIFT SWAP 40 AND 5 RSHIFT OR GLSL-COMPILE-EXT R@ 1C + !  GLSL-LOG R> 20 + KEEP-IN ;
: WG-COMPILESHADER 1 ARGS ['] (COMPILE) GUARD ;
: TEXT-OF  ( o field -- a u ) + DUP @ SWAP 4 + @ ;
: (SOURCE?) P1 3 OBJECT 14 TEXT-OF ;   : (SHADERLOG) P1 3 OBJECT 20 TEXT-OF ;   : (PROGRAMLOG) P1 4 OBJECT 1C TEXT-OF ;
: WG-SOURCE? 1 ARGS ['] (SOURCE?) GUARD2 ;   : WG-SHADERLOG 1 ARGS ['] (SHADERLOG) GUARD2 ;   : WG-PROGRAMLOG 1 ARGS ['] (PROGRAMLOG) GUARD2 ;

\ --- programs: 10 14 shaders 18 linked 1C 20 log 24 is deleted 28 how often linked 2C validated? 30 34 names bound to
\ places, 1000 bytes: place, length, name.. 40 for each attribute of the program its place, a byte, FF: none ---
: CODE-BACK ( p -- ) DUP 38 + @ OVER @ 24 + @ 4 + @ 80 * GIVE-BACK  DUP 3C + @ SWAP 4 + @ 24 + @ 4 + @ 80 * GIVE-BACK ;
: UNLINK   ( program -- ) DUP 18 + @ ?DUP IF CODE-BACK THEN  0 OVER 18 + !  0 SWAP 2C + ! ;
: NO-SHADER ( s -- ) DUP 14 TEXT-OF GIVE-BACK  DUP 20 TEXT-OF GIVE-BACK  0 SWAP ! ;
: LET-GO   ( field -- )              \ a program no longer has this shader
  DUP @ 3 LIVE ?DUP IF  -1 OVER 2C + +!  DUP 28 + @ OVER 2C + @ 0= AND IF NO-SHADER ELSE DROP THEN THEN  0 SWAP ! ;
: SEAT     ( program shader -- field ) 10 + @ 8B31 = IF 10 ELSE 14 THEN + ;
: (ATTACH) ( program shader -- )
  P1 4 OBJECT P2 3 OBJECT  SWAP OVER SEAT DUP @ ?OP  P2 SWAP !  1 SWAP 2C + +! ;
: (DETACH) ( program shader -- ) P1 4 OBJECT P2 3 OBJECT SEAT DUP @ P2 = 0= ?OP LET-GO ;
: WG-ATTACHSHADER 2 ARGS ['] (ATTACH) GUARD ;     : WG-DETACHSHADER 2 ARGS ['] (DETACH) GUARD ;
: (ATTACHED) ( program -- ) P1 4 OBJECT  0 OVER 10 + @ ?DUP IF WG-ANSWER ! 1+ THEN  SWAP 14 + @ ?DUP IF OVER 2 LSHIFT WG-ANSWER + ! 1+ THEN  15 ANSWERS ;
: WG-ATTACHED 1 ARGS ['] (ATTACHED) ASKED ;
\ Names and places
: ENTRY#   ( u -- n ) 3 + -4 AND 8 + ;
: BOUND.   ( a u program -- entry | 0 )
  DUP 30 + @ SWAP 34 + @ OVER + SWAP BEGIN 2DUP > WHILE               ( a u end entry )
    3 PICK 3 PICK 2 PICK 8 + 3 PICK 4 + @ TEXT? IF >R 2DROP DROP R> EXIT THEN  DUP 4 + @ ENTRY# + REPEAT 2DROP 2DROP 0 ;
: OURS?    ( a u -- f ) 3 < IF DROP 0 ELSE DUP C@ 67 = OVER 1+ C@ 6C = AND SWAP 2 + C@ 5F = AND THEN ;       \ gl_..
: (BIND-PLACE) ( program n a u -- )
  P1 4 OBJECT >R  P2 10 U< 0= ?VALUE  P4 100 U< 0= ?VALUE  P3 P4 OURS? ?OP
  P3 P4 R@ BOUND. ?DUP IF P2 SWAP ! R> DROP EXIT THEN
  R@ 30 + @ 0= IF 1000 ROOM R@ 30 + ! THEN  R@ 34 + @ P4 ENTRY# + 1000 > 505 ?E
  R@ 30 + @ R@ 34 + @ +  P2 OVER !  P4 OVER 4 + !  P3 SWAP 8 + P4 MOVE  P4 ENTRY# R> 34 + +! ;
: WG-BINDATTRIBLOCATION 4 ARGS ['] (BIND-PLACE) GUARD ;
VARIABLE PLACER   VARIABLE TAKEN   VARIABLE CRAMMED      \ the program that is linked; a bit for each place; not all fit
: WIDTH'   ( record -- bits ) GLSL-TYPE COLUMNS 1 MAX 1 SWAP LSHIFT 1- ;
: SIT      ( record place -- )
  OVER WIDTH' OVER LSHIFT  DUP TAKEN @ AND OVER FFFF0000 AND OR IF 2DROP DROP -1 CRAMMED ! EXIT THEN  TAKEN @ OR TAKEN !
  SWAP DUP GLSL-BASE 2 RSHIFT PLACER @ 40 + +  SWAP GLSL-TYPE COLUMNS 1 MAX FOR OVER R@ 1- + OVER R@ 1- + C! NEXT 2DROP ;
: SIT-BOUND ( record -- ) DUP GLSL-NAME PLACER @ BOUND. ?DUP IF @ SIT ELSE DROP THEN ;
: SIT-FREE ( record -- )
  DUP GLSL-NAME PLACER @ BOUND. IF DROP EXIT THEN
  10 0 BEGIN 2DUP > WHILE 2 PICK WIDTH' OVER LSHIFT TAKEN @ AND 0= IF NIP SIT EXIT THEN 1+ REPEAT 2DROP DROP -1 CRAMMED ! ;
: SEATED?  ( p program -- f )        \ all attributes have a place
  DUP PLACER !  40 + 10 FOR FF OVER C! 1+ NEXT DROP  0 TAKEN !  0 CRAMMED !
  ['] SIT-BOUND 4 2 PICK GLSL-EACH  ['] SIT-FREE 4 ROT GLSL-EACH  CRAMMED @ 0= ;
: SAID-SO  ( program a u -- ) ROT 1C + KEEP-IN ;
: READIED? ( p -- ok? )               \ if not, or if it throws, the code that it had put already goes back
  DUP ['] GLSL-READY CATCH ?DUP IF >R DROP CODE-BACK R> THROW THEN  DUP 0= IF SWAP CODE-BACK ELSE NIP THEN ;
: (LINK)   ( program -- )
  P1 4 OBJECT >R  R@ UNLINK  1 R@ 28 + +!
  R@ 10 + @ 3 LIVE R@ 14 + @ 3 LIVE  2DUP 0= SWAP 0= OR IF 2DROP R> S" a shader is missing" SAID-SO EXIT THEN
  1C + @ SWAP 1C + @ SWAP  2DUP 0= SWAP 0= OR IF 2DROP R> S" a shader is not compiled" SAID-SO EXIT THEN
  GLSL-LINK DUP 0= IF DROP R> GLSL-LOG SAID-SO EXIT THEN
  DUP R@ SEATED? 0= IF DROP R> S" the attributes do not fit into their places" SAID-SO EXIT THEN
  DUP READIED? 0= IF DROP R> GLSL-LOG SAID-SO EXIT THEN
  R@ 18 + !  R> 0 0 SAID-SO ;
: WG-LINKPROGRAM 1 ARGS ['] (LINK) GUARD ;
: NO-PROGRAM ( program -- )
  DUP UNLINK  DUP 10 + LET-GO  DUP 14 + LET-GO  DUP 1C TEXT-OF GIVE-BACK  DUP 30 + @ 1000 GIVE-BACK  0 SWAP ! ;
: (USE)    ( program -- )
  P1 IF P1 4 OBJECT 18 + @ 0= ?OP THEN
  .PROGRAM S@ 4 LIVE  P1 .PROGRAM S!  ?DUP IF DUP 24 + @ OVER HANDLE P1 = 0= AND IF NO-PROGRAM ELSE DROP THEN THEN ;
: WG-USEPROGRAM 1 ARGS ['] (USE) GUARD ;
: (VALIDATE) P1 4 OBJECT DUP 18 + @ YES? SWAP 2C + ! ;   : WG-VALIDATEPROGRAM 1 ARGS ['] (VALIDATE) GUARD ;
: (SHADER?) ( h name -- )
  P1 3 OBJECT  P2 8B4F = IF 10 + @ 1 ANSWER EXIT THEN  P2 8B80 = IF 28 + @ 3 ANSWER EXIT THEN  P2 8B81 = 0= ?ENUM 1C + @ YES? 3 ANSWER ;
: WG-SHADER? 2 ARGS ['] (SHADER?) ASKED ;
VARIABLE HOW-MANY'   : ONE-MORE ( record -- ) DROP 1 HOW-MANY' +! ;
: RECORDS# ( class program -- n ) 18 + @ ?DUP IF 0 HOW-MANY' ! ['] ONE-MORE ROT ROT GLSL-EACH HOW-MANY' @ ELSE DROP 0 THEN ;
: (PROGRAM?) ( h name -- )
  P1 4 OBJECT  P2 8B80 = IF 24 + @ 3 ANSWER EXIT THEN  P2 8B82 = IF 18 + @ YES? 3 ANSWER EXIT THEN  P2 8B83 = IF 2C + @ 3 ANSWER EXIT THEN
  P2 8B85 = IF DUP 10 + @ YES? SWAP 14 + @ YES? + 1 ANSWER EXIT THEN
  P2 8B86 = IF 2 SWAP RECORDS# 1 ANSWER EXIT THEN  P2 8B89 = 0= ?ENUM 4 SWAP RECORDS# 1 ANSWER ;
: WG-PROGRAM? 2 ARGS ['] (PROGRAM?) ASKED ;
: LINKED'  ( h -- p ) 4 OBJECT 18 + @ DUP 0= ?OP ;

\ --- uniforms. The number of a place: how often the program was linked << 18, number of its first float + 1 ---
CREATE ENUMS'                        \ of WebGL: one number, vectors of 2 3 4; for float int bool, matrices, samplers
  1406 , 8B50 , 8B51 , 8B52 ,  1404 , 8B53 , 8B54 , 8B55 ,  8B56 , 8B57 , 8B58 , 8B59 ,  0 , 8B5A , 8B5B , 8B5C ,  8B5E , 0 , 0 , 0 ,  8B60 , 0 , 0 , 0 ,
: ENUM-OF  ( type -- n )
  DUP COLUMNS 1 > IF COLUMNS 1- C + ELSE DUP BASE-OF F AND SWAP ROWS 1 MAX 1- >R DUP 3 > IF ELSE 1- THEN 2 LSHIFT R> + THEN 2 LSHIFT ENUMS' + @ ;
200 BUFFER NAME'   VARIABLE NAME#   VARIABLE SKIP#   VARIABLE NTH'
: NTH-ONE  ( record -- ) SKIP# @ 0= IF DUP NTH' ! THEN -1 SKIP# +! DROP ;
: (ACTIVE-ONE) ( program i class -- )
  P1 4 OBJECT 18 + @ DUP 0= P2 0< OR ?VALUE  P2 SKIP# !  0 NTH' !  ['] NTH-ONE P3 ROT GLSL-EACH  NTH' @ 0= ?VALUE
  NTH' @ GLSL-NAME 1F0 MIN DUP NAME# ! NAME' SWAP MOVE
  NTH' @ GLSL-TYPE LENGTH IF 5D305B NAME' NAME# @ + ! 3 NAME# +! THEN ;            \ [0]
: ACTIVE-ONE ( program i class -- a u size type )
  3 ARGS  0 NAME# !  ['] (ACTIVE-ONE) GUARD  NAME' NAME# @ DUP IF NTH' @ GLSL-TYPE DUP LENGTH 1 MAX SWAP ENUM-OF ELSE 0 0 THEN ;
: WG-ACTIVEUNIFORM 2 ACTIVE-ONE ;    : WG-ACTIVEATTRIB 4 ACTIVE-ONE ;
: (PLACE?) ( program a u -- n )
  P1 LINKED' >R  P3 100 > ?VALUE  P2 P3 4 R> GLSL-FIND DROP DUP 0< 0= IF 2 RSHIFT P1 OBJ 40 + + C@ THEN ;
: PLACE?   ( xt -- n ) LOST? IF DROP -1 ELSE CATCH ?DUP IF CAUGHT -1 THEN THEN ;
: WG-ATTRIBLOCATION 3 ARGS ['] (PLACE?) PLACE? ;
: LINK-MARK ( h -- n ) OBJ 28 + @ 7F AND 18 LSHIFT ;
: (UNIFORM-PLACE?) ( program a u -- l )
  P1 LINKED' >R  P3 100 > ?VALUE  P2 P3 2 R> GLSL-FIND DROP DUP 0< 0= IF 1+ P1 LINK-MARK OR THEN ;
: WG-UNIFORMLOCATION 3 ARGS ['] (UNIFORM-PLACE?) PLACE? ;
VARIABLE UP   VARIABLE UTYPE   VARIABLE UBASE   VARIABLE UMANY   \ program, type of an element, first number, how many elements from it on
: HOLDER   ( base p -- record )      \ of the uniform that number is of
  RECORDS. BEGIN 2DUP > WHILE
    DUP 4 + @ 2 = IF 2 PICK OVER GLSL-BASE - OVER GLSL-TYPE SIZE U< IF NIP NIP EXIT THEN THEN  DUP @ + REPEAT -1 ?OP ;
: UNIFORM' ( program l -- )
  P1 LINKED' UP !  P2 7F000000 AND P1 LINK-MARK = 0= ?OP  P2 FFFFFF AND 1- DUP UBASE !  UP @ HOLDER       ( record )
  DUP GLSL-TYPE DUP FFFF AND UTYPE !  LENGTH 1 MAX  UBASE @ ROT GLSL-BASE - UTYPE @ SIZE /  - UMANY ! ;
: FITS?    ( kind -- f )             \ may this call set a uniform of this type?
  UTYPE @ BASE-OF F AND  DUP 3 > IF DROP 11 = EXIT THEN  UTYPE @ COLUMNS 1 > IF DROP 20 - UTYPE @ COLUMNS = EXIT THEN   ( kind base )
  OVER 20 AND IF 2DROP 0 EXIT THEN  OVER F AND UTYPE @ ROWS 1 MAX = ROT 10 AND ( base f ints? ) ROT  DUP 3 = IF 2DROP ELSE 2 = SWAP 0= 0= = AND THEN ;
: AS-FLOAT ( x -- ~ )                \ what the uniform holds
  UTYPE @ BASE-OF F AND  DUP 1 = IF DROP EXIT THEN  3 = IF P5 10 AND 0= IF 7FFFFFFF AND THEN IF ONE ELSE 0 THEN ELSE N>F THEN ;
: (UNIFORM) ( program l a n kind -- )
  P2 -1 = IF EXIT THEN  P1 .PROGRAM S@ = 0= ?OP  UNIFORM'  P5 FITS? 0= ?OP
  P4 1 < ?VALUE  P4 UTYPE @ SIZE U/MOD SWAP ?VALUE  DUP 1 > UMANY @ 1 = AND UP @ UBASE @ SWAP HOLDER GLSL-TYPE LENGTH 0= AND ?OP      ( elements )
  UTYPE @ BASE-OF F AND 3 > IF P4 FOR P3 R@ 1- 2 LSHIFT + @ 10 U< 0= IF R> DROP -1 ?VALUE THEN NEXT THEN
  UMANY @ MIN UTYPE @ SIZE *  UBASE @ UP @ UNIFORM-AT  SWAP FOR P3 R@ 1- 2 LSHIFT + @ AS-FLOAT OVER R@ 1- 2 LSHIFT + ! NEXT DROP ;
: WG-UNIFORM 5 ARGS ['] (UNIFORM) GUARD ;
: (UNIFORM?) ( program l -- )
  UNIFORM'  UTYPE @ BASE-OF F AND DUP 3 > IF DROP 2 THEN  UTYPE @ SIZE 10 MIN  ( base n )
  DUP FOR UBASE @ R@ 1- + UP @ UNIFORM-AT @  2 PICK 1 = 0= IF F>N THEN  R@ 1- 2 LSHIFT WG-ANSWER + ! NEXT
  SWAP DUP 1 = IF DROP 2 ELSE 2 = IF 1 ELSE 3 THEN THEN OVER 1 > IF 10 OR THEN ANSWERS ;
: WG-UNIFORM? 2 ARGS ['] (UNIFORM?) ASKED ;

\ --- renderbuffers: 10 where 14 bytes 18 w 1C h 20 format 24 bytes of a line 28 until when the GPU uses it ---
CREATE COLOR-KINDS 8056 , 8057 , 8D62 , 0 ,      CREATE DEPTH-KINDS 81A5 , 8D48 , 84F9 , 0 ,      \ depth, stencil, both
: LINE-FOR ( w -- bytes ) 1F + -20 AND 2 LSHIFT ;
: (BIND-RB) ( target h -- ) P1 8D41 = 0= ?ENUM  P2 IF 1 P2 6 OBJECT C + ! THEN  P2 .RB S! ;
: WG-BINDRENDERBUFFER 2 ARGS ['] (BIND-RB) GUARD ;
: (RB-STORAGE) ( target format w h -- )
  P1 8D41 = 0= ?ENUM  P2 COLOR-KINDS IN-LIST? P2 DEPTH-KINDS IN-LIST? AND 0< ?ENUM  P3 P4 OR 0< P3 P4 MAX 1000 > OR ?VALUE  .RB S@ 6 OBJECT >R
  R@ 10 + @ R@ 14 + @ GIVE-BACK  0 R@ 10 + !  P3 R@ 18 + !  P4 R@ 1C + !  P2 R@ 20 + !  P3 LINE-FOR R@ 24 + !  P3 LINE-FOR P4 * R@ 14 + !
  R@ 14 + @ IF R@ 14 + @ ROOM R@ 10 + !  P2 COLOR-KINDS IN-LIST? DUP 0< IF DROP FFFFFF ELSE IF FF000000 ELSE 0 THEN THEN R@ 10 + @ R@ 14 + @ WIPE THEN R> DROP ;
: WG-RENDERBUFFERSTORAGE 4 ARGS ['] (RB-STORAGE) GUARD ;

\ --- framebuffers: 10 what is its colour, 0 or the target 14 its handle, 20 24 28 renderbuffers: depth, stencil, both; -1: a texture ---
CREATE PARTS' 8D00 , 8D20 , 821A , 0 ,
: (BIND-FB) ( target h -- ) P1 8D40 = 0= ?ENUM  P2 IF 1 P2 5 OBJECT C + ! THEN  P2 .TARGET S! ;
: WG-BINDFRAMEBUFFER 2 ARGS ['] (BIND-FB) GUARD ;
: PART'    ( attachment fb -- field ) OVER 8CE0 = IF NIP 14 + ELSE SWAP PARTS' ?LISTED 2 LSHIFT 20 + + THEN ;
: THE-FB   ( target -- fb ) 8D40 = 0= ?ENUM .TARGET S@ 5 OBJECT ;
: (FB-RB)  ( target attachment rtarget h -- )
  P1 THE-FB P2 OVER PART'  P3 8D41 = 0= ?ENUM  P4 IF P4 6 OBJECT DROP THEN  P4 SWAP !  P2 8CE0 = IF P4 IF 8D41 ELSE 0 THEN SWAP 10 + ! ELSE DROP THEN ;
: WG-FRAMEBUFFERRENDERBUFFER 4 ARGS ['] (FB-RB) GUARD ;
: (FB-TEXTURE) ( target attachment textarget h level -- )
  P1 THE-FB P2 OVER PART'  P4 IF P3 SIDE-OF DROP  P5 ?VALUE  P4 2 OBJECT 14 + @ DE1 = P3 DE1 = = 0= ?OP THEN
  P2 8CE0 = IF P4 SWAP !  P4 IF P3 ELSE 0 THEN SWAP 10 + ! ELSE P4 IF -1 ELSE 0 THEN SWAP ! DROP THEN ;
: WG-FRAMEBUFFERTEXTURE2D 5 ARGS ['] (FB-TEXTURE) GUARD ;
\ Where we draw: address and line, size, 1 if there is no alpha; depth: address or 0, line, 1 depth + 2 stencil; the texture or renderbuffer
VARIABLE T-AT   VARIABLE T-LINE   VARIABLE T-W   VARIABLE T-H   VARIABLE T-OPAQUE   VARIABLE T-Z   VARIABLE T-ZLINE   VARIABLE T-HAS   VARIABLE T-OBJECT
VARIABLE BAD   : WRONG ( f status -- ) SWAP IF BAD ! ELSE DROP THEN ;
: ITS-COLOR ( fb -- )
  DUP 10 + @ 0= IF DROP EXIT THEN
  DUP 10 + @ 8D41 = IF 14 + @ 6 LIVE DUP T-OBJECT ! ?DUP 0= IF -1 8CD6 WRONG EXIT THEN
    DUP 10 + @ DUP T-AT ! 0= 8CD6 WRONG  DUP 18 + @ T-W ! DUP 1C + @ T-H ! DUP 24 + @ T-LINE !  20 + @ COLOR-KINDS IN-LIST? DUP 0< 8CD6 WRONG 2 = T-OPAQUE ! EXIT THEN
  DUP 10 + @ SIDE-OF SWAP 14 + @ 2 LIVE DUP T-OBJECT ! ?DUP 0= IF DROP -1 8CD6 WRONG EXIT THEN                    ( side t )
  2DUP 80 + SWAP 2 LSHIFT + @ 1 AND 0= OVER 38 + @ FORMATS' IN-LIST? 1 > OR IF 2DROP -1 8CD6 WRONG EXIT THEN
  DUP 6C + @ T-W ! DUP 70 + @ T-H ! DUP 38 + @ 1907 = T-OPAQUE !  0 SWAP LEVEL-AT T-LINE ! T-AT ! ;
: ITS-DEPTH ( h part -- )
  OVER 0= IF 2DROP EXIT THEN  T-HAS @ IF 2DROP -1 8CDD WRONG EXIT THEN  DUP 1+ T-HAS !
  SWAP DUP 0< IF 2DROP -1 8CD6 WRONG EXIT THEN  6 LIVE ?DUP 0= IF DROP -1 8CD6 WRONG EXIT THEN                    ( part rb )
  DUP 20 + @ DEPTH-KINDS IN-LIST? ROT = 0= 8CD6 WRONG  DUP 10 + @ DUP T-Z ! 0= 8CD6 WRONG  DUE OVER 28 + !
  T-W @ 0= IF DUP 18 + @ DUP T-W ! LINE-FOR T-LINE ! DUP 1C + @ T-H ! DUP T-OBJECT ! T-Z @ T-AT ! THEN      \ depth alone, no colours
  DUP 18 + @ T-W @ = OVER 1C + @ T-H @ = AND 0= 8CD9 WRONG  24 + @ T-ZLINE ! ;
: STATUS   ( -- n )                  \ of what is bound, which is then where we draw
  0 T-Z !  0 T-HAS !  0 T-OBJECT !  .TARGET S@ 5 LIVE ?DUP 0= IF
    .C-AT 1 .FRONT S@ - 2 LSHIFT + S@ T-AT !  .WH S@ DUP T-W ! LINE-FOR DUP T-LINE ! T-ZLINE !  .WH 4 + S@ T-H !
    .FLAGS S@ DUP 1 AND 0= T-OPAQUE ! 1 RSHIFT 3 AND T-HAS !  .Z-AT S@ T-Z !  8CD5 EXIT THEN
  8CD5 BAD ! 0 T-W !  DUP ITS-COLOR  BAD @ 8CD5 = IF 3 FOR DUP 20 + R@ 1- 2 LSHIFT + @ R@ 1- ITS-DEPTH NEXT  T-W @ 0= 8CD7 WRONG THEN  DROP BAD @ ;
: (CHECK-FB) ( target -- n ) P1 8D40 = 0= ?ENUM STATUS ;
: WG-CHECKFRAMEBUFFERSTATUS 1 ARGS ['] (CHECK-FB) GUARD1 ;
: TARGET!  ( -- ) STATUS 8CD5 = 0= 506 ?E ;
: COLORED! ( -- ) TARGET!  T-AT @ T-Z @ = ?OP ;
: SCREEN?  ( -- f ) T-OBJECT @ 0= ;

\ --- what the GPU is told: the registers of gpu.fth's CANVAS, then all that WebGL can change, see fd4_emit.c, fd4_zsa.c .. of Mesa ---
VARIABLE LAST-AT   VARIABLE SAID     \ the target and the program that it knows
: ENTER    ( -- )                    \ somebody else has drawn: all from the beginning
  STRANGER @ 0= IF  BROAD @ HIGH @  10 10 CANVAS  HIGH ! BROAD !  -1 STRANGER !  0 SAID !  0 LAST-AT !  -1 DIRTY ! THEN ;
: ROOM-IN-RING ( -- ) GPU-ROOM RING-ROOM? 0= IF GPU-GO WAIT-ALL THEN ;
: SAY-TARGET ( -- )
  ROOM-IN-RING ENTER
  T-AT @ LAST-AT @ = 0= IF 1 46 GPU-CMD 6 >GPU STILL  -1 DIRTY !  T-AT @ LAST-AT ! THEN            \ write the colours back
  T-H @ 10 LSHIFT T-W @ OR DUP CE0 GPU-SAY
  2 207C GPU-REGS 0 >GPU 10001 - >GPU
  2 20A5 GPU-REGS T-LINE @ A LSHIFT 1A OR >GPU T-AT @ ORIGIN + >GPU
  T-HAS @ IF 2 2077 GPU-SAY  3 2103 GPU-REGS  T-Z @ ORIGIN + 2 OR >GPU  T-ZLINE @ 5 RSHIFT DUP >GPU >GPU
  ELSE 0 2077 GPU-SAY 0 2103 GPU-SAY THEN
  2 2107 GPU-REGS T-HAS @ 1 RSHIFT >GPU 0 >GPU ;
: NEWS'    ( -- ) DIRTY @ IF 0 DIRTY ! STILL 0 E8A GPU-SAY 12 E8B GPU-SAY THEN ;       \ memory has changed: empty its cache
: SAY-PROGRAM ( -- )                 \ that of GLSL-CHOOSE
  PG @ SAID @ = 0= IF STILL GLSL-CODE PG @ SAID ! THEN  F' @ 64 + @ 1A000 OR 22F1 GPU-SAY ;
: ~HALF    ( n -- ~ ) N>F 3F000000 F* ;
: SAY-VIEW ( x y w h ~near ~far -- ) \ y upwards
  2DUP SWAP F- 3F000000 F* >R  F+ 3F000000 F* >R
  DUP ~HALF >R  ROT 2* + ~HALF >R  DUP ~HALF >R  SWAP 2* + ~HALF
  6 2008 GPU-REGS >GPU R> >GPU R> >GPU R> >GPU R> >GPU R> >GPU ;
VARIABLE X0   VARIABLE Y0   VARIABLE X1   VARIABLE Y1                  \ where it may draw, without X1 and Y1
: CLIP     ( at n max -- from to )
  >R  SWAP -1000000 MAX 1000000 MIN SWAP 1000000 MIN OVER + R> MIN  SWAP 0 MAX SWAP ;
: WITHIN'  ( x y w h -- )            \ and only within this
  ROT SWAP Y1 @ CLIP Y1 ! Y0 @ MAX Y0 !  X1 @ CLIP X1 ! X0 @ MAX X0 ! ;
: ANY?     ( -- f ) X0 @ X1 @ < Y0 @ Y1 @ < AND ;
: ALL-OF   ( -- ) 0 X0 ! 0 Y0 !  T-W @ X1 !  T-H @ Y1 ! ;
: ON?      ( i -- f ) 2 LSHIFT .ON + S@ ;
: 4S@      ( field -- x y w h ) S. DUP @ SWAP 4 + DUP @ SWAP 4 + DUP @ SWAP 4 + @ ;
: BOX!     ( -- ) ALL-OF 3 ON? IF .SCISSOR 4S@ WITHIN' THEN ;
: SAY-BOX  ( y0 y1 -- ) 2 209C GPU-REGS  1- 10 LSHIFT X1 @ 1- OR >GPU  10 LSHIFT X0 @ OR >GPU ;
: SAY-MIX  ( colours blend -- )      \ a bit each for r g b a; register BLEND_CONTROL, 0: no
  DUP 20A8 GPU-SAY  IF FFFF0001 38 ELSE FFFF0000 0 THEN SWAP 20F9 GPU-SAY  C00 OR SWAP 18 LSHIFT OR 20A4 GPU-SAY ;
: COLORS'  ( -- n ) T-AT @ T-Z @ = IF 0 EXIT THEN  .MASK S@ .MASK 4 + S@ 2* OR .MASK 8 + S@ 2 LSHIFT OR .MASK C + S@ 3 LSHIFT OR T-OPAQUE @ IF 7 AND THEN ;

\ --- our own programs: one colour, and a copy of a picture ---
VARIABLE FILLER   VARIABLE COPIER   VARIABLE SHEET'   \ a triangle over all
28 BUFFER SOURCE''                   \ the picture, as IMAGE has it
: PLACE-OF ( a u p -- a ) DUP >R 2 SWAP GLSL-FIND DROP R> UNIFORM-AT ;
: PASS     ( p -- )                  \ into X0 .. Y1. What is mixed how, depth and stencil have been said
  0 0 T-W @ T-H @ 0 ONE SAY-VIEW  100000 2078 GPU-SAY  0 2073 GPU-SAY  E00 20F8 GPU-SAY  Y0 @ Y1 @ SAY-BOX
  SHEET' @ 18 8 2 1406 0 GLSL-SOURCE  GLSL-CHOOSE  NEWS' SAY-PROGRAM  0 GLSL-INPUTS  4 3 1 GLSL-GO ;
: FILL'    ( ~r ~g ~b ~a ~z -- ) S" z" FILLER @ PLACE-OF !  S" c" FILLER @ PLACE-OF 4 FOR SWAP OVER R@ 1- 2 LSHIFT + ! NEXT DROP  FILLER @ PASS ;
: NO-DEPTH ( -- ) 0 2101 GPU-SAY 0 2106 GPU-SAY ;
: WIPED    ( colours depth? stencil? -- ) \ clears that, to what WebGL was told
  IF 49749707 2106 GPU-SAY  .S-MASK S@ FF AND 10 LSHIFT FF00FF00 OR .CLEAR-S S@ FF AND OR DUP 210B GPU-SAY 210C GPU-SAY ELSE 0 2106 GPU-SAY THEN
  IF 76 ELSE 0 THEN 2101 GPU-SAY  0 SAY-MIX
  .CLEAR-C 4S@  .CLEAR-Z S@ FILL' ;
: FIRST-CLEAR ( -- )                 \ of a picture that begins: 0 0 0 0, depth 1, stencil 0
  SCREEN? .EMPTY S@ AND 0= IF EXIT THEN  0 .EMPTY S!
  X0 @ Y0 @ X1 @ Y1 @  .CLEAR-S S@ .S-MASK S@ .CLEAR-C 4S@ .CLEAR-Z S@
  0 .CLEAR-S S! -1 .S-MASK S! .CLEAR-C S. 10 ERASE ONE .CLEAR-Z S!
  ALL-OF SAY-TARGET  T-OPAQUE @ IF 7 ELSE F THEN  T-HAS @ 1 AND  T-HAS @ 2 AND WIPED  DUE .SNAP-BACK S!
  .CLEAR-Z S! 3 FOR .CLEAR-C R@ 2 LSHIFT + S! NEXT .CLEAR-C S! .S-MASK S! .CLEAR-S S!  Y1 ! X1 ! Y0 ! X0 ! ;
: DRAWN'   ( -- )                    \ into the target: it is in use, or a new picture has begun
  SCREEN? IF 1 .DREW S! DUE .SNAP-BACK S! ELSE T-OBJECT @ DUE OVER @ 2 = IF 3C ELSE 28 THEN ROT + ! THEN ;
VARIABLE CLEARS
: (CLEAR)  ( mask -- )
  P1 FFFFB8FF AND ?VALUE  TARGET!  BOX! ANY? 0= IF EXIT THEN
  P1 4000 AND IF COLORS' ELSE 0 THEN  P1 100 AND 0= 0= .Z-MASK S@ 0= 0= AND T-HAS @ 1 AND AND  P1 400 AND 0= 0= T-HAS @ 1 RSHIFT AND  ( c d s )
  \ Stack order is color, depth, stencil. Compare the top (stencil) to bit 1 first.
  2DUP T-HAS @ 1 RSHIFT = SWAP T-HAS @ 1 AND = AND 3 PICK T-OPAQUE @ IF 7 ELSE F THEN = AND  3 ON? 0= AND .S-MASK S@ FF AND FF = AND CLEARS !
  2DUP OR 3 PICK OR 0= IF 2DROP DROP EXIT THEN
  SCREEN? CLEARS @ AND IF 0 .EMPTY S! THEN  FIRST-CLEAR  SAY-TARGET WIPED DRAWN' ;
: WG-CLEAR 1 ARGS ['] (CLEAR) GUARD ;

\ --- a picture from one place to another ---
: K!       ( ~ i -- ) 2 LSHIFT S" k" COPIER @ PLACE-OF + ! ;
: COPIED   ( dx dy w h -- )          \ SOURCE'' of w h pixels into X0 .. Y1 of the target; dx dy: from a place there to one here
  N>F DUP ONE SWAP F/ 1 K!  ROT N>F SWAP F/ 3 K!                       ( dx w )
  N>F DUP ONE SWAP F/ 0 K!  SWAP N>F SWAP F/ 2 K!
  SOURCE'' 0 GLSL-IMAGE  COPIER @ PASS ;
: T>SOURCE ( swizzle smooth? -- )    \ what is the target now becomes the source
  SWAP >R T-AT @ T-W @ T-H @ T-LINE @ 1 R> SOURCE'' HEADER!  IF 92A ELSE 920 THEN SOURCE'' 20 + !  2010 SOURCE'' 24 + ! ;
: ONTO-LEVEL ( side level t -- )     \ a level of a texture becomes the target
  >R  DUP R@ W-AT T-W !  DUP R@ H-AT T-H !  R@ LEVEL-AT T-LINE ! T-AT !  R> T-OBJECT !  0 T-HAS ! 0 T-Z ! 0 T-OPAQUE ! ;
: (GENERATE) ( target -- )
  P1 THE-TEXTURE TX !  TX @ 10 + @ 0= ?OP  TX @ 6C + @ POWER? TX @ 70 + @ POWER? AND 0= ?OP
  TX @ SIDES FOR TX @ 80 + R@ 1- 2 LSHIFT + @ 1 AND 0= IF R> DROP -1 ?OP THEN NEXT
  TX @ SIDES FOR 1 BEGIN DUP TX @ 30 + @ < WHILE
    R@ 1- OVER 1- TX @ ONTO-LEVEL  6880 -1 T>SOURCE  R@ 1- OVER TX @ ONTO-LEVEL  ALL-OF  SAY-TARGET  STILL -1 DIRTY !  NO-DEPTH F 0 SAY-MIX
    0 0 T-W @ T-H @ COPIED  1+ REPEAT DROP
    1 TX @ 30 + @ LSHIFT 1- TX @ 80 + R@ 1- 2 LSHIFT + ! NEXT  DUE TX @ 3C + !  -1 DIRTY ! ;
: WG-GENERATEMIPMAP 1 ARGS ['] (GENERATE) GUARD ;
\ copyTexImage2D and copyTexSubImage2D: what is drawn into now is read
VARIABLE FROM-W   VARIABLE FROM-H   VARIABLE FROM-X   VARIABLE FROM-Y
: COPY-FROM ( format -- )
  COLORED!  ALL-OF FIRST-CLEAR  T-OBJECT @ TX @ = ?OP  T-OPAQUE @ IF DUP 1907 = OVER 1909 = OR 0= ?OP THEN
  FORMATS' IN-LIST? 2 LSHIFT SWIZZLES + @ 0 T>SOURCE  T-W @ FROM-W ! T-H @ FROM-H !  T-OBJECT @ IF DRAWN' THEN ;
VARIABLE DX   VARIABLE DY
: COPY-TO  ( tx ty w h -- )          \ from FROM-X FROM-Y, as much as the source has
  SIDE' @ LEVEL# @ TX @ ONTO-LEVEL  3 PICK FROM-X @ SWAP - DX !  2 PICK FROM-Y @ SWAP - DY !
  ALL-OF WITHIN'  DX @ NEGATE DY @ NEGATE FROM-W @ FROM-H @ WITHIN'
  ANY? IF SAY-TARGET STILL -1 DIRTY !  NO-DEPTH F 0 SAY-MIX  DX @ DY @ FROM-W @ FROM-H @ COPIED  DUE TX @ 3C + !  -1 DIRTY ! THEN ;
: ?NEAR    ( x -- ) DUP 10000 > SWAP -10000 < OR ?VALUE ;             \ no sum of ours gets too big
: (COPYTEX) ( target level inner x y w h border -- )
  P3 FORMATS' IN-LIST? 0< ?ENUM  P8 ?VALUE  P4 ?NEAR P5 ?NEAR  P1 P2 P6 P7 P3 TX!  P3 COPY-FROM  READY-TO-FILL 0= IF EXIT THEN
  EMPTIED  P4 FROM-X ! P5 FROM-Y !  0 0 P6 P7 COPY-TO ;
: WG-COPYTEXIMAGE2D 8 ARGS ['] (COPYTEX) GUARD ;
: (COPYTEXSUB) ( target level tx ty x y w h -- )
  P5 ?NEAR P6 ?NEAR  P1 P2 PLACED'  THERE'? 0= ?OP  TX @ 38 + @ COPY-FROM  P3 P4 P7 P8 ?PART  P5 FROM-X ! P6 FROM-Y !  P3 P4 P7 P8 COPY-TO ;
: WG-COPYTEXSUBIMAGE2D 8 ARGS ['] (COPYTEXSUB) GUARD ;

\ --- the state ---
CREATE CAPS BE2 , B44 , B71 , C11 , B90 , BD0 , 8037 , 809E , 80A0 , 0 ,         \ blend cull depth scissor stencil dither offset ..
: CAP      ( cap -- field ) CAPS ?LISTED 2 LSHIFT .ON + ;
: (ENABLE) 1 P1 CAP S! ;   : (DISABLE) 0 P1 CAP S! ;   : (ENABLED?) P1 CAP S@ ;
: WG-ENABLE 1 ARGS ['] (ENABLE) GUARD ;   : WG-DISABLE 1 ARGS ['] (DISABLE) GUARD ;   : WG-ENABLED? 1 ARGS ['] (ENABLED?) GUARD1 ;
: 0..1     ( ~ -- ~ ) DUP 0< IF DROP 0 ELSE DUP ONE > IF 7F800000 > IF 0 ELSE ONE THEN THEN THEN ;
: SET4     ( x x x x field -- ) S. DUP >R C + ! R@ 8 + ! R@ 4 + ! R> ! ;
: (BLENDCOLOR) P1 0..1 P2 0..1 P3 0..1 P4 0..1 .BLEND-C SET4 ;   : WG-BLENDCOLOR 4 ARGS ['] (BLENDCOLOR) GUARD ;
: (CLEARCOLOR) P1 P2 P3 P4 .CLEAR-C SET4 ;                       : WG-CLEARCOLOR 4 ARGS ['] (CLEARCOLOR) GUARD ;
: (COLORMASK) P1 YES? P2 YES? P3 YES? P4 YES? .MASK SET4 ;       : WG-COLORMASK 4 ARGS ['] (COLORMASK) GUARD ;
: (CLEARDEPTH) P1 0..1 .CLEAR-Z S! ;    : WG-CLEARDEPTH 1 ARGS ['] (CLEARDEPTH) GUARD ;
: (CLEARSTENCIL) P1 .CLEAR-S S! ;       : WG-CLEARSTENCIL 1 ARGS ['] (CLEARSTENCIL) GUARD ;
: (DEPTHMASK) P1 YES? .Z-MASK S! ;      : WG-DEPTHMASK 1 ARGS ['] (DEPTHMASK) GUARD ;
: ?COMPARE ( func -- ) 200 - 8 U< 0= ?ENUM ;
: (DEPTHFUNC) P1 ?COMPARE P1 .Z-FUNC S! ;   : WG-DEPTHFUNC 1 ARGS ['] (DEPTHFUNC) GUARD ;
: (DEPTHRANGE) P1 0..1 P2 0..1 2DUP > ?OP .RANGE 4 + S! .RANGE S! ;   : WG-DEPTHRANGE 2 ARGS ['] (DEPTHRANGE) GUARD ;
: (CULLFACE) P1 404 = P1 405 = OR P1 408 = OR 0= ?ENUM P1 .CULL S! ;  : WG-CULLFACE 1 ARGS ['] (CULLFACE) GUARD ;
: (FRONTFACE) P1 900 - 2 U< 0= ?ENUM P1 .FACE S! ;                    : WG-FRONTFACE 1 ARGS ['] (FRONTFACE) GUARD ;
: (LINEWIDTH) P1 1 < P1 7F800000 > OR ?VALUE P1 .LINE S! ;            : WG-LINEWIDTH 1 ARGS ['] (LINEWIDTH) GUARD ;
: (POLYGONOFFSET) P1 .OFFSET S! P2 .OFFSET 4 + S! ;                   : WG-POLYGONOFFSET 2 ARGS ['] (POLYGONOFFSET) GUARD ;
CREATE EQUATIONS 8006 , 800A , 800B , 8007 , 8008 , 0 ,
CREATE FACTORS   -1 , 1 , -1 , -1 , 300 , 301 , 302 , 303 , 306 , 307 , 304 , 305 , 8001 , 8002 , 8003 , 8004 , 308 , 0 ,   \ in the chip's order
: FACTOR   ( n -- i ) DUP IF DUP -1 = ?ENUM FACTORS ?LISTED THEN ;
: (BLENDEQ)
  P1 EQUATIONS ?LISTED P2 EQUATIONS ?LISTED MAX 2 > .EXT S@ 20 AND 0= AND ?ENUM
  P1 .BLEND-EQ S! P2 .BLEND-EQ 4 + S! ;   : WG-BLENDEQUATION 2 ARGS ['] (BLENDEQ) GUARD ;
: (BLENDFUNC) ( srgb drgb salpha dalpha -- )
  P2 308 = P4 308 = OR ?ENUM  P1 FACTOR 1 RSHIFT P2 FACTOR 1 RSHIFT  P3 FACTOR P4 FACTOR 2DROP
  8 * + DUP 37 = SWAP 3E = OR ?OP  P1 P2 P3 P4 .BLEND-F SET4 ;        \ constant color and constant alpha
: WG-BLENDFUNC 4 ARGS ['] (BLENDFUNC) GUARD ;
: FACES    ( xt -- )                 \ xt ( 0 | 1 -- ) for the front, the back
  P1 404 = P1 405 = OR P1 408 = OR 0= ?ENUM  P1 405 = 0= IF 0 OVER EXECUTE THEN  P1 404 = 0= IF 1 SWAP EXECUTE ELSE DROP THEN ;
: 3S!      ( field -- ) S. >R P2 R@ ! P3 R@ 4 + ! P4 R> 8 + ! ;
: S-FUNC'  ( i -- ) IF .S-FUNC2 ELSE .S-FUNC THEN 3S! ;   : S-OP' ( i -- ) IF .S-OP2 ELSE .S-OP THEN 3S! ;   : S-MASK' ( i -- ) 2 LSHIFT .S-MASK + P2 SWAP S! ;
CREATE S-OPS -1 , 1E00 , 1E01 , 1E02 , 1E03 , 150A , 8507 , 8508 , 0 ,          \ 0: zero
: S-OP     ( n -- i ) DUP IF DUP -1 = ?ENUM S-OPS ?LISTED 1- DUP 0= 0= - ELSE 1+ THEN ;                     \ keep 0 zero 1 replace 2 ..
: (STENCILFUNC) P2 ?COMPARE ['] S-FUNC' FACES ;   : (STENCILMASK) ['] S-MASK' FACES ;
: (STENCILOP) P2 S-OP P3 S-OP P4 S-OP 2DROP DROP ['] S-OP' FACES ;
: WG-STENCILFUNC 4 ARGS ['] (STENCILFUNC) GUARD ;   : WG-STENCILMASK 2 ARGS ['] (STENCILMASK) GUARD ;   : WG-STENCILOP 4 ARGS ['] (STENCILOP) GUARD ;
: (SCISSOR) P3 P4 OR 0< ?VALUE P1 P2 P3 P4 .SCISSOR SET4 ;
: (VIEWPORT) P3 P4 OR 0< ?VALUE P1 P2 P3 1000 MIN P4 1000 MIN .VIEW SET4 ;
: WG-SCISSOR 4 ARGS ['] (SCISSOR) GUARD ;           : WG-VIEWPORT 4 ARGS ['] (VIEWPORT) GUARD ;
: (HINT)   P1 8192 = P1 8B8B = .EXT S@ 2 AND 0= 0= AND OR 0= ?ENUM  P2 1100 - 3 U< 0= ?ENUM  P2 .HINT P1 8B8B = 4 AND + S! ;
: WG-HINT 2 ARGS ['] (HINT) GUARD ;
: (COVERAGE) P1 0..1 .COVER S! P2 YES? .COVER 4 + S! ;   : WG-SAMPLECOVERAGE 2 ARGS ['] (COVERAGE) GUARD ;

\ --- attributes, 30 bytes: 0 enabled 4 buffer 8 size C type 10 normalized 14 stride 18 offset 1C divisor 20.. the value without a buffer ---
VARIABLE NEW-VALUES                  \ the values have changed, or it is another context
: ARRAY    ( i -- a ) DUP 10 U< 0= ?VALUE 30 * .ARRAYS + S. ;
: (ARRAY-ON) 1 P1 ARRAY ! ;   : (ARRAY-OFF) 0 P1 ARRAY ! ;
: WG-ENABLEARRAY 1 ARGS ['] (ARRAY-ON) GUARD ;   : WG-DISABLEARRAY 1 ARGS ['] (ARRAY-OFF) GUARD ;
: (VERTEXATTRIB) P1 ARRAY 20 + P2 OVER ! P3 OVER 4 + ! P4 OVER 8 + ! P5 SWAP C + !  -1 NEW-VALUES ! ;   : WG-VERTEXATTRIB 5 ARGS ['] (VERTEXATTRIB) GUARD ;
: (DIVISOR) .EXT S@ 4 AND 0= ?OP  P2 0< ?VALUE  P2 P1 ARRAY 1C + ! ;   : WG-ATTRIBDIVISOR 2 ARGS ['] (DIVISOR) GUARD ;
: BYTES-OF ( type -- n ) DUP 1406 = IF DROP 4 ELSE 1400 - DUP 4 U< 0= ?ENUM 1 RSHIFT 1+ THEN ;
: (POINTER) ( i size type normalized? stride offset -- )
  P1 ARRAY  P2 1- 4 U< 0= ?VALUE  P3 BYTES-OF 1-  P5 0< P5 FF > OR P6 0< OR ?VALUE  P5 P6 OR AND ?OP  .VERTICES S@ 0= P6 0= 0= AND ?OP
  DUP 4 + @ >R  .VERTICES S@ OVER 4 + !  P2 OVER 8 + !  P3 OVER C + !  P4 YES? OVER 10 + !  P5 OVER 14 + !  P6 SWAP 18 + ! R> REAP-BUFFER ;
: WG-ATTRIBPOINTER 6 ARGS ['] (POINTER) GUARD ;
: (ATTRIB?) ( i name -- )
  P1 ARRAY  P2 8622 = IF @ 3 ANSWER EXIT THEN  P2 889F = IF 4 + @ DUP 1 LIVE IF ANSWER-H ELSE DROP 0 0 ANSWERS THEN EXIT THEN
  P2 8623 = IF 8 + @ 1 ANSWER EXIT THEN  P2 8625 = IF C + @ 1 ANSWER EXIT THEN  P2 886A = IF 10 + @ 3 ANSWER EXIT THEN
  P2 8624 = IF 14 + @ 1 ANSWER EXIT THEN  P2 8645 = IF 18 + @ 1 ANSWER EXIT THEN
  P2 88FE = .EXT S@ 4 AND 0= 0= AND IF 1C + @ 1 ANSWER EXIT THEN  P2 8626 = 0= ?ENUM  20 + WG-ANSWER 10 MOVE 4 12 ANSWERS ;
: WG-ATTRIB? 2 ARGS ['] (ATTRIB?) ASKED ;

\ --- drawing ---
VARIABLE PROG'   VARIABLE K'   VARIABLE CONSTS   VARIABLE CONSTS#   \ the program; values without a buffer: 100 versions of 100 bytes
: VERSION  ( i -- a ) 4 LSHIFT CONSTS# @ 8 LSHIFT + CONSTS @ + ;
: VALUES!  ( -- )                    \ into the next version, as the GPU may still read the others
  NEW-VALUES @ IF  0 NEW-VALUES !  -1 DIRTY !  CONSTS# @ 1+ FF AND DUP CONSTS# ! 0= IF WAIT-ALL THEN
    10 FOR R@ 1- 30 * .ARRAYS + 20 + S.  R@ 1- VERSION  10 MOVE NEXT THEN ;
: SOURCED  ( k -- )                  \ attribute k of the program gets its array, or its value
  DUP K' !  PROG' @ 40 + SWAP + C@  DUP FF = IF DROP 0 0 0 4 1406 K' @ GLSL-SOURCE EXIT THEN
  DUP 30 * .ARRAYS + S. DUP @ 0= IF DROP VERSION 10 0 4 1406 K' @ GLSL-SOURCE EXIT THEN
  NIP
  DUP 4 + @ 1 LIVE DUP 0= ?OP  DUE OVER 1C + !                         ( array buffer )
  DUP 10 + @ 2 PICK 18 + @ +  SWAP 14 + @ 2 PICK 18 + @ -              ( array a bytes )
  2 PICK 14 + @ ?DUP 0= IF 2 PICK C + @ BYTES-OF 3 PICK 8 + @ * THEN   ( array a bytes stride )
  3 PICK 8 + @  4 PICK C + @ 5 PICK 10 + @ IF 10000 OR THEN  K' @ GLSL-SOURCE  1C + @ K' @ GLSL-EVERY ;
VARIABLE PLAIN-UNITS   VARIABLE CUBE-UNITS
: PICTURED ( j -- )                  \ sampler j of the program gets its texture
  GLSL-UNIT DUP 0< IF DROP EXIT THEN
  1 OVER F AND LSHIFT OVER 10 AND IF CUBE-UNITS ELSE PLAIN-UNITS THEN DUP >R @ OR R> !  PLAIN-UNITS @ CUBE-UNITS @ AND ?OP
  DUP 2 LSHIFT .TEXTURES + S@ 2 LIVE DUP IF DUP IMAGE-OF DUP IF SWAP T-OBJECT @ = ?OP ELSE NIP THEN THEN SWAP GLSL-IMAGE ;
: ALL-SET  ( -- )                    \ program, arrays, textures
  10 FOR R@ 1- 30 * .ARRAYS + S. DUP @ IF 4 + @ 1 LIVE 0= ?OP ELSE DROP THEN NEXT
  PROG' @ 18 + @ GLSL-CHOOSE  VALUES!  FEEDS @ FOR R@ 1- FEED. SOURCED NEXT
  0 PLAIN-UNITS ! 0 CUBE-UNITS !  F' @ 20 + @ DUP IF FOR R@ 1- PICTURED NEXT ELSE DROP THEN ;
: ?READY   ( mode -- )
  7 U< 0= ?ENUM  .PROGRAM S@ 4 LIVE DUP 0= ?OP DUP PROG' ! 18 + @ 0= ?OP
  4 ON? IF .S-MASK S@ .S-MASK 4 + S@ XOR FF AND  .S-FUNC 4 + S@ .S-FUNC2 4 + S@ XOR OR  .S-FUNC 8 + S@ .S-FUNC2 8 + S@ XOR OR ?OP THEN
  TARGET! ;
\ Work: operations >> A. What has been asked since the GPU was idle may take it half a second, a single picture not much longer
: *>>A     ( u u -- u ) UM* DUP 3FF > IF 2DROP 7FFFFFFF ELSE 16 LSHIFT SWAP A RSHIFT OR 7FFFFFFF AND THEN ;
: RETIRE-LOAD ( -- )
  LOAD-COVERED @ IF LOAD-FENCE @ SETTLED? IF LOAD-COVERED @ NEGATE LOAD +!  0 LOAD-COVERED ! THEN THEN ;
: WORK     ( n instances -- )
  UM* 0= 0= OVER 0< OR 505 ?E  PG @ @ GLSL-COST *>>A  DUP 800000 > 505 ?E
  X1 @ X0 @ - Y1 @ Y0 @ - *  PG @ 4 + @ GLSL-COST *>>A  DUP 1400000 > 505 ?E  +
  RETIRE-LOAD  LOAD @ OVER + 1E0000 > IF WAIT-ALL THEN  LOAD +! ;
: STENCIL' ( func op -- bits )       \ fields; the front's place in register 2106
  S. DUP @ S-OP 3 LSHIFT  OVER 4 + @ S-OP 9 LSHIFT OR  SWAP 8 + @ S-OP 6 LSHIFT OR  SWAP S@ 200 - OR 8 LSHIFT ;
: MASKS'   ( func i -- n ) 2 LSHIFT .S-MASK + S@ FF AND 10 LSHIFT  SWAP S. DUP 8 + @ FF AND 8 LSHIFT SWAP 4 + @ 0 MAX FF MIN OR OR FF000000 OR ;
: SAY-TESTS ( -- )
  GLSL-LATE 2073 GPU-SAY  2 ON? T-HAS @ 1 AND AND IF 80000002 OR .Z-FUNC S@ 200 - 4 LSHIFT OR .Z-MASK S@ 2 LSHIFT OR THEN 2101 GPU-SAY
  4 ON? T-HAS @ 1 RSHIFT AND IF
    .S-FUNC .S-OP STENCIL' .S-FUNC2 .S-OP2 STENCIL' C LSHIFT OR 7 OR 2106 GPU-SAY  2 210B GPU-REGS .S-FUNC 0 MASKS' >GPU .S-FUNC2 1 MASKS' >GPU
  ELSE 0 2106 GPU-SAY THEN ;
: FACTOR'  ( field -- i ) S@ FACTOR T-OPAQUE @ IF DUP A = IF DROP 1 ELSE DUP B = OVER 10 = OR IF DROP 0 THEN THEN THEN ;
: BLEND-HALF ( factors equation -- n )
  S@ EQUATIONS ?LISTED DUP 2 > IF NIP 101 ELSE OVER FACTOR' ROT 4 + FACTOR' 8 LSHIFT OR THEN   \ min and max ignore factors
  SWAP 5 LSHIFT OR ;
: BLENDS   ( -- n )                  \ register BLEND_CONTROL; 20 does the same as 0, which stands for no blending
  0 ON? 0= IF 0 EXIT THEN
  .BLEND-F .BLEND-EQ BLEND-HALF  .BLEND-F 8 + .BLEND-EQ 4 + BLEND-HALF 10 LSHIFT OR  ?DUP 0= IF 20 THEN ;
: BYTE'    ( ~ -- n ) 437F0000 F* 3F000000 F+ F>N ;                   \ 0 to FF for 0 to 1
: ~>HALF   ( ~ -- half ) DUP 38800000 < IF DROP 0 ELSE D RSHIFT 1C000 - THEN ;
\ Each byte contains a factor. Hardware factors C through F use the constant.
: BLEND-CONSTANT? ( blend -- f )
  4 FOR DUP 1F AND C - 4 U< IF R> 2DROP -1 EXIT THEN 8 RSHIFT NEXT DROP 0 ;
: SAY-COLORS ( -- )
  COLORS' BLENDS DUP >R SAY-MIX
  R> BLEND-CONSTANT? 0= IF EXIT THEN
  8 20F0 GPU-REGS  4 0 BEGIN 2DUP > WHILE DUP 2 LSHIFT .BLEND-C + S@ DUP BYTE' DUP 7F MIN 8 LSHIFT OR OVER ~>HALF 10 LSHIFT OR >GPU >GPU 1+ REPEAT 2DROP ;
: SAY-SHAPE ( -- )                   \ the front (4: clockwise with line 0 on top; ours is the lowest), what is left out, lines, offset of the depth
  .LINE S@ 41800000 MIN 41800000 F* F>N 1 MAX  .FACE S@ 901 = IF 4 OR THEN  100000 OR
  1 ON? IF .CULL S@ DUP 404 = IF DROP 1 ELSE 405 = IF 2 ELSE 3 THEN THEN OR THEN
  6 ON? IF 800 OR .OFFSET S@ 2074 GPU-SAY .OFFSET 4 + S@ 2075 GPU-SAY THEN 2078 GPU-SAY ;
: GO?      ( mode n instances -- go? )   \ all has been checked but the size: tells all but what to draw
  OVER 0= OVER 0= OR IF 2DROP DROP 0 EXIT THEN
  BOX!  2 PICK 3 > IF .VIEW 4S@ WITHIN' THEN  ANY? .VIEW 8 + S@ .VIEW C + S@ * 0= 0= AND 0= IF 2DROP DROP 0 EXIT THEN    \ wide lines may reach out of it
  WORK DROP  .EMPTY S@ SCREEN? AND IF FIRST-CLEAR ALL-SET THEN
  SAY-TARGET SAY-TESTS SAY-COLORS SAY-SHAPE  .VIEW 4S@ .RANGE S@ .RANGE 4 + S@ SAY-VIEW  E00 20F8 GPU-SAY  Y0 @ Y1 @ SAY-BOX
  NEWS' SAY-PROGRAM -1 ;
: (ARRAYS) ( mode first n instances -- )
  P1 ?READY  P2 P3 OR P4 OR 0< ?VALUE  ALL-SET  P3 0= P4 0= OR IF EXIT THEN
  P2 P3 P4 GLSL-ENOUGH? 0= ?OP  P1 P3 P4 GO? IF P2 GLSL-INPUTS P1 P3 P4 GLSL-GO DRAWN' THEN ;
: WG-DRAWARRAYS 4 ARGS ['] (ARRAYS) GUARD ;
: GO-INDEXED ( mode n instances shift a -- )   \ indices of 1 << shift bytes from a on
  6 38 GPU-CMD  4 PICK PRIMITIVE 2 PICK A LSHIFT OR >GPU  2 PICK >GPU  3 PICK >GPU  0 >GPU  GPU-AT  NIP LSHIFT >GPU DROP ;
: (ELEMENTS) ( mode n type offset instances -- )
  P1 ?READY  P2 P4 OR P5 OR 0< ?VALUE
  P3 1405 = .EXT S@ 1 AND AND IF 2 ELSE P3 1403 = IF 1 ELSE P3 1401 = 0= ?ENUM 0 THEN THEN  >R
  1 R@ LSHIFT 1- P4 AND ?OP  .INDICES S@ 1 LIVE DUP 0= ?OP  ALL-SET  P2 0= P5 0= OR IF R> 2DROP EXIT THEN
  P2 1000000 U< 0= ?OP  DUP 14 + @ P4 - P2 R@ LSHIFT < ?OP  DUE OVER 1C + !                                ( b ) ( r: shift )
  DUP R@ P4 P2 BIGGEST'  DUP FFFFFF U< 0= ?OP  0 SWAP 1+ P5 GLSL-ENOUGH? 0= ?OP
  P1 P2 P5 GO? IF 0 GLSL-INPUTS  >R P1 P2 P5 R> R> SWAP 10 + @ P4 + GO-INDEXED DRAWN' ELSE R> 2DROP THEN ;
: WG-DRAWELEMENTS 5 ARGS ['] (ELEMENTS) GUARD ;

\ --- the picture comes back ---
: WG-FINISH ( -- ) ['] WAIT-ALL GUARD ;
: FRAME-FENCE ( -- ) FENCE FENCE# @ LOAD-FENCE ! LOAD @ LOAD-COVERED ! ;
\ An opaque preserving canvas may be copied immediately after flush. Submit its
\ cache fence early when enabled, up to once per group of fresh draws.
VARIABLE WG-EARLY-FENCE 0 WG-EARLY-FENCE !
: WG-IDLE-ACTION ( -- action ) 0 ;
: WG-REMEMBER-FLUSH ( -- healthy? ) 0 ;
: WG-FLUSH ( -- )
  LOST? IF EXIT THEN
  WG-EARLY-FENCE @ .FLAGS S@ 21 AND 20 = AND .DREW S@ AND .SNAP-BACK S@ SUBMITTED? 0= AND
  IF FRAME-FENCE ELSE GPU-GO THEN ;
: (READ)   ( x y w h format type to u -- )   \ what lies outside of the target stays as it was
  P5 1906 - 3 U< 0= ?ENUM  P6 1401 = P6 8363 = OR P6 8033 = OR P6 8034 = OR 0= ?ENUM  P5 1908 = P6 1401 = AND 0= ?OP
  P3 P4 OR 0< ?VALUE  P1 ?NEAR P2 ?NEAR  COLORED!  P7 0= ?VALUE  P3 P4 MAX 4000 > ?OP                     \ so lines * bytes fit
  P3 P4 * 0= IF EXIT THEN  P3 2 LSHIFT .OUT-ALIGN S@ 1- + .OUT-ALIGN S@ NEGATE AND                       ( line )
  P4 1- OVER * P3 2 LSHIFT + DUP 0< SWAP P8 > OR ?OP
  ALL-OF FIRST-CLEAR  ALL-OF P1 P2 P3 P4 WITHIN' ANY? 0= IF DROP EXIT THEN  WAIT-ALL
  T-AT @ T-LINE @ T-H @ * READ-CACHED-COLOR
  Y0 @ BEGIN DUP Y1 @ < WHILE                                          ( line y )
    DUP T-LINE @ * X0 @ 2 LSHIFT + T-AT @ +  OVER P2 - 3 PICK * X0 @ P1 - 2 LSHIFT + P7 +  X1 @ X0 @ - 2 LSHIFT POUR  1+ REPEAT 2DROP ;
: WG-READPIXELS 8 ARGS ['] (READ) GUARD ;

\ --- contexts: a number is 1 to 8, and above it how many there were ---
VARIABLE ALL-CTX                     \ how many there have been
: STATE-OF ( c -- state | 0 ) TABLES @ 0= IF DROP 0 EXIT THEN  DUP 7 AND C LSHIFT STATES + SWAP OVER .ID + @ OVER = SWAP 0= 0= AND AND ;
: WG-ON    ( c -- ) DUP CTX @ IF .ID S@ ELSE 0 THEN = IF DROP EXIT THEN  STATE-OF CTX !  0 LAST-AT !  -1 NEW-VALUES ! ;
: COLOR-BYTES ( -- n ) .WH S@ LINE-FOR .WH 4 + S@ * ;
: RELEASE-COLORS ( -- )
  CTX @ COLOR-OWNER @ = IF 0 COLOR-OWNER ! DUE COLOR-REUSE ! EXIT THEN
  .C-AT 4 + S@ COLOR-BYTES GIVE-BACK .C-AT S@ COLOR-BYTES GIVE-BACK ;
: NO-TARGETS ( -- )                  \ the pictures of this context go
  .Z-AT S@ COLOR-BYTES GIVE-BACK RELEASE-COLORS
  0 .C-AT S! 0 .C-AT 4 + S! 0 .Z-AT S! 0 .PICTURE 10 + S! ;
: CACHE-COLORS? ( bytes -- f )
  WG-CACHED-COLORS @ COLOR-AREA @ 0= 0= AND COLOR-OWNER @ 0= AND
  .FLAGS S@ 21 AND 20 = AND SWAP COLOR-SLOT @ SWAP U< 0= AND ;
: CLEAR-COLOR-RAM ( a bytes -- )
  .FLAGS S@ 1 AND IF 0 ELSE FF000000 THEN ROT ROT WIPE ;
: CACHED-COLORS ( bytes -- )
  COLOR-REUSE @ WAIT-FOR CTX @ COLOR-OWNER !
  2 FOR COLOR-AREA @ R@ 1- COLOR-SLOT @ * + DUP .C-AT R@ 1- 2 LSHIFT + S!
    2DUP SWAP CLEAR-COLOR-RAM OVER COLOR-CLEAN-XT EXECUTE NEXT DROP ;
: TARGETS  ( -- )                    \ room for them
  COLOR-BYTES DUP CACHE-COLORS? IF DUP CACHED-COLORS ELSE
    2 FOR DUP ROOM DUP .C-AT R@ 1- 2 LSHIFT + S! OVER CLEAR-COLOR-RAM NEXT
  THEN
  .FLAGS S@ 6 AND IF ROOM .Z-AT S! ELSE DROP THEN  GPU-NOTE @ DUP .SNAP-FRONT S! .SNAP-BACK S!
  1 .EMPTY S!  0 .DREW S!  -1 DIRTY ! ;
: SIZE!    ( w h -- ) 1 MAX 1000 MIN SWAP 1 MAX 1000 MIN .WH S! .WH 4 + S! ;
: SOME-TARGETS ( -- )               \ if there is no room, smaller ones, as the standard allows; without any the context is lost
  BEGIN ['] TARGETS CATCH ?DUP WHILE  NO-TARGETS  DUP 505 = 0=  .WH S@ .WH 4 + S@ * 2 < OR IF 1 .GONE S! THROW THEN DROP
    .WH S@ 1 RSHIFT .WH 4 + S@ 1 RSHIFT SIZE! REPEAT ;
: (SIZE)   ( w h -- ) NO-TARGETS P1 P2 SIZE! SOME-TARGETS ;
: WG-SIZE 2 ARGS ['] (SIZE) GUARD ;
: WG-SIZE? ( -- w h ) CTX @ IF .WH S@ .WH 4 + S@ ELSE 0 0 THEN ;
: START    ( -- )                    \ the state as a new context has it
  CTX @ .STATE + STATE# .STATE - ERASE
  START-AS BEGIN DUP 4 + @ WHILE  DUP 8 + @ OVER 4 + @ FOR OVER @ R@ 1- 2 LSHIFT + OVER SWAP S! NEXT DROP  C + REPEAT DROP
  0 0 WG-SIZE? .VIEW SET4  0 0 WG-SIZE? .SCISSOR SET4  10 FOR .ARRAYS R@ 1- 30 * +  ONE OVER 2C + S!  4 OVER 8 + S!  1406 SWAP C + S! NEXT  .DEFAULT-VAO S. VAO-SAVE ;
: FREE-CTX ( -- c | 0 )
  8 FOR 1 ALL-CTX +!  ALL-CTX @ 7 AND C LSHIFT STATES + .ID + @ 0= IF R> DROP ALL-CTX @ EXIT THEN NEXT 0 ;
: UNBIND   ( h field n -- )          \ this handle in n cells of the state: 0
  FOR 2DUP R@ 1- 2 LSHIFT + S@ = IF 0 OVER R@ 1- 2 LSHIFT + S! THEN NEXT 2DROP ;
: (DELETE) ( h kind -- )
  P1 0= IF EXIT THEN  P1 P2 LIVE ?DUP 0= IF P1 OBJ 8 + @ P1 = P1 OBJ @ 0= 0= AND ?OP EXIT THEN  >R
  P2 1 = IF R@ 28 + @ IF R> DROP EXIT THEN  P1 .VERTICES 2 UNBIND
    10 FOR P1 .ARRAYS R@ 1- 30 * + 4 + 1 UNBIND NEXT  1 R> 28 + ! P1 REAP-BUFFER EXIT THEN
  P2 7 = IF R> DELETE-VAO EXIT THEN
  P2 2 = IF P1 .TEXTURES 20 UNBIND  .TARGET S@ 5 LIVE ?DUP IF DUP 14 + @ P1 = IF DUP 10 + @ 8D41 = 0= IF 0 OVER 10 + ! 0 OVER 14 + ! THEN THEN DROP THEN  R@ NO-STORE THEN
  P2 3 = IF R@ 2C + @ IF 1 R> 28 + ! ELSE R> NO-SHADER THEN EXIT THEN
  P2 4 = IF .PROGRAM S@ P1 = IF 1 R> 24 + ! ELSE R> NO-PROGRAM THEN EXIT THEN
  P2 5 = IF P1 .TARGET 1 UNBIND THEN
  P2 6 = IF P1 .RB 1 UNBIND  .TARGET S@ 5 LIVE ?DUP IF
      DUP 14 + @ P1 = IF 0 OVER 10 + ! 0 OVER 14 + ! THEN  3 FOR DUP 20 + R@ 1- 2 LSHIFT + DUP @ P1 = IF 0 SWAP ! ELSE DROP THEN NEXT DROP THEN
    R@ 10 + @ R@ 14 + @ GIVE-BACK THEN
  0 R> ! ;
: WG-DELETE 2 ARGS ['] (DELETE) GUARD ;
\ Of an object that nobody knows any more: deleted, unless its context still uses it, bound or in a framebuffer: then 0
: HELD?    ( field n -- f )          \ is it in one of n cells of the state?
  0 SWAP FOR OVER R@ 1- 2 LSHIFT + S@ P1 = OR NEXT NIP ;
: IN-FRAMES? ( -- f )
  0 1000 FOR R@ 1- 8 LSHIFT TABLES @ + DUP @ 5 = OVER 4 + @ CTX @ = AND IF
    DUP 14 + @ P1 = OVER 10 + @ 8D41 = P2 6 = = AND  3 FOR OVER 20 + R@ 1- 2 LSHIFT + @ P1 = P2 6 = AND OR NEXT  ROT OR SWAP THEN DROP NEXT ;
: USED?    ( -- f )
  P2 1 = IF P1 BUFFER-HELD? EXIT THEN  P2 7 = IF P1 .VAO S@ = EXIT THEN
  P2 2 = IF .TEXTURES 20 HELD? IN-FRAMES? OR EXIT THEN  P2 5 = IF .TARGET 1 HELD? EXIT THEN
  P2 6 = IF .RB 1 HELD? IN-FRAMES? OR ELSE 0 THEN ;
: (LET-GO) ( h kind -- gone? ) USED? IF 0 ELSE (DELETE) -1 THEN ;
: WG-LET-GO ( h kind -- gone? )      \ in its own context, whichever is on
  TABLES @ 0= IF 2DROP -1 EXIT THEN  OVER OBJ  DUP 8 + @ 3 PICK =  OVER @ 3 PICK = AND 0= IF DROP 2DROP -1 EXIT THEN
  CTX @ >R  4 + @ CTX !  LOST? IF 2DROP -1 ELSE 2 ARGS ['] (LET-GO) CATCH IF -1 THEN THEN  R> CTX ! ;
: WG-KIND? ( h -- kind | 0 ) TABLES @ 0= OVER 0= OR IF DROP 0 EXIT THEN  DUP OBJ TUCK 8 + @ = IF @ ELSE DROP 0 THEN ;
: WG-ERROR! ( code -- ) LOST? IF DROP ELSE ERR THEN ;
: (IS?)    ( h kind -- f )
  P1 P2 LIVE ?DUP 0= IF 0 EXIT THEN
  P2 1 = IF DUP 28 + @ IF DROP 0 EXIT THEN THEN
  P2 3 = P2 4 = OR IF DROP 1 ELSE C + @ YES? THEN ;
: WG-IS? 2 ARGS ['] (IS?) GUARD1 ;
\ all that a context has
: (GONE)   ( -- )
  1000 FOR R@ 1- 8 LSHIFT TABLES @ + DUP @ OVER 4 + @ CTX @ = AND IF
    DUP @ >R  R@ 1 = R@ 6 = OR IF DUP 10 + @ OVER 14 + @ GIVE-BACK THEN  R@ 2 = IF DUP NO-STORE THEN  R@ 7 = IF DUP 10 + @ VAO# GIVE-BACK THEN
    R@ 3 = IF DUP NO-SHADER THEN  R> 4 = IF DUP UNLINK DUP 1C TEXT-OF GIVE-BACK DUP 30 + @ 1000 GIVE-BACK THEN  0 SWAP ! ELSE DROP THEN NEXT
  NO-TARGETS ;
: WG-GONE  ( c -- )
  STATE-OF ?DUP 0= IF EXIT THEN  CTX @ SWAP CTX !
  DEAD @ .TIMES S@ OPENED# @ = 0= OR 0= IF ['] (GONE) CATCH DROP THEN  0 .ID S!  0 LAST-AT !  -1 NEW-VALUES !
  CTX @ OVER = IF DROP 0 THEN CTX ! ;
VARIABLE GIVEN'   VARIABLE GIVEN#    \ of WG-OPEN
: NEWEST   ( w h flags -- c | 0 )
  FREE-CTX DUP 0= IF >R 2DROP DROP R> EXIT THEN
  DUP 7 AND C LSHIFT STATES + CTX !  .ID S!  .FLAGS S!  SIZE!  OPENED# @ .TIMES S!  0 .GONE S! 0 .ERROR S! 0 .EXT S! 0 .FRONT S!
  0 .C-AT S! 0 .C-AT 4 + S! 0 .Z-AT S!  0 .PICTURE 10 + S!
  0 LAST-AT !  -1 NEW-VALUES !  ['] SOME-TARGETS CATCH IF .ID S@ WG-GONE 0 ELSE START .ID S@ THEN ;
: WG-WEBGL2? ( -- f ) 0 ;
: WG-NEW   ( w h flags -- c | 0 ) DUP 40 AND TABLES @ 0= OR DEAD @ OR IF 2DROP DROP 0 ELSE NEWEST THEN ;
: BUILT    ( vs-text u fs-text u -- p )
  1 GLSL-COMPILE >R 0 GLSL-COMPILE R> 2DUP 0= SWAP 0= OR 505 ?E  GLSL-LINK DUP 0= 505 ?E  DUP GLSL-READY 0= 505 ?E ;
: SHEET    ( -- a u ) S" attribute vec2 p; uniform float z; void main() { gl_Position = vec4(p, z * 2. - 1., 1.); }" ;
CREATE CORNERS' BF800000 , BF800000 , 40400000 , BF800000 , BF800000 , 40400000 ,
: OPENING  ( -- )
  FLOATS-ON  TABLES @ TABLES# 0 ROT ROT WIPE  FOUND 600 ERASE  0 LATE-FIRST ! 0 LATE# ! 0 NEXT-PAGE ! 0 WG-RECYCLE-PAGE ! 0 WG-RECYCLE-END ! 0 LOAD ! 0 LOAD-COVERED ! 0 OBJ> ! 0 CTX ! 0 DEAD ! 0 SAID ! 0 LAST-AT !
  -1 DIRTY !  0 STRANGER !  ['] ROOM 'GPU-ROOM !  0 Y-DOWN !  0 ALL-CTX !
  RESERVE-COLORS
  GIVEN' @ TABLES# + GIVEN# @ TABLES# - GLSL-OPEN  GLSL-GPU
  SHEET S" precision highp float; uniform vec4 c; void main() { gl_FragColor = c; }" BUILT FILLER !
  SHEET S" precision highp float; uniform sampler2D s; uniform vec4 k; void main() { gl_FragColor = texture2D(s, gl_FragCoord.xy * k.xy + k.zw); }" BUILT COPIER !
  1000 ROOM SHEET' !  CORNERS' SHEET' @ 18 MOVE  10000 ROOM CONSTS !  0 CONSTS# ! ;
: WG-OPEN  ( a n -- ok? )
  0 TABLES !  0 CTX !  DUP 400000 < IF 2DROP 0 EXIT THEN  OVER 3F + -40 AND DUP GIVEN' ! DUP TABLES !  ROT - - GIVEN# !
  ['] OPENING CATCH IF 0 TABLES ! 0 ELSE -1 THEN ;
: WG-TIDY  ( -- )
  TABLES @ 0= IF EXIT THEN  DEAD @ 0= IF ['] WAIT-ALL CATCH IF EXIT THEN THEN
  DEAD @ 0= IF GIVEN' @ GIVEN# @ WG-OPEN DROP THEN ;
\ The picture is done: colors times alpha if the page did not do that itself; copied if the script wants to go on with it
: BACK     ( -- a ) .C-AT 1 .FRONT S@ - 2 LSHIFT + S@ ;   : FRONT' ( -- a ) .C-AT .FRONT S@ 2 LSHIFT + S@ ;
: PICTURE! ( -- )
  FRONT' .WH S@ .WH 4 + S@ .WH S@ LINE-FOR 1 .FLAGS S@ 1 AND IF 6880 ELSE A880 THEN .PICTURE S. HEADER!
  92A .PICTURE 20 + S!  2010 .PICTURE 24 + S!  FRONT' .PICTURE 28 + S!  .WH S@ .PICTURE 2C + S!  .WH 4 + S@ .PICTURE 30 + S!
  .WH S@ LINE-FOR .PICTURE 34 + S!  10 .PICTURE 38 + S! ;
: ONTO-SCREEN ( a -- ) T-AT !  .WH S@ DUP T-W ! LINE-FOR T-LINE !  .WH 4 + S@ T-H !  0 T-HAS ! 0 T-Z ! 0 T-OBJECT ! 0 T-OPAQUE !  ALL-OF ;
: (FRAME)  ( -- )
  .TARGET S@ 0 .TARGET S!  TARGET!  .TARGET S!  ALL-OF FIRST-CLEAR
  .FLAGS S@ 20 AND IF  BACK ONTO-SCREEN 6880 0 T>SOURCE  FRONT' ONTO-SCREEN SAY-TARGET STILL -1 DIRTY !  NO-DEPTH F 0 SAY-MIX  0 0 T-W @ T-H @ COPIED THEN
  .FLAGS S@ 11 AND 1 = IF BACK ONTO-SCREEN SAY-TARGET  NO-DEPTH 7 1000A00 SAY-MIX  0 0 0 0 0 FILL' THEN
  1 .FRONT S@ - .FRONT S!  .FLAGS S@ 20 AND 0= IF 1 .EMPTY S! THEN  0 .DREW S!  -1 DIRTY !  0 LAST-AT !  FRAME-FENCE
  FENCE# @ DUP .SNAP-FRONT S! .SNAP-BACK S! PICTURE! ;
: WITH     ( c xt -- )               \ in that context
  CTX @ IF .ID S@ ELSE 0 THEN >R  SWAP WG-ON EXECUTE  R> WG-ON ;
: FRAME'   ( -- new? ) LOST? IF 0 EXIT THEN  .DREW S@ 0= IF 0 EXIT THEN  ['] (FRAME) GUARD  .DREW S@ 0= ;
: WG-FRAME ( c -- new? ) ['] FRAME' WITH ;
: IMAGE'   ( -- image | 0 ) CTX @ 0= IF 0 EXIT THEN  .GONE S@ .TIMES S@ OPENED# @ = 0= OR DEAD @ OR .PICTURE 10 + S@ 0= OR IF 0 ELSE .PICTURE S. THEN ;
: WG-IMAGE ( c -- image | 0 ) ['] IMAGE' WITH ;
VARIABLE TO'   VARIABLE TO#
\ Reading this surface need only wait for the fence that covers its writes.
: PIXEL-SOURCE ( -- a )
  .DREW S@ IF .TARGET S@ 0 .TARGET S! TARGET! .TARGET S! ALL-OF FIRST-CLEAR BACK .SNAP-BACK S@
  ELSE FRONT' .SNAP-FRONT S@ THEN
  DUP SUBMITTED? IF WAIT-THROUGH RETIRE-LOAD ELSE DROP WAIT-ALL THEN
  DUP .WH S@ LINE-FOR .WH 4 + S@ * READ-CACHED-COLOR ;
: (PIXELS) ( -- )
  .WH S@ .WH 4 + S@ * 2 LSHIFT TO# @ > ?OP
  PIXEL-SOURCE
  .WH 4 + S@ FOR  .WH S@ LINE-FOR R@ 1- * OVER +  TO' @  .WH S@ 2 LSHIFT POUR
    .DREW S@ .FLAGS S@ 11 AND 1 = AND IF .WH S@ FOR TO' @ R@ 1- 2 LSHIFT + DUP @ TIMES-A SWAP ! NEXT THEN
    .WH S@ 2 LSHIFT TO' +! NEXT DROP ;
: PIXELS'  ( -- ) ['] (PIXELS) GUARD ;
: WG-PIXELS ( to bytes c -- ) SWAP TO# ! SWAP TO' ! ['] PIXELS' WITH ;
: OPAQUE-ROWS ( bytes -- a step row-bytes rows | 0 )
  LOST? IF DROP 0 EXIT THEN
  .FLAGS S@ 1 AND SWAP .WH S@ .WH 4 + S@ * 2 LSHIFT = 0= OR IF 0 EXIT THEN
  ['] PIXEL-SOURCE CATCH ?DUP IF CAUGHT 0 EXIT THEN
  .WH S@ LINE-FOR DUP .WH 4 + S@ 1- * ROT + SWAP NEGATE .WH S@ 2 LSHIFT .WH 4 + S@ ;
: WG-OPAQUE-ROWS ( bytes c -- a step row-bytes rows | 0 ) ['] OPAQUE-ROWS WITH ;


\ --- questions ---
: WG-GETERROR ( -- n ) CTX @ 0= IF 0 EXIT THEN  LOST? DROP  .ERROR S@ 0 .ERROR S! ;
: WG-LOST? ( -- f ) CTX @ 0= IF -1 EXIT THEN  LOST? ;
: WG-LOSE  ( -- ) LOST? 0= IF 1 .GONE S! 0 .ERROR S! 9242 ERR ELSE CTX @ IF 502 ERR THEN THEN ;
: WG-EXTENSIONS ( -- a u ) S" OES_element_index_uint OES_standard_derivatives ANGLE_instanced_arrays WEBGL_lose_context OES_vertex_array_object EXT_blend_minmax EXT_shader_texture_lod" ;
: ALIKE    ( a u a -- f )            \ whatever the case
  SWAP FOR OVER C@ OVER C@ XOR 5F AND IF R> 2DROP DROP 0 EXIT THEN 1+ SWAP 1+ SWAP NEXT 2DROP -1 ;
CREATE NAMES# 0 C, 16 C,  17 C, 18 C,  30 C, 16 C,  47 C, 12 C, 5A C, 17 C, 72 C, 10 C, 83 C, 16 C,
: WG-EXTENSION ( a u -- f )
  LOST? IF 2DROP 0 EXIT THEN
  7 FOR R@ 1- 2* NAMES# + >R  DUP R@ 1+ C@ = IF 2DUP R@ C@ WG-EXTENSIONS DROP + ALIKE ELSE 0 THEN R> DROP
    IF 2DROP 1 R> 1- LSHIFT .EXT S@ OR .EXT S! -1 EXIT THEN NEXT 2DROP 0 ;
: WG-PRECISION ( kind -- min max bits ) 8DF3 < IF 7F 7F 17 ELSE 1F 1E 0 THEN ;
\ getParameter: name, kind, how many, field of the state; + 100: the number itself; + 200: a handle of that kind
CREATE PARAMETERS
  846E , 112 , 2 , 0 ,      846D , 112 , 2 , 1 ,      8894 , 201 , 1 , .VERTICES ,   8895 , 201 , 1 , .INDICES ,
  8005 , 12 , 4 , .BLEND-C ,      80CA , 1 , 1 , .BLEND-F C + ,   80C8 , 1 , 1 , .BLEND-F 4 + ,   80CB , 1 , 1 , .BLEND-F 8 + ,   80C9 , 1 , 1 , .BLEND-F ,
  8009 , 1 , 1 , .BLEND-EQ ,      883D , 1 , 1 , .BLEND-EQ 4 + ,  C22 , 12 , 4 , .CLEAR-C ,       C23 , 13 , 4 , .MASK ,
  B45 , 1 , 1 , .CULL ,           8B8D , 204 , 1 , .PROGRAM ,     B73 , 2 , 1 , .CLEAR-Z ,        B74 , 1 , 1 , .Z-FUNC ,         B70 , 12 , 2 , .RANGE ,
  B72 , 3 , 1 , .Z-MASK ,         8CA6 , 205 , 1 , .TARGET ,      B46 , 1 , 1 , .FACE ,           8192 , 1 , 1 , .HINT ,          B21 , 2 , 1 , .LINE ,
  8038 , 2 , 1 , .OFFSET ,        2A00 , 2 , 1 , .OFFSET 4 + ,    8CA7 , 206 , 1 , .RB ,          80AA , 2 , 1 , .COVER ,         80AB , 3 , 1 , .COVER 4 + ,
  C10 , 11 , 4 , .SCISSOR ,       BA2 , 11 , 4 , .VIEW ,          B91 , 1 , 1 , .CLEAR-S ,        D05 , 1 , 1 , .OUT-ALIGN ,      CF5 , 1 , 1 , .IN-ALIGN ,
  9243 , 1 , 1 , .COLORS ,        9240 , 3 , 1 , .FLIP ,          9241 , 3 , 1 , .TIMES-A ,
  B92 , 1 , 1 , .S-FUNC ,         B97 , 1 , 1 , .S-FUNC 4 + ,     B93 , 1 , 1 , .S-FUNC 8 + ,     B98 , 1 , 1 , .S-MASK ,
  B94 , 1 , 1 , .S-OP ,           B95 , 1 , 1 , .S-OP 4 + ,       B96 , 1 , 1 , .S-OP 8 + ,
  8800 , 1 , 1 , .S-FUNC2 ,       8CA3 , 1 , 1 , .S-FUNC2 4 + ,   8CA4 , 1 , 1 , .S-FUNC2 8 + ,   8CA5 , 1 , 1 , .S-MASK 4 + ,
  8801 , 1 , 1 , .S-OP2 ,         8802 , 1 , 1 , .S-OP2 4 + ,     8803 , 1 , 1 , .S-OP2 8 + ,
  8B4D , 101 , 1 , 10 ,   851C , 101 , 1 , 1000 ,  8DFD , 101 , 1 , E0 ,   84E8 , 101 , 1 , 1000 ,  8872 , 101 , 1 , 10 ,  D33 , 101 , 1 , 1000 ,
  8DFC , 101 , 1 , F ,    8869 , 101 , 1 , 10 ,    8B4C , 101 , 1 , 0 ,    8DFB , 101 , 1 , F0 ,    D50 , 101 , 1 , 4 ,
  80A8 , 101 , 1 , 0 ,    80A9 , 101 , 1 , 0 ,     8B9A , 101 , 1 , 1401 , 8B9B , 101 , 1 , 1908 ,  86A3 , 111 , 0 , 0 ,  0 ,
: BITS'    ( name -- n | -1 )        \ of a pixel of the target
  DUP D52 = OVER D53 = OR OVER D54 = OR IF DROP 8 EXIT THEN  STATUS DROP
  DUP D55 = IF DROP T-OPAQUE @ IF 0 ELSE 8 THEN EXIT THEN  DUP D56 = IF DROP T-HAS @ 1 AND 18 * EXIT THEN
  D57 = IF T-HAS @ 1 RSHIFT 8 * ELSE -1 THEN ;
: (PARAMETER) ( name -- )
  P1 85B5 = .EXT S@ 10 AND 0= 0= AND IF .VAO S@ ANSWER-H EXIT THEN
  P1 84E0 = IF .UNIT S@ 84C0 + 1 ANSWER EXIT THEN
  P1 8069 = IF .UNIT S@ 0 UNIT' S@ ANSWER-H EXIT THEN  P1 8514 = IF .UNIT S@ -1 UNIT' S@ ANSWER-H EXIT THEN
  P1 D3A = IF 1000 WG-ANSWER ! 1000 WG-ANSWER 4 + ! 2 11 ANSWERS EXIT THEN
  P1 1F00 = IF S" WebKit" ANSWER-T EXIT THEN  P1 1F01 = IF S" WebKit WebGL" ANSWER-T EXIT THEN
  P1 1F02 = IF S" WebGL 1.0 (forth-os)" ANSWER-T EXIT THEN  P1 8B8C = IF S" WebGL GLSL ES 1.0 (forth-os)" ANSWER-T EXIT THEN
  P1 8B8B = .EXT S@ 2 AND 0= 0= AND IF .HINT 4 + S@ 1 ANSWER EXIT THEN
  P1 CAPS IN-LIST? DUP 0< IF DROP ELSE ON? 3 ANSWER EXIT THEN  P1 BITS' DUP 0< IF DROP ELSE 1 ANSWER EXIT THEN
  PARAMETERS BEGIN DUP @ DUP 0= ?ENUM P1 = 0= WHILE 10 + REPEAT >R     \ row
  R@ 4 + @ 200 AND IF R> C + @ S@ ANSWER-H EXIT THEN
  R@ 4 + @ 112 = IF ONE WG-ANSWER ! R> C + @ IF 457FC000 ELSE 41800000 THEN WG-ANSWER 4 + ! 2 12 ANSWERS EXIT THEN
  R@ 4 + @ 100 AND IF R@ C + @ WG-ANSWER ! ELSE R@ C + @ S. WG-ANSWER R@ 8 + @ 2 LSHIFT MOVE THEN  R@ 8 + @ R> 4 + @ FF AND ANSWERS ;
: WG-GETPARAMETER 1 ARGS ['] (PARAMETER) ASKED ;
: (TEXPARAMETER?) P1 THE-TEXTURE P2 TEX-FIELD @ 1 ANSWER ;   : WG-TEXPARAMETER? 2 ARGS ['] (TEXPARAMETER?) ASKED ;
: (BUFFER?) P1 THE-BUFFER P2 8764 = IF 14 ELSE P2 8765 = 0= ?ENUM 20 THEN + @ DUP 0= P2 8765 = AND IF DROP 88E4 THEN 1 ANSWER ;
: WG-BUFFER? 2 ARGS ['] (BUFFER?) ASKED ;
: BITS-OF  ( format name -- n )      \ 8D50 red 8D51 green 8D52 blue 8D53 alpha 8D54 depth 8D55 stencil
  8D50 - >R  DUP COLOR-KINDS IN-LIST? DUP 0< 0= IF
    NIP R> DUP 3 > IF 2DROP 0 ELSE SWAP 2 = IF DUP 3 = IF DROP 0 ELSE 1 = IF 6 ELSE 5 THEN THEN ELSE DROP 8 THEN THEN EXIT THEN
  DROP DEPTH-KINDS IN-LIST? R> DUP 4 = IF DROP 1 = IF 0 ELSE 18 THEN ELSE 5 = SWAP 1 < 0= AND 8 AND THEN ;
: (RB?)    ( target name -- )
  P1 8D41 = 0= ?ENUM  .RB S@ 6 OBJECT  P2 8D42 - 13 > ?ENUM
  P2 8D42 = IF 18 + @ 1 ANSWER EXIT THEN  P2 8D43 = IF 1C + @ 1 ANSWER EXIT THEN  P2 8D44 = IF 20 + @ DUP 0= IF DROP 8056 THEN 1 ANSWER EXIT THEN
  P2 8D50 - 6 U< 0= ?ENUM  20 + @ DUP IF P2 BITS-OF THEN 1 ANSWER ;
: WG-RENDERBUFFER? 2 ARGS ['] (RB?) ASKED ;
: (PART?)  ( target attachment name -- )
  P1 THE-FB  P2 OVER PART' @                                           ( fb x )
  DUP 0= IF 2DROP P3 8CD0 = 0= IF -1 ?ENUM THEN 0 1 ANSWER EXIT THEN
  P2 8CE0 = IF OVER 10 + @ ELSE 8D41 THEN ROT DROP                     ( x target )
  P3 8CD0 = IF NIP 8D41 = IF 8D41 ELSE 1702 THEN 1 ANSWER EXIT THEN  P3 8CD1 = IF DROP ANSWER-H EXIT THEN
  NIP DUP 8D41 = ?ENUM  P3 8CD2 = IF DROP 0 1 ANSWER EXIT THEN  P3 8CD3 = 0= ?ENUM DUP DE1 = IF DROP 0 THEN 1 ANSWER ;
: WG-ATTACHMENT? 3 ARGS ['] (PART?) ASKED ;
0 TABLES !
NATIVE-OFF
