\ pageinside.fth: a whole page behind the wall of forth/inside.fth: tree, layout, letters, paint and the JavaScript engine
\ in a box, a copy for each page. Out come pixels, which have no addresses; see ISOLATION.md. ARM64; needs jsinside.fth.
\     PAGE-MOULD ( -- box | 0 )                  once: html .. paint64 and the engine, loaded and opened, from the disk
\     a u which FONT-INSIDE ( -- ok? )          a TrueType font for all pages, as FONT+ of letters.fth
\     PAGE-BOX   ( -- box | 0 )                  a copy of the mould for one page, with a seed of its own for Math.random
\     a u zoom width box SHOW-INSIDE ( -- ok? )    the page's HTML: its tree and layout; then PAGE-SIZE ( -- w h )
\     box WAKE-PAGE ( -- ok? )                    the DOM of the page, and its scripts begin; what they print comes out
\     x y what box INPUT> ( -- ok? )             a finger, a key, scrolling, time: the page has its turn; i PAGE-WANTS says what it wants
\     url u box PAGE-ADDRESS! ( -- ok? )         where the page comes from, as WE know it: all it asks is judged against that
\     box GO> ( -- url u how )  x y box LINK> ( -- url u )  box GET> ( -- ok? )   where it goes, a link, a request: see GO> and GET>
\     a u box SCRIPT> ( -- ok? )                 runs a script in it; what it prints comes out as the box's, see SAYS
\     x y w h to line box TILE> ( -- ok? )       that rectangle of the page, painted inside, to us; at most TILE# bytes
\ A box has its dictionary and the engine's code below C00000, the heap of the engine from 740000; so the places of the
\ pages and the letters move up, the vector registers are allowed already, and nobody needs the screen of text.
\ What a box says is copied first, then checked, then used; a box that lies paints wrong pixels, nothing more.
HEX
4A00000 CONSTANT P-LAST          \ the box's memory. The page's text below WEB-AT, the engine below it from 740000; past 4200000:
4200000 CONSTANT P-ASKED            \ 40 bytes: what we tell a word of the box, and what it answers
4201000 CONSTANT P-TILE   FF000 CONSTANT TILE#    \ pixels
4300000 CONSTANT P-FONT            \ the 8 x 16 letters of the PC, a copy of ours
2600000 CONSTANT P-TEXT   200000 CONSTANT PAGE-TEXT#   \ the page's text: below the tree of change.fth, as D-END wants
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
  S" : TURNS ( -- ) AWAKE @ IF TURN BEGIN #WAITS @ WHILE TURN REPEAT THEN  EDITS# @ 3 WANT  WAKE-AT @ 4 WANT  GO-HOW @ 5 WANT  REQ @ 6 WANT  FRAME? @ 7 WANT  WANTS 4200010 20 MOVE  REPLIED ;" R@ GIVE
  S" : INPUT-IN ( -- ) -1 0 WANT  0 2 WANT  0 TOLD DUP 7 = IF DROP 1 TOLD GLASS 10 + ! ELSE DUP 8 = IF DROP 1 TOLD GLASS ! 2 TOLD GLASS 4 + ! ELSE ?DUP IF 1 TOLD 2 TOLD ROT +WAIT THEN THEN THEN  TURNS ;" R@ GIVE
  \ the network, GO and LINK: what goes out lies at 4600000 (P-SCRIPT), its lengths at 10.. of ASKED; an answer comes the same way
  S" CREATE MY-PAGE 1C ALLOT URL-ROOM ALLOT  MY-PAGE 1C ERASE  -1 MY-PAGE 8 + !  : ADDRESS-IN ( -- ) 0 TOLD URL-ROOM MIN DUP MY-PAGE 18 + !  4600000 MY-PAGE 1C + ROT MOVE  MY-PAGE THE-PAGE !  REPLIED ;" R@ GIVE
  S" CREATE HREF$ 68 C, 72 C, 65 C, 66 C,  : OUT ( a u at -- ) 4200010 + OVER SWAP !  4600000 SWAP MOVE ;" R@ GIVE
  S" : REQ-OUT ( -- ) 0 4200010 !  REQ @ 1 = IF 2 REQ !  REQ-HOW @ 4200010 !  REQ-METHOD# @ F MIN 4200014 !  REQ-METHOD 4200020 10 MOVE  REQ-URL REQ-URL# @ URL-ROOM MIN 8 OUT THEN  REPLIED ;" R@ GIVE
  S" : ANSWER-IN ( -- ) REQ @ 2 = IF  0 TOLD REQ-CODE !  2 TOLD URL-ROOM MIN DUP REQ-END# !  4600000 REQ-END ROT MOVE  4602000 REQ-TEXT !  1 TOLD REQ-TEXT# !  0 REQ-HEADS# !  0 REQ-W !  0 REQ-H !  ANSWERED  THEN  TURNS ;" R@ GIVE
  S" : GO-OUT ( -- ) GO-HOW @ DUP 4200010 !  0< 0= IF GO-URL GO-URL# @ URL-ROOM MIN 4 OUT  -1 GO-HOW ! THEN  REPLIED ;" R@ GIVE
  S" : LINK-IN ( -- ) 0 4200014 !  0 TOLD 1 TOLD LINK-AT-XY ?DUP IF HREF$ 4 ATTR-OF IF TO-HREF URL-ROOM MIN 4 OUT THEN THEN  REPLIED ;" R> GIVE ;
: PAGE-IT ( box -- )
  DUP BEFORE  >R  S" FONT" FIND ?DUP IF 4 + @ EXECUTE P-FONT 1000 R@ >BOX DROP THEN
  R@ 'PAGE-TEXT @ EXECUTE  R@ WORDS-IN  R@ 'ENGINE-TEXT @ EXECUTE  R@ 'DOM-TEXT @ EXECUTE  R@ GLASS-IN  S" HEX 740000 JS-AT !  1E00000 JS-ROOM !  : BOX-SAID-LINE ( a u -- ) TYPE CR ;  ' BOX-SAID-LINE 'LOGGED !" R@ GIVE
  S" : WAKE-IN ( -- ) OUTSIDE  RESET-ALL  0 LOG# !  0 AWAKE !  D-ON IF  JS-AT @ JS-ROOM @ NET-ROOM - JS-OPEN  ['] BREATH 'JS-PAUSE !  -1 AWAKE !  SET-PAGE IF 0 TELL ELSE 0 AWAKE ! THEN THEN  AWAKE @ 4200010 !  REPLIED ;" R@ GIVE  S" : SEED-IN ( -- ) 0 TOLD ?DUP IF SEED ! THEN REPLIED ;  : SCRIPT-IN ( -- ) 4600000 0 TOLD ['] JS. CATCH 0= IF REPLIED THEN ;" R@ GIVE
  ['] READY 4 R@ PORT  0 OPENED !  S" HEX 1 INSIDE? !  2710 JS-LIMIT  740000 1A00000 JS-OPEN  JCTX @ ERRS @ 0= AND HERE 740000 U< AND 0 4 ASK DROP" R@ GIVE
  0 4 R> PORT  OPENED @ 0= IF S" a page's files do not load inside" ERROR THEN ;
: PAGE-MOULD ( -- box | 0 )
  THE-PAGE-MOULD @ BOX? IF THE-PAGE-MOULD @ EXIT THEN
  P-LAST MOULD DUP IF LARGER-INSIDE ELSE NIP THEN  DUP THE-PAGE-MOULD !  DUP 0= IF EXIT THEN
  DUP ['] PAGE-IT CATCH ?DUP IF THE-PAGE-MOULD @ KILL-INSIDE  0 THE-PAGE-MOULD !  THROW THEN ;
\ --- what we ask, and what comes back: copied, then checked ---
CREATE BOX-ASKED 40 ALLOT
: FRESH    ( -- ) BOX-ASKED 40 ERASE ;      \ each port begins with it: nothing of one box goes to another
\ where each box's page comes from, as WE know it; see PAGE-ADDRESS!. Needs url.fth
CREATE ADDRESSES 8 URL-ROOM * ALLOT   CREATE ADDRESS# 20 ALLOT   ADDRESS# 20 ERASE
: BOX#     ( box -- i | -1 ) 8 FOR R@ INSIDE# OVER = IF DROP R> 1- EXIT THEN NEXT DROP -1 ;
: ITS-ADDRESS ( box -- a u ) BOX# DUP 0< IF DROP 0 0 EXIT THEN  DUP URL-ROOM * ADDRESSES +  SWAP 4 * ADDRESS# + @ ;
: NO-ADDRESS ( box -- ) BOX# DUP 0< IF DROP EXIT THEN  4 * ADDRESS# + 0 SWAP ! ;
: BOX-ORDER    ( a u box -- ok? ) DUP >R TELL-INSIDE IF R> AWAIT-INSIDE 1 = ELSE R> DROP 0 THEN ;
: BOX-ASKS     ( a u box -- ok? ) \ BOX-ASKED goes in, the box does a u, BOX-ASKED comes back; ok if it says it is done
  >R  0 BOX-ASKED 3C + !  BOX-ASKED P-ASKED 40 R@ >BOX IF R@ BOX-ORDER ELSE 2DROP 0 THEN
  IF P-ASKED BOX-ASKED 40 R@ BOX> ELSE 0 THEN  R> DROP  IF BOX-ASKED 3C + @ -1 = ELSE 0 THEN ;
VARIABLE PAGE-TIME   3A98 PAGE-TIME !    \ ms a page may take for one thing; the engine stops a script after 10 s itself
VARIABLE PAGE-SAYS   10000 PAGE-SAYS !   \ bytes it may print for one
VARIABLE SEED-MIX   1 SEED-MIX !
: A-SEED   ( -- n ) \ for Math.random of a page: from the hardware if crypto.fth has a word for it, and the clock
  SEED-MIX @ 41C64E6D * TICKS +  S" 'RANDOM" FIND ?DUP IF 4 + @ EXECUTE @ ?DUP IF EXECUTE IF XOR ELSE DROP THEN THEN THEN
  DUP SEED-MIX !  ?DUP 0= IF 1 THEN ;
: PAGE-BOX ( -- box | 0 ) \ a copy of the mould, whose Math.random is not that of the others
  PAGE-MOULD ?DUP 0= IF 0 EXIT THEN COPY-INSIDE ?DUP 0= IF 0 EXIT THEN
  >R  R@ NO-ADDRESS  PAGE-TIME @ R@ LIMIT-INSIDE  PAGE-SAYS @ 0 R@ BUDGET-INSIDE  FRESH A-SEED BOX-ASKED !  S" SEED-IN" R@ BOX-ASKS IF R> ELSE R> KILL-INSIDE 0 THEN ;
: PAGE-SIZE ( -- w h ) BOX-ASKED 10 + @ 0 MAX 4000 MIN  BOX-ASKED 14 + @ 0 MAX 100000 MIN ;
VARIABLE FONTS>   0 FONTS> !
: FONT-INSIDE ( a u which -- ok? )
  PAGE-MOULD ?DUP 0= IF 2DROP DROP 0 EXIT THEN >R  FRESH BOX-ASKED 8 + !  FONTS# FONTS> @ - 4 - OVER U< IF 2DROP R> DROP 0 EXIT THEN
  DUP BOX-ASKED 4 + !  FONTS> @ P-FONTS + DUP BOX-ASKED !  SWAP R@ >BOX 0= IF R> DROP 0 EXIT THEN
  BOX-ASKED 4 + @ 3 + -4 AND FONTS> +!  S" FONT-IN" R> BOX-ASKS ;
: SHOW-INSIDE ( a u zoom width box -- ok? )
  >R  FRESH BOX-ASKED 8 + !  BOX-ASKED 4 + !  PAGE-TEXT# OVER U< IF 2DROP R> DROP 0 EXIT THEN  DUP BOX-ASKED !
  P-TEXT SWAP R@ >BOX 0= IF R> DROP 0 EXIT THEN  S" PAGE-IN" R> BOX-ASKS ;
: SANE?    ( w h -- f ) 2DUP * 4 * TILE# 1+ U< >R  1- 3FFF U< SWAP 1- 3FFF U< AND R> AND ;     \ 1 to 4000 each
: WAKE-PAGE ( box -- ok? ) \ its scripts begin, after SHOW-INSIDE: domjs.fth, then those of the page. 0: it has none, or no room
  FRESH S" WAKE-IN" ROT BOX-ASKS IF BOX-ASKED 10 + @ 0= 0= ELSE 0 THEN ;
CREATE MOSTS  100000 , 1 , FF , -1 , -1 , 3 , 3 , 1 ,   VARIABLE OUR-KEY   0 OUR-KEY !
: PAGE-WANTS   ( i -- n ) \ after INPUT>: 0 where it wants to be scrolled to, -1 nowhere; 1 a field wants keys; 2 a key it did not take;
  \ 3 one more with each change; 4 ms of its clock for its next timer, -1 none; 5 GO-HOW of dom.fth; 6 REQ; 7 it wants frames
  7 AND DUP 2 = IF DROP BOX-ASKED 18 + @ IF OUR-KEY @ ELSE 0 THEN EXIT THEN                     \ only the key we gave it
  4 * DUP BOX-ASKED 10 + + @  SWAP MOSTS + @  DUP -1 = IF DROP ELSE MIN -1 MAX THEN ;
: INPUT>   ( x y what box -- ok? ) \ what: 1 a finger comes, 2 moves, 3 goes, 5 a tap, 6 a key x, 7 scrolled to y, 8 resized to x y
  \ (CSS pixels, but y of 7 in pixels of the glass); 0 nothing came, only time went by. Then the page has its turn, see PAGE-WANTS
  >R FRESH  DUP 6 = >R ROT DUP R> AND OUR-KEY ! ROT ROT  BOX-ASKED !  BOX-ASKED 8 + !  BOX-ASKED 4 + !  S" INPUT-IN" R> BOX-ASKS ;
\ --- the network, GO and LINK. The page's address is what WE noted, never what the box says. What a box says is copied, then
\ made whole against that address: only http and https, the own network only for a page that comes from there. Needs url.fth
: PAGE-ADDRESS! ( url u box -- ok? ) \ where the page in it comes from: http or https. The box is told, for its links and
  \ document.URL, but what it makes of it is judged against ours
  DUP >R BOX# DUP 0< IF R> 2DROP 2DROP 0 EXIT THEN  >R  0 R@ 4 * ADDRESS# + !  URL-PARSE 2DUP WEB? 0= IF 2DROP R> R> 2DROP 0 EXIT THEN
  R@ URL-ROOM * ADDRESSES + SWAP DUP R> 4 * ADDRESS# + !  MOVE
  FRESH R@ ITS-ADDRESS DUP BOX-ASKED !  P-SCRIPT SWAP R@ >BOX IF S" ADDRESS-IN" R@ BOX-ASKS ELSE 0 THEN
  DUP 0= IF R@ NO-ADDRESS THEN  R> DROP ;
VARIABLE IP-A   VARIABLE IP-B
: OWN-IP?  ( ip -- f ) \ 0. 10. 127. 100.64/10 169.254. 172.16/12 192.168. and from 224 on
  DUP 18 RSHIFT IP-A !  10 RSHIFT FF AND IP-B !  IP-A @ DUP 0= OVER A = OR OVER 7F = OR SWAP DF > OR
  IP-A @ 64 = IP-B @ C0 AND 40 = AND OR  IP-A @ A9 = IP-B @ FE = AND OR
  IP-A @ AC = IP-B @ F0 AND 10 = AND OR  IP-A @ C0 = IP-B @ A8 = AND OR ;
VARIABLE S-A   VARIABLE S-N
: ENDS-AS? ( a u s n -- f ) \ the name is it, or ends in .it
  S-N ! S-A !  DUP S-N @ = IF DROP S-A @ S-N @ SAME? EXIT THEN  DUP S-N @ > 0= IF 2DROP 0 EXIT THEN
  + S-N @ -  DUP 1- C@ 2E =  SWAP S-A @ S-N @ SAME? AND ;
: OWN-NAME? ( a u -- f ) \ names that lead into the home, and to our disk: no dot, localhost, local, lan, home.arpa, internal
  DUP IF 2DUP + 1- C@ 2E = IF 1- THEN THEN  2DUP OVER + S" ." TO-ANY >R 2DUP + R> = IF 2DROP -1 EXIT THEN
  2DUP S" localhost" ENDS-AS? >R  2DUP S" local" ENDS-AS? >R  2DUP S" lan" ENDS-AS? >R  2DUP S" home.arpa" ENDS-AS? >R
  S" internal" ENDS-AS?  R> OR R> OR R> OR R> OR ;
: TWO-DOTS? ( a u -- f ) DUP 2 < IF 2DROP 0 EXIT THEN  1- FOR DUP C@ 2E = OVER 1+ C@ 2E = AND IF R> 2DROP -1 EXIT THEN 1+ NEXT DROP 0 ;
: OWN-NET? ( -- f ) \ of the address URL-PARSE or URL-JOIN has just made. Whoever asks the name server asks OWN-IP? of its answer, too
  URL-HOST DUP 0= IF 2DROP -1 EXIT THEN  OVER C@ DUP 5B = SWAP 2E = OR IF 2DROP -1 EXIT THEN  2DUP >IP4 IF 2DROP IP4 @ OWN-IP? EXIT THEN
  2DUP TWO-DOTS? IF 2DROP -1 EXIT THEN                       \ empty names between dots: nobody knows what they lead to
  DUP IF 2DUP + 1- C@ 2E = IF 1- THEN THEN  2DUP LAST-PART DROP C@ 30 3A WITHIN IF 2DROP -1 EXIT THEN   \ 127.0x00..01: a number after all
  OWN-NAME? ;
VARIABLE HOME?
: JUDGED   ( a u box -- url u | 0 0 ) \ in URL-BUF. Nothing is nothing, not the page itself
  OVER 0= IF DROP 2DROP 0 0 EXIT THEN  ITS-ADDRESS DUP 0= IF 2DROP 2DROP 0 0 EXIT THEN  2DUP URL-PARSE 2DROP OWN-NET? HOME? !
  2SWAP URL-JOIN  2DUP WEB? 0= IF 2DROP 0 0 EXIT THEN  OWN-NET? HOME? @ 0= AND IF 2DROP 0 0 THEN ;
CREATE BOX-SAID-URL URL-ROOM ALLOT   VARIABLE BOX-SAID#                                   \ the copy
: BOX-SAID     ( at box -- a u | 0 0 ) \ the text of the box at 4600000, its length at 10 + at of BOX-ASKED
  >R  BOX-ASKED 10 + + @ DUP URL-ROOM U< 0= IF R> 2DROP 0 0 EXIT THEN  BOX-SAID# !  P-SCRIPT BOX-SAID-URL BOX-SAID# @ R> BOX> IF BOX-SAID-URL BOX-SAID# @ ELSE 0 0 THEN ;
VARIABLE GO-WAY
: GO>      ( box -- url u how | 0 0 -1 ) \ where a script wants the page to go: how 0 another page, 1 instead of this one, 2 this one
  \ again (url u is 0 0 then), 3 the one before. The bar shows url u, and we load that, not what the box says
  >R  FRESH S" GO-OUT" R@ BOX-ASKS 0= IF R> DROP 0 0 -1 EXIT THEN  BOX-ASKED 10 + @ DUP GO-WAY !  0 4 WITHIN 0= IF R> DROP 0 0 -1 EXIT THEN
  GO-WAY @ 2 < 0= IF R> DROP 0 0 GO-WAY @ EXIT THEN  4 R@ BOX-SAID R> JUDGED  DUP IF GO-WAY @ ELSE -1 THEN ;
: LINK>    ( x y box -- url u | 0 0 ) \ the link at x y of the page, in pixels of it; <base> is not asked
  >R FRESH BOX-ASKED 4 + ! BOX-ASKED !  S" LINK-IN" R@ BOX-ASKS 0= IF R> DROP 0 0 EXIT THEN  4 R@ BOX-SAID R> JUDGED ;
VARIABLE 'BOX-GET   0 'BOX-GET !   \ ( url u -- a u code end u ) of the network: GET, no cookies; code 0 if there is nothing.
\ It must ask JUDGED of each address a redirect leads to before it goes there, and OWN-IP? of what the name server answers
CREATE GET-URL URL-ROOM ALLOT   VARIABLE GET#   VARIABLE GET-HOW   CREATE GET-END URL-ROOM ALLOT   VARIABLE GET-END#
: ASKS-GET? ( box -- f ) \ is what it wants a GET that may go out? Then its address is in GET-URL
  >R  FRESH S" REQ-OUT" R@ BOX-ASKS 0= IF R> DROP 0 EXIT THEN  BOX-ASKED 10 + @ DUP GET-HOW !  1 3 WITHIN 0= IF R> DROP 0 EXIT THEN
  BOX-ASKED 14 + @ 3 = 0= IF R> DROP 0 EXIT THEN  BOX-ASKED 20 + S" GET" SAME? 0= IF R> DROP 0 EXIT THEN
  8 R@ BOX-SAID R> JUDGED DUP GET# !  GET-URL SWAP MOVE  GET# @ 0= 0= ;
CREATE END-SITE 100 ALLOT   VARIABLE END-SITE#
: SAME-SITE? ( a u a u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: MAY-READ? ( box -- f ) \ may a fetch read what came from GET-END? Only if that is of the page's own origin. Scripts may run
  \ whatever they come from: their text lies in the box. Harmless only while no request carries cookies, see ISOLATION.md
  GET-HOW @ 1 = 0= IF DROP -1 EXIT THEN  >R  GET-END GET-END# @ URL-PARSE NIP 0= URL-WEB? 0= OR IF R> DROP 0 EXIT THEN
  URL-SECURE? URL-SITE DUP FF > IF 2DROP DROP R> DROP 0 EXIT THEN  DUP END-SITE# ! END-SITE SWAP MOVE
  R> ITS-ADDRESS URL-PARSE NIP 0= IF DROP 0 EXIT THEN  URL-SECURE? =  URL-SITE END-SITE END-SITE# @ SAME-SITE? AND ;
: GET>     ( box -- ok? ) \ the request a page waits for: judged, asked with 'BOX-GET, the answer in, and the page's turn
  >R  R@ ASKS-GET? 0= 'BOX-GET @ 0= OR IF 0 0 0 0 0 ELSE GET-URL GET# @ 'BOX-GET @ EXECUTE THEN
  DUP URL-ROOM U< 0= IF 2DROP 0 0 THEN  DUP GET-END# !  GET-END SWAP MOVE  ROT ROT 0 MAX PAGE-TEXT# 2000 - MIN  ROT
  GET-END GET-END# @ R@ JUDGED NIP 0= IF DROP 2DROP 0 0 0  0 GET-END# ! THEN        \ led into the home by a redirect: nothing comes in
  R@ MAY-READ? 0= IF DROP 2DROP 0 0 0  0 GET-END# ! THEN
  FRESH BOX-ASKED !  DUP BOX-ASKED 4 + !  P-SCRIPT 2000 + SWAP R@ >BOX DROP  GET-END# @ BOX-ASKED 8 + !  GET-END P-SCRIPT GET-END# @ R@ >BOX DROP
  S" ANSWER-IN" R> BOX-ASKS ;
: SCRIPT>  ( a u box -- ok? ) \ runs a script in the page; what it prints is printed, with the box's name if it has one
  >R  PAGE-TEXT# OVER U< IF 2DROP R> DROP 0 EXIT THEN  FRESH DUP BOX-ASKED !  P-SCRIPT SWAP R@ >BOX 0= IF R> DROP 0 EXIT THEN  S" SCRIPT-IN" R> BOX-ASKS ;
VARIABLE T-TO   VARIABLE T-LINE   VARIABLE T-BOX   VARIABLE T-ROW   VARIABLE T-H     \ ours: what comes back is not used
: TILE>    ( x y w h to line box -- ok? )
  T-BOX ! T-LINE ! T-TO !  2DUP SANE? 0= IF 2DROP 2DROP 0 EXIT THEN  FRESH DUP T-H ! BOX-ASKED 0C + !  DUP 4 * T-ROW ! BOX-ASKED 8 + !
  BOX-ASKED 4 + ! BOX-ASKED !  S" TILE-IN" T-BOX @ BOX-ASKS 0= IF 0 EXIT THEN
  P-TILE  T-H @ FOR  DUP T-TO @ T-ROW @ T-BOX @ BOX> 0= IF R> 2DROP 0 EXIT THEN  T-ROW @ +  T-LINE @ T-TO +!  NEXT  DROP -1 ;
