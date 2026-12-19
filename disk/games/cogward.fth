\ cogward.fth: COGWARD, a first-person shooter in 320x200 graphics or text.
\ You are the night warden of a clock tower full of rogue wind-ups. Find 3
\ gears on each floor, then open the striped lift. Tab switches mode. Written by Claude in the box.
DECIMAL
VARIABLE SEED  PIT 1+ SEED !
: RND ( -- n ) SEED @ 1103515245 * 12345 + DUP SEED ! 16 RSHIFT ;

\ --- levels: S start, E wind-up, G gear, H tonic, A charge, D door, X lift ---
CREATE LV1
ROW, ########RRRRRRRRRRRRRRRR
ROW, #S.....#R......R......GR
ROW, #......#R..E...R..E....R
ROW, #......DD......D.......R
ROW, #...A..#R......R....H..R
ROW, ####D###RRR.RRRRRRRDRRRR
ROW, #.........#.#..........#
ROW, #..E......#.#.B..E..B..#
ROW, #.........D...........A#
ROW, #..####...#.#.B.....B..#
ROW, #..#GE....#.#..........#
ROW, #..####...#.####BDDB####
ROW, #.........#.#B........B#
ROW, #..H...E..#.D..E....E..X
ROW, #.........#A#B...G....B#
ROW, ########################
CREATE LV2
ROW, BBBBBBBBBBBBBBBBBBBBBBBB
ROW, B....B.......E........GB
ROW, B.S..B..BB..BB..BB..E..B
ROW, B....D..BB..BB..BB.....B
ROW, B..A.B........E......A.B
ROW, BBDBBBBBBBDBBBBBBBBBDBBB
ROW, #......#R.....R#.......#
ROW, #.E....#R.E...R#..E....#
ROW, #......DD..H..DD.......#
ROW, #..##..#R.....R#..##...#
ROW, #..##..#RRRDRRR#..##.H.#
ROW, #....A.#..E.E..#.......#
ROW, #.E....#.......#...E...#
ROW, #......D...E...D.......#
ROW, #G.....#.......#......G#
ROW, ###########X############

\ --- ray casting into FB, one color per byte ---
CREATE FB 3520 ALLOT
CREATE ZB 320 ALLOT
CREATE LEVEL 384 ALLOT
ALIGN
VARIABLE PX VARIABLE PY VARIABLE PA VARIABLE SA VARIABLE CA
VARIABLE RDX VARIABLE RDY VARIABLE MX VARIABLE MY
VARIABLE SDX VARIABLE SDY VARIABLE DDX VARIABLE DDY
VARIABLE STX VARIABLE STY VARIABLE SIDE VARIABLE CH
VARIABLE X VARIABLE DIST VARIABLE HH VARIABLE TU VARIABLE VV
VARIABLE VSTEP VARIABLE LT VARIABLE DK VARIABLE TOG VARIABLE ADR
VARIABLE Y0 VARIABLE Y1
: SIN ( a -- s ) 255 AND DUP 127 > IF 128 - -1 ELSE 1 THEN >R
  DUP 128 SWAP - * DUP 4096 * SWAP 4 * 81920 SWAP - / R> * ;
: AIM PA @ SIN SA ! PA @ 64 + SIN CA ! ;
: MAP-AT ( cx cy -- c ) 24 * + LEVEL + C@ ;
: INV ( d -- n ) ABS DUP IF 65536 SWAP / ELSE DROP 1000000 THEN ;
: AXIS ( pos rd -- sd step delta ) DUP INV >R 0< IF
    255 AND R@ * 256 / -1
  ELSE 255 AND 256 SWAP - R@ * 256 / 1 THEN R> ;
: ADVANCE SDX @ SDY @ < IF DDX @ SDX +! STX @ MX +! 0
  ELSE DDY @ SDY +! STY @ MY +! 1 THEN SIDE ! ;
: CAST ( x -- ) DUP X ! 2* 79 - 169 * 80 /
  DUP SA @ * 256 / NEGATE CA @ + RDX !  CA @ * 256 / SA @ + RDY !
  PX @ RDX @ AXIS DDX ! STX ! SDX !
  PY @ RDY @ AXIS DDY ! STY ! SDY !
  PX @ 8 RSHIFT MX ! PY @ 8 RSHIFT MY !
  BEGIN ADVANCE MX @ MY @ MAP-AT DUP 46 = WHILE DROP REPEAT CH !
  SIDE @ IF SDY @ DDY @ - ELSE SDX @ DDX @ - THEN 8 MAX
  DUP DIST ! X @ 4 * ZB + !
  SIDE @ IF DIST @ RDX @ * 256 / PX @ + ELSE DIST @ RDY @ * 256 / PY @ + THEN
  255 AND 4 RSHIFT TU ! ;
: COLORS ( ch -- light dark )
  DUP 35 = IF DROP 9 1 EXIT THEN DUP 82 = IF DROP 12 4 EXIT THEN
  DUP 66 = IF DROP 14 6 EXIT THEN 68 = IF 11 3 ELSE 10 2 THEN ;
: BRICKS ( v -- f ) DUP 3 AND 0= IF DROP 0 EXIT THEN 4 AND TU @ + 7 AND ;
: PANEL ( v -- f ) DUP 0= OVER 15 = OR TU @ 0= OR TU @ 15 = OR
  IF DROP 0 EXIT THEN
  8 - ABS TU @ 8 - ABS + DUP 4 = SWAP 1 = OR 0= ;
: PLANKS ( v -- f ) 8 = TU @ 3 AND 0= OR 0= ;
: STRIPES ( v -- f ) TU @ + 4 AND ;
: PATTERN ( v -- f ) CH @ DUP 66 = IF DROP PANEL EXIT THEN
  DUP 68 = IF DROP PLANKS EXIT THEN 88 = IF STRIPES EXIT THEN BRICKS ;
: TEXEL ( -- c ) HH @ 14 < IF TOG @ 1 XOR DUP TOG !
  ELSE VV @ 8 RSHIFT 15 MIN PATTERN THEN
  IF LT @ ELSE DK @ THEN VSTEP @ VV +! ;
: PIX ( c -- ) ADR @ C! 80 ADR +! ;
: COLUMN ( x -- ) DUP CAST FB + ADR !
  17408 DIST @ / 1 MAX DUP HH ! 4096 SWAP / VSTEP !
  CH @ COLORS SIDE @ IF NIP 0 THEN DK ! LT !
  22 HH @ 2 / - DUP 0 MAX Y0 ! DUP HH @ + 44 MIN Y1 !
  Y0 @ SWAP - VSTEP @ * VV !  X @ Y0 @ + 1 AND TOG !
  Y0 @ FOR 0 PIX NEXT
  Y1 @ Y0 @ - 0 MAX FOR TEXEL PIX NEXT
  44 Y1 @ - FOR R@ X @ + 1 AND R@ 13 > AND IF 0 ELSE 8 THEN PIX NEXT ;
: WALLS AIM 80 FOR R@ 1- COLUMN NEXT ;

\ --- sprites ---
CREATE SPR-A
ROW, ......7..7......
ROW, ......7777......
ROW, .......66.......
ROW, ....66666666....
ROW, ....6EEEEEE6....
ROW, ....6ECEECE6....
ROW, ....6EEEEEE6....
ROW, .....666666.....
ROW, ..77EEEEEEEE77..
ROW, ..7.E66EE66E.7..
ROW, ..7.E6EEEE6E.7..
ROW, ..F.EEE66EEE.F..
ROW, ....66666666....
ROW, .....77..77.....
ROW, .....77..77.....
ROW, ....777..777....
CREATE SPR-B
ROW, .......77.......
ROW, .......77.......
ROW, .......66.......
ROW, ....66666666....
ROW, ....6EEEEEE6....
ROW, ....6ECEECE6....
ROW, ....6EEEEEE6....
ROW, .....666666.....
ROW, ..77EEEEEEEE77..
ROW, ..7.E66EE66E.7..
ROW, ..F.E6EEEE6E.7..
ROW, ....EEE66EEE.F..
ROW, ....66666666....
ROW, .....77..77.....
ROW, ....777..77.....
ROW, .........777....
CREATE SPR-Z
ROW, ......7..7......
ROW, ......7777......
ROW, .......66.......
ROW, ....66666666....
ROW, ....6EEEEEE6....
ROW, ....6CFEEFC6....
ROW, ....6EEEEEE6....
ROW, ..B..666666..B..
ROW, .BFBEEEEEEEEBFB.
ROW, ..B7E6BFFB6E7B..
ROW, ....E6FFFF6E....
ROW, ....EEBFFBEE....
ROW, ....66666666....
ROW, .....77..77.....
ROW, .....77..77.....
ROW, ....777..777....
CREATE SPR-D
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ......7.........
ROW, ..7..666...7....
ROW, ..66E6EE6.66....
ROW, .6EE64E6EEE67...
ROW, 77666666E6667.7.
CREATE SPR-G
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ......EE........
ROW, ...E.EEEE.E.....
ROW, ...EEEFFEEE.....
ROW, ....EF..FE......
ROW, ..EEE....EEE....
ROW, ....EF..FE......
ROW, ...EEEFFEEE.....
ROW, ...E.EEEE.E.....
ROW, ......EE........
CREATE SPR-H
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, .......FF.......
ROW, ......AAAA......
ROW, .....AAFFAA.....
ROW, .....AFFFFA.....
ROW, .....AAFFAA.....
ROW, .....AAAAAA.....
ROW, .....222222.....
CREATE SPR-V
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, ................
ROW, .....F..F..F....
ROW, ....3BB3BB3BB...
ROW, ....BFBBFBBFB...
ROW, ....3BB3BB3BB...
ROW, ....B3BB3BB3B...
ROW, ....333333333...
CREATE SPR-F0
ROW, ................
ROW, ................
ROW, ....7......7....
ROW, ....7......7....
ROW, ....7......7....
ROW, ....77....77....
ROW, .....777777.....
ROW, .......EE.......
ROW, .......66.......
ROW, ......E66E......
ROW, ......6666......
ROW, ......6666......
ROW, .....C6666C.....
ROW, ....CC6666CC....
ROW, ...CCC6666CCC...
ROW, ...CCCCCCCCCC...
CREATE SPR-F1
ROW, ..B....FF....B..
ROW, ...BB.BFFB.BB...
ROW, ....FBBFFBBF....
ROW, ....FFB..BFF....
ROW, ....7.BFFB.7....
ROW, ....77.BB.77....
ROW, .....777777.....
ROW, .......FF.......
ROW, .......66.......
ROW, ......E66E......
ROW, ......6666......
ROW, ......6666......
ROW, .....C6666C.....
ROW, ....CC6666CC....
ROW, ...CCC6666CCC...
ROW, ...CCCCCCCCCC...
ALIGN
VARIABLE SPR VARIABLE SL VARIABLE ST VARIABLE SS VARIABLE SZ
VARIABLE SU VARIABLE SV VARIABLE SSTEP VARIABLE WHITE
: SCOL ( c -- )
  DUP 4 * ZB + @ SZ @ > 0= IF DROP EXIT THEN
  DUP SL @ - 16 * SS @ / SPR @ + SU !
  ST @ 0 MAX Y0 ! ST @ SS @ + 44 MIN Y1 !
  Y0 @ 80 * + FB + ADR !  Y0 @ ST @ - SSTEP @ * SV !
  Y1 @ Y0 @ - 0 MAX FOR
    SV @ 8 RSHIFT 15 MIN 16 * SU @ + C@ DUP 46 = IF DROP ELSE
      WHITE @ IF DROP 15 ELSE DIGIT THEN ADR @ C! THEN
    80 ADR +! SSTEP @ SV +!
  NEXT ;
: BLIT SS @ 1 MAX DUP SS ! 4096 SWAP / SSTEP !
  SL @ 0 MAX SL @ SS @ + 80 MIN OVER - 0 MAX FOR DUP SCOL 1+ NEXT DROP ;
CREATE OBJS 1440 ALLOT ALIGN
VARIABLE NOBJ VARIABLE O VARIABLE TICK
: O.X O @ ; : O.Y O @ 4 + ; : O.K O @ 8 + ; : O.HP O @ 12 + ;
: O.T O @ 16 + ; : O.Z O @ 20 + ; : O.L O @ 24 + ; : O.W O @ 28 + ;
: O.P O @ 32 + ;
: OBJ ( i -- ) 36 * OBJS + O ! ;
VARIABLE HP VARIABLE AMMO VARIABLE GEARS VARIABLE LVL VARIABLE KILLS
VARIABLE DONE VARIABLE COOL VARIABLE HURT VARIABLE SNDT
VARIABLE MSGA VARIABLE MSGU VARIABLE MSGT
: MSG! ( a u -- ) MSGU ! MSGA ! 60 MSGT ! ;
: TONE ( div frames -- ) SNDT ! 182 67 PC! DUP 66 PC! 8 RSHIFT 66 PC!
  97 PC@ 3 OR 97 PC! ;
: HUSH 97 PC@ 252 AND 97 PC! ;
: PROJECT O.X @ PX @ - O.Y @ PY @ -
  2DUP SA @ * SWAP CA @ * + 256 / O.Z !
  CA @ * SWAP SA @ * - 256 / O.L ! ;
: LOOK ( -- spr )
  O.K @ DUP 2 = IF DROP SPR-G EXIT THEN DUP 3 = IF DROP SPR-H EXIT THEN
  4 = IF SPR-V EXIT THEN
  O.HP @ 1 < IF SPR-D EXIT THEN O.T @ IF SPR-Z EXIT THEN
  O.W @ TICK @ 4 AND AND 0= IF SPR-A ELSE SPR-B THEN ;
: SHOW-OBJ LOOK SPR ! O.Z @ SZ ! 17408 O.Z @ / SS !
  O.L @ 60 * O.Z @ / 40 + SS @ 2 / - SL ! 22 SS @ 2 / - ST !
  O.P @ WHITE ! BLIT 0 WHITE ! ;
VARIABLE BEST VARIABLE BESTZ
: FARTHEST 0 BESTZ ! NOBJ @ FOR R@ 1- OBJ
  O.Z @ BESTZ @ > IF O.Z @ BESTZ ! O @ BEST ! THEN NEXT ;
: SPRITES NOBJ @ FOR R@ 1- OBJ PROJECT O.K @ 0= O.Z @ 64 < OR IF 0 O.Z ! THEN NEXT
  BEGIN FARTHEST BESTZ @ WHILE BEST @ O ! SHOW-OBJ 0 O.Z ! REPEAT ;
: FORK COOL @ 4 > IF SPR-F1 22 ELSE SPR-F0 26 THEN ST ! SPR !
  22 SS ! 29 SL ! 0 SZ ! BLIT ;
: RENDER WALLS SPRITES FORK ;
\ --- level setup ---
: NEW-OBJ ( i kind -- ) NOBJ @ OBJ 1 NOBJ +! O @ 36 ERASE O.K ! 3 O.HP !
  24 U/MOD 256 * 128 + O.Y ! 256 * 128 + O.X ! ;
: PLACE ( i c -- ) \ floor under objects
  DUP 83 = IF DROP 24 U/MOD 256 * 128 + PY ! 256 * 128 + PX ! EXIT THEN
  DUP 69 = IF DROP 1 NEW-OBJ EXIT THEN DUP 71 = IF DROP 2 NEW-OBJ EXIT THEN
  72 = IF 3 ELSE 4 THEN NEW-OBJ ;
: ITEM? ( c -- f ) DUP 83 = OVER 69 = OR OVER 71 = OR OVER 72 = OR SWAP 65 = OR ;
: LOAD ( n -- ) DUP LVL ! 1 = IF LV1 ELSE LV2 THEN LEVEL 384 MOVE
  0 NOBJ ! 0 GEARS ! 0 DONE ! 0 COOL ! 0 HURT ! 10 PA !
  384 FOR R@ 1- LEVEL + C@ DUP ITEM? IF
    46 LEVEL R@ 1- + C! R@ 1- SWAP PLACE ELSE DROP THEN NEXT AIM ;
\ --- movement ---
: SOLID? ( x y -- f ) 8 RSHIFT SWAP 8 RSHIFT SWAP MAP-AT 46 = 0= ;
: FREE? ( x y -- f ) 2DUP 56 - SWAP 56 - SWAP SOLID? >R
  2DUP 56 + SWAP 56 + SWAP SOLID? R> OR >R
  2DUP 56 - SWAP 56 + SWAP SOLID? R> OR >R
  56 + SWAP 56 - SWAP SOLID? R> OR 0= ;
VARIABLE AX VARIABLE AY
: MOVER ( dx dy ax ay -- ) AY ! AX !
  SWAP DUP AX @ @ + AY @ @ FREE? IF AX @ +! ELSE DROP THEN
  DUP AY @ @ + AX @ @ SWAP FREE? IF AY @ +! ELSE DROP THEN ;
: WALK ( fwd side -- ) \ speeds
  2DUP SA @ * NEGATE SWAP CA @ * + 256 / >R
  CA @ * SWAP SA @ * + 256 / R> SWAP PX PY MOVER ;
\ --- wind-ups ---
: NEAR ( -- d ) O.X @ PX @ - ABS O.Y @ PY @ - ABS 2DUP MAX >R MIN 2 / R> + ;
VARIABLE LX VARIABLE LY
: SEES? ( -- f ) PX @ O.X @ - 32 / LX ! PY @ O.Y @ - 32 / LY !
  32 FOR LX @ R@ * O.X @ + LY @ R@ * O.Y @ + SOLID? IF R> DROP 0 EXIT THEN NEXT -1 ;
: ZAPPED RND 2047 AND NEAR > IF RND 7 AND 4 + NEGATE HP +! 4 HURT ! 6000 3 TONE THEN ;
: SGN ( n -- -1|0|1 ) DUP 16 > IF DROP 1 ELSE -16 < IF -1 ELSE 0 THEN THEN ;
: CHASE NEAR 300 > IF PX @ O.X @ - SGN 10 * PY @ O.Y @ - SGN 10 * O.X O.Y MOVER THEN ;
: WINDUP O.HP @ 1 < IF EXIT THEN
  SEES? DUP IF 1 O.W ! THEN
  O.T @ IF -1 O.T +! O.T @ 4 = AND IF ZAPPED THEN EXIT THEN
  IF RND 31 AND 0= IF 14 O.T ! EXIT THEN THEN
  O.W @ IF CHASE THEN ;
: GRAB O.K @ DUP 2 = IF 1 GEARS +! S" You found a clock gear." MSG! THEN
  DUP 3 = IF HP @ 25 + 100 MIN HP ! S" Tonic: health up." MSG! THEN
  4 = IF 12 AMMO +! S" Fresh charge for the spark fork." MSG! THEN
  0 O.K ! 1500 3 TONE ;
: THINK O.P @ IF -1 O.P +! THEN
  O.K @ 1 = IF WINDUP ELSE O.K @ IF NEAR 140 < IF GRAB THEN THEN THEN ;
: THINK-ALL NOBJ @ FOR R@ 1- OBJ THINK NEXT ;
: TARGET ( -- f ) ZB 160 + @ BESTZ ! 0 BEST !
  NOBJ @ FOR R@ 1- OBJ PROJECT O.K @ 1 = O.HP @ 0 > AND O.L @ ABS 85 < AND
    O.Z @ 0 > AND O.Z @ BESTZ @ < AND IF O.Z @ BESTZ ! O @ BEST ! THEN
  NEXT BEST @ ;
: SHOOT COOL @ IF EXIT THEN
  AMMO @ 0= IF S" The fork is out of charge!" MSG! EXIT THEN
  -1 AMMO +! 8 COOL ! 900 2 TONE
  TARGET ?DUP IF O ! 1 O.W ! 3 O.P ! RND 1 AND 1+ NEGATE O.HP +!
    O.HP @ 1 < IF 1 KILLS +! 0 O.P ! 0 O.T ! 9000 5 TONE THEN THEN ;
: USE PX @ CA @ + 8 RSHIFT PY @ SA @ + 8 RSHIFT 2DUP MAP-AT
  DUP 68 = IF DROP 24 * + LEVEL + 46 SWAP C! 4000 2 TONE EXIT THEN
  88 = IF GEARS @ 3 < IF S" The lift needs 3 gears." MSG! ELSE 1 DONE ! THEN THEN
  2DROP ;
\ --- raw keys: 255 held, else frames left ---
CREATE KD 128 ALLOT ALIGN
: HELD ( sc -- f ) KD + C@ ;
: DECAY 128 FOR R@ 1- KD + DUP C@ DUP 0= OVER 255 = OR IF 2DROP
  ELSE 1- SWAP C! THEN NEXT ;
: RAWKEY ( b -- ) DUP 128 < IF KD + 255 SWAP C! ELSE
  127 AND KD + DUP C@ IF 1 SWAP C! ELSE DROP THEN THEN ;
: SERKEY ( c -- ) 58 FOR KEYMAP R@ 1- + C@ OVER = IF 4 KD R@ 1- + C! THEN NEXT DROP ;
: POLL DECAY 16 FOR EVENT DUP 256 AND IF 255 AND SERKEY
  ELSE ?DUP IF RAWKEY THEN THEN NEXT ;
: AXKEY ( plus1 plus2 minus1 minus2 -- -1|0|1 )
  HELD SWAP HELD OR IF -1 ELSE 0 THEN >R HELD SWAP HELD OR IF 1 ELSE 0 THEN R> + ;
: CONTROL POLL
  77 77 75 75 AXKEY 3 * PA +! AIM
  17 72 31 80 AXKEY 30 * 32 32 30 30 AXKEY 24 * WALK
  57 HELD 29 HELD OR IF SHOOT THEN 18 HELD IF USE THEN
  1 HELD IF 3 DONE ! THEN ;
\ --- status bar, not echoed ---
: PUTS ( a u -- ) FOR COUNT PUT NEXT DROP ;
: PUTN ( n -- ) 0 MAX 100 U/MOD 10 MOD 48 + PUT 10 U/MOD 48 + PUT 48 + PUT ;
: HUD 0 22 AT 78 ATTR ! S"   HEALTH " PUTS HP @ PUTN S"    CHARGE " PUTS AMMO @ PUTN
  S"    GEARS " PUTS GEARS @ 48 + PUT S" /3   FLOOR " PUTS LVL @ 48 + PUT
  S"    SCRAPPED " PUTS KILLS @ PUTN POS @ 1840 OVER - BLANKS
  15 ATTR ! 1840 80 BLANKS MSGT @ IF -1 MSGT +! 2 23 AT MSGA @ MSGU @ PUTS THEN
  7 ATTR ! 1920 79 BLANKS 2 24 AT
  S" W/S walk  Tab mode  A/D strafe  left/right turn  Space fire  E open  Esc quit" PUTS ;

INCLUDE /games/coggfx.fth

\ --- game ---
VARIABLE GMODE  1 GMODE !       \ 1 = graphics, 0 = 80x44 half blocks of text
VARIABLE INGFX VARIABLE TABBED VARIABLE LAST
: PACE BEGIN LAST @ PIT - 65535 AND 23000 > STALE @ OR UNTIL PIT LAST ! ;
VARIABLE TINT
: PRESENT TINT @ IF FB 3520 FOR DUP C@ 4 OR OVER C! 1+ NEXT DROP THEN
  FB VGA 1+ 22 FOR 80 FOR
    OVER DUP C@ SWAP 80 + C@ 16 * + OVER C! 2 + SWAP 1+ SWAP
  NEXT SWAP 80 + SWAP NEXT 2DROP ;
: BLINK ( mode -- ) 986 PC@ DROP 48 960 PC! 960 PC! ;
: GLYPHS VGA 1760 FOR 223 OVER C! 2 + NEXT DROP ;
: COUNTERS COOL @ IF -1 COOL +! THEN HURT @ IF -1 HURT +! THEN
  SNDT @ IF -1 SNDT +! SNDT @ 0= IF HUSH THEN THEN 1 TICK +! ;
: LEAVE-MODE INGFX @ IF TEXT-MODE 0 INGFX ! THEN 12 BLINK ;
: ENTER-MODE GMODE @ IF 1 INGFX ! SHOW-GFX ELSE PAGE 4 BLINK GLYPHS THEN ;
: ?TAB 15 HELD 0= 0= DUP TABBED @ 0= AND IF
  LEAVE-MODE GMODE @ 0= GMODE ! ENTER-MODE THEN TABBED ! ;
: SIM THINK-ALL COUNTERS HP @ 1 < IF 2 DONE ! THEN ;
: DRAW GMODE @ IF GDRAW ELSE HURT @ TINT ! RENDER PRESENT HUD THEN PACE ;
: FRESH 100 HP ! 30 AMMO ! 0 KILLS ! 0 MSGT ! KD 128 ERASE ;
VARIABLE OLDE
: CENTER ( a u y -- ) OVER 80 SWAP - 2 / SWAP AT PUTS ;
: GETKEY 0 23 AT 0 SHIFT ! 0 CTRL ! KEY ;
: WAITKEY 400 MS BEGIN INKEY 0= UNTIL GETKEY DROP ;
: CHOICE ( a u on? x -- ) 19 AT IF 224 ELSE 7 THEN ATTR ! PUTS 7 ATTR ! ;
: SETUP 400 MS BEGIN INKEY 0= UNTIL BEGIN
    S"  Graphics 320x200 " GMODE @ 20 CHOICE
    S"  Text 80x44 " GMODE @ 0= 46 CHOICE
    GETKEY 9 = WHILE GMODE @ 0= GMODE ! REPEAT ;
: TITLE PAGE 14 ATTR !
  S" C O G W A R D" 5 CENTER
  6 ATTR ! S" -----=====(*)=====-----" 7 CENTER
  7 ATTR ! S" You are the night warden of a clock tower." 10 CENTER
  S" At midnight the wind-ups woke, and they locked you in." 11 CENTER
  S" Find 3 gears on each floor, then open the green lift with E." 13 CENTER
  11 ATTR ! S" W/S or up/down walk   A/D strafe   left/right turn" 16 CENTER
  S" Space fire   E open doors and lift   Esc quit" 17 CENTER
  15 ATTR ! S" Tab: change display, here or in the game     Any other key: play" 21 CENTER
  7 ATTR ! SETUP ;
: ENDING ( a u color -- ) HUSH 12 BLINK PAGE ATTR ! 9 CENTER
  7 ATTR ! S" Wind-ups scrapped: " 11 CENTER KILLS @ PUTN
  S" Press a key" 14 CENTER WAITKEY ;
: STAGE ( n -- ) LOAD ENTER-MODE KD 128 ERASE
  1 LVL @ = IF S" Space fires, E opens doors. Find 3 gears."
  ELSE S" Second floor. The last lift goes to the street." THEN MSG!
  BEGIN CONTROL ?TAB DONE @ 0= IF SIM THEN DRAW DONE @ UNTIL HUSH LEAVE-MODE ;
: PLAY TITLE FRESH 1 STAGE DONE @ 1 = IF 2 STAGE THEN
  DONE @ 1 = IF S" The lift opens on a quiet street. You made it out!" 10 ENDING THEN
  DONE @ 2 = IF S" The wind-ups got you. The clock ticks on." 12 ENDING THEN ;
: COGWARD ECHO @ OLDE ! 0 ECHO ! SAVE-TEXT MAKE-TEXTURES
  ['] PLAY CATCH HUSH LEAVE-MODE
  0 SHIFT ! 0 CTRL ! 7 ATTR ! PAGE OLDE @ ECHO ! THROW ;
COGWARD
