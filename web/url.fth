\ url.fth: web addresses, as browsers read them (url.spec.whatwg.org): http and https, relative links.
\   base u link u URL-JOIN ( -- url u | 0 0 )   the link of a page whose address is base, made absolute and
\                             clean; 0 0 if it makes no sense. Others, as mailto:, stay as they are
\   S" http://Me.com/a/../b" URL-PARSE          without a base
\ After it, until the next: URL-SECURE? URL-HOST URL-PORT URL-SITE URL-PATH URL-HASH.
\ Not here: user names (left out, never sent), names with letters beyond ASCII, IPv6: 0 0 for both.
\ The text of a page should be UTF-8. Needs BYTES> and 2SWAP of wpa.fth.
HEX
2000 CONSTANT URL-ROOM                            \ for each; longer ones are refused
CREATE URL-BUF URL-ROOM ALLOT                     \ the result
CREATE URL-BASE URL-ROOM ALLOT   CREATE URL-LINK URL-ROOM ALLOT
VARIABLE URL>                                     \ where the result goes on
: U,       ( c -- ) URL> @ C!  URL> @ 1+ URL-BUF URL-ROOM + 4 - MIN URL> ! ;
: UTYPE    ( a u -- ) FOR COUNT U, NEXT DROP ;
: AMONG?   ( c a u -- f ) FOR COUNT >R OVER R> = IF R> 2DROP DROP -1 EXIT THEN NEXT 2DROP 0 ;
: LOW-CASE ( c -- c ) DUP 41 5B WITHIN IF 20 + THEN ;
: HEX-DIGIT ( n -- c ) DUP A < IF 30 ELSE 37 THEN + ;
: U%       ( c a u -- ) \ written, as %20 if it is among these, a quote, a control character or beyond ASCII
  >R >R DUP 21 7F WITHIN 0= OVER R> R> AMONG? OR OVER 22 = OR
  IF 25 U, DUP 4 RSHIFT HEX-DIGIT U, F AND HEX-DIGIT THEN U, ;

\ --- the parts of a clean address ---
VARIABLE U-AT   VARIABLE U-SITE   VARIABLE U-PATH   VARIABLE U-QUERY   VARIABLE U-HASH   VARIABLE U-END
: TO-ANY   ( a end set u -- a ) \ the first of these characters, or the end
  ROT >R BEGIN ROT DUP R@ < WHILE >R 2DUP R@ C@ ROT ROT AMONG? IF 2DROP R> R> DROP EXIT THEN R> 1+ ROT ROT REPEAT
  NIP NIP R> DROP ;
: WEB?     ( a u -- 7 | 8 | 0 ) \ http:// or https://, how long that is
  DUP 6 > IF OVER S" http://" SAME? IF 2DROP 7 EXIT THEN THEN
  7 > IF S" https://" SAME? IF 8 EXIT THEN ELSE DROP THEN 0 ;
: SPLIT    ( a u -- )
  2DUP + U-END !  OVER U-AT !  OVER SWAP WEB? + DUP U-SITE !
  DUP U-AT @ = IF U-END @ DUP U-PATH ! DUP U-QUERY ! U-HASH ! DROP EXIT THEN
  U-END @ S" /?#" TO-ANY DUP U-PATH !  U-END @ S" ?#" TO-ANY DUP U-QUERY !  U-END @ S" #" TO-ANY U-HASH ! ;
: URL-WEB? ( -- f ) U-SITE @ U-AT @ > ;
: URL-SECURE? ( -- f ) U-SITE @ U-AT @ - 8 = ;
: URL-SITE ( -- a u ) U-SITE @ U-PATH @ OVER - ;         \ host:port, the port only if it is unusual
: URL-HOST ( -- a u ) U-SITE @ DUP U-PATH @ S" :" TO-ANY OVER - ;
: URL-PATH ( -- a u ) U-PATH @ U-HASH @ OVER - ;         \ with what follows the ?
: URL-HASH ( -- a u ) U-HASH @ U-END @ OVER - DUP IF 1- SWAP 1+ SWAP THEN ;   \ after the #
: URL-PORT ( -- n )
  URL-HOST + U-PATH @ OVER - DUP IF 1- SWAP 1+ SWAP 0 ROT ROT FOR COUNT 30 - >R SWAP A * R> + SWAP NEXT DROP
  ELSE 2DROP URL-SECURE? IF 1BB ELSE 50 THEN THEN ;

\ --- hosts ---
VARIABLE RADIX4
: PART4    ( a u -- n f ) \ 10, 0xA or 012
  A RADIX4 !
  DUP 1 > IF OVER C@ 30 = IF 8 RADIX4 ! STEP OVER C@ LOW-CASE 78 = IF 10 RADIX4 ! STEP THEN THEN THEN
  DUP 10 > IF 2DROP 0 0 EXIT THEN
  0 ROT ROT FOR ( n a ) COUNT NYBBLE DUP RADIX4 @ U< 0= IF R> 2DROP 2DROP 0 0 EXIT THEN
    ROT RADIX4 @ UM* IF R> 2DROP 2DROP 0 0 EXIT THEN
    OVER + DUP ROT U< IF R> 2DROP DROP 0 0 EXIT THEN SWAP NEXT DROP -1 ;
: LAST-PART ( a u -- a u ) \ of a name, behind its last dot
  BEGIN 2DUP OVER + S" ." TO-ANY >R 2DUP + R@ > WHILE + R> 1+ SWAP OVER - REPEAT R> DROP ;
: ENDS-IN-NUMBER? ( a u -- f )
  DUP IF 2DUP + 1- C@ 2E = IF 1- THEN THEN  LAST-PART
  DUP 0= IF NIP EXIT THEN  2DUP PART4 NIP IF 2DROP -1 EXIT THEN
  FOR COUNT 30 - A U< 0= IF R> 2DROP 0 EXIT THEN NEXT DROP -1 ;
VARIABLE IP4   VARIABLE PARTS4
: >IP4     ( a u -- f ) \ the number into IP4: 10.1 is 10.0.0.1
  DUP IF 2DUP + 1- C@ 2E = IF 1- THEN THEN
  0 IP4 !  0 PARTS4 !  OVER + SWAP                ( end a )
  BEGIN 1 PARTS4 +!  2DUP SWAP S" ." TO-ANY       ( end a dot )
    OVER - 2DUP + >R DUP 0= IF R> 2DROP 2DROP 0 EXIT THEN PART4 0= IF R> 2DROP DROP 0 EXIT THEN
    OVER R@ > PARTS4 @ 4 < AND IF                 \ not the last one
      DUP FF > OVER 0< OR IF R> 2DROP DROP 0 EXIT THEN
      4 PARTS4 @ - 3 LSHIFT LSHIFT IP4 +!  R> 1+
    ELSE
      OVER R> = 0= IF 2DROP 0 EXIT THEN  NIP
      PARTS4 @ 1 > IF DUP 5 PARTS4 @ - 3 LSHIFT RSHIFT IF DROP 0 EXIT THEN THEN
      IP4 +! -1 EXIT THEN
  AGAIN ;
: U10      ( n -- ) A U/MOD ?DUP IF RECURSE THEN 30 + U, ;
: IP4,     ( -- ) 4 FOR IP4 @ R@ 1- 3 LSHIFT RSHIFT FF AND U10 R@ 1 > IF 2E U, THEN NEXT ;
: %CHAR    ( a end -- a c ) \ one character; %41 is A
  OVER 2 + > IF DUP C@ 25 = IF DUP 1+ C@ NYBBLE 10 U< OVER 2 + C@ NYBBLE 10 U< AND IF
    DUP 1+ C@ NYBBLE 4 LSHIFT OVER 2 + C@ NYBBLE OR SWAP 3 + SWAP EXIT THEN THEN THEN COUNT ;
VARIABLE HOST0
: HOST,    ( a u -- f )
  URL> @ HOST0 !  OVER + SWAP
  BEGIN 2DUP > WHILE
    OVER %CHAR LOW-CASE DUP 21 7F WITHIN 0= OVER S" #/:<>?@[\]^|%" AMONG? OR IF 2DROP DROP 0 EXIT THEN U,
  REPEAT 2DROP
  HOST0 @ URL> @ OVER - DUP 1- FE U< 0= IF 2DROP 0 EXIT THEN
  2DUP ENDS-IN-NUMBER? IF >IP4 IF HOST0 @ URL> ! IP4, -1 ELSE 0 THEN ELSE 2DROP -1 THEN ;
: PORT,    ( a u usual -- f )
  >R DUP 0= IF R> 2DROP DROP -1 EXIT THEN  0 ROT ROT
  FOR COUNT 30 - DUP A U< 0= IF R> 2DROP 2DROP R> DROP 0 EXIT THEN
    ROT A * + DUP FFFF > IF R> 2DROP DROP R> DROP 0 EXIT THEN SWAP NEXT DROP
  DUP R> = IF DROP ELSE 3A U, U10 THEN -1 ;

\ --- joining ---
VARIABLE L-AT   VARIABLE L-END                    \ what is left of the link
: LINK-C   ( -- c | 0 ) L-AT @ DUP L-END @ < IF C@ ELSE DROP 0 THEN ;
: SLASH?   ( c -- f ) DUP 2F = SWAP 5C = OR ;
: LINK!    ( a u -- f ) \ without blanks around it, tabs and ends of lines
  BEGIN DUP IF OVER C@ 21 < ELSE 0 THEN WHILE STEP REPEAT
  BEGIN DUP IF 2DUP + 1- C@ 21 < ELSE 0 THEN WHILE 1- REPEAT
  URL-ROOM MIN URL-LINK L-AT !  URL-LINK SWAP     ( a to n )
  FOR OVER C@ DUP 9 = OVER A = OR OVER D = OR IF DROP ELSE OVER C! 1+ THEN SWAP 1+ SWAP NEXT NIP
  DUP L-END !  URL-LINK - URL-ROOM < ;
: SCHEME   ( -- n ) \ letters before the colon, or 0
  LINK-C LOW-CASE 61 7B WITHIN 0= IF 0 EXIT THEN
  L-AT @ BEGIN DUP L-END @ < WHILE
    COUNT DUP 3A = IF DROP 1- L-AT @ - EXIT THEN
    DUP LOW-CASE 61 7B WITHIN OVER 30 3A WITHIN OR SWAP S" +-." AMONG? OR 0= IF DROP 0 EXIT THEN
  REPEAT DROP 0 ;
: POP-PART ( floor -- ) \ the last /part goes
  BEGIN URL> @ OVER > WHILE -1 URL> +! URL> @ C@ 2F = IF DROP EXIT THEN REPEAT DROP ;
: DOTS?    ( a -- n ) \ is the part from there one dot, or two? also as %2e
  0 SWAP BEGIN DUP URL> @ < WHILE URL> @ %CHAR 2E = IF SWAP 1+ SWAP ELSE 2DROP 0 EXIT THEN REPEAT
  DROP DUP 2 > IF DROP 0 THEN ;
VARIABLE PATH0
: PATH,    ( -- ) \ the link from here on
  BEGIN
    URL> @  2F U,                                 ( where the part starts )
    BEGIN LINK-C DUP SLASH? 0= OVER S" ?#" AMONG? 0= AND L-AT @ L-END @ < AND WHILE
      S" #<>?`{}^" U% 1 L-AT +! REPEAT      ( start c )
    OVER 1+ DOTS? ?DUP IF ROT URL> !  2 = IF PATH0 @ POP-PART THEN  DUP SLASH? 0= IF 2F U, THEN
    ELSE NIP THEN
  SLASH? WHILE 1 L-AT +! REPEAT ;
: TAIL,    ( -- ) \ from a ? or # on
  LINK-C 3F = IF 3F U, 1 L-AT +!
    BEGIN LINK-C DUP 23 = 0= L-AT @ L-END @ < AND WHILE S" #<>'" U% 1 L-AT +! REPEAT DROP THEN
  LINK-C 23 = IF 23 U, 1 L-AT +!
    BEGIN L-AT @ L-END @ < WHILE LINK-C S" <>`" U% 1 L-AT +! REPEAT THEN ;
: ROOT,    ( -- ) URL> @ PATH0 !  LINK-C SLASH? IF 1 L-AT +! THEN PATH, TAIL, ;
: NET-PATH, ( -- f ) \ host and all that follows; "https://" is written already
  URL> @ URL-BUF - 8 = >R
  BEGIN LINK-C SLASH? WHILE 1 L-AT +! REPEAT
  L-AT @ DUP L-END @ S" /\?#" TO-ANY L-AT !       ( start )
  BEGIN DUP L-AT @ S" @" TO-ANY DUP L-AT @ < WHILE NIP 1+ REPEAT DROP     \ the name of a user
  DUP L-AT @ S" :" TO-ANY SWAP OVER OVER - HOST, 0= IF R> 2DROP 0 EXIT THEN   ( colon )
  L-AT @ OVER - DUP IF 1- SWAP 1+ SWAP THEN  R> IF 1BB ELSE 50 THEN PORT, DUP IF ROOT, THEN ;
: RELATIVE ( -- f ) \ to the base, which is SPLIT
  LINK-C SLASH? IF 1 L-AT +!
    LINK-C SLASH? IF U-AT @ U-SITE @ OVER - UTYPE NET-PATH, EXIT THEN
    -1 L-AT +!  U-AT @ U-PATH @ OVER - UTYPE ROOT, -1 EXIT THEN
  U-AT @ U-PATH @ OVER - UTYPE  URL> @ PATH0 !
  L-AT @ L-END @ =  LINK-C S" ?#" AMONG? OR IF
    U-PATH @ U-QUERY @ = IF 2F U, THEN
    U-PATH @ LINK-C 3F = IF U-QUERY ELSE U-HASH THEN @ OVER - UTYPE TAIL, -1 EXIT THEN
  U-PATH @ U-QUERY @ OVER - UTYPE  PATH0 @ POP-PART  PATH, TAIL, -1 ;
: OPAQUE,  ( n -- ) \ a scheme that is not for us: as it is
  FOR LINK-C LOW-CASE U, 1 L-AT +! NEXT L-AT @ L-END @ OVER - UTYPE ;
: WEB-SCHEME, ( n -- f ) \ http or https
  DUP 5 = >R 1+ L-AT +!                           \ past the colon
  URL-WEB? URL-SECURE? R@ = AND IF                \ http:a.htm is relative, if that is how we came here
    L-AT @ DUP C@ 2F = SWAP 1+ DUP C@ 2F = SWAP L-END @ < AND AND 0= IF R> DROP RELATIVE EXIT THEN THEN
  R> IF S" https://" ELSE S" http://" THEN UTYPE NET-PATH, ;
: IS-WEB?  ( n -- f ) \ the scheme
  DUP 4 = IF DROP L-AT @ S" http" SAME? ELSE 5 = IF L-AT @ S" https" SAME? ELSE 0 THEN THEN ;
: JOINS?   ( -- f )
  SCHEME ?DUP IF DUP IS-WEB? IF WEB-SCHEME, ELSE OPAQUE, -1 THEN EXIT THEN
  URL-WEB? IF RELATIVE ELSE 0 THEN ;
: URL-JOIN ( base u link u -- url u | 0 0 )
  LINK! 0= IF 2DROP 0 0 EXIT THEN
  URL-ROOM MIN DUP >R URL-BASE SWAP BYTES>  URL-BASE R> SPLIT
  URL-BUF URL> !  JOINS?  URL> @ URL-BUF URL-ROOM + 4 - < AND
  IF URL-BUF URL> @ OVER - 2DUP SPLIT ELSE 0 0 THEN ;
: URL-PARSE ( a u -- url u | 0 0 ) S" " 2SWAP URL-JOIN ;
