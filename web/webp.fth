\ webp.fth: WebP pictures to pixels, those with loss (their waves are in vp8.fth) and those without, with holes too; of moving
\ ones the first. RFC 9649. After gzip.fth (its bits), png.fth, jpeg.fth (WIDER), gif.fth (the place in the whole) and vp8.fth.
\   a u WEBP-OPEN ( -- w h | 0 0 )    as PNG-OPEN; then PNG-FOR; then   to WEBP-DRAW ( -- ok? )
\ All the pixels are in SPARE: 1.5 bytes each with loss, and 1 for holes, which take 4 or 8 while they are unpacked; 4 or 8 without.
HEX  NATIVE-ON
\ --- codes as those of gzip, but the tables are for 8 bits at most, or less: there may be thousands of trees ---
\ A tree: which bits to look up; for them symbol * 10 + length, F: longer than 8; then, as LONG-CODE wants them, counts and symbols
BENCH CONSTANT L-LENS   L-LENS A00 + CONSTANT L-COUNTS   L-COUNTS 40 + CONSTANT L-CODES   L-CODES 40 + CONSTANT L-PLACES
VARIABLE L-TREE   VARIABLE L-MOST             \ the longest code
: L-RARE   ( tree -- a ) DUP @ 2 + 4 * + ;    \ its counts
: L-PLUS1  ( length table -- n ) SWAP 4 * + DUP @ 1 ROT +! ;
: L-ONLY   ( n -- tree ) \ one symbol: it takes no bits
  8 SPARE, SWAP FOR L-LENS R@ 1- + C@ IF R@ 1- 4 LSHIFT OVER 4 + ! THEN NEXT 0 OVER ! ;
: L-CODE!  ( symbol length -- )
  DUP L-PLACES L-PLUS1  L-MOST @ 8 > IF 4 * L-TREE @ L-RARE + 40 + >R OVER R> ! ELSE DROP THEN         ( symbol length )
  DUP L-CODES L-PLUS1  OVER 8 > IF 2DROP DROP EXIT THEN
  OVER FLIPPED >R  DUP >R SWAP 4 LSHIFT OR  1 R> LSHIFT R>                                             ( entry step i )
  BEGIN DUP L-TREE @ @ > 0= WHILE >R OVER R@ 4 * L-TREE @ + 4 + ! R> OVER + REPEAT 2DROP DROP ;
: L-TREE!  ( n -- tree ) \ from n lengths at L-LENS
  L-COUNTS 40 ZEROS  DUP FOR L-LENS R@ 1- + C@ 4 * L-COUNTS + 1 SWAP +! NEXT  0 L-COUNTS !  0 L-MOST !
  0 0 F FOR  F R@ - 4 * L-COUNTS + @ >R  R@ + SWAP R> + 2* SWAP                                       ( n code place )
    10 R@ - 4 * 2DUP L-PLACES + !  >R OVER R@ L-CODES + !  R> L-COUNTS + @ IF 10 R@ - L-MOST ! THEN NEXT
  L-COUNTS 3C + @ DUP >R + 1 = IF R> 2DROP L-ONLY EXIT THEN  R> + 8000 = SURE                         ( n )
  1 L-MOST @ 8 MIN LSHIFT  DUP 4 * 4 +  L-MOST @ 8 > IF 40 + 0 F FOR R@ 4 * L-COUNTS + @ + NEXT 4 * + THEN  SPARE, L-TREE !
  DUP 1- L-TREE @ !  FOR F L-TREE @ R@ 4 * + ! NEXT  L-MOST @ 8 > IF L-COUNTS L-TREE @ L-RARE 10 CELLS+ 2DROP THEN
  0 BEGIN 2DUP > WHILE DUP L-LENS + C@ ?DUP IF OVER SWAP L-CODE! THEN 1+ REPEAT 2DROP  L-TREE @ ;
: L-SYMBOL ( tree -- symbol )
  DUP @ Z-PEEK AND 4 * OVER + 4 + @  DUP F AND DUP F = IF 2DROP L-RARE 1000 - LONG-CODE EXIT THEN
  Z-PASS  4 RSHIFT NIP ;

\ --- a tree in the file: one or two symbols, or the lengths of all codes, which are packed themselves ---
CREATE L-ORDER H, 11120001020304051006070809 H, 0A0B0C0D0E0F
VARIABLE L-N   VARIABLE L-I   VARIABLE L-LAST \ so many lengths; so many are there; the last that is not 0
: L-HAS    ( symbol -- ) DUP L-N @ < SURE  1 SWAP L-LENS + C! ;
: L-SAME   ( length n -- ) DUP L-I @ + L-N @ > 0= SURE  FOR DUP L-LENS L-I @ + C!  1 L-I +! NEXT DROP ;
: L-LENGTHS ( -- )
  L-LENS 14 ZEROS  4 Z-TAKE 4 + DUP FOR DUP R@ - L-ORDER + C@ 3 Z-BITS> SWAP L-LENS + C! NEXT DROP
  SPARE @  13 L-TREE!                                                                                 ( old tree )
  1 Z-BITS> IF 3 Z-TAKE 2* 2 + Z-BITS> 2 + DUP L-N @ > 0= SURE ELSE L-N @ THEN  L-LENS L-N @ ZEROS  0 L-I !  8 L-LAST !
  FOR L-I @ L-N @ < IF DUP L-SYMBOL
    DUP 10 < IF DUP IF DUP L-LAST ! THEN 1 L-SAME ELSE
    DUP 10 = IF DROP L-LAST @ 2 Z-BITS> 3 + L-SAME ELSE
    11 = IF 0 3 Z-BITS> 3 + ELSE 0 7 Z-BITS> B + THEN L-SAME THEN THEN THEN NEXT  DROP SPARE ! ;
: L-TREE>  ( n -- tree )
  DUP L-N !  1 Z-BITS> IF L-LENS OVER ZEROS  1 Z-TAKE  1 Z-TAKE IF 8 ELSE 1 THEN Z-TAKE L-HAS  IF 8 Z-TAKE L-HAS THEN ELSE L-LENGTHS THEN  L-TREE! ;

\ --- pixels, A R G B: one by one, or again some of those before, or one of those that were used lately ---
CREATE L-NEAR \ distances to pixels nearby: how many rows, and 8 less how many to the left
H, 1807171928062729161A262A38053739151B363A252B48044749141C353B464A242C58454B343C035759131D565A232D444C555B333D68026769121E
H, 666A222E545C434D656B323E78017779535D111F646C424E767A212F757B313F636D525E00747C414F1020626E30737D515F40727E616F50717F6070
VARIABLE L-W   VARIABLE L-H                   \ of the picture as it is packed
VARIABLE L-LINE   VARIABLE L-START   VARIABLE L-AT   VARIABLE L-END   VARIABLE L-X     \ of the one that is read now
VARIABLE L-CACHE   VARIABLE L-CACHE#          \ those used lately, and how many bits tell which
VARIABLE L-META   VARIABLE L-BLOCK   VARIABLE L-GROUPS   VARIABLE L-GROUP   VARIABLE L-MOVED?   \ squares may have trees of their own: 5 in a group
: L-SOME   ( n bits -- n' ) 1 OVER LSHIFT 1- ROT + SWAP RSHIFT ;                    \ squares for n pixels
: L-SQUARES ( bits -- w h ) L-W @ OVER L-SOME SWAP L-H @ SWAP L-SOME ;
: L-WHERE  ( -- x y ) L-AT @ L-START @ - 2 RSHIFT L-LINE @ U/MOD ;
: L-GROUP! ( -- )
  0 L-MOVED? !  L-META @ IF L-WHERE L-BLOCK @ RSHIFT L-W @ L-BLOCK @ L-SOME * SWAP L-BLOCK @ RSHIFT + 4 * L-META @ + @ 8 RSHIFT FFFF AND ELSE 0 THEN
  14 * L-GROUPS @ + L-GROUP ! ;
: L-KEEP   ( pixel -- ) DUP 1E35A7BD * 20 L-CACHE# @ - RSHIFT 4 * L-CACHE @ + ! ;
: L-PUT    ( pixel -- ) L-CACHE# @ IF DUP L-KEEP THEN  L-AT @ !  4 L-AT +!  1 L-X +!  L-X @ L-LINE @ = IF 0 L-X ! THEN ;
: L-NUMBER ( symbol -- n ) DUP 4 < IF 1+ EXIT THEN  2 - DUP 1 RSHIFT >R 1 AND 2 + R@ LSHIFT R> Z-BITS> + 1+ ;
: L-FAR    ( n -- distance ) DUP 78 > IF 78 - EXIT THEN  1- L-NEAR + C@ DUP 4 RSHIFT L-LINE @ * SWAP F AND - 8 + 1 MAX ;
: L-COPY   ( symbol -- )
  L-NUMBER  L-GROUP @ 10 + @ L-SYMBOL L-NUMBER L-FAR                                                  ( n distance )
  DUP L-AT @ L-START @ - 2 RSHIFT > 0= SURE  OVER L-END @ L-AT @ - 2 RSHIFT > 0= SURE
  4 * L-AT @ SWAP -  L-AT @ ROT  L-AT @ >R CELLS+ L-AT ! DROP  R>
  L-CACHE# @ IF BEGIN DUP L-AT @ < WHILE DUP @ L-KEEP 4 + REPEAT THEN DROP  -1 L-MOVED? !  L-WHERE DROP L-X ! ;
: L-ONE    ( green -- ) 8 LSHIFT  L-GROUP @ 4 + @ L-SYMBOL 10 LSHIFT OR  L-GROUP @ 8 + @ L-SYMBOL OR  L-GROUP @ C + @ L-SYMBOL 18 LSHIFT OR  L-PUT ;
: L-GROUPS> ( -- ) \ all trees
  1  L-META @ IF L-META @ L-BLOCK @ L-SQUARES * FOR DUP >R @ 8 RSHIFT FFFF AND 1+ MAX R> 4 + NEXT DROP THEN                      ( groups )
  DUP 14 * SPARE, DUP L-GROUPS ! SWAP FOR
    118 L-CACHE# @ IF 1 L-CACHE# @ LSHIFT + THEN L-TREE> OVER ! 4 +  3 FOR 100 L-TREE> OVER ! 4 + NEXT  28 L-TREE> OVER ! 4 + NEXT DROP ;
: L-READ   ( w h bits meta -- a )
  L-META !  DUP L-CACHE# ! IF 4 L-CACHE# @ LSHIFT DUP SPARE, DUP L-CACHE ! SWAP ZEROS THEN
  OVER L-LINE !  * 4 * DUP SPARE, DUP L-START ! DUP L-AT ! + L-END !  L-GROUPS>  0 L-X !  -1 L-MOVED? !
  BEGIN L-AT @ L-END @ U< WHILE  L-AT @ 2 RSHIFT ?PAUSE
    L-MOVED? @ L-X @ -1 L-BLOCK @ LSHIFT -1 XOR AND 0= OR IF L-GROUP! THEN
    L-GROUP @ @ L-SYMBOL  DUP 100 < IF L-ONE ELSE DUP 118 < IF 100 - L-COPY ELSE 118 - 4 * L-CACHE @ + @ L-PUT THEN THEN REPEAT
  L-START @ ;
: L-CACHE> ( -- bits ) 1 Z-BITS> DUP IF DROP 4 Z-TAKE DUP 1- B U< SURE THEN ;
: L-SMALL  ( w h -- a ) L-CACHE> 0 L-READ ;   \ a picture that says something about the squares of the large one
: L-LARGE  ( -- a )
  L-CACHE>  1 Z-BITS> IF 3 Z-TAKE 2 + DUP L-SQUARES L-SMALL SWAP L-BLOCK ! ELSE 0 THEN  >R L-W @ L-H @ ROT R> L-READ ;

\ --- what was done to the pixels before, and has to be undone, the last one first ---
CREATE L-DONE 40 ALLOT   VARIABLE L-DONE#   VARIABLE L-SEEN                       \ up to 4: kind, bits, a picture, the width
: L-PLUS   ( p q -- p+q ) 2DUP FF00FF AND SWAP FF00FF AND + FF00FF AND >R  FF00FF00 AND SWAP FF00FF00 AND + FF00FF00 AND R> OR ;
: L-COLORS> ( -- bits a ) \ up to 100 colors, each less the one before; if they are few several are in a pixel
  8 Z-BITS> 1+ DUP 1 L-SMALL  400 SPARE, DUP 400 ZEROS DUP L-TREE !                                     ( n from to )
  0 L-LAST !  ROT DUP >R FOR OVER @ L-LAST @ L-PLUS DUP L-LAST ! OVER !  4 + SWAP 4 + SWAP NEXT 2DROP
  R> DUP 3 < IF DROP 3 ELSE DUP 5 < IF DROP 2 ELSE 11 < 1 AND THEN THEN  L-TREE @ ;
: L-DONE>  ( -- ) \ one of them
  2 Z-TAKE  1 OVER LSHIFT DUP L-SEEN @ AND 0= SURE L-SEEN +!                                            ( kind )
  DUP 2 < IF 3 Z-TAKE 2 + DUP L-SQUARES L-SMALL ELSE DUP 2 = IF 0 0 ELSE L-COLORS> THEN THEN            ( kind bits a )
  L-DONE# @ 10 * L-DONE +  >R  R@ 8 + !  R@ 4 + !  DUP R@ !  L-W @ R> C + !  1 L-DONE# +!
  3 = IF L-W @ L-DONE# @ 1- 10 * L-DONE + 4 + @ L-SOME L-W ! THEN ;
VARIABLE L-PIXELS   VARIABLE L-P   VARIABLE L-UP   VARIABLE L-BITS                \ all; the one at hand; bytes in a row; of the squares
VARIABLE L-A   VARIABLE L-B   VARIABLE L-C   VARIABLE L-BY
: L-LEFT   ( -- p ) L-P @ 4 - @ ;        : L-ABOVE  ( -- p ) L-P @ L-UP @ - @ ;
: L-CORNER ( -- p ) L-P @ L-UP @ - 4 - @ ;   : L-NEXT ( -- p ) L-P @ L-UP @ - 4 + @ ;
: L-MEAN   ( p q -- r ) 2DUP AND >R XOR FEFEFEFE AND 1 RSHIFT R> + ;
: L-COLOR  ( v -- c ) @ L-BY @ RSHIFT FF AND ;
: L-EACH   ( xt -- p ) 18 L-BY !  0 4 FOR 8 LSHIFT OVER EXECUTE OR  -8 L-BY +! NEXT NIP ;
: L-SLOPE  ( -- c ) L-A L-COLOR L-B L-COLOR + L-C L-COLOR - V-CLIP ;
: L-HALF   ( -- c ) L-A L-COLOR DUP L-C L-COLOR - DUP 0< - 80000000 + 1 RSHIFT 40000000 - + V-CLIP ;
: L-G0 ( -- p ) FF000000 ;   : L-G5 ( -- p ) L-LEFT L-NEXT L-MEAN L-ABOVE L-MEAN ;   : L-G6 ( -- p ) L-LEFT L-CORNER L-MEAN ;
: L-G7 ( -- p ) L-LEFT L-ABOVE L-MEAN ;   : L-G8 ( -- p ) L-CORNER L-ABOVE L-MEAN ;   : L-G9 ( -- p ) L-ABOVE L-NEXT L-MEAN ;
: L-GA ( -- p ) L-G6 L-G9 L-MEAN ;
: L-GB ( -- p ) \ left or above, whichever is nearer to left + above - corner
  L-LEFT L-A !  L-ABOVE L-B !  L-CORNER L-C !  18 L-BY !
  0 4 FOR L-B L-COLOR L-C L-COLOR - ABS + L-A L-COLOR L-C L-COLOR - ABS -  -8 L-BY +! NEXT  0< IF L-A ELSE L-B THEN @ ;
: L-GC ( -- p ) L-LEFT L-A !  L-ABOVE L-B !  L-CORNER L-C !  ['] L-SLOPE L-EACH ;
: L-GD ( -- p ) L-G7 L-A !  L-CORNER L-C !  ['] L-HALF L-EACH ;
CREATE L-WAYS ' L-G0 , ' L-LEFT , ' L-ABOVE , ' L-NEXT , ' L-CORNER , ' L-G5 , ' L-G6 , ' L-G7 , ' L-G8 , ' L-G9 , ' L-GA , ' L-GB , ' L-GC , ' L-GD , ' L-G0 , ' L-G0 ,
: L-GUESSED ( xt n -- ) FOR DUP EXECUTE L-P @ @ L-PLUS L-P @ !  4 L-P +! NEXT DROP ;
: L-BY-WAY ( square n -- ) SWAP 8 RSHIFT F AND 4 * L-WAYS + @ SWAP L-GUESSED ;
: L-SIGNED ( n -- n' ) FF AND 80 XOR 80 - ;
: L-TINTED ( square n -- ) \ red and blue were made less by some of the green, blue by some of the red
  OVER L-SIGNED L-A !  OVER 8 RSHIFT L-SIGNED L-B !  SWAP 10 RSHIFT L-SIGNED L-C !
  FOR L-P @ @ DUP 8 RSHIFT L-SIGNED  2DUP L-A @ * 5 RSHIFT SWAP 10 RSHIFT + FF AND                    ( p green red )
    SWAP L-B @ * 5 RSHIFT  OVER L-SIGNED L-C @ * 5 RSHIFT +  ROT DUP >R + FF AND                      ( red blue ; p )
    SWAP 10 LSHIFT OR  R> FF00FF00 AND OR  L-P @ !  4 L-P +! NEXT ;
VARIABLE L-DO
: L-ALONG  ( squares y -- squares ) \ the rest of that row, those in a square together: ( square n -- )
  L-BITS @ RSHIFT L-LINE @ L-BITS @ L-SOME * 4 * OVER +
  BEGIN L-X @ L-LINE @ < WHILE  DUP L-X @ L-BITS @ RSHIFT 4 * + @
    1 L-BITS @ LSHIFT  L-X @ OVER 1- AND -  L-LINE @ L-X @ - MIN  DUP L-X +!  L-DO @ EXECUTE REPEAT DROP ;
: L-WAY    ( squares -- )
  ['] L-BY-WAY L-DO !  ['] L-G0 1 L-GUESSED  ['] L-LEFT L-LINE @ 1- L-GUESSED
  L-H @ 1- FOR ['] L-ABOVE 1 L-GUESSED  1 L-X !  L-H @ R@ - L-ALONG PAUSE NEXT DROP ;
: L-TINT   ( squares -- ) ['] L-TINTED L-DO !  L-H @ FOR 0 L-X !  L-H @ R@ - L-ALONG PAUSE NEXT DROP ;
: L-GREEN  ( -- ) L-LINE @ L-H @ * FOR R@ ?PAUSE  L-P @ @ DUP 8 RSHIFT FF AND 10001 * OVER FF00FF AND + FF00FF AND SWAP FF00FF00 AND OR L-P @ ! 4 L-P +! NEXT ;
: L-BY#    ( colors -- ) \ pixels are numbers of colors
  L-BITS @ IF L-LINE @ L-H @ * 4 * SPARE, L-PIXELS ! THEN  L-PIXELS @                                 ( colors to )
  1 8 L-BITS @ RSHIFT LSHIFT 1- L-A !
  L-H @ FOR  L-LINE @ FOR  L-LINE @ R@ - 1 L-BITS @ LSHIFT 1- AND 0= IF L-P @ @ 8 RSHIFT FF AND L-B ! 4 L-P +! THEN
    OVER L-B @ L-A @ AND 4 * + @ OVER ! 4 +  L-B @ 8 L-BITS @ RSHIFT RSHIFT L-B ! NEXT PAUSE NEXT 2DROP ;
: L-UNDO   ( done -- )
  L-PIXELS @ L-P !  DUP C + @ DUP L-LINE ! 4 * L-UP !  DUP 4 + @ L-BITS !  DUP 8 + @ SWAP @           ( a kind )
  DUP 0= IF DROP L-WAY EXIT THEN  1- DUP 0= IF DROP L-TINT EXIT THEN  1- IF L-BY# ELSE DROP L-GREEN THEN ;
: L-ALL    ( w h -- ) \ to L-PIXELS
  L-H ! L-W !  0 L-SEEN !  0 L-DONE# !  BEGIN 1 Z-BITS> WHILE L-DONE> REPEAT
  L-LARGE L-PIXELS !  BEGIN L-DONE# @ WHILE -1 L-DONE# +!  L-DONE# @ 10 * L-DONE + L-UNDO REPEAT ;

NATIVE-OFF   \ what is not done for each pixel need not be fast, but small
\ --- the file: RIFF, length, WEBP, then parts: 4 letters, length, data, a byte more if that is odd ---
VARIABLE W-DATA   VARIABLE W-DATA#   VARIABLE W-LOSS?                \ the pixels
VARIABLE W-HOLES   VARIABLE W-HOLES#   VARIABLE W-CLEAR?            \ how clear each one is, if there is loss; if there is none: are there holes?
: L-SIZE   ( a u -- w h )
  5 > SURE  COUNT 2F = SURE  @ DUP 1D RSHIFT 0= SURE  DUP 1C RSHIFT W-CLEAR? !  DUP 3FFF AND 1+ SWAP E RSHIFT 3FFF AND 1+ ;
: W-THREE  ( a -- n ) @ FFFFFF AND ;
: W-PARTS  ( -- ) \ up to the first pixels
  BEGIN 8 G-NEXT DUP @ SWAP 4 + @  DUP 0< 0= SURE  PNG-END @ PNG> @ - MIN  PNG> @ OVER 1+ -2 AND PNG> +!   ( name u a )
    ROT DUP 58385056 = IF DROP SWAP 9 > SURE  DUP 4 + W-THREE 1+ PNG-W !  7 + W-THREE 1+ PNG-H ! ELSE
    DUP 464D4E41 = IF DROP SWAP F > SURE  DUP W-THREE 2* GIF-X !  DUP 3 + W-THREE 2* GIF-Y !  10 + PNG> ! ELSE
    DUP 48504C41 = IF DROP W-HOLES !  W-HOLES# ! ELSE
    DUP 20385056 = OVER 4C385056 = OR IF 20385056 = W-LOSS? !  W-DATA !  W-DATA# ! EXIT THEN
    2DROP DROP THEN THEN THEN AGAIN ;
: W-HEAD   ( -- )
  C G-NEXT 8 + NUM4 57454250 = SURE  0 PNG-W !  0 PNG-H !  0 GIF-X !  0 GIF-Y !  0 W-HOLES !
  W-PARTS  W-DATA @ W-DATA# @ W-LOSS? @ IF VP8-SIZE ELSE L-SIZE THEN  GIF-H !  GIF-W !
  PNG-W @ 0= IF GIF-W @ PNG-W !  GIF-H @ PNG-H ! THEN
  PNG-W @ 4001 < PNG-H @ 4001 < AND 0= IF S" a picture that is too large" COMPLAIN THEN
  GIF-X @ GIF-W @ + PNG-W @ > 0= GIF-Y @ GIF-H @ + PNG-H @ > 0= AND SURE ;
: WEBP-OPEN ( a u -- w h | 0 0 ) ['] W-HEAD OPENED ;

NATIVE-ON
\ --- holes of a picture with loss: a byte a pixel, maybe less what is at the left or above, maybe packed as the green of one without ---
VARIABLE W-MASK
: W-LESS   ( a n back -- a' ) L-BY !  FOR DUP L-BY @ - C@ OVER C@ + OVER C! 1+ NEXT ;
: W-SLOPE  ( a n -- a' ) FOR DUP 1- C@ OVER GIF-W @ - DUP C@ SWAP 1- C@ - + V-CLIP OVER C@ + OVER C! 1+ NEXT ;
: W-WHOLE  ( kind -- ) \ W-MASK again as it was
  DUP 0= IF DROP EXIT THEN  W-MASK @ 1+ GIF-W @ 1- 1 W-LESS                                           ( kind a )
  GIF-H @ 1- FOR 1 GIF-W @ W-LESS  OVER 3 = IF GIF-W @ 1- W-SLOPE ELSE GIF-W @ 1-  L-LAST @ W-LESS THEN NEXT 2DROP ;
: W-HOLES> ( -- )
  0 W-MASK !  W-HOLES @ 0= IF EXIT THEN  W-HOLES# @ 1 > SURE
  GIF-W @ GIF-H @ * DUP SPARE, W-MASK !  SPARE @ SWAP  W-HOLES @ 1+ W-HOLES# @ 1-                     ( old n a u )
  W-HOLES @ C@ 3 AND DUP 2 < SURE IF Z-FROM  GIF-W @ GIF-H @ L-ALL  L-PIXELS @ 1+ W-MASK @ ROT FOR OVER C@ OVER C! 1+ SWAP 4 + SWAP NEXT 2DROP
  ELSE ROT DUP >R < 0= SURE  W-MASK @ R> BYTES> THEN  SPARE !
  W-HOLES @ C@ 2 RSHIFT 3 AND  DUP 1 = IF 1 ELSE GIF-W @ THEN L-LAST !  W-WHOLE ;

\ --- rows ---
BENCH 8000 + CONSTANT W-BLUES   BENCH 10000 + CONSTANT W-REDS
: W-COLOR  ( y plane to -- ) \ half as many rows and columns: 3 parts of the nearest one and 1 of the next
  >R  OVER 1 RSHIFT V-LINE @ 1 RSHIFT * +                                                             ( y near ; to )
  SWAP DUP 1 AND IF GIF-H @ 1- < 1 AND ELSE 0= 1+ NEGATE THEN V-LINE @ 1 RSHIFT * OVER +                 ( near far )
  BENCH  GIF-W @ 1+ 1 RSHIFT FOR >R COUNT ROT COUNT 3 * ROT + 2 + 2 RSHIFT R@ C!  SWAP R> 1+ NEXT        ( .. )
  DUP 1- C@ SWAP C!  2DROP  BENCH R> WIDER ;
: W-8      ( n -- c ) DUP 4000 U< IF 6 RSHIFT EXIT THEN  0< IF 0 ELSE FF THEN ;
: W-ROW    ( y to -- ) \ Y U V to R G B
  OVER V-U @ W-BLUES W-COLOR  OVER V-V @ W-REDS W-COLOR  SWAP V-LINE @ * V-Y @ +                      ( to from )
  GIF-W @ FOR COUNT 4A85 * 8 RSHIFT  GIF-W @ R@ - DUP W-BLUES + C@ SWAP W-REDS + C@                   ( to from y u v )
    ROT 2DUP SWAP 6625 * 8 RSHIFT + 379A - W-8 >R                                                     ( to from u v y ; red )
    SWAP 3408 * 8 RSHIFT OVER SWAP - 2204 +                                                           ( .. u y green )
    ROT DUP 1913 * 8 RSHIFT ROT SWAP - W-8 8 LSHIFT R> OR >R                                          ( .. y u )
    811A * 8 RSHIFT + 4515 - W-8 10 LSHIFT R> OR FF000000 OR  ROT DUP >R ! R> 4 + SWAP NEXT 2DROP ;
: W-HOLED  ( y to -- )
  SWAP GIF-W @ * W-MASK @ + GIF-W @ FOR  2DUP C@ 18 LSHIFT SWAP @ FFFFFF AND OR FADED  ROT DUP >R ! R> 4 + SWAP 1+ NEXT 2DROP ;
: L-ROW    ( y to -- )
  SWAP GIF-W @ * 4 * L-PIXELS @ +  GIF-W @ FOR  DUP @ DUP FF00FF00 AND  OVER 10 RSHIFT FF AND OR  SWAP FF AND 10 LSHIFT OR
    W-CLEAR? @ IF FADED ELSE FF000000 OR THEN  ROT DUP >R ! R> 4 + SWAP 4 + NEXT 2DROP ;
: WEBP-ROW ( -- ) \ to PIXELS
  PIXELS PNG-W @ 4 * ZEROS  ROW-Y @ GIF-Y @ - DUP GIF-H @ U< 0= IF DROP EXIT THEN  GIF-X @ 4 * PIXELS +
  W-LOSS? @ 0= IF L-ROW EXIT THEN  2DUP W-ROW  W-MASK @ IF W-HOLED ELSE 2DROP THEN ;
: W-DRAW   ( to -- to )
  W-LOSS? @ IF W-HOLES>  W-DATA @ W-DATA# @ VP8 ELSE W-DATA @ 5 + W-DATA# @ 5 - Z-FROM  GIF-W @ GIF-H @ L-ALL THEN
  DUP ['] WEBP-ROW ROWS-TO  ALL-ROWS ;
: WEBP-DRAW ( to -- ok? ) ['] W-DRAW FINE? NIP ;
NATIVE-OFF
DECIMAL
