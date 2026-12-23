\ text.fth: web pages in letters, 80 x 25 and over the serial line, see ../BROWSER.md. Needs html.fth and url.fth.
\   S" /docs/a.htm" BROWSE    a file, or http://..; arrows, page up and down: scroll; Tab or n, p: next and last
\                             link; Enter: follow; Backspace: back; g: an address; Esc or q: leave
\   BROWSE-TEXT               goes on with the page we have, also one that PARSE made
\   S" /docs/a.htm" OPEN-PAGE .PAGE    prints it, links with numbers;  3 VISIT .PAGE   BACK-PAGE .PAGE
\ Files are http://disk/.. inside, or http://here/.. for those found from the current directory.
\ For the web, 'GET holds a word ( url u -- a u ); USE-HTTP sets it, if http.fth is there. WEB-ROOM is for its text.
: NEEDS    ( "word" "file" -- ) PARSE-NAME FIND >R PARSE-NAME R> IF 2DROP ELSE INCLUDED THEN ;
HEX
: BORROWED ( -- ) \ what url.fth needs of wpa.fth and gzip.fth, if they are not there
  S" BYTES>" FIND 0= IF S" : 2SWAP ROT >R ROT R> ; : BYTES> MOVE ;" EVALUATE THEN
  S" NYBBLE" FIND 0= IF S" : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;" EVALUATE THEN ;  BORROWED
NEEDS URL-JOIN /web/url.fth
NEEDS UNSEEN? /web/html.fth
HEX
NATIVE-ON
\ --- characters of the PC for those of the web ---
CREATE PC-LETTERS                  \ 80 to FF, 2 bytes each
OLD: C7 FC E9 E2 E4 E0 E5 E7 EA EB E8 EF EE EC C4 C5 C9 E6 C6 F4 F6 F2 FB F9 FF D6 DC A2 A3 A5 20A7 192
  E1 ED F3 FA F1 D1 AA BA BF 2310 AC BD BC A1 AB BB 2591 2592 2593 2502 2524 2561 2562 2556 2555 2563 2551 2557 255D 255C 255B 2510
  2514 2534 252C 251C 2500 253C 255E 255F 255A 2554 2569 2566 2560 2550 256C 2567 2568 2564 2565 2559 2558 2552 2553 256B 256A 2518 250C
  2588 2584 258C 2590 2580 3B1 DF 393 3C0 3A3 3C3 B5 3C4 3A6 398 3A9 3B4 221E 3C6 3B5 2229
  2261 B1 2265 2264 2320 2321 F7 2248 B0 2219 B7 221A 207F B2 25A0 A0 ;
: PLAIN-LETTERS ( -- a ) \ C0 to 17F without their accents
  S" AAAAAAACEEEEIIIIDNOOOOOxOUUUUYTsaaaaaaaceeeeiiiidnooooo/ouuuuytyAaAaAaCcCcCcCcDdDdEeEeEeEeEeGgGgGgGgHhHhIiIiIiIiIiIiJjKkkLlLlLlLlLlNnNnNnnNnOoOoOoOoRrRrRrSsSsSsSsTtTtTtUuUuUuUuUuUuWwYyYZzZzZzs" DROP ;
: FROM-PC  ( c -- unicode ) DUP 7F > IF 80 - 2* PC-LETTERS + W@ ELSE DUP 7 = IF DROP 2A THEN THEN ;
CREATE SIGNS                       \ a few more, 2 bytes each: ticks, crosses, stars, hearts, triangles, dots
OLD: 2713 FB 2714 FB 2715 78 2716 78 2717 78 2718 78 2605 2A 2606 2A 2764 3 2665 3 2666 4 2663 5 2660 6 25B6 10 25BA 10 25C0 11 25B2 1E 25BC 1F 25CF 7 25CB 9 0 ;
: SIGN-OF  ( unicode -- c | 0 ) SIGNS BEGIN 2DUP W@ = IF NIP 2 + W@ EXIT THEN 4 + DUP W@ 0= UNTIL 2DROP 0 ;
: TO-PC    ( unicode -- c ) \ 0: it shows nothing
  DUP 80 < IF EXIT THEN
  80 FOR DUP R@ 1- 2* PC-LETTERS + W@ = IF DROP R> 7F + EXIT THEN NEXT
  DUP C0 180 WITHIN IF C0 - PLAIN-LETTERS + C@ EXIT THEN
  DUP AD = OVER 200B 2010 WITHIN OR OVER FEFF = OR IF DROP 0 EXIT THEN
  DUP 2010 2016 WITHIN OVER 2212 = OR IF DROP 2D EXIT THEN
  DUP 2018 201C WITHIN OVER 2032 = OR IF DROP 27 EXIT THEN
  DUP 201C 2020 WITHIN OVER 2033 = OR IF DROP 22 EXIT THEN
  DUP 2022 = IF DROP 7 EXIT THEN
  DUP 2000 200B WITHIN OVER 202F = OR OVER 3000 = OR IF DROP 20 EXIT THEN
  DUP 2190 2194 WITHIN IF 2190 - S" <^>v" DROP + C@ EXIT THEN
  DUP 2660 2765 WITHIN OVER 25A0 2607 WITHIN OR IF SIGN-OF ?DUP 0= IF 3F THEN ELSE DROP 3F THEN ;
: LONGER   ( unicode -- a u | 0 ) \ what takes several letters
  DUP 2026 = IF DROP S" ..." EXIT THEN  DUP A9 = IF DROP S" (c)" EXIT THEN  DUP AE = IF DROP S" (r)" EXIT THEN
  DUP 2122 = IF DROP S" (tm)" EXIT THEN  20AC = IF S" EUR" EXIT THEN  0 ;

\ --- the page as lines of cells, letter and color as on the screen. They lie behind the tree. The links come
\ from the other end of the memory: where each starts and ends, and its node ---
50 CONSTANT WIDE
VARIABLE LINES                     \ the first line
VARIABLE LINE#                     \ the one being filled
VARIABLE COL                       \ the next cell on it
VARIABLE USED                      \ 0: nothing is on it, 1: text, 2: only the mark of a list
VARIABLE AIR                       \ a blank line comes before what comes next
VARIABLE GAPS                      \ blanks before the next word
VARIABLE HARD                      \ they count at the start of a line too
VARIABLE INDENT   VARIABLE TINT   VARIABLE PRE
VARIABLE ITEMS                     \ -1: no list, 0: marks, else number * 2 + 1
CREATE WORD-BUF WIDE 2* ALLOT   VARIABLE WORD#       \ no line ends inside a word
VARIABLE #LINKS   VARIABLE LINKING   VARIABLE LETTERS
: A-LINK   ( i -- a ) 1+ C * WEB-END SWAP - ;
: LINE-AT  ( i -- a ) WIDE 2* * LINES @ + ;
: WIPE     ( i -- ) LINE-AT WIDE FOR 20 OVER C! 1+ 7 OVER C! 1+ NEXT DROP ;
: NEXT-LINE ( -- )
  LINE# @ 3 + LINE-AT #LINKS @ 1+ A-LINK > IF FULL THROW THEN
  1 LINE# +!  LINE# @ WIPE  0 USED !  INDENT @ COL !  0 GAPS ! ;
: CELL!    ( c color -- )
  COL @ WIDE < IF LINE# @ LINE-AT COL @ 2* + SWAP OVER 1+ C! C!  1 COL +! ELSE 2DROP THEN ;
: AIRED    ( -- ) AIR @ IF 0 AIR !  LINE# @ IF GAPS @ NEXT-LINE GAPS ! THEN THEN ;
: SETTLE   ( a -- ) DUP @ DUP 0< IF NEGATE 1- COL @ + LINE# @ WIDE * + SWAP ! ELSE 2DROP THEN ;
: FLUSH    ( -- ) \ the word goes to the line, or the next one
  WORD# @ 0= IF EXIT THEN  AIRED
  USED @ 0= IF INDENT @ COL !  HARD @ 0= IF 0 GAPS ! THEN THEN
  COL @ GAPS @ + WORD# @ + WIDE > COL @ INDENT @ > AND IF NEXT-LINE THEN
  GAPS @ FOR 20 TINT @ CELL! NEXT  0 GAPS !  PRE @ HARD !
  #LINKS @ BEGIN DUP IF 1- DUP A-LINK DUP @ 0< SWAP 4 + @ 0< OR ELSE 0 THEN WHILE  \ now we know where they are
    DUP A-LINK DUP SETTLE 4 + SETTLE REPEAT DROP
  WORD-BUF WORD# @ FOR COUNT >R COUNT R> SWAP CELL! NEXT DROP  0 WORD# !  1 USED ! ;
: GLYPH+   ( c -- )
  WORD# @ WIDE INDENT @ - < 0= IF FLUSH THEN
  WORD# @ 2* WORD-BUF + SWAP OVER C! TINT @ SWAP 1+ C!  1 WORD# +!  1 LETTERS +! ;
: SAYS     ( a u -- ) FOR COUNT DUP 20 = IF DROP FF THEN GLYPH+ NEXT DROP ;       \ FF: a blank that holds together
: PRE-BLANK ( c -- )
  DUP A = IF DROP AIRED NEXT-LINE ELSE
  9 = IF COL @ USED @ 0= IF DROP INDENT @ THEN INDENT @ - GAPS @ + 7 AND 8 SWAP - ELSE 1 THEN GAPS +! THEN ;
: LETTER   ( unicode -- )
  DUP 80 < IF
    DUP 21 < IF FLUSH PRE @ IF PRE-BLANK ELSE DROP USED @ IF GAPS @ 1 MAX GAPS ! THEN THEN ELSE GLYPH+ THEN EXIT THEN
  DUP LONGER ?DUP IF SAYS DROP ELSE TO-PC ?DUP IF GLYPH+ THEN THEN ;
: BREAK    ( -- ) FLUSH USED @ 1 = IF NEXT-LINE THEN  0 GAPS ! ;
: MARGIN   ( -- ) BREAK USED @ 0= IF 1 AIR ! THEN ;
: IN-BY    ( n -- ) INDENT @ + WIDE 2 / MIN INDENT !  USED @ 0= IF INDENT @ COL ! THEN ;
: APART    ( -- ) \ a link right behind another: their page leaves the gap to its style sheet
  WORD# @ IF #LINKS @ ?DUP IF 1- A-LINK 4 + @ WORD# @ NEGATE 1- = IF FLUSH 1 GAPS ! THEN THEN THEN ;
: LINK-ON  ( n -- )
  APART
  #LINKS @ 2 + A-LINK LINE# @ 2 + LINE-AT < IF FULL THROW THEN
  1 #LINKS +!  #LINKS @ 1- A-LINK  WORD# @ NEGATE 1- OVER !  0 OVER 4 + !  8 + !
  1 LINKING !  0 LETTERS !  B TINT ! ;
: LINK-OFF ( -- )
  0 LINKING !  LETTERS @ 0= IF -1 #LINKS +! EXIT THEN
  WORD# @ ?DUP IF NEGATE 1- ELSE LINE# @ WIDE * COL @ + THEN  #LINKS @ 1- A-LINK 4 + ! ;

\ --- tables get columns if no cell has blocks in it and all fit ---
CREATE WIDTHS 80 ALLOT   VARIABLE COLUMN   VARIABLE COLUMNS?   VARIABLE TABLE-LEFT
VARIABLE CELL#   VARIABLE CELL-END
: COUNTED  ( unicode -- ) \ a letter of a cell, for its width
  21 < IF CELL-END @ DUP CELL# @ = AND IF 1 CELL# +! THEN ELSE CELL# @ 1+ DUP CELL# ! CELL-END ! THEN ;
: WIDTH    ( i -- a ) 1F MIN 4 * WIDTHS + ;
: NUMBER-OF ( n name u -- n | -1 ) \ the value of an attribute
  ATTR-OF IF BASE @ >R DECIMAL NUMBER R> BASE ! 0= IF DROP -1 THEN ELSE -1 THEN ;
: SPAN     ( n -- columns ) S" colspan" NUMBER-OF 1 MAX 20 MIN ;
VARIABLE SPANS
: WIDEST   ( -- ) COLUMN @ 0< SPANS @ 1 > OR 0= IF CELL-END @ COLUMN @ WIDTH DUP @ ROT MAX SWAP ! THEN ;
: BLOCK?   ( n -- f ) TAG-OF IN{ address article aside blockquote body center dd details dialog dir div dl dt fieldset figcaption
  figure footer form h1 h2 h3 h4 h5 h6 header hgroup hr li listing main menu nav ol optgroup p plaintext pre search section
  summary table tr caption ul xmp } ;
: MEASURE  ( n -- f ) \ can it have columns?
  20 FOR 0 R@ 1- WIDTH ! NEXT  -1 COLUMN !
  DUP NEXT-OF SWAP 1+ BEGIN 2DUP > WHILE
    DUP TAG-OF
    DUP T #text = IF OVER ['] COUNTED FOR-TEXT THEN
    DUP T tr = IF WIDEST -1 COLUMN ! 0 CELL# ! 0 CELL-END ! ELSE
      DUP IN{ td th } IF WIDEST 0 CELL# ! 0 CELL-END !  OVER SPAN DUP SPANS ! COLUMN +!  COLUMN @ 1F > IF 2DROP DROP 0 EXIT THEN ELSE
      DUP T br = IF 2DROP DROP 0 EXIT THEN
      OVER BLOCK? OVER T caption = 0= AND IF 2DROP DROP 0 EXIT THEN THEN THEN
    T caption = OVER UNSEEN? OR IF NEXT-OF ELSE 1+ THEN
  REPEAT 2DROP WIDEST
  0 20 FOR R@ 1- WIDTH @ ?DUP IF + 2 + THEN NEXT  WIDE INDENT @ - 3 + < ;
: TO-COLUMN ( n -- ) \ a cell starts
  FLUSH  COLUMNS? @ IF
    TABLE-LEFT @ COLUMN @ FOR R@ 1- WIDTH @ ?DUP IF + 2 + THEN NEXT
    USED @ IF COL @ - 1 MAX ELSE INDENT @ - THEN GAPS !  1 HARD !  SPAN COLUMN +!
  ELSE DROP USED @ IF 2 GAPS ! THEN THEN ;

\ --- what each tag does ---
: .ATTR-AS ( n name u -- f ) ATTR-OF DUP IF DROP DUP >R 2 ['] LETTER DECODED R> THEN ;
: ALT      ( n -- ) \ a picture
  DUP S" alt" ATTR-OF IF NIP IF S" [" SAYS S" alt" .ATTR-AS DROP S" ]" SAYS ELSE DROP THEN EXIT THEN
  S" src" ATTR-OF 0= IF EXIT THEN                \ without words: the name of the file
  2DUP BEGIN DUP WHILE OVER C@ 2F = >R STEP R> IF 2SWAP 2DROP 2DUP THEN REPEAT 2DROP
  20 MIN  S" [" SAYS 2 ['] LETTER DECODED S" ]" SAYS ;
: TYPE?    ( n a u -- f ) \ of an <input>
  >R >R S" type" ATTR-OF IF R> R> ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ELSE R> R> 2DROP 0 THEN ;
: INPUT    ( n -- )
  DUP S" hidden" TYPE? IF DROP EXIT THEN
  DUP S" checkbox" TYPE? IF S" checked" ATTR-OF IF 2DROP S" [x]" ELSE S" [ ]" THEN SAYS EXIT THEN
  DUP S" radio" TYPE? IF S" checked" ATTR-OF IF 2DROP S" (o)" ELSE S" ( )" THEN SAYS EXIT THEN
  S" [" SAYS DUP S" value" .ATTR-AS 0= IF DUP S" placeholder" .ATTR-AS 0= IF
    S" submit" TYPE? IF S" Submit" ELSE S" ______" THEN SAYS ELSE DROP THEN ELSE DROP THEN S" ]" SAYS ;
: ITEM     ( n -- ) \ its mark goes before the text
  FLUSH USED @ IF NEXT-LINE THEN AIRED
  S" value" NUMBER-OF DUP 0 > ITEMS @ 0 > AND IF 2* 1+ ITEMS ! ELSE DROP THEN
  ITEMS @ 0 > IF
    ITEMS @ 1 RSHIFT  INDENT @ 2 - COL !                       ( n ) \ its digits from the right
    2E 7 CELL!  BEGIN A U/MOD SWAP 30 + COL @ 2 - 0 MAX COL ! 7 CELL! DUP 0= COL @ 2 < OR UNTIL DROP
  ELSE INDENT @ 2 - 0 MAX COL !  7 7 CELL! THEN  INDENT @ COL !  2 USED ! ;
: CHOICE   ( n -- ) \ a <select>: the chosen option, or the first
  0 SWAP DUP NEXT-OF SWAP BEGIN 1+ 2DUP > WHILE              ( option end n )
    DUP TAG-OF T option = IF DUP S" selected" ATTR-OF IF 2DROP ROT DROP DUP ROT ROT ELSE
      ROT ?DUP 0= IF DUP THEN ROT ROT THEN THEN REPEAT 2DROP
  S" [" SAYS ?DUP IF DUP NEXT-OF SWAP BEGIN 1+ 2DUP > WHILE
    DUP TAG-OF T #text = IF DUP ['] LETTER FOR-TEXT THEN REPEAT 2DROP THEN S" ]" SAYS ;
: MARGINS? ( tag -- f ) IN{ p h1 h2 h3 h4 h5 h6 blockquote pre listing table dl figure xmp plaintext hr } ;
: LIST?    ( tag -- f ) IN{ ul ol menu dir } ;
: SPACED   ( tag n -- ) \ before and after a block
  BLOCK? 0= IF DROP EXIT THEN
  DUP MARGINS? SWAP LIST? ITEMS @ 0< AND OR IF MARGIN ELSE BREAK THEN ;
: STARTED  ( n tag -- )
  2DUP SWAP SPACED
  DUP T a = IF DROP DUP S" href" ATTR-OF IF 2DROP LINK-ON ELSE DROP THEN EXIT THEN
  DUP IN{ h1 } IF E TINT ! THEN
  DUP IN{ h2 h3 h4 h5 h6 b strong th dt } IF F TINT ! THEN
  LINKING @ 0= IF DUP IN{ i em } IF A TINT ! THEN  DUP IN{ code tt pre listing xmp } IF 3 TINT ! THEN THEN
  DUP IN{ pre listing xmp plaintext textarea } IF 1 PRE ! 1 HARD ! THEN
  DUP IN{ blockquote dd } IF 4 IN-BY THEN
  DUP LIST? IF 4 IN-BY 0 ITEMS !  DUP T ol = IF
    1 IN-BY  OVER S" start" NUMBER-OF DUP 0< IF DROP 1 THEN 2* 1+ ITEMS ! THEN THEN
  DUP T li = IF OVER ITEM THEN
  DUP T table = IF OVER MEASURE COLUMNS? ! INDENT @ TABLE-LEFT ! THEN
  DUP T tr = IF 0 COLUMN ! THEN
  DUP IN{ td th } IF OVER TO-COLUMN THEN
  IN{ button textarea } IF S" [" SAYS THEN DROP ;
: ENDED    ( n tag -- )
  DUP T a = LINKING @ AND IF LINK-OFF THEN
  DUP IN{ button textarea } IF S" ]" SAYS THEN
  DUP T table = IF 0 COLUMNS? ! THEN
  DUP T li = IF FLUSH USED @ IF NEXT-LINE THEN ITEMS @ 0 > IF 2 ITEMS +! THEN THEN
  SWAP SPACED ;
4 PAGE-ROOM TARGET   VARIABLE TARGET-LINE           \ the node of the #part of an address, and its line
TARGET KEEP
: ALONE    ( n tag -- f ) \ tags that are all there is
  DUP T br = IF DROP DROP FLUSH AIRED NEXT-LINE -1 EXIT THEN
  DUP T img = IF DROP ALT -1 EXIT THEN
  DUP T input = IF DROP INPUT -1 EXIT THEN
  DUP T select = IF DROP CHOICE -1 EXIT THEN
  DUP T hr = IF DROP DROP BREAK AIRED WIDE INDENT @ - FOR C4 8 CELL! NEXT 1 USED ! BREAK -1 EXIT THEN
  DUP IN{ frame iframe } IF DROP TINT @ SWAP DUP S" src" ATTR-OF IF
    2DROP BREAK DUP LINK-ON S" [frame " SAYS DUP S" name" .ATTR-AS DROP S" ]" SAYS LINK-OFF BREAK THEN DROP TINT ! -1 EXIT THEN
  NIP IN{ #comment #doctype head script style template noframes noembed svg } ;
: FLOWN    ( n -- ) \ this node and all in it
  DUP TARGET @ = IF FLUSH LINE# @ TARGET-LINE ! THEN
  DUP TAG-OF DUP T #text = IF DROP ['] LETTER FOR-TEXT EXIT THEN
  2DUP ALONE IF 2DROP EXIT THEN
  TINT @ >R INDENT @ >R PRE @ >R ITEMS @ >R
  2DUP STARTED
  OVER DUP NEXT-OF SWAP 1+ BEGIN 2DUP > WHILE DUP RECURSE NEXT-OF REPEAT 2DROP
  OVER BLOCK? IF FLUSH THEN  R> ITEMS ! R> PRE ! R> INDENT ! R> TINT !  ENDED ;
: RENDER-PAGE ( -- ) \ the tree we have, as lines, where the boxes of layout.fth would be
  GIVE-WAY  0 PAINT-END !  TREE-END LINES !  0 LINE# !  0 WIPE  0 #LINKS !  0 LINKING !  0 TARGET-LINE !  0 CELL# !
  0 COL ! 0 USED ! 0 AIR ! 0 GAPS ! 0 HARD ! 0 INDENT ! 0 PRE ! 0 WORD# ! 0 COLUMNS? !  -1 ITEMS !  7 TINT !
  0 ['] FLOWN CATCH DUP FULL = IF 2DROP ELSE THROW THEN
  LINKING @ IF LINK-OFF THEN  ['] BREAK CATCH DROP  USED @ 0= LINE# @ AND IF -1 LINE# +! THEN ;

NATIVE-OFF                         \ from here on small counts more than fast
\ --- pages, one after the other: each has a record and its text; the tree and the lines are there only for
\ the last. Record: the page before, top line, link, text and length, is it plain, address's length, address ---
CREATE NO-PAGE 20 ALLOT            \ for a tree that PARSE made
4 PAGE-ROOM THE-PAGE   NO-PAGE THE-PAGE !
VARIABLE 'GET   0 'GET !
VARIABLE NOTE   VARIABLE NOTE#   0 NOTE# !                \ what went wrong
: CANNOT   ( a u -- ) NOTE# ! NOTE ! CANNOT-GO THROW ;
: PAGE'S   ( i -- a ) 4 * THE-PAGE @ + ;
: TOP-LINE ( -- a ) 1 PAGE'S ;
: THE-LINK ( -- a ) 2 PAGE'S ;
: PAGE-ADDRESS ( -- a u ) THE-PAGE @ NO-PAGE = IF S" http://here/" ELSE 7 PAGE'S 6 PAGE'S @ THEN ;
WEB-END 2000 + CONSTANT NEW-ADDRESS   \ these buffers lie behind the pages, not in the dictionary
 VARIABLE NEW-ADDRESS#
: ADDRESS! ( url u -- ) URL-ROOM MIN DUP NEW-ADDRESS# ! NEW-ADDRESS SWAP BYTES> ;   \ 'GET may change it
NEW-ADDRESS URL-ROOM + CONSTANT HREF   VARIABLE HREF#
: +HREF    ( c -- ) HREF# @ URL-ROOM < IF HREF HREF# @ + C! 1 HREF# +! ELSE DROP THEN ;
: +HREFS   ( unicode -- ) ['] +HREF UTF, ;
: TO-HREF  ( a u -- a u ) 0 HREF# ! 2 ['] +HREFS DECODED HREF HREF# @ ;
HREF URL-ROOM + CONSTANT BASE-1   WEB-END CONSTANT BASE-2       \ one for each of two pages
4 PAGE-ROOM BASE-AT   BASE-1 BASE-AT !   4 PAGE-ROOM BASE-URL#
: BASE-URL ( -- a ) BASE-AT @ ;
: BASED    ( url u -- ) DUP IF URL-ROOM MIN DUP BASE-URL# ! BASE-URL SWAP BYTES> ELSE 2DROP THEN ;
: FIRST-OF ( tag -- n | 0 ) 0 BEGIN 1+ DUP #NODES @ < WHILE 2DUP TAG-OF = IF NIP EXIT THEN REPEAT 2DROP 0 ;
: FIND-BASE ( -- ) \ what links start from: the page, or what its <base> says
  PAGE-ADDRESS BASED  T base FIRST-OF ?DUP IF S" href" ATTR-OF IF TO-HREF PAGE-ADDRESS 2SWAP URL-JOIN BASED THEN THEN ;
: LINK-URL ( i -- url u | 0 0 )
  A-LINK 8 + @ DUP S" href" ATTR-OF 0= IF DUP S" src" ATTR-OF DROP THEN ROT DROP TO-HREF
  BASE-URL BASE-URL# @ 2SWAP URL-JOIN ;
: SITE?    ( a u -- f ) URL-HOST ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: HERE-URL? ( -- f ) S" here" SITE? ;
: PLAIN%   ( a u -- a u ) \ %20 is a blank again
  0 HREF# !  OVER + SWAP BEGIN 2DUP > WHILE OVER %CHAR +HREF REPEAT 2DROP HREF HREF# @ ;
: A-FILE?  ( a u -- f ) CWD @ WD ! ['] FOUND CATCH IF 2DROP 0 THEN 0= 0= ;
: NO-BLANKS ( a u -- a u ) \ at either end
  BEGIN DUP IF OVER C@ 21 < ELSE 0 THEN WHILE STEP REPEAT
  BEGIN DUP IF 2DUP + 1- C@ 21 < ELSE 0 THEN WHILE 1- REPEAT ;
: NO-STOP  ( a u -- a u ) \ none after the name of a host
  DUP 3 > IF 2DUP + 1- C@ 2E = IF
    2DUP WEB? >R OVER R> + >R 2DUP + R> OVER S" /" TO-ANY = IF 1- THEN THEN THEN ;
: COLON    ( a -- ) DUP S" ;//" SAME? IF 3A SWAP C! ELSE DROP THEN ;
: COLONS   ( a u -- a u ) \ https;// is what a keyboard makes of it if Shift was forgotten
  DUP 8 > IF OVER S" http" SAME? IF OVER 4 + COLON OVER 5 + COLON THEN THEN ;
VARIABLE GUESSED                   \ 0, or the length of the address if https:// was our idea
: ADDRESS  ( a u -- url u | 0 0 ) \ as typed: http://.., a file, or else the name of a host
  GIVE-WAY  0 GUESSED !  NO-BLANKS COLONS NO-STOP  2DUP WEB? IF URL-PARSE EXIT THEN
  DUP IF OVER C@ 2F = ELSE 0 THEN IF S" http://disk/" ELSE
    2DUP OVER + S" /?#" TO-ANY >R OVER R> OVER - A-FILE? 'GET @ 0= OR IF S" http://here/" ELSE
      0 HREF# !  S" https://" FOR COUNT +HREF NEXT DROP  FOR COUNT +HREF NEXT DROP  HREF HREF# @ URL-PARSE DUP GUESSED ! EXIT THEN THEN
  2SWAP URL-JOIN ;

VARIABLE TEXT-TO   0 TEXT-TO !     \ 0, or a place in ASIDE: what we get goes there first, and the page we have stays whole
: NEW-TEXT ( -- a ) TEXT-TO @ ?DUP 0= IF WEB> @ URL-ROOM + 20 + THEN ;              \ where the next page goes
: WEB-ROOM ( -- a size ) NEW-TEXT 400000 ;                \ the same for words in 'GET
: HTML-TEXT? ( a u -- f ) OVER + SWAP BEGIN 2DUP > WHILE COUNT DUP WHITE? 0= IF 3C = NIP NIP EXIT THEN DROP REPEAT 2DROP 0 ;
: A-FILE   ( -- a u ) \ of the address that is taken apart
  U-PATH @ U-QUERY @ OVER - HERE-URL? IF STEP THEN PLAIN%
  PARENT LOOKUP DUP B + C@ 10 AND IF S" a directory" CANNOT THEN
  BUF> @ >R  NEW-TEXT BUF> !  ['] FETCH CATCH  R> BUF> !  THROW  2DUP HTML-TEXT? 0= PLAIN ! ;
\ Into the home's network (a router, a printer) only by an address the user typed, and from a page of the home that came
\ so: never because a page of the web sends us there by link, script, redirect or what a name server answers. ownnet.fth
\ judges each redirect and answer, if it is there, and says if we went in; without it only the address itself is looked at
VARIABLE HOME-OK   0 HOME-OK !            \ the page at hand is of the home, and the user typed the way there
CREATE TYPED-URL URL-ROOM ALLOT   VARIABLE TYPED#   0 TYPED# !     \ what the user typed, while it is opened
: NOT-OURS ( -- f ) 0 ;   : ANY-WAY ( url u xt home? -- a u ) DROP EXECUTE ;
VARIABLE 'OWN-NET?   ' NOT-OURS 'OWN-NET? !   VARIABLE 'GUARDED   ' ANY-WAY 'GUARDED !   VARIABLE 'WENT   HERE 'WENT ! 0 ,
VARIABLE NO-TASKS   1 NO-TASKS !   VARIABLE 'RUNNING   ' NO-TASKS 'RUNNING !     \ in a box there are none
: FIND-GUARDS ( -- ) S" OWN-NET?" FIND ?DUP IF 4 + @ 'OWN-NET? ! THEN  S" GUARDED-OUT" FIND ?DUP IF 4 + @ 'GUARDED ! THEN
  S" WENT-HOME" FIND ?DUP IF 4 + @ EXECUTE 'WENT ! THEN  S" RUNNING" FIND ?DUP IF 4 + @ 'RUNNING ! THEN ;   FIND-GUARDS
: WAS-TYPED?   ( url u -- f ) DUP TYPED# @ = IF TYPED-URL SWAP SAME? ELSE 2DROP 0 THEN ;
: KEEP-TYPED   ( url u -- url u ) 2DUP URL-ROOM MIN DUP TYPED# ! TYPED-URL SWAP BYTES> ;
: OF-HOME? ( typed? -- f ) HOME-OK @ OR ;     \ may what we fetch now lead into the home?
: WHAT-IS-AT ( url u -- a u ) \ fetches it, and says in PLAIN what it is. No page changes
  0 PLAIN !  2DUP WAS-TYPED? >R  URL-PARSE  DUP 0= IF S" a bad address" CANNOT THEN
  HERE-URL? S" disk" SITE? OR IF R> DROP 2DROP A-FILE ELSE
    URL-WEB? 0= IF S" not a page" CANNOT THEN  R> OF-HOME?
    DUP 0= 'OWN-NET? @ EXECUTE AND IF S" into the home only by an address the user types" CANNOT THEN
    >R 'GET @ DUP 0= IF S" no network" CANNOT THEN R> 'GUARDED @ EXECUTE THEN
  DUP 0= IF NOTE# @ 0= IF S" nothing there" ELSE NOTE @ NOTE# @ THEN CANNOT THEN  400000 MIN ;
VARIABLE AS-LINES   -1 AS-LINES !  \ 0: whoever shows the page has no use for the lines
VARIABLE 'BESIDE                   \ ( bytes -- ) a text so long is there: now the page at hand is over, or it stays and the new one goes behind it
: MAKE-WAY ( -- ) HANDLES @ ?DUP IF WEB> !  0 HANDLES ! THEN  WEB-END WEB> @ - 800000 < IF WEB-AT WEB> !  NO-PAGE THE-PAGE ! THEN ;     \ the older pages have to go
: NOT-BESIDE ( bytes -- ) DROP 0 PAINT-END ! MAKE-WAY ;   ' NOT-BESIDE 'BESIDE !
: LOAD-PAGE ( -- )
  GIVE-WAY  TEXT-TO @ 0= IF 0 PAINT-END ! THEN  NEW-ADDRESS NEW-ADDRESS# @ WHAT-IS-AT
  TEXT-TO @ IF 0 TEXT-TO !  DUP 'BESIDE @ EXECUTE THEN
  OVER NEW-TEXT = 0= IF 2DUP NEW-TEXT SWAP BYTES> THEN NIP             ( u )
  THE-PAGE @ DUP NO-PAGE = IF DROP 0 THEN  WEB> @ DUP THE-PAGE ! !
  0 TOP-LINE !  -1 THE-LINK !  NEW-TEXT 3 PAGE'S !  4 PAGE'S !  PLAIN @ 5 PAGE'S !
  NEW-ADDRESS NEW-ADDRESS# @ DUP 6 PAGE'S ! 7 PAGE'S SWAP BYTES> ;
VARIABLE 'NAV-LOAD  ' LOAD-PAGE 'NAV-LOAD !
: HOME-LOAD ( -- ) \ LOAD-PAGE, for a page: did it come from the home?
  0 'WENT @ !  'NAV-LOAD @ EXECUTE  'WENT @ @ 'RUNNING @ EXECUTE @ = HOME-OK ! ;
CREATE AIMED 100 ALLOT   VARIABLE AIMED#       \ in PAUSE the painter needs HREF for the addresses of pictures
: CALLED?  ( n name u -- f ) ATTR-OF IF DUP AIMED# @ = IF AIMED SWAP SAME? ELSE 2DROP 0 THEN ELSE 0 THEN ;
: AIM-AT   ( a u -- ) \ at the node with this id or name; 0 if none has
  0 TARGET !  PLAIN% 100 MIN DUP AIMED# !  DUP 0= IF 2DROP EXIT THEN  AIMED SWAP BYTES>
  #NODES @ 1- 0 MAX FOR BREATH  R@ S" id" CALLED?  R@ TAG-OF T a = IF R@ S" name" CALLED? OR THEN IF R@ TARGET ! THEN NEXT ;
: SHOW-PAGE ( -- ) \ its tree and lines, once more
  3 PAGE'S @ 4 PAGE'S @ 2DUP + FREE-FROM  5 PAGE'S @ PLAIN !  PARSE  0 PLAIN !
  FIND-BASE  PAGE-ADDRESS URL-PARSE 2DROP URL-HASH AIM-AT  AS-LINES @ IF RENDER-PAGE ELSE 0 TARGET-LINE ! THEN ;
: OPEN-URL ( url u -- f ) \ did it work?
  GIVE-WAY  ADDRESS!  0 NOTE# !  ASIDE DUP TEXT-TO !  ?DUP IF PAINT-END ! ELSE MAKE-WAY THEN
  ['] HOME-LOAD CATCH ?DUP IF
    CANNOT-GO = 0= IF S" it cannot be read" NOTE# ! NOTE ! THEN
    TEXT-TO @ IF 0 TEXT-TO !  WEB-END PAINT-END !  0 EXIT THEN             \ the page we had is as it was
    THE-PAGE @ NO-PAGE = IF 0 0 PARSE RENDER-PAGE ELSE SHOW-PAGE THEN 0 EXIT THEN
  SHOW-PAGE TARGET-LINE @ TOP-LINE ! -1 ;
: NOTE-IS?  ( a u -- f ) DUP NOTE# @ = IF NOTE @ SWAP SAME? ELSE 2DROP 0 THEN ;
: NOBODY?  ( -- f ) \ https failed before any certificate came, and nothing has led elsewhere
  NEW-ADDRESS# @ GUESSED @ =  S" no connection" NOTE-IS? S" https: not yet" NOTE-IS? OR AND ;
: (OPEN-TYPED) ( a u -- f ) \ a name alone means https, and plain http only if nobody answers there
  ADDRESS KEEP-TYPED OPEN-URL DUP 0= GUESSED @ 0= 0= AND IF NOBODY? IF DROP
    S" http://" NEW-ADDRESS 1+ SWAP BYTES>  NEW-ADDRESS 1+ NEW-ADDRESS# @ 1- KEEP-TYPED OPEN-URL THEN THEN ;
: OPEN-TYPED ( a u -- f ) \ what the user typed may lead into the home, and so may the pages of the home behind it
  ['] (OPEN-TYPED) CATCH  0 TYPED# !  THROW ;
: TO-LINK  ( i -- f ) \ follow it
  GIVE-WAY  LINK-URL DUP 0= IF 2DROP 0 NEW-ADDRESS# ! S" a bad address" NOTE# ! NOTE ! 0 EXIT THEN
  U-HASH @ U-END @ < IF                                                 \ a place on this page?
    URL-BUF U-HASH @ OVER -  PAGE-ADDRESS OVER + S" #" TO-ANY PAGE-ADDRESS DROP SWAP OVER -  ( a u b u )
    ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF 2DROP URL-HASH AIM-AT RENDER-PAGE TARGET-LINE @ TOP-LINE ! -1 EXIT THEN THEN
  OPEN-URL ;
: BACK-PAGE ( -- ) THE-PAGE @ NO-PAGE = 0= IF THE-PAGE @ @ ?DUP IF THE-PAGE ! SHOW-PAGE THEN THEN ;
: HAVE-PAGE ( -- ) \ is the tree that of the page? Else PARSE was used at the prompt
  3 PAGE'S @ 4 PAGE'S @ + TXT-END @ = HANDLES @ OR 0= IF NO-PAGE THE-PAGE ! 0 TOP-LINE ! -1 THE-LINK ! 0 TARGET ! FIND-BASE THEN ;

\ --- at the prompt ---
: .CELLS   ( line link -- link' ) \ link: the next one that starts
  SWAP DUP LINE-AT SWAP WIDE *                                          ( link a pos )
  WIDE BEGIN DUP IF >R OVER R@ 1- 2* + C@ R> SWAP DUP 20 = SWAP FF = OR ELSE 0 THEN WHILE 1- REPEAT
  FOR ROT BEGIN DUP #LINKS @ < IF 2DUP A-LINK @ = ELSE 0 THEN WHILE DUP 1+ 5B EMIT 0 U.R 5D EMIT 1+ REPEAT
    ROT ROT  SWAP COUNT FROM-PC DUP A0 = IF DROP 20 THEN EMIT-UTF 1+ SWAP 1+ NEXT 2DROP ;
: .PAGE    ( -- ) \ all of it, with [n] before each link
  BASE @ DECIMAL  0 0 BEGIN DUP LINE# @ > 0= WHILE DUP ROT .CELLS SWAP CR 1+ REPEAT 2DROP  BASE ! ;
: .NOTE    ( f -- ) 0= IF NOTE @ NOTE# @ TYPE CR THEN ;
: OPEN-PAGE ( a u -- ) OPEN-TYPED .NOTE ;
: VISIT    ( n -- ) \ follow the link with this number
  DUP 1- #LINKS @ U< IF 1- TO-LINK .NOTE ELSE DROP THEN ;
: .LINKS   ( -- ) #LINKS @ FOR #LINKS @ R@ - DUP 1+ . LINK-URL TYPE CR NEXT ;

\ --- on the screen ---
18 CONSTANT TALL-PAGE              \ lines of the page; below them one that tells where we are
: COPY-LINE ( from to -- ) WIDE 2 / FOR OVER @ OVER ! 4 + SWAP 4 + SWAP NEXT 2DROP ;
: SCROLL-BY ( n -- ) TOP-LINE @ + LINE# @ TALL-PAGE - 1+ MIN 0 MAX TOP-LINE ! ;
: LINK-LINE ( i -- line ) A-LINK @ WIDE / ;
: ON-PAGE? ( line -- f ) TOP-LINE @ DUP TALL-PAGE + WITHIN ;
: MARK-LINK ( i -- ) \ where it is on the screen
  A-LINK DUP 4 + @ SWAP @ BEGIN 2DUP > WHILE
    DUP WIDE / ON-PAGE? IF DUP TOP-LINE @ WIDE * - 2* VGA + 1+ DUP C@ 7 = IF DROP ELSE 70 SWAP C! THEN THEN 1+ REPEAT 2DROP ;
VARIABLE ROOM-LEFT
: PUT-SOME ( c -- ) TO-PC ?DUP IF ROOM-LEFT @ IF -1 ROOM-LEFT +! 20 MAX PUT ELSE DROP THEN THEN ;
: BOTTOM   ( -- ) 30 ATTR !  780 WIDE BLANKS 781 POS ! 48 ROOM-LEFT ! ;
: PUTS     ( a u -- ) 1 ['] PUT-SOME DECODED ;
: TITLE    ( -- ) \ or the address, if it has none
  T title FIRST-OF DUP IF DUP NEXT-OF SWAP BEGIN 1+ 2DUP > WHILE
    DUP TAG-OF T #text = IF DUP ['] PUT-SOME FOR-TEXT THEN REPEAT 2DROP ELSE DROP PAGE-ADDRESS PUTS THEN ;
: PUT-NOTE ( -- ) \ what went wrong, and where: so a slip in typing is seen
  NOTE @ NOTE# @ PUTS  NEW-ADDRESS# @ IF S" : " PUTS NEW-ADDRESS NEW-ADDRESS# @ PUTS THEN ;
: DRAW-PAGE ( -- )
  TALL-PAGE FOR TALL-PAGE R@ -  DUP TOP-LINE @ + DUP LINE# @ > IF DROP DUP WIDE * WIDE 7 ATTR ! BLANKS DROP ELSE
    LINE-AT SWAP WIDE * 2* VGA + COPY-LINE THEN NEXT
  THE-LINK @ 0< 0= IF THE-LINK @ MARK-LINK THEN
  BOTTOM  NOTE# @ IF PUT-NOTE ELSE THE-LINK @ 0< IF TITLE ELSE THE-LINK @ LINK-URL PUTS THEN THEN
  7CB POS !  TOP-LINE @ TALL-PAGE + 64 * LINE# @ 1+ / 64 MIN
  DUP 63 > IF 31 ELSE 20 THEN PUT  A U/MOD A MOD 30 + PUT 30 + PUT  25 PUT  7D0 POS ! ;
: STEP-LINK ( 1 | -1 -- ) \ from the one we are on, if we see it, else from the edge of the screen
  #LINKS @ 0= IF DROP EXIT THEN
  THE-LINK @ DUP 0< IF DROP 0 ELSE LINK-LINE ON-PAGE? THEN IF THE-LINK @ + ELSE
    0 > IF 0 BEGIN DUP #LINKS @ < IF DUP LINK-LINE TOP-LINE @ < ELSE 0 THEN WHILE 1+ REPEAT
    ELSE #LINKS @ 1- BEGIN DUP IF DUP LINK-LINE TOP-LINE @ TALL-PAGE + < 0= ELSE 0 THEN WHILE 1- REPEAT THEN THEN
  0 MAX #LINKS @ 1- MIN DUP THE-LINK !  LINK-LINE DUP ON-PAGE? IF DROP ELSE TOP-LINE @ - C - SCROLL-BY THEN ;
: ESCAPED-KEY ( -- c ) \ arrows and the like come as Esc [ A over the serial line
  14 FOR INKEY DUP 5B = OVER 4F = OR IF DROP R> DROP KEY
    DUP 35 37 WITHIN IF KEY DROP THEN
    DUP 41 = IF DROP C8 THEN DUP 42 = IF DROP D0 THEN DUP 43 = IF DROP CD THEN DUP 44 = IF DROP CB THEN
    DUP 48 = IF DROP C7 THEN DUP 46 = IF DROP CF THEN DUP 35 = IF DROP C9 THEN DUP 36 = IF DROP D1 THEN
    DUP 5A = IF DROP 70 THEN EXIT THEN DROP 1 MS NEXT 1B ;
: A-KEY    ( -- c ) BEGIN INKEY ?DUP UNTIL DUP 1B = IF DROP ESCAPED-KEY THEN ;
CREATE TYPED-ADDRESS 100 ALLOT
: WAITING  ( -- ) BOTTOM S" ..." PUTS 7D0 POS ! ;
: ASK-ADDRESS ( -- )
  BOTTOM S" Address: " PUTS  TYPED-ADDRESS 100 ['] ACCEPT CATCH IF 2DROP 0 THEN
  ?DUP IF WAITING TYPED-ADDRESS SWAP OPEN-TYPED DROP THEN ;
: BY-KEY   ( c -- leave? )
  0 NOTE# !
  DUP C8 = OVER 6B = OR IF -1 SCROLL-BY THEN       DUP D0 = OVER 6A = OR IF 1 SCROLL-BY THEN
  DUP C9 = OVER 62 = OR IF -17 SCROLL-BY THEN      DUP D1 = OVER 20 = OR IF 17 SCROLL-BY THEN
  DUP C7 = IF -1000000 SCROLL-BY THEN              DUP CF = IF 1000000 SCROLL-BY THEN
  DUP 9 = OVER 6E = OR IF 1 STEP-LINK THEN         DUP 70 = IF -1 STEP-LINK THEN
  DUP D = OVER A = OR OVER CD = OR IF THE-LINK @ 0< 0= IF THE-LINK @ WAITING TO-LINK DROP THEN THEN
  DUP 8 = OVER 7F = OR OVER CB = OR IF BACK-PAGE THEN
  DUP 67 = IF ASK-ADDRESS THEN
  DUP 1B = OVER 71 = OR OVER C4 = OR SWAP F = OR ;
: PAGES-LOOP ( -- ) 0 F CRTC 8 E CRTC BEGIN DRAW-PAGE A-KEY BY-KEY UNTIL ;
: BROWSE-TEXT ( -- )
  HAVE-PAGE RENDER-PAGE  ATTR @ ECHO @  0 ECHO !  ['] PAGES-LOOP CATCH  SWAP ECHO ! SWAP ATTR ! PAGE 0 POS ! THROW ;
: BROWSE   ( a u -- ) OPEN-TYPED DROP BROWSE-TEXT ;
\ http.fth's GET for 'GET; also after it is loaded later
: PLAIN?   ( mime u -- f ) DUP 0= IF NIP EXIT THEN  DUP 15 = IF 2DROP 0 EXIT THEN   \ application/xhtml+xml
  9 = IF S" text/html" SAME? 0= ELSE DROP -1 THEN ;
: NONE-YET ( -- n ) 0 ;
VARIABLE 'CAME   ' NONE-YET 'CAME ! \ ( -- n ) so many bytes have come
: USE-HTTP ( -- ) S" PAGE-URL!" FIND IF S" : NET-GET WEB-ROOM REGION GET PAGE-URL ADDRESS! WHY NOTE# ! NOTE ! MIME PLAIN? PLAIN ! ; ' NET-GET 'GET !  : HAS-COME ROOM-USED @ ; ' HAS-COME 'CAME !" EVALUATE THEN ;
USE-HTTP
DECIMAL
