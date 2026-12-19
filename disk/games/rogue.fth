\ rogue.fth: a small roguelike. Fetch the Amulet from level 8.
\ Move: arrows, hjklyubn or Home/PgUp/End/PgDn.  ? in the game shows help

\ --- state ---
VARIABLE SEED   VARIABLE PP     VARIABLE PR      \ player cell, room or -1
VARIABLE HP     VARIABLE MAXHP  VARIABLE LVL     VARIABLE XP
VARIABLE WPN    VARIABLE ARM    VARIABLE GOLD    VARIABLE DEPTH
VARIABLE POTS   VARIABLE SCRS   VARIABLE TURNS   VARIABLE KILLER
VARIABLE ACTED  VARIABLE OVER?  \ 1 quit, 2 dead, 3 won
VARIABLE CUR    \ current monster
CREATE MAP   2000 ALLOT         \ tile characters, one per screen cell
CREATE SEEN  2000 ALLOT
CREATE ITEMS 2000 ALLOT         \ item characters or 0
CREATE DIST  2000 ALLOT         \ steps to the player + 1, 0 = unknown
CREATE QUEUE 8000 ALLOT
CREATE MONS  400 ALLOT          \ cell, hp, type, awake; entries 1..24
CREATE ROOMS 144 ALLOT          \ x y w h
CREATE DIRS  -80 , -1 , 1 , 80 , -81 , -79 , 79 , 81 ,
: M[]    16 * MONS + ;
: ROOM[] 16 * ROOMS + ;
: DIR    ( 1..8 -- delta ) 1- 4 * DIRS + @ ;
: RND    ( n -- 0..n-1 )
  SEED @ 1103515245 * 12345 + DUP SEED !  16 RSHIFT 32767 AND SWAP MOD ;

\ --- monster table: char color hp damage xp, name at 20 ---
: NAME,  HERE DUP 12 ERASE PARSE-NAME DUP C, S, 12 + DP ! ;
CREATE MTAB
114 ,  6 ,  4 ,  3 ,   2 , NAME, rat
 98 ,  5 ,  5 ,  3 ,   3 , NAME, bat
107 , 10 ,  7 ,  4 ,   5 , NAME, kobold
115 ,  2 ,  9 ,  5 ,   7 , NAME, snake
103 , 11 , 12 ,  6 ,  10 , NAME, goblin
111 ,  9 , 16 ,  8 ,  15 , NAME, orc
 90 ,  7 , 24 ,  8 ,  20 , NAME, zombie
 79 , 13 , 30 , 11 ,  30 , NAME, ogre
 84 ,  4 , 42 , 14 ,  50 , NAME, troll
 68 , 12 , 60 , 18 , 100 , NAME, dragon
: TYPE[] ( type -- a ) 32 * MTAB + ;
: STAT   ( offset -- n ) CUR @ 8 + @ TYPE[] + @ ;
: HP.M   CUR @ 4 + ;

\ --- text, straight to the screen; TX is the next cell ---
VARIABLE TX   VARIABLE INK
: CH     ( c -- ) TX @ 80 MOD 79 < IF
  INK @ ATTR ! TX @ POS ! PUT 1 TX +! ELSE DROP THEN ;
: SAY    ( a u -- ) FOR COUNT CH NEXT DROP ;
: NUM    ( n -- ) 10 U/MOD ?DUP IF RECURSE THEN 48 + CH ;
: CLR    7 ATTR ! 0 80 BLANKS 0 TX ! 15 INK ! ;
: MNAME  CUR @ 8 + @ TYPE[] 20 + COUNT SAY ;
: HELP   S" Move: arrows/hjklyubn  > down  q potion  r scroll  . rest  ? help  Esc quit" SAY ;
: STATUS
  TX @ 1920 TX !
  HP @ 3 * MAXHP @ < IF 12 ELSE 11 THEN INK !
  S"  Depth " SAY DEPTH @ NUM  S"   HP " SAY HP @ NUM 47 CH MAXHP @ NUM
  S"   Level " SAY LVL @ NUM   S"   XP " SAY XP @ NUM
  S"   Weapon +" SAY WPN @ NUM S"   Armor +" SAY ARM @ NUM
  S"   Pot " SAY POTS @ NUM S"   Scr " SAY SCRS @ NUM  S"   $" SAY GOLD @ NUM
  BEGIN TX @ 1999 < WHILE 32 CH REPEAT
  TX ! 15 INK ! ;

\ --- rooms and corridors ---
VARIABLE RX  VARIABLE RY  VARIABLE RW  VARIABLE RH
VARIABLE DX  VARIABLE DY
: LOADR  ( i -- ) ROOM[] DUP @ RX ! DUP 4 + @ RY ! DUP 8 + @ RW ! 12 + @ RH ! ;
: RP     ( dx dy -- cell ) RY @ + 80 * SWAP RX @ + + ;
: WALL   ( dx dy -- c )
  DUP 0= IF DROP DUP 0= IF DROP 201 ELSE
    RW @ 1- = IF 187 ELSE 205 THEN THEN EXIT THEN
  RH @ 1- = IF DUP 0= IF DROP 200 ELSE
    RW @ 1- = IF 188 ELSE 205 THEN THEN EXIT THEN
  DUP 0= SWAP RW @ 1- = OR IF 186 ELSE 250 THEN ;
: BUILD  ( i -- ) \ each room stays inside its third of the map
  DUP ROOM[] >R
  8 17 RND + DUP R@ 8 + !  25 SWAP - 1+ RND  OVER 3 MOD 26 * + 1+ R@ !
  4 4 RND + DUP R@ 12 + !  8 SWAP - RND  OVER 3 / 8 * + 1+ R> 4 + !
  LOADR
  RH @ FOR R@ 1- RW @ FOR
    DUP R@ 1- SWAP 2DUP WALL ROT ROT RP MAP + C!
  NEXT DROP NEXT ;
: CENTER ( i -- x y ) LOADR RX @ RW @ 1 RSHIFT +  RY @ RH @ 1 RSHIFT + ;
: DIG    DY @ 80 * DX @ + MAP + DUP C@
  DUP 32 = IF DROP 177 SWAP C! ELSE
  186 206 WITHIN IF 43 SWAP C! ELSE DROP THEN THEN ;
: DIGTO  ( n var -- ) \ move DX or DY to n, digging
  BEGIN DIG 2DUP @ = 0= WHILE
    2DUP @ > IF 1 ELSE -1 THEN OVER +!
  REPEAT 2DROP ;
: DIGH   ( i -- ) \ to the room on the right
  DUP CENTER DY ! DX !  DUP 3 MOD 1+ 26 * DX DIGTO
  1+ CENTER DY DIGTO DX DIGTO ;
: DIGV   ( i -- ) \ to the room below
  DUP CENTER DY ! DX !  DUP 3 / 1+ 8 * DY DIGTO
  3 + CENTER SWAP DX DIGTO DY DIGTO ;
: PASS?  ( cell -- f ) MAP + C@
  DUP 250 = OVER 177 = OR OVER 43 = OR SWAP 62 = OR ;

\ --- what is where ---
: MON-AT ( cell -- monster | 0 )
  24 FOR R@ M[] DUP 4 + @ IF
    2DUP @ = IF NIP R> DROP EXIT THEN
  THEN DROP NEXT DROP 0 ;
: INSIDE? ( cell i -- f )
  LOADR 80 U/MOD RY @ DUP RH @ + WITHIN
  SWAP RX @ DUP RW @ + WITHIN AND ;
: ROOM-AT ( cell -- i | -1 )
  9 FOR DUP R@ 1- INSIDE? IF DROP R> 1- EXIT THEN NEXT DROP -1 ;
: SPOT   ( -- cell ) \ a random free floor cell
  BEGIN 2000 RND
    DUP MAP + C@ 250 =  OVER ITEMS + C@ 0= AND
    OVER PP @ = 0= AND  OVER MON-AT 0= AND 0=
  WHILE DROP REPEAT ;
: AWAY   ( -- cell ) \ the same, but not in the player's room
  BEGIN SPOT DUP ROOM-AT PP @ ROOM-AT = WHILE DROP REPEAT ;
: ADDMON ( cell -- )
  24 FOR R@ M[] 4 + @ 0= IF
    R> M[] CUR !  CUR @ !
    DEPTH @ 1- 3 RND + 2 RND - 0 MAX 9 MIN CUR @ 8 + !
    8 STAT HP.M !  0 CUR @ 12 + !  EXIT
  THEN NEXT DROP ;
: LOOT   ( -- c ) 100 RND
  DUP 35 < IF DROP 42 ELSE DUP 62 < IF DROP 33 ELSE
  DUP 78 < IF DROP 63 ELSE 89 < IF 41 ELSE 91 THEN THEN THEN THEN ;

\ --- sight ---
VARIABLE QH  VARIABLE QT
: VISIT  ( d cell -- )
  DUP PASS? IF DUP DIST + C@ 0= IF
    DUP QT @ 4 * QUEUE + !  1 QT +!  DIST + C! EXIT
  THEN THEN 2DROP ;
: FLOOD  DIST 2000 ERASE 0 QH ! 0 QT !  1 PP @ VISIT
  BEGIN QH @ QT @ < WHILE
    QH @ 4 * QUEUE + @ 1 QH +!
    DUP DIST + C@ 1+ 250 MIN SWAP
    8 FOR 2DUP R@ DIR + VISIT NEXT 2DROP
  REPEAT ;
: LOOK   \ see the neighbours, and all of a room
  9 FOR 1 PP @ R@ 9 = IF 0 ELSE R@ DIR THEN + SEEN + C! NEXT
  PP @ ROOM-AT DUP PR !  0< 0= IF
    PR @ LOADR RH @ FOR R@ 1- RW @ FOR
      1 OVER R@ 1- SWAP RP SEEN + C!
    NEXT DROP NEXT
  THEN ;
: VISIBLE? ( cell -- f )
  DUP DIST + C@ 1 3 WITHIN IF DROP -1 EXIT THEN
  PR @ 0< IF DROP 0 ELSE PR @ INSIDE? THEN ;

\ --- drawing ---
CREATE HUES 256 ALLOT
: PAINT  ( color char -- ) HUES + C! ;
: PALETTE 256 FOR 6 R@ 1- PAINT NEXT
  2 250 PAINT  8 177 PAINT  14 43 PAINT  10 62 PAINT  7 32 PAINT
  14 42 PAINT  13 33 PAINT  15 63 PAINT  11 41 PAINT  9 91 PAINT
  13 34 PAINT ;
: GLYPH  ( cell -- c )
  DUP SEEN + C@ 0= IF DROP 32 EXIT THEN
  DUP ITEMS + C@ ?DUP IF NIP EXIT THEN  MAP + C@ ;
: DRAW
  80 POS ! 1840 FOR POS @ GLYPH DUP HUES + C@ ATTR ! PUT NEXT
  24 FOR R@ M[] CUR ! HP.M @ IF CUR @ @ VISIBLE? IF
    CUR @ @ POS !  4 STAT ATTR !  0 STAT PUT
  THEN THEN NEXT
  PP @ POS ! 15 ATTR ! 64 PUT  STATUS PP @ POS ! ;

\ --- levels ---
: NEWLEVEL
  MAP 2000 FOR 32 OVER C! 1+ NEXT DROP
  SEEN 2000 ERASE  ITEMS 2000 ERASE  MONS 400 ERASE  0 PP !
  9 FOR R@ 1- BUILD NEXT
  3 FOR R@ 1- 3 * DUP DIGH 1+ DIGH NEXT
  3 RND DIGV  3 RND 3 + DIGV  6 RND DIGV
  SPOT PP !
  AWAY DEPTH @ 8 < IF 62 SWAP MAP + ELSE 34 SWAP ITEMS + THEN C!
  6 4 RND + FOR LOOT SPOT ITEMS + C! NEXT
  4 4 RND + DEPTH @ 1 RSHIFT + FOR AWAY ADDMON NEXT
  FLOOD LOOK ;
: NEWGAME
  PIT SEED @ 65536 * + PIT XOR SEED !
  20 HP ! 20 MAXHP ! 1 LVL ! 0 XP ! 0 WPN ! 0 ARM ! 0 GOLD ! 1 DEPTH !
  1 POTS ! 0 SCRS ! 0 TURNS ! 0 OVER? !
  PALETTE 7 ATTR ! PAGE CLR HELP NEWLEVEL ;

\ --- fighting ---
: GAINXP 16 STAT XP +!
  BEGIN XP @ 10 LVL @ 1- LSHIFT < 0= WHILE
    1 LVL +!  5 LVL @ + DUP MAXHP +! HP +!
    S" Welcome to level " SAY LVL @ NUM S" ! " SAY
  REPEAT ;
: HURT   ( n -- ) HP.M @ SWAP - 0 MAX DUP HP.M !
  0= IF S" You kill the " SAY MNAME S" . " SAY GAINXP
  ELSE S" You hit the " SAY MNAME S" . " SAY THEN ;
: STRIKE ( monster -- )
  CUR !  1 CUR @ 12 + !
  100 RND 85 < IF WPN @ 2* 6 + RND LVL @ + 1+ HURT
  ELSE S" You miss the " SAY MNAME S" . " SAY THEN ;
: BITE   \ the current monster attacks
  OVER? @ IF EXIT THEN
  S" The " SAY MNAME
  20 RND  13 CUR @ 8 + @ + ARM @ - 4 MAX < IF
    12 STAT RND 1+  S"  hits for " SAY DUP NUM S" . " SAY
    HP @ SWAP - 0 MAX DUP HP !
    0= IF 2 OVER? ! CUR @ 8 + @ KILLER ! THEN
  ELSE S"  misses. " SAY THEN ;
VARIABLE BD  VARIABLE BP
: CHASE  \ step to the free neighbour nearest the player
  CUR @ @ DIST + C@ BD !  0 BP !
  8 FOR CUR @ @ R@ DIR +
    DUP DIST + C@ DUP IF BD @ < IF
      DUP MON-AT 0= IF DUP DIST + C@ BD ! DUP BP ! THEN
    THEN ELSE DROP THEN DROP
  NEXT BP @ ?DUP IF CUR @ ! THEN ;
: FLUTTER 8 RND 1+ DIR CUR @ @ +
  DUP PASS? OVER MON-AT 0= AND OVER PP @ = 0= AND
  IF CUR @ ! ELSE DROP THEN ;
: ACT    \ one turn of the current monster
  CUR @ 12 + @ 0= IF
    CUR @ @ VISIBLE? IF 3 RND 0= IF 1 CUR @ 12 + ! THEN THEN EXIT
  THEN
  CUR @ 8 + @ 1 = IF 2 RND IF FLUTTER EXIT THEN THEN
  CUR @ @ DIST + C@ 2 = IF BITE ELSE CHASE THEN ;
: WORLD  \ everyone else moves
  1 TURNS +!  FLOOD LOOK
  24 FOR R@ M[] CUR ! HP.M @ IF ACT THEN NEXT
  OVER? @ 0= IF TURNS @ 8 MOD 0= IF HP @ 1+ MAXHP @ MIN HP ! THEN THEN
  90 RND 0= IF AWAY ADDMON 1 CUR @ 12 + ! THEN ;

\ --- the player ---
: PICKUP PP @ ITEMS + DUP C@ 0 ROT C!
  DUP 42 = IF 10 RND DEPTH @ * 5 + DUP GOLD +!
    S" You find " SAY NUM S"  gold. " SAY THEN
  DUP 33 = IF 1 POTS +! S" You find a healing potion (q). " SAY THEN
  DUP 63 = IF 1 SCRS +! S" You find a scroll (r). " SAY THEN
  DUP 41 = IF 1 WPN +! S" You find a better weapon! " SAY THEN
  DUP 91 = IF 1 ARM +! S" You find better armor! " SAY THEN
  34 = IF 3 OVER? ! THEN
  PP @ MAP + C@ 62 = IF S" Stairs down: press > " SAY THEN ;
: WALK   ( delta -- )
  PP @ + DUP MON-AT ?DUP IF STRIKE DROP 1 ACTED ! EXIT THEN
  DUP PASS? IF PP ! PICKUP 1 ACTED ! ELSE DROP THEN ;
: DESCEND
  PP @ MAP + C@ 62 = IF
    1 DEPTH +! NEWLEVEL S" You descend to level " SAY DEPTH @ NUM S" . " SAY
    DEPTH @ 8 = IF S" The Amulet is near! " SAY THEN
  ELSE S" No stairs here. " SAY THEN ;
: QUAFF
  POTS @ 0= IF S" You have no potions. " SAY EXIT THEN
  -1 POTS +!  1 ACTED !
  HP @ MAXHP @ = IF 2 MAXHP +! 2 HP +! S" You feel tougher. " SAY ELSE
    12 RND 10 + LVL @ 3 * + HP @ + MAXHP @ MIN HP ! S" You feel better. " SAY
  THEN ;
: READ
  SCRS @ 0= IF S" You have no scrolls. " SAY EXIT THEN
  -1 SCRS +!  1 ACTED !
  3 RND DUP 0= IF S" A map forms in your mind. " SAY
    SEEN 2000 FOR 1 OVER C! 1+ NEXT DROP THEN
  DUP 1 = IF S" You are somewhere else! " SAY AWAY PP ! THEN
  2 = IF S" Fire fills the air! " SAY
    24 FOR R@ M[] CUR ! HP.M @ IF CUR @ @ VISIBLE? IF
      1 CUR @ 12 + !  DEPTH @ 4 * 8 + HURT THEN THEN NEXT THEN ;
CREATE KEYS   \ key, direction
200 , -80 , 208 ,  80 , 203 , -1 , 205 ,  1 ,
199 , -81 , 201 , -79 , 207 , 79 , 209 , 81 ,
107 , -80 , 106 ,  80 , 104 , -1 , 108 ,  1 ,
121 , -81 , 117 , -79 ,  98 , 79 , 110 , 81 ,
: KEYDIR ( key -- delta | 0 )
  16 FOR DUP R@ 1- 8 * KEYS + DUP @ ROT = IF
    4 + @ NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;
: COMMAND ( key -- )
  DUP KEYDIR ?DUP IF NIP WALK EXIT THEN
  DUP 62 = IF DESCEND THEN
  DUP 113 = IF QUAFF THEN
  DUP 114 = IF READ THEN
  DUP 46 = IF 1 ACTED ! THEN
  DUP 63 = IF HELP THEN
  27 = IF S" Really quit? (y/n) " SAY KEY
    DUP 121 = SWAP 27 = OR IF 1 OVER? ! ELSE CLR THEN THEN ;
: FINISH ( -- again? )
  CLR
  OVER? @ 3 = IF S" You hold the Amulet of Forth! YOU WIN with " SAY ELSE
    12 INK ! S" Killed by a " SAY KILLER @ TYPE[] 20 + COUNT SAY
    S"  on level " SAY DEPTH @ NUM S"  with " SAY THEN
  GOLD @ NUM S"  gold. r = again, Esc = exit" SAY
  BEGIN KEY DUP 27 = IF DROP 0 EXIT THEN 114 = UNTIL -1 ;
: GAME   ( -- again? )
  NEWGAME
  BEGIN DRAW OVER? @ 0= WHILE
    KEY CLR  0 ACTED !  COMMAND
    ACTED @ OVER? @ 0= AND IF WORLD THEN
  REPEAT
  OVER? @ 1 = IF 0 ELSE FINISH THEN ;
: ROGUE  BEGIN GAME 0= UNTIL  7 ATTR ! PAGE
  ." Depth " DEPTH @ . ." Gold " GOLD @ . CR ;
ROGUE
