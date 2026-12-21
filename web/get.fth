\ get.fth: pages at the prompt, and the style sheets they link to, see ../BROWSER.md. Needs text.fth, and css.fth for SHEETS.
\   S" https://example.com" GET PARSE      also a file: S" /web/start.htm" GET PARSE
\   SHEETS 360 LAYOUT                      SHEETS is not needed if the page has its style in itself
\ If there is nothing to get, it says why, and the page is empty.
HEX
CREATE LINKED 140 ALLOT  VARIABLE #LINKED              \ up to 10 sheets: sum of the address as the page has it, text, length,
VARIABLE FROM-A   VARIABLE FROM-U                      \ and the address of what asks for it, later its own
: LINKED#  ( i -- a ) 14 * LINKED + ;
: ROOM-OK? ( -- f ) WEB-END WEB> @ - 800000 < 0= ;
: ?LOAD    ( -- f ) \ what is at NEW-ADDRESS; it becomes THE-PAGE
  HASTE @ IF 0 EXIT THEN  0 NOTE# !  ['] LOAD-PAGE CATCH ?DUP IF CANNOT-GO = 0= IF S" it cannot be read" NOTE# ! NOTE ! THEN 0 ELSE -1 THEN ;
: KEPT     ( -- a u ) 3 PAGE'S @ 4 PAGE'S @  2DUP + 3 + -4 AND WEB> ! ;       \ its text stays
: GET      ( a u -- a u )
  0 #LINKED !  ROOM-OK? 0= IF WEB-AT WEB> ! NO-PAGE THE-PAGE ! THEN
  ADDRESS DUP IF ADDRESS! ?LOAD ELSE 2DROP S" a bad address" NOTE# ! NOTE ! 0 THEN
  IF KEPT PAGE-ADDRESS BASED ELSE NOTE @ NOTE# @ TYPE CR 0 0 THEN ;
: LINKED?  ( href u -- entry | 0 ) NAME-HASH #LINKED @ FOR R@ 1- LINKED# 2DUP @ = IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;
: AT-HAND  ( href u -- a u ) LINKED? DUP IF DUP 4 + @ SWAP 8 + @ EXIT THEN 0 ;
: WANTED,  ( href u -- 0 0 ) \ for 'SHEET: only notes it
  2DUP LINKED? 0= OVER AND #LINKED @ 10 < AND IF 2DUP NAME-HASH #LINKED @ LINKED# >R  R@ !  R@ 8 + !  R@ 4 + !
    FROM-A @ R@ C + !  FROM-U @ R> 10 + !  1 #LINKED +! ELSE 2DROP THEN 0 0 ;
: A-SHEET  ( entry -- ) \ from its address to its text, and what that imports
  >R  R@ C + @ R@ 10 + @  R@ 4 + @ R@ 8 + @  0 R@ 8 + !  TO-HREF URL-JOIN  DUP ROOM-OK? AND IF
    2DUP ADDRESS!  WEB> @ FROM-A ! DUP FROM-U !  WEB> @ SWAP DUP 3 + -4 AND WEB> +! MOVE  FROM-A @ R@ C + !  FROM-U @ R@ 10 + !
    THE-PAGE @ >R  ?LOAD IF KEPT ELSE 0 0 THEN  R> THE-PAGE !  2DUP R@ 8 + ! R@ 4 + !  ['] IMPORTS READING-IT ELSE 2DROP THEN R> DROP ;
: SHEETS   ( -- ) \ fetches what the page links to, and parses it again behind that
  GIVE-WAY
  3 PAGE'S @ 4 PAGE'S @ + TXT-END @ = THE-PAGE @ NO-PAGE = 0= AND 0= IF EXIT THEN
  FIND-BASE  BASE-URL FROM-A ! BASE-URL# @ FROM-U !  0 #LINKED !  ['] WANTED, 'SHEET !  FIND-SHEETS
  #SHEETS @ FOR #SHEETS @ R@ - 8 * SHEET-LIST + DUP @ SWAP 4 + @ ['] IMPORTS READING-IT NEXT
  #LINKED @ IF  0 PAINT-END !
    NOTE @ >R NOTE# @ >R  0 BEGIN DUP #LINKED @ < WHILE DUP LINKED# A-SHEET 1+ REPEAT DROP  R> NOTE# ! R> NOTE !  ['] AT-HAND 'SHEET !
    PAGE-ADDRESS ADDRESS!  5 PAGE'S @ PLAIN !  3 PAGE'S @ 4 PAGE'S @ PARSE  0 PLAIN ! THEN  ['] AT-HAND 'SHEET ! ;
DECIMAL
