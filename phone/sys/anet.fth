\ HTTP transport; AS-WEB calls into the Wi-Fi/TLS house on the phone.
DECIMAL
: AS-URL S" https://api.anthropic.com/v1/messages" ;
: AS-DECIMAL ( a u -- n f ) DUP 1 10 WITHIN 0= IF 2DROP 0 0 EXIT THEN
  0 SWAP FOR OVER C@ 48 - DUP 10 U< 0= IF R> DROP 2DROP DROP 0 0 EXIT THEN
    SWAP 10 * + SWAP 1+ SWAP NEXT NIP -1 ;
: AS-DIGITS AS-DECIMAL 0= IF DROP -2 THROW THEN ;
: AS-MONTH ( a -- n ) S" JanFebMarAprMayJunJulAugSepOctNovDec" DROP
  12 FOR 2DUP 3 SAME? IF 2DROP R> 13 SWAP - EXIT THEN 3 + NEXT 2DROP -2 THROW ;
: AS-DATE ( a u -- seconds since 2000 ) \ HTTP's preferred date form
  29 = 0= IF DROP -2 THROW THEN >R
  R@ 12 + 4 AS-DIGITS R@ 8 + AS-MONTH R@ 5 + 2 AS-DIGITS
  R@ 17 + 2 AS-DIGITS R@ 20 + 2 AS-DIGITS S" MINUTES" AS-WEB 60 * R> 23 + 2 AS-DIGITS + ;
: AS-DATE-DELAY ( a u -- seconds ) AS-DATE S" date" S" HTTP-FIELD" AS-WEB AS-DATE - 0 MAX ;
: AS-RETRY-HEADER ( a u -- ) DUP 0= IF 2DROP EXIT THEN
  2DUP AS-DECIMAL IF NIP NIP ELSE DROP ['] AS-DATE-DELAY CATCH IF 2DROP EXIT THEN THEN
  86400 MIN 1000 * 1 MAX AS-DELAY ! ;
: AS-HTTP ( body-a body-u -- status )
  S" POST" AS-URL S" HTTP[" AS-WEB
  S" application/json" S" content-type" S" +HEAD" AS-WEB
  KEY$ S" x-api-key" S" +HEAD" AS-WEB
  S" 2026-10-21" S" anthropic-version" S" +HEAD" AS-WEB
  S" server-side-fallback-2026-07-01" S" anthropic-beta" S" +HEAD" AS-WEB
  ['] AS-PIECE S" ]HTTP" AS-WEB 0= IF S" WHY" AS-WEB AS-NOTE 0 EXIT THEN
  S" retry-after" S" HTTP-FIELD" AS-WEB AS-RETRY-HEADER S" HTTP-CODE" AS-WEB @ ;

: AS-WITH-TLS ( xt -- ) \ PROOFS gets time if needed; browser TODAY copies it into x509's DATE!
  >R S" PROOFS" AS-WEB S" TODAY" AS-WEB R> S" WITH-TLS" AS-WEB ;
VARIABLE AS-TLS-USED VARIABLE AS-TLS-OWNED VARIABLE AS-LAST-POST VARIABLE AS-POSTED
: AS-TLS-DROP ( -- ) \ close secure links, keeping the existing table installed for the next request
  0 AS-POSTED ! AS-TLS-USED @ IF S" TLS" AS-WEB @ ?DUP IF >R
    S" HTTP-DROP-SECURE" AS-WEB-XT ?DUP IF EXECUTE THEN S" OFF-TLS" AS-WEB R> S" TLS" AS-WEB ! THEN THEN ;
: AS-TLS-CLOSE ( -- ) \ at Leave, restore an externally installed table or release our own
  AS-TLS-USED @ IF AS-TLS-DROP AS-TLS-OWNED @ IF 0 S" TLS" AS-WEB ! THEN THEN
  0 AS-TLS-USED ! 0 AS-TLS-OWNED ! ;
: AS-TLS-STALE? ( -- f ) AS-POSTED @ IF S" UPTIME" AS-WEB AS-LAST-POST @ - 10 U< 0= ELSE 0 THEN ;
: AS-TLS-POST ( a u -- status )
  -1 AS-TLS-USED ! S" TLS" AS-WEB @ 0= IF S" SECURE" AS-WEB S" TLS" AS-WEB ! -1 AS-TLS-OWNED ! THEN
  ['] AS-HTTP AS-WITH-TLS ;
: AS-NET-POST ( a u -- status ) AS-WEB-OK @ 0= IF 2DROP S" No network. Join Wi-Fi first." AS-NOTE 0 EXIT THEN
  S" ONLINE?" AS-WEB 0= IF AS-TLS-DROP 2DROP S" No network. Join Wi-Fi first." AS-NOTE 0 EXIT THEN
  AS-TLS-STALE? IF AS-TLS-DROP THEN
  ['] AS-TLS-POST CATCH
  S" HTTP-WIPE" AS-WEB-XT ?DUP IF EXECUTE THEN
  ?DUP IF >R AS-TLS-DROP R> THROW THEN
  DUP IF S" UPTIME" AS-WEB AS-LAST-POST ! -1 AS-POSTED ! ELSE AS-TLS-DROP THEN ;
