\ jsjson.fth: JSON for JavaScript. parse is Forth, stringify is JavaScript with a quick word for text. See JS.md
HEX
VARIABLE J-S   VARIABLE J-I   VARIABLE J-N                 \ the flat text, where we are, how long it is
: J-PEEK  ( -- c ) J-I @ J-N @ < IF J-S @ J-I @ CHAR@ ELSE -1 THEN ;       \ -1 at the end
: J-NEXT  ( -- ) 1 J-I +! ;
: J-WHERE ( s n -- ) \ throws it: this, the place, and which line that is
  >R R@ %INT PRIM>S CONCAT S"  (line " S+  1 1 0 BEGIN DUP R@ < WHILE J-S @ OVER CHAR@ A = IF >R DROP 1+ 1 R> ELSE SWAP 1+ SWAP THEN 1+ REPEAT DROP R> DROP      ( s line column )
  >R %INT PRIM>S CONCAT S"  column " S+ R> %INT PRIM>S CONCAT S" )" S+ 2 THROW-S ;
: J-BAD   ( a u -- ) \ this and where, or else what is there
  J-PEEK 0< IF 2DROP S" Unexpected end of JSON input" JS-SYNTAXERROR THEN
  DUP IF A>S S"  in JSON at position " S+ J-I @ J-WHERE THEN 2DROP
  S" Unexpected token '" A>S J-PEEK CHAR>S CONCAT S" ', " S+  J-N @ 28 > J-I @ A > AND IF S" ..." S+ THEN 22 CHAR>S CONCAT
  J-S @ J-N @ 28 > IF J-I @ A - 0 MAX J-I @ A + J-N @ MIN ELSE 0 J-N @ THEN SUBTEXT CONCAT  22 CHAR>S CONCAT
  J-N @ 28 > J-I @ A + J-N @ < AND IF S" ..." S+ THEN  S"  is not valid JSON" S+ 2 THROW-S ;
: J-WS    ( -- ) BEGIN J-PEEK DUP 20 = OVER A = OR OVER D = OR SWAP 9 = OR WHILE J-NEXT REPEAT ;
: J-NEED  ( c a u -- ) ROT J-PEEK = IF 2DROP J-NEXT ELSE J-BAD THEN ;
: J-HEX   ( -- n ) 0 4 FOR J-NEXT J-PEEK AS-DIGIT DUP F U> IF S" Bad Unicode escape" J-BAD THEN SWAP 4 LSHIFT + NEXT ;
: J-ESC   ( -- c ) \ what the letter behind \ stands for
  J-PEEK DUP 22 = OVER 5C = OR OVER 2F = OR IF EXIT THEN
  DUP 62 = IF DROP 8 EXIT THEN  DUP 66 = IF DROP C EXIT THEN  DUP 6E = IF DROP A EXIT THEN  DUP 72 = IF DROP D EXIT THEN
  DUP 74 = IF DROP 9 EXIT THEN  75 = 0= IF S" Bad escaped character" J-BAD THEN  J-HEX ;
: J-PLAIN ( -- c ) \ goes on to the next " or \
  BEGIN J-PEEK DUP 22 = OVER 5C = OR 0= WHILE
    DUP 0< IF S" Unterminated string in JSON at position " A>S J-N @ J-WHERE THEN
    20 < IF S" Bad control character in string literal" J-BAD THEN  J-NEXT REPEAT ;
: J-STRING ( -- s ) \ we stand on its "
  J-NEXT J-I @ J-PLAIN 22 = IF J-S @ SWAP J-I @ SUBTEXT J-NEXT EXIT THEN                       ( from )
  DUP BEGIN J-NEXT J-NEXT J-PLAIN 22 = UNTIL  J-I @ OVER - DUP WORKED -1 NEW-TEXT >R  J-I !  0         ( k   R: text )
  BEGIN J-PEEK DUP 22 = 0= WHILE DUP 5C = IF DROP J-NEXT J-ESC THEN  OVER R@ SWAP CHAR! 1+ J-NEXT REPEAT DROP J-NEXT
  R> 0 ROT SUBTEXT >LATIN NIP ;
: J-DIGIT? ( -- f ) J-PEEK 30 - A U< ;
: J-DIGITS ( a u -- ) J-DIGIT? 0= IF J-BAD THEN 2DROP BEGIN J-DIGIT? WHILE J-NEXT REPEAT ;
: J-NUMBER ( -- v )
  J-I @  J-PEEK 2D = IF J-NEXT J-DIGIT? 0= IF S" No number after minus sign" J-BAD THEN THEN
  J-PEEK 30 = IF J-NEXT J-DIGIT? IF S" Unexpected number" J-BAD THEN ELSE OUT 0 J-DIGITS THEN
  J-PEEK DUP 2E = SWAP 20 OR 65 = OR 0= IF J-I @ OVER - A < J-S @ 2PICK CHAR@ 2D = 0= AND IF        \ a small whole one
    0 SWAP J-I @ OVER - FOR DUP >R J-S @ SWAP CHAR@ 30 - SWAP A * + R> 1+ NEXT DROP %INT EXIT THEN THEN
  J-PEEK 2E = IF J-NEXT S" Unterminated fractional number" J-DIGITS THEN
  J-PEEK 20 OR 65 = IF J-NEXT J-PEEK DUP 2B = SWAP 2D = OR IF J-NEXT THEN S" Exponent part is missing a number" J-DIGITS THEN
  J-S @ SWAP J-I @ SUBTEXT TEXT>D F>V ;
: J-WORD  ( v a u -- v ) FOR COUNT J-PEEK = 0= IF OUT 0 J-BAD THEN J-NEXT NEXT DROP ;
: J-DEEP  ( -- ) 2 JROOM  JIN RP@ JCTX C + @ U< IF TOO-DEEP THEN ;
: J-VALUE ( -- ) \ onto the JS stack
  1 WORKED J-WS J-PEEK
  DUP 22 = IF DROP J-STRING S>V >JS EXIT THEN
  DUP 7B = IF DROP J-DEEP J-NEXT NEW-OBJECT O>V >JS  J-WS J-PEEK 7D = IF J-NEXT JOUT EXIT THEN
    S" Expected property name or '}'"
    BEGIN J-WS J-PEEK 22 = 0= IF J-BAD THEN 2DROP  J-STRING S>KEY >R  J-WS 3A S" Expected ':' after property name" J-NEED
      RECURSE  JS> R> %WEC TOP @ DEFINE  J-WS J-PEEK 2C = WHILE J-NEXT S" Expected double-quoted property name" REPEAT
    7D S" Expected ',' or '}' after property value" J-NEED JOUT EXIT THEN
  DUP 5B = IF DROP J-DEEP J-NEXT 0 NEW-ARRAY O>V >JS  J-WS J-PEEK 5D = IF J-NEXT JOUT EXIT THEN
    BEGIN RECURSE JS> TOP @ APPEND  J-WS J-PEEK 2C = WHILE J-NEXT REPEAT
    5D S" Expected ',' or ']' after array element" J-NEED JOUT EXIT THEN
  DUP 74 = IF DROP TRUE S" true" J-WORD >JS EXIT THEN  DUP 66 = IF DROP FALSE S" false" J-WORD >JS EXIT THEN
  DUP 6E = IF DROP NULL S" null" J-WORD >JS EXIT THEN
  DUP 2D = SWAP 30 - A U< OR IF J-NUMBER >JS EXIT THEN  OUT 0 J-BAD ;
: JSON>V  ( s -- v ) FLAT DUP J-S ! LEN J-N ! 0 J-I !  J-VALUE J-WS
  J-I @ J-N @ < IF S" Unexpected non-whitespace character after JSON at position " A>S J-I @ J-WHERE THEN JS> ;

\ --- the other way: a text in " " ---
VARIABLE Q-S   VARIABLE Q-TO                      \ the new text, or 0 while we count
: Q       ( k c -- k' ) Q-TO @ ?DUP IF 2PICK CHAR! ELSE DROP THEN 1+ ;
: Q-HEX   ( k c -- k' ) >R 5C Q 75 Q C BEGIN DUP R@ SWAP RSHIFT F AND DUP 9 > 27 AND + 30 + SWAP >R Q R> 4 - DUP 0< UNTIL DROP R> DROP ;
: Q-CHAR  ( k s i -- k' )
  2DUP CHAR@ DUP F800 AND D800 = IF DROP 2DUP LONE? ROT ROT CHAR@ SWAP IF Q-HEX ELSE Q THEN EXIT THEN  NIP NIP            ( k c )
  DUP 22 = OVER 5C = OR IF SWAP 5C Q SWAP Q EXIT THEN  DUP 1F > IF Q EXIT THEN
  DUP 8 = IF DROP 62 ELSE DUP 9 = IF DROP 74 ELSE DUP A = IF DROP 6E ELSE DUP C = IF DROP 66 ELSE DUP D = IF DROP 72 ELSE Q-HEX EXIT THEN THEN THEN THEN THEN
  SWAP 5C Q SWAP Q ;
: Q-ALL   ( -- n ) 0 22 Q 0 BEGIN DUP Q-S @ LEN < WHILE SWAP OVER Q-S @ SWAP Q-CHAR SWAP 1+ REPEAT DROP 22 Q ;
: QUOTED  ( s -- s ) FLAT Q-S !  0 Q-TO ! Q-ALL DUP WORKED  Q-S @ WIDE? NEW-TEXT Q-TO ! Q-ALL DROP  Q-TO @ ;
LIB: JSON-HELP
: P-JSON  0 ARG V>S JSON>V ;   1 M: json
: P-QUOTE 0 ARG DROP QUOTED S>V ;   1 M: quote
: P-BOXED ( -- v ) \ (o): what is in new Number(1), or undefined
  0 ARG OBJECT? IF 0 ARG DROP DUP C@ %BOXED = IF 10 + V@ EXIT THEN DROP THEN UNDEF ;   1 M: boxed
LIB: JSON-LIB
TEXT{ JSONS
(function ($) { "use strict";
const { isObj, isArray, keys, toInt, toLen, quote, boxed, json, own, put } = $;
const plain = v => { const b = boxed(v); return typeof b === "number" ? Number(v) : typeof b === "string" ? String(v) : b === undefined ? v : b; };
const revive = (o, k, f) => { const v = o[k];
  if (isObj(v)) for (const p of isArray(v) ? Array.from({ length: toLen(v.length) }, (x, i) => String(i)) : keys(v, 3)) { const x = revive(v, p, f); if (x === undefined) delete v[p]; else put(v, p, 7, x); }
  return $call(f, o, k, v); };
$.methods(JSON, {
  parse(text, f) { const v = json(text); return typeof f === "function" ? revive({ "": v }, "", f) : v; },
  stringify(value, by, space) {
    let list, f; if (typeof by === "function") f = by;
    else if (isArray(by)) { list = []; for (let i = 0; i < by.length; i++) { let k = by[i]; if (isObj(k)) { const b = boxed(k); k = typeof b === "number" || typeof b === "string" ? String(k) : undefined; } if (typeof k === "number") k = String(k); if (typeof k === "string" && !list.includes(k)) list.push(k); } }
    space = plain(space); const gap = typeof space === "number" ? " ".repeat(Math.max(0, Math.min(10, toInt(space)))) : typeof space === "string" ? space.slice(0, 10) : "";
    const open = [];
    const walk = (o, k, v, line) => {
      if (isObj(v)) { const t = v.toJSON; if (typeof t === "function") v = $call(t, v, String(k)); }
      if (f) v = $call(f, o || { "": value }, String(k), v);
      if (isObj(v)) { const b = boxed(v); if (b !== undefined) v = plain(v); }
      if (typeof v === "string") return quote(v); if (typeof v === "number") return v - v === 0 ? "" + v : "null";
      if (v === null) return "null"; if (v === true) return "true"; if (v === false) return "false"; if (typeof v !== "object") return undefined;
      if (open.includes(v)) throw new TypeError("Converting circular structure to JSON"); open.push(v);
      const inner = line + gap, between = gap ? ",\n" + inner : ","; let r = "", some = false;
      if (isArray(v)) { const n = toLen(v.length); for (let i = 0; i < n; i++) { const x = walk(v, i, v[i], inner); if (i) r += between; r += x === undefined ? "null" : x; } some = n > 0;
        r = some && gap ? "[\n" + inner + r + "\n" + line + "]" : "[" + r + "]"; }
      else { const ks = list || keys(v, 3); for (let i = 0; i < ks.length; i++) { const p = ks[i]; const x = walk(v, p, v[p], inner); if (x !== undefined) { if (some) r += between; some = true; r += quote(p) + (gap ? ": " : ":") + x; } }
        r = some && gap ? "{\n" + inner + r + "\n" + line + "}" : "{" + r + "}"; }
      open.pop(); return r; };
    return walk(undefined, "", value, ""); }
});
})
}TEXT
: LOAD-JSON ( -- ) JSON-HELP HELPER  JSON-LIB S" JSON" NEW-LIB S" JSON" TAGGED  JSONS OURS ;
' LOAD-JSON GLOBAL LAZY: JSON ;
