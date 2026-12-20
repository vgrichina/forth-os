\ compass.fth: NEEDLE shows a compass in 3D, for a phone held upright or flat. Its card stays
\ level as the phone tips. Needs gpu.fth and sensors.fth. A tap or a key ends it.
\ North is magnetic north; how far that is from true north depends on where you are.
HEX
\ 10000 is 1 and a whole turn. Vectors are 3 cells x y z: right, top, out of the screen
: VECTOR  CREATE 0 , 0 , 0 , ;
: 3!      ( x y z a -- ) >R R@ 8 + ! R@ 4 + ! R> ! ;
: */      ( a b c -- a*b/c ) >R 2DUP XOR R> SWAP >R >R ABS SWAP ABS UM* R> UM/MOD NIP R> 0< IF NEGATE THEN ;
: DOT     ( a b -- n ) 0 3 FOR >R OVER @ OVER @ F* R> +  ROT 4 + ROT 4 + ROT NEXT NIP NIP ;
: ALONG   ( from n to -- ) 3 FOR >R 2DUP SWAP @ F* R@ +!  SWAP 4 + SWAP R> 4 + NEXT 2DROP DROP ;  \ to += n * from
: MINUS   ( a b to -- ) 3 FOR >R OVER @ OVER @ - R@ !  4 + SWAP 4 + SWAP R> 4 + NEXT 2DROP DROP ;
: FAR     ( a -- n ) 0 3 FOR OVER @ DUP * + SWAP 4 + SWAP NEXT NIP ;     \ length squared, for small ones
VARIABLE RAD
: ROOT    ( u -- root ) RAD ! 0  10 FOR 1 R@ 1- LSHIFT OVER OR
    RAD @ OVER DUP * U< IF DROP ELSE NIP THEN NEXT ;
: UNIT    ( a -- )                   \ make it 1 long
  0 OVER 3 FOR DUP @ 4 / DUP * ROT + SWAP 4 + NEXT DROP ROOT 4 * 1 MAX
  SWAP 3 FOR 2DUP @ 10000 ROT */ OVER ! 4 + NEXT 2DROP ;
VARIABLE A'   VARIABLE B'
: TIMES   ( i j -- n ) 4 * B' @ + @  SWAP 4 * A' @ + @  F* ;
: CROSS   ( a b to -- ) >R B' ! A' !
  1 2 TIMES 2 1 TIMES -  2 0 TIMES 0 2 TIMES -  0 1 TIMES 1 0 TIMES -  R> 3! ;
: UPON    ( v up -- ) OVER >R SWAP OVER DOT NEGATE R@ ALONG R> UNIT ;    \ what of v is level, 1 long

\ --- the iron in the phone has a field of its own. Turned all around, readings lie on a
\ sphere, and its middle is that field. Here a unit is 80 nT, hex ---
30 CONSTANT #DOTS   CREATE DOTS #DOTS C * ALLOT        \ readings, each away from the others
VARIABLE DOT#   VARIABLE DOT>   VARIABLE SEEN#
VECTOR RAW   VECTOR BEFORE   VECTOR ZERO   VECTOR MEAN   VECTOR HUB   VECTOR D1
CREATE ROWS 30 ALLOT                 \ 3 equations: 3 factors and the result
\ READINGS has room for sensors that do not exist; there it stays until the phone restarts
30 READING CONSTANT HOME             \ the middle
31 READING CONSTANT RADIUS           \ 0: not known yet
VARIABLE ROUNDED                     \ how much of the sphere was seen; 100 is enough
VARIABLE SPREAD   VARIABLE PIVOT   VARIABLE ODD      \ readings in a row that do not fit
: EACH    ( xt middle -- ) DOT# @ FOR DUP R@ 1- C * DOTS + SWAP D1 MINUS  OVER EXECUTE NEXT 2DROP ;
: CELL    ( row column -- a ) SWAP 4 * + 4 * ROWS + ;
: OF      ( i -- n ) 4 * D1 + @ ;
: ADD-MEAN ( -- ) 3 FOR R@ 1- OF R@ 1- 4 * MEAN + +! NEXT ;
: ADD-FAR ( -- ) D1 FAR SPREAD +! ;
: ADD-ROWS ( -- )                    \ least squares
  D1 FAR SPREAD @ -  3 FOR R@ 1-  3 FOR DUP OF R@ 1- OF * 20 / OVER R@ 1- CELL +! NEXT
    2DUP OF * 40 / SWAP 3 CELL +! NEXT DROP ;
: LESS    ( row by -- )              \ clears the column of BY in a row
  2DUP CELL @ RAD !  DUP DUP CELL @ 1 MAX PIVOT !  0 CELL SWAP 0 CELL
  4 FOR OVER @ RAD @ PIVOT @ */ NEGATE OVER +!  4 + SWAP 4 + SWAP NEXT 2DROP ;
: ADD-MISS ( -- ) D1 FAR ROOT SPREAD @ - ABS PIVOT +! ;
: FIT     ( -- )
  DOT# @ C < IF EXIT THEN
  MEAN C ERASE ['] ADD-MEAN ZERO EACH  3 FOR MEAN R@ 1- 4 * + DUP @ DOT# @ / SWAP ! NEXT
  0 SPREAD ! ['] ADD-FAR MEAN EACH  SPREAD @ DOT# @ / SPREAD !  ROWS 30 ERASE ['] ADD-ROWS MEAN EACH
  1 0 LESS 2 0 LESS 2 1 LESS  0 0 CELL @ 1 1 CELL @ MIN 2 2 CELL @ MIN   ( least: 0 if the dots are in a plane )
  DUP 100 < IF DROP EXIT THEN  1 2 LESS 0 2 LESS 0 1 LESS
  3 FOR R@ 1- 3 CELL @ R@ 1- DUP CELL @ / R@ 1- 4 * HUB + ! NEXT
  HUB FAR SPREAD @ + DUP 180 / DOT# @ * 1 MAX  ROT 100 ROT */ 100 MIN ROUNDED !  ROOT SPREAD !
  HUB 10000 MEAN ALONG
  0 PIVOT ! ['] ADD-MISS MEAN EACH  PIVOT @ DOT# @ / C * SPREAD @ > IF 0 DOT# ! EXIT THEN   \ no sphere
  ROUNDED @ 100 = IF SPREAD @ RADIUS ! ELSE RADIUS @ ROUNDED @ 30 < OR IF EXIT THEN THEN  MEAN HOME C MOVE ;
: ALONE?  ( -- f ) -1 DOT# @ FOR DOTS R@ 1- C * + RAW D1 MINUS D1 FAR 2200 < IF DROP 0 THEN NEXT ;
: FITS?   ( -- f )                   \ as strong as it should be
  RADIUS @ DUP 0= IF DROP RAW FAR ROOT C00 < EXIT THEN  DUP 9C 2A0 WITHIN 0= IF DROP 0 EXIT THEN
  RAW HOME D1 MINUS  D1 FAR ROOT OVER - ABS 4 * > ;
: LEARN   ( -- )                     \ with every new reading of the field
  8 READING C + @ DUP SEEN# @ = IF DROP EXIT THEN SEEN# !
  RAW BEFORE C MOVE  8 READING 3@ 80 / ROT 80 / ROT 80 / ROT RAW 3!
  FITS? IF RADIUS @ IF ODD @ 2 - 0 MAX ELSE 0 THEN ODD ! ELSE 1 ODD +! THEN
  ODD @ 258 = IF 0 DOT# ! 0 RADIUS ! 0 ROUNDED ! THEN               \ after 12 seconds learn anew
  ODD @ IF EXIT THEN
  RAW BEFORE D1 MINUS D1 FAR 3800 > IF EXIT THEN                    \ a jump
  DOT# @ DUP IF DROP ALONE? ELSE DROP -1 THEN IF
    RAW DOTS DOT> @ DUP 1+ #DOTS MOD DOT> ! C * + C MOVE  DOT# @ 1+ #DOTS MIN DOT# !  FIT THEN ;

\ --- where is up, where is north: what the gyroscope says, pulled gently to the other two ---
VECTOR UP   VECTOR NORTH   VECTOR EAST   VECTOR ACC   VECTOR FIELD'   VECTOR PHI   VECTOR ERR   VECTOR TMP
VECTOR BIAS                          \ what the gyroscope says at rest, 100 times as fine as PHI
VARIABLE STARTED   VARIABLE HEADING
: TURN-BY ( v -- ) >R PHI R@ TMP CROSS  TMP 10000 R> ALONG ;
: YAW     ( -- n )                   \ from NORTH to the field, 10000 at most
  NORTH FIELD' TMP CROSS UP TMP DOT  NORTH FIELD' DOT 0< IF 0< IF -10000 ELSE 10000 THEN THEN ;
: POINT-TO ( east north -- )         \ HEADING follows
  4 FOR OVER HEADING @ COS F* OVER HEADING @ SIN F* -
    ROT ROT 2DUP HEADING @ COS F* SWAP HEADING @ SIN F* + 0< IF 4000 HEADING +! THEN
    ROT 28BE F* HEADING +! NEXT 2DROP ;
: FORWARD ( v -- n )                 \ of the way you look: over the top, or into the screen held upright
  UP 4 + @ C800 - 4 * 0 MAX 10000 MIN >R  DUP 4 + @ 10000 R@ - F*  SWAP 8 + @ R> F* - ;
: ATTITUDE ( dt -- )                 \ in 1/19200000 s
  400 / 400 MIN  3 FOR 6 READING R@ 1- 4 * + @ OVER * -4000 /  R@ 1- 4 * BIAS + @ 100 / +  R@ 1- 4 * PHI + ! NEXT DROP
  1 READING 3@ 20 * ROT 20 * ROT 20 * ROT ACC 3!  ACC UNIT
  8 READING 3@ 4 / ROT 4 / ROT 4 / ROT FIELD' 3!  HOME -20 FIELD' 3 FOR >R 2DUP SWAP @ * R@ +! SWAP 4 + SWAP R> 4 + NEXT 2DROP DROP
  STARTED @ 0= IF ACC UP C MOVE  FIELD' UP UPON  FIELD' NORTH C MOVE  BIAS C ERASE  -1 STARTED ! THEN
  FIELD' UP UPON
  UP ACC ERR CROSS  ERR 800 PHI ALONG  ERR 1000 BIAS ALONG
  ODD @ 18 < IF YAW DUP ABS 2000 < IF UP OVER 1000 F* BIAS ALONG 800 ELSE 3000 THEN F* UP SWAP PHI ALONG THEN
  UP TURN-BY UP UNIT  NORTH TURN-BY NORTH UP UPON  NORTH UP EAST CROSS
  EAST FORWARD NORTH FORWARD POINT-TO ;

\ --- the needle: a magnet on a pin, in oil that the phone takes along ---
VARIABLE Q   VARIABLE QV             \ its angle from north, to the left; how fast
VECTOR TIP   VECTOR TIPV             \ and it rocks
: ROCK    ( -- )
  Q @ NEGATE 80 /  PHI UP DOT NEGATE QV @ - 1C / +  QV +!  QV @ Q +!
  3 FOR R@ 1- 4 *  DUP ACC + @ OVER UP + @ - OVER TIP + @ - 40 /  OVER TIPV + @ 10 / -
    OVER TIPV + DUP >R +!  R> @ SWAP TIP + +! NEXT ;

\ --- shapes, built once, all corners in one pool. Each is a list of triangles ---
VARIABLE V>   VARIABLE V#   VARIABLE I>   VARIABLE POOL   VARIABLE NOW   VARIABLE SHADE   VARIABLE LIFT
: OBJECT  CREATE 14 ALLOT ;          \ triangles, how many corners, place in the pool, profile, rings
: STARTS  ( object -- ) DUP NOW ! I> @ OVER ! V> @ SWAP 8 + ! ;
: ENDS    ( -- ) I> @ NOW @ @ - 4 / NOW @ 4 + ! ;
: PAINT   ( object -- ) DUP @ SWAP 4 + @ BATCH ;
: V       ( x y u v -- )             \ a corner; SHADE is its color, LIFT its height
  V> @ >R  FLOAT R@ 10 + !  FLOAT R@ C + !  FLOAT R@ 4 + !  FLOAT R@ !  LIFT @ FLOAT R@ 8 + !
  0 R@ 14 + !  0 R@ 18 + !  SHADE @ R> 1C + !  20 V> +!  1 V# +! ;
: FULL    ( x y -- ) 8000 8000 V ;   \ where the dot is solid
: I,      ( n -- ) I> @ ! 4 I> +! ;
: QUAD    ( a b c d -- ) >R >R 2DUP I, I, R@ I, I, DROP R@ I, R> R> I, DROP ;

\ A line has soft edges and round ends: it is a dot, pulled long
VARIABLE THICK   VARIABLE NX   VARIABLE NY   VARIABLE U   VARIABLE X0   VARIABLE Y0   VARIABLE X1   VARIABLE Y1
: LONG    ( x y -- n ) 2DUP ABS SWAP ABS + C000 > IF 4 / SWAP 4 / RECURSE 4 * ELSE DUP * SWAP DUP * + ROOT THEN ;
: PAIR    ( x y u -- ) U !  2DUP NX @ + SWAP NY @ - SWAP U @ 0 V  NX @ - SWAP NY @ + SWAP U @ 10000 V ;
: LINE    ( x0 y0 x1 y1 -- )
  Y1 ! X1 ! Y0 ! X0 !  X1 @ X0 @ - Y1 @ Y0 @ - 2DUP LONG DUP 0= IF 2DROP DROP EXIT THEN
  >R THICK @ R@ */ NY !  THICK @ R> */ NX !
  3 FOR V# @ R@ 1- 2* + DUP 1+ DUP 1+ DUP 1+ QUAD NEXT
  X0 @ NX @ - Y0 @ NY @ - 0 PAIR  X0 @ Y0 @ 8000 PAIR  X1 @ Y1 @ 8000 PAIR  X1 @ NX @ + Y1 @ NY @ + 10000 PAIR ;

\ Letters: points on a grid of 5 x 9, "0" is at the bottom left, "\" at the top right. A curve runs
\ between them and is pulled by them; a point given twice is a corner; "." lifts the pen
VARIABLE SIZE   VARIABLE OX   VARIABLE OY   VARIABLE TURN        \ where they go: larger, moved, then turned
: SPOT    ( x y -- x' y' )
  SIZE @ F* OY @ + SWAP SIZE @ F* OX @ + SWAP
  2DUP TURN @ COS F* SWAP TURN @ SIN F* - >R  TURN @ SIN F* SWAP TURN @ COS F* + R> ;
CREATE P 18 ALLOT   VARIABLE P#      \ the last three points
: CURVE   ( k axis -- n ) 4 * P + >R \ k twelfths of the way from between the first two to between the others
  C OVER - DUP * R@ @ R@ 8 + @ + 2 / *  OVER C OVER - * 2* R@ 8 + @ * +
  SWAP DUP * R@ 8 + @ R> 10 + @ + 2 / * + 90 / ;
: STRETCH ( k k' -- ) >R DUP 0 CURVE SWAP 1 CURVE  R> DUP 0 CURVE SWAP 1 CURVE  LINE ;
: POINT   ( c -- )
  DUP 2E = IF DROP 0 P# ! EXIT THEN
  P 8 + P 10 MOVE  30 - 5 U/MOD 2000 * SWAP 2300 * SWAP SPOT P 14 + ! P 10 + !
  1 P# +!  P# @ 3 < IF EXIT THEN
  P 8 + @ P 10 + @ - P C + @ P 14 + @ - OR 0=  P @ P 8 + @ - P 4 + @ P C + @ - OR 0= OR
  IF 0 C STRETCH ELSE C FOR R@ 1- R@ STRETCH NEXT THEN ;
CREATE GLYPHS 80 10 * ALLOT          \ for each letter triangles, their corners, its points, its width
: GLYPH'  ( c -- a ) 10 * GLYPHS + ;
: LETTER  ( a -- ) 0 P# ! BEGIN COUNT DUP 20 > WHILE POINT REPEAT 2DROP ;
: WIDE'   ( c -- n ) DUP 3A < IF 20 = IF 3000 ELSE 8C00 THEN ELSE GLYPH' C + @ THEN ;
: SHAPES  ( a u -- )                 \ letter, points, space, ...
  OVER + SWAP BEGIN 2DUP > WHILE
    COUNT GLYPH' >R  R@ STARTS  DUP R@ 8 + !  DUP LETTER ENDS
    0 SWAP BEGIN COUNT DUP 20 > WHILE DUP 2E = IF DROP ELSE 30 - 5 MOD 2300 * ROT MAX SWAP THEN REPEAT DROP
    SWAP R> C + ! REPEAT 2DROP ;
: LETTERS ( -- )
  -1 SHADE ! 0 LIFT ! 1600 THICK !  10000 SIZE ! 0 OX ! 0 OY ! 0 TURN !
  S" 0X\40X\ 1TTZZ22 2NNX\H0044 3NNX\HFF.FFH40:: 433[[??CC 5\\XXIIM40:: 6RR\X04MI:: 7XX\\11 8X\HDX\.DH40DH " SHAPES
  S" 9::04\X?CRR oXZPNXZ A00ZZ44.@@BB E\\XX0044.DDGG G\\MM GMM\X04HHFF H00XX.44\\.DDHH I00XX " SHAPES
  S" K00XX.\\DD44 L00XX.0044 M00XXFF\\44 N00XX44\\ OX\40X\ R00XX[\HGDD.FF44 SRR\XDH40:: " SHAPES
  S" T22ZZ.XX\\ UXXD04H\\ WXX11KK33\\ " SHAPES ;
: WIDTH   ( a u -- n ) 0 SWAP FOR >R COUNT WIDE' 4800 + R> + NEXT NIP 4800 - ;
: ENGRAVE ( a u turn radius size -- ) \ on the card, its foot at the radius
  SIZE ! OY ! TURN !  2DUP WIDTH SIZE @ F* -2 / OX !
  FOR COUNT DUP GLYPH' 8 + @ LETTER  WIDE' 4800 + SIZE @ F* OX +! NEXT DROP ;

\ --- things that are round: a profile turned about the z axis. 4 cells a ring: radius, height, how
\ far the surface leans outward, color. What such a metal mirrors depends on where up and north are ---
CREATE WAY 300 ALLOT   CREATE KA 180 ALLOT   CREATE KB 180 ALLOT      \ 60 directions
VARIABLE ZA   VARIABLE ZB   VARIABLE CA   VARIABLE CB   VARIABLE LEAN
: WAY!    ( -- ) WAY 60 FOR R@ 10000 * 60 / 2DUP COS SWAP ! SIN OVER 4 + ! 8 + NEXT DROP ;
: SPUN    ( profile rings object -- )
  >R R@ STARTS  DUP R@ 10 + !  OVER R> C + !
  DUP 1- FOR V# @ R@ 1- 60 * +  60 FOR DUP R@ 1- + OVER R@ 60 MOD + OVER 60 + OVER 60 + QUAD NEXT DROP NEXT
  FOR DUP 4 + @ LIFT !  DUP C + @ SHADE !
    WAY 60 FOR 2DUP @ SWAP @ F* >R 2DUP 4 + @ SWAP @ F* R> SWAP FULL  8 + NEXT DROP
  10 + NEXT DROP ENDS ;
: FAN     ( v to -- )                \ how far v goes in each direction
  SWAP A' !  WAY 60 FOR DUP @ A' @ @ F* OVER 4 + @ A' @ 4 + @ F* +  ROT 2DUP ! 4 + NIP SWAP  8 + NEXT 2DROP ;
: MIRRORED ( n -- float ) 3F * 3FC00000 + ;       \ -1 to 1: in a picture from edge to edge
: SHEEN   ( a b object -- )          \ where it mirrors: how far that is along a, along b
  >R  OVER 8 + @ ZA !  DUP 8 + @ ZB !  KB FAN KA FAN
  R@ 8 + @ 14 +  R@ C + @  R> 10 + @ FOR
    DUP 8 + @ 2* DUP SIN LEAN ! COS DUP ZA @ F* CA ! ZB @ F* CB !
    SWAP 60 FOR
      60 R@ - 4 * KA + @ LEAN @ F* CA @ + MIRRORED OVER !
      60 R@ - 4 * KB + @ LEAN @ F* CB @ + MIRRORED OVER 4 + !  20 + NEXT
  SWAP 10 + NEXT 2DROP ;

\ --- pictures ---
VARIABLE IX   VARIABLE IY   VARIABLE IW   VARIABLE ROW>   VARIABLE STRIDE'   VARIABLE BYTES'
VARIABLE DOT   VARIABLE SKY   VARIABLE SILK
: FILL    ( xt n image -- )
  DUP .KIND @ 1 AND BYTES' !  LEVEL STRIDE' ! SWAP IW ! SWAP ROW> !
  FOR R@ 1- IY !  IW @ FOR R@ 1- IX !  DUP EXECUTE  ROW> @ IX @ BYTES' @ IF + C! ELSE 4 * + ! THEN NEXT
  STRIDE' @ ROW> +! NEXT DROP ;
: DOTTY   ( -- color )
  IW @ E0 * IX @ 2* 1+ IW @ - 100 * IY @ 2* 1+ IW @ - 100 * LONG - 2 / 80 + 0 MAX FF MIN 18 LSHIFT FFFFFF OR ;
: INSIDE  ( middle half at -- n ) @ ROT - ABS - ;
: LAMP    ( x half y half light -- n ) >R IY INSIDE >R IX INSIDE R> MIN 28 * 0 MAX R> MIN ;
: ROOM    ( -- c )                   \ a studio: x from the floor to the ceiling, y from side to side
  IX @ 20 < IF IX @ 2 / 8 + ELSE IX @ 2* 10 - THEN  6 IX @ 23 - ABS - 0 MAX 18 * +
  2F 9 2C B D0 LAMP +  2E B E 5 B0 LAMP +  FF MIN ;
: SILKY   ( -- c ) IX @ 20 - DUP * 40 + 1E00 SWAP / 38 + ;         \ brushed outward: bright across the light

\ --- the instrument ---
OBJECT BACK   OBJECT CASE   OBJECT BOWL   OBJECT CARD   OBJECT MARKS   OBJECT SHADOW   OBJECT NEEDLE'
OBJECT CAP    OBJECT GLASS  OBJECT MARK   OBJECT EIGHT  OBJECT PHONE
CREATE BACK#                         \ the room behind, and the shadow of the case
  0 , 0 , 0 , FF3C2C20 ,   C000 , 0 , 0 , FF34261A ,   14000 , 0 , 0 , FF1E150E ,   20000 , 0 , 0 , FF0A0706 ,
CREATE BOWL#
  10800 , 0 , 0 , 0 ,  FC00 , 0 , 0 , B0000000 ,   FA00 , 0 , 0 , FF000000 ,   DC00 , 0 , 0 , FF140E0A ,
  A000 , 0 , 0 , FF2A1E14 ,   0 , 0 , 0 , FF382818 ,
CREATE CASE#
  FDC0 , 0 , 3C00 , 00A8A49C ,     FC80 , 0 , 3A00 , FFA8A49C ,     FA00 , 300 , 3000 , FFB4B0A8 ,
  F700 , 600 , 1E00 , FFC8C4BC ,   F300 , 800 , 1000 , FFD0CCC4 ,   EF00 , 900 , 600 , FFD0CCC4 ,
  EB00 , 800 , -800 , FFD0CCC4 ,  E800 , 600 , -1C00 , FFC0BCB4 ,  E600 , 400 , -3000 , FF807870 ,
  E580 , 400 , 1800 , FF2C5870 ,   E400 , 500 , 800 , FF58A8D0 ,    E100 , 500 , -800 , FF58A8D0 ,
  DE00 , 300 , -1C00 , FF3C80A8 ,  DD00 , 300 , -2000 , FF000000 ,  DB00 , 300 , -2000 , 90000000 ,
  CE00 , 300 , -2000 , 0 ,
CREATE CARD#
  D600 , 0 , 2000 , 00E0E0E0 ,  D500 , 0 , 2000 , FFC8D0D0 ,  D200 , 0 , 2000 , FFC8D0D0 ,  D180 , 0 , 2000 , FF6C3410 ,
  A100 , 0 , 2000 , FF7C4014 ,  A040 , 0 , 2000 , FF985420 ,  6000 , 0 , 2000 , FFB06828 ,  0 , 0 , 2000 , FF8C5020 ,
CREATE CAP#
  1380 , 2000 , 3000 , 0068B0D8 ,  1280 , 2000 , 3000 , FF68B0D8 ,  1000 , 2300 , 2000 , FF68B0D8 ,
  800 , 2600 , 1000 , FF68B0D8 ,   0 , 2700 , 0 , FF68B0D8 ,
CREATE GLASS#
  DC00 , 1000 , 3600 , FF404040 ,  D000 , 5000 , 2C00 , FF343434 ,  B800 , 8000 , 2200 , FF242424 ,
  9000 , B000 , 1800 , FF1C1C1C ,  5800 , D000 , E00 , FF181818 ,   2000 , DC00 , 500 , FF141414 ,  0 , DD00 , 0 , FF141414 ,
: TRIANGLE ( -- ) 3 FOR V# @ R@ 1- + I, NEXT ;       \ of the next three corners
VARIABLE FROM   VARIABLE TO
: TICKS#  ( n thick from to -- )     \ n lines outward on the card
  TO ! FROM ! THICK !  10000 SIZE ! 0 OX ! 0 OY !
  DUP FOR DUP R@ 10000 * SWAP / TURN !  0 FROM @ SPOT 0 TO @ SPOT LINE NEXT DROP ;
: RAY     ( length n -- )            \ of the rose: half light, half dark
  2000 * TURN !  FROM !  10000 SIZE ! 0 OX ! 0 OY !
  2 FOR R@ 1- IF C00 C8F0E4D8 ELSE -C00 B0482410 THEN SHADE ! TO !
    TRIANGLE  0 0 SPOT FULL  0 FROM @ SPOT FULL  TO @ C00 SPOT FULL NEXT ;
: FACET   ( side tip color -- )      \ a quarter of the needle, with a soft edge
  SHADE ! TO ! FROM !  TRIANGLE  1A00 LIFT !  0 TO @ FULL  FROM @ 0 FULL  2800 LIFT !  0 0 FULL
  1A00 LIFT !  500 THICK !  0 TO @ FROM @ 0 LINE ;
: FOUR    ( x y color -- )           \ the shape of its shadow
  SHADE ! TO ! FROM !  0 TO @ FULL  FROM @ 0 FULL  0 TO @ NEGATE FULL  FROM @ NEGATE 0 FULL ;
: ON-EIGHT ( angle -- x y ) DUP SIN 5800 F*  SWAP 2* SIN 2600 F* ;
CREATE SIGN 4 ALLOT
: FIGURES ( n -- a u ) SIGN 3 + BEGIN 1- >R A U/MOD SWAP 30 + R@ C! R> OVER 0= UNTIL NIP  SIGN 3 + OVER - ;
: BUILD   ( -- )
  C0000 ROOM-FOR DUP POOL ! V> !  50000 ROOM-FOR I> !  0 V# !  WAY!  LETTERS
  BACK# 4 BACK SPUN  BOWL# 6 BOWL SPUN  CASE# 10 CASE SPUN  CARD# 8 CARD SPUN  CAP# 5 CAP SPUN  GLASS# 7 GLASS SPUN
  MARKS STARTS  80 LIFT !  4 FOR 3A00 R@ 2* 1- RAY NEXT  4 FOR 5C00 R@ 2* RAY NEXT
  FFF4ECE4 SHADE !  B4 180 C780 CD00 TICKS#  24 2C0 C000 CD00 TICKS#
  1D0 THICK !  C FOR R@ 3 MOD IF R@ 1E * FIGURES R@ 1555 * A580 1200 ENGRAVE THEN NEXT
  440 THICK !  S" E" 4000 8300 1E00 ENGRAVE  S" S" 8000 8300 1E00 ENGRAVE  S" W" C000 8300 1E00 ENGRAVE
  FF4848FF SHADE !  S" N" 0 8300 1E00 ENGRAVE  ENDS
  SHADOW STARTS  0 LIFT !  V# @ 4 FOR DUP R@ 1- + OVER R@ 3 AND + 2DUP 4 + SWAP 4 + SWAP QUAD NEXT
    DUP 1+ DUP 2 + DUP 1- QUAD  C00 6C00 70000000 FOUR  1F00 8400 0 FOUR  ENDS
  NEEDLE' STARTS  1300 7400 FF2828D8 FACET  1300 -7400 FFD8D8D8 FACET
    -1300 7400 FF2828D8 FACET  -1300 -7400 FFD8D8D8 FACET  ENDS
  MARK STARTS  900 LIFT !  FF3030F0 SHADE !  TRIANGLE  0 D800 FULL  -A00 EE00 FULL  A00 EE00 FULL
    300 THICK !  0 D800 -A00 EE00 LINE  -A00 EE00 A00 EE00 LINE  A00 EE00 0 D800 LINE  ENDS
  EIGHT STARTS  0 LIFT !  -1 SHADE !  400 THICK !  40 FOR R@ 400 * ON-EIGHT R@ 1- 400 * ON-EIGHT LINE NEXT  ENDS
  PHONE STARTS  FFF0E8E0 SHADE !  C00 THICK !  0 -900 0 900 LINE  FF483020 SHADE !  900 THICK !  0 -900 0 900 LINE  ENDS
  40 40 4 10 IMAGE DOT !  4 FOR ['] DOTTY R@ 1- DOT @ FILL NEXT
  40 40 1 1 IMAGE SKY !  ['] ROOM 0 SKY @ FILL   40 40 1 1 IMAGE SILK !  ['] SILKY 0 SILK @ FILL ;

\ --- one picture ---
CREATE RIGHT 10000 , 0 , 0 ,   CREATE TOP' 0 , 10000 , 0 ,   CREATE OUT 0 , 0 , 10000 ,
VECTOR CU   VECTOR CN   VECTOR CE   \ the card's directions
VECTOR NU   VECTOR NN   VECTOR NE   \ the needle's
VECTOR SIDE   VECTOR FALL   VECTOR SUN   VARIABLE PICTURES#   VARIABLE SHOWN   VARIABLE FOOT   VARIABLE TALL
40 BUFFER SCREEN
: COLUMN  ( x y z one i -- )         \ the eye is 3.4 in front; the middle lies a bit below the panel's
  10 * SCREEN + >R  SWAP 4B4B F* -  DUP FLOAT R@ C + !  -1C00 F* SWAP 9000 F* + FLOAT R@ 4 + !  FLOAT R> ! ;
: AXIS    ( v i -- ) >R 3@ 0 R> COLUMN ;
: STAND   ( x-axis y-axis z-axis -- ) 2 AXIS 1 AXIS 0 AXIS  0 0 0 10000 3 COLUMN  SCREEN PLACE ;
: AS-CASE ( -- ) RIGHT TOP' OUT STAND ;
: AIM     ( -- )
  UP CU C MOVE  CU 8 + DUP @ 5000 MAX SWAP ! CU UNIT                \ never from behind
  NORTH CN C MOVE  CN CU UPON  CN CU CE CROSS
  CU NU C MOVE  TIP C000 NU ALONG  NU UNIT
  NN C ERASE  Q @ 28BE F* DUP COS CN SWAP NN ALONG  SIN NEGATE CE SWAP NN ALONG  NN NU UPON  NN NU NE CROSS
  SIDE C ERASE  CN B505 SIDE ALONG  CE -B505 SIDE ALONG
  CE 8 + @ 7333 - B505 F*  CN 8 + @ 7333 + B505 F*  0 SUN 3! ;
: GLINT   ( side first -- )          \ how half of the needle mirrors; it leans by 1/12 turn
  20 * NEEDLE' 8 + @ + 14 + SWAP  DUP NE 8 + @ F* DDB3 NU 8 + @ F* + 2* LEAN !
  LEAN @ DDB3 F* NU 8 + @ - MIRRORED CA !  LEAN @ F* NE 8 + @ - NN 8 + @ + NEGATE B505 F* MIRRORED CB !
  16 FOR CA @ OVER !  CB @ OVER 10 - @ IF 180000 + THEN OVER 4 + ! 20 + NEXT DROP ;
: SAY     ( a u x foot size -- x' ) \ flat text, from x on
  TALL ! FOOT ! SWAP FOR                                             ( a x )
    OVER C@ 20 = 0= IF TALL @ 0 0 0 0 COLUMN  0 TALL @ 0 0 1 COLUMN  DUP FOOT @ 0 10000 3 COLUMN  SCREEN PLACE
      OVER C@ GLYPH' PAINT THEN
    SWAP COUNT WIDE' 4800 + TALL @ F* ROT + NEXT NIP ;
: CENTERED ( a u foot size -- ) TALL ! FOOT !  2DUP WIDTH TALL @ F* -2 /  FOOT @ TALL @ SAY DROP ;
: WIND    ( -- a u )
  S" N NEE SES SWW NW" DROP HEADING @ 1000 + FFFF AND D RSHIFT 2* +  2 OVER 1+ C@ 20 = + ;
: LETTERED ( -- )                    \ such as 237 SW. It waits for most of a degree, so as not to flicker
  HEADING @ SHOWN @ B6 * - FFFF AND DUP 7FFF > IF 10000 - THEN ABS 80 > IF
    HEADING @ FFFF AND 168 * 8000 + 10 RSHIFT 168 MOD SHOWN ! THEN
  SHOWN @ FIGURES  6F SIGN 3 + C! 1+  2DUP WIDTH 4C00 F* 1400 + LEAN !
  WIND 2DUP TO ! FROM ! WIDTH 2800 F* LEAN @ + -2 /  12000 4C00 ODD @ 18 > IF FF605850 ELSE FFFFF8F0 THEN TINT SAY
  ODD @ 18 > 0= IF FF70B8E8 TINT THEN  FROM @ TO @ ROT 1400 4C00 3000 F* - +  12000 2800 SAY DROP ;
: HINT    ( -- )
  ODD @ 18 > IF FF4040FF TINT  S" MAGNET OR METAL NEAR" -16800 1200 CENTERED EXIT THEN
  RADIUS @ IF EXIT THEN
  RIGHT 0 AXIS TOP' 1 AXIS  0 -12E00 0 10000 3 COLUMN  SCREEN PLACE
  FF40342C TINT EIGHT PAINT  FF60D0FF TINT EIGHT @ ROUNDED @ 100 MIN 40 * 100 / 12 * BATCH
  PICTURES# @ 200 * DUP SIN 2 / DUP COS SWAP SIN ( at c s ) 2DUP NEGATE SWAP 0 0 1 COLUMN  0 0 0 COLUMN
  ON-EIGHT 12E00 - 0 10000 3 COLUMN  SCREEN PLACE  -1 TINT PHONE PAINT
  FFD8D0C8 TINT  S" TURN ME LIKE THIS" -17000 1000 CENTERED ;
: PICTURE ( -- )
  06070A CLEAR  AIM  1 BLEND  DOT @ USE  POOL @ MESH
  AS-CASE SHADED BACK PAINT BOWL PAINT
  CE CN CU STAND  LIGHTMAPPED SILK @ LIGHTS  SUN ZERO CARD SHEEN CARD PAINT  SHADED MARKS PAINT
  NE 0 AXIS NN 1 AXIS ZERO 2 AXIS  FALL C ERASE  CE 1000 FALL ALONG CN -1200 FALL ALONG CU 200 FALL ALONG
    FALL 3@ 10000 3 COLUMN SCREEN PLACE  SHADOW PAINT
  NE NN NU STAND  LIGHTMAPPED SKY @ LIGHTS  8000 0 GLINT -8000 16 GLINT NEEDLE' PAINT  UP SIDE CAP SHEEN CAP PAINT
  AS-CASE  3 BLEND UP SIDE GLASS SHEEN GLASS PAINT  1 BLEND UP SIDE CASE SHEEN CASE PAINT
  SHADED MARK PAINT  LETTERED HINT  1 PICTURES# +! ;

VARIABLE SINCE
: FEEL    ( -- )                     \ one poll brings the news of all three
  ACCEL DROP 2DROP  LEARN  TICKS DUP SINCE @ - SWAP SINCE ! ATTITUDE ROCK ;
: VOYAGE  ( -- ) BEGIN FEEL PICTURE
    NEXT-SHOWN 0= IF ." The GPU hangs" CR EXIT THEN  INKEY UNTIL ;
: NEEDLE  ( -- )
  ACCEL GYRO COMPASS 2DROP 2DROP 2DROP 2DROP DROP  GPU-OPEN 0= IF ." The GPU does not start" CR EXIT THEN
  BUILD  0 STARTED ! 0 HEADING ! 0 Q ! 0 QV ! 0 DOT# ! 0 DOT> ! 0 ODD ! 0 ROUNDED ! 0 PICTURES# ! -1 SEEN# !
  TIP C ERASE  TIPV C ERASE  TICKS SINCE !  ['] VOYAGE OWN ;
