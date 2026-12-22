\ vga.fth: pictures, sound, time and fingers for games, on the phone. The PC has a file of the
\ same name with the same words; disk/sys/vga.fth says what they do. Here a picture lies in
\ memory, with a byte or a cell for each pixel, and PACE shows it as large as the panel allows.
\ Left half: a stick for the arrow keys. Right half: Space. Right edge: four keys, see PAD.
HEX
NATIVE-ON
: NEW-PAGE ;
: DIGIT    ( c -- n ) \ gpu.fth's hides that of core.fth, which this is
  UPC 30 - DUP A U< IF EXIT THEN  7 - DUP A U< IF DROP -1 THEN ;
\ ( from to cells -- )
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; cbz w22,2f; 1: ldr w2,[x0],#4;
\ str w2,[x1],#4; subs w22,w22,#1; b.ne 1b; 2: ldr w22,[x23],#4
CODE CPY   28C102E1 8B000280 8B010281 340000B6 B8404402 B8004422 710006D6 54FFFFA1 B84046F6 ;
\ ( a cells n -- )
\ ldp w1,w0,[x23],#8; add x0,x20,x0; cbz w1,2f; 1: str w22,[x0],#4; subs w1,w1,#1; b.ne 1b;
\ 2: ldr w22,[x23],#4
CODE FILLC 28C102E1 8B000280 34000081 B8004416 71000421 54FFFFC1 B84046F6 ;
CREATE FNT 2000 ALLOT                \ the letters, 20 bytes each
: FNT!     100 FOR FONT R@ 1- 10 * +  FNT R@ 1- 20 * +  10 MOVE NEXT ;  FNT!
F00000 CONSTANT OLD                  \ what the panel shows: 32 bits a pixel, by columns
CREATE PAL 400 ALLOT                 \ 256 colours, 00rrggbb
VARIABLE LFB   1040000 LFB !        \ the picture of MODE640
: FIND-VGA ;
: NEED-VGA ;

\ --- a picture to the panel ---
\ The phone is held sideways: a column of the picture is some rows of the panel
CREATE V   1C ALLOT                  \ from, stride, palette or 0, height, old, strip, step
CREATE STRIP CB0 ALLOT   STRIP V 14 + !
VARIABLE PIXELS                      \ where the picture is, or 0 for text
VARIABLE WIDTH   VARIABLE PBYTES     \ of the picture and of a pixel
VARIABLE ROWS#   VARIABLE ROW0       \ on the panel
VARIABLE CHANGED   VARIABLE SHOWN-AT   VARIABLE TOOK   \ when and how long, in ticks
\ ( pb -- changed? ) one column, from its last pixel up, to 32 bits a pixel in OLD
\ add x0,x20,x22; ldp w1,w2,[x0]; ldp w3,w4,[x0,#8]; ldr w5,[x0,#16]; add x1,x20,x1;
\ add x5,x20,x5; mov w22,#0; cbz w3,2f; add x3,x20,x3; 1: ldrb w6,[x1]; ldr w6,[x3,x6,lsl #2];
\ ldr w7,[x5]; eor w7,w7,w6; orr w22,w22,w7; str w6,[x5],#4; sub x1,x1,x2; subs w4,w4,#1;
\ b.ne 1b; ret; 2: ldr w6,[x1]; ldr w7,[x5]; eor w7,w7,w6; orr w22,w22,w7; str w6,[x5],#4;
\ sub x1,x1,x2; subs w4,w4,#1; b.ne 2b
CODE COLUMN
  8B160280 29400801 29411003 B9401005 8B010281 8B050285 52800016 34000183 8B030283 39400026
  B8667866 B94000A7 4A0600E7 2A0702D6 B80044A6 CB020021 71000484 54FFFF01 D65F03C0 B9400026
  B94000A7 4A0600E7 2A0702D6 B80044A6 CB020021 71000484 54FFFF21 ;
\ ( pb -- ) that column of OLD to the 1080 pixels of a panel row: step is in 1/65536
\ add x0,x20,x22; ldp w1,w2,[x0,#16]; ldr w3,[x0,#24]; add x1,x20,x1; add x2,x20,x2; mov w4,#0;
\ mov w5,#1080; 1: lsr w6,w4,#16; ldr w6,[x1,x6,lsl #2]; strh w6,[x2],#2; lsr w6,w6,#16;
\ strb w6,[x2],#1; add w4,w4,w3; subs w5,w5,#1; b.ne 1b; ldr w22,[x23],#4
CODE STRETCH
  8B160280 29420801 B9401803 8B010281 8B020282 52800004 52808705 53107C86 B8667826 78002446
  53107CC6 38001446 0B030084 710004A5 54FFFF21 B84046F6 ;
\ ( strip to stride rows -- ) to some rows.
\ Nothing caches the panel's memory, so: long writes, no reads
\ ldp w2,w1,[x23],#8; ldr w0,[x23],#4; add x0,x20,x0; add x1,x20,x1; 1: mov w3,#81; mov x4,x0;
\ mov x5,x1; 2: ldp x6,x7,[x4]; ldp x8,x9,[x4,#16]; ldr x10,[x4,#32]; add x4,x4,#40;
\ stp x6,x7,[x5]; stp x8,x9,[x5,#16]; str x10,[x5,#32]; add x5,x5,#40; subs w3,w3,#1; b.ne 2b;
\ add x1,x1,x2; subs w22,w22,#1; b.ne 1b; ldr w22,[x23],#4
CODE BURST
  28C106E2 B84046E0 8B000280 8B010281 52800A23 AA0003E4 AA0103E5 A9401C86 A9412488 F940108A
  9100A084 A9001CA6 A90124A8 F90010AA 9100A0A5 71000463 54FFFEE1 8B020021 710006D6 54FFFE21
  B84046F6 ;
: VIEW     ( a width height stride bytes -- ) \ from now on this is shown
  PBYTES !  V 4 + !  DUP V C + !  DUP 10 LSHIFT 438 U/MOD NIP V 18 + !
  OVER 438 * SWAP U/MOD NIP DUP ROWS# !  780 SWAP - 2 / ROW0 !  WIDTH !  PIXELS ! ;
: ROW-OF   ( x -- row ) ROWS# @ * WIDTH @ U/MOD NIP ROW0 @ + ;
: BLIT     ( -- )
  TICKS TOOK !  0 CHANGED !  V C + @ 1- V 4 + @ * PIXELS @ +  WIDTH @ FOR
    DUP R@ 1- PBYTES @ * + V !  R@ 1- V C + @ * 2* 2* OLD + V 10 + !
    V COLUMN IF  1 CHANGED !  V STRETCH
      STRIP  R@ 1- ROW-OF STRIDE @ * FB @ +  STRIDE @  R@ ROW-OF R@ 1- ROW-OF -  BURST THEN
  NEXT DROP  CHANGED @ IF SEND THEN  TICKS DUP SHOWN-AT !  TOOK @ - TOOK ! ;
: INKEY    ( -- c | 0 ) \ who draws for long shows it by asking for keys; a third of its time at most
  PIXELS @ IF TICKS SHOWN-AT @ -  HZ 1E / TOOK @ 2* MAX U< SENDING? OR 0= IF BLIT THEN THEN INKEY ;

\ --- fingers are keys. A key that stays down repeats, as a keyboard does it ---
CREATE PADKEYS  48 C, 50 C, 4D C, 4B C, 5 ALLOT 0 C,  \ scancodes; a bit each in a mask
CREATE PAD$ 10 ALLOT
VARIABLE ANYWHERE                    \ 1: no stick and no keys, every finger is a Space; until SCREENED ends
0 ANYWHERE !
VARIABLE MOUSED                      \ 1: in the picture a finger is a mouse, which is bit 9
CREATE ROLES 0 , 0 ,                 \ per finger: 0 up, -1 stick, or the mask of its key
VARIABLE X1   VARIABLE Y1            \ where the stick's finger went down
VARIABLE DOWN   VARIABLE WANTED      \ masks: what the program knows, and what is
VARIABLE LOOKED   VARIABLE AGAIN-AT   VARIABLE LAST-KEY
: PAD      ( key key key key a u -- ) \ the four keys at the edge, and 4 letters for each
  PAD$ SWAP MOVE  DUP PADKEYS 4 + C!  4 FOR PADKEYS 4 + R@ + C! NEXT ;
1 0 0 39 S" Esc         Fire" PAD
: FX       ( finger -- x ) 3 + W@ ;  \ as the phone is held
: FY       ( finger -- y ) 1+ W@ ;   \ from the bottom
: SIDE     ( d other mask -- mask | 0 ) \ far enough, and mainly or diagonally that way?
  >R ABS OVER ABS 2* <  OVER ABS 50 > AND IF 0< IF R> 2* ELSE R> THEN ELSE R> 2DROP 0 THEN ;
: ROLE     ( finger -- role )
  ANYWHERE @ IF DROP 10 EXIT THEN
  DUP FX 6A4 < MOUSED @ AND IF DROP 200 EXIT THEN
  DUP FX 3C0 < IF DUP FX X1 ! FY Y1 ! -1 EXIT THEN
  DUP FX 6A4 < IF DROP 10 EXIT THEN
  20 437 ROT FY - 0 MAX 10E / 3 MIN LSHIFT ;
: FINGER   ( n -- mask )
  DUP 8 * FINGERS + SWAP 4 * ROLES +   ( finger role )
  OVER C@ 3 AND 0= IF 0 SWAP ! DROP 0 EXIT THEN
  DUP @ 0= IF OVER ROLE OVER ! THEN  @ DUP 0< 0= IF NIP EXIT THEN DROP
  1 STAY !  DUP FX X1 @ - SWAP FY Y1 @ -  ( right up )
  2DUP 4 SIDE ROT ROT SWAP 1 SIDE OR ;
: TOUCH    ( -- ) \ takes 3 ms. ECHO: else LOOK-TAP takes the finger away
  TICKS LOOKED @ - F MILLIS U< IF EXIT THEN  TICKS LOOKED !
  ECHO @ 1 ECHO !  LOOKING @ EXECUTE IF 0 FINGER 1 FINGER OR WANTED ! THEN  ECHO ! ;
: PADDLE   ( -- event | 0 ) \ for TAPS: one change at a time
  TOUCH  WANTED @ DOWN @ XOR  ?DUP 0= IF
    DOWN @ 0= TICKS AGAIN-AT @ - 0< OR IF 0 EXIT THEN
    3C MILLIS TICKS + AGAIN-AT !  LAST-KEY @ EXIT THEN
  0 BEGIN 2DUP RSHIFT 1 AND 0= WHILE 1+ REPEAT NIP    ( bit )
  1 OVER LSHIFT DOWN @ XOR DUP DOWN !  OVER RSHIFT 1 AND  SWAP PADKEYS + C@ SWAP  ( key down? )
  IF DUP LAST-KEY !  190 MILLIS TICKS + AGAIN-AT !
  ELSE DUP LAST-KEY @ = IF 0 LAST-KEY ! THEN  DUP IF 80 OR THEN THEN ;

\ --- colours ---
VARIABLE DAC>                        \ the next byte; red is first, at 2
VARIABLE INKED
CREATE INKS0 40 ALLOT                \ the text's own colours
: DAC      ( n -- ) 4 * PAL + 2 + DAC> ! ;
: DAC,     ( c -- )
  3F AND DUP 2* 2* SWAP 4 RSHIFT OR DAC> @ C!  DAC> @ 3 AND IF -1 ELSE 6 THEN DAC> +! ;
: INK      ( n -- ) 4 * PALETTE + 2 + DAC> !  1 INKED ! ;
: RE-INK   ( -- ) 0 INKED !  SHOWN 7D0 -1 FILLC ;

\ --- modes ---
: BLACK    ( -- ) BEGIN SENDING? WHILE POLL REPEAT  FB @ STRIDE @ 1E0 * 0 FILLC ;
: LABELS   ( -- )
  4 FOR R@ 1- DUP 6 * 3 + 50 * 4C +    ( key cell )
    4 FOR OVER 4 * PAD$ + R@ + 1- C@ 700 +  OVER R@ + 1- DRAW NEXT 2DROP NEXT ;
: PICTURE  ( palette | 0 -- )
  V 8 + !  0 PIXELS !  1 BUSY !  INKS0 PALETTE 10 CPY  BLACK LABELS  OLD 4B000 -1 FILLC ;
: KEEP-TEXT ( -- )
  PALETTE INKS0 10 CPY  0 DOWN ! 0 MOUSED ! 0 WANTED ! 0 ROLES ! 0 ROLES 4 + !  ['] PADDLE TAPS ! ;
: TEXT-MODE ( -- ) 0 PIXELS !  BLACK  INKS0 PALETTE 10 CPY  RE-INK  0 BUSY ! ;
: MODE320  ( -- ) PAL PICTURE ;
: SHOW320  ( a -- ) 140 C8 140 1 VIEW ;
: MODE640  ( bits -- )
  LFB @ 4B000 0 FILLC  3 RSHIFT >R  R@ 1 = PAL AND PICTURE
  LFB @ 280 1E0 280 R@ * R> VIEW ;
: BRIGHT   ;
: NARROW   ;

\ --- sound: a square wave as long as one sound of 11025 Hz would be 40 samples ---
: 8,       ( x -- ) 8 FOR DUP , NEXT DROP ;
CREATE WAVE  40404040 8,  C0C0C0C0 8,
: TONES    ( -- ) ['] SFX-ON CATCH IF ELSE DROP THEN ;   \ without sound it is silent
: HUSH     ( -- ) 0 0 SFX-VOLUME ;
: SPEAKER  ( n -- ) \ D873333: 1193182 * 40 / 22050, with 16 binary places
  PCM-LIVE @ 0= IF DROP EXIT THEN
  D873333 SWAP 1 MAX U/MOD NIP  0 SFX-VOICE >R
  DUP 10 RSHIFT R@ 8 + !  10 LSHIFT R@ C + !
  R@ 10 + @ 0= IF WAVE R@ !  WAVE 40 + R@ 10 + !  40 R@ 14 + ! THEN
  60 R> 18 + ! ;

\ --- time, and the end ---
VARIABLE LAST
: PACE     ( n -- ) \ shows the picture as soon as the last one is out; if that is too late, not
  INKED @ IF RE-INK THEN
  HZ 3E8 / * 4A9 U/MOD NIP  PIXELS @
  BEGIN ( ticks to-show? )
    DUP IF SENDING? 0= IF DROP BLIT 0 THEN THEN  MORE-SOUND
    OVER TICKS LAST @ - U< UNTIL 2DROP  TICKS LAST ! ;
VARIABLE TAPS0   VARIABLE OLDE
: SCREENED ( xt -- )
  TAPS @ TAPS0 !  KEEP-TEXT CATCH  TEXT-MODE  TAPS0 @ TAPS !  0 ANYWHERE !
  PCM-LIVE @ IF SFX-OFF THEN  NATIVE-OFF THROW ;
: SHOWING  ( xt -- )
  ECHO @ OLDE ! 0 ECHO !  ['] SCREENED CATCH
  0 SHIFT ! 0 CTRL ! 7 ATTR ! PAGE  OLDE @ ECHO !  THROW ;
DECIMAL
