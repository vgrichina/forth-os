\ map.fth: a level from the WAD into the arrays of defs.fth, and where a point is in it.
HEX

\ --- records of shorts ---
VARIABLE FROM>                           \ the next short
: USHORT   ( -- u ) FROM> @ W@  2 FROM> +! ;
: SHORT    ( -- n ) FROM> @ SW@  2 FROM> +! ;
: FIXED    ( -- fixed ) SHORT 10 LSHIFT ;
: NAME8    ( -- a 8 ) FROM> @ 8  8 FROM> +! ;

VARIABLE MAPLUMP                         \ the map's name; its lumps come after it
: MAP-LUMP ( n -- a size ) MAPLUMP @ + LUMP ;
\ Make an array of the n-th lump. The word ( a -- ) reads a record into the structure at a
VARIABLE READER  VARIABLE SIZE
: RECORDS  ( n size-in-WAD size word -- array count )
  READER !  SIZE !  SWAP MAP-LUMP ROT U/  SWAP FROM> !
  DUP SIZE @ * ALLOC SWAP
  2DUP FOR DUP READER @ EXECUTE  SIZE @ + NEXT DROP ;

: >SIDE    ( n -- a ) /SIDE * SIDES @ + ;
: SIDE>SECTOR ( n -- sector | 0 ) DUP 0< IF DROP 0 ELSE >SIDE D.SECTOR @ THEN ;
: VERTEX   ( -- a ) USHORT /VERTEX * VERTEXES @ + ;

: A-VERTEX ( a -- ) FIXED OVER V.X !  FIXED SWAP V.Y ! ;
: A-SECTOR ( a -- )
  FIXED OVER S.FLOOR !  FIXED OVER S.CEIL !
  NAME8 FLAT# OVER S.FLOORPIC !  NAME8 FLAT# OVER S.CEILPIC !
  SHORT OVER S.LIGHT !  SHORT OVER S.SPECIAL !  SHORT SWAP S.TAG ! ;
: A-TEXTURE ( -- n ) NAME8 TEXTURE# MUST ;
: A-SIDE   ( a -- )
  FIXED OVER D.XOFF !  FIXED OVER D.YOFF !
  A-TEXTURE OVER D.TOP !  A-TEXTURE OVER D.BOTTOM !  A-TEXTURE OVER D.MID !
  USHORT /SECTOR * SECTORS @ + SWAP D.SECTOR ! ;
: ORDER    ( a b -- min max ) 2DUP MIN >R MAX R> SWAP ;
: BOX!     ( x1 y1 x2 y2 box -- )
  >R ROT ORDER R@ !  R@ 4 + !  ORDER R@ C + !  R> 8 + ! ;
: SLOPE    ( dx dy -- n ) OVER 0= IF 2DROP 1 EXIT THEN  DUP 0= IF NIP EXIT THEN  XOR 0< 1 AND 2 + ;
: A-LINE   ( a -- )
  >R  VERTEX DUP R@ L.V1 !  VERTEX DUP R@ L.V2 !     ( v1 v2 )
  2DUP V.X @ SWAP V.X @ - R@ L.DX !  2DUP V.Y @ SWAP V.Y @ - R@ L.DY !
  SWAP DUP V.X @ SWAP V.Y @  ROT DUP V.X @ SWAP V.Y @  R@ L.BOX BOX!
  R@ L.DX @ R@ L.DY @ SLOPE R@ L.SLOPE !
  USHORT R@ L.FLAGS !  SHORT R@ L.SPECIAL !  SHORT R@ L.TAG !
  SHORT DUP R@ L.SIDES !  SIDE>SECTOR R@ L.FRONT !
  SHORT DUP R@ L.SIDES 4 + !  SIDE>SECTOR R> L.BACK ! ;
: A-SEG    ( a -- )
  >R  VERTEX R@ G.V1 !  VERTEX R@ G.V2 !  FIXED R@ G.ANGLE !
  USHORT /LINE * LINES @ + DUP R@ G.LINE !
  USHORT 4 * 2DUP + L.SIDES @  DUP >SIDE R@ G.SIDE !  SIDE>SECTOR R@ G.FRONT !   ( line side*4 )
  OVER L.FLAGS @ 4 AND IF 4 XOR + L.SIDES @ SIDE>SECTOR R@ G.BACK ! ELSE 2DROP THEN
  FIXED R> G.OFFSET ! ;
: A-SUBSECTOR ( a -- )
  USHORT OVER SS.#SEGS !  USHORT /SEG * SEGS @ +
  DUP G.SIDE @ D.SECTOR @ ROT DUP >R SS.SECTOR !  R> SS.FIRST ! ;
: A-NODE   ( a -- )
  C FOR FIXED OVER ! 4 + NEXT  USHORT OVER !  USHORT SWAP 4 + ! ;

\ --- what is in which sector ---
CREATE AROUND 10 ALLOT                   \ top bottom left right
: WIDEN    ( box -- )
  DUP @ AROUND @ MAX AROUND !  4 + DUP @ AROUND 4 + @ MIN AROUND 4 + !
  4 + DUP @ AROUND 8 + @ MIN AROUND 8 + !  4 + @ AROUND C + @ MAX AROUND C + ! ;
: BLOCK    ( fixed origin size -- n ) >R - 17 >> 0 MAX R> 1- MIN ;
: GROUP-LINES ( sector -- ) \ its lines, the blocks around them, the middle
  >R  ZP @ R@ S.LINES !
  80000000 AROUND !  7FFFFFFF AROUND 4 + !  7FFFFFFF AROUND 8 + !  80000000 AROUND C + !
  R> LINES @ #LINES @ FOR                ( sector line )
    2DUP L.FRONT @ =  >R 2DUP L.BACK @ = R> OR IF
      DUP 4 ALLOC !  DUP L.BOX WIDEN  OVER S.#LINES 1 SWAP +!
    THEN /LINE +
  NEXT DROP >R
  AROUND @ 200000 +     BMAPORGY @ BMAPH @ BLOCK R@ S.BLOCKBOX !
  AROUND 4 + @ 200000 - BMAPORGY @ BMAPH @ BLOCK R@ S.BLOCKBOX 4 + !
  AROUND 8 + @ 200000 - BMAPORGX @ BMAPW @ BLOCK R@ S.BLOCKBOX 8 + !
  AROUND C + @ 200000 + BMAPORGX @ BMAPW @ BLOCK R@ S.BLOCKBOX C + !
  AROUND 8 + @ AROUND C + @ + 2 S/ R@ S.SX !  AROUND @ AROUND 4 + @ + 2 S/ R> S.SY ! ;

CREATE MAPNAME S" E0M0" S, ALIGN
VARIABLE SKYTEXTURE
: LOAD-MAP ( episode map -- )
  KEEP @ ZP !
  DUP GAMEMAP ! 30 + MAPNAME 3 + C!  DUP EPISODE ! 30 + MAPNAME 1+ C!
  MAPNAME 4 LUMP# MUST MAPLUMP !
  1 MAP-LUMP A U/ #THINGS ! THINGS !
  4  4 /VERTEX    ['] A-VERTEX    RECORDS #VERTEXES !   VERTEXES !
  8 1A /SECTOR    ['] A-SECTOR    RECORDS #SECTORS !    SECTORS !
  3 1E /SIDE      ['] A-SIDE      RECORDS #SIDES !      SIDES !
  2  E /LINE      ['] A-LINE      RECORDS #LINES !      LINES !
  5  C /SEG       ['] A-SEG       RECORDS #SEGS !       SEGS !
  6  4 /SUBSECTOR ['] A-SUBSECTOR RECORDS #SUBSECTORS ! SUBSECTORS !
  7 1C /NODE      ['] A-NODE      RECORDS #NODES !      NODES !
  9 MAP-LUMP DROP REJECT !
  A MAP-LUMP DROP DUP BLOCKMAP ! FROM> !
  FIXED BMAPORGX !  FIXED BMAPORGY !  SHORT BMAPW !  SHORT BMAPH !
  BMAPW @ BMAPH @ * 4 * ALLOC BLOCKLINKS !
  SECTORS @ #SECTORS @ FOR DUP GROUP-LINES /SECTOR + NEXT DROP ;

\ --- sides: 0 is the front, on the right ---
VARIABLE LDX  VARIABLE LDY
: SIDE     ( dx dy ldx ldy -- 0 | 1 ) \ of a line along ldx ldy; dx dy from its start
  LDY ! LDX !
  LDX @ 0= IF DROP LDY @ SWAP 0 > IF NEGATE THEN 0 > 1 AND EXIT THEN
  LDY @ 0= IF NIP LDX @ SWAP 0 > 0= IF NEGATE THEN 0 > 1 AND EXIT THEN
  2DUP XOR LDX @ XOR LDY @ XOR 0< IF DROP LDY @ XOR 0< 1 AND EXIT THEN
  LDX @ 10 >> F*  SWAP LDY @ 10 >> F*  < 0= 1 AND ;
: SIDE-OF  ( x y node -- 0 | 1 )
  >R R@ N.Y @ - SWAP R@ N.X @ - SWAP  R@ N.DX @ R> N.DY @ SIDE ;
: >SUBSECTOR ( n -- a ) /SUBSECTOR * SUBSECTORS @ + ;
: >NODE    ( n -- a ) /NODE * NODES @ + ;
: IN-SUBSECTOR ( x y -- subsector )
  #NODES @ 1-  BEGIN DUP 8000 AND 0= WHILE
    >NODE >R 2DUP R@ SIDE-OF 4 * R> N.KIDS + @
  REPEAT NIP NIP 7FFF AND >SUBSECTOR ;
