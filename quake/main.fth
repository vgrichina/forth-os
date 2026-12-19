\ main.fth: opens a level and flies through it, with fingers or with keys over USB.
HEX
\ --- where the player starts: entities are text, "key" "value" pairs in { } ---
: SEEK     ( a a' u -- a'' | 0 ) \ behind the next a' u in the text at a, which a 0 ends
  BEGIN 2 PICK C@ WHILE 2 PICK 2 PICK 2 PICK SAME? IF NIP + EXIT THEN
    ROT 1+ ROT ROT REPEAT 2DROP DROP 0 ;
: WORTH    ( a -- a' f ) \ a whole number there
  DUP C@ 2D = DUP >R IF 1+ THEN
  0 BEGIN OVER C@ 30 - DUP A U< WHILE SWAP A * + SWAP 1+ SWAP REPEAT DROP
  S>F R> IF FNEGATE THEN ;
VECTOR SPOT
: TO-START ( -- )
  ENTITIES S" info_player_start" SEEK BEGIN 1- DUP C@ 7B = UNTIL     ( { )
  DUP S" origin" SEEK 3 + SPOT 3 FOR SWAP WORTH 2 PICK ! 1+ SWAP 4 + NEXT 2DROP
  SPOT V@ F# 22 F+ EYE V!
  S" angle" SEEK ?DUP IF 3 + WORTH NIP ELSE 0 THEN 0 SWAP 0 ANGLES V! ;

\ --- levels ---
VARIABLE ARENA0>                         \ the arena before any level
: LEVEL-FILE ( a u -- ) \ open it
  ARENA0> @ ?DUP IF ARENA> ! ELSE ARENA> @ ARENA0> ! HUNK> @ STAYS ! THEN
  STAYS @ HUNK> !  0 VIEW-LEAF !
  ATLAS-INIT ATLAS-CLEAR MESH-INIT  FILE DROP LOAD-BSP >BSP TO-START ;

\ --- what is being done: 0 forward 1 back 2 left 3 right 4 5 sideways 6 up 7 down ---
\ A terminal tells of keys that go down, not up, so each acts for a while
20 TABLE ACTS                            \ until when, or 0
: MSECS    ( n -- ticks ) HZ 3E8 / * ;
: ACT!     ( act -- ) A0 MSECS TICKS + 1 OR SWAP 4 * ACTS + ! ;
: ACT?     ( act -- 0 | 1 )
  4 * ACTS + DUP @ DUP 0= IF NIP EXIT THEN  TICKS - 0< IF 0 SWAP ! 0 ELSE DROP 1 THEN ;
: PUSHED   ( act act' -- f ) ACT? SWAP ACT? - S>F ;

\ --- how fast it is ---
VARIABLE FRAMES   VARIABLE SINCE-WHEN         \ pictures, and since when
VARIABLE DRAWING  VARIABLE SHOWING       \ ticks spent
: TIMED    ( xt variable -- ) TICKS >R SWAP EXECUTE TICKS R> - SWAP +! ;
: .TENTHS  ( n -- ) A U/MOD 0 U.R ." ." 0 U.R SPACE ;
: .MSECS   ( variable -- ) DUP @ FRAMES @ 1 MAX U/MOD NIP HZ 2710 / U/MOD NIP .TENTHS 0 SWAP ! ;
: .RATE    \ since the last time
  CR DECIMAL FRAMES @ 2710 *  TICKS SINCE-WHEN @ - HZ 3E8 / U/MOD NIP 1 MAX U/MOD NIP .TENTHS
  ." pictures a second; ms each: draw " DRAWING .MSECS ." show " SHOWING .MSECS
  ." ; indices " INDICES# @ . ." at " EYE V@ ROT F>S . SWAP F>S . F>S .
  HEX 0 FRAMES !  TICKS SINCE-WHEN ! ;

\ --- keys over USB. Arrows come as Esc [ A to D, or Esc O A ---
VARIABLE ESCAPE                          \ 1 after Esc, 2 after Esc [
CREATE ARROWS RAW 0 1 3 2 ;              \ acts for A to D
CREATE LETTER-KEYS RAW 77 0 73 1 61 4 64 5 20 6 63 7 0 ;         \ w s a d space c
: LETTER   ( c -- )
  DUP 69 = IF DROP .RATE EXIT THEN       \ i for information
  LETTER-KEYS BEGIN DUP C@ WHILE 2DUP C@ = IF 1+ C@ ACT! DROP EXIT THEN 2 + REPEAT 2DROP ;
: CHAR     ( c -- )
  DUP 1B = IF DROP 1 ESCAPE ! EXIT THEN
  ESCAPE @ 2 = IF 0 ESCAPE ! 41 - DUP 4 U< IF ARROWS + C@ ACT! ELSE DROP THEN EXIT THEN
  ESCAPE @ IF DROP 2 ESCAPE ! ELSE LETTER THEN ;
: CHARS    BEGIN EVENT DUP WHILE DUP 100 AND IF FF AND CHAR ELSE DROP THEN REPEAT DROP ;

\ --- fingers: the left half is a stick, from where the finger goes down; the right one
\ turns the eye as far as the finger moves ---
10 TABLE WERE                            \ for each of 2 fingers: where it was, FX FY, or 0
VARIABLE STICK-X  VARIABLE STICK-Y       \ floats, -1.0 to 1.0 or more
: FX       ( finger -- x ) 3 + W@ 10000 OR ;     \ as the phone is held, + 10000: never 0
: FY       ( finger -- y ) 1+ W@ ;       \ from the bottom
: LOOK-BY  ( dx dy -- ) \ pixels
  S>F F# 0.15 F* ANGLES +F!  NEGATE S>F F# 0.15 F* ANGLES 4 + +F! ;
: FINGER   ( n -- )
  8 * DUP FINGERS + SWAP WERE +          ( finger were )
  OVER C@ 3 AND 0= IF 0 SWAP ! DROP EXIT THEN
  DUP @ 0= IF OVER FX OVER !  OVER FY OVER 4 + !  1 STAY ! THEN
  OVER FX OVER @ -  2 PICK FY 2 PICK 4 + @ -            ( finger were dx dy )
  2 PICK @ 103C0 < IF S>F F# 160 F/ STICK-Y !  S>F F# 160 F/ STICK-X !  2DROP EXIT THEN
  NEGATE LOOK-BY  OVER FX OVER !  SWAP FY SWAP 4 + ! ;
: TOUCH    LOOKING @ EXECUTE IF 0 STICK-X ! 0 STICK-Y !  0 FINGER 1 FINGER THEN ;

\ --- flying ---
VARIABLE THEN-WAS                        \ the time of the last step
: LIMIT    ( f -- f ) 1.0 FMIN -40800000 FMAX ;  \ -1.0
: ALONG+   ( f vector -- ) SWAP EYE EYE V*+ ;
: FLY-STEP ( -- )
  TICKS DUP THEN-WAS @ - S>F HZ S>F F/ F# 0.1 FMIN SWAP THEN-WAS !      ( seconds )
  1 0 PUSHED STICK-Y @ F+ LIMIT OVER F# 320 F* F* V-AHEAD ALONG+
  4 5 PUSHED STICK-X @ F+ LIMIT OVER F# 320 F* F* V-RIGHT ALONG+
  7 6 PUSHED OVER F# 200 F* F* V-UP ALONG+
  3 2 PUSHED F# 140 F* F* ANGLES 4 + +F!
  ANGLES @ F# 89 FMIN F# -89 FMAX ANGLES ! ;
: SHOW-IT  NEXT-SHOWN 0= IF S" The GPU hangs" FATAL THEN ;
: FLYING   BEGIN CHARS TOUCH FLY-STEP ['] RENDER DRAWING TIMED ['] SHOW-IT SHOWING TIMED 1 FRAMES +! AGAIN ;
: FLY      ( -- ) \ until Ctrl-C
  TAPS @ >R 0 TAPS !  TICKS DUP THEN-WAS ! SINCE-WHEN ! 0 FRAMES !
  ['] FLYING ['] OWN CATCH  R> TAPS !  THROW ;
: LOOK-FROM     ( x y z pitch yaw -- ) \ one picture from there, whole numbers
  S>F ANGLES 4 + ! S>F ANGLES !  S>F ROT S>F ROT S>F ROT EYE V!  RENDER SHOW-IT ;
: PLAY
  GPU-OPEN 0= IF ." The GPU does not start" CR EXIT THEN
  TICKS  S" maps/e1m1.bsp" LEVEL-FILE  TICKS SWAP - HZ 3E8 / U/MOD NIP
  DECIMAL ." Level loaded in " . ." ms" CR HEX  FLY ;
