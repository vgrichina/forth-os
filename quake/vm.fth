\ vm.fth: runs QuakeC, the language of Quake's rules: progs.dat has its code as statements of
\ 3 addresses. An entity, a thing in the level, is here the number that QuakeC has for it:
\ how many bytes it is behind the first one, 0, which is the level itself. A string is how
\ far it is behind STRINGS, a function a number from 0 on, a truth 1.0 or 0.
HEX
\ --- the file: 0 version, 1 crc, then where and how many: 8 statements, names of globals,
\ names of fields, functions, strings, globals; then the cells of an entity ---
S" progs.dat" FILE DROP CONSTANT PROGS
: VERSION?   PROGS 4 + @ 1727 = 0= IF S" not the progs.dat I know" FATAL THEN ;  VERSION?
: SECTION  ( n "name" -- ) 4 * PROGS + @ PROGS + CONSTANT ;
2 SECTION STATEMENTS   6 SECTION FIELD-NAMES   8 SECTION FUNCTIONS   0A SECTION STRINGS
0C SECTION FIRST-GLOBALS
PROGS 34 + @ 4 * CONSTANT /GLOBALS
/GLOBALS TABLE G                         \ the globals

\ --- globals that both sides know: 4 result, 10 8 parameters of 3 cells ---
G 4 + CONSTANT OUTCOME
: PARAM    ( n -- a ) 0C * G + 10 + ;
: P@       ( n -- x ) PARAM @ ;
: RETURNS  ( x -- ) OUTCOME ! ;
: GLOBALS:  ( a n "name" -- a' ) OVER CONSTANT 4 * + ;
: GLOBAL:   ( a "name" -- a' ) 1 GLOBALS: ;
G 70 + GLOBAL: ME GLOBAL: OTHER GLOBAL: THE-WORLD  GLOBAL: QC-TIME GLOBAL: FRAME-TIME GLOBAL: RETOUCH
  GLOBAL: MAP-NAME GLOBAL: DEATHMATCH GLOBAL: COOP GLOBAL: TEAMPLAY GLOBAL: SERVER-FLAGS
  GLOBAL: SECRETS GLOBAL: MONSTERS GLOBAL: FOUND GLOBAL: KILLED  10 GLOBALS: PARMS
  3 GLOBALS: QC-AHEAD 3 GLOBALS: QC-ALOFT 3 GLOBALS: QC-ASIDE
  GLOBAL: T-ALL-SOLID GLOBAL: T-START-SOLID GLOBAL: T-PART 3 GLOBALS: T-END 3 GLOBALS: T-NORMAL GLOBAL: T-DIST
  GLOBAL: T-HIT GLOBAL: T-IN-OPEN GLOBAL: T-IN-WATER  GLOBAL: MESSAGE-TO
  GLOBAL: F-MAIN GLOBAL: F-START-FRAME GLOBAL: F-BEFORE GLOBAL: F-AFTER GLOBAL: F-KILL GLOBAL: F-CONNECT
  GLOBAL: F-PUT-IN GLOBAL: F-DISCONNECT GLOBAL: F-NEW-PARMS GLOBAL: F-KEEP-PARMS DROP

\ --- entities: QuakeC's cells, then mine ---
258 CONSTANT MANY-ENTS
PROGS 38 + @ 4 * 18 + CONSTANT /ENT
/ENT MANY-ENTS * TABLE ENTS0
ENTS0 CELL: .MODELINDEX  3 CELLS: .ABSMIN 3 CELLS: .ABSMAX  CELL: .LTIME CELL: .MOVETYPE CELL: .SOLID
  3 CELLS: .ORIGIN 3 CELLS: .OLDORIGIN 3 CELLS: .VELOCITY 3 CELLS: .ANGLES 3 CELLS: .AVELOCITY 3 CELLS: .PUNCH
  CELL: .CLASSNAME CELL: .MODEL CELL: .FRAME CELL: .SKIN CELL: .EFFECTS
  3 CELLS: .MINS 3 CELLS: .MAXS 3 CELLS: .SIZE  CELL: .TOUCH CELL: .USE CELL: .THINK CELL: .BLOCKED
  CELL: .NEXTTHINK CELL: .GROUND CELL: .HEALTH CELL: .FRAGS CELL: .WEAPON CELL: .WEAPONMODEL CELL: .WEAPONFRAME
  CELL: .AMMO CELL: .SHELLS CELL: .NAILS CELL: .ROCKETS CELL: .CELLS CELL: .ITEMS CELL: .TAKEDAMAGE
  CELL: .CHAIN CELL: .DEADFLAG 3 CELLS: .VIEW CELL: .BUTTON0 CELL: .BUTTON1 CELL: .BUTTON2 CELL: .IMPULSE
  CELL: .FIXANGLE 3 CELLS: .V-ANGLE CELL: .IDEALPITCH CELL: .NETNAME CELL: .ENEMY CELL: .FLAGS
  CELL: .COLORMAP CELL: .TEAM CELL: .MAX-HEALTH CELL: .TELEPORT-TIME CELL: .ARMORTYPE CELL: .ARMOR
  CELL: .WATERLEVEL CELL: .WATERTYPE CELL: .IDEAL-YAW CELL: .YAW-SPEED CELL: .AIMENT CELL: .GOAL
  CELL: .SPAWNFLAGS CELL: .TARGET CELL: .TARGETNAME CELL: .DMG-TAKE CELL: .DMG-SAVE CELL: .INFLICTOR
  CELL: .OWNER 3 CELLS: .MOVEDIR CELL: .MESSAGE CELL: .SOUNDS 4 CELLS: .NOISES DROP
ENTS0 /ENT + 18 - CELL: .FREE CELL: .FREED   \ no such entity now; since when
  3 CELLS: .WAS-AT CELL: .SHOWN DROP     \ where its smoke ends; in the last picture?
VARIABLE ENTS                            \ behind the last one
/ENT CONSTANT PLAYER                     \ number 1
: HAS?    ( ent mask -- f ) SWAP .FLAGS @ F>S AND ;
: +FLAG    ( ent mask -- ) SWAP .FLAGS DUP @ F>S ROT OR S>F SWAP ! ;
: -FLAG    ( ent mask -- ) SWAP .FLAGS DUP @ F>S ROT -1 XOR AND S>F SWAP ! ;
1 CONSTANT FLIES     2 CONSTANT SWIMS    20 CONSTANT MONSTER   80 CONSTANT UNSEEN
100 CONSTANT AN-ITEM   200 CONSTANT ON-GROUND   400 CONSTANT HALF-GROUND   800 CONSTANT WATER-JUMPS
: CLEAR-ENT ( ent -- ) ENTS0 + /ENT 0 FILL ;
: FREE-ENT ( ent -- )
  DUP CLEAR-ENT  F# -1 OVER .NEXTTHINK !  NOW @ OVER .FREED !  1 SWAP .FREE ! ;
: NEW-ENT  ( -- ent ) \ one free for half a second, or since the level began
  PLAYER /ENT + BEGIN DUP ENTS @ U< WHILE
    DUP .FREE @ OVER .FREED @ DUP F# 2 F<  NOW @ ROT F- F# 0.5 F> OR AND IF DUP CLEAR-ENT EXIT THEN
    /ENT + REPEAT
  DUP /ENT + DUP ENTS !  MANY-ENTS /ENT * > IF S" too many entities" FATAL THEN  DUP CLEAR-ENT ;

\ --- strings ---
: >Z       ( string -- a ) STRINGS + ;
: Z>       ( a -- string ) STRINGS - ;
\ ( a a' -- f ) the same, up to the 0 that ends them: ldr w0,[x23],#4; add x0,x20,x0;
\ add x1,x20,x22; 1: ldrb w2,[x0],#1; ldrb w3,[x1],#1; cmp w2,w3; ccmp w2,#0,#4,eq; b.ne 1b;
\ cmp w2,w3; csetm w22,eq
CODE =Z
  B84046E0 8B000280 8B160281 38401402 38401423 6B03005F 7A400844 54FFFF81 6B03005F 5A9F13F6 ;
: .Z       ( a -- ) DUP ZLEN TYPE ;
: KNOWN    ( a u -- string ) \ one that is in progs.dat
  STRINGS 1+ BEGIN 2 PICK 2 PICK 2 PICK CALLED? 0= WHILE DUP ZLEN + 1+ REPEAT NIP NIP Z> ;

\ --- functions: first statement or -builtin, where its parameters and locals are, how many,
\ ., name, file, number of parameters, the cells of each ---
: >FUNCTION ( n -- a ) 24 * FUNCTIONS + ;
: FUNCTION ( z -- n ) \ by its name, or 0
  PROGS 24 + @ 1- BEGIN DUP WHILE 2DUP >FUNCTION 10 + @ >Z =Z IF NIP EXIT THEN 1- REPEAT NIP ;
\ What a call puts away: the statement after it, the function it was in, the last FRAME>, its locals
10000 CONSTANT /SAVED
/SAVED TABLE SAVED   VARIABLE SAVED>   VARIABLE FRAME>   VARIABLE RUNNING
: QC-ERROR ( a u -- )
  CR TYPE RUNNING @ ?DUP IF ."  in " >FUNCTION 10 + @ >Z .Z THEN  SAVED SAVED> !  S" QuakeC" FATAL ;
: GO-IN    ( statement function -- statement' )
  SAVED> @ DUP SAVED /SAVED + 400 - U< 0= IF S" calls too deep" QC-ERROR THEN
  ROT OVER !  RUNNING @ OVER 4 + !  FRAME> @ OVER 8 + !  DUP FRAME> !      ( function frame )
  OVER RUNNING !  SWAP >FUNCTION SWAP 0C +                       ( f to )
  OVER 4 + @ 4 * G + OVER 3 PICK 8 + @ 4 * DUP >R COPIED  R> + SAVED> !  ( f )
  DUP 4 + @ 4 * G +  OVER 18 + @ FOR    ( f to )
    OVER 18 + @ R@ -  2 PICK OVER + 1C + C@ 4 * >R  PARAM OVER R@ COPIED  R> + NEXT
  DROP @ 8 * STATEMENTS + ;
: RETURN   ( -- statement )
  RUNNING @ >FUNCTION  FRAME> @ 0C +  OVER 4 + @ 4 * G +  ROT 8 + @ 4 * COPIED
  FRAME> @ DUP SAVED> !  DUP 4 + @ RUNNING !  DUP 8 + @ FRAME> !  @ ;

\ --- the statements: operation, a, b, c of 2 bytes each; a to c are numbers of globals ---
\ ( s globals -- s x y ) what is in a and b: ldr w0,[x23]; add x0,x20,x0; add x1,x20,x22;
\ ldrsh w2,[x0,#2]; ldrsh w3,[x0,#4]; ldr w2,[x1,w2,sxtw #2]; ldr w22,[x1,w3,sxtw #2];
\ str w2,[x23,#-4]!
CODE ARGS B94002E0 8B000280 8B160281 79C00402 79C00803 B862D822 B863D836 B81FCEE2 ;
\ ( s x globals -- s' ) puts x into c; the next statement: ldp w1,w0,[x23],#8; add x2,x20,x0;
\ add x3,x20,x22; ldrsh w2,[x2,#6]; str w1,[x3,w2,sxtw #2]; add w22,w0,#8
CODE >C 28C102E1 8B000282 8B160283 79C00C42 B822D861 11002016 ;
: A-AT     ( s -- s a ) DUP 2 + SW@ 4 * G + ;
: B-AT     ( s -- s a ) DUP 4 + SW@ 4 * G + ;
: C-AT     ( s -- a ) 6 + SW@ 4 * G + ;
: AB       ( s -- s a b ) A-AT OVER 4 + SW@ 4 * G + ;
: TRUTH    ( s flag -- s' ) 1.0 AND G >C ;
: V=       ( a b -- f ) 3 FOR OVER @ OVER @ F= 0= IF 2DROP R> DROP 0 EXIT THEN 4 + SWAP 4 + NEXT 2DROP -1 ;
: BRANCH     ( s part -- s' ) OVER + SW@ 8 * + ;
: OP-RETURN A-AT OUTCOME V>V DROP RETURN ;
: OP-*F    G ARGS F* G >C ;
: OP-*V    AB V. G >C ;
: OP-F*V   AB SWAP @ 2 PICK C-AT V* 8 + ;
: OP-V*F   AB @ 2 PICK C-AT V* 8 + ;
: OP-/     G ARGS F/ G >C ;
: OP-+F    G ARGS F+ G >C ;
: OP-+V    AB 2 PICK C-AT V+ 8 + ;
: OP--F    G ARGS F- G >C ;
: OP--V    AB 2 PICK C-AT V- 8 + ;
: OP-=F    G ARGS F= TRUTH ;
: OP-=V    AB V= TRUTH ;
: OP-=S    G ARGS >Z SWAP >Z =Z TRUTH ;
: OP-=     G ARGS = TRUTH ;
: OP-<>F   G ARGS F= 0= TRUTH ;
: OP-<>V   AB V= 0= TRUTH ;
: OP-<>S   G ARGS >Z SWAP >Z =Z 0= TRUTH ;
: OP-<>    G ARGS = 0= TRUTH ;
: OP-<=    G ARGS F> 0= TRUTH ;
: OP->=    G ARGS F< 0= TRUTH ;
: OP-<     G ARGS F< TRUTH ;
: OP->     G ARGS F> TRUTH ;
: OP-LOAD  G ARGS 4 * + ENTS0 + @ G >C ;
: OP-LOADV G ARGS 4 * + ENTS0 + OVER C-AT V>V 8 + ;
: OP-FIELD G ARGS 4 * + G >C ;           \ its address, for STORE>
: OP-STORE AB SWAP @ SWAP ! 8 + ;
: OP-STOREV AB V>V 8 + ;
: OP-STORE> G ARGS ENTS0 + ! 8 + ;
: OP-STORE>V AB @ ENTS0 + V>V 8 + ;
: OP-0=    A-AT @ 2* 0= TRUTH ;          \ a number; also an entity or a function
: OP-0=V   A-AT V@ OR OR 2* 0= TRUTH ;
: OP-0=S   A-AT @ >Z C@ 0= TRUTH ;
: OP-IF    A-AT @ IF 4 BRANCH ELSE 8 + THEN ;
: OP-IFNOT A-AT @ IF 8 + ELSE 4 BRANCH THEN ;
: OP-GOTO  2 BRANCH ;
: OP-AND   G ARGS 2* 0= 0= SWAP 2* 0= 0= AND TRUTH ;
: OP-OR    G ARGS OR 2* 0= 0= TRUTH ;
: OP-BITAND G ARGS F>S SWAP F>S AND S>F G >C ;
: OP-BITOR G ARGS F>S SWAP F>S OR S>F G >C ;
: OP-STATE ( s -- s' ) \ shows frame a now, then thinks b in a 10th of a second
  G ARGS ME @ .THINK !  ME @ .FRAME !  QC-TIME @ F# 0.1 F+ ME @ .NEXTTHINK !  8 + ;
VARIABLE #PARAMS                         \ how many the call has
60 4 * TABLE BUILTINS
: OP-CALL  ( s -- s' )
  DUP W@ 33 - #PARAMS !  A-AT @ DUP 0= IF S" calls nothing" QC-ERROR THEN
  DUP >FUNCTION @ DUP 0< IF NIP NEGATE 4 * BUILTINS + @ EXECUTE 8 + ELSE DROP SWAP 8 + SWAP GO-IN THEN ;
CREATE OPERATIONS
' OP-RETURN , ' OP-*F ,     ' OP-*V ,     ' OP-F*V ,    ' OP-V*F ,    ' OP-/ ,      ' OP-+F ,     ' OP-+V ,
' OP--F ,     ' OP--V ,     ' OP-=F ,     ' OP-=V ,     ' OP-=S ,     ' OP-= ,      ' OP-= ,      ' OP-<>F ,
' OP-<>V ,    ' OP-<>S ,    ' OP-<> ,     ' OP-<> ,     ' OP-<= ,     ' OP->= ,     ' OP-< ,      ' OP-> ,
' OP-LOAD ,   ' OP-LOADV ,  ' OP-LOAD ,   ' OP-LOAD ,   ' OP-LOAD ,   ' OP-LOAD ,   ' OP-FIELD ,  ' OP-STORE ,
' OP-STOREV , ' OP-STORE ,  ' OP-STORE ,  ' OP-STORE ,  ' OP-STORE ,  ' OP-STORE> , ' OP-STORE>V , ' OP-STORE> ,
' OP-STORE> , ' OP-STORE> , ' OP-STORE> , ' OP-RETURN , ' OP-0= ,     ' OP-0=V ,    ' OP-0=S ,    ' OP-0= ,
' OP-0= ,     ' OP-IF ,     ' OP-IFNOT ,  ' OP-CALL ,   ' OP-CALL ,   ' OP-CALL ,   ' OP-CALL ,   ' OP-CALL ,
' OP-CALL ,   ' OP-CALL ,   ' OP-CALL ,   ' OP-CALL ,   ' OP-STATE ,  ' OP-GOTO ,   ' OP-AND ,    ' OP-OR ,
' OP-BITAND , ' OP-BITOR ,
: PERFORM  ( function -- ) \ 0 does nothing; inside of another one too
  DUP 0= IF DROP EXIT THEN
  DUP >FUNCTION @ DUP 0< IF NIP NEGATE 4 * BUILTINS + @ EXECUTE EXIT THEN DROP
  0 SWAP GO-IN BEGIN DUP W@ 4 * OPERATIONS + @ EXECUTE DUP 0= UNTIL DROP ;
: PERFORM-AS ( function self other -- ) \ ME and OTHER stay as they were
  OTHER @ >R ME @ >R  OTHER ! ME !  NOW @ QC-TIME !  PERFORM  R> ME ! R> OTHER ! ;

\ --- the level's entities: text { "key" "value" .. } .. ---
: QUOTED   ( a -- a' string length ) \ what is between the next two "
  BEGIN COUNT 22 = UNTIL DUP BEGIN COUNT 22 = UNTIL SWAP 2DUP - 1- ;
: COPY-OF     ( a u -- z ) \ a copy, with \n as one character
  DUP 1+ GRAB >R  OVER + R@ BEGIN 2 PICK 2 PICK U< WHILE                 ( a end to )
    ROT COUNT DUP 5C = IF DROP 1+ A THEN  2 PICK C!  ROT ROT 1+ REPEAT 2DROP DROP R> ;
: NUMBER>F ( z -- z' f ) \ the next number in a text
  BEGIN DUP C@ 20 = WHILE 1+ REPEAT  DUP C@ 2D = DUP >R IF 1+ THEN
  DUP BEGIN DUP C@ DUP 2E = SWAP 30 - A U< OR WHILE 1+ REPEAT SWAP       ( end start )
  2DUP - ?DUP IF DIGITS S>F PLACES @ 0 MAX TENTHS ELSE DROP 0 THEN  R> IF FNEGATE THEN ;
: FIELD-OF ( z -- definition | 0 ) \ 2 bytes type, 2 which cell, name
  PROGS 1C + @ FOR R@ 1- 8 * FIELD-NAMES + 2DUP 4 + @ >Z =Z IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;
: SET-FIELD ( value ent key -- )
  FIELD-OF DUP 0= IF 2DROP DROP EXIT THEN
  DUP W@ 7FFF AND SWAP 2 + W@ 4 * ROT + ENTS0 + SWAP                 ( value a type )
  DUP 1 = IF DROP SWAP Z> SWAP ! EXIT THEN
  DUP 2 = IF DROP SWAP NUMBER>F NIP SWAP ! EXIT THEN
  DUP 3 = IF DROP SWAP NUMBER>F >R NUMBER>F >R NUMBER>F NIP  R> R> SWAP ROT 3 PICK V! DROP EXIT THEN
  6 = IF SWAP FUNCTION SWAP ! ELSE 2DROP THEN ;
