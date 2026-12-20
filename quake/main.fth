\ main.fth: starts levels and plays them, with fingers or with keys over USB.
HEX
\ --- what is in a level: text, "key" "value" pairs in { } ---
: A-PAIR   ( key value ent -- )
  2 PICK C@ 5F = IF 2DROP DROP EXIT THEN \ _ is for the tools that made the level
  S" angle" 4 PICK CALLED? IF SWAP NUMBER>F NIP SWAP .ANGLES 4 + ! DROP EXIT THEN
  ROT S" light" 2 PICK CALLED? IF DROP S" light_lev" KNOWN >Z THEN SET-FIELD ;
: PAIRS    ( a ent -- a' ) \ up to }
  >R BEGIN BEGIN COUNT DUP 21 < WHILE DROP REPEAT 7D = 0= WHILE
    1- QUOTED COPY-OF SWAP QUOTED COPY-OF SWAP ROT ROT R@ A-PAIR REPEAT R> DROP ;
: WANTED?  ( ent -- f ) \ is it there at this skill?
  .SPAWNFLAGS @ F>S 100 THE-SKILL @ 2 MIN LSHIFT AND 0= ;
: COMES    ( ent -- ) \ the function with the name of its class makes it what it is
  DUP .CLASSNAME @ >Z FUNCTION  OVER WANTED? AND DUP 0= IF DROP FREE-ENT EXIT THEN SWAP 0 PERFORM-AS ;
: ALL-COME ( -- ) \ the first is the level itself
  ENTITIES 0 BEGIN ( a ent ) SWAP BEGIN COUNT DUP 7B = 0= WHILE 0= IF 2DROP EXIT THEN REPEAT DROP
    OVER PAIRS  SWAP COMES  NEW-ENT AGAIN ;

\ --- levels ---
VARIABLE ARENA0>                         \ the arena before any level
: LEVEL-FILE ( a u -- ) \ open it
  ARENA0> @ ?DUP IF ARENA> ! ELSE ARENA> @ ARENA0> ! HUNK> @ STAYS ! THEN
  STAYS @ HUNK> !  0 VIEW-LEAF !  VISIBLE 400 0 FILL
  ATLAS-INIT ATLAS-CLEAR MESH-INIT SKY-INIT DOTS-INIT
  FILE DROP LOAD-BSP DUP >BSP WORLD ! ;
20 TABLE LEVEL-NAME                             \ its name, like e1m1
28 TABLE MAP-FILE                        \ maps/e1m1.bsp
40 TABLE KEPT-PARMS   VARIABLE KEPT-FLAGS          \ what the player takes along; the runes
: +Z       ( to a u -- to' ) >R OVER R@ COPIED R> + 0 OVER C! ;
: FRESH-WORLD ( -- )
  FIRST-GLOBALS G /GLOBALS COPIED  ENTS0 /ENT MANY-ENTS * 0 FILL  PLAYER /ENT + ENTS !
  MODELS /MODEL 100 * 0 FILL  2 #MODELS !  0 #STATICS !  0 #DOTS !  0 #MAIL !
  BEAMS /BEAM 8 * 0 FILL  LIGHT-LIST /LIGHT #LIGHTS * 0 FILL  STYLE-TEXTS 100 0 FILL
  HUSH  SAID-LINES 100 0 FILL  0 MIDDLE-TILL !  SAVED SAVED> !  0 RUNNING !  1.0 NOW !  0 OVER? !  0 NEXT-LEVEL !  0 ONCE-MORE !  0 HURT ! 0 GOLDEN ! ;
: FILE-OF  ( z -- ) MAP-FILE S" maps/" +Z SWAP DUP ZLEN +Z S" .bsp" +Z DROP ;      \ MAP-FILE for this level
: START-LEVEL ( -- ) \ the one that LEVEL-NAME names
  LEVEL-NAME FILE-OF
  FRESH-WORLD  MAP-FILE DUP ZLEN LEVEL-FILE
  SUBMODELS WORLD @ 1 >MODEL A-PART  MAP-FILE 1 >MODEL M.NAME !
  MAP-FILE Z> 0 .MODEL !  1.0 0 .MODELINDEX !  F# 4 0 .SOLID !  F# 7 0 .MOVETYPE !
  LEVEL-NAME Z> MAP-NAME !  KEPT-FLAGS @ SERVER-FLAGS !
  0 PLAYING !  ALL-COME  F# 0.1 FRAME-TIME !  PHYSICS PHYSICS
  KEPT-PARMS PARMS 40 COPIED  PLAYER CLEAR-ENT
  S" player" KNOWN PLAYER .NETNAME !
  F-CONNECT @ PLAYER 0 PERFORM-AS  F-PUT-IN @ PLAYER 0 PERFORM-AS  1 PLAYING !
  PLAYER .ANGLES ANGLES V>V  0 PLAYER .FIXANGLE !  PLAYER .ORIGIN 8 + @ LAST-Z !  0 #MAIL ! ;
: NEW-GAME ( a u -- ) \ from this level on, with an axe and a gun
  LEVEL-NAME ROT ROT +Z DROP  FRESH-WORLD F-NEW-PARMS @ PERFORM PARMS KEPT-PARMS 40 COPIED
  0 KEPT-FLAGS !  START-LEVEL ;
: NEXT-ONE ( -- ) \ the shareware has only the first of the four episodes
  NEXT-LEVEL @ >Z FILE-OF  MAP-FILE DUP ZLEN FILE? NIP 0= IF 0 NEXT-LEVEL ! EXIT THEN
  LEVEL-NAME NEXT-LEVEL @ >Z DUP ZLEN +Z DROP
  F-KEEP-PARMS @ PLAYER 0 PERFORM-AS  PARMS KEPT-PARMS 40 COPIED  SERVER-FLAGS @ KEPT-FLAGS !  START-LEVEL ;

\ --- what is being done: 0 forward 1 back 2 left 3 right 4 5 sideways 6 jump 7 fire ---
\ A terminal tells of keys that go down, not up, so each acts for a while
20 TABLE ACTS                            \ until when, or 0
VARIABLE MENU?                           \ is it open? Then CHOICE is 1 + the last act
VARIABLE CHOICE   VARIABLE TAP-X   VARIABLE TAP-Y   \ a finger came down here, in places of hud.fth
: MSECS    ( n -- ticks ) HZ 3E8 / * ;
: ACT!     ( act -- ) MENU? @ IF 1+ CHOICE ! EXIT THEN
  A0 MSECS TICKS + 1 OR SWAP 4 * ACTS + ! ;
: ACT?     ( act -- 0 | 1 )
  4 * ACTS + DUP @ DUP 0= IF NIP EXIT THEN  TICKS - 0< IF 0 SWAP ! 0 ELSE DROP 1 THEN ;
: PUSHED   ( act act' -- f ) ACT? SWAP ACT? - S>F ;

\ --- how fast it is ---
VARIABLE FRAMES   VARIABLE SINCE-WHEN         \ pictures, and since when
VARIABLE THINKING  VARIABLE DRAWING  VARIABLE SHOWING  VARIABLE SOUNDING        \ ticks spent
: TIMED    ( xt variable -- ) TICKS >R SWAP EXECUTE TICKS R> - SWAP +! ;
: .TENTHS  ( n -- ) A U/MOD 0 U.R ." ." 0 U.R SPACE ;
: .MSECS   ( variable -- ) DUP @ FRAMES @ 1 MAX U/MOD NIP HZ 2710 / U/MOD NIP .TENTHS 0 SWAP ! ;
: .RATE    \ since the last time
  CR DECIMAL FRAMES @ 2710 *  TICKS SINCE-WHEN @ - HZ 3E8 / U/MOD NIP 1 MAX U/MOD NIP .TENTHS
  ." pictures a second; ms each: think " THINKING .MSECS ." draw " DRAWING .MSECS ." show " SHOWING .MSECS ." sound " SOUNDING .MSECS
  ." ; at " EYE V@ ROT F>S . SWAP F>S . F>S .
  HEX 0 FRAMES !  TICKS SINCE-WHEN ! ;

\ --- keys over USB. Arrows come as Esc [ A to D, or Esc O A ---
VARIABLE ESCAPE                          \ 1 after Esc, 2 after Esc [
CREATE ARROWS RAW 0 1 3 2 ;              \ acts for A to D
CREATE LETTER-KEYS RAW 77 0 73 1 61 4 64 5 20 6 66 7 0D 7 0 ;    \ w s a d space f Enter
VARIABLE PLAYER-WANTS                    \ a number for .IMPULSE
: LETTER   ( c -- )
  DUP 69 = IF DROP .RATE EXIT THEN       \ i for information
  DUP 6D = IF DROP MENU? @ 0= MENU? ! EXIT THEN                      \ m
  DUP 31 39 WITHIN IF 30 - PLAYER-WANTS ! EXIT THEN                  \ a weapon
  DUP 2F = IF DROP 0A PLAYER-WANTS ! EXIT THEN                       \ / the next one
  LETTER-KEYS BEGIN DUP C@ WHILE 2DUP C@ = IF 1+ C@ ACT! DROP EXIT THEN 2 + REPEAT 2DROP ;
: CHAR     ( c -- )
  DUP 1B = IF DROP 1 ESCAPE ! EXIT THEN
  ESCAPE @ 2 = IF 0 ESCAPE ! 41 - DUP 4 U< IF ARROWS + C@ ACT! ELSE DROP THEN EXIT THEN
  ESCAPE @ IF DROP 2 ESCAPE ! ELSE LETTER THEN ;
: CHARS    BEGIN EVENT DUP WHILE DUP 100 AND IF FF AND CHAR ELSE DROP THEN REPEAT DROP ;

\ --- fingers: the left half is a stick, from where the finger goes down; the right one
\ turns the eye as far as the finger moves. One that goes down in the corner at the bottom
\ right also jumps, and above it fires ---
18 TABLE WERE                            \ for each of 2 fingers: where it was, FX FY, or 0; 1 + what it does
VARIABLE STICK-X  VARIABLE STICK-Y       \ floats, -1.0 to 1.0 or more
: FX       ( finger -- x ) 3 + W@ 10000 OR ;     \ as the phone is held, + 10000: never 0
: FY       ( finger -- y ) 1+ W@ ;       \ from the bottom
: LOOK-BY  ( dx dy -- ) \ pixels
  S>F F# 0.15 F* ANGLES +F!  NEGATE S>F F# 0.15 F* ANGLES 4 + +F! ;
: BUTTON-AT ( x y -- 1+act | 0 ) SWAP 10640 < IF DROP 0 EXIT THEN 190 U/MOD NIP DUP 0= IF DROP 7 ELSE 1 = 8 AND THEN ;
: GOES-DOWN ( x y -- 1+act | 0 ) \ the corner above on the right opens the menu; a gun in the bar is taken
  2DUP 2* 9 / F0 SWAP - TAP-Y !  10000 - 2* 9 / 35 - TAP-X !
  MENU? @ IF 2DROP 100 CHOICE ! 0 EXIT THEN
  2DUP 320 > SWAP 10640 > AND IF 2DROP 1 MENU? ! 0 EXIT THEN
  TAP-Y @ C0 D8 WITHIN TAP-X @ 0 C0 WITHIN AND IF 2DROP TAP-X @ 18 / 2 + 8 MIN PLAYER-WANTS ! 0 EXIT THEN
  BUTTON-AT ;
: FINGER   ( n -- )
  DUP 8 * FINGERS + SWAP 0C * WERE +     ( finger were )
  OVER C@ 3 AND 0= IF 0 SWAP ! DROP EXIT THEN
  DUP @ 0= IF OVER FX OVER !  OVER FY OVER 4 + !  DUP @ OVER 4 + @ GOES-DOWN OVER 8 + !  1 STAY ! THEN
  MENU? @ IF 2DROP EXIT THEN
  OVER FX OVER @ -  2 PICK FY 2 PICK 4 + @ -            ( finger were dx dy )
  2 PICK @ 103C0 < IF S>F F# 160 F/ STICK-Y !  S>F F# 160 F/ STICK-X !  2DROP EXIT THEN
  NEGATE LOOK-BY  DUP 8 + @ ?DUP IF 1- ACT! THEN
  OVER FX OVER !  SWAP FY SWAP 4 + ! ;
: TOUCH    LOOKING @ EXECUTE IF 0 STICK-X ! 0 STICK-Y !  0 FINGER 1 FINGER THEN ;

\ --- a picture ---
VARIABLE THEN-WAS                        \ the time of the last one
: LIMIT    ( f -- f ) 1.0 FMIN -40800000 FMAX ;  \ -1.0
: SECONDS! ( -- ) TICKS DUP THEN-WAS @ - S>F HZ S>F F/ F# 0.1 FMIN F# 0.001 FMAX STEP-TIME ! THEN-WAS ! ;
: STEERED  ( -- ) \ keys and fingers to what the player does
  1 0 PUSHED STICK-Y @ F+ LIMIT F# 400 F* GO-AHEAD !
  4 5 PUSHED STICK-X @ F+ LIMIT F# 400 F* GO-ASIDE !
  3 2 PUSHED STEP-TIME @ F# 140 F* F* ANGLES 4 + +F!
  ANGLES @ F# 80 FMIN F# -70 FMAX ANGLES !
  ANGLES PLAYER .V-ANGLE V>V
  7 ACT? S>F PLAYER .BUTTON0 !  6 ACT? S>F PLAYER .BUTTON2 !
  PLAYER-WANTS @ ?DUP IF S>F PLAYER .IMPULSE !  0 PLAYER-WANTS ! THEN ;
VECTOR LOOKED
: GAME-STEP ( -- ) \ all that happens in STEP-TIME
  STEERED  STEP-TIME @ FRAME-TIME !  LEGS PHYSICS READ-MAIL
  PLAYER .FIXANGLE @ F0= 0= IF PLAYER .ANGLES ANGLES V>V 0 PLAYER .FIXANGLE ! THEN
  ONCE-MORE @ IF START-LEVEL THEN   NEXT-LEVEL @ IF NEXT-ONE THEN ;
: SEE      ( -- ) \ ANGLES is where the player looks, but the eyes also shake
  EYES!  ANGLES LOOKED V>V VIEW-ANGLES ANGLES V>V  RENDER  LOOKED ANGLES V>V ;
: SHOW-IT  NEXT-SHOWN 0= IF S" The GPU hangs" FATAL THEN ;
: LOOK-FROM ( x y z pitch yaw -- ) \ one picture from there, whole numbers
  S>F ANGLES 4 + ! S>F ANGLES !  S>F ROT S>F ROT S>F ROT EYE V!  RENDER SHOW-IT ;
