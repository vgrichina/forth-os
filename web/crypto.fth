\ crypto.fth: what TLS 1.3 needs: SHA-2, HMAC, HKDF, X25519, AES-128-GCM, CBC-ESSIV, and checking signatures of
\ RSA, P-256 and P-384. Plain Forth for any CPU; NATIVE-ON first. crypto64.fth then puts machine code in
\ place of the slow parts. a u is bytes at an address, highest first, as they are sent.
\
\   SHA256-START  SHA256-ADD ( a u -- )  SHA256-COPY ( to -- ) the sum so far  SHA256-END ( to -- )
\   SHA256 SHA384 SHA512 ( a u to -- )   HMAC256 ( key u a u to -- )
\   HKDF-EXTRACT ( salt u key u to -- )  HKDF-LABEL ( secret label u context u to u -- )
\   X25519 ( to secret point -- ok? )    X25519-BASE ( to secret -- )
\   GCM-KEY ( key schedule -- )          GCM-SEAL ( schedule nonce aad u text u -- )
\   GCM-OPEN ( schedule nonce aad u text u -- ok? )     a schedule has GCM-SIZE bytes
\   ESSIV-KEY ( key schedule -- )        16-byte key, ESSIV-SIZE bytes of schedule, WIPE when done
\   ESSIV-ENCRYPT ESSIV-DECRYPT ( schedule sector-lo sector-hi addr -- ) 512 bytes in place, no authentication
\   P256-VERIFY P384-VERIFY ( public hash u r s -- ok? )   DER>RS ( a u to bytes -- ok? )
\   RSA-PKCS1? RSA-PSS? ( modulus u exponent u signature u hash u bits-of-hash -- ok? )
\   RANDOM ( a u -- ok? )
\
\ Secrets: nothing here jumps or picks an address by the bits of a key, a secret or a text, only by lengths
\ and public numbers. That also needs a CPU that multiplies in the same time whatever the numbers, as the
\ Cortex-A53 and A57 do. The VERIFY words know no secrets and do not care. Buffers with secrets are wiped after
\ use; what lay on the stacks is not, and a Ctrl-C in between leaves everything.
\ One thing at a time: the buffers are shared, so no two cores and no TICK may use this together.
HEX

\ --- bytes and cells ---
: NET@   ( a -- n ) @ DUP 8 RSHIFT FF00FF AND SWAP FF00FF AND 8 LSHIFT OR  DUP 10 RSHIFT SWAP 10 LSHIFT OR ;
: NET!   ( n a -- ) SWAP DUP 8 RSHIFT FF00FF AND SWAP FF00FF AND 8 LSHIFT OR
         DUP 10 RSHIFT SWAP 10 LSHIFT OR SWAP ! ;
: WIPE   ( a u -- ) SWAP OVER 2 RSHIFT FOR 0 OVER ! 4 + NEXT  SWAP 3 AND FOR 0 OVER C! 1+ NEXT DROP ;
: BYTES  ( from to u -- )
  DUP >R 2 RSHIFT FOR OVER @ OVER ! 4 + SWAP 4 + SWAP NEXT
  R> 3 AND FOR OVER C@ OVER C! 1+ SWAP 1+ SWAP NEXT 2DROP ;
: EQUAL? ( a b u -- f ) \ looks at all of it
  0 SWAP FOR >R OVER C@ OVER C@ XOR R> OR >R 1+ SWAP 1+ SWAP R> NEXT NIP NIP 0= ;
: XOR!   ( n a -- ) DUP >R @ XOR R> ! ;
: ,S     ( n "numbers" -- ) FOR PARSE-NAME NUMBER DROP , NEXT ;
: IN#    ( "n" -- n ) PARSE-NAME NUMBER DROP ;
: ROR#   ( "n" -- ) IN# COMPILE DUP DUP [COMPILE] LITERAL COMPILE RSHIFT   \ ( n -- n ) rotate right
  COMPILE SWAP 20 SWAP - [COMPILE] LITERAL COMPILE LSHIFT COMPILE OR ; IMMEDIATE

\ --- 64 bits in two cells, the lower one first or deeper ---
: D@     ( a -- d ) DUP @ SWAP 4 + @ ;
: D!     ( d a -- ) SWAP OVER 4 + ! ! ;
: D+     ( d d -- d ) ROT + >R OVER + DUP ROT U< R> SWAP - ;
: DXOR   ( d d -- d ) ROT XOR >R XOR R> ;
: DAND   ( d d -- d ) ROT AND >R AND R> ;
: PARTS  ( n -- ) \ ( lo hi -- hi>>n|lo<<32-n lo>>n|hi<<32-n ), all of it compiled
  >R  COMPILE 2DUP R@ [COMPILE] LITERAL COMPILE RSHIFT COMPILE SWAP 20 R@ - [COMPILE] LITERAL COMPILE LSHIFT
  COMPILE OR COMPILE >R  20 R@ - [COMPILE] LITERAL COMPILE LSHIFT COMPILE SWAP R> [COMPILE] LITERAL
  COMPILE RSHIFT COMPILE OR COMPILE R> ;
: DROR#  ( "n" -- ) IN# DUP 1F > IF COMPILE SWAP 20 - THEN PARTS ; IMMEDIATE

\ --- the SHA-2 sums. Both kinds have the same constants: those of SHA-256 are the upper halves ---
CREATE W256 100 ALLOT   CREATE K256 100 ALLOT
CREATE W512 280 ALLOT   CREATE K512
A0 ,S
  428A2F98 D728AE22  71374491 23EF65CD  B5C0FBCF EC4D3B2F  E9B5DBA5 8189DBBC
  3956C25B F348B538  59F111F1 B605D019  923F82A4 AF194F9B  AB1C5ED5 DA6D8118
  D807AA98 A3030242  12835B01 45706FBE  243185BE 4EE4B28C  550C7DC3 D5FFB4E2
  72BE5D74 F27B896F  80DEB1FE 3B1696B1  9BDC06A7 25C71235  C19BF174 CF692694
  E49B69C1 9EF14AD2  EFBE4786 384F25E3  0FC19DC6 8B8CD5B5  240CA1CC 77AC9C65
  2DE92C6F 592B0275  4A7484AA 6EA6E483  5CB0A9DC BD41FBD4  76F988DA 831153B5
  983E5152 EE66DFAB  A831C66D 2DB43210  B00327C8 98FB213F  BF597FC7 BEEF0EE4
  C6E00BF3 3DA88FC2  D5A79147 930AA725  06CA6351 E003826F  14292967 0A0E6E70
  27B70A85 46D22FFC  2E1B2138 5C26C926  4D2C6DFC 5AC42AED  53380D13 9D95B3DF
  650A7354 8BAF63DE  766A0ABB 3C77B2A8  81C2C92E 47EDAEE6  92722C85 1482353B
  A2BFE8A1 4CF10364  A81A664B BC423001  C24B8B70 D0F89791  C76C51A3 0654BE30
  D192E819 D6EF5218  D6990624 5565A910  F40E3585 5771202A  106AA070 32BBD1B8
  19A4C116 B8D2D0C8  1E376C08 5141AB53  2748774C DF8EEB99  34B0BCB5 E19B48A8
  391C0CB3 C5C95A63  4ED8AA4A E3418ACB  5B9CCA4F 7763E373  682E6FF3 D6B2B8A3
  748F82EE 5DEFB2FC  78A5636F 43172F60  84C87814 A1F0AB72  8CC70208 1A6439EC
  90BEFFFA 23631E28  A4506CEB DE82BDE9  BEF9A3F7 B2C67915  C67178F2 E372532B
  CA273ECE EA26619C  D186B8C7 21C0C207  EADA7DD6 CDE0EB1E  F57D4F7F EE6ED178
  06F067AA 72176FBA  0A637DC5 A2C898A6  113F9804 BEF90DAE  1B710B35 131C471B
  28DB77F5 23047D84  32CAAB7B 40C72493  3C9EBE0A 15C9BEBC  431D67C4 9C100D4C
  4CC5D4BE CB3E42B6  597F299C FC657E2A  5FCB6FAB 3AD6FAEC  6C44198C 4A475817
CREATE START512                         \ the first numbers: of SHA-512, then SHA-384
20 ,S
  6A09E667 F3BCC908  BB67AE85 84CAA73B  3C6EF372 FE94F82B  A54FF53A 5F1D36F1
  510E527F ADE682D1  9B05688C 2B3E6C1F  1F83D9AB FB41BD6B  5BE0CD19 137E2179
  CBBB9D5D C1059ED8  629A292A 367CD507  9159015A 3070DD17  152FECD8 F70E5939
  67332667 FFC00B31  8EB44A87 68581511  DB0C2E0D 64F98FA7  47B5481D BEFA4FA4
CREATE START256 20 ALLOT
: HALVES  ( from to n -- ) FOR OVER @ OVER ! 4 + SWAP 8 + SWAP NEXT 2DROP ;
: FLIP    ( a n -- ) FOR DUP @ OVER 4 + @ >R OVER 4 + ! R> OVER ! 8 + NEXT DROP ;
K512 K256 40 HALVES  START512 START256 8 HALVES  K512 50 FLIP  START512 10 FLIP

\ The eight numbers a to h lie in a window that moves down a cell each round, so only two are written
CREATE WINDOW 2C0 ALLOT
: BIG1   ( e -- n ) DUP ROR# E OVER XOR ROR# 5 XOR ROR# 6 ;      \ by 6, 11 and 25
: BIG0   ( a -- n ) DUP ROR# 9 OVER XOR ROR# B XOR ROR# 2 ;      \ 2 13 22
: SMALL0 ( n -- n ) DUP ROR# 7 OVER ROR# 12 XOR SWAP 3 RSHIFT XOR ;
: SMALL1 ( n -- n ) DUP ROR# 11 OVER ROR# 13 XOR SWAP A RSHIFT XOR ;
: ROUND256 ( w p -- w' p' ) \ p: where a is
  OVER DUP @ SWAP [ K256 W256 - ] LITERAL + @ +  OVER 1C + @ +  OVER 10 + @ BIG1 +
  OVER DUP 14 + @ OVER 18 + @ XOR OVER 10 + @ AND SWAP 18 + @ XOR +
  2DUP SWAP C + +!  OVER @ BIG0 +
  OVER DUP @ OVER 4 + @ 2DUP OR >R AND SWAP 8 + @ R> AND OR +
  OVER 4 - !  4 - SWAP 4 + SWAP ;
: BLOCK256 ( state a -- )
  W256 10 FOR OVER NET@ OVER ! 4 + SWAP 4 + SWAP NEXT NIP
  30 FOR DUP 3C - @ SMALL0 OVER 40 - @ + OVER 1C - @ + OVER 8 - @ SMALL1 + OVER ! 4 + NEXT DROP
  DUP WINDOW 100 + 20 BYTES  W256 WINDOW 100 + 40 FOR ROUND256 NEXT NIP
  8 FOR 2DUP @ SWAP +! 4 + SWAP 4 + SWAP NEXT 2DROP ;
CREATE DX 8 ALLOT   CREATE T1 8 ALLOT   VARIABLE AT-W   VARIABLE AT-A
: A@     ( n -- d ) AT-A @ + D@ ;
: T1+    ( d -- ) T1 D@ D+ T1 D! ;
: DBIG1  ( -- d ) 20 A@ DX D!  DX D@ DROR# 17 DX D@ DXOR DROR# 4 DX D@ DXOR DROR# E ;    \ 14 18 41
: DBIG0  ( -- d )  0 A@ DX D!  DX D@ DROR# 5  DX D@ DXOR DROR# 6 DX D@ DXOR DROR# 1C ;   \ 28 34 39
: DSHR   ( d n -- d ) 2DUP RSHIFT >R 20 OVER - SWAP >R LSHIFT SWAP R> RSHIFT OR R> ;
: DSMALL0 ( d -- d ) DX D! DX D@ DROR# 1  DX D@ DROR# 8  DXOR DX D@ 7 DSHR DXOR ;
: DSMALL1 ( d -- d ) DX D! DX D@ DROR# 13 DX D@ DROR# 3D DXOR DX D@ 6 DSHR DXOR ;
: ROUND512 ( -- )
  AT-W @ D@ T1 D!  AT-W @ [ K512 W512 - ] LITERAL + D@ T1+  38 A@ T1+  DBIG1 T1+
  28 A@ 30 A@ DXOR 20 A@ DAND 30 A@ DXOR T1+
  18 A@ T1 D@ D+ AT-A @ 18 + D!  DBIG0 T1+
  0 A@ 8 A@ DXOR 8 A@ 10 A@ DXOR DAND 8 A@ DXOR T1+
  -8 AT-A +!  8 AT-W +!  T1 D@ AT-A @ D! ;
: BLOCK512 ( state a -- )
  W512 10 FOR OVER 4 + NET@ OVER ! OVER NET@ OVER 4 + ! 8 + SWAP 8 + SWAP NEXT NIP
  40 FOR DUP 78 - D@ DSMALL0 T1 D!  DUP 80 - D@ T1+  DUP 38 - D@ T1+  DUP 10 - D@ DSMALL1 T1+
    T1 D@ ROT DUP >R D! R> 8 + NEXT DROP
  DUP WINDOW 280 + 40 BYTES  W512 AT-W !  WINDOW 280 + AT-A !  50 FOR ROUND512 NEXT
  AT-A @ 8 FOR SWAP DUP D@ >R >R OVER D@ R> R> D+ ROT DUP >R D! R> 8 + SWAP 8 + NEXT 2DROP ;

\ --- texts of any length. A sum in the making: 40 the eight numbers, 4 bytes so far, 4 its bits, 80 the
\ rest of a block. The one of SHA256-START has its own place, so the others can be used meanwhile ---
C8 CONSTANT /HASH
CREATE TRANSCRIPT /HASH ALLOT   CREATE WORK /HASH ALLOT   VARIABLE HS   WORK HS !
VARIABLE 'BLOCKS256                     \ ( state a n -- )
: BLOCKS256 ( state a n -- ) FOR 2DUP BLOCK256 40 + NEXT 2DROP ;
' BLOCKS256 'BLOCKS256 !
: BLOCKS  ( a n -- ) HS @ ROT ROT  HS @ 44 + @ 100 = IF 'BLOCKS256 @ EXECUTE ELSE
  FOR 2DUP BLOCK512 80 + NEXT 2DROP THEN ;
: /BLOCK  ( -- n ) HS @ 44 + @ 100 = IF 40 ELSE 80 THEN ;
: FILLED  ( -- n ) HS @ 40 + @ /BLOCK 1- AND ;
: HBUF    ( -- a ) HS @ 48 + ;
: HASH[   ( bits -- )
  0 HS @ 40 + !  DUP HS @ 44 + !
  DUP 100 = IF DROP START256 20 ELSE 180 = IF START512 40 + ELSE START512 THEN 40 THEN HS @ SWAP BYTES ;
: HASH    ( a u -- )
  BEGIN DUP WHILE
    FILLED 0=  OVER /BLOCK U< 0= AND IF      \ whole blocks from where they are
      2DUP /BLOCK /  DUP /BLOCK * >R BLOCKS  R@
    ELSE
      /BLOCK FILLED - OVER MIN >R  OVER HBUF FILLED + R@ BYTES  FILLED R@ + /BLOCK = IF HBUF 1 BLOCKS THEN  R@
    THEN HS @ 40 + +!  R@ - SWAP R> + SWAP
  REPEAT 2DROP ;
: ]HASH   ( to -- )
  80 HBUF FILLED + C!  FILLED 1+ HBUF OVER + /BLOCK ROT - DUP >R WIPE
  R> /BLOCK 8 / U< IF HBUF 1 BLOCKS HBUF /BLOCK WIPE THEN
  HS @ 40 + @ DUP 3 LSHIFT HBUF /BLOCK + 4 - NET!  1D RSHIFT HBUF /BLOCK + 8 - NET!  HBUF 1 BLOCKS
  HS @ 44 + @ DUP 100 = 1+ SWAP 5 RSHIFT FOR      ( to 1:the-halves-change-places )
    2DUP R@ 1- XOR 4 * HS @ + @ SWAP R@ 1- 4 * + NET! NEXT 2DROP  HS @ /HASH WIPE ;
: SHA256-START ( -- ) TRANSCRIPT HS ! 100 HASH[ WORK HS ! ;
: SHA256-ADD  ( a u -- ) TRANSCRIPT HS ! HASH WORK HS ! ;
: SHA256-COPY ( to -- ) TRANSCRIPT WORK /HASH BYTES ]HASH ;
: SHA256-END  ( to -- ) SHA256-COPY TRANSCRIPT /HASH WIPE ;
: DIGEST  ( a u to bits -- ) HASH[ >R HASH R> ]HASH ;
: SHA256  ( a u to -- ) 100 DIGEST ;
: SHA384  ( a u to -- ) 180 DIGEST ;
: SHA512  ( a u to -- ) 200 DIGEST ;

\ --- HMAC and HKDF, with SHA-256 ---
CREATE MAC-KEY 40 ALLOT   CREATE MAC-SUM 20 ALLOT
: MAC-PAD ( x -- ) 10 FOR DUP MAC-KEY R@ 1- 4 * + XOR! NEXT DROP  100 HASH[ MAC-KEY 40 HASH ;
: MAC[    ( key u -- )
  MAC-KEY 40 WIPE  DUP 40 > IF MAC-KEY SHA256 ELSE MAC-KEY SWAP BYTES THEN  36363636 MAC-PAD ;
: ]MAC    ( to -- )
  MAC-SUM ]HASH  6A6A6A6A MAC-PAD  MAC-SUM 20 HASH ]HASH  MAC-KEY 40 WIPE  MAC-SUM 20 WIPE ;
: HMAC256 ( key u a u to -- ) >R >R >R MAC[ R> R> HASH R> ]MAC ;
: HKDF-EXTRACT ( salt u key u to -- ) HMAC256 ;
VARIABLE EX-KEY   VARIABLE EX-INFO   VARIABLE EX-INFO#   VARIABLE EX-TO   VARIABLE EX-TO#   VARIABLE EX-I
CREATE EX-T 20 ALLOT
: HKDF-EXPAND ( secret info u to u -- ) \ a secret of 20 bytes
  EX-TO# ! EX-TO ! EX-INFO# ! EX-INFO ! EX-KEY !  0 EX-I !
  BEGIN EX-TO# @ WHILE
    EX-KEY @ 20 MAC[  EX-I @ IF EX-T 20 HASH THEN  EX-INFO @ EX-INFO# @ HASH  1 EX-I +!  EX-I 1 HASH  EX-T ]MAC
    EX-TO# @ 20 MIN  EX-T EX-TO @ ROT DUP >R BYTES  R@ EX-TO +!  R> NEGATE EX-TO# +!
  REPEAT EX-T 20 WIPE ;
CREATE LABEL-TEXT 204 ALLOT   VARIABLE LABEL#
: LABEL+  ( a u -- ) LABEL-TEXT LABEL# @ + SWAP DUP LABEL# +! BYTES ;
: LABEL1  ( n -- ) LABEL-TEXT LABEL# @ + C! 1 LABEL# +! ;
: HKDF-LABEL ( secret label u context u to u -- ) \ the label without its "tls13 "
  >R >R  0 LABEL# !  R> R@ SWAP >R 8 RSHIFT LABEL1 R> R@ LABEL1 >R     ( .. label u context u )
  >R >R  DUP 6 + LABEL1 S" tls13 " LABEL+ LABEL+  R> R> DUP LABEL1 LABEL+
  LABEL-TEXT LABEL# @ R> R> HKDF-EXPAND ;

\ --- random numbers: only from hardware. Its word ( -- n ok? ) goes to 'RANDOM; with none, or when it
\ fails or repeats itself, the answer is 0 and zeros, and there must be no TLS ---
VARIABLE 'RANDOM   0 'RANDOM !
CREATE RND 8 ALLOT                      \ the last one, the new one
: RND?    ( -- ok? ) \ a new one
  'RANDOM @ DUP IF EXECUTE SWAP DUP RND 4 + ! RND @ = 0= AND  RND 4 + @ DUP RND !  1+ 2 U< 0= AND THEN ;
: RANDOM  ( a u -- ok? )
  2DUP BEGIN DUP WHILE
    RND? 0= IF 2DROP WIPE 0 EXIT THEN
    2DUP 4 MIN RND ROT ROT BYTES  DUP 4 MIN ROT OVER + ROT ROT -
  REPEAT 2DROP 2DROP  RND 8 WIPE  -1 ;

\ --- numbers of k cells, the lowest first, and arithmetic modulo an odd one, for curves and RSA alike.
\ Products are Montgomery's: M* gives a * b / 2^(32k). TO-M multiplies by 2^(32k), FROM-M takes it away.
\ a and b must be below the modulus, for M* one of them is enough. The result may go where one came from ---
CREATE MODULUS 14 ALLOT                 \ where it is; k; -1 / modulus, 8 bytes; where products are made
CREATE M-T 410 ALLOT   M-T MODULUS 10 + !
CREATE M-RR 200 ALLOT   CREATE M-ONE 200 ALLOT   CREATE M-ZERO 200 ALLOT   M-ZERO 200 WIPE   \ RR: 4^(32k)
: M#     ( -- k ) MODULUS 4 + @ ;
VARIABLE CARRY   VARIABLE BY   VARIABLE PA   VARIABLE PB   VARIABLE PT   VARIABLE TOP-BIT
: MUL+   ( from to n by -- carry ) \ to += from * by
  BY !  0 CARRY !  FOR
    OVER @ BY @ UM*  SWAP CARRY @ + DUP CARRY @ U<  ROT SWAP - >R       ( from to low )
    OVER @ OVER + DUP ROT U< R> SWAP - CARRY !  OVER !  4 + SWAP 4 + SWAP
  NEXT 2DROP CARRY @ ;
: ADD&   ( a b mask to -- -1|0 ) \ to = a + (b and mask), and did it carry?
  PT ! BY ! PB ! PA !  0 CARRY !  0 M# FOR
    DUP PA @ + @ OVER PB @ + @ BY @ AND  OVER + DUP ROT U<
    SWAP CARRY @ - DUP CARRY @ NEGATE U< ROT OR CARRY !  OVER PT @ + !  4 + NEXT DROP CARRY @ ;
: SUB&   ( a b mask to -- -1|0 )
  PT ! BY ! PB ! PA !  0 CARRY !  0 M# FOR
    DUP PA @ + @ OVER PB @ + @ BY @ AND  2DUP U< ROT ROT -
    DUP CARRY @ NEGATE U< ROT OR SWAP CARRY @ + SWAP CARRY !  OVER PT @ + !  4 + NEXT DROP CARRY @ ;
: REDUCE ( a carry to -- ) \ take the modulus off once, unless that is below 0
  >R SWAP MODULUS @ -1 R@ SUB&  SWAP -1 XOR AND  R@ MODULUS @ ROT R> ADD& DROP ;
: PLAIN-M+ ( a b to -- ) >R -1 R@ ADD& R@ SWAP R> REDUCE ;
: PLAIN-M- ( a b to -- ) >R -1 R@ SUB& R@ MODULUS @ ROT R> ADD& DROP ;
: PLAIN-M* ( a b to -- )
  >R PB ! PA !  M-T M# 8 * 4 + WIPE  0 TOP-BIT !  M-T M# FOR          ( t )
    PA @ OVER M# PB @ @ MUL+  4 PB +!                                 ( t carry )
    OVER @ MODULUS 8 + @ *  >R OVER MODULUS @ SWAP M# R> MUL+         ( t carry carry )
    OVER + DUP ROT U<  SWAP TOP-BIT @ + DUP TOP-BIT @ U< ROT + NEGATE TOP-BIT !
    OVER M# 4 * + !  4 +
  NEXT TOP-BIT @ NEGATE R> REDUCE ;
: PLAIN-INV ( -- ) \ -1 / modulus, by Newton: each step doubles the bits that are right
  MODULUS @ @ DUP 5 FOR 2DUP * 2 SWAP - * NEXT NIP NEGATE MODULUS 8 + ! ;
VARIABLE 'M*   VARIABLE 'M+   VARIABLE 'M-   VARIABLE 'M-INV
: PLAIN  ( -- ) ['] PLAIN-M* 'M* !  ['] PLAIN-M+ 'M+ !  ['] PLAIN-M- 'M- !  ['] PLAIN-INV 'M-INV ! ;
PLAIN
: M*     ( a b to -- ) 'M* @ EXECUTE ;
: M+     ( a b to -- ) 'M+ @ EXECUTE ;
: M-     ( a b to -- ) 'M- @ EXECUTE ;
: MCOPY  ( a b -- ) M# 4 * BYTES ;
: MODULUS! ( n k -- ) \ its highest or second highest bit must be 1
  MODULUS 4 + !  MODULUS !  'M-INV @ EXECUTE  M-ONE M# 4 * WIPE  1 M-ONE !
  M-ZERO MODULUS @ -1 M-RR SUB& DROP  M-RR M-ZERO M-RR M+             \ 2^(32k), then k times doubled
  M# FOR M-RR M-RR M-RR M+ NEXT  5 FOR M-RR M-RR M-RR M* NEXT ;       \ and squared
: TO-M   ( a to -- ) M-RR SWAP M* ;
: FROM-M ( a to -- ) M-ONE SWAP M* ;
: BIT@   ( i a -- 0|1 ) OVER 5 RSHIFT 4 * + @ SWAP 1F AND RSHIFT 1 AND ;
VARIABLE EXPO   VARIABLE POWER   VARIABLE BASIS   VARIABLE BEGUN
: M^     ( a e bits to -- ) \ the exponent is no secret
  POWER ! SWAP EXPO ! SWAP BASIS !  0 BEGUN !  FOR  PAUSE
    BEGUN @ IF POWER @ DUP DUP M* THEN
    R@ 1- EXPO @ BIT@ IF
      BEGUN @ IF POWER @ BASIS @ OVER M* ELSE BASIS @ POWER @ MCOPY 1 BEGUN ! THEN THEN
  NEXT ;
: 0OR    ( a -- n ) 0 M# FOR OVER R@ 1- 4 * + @ OR NEXT NIP ;         \ 0 if the number is 0
: BELOW? ( a -- f ) MODULUS @ -1 M-T SUB& ;                           \ less than the modulus?
: M=     ( a b -- f ) M# 4 * EQUAL? ;
: BYTES>N ( a u to k -- ) \ u at most 4k
  OVER SWAP 4 * WIPE  SWAP FOR OVER R@ 1- + C@ OVER C! 1+ NEXT 2DROP ;
: BIG,   ( k "numbers" -- ) \ the highest comes first in the text
  HERE OVER 4 * ALLOT SWAP FOR IN# OVER R@ 1- 4 * + ! NEXT DROP ;

\ --- 20 registers of 30 bytes, and sums with their numbers: 1 2 3 F* is register 3 = 1 * 2 ---
CREATE REGS 600 ALLOT
: REG    ( i -- a ) 30 * REGS + ;
: REG3   ( i j k -- a a a ) >R REG SWAP REG SWAP R> REG ;
: F*     REG3 M* ;
: F+     REG3 M+ ;
: F-     REG3 M- ;

\ --- X25519, RFC 7748 ---
CREATE P25519 8 BIG, 7FFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFED
CREATE NINE 20 ALLOT   NINE 20 WIPE  9 NINE C!
CREATE X-KEY 20 ALLOT
: CSWAP  ( 0|1 i j -- ) \ change places if 1, and nobody can tell
  ROT NEGATE BY !  REG SWAP REG  8 FOR
    OVER @ OVER @ XOR BY @ AND  2DUP SWAP XOR!  ROT 2DUP XOR!  NIP 4 + SWAP 4 +  NEXT 2DROP ;
: LADDER ( -- ) \ registers: 0 the point's x; 1/2 and 3/4 two points; 9 121665
  1 2 5 F+  1 2 6 F-  3 4 7 F+  3 4 8 F-  8 5 8 F*  7 6 7 F*
  8 7 3 F+  3 3 3 F*  8 7 4 F-  4 4 4 F*  0 4 4 F*
  5 5 5 F*  6 6 6 F*  5 6 1 F*  5 6 6 F-  9 6 2 F*  5 2 2 F+  6 2 2 F* ;
: X25519 ( to secret point -- ok? ) \ 0 if the result is 0, which a bad point gives
  P25519 8 MODULUS!  REGS 600 WIPE
  5 REG 20 BYTES  5 REG 1C + DUP @ 7FFFFFFF AND SWAP !  5 REG 0 REG TO-M
  X-KEY 20 BYTES  X-KEY @ FFFFFFF8 AND X-KEY !  X-KEY 1C + DUP @ 3FFFFFFF AND 40000000 OR SWAP !
  M-ONE 1 REG TO-M  1 REG 4 REG MCOPY  0 REG 3 REG MCOPY  1DB41 9 REG !  9 REG DUP TO-M
  0 FF FOR  PAUSE                       ( the bit before )
    R@ 1- X-KEY BIT@ DUP >R XOR DUP 1 3 CSWAP 2 4 CSWAP  R>  LADDER
  NEXT DUP 1 3 CSWAP 2 4 CSWAP
  P25519 A REG MCOPY  -2 A REG +!  2 REG A REG FF B REG M^  1 B 1 F*  1 REG DUP FROM-M
  1 REG 0OR 0= 0=  SWAP 1 REG SWAP 20 BYTES
  REGS 600 WIPE  X-KEY 20 WIPE  M-T 410 WIPE  0 CARRY !  0 BY ! ;
: X25519-BASE ( to secret -- ) NINE X25519 DROP ;

\ --- ECDSA on the curves of the NIST: y^2 = x^3 - 3x + b. k, then p, the order n, b, and the point G ---
CREATE P256 8 ,
8 BIG, FFFFFFFF 00000001 00000000 00000000 00000000 FFFFFFFF FFFFFFFF FFFFFFFF
8 BIG, FFFFFFFF 00000000 FFFFFFFF FFFFFFFF BCE6FAAD A7179E84 F3B9CAC2 FC632551
8 BIG, 5AC635D8 AA3A93E7 B3EBBD55 769886BC 651D06B0 CC53B0F6 3BCE3C3E 27D2604B
8 BIG, 6B17D1F2 E12C4247 F8BCE6E5 63A440F2 77037D81 2DEB33A0 F4A13945 D898C296
8 BIG, 4FE342E2 FE1A7F9B 8EE7EB4A 7C0F9E16 2BCE3357 6B315ECE CBB64068 37BF51F5
CREATE P384 C ,
C BIG, FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFE FFFFFFFF 00000000 00000000 FFFFFFFF
C BIG, FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF FFFFFFFF C7634D81 F4372DDF 581A0DB2 48B0A77A ECEC196A CCC52973
C BIG, B3312FA7 E23EE7E4 988E056B E3F82D19 181D9C6E FE814112 0314088F 5013875A C656398D 8A2ED19D 2A85C8ED D3EC2AEF
C BIG, AA87CA22 BE8B0537 8EB1C71E F320AD74 6E1D3B62 8BA79B98 59F741E0 82542A38 5502F25D BF55296C 3A545E38 72760AB7
C BIG, 3617DE4A 96262C6F 5D9E98BF 9292DC29 F8F41DBD 289A147C E9DA3113 B5F0B8C0 0A60B1CE 1D7E819D 7A431D7C 90EA0E5F
VARIABLE CURVE
: CURVE@ ( i -- a ) CURVE @ @ 4 * * 4 + CURVE @ + ;
: CURVE-MOD ( i -- ) CURVE@ CURVE @ @ MODULUS! ;
: POINT  ( i j -- ) REG SWAP REG SWAP 90 BYTES ;       \ copy three registers: X Y Z stands for X/Z Y/Z
\ 0 1 2 += 3 4 5, algorithm 4 of Renes, Costello and Batina, "Complete addition formulas for prime order
\ elliptic curves", 2015: right for all points, also for twice the same one and for infinity, 0 1 0
: POINT+ ( -- ) \ E: b
  0 3 6 F*  1 4 7 F*  2 5 8 F*  0 1 9 F+  3 4 A F+  9 A 9 F*  6 7 A F+  9 A 9 F-  1 2 A F+  4 5 B F+
  A B A F*  7 8 B F+  A B A F-  0 2 B F+  3 5 C F+  B C B F*  6 8 C F+  B C C F-  E 8 D F*  C D B F-
  B B D F+  B D B F+  7 B D F-  7 B B F+  E C C F*  8 8 7 F+  7 8 8 F+  C 8 C F-  C 6 C F-  C C 7 F+
  7 C C F+  6 6 7 F+  7 6 6 F+  6 8 6 F-  A C 7 F*  6 C 8 F*  B D C F*  C 8 C F+  9 B B F*  B 7 B F-
  A D D F*  9 6 7 F*  D 7 D F+  B 0 POINT ;
: IN-RANGE? ( i -- f ) REG DUP 0OR 0= 0= SWAP BELOW? AND ;            \ 0 < it < the modulus?
: ON-CURVE? ( -- f ) \ 13 14; 12 is 1. x (x^2 - 3) + b = y^2
  13 13 6 F*  12 12 7 F+  12 7 7 F+  6 7 6 F-  6 13 6 F*  6 E 6 F+  14 14 7 F*  6 REG 7 REG M= ;
: EC-VERIFY ( public hash u r s curve -- ok? )
  CURVE !  1 CURVE-MOD
  M# 4 * 1A REG M# BYTES>N  M# 4 * 19 REG M# BYTES>N  M# 4 * MIN 1D REG M# BYTES>N    ( public )
  19 IN-RANGE? 1A IN-RANGE? AND 0= IF DROP 0 EXIT THEN
  MODULUS @ 1E REG MCOPY  -2 1E REG +!  1A REG DUP TO-M  1A REG 1E REG M# 20 * 1F REG M^   \ 1 / s
  1D 1F 1B F*  19 1F 1C F*              \ how many times G and the public point
  0 CURVE-MOD  DUP C@ 4 = 0= IF DROP 0 EXIT THEN
  1+ DUP M# 4 * 13 REG M# BYTES>N  M# 4 * + M# 4 * 14 REG M# BYTES>N
  13 REG BELOW? 14 REG BELOW? AND 0= IF 0 EXIT THEN
  13 REG DUP TO-M  14 REG DUP TO-M  M-ONE 12 REG TO-M  12 REG 15 REG MCOPY
  2 CURVE@ E REG TO-M  3 CURVE@ 10 REG TO-M  4 CURVE@ 11 REG TO-M
  ON-CURVE? 0= IF 0 EXIT THEN
  10 0 POINT  13 3 POINT  POINT+  0 16 POINT            \ 10 G, 13 the public point, 16 both
  0 REG 90 WIPE  12 REG 1 REG MCOPY
  M# 20 * FOR  PAUSE  0 3 POINT POINT+
    R@ 1- 1B REG BIT@  R@ 1- 1C REG BIT@ 2* +  ?DUP IF 3 * D + 3 POINT POINT+ THEN NEXT
  2 REG 0OR 0= IF 0 EXIT THEN                           \ infinity
  19 REG 6 REG TO-M  6 2 6 F*  0 REG 6 REG M= IF -1 EXIT THEN
  19 REG 1 CURVE@ -1 19 REG ADD& 0=  19 REG BELOW? AND  \ x was taken modulo n, so it may also be r + n
  IF 19 REG 6 REG TO-M  6 2 6 F*  0 REG 6 REG M= ELSE 0 THEN ;
: P256-VERIFY ( public hash u r s -- ok? ) P256 EC-VERIFY ;           \ 41 bytes, u, 20, 20
: P384-VERIFY ( public hash u r s -- ok? ) P384 EC-VERIFY ;           \ 61 bytes, u, 30, 30
\ A signature as certificates and TLS have it: 30 u 02 u r 02 u s, with nothing left to choose
VARIABLE DER-END   VARIABLE RS#
: DER-INT ( a to -- a' ok? ) \ a positive number into RS# bytes
  DUP RS# @ WIPE  >R  DER-END @ OVER - 2 < IF R> DROP 0 EXIT THEN
  DUP C@ 2 =  OVER 1+ C@ 1- 7F U< AND  OVER DUP 1+ C@ + 2 + DER-END @ SWAP U< 0= AND 0= IF R> DROP 0 EXIT THEN
  1+ COUNT  OVER C@ 80 U< 0= IF R> 2DROP 0 EXIT THEN                  \ negative
  OVER C@ 0= OVER 1 > AND IF 1- SWAP 1+ SWAP  OVER C@ 80 U< IF R> 2DROP 0 EXIT THEN THEN   \ a 0 too many
  DUP RS# @ > IF R> 2DROP 0 EXIT THEN
  2DUP R> RS# @ + OVER - SWAP BYTES  + -1 ;
VARIABLE RS-TO
: DER>RS ( a u to bytes -- ok? ) \ r and s into bytes each, 20 or 30
  RS# ! RS-TO !  2DUP + DER-END !
  DUP 8 80 WITHIN 0= IF 2DROP 0 EXIT THEN
  OVER C@ 30 = >R  OVER 1+ C@ 2 + = R> AND  IF 2 + RS-TO @ DER-INT ELSE 0 THEN
  IF RS-TO @ RS# @ + DER-INT ELSE 0 THEN  SWAP DER-END @ = AND ;

\ --- AES-128 without tables, as those tell the key by what is in the cache. Two blocks at once: bit n of all
\ 20 bytes in cell n, so that SubBytes is 73 steps of AND and XOR (Boyar and Peralta's circuit) for all of them.
\ In a cell each byte is a row, with the four columns of the first block in its lower half ---
CREATE WIRES 1F0 ALLOT   WIRES 1F0 WIPE  WIRES 4 + CONSTANT BITS      \ the cell before BITS stays 0
VARIABLE SM   VARIABLE SN
: SWAP-BITS ( mask n -- ) \ change the upper ones of cell i with the lower ones of cell i+n, if i has no bit n
  SN ! SM !  8 FOR R@ 1- SN @ AND 0= IF
    R@ 1- 4 * BITS +  DUP SN @ 4 * +                              ( a b )
    OVER @ SN @ RSHIFT OVER @ XOR SM @ AND  DUP ROT XOR!  SN @ LSHIFT SWAP XOR! THEN NEXT ;
: ORTHO  ( -- ) 55555555 1 SWAP-BITS 33333333 2 SWAP-BITS F0F0F0F 4 SWAP-BITS ;   \ twice is nothing
\ Each number is a step: the cells it takes, with 80 for AND. Its result goes to the next cell, from 8 on.
\ After TO the cells with the result. It lacks the XOR with 63, which is in the keys
: WIRE   ( n -- ) 7F AND 4 * BITS + [COMPILE] LITERAL ;
: STEPS  ( "numbers TO numbers" -- )
  8 BEGIN PARSE-NAME OVER C@ 54 = 0= WHILE
    NUMBER DROP  DUP 8 RSHIFT WIRE COMPILE @  DUP WIRE COMPILE @
    8000 AND IF COMPILE AND ELSE COMPILE XOR THEN  DUP WIRE COMPILE !  1+ REPEAT 2DROP DROP
  8 FOR IN# WIRE COMPILE @ 8 R@ - WIRE COMPILE ! NEXT ; IMMEDIATE
: SUB-BYTES ( -- ) STEPS
  0402 0701 0704 0702 0605 0C00 0D04 0908 0D07 0D01 110B 030F 1302 1306 1400 140C 150A 0018 1718 170B
  0C18 091C 071C 8F14 9216 201F 8E00 221F 891C 910D 2524 9019 2724 8A18 881A 2A29 8B17 2C29 212B 232D
  262B 282D 2E15 2F1B 301D 311E 3233 B234 3537 B638 3933 3435 3337 BC3B 3D35 343E 383E B540 413F 3841
  BA43 3644 4542 3A3E 3A45 3E42 4746 C914 C216 BE00 C81C C50D BA19 C718 CA1A C617 C90F C212 BE0E C809
  C511 BA10 C70A CA08 C60B 5A5B 5556 5058 5455 4D57 4D50 5253 4B4E 5152 5B5C 575F 6164 4F5D 4E65 5D68
  5968 6369 6069 4F6A 6C6D 4C6E 6A6E 676D 5F6B 6F70 6471 6271 5E70 6F76 6675
  TO 74 73 78 77 76 7A 79 72 ;
: SHIFT-ROWS ( -- ) \ row n by n columns
  BITS 8 FOR
    DUP @  DUP FF AND  OVER 1 RSHIFT 7700 AND OR  OVER 3 LSHIFT 8800 AND OR
    OVER 2 RSHIFT 330000 AND OR  OVER 2 LSHIFT CC0000 AND OR
    OVER 3 RSHIFT 11000000 AND OR  SWAP 2* EE000000 AND OR  OVER !  4 + NEXT DROP ;
: NEXT-ROW ( n -- n ) DUP ROR# 8 XOR ;
: MIX-COLUMNS ( -- )
  BITS 1C + @ NEXT-ROW                  \ what falls out on top comes back by 1B
  8 FOR
    R@ 1- 4 * BITS +  DUP @ DUP NEXT-ROW ROR# 10 SWAP ROR# 8 XOR  OVER 4 - @ NEXT-ROW XOR     ( top a n )
    36 R@ RSHIFT 1 AND IF ROT SWAP OVER XOR ROT ELSE SWAP THEN ! NEXT DROP ;
: ADD-ROUND ( key -- key' ) BITS 8 FOR OVER @ OVER XOR! 4 + SWAP 4 + SWAP NEXT DROP ;
: AES-ROUNDS ( keys middle-rounds -- ) \ two blocks in BITS, each cell a column
  >R ORTHO ADD-ROUND R> FOR SUB-BYTES SHIFT-ROWS MIX-COLUMNS ADD-ROUND NEXT
  SUB-BYTES SHIFT-ROWS ADD-ROUND DROP ORTHO ;
: AES2 ( keys -- ) 9 AES-ROUNDS ;

\ --- GCM. A schedule: 0 the number H in 4 masked forms for each cell, 40 H, 50 the 11 keys, 100 the same as
\ AES2 wants them. Nothing of a key is kept elsewhere ---
260 CONSTANT GCM-SIZE
CREATE GCM-IV 10 ALLOT                  \ the nonce, and the number of the next block
CREATE G-ACC 10 ALLOT                   \ the sum so far, as a number of 4 cells
CREATE G-X 10 ALLOT   CREATE G-Z 20 ALLOT   CREATE G-PAD 10 ALLOT   CREATE G-TAG 10 ALLOT
CREATE G-MASK 11111111 , 22222222 , 44444444 , 88888888 ,
VARIABLE G-H   VARIABLE G-TO
\ 32 x 32 bits without carries: only every fourth bit of each, then sums of up to 8 do not reach the next one
: HOLES  ( k -- ) \ the part k of the product, and to G-TO with it
  0 [COMPILE] LITERAL 0 [COMPILE] LITERAL
  4 FOR R@ 1- 4 * G-X + [COMPILE] LITERAL COMPILE @  COMPILE G-H COMPILE @  DUP R@ 1- - 3 AND 4 * [COMPILE] LITERAL
    COMPILE + COMPILE @ COMPILE UM*  COMPILE DXOR NEXT
  4 * G-MASK + @  DUP [COMPILE] LITERAL COMPILE AND COMPILE G-TO COMPILE @ 4 [COMPILE] LITERAL COMPILE + COMPILE XOR!
  [COMPILE] LITERAL COMPILE AND COMPILE G-TO COMPILE @ COMPILE XOR! ;
: ALL-HOLES 0 HOLES 1 HOLES 2 HOLES 3 HOLES ; IMMEDIATE
: CLMUL  ( -- ) ALL-HOLES ;
: MASKED ( n a -- ) 4 FOR OVER R@ 1- 4 * G-MASK + @ AND OVER R@ 1- 4 * + ! NEXT 2DROP ;
: GMUL   ( schedule -- ) \ G-ACC times H
  G-Z 20 WIPE
  4 FOR R@ 1- 4 * G-ACC + @ G-X MASKED
    4 FOR R@ 1- 10 * OVER + G-H !
      R> R@ SWAP >R R@ + 2 - 4 * G-Z + G-TO !  CLMUL NEXT NEXT DROP
  G-Z 8 FOR R@ 1- 4 * OVER +  DUP @ 2*  R@ 1 = IF 0 ELSE OVER 4 - @ 1F RSHIFT THEN OR SWAP ! NEXT DROP
  G-Z 4 FOR                             \ x^128 = x^7 + x^2 + x + 1, with the bits in reverse
    DUP @  DUP DUP 1 RSHIFT XOR OVER 2 RSHIFT XOR OVER 7 RSHIFT XOR  SWAP
    DUP 1F LSHIFT OVER 1E LSHIFT XOR SWAP 19 LSHIFT XOR  ROT DUP >R C + XOR!  R@ 10 + XOR!  R> 4 + NEXT DROP
  G-Z 10 + G-ACC 10 BYTES ;
: PLAIN-GHASH ( schedule a n -- ) \ n blocks more
  FOR 4 FOR DUP NET@ R@ 1- 4 * G-ACC + XOR! 4 + NEXT  OVER GMUL NEXT 2DROP ;
: G-BLOCK ( a -- a' ) \ the nonce and the number, which goes on
  GCM-IV OVER C BYTES  GCM-IV C + @ OVER C + NET!  1 GCM-IV C + +!  10 + ;
: PLAIN-CTR ( schedule a n -- ) \ encrypt n blocks, or decrypt
  BEGIN DUP WHILE
    BITS G-BLOCK G-BLOCK DROP  ROT DUP >R 100 + AES2 R> ROT ROT
    DUP 2 MIN >R  OVER R@ 4 * FOR R@ 1- 4 * BITS + @ OVER R@ 1- 4 * + XOR! NEXT DROP
    R@ 2 - GCM-IV C + +!  R@ - SWAP R> 4 LSHIFT + SWAP
  REPEAT 2DROP DROP ;
VARIABLE 'GHASH   VARIABLE 'CTR
: PLAIN  ( -- ) PLAIN ['] PLAIN-GHASH 'GHASH !  ['] PLAIN-CTR 'CTR !  ['] BLOCKS256 'BLOCKS256 ! ;
PLAIN
: SUB-WORD ( n -- n ) BITS 20 WIPE  BITS !  ORTHO SUB-BYTES ORTHO  BITS @ 63636363 XOR ;
: AES-STEP ( dest stride first -- dest' ) \ expand four words from the previous key and a transformed word
  >R SWAP R> 4 FOR                         ( stride dest word )
    >R 2DUP SWAP - @ R> XOR DUP >R OVER ! 4 + R>
  NEXT DROP SWAP DROP ;
: AES-CORE ( rc dest -- rc dest word ) DUP 4 - @ ROR# 8 SUB-WORD >R OVER R> XOR ;
: AES128-EXPAND ( key raw -- )
  DUP >R 10 BYTES  1 R> 10 + A FOR
    AES-CORE 10 SWAP AES-STEP
    SWAP 2* DUP 100 AND IF 11B XOR THEN SWAP NEXT 2DROP ;
: AES-PACK ( raw dest rounds -- ) \ duplicate each key and fold SubBytes' missing constant into keys 1..rounds
  1+ >R OVER BITS 10 BYTES
  R> FOR
    BITS BITS 10 + 10 BYTES ORTHO BITS OVER 20 BYTES 20 +
    R@ 1 > IF SWAP 10 + DUP BITS 10 BYTES SWAP
      4 FOR 63636363 R@ 1- 4 * BITS + XOR! NEXT THEN
  NEXT 2DROP ;
: GCM-KEY ( key schedule -- )
  >R R@ 50 + AES128-EXPAND  R@ 50 + R@ 100 + A AES-PACK
  BITS 20 WIPE  R@ 100 + AES2
  4 FOR  4 R@ - 4 * BITS + NET@  R> R@ SWAP >R  2DUP 40 + R@ 1- 4 * + !  R@ 1- 10 * + MASKED NEXT
  R> DROP  WIRES 1F0 WIPE ;
\ --- AES-128-CBC with ESSIV-SHA256. AES-256 encrypts the zero-extended LE64 sector number.
\ Packed data keys (0..15F), packed IV keys (160..33F), raw AES-128 (340..3EF), raw AES-256 (3F0..4DF).
4E0 CONSTANT ESSIV-SIZE
CREATE AES-RAW F0 ALLOT   CREATE CBC-IV 10 ALLOT
: ESSIV-KEY ( key schedule -- )
  >R DUP AES-RAW AES128-EXPAND  AES-RAW R@ A AES-PACK  AES-RAW R@ 340 + B0 BYTES
  10 AES-RAW SHA256
  1 AES-RAW 20 + 7 FOR
    AES-CORE 20 SWAP AES-STEP
    R@ 1 > IF DUP 4 - @ SUB-WORD 20 SWAP AES-STEP THEN
    SWAP 2* SWAP NEXT 2DROP
  AES-RAW R@ 160 + E AES-PACK  AES-RAW R> 3F0 + F0 BYTES  AES-RAW F0 WIPE WIRES 1F0 WIPE ;
: ESSIV-IV ( schedule lo hi -- schedule )
  BITS 20 WIPE BITS 4 + ! BITS !
  DUP 160 + D AES-ROUNDS BITS CBC-IV 10 BYTES ;
: AES-PLANE ( i -- n ) 7 AND 4 * BITS + @ ;
: INV-LINEAR ( -- ) \ inverse of the linear part of the affine S-box map
  8 FOR R@ 2 - AES-PLANE R@ 4 - AES-PLANE XOR R@ 7 - AES-PLANE XOR
    R@ 1- 4 * BITS + 20 + ! NEXT BITS 20 + BITS 20 BYTES ;
: UNROUND ( key -- previous ) \ round keys already cancel the affine constant
  SHIFT-ROWS SHIFT-ROWS SHIFT-ROWS INV-LINEAR SUB-BYTES INV-LINEAR 20 - ;
\ ShiftRows and MixColumns each have order four. Their cubes undo them.
: AES2-DEC ( keys -- )
  ORTHO 140 + DUP ADD-ROUND DROP UNROUND
  9 FOR DUP ADD-ROUND DROP MIX-COLUMNS MIX-COLUMNS MIX-COLUMNS UNROUND NEXT
  ADD-ROUND DROP ORTHO ;
: CBC-XOR ( from to -- ) 4 FOR OVER @ OVER XOR! 4 + SWAP 4 + SWAP NEXT 2DROP ;
: PLAIN-ESSIV-ENC ( schedule lo hi addr -- )
  >R ESSIV-IV R> 20 FOR
    DUP BITS 10 BYTES CBC-IV BITS CBC-XOR OVER AES2
    BITS OVER 10 BYTES BITS CBC-IV 10 BYTES 10 +
  NEXT 2DROP CBC-IV 10 WIPE WIRES 1F0 WIPE ;
: PLAIN-ESSIV-DEC ( schedule lo hi addr -- )
  >R ESSIV-IV R> 1E0 + 10 FOR \ backwards so both chaining blocks are still ciphertext
    DUP BITS 20 BYTES OVER AES2-DEC
    R@ 1 = IF CBC-IV ELSE DUP 10 - THEN BITS CBC-XOR
    DUP BITS 10 + CBC-XOR BITS OVER 20 BYTES 20 -
  NEXT 2DROP CBC-IV 10 WIPE WIRES 1F0 WIPE ;
VARIABLE 'ESSIV-ENC   VARIABLE 'ESSIV-DEC
: PLAIN ( -- ) PLAIN ['] PLAIN-ESSIV-ENC 'ESSIV-ENC !  ['] PLAIN-ESSIV-DEC 'ESSIV-DEC ! ;
PLAIN
: ESSIV-ENCRYPT ( schedule lo hi addr -- ) 'ESSIV-ENC @ EXECUTE ;
: ESSIV-DECRYPT ( schedule lo hi addr -- ) 'ESSIV-DEC @ EXECUTE ;

VARIABLE GK   VARIABLE G-TEXT   VARIABLE G-TEXT#   VARIABLE G-AAD   VARIABLE G-AAD#
: G-CRYPT ( -- )
  GK @ G-TEXT @ G-TEXT# @ 4 RSHIFT 'CTR @ EXECUTE
  G-TEXT# @ F AND ?DUP IF  G-TEXT @ G-TEXT# @ + OVER - SWAP        ( a n )
    G-PAD 10 WIPE  2DUP G-PAD SWAP BYTES  GK @ G-PAD 1 'CTR @ EXECUTE  G-PAD ROT ROT BYTES THEN ;
: G-ADD   ( a u -- ) \ to the sum, with zeros up to a whole block
  2DUP 4 RSHIFT GK @ ROT ROT 'GHASH @ EXECUTE
  DUP F AND ?DUP IF  >R + R@ - G-PAD 10 WIPE G-PAD R> BYTES  GK @ G-PAD 1 'GHASH @ EXECUTE ELSE 2DROP THEN ;
: G-LENGTH ( u a -- ) >R DUP 1D RSHIFT R@ NET! 3 LSHIFT R> 4 + NET! ;
: G-SUM   ( -- ) \ into G-TAG, which has the first block of the key stream
  G-ACC 10 WIPE  G-AAD @ G-AAD# @ G-ADD  G-TEXT @ G-TEXT# @ G-ADD
  G-AAD# @ G-PAD G-LENGTH  G-TEXT# @ G-PAD 8 + G-LENGTH  GK @ G-PAD 1 'GHASH @ EXECUTE
  4 FOR R@ 1- 4 * G-ACC + NET@  4 R@ - 4 * G-TAG + XOR! NEXT ;
: G-START ( schedule nonce aad u text u -- )
  G-TEXT# ! G-TEXT ! G-AAD# ! G-AAD !  GCM-IV C BYTES  GK !  1 GCM-IV C + !
  G-TAG 10 WIPE  GK @ G-TAG 1 'CTR @ EXECUTE ;
: G-END   ( -- ) WIRES 1F0 WIPE  G-ACC 10 WIPE  G-X 10 WIPE  G-Z 20 WIPE  G-PAD 10 WIPE  G-TAG 10 WIPE ;
: GCM-SEAL ( schedule nonce aad u text u -- ) \ in place; 10 bytes more for the tag
  G-START G-CRYPT G-SUM  G-TAG G-TEXT @ G-TEXT# @ + 10 BYTES  G-END ;
: GCM-OPEN ( schedule nonce aad u text u -- ok? ) \ in place, u without the tag, which follows
  G-START G-SUM  G-TAG G-TEXT @ G-TEXT# @ + 10 EQUAL?             \ nothing is decrypted before this
  DUP IF G-CRYPT ELSE G-TEXT @ G-TEXT# @ WIPE THEN  G-END ;

\ --- RSA signatures: 800 to 1000 bits, a multiple of 40 ---
CREATE RSA-N 200 ALLOT   CREATE RSA-S 200 ALLOT   CREATE RSA-M 200 ALLOT
CREATE RSA-EM 200 ALLOT  CREATE RSA-X 200 ALLOT   VARIABLE RSA-E   VARIABLE RSA#
VARIABLE SIG   VARIABLE SIG#   VARIABLE MSG   VARIABLE MSG#
: TRIM    ( a u -- a u ) BEGIN DUP IF OVER C@ 0= ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT ;
: RSA-OPEN ( modulus u exponent u signature u hash u bits -- ok? ) \ the padded text to RSA-EM
  3 RSHIFT OVER = OVER 20 41 WITHIN AND OVER F AND 0= AND  SWAP MSG# ! SWAP MSG !  ROT ROT SIG# ! SIG !
  >R TRIM DUP 1- 4 U< R> AND 0= IF 2DROP 2DROP 0 EXIT THEN  RSA-E 1 BYTES>N
  TRIM DUP RSA# !  DUP 100 201 WITHIN OVER 7 AND 0= AND OVER SIG# @ = AND 0= IF 2DROP 0 EXIT THEN
  OVER C@ 80 U< IF 2DROP 0 EXIT THEN
  RSA-N OVER 4 / DUP >R BYTES>N  SIG @ SIG# @ RSA-S R@ BYTES>N
  RSA-N @ RSA-E @ AND 1 AND  RSA-E @ 2 U< 0= AND 0= IF R> DROP 0 EXIT THEN
  RSA-N R> MODULUS!  RSA-S BELOW? 0= IF 0 EXIT THEN
  RSA-S DUP TO-M  RSA-S RSA-E 20 RSA-M M^  RSA-M DUP FROM-M
  RSA# @ FOR RSA-M R@ 1- + C@ RSA-EM RSA# @ + R@ - C! NEXT -1 ;
CREATE SHA-ID 30 C, 31 C, 30 C, D C, 6 C, 9 C, 60 C, 86 C, 48 C, 1 C, 65 C, 3 C, 4 C, 2 C, 1 C, 5 C, 0 C, 4 C, 20 C,
: RSA-PKCS1? ( modulus u exponent u signature u hash u bits -- ok? ) \ make what must come out, and compare all of it
  RSA-OPEN DUP IF DROP
    RSA-X RSA# @ FOR FF OVER C! 1+ NEXT DROP  1 RSA-X 0 OVER C! 1+ C!
    RSA-X RSA# @ + MSG# @ -  MSG @ OVER MSG# @ BYTES              ( where the hash is )
    13 -  SHA-ID OVER 13 BYTES  MSG# @ 11 + OVER 1+ C!  MSG# @ 4 RSHIFT 1- OVER E + C!  MSG# @ OVER 12 + C!
    1- 0 SWAP C!  RSA-X RSA-EM RSA# @ EQUAL? THEN ;
CREATE MGF-N 4 ALLOT   CREATE MGF-T 40 ALLOT
: RSA-PSS? ( modulus u exponent u signature u hash u bits -- ok? ) \ the salt as long as the hash, as TLS wants it
  RSA-OPEN 0= IF 0 EXIT THEN
  RSA-EM RSA# @ + 1- C@ BC =  RSA-EM C@ 80 U< AND 0= IF 0 EXIT THEN
  RSA# @ MSG# @ - 1-  0                                           ( bytes-before-the-hash i )
  BEGIN 2DUP MSG# @ * > WHILE           \ MGF1: XOR them with sums of the hash and a number
    DUP MGF-N NET!  MSG# @ 3 LSHIFT HASH[  OVER RSA-EM + MSG# @ HASH  MGF-N 4 HASH  MGF-T ]HASH
    2DUP MSG# @ * - MSG# @ MIN FOR
      MGF-T R@ 1- + C@  OVER MSG# @ * RSA-EM + R@ 1- +  DUP >R C@ XOR R> C! NEXT
    1+ REPEAT DROP
  RSA-EM C@ 7F AND RSA-EM C!
  DUP MSG# @ - 1- 0 OVER FOR RSA-EM R@ 1- + C@ OR NEXT             ( before zeros sum )
  SWAP RSA-EM + C@ 1 XOR OR 0=  SWAP RSA-EM +                      ( ok? hash )
  MSG# @ 3 LSHIFT HASH[  M-ZERO 8 HASH  MSG @ MSG# @ HASH  DUP MSG# @ - MSG# @ HASH  MGF-T ]HASH
  MGF-T MSG# @ EQUAL? AND ;
