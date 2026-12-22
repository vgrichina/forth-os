\ jsmaps.fth: Map, Set, WeakMap, WeakSet, WeakRef, FinalizationRegistry. See JS.md
HEX
\ A map ( %TABLED ): 10 its entries, 18 an index, 20 how many it has, 28 how many places in the entries are used, 30 1 for a set.
\ The entries: a value that says where they went if there are new ones, 1 if clear() did it, then key and value for each, in order;
\ a deleted one has a hole as key. The index: numbers of entries + 1, found by the hash of the key
: M-ENTRY ( i m -- a ) 10 + @ SWAP 4 LSHIFT + 18 + ;
: M-CAP   ( m -- n ) 10 + @ 4 + @ 2 - 1 RSHIFT ;
: M-KEY   ( v -- v' ) \ one way to write each key
  DUP DOUBLE? IF 2DUP F>INT IF NIP NIP %INT EXIT THEN  2DUP F0= IF 2DROP 0 %INT EXIT THEN  2DUP NAN? IF 2DROP NAN THEN EXIT THEN
  DUP %STR = IF >R FLAT R> THEN ;
: M-HASH  ( v -- h ) DUP %STR = IF DROP HASH ELSE XOR THEN 9E3779B1 * DUP F RSHIFT XOR ;
8 BUFFER MK
: SAME-KEY? ( a -- f ) \ as the one in MK
  DUP 4 + @ MK 4 + @ = 0= IF DROP 0 EXIT THEN  @ MK @ 2DUP = IF 2DROP -1 EXIT THEN  MK 4 + @ %STR = IF SAME-TEXT? ELSE 2DROP 0 THEN ;
: M-FIND  ( v m -- a|0 )
  >R 2DUP MK V! M-HASH  BEGIN R@ 18 + @ TUCK 4 + @ 2 RSHIFT 1- AND  2DUP 2 LSHIFT + 10 + @ ROT DROP DUP WHILE                ( h e )
    1- R@ M-ENTRY DUP SAME-KEY? IF NIP R> DROP EXIT THEN DROP 1+ REPEAT NIP R> DROP ;
: M-INDEX ( i m -- ) \ entry i goes into the index
  >R DUP R@ M-ENTRY V@ M-HASH  R> 18 + @ SWAP             ( i ix h )
  BEGIN OVER 4 + @ 2 RSHIFT 1- AND 2DUP 2 LSHIFT + 10 + DUP @ WHILE DROP 1+ REPEAT NIP NIP SWAP 1+ SWAP ! ;
: M-TABLES ( cap m -- ) \ empty ones; cap a power of 2
  >R DUP 2* 2 + NEW-VALUES DUP >R UNDEF ROT 8 + V! R> %MINE R@ 10 + V!
  8 * DUP 10 + %RAW ALLOC TUCK 4 + ! %MINE R@ 18 + V!  0 %INT R@ 20 + V!  0 %INT R> 28 + V! ;
: M-MOVED ( cleared? old m -- ) 10 + V@ 2PICK 8 + V!  SWAP 1 AND %INT ROT 10 + V! ;
: M-CLEAR ( m -- ) DUP 10 + @ >R  8 OVER M-TABLES  -1 R> ROT M-MOVED ;
: M-GROW  ( m -- ) \ or only those deleted go
  >R  R@ 10 + @  R@ 28 + @  R@ M-CAP R@ 20 + @ 2* OVER U> IF 2* THEN R@ M-TABLES                    ( old used )
  DUP WORKED  0 BEGIN 2DUP > WHILE  2PICK OVER 4 LSHIFT + 18 + DUP 4 + @ %HOLE = IF DROP ELSE
      R@ 28 + @ R@ M-ENTRY 2 VCOPY  R@ 28 + @ R@ M-INDEX  1 R@ 28 + +!  1 R@ 20 + +! THEN  1+ REPEAT 2DROP
  0 SWAP R> M-MOVED ;
: M-SET   ( key val m -- )
  >R 2SWAP M-KEY 2DUP R@ M-FIND ?DUP IF NIP NIP 8 + V! R> DROP EXIT THEN                         ( val key )
  R@ 28 + @ R@ M-CAP = IF R@ M-GROW THEN  R@ 28 + @ R@ M-ENTRY DUP >R V! R> 8 + V!
  R@ 28 + @ R@ M-INDEX  1 R@ 28 + +!  1 R> 20 + +! ;
: M-DELETE ( key m -- f ) >R M-KEY R@ M-FIND ?DUP IF HOLE 2PICK V! UNDEF ROT 8 + V! -1 R> 20 + +! -1 ELSE R> DROP 0 THEN ;
: M-GET   ( key m -- v ) >R M-KEY R> M-FIND ?DUP IF 8 + V@ ELSE UNDEF THEN ;
: M-HAS   ( key m -- f ) >R M-KEY R> M-FIND 0<> ;
: M-NEW   ( set? proto -- o ) 5 5 ROOT-SHAPE 5 %TABLED MADE >R  %INT R@ 30 + V!  UNDEF R@ 10 + V!  8 R@ M-TABLES  R> ;

\ --- going through one: an iterator has 10 the map, 18 where it is, 20 as those of arrays, 28 the entries it means ---
: HOLES-BEFORE ( i entries -- n ) 18 + 0 ROT FOR OVER 4 + @ %HOLE = - SWAP 10 + SWAP NEXT NIP ;
: IT-FOLLOW ( it -- ) \ to the entries that there are now
  BEGIN DUP 28 + @ DUP 8 + V@ %MINE = WHILE               ( it old new )
    OVER 10 + @ IF 0 3PICK 18 + ! ELSE 2PICK 18 + @ DUP 3PICK HOLES-BEFORE - 3PICK 18 + ! THEN  NIP OVER 28 + ! REPEAT 2DROP DROP ;
: M-STEP  ( it -- a|0 ) \ the next entry
  DUP 14 + @ %OBJ = 0= IF DROP 0 EXIT THEN  DUP IT-FOLLOW
  BEGIN DUP 18 + @ OVER 10 + @ 28 + @ < WHILE  DUP 18 + @ OVER 10 + @ M-ENTRY  1 2PICK 18 + +!                               ( it a )
    DUP 4 + @ %HOLE = 0= IF NIP EXIT THEN DROP REPEAT  UNDEF ROT 10 + V! 0 ;
ROOT MAP-PROTO   ROOT SET-PROTO-V   ROOT MAP-ITER-PROTO   ROOT SET-ITER-PROTO
: M-ITER  ( m kind proto -- v ) 4 4 ROOT-SHAPE 4 %ITER MADE >R  %INT R@ 20 + V!  0 %INT R@ 18 + V!  DUP 10 + V@ R@ 28 + V!  O>V R@ 10 + V!  R> O>V ;
: M-THIS  ( set? -- m )
  THIS OBJECT? IF THIS DROP DUP C@ %TABLED = IF 30 + @ OVER = ELSE DROP 0 THEN ELSE 0 THEN 0= IF
    S" Method " A>S FP@ @ INFO 20 + @ CONCAT S"  called on incompatible receiver " S+ THIS SAY-WHAT CONCAT THROW-TYPEERROR THEN DROP THIS DROP ;
LIB: MAP-LIB
: MA-GET  0 ARG 0 M-THIS M-GET ;   1 M: get
: MA-HAS  0 ARG 0 M-THIS M-HAS BOOL>V ;   1 M: has
: MA-SET  0 ARG 1 ARG 0 M-THIS M-SET THIS ;   2 M: set
: MA-DELETE 0 ARG 0 M-THIS M-DELETE BOOL>V ;   1 M: delete
: MA-CLEAR 0 M-THIS M-CLEAR UNDEF ;   0 M: clear
: MA-SIZE 0 M-THIS 20 + V@ ;   G: size
: MA-ENTRIES 0 M-THIS 2 MAP-ITER-PROTO @ M-ITER ;   0 M: entries
: MA-KEYS 0 M-THIS 1 MAP-ITER-PROTO @ M-ITER ;   0 M: keys
: MA-VALUES 0 M-THIS 3 MAP-ITER-PROTO @ M-ITER ;   0 M: values
: M-EACH  ( m -- v ) \ (f, this): calls it for each. The iterator stays on the JS stack
  0 ARG NEED-FUNC 2DROP  0 0 M-ITER >JS
  BEGIN TOP @ M-STEP ?DUP WHILE  0 ARG>JS 1 ARG>JS  DUP 8 + V@ DUP %HOLE = IF 2DROP DUP V@ THEN >JS V@ >JS THIS >JS 3 CALL JDROP JSAFE REPEAT
  JDROP UNDEF ;
: MA-EACH 0 M-THIS M-EACH ;   1 M: forEach
LIB: SET-LIB2
: SE-HAS  0 ARG 1 M-THIS M-HAS BOOL>V ;   1 M: has
: SE-ADD  0 ARG HOLE 1 M-THIS M-SET THIS ;   1 M: add
: SE-DELETE 0 ARG 1 M-THIS M-DELETE BOOL>V ;   1 M: delete
: SE-CLEAR 1 M-THIS M-CLEAR UNDEF ;   0 M: clear
: SE-SIZE 1 M-THIS 20 + V@ ;   G: size
: SE-ENTRIES 1 M-THIS 2 SET-ITER-PROTO @ M-ITER ;   0 M: entries
: SE-VALUES 1 M-THIS 1 SET-ITER-PROTO @ M-ITER ;   0 M: values
: SE-EACH 1 M-THIS M-EACH ;   1 M: forEach
LIB: MAP-ITER-LIB
: MI-NEXT ( -- v )
  THIS OBJECT? IF THIS DROP DUP C@ %ITER = IF CAP 4 = ELSE DROP 0 THEN ELSE 0 THEN 0= IF S" next method called on incompatible receiver" JS-TYPEERROR THEN
  THIS DROP DUP M-STEP ?DUP 0= IF DROP UNDEF -1 IT-RESULT EXIT THEN         ( it a )
  SWAP 20 + @ DUP 1 = IF DROP V@ ELSE 3 = IF 8 + V@ ELSE
    DUP V@ >JS 8 + V@ DUP %HOLE = IF 2DROP TOP V@ THEN >JS 2 JARRAY JS> THEN THEN  0 IT-RESULT ;   0 M: next
LIB: MAP-HELP
: P-MAPNEW 2 ARG DROP 0 ARG DROP SWAP 1 ARG OBJECT? IF 1 ARG DROP PROTO-FOR ?DUP IF NIP THEN THEN M-NEW O>V ;   3 M: mapNew      \ (set?, new.target, prototype)
TEXT{ MAPS
(function ($) { "use strict";
const { fn, methods, mapNew, isObj, must, put, toInt, proto } = $, Bad = (n) => new TypeError("Constructor " + n + " requires 'new'");
const fill = (o, list, name) => { if (list != null) { const f = o[name]; if (typeof f !== "function") throw new TypeError("'" + $.say(f) + "' returned for property '" + name + "' of object is not a function");
    if (name === "add") for (const x of list) $call(f, o, x); else for (const x of list) { if (!isObj(x)) throw new TypeError("Iterator value " + $.say(x) + " is not an entry object"); $call(f, o, x[0], x[1]); } } return o; };
function Map(list = undefined) { if (new.target === undefined) throw Bad("Map"); return fill(mapNew(0, new.target, MP), list, "set"); }
function Set(list = undefined) { if (new.target === undefined) throw Bad("Set"); return fill(mapNew(1, new.target, SP), list, "add"); }
const MP = $.mapProto, SP = $.setProto;
const home = (C, p) => { put(C, "prototype", 0, p); put(p, "constructor", 5, C); $.setGlobal(C.name, C); };
home(Map, MP); home(Set, SP);
$.getter(Map, Symbol.species, Array); $.getter(Set, Symbol.species, Array);
methods(Map, { groupBy(list, f) { fn(f); const m = new Map(); let i = 0; for (const x of list) { const k = f(x, i++), l = m.get(k); if (l) l.push(x); else m.set(k, [x]); } return m; } });
const has = SP.has, size = Object.getOwnPropertyDescriptor(SP, "size").get;
const other = s => { must(s, "The Set operation"); const n = +s.size; if (n !== n) throw new TypeError("The 'size' property must be a number"); const k = toInt(n); if (k < 0) throw new RangeError("'" + k + "' is an invalid size");
  return { s, n: k, has: fn(s.has), keys: fn(s.keys) }; };
const keysOf = o => { const it = must($call(o.keys, o.s), "keys"), next = it.next; return { [Symbol.iterator]() { return { next() { return $call(next, it); }, return() { const f = it.return; if (f !== undefined) $call(f, it); return {}; } }; } }; };
methods(SP, {
  union(s) { size.call(this); s = other(s); const r = new Set(this); for (const x of keysOf(s)) r.add(x); return r; },
  intersection(s) { const n = size.call(this); s = other(s); const r = new Set(); if (n <= s.n) { for (const x of this) if ($call(s.has, s.s, x)) r.add(x); } else for (const x of keysOf(s)) if ($call(has, this, x)) r.add(x); return r; },
  difference(s) { const n = size.call(this); s = other(s); const r = new Set(this); if (n <= s.n) { for (const x of this) if ($call(s.has, s.s, x)) r.delete(x); } else for (const x of keysOf(s)) r.delete(x); return r; },
  symmetricDifference(s) { size.call(this); s = other(s); const r = new Set(this); for (const x of keysOf(s)) if ($call(has, this, x)) r.delete(x); else r.add(x); return r; },
  isSubsetOf(s) { const n = size.call(this); s = other(s); if (n > s.n) return false; for (const x of this) if (!$call(s.has, s.s, x)) return false; return true; },
  isSupersetOf(s) { const n = size.call(this); s = other(s); if (n < s.n) return false; for (const x of keysOf(s)) if (!$call(has, this, x)) return false; return true; },
  isDisjointFrom(s) { const n = size.call(this); s = other(s); if (n <= s.n) { for (const x of this) if ($call(s.has, s.s, x)) return false; } else for (const x of keysOf(s)) if ($call(has, this, x)) return false; return true; }
});
})
}TEXT
\ What a WeakMap knows about an object lies in that object, under a name that nobody else has: it lives as long as the object does.
\ Symbols have no such place: they stay in a map of the usual kind
TEXT{ WEAKS
(function ($) { "use strict";
const { methods, isObj, stash, stashed, held, made, put } = $, KIND = 31, M = Map, gone = {};
const able = k => isObj(k) || typeof k === "symbol" && Symbol.keyFor(k) === undefined;
// inside of one: n the secret name, s the map for symbols
const get = (w, k) => isObj(k) ? stashed(k, w.n, gone) : w.s && w.s.has(k) ? w.s.get(k) : gone;
const set = (w, k, v) => { if (isObj(k)) stash(k, w.n, v); else (w.s ||= new M()).set(k, v); };
const drop = (w, k) => { if (!isObj(k)) return w.s ? w.s.delete(k) : false; if (stashed(k, w.n, gone) === gone) return false; stash(k, w.n, gone); return true; };
const make = (name, add, kind) => {
  const C = { [name]: function (list = undefined) { if (new.target === undefined) throw new TypeError("Constructor " + name + " requires 'new'"); const o = made(KIND, new.target, P, { n: $.secret(), s: undefined, kind });
    if (list != null) { const f = $.fn(o[add]); if (kind) for (const x of list) $call(f, o, x); else for (const x of list) { if (!isObj(x)) throw new TypeError("Iterator value " + $.say(x) + " is not an entry object"); $call(f, o, x[0], x[1]); } } return o; } }[name], P = C.prototype;
  const is = (o, f) => { const w = held(KIND, o, name + ".prototype." + f); if (w.kind !== kind) throw new TypeError("Method " + name + ".prototype." + f + " called on incompatible receiver"); return w; };
  put(C, "prototype", 0, P); $.setGlobal(name, C); put(P, Symbol.toStringTag, 4, name);
  methods(P, { has(k) { return get(is(this, "has"), k) !== gone; }, delete(k) { return drop(is(this, "delete"), k); } });
  methods(P, kind ? { add(k) { const w = is(this, "add"); if (!able(k)) throw new TypeError("Invalid value used in weak set"); set(w, k, true); return this; } }
    : { get(k) { const v = get(is(this, "get"), k); return v === gone ? undefined : v; }, set(k, v) { const w = is(this, "set"); if (!able(k)) throw new TypeError("Invalid value used as weak map key"); set(w, k, v); return this; } }); };
make("WeakMap", "set", 0); make("WeakSet", "add", 1);
// these two keep what they are given: allowed, and nobody can rely on more
class WeakRef { #o; constructor(o) { if (!able(o)) throw new TypeError("WeakRef: target must be an object"); this.#o = o; } deref() { return this.#o; } }
class FinalizationRegistry { #f; constructor(f) { this.#f = $.fn(f); } register(o, v) { this.#f; if (!able(o)) throw new TypeError("FinalizationRegistry.prototype.register: invalid target"); } unregister(t) { this.#f; if (!able(t)) throw new TypeError("Invalid unregisterToken"); return false; } }
for (const C of [WeakRef, FinalizationRegistry]) { put(C.prototype, Symbol.toStringTag, 4, C.name); $.setGlobal(C.name, C); }
})
}TEXT
LIB: WEAK-HELP
: P-SECRET S"  weak" A>S 1 OVER C + C! 4000000 OVER FLAG! S>V ;   0 M: secret                 \ a private name, as those with # are
: P-STASH \ (object, secret, value)
  1 ARG DROP 0 ARG DROP 2DUP SHAPE FIND-IN IF SWAP PLACE>A NIP ELSE SWAP %WC ADD-PROP THEN >R 2 ARG R> V! UNDEF ;   3 M: stash
: P-STASHED \ (object, secret, else)
  1 ARG DROP 0 ARG DROP TUCK SHAPE FIND-IN IF SWAP PLACE>A V@ ELSE DROP 2 ARG THEN ;   3 M: stashed
: LOAD-WEAKS ( -- ) MADE-LIB HELPER WEAK-HELP HELPER WEAKS OURS ;   ' LOAD-WEAKS GLOBAL LAZY: WeakMap WeakSet WeakRef FinalizationRegistry ;
TEXT{ SYMREG
(function ($) { "use strict"; const byName = new Map(), names = new Map();
$.methods(Symbol, { for(k) { k = String(k); let s = byName.get(k); if (s === undefined) { s = Symbol(k); byName.set(k, s); names.set(s, k); } return s; },
  keyFor(s) { if (typeof s !== "symbol") throw new TypeError($.say(s) + " is not a symbol"); return names.get(s); } });
})
}TEXT
: LOAD-SYMREG ( -- ) SYMREG OURS ;   ' LOAD-SYMREG SYMBOLS LAZY: for keyFor ;

: ALSO-AS ( key a u o -- ) \ what it has under this name is there under that key, too
  >R A>S ATOM R@ OWN IF DROP V@ ROT %WC R> DEFINE ELSE R> 2DROP THEN ;
: ON-THEM ( o a u -- ) A>S ATOM >R O>V R> THEM @ SET-NEW ;                  \ $.name
: MAP-ITERS ( root a u -- ) ITER-PROTO @ 4 OBJECT-WITH >R  R@ ROT ROT TAGGED  R@ SWAP !  MAP-ITER-LIB R> INSTALL ;
: LOAD-MAPS ( -- )
  MAP-HELP HELPER  ASYNC-GLOBAL HELPER
  NEW-OBJECT DUP MAP-PROTO ! DUP MAP-LIB SWAP INSTALL  DUP S" Map" TAGGED  $ITERATOR @ S" entries" 3PICK ALSO-AS  S" mapProto" ON-THEM
  NEW-OBJECT DUP SET-PROTO-V ! DUP SET-LIB2 SWAP INSTALL  DUP S" Set" TAGGED  $ITERATOR @ S" values" 3PICK ALSO-AS  S" keys" A>S ATOM S" values" 3PICK ALSO-AS  S" setProto" ON-THEM
  MAP-ITER-PROTO S" Map Iterator" MAP-ITERS  SET-ITER-PROTO S" Set Iterator" MAP-ITERS  MAPS OURS ;
' LOAD-MAPS GLOBAL LAZY: Map Set ;
