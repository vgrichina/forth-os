\ boxview.fth: the scripts of a page of the network run only in a box of pageinside.fth, and view.fth shows it. With
\ SCRIPTS 2 such a page is laid out and painted here first, as if it had no scripts; meanwhile a task makes its box. Then
\ the box paints it, in strips or tiles through TILE>, and fingers, keys and scrolling go in through INPUT>. No port call
\ normally takes more of the viewer's turn than FRAME-MS. Late tiles keep their previous pixels and are painted again once
\ it answers. The address bar, Back and Close are ours, and work while a box hangs; when it dies we paint the page again.
\ Not yet: a page that keeps a finger, another zoom.
\ After domout.fth, pageinside.fth and view.fth (tiles.fth, if it is there).
HEX  NATIVE-OFF
VARIABLE VIEW-BOX   0 VIEW-BOX !      \ the box that paints the page on the glass; 0: we do
VARIABLE ON-DOC   VARIABLE ON-ZOOM     \ DOC# of that page, and ZOOM: at another we paint it
VARIABLE APP-DOC   -1 APP-DOC !      \ only the HTTPS document explicitly selected in the drawer
VARIABLE BOX-FOR   -1 BOX-FOR !       \ DOC# of the page that the task BOX-MAKER makes a box for; -1: none
VARIABLE NEW-BOX    0 NEW-BOX !       \ what it made, and for which DOC#
VARIABLE NEW-DOC   VARIABLE NEW-ZOOM   \ and the zoom it laid the page out at
VARIABLE MAKER#     0 MAKER# !
VARIABLE FRAME-MS   10 FRAME-MS !     \ 16 ms
VARIABLE BOX-LATE   0 BOX-LATE !      \ something was not painted in time
VARIABLE BOX-PRESSED   0 BOX-PRESSED !
VARIABLE BOX-TOLD-Y   VARIABLE BOX-SYNC   VARIABLE BOX-DEFER   VARIABLE BOX-TURN-AT   VARIABLE BOX-EDITS   VARIABLE BOX-HAS   VARIABLE BOX-WANT#   VARIABLE GOT-AT
VARIABLE OUR-W   VARIABLE OUR-H       \ the size of the page as we laid it out
: QUICK     ( -- ) FRAME-MS @ PAGE-HURRY ! ;
: BOXED?    ( -- f ) VIEW-BOX @ 0= 0=  DOC# @ ON-DOC @ = AND  ZOOM @ ON-ZOOM @ = AND ;

\ --- storage requests from a box: the address and tab are ours; only bounded data is copied ---
VARIABLE STORE-BOX   VARIABLE STORE-BOX#   VARIABLE STORE-BOX-KIND
: STORE-BOX-DENIED ( -- n ) STORE-BOX# @ -1 = IF -1 ELSE 0 THEN ;
: STORE-BOX-PORT ( kind length box -- n )
  STORE-BOX ! STORE-BOX# ! STORE-BOX-KIND !
  STORE-BOX-KIND @ 1 U> STORE-INIT 0= OR IF STORE-BOX-DENIED EXIT THEN
  STORE-BOX @ ITS-ADDRESS STORE-CHOOSE STORE-ORIGIN# @ 0= IF STORE-BOX-DENIED EXIT THEN
  STORE-BOX-KIND @ IF STORE-BOX @ BOX-TABS BOX'S @ DUP 0= IF DROP STORE-BOX-DENIED EXIT THEN ELSE 0 THEN STORE-SCOPE !
  STORE-BOX# @ -1 = IF
    STORE-SCOPE @ STORE-FIND ?DUP IF STORE-DATA ELSE S" []" THEN
    DUP >R P-STORAGE SWAP STORE-BOX @ >BOX IF R> ELSE R> DROP -1 THEN EXIT THEN
  STORE-BOX# @ DUP STORE-LIMIT U> IF DROP 0 EXIT THEN
  P-STORAGE STORE-SCRATCH ROT STORE-BOX @ BOX> IF
    STORE-SCRATCH STORE-BOX# @ STORE-SCOPE @ STORE-SAVE ELSE 0 THEN
  STORE-SCRATCH STORE-BOX# @ RAM-ERASE ;
' TAB-ID 'BOX-TAB-ID !   ' STORE-BOX-PORT 'BOX-STORE !

\ --- its pixels: as PAINT-TO, in pieces as large as TILE# ---
NATIVE-ON
: WHITE     ( a line w h -- ) DUP 1 < IF 2DROP 2DROP EXIT THEN
  FOR >R OVER R@ FOR -1 OVER ! 4 + NEXT DROP  SWAP OVER + SWAP  R> NEXT 2DROP DROP ;
NATIVE-OFF
VARIABLE B-A   VARIABLE B-LINE   VARIABLE B-W   VARIABLE B-X   VARIABLE B-Y   VARIABLE BOX-PAINTING   0 BOX-PAINTING !
CREATE LATE-ROWS 10 ALLOT
: LATE-TOP LATE-ROWS ;   : LATE-END LATE-ROWS 4 + ;
: MISSED-ROWS ( y h -- )
  BOX-LATE @ 0= IF LATE-ROWS 10 ERASE THEN
  OVER + LATE-ROWS DAMAGE-ADD -1 BOX-LATE ! ;
: STRIP-TIME ( -- ) \ A Run app canvas blit may need several frames. Keep input on the usual deadline.
  QUICK APP-DOC @ DOC# @ = IF PAGE-HURRY @ 80 MAX PAGE-HURRY ! THEN ;
: STRIP-ROWS ( width -- rows )
  \ Amortize the page-box turn over more rows while retaining input checks between strips.
  4 * APP-DOC @ DOC# @ = IF 80000 ELSE TILE# THEN SWAP / 1 MAX ;
: BOX-STRIP ( n -- ) \ n lines of the page at B-X B-Y, to B-A
  BOX-LATE @ 0= IF DUP >R B-X @ B-Y @ B-W @ R> B-A @ B-LINE @ STRIP-TIME VIEW-BOX @ TILE> IF DROP EXIT THEN THEN
  B-Y @ OVER MISSED-ROWS
  B-A @ OLD-TILE-AT @ = IF DROP EXIT THEN
  >R B-A @ B-LINE @ B-W @ R> WHITE ;
: (BOX-PAINT) ( a line w h x y -- )
  B-Y ! B-X ! >R B-W ! B-LINE ! B-A ! R>
  BEGIN DUP 0 > WHILE  B-W @ STRIP-ROWS OVER MIN  DUP BOX-STRIP  DUP B-Y +!  DUP B-LINE @ * B-A +!  -
    DUP IF APP-DOC @ DOC# @ = IF CANVAS-FINGER-TURN THEN THEN
  REPEAT DROP ;
: BOX-PAINT ( a line w h x y -- ) \ in 'PAINT-TO while a box paints. One at a time: another, in a PAUSE of it, is white
  BOXED? 0= IF PAINT-TO EXIT THEN
  BOX-PAINTING @ IF NIP OVER MISSED-ROWS WHITE EXIT THEN
  -1 BOX-PAINTING !  ['] (BOX-PAINT) CATCH  0 BOX-PAINTING !  THROW ;
: ALL-ANEW  ( -- ) 0 PAGE-H 'REDRAW @ EXECUTE  -1 MORE ! ;

\ Only host-decoded img and CSS background-image records of this tree cross the
\ boundary. Host addresses never come from the page. Pool compaction changes the
\ relative pixel offsets.
CREATE SENT-IMAGES 1000 ALLOT   VARIABLE SENT-REVISION
VARIABLE SEND-RECORD   VARIABLE SEND-BOX   VARIABLE SENT-SIZE   VARIABLE SEND-KEY
: SEND-IMAGE ( e rec -- )
  SEND-RECORD !
  DUP >IMAGE-TREE @ PAGE-NOW = OVER >PIXELS @ 0= 0= AND IF DUP >NODE @ IMAGE-KEY ELSE 0 THEN
  DUP SEND-KEY !
  DUP 0= IF 2DROP SEND-RECORD @ 20 ERASE EXIT THEN
  SEND-RECORD @ @ = OVER >PIXELS @ IMAGE-BASE - P-BITMAPS + SEND-RECORD @ 4 + @ = AND
  OVER IMAGE-W @ SEND-RECORD @ 8 + @ = AND OVER >H @ SEND-RECORD @ C + @ = AND IF DROP EXIT THEN
  DUP >PIXELS @ IMAGE-BASE - DUP POOL# AFF000 MIN U< 0= IF 2DROP SEND-RECORD @ 20 ERASE EXIT THEN
  OVER IMAGE-W @ 1 4001 WITHIN 0= IF 2DROP SEND-RECORD @ 20 ERASE EXIT THEN
  OVER >H @ 1 4001 WITHIN 0= IF 2DROP SEND-RECORD @ 20 ERASE EXIT THEN
  OVER IMAGE-W @ 2 LSHIFT ROT DUP >H @ ROT * SWAP >R
  2DUP + POOL# AFF000 MIN U> IF R> DROP 2DROP SEND-RECORD @ 20 ERASE EXIT THEN
  OVER P-BITMAPS + R@ >PIXELS @ SWAP ROT SEND-BOX @ >BOX 0= IF R> 2DROP SEND-RECORD @ 20 ERASE EXIT THEN
  P-BITMAPS + SEND-RECORD @ 4 + !  SEND-KEY @ SEND-RECORD @ !
  R@ IMAGE-W @ SEND-RECORD @ 8 + !  R@ >H @ SEND-RECORD @ C + !
  R@ >W0 @ SEND-RECORD @ 10 + !  R@ >H0 @ SEND-RECORD @ 14 + !
  R> >ASKED @ PAGE-NOW = IF -1 SENT-SIZE ! THEN ;
: SEND-IMAGES ( box -- ok? )
  SEND-BOX !  0 SENT-SIZE !
  #PICTURES @ 80 MIN FOR R@ 1- DUP IMAGE-SLOT SWAP 20 * SENT-IMAGES + SEND-IMAGE NEXT
  SENT-SIZE @ SENT-IMAGES 18 + !
  SENT-IMAGES P-IMAGES 1000 SEND-BOX @ >BOX ;
\ --- direct GPU 2D canvas bridge to gltiles.fth (optional: no-op without GPU tiles) ---
6B00900 CONSTANT P-C2D-MBOX
6B00940 CONSTANT P-C2D-ALLOW
6B00944 CONSTANT P-C2D-OVER-MODE
VARIABLE B-C2D-FLAG
VARIABLE B-C2D-MODE
VARIABLE B-C2D-NEW     0 B-C2D-NEW !
VARIABLE 'B-C2D-SYNC   0 'B-C2D-SYNC !
VARIABLE 'B-C2D-OFF    0 'B-C2D-OFF !
VARIABLE 'B-C2D-READY? 0 'B-C2D-READY? !
VARIABLE B-OV-X  VARIABLE B-OV-Y  VARIABLE B-OV-W  VARIABLE B-OV-H
VARIABLE B-OV-TO VARIABLE B-OV-LINE
: B-C2D-READ ( src dst len -- ok? )
  BOXED? 0= IF 2DROP DROP 0 EXIT THEN
  VIEW-BOX @ PAGE-INPUT-PENDING? PORT-HELD @ OR IF 2DROP DROP 0 EXIT THEN
  VIEW-BOX @ BOX> ;
: B-C2D-ALLOW ( flag -- ok? )
  BOXED? 0= IF DROP 0 EXIT THEN
  VIEW-BOX @ PAGE-INPUT-PENDING? PORT-HELD @ OR IF DROP 0 EXIT THEN
  B-C2D-FLAG !  B-C2D-FLAG P-C2D-ALLOW 4 VIEW-BOX @ >BOX ;
: B-C2D-SET-MODE ( mode -- ok? )
  B-C2D-MODE !  B-C2D-MODE P-C2D-OVER-MODE 4 VIEW-BOX @ >BOX ;
: (B-C2D-OVER) ( -- ok? )
  B-OV-X @ B-OV-Y @ B-OV-W @ B-OV-H @ B-OV-TO @ B-OV-LINE @
  STRIP-TIME PAGE-HURRY @ 40 MAX PAGE-HURRY !  VIEW-BOX @ TILE> ;
: B-C2D-OVER ( x y w h to line mode -- ok? )
  BOXED? 0= IF DROP 2DROP 2DROP 2DROP 0 EXIT THEN
  VIEW-BOX @ PAGE-INPUT-PENDING? PORT-HELD @ OR BOX-PAINTING @ OR IF DROP 2DROP 2DROP 2DROP 0 EXIT THEN
  >R B-OV-LINE ! B-OV-TO ! B-OV-H ! B-OV-W ! B-OV-Y ! B-OV-X ! R>
  B-C2D-SET-MODE 0= IF 0 EXIT THEN
  ['] (B-C2D-OVER) CATCH
  0 B-C2D-SET-MODE DROP
  IF 0 THEN ;
: B-C2D-SYNC ( -- )
  0 B-C2D-NEW !
  'B-C2D-SYNC @ ?DUP IF MORE @ >R  P-C2D-MBOX SWAP EXECUTE  R> 0= MORE @ AND B-C2D-NEW ! THEN ;
: B-C2D-OFF  ( -- ) 'B-C2D-OFF @ ?DUP IF EXECUTE THEN ;

: ?BOX-IMAGES ( -- )
  LOADER# @ IMAGE-REVISION @ SENT-REVISION @ = OR IF EXIT THEN
  QUICK VIEW-BOX @ PORT-OPEN? 0= IF DROP EXIT THEN
  ['] SEND-IMAGES PORT-DONE IF IMAGE-REVISION @ SENT-REVISION ! 0 B-C2D-ALLOW DROP B-C2D-OFF ALL-ANEW THEN ;

\ --- on and off ---
: BOX-SIZE-IN ( -- ) VIEW-BOX @ PAGE-SIZE  DUP IF PAGE-END ! WIDEST ! KEEP-IN ELSE 2DROP THEN ;
: BOX-ON    ( box zoom -- ) \ the zoom it was made at: at another we paint
  B-C2D-OFF  CLEAR-PAGE-KEYS CLEAR-PAGE-TOUCHES  0 BOX-PRESSED !
  SENT-IMAGES 1000 ERASE -1 SENT-REVISION !
  ON-ZOOM !  VIEW-BOX !  DOC# @ ON-DOC !  PAGE-W OUR-W !  PAGE-H OUR-H !  0 BOX-TOLD-Y !  0 BOX-SYNC !  0 BOX-DEFER !  0 BOX-EDITS !  0 BOX-LATE !  0 BOX-HAS !
  0 BOX-WANT# !  0 GOT-AT !  TICKS BOX-TURN-AT !  ['] BOX-PAINT 'PAINT-TO !  0 #STUCK !  BOX-SIZE-IN  B-C2D-SYNC  ALL-ANEW ;
VARIABLE BOX-FOCUS-DUE
: BOX-FOCUS? ( -- f ) 1 VIEW-BOX @ PAGE-WANTS 0= 0= ;
: BOX-KEYS-OFF ( -- ) CLEAR-PAGE-KEYS 0 BOX-FOCUS-DUE ! TYPING @ 2 = IF 0 TYPED-N ! 0 TYPING ! CHANGED-BAR KEEP-IN THEN ;
VARIABLE 'APP-DRAWERS  0 'APP-DRAWERS !    \ ( box -- ) optionally install the isolated GPU client
VARIABLE 'APP-CLOSE    0 'APP-CLOSE !      \ release host graphics before the script arena is reused
: BOX-OFF   ( -- ) \ its page is gone, or the viewer
  B-C2D-OFF  'APP-CLOSE @ ?DUP IF EXECUTE THEN
  -1 BOX-FOR !  NEW-BOX @ ?DUP IF 0 NEW-BOX ! KILL-INSIDE THEN
  VIEW-BOX @ ?DUP IF BOX-KEYS-OFF 0 VIEW-BOX !  KILL-INSIDE  ['] PAINT-TO 'PAINT-TO ! THEN ;
: BOX-GONE  ( -- ) \ it died, or hangs for good: we paint the page we laid out
  DOC# @ ON-DOC @ =  BOX-OFF  IF OUR-W @ WIDEST !  OUR-H @ PAGE-END !  KEEP-IN  1 PAGE# +!  ALL-ANEW THEN ;

\ --- the task that makes one: the mould once, a copy, the page's address and text, its scripts awake, the glass ---
VARIABLE M-DOC   VARIABLE M-ZOOM   VARIABLE M-BOX   VARIABLE NO-MOULD   0 NO-MOULD !     \ it could not be made: no more tries
: STILL?    ( -- f ) M-DOC @ BOX-FOR @ =  M-DOC @ DOC# @ = AND ;
: MAKE-ONE  ( -- )
  0 M-BOX !  BOX-FOR @ M-DOC !  NO-MOULD @ IF 0 ELSE PAGE-MOULD DUP 0= NO-MOULD ! THEN  IF PAGE-BOX ELSE 0 THEN  DUP M-BOX !  DUP IF DROP
    M-DOC @ APP-DOC @ = IF
      186A0 M-BOX @ LIMIT-INSIDE  S" HEX 15F90 SPENT !" M-BOX @ GIVE
      STILL? IF 'APP-DRAWERS @ ?DUP IF M-BOX @ SWAP EXECUTE THEN THEN
    THEN
    STILL? IF 'B-C2D-READY? @ ?DUP IF EXECUTE IF S" HEX 6B00900 2D-DIR-ON" M-BOX @ GIVE THEN THEN THEN
    STILL? IF PAGE-ADDRESS M-BOX @ PAGE-ADDRESS! ELSE 0 THEN
    STILL? AND IF 3 PAGE'S @ 4 PAGE'S @ ZOOM @ DUP M-ZOOM ! GLASS-W USUAL / M-BOX @ SHOW-INSIDE ELSE 0 THEN
    STILL? AND IF M-BOX @ WAKE-PAGE ELSE 0 THEN
    STILL? AND IF GLASS-W USUAL / WINDOW-H 8 M-BOX @ INPUT> ELSE 0 THEN
    STILL? AND THEN
  IF NEW-BOX @ ?DUP IF KILL-INSIDE THEN  M-DOC @ NEW-DOC !  M-ZOOM @ NEW-ZOOM !  M-BOX @ NEW-BOX !  -1 BOX-FOR ! EXIT THEN
  M-BOX @ ?DUP IF KILL-INSIDE THEN  M-DOC @ BOX-FOR @ = IF -1 BOX-FOR ! THEN ;
: BOX-MAKER ( -- ) BEGIN BOX-FOR @ -1 = 0= WHILE ['] MAKE-ONE CATCH IF M-BOX @ ?DUP IF KILL-INSIDE THEN  -1 BOX-FOR !  -1 NO-MOULD ! THEN REPEAT ;
: BOX-WANTED? ( -- f ) \ SCRIPTS 2, a page of the network, and it needs scripts or form controls
  JS-ROOM @ 0= THE-PAGE @ NO-PAGE = OR IF 0 EXIT THEN
  PAGE-ADDRESS OWN-DISK? IF 0 EXIT THEN
  SCRIPTS @ 2 = APP-DOC @ DOC# @ = OR 0= IF SCRIPTS @ 1 = LOGIN-LEN @ 0= 0= AND 0= IF 0 EXIT THEN
    PAGE-ADDRESS POST-ALLOWED? 0= IF 0 EXIT THEN THEN
  T form FIRST-OF IF -1 ELSE HAS-SCRIPTS? THEN ;
VARIABLE BOX-DOC   -1 BOX-DOC !
\ Bind confirmation to the document the browser named, even if a page navigates.
VARIABLE SITE-DOC  -1 SITE-DOC !
: SITE-READY? ( -- f )
  SCRIPTS @ 1 3 WITHIN JS-ROOM @ 0= 0= AND VIEW-IN-TURN? 0= AND 0= IF 0 EXIT THEN
  PAGE-ADDRESS URL-PARSE NIP 0= IF 0 EXIT THEN URL-SECURE? URL-SITE NIP 1 19 WITHIN AND ;
: SITE-MENU ( -- )
  S" Site login (experimental)" DRAWER-HEAD -1 SITE-DOC !
  LOGIN-LEN @ IF
    LOGIN-HOST LOGIN-LEN @ 18 MIN 0 DRAWER-ROW
    S" Clears login cookies only" 1 DRAWER-ROW S" Site data stays in RAM" 2 DRAWER-ROW
    S" Clear login" 0 THIRD-KEY
  ELSE SITE-READY? IF
    DOC# @ SITE-DOC ! URL-SITE 0 DRAWER-ROW
    S" Allow scripts in a box," 1 DRAWER-ROW S" forms and RAM cookies?" 2 DRAWER-ROW
    S" App: scripts only, 90s" 3 DRAWER-ROW S" Allow" 0 THIRD-KEY S" Run app" 1 THIRD-KEY
  ELSE S" Open an HTTPS site first" 0 DRAWER-ROW THEN THEN
  S" Cancel" 2 THIRD-KEY ;
: SITE-TAP ( x i -- )
  4 = 0= IF DROP EXIT THEN SHUT-DRAWER
  DUP 2D0 U< 0= VIEW-IN-TURN? OR IF DROP EXIT THEN
  168 < 0= IF
    LOGIN-LEN @ IF EXIT THEN
    SITE-DOC @ DOC# @ = SITE-READY? AND IF DOC# @ APP-DOC ! -1 BOX-DOC ! THEN EXIT
  THEN
  LOGIN-LEN @ IF FORGET-LOGIN ELSE
    SITE-DOC @ DOC# @ = 0= IF EXIT THEN SITE-READY? 0= IF EXIT THEN
    PAGE-ADDRESS LOGIN-SITE 0= IF EXIT THEN THEN
  -1 BOX-DOC ! ;
' SITE-MENU 'SITE-MENU !  ' SITE-TAP 'SITE-TAP !
: ?BOX-PAGE ( -- ) \ another page: its box, if it is to have one
  DOC# @ BOX-DOC SAME! IF EXIT THEN  BOX-OFF  BOX-WANTED? 0= IF EXIT THEN
  \ A cached host bitmap from another document must never enter this box.
  \ Ask for it afresh if this page also uses it.
  #PICTURES @ FOR R@ 1- IMAGE-SLOT DUP >IMAGE-TREE @ PAGE-NOW = IF DROP ELSE
    0 OVER >PIXELS !  0 SWAP >STATE ! THEN NEXT
  DOC# @ BOX-FOR !  MAKER# @ TASK? 0= IF ['] BOX-MAKER S" box maker" RUN-TASK MAKER# ! THEN ;

\ --- its turn: what we tell it, and what it wants ---
: BOX-INPUT ( x y what -- ok? ) QUICK VIEW-BOX @ INPUT> DUP IF 1 BOX-WANT# +! THEN ;

: SUBMIT-BOX ( a u -- )
  DUP POST-TARGET# ! POST-TARGET SWAP MOVE
  VIEW-BOX @ ITS-ADDRESS POST-ALLOWED? POST-TARGET POST-TARGET# @ POST-ALLOWED? AND
  POST-BYTES POST-COUNT @ LOGIN-CLEAN? AND IF
    POST-BYTES FORM-AT ! POST-COUNT @ FORM-COUNT ! 0 POST-COUNT !
    NO-LOADER POST-TARGET POST-TARGET# @ ['] POST-OPEN OPEN-WITH EXIT THEN
  POST-CLEAR S" Forms require the selected HTTPS login site" FORM-NOTE 2 NOTICE ! ;

: BOX-GO    ( -- ) \ where it sends the page, as GO> has judged it; as domout's GO-THERE
  QUICK VIEW-BOX @ GO>  DUP 4 = IF DROP SUBMIT-BOX EXIT THEN DUP 3 = IF DROP 2DROP STEP-BACK EXIT THEN  0< OVER 0= OR IF 2DROP EXIT THEN
  URL-PARSE DUP 0= IF 2DROP EXIT THEN  2DUP OWN-DISK? IF 2DROP EXIT THEN  NO-LOADER ['] OPEN-URL OPEN-WITH ;
VARIABLE GETTER
: BOX-NET-GET ( url u -- a u code end u )
  GET-HOME @ JS-AT @ 0= JS-ROOM @ NET-ROOM U< OR IF OUT-GET EXIT THEN
  \ Only the isolated app uses the loader here. The host JS arena is
  \ dormant and ends before persistent storage and the network scratch.
  GET-HOW @ 1 = APP-DOC @ DOC# @ = AND AWAKE @ 0= AND
  JS-ROOM @ NET-ROOM STORE-ROOM + STORE-LIMIT + FETCH-LIMIT + U< 0= AND IF
    JS-AT @ FETCH-LIMIT OUT-GET-IN EXIT THEN
  REQ-TEXT-AT ANSWER-LIMIT OUT-GET-IN ;           \ reserved host network scratch, as much as the box can receive
' BOX-NET-GET 'BOX-GET !
: BOX-GETS  ( -- ) GETTER @ GET> DROP ;
: GOT       ( -- ) BOX-WANT# @ GOT-AT ! ;
: ?BOX-GET  ( -- ) \ a request: a task asks, as LOADER#; then it waits for a new turn of the box
  LOADER# @ IF EXIT THEN  BOX-WANT# @ GOT-AT @ = IF EXIT THEN  6 VIEW-BOX @ PAGE-WANTS 1 = 0= IF EXIT THEN
  VIEW-BOX @ GETTER !  ['] GOT 'LOADED !  ['] BOX-GETS S" box request" RUN-TASK DUP LOADER# !  0= IF GOT THEN ;
: REDRAW-ROWS ( y end -- )
  2DUP < IF OVER - 'REDRAW @ EXECUTE ELSE 2DROP THEN ;
: BOX-RETRY ( -- )
  BOX-LATE @ IF
    LATE-ROWS DAMAGE-FIRST LATE-ROWS 8 + DAMAGE-FIRST
    0 BOX-LATE ! >R >R REDRAW-ROWS R> R> REDRAW-ROWS -1 MORE !
  THEN ;
: VALID-ROWS? ( y end -- f ) OVER 0< 0= OVER PAGE-H > 0= AND >R < R> AND ;
: BOX-DIRTY-ROWS ( -- handled? )
  VIEW-BOX @ PAGE-DAMAGE-ROWS ?DUP 0= IF 0 EXIT THEN >R
  R@ DAMAGE-FIRST 2DUP VALID-ROWS? 0= IF 2DROP R> DROP 0 EXIT THEN
  R@ DAMAGE-TWO? IF
    R@ DAMAGE-SECOND 2DUP VALID-ROWS? 0= IF 2DROP 2DROP R> DROP 0 EXIT THEN
    >R >R OVER - MISSED-ROWS R> R>
  THEN
  OVER - MISSED-ROWS R> DROP BOX-RETRY -1 ;
: BOX-WANTS-DO ( -- )
  VIEW-BOX @ PAGE-INPUT-ACK  0 BOX-SYNC !  BOX-SIZE-IN
  BOX-FOCUS-DUE @ PAGE-TOUCH? 0= AND IF 0 BOX-FOCUS-DUE ! BOX-FOCUS? IF 2 ASK-FOR KEEP-IN ELSE BOX-KEYS-OFF THEN THEN
  0 VIEW-BOX @ PAGE-WANTS DUP 0< IF DROP ELSE VIEW-Y ! 0 SPEED ! KEEP-IN  VIEW-Y @ BOX-TOLD-Y ! THEN
  3 VIEW-BOX @ PAGE-WANTS BOX-EDITS SAME! 0= IF
    BOX-EDITS @ VIEW-BOX @ PAGE-PAINTED
    BOX-DIRTY-ROWS 0= IF 0 BOX-LATE ! ALL-ANEW THEN
  ELSE BOX-RETRY THEN
  B-C2D-SYNC
  5 VIEW-BOX @ PAGE-WANTS 0< 0= IF BOX-GO EXIT THEN  ?BOX-GET ;
\ A ready MessagePort sets the wake time to zero. Give it the next viewer
\ turn after input. RUN-READY still bounds the work in each turn.
: BOX-PERIOD ( -- ticks )
  4 VIEW-BOX @ PAGE-WANTS 0= IF 0 EXIT THEN
  7 VIEW-BOX @ PAGE-WANTS IF HZ 3C / ELSE HZ 20 / THEN ;
\ BOX-TOUCH can spend the input deadline sending down. Sample the finger
\ again before starting a timer in that same turn. Never defer queued input.
: BOX-RESAMPLE? ( -- f )
  BOX-PRESSED @ 0 BOX-PRESSED ! IF PAGE-TOUCH? PAGE-KEY? OR 0= ELSE 0 THEN ;
: BOX-TURN  ( -- )
  VIEW-BOX @ I-STATE @ 1 > IF BOX-GONE EXIT THEN
  FRAME-BUSY @ 0= IF 0 BOX-DEFER ! THEN
  BOX-RESAMPLE? IF EXIT THEN
  PAGE-TOUCH? IF
    QUICK VIEW-BOX @ PAGE-TOUCH> IF 1 BOX-WANT# +! BOX-WANTS-DO THEN EXIT
  THEN
  PAGE-KEY? IF
    TYPING @ 2 = IF QUICK VIEW-BOX @ PAGE-KEY> IF
      1 BOX-WANT# +! BOX-FOCUS? 0= IF BOX-KEYS-OFF THEN BOX-WANTS-DO
    THEN EXIT THEN CLEAR-PAGE-KEYS
  THEN
  \ Paint a completed input report before starting a new script turn.
  FRAME-MS @ VIEW-BOX @ PAGE-INPUT-REPLIED? IF
    VIEW-BOX @ PAGE-INPUT-LATE? IF 1 BOX-WANT# +! THEN
    BOX-EDITS @ 3 VIEW-BOX @ PAGE-WANTS = 0= >R
    BOX-WANTS-DO R> B-C2D-NEW @ OR BOXED? 0= OR IF EXIT THEN
  THEN
  VIEW-BOX @ PAGE-INPUT-PENDING? IF EXIT THEN
  BOX-LATE @ IF BOX-RETRY EXIT THEN
  \ After a timeout without a late reply, read pending edits before starting more script work.
  BOX-SYNC @ IF
    0 BOX-SYNC !  0 VIEW-Y @ 9
  ELSE VIEW-Y @ BOX-TOLD-Y @ = IF
    \ Yield at most one turn per busy streak so fast 2-turn tile sweeps finish cleanly
    \ without starving rAF when a heavy page spans many turns.
    FRAME-BUSY @ IF BOX-DEFER @ 0= IF -1 BOX-DEFER ! EXIT THEN THEN
    TICKS BOX-TURN-AT @ - BOX-PERIOD U< IF VIEW-BOX @ PAGE-WAKE-DUE? 0= IF EXIT THEN THEN  0 0 0
  ELSE 0 VIEW-Y @ 7 THEN THEN
  DUP 0= 0= >R
  TICKS BOX-TURN-AT !  BOX-INPUT IF
    R> IF VIEW-Y @ BOX-TOLD-Y ! THEN  BOX-WANTS-DO
  ELSE
    R> VIEW-BOX @ PAGE-INPUT-PENDING? AND IF VIEW-Y @ BOX-TOLD-Y ! THEN
    -1 BOX-SYNC !
  THEN ;
: ?NEW-BOX  ( -- ) NEW-BOX @ ?DUP 0= IF EXIT THEN  0 NEW-BOX !  NEW-DOC @ DOC# @ = VIEW-BOX @ 0= AND IF NEW-ZOOM @ BOX-ON ELSE KILL-INSIDE THEN ;

\ --- fingers and keys: to the box while it paints, else as before ---
VARIABLE WAS-FINGER   'FINGER @ WAS-FINGER !     VARIABLE WAS-KEPT   'KEPT @ WAS-KEPT !
VARIABLE WAS-TAPPED   'TAPPED @ WAS-TAPPED !     VARIABLE WAS-KEYED  'KEYED @ WAS-KEYED !
VARIABLE WAS-TURN     'DOM-TURN @ WAS-TURN !     VARIABLE WAS-END    'DOM-END @ WAS-END !
: BOX-TOUCH ( x y kind -- )
  DUP 1 = BOX-PRESSED ! QUEUE-PAGE-TOUCH
  \ Keep the box free for the next strip. BOX-TURN drains input before timers.
  BOX-PAINTING @ IF EXIT THEN
  QUICK VIEW-BOX @ PAGE-TOUCH> IF 1 BOX-WANT# +! THEN ;
: B-FINGER  ( kind -- ) \ 1 comes, 2 moves, 3 goes, 4 the page moves instead
  BOXED? 0= IF WAS-FINGER @ EXECUTE EXIT THEN
  DUP 1 = IF 1 XY SEEN-H < BOX-HAS ! THEN  BOX-HAS @ 0= IF DROP EXIT THEN
  DUP 2 > IF 0 BOX-HAS !  FX @ ZOOM @ /  FY @ ZOOM @ / ELSE CSS-XY THEN ROT BOX-TOUCH ;
: B-KEPT    ( -- n ) BOXED? IF 0 ELSE WAS-KEPT @ EXECUTE THEN ;
\ Only an actual tap opens the keyboard. The field value stays in the page.
: B-TAPPED  ( x y -- f ) BOXED? 0= IF WAS-TAPPED @ EXECUTE EXIT THEN
  -1 BOX-FOCUS-DUE ! ZOOM @ / SWAP ZOOM @ / SWAP 5 BOX-TOUCH -1 ;
: B-KEYED   ( c -- f ) BOXED? 0= IF WAS-KEYED @ EXECUTE EXIT THEN
  TYPING @ 2 = OVER 1B = 0= AND IF QUEUE-PAGE-KEY -1 EXIT THEN
  DUP 0 6 BOX-INPUT IF
    DUP 1B = BOX-FOCUS? 0= OR IF BOX-KEYS-OFF THEN 2 VIEW-BOX @ PAGE-WANTS = 0= ELSE
    DUP 1B = IF BOX-KEYS-OFF THEN DROP 0 THEN ;
: B-TURN    ( -- ) WAS-TURN @ EXECUTE  ?BOX-PAGE  ?NEW-BOX  BOXED? IF BOX-TURN ?BOX-IMAGES THEN ;
: B-END     ( -- ) BOX-OFF  -1 BOX-DOC !  WAS-END @ EXECUTE ;
\ --- tabs of view.fth: a page that goes aside keeps its box, which paints it again when it comes back ---
: BOX-ASIDE ( -- box | 0 ) B-C2D-OFF VIEW-BOX @ DUP IF BOX-KEYS-OFF 0 VIEW-BOX !  ['] PAINT-TO 'PAINT-TO ! THEN ;
: BOX-BACK  ( box -- ) ?DUP IF DOC# @ BOX-DOC !  NEW-BOX @ ?DUP IF KILL-INSIDE THEN  NEW-BOX !  DOC# @ NEW-DOC ! THEN ;
: B-C2D-BIND ( -- )
  S" C2D-BOX-HOOKS" FIND DUP IF
    4 + @ >R  ['] B-C2D-READ ['] B-C2D-ALLOW ['] BOXED? ['] B-C2D-OVER  R> EXECUTE
    'B-C2D-READY? ! 'B-C2D-OFF ! 'B-C2D-SYNC !
  ELSE DROP THEN ;
B-C2D-BIND
' BOX-ASIDE 'TAB-OUT !   ' BOX-BACK 'TAB-IN !   ' KILL-INSIDE 'TAB-KILL !
' B-FINGER 'FINGER !   ' B-KEPT 'KEPT !   ' B-TAPPED 'TAPPED !   ' B-KEYED 'KEYED !   ' B-TURN 'DOM-TURN !   ' B-END 'DOM-END !
DECIMAL
