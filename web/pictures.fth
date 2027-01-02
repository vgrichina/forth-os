\ pictures.fth: the pictures of a page: which are wanted, where they come from, and where they are kept. After get.fth,
\ kinds.fth and paint.fth.
\   PICTURES                          at the prompt, after LAYOUT: gets all of them. Without it nothing is fetched there
\   y h PICTURE-IN ( -- f )           gets one, of this part of the page or near it; 0: there is none to get
\   y h PICTURE-NEXT ( -- f )  GET-MINE  PICTURE-DONE     the same in three steps: GET-MINE can be a task, see view.fth
\   SIZES ( -- f )                    -1, once: the size of some is known only now, so LAYOUT should be done again
\ A picture is made as large as it is shown, and drawn by paint.fth. What kinds.fth cannot read stays a gray box, and so does what
\ is damaged, too large, or would come over http into a page of https. 'GET refuses servers that have not proved their name.
HEX  NATIVE-ON
80 CONSTANT MOST-PICTURES          \ also: so many are asked for on a page
BENCH-END 3F + -40 AND CONSTANT POOL   1FF0000 POOL - CONSTANT POOL#       \ 7.6 MB
CREATE PICTURE-LIST MOST-PICTURES 40 * ALLOT   VARIABLE #PICTURES
POOL CONSTANT IMAGE-BASE
VARIABLE IMAGE-REVISION  0 IMAGE-REVISION !
: ENTRY    ( i -- e ) 40 * PICTURE-LIST + ;
: >STATE 4 + ; : >NODE 8 + ; : >ASKED C + ;          \ the entry begins with the sum of its address. State 0: to get, 1: has been tried, 2: no room for one that is only near
: >W0 10 + ; : >H0 14 + ;                            \ its own size, 0: not known. ASKED: LAYOUT of this page wants to know it
: >IMAGE-TREE 3C + ;  : >PIXELS 18 + ; : >W 1C + ; : >H 20 + ;             \ 0: none; their size
: >BOX-W 24 + ; : >MADE-FOR 28 + ; : >SEEN 2C + ;
: >BOX-H 30 + ; : >RANK 34 + ; : >DRAWN 38 + ;       \ BOX-H bit 16 marks a contain use
VARIABLE THIS-LOOK   VARIABLE THIS-PAGE   VARIABLE TRIED   VARIABLE FAILED        \ the last in a row
VARIABLE SIZES?
: NO-PICTURES ( -- ) 0 #PICTURES !  1 THIS-LOOK !  0 THIS-PAGE !  0 SIZES? ! ;   NO-PICTURES
: PAGE-NOW ( -- n ) TREE# @ ;
: ITS-BASE ( a -- a u ) \ a url at a is meant from there: from its sheet, or from the page
  #LINKED @ FOR R@ 1- LINKED# 2DUP DUP 4 + @ SWAP 8 + @ >R - R> U< IF NIP DUP C + @ SWAP 10 + @ R> DROP EXIT THEN DROP NEXT DROP
  BASE-URL BASE-URL# @ ;
\ Select the smallest candidate wide enough for the viewport, or the largest below it.
\ Width descriptors use the viewport as the default source size.
: DATA-URL? ( a u -- f ) 5 < IF DROP 0 ELSE S" data:" SAME? THEN ;
: PLACE-HOLDER? ( a u -- f ) DUP 0= IF 2DROP -1 ELSE DATA-URL? THEN ;
VARIABLE SET>   VARIABLE SET-END
VARIABLE SRCSET-BEST   VARIABLE SRCSET-TARGET   VARIABLE SRCSET-WIDTH?   VARIABLE SRCSET-ONE?
: SRCSET-C@ ( -- c ) SET> @ SET-END @ U< IF SET> @ C@ ELSE 0 THEN ;
: SRCSET-BLANKS ( -- ) BEGIN SRCSET-C@ WHITE? WHILE 1 SET> +! REPEAT ;
: SRCSET-START ( -- )
  BEGIN SRCSET-C@ DUP WHITE? SWAP 2C = OR WHILE 1 SET> +! REPEAT ;
: SRCSET-URL ( -- a u )
  SET> @ BEGIN SRCSET-C@ DUP 0= 0= SWAP WHITE? 0= AND WHILE 1 SET> +! REPEAT SET> @ OVER - ;
: SRCSET-DESCRIPTOR ( -- n )
  SRCSET-BLANKS SET> @
  BEGIN SRCSET-C@ DUP 0= 0= OVER 2C = 0= AND SWAP WHITE? 0= AND WHILE 1 SET> +! REPEAT
  SET> @ OVER -  SRCSET-BLANKS SRCSET-C@ DUP 0= SWAP 2C = OR 0= IF
    2DROP BEGIN SRCSET-C@ DUP 0= 0= SWAP 2C = 0= AND WHILE 1 SET> +! REPEAT 0 EXIT THEN
  DUP 0= IF 2DROP VW @ EXIT THEN
  P-END @ >R P> @ >R  1- 2DUP + DUP C@ SWAP P-END ! NIP SWAP P> !   ( unit )
  DUP 77 = IF 0 DIGITS-IN ELSE A-NUMBER THEN  P> @ P-END @ = 0= IF DROP 0 THEN
  R> P> ! R> P-END ! SWAP
  OVER 0 > 0= IF 2DROP 0 EXIT THEN
  DUP 77 = IF DROP -1 SRCSET-WIDTH? ! EXIT THEN
  78 = 0= IF DROP 0 EXIT THEN  13880 MIN VW @ * 3E8 / 1 MAX ;
: SRCSET-SCORE ( n -- n ) SRCSET-TARGET @ - DUP 0< IF NEGATE 40000000 + THEN ;
: FROM-SET ( a u -- a u )
  OVER + SET-END ! SET> !  -1 SRCSET-BEST ! 0 SRCSET-WIDTH? ! 0 SRCSET-ONE? !
  VW @ 1 MAX ZOOM @ 1 MAX * SRCSET-TARGET !  0 0
  BEGIN SRCSET-START SRCSET-URL DUP WHILE                    ( best best# a u )
    2DUP + 1- C@ 2C = IF
      BEGIN DUP IF 2DUP + 1- C@ 2C = ELSE 0 THEN WHILE 1- REPEAT  VW @
    ELSE SRCSET-DESCRIPTOR THEN
    DUP VW @ = IF -1 SRCSET-ONE? ! THEN
    DUP 0 > IF SRCSET-SCORE DUP SRCSET-BEST @ U< IF SRCSET-BEST ! 2SWAP ELSE DROP THEN ELSE DROP THEN 2DROP
  REPEAT 2DROP ;
: SRC-FALLBACK ( node -- a u -1 | 0 )
  S" src" ATTR-OF IF DUP IF -1 EXIT THEN 2DROP THEN 0 ;
: OWN-SRC ( node -- a u -1 | 0 )
  DUP S" srcset" ATTR-OF IF FROM-SET DUP IF
    SRCSET-WIDTH? @ 0= SRCSET-ONE? @ 0= AND IF
      VW @ SRCSET-SCORE SRCSET-BEST @ U< IF
        ROT DUP >R SRC-FALLBACK IF
          2DUP PLACE-HOLDER? 0= IF 2SWAP 2DROP R> DROP -1 EXIT THEN 2DROP
        THEN R> ROT ROT
      THEN
    THEN ROT DROP -1 EXIT
  THEN 2DROP THEN SRC-FALLBACK ;
: INLINE?  ( node -- f ) DUP 0< IF DROP 0 ELSE TAG-OF T svg = THEN ;         \ a drawing in the page itself
: BG-URL?  ( id -- a | 0 )
  DUP 0= IF EXIT THEN  LONG DUP @ DUP 2 = IF DROP EXIT THEN
  4 = IF DUP 4 + @ FOR DUP R@ 1- 4 * 8 + + @ FFFF AND LONG DUP @ 2 = IF NIP R> DROP EXIT THEN DROP NEXT THEN DROP 0 ;
: SRC-OF   ( node -- base u url u -1 | 0 ) \ node + 80000000: the picture behind it
  DUP 0< 0= IF OWN-SRC DUP IF DROP DUP IF BASE-URL BASE-URL# @ 2SWAP -1 ELSE 2DROP 0 THEN THEN EXIT THEN
  7FFFFFFF AND STYLE-OF .IMAGE + W@ BG-URL? ?DUP IF DUP 4 + @ ITS-BASE ROT DUP C + SWAP 8 + @ -1 ELSE 0 THEN ;
: SRC-SUM  ( node -- n | 0 )
  DUP INLINE? IF PLACE-OF PAGE-NOW 5F356495 * + -1 BASE-URL BASE-URL# @ CRC+ + 1 OR EXIT THEN
  SRC-OF IF >R >R -1 ROT ROT CRC+ R> R> CRC+ 1 OR ELSE 0 THEN ;
: PICTURE-OF ( node -- e | 0 ) SRC-SUM DUP IF #PICTURES @ FOR R@ 1- ENTRY 2DUP @ = IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 THEN ;
VARIABLE LEAST#
: LEAST    ( xt -- e | 0 ) \ the entry for which xt ( e -- n ) gives the smallest number; -1 does not count
  -1 LEAST# !  0 SWAP #PICTURES @ FOR R@ 1- ENTRY 2DUP SWAP EXECUTE DUP LEAST# @ U< IF LEAST# ! ROT DROP SWAP ELSE 2DROP THEN NEXT DROP ;
: LAST-SEEN ( e -- n ) >SEEN @ DUP THIS-LOOK @ = IF DROP -1 THEN ;
: ENTERED  ( node -- e | 0 ) \ also if it is a new one
  DUP PICTURE-OF ?DUP IF SWAP OVER >NODE ! EXIT THEN
  DUP SRC-SUM DUP 0= IF NIP EXIT THEN
  #PICTURES @ MOST-PICTURES < IF #PICTURES @ ENTRY 1 #PICTURES +! ELSE ['] LAST-SEEN LEAST THEN
  DUP 0= IF 2DROP EXIT THEN  DUP 40 ERASE  SWAP OVER !  SWAP OVER >NODE ! ;
: IMAGE-W >W ;
: IMAGE-SLOT ( i -- e ) ENTRY ;
: URL-KEY-AT ( id -- key | 0 )
  4 * DUP LONGS# C - U< 0= IF DROP 0 EXIT THEN
  DUP >R LONGS @ + DUP @ 2 = 0= IF R> 2DROP 0 EXIT THEN
  DUP C + SWAP 8 + @ DUP 1 LONGS# R> - C - 1+ WITHIN 0= IF 2DROP 0 EXIT THEN
  NAME-HASH 80000000 OR ;
: IMAGE-KEY ( node -- key | 0 )
  DUP 0< IF
    7FFFFFFF AND DUP #NODES @ U< 0= IF DROP 0 EXIT THEN
    DUP NODE 2 + W@ #STYLES @ U< 0= LONGS @ 0= OR IF DROP 0 EXIT THEN
    STYLE-OF .IMAGE + W@ DUP 0= IF EXIT THEN
    DUP 4 * DUP LONGS# 8 - U< 0= IF 2DROP 0 EXIT THEN
    LONGS @ + DUP @ 4 = IF
      NIP DUP 4 + @ DUP 1 9 WITHIN 0= IF 2DROP 0 EXIT THEN
      OVER 8 + OVER 4 * + LONGS @ - LONGS# U< 0= IF 2DROP 0 EXIT THEN
      FOR DUP R@ 1- 4 * 8 + + @ FFFF AND URL-KEY-AT ?DUP IF NIP R> DROP EXIT THEN NEXT DROP 0 EXIT
    THEN DROP URL-KEY-AT EXIT
  THEN
  DUP #NODES @ U< 0= IF DROP 0 EXIT THEN
  DUP TAG-OF T img = 0= IF DROP 0 EXIT THEN
  DUP S" srcset" ATTR-OF IF ROT DROP ELSE S" src" ATTR-OF 0= IF 0 EXIT THEN THEN
  NAME-HASH 7FFFFFFF AND ?DUP 0= IF 1 THEN ;
: ITS-SIZE ( node -- w h ) \ for LAYOUT
  DUP INLINE? IF PLACE-OF SVG-HERE EXIT THEN
  ENTERED DUP 0= IF 0 EXIT THEN  PAGE-NOW OVER >ASKED !  DUP >W0 @ SWAP >H0 @ ;
: ITS-PIXELS ( node -- a w h | 0 ) PICTURE-OF DUP IF DUP >PIXELS @ DUP IF SWAP DUP >W @ SWAP >H @ ELSE NIP THEN THEN ;
: BEHIND-SIZE ( node -- w h ) PICTURE-OF DUP IF DUP >W0 @ SWAP >H0 @ ELSE 0 THEN ;
' ITS-SIZE 'PICTURE !   ' ITS-PIXELS 'PIXELS !   ' BEHIND-SIZE 'OWN-SIZE !

\ --- room for pixels: the longest unseen go first, then all move together ---
: BYTES-OF ( e -- n ) DUP >PIXELS @ IF DUP >W @ SWAP >H @ * 4 * ELSE DROP 0 THEN ;
: ALL-BYTES ( -- n ) 0 #PICTURES @ FOR R@ 1- ENTRY BYTES-OF + NEXT ;
VARIABLE BEST   VARIABLE BEST#     \ the one to get, and its rank: 2: it is where we look, 1: near that
: SEEN-HAS ( e -- n ) \ those that are only near also go, if one needs room that is nearer
  DUP >PIXELS @ 0= IF DROP -1 EXIT THEN  DUP >RANK @ BEST# @ < IF >SEEN @ ELSE LAST-SEEN THEN ;
VARIABLE FLOOR-AT                  \ all below it is in order
: FROM-FLOOR ( e -- n ) >PIXELS @ DUP FLOOR-AT @ U< IF DROP -1 THEN ;
: TOGETHER ( -- a ) \ the first free place
  POOL FLOOR-AT !  BEGIN ['] FROM-FLOOR LEAST ?DUP WHILE
    DUP >PIXELS @ OVER BYTES-OF FLOOR-AT @ SWAP MOVE  FLOOR-AT @ OVER >PIXELS !  BYTES-OF FLOOR-AT +! REPEAT  FLOOR-AT @ ;
: ROOM-OF  ( bytes -- a | 0 )
  BEGIN DUP ALL-BYTES + POOL# > WHILE  ['] SEEN-HAS LEAST ?DUP IF 0 OVER >PIXELS ! 0 SWAP >STATE ! ELSE DROP 0 EXIT THEN REPEAT  DROP TOGETHER ;
NATIVE-OFF

\ --- to get one ---
VARIABLE MINE                      \ the one it is about
: OF-KIND? ( a u -- f ) \ does the path end so?
  U-QUERY @ U-PATH @ - OVER < IF 2DROP 0 ELSE U-QUERY @ OVER - SWAP SAME? THEN ;
: HOPELESS? ( -- f ) \ the address that was taken apart
  S" .avif" OF-KIND?  URL-WEB? 0= OR  PAGE-ADDRESS S" https:" ROT OVER < IF 2DROP DROP 0 ELSE SAME? THEN URL-SECURE? 0= AND OR ;
: ITS-URL  ( -- url u | 0 0 )
  MINE @ >NODE @ SRC-OF 0= IF 0 0 EXIT THEN
  2DUP DATA-URL? IF 2DROP 2DROP 0 0 EXIT THEN
  TO-HREF URL-JOIN DUP IF HOPELESS? IF 2DROP 0 0 THEN THEN ;
: BEHIND   ( -- a | 0 ) \ all behind the page but 80000 bytes, to paint in: a large picture needs much while it is made
  ASIDE DUP IF DROP LISTS @ 80003 + -4 AND THEN ;
: GET-BYTES ( url u -- a u | 0 0 ) \ behind the page and its boxes, which can be looked at meanwhile
  BEHIND DUP 0= IF NIP NIP 0 EXIT THEN  DUP PAINT-END !  URL-ROOM 2* + TEXT-TO !
  NOTE @ >R NOTE# @ >R NEW-ADDRESS# @ >R  NEW-ADDRESS PAINT-END @ URL-ROOM MOVE  0 NOTE# !
  >R PAINT-END @ URL-ROOM + R@ MOVE  PAINT-END @ URL-ROOM + R>  ['] WHAT-IS-AT CATCH
  PAINT-END @ NEW-ADDRESS URL-ROOM MOVE  R> NEW-ADDRESS# ! R> NOTE# ! R> NOTE !  0 PLAIN !  0 TEXT-TO !
  DUP STOPPED = IF THROW THEN  IF 2DROP 0 0 THEN ;
\ Capture the selected image's placements before its worker starts. For a
\ contain image, the largest fitted use can only be found after reading its aspect ratio.
100 CONSTANT USES-MAX
CREATE PICTURE-USES USES-MAX 4 * ALLOT
VARIABLE PICTURE-USE#  VARIABLE LOADER-W  VARIABLE LOADER-H
: FIT-WIDTH ( w h fit own-w own-h -- w' ) \ retain source aspect for shared bitmaps
  ROT >R U*/ R> 2 < IF MAX ELSE MIN THEN ;
VARIABLE LOADER-OWN-W  VARIABLE LOADER-OWN-H
: LOADER-WIDTH ( own-w own-h -- w )
  LOADER-OWN-H ! LOADER-OWN-W !
  PICTURE-USE# @ DUP 1 USES-MAX 1+ WITHIN 0= IF
    DROP LOADER-H @ LOADER-OWN-W @ LOADER-OWN-H @ U*/ LOADER-W @ MAX EXIT THEN
  0 SWAP FOR
    R@ 1- 4 * PICTURE-USES + @ DUP 7FFF AND SWAP DUP F RSHIFT 7FFF AND SWAP 1E RSHIFT
    LOADER-OWN-W @ LOADER-OWN-H @ FIT-WIDTH MAX
  NEXT ;
: GOOD-SIZE ( -- w h )
  PNG-W @ PNG-H @ LOADER-WIDTH WIDEST-PNG MIN PNG-W @ MIN 1 MAX
  BEGIN DUP PNG-H @ PNG-W @ U*/ 1 MAX  2DUP * 4 * POOL# 2 / > WHILE DROP 2 / 1 MAX REPEAT ;
: AS-LARGE ( -- ) \ a drawing can be made as large as its place
  MINE @ >DRAWN @ 0= IF EXIT THEN
  MINE @ >NODE @ INLINE? IF LOADER-W @ 4000 MIN LOADER-H @ ELSE
    PNG-W @ PNG-H @ LOADER-WIDTH 4000 MIN 1 MAX DUP PNG-H @ PNG-W @ U*/ THEN
  4000 MIN 1 MAX SWAP 1 MAX SWAP SVG-BOX ;
: ITS-OPEN ( a u -- w h )
  MINE @ >NODE @ DUP INLINE? IF NIP NIP DUP STYLE-AT .INK STY @ + @ S-INK !  PLACE-OF ['] SVG-DRAW 'DRAW ! SVG-HERE ELSE DROP PICTURE-OPEN THEN
  'DRAW @ ['] SVG-DRAW = MINE @ >DRAWN ! ;
: PIXELS-FROM ( a u -- )
  2DUP + 3 + -4 AND  DUP PAINT-END @ WEB-END WITHIN 0= IF DROP PAINT-END @ URL-ROOM 2* + THEN
  SPARE !  WEB-END SPARE-END !                      \ free is what is behind the page and it; it may also lie somewhere else
  ITS-OPEN 2DUP * 0= IF 2DROP EXIT THEN  MINE @ >W0 @ 0= MINE @ >ASKED @ PAGE-NOW = AND IF -1 SIZES? ! THEN  MINE @ >H0 !  MINE @ >W0 !
  MINE @ >NODE @ INLINE? IF LOADER-W @ ELSE PNG-W @ PNG-H @ LOADER-WIDTH THEN MINE @ >MADE-FOR !
  AS-LARGE GOOD-SIZE BEGIN PNG-FOR  2DUP * 4 * ROOM-OF ?DUP 0= WHILE                              \ if need be, not so fine
    2 / SWAP 2 / SWAP  2DUP * 4000 < IF 2DROP 2 MINE @ >STATE ! EXIT THEN REPEAT
  DUP PICTURE-DRAW IF PAGE-NOW MINE @ >IMAGE-TREE !  MINE @ >PIXELS !  MINE @ >H ! MINE @ >W ! ELSE DROP 2DROP THEN ;

\ data:image/...[,payload] and data:image/...;base64,payload. Decode into the
\ same bounded space behind the paint list as a fetched image. The source text
\ remains untouched. Percent escapes are decoded before any base64 encoding.
200000 CONSTANT DATA-PIC-MAX
VARIABLE DATA-PIC-AT   VARIABLE DATA-PIC>   VARIABLE DATA-PIC-END
VARIABLE DATA-PIC-READ VARIABLE DATA-PIC-LAST VARIABLE DATA-PIC-OVER
VARIABLE DATA-PIC-64  VARIABLE DATA-PIC-ACC VARIABLE DATA-PIC-BITS
VARIABLE DATA-PIC-DIGITS VARIABLE DATA-PIC-PAD
: DATA-PIC, ( c -- ) DATA-PIC> @ DATA-PIC-END @ U< IF DATA-PIC> @ C! 1 DATA-PIC> +! ELSE DROP -1 DATA-PIC-OVER ! THEN ;
: DATA-PIC-UTF ( c -- ) ['] DATA-PIC, UTF, ;
: DATA-PIC-NEXT ( -- c ) DATA-PIC-READ @ COUNT SWAP DATA-PIC-READ ! ;
: DATA-PIC-MORE? ( -- f ) DATA-PIC-READ @ DATA-PIC-LAST @ U< ;
: DATA-PIC-PERCENT? ( -- f )
  DATA-PIC-AT @ DATA-PIC> !
  BEGIN DATA-PIC-MORE? WHILE DATA-PIC-NEXT DUP 25 = IF DROP
    DATA-PIC-LAST @ DATA-PIC-READ @ - 2 < IF 0 EXIT THEN
    DATA-PIC-NEXT NYBBLE DATA-PIC-NEXT NYBBLE 2DUP OR 0< IF 2DROP 0 EXIT THEN SWAP 4 LSHIFT OR THEN DATA-PIC,
  REPEAT DATA-PIC-OVER @ 0= ;
: DATA-PIC-VALUE ( c -- n | -1 )
  DUP 41 5B WITHIN IF 41 - EXIT THEN DUP 61 7B WITHIN IF 61 - 1A + EXIT THEN
  DUP 30 3A WITHIN IF 30 - 34 + EXIT THEN DUP 2B = IF DROP 3E EXIT THEN 2F = IF 3F ELSE -1 THEN ;
: DATA-PIC-SPACE? ( c -- f ) DUP 20 = SWAP 9 E WITHIN OR ;
: DATA-PIC-BASE64? ( -- f )
  DATA-PIC> @ DATA-PIC-LAST ! DATA-PIC-AT @ DUP DATA-PIC-READ ! DATA-PIC> !
  0 DATA-PIC-ACC ! 0 DATA-PIC-BITS ! 0 DATA-PIC-DIGITS ! 0 DATA-PIC-PAD !
  BEGIN DATA-PIC-MORE? WHILE DATA-PIC-NEXT DUP DATA-PIC-SPACE? IF DROP ELSE
    DUP 3D = IF DROP 1 DATA-PIC-PAD +! ELSE
      DATA-PIC-VALUE DUP 0< DATA-PIC-PAD @ 0= 0= OR IF DROP 0 EXIT THEN
      DATA-PIC-ACC @ 6 LSHIFT OR DATA-PIC-ACC ! 1 DATA-PIC-DIGITS +! 6 DATA-PIC-BITS +!
      DATA-PIC-BITS @ 8 < 0= IF -8 DATA-PIC-BITS +! DATA-PIC-ACC @ DATA-PIC-BITS @ RSHIFT FF AND DATA-PIC, THEN THEN THEN
  REPEAT DATA-PIC-DIGITS @ 3 AND 1 = IF 0 EXIT THEN
  DATA-PIC-PAD @ DUP IF DUP 2 > IF DROP 0 EXIT THEN DATA-PIC-DIGITS @ + 3 AND 0= ELSE DROP -1 THEN DATA-PIC-OVER @ 0= AND ;
: DATA-PIC-HEADER? ( -- f )
  DATA-PIC-AT @ DATA-PIC> @ OVER -  B < IF DROP 0 EXIT THEN
  S" data:image/" SAME? 0= IF 0 EXIT THEN
  DATA-PIC> @ DATA-PIC-LAST ! DATA-PIC-AT @ B + DATA-PIC-READ !
  BEGIN DATA-PIC-MORE? WHILE DATA-PIC-NEXT 2C = IF
    DATA-PIC-READ @ 1- DATA-PIC-AT @ - 12 < IF 0 ELSE DATA-PIC-READ @ 8 - S" ;base64" SAME? THEN DATA-PIC-64 ! -1 EXIT THEN REPEAT 0 ;
: DATA-PICTURE ( a u -- )
  DUP DATA-PIC-MAX > IF 2DROP EXIT THEN BEHIND ?DUP 0= IF 2DROP EXIT THEN
  DUP PAINT-END ! DUP DATA-PIC-AT ! DUP DATA-PIC> ! DATA-PIC-MAX + WEB-END MIN DATA-PIC-END ! 0 DATA-PIC-OVER !
  2 ['] DATA-PIC-UTF DECODED DATA-PIC-OVER @ IF EXIT THEN
  DATA-PIC-HEADER? 0= IF EXIT THEN DATA-PIC-PERCENT? 0= IF EXIT THEN
  DATA-PIC-64 @ IF DATA-PIC-BASE64? 0= IF EXIT THEN THEN
  DATA-PIC-AT @ DATA-PIC> @ OVER - DUP IF PIXELS-FROM ELSE 2DROP THEN ;
: A-PICTURE ( -- )
  MINE @ >NODE @ INLINE? IF BEHIND ?DUP IF DUP PAINT-END ! 0 PIXELS-FROM THEN EXIT THEN
  MINE @ >NODE @ SRC-OF IF 2DUP DATA-URL? IF 2SWAP 2DROP DATA-PICTURE EXIT THEN 2DROP 2DROP THEN
  ITS-URL DUP 0= IF 2DROP EXIT THEN  GET-BYTES DUP IF 0 FAILED ! PIXELS-FROM ELSE 2DROP 1 FAILED +! THEN ;
: GET-MINE ( -- ) \ the network, the address that is taken apart, PNG and POOL are its alone until it ends
  ['] A-PICTURE CATCH  1 IMAGE-REVISION +!  PAINT-END @ IF WEB-END PAINT-END ! THEN
  ?DUP IF DUP STOPPED = IF 0 MINE @ >STATE !  MINE @ >NODE @ INLINE? 1+ NEGATE TRIED +! THEN THROW THEN ;               \ then it may be asked for again

\ --- which one? ---
VARIABLE 'REDRAW   ' 2DROP 'REDRAW !    \ ( y h -- ) this part of the page looks different now
VARIABLE IN-Y   VARIABLE IN-H
VARIABLE 'EACH
: EACH-OF  ( list n dy -- ) SWAP FOR OVER C@ 3 = IF 2DUP SWAP 8 + +!  2DUP >R >R DROP 'EACH @ EXECUTE R> R> THEN SWAP 20 + SWAP NEXT 2DROP ;
: EACH-PICTURE ( y h xt -- ) \ xt ( record -- ) of those to be painted there, and of what stays on the glass
  'EACH ! PAINT-LIST 0 EACH-OF
  #STUCK @ FOR R@ OVER# !  R@ STUCK-AT SWAP R@ STUCK-BY - SWAP PAINT-LIST R@ STUCK-BY EACH-OF NEXT  0 OVER# ! ;
: WANTED?  ( e w -- f )
  OVER >STATE @ DUP 0= IF DROP 2DROP -1 EXIT THEN
  DUP 2 = IF 2DROP >RANK @ 2 = EXIT THEN
  1 = ROT DUP >PIXELS @ ROT AND 0= IF 2DROP 0 EXIT THEN
  DUP >DRAWN @ 0= IF DUP >W0 @ ROT MIN SWAP THEN
  >MADE-FOR @ > ;
: CAN-GET? ( e -- f ) \ a failed network must not suppress pictures already in the page
  FAILED @ 3 < IF DROP -1 EXIT THEN >NODE @ DUP INLINE? IF DROP -1 EXIT THEN
  SRC-OF IF DATA-URL? >R 2DROP R> ELSE 0 THEN ;
: BETTER   ( e n -- ) DUP BEST# @ > IF BEST# ! BEST ! ELSE 2DROP THEN ;
: RANK     ( y h -- 1 | 2 ) OVER + IN-Y @ >  SWAP IN-Y @ IN-H @ + < AND 1 AND 1+ ;
: MAX!     ( n a -- ) DUP @ ROT MAX SWAP ! ;
: PICTURE-BOX ( record -- w h fit )
  DUP 14 + @ 4 AND IF
    DUP 2C + @ ?DUP 0= IF VW @ ZOOM @ * THEN SWAP 30 + @ 0
  ELSE DUP C + @ OVER 10 + @ ROT 14 + @ 3 AND THEN
  >R 4000 MIN 0 MAX SWAP 4000 MIN 0 MAX SWAP R> ;
: RECORD-WIDTH ( record e -- w )
  OVER 18 + @ INLINE? IF DROP PICTURE-BOX 2DROP EXIT THEN
  DUP >W0 @ DUP 0= IF 2DROP PICTURE-BOX 2DROP EXIT THEN
  >R >H0 @ >R PICTURE-BOX R> R> SWAP
  OVER 0= OVER 0= OR IF 2DROP 2DROP EXIT THEN FIT-WIDTH ;
: LOOK-AT  ( record -- ) \ it may be at several places
  DUP 18 + @ ENTERED ?DUP 0= IF DROP EXIT THEN >R
  R@ >SEEN @ THIS-LOOK @ = 0= IF THIS-LOOK @ R@ >SEEN !  0 R@ >RANK !  0 R@ >BOX-W !  0 R@ >BOX-H ! THEN
  DUP PICTURE-BOX 2 < 0= IF 10000 R@ >BOX-H @ OR R@ >BOX-H ! THEN
  R@ >BOX-H @ DUP FFFF AND ROT MAX SWAP 10000 AND OR R@ >BOX-H ! R@ >BOX-W MAX!
  DUP 8 + @ OVER 10 + @ RANK R@ >RANK MAX!
  R@ RECORD-WIDTH R@ SWAP WANTED? R@ CAN-GET? AND  R@ >BOX-W @ R@ >BOX-H @ FFFF AND MAX ZOOM @ > AND
  IF R@ R@ >RANK @ BETTER THEN R> DROP ;
: REMEMBER-USE ( record -- )
  DUP 18 + @ PICTURE-OF MINE @ = IF
    PICTURE-USE# @ DUP USES-MAX < IF
      4 * PICTURE-USES + >R PICTURE-BOX 1E LSHIFT SWAP F LSHIFT OR OR R> !
    ELSE 2DROP THEN 1 PICTURE-USE# +!
  ELSE DROP THEN ;
: LOOK-AT-UNKNOWN ( -- ) \ those without a size may have no place yet
  #PICTURES @ FOR R@ 1- ENTRY DUP >STATE @ 0= OVER >ASKED @ PAGE-NOW = AND OVER CAN-GET? AND IF
    DUP >NODE @ NODE-Y IN-Y @ IN-H @ - IN-Y @ IN-H @ 2* + WITHIN IF THIS-LOOK @ OVER >SEEN !  1 OVER >RANK !  1 BETTER ELSE DROP THEN ELSE DROP THEN NEXT ;
: ?OTHER-PAGE ( -- ) \ another page, another chance
  PAGE-NOW THIS-PAGE @ = IF EXIT THEN  PAGE-NOW THIS-PAGE !  0 TRIED ! 0 FAILED ! 0 SIZES? !
  #PICTURES @ FOR R@ 1- ENTRY DUP >PIXELS @ IF DROP ELSE 0 SWAP >STATE ! THEN NEXT ;
VARIABLE TOP-Y   VARIABLE END-Y         \ from where to where it is to be drawn again
: ITS-PLACE ( record -- )
  DUP 18 + @ PICTURE-OF MINE @ = IF DUP 8 + @ DUP TOP-Y @ MIN TOP-Y !  OVER 10 + @ + END-Y @ MAX END-Y ! THEN DROP ;
: PICTURE-NEXT ( y h -- f ) \ MINE is the one that is wanted most
  ?OTHER-PAGE  IN-H ! IN-Y !  1 THIS-LOOK +!  0 BEST# !
  TRIED @ MOST-PICTURES < 0= IF 0 EXIT THEN                                               \ enough pictures for this page
  IN-Y @ IN-H @ - IN-H @ 3 * ['] LOOK-AT EACH-PICTURE  LOOK-AT-UNKNOWN
  #PICTURES @ FOR R@ 1- ENTRY DUP >STATE @ 2 = OVER >SEEN @ THIS-LOOK @ = 0= AND IF 0 SWAP >STATE ! ELSE DROP THEN NEXT
  BEST# @ 0= IF 0 EXIT THEN
  BEST @ MINE !  MINE @ >NODE @ INLINE? 1+ TRIED +!  1 MINE @ >STATE !
  MINE @ >BOX-W @ ?DUP 0= IF VW @ ZOOM @ * THEN LOADER-W !  MINE @ >BOX-H @ FFFF AND LOADER-H !
  0 PICTURE-USE# !
  MINE @ >BOX-H @ 10000 AND MINE @ >NODE @ INLINE? 0= AND IF IN-Y @ IN-H @ - IN-H @ 3 * ['] REMEMBER-USE EACH-PICTURE THEN
  MINE @ >W0 @ ?DUP IF MINE @ >H0 @ LOADER-WIDTH ELSE LOADER-W @ THEN MINE @ >MADE-FOR !  -1 ;
: PICTURE-DONE ( -- ) \ it is drawn, where we look or near it
  7FFFFFFF TOP-Y !  0 END-Y !  IN-Y @ IN-H @ - IN-H @ 3 * ['] ITS-PLACE EACH-PICTURE
  END-Y @ TOP-Y @ - DUP 0 > MINE @ >PIXELS @ 0= 0= AND IF TOP-Y @ SWAP 'REDRAW @ EXECUTE ELSE DROP THEN ;
: PICTURE-IN ( y h -- f ) PICTURE-NEXT DUP IF GET-MINE PICTURE-DONE THEN ;
: SIZES    ( -- f ) SIZES? @ 0 SIZES? ! ;
: PICTURES ( -- )
  GIVE-WAY  NO-PICTURES HAVE-PAGE FIND-BASE  VW @ LAYOUT
  0 BEGIN DUP PAGE-H WINDOW-H MAX < WHILE  BEGIN DUP 1000 PICTURE-IN 0= UNTIL  1000 + REPEAT DROP  SIZES IF VW @ LAYOUT THEN ;
DECIMAL
