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
\   WG-NEW ( w h flags -- c | 0 )  a context. flags as in getContext: 1 alpha 2 depth 4 stencil 10 premultipliedAlpha
\                                20 preserveDrawingBuffer; the usual is 13. antialias (8) we have not. This also does WG-ON
\   WG-ON ( c -- )               all words further down are for this one; cheap     WG-GONE ( c -- )  the canvas is gone
\   WG-SIZE ( w h -- )           canvas.width or height was set: empty again     WG-SIZE? ( -- w h ) drawingBufferWidth and Height
\   WG-FRAME ( c -- new? )       when the script's turn is over (requestAnimationFrame or another): what it drew becomes the
\                                picture, if it drew; and the next one starts empty, but with preserveDrawingBuffer
\   WG-IMAGE ( c -- image | 0 )  the picture for GL-USE, RECTANGLE of tiles.fth, no copy: colors times alpha. Its lowest line is
\                                the first: v goes from 1 at the top to 0. Ask again after each WG-FRAME: there are two
\   WG-PIXELS ( to c -- )        the same as w * h * 4 bytes R G B A, the highest line first: for toDataURL, drawImage, the
\                                canvas mode; waits for the GPU
\   WG-TIDY ( -- )               when a page is closed: all contexts, textures and shaders go
\   WG-ASIDE                     the glass can be drawn at any time between two words here: CLEAR of gpu.fth notices
\
\ --- results that are more than a number ---
\ getParameter and its like answer ( -- kind n ), n numbers at WG-ANSWER: kind 0 null, 1 whole, 2 ~, 3 boolean, 4 text (n
\ bytes there), 5 handle; +10: a list of n (Int32Array, Float32Array, an array of booleans), else n is 1
\
\ --- the calls, named and with arguments as in WebGL ---
\   WG-CREATEBUFFER WG-CREATETEXTURE WG-CREATEPROGRAM WG-CREATEFRAMEBUFFER WG-CREATERENDERBUFFER ( -- h )  WG-CREATESHADER ( type -- h )
\   WG-DELETE ( h kind -- )      kind 1 buffer 2 texture 3 shader 4 program 5 framebuffer 6 renderbuffer
\   WG-IS? ( h kind -- f )       isBuffer ..; as there, an object that was never bound is none
\   WG-BINDBUFFER WG-BINDTEXTURE WG-BINDFRAMEBUFFER WG-BINDRENDERBUFFER ( target h -- )   WG-ACTIVETEXTURE ( unit -- )
\   WG-BUFFERDATA ( target a u usage -- )   WG-BUFFERSUBDATA ( target offset a u -- )
\   WG-PIXELSTOREI ( name n -- )
\   WG-TEXIMAGE2D ( target level inner w h border format type a u -- )           a = 0: null
\   WG-TEXSUBIMAGE2D ( target level x y w h format type a u -- )
\   WG-TEXPICTURE ( target level inner format type a w h premul? -- )  from a picture, canvas or ImageData: R G B A, the
\   WG-TEXSUBPICTURE ( target level x y format type a w h premul? -- )   highest line first; premul?: colors are times alpha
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
\                                OES_element_index_uint OES_standard_derivatives ANGLE_instanced_arrays WEBGL_lose_context;
\                                WG-LOSE ( -- ) is its loseContext. No vertex array objects
\ How a script's values become these numbers is the caller's matter: a long is mod 2^32, a float rounded to 32 bits.
