\ time.fth: asks the net for the time: SNTP version 4, RFC 4330. Needs clock.fth, net.fth and the noise of wlan.fth.
\   NET-TIME ( -- ok? )   tells how it went. Three servers are asked, once each, and two must agree within
\                         2 seconds; else two others get a try. The nearest of those that agree counts
\ Nothing in a question is about us: all is 0 but a random number, which must come back.
HEX
: SERVER   ( i -- name n )
  DUP 0= IF DROP S" time.cloudflare.com" EXIT THEN  DUP 1 = IF DROP S" time.google.com" EXIT THEN
  DUP 2 = IF DROP S" pool.ntp.org" EXIT THEN  3 = IF S" time.apple.com" ELSE S" time.nist.gov" THEN ;
CREATE SAMPLES 50 ALLOT                           \ each: ms and s when our counter was 0, delay in ms, good?
: SAMPLE   ( i -- a ) 4 LSHIFT SAMPLES + ;
: PAIR     ( a -- ms s ) DUP @ SWAP 4 + @ ;
VARIABLE UNWANTED   0 UNWANTED !                  \ a bit for each server that told us to go away
CREATE QUESTION 8 ALLOT                           \ the random number
CREATE ASKED-AT 8 ALLOT                           \ and when it left
: ANSWER@  ( offset -- n ) UDP-IN-BUF + BE@ ;
: OURS?    ( -- f ) \ others are thrown away, and we go on listening
  UDP# @ 0= IF 0 EXIT THEN  UDP# @ 2F >  18 ANSWER@ QUESTION @ = AND  1C ANSWER@ QUESTION 4 + @ = AND
  DUP 0= IF 0 UDP# ! THEN ;
: TIME@    ( offset -- ms s ) \ theirs: seconds since 1900, which start over in 2036, and parts of 2^32
  DUP 4 + ANSWER@ 3E8 UM* NIP SWAP ANSWER@ 83AA7E80 - ;
: ASK-TIME ( ip -- answered? )
  SNONCE!  SNONCE QUESTION 8 BYTES>  SNONCE 8 + @ 3FFF AND C000 + UDP-PORT !
  7B UDP[ 23000000 T4, 9 FOR 0 T4, NEXT  QUESTION @ T4, QUESTION 4 + @ T4,
  SINCE-ON ASKED-AT 4 + ! ASKED-AT !  ]UDP  ['] OURS? 7D0 SOON? ;
: FAULT    ( i -- a u | 0 0 ) \ what is wrong with the answer
  UDP-IN-BUF C@ 7 AND 4 = 0= IF DROP S" sends something strange" EXIT THEN
  UDP-IN-BUF 1+ C@ DUP 0= IF DROP 1 SWAP LSHIFT UNWANTED @ OR UNWANTED ! S" wants no more questions" EXIT THEN  NIP
  F >  UDP-IN-BUF C@ BF > OR  28 ANSWER@ 0= OR IF S" does not know the time" EXIT THEN
  28 TIME@ NIP BUILT U< IF S" is in the past" EXIT THEN  0 0 ;
: MS-OF    ( ms s -- ms ) DUP ABS 3E8 > IF NIP ELSE 3E8 * + THEN ;     \ if it is too long, a wrong one will do
: KEEP-IT  ( i -- delay ) \ the way back took half of the time that the server did not
  >R SINCE-ON 2DUP ASKED-AT PAIR T- MS-OF  28 TIME@ 20 TIME@ T- MS-OF - 0 MAX     ( now delay )
  DUP R@ SAMPLE 8 + !  DUP >R  1 RSHIFT 3E8 U/MOD 28 TIME@ T+  2SWAP T-           ( ms s ; i delay )
  R> R> SWAP >R SAMPLE DUP >R 4 + ! R@ !  -1 R> C + !  R> ;
: TRY-ONE  ( i -- )
  DUP SERVER 2DUP TYPE SPACE  ROT >R  1 R@ LSHIFT UNWANTED @ AND IF 2DROP R> DROP ." wants no more questions" CR EXIT THEN
  RESOLVE ?DUP 0= IF R> DROP ." is not known here" CR EXIT THEN
  ASK-TIME 0= IF R> DROP ." does not answer" CR EXIT THEN
  R@ FAULT DUP IF TYPE R> DROP ELSE 2DROP R> KEEP-IT BASE @ SWAP DECIMAL ." answers in " 0 U.R ."  ms" BASE ! THEN CR ;
: AGREE?   ( a b -- f ) \ both good, less than 2 s apart
  2DUP = IF 2DROP 0 EXIT THEN  OVER C + @ OVER C + @ AND 0= IF 2DROP 0 EXIT THEN
  >R PAIR R> PAIR T- NIP 2 + 4 U< ;
: FRIENDS  ( a -- n ) 0 5 FOR OVER R@ 1- SAMPLE AGREE? - NEXT NIP ;
: BETTER?  ( a b -- f ) \ has a more friends than b, or as many and is nearer?
  OVER FRIENDS OVER FRIENDS 2DUP = IF 2DROP 8 + @ SWAP 8 + @ > ELSE > NIP NIP THEN ;
: BEST-ONE ( -- a | 0 )
  0 SAMPLE 5 FOR R@ 1- SAMPLE 2DUP SWAP BETTER? IF SWAP THEN DROP NEXT  DUP FRIENDS 0= IF DROP 0 THEN ;
: NET-TIME ( -- ok? )
  OUR-IP @ 0= IF ." not joined to a network" CR 0 EXIT THEN
  SAMPLES 50 BLANK  0 TRY-ONE 1 TRY-ONE 2 TRY-ONE
  BEST-ONE 0= IF ." No two agree. Others: " CR 3 TRY-ONE 4 TRY-ONE THEN
  BEST-ONE ?DUP 0= IF ." No two servers agree: the time stays as it was." CR 0 EXIT THEN
  PAIR SINCE-ON T+ 2 IT-IS  .DATE CR -1 ;
