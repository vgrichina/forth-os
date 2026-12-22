\ x509.fth: who is at the other end? Certificates (RFC 5280, 6125), for tls.fth. Needs crypto.fth.
\ A chain is good if it goes from the server's certificate, over others that the server sent, to
\ a root in our store, and everything on the way holds: signatures, dates, name, what a key is for.
\ NOT checked: whether a certificate was revoked (no OCSP, no lists) and whether it is in the public
\ logs (CT): a stolen key is good for us until its certificate ends. Refused, as we do not do it:
\ servers without a name (1.2.3.4), limits on names, other curves, RSA below 2048 bits.
\   ROOTS! ( a u -- )              the store, made by tools/roots.js; it must stay there
\   DATE!  ( y m d hour min -- )   UTC. Without a date nothing counts as verified
HEX

\ --- refusing: a text for people, an alert for the server. The THROW ends in TLS-OPEN ---
VARIABLE REASON   VARIABLE REASON#   VARIABLE ALERT#   0 REASON# !
7E CONSTANT REFUSED
: REFUSE-IF ( f alert a u -- ) \ if f is true
  >R >R SWAP IF ALERT# ! R> REASON ! R> REASON# ! REFUSED THROW THEN DROP R> R> 2DROP ;
: ?BAD     ( f -- ) 32 S" damaged message or certificate" REFUSE-IF ;

\ --- pieces of bytes: address and length. All reading goes through TAKE, which knows the end ---
: PUT$     ( a u at -- ) DUP >R 4 + ! R> ! ;
: GET$     ( at -- a u ) DUP @ SWAP 4 + @ ;
: DIFFER   ( a b u -- n ) \ 0 if equal; takes the same time wherever they differ
  0 SWAP FOR >R OVER C@ OVER C@ XOR R> OR >R 1+ SWAP 1+ SWAP R> NEXT NIP NIP ;
: SAME     ( a u b v -- f ) ROT OVER = IF DIFFER 0= ELSE 2DROP DROP 0 THEN ;
VARIABLE READ>   VARIABLE LEFT#                     \ the piece being read
: TAKES     ( u -- a ) LEFT# @ OVER U< ?BAD  READ> @ SWAP DUP READ> +! NEGATE LEFT# +! ;
: INSIDE   ( a u xt -- ) \ xt reads that piece, all of it; then we go on where we were
  READ> @ >R LEFT# @ >R  ROT READ> ! SWAP LEFT# !  EXECUTE  LEFT# @ ?BAD  R> LEFT# ! R> READ> ! ;
: U8       ( -- n ) 1 TAKES C@ ;
: U16      ( -- n ) U8 8 LSHIFT U8 OR ;
: U24      ( -- n ) U16 8 LSHIFT U8 OR ;
: V8       ( -- a u ) U8 DUP TAKES SWAP ;          \ a length of 1, 2, 3 bytes and so many bytes
: V16      ( -- a u ) U16 DUP TAKES SWAP ;
: V24      ( -- a u ) U24 DUP TAKES SWAP ;

\ --- DER: kind, length, contents. Only the shortest form of a length is allowed ---
: DER#     ( -- u )
  U8 DUP 80 < IF EXIT THEN  DUP 81 = IF DROP U8 DUP 80 < ?BAD EXIT THEN
  82 = 0= ?BAD  U16 DUP 100 < ?BAD ;
: ANY-ITEM ( -- a u kind ) U8 DUP 1F AND 1F = ?BAD >R DER# DUP TAKES SWAP R> ;
: ITEM     ( kind -- a u ) >R ANY-ITEM R> = 0= ?BAD ;
: ITEM?    ( kind -- f ) LEFT# @ IF READ> @ C@ = ELSE DROP 0 THEN ;    \ is the next one of that kind?
: ELEMENT    ( kind -- a u ) READ> @ SWAP ITEM 2DROP READ> @ OVER - ;      \ with its kind and length
: POSITIVE ( -- a u ) \ a number above 0, without the zero that only says it is not negative
  2 ITEM DUP 0= ?BAD  OVER C@ 7F > ?BAD
  OVER C@ 0= IF STEP DUP 0= ?BAD OVER C@ 80 < ?BAD THEN ;
: TRUTH    ( -- f ) 1 ITEM 1 = 0= ?BAD C@ FF = 0= ?BAD -1 ;          \ false must be left out
: ALL-BITS ( -- a u ) 3 ITEM DUP 2 < ?BAD OVER C@ ?BAD STEP ;

\ --- dates: minutes since 2000, good until the year 10000. Before 2000 is 0 ---
VARIABLE YY   VARIABLE MO   VARIABLE DD
: DAY#     ( -- n ) \ the year begins in March, so that leap days come last
  YY @ MO @ DUP 3 < IF 9 + SWAP 1- SWAP ELSE 3 - THEN                  ( y m )
  99 * 2 + 5 / SWAP  DUP 16D * OVER 4 / + OVER 64 / - SWAP 190 / + +  DD @ + ;
: MONTH#   ( -- days )
  MO @ 2 = IF YY @ DUP 64 MOD IF 4 ELSE 190 THEN MOD IF 1C ELSE 1D THEN EXIT THEN
  MO @ DUP 3 RSHIFT + 1 AND 1E + ;
: MINUTES  ( y m d hour min -- n ) \ no such time: refused
  DUP 3C U< 0= ?BAD  OVER 18 U< 0= ?BAD  SWAP 3C * + >R  DD ! MO ! YY !
  YY @ 2710 U< 0= ?BAD  MO @ 1- C U< 0= ?BAD  DD @ 1- MONTH# U< 0= ?BAD
  DAY#  7D0 YY ! 1 MO ! 1 DD !  DAY# -  DUP 0< IF DROP R> DROP 0 ELSE 5A0 * R> + THEN ;
: D2       ( -- n ) 2 TAKES COUNT 30 - DUP 9 SWAP U< ?BAD A * SWAP C@ 30 - DUP 9 SWAP U< ?BAD + ;
: TIME-END ( year -- minutes ) D2 D2 D2 D2 MINUTES  D2 3C U< 0= ?BAD  U8 5A = 0= ?BAD ;
: UTC-TIME ( -- minutes ) D2 DUP 32 < IF 64 + THEN 76C + TIME-END ;   \ 50 is 1950, 49 is 2049
: GEN-TIME ( -- minutes ) D2 64 * D2 + TIME-END ;
: TIME     ( -- minutes ) 17 ITEM? IF 17 ITEM ['] UTC-TIME ELSE 18 ITEM ['] GEN-TIME THEN INSIDE ;

\ The phone starts without a date, so somebody has to tell. From then on it counts by itself
\ On ARM with the CPU's counter, which does not wrap; on a PC with the clock on its battery (ports 70 and 71,
\ digits in BCD), of which only the difference counts. Read twice, as it may tick in between
: CLOCK-WORDS ( -- ) \ mrs x0,cntvct_el0; mrs x1,cntfrq_el0; udiv x22,x0,x1
  ARCH @ 2 = IF S" CODE UPTIME B81FCEF6 D53BE040 D53BE001 9AC10816 ;" EVALUATE EXIT THEN
  S" : CMOS ( r -- n ) 70 PC! 71 PC@ DUP 4 RSHIFT A * SWAP F AND + ;" EVALUATE
  S" : RTC ( -- s ) 9 CMOS 7D0 + 8 CMOS 7 CMOS 4 CMOS 2 CMOS MINUTES 3C * 0 CMOS + ;" EVALUATE
  S" : UPTIME RTC BEGIN RTC SWAP OVER = 0= WHILE REPEAT ;" EVALUATE ;
CLOCK-WORDS                                       \ UPTIME ( -- seconds ) since whenever
VARIABLE DATED   VARIABLE DATED-AT   0 DATED !
: DATE!    ( y m d hour min -- )
  ['] MINUTES CATCH IF 2DROP 2DROP DROP 0 ." no such time" CR THEN  DATED ! UPTIME DATED-AT ! ;
: TODAY    ( -- minutes | 0 ) DATED @ DUP IF UPTIME DATED-AT @ - 3C U/MOD NIP + THEN ;

\ --- fixed byte strings, with their length before them ---
: HEX,     ( "hex ;" -- )
  HERE 0 C,  BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE
    BEGIN DUP WHILE OVER 2 NUMBER DROP C, STEP STEP REPEAT 2DROP REPEAT 2DROP
  HERE OVER - 1- SWAP C! ;
: ALG,     ( kind "hex ;" -- ) HEX, DUP 8 RSHIFT C, C, ;
\ How it is signed: family * 1000 + bits of the hash. 1 RSA PKCS#1, 2 RSA PSS
\ (its hash, the same for the mask, and as much salt), 3 ECDSA
CREATE ALGS
1100 ALG, 06092A864886F70D01010B 0500 ;
1180 ALG, 06092A864886F70D01010C 0500 ;
1200 ALG, 06092A864886F70D01010D 0500 ;
3100 ALG, 06082A8648CE3D040302 ;
3180 ALG, 06082A8648CE3D040303 ;
2100 ALG, 06092A864886F70D01010A 3034 A00F300D06096086480165030402010500
  A11C301A06092A864886F70D010108300D06096086480165030402010500 A203020120 ;
2180 ALG, 06092A864886F70D01010A 3034 A00F300D06096086480165030402020500
  A11C301A06092A864886F70D010108300D06096086480165030402020500 A203020130 ;
0 C,
\ What kind of key: 1 RSA, 2 P-256, 3 P-384
CREATE KEY-ALGS
1 ALG, 06092A864886F70D010101 0500 ;
2 ALG, 06072A8648CE3D0201 06082A8648CE3D030107 ;
3 ALG, 06072A8648CE3D0201 06052B81040022 ;
0 C,
: LOOK-UP  ( a u table -- kind | 0 )
  BEGIN DUP C@ WHILE
    >R 2DUP R@ COUNT SAME IF 2DROP R> COUNT + COUNT 8 LSHIFT SWAP C@ OR EXIT THEN
    R> COUNT + 2 + REPEAT DROP 2DROP 0 ;
CREATE V3          HEX, 020102 ;
CREATE FOR-SERVERS HEX, 2B06010505070301 ;
CREATE FOR-ALL     HEX, 551D2500 ;

\ --- one certificate, taken apart; what ends in $ is a piece of the message ---
VARIABLE CERT
: ^^       ( n -- a ) CERT @ + ;
: BODY$    0 ^^ ;                                 \ what is signed
: SIGN$    8 ^^ ;                                 \ the signature
: ISSUER$  10 ^^ ;   : SUBJECT$ 18 ^^ ;           \ names, just as they are written
: KEY$     20 ^^ ;   : EXP$     28 ^^ ;           \ RSA: modulus and exponent; or a point
: NAMES$   30 ^^ ;                                \ of servers
: SIGN-ALG 38 ^^ ;   : KEY-ALG  3C ^^ ;           \ 0: one that we do not know
: FROM-T    40 ^^ ;   : UNTIL-T  44 ^^ ;
: CA?      48 ^^ ;   : PATH#    4C ^^ ;           \ how many CAs may come below it
: USAGE    50 ^^ ;                                \ 80 signs a handshake, 4 certificates; FF: not said
: PURPOSE  54 ^^ ;                                \ 0 not said, 1 not for servers, 2 for servers
: STRANGE      58 ^^ ;                                \ it wants something that we do not understand
: EXT-SEEN 5C ^^ ;   60 CONSTANT /CERT
: NEW-CERT    ( cert -- ) DUP CERT ! /CERT ERASE  FF PATH# ! FF USAGE ! ;

: BASICS   ( -- ) \ 2.5.29.19
  1 ITEM? IF TRUTH CA? ! THEN
  2 ITEM? IF CA? @ 0= ?BAD  2 ITEM 1 = 0= ?BAD C@ DUP 7F > ?BAD PATH# ! THEN ;
: BASIC    ( -- ) 30 ITEM ['] BASICS INSIDE ;
: USAGES   ( -- ) \ .15: how many bits of the last byte are unused, which must be 0, and 1 or 2 bytes
  3 ITEM DUP 2 4 WITHIN 0= ?BAD  OVER + 1- C@ OVER C@ DUP 7 > ?BAD
  1 SWAP LSHIFT 1- AND ?BAD  1+ C@ USAGE ! ;
: PURPOSES ( -- ) 1 PURPOSE !  BEGIN
    6 ITEM 2DUP FOR-SERVERS COUNT SAME >R FOR-ALL COUNT SAME R> OR IF 2 PURPOSE ! THEN LEFT# @ 0= UNTIL ;
: FOR-WHAT ( -- ) 30 ITEM ['] PURPOSES INSIDE ;   \ .37
: ALSO     ( -- ) 30 ITEM NAMES$ PUT$ ;           \ .17
CREATE EXT$ 8 ALLOT
: ONE-EXT  ( id xt -- ) \ each at most once
  1 ROT 1F AND LSHIFT DUP EXT-SEEN @ AND ?BAD EXT-SEEN +!  EXT$ GET$ ROT INSIDE ;
: EXTENSION ( -- )
  6 ITEM 3 = IF DUP C@ 55 = OVER 1+ C@ 1D = AND ELSE 0 THEN IF 2 + C@ ELSE DROP 0 THEN  ( id )
  1 ITEM? IF TRUTH ELSE 0 THEN  4 ITEM EXT$ PUT$  SWAP                                     ( critical? id )
  DUP 13 = IF ['] BASIC ONE-EXT DROP EXIT THEN   DUP F  = IF ['] USAGES ONE-EXT DROP EXIT THEN
  DUP 11 = IF ['] ALSO ONE-EXT DROP EXIT THEN    DUP 25 = IF ['] FOR-WHAT ONE-EXT DROP EXIT THEN
  1E = OR IF 1 STRANGE ! THEN ;                       \ unknown and critical, or limits on names
: EXT-LIST ( -- ) BEGIN 30 ITEM ['] EXTENSION INSIDE LEFT# @ 0= UNTIL ;
: EXTENSIONS ( -- ) 30 ITEM ['] EXT-LIST INSIDE ;
: DATES    ( -- ) TIME FROM-T ! TIME UNTIL-T ! ;
: RSA-PARTS ( -- ) POSITIVE KEY$ PUT$ POSITIVE EXP$ PUT$
  KEY$ 4 + @ 200 > EXP$ 4 + @ 4 > OR IF 0 KEY-ALG ! THEN ;
: RSA-KEY  ( -- ) 30 ITEM ['] RSA-PARTS INSIDE ;
: KEY-INFO ( -- )
  30 ITEM KEY-ALGS LOOK-UP KEY-ALG !  ALL-BITS
  KEY-ALG @ 1 = IF ['] RSA-KEY INSIDE EXIT THEN
  KEY-ALG @ IF 2DUP KEY-ALG @ 2 = IF 41 ELSE 61 THEN = SWAP C@ 4 = AND 0= ?BAD THEN  KEY$ PUT$ ;
CREATE ALG$ 8 ALLOT
: FIELDS   ( -- )
  A0 ITEM? IF A0 ITEM V3 COUNT SAME ELSE 0 THEN 0= STRANGE !  2 ITEM NIP 0= ?BAD    \ version, number
  30 ITEM ALG$ GET$ SAME 0= ?BAD                  \ must be what is also outside of the signed part
  30 ELEMENT ISSUER$ PUT$  30 ITEM ['] DATES INSIDE  30 ELEMENT SUBJECT$ PUT$  30 ITEM ['] KEY-INFO INSIDE
  81 ITEM? IF 81 ITEM 2DROP THEN  82 ITEM? IF 82 ITEM 2DROP THEN
  A3 ITEM? IF A3 ITEM ['] EXTENSIONS INSIDE THEN ;
: SIGNED   ( -- ) 30 ITEM ['] FIELDS INSIDE ;
: THREE    ( -- )
  30 ELEMENT BODY$ PUT$  30 ITEM 2DUP ALG$ PUT$ ALGS LOOK-UP SIGN-ALG !  ALL-BITS SIGN$ PUT$
  BODY$ GET$ ['] SIGNED INSIDE ;
: CERTIFICATE ( -- ) 30 ITEM ['] THREE INSIDE ;
: DISSECT  ( a u cert -- ) NEW-CERT ['] CERTIFICATE INSIDE ;

\ --- signatures ---
CREATE HASHED 40 ALLOT   CREATE R-AND-S 60 ALLOT
CREATE SIGNATURE$ 8 ALLOT   VARIABLE HOW          \ the signature at hand, and its kind
: STRONG?  ( -- f ) \ RSA from 2048 bits on
  KEY-ALG @ DUP 1 = IF DROP KEY$ GET$ 100 < 0= SWAP C@ 7F > AND
    EXP$ GET$ + 1- C@ 1 AND AND  EXP$ GET$ 1 = SWAP C@ 1 = AND 0= AND THEN ;
: RSA-ARGS ( -- modulus u exponent u sig u hash u bits )
  KEY$ GET$ EXP$ GET$ SIGNATURE$ GET$ HASHED HOW @ FFF AND DUP 3 RSHIFT SWAP ;
: SIGNED?  ( text u sig u kind -- f ) \ by the key in CERT
  HOW ! SIGNATURE$ PUT$
  HASHED HOW @ FFF AND DUP 100 = IF DROP SHA256 ELSE 180 = IF SHA384 ELSE SHA512 THEN THEN
  HOW @ C RSHIFT
  DUP 3 = IF DROP  KEY-ALG @ 2 4 WITHIN 0= IF 0 EXIT THEN  KEY-ALG @ 10 * >R          \ 20 or 30 bytes
    SIGNATURE$ GET$ R-AND-S R@ DER>RS 0= IF R> DROP 0 EXIT THEN
    KEY$ @ HASHED HOW @ FFF AND 3 RSHIFT R-AND-S DUP R> +  KEY-ALG @ 2 = IF P256-VERIFY ELSE P384-VERIFY THEN EXIT THEN
  KEY-ALG @ 1 = 0=  SIGNATURE$ 4 + @ KEY$ 4 + @ = 0= OR IF DROP 0 EXIT THEN
  DUP 1 = IF DROP RSA-ARGS RSA-PKCS1? EXIT THEN  2 = IF RSA-ARGS RSA-PSS? ELSE 0 THEN ;

\ --- the store: for each root 2 bytes of length, then: until when 4, kind of key 1, CAs below
\ it 1 (FF: any number), then each after a length of 1 byte: name, exponent; the rest is the key ---
CREATE ROOTS$ 0 , 0 ,
: ROOTS!   ( a u -- ) ROOTS$ PUT$ ;
: A-ROOT     ( -- ) \ into THIS, as if it were a certificate
  U16 10 LSHIFT U16 OR UNTIL-T !  U8 KEY-ALG !  U8 PATH# !  -1 CA? !
  V8 SUBJECT$ PUT$  V8 EXP$ PUT$  LEFT# @ DUP TAKES SWAP KEY$ PUT$ ;

\ --- the chain ---
A CONSTANT MAX-SENT                              \ more certificates are refused
CREATE SENT MAX-SENT 8 * ALLOT   VARIABLE SENT#      \ as the server sent them, its own first
: SENT-AT     ( i -- at ) 8 * SENT + ;
CREATE LEAF /CERT ALLOT   CREATE CERT-A /CERT ALLOT   CREATE CERT-B /CERT ALLOT
VARIABLE BELOW                                    \ the one for which we need an issuer
VARIABLE SPARE   VARIABLE IN-CHAIN   VARIABLE CAS#    \ which links are in the chain; CAs in it
VARIABLE DATELESS                                 \ could not look at a date
: IN-TIME  ( -- )
  TODAY DUP 0= IF DROP -1 DATELESS ! EXIT THEN
  DUP FROM-T @ U< 2D S" a certificate is not valid yet" REFUSE-IF
  UNTIL-T @ SWAP U< 2D S" a certificate has expired" REFUSE-IF ;
: FIT?     ( -- ) \ for both, the server's and the CAs'
  STRANGE @ 2B S" a certificate has limits that we do not understand" REFUSE-IF
  STRONG? 0= 2B S" a key is too short, or of an unknown kind" REFUSE-IF
  PURPOSE @ 1 = 2A S" a certificate is not for servers" REFUSE-IF  IN-TIME ;
: VOUCHES  ( -- ) \ may CERT be the issuer of the one BELOW, and is it?
  CA? @ 0= 2A S" the issuer is no CA" REFUSE-IF
  USAGE @ 4 AND 0= 2A S" the issuer's key is not for certificates" REFUSE-IF
  PATH# @ CAS# @ < 2A S" too many CAs below one" REFUSE-IF  FIT?
  BELOW @ 38 + @ 0= 2B S" signed in a way that we do not know" REFUSE-IF
  BELOW @ DUP GET$ ROT DUP 8 + GET$ ROT 38 + @ SIGNED? 0= 2A S" a wrong signature in the chain" REFUSE-IF ;
: ISSUER?  ( -- f ) \ name first, then all the rest. If that fails the reason stays in REASON
  SUBJECT$ GET$ BELOW @ 10 + GET$ SAME 0= IF 0 EXIT THEN
  READ> @ >R LEFT# @ >R  ['] VOUCHES CATCH  R> LEFT# ! R> READ> !  DUP IF DUP REFUSED = 0= IF THROW THEN THEN 0= ;
: ROOT-LIST ( -- ) \ finds one: LEFT# is 0 earlier
  BEGIN LEFT# @ WHILE PAUSE V16 SPARE @ NEW-CERT ['] A-ROOT INSIDE
    ISSUER? IF -1 IN-CHAIN ! LEFT# @ TAKES DROP THEN REPEAT ;
: ROOTED?  ( -- f ) ROOTS$ GET$ ['] ROOT-LIST INSIDE  IN-CHAIN @ -1 = ;
: UP?      ( -- f ) \ one step up, by a certificate that the server sent
  SENT# @ FOR
    SENT# @ R@ -  1 OVER LSHIFT IN-CHAIN @ AND IF DROP ELSE
      DUP SENT-AT GET$ SPARE @ DISSECT  ISSUER? IF
        1 SWAP LSHIFT IN-CHAIN +!  1 CAS# +!
        SPARE @ BELOW @ LEAF = IF CERT-B ELSE BELOW @ THEN SPARE ! BELOW !  R> DROP -1 EXIT THEN
      DROP THEN
  NEXT 0 ;

\ --- names ---
CREATE HOST$ 8 ALLOT   VARIABLE NAMED   VARIABLE DOT?   VARIABLE LETTER?
: GOOD-NAME? ( a u -- f ) \ letters, digits, - and single dots; a letter in the last part
  DUP 1 FE WITHIN 0= IF 2DROP 0 EXIT THEN  -1 DOT? ! 0 LETTER? !
  FOR COUNT UPC DUP 2E = IF DROP DOT? @ IF R> 2DROP 0 EXIT THEN -1 DOT? ! 0 LETTER? ! ELSE
    0 DOT? !  DUP 41 5B WITHIN IF DROP -1 LETTER? ! ELSE
    DUP 2D = SWAP 30 3A WITHIN OR 0= IF R> 2DROP 0 EXIT THEN THEN THEN
  NEXT DROP DOT? @ 0= LETTER? @ AND ;
: ALIKE    ( a u b v -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;  \ capitals do not matter
: FROM-DOT ( a u -- a u ) BEGIN DUP WHILE OVER C@ 2E = IF EXIT THEN STEP REPEAT ;
: OURS?    ( a u -- f ) \ *.b.c is any one part before .b.c; no * elsewhere, nor for all of .c
  DUP 5 < 0= IF OVER C@ 2A = IF
    STEP 2DUP STEP FROM-DOT NIP 0= IF 2DROP 0 EXIT THEN  HOST$ GET$ FROM-DOT ALIKE EXIT THEN THEN
  HOST$ GET$ ALIKE ;
: NAME-LIST ( -- ) BEGIN LEFT# @ WHILE ANY-ITEM 82 = IF OURS? IF -1 NAMED ! THEN ELSE 2DROP THEN REPEAT ;

: CHECK-CHAIN ( -- ) \ SENT and HOST$; refuses, or the key in LEAF is that of HOST$
  0 DATELESS !  0 CAS# !  1 IN-CHAIN !  LEAF BELOW !  CERT-A SPARE !  0 SENT-AT GET$ LEAF DISSECT
  0 NAMED !  NAMES$ GET$ ['] NAME-LIST INSIDE
  NAMED @ 0= 2A S" the certificate is for another name" REFUSE-IF
  USAGE @ 80 AND 0= 2A S" the certificate is not for signing" REFUSE-IF  FIT?  0 REASON# !
  BEGIN ROOTED? 0= WHILE UP? 0= IF
    REASON# @ 0= 30 S" signed by nobody whom we trust" REFUSE-IF  -1 ALERT# @ REASON @ REASON# @ REFUSE-IF THEN REPEAT
  DATELESS @ 2D S" the date is not known, see DATE!" REFUSE-IF ;
