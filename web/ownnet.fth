\ ownnet.fth: the home's network, and how a page of the web is kept out of it: by number, by name, behind a redirect,
\ behind what the name server answers. Load it after http.fth: it uses its hooks and those of net.fth.
\     ip OWN-IP? ( -- f )      0. 10. 127. 100.64/10 169.254. 172.16/12 192.0.0/24 192.168. 198.18/15, from 224 on
\     OWN-NET? ( -- f )        the address URL-PARSE or URL-JOIN has just made leads into the home, or nobody knows where
\     url u home? OUT-GET ( -- a u code end u )   GET for a page: each redirect, each address of a name judged before we
\                               go there; home? -1 for a page of the home itself. Code 0: nothing came, or not all
\     xt home? GUARDED-OUT      runs xt so, as the browser's own loader does for where a page of the web sends us
HEX
VARIABLE IP-A   VARIABLE IP-B   VARIABLE IP-C
: OWN-IP?  ( ip -- f ) \ 0. 10. 127. 100.64/10 169.254. 172.16/12 192.0.0/24 192.168. 198.18/15 and from 224 on
  DUP 18 RSHIFT IP-A !  DUP 10 RSHIFT FF AND IP-B !  8 RSHIFT FF AND IP-C !  IP-A @ DUP 0= OVER A = OR OVER 7F = OR SWAP DF > OR
  IP-A @ 64 = IP-B @ C0 AND 40 = AND OR  IP-A @ A9 = IP-B @ FE = AND OR  IP-A @ AC = IP-B @ F0 AND 10 = AND OR
  IP-A @ C0 = IP-B @ A8 = AND OR  IP-A @ C0 = IP-B @ IP-C @ OR 0= AND OR  IP-A @ C6 = IP-B @ FE AND 12 = AND OR ;
VARIABLE ENDS-A   VARIABLE ENDS-N
: ENDS-AS? ( a u s n -- f ) \ the name is it, or ends in .it
  ENDS-N ! ENDS-A !  DUP ENDS-N @ = IF DROP ENDS-A @ ENDS-N @ SAME? EXIT THEN  DUP ENDS-N @ > 0= IF 2DROP 0 EXIT THEN
  + ENDS-N @ -  DUP 1- C@ 2E =  SWAP ENDS-A @ ENDS-N @ SAME? AND ;
: OWN-NAME? ( a u -- f ) \ names that lead into the home, and to our disk: no dot, localhost, local, lan, home, box, localdomain,
  \ home.arpa, internal
  DUP IF 2DUP + 1- C@ 2E = IF 1- THEN THEN  2DUP OVER + S" ." TO-ANY >R 2DUP + R> = IF 2DROP -1 EXIT THEN
  2DUP S" localhost" ENDS-AS? >R  2DUP S" local" ENDS-AS? >R  2DUP S" lan" ENDS-AS? >R  2DUP S" home" ENDS-AS? >R  2DUP S" box" ENDS-AS? >R
  2DUP S" localdomain" ENDS-AS? >R  2DUP S" home.arpa" ENDS-AS? >R  S" internal" ENDS-AS?  R> OR R> OR R> OR R> OR R> OR R> OR R> OR ;
: TWO-DOTS? ( a u -- f ) DUP 2 < IF 2DROP 0 EXIT THEN  1- FOR DUP C@ 2E = OVER 1+ C@ 2E = AND IF R> 2DROP -1 EXIT THEN 1+ NEXT DROP 0 ;
: OWN-NET? ( -- f ) \ of the address URL-PARSE or URL-JOIN has just made. Whoever asks the name server asks OWN-IP? of its answer, too
  URL-HOST DUP 0= IF 2DROP -1 EXIT THEN  OVER C@ DUP 5B = SWAP 2E = OR IF 2DROP -1 EXIT THEN  2DUP >IP4 IF 2DROP IP4 @ OWN-IP? EXIT THEN
  2DUP TWO-DOTS? IF 2DROP -1 EXIT THEN                       \ empty names between dots: nobody knows what they lead to
  DUP IF 2DUP + 1- C@ 2E = IF 1- THEN THEN  2DUP LAST-PART DROP C@ 30 3A WITHIN IF 2DROP -1 EXIT THEN   \ 127.0x00..01: a number after all
  OWN-NAME? ;
\ --- going out for a page ---
VARIABLE HOME-TOO   0 HOME-TOO !   CREATE HOP URL-ROOM ALLOT
: HOP-OK?  ( url u -- f ) \ a redirect, made whole already
  URL-ROOM MIN DUP >R HOP SWAP MOVE  HOP R> URL-PARSE DUP 0= IF 2DROP 0 EXIT THEN  WEB? 0= IF 0 EXIT THEN
  HOME-TOO @ IF -1 EXIT THEN  OWN-NET? 0= ;
: IP-OK?   ( ip -- f ) HOME-TOO @ IF DROP -1 ELSE OWN-IP? 0= THEN ;     \ what the name server says, before we connect
: LINK-OK? ( -- f ) TCP-IP @ IP-OK? ;                                   \ a link that is open already
: GUARDED-OUT ( i*x xt home? -- j*x )
  HOME-TOO !  'HOP-OK? @ >R  'DIAL-OK? @ >R  'LINK-OK? @ >R  ['] HOP-OK? 'HOP-OK? !  ['] IP-OK? 'DIAL-OK? !  ['] LINK-OK? 'LINK-OK? !
  CATCH  R> 'LINK-OK? !  R> 'DIAL-OK? !  R> 'HOP-OK? !  0 HOME-TOO !  THROW ;
8000 CONSTANT OUT-ROOM   CREATE OUT-BODY OUT-ROOM ALLOT     \ the browser may give it more room: OUT-AT, OUT#
VARIABLE OUT-AT   OUT-BODY OUT-AT !   VARIABLE OUT#   OUT-ROOM OUT# !
: OUT-GET  ( url u home? -- a u code end u ) \ no cookies, no lines of ours in the head
  HOME-TOO !  2DUP HOP-OK? 0= IF 2DROP 0 0 0 0 0 EXIT THEN
  ROOM-AT @ >R  ROOM# @ >R  OUT-AT @ OUT# @ REGION  ['] GET HOME-TOO @ GUARDED-OUT  R> R> SWAP REGION
  WHY# @ IF 2DROP 0 0 0 ELSE HTTP-CODE @ THEN  PAGE-URL ;
