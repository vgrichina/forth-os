\ beer.fth: BEER fills the phone with a beer. Tip it and drink; hold it upright for another.
\ Needs gpu.fth, sensors.fth and buzz.fth. Any key ends it.
HEX
\ 10000 is 1. The glass is 2 high and 2 * WALL wide, 0 in the middle.
\ The beer has its own directions: s along the surface, p against gravity.
9000 CONSTANT WALL
VARIABLE UPX  VARIABLE UPY       \ where up is, 1 long: it swings after the real one
VARIABLE VX   VARIABLE VY        \ how fast
VARIABLE FULL                    \ of the glass; 10000 is all of it
VARIABLE TOP                     \ p of the surface
VARIABLE HEAD                    \ how thick the foam is
VARIABLE CLOCK                   \ pictures so far
VARIABLE THIRST                  \ pictures since it was empty; -1: being filled

VARIABLE RAD
: ROOT    ( u -- root ) RAD ! 0  10 FOR 1 R@ 1- LSHIFT OVER OR
    RAD @ OVER DUP * U< IF DROP ELSE NIP THEN NEXT ;
: LENGTH  ( x y -- n ) DUP * SWAP DUP * + ROOT ;

\ --- how it moves ---
: SWING   ( to at speed -- ) >R  DUP @ ROT SWAP - 30 /  R@ @ DUP 10 / - +  DUP R> !  SWAP +! ;
: SWINGS  ( x y -- )             \ what the sensor says, 3E8 is 1 g; lying flat counts as upright
  2DUP LENGTH DUP 12C < IF DROP 2DROP 0 10000 ELSE
    DUP >R SWAP 10000 * SWAP / SWAP 10000 * R> / SWAP THEN
  UPY VY SWING  UPX VX SWING
  UPX @ 40 / UPY @ 40 / LENGTH 40 *  DUP 2000 > IF
    UPX @ 400 * OVER 40 / /  UPX !  UPY @ 400 * OVER 40 / /  UPY ! THEN DROP ;
\ How much is below a line at p: a glass seen at an angle is as wide as a trapezoid. So back from
\ the amount to p: near a corner with a root, between the corners straight
VARIABLE LONG  VARIABLE SHORT
: SIDES   ( -- ) UPX @ ABS WALL F*  UPY @ ABS  2DUP MIN SHORT ! MAX LONG ! ;
: RISE    ( amount -- p )        \ up to 8000
  DUP LONG @ F* 2* SHORT @ < IF
    LONG @ SHORT @ F* F* 8 * 10000 * ROOT  LONG @ SHORT @ + -
  ELSE 2* 10000 - LONG @ F* THEN ;
: SURFACE ( -- p ) SIDES FULL @ DUP 8000 > IF 10000 SWAP - RISE NEGATE ELSE RISE THEN ;
: LIP     ( -- p ) UPY @  UPX @ ABS WALL F* - ;       \ the lower corner of the opening
: DRINK   ( -- )
  TOP @ LIP - DUP 0 > IF 20 / 500 MIN 40 + NEGATE FULL +! ELSE DROP THEN
  FULL @ DUP 0 > SWAP 2000 < AND IF -100 FULL +! THEN           \ the last sip goes by itself
  FULL @ 80 < IF 0 FULL ! THIRST @ 0 MAX THIRST ! THEN ;
: UPRIGHT? ( -- f ) UPY @ F000 > ;
: BARMAN  ( -- )                 \ an empty glass held upright gets filled
  THIRST @ 0< IF
    180 FULL +!  60 HEAD +!  FULL @ DC00 > IF 1 THIRST ! THEN
  ELSE
    HEAD @ 1C00 > IF -18 HEAD +! THEN
    FULL @ 0= IF 1 THIRST +!  0 HEAD !  THIRST @ 80 > UPRIGHT? AND IF -1 THIRST ! THEN THEN
  THEN ;
: BEER-STEP ( x y -- ) SWINGS  SURFACE TOP !  THIRST @ 0< 0= IF DRINK THEN  BARMAN  SURFACE TOP !  1 CLOCK +! ;

\ --- how it looks ---
VARIABLE V>   VARIABLE SHADE   VARIABLE SIXES   VARIABLE QUADS#
VARIABLE FROTH   VARIABLE FIZZ   VARIABLE BURP
: FLOAT!  ( n a -- ) SWAP FLOAT SWAP ! ;
: ,!      ( a n -- a+4 ) OVER ! 4 + ;
: V       ( x y u v -- )
  FLOAT SWAP FLOAT  V> @ C + SWAP ,!  SWAP ,!  0 ,!  0 ,!  SHADE @ ,!  DROP
  FLOAT SWAP FLOAT  V> @ SWAP ,!  SWAP ,!  0 ,!  DROP  20 V> +! ;
: QUADS[  ( n -- ) DUP QUADS# !  80 * FRESH DUP V> ! MESH ;
: ]QUADS  ( -- ) SIXES @ QUADS# @ 6 * BATCH ;
VARIABLE SX  VARIABLE SY  VARIABLE SR
: SPRITE  ( x y r -- )
  SR ! SY ! SX !
  SX @ SR @ - SY @ SR @ + 0 0 V          SX @ SR @ + SY @ SR @ + 10000 0 V
  SX @ SR @ - SY @ SR @ - 0 10000 V      SX @ SR @ + SY @ SR @ - 10000 10000 V ;
CREATE CORNERS6 0 , 1 , 2 , 2 , 1 , 3 ,
: SIXES!  ( -- ) 100 18 * ROOM-FOR SIXES !
  100 FOR 6 FOR R@ 1- 4 * CORNERS6 + @  R> R@ SWAP >R 1- 4 * +
    R> R@ SWAP >R 1- 18 * R@ 1- 4 * + SIXES @ + ! NEXT NEXT ;
: HASH    ( i n -- 0..FFFF ) 35 * + 9E37 * DUP 7 RSHIFT XOR 6A09 * 5 RSHIFT FFFF AND ;

\ Round pictures, 40 x 40: the foam's are light above, a bubble's is a bright rim and a glint
: FROM-MIDDLE ( x y -- r ) 2* 3F - SWAP 2* 3F - LENGTH ;       \ 3F at the edge
: SOFT    ( r -- alpha ) 3C SWAP - 20 * 0 MAX FF MIN ;
: FROTHY  ( x y -- color ) 2DUP FROM-MIDDLE SOFT 18 LSHIFT >R NIP 2 / FF SWAP - 10101 * R> OR ;
: FIZZY   ( x y -- color )
  2DUP FROM-MIDDLE DUP SOFT SWAP DUP * 18 / 30 + FF MIN MIN >R
  14 - SWAP 14 - SWAP LENGTH 7 < IF R> DROP FF ELSE R> THEN 18 LSHIFT FFFFFF OR ;
: ROUND-ONE ( xt -- image ) 40 40 1 10 IMAGE DUP >R  0 SWAP LEVEL SX ! 2DROP
  SWAP SY !  40 FOR 40 FOR  R@ 1-  R> R@ SWAP >R 40 SWAP -  SY @ EXECUTE  OVER R@ 1- 4 * + ! NEXT
  SX @ + NEXT DROP R> ;
: BURP!   ( -- ) 28 10 1 30 IMAGE BURP !  0 BURP @ LEVEL SX ! 2DROP
  10 FOR DUP  5 FOR S" BURP!" DROP 5 R@ - + C@ 10 * FONT + 10  R> R@ SWAP >R - + C@
      8 FOR 2DUP 80 AND IF -1 ELSE FFFFFF THEN SWAP ! 2* SWAP 4 + SWAP NEXT DROP NEXT DROP
    SX @ + NEXT DROP ;

40 BUFFER VIEW
: VIEW!   ( n i -- ) 4 * VIEW + FLOAT! ;
: WIDE    ( n -- n ) 1C71C F* ;                                  \ over WALL
: LOOK    ( x y -- )                                               \ up is there
  VIEW 40 ERASE  2DUP WIDE 0 VIEW! NEGATE 1 VIEW!  SWAP WIDE 4 VIEW! 5 VIEW!
  10000 A VIEW!  10000 F VIEW!  VIEW PLACE ;
: CRISP   ( -- n ) VX @ ABS VY @ ABS + 2 / 800 MIN 60 + ;        \ height of the waves
: WAVE    ( s -- p ) DUP CLOCK @ 300 * + SIN  SWAP 2* CLOCK @ 1F0 * - SIN 2 / +  CRISP F* TOP @ + ;
2800 CONSTANT STEP#
: BAND    ( lift depth above below -- ) \ 10 quads along the surface, between two colors
  SY ! SX ! RAD ! SR !  10 QUADS[
  10 FOR R@ 1- 8 - STEP# *
    SX @ SHADE !  DUP WAVE SR @ + >R DUP R> 0 0 V  DUP STEP# + DUP WAVE SR @ + 0 0 V
    SY @ SHADE !  DUP TOP @ RAD @ - 0 0 V  STEP# + TOP @ RAD @ - 0 0 V
  NEXT ]QUADS ;
VARIABLE LIFT
: FOAM-ROW ( lift seed color -- ) \ 40 balls of foam
  SHADE ! RAD ! LIFT !  40 QUADS[
  40 FOR  R@ RAD @ HASH 8000 - 5 * 2 /                          \ s, anywhere
    DUP WAVE LIFT @ + R@ RAD @ 1+ HASH HEAD @ 4 / F* +
    R@ RAD @ 2 + HASH HEAD @ 3 / F* HEAD @ 5 / +  SPRITE
  NEXT ]QUADS ;
: FOAM    ( -- )
  HEAD @ 100 < IF EXIT THEN
  1 BLEND SHADED FROTH @ USE  HEAD @ 3 * 4 / 11 FFD8F0FF FOAM-ROW
  PLAIN 0 BLEND  HEAD @ 4 * 5 / 0 FFDCF4FF FFB0DCF8 BAND
  1 BLEND SHADED FROTH @ USE  HEAD @ 2 / 23 FFE4F8FF FOAM-ROW
  HEAD @ 4 / 31 FFD0ECFC FOAM-ROW  0 35 FFC8ECFC FOAM-ROW ;
: FIZZLE  ( -- )                 \ bubbles rise, each with its own speed
  1 BLEND SHADED FIZZ @ USE  C0FFFFFF SHADE !  60 QUADS[
  60 FOR
    R@ 1 HASH 8000 - 2*  R@ 400 * CLOCK @ 200 * + SIN 80 / +    \ s
    R@ 2 HASH  R@ 3 HASH C0 / 80 + CLOCK @ * + FFFF AND  28 * 10 / 14000 -       \ p
    R@ 4 HASH 50 / 180 +                                           \ size
    2DUP + TOP @ > IF DROP 0 THEN SPRITE
  NEXT ]QUADS ;
: SHINE   ( -- )                 \ on the glass, which stays where it is
  0 10000 LOOK  PLAIN 1 BLEND  2 QUADS[
  2 FOR R@ 1- IF -7C00 -6400 ELSE 7400 7C00 THEN SX ! SR !
    04FFFFFF SHADE !  SR @ 10000 0 0 V  SX @ 10000 0 0 V
    28FFFFFF SHADE !  SR @ -10000 0 0 V  SX @ -10000 0 0 V  NEXT ]QUADS ;
: BURPING ( -- )
  FULL @  THIRST @ 8 < OR  THIRST @ 0< OR IF EXIT THEN
  1 BLEND SHADED BURP @ USE  -1 SHADE !
  THIRST @ 200 * SIN ABS 8 / 4000 + SX !  SX @ 2 * 5 / SY !  1 QUADS[
  SX @ NEGATE SY @ 0 0 V          SX @ SY @ 10000 0 V
  SX @ NEGATE SY @ NEGATE 0 10000 V  SX @ SY @ NEGATE 10000 10000 V ]QUADS ;
: GLASS   ( -- )                 \ one picture
  140C08 CLEAR  0 BACKS  UPX @ UPY @ LOOK
  FULL @ IF PLAIN  0 28000 FF28B8FF FF0048B0 BAND  FIZZLE FOAM THEN  BURPING  SHINE ;
: BEER!   ( -- ) SIXES!  ['] FROTHY ROUND-ONE FROTH !  ['] FIZZY ROUND-ONE FIZZ !  BURP!
  0 UPX ! 10000 UPY ! 0 VX ! 0 VY !  0 FULL ! 0 HEAD ! -1 THIRST !  0 CLOCK !  SURFACE TOP ! ;
: SHAKE   ( -- )                 \ the burp can be felt, too
  FULL @ IF 0 ELSE THIRST @ THEN
  DUP 8 = IF MOTOR-ON THEN  DUP A = IF 80 MOTOR-TUNES THEN  DUP 20 = IF MOTOR-OFF THEN  DROP ;
: ROUNDS  ( -- ) BEGIN ACCEL DROP BEER-STEP GLASS SHAKE
    NEXT-SHOWN 0= IF ." The GPU hangs" CR EXIT THEN  INKEY UNTIL ;
: BEER    ( -- ) ACCEL DROP 2DROP  GPU-OPEN 0= IF ." The GPU does not start" CR EXIT THEN  BEER! ['] ROUNDS OWN  MOTOR-OFF ;
