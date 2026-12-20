\ play3.fth: what the level does: doors, lifts, floors, lights, switches, teleporters.
\ From p_spec.c, p_doors.c, p_floor.c, p_plats.c, p_lights.c, p_switch.c, p_telept.c.
\ Only the specials that the maps of the shareware have. In them no ceiling moves but
\ those of doors, and nothing is crushed.
HEX

\ --- movers: thinkers that change a sector. Not every field means something to each ---
/THINKER FIELD K.SECTOR FIELD K.KIND FIELD K.DIR FIELD K.SPEED   \ direction -1, 0 or 1
  FIELD K.LOW FIELD K.HIGH                                       \ heights, or light
  FIELD K.COUNT FIELD K.WAIT FIELD K.PIC DROP                    \ tics; floor to show at the end
: EFFECT    ( sector xt -- k ) NEW DUP ROT THINKER  SWAP OVER K.SECTOR ! ;
: RUN-OUT?  ( k -- f ) -1 OVER K.COUNT +!  K.COUNT @ 0= ;
VARIABLE FOUND                           \ has something begun to move
: MOVER     ( sector direction speed xt -- mover )
  SWAP >R SWAP >R EFFECT  R> OVER K.DIR !  R> OVER K.SPEED !
  DUP DUP K.SECTOR @ S.SPECIALDATA !  -1 FOUND ! ;
: MOVER-SOUND ( mover noise -- ) SWAP K.SECTOR @ SWAP SECTOR-SOUND ;
: SET-OFF   ( mover direction noise -- ) >R OVER K.DIR ! R> MOVER-SOUND ;
: STOP      ( mover -- ) 0 OVER K.SECTOR @ S.SPECIALDATA ! RETIRE ;
: BEYOND?   ( height goal direction -- f ) 0< IF SWAP THEN > ;
VARIABLE HEIGHT  VARIABLE OLD  VARIABLE GOAL
: MOVE-PLANE ( mover height-address goal -- 0 | 1 | 2 ) \ it moved, something is in the way, it is there
  GOAL !  DUP HEIGHT ! @ OLD !
  DUP K.DIR @ OVER K.SPEED @ * OLD @ +                                  ( mover new )
  2DUP GOAL @ ROT K.DIR @ BEYOND?  DUP IF NIP GOAL @ SWAP THEN  SWAP HEIGHT @ !
  SWAP K.SECTOR @ DUP CHANGE-SECTOR IF                                  ( there? sector )
    OVER 0= OVER S.CEIL HEIGHT @ = AND OLD @ HEIGHT @ @ < AND IF 2DROP 0 EXIT THEN \ doors open anyway
    OLD @ HEIGHT @ !  CHANGE-SECTOR DROP  IF 2 ELSE 1 THEN EXIT THEN
  DROP IF 2 ELSE 0 THEN ;

\ --- what is around a sector: xt ( value sector -- value' ) over those next to it ---
: NEIGHBOR  ( line sector -- sector' | 0 )
  OVER L.FLAGS @ 4 AND 0= IF 2DROP 0 EXIT THEN
  OVER L.FRONT @ = IF L.BACK @ ELSE L.FRONT @ THEN ;
VARIABLE FOLD
: NEIGHBORS ( sector value xt -- value' )
  FOLD !  OVER S.#LINES @ FOR
    OVER DUP S.LINES @ R@ 1- TH @ SWAP NEIGHBOR ?DUP IF FOLD @ EXECUTE THEN
  NEXT NIP ;
: MIN-FLOOR ( z sector -- z ) S.FLOOR @ MIN ;
: MAX-FLOOR ( z sector -- z ) S.FLOOR @ MAX ;
: MIN-CEIL  ( z sector -- z ) S.CEIL @ MIN ;
: MIN-LIGHT ( n sector -- n ) S.LIGHT @ MIN ;
: HIGHER    ( z sector -- z ) S.FLOOR @ DUP OLD @ > IF MIN ELSE DROP THEN ;      \ of those over OLD
: LOWEST    ( sector -- z ) DUP S.FLOOR @ ['] MIN-FLOOR NEIGHBORS ;
: HIGHEST   ( sector -- z ) -1F40000 ['] MAX-FLOOR NEIGHBORS ;
: NEXT-UP   ( sector -- z )
  DUP S.FLOOR @ OLD !  MAXINT ['] HIGHER NEIGHBORS  DUP MAXINT = IF DROP OLD @ THEN ;
: LINTEL    ( sector -- z ) MAXINT ['] MIN-CEIL NEIGHBORS ;
: DARKEST   ( sector -- n ) DUP S.LIGHT @ ['] MIN-LIGHT NEIGHBORS ;

\ --- sectors with the tag of a line ---
VARIABLE THE-LINE  VARIABLE THE-SECTOR  VARIABLE ACT
: TAGGED    ( line xt -- f ) \ run xt ( sector -- ) on those that do not move yet
  ACT ! THE-LINE !  0 FOUND !  SECTORS @ THE-SECTOR !
  BEGIN THE-SECTOR @ #SECTORS @ /SECTOR * SECTORS @ + U< WHILE
    THE-SECTOR @ DUP S.TAG @ THE-LINE @ L.TAG @ =  OVER S.SPECIALDATA @ 0= AND
    IF ACT @ EXECUTE ELSE DROP THEN  /SECTOR THE-SECTOR +!
  REPEAT FOUND @ ;

\ --- doors. Kinds: 0 closes again, 1 stays open, 2 closes and opens after 30 seconds ---
: DOOR-THINK ( door -- )
  DUP K.DIR @ 0= IF
    DUP RUN-OUT? IF DUP K.KIND @ 2 = IF 1 DSDOROPN ELSE -1 DSDORCLS THEN SET-OFF ELSE DROP THEN EXIT THEN
  DUP DUP K.SECTOR @ S.CEIL  OVER DUP K.DIR @ 0< IF K.SECTOR @ S.FLOOR ELSE K.HIGH THEN @ MOVE-PLANE
  DUP 1 = IF DROP 1 DSDOROPN SET-OFF EXIT THEN                          \ on somebody: open again
  0= IF DROP EXIT THEN
  DUP K.DIR @ 0< IF 2 41A ELSE 0 96 THEN >R                             ( door the-kind-that-waits )
  OVER K.KIND @ = IF R> OVER K.COUNT !  0 SWAP K.DIR ! ELSE R> DROP STOP THEN ;
: DOOR      ( sector kind -- )
  OVER OVER 2 = IF -1 ELSE 1 THEN 20000 ['] DOOR-THINK MOVER            ( sector kind door )
  2DUP K.KIND !  SWAP 2 = IF SWAP S.CEIL @ ELSE SWAP LINTEL 40000 - THEN  SWAP K.HIGH ! ;

\ --- floors ---
: RUMBLE    ( mover -- ) LEVELTIME @ 7 AND IF DROP ELSE DSSTNMOV MOVER-SOUND THEN ;
: FLOOR-THINK ( floor -- )
  DUP DUP K.SECTOR @ S.FLOOR OVER K.HIGH @ MOVE-PLANE  OVER RUMBLE  2 = 0= IF DROP EXIT THEN
  DUP DSPSTOP MOVER-SOUND
  DUP K.PIC @ ?DUP IF OVER K.SECTOR @ SWAP OVER S.FLOORPIC !  0 SWAP S.SPECIAL ! THEN  STOP ;
: FLOOR-TO  ( goal sector direction speed -- floor ) ['] FLOOR-THINK MOVER SWAP OVER K.HIGH ! ;
: FLOOR-UP  ( sector -- ) DUP LINTEL OVER S.CEIL @ MIN SWAP 1 10000 FLOOR-TO DROP ;
: FLOOR-NEXT ( sector -- ) DUP NEXT-UP SWAP 1 10000 FLOOR-TO DROP ;
: FLOOR-DOWN ( sector -- ) DUP LOWEST SWAP -1 10000 FLOOR-TO DROP ;
: FLOOR-FAST ( sector -- )
  DUP HIGHEST 2DUP SWAP S.FLOOR @ = 0= IF 80000 + THEN SWAP -1 40000 FLOOR-TO DROP ;
VARIABLE STAIR-Z
: NEXT-STAIR ( sector -- sector' f ) \ behind a line of it, with the same floor
  0 BEGIN 2DUP SWAP S.#LINES @ < WHILE                                  ( sector i )
    2DUP SWAP S.LINES @ SWAP TH @ >R
    OVER R@ L.FRONT @ =  R@ L.FLAGS @ 4 AND AND IF
      OVER S.FLOORPIC @ R@ L.BACK @ S.FLOORPIC @ = IF  80000 STAIR-Z +!
        R@ L.BACK @ S.SPECIALDATA @ 0= IF 2DROP R> L.BACK @ -1 EXIT THEN THEN THEN
  R> DROP 1+ REPEAT DROP 0 ;
: STAIRS-FROM ( sector -- ) \ each 8 higher than the one before
  DUP S.FLOOR @ 80000 + STAIR-Z !
  BEGIN STAIR-Z @ OVER 1 4000 FLOOR-TO DROP  NEXT-STAIR 0= UNTIL  THE-SECTOR ! ;
: OUTSIDE   ( hole ring -- sector ) S.LINES @ BEGIN 2DUP @ L.BACK @ = WHILE 4 + REPEAT NIP @ L.BACK @ ;
: DONUT     ( hole -- ) \ it sinks, and the ring around it rises, to the height outside
  DUP DUP S.LINES @ @ SWAP NEIGHBOR  2DUP OUTSIDE                       ( hole ring outside )
  SWAP OVER S.FLOOR @ SWAP 1 8000 FLOOR-TO  OVER S.FLOORPIC @ SWAP K.PIC !
  S.FLOOR @ SWAP -1 8000 FLOOR-TO DROP ;

\ --- lifts ---
: LIFT-THINK ( lift -- )
  DUP K.DIR @ 0= IF DUP RUN-OUT? IF
    DUP K.SECTOR @ S.FLOOR @ OVER K.LOW @ = IF 1 ELSE -1 THEN DSPSTART SET-OFF ELSE DROP THEN EXIT THEN
  DUP DUP K.SECTOR @ S.FLOOR  OVER DUP K.DIR @ 0< IF K.LOW ELSE K.HIGH THEN @ MOVE-PLANE
  OVER K.SPEED @ 8000 = IF OVER RUMBLE THEN                             \ see LIFT-NEXT
  DUP 0= IF 2DROP EXIT THEN
  2 = IF DUP DSPSTOP MOVER-SOUND                                        \ it is there
    DUP K.DIR @ 0< IF 69 OVER K.COUNT !  0 SWAP K.DIR ! ELSE STOP THEN  \ 3 seconds
  ELSE DUP K.DIR @ 0< IF DROP ELSE -1 DSPSTART SET-OFF THEN THEN ;
: LIFT      ( sector -- )
  DUP DSPSTART SECTOR-SOUND  DUP -1 40000 ['] LIFT-THINK MOVER  OVER LOWEST OVER K.LOW !  SWAP S.FLOOR @ SWAP K.HIGH ! ;
: LIFT-NEXT ( sector -- ) \ up for good, with the floor of the sector in front of the line
  DUP DSSTNMOV SECTOR-SOUND  DUP 1 8000 ['] LIFT-THINK MOVER  OVER S.FLOOR @ OVER K.LOW !  OVER NEXT-UP SWAP K.HIGH !
  THE-LINE @ L.FRONT @ S.FLOORPIC @ OVER S.FLOORPIC !  0 SWAP S.SPECIAL ! ;

\ --- lights ---
: LIGHT     ( k -- a ) K.SECTOR @ S.LIGHT ;
: LIT       ( sector xt -- k ) \ between its own light and the darkest around
  OVER 0 SWAP S.SPECIAL !  EFFECT
  DUP LIGHT @ OVER K.HIGH !  DUP K.SECTOR @ DARKEST OVER K.LOW ! ;
: SHINE     ( tics value k -- ) DUP >R LIGHT ! R> K.COUNT ! ;
: FLASH-THINK ( k -- )
  DUP RUN-OUT? 0= IF DROP EXIT THEN
  DUP LIGHT @ OVER K.HIGH @ = IF 7 OVER K.LOW @ ELSE 40 OVER K.HIGH @ THEN
  SWAP RANDOM AND 1+ SWAP ROT SHINE ;
: STROBE-THINK ( k -- )
  DUP RUN-OUT? 0= IF DROP EXIT THEN
  DUP LIGHT @ OVER K.LOW @ = IF 5 OVER K.HIGH @ ELSE DUP K.WAIT @ OVER K.LOW @ THEN ROT SHINE ;
: GLOW-THINK ( k -- )
  DUP K.DIR @ 8 * OVER LIGHT +!
  DUP LIGHT @ OVER K.DIR @ 0< IF OVER K.LOW @ > ELSE OVER K.HIGH @ < THEN IF DROP EXIT THEN
  DUP K.DIR DUP @ NEGATE SWAP !  DUP K.DIR @ 8 * SWAP LIGHT +! ;        \ and back
: STROBE    ( sector tics-dark -- k )
  SWAP ['] STROBE-THINK LIT SWAP OVER K.WAIT !
  DUP K.LOW @ OVER K.HIGH @ = IF 0 OVER K.LOW ! THEN ;
: DARKEN    ( line -- f ) \ the sectors with its tag
  L.TAG @ SECTORS @ #SECTORS @ FOR 2DUP S.TAG @ = IF 23 OVER S.LIGHT ! THEN /SECTOR + NEXT 2DROP -1 ;

\ --- switches: textures SW1.. and SW2.. ---
: NAMES,    ( "name" ... ; ) BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE DUP C, S, REPEAT 2DROP 0 C, ALIGN ;
CREATE SWNAMES NAMES, BRCOM BRN1 BRN2 BRNGN BROWN COMM COMP DIRT EXIT GRAY GRAY1 METAL PIPE SLAD
  STARG STON1 STON2 STONE STRTN ;
13 2* CONSTANT #SWITCHES
CREATE SWITCHES #SWITCHES 4 * ALLOT      \ texture numbers, off and on
CREATE SWNAME S" SW1     " S, ALIGN
: SWITCH-PIC ( a u digit -- texture )
  SWNAME 2 + C!  DUP >R SWNAME 3 + SWAP MOVE  SWNAME R> 3 + TEXTURE# MUST ;
: SWITCH-INIT
  SWNAMES SWITCHES BEGIN OVER C@ WHILE                                  ( name entry )
    OVER COUNT 31 SWITCH-PIC OVER !  OVER COUNT 32 SWITCH-PIC OVER 4 + !
  8 + SWAP COUNT + SWAP REPEAT 2DROP ;
: SHOWN     ( side texture -- address | 0 ) \ where is it on that side
  >R  DUP D.TOP @ R@ = IF D.TOP ELSE DUP D.MID @ R@ = IF D.MID ELSE
    DUP D.BOTTOM @ R@ = IF D.BOTTOM ELSE DROP 0 THEN THEN THEN  R> DROP ;
\ A pressed button is a thinker that puts the old texture back after a second.
\ It has its line in KIND, the place of the texture in SECTOR, and the texture in PIC
: BUTTON-THINK ( k -- ) 
  DUP RUN-OUT? IF DUP K.PIC @ OVER K.SECTOR @ !  DUP K.KIND @ L.FRONT @ DSSWTCHN SECTOR-SOUND
    RETIRE ELSE DROP THEN ;
: PRESSED?  ( line -- f )
  THINKERS T.NEXT @ BEGIN DUP THINKERS = 0= WHILE
    DUP T.FN @ ['] BUTTON-THINK = IF 2DUP K.KIND @ = IF 2DROP -1 EXIT THEN THEN
  T.NEXT @ REPEAT 2DROP 0 ;
: BUTTON    ( line address texture -- )
  ROT DUP PRESSED? IF 2DROP DROP EXIT THEN                              ( address texture line )
  ROT ['] BUTTON-THINK EFFECT  SWAP OVER K.KIND !  SWAP OVER K.PIC !  23 SWAP K.COUNT ! ;
: PRESS     ( line back? -- ) \ change the picture of the switch
  0 BEGIN DUP #SWITCHES < WHILE                                         ( line back? i )
    >R OVER L.SIDES @ >SIDE SWITCHES R@ TH @ SHOWN ?DUP IF
      DSSWTCHN SOUND0  DUP @ SWAP  SWITCHES R> 1 XOR TH @ OVER !  SWAP                   ( line back? address texture )
      ROT IF BUTTON ELSE 2DROP DROP THEN EXIT THEN
  R> 1+ REPEAT 2DROP DROP ;

\ --- what the special lines do: ( line -- f ), with WHO set it off ---
VARIABLE WHO  VARIABLE FROM-SIDE
VARIABLE LEAVING                         \ the level is done: 1, or 2 by the secret exit
VARIABLE TOTALKILLS  VARIABLE TOTALITEMS  VARIABLE TOTALSECRETS
: RAISE-FLOOR ( line -- f ) ['] FLOOR-UP TAGGED ;
: RAISE-NEXT  ( line -- f ) ['] FLOOR-NEXT TAGGED ;
: LOWER-FLOOR ( line -- f ) ['] FLOOR-DOWN TAGGED ;
: LOWER-FAST  ( line -- f ) ['] FLOOR-FAST TAGGED ;
: RAISE-CHANGE ( line -- f ) ['] LIFT-NEXT TAGGED ;
: RUN-LIFT    ( line -- f ) ['] LIFT TAGGED ;
: STAIRS      ( line -- f ) ['] STAIRS-FROM TAGGED ;
: DONUTS      ( line -- f ) ['] DONUT TAGGED ;
: CREAK       ( sector -- sector ) \ unless it is open already
  DUP LINTEL 40000 - OVER S.CEIL @ = 0= IF DUP DSDOROPN SECTOR-SOUND THEN ;
: DOOR-0      ( sector -- ) CREAK 0 DOOR ;
: DOOR-1      ( sector -- ) CREAK 1 DOOR ;
: DOOR-2      ( sector -- ) DUP DSDORCLS SECTOR-SOUND 2 DOOR ;
: RAISE-DOOR  ( line -- f ) ['] DOOR-0 TAGGED ;
: OPEN-DOOR   ( line -- f ) ['] DOOR-1 TAGGED ;
: CLOSE-DOOR  ( line -- f ) ['] DOOR-2 TAGGED ;
: FINISH      ( line -- f ) DROP 1 LEAVING ! -1 ;
: SECRET      ( line -- f ) DROP 2 LEAVING ! -1 ;
: MANUAL      ( line -- 0 ) \ a door opened by hand, the sector behind the line
  DUP L.BACK @  OVER L.SPECIAL @ 1F < 0= >R                             ( line sector ; stays open? )
  R@ 0= OVER S.SPECIALDATA @ AND IF                                     \ turn it around
    S.SPECIALDATA @ K.DIR DUP @ -1 = IF 1 SWAP ! ELSE WHO @ M.PLAYER @ IF -1 SWAP ! ELSE DROP THEN THEN
  ELSE DUP DSDOROPN SECTOR-SOUND  R@ 1 AND DOOR  R@ IF 0 OVER L.SPECIAL ! THEN THEN  R> 2DROP 0 ;
: KEYED       ( line card a u -- 0 )
  ROT PLAYER P.CARDS SWAP TH @ IF 2DROP WHO @ M.PLAYER @ IF MANUAL EXIT THEN
  ELSE WHO @ M.PLAYER @ IF SAY DSOOF SOUND0 ELSE 2DROP THEN THEN DROP 0 ;
: BLUE-DOOR   ( line -- 0 ) 0 S" You need a blue key to open this door" KEYED ;
: YELLOW-DOOR ( line -- 0 ) 1 S" You need a yellow key to open this door" KEYED ;
: RED-DOOR    ( line -- 0 ) 2 S" You need a red key to open this door" KEYED ;
: EXIT-OF     ( line -- mobj | 0 ) \ where its teleporter leads to
  L.TAG @ THINKERS T.NEXT @ BEGIN DUP THINKERS = 0= WHILE               ( tag thinker )
    DUP T.FN @ 'THINK @ = IF DUP M.TYPE @ MT_TELEPORTMAN = IF
      2DUP ITS-SECTOR S.TAG @ = IF NIP EXIT THEN THEN THEN
  T.NEXT @ REPEAT 2DROP 0 ;
: TELEPORT    ( line -- f )
  FROM-SIDE @ IF DROP 0 EXIT THEN  EXIT-OF DUP 0= IF EXIT THEN >R
  WHO @ DUP M.X @ SWAP DUP M.Y @ SWAP M.Z @                             ( old x y z )
  WHO @ R@ M.X @ R@ M.Y @ TELEPORT-TO 0= IF 2DROP DROP R> DROP 0 EXIT THEN
  WHO @ M.FLOOR @ DUP WHO @ M.Z !  WHO @ M.PLAYER @ IF DUP PLAYER P.VIEWHEIGHT @ + PLAYER P.VIEWZ ! THEN DROP
  MT_TFOG SPAWN DSTELEPT SOUND
  R@ M.ANGLE @ FINE DUP FINECOSINE 14 * R@ M.X @ +  SWAP FINESINE 14 * R@ M.Y @ +
  WHO @ M.Z @ MT_TFOG SPAWN DSTELEPT SOUND
  WHO @ M.PLAYER @ IF 12 WHO @ M.REACTION ! THEN
  R> M.ANGLE @ WHO @ M.ANGLE !  WHO @ HALT -1 ;

\ For every special: how it is set off, and the word. 1 by using it, 2 by walking over
\ it, 4 by a shot; 8 it works again and again; 10 monsters can do it too
CREATE SPECIALS 100 8 * ALLOT  SPECIALS 100 8 * 0 FILL
: SPECIAL,  ( xt how "number" ... ; ) \ numbers in decimal
  BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE
    DECIMAL VALUE HEX 8 * SPECIALS + >R 2DUP R@ 4 + ! R> ! REPEAT 2DROP 2DROP ;
' MANUAL 19 SPECIAL, 1 ;         ' MANUAL 1 SPECIAL, 31 ;
' BLUE-DOOR 1 SPECIAL, 26 ;      ' YELLOW-DOOR 1 SPECIAL, 27 ;      ' RED-DOOR 1 SPECIAL, 28 ;
' BLUE-DOOR 11 SPECIAL, 32 ;     ' YELLOW-DOOR 11 SPECIAL, 34 ;     ' RED-DOOR 11 SPECIAL, 33 ;
' STAIRS 1 SPECIAL, 7 ;          ' STAIRS 2 SPECIAL, 8 ;            ' DONUTS 1 SPECIAL, 9 ;
' FINISH 1 SPECIAL, 11 ;         ' SECRET 1 SPECIAL, 51 ;
' RAISE-NEXT 1 SPECIAL, 18 ;     ' RAISE-CHANGE 1 SPECIAL, 20 ;     ' RAISE-CHANGE 2 SPECIAL, 22 ;
' LOWER-FLOOR 1 SPECIAL, 23 ;    ' LOWER-FLOOR A SPECIAL, 82 ;
' LOWER-FAST 2 SPECIAL, 36 ;     ' LOWER-FAST 9 SPECIAL, 70 ;       ' LOWER-FAST A SPECIAL, 98 ;
' RAISE-FLOOR 2 SPECIAL, 5 ;     ' RAISE-FLOOR A SPECIAL, 91 ;
' RUN-LIFT 9 SPECIAL, 62 ;       ' RUN-LIFT 1A SPECIAL, 88 ;
' RAISE-DOOR 9 SPECIAL, 63 ;     ' RAISE-DOOR A SPECIAL, 90 ;
' OPEN-DOOR 1C SPECIAL, 46 ;     ' OPEN-DOOR A SPECIAL, 86 ;        ' OPEN-DOOR 1 SPECIAL, 103 ;
' CLOSE-DOOR A SPECIAL, 76 ;     ' CLOSE-DOOR 2 SPECIAL, 16 ;       ' OPEN-DOOR 2 SPECIAL, 2 ;
' DARKEN 2 SPECIAL, 35 ;         ' TELEPORT 1A SPECIAL, 97 ;
: SPECIAL-OF ( line -- a ) L.SPECIAL @ FF AND 8 * SPECIALS + ;
: HOW       ( line -- n ) SPECIAL-OF 4 + @ ;
: DO-IT     ( line -- f ) DUP SPECIAL-OF @ EXECUTE ;
: MAY?      ( line way -- f ) OVER HOW AND  SWAP HOW 10 AND WHO @ M.PLAYER @ OR 0= 0= AND ;
: SPENT     ( line -- ) DUP HOW 8 AND IF DROP ELSE 0 SWAP L.SPECIAL ! THEN ;
: CROSS     ( line side mobj -- )
  DUP M.INFO @ I.FLAGS @ MF_MISSILE AND IF 2DROP DROP EXIT THEN
  WHO !  FROM-SIDE !  DUP 2 MAY? IF DUP DO-IT DROP SPENT ELSE DROP THEN ;
' CROSS 'CROSS !
: SHOOT     ( mobj line -- ) SWAP WHO !  DUP 4 MAY? IF DUP DO-IT DROP -1 PRESS ELSE DROP THEN ;
' SHOOT 'SHOOT !
: USE       ( line side mobj -- f ) \ f: for a monster, it may have opened a door
  WHO !  IF DROP 0 EXIT THEN
  DUP L.FLAGS @ 20 AND WHO @ M.PLAYER @ 0= AND IF DROP 0 EXIT THEN      \ no monster finds secrets
  DUP 1 MAY? 0= IF DROP WHO @ M.PLAYER @ EXIT THEN
  DUP DO-IT IF DUP SPENT DUP L.SPECIAL @ PRESS ELSE DROP THEN -1 ;
: USE-PAST  ( cut -- f )
  CUT.LINE @ DUP L.SPECIAL @ 0= IF
    OPENING OPENRANGE @ 0> DUP 0= IF PLAYER P.MO @ DSNOWAY SOUND THEN EXIT THEN
  DUP PLAYER P.MO @ DUP M.X @ SWAP M.Y @ ROT LINE-SIDE  PLAYER P.MO @ USE DROP 0 ;
: USE-LINES ( -- ) \ what is up to 40 in front of the player
  PLAYER P.MO @ DUP M.X @ OVER M.Y @ ROT M.ANGLE @ FINE                 ( x y angle )
  >R 2DUP SWAP R@ FINECOSINE 40 * +  SWAP R> FINESINE 40 * +  0 ['] USE-PAST TRAVERSE DROP ;

\ --- what a sector does to the player who stands in it ---
: BURN      ( n -- ) LEVELTIME @ 1F AND IF DROP ELSE >R PLAYER P.MO @ 0 0 R> DAMAGE THEN ;
: STAND     ( -- )
  PLAYER P.MO @ DUP ITS-SECTOR DUP S.SPECIAL @ 0= IF 2DROP EXIT THEN    ( mobj sector )
  SWAP M.Z @ OVER S.FLOOR @ = 0= IF DROP EXIT THEN
  DUP S.SPECIAL @  DUP 9 = IF DROP 0 SWAP S.SPECIAL ! 1 PLAYER P.SECRETS +! EXIT THEN  NIP
  PLAYER P.POWERS 3 TH @                                                ( special suit )
  OVER 5 = IF DUP 0= IF A BURN THEN THEN
  OVER 7 = IF DUP 0= IF 5 BURN THEN THEN
  OVER 10 = IF DUP 0= IF -1 ELSE RANDOM 5 < THEN IF 14 BURN THEN THEN
  DROP B = IF                                                           \ the end of the episode
    PLAYER P.CHEATS DUP @ -3 AND SWAP !  14 BURN  PLAYER P.HEALTH @ B < IF 1 LEAVING ! THEN THEN ;

\ --- at the start of a level, and each tic ---
: SCROLL    ( k -- ) FRACUNIT SWAP K.SECTOR @ D.XOFF +! ;                \ a wall; SECTOR is a side
: LIGHT-UP  ( sector special -- ) \ 1 flashes; 2, 3, C, D blink, the last two all together; 8 glows
  DUP 1 = IF DROP ['] FLASH-THINK LIT  RANDOM 40 AND 1+ SWAP K.COUNT ! EXIT THEN
  DUP 8 = IF DROP ['] GLOW-THINK LIT  -1 SWAP K.DIR ! EXIT THEN
  DUP 3 = OVER C = OR IF 23 ELSE F THEN SWAP >R STROBE                  \ tics dark
  R> 4 < IF RANDOM 7 AND 1+ ELSE 1 THEN SWAP K.COUNT ! ;
CREATE LIGHTS S" 01110000100011" S, ALIGN \ which specials are lights
: START-SPECIALS
  0 LEAVING !  0 TOTALSECRETS !
  SECTORS @ #SECTORS @ FOR
    DUP S.SPECIAL @  DUP 9 = IF 1 TOTALSECRETS +! THEN
    DUP E U< IF DUP LIGHTS + C@ 31 = IF 2DUP LIGHT-UP THEN THEN DROP
  /SECTOR + NEXT DROP
  LINES @ #LINES @ FOR DUP L.SPECIAL @ 30 = IF DUP L.SIDES @ >SIDE ['] SCROLL EFFECT DROP THEN
  /LINE + NEXT DROP ;
S" NUKAGE1" FLAT# CONSTANT NUKAGE
VARIABLE SLADRIP                         \ texture number of SLADRIP1
: PLAY-INIT SWITCH-INIT  S" SLADRIP1" TEXTURE# SLADRIP ! ;
: ANIMATE   ( array first -- ) \ three pictures, 8 tics each
  3 FOR DUP R@ 1- +  DUP LEVELTIME @ 3 >> + 3 MOD                       ( array first i n )
    >R OVER R> +  >R >R OVER R> TH R> SWAP ! NEXT 2DROP ;
: UPDATE-SPECIALS  FLAT-NOW NUKAGE ANIMATE  TEXTURE-NOW SLADRIP @ ANIMATE ;
