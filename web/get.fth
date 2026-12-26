\ get.fth: pages at the prompt, and the style sheets they link to, see ../BROWSER.md. Needs text.fth, and css.fth for SHEETS.
\   S" https://example.com" GET PARSE      also a file: S" /web/start.htm" GET PARSE
\   SHEETS 360 LAYOUT                      SHEETS is not needed if the page has its style in itself
\ If there is nothing to get, it says why, and the page is empty.
HEX
140 PAGE-ROOM LINKED   4 PAGE-ROOM #LINKED             \ up to 10 sheets: sum of the address as the page has it, text, length,
VARIABLE FROM-A   VARIABLE FROM-U                      \ and the address of what asks for it, later its own
: LINKED#  ( i -- a ) 14 * LINKED + ;
: ROOM-OK? ( -- f ) WEB-END WEB> @ - 800000 < 0= ;
: ?LOAD    ( xt -- f ) \ LOAD-PAGE or HOME-LOAD: what is at NEW-ADDRESS; it becomes THE-PAGE
  HASTE @ IF DROP 0 EXIT THEN  0 NOTE# !  CATCH ?DUP IF CANNOT-GO = 0= IF S" it cannot be read" NOTE# ! NOTE ! THEN 0 ELSE -1 THEN ;
: KEPT     ( -- a u ) 3 PAGE'S @ 4 PAGE'S @  2DUP + FREE-FROM ;       \ its text stays
: GET      ( a u -- a u )
  0 #LINKED !  ROOM-OK? 0= IF WEB-AT WEB> ! NO-PAGE THE-PAGE ! THEN
  ADDRESS DUP IF KEEP-TYPED ADDRESS! ['] HOME-LOAD ?LOAD 0 TYPED# ! ELSE 2DROP S" a bad address" NOTE# ! NOTE ! 0 THEN
  IF KEPT PAGE-ADDRESS BASED ELSE NOTE @ NOTE# @ TYPE CR 0 0 THEN ;
: LINKED?  ( href u -- entry | 0 ) NAME-HASH #LINKED @ FOR R@ 1- LINKED# 2DUP @ = IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;
: AT-HAND  ( href u -- a u ) LINKED? DUP IF DUP 4 + @ SWAP 8 + @ EXIT THEN 0 ;
: WANTED,  ( href u -- 0 0 ) \ for 'SHEET: only notes it
  2DUP LINKED? 0= OVER AND #LINKED @ 10 < AND IF 2DUP NAME-HASH #LINKED @ LINKED# >R  R@ !  R@ 8 + !  R@ 4 + !
    FROM-A @ R@ C + !  FROM-U @ R> 10 + !  1 #LINKED +! ELSE 2DROP THEN 0 0 ;
: A-SHEET  ( entry -- ) \ from its address to its text, and what that imports
  >R  R@ C + @ R@ 10 + @  R@ 4 + @ R@ 8 + @  0 R@ 8 + !  TO-HREF URL-JOIN  DUP ROOM-OK? AND IF
    2DUP ADDRESS!  WEB> @ FROM-A ! DUP FROM-U !  WEB> @ SWAP DUP 3 + -4 AND WEB> +! RAM-MOVE  FROM-A @ R@ C + !  FROM-U @ R@ 10 + !
    THE-PAGE @ >R  ['] LOAD-PAGE ?LOAD IF KEPT ELSE 0 0 THEN  R> THE-PAGE !  2DUP R@ 8 + ! R@ 4 + !  ['] IMPORTS READING-IT ELSE 2DROP THEN R> DROP ;
: SHEETS   ( -- ) \ fetches what the page links to, and parses it again behind that
  GIVE-WAY
  3 PAGE'S @ 4 PAGE'S @ + TXT-END @ = THE-PAGE @ NO-PAGE = 0= AND 0= IF EXIT THEN
  FIND-BASE  BASE-URL FROM-A ! BASE-URL# @ FROM-U !  0 #LINKED !  ['] WANTED, 'SHEET !  FIND-SHEETS
  #SHEETS @ FOR #SHEETS @ R@ - 8 * SHEET-LIST + DUP @ SWAP 4 + @ ['] IMPORTS READING-IT NEXT
  #LINKED @ IF  0 PAINT-END !
    NOTE @ >R NOTE# @ >R  0 BEGIN DUP #LINKED @ < WHILE DUP LINKED# A-SHEET 1+ REPEAT DROP  R> NOTE# ! R> NOTE !  ['] AT-HAND 'SHEET !
    PAGE-ADDRESS ADDRESS!  5 PAGE'S @ PLAIN !  3 PAGE'S @ 4 PAGE'S @ PARSE  0 PLAIN ! THEN  ['] AT-HAND 'SHEET ! ;

\ --- beside the old page. While the viewer has its turns (OPENING?), the page on the glass stays whole until the new one is laid out:
\     .. texts of older pages | text | tree, styles, boxes | PAINT-ROOM | the new one .. WEB-END
\ The new one is made behind the old one and moves down over it when it is done: then all is as if there had been one page only.
\ If it does not fit there, FULL is thrown, and whoever began it does it again with all the room, and only the bar on the glass ---
80000 CONSTANT PAINT-ROOM
: BESIDE?  ( bytes -- f ) \ does the page on the glass stay, with so much room for a new one? Then WEB> is there, and the variables are the new one's
  LISTS @ PAINT-ROOM + 3 + -4 AND DUP TWIN-AT !  WEB-END SWAP - > 0=
  PAINT-END @ 0= 0= AND  OPENING? @ 0= 0= AND  TWIN @ 0= AND  DUP 0= IF EXIT THEN
  TWIN-AT @ PAINT-END !  TWIN-A TWIN-B TWIN# RAM-MOVE  2 TWIN !  0 PAINT-END !  HANDLES @ ?DUP 0= IF WEB> @ THEN TWIN-TO !  TWIN-AT @ WEB> ! ;
: OTHER-BASE ( -- ) BASE-1 BASE-2 BASE-AT @ OVER = IF DROP ELSE NIP THEN BASE-AT ! ;
: TEXT-BESIDE ( bytes -- ) \ sheets want 8 MB, see ROOM-OK?
  WEB-END WEB> @ - 800000 < 0= IF DUP 900000 + BESIDE? ELSE 0 THEN IF DROP OTHER-BASE ELSE NOT-BESIDE THEN ;
' TEXT-BESIDE 'BESIDE !
: TREE-BESIDE ( -- ) \ the same tree once more, to be laid out there
  NODES @ DUP TWIN-TO !  TWIN-AT @ DUP NODES !  #NODES @ C * CELLS> ;
: LOWER    ( a -- ) \ the address there is one in what moves down
  DUP @ TWIN-AT @ LISTS @ 1+ WITHIN IF TWIN-TO @ TWIN-AT @ - SWAP +! ELSE DROP THEN ;
: LOWER-ALL ( a n step -- ) SWAP FOR OVER LOWER TUCK + SWAP NEXT 2DROP ;
CREATE LOWERED WEB> , NODES , LAID> , BOXES , CHUNKS , CLIPS , STUCKS , STYLES-TOP , TXT-END , THE-PAGE ,
: LOWER-LONGS ( -- ) \ addresses of pictures in sheets
  LONGS @ DUP LONGS> @ + SWAP 1000 + BEGIN 2DUP > WHILE DUP 4 + @ 2 = IF DUP 8 + LOWER THEN  DUP @ + 4 + REPEAT 2DROP ;
: LOWER-LETTERS ( -- )
  BOXES @ BEGIN DUP CHUNKS @ < WHILE DUP KIND-OF 1 = IF DUP C + LOWER THEN 14 + REPEAT DROP ;
: UP-THERE ( from to bytes -- ) 2 RSHIFT FOR OVER R@ 1- 4 * + @ OVER R@ 1- 4 * + ! NEXT 2DROP ;       \ the last first
: SETTLED  ( -- ) \ the new page is laid out, the old one is over
  TWIN @ 2 = IF
    NODES @ 4 + #NODES @ C LOWER-ALL  LOWER-LETTERS  LOWER-LONGS  LINKED 4 + #LINKED @ 14 LOWER-ALL  LINKED C + #LINKED @ 14 LOWER-ALL
    CHUNKS @ #CHUNKS @ 14 LOWER-ALL  CHUNKS @ 4 + #CHUNKS @ 14 LOWER-ALL  THE-PAGE @ TWIN-AT @ U< 0= IF 3 PAGE'S LOWER THEN
    A FOR R@ 1- 4 * LOWERED + @ LOWER NEXT  1000 LONGS +! LONGS LOWER -1000 LONGS +!        \ it counts from before its first: in a small page that is before the tree
    TWIN-AT @ TWIN-TO @ LISTS @ TWIN-AT @ - 3 + >R 2DUP < IF R> UP-THERE ELSE R> CELLS> THEN  LISTS LOWER  -1 LAST-NODE ! THEN  0 TWIN ! ;
: NO-TWIN  ( -- ) \ the new page is not wanted, or has no room: the old one is as it was, if there is one
  TWIN @ 2 = IF TWIN-B TWIN-A TWIN# RAM-MOVE  WEB-END -4 AND PAINT-END ! THEN  TWIN @ 1 = IF -1 UNMADE ! THEN  0 TWIN ! ;
: ALONE-NOW ( -- ) \ no room beside the old page for this new text: its record and text move over the old page
  THE-PAGE @ TWIN-TO @ 4 PAGE'S @ 3 PAGE'S @ + THE-PAGE @ - 3 + CELLS>
  TWIN-TO @ THE-PAGE @ - 3 PAGE'S @ +  TWIN-TO @ THE-PAGE !  3 PAGE'S !  0 TWIN !  0 PAINT-END ! ;
DECIMAL
