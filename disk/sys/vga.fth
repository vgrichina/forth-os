\ vga.fth: pictures, sound and time for games, on a PC. The phone has a file of the same name
\ with the same words, so that a game runs on both. What else a game has in machine code is in
\ a file per machine, too: sys/cogcode.fth and so on.
\   ['] GAME SHOWING          runs it: no echo, and afterwards the text screen as it was
\   MODE320   a SHOW320       320x200 in 256 colours; the picture at a
\   8 MODE640                 640x480 at LFB @, or with 32 a cell 00rrggbb a pixel
\   n DAC  r DAC, g DAC, b DAC,   colours from number n on, parts 0 to 63
\   n INK                     the same, for a colour of the text screen
\   n PACE                    wait until n/1193182 s after the last time; keeps the sound going
\   TONES                     before SHOWING, if there will be sound
\   n SPEAKER   HUSH          a tone of 1193182/n Hz
\   k k k k S" Esc Tab ..." PAD   for the phone: scancodes of four keys to touch, the last also
\                             on the right half, and 4 letters for each. On the left half are arrows
HEX
: NEW-PAGE 1000 HERE FFF AND - ALLOT ;  \ around machine code: QEMU is slow if data is next to it
: HX       \ lay down hex bytes up to ;
  BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE
    BEGIN DUP WHILE OVER 2 NUMBER 0= IF DROP ERROR-HOOK THEN C, STEP STEP REPEAT 2DROP
  REPEAT 2DROP ;
: JNZ,     ( a -- ) 0F C, 85 C, HERE 4 + - , ;
NEW-PAGE
CODE D!P   89DA 58 EF 5B ;
\ CPY ( from to cells -- )   FILLC ( a cells n -- )
CODE CPY   5A 58 56 57 51 8D3407 8D3C17 89D9 F3A5 59 5F 5E 5B ;
CODE FILLC 58 5A 51 57 8D3C17 89C1 89D8 F3AB 5F 59 5B ;
NEW-PAGE
A0000 PHYS CONSTANT GRAPH

\ --- VGA registers: misc, 5 sequencer, 25 CRTC, 9 graphics, 21 attribute ---
CREATE GREGS HX 63  03010F000E
  5F4F508254 80BF1F0041 0000000000 009C8E8F28 4096B9A3FF
  0000000000 40050FFF  0001020304 0506070809 0A0B0C0D0E 0F41000F0000 ;
CREATE TREGS 40 ALLOT              \ the text mode we came from
CREATE TCOLS 300 ALLOT
CREATE FNT 2000 ALLOT  ALIGN       \ its letters, 20 bytes each
: FLIP  3DA PC@ DROP ;
: GETR  ( a n port -- a+n ) SWAP 0 SWAP FOR
    2DUP SWAP PC!  >R 2DUP 1+ PC@ SWAP C! SWAP 1+ SWAP R> 1+ NEXT 2DROP ;
: SETR  ( a n port -- a+n ) SWAP 0 SWAP FOR
    2DUP SWAP PC!  >R OVER C@ OVER 1+ PC! SWAP 1+ SWAP R> 1+ NEXT 2DROP ;
: REGS@ ( a -- )
  3CC PC@ OVER C! 1+  5 3C4 GETR  19 3D4 GETR  9 3CE GETR
  15 FOR FLIP 15 R@ - 3C0 PC! 3C1 PC@ OVER C! 1+ NEXT DROP
  FLIP 20 3C0 PC! ;
: REGS! ( a -- )
  11 3D4 PC! 3D5 PC@ 7F AND 3D5 PC!
  COUNT 3C2 PC!  5 3C4 SETR  19 3D4 SETR  9 3CE SETR
  FLIP 15 FOR 15 R@ - 3C0 PC! COUNT 3C0 PC! NEXT DROP
  20 3C0 PC! ;
: SEQ!  ( v i -- ) 3C4 PC! 3C5 PC! ;
: GC!   ( v i -- ) 3CE PC! 3CF PC! ;
: PLANE2 4 2 SEQ! 7 4 SEQ! 2 4 GC! 0 5 GC! 4 6 GC! ;   \ memory writes go to the letters

\ --- QEMU's standard VGA ---
VARIABLE LFB                       \ 0 without it. The picture is clear of the letters
VARIABLE WIDE?
: VBE!  ( n reg -- ) 1CE PW! 1CF PW! ;
: FIND-VGA 0 LFB !
  20 FOR
    R@ 1- B LSHIFT 80000000 OR DUP CF8 D!P CFC P@ 11111234 = IF
      10 + CF8 D!P CFC P@ -10 AND PHYS 50000 + LFB !
    ELSE DROP THEN
  NEXT ;
: NEED-VGA FIND-VGA LFB @ 0= IF S" NEEDS THE QEMU STANDARD VGA" ERROR THEN ;

\ --- modes ---
: KEEP-TEXT
  0 WIDE? !  TREGS REGS@  PLANE2 GRAPH FNT 2000 MOVE  TREGS REGS!
  0 3C7 PC! TCOLS 300 FOR 3C9 PC@ OVER C! 1+ NEXT DROP ;
: DAC   ( n -- ) 3C8 PC! ;
: DAC,  ( c -- ) 3C9 PC! ;
: INK   ( n -- ) DUP 6 = IF DROP 14 ELSE DUP 7 > IF 30 + THEN THEN DAC ;
: TEXT-MODE
  WIDE? @ IF 0 4 VBE! 0 WIDE? ! THEN
  TREGS REGS!  PLANE2 FNT GRAPH 2000 MOVE  TREGS REGS!
  0 DAC TCOLS 300 FOR COUNT DAC, NEXT DROP ;
: MODE320 ( -- ) GREGS REGS!  GRAPH 3E80 0 FILLC ;
: SHOW320 ( a -- ) GRAPH 3E80 CPY ;
: MODE640 ( bits -- )
  1 WIDE? !  0 4 VBE!  280 1 VBE!  1E0 2 VBE!  DUP 3 VBE!
  C1 4 VBE!  0 8 VBE!  1000 SWAP U/MOD NIP 9 VBE! ;
\ In text mode: 16 backgrounds instead of blinking; letters of 8 dots instead of 9
: BRIGHT  FLIP 30 3C0 PC! TREGS 38 + C@ F7 AND 3C0 PC! ;
: NARROW  FLIP 33 3C0 PC! 0 3C0 PC!
  1 3C4 PC! 3C5 PC@ 1 OR 3C5 PC!  3CC PC@ F3 AND 3C2 PC! ;

\ --- sound and time ---
: TONES   ;
: HUSH    61 PC@ FC AND 61 PC! ;
: SPEAKER ( n -- ) B6 43 PC! DUP 42 PC! 8 RSHIFT 42 PC!  61 PC@ 3 OR 61 PC! ;
VARIABLE LAST
: PACE    ( n -- ) BEGIN LAST @ PIT - FFFF AND OVER > STALE @ OR UNTIL DROP  PIT LAST ! ;
: PAD     ( key key key key a u -- ) 2DROP 2DROP 2DROP ;
: SCREENED ( xt -- ) KEEP-TEXT CATCH  HUSH TEXT-MODE THROW ;   \ SHOWING without keys and PAGE
VARIABLE OLDE
: SHOWING ( xt -- )
  ECHO @ OLDE ! 0 ECHO !  ['] SCREENED CATCH
  0 SHIFT ! 0 CTRL ! 7 ATTR ! PAGE  OLDE @ ECHO !  THROW ;
DECIMAL
