\ keys.fth: a keyboard on the touch screen. It sends a PC's scancodes, so the
\ rest works as there. Shift and Ctrl stay on for the next key.

\ 5 rows of E keys; a key repeated is a wide one
CREATE KEYS RAW
  01 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E
  0F 10 11 12 13 14 15 16 17 18 19 1A 1B 2B
  1D 1E 1F 20 21 22 23 24 25 26 27 28 1C 1C
  2A 2C 2D 2E 2F 30 31 32 33 34 35 29 48 2A
  1D 1D 39 39 39 39 39 39 39 39 39 4B 50 4D ;
CREATE NAMES                           \ of keys that KEYMAP has no letter for
1 C, ROW, Esc E C, ROW, Del F C, ROW, Tab 1C C, ROW, Ret 1D C, ROW, Ctl 2A C, ROW, Shf
RAW 48 18 20 20  50 19 20 20  4B 1B 20 20  4D 1A 20 20  0 ;
VARIABLE MODS                          \ 1 shift, 2 ctrl
VARIABLE PRESSED  -1 PRESSED !         \ key number, or -1
: LABEL   ( code -- a u )
  NAMES BEGIN DUP C@ WHILE 2DUP C@ = IF NIP 1+ 3 EXIT THEN 4 + REPEAT DROP
  MODS @ 1 AND IF 3A + THEN KEYMAP + 1 ;

\ --- its picture, in text cells ---
VARIABLE KEY#   VARIABLE LINE#   VARIABLE X#
: CODE#   ( key -- code ) KEYS + C@ ;
: COLUMN  ( key -- x ) E MOD 50 * D + E / ;
: PAINT   ( -- color ) \ white while pressed, yellow while it stays on
  KEY# @ PRESSED @ = IF F EXIT THEN
  KEY# @ CODE# DUP 2A = MODS @ 1 AND AND  SWAP 1D = MODS @ 2 AND AND OR IF E ELSE 7 THEN ;
: CELL!   ( char color x -- ) LINE# @ 50 * + 2* KEYTEXT + >R R@ 1+ C! R> C! ;
: WIDE?   ( key -- f ) \ the same wide key as KEY# ?
  DUP E / KEY# @ E / = IF DUP 0< 0= IF CODE# KEY# @ CODE# = EXIT THEN THEN DROP 0 ;
: BAR     ( char color -- ) \ one line of a key, with a gap to the next one
  KEY# @ COLUMN  KEY# @ E MOD D = IF 50 ELSE KEY# @ 1+ COLUMN THEN OVER -
  FOR >R 2DUP R@ CELL! R> 1+ NEXT
  KEY# @ 1+ WIDE? IF DROP ELSE 1- 20 0 ROT CELL! THEN 2DROP ;
: CAP     \ draw KEY#
  KEY# @ E / TALL * EDGES 50 / + LINE# !
  TALL 1- FOR 20 PAINT 4 LSHIFT BAR 1 LINE# +! NEXT  DF PAINT BAR
  KEY# @ 1- WIDE? 0= IF
    TALL 2 / NEGATE LINE# +!
    KEY# @ COLUMN 1+ X# !  KEY# @ CODE# LABEL
    FOR COUNT PAINT 4 LSHIFT X# @ CELL! 1 X# +! NEXT DROP
  THEN ;
: KEYBOARD 46 FOR R@ 1- KEY# ! CAP NEXT ;

\ --- fingers to events ---
VARIABLE LATER                         \ events to come, a byte each
CREATE HELD -1 , -1 ,                  \ the key each finger went down on, or -1
VARIABLE SINCE                         \ when we last looked
VARIABLE AGAIN#                        \ when the key repeats
: MILLIS  HZ 3E8 / * ;
: UNDER   ( finger -- key | -1 | -2 ) \ -1 no finger, -2 not on the keyboard
  DUP C@ 3 AND 0= IF DROP -1 EXIT THEN
  437 OVER 1+ W@ - 2B /  EDGES 50 / -  DUP 0< IF 2DROP -2 EXIT THEN
  TALL / 4 MIN E *  SWAP 3 + W@ E * 780 / D MIN + ;
: STRIKE  ( code -- event )
  DUP 2A = OVER 1D = OR IF
    DUP 2A = IF 1 ELSE 2 THEN  DUP MODS @ XOR MODS !
    MODS @ AND 0= IF 80 OR THEN EXIT
  THEN
  MODS @ 2 AND IF 9D ELSE 0 THEN  MODS @ 1 AND IF 8 LSHIFT AA OR THEN  LATER !
  0 MODS ! ;
: HIT     ( key -- event | 0 )
  1 STAY !
  EDGE @ 7D0 = IF DROP EDGES EDGE ! 0 EXIT THEN
  DUP 0< IF DROP 0 EXIT THEN
  DUP PRESSED !  1F4 MILLIS TICKS + AGAIN# !  CODE# STRIKE  KEYBOARD ;
: REPEATS ( -- event | 0 ) \ for Del, space and the arrows
  AGAIN# @ TICKS - 0< IF
    PRESSED @ CODE# DUP E = OVER 38 > OR IF 3C MILLIS TICKS + AGAIN# ! EXIT THEN DROP
  THEN 0 ;
: TAPPED  ( -- event | 0 )
  LATER @ ?DUP IF DUP 8 RSHIFT LATER ! FF AND EXIT THEN
  TICKS SINCE @ - F MILLIS U< IF 0 EXIT THEN  TICKS SINCE !
  LOOKING @ EXECUTE 0= IF 0 EXIT THEN
  0 2 FOR
    R@ 1- 8 * FINGERS + UNDER  R@ 1- 4 * HELD +      ( event key held )
    DUP @ -1 = IF OVER SWAP !  DUP -1 = IF DROP ELSE NIP HIT THEN
    ELSE OVER -1 = IF ! ELSE 2DROP THEN THEN
  NEXT
  DUP 0= PRESSED @ 0< 0= AND IF
    HELD @ HELD 4 + @ AND -1 = IF -1 PRESSED ! KEYBOARD ELSE DROP REPEATS THEN
  THEN ;
: KEYS-ON CALM KEYBOARD EDGES EDGE !  ['] TAPPED TAPS ! ;
