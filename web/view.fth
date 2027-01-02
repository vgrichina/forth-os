\ view.fth: a page in pixels, as layout.fth and paint.fth make it, for fingers and keys. After text.fth, whose pages,
\ addresses and way back it uses.
\   VIEWER ( xt -- )   shows the page we have, until Close. xt ( -- ) puts what VIEW-X VIEW-Y and SCALE say on the glass
\   SHOW-CANVAS        is such a word: the CPU draws. tiles.fth has the one for a GPU
\ One finger: scroll, or tap a link. Two: zoom. Keys: arrows, page up and down, Home, End; Backspace: back; right: forward;
\ g: an address; f: find in page; m: the menu; + and -: zoom; Esc, q: leave. The menu: find in page, bookmarks, tabs, Show fps. The machine gives 'TOUCH 'IDLE 'HANDS and 'TO-GLASS, see canvas.fth in phone/web
\ and web-os/sys.
HEX  NATIVE-OFF
: NO-FINGERS 0 ;   : NOTHING ;
: WORD-XT   ( a u -- xt | 0 ) FIND DUP IF 4 + @ THEN ;      \ a word that may not be there
438 CONSTANT GLASS-W   780 CONSTANT GLASS-H
3 CONSTANT USUAL                   \ ZOOM to begin with: so the glass is 168 (360) of CSS's pixels wide
VARIABLE VIEW-X   VARIABLE VIEW-Y  \ what of the page is in the upper left corner
VARIABLE SCALE                     \ 10000 is 1; another only while two fingers zoom: glass = (page - VIEW) * SCALE
VARIABLE MORE                      \ xt sets this if it has not finished: then it is called again at once
VARIABLE PAGE#                     \ one more with each page, or if it is laid out anew at the same ZOOM
VARIABLE BAR#                      \ one more if the bar looks different; maybe BAR-H is another then too
VARIABLE 'SHOW
VARIABLE 'TOUCH                    \ ( -- n ) that many fingers, at TOUCHES
CREATE TOUCHES 0 , 0 , 0 , 0 ,     \ x y x y
VARIABLE 'IDLE                     \ ( -- ) what has to go on meanwhile
VARIABLE 'HANDS                    \ ( xt -- ) runs it while the fingers are ours
' NO-FINGERS 'TOUCH !   ' NOTHING 'IDLE !   ' EXECUTE 'HANDS !
VARIABLE LEAVING

\ --- what dom.fth takes over in a page with scripts. Without it, or without scripts, these do nothing ---
: NOT-TAKEN ( x y -- 0 ) 2DROP 0 ;   : NOT-A-KEY ( c -- 0 ) DROP 0 ;
VARIABLE 'DOM-TURN  ' NOTHING 'DOM-TURN !      \ ( -- ) in each round of the loop, while nothing else goes on
VARIABLE 'DOM-END   ' NOTHING 'DOM-END !       \ ( -- ) the viewer ends
VARIABLE 'LEAVES    ' NOTHING 'LEAVES !        \ ( -- ) another page is wanted
VARIABLE 'BACK      ' NO-FINGERS 'BACK !       \ ( -- f ) did the page itself go back?
VARIABLE 'FINGER    ' DROP 'FINGER !           \ ( kind -- ) 1 comes, 2 moves, 3 goes, 4 the page moves with it
VARIABLE 'KEPT      ' NO-FINGERS 'KEPT !       \ ( -- n ) 1: the page wants this finger for itself, 0: no, -1: wait
VARIABLE 'TAPPED    ' NOT-TAKEN 'TAPPED !      \ ( x y -- f ) and a key: did it take it?
VARIABLE 'KEYED     ' NOT-A-KEY 'KEYED !       \ ( c -- f )
VARIABLE 'LOADED                               \ ( -- ) when the task in LOADER# has ended
VARIABLE DOC#       0 DOC# !                   \ one more with each page that is opened or comes back

\ --- the page goes on while the network brings something: DESIGN.md, "Tasks". A picture comes in a task of its own, and
\ whoever opens a page has a turn of the viewer in each of its PAUSEs. In such a turn nothing may change the page, use the
\ network or take an address apart. What wants to is a WISH; it stops what goes on and is done right after that ---
VARIABLE IN-TURN                   \ is this turn one within the PAUSE of another?
: VIEW-IN-TURN? ( -- f ) IN-TURN @ ;
: MORE-VIEW! ( -- ) -1 MORE ! ;
VARIABLE LOADER#   0 LOADER# !     \ the task that gets a picture, also if it has ended by itself, or 0
VARIABLE WISH   VARIABLE WISH-N    \ xt ( n -- ) or 0, and its n
VARIABLE TURN-AT                   \ ticks at the end of the last turn
VARIABLE LONGEST                   \ most ticks from one turn to the next: so long a finger may wait
: LOADING?  ( -- f ) LOADER# @ TASK? ;
: NO-LOADER ( -- )
  IN-TURN @ IF S" The browser is loading: once more, please" ERROR THEN  LOADER# @ ?DUP IF STOP-TASK 0 LOADER# ! THEN ;
' NO-LOADER 'GIVE-WAY !
: WHEN-ALONE ( n xt -- ) IN-TURN @ IF WISH ! WISH-N ! ELSE NO-LOADER EXECUTE THEN ;
: DUE?      ( -- f ) TICKS TURN-AT @ - HZ 7D / U< 0= ;            \ 8 ms
: DISTURBED? ( -- f ) WISH @ LEAVING @ OR ;

\ --- the bar at the bottom: buttons, above them what is loading or went wrong; or a keyboard for an address ---
VARIABLE NOTICE                    \ 0, 1: HINT, 2: NOTE
VARIABLE TYPING                    \ is it the keyboard? 1: for an address, 2: for a field of the page, 3: to find in it
VARIABLE DRAWER   0 DRAWER !       \ or a list as high as it: 1 the menu, 2 bookmarks, 3 tabs
CREATE HINT 80 ALLOT   VARIABLE HINT#
: +HINT     ( c -- ) HINT# @ 80 < IF HINT HINT# @ + C! 1 HINT# +! ELSE DROP THEN ;
: +HINTS    ( a u -- ) FOR COUNT +HINT NEXT DROP ;
: +HINT-N   ( n -- ) A U/MOD ?DUP IF RECURSE THEN 30 + +HINT ;
CREATE GOAL 40 ALLOT   VARIABLE GOAL#                              \ the start of the address that is loading
: GOAL!     ( a u -- ) 40 MIN DUP GOAL# ! GOAL SWAP MOVE ;
: HINT!     ( kilobytes seconds -- ) \ Loading 12 KB, 3 s: http://...
  0 HINT# !  S" Loading " +HINTS  SWAP ?DUP IF +HINT-N S"  KB, " +HINTS THEN  ?DUP IF +HINT-N S"  s: " +HINTS THEN  GOAL GOAL# @ +HINTS ;
\ find in page: what, and where it is: x y w h in the page, as the records of its letters say
CREATE LOOK-FOR 40 ALLOT   VARIABLE LOOK-FOR#   0 LOOK-FOR# !
40 CONSTANT MOST-HITS   CREATE HITS MOST-HITS 10 * ALLOT   VARIABLE #HITS   0 #HITS !
VARIABLE THIS-HIT   VARIABLE HIT-PAGE   VARIABLE HIT-DOC
: HIT-AT    ( i -- a ) 10 * HITS + ;
\ bookmarks: addresses, each after a cell with its length, and as many bytes as make a cell. The store keeps them, if
\ there is one (store.fth), so they are there until the phone starts anew
CREATE BMS 1000 ALLOT   VARIABLE BMS#   0 BMS# !
: BM-NEXT   ( a -- a' ) DUP @ 3 + -4 AND + 4 + ;
: BM-AT     ( i -- a u ) BMS SWAP FOR BM-NEXT NEXT DUP 4 + SWAP @ ;
: #BM       ( -- n ) 0 BMS BEGIN DUP BMS BMS# @ + < WHILE BM-NEXT SWAP 1+ SWAP REPEAT DROP ;
VARIABLE FIRST-MARK   0 FIRST-MARK !                 \ the first one in the list
\ tabs: 4 pages at most. Each: the length of its address, how far down, the box it has (boxview.fth), the address
CREATE TABS 410 4 * ALLOT  TABS 410 4 * ERASE   VARIABLE #TABS   0 #TABS !   VARIABLE THIS-TAB   0 THIS-TAB !
: TAB       ( i -- a ) 410 * TABS + ;
VARIABLE TAB-SERIAL  0 TAB-SERIAL !  \ stable identity for the session storage of each tab
: NEW-TAB-ID ( -- ) 1 TAB-SERIAL +! TAB-SERIAL @ THIS-TAB @ TAB C + ! ;
: TAB-ID ( -- n ) THIS-TAB @ TAB C + @ ?DUP 0= IF NEW-TAB-ID TAB-SERIAL @ THEN ;
VARIABLE 'TAB-SESSION-END   ' DROP 'TAB-SESSION-END !
: TAB-NAME  ( i -- a u ) TAB DUP 10 + SWAP @ ;
VARIABLE 'TAB-OUT   ' NO-FINGERS 'TAB-OUT !          \ ( -- box | 0 ) the box of the page goes aside, and lives on
VARIABLE 'TAB-IN    ' DROP 'TAB-IN !                 \ ( box -- ) it shows the page that has come again
VARIABLE 'TAB-KILL  ' DROP 'TAB-KILL !               \ ( box -- )
VARIABLE 'RECT-REDRAW                               \ ( x w y h -- ) optional rectangle invalidation
VARIABLE RECT-REDRAW-WHEN                           \ only for this identity of 'REDRAW
90 CONSTANT BUTTONS-H   48 CONSTANT NOTICE-H   78 CONSTANT FIELD-H   80 CONSTANT KEY-H
GLASS-W WINDOW-SHAPE !  GLASS-H BUTTONS-H - WINDOW-SHAPE 4 + !      \ vh: the window without the buttons, as innerHeight
FIELD-H KEY-H 5 * + CONSTANT BAR-MOST
: BAR-H     ( -- n ) TYPING @ DRAWER @ OR IF BAR-MOST ELSE BUTTONS-H NOTICE @ IF NOTICE-H + THEN THEN ;
: CHANGED-BAR ( -- ) 1 BAR# +! ;
: NOTICE!   ( n -- ) NOTICE ! CHANGED-BAR ;
\ New canvas pictures are marked by domcanvas/domgl and counted after a viewer shows them.
\ Pending bits: 1 copied into the page, 2 direct WebGL. One sample every half second.
VARIABLE FPS-ENABLED  -1 FPS-ENABLED !
VARIABLE FPS-PENDING  VARIABLE FPS-LAST  VARIABLE FPS-START  VARIABLE FPS-COUNT  VARIABLE FPS-RATE
VARIABLE FRAME-BUSY                              \ the previous animation still has visible tiles to paint
VARIABLE FPS-BAR#
: FPS-RATE! ( n -- ) DUP FPS-RATE @ = IF DROP ELSE FPS-RATE ! CHANGED-BAR
  FPS-RATE @ IF BAR# @ FPS-BAR# ! THEN THEN ;
: FPS-FORGET ( -- ) 0 FPS-LAST ! 0 FPS-COUNT ! 0 FPS-RATE! ;
: FPS-RESET ( -- ) 0 FPS-PENDING ! FPS-FORGET ;
: FPS-MARK  ( mask -- ) FPS-ENABLED @ IF FPS-PENDING @ OR FPS-PENDING ! ELSE DROP THEN ;
: FPS-PRESENT ( mask -- )
  FPS-PENDING @ OVER AND 0= IF DROP EXIT THEN  -1 XOR FPS-PENDING @ AND FPS-PENDING !
  TICKS DUP FPS-LAST @ - HZ U< FPS-LAST @ 0= 0= AND IF
    1 FPS-COUNT +!  DUP FPS-START @ - DUP HZ 2 / U< IF DROP ELSE
      FPS-COUNT @ HZ UM* ROT UM/MOD NIP 1 MAX FPS-RATE!  DUP FPS-START ! 0 FPS-COUNT ! THEN
  ELSE DUP FPS-START ! 0 FPS-COUNT ! 0 FPS-RATE! THEN FPS-LAST ! ;
: FPS-IDLE ( -- ) FPS-LAST @ IF TICKS FPS-LAST @ - HZ U< 0= IF FPS-FORGET THEN THEN ;
: FPS-EXTENT ( n -- n ) 10 LSHIFT SCALE @ 1- + SCALE @ / ;
: FPS-ON  ( -- ) FPS-ENABLED @ 0= IF -1 FPS-ENABLED ! FPS-RESET CHANGED-BAR THEN ;
: FPS-OFF ( -- ) FPS-ENABLED @ IF 0 FPS-ENABLED ! FPS-RESET CHANGED-BAR THEN ;
CREATE FPS-TEXT 7 ALLOT ALIGN
S"  fps" FPS-TEXT 3 + SWAP MOVE
: FPS-DIGITS ( n end -- start )
  1- >R A U/MOD SWAP 30 + R@ C! ?DUP IF R> RECURSE ELSE R> THEN ;
: FPS-TEXT$ ( -- a u ) FPS-RATE @ 3E7 MIN FPS-TEXT 3 + FPS-DIGITS FPS-TEXT 7 + OVER - ;
NATIVE-ON
: INKED     ( x y w h color -- ) INK! FILL-AREA ;
: WRITE-ON  ( a u x y size color -- )
  INK! R-SIZE ! R-Y ! R-X ! 0 R-FACE !
  FOR COUNT DUP 0 R-SIZE @ GLYPH-OF LETTER  0 R-SIZE @ ADVANCE R-X +! NEXT DROP ;
VARIABLE LONG   VARIABLE C-X   VARIABLE C-Y   VARIABLE C-W   VARIABLE C-SIZE
: LENGTH    ( a u size -- w )
  C-SIZE !  0 LONG !  FOR COUNT 0 C-SIZE @ ADVANCE LONG +! NEXT DROP  LONG @ ;
: CENTERED  ( a u x y w size -- ) \ black
  C-SIZE ! C-W ! C-Y ! C-X !
  2DUP C-SIZE @ LENGTH C-W @ SWAP - 2 / C-X @ +  C-Y @ C-SIZE @ 0 WRITE-ON ;
: BUTTON    ( a u i -- ) \ one of five
  D8 *  BAR-H BUTTONS-H - 30 + D8 28 CENTERED ;
: FIND-BAND ( -- ) \ what is sought, which of how many; <, >, x
  0 0 GLASS-W NOTICE-H FFE680 INKED  0 HINT# !  LOOK-FOR LOOK-FOR# @ +HINTS  S"   " +HINTS
  #HITS @ IF THIS-HIT @ 1+ +HINT-N S"  of " +HINTS #HITS @ +HINT-N ELSE S" not found" +HINTS THEN  HINT HINT# @ 14 C 24 0 WRITE-ON
  S" <" 2D0 C 78 24 CENTERED  S" >" 348 C 78 24 CENTERED  S" x" 3C0 C 78 24 CENTERED ;
: BUTTONS-ON ( -- )
  0 BAR-H BUTTONS-H - GLASS-W BUTTONS-H F2F2F2 INKED  0 BAR-H BUTTONS-H - GLASS-W 2 AAAAAA INKED
  S" Back" 0 BUTTON S" Forward" 1 BUTTON S" Address" 2 BUTTON S" Menu" 3 BUTTON S" Close" 4 BUTTON
  FPS-RATE @ IF FPS-TEXT$ GLASS-W A0 - BAR-H BUTTONS-H - 6 + A0 18 CENTERED THEN
  NOTICE @ 0= IF EXIT THEN  NOTICE @ 3 = IF FIND-BAND EXIT THEN
  0 0 GLASS-W NOTICE-H NOTICE @ 1 = IF 2060A0 ELSE B02020 THEN INKED
  NOTICE @ 1 = IF HINT HINT# @ 0 0 ELSE NOTE @ NOTE# @ NEW-ADDRESS NEW-ADDRESS# @ THEN
  2SWAP 14 C 24 FFFFFF WRITE-ON  R-X @ 14 + C 24 FFFFFF WRITE-ON ;
VARIABLE SHIFTED
: KEYS-AT   ( -- a ) \ 4 rows of 10
  SHIFTED @ IF S" !@#$%^&*()QWERTYUIOPASDFGHJKL_ZXCVBNM?=+" ELSE S" 1234567890qwertyuiopasdfghjkl-zxcvbnm./:" THEN DROP ;
VARIABLE TYPED-N                   \ letters at TYPED-ADDRESS
: FIELD     ( -- ) \ its end, if it is too long
  0 0 GLASS-W FIELD-H FFFFFF INKED
  TYPED-ADDRESS TYPED-N @ 2DUP 30 LENGTH  GLASS-W 30 - SWAP - 18 MIN 20 30 0 WRITE-ON  R-X @ 2 + 1C 4 40 2060A0 INKED
  TYPED-N @ 0= IF TYPING @ 1 = IF S" Address" 28 20 30 AAAAAA WRITE-ON THEN  TYPING @ 3 = IF S" Find in page" 28 20 30 AAAAAA WRITE-ON THEN THEN ;
: KEY-FACE  ( x y w -- ) >R 5 + SWAP 5 + SWAP R> A - KEY-H A - FFFFFF INKED ;
: WIDE-KEY  ( a u i -- ) D8 * FIELD-H KEY-H 4 * +  2DUP D8 KEY-FACE  24 + D8 28 CENTERED ;
: LETTER-KEY ( i -- )
  DUP KEYS-AT + 1 ROT  A U/MOD KEY-H * FIELD-H + SWAP 6C * SWAP                   ( a u x y )
  2DUP 6C KEY-FACE  20 + 6C 34 CENTERED ;
: KEYBOARD  ( -- )
  0 0 GLASS-W BAR-H C8CCD4 INKED  FIELD  28 FOR R@ 1- LETTER-KEY NEXT
  S" Cancel" 0 WIDE-KEY S" Shift" 1 WIDE-KEY S" .com" 2 WIDE-KEY S" Delete" 3 WIDE-KEY S" Go" 4 WIDE-KEY ;
: ROW-Y     ( i -- y ) KEY-H * FIELD-H + ;
: DRAWER-ROW ( a u i -- ) \ one of four, as wide as the glass; the start, if it is long
  ROW-Y >R  0 R@ GLASS-W KEY-FACE  2C MIN 28 R> 28 + 2C 0 WRITE-ON ;
: THIRD-KEY ( a u j -- ) \ of the row at the bottom
  168 * 4 ROW-Y 2DUP 168 KEY-FACE  24 + 168 28 CENTERED ;
: DRAWER-HEAD ( a u -- ) 0 0 GLASS-W FIELD-H FFFFFF INKED  28 20 30 0 WRITE-ON ;
VARIABLE 'SITE-MENU  VARIABLE 'SITE-TAP  0 'SITE-MENU ! 0 'SITE-TAP !
: MENU-ON   ( -- ) S" Menu" DRAWER-HEAD  S" Find in page" 0 DRAWER-ROW
  'SITE-MENU @ IF 2A0 0 ROW-Y 198 KEY-FACE S" Site login" 2A0 0 ROW-Y 24 + 198 28 CENTERED THEN
  S" Add bookmark" 1 DRAWER-ROW  S" Bookmarks" 2 DRAWER-ROW
  0 3 ROW-Y 2A0 KEY-FACE  S" Tabs" 28 3 ROW-Y 28 + 2C 0 WRITE-ON
  2A0 3 ROW-Y 198 KEY-FACE
  FPS-ENABLED @ IF S" Show fps: On" ELSE S" Show fps: Off" THEN 2A0 3 ROW-Y 24 + 198 28 CENTERED
  S" Up" 0 THIRD-KEY  S" Down" 1 THIRD-KEY  S" Cancel" 2 THIRD-KEY ;
: MARKS-ON  ( -- ) S" Bookmarks" DRAWER-HEAD  #BM 0= IF S" none yet" 0 DRAWER-ROW THEN
  4 FOR 4 R@ - DUP FIRST-MARK @ + DUP #BM < IF BM-AT ROT DRAWER-ROW ELSE 2DROP THEN NEXT
  S" <" 0 THIRD-KEY  S" >" 1 THIRD-KEY  S" Cancel" 2 THIRD-KEY ;
: TABS-ON   ( -- ) S" Tabs" DRAWER-HEAD
  4 FOR 4 R@ - DUP #TABS @ < IF DUP TAB-NAME ROT DRAWER-ROW ELSE DUP #TABS @ = IF S" + New tab" ROT DRAWER-ROW ELSE DROP THEN THEN NEXT
  0 THIS-TAB @ ROW-Y 5 + C KEY-H A - 2060A0 INKED  S" Close tab" 0 THIRD-KEY  S" Cancel" 2 THIRD-KEY ;
: DRAWER-ON ( -- ) 0 0 GLASS-W BAR-H C8CCD4 INKED  DRAWER @ DUP 4 = IF DROP 'SITE-MENU @ EXECUTE EXIT THEN DUP 1 = IF DROP MENU-ON EXIT THEN  2 = IF MARKS-ON ELSE TABS-ON THEN ;
: PAINT-BAR ( a line -- ) \ as PAINT-TO does it; GLASS-W wide, BAR-H high
  BOX-LINE ! TO !  GLASS-W ALL-W !  BAR-H ALL-H !  0 AT-X !  0 AT-Y !
  TYPING @ IF KEYBOARD ELSE DRAWER @ IF DRAWER-ON ELSE BUTTONS-ON THEN THEN ;

\ --- canvas: the lines of the page on the glass lie in a ring, so that scrolling paints only the new ones. Line y is
\ at y modulo its height; behind it is the bar, and both together are as high as the glass ---
2000000 CONSTANT RING   GLASS-W 4 * CONSTANT RING-LINE
VARIABLE R-TOP   VARIABLE R-END    \ what of the page is in it
VARIABLE R-PAGE  VARIABLE R-ZOOM   VARIABLE R-X0   VARIABLE R-H   VARIABLE R-BAR            \ and of which
VARIABLE 'RING-WRITTEN ' 2DROP 'RING-WRITTEN !     \ ( y h -- ) records rows produced by the painter
VARIABLE 'TO-GLASS                 \ ( -- ) shows all of ROW-AT
' NOTHING 'TO-GLASS !
VARIABLE PAINTED                   \ ticks it took to paint
: SEEN-H    ( -- n ) GLASS-H BAR-H - ;
: RING-AT   ( y -- a ) R-H @ MOD RING-LINE * RING + ;
: ROW-AT    ( row of the glass -- a ) DUP R-H @ < IF VIEW-Y @ + RING-AT ELSE RING-LINE * RING + THEN ;
VARIABLE DOWN-BY   0 DOWN-BY !     \ so far down is what is painted there
VARIABLE 'PAINT-TO  ' PAINT-TO 'PAINT-TO !     \ ( a line w h x y -- ) who paints the page: we, or its box (boxview.fth)
VARIABLE OLD-TILE-AT  0 OLD-TILE-AT !          \ destination already contains this page's tile at the same zoom
CREATE PAINT-ARGS 18 ALLOT
: HITS-ON   ( -- ) \ over what PAINT-PAGE has painted: those found, the one at hand darker
  PAINT-ARGS @ TO !  PAINT-ARGS 4 + @ BOX-LINE !  PAINT-ARGS 8 + @ ALL-W !  PAINT-ARGS C + @ ALL-H !  PAINT-ARGS 10 + @ AT-X !  PAINT-ARGS 14 + @ AT-Y !
  #HITS @ FOR R@ 1- DUP THIS-HIT @ = IF 60FF8C00 ELSE 90FFE000 THEN INK!  HIT-AT >R R@ @ R@ 4 + @ R@ 8 + @ R> C + @ FILL-AREA NEXT ;
: PAINT-PAGE ( a line w h x y -- ) \ 'PAINT-TO, and the marks of find in page
  #HITS @ 0= IF 'PAINT-TO @ EXECUTE EXIT THEN
  6 FOR R@ 1- 4 * PAINT-ARGS + ! NEXT  6 FOR 6 R@ - 4 * PAINT-ARGS + @ NEXT  'PAINT-TO @ EXECUTE  HITS-ON ;
: ROWS-ON   ( y h -- ) \ not across the end of the ring
  2DUP 'RING-WRITTEN @ EXECUTE  OVER RING-AT ROT ROT >R >R  RING-LINE GLASS-W R> R> SWAP VIEW-X @ SWAP DOWN-BY @ - PAINT-PAGE ;
: STRIP-ON  ( y h -- )
  OVER R-H @ MOD R-H @ SWAP - 2DUP > IF                           ( y h first )
    >R OVER R@ ROWS-ON  R@ - SWAP R> + SWAP ELSE DROP THEN  ?DUP IF ROWS-ON ELSE DROP THEN ;
: SAME!     ( n a -- f ) DUP @ >R OVER SWAP ! R> = ;
CREATE COVERED 40 8 * ALLOT   VARIABLE #COVERED   0 #COVERED !                             \ y and h of what stays on the glass, where it is painted over the page
: FILL-RING ( -- )
  PAGE# @ R-PAGE SAME!  ZOOM @ R-ZOOM SAME! AND  VIEW-X @ R-X0 SAME! AND  SEEN-H R-H SAME! AND
  VIEW-Y @ R-END @ < AND  VIEW-Y @ R-H @ + R-TOP @ > AND IF
    VIEW-Y @ R-TOP @ < IF VIEW-Y @ R-TOP @ OVER - STRIP-ON THEN
    VIEW-Y @ R-H @ + DUP R-END @ > IF R-END @ SWAP OVER - STRIP-ON ELSE DROP THEN
  ELSE VIEW-Y @ R-H @ STRIP-ON  0 #COVERED ! THEN
  VIEW-Y @ DUP R-TOP ! R-H @ + R-END ! ;
: RING-ANEW ( y h -- ) \ a picture has come there
  OVER + R-END @ MIN SWAP R-TOP @ MAX  2DUP > IF SWAP OVER - STRIP-ON ELSE 2DROP THEN ;
: UNCOVER   ( -- ) \ the page is there again
  #COVERED @ FOR R@ 1- 8 * COVERED + DUP @ SWAP 4 + @ RING-ANEW NEXT  0 #COVERED ! ;
: ?STAYS    ( -- ) PAINT-END @ 0=  'PAINT-TO @ ['] PAINT-TO = 0= OR IF 0 #STUCK ! THEN ;    \ the page is over, or a box paints it: what stayed on the glass is, too
: COVER     ( -- )
  ?STAYS  VIEW-Y @ EYE-Y !  SEEN-H EYE-H !
  0 BEGIN DUP #STUCK @ < WHILE  DUP 8 * COVERED + >R 1+                                 ( i ; its place )
    DUP STUCK-AT R@ 4 + ! R@ !  DUP BURIED? IF 0 R@ 4 + ! THEN  DUP OVER# !  DUP STUCK-BY DOWN-BY !  R@ @ R> 4 + @ RING-ANEW  DUP #COVERED ! REPEAT DROP
  0 OVER# !  0 DOWN-BY ! ;
: SHOW-CANVAS ( -- ) \ while two fingers zoom the picture stays as it is
  0 MORE !  SCALE @ 10000 = 0= IF EXIT THEN
  TICKS  FILL-RING UNCOVER COVER  BAR# @ R-BAR SAME! 0= IF R-H @ RING-LINE * RING + RING-LINE PAINT-BAR THEN
  TICKS SWAP - PAINTED !  'TO-GLASS @ EXECUTE  FPS-PENDING @ IF D-CHANGED? 0= IF 1 FPS-PRESENT THEN THEN ;
NATIVE-OFF

\ --- where we are ---
: LAST-Y    ( -- y ) PAGE-H SEEN-H - 0 MAX ;
: KEEP-IN   ( -- ) VIEW-Y @ LAST-Y MIN 0 MAX VIEW-Y !  VIEW-X @ PAGE-W GLASS-W - 0 MAX MIN 0 MAX VIEW-X ! ;
: BY        ( x y -- ) PAINT-END @ IF VIEW-Y +! VIEW-X +! KEEP-IN ELSE 2DROP THEN ;    \ no page, no way
: LAY       ( -- ) GLASS-W USUAL / LAYOUT  0 UNMADE ! ;

\ --- find in page: in the records of the letters. Each place found is a part of the record's width, as if all its
\ letters were alike ---
: LOW-C     ( c -- c ) DUP 41 5B WITHIN 20 AND OR ;
: FITS-AT?  ( a -- f ) LOOK-FOR# @ FOR DUP R@ 1- + C@ LOW-C  LOOK-FOR R@ 1- + C@ LOW-C = 0= IF DROP R> DROP 0 EXIT THEN NEXT DROP -1 ;
VARIABLE F-REC   VARIABLE HIT-W   VARIABLE HIT-L
: +HIT      ( rec i -- )
  #HITS @ MOST-HITS < 0= IF 2DROP EXIT THEN
  SWAP DUP F-REC ! DUP W-OF HIT-W ! END-OF 1 MAX HIT-L !  #HITS @ HIT-AT >R
  HIT-W @ * HIT-L @ / F-REC @ X-OF + R@ !  F-REC @ Y-OF R@ 4 + !  HIT-W @ LOOK-FOR# @ * HIT-L @ / 4 MAX R@ 8 + !  F-REC @ REC-H R> C + !  1 #HITS +! ;
: SEEK-IN   ( rec -- )
  DUP KIND-OF 1 = 0= IF DROP EXIT THEN  0 BEGIN 2DUP SWAP END-OF LOOK-FOR# @ - > 0= WHILE
    2DUP SWAP H-OF + FITS-AT? IF 2DUP +HIT LOOK-FOR# @ + ELSE 1+ THEN REPEAT 2DROP ;
: SEEK-ALL  ( -- ) 0 #HITS !  LOOK-FOR# @ THE-PAGE @ NO-PAGE = 0= AND IF ['] SEEK-IN FOR-BOXES THEN  DOC# @ HIT-DOC ! ;
: FIRST-HIT ( -- ) \ the first one below the top of the glass
  0 THIS-HIT !  #HITS @ FOR #HITS @ R@ - DUP HIT-AT 4 + @ VIEW-Y @ < 0= IF THIS-HIT ! R> DROP EXIT THEN DROP NEXT ;
: SHOW-HIT  ( -- ) \ the page goes there if it is not on the glass, and is painted again with its marks
  #HITS @ IF THIS-HIT @ HIT-AT  DUP 4 + @ DUP VIEW-Y @ - SEEN-H 80 - U< IF DROP ELSE SEEN-H 3 / - VIEW-Y ! THEN
    @ DUP VIEW-X @ - GLASS-W 40 - U< IF DROP ELSE 40 - VIEW-X ! THEN THEN  KEEP-IN  1 PAGE# +!  PAGE# @ HIT-PAGE !  CHANGED-BAR ;
: FIND-TYPED ( -- ) TYPED-ADDRESS TYPED-N @ 40 MIN DUP LOOK-FOR# ! LOOK-FOR SWAP MOVE  0 TYPING !  SEEK-ALL FIRST-HIT 3 NOTICE! SHOW-HIT ;
: NEXT-HIT  ( n -- ) #HITS @ IF THIS-HIT @ + #HITS @ + #HITS @ MOD THIS-HIT ! SHOW-HIT ELSE DROP THEN ;
: FIND-OFF  ( -- ) 0 #HITS !  0 LOOK-FOR# !  0 NOTICE!  1 PAGE# +!  KEEP-IN ;
: FIND-TAP  ( x -- ) DUP 3C0 < 0= IF DROP FIND-OFF EXIT THEN  DUP 348 < 0= IF DROP 1 NEXT-HIT EXIT THEN  2D0 < 0= IF -1 NEXT-HIT THEN ;
: ?HITS     ( -- ) \ another page has none; the same one laid out anew has them elsewhere
  #HITS @ 0= IF EXIT THEN  DOC# @ HIT-DOC @ = 0= IF 0 #HITS ! 0 LOOK-FOR# ! NOTICE @ 3 = IF 0 NOTICE! THEN EXIT THEN
  PAGE# @ HIT-PAGE @ = IF EXIT THEN  SEEK-ALL  THIS-HIT @ #HITS @ 1- 0 MAX MIN THIS-HIT !  1 PAGE# +!  PAGE# @ HIT-PAGE !  CHANGED-BAR ;
VARIABLE 'SHEETS                   \ ( -- ) gets the style sheets that the page links to: SHEETS of get.fth, if it is there
: SHEETS?   ( -- ) S" AT-HAND" FIND IF S" SHEETS" FIND 4 + @ ELSE ['] NOTHING THEN 'SHEETS ! ;   SHEETS?   \ css.fth has a SHEETS too
: LAY-NEW   ( -- ) 'SHEETS @ EXECUTE LAY ;
: ARRIVED   ( y -- ) FPS-RESET SETTLED  1 DOC# +!  1 PAGE# +!  10000 SCALE !  0 VIEW-X !  VIEW-Y ! KEEP-IN ;
VARIABLE NEW-ZOOM                  \ for that
: LAY-ZOOMED ( -- ) NEW-ZOOM @ ZOOM !  LAY ;
: LAY-BESIDE ( -- ) \ the tree we have once more; the old page stays on the glass until SETTLED, if there is room
  HANDLES @ IF 3 D-DIRTY !  ['] LAY-ZOOMED 'RELAY !  ['] D-UPDATE CATCH  ['] LAY 'RELAY !  THROW EXIT THEN
  400000 BESIDE? 0= IF LAY-ZOOMED EXIT THEN
  TREE-BESIDE  ['] LAY-ZOOMED CATCH  DUP FULL = IF DROP NO-TWIN LAY-ZOOMED ELSE THROW THEN ;
VARIABLE AT-NODE   AT-NODE KEEP    VARIABLE AT-BY
: TOP-NODE  ( rec -- ) DUP Y-OF VIEW-Y @ < 0= AT-NODE @ 0= AND IF NODE-AT AT-NODE ! ELSE DROP THEN ;
: AT-TOP    ( -- ) 0 AT-NODE !  VIEW-Y @ IF ['] TOP-NODE FOR-BOXES THEN  AT-NODE @ ?DUP IF NODE-Y VIEW-Y @ SWAP - AT-BY ! THEN ;
: ANCHOR    ( -- ) \ what is at the top comes to VIEW-Y
  VIEW-Y @ IF AT-NODE @ ?DUP IF NODE-Y AT-BY @ + VIEW-Y ! THEN THEN ;
' LAY 'RELAY !   ' AT-TOP 'ANCHOR !
VARIABLE HOLD-OFF                  \ ticks that a change waits for a picture that is coming
VARIABLE AGAIN?   0 AGAIN? !       \ the sizes of some pictures are known now: LAY-AGAIN
: LAY-AGAIN ( -- ) \ what is at the top stays there, also if a finger moved the page meanwhile
  AT-TOP  ZOOM @ NEW-ZOOM !  LAY-BESIDE  TWIN @ 2 = IF TRADE AT-TOP TRADE THEN
  AT-NODE @ ?DUP IF NODE-Y AT-BY @ + VIEW-Y ! THEN  SETTLED  KEEP-IN 1 PAGE# +!  0 AGAIN? ! ;
: TARGET-Y  ( -- y ) TARGET @ ?DUP IF NODE-Y ELSE 0 THEN ;
: SHOW-NOW  ( -- ) BEGIN 'SHOW @ EXECUTE MORE @ 0= UNTIL ;
: MADE      ( -- ) UNMADE @ THE-PAGE @ NO-PAGE = 0= AND IF SHOW-PAGE THEN ;            \ a whole tree at least
: ANEW      ( ok? -- ) \ after OPEN-URL: another page, or the same one and what went wrong
  PAINT-END @ IF DROP  HASTE @ IF 0 ELSE 2 THEN NOTICE! KEEP-IN EXIT THEN                \ as it was; stopped by a finger: we know
  MADE LAY-NEW  DUP IF 0 ELSE 2 THEN NOTICE!  IF TARGET-Y ELSE TOP-LINE @ ZOOM @ * THEN ARRIVED ;
: KEEP-PLACE ( -- ) PAINT-END @ IF VIEW-Y @ ZOOM @ / TOP-LINE ! THEN ;      \ for the way back, in CSS's pixels
\ --- what Back left: Forward opens it again. Any other way to another page forgets them ---
8 CONSTANT MOST-AHEAD   CREATE AHEADS MOST-AHEAD 800 * ALLOT   VARIABLE #AHEAD   0 #AHEAD !   VARIABLE GOING-ON   0 GOING-ON !
: AHEAD-AT  ( i -- a ) 800 * AHEADS + ;
: +AHEAD    ( a u -- ) \ the oldest goes if there is no room
  #AHEAD @ MOST-AHEAD = IF 1 AHEAD-AT 0 AHEAD-AT MOST-AHEAD 1- 800 * MOVE  -1 #AHEAD +! THEN
  7FC MIN DUP #AHEAD @ AHEAD-AT !  #AHEAD @ AHEAD-AT 4 + SWAP MOVE  1 #AHEAD +! ;
: AHEAD-POP ( -- a u ) -1 #AHEAD +!  #AHEAD @ AHEAD-AT DUP 4 + SWAP @ ;
: LEAVE-HERE ( url u -- url u ) GOING-ON @ 0= IF 0 #AHEAD ! THEN  0 GOING-ON !  'LEAVES @ EXECUTE  KEEP-PLACE  2DUP GOAL! 0 0 HINT!  1 NOTICE! SHOW-NOW ;

\ --- to open a page: main does it, with a turn of the viewer in each PAUSE. The old page stays until the new one is laid out;
\ if it has to go before, for lack of room, there is none for a while, and only the bar answers ---
VARIABLE BEGAN   VARIABLE SECONDS  VARIABLE FORMER   VARIABLE 'TURN
: GOES-ON   ( -- ) \ says so
  TICKS BEGAN @ - HZ U/MOD NIP DUP SECONDS SAME! 0= IF 'CAME @ EXECUTE A RSHIFT OVER HINT! CHANGED-BAR THEN DROP ;
: ITS-TURN  ( -- ) 'TURN @ EXECUTE  KEEP-PLACE  GOES-ON ;
: OPEN-TURN ( -- )
  FORMER @ ?DUP IF EXECUTE THEN  HASTE @ IN-TURN @ OR IF EXIT THEN
  DUE? IF 1 IN-TURN !  TWIN @ >R  R@ IF TRADE THEN  ['] ITS-TURN CATCH  R> IF TRADE THEN  0 IN-TURN !  THROW THEN
  DISTURBED? IF 1 HASTE ! S" stopped" CANNOT THEN ;
VARIABLE 'RESIZE                   \ RESIZE, below
: NOT-WANTED ( -- ) \ stopped by a finger: the page we had is there again
  OPENING? @ 0< IF 0 NOTICE! THEN  WISH @ 'RESIZE @ = 0= IF 10000 SCALE ! KEEP-IN THEN ;
: WITH-TURNS ( kind xt -- ) \ kind is for OPENING?
  SWAP OPENING? !  0 TWIN !  TICKS BEGAN !  0 SECONDS !  'PAUSE @ FORMER !  ['] OPEN-TURN 'PAUSE !
  CATCH  FORMER @ 'PAUSE !  DUP IF NO-TWIN THEN  DUP CANNOT-GO = HASTE @ AND IF DROP NOT-WANTED 0 THEN
  0 OPENING? !  0 HASTE !  0 TWIN !  THROW ;
VARIABLE OPENER   VARIABLE O-URL   VARIABLE O-URL#
: ARRIVE-BY ( -- ) O-URL @ O-URL# @ OPENER @ EXECUTE ANEW ;
: ALL-ROOM  ( n -- ) \ after CATCH: the new page did not fit beside the old one
  DUP FULL = TWIN @ 2 = AND IF DROP ALONE-NOW SHOW-PAGE -1 ANEW ELSE THROW THEN ;
: ARRIVING  ( -- ) ['] ARRIVE-BY CATCH ALL-ROOM ;
: OPEN-WITH ( url u xt -- ) \ xt ( url u -- ok? )
  OPENER !  LEAVE-HERE  O-URL# ! O-URL !  -1 ['] ARRIVING WITH-TURNS ;
: NODE-URL  ( node -- url u | 0 0 )
  S" href" ATTR-OF IF TO-HREF BASE-URL BASE-URL# @ 2SWAP URL-JOIN ELSE 0 0 THEN ;
: HERE?     ( url u -- url u f ) \ is it a place on this page? As in TO-LINK
  U-HASH @ U-END @ < DUP IF DROP
    URL-BUF U-HASH @ OVER -  PAGE-ADDRESS OVER + S" #" TO-ANY PAGE-ADDRESS DROP SWAP OVER -
    ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN THEN ;
: FOLLOW    ( node -- ) \ alone
  NODE-URL DUP 0= IF 2DROP 0 NEW-ADDRESS# ! S" a bad address" NOTE# ! NOTE ! 2 NOTICE! EXIT THEN
  HERE? IF 2DROP URL-HASH AIM-AT TARGET-Y VIEW-Y ! KEEP-IN 0 NOTICE! EXIT THEN
  ['] OPEN-URL OPEN-WITH ;
: BACK-THERE ( -- ) BACK-PAGE LAY-NEW ;
: THERE-AGAIN ( -- )
  900000 BESIDE? IF OTHER-BASE THEN  ['] BACK-THERE CATCH
  DUP FULL = TWIN @ 2 = AND IF DROP NO-TWIN BACK-THERE ELSE THROW THEN  0 NOTICE!  TOP-LINE @ ZOOM @ * ARRIVED ;
: GO-BACK   ( n -- ) \ alone
  DROP 0 NOTICE!  THE-PAGE @ DUP NO-PAGE = IF DROP EXIT THEN  @ IF PAGE-ADDRESS +AHEAD  -1 GOING-ON !  S" the page before" LEAVE-HERE 2DROP -1 ['] THERE-AGAIN WITH-TURNS THEN ;
: STEP-BACK ( -- )
  'BACK @ EXECUTE IF EXIT THEN
  THE-PAGE @ @ PAINT-END @ OR 0= IF EXIT THEN                                              \ the first page is not there yet
  0 OPENING? @ 0< PAINT-END @ 0= 0= AND IF ['] DROP ELSE ['] GO-BACK THEN WHEN-ALONE ;       \ the page that is coming is not wanted: that is all
: GO-FORE   ( n -- ) DROP #AHEAD @ IF -1 GOING-ON !  AHEAD-POP ['] OPEN-URL OPEN-WITH THEN ;      \ alone
: STEP-FORE ( -- ) #AHEAD @ IF 0 ['] GO-FORE WHEN-ALONE THEN ;
: ASK-FOR   ( n -- ) 0 TYPED-N ! 0 SHIFTED ! 0 NOTICE ! 0 DRAWER !  TYPING ! CHANGED-BAR ;
: ASK       ( -- ) 1 ASK-FOR ;
: ASKED     ( -- ) 0 TYPING !  OPENING? @ 0< IF 1 NOTICE ! THEN  CHANGED-BAR KEEP-IN ;
: OPEN-FIELD ( n -- ) DROP TYPED-ADDRESS TYPED-N @ ['] OPEN-TYPED OPEN-WITH ;      \ alone
: GO-TYPED  ( -- ) ASKED TYPED-N @ IF 0 ['] OPEN-FIELD WHEN-ALONE THEN ;
: BY-PAGE   ( n -- ) SEEN-H 50 - * 0 SWAP BY ;

\ --- the menu, bookmarks and tabs ---
: SHUT-DRAWER ( -- ) 0 DRAWER ! CHANGED-BAR KEEP-IN ;
: DRAWER!   ( n -- ) DRAWER !  0 TYPING !  CHANGED-BAR ;
: MENU      ( -- ) DRAWER @ IF SHUT-DRAWER ELSE 1 DRAWER! THEN ;
: TEXT-SAME? ( a u a u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
S" SHA256-START" WORD-XT CONSTANT 'SHA-START   S" SHA256-ADD" WORD-XT CONSTANT 'SHA-ADD   S" SHA256-END" WORD-XT CONSTANT 'SHA-END
S" NEW-MODEL" WORD-XT CONSTANT 'NEW-MODEL   S" NEW-ADD" WORD-XT CONSTANT 'NEW-ADD   S" NEW-DONE" WORD-XT CONSTANT 'NEW-DONE   S" MODEL" WORD-XT CONSTANT 'MODEL
CREATE BM-HASH 20 ALLOT   CREATE BM-SUM 40 ALLOT
: NIBBLE    ( n -- c ) F AND DUP 9 > 27 AND + 30 + ;
: STORE-MARKS ( -- ) \ as "bookmarks" in the store, which wants their SHA-256 first
  'SHA-END 0= 'NEW-DONE 0= OR IF EXIT THEN
  'SHA-START EXECUTE  BMS BMS# @ 'SHA-ADD EXECUTE  BM-HASH 'SHA-END EXECUTE
  20 FOR BM-HASH 20 R@ - + C@ DUP 4 RSHIFT NIBBLE BM-SUM 40 R@ 2* - + C!  NIBBLE BM-SUM 41 R@ 2* - + C! NEXT
  S" bookmarks" BMS# @ BM-SUM 40 'NEW-MODEL EXECUTE  BMS BMS# @ 'NEW-ADD EXECUTE  'NEW-DONE EXECUTE ;
: READ-MARKS ( -- ) 'MODEL IF S" bookmarks" 'MODEL EXECUTE ?DUP IF 1000 MIN DUP BMS# ! BMS SWAP MOVE ELSE DROP THEN THEN ;
: LOAD-MARKS ( -- ) BMS# @ 0= IF ['] READ-MARKS CATCH DROP THEN ;
: MARKED?   ( a u -- f ) #BM FOR 2DUP R@ 1- BM-AT TEXT-SAME? IF 2DROP R> DROP -1 EXIT THEN NEXT 2DROP 0 ;
: ADD-MARK  ( -- ) \ the page at hand
  THE-PAGE @ NO-PAGE = IF EXIT THEN  LOAD-MARKS
  PAGE-ADDRESS 2DUP MARKED? IF 2DROP S" It is a bookmark already" ELSE
    DUP 3 + -4 AND BMS# @ + 4 + 1000 > IF 2DROP S" No room for more bookmarks" ELSE
      DUP BMS BMS# @ + !  BMS BMS# @ + 4 + SWAP DUP >R MOVE  R> 3 + -4 AND 4 + BMS# +!  ['] STORE-MARKS CATCH DROP  S" Bookmark added" THEN THEN
  0 HINT# ! +HINTS  1 NOTICE! ;
: OPEN-MARK ( i -- ) BM-AT ['] OPEN-URL OPEN-WITH ;   \ alone
: KEEP-TAB  ( -- ) THIS-TAB @ TAB >R  PAGE-ADDRESS 400 MIN DUP R@ ! R@ 10 + SWAP MOVE  VIEW-Y @ R> 4 + ! ;
: TABS-READY ( -- ) #TABS @ 0= IF 1 #TABS ! 0 THIS-TAB ! THEN  KEEP-TAB ;
: TAB-AWAY  ( -- ) \ the page of this tab goes aside: where it was, its box
  KEEP-TAB  'TAB-OUT @ EXECUTE THIS-TAB @ TAB 8 + !  0 #AHEAD ! ;
: TAB-TO    ( i -- ) \ alone
  DUP THIS-TAB @ = IF DROP EXIT THEN  TAB-AWAY THIS-TAB !  THIS-TAB @ TAB-NAME DUP 0= IF 2DROP EXIT THEN
  ['] OPEN-URL OPEN-WITH  THIS-TAB @ TAB 4 + @ VIEW-Y ! KEEP-IN  THIS-TAB @ TAB 8 + DUP @ 0 ROT ! 'TAB-IN @ EXECUTE ;
: NEW-TAB   ( -- ) #TABS @ 4 < IF TAB-AWAY  #TABS @ THIS-TAB !  1 #TABS +!  NEW-TAB-ID  KEEP-TAB  ASK THEN ;
: SHUT-TAB  ( n -- ) \ alone: this one; the one before it, or after, comes
  DROP #TABS @ 2 < IF EXIT THEN  THIS-TAB @ >R  R@ IF R@ 1- ELSE 1 THEN TAB-TO
  R@ TAB 8 + @ ?DUP IF 'TAB-KILL @ EXECUTE THEN  R@ TAB C + @ 'TAB-SESSION-END @ EXECUTE  R@ 1+ TAB R@ TAB #TABS @ R@ - 1- 410 * MOVE  -1 #TABS +!
  THIS-TAB @ R> > IF -1 THIS-TAB +! THEN ;
: KILL-TABS ( -- ) \ their boxes, when the viewer ends
  #TABS @ FOR R@ 1- TAB 8 + DUP @ ?DUP IF 'TAB-KILL @ EXECUTE THEN 0 SWAP ! NEXT ;
: MENU-DOES ( x i -- )
  DUP 0= IF DROP 2A0 < 'SITE-MENU @ 0= OR IF 3 ASK-FOR ELSE 4 DRAWER! THEN EXIT THEN  DUP 1 = IF 2DROP SHUT-DRAWER ADD-MARK EXIT THEN
  DUP 2 = IF 2DROP 0 FIRST-MARK ! LOAD-MARKS 2 DRAWER! EXIT THEN  DUP 3 = IF DROP
    2A0 < IF TABS-READY 3 DRAWER! ELSE FPS-ENABLED @ IF FPS-OFF ELSE FPS-ON THEN SHUT-DRAWER THEN EXIT THEN
  DROP 168 / SHUT-DRAWER  DUP 0= IF -1 BY-PAGE THEN  1 = IF 1 BY-PAGE THEN ;
: MARKS-DOES ( x i -- )
  DUP 4 < IF NIP FIRST-MARK @ + DUP #BM < IF SHUT-DRAWER ['] OPEN-MARK WHEN-ALONE ELSE DROP THEN EXIT THEN
  DROP 168 /  DUP 0= IF FIRST-MARK @ 4 - 0 MAX FIRST-MARK ! THEN  DUP 1 = IF FIRST-MARK @ 4 + DUP #BM < IF FIRST-MARK ! ELSE DROP THEN THEN
  2 = IF SHUT-DRAWER ELSE CHANGED-BAR THEN ;
: TABS-DOES ( x i -- )
  DUP 4 < IF NIP DUP #TABS @ < IF SHUT-DRAWER ['] TAB-TO WHEN-ALONE EXIT THEN  #TABS @ = IF SHUT-DRAWER NEW-TAB THEN EXIT THEN
  DROP 168 /  DUP 0= IF SHUT-DRAWER 0 ['] SHUT-TAB WHEN-ALONE THEN  2 = IF SHUT-DRAWER THEN ;
: TAP-DRAWER ( x y -- )
  FIELD-H - DUP 0< IF 2DROP EXIT THEN  KEY-H / 4 MIN
  DRAWER @ DUP 4 = IF DROP 'SITE-TAP @ EXECUTE EXIT THEN DUP 1 = IF DROP MENU-DOES EXIT THEN  2 = IF MARKS-DOES ELSE TABS-DOES THEN ;

\ --- zoom: SCALE goes into ZOOM, and what was at P-X P-Y on the page stays at FX FY on the glass ---
VARIABLE P-X   VARIABLE P-Y
VARIABLE FX   VARIABLE FY          \ where a finger was, or the place between two
: UNSCALED  ( n -- n' ) 10 LSHIFT SCALE @ / ;              \ on the glass, on the page
: PLACES    ( -- ) VIEW-X @ FX @ UNSCALED + P-X !  VIEW-Y @ FY @ UNSCALED + P-Y ! ;
: P-THERE   ( -- ) P-X @ FX @ UNSCALED - VIEW-X !  P-Y @ FY @ UNSCALED - VIEW-Y ! ;
: RESIZED   ( -- ) \ the page may have been moved meanwhile
  ZOOM @ >R  LAY-BESIDE  PLACES  10000 SCALE !
  P-X @ ZOOM @ * R@ / P-X !  P-Y @ R@ /MOD ZOOM @ * SWAP ZOOM @ * R> / + P-Y !  P-THERE  SETTLED KEEP-IN ;
: RESIZE    ( n -- ) \ alone: the page is laid out for the new size; ZOOM is whole
  DROP  ZOOM @ SCALE @ * 8000 + 10 RSHIFT  DUP NEW-ZOOM !
  ZOOM @ = IF PLACES 10000 SCALE ! P-THERE KEEP-IN ELSE 1 ['] RESIZED WITH-TURNS THEN ;
' RESIZE 'RESIZE !
: PINCH-OFF ( -- ) \ not while a page is being opened: then it goes back to what it was
  OPENING? @ 0< IF PLACES 10000 SCALE ! P-THERE KEEP-IN ELSE 0 ['] RESIZE WHEN-ALONE THEN ;
: ZOOM-BY   ( n -- ) \ in the middle
  GLASS-W 2 / FX !  SEEN-H 2 / FY !  PLACES
  ZOOM @ + 2 MAX 9 MIN 10 LSHIFT ZOOM @ / 1+ SCALE !  P-THERE  PINCH-OFF ;

\ --- keys ---
: TYPED     ( c -- )
  TYPING @ 2 = IF 'KEYED @ EXECUTE DROP EXIT THEN
  DUP D = OVER A = OR IF DROP TYPING @ 3 = IF FIND-TYPED ELSE GO-TYPED THEN EXIT THEN  DUP 1B = IF DROP ASKED EXIT THEN
  DUP 8 = OVER 7F = OR IF DROP TYPED-N @ 1- 0 MAX TYPED-N ! ELSE
    DUP 20 7F WITHIN TYPED-N @ FF < AND IF TYPED-ADDRESS TYPED-N @ + C! 1 TYPED-N +! ELSE DROP THEN THEN CHANGED-BAR ;
: KEY-DOES  ( c -- )
  DUP C8 = OVER 6B = OR IF 0 -78 BY THEN           DUP D0 = OVER 6A = OR IF 0 78 BY THEN
  DUP C9 = OVER 62 = OR IF -1 BY-PAGE THEN         DUP D1 = OVER 20 = OR IF 1 BY-PAGE THEN
  DUP C7 = IF 0 VIEW-Y ! THEN                      DUP CF = IF LAST-Y VIEW-Y ! THEN
  DUP 8 = OVER 7F = OR OVER CB = OR IF STEP-BACK THEN  DUP CD = IF STEP-FORE THEN  DUP 6D = IF MENU THEN  DUP 66 = IF 3 ASK-FOR THEN
  DUP 67 = IF ASK THEN                             DUP 2B = IF 1 ZOOM-BY THEN  DUP 2D = IF -1 ZOOM-BY THEN
  DUP 1B = OVER 71 = OR OVER C4 = OR SWAP F = OR IF -1 LEAVING ! THEN ;
: DO-KEY    ( c -- ) \ Escape is always ours
  TYPING @ IF TYPED EXIT THEN  DUP 1B = IF DRAWER @ IF DROP SHUT-DRAWER EXIT THEN  NOTICE @ 3 = IF DROP FIND-OFF EXIT THEN THEN
  DUP 1B = 0= IF DUP 'KEYED @ EXECUTE IF DROP EXIT THEN THEN  KEY-DOES ;

\ --- fingers ---
CREATE BUTTON-CODES 8 C, CD C, 67 C, 6D C, 1B C, ALIGN
: TAP-KEYS  ( x y -- )
  FIELD-H - DUP 0< IF 2DROP EXIT THEN  KEY-H / 4 MIN DUP 4 < IF A * SWAP 6C / + KEYS-AT + C@ TYPED EXIT THEN
  DROP D8 /  DUP 0= IF 1B TYPED THEN  DUP 1 = IF SHIFTED @ 0= SHIFTED ! CHANGED-BAR THEN
  DUP 2 = IF 2E TYPED 63 TYPED 6F TYPED 6D TYPED THEN  DUP 3 = IF 8 TYPED THEN  4 = IF D TYPED THEN ;
: TAP-BAR   ( x y -- ) \ y from its top
  TYPING @ IF TAP-KEYS EXIT THEN  DRAWER @ IF TAP-DRAWER EXIT THEN
  BAR-H BUTTONS-H - < IF NOTICE @ 3 = IF FIND-TAP EXIT THEN  DROP OPENING? @ 0< 0= IF 0 NOTICE! KEEP-IN THEN EXIT THEN  D8 / 4 MIN BUTTON-CODES + C@ KEY-DOES ;
CREATE AROUND                      \ a finger is wider than a letter: x y
  0 , 0 , 0 , -C , 0 , C , -C , 0 , C , 0 , 0 , -18 , 0 , 18 , -18 , 0 , 18 , 0 , -18 , -18 , 18 , -18 , -18 , 18 , 18 , 18 ,
: LINK-NEAR ( x y -- node | 0 )
  PAINT-END @ 0= IF 2DROP 0 EXIT THEN
  D FOR  2DUP D R@ - 8 * AROUND + DUP @ >R 4 + @ + SWAP R> + SWAP
    LINK-AT-XY ?DUP IF R> DROP NIP NIP EXIT THEN NEXT 2DROP 0 ;
: TAP       ( x y -- )
  DUP SEEN-H < 0= IF SEEN-H - TAP-BAR EXIT THEN
  TYPING @ DUP 1 = SWAP 3 = OR IF 2DROP ASKED EXIT THEN  DRAWER @ IF 2DROP SHUT-DRAWER EXIT THEN  2DUP 'TAPPED @ EXECUTE IF 2DROP EXIT THEN
  VIEW-Y @ + SWAP VIEW-X @ + SWAP LINK-NEAR ?DUP IF ['] FOLLOW WHEN-ALONE THEN ;
VARIABLE HELD                      \ 0 nobody, 1 may be a tap, 2 takes the page along, 3 two fingers, 4 is done,
                                   \ 5 stopped a page that went on by itself: no tap, but it may take it along, 6 a script has it
VARIABLE SPEED                     \ up the page, pixels a second, when it goes up
VARIABLE WHEN                      \ it moved last
VARIABLE REST                      \ 1/1000 of pixels still to go
: MSEC      ( ticks -- n ) TICKS SWAP - HZ 3E8 / / 1 MAX 64 MIN ;
: XY        ( i -- n ) 4 * TOUCHES + @ ;
: START     ( -- ) 0 XY FX ! 1 XY FY !  TICKS WHEN !
  SPEED @ 0= IF 1 ELSE 5 THEN  1 XY SEEN-H < 0= IF DROP 1 THEN  HELD !  0 SPEED !  HELD @ 1 = IF 1 'FINGER @ EXECUTE THEN ;
: FAR?      ( -- f ) 0 XY FX @ - ABS  1 XY FY @ - ABS MAX 18 > ;
: DRAG      ( -- )
  FX @ 0 XY - FY @ 1 XY -  2DUP OR 0= IF 2DROP WHEN @ MSEC 50 > IF 0 SPEED ! THEN EXIT THEN
  DUP 3E8 * WHEN @ MSEC / SPEED @ + 2 / SPEED !  TICKS WHEN !
  BY  0 XY FX ! 1 XY FY ! ;
: GLIDE     ( -- )
  SPEED @ 0= HELD @ OR IF EXIT THEN
  WHEN @ MSEC  TICKS WHEN !  DUP SPEED @ * REST @ +  DUP 3E8 / SWAP OVER 3E8 * - REST !      ( ms pixels )
  VIEW-Y @ >R  DUP 0 SWAP BY  VIEW-Y @ R> = AND IF 0 SPEED ! THEN                           \ the end of the page
  SPEED @ * 190 / SPEED @ 0< 2* 1+ +  SPEED @ SWAP -  DUP ABS 28 < IF DROP 0 THEN SPEED ! ;       \ at least 1 less, or it creeps on for ever
VARIABLE P-SCALE                   \ SCALE then
VARIABLE P-APART                   \ how far two fingers were from each other when they came
: APART     ( -- n ) 0 XY 2 XY - ABS  1 XY 3 XY - ABS  2DUP MAX ROT ROT MIN 3 * 8 / +  1 MAX ;     \ nearly
: MID-X     ( -- x ) 0 XY 2 XY + 2 / ;
: MID-Y     ( -- y ) 1 XY 3 XY + 2 / ;
: PINCH-ON  ( -- )
  HELD @ DUP 1 = SWAP 6 = OR IF 4 'FINGER @ EXECUTE THEN                                   \ a script hears no more of it
  APART P-APART !  SCALE @ P-SCALE !  MID-X FX ! MID-Y FY !  PLACES  0 SPEED !  3 HELD ! ;
: PINCH     ( -- )
  MID-X FX ! MID-Y FY !  APART P-SCALE @ * P-APART @ /  20000 ZOOM @ / MAX 90000 ZOOM @ / MIN SCALE !
  P-THERE ;
: LIFTED    ( -- )
  HELD @ 0 HELD !  DUP 1 = OVER 6 = OR IF 3 'FINGER @ EXECUTE THEN  DUP 1 = IF FX @ FY @ TAP THEN
  DUP 2 = IF WHEN @ MSEC 40 > IF 0 SPEED ! THEN  0 REST !  TICKS WHEN ! THEN  3 = IF PINCH-OFF THEN ;
VARIABLE TOLD-X   VARIABLE TOLD-Y
: ?TELL     ( -- ) 0 XY TOLD-X SAME! 1 XY TOLD-Y SAME! AND 0= IF 2 'FINGER @ EXECUTE THEN ;      \ a page that listens knows where it is
: ?MOVED    ( -- ) \ may the page go along? A script may want the finger
  FAR? 0= IF EXIT THEN
  HELD @ 1 = FY @ SEEN-H < AND IF 'KEPT @ EXECUTE DUP 0< IF DROP EXIT THEN  IF 6 HELD ! EXIT THEN  4 'FINGER @ EXECUTE THEN
  FY @ SEEN-H < IF 2 ELSE 4 THEN HELD !  0 XY FX ! 1 XY FY ! ;
: FINGERS?  ( -- )
  'TOUCH @ EXECUTE  DUP 0= IF DROP HELD @ IF LIFTED THEN EXIT THEN
  1 > IF HELD @ 3 = IF PINCH ELSE 1 XY 3 XY MAX SEEN-H < IF PINCH-ON ELSE 4 HELD ! THEN THEN EXIT THEN
  HELD @  DUP 0= IF START THEN  DUP 1 = OVER 6 = OR IF ?TELL THEN
  DUP 1 = OVER 5 = OR IF ?MOVED THEN  DUP 2 = IF DRAG THEN  3 = IF PINCH-OFF 4 HELD ! THEN ;
: CANVAS-FINGER-TURN ( -- ) \ between strips, defer page changes as in a viewer turn during loading
  IN-TURN @ DRAWER @ OR TYPING @ OR IF EXIT THEN
  1 IN-TURN ! ['] FINGERS? CATCH 0 IN-TURN ! THROW ;

\ --- the loop. The prompt over USB or the serial line lives in INKEY ---
CREATE WATCHED VIEW-X , VIEW-Y , SCALE , ZOOM , PAGE# , BAR# ,   CREATE WAS 18 ALLOT       \ shown again if one changes
: ?SHOW     ( -- )
  MORE @  5 FOR R@ 1- 4 * DUP WATCHED + @ @ SWAP WAS + SAME! 0= OR NEXT
  \ Allow 20 ms to show an FPS-only change with the next frame. Showing
  \ the previous picture again can cost a whole refresh during a drag.
  DUP 0= IF BAR# @ FPS-BAR# @ = BAR# @ WAS 14 + @ 1+ = AND IF
    TICKS FPS-LAST @ - HZ 32 / U< IF DROP EXIT THEN THEN THEN
  BAR# @ WAS 14 + SAME! 0= OR IF 'SHOW @ EXECUTE THEN ;
VARIABLE ALL-IN                    \ no picture is wanted where we are
CREATE PLACE VIEW-Y , ZOOM , PAGE# ,   CREATE PLACE-WAS C ALLOT
: ?LOADED   ( -- ) LOADING? 0= LOADER# @ AND IF 0 LOADER# ! 'LOADED @ EXECUTE THEN ;
: PICTURE-HERE ( -- ) 0 HOLD-OFF ! PICTURE-DONE -1 MORE ! ;
: PICTURE-TASK ( -- ) TASK# @ LOADER# !  GET-MINE ;
: PICTURE-PAUSED? ( -- f )
  HELD @ TYPING @ OR MORE @ OR SCALE @ 10000 = 0= OR IF -1 EXIT THEN
  \ At half a viewport per second the remaining glide is within the prefetched rows.
  \ Defer changes to layout until the page has stopped.
  SPEED @ DUP IF ABS SEEN-H 2 / SWAP U< AGAIN? @ OR THEN ;
: ?PICTURE  ( -- ) \ one at a time
  LOADER# @ IF EXIT THEN  PICTURE-PAUSED? IF EXIT THEN
  AGAIN? @ IF 1 ['] LAY-AGAIN WITH-TURNS EXIT THEN
  \ Avoid walking the paint list for every pixel of a slow glide with a warm cache.
  SPEED @ ALL-IN @ AND IF
    PLACE-WAS @ VIEW-Y @ - ABS SEEN-H 8 / U<
    PLACE-WAS 4 + @ ZOOM @ = AND PLACE-WAS 8 + @ PAGE# @ = AND IF EXIT THEN THEN
  -1 3 FOR R@ 1- 4 * DUP PLACE + @ @ SWAP PLACE-WAS + SAME! AND NEXT  ALL-IN @ AND IF EXIT THEN
  VIEW-Y @ SEEN-H PICTURE-NEXT DUP 0= ALL-IN !  0= IF SIZES AGAIN? ! EXIT THEN
  ['] PICTURE-HERE 'LOADED !  ['] PICTURE-TASK S" picture" RUN-TASK 0= IF GET-MINE PICTURE-HERE THEN ;           \ 0: no room for another task
: VIEW-TURN ( -- )
  TICKS TURN-AT @ - LONGEST MAX!  'IDLE @ EXECUTE  FINGERS? GLIDE ?HITS FPS-IDLE ?SHOW
  INKEY ?DUP IF DUP 1B = IF DROP ESCAPED-KEY THEN DO-KEY THEN  TICKS TURN-AT ! ;
' VIEW-TURN 'TURN !
: AMID      ( -- ) \ where a task runs on top of us, see web-os/tasks.fth: our turn in its PAUSE
  DUE? IF 1 IN-TURN !  ['] VIEW-TURN CATCH  0 IN-TURN !  THROW THEN  DISTURBED? IF LOADER# @ ASK-STOP THEN ;
: MADE-AGAIN ( -- ) HANDLES @ IF D-AGAIN KEEP-IN 1 PAGE# +! EXIT THEN  MADE LAY-NEW TARGET-Y ARRIVED ;            \ what was stopped, and nothing else came of it
: ?WISH     ( -- ) WISH @ ?DUP IF 0 WISH !  WISH-N @ SWAP WHEN-ALONE THEN  UNMADE @ LEAVING @ 0= AND IF -1 ['] MADE-AGAIN WITH-TURNS THEN ;
VARIABLE SINCE                     \ since when a change waits for a picture, see HOLD-OFF
: UPDATED   ( -- ) TREE# @ LAYOUTS @ D-UPDATE LAYOUTS @ = SWAP TREE# @ = AND 0= IF ANCHOR KEEP-IN 1 PAGE# +! THEN ;
: ?CHANGED  ( -- ) \ a program has changed the page
  D-CHANGED? 0= IF 0 SINCE ! EXIT THEN  OPENING? @ UNMADE @ OR LEAVING @ OR IF EXIT THEN
  LOADING? IF SINCE @ 0= IF TICKS 1 OR SINCE ! THEN  HOLD-OFF @ HZ 2 / MAX TICKS SINCE @ - OVER < IF DROP EXIT THEN
    2* HZ 8 * MIN HOLD-OFF ! THEN  0 SINCE !
  1 ['] UPDATED WITH-TURNS ;
: VIEW-LOOP ( -- ) \ while a picture comes our turn is every 8 ms, all else is for it
  BEGIN VIEW-TURN ?LOADED ?PICTURE 'DOM-TURN @ EXECUTE ?WISH ?CHANGED  BEGIN PAUSE LOADING? 0= DUE? OR UNTIL  LEAVING @ UNTIL ;
: FIRST-SIGHT ( -- ) OVER-NOW MADE LAY-NEW TARGET-Y ARRIVED ;
: LOOKED-AT ( -- ) -1 ['] FIRST-SIGHT WITH-TURNS  VIEW-LOOP ;
: LOOK-ON   ( -- ) 0 AS-LINES !  ['] LOOKED-AT CATCH  -1 AS-LINES !  0 'MEANWHILE !  NO-LOADER  'DOM-END @ EXECUTE  FPS-RESET KILL-TABS  0 DRAWER !  0 #HITS !  THROW ;
: VIEWER    ( xt -- )
  0 FRAME-BUSY !
  DUP ['] SHOW-CANVAS = IF ['] RING-ANEW 'REDRAW ! THEN  'SHOW !  NO-PICTURES 0 ALL-IN !  0 LEAVING ! 0 TYPING ! 0 HELD ! 0 SPEED !  0 WISH ! 0 AGAIN? ! 0 IN-TURN ! TICKS TURN-AT ! 0 LONGEST !  USUAL ZOOM !  HAVE-PAGE  NOTE# @ IF 2 ELSE 0 THEN NOTICE!
  0 PAINT-END !  0 ARRIVED  -1 MORE !  ['] AMID 'MEANWHILE !  ['] LOOK-ON 'HANDS @ EXECUTE  VIEW-Y @ ZOOM @ / TOP-LINE ! ;
DECIMAL
