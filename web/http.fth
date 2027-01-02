\ http.fth: HTTP/1.1 over a stream of bytes. Needs net.fth, gzip.fth, url.fth.
\
\   here size REGION   S" http://a.com/" GET ( -- a u )     a page, unpacked; redirects are followed
\   HTTP-CODE @   MIME   CHARSET   S" etag" HTTP-FIELD ( -- a u )   about the answer; PAGE-URL: where it was in the end
\   WHY ( -- a u )   empty, or what went wrong; GET still gives what it got until then
\ An interface for programs: a method, lines for the head, a body, and a word for each piece of the answer:
\   : SHOW ( a u -- ) TYPE ;
\   S" POST" S" https://api.a.com/v1" HTTP[   S" application/json" S" content-type" +HEAD
\   KEY$ S" x-api-key" +HEAD   S" {}" ' SHOW ]HTTP ( -- ok? )   no body is 0 0
\ ok? says that all came; HTTP-CODE may still be 404. Pieces come as soon as they are here, without the chunks'
\ sizes. For events ("data: ...") give ' EVENT-LINES, and ' SHOW ON-LINE ! to see whole lines. It follows
\ no redirect, so that a key goes to one host only. Head lines are
\ wiped once they are sent, and no message has any of them, or an address. Nothing is stored, no cookies.
\ Head lines go only over https, to a server that has proved its name. Two exceptions, each with its own name:
\   ]HTTP-PLAIN ( body u xt -- ok? )      as ]HTTP, but also over http://, for a server at home
\   GET-UNVERIFIED ( url u -- a u )       one GET that tells them nothing, to whoever answers. It is over
\                                         after that question; where a redirect leads must be proved again
\ And no redirect leads from https to http.
\
\ The stream is five words. For http they are TCP's, for https those that web/tls.fth brings:
\   open  ( host u port -- ok? )   u letters, a name or 1.2.3.4; nothing is open before
\   send  ( a u -- ok? )           all of it, or 0
\   get   ( a u -- n )             what is there, 1 to u bytes; waits for the first one. 0: they are
\                                  done, with a proper end. -1: broken, or silent for TIME-LIMIT ms
\   close ( -- )                   never fails, also when nothing is open, or something else is
\   idle? ( -- f )                 is it open, with nothing waiting: good for another question?
\ To add TLS, loaded after this file:
\   CREATE SECURE ' TLS-OPEN , ' TLS-SEND , ' TLS-GET , ' TLS-CLOSE , ' TLS-IDLE? ,    SECURE TLS !
\ with five more behind them for GET-UNVERIFIED. The first five refuse a server that has not proved its name.
\ TLS-OPEN .. call TCP-DIAL TCP-SEND TCP-GET TCP-HANG-UP of net.fth, which have the same stack pictures.
\ One https stream is open at a time, so TLS needs only one state. It may THROW or COMPLAIN: we close then.
HEX
: TCP-IDLE? ( -- f ) TCP-STATE @ 2 = TCP# @ 0= AND ;
CREATE BARE ' TCP-DIAL , ' TCP-SEND , ' TCP-GET , ' TCP-HANG-UP , ' TCP-IDLE? ,
VARIABLE TLS   0 TLS !                            \ such a table, or 0: https not yet
VARIABLE WIRE  BARE WIRE !                        \ the one in use
VARIABLE ANYBODY?  0 ANYBODY? !                   \ is this request the exception?
: STREAM-OPEN  ( host u port -- ok? ) WIRE @ @ EXECUTE ;
: STREAM-SEND  ( a u -- ok? ) WIRE @ 4 + @ EXECUTE ;
: STREAM-GET   ( a u -- n | 0 | -1 ) WIRE @ 8 + @ EXECUTE ;
: STREAM-CLOSE ( -- ) WIRE @ C + @ EXECUTE ;
: STREAM-IDLE? ( -- f ) WIRE @ 10 + @ EXECUTE ;

\ --- links: a connection stays open for the next request to the same place ---
CREATE LINKS #TCP 120 * ALLOT                     \ TCP's own port, https?, port, length and name
VARIABLE LINK#                                    \ the one in use, also TCP's number
VARIABLE NEXT-LINK                                \ which one goes when all are busy
: LINK     ( -- a ) LINK# @ 120 * LINKS + ;
: USE-LINK ( i -- ) DUP LINK# ! TCP-USE ;
: OPEN?    ( -- f ) TCP-STATE @ 0= 0= TCP-OURS @ LINK @ = AND ;
: ITS-WIRE ( -- ) LINK 4 + @ IF TLS @ ELSE BARE THEN WIRE ! ;
: HANG-UP  ( -- ) OPEN? IF ITS-WIRE STREAM-CLOSE TCP-HANG-UP THEN 0 LINK ! ;
: HTTP-DROP-SECURE ( -- ) \ stale secure links: drop TCP before asking TLS to scrub
  #TCP FOR R@ 1- USE-LINK LINK 4 + @ IF OPEN? IF TCP-HANG-UP THEN 0 LINK ! THEN NEXT ;
: ANY-LINK ( -- f ) -1 ;
VARIABLE 'LINK-OK?  ' ANY-LINK 'LINK-OK? !         \ ( -- f ) asked of a link before we use it again, see web/ownnet.fth
: FITS?    ( -- f ) \ does it lead to the host of the address, and is it still good?
  OPEN?  LINK 4 + @ URL-SECURE? = AND  LINK 8 + @ URL-PORT = AND  LINK C + @ URL-HOST NIP = AND
  IF LINK 10 + URL-HOST SAME?  ITS-WIRE STREAM-IDLE? AND  'LINK-OK? @ EXECUTE AND ELSE 0 THEN ;
: LINK-UP  ( -- reused? )
  OUR-IP @ 0= IF S" not joined to a network" COMPLAIN THEN
  TCP-DO  #TCP FOR R@ 1- USE-LINK FITS? IF R> DROP -1 EXIT THEN
    LINK 4 + @ URL-SECURE? AND OPEN? AND IF HANG-UP THEN NEXT          \ one https at a time
  1 NEXT-LINK +!  NEXT-LINK @ #TCP U/MOD DROP USE-LINK
  #TCP FOR TCP-STATE @ IF R@ 1- USE-LINK THEN NEXT  HANG-UP
  BARE URL-SECURE? IF TLS @ ?DUP 0= IF S" https: not yet" COMPLAIN THEN NIP ANYBODY? @ IF 14 + THEN THEN WIRE !
  URL-HOST URL-PORT STREAM-OPEN 0= IF S" no such host, or it does not answer" COMPLAIN THEN
  TCP-OURS @ LINK !  URL-SECURE? LINK 4 + !  URL-PORT LINK 8 + !
  URL-HOST DUP LINK C + !  LINK 10 + SWAP BYTES>  0 ;

\ --- what comes in ---
1000 CONSTANT IN-ROOM   CREATE IN-BUF IN-ROOM ALLOT   VARIABLE IN-AT   VARIABLE IN-END
VARIABLE GET-LIMIT  1D4C0 GET-LIMIT !             \ ms for a whole page: 2 minutes
VARIABLE ASK-LIMIT  927C0 ASK-LIMIT !             \ for ]HTTP: 10
VARIABLE MS-LEFT   VARIABLE LAST-TICKS
: LIMIT    ( ms -- ) MS-LEFT !  TICKS LAST-TICKS ! ;                       \ from now on
: LATE?    ( -- f ) \ TLS asks too, as it may read for long without anything for us
  TICKS LAST-TICKS @ - HZ 3E8 / 0 SWAP UM/MOD NIP ?DUP IF NEGATE MS-LEFT +! TICKS LAST-TICKS ! THEN  MS-LEFT @ 0< ;
: FILL     ( -- n ) \ the next piece into IN-BUF. 0: no more, -1: broken
  IN-BUF DUP IN-AT ! IN-ROOM STREAM-GET DUP 0 MAX IN-BUF + IN-END !
  LATE? IF S" it takes too long" COMPLAIN THEN ;
: FILLED   ( -- ) FILL DUP 0= IF S" it ended too early" COMPLAIN THEN
  0< IF S" the connection broke, or it was silent for too long" COMPLAIN THEN ;
: IN-C     ( -- c ) IN-AT @ IN-END @ = IF FILLED THEN  IN-AT @ C@ 1 IN-AT +! ;

\ --- the head of the answer ---
8000 CONSTANT HEAD-ROOM   CREATE HEAD HEAD-ROOM 100 + ALLOT   VARIABLE HEAD#   0 HEAD# !
VARIABLE HTTP-CODE   CREATE METHOD 10 ALLOT        \ its length, GET or so
: HEAD-LINE ( -- a u ) \ the next one, also into HEAD
  HEAD HEAD# @ + DUP BEGIN IN-C DUP A = 0= WHILE
    OVER HEAD - HEAD-ROOM < 0= IF S" its head is too long" COMPLAIN THEN OVER C! 1+ REPEAT DROP
  2DUP < IF DUP 1- C@ D = IF 1- THEN THEN  A OVER C!  DUP 1+ HEAD - HEAD# !  OVER - ;
: TRIMMED  ( a -- a u ) \ to the end of the line, without blanks around
  BEGIN DUP C@ DUP 20 = SWAP 9 = OR WHILE 1+ REPEAT
  DUP BEGIN DUP C@ A = 0= WHILE 1+ REPEAT
  BEGIN 2DUP < IF DUP 1- C@ 21 < ELSE 0 THEN WHILE 1- REPEAT OVER - ;
VARIABLE FIELD   VARIABLE FIELD#
: HTTP-FIELD ( name u -- a u | 0 0 )
  FIELD# ! FIELD !  HEAD BEGIN DUP HEAD HEAD# @ + < WHILE
    FIELD# @ OVER HEAD HEAD# @ + SWAP - U<      ( is there so much left? )
    IF DUP FIELD @ FIELD# @ SAME? OVER FIELD# @ + C@ 3A = AND ELSE 0 THEN IF FIELD# @ + 1+ TRIMMED EXIT THEN
    BEGIN COUNT A = UNTIL REPEAT DROP 0 0 ;
: HAS?     ( a u word u -- f ) \ anywhere in it
  FIELD# ! FIELD !  FIELD# @ - 1+ 0 MAX
  FOR DUP FIELD @ FIELD# @ SAME? IF R> 2DROP -1 EXIT THEN 1+ NEXT DROP 0 ;
: MIME     ( -- a u ) \ as text/html
  S" content-type" HTTP-FIELD  OVER + OVER SWAP S" ; " TO-ANY OVER - ;
CREATE ENDS 22 C, 3B C, 20 C,
: CHARSET  ( -- a u ) \ as utf-8, if it says so
  S" content-type" HTTP-FIELD BEGIN DUP 8 > WHILE
    OVER S" charset=" SAME? IF OVER + SWAP 8 + DUP C@ 22 = IF 1+ THEN   ( end a )
      DUP ROT ENDS 3 TO-ANY OVER - EXIT THEN
    STEP REPEAT 2DROP 0 0 ;
: CODE3    ( a -- ) \ 200 and the like
  0 3 FOR A * OVER C@ 30 - DUP A U< 0= IF S" this is not HTTP" COMPLAIN THEN + SWAP 1+ SWAP NEXT HTTP-CODE ! DROP ;
: HEAD-IN  ( -- )
  BEGIN 0 HEAD# !  HEAD-LINE C < OVER S" HTTP/1." SAME? 0= OR IF S" this is not HTTP" COMPLAIN THEN
    9 + CODE3  BEGIN HEAD-LINE NIP 0= UNTIL  HTTP-CODE @ C8 < 0= UNTIL ;    \ 100: go on, 103: hints

\ --- the body, without what is around it ---
VARIABLE KIND                                     \ 0 none or done, 1 so many bytes, 2 chunks, 3 until they close
VARIABLE LEFT   VARIABLE FIRST?   VARIABLE KEEP?  \ KEEP?: the link can be used again after it
: FRAME    ( -- ) \ KIND, from the head
  0 LEFT !  1 FIRST? !  S" connection" HTTP-FIELD S" close" HAS? 0= HEAD 7 + C@ 31 = AND ANYBODY? @ 0= AND KEEP? !
  HTTP-CODE @ DUP CC = SWAP 130 = OR METHOD COUNT S" HEAD" HAS? OR IF 0 KIND ! EXIT THEN
  S" transfer-encoding" HTTP-FIELD DUP IF S" chunked" HAS? 0= IF S" unknown way of sending" COMPLAIN THEN 2 KIND ! EXIT THEN
  2DROP S" content-length" HTTP-FIELD DUP 0= IF 2DROP 3 KIND ! 0 KEEP? ! EXIT THEN
  1 KIND !  DUP 9 > IF S" far too long" COMPLAIN THEN
  FOR COUNT 30 - DUP A U< 0= IF S" strange length" COMPLAIN THEN LEFT @ A * + LEFT ! NEXT DROP ;
: LINE-END ( c -- ) BEGIN A = 0= WHILE IN-C REPEAT ;
: CHUNK    ( -- ) \ the size of the next one, into LEFT
  FIRST? @ 0= IF IN-C DUP D = IF DROP IN-C THEN A = 0= IF S" damaged chunks" COMPLAIN THEN THEN  0 FIRST? !
  0 0 BEGIN IN-C DUP NYBBLE DUP 10 U< WHILE         ( n digits c digit )
    NIP ROT DUP 18 RSHIFT IF S" damaged chunks" COMPLAIN THEN 4 LSHIFT OR SWAP 1+ REPEAT DROP
  LINE-END 0= IF S" damaged chunks" COMPLAIN THEN  DUP LEFT !
  0= IF 0 KIND ! BEGIN IN-C DUP A = 0= WHILE DUP D = IF DROP ELSE LINE-END THEN REPEAT DROP THEN ;
: BODY     ( -- a u ) \ the next piece; u is 0 at the end
  KIND @ 2 = LEFT @ 0= AND IF CHUNK THEN
  KIND @ 3 = IF IN-AT @ IN-END @ = IF FILL DUP 0= IF KIND ! 0 0 EXIT THEN 0< IF FILLED THEN THEN
  ELSE LEFT @ 0= KIND @ 0= OR IF 0 KIND ! 0 0 EXIT THEN  IN-AT @ IN-END @ = IF FILLED THEN THEN
  IN-AT @ IN-END @ OVER -  KIND @ 3 = 0= IF LEFT @ MIN DUP NEGATE LEFT +! THEN  DUP IN-AT +! ;
VARIABLE ON-PIECE                                 \ xt ( a u -- )
: DONE-WITH ( -- ) KEEP? @ IN-AT @ IN-END @ = AND 0= IF HANG-UP THEN ;   \ also if more came than they said
: UNPACK-BODY ( kind -- ) ['] BODY 'MORE !  ON-PIECE @ 'SPILL !  INFLATE ;
: TAKE-BODY ( -- )
  S" content-encoding" HTTP-FIELD  DUP 0= KIND @ 0= OR KIND @ 1 = LEFT @ 0= AND OR IF 2DROP
    BEGIN BODY DUP WHILE ON-PIECE @ EXECUTE REPEAT 2DROP DONE-WITH EXIT THEN
  2DUP S" gzip" HAS? IF 2DROP 2 UNPACK-BODY ELSE
  2DUP S" deflate" HAS? IF 2DROP 3 UNPACK-BODY ELSE
  S" identity" HAS? 0= IF S" packed in an unknown way" COMPLAIN THEN BEGIN BODY DUP WHILE ON-PIECE @ EXECUTE REPEAT 2DROP THEN THEN
  BEGIN BODY NIP 0= UNTIL DONE-WITH ;
: LEAVE-BODY ( -- ) \ nobody wants it
  KIND @ 1 = LEFT @ 4000 U< AND IF BEGIN BODY NIP 0= UNTIL THEN  KIND @ IF HANG-UP ELSE DONE-WITH THEN ;

\ --- what goes out ---
2000 CONSTANT MINE-ROOM   CREATE MINE MINE-ROOM ALLOT   VARIABLE MINE#    \ the caller's lines
4800 CONSTANT ASK-ROOM    CREATE ASK-BUF ASK-ROOM ALLOT   VARIABLE ASK#
VARIABLE SENT-BODY   VARIABLE SENT-BODY#
: GET?     ( -- f ) METHOD C@ 3 = METHOD COUNT S" GET" HAS? AND SENT-BODY# @ 0= AND ;
: A+       ( a u -- ) \ | is the end of a line
  FOR COUNT ASK# @ ASK-BUF + SWAP DUP 7C = IF DROP D OVER C! 1+ 1 ASK# +! A THEN SWAP C! 1 ASK# +! NEXT DROP ;
: A+DATA   ( a u -- ) DUP >R ASK-BUF ASK# @ + SWAP BYTES> R> ASK# +! ;
: A+10     ( n -- ) A U/MOD ?DUP IF RECURSE THEN 30 + ASK-BUF ASK# @ + C! 1 ASK# +! ;
\ Optional top-level navigation callbacks. Empty for ordinary HTTP users.
VARIABLE 'NAV-OUT  0 'NAV-OUT !  VARIABLE 'NAV-IN  0 'NAV-IN !
: ASKED    ( -- ) \ builds it
  0 ASK# !  METHOD COUNT A+DATA S"  " A+  URL-PATH OVER C@ 2F = 0= IF S" /" A+ THEN A+DATA
  S"  HTTP/1.1|Host: " A+ URL-SITE A+DATA  S" |User-Agent: Mozilla/5.0|Accept: */*|" A+
  MINE# @ 0= SENT-BODY# @ 0= AND IF S" Accept-Encoding: gzip|" A+ THEN  MINE MINE# @ A+DATA
  'NAV-OUT @ ?DUP IF EXECUTE THEN
  METHOD COUNT S" GET" HAS? METHOD COUNT S" HEAD" HAS? OR 0= SENT-BODY# @ OR
  IF S" Content-Length: " A+ SENT-BODY# @ A+10 S" |" A+ THEN  S" |" A+ ;
: SENT     ( -- ) \ a short body goes along. That it fails shows when no answer comes
  ASK-BUF ASK# @ STREAM-SEND DROP ;
: OUT      ( -- )
  ASKED  SENT-BODY# @ ASK-ROOM ASK# @ - > 0= IF SENT-BODY @ SENT-BODY# @ A+DATA SENT
  ELSE SENT SENT-BODY @ SENT-BODY# @ STREAM-SEND DROP THEN  ASK-BUF ASK-ROOM BLANK ;
: TALK     ( -- ) \ asks, and takes the head of the answer
  ANYBODY? @ GET? MINE# @ 0= AND 0= AND IF S" only for a GET without lines of ours" COMPLAIN THEN
  BEGIN LINK-UP  0 IN-AT ! 0 IN-END !  OUT FILL 0 > IF DROP HEAD-IN FRAME  'NAV-IN @ ?DUP IF EXECUTE THEN EXIT THEN
    HANG-UP GET? AND 0= UNTIL  S" no answer" COMPLAIN ;     \ an old link may have died: a new one then,
                                                  \ but a POST may have been done already
: ANSWER-HEAD ( -- a u ) HEAD HEAD# @ ;           \ its lines, each with A at its end

\ --- the two words for it ---
CREATE AT-URL URL-ROOM ALLOT   VARIABLE AT-URL#   0 AT-URL# !
: PAGE-URL ( -- a u ) AT-URL AT-URL# @ ;
: PAGE-URL! ( a u -- ) URL-ROOM MIN DUP AT-URL# ! AT-URL SWAP BYTES> ;
VARIABLE ROOM-AT   VARIABLE ROOM#   VARIABLE ROOM-USED   0 ROOM# !
: REGION   ( a size -- ) ROOM# ! ROOM-AT ! ;
: >REGION  ( a u -- )
  DUP ROOM# @ ROOM-USED @ - MIN DUP >R  ROT SWAP ROOM-AT @ ROOM-USED @ + SWAP BYTES>  R@ ROOM-USED +!
  R> = 0= IF S" it is larger than its room" COMPLAIN THEN ;
: WEB-URL  ( -- ) \ PAGE-URL, taken apart
  PAGE-URL URL-PARSE 2DUP PAGE-URL! NIP 0= URL-WEB? 0= OR IF S" not an address of the web" COMPLAIN THEN ;
: ANY-HOP  ( url u -- f ) 2DROP -1 ;
VARIABLE 'HOP-OK?   ' ANY-HOP 'HOP-OK? !          \ ( url u -- f ) asked of each redirect before we follow it, see web/ownnet.fth
: REDIRECT? ( -- f ) \ then PAGE-URL is the new one
  HTTP-CODE @ DUP 12D 130 WITHIN SWAP 133 135 WITHIN OR 0= IF 0 EXIT THEN
  PAGE-URL S" location" HTTP-FIELD DUP 0= IF 2DROP 2DROP 0 EXIT THEN
  URL-SECURE? >R  URL-JOIN DUP 0= IF S" it sends us nowhere" COMPLAIN THEN
  R> URL-WEB? AND URL-SECURE? 0= AND IF S" it leads from https to plain http" COMPLAIN THEN
  2DUP 'HOP-OK? @ EXECUTE 0= IF S" it leads where we may not go" COMPLAIN THEN  PAGE-URL! -1 ;
: GETTING  ( -- )
  B FOR WEB-URL TALK REDIRECT? 0= IF TAKE-BODY R> DROP EXIT THEN LEAVE-BODY 0 ANYBODY? ! NEXT S" too many redirects" COMPLAIN ;
: ASKING-PLAIN ( -- ) WEB-URL MINE# @ MINE-ROOM > IF S" too many lines for the head" COMPLAIN THEN TALK TAKE-BODY ;
: ASKING-FOR ( -- )
  WEB-URL MINE# @ URL-SECURE? 0= AND IF S" lines for the head go only over https" COMPLAIN THEN ASKING-PLAIN ;
: GUARDED  ( xt ms -- ) \ what goes wrong ends up in WHY; Ctrl-C goes on, and both close the link
  LIMIT  0 WHY# !  0 HTTP-CODE !  0 HEAD# !  0 LINK# !
  CATCH  MINE MINE-ROOM BLANK  ASK-BUF ASK-ROOM BLANK  0 MINE# !  0 SENT-BODY# !  0 ANYBODY? !
  DUP IF LINK# @ USE-LINK HANG-UP THEN  DUP TROUBLE = IF DROP ELSE THROW THEN ;
: METHOD!  ( a u -- ) F MIN DUP METHOD C! METHOD 1+ SWAP BYTES> ;
VARIABLE 'GET-CACHE  0 'GET-CACHE !               \ optional ( url u dst max -- n | -1 ) loads SDW1 cache record
VARIABLE CACHE-BASE   VARIABLE CACHE-TOTAL   VARIABLE CACHE-HLEN   VARIABLE CACHE-ULEN
: CACHE-HIT? ( -- f ) \ SDW1: magic(4) status(4) hdrlen(4) urllen(4) url[urllen] hdr[hdrlen] body[...]
  'GET-CACHE @ ?DUP 0= IF 0 EXIT THEN
  ROOM# @ 10 U< IF DROP 0 EXIT THEN
  PAGE-URL URL-PARSE 2DUP PAGE-URL! NIP 0= URL-WEB? 0= OR IF DROP 0 EXIT THEN
  >R  U-AT @  U-HASH @ U-AT @ -  ROOM-AT @ DUP CACHE-BASE !  ROOM# @  R> EXECUTE
  DUP 0< IF DROP 0 EXIT THEN  DUP 10 U< OVER ROOM# @ SWAP U< OR IF DROP 0 EXIT THEN
  CACHE-TOTAL !
  CACHE-BASE @ @ 31574453 = 0= IF 0 EXIT THEN     \ "SDW1"
  CACHE-BASE @ 8 + @ DUP CACHE-HLEN !  HEAD-ROOM SWAP U< IF 0 EXIT THEN
  CACHE-BASE @ C + @ DUP CACHE-ULEN !  URL-ROOM SWAP U< IF 0 EXIT THEN
  10 CACHE-ULEN @ + CACHE-HLEN @ + DUP CACHE-TOTAL @ SWAP U< IF DROP 0 EXIT THEN
  CACHE-BASE @ 4 + @ HTTP-CODE !
  CACHE-ULEN @ IF CACHE-BASE @ 10 + CACHE-ULEN @ PAGE-URL! THEN
  CACHE-BASE @ 10 + CACHE-ULEN @ +  HEAD CACHE-HLEN @ MOVE  CACHE-HLEN @ HEAD# !
  CACHE-TOTAL @ OVER - DUP ROOM-USED !
  DUP IF SWAP CACHE-BASE @ + CACHE-BASE @ ROT MOVE ELSE 2DROP THEN
  0 WHY# ! -1 ;
: GET-IT   ( url u -- a u )
  PAGE-URL!  S" GET" METHOD!  0 MINE# ! 0 SENT-BODY# !  0 ROOM-USED !  ['] >REGION ON-PIECE !
  CACHE-HIT? IF ROOM-AT @ ROOM-USED @ EXIT THEN
  ['] GETTING GET-LIMIT @ GUARDED  ROOM-AT @ ROOM-USED @ ;
: GET      ( url u -- a u ) 0 ANYBODY? ! GET-IT ;
: GET-UNVERIFIED ( url u -- a u ) -1 ANYBODY? ! GET-IT ;
: HTTP[    ( method u url u -- ) PAGE-URL! METHOD! 0 MINE# ! 0 ANYBODY? ! ;
: MINE,    ( c -- ) MINE# @ MINE-ROOM < IF MINE MINE# @ + C! ELSE DROP THEN 1 MINE# +! ;
: +HEAD    ( value u name u -- ) \ no ends of lines inside, and no : in the name
  FOR COUNT DUP 21 7F WITHIN OVER 3A = 0= AND IF MINE, ELSE DROP THEN NEXT DROP  3A MINE, 20 MINE,
  FOR COUNT DUP 20 < IF DROP ELSE MINE, THEN NEXT DROP  D MINE, A MINE, ;
VARIABLE ON-LINE   ' 2DROP ON-LINE !              \ xt ( a u -- )
4000 CONSTANT LINE-ROOM   CREATE LINE-BUF LINE-ROOM ALLOT   VARIABLE LINE#    \ a longer line comes in parts
: LINE-OUT ( -- ) LINE-BUF LINE# @ 0 LINE# ! ON-LINE @ EXECUTE ;
: EVENT-LINES ( a u -- )
  FOR COUNT DUP A = IF DROP LINE-OUT ELSE DUP D = IF DROP ELSE
    LINE# @ LINE-ROOM = IF LINE-OUT THEN LINE-BUF LINE# @ + C! 1 LINE# +! THEN THEN NEXT DROP ;
: SENDS    ( body u xt how -- ok? )
  >R ON-PIECE ! SENT-BODY# ! SENT-BODY !  0 LINE# !  R> ASK-LIMIT @ GUARDED
  LINE# @ IF LINE-OUT THEN  WHY NIP 0= ;
: ]HTTP    ( body u xt -- ok? ) ['] ASKING-FOR SENDS ;
: ]HTTP-PLAIN ( body u xt -- ok? ) ['] ASKING-PLAIN SENDS ;

: HTTP-WIPE ( -- ) \ after a private session, when no request is in progress
  HEAD HEAD-ROOM 100 + ERASE  IN-BUF IN-ROOM ERASE  LINE-BUF LINE-ROOM ERASE
  MINE MINE-ROOM ERASE ASK-BUF ASK-ROOM ERASE 0 HEAD# ! 0 LINE# ! 0 MINE# ! 0 ASK# !
  0 SENT-BODY ! 0 SENT-BODY# ! 0 IN-AT ! 0 IN-END ! ;
