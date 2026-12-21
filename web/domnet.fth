\ domnet.fth: requests of scripts over the network, for dom.fth where http.fth is. fetch and XMLHttpRequest end here, and scripts
\ and pictures by their address. A page may read what is from its own place, or what the server lets it read: CORS. No cookies, no
\ name and password go along, and nothing is asked beforehand (preflight): what would need that is refused, and is no answer.
HEX  NATIVE-OFF
VARIABLE HOPS   CREATE HOP-URL URL-ROOM ALLOT
: LINE-OF  ( a u -- rest u line u ) \ of lines that end with A
  2DUP BEGIN DUP IF OVER C@ A = 0= ELSE 0 THEN WHILE STEP REPEAT  2SWAP 2PICK - >R >R  DUP IF STEP THEN  R> R> ;
: AT-COLON ( a u -- value u name u )
  2DUP BEGIN DUP IF OVER C@ 3A = 0= ELSE 0 THEN WHILE STEP REPEAT  2SWAP 2PICK - >R >R  DUP IF STEP THEN  R> R> ;
CREATE NAME-BUF 42 ALLOT
: IN-LIST?  ( name u list u -- f ) \ the list has | around each
  2SWAP 2DUP S" |" HOLDS? IF 2DROP 2DROP 0 EXIT THEN  40 MIN DUP >R NAME-BUF 1+ SWAP MOVE  7C NAME-BUF C!  7C NAME-BUF R@ + 1+ C!  NAME-BUF R> 2 + HOLDS? ;
VARIABLE BODY-GONE                    \ the way led from a POST to a GET
: FORBIDDEN? ( name u -- f ) \ those a script may not say itself
  2DUP S" |accept-charset|accept-encoding|access-control-request-headers|access-control-request-method|connection|content-length|cookie|cookie2|date|dnt|expect|host|keep-alive|origin|referer|te|trailer|transfer-encoding|upgrade|via|user-agent|" IN-LIST? IF 2DROP -1 EXIT THEN
  BODY-GONE @ IF 2DUP S" |content-type|content-language|content-encoding|content-location|" IN-LIST? IF 2DROP -1 EXIT THEN THEN
  DUP 4 < IF 2DROP 0 EXIT THEN  2DUP DROP S" sec-" SAME? ROT ROT 5 > IF S" proxy-" SAME? ELSE DROP 0 THEN OR ;
: PLAIN-LINE?  ( value u name u -- f ) \ goes elsewhere without asking first
  2DUP S" |accept|accept-language|content-language|" IN-LIST? IF 2DROP 2DROP -1 EXIT THEN
  S" |content-type|" IN-LIST? 0= IF 2DROP 0 EXIT THEN
  OVER + OVER SWAP S" ; ," TO-ANY OVER - ( the kind itself )  S" |text/plain|application/x-www-form-urlencoded|multipart/form-data|" IN-LIST? ;
: EACH-LINE ( xt -- ) \ xt ( value u name u -- ) for those of the script that may go
  >R NET-AT REQ-HEAD# @ BEGIN DUP WHILE LINE-OF AT-COLON 2DUP FORBIDDEN? IF 2DROP 2DROP ELSE R@ EXECUTE THEN REPEAT 2DROP R> DROP ;
VARIABLE ALL-SIMPLE
: ?SIMPLE  ( value u name u -- ) PLAIN-LINE? 0= IF 0 ALL-SIMPLE ! THEN ;
: METHOD-IS ( a u -- f ) REQ-METHOD REQ-METHOD# @ BYTES= ;
: MAY-SEND? ( url u -- f ) \ to there
  2DUP OWN-DISK? IF 2DROP 0 EXIT THEN  OUR-ORIGIN? REQ-HOW @ 1 = 0= OR IF -1 EXIT THEN
  S" GET" METHOD-IS S" HEAD" METHOD-IS OR S" POST" METHOD-IS OR ALL-SIMPLE !  ['] ?SIMPLE EACH-LINE  ALL-SIMPLE @ ;
: THE-ORIGIN ( -- a u ) PAGE-ADDRESS ORIGIN-OF ;
: SENT-TO  ( url u -- ok? ) \ one question, one answer; PAGE-URL is where
  2DUP >R >R  REQ-METHOD REQ-METHOD# @ 2SWAP HTTP[  ['] +HEAD EACH-LINE
  R> R> OUR-ORIGIN? 0= S" GET" METHOD-IS S" HEAD" METHOD-IS OR 0= OR REQ-HOW @ 1 = AND IF THE-ORIGIN S" origin" +HEAD THEN
  0 ROOM-USED !  REQ-BODY @ REQ-BODY# @  ['] >REGION  ]HTTP-PLAIN ;
: LETS-US? ( -- f ) \ CORS: does the server say that this page may read it? Without cookies * is enough
  S" access-control-allow-origin" HTTP-FIELD 2DUP S" *" BYTES= IF 2DROP -1 ELSE THE-ORIGIN BYTES= THEN ;
VARIABLE TOLD-ALL
: +ANSWER  ( a u -- ) DUP REQ-HEADS# @ + REQ-HEADS > IF 2DROP ELSE >R NET-AT REQ-HEADS# @ + R@ MOVE R> REQ-HEADS# +! THEN ;
: TELL-HEAD ( a u -- ) \ one line; from elsewhere only those that every page may know, and what the server names
  2DUP AT-COLON 2SWAP 2DROP  2DUP S" |set-cookie|set-cookie2|" IN-LIST? IF 2DROP 2DROP EXIT THEN
  2DUP S" |cache-control|content-language|content-length|content-type|expires|last-modified|pragma|" IN-LIST?
  ROT ROT  DUP IF S" access-control-expose-headers" HTTP-FIELD 2SWAP HOLDS? ELSE 2DROP 0 THEN OR  TOLD-ALL @ OR
  IF +ANSWER NEW-LINE 1 +ANSWER ELSE 2DROP THEN ;
: HEADS-IN ( -- )
  0 REQ-HEADS# !  ANSWER-HEAD BEGIN DUP WHILE LINE-OF BEGIN DUP IF 2DUP + 1- C@ D = ELSE 0 THEN WHILE 1- REPEAT
    DUP IF 2DUP AT-COLON 2DROP NIP IF TELL-HEAD ELSE 2DROP THEN ELSE 2DROP THEN REPEAT 2DROP ;
: NOTHING-CAME ( -- a u ) 0 REQ-CODE !  REQ-TEXT-AT 0 ;
: TO-GET   ( -- ) S" GET" REQ-METHOD SWAP DUP REQ-METHOD# ! MOVE  0 REQ-BODY# !  -1 BODY-GONE ! ;
: NEXT-HOP ( -- ) \ 303, and what everybody does with 301 and 302 after a POST
  HTTP-CODE @ DUP 12F = SWAP 12D 12F WITHIN S" POST" METHOD-IS AND OR IF S" HEAD" METHOD-IS 0= IF TO-GET THEN THEN ;
: ASKS-WEB ( url u -- a u ) \ the whole way of a request, with at most 5 turns; each of them is looked at as the first one
  REQ-TEXT-AT 400000 REGION  6 HOPS !  -1 TOLD-ALL !  0 BODY-GONE !
  BEGIN -1 HOPS +!  HOPS @ 0= IF 2DROP NOTHING-CAME EXIT THEN
    2DUP MAY-SEND? 0= IF 2DROP NOTHING-CAME EXIT THEN  SENT-TO DROP
    HTTP-CODE @ 0= IF NOTHING-CAME EXIT THEN
    PAGE-URL REQ-END KEPT-URL REQ-END# !
    MAY-SEE? 0= IF 0 TOLD-ALL ! LETS-US? 0= IF NOTHING-CAME EXIT THEN THEN
    REDIRECT? WHILE NEXT-HOP  PAGE-URL HOP-URL KEPT-URL HOP-URL SWAP REPEAT
  HTTP-CODE @ REQ-CODE !  HEADS-IN  ROOM-AT @ ROOM-USED @ ;
: CONNECTED ( -- ) \ page.fth on the phone: certificates need the date, and TLS has to be there
  S" BY-ITSELF" FIND IF
    S" : TLS-ASKS TODAY ASKS-WEB ;  : PHONE-ASKS ONLINE? IF ['] TLS-ASKS BY-ITSELF ELSE 2DROP NOTHING-CAME THEN ;  ' PHONE-ASKS 'ASK-WEB !" EVALUATE
  ELSE ['] ASKS-WEB 'ASK-WEB ! THEN ;   CONNECTED
DECIMAL
