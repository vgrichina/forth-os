\ domcanvas.fth: getContext("2d") for scripts, between dom.fth and canvas2d.fth. Load it after both. See ../BROWSER.md, "Scripts".
\ A context is a host object, its number the canvas of canvas2d.fth; gradients and patterns are, too. Each word takes its numbers from
\ the script first (they may run a script themselves), then says which canvas it means, and draws.
\   CANVAS-AT CANVAS-ROOM   memory for all of them: whoever loads this says where. 0: no canvas
HEX  NATIVE-OFF
VARIABLE CANVAS-AT   VARIABLE CANVAS-ROOM   0 CANVAS-ROOM !
VARIABLE C-2D   VARIABLE C-GRADIENT   VARIABLE C-PATTERN                \ classes
100 CONSTANT MOST-CANVASES  CREATE CANVASES MOST-CANVASES 8 * ALLOT   VARIABLE #CANVASES   0 #CANVASES !        \ element, canvas
VARIABLE C-N
: CANVAS-I  ( n offset -- a | 0 ) \ the entry with that element (0) or canvas (4)
  SWAP C-N !  CANVASES #CANVASES @ FOR 2DUP + @ C-N @ = IF NIP R> DROP EXIT THEN  8 + NEXT 2DROP 0 ;
: THIS-2D   ( -- ) C-2D @ THIS-HOST K-ON ;
: ~ARG      ( i -- ~ ) ARG V>FLOAT ;
: ~ARGS-FROM ( end start -- ~start .. ~end-1 ) BEGIN 2DUP > WHILE DUP >R ~ARG SWAP R> 1+ REPEAT 2DROP ;
: ~ARGS     ( n -- ~1 .. ~n ) 0 ~ARGS-FROM ;
: NEEDS     ( n -- ) ARGC > IF S" not enough arguments" JS-TYPEERROR THEN ;
: ON-2D     ( n -- ~1 .. ~n ) DUP NEEDS ~ARGS THIS-2D ;
VARIABLE FAILS                     \ kept: a function that throws a DOMException
: DOM-ERROR ( a u name u -- ) \ throws it
  FAILS @ KEPT >JS JUNDEF  2SWAP TEXT>V >JS TEXT>V >JS  2 JS-CALL IF S" ?" JS-TYPEERROR THEN JTHROW ;
: ?SIZE     ( ~r -- ) 0 ~< IF S" The radius provided is negative." S" IndexSizeError" DOM-ERROR THEN ;
: SOME~     ( i ~ -- ~ ) OVER ARG UNDEF? IF NIP ELSE DROP ~ARG THEN ;

LIB: 2D-LIB
: C-SAVE THIS-2D K-SAVE UNDEF ;   0 M: save                     : C-RESTORE THIS-2D K-RESTORE UNDEF ;   0 M: restore
: C-RESET THIS-2D K-RESET K-NOW @ K-UNOPAQUE UNDEF ;   0 M: reset
: C-SHIFT 2 ON-2D K-SHIFT UNDEF ;   2 M: translate              : C-SCALE 2 ON-2D K-SCALE UNDEF ;   2 M: scale
: C-TURN 1 ON-2D K-TURN UNDEF ;   1 M: rotate                   : C-TRANSFORM 6 ON-2D K-TRANSFORM UNDEF ;   6 M: transform
: C-PLAIN-M THIS-2D 3F800000 0 0 3F800000 0 0 K-SET-TRANSFORM UNDEF ;   0 M: resetTransform
: C-SET6 6 ON-2D K-SET-TRANSFORM UNDEF ;   6 M: _setTransform
: C-GET6 THIS-2D 6 FOR 6 R@ - 4 * K-MATRIX + @ FLOAT>V >JS NEXT 6 JARRAY JS> ;   0 M: _getTransform
: C-BEGIN THIS-2D K-BEGIN UNDEF ;   0 M: beginPath              : C-SHUT THIS-2D K-SHUT UNDEF ;   0 M: closePath
: C-MOVE 2 ON-2D K-MOVE UNDEF ;   2 M: moveTo                   : C-LINE 2 ON-2D K-LINE UNDEF ;   2 M: lineTo
: C-QUAD 4 ON-2D K-QUAD UNDEF ;   4 M: quadraticCurveTo         : C-CURVE 6 ON-2D K-CURVE UNDEF ;   6 M: bezierCurveTo
: C-RECT 4 ON-2D K-RECT UNDEF ;   4 M: rect
: C-ARC 5 NEEDS 5 F-ARG >R  5 ~ARGS 2PICK ?SIZE THIS-2D R> K-ARC UNDEF ;   5 M: arc
: C-ELLIPSE 7 NEEDS 7 F-ARG >R  2 ~ARG ?SIZE 3 ~ARG ?SIZE  7 ~ARGS THIS-2D R> K-ELLIPSE UNDEF ;   7 M: ellipse
: C-ARCTO 5 NEEDS 5 ~ARGS DUP ?SIZE THIS-2D K-ARCTO UNDEF ;   5 M: arcTo
\ A script may spend much of its frame in fills; look at the clock between completed drawing operations.
: C-FILL-RECT 4 ON-2D K-FILL-RECT WATCH UNDEF ;   4 M: fillRect       : C-CLEAR-RECT 4 ON-2D K-CLEAR-RECT UNDEF ;   4 M: clearRect
: C-STROKE-RECT 4 ON-2D K-STROKE-RECT UNDEF ;   4 M: strokeRect
: C-FILL 0 F-ARG THIS-2D K-FILL WATCH UNDEF ;   0 M: _fill             : C-CLIP 0 F-ARG THIS-2D K-CLIP UNDEF ;   0 M: _clip
: C-STROKE THIS-2D K-STROKE UNDEF ;   0 M: _stroke
: C-IN-PATH 2 F-ARG >R 2 ON-2D R> K-IN-PATH? BOOL>V ;   3 M: _inPath
: C-IN-STROKE 2 ON-2D K-IN-STROKE? BOOL>V ;   2 M: _inStroke

\ texts of a few words, by number
: TO-BAR    ( a u -- a u ) 2DUP BEGIN DUP IF OVER C@ 7C = 0= ELSE 0 THEN WHILE STEP REPEAT NIP - ;
: WORD-AT   ( i a u -- a u ) \ the i-th word of those, with | between them
  BEGIN 2PICK WHILE BEGIN OVER C@ 7C = 0= WHILE STEP REPEAT STEP ROT 1- ROT ROT REPEAT ROT DROP TO-BAR ;
: WORD-I    ( w u a u -- i -1 | 0 ) \ which of them is it?
  0 >R BEGIN DUP WHILE 2OVER 2OVER TO-BAR BYTES= IF 2DROP 2DROP R> -1 EXIT THEN
    BEGIN DUP IF OVER C@ 7C = 0= ELSE 0 THEN WHILE STEP REPEAT DUP IF STEP THEN  R> 1+ >R REPEAT 2DROP 2DROP R> DROP 0 ;
: CAPS S" butt|round|square" ;   : JOINS S" miter|round|bevel" ;   : ALIGNS S" start|center|end|left|right" ;
: BASES S" alphabetic|top|hanging|middle|ideographic|bottom" ;
: MODES S" source-over|source-in|source-out|source-atop|destination-over|destination-in|destination-out|destination-atop|lighter|copy|xor|multiply|screen|overlay|darken|lighten|color-dodge|color-burn|hard-light|soft-light|difference|exclusion" ;
: G-CAP THIS-2D K-ENDS @ CAPS WORD-AT TEXT>V ;   G: lineCap        : S-CAP 0 T-ARG THIS-2D CAPS WORD-I IF K-CAP THEN UNDEF ;   S: lineCap
: G-JOIN THIS-2D K-JOINS @ JOINS WORD-AT TEXT>V ;   G: lineJoin    : S-JOIN 0 T-ARG THIS-2D JOINS WORD-I IF K-CORNER-AS THEN UNDEF ;   S: lineJoin
: G-ALIGN THIS-2D K-ALIGNS @ ALIGNS WORD-AT TEXT>V ;   G: textAlign
: S-ALIGN 0 T-ARG THIS-2D ALIGNS WORD-I IF DUP 2 > IF 3 = IF 0 ELSE 2 THEN THEN K-ALIGN THEN UNDEF ;   S: textAlign
: G-BASE THIS-2D K-BASE @ BASES WORD-AT TEXT>V ;   G: textBaseline : S-BASE 0 T-ARG THIS-2D BASES WORD-I IF K-BASE-LINE THEN UNDEF ;   S: textBaseline
: G-MODE THIS-2D K-MODE @ MODES WORD-AT TEXT>V ;   G: globalCompositeOperation
: S-MODE 0 T-ARG THIS-2D MODES WORD-I IF K-OP-IS THEN UNDEF ;   S: globalCompositeOperation
: G-WIDTH THIS-2D K-WIDTHS @ FLOAT>V ;   G: lineWidth              : S-WIDTH 1 ON-2D K-WIDTH UNDEF ;   S: lineWidth
: G-MITER THIS-2D K-MITERS @ FLOAT>V ;   G: miterLimit             : S-MITER 1 ON-2D K-MITER UNDEF ;   S: miterLimit
: G-PHASE THIS-2D K-PHASE @ FLOAT>V ;   G: lineDashOffset          : S-PHASE 1 ON-2D K-DASH-FROM UNDEF ;   S: lineDashOffset
: G-ALPHA THIS-2D K-ALPHAS @ N>F FF N>F F/ F>V ;   G: globalAlpha  : S-ALPHA 1 ON-2D K-ALPHA UNDEF ;   S: globalAlpha
: G-SMOOTH THIS-2D K-SMOOTHS @ 0= 0= BOOL>V ;   G: imageSmoothingEnabled
: S-SMOOTH 0 F-ARG THIS-2D 0= 0= 1 AND K-SMOOTH UNDEF ;   S: imageSmoothingEnabled

\ colors as a script reads them: #rrggbb, or rgba(1, 2, 3, 0.5)
CREATE COLOR-BUF 30 ALLOT   VARIABLE COLOR#
: +COLOR    ( a u -- ) FOR COUNT COLOR-BUF COLOR# @ + C! 1 COLOR# +! NEXT DROP ;
: +PART     ( n -- ) %INT V>TEXT +COLOR ;
: +HEX2     ( c -- ) 2 FOR DUP R@ 1- 4 * RSHIFT F AND DUP 9 > IF 27 + THEN 30 + COLOR-BUF COLOR# @ + C! 1 COLOR# +! NEXT DROP ;
: +ALPHA    ( c -- ) \ as few digits as say it: hundredths, else thousandths
  DUP 64 * 7F + FF / DUP FF * 32 + 64 / 2PICK = IF NIP N>F 64 N>F ELSE DROP 3E8 * 7F + FF / N>F 3E8 N>F THEN F/ F>V V>TEXT +COLOR ;
: COLOR>V   ( rgba -- v )
  0 COLOR# !  DUP 18 RSHIFT FF = IF S" #" +COLOR DUP FF AND +HEX2 DUP 8 RSHIFT FF AND +HEX2 10 RSHIFT FF AND +HEX2 ELSE
    S" rgba(" +COLOR DUP FF AND +PART S" , " +COLOR DUP 8 RSHIFT FF AND +PART S" , " +COLOR DUP 10 RSHIFT FF AND +PART S" , " +COLOR
    18 RSHIFT +ALPHA S" )" +COLOR THEN  COLOR-BUF COLOR# @ TEXT>V ;
: INK>V     ( which -- v ) \ of fills or strokes
  8 * K-STYLES + DUP 4 + @ ?DUP IF NIP DUP 4 + @ 3 = IF C-PATTERN ELSE C-GRADIENT THEN @ HOST ELSE @ COLOR>V THEN ;
: >INK      ( which -- )
  >R 0 ARG C-GRADIENT @ HOST? DUP 0= IF DROP 0 ARG C-PATTERN @ HOST? THEN IF THIS-2D R> K-PAINT! EXIT THEN
  0 T-ARG THIS-2D R> K-STYLE ;
: G-FILL THIS-2D 0 INK>V ;   G: fillStyle      : S-FILL 0 >INK UNDEF ;   S: fillStyle
: G-LINES THIS-2D 1 INK>V ;   G: strokeStyle   : S-LINES 1 >INK UNDEF ;   S: strokeStyle
: SHADE>V   ( i -- v ) THIS-2D 4 * K-SHADE + @ FLOAT>V ;
: >SHADE    ( i -- ) \ 1 blur, 2 x, 3 y
  0 ~ARG THIS-2D  DUP K-FINITE? 0= IF 2DROP EXIT THEN  OVER 1 = OVER ~0< AND IF 2DROP ELSE SWAP 4 * K-SHADE + ! THEN ;
: G-SHADE THIS-2D K-SHADE @ COLOR>V ;   G: shadowColor
: S-SHADE 0 T-ARG THIS-2D K-CSS-COLOR IF K-SHADE ! THEN UNDEF ;   S: shadowColor
: G-BLUR 1 SHADE>V ;   G: shadowBlur      : S-BLUR 1 >SHADE UNDEF ;   S: shadowBlur
: G-SHX 2 SHADE>V ;   G: shadowOffsetX    : S-SHX 2 >SHADE UNDEF ;   S: shadowOffsetX
: G-SHY 3 SHADE>V ;   G: shadowOffsetY    : S-SHY 3 >SHADE UNDEF ;   S: shadowOffsetY

\ --- lists of numbers from a script: an array of them, or a typed array of floats; what is no number is 0 ---
401 CONSTANT MOST-LIST   CREATE FLOATS MOST-LIST 4 * ALLOT
: >NUMS     ( .. n -- ) BEGIN ?DUP WHILE 1- TUCK 4 * FLOATS + ! REPEAT ;                   \ no script may run between the two
: NUMS>     ( n -- .. ) 0 BEGIN 2DUP > WHILE DUP >R 4 * FLOATS + @ SWAP R> 1+ REPEAT 2DROP ;
: I-ARGS    ( from n -- .. ) OVER + SWAP BEGIN 2DUP > WHILE DUP I-ARG ROT ROT 1+ REPEAT 2DROP ;
: LISTED    ( v -- o n ) \ 0 0: no array
  %OBJ = IF DUP ARRAY? IF DUP LENGTH EXIT THEN THEN DROP 0 0 ;
: ITEM~     ( o i -- ~ ) \ the elements are after the block's two cells; past them, or no number: 0
  OVER ELEMS 4 + @ OVER U> IF 8 * SWAP ELEMS + 8 + V@ DUP NUMBER? IF V>F F>32 EXIT THEN THEN 2DROP 0 ;
: >FLOATS   ( v -- a n ) LISTED MOST-LIST MIN DUP >R FOR DUP R@ 1- ITEM~ R@ 1- 4 * FLOATS + ! NEXT DROP FLOATS R> ;
: C-DASH 0 ARG >FLOATS THIS-2D DUP 1D < IF K-DASH ELSE 2DROP THEN UNDEF ;   1 M: _setDash
: C-DASHES THIS-2D K-DASHES# @ DUP FOR DUP R@ - 4 * K-DASHES + @ FLOAT>V >JS NEXT JARRAY JS> ;   0 M: getLineDash
: C-ROUND 4 NEEDS 4 ARG >FLOATS DROP >R 4 ~ARGS THIS-2D R> K-ROUND-RECT UNDEF ;   5 M: _roundRect                  \ (x, y, w, h, 8 numbers)
\ a Path2D is a list: a number for the word, then its numbers
: PATH-STEP ( o i -- o i' ) \ no script runs here, whatever is in it
  2DUP ITEM~ ~>N >R 1+
  8 FOR 2DUP 8 R@ - + ITEM~ 8 R@ - 4 * FLOATS + ! NEXT             \ ITEM~ gives 0 past the end
  FLOATS DUP @ SWAP 4 + @  R@ 0 = IF K-MOVE 2 ELSE R@ 1 = IF K-LINE 2 ELSE
    FLOATS 8 + @ FLOATS C + @  R@ 2 = IF K-QUAD 4 ELSE R@ 3 = IF K-RECT 4 ELSE
    FLOATS 10 + @  R@ 4 = IF FLOATS 14 + @ K-ARC 6 ELSE R@ 5 = IF K-ARCTO 5 ELSE
    FLOATS 14 + @  R@ 6 = IF K-CURVE 6 ELSE
    FLOATS 18 + @ FLOATS 1C + @  R@ 7 = IF K-ELLIPSE 8 ELSE 2DROP 2DROP 2DROP 2DROP K-SHUT 0 THEN THEN THEN THEN THEN THEN THEN THEN
  R> DROP + ;
: ASIDE-WITH ( v -- .. ) \ K-ASIDE, and this path
  >R >R K-ASIDE R> R>  LISTED OVER IF >R 0 BEGIN DUP R@ < WHILE PATH-STEP REPEAT R> DROP THEN 2DROP ;
: C-PATH-FILL THIS-2D 1 F-ARG >R 0 ARG ASIDE-WITH R> K-FILL K-BACK UNDEF ;   2 M: _fillPath
: C-PATH-CLIP THIS-2D 1 F-ARG >R 0 ARG ASIDE-WITH R> K-CLIP K-BACK UNDEF ;   2 M: _clipPath
: C-PATH-STROKE THIS-2D 0 ARG ASIDE-WITH K-STROKE K-BACK UNDEF ;   1 M: _strokePath
: C-PATH-IN 1 ~ARG 2 ~ARG 3 F-ARG THIS-2D >R >R >R 0 ARG ASIDE-WITH R> R> R> K-IN-PATH? >R K-BACK R> BOOL>V ;   4 M: _pathIn

\ --- text ---
400 CONSTANT MOST-LETTERS   CREATE LETTERS16 MOST-LETTERS 2* ALLOT
: >LETTERS  ( i -- a n ) ARG V>S FLAT DUP LEN MOST-LETTERS MIN DUP >R FOR DUP R@ 1- CHAR@ R@ 1- 2* LETTERS16 + 2DUP C! SWAP 8 RSHIFT SWAP 1+ C! NEXT DROP LETTERS16 R> ;
: TEXT-ARGS ( -- a n ~x ~y ~max ) 3 NEEDS 1 ~ARG 2 ~ARG 3 7F800000 SOME~ >R >R >R 0 >LETTERS R> R> R> THIS-2D ;
: C-TEXT TEXT-ARGS K-TEXT UNDEF ;   3 M: fillText              : C-STROKE-TEXT TEXT-ARGS K-STROKE-TEXT UNDEF ;   3 M: strokeText
: C-MEASURE 0 >LETTERS THIS-2D K-MEASURE FLOAT>V >JS K-UP-DOWN SWAP FLOAT>V >JS FLOAT>V >JS 3 JARRAY JS> ;   1 M: _measure
: S-FONT 0 T-ARG THIS-2D K-FONT UNDEF ;   1 M: _setFont

\ --- gradients, patterns, pictures ---
: STYLE>V   ( s class -- v ) SWAP ?DUP IF SWAP @ HOST ELSE DROP S" no room for it" JS-RANGEERROR THEN ;
: C-LINEAR 4 ON-2D K-LINEAR C-GRADIENT STYLE>V ;   4 M: createLinearGradient
: C-RADIAL 6 NEEDS 2 ~ARG ?SIZE 5 ~ARG ?SIZE 6 ON-2D K-RADIAL C-GRADIENT STYLE>V ;   6 M: createRadialGradient
: CANVAS-SOURCE-PIXELS    ( k -- a w h | 0 ) K-PIXELS DUP 0= IF 2DROP DROP 0 THEN ;
VARIABLE SOURCING   0 SOURCING !     \ -1: a script asks for them, not the painter; domgl.fth then copies a WebGL canvas first
: NO-GL-SOURCE ( node -- 0 ) DROP 0 ;
VARIABLE 'GL-SOURCE   ' NO-GL-SOURCE 'GL-SOURCE !
VARIABLE 2D-SRC-OPAQUE   0 2D-SRC-OPAQUE !
: A-SOURCE  ( v -- a w h | 0 ) \ the pixels of a canvas or of a picture in the page
  0 2D-SRC-OPAQUE !
  C-NODE CLASS-AT HOST? 0= IF S" this is no picture" JS-TYPEERROR THEN  \ a handle; 'PIXELS wants the number of the tree that is laid out
  DUP 0 CANVAS-I ?DUP IF NIP 4 + @ DUP K-OPAQUE? 2D-SRC-OPAQUE ! CANVAS-SOURCE-PIXELS EXIT THEN
  DUP 'GL-SOURCE @ EXECUTE ?DUP IF >R ROT DROP R> EXIT THEN
  LAID-AT DUP 0< IF DROP 0 EXIT THEN  -1 SOURCING !  'PIXELS @ EXECUTE  0 SOURCING ! ;
: C-PATTERNED 2 I-ARG 0 F-ARG DROP >R 0 ARG A-SOURCE ?DUP 0= IF R> DROP NULL EXIT THEN THIS-2D R> K-PATTERN C-PATTERN STYLE>V ;   3 M: _pattern
: C-DRAW \ (picture, 8 numbers): from x y w h to x y w h
  9 NEEDS 9 1 ~ARGS-FROM 8 >NUMS  0 ARG A-SOURCE ?DUP 0= IF UNDEF EXIT THEN
  2D-SRC-OPAQUE @ K-SRC-OPAQUE !  THIS-2D 8 NUMS> K-DRAW UNDEF ;   9 M: _draw
: DATA-AT   ( v n -- a ) \ room for n bytes in a typed array of a script
  >R BYTES-OF DUP IF DROP R@ < IF DROP 0 THEN THEN DUP 0= IF S" too few bytes" JS-RANGEERROR THEN R> DROP ;
: PIXELS#   ( w h -- n ) 2DUP 2000 U< SWAP 2000 U< AND 0= IF S" too large" JS-RANGEERROR THEN * 4 * ;
VARIABLE DATA-A
: C-GET \ (bytes, x, y, w, h)
  1 4 I-ARGS  2DUP PIXELS# 0 ARG ROT DATA-AT DATA-A !  THIS-2D 4 >NUMS  DATA-A @ 4 NUMS> K-GET UNDEF ;   5 M: _get
: C-PUT \ (bytes, w, h, x, y, dx, dy, dw, dh)
  1 8 I-ARGS  8 >NUMS FLOATS @ FLOATS 4 + @ PIXELS# 0 ARG ROT DATA-AT DATA-A !  THIS-2D  DATA-A @ 8 NUMS> K-PUT UNDEF ;   9 M: _put

LIB: GRADIENT-LIB
: C-STOP \ (offset, color)
  2 NEEDS  0 ~ARG 1 T-ARG K-CSS-COLOR 0= IF S" The value provided could not be parsed as a color." S" SyntaxError" DOM-ERROR THEN
  OVER ~0< 3F800000 3PICK ~< OR IF S" The provided value is outside the range (0.0, 1.0)." S" IndexSizeError" DOM-ERROR THEN  C-GRADIENT @ THIS-HOST K-STOP UNDEF ;   2 M: addColorStop
LIB: PATTERN-LIB
: C-PATTERN-M 6 NEEDS 6 ~ARGS C-PATTERN @ THIS-HOST K-PATTERN-AS UNDEF ;   6 M: _setTransform

\ --- the element <canvas> ---
: CANVAS-OF ( node -- k | 0 ) 0 CANVAS-I DUP IF 4 + @ THEN ;
VARIABLE PIXELS-WAS
: NO-DIRECT-CANVAS ( n -- f ) DROP 0 ;
VARIABLE 'CANVAS-DIRECT?  ' NO-DIRECT-CANVAS 'CANVAS-DIRECT? !
: LAID-CANVAS ( n -- k | 0 ) \ the painter numbers the nodes of the tree that is laid out, we keep handles: LAID-AT of change.fth
  CANVASES #CANVASES @ FOR 2DUP @ LAID-AT = IF NIP 4 + @ R> DROP EXIT THEN 8 + NEXT 2DROP 0 ;
: CANVAS-PIXELS ( n -- a w h | 0 ) DUP 'CANVAS-DIRECT? @ EXECUTE IF DROP 0 EXIT THEN
  DUP LAID-CANVAS ?DUP IF NIP CANVAS-SOURCE-PIXELS ELSE PIXELS-WAS @ EXECUTE THEN ;
: NEW-CANVAS ( node -- v ) \ null if there is no room
  #CANVASES @ MOST-CANVASES = IF DROP NULL EXIT THEN  0 0 K-MAKE DUP 0= IF 2DROP NULL EXIT THEN
  #CANVASES @ 8 * CANVASES + 2DUP 4 + ! ROT SWAP !  1 #CANVASES +!  C-2D @ HOST ;
VARIABLE 2D-PAST     0 2D-PAST !
VARIABLE 2D-PAST-AT  0 2D-PAST-AT !
VARIABLE 2D-PAST-ROOM  0 2D-PAST-ROOM !
\ Optional snapshot storage is disposable if a real canvas needs the memory.
: 2D-GIVE-PAST ( -- f )
  2D-PAST-AT @ ?DUP IF K-FREE 0 2D-PAST-AT ! 0 2D-PAST ! -1 ELSE 0 THEN ;
: 2D-NO-PAST ( k -- ) 2D-PAST @ = IF 2D-GIVE-PAST DROP THEN ;
: NO-CANVAS-ANY ( k -- ) \ the script has lost its context
  DUP 2D-NO-PAST  DUP 4 CANVAS-I ?DUP IF -1 #CANVASES +! #CANVASES @ 8 * CANVASES + SWAP 8 MOVE THEN  K-GONE ;
: SAME-LIFE ( n -- ) DROP ;
LIB: CANVAS-LIB
: C-CONTEXT 0 N-ARG CANVAS-ROOM @ 0= IF DROP NULL EXIT THEN  DUP CANVAS-OF ?DUP IF NIP C-2D @ HOST ELSE NEW-CANVAS THEN ;   1 M: context
: C-RESIZE \ (context, w, h)
  1 2 I-ARGS 0 ARG C-2D @ HOST? 0= IF S" this is no context" JS-TYPEERROR THEN  DUP K-UNOPAQUE K-SIZE BOOL>V ;   3 M: resize
: C-FAILS 0 ARG KEEP FAILS ! UNDEF ;   1 M: fails

TEXT{ CANVAS-JS
(function ($, proto, gradients, patterns) { "use strict";
const G = globalThis, O = Object, own = {}; for (const k of O.getOwnPropertyNames(proto)) if (k[0] === "_") { own[k.slice(1)] = proto[k]; delete proto[k]; }
const { fill, clip, stroke, fillPath, clipPath, strokePath, inPath, inStroke, pathIn, setTransform, getTransform, setDash, roundRect, setFont, measure, pattern, draw, get, put } = own;
const pTransform = patterns._setTransform; delete patterns._setTransform;
const methods = (o, from) => { for (const k of O.getOwnPropertyNames(from)) { const d = O.getOwnPropertyDescriptor(from, k); O.defineProperty(o, k, d); } };
const odd = r => r === "evenodd", STEPS = "\x01p", bad = (m, name) => { throw new G.DOMException(m, name); }; $.fails(bad);
const corners = (x, y, w, h, r = 0) => { // eight numbers, clockwise: rx ry of each corner, made smaller if they do not fit
  r = Array.isArray(r) ? r : [r]; if (r.length < 1 || r.length > 4) throw new RangeError(r.length + " radii provided. Between one and four radii are necessary.");
  const p = r.map(v => typeof v === "object" && v ? [+v.x || 0, +v.y || 0] : [+v, +v]); for (const [a, b] of p) if (a < 0 || b < 0) throw new RangeError("Radius value is negative.");
  const at = i => p[i] || p[i - 2] || p[0], c = [at(0), at(1), at(2), at(3)].map(v => [...v]); if (w < 0) { [c[0], c[1], c[2], c[3]] = [c[1], c[0], c[3], c[2]]; } if (h < 0) { [c[0], c[1], c[2], c[3]] = [c[3], c[2], c[1], c[0]]; }
  const W = Math.abs(w), H = Math.abs(h), f = Math.min(1, W / (c[0][0] + c[1][0] || 1e-9), W / (c[2][0] + c[3][0] || 1e-9), H / (c[1][1] + c[2][1] || 1e-9), H / (c[3][1] + c[0][1] || 1e-9)); return c.flat().map(v => v * f); };
class Path2D {
  constructor(p) { O.defineProperty(this, STEPS, { value: p instanceof Path2D ? p[STEPS].slice() : [] }); if (typeof p === "string") svgPath(this, p); }
  moveTo(x, y) { this[STEPS].push(0, +x, +y); } lineTo(x, y) { this[STEPS].push(1, +x, +y); } quadraticCurveTo(a, b, x, y) { this[STEPS].push(2, +a, +b, +x, +y); } rect(x, y, w, h) { this[STEPS].push(3, +x, +y, +w, +h); }
  arc(x, y, r, a, b, back) { if (r < 0) bad("The radius provided (" + r + ") is negative.", "IndexSizeError"); this[STEPS].push(4, +x, +y, +r, +a, +b, back ? 1 : 0); } arcTo(a, b, x, y, r) { if (r < 0) bad("The radius provided (" + r + ") is negative.", "IndexSizeError"); this[STEPS].push(5, +a, +b, +x, +y, +r); }
  bezierCurveTo(a, b, c, d, x, y) { this[STEPS].push(6, +a, +b, +c, +d, +x, +y); } ellipse(x, y, rx, ry, t, a, b, back) { this[STEPS].push(7, +x, +y, +rx, +ry, +t, +a, +b, back ? 1 : 0); } closePath() { this[STEPS].push(8); }
  roundRect(x, y, w, h, r) { const c = corners(x, y, w, h, r), k = 0.5522847498, X = x + w, Y = y + h, a = w < 0 ? -1 : 1, b = h < 0 ? -1 : 1, q = 1 - k; // four curves
    this.moveTo(x + a * c[0], y); this.lineTo(X - a * c[2], y); this.bezierCurveTo(X - a * c[2] * q, y, X, y + b * c[3] * q, X, y + b * c[3]); this.lineTo(X, Y - b * c[5]); this.bezierCurveTo(X, Y - b * c[5] * q, X - a * c[4] * q, Y, X - a * c[4], Y);
    this.lineTo(x + a * c[6], Y); this.bezierCurveTo(x + a * c[6] * q, Y, x, Y - b * c[7] * q, x, Y - b * c[7]); this.lineTo(x, y + b * c[1]); this.bezierCurveTo(x, y + b * c[1] * q, x + a * c[0] * q, y, x + a * c[0], y); this.closePath(); this.moveTo(x, y); }
  addPath(p, m) { if (!m) { this[STEPS].push(...p[STEPS]); return; } const s = p[STEPS], size = [2, 2, 4, 4, 6, 5, 6, 8, 0]; const { a = 1, b = 0, c = 0, d = 1, e = 0, f = 0 } = m; // arcs keep their form: only moves and even scales are right for them
    for (let i = 0; i < s.length; i += size[s[i]] + 1) { const k = s[i], v = s.slice(i + 1, i + 1 + size[k]), at = j => { const x = v[j], y = v[j + 1]; v[j] = a * x + c * y + e; v[j + 1] = b * x + d * y + f; };
      if (k === 3) { const [x, y, w, h] = v; for (const [j, X, Y] of [[0, x, y], [1, x + w, y], [1, x + w, y + h], [1, x, y + h]]) this[STEPS].push(j, a * X + c * Y + e, b * X + d * Y + f); this[STEPS].push(8); continue; }
      at(0); if (k === 2 || k === 6 || k === 5) at(2); if (k === 6) at(4); const by = Math.hypot(a, b); if (k === 4) v[2] *= by; if (k === 5) v[4] *= by; if (k === 7) { v[2] *= by; v[3] *= by; v[4] += Math.atan2(b, a); } this[STEPS].push(k, ...v); } }
}
const svgPath = (p, s) => { // the letters of SVG's path data
  const t = []; for (let i = 0; i < s.length;) { const c = s[i]; if (" ,\t\n\r".includes(c)) { i++; continue; } if (!"+-.0123456789".includes(c)) { t.push(c); i++; continue; }
    if (t.flag > 0) { } let j = i + 1, dot = c === "."; for (; j < s.length; j++) { const d = s[j]; if (d === "." && !dot) dot = true; else if ((d === "e" || d === "E")) { dot = true; if (s[j + 1] === "-" || s[j + 1] === "+") j++; } else if (!(d >= "0" && d <= "9")) break; } t.push(+s.slice(i, j)); i = j; }
  let i = 0, k = "", x = 0, y = 0, x0 = 0, y0 = 0, cx = 0, cy = 0, was = ""; const n = () => typeof t[i] === "number" ? t[i++] : NaN;
  while (i < t.length) { if (typeof t[i] === "string") k = t[i++]; else if (k === "M") k = "L"; else if (k === "m") k = "l"; else if (!k || k === "z" || k === "Z") return; const r = k > "Z", X = r ? x : 0, Y = r ? y : 0, K = k.toUpperCase(); let a, b, c, d;
    if (K === "Z") { p.closePath(); x = x0; y = y0; } else if (K === "M") { x = x0 = X + n(); y = y0 = Y + n(); if (y !== y) return; p.moveTo(x, y); } else if (K === "L") { x = X + n(); y = Y + n(); if (y !== y) return; p.lineTo(x, y); } else if (K === "H") { x = X + n(); if (x !== x) return; p.lineTo(x, y); } else if (K === "V") { y = Y + n(); if (y !== y) return; p.lineTo(x, y); }
    else if (K === "C" || K === "S") { if (K === "C") { a = X + n(); b = Y + n(); } else { a = "CS".includes(was) && was ? 2 * x - cx : x; b = "CS".includes(was) && was ? 2 * y - cy : y; } c = X + n(); d = Y + n(); x = X + n(); y = Y + n(); if (y !== y) return; p.bezierCurveTo(a, b, c, d, x, y); cx = c; cy = d; }
    else if (K === "Q" || K === "T") { if (K === "Q") { a = X + n(); b = Y + n(); } else { a = "QT".includes(was) && was ? 2 * x - cx : x; b = "QT".includes(was) && was ? 2 * y - cy : y; } x = X + n(); y = Y + n(); if (y !== y) return; p.quadraticCurveTo(a, b, x, y); cx = a; cy = b; }
    else if (K === "A") { const rx = n(), ry = n(), turn = n(), big = n(), sweep = n(), px = x, py = y; x = X + n(); y = Y + n(); if (y !== y) return; svgArc(p, px, py, Math.abs(rx), Math.abs(ry), turn * Math.PI / 180, big, sweep, x, y); } else return;
    was = K; } };
const svgArc = (p, x1, y1, rx, ry, f, big, sweep, x2, y2) => { if (!rx || !ry) return p.lineTo(x2, y2); if (x1 === x2 && y1 === y2) return; const C = Math.cos(f), S = Math.sin(f), dx = (x1 - x2) / 2, dy = (y1 - y2) / 2, a = C * dx + S * dy, b = C * dy - S * dx;
  const l = a * a / (rx * rx) + b * b / (ry * ry); if (l > 1) { rx *= Math.sqrt(l); ry *= Math.sqrt(l); } const q = rx * rx * ry * ry, m = rx * rx * b * b + ry * ry * a * a, s = (big === sweep ? -1 : 1) * Math.sqrt(Math.max(0, (q - m) / m)), u = s * rx * b / ry, v = -s * ry * a / rx;
  p.ellipse(C * u - S * v + (x1 + x2) / 2, S * u + C * v + (y1 + y2) / 2, rx, ry, f, Math.atan2((b - v) / ry, (a - u) / rx), Math.atan2((-b - v) / ry, (-a - u) / rx), !sweep); };
class ImageData { constructor(a, b, c) { let data, width, height; if (typeof a === "object") { data = a; width = b; height = c === undefined ? a.length / 4 / b : c; if (width * height * 4 !== a.length) bad("The input data length is not equal to (4 * width * height).", "IndexSizeError"); } else { width = a = Math.trunc(a); height = b = Math.trunc(b); if (!(a > 0 && b > 0)) bad("The source width or height is zero.", "IndexSizeError"); if (a > 8191 || b > 8191) throw new RangeError("Out of memory at ImageData creation"); data = new Uint8ClampedArray(width * height * 4); }
  for (const [k, value] of O.entries({ data, width, height, colorSpace: "srgb" })) O.defineProperty(this, k, { value, enumerable: true }); } }
// A detached canvas uses the same Forth pixels as an on-screen canvas.
const backing = Symbol("backing"), owner = Symbol("owner");
class OffscreenCanvas {
  constructor(w,h) {
    if (arguments.length < 2) throw new TypeError("Expected width and height");
    const canvas = G.document.createElement("canvas");
    this[backing] = canvas; canvas[owner] = this;
    this.width = w; this.height = h;
  }
  get width() { return this[backing].width; }
  get height() { return this[backing].height; }
  set width(v) { this[backing].width = v >>> 0; }
  set height(v) { this[backing].height = v >>> 0; }
  getContext(kind, options) { return kind === "2d" ? this[backing].getContext(kind, options) : null; }
}
const sizes = p => p instanceof G.HTMLCanvasElement || p instanceof OffscreenCanvas ? [p.width, p.height] : p instanceof G.HTMLImageElement ? [p.naturalWidth, p.naturalHeight] : p instanceof ImageBitmap ? sizes(p.of) : null, whole = p => p instanceof ImageBitmap ? p.of : p instanceof OffscreenCanvas ? p[backing] : p;
class ImageBitmap { constructor(of) { this.of = of; [this.width, this.height] = sizes(of) || [0, 0]; } close() { this.width = this.height = 0; } }
const matrix = m => { const a = m && typeof m === "object" ? m : {}; return [a.a ?? a.m11 ?? 1, a.b ?? a.m12 ?? 0, a.c ?? a.m21 ?? 0, a.d ?? a.m22 ?? 1, a.e ?? a.m41 ?? 0, a.f ?? a.m42 ?? 0]; };
class DOMMatrix { constructor(m = [1, 0, 0, 1, 0, 0]) { if (m.length === 16) m = [m[0], m[1], m[4], m[5], m[12], m[13]]; [this.a, this.b, this.c, this.d, this.e, this.f] = m; } get is2D() { return true; } get isIdentity() { return "" + this.list() === "1,0,0,1,0,0"; } list() { return [this.a, this.b, this.c, this.d, this.e, this.f]; }
  multiply(o) { const [a, b, c, d, e, f] = matrix(o); return new DOMMatrix([this.a * a + this.c * b, this.b * a + this.d * b, this.a * c + this.c * d, this.b * c + this.d * d, this.a * e + this.c * f + this.e, this.b * e + this.d * f + this.f]); } translate(x = 0, y = 0) { return this.multiply({ e: x, f: y }); } scale(x = 1, y = x) { return this.multiply({ a: x, d: y }); }
  rotate(t = 0) { t *= Math.PI / 180; const c = Math.cos(t), s = Math.sin(t); return this.multiply({ a: c, b: s, c: -s, d: c }); } inverse() { const { a, b, c, d, e, f } = this, t = a * d - b * c; return new DOMMatrix([d / t, -b / t, -c / t, a / t, (c * f - d * e) / t, (b * e - a * f) / t]); } toString() { return "matrix(" + this.list().join(", ") + ")"; } }
let fonts = new WeakMap(); // the text of the font, as the script said it; one for each save()
const saveWas = proto.save, restoreWas = proto.restore, resetWas = proto.reset, fontOf = c => { let f = fonts.get(c); if (!f) fonts.set(c, f = ["10px sans-serif"]); return f; };
methods(proto, {
  save() { saveWas.call(this); const f = fontOf(this); f.push(f[f.length - 1]); }, restore() { restoreWas.call(this); const f = fontOf(this); if (f.length > 1) f.pop(); }, reset() { resetWas.call(this); fonts.delete(this); },
  get font() { const f = fontOf(this); return f[f.length - 1]; }, set font(s) { s = String(s).trim(); setFont.call(this, s); if (s.includes("px") || s.includes("em") || s.includes("pt") || s.includes("%")) { const f = fontOf(this); f[f.length - 1] = s; } },
  fill(p, r) { p instanceof Path2D ? fillPath.call(this, p[STEPS], odd(r)) : fill.call(this, odd(p)); }, clip(p, r) { p instanceof Path2D ? clipPath.call(this, p[STEPS], odd(r)) : clip.call(this, odd(p)); }, stroke(p) { p instanceof Path2D ? strokePath.call(this, p[STEPS]) : stroke.call(this); },
  isPointInPath(p, x, y, r) { return p instanceof Path2D ? pathIn.call(this, p[STEPS], x, y, odd(r)) : inPath.call(this, p, x, odd(y)); }, isPointInStroke(x, y) { return inStroke.call(this, x, y); },
  setTransform(a, b, c, d, e, f) { a === undefined || typeof a === "object" ? setTransform.apply(this, matrix(a)) : setTransform.call(this, a, b, c, d, e, f); }, getTransform() { return new DOMMatrix(getTransform.call(this)); },
  setLineDash(a) { a = [...a].map(Number); if (a.every(v => v >= 0 && v < Infinity)) setDash.call(this, a); }, roundRect(x, y, w, h, r) { roundRect.call(this, x, y, w, h, corners(x, y, w, h, r)); },
  measureText(s) { const [width, up, down] = measure.call(this, s); return { width, actualBoundingBoxLeft: 0, actualBoundingBoxRight: width, actualBoundingBoxAscent: up, actualBoundingBoxDescent: down, fontBoundingBoxAscent: up, fontBoundingBoxDescent: down, emHeightAscent: up, emHeightDescent: down, alphabeticBaseline: 0 }; },
  createPattern(p, how) { const n = { "": 6, repeat: 6, "repeat-x": 2, "repeat-y": 4, "no-repeat": 0 }[how === null ? "" : how]; if (n === undefined) bad("The provided type ('" + how + "') is not one of 'repeat', 'no-repeat', 'repeat-x', or 'repeat-y'.", "SyntaxError"); return pattern.call(this, whole(p), 0, n); },
  createConicGradient() { return this.createLinearGradient(0, 0, 0, 0); },
  drawImage(p, ...a) { const s = sizes(p); if (!s) throw new TypeError("The provided value is not of type '(CanvasImageSource)'"); const [w, h] = s; if (p instanceof G.HTMLCanvasElement && !(w && h)) bad("The image argument is a canvas element with a width or height of 0.", "InvalidStateError"); if (!w || !h) return;
    if (a.length === 2) a = [0, 0, w, h, a[0], a[1], w, h]; else if (a.length === 4) a = [0, 0, w, h, ...a]; else if (a.length !== 8) throw new TypeError(a.length + 1 + " is not a valid argument count for any overload."); draw.call(this, whole(p), ...a); },
  createImageData(a, b) { return typeof a === "object" ? new ImageData(a.width, a.height) : new ImageData(Math.abs(a), Math.abs(b)); },
  getImageData(x, y, w, h) { x = Math.trunc(x); y = Math.trunc(y); w = Math.trunc(w); h = Math.trunc(h); if (!w || !h) bad("The source " + (w ? "height" : "width") + " is 0.", "IndexSizeError"); if (w < 0) { x += w; w = -w; } if (h < 0) { y += h; h = -h; } const d = new ImageData(w, h); get.call(this, d.data, x, y, w, h); return d; },
  putImageData(d, x, y, a = 0, b = 0, w = d.width, h = d.height) { put.call(this, d.data, d.width, d.height, x, y, a, b, w, h); },
  getContextAttributes() { return { alpha: true, desynchronized: false, colorSpace: "srgb", willReadFrequently: false }; }, isContextLost() { return false; }
});
methods(patterns, { setTransform(m) { pTransform.apply(this, matrix(m)); } });
const CTX = "\x012d", num = (n, k, d) => { const s = n.getAttribute(k), v = parseInt(s, 10); return v >= 0 ? v : d; };
const fit = n => { const c = n[CTX]; if (c) { $.resize(c, num(n, "width", 300), num(n, "height", 150)); fonts.delete(c); } };
const C = G.HTMLCanvasElement.prototype; for (const [k, d] of [["width", 300], ["height", 150]]) O.defineProperty(C, k, { get() { return num(this, k, d); }, set(v) { v = Math.trunc(v) || 0; this.setAttribute(k, v < 0 ? d : v); }, enumerable: true, configurable: true });
for (const [k, value] of O.entries({ OffscreenCanvas, Path2D, ImageData, ImageBitmap, DOMMatrix, DOMMatrixReadOnly: DOMMatrix, createImageBitmap: p => sizes(p) ? Promise.resolve(new ImageBitmap(whole(p))) : Promise.reject(new TypeError("only pictures and canvases")) })) O.defineProperty(G, k, { value, writable: true, configurable: true });
return (what, n) => { // 0: getContext("2d"), 1: width or height was written
  if (what) return fit(n); if (n[CTX]) return n[CTX]; const c = $.context(n); if (!c) return null; O.defineProperty(n, CTX, { value: c }); O.defineProperty(c, "canvas", { value: n[owner] || n, enumerable: true }); fit(n); return c; };
})
}TEXT
: PROTO>JS  ( class -- ) @ CLASS-PROTO >JS ;
: 2D-CLASSES ( -- )
  0 S" CanvasRenderingContext2D" HOST-CLASS C-2D !  0 S" CanvasGradient" HOST-CLASS C-GRADIENT !  0 S" CanvasPattern" HOST-CLASS C-PATTERN !
  2D-LIB C-2D @ CLASS-PROTO DROP INSTALL  GRADIENT-LIB C-GRADIENT @ CLASS-PROTO DROP INSTALL  PATTERN-LIB C-PATTERN @ CLASS-PROTO DROP INSTALL
  ['] SAME-LIFE ['] NO-CANVAS-ANY C-2D @ CLASS-LIFE  ['] SAME-LIFE ['] K-LET-GO C-GRADIENT @ CLASS-LIFE  ['] SAME-LIFE ['] K-LET-GO C-PATTERN @ CLASS-LIFE ;
200 CONSTANT 2D-DIR-MAX
438 CONSTANT 2D-DIR-OVER-W
800 CONSTANT 2D-DIR-OVER-H
VARIABLE 2D-DIR-BOX    0 2D-DIR-BOX !
VARIABLE 2D-DIR-MBOX   0 2D-DIR-MBOX !
VARIABLE 2D-DIR-GL     0 2D-DIR-GL !
VARIABLE 2D-DIR-ACTIVE 0 2D-DIR-ACTIVE !
VARIABLE 2D-DIR-HANDLE 0 2D-DIR-HANDLE !
VARIABLE 2D-DIR-NODE   0 2D-DIR-NODE !
VARIABLE 2D-DIR-EDITS -1 2D-DIR-EDITS !
VARIABLE 2D-DIR-FRAME  0 2D-DIR-FRAME !
VARIABLE 2D-DIR-WAS-GL 0 2D-DIR-WAS-GL !
VARIABLE 2D-DIR-WAS-OPQ 0 2D-DIR-WAS-OPQ !
VARIABLE 2D-DIR-OVER   0 2D-DIR-OVER !
VARIABLE 2D-DIR-DEPTH  0 2D-DIR-DEPTH !
VARIABLE 2D-DIR-X  VARIABLE 2D-DIR-Y  VARIABLE 2D-DIR-W  VARIABLE 2D-DIR-H
VARIABLE 2D-DIR-CL VARIABLE 2D-DIR-CT VARIABLE 2D-DIR-CR VARIABLE 2D-DIR-CB
VARIABLE 2D-DIR-SW VARIABLE 2D-DIR-SH VARIABLE 2D-DIR-SRC
VARIABLE 2D-DIR-CLIP VARIABLE 2D-DIR-FOUND
: 2D-DIR-CLEAR ( -- ) 2D-DIR-BOX @ IF 2D-DIR-MBOX @ 3C ERASE THEN ;
: 2D-DIR-RESET ( -- )
  0 2D-DIR-ACTIVE ! 0 2D-DIR-NODE ! 0 2D-DIR-HANDLE ! -1 2D-DIR-EDITS ! 0 2D-DIR-FRAME ! 0 2D-DIR-WAS-GL !
  0 2D-DIR-WAS-OPQ ! 0 2D-DIR-OVER ! 2D-DIR-CLEAR ;
VARIABLE DRAWERS-WAS   VARIABLE DRAWN-WAS
: 2D-BEGINS ( -- ) \ with a page that has scripts
  DRAWERS-WAS @ EXECUTE  0 #CANVASES ! 0 2D-PAST ! 0 2D-PAST-AT !  2D-DIR-RESET  CANVAS-ROOM @ 0= IF EXIT THEN  CANVAS-AT @ CANVAS-ROOM @ K-ROOM  2D-CLASSES
  CANVAS-JS DUP 4 + SWAP @ ['] JS-RUN WITH-SCRIPT 0= IF COMPLAINED EXIT THEN
  JUNDEF NEW-OBJECT CANVAS-LIB OVER INSTALL O>V >JS  C-2D PROTO>JS C-GRADIENT PROTO>JS C-PATTERN PROTO>JS
  4 ['] JS-CALL WITH-SCRIPT 0= IF COMPLAINED EXIT THEN  JS> KEEP S" 2d" +CONTEXT ;
\ A layout in progress can temporarily hide handles. Keep invalidating if
\ we cannot prove a canvas is detached.
: 2D-ON-PAGE? ( node -- f ) HAND ?DUP IF IN-PAGE? ELSE -1 THEN ;
: 2D-FULL-DAMAGE ( x y w h node -- ) >R 2DROP 2DROP R> CANVAS-NEW ;
VARIABLE '2D-DAMAGE  ' 2D-FULL-DAMAGE '2D-DAMAGE !
\ Keep this geometry in step with PAINT-BOX and STEPS. Expand scaled
\ damage by a source row on both sides to include filtered samples.
VARIABLE 2D-DIRTY-Y   VARIABLE 2D-DIRTY-H   VARIABLE 2D-DIRTY-N
VARIABLE 2D-DIRTY-X   VARIABLE 2D-DIRTY-W
VARIABLE 2D-FIRST-Y   VARIABLE 2D-END-Y   VARIABLE 2D-STUCK
\ Compare against the last report. Unacknowledged changes stay in the box protocol.
VARIABLE 2D-PAST-W  VARIABLE 2D-PAST-H
VARIABLE 2D-CHECKED  VARIABLE 2D-LOW  VARIABLE 2D-HIGH
VARIABLE 2D-GAP-Y  VARIABLE 2D-GAP-H
VARIABLE 2D-GAP-BEFORE  VARIABLE 2D-GAP-AFTER  VARIABLE 2D-RECORDS
VARIABLE 2D-SAVED-Y  VARIABLE 2D-SAVED-H
VARIABLE '2D-SAME
: 2D-SAME-PLAIN ( a b cells -- f ) 4 * CELLS= ;
' 2D-SAME-PLAIN '2D-SAME !
NATIVE-ON
: 2D-CELLS= ( a b -- f ) 2D-DIRTY-W @ '2D-SAME @ EXECUTE ;
: 2D-SEED-PAST ( -- )
  2D-GIVE-PAST DROP
  K-W K-H * 4 * K-GRAB-ONCE ?DUP IF
    DUP 2D-PAST-AT ! K-BITS SWAP K-W K-H * K-COPY
    K-NOW @ 2D-PAST ! K-W 2D-PAST-W ! K-H 2D-PAST-H !
  THEN ;
: 2D-NOTE-GAP ( changed-y -- changed-y )
  2D-HIGH @ ?DUP IF
    OVER OVER - 2D-GAP-H @ > IF
      DUP 2D-GAP-Y ! OVER SWAP - 2D-GAP-H !
    ELSE DROP THEN
  THEN ;
: 2D-COMPARE-ROWS ( -- )
  0 2D-HIGH !  2D-DIRTY-Y @ 2D-DIRTY-H @ + 2D-LOW !
  2D-DIRTY-H @ FOR
    2D-DIRTY-Y @ 2D-DIRTY-H @ + R@ - DUP K-W * 2D-DIRTY-X @ + 4 * >R
    K-BITS R@ + 2D-PAST-AT @ R> + 2DUP 2D-CELLS= 0= IF
      2D-DIRTY-W @ K-COPY 2D-NOTE-GAP DUP 2D-LOW @ MIN 2D-LOW ! 1+ 2D-HIGH !
    ELSE 2DROP DROP THEN
  NEXT
  2D-LOW @ 2D-DIRTY-Y !  2D-HIGH @ 2D-LOW @ - 0 MAX 2D-DIRTY-H ! ;
: 2D-TIGHTEN ( -- )
  2D-CHECKED @ IF EXIT THEN  -1 2D-CHECKED !
  \ A repeated nearest-neighbor scale already compared the source rows.
  \ A pending solid fill can still replace the whole destination.
  K-NOW @ K-SCALE-CANVAS @ = 3C K-C @ 0= AND IF
    K-NOW @ 2D-NO-PAST K-SCALE-GAP-Y @ 2D-GAP-Y ! K-SCALE-GAP-H @ 2D-GAP-H ! EXIT
  THEN
  K-W K-H * 4 * 2D-PAST-ROOM @ U< 0= IF K-NOW @ 2D-NO-PAST EXIT THEN
  K-NOW @ 2D-PAST @ = IF
    K-W 2D-PAST-W @ = K-H 2D-PAST-H @ = AND IF 2D-COMPARE-ROWS ELSE 2D-SEED-PAST THEN EXIT THEN
  2D-PAST @ 0= 2D-PAST-W @ 2D-PAST-H @ * K-W K-H * U< OR IF 2D-SEED-PAST THEN ;
VARIABLE 2D-CROP-Y  VARIABLE 2D-CROP-H
: 2D-RECORD-ROWS ( rec -- y h )
  K-W K-H PAINT-PICTURE-ROWS  2D-CROP-H ! 2D-CROP-Y !
  DUP 0= IF EXIT THEN
  2D-DIRTY-Y @ 2D-CROP-Y @ - DUP 2D-CROP-H @ < OVER 2D-DIRTY-H @ + 0 > AND 0= IF DROP DROP 0 EXIT THEN
  OVER 2D-CROP-H @ = IF
    DUP 0 MAX >R  2D-DIRTY-H @ + OVER MIN R@ - >R DROP R> R> ROT + SWAP EXIT
  THEN
  2D-CROP-H @ 10 LSHIFT 2PICK / DUP 0= IF 2DROP EXIT THEN >R
  DUP 1- 0 MAX 10 LSHIFT R@ / 2PICK MIN
  SWAP 2D-DIRTY-H @ + 1+ 10 LSHIFT R> / 1+ 2PICK MIN
  OVER - >R NIP + R> ;
\ Map the parts on either side separately, including the usual scale
\ margin. Only a gap strictly inside both mapped parts is reported.
: 2D-SPLIT-ROWS ( rec -- )
  2D-DIRTY-Y @ 2D-SAVED-Y ! 2D-DIRTY-H @ 2D-SAVED-H !
  2D-GAP-Y @ 2D-SAVED-Y @ - 2D-DIRTY-H !
  DUP 2D-RECORD-ROWS DUP IF + ELSE 2DROP 0 THEN 2D-GAP-BEFORE !
  2D-GAP-Y @ 2D-GAP-H @ + DUP 2D-DIRTY-Y !
  2D-SAVED-Y @ 2D-SAVED-H @ + SWAP - 2D-DIRTY-H !
  2D-RECORD-ROWS IF 2D-GAP-AFTER ! ELSE DROP THEN
  2D-SAVED-Y @ 2D-DIRTY-Y ! 2D-SAVED-H @ 2D-DIRTY-H ! ;
: 2D-PAINT-GAP ( -- y end true | false )
  2D-RECORDS @ 1 = 0= IF 0 EXIT THEN
  2D-GAP-BEFORE @ DUP 2D-FIRST-Y @ > IF
    2D-GAP-AFTER @ 2DUP < OVER 2D-END-Y @ < AND IF -1 EXIT THEN
    2DROP 0 EXIT
  THEN DROP 0 ;
: 2D-COLLECT-ROWS ( rec -- )
  DUP REPLACED-RECORD? OVER NODE-AT 2D-DIRTY-N @ = AND IF
    DUP STUCK-RECORD? IF DROP -1 2D-STUCK ! ELSE
      2D-TIGHTEN 2D-DIRTY-H @ IF
        1 2D-RECORDS +!  2D-RECORDS @ 1 = 2D-GAP-H @ 0= 0= AND IF DUP 2D-SPLIT-ROWS THEN
        2D-RECORD-ROWS ?DUP IF
          OVER + 2D-END-Y @ MAX 2D-END-Y ! 2D-FIRST-Y @ MIN 2D-FIRST-Y !
        ELSE DROP THEN
      ELSE DROP THEN
    THEN
  ELSE DROP THEN ;
: 2D-PAINT-ROWS ( x y w h node -- y end true | false )
  LAID-AT 2D-DIRTY-N !  2D-DIRTY-H ! 2D-DIRTY-W ! 2D-DIRTY-Y ! 2D-DIRTY-X !
  \ Only columns inside the reported rectangle can differ from the snapshot.
  2D-DIRTY-X @ K-W U< 2D-DIRTY-W @ 1 K-W 2D-DIRTY-X @ - 1+ WITHIN AND 0= IF
    0 2D-DIRTY-X ! K-W 2D-DIRTY-W ! THEN
  D-CHANGED? D-BUSY? OR 2D-DIRTY-N @ 1 < OR IF K-NOW @ 2D-NO-PAST 0 EXIT THEN
  2D-DIRTY-N @ PAINT-TRANSPARENT? IF K-NOW @ 2D-NO-PAST 0 0 -1 EXIT THEN
  0 2D-GAP-H ! 0 2D-GAP-BEFORE ! 0 2D-GAP-AFTER ! 0 2D-RECORDS !
  7FFFFFFF 2D-FIRST-Y !  -80000000 2D-END-Y !  0 2D-STUCK ! 0 2D-CHECKED ! -1 LAST-NODE !
  ['] 2D-COLLECT-ROWS FOR-BOXES
  -1 LAST-NODE !  2D-STUCK @ IF K-NOW @ 2D-NO-PAST 0 EXIT THEN
  2D-FIRST-Y @ 2D-END-Y @ 2DUP < IF -1 ELSE
    2DROP 2D-CHECKED @ IF 0 0 -1 ELSE 0 THEN
  THEN ;
: 2D-DIR-RIGHT ( -- x ) 2D-DIR-X @ 2D-DIR-W @ + ;
: 2D-DIR-BOTTOM ( -- y ) 2D-DIR-Y @ 2D-DIR-H @ + ;
: 2D-DIR-SAMPLING? ( -- f )
  2D-DIR-W @ 2D-DIR-SW @ < 0= 2D-DIR-H @ 2D-DIR-SH @ < 0= AND ;
: 2D-DIR-BOX-OVER? ( rec pad -- f )
  >R
  DUP C + @ R@ + 1 < OVER 10 + @ R@ + 1 < OR IF DROP R> DROP 0 EXIT THEN
  DUP 4 + @ OVER C + @ + R@ + 2D-DIR-CL @ >
  OVER 4 + @ R@ - 2D-DIR-CR @ < AND
  OVER 8 + @ R@ - 2D-DIR-CB @ < AND
  SWAP DUP 8 + @ SWAP 10 + @ + R> + 2D-DIR-CT @ > AND ;
: 2D-DIR-OVERLAP? ( rec -- f )
  2D-DIR-CLIP @ ?DUP IF 0 2D-DIR-BOX-OVER? 0= IF DROP 0 EXIT THEN THEN
  DUP C@ DUP 2 = IF 2DROP -1 EXIT THEN
  7 = IF DUP 1C + @ ELSE 0 THEN 2D-DIR-BOX-OVER? ;
: 2D-DIR-CLIP-APPLY ( rec -- f )
  DUP 18 + @ IF DROP 0 EXIT THEN
  DUP 4 + @ DUP 2D-DIR-CL @ MAX 2D-DIR-CL !  OVER C + @ + 2D-DIR-CR @ MIN 2D-DIR-CR !
  DUP 8 + @ DUP 2D-DIR-CT @ MAX 2D-DIR-CT !  SWAP 10 + @ + 2D-DIR-CB @ MIN 2D-DIR-CB !
  2D-DIR-CL @ 2D-DIR-CR @ <  2D-DIR-CT @ 2D-DIR-CB @ < AND
  2D-DIR-CL @ 2D-DIR-X @ - 0 8000 WITHIN AND
  2D-DIR-CT @ 2D-DIR-Y @ - 0 8000 WITHIN AND
  2D-DIR-RIGHT 2D-DIR-CR @ - 0 8000 WITHIN AND
  2D-DIR-BOTTOM 2D-DIR-CB @ - 0 8000 WITHIN AND ;
: 2D-DIR-REC? ( rec -- f )
  DUP C@ 3 = OVER 18 + @ 2D-DIR-NODE @ = AND
  SWAP 14 + @ DUP -4 AND 8 = SWAP 3 AND 1 = 0= AND AND ;
: 2D-DIR-FIT ( fit -- )
  2 < IF EXIT THEN
  2D-DIR-SW @ 2D-DIR-H @ * 2D-DIR-SH @ / 1 MAX 2D-DIR-W @ MIN
  2D-DIR-SH @ 2D-DIR-W @ * 2D-DIR-SW @ / 1 MAX 2D-DIR-H @ MIN
  2D-DIR-H @ OVER - 2 / 2D-DIR-Y +! 2D-DIR-H !
  2D-DIR-W @ OVER - 2 / 2D-DIR-X +! 2D-DIR-W ! ;
: 2D-DIR-BOUNDS ( rec -- f )
  DUP 1C + @ FFFF AND IF DROP 0 EXIT THEN
  DUP 4 + @ 2D-DIR-X ! DUP 8 + @ 2D-DIR-Y ! DUP C + @ 2D-DIR-W ! DUP 10 + @ 2D-DIR-H !
  2D-DIR-W @ 1 4000 WITHIN 2D-DIR-H @ 1 4000 WITHIN AND 0= IF DROP 0 EXIT THEN
  14 + @ 3 AND 2D-DIR-FIT
  2D-DIR-X @ 2D-DIR-CL !  2D-DIR-Y @ 2D-DIR-CT !
  2D-DIR-RIGHT 2D-DIR-CR !  2D-DIR-BOTTOM 2D-DIR-CB ! -1 ;
: 2D-DIR-SAFE-LIST? ( a n -- f )
  0 2D-DIR-FOUND ! 0 2D-DIR-CLIP ! 0 2D-DIR-OVER ! 0 2D-DIR-DEPTH !
  FOR DUP C@
    DUP 8 = IF DROP 1 2D-DIR-DEPTH +! ELSE
    DUP 9 = IF DROP 2D-DIR-DEPTH @ 0= IF DROP R> DROP 0 EXIT THEN -1 2D-DIR-DEPTH +! ELSE
    5 = IF DUP 2D-DIR-CLIP ! ELSE
      DUP 2D-DIR-REC? IF
        2D-DIR-FOUND @ 2D-DIR-DEPTH @ OR IF DROP R> DROP 0 EXIT THEN
        DUP 2D-DIR-BOUNDS 0= IF DROP R> DROP 0 EXIT THEN
        2D-DIR-CLIP @ ?DUP IF 2D-DIR-CLIP-APPLY 0= IF DROP R> DROP 0 EXIT THEN THEN
        -1 2D-DIR-FOUND !
      ELSE 2D-DIR-FOUND @ IF
        DUP C@ ?DUP IF
          DROP DUP 2D-DIR-OVERLAP? IF -1 2D-DIR-OVER ! THEN
        THEN
      THEN THEN
    THEN THEN THEN
    20 + NEXT DROP
  2D-DIR-DEPTH @ IF 0 EXIT THEN
  2D-DIR-FOUND @ 2D-DIR-W @ 1 4000 WITHIN AND 2D-DIR-H @ 1 4000 WITHIN AND 2D-DIR-SAMPLING? AND ;
NATIVE-OFF
: 2D-DIR-ALLOW? ( -- f )
  2D-DIR-BOX @ IF 2D-DIR-MBOX @ 40 + @ 0= 0= ELSE 0 THEN ;
: 2D-DIR-NO-GL? ( -- f )
  2D-DIR-GL @ ?DUP IF @ 0= ELSE -1 THEN ;
: 2D-DIR-PUBLISH ( -- )
  2D-DIR-BOX @ 0= IF EXIT THEN
  2D-DIR-MBOX @ >R
  2D-DIR-ACTIVE @ IF
    -1 R@ !
    2D-DIR-X @ R@ 4 + !  2D-DIR-Y @ R@ 8 + !
    2D-DIR-W @ R@ C + !  2D-DIR-H @ R@ 10 + !  0 R@ 14 + !
    2D-DIR-SW @ R@ 18 + !  2D-DIR-SH @ R@ 1C + !
    2D-DIR-SRC @ R@ 20 + !  2D-DIR-FRAME @ R@ 24 + !
    CANVASES 4 + @ K-OPAQUE? R@ 28 + !  EDITS# @ R@ 2C + !
    2D-DIR-OVER @ R@ 30 + !
    2D-DIR-CL @ 2D-DIR-X @ -  2D-DIR-CT @ 2D-DIR-Y @ - 10 LSHIFT OR  R@ 34 + !
    2D-DIR-RIGHT 2D-DIR-CR @ -  2D-DIR-BOTTOM 2D-DIR-CB @ - 10 LSHIFT OR  R@ 38 + !
  ELSE 0 R@ ! THEN R> DROP ;
: 2D-DIR-STOP ( -- )
  0 2D-DIR-OVER !
  2D-DIR-ACTIVE @ IF
    0 2D-DIR-ACTIVE ! 0 2D-DIR-NODE ! 0 2D-DIR-HANDLE !
    2D-DIR-PUBLISH  1 EDITS# +!
  ELSE
    0 2D-DIR-NODE ! 0 2D-DIR-HANDLE ! 2D-DIR-PUBLISH
  THEN ;
: 2D-DIR-PIXELS? ( -- f )
  #CANVASES @ 1 = IF
    CANVASES 4 + @ K-PIXELS 2D-DIR-SH ! 2D-DIR-SW ! 2D-DIR-SRC !
    2D-DIR-SRC @ 0= 0=
    2D-DIR-SW @ 1 2D-DIR-MAX 1+ WITHIN AND
    2D-DIR-SH @ 1 2D-DIR-MAX 1+ WITHIN AND EXIT
  THEN 0 ;
: 2D-DIR-SAME-SIZE? ( -- f )
  2D-DIR-SW @ >R 2D-DIR-SH @ >R 2D-DIR-PIXELS? IF
    2D-DIR-SH @ R> = 2D-DIR-SW @ R> = AND
  ELSE R> R> 2DROP 0 THEN ;
: 2D-DIR-SAFE? ( -- f )
  #STUCK @ IF 0 EXIT THEN
  2D-DIR-NO-GL? 0= IF 0 EXIT THEN
  2D-DIR-PIXELS? 0= IF 0 EXIT THEN
  CANVASES @ DUP 2D-ON-PAGE? 0= IF DROP 0 EXIT THEN
  LAID-AT DUP 0 > 0= IF DROP 0 EXIT THEN
  DUP 2D-DIR-NODE !
  DUP 1+ 0 D-BOUNDS? 0= IF 0 EXIT THEN
  U-TOP @ U-DOWN @ OVER - DUP 0 > 0= IF 2DROP 0 EXIT THEN
  PAINT-LIST 2D-DIR-SAFE-LIST?
  DUP IF 2D-DIR-OVER @ IF DROP
    CANVASES 4 + @ K-OPAQUE?
    2D-DIR-CR @ 2D-DIR-CL @ - 2D-DIR-OVER-W > 0= AND
    2D-DIR-CB @ 2D-DIR-CT @ - 2D-DIR-OVER-H > 0= AND
  THEN THEN ;
: 2D-DIR-FAST-ACTIVE? ( -- f )
  EDITS# @ 2D-DIR-EDITS @ =
  CANVASES @ 2D-DIR-HANDLE @ = AND
  CANVASES @ LAID-AT 2D-DIR-NODE @ = AND
  2D-DIR-NO-GL? AND
  2D-DIR-OVER @ 0= CANVASES 4 + @ K-OPAQUE? OR AND
  IF 2D-DIR-SAME-SIZE? ELSE 0 THEN ;
: 2D-DIR-FAST-IDLE? ( -- f )
  EDITS# @ 2D-DIR-EDITS @ =
  CANVASES @ 2D-DIR-HANDLE @ = AND
  2D-DIR-NO-GL? 0= 0= 2D-DIR-WAS-GL @ = AND
  CANVASES 4 + @ K-OPAQUE? 0= 0= 2D-DIR-WAS-OPQ @ = AND
  IF 2D-DIR-SAME-SIZE? ELSE 0 THEN ;
: 2D-DIR-PREPARE ( -- )
  2D-DIR-ALLOW? 0= IF 2D-DIR-STOP EXIT THEN
  #CANVASES @ 1 = 0= IF 2D-DIR-STOP EXIT THEN
  D-BUSY? IF 2D-DIR-STOP EXIT THEN
  D-CHANGED? IF ['] D-UPDATE CATCH IF 2D-DIR-STOP EXIT THEN THEN
  2D-DIR-ACTIVE @ IF
    2D-DIR-FAST-ACTIVE? IF EXIT THEN
  ELSE
    2D-DIR-FAST-IDLE? IF EXIT THEN
  THEN
  EDITS# @ 2D-DIR-EDITS !
  CANVASES @ 2D-DIR-HANDLE !
  2D-DIR-NO-GL? 0= 0= 2D-DIR-WAS-GL !
  CANVASES 4 + @ K-OPAQUE? 0= 0= 2D-DIR-WAS-OPQ !
  2D-DIR-SAFE? IF
    2D-DIR-ACTIVE @ 0= IF
      -1 2D-DIR-ACTIVE !  1 2D-DIR-FRAME +!  CANVASES 4 + @ 2D-NO-PAST
    THEN
    2D-DIR-PUBLISH
  ELSE
    2D-DIR-STOP
  THEN ;
: 2D-DIR-SUPPRESS? ( n -- f )
  2D-DIR-ACTIVE @ 2D-DIR-ALLOW? AND IF
    DUP 2D-DIR-NODE @ = IF
      #CANVASES @ 1 = IF CANVASES @ LAID-AT = EXIT THEN
    THEN
  THEN DROP 0 ;
: 2D-DIR-OVER-NODE ( -- node )
  #CANVASES @ 1 = IF CANVASES @ LAID-AT DUP 0 > IF EXIT THEN DROP THEN
  2D-DIR-NODE @ ;
: 2D-DIR-PAINT ( a line w h x y -- )
  0 PAINT-AFTER-NODE !
  2D-DIR-BOX @ 2D-DIR-ACTIVE @ AND IF
    2D-DIR-MBOX @ 44 + @
    DUP 1 = IF DROP 2D-DIR-OVER-NODE PAINT-AFTER-NODE !  -1 PAINT-AFTER-BG ! ELSE
    2 = IF 2D-DIR-OVER-NODE PAINT-AFTER-NODE !  FF000000 PAINT-AFTER-BG ! THEN THEN
  THEN
  ['] PAINT-TO CATCH  0 PAINT-AFTER-NODE !  THROW ;
: 2D-DIR-ON ( mbox -- )
  DUP 2D-DIR-MBOX !  DUP 48 ERASE  -1 OVER 40 + !  DROP
  S" MOST-GL" FIND IF S" OPEN?" FIND DUP IF 4 + @ EXECUTE ELSE DROP 0 THEN ELSE 0 THEN 2D-DIR-GL !
  ['] 2D-DIR-SUPPRESS? 'CANVAS-DIRECT? !
  S" 'TILE-PAINT" FIND ?DUP IF 4 + @ EXECUTE ['] 2D-DIR-PAINT SWAP ! THEN
  -1 2D-DIR-BOX !  2D-DIR-RESET ;
: 2D-DIR-HIT? ( node -- f )
  2D-DIR-ACTIVE @ IF 2D-DIR-HANDLE @ = ELSE DROP 0 THEN ;
: 2D-DRAWN  ( -- ) \ what is new in them has to go to the glass
  DRAWN-WAS @ EXECUTE  AWAKE @ 0= IF EXIT THEN
  2D-DIR-BOX @ IF 2D-DIR-PREPARE THEN
  #CANVASES @ FOR R@ 1- 8 * CANVASES + DUP 4 + @ K-ON >R K-CHANGED IF
    R@ @ DUP 2D-DIR-HIT? IF
      DROP 2DROP 2DROP
      2D-DIR-PIXELS? IF
        1 2D-DIR-FRAME +!  2D-DIR-PUBLISH
      ELSE
        2D-DIR-STOP
      THEN
    ELSE
      DUP 2D-ON-PAGE? IF '2D-DAMAGE @ EXECUTE ELSE DROP 2DROP 2DROP THEN
    THEN
  THEN R> DROP NEXT ;
'DRAWERS @ DRAWERS-WAS !   ' 2D-BEGINS 'DRAWERS !   'DRAWN @ DRAWN-WAS !   ' 2D-DRAWN 'DRAWN !
'PIXELS @ PIXELS-WAS !   ' CANVAS-PIXELS 'PIXELS !
DECIMAL
