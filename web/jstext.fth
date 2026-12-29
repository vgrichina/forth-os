\ jstext.fth: the methods of JavaScript's strings. See JS.md
HEX
\ --- small and capital letters, by runs: first capital letter, how many, how far away the small ones are, 1 if only every second is one ---
: R,      ( first n away step-1 -- ) SWAP 2SWAP SWAP , , , , ;
CREATE LETTERS
 0C0 17 20 0 R,  D8 7 20 0 R,  100 2F 1 1 R,  410 20 20 0 R,  400 10 50 0 R,  391 11 20 0 R,  3A3 9 20 0 R,  132 5 1 1 R,  139 F 1 1 R,  14A 2D 1 1 R,  178 1 -79 0 R,
 179 5 1 1 R,  181 1 0D2 0 R,  182 3 1 1 R,  186 1 0CE 0 R,  187 1 1 0 R,  189 2 CD 0 R,  18B 1 1 0 R,  18E 1 4F 0 R,  18F 1 CA 0 R,  190 1 CB 0 R,  191 1 1 0 R,
 193 1 CD 0 R,  194 1 CF 0 R,  196 1 D3 0 R,  197 1 D1 0 R,  198 1 1 0 R,  19C 1 D3 0 R,  19D 1 D5 0 R,  19F 1 D6 0 R,  1A0 5 1 1 R,  1A6 1 DA 0 R,  1A7 1 1 0 R,
 1A9 1 DA 0 R,  1AC 1 1 0 R,  1AE 1 DA 0 R,  1AF 1 1 0 R,  1B1 2 D9 0 R,  1B3 3 1 1 R,  1B7 1 DB 0 R,  1B8 1 1 0 R,  1BC 1 1 0 R,  1C4 1 2 0 R,  1C7 1 2 0 R,
 1CA 1 2 0 R,  1CD F 1 1 R,  1DE 11 1 1 R,  1F1 1 2 0 R,  1F4 1 1 0 R,  1F6 1 -61 0 R,  1F7 1 -38 0 R,  1F8 27 1 1 R,  220 1 -82 0 R,  222 11 1 1 R,  23A 1 2A2B 0 R,
 23B 1 1 0 R,  23D 1 -A3 0 R,  23E 1 2A28 0 R,  241 1 1 0 R,  243 1 -C3 0 R,  244 1 45 0 R,  245 1 47 0 R,  246 9 1 1 R,  370 3 1 1 R,  376 1 1 0 R,  37F 1 74 0 R,
 386 1 26 0 R,  388 3 25 0 R,  38C 1 40 0 R,  38E 2 3F 0 R,  3CF 1 8 0 R,  3D8 17 1 1 R,  3F7 1 1 0 R,  3F9 1 -7 0 R,  3FA 1 1 0 R,  3FD 3 -82 0 R,  460 21 1 1 R,
 48A 35 1 1 R,  4C0 1 F 0 R,  4C1 D 1 1 R,  4D0 5F 1 1 R,  531 26 30 0 R,  10A0 26 1C60 0 R,  10C7 1 1C60 0 R,  10CD 1 1C60 0 R,  13A0 50 97D0 0 R,  13F0 6 8 0 R,
 1C89 1 1 0 R,  1C90 2B -BC0 0 R,  1CBD 3 -BC0 0 R,  1E00 95 1 1 R,  1EA0 5F 1 1 R,  1F08 8 -8 0 R,  1F18 6 -8 0 R,  1F28 8 -8 0 R,  1F38 8 -8 0 R,  1F48 6 -8 0 R,
 1F59 7 -8 1 R,  1F68 8 -8 0 R,  1FB8 2 -8 0 R,  1FBA 2 -4A 0 R,  1FC8 4 -56 0 R,  1FD8 2 -8 0 R,  1FDA 2 -64 0 R,  1FE8 2 -8 0 R,  1FEA 2 -70 0 R,  1FEC 1 -7 0 R,
 1FF8 2 -80 0 R,  1FFA 2 -7E 0 R,  2160 10 10 0 R,  24B6 1A 1A 0 R,  1C5 1 1 0 R,  1C8 1 1 0 R,  1CB 1 1 0 R,  1F2 1 1 0 R,  2C00 30 30 0 R,  A640 2D 1 1 R,  FF21 1A 20 0 R,  0 ,
CREATE ODD-LETTERS B5 , 39C ,  131 , 49 ,  17F , 53 ,  3C2 , 3A3 ,  345 , 399 ,  3D0 , 392 ,  3D1 , 398 ,  3D5 , 3A6 ,  3D6 , 3A0 ,  1C5 , 1C4 ,  1C8 , 1C7 ,  1CB , 1CA ,  1F2 , 1F1 ,  3F0 , 39A ,  3F1 , 3A1 ,  3F5 , 395 ,  1E9B , 1E60 ,  1FBE , 399 ,  0 ,
: RUN-OF  ( c way -- a -1 | 0 ) \ way 0: among the capital letters, -1: among the small ones
  >R LETTERS BEGIN DUP @ WHILE                            ( c a )
    2DUP @ - OVER 8 + @ R@ AND -                          ( c a k )
    2DUP SWAP 4 + @ U< OVER 3PICK C + @ AND 0= AND IF R> 2DROP NIP -1 EXIT THEN
    DROP 10 + REPEAT  R> 2DROP DROP 0 ;
: SMALL   ( c -- c ) DUP 80 < IF DUP 41 5B WITHIN IF 20 + THEN EXIT THEN  DUP 1E9E = IF DROP DF EXIT THEN  DUP 0 RUN-OF IF 8 + @ + THEN ;
: CAPITAL ( c -- c )
  DUP 80 < IF DUP 61 7B WITHIN IF 20 - THEN EXIT THEN
  ODD-LETTERS BEGIN DUP @ WHILE 2DUP @ = IF NIP 4 + @ EXIT THEN 8 + REPEAT DROP  DUP -1 RUN-OF IF 8 + @ - THEN ;
: LETTER? ( s i -- f ) 2DUP SWAP LEN U< IF CHAR@ DUP SMALL SWAP CAPITAL = 0= ELSE 2DROP 0 THEN ;
VARIABLE L-WAY   VARIABLE L-MORE   VARIABLE L-WIDE   VARIABLE L-NEW   VARIABLE L-S   VARIABLE L-T   VARIABLE L-TO
: L-AT    ( i -- c ) L-S @ SWAP CHAR@ ;
: OTHER   ( i -- c more|0 ) \ character i in the other size; the sharp s and the Turkish I become two
  DUP L-AT L-WAY @ IF NIP DUP DF = IF DROP 53 53 ELSE CAPITAL 0 THEN EXIT THEN
  DUP 130 = IF 2DROP 69 307 EXIT THEN
  DUP 3A3 = IF DROP DUP 1- L-S @ SWAP LETTER?  SWAP 1+ L-S @ SWAP LETTER? 0= AND IF 3C2 ELSE 3C3 THEN 0 EXIT THEN  NIP SMALL 0 ;
: +CHAR   ( c -- ) L-T @ L-TO @ CHAR! 1 L-TO +! ;
: ASCII-CASES ( upper? -- )
  80 FOR 80 R@ - OVER IF CAPITAL ELSE SMALL THEN C, NEXT DROP ALIGN ;
CREATE ASCII-LOWER 0 ASCII-CASES
CREATE ASCII-UPPER -1 ASCII-CASES
VARIABLE L-ASCII
: ASCII-CHANGE? ( s -- changed? ascii? )
  0 OVER C + ROT LEN FOR
    DUP C@ DUP 80 U< 0= IF 2DROP DROP R> DROP 0 0 EXIT THEN
    DUP L-ASCII @ + C@ = 0= ROT OR SWAP 1+
  NEXT DROP -1 ;
: ASCII-RESIZE ( s -- s' handled? )
  DUP ASCII-CHANGE? 0= IF DROP 0 EXIT THEN
  IF
    DUP LEN DUP 0 NEW-TEXT >R SWAP C + SWAP R@ C + SWAP
    FOR OVER C@ L-ASCII @ + C@ OVER C! 1+ SWAP 1+ SWAP NEXT 2DROP R>
  THEN -1 ;
: RESIZED ( s way -- s )
  L-WAY ! FLAT DUP WIDE? 0= IF
    L-WAY @ IF ASCII-UPPER ELSE ASCII-LOWER THEN L-ASCII !
    ASCII-RESIZE IF EXIT THEN
  THEN
  DUP L-S ! DUP WIDE? L-WIDE !  0 L-MORE !  0 L-NEW !  0 L-TO !
  0 BEGIN DUP L-S @ LEN < WHILE
    DUP OTHER IF 1 L-MORE +! THEN DUP FF > IF -1 L-WIDE ! THEN OVER L-AT = 0= IF 1 L-NEW ! THEN 1+ REPEAT DROP
  L-NEW @ 0= IF EXIT THEN
  LEN L-MORE @ + L-WIDE @ NEW-TEXT L-T !
  0 BEGIN DUP L-S @ LEN < WHILE DUP OTHER SWAP +CHAR ?DUP IF +CHAR THEN 1+ REPEAT DROP  L-T @ ;

\ --- where in a text? ---
: OPT?    ( i -- f ) ARG UNDEF? 0= ;
: CLAMPED ( v n -- i ) \ a whole number, brought to 0 to n
  >R DUP %INT = IF DROP 0 MAX R> MIN ELSE NIP 0< R> SWAP IF DROP 0 THEN THEN ;
: AT-MOST ( i n -- i' ) \ argument i as such a place
  >R ARG DUP %UNDEF = IF 2DROP R> DROP 0 EXIT THEN
  DUP %INT <> IF >JS POPNUM >INTEGER THEN R> CLAMPED ;
: FROM-ENDS ( i n -- i' ) >R ARG>JS POPNUM >INTEGER 2DUP V>F NIP 0< IF R@ +V THEN R> CLAMPED ;    \ below 0: from the end
VARIABLE WORK
: WORKED  ( n -- ) WORK +!  WORK @ 8000 > IF 0 WORK ! WATCH THEN ;
: HERE?   ( s t i -- f ) \ is t in s at i, where there is room for it? Both flat
  OVER LEN 0 BEGIN 2DUP > WHILE                           ( s t i n k )
    >R >R  2PICK OVER R> R@ SWAP >R + CHAR@  2PICK R> R@ SWAP >R CHAR@ = 0= IF R> R> WORKED 2DROP 2DROP 0 EXIT THEN
    R> R> 1+ REPEAT  WORKED DROP 2DROP DROP -1 ;
: FIRST-AT-SLOW ( s t from -- idx work ) 2DROP DROP -2 0 ;
: FIRST-AT ( s t from -- i ) \ the first one from there on, or -1. Both flat
  3DUP JS-PREFER JS-FIRST-AT FIRST-AT-SLOW
  OVER -2 <> IF WORKED NIP NIP NIP EXIT THEN 2DROP
  BEGIN 2PICK LEN 2PICK LEN - OVER < 0= WHILE
    3DUP HERE? IF NIP NIP EXIT THEN 1 WORKED 1+ REPEAT  2DROP DROP -1 ;
: LAST-AT ( s t from -- i ) \ the last one from there down
  BEGIN DUP 0< 0= WHILE 3DUP HERE? IF NIP NIP EXIT THEN 1 WORKED 1- REPEAT  2DROP DROP -1 ;
' FIRST-AT 'FIND !   ' HERE? 'HERE !
: TEXT-ARG ( i -- s ) ARG V>S FLAT ;
: IS-PATTERN? ( v -- f )
  2DUP OBJECT? 0= IF 2DROP 0 EXIT THEN  2DUP >JS $MATCH @ GETV JS> 2DUP UNDEF? IF 2DROP DROP C@ %PATTERN = ELSE TRUTH NIP NIP THEN ;
: NO-PATTERN ( i -- s ) \ the argument, which must not be a pattern
  DUP ARG DUP %STR = IF DROP NIP FLAT EXIT THEN
  IS-PATTERN? IF S" First argument must not be a regular expression" JS-TYPEERROR THEN TEXT-ARG ;

\ --- the methods ---
LIB: STRING2-LIB
: S-INDEXOF THIS-S 0 TEXT-ARG 1 2PICK LEN AT-MOST FIRST-AT %INT ;   1 M: indexOf
: S-LASTINDEXOF
  THIS-S 0 TEXT-ARG  1 ARG>JS POPNUM 2DUP V>F NAN? IF 2DROP INFINITY THEN >INTEGER                 ( s t v )
  3PICK LEN 3PICK LEN - DUP 0< IF DROP 2DROP 2DROP -1 %INT EXIT THEN CLAMPED LAST-AT %INT ;   1 M: lastIndexOf
: S-INCLUDES THIS-S 0 NO-PATTERN 1 2PICK LEN AT-MOST FIRST-AT 0< 0= BOOL>V ;   1 M: includes
\ The native helper returns 1 to request ordinary argument conversion.
\ A completed comparison returns 0 or -1 and the same work count as HERE?.
: STARTS-SLOW ( -- retry work ) 1 0 ;
: S-STARTS ( -- v )
  ARGC 1 = IF
    JS-PREFER JS-STARTS1 STARTS-SLOW
    OVER 1 <> IF WORKED BOOL>V EXIT THEN 2DROP
  THEN
  THIS-S 0 NO-PATTERN 1 2PICK LEN AT-MOST
  2PICK LEN 2PICK LEN - OVER < IF 2DROP DROP 0 ELSE HERE? THEN BOOL>V ;   1 M: startsWith
: S-ENDS  THIS-S 0 NO-PATTERN 1 OPT? IF 1 2PICK LEN AT-MOST ELSE OVER LEN THEN
  OVER LEN - DUP 0< IF 2DROP DROP 0 ELSE HERE? THEN BOOL>V ;   1 M: endsWith
: S-SLICE THIS-S 0 OVER LEN FROM-ENDS  1 OPT? IF 1 2PICK LEN FROM-ENDS ELSE OVER LEN THEN SUBTEXT S>V ;   2 M: slice
: S-SUBSTRING THIS-S 0 OVER LEN AT-MOST  1 OPT? IF 1 2PICK LEN AT-MOST ELSE OVER LEN THEN
  2DUP > IF SWAP THEN SUBTEXT S>V ;   2 M: substring
: S-SUBSTR THIS-S 0 OVER LEN FROM-ENDS  1 OPT? IF 1 2PICK LEN 2PICK - AT-MOST OVER + ELSE OVER LEN THEN SUBTEXT S>V ;   2 M: substr
: S-AT    THIS-S 0 ARG>JS POPNUM >INTEGER 2DUP V>F NIP 0< IF 2PICK LEN +V THEN
  %INT = IF SWAP CHAR-OF IF EXIT THEN ELSE 2DROP THEN UNDEF ;   1 M: at
: POINT@  ( s i -- c n ) \ the code point there, and how many characters it takes
  2DUP SWAP PAIR? IF 2DUP CHAR@ D800 - A LSHIFT ROT ROT 1+ CHAR@ + 2400 + 2 ELSE CHAR@ 1 THEN ;
: S-CODEPOINT THIS-S 0 ARG>JS POPNUM >INTEGER %INT = IF 2DUP SWAP LEN U< IF POINT@ DROP %INT EXIT THEN THEN 2DROP UNDEF ;   1 M: codePointAt
: S-CONCAT THIS-S 0 BEGIN DUP ARGC < WHILE DUP >R ARG V>S CONCAT R> 1+ REPEAT DROP S>V ;   1 M: concat
: TIMES   ( s n -- s ) \ so often
  OVER LEN 0= IF DROP EXIT THEN
  $EMPTY @ ROT ROT BEGIN DUP WHILE  DUP 1 AND IF >R TUCK CONCAT SWAP R> THEN  1 RSHIFT DUP IF SWAP DUP CONCAT SWAP THEN REPEAT 2DROP ;
: S-REPEAT THIS-S 0 ARG>JS POPNUM >INTEGER
  2DUP V>F 2DUP 0 0 F< ROT ROT FINITE? 0= OR IF S" Invalid count value" JS-RANGEERROR THEN
  %INT = 0= IF DROP DUP LEN IF 7FFFFFFF ELSE 0 THEN THEN TIMES S>V ;   1 M: repeat
: FILLER  ( s -- s' ) \ what comes beside s, by the arguments
  0 ARG>JS POPNUM V>LENGTH %INT = 0= IF DROP 7FFFFFFF THEN  1 OPT? IF 1 TEXT-ARG ELSE S"  " A>S THEN     ( s n t )
  ROT LEN ROT SWAP - DUP 1 < 2PICK LEN 0= OR IF 2DROP $EMPTY @ EXIT THEN     ( t k )
  DUP 10000000 > IF S" Invalid string length" JS-RANGEERROR THEN
  DUP >R OVER LEN + 1- OVER LEN / TIMES FLAT 0 R> SUBTEXT ;
: S-PADSTART THIS-S DUP FILLER SWAP CONCAT S>V ;   2 M: padStart
: S-PADEND THIS-S DUP FILLER CONCAT S>V ;   2 M: padEnd
: S-TRIM  THIS-S 3 TRIMMED S>V ;   0 M: trim
: S-TRIMSTART THIS-S 1 TRIMMED S>V ;   0 M: trimStart
: S-TRIMEND THIS-S 2 TRIMMED S>V ;   0 M: trimEnd
: S-LOWER THIS-S 0 RESIZED S>V ;   0 M: toLowerCase
: S-UPPER THIS-S -1 RESIZED S>V ;   0 M: toUpperCase
: S-LOWER2 S-LOWER ;   0 M: toLocaleLowerCase
: S-UPPER2 S-UPPER ;   0 M: toLocaleUpperCase
: LONE?   ( s i -- f ) \ half of a pair without the other one?
  2DUP CHAR@ F800 AND D800 = 0= IF 2DROP 0 EXIT THEN  2DUP SWAP PAIR? IF 2DROP 0 EXIT THEN
  DUP IF 1- SWAP PAIR? ELSE 2DROP 0 THEN 0= ;
: S-WELL  THIS-S DUP LEN FOR DUP R@ 1- LONE? IF R> 2DROP FALSE EXIT THEN NEXT DROP TRUE ;   0 M: isWellFormed
: S-TOWELL THIS-S DUP WIDE? 0= IF S>V EXIT THEN  DUP LEN -1 NEW-TEXT
  OVER LEN FOR OVER R@ 1- LONE? IF FFFD ELSE OVER R@ 1- CHAR@ THEN OVER R@ 1- CHAR! NEXT NIP S>V ;   0 M: toWellFormed
LIB: STRING2-FUNCTIONS
: S-FROMPOINT
  $EMPTY @ 0 BEGIN DUP ARGC < WHILE                       ( s i )
    DUP ARG>JS POPNUM DUP %INT = IF OVER 110000 U< ELSE 0 THEN 0= IF >JS TOSTR JS> DROP S" Invalid code point " A>S SWAP CONCAT 1 THROW-S THEN
    DROP DUP FFFF > IF 10000 - DUP A RSHIFT D800 + CHAR>S SWAP 3FF AND DC00 + CHAR>S CONCAT ELSE CHAR>S THEN
    ROT SWAP CONCAT SWAP 1+ REPEAT DROP S>V ;   1 M: fromCodePoint
LIB: TEXT2-LIB                     \ for the JavaScript
VARIABLE P-S   VARIABLE P-T   VARIABLE P-A   VARIABLE P-N
: +PIECE  ( from to -- f ) \ is there room for more?
  P-S @ ROT ROT SUBTEXT S>V P-A @ APPEND  P-A @ LENGTH P-N @ < ;
: PIECES  ( -- )
  P-N @ 0= IF EXIT THEN
  P-T @ LEN 0= IF 0 BEGIN DUP P-S @ LEN < IF DUP DUP 1+ +PIECE ELSE 0 THEN WHILE 1 WORKED 1+ REPEAT DROP EXIT THEN
  0 BEGIN P-S @ P-T @ 2PICK FIRST-AT DUP 0< 0= WHILE TUCK +PIECE 0= IF DROP EXIT THEN P-T @ LEN + REPEAT  DROP P-S @ LEN +PIECE DROP ;
: P-PIECES 0 ARG DROP FLAT P-S !  1 ARG DROP FLAT P-T !  2 ARG V>F F>N P-N !  0 NEW-ARRAY P-A !  PIECES P-A @ O>V ;   3 M: pieces
: P-CAPITAL 0 ARG>N 0 MAX 10FFFF MIN CAPITAL %INT ;   1 M: capital
TEXT{ TEXTS
(function ($) { "use strict";
const { fn, obj, isObj, toInt, toLen, find, sub, pieces, methods } = $, S = String.prototype;
const here = (s, what) => { if (s == null) throw new TypeError("String.prototype." + what + " called on null or undefined"); return s; };
const via = (x, sym) => { if (!isObj(x)) return undefined; const f = x[sym]; return f == null ? undefined : fn(f); };
const expand = $.expand = (t, m, s, at, groups, names) => { // $1, $& and the others in what replaces m
  let i = t.indexOf("$"); if (i < 0) return t; let r = "", from = 0; const n = groups.length;
  for (; i >= 0; i = t.indexOf("$", from)) { r += sub(t, from, i); const c = t[i + 1]; from = i + 2;
    if (c === "$") r += "$"; else if (c === "&") r += m; else if (c === "`") r += sub(s, 0, at); else if (c === "'") r += s.slice(at + m.length);
    else if (c >= "0" && c <= "9") { let k = +c; const d = t[i + 2]; if (d >= "0" && d <= "9" && k * 10 + +d <= n && k * 10 + +d > 0) { k = k * 10 + +d; from++; }
      if (k > 0 && k <= n) { const g = groups[k - 1]; if (g !== undefined) r += g; } else r += sub(t, i, from); }
    else if (c === "<" && names !== undefined) { const e = t.indexOf(">", from); if (e < 0) r += "$<"; else { const g = names[sub(t, from, e)]; if (g !== undefined) r += String(g); from = e + 1; } }
    else { r += "$"; from = i + 1; } }
  return r + t.slice(from); };
const replace = (s, x, y, all) => { s = `${s}`; x = `${x}`; const f = typeof y === "function"; if (!f) y = `${y}`;
  const n = x.length; let i = find(s, x, 0), from = 0, r = ""; if (i < 0) return s;
  do { r += sub(s, from, i) + (f ? String($call(y, undefined, x, i, s)) : expand(y, x, s, i, [])); from = i + n; if (!all) break; i = i + (n || 1) > s.length ? -1 : find(s, x, i + (n || 1)); } while (i >= 0);
  return r + s.slice(from); };
const pattern = (s, x, name, flags) => { const r = new RegExp(x, flags); return $call(r[name], r, String(s)); };
const marks = "\u0300\u0301\u0302\u0303\u0304\u0306\u0307\u0308\u030a\u030b\u030c\u0323\u0327\u0328";
const parts = "AaAbAcAdAhAi  CmEaEbEcEhIaIbIcIh  NdOaObOcOdOh    UaUbUcUhYb    aaabacadahai  cmeaebecehiaibicih  ndoaobocodoh    uaubucuhyb  yhAeaeAfafAnanCbcbCcccCgcgCkckDkdk    EeeeEfefEgegEnenEkekGcgcGfgfGgggGmgmHchc    IdidIeieIfifIninIg      JcjcKmkm  LblbLmlmLklk        NbnbNmnmNknk      OeoeOfofOjoj    RbrbRmrmRkrkSbsbScscSmsmSkskTmtmTktk    UdudUeueUfufUiuiUjujUnunWcwcYcycYhZbzbZgzgZkzk  ";
const apart = s => { let r = ""; for (let i = 0; i < s.length; i++) { const k = 2 * (s.charCodeAt(i) - 192), b = parts[k]; r += b === undefined || b === " " ? s[i] : b + marks[parts.charCodeAt(k + 1) - 97]; } return r; };
const joined = s => { let r = ""; for (let i = 0; i < s.length; i++) { const m = marks.indexOf(s[i]); if (m >= 0 && r) { const last = r.length - 1, p = r[last] + String.fromCharCode(97 + m); let k = parts.indexOf(p);
    while (k >= 0 && k % 2) k = parts.indexOf(p, k + 1); if (k >= 0) { r = r.slice(0, last) + String.fromCharCode(192 + k / 2); continue; } } r += s[i]; } return r; };
const latin = s => { for (let i = 0; i < s.length; i++) if (s.charCodeAt(i) >= 192) return false; return true; };
const order = " _-,;:!?.'\"()[]{}@*/\\&#%`^+<=>|~$0123456789abcdefghijklmnopqrstuvwxyz", rank = c => { const k = order.indexOf(c); return k < 0 ? 1000 + c.charCodeAt(0) : k; };
$.collate = (a, b, numeric, base) => { // letters first, then accents, then small before capital ones
  if (a === b) return 0; a = latin(a) ? a : apart(a); b = latin(b) ? b : apart(b); let i = 0, j = 0, accent = 0, size = 0;
  for (;;) { while (i < a.length && marks.includes(a[i])) { i++; if (!(marks.includes(b[j]) && b[j++] === a[i - 1])) accent = accent || 1; } while (j < b.length && marks.includes(b[j])) { j++; accent = accent || -1; }
    if (i >= a.length || j >= b.length) { if (i < a.length) return 1; if (j < b.length) return -1; return base === "base" ? 0 : accent || (base === "accent" ? 0 : size); }
    const x = a[i], y = b[j];
    if (numeric && x >= "0" && x <= "9" && y >= "0" && y <= "9") { let p = "", q = ""; while (a[i] >= "0" && a[i] <= "9") p += a[i++]; while (b[j] >= "0" && b[j] <= "9") q += b[j++]; if (+p !== +q) return +p < +q ? -1 : 1; continue; }
    if (x !== y) { const p = x.toLowerCase(), q = y.toLowerCase(); if (p !== q) return rank(p) < rank(q) ? -1 : 1; size = size || (x === p ? -1 : 1); }
    i++; j++; } };
methods(S, {
  split(x, n) { here(this, "split"); const f = via(x, Symbol.split); if (f) return $call(f, x, this, n); const s = `${this}`; n = n === undefined ? 4294967295 : n >>> 0; const t = `${x}`;
    return n === 0 ? [] : x === undefined ? [s] : pieces(s, t, n > 0x7fffffff ? 0x7fffffff : n); },
  replace(x, y) { here(this, "replace"); const f = via(x, Symbol.replace); return f ? $call(f, x, this, y) : replace(this, x, y, false); },
  replaceAll(x, y) { here(this, "replaceAll"); if ($.isPattern(x) && !String(x.flags).includes("g")) throw new TypeError("replaceAll must be called with a global RegExp");
    const f = via(x, Symbol.replace); return f ? $call(f, x, this, y) : replace(this, x, y, true); },
  match(x) { here(this, "match"); const f = via(x, Symbol.match); return f ? $call(f, x, this) : pattern(this, x, Symbol.match); },
  matchAll(x) { here(this, "matchAll"); if ($.isPattern(x) && !String(x.flags).includes("g")) throw new TypeError("String.prototype.matchAll called with a non-global RegExp argument");
    const f = via(x, Symbol.matchAll); return f ? $call(f, x, this) : pattern(this, x, Symbol.matchAll, "g"); },
  search(x) { here(this, "search"); const f = via(x, Symbol.search); return f ? $call(f, x, this) : pattern(this, x, Symbol.search); },
  normalize(form) { const s = String(here(this, "normalize")); form = form === undefined ? "NFC" : String(form);
    if (form === "NFC" || form === "NFKC") return latin(s) ? s : joined(s); if (form === "NFD" || form === "NFKD") return latin(s) ? s : apart(s); throw new RangeError("The normalization form should be one of NFC, NFD, NFKC, NFKD."); },
  localeCompare(x, where, how) { return $.collate(String(here(this, "localeCompare")), String(x), how && how.numeric, how && how.sensitivity); }
});
const tag = (name, t, attr) => { const f = { [name](x) { return "<" + t + (attr ? " " + attr + "=\"" + pieces(String(x), "\"", 0x7fffffff).join("&quot;") + "\"" : "") + ">" + String(here(this, name)) + "</" + t + ">"; } }; methods(S, f); };
for (const [n, t, a] of [["anchor", "a", "name"], ["big", "big"], ["blink", "blink"], ["bold", "b"], ["fixed", "tt"], ["fontcolor", "font", "color"], ["fontsize", "font", "size"], ["italics", "i"], ["link", "a", "href"], ["small", "small"], ["strike", "strike"], ["sub", "sub"], ["sup", "sup"]]) tag(n, t, a);
methods(String, { raw(t) { const o = obj(obj(t).raw), n = toLen(o.length); let r = ""; for (let i = 0; i < n; i++) { r += String(o[i]); if (i + 1 < n && i + 1 < arguments.length) r += String(arguments[i + 1]); } return r; } });
})
}TEXT
: P-ISPATTERN 0 ARG IS-PATTERN? BOOL>V ;   1 M: isPattern
: LOAD-TEXTS ( -- ) TEXT2-LIB HELPER TEXTS OURS ;
' LOAD-TEXTS STRING-PROTO LAZY: split replace replaceAll match matchAll search normalize localeCompare
  anchor big blink bold fixed fontcolor fontsize italics link small strike sub sup ;
' LOAD-TEXTS $STRING-FUNCTION LAZY: raw ;
: ALSO    ( a u a u o -- ) \ the property of the first name under the second one, too
  >R 2SWAP A>S ATOM R@ OWN IF DROP V@ 2SWAP A>S ATOM %WC R> DEFINE ELSE 2DROP R> DROP THEN ;
: LIB-TEXT ( -- )
  STRING2-LIB STRING-PROTO @ INSTALL  STRING2-FUNCTIONS $STRING-FUNCTION @ INSTALL
  S" trimStart" S" trimLeft" STRING-PROTO @ ALSO  S" trimEnd" S" trimRight" STRING-PROTO @ ALSO ;
' LIB-TEXT +LIB
