\ main.fth: the clock, the panel, fingers and keys. Only for the phone.
HEX
\ What is still missing does nothing
: STUB     ( xt "name" -- ) \ if the sources before this do not have the name
  >IN @ PARSE-NAME FIND CODE-SPACE U< IF >IN ! HEADER , COMPILE EXIT ELSE 2DROP THEN ;
: NO-WORD  ;
: NO-DRAW  0 0 S" TITLEPIC" LUMP# LUMP DROP PATCH ;
' NO-WORD STUB GAME-INIT  ' NO-WORD STUB TIC  ' NO-DRAW STUB DRAW  ' DROP STUB MENU-KEY
' DROP STUB WEAPON-KEY   : FIRST 0 ;  ' FIRST STUB PALETTE#

\ --- the picture without the GPU: the middle 320 columns, 4 wide and 3 high ---
\ A column of it is 4 or 5 rows of the panel, 25/6 on average, from the bottom up, each
\ 3000 bytes: 1333 x 1000 pixels
: >ROW     ( column -- row ) 19 * 6 / 125 + ;
CREATE STRIP   C00 ALLOT                 \ one such row
CREATE BEFORE  FA00 ALLOT                \ what the panel has, 320 bytes a row
CREATE COLORS  1000 ALLOT                \ 16 bytes each: blue, green, red and so on
\ ( pixel old colors strip -- changed? ) a column from its last pixel up; keeps it in old
\ ldp w2,w1,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x1; add x2,x20,x2;
\ add x3,x20,x22; mov w4,#200; mov w22,#0; 1: ldrb w5,[x0]; ldrb w6,[x1];
\ eor w6,w6,w5; orr w22,w22,w6; strb w5,[x1]; add x5,x2,x5,lsl #4; ldp x6,x7,[x5];
\ stp x6,x7,[x3]; add x3,x3,#15; sub x0,x0,#448; sub x1,x1,#320; subs w4,w4,#1; b.ne 1b
CODE STRIP!
  28C106E2 B84046E0 8B000280 8B010281 8B020282 8B160283 52801904 52800016
  39400005 39400026 4A0500C6 2A0602D6 39000025 8B051045 A9401CA6 A9001C66
  91003C63 D1070000 D1050021 71000484 54FFFE81 ;
\ ( strip to stride n -- ) to n rows. Nothing caches the panel's memory, so it gets long
\ writes and no reads
\ mov w2,w22; ldr w22,[x23],#4; ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; 1: mov w3,#75;
\ mov x4,x0; mov x5,x1; 2: ldp x6,x7,[x4]; ldp x8,x9,[x4,#16]; ldr x10,[x4,#32];
\ add x4,x4,#40; stp x6,x7,[x5]; stp x8,x9,[x5,#16]; str x10,[x5,#32]; add x5,x5,#40;
\ subs w3,w3,#1; b.ne 2b; add x1,x1,x22; subs w2,w2,#1; b.ne 1b; ldr w22,[x23],#4
CODE BURST
  2A1603E2 B84046F6 28C102E1 8B000280 8B010281 52800963 AA0003E4 AA0103E5 A9401C86
  A9412488 F940108A 9100A084 A9001CA6 A90124A8 F90010AA 9100A0A5 71000463
  54FFFEE1 8B160021 71000442 54FFFE21 B84046F6 ;
\ ( a n -- ) clear n bytes, a multiple of 64
\ ldr w0,[x23],#4; add x0,x20,x0; 1: stp xzr,xzr,[x0]; stp xzr,xzr,[x0,#16];
\ stp xzr,xzr,[x0,#32]; stp xzr,xzr,[x0,#48]; add x0,x0,#64; subs w22,w22,#64;
\ b.hi 1b; ldr w22,[x23],#4
CODE BLACK
  B84046E0 8B000280 A9007C1F A9017C1F A9027C1F A9037C1F 91010000 710102D6
  54FFFF48 B84046F6 ;

VARIABLE COLORS#                         \ the palette in COLORS, or -1: draw all again
VARIABLE BGR
: COLORS!  ( n -- )
  300 * S" PLAYPAL" LUMP# LUMP DROP +  COLORS
  100 FOR
    OVER DUP C@ 10 LSHIFT OVER 1+ C@ 8 LSHIFT OR SWAP 2 + C@ OR BGR !
    BGR @ DUP 18 LSHIFT OR OVER !  BGR @ DUP 8 RSHIFT SWAP 10 LSHIFT OR OVER 4 + !
    BGR @ DUP 10 RSHIFT SWAP 8 LSHIFT OR OVER 8 + !  BGR @ OVER C + !
    10 + SWAP 3 + SWAP
  NEXT 2DROP ;
VARIABLE ALL                             \ 1: every column has to be drawn
VARIABLE CHANGED
: BLIT     ( -- )
  PALETTE# DUP COLORS# @ = IF DROP 0 ELSE DUP COLORS# ! COLORS! 1 THEN ALL !  0 CHANGED !
  140 FOR
    R@ 1- MARGIN + C7 >SCREEN  F8BF R@ + BEFORE +  COLORS STRIP STRIP!  ALL @ OR IF
      STRIP  R@ 1- >ROW DUP PANEL-ROW 78 + SWAP  R@ >ROW SWAP -  ROW-BYTES SWAP BURST  1 CHANGED ! THEN
  NEXT CHANGED @ IF SEND THEN ;

\ --- what is being done: 0 forward 1 back 2 left 3 right 4 5 sideways 6 fire 7 use ---
\ A terminal tells of keys that go down, not up, so each acts for a while
CREATE ACTS 20 ALLOT                     \ until when, or 0
: LASTING  ( ms -- time ) MILLIS TICKS + 1 OR ;
: ACT!     ( act -- ) A0 LASTING SWAP 4 * ACTS + ! ;
: ACT?     ( act -- f )
  4 * ACTS + DUP @ DUP 0= IF NIP EXIT THEN  TICKS - 0< IF 0 SWAP ! 0 ELSE DROP -1 THEN ;
: NEXT-WEAPON \ the next one the player has
  PLAYER P.PENDING @ DUP 8 > IF DROP PLAYER P.READY @ THEN
  7 FOR 1+ DUP 6 > IF DROP 0 THEN
    DUP 4 * PLAYER P.OWNED + @ IF 1+ WEAPON-KEY R> DROP EXIT THEN NEXT DROP ;

\ --- how fast it is ---
VARIABLE FRAMES   VARIABLE SINCE         \ pictures, and since when
VARIABLE THINKING VARIABLE DRAWING VARIABLE BLITTING   \ ticks spent
: TIMED    ( xt variable -- ) TICKS >R SWAP EXECUTE TICKS R> - SWAP +! ;
: .TENTHS  ( n -- ) A U/MOD 0 U.R ." ." 0 U.R SPACE ;
: .MS      ( variable -- ) DUP @ FRAMES @ 1 MAX U/MOD NIP HZ 2710 / U/MOD NIP .TENTHS 0 SWAP ! ;
: .FPS     \ since the last time
  CR DECIMAL FRAMES @ 2710 *  TICKS SINCE @ - HZ 3E8 / U/MOD NIP 1 MAX U/MOD NIP .TENTHS
  ." frames a second; ms each: think " THINKING .MS ." draw " DRAWING .MS ." show " BLITTING .MS
  HEX 0 FRAMES !  TICKS SINCE ! ;

\ --- keys over USB. Arrows come as Esc [ A to D, or Esc O A ---
VARIABLE ESCAPE                          \ 1 after Esc, 2 after Esc [
VARIABLE ESC-TIME
CREATE ARROWS RAW 0 C8 1 D0 3 CD 2 CB ;  \ act and MENU-KEY for A to D
CREATE KEY-ACTS RAW 77 0 73 1 61 4 64 5 2C 4 2E 5 66 6 2F 6 20 7 65 7 0 ; \ w s a d , . f / space e
: ARROW    ( c -- ) 41 - DUP 4 U< IF 2* ARROWS + COUNT ACT! C@ MENU-KEY ELSE DROP THEN ;
: LETTER   ( c -- )
  DUP 69 = IF DROP .FPS EXIT THEN        \ i for information
  DUP 9 = IF DROP NEXT-WEAPON EXIT THEN
  DUP 31 38 WITHIN IF 30 - WEAPON-KEY EXIT THEN
  DUP UPC MENU-KEY
  KEY-ACTS BEGIN DUP C@ WHILE 2DUP C@ = IF 1+ C@ ACT! DROP EXIT THEN 2 + REPEAT 2DROP ;
: CHAR     ( c -- )
  ESCAPE @ 2 = IF 0 ESCAPE ! ARROW EXIT THEN
  ESCAPE @ IF DUP 5B = OVER 4F = OR IF DROP 2 ESCAPE ! EXIT THEN  0 ESCAPE !  1B MENU-KEY THEN
  DUP 1B = IF DROP 1 ESCAPE !  1E LASTING ESC-TIME ! ELSE LETTER THEN ;
: CHARS    \ all that came
  BEGIN EVENT DUP WHILE DUP 100 AND IF FF AND CHAR ELSE DROP THEN REPEAT DROP
  ESCAPE @ IF ESC-TIME @ TICKS - 0< IF 0 ESCAPE !  1B MENU-KEY THEN THEN ;

\ --- fingers. On the left a stick, wherever the finger goes down; on the right ---
\ margin Menu, Weapon, Use and Fire, and the rest of the right half fires too
CREATE ROLES 0 , 0 ,                     \ per finger: 0 up, 1 stick, 2 .. 5 as above
VARIABLE X0   VARIABLE Y0                \ where the stick's finger went down
VARIABLE STICKX   VARIABLE STICKY        \ pixels from there, right and up
VARIABLE TILT                            \ the stick is an arrow key for the menu: which one
VARIABLE FIRING   VARIABLE USING
: FX       ( finger -- x ) 3 + W@ ;      \ as the phone is held
: FY       ( finger -- y ) 1+ W@ ;       \ from the bottom
: ROLE     ( finger -- role )
  DUP FX 3C0 < IF DROP 1 EXIT THEN
  DUP FX 6A4 < IF DROP 5 EXIT THEN
  437 SWAP FY - 10E / 2 + 2 MAX 5 MIN ;
: DOWN     ( finger role -- ) \ it starts
  1 STAY !
  DUP 1 = IF DROP DUP FX X0 ! FY Y0 ! EXIT THEN  NIP
  DUP 2 = IF 1B MENU-KEY THEN  DUP 3 = IF NEXT-WEAPON THEN  5 = IF D MENU-KEY THEN ;
: TILTED   ( -- key ) \ or 0
  STICKY @ ABS STICKX @ ABS MAX 50 < IF 0 EXIT THEN
  STICKY @ ABS STICKX @ ABS > IF STICKY @ 0< IF D0 ELSE C8 THEN
  ELSE STICKX @ 0< IF CB ELSE CD THEN THEN ;
: FINGER   ( n -- )
  DUP 8 * FINGERS + SWAP 4 * ROLES +     ( finger role-address )
  OVER C@ 3 AND 0= IF 0 SWAP ! DROP EXIT THEN
  DUP @ 0= IF OVER ROLE OVER !  2DUP @ DOWN THEN
  @ DUP 1 = IF OVER FX X0 @ - STICKX !  OVER FY Y0 @ - STICKY ! THEN
  DUP 4 = IF 1 USING ! THEN  5 = IF 1 FIRING ! THEN  DROP ;
: TOUCH    \ takes 3 ms
  LOOKING @ EXECUTE 0= IF EXIT THEN
  0 STICKX ! 0 STICKY ! 0 FIRING ! 0 USING !  0 FINGER 1 FINGER
  TILTED DUP TILT @ = IF DROP ELSE DUP TILT ! ?DUP IF MENU-KEY THEN THEN ;

\ --- all that for the next tic ---
: BEYOND   ( n -- n' ) DUP ABS 10 - 0 MAX SWAP 0< IF NEGATE THEN ;  \ a small move is none
: LIMIT    ( n max -- n ) >R R@ MIN R> NEGATE MAX ;
: PUSHED   ( act act' -- 1 | 0 | -1 ) ACT? SWAP ACT? - ;
: COMMAND!
  0 1 PUSHED 32 *  STICKY @ BEYOND 32 * A0 S/ +  32 LIMIT CMD C.FORWARD !
  5 4 PUSHED 28 * CMD C.SIDE !
  STICKX @ BEYOND DUP ABS * A0 S/ 5 *  3 2 PUSHED 380 * +  500 LIMIT NEGATE CMD C.TURN !
  6 ACT? FIRING @ OR 1 AND  7 ACT? USING @ OR IF 2 OR THEN CMD C.BUTTONS ! ;

\ --- the clock ---
VARIABLE NEXT-TIC                        \ when it is due
VARIABLE TICS                            \ done at once, for a slow picture
: TIC-TICKS HZ 23 / ;
: THINK    ( -- ) \ the tics that are due; what is more than 4 late is forgotten
  0 TICS !  BEGIN NEXT-TIC @ TICKS - 0<  TICS @ 4 < AND WHILE
    TIC-TICKS NEXT-TIC +!  1 TICS +!  COMMAND!  TIC
  REPEAT  TICS @ 4 = IF TICKS NEXT-TIC ! THEN ;
: GAME-LOOP
  BEGIN
    CHARS TOUCH
    BEGIN NEXT-TIC @ TICKS - 0< 0= WHILE CHARS REPEAT
    ['] THINK THINKING TIMED  ['] DRAW DRAWING TIMED
    BEGIN SENDING? WHILE POLL REPEAT
    ['] BLIT BLITTING TIMED  MORE-SOUND  1 FRAMES +!
  QUITTING @ UNTIL ;
: PLAY     \ until Quit or Ctrl-C
  0 QUITTING !  1 BUSY !  TAPS @ >R 0 TAPS !
  BEGIN SENDING? WHILE REPEAT  FB @ 5EEC00 BLACK  -1 COLORS# !
  S" Menu" 13A SAY-AT  S" Weapon" 31A SAY-AT  S" Use" 4FA SAY-AT  S" Fire" 6DA SAY-AT
  TICKS DUP NEXT-TIC ! SINCE !  0 FRAMES !
  ['] GAME-LOOP CATCH  QUIET
  R> TAPS !  ALL-CHANGED 0 BUSY !  THROW ;
RENDER-INIT GAME-INIT SOUND-INIT
