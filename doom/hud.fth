\ hud.fth: numbers, text and the status bar, from st_stuff.c and hu_stuff.c. Pictures that
\ belong together are neighbors in the WAD, so the first one's lump number is enough.
HEX

: PIC       ( x y lump# -- ) LUMP DROP PATCH ;
: WIDE      ( lump# -- n ) LUMP DROP W@ ;
: CENTERED  ( y lump# -- ) 140 OVER WIDE - 2 S/ ROT ROT PIC ;

\ --- numbers end at x ---
VARIABLE ZERO                            \ lump of the digit 0
: FIGURE    ( x y n -- x' y n' ) \ the last one
  ROT ZERO @ WIDE - ROT ROT  A U/MOD >R  ZERO @ + >R 2DUP R> PIC  R> ;
: FIGURES   ( x y n lump-of-0 -- ) ZERO !  BEGIN FIGURE DUP 0= UNTIL 2DROP DROP ;

\ --- text ---
LUMP: STCFN033 FONT
: GLYPH     ( c -- lump# | 0 ) UPC 21 - DUP 3F U< IF FONT + ELSE DROP 0 THEN ;
: LETTER    ( x y c -- x' ) GLYPH ?DUP IF >R OVER SWAP R@ PIC R> WIDE + ELSE DROP 4 + THEN ;
: TEXT      ( x y a u -- )
  BEGIN DUP WHILE OVER C@ >R 1- SWAP 1+ SWAP 2SWAP                      ( a u x y ; c )
    DUP ROT ROT R> LETTER SWAP 2SWAP REPEAT 2DROP 2DROP ;
: TEXT-WIDTH ( a u -- n ) 0 SWAP FOR OVER R@ 1- + C@ GLYPH ?DUP IF WIDE ELSE 4 THEN + NEXT NIP ;
: CENTER-TEXT ( y a u -- ) ROT >R  140 ROT ROT 2DUP >R >R TEXT-WIDTH - 2 S/  R> R> R> ROT ROT TEXT ;

\ --- the face. Eight of them for each of five levels of pain, as they come in the WAD:
\ looking right, ahead, left; turned left, right; ouch, grin, rage ---
LUMP: STFST01 FACES
VARIABLE FACE  FACES FACE !              \ which is shown
VARIABLE FACE-TICS                       \ for how long
VARIABLE PRIORITY                        \ only something more important changes it before
VARIABLE OLD-HEALTH  VARIABLE OLD-ARMS  VARIABLE RAGE
: PAIN      ( -- n ) 64 PLAYER P.HEALTH @ 64 MIN - 5 * 65 S/ 8 * ;
: FACE!     ( n tics priority -- ) PRIORITY ! FACE-TICS ! PAIN + FACES + FACE ! ;
: ARMORY    ( -- n ) 0 9 FOR 2* R@ 1- OWNED IF 1+ THEN NEXT ;           \ a bit for each weapon
: OUCH?     ( -- f ) PLAYER P.HEALTH @ OLD-HEALTH @ - 14 > ;            \ a famous bug: it asks for a gain
: TO-ATTACKER ( -- n ) \ the face that looks there
  MAN PLAYER P.ATTACKER @ ANGLE-TO MAN M.ANGLE @ -
  DUP 1FFFFFFF + 3FFFFFFF U< IF DROP 7 ELSE 0< IF 4 ELSE 3 THEN THEN ;
: ATTACKED? ( -- f ) PLAYER P.ATTACKER @ DUP IF MAN = 0= THEN  PLAYER P.DAMAGE @ 0= 0= AND ;
: FACE-TIC  ( -- )
  PLAYER P.HEALTH @ 0= IF 9 1 9 FACE! THEN                              \ dead
  PRIORITY @ 9 < PLAYER P.BONUS @ AND IF
    ARMORY DUP OLD-ARMS @ = IF DROP ELSE OLD-ARMS ! 6 46 8 FACE! THEN THEN
  PRIORITY @ 8 < IF ATTACKED? IF OUCH? IF 5 ELSE TO-ATTACKER THEN 23 7 FACE! THEN THEN
  PRIORITY @ 7 < PLAYER P.DAMAGE @ AND IF OUCH? IF 5 23 7 ELSE 7 23 6 THEN FACE! THEN
  PRIORITY @ 6 < IF PLAYER P.ATTACKDOWN @ IF
      -1 RAGE +!  RAGE @ 0= IF 7 1 5 FACE! 1 RAGE ! THEN                \ shoots for two seconds
    ELSE 47 RAGE ! THEN THEN
  FACE-TICS @ 0= IF FUN# ROLL 3 MOD 11 0 FACE! THEN
  -1 FACE-TICS +!  PLAYER P.HEALTH @ OLD-HEALTH ! ;

\ --- the bar ---
: PAVE      ( flat row -- ) \ the screen from there down. COPY goes up byte by byte, so it repeats 40
  BEGIN DUP SCREENH < WHILE
    2DUP 3F AND 40 * SWAP >FLAT +  OVER SCREENW * SCREEN# +  DUP >R 40 COPY
    R> DUP 40 + SCREENW 40 - COPY  1+ REPEAT 2DROP ;
S" FLOOR7_2" FLAT# CONSTANT AROUND       \ what the original has around a small view
LUMP: STBAR BAR      LUMP: STARMS ARMS-PIC  LUMP: STTPRCNT PERCENT   LUMP: STKEYS0 KEY-PICS
LUMP: STTNUM0 TALL-0 LUMP: STYSNUM0 SHORT-0 LUMP: STGNUM0 GRAY-0
CREATE AMMO-Y AD C, B3 C, BF C, B9 C,    \ bullets, shells, cells, rockets
: PERCENTAGE ( x n -- ) OVER AB PERCENT PIC  AB SWAP TALL-0 FIGURES ;
: STATUS-BAR ( -- )
  MARGIN IF AROUND A8 PAVE THEN
  0 A8 BAR PIC  68 A8 ARMS-PIC PIC  8F A8 FACE @ PIC
  WEAPON W.AMMO @ DUP 0< IF DROP ELSE 2C AB ROT HAVE TALL-0 FIGURES THEN
  5A PLAYER P.HEALTH @ PERCENTAGE  DD PLAYER P.ARMOR @ PERCENTAGE
  6 FOR R@ 1- 3 U/MOD SWAP C * 6F + SWAP A * AC +                       \ weapons 2..7
    R@ 1+ R@ OWNED IF SHORT-0 ELSE GRAY-0 THEN + PIC NEXT
  4 FOR AMMO-Y R@ 1- + C@
    120 OVER PLAYER P.AMMO R@ 1- TH @ SHORT-0 FIGURES
    13A SWAP PLAYER P.MAXAMMO R@ 1- TH @ SHORT-0 FIGURES NEXT
  3 FOR PLAYER P.CARDS R@ 2 + TH @ IF R@ 2 + ELSE PLAYER P.CARDS R@ 1- TH @ IF R@ 1- ELSE -1 THEN THEN
    DUP 0< IF DROP ELSE EF R@ 1- A * AB + ROT KEY-PICS + PIC THEN NEXT ;

\ --- the message at the top, for four seconds ---
VARIABLE MESSAGE-TICS
: MESSAGE-TIC ( -- )
  MESSAGE-TICS @ 1- 0 MAX  PLAYER P.MESSAGE @ IF DROP 8C 0 PLAYER P.MESSAGE ! THEN  MESSAGE-TICS ! ;
: .MESSAGE  ( -- ) MESSAGE-TICS @ IF 0 0 MESSAGE COUNT TEXT THEN ;
: PALETTE   ( -- n ) \ red when hurt, yellow when something is picked up, green in the suit
  PLAYER P.DAMAGE @ ?DUP IF 7 + 3 >> 7 MIN 1+ EXIT THEN
  PLAYER P.BONUS @ ?DUP IF 7 + 3 >> 3 MIN 9 + EXIT THEN
  PLAYER P.POWERS 3 TH @ DUP 80 > SWAP 8 AND OR IF D ELSE 0 THEN ;
