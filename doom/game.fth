\ game.fth: what is around the levels: title, menu, the numbers after a level, the end.
\ From g_game.c, m_menu.c, wi_stuff.c, f_finale.c and d_main.c.
HEX

VARIABLE MODE                            \ 0 title, 1 in a level, 2 after one, 3 the end
VARIABLE CLOCK                           \ tics since the mode began
: MODE!     ( n -- ) MODE ! 0 CLOCK ! ;
: NEW-GAME  ( skill episode map -- )
  GAMEMAP ! EPISODE !  0 RND# !  DIFFICULTY  2 PLAYER P.STATE !  0 MESSAGE-TICS !  START-LEVEL  1 MODE! ;

\ --- after a level ---
LUMP: WIMAP0 ISLAND     LUMP: WIA00000 LAVA    LUMP: WILV00 LEVEL-NAMES  LUMP: WIF FINISHED
LUMP: WIENTER ENTERING  LUMP: WISPLAT SPLAT    LUMP: WIURH0 YOU-ARE-HERE LUMP: WINUM0 WI-0
LUMP: WIPCNT WI-PERCENT LUMP: WICOLON COLON-PIC LUMP: WISUCKS SUCKS
LUMP: WIOSTK KILLS-PIC  LUMP: WIOSTI ITEMS-PIC LUMP: WISCRT2 SECRETS-PIC
LUMP: WITIME TIME-PIC   LUMP: WIPAR PAR-PIC
CREATE PARS 1E C, 4B C, 78 C, 5A C, A5 C, B4 C, B4 C, 1E C, A5 C,       \ seconds
DECIMAL
CREATE PLACES                            \ x and y of each level on the map
  185 C, 164 C, 148 C, 143 C, 69 C, 122 C, 209 C, 102 C, 116 C, 89 C, 166 C, 55 C, 71 C, 56 C, 135 C, 29 C, 71 C, 24 C,
CREATE FLOWS                             \ where the lava moves
  224 C, 104 C, 184 C, 160 C, 112 C, 136 C, 72 C, 112 C, 88 C, 96 C, 64 C, 48 C, 192 C, 40 C, 136 C, 16 C, 80 C, 16 C, 64 C, 24 C,
HEX
: SPOT-AT   ( n table -- x y ) SWAP 2* + COUNT SWAP C@ ;
VARIABLE LEVEL  VARIABLE NEXT-LEVEL      \ from 1
VARIABLE BEEN-9                          \ the secret level is done
VARIABLE STAGE                           \ even: counts kills, items, secrets, times; A waits,
                                         \ B shows the next level, C goes there. Others: a pause
VARIABLE WAIT
CREATE GOALS 14 ALLOT                    \ the five numbers: percents of kills, items and
CREATE COUNTS 14 ALLOT                   \ secrets, seconds, par; and how far they are shown
VARIABLE HELD                            \ buttons of the last tic
: PRESSED   ( -- f ) CMD C.BUTTONS @ 3 AND  HELD @ -1 XOR OVER AND  SWAP HELD ! ;
: PART      ( n total -- percent ) 1 MAX SWAP 64 * SWAP S/ ;
: LEVEL-DONE ( -- )
  GAMEMAP @ LEVEL !
  LEVEL @ 8 = IF 3 MODE! EXIT THEN                                      \ the last one
  LEVEL @ 9 = IF -1 BEEN-9 ! 4 ELSE LEAVING @ 2 = IF 9 ELSE LEVEL @ 1+ THEN THEN NEXT-LEVEL !
  PLAYER P.KILLS @ TOTALKILLS @ PART GOALS !  PLAYER P.ITEMS @ TOTALITEMS @ PART GOALS 4 + !
  PLAYER P.SECRETS @ TOTALSECRETS @ PART GOALS 8 + !
  LEVELTIME @ 23 S/ GOALS C + !  LEVEL @ 1- PARS + C@ GOALS 10 + !
  5 FOR -1 COUNTS R@ 1- TH ! NEXT
  1 STAGE !  23 WAIT !  -1 HELD !  2 MODE!
  PLAYER P.POWERS 18 0 FILL  PLAYER P.CARDS 18 0 FILL                   \ what one cannot take along
  0 PLAYER P.EXTRALIGHT !  0 PLAYER P.FIXEDCOLORMAP !  0 PLAYER P.DAMAGE !  0 PLAYER P.BONUS ! ;
: NEXT-STAGE ( -- ) 1 STAGE +! ;
: CLIMB     ( step n -- f ) \ the n-th number, until it is there
  >R  COUNTS R@ TH @ +  GOALS R@ TH @ MIN  DUP COUNTS R@ TH !  GOALS R> TH @ = ;
: WAITED    ( -- f ) -1 WAIT +!  WAIT @ 1 < ;
: GO-ON     ( -- ) \ to the next level
  NEXT-LEVEL @ GAMEMAP !  START-LEVEL  0 MESSAGE-TICS !  1 MODE! ;
: STATS-TIC ( -- )
  PRESSED STAGE @                                                       ( hurry? stage )
  DUP C = IF 2DROP WAITED IF GO-ON THEN EXIT THEN
  DUP B = IF DROP WAITED OR IF A WAIT ! NEXT-STAGE THEN EXIT THEN
  DUP A = IF DROP IF DSSGCOCK SOUND0  8C WAIT ! NEXT-STAGE THEN EXIT THEN
  SWAP IF DROP DSBAREXP SOUND0  GOALS COUNTS 14 MOVE A STAGE ! EXIT THEN                 \ all at once
  DUP 1 AND IF DROP WAITED IF 23 WAIT ! NEXT-STAGE THEN EXIT THEN
  CLOCK @ 3 AND 0= IF DSPISTOL SOUND0 THEN
  8 = IF 3 3 CLIMB 3 4 CLIMB AND ELSE 2 STAGE @ 2 S/ 1- CLIMB THEN IF DSBAREXP SOUND0 NEXT-STAGE THEN ;
: .PERCENT  ( y n -- ) \ the n-th number
  COUNTS SWAP TH @ DUP 0< IF 2DROP EXIT THEN
  >R 10E OVER WI-PERCENT PIC  10E SWAP R> WI-0 FIGURES ;
: .TIME     ( x n -- ) \ it ends at x
  WI-0 ZERO !  COUNTS SWAP TH @  DUP 0< IF 2DROP EXIT THEN
  DUP E0F > IF DROP SUCKS WIDE - A8 SUCKS PIC EXIT THEN
  3C U/MOD >R  A8 SWAP FIGURE FIGURE DROP                               ( x y ; minutes )
  SWAP COLON-PIC WIDE - SWAP  2DUP COLON-PIC PIC  R> ?DUP IF FIGURE FIGURE DROP THEN 2DROP ;
: .NAME     ( y level -- ) 1- LEVEL-NAMES + CENTERED ;
: .SPLAT    ( level -- ) 1- PLACES SPOT-AT SPLAT PIC ;
: .STATS    ( -- )
  2 LEVEL @ .NAME  11 FINISHED CENTERED
  32 32 KILLS-PIC PIC  32 44 ITEMS-PIC PIC  32 56 SECRETS-PIC PIC
  32 0 .PERCENT  44 1 .PERCENT  56 2 .PERCENT
  10 A8 TIME-PIC PIC  90 3 .TIME  B0 A8 PAR-PIC PIC  130 4 .TIME ;
: .NEXT     ( -- )
  LEVEL @ 9 = IF NEXT-LEVEL @ 1- ELSE LEVEL @ THEN FOR R@ .SPLAT NEXT  BEEN-9 @ IF 9 .SPLAT THEN
  STAGE @ C =  WAIT @ 1F AND 14 <  OR IF NEXT-LEVEL @ 1- PLACES SPOT-AT YOU-ARE-HERE PIC THEN
  2 ENTERING CENTERED  11 NEXT-LEVEL @ .NAME ;
: DRAW-STATS ( -- )
  0 0 ISLAND PIC
  A FOR R@ 1- FLOWS SPOT-AT  CLOCK @ R@ 7 * + B / 3 MOD R@ 1- 3 * - LAVA + PIC NEXT
  STAGE @ B < IF .STATS ELSE .NEXT THEN ;

\ --- the end of the episode: a letter in three tics, then a picture ---
LUMP: HELP2 HELP-2   LUMP: HELP1 HELP-1   LUMP: TITLEPIC TITLE   LUMP: CREDIT CREDITS
S" FLOOR4_8" FLAT# CONSTANT PAPER
: LINE,     ( a u -- ) DUP C, S, ;
CREATE LETTER-HOME                       \ 0 ends it
S" Once you beat the big badasses and" LINE,       S" clean out the moon base you're supposed" LINE,
S" to win, aren't you? Aren't you? Where's" LINE,  S" your fat reward and ticket home? What" LINE,
S" the hell is this? It's not supposed to" LINE,   S" end this way!" LINE,   S"  " LINE,
S" It stinks like rotten meat, but looks" LINE,    S" like the lost Deimos base.  Looks like" LINE,
S" you're stuck on The Shores of Hell." LINE,      S" The only way out is through." LINE,   S"  " LINE,
S" To continue the DOOM experience, play" LINE,    S" The Shores of Hell and its amazing" LINE,
S" sequel, Inferno!" LINE,  0 C, ALIGN
: PAVE      ( -- ) 3E8 FOR R@ 1-  DUP 5 / 3F AND 40 * PAPER >FLAT +  SWAP 40 * SCREEN# +  40 COPY NEXT ;
: DRAW-END  ( -- )
  CLOCK @ 6A4 > IF 0 0 HELP-2 PIC EXIT THEN
  PAVE  A LETTER-HOME CLOCK @ A - 0 MAX 3 /                             ( y line letters )
  BEGIN OVER C@ OVER AND WHILE >R
    2DUP COUNT R@ MIN >R >R A SWAP R> R> TEXT
    COUNT DUP R> SWAP - 1- 0 MAX >R + SWAP B + SWAP R> REPEAT 2DROP DROP ;

\ --- menu. A page: how many items, x y of the first, what to do with the chosen one,
\ two headings with x y, and the pictures of the items, 10 apart ---
VARIABLE PAGE                            \ 0: no menu
VARIABLE ITEM
: ITEMS     ( -- n ) PAGE @ @ ;
: TO-PAGE   ( page item -- ) ITEM ! PAGE ! ;
: CLOSE     ( -- ) 0 PAGE ! ;
: PICS,     ( "lump" ... ; ) BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE LUMP# MUST , REPEAT 2DROP ;
: PLAY-AT   ( skill -- ) CLOSE 0 BEEN-9 ! 1 1 NEW-GAME ;
\ Pages of text have 0 items; their action gets the key
: YES?      ( key -- f ) CLOSE DUP 59 = SWAP D = OR ;
: SURE      ( key -- ) YES? IF 4 PLAY-AT THEN ;
VARIABLE QUITTING                        \ 1: the loop around TIC and DRAW ends
: LEAVE!    ( key -- ) YES? IF 1 QUITTING ! THEN ;
: ENOUGH    ( key -- ) DROP CLOSE ;
CREATE NIGHTMARE?  0 , 0 , 0 , ' SURE ,
CREATE QUIT?       0 , 0 , 0 , ' LEAVE! ,
CREATE ORDER-IT    0 , 0 , 0 , ' ENOUGH ,
CREATE HELP-PAGE-2 0 , 0 , 0 , ' ENOUGH ,
: MORE      ( key -- ) DROP HELP-PAGE-2 0 TO-PAGE ;
CREATE HELP-PAGE-1 0 , 0 , 0 , ' MORE ,
: SKILL!    ( item -- ) DUP 4 = IF DROP NIGHTMARE? 0 TO-PAGE ELSE PLAY-AT THEN ;
CREATE SKILLS      5 , 30 , 3F , ' SKILL! ,
  60 , E , PICS, M_NEWG ;   36 , 26 , PICS, M_SKILL M_JKILL M_ROUGH M_HURT M_ULTRA M_NMARE ;
: EPISODE!  ( item -- ) IF ORDER-IT 0 ELSE SKILLS 2 THEN TO-PAGE ;
CREATE EPISODES    3 , 30 , 3F , ' EPISODE! ,
  36 , 26 , PICS, M_EPISOD ;  36 , 26 , PICS, M_EPISOD M_EPI1 M_EPI2 M_EPI3 ;
: MAIN!     ( item -- )
  DUP 0= IF DROP EPISODES ELSE 1 = IF HELP-PAGE-1 ELSE QUIT? THEN THEN 0 TO-PAGE ;
CREATE MAIN        3 , 61 , 40 , ' MAIN! ,
  5E , 2 , PICS, M_DOOM ;     5E , 2 , PICS, M_DOOM M_NGAME M_RDTHIS M_QUITG ;
LUMP: M_SKULL1 SKULL
: PAGE@     ( n -- value ) PAGE @ SWAP TH @ ;
: DRAW-MENU ( -- )
  PAGE @ 0= IF EXIT THEN
  PAGE @ HELP-PAGE-1 = IF 0 0 HELP-1 PIC THEN
  PAGE @ HELP-PAGE-2 = IF 0 0 HELP-2 PIC THEN
  PAGE @ NIGHTMARE? = IF  50 S" are you sure? this skill level" CENTER-TEXT
    58 S" isn't even remotely fair." CENTER-TEXT  68 S" press y or n." CENTER-TEXT THEN
  PAGE @ QUIT? = IF  50 S" do you want to quit?" CENTER-TEXT  60 S" press y or n, or tap fire." CENTER-TEXT THEN
  PAGE @ ORDER-IT = IF  50 S" this is the shareware version of doom." CENTER-TEXT
    60 S" you need to order the entire trilogy." CENTER-TEXT  70 S" press a key." CENTER-TEXT THEN
  ITEMS 0= IF EXIT THEN
  4 PAGE@ 5 PAGE@ 6 PAGE@ PIC  7 PAGE@ 8 PAGE@ 9 PAGE@ PIC
  ITEMS FOR 1 PAGE@  2 PAGE@ R@ 1- 10 * +  R@ 9 + PAGE@ PIC NEXT
  1 PAGE@ 20 -  2 PAGE@ 5 - ITEM @ 10 * +  SKULL LEVELTIME @ CLOCK @ + 3 >> 1 AND + PIC ;
: MOVE-BY   ( n -- ) ITEM @ + ITEMS + ITEMS MOD ITEM !  DSPSTOP SOUND0 ;
: MENU-KEY  ( c -- )
  PAGE @ 0= IF
    1B = MODE @ 1 AND 0= MODE @ 2 = 0= AND OR MODE @ 3 = OR IF
      MAIN 0 TO-PAGE DSSWTCHN SOUND0 THEN EXIT THEN
  ITEMS 0= IF 3 PAGE@ EXECUTE DSSWTCHX SOUND0 EXIT THEN
  DUP 1B = IF CLOSE DSSWTCHX SOUND0 THEN
  DUP C8 = IF -1 MOVE-BY THEN  DUP D0 = IF 1 MOVE-BY THEN
  D = IF ITEM @ 3 PAGE@ EXECUTE DSPISTOL SOUND0 THEN ;
VARIABLE WANTED                          \ what CMD needs to change the weapon
: WEAPON-KEY ( n -- ) 1- 3 LSHIFT 4 OR WANTED ! ;

\ --- all together ---
: GAME-INIT ( -- ) PLAY-INIT CLOSE 0 MODE! ;
: GAME-TIC  ( -- )
  PLAYER P.STATE @ 2 = IF START-LEVEL THEN
  WANTED @ CMD C.BUTTONS DUP @ ROT OR SWAP !  0 WANTED !
  LEVEL-TIC  FACE-TIC MESSAGE-TIC  LEAVING @ IF LEVEL-DONE THEN ;
: TIC       ( -- ) \ a 35th of a second
  1 CLOCK +!  FOLLOW
  MODE @ 1 = IF PAGE @ 0= IF GAME-TIC THEN EXIT THEN                    \ the menu stops the game
  MODE @ 2 = IF STATS-TIC THEN ;
: DRAW-TITLE ( -- ) 0 0 CLOCK @ 249 MOD 181 < IF TITLE ELSE CREDITS THEN PIC ;
: DRAW      ( -- )
  MODE @ DUP 0= IF DRAW-TITLE THEN  DUP 1 = IF RENDER STATUS-BAR .MESSAGE THEN
  DUP 2 = IF DRAW-STATS THEN  3 = IF DRAW-END THEN  DRAW-MENU ;
: PALETTE#  ( -- n ) MODE @ 1 = IF PALETTE ELSE 0 THEN ;
