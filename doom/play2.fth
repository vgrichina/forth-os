\ play2.fth: things: states, harm, pickups, movement, shots. From p_mobj.c, p_map.c,
\ p_inter.c and the basics of p_pspr.c.
HEX

1 CONSTANT MF_SPECIAL       2 CONSTANT MF_SOLID         4 CONSTANT MF_SHOOTABLE
20 CONSTANT MF_AMBUSH       40 CONSTANT MF_JUSTHIT      80 CONSTANT MF_JUSTATTACKED
100 CONSTANT MF_SPAWNCEILING                            200 CONSTANT MF_NOGRAVITY
400 CONSTANT MF_DROPOFF     800 CONSTANT MF_PICKUP      1000 CONSTANT MF_NOCLIP
4000 CONSTANT MF_FLOAT      8000 CONSTANT MF_TELEPORT   10000 CONSTANT MF_MISSILE
20000 CONSTANT MF_DROPPED   40000 CONSTANT MF_SHADOW    80000 CONSTANT MF_NOBLOOD
100000 CONSTANT MF_CORPSE   200000 CONSTANT MF_INFLOAT  400000 CONSTANT MF_COUNTKILL
800000 CONSTANT MF_COUNTITEM
MF_SHOOTABLE MF_FLOAT + MF_NOGRAVITY + CONSTANT MF_LIVING
MF_CORPSE MF_DROPOFF + CONSTANT MF_DEAD

DECIMAL
0 CONSTANT MT_PLAYER        1 CONSTANT MT_POSSESSED     2 CONSTANT MT_SHOTGUY
15 CONSTANT MT_BRUISER      16 CONSTANT MT_BRUISERSHOT  31 CONSTANT MT_TROOPSHOT
33 CONSTANT MT_ROCKET       37 CONSTANT MT_PUFF         38 CONSTANT MT_BLOOD
39 CONSTANT MT_TFOG         41 CONSTANT MT_TELEPORTMAN  63 CONSTANT MT_CLIP
77 CONSTANT MT_SHOTGUN

\ --- the weapon in the player's hands ---
10 CONSTANT NOCHANGE                     \ P.PENDING when no other weapon is on its way
7 CONSTANT CHAINSAW
\ Ammo (0 clips, 1 shells, 3 rockets), states up, down, ready, attack and flash
0 FIELD W.AMMO FIELD W.UP FIELD W.DOWN FIELD W.READY FIELD W.ATTACK FIELD W.FLASH CONSTANT /WEAPON
: NUMS,     ( n -- ) FOR NUM , NEXT ;
CREATE WEAPONS
6 NUMS, -1  4  3  2  5  0    \ fist
6 NUMS,  0 12 11 10 13 17    \ pistol
6 NUMS,  1 20 19 18 21 30    \ shotgun
6 NUMS,  0 51 50 49 52 55    \ chaingun
6 NUMS,  3 59 58 57 60 63    \ rocket launcher
6 NUMS,  0  0  0  0  0  0    \ plasma gun and BFG are not in the shareware
6 NUMS,  0  0  0  0  0  0
6 NUMS, -1 70 69 67 71  0    \ chainsaw
HEX
: WEAPON    ( -- a ) PLAYER P.READY @ /WEAPON * WEAPONS + ;
: GUN       ( -- psprite ) PLAYER P.PSPRITES ;
: FLASH     ( -- psprite ) GUN /PSPRITE + ;
: SET-PSPRITE ( state# psprite -- ) \ actions get ( psprite -- )
  >R BEGIN DUP 0= IF R> PS.STATE ! EXIT THEN
    >STATE DUP R@ PS.STATE !  DUP ST.TICS @ R@ PS.TICS !
    ST.ACTION @ ?DUP IF R@ SWAP EXECUTE THEN
    R@ PS.STATE @ DUP 0= IF R> 2DROP EXIT THEN
    ST.NEXT @  R@ PS.TICS @
  UNTIL R> 2DROP ;
: LOWER-GUN WEAPON W.DOWN @ GUN SET-PSPRITE ;

\ --- things come and go ---
VARIABLE NIGHTMARE                       \ they are fast, and return
: REMOVE    ( mobj -- ) DUP HUSH DUP UNLINK RETIRE ;
: SET-STATE ( mobj state# -- f ) \ actions get ( mobj -- ). 0: it is gone
  BEGIN DUP 0= IF OVER M.STATE !  REMOVE 0 EXIT THEN
    >STATE 2DUP SWAP M.STATE !
    2DUP ST.TICS @ SWAP M.TICS !  2DUP ST.SPRITE @ SWAP M.SPRITE !  2DUP ST.FRAME @ SWAP M.FRAME !
    2DUP ST.ACTION @ ?DUP IF EXECUTE ELSE DROP THEN
    ST.NEXT @  OVER M.TICS @
  UNTIL 2DROP -1 ;
: STATE!    ( mobj state# -- ) SET-STATE DROP ;
: STATE?    ( mobj state# -- f ) >STATE SWAP M.STATE @ = ;
MININT CONSTANT ON-FLOOR   MAXINT CONSTANT ON-CEILING    \ for z
VARIABLE 'THINK                          \ what a thing does each tic, see THINK
: SPAWN     ( x y z type -- mobj )
  NEW >R  DUP R@ M.TYPE !  >INFO DUP R@ M.INFO !                        ( x y z info )
  DUP I.RADIUS @ R@ M.RADIUS !  DUP I.HEIGHT @ R@ M.HEIGHT !
  DUP I.FLAGS @ R@ M.FLAGS !  DUP I.HEALTH @ R@ M.HEALTH !
  NIGHTMARE @ 0= IF DUP I.REACTION @ R@ M.REACTION ! THEN
  RANDOM 3 AND R@ M.LASTLOOK !
  I.SPAWN @ >STATE DUP R@ M.STATE !
  DUP ST.TICS @ R@ M.TICS !  DUP ST.SPRITE @ R@ M.SPRITE !  ST.FRAME @ R@ M.FRAME !
  ROT R@ M.X !  SWAP R@ M.Y !  R@ LINK
  R@ ITS-SECTOR DUP S.FLOOR @ R@ M.FLOOR !  S.CEIL @ R@ M.CEIL !
  DUP ON-FLOOR = IF DROP R@ M.FLOOR @ THEN
  DUP ON-CEILING = IF DROP R@ M.CEIL @ R@ M.HEIGHT @ - THEN  R@ M.Z !
  R@ 'THINK @ THINKER  R> ;
: JITTER    ( mobj -- ) M.TICS DUP @ RANDOM 3 AND - 1 MAX SWAP ! ;  \ up to 3 tics less
: HALT      ( mobj -- ) 0 OVER M.MOMX !  0 OVER M.MOMY !  0 SWAP M.MOMZ ! ;
: PUSH      ( dx dy mobj -- ) SWAP OVER M.MOMY +! M.MOMX +! ;

\ --- harm ---
CREATE MESSAGE 40 ALLOT
: SAY       ( a u -- ) 3F MIN DUP MESSAGE C!  MESSAGE 1+ SWAP MOVE  MESSAGE PLAYER P.MESSAGE ! ;
: DROP-ITEM ( mobj -- )
  0 OVER M.TYPE @ MT_POSSESSED = IF DROP MT_CLIP THEN  OVER M.TYPE @ MT_SHOTGUY = IF DROP MT_SHOTGUN THEN
  ?DUP IF >R DUP M.X @ SWAP M.Y @ ON-FLOOR R> SPAWN MF_DROPPED M+ ELSE DROP THEN ;
: KILL      ( mobj -- )
  DUP MF_LIVING M-  DUP MF_DEAD M+
  DUP M.HEIGHT DUP @ 2 >> SWAP !
  DUP MF_COUNTKILL M? IF 1 PLAYER P.KILLS +! THEN
  DUP M.PLAYER @ IF DUP MF_SOLID M-  1 PLAYER P.STATE !  LOWER-GUN THEN
  DUP M.INFO @ >R  DUP M.HEALTH @ R@ I.HEALTH @ NEGATE < R@ I.XDEATH @ AND    \ to pieces?
  ?DUP 0= IF R@ I.DEATH @ THEN  R> DROP  OVER SWAP STATE!
  DUP JITTER DROP-ITEM ;
: ARMOR-TAKES ( damage -- damage' )
  PLAYER P.ARMORTYPE @ ?DUP IF 1 = IF 3 ELSE 2 THEN OVER SWAP S/        ( damage saved )
    PLAYER P.ARMOR @ 2DUP < IF DROP ELSE NIP 0 PLAYER P.ARMORTYPE ! THEN
    DUP NEGATE PLAYER P.ARMOR +! - THEN ;
VARIABLE HARM  VARIABLE SOURCE  VARIABLE INFLICTOR
: THRUST    ( target -- )
  >R  INFLICTOR @ M.X @ INFLICTOR @ M.Y @ R@ M.X @ R@ M.Y @ P>ANGLE2
  HARM @ 2000 * 64 * R@ M.INFO @ I.MASS @ S/                            ( angle thrust )
  HARM @ 28 <  HARM @ R@ M.HEALTH @ > AND  R@ M.Z @ INFLICTOR @ M.Z @ - 400000 > AND IF
    RANDOM 1 AND IF 4 * SWAP MININT + SWAP THEN THEN                    \ falls forward
  SWAP POLAR R> PUSH ;
: SAWN?     ( -- f ) \ the chainsaw does not push
  SOURCE @ DUP IF M.PLAYER @ DUP IF DROP PLAYER P.READY @ CHAINSAW = THEN THEN ;
: HURT-PLAYER ( mobj -- f ) \ 0: it does not count
  DUP ITS-SECTOR S.SPECIAL @ B = IF HARM @ OVER M.HEALTH @ 1- MIN HARM ! THEN DROP  \ the level's end
  PLAYER P.CHEATS @ 2 AND IF HARM @ 3E8 < IF 0 EXIT THEN THEN           \ god mode
  HARM @ ARMOR-TAKES HARM !
  PLAYER P.HEALTH @ HARM @ - 0 MAX PLAYER P.HEALTH !
  SOURCE @ PLAYER P.ATTACKER !
  PLAYER P.DAMAGE @ HARM @ + 64 MIN PLAYER P.DAMAGE ! -1 ;
: DAMAGE    ( mobj inflictor source damage -- ) \ by a missile or a monster, sent by; or 0
  HARM ! SOURCE ! INFLICTOR !  >R
  R@ MF_SHOOTABLE M? 0= R@ M.HEALTH @ 0> 0= OR IF R> DROP EXIT THEN
  R@ M.PLAYER @ SKILL @ 0= AND IF HARM @ 1 >> HARM ! THEN
  INFLICTOR @ IF R@ MF_NOCLIP M? 0= IF SAWN? 0= IF R@ THRUST THEN THEN THEN
  R@ M.PLAYER @ IF R@ HURT-PLAYER 0= IF R> DROP EXIT THEN THEN
  HARM @ NEGATE R@ M.HEALTH +!  R@ M.HEALTH @ 0> 0= IF R> KILL EXIT THEN
  RANDOM R@ M.INFO @ I.CHANCE @ < IF
    R@ MF_JUSTHIT M+  R@ R@ M.INFO @ I.PAIN @ STATE! THEN
  0 R@ M.REACTION !
  R@ M.THRESHOLD @ 0= SOURCE @ 0= 0= AND SOURCE @ R@ = 0= AND IF        \ get back at them
    SOURCE @ R@ M.TARGET !  64 R@ M.THRESHOLD !
    R@ M.INFO @ DUP I.SEE @ SWAP I.SPAWN @ R@ SWAP STATE? AND ?DUP IF R@ SWAP STATE! THEN
  THEN R> DROP ;

\ --- pickups: handlers get ( special n -- f ), 0 to leave it there ---
: TH        ( array n -- a ) 4 * + ;
: HEALTH!   ( n max -- ) MIN DUP PLAYER P.HEALTH ! PLAYER P.MO @ M.HEALTH ! ;
: HEALTH    ( special n -- f ) NIP PLAYER P.HEALTH @ + C8 HEALTH! -1 ;
: MEDICINE  ( special n -- f ) NIP PLAYER P.HEALTH @ DUP 64 < IF + 64 HEALTH! -1 ELSE 2DROP 0 THEN ;
: ARMOR     ( special n -- f )
  NIP DUP 64 * PLAYER P.ARMOR @ OVER < IF PLAYER P.ARMOR ! PLAYER P.ARMORTYPE ! -1 ELSE 2DROP 0 THEN ;
: ARMOR-BONUS ( special n -- f )
  2DROP PLAYER P.ARMOR @ 1+ C8 MIN PLAYER P.ARMOR !  PLAYER P.ARMORTYPE DUP @ 1 MAX SWAP ! -1 ;
: CARD      ( special n -- f ) NIP PLAYER P.CARDS SWAP TH DUP @ 0= IF 6 PLAYER P.BONUS ! THEN -1 SWAP ! -1 ;
DECIMAL CREATE LASTS 6 NUMS, 1050 1 2100 2100 1 4200 HEX      \ tics
: POWER     ( special n -- f ) \ 2 invisible, 3 suit, 4 map, 5 light
  NIP PLAYER P.POWERS OVER TH  OVER 4 = IF DUP @ IF 2DROP 0 EXIT THEN THEN
  OVER 2 = IF PLAYER P.MO @ MF_SHADOW M+ THEN  LASTS ROT TH @ SWAP ! -1 ;
CREATE CLIPS A , 4 , 14 , 1 ,
: OWNED     ( weapon -- f ) PLAYER P.OWNED SWAP TH @ ;
: BETTER    ( ammo -- ) \ take a weapon for ammo that had run out
  PLAYER P.READY @ SWAP                                                 ( ready ammo )
  DUP 0= IF DROP 0= IF 3 OWNED IF 3 ELSE 1 THEN PLAYER P.PENDING ! THEN EXIT THEN
  1 = IF 2 < IF 2 OWNED IF 2 PLAYER P.PENDING ! THEN THEN EXIT THEN
  0= IF 4 OWNED IF 4 PLAYER P.PENDING ! THEN THEN ;
: GIVE-AMMO ( clips ammo -- f ) \ 0 clips: half of one
  >R  PLAYER P.AMMO R@ TH @ PLAYER P.MAXAMMO R@ TH @ = IF R> 2DROP 0 EXIT THEN
  CLIPS R@ TH @ SWAP ?DUP IF * ELSE 1 >> THEN
  SKILL @ DUP 0= SWAP 4 = OR IF 2* THEN
  PLAYER P.AMMO R@ TH DUP >R @ SWAP OVER + R> R@ SWAP >R                ( old new ammo )
  PLAYER P.MAXAMMO SWAP TH @ MIN R> !                                   ( old )
  R> SWAP IF DROP ELSE BETTER THEN -1 ;
: AMMO      ( special n -- f ) \ n: clips and kind, a hex digit each
  SWAP MF_DROPPED M? IF F AND THEN DUP 4 >> SWAP F AND GIVE-AMMO ;
: BACKPACK  ( special n -- f )
  2DROP 4 FOR PLAYER P.BACKPACK @ 0= IF PLAYER P.MAXAMMO R@ 1- TH DUP @ 2* SWAP ! THEN NEXT
  -1 PLAYER P.BACKPACK !  0 BEGIN DUP 4 < WHILE 1 OVER GIVE-AMMO DROP 1+ REPEAT ;
: ARM       ( special weapon -- f )
  DUP /WEAPON * WEAPONS + W.AMMO @ DUP 0< IF DROP NIP 0 ELSE
    ROT MF_DROPPED M? IF 1 ELSE 2 THEN SWAP GIVE-AMMO THEN SWAP         ( ammo? weapon )
  DUP OWNED IF DROP ELSE DUP PLAYER P.PENDING !  -1 PLAYER P.OWNED ROT TH !  DROP -1 THEN ;
CREATE PICKUPS #SPRITES 4 * ALLOT  PICKUPS #SPRITES 4 * 0 FILL
VARIABLE CHIME  DSITEMUP CHIME !         \ the sound of those that follow
: PICKUP    ( n xt "sprite" "message" -- )
  HERE PICKUPS PARSE-NAME SPRITE# TH !  , , CHIME @ ,  A PARSE DUP C, S, ALIGN ;
1 ' HEALTH PICKUP BON1 Picked up a health bonus.
A ' MEDICINE PICKUP STIM Picked up a stimpack.
19 ' MEDICINE PICKUP MEDI Picked up a medikit.
1 ' ARMOR PICKUP ARM1 Picked up the armor.
2 ' ARMOR PICKUP ARM2 Picked up the MegaArmor!
1 ' ARMOR-BONUS PICKUP BON2 Picked up an armor bonus.
0 ' CARD PICKUP BKEY Picked up a blue keycard.
1 ' CARD PICKUP YKEY Picked up a yellow keycard.
2 ' CARD PICKUP RKEY Picked up a red keycard.
DSGETPOW CHIME !
64 ' HEALTH PICKUP SOUL Supercharge!
2 ' POWER PICKUP PINS Partial Invisibility
3 ' POWER PICKUP SUIT Radiation Shielding Suit
4 ' POWER PICKUP PMAP Computer Area Map
5 ' POWER PICKUP PVIS Light Amplification Visor
DSITEMUP CHIME !
10 ' AMMO PICKUP CLIP Picked up a clip.
50 ' AMMO PICKUP AMMO Picked up a box of bullets.
11 ' AMMO PICKUP SHEL Picked up 4 shotgun shells.
51 ' AMMO PICKUP SBOX Picked up a box of shotgun shells.
13 ' AMMO PICKUP ROCK Picked up a rocket.
53 ' AMMO PICKUP BROK Picked up a box of rockets.
1 ' BACKPACK PICKUP BPAK Picked up a backpack full of ammo!
DSWPNUP CHIME !
2 ' ARM PICKUP SHOT You got the shotgun!
3 ' ARM PICKUP MGUN You got the chaingun!
4 ' ARM PICKUP LAUN You got the rocket launcher!
7 ' ARM PICKUP CSAW A chainsaw!  Find some meat!
: TOUCH     ( special toucher -- )
  DUP M.HEALTH @ 0> 0= IF 2DROP EXIT THEN
  OVER M.Z @ OVER M.Z @ -  SWAP M.HEIGHT @ OVER < SWAP -80000 < OR IF DROP EXIT THEN   \ out of reach
  PICKUPS OVER M.SPRITE @ TH @ ?DUP 0= IF DROP EXIT THEN                ( special pickup )
  2DUP DUP 4 + @ SWAP @ EXECUTE IF
    DUP 8 + @ SOUND0  C + COUNT SAY  DUP MF_COUNTITEM M? IF 1 PLAYER P.ITEMS +! THEN  REMOVE  6 PLAYER P.BONUS +!
  ELSE 2DROP THEN ;

\ --- can a thing be there? ---
VARIABLE TM  VARIABLE TMX  VARIABLE TMY  \ the one that moves, and where to
CREATE TMBOX 10 ALLOT
VARIABLE TMFLOOR  VARIABLE TMCEIL  VARIABLE TMDROP       \ heights there; the lowest floor touched
VARIABLE LOWLINE                         \ the line that makes the ceiling so low, or 0
CREATE SPECHIT 100 ALLOT  VARIABLE #SPECHIT              \ special lines touched
: APART?    ( thing -- f ) \ TM will not touch it
  DUP M.RADIUS @ TM @ M.RADIUS @ + >R
  DUP M.X @ TMX @ - ABS R@ < 0=  SWAP M.Y @ TMY @ - ABS R> < 0= OR ;
: STOMP     ( thing -- f ) \ only the player can teleport into something
  DUP MF_SHOOTABLE M? 0= IF DROP -1 EXIT THEN
  DUP APART? OVER TM @ = OR IF DROP -1 EXIT THEN
  TM @ M.PLAYER @ IF TM @ DUP 2710 DAMAGE -1 ELSE DROP 0 THEN ;
: MISSILE-MEETS ( thing -- f )
  DUP M.Z @ OVER M.HEIGHT @ + TM @ M.Z @ < IF DROP -1 EXIT THEN        \ over it
  TM @ M.Z @ TM @ M.HEIGHT @ + OVER M.Z @ < IF DROP -1 EXIT THEN        \ under it
  TM @ M.TARGET @ ?DUP IF
    2DUP = IF 2DROP -1 EXIT THEN
    M.TYPE @ OVER M.TYPE @ = OVER M.TYPE @ AND IF DROP 0 EXIT THEN THEN \ monsters of a kind
  DUP MF_SHOOTABLE M? 0= IF MF_SOLID M? 0= EXIT THEN
  TM @ TM @ M.TARGET @  8 DICE TM @ M.INFO @ I.DAMAGE @ *  DAMAGE 0 ;
: MEET      ( thing -- f )
  DUP 7 M? 0= OVER TM @ = OR IF DROP -1 EXIT THEN                       \ solid, special or shootable
  DUP APART? IF DROP -1 EXIT THEN
  TM @ MF_MISSILE M? IF MISSILE-MEETS EXIT THEN
  DUP MF_SOLID M? 0= SWAP
  DUP MF_SPECIAL M? TM @ MF_PICKUP M? AND IF TM @ TOUCH ELSE DROP THEN ;
: CROSS-LINE? ( line -- f )
  TMBOX RIGHT @ OVER L.BOX LEFT @ >  OVER L.BOX RIGHT @ TMBOX LEFT @ > AND
  OVER L.BOX BOTTOM @ TMBOX TOP @ < AND  OVER L.BOX TOP @ TMBOX BOTTOM @ > AND 0= IF DROP -1 EXIT THEN
  TMBOX OVER BOX-SIDE -1 = 0= IF DROP -1 EXIT THEN
  DUP L.BACK @ 0= IF DROP 0 EXIT THEN
  TM @ MF_MISSILE M? 0= IF  TM @ M.PLAYER @ IF 1 ELSE 3 THEN            \ for all; for monsters
    OVER L.FLAGS @ AND IF DROP 0 EXIT THEN THEN
  DUP OPENING
  OPENTOP @ TMCEIL @ < IF OPENTOP @ TMCEIL !  DUP LOWLINE ! THEN
  OPENBOTTOM @ TMFLOOR @ MAX TMFLOOR !  LOWFLOOR @ TMDROP @ MIN TMDROP !
  DUP L.SPECIAL @ 0= 0= #SPECHIT @ 40 < AND IF SPECHIT #SPECHIT @ TH !  1 #SPECHIT +! ELSE DROP THEN -1 ;
: THINK-OF  ( mobj x y -- ) \ set what is above
  TMY ! TMX ! DUP TM ! M.RADIUS @
  TMY @ OVER + TMBOX TOP !  TMY @ OVER - TMBOX BOTTOM !  TMX @ OVER - TMBOX LEFT !  TMX @ + TMBOX RIGHT !
  TMX @ TMY @ IN-SUBSECTOR SS.SECTOR @ DUP S.CEIL @ TMCEIL !  S.FLOOR @ DUP TMFLOOR ! TMDROP !
  0 LOWLINE !  0 #SPECHIT !  1 VALIDCOUNT +! ;
: SPAN      ( margin -- x0 x1 y0 y1 ) \ blocks around TMBOX
  >R  TMBOX LEFT @ R@ - BMAPORGX @ >BLOCK  TMBOX RIGHT @ R@ + BMAPORGX @ >BLOCK
  TMBOX BOTTOM @ R@ - BMAPORGY @ >BLOCK  TMBOX TOP @ R> + BMAPORGY @ >BLOCK ;
: MEET-IN   ( bx by -- f ) ['] MEET BLOCK-THINGS ;
: LINES-IN  ( bx by -- f ) ['] CROSS-LINE? BLOCK-LINES ;
: STOMP-IN  ( bx by -- f ) ['] STOMP BLOCK-THINGS ;
: FREE?     ( mobj x y -- f )
  THINK-OF  TM @ MF_NOCLIP M? IF -1 EXIT THEN
  200000 SPAN ['] MEET-IN EACH IF 0 SPAN ['] LINES-IN EACH ELSE 0 THEN ;

\ --- moving ---
: PUT-AT    ( mobj x y -- )
  ROT >R R@ UNLINK  R@ M.Y ! R@ M.X !  TMFLOOR @ R@ M.FLOOR !  TMCEIL @ R@ M.CEIL !  R> LINK ;
: TELEPORT-TO ( mobj x y -- f )
  ROT >R  2DUP R@ ROT ROT THINK-OF  200000 SPAN ['] STOMP-IN EACH
  IF R> ROT ROT PUT-AT -1 ELSE 2DROP R> DROP 0 THEN ;
VARIABLE 'CROSS                          \ ( line side mobj -- ) what crossing a special line does
: CROSS-LINES ( x y mobj -- ) \ it came from x y
  >R BEGIN #SPECHIT @ DUP 1- #SPECHIT ! WHILE
    2DUP SPECHIT #SPECHIT @ TH @ DUP >R LINE-SIDE R> SWAP               ( x y line old )
    OVER R@ M.X @ R@ M.Y @ ROT LINE-SIDE OVER = IF 2DROP ELSE R@ 'CROSS @ EXECUTE THEN
  REPEAT 2DROP R> DROP ;
: FITS?     ( mobj -- f ) \ is there room, no step too high, and no deep fall for a monster
  DUP MF_NOCLIP M? IF DROP -1 EXIT THEN  >R
  TMCEIL @ R@ M.Z @ TMFLOOR @ MAX - R@ M.HEIGHT @ < 0=  TMFLOOR @ R@ M.Z @ - 180000 > 0= AND
  R> MF_DROPOFF M? 0= IF TMFLOOR @ TMDROP @ - 180000 > 0= AND THEN ;
: TRY-MOVE  ( mobj x y -- f )
  ROT >R  2DUP R@ ROT ROT FREE? DUP IF DROP R@ FITS? THEN 0= IF R> 2DROP DROP 0 EXIT THEN
  R@ M.X @ R@ M.Y @ 2SWAP R@ ROT ROT PUT-AT
  R@ MF_NOCLIP M? IF 2DROP R> DROP ELSE R> CROSS-LINES THEN -1 ;
: STEP-BY   ( mobj dx dy -- f ) ROT >R R@ M.Y @ + SWAP R@ M.X @ + SWAP R> ROT ROT TRY-MOVE ;

\ --- the player slides along walls ---
VARIABLE SLIDER  VARIABLE WALL  VARIABLE WALL-AT         \ nearest wall, and how far along the move
VARIABLE LEADX  VARIABLE LEADY  VARIABLE TRAILX  VARIABLE TRAILY \ corners that are first and last
: FEEL      ( cut -- f )
  DUP CUT.LINE @  DUP L.FLAGS @ 4 AND IF
    DUP OPENING  SLIDER @ M.HEIGHT @ DUP OPENRANGE @ >  SWAP OPENTOP @ SLIDER @ M.Z @ - > OR
    OPENBOTTOM @ SLIDER @ M.Z @ - 180000 > OR
  ELSE DUP SLIDER @ M.X @ SLIDER @ M.Y @ ROT LINE-SIDE 0= THEN          ( cut line wall? )
  0= IF 2DROP -1 EXIT THEN
  SWAP CUT.AT @ DUP WALL-AT @ < IF WALL-AT ! WALL ! ELSE 2DROP THEN 0 ;
: FEEL-FROM ( x y -- )
  OVER SLIDER @ M.MOMX @ +  OVER SLIDER @ M.MOMY @ +  0 ['] FEEL TRAVERSE DROP ;
: CORNERS   ( position momentum -- lead trail )
  SLIDER @ M.RADIUS @ SWAP 0> 0= IF NEGATE THEN  2DUP + ROT ROT - ;
: ALONG     ( dx dy line -- dx' dy' ) \ what is left of a move
  DUP L.SLOPE @ DUP 0= IF 2DROP DROP 0 EXIT THEN
  1 = IF DROP NIP 0 SWAP EXIT THEN
  >R 2DUP ANGLE-OF  R@ L.DX @ R@ L.DY @ ANGLE-OF
  SLIDER @ M.X @ SLIDER @ M.Y @ R> LINE-SIDE IF MININT + THEN           ( dx dy angle line's )
  SWAP OVER - DUP MININT U> IF MININT + THEN
  FINE FINECOSINE >R >R DISTANCE R> R> ROT F* SWAP POLAR ;
: STAIRSTEP ( -- ) SLIDER @ DUP 0 OVER M.MOMY @ STEP-BY IF DROP ELSE DUP M.MOMX @ 0 STEP-BY DROP THEN ;
: SLIDE-ONCE ( -- f ) \ 0: try again
  SLIDER @ M.X @ SLIDER @ M.MOMX @ CORNERS TRAILX ! LEADX !
  SLIDER @ M.Y @ SLIDER @ M.MOMY @ CORNERS TRAILY ! LEADY !
  FRACUNIT 1+ WALL-AT !
  LEADX @ LEADY @ FEEL-FROM  TRAILX @ LEADY @ FEEL-FROM  LEADX @ TRAILY @ FEEL-FROM
  WALL-AT @ FRACUNIT > IF STAIRSTEP -1 EXIT THEN
  WALL-AT @ 800 - DUP 0> IF                                             \ up to the wall
    SLIDER @ SWAP OVER M.MOMX @ OVER F* SWAP SLIDER @ M.MOMY @ F* STEP-BY 0= IF STAIRSTEP -1 EXIT THEN
  ELSE DROP THEN
  FRACUNIT WALL-AT @ - FRACUNIT MIN DUP 0> 0= IF DROP -1 EXIT THEN      \ then along it
  SLIDER @ M.MOMX @ OVER F* SWAP SLIDER @ M.MOMY @ F*  WALL @ ALONG
  2DUP SLIDER @ M.MOMY ! SLIDER @ M.MOMX !  SLIDER @ ROT ROT STEP-BY ;
: SLIDE     ( mobj -- ) SLIDER !  SLIDE-ONCE 0= IF SLIDE-ONCE 0= IF STAIRSTEP THEN THEN ;

\ --- what things do each tic ---
: BURST     ( missile -- ) DUP HALT  DUP DUP M.INFO @ I.DEATH @ STATE!  DUP JITTER
  DUP MF_MISSILE M-  DUP M.INFO @ I.GASP @ SOUND ;
: STOPPED   ( mobj -- ) \ it could not go there
  DUP M.PLAYER @ IF SLIDE EXIT THEN
  DUP MF_MISSILE M? 0= IF 0 OVER M.MOMX ! 0 SWAP M.MOMY ! EXIT THEN
  LOWLINE @ DUP IF L.BACK @ DUP IF S.CEILPIC @ SKYFLAT @ = THEN THEN IF REMOVE ELSE BURST THEN ;
: GONE?     ( mobj -- f ) T.FN @ 0= ;
: SLOW      ( mobj -- ) \ friction
  >R  R@ MF_MISSILE M?  R@ M.Z @ R@ M.FLOOR @ > OR IF R> DROP EXIT THEN
  R@ M.MOMX @ ABS R@ M.MOMY @ ABS MAX                                   ( speed )
  R@ MF_CORPSE M? OVER 4000 > AND  R@ M.FLOOR @ R@ ITS-SECTOR S.FLOOR @ = 0= AND IF R> 2DROP EXIT THEN
  1000 <  R@ M.PLAYER @ IF PLAYER P.CMD DUP C.FORWARD @ SWAP C.SIDE @ OR 0= AND THEN IF
    R@ M.PLAYER @ IF R@ M.STATE @ 96 >STATE - 4 /STATE * U< IF R@ 95 STATE! THEN THEN   \ stand
    0 R@ M.MOMX !  0 R> M.MOMY !
  ELSE R@ M.MOMX DUP @ E800 F* SWAP !  R> M.MOMY DUP @ E800 F* SWAP ! THEN ;
: CLAMP     ( a -- ) DUP @ -1E0000 MAX 1E0000 MIN SWAP ! ;
: XY-MOVE   ( mobj -- )
  DUP M.MOMX @ OVER M.MOMY @ OR 0= IF DROP EXIT THEN
  >R  R@ M.MOMX CLAMP  R@ M.MOMY CLAMP
  R@ M.MOMX @ R@ M.MOMY @ BEGIN                                         \ in halves if it is far
    2DUP MAX F0000 > IF 2DUP 1 >> SWAP 1 >> SWAP 2SWAP 2 S/ SWAP 2 S/ SWAP ELSE 0 0 2SWAP THEN
    R@ ROT ROT STEP-BY 0= IF R@ STOPPED  R@ GONE? IF 2DROP R> DROP EXIT THEN THEN
  2DUP OR 0= UNTIL 2DROP  R> SLOW ;
290000 CONSTANT VIEWHEIGHT
: Z-MOVE    ( mobj -- )
  >R  R@ M.PLAYER @ R@ M.Z @ R@ M.FLOOR @ < AND IF                      \ smooth steps up
    R@ M.Z @ R@ M.FLOOR @ - PLAYER P.VIEWHEIGHT +!
    VIEWHEIGHT PLAYER P.VIEWHEIGHT @ - 3 >> PLAYER P.DELTAVIEW ! THEN
  R@ M.MOMZ @ R@ M.Z +!
  R@ M.Z @ R@ M.FLOOR @ > IF
    R@ MF_NOGRAVITY M? 0= IF R@ M.MOMZ @ IF -10000 ELSE -20000 THEN R@ M.MOMZ +! THEN
  ELSE
    R@ M.PLAYER @ R@ M.MOMZ @ -80000 < AND IF
      R@ M.MOMZ @ 3 >> PLAYER P.DELTAVIEW !  R@ DSOOF SOUND THEN
    R@ M.MOMZ @ 0 MAX R@ M.MOMZ !  R@ M.FLOOR @ R@ M.Z !
    R@ MF_MISSILE M? IF R> BURST EXIT THEN
  THEN
  R@ M.Z @ R@ M.HEIGHT @ + R@ M.CEIL @ > IF
    R@ M.MOMZ @ 0 MIN R@ M.MOMZ !  R@ M.CEIL @ R@ M.HEIGHT @ - R@ M.Z !
    R@ MF_MISSILE M? IF R> BURST EXIT THEN
  THEN R> DROP ;
\ A spawnpoint is x, y, angle, type and options, as a thing in the WAD
: PLACE     ( spawnpoint type -- mobj )
  >R DUP @ 10 LSHIFT OVER 4 + @ 10 LSHIFT
  R@ >INFO I.FLAGS @ MF_SPAWNCEILING AND IF ON-CEILING ELSE ON-FLOOR THEN R> SPAWN
  >R  DUP R@ M.SPAWN 14 MOVE  DUP 8 + @ 2D S/ 20000000 * R@ M.ANGLE !
  10 + @ 8 AND IF R@ MF_AMBUSH M+ THEN R> ;
: RISE      ( mobj -- ) \ the dead come back in a nightmare
  NIGHTMARE @ 0= OVER MF_COUNTKILL M? 0= OR IF DROP EXIT THEN
  1 OVER M.MOVECOUNT +!  DUP M.MOVECOUNT @ 1A4 < LEVELTIME @ 1F AND OR IF DROP EXIT THEN
  RANDOM 4 > IF DROP EXIT THEN
  DUP DUP M.SPAWN DUP @ 10 LSHIFT SWAP 4 + @ 10 LSHIFT FREE? 0= IF DROP EXIT THEN
  DUP M.X @ OVER M.Y @ ON-FLOOR MT_TFOG SPAWN DSTELEPT SOUND
  DUP M.SPAWN DUP @ 10 LSHIFT SWAP 4 + @ 10 LSHIFT ON-FLOOR MT_TFOG SPAWN DSTELEPT SOUND
  DUP M.SPAWN OVER M.TYPE @ PLACE 12 SWAP M.REACTION !  REMOVE ;
: THINK     ( mobj -- )
  DUP M.MOMX @ OVER M.MOMY @ OR IF DUP XY-MOVE DUP GONE? IF DROP EXIT THEN THEN
  DUP M.Z @ OVER M.FLOOR @ - OVER M.MOMZ @ OR IF DUP Z-MOVE DUP GONE? IF DROP EXIT THEN THEN
  DUP M.TICS @ -1 = IF RISE EXIT THEN
  -1 OVER M.TICS +!  DUP M.TICS @ IF DROP ELSE DUP M.STATE @ ST.NEXT @ STATE! THEN ;
' THINK 'THINK !

\ --- shots that hit at once ---
VARIABLE SHOOTER  VARIABLE RANGE  VARIABLE AIMED  VARIABLE AIMSLOPE
400000 CONSTANT MELEE-RANGE
VARIABLE 'SHOOT                          \ ( mobj line -- ) what a shot at a special line does
: SHOOT-RAY ( mobj angle distance xt -- )
  >R  DUP RANGE !  10 >> SWAP FINE 2DUP FINECOSINE * ROT ROT FINESINE * ( mobj dx dy )
  ROT DUP SHOOTER !  DUP M.Z @ OVER M.HEIGHT @ 1 >> + 80000 + EYE-Z !   ( dx dy mobj )
  DUP M.Y @ ROT OVER + >R >R  M.X @ SWAP OVER +  R> SWAP R>  -1 R> TRAVERSE DROP ;
: TARGET?   ( thing -- f ) DUP SHOOTER @ = 0= SWAP MF_SHOOTABLE M? AND ;
: FROM-HERE ( cut -- cut ) DUP CUT.AT @ RANGE @ F* AWAY ! ;      \ for SLOPE
: ITS-TOP   ( thing -- slope ) DUP M.Z @ SWAP M.HEIGHT @ + SLOPE ;
: AIM-PAST  ( cut -- f )
  FROM-HERE DUP CUT.LINE @ ?DUP IF NIP
    DUP L.FLAGS @ 4 AND 0= IF DROP 0 EXIT THEN
    DUP OPENING  OPENRANGE @ 0> IF NARROW ELSE DROP 0 THEN EXIT THEN
  CUT.THING @ DUP TARGET? 0= IF DROP -1 EXIT THEN
  DUP ITS-TOP DUP BOTTOMSLOPE @ < IF 2DROP -1 EXIT THEN                 ( thing top )
  OVER M.Z @ SLOPE DUP TOPSLOPE @ > IF 2DROP DROP -1 EXIT THEN
  BOTTOMSLOPE @ MAX SWAP TOPSLOPE @ MIN + 2 S/ AIMSLOPE !  AIMED ! 0 ;
: AIM       ( mobj angle distance -- slope ) \ and the thing in AIMED, or 0
  A000 TOPSLOPE !  -A000 BOTTOMSLOPE !  0 AIMED !  ['] AIM-PAST SHOOT-RAY
  AIMED @ DUP IF DROP AIMSLOPE @ THEN ;
: IMPACT    ( cut back -- x y z ) \ that much before the cut
  RANGE @ F/ NEGATE SWAP CUT.AT @ +
  DUP RAY N.DX @ F* RAY N.X @ + SWAP  DUP RAY N.DY @ F* RAY N.Y @ + SWAP
  RANGE @ F* AIMSLOPE @ F* EYE-Z @ + ;
: SPLASH    ( x y z momentum type -- mobj )
  SWAP >R >R SPREAD A LSHIFT + R> SPAWN  R> OVER M.MOMZ !  DUP JITTER ;
: PUFF      ( x y z -- ) 10000 MT_PUFF SPLASH  RANGE @ MELEE-RANGE = IF DUP 5F STATE! THEN DROP ;
: BLOOD     ( x y z damage -- )
  >R 20000 MT_BLOOD SPLASH  R@ 9 < IF DUP 5C STATE! ELSE R@ D < IF DUP 5B STATE! THEN THEN R> 2DROP ;
: SKY?      ( sector -- f ) S.CEILPIC @ SKYFLAT @ = ;
: HIT-LINE  ( cut line -- f )
  DUP L.SPECIAL @ IF SHOOTER @ OVER 'SHOOT @ EXECUTE THEN
  DUP L.FLAGS @ 4 AND IF                                                \ does it leave the slope open
    DUP OPENING  AIMSLOPE @ DUP TOPSLOPE ! BOTTOMSLOPE !
    DUP NARROW DROP TOPSLOPE @ BOTTOMSLOPE @ = IF 2DROP -1 EXIT THEN THEN
  >R 40000 IMPACT                                                       ( x y z )
  R@ L.FRONT @ SKY? IF DUP R@ L.FRONT @ S.CEIL @ >  R@ L.BACK @ DUP IF SKY? THEN OR IF
    R> 2DROP 2DROP 0 EXIT THEN THEN
  R> DROP PUFF 0 ;
VARIABLE SHOT                            \ damage of it
: HIT-PAST  ( cut -- f )
  FROM-HERE DUP CUT.LINE @ ?DUP IF HIT-LINE EXIT THEN
  DUP CUT.THING @ >R  R@ TARGET? DUP IF DROP
    R@ ITS-TOP AIMSLOPE @ < 0=  R@ M.Z @ SLOPE AIMSLOPE @ > 0= AND THEN
  0= IF R> 2DROP -1 EXIT THEN
  A0000 IMPACT  R@ MF_NOBLOOD M? IF PUFF ELSE SHOT @ BLOOD THEN
  SHOT @ IF R@ SHOOTER @ DUP SHOT @ DAMAGE THEN  R> DROP 0 ;
: LINE-ATTACK ( mobj angle distance slope damage -- ) SHOT ! AIMSLOPE ! ['] HIT-PAST SHOOT-RAY ;

\ --- missiles ---
: LAUNCH    ( source type -- missile )
  OVER >R >R DUP M.X @ OVER M.Y @ ROT M.Z @ 200000 + R> SPAWN  R> OVER M.TARGET !
  DUP DUP M.INFO @ I.CRY @ SOUND ;
: HEAD-TO   ( missile angle -- )
  SWAP >R DUP R@ M.ANGLE !  R@ M.INFO @ I.SPEED @ SWAP POLAR R@ M.MOMY ! R> M.MOMX ! ;
: OFF       ( missile -- ) \ it starts half a step away
  DUP JITTER  DUP M.MOMX @ 1 >> OVER M.X +!  DUP M.MOMY @ 1 >> OVER M.Y +!  DUP M.MOMZ @ 1 >> OVER M.Z +!
  DUP 0 0 STEP-BY IF DROP ELSE BURST THEN ;
: ANGLE-TO  ( mobj mobj -- angle ) >R DUP M.X @ SWAP M.Y @ R@ M.X @ R> M.Y @ P>ANGLE2 ;
: MISSILE   ( source dest type -- )
  >R OVER R> LAUNCH >R                                                  ( source dest )
  2DUP ANGLE-TO OVER MF_SHADOW M? IF SPREAD 14 LSHIFT + THEN R@ SWAP HEAD-TO
  2DUP FAR R@ M.INFO @ I.SPEED @ S/ 1 MAX  ROT ROT M.Z @ SWAP M.Z @ - SWAP S/ R@ M.MOMZ !  R> OFF ;
4000000 CONSTANT NEAR-ANGLE              \ the autoaim looks that much to the sides
: AIM-WIDE  ( mobj -- angle slope ) \ AIMED is 0 if there is nothing
  >R  R@ M.ANGLE @
  R@ OVER 4000000 AIM AIMED @ 0= IF DROP NEAR-ANGLE + R@ OVER 4000000 AIM
    AIMED @ 0= IF DROP NEAR-ANGLE 2* - R@ OVER 4000000 AIM THEN THEN  R> DROP ;
: PLAYER-MISSILE ( type -- )
  PLAYER P.MO @ AIM-WIDE AIMED @ 0= IF 2DROP PLAYER P.MO @ M.ANGLE @ 0 THEN   ( type angle slope )
  ROT PLAYER P.MO @ SWAP LAUNCH >R  R@ M.INFO @ I.SPEED @ F* R@ M.MOMZ !
  R@ SWAP HEAD-TO  R> OFF ;

\ --- explosions ---
VARIABLE SPOT  VARIABLE BOMBER  VARIABLE BOMB
: BLAST     ( thing -- f )
  DUP MF_SHOOTABLE M? 0= IF DROP -1 EXIT THEN
  DUP M.X @ SPOT @ M.X @ - ABS  OVER M.Y @ SPOT @ M.Y @ - ABS MAX
  OVER M.RADIUS @ - 10 >> 0 MAX  BOMB @ SWAP -                          ( thing damage )
  DUP 0> IF OVER SPOT @ SEES? ELSE 0 THEN IF SPOT @ BOMBER @ ROT DAMAGE ELSE 2DROP THEN -1 ;
: BLAST-IN  ( by bx -- f ) SWAP ['] BLAST BLOCK-THINGS ;
: RADIUS-ATTACK ( spot source damage -- ) \ looks in the blocks as far as the damage only, as the original
  DUP BOMB !  10 LSHIFT >R  BOMBER !  DUP SPOT !
  DUP M.Y @ DUP R@ - BMAPORGY @ >BLOCK  SWAP R@ + BMAPORGY @ >BLOCK
  ROT M.X @ DUP R@ - BMAPORGX @ >BLOCK  SWAP R> + BMAPORGX @ >BLOCK  ['] BLAST-IN EACH DROP ;

\ --- floors and ceilings that move take the things with them ---
VARIABLE NOFIT
: CLIP-HEIGHT ( thing -- f ) \ 0: no room
  DUP M.Z @ OVER M.FLOOR @ = >R
  DUP DUP M.X @ OVER M.Y @ FREE? DROP  TMFLOOR @ OVER M.FLOOR !  TMCEIL @ OVER M.CEIL !
  DUP M.CEIL @ OVER M.HEIGHT @ -                                        ( thing highest )
  R> IF DROP DUP M.FLOOR @ ELSE OVER M.Z @ MIN THEN OVER M.Z !
  DUP M.CEIL @ OVER M.FLOOR @ - SWAP M.HEIGHT @ < 0= ;
: SQUEEZE   ( thing -- f )
  DUP CLIP-HEIGHT IF DROP -1 EXIT THEN
  DUP M.HEALTH @ 0> 0= IF DUP 37F STATE!  DUP MF_SOLID M-  0 OVER M.HEIGHT !  0 SWAP M.RADIUS ! -1 EXIT THEN
  DUP MF_DROPPED M? IF REMOVE -1 EXIT THEN
  MF_SHOOTABLE M? IF -1 NOFIT ! THEN -1 ;
: SQUEEZE-IN ( bx by -- f ) ['] SQUEEZE BLOCK-THINGS ;
: CHANGE-SECTOR ( sector -- f ) \ does something not fit
  0 NOFIT !  S.BLOCKBOX >R  R@ LEFT @ R@ RIGHT @ R@ BOTTOM @ R> TOP @  ['] SQUEEZE-IN EACH DROP NOFIT @ ;
