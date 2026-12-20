\ hud.fth: flat pictures and letters over the view: status bar, messages, the end of a level.
\ Places are in units of 1/240 of the height as the phone is held: x 0 to 320 are in the
\ middle, as on the screens of 1996, the corners at -53 and 373; y 0 is the upper edge.
HEX
CREATE FLAT-VIEW  0 , F# -0.0046875 , 0 , 0 ,  F# -0.0083333 , 0 , 0 , 0 ,  0 , 0 , 0 , 0 ,  1.0 , F# 0.75 , 0 , 1.0 ,
VARIABLE INK                             \ aabbggrr, multiplies
: FLAT     ( -- ) FLAT-VIEW PLACE  0 DEPTH 1 BACKS 1 BLEND SHADED  -1 INK ! ;
20 TABLE STAMPED                            \ left, top, width, height; the same in the picture
VARIABLE IN-X   VARIABLE IN-Y            \ which corner
: ON-SIDE  ( n far? -- f ) SWAP 4 * STAMPED + DUP @ SWAP 8 + @ ROT IF F+ ELSE DROP THEN ;
: STAMP    ( -- ) \ STAMPED of the picture in USE
  80 FRESH DUP MESH 4 FOR
    R@ 1- DUP 2 AND IN-Y !  DUP 1 RSHIFT XOR 1 AND IN-X !
    0 IN-X @ ON-SIDE 1 IN-Y @ ON-SIDE 0  4 IN-X @ ON-SIDE 5 IN-Y @ ON-SIDE  0 0 INK @ 8 PICK VERTEX! NIP
  NEXT DROP  18 FRESH QUAD OVER 18 COPIED 6 BATCH ;

\ --- pictures: all of gfx.wad by number, then some files ---
0 CELL: P.IMAGE CELL: P.W CELL: P.H CONSTANT /PIC
100 /PIC * TABLE PICS                    \ P.IMAGE is 0 before LOAD-PICS
GFX 4 + @ CONSTANT #GFX
: IS-PIC   ( a u -- n ) \ its number
  PIC #GFX FOR R@ 1- 20 * GFX 8 + @ + GFX + @ GFX + OVER = IF DROP R> 1- EXIT THEN NEXT DROP S" no such picture" FATAL ;
: TAKE-PIC ( a w h n -- ) \ pixels, FF is a hole
  /PIC * PICS + >R  2DUP R@ P.H ! R@ P.W !  1 30 NEW-IMAGE R@ P.IMAGE !  SEE-THROUGH 0 R> P.IMAGE @ INKED ;
: DRAW-PIC ( x y n -- )
  /PIC * PICS + DUP P.IMAGE @ 0= IF 2DROP DROP EXIT THEN
  DUP P.IMAGE @ USE  DUP P.W @ S>F STAMPED 8 + !  P.H @ S>F STAMPED 0C + !  S>F STAMPED 4 + ! S>F STAMPED !
  0 STAMPED 10 + ! 0 STAMPED 14 + ! 1.0 STAMPED 18 + ! 1.0 STAMPED 1C + !  STAMP ;
S" SBAR" IS-PIC CONSTANT BAR#       S" IBAR" IS-PIC CONSTANT BELT#      S" NUM_0" IS-PIC CONSTANT DIGIT#
S" ANUM_0" IS-PIC CONSTANT RED#     S" NUM_COLON" IS-PIC CONSTANT COLON#  S" NUM_SLASH" IS-PIC CONSTANT SLASH#
S" SB_ARMOR1" IS-PIC CONSTANT ARMOR#  S" SB_SHELLS" IS-PIC CONSTANT SHELLS#  S" SB_NAILS" IS-PIC CONSTANT NAILS#
S" SB_ROCKET" IS-PIC CONSTANT ROCKET# S" SB_CELLS" IS-PIC CONSTANT CELLS#
S" FACE1" IS-PIC CONSTANT FACE#     S" FACE_P1" IS-PIC CONSTANT OUCH#     S" FACE_INVIS" IS-PIC CONSTANT GHOST#
S" FACE_INVUL2" IS-PIC CONSTANT SAFE# S" FACE_INV2" IS-PIC CONSTANT BOTH# S" FACE_QUAD" IS-PIC CONSTANT QUAD#
S" INV_SHOTGUN" IS-PIC CONSTANT GUN#  S" INV2_SHOTGUN" IS-PIC CONSTANT GUN2#
S" INV_LIGHTNG" IS-PIC CONSTANT BOLT#  S" INV2_LIGHTNG" IS-PIC CONSTANT BOLT2#
S" SB_KEY1" IS-PIC CONSTANT KEY1#   S" SB_KEY2" IS-PIC CONSTANT KEY2#     S" SB_INVIS" IS-PIC CONSTANT RING#
S" SB_INVULN" IS-PIC CONSTANT PENTAGRAM#  S" SB_SUIT" IS-PIC CONSTANT SUIT#  S" SB_QUAD" IS-PIC CONSTANT FOURFOLD#
S" SB_SIGIL1" IS-PIC CONSTANT RUNE#
#GFX CONSTANT COMPLETE#   #GFX 1+ CONSTANT INTER#   #GFX 2 + CONSTANT FINALE#   #GFX 3 + CONSTANT PLAQUE#
VARIABLE LETTERS#                        \ the image with 10 x 10 letters of 8 x 8
: TAKE-FILE ( a u n -- ) >R FILE DROP DUP 8 + SWAP DUP @ SWAP 4 + @ R> TAKE-PIC ;
: LOAD-PICS ( -- ) \ once, before the first level
  #GFX FOR R@ 1- 20 * GFX 8 + @ + GFX +  DUP 0C + C@ 42 = IF        \ kind B: a picture
    @ GFX + DUP 8 + SWAP DUP @ SWAP 4 + @ R@ 1- TAKE-PIC ELSE DROP THEN NEXT
  S" gfx/complete.lmp" COMPLETE# TAKE-FILE  S" gfx/inter.lmp" INTER# TAKE-FILE
  S" gfx/finale.lmp" FINALE# TAKE-FILE      S" gfx/qplaque.lmp" PLAQUE# TAKE-FILE
  80 80 1 30 NEW-IMAGE LETTERS# !  SEE-THROUGH @ 0 SEE-THROUGH !        \ here 0 is the hole
  S" CONCHARS" PIC SEE-THROUGH 0 LETTERS# @ INKED  SEE-THROUGH ! ;

\ --- letters and numbers ---
VARIABLE LETTER-SIZE   8 LETTER-SIZE !                 \ of a letter
: ONE      ( x y c -- )
  LETTERS# @ 0= IF 2DROP DROP EXIT THEN  LETTERS# @ USE
  DUP F AND S>F F# 16 F/ STAMPED 10 + !  4 RSHIFT F AND S>F F# 16 F/ STAMPED 14 + !
  F# 0.0625 DUP STAMPED 18 + ! STAMPED 1C + !  LETTER-SIZE @ S>F DUP STAMPED 8 + ! STAMPED 0C + !
  S>F STAMPED 4 + ! S>F STAMPED !  STAMP ;
: WRITE    ( x y a u -- ) FOR COUNT DUP 20 = IF DROP ELSE 3 PICK 3 PICK ROT ONE THEN ROT LETTER-SIZE @ + ROT ROT NEXT 2DROP DROP ;
: WRITE-MID ( y a u -- ) DUP 4 * A0 SWAP - SWAP >R  ROT ROT R> WRITE ;
VARIABLE ROW   VARIABLE STYLE
: BIG      ( n x y digits style -- ) \ no zeros before it; style: DIGIT# or RED#
  STYLE !  SWAP ROW !  1- 18 * +  SWAP 0 MAX F# 999 F>S MIN SWAP        ( n x )
  BEGIN SWAP A U/MOD SWAP 2 PICK ROW @ ROT STYLE @ + DRAW-PIC  SWAP 18 - OVER 0= UNTIL 2DROP ;
: SMALL    ( n x y -- ) \ golden, 3 places
  ROW ! 10 +  BEGIN SWAP A U/MOD SWAP 2 PICK ROW @ ROT 12 + ONE  SWAP 8 - OVER 0= UNTIL 2DROP ;

\ --- the status bar, as sbar.c has it ---
: OWNS?    ( bits -- f ) PLAYER .ITEMS @ F>S AND 0= 0= ;
: RED-IF   ( n limit -- style ) > IF DIGIT# ELSE RED# THEN ;
: HIS-FACE     ( -- n )
  180000 DUP PLAYER .ITEMS @ F>S AND = IF BOTH# EXIT THEN  400000 OWNS? IF QUAD# EXIT THEN
  80000 OWNS? IF GHOST# EXIT THEN  100000 OWNS? IF SAFE# EXIT THEN
  4 PLAYER .HEALTH @ F>S 0 MAX 14 / 4 MIN -  HURT @ 0 F> IF OUCH# ELSE FACE# THEN + ;
: GUNS     ( -- ) \ the one in hand is lit
  6 FOR 1 R@ 1- LSHIFT OWNS? IF
    R@ 1- 18 * C8  PLAYER .WEAPON @ F>S 1 R@ 1- LSHIFT = IF GUN2# ELSE GUN# THEN R@ 1- + DRAW-PIC THEN NEXT
  40 OWNS? IF 90 C8 PLAYER .WEAPON @ F>S 40 = IF BOLT2# ELSE BOLT# THEN DRAW-PIC THEN ;
: AMMOS    ( -- ) 4 FOR PLAYER .SHELLS R@ 1- 4 * + @ F>S  R@ 1- 30 * 6 +  C0 SMALL NEXT ;
: GOODS    ( bits x n -- ) ROT OWNS? IF C8 SWAP DRAW-PIC ELSE 2DROP THEN ;
: STATUS-BAR   ( -- )
  0 C0 BELT# DRAW-PIC  GUNS AMMOS
  20000 C0 KEY1# GOODS  40000 D0 KEY2# GOODS  80000 E0 RING# GOODS
  100000 F0 PENTAGRAM# GOODS  200000 100 SUIT# GOODS  400000 110 FOURFOLD# GOODS
  4 FOR 8000000 R@ LSHIFT  R@ 8 * 118 +  RUNE# R@ 1- + GOODS NEXT
  0 D8 BAR# DRAW-PIC
  PLAYER .ARMOR @ F>S 18 D8 3 3 PICK 19 RED-IF BIG
  3 FOR 1000 R@ LSHIFT OWNS? IF 0 D8 ARMOR# R@ 1- + DRAW-PIC THEN NEXT
  70 D8 HIS-FACE DRAW-PIC  PLAYER .HEALTH @ CEIL 88 D8 3 3 PICK 19 RED-IF BIG
  100 OWNS? IF E0 D8 SHELLS# DRAW-PIC THEN  200 OWNS? IF E0 D8 NAILS# DRAW-PIC THEN
  400 OWNS? IF E0 D8 ROCKET# DRAW-PIC THEN  800 OWNS? IF E0 D8 CELLS# DRAW-PIC THEN
  PLAYER .AMMO @ F>S F8 D8 3 3 PICK A RED-IF BIG ;

\ --- what QuakeC says: 4 lines above for 3 seconds, and one text in the middle ---
\ A line comes in pieces, and 0A ends it
40 4 * TABLE SAID-LINES                       \ for each line: when, how long, the letters
VARIABLE NOTES#                          \ the one being written
: SAID-AT     ( n -- a ) 3 AND 6 LSHIFT SAID-LINES + ;
: NOTE-CHAR ( c -- )
  NOTES# @ SAID-AT  OVER A = IF NIP NOW @ SWAP ! 1 NOTES# +!  0 NOTES# @ SAID-AT 2DUP ! 4 + ! EXIT THEN
  4 + DUP @ DUP 38 = IF 2DROP DROP EXIT THEN  OVER 4 + + ROT SWAP C!  1 SWAP +! ;
100 TABLE MIDDLE-TEXT   VARIABLE MIDDLE-TILL
: ON-SCREEN ( string middle? -- )
  SWAP >Z SWAP IF DUP ZLEN FF MIN MIDDLE-TEXT SWAP 2DUP + 0 SWAP C! COPIED  NOW @ F# 2 F+ MIDDLE-TILL !
  ELSE BEGIN COUNT DUP WHILE NOTE-CHAR REPEAT 2DROP THEN ;
' ON-SCREEN ON-TEXT !
: RECENT?  ( time seconds -- f ) OVER NOW @ SWAP F- F> SWAP NOW @ F> 0= AND ;
: .NOTES   ( -- )
  3 FOR NOTES# @ R@ - SAID-AT DUP @ F# 3 RECENT? OVER @ 0= 0= AND IF
    0 3 R@ - 8 * 2 PICK 8 + 3 PICK 4 + @ WRITE THEN DROP NEXT ;
: .LINES   ( y z n -- ) \ in the middle, only the first n letters
  OVER ZLEN MIN OVER + >R                                  ( y a ; end )
  BEGIN DUP R@ U< WHILE DUP BEGIN DUP R@ U< IF DUP C@ A = 0= ELSE 0 THEN WHILE 1+ REPEAT   ( y a b )
    2 PICK 2 PICK 2 PICK OVER - WRITE-MID  NIP 1+ SWAP 8 + SWAP REPEAT R> DROP 2DROP ;
: .MIDDLE  ( -- ) NOW @ MIDDLE-TILL @ F< MIDDLE-TILL @ NOW @ F# 3 F+ F< AND IF 48 MIDDLE-TEXT 100 .LINES THEN ;

\ --- the end of a level, or of the episode with its text, 14 letters a second ---
: .PAIR    ( found all y -- ) >R  SWAP A0 R@ 3 DIGIT# BIG  E8 R@ SLASH# DRAW-PIC  F0 R> 3 DIGIT# BIG ;
: ENDING   ( -- )
  OVER? @ 2 = IF 10 10 FINALE# DRAW-PIC  48 END-TEXT @ >Z NOW @ ENDED-AT @ F- F# 20 F* F>S .LINES EXIT THEN
  40 18 COMPLETE# DRAW-PIC  0 38 INTER# DRAW-PIC
  ENDED-AT @ F>S 3C U/MOD A0 40 3 DIGIT# BIG  EA 40 COLON# DRAW-PIC              ( seconds )
  A U/MOD DIGIT# + F6 40 ROT DRAW-PIC  DIGIT# + 10A 40 ROT DRAW-PIC
  FOUND @ F>S SECRETS @ F>S 68 .PAIR  KILLED @ F>S MONSTERS @ F>S 90 .PAIR ;
: HUD      ( -- ) FLAT  OVER? @ IF ENDING ELSE STATUS-BAR .NOTES .MIDDLE THEN ;

