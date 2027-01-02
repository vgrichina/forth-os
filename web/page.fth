\ page.fth: the browser on the phone's screen, for fingers; see phone/browser.fth. Last of the files in its house.
HEX  NATIVE-OFF
\ --- fingers: a tap is one that went up where it came down; one that moves takes the page along ---
VARIABLE TOUCHED   0 TOUCHED !     \ 0 nobody, 1 came down on the page, 2 has moved it, 3 is for the keyboard
VARIABLE LAST-Y    VARIABLE ROLL   \ where it was; lines to scroll
: FINGER-Y  ( -- y ) 437 FINGERS 1+ W@ - ;
: LOOK-PAGE ( -- ok? ) \ in place of LOOK-TAP, see nctap.fth
  LOOK DUP 0= IF EXIT THEN
  FINGERS C@ 3 AND 0= IF TOUCHED @ 1 = IF TAP-KEY @ LATER ! THEN  0 TOUCHED ! EXIT THEN
  TOUCHED @ 0= IF
    FINGER-CELL DUP EDGE @ < IF 7D0 EDGE @ - + TAP-CELL !  FINGER-Y LAST-Y !  1 ELSE DROP 3 THEN TOUCHED ! THEN
  TOUCHED @ 3 = IF EXIT THEN
  FINGER-Y LAST-Y @ -  DUP ABS 2B / SWAP 0< IF NEGATE THEN
  ?DUP IF DUP 2B * LAST-Y +!  NEGATE ROLL +!  2 TOUCHED ! THEN
  0 FINGERS C!  EDGE @ 7D0 = IF 0 FINGERS 8 + C! THEN ;            \ hidden from the keyboard
CREATE AROUND 0 , -1 , 1 , -2 , 2 , -50 , 50 , -51 , -4F , 4F , 51 , -3 , 3 ,    \ a finger is wider than a letter
: LINK-AT   ( pos -- i | -1 )
  #LINKS @ FOR DUP R@ 1- A-LINK DUP @ SWAP 4 + @ WITHIN IF DROP R> 1- EXIT THEN NEXT DROP -1 ;
: LINK-NEAR ( pos -- i | -1 )
  D FOR DUP D R@ - 4 * AROUND + @ + LINK-AT DUP 0< IF DROP ELSE NIP R> DROP EXIT THEN NEXT DROP -1 ;

\ --- the bottom line: buttons of 10 letters, then how far we are ---
: BUTTON.   ( a u pos -- ) POS ! 1F ATTR ! TYPE ;
: BUTTONS.  ( -- ) \ and above them all of what went wrong
  NOTE# @ IF 4F ATTR !  730 WIDE BLANKS  731 POS !  4E ROOM-LEFT !  PUT-NOTE THEN  30 ATTR ! 7AA 20 BLANKS
  S"   Back   " 7AC BUTTON.  S"  Address " 7B6 BUTTON.  S"   Close  " 7C0 BUTTON.  7D0 POS ! ;
CREATE BUTTON-KEYS 8 C, 67 C, 1B C, 20 C, ALIGN                  \ a page on, if the number is tapped
: TAP-PAGE  ( -- c ) \ the key it stands for
  TAP-CELL @ DUP 780 < IF
    TOP-LINE @ WIDE * + LINK-NEAR DUP 0< IF DROP 0 ELSE THE-LINK ! DRAW-PAGE D THEN EXIT THEN
  780 - 2C - DUP 0< IF DROP 0 EXIT THEN  A / BUTTON-KEYS + C@ ;
: ASK-THERE ( -- ) \ as ASK-ADDRESS, but the network is answered meanwhile
  0 NOTE# !  EDGES EDGE !  BOTTOM S" Address: " PUTS
  SITE-IN ?DUP IF WAITING SITE SWAP OPEN-TYPED DROP THEN  7D0 EDGE ! ;
: NEXT-KEY  ( -- c | 0 )
  BEGIN TCP-DO  ROLL @ ?DUP IF 0 ROLL ! SCROLL-BY 0 EXIT THEN  INKEY ?DUP UNTIL
  DUP 1B = IF DROP ESCAPED-KEY THEN ;
: BY-FINGER ( c -- leave? ) DUP BB = IF DROP TAP-PAGE THEN  DUP 67 = IF DROP ASK-THERE 0 ELSE BY-KEY THEN ;
: PAGES     ( -- ) BEGIN DRAW-PAGE BUTTONS. NEXT-KEY BY-FINGER UNTIL ;

\ --- the network, the date, whom to trust ---
S" /web/roots.bin" PARENT LOOKUP FETCH  DUP CONSTANT ROOTS#  CREATE ROOTS ROOTS# ALLOT  ROOTS SWAP MOVE
ROOTS ROOTS# ROOTS!
: TODAY     ( -- ) \ for the certificates
  NOW ?DUP IF 15180 U/MOD SWAP >R YMD  R@ E10 / R> E10 MOD 3C / DATE! THEN ;
'GET @ CONSTANT PAGE-GET
: OFF-TLS   ( -- ) \ http.fth stays when this house is gone, so nothing there may know of it then
  #TCP FOR R@ 1- USE-LINK  LINK 4 + @ IF HANG-UP 0 LINK 4 + ! THEN NEXT  ITS-WIRE  TLS-CLOSE  0 TLS ! ;
: WITH-TLS  ( xt -- ) \ inside another one it only runs xt: that one closes
  TLS @ IF EXECUTE EXIT THEN  SECURE TLS !  CATCH  OFF-TLS  THROW ;
: PROOFS    ( -- ) \ what certificates need and the browser gets when it opens. Without them tls.fth says why not
  'RANDOM @ 0= IF RNG-ON DROP THEN  TIME-FROM 0= OUR-IP @ AND IF NET-TIME DROP THEN ;
: BY-ITSELF ( xt -- ) \ for a word that may be used at the prompt, without the browser
  TLS @ 0= IF PROOFS THEN  WITH-TLS ;
: DATED-GET ( url u -- a u ) TODAY PAGE-GET EXECUTE ;
: PHONE-GET ( url u -- a u )
  'GET-CACHE @ IF OUR-IP @ 0= IF PAGE-GET EXECUTE EXIT THEN THEN
  OUR-IP @ 0= IF S" no network: wifi.fth joins one" CANNOT THEN
  ONLINE? IF ['] DATED-GET BY-ITSELF ELSE S" the network is gone" CANNOT THEN ;
' PHONE-GET 'GET !
: SESSION   ( -- )
  RNG-ON 0= IF ." No random numbers: pages over https will not open." CR THEN
  ONLINE? 0= IF CHOOSE THEN  OUR-IP @ 0= IF EXIT THEN
  TIME-FROM 0= IF NET-TIME DROP THEN
  7D0 EDGE !  WEB-AT WEB> !  NO-PAGE THE-PAGE !                   \ games were there
  S" /web/start.htm" ADDRESS OPEN-URL DROP
  LOOKING @ >R  ['] LOOK-PAGE LOOKING !  ['] PAGES CATCH  R> LOOKING !  PAGE THROW ;
: TEXT-PAGES ( -- ) ['] SESSION WITH-TLS ;
0 TLS !
: BROWSER-PAGE ( -- ) ['] TEXT-PAGES ON-GLASS ;
