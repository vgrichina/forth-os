\ web.fth: the browser's words at the prompt, see BROWSER.md. Type INCLUDE /web.fth once: opened by a tap they are
\ forgotten when it ends. Join a network first, with wifi.fth. Only the words below are added. If Forth has one of that
\ name, as PARSE, a typed line gets the browser's and a file still gets Forth's. After browser.fth: once more.
BASE @  LATEST @  DP @
: ITS-HOUSE ( -- ) S" /sys/browse.fth" INCLUDED ;
' ITS-HOUSE CATCH                    \ all that this has defined goes again, or a later house would stand on its DISK-AT
SWAP DP !  SWAP LATEST !  -1 SEEN !  OVER BASE !  THROW  HEX
DISK 48 + @ CONSTANT WEB-HOME        \ the newest word there, see reside.fth
WEB-HOME 8 + @ CONSTANT WEB-MARK     \ the start of its name
: WEB?     ( -- f ) DISK 48 + @ WEB-HOME =  WEB-HOME 8 + @ WEB-MARK = AND ;
: ?WEB     ( -- ) WEB? 0= IF S" The browser's house is gone: INCLUDE /web.fth" ERROR THEN ;
: WEB-SEARCH ( a u -- entry | 0 )
  LATEST @ >R  WEB-HOME LATEST !  -1 SEEN !  FIND  R> LATEST !  -1 SEEN !  DUP 4000000 - 800000 U< AND ;
\ Switching LATEST rebuilds the prompt's name table. Remember hits for this
\ browser dictionary only. A collision must match the entire name as FIND does.
CREATE WEB-HITS 400 ALLOT  WEB-HITS 400 ERASE
: IN-WEB ( a u -- entry | 0 )
  ?WEB 2DUP NAME-SUM FF AND 4 * WEB-HITS + >R
  R@ @ ?DUP IF 8 + C@ 7F AND OVER = IF
    2DUP R@ @ 9 + SWAP SAME? IF 2DROP R> @ EXIT THEN
  THEN THEN WEB-SEARCH DUP IF DUP R@ ! THEN R> DROP ;
: WEB-XT ( a u -- xt )
  IN-WEB DUP 0= IF DROP S" unknown browser word" ERROR THEN 4 + @ ;
: WEB-RUN ( a u -- ... ) WEB-XT EXECUTE ;
: BY-HAND? ( -- f ) SRC @ TIB = SRC @ TYPED-IN - 400 U< OR ;      \ a typed line, here or over USB
: WEB-OR   ( older xt -- ) \ entry or 0, and the browser's
  OVER 0= BY-HAND? WEB? AND OR IF NIP STATE @ IF COMPILE ?WEB , ELSE ?WEB EXECUTE THEN EXIT THEN
  DROP DUP 4 + @ SWAP 8 + C@ 80 AND STATE @ 0= OR IF EXECUTE ELSE , THEN ;
: WEB:     ( "name" -- ) \ nothing if it is not there, as without a GPU
  >IN @ PARSE-NAME 2DUP FIND ROT ROT IN-WEB DUP 0= IF 2DROP DROP EXIT THEN
  4 + @ ROT >IN !  : SWAP [COMPILE] LITERAL [COMPILE] LITERAL  COMPILE WEB-OR  [COMPILE] ; IMMEDIATE ;
S" ?FONTS" WEB-RUN
WEB: LOGIN-SITE WEB: FORGET-LOGIN
WEB: GET        WEB: PARSE        WEB: SHEETS     WEB: PICTURES
WEB: SELECT     WEB: EACH         WEB: FIRST      WEB: .HREF        WEB: .TEXT
WEB: LAYOUT     WEB: .BOXES       WEB: .LINES     WEB: PAGE-W       WEB: PAGE-H    WEB: ZOOM
WEB: PAINT-LIST WEB: LINK-AT-XY   WEB: NODE-Y
WEB: BROWSE-TEXT
\ Keep HTTPS available for asynchronous scripts after the initial GET returns.
: BROWSE-FB  S" BROWSE-FB" WEB-XT S" BY-ITSELF" WEB-RUN ;
: BROWSE-GPU S" QUICKEST" WEB-RUN S" BY-ITSELF" WEB-RUN ;
." The browser's words are here: GET PARSE SHEETS SELECT EACH LAYOUT .BOXES and others, see web.fth" CR
BASE !
