\ pageinside.fth: a whole page behind the wall of forth/inside.fth: tree, layout, letters, paint and the JavaScript engine
\ in a box, a copy for each page. Out come pixels, which have no addresses; see ISOLATION.md. ARM64; needs jsinside.fth and ownnet.fth.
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
\ A box has its dictionary and the engine's code below the data area, its compiler from 800000; so the places of the
\ pages and the letters move up, the vector registers are allowed already, and nobody needs the screen of text.
\ What a box says is copied first, then checked, then used; a box that lies paints wrong pixels, nothing more.
HEX
7500000 CONSTANT P-IMAGES   7501000 CONSTANT P-BITMAPS
1A000000 CONSTANT P-WASM         \ end of the 288 MiB JavaScript heap region
P-WASM 22000000 + CONSTANT P-LAST  \ 512 MiB sparse linear memory, then 32 MiB for canvases
6B00000 CONSTANT P-ASKED            \ 40 bytes: what we tell a word of the box, and what it answers
6B01000 CONSTANT P-TILE   FF000 CONSTANT TILE#    \ pixels
6D00000 CONSTANT P-STORAGE          \ at most 20000 bytes, for the synchronous storage port
6C00000 CONSTANT P-FONT            \ the 8 x 16 letters of the PC, a copy of ours
4D00000 CONSTANT P-TEXT   400000 CONSTANT PAGE-TEXT#   \ the page's text: below the tree of change.fth, as D-END wants
6F00000 CONSTANT P-SCRIPT          \ 4 MiB for a network answer or script
7300000 CONSTANT P-FONTS  200000 CONSTANT FONTS#  \ TrueType fonts
3FE000 CONSTANT ANSWER-LIMIT
C00000 CONSTANT FETCH-LIMIT        \ up to 12 MiB for a same-origin fetch
VARIABLE THE-PAGE-MOULD   0 THE-PAGE-MOULD !
\ What a box is told first. CONSTANT takes the value of a word MOVED-name if there is one. CODE V-ON makes an empty word
: MOULD-FIRST ( box -- ) >R
  S" HEX  5100000 CONSTANT MOVED-WEB-AT  5EF0000 CONSTANT MOVED-WEB-END  6900000 CONSTANT MOVED-WIDTHS-AT  6A7F000 CONSTANT MOVED-LETTERS-END  6C00000 CONSTANT FONT" R@ GIVE
  S" CREATE NAME' 46 ALLOT  : >NAME' ( a u -- a' u' ) 3F MIN DUP 6 + >R  45564F4D NAME' !  44 NAME' 4 + C!  2D NAME' 5 + C!  NAME' 6 + SWAP MOVE  NAME' R> ;" R@ GIVE
  S" : CONSTANT ( n name -- ) >IN @ >R  PARSE-NAME >NAME' FIND ?DUP IF NIP 4 + @ EXECUTE THEN  R> >IN !  CONSTANT ;" R@ GIVE
  S" : CODE ( name hex ; -- ) >IN @ >R  PARSE-NAME 4 = SWAP @ 4E4F2D56 = AND IF BEGIN >IN @ PARSE-NAME DROP C@ 3B = 0= WHILE DROP REPEAT R> >IN ! ['] : EXECUTE >IN ! EXIT THEN R> >IN ! CODE ;" R@ GIVE
  S" VARIABLE ERRS  0 ERRS !  : LOADS BEGIN S0 SP! 200000 DUP 100000 HEAR ['] EVALUATE CATCH IF 1 ERRS +! THEN AGAIN ;  LOADS" R> GIVE ;
\ Its words for us, before the engine, whose PARSE and COMPILE are others. Each one ends with -1 at 3C of ASKED: REPLIED, a name the engine does not have
: WORDS-IN ( box -- ) >R
  S" : TOLD ( i -- n ) 4 * 6B00000 + @ ;  : REPLIED ( -- ) -1 6B0003C ! ;" R@ GIVE
  S" : FONT-IN ( -- ) 0 TOLD 1 TOLD 2 TOLD FONT+ IF REPLIED THEN ;" R@ GIVE
  S" : PAGE-IN ( -- ) 4D00000 0 TOLD PARSE  1 TOLD ZOOM !  2 TOLD LAYOUT  PAGE-W 6B00010 !  PAGE-H 6B00014 !  REPLIED ;" R@ GIVE
  S" VARIABLE 'TILE-PAINT  ' PAINT-TO 'TILE-PAINT !  : TILE-IN ( -- ) 7500018 @ IF 0 7500018 ! 3 D-DIRTY ! THEN D-CHANGED? IF ['] D-UPDATE CATCH DROP THEN  PAGE-W 6B00010 !  PAGE-H 6B00014 !  6B01000  2 TOLD 4 *  2 TOLD 3 TOLD 0 TOLD 1 TOLD 'TILE-PAINT @ EXECUTE  REPLIED ;" R> GIVE ;
\ url.fth and text.fth read files of our disk, and text.fth can show a page on the screen of text: a box has neither. What
\ url.fth would have of gzip.fth and wpa.fth, as text.fth's BORROWED makes it
: NO-DISK  ( box -- ) >R
  S" HEX : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;  : INCLUDED -1 THROW ;" R@ GIVE
  S" VARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : PARENT -1 THROW ;  : LOOKUP -1 THROW ;  : FETCH -1 THROW ;  : FOUND -1 THROW ;  CREATE VGA FA0 ALLOT  : CRTC 2DROP ;" R@ GIVE
  S" VARIABLE POS  VARIABLE ATTR  : AT 50 * + POS ! ;  : PUT DROP ;  : BLANKS 2DROP ;" R> GIVE ;
: PAGE-FROM-DISK ( box -- ) DUP FOR-BOX !  NO-DISK
  S" /wifi/url.fth" FILE>  S" /web/html.fth" FILE>  S" /web/text.fth" FILE>  S" /web/letters.fth" FILE>  S" /web/css.fth" FILE>  S" /web/rules.fth" FILE>  S" /web/classes.fth" FILE>
  S" /web/layout.fth" FILE>  S" /web/grid.fth" FILE>  S" /web/places.fth" FILE>  S" /web/get.fth" FILE>  S" /web/change.fth" FILE>  S" /web/paint.fth" FILE>  S" /web/paint64.fth" FILE>  S" /web/boximage.fth" FILE>
  S" /web/canvas64.fth" FILE> S" /web/path2d.fth" FILE> S" /web/canvas2d.fth" FILE> ;
VARIABLE 'PAGE-TEXT   ' PAGE-FROM-DISK 'PAGE-TEXT !     \ ( box -- ) gives it the files of a page
: DOM-FROM-DISK ( box -- ) FOR-BOX !
  \ Load the ARM64 JavaScript translator after the engine, before
  \ installing the page's Wasm and DOM words.
  S" /web/jsarm.fth" FILE>
  S" /web/wasm.fth" FILE> S" /web/waops.fth" FILE> S" /web/wadecode.fth" FILE>
  S" /web/domjs.fth" FILE> S" /web/dom.fth" FILE> S" /web/wabridge.fth" FILE> ;
VARIABLE 'DOM-TEXT   ' DOM-FROM-DISK 'DOM-TEXT !        \ ( box -- ) after the engine: the half of the DOM that knows only the page
\ What domout.fth does for the DOM outside, a box does with what we tell it, and says what it wants: GLASS is the glass as we
\ tell it (width and height in CSS pixels, USUAL, view x and y in pixels of the glass); WANTS what it says, see INPUT>
\ Keep up to two nonoverlapping row intervals. A third collapses to their hull.
\ Both the guest's pending report and the viewer's missed-strip queue use this.
: DAMAGE-WORDS ( -- a u )
  S" : DAMAGE-JOIN ( y end band -- y end ) DUP 4 + @ 0= IF DROP EXIT THEN >R OVER R@ 4 + @ > 0= OVER R@ @ < 0= AND IF R@ 4 + @ MAX SWAP R@ @ MIN SWAP 0 R@ 4 + ! THEN R> DROP ; : DAMAGE-ADD ( y end bands -- ) >R 2DUP < 0= IF 2DROP R> DROP EXIT THEN R@ DAMAGE-JOIN R@ 8 + DAMAGE-JOIN R@ 4 + @ 0= IF R@ 4 + ! R> ! EXIT THEN R@ C + @ 0= IF R@ C + ! R> 8 + ! EXIT THEN R@ 4 + @ MAX R@ C + @ MAX SWAP R@ @ MIN R@ 8 + @ MIN SWAP 0 R@ C + ! R@ 4 + ! R> ! ;" ;
DAMAGE-WORDS EVALUATE
: GLASS-IN ( box -- ) >R
  S" HEX CREATE GLASS 168 , 200 , 3 , 0 , 0 ,  : GLASS@ ( i -- n ) 4 * GLASS + @ ;  CREATE WANTS 20 ALLOT WANTS 20 RAM-ERASE  : WANT ( n i -- ) 4 * WANTS + ! ;" R@ GIVE
  S" : SMALLER ( n -- v ) N>F ZOOM @ N>F F/ F>V ;  : X-AT 0 I-ARG ZOOM @ * 3 GLASS@ +  1 I-ARG ZOOM @ * 4 GLASS@ +  TO-DATE D-AT NODE>V ;  2 M: at" R@ GIVE
  S" : X-VIEW 0 I-ARG 6 UMIN DUP 3 < IF GLASS@ INT>V EXIT THEN DUP 3 = IF DROP 4 GLASS@ SMALLER EXIT THEN DUP 6 = IF DROP QUIRKS @ 1 = BOOL>V EXIT THEN  TO-DATE 4 = IF PAGE-W ELSE PAGE-H THEN SMALLER ;  1 M: view" R@ GIVE
  S" : LOOK-DOWN-TO ( y -- ) 0 MAX DUP GLASS 10 + !  0 WANT ;" R@ GIVE
  S" : X-SCROLL TO-DATE 0 ARG>JS POPNUM V>F ZOOM @ N>F F* F>V V>INT LOOK-DOWN-TO UNDEF ;  1 M: scroll" R@ GIVE
  S" : X-AIM 0 T-ARG D-BY-ID ?DUP IF TO-DATE D-BOX IF 2DROP NIP ZOOM @ * 40 / LOOK-DOWN-TO ELSE 2DROP 2DROP THEN THEN UNDEF ;  1 M: aim" R@ GIVE
  S" : X-SHOW 1 T-ARG 0 N-ARG 'VALUE! ?DUP IF EXECUTE ELSE DROP 2DROP THEN TOUCHED UNDEF ;  2 M: show" R@ GIVE
  S" : X-FOCUS 0 N0-ARG 'FOCUS! ?DUP IF OVER SWAP EXECUTE THEN  1 F-ARG IF FIELD-NODE ! -1 ELSE DROP 0 FIELD-NODE ! 0 THEN 1 WANT UNDEF ;  3 M: focus" R@ GIVE
  S" : X-ABORT 0 REQ ! UNDEF ;  0 M: abort  : KEY-BACK ( c -- ) 2 WANT ;  ' KEY-BACK 'KEY-LEFT !" R@ GIVE
  S" : X-STORAGE-READ 0 F-ARG 1 AND -1 5 ASK DUP 20000 U> IF DROP NULL ELSE 6D00000 SWAP TEXT>V THEN ;  1 M: storageRead" R@ GIVE
  S" : X-STORAGE-WRITE 1 T-ARG DUP 20000 U> IF 2DROP FALSE EXIT THEN DUP >R 6D00000 SWAP RAM-MOVE 0 F-ARG 1 AND R> 5 ASK BOOL>V ;  2 M: storageWrite" R@ GIVE
  S" VARIABLE FRAME-AT  VARIABLE LOOKED-AT-Y  VARIABLE SCROLLED-TO  : SAME! ( n a -- f ) DUP @ >R OVER SWAP ! R> = ;" R@ GIVE
  \ Share the trip into the box across ready tasks, with a microtask checkpoint per TELL.
  S" : RUN-READY ( -- ) TICKS 8 FOR WAKE-AT @ -1 = MS-HERE WAKE-AT @ < OR IF R> 2DROP EXIT THEN -1 WAKE-AT ! 2 TELL DUP 8 SINCE? #WAITS @ OR REQ @ 1 = OR GO-HOW @ -1 = 0= OR IF R> 2DROP EXIT THEN NEXT DROP ;" R@ GIVE
  S" : TURN ( -- ) #WAITS @ IF SAY-ONE THEN  STEP? @ IF 0 STEP? ! 1 TELL THEN  RUN-READY  4 GLASS@ SCROLLED-TO SAME! 0= IF 9 TELL THEN  FRAME? @ FRAME-AT @ 10 SINCE? AND IF TICKS FRAME-AT ! BEGIN 3 PAGE[ 1 ]PAGE 0= UNTIL THEN  LOOKS? @ IF EDITS# @ LOOKED-AT-Y SAME! 0= LOOK-DUE @ OR IF 0 LOOK-DUE ! 8 TELL THEN THEN ;" R@ GIVE
  \ Damage stays pending until the viewer acknowledges its edit revision.
  DAMAGE-WORDS R@ GIVE
  S" VARIABLE DMG-REV VARIABLE DMG-ALL CREATE DMG-BANDS 10 ALLOT 0 DMG-REV ! 0 DMG-ALL ! DMG-BANDS 10 ERASE" R@ GIVE
  S" : DMG-ACK 3 TOLD EDITS# @ = IF EDITS# @ DMG-REV ! DMG-BANDS 10 ERASE 0 DMG-ALL ! THEN ;" R@ GIVE
  \ The command cells can carry the second band after the guest's turn is over.
  S" : DMG-OUT DMG-ALL @ DMG-REV @ EDITS# @ <> OR IF EXIT THEN DMG-BANDS 4 + @ ?DUP 0= IF EXIT THEN 6B00034 ! DMG-BANDS @ 6B00030 ! DMG-BANDS C + @ ?DUP IF 6B00004 ! DMG-BANDS 8 + @ 6B00000 ! -2 ELSE -1 THEN 6B00038 ! ;" R@ GIVE
  \ Return the next deadline with the report. The input damage acknowledgement at C is used already.
  S" : TIMER-WAIT WAKE-AT @ DUP -1 = IF EXIT THEN MS-HERE 2DUP > 0= IF 2DROP 0 EXIT THEN - 20 UMIN HZ 3E8 / * ;" R@ GIVE
  S" : FRAME-WAIT FRAME? @ IF HZ 3E8 / 10 * DUP TICKS FRAME-AT @ - UMIN - ELSE -1 THEN ;" R@ GIVE
  S" : TURN-WAIT #WAITS @ IF 0 EXIT THEN TIMER-WAIT FRAME-WAIT UMIN ;" R@ GIVE
  S" : SEND-WANTS ( -- ) EDITS# @ 3 WANT  WAKE-AT @ 4 WANT  GO-HOW @ 5 WANT  REQ @ 6 WANT  FRAME? @ 7 WANT  WANTS 6B00010 20 RAM-MOVE  DMG-OUT TURN-WAIT 80000000 OR 6B0000C ! REPLIED ;" R@ GIVE
  S" VARIABLE WARM-EDITS : WARM-ACTIVE EDITS# @ WARM-EDITS SAME! 0= REQ @ OR STEP? @ OR ;" R@ GIVE
  S" : WARM-TURN ( ticks -- ) WARM-ACTIVE IF TICKS WARM-LAST ! DROP EXIT THEN 0 TOLD RUNS @ OR IF DROP ELSE WARM-ONE THEN ;" R@ GIVE
  S" : TURNS ( -- ) AWAKE @ IF TICKS HZ 3E8 / 10 * + >R TURN BEGIN #WAITS @ WHILE TURN REPEAT 'DRAWN @ EXECUTE R> WARM-TURN THEN SEND-WANTS ;" R@ GIVE
  S" : GLASS-SIZE! ( -- ) 1 TOLD 0 GLASS@ = 2 TOLD 1 GLASS@ = AND 0= IF -1 LOOK-DUE ! THEN 1 TOLD 1 MAX 2 TOLD 1 MAX 2DUP WINDOW-SHAPE 4 + @ = SWAP WINDOW-SHAPE @ = AND 0= IF 3 D-DIRTY ! THEN WINDOW-SHAPE 4 + ! WINDOW-SHAPE !  1 TOLD GLASS ! 2 TOLD GLASS 4 + ! ;" R@ GIVE
  \ Return after down or up so a queued release or click can run before
  \ another expensive timer and animation frame. Moves still drive frames.
  S" : EDGE-IN ( -- ) AWAKE @ IF 1 TOLD 2 TOLD 0 TOLD +WAIT #WAITS @ IF SAY-ONE THEN 'DRAWN @ EXECUTE THEN SEND-WANTS ;" R@ GIVE
  S" : INPUT-IN ( -- ) DMG-ACK 0 TOLD DUP 9 = IF DROP 2 TOLD GLASS 10 + ! SEND-WANTS -1 0 WANT 0 2 WANT EXIT THEN -1 0 WANT 0 2 WANT DUP 1 = OVER 3 = OR IF DROP EDGE-IN EXIT THEN DUP 7 = IF DROP 2 TOLD GLASS 10 + ! ELSE DUP 8 = IF DROP GLASS-SIZE! ELSE ?DUP IF 1 TOLD 2 TOLD ROT +WAIT THEN THEN THEN  TURNS ;" R@ GIVE
  \ the network, GO and LINK: what goes out lies at 6F00000 (P-SCRIPT), its lengths at 10.. of ASKED; an answer comes the same way
  S" CREATE MY-PAGE 1C ALLOT URL-ROOM ALLOT  MY-PAGE 1C RAM-ERASE  -1 MY-PAGE 8 + !  : ADDRESS-IN ( -- ) 0 TOLD URL-ROOM MIN DUP MY-PAGE 18 + !  6F00000 MY-PAGE 1C + ROT RAM-MOVE  MY-PAGE THE-PAGE !  REPLIED ;" R@ GIVE
  S" CREATE HREF$ 68 C, 72 C, 65 C, 66 C,  : OUT ( a u at -- ) 6B00010 + OVER SWAP !  6F00000 SWAP RAM-MOVE ;" R@ GIVE
  S" : REQ-OUT ( -- ) 0 6B00010 !  REQ @ 1 = IF 2 REQ !  REQ-HOW @ 6B00010 !  REQ-METHOD# @ F MIN 6B00014 !  REQ-METHOD 6B00020 10 RAM-MOVE  REQ-URL REQ-URL# @ URL-ROOM MIN 8 OUT THEN  REPLIED ;" R@ GIVE
  S" : TRIM-IN 0 BEGIN DUP HEAP# @ U< WHILE DUP PT @ IF 1+ ELSE DUP BEGIN DUP HEAP# @ U< IF DUP PT @ 0= ELSE 0 THEN WHILE 1+ REPEAT SWAP 2DUP - DUP 10 U< IF 2DROP ELSE SWAP >PAGE SWAP BEGIN DUP 1000 U> WHILE OVER 1000 6 ASK DROP 1000 - SWAP 1000000 + SWAP REPEAT 6 ASK DROP THEN THEN REPEAT DROP ;" R@ GIVE
  S" : ROOM-IN 0 REQ-LARGE ! 1 TOLD REQ-TEXT# ! 1 WANT-GC ! COLLECT SWEEP-ALL TRIM-IN REQ-TEXT# @ 0 NEW-TEXT REQ-LARGE ! ;" R@ GIVE
  S" : RESERVE-IN 0 6B00010 ! REQ @ 2 = IF ['] ROOM-IN CATCH IF UNDEF THROWN V! ELSE REQ-LARGE @ C + 6B00010 ! THEN THEN REPLIED ;" R@ GIVE
  S" : ANSWER-IN ( -- ) REQ @ 2 = IF  0 TOLD REQ-CODE !  2 TOLD URL-ROOM MIN DUP REQ-END# !  6F00000 REQ-END ROT RAM-MOVE  6F02000 REQ-TEXT !  1 TOLD REQ-TEXT# !  3 TOLD 0= IF 0 REQ-LARGE ! THEN  0 REQ-HEADS# !  0 REQ-W !  0 REQ-H !  ANSWERED  THEN  TURNS ;" R@ GIVE
  S" CREATE FORM-DATA 2000 ALLOT VARIABLE FORM-LENGTH 0 FORM-LENGTH !" R@ GIVE
  S" : X-URLPOST 1 T-ARG DUP 2000 U< 0= IF 2DROP UNDEF EXIT THEN DUP FORM-LENGTH ! FORM-DATA SWAP RAM-MOVE 0 T-ARG DUP URL-ROOM U< IF DUP GO-URL# ! GO-URL SWAP RAM-MOVE 4 GO-HOW ! ELSE 2DROP THEN UNDEF ; 2 M: urlPost" R@ GIVE
  S" : FORM-OUT FORM-LENGTH @ DUP 6B00018 ! FORM-DATA 6F02000 ROT RAM-MOVE FORM-DATA 2000 RAM-ERASE 0 FORM-LENGTH ! ;" R@ GIVE
  S" : GO-OUT ( -- ) GO-HOW @ 4 = IF FORM-OUT THEN GO-HOW @ DUP 6B00010 !  0< 0= IF GO-URL GO-URL# @ URL-ROOM MIN 4 OUT  -1 GO-HOW ! THEN  REPLIED ;" R@ GIVE
  S" : LINK-IN ( -- ) 0 6B00014 !  0 TOLD 1 TOLD LINK-AT-XY ?DUP IF HREF$ 4 ATTR-OF IF TO-HREF URL-ROOM MIN 4 OUT THEN THEN  REPLIED ;" R> GIVE ;
: CANVAS-FROM-DISK ( box -- ) FOR-BOX ! S" /web/domcanvas.fth" FILE> ;
VARIABLE 'CANVAS-TEXT   ' CANVAS-FROM-DISK 'CANVAS-TEXT !
: PAGE-IT ( box -- )
  DUP MOULD-FIRST  >R  S" FONT" FIND ?DUP IF 4 + @ EXECUTE P-FONT 1000 R@ >BOX DROP THEN
  R@ 'PAGE-TEXT @ EXECUTE  R@ WORDS-IN  R@ 'ENGINE-TEXT @ EXECUTE  R@ 'DOM-TEXT @ EXECUTE  R@ GLASS-IN
  S" : CANVAS-NEW DROP TOUCHED ;" R@ GIVE  R@ 'CANVAS-TEXT @ EXECUTE
  S" : DMG-BEGIN DMG-REV @ EDITS# @ <> IF -1 DMG-ALL ! THEN ; : DMG-TOUCH TOUCHED EDITS# @ DMG-REV ! ; : DMG-MARK ( y end -- ) DMG-BEGIN 2D-PAINT-GAP IF >R ROT SWAP DMG-BANDS DAMAGE-ADD R> SWAP THEN DMG-BANDS DAMAGE-ADD DMG-TOUCH ;" R@ GIVE
  S" : DMG-ROWS ( x y w h node -- ) 2D-PAINT-ROWS IF 2DUP = IF 2DROP EXIT THEN DMG-MARK ELSE TOUCHED THEN ; ' DMG-ROWS '2D-DAMAGE !" R@ GIVE
  \ SHIFT-APPLY moved a single fixed picture. Include where it was and every shadow.
  \ Fall back to the full view when page and viewport rows may differ.
  S" : DMG-EXTENT ( dy -- ) SHIFT-STUCK @ 4 + @ OVER - REACH @ - 0 MAX SWAP SHIFT-STUCK @ 8 + @ SWAP - REACH @ + PAGE-H MIN DMG-BANDS DAMAGE-ADD ; : DMG-MOVE SHIFT-STUCK @ @ 4 GLASS@ OR EYE-Y @ OR IF TOUCHED EXIT THEN DMG-BEGIN 0 DMG-EXTENT SHIFT-DY @ DMG-EXTENT DMG-TOUCH ; ' DMG-MOVE 'MOVE-PAINT !" R@ GIVE
  S" HEX MEMORY + 2000000 - CANVAS-AT ! 2000000 CANVAS-ROOM ! 800000 2D-PAST-ROOM ! ' K-ROW= '2D-SAME ! ' 2D-GIVE-PAST 'K-GIVE-ROOM ! 840000 JS-AT !  4400000 JS-ROOM !  : BOX-SAID-LINE ( a u -- ) TYPE CR ;  ' BOX-SAID-LINE 'LOGGED !" R@ GIVE
  S" : WAKE-IN ( -- ) OUTSIDE  RESET-ALL  8000000 JS-PAGES-AT ! CANVAS-AT @ 20000000 - JS-PAGES-END !  0 LOG# !  0 AWAKE !  D-ON IF  JS-AT @ JS-ROOM @ NET-ROOM - JS-OPEN  ['] BREATH 'JS-PAUSE !  JS-PAGES-END @ CANVAS-AT @ WASM-BUFFERS  -1 AWAKE !  SET-PAGE IF 0 TELL ELSE 0 AWAKE ! THEN THEN  AWAKE @ 6B00010 !  REPLIED ;" R@ GIVE  S" : SEED-IN ( -- ) 0 TOLD ?DUP IF SEED ! THEN REPLIED ;  : SCRIPT-IN ( -- ) 6F00000 0 TOLD ['] JS. CATCH 0= IF REPLIED THEN ;" R@ GIVE
  ['] READY 4 R@ PORT  0 OPENED !  S" HEX MEMORY DROP JS-CODE-LIMIT ! 1 INSIDE? !  2710 JS-LIMIT  840000 19C0000 JS-OPEN  JCTX @ ERRS @ 0= AND HERE 820000 U< AND 0 4 ASK DROP" R@ GIVE
  0 4 R> PORT  OPENED @ 0= IF S" a page's files do not load inside" ERROR THEN ;
: BOX-FACTORY S" BROWSER-INSIDE" FIND DUP IF 4 + @ THEN ;  BOX-FACTORY CONSTANT BROWSER-BOX-XT
: PAGE-MOULD ( -- box | 0 )
  THE-PAGE-MOULD @ BOX? IF THE-PAGE-MOULD @ EXIT THEN
  P-LAST BROWSER-BOX-XT ?DUP IF EXECUTE ELSE MOULD DUP IF LARGER-INSIDE ELSE NIP THEN THEN
  DUP THE-PAGE-MOULD !  DUP 0= IF EXIT THEN
  DUP ['] PAGE-IT CATCH ?DUP IF THE-PAGE-MOULD @ KILL-INSIDE  0 THE-PAGE-MOULD !  THROW THEN ;
\ --- what we ask, and what comes back: copied, then checked ---
\ One port call at a time, and none waits long. A port takes the lock: by PAGE-TIME at most, by ms of PAGE-HURRY if its caller said
\ so just before (the glass: a frame). A box still at work when the time is out stays at work, UNDER-WAY: the next call lets it
\ go on, and asks it something new only when it is done. What that call wanted is lost: the caller keeps its old tile
CREATE BOX-ASKED 40 ALLOT
: ASK-FRESH    ( -- ) BOX-ASKED 40 RAM-ERASE ;      \ each port begins with it: nothing of one box goes to another
\ Of each box: where its page comes from, as WE know it (see PAGE-ADDRESS!; needs url.fth), what it wants (INPUT>) and how
\ large its page is (SHOW-INSIDE, TILE>), the key we gave it, when it was tapped last, whether it is still at work. Slot 8 is
\ for handles that are no box
CREATE ADDRESSES 9 URL-ROOM * ALLOT   CREATE ADDRESS# 24 ALLOT   CREATE BOX-WANTED 120 ALLOT   CREATE BOX-SIZES 48 ALLOT   CREATE BOX-KEYS 24 ALLOT
CREATE BOX-TAPPED 24 ALLOT   CREATE BOX-UNDER-WAY 24 ALLOT   ADDRESS# 24 RAM-ERASE  BOX-WANTED 120 RAM-ERASE  BOX-SIZES 48 RAM-ERASE  BOX-KEYS 24 RAM-ERASE  BOX-TAPPED 24 RAM-ERASE  BOX-UNDER-WAY 24 RAM-ERASE
CREATE BOX-GEN 24 ALLOT   BOX-GEN 24 RAM-ERASE   VARIABLE BOXES-MADE   0 BOXES-MADE !   \ which box it is: a new one may get the same handle
CREATE BOX-TABS 24 ALLOT  BOX-TABS 24 RAM-ERASE
CREATE BOX-INPUT-STATE 24 ALLOT   \ 0 none, 1 captured, 2 waiting, 3 recovered
CREATE BOX-WAKE 24 ALLOT  BOX-WAKE 24 RAM-ERASE    \ next timer or frame tick, 0 when idle
: NO-BOX-TAB 0 ;   VARIABLE 'BOX-TAB-ID  ' NO-BOX-TAB 'BOX-TAB-ID !
: NO-BOX-STORE ( kind length box -- n ) DROP NIP -1 = IF -1 ELSE 0 THEN ;
VARIABLE 'BOX-STORE  ' NO-BOX-STORE 'BOX-STORE !
: BOX-STORE ( kind length box -- n ) 'BOX-STORE @ EXECUTE ;
: BOX#     ( box -- i | -1 ) 8 FOR R@ INSIDE# OVER = IF DROP R> 1- EXIT THEN NEXT DROP -1 ;
: BOX-SLOT     ( box -- i ) DUP BOX? IF BOX# DUP 0< IF DROP 8 THEN ELSE DROP 8 THEN ;
: BOX'S       ( box table -- a ) SWAP BOX-SLOT 4 * + ;
14 CONSTANT BOX-DAMAGE#
CREATE BOX-DAMAGE 9 BOX-DAMAGE# * ALLOT
CREATE BOX-DAMAGE-ACK 24 ALLOT
: BOX-DAMAGE@ ( box -- a ) BOX-SLOT BOX-DAMAGE# * BOX-DAMAGE + ;
: DAMAGE-FIRST ( a -- y end ) DUP @ SWAP 4 + @ ;
: DAMAGE-SECOND ( a -- y end ) C + DAMAGE-FIRST ;
: DAMAGE-TWO? ( a -- f ) 8 + @ -2 = ;
: PAGE-DAMAGE-ROWS ( box -- a | 0 )
  BOX-DAMAGE@ DUP 8 + @ DUP -1 = SWAP -2 = OR 0= IF DROP 0 THEN ;
: PAGE-DAMAGE ( box -- y end -1 | 0 ) \ the enclosing interval for readers that only need a bound
  PAGE-DAMAGE-ROWS ?DUP IF
    DUP DAMAGE-TWO? IF DUP DAMAGE-FIRST ROT DAMAGE-SECOND ROT MAX >R MIN R> ELSE DAMAGE-FIRST THEN -1
  ELSE 0 THEN ;
: PAGE-PAINTED ( revision box -- ) BOX-DAMAGE-ACK BOX'S ! ;
: BOX-WANTS ( box -- a ) BOX-SLOT 20 * BOX-WANTED + ;   : BOX-SIZE ( box -- a ) BOX-SLOT 8 * BOX-SIZES + ;
: ITS-ADDRESS ( box -- a u ) BOX-SLOT DUP 8 = IF DROP 0 0 EXIT THEN  DUP URL-ROOM * ADDRESSES +  SWAP 4 * ADDRESS# + @ ;
: NEW-BOX-SLOT ( box -- ) DUP BOX-DAMAGE@ BOX-DAMAGE# RAM-ERASE  0 OVER PAGE-PAINTED  DUP ADDRESS# BOX'S 0 SWAP !  DUP BOX-WANTS 20 RAM-ERASE  -1 OVER BOX-WANTS 10 + !  DUP BOX-SIZE 8 RAM-ERASE  DUP BOX-KEYS BOX'S 0 SWAP !  DUP BOX-TAPPED BOX'S 0 SWAP !  DUP BOX-UNDER-WAY BOX'S 0 SWAP !  DUP BOX-TABS BOX'S 0 SWAP !
  DUP BOX-INPUT-STATE BOX'S 0 SWAP !  DUP BOX-WAKE BOX'S 0 SWAP !  1 BOXES-MADE +!  BOXES-MADE @ SWAP BOX-GEN BOX'S ! ;
VARIABLE PAGE-TIME   3A98 PAGE-TIME !    \ ms a page may take for one thing; the engine stops a script after 10 s itself
VARIABLE PAGE-SAYS   10000 PAGE-SAYS !   \ bytes it may print for one
VARIABLE PAGE-HURRY   0 PAGE-HURRY !   VARIABLE PORT-HELD   0 PORT-HELD !   VARIABLE PORT-BY
: PORT-TAKE     ( -- ok? ) PAGE-HURRY @ ?DUP 0= IF PAGE-TIME @ THEN 4E20 MIN 1 MAX  HZ 3E8 / *  TICKS +  0 PAGE-HURRY !
  BEGIN PORT-HELD @ WHILE DUP TICKS - 0< IF DROP 0 EXIT THEN PAUSE REPEAT  PORT-BY !  -1 PORT-HELD ! -1 ;
: BOX-SETTLED? ( box -- f ) DUP BOX-UNDER-WAY BOX'S @ 0= IF DROP -1 EXIT THEN  PORT-BY @ OVER AWAIT-UNTIL IF BOX-UNDER-WAY BOX'S 0 SWAP ! -1 ELSE DROP 0 THEN ;
: KEEP-INPUT-REPLY ( box -- )
  >R BOX-ASKED 30 + R@ BOX-DAMAGE@ C RAM-MOVE
  BOX-ASKED R@ BOX-DAMAGE@ C + 8 RAM-MOVE
  BOX-ASKED 10 + R@ BOX-WANTS 20 RAM-MOVE
  BOX-ASKED C + @ DUP 0< OVER -1 = 0= AND IF 7FFFFFFF AND HZ 20 / MIN TICKS + 1 OR ELSE DROP 0 THEN R@ BOX-WAKE BOX'S !
  1 R> BOX-INPUT-STATE BOX'S ! ;
: TAKE-LATE-INPUT ( box -- )
  DUP BOX-INPUT-STATE BOX'S @ 2 = 0= IF DROP EXIT THEN
  DUP BOX-INPUT-STATE BOX'S 0 SWAP !
  >R R@ I-STATE @ 1 = IF
    P-ASKED BOX-ASKED 40 R@ BOX> IF
      BOX-ASKED 3C + @ -1 = IF R@ KEEP-INPUT-REPLY 3 R> BOX-INPUT-STATE BOX'S ! EXIT THEN
    THEN
  THEN R> DROP ;
: PORT-OPEN? ( box -- box f )
  PORT-TAKE 0= IF 0 EXIT THEN
  DUP BOX-SETTLED? DUP IF OVER TAKE-LATE-INPUT ELSE 0 PORT-HELD ! THEN ;
: PORT-DONE   ( i*x xt -- j*x ) CATCH  0 PORT-HELD !  THROW ;
\ Recover even when no new message is due. The port lock protects the
\ completed mailbox until its input report is captured.
: PAGE-INPUT-REPLIED? ( ms box -- f )
  DUP BOX-INPUT-STATE BOX'S @ 2 = IF
    SWAP PAGE-HURRY ! PORT-OPEN? IF 0 PORT-HELD ! ELSE DROP 0 EXIT THEN
  ELSE NIP THEN BOX-INPUT-STATE BOX'S @ 1 AND NEGATE ;
: PAGE-INPUT-LATE? ( box -- f ) BOX-INPUT-STATE BOX'S @ 3 = ;
: PAGE-INPUT-PENDING? ( box -- f ) BOX-INPUT-STATE BOX'S @ 2 = ;
: PAGE-INPUT-ACK ( box -- ) BOX-INPUT-STATE BOX'S 0 SWAP ! ;
: PAGE-WAKE-DUE? ( box -- f ) BOX-WAKE BOX'S @ ?DUP IF TICKS SWAP - 0< 0= ELSE 0 THEN ;
: BOX-ORDER    ( a u box -- ok? )
  DUP >R TELL-INSIDE 0= IF R> DROP 0 EXIT THEN  PORT-BY @ R@ AWAIT-UNTIL DUP 0= IF -1 R@ BOX-UNDER-WAY BOX'S ! THEN  R> DROP 1 = ;
: BOX-ASKS     ( a u box -- ok? ) \ BOX-ASKED goes in, the box does a u, BOX-ASKED comes back; ok if it says it is done
  DUP BOX? 0= IF DROP 2DROP 0 EXIT THEN
  >R  0 BOX-ASKED 3C + !  BOX-ASKED P-ASKED 40 R@ >BOX IF R@ BOX-ORDER ELSE 2DROP 0 THEN
  IF P-ASKED BOX-ASKED 40 R@ BOX> ELSE 0 THEN  R> DROP  IF BOX-ASKED 3C + @ -1 = ELSE 0 THEN ;
: BOX-SIZE!    ( box ok? -- ok? ) DUP IF BOX-ASKED 10 + ROT BOX-SIZE 8 RAM-MOVE ELSE NIP THEN ;
\ Math.random of a page: of the hardware if crypto.fth has a word for it, and the clock; through SHA256 if there is one, so
\ that no page learns from its seed that of the next
CREATE SEED-POOL 30 ALLOT   SEED-POOL 30 RAM-ERASE   TICKS SEED-POOL !
: SEED-MIXED    ( n -- n' ) DUP 10 RSHIFT XOR 85EBCA6B *  DUP D RSHIFT XOR C2B2AE35 *  DUP 10 RSHIFT XOR ;
: A-SEED   ( -- n )
  TICKS SEED-POOL 20 + !  0 S" 'RANDOM" FIND ?DUP IF 4 + @ EXECUTE @ ?DUP IF EXECUTE 0= IF DROP 0 THEN XOR THEN THEN SEED-POOL 24 + !
  S" SHA256" FIND ?DUP IF >R SEED-POOL 28 SEED-POOL R> 4 + @ EXECUTE  SEED-POOL 1C + @ ELSE SEED-POOL 20 + @ SEED-MIXED SEED-POOL 24 + @ XOR THEN
  0 SEED-POOL 24 + !  ?DUP 0= IF 1 THEN ;
: BOX-TRIM ( a pages box -- ok? )
  >R OVER 8000000 P-WASM WITHIN 0= IF R> DROP 2DROP 0 EXIT THEN
  2DUP C LSHIFT + P-WASM SWAP U< IF R> DROP 2DROP 0 EXIT THEN
  R> DISCARD-INSIDE ;
: WASM-GUARD-FIND S" WASM-GUARD-INSIDE" FIND DUP IF 4 + @ THEN ;  WASM-GUARD-FIND CONSTANT WASM-GUARD-XT
CREATE WG-ARGS 14 ALLOT
: BOX-WASM-GUARD ( addr unused box -- magic|0 )
  NIP WASM-GUARD-XT 0= IF 2DROP 0 EXIT THEN
  >R WG-ARGS 14 R@ BOX> 0= IF R> DROP 0 EXIT THEN
  WG-ARGS @ WG-ARGS 4 + @ WG-ARGS 8 + @ WG-ARGS C + @ WG-ARGS 10 + @
  R> WASM-GUARD-XT EXECUTE IF 57474F4B ELSE 0 THEN ;
: (PAGE-BOX) ( -- box | 0 )
  PAGE-MOULD ?DUP 0= IF 0 EXIT THEN COPY-INSIDE ?DUP 0= IF 0 EXIT THEN
  >R  R@ NEW-BOX-SLOT  ['] BOX-STORE 5 R@ PORT  ['] BOX-TRIM 6 R@ PORT  ['] BOX-WASM-GUARD 8 R@ PORT  PAGE-TIME @ R@ LIMIT-INSIDE  PAGE-SAYS @ 0 R@ BUDGET-INSIDE  ASK-FRESH A-SEED BOX-ASKED !  S" SEED-IN" R@ BOX-ASKS IF R> ELSE R> KILL-INSIDE 0 THEN ;
: PAGE-BOX ( -- box | 0 ) \ a copy of the mould, whose Math.random is not that of the others
  PORT-TAKE 0= IF 0 EXIT THEN ['] (PAGE-BOX) PORT-DONE ;
: PAGE-SIZE ( box -- w h ) BOX-SIZE DUP @ 0 MAX 4000 MIN  SWAP 4 + @ 0 MAX 100000 MIN ;
VARIABLE FONTS>   0 FONTS> !
: (FONT-INSIDE) ( a u which -- ok? )
  PAGE-MOULD ?DUP 0= IF 2DROP DROP 0 EXIT THEN >R  ASK-FRESH BOX-ASKED 8 + !  FONTS# FONTS> @ - 4 - OVER U< IF 2DROP R> DROP 0 EXIT THEN
  DUP BOX-ASKED 4 + !  FONTS> @ P-FONTS + DUP BOX-ASKED !  SWAP R@ >BOX 0= IF R> DROP 0 EXIT THEN
  BOX-ASKED 4 + @ 3 + -4 AND FONTS> +!  S" FONT-IN" R> BOX-ASKS ;
: FONT-INSIDE ( a u which -- ok? ) PORT-TAKE IF ['] (FONT-INSIDE) PORT-DONE ELSE 2DROP DROP 0 THEN ;
: (SHOW-INSIDE) ( a u zoom width box -- ok? )
  >R  ASK-FRESH BOX-ASKED 8 + !  BOX-ASKED 4 + !  PAGE-TEXT# OVER U< IF 2DROP R> DROP 0 EXIT THEN  DUP BOX-ASKED !
  P-TEXT SWAP R@ >BOX 0= IF R> DROP 0 EXIT THEN  S" PAGE-IN" R@ BOX-ASKS R> SWAP BOX-SIZE! ;
: SHOW-INSIDE ( a u zoom width box -- ok? ) PORT-OPEN? IF ['] (SHOW-INSIDE) PORT-DONE ELSE 2DROP 2DROP DROP 0 THEN ;
: SANE?    ( w h -- f ) 2DUP * 4 * TILE# 1+ U< >R  1- 3FFF U< SWAP 1- 3FFF U< AND R> AND ;     \ 1 to 4000 each
: (WAKE-PAGE) ( box -- ok? ) ASK-FRESH S" WAKE-IN" ROT BOX-ASKS IF BOX-ASKED 10 + @ 0= 0= ELSE 0 THEN ;
: WAKE-PAGE ( box -- ok? ) \ its scripts begin, after SHOW-INSIDE: domjs.fth, then those of the page. 0: it has none, or no room
  PORT-OPEN? IF ['] (WAKE-PAGE) PORT-DONE ELSE DROP 0 THEN ;
CREATE MOSTS  100000 , 1 , FF , -1 , -1 , 4 , 3 , 1 ,
: PAGE-WANTS   ( i box -- n ) \ after INPUT>: 0 where it wants to be scrolled to, -1 nowhere; 1 a field wants keys; 2 a key it did not take;
  \ 3 one more with each change; 4 ms of its clock for its next timer, -1 none; 5 GO-HOW of dom.fth; 6 REQ; 7 it wants frames
  SWAP 7 AND DUP 2 = IF DROP DUP BOX-WANTS 8 + @ IF BOX-KEYS BOX'S @ ELSE DROP 0 THEN EXIT THEN                \ only the key we gave it
  4 * DUP ROT BOX-WANTS + @  SWAP MOSTS + @  DUP -1 = IF DROP ELSE MIN -1 MAX THEN ;
: (INPUT>)  ( x y what box -- ok? )
  >R ASK-FRESH  R@ BOX-DAMAGE-ACK BOX'S @ BOX-ASKED C + !  DUP 5 = OVER 6 = OR IF TICKS R@ BOX-TAPPED BOX'S ! THEN               \ a tap, a key: the user. A finger that goes may have scrolled
  DUP 6 = IF ROT DUP R@ BOX-KEYS BOX'S ! ROT ROT ELSE 0 R@ BOX-KEYS BOX'S ! THEN
  BOX-ASKED !  BOX-ASKED 8 + !  BOX-ASKED 4 + !  S" INPUT-IN" R@ BOX-ASKS
  DUP IF R@ KEEP-INPUT-REPLY
  ELSE R@ BOX-DAMAGE@ BOX-DAMAGE# RAM-ERASE  R@ BOX-WANTS 20 RAM-ERASE  -1 R@ BOX-WANTS !
    0 R@ BOX-WAKE BOX'S !
    R@ BOX-UNDER-WAY BOX'S @ IF 2 ELSE 0 THEN R@ BOX-INPUT-STATE BOX'S !
  THEN R> DROP ;
: INPUT>   ( x y what box -- ok? ) \ what: 1 a finger comes, 2 moves, 3 goes, 5 a tap, 6 a key x, 7 scrolled to y, 8 resized to x y, 9 sync y and report without another script turn
  \ (CSS pixels, but y of 7 in pixels of the glass); 0 nothing came, only time went by. Then the page has its turn, see PAGE-WANTS
  PORT-OPEN? IF ['] (INPUT>) PORT-DONE ELSE 2DROP 2DROP 0 THEN ;
\ Only the visible page has a keyboard. Keep its keys while a previous
\ message is busy. Once submitted, a key must not be retried if its reply
\ misses the frame deadline. Preserve the original user gesture time.
CREATE PAGE-KEYS 200 ALLOT
VARIABLE KEY-HEAD  VARIABLE KEY-TAIL
: CLEAR-PAGE-KEYS 0 KEY-HEAD ! 0 KEY-TAIL ! ;
CLEAR-PAGE-KEYS
: PAGE-KEY? KEY-HEAD @ KEY-TAIL @ = 0= ;
: KEY-SLOT ( i -- p ) 3F AND 8 * PAGE-KEYS + ;
: QUEUE-PAGE-KEY ( c -- )
  KEY-TAIL @ KEY-HEAD @ - 40 U< IF
    KEY-TAIL @ KEY-SLOT DUP >R ! TICKS R> 4 + ! 1 KEY-TAIL +!
  ELSE DROP THEN ;
: (PAGE-KEY>) ( box -- replied? )
  KEY-HEAD @ KEY-SLOT DUP 4 + @ >R @ 1 KEY-HEAD +!
  SWAP >R 0 6 R@ (INPUT>) R> BOX-TAPPED BOX'S R> SWAP ! ;
: PAGE-KEY> ( box -- replied? )
  PAGE-KEY? 0= IF DROP 0 EXIT THEN
  PORT-OPEN? IF ['] (PAGE-KEY>) PORT-DONE ELSE DROP 0 THEN ;
\ A long frame may still own the port when the finger lifts. Keep the
\ release and subsequent tap in order. Only adjacent moves may coalesce.
CREATE PAGE-TOUCHES 400 ALLOT
VARIABLE TOUCH-HEAD  VARIABLE TOUCH-TAIL
: CLEAR-PAGE-TOUCHES 0 TOUCH-HEAD ! 0 TOUCH-TAIL ! ;
CLEAR-PAGE-TOUCHES
: PAGE-TOUCH? TOUCH-HEAD @ TOUCH-TAIL @ = 0= ;
: TOUCH-SLOT ( i -- p ) 3F AND 10 * PAGE-TOUCHES + ;
: MERGE-MOVE ( kind -- kind )
  DUP 2 = PAGE-TOUCH? AND IF
    TOUCH-TAIL @ 1- TOUCH-SLOT 8 + @ 2 = IF -1 TOUCH-TAIL +! THEN
  THEN ;
: QUEUE-PAGE-TOUCH ( x y kind -- )
  MERGE-MOVE
  \ Leave room for the release and tap at the end of a drag.
  TOUCH-TAIL @ TOUCH-HEAD @ - OVER 3 < IF 3E ELSE 40 THEN U< 0= IF DROP 2DROP EXIT THEN
  TOUCH-TAIL @ TOUCH-SLOT >R R@ 8 + ! R@ 4 + ! R@ ! TICKS R> C + ! 1 TOUCH-TAIL +! ;
: (PAGE-TOUCH>) ( box -- replied? )
  TOUCH-HEAD @ TOUCH-SLOT DUP C + @ >R SWAP >R
  DUP @ OVER 4 + @ ROT 8 + @ 1 TOUCH-HEAD +!
  DUP 5 = IF R@ (INPUT>) R> BOX-TAPPED BOX'S R> SWAP !
  ELSE R> (INPUT>) R> DROP THEN ;
: PAGE-TOUCH> ( box -- replied? )
  PAGE-TOUCH? 0= IF DROP 0 EXIT THEN
  PORT-OPEN? IF ['] (PAGE-TOUCH>) PORT-DONE ELSE DROP 0 THEN ;
\ --- the network, GO and LINK. The page's address is what WE noted, never what the box says. What a box says is copied, then
\ made whole against that address: only http and https, the own network only for a page that comes from there. Needs url.fth
: (PAGE-ADDRESS!) ( url u box -- ok? )
  DUP >R BOX-SLOT DUP 8 = IF R> 2DROP 2DROP 0 EXIT THEN  >R  0 R@ 4 * ADDRESS# + !  URL-PARSE 2DUP WEB? 0= IF 2DROP R> R> 2DROP 0 EXIT THEN
  R@ URL-ROOM * ADDRESSES + SWAP DUP R> 4 * ADDRESS# + !  RAM-MOVE
  'BOX-TAB-ID @ EXECUTE R@ BOX-TABS BOX'S !
  ASK-FRESH R@ ITS-ADDRESS DUP BOX-ASKED !  P-SCRIPT SWAP R@ >BOX IF S" ADDRESS-IN" R@ BOX-ASKS ELSE 0 THEN
  DUP 0= IF 0 R@ ADDRESS# BOX'S ! THEN  R> DROP ;
: PAGE-ADDRESS! ( url u box -- ok? ) \ where the page in it comes from: http or https. The box is told, for its links and
  \ document.URL, but what it makes of it is judged against ours
  PORT-OPEN? IF ['] (PAGE-ADDRESS!) PORT-DONE ELSE 2DROP DROP 0 THEN ;
VARIABLE HOME?   \ a page of the home may ask it, if the user typed the way there: HOME-OK of text.fth
: JUDGED   ( a u box -- url u | 0 0 ) \ in URL-BUF: copy it before PAUSE. Nothing is nothing, not the page itself
  OVER 0= IF DROP 2DROP 0 0 EXIT THEN  ITS-ADDRESS DUP 0= IF 2DROP 2DROP 0 0 EXIT THEN  2DUP URL-PARSE 2DROP OWN-NET? HOME-OK @ AND HOME? !
  2SWAP URL-JOIN  2DUP WEB? 0= IF 2DROP 0 0 EXIT THEN  OWN-NET? HOME? @ 0= AND IF 2DROP 0 0 THEN ;
CREATE BOX-SAID-URL URL-ROOM ALLOT   VARIABLE BOX-SAID#                                   \ the copy
: BOX-SAID     ( at box -- a u | 0 0 ) \ the text of the box at 6F00000, its length at 10 + at of BOX-ASKED
  >R  BOX-ASKED 10 + + @ DUP URL-ROOM U< 0= IF R> 2DROP 0 0 EXIT THEN  BOX-SAID# !  P-SCRIPT BOX-SAID-URL BOX-SAID# @ R> BOX> IF BOX-SAID-URL BOX-SAID# @ ELSE 0 0 THEN ;
VARIABLE GO-WAY   VARIABLE TAP-TIME   1388 TAP-TIME !     \ ms after a tap in which a script may add a page to Back
: BOX-TAPPED?  ( box -- f ) BOX-TAPPED BOX'S DUP @ DUP IF TICKS SWAP - TAP-TIME @ HZ 3E8 / * U< ELSE NIP EXIT THEN  0 ROT ! ;    \ once
\ A form is a separate navigation kind. A normal location change cannot
\ replay the last body. Consume one user gesture and copy bounded bytes.
2000 BUFFER POST-BYTES VARIABLE POST-COUNT
: POST-CLEAR POST-BYTES 2000 RAM-ERASE 0 POST-COUNT ! ;
: BOX-FORM ( box -- url u how )
  POST-CLEAR DUP BOX-TAPPED? 0= IF DROP 0 0 -1 EXIT THEN
  4 OVER BOX-SAID ROT >R R@ JUDGED DUP 0= IF R> DROP -1 EXIT THEN
  BOX-ASKED 18 + @ DUP 1 2000 WITHIN 0= IF DROP R> DROP 2DROP 0 0 -1 EXIT THEN
  DUP POST-COUNT ! P-SCRIPT 2000 + SWAP POST-BYTES SWAP R> BOX> IF 4 ELSE POST-CLEAR 2DROP 0 0 -1 THEN ;
: (GO>)    ( box -- url u how | 0 0 -1 )
  >R  ASK-FRESH S" GO-OUT" R@ BOX-ASKS 0= IF R> DROP 0 0 -1 EXIT THEN  BOX-ASKED 10 + @ DUP GO-WAY !  DUP 4 = IF DROP R> BOX-FORM EXIT THEN 0 4 WITHIN 0= IF R> DROP 0 0 -1 EXIT THEN
  GO-WAY @ 0= IF R@ BOX-TAPPED? 0= IF 1 GO-WAY ! THEN THEN                     \ without the user it takes the place of this page
  GO-WAY @ 2 < 0= IF R> DROP 0 0 GO-WAY @ EXIT THEN  4 R@ BOX-SAID R> JUDGED  DUP IF GO-WAY @ ELSE -1 THEN ;
: GO>      ( box -- url u how | 0 0 -1 ) \ where a script wants the page to go: how 0 another page, 1 instead of this one, 2 this one
  \ again (url u is 0 0 then), 3 the one before. The bar shows url u, and we load that, not what the box says. 0 only after a tap
  PORT-OPEN? IF ['] (GO>) PORT-DONE ELSE DROP 0 0 -1 THEN ;
: (LINK>)  ( x y box -- url u | 0 0 ) >R ASK-FRESH BOX-ASKED 4 + ! BOX-ASKED !  S" LINK-IN" R@ BOX-ASKS 0= IF R> DROP 0 0 EXIT THEN  4 R@ BOX-SAID R> JUDGED ;
: LINK>    ( x y box -- url u | 0 0 ) \ the link at x y of the page, in pixels of it; <base> is not asked
  PORT-OPEN? IF ['] (LINK>) PORT-DONE ELSE DROP 2DROP 0 0 THEN ;
VARIABLE GET-HOME   : NET-GET ( url u -- a u code end u ) GET-HOME @ OUT-GET ;     \ see ownnet.fth
VARIABLE 'BOX-GET   ' NET-GET 'BOX-GET !   \ ( url u -- a u code end u ) of the network: GET, no cookies; code 0 if there is nothing.
\ Another must ask as OUT-GET does: of each address a redirect leads to before it goes there, of what the name server answers
\ One GET> at a time, GETTING: what it keeps here is its own while it waits for the network, without the lock of the ports
CREATE GET-URL URL-ROOM ALLOT   VARIABLE GET#   VARIABLE GET-HOW   CREATE GET-END URL-ROOM ALLOT   VARIABLE GET-END#
VARIABLE GET-BUSY   0 GET-BUSY !   VARIABLE GET-BOX   VARIABLE GET-GEN   VARIABLE GET-CODE
: ASKS-GET? ( box -- f ) \ is what it wants a GET that may go out? Then its address is in GET-URL
  >R  ASK-FRESH S" REQ-OUT" R@ BOX-ASKS 0= IF R> DROP 0 EXIT THEN  BOX-ASKED 10 + @ DUP GET-HOW !  1 3 WITHIN 0= IF R> DROP 0 EXIT THEN
  BOX-ASKED 14 + @ 3 = 0= IF R> DROP 0 EXIT THEN  BOX-ASKED 20 + S" GET" SAME? 0= IF R> DROP 0 EXIT THEN
  8 R@ BOX-SAID R> JUDGED DUP GET# !  GET-URL SWAP RAM-MOVE  HOME? @ GET-HOME !  GET# @ 0= 0= ;
CREATE END-SITE 100 ALLOT   VARIABLE END-SITE#
: SAME-SITE? ( a u a u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: MAY-READ? ( box -- f ) \ may a fetch read what came from GET-END? Only if that is of the page's own origin. Scripts may run
  \ whatever they come from: their text lies in the box. Harmless only while no request carries cookies, see ISOLATION.md
  GET-HOW @ 1 = 0= IF DROP -1 EXIT THEN  >R  GET-END GET-END# @ URL-PARSE NIP 0= URL-WEB? 0= OR IF R> DROP 0 EXIT THEN
  URL-SECURE? URL-SITE DUP FF > IF 2DROP DROP R> DROP 0 EXIT THEN  DUP END-SITE# ! END-SITE SWAP RAM-MOVE
  R> ITS-ADDRESS URL-PARSE NIP 0= IF DROP 0 EXIT THEN  URL-SECURE? =  URL-SITE END-SITE END-SITE# @ SAME-SITE? AND ;
\ The returned offset is untrusted. Confine the entire write to the JS heap.
\ The port stays held between reservation, copy and delivery.
: BODY> ( a u box -- ok? )
  >R DUP ANSWER-LIMIT SWAP U< IF
    GET-HOW @ 1 = 0= OVER FETCH-LIMIT SWAP U< OR IF 2DROP R> DROP 0 EXIT THEN
    ASK-FRESH DUP BOX-ASKED 4 + ! S" RESERVE-IN" R@ BOX-ASKS 0= IF 2DROP R> DROP 0 EXIT THEN
    BOX-ASKED 10 + @ 2DUP + P-WASM SWAP U< OVER 8000000 P-WASM WITHIN 0= OR IF
      DROP 2DROP R> DROP 0 EXIT THEN
  ELSE P-SCRIPT 2000 + THEN
  SWAP R> >BOX ;
: ANSWERS> ( a u box -- ok? ) \ the answer GET-CODE a u from GET-END, judged, into the box: the one that asked, not a newer one
  DUP BOX-GEN BOX'S @ GET-GEN @ = 0= IF DROP 2DROP 0 EXIT THEN  >R  GET-END GET-END# @ R@ JUDGED NIP 0= IF 2DROP 0 0  0 GET-CODE !  0 GET-END# ! THEN        \ led into the home: nothing comes in
  R@ MAY-READ? 0= IF 2DROP 0 0  0 GET-CODE !  0 GET-END# ! THEN
  DUP IF 2DUP R@ BODY> 0= IF 2DROP 0 0 0 GET-CODE ! THEN THEN NIP
  ASK-FRESH GET-CODE @ BOX-ASKED ! DUP BOX-ASKED 4 + ! ANSWER-LIMIT SWAP U< BOX-ASKED C + !
  GET-END# @ BOX-ASKED 8 + ! GET-END P-SCRIPT GET-END# @ R@ >BOX DROP
  S" ANSWER-IN" R> BOX-ASKS ;
: (GET>)   ( box -- ok? )
  DUP GET-BOX !  DUP BOX-GEN BOX'S @ GET-GEN !  PORT-OPEN? 0= IF DROP 0 EXIT THEN  ['] ASKS-GET? PORT-DONE  'BOX-GET @ AND IF GET-URL GET# @ 'BOX-GET @ EXECUTE ELSE 0 0 0 0 0 THEN
  DUP URL-ROOM U< 0= IF 2DROP 0 0 THEN  DUP GET-END# !  GET-END SWAP RAM-MOVE  GET-CODE !  0 MAX
  GET-BOX @ PORT-OPEN? IF ['] ANSWERS> PORT-DONE ELSE DROP 2DROP 0 THEN ;
: GET>     ( box -- ok? ) \ the request a page waits for: judged, asked with 'BOX-GET, the answer in, and the page's turn
  BEGIN GET-BUSY @ WHILE PAUSE REPEAT  -1 GET-BUSY !  ['] (GET>) CATCH  0 GET-BUSY !  THROW ;
: (SCRIPT>) ( a u box -- ok? )
  >R  PAGE-TEXT# OVER U< IF 2DROP R> DROP 0 EXIT THEN  ASK-FRESH DUP BOX-ASKED !  P-SCRIPT SWAP R@ >BOX 0= IF R> DROP 0 EXIT THEN  S" SCRIPT-IN" R> BOX-ASKS ;
: SCRIPT>  ( a u box -- ok? ) \ runs a script in the page; what it prints is printed, with the box's name if it has one
  PORT-OPEN? IF ['] (SCRIPT>) PORT-DONE ELSE 2DROP DROP 0 THEN ;
VARIABLE T-TO   VARIABLE T-LINE   VARIABLE T-BOX   VARIABLE T-ROW   VARIABLE T-ROWS     \ ours, under the lock: what comes back is not used
: (TILE>)  ( x y w h to line box -- ok? )
  T-BOX ! T-LINE ! T-TO !  2DUP SANE? 0= IF 2DROP 2DROP 0 EXIT THEN  ASK-FRESH DUP T-ROWS ! BOX-ASKED 0C + !  DUP 4 * T-ROW ! BOX-ASKED 8 + !
  BOX-ASKED 4 + ! BOX-ASKED !  S" TILE-IN" T-BOX @ BOX-ASKS 0= IF 0 EXIT THEN
  T-BOX @ -1 BOX-SIZE! DROP
  \ Packed GPU tiles need one checked copy. Cropped and padded targets still use their own stride.
  T-LINE @ T-ROW @ = IF P-TILE T-TO @ T-ROW @ T-ROWS @ * T-BOX @ BOX> EXIT THEN
  P-TILE  T-ROWS @ FOR  DUP T-TO @ T-ROW @ T-BOX @ BOX> 0= IF R> 2DROP 0 EXIT THEN  T-ROW @ +  T-LINE @ T-TO +!  NEXT  DROP -1 ;
: TILE>    ( x y w h to line box -- ok? ) PORT-OPEN? IF ['] (TILE>) PORT-DONE ELSE 2DROP 2DROP 2DROP DROP 0 THEN ;
