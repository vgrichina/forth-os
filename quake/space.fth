\ space.fth: what touches what. A thing that moves is a box; a level has a tree of planes
\ (a hull) for each of 3 sizes of boxes, so that only the way of a point needs to be followed.
\ Places on the way are parts of it, 0 to 1.0.
HEX
\ --- the way of a point through a hull ---
20 TABLE HULL                            \ clipnodes, planes; where the way starts; its x y z
HULL 8 + CONSTANT WAY-FROM   HULL 14 + CONSTANT WAY
VARIABLE TOP-NODE                            \ the first node
\ ( p1 p2 node hull -- node' d1 d2 ) down to the node whose plane is between p1 and p2, with
\ their distances from it, or to what is there, below 0: ldp w2,w1,[x23],#8; ldr w0,[x23];
\ add x3,x20,x22; ldp w4,w5,[x3]; add x4,x20,x4; add x5,x20,x5; fmov s20,w0; fmov s21,w1;
\ ldp s0,s1,[x3,#8]; ldp s2,s3,[x3,#10]; ldp s4,s5,[x3,#18]; 1: tbnz w2,#1F,2f;
\ add x6,x4,w2,uxtw #3; ldr w7,[x6]; mov w8,#14; umaddl x7,w7,w8,x5; ldp s6,s7,[x7];
\ ldp s16,s17,[x7,#8]; fnmsub s17,s0,s6,s17; fmadd s17,s1,s7,s17; fmadd s17,s2,s16,s17;
\ fmul s18,s3,s6; fmadd s18,s4,s7,s18; fmadd s18,s5,s16,s18; fmadd s19,s18,s21,s17;
\ fmadd s18,s18,s20,s17; fcmp s18,#0.0; cset w9,mi; fcmp s19,#0.0; cset w10,mi; cmp w9,w10;
\ b.ne 2f; add x6,x6,w9,uxtw #1; ldrsh w2,[x6,#4]; b 1b; 2: str w2,[x23]; str s18,[x23,#-4]!;
\ fmov w22,s19
CODE DOWN
  28C106E2 B94002E0 8B160283 29401464 8B040284 8B050285 1E270014 1E270035 2D410460 2D420C62
  2D431464 37F80302 8B224C86 B94000C7 52800288 9BA814E7 2D401CE6 2D4144F0 1F26C411 1F074431
  1F104451 1E260872 1F074892 1F1048B2 1F154653 1F144652 1E202248 1A9F57E9 1E202268 1A9F57EA
  6B0A013F 54000081 8B2944C6 79C008C2 17FFFFE9 B90002E2 BC1FCEF2 1E260276 ;
: CHILD    ( node side -- node' ) 2* SWAP 8 * + HULL @ + 4 + SW@ ;
: IS-AT    ( p node -- contents ) OVER SWAP HULL DOWN 2DROP ;
\ What was found: is all of it, or its start, in something solid; does it pass air or water;
\ how far it goes and where that is; the plane there, with its distance; the entity or -1
0 CELL: R.ALL CELL: R.START CELL: R.AIR CELL: R.WATER CELL: R.PART 3 CELLS: R.END
  3 CELLS: R.NORMAL CELL: R.DIST CELL: R.ENT CONSTANT /FOUND
/FOUND TABLE TRY                         \ with one entity
/FOUND TABLE MET                         \ the first of all; SWEEP's result
: PASSES   ( contents -- )
  DUP -2 = IF DROP 1 TRY R.START ! EXIT THEN
  0 TRY R.ALL !  1 TRY ROT -1 = IF R.AIR ELSE R.WATER THEN ! ;
: CROSSED  ( d1 d2 -- part side ) \ where, a 32nd before the plane; 1: it starts behind it
  OVER F0< >R  OVER R@ IF F# 0.03125 ELSE F# -0.03125 THEN F+  ROT ROT F- F/  0 FMAX 1.0 FMIN  R> 1 AND ;
: BACK-OUT ( p1 p2 p -- p' ) \ rounding may have put it into the wall: back by tenths
  2 PICK 2 PICK F- F# -0.1 F* >R         \ what is left of p1 to p2 there
  BEGIN DUP TOP-NODE @ IS-AT -2 = WHILE
    DUP R@ F-  3 PICK OVER F> IF DROP R> DROP NIP NIP EXIT THEN NIP REPEAT
  R> DROP NIP NIP ;
: GO-ALONG   ( p1 p2 node -- f ) \ true if nothing is in the way; else sets TRY
  2 PICK 2 PICK ROT HULL DOWN            ( p1 p2 node d1 d2 )
  2 PICK 0< IF 2DROP PASSES 2DROP -1 EXIT THEN
  CROSSED >R                             ( p1 p2 node part ; side )
  2 PICK 4 PICK F- F* 3 PICK F+          ( p1 p2 node p ; side )
  3 PICK OVER 3 PICK R@ CHILD RECURSE 0= IF 2DROP 2DROP R> DROP 0 EXIT THEN
  OVER R@ 1 XOR CHILD  2DUP IS-AT -2 = 0= IF ROT DROP ROT SWAP RECURSE NIP R> DROP EXIT THEN DROP
  TRY R.ALL @ IF 2DROP 2DROP R> DROP 0 EXIT THEN
  SWAP 8 * HULL @ + @ 14 * HULL 4 + @ +  ( p1 p2 p plane ; side )
  R> IF DUP F# -1 TRY R.NORMAL V* C + @ FNEGATE ELSE DUP TRY R.NORMAL V>V C + @ THEN TRY R.DIST !
  BACK-OUT TRY R.PART !  0 ;

\ --- an entity as a hull: its model has one, or it is made of the 6 sides of its box ---
30 TABLE BOX-NODES   78 TABLE BOX-PLANES
: BOX!     ( -- ) \ planes by turns above and below: the first has the inside behind it
  6 FOR R@ 1- DUP 8 * BOX-NODES + >R  DUP R@ !      ( i ; node )
    DUP 5 = IF -2 ELSE DUP 1+ THEN  OVER 1 AND 1 XOR 2* R@ + 4 + W!
    -1 OVER 1 AND 2* R> + 4 + W!
    DUP 14 * BOX-PLANES +  SWAP 1 RSHIFT 4 * + 1.0 SWAP ! NEXT ;
BOX!
VECTOR FROM-AT  VECTOR TO-AT  VECTOR IT-MINS  VECTOR IT-MAXS     \ the move and the size of what moves
VARIABLE MISSILE                         \ it meets monsters as if it were 1E wide
VECTOR BIG-MINS   VECTOR BIG-MAXS        \ then that, else the size
VECTOR OFFSET
/MODEL 100 * TABLE MODELS                \ 1 is the level, 2 .. its parts, then those of entities
: >MODEL   ( index -- model ) /MODEL * MODELS + ;
: MODEL-OF ( ent -- model ) .MODELINDEX @ F>S >MODEL ;
CREATE HULL-MINS 0 , 0 , 0 ,  F# -16 DUP , , F# -24 ,  F# -32 DUP , , F# -24 ,
: SIDES-AT ( n -- ) \ the distances of 3 planes are those in OFFSET
  BOX-PLANES + 3 FOR R@ 1- DUP 4 * OFFSET + @ SWAP 28 * 2 PICK + ! NEXT DROP ;
: HULL-OF  ( ent -- ) \ to HULL, TOP-NODE and OFFSET
  DUP .SOLID @ F# 4 = IF
    IT-MAXS @ IT-MINS @ F- DUP F# 3 F< IF DROP 0 ELSE F# 32 F> IF 2 ELSE 1 THEN THEN      ( ent size )
    OVER MODEL-OF DUP M.SUB @ 24 + 2 PICK 4 * + @ TOP-NODE !
    M.PARTS @ DUP 4 + @ HULL 4 + !  OVER IF 24 ELSE 4C THEN + @ HULL !
    C * HULL-MINS + IT-MINS OFFSET V-  .ORIGIN OFFSET OFFSET V+ EXIT THEN
  BOX-NODES HULL !  BOX-PLANES HULL 4 + !  0 TOP-NODE !
  DUP .FLAGS @ F>S MONSTER AND IF BIG-MAXS BIG-MINS ELSE IT-MAXS IT-MINS THEN    ( ent maxs mins )
  2 PICK .MAXS SWAP OFFSET V- 0C SIDES-AT  OVER .MINS SWAP OFFSET V- 20 SIDES-AT
  .ORIGIN OFFSET V>V ;
: MEET     ( ent -- ) \ the move against it, to TRY
  TRY /FOUND 0 FILL  -1 TRY R.ALL !  1.0 TRY R.PART !  -1 TRY R.ENT !
  DUP HULL-OF  FROM-AT OFFSET WAY-FROM V-  TO-AT FROM-AT WAY V-
  0 1.0 TOP-NODE @ GO-ALONG DROP
  TRY R.PART @ 1.0 F= IF TO-AT TRY R.END V>V ELSE WAY TRY R.PART @ FROM-AT TRY R.END V*+ THEN
  TRY R.PART @ 1.0 F<  TRY R.START @ OR IF TRY R.ENT ! ELSE DROP THEN ;

\ --- all that is near ---
24 TABLE NEARBY                          \ ENTS0, /ENT, how many bytes ENTS, then a box
ENTS0 NEARBY ! /ENT NEARBY 4 + !
NEARBY C + CONSTANT AREA
\ ( ent nearby -- ent' | 0 ) the next after it whose box touches the one there, and that is not
\ .SOLID 0: ldr w0,[x23],#4; add x1,x20,x22; ldp w2,w3,[x1]; ldr w4,[x1,#8]; add x2,x20,x2;
\ ldur q0,[x1,#C]; ldur q1,[x1,#14]; ext v1.16b,v1.16b,v1.16b,#4; 1: add w0,w0,w3; cmp w0,w4;
\ b.hs 2f; add x5,x2,x0; ldr w6,[x5,#24]; cbz w6,1b; ldur q2,[x5,#4]; ldur q3,[x5,#C];
\ ext v3.16b,v3.16b,v3.16b,#4; fcmge v4.4s,v3.4s,v0.4s; fcmge v5.4s,v1.4s,v2.4s;
\ and v4.16b,v4.16b,v5.16b; mov v4.s[3],v4.s[2]; uminv s4,v4.4s; fmov w6,s4; cbz w6,1b;
\ mov w22,w0; b 3f; 2: mov w22,#0; 3:
CODE NEXT-NEAR
  B84046E0 8B160281 29400C22 B9400824 8B020282 3CC0C020 3CC14021 6E012021 0B030000 6B04001F
  54000202 8B000045 B94024A6 34FFFF66 3CC040A2 3CC0C0A3 6E032063 6E20E464 6E22E425 4E251C84
  6E1C4484 6EB1A884 1E260086 34FFFE26 2A0003F6 14000002 52800016 ;
: AREA!    ( -- ) \ all of the way, and 1 around it
  3 FOR R@ 1- 4 * >R  FROM-AT R@ + @ TO-AT R@ + @ 2DUP FMIN BIG-MINS R@ + @ F+ F# -1 F+ AREA R@ + !
    FMAX BIG-MAXS R@ + @ F+ 1.0 F+ AREA C + R> + ! NEXT ;
: COUNTS?  ( type who ent -- f ) \ is it in the way?
  DUP .SOLID @ 1.0 F= IF 2DROP DROP 0 EXIT THEN      \ a trigger
  2DUP = IF 2DROP DROP 0 EXIT THEN
  ROT 1 = IF DUP .SOLID @ F# 4 F= 0= IF 2DROP 0 EXIT THEN THEN           ( who ent )
  OVER 0< IF 2DROP -1 EXIT THEN
  OVER .SIZE @ F0= 0= OVER .SIZE @ F0= AND IF 2DROP 0 EXIT THEN
  2DUP .OWNER @ = IF 2DROP 0 EXIT THEN   \ a rocket does not hit the one who fired it
  SWAP .OWNER @ = 0= ;
: SWEEP    ( from mins maxs to type who -- ) \ to MET. Type 1 meets only the level and doors, 2 is a missile
  >R >R  TO-AT V>V IT-MAXS V>V IT-MINS V>V FROM-AT V>V
  R@ 2 = IF F# -15 DUP DUP BIG-MINS V! F# 15 DUP DUP BIG-MAXS V! ELSE
    IT-MINS BIG-MINS V>V IT-MAXS BIG-MAXS V>V THEN
  0 MEET  TRY MET /FOUND COPIED  AREA!  ENTS @ NEARBY 8 + !
  0 BEGIN NEARBY NEXT-NEAR DUP WHILE  MET R.ALL @ IF R> R> 2DROP DROP EXIT THEN
    R> R@ OVER >R 2 PICK COUNTS? IF
      DUP MEET  TRY R.PART @ MET R.PART @ F<  TRY R.START @ OR IF
        MET R.START @ TRY MET /FOUND COPIED IF 1 MET R.START ! THEN THEN THEN
  REPEAT  R> R> 2DROP DROP ;
: SWEEP-ENT ( ent to type -- ) >R >R DUP .ORIGIN OVER .MINS 2 PICK .MAXS R> R> 5 PICK SWEEP DROP ;
VECTOR ZERO-SIZE
: RAY-TO   ( from to type who -- ) >R >R ZERO-SIZE ZERO-SIZE ROT R> R> SWEEP ;
: STUCK?   ( ent -- f ) DUP .ORIGIN 0 SWEEP-ENT MET R.START @ ;
: CONTENTS ( point -- n ) \ of the level there: -1 air -2 wall -3 water -4 slime -5 lava -6 sky
  WAY-FROM V>V  0 0 0 WAY V!  HULL0 HULL !  PLANES HULL 4 + !  0 0 IS-AT
  DUP -E -8 WITHIN IF DROP -3 THEN ;     \ water that flows

\ --- its place in the level ---
: TOUCHES  ( ent -- ) \ the triggers there
  ENTS @ NEARBY 8 + !  0 BEGIN           ( ent trigger )
    OVER .ABSMIN AREA 18 COPIED  NEARBY NEXT-NEAR DUP WHILE
    2DUP = 0= IF DUP .SOLID @ 1.0 F= IF DUP .TOUCH @ OVER 3 PICK PERFORM-AS THEN THEN
  REPEAT 2DROP ;
: RELINK     ( ent touch? -- ) \ after it has moved
  OVER 0= 2 PICK .FREE @ OR IF 2DROP EXIT THEN  SWAP
  DUP .ORIGIN OVER .MINS 2 PICK .ABSMIN V+  DUP .ORIGIN OVER .MAXS 2 PICK .ABSMAX V+
  DUP AN-ITEM HAS? IF F# 15 0 ELSE 1.0 1.0 THEN        ( touch? ent around above )
  2 PICK .ABSMAX DUP 8 + @ 2 PICK F+ OVER 8 + !  DUP 4 + 3 PICK SWAP +F!  2 PICK SWAP +F!
  2 PICK .ABSMIN DUP 8 + @ ROT F- OVER 8 + !  SWAP FNEGATE 2DUP SWAP +F! SWAP 4 + +F!
  SWAP IF TOUCHES ELSE DROP THEN ;

\ --- the steps of monsters ---
: ROUNDED    ( f -- f ) F# 182.0444444 F* F>S FFFF AND S>F F# 0.005493164 F* ;  \ 0 .. 360, as bytes are sent
: TURN-SELF ( ent -- ) \ toward .IDEAL-YAW, at most .YAW-SPEED
  DUP .IDEAL-YAW @ OVER .ANGLES 4 + @ ROUNDED      ( ent ideal now )
  2DUP F= IF 2DROP DROP EXIT THEN
  SWAP OVER F-  DUP F# 180 F< 0= IF F# 360 F- ELSE DUP F# -180 F> 0= IF F# 360 F+ THEN THEN   ( ent now by )
  2 PICK .YAW-SPEED @ SWAP OVER FMIN SWAP FNEGATE FMAX  F+ ROUNDED  SWAP .ANGLES 4 + ! ;
VECTOR FOOT   VECTOR BELOW
: FOOT!  ( ent i -- ) \ 0 .. 3: one of its feet
  2 FOR 2DUP R@ 1- RSHIFT 1 AND IF .MAXS ELSE .MINS THEN R@ 1- 4 * + @
    2 PICK .ORIGIN R@ 1- 4 * + @ F+ R@ 1- 4 * FOOT + ! NEXT
  DROP DUP .ORIGIN 8 + @ SWAP .MINS 8 + @ F+ FOOT 8 + ! ;
: TO-GROUND ( ent -- ) \ from FOOT down by 2 steps
  FOOT BELOW V>V  F# -36 BELOW 8 + +F!  FOOT BELOW 1 3 PICK RAY-TO DROP ;
: ON-WALLS? ( ent -- f ) \ are all 4 feet on something?
  4 FOR DUP R@ 1- FOOT! F# -1 FOOT 8 + +F! FOOT CONTENTS -2 = 0= IF DROP R> DROP 0 EXIT THEN NEXT DROP -1 ;
: STANDS?  ( ent -- f ) \ or at most a step above it, from the middle and from all feet
  DUP ON-WALLS? IF DROP -1 EXIT THEN
  DUP 0 FOOT!  2 FOR DUP .MINS R@ 1- 4 * + @ OVER .MAXS R@ 1- 4 * + @ F+ F# 0.5 F*
    OVER .ORIGIN R@ 1- 4 * + @ F+ R@ 1- 4 * FOOT + ! NEXT
  DUP TO-GROUND  MET R.PART @ 1.0 F= IF DROP 0 EXIT THEN
  MET R.END 8 + @ F# -18 F+  SWAP 4 FOR  ( lowest ent )
    DUP R@ 1- FOOT! DUP TO-GROUND
    MET R.PART @ 1.0 F=  MET R.END 8 + @ 3 PICK F< OR IF 2DROP R> DROP 0 EXIT THEN NEXT 2DROP -1 ;
VECTOR STEP-BY   VECTOR STEP-TO   VECTOR STEP-FROM   VARIABLE TELLS      \ TELLS: tell the triggers
: MOVED    ( ent -- -1 ) TELLS @ IF DUP -1 RELINK THEN DROP -1 ;
: SWIM-STEP ( ent -- f ) \ or flies: also up or down to the enemy; if that does not work, without
  2 FOR DUP .ORIGIN STEP-BY STEP-TO V+
    DUP .ENEMY @ R@ 2 = AND ?DUP IF .ORIGIN 8 + @ OVER .ORIGIN 8 + @ SWAP F-     ( ent above )
      DUP F# 40 F> IF F# -8 STEP-TO 8 + +F! THEN  F# 30 F< IF F# 8 STEP-TO 8 + +F! THEN THEN
    DUP STEP-TO 0 SWEEP-ENT  MET R.PART @ 1.0 F= IF
      R> DROP  DUP SWIMS HAS? IF MET R.END CONTENTS -1 = IF DROP 0 EXIT THEN THEN
      MET R.END OVER .ORIGIN V>V MOVED EXIT THEN
    DUP .ENEMY @ 0= IF R> DROP DROP 0 EXIT THEN NEXT DROP 0 ;
: A-STEP   ( ent links -- f ) \ by STEP-BY, up and down at most 12; f: it did
  TELLS !  DUP FLIES SWIMS OR HAS? IF SWIM-STEP EXIT THEN
  DUP .ORIGIN STEP-FROM V>V  DUP .ORIGIN STEP-BY FOOT V+  F# 18 FOOT 8 + +F!
  FOOT STEP-TO V>V  F# -36 STEP-TO 8 + +F!
  DUP >R FOOT R@ .MINS R@ .MAXS STEP-TO 0 R> SWEEP
  MET R.ALL @ IF DROP 0 EXIT THEN
  MET R.START @ IF F# -18 FOOT 8 + +F!
    DUP >R FOOT R@ .MINS R@ .MAXS STEP-TO 0 R> SWEEP  MET R.START @ MET R.ALL @ OR IF DROP 0 EXIT THEN THEN
  MET R.PART @ 1.0 F= IF                 \ over an edge: only if it was pushed there
    DUP HALF-GROUND HAS? 0= IF DROP 0 EXIT THEN
    DUP .ORIGIN STEP-BY 2 PICK .ORIGIN V+  DUP ON-GROUND -FLAG  MOVED EXIT THEN
  MET R.END OVER .ORIGIN V>V  MET R.ENT @ SWAP           ( ground ent )
  DUP STANDS? 0= IF NIP DUP HALF-GROUND HAS? IF MOVED EXIT THEN STEP-FROM SWAP .ORIGIN V>V 0 EXIT THEN
  DUP HALF-GROUND -FLAG  SWAP OVER .GROUND !  MOVED ;
: YAW-STEP ( yaw dist -- ) SWAP RADIANS SINCOS 2 PICK F* ROT ROT F* 0 STEP-BY V! ;
VECTOR TURNED-FROM
: STEP-TOWARD ( ent yaw dist -- f ) \ turns, and goes if it looks there well enough
  2 PICK >R  OVER R@ .IDEAL-YAW !  R@ TURN-SELF  YAW-STEP DROP R>
  DUP .ORIGIN TURNED-FROM V>V  DUP 0 A-STEP IF
    DUP .ANGLES 4 + @ OVER .IDEAL-YAW @ F- DUP F# 45 F> SWAP F# 315 F< AND IF TURNED-FROM OVER .ORIGIN V>V THEN
    -1 RELINK -1 ELSE -1 RELINK 0 THEN ;
VARIABLE TRIES   VARIABLE PACE            \ the entity, the length of a step
VARIABLE BACKWARD                        \ the direction it comes from: only as the last
: TRY-WAY  ( degrees | -1 -- f ) DUP 0< OVER BACKWARD @ = OR IF DROP 0 EXIT THEN
  TRIES @ SWAP S>F PACE @ STEP-TOWARD ;
: CHASE    ( ent goal dist -- ) \ the directions to the goal first, then others
  PACE ! SWAP TRIES !                     ( goal )
  TRIES @ .IDEAL-YAW @ F# 45 F/ F>S 7 AND 2D * >R
  R@ B4 + 168 U/MOD DROP BACKWARD !
  DUP .ORIGIN @ TRIES @ .ORIGIN @ F-  SWAP .ORIGIN 4 + @ TRIES @ .ORIGIN 4 + @ F-  ( dx dy ; old )
  OVER F# 10 F> IF 0 ELSE OVER F# -10 F< IF B4 ELSE -1 THEN THEN
  OVER F# -10 F< IF 10E ELSE OVER F# 10 F> IF 5A ELSE -1 THEN THEN               ( dx dy a b )
  2DUP OR 0< 0= IF OVER IF DUP 5A = IF 87 ELSE D7 THEN ELSE DUP 5A = IF 2D ELSE 13B THEN THEN
    TRY-WAY IF 2DROP 2DROP R> DROP EXIT THEN THEN
  2SWAP FABS SWAP FABS F>  4 RND 1 AND OR IF SWAP THEN  SWAP             ( b a )
  TRY-WAY IF DROP R> DROP EXIT THEN  TRY-WAY IF R> DROP EXIT THEN
  R@ TRY-WAY IF R> DROP EXIT THEN
  2 RND 8 FOR R@ 1- OVER IF 7 XOR THEN 2D * TRY-WAY IF DROP R> R> 2DROP EXIT THEN NEXT DROP
  BACKWARD @ -1 BACKWARD ! TRY-WAY IF R> DROP EXIT THEN
  R> S>F TRIES @ .IDEAL-YAW !
  TRIES @ STANDS? 0= IF TRIES @ HALF-GROUND +FLAG THEN ;
: BESIDE?  ( ent goal dist -- f ) \ within one step
  3 FOR R@ 1- 4 * >R
    OVER .ABSMIN R@ + @ 3 PICK .ABSMAX R@ + @ 2 PICK F+ F>
    2 PICK .ABSMAX R@ + @ 4 PICK .ABSMIN R> + @ 3 PICK F- F< OR IF 2DROP DROP R> DROP 0 EXIT THEN
  NEXT 2DROP DROP -1 ;
: GO-TO-GOAL ( ent dist -- )
  OVER FLIES SWIMS OR ON-GROUND OR HAS? 0= IF 2DROP EXIT THEN
  OVER .ENEMY @ IF OVER DUP .GOAL @ 2 PICK BESIDE? IF 2DROP EXIT THEN THEN
  4 RND 1 = 0= IF 2DUP OVER .IDEAL-YAW @ SWAP STEP-TOWARD IF 2DROP EXIT THEN THEN
  OVER .GOAL @ SWAP CHASE ;
