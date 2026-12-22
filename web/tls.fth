\ tls.fth: TLS 1.3 (RFC 8446), only as a client, over the TCP words of net.fth. Needs crypto.fth,
\ http.fth and x509.fth before it. One connection at a time.
\   TLS-OPEN   ( host u port -- ok? )  only to a server that has proved its name, see x509.fth
\   TLS-SEND   ( a u -- ok? )          all of it, and only to such a server
\   TLS-GET    ( a u -- n )            0: a proper end. -1: cut, broken or refused, never a normal end
\   TLS-CLOSE  ( -- )
\ All of it belongs to the TCP connection that TLS-OPEN made: while TCP-USE has chosen another one nothing is
\ sent or taken, as the keys are not for that. By hand each wait has GET-LIMIT ms; from http.fth it is the
\ limit of the whole request, whatever comes: tickets, or single bytes.
\   .REASON    ( -- )                  why it failed
\ The exception, for http.fth's GET-UNVERIFIED and for trying things out; never for keys and passwords:
\   TLS-OPEN-ANY ( host u port -- ok? ) to anybody. It says so, and VERIFIED? ( -- a ) holds 0 then
\   TLS-ASK-ANY ( a u -- ok? )         one question over it: none after an answer has come. TLS-SEND refuses
\ One suite: AES-128-GCM with SHA-256, and X25519. Not here, and refused where it matters: TLS 1.2,
\ HelloRetryRequest, tickets, early data, certificates of ours. No good random numbers: no connection.
HEX

\ --- memory: one record, with what is left of a message before it, and a small one to send ---
5000 CONSTANT IN#    CREATE IN-BUF IN# ALLOT
500  CONSTANT OUT#   CREATE OUT-BUF OUT# ALLOT    VARIABLE OUT>
\ Keys of one direction: 0 secret, 20 nonce of 12 bytes, 30 how many records, 34 for AES-GCM
34 GCM-SIZE + CONSTANT /KEYS
/KEYS 2* 100 + CONSTANT SECRETS#   CREATE SECRETS SECRETS# ALLOT
SECRETS       CONSTANT PRIVATE                    \ our half of the key for this connection
SECRETS 20 +  CONSTANT SHARED                     \ what both halves give
SECRETS 40 +  CONSTANT MASTER                     \ from which the others come
SECRETS 60 +  CONSTANT A-KEY                      \ one that is needed only for a moment
SECRETS 80 +  CONSTANT LATER-OUT                  \ for OUT-KEYS after the greeting
SECRETS 100 + CONSTANT IN-KEYS   IN-KEYS /KEYS + CONSTANT OUT-KEYS
CREATE OUR-RANDOM 40 ALLOT                        \ 20 as such, 20 as the number of a "session"
CREATE ID$ 8 ALLOT                                \ the latter; empty: no favour to old boxes
CREATE NONCE C ALLOT         CREATE SO-FAR 20 ALLOT      CREATE A-SUM 20 ALLOT
CREATE ZEROS 20 ALLOT   ZEROS 20 ERASE
VARIABLE LOCKED>   VARIABLE LOCKED<               \ do we encrypt, do they?
VARIABLE PHASE     0 PHASE !                      \ 0 closed, 1 greeting, 2 open, 3 they ended, 4 being wiped
VARIABLE ON-TCP                                   \ which connection of TCP it is, by our port
: OURS?    ( -- f ) TCP-OURS @ ON-TCP @ = ;
VARIABLE VERIFIED?   VARIABLE LOOSE               \ has it proved its name, may it be anybody?
VARIABLE ANSWERED                                \ something came from them
VARIABLE THEIRS                                   \ number of the alert they sent
: .REASON  ( -- ) REASON @ REASON# @ TYPE THEIRS @ ?DUP IF SPACE U. THEN ;
: WIPE-ALL ( -- )
  SECRETS SECRETS# ERASE  OUT-BUF OUT# ERASE  IN-BUF IN# ERASE  0 LOCKED> ! 0 LOCKED< ! 0 VERIFIED? ! ;

\ --- keys ---
: DERIVE   ( secret label u to -- ) >R SO-FAR 20 R> 20 HKDF-LABEL ;   \ with the messages so far
: RAISE    ( bytes32 -- ) \ the next MASTER from the last and something new
  A-SUM 0 A-SUM SHA256  MASTER S" derived" A-SUM 20 A-KEY 20 HKDF-LABEL
  >R A-KEY 20 R> 20 MASTER HKDF-EXTRACT ;
: MAKE-KEYS ( keys -- ) \ from its secret
  >R  R@ S" key" 0 0 A-KEY 10 HKDF-LABEL  A-KEY R@ 34 + GCM-KEY
  R@ S" iv" 0 0 R@ 20 + C HKDF-LABEL  0 R> 30 + ! ;
: NEXT-KEYS ( keys -- )
  >R  R@ S" traffic upd" 0 0 A-KEY 20 HKDF-LABEL  A-KEY R@ 20 MOVE  R> MAKE-KEYS ;
: NONCE-OF ( keys -- ) \ the record's number goes into it. AES-GCM is good for 1600000 records
  DUP 20 + NONCE C MOVE  30 + DUP @ DUP 1000000 U< 0= 50 S" too many records" REFUSE-IF
  4 FOR DUP FF AND NONCE 7 + R@ + DUP C@ ROT XOR SWAP C! 8 RSHIFT NEXT DROP  1 SWAP +! ;
: PROOF    ( keys to -- ) \ that one has the secret and saw the same messages
  >R S" finished" 0 0 A-KEY 20 HKDF-LABEL  A-KEY 20 SO-FAR 20 R> HMAC256 ;

\ --- sending. A record is put together in its buffer, behind room for its head of 5 bytes ---
: >B       ( c -- ) OUT> @ OUT# 11 - U< 0= 50 S" too long to send" REFUSE-IF  OUT-BUF OUT> @ + C!  1 OUT> +! ;
: >W       ( n -- ) DUP 8 RSHIFT >B >B ;          \ the highest byte goes first, everywhere
: >$       ( a u -- ) FOR COUNT >B NEXT DROP ;
: OPEN#    ( n -- at n ) OUT> @ SWAP DUP FOR 0 >B NEXT ;    \ room for a length of n bytes
: CLOSE#   ( at n -- ) \ what it counts ends here
  2DUP + OUT> @ SWAP -  ROT ROT                                             ( length at n )
  FOR OVER R@ 1- 3 LSHIFT RSHIFT OVER OUT-BUF + C! 1+ NEXT 2DROP ;
: RECORD   ( -- ) 5 OUT> ! ;
: SEND-AS  ( kind -- ok? )
  LOCKED> @ IF >B 17 THEN OUT-BUF C!  3 OUT-BUF 1+ C!  LOCKED< @ IF 3 ELSE 1 THEN OUT-BUF 2 + C!
  OUT> @ 5 - LOCKED> @ IF 10 + THEN  DUP 8 RSHIFT OUT-BUF 3 + C!  OUT-BUF 4 + C!
  LOCKED> @ IF
    OUT-KEYS NONCE-OF  OUT-KEYS 34 + NONCE OUT-BUF 5  OUT-BUF 5 + OUT> @ 5 -  GCM-SEAL  10 OUT> +! THEN
  OUT-BUF OUT> @ TCP-SEND ;
: ?SENT    ( ok? -- ) 0= 0 S" the connection was cut" REFUSE-IF ;
: TELL     ( alert -- ) RECORD DUP IF 2 ELSE 1 THEN >B >B 15 SEND-AS DROP ;

\ --- records that come in ---
VARIABLE HS#                                      \ bytes of messages at IN-BUF, not used yet
VARIABLE DATA>   VARIABLE DATA#                   \ what the last record brought
VARIABLE IDLE                                     \ records with nothing in them, one after the other
: ?TIME    ( f -- ) A S" a message at the wrong time" REFUSE-IF ;
: ?ROOM    ( f -- ) 50 S" a message is too long" REFUSE-IF ;
: ?LONG    ( f -- ) 16 S" a record is too long" REFUSE-IF ;
: FILL-IN  ( a u -- ) \ all of it
  BEGIN DUP WHILE  LATE? 0 S" it takes too long" REFUSE-IF  2DUP TCP-GET  DUP 1 < 0= ?SENT  2DUP < 50 S" TCP gave too much" REFUSE-IF
    DUP >R - SWAP R> + SWAP REPEAT 2DROP ;
: UNLOCK   ( a u -- ) \ what is behind a head
  DUP 11 < 32 S" a record is too short" REFUSE-IF  10 - DUP 4001 > ?LONG  DUP DATA# ! OVER DATA> !
  IN-KEYS NONCE-OF  >R >R  IN-KEYS 34 + NONCE R@ 5 - 5 R> R> GCM-OPEN
  0= 14 S" a record was changed on its way" REFUSE-IF ;
: INNER    ( -- kind ) \ the last byte that is not 0; before it are the contents
  BEGIN DATA# @ 0= ?TIME  -1 DATA# +!  DATA> @ DATA# @ + C@ ?DUP UNTIL ;
: ALARM    ( -- ) \ they end it, properly or not
  DATA# @ 2 = 0= ?BAD  0 DATA# !  DATA> @ 1+ C@ DUP 0= IF DROP 3 PHASE ! EXIT THEN
  THEIRS ! -1 0 S" the server sent an alert:" REFUSE-IF ;
: ONE-RECORD ( -- kind ) \ or 0, if it means nothing
  HS# @ 5 + IN# > ?ROOM  IN-BUF HS# @ + DUP 5 FILL-IN
  DUP 1+ C@ 3 = 0= 46 S" this is not TLS" REFUSE-IF
  DUP C@ SWAP DUP 3 + C@ 8 LSHIFT OVER 4 + C@ OR  SWAP 5 + SWAP             ( kind a u )
  DUP LOCKED< @ IF 4100 ELSE 4000 THEN > ?LONG  DUP HS# @ + 5 + IN# > ?ROOM  2DUP FILL-IN  ROT
  DUP 14 = PHASE @ 1 = AND IF                     \ for old boxes in between
    DROP 1 = 0= ?TIME C@ 1 = 0= ?TIME 0 EXIT THEN
  LOCKED< @ IF 17 = 0= ?TIME UNLOCK INNER ELSE ROT ROT DATA# ! DATA> ! THEN
  DUP 15 18 WITHIN 0= ?TIME
  DUP 17 = IF LOCKED< @ 0= PHASE @ 1 = OR HS# @ OR ?TIME  DATA# @ 0= IF DROP 0 THEN EXIT THEN
  DATA# @ 0= ?TIME  DUP 15 = IF HS# @ ?TIME ALARM THEN ;
: RECORD>  ( -- kind ) \ 16 a message, 17 data; 15 they ended it
  0 IDLE !  BEGIN ONE-RECORD ?DUP 0= WHILE
    1 IDLE +! IDLE @ 20 > A S" too many empty records" REFUSE-IF REPEAT ;

\ --- messages: at IN-BUF, over several records, or several in one ---
VARIABLE MSG#                                     \ length of the one at hand, with its head of 4
: DROP-MSG ( -- ) MSG# @ NEGATE HS# +!  IN-BUF MSG# @ + IN-BUF HS# @ MOVE  0 MSG# ! ;
: ADD-TO   ( -- ) \ the last record to the ones before
  DATA> @ IN-BUF HS# @ + DATA# @ MOVE  DATA# @ HS# +!  0 DATA# ! ;
: READY?   ( -- f ) \ is one complete?
  HS# @ 4 < IF 0 EXIT THEN
  IN-BUF 1+ C@ 10 LSHIFT IN-BUF 2 + C@ 8 LSHIFT OR IN-BUF 3 + C@ OR 4 +
  DUP IN# > ?ROOM  HS# @ OVER < IF DROP 0 ELSE MSG# ! -1 THEN ;
: MESSAGE  ( -- kind )
  DROP-MSG BEGIN READY? 0= WHILE
    RECORD> 15 = 0 S" the server ended it too early" REFUSE-IF ADD-TO REPEAT  IN-BUF C@ ;
: EXPECT   ( kind -- ) MESSAGE = 0= ?TIME ;
: READ-IT  ( xt -- ) IN-BUF 4 + MSG# @ 4 - ROT INSIDE ;
: NOTE     ( -- ) IN-BUF MSG# @ SHA256-ADD  SO-FAR SHA256-COPY ;      \ both sides sum up all messages
: ?LAST    ( -- ) HS# @ MSG# @ - ?TIME ;          \ after it come other keys: nothing may be waiting

\ --- what we say ---
CREATE SIGS HEX, 0403 0503 0804 0805 0401 0501 0601 ;        \ ECDSA, PSS; 01 only in certificates
: HELLO    ( -- )
  RECORD  1 >B 3 OPEN#  303 >W  OUR-RANDOM 20 >$  ID$ 4 + @ >B ID$ GET$ >$
  2 >W 1301 >W  100 >W  2 OPEN#
    0 >W 2 OPEN# 2 OPEN# 0 >B 2 OPEN# HOST$ GET$ >$ CLOSE# CLOSE# CLOSE#      \ which server
    A >W 4 >W 2 >W 1D >W                                                      \ X25519
    D >W 2 OPEN# 2 OPEN# SIGS COUNT >$ CLOSE# CLOSE#
    10 >W 2 OPEN# 2 OPEN# 8 >B S" http/1.1" >$ CLOSE# CLOSE#
    2B >W 3 >W 2 >B 304 >W                                                    \ TLS 1.3
    33 >W 2 OPEN# 2 OPEN# 1D >W 2 OPEN#
      OUT> @ 20 FOR 0 >B NEXT OUT-BUF + PRIVATE X25519-BASE CLOSE# CLOSE# CLOSE#
  CLOSE# CLOSE# ;
: SAY-IT   ( -- ) \ a message of ours; SAY is speech
  OUT-BUF 5 + OUT> @ 5 - SHA256-ADD  SO-FAR SHA256-COPY  16 SEND-AS ?SENT ;

\ --- what they say ---
VARIABLE EXTS                                     \ those that were there, a bit for each
CREATE RETRY HEX, CF21AD74E59A6111 BE1D8C021E65B891 C2A211167ABB8C5E 079E09E2C8A8339C ;
: ONLY     ( bit -- ) DUP EXTS @ AND 2F S" the same thing twice" REFUSE-IF EXTS +! ;
: ?ASKED   ( f -- ) 6E S" an answer to what we did not ask" REFUSE-IF ;
: ?TLS13   ( f -- ) 46 S" the server has only TLS 1.2 or older" REFUSE-IF ;
: VERSION  ( -- ) U16 304 = 0= ?TLS13 ;
: SHARE    ( -- )
  U16 1D = 0= 2F S" another kind of key than ours" REFUSE-IF  V16 20 = 0= ?BAD
  SHARED PRIVATE ROT X25519 0= 2F S" a key that is none" REFUSE-IF ;
: HELLO-EXTS ( -- )
  BEGIN LEFT# @ WHILE U16 V16 ROT
    DUP 2B = IF DROP 1 ONLY ['] VERSION INSIDE ELSE 33 = 0= ?ASKED 2 ONLY ['] SHARE INSIDE THEN REPEAT ;
: HELLO>   ( -- )
  U16 303 = 0= ?TLS13
  20 TAKES 20 RETRY COUNT SAME 28 S" the server wants another kind of key (HelloRetryRequest)" REFUSE-IF
  V8 U16 U8  0 EXTS !  LEFT# @ IF V16 ['] HELLO-EXTS INSIDE THEN                  ( id u suite 0 )
  EXTS @ 1 AND 0= ?TLS13
  SWAP 1301 = 0= OR 2F S" another cipher than ours" REFUSE-IF
  ID$ GET$ SAME 0= 2F S" an answer to another hello" REFUSE-IF
  EXTS @ 2 AND 0= 6D S" the server sent no key" REFUSE-IF ;
CREATE HTTP11 HEX, 0009 08 687474702F312E31 ;
: FURTHER  ( -- ) \ EncryptedExtensions
  BEGIN LEFT# @ WHILE U16 V16 ROT
    DUP 10 = IF DROP 1 ONLY HTTP11 COUNT SAME 0= 78 S" the server does not speak HTTP/1.1" REFUSE-IF ELSE
    DUP 0= IF DROP 2 ONLY ?BAD DROP ELSE A = 0= ?ASKED 4 ONLY 2DROP THEN THEN REPEAT ;
: FURTHER> ( -- ) V16 ['] FURTHER INSIDE ;
: REQUEST> ( -- ) V8 NIP ?BAD V16 2DROP ;         \ they would like a certificate of ours
: CERTS    ( -- )
  0 SENT# !  BEGIN LEFT# @ WHILE
    SENT# @ MAX-SENT = 2B S" too many certificates" REFUSE-IF
    V24 DUP 0= ?BAD SENT# @ SENT-AT PUT$ 1 SENT# +!  V16 NIP ?ASKED REPEAT
  SENT# @ 0= 32 S" the server sent no certificate" REFUSE-IF ;
: CERTS>   ( -- ) V8 NIP ?BAD  V24 ['] CERTS INSIDE ;
CREATE KEPT 210 ALLOT                             \ the key of the server's certificate
: KEEP     ( piece to -- ) OVER GET$ ROT SWAP 2DUP >R >R MOVE R> R> ROT PUT$ ;
: WHO      ( -- ) \ who is it? Ends it here, if that is not proved and it was not TLS-OPEN-ANY
  ['] CHECK-CHAIN CATCH DUP 0= VERIFIED? !  ?DUP IF
    DUP REFUSED = LOOSE @ AND 0= IF THROW THEN DROP  ." NOT VERIFIED: " .REASON CR
    0 SENT-AT GET$ LEAF DISSECT THEN
  LEAF CERT !  KEY-ALG @ 0= 2B S" a key of an unknown kind" REFUSE-IF
  KEY$ KEPT KEEP  EXP$ KEPT 200 + KEEP ;          \ as the message goes now
: KIND-OF  ( n -- how ) \ which signatures we take for which key
  KEY-ALG @ 2 = IF 403 = IF 3100 EXIT THEN ELSE  KEY-ALG @ 3 = IF 503 = IF 3180 EXIT THEN ELSE
  KEY-ALG @ 1 = KEY$ 4 + @ 7F > AND IF DUP 804 = IF DROP 2100 EXIT THEN 805 = IF 2180 EXIT THEN ELSE DROP THEN
  THEN THEN -1 2F S" a signature of a kind that we did not offer" REFUSE-IF ;
: VERIFY>  ( -- ) \ they have the certificate's key: they signed all messages so far
  LEAF CERT !  U16 KIND-OF >R
  RECORD 40 FOR 20 >B NEXT S" TLS 1.3, server CertificateVerify" >$ 0 >B SO-FAR 20 >$
  OUT-BUF 5 + OUT> @ 5 - V16 R> SIGNED? 0= 33 S" the server does not have the certificate's key" REFUSE-IF ;
: FINISHED> ( -- )
  IN-KEYS A-SUM PROOF  LEFT# @ DUP TAKES SWAP A-SUM 20 SAME 0=
  33 S" the greeting was changed on its way" REFUSE-IF ;

\ --- the greeting; HELLO is in the buffer ---
: GREET    ( -- )
  SHA256-START SAY-IT
  2 EXPECT ['] HELLO> READ-IT NOTE ?LAST
  ZEROS 20 ZEROS 20 MASTER HKDF-EXTRACT  SHARED RAISE
  MASTER S" c hs traffic" OUT-KEYS DERIVE  MASTER S" s hs traffic" IN-KEYS DERIVE
  IN-KEYS MAKE-KEYS OUT-KEYS MAKE-KEYS  -1 LOCKED< !
  ID$ 4 + @ IF RECORD 1 >B 14 SEND-AS ?SENT THEN  -1 LOCKED> !               \ for old boxes
  0 EXTS !  8 EXPECT ['] FURTHER> READ-IT NOTE
  MESSAGE DUP D = IF DROP ['] REQUEST> READ-IT NOTE -1 MESSAGE ELSE 0 SWAP THEN   ( wanted? kind )
  B = 0= ?TIME ['] CERTS> READ-IT WHO NOTE
  F EXPECT ['] VERIFY> READ-IT NOTE
  14 EXPECT ['] FINISHED> READ-IT NOTE ?LAST
  ZEROS RAISE  MASTER S" c ap traffic" LATER-OUT DERIVE  MASTER S" s ap traffic" IN-KEYS DERIVE
  IN-KEYS MAKE-KEYS
  IF RECORD B >B 0 >B 4 >W 0 >W 0 >W SAY-IT THEN     \ we have none
  RECORD 14 >B 0 >B 20 >W  OUT-KEYS A-SUM PROOF A-SUM 20 >$ SAY-IT
  LATER-OUT OUT-KEYS 20 MOVE OUT-KEYS MAKE-KEYS
  DROP-MSG  SECRETS 100 ERASE  2 PHASE ! ;        \ only the keys in use are left

\ --- the four words, and what they share ---
: SCRUB    ( -- ) \ secrets stay in buffers of crypto.fth and in vector registers: once through all with zeros.
  WIPE-ALL                                        \ first, or what was to be sent would go through them again
  SHA256-START 4 FOR ZEROS 20 SHA256-ADD NEXT A-SUM SHA256-END  PRIVATE ZEROS X25519-BASE
  ZEROS S" x" 0 0 A-KEY 20 HKDF-LABEL  ZEROS IN-KEYS 34 + GCM-KEY
  IN-KEYS 34 + ZEROS ZEROS 5 OUT-BUF 28 GCM-SEAL  WIPE-ALL ;
: END-IT   ( alert tell? -- ) \ first it is closed, then wiped: another Ctrl-C in between leaves no open one without
  IF ['] TELL CATCH IF DROP THEN ELSE DROP THEN                          \ keys, and the next TLS-CLOSE goes on
  PHASE @ 0= OURS? OR  4 PHASE !  IF TCP-HANG-UP THEN  SCRUB 0 PHASE ! ;   \ 0: it broke while we dialled
: BREAK-OFF ( -- ) ALERT# @ 0 ALERT# !  DUP OURS? AND END-IT ;
: GUARDED  ( xt -- ok? ) \ xt neither takes nor gives. Not for us: Ctrl-C and errors go on from here
  0 ALERT# !  CATCH ?DUP 0= IF -1 EXIT THEN  BREAK-OFF  DUP REFUSED = 0= IF THROW THEN DROP 0 ;
: TLS-CLOSE ( -- )
  PHASE @ IF 0 PHASE @ 2 4 WITHIN OURS? AND END-IT THEN ;
VARIABLE TLS-PORT
: START    ( -- )
  HOST$ GET$ GOOD-NAME? 0= 0 S" not a name of a server" REFUSE-IF
  PRIVATE 20 RANDOM OUR-RANDOM 40 RANDOM AND 0= 0 S" no good random numbers" REFUSE-IF
  OUR-RANDOM 20 + 20 ID$ PUT$
  HOST$ GET$ TLS-PORT @ TCP-DIAL 0= 0 S" no connection" REFUSE-IF
  TCP-OURS @ ON-TCP !  1 PHASE !  HELLO GREET ;
: OPENING  ( host u port loose? -- ok? )
  TLS-CLOSE  LOOSE ! TLS-PORT ! HOST$ PUT$
  0 HS# ! 0 MSG# ! 0 DATA# ! 0 THEIRS ! 0 ANSWERED !
  ['] START GUARDED ;
: BY-HAND  ( -- ) GET-LIMIT @ LIMIT ;
: TLS-OPEN ( host u port -- ok? ) BY-HAND 0 OPENING ;
: TLS-OPEN-ANY ( host u port -- ok? ) BY-HAND -1 OPENING ;
CREATE TO-SEND 8 ALLOT
: SENDING  ( -- )
  TO-SEND GET$ BEGIN DUP WHILE
    2DUP 4E0 MIN DUP >R RECORD OUT> @ OUT-BUF + SWAP MOVE R@ OUT> +! 17 SEND-AS ?SENT
    R@ - SWAP R> + SWAP REPEAT 2DROP ;
: SENT?    ( a u xt -- ok? ) ROT ROT TO-SEND PUT$  PHASE @ 2 = OURS? AND IF GUARDED ELSE DROP 0 THEN ;
: ?PROVED  ( -- ) VERIFIED? @ 0= 0 S" not verified, so nothing is sent" REFUSE-IF SENDING ;
: ?FIRST   ( -- ) VERIFIED? @ 0= ANSWERED @ AND 0 S" a second question, and it is not verified" REFUSE-IF SENDING ;
: TLS-SEND ( a u -- ok? ) ['] ?PROVED SENT? ;
: TLS-ASK-ANY ( a u -- ok? ) ['] ?FIRST SENT? ;
: NEW-KEYS ( -- ) \ and they may ask for the same from us
  ?LAST  U8 DUP 1 > ?BAD  IN-KEYS NEXT-KEYS
  IF RECORD 18 >B 0 >B 1 >W 0 >B 16 SEND-AS ?SENT OUT-KEYS NEXT-KEYS THEN ;
: AFTERWARDS ( -- ) \ messages after the greeting: new keys; 4 is a ticket, which we do not use
  ADD-TO BEGIN READY? WHILE
    IN-BUF C@ DUP 18 = IF DROP ['] NEW-KEYS READ-IT ELSE 4 = 0= ?TIME THEN  DROP-MSG REPEAT ;
: FETCHING ( -- ) BEGIN DATA# @ 0= PHASE @ 2 = AND WHILE RECORD> 16 = IF AFTERWARDS THEN REPEAT ;
: TLS-TAKE ( a u -- n )
  OURS? 0= IF 2DROP -1 EXIT THEN  PHASE @ 2 = IF ['] FETCHING GUARDED DROP THEN  PHASE @ 2 4 WITHIN 0= IF 2DROP -1 EXIT THEN
  DATA# @ MIN DUP ANSWERED +!  >R  DATA> @ SWAP R@ MOVE  R@ DATA> +!  R@ NEGATE DATA# +!  R> ;
: TLS-GET  ( a u -- n ) BY-HAND TLS-TAKE ;
: ?SAYS    ( ok? -- ok? ) DUP 0= IF REASON @ REASON# @ COMPLAIN THEN ;      \ http.fth's WHY says it
: TLS-DIAL ( host u port -- ok? ) 0 OPENING ?SAYS ;
: TLS-DIAL-ANY ( host u port -- ok? ) -1 OPENING ?SAYS ;
: TLS-IDLE? ( -- f ) OURS? PHASE @ 2 = AND VERIFIED? @ AND  DATA# @ HS# @ OR 0= AND  TCP-IDLE? AND ;
CREATE SECURE ' TLS-DIAL , ' TLS-SEND , ' TLS-TAKE , ' TLS-CLOSE , ' TLS-IDLE? ,
              ' TLS-DIAL-ANY , ' TLS-ASK-ANY , ' TLS-TAKE , ' TLS-CLOSE , ' TLS-IDLE? ,   SECURE TLS !
