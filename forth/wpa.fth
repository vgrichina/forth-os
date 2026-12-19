\ wpa.fth: the secrets of WPA2 with a password: SHA1, HMAC, PBKDF2, AES-128 and the
\ unwrapping of keys. No hardware needed. NATIVE-ON first makes it quick enough.
HEX

: 2SWAP  ( a b c d -- c d a b ) ROT >R ROT R> ;
: BE@    ( a -- n ) 0 SWAP 4 FOR COUNT ROT 8 LSHIFT OR SWAP NEXT DROP ;  \ first byte highest
: BE!    ( n a -- ) 3 + 4 FOR 2DUP C! 1- SWAP 8 RSHIFT SWAP NEXT 2DROP ;
: BYTES> ( from to n -- ) FOR OVER C@ OVER C! 1+ SWAP 1+ SWAP NEXT 2DROP ;
: BLANK   ( a n -- ) FOR 0 OVER C! 1+ NEXT DROP ;
: ROTL   ( n by -- n ) 2DUP LSHIFT ROT ROT 20 SWAP - RSHIFT OR ;

\ --- SHA1: 14 bytes out of any text ---
CREATE SHA 14 ALLOT                     \ the five numbers so far
CREATE SHA-W 140 ALLOT                  \ the block at hand, made longer
VARIABLE SA  VARIABLE SB  VARIABLE SC  VARIABLE SD  VARIABLE SE
: SHA-START ( -- )
  67452301 SHA !  EFCDAB89 SHA 4 + !  98BADCFE SHA 8 + !  10325476 SHA C + !  C3D2E1F0 SHA 10 + ! ;
: SHA-STEP  ( w f k -- w' )             \ w: where its number is
  + OVER @ + SE @ + SA @ 5 ROTL +
  SD @ SE !  SC @ SD !  SB @ 1E ROTL SC !  SA @ SB !  SA !  4 + ;
: SHA-BLOCK ( a -- )
  SHA-W 10 FOR OVER BE@ OVER ! 4 + SWAP 4 + SWAP NEXT NIP
  40 FOR DUP C - @ OVER 20 - @ XOR OVER 38 - @ XOR OVER 40 - @ XOR 1 ROTL OVER ! 4 + NEXT DROP
  SHA @ SA !  SHA 4 + @ SB !  SHA 8 + @ SC !  SHA C + @ SD !  SHA 10 + @ SE !
  SHA-W
  14 FOR SC @ SD @ XOR SB @ AND SD @ XOR                  5A827999 SHA-STEP NEXT
  14 FOR SB @ SC @ XOR SD @ XOR                           6ED9EBA1 SHA-STEP NEXT
  14 FOR SB @ SC @ AND SB @ SC @ OR SD @ AND OR           8F1BBCDC SHA-STEP NEXT
  14 FOR SB @ SC @ XOR SD @ XOR                           CA62C1D6 SHA-STEP NEXT  DROP
  SA @ SHA +!  SB @ SHA 4 + +!  SC @ SHA 8 + +!  SD @ SHA C + +!  SE @ SHA 10 + +! ;
CREATE SHA-PART 40 ALLOT   VARIABLE SHA#  \ what does not fill a block yet; all bytes so far
: SHA-BYTE  ( c -- )
  SHA# @ 3F AND SHA-PART + C!  1 SHA# +!  SHA# @ 3F AND 0= IF SHA-PART SHA-BLOCK THEN ;
: SHA-BYTES ( a n -- ) FOR COUNT SHA-BYTE NEXT DROP ;
: SHA[      ( -- ) 0 SHA# ! SHA-START ;
: SHA>      ( to -- ) 5 FOR SHA 14 + R@ 4 * - @ OVER BE! 4 + NEXT DROP ;
: ]SHA      ( to -- )
  SHA# @ 3 LSHIFT >R  80 SHA-BYTE  BEGIN SHA# @ 3F AND 38 = 0= WHILE 0 SHA-BYTE REPEAT
  R> SHA-PART 3C + BE!  0 SHA-PART 38 + BE!  SHA-PART SHA-BLOCK  SHA> ;

\ --- HMAC: a sum that only who has the key can make ---
CREATE HMAC-KEY 40 ALLOT   CREATE HMAC-SUM 14 ALLOT
: PAD-BLOCK ( x -- ) 40 FOR DUP HMAC-KEY 40 + R@ - C@ XOR SHA-BYTE NEXT DROP ;
: HMAC[     ( key n -- ) HMAC-KEY 40 BLANK HMAC-KEY SWAP BYTES>  SHA[ 36 PAD-BLOCK ;
: ]HMAC     ( to -- )
  HMAC-SUM ]SHA  SHA[ 5C PAD-BLOCK HMAC-SUM 14 SHA-BYTES ]SHA ;

\ --- PBKDF2: 1000 sums, one over the other, so that guessing takes long ---
\ The first block of each sum is always the same: it needs to be done only once.
CREATE SHA-IN 14 ALLOT   CREATE SHA-OUT 14 ALLOT
CREATE KDF-BLOCK 40 ALLOT               \ the last sum, as the second block of the next
CREATE KDF-SUM 14 ALLOT
: CELLS5    ( from to -- ) 5 FOR OVER @ OVER ! 4 + SWAP 4 + SWAP NEXT 2DROP ;
: KDF-HALF  ( state -- ) SHA CELLS5 KDF-BLOCK SHA-BLOCK KDF-BLOCK SHA> ;
: KDF-XOR   ( -- ) 14 FOR KDF-BLOCK R@ 1- + C@ KDF-SUM R@ 1- + DUP >R C@ XOR R> C! NEXT ;
: KDF       ( password n name n times number to -- ) \ to: 14 bytes
  >R >R >R 2SWAP HMAC[ SHA SHA-IN CELLS5  SHA-BYTES
  R> R> SWAP >R 4 FOR DUP R@ 1- 8 * RSHIFT FF AND SHA-BYTE NEXT DROP KDF-SUM ]HMAC
  SHA[ 5C PAD-BLOCK SHA SHA-OUT CELLS5
  KDF-BLOCK 40 BLANK  KDF-SUM KDF-BLOCK 14 BYTES>  80 KDF-BLOCK 14 + C!  2A0 KDF-BLOCK 3C + BE!
  R> 1- FOR SHA-IN KDF-HALF SHA-OUT KDF-HALF KDF-XOR NEXT
  KDF-SUM R> 14 BYTES> ;
CREATE KDF-OUT 28 ALLOT
CREATE PMK 20 ALLOT                     \ the key that password and network name give
VARIABLE PW   VARIABLE PW#
: PMK!      ( password n name n -- )
  2SWAP PW# ! PW !
  2DUP PW @ PW# @ 2SWAP 1000 1 KDF-OUT KDF
  PW @ PW# @ 2SWAP 1000 2 KDF-OUT 14 + KDF  KDF-OUT PMK 20 BYTES> ;

\ --- PRF: more keys out of one ---
VARIABLE PRF-TEXT   VARIABLE PRF-TEXT#   VARIABLE PRF-NAME   VARIABLE PRF-NAME#
: PRF       ( key n name n text n to sums -- ) \ 14 bytes per sum
  SWAP >R >R PRF-TEXT# ! PRF-TEXT ! PRF-NAME# ! PRF-NAME !
  R> R> SWAP 0                          ( key n to sums i )
  BEGIN 2DUP > WHILE
    >R >R >R 2DUP HMAC[  PRF-NAME @ PRF-NAME# @ SHA-BYTES 0 SHA-BYTE
    PRF-TEXT @ PRF-TEXT# @ SHA-BYTES
    R> R> R> DUP SHA-BYTE  ROT DUP ]HMAC 14 + ROT ROT 1+
  REPEAT 2DROP 2DROP DROP ;

\ --- AES-128, only backwards: to unwrap keys. The radio chip does the rest itself ---
CREATE SBOX 100 ALLOT   CREATE UNBOX 100 ALLOT
CREATE AES-KEYS B0 ALLOT   CREATE AES-S 10 ALLOT   CREATE AES-T 10 ALLOT
: X2        ( n -- n ) 2* DUP 100 AND IF 11B XOR THEN ;
: ROT8      ( n -- n ) 2* DUP 8 RSHIFT OR FF AND ;
: BOXES     ( -- ) \ p goes through all numbers but 0 by *3, q is 1/p by /3
  1 1 BEGIN                             ( p q )
    SWAP DUP X2 XOR SWAP  DUP 2* XOR DUP 4 * XOR DUP 10 * XOR FF AND DUP 80 AND IF 9 XOR THEN
    DUP DUP 4 FOR ROT8 SWAP OVER XOR SWAP NEXT DROP 63 XOR   ( p q s )
    >R OVER R@ SWAP SBOX + C!  OVER R> UNBOX + C!
  OVER 1 = UNTIL 2DROP  63 SBOX C!  0 UNBOX 63 + C! ;
BOXES
: SUB4      ( n -- n ) 0 4 FOR 8 LSHIFT OVER R@ 1- 8 * RSHIFT FF AND SBOX + C@ OR NEXT NIP ;
: AES-KEY   ( key -- )
  AES-KEYS 4 FOR OVER BE@ OVER ! 4 + SWAP 4 + SWAP NEXT NIP  1 SWAP     ( round a )
  A FOR
    DUP 4 - @ 8 ROTL SUB4 OVER 10 - @ XOR ROT DUP 18 LSHIFT SWAP X2 >R XOR OVER ! 4 +
    3 FOR DUP 4 - @ OVER 10 - @ XOR OVER ! 4 + NEXT
  R> SWAP NEXT 2DROP ;
: ADD-KEY   ( round -- ) \ to S
  10 * AES-KEYS + AES-S 4 FOR OVER @ OVER BE@ XOR OVER BE! 4 + SWAP 4 + SWAP NEXT 2DROP ;
: UNSHIFT   ( -- ) \ rows back by 0 1 2 3, and the box
  10 FOR AES-S R@ 1- + C@ UNBOX + C@  R@ 1- DUP 3 AND 4 * + F AND AES-T + C! NEXT
  AES-T AES-S 10 BYTES> ;
: CXOR      ( n a -- ) DUP >R C@ XOR R> C! ;
VARIABLE MIX-SUM   VARIABLE MIX-FIRST
: PAIR      ( a -- n ) DUP C@ SWAP 2 + C@ XOR ;
: MIX1      ( a next -- ) OVER C@ XOR X2 MIX-SUM @ XOR SWAP CXOR ;
: UNMIX     ( a -- ) \ a column: a step after which the forward way goes backwards, then that
  DUP PAIR X2 X2 2DUP SWAP CXOR OVER 2 + CXOR
  DUP 1+ PAIR X2 X2 2DUP SWAP 1+ CXOR OVER 3 + CXOR
  DUP PAIR OVER 1+ PAIR XOR MIX-SUM !  DUP C@ MIX-FIRST !
  3 FOR DUP DUP 1+ C@ MIX1 1+ NEXT MIX-FIRST @ MIX1 ;
: UNAES     ( -- ) \ what is in S
  A ADD-KEY  9 FOR UNSHIFT R@ ADD-KEY 4 FOR AES-S R@ 1- 4 * + UNMIX NEXT NEXT
  UNSHIFT 0 ADD-KEY ;
VARIABLE WRAP-TO   VARIABLE WRAP#       \ where to, how many times 8 bytes
: UNWRAP    ( key from n to -- ok? ) \ n bytes wrapped, gives 8 fewer; RFC 3394
  WRAP-TO ! 8 / 1- WRAP# !  SWAP AES-KEY
  DUP AES-S 8 BYTES>  8 + WRAP-TO @ WRAP# @ 8 * BYTES>
  6 FOR WRAP# @ FOR
    R> R@ SWAP >R 1- WRAP# @ * R@ + AES-S 7 + CXOR        ( a counter )
    R@ 1- 8 * WRAP-TO @ + DUP AES-S 8 + 8 BYTES> UNAES  AES-S 8 + SWAP 8 BYTES>
  NEXT NEXT
  AES-S BE@ A6A6A6A6 = AES-S 4 + BE@ A6A6A6A6 = AND ;
