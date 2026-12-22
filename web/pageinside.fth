\ pageinside.fth: a whole page behind the wall of forth/inside.fth: tree, layout, letters, paint and the JavaScript engine
\ in a box, a copy for each page. Out come pixels, which have no addresses; see ISOLATION.md. ARM64; needs jsinside.fth.
\     PAGE-MOULD ( -- box | 0 )                  once: html .. paint64 and the engine, loaded and opened, from the disk
\     a u which FONT-INSIDE ( -- ok? )          a TrueType font for all pages, as FONT+ of letters.fth
\     PAGE-BOX   ( -- box | 0 )                  a copy of the mould, for one page
\     a u zoom width box SHOW-PAGE ( -- ok? )    the page's HTML: its tree and layout; then PAGE-SIZE ( -- w h )
\     x y w h to line box TILE> ( -- ok? )       that rectangle of the page, painted inside, to us; at most TILE# bytes
\ A box has its dictionary and the engine's code below C00000, the heap of the engine from 740000; so the places of the
\ pages and the letters move up, the vector registers are allowed already, and nobody needs the screen of text.
\ What a box says is copied first, then checked, then used; a box that lies paints wrong pixels, nothing more.
HEX
3A00000 CONSTANT PAGE-END          \ the box's memory. Up to 3200000 the files' own places, then:
3200000 CONSTANT P-SAYS            \ 40 bytes: what we tell a word of the box, and what it answers
3201000 CONSTANT P-TILE   FF000 CONSTANT TILE#    \ pixels
3300000 CONSTANT P-FONT            \ the 8 x 16 letters of the PC, a copy of ours
3400000 CONSTANT P-TEXT   400000 CONSTANT TEXT#   \ the page's text
3800000 CONSTANT P-FONTS  200000 CONSTANT FONTS#  \ TrueType fonts
VARIABLE THE-PAGE-MOULD   0 THE-PAGE-MOULD !
\ What a box is told first. CONSTANT takes the value of a word MOVED-name if there is one. CODE V-ON makes an empty word
: BEFORE ( box -- ) >R
  S" HEX  1800000 CONSTANT MOVED-WEB-AT  27F0000 CONSTANT MOVED-WEB-END  3000000 CONSTANT MOVED-WIDTHS-AT  317F000 CONSTANT MOVED-LETTERS-END  3300000 CONSTANT FONT" R@ GIVE
  S" CREATE NAME' 46 ALLOT  : >NAME' ( a u -- a' u' ) 3F MIN DUP 6 + >R  45564F4D NAME' !  44 NAME' 4 + C!  2D NAME' 5 + C!  NAME' 6 + SWAP MOVE  NAME' R> ;" R@ GIVE
  S" : CONSTANT ( n name -- ) >IN @ >R  PARSE-NAME >NAME' FIND ?DUP IF NIP 4 + @ EXECUTE THEN  R> >IN !  CONSTANT ;" R@ GIVE
  S" : CODE ( name hex ; -- ) >IN @ >R  PARSE-NAME 4 = SWAP @ 4E4F2D56 = AND IF BEGIN >IN @ PARSE-NAME DROP C@ 3B = 0= WHILE DROP REPEAT R> >IN ! ['] : EXECUTE >IN ! EXIT THEN R> >IN ! CODE ;" R@ GIVE
  S" VARIABLE ERRS  0 ERRS !  : LOADS BEGIN S0 SP! 200000 DUP 100000 HEAR ['] EVALUATE CATCH IF 1 ERRS +! THEN AGAIN ;  LOADS" R> GIVE ;
\ Its words for us, before the engine, whose PARSE and COMPILE are others. Each one ends with -1 at 3C of SAYS
: WORDS-IN ( box -- ) >R
  S" : SAID ( i -- n ) 4 * 3200000 + @ ;  : DONE ( -- ) -1 320003C ! ;" R@ GIVE
  S" : FONT-IN ( -- ) 0 SAID 1 SAID 2 SAID FONT+ IF DONE THEN ;" R@ GIVE
  S" : PAGE-IN ( -- ) 3400000 0 SAID PARSE  1 SAID ZOOM !  2 SAID LAYOUT  PAGE-W 3200010 !  PAGE-H 3200014 !  DONE ;" R@ GIVE
  S" : TILE-IN ( -- ) 3201000  2 SAID 4 *  2 SAID 3 SAID 0 SAID 1 SAID PAINT-TO  DONE ;" R> GIVE ;
: PAGE-FROM-DISK ( box -- ) FOR-BOX !
  S" /web/html.fth" FILE>  S" /web/letters.fth" FILE>  S" /web/css.fth" FILE>  S" /web/rules.fth" FILE>  S" /web/classes.fth" FILE>
  S" /web/layout.fth" FILE>  S" /web/grid.fth" FILE>  S" /web/places.fth" FILE>  S" /web/paint.fth" FILE>  S" /web/paint64.fth" FILE> ;
VARIABLE 'PAGE-TEXT   ' PAGE-FROM-DISK 'PAGE-TEXT !     \ ( box -- ) gives it the files of a page
: PAGE-IT ( box -- )
  DUP BEFORE  >R  S" FONT" FIND ?DUP IF 4 + @ EXECUTE P-FONT 1000 R@ >BOX DROP THEN
  R@ 'PAGE-TEXT @ EXECUTE  R@ WORDS-IN  R@ 'ENGINE-TEXT @ EXECUTE
  ['] READY 4 R@ PORT  0 OPENED !  S" HEX 1 INSIDE? !  2710 JS-LIMIT  740000 1000000 JS-OPEN  JCTX @ ERRS @ 0= AND 0 4 ASK DROP" R@ GIVE
  0 4 R> PORT  OPENED @ 0= IF S" a page's files do not load inside" ERROR THEN ;
: PAGE-MOULD ( -- box | 0 )
  THE-PAGE-MOULD @ BOX? IF THE-PAGE-MOULD @ EXIT THEN
  PAGE-END MOULD DUP IF LARGER-INSIDE ELSE NIP THEN  DUP THE-PAGE-MOULD !  DUP 0= IF EXIT THEN
  DUP ['] PAGE-IT CATCH ?DUP IF THE-PAGE-MOULD @ KILL-INSIDE  0 THE-PAGE-MOULD !  THROW THEN ;
: PAGE-BOX ( -- box | 0 ) PAGE-MOULD ?DUP IF COPY-INSIDE ELSE 0 THEN ;
\ --- what we ask, and what comes back: copied, then checked ---
CREATE SAYS 40 ALLOT
: ORDER    ( a u box -- ok? ) DUP >R TELL-INSIDE IF R> AWAIT-INSIDE 1 = ELSE R> DROP 0 THEN ;
: ASKS     ( a u box -- ok? ) \ SAYS goes in, the box does a u, SAYS comes back; ok if it says it is done
  >R  0 SAYS 3C + !  SAYS P-SAYS 40 R@ >BOX IF R@ ORDER ELSE 2DROP 0 THEN
  IF P-SAYS SAYS 40 R@ BOX> ELSE 0 THEN  R> DROP  IF SAYS 3C + @ -1 = ELSE 0 THEN ;
: PAGE-SIZE ( -- w h ) SAYS 10 + @ 0 MAX 4000 MIN  SAYS 14 + @ 0 MAX 100000 MIN ;
VARIABLE FONTS>   0 FONTS> !
: FONT-INSIDE ( a u which -- ok? )
  PAGE-MOULD ?DUP 0= IF 2DROP DROP 0 EXIT THEN >R  SAYS 8 + !  DUP FONTS> @ + FONTS# SWAP U< IF 2DROP R> DROP 0 EXIT THEN
  DUP SAYS 4 + !  FONTS> @ P-FONTS + DUP SAYS !  SWAP DUP 3 + -4 AND FONTS> +!  R@ >BOX 0= IF R> DROP 0 EXIT THEN
  S" FONT-IN" R> ASKS ;
: SHOW-PAGE ( a u zoom width box -- ok? )
  >R  SAYS 8 + !  SAYS 4 + !  TEXT# OVER U< IF 2DROP R> DROP 0 EXIT THEN  DUP SAYS !
  P-TEXT SWAP R@ >BOX 0= IF R> DROP 0 EXIT THEN  S" PAGE-IN" R> ASKS ;
: SANE?    ( w h -- f ) 2DUP * 4 * TILE# 1+ U< >R  1- 3FFF U< SWAP 1- 3FFF U< AND R> AND ;     \ 1 to 4000 each
VARIABLE T-TO   VARIABLE T-LINE   VARIABLE T-BOX   VARIABLE T-ROW   VARIABLE T-H     \ ours: what comes back is not used
: TILE>    ( x y w h to line box -- ok? )
  T-BOX ! T-LINE ! T-TO !  2DUP SANE? 0= IF 2DROP 2DROP 0 EXIT THEN  DUP T-H ! SAYS 0C + !  DUP 4 * T-ROW ! SAYS 8 + !
  SAYS 4 + ! SAYS !  S" TILE-IN" T-BOX @ ASKS 0= IF 0 EXIT THEN
  P-TILE  T-H @ FOR  DUP T-TO @ T-ROW @ T-BOX @ BOX> 0= IF R> 2DROP 0 EXIT THEN  T-ROW @ +  T-LINE @ T-TO +!  NEXT  DROP -1 ;
