\ pageinside.fth: a whole page behind the wall of forth/inside.fth: tree, layout, letters, paint and the JavaScript engine
\ in a box, a copy for each page. Out come pixels, which have no addresses; see ISOLATION.md. ARM64; needs jsinside.fth.
\     PAGE-MOULD ( -- box | 0 )                  once: html .. paint64 and the engine, loaded and opened, from the disk
\     a u which FONT-INSIDE ( -- ok? )          a TrueType font for all pages, as FONT+ of letters.fth
\     PAGE-BOX   ( -- box | 0 )                  a copy of the mould for one page, with a seed of its own for Math.random
\     a u zoom width box SHOW-PAGE ( -- ok? )    the page's HTML: its tree and layout; then PAGE-SIZE ( -- w h )
\     box WAKE-PAGE ( -- ok? )                    the DOM of the page, and its scripts begin; what they print comes out
\     x y what box INPUT> ( -- ok? )             a finger, a key, scrolling, time: the page has its turn; i PAGE-WANTS says what it wants
\     a u box SCRIPT> ( -- ok? )                 runs a script in it; what it prints comes out as the box's, see SAYS
\     x y w h to line box TILE> ( -- ok? )       that rectangle of the page, painted inside, to us; at most TILE# bytes
\ A box has its dictionary and the engine's code below C00000, the heap of the engine from 740000; so the places of the
\ pages and the letters move up, the vector registers are allowed already, and nobody needs the screen of text.
\ What a box says is copied first, then checked, then used; a box that lies paints wrong pixels, nothing more.
HEX
4A00000 CONSTANT PAGE-END          \ the box's memory. The page's text below WEB-AT, the engine below it from 740000; past 4200000:
4200000 CONSTANT P-ASKED            \ 40 bytes: what we tell a word of the box, and what it answers
4201000 CONSTANT P-TILE   FF000 CONSTANT TILE#    \ pixels
4300000 CONSTANT P-FONT            \ the 8 x 16 letters of the PC, a copy of ours
2600000 CONSTANT P-TEXT   200000 CONSTANT TEXT#   \ the page's text: below the tree of change.fth, as D-END wants
4600000 CONSTANT P-SCRIPT          \ a script, as long as a text
4800000 CONSTANT P-FONTS  200000 CONSTANT FONTS#  \ TrueType fonts
VARIABLE THE-PAGE-MOULD   0 THE-PAGE-MOULD !
\ What a box is told first. CONSTANT takes the value of a word MOVED-name if there is one. CODE V-ON makes an empty word
: BEFORE ( box -- ) >R
  S" HEX  2800000 CONSTANT MOVED-WEB-AT  37F0000 CONSTANT MOVED-WEB-END  4000000 CONSTANT MOVED-WIDTHS-AT  417F000 CONSTANT MOVED-LETTERS-END  4300000 CONSTANT FONT" R@ GIVE
  S" CREATE NAME' 46 ALLOT  : >NAME' ( a u -- a' u' ) 3F MIN DUP 6 + >R  45564F4D NAME' !  44 NAME' 4 + C!  2D NAME' 5 + C!  NAME' 6 + SWAP MOVE  NAME' R> ;" R@ GIVE
  S" : CONSTANT ( n name -- ) >IN @ >R  PARSE-NAME >NAME' FIND ?DUP IF NIP 4 + @ EXECUTE THEN  R> >IN !  CONSTANT ;" R@ GIVE
  S" : CODE ( name hex ; -- ) >IN @ >R  PARSE-NAME 4 = SWAP @ 4E4F2D56 = AND IF BEGIN >IN @ PARSE-NAME DROP C@ 3B = 0= WHILE DROP REPEAT R> >IN ! ['] : EXECUTE >IN ! EXIT THEN R> >IN ! CODE ;" R@ GIVE
  S" VARIABLE ERRS  0 ERRS !  : LOADS BEGIN S0 SP! 200000 DUP 100000 HEAR ['] EVALUATE CATCH IF 1 ERRS +! THEN AGAIN ;  LOADS" R> GIVE ;
\ Its words for us, before the engine, whose PARSE and COMPILE are others. Each one ends with -1 at 3C of ASKED: REPLIED, a name the engine does not have
: WORDS-IN ( box -- ) >R
  S" : TOLD ( i -- n ) 4 * 4200000 + @ ;  : REPLIED ( -- ) -1 420003C ! ;" R@ GIVE
  S" : FONT-IN ( -- ) 0 TOLD 1 TOLD 2 TOLD FONT+ IF REPLIED THEN ;" R@ GIVE
  S" : PAGE-IN ( -- ) 2600000 0 TOLD PARSE  1 TOLD ZOOM !  2 TOLD LAYOUT  PAGE-W 4200010 !  PAGE-H 4200014 !  REPLIED ;" R@ GIVE
  S" : TILE-IN ( -- ) D-CHANGED? IF ['] D-UPDATE CATCH DROP THEN  PAGE-W 4200010 !  PAGE-H 4200014 !  4201000  2 TOLD 4 *  2 TOLD 3 TOLD 0 TOLD 1 TOLD PAINT-TO  REPLIED ;" R> GIVE ;
\ url.fth and text.fth read files of our disk, and text.fth can show a page on the screen of text: a box has neither. What
\ url.fth would have of gzip.fth and wpa.fth, as text.fth's BORROWED makes it
: NO-DISK  ( box -- ) >R
  S" HEX : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;  : INCLUDED -1 THROW ;" R@ GIVE
  S" VARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : PARENT -1 THROW ;  : LOOKUP -1 THROW ;  : FETCH -1 THROW ;  : FOUND -1 THROW ;  CREATE VGA FA0 ALLOT  : CRTC 2DROP ;" R@ GIVE
  S" VARIABLE POS  VARIABLE ATTR  : AT 50 * + POS ! ;  : PUT DROP ;  : BLANKS 2DROP ;" R> GIVE ;
: PAGE-FROM-DISK ( box -- ) DUP FOR-BOX !  NO-DISK
  S" /wifi/url.fth" FILE>  S" /web/html.fth" FILE>  S" /web/text.fth" FILE>  S" /web/letters.fth" FILE>  S" /web/css.fth" FILE>  S" /web/rules.fth" FILE>  S" /web/classes.fth" FILE>
  S" /web/layout.fth" FILE>  S" /web/grid.fth" FILE>  S" /web/places.fth" FILE>  S" /web/get.fth" FILE>  S" /web/change.fth" FILE>  S" /web/paint.fth" FILE>  S" /web/paint64.fth" FILE> ;
VARIABLE 'PAGE-TEXT   ' PAGE-FROM-DISK 'PAGE-TEXT !     \ ( box -- ) gives it the files of a page
: DOM-FROM-DISK ( box -- ) FOR-BOX !  S" /web/jsmore.fth" FILE>  S" /web/domjs.fth" FILE>  S" /web/dom.fth" FILE> ;
VARIABLE 'DOM-TEXT   ' DOM-FROM-DISK 'DOM-TEXT !        \ ( box -- ) after the engine: the half of the DOM that knows only the page
\ What domout.fth does for the DOM outside, a box does with what we tell it, and says what it wants: GLASS is the glass as we
\ tell it (width and height in CSS pixels, USUAL, view x and y in pixels of the glass); WANTS what it says, see INPUT>
: GLASS-IN ( box -- ) >R
  S" HEX CREATE GLASS 168 , 200 , 3 , 0 , 0 ,  : GLASS@ ( i -- n ) 4 * GLASS + @ ;  CREATE WANTS 20 ALLOT  : WANT ( n i -- ) 4 * WANTS + ! ;" R@ GIVE
  S" : SMALLER ( n -- v ) N>F ZOOM @ N>F F/ F>V ;  : X-AT 0 I-ARG ZOOM @ * 3 GLASS@ +  1 I-ARG ZOOM @ * 4 GLASS@ +  TO-DATE D-AT NODE>V ;  2 M: at" R@ GIVE
  S" : X-VIEW 0 I-ARG 6 UMIN DUP 3 < IF GLASS@ INT>V EXIT THEN DUP 3 = IF DROP 4 GLASS@ SMALLER EXIT THEN DUP 6 = IF DROP QUIRKS @ 1 = BOOL>V EXIT THEN  TO-DATE 4 = IF PAGE-W ELSE PAGE-H THEN SMALLER ;  1 M: view" R@ GIVE
  S" : LOOK-DOWN-TO ( y -- ) 0 MAX DUP GLASS 10 + !  0 WANT ;" R@ GIVE
  S" : X-SCROLL TO-DATE 0 ARG>JS POPNUM V>F ZOOM @ N>F F* F>V V>INT LOOK-DOWN-TO UNDEF ;  1 M: scroll" R@ GIVE
  S" : X-AIM 0 T-ARG D-BY-ID ?DUP IF TO-DATE D-BOX IF 2DROP NIP ZOOM @ * 40 / LOOK-DOWN-TO ELSE 2DROP 2DROP THEN THEN UNDEF ;  1 M: aim" R@ GIVE
  S" : X-SHOW 1 T-ARG 0 N-ARG 'VALUE! ?DUP IF EXECUTE ELSE DROP 2DROP THEN TOUCHED UNDEF ;  2 M: show" R@ GIVE
  S" : X-FOCUS 0 N0-ARG 'FOCUS! ?DUP IF OVER SWAP EXECUTE THEN  1 F-ARG IF FIELD-NODE ! -1 ELSE DROP 0 FIELD-NODE ! 0 THEN 1 WANT UNDEF ;  3 M: focus" R@ GIVE
  S" : X-ABORT 0 REQ ! UNDEF ;  0 M: abort  : KEY-BACK ( c -- ) 2 WANT ;  ' KEY-BACK 'KEY-LEFT !" R@ GIVE
  S" VARIABLE FRAME-AT  VARIABLE LOOKED-AT-Y  VARIABLE SCROLLED-TO  : SAME! ( n a -- f ) DUP @ >R OVER SWAP ! R> = ;" R@ GIVE
  S" : TURN ( -- ) #WAITS @ IF SAY-ONE THEN  STEP? @ IF 0 STEP? ! 1 TELL THEN  WAKE-AT @ -1 = 0= IF MS-HERE WAKE-AT @ < 0= IF -1 WAKE-AT ! 2 TELL THEN THEN  4 GLASS@ SCROLLED-TO SAME! 0= IF 9 TELL THEN  FRAME? @ FRAME-AT @ 10 SINCE? AND IF TICKS FRAME-AT ! 3 TELL THEN  LOOKS? @ IF EDITS# @ LOOKED-AT-Y SAME! 0= LOOK-DUE @ OR IF 0 LOOK-DUE ! 8 TELL THEN THEN ;" R@ GIVE
  S" : INPUT-IN ( -- ) -1 0 WANT  0 2 WANT  0 TOLD DUP 7 = IF DROP 1 TOLD GLASS 10 + ! ELSE DUP 8 = IF DROP 1 TOLD GLASS ! 2 TOLD GLASS 4 + ! ELSE ?DUP IF 1 TOLD 2 TOLD ROT +WAIT THEN THEN THEN  AWAKE @ IF TURN BEGIN #WAITS @ WHILE TURN REPEAT THEN  EDITS# @ 3 WANT  WAKE-AT @ 4 WANT  GO-HOW @ 5 WANT  REQ @ 6 WANT  FRAME? @ 7 WANT  WANTS 4200010 20 MOVE  REPLIED ;" R> GIVE ;
: PAGE-IT ( box -- )
  DUP BEFORE  >R  S" FONT" FIND ?DUP IF 4 + @ EXECUTE P-FONT 1000 R@ >BOX DROP THEN
  R@ 'PAGE-TEXT @ EXECUTE  R@ WORDS-IN  R@ 'ENGINE-TEXT @ EXECUTE  R@ 'DOM-TEXT @ EXECUTE  R@ GLASS-IN  S" HEX 740000 JS-AT !  1E00000 JS-ROOM !  : SAID-LINE ( a u -- ) TYPE CR ;  ' SAID-LINE 'LOGGED !" R@ GIVE
  S" : WAKE-IN ( -- ) OUTSIDE  RESET-ALL  0 LOG# !  0 AWAKE !  D-ON IF  JS-AT @ JS-ROOM @ NET-ROOM - JS-OPEN  ['] BREATH 'JS-PAUSE !  -1 AWAKE !  SET-PAGE IF 0 TELL ELSE 0 AWAKE ! THEN THEN  AWAKE @ 4200010 !  REPLIED ;" R@ GIVE  S" : SEED-IN ( -- ) 0 TOLD ?DUP IF SEED ! THEN REPLIED ;  : SCRIPT-IN ( -- ) 4600000 0 TOLD ['] JS. CATCH 0= IF REPLIED THEN ;" R@ GIVE
  ['] READY 4 R@ PORT  0 OPENED !  S" HEX 1 INSIDE? !  2710 JS-LIMIT  740000 1A00000 JS-OPEN  JCTX @ ERRS @ 0= AND HERE 740000 U< AND 0 4 ASK DROP" R@ GIVE
  0 4 R> PORT  OPENED @ 0= IF S" a page's files do not load inside" ERROR THEN ;
: PAGE-MOULD ( -- box | 0 )
  THE-PAGE-MOULD @ BOX? IF THE-PAGE-MOULD @ EXIT THEN
  PAGE-END MOULD DUP IF LARGER-INSIDE ELSE NIP THEN  DUP THE-PAGE-MOULD !  DUP 0= IF EXIT THEN
  DUP ['] PAGE-IT CATCH ?DUP IF THE-PAGE-MOULD @ KILL-INSIDE  0 THE-PAGE-MOULD !  THROW THEN ;
\ --- what we ask, and what comes back: copied, then checked ---
CREATE ASKED 40 ALLOT
: ORDER    ( a u box -- ok? ) DUP >R TELL-INSIDE IF R> AWAIT-INSIDE 1 = ELSE R> DROP 0 THEN ;
: ASKS     ( a u box -- ok? ) \ ASKED goes in, the box does a u, ASKED comes back; ok if it says it is done
  >R  0 ASKED 3C + !  ASKED P-ASKED 40 R@ >BOX IF R@ ORDER ELSE 2DROP 0 THEN
  IF P-ASKED ASKED 40 R@ BOX> ELSE 0 THEN  R> DROP  IF ASKED 3C + @ -1 = ELSE 0 THEN ;
VARIABLE PAGE-TIME   3A98 PAGE-TIME !    \ ms a page may take for one thing; the engine stops a script after 10 s itself
VARIABLE PAGE-SAYS   10000 PAGE-SAYS !   \ bytes it may print for one
VARIABLE MIXED   1 MIXED !
: A-SEED   ( -- n ) \ for Math.random of a page: from the hardware if crypto.fth has a word for it, and the clock
  MIXED @ 41C64E6D * TICKS +  S" 'RANDOM" FIND ?DUP IF 4 + @ EXECUTE @ ?DUP IF EXECUTE IF XOR ELSE DROP THEN THEN THEN
  DUP MIXED !  ?DUP 0= IF 1 THEN ;
: PAGE-BOX ( -- box | 0 ) \ a copy of the mould, whose Math.random is not that of the others
  PAGE-MOULD ?DUP 0= IF 0 EXIT THEN COPY-INSIDE ?DUP 0= IF 0 EXIT THEN
  >R  PAGE-TIME @ R@ LIMIT-INSIDE  PAGE-SAYS @ 0 R@ BUDGET-INSIDE  A-SEED ASKED !  S" SEED-IN" R@ ASKS IF R> ELSE R> KILL-INSIDE 0 THEN ;
: PAGE-SIZE ( -- w h ) ASKED 10 + @ 0 MAX 4000 MIN  ASKED 14 + @ 0 MAX 100000 MIN ;
VARIABLE FONTS>   0 FONTS> !
: FONT-INSIDE ( a u which -- ok? )
  PAGE-MOULD ?DUP 0= IF 2DROP DROP 0 EXIT THEN >R  ASKED 8 + !  DUP FONTS> @ + FONTS# SWAP U< IF 2DROP R> DROP 0 EXIT THEN
  DUP ASKED 4 + !  FONTS> @ P-FONTS + DUP ASKED !  SWAP DUP 3 + -4 AND FONTS> +!  R@ >BOX 0= IF R> DROP 0 EXIT THEN
  S" FONT-IN" R> ASKS ;
: SHOW-PAGE ( a u zoom width box -- ok? )
  >R  ASKED 8 + !  ASKED 4 + !  TEXT# OVER U< IF 2DROP R> DROP 0 EXIT THEN  DUP ASKED !
  P-TEXT SWAP R@ >BOX 0= IF R> DROP 0 EXIT THEN  S" PAGE-IN" R> ASKS ;
: SANE?    ( w h -- f ) 2DUP * 4 * TILE# 1+ U< >R  1- 3FFF U< SWAP 1- 3FFF U< AND R> AND ;     \ 1 to 4000 each
: WAKE-PAGE ( box -- ok? ) \ its scripts begin, after SHOW-PAGE: domjs.fth, then those of the page. 0: it has none, or no room
  S" WAKE-IN" ROT ASKS IF ASKED 10 + @ 0= 0= ELSE 0 THEN ;
CREATE MOSTS  100000 , 1 , FF , -1 , -1 , 3 , 3 , 1 ,
: PAGE-WANTS   ( i -- n ) \ after INPUT>: 0 where it wants to be scrolled to, -1 nowhere; 1 a field wants keys; 2 a key it did not take;
  \ 3 one more with each change; 4 ms of its clock for its next timer, -1 none; 5 GO-HOW of dom.fth; 6 REQ; 7 it wants frames
  7 AND 4 * DUP ASKED 10 + + @  SWAP MOSTS + @  DUP -1 = IF DROP ELSE MIN -1 MAX THEN ;
: INPUT>   ( x y what box -- ok? ) \ what: 1 a finger comes, 2 moves, 3 goes, 5 a tap, 6 a key x, 7 scrolled to y, 8 resized to x y
  \ (CSS pixels, but y of 7 in pixels of the glass); 0 nothing came, only time went by. Then the page has its turn, see PAGE-WANTS
  >R ASKED !  ASKED 8 + !  ASKED 4 + !  S" INPUT-IN" R> ASKS ;
: SCRIPT>  ( a u box -- ok? ) \ runs a script in the page; what it prints is printed, with the box's name if it has one
  >R  TEXT# OVER U< IF 2DROP R> DROP 0 EXIT THEN  DUP ASKED !  P-SCRIPT SWAP R@ >BOX 0= IF R> DROP 0 EXIT THEN  S" SCRIPT-IN" R> ASKS ;
VARIABLE T-TO   VARIABLE T-LINE   VARIABLE T-BOX   VARIABLE T-ROW   VARIABLE T-H     \ ours: what comes back is not used
: TILE>    ( x y w h to line box -- ok? )
  T-BOX ! T-LINE ! T-TO !  2DUP SANE? 0= IF 2DROP 2DROP 0 EXIT THEN  DUP T-H ! ASKED 0C + !  DUP 4 * T-ROW ! ASKED 8 + !
  ASKED 4 + ! ASKED !  S" TILE-IN" T-BOX @ ASKS 0= IF 0 EXIT THEN
  P-TILE  T-H @ FOR  DUP T-TO @ T-ROW @ T-BOX @ BOX> 0= IF R> 2DROP 0 EXIT THEN  T-ROW @ +  T-LINE @ T-TO +!  NEXT  DROP -1 ;
