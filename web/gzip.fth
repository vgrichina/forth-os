\ gzip.fth: unpacks gzip, zlib (PNG) and raw deflate, RFC 1950 to 1952, as a stream. Memory: 32 KB for what was
\ written last, as copies reach back that far, and 11 KB of tables. Needs wpa.fth (BE@ BYTES> BLANK).
\   ' IN 'MORE !   IN ( -- a u )    the next packed piece, of any size; u is 0 at the end
\   ' OUT 'SPILL ! OUT ( a u -- )   gets what is unpacked, at most 8000 at once; before each 'MORE all there is
\   2 INFLATE                       0 raw, 1 zlib, 2 gzip, 3 zlib or raw, as servers say deflate for both
\   from u to max UNPACK ( -- u )   in memory, gzip or zlib; what is wrong is in WHY then
\ Damaged data, or more than UNPACK-MAX bytes, ends in COMPLAIN: a THROW of TROUBLE, the text in WHY.
HEX
7EB CONSTANT TROUBLE   VARIABLE WHY-AT   VARIABLE WHY#   0 WHY# !
: WHY      ( -- a u ) WHY-AT @ WHY# @ ;           \ empty if all went well
: NYBBLE  ( c -- n ) \ as DIGIT, which gpu.fth has taken for something else
  UPC 30 - DUP A U< IF EXIT THEN  7 - DUP A U< IF DROP -1 THEN ;
: COMPLAIN ( a u -- ) WHY# ! WHY-AT ! TROUBLE THROW ;
VARIABLE 'MORE   VARIABLE 'SPILL   VARIABLE UNPACK-MAX   10000000 UNPACK-MAX !

\ --- check sums ---
\ As CRC-ON of emmc.fth: the CPU has an instruction for it. ARM only; a page cannot even read that line
: ARM-CRC ( -- a u ) ARCH @ 2 = IF S" CODE CRC-ARM 28C102E1 8B010281 710022D6 54000083 F8408422 9AC24C00 17FFFFFC 310022D6 540000A0 38401422 1AC24000 710006D6 17FFFFFC 2A0003F6 ;" ELSE S" : CRC-ARM 2DROP ;" THEN ;   ARM-CRC EVALUATE
CREATE CRC-TABLE 400 ALLOT
: CRC-TABLE! ( -- ) 100 FOR R@ 1- 8 FOR DUP 1 AND IF 1 RSHIFT EDB88320 XOR ELSE 1 RSHIFT THEN NEXT CRC-TABLE R@ 1- 4 * + ! NEXT ;
CRC-TABLE!
: CRC-PLAIN ( crc a u -- crc ) FOR COUNT >R SWAP DUP R> XOR FF AND 4 * CRC-TABLE + @ SWAP 8 RSHIFT XOR SWAP NEXT DROP ;
: CRC+     ( crc a u -- crc ) ARCH @ 2 = IF CRC-ARM ELSE CRC-PLAIN THEN ;
: ADLER+   ( sum a u -- sum ) \ starts with 1; 15B0 bytes cannot overflow
  BEGIN DUP WHILE DUP 15B0 MIN DUP >R - SWAP ROT  DUP 10 RSHIFT SWAP FFFF AND ROT    ( u s2 s1 a )
    R> FOR COUNT ROT + ROT OVER + SWAP ROT NEXT ROT ROT
    FFF1 U/MOD DROP SWAP FFF1 U/MOD DROP 10 LSHIFT OR SWAP ROT REPEAT 2DROP ;

\ --- out ---
CREATE WINDOW 8000 ALLOT   VARIABLE OUT#          \ a ring; where the next byte goes
VARIABLE SPILLED   VARIABLE MEMBER#               \ up to here it was given away, and how much in all
VARIABLE ALL#   VARIABLE PACKED   VARIABLE CHECK  \ ... with other members; 0 1 2 as above; its sum
: SPILL    ( -- )
  OUT# @ SPILLED @ - ?DUP IF  DUP MEMBER# +!  DUP ALL# +!
    ALL# @ UNPACK-MAX @ > IF S" it is too large unpacked" COMPLAIN THEN  WINDOW SPILLED @ + SWAP
    PACKED @ IF 2DUP CHECK @ ROT ROT PACKED @ 1 = IF ADLER+ ELSE CRC+ THEN CHECK ! THEN
    OUT# @ SPILLED !  'SPILL @ EXECUTE PAUSE THEN
  OUT# @ 8000 = IF 0 OUT# ! 0 SPILLED ! THEN ;
: OUT-C    ( c -- ) OUT# @ DUP WINDOW + ROT SWAP C!  1+ DUP OUT# ! 8000 = IF SPILL THEN ;
: CELLS+   ( from to n -- from to ) FOR OVER @ OVER ! 4 + SWAP 4 + SWAP NEXT ;
VARIABLE FAR?                                     \ four bytes at a time? Not if they repeat sooner
: COPY     ( distance n -- )
  OVER 3 > FAR? !
  BEGIN DUP WHILE
    OVER OUT# @ SWAP - 7FFF AND  2DUP OUT# @ MAX 8000 SWAP - MIN     ( distance n from now )
    SWAP WINDOW + OVER WINDOW OUT# @ + SWAP
    FAR? @ IF DUP >R 2 RSHIFT CELLS+ R> 3 AND THEN BYTES>
    DUP OUT# +! -  OUT# @ 8000 = IF SPILL THEN
  REPEAT 2DROP ;

\ --- in, bit by bit, the lowest first ---
VARIABLE Z-AT   VARIABLE Z-END   VARIABLE PAST    \ the piece at hand; how many bytes we made up after the end
VARIABLE BITS   VARIABLE BIT#
: CUT      ( -- ) S" the packed data is cut short" COMPLAIN ;
: BYTE-IN  ( -- c )
  Z-AT @ Z-END @ = IF
    PAST @ 0= IF SPILL 'MORE @ EXECUTE OVER + Z-END ! Z-AT ! THEN
    Z-AT @ Z-END @ = IF 1 PAST +! PAST @ 4 > IF CUT THEN 0 EXIT THEN THEN
  Z-AT @ C@ 1 Z-AT +! ;
: REFILL   ( -- ) \ 18 to 1F bits in BITS. What is above BIT# there is right already or 0
  Z-END @ Z-AT @ - 4 < IF BEGIN BIT# @ 18 < WHILE BYTE-IN BIT# @ LSHIFT BITS @ OR BITS ! 8 BIT# +! REPEAT EXIT THEN
  Z-AT @ @ BIT# @ LSHIFT BITS @ OR BITS !  1F BIT# @ - 3 RSHIFT Z-AT +!  BIT# @ 18 OR BIT# ! ;
: TAKE     ( n -- bits ) DUP NEGATE BIT# +!  BITS @ 2DUP SWAP RSHIFT BITS !  1 ROT LSHIFT 1- AND ;
: BITS>    ( n -- bits ) REFILL TAKE ;            \ up to 18
\ the same for webp.fth: crypto.fth, css.fth and gpu.fth have a BITS, BITS> and TAKE of their own, and come between
: Z-FROM   ( a u -- ) OVER + Z-END ! Z-AT !  0 BITS ! 0 BIT# ! 1 PAST ! ;       \ nothing comes after it
: Z-PEEK   ( -- bits ) REFILL BITS @ ;   : Z-PASS ( n -- ) DUP NEGATE BIT# +!  BITS @ SWAP RSHIFT BITS ! ;
: Z-TAKE   ( n -- bits ) TAKE ;   : Z-BITS> ( n -- bits ) BITS> ;
: END?     ( -- f ) PAST @ 3 LSHIFT BIT# @ > ;    \ have we used what is not there?

\ --- Huffman codes. A table: for 10 bits symbol * 10 + length; how many of each length; symbols in order ---
CREATE LITERALS 14C0 ALLOT   CREATE DISTANCES 14C0 ALLOT
VARIABLE TREE   VARIABLE LENS
CREATE NEXT-CODE 40 ALLOT   CREATE PLACES 40 ALLOT
: COUNTS   ( length table -- a ) SWAP 4 * 1000 + + ;
: FLIPPED  ( code length -- code ) 0 SWAP FOR 2* OVER 1 AND OR SWAP 1 RSHIFT SWAP NEXT NIP ;
: CODE!    ( symbol length -- ) \ the next code of that length is its
  DUP 4 * PLACES + DUP @ 4 * TREE @ + 1040 + >R 1 SWAP +!  OVER R> !
  DUP 4 * NEXT-CODE + DUP @ SWAP 1 SWAP +!        ( symbol length code )
  OVER A > IF 2DROP DROP EXIT THEN
  OVER FLIPPED >R  DUP >R SWAP 4 LSHIFT OR 1 R> LSHIFT R>        ( entry step i )
  BEGIN DUP 400 < WHILE >R OVER R@ 4 * TREE @ + ! R> OVER + REPEAT 2DROP DROP ;
: TREE!    ( lengths n table any? -- ) \ any?: one code alone, of one bit, is fine, too
  >R DUP TREE ! 14C0 BLANK  SWAP LENS !           ( n )
  DUP FOR R@ 1- LENS @ + C@ TREE @ COUNTS 1 SWAP +! NEXT
  DUP 0 TREE @ COUNTS @ - DUP 0= IF R> 2DROP DROP EXIT THEN     ( n used )
  1 TREE @ COUNTS @ = R> AND >R
  1 0 0 1 BEGIN                                   ( n left code place length )
    DUP >R 4 * >R  DUP PLACES R@ + !  OVER NEXT-CODE R@ + !
    TREE @ 1000 + R> + @ DUP >R +  SWAP R@ + 2* SWAP  ROT 2* R> - DUP 0< IF S" the packed data has too many codes" COMPLAIN THEN
    ROT ROT R> 1+ DUP 10 = UNTIL 2DROP DROP
  R> 0= AND IF S" the packed data lacks codes" COMPLAIN THEN
  0 BEGIN 2DUP > WHILE DUP LENS @ + C@ ?DUP IF OVER SWAP CODE! THEN 1+ REPEAT 2DROP ;
: LONG-CODE ( table -- symbol ) \ bit by bit: for more than 10 bits, and for wrong ones
  TREE !  0 0 0 1 BEGIN                           ( code first index length )
    >R >R  SWAP BITS @ 1 AND OR  BITS @ 1 RSHIFT BITS !  -1 BIT# +!  SWAP    ( code first )
    2DUP - R> R@ TREE @ COUNTS @ >R               ( code first offset index ; length count )
    OVER R@ < IF + 4 * TREE @ + 1040 + @ R> R> 2DROP NIP NIP EXIT THEN
    NIP R@ +  ROT 2* ROT R> + 2* ROT  R> 1+ DUP 10 = UNTIL  S" the packed data has a wrong code" COMPLAIN ;
: SYMBOL   ( table -- symbol ) \ after REFILL
  DUP BITS @ 3FF AND 4 * + @ ?DUP IF NIP DUP F AND DUP NEGATE BIT# +! BITS @ SWAP RSHIFT BITS ! 4 RSHIFT
  ELSE LONG-CODE THEN ;

\ --- the three kinds of blocks ---
: BASES,   ( first "extra.." -- ) \ first value * 10 + extra bits for each
  BEGIN PARSE-NAME 1 = WHILE C@ NYBBLE 2DUP SWAP 4 LSHIFT OR , 1 SWAP LSHIFT + REPEAT 2DROP ;
CREATE LEN-BASES  3 BASES, 0 0 0 0 0 0 0 0 1 1 1 1 2 2 2 2 3 3 3 3 4 4 4 4 5 5 5 5 ..
  1020 ,    \ 258 has a code of its own
CREATE DIST-BASES 1 BASES, 0 0 0 0 1 1 2 2 3 3 4 4 5 5 6 6 7 7 8 8 9 9 A A B B C C D D ..
: VALUE>   ( symbol bases -- n ) SWAP 4 * + @ DUP 4 RSHIFT SWAP F AND TAKE + ;
: A-COPY   ( symbol -- )
  101 - DUP 1D U< 0= IF S" the packed data has a wrong length" COMPLAIN THEN  LEN-BASES VALUE>
  REFILL DISTANCES SYMBOL DUP 1E U< 0= IF S" the packed data has a wrong distance" COMPLAIN THEN  REFILL DIST-BASES VALUE>
  DUP MEMBER# @ OUT# @ + SPILLED @ - > IF S" the packed data reaches back too far" COMPLAIN THEN  SWAP COPY ;
: CODED    ( -- ) \ until symbol 100
  BEGIN REFILL LITERALS SYMBOL DUP 100 < IF OUT-C ELSE DUP 100 = IF DROP EXIT THEN A-COPY THEN AGAIN ;
: STORED   ( -- )
  BIT# @ 7 AND TAKE DROP  10 BITS> 10 BITS>  OVER FFFF XOR = 0= IF S" the packed data has a wrong block" COMPLAIN THEN
  FOR 8 BITS> OUT-C NEXT ;
CREATE LENGTHS 140 ALLOT
: FILL-WITH ( a n c -- a ) SWAP FOR 2DUP SWAP C! SWAP 1+ SWAP NEXT DROP ;
: FIXED    ( -- )
  LENGTHS 90 8 FILL-WITH 70 9 FILL-WITH 18 7 FILL-WITH 8 8 FILL-WITH DROP  LENGTHS 120 LITERALS 0 TREE!
  LENGTHS 20 5 FILL-WITH DROP LENGTHS 20 DISTANCES 0 TREE!  CODED ;
CREATE LEN-ORDER 10 C, 11 C, 12 C, 0 C, 8 C, 7 C, 9 C, 6 C, A C, 5 C, B C, 4 C, C C, 3 C, D C, 2 C, E C, 1 C, F C,
VARIABLE LIT#   VARIABLE LEN#                     \ lengths of literals, of both
: WRONG-LENGTHS S" the packed data has wrong code lengths" COMPLAIN ;
: DYNAMIC  ( -- ) \ the lengths of the codes are packed, too
  5 BITS> 101 + DUP LIT# ! 5 BITS> 1+ DUP 1E > SWAP ROT + LEN# !  LIT# @ 11E > OR IF WRONG-LENGTHS THEN
  LENGTHS 13 BLANK  LEN-ORDER 4 BITS> 4 + FOR COUNT LENGTHS + 3 BITS> SWAP C! NEXT DROP
  LENGTHS 13 DISTANCES 0 TREE!  LENGTHS 140 BLANK
  0 BEGIN DUP LEN# @ < WHILE                      ( i )
    REFILL DISTANCES SYMBOL  DUP 10 < IF OVER LENGTHS + C! 1+ ELSE
      DUP 10 = IF DROP DUP 0= IF WRONG-LENGTHS THEN DUP 1- LENGTHS + C@ 2 TAKE 3 +
      ELSE 11 = IF 0 3 TAKE 3 + ELSE 0 7 TAKE B + THEN THEN           ( i length n )
      ROT 2DUP + LEN# @ > IF WRONG-LENGTHS THEN   ( length n i )
      LENGTHS + SWAP ROT FILL-WITH LENGTHS - THEN REPEAT DROP
  LENGTHS 100 + C@ 0= IF WRONG-LENGTHS THEN
  LENGTHS LIT# @ + LEN# @ LIT# @ - DISTANCES 1 TREE!  LENGTHS LIT# @ LITERALS 1 TREE!  CODED ;
: BLOCKS   ( -- )
  BEGIN 3 BITS> DUP >R 1 RSHIFT
    DUP 0= IF DROP STORED ELSE DUP 1 = IF DROP FIXED ELSE 2 = IF DYNAMIC ELSE S" the packed data has a wrong block" COMPLAIN THEN THEN THEN
  R> 1 AND UNTIL  BIT# @ 7 AND TAKE DROP  SPILL  END? IF CUT THEN ;

\ --- what is around them ---
: ZLIB?    ( -- f ) REFILL BITS @ FFFF AND  DUP F AND 8 =  OVER 80 AND 0= AND  SWAP DUP FF AND 8 LSHIFT SWAP 8 RSHIFT OR 1F U/MOD DROP 0= AND ;
: SKIP     ( n -- ) FOR 8 BITS> DROP NEXT ;
: SKIP-TEXT ( -- ) BEGIN 8 BITS> 0= UNTIL ;
: GZIP-HEAD ( -- )
  10 BITS> 8B1F = 8 BITS> 8 = AND 0= IF S" this is not gzip" COMPLAIN THEN  8 BITS>  6 SKIP
  DUP E0 AND IF S" this is not gzip" COMPLAIN THEN  DUP 4 AND IF 10 BITS> SKIP THEN
  DUP 8 AND IF SKIP-TEXT THEN  DUP 10 AND IF SKIP-TEXT THEN  2 AND IF 2 SKIP THEN ;
: SUM?     ( n -- ) CHECK @ = END? 0= AND 0= IF S" the packed data has a wrong check sum" COMPLAIN THEN ;
: LOW-CELL ( -- n ) 10 BITS> 10 BITS> 10 LSHIFT OR ;
: HIGH-CELL ( -- n ) 0 4 FOR 8 LSHIFT 8 BITS> OR NEXT ;
: MEMBER   ( -- ) \ one, with head and sum
  0 MEMBER# !
  PACKED @ 2 = IF GZIP-HEAD -1 CHECK ! BLOCKS CHECK @ -1 XOR CHECK ! LOW-CELL SUM? MEMBER# @ CHECK ! LOW-CELL SUM? EXIT THEN
  PACKED @ 1 = IF ZLIB? 0= IF S" this is not zlib" COMPLAIN THEN 8 TAKE DROP 8 TAKE 20 AND IF S" it needs a dictionary" COMPLAIN THEN
    1 CHECK ! BLOCKS HIGH-CELL SUM? EXIT THEN
  BLOCKS ;
: INFLATE  ( kind -- )
  0 Z-AT ! 0 Z-END ! 0 PAST !  0 BITS ! 0 BIT# !  0 OUT# ! 0 SPILLED ! 0 ALL# !
  DUP 3 = IF DROP ZLIB? 1 AND THEN  PACKED !
  BEGIN MEMBER  PACKED @ 2 = IF REFILL BITS @ FF AND 1F = PAST @ 3 LSHIFT BIT# @ < AND ELSE 0 THEN 0= UNTIL ;

\ --- from memory to memory ---
VARIABLE U-FROM   VARIABLE U-FROM#   VARIABLE U-TO   VARIABLE U-TO#   VARIABLE U-GOT
: U-MORE   ( -- a u ) U-FROM @ U-FROM# @ 0 U-FROM# ! ;
: U-OUT    ( a u -- ) DUP U-GOT @ + U-TO# @ > IF S" it is larger than its room" COMPLAIN THEN
  DUP >R U-TO @ U-GOT @ + SWAP BYTES> R> U-GOT +! ;
: UNPACK-AS ( from u to max kind -- u ) \ what it got, also if it went wrong: see WHY
  >R U-TO# ! U-TO ! U-FROM# ! U-FROM !  0 U-GOT !  0 WHY# !  ['] U-MORE 'MORE !  ['] U-OUT 'SPILL !
  R> ['] INFLATE CATCH DUP IF NIP THEN  DUP TROUBLE = IF DROP ELSE THROW THEN  U-GOT @ ;
: UNPACK   ( from u to max -- u ) 2SWAP OVER C@ 1F = IF 2 ELSE 1 THEN >R 2SWAP R> UNPACK-AS ;
