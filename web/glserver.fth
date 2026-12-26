\ Port 7 for a single explicitly selected isolated application. Use the
\ same checked WebGL driver as domgl. The page selects an operation,
\ never an execution token, an argument count or a host address.
HEX NATIVE-OFF
VARIABLE BG-OWNER 0 BG-OWNER !
VARIABLE BG-GEN VARIABLE BG-DOC VARIABLE BG-OPENED
VARIABLE BG-BUSY 0 BG-BUSY !
VARIABLE BG-REPLY-BITS
VARIABLE BG-SPEC VARIABLE BG-WRITE VARIABLE BG-SIZE
CREATE BG-ARGS 40 ALLOT
: BG-ARG ( i -- a ) 4 * BG-ARGS + ;
: BG-NEED 0= IF -1 THROW THEN ;
: BG-PUT ( from offset bytes -- ) DUP IF BG-OWNER @ >BOX BG-NEED ELSE 2DROP DROP THEN ;
: BG-GET ( offset to bytes -- ) DUP IF BG-OWNER @ BOX> BG-NEED ELSE 2DROP DROP THEN ;
\ The host script engine sleeps. Keep the first 12 MiB for downloads,
\ then 4 MiB for the driver and 8 MiB for a transfer, below the stores.
: BG-DATA JS-AT @ 1000000 + ;
: BG-LENGTH ( n -- n ) DUP 800001 U< BG-NEED ;
: BG-INPUT ( slot n -- )
  BG-LENGTH OVER @ BG-DATA ROT BG-GET BG-DATA SWAP ! ;
: BG-SPAN ( slot -- )
  DUP 4 + @ OVER @ 0= IF BG-SPEC @ @ ['] WG-BUFFERDATA = BG-SPEC @ @ ['] WG-TEXIMAGE2D = OR IF 2DROP EXIT THEN THEN
  BG-INPUT ;
: BG-PICTURE ( slot -- )
  DUP 4 + @ OVER 8 + @  DUP 1001 U< BG-NEED OVER 1001 U< BG-NEED * 4 * BG-INPUT ;
: BG-OUTPUT ( slot -- )
  DUP @ BG-WRITE ! DUP 4 + @ BG-LENGTH DUP BG-SIZE !
  BG-SPEC @ 4 + @ E = IF BG-INPUT EXIT THEN
  0 BG-DATA ROT WM-FILL BG-DATA SWAP ! ;
: BG-PREP ( transfer -- )
  DUP 1 A WITHIN IF 1- BG-ARG BG-SPAN EXIT THEN
  DUP B = IF DROP 3 BG-ARG @ DUP 200001 U< BG-NEED 4 * 2 BG-ARG SWAP BG-INPUT EXIT THEN
  DUP C = IF DROP 5 BG-ARG BG-PICTURE EXIT THEN
  DUP D = IF DROP 6 BG-ARG BG-PICTURE EXIT THEN
  DUP E = IF DROP 6 BG-ARG BG-OUTPUT EXIT THEN
  DUP F = IF DROP BG-ARGS BG-OUTPUT EXIT THEN
  10 = IF WG-ANSWER 400 ERASE THEN ;
: BG-AFTER ( transfer -- )
  DUP E 10 WITHIN IF DROP BG-DATA BG-WRITE @ BG-SIZE @ BG-PUT EXIT THEN
  DUP 10 = IF DROP WG-ANSWER 6B00080 400 BG-PUT EXIT THEN
  11 13 WITHIN IF
    BG-ARGS 4 + @ DUP FF001 U< BG-NEED BG-ARGS @ P-TILE ROT BG-PUT P-TILE BG-ARGS !
  THEN ;
: ROWS-WRITER S" >BOX-ROWS" FIND ?DUP IF 4 + @ THEN ;
ROWS-WRITER CONSTANT BG-ROWS-XT
VARIABLE BG-SNAPSHOT-WAIT VARIABLE BG-SNAPSHOT-COPY
: BG-OPAQUE ( -- used? )
  0 BG-SNAPSHOT-WAIT ! 0 BG-SNAPSHOT-COPY !
  BG-ROWS-XT 0= IF 0 EXIT THEN
  TICKS >R 1 BG-ARG @ BG-LENGTH 2 BG-ARG @ WG-OPAQUE-ROWS
  TICKS R> - BG-SNAPSHOT-WAIT ! DUP 0= IF EXIT THEN
  TICKS >R BG-ARGS @ ROT ROT BG-OWNER @ BG-ROWS-XT EXECUTE
  TICKS R> - BG-SNAPSHOT-COPY ! BG-NEED -1 ;
VARIABLE BG-COUNT 0 BG-COUNT !
CREATE BG-TABLE 800 ALLOT
: BGC ( in out transfer "name" -- )
  BG-COUNT @ 80 U< BG-NEED
  BG-COUNT @ 10 * BG-TABLE + >R
  PARSE-NAME FIND DUP BG-NEED 4 + @ R@ !
  R@ 4 + ! R@ 8 + ! R> C + ! 1 BG-COUNT +! ;
\ The low byte is the ordinary operation. Upper bits count queued scalar
\ state changes, for the same context. The queue occupies its own mailbox
\ below the tile, outside argument, answer, and browser-request cells.
CREATE BG-ROWS 400 ALLOT
VARIABLE BG-IN
: BG-ENTRY ( op -- spec ) 1- DUP BG-COUNT @ U< BG-NEED 10 * BG-TABLE + ;
: BG-VALUES ( args spec -- ... )
  C + @ SWAP BG-IN ! ?DUP IF DUP FOR DUP R@ - 4 * BG-IN @ + @ SWAP NEXT DROP THEN ;
: BG-ROW ( i -- a ) 5 LSHIFT BG-ROWS + ;
: BG-REPLAY ( count -- )
  DUP 5 LSHIFT 6B00500 BG-ROWS ROT BG-GET
  \ Check every operation before applying any. These descriptors have no
  \ host addresses, spans, outputs, or context changes.
  DUP FOR R@ 1- BG-ROW DUP @ BG-ENTRY DUP 4 + @ DUP 100 = SWAP 200 = OR BG-NEED SWAP ! NEXT
  DUP FOR DUP R@ - BG-ROW DUP @ >R 4 + R@ BG-VALUES R> @ EXECUTE NEXT DROP ;
: BG-CALL ( context op -- ok? )
  DUP 0= IF DROP 4 AND BG-REPLY-BITS !
    BG-OPENED @ OPENED# @ = IF -1 EXIT THEN
    JS-AT @ C00000 + 400000 WG-OPEN DUP IF OPENED# @ BG-OPENED ! THEN EXIT
  THEN
  BG-OPENED @ OPENED# @ = BG-NEED
  DUP 8 RSHIFT DUP 21 U< BG-NEED SWAP FF AND
  ?DUP IF BG-ENTRY ELSE 0 THEN BG-SPEC !
  SWAP WG-ON ?DUP IF BG-REPLAY THEN
  BG-SPEC @ ?DUP 0= IF -1 EXIT THEN
  C + @ 4 * 6B00040 BG-ARGS ROT BG-GET
  BG-SPEC @ 4 + @ FF AND DUP F = IF BG-OPAQUE IF DROP -1 EXIT THEN THEN BG-PREP
  BG-ARGS BG-SPEC @ BG-VALUES BG-SPEC @ @ EXECUTE
  BG-SPEC @ 8 + @ ?DUP IF
    FOR R@ 1- BG-ARG ! NEXT BG-SPEC @ 4 + @ FF AND BG-AFTER
    BG-ARGS 6B00040 BG-SPEC @ 8 + @ 4 * BG-PUT
  ELSE BG-SPEC @ 4 + @ FF AND BG-AFTER THEN -1 ;
: BG-PORT ( context op box -- status )
  \ Bit 0 acknowledges the request. Bit 2 says this context is healthy.
  \ Driver loss is recorded synchronously by a host WebGL command.
  DUP BOX? 0= IF DROP 2DROP 0 EXIT THEN
  DUP BG-OWNER @ = SWAP BOX-GEN BOX'S @ BG-GEN @ = AND
  DOC# @ BG-DOC @ = AND APP-DOC @ BG-DOC @ = AND
  OPENED# @ 0= AWAKE @ OR BG-BUSY @ OR 0= AND
  JS-ROOM @ 1800000 NET-ROOM + STORE-ROOM + STORE-LIMIT + U< 0= AND
  0= IF 2DROP 0 EXIT THEN
  DUP >R -1 BG-BUSY ! ['] BG-CALL CATCH IF 2DROP 0 THEN 0 BG-BUSY ! 1 AND
  DUP R> 0= 0= AND BG-REPLY-BITS @ 0= 0= AND IF WG-ALIVE? IF 4 OR THEN THEN ;
: BG-CLIENT ( box -- )
  FOR-BOX ! S" /web/glclient.fth" FILE> S" /web/glcalls.fth" FILE> S" /web/domgl.fth" FILE>
  S" HEX -1 WEBGL-ROOM !" FOR-BOX @ GIVE ;
: BG-ADMIT ( box -- )
  DUP BG-OWNER ! DUP BOX-GEN BOX'S @ BG-GEN ! DOC# @ BG-DOC ! 0 BG-OPENED ! 0 BG-REPLY-BITS !
  ['] BG-PORT 7 ROT PORT ;
: BG-CLOSE ( -- )
  0 BG-OWNER !
  BG-OPENED @ ?DUP IF OPENED# @ = AWAKE @ 0= AND IF WG-TIDY THEN THEN
  0 BG-OPENED ! ;
: BG-APP ( box -- )
  OPENED# @ 0= IF DROP EXIT THEN
  BG-CLOSE DUP BG-CLIENT STILL? IF BG-ADMIT ELSE DROP THEN ;
' BG-APP 'APP-DRAWERS !
' BG-CLOSE 'APP-CLOSE !
