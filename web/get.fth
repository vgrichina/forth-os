\ get.fth: pages at the prompt, and the style sheets they link to, see ../BROWSER.md. Needs text.fth, and css.fth for SHEETS.
\   S" https://example.com" GET PARSE      also a file: S" /web/start.htm" GET PARSE
\   SHEETS 360 LAYOUT                      SHEETS is not needed if the page has its style in itself
\ If there is nothing to get, it says why, and the page is empty.
HEX
CREATE LINKED C0 ALLOT   VARIABLE #LINKED              \ up to 10 sheets: sum of the address as the page has it, text, length
: LINKED#  ( i -- a ) C * LINKED + ;
: ROOM-OK? ( -- f ) WEB-END WEB> @ - 800000 < 0= ;
: ?LOAD    ( -- f ) \ what is at NEW-ADDRESS; it becomes THE-PAGE
  0 NOTE# !  ['] LOAD-PAGE CATCH ?DUP IF CANNOT-GO = 0= IF S" it cannot be read" NOTE# ! NOTE ! THEN 0 ELSE -1 THEN ;
: KEPT     ( -- a u ) 3 PAGE'S @ 4 PAGE'S @  2DUP + 3 + -4 AND WEB> ! ;       \ its text stays
: GET      ( a u -- a u )
  0 #LINKED !  ROOM-OK? 0= IF WEB-AT WEB> ! NO-PAGE THE-PAGE ! THEN
  ADDRESS DUP IF ADDRESS! ?LOAD ELSE 2DROP S" a bad address" NOTE# ! NOTE ! 0 THEN
  IF KEPT PAGE-ADDRESS BASED ELSE NOTE @ NOTE# @ TYPE CR 0 0 THEN ;
: WANTED,  ( href u -- 0 0 ) \ for 'SHEET: only notes it
  DUP #LINKED @ 10 < AND IF #LINKED @ LINKED# >R R@ 8 + ! R> 4 + ! 1 #LINKED +! ELSE 2DROP THEN 0 0 ;
: AT-HAND  ( href u -- a u )
  HASH #LINKED @ FOR R@ 1- LINKED# 2DUP @ = IF NIP R> DROP DUP 4 + @ SWAP 8 + @ EXIT THEN DROP NEXT DROP 0 0 ;
: A-SHEET  ( entry -- ) \ from its address to its text
  >R  R@ 4 + @ R@ 8 + @  2DUP HASH R@ !  0 R@ 8 + !
  TO-HREF BASE-URL BASE-URL# @ 2SWAP URL-JOIN DUP ROOM-OK? AND IF
    ADDRESS!  THE-PAGE @ >R  ?LOAD IF KEPT ELSE 0 0 THEN  R> THE-PAGE !  R@ 8 + ! R@ 4 + ! ELSE 2DROP THEN R> DROP ;
: SHEETS   ( -- ) \ fetches what the page links to, and parses it again behind that
  3 PAGE'S @ 4 PAGE'S @ + TXT-END @ = THE-PAGE @ NO-PAGE = 0= AND 0= IF EXIT THEN
  FIND-BASE  0 #LINKED !  ['] WANTED, 'SHEET !  FIND-SHEETS  ['] AT-HAND 'SHEET !
  #LINKED @ IF
    NOTE @ >R NOTE# @ >R  0 BEGIN DUP #LINKED @ < WHILE DUP LINKED# A-SHEET 1+ REPEAT DROP  R> NOTE# ! R> NOTE !
    PAGE-ADDRESS ADDRESS!  5 PAGE'S @ PLAIN !  3 PAGE'S @ 4 PAGE'S @ PARSE  0 PLAIN ! THEN ;
DECIMAL
