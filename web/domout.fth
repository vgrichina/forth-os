\ domout.fth: the half of dom.fth that knows the glass, fingers and keys, fields, the address, other pages and the network.
\ Right after dom.fth: its methods go into the same DOM-LIB. See ../BROWSER.md, "Scripts", and ISOLATION.md.
\   S" document.title" JS-ASK    runs that in the page at hand and shows what comes out
HEX  NATIVE-OFF

\ --- what of the page is on the glass ---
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

\ --- fields: what is typed into them, and the keyboard on the glass. TYPING is 2 then ---
: SHOW-FIELD ( a u -- ) \ in the line above the keys; the end if it is long
  DUP FF > IF DUP FF - ROT + SWAP DROP FF THEN  DUP TYPED-N ! TYPED-ADDRESS SWAP MOVE CHANGED-BAR ;
: X-SHOW   \ (node, text): the text that a field shows
  1 T-ARG 0 N-ARG 'VALUE! ?DUP IF EXECUTE ELSE DROP 2DROP THEN TOUCHED
  0 N-ARG FIELD-NODE @ = IF 1 T-ARG SHOW-FIELD THEN UNDEF ;   2 M: show
: KEYS-OFF ( -- ) 0 FIELD-NODE !  TYPING @ 2 = IF 0 TYPING ! CHANGED-BAR KEEP-IN THEN ;
: X-FOCUS  \ (node or null, does it take text?, its text)
  0 N0-ARG 'FOCUS! ?DUP IF OVER SWAP EXECUTE THEN
  1 F-ARG IF FIELD-NODE !  2 T-ARG SHOW-FIELD  2 TYPING ! CHANGED-BAR KEEP-IN ELSE DROP KEYS-OFF THEN UNDEF ;   3 M: focus

\ --- requests: all that a page may ask of the network goes through ASK-NET, and all that says whether it may see the answer
\ through MAY-SEE? ---
: X-ABORT  REQ @ 2 = IF NO-LOADER THEN 0 REQ ! UNDEF ;   0 M: abort                     \ what comes nevertheless is for nobody
: ORIGIN-OF   ( url u -- a u ) \ http://host:port
  2DUP + >R  OVER SWAP BEGIN DUP IF OVER C@ 2F = 0= ELSE 0 THEN WHILE STEP REPEAT  2 MIN + ( url a )
  BEGIN DUP R@ U< IF DUP C@ DUP 2F = OVER 3F = OR SWAP 23 = OR 0= ELSE 0 THEN WHILE 1+ REPEAT R> DROP OVER - ;
: SAME-TEXT? ( a u a u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
\ --- Web Storage: bounded RAM, owned by the host, across script heaps ---
80000 CONSTANT STORE-ROOM   20000 CONSTANT STORE-LIMIT
VARIABLE STORE-AT   VARIABLE STORE-USED   0 STORE-AT ! 0 STORE-USED !
CREATE STORE-ORIGIN 200 ALLOT   VARIABLE STORE-ORIGIN#
CREATE STORE-PAGE 200 ALLOT   VARIABLE STORE-PAGE#   VARIABLE STORE-TAB
VARIABLE STORE-SCOPE  VARIABLE STORE-OLD  VARIABLE STORE-LENGTH   VARIABLE STORE-TEXT  VARIABLE STORE-TEXT#
: STORE-INIT ( -- f )
  JS-ROOM @ NET-ROOM STORE-ROOM + STORE-LIMIT + U> IF
    NET-AT STORE-ROOM - STORE-LIMIT - DUP STORE-AT @ = IF DROP ELSE STORE-AT ! 0 STORE-USED ! THEN -1 ELSE 0 THEN ;
: STORE-SCRATCH ( -- a ) STORE-AT @ STORE-ROOM + ;
: STORE-CHOOSE ( url u -- )
  0 STORE-ORIGIN# !  ORIGIN-OF 2DUP WEB? IF
    DUP 200 U> 0= IF DUP STORE-ORIGIN# ! STORE-ORIGIN SWAP MOVE ELSE 2DROP THEN ELSE 2DROP THEN ;
: STORE-PREP ( -- )
  STORE-INIT IF PAGE-ADDRESS STORE-CHOOSE ELSE 0 STORE-ORIGIN# ! THEN
  STORE-ORIGIN# @ DUP STORE-PAGE# ! STORE-ORIGIN STORE-PAGE ROT MOVE  TAB-ID STORE-TAB ! ;
: STORE-DIRECT ( -- )
  STORE-PAGE# @ DUP STORE-ORIGIN# ! STORE-PAGE STORE-ORIGIN ROT MOVE ;
: STORE-FIND ( scope -- rec|0 )
  STORE-SCOPE ! STORE-AT @ DUP STORE-USED @ + >R
  BEGIN DUP R@ U< WHILE
    DUP 4 + @ STORE-SCOPE @ = IF DUP 8 + @ STORE-ORIGIN# @ = IF
      DUP 10 + STORE-ORIGIN STORE-ORIGIN# @ SAME? IF R> DROP EXIT THEN THEN THEN
    DUP @ + REPEAT DROP R> DROP 0 ;
: STORE-DATA ( rec -- a u ) DUP 8 + @ OVER 10 + + SWAP C + @ ;
: STORE-COPY ( from to n -- ) MOVE ;
: STORE-CLEAR ( a n -- ) ERASE ;
: STORE-FAST-MEMORY
  S" RAM-MOVE" FIND IF S" : STORE-COPY RAM-MOVE ;" EVALUATE THEN
  S" RAM-ERASE" FIND IF S" : STORE-CLEAR RAM-ERASE ;" EVALUATE THEN ;
STORE-FAST-MEMORY
: STORE-REMOVE ( rec -- )
  ?DUP IF DUP @ >R DUP R@ + SWAP STORE-AT @ STORE-USED @ + 2PICK - STORE-COPY
    R@ NEGATE STORE-USED +! STORE-AT @ STORE-USED @ + R> STORE-CLEAR THEN ;
: STORE-SAVE ( a u scope -- f )
  STORE-FIND STORE-OLD ! STORE-TEXT# ! STORE-TEXT !
  STORE-TEXT @ STORE-TEXT# @ S" []" SAME-TEXT? IF STORE-OLD @ STORE-REMOVE -1 EXIT THEN
  STORE-TEXT# @ STORE-LIMIT U> IF 0 EXIT THEN
  STORE-ORIGIN# @ STORE-TEXT# @ + 13 + -4 AND STORE-LENGTH !
  STORE-USED @ STORE-OLD @ ?DUP IF @ - THEN STORE-LENGTH @ + STORE-ROOM U> IF 0 EXIT THEN
  STORE-OLD @ STORE-REMOVE  STORE-AT @ STORE-USED @ + >R
  STORE-LENGTH @ R@ !  STORE-SCOPE @ R@ 4 + !  STORE-ORIGIN# @ R@ 8 + !  STORE-TEXT# @ R@ C + !
  STORE-ORIGIN R@ 10 + STORE-ORIGIN# @ STORE-COPY
  STORE-TEXT @ R> 10 + STORE-ORIGIN# @ + STORE-TEXT# @ STORE-COPY  STORE-LENGTH @ STORE-USED +! -1 ;
: STORE-END ( tab -- ) \ remove this closed tab's session data, preserving every origin's local storage
  ?DUP 0= IF EXIT THEN STORE-SCOPE !
  STORE-AT @ BEGIN DUP STORE-AT @ STORE-USED @ + U< WHILE
    DUP 4 + @ STORE-SCOPE @ = IF DUP STORE-REMOVE ELSE DUP @ + THEN REPEAT DROP ;
' STORE-END 'TAB-SESSION-END !
: STORAGE-SCOPE ( -- scope ) 0 F-ARG IF STORE-TAB @ ELSE 0 THEN ;
: X-STORAGE-READ
  STORE-DIRECT STORE-ORIGIN# @ 0= IF NULL EXIT THEN STORAGE-SCOPE STORE-FIND ?DUP IF STORE-DATA ELSE S" []" THEN TEXT>V ;  1 M: storageRead
: X-STORAGE-WRITE
  STORE-DIRECT STORE-ORIGIN# @ 0= IF FALSE EXIT THEN 1 T-ARG STORAGE-SCOPE STORE-SAVE BOOL>V ;  2 M: storageWrite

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
: REQ-NOTHING ;   VARIABLE 'REQ-PIXELS   ' REQ-NOTHING 'REQ-PIXELS !      \ ( -- ) then; domapi.fth keeps its pixels, for new Image()
: ITS-SIZE? ( -- ) \ of a picture; no more of it is told
  REQ-TEXT @ REQ-TEXT# @ + 3 + -4 AND SPARE !  NET-AT NET-ROOM + SPARE-END !
  REQ-TEXT @ REQ-TEXT# @ ['] PICTURE-OPEN CATCH IF 2DROP 0 0 THEN  REQ-H ! REQ-W !  'REQ-PIXELS @ EXECUTE  0 REQ-TEXT# !  REQ-W @ 0= IF 0 REQ-CODE ! THEN ;
: ANSWER-IN ( -- ) \ the task
  0 REQ-CODE !  0 REQ-TEXT# !  0 REQ-HEADS# !  0 REQ-W !  0 REQ-H !
  MAY-ASK? IF ['] ASK-NET BESIDE-IT  REQ-CODE @ REQ-HOW @ 3 = AND IF ITS-SIZE? THEN THEN ;
: REQ-TASK ( -- ) TASK# @ LOADER# !  ANSWER-IN ;
: REQ-DONE ( -- ) REQ @ 2 = IF 3 REQ ! THEN ;
: ?REQUEST ( -- ) \ before the pictures, which use the same task
  REQ @ 2 = LOADER# @ 0= AND IF 1 REQ ! THEN                              \ somebody else stopped it: once more
  REQ @ 1 = LOADER# @ 0= AND IF 2 REQ !  ['] REQ-DONE 'LOADED !
    ['] REQ-TASK S" request" RUN-TASK 0= IF ANSWER-IN REQ-DONE THEN THEN ;

\ --- into the engine ---
: SCRIPTS-TURN ( -- ) \ in each PAUSE of a script the viewer has its turn, as while a page is opened. It says stop if somebody wants to go away
  OLD-PAUSE @ ?DUP IF EXECUTE THEN  IN-TURN @ IF EXIT THEN
  \ On the JS VM the script is suspended while the host draws. Do not charge that viewer time to its script budget.
  DUE? IF TICKS >R 1 IN-TURN !  ['] VIEW-TURN CATCH  0 IN-TURN !  TICKS R> - ARCH @ 3 = AND T-LAST +!  THROW THEN
  WISH @ DUP 0= 0= SWAP 'RESIZE @ = 0= AND LEAVING @ OR IF JS-STOP THEN ;
' SCRIPTS-TURN 'SCRIPTS-TURN !

\ --- fingers and keys ---
: CSS-XY   ( -- x y ) 0 XY ZOOM @ /  1 XY ZOOM @ / ;
: FINGER   ( kind -- ) \ 1 comes, 2 moves, 3 goes, 4 the page moves instead
  LISTENS? 0= IF DROP EXIT THEN  DUP 1 = IF 1 XY SEEN-H < 0= IF KEEPS ! EXIT THEN  RAPT @ 0= 1 AND KEEPS !  0 KEEPS-SINCE ! THEN
  DUP 2 > IF FX @ ZOOM @ / FY @ ZOOM @ / ELSE CSS-XY THEN ROT +WAIT ;
: KEPT?    ( -- -1 | 0 | 1 ) \ a finger that moves: wait a little, no, or yes
  LISTENS? 0= IF 0 EXIT THEN  KEEPS @ 1- DUP 0< IF
    KEEPS-SINCE @ 0= IF TICKS 1 OR KEEPS-SINCE ! THEN  KEEPS-SINCE @ C8 SINCE? IF DROP 1 KEEPS ! 0 THEN THEN ;
: TAPPED   ( x y -- f ) LISTENS? DUP IF DROP ZOOM @ / SWAP ZOOM @ / SWAP 5 +WAIT -1 ELSE NIP NIP THEN ;
: KEYED    ( c -- f ) LISTENS? DUP IF DROP 0 6 +WAIT -1 ELSE NIP THEN ;
: KEY-LEFT ( c -- ) TYPING @ IF DROP ELSE KEY-DOES THEN ;   ' KEY-LEFT 'KEY-LEFT !
' FINGER 'FINGER !   ' KEPT? 'KEPT !   ' TAPPED 'TAPPED !   ' KEYED 'KEYED !

\ --- a page begins, and is over ---
VARIABLE SEEN-DOC  0 SEEN-DOC !    \ DOC# of the page that we have looked at
: MAY-RUN? ( -- f ) \ here: those of our disk with 1 or 2, all with 3. With 2 a page of the network has a box, see boxview.fth
  JS-ROOM @ 0= IF 0 EXIT THEN  SCRIPTS @ DUP 3 = IF DROP -1 EXIT THEN  IF PAGE-ADDRESS OWN-DISK? ELSE 0 THEN ;
: NO-MEDIA-END ;
VARIABLE 'MEDIA-END  ' NO-MEDIA-END 'MEDIA-END !
: SLEEPS   ( -- ) \ all that the scripts had is over
  AWAKE @ 0= IF EXIT THEN  0 AWAKE !  'MEDIA-END @ EXECUTE  REQ @ 2 = LOADER# @ AND IF NO-LOADER THEN  RESET-ALL KEYS-OFF  JS-CLOSE D-OFF ;
: WAKES    ( -- )
  OUTSIDE  RESET-ALL STORE-PREP  0 LOG# !  D-ON 0= IF S" no room for its scripts" TO-LOG EXIT THEN
  JS-AT @ JS-ROOM @ NET-ROOM - STORE-ROOM - STORE-LIMIT - JS-OPEN  ['] BREATH 'JS-PAUSE !  -1 AWAKE !
  SET-PAGE IF 0 TELL ELSE SLEEPS THEN ;
: ?NEW-PAGE ( -- ) DOC# @ SEEN-DOC @ = IF EXIT THEN  DOC# @ SEEN-DOC !  SLEEPS  MAY-RUN? IF HAS-SCRIPTS? IF WAKES THEN THEN ;

\ --- once in each round of the viewer's loop, alone ---
VARIABLE FRAME-AT   VARIABLE SCROLLED-TO   VARIABLE LOOKED-AT-Y
: GO-THERE ( -- ) \ no page of the network leads to our disk by itself
  GO-HOW @ -1 GO-HOW !  DUP 3 = IF DROP STEP-BACK EXIT THEN  DROP  NO-LOADER
  GO-URL GO-URL# @ URL-PARSE DUP 0= IF 2DROP EXIT THEN
  2DUP OWN-DISK? PAGE-ADDRESS OWN-DISK? 0= AND IF 2DROP EXIT THEN  ['] OPEN-URL OPEN-WITH ;
: DOM-TURN ( -- )
  ?NEW-PAGE  AWAKE @ 0= IF EXIT THEN
  #WAITS @ FOR #WAITS @ IF SAY-ONE THEN NEXT  \ give the waiting fingers and keys their turn before another frame
  REQ @ 3 = IF ANSWERED THEN  ?REQUEST
  STEP? @ IF 0 STEP? ! 1 TELL THEN
  WAKE-AT @ -1 = 0= IF MS-HERE WAKE-AT @ < 0= IF -1 WAKE-AT ! 2 TELL THEN THEN
  VIEW-Y @ SCROLLED-TO SAME! 0= IF 9 TELL THEN
  FRAME? @ FRAME-AT @ 10 SINCE? AND FRAME-BUSY @ 0= AND IF TICKS FRAME-AT !  BEGIN 3 PAGE[ 1 ]PAGE 0= UNTIL THEN
  LOOKS? @ IF EDITS# @ LOOKED-AT-Y SAME! 0= LOOK-DUE @ OR IF 0 LOOK-DUE !  8 TELL THEN THEN
  'DRAWN @ EXECUTE  GO-HOW @ 0< 0= IF GO-THERE THEN ;
' DOM-TURN 'DOM-TURN !   ' SLEEPS 'DOM-END !
: LEAVES   ( -- ) AWAKE @ BUSY @ IN-TURN @ OR 0= AND IF A TELL THEN ;   ' LEAVES 'LEAVES !
: STEPS-BACK ( -- f ) AWAKE @ BUSY @ IN-TURN @ OR 0= AND IF D PAGE[ 1 ]PAGE ELSE 0 THEN ;   ' STEPS-BACK 'BACK !
: JS-ASK   ( a u -- ) \ at the prompt
  AWAKE @ 0= IF 2DROP ." no scripts here" CR EXIT THEN  JS-RUN 0= IF ." threw " THEN JS> JS-SAY CR ;

\ Direct viewer damage tracking. An isolated page reports canvas edits via its normal page port.
: NO-FRAME ( node -- f ) DROP 0 ;
VARIABLE 'CANVAS-FRAME?   ' NO-FRAME 'CANVAS-FRAME? !
: FPS-CANVAS-BOX ( node -- f ) LAID-AT DUP 0 > IF DUP 1+ 0 D-BOUNDS? ELSE DROP 0 THEN ;
: FPS-VISIBLE? ( -- f ) \ the canvas's laid out box intersects the view
  U-RIGHT @ VIEW-X @ >  U-LEFT @ VIEW-X @ GLASS-W FPS-EXTENT + < AND
  U-DOWN @ VIEW-Y @ > AND  U-TOP @ VIEW-Y @ SEEN-H FPS-EXTENT + < AND ;
: FPS-CANVAS ( mask -- ) FPS-ENABLED @ IF FPS-VISIBLE? IF FPS-MARK EXIT THEN THEN DROP ;
: CANVAS-REDRAW ( y h -- ) \ CPU scaling can take longer than the interval between finger positions
  'REDRAW @ ['] RING-ANEW = 0= IF 'REDRAW @ EXECUTE EXIT THEN
  OVER + R-END @ MIN SWAP R-TOP @ MAX SWAP OVER -
  BEGIN DUP 0 > WHILE DUP 80 MIN >R OVER R@ RING-ANEW
    R@ - SWAP R> + SWAP  CANVAS-FINGER-TURN REPEAT 2DROP ;
: CANVAS-NEW ( node -- ) \ its lines of the glass are painted again; if the page is laid out anew, all is
  -1 MORE ! DUP 'CANVAS-FRAME? @ EXECUTE IF DROP EXIT THEN D-CHANGED? FPS-ENABLED @ 0= AND IF DROP EXIT THEN  FPS-CANVAS-BOX IF
    1 FPS-CANVAS  D-CHANGED? 0= IF
      'RECT-REDRAW @ RECT-REDRAW-WHEN @ 'REDRAW @ = AND IF
        U-LEFT @ U-RIGHT @ OVER - U-TOP @ U-DOWN @ OVER - 'RECT-REDRAW @ EXECUTE
      ELSE U-TOP @ U-DOWN @ OVER - CANVAS-REDRAW THEN THEN THEN ;
DECIMAL
