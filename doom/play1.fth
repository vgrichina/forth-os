\ play1.fth: chance, thinkers and geometry: what p_tick.c, p_maputl.c and p_sight.c do.
\ Words that return a flag for "go on" end a loop by returning 0.
HEX

\ --- chance: the same 100 numbers over and over, so a game can be repeated exactly ---
: HEX, ( "digits" -- ) PARSE-NAME BEGIN DUP WHILE OVER 2 UNUMBER DROP C, STEP STEP REPEAT 2DROP ;
CREATE RNDTABLE
HEX, 00086DDCDEF1956B4BF8FE8C10424A15D32F50F29A1BCD80A1594D245F6E5530D48CD3F9164FC8321CBC34
HEX, 8CCA7844913E46B8BE5BC598E0956819B2FCB6CAB68DC50451B5F2912A27E39CC6E1C1DB5D7AAFF900AF8F
HEX, 46EF2EF6A335A36DA88702EB195C14918A4D45A64EB0ADD4A6715EA12932EF316FA4463C0225AB4B889C0B
HEX, 382A928AE549924D3D62C4876A3FC5C35660CB7165AAF7B57150FA6C07FFED81E24F6B70A667F118DFEF78
HEX, C63A3C528003B8428FE091E051CEA32D3F5AA8723B219F5F1C8B7B627DC40F46C2FD360E6DE24711A15DBA
HEX, 57F48A14347BFB1A24112E34E7E84C1FDD5425D8A5D46AC5F2622B27AFFE91BE5476DEBB8878A3ECF9
ALIGN
VARIABLE RND#                            \ place in it
VARIABLE FUN#                            \ another, for what does not change the game
: ROLL      ( a -- 0..FF ) DUP @ 1+ FF AND DUP ROT ! RNDTABLE + C@ ;
: RANDOM    ( -- 0..FF ) RND# ROLL ;
: SPREAD    ( -- n ) RANDOM RANDOM - ;
: DICE      ( n -- 1..n ) RANDOM SWAP MOD 1+ ;

\ --- thinkers: a ring of everything that does something each tic ---
CREATE THINKERS /THINKER ALLOT
VARIABLE FREED                           \ list of blocks to use again, linked at T.NEXT
: NEW       ( -- a ) \ all are as large as the largest
  FREED @ ?DUP IF DUP T.NEXT @ FREED !  DUP /MOBJ 0 FILL ELSE /MOBJ ALLOC THEN ;
: NO-THINKERS THINKERS THINKERS T.PREV !  THINKERS THINKERS T.NEXT !  0 FREED ! ;
: THINKER   ( thinker xt -- ) \ add it at the end
  OVER T.FN !  THINKERS T.PREV @  2DUP T.NEXT !  OVER T.PREV !
  THINKERS OVER T.NEXT !  THINKERS T.PREV ! ;
: RETIRE    ( thinker -- ) 0 SWAP T.FN ! ; \ it leaves the ring when its turn comes
: RUN-THINKERS
  THINKERS T.NEXT @ BEGIN DUP THINKERS = 0= WHILE
    DUP T.FN @ ?DUP IF OVER SWAP EXECUTE T.NEXT @
    ELSE DUP T.NEXT @ OVER T.PREV @  2DUP T.NEXT !  OVER T.PREV !   ( thinker next )
      SWAP FREED @ OVER T.NEXT ! FREED ! THEN
  REPEAT DROP ;

\ --- arithmetic ---
7FFFFFFF CONSTANT MAXINT
80000000 CONSTANT MININT
: 0>        0 > ;
: U>        SWAP U< ;
: SIGN      ( n -- -1 | 0 | 1 ) DUP IF 0< 2* 1+ THEN ;
: FINE      ( angle -- fine angle ) 13 RSHIFT ;
: POLAR     ( length angle -- dx dy ) FINE 2DUP FINECOSINE F* ROT ROT FINESINE F* ;
: DISTANCE  ( dx dy -- n ) ABS SWAP ABS 2DUP MIN 1 >> >R + R> - ;   \ about
: FAR       ( mobj mobj -- distance ) 2DUP M.X @ SWAP M.X @ - >R M.Y @ SWAP M.Y @ - R> SWAP DISTANCE ;

\ --- on which side of a line is a point: 0 = right, 1 = left ---
\ For lines along an axis. d: the way the line goes, f: the point is not past it
: STRAIGHT  ( d f -- side ) IF 0> ELSE 0< THEN 1 AND ;
: LINE-SIDE ( x y line -- side )
  >R  R@ L.DX @ 0= IF DROP R@ L.V1 @ V.X @ > 0= R> L.DY @ SWAP STRAIGHT EXIT THEN
  R@ L.DY @ 0= IF NIP R@ L.V1 @ V.Y @ > 0= R> L.DX @ NEGATE SWAP STRAIGHT EXIT THEN
  R@ L.V1 @ V.Y @ - R@ L.DX @ 10 >> F*
  SWAP R@ L.V1 @ V.X @ - R> L.DY @ 10 >> F*  < 1 AND 1 XOR ;

\ A box is top, bottom, left, right
: TOP ; IMMEDIATE   : BOTTOM 4 + ;   : LEFT 8 + ;   : RIGHT C + ;
: AGREE     ( side side -- side | -1 ) 2DUP = IF DROP ELSE 2DROP -1 THEN ;
VARIABLE BOX
: BOX-SIDE  ( box line -- side | -1 ) \ -1: the line cuts it
  SWAP BOX ! >R  R@ L.SLOPE @
  DUP 0= IF DROP R@ L.V1 @ V.Y @  BOX @ TOP @ OVER > 1 AND  SWAP BOX @ BOTTOM @ < 1 AND
    R> L.DX @ 0< IF 1 XOR SWAP 1 XOR THEN AGREE EXIT THEN
  DUP 1 = IF DROP R@ L.V1 @ V.X @  BOX @ RIGHT @ OVER < 1 AND  SWAP BOX @ LEFT @ > 1 AND
    R> L.DY @ 0< IF 1 XOR SWAP 1 XOR THEN AGREE EXIT THEN
  2 = IF BOX @ LEFT @ BOX @ RIGHT @ ELSE BOX @ RIGHT @ BOX @ LEFT @ THEN   ( x for top, bottom )
  BOX @ BOTTOM @ R@ LINE-SIDE  SWAP BOX @ TOP @ R> LINE-SIDE  AGREE ;

\ A ray is x, y, dx, dy, as nodes start with
: RAY-SIDE  ( x y ray -- side )
  >R  R@ N.DX @ 0= IF DROP R@ N.X @ > 0= R> N.DY @ SWAP STRAIGHT EXIT THEN
  R@ N.DY @ 0= IF NIP R@ N.Y @ > 0= R> N.DX @ NEGATE SWAP STRAIGHT EXIT THEN
  R@ N.Y @ - SWAP R@ N.X @ -                                            ( dy dx )
  2DUP XOR R@ N.DX @ XOR R@ N.DY @ XOR 0< IF NIP R> N.DY @ XOR 0< 1 AND EXIT THEN
  8 >> R@ N.DY @ 8 >> F*  SWAP 8 >> R> N.DX @ 8 >> F*  SWAP < 1 AND 1 XOR ;
\ For sight: coarser, and 2 for on the line, with an x that was meant to be a y
: SIGHT-SIDE ( x y ray -- 0 | 1 | 2 )
  >R  R@ N.DX @ 0= IF DROP R@ N.X @ 2DUP = IF 2DROP R> DROP 2 EXIT THEN
    > 0= R> N.DY @ SWAP STRAIGHT EXIT THEN
  R@ N.DY @ 0= IF SWAP R@ N.Y @ = IF R> 2DROP 2 EXIT THEN
    R@ N.Y @ > 0= R> N.DX @ NEGATE SWAP STRAIGHT EXIT THEN
  R@ N.Y @ - 10 >> R@ N.DX @ 10 >> *  SWAP R@ N.X @ - 10 >> R> N.DY @ 10 >> *   ( right left )
  2DUP = IF 2DROP 2 ELSE > 1 AND THEN ;
CREATE LINE-RAY 10 ALLOT
: LINE>RAY  ( line -- )
  DUP L.V1 @ DUP V.X @ LINE-RAY N.X ! V.Y @ LINE-RAY N.Y !
  DUP L.DX @ LINE-RAY N.DX !  L.DY @ LINE-RAY N.DY ! ;
: WHERE-CUT ( ray -- fraction ) \ how far along the ray LINE-RAY cuts it
  >R  LINE-RAY N.DY @ 8 >> R@ N.DX @ F*  LINE-RAY N.DX @ 8 >> R@ N.DY @ F* -
  DUP 0= IF R> DROP EXIT THEN
  LINE-RAY N.X @ R@ N.X @ - 8 >> LINE-RAY N.DY @ F*
  R> N.Y @ LINE-RAY N.Y @ - 8 >> LINE-RAY N.DX @ F* +  SWAP F/ ;

\ --- the opening between the sectors of a line ---
VARIABLE OPENTOP  VARIABLE OPENBOTTOM  VARIABLE OPENRANGE  VARIABLE LOWFLOOR
: OPENING   ( line -- )
  DUP L.BACK @ 0= IF DROP 0 OPENRANGE ! EXIT THEN
  DUP L.FRONT @ SWAP L.BACK @
  2DUP S.CEIL @ SWAP S.CEIL @ MIN DUP OPENTOP !  ROT ROT
  S.FLOOR @ SWAP S.FLOOR @ 2DUP MIN LOWFLOOR !  MAX DUP OPENBOTTOM !  - OPENRANGE ! ;

\ --- blocks of 80 x 80 units: which lines and things are there ---
: >BLOCK    ( coordinate origin -- n ) - 17 >> ;
: BLOCK     ( bx by -- n -1 | 0 ) \ its number, if it exists
  DUP BMAPH @ U< IF OVER BMAPW @ U< IF BMAPW @ * + -1 EXIT THEN THEN 2DROP 0 ;
: BLOCK-LINES ( bx by xt -- f ) \ run xt ( line -- f ) on those not yet marked with VALIDCOUNT
  >R BLOCK 0= IF R> DROP -1 EXIT THEN
  2* BLOCKMAP @ 8 + + W@ 2* BLOCKMAP @ +
  BEGIN DUP SW@ DUP 0< 0= WHILE                                         ( list n )
    /LINE * LINES @ +  DUP L.VALID @ VALIDCOUNT @ = IF DROP ELSE
      VALIDCOUNT @ OVER L.VALID !  R@ EXECUTE 0= IF R> 2DROP 0 EXIT THEN THEN
  2 + REPEAT 2DROP R> DROP -1 ;
: BLOCK-THINGS ( bx by xt -- f ) \ run xt ( thing -- f )
  >R BLOCK 0= IF R> DROP -1 EXIT THEN
  4 * BLOCKLINKS @ + @ BEGIN DUP WHILE
    DUP R@ EXECUTE 0= IF R> 2DROP 0 EXIT THEN  M.BNEXT @
  REPEAT R> DROP 0= ;
\ Run xt ( a b -- f ) for a from a0 to a1, b from b0 to b1. These loops can be inside
\ each other, so each has its numbers in a place of its own
CREATE LOOPS 14 10 * ALLOT  VARIABLE LOOP#  LOOPS LOOP# !
: EACH      ( a0 a1 b0 b1 xt -- f )
  LOOP# @ 14 LOOP# +!  >R  R@ 10 + !  R@ C + !  R@ 8 + !  R@ 4 + !  R@ !
  BEGIN R@ @ R@ 4 + @ > 0= WHILE
    R@ 8 + @ BEGIN DUP R@ C + @ > 0= WHILE
      DUP R@ @ SWAP R@ 10 + @ EXECUTE 0= IF DROP R> LOOP# ! 0 EXIT THEN
    1+ REPEAT DROP
  1 R@ +! REPEAT R> LOOP# ! -1 ;

\ --- put things into the lists of their sector and block, and take them out ---
10 CONSTANT MF_NOBLOCKMAP   8 CONSTANT MF_NOSECTOR
: M?        ( mobj flags -- f ) SWAP M.FLAGS @ AND 0= 0= ;       \ any of them
: M+        ( mobj flags -- ) SWAP M.FLAGS DUP @ ROT OR SWAP ! ;
: M-        ( mobj flags -- ) -1 XOR SWAP M.FLAGS DUP @ ROT AND SWAP ! ;
: ITS-SECTOR ( mobj -- sector ) M.SUBSECTOR @ SS.SECTOR @ ;
: ITS-BLOCK ( mobj -- list -1 | 0 )
  DUP M.X @ BMAPORGX @ >BLOCK  SWAP M.Y @ BMAPORGY @ >BLOCK  BLOCK IF 4 * BLOCKLINKS @ + -1 ELSE 0 THEN ;
: UNLINK    ( mobj -- )
  >R  R@ MF_NOSECTOR M? 0= IF
    R@ M.SNEXT @ ?DUP IF R@ M.SPREV @ SWAP M.SPREV ! THEN
    R@ M.SNEXT @ R@ M.SPREV @ ?DUP IF M.SNEXT ELSE R@ ITS-SECTOR S.THINGS THEN !
  THEN
  R@ MF_NOBLOCKMAP M? 0= IF
    R@ M.BNEXT @ ?DUP IF R@ M.BPREV @ SWAP M.BPREV ! THEN
    R@ M.BPREV @ ?DUP IF R@ M.BNEXT @ SWAP M.BNEXT !
    ELSE R@ ITS-BLOCK IF R@ M.BNEXT @ SWAP ! THEN THEN
  THEN R> DROP ;
: LINK      ( mobj -- )
  >R  R@ M.X @ R@ M.Y @ IN-SUBSECTOR R@ M.SUBSECTOR !
  R@ MF_NOSECTOR M? 0= IF
    0 R@ M.SPREV !  R@ ITS-SECTOR S.THINGS  DUP @ R@ M.SNEXT !
    DUP @ ?DUP IF R@ SWAP M.SPREV ! THEN  R@ SWAP !
  THEN
  R@ MF_NOBLOCKMAP M? 0= IF
    0 R@ M.BPREV !  0 R@ M.BNEXT !
    R@ ITS-BLOCK IF DUP @ R@ M.BNEXT !  DUP @ ?DUP IF R@ SWAP M.BPREV ! THEN  R@ SWAP ! THEN
  THEN R> DROP ;

\ --- follow a ray through the blocks: what does it cut, nearest first ---
0 FIELD CUT.AT FIELD CUT.LINE FIELD CUT.THING CONSTANT /CUT   \ line or thing is 0
CREATE CUTS /CUT 80 * ALLOT              \ no more than 80
VARIABLE CUT                             \ the next free one
CREATE RAY 10 ALLOT
: CUT,      ( line thing -- -1 )
  RAY WHERE-CUT DUP 0< CUT @ CUTS - /CUT 80 * U< 0= OR IF 2DROP DROP -1 EXIT THEN
  CUT @ CUT.AT !  CUT @ CUT.THING !  CUT @ CUT.LINE !  /CUT CUT +! -1 ;
: ENDS      ( line -- x1 y1 x2 y2 ) DUP L.V1 @ DUP V.X @ SWAP V.Y @ ROT L.V2 @ DUP V.X @ SWAP V.Y @ ;
: CUT-LINE  ( line -- -1 )
  >R  RAY N.DX @ ABS 100000 > RAY N.DY @ ABS 100000 > OR IF
    R@ ENDS RAY RAY-SIDE >R RAY RAY-SIDE R>
  ELSE RAY N.X @ RAY N.Y @ 2DUP R@ LINE-SIDE ROT ROT
    RAY N.DY @ + SWAP RAY N.DX @ + SWAP R@ LINE-SIDE THEN
  = IF R> DROP -1 EXIT THEN
  R@ LINE>RAY  R> 0 CUT, ;
: CUT-THING ( thing -- -1 ) \ by its diagonal that is more across the ray
  DUP M.RADIUS @ >R
  DUP M.X @ R@ - LINE-RAY N.X !  R@ 2* LINE-RAY N.DX !
  DUP M.Y @  RAY N.DX @ RAY N.DY @ XOR 0> IF R@ + R@ -2 ELSE R@ - R@ 2 THEN
  * LINE-RAY N.DY !  LINE-RAY N.Y !  R> DROP
  LINE-RAY N.X @ LINE-RAY N.Y @  2DUP RAY RAY-SIDE ROT ROT
  LINE-RAY N.DY @ + SWAP LINE-RAY N.DX @ + SWAP RAY RAY-SIDE
  = IF DROP -1 EXIT THEN  0 SWAP CUT, ;
: NEAREST   ( -- cut distance )
  0 MAXINT CUTS BEGIN DUP CUT @ U< WHILE                                ( cut distance this )
    2DUP CUT.AT @ > IF NIP NIP DUP CUT.AT @ OVER THEN /CUT + REPEAT DROP ;
: RUN-CUTS  ( xt -- f ) \ run xt ( cut -- f ) on them
  >R BEGIN NEAREST FRACUNIT > IF R> 2DROP -1 EXIT THEN
    DUP R@ EXECUTE WHILE MAXINT SWAP CUT.AT ! REPEAT R> 2DROP 0 ;

\ From block to block: for x and y alike, which way, the first edge, the next ones
VARIABLE DIR
: EDGES     ( a1 a2 b1 b2 -- step cross ) \ b changes by step from one edge along a to the next
  OVER - SWAP 7 >> >R >R
  2DUP 17 >> SWAP 17 >> - SIGN DUP DIR !
  IF OVER - ABS R> SWAP F/  SWAP 7 >> FFFF AND DIR @ 0> IF 10000 SWAP - THEN
  ELSE 2DROP R> DROP 1000000 10000 THEN  OVER F* R> + ;
: OFF-EDGE  ( coordinate origin -- coordinate' ) OVER SWAP - 7FFFFF AND 0= IF 10000 + THEN ;
VARIABLE X1  VARIABLE Y1  VARIABLE X2  VARIABLE Y2  VARIABLE BX  VARIABLE BY
VARIABLE XDIR  VARIABLE YDIR  VARIABLE XSTEP  VARIABLE YSTEP  VARIABLE XCROSS  VARIABLE YCROSS
: TRAVERSE  ( x1 y1 x2 y2 things? xt -- f ) \ run xt ( cut -- f ) on lines, and things if wanted
  >R >R  1 VALIDCOUNT +!  CUTS CUT !
  BMAPORGY @ - Y2 !  BMAPORGX @ - X2 !
  BMAPORGY @ OFF-EDGE DUP RAY N.Y !  BMAPORGY @ - Y1 !
  BMAPORGX @ OFF-EDGE DUP RAY N.X !  BMAPORGX @ - X1 !
  X2 @ X1 @ - RAY N.DX !  Y2 @ Y1 @ - RAY N.DY !
  X1 @ X2 @ Y1 @ Y2 @ EDGES YCROSS ! YSTEP !  DIR @ XDIR !
  Y1 @ Y2 @ X1 @ X2 @ EDGES XCROSS ! XSTEP !  DIR @ YDIR !
  X1 @ 17 >> BX !  Y1 @ 17 >> BY !
  R> 40 BEGIN DUP WHILE 1-                                              ( things? count )
    BX @ BY @ ['] CUT-LINE BLOCK-LINES DROP
    OVER IF BX @ BY @ ['] CUT-THING BLOCK-THINGS DROP THEN
    BX @ X2 @ 17 >> = BY @ Y2 @ 17 >> = AND IF DROP 0
    ELSE YCROSS @ 10 >> BY @ = IF YSTEP @ YCROSS +! XDIR @ BX +!
    ELSE XCROSS @ 10 >> BX @ = IF XSTEP @ XCROSS +! YDIR @ BY +! THEN THEN THEN
  REPEAT 2DROP  R> RUN-CUTS ;

\ --- sight: down the BSP, as the ray goes ---
VARIABLE TOPSLOPE  VARIABLE BOTTOMSLOPE  \ what is left of the view up and down
VARIABLE EYE-Z  VARIABLE AWAY            \ height it is seen from, and how far the line is
: SLOPE     ( z -- slope ) EYE-Z @ - AWAY @ F/ ;
: NARROW    ( line -- f ) \ look through its opening. Is there still something to see
  DUP L.FRONT @ SWAP L.BACK @
  2DUP S.FLOOR @ SWAP S.FLOOR @ = 0= IF OPENBOTTOM @ SLOPE BOTTOMSLOPE @ MAX BOTTOMSLOPE ! THEN
  S.CEIL @ SWAP S.CEIL @ = 0= IF OPENTOP @ SLOPE TOPSLOPE @ MIN TOPSLOPE ! THEN
  TOPSLOPE @ BOTTOMSLOPE @ > ;
CREATE SIGHT 10 ALLOT
VARIABLE SEEN-X  VARIABLE SEEN-Y
: LEVEL?    ( line -- f ) \ floor and ceiling are the same on both sides
  DUP L.FRONT @ SWAP L.BACK @  2DUP S.FLOOR @ SWAP S.FLOOR @ = ROT ROT S.CEIL @ SWAP S.CEIL @ = AND ;
: SEE-PAST  ( line -- f )
  DUP ENDS SIGHT SIGHT-SIDE >R SIGHT SIGHT-SIDE R> = IF DROP -1 EXIT THEN
  DUP LINE>RAY
  SIGHT N.X @ SIGHT N.Y @ LINE-RAY SIGHT-SIDE  SEEN-X @ SEEN-Y @ LINE-RAY SIGHT-SIDE = IF DROP -1 EXIT THEN
  DUP L.FLAGS @ 4 AND 0= IF DROP 0 EXIT THEN
  DUP LEVEL? IF DROP -1 EXIT THEN
  DUP OPENING  OPENRANGE @ 0> IF SIGHT WHERE-CUT AWAY ! NARROW ELSE DROP 0 THEN ;
: SEE-LEAF  ( subsector -- f )
  DUP SS.FIRST @ SWAP SS.#SEGS @ BEGIN DUP WHILE                        ( seg count )
    OVER G.LINE @ DUP L.VALID @ VALIDCOUNT @ = IF DROP ELSE
      VALIDCOUNT @ OVER L.VALID !  SEE-PAST 0= IF 2DROP 0 EXIT THEN THEN
  1- SWAP /SEG + SWAP REPEAT 2DROP -1 ;
: SEE-DOWN  ( node number -- f )
  DUP 8000 AND IF 7FFF AND >SUBSECTOR SEE-LEAF EXIT THEN
  >NODE >R
  SIGHT N.X @ SIGHT N.Y @ R@ SIGHT-SIDE 1 AND                           ( side )
  DUP 4 * R@ N.KIDS + @ RECURSE 0= IF R> 2DROP 0 EXIT THEN
  DUP SEEN-X @ SEEN-Y @ R@ SIGHT-SIDE = IF R> 2DROP -1 EXIT THEN
  1 XOR 4 * R> N.KIDS + @ RECURSE ;
: SECTOR#   ( sector -- n ) SECTORS @ - /SECTOR S/ ;
: REJECTED? ( mobj mobj -- f )
  ITS-SECTOR SECTOR# SWAP ITS-SECTOR SECTOR# #SECTORS @ * +
  DUP 3 RSHIFT REJECT @ + C@  SWAP 7 AND RSHIFT 1 AND ;
: SEES?     ( mobj mobj -- f ) \ can the first see some of the second
  2DUP REJECTED? IF 2DROP 0 EXIT THEN
  1 VALIDCOUNT +!  SWAP                                                 ( seen seer )
  DUP M.HEIGHT @ DUP 2 >> - OVER M.Z @ + EYE-Z !
  DUP M.X @ SIGHT N.X !  M.Y @ SIGHT N.Y !
  DUP M.X @ DUP SEEN-X !  SIGHT N.X @ - SIGHT N.DX !
  DUP M.Y @ DUP SEEN-Y !  SIGHT N.Y @ - SIGHT N.DY !
  DUP M.Z @ EYE-Z @ - DUP BOTTOMSLOPE !  SWAP M.HEIGHT @ + TOPSLOPE !
  #NODES @ 1- SEE-DOWN ;
