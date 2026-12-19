\ pc.fth: the clock, the screen and the keys of Doom on a PC. main.fth is the phone's.
\ Arrows turn and walk, Alt with them, or < and >, steps aside, Shift runs, Ctrl or F
\ fires, Space or E opens, 1 to 7 take a weapon, Esc is the menu, F10 quits.
\ Needs QEMU's standard VGA.
HEX
NEW-PAGE
\ ( from to -- ) 320 x 200 bytes to a screen of 640 x 400
\ pop eax; push esi; push edi; push ecx; lea esi,[edi+eax]; add edi,ebx; mov edx,200;
\ 1: mov ecx,320; 2: lodsb; mov ah,al; mov [edi+640],ax; stosw; dec ecx; jnz 2b;
\ add edi,640; dec edx; jnz 1b; pop ecx; pop edi; pop esi; pop ebx
CODE DOUBLE
  58 56 57 51 8D3407 01DF BAC8000000 B940010000 AC 88C4 66898780020000 66AB 49 75F1
  81C780020000 4A 75E3 59 5F 5E 5B ;
\ 32 bit ports, as in disk/mandel.fth
CODE D@P   89DA ED 89C3 ;
CODE D!P   89DA 58 EF 5B ;
NEW-PAGE

\ --- the screen: the switch of modes is from disk/sys/ray.fth ---
CREATE REGS 40 ALLOT   CREATE TEXT-COLORS 300 ALLOT
VARIABLE LFB   VARIABLE PORT   VARIABLE KEPT
: VBE!     ( n reg -- ) 1CE PW! 1CF PW! ;
: FIND-VGA
  0 LFB !  20 FOR
    R@ 1- B LSHIFT 80000000 OR DUP CF8 D!P CFC D@P 11111234 = IF
      10 + CF8 D!P CFC D@P -10 AND PHYS 50000 + LFB !  ELSE DROP THEN
  NEXT  LFB @ 0= IF S" NEEDS THE QEMU STANDARD VGA" ERROR-HOOK THEN ;
: KEEP-REGS ( n port a -- ) KEPT ! PORT !
  FOR R@ 1- PORT @ PC!  PORT @ 1+ PC@ KEPT @ R@ + 1- C! NEXT ;
: PUT-REGS ( n port a -- ) KEPT ! PORT !
  DUP FOR DUP R@ - DUP PORT @ PC!  KEPT @ + C@ PORT @ 1+ PC! NEXT DROP ;
: KEEP-TEXT
  5 3C4 REGS KEEP-REGS  9 3CE REGS 8 + KEEP-REGS  19 3D4 REGS 14 + KEEP-REGS
  0 3C7 PC! TEXT-COLORS 300 FOR 3C9 PC@ OVER C! 1+ NEXT DROP ;
\ The picture starts at row 200, as the text is kept in the memory before that
: GRAPHICS 0 4 VBE!  280 1 VBE!  190 2 VBE!  8 3 VBE!  C1 4 VBE!  0 8 VBE!  200 9 VBE! ;
: TEXT-MODE
  0 4 VBE!  11 3D4 PC! REGS 25 + C@ 7F AND 3D5 PC!
  5 3C4 REGS PUT-REGS  9 3CE REGS 8 + PUT-REGS  19 3D4 REGS 14 + PUT-REGS
  0 3C8 PC! TEXT-COLORS 300 FOR COUNT 3C9 PC! NEXT DROP ;
VARIABLE COLORS#                         \ the palette in use, or -1
: COLORS!  ( n -- )
  300 * S" PLAYPAL" LUMP# LUMP DROP +  0 3C8 PC! 300 FOR COUNT 2 RSHIFT 3C9 PC! NEXT DROP ;
: BLIT     ( -- )
  PALETTE# DUP COLORS# @ = IF DROP ELSE DUP COLORS# ! COLORS! THEN  SCREEN# LFB @ DOUBLE ;

\ --- keys: scancodes tell of keys going up too ---
CREATE DOWN 80 ALLOT  DOWN 80 0 FILL
VARIABLE QUITTING
: HELD     ( key -- 0 | 1 ) DOWN + C@ ;
: HELD2    ( key key -- 0 | 1 ) HELD SWAP HELD OR ;
: PRESS    ( key -- )
  DUP 44 = IF 1 QUITTING ! THEN
  DUP 2 9 WITHIN IF DUP 1- WEAPON-KEY THEN
  SCAN ?DUP IF UPC MENU-KEY THEN ;
: KEYS     \ all that came
  BEGIN EVENT ?DUP WHILE
    DUP 100 AND IF FF AND UPC MENU-KEY       \ from the serial line
    ELSE DUP 80 AND IF 7F AND DOWN + 0 SWAP C!
    ELSE DUP HELD IF DROP ELSE DUP DOWN + 1 SWAP C!  PRESS THEN THEN THEN
  REPEAT ;
: COMMAND!
  2A 36 HELD2 >R  38 HELD                    ( alt ; run )
  48 11 HELD2 50 1F HELD2 -  R@ IF 32 ELSE 19 THEN * CMD C.FORWARD !
  34 20 HELD2 33 1E HELD2 -  OVER IF 4D HELD 4B HELD - + -1 MAX 1 MIN THEN
    R@ IF 28 ELSE 18 THEN * CMD C.SIDE !
  IF 0 ELSE 4B HELD 4D HELD - THEN  R> IF 500 ELSE 280 THEN * CMD C.TURN !
  1D 21 HELD2  39 12 HELD2 2* OR CMD C.BUTTONS ! ;

\ --- the clock ---
VARIABLE NEXT-TIC                        \ when it is due
VARIABLE LATE-TICS                       \ done at once, for a slow picture
VARIABLE FRAMES   VARIABLE SINCE         \ pictures, and since when
VARIABLE THINKING VARIABLE DRAWING VARIABLE BLITTING   \ ticks spent
: TIMED    ( xt variable -- ) TICKS >R SWAP EXECUTE TICKS R> - SWAP +! ;
: THINK    ( -- ) \ the tics that are due; what is more than 4 late is forgotten
  0 LATE-TICS !  BEGIN NEXT-TIC @ TICKS - 0<  LATE-TICS @ 4 < AND WHILE
    HZ 23 / NEXT-TIC +!  1 LATE-TICS +!  COMMAND!  TIC
  REPEAT  LATE-TICS @ 4 = IF TICKS NEXT-TIC ! THEN ;
: GAME-LOOP
  BEGIN
    BEGIN KEYS  NEXT-TIC @ TICKS - 0< UNTIL
    ['] THINK THINKING TIMED  ['] DRAW DRAWING TIMED  ['] BLIT BLITTING TIMED
    1 FRAMES +!
  QUITTING @ UNTIL ;
: .TENTHS  ( n -- ) A U/MOD 0 U.R ." ." U. ;
: .MS      ( variable -- ) @ FRAMES @ 1 MAX / HZ 2710 / / .TENTHS ;
: .SPEED
  DECIMAL FRAMES @ 2710 *  TICKS SINCE @ - HZ 3E8 / / 1 MAX / .TENTHS
  ." frames a second; ms each: think " THINKING .MS ." draw " DRAWING .MS ." show " BLITTING .MS HEX CR ;
: DOOM
  FIND-VGA KEEP-TEXT GRAPHICS  -1 COLORS# !  0 QUITTING !  DOWN 80 0 FILL
  0 FRAMES !  0 THINKING ! 0 DRAWING ! 0 BLITTING !  TICKS DUP NEXT-TIC ! SINCE !
  ['] GAME-LOOP CATCH  TEXT-MODE  0 SHIFT ! 0 CTRL !  .SPEED  THROW ;
RENDER-INIT GAME-INIT
