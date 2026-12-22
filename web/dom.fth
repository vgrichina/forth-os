\ dom.fth: scripts in a page: its document, events, timers and requests, for JavaScript. See ../BROWSER.md, "Scripts".
\ After view.fth, change.fth, the engine (js.fth and its files) and domjs.fth, which is the larger part, in JavaScript.
\   SCRIPTS                 0: no script runs, 1: only those of pages on our own disk (so it begins), 2: all.   2 SCRIPTS !
\   .CONSOLE                what the scripts have said, and their errors
\   S" document.title" JS-ASK    runs that in the page at hand and shows what comes out
\ A script never sees an address. A node is a host object with a handle of change.fth, and all words here look at what they get.
\ The engine runs in the main program, not in a task (it needs a deep return stack); the viewer has its turn in each PAUSE, see
\ SCRIPTS-TURN. What a finger, a key, the clock and the network want waits in the loop until no script runs: DOM-TURN.
\ To the world outside go only a request (ASK-NET), another page (GO-THERE) and the console: each in one place.
HEX  NATIVE-OFF
VARIABLE SCRIPTS   1 SCRIPTS !
VARIABLE JS-AT     VARIABLE JS-ROOM    0 JS-ROOM !         \ memory: whoever loads this file says where. 0: no scripts
600000 CONSTANT NET-ROOM           \ the last of it is for what the network brings
VARIABLE AWAKE     0 AWAKE !       \ do scripts run in this page?
VARIABLE PAGE-FN                   \ kept: the function that domjs.fth gives us
VARIABLE SPENT     2710 SPENT !    \ ms that a script may take
: NET-AT   ( -- a ) JS-AT @ JS-ROOM @ + NET-ROOM - ;
: MAYBE    ( a u -- xt | 0 ) FIND DUP IF 4 + @ THEN ;       \ a word that may not be there yet

\ --- the console: the oldest half goes if it is full ---
4000 CONSTANT LOG-ROOM   CREATE LOG LOG-ROOM ALLOT   VARIABLE LOG#   0 LOG# !
: HOLDS?   ( a u word u -- f ) \ is it somewhere in there?
  >R SWAP R@ - 1+ 0 MAX  R> SWAP FOR >R 2DUP R@ SAME? IF R> R> DROP 2DROP DROP -1 EXIT THEN  SWAP 1+ SWAP R> NEXT  2DROP DROP 0 ;
VARIABLE 'LOGGED   ' 2DROP 'LOGGED !                       \ ( a u -- ) sees each line, for tests
: +LOG     ( a u -- )
  DUP LOG# @ + LOG-ROOM > IF LOG# @ 2 / >R  LOG LOG# @ + R@ - LOG R@ MOVE  R> LOG# ! THEN
  >R LOG LOG# @ + R@ MOVE  R> LOG# +! ;
CREATE NEW-LINE A C, ALIGN
: TO-LOG     ( a u -- ) LOG-ROOM 4 / MIN  2DUP 'LOGGED @ EXECUTE  +LOG  NEW-LINE 1 +LOG ;
: .CONSOLE ( -- ) LOG LOG# @ FOR COUNT DUP A = IF DROP CR ELSE EMIT THEN NEXT DROP ;

\ --- ms since the page came, a double. TICKS starts over after a minute or two, so they are added up ---
VARIABLE CLOCK-LAST   VARIABLE CLOCK-MS   0 ,
: CLOCK    ( -- d ) TICKS DUP CLOCK-LAST @ - SWAP CLOCK-LAST !  U>F HZ N>F F/ 0 408F4000 F*  CLOCK-MS V@ F+ 2DUP CLOCK-MS V! ;
: MS-HERE  ( -- n ) CLOCK F>V V>INT ;

\ --- nodes: the class of each says what it is. D-OWN has its number + 1, so that change.fth does not free the node ---
CREATE NODE-CLASSES 100 4 * ALLOT   VARIABLE #CLASSES
: CLASS-AT  ( i -- class ) 4 * NODE-CLASSES + @ ;
: +CLASS   ( parent|0 a u -- ) HOST-CLASS #CLASSES @ 4 * NODE-CLASSES + !  1 #CLASSES +! ;
0 CONSTANT C-NODE   2 CONSTANT C-TEXT   3 CONSTANT C-COMMENT   4 CONSTANT C-ELEMENT   6 CONSTANT C-DOCUMENT   7 CONSTANT C-DOCTYPE
8 CONSTANT C-FRAGMENT   9 CONSTANT C-SVG   A CONSTANT C-MATH   B CONSTANT C-HTML   C CONSTANT C-UNKNOWN
: BASE-CLASSES ( -- )
  0 #CLASSES !  0 S" Node" +CLASS  0 CLASS-AT S" CharacterData" +CLASS  1 CLASS-AT S" Text" +CLASS  1 CLASS-AT S" Comment" +CLASS
  0 CLASS-AT S" Element" +CLASS  0 CLASS-AT S" Document" +CLASS  5 CLASS-AT S" HTMLDocument" +CLASS  0 CLASS-AT S" DocumentType" +CLASS
  0 CLASS-AT S" DocumentFragment" +CLASS  4 CLASS-AT S" SVGElement" +CLASS  4 CLASS-AT S" MathMLElement" +CLASS  4 CLASS-AT S" HTMLElement" +CLASS
  B CLASS-AT S" HTMLUnknownElement" +CLASS ;
CREATE TAG-CLASSES 800 ALLOT   VARIABLE TAG-CLASSES#       \ class, length, name; domjs.fth fills it
: TAG-CLASS ( a u -- class | 0 )
  TAG-CLASSES TAG-CLASSES# @ OVER + >R BEGIN DUP R@ U< WHILE      ( a u entry )
    2DUP 1+ C@ = IF >R OVER R@ 2 + 2PICK SAME? R> SWAP IF C@ NIP NIP R> DROP EXIT THEN THEN
    DUP 1+ C@ + 2 + REPEAT R> 2DROP 2DROP 0 ;
: DASH?    ( a u -- f ) FOR COUNT 2D = IF R> 2DROP -1 EXIT THEN NEXT DROP 0 ;
: CLASS-FOR ( node -- class )
  DUP D-KIND  DUP 1 = 0= IF NIP DUP 3 = IF DROP C-TEXT EXIT THEN  DUP 8 = IF DROP C-COMMENT EXIT THEN  9 = IF C-DOCUMENT ELSE C-DOCTYPE THEN EXIT THEN DROP
  DUP D-SPACE ?DUP IF NIP 8 = IF C-SVG ELSE C-MATH THEN EXIT THEN
  D-NAME 2DUP TAG-CLASS ?DUP IF NIP NIP ELSE DASH? IF C-HTML ELSE C-UNKNOWN THEN THEN ;
: ITS-CLASS ( node -- i | -1 ) D-OWN DUP IF @ FF AND THEN 1- ;
: IS-A     ( node i -- ) 1+ SWAP D-OWN ! ;
: NODE>V   ( node -- v )
  DUP 0= IF DROP NULL EXIT THEN  DUP ITS-CLASS 0< IF DUP DUP CLASS-FOR IS-A THEN  DUP ITS-CLASS CLASS-AT HOST ;
: N-ARG    ( i -- node ) ARG C-NODE CLASS-AT HOST? 0= IF S" parameter is not of type 'Node'" JS-TYPEERROR THEN ;
: N0-ARG   ( i -- node | 0 ) DUP ARG NULLISH? IF DROP 0 ELSE N-ARG THEN ;
: T-ARG    ( i -- a u ) ARG V>TEXT ;
: I-ARG    ( i -- n ) ARG V>INT ;
: F-ARG    ( i -- f ) ARG TRUTH ;
: ?TEXT    ( a u -1 | 0 -- v ) IF TEXT>V ELSE NULL THEN ;
VARIABLE EDITS#                     \ one more with each change of the tree
: TOUCHED  ( -- ) 1 EDITS# +! ;
: THIS-NODE ( -- node ) C-NODE CLASS-AT THIS-HOST ;
: G-UP     THIS-NODE D-UP NODE>V ;       : G-FIRST  THIS-NODE D-FIRST NODE>V ;   : G-LAST THIS-NODE D-LAST NODE>V ;
: G-NEXT   THIS-NODE D-NEXT NODE>V ;     : G-PREV   THIS-NODE D-PREV NODE>V ;
: G-KIND   THIS-NODE DUP ITS-CLASS C-FRAGMENT = IF DROP B ELSE D-KIND THEN INT>V ;
: G-INSIDE 0 ARG NULLISH? IF FALSE ELSE 0 N-ARG THIS-NODE D-IN? BOOL>V THEN ;
: NODE-GETTERS ( -- )
  C-NODE CLASS-AT CLASS-PROTO >JS
  S" parentNode" ['] G-UP 0 TOP V@ ACCESSOR  S" firstChild" ['] G-FIRST 0 TOP V@ ACCESSOR  S" lastChild" ['] G-LAST 0 TOP V@ ACCESSOR
  S" nextSibling" ['] G-NEXT 0 TOP V@ ACCESSOR  S" previousSibling" ['] G-PREV 0 TOP V@ ACCESSOR  S" nodeType" ['] G-KIND 0 TOP V@ ACCESSOR
  S" contains" 1 ['] G-INSIDE TOP V@ METHOD  JDROP ;

\ --- what domjs.fth has as $: the tree ---
LIB: DOM-LIB
: X-DOC    D-DOC NODE>V ;   0 M: doc
: X-PART   0 I-ARG DUP 0= IF DROP D-ROOT ELSE 1 = IF D-HEAD ELSE D-BODY THEN THEN NODE>V ;   1 M: part
: X-ELEMENT 1 I-ARG DUP 0< IF DROP C-HTML THEN CLASS-AT 0 T-ARG +CLASS  #CLASSES @ 1- INT>V ;   2 M: element       \ ("HTMLInputElement", class above it or -1)
: X-TAG    \ (name, class): elements of this name are of it
  0 T-ARG  DUP TAG-CLASSES# @ + 7FC > IF S" too many tags" JS-RANGEERROR THEN
  TAG-CLASSES TAG-CLASSES# @ + >R  1 I-ARG R@ C!  DUP R@ 1+ C!  DUP 2 + TAG-CLASSES# +!  R> 2 + SWAP MOVE UNDEF ;   2 M: tag
: X-NAME   0 N-ARG D-NAME TEXT>V ;   1 M: name
: X-SPACE  0 N-ARG D-SPACE INT>V ;   1 M: space
: X-ATTR   0 N-ARG 1 T-ARG D-ATTR@ ?TEXT ;   2 M: attr
: X-ATTRAT 0 N-ARG 1 I-ARG D-ATTR# IF 2DROP TEXT>V ELSE NULL THEN ;   2 M: attrAt
: X-SETATTR 2 T-ARG 0 N-ARG 1 T-ARG D-ATTR! TOUCHED BOOL>V ;   3 M: setAttr
: X-NOATTR 0 N-ARG 1 T-ARG D-ATTR- TOUCHED UNDEF ;   2 M: noAttr
: X-STY    0 N-ARG 1 T-ARG D-STYLE@ ?TEXT ;   2 M: sty
: X-SETSTY 2 T-ARG 0 N-ARG 1 T-ARG D-STYLE! TOUCHED BOOL>V ;   3 M: setSty
: MADE-NODE ( node -- v ) DUP 0= IF S" this page has too many nodes" JS-RANGEERROR THEN NODE>V ;
: X-MAKE   0 T-ARG 1 I-ARG D-NEW NODE>V ;   2 M: make
: X-TEXT   0 T-ARG D-TEXT MADE-NODE ;   1 M: text
: X-COMMENT 0 T-ARG D-COMMENT MADE-NODE ;   1 M: comment
: X-FRAGMENT S" template" 0 D-NEW DUP IF DUP C-FRAGMENT IS-A THEN MADE-NODE ;   0 M: fragment      \ so <tr> may be in it
: X-COPY   0 N-ARG 1 F-ARG D-COPY  DUP IF 0 N-ARG ITS-CLASS C-FRAGMENT = IF DUP C-FRAGMENT IS-A THEN THEN MADE-NODE ;   2 M: copy
: X-PUT    0 N-ARG 1 N-ARG 2 N0-ARG D-PUT TOUCHED BOOL>V ;   3 M: put
: X-OUT    0 N-ARG D-OUT TOUCHED UNDEF ;   1 M: out
: NEXT-IN  ( node root -- node' | 0 ) \ all that is in there, from top to bottom
  OVER D-FIRST ?DUP IF NIP NIP EXIT THEN
  BEGIN 2DUP = IF 2DROP 0 EXIT THEN  OVER D-NEXT ?DUP IF NIP NIP EXIT THEN  SWAP D-UP DUP 0= IF NIP EXIT THEN SWAP AGAIN ;
: NOBODY'S? ( root -- f ) \ has no script a node of this tree?
  DUP BEGIN DUP ITS-CLASS 0< 0= IF 2DROP 0 EXIT THEN  OVER NEXT-IN DUP 0= UNTIL 2DROP -1 ;
: X-EMPTY  0 N-ARG BEGIN DUP D-FIRST ?DUP WHILE DUP D-OUT DUP NOBODY'S? IF D-FREE ELSE DROP THEN REPEAT DROP TOUCHED UNDEF ;   1 M: empty
: X-DATA   0 N-ARG D-TEXT@ TEXT>V ;   1 M: data
: X-SETDATA 1 T-ARG 0 N-ARG D-TEXT! TOUCHED BOOL>V ;   2 M: setData
ROOT GOT                           \ text that comes in pieces
: +GOT     ( a u -- ) UTF8>S GOT @ SWAP CONCAT GOT ! ;
: GOT-ALL  ( -- v ) GOT @ S>V ;
: X-ALL    $EMPTY @ GOT !  0 N-ARG ['] +GOT D-TEXTS GOT-ALL ;   1 M: all
: X-HTML   $EMPTY @ GOT !  0 N-ARG 1 F-ARG ['] +GOT D-AS-HTML GOT-ALL ;   2 M: html
: X-SETHTML 1 T-ARG 0 N-ARG D-HTML! TOUCHED 0= IF S" this page has too many nodes" JS-RANGEERROR THEN UNDEF ;   2 M: setHtml
: X-FIND   \ (root, selector, many?): undefined if we do not know such a selector
  0 N-ARG 1 T-ARG D-SELECT 0= IF DROP UNDEF EXIT THEN
  2 F-ARG 0= IF 0 D-FIND NODE>V EXIT THEN
  0 NEW-ARRAY O>V >JS  0 BEGIN 2DUP D-FIND NIP DUP WHILE DUP NODE>V TOP @ APPEND REPEAT 2DROP JS> ;   3 M: find
: X-FITS   0 N-ARG 1 T-ARG D-SELECT IF D-FITS? BOOL>V ELSE DROP UNDEF THEN ;   2 M: fits
: X-BYID   0 T-ARG DUP IF D-BY-ID ELSE 2DROP 0 THEN NODE>V ;   1 M: byId
VARIABLE NAMES                         \ a class with one object, which has the elements that have an id under their names
: BY-NAME  ( n key -- v -1 | 0 ) NIP DUP 0< 0= IF DROP 0 EXIT THEN  KEY-TEXT DUP IF OVER C@ 3 < ELSE -1 THEN 0= IF D-BY-ID ELSE 2DROP 0 THEN  DUP IF NODE>V -1 THEN ;
: X-NAMES  1 NAMES @ HOST ;   0 M: names
: X-VERSION EDITS# @ INT>V ;   0 M: version

\ --- the layout, and what of it is on the glass ---
: TO-DATE  ( -- ) D-CHANGED? IF ['] D-UPDATE CATCH ?DUP IF DUP CANNOT-GO = IF DROP JS-STOP ELSE THROW THEN THEN THEN ;
: >64      ( n -- ) N>F 0 3F900000 F* F>V >JS ;
: X-BOX    0 N-ARG TO-DATE D-BOX 0= IF 2DROP 2DROP NULL EXIT THEN  >R >R SWAP >64 >64 R> >64 R> >64 4 JARRAY JS> ;   1 M: box
: X-SEEN   0 N-ARG 1 T-ARG TO-DATE D-SEEN ?TEXT ;   2 M: seen
: X-AT     0 I-ARG ZOOM @ * VIEW-X @ +  1 I-ARG ZOOM @ * VIEW-Y @ +  TO-DATE D-AT NODE>V ;   2 M: at
: SMALLER  ( n -- v ) N>F ZOOM @ N>F F/ F>V ;               \ pixels of the glass as those of CSS
: WINDOW-H ( -- n ) GLASS-H BUTTONS-H - USUAL / ;           \ a keyboard or a notice does not make it smaller
CREATE VIEWS 1C ALLOT
: VIEW:    ( xt i -- ) 4 * VIEWS + ! ;
: V0 GLASS-W USUAL / INT>V ;   ' V0 0 VIEW:   : V1 WINDOW-H INT>V ;   ' V1 1 VIEW:   : V2 USUAL INT>V ;   ' V2 2 VIEW:
: V3 VIEW-Y @ SMALLER ;   ' V3 3 VIEW:   : V4 TO-DATE PAGE-W SMALLER ;   ' V4 4 VIEW:   : V5 TO-DATE PAGE-H SMALLER ;   ' V5 5 VIEW:
: V6 QUIRKS @ 1 = BOOL>V ;   ' V6 6 VIEW:
: X-VIEW   0 I-ARG 6 UMIN 4 * VIEWS + @ EXECUTE ;   1 M: view
: LOOK-DOWN-TO ( y -- ) VIEW-Y ! 0 SPEED ! KEEP-IN ;
: X-SCROLL TO-DATE 0 ARG>JS POPNUM V>F ZOOM @ N>F F* F>V V>INT LOOK-DOWN-TO UNDEF ;   1 M: scroll
: X-AIM    0 T-ARG D-BY-ID ?DUP IF TO-DATE D-BOX IF 2DROP NIP ZOOM @ * 40 / LOOK-DOWN-TO ELSE 2DROP 2DROP THEN THEN UNDEF ;   1 M: aim

\ --- what waits for the loop ---
VARIABLE WAKE-AT   -1 WAKE-AT !    \ ms, -1: no timer
VARIABLE FRAME?   VARIABLE LOOKS?   VARIABLE LOOK-DUE   VARIABLE STEP?   VARIABLE RAPT
VARIABLE GO-HOW    -1 GO-HOW !     \ 0 another page, 1 instead of this one, 2 this one again, 3 the one before
CREATE GO-URL URL-ROOM ALLOT   VARIABLE GO-URL#
: X-NOW    CLOCK F>V ;   0 M: now
: X-WAKE   0 I-ARG WAKE-AT ! UNDEF ;   1 M: wake
: X-FRAME  0 F-ARG FRAME? ! UNDEF ;   1 M: frame
: X-LOOK   0 F-ARG DUP LOOKS? ! LOOK-DUE ! UNDEF ;   1 M: look
: X-STEP   -1 STEP? ! UNDEF ;   0 M: step
: X-RAPT   0 I-ARG RAPT ! UNDEF ;   1 M: rapt
: X-LOG    1 T-ARG TO-LOG UNDEF ;   2 M: log
: X-ADDRESS PAGE-ADDRESS TEXT>V ;   0 M: address
: X-GO     0 T-ARG DUP URL-ROOM > IF 2DROP S" too long an address" JS-RANGEERROR THEN  DUP GO-URL# ! GO-URL SWAP MOVE  1 I-ARG GO-HOW ! UNDEF ;   2 M: go
: X-EVAL   0 T-ARG JS-RUN 0= IF JTHROW THEN JS> ;   1 M: eval
0 CONSTANT 'MORE        \ jsmore.fth is gone; MORE-IN would now find jpeg.fth's word of that name
S" JS-JOBS" MAYBE CONSTANT 'JOBS
: JOBS     ( -- ) 'JOBS ?DUP IF EXECUTE THEN ;
: X-JOBS   JOBS UNDEF ;   0 M: jobs
S" 'RANDOM" MAYBE CONSTANT 'CHANCE                          \ of crypto.fth: from the hardware. Without it only a guess
VARIABLE GUESS
: CHANCE   ( -- n ) 'CHANCE DUP IF EXECUTE @ DUP IF EXECUTE 0= IF DROP 0 THEN THEN THEN  ?DUP 0= IF GUESS @ 19660D * TICKS + 3C6EF35F + DUP GUESS ! 10 RSHIFT THEN ;
: X-RANDOM CHANCE FF AND INT>V ;   0 M: random

\ --- fields: what is typed into them, and the keyboard on the glass. TYPING is 2 then ---
VARIABLE FIELD-NODE   0 FIELD-NODE !
S" D-VALUE!" MAYBE CONSTANT 'VALUE!   S" D-CHECK!" MAYBE CONSTANT 'CHECK!   S" D-FOCUS!" MAYBE CONSTANT 'FOCUS!
: SHOW-FIELD ( a u -- ) \ in the line above the keys; the end if it is long
  DUP FF > IF DUP FF - ROT + SWAP DROP FF THEN  DUP TYPED-N ! TYPED-ADDRESS SWAP MOVE CHANGED-BAR ;
: X-SHOW   \ (node, text): the text that a field shows
  1 T-ARG 0 N-ARG 'VALUE! ?DUP IF EXECUTE ELSE DROP 2DROP THEN TOUCHED
  0 N-ARG FIELD-NODE @ = IF 1 T-ARG SHOW-FIELD THEN UNDEF ;   2 M: show
: X-CHECK  'CHECK! IF 1 F-ARG 0 N-ARG 'CHECK! EXECUTE THEN TOUCHED UNDEF ;   2 M: check
: KEYS-OFF ( -- ) 0 FIELD-NODE !  TYPING @ 2 = IF 0 TYPING ! CHANGED-BAR KEEP-IN THEN ;
: X-FOCUS  \ (node or null, does it take text?, its text)
  0 N0-ARG 'FOCUS! ?DUP IF OVER SWAP EXECUTE THEN
  1 F-ARG IF FIELD-NODE !  2 T-ARG SHOW-FIELD  2 TYPING ! CHANGED-BAR KEEP-IN ELSE DROP KEYS-OFF THEN UNDEF ;   3 M: focus

\ --- text and bytes: a text with one character for each byte ---
: BYTES>TEXT ( s a -- u ) \ the bytes themselves
  >R FLAT DUP LEN FOR DUP R@ 1- CHAR@ R> R@ OVER >R + 1- C! NEXT LEN R> DROP ;
: X-UTF8   0 ARG V>S FLAT DUP LEN SWAP WIDE? IF DROP 0 ARG EXIT THEN  0 ARG V>S FLAT C + SWAP
  DUP 3 < 0= IF OVER @ FFFFFF AND BFBBEF = IF 3 - SWAP 3 + SWAP THEN THEN TEXT>V ;   1 M: utf8
: X-TOUTF8 0 T-ARG A>S S>V ;   1 M: toUtf8
: X-LATIN  0 ARG BYTES-OF IF A>S S>V ELSE $EMPTY @ S>V THEN ;   1 M: latin

\ --- requests: one at a time, in a task beside the pictures. All that a page may ask of the network goes through ASK-NET, and
\ all that says whether it may see the answer through MAY-SEE? ---
VARIABLE REQ       0 REQ !         \ 0 none, 1 waits, 2 is on its way, 3 is here
VARIABLE REQ-HOW                   \ 1 fetch, 2 a script, 3 a picture, of which only the size is told
CREATE REQ-URL URL-ROOM ALLOT   VARIABLE REQ-URL#   CREATE REQ-METHOD 10 ALLOT   VARIABLE REQ-METHOD#
2000 CONSTANT REQ-HEADS            \ room for its lines
VARIABLE REQ-HEAD#   VARIABLE REQ-BODY   VARIABLE REQ-BODY#
VARIABLE REQ-CODE   VARIABLE REQ-TEXT   VARIABLE REQ-TEXT#   VARIABLE REQ-W   VARIABLE REQ-H
CREATE REQ-END URL-ROOM ALLOT   VARIABLE REQ-END#          \ where the answer came from
VARIABLE REQ-HEADS#                \ of the answer's head, in the same room: name:value, each with an end of line
CREATE REQ-KEPT URL-ROOM ALLOT
: REQ-TEXT-AT ( -- a ) NET-AT 110000 + ;                    \ heads, up to 100000 of a body, then 400000 for the answer
: KEPT-TEXT ( a u to room -- u ) 2PICK < IF S" too long" JS-RANGEERROR THEN SWAP DUP >R MOVE R> ;
: X-SEND   \ (id, method, address, lines, body, how)
  1 T-ARG REQ-METHOD F KEPT-TEXT REQ-METHOD# !  2 T-ARG REQ-URL URL-ROOM KEPT-TEXT REQ-URL# !
  3 T-ARG NET-AT REQ-HEADS KEPT-TEXT REQ-HEAD# !  NET-AT REQ-HEADS + REQ-BODY !
  4 ARG V>S DUP LEN 100000 > IF S" too long a body" JS-RANGEERROR THEN REQ-BODY @ BYTES>TEXT REQ-BODY# !
  5 I-ARG REQ-HOW !  1 REQ ! UNDEF ;   6 M: send
: X-ABORT  REQ @ 2 = IF NO-LOADER THEN 0 REQ ! UNDEF ;   0 M: abort                     \ what comes nevertheless is for nobody
: ORIGIN-OF   ( url u -- a u ) \ http://host:port
  2DUP + >R  OVER SWAP BEGIN DUP IF OVER C@ 2F = 0= ELSE 0 THEN WHILE STEP REPEAT  2 MIN + ( url a )
  BEGIN DUP R@ U< IF DUP C@ DUP 2F = OVER 3F = OR SWAP 23 = OR 0= ELSE 0 THEN WHILE 1+ REPEAT R> DROP OVER - ;
: SAME-TEXT? ( a u a u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: OUR-ORIGIN? ( url u -- f ) ORIGIN-OF PAGE-ADDRESS ORIGIN-OF SAME-TEXT? ;
: OWN-DISK? ( url u -- f ) \ whatever scheme and port, as for WHAT-IS-AT
  ORIGIN-OF 2DUP WEB? DUP 0= IF 2DROP DROP 0 EXIT THEN  >R R@ - SWAP R> + SWAP  OVER + OVER SWAP S" :" TO-ANY OVER -   ( host u )
  2DUP S" disk" SAME-TEXT? ROT ROT S" here" SAME-TEXT? OR ;
: SECURE-URL? ( url u -- f ) 6 MIN S" https:" SAME-TEXT? ;
: KEPT-URL ( a u to -- u ) >R URL-ROOM MIN R> SWAP DUP >R MOVE R> ;
: MAY-ASK? ( -- f ) \ no page of the network gets at our disk, and none that came over https asks over http
  REQ-URL REQ-URL# @ URL-PARSE DUP 0= IF NIP EXIT THEN  REQ-URL KEPT-URL REQ-URL# !                    \ as all here write it
  REQ-URL REQ-URL# @ WEB? 0= IF 0 EXIT THEN
  REQ-URL REQ-URL# @ OWN-DISK? PAGE-ADDRESS OWN-DISK? 0= AND 0=  PAGE-ADDRESS SECURE-URL? REQ-URL REQ-URL# @ SECURE-URL? 0= AND 0= AND ;
: MAY-SEE? ( -- f ) \ what is from elsewhere may run and be shown, but not be read. domnet.fth knows an exception
  REQ-HOW @ 1 = 0= IF -1 ELSE REQ-END REQ-END# @ OUR-ORIGIN? THEN ;
VARIABLE 'ASK-WEB   0 'ASK-WEB !   \ ( url u -- a u ) of domnet.fth: a request with a method, lines and a body; without it only a plain GET goes out
: BESIDE-IT ( xt -- ) \ what asks changes the address that is typed or loading, and what went wrong with it: both are put back
  NOTE @ >R NOTE# @ >R NEW-ADDRESS# @ >R PLAIN @ >R  NEW-ADDRESS REQ-KEPT URL-ROOM MOVE  REQ-TEXT-AT TEXT-TO !  0 NOTE# !
  CATCH  REQ-KEPT NEW-ADDRESS URL-ROOM MOVE  0 TEXT-TO !  R> PLAIN ! R> NEW-ADDRESS# ! R> NOTE# ! R> NOTE !  DUP STOPPED = IF THROW THEN DROP ;
: ASK-NET  ( -- ) \ all that a page may ask of the world outside. The answer: REQ-CODE, 0 if it may not know, REQ-TEXT, REQ-END
  REQ-URL REQ-URL# @ 2DUP OWN-DISK? 0= 'ASK-WEB @ AND IF 'ASK-WEB @ EXECUTE ELSE
    REQ-METHOD REQ-METHOD# @ S" GET" BYTES= 0= IF 2DROP EXIT THEN
    2DUP ADDRESS! WHAT-IS-AT  NEW-ADDRESS NEW-ADDRESS# @ REQ-END KEPT-URL REQ-END# !  MAY-SEE? IF C8 ELSE DROP 0 0 THEN REQ-CODE ! THEN  REQ-TEXT# ! REQ-TEXT ! ;
: ITS-SIZE? ( -- ) \ of a picture; no more of it is told
  REQ-TEXT @ REQ-TEXT# @ + 3 + -4 AND SPARE !  NET-AT NET-ROOM + SPARE-END !
  REQ-TEXT @ REQ-TEXT# @ ['] PICTURE-OPEN CATCH IF 2DROP 0 0 THEN  REQ-H ! REQ-W !  0 REQ-TEXT# !  REQ-W @ 0= IF 0 REQ-CODE ! THEN ;
: ANSWER-IN ( -- ) \ the task
  0 REQ-CODE !  0 REQ-TEXT# !  0 REQ-HEADS# !  0 REQ-W !  0 REQ-H !
  MAY-ASK? IF ['] ASK-NET BESIDE-IT  REQ-CODE @ REQ-HOW @ 3 = AND IF ITS-SIZE? THEN THEN ;
: REQ-TASK ( -- ) TASK# @ LOADER# !  ANSWER-IN ;
: REQ-DONE ( -- ) REQ @ 2 = IF 3 REQ ! THEN ;
: ?REQUEST ( -- ) \ before the pictures, which use the same task
  REQ @ 2 = LOADER# @ 0= AND IF 1 REQ ! THEN                              \ somebody else stopped it: once more
  REQ @ 1 = LOADER# @ 0= AND IF 2 REQ !  ['] REQ-DONE 'LOADED !
    ['] REQ-TASK S" request" RUN-TASK 0= IF ANSWER-IN REQ-DONE THEN THEN ;

\ --- into the engine, and out of it ---
VARIABLE BUSY      0 BUSY !        \ a script runs
VARIABLE OLD-PAUSE                    \ PAUSE of the others
: SCRIPTS-TURN ( -- ) \ in each PAUSE of a script the viewer has its turn, as while a page is opened. It says stop if somebody wants to go away
  OLD-PAUSE @ ?DUP IF EXECUTE THEN  IN-TURN @ IF EXIT THEN
  DUE? IF 1 IN-TURN !  ['] VIEW-TURN CATCH  0 IN-TURN !  THROW THEN
  WISH @ DUP 0= 0= SWAP 'RESIZE @ = 0= AND LEAVING @ OR IF JS-STOP THEN ;
\ While the engine makes a word, the dictionary is its room for code. If it pauses then, the others (the viewer, the prompt)
\ get the dictionary as it was, and the engine gets its own back after
VARIABLE O-DP   VARIABLE O-LATEST   VARIABLE O-LO   VARIABLE O-SPAN
: OUTSIDE  ( -- ) DP @ O-DP !  LATEST @ O-LATEST !  DP-LO @ O-LO !  DP-SPAN @ O-SPAN ! ;
: MAKING?  ( -- f ) HERE CODE0 @ CODE-END @ WITHIN ;
: BREATH   ( -- )
  MAKING? 0= IF PAUSE OUTSIDE EXIT THEN
  DP @ LATEST @ DP-LO @ DP-SPAN @  O-DP @ DP !  O-LATEST @ LATEST !  O-LO @ DP-LO !  O-SPAN @ DP-SPAN !
  PAUSE  OUTSIDE  DP-SPAN ! DP-LO ! LATEST ! DP !  NATIVE-ON ;
: WITH-SCRIPT ( .. xt -- .. )
  OUTSIDE  SPENT @ JS-LIMIT  'PAUSE @ OLD-PAUSE !  ['] SCRIPTS-TURN 'PAUSE !  -1 BUSY !  CATCH  0 BUSY !  OLD-PAUSE @ 'PAUSE !  THROW ;
: COMPLAINED ( -- ) \ what was thrown is on the JS stack
  JS> ERROR>S S" Uncaught " A>S SWAP CONCAT S>TEXT TO-LOG ;
: PAGE[    ( what -- ) PAGE-FN @ KEPT >JS JUNDEF INT>V >JS ;               \ then its arguments, then
: MENDS    ( -- ) \ nothing inside comes to its end when a script is stopped: timers and events are put in order
  F PAGE[ 1 ['] JS-CALL WITH-SCRIPT IF JS> 2DROP ELSE COMPLAINED THEN ;
: ]PAGE    ( n -- f ) \ n with the first one. f: what it says
  ['] JS-CALL WITH-SCRIPT IF JS> TRUTH ELSE COMPLAINED MENDS 0 THEN  'JOBS IF ['] JOBS WITH-SCRIPT THEN ;
: TELL     ( what -- ) PAGE[ 1 ]PAGE DROP ;
: REJECTED ( p p r r -- ) \ nobody handles this promise: unhandledrejection, or the console
  PAGE-FN @ 0= IF 2DROP 2DROP EXIT THEN  >R >R >R >R C PAGE[ R> R> >JS R> R> >JS 3 JS-CALL IF JDROP ELSE JS> 2DROP THEN ;   ' REJECTED 'JS-REJECTED !
: ARG,     ( n -- ) INT>V >JS ;

\ --- what fingers and keys want, until no script runs. Three cells each: what, x, y ---
40 CONSTANT MOST-WAIT   CREATE WAITS MOST-WAIT C * ALLOT   VARIABLE #WAITS
: WAIT-AT  ( i -- a ) C * WAITS + ;
: +WAIT    ( x y what -- ) \ of moves the last one is enough
  #WAITS @ IF DUP 2 = #WAITS @ 1- WAIT-AT @ 2 = AND IF -1 #WAITS +! THEN THEN
  #WAITS @ MOST-WAIT = IF DROP 2DROP EXIT THEN  #WAITS @ WAIT-AT SWAP OVER ! SWAP OVER 8 + ! 4 + !  1 #WAITS +! ;
: WAIT-1   ( -- x y what ) \ the first
  WAITS DUP 4 + @ SWAP DUP 8 + @ SWAP @  -1 #WAITS +!  WAITS C + WAITS #WAITS @ C * MOVE ;
: SINCE?    ( ticks ms -- f ) HZ 3E8 / * SWAP TICKS SWAP - U> 0= ;
VARIABLE KEEPS     VARIABLE KEEPS-SINCE                     \ 0: we do not know, 1: the page may move, 2: the script keeps the finger
: LISTENS? ( -- f ) AWAKE @ OPENING? @ 0= AND ;         \ not while another page comes: then only the viewer
: CSS-XY   ( -- x y ) 0 XY ZOOM @ /  1 XY ZOOM @ / ;
: FINGER   ( kind -- ) \ 1 comes, 2 moves, 3 goes, 4 the page moves instead
  LISTENS? 0= IF DROP EXIT THEN  DUP 1 = IF 1 XY SEEN-H < 0= IF KEEPS ! EXIT THEN  RAPT @ 0= 1 AND KEEPS !  0 KEEPS-SINCE ! THEN
  DUP 2 > IF FX @ ZOOM @ / FY @ ZOOM @ / ELSE CSS-XY THEN ROT +WAIT ;
: KEPT?    ( -- -1 | 0 | 1 ) \ a finger that moves: wait a little, no, or yes
  LISTENS? 0= IF 0 EXIT THEN  KEEPS @ 1- DUP 0< IF
    KEEPS-SINCE @ 0= IF TICKS 1 OR KEEPS-SINCE ! THEN  KEEPS-SINCE @ C8 SINCE? IF DROP 1 KEEPS ! 0 THEN THEN ;
: TAPPED   ( x y -- f ) LISTENS? DUP IF DROP ZOOM @ / SWAP ZOOM @ / SWAP 5 +WAIT -1 ELSE NIP NIP THEN ;
: KEYED    ( c -- f ) LISTENS? DUP IF DROP 0 6 +WAIT -1 ELSE NIP THEN ;
' FINGER 'FINGER !   ' KEPT? 'KEPT !   ' TAPPED 'TAPPED !   ' KEYED 'KEYED !
: KEY-NAME ( c -- a u | 0 ) \ those that are no letter
  DUP D = OVER A = OR IF DROP S" Enter" EXIT THEN  DUP 8 = OVER 7F = OR IF DROP S" Backspace" EXIT THEN  DUP 1B = IF DROP S" Escape" EXIT THEN
  DUP 9 = IF DROP S" Tab" EXIT THEN  DUP C8 = IF DROP S" ArrowUp" EXIT THEN  DUP D0 = IF DROP S" ArrowDown" EXIT THEN
  DUP CB = IF DROP S" ArrowLeft" EXIT THEN  DUP CD = IF DROP S" ArrowRight" EXIT THEN  DUP C9 = IF DROP S" PageUp" EXIT THEN
  DUP D1 = IF DROP S" PageDown" EXIT THEN  DUP C7 = IF DROP S" Home" EXIT THEN  DUP CF = IF DROP S" End" EXIT THEN  DROP 0 ;
CREATE ONE-KEY 0 ,
: SAY-KEY  ( c -- ) \ what a script leaves alone does what it always does
  DUP 7F > OVER 20 < OR OVER 7F = OR IF DUP KEY-NAME DUP 0= IF 2DROP EXIT THEN ELSE DUP ONE-KEY C! ONE-KEY 1 THEN
  6 PAGE[ TEXT>V >JS 2 ]PAGE IF DROP EXIT THEN  TYPING @ IF DROP ELSE KEY-DOES THEN ;
VARIABLE NO-TAP    0 NO-TAP !      \ a script wanted no more of the finger that has just gone
: SAY-ONE  ( -- )
  WAIT-1 DUP 6 = IF 2DROP SAY-KEY EXIT THEN
  DUP 5 = NO-TAP @ AND IF 2DROP DROP 0 NO-TAP ! EXIT THEN
  DUP 5 = IF PAGE[ SWAP ARG, ARG, 3 ]PAGE DROP EXIT THEN
  4 PAGE[ DUP >R ARG, SWAP ARG, ARG, 0 ARG, 5 ]PAGE  R>                 ( kept? kind )
  0 NO-TAP !  DUP 3 = IF OVER NO-TAP ! THEN
  KEEPS @ IF 2DROP EXIT THEN  SWAP IF DROP 2 KEEPS ! ELSE 2 = IF 1 KEEPS ! THEN THEN ;

\ --- a page begins, and is over ---
VARIABLE SEEN-DOC  0 SEEN-DOC !    \ DOC# of the page that we have looked at
: A-LETTER?  ( c -- f ) 20 OR 61 7B WITHIN ;
: ON-THERE? ( a u -- f ) \ is there anything like onclick=
  FOR COUNT 6F = IF DUP C@ 6E = OVER 2 - C@ 21 < AND IF DUP BEGIN 1+ DUP C@ A-LETTER? 0= UNTIL  C@ 3D = IF R> 2DROP -1 EXIT THEN THEN THEN NEXT DROP 0 ;
: HAS-SCRIPTS? ( -- f ) T script FIRST-OF IF -1 ELSE 3 PAGE'S @ 4 PAGE'S @ ON-THERE? THEN ;
: MAY-RUN? ( -- f ) JS-ROOM @ 0= IF 0 EXIT THEN  SCRIPTS @ DUP 1 = IF DROP PAGE-ADDRESS OWN-DISK? ELSE 2 = THEN ;
VARIABLE EPOCH                     \ one more with each collection
: LIVES    ( node -- ) DUP D-OWN DUP IF @ FF AND DUP IF 1- CLASS-AT HOST-LIVE ELSE 2DROP THEN ELSE 2DROP THEN ;
: EACH-IN  ( root xt -- ) SWAP DUP BEGIN DUP >R 2PICK EXECUTE R> OVER NEXT-IN DUP 0= UNTIL 2DROP DROP ;
: ROOT-OF  ( node -- root ) BEGIN DUP D-UP ?DUP WHILE NIP REPEAT ;
: ALL-ATTACHED ( -- ) 1 EPOCH +!  D-DOC ['] LIVES EACH-IN ;                \ what is in the document lives
: RELATED  ( node -- ) \ and of a tree outside of it all, if one of it does: once for each tree
  ROOT-OF DUP D-DOC = IF DROP EXIT THEN  DUP D-OWN DUP 0= IF 2DROP EXIT THEN
  DUP @ 8 RSHIFT EPOCH @ FFFFFF AND = IF 2DROP EXIT THEN  DUP @ FF AND EPOCH @ 8 LSHIFT OR SWAP !  ['] LIVES EACH-IN ;
: OVER-WITH ( node -- ) \ no script knows it any more
  DUP D-OWN ?DUP 0= IF DROP EXIT THEN  0 SWAP !  ROOT-OF DUP D-DOC = IF DROP EXIT THEN  DUP NOBODY'S? IF D-FREE ELSE DROP THEN ;
: LIVES-OF-NODES ( -- ) #CLASSES @ FOR ['] RELATED ['] OVER-WITH R@ 1- CLASS-AT CLASS-LIFE NEXT  ['] ALL-ATTACHED 'HOST-ROOTS ! ;
: NO-DRAWER ;
VARIABLE 'DRAWERS   ' NO-DRAWER 'DRAWERS !                    \ ( -- ) when a page with scripts begins: domcanvas.fth, and WebGL, bring what
                                                           \ getContext finds. Each does what was in there before it, too
VARIABLE 'DRAWN     ' NO-DRAWER 'DRAWN !                       \ ( -- ) after the scripts of a turn: does the glass have to show something new?
: +CONTEXT ( f a u -- ) \ getContext of that name is this function of a script, KEEP has it; see domcanvas.fth
  E PAGE[ TEXT>V >JS KEPT >JS 3 ]PAGE DROP ;
: SET-PAGE ( -- f ) \ domjs.fth runs; it gives us PAGE-FN
  0 TAG-CLASSES# !  BASE-CLASSES NODE-GETTERS  0 S" WindowProperties" HOST-CLASS NAMES !  ['] BY-NAME 0 NAMES @ HOST-INDEX
  'MORE IF 'MORE WITH-SCRIPT 0= IF COMPLAINED 0 EXIT THEN THEN  DOM-JS DUP 4 + SWAP @ ['] JS-RUN WITH-SCRIPT 0= IF COMPLAINED 0 EXIT THEN
  JUNDEF NEW-OBJECT DOM-LIB OVER INSTALL O>V >JS 1 ['] JS-CALL WITH-SCRIPT 0= IF COMPLAINED 0 EXIT THEN
  JS> KEEP PAGE-FN !  LIVES-OF-NODES  'DRAWERS @ EXECUTE -1 ;
: RESET-ALL ( -- )
  -1 WAKE-AT !  0 FRAME? !  0 LOOKS? !  0 LOOK-DUE !  0 STEP? !  0 RAPT !  -1 GO-HOW !  0 REQ !  0 #WAITS !  0 KEEPS !
  TICKS CLOCK-LAST !  0 0 CLOCK-MS V!  1 EDITS# +! ;
: SLEEPS   ( -- ) \ all that the scripts had is over
  AWAKE @ 0= IF EXIT THEN  0 AWAKE !  REQ @ 2 = LOADER# @ AND IF NO-LOADER THEN  RESET-ALL KEYS-OFF  JS-CLOSE D-OFF ;
: WAKES    ( -- )
  OUTSIDE  RESET-ALL  0 LOG# !  D-ON 0= IF S" no room for its scripts" TO-LOG EXIT THEN
  JS-AT @ JS-ROOM @ NET-ROOM - JS-OPEN  ['] BREATH 'JS-PAUSE !  -1 AWAKE !
  SET-PAGE IF 0 TELL ELSE SLEEPS THEN ;
: ?NEW-PAGE ( -- ) DOC# @ SEEN-DOC @ = IF EXIT THEN  DOC# @ SEEN-DOC !  SLEEPS  MAY-RUN? IF HAS-SCRIPTS? IF WAKES THEN THEN ;

\ --- once in each round of the viewer's loop, alone ---
VARIABLE FRAME-AT   VARIABLE SCROLLED-TO   VARIABLE LOOKED-AT-Y
: ANSWERED ( -- )
  0 REQ !  7 PAGE[ REQ-CODE @ ARG,  NET-AT REQ-HEADS# @ TEXT>V >JS  REQ-END REQ-END# @ TEXT>V >JS  REQ-TEXT @ REQ-TEXT# @ A>S S>V >JS
  REQ-W @ ARG, REQ-H @ ARG,  7 ]PAGE DROP ;
: GO-THERE ( -- ) \ no page of the network leads to our disk by itself
  GO-HOW @ -1 GO-HOW !  DUP 3 = IF DROP STEP-BACK EXIT THEN  DROP  NO-LOADER
  GO-URL GO-URL# @ URL-PARSE DUP 0= IF 2DROP EXIT THEN
  2DUP OWN-DISK? PAGE-ADDRESS OWN-DISK? 0= AND IF 2DROP EXIT THEN  ['] OPEN-URL OPEN-WITH ;
: DOM-TURN ( -- )
  ?NEW-PAGE  AWAKE @ 0= IF EXIT THEN
  #WAITS @ IF SAY-ONE THEN
  REQ @ 3 = IF ANSWERED THEN  ?REQUEST
  STEP? @ IF 0 STEP? ! 1 TELL THEN
  WAKE-AT @ -1 = 0= IF MS-HERE WAKE-AT @ < 0= IF -1 WAKE-AT ! 2 TELL THEN THEN
  VIEW-Y @ SCROLLED-TO SAME! 0= IF 9 TELL THEN
  FRAME? @ FRAME-AT @ 10 SINCE? AND IF TICKS FRAME-AT !  3 TELL THEN
  LOOKS? @ IF EDITS# @ LOOKED-AT-Y SAME! 0= LOOK-DUE @ OR IF 0 LOOK-DUE !  8 TELL THEN THEN
  'DRAWN @ EXECUTE  GO-HOW @ 0< 0= IF GO-THERE THEN ;
' DOM-TURN 'DOM-TURN !   ' SLEEPS 'DOM-END !
: LEAVES   ( -- ) AWAKE @ BUSY @ IN-TURN @ OR 0= AND IF A TELL THEN ;   ' LEAVES 'LEAVES !
: STEPS-BACK ( -- f ) AWAKE @ BUSY @ IN-TURN @ OR 0= AND IF D PAGE[ 1 ]PAGE ELSE 0 THEN ;   ' STEPS-BACK 'BACK !
: JS-ASK   ( a u -- ) \ at the prompt
  AWAKE @ 0= IF 2DROP ." no scripts here" CR EXIT THEN  JS-RUN 0= IF ." threw " THEN JS> JS-SAY CR ;
DECIMAL
