\ jsbytes.fth: ArrayBuffer, the typed arrays and DataView. See JS.md
HEX
\ A buffer has 10 how many bytes, 14 where they are, 18 the block they are in. An array or view: 10 length, 14 where it starts, 18 kind,
\ 20 how far that is into the buffer, 28 the buffer. Nothing in the heap moves, so an address stays right as long as the object lives
NAME: $BYTES BYTES_PER_ELEMENT
ROOT BUFFER-PROTO   ROOT VIEW-PROTO   ROOT TYPED-PROTO   ROOT TYPED-CLASSES   ROOT TYPED-SHAPES
FFFFFF0 CONSTANT MOST
: NEW-BUFFER ( n proto -- o )
  OVER MOST U> IF S" Array buffer allocation failed" JS-RANGEERROR THEN
  2 2 ROOT-SHAPE 2 %BUFFER MADE >R  DUP R@ 10 + !  10 + %RAW ALLOC DUP R@ 18 + !  %MINE R@ 1C + !  10 + R@ 14 + !  R> ;
VARIABLE NT-B   VARIABLE NT-AT   VARIABLE NT-N   VARIABLE NT-K
: SHAPED-VIEW ( sh kind -- o ) \ an array or a view, as the four say
  4 SWAP MADE  NT-N @ OVER 10 + !  NT-K @ OVER 18 + !  NT-AT @ OVER 20 + !
  NT-B @ 14 + @ NT-AT @ + OVER 14 + !  NT-B @ O>V 2PICK 28 + V! ;
: ON-BUFFER ( proto kind -- o ) >R 4 4 ROOT-SHAPE R> SHAPED-VIEW ;
: KIND-SIZE ( n kind -- bytes ) TSHIFTS + C@ LSHIFT ;
: PROTO-OF ( f -- proto ) $PROTOTYPE @ SWAP OWN IF DROP @ ELSE OBJECT-PROTO @ THEN ;
: KIND-PROTO ( kind -- proto ) TYPED-CLASSES @ LISTED DROP PROTO-OF ;
: TYPED-ON ( n kind proto -- o ) \ with a buffer of its own
  >R 2DUP NT-K ! NT-N !  OVER MOST U> IF S" Invalid typed array length" JS-RANGEERROR THEN
  KIND-SIZE BUFFER-PROTO @ NEW-BUFFER NT-B !  0 NT-AT !  R> %TYPED ON-BUFFER ;
: >INDEX  ( i -- n ) \ argument i as a place: 0 to the most there can be
  ARG DUP %INT = IF OVER 0< 0= IF DROP EXIT THEN THEN
  >JS POPNUM >INTEGER %INT = OVER 0< 0= AND 0= IF S" Invalid index or length" JS-RANGEERROR THEN ;
: NEED-NEW ( -- ) \ leaves new.target on the JS stack
  JNEWT TOP 4 + @ %UNDEF = IF S" Constructor requires 'new'" JS-TYPEERROR THEN ;
: BYTES-PROTO ( intrinsic -- proto ) \ the active constructor owns an immutable prototype
  TOP @ FP@ @ = IF JDROP ELSE UNDEF ROT NEW-PROTO THEN ;

\ --- elements from here to there ---
VARIABLE FROM-O   VARIABLE FROM-I   VARIABLE TO-O   VARIABLE TO-I   VARIABLE E-N
: FROM-KIND ( -- kind ) FROM-O @ 18 + @ ;
: BYTES-OVER ( -- ) FROM-I @ FROM-O @ TYPED-AT  TO-I @ TO-O @ TYPED-AT  E-N @ FROM-KIND KIND-SIZE BYTES ;
: ASIDE   ( -- ) \ what is to be copied goes into a buffer of its own first
  TO-O @ TO-I @  E-N @ FROM-KIND DUP KIND-PROTO TYPED-ON TO-O ! 0 TO-I !  BYTES-OVER  TO-O @ FROM-O ! 0 FROM-I !  TO-I ! TO-O ! ;
: ELEMENTS ( from i to j n -- ) \ both are typed arrays and have so many there
  E-N ! TO-I ! TO-O ! FROM-I ! FROM-O !  E-N @ 0= IF EXIT THEN
  FROM-O @ 28 + @ TO-O @ 28 + @ = IF ASIDE THEN  FROM-KIND TO-O @ 18 + @ = IF BYTES-OVER EXIT THEN
  0 BEGIN DUP E-N @ < WHILE
    DUP FROM-I @ + FROM-O @ TYPED@  2PICK TO-I @ + TO-O @ TYPED!  1+ DUP FFF AND 0= IF WATCH THEN REPEAT DROP ;
: LIST-IN ( list to j -- ) \ the elements of an array become numbers there. This may run scripts, which can change the list
  ROT O>V >JS  0 BEGIN DUP TOP @ LENGTH < WHILE           ( to j i )
    TOP @ QUICK? IF DUP TOP @ LISTED DUP %HOLE = IF 2DROP UNDEF THEN >JS ELSE JDUP DUP 2* 1+ GETV THEN  POPNUM >R >R      ( to j i   R: v )
    3DUP + SWAP R> R> 2SWAP 2DUP 10 + @ U< IF TYPED! ELSE 2DROP 2DROP THEN  1+ REPEAT  JDROP 2DROP DROP ;

\ --- making them ---
LIB: BUFFER-LIB
: IS-A    ( kind -- o ) \ this, if it is one
  THIS OBJECT? IF THIS DROP C@ OVER = ELSE 0 THEN 0= IF S" this is an object of the wrong kind" JS-TYPEERROR THEN DROP THIS DROP ;
: AB-NEW  NEED-NEW 0 >INDEX BUFFER-PROTO @ BYTES-PROTO NEW-BUFFER O>V ;
: AB-LENGTH %BUFFER IS-A 10 + @ %INT ;   G: byteLength
: AB-SLICE %BUFFER IS-A >R  0 R@ LENGTH FROM-ENDS  1 OPT? IF 1 R@ LENGTH FROM-ENDS ELSE R@ LENGTH THEN OVER - 0 MAX              ( from n )
  DUP BUFFER-PROTO @ NEW-BUFFER  ROT R> 14 + @ + OVER 14 + @ 2SWAP >R BYTES R> O>V ;   2 M: slice
LIB: BUFFER-FUNCTIONS
: AB-ISVIEW 0 ARG OBJECT? IF 0 ARG DROP C@ DUP %TYPED = SWAP %VIEW = OR ELSE 0 THEN BOOL>V ;   1 M: isView
VARIABLE NT-S
: PART-OF ( buffer size -- ) \ by arguments 1 and 2: where in it, how many of this size
  1 >INDEX  2 OPT? IF 2 >INDEX ELSE -1 THEN  NT-N ! NT-AT ! NT-S ! NT-B !                       \ no script runs after this
  NT-AT @ NT-S @ 1- AND IF S" start offset of the array should be a multiple of its element size" JS-RANGEERROR THEN
  NT-B @ LENGTH NT-AT @ - DUP 0< IF S" Invalid length for this buffer" JS-RANGEERROR THEN
  NT-N @ 0< IF DUP NT-S @ 1- AND IF S" Invalid length for this buffer" JS-RANGEERROR THEN NT-S @ / NT-N ! EXIT THEN
  NT-S @ / NT-N @ U< IF S" Invalid typed array length" JS-RANGEERROR THEN ;
ROOT LISTER                        \ in the JavaScript below: an array of whatever it is
: OBJECTS? ( array -- f ) ELEMS DUP 8 + SWAP 4 + @ FOR DUP V@ OBJECT? IF DROP R> DROP -1 EXIT THEN 8 + NEXT DROP 0 ;
: AS-LIST ( o -- array ) DUP QUICK? DUP IF OVER OBJECTS? 0= AND THEN 0= IF LISTER @ O>V >JS JUNDEF O>V >JS 1 CALL JS> DROP THEN ;
: OWN-KIND ( -- kind ) FP@ @ 28 + @ ;                      \ of the constructor that runs
: VIEW-INDEX? ( v -- n -1 | 0 )
  %INT = IF DUP 0< IF DROP 0 ELSE -1 THEN ELSE DROP 0 THEN ;
: INTRINSIC-VIEW ( -- v -1 | 0 )
  \ Keep subclass prototypes and argument coercions on the ordinary path.
  ARGC 3 < TOP @ FP@ @ = 0= OR IF 0 EXIT THEN
  0 ARG %OBJ = IF DUP C@ %BUFFER = ELSE 0 THEN 0= IF DROP 0 EXIT THEN
  1 ARG VIEW-INDEX? 0= IF DROP 0 EXIT THEN
  2 ARG VIEW-INDEX? 0= IF 2DROP 0 EXIT THEN
  NT-N ! NT-AT ! NT-B ! OWN-KIND DUP NT-K ! TSHIFTS + C@ >R
  NT-AT @ 1 R@ LSHIFT 1- AND IF R> DROP 0 EXIT THEN
  NT-B @ LENGTH NT-AT @ - DUP 0< IF DROP R> DROP 0 EXIT THEN
  R> RSHIFT NT-N @ U< IF 0 EXIT THEN
  JDROP NT-K @ TYPED-SHAPES @ LISTED DROP %TYPED SHAPED-VIEW O>V -1 ;
: T-NEW   ( -- v )
  NEED-NEW INTRINSIC-VIEW IF EXIT THEN FP@ @ PROTO-OF BYTES-PROTO >R                   ( R: proto )
  0 ARG OBJECT? 0= IF 0 >INDEX OWN-KIND R> TYPED-ON O>V EXIT THEN
  0 ARG DROP DUP C@ %BUFFER = IF                          \ on what there is
    1 OWN-KIND KIND-SIZE PART-OF  OWN-KIND NT-K !  R> %TYPED ON-BUFFER O>V EXIT THEN
  DUP C@ %TYPED = IF DUP LENGTH OWN-KIND R> TYPED-ON TUCK 0 SWAP 0 3PICK LENGTH ELEMENTS O>V EXIT THEN
  AS-LIST DUP LENGTH OWN-KIND R> TYPED-ON TUCK 0 LIST-IN O>V ;
: NEW-TYPED ( n kind -- v ) DUP KIND-PROTO TYPED-ON O>V ;  \ for Forth: 0 int8 to 8 float64, see BYTES-OF

\ --- what they can do ---
LIB: TYPED-LIB
: T-THIS  ( -- o ) %TYPED IS-A ;
: T-LENGTH T-THIS LENGTH %INT ;   G: length
: T-BYTES T-THIS DUP LENGTH SWAP 18 + @ KIND-SIZE %INT ;   G: byteLength
: T-OFFSET T-THIS 20 + @ %INT ;   G: byteOffset
: T-BUFFER T-THIS 28 + V@ ;   G: buffer
: KINDS:  9 FOR PARSE-NAME DUP C, S, NEXT ALIGN ;
CREATE KIND-NAMES KINDS: Int8Array Uint8Array Uint8ClampedArray Int16Array Uint16Array Int32Array Uint32Array Float32Array Float64Array
: KIND-NAME ( kind -- a u ) KIND-NAMES SWAP FOR COUNT + NEXT COUNT ;
: T-TAG   THIS OBJECT? IF THIS DROP DUP C@ %TYPED = IF 18 + @ KIND-NAME A>S S>V EXIT THEN DROP THEN UNDEF ;   G: @@toStringTag
: T-SET   T-THIS 1 >INDEX  0 ARG OBJECT? 0= IF S" invalid argument" JS-TYPEERROR THEN                          ( to j )
  0 ARG DROP DUP C@ %TYPED = 0= IF AS-LIST THEN
  2PICK LENGTH 2PICK - OVER LENGTH < IF S" offset is out of bounds" JS-RANGEERROR THEN                         ( to j from )
  DUP C@ %TYPED = IF DUP LENGTH >R 0 2SWAP R> ELEMENTS ELSE ROT ROT LIST-IN THEN UNDEF ;   1 M: set
: FILLED  ( v i n o -- ) \ the first one, then what is there again and again
  TO-O ! E-N ! TO-I !  E-N @ 1 < IF 2DROP EXIT THEN  TO-I @ TO-O @ TYPED!
  1 BEGIN DUP E-N @ < WHILE  DUP E-N @ OVER - MIN >R
    TO-I @ TO-O @ TYPED-AT  OVER TO-I @ + TO-O @ TYPED-AT  R@ TO-O @ 18 + @ KIND-SIZE BYTES  R> + REPEAT DROP ;
: T-FILL  T-THIS >R  0 ARG>JS POPNUM  1 R@ LENGTH FROM-ENDS  2 OPT? IF 2 R@ LENGTH FROM-ENDS ELSE R@ LENGTH THEN OVER - R@ FILLED  R> O>V ;   1 M: fill
LIB: TYPED-FUNCTIONS
: T-SPECIES THIS ;   G: @@species

\ --- DataView: bytes in either order ---
8 BUFFER V-T
: BACKWARDS ( from to n -- ) TUCK + SWAP FOR 1- OVER C@ OVER C! SWAP 1+ SWAP NEXT 2DROP ;
: VIEW-PLACE ( o at kind -- a )
  1 SWAP KIND-SIZE OVER + 2PICK LENGTH U> IF S" Offset is outside the bounds of the DataView" JS-RANGEERROR THEN  SWAP 14 + @ + ;
\ The native numeric loads and stores accept unaligned little-endian
\ addresses. Keep the scratch buffer only for reversed byte order.
: V-GET ( kind -- v )
  >R %VIEW IS-A 0 >INDEX R@ VIEW-PLACE
  R@ 3 < 1 ARG TRUTH OR IF R> GET-BITS EXIT THEN
  V-T 1 R@ KIND-SIZE BACKWARDS V-T R> GET-BITS ;
: V-SET ( kind -- v )
  >R %VIEW IS-A 0 >INDEX 1 ARG>JS POPNUM
  2SWAP R@ VIEW-PLACE
  R@ 3 < 2 ARG TRUTH OR IF R> PUT-BITS UNDEF EXIT THEN
  -ROT V-T R@ PUT-BITS  V-T SWAP 1 R> KIND-SIZE BACKWARDS UNDEF ;
LIB: VIEW-LIB
: V-LENGTH %VIEW IS-A LENGTH %INT ;   G: byteLength
: V-OFFSET %VIEW IS-A 20 + @ %INT ;   G: byteOffset
: V-BUFFER %VIEW IS-A 28 + V@ ;   G: buffer
: V-G0 0 V-GET ;   1 M: getInt8   : V-S0 0 V-SET ;   2 M: setInt8
: V-G1 1 V-GET ;   1 M: getUint8   : V-S1 1 V-SET ;   2 M: setUint8
: V-G3 3 V-GET ;   1 M: getInt16   : V-S3 3 V-SET ;   2 M: setInt16
: V-G4 4 V-GET ;   1 M: getUint16   : V-S4 4 V-SET ;   2 M: setUint16
: V-G5 5 V-GET ;   1 M: getInt32   : V-S5 5 V-SET ;   2 M: setInt32
: V-G6 6 V-GET ;   1 M: getUint32   : V-S6 6 V-SET ;   2 M: setUint32
: V-G7 7 V-GET ;   1 M: getFloat32   : V-S7 7 V-SET ;   2 M: setFloat32
: V-G8 8 V-GET ;   1 M: getFloat64   : V-S8 8 V-SET ;   2 M: setFloat64
: V-NEW   NEED-NEW  VIEW-PROTO @ BYTES-PROTO >R
  0 ARG OBJECT? IF 0 ARG DROP DUP C@ %BUFFER = ELSE 0 0 THEN 0= IF S" First argument to DataView constructor must be an ArrayBuffer" JS-TYPEERROR THEN
  1 PART-OF  0 NT-K !  R> %VIEW ON-BUFFER O>V ;

LIB: LISTER-LIB
: P-LISTER 0 ARG DROP LISTER ! UNDEF ;   1 M: lister
: P-TYPED T-THIS O>V ;   0 M: typed
: P-U8-LENGTH T-THIS DUP 18 + @ 1 <> IF DROP S" Expected a Uint8Array" JS-TYPEERROR THEN LENGTH %INT ;   0 M: u8Length
: P-LATIN-STR 0 ARG %STR = IF FLAT WIDE? 0= ELSE DROP 0 THEN BOOL>V ;   1 M: latinStr
TEXT{ TYPEDS
(function ($) { "use strict";
const { fn, from, toInt, toLen, typed, must, obj } = $, T = $.TypedArray, A = Array.prototype;
$.lister(x => Array.from(x));
const like = (o, a, b, c) => { let C = o.constructor; if (C !== undefined) { must(C, "constructor"); C = C[Symbol.species]; } if (C == null) C = globalThis[o[Symbol.toStringTag]];
  const r = b === undefined ? new C(a) : c === undefined ? new C(a, b) : new C(a, b, c); $call(typed, r); return r; };
const some = {}; for (const k of ["every", "some", "forEach", "reduce", "reduceRight", "find", "findIndex", "findLast", "findLastIndex", "indexOf", "lastIndexOf", "includes", "join", "reverse", "at", "entries", "keys", "values", "copyWithin", "toLocaleString", "toString"]) some[k] = A[k];
$.methods(T.prototype, some);
Object.defineProperty(T.prototype, Symbol.iterator, { value: A.values, writable: true, configurable: true });
const less = (a, b) => a < b ? -1 : a > b ? 1 : a !== a ? b !== b ? 0 : 1 : b !== b ? -1 : a === 0 && b === 0 ? 1 / a < 1 / b ? -1 : 1 / a > 1 / b ? 1 : 0 : 0;
const list = o => { const r = [], n = o.length; for (let i = 0; i < n; i++) r.push(o[i]); return r; };
$.methods(T.prototype, {
  map(f, t = undefined) { const o = $call(typed, this), n = o.length; fn(f); const r = like(o, n); for (let i = 0; i < n; i++) r[i] = $call(f, t, o[i], i, o); return r; },
  filter(f, t = undefined) { const o = $call(typed, this), n = o.length, l = []; fn(f); for (let i = 0; i < n; i++) { const x = o[i]; if ($call(f, t, x, i, o)) l.push(x); } const r = like(o, l.length); for (let i = 0; i < l.length; i++) r[i] = l[i]; return r; },
  subarray(a, b) { const o = $call(typed, this), n = o.length; a = from(a, n); b = b === undefined ? n : from(b, n); return like(o, o.buffer, o.byteOffset + a * o.BYTES_PER_ELEMENT, b > a ? b - a : 0); },
  slice(a, b) { const o = $call(typed, this), n = o.length; a = from(a, n); b = b === undefined ? n : from(b, n); const k = b > a ? b - a : 0, r = like(o, k); if (k) r.set(new globalThis[o[Symbol.toStringTag]](o.buffer, o.byteOffset + a * o.BYTES_PER_ELEMENT, k)); return r; },
  sort(f) { if (f !== undefined) fn(f); const o = $call(typed, this), r = $.sorted(list(o), f || less); for (let i = 0; i < r.length; i++) o[i] = r[i]; return o; },
  toReversed() { const o = $call(typed, this); return new globalThis[o[Symbol.toStringTag]](o).reverse(); },
  toSorted(f) { if (f !== undefined) fn(f); const o = $call(typed, this); return new globalThis[o[Symbol.toStringTag]](o).sort(f); },
  with(i, x) { const o = $call(typed, this), n = o.length; i = toInt(i); if (i < 0) i += n; x = +x; if (i < 0 || i >= n) throw new RangeError("Invalid typed array index"); const r = new globalThis[o[Symbol.toStringTag]](o); r[i] = x; return r; }
});
const U8 = globalThis.Uint8Array, digits = "0123456789abcdef";
const hexLength = s => {
  if (typeof s !== "string") throw new TypeError("Expected a hex string");
  if (s.length & 1) throw new SyntaxError("Hex strings must have an even length");
  return s.length / 2;
};
const hexDigit = c => c >= 48 && c <= 57 ? c - 48 : (c | 32) >= 97 && (c | 32) <= 102 ? (c | 32) - 87 : -1;
const readHex = (a, s, n) => {
  for (let i = 0; i < n; i++) {
    const hi = hexDigit(s.charCodeAt(i * 2)), lo = hexDigit(s.charCodeAt(i * 2 + 1));
    if (hi < 0 || lo < 0) throw new SyntaxError("Invalid hex digit");
    a[i] = hi * 16 + lo;
  }
};
$.methods(U8, {
  fromHex(s) { const n = hexLength(s), a = new U8(n); readHex(a, s, n); return a; }
});
$.methods(U8.prototype, {
  toHex() {
    const n = $call($.u8Length, this); let text = "";
    for (let i = 0; i < n; i++) { const b = this[i]; text += digits[b >> 4] + digits[b & 15]; }
    return text;
  },
  setFromHex(s) {
    const capacity = $call($.u8Length, this), written = Math.min(hexLength(s), capacity);
    readHex(this, s, written); return { read: written * 2, written };
  }
});
$.methods(T, {
  from(x, f = undefined, t = undefined) {
    if (f !== undefined) fn(f); if (!$.maker(this)) throw new TypeError("this is not a constructor");
    if (typeof x === "string" && x[Symbol.iterator] === String.prototype[Symbol.iterator] && $.latinStr(x)) {
      const n = x.length, r = new this(n); $call(typed, r);
      for (let i = 0; i < n; i++) r[i] = f ? $call(f, t, x[i], i) : x[i];
      return r;
    }
    const l = Array.from(x), r = new this(l.length); $call(typed, r); for (let i = 0; i < l.length; i++) r[i] = f ? $call(f, t, l[i], i) : l[i]; return r;
  },
  of() { const n = arguments.length, r = new this(n); $call(typed, r); for (let i = 0; i < n; i++) r[i] = arguments[i]; return r; }
});
})
}TEXT
: T-ABSTRACT S" Abstract class TypedArray not directly constructable" JS-TYPEERROR ;
: LOAD-BYTES ( -- )
  LISTER-LIB HELPER
  NEW-OBJECT DUP BUFFER-PROTO !  DUP BUFFER-LIB SWAP INSTALL  DUP S" ArrayBuffer" TAGGED  ['] AB-NEW 1 S" ArrayBuffer" CLASS-AS BUFFER-FUNCTIONS OVER INSTALL TYPED-FUNCTIONS SWAP INSTALL
  NEW-OBJECT DUP VIEW-PROTO !  DUP VIEW-LIB SWAP INSTALL  DUP S" DataView" TAGGED  ['] V-NEW 1 S" DataView" CLASS-AS DROP
  NEW-OBJECT DUP TYPED-PROTO !  8000000 OVER FLAG!  TYPED-LIB OVER INSTALL  ['] T-ABSTRACT 0 S" TypedArray" THEM @ CLASS-IN TYPED-FUNCTIONS OVER INSTALL     ( T )
  0 NEW-ARRAY TYPED-CLASSES !  0 NEW-ARRAY TYPED-SHAPES !
  0 BEGIN DUP 9 < WHILE
    TYPED-PROTO @ 4 OBJECT-WITH  8000000 OVER FLAG!  1 2PICK KIND-SIZE %INT 2PICK $BYTES @ 0 PUT                                 ( T kind proto )
    ['] T-NEW 3 3PICK KIND-NAME CLASS-AS >R                \ GC does not run here
    R@ PROTO-OF 4 4 ROOT-SHAPE %MINE TYPED-SHAPES @ APPEND
    DUP %INT R@ 28 + V!  1 OVER KIND-SIZE %INT R@ $BYTES @ 0 PUT  OVER R@ SET-PROTO  R> O>V TYPED-CLASSES @ APPEND
  1+ REPEAT 2DROP  TYPEDS OURS ;
' LOAD-BYTES GLOBAL LAZY: ArrayBuffer DataView Int8Array Uint8Array Uint8ClampedArray Int16Array Uint16Array Int32Array Uint32Array Float32Array Float64Array ;

VARIABLE WASM-AT   VARIABLE WASM-END   VARIABLE WASM-CUR
LIB: WASM-BUFFER-LIB
: WASM-BUFFER ( -- v ) \ 64 KiB-aligned linear memory, backed by the box's demand-zero data pages
  0 >INDEX DUP 2000 U> IF S" Invalid linear memory size" JS-RANGEERROR THEN
  10 LSHIFT  WASM-CUR @ DUP 0= IF S" Linear memory is unavailable" JS-RANGEERROR THEN
  WASM-END @ OVER - 2PICK U< IF S" Linear memory is unavailable" JS-RANGEERROR THEN
  2DUP + WASM-CUR !
  BUFFER-PROTO @ 0= IF LOAD-BYTES THEN
  BUFFER-PROTO @ 2 2 ROOT-SHAPE 2 %BUFFER MADE >R
  R@ 14 + !  R@ 10 + !  R> O>V ;   1 M: __wasmBuffer
: WASM-BUFFERS ( a end -- ) WASM-END ! DUP WASM-AT ! WASM-CUR !  WASM-BUFFER-LIB GLOBAL @ INSTALL ;
