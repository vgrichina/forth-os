\ mod.fth: 4 channel ProTracker MOD player and pattern editor. Needs sound.fth.
\   TRACK song.mod
DECIMAL
16777216 CONSTANT HDR               \ the 1084 byte file header
HDR 4096 + CONSTANT PATS            \ 128 patterns of 1024 bytes
HDR 196608 + CONSTANT SMPS          \ samples, one after the other
HDR 5242880 + CONSTANT OUT          \ the file being saved

\ --- song data ---
: BE@     ( a -- n ) COUNT 8 LSHIFT SWAP C@ + ;
: SMP     ( n -- a ) 1- 30 * HDR + 20 + ;       \ sample header, n = 1..31
: SLEN    ( n -- bytes ) SMP 22 + BE@ 2* ;
: SFINE   ( n -- -8..7 ) SMP 24 + C@ 15 AND DUP 7 > IF 16 - THEN ;
: SVOL    ( n -- 0..64 ) SMP 25 + C@ 64 MIN ;
: LSTART  ( n -- bytes ) SMP 26 + BE@ 2* ;
: LLEN    ( n -- bytes ) SMP 28 + BE@ 2* ;
: SENDS   ( n -- bytes ) \ where playing stops or loops
  DUP LLEN 2 > IF DUP LSTART OVER LLEN + SWAP SLEN MIN ELSE SLEN THEN ;
: SLOOP   ( n -- bytes ) DUP LLEN DUP 2 > IF OVER SENDS MIN ELSE DROP 0 THEN NIP ;
CREATE ADRS 128 ALLOT
: SADR    ( n -- a ) 4 * ADRS + @ ;
: LAYOUT  \ find the samples
  SMPS 31 FOR 32 R@ - 2DUP 4 * ADRS + !  SLEN + NEXT DROP ;
: SONGLEN HDR 950 + C@ ;
: ORDER   ( i -- a ) HDR 952 + + ;
: LASTPAT ( -- n ) 0 128 FOR R@ 1- ORDER C@ 127 AND MAX NEXT ;
: CELL    ( chan row pat -- a ) 1024 * SWAP 16 * + SWAP 4 * + PATS + ;
CREATE PERIODS
856 , 808 , 762 , 720 , 678 , 640 , 604 , 570 , 538 , 508 , 480 , 453 ,
428 , 404 , 381 , 360 , 339 , 320 , 302 , 285 , 269 , 254 , 240 , 226 ,
214 , 202 , 190 , 180 , 170 , 160 , 151 , 143 , 135 , 127 , 120 , 113 ,
: PERIOD# ( i -- period ) 4 * PERIODS + @ ;
: NOTE#   ( period -- i )
  0 BEGIN DUP 35 < IF 2DUP PERIOD# < ELSE 0 THEN WHILE 1+ REPEAT NIP ;

\ --- voices: 8 cells for MIX, then the player's own ---
CREATE VOICES 512 ALLOT
VARIABLE V                          \ the current one
VARIABLE V#
: VOICE   ( n -- ) DUP V# ! 128 * VOICES + V ! ;
: PER V @ 32 + ;   : VOL V @ 36 + ;   : INS V @ 40 + ;   : GOAL V @ 44 + ;
: PSPD V @ 48 + ;  : VSPD V @ 52 + ;  : VDEP V @ 56 + ;  : VPOS V @ 60 + ;
: TSPD V @ 64 + ;  : TDEP V @ 68 + ;  : TPOS V @ 72 + ;  : OFFS V @ 76 + ;
: LROW V @ 80 + ;  : LCNT V @ 84 + ;  : FX V @ 88 + ;    : PARM V @ 92 + ;
: NEWPER V @ 96 + ;
: HI      PARM @ 4 RSHIFT ;
: LO      PARM @ 15 AND ;
: XFX     ( -- n ) FX @ 14 = IF HI ELSE -1 THEN ;   \ extended effect
: TRIGGER \ restart the voice's sample
  INS @ DUP 0= IF DROP EXIT THEN
  DUP SADR V @ !  0 V @ 4 + !
  DUP SADR OVER SENDS + V @ 16 + !  SLOOP V @ 20 + !
  FX @ 9 = IF OFFS @ 256 * V @ +! THEN  0 VPOS ! 0 TPOS ! ;
: HUSHED  VOICES 128 ZERO ;

\ --- effects ---
VARIABLE ORD   VARIABLE ROW   VARIABLE TICK   VARIABLE SPEED   VARIABLE BPM
VARIABLE NXORD VARIABLE NXROW VARIABLE WAITS
VARIABLE PLAYING                    \ 0 no, 1 song, 2 pattern
: SLIDE   ( n -- ) PER @ + 113 MAX 856 MIN PER ! ;
: VSLIDE  ( n -- ) VOL @ + 0 MAX 64 MIN VOL ! ;
: PATLOOP \ E6x
  LO 0= IF ROW @ LROW ! EXIT THEN
  LCNT @ IF -1 LCNT +! ELSE LO LCNT ! THEN
  LCNT @ IF ORD @ NXORD ! LROW @ NXROW ! THEN ;
: ROWFX
  FX @
  DUP 3 = IF PARM @ ?DUP IF PSPD ! THEN THEN
  DUP 4 = IF HI ?DUP IF VSPD ! THEN LO ?DUP IF VDEP ! THEN THEN
  DUP 7 = IF HI ?DUP IF TSPD ! THEN LO ?DUP IF TDEP ! THEN THEN
  DUP 11 = IF PARM @ NXORD ! 0 NXROW ! THEN
  DUP 12 = IF PARM @ 64 MIN VOL ! THEN
  DUP 13 = IF HI 10 * LO + 63 MIN NXROW ! NXORD @ 0< IF ORD @ 1+ NXORD ! THEN THEN
      15 = IF PARM @ DUP 32 < IF ?DUP IF SPEED ! THEN ELSE BPM ! THEN THEN
  XFX
  DUP 1 = IF LO NEGATE SLIDE THEN
  DUP 2 = IF LO SLIDE THEN
  DUP 6 = IF PATLOOP THEN
  DUP 10 = IF LO VSLIDE THEN
  DUP 11 = IF LO NEGATE VSLIDE THEN
  DUP 12 = LO 0= AND IF 0 VOL ! THEN
      14 = IF LO WAITS ! THEN ;
: NOTE    ( cell -- ) \ first tick of a row
  DUP 2 + C@ 15 AND FX !  DUP 3 + C@ PARM !  DUP BE@ 4095 AND NEWPER !
  DUP C@ 16 AND SWAP 2 + C@ 4 RSHIFT OR ?DUP IF DUP INS ! SVOL VOL ! THEN
  FX @ 9 = IF PARM @ ?DUP IF OFFS ! THEN THEN
  NEWPER @ ?DUP IF
    FX @ 3 = FX @ 5 = OR IF GOAL ! ELSE
    XFX 13 = LO AND IF DROP ELSE PER ! TRIGGER THEN THEN
  THEN ROWFX ;
: GLIDE   \ 3xx
  GOAL @ 0= IF EXIT THEN
  PER @ GOAL @ < IF PER @ PSPD @ + GOAL @ MIN ELSE PER @ PSPD @ - GOAL @ MAX THEN PER ! ;
: TICKFX  \ the other ticks
  FX @
  DUP 1 = IF PARM @ NEGATE SLIDE THEN
  DUP 2 = IF PARM @ SLIDE THEN
  DUP 3 = OVER 5 = OR IF GLIDE THEN
  DUP 4 = OVER 6 = OR IF VSPD @ VPOS +! THEN
  DUP 7 = IF TSPD @ TPOS +! THEN
  DUP 5 = OVER 6 = OR SWAP 10 = OR IF HI ?DUP 0= IF LO NEGATE THEN VSLIDE THEN
  XFX
  DUP 9 = LO 0= 0= AND IF TICK @ LO MOD 0= IF TRIGGER THEN THEN
  DUP 12 = TICK @ LO = AND IF 0 VOL ! THEN
      13 = TICK @ LO = AND NEWPER @ 0= 0= AND IF NEWPER @ PER ! TRIGGER THEN ;

\ --- voice settings for this tick ---
CREATE SINE
0 C, 24 C, 49 C, 74 C, 97 C, 120 C, 141 C, 161 C, 180 C, 197 C, 212 C, 224 C,
235 C, 244 C, 250 C, 253 C, 255 C, 253 C, 250 C, 244 C, 235 C, 224 C, 212 C,
197 C, 180 C, 161 C, 141 C, 120 C, 97 C, 74 C, 49 C, 24 C,
: WAVE    ( pos depth -- n )
  OVER 31 AND SINE + C@ * 7 RSHIFT SWAP 32 AND IF NEGATE THEN ;
: ARP     ( period -- period' )
  TICK @ 3 MOD DUP 0= IF DROP EXIT THEN
  1 = IF HI ELSE LO THEN SWAP NOTE# + 35 MIN PERIOD# ;
: NOWPER  ( -- period )
  PER @  FX @ 0= PARM @ AND IF ARP THEN
  FX @ 4 = FX @ 6 = OR IF VPOS @ VDEP @ WAVE + THEN 80 MAX ;
: NOWVOL  ( -- vol )
  VOL @ FX @ 7 = IF TPOS @ TDEP @ WAVE 2* + THEN 0 MAX 64 MIN ;
0 42895 48000 UM/MOD NIP CONSTANT FRAC   \ Amiga clock 3546895 / 48000 = 73 + FRAC/2^32
: SETVOICE
  FRAC 73 NOWPER UM/MOD NIP
  INS @ DUP IF SFINE THEN 30 * 4096 + UM*  20 LSHIFT SWAP 12 RSHIFT OR V @ 12 + !
  0 V @ 8 + !
  NOWVOL DUP 2 /  V# @ DUP 0= SWAP 3 = OR IF SWAP THEN   \ 0 and 3 left
  V @ 24 + !  V @ 28 + ! ;

\ --- sequencer: one tick at a time ---
: VOICES4 ( xt -- ) 4 FOR 4 R@ - VOICE DUP >R EXECUTE R> NEXT DROP ;
: ROWNOTE V# @ ROW @ ORD @ ORDER C@ 127 AND CELL NOTE ;
: FIRST   TICK @ IF ['] TICKFX ELSE ['] ROWNOTE THEN VOICES4 ;
: NEXTROW
  NXORD @ 0< IF
    ROW @ 1+ DUP 64 = IF DROP 0 ORD @ 1+ ELSE ORD @ THEN
  ELSE NXROW @ NXORD @ THEN
  PLAYING @ 2 = IF DROP ELSE DUP SONGLEN < 0= IF DROP 0 THEN ORD ! THEN ROW !
  -1 NXORD ! 0 TICK ! 0 WAITS ! ;
: ADVANCE
  PLAYING @ IF 1 TICK +!  SPEED @ WAITS @ 1+ * TICK @ > 0= IF NEXTROW THEN THEN ;
: FRAMES  ( -- n ) 120000 BPM @ / ; \ in one tick
CREATE HEARD 128 ALLOT              \ position of each queued buffer, or -1
CREATE SNAPS 4096 ALLOT             \ the voices as each queued buffer starts
VARIABLE BEAT
: SNAPPED ( buffer voice -- a ) \ position, end, loop, volume, sample
  32 * SWAP 128 * + SNAPS + ;
SNAPS 1024 ZERO
: SNAP    QHEAD @ V# @ SNAPPED >R
  V @ @ R@ !  V @ 16 + @ R@ 4 + !  V @ 20 + @ R@ 8 + !
  NOWVOL R@ 12 + !  INS @ R> 16 + ! ;
: RENDER  \ one tick of sound into SLOT
  PLAYING @ IF FIRST THEN  ['] SETVOICE VOICES4  ['] SNAP VOICES4  1 BEAT +!
  PLAYING @ IF ORD @ 64 * ROW @ + ELSE -1 THEN  QHEAD @ 4 * HEARD + !
  SLOT FRAMES ZERO  4 FOR SLOT FRAMES R@ 1- 128 * VOICES + MIX NEXT
  ADVANCE ;

\ --- without a card: voices take turns on the speaker ---
VARIABLE LASTPIT   VARIABLE TURN   VARIABLE TONE
: AUDIBLE? ( -- f ) V @ @ V @ 16 + @ <  V @ 20 + @ OR  NOWVOL 4 > AND ;
: SPEAK
  0 4 FOR DUP 0= IF
    TURN @ 1+ 3 AND DUP TURN ! VOICE AUDIBLE? IF DROP NOWPER 689 * 64 / THEN
  THEN NEXT
  DUP TONE @ = IF DROP ELSE DUP TONE ! SPK THEN ;
: TICKLEN ( -- pit ) 2982955 BPM @ 50 MAX / ;
: DUE?    ( -- f )
  LASTPIT @ PIT - 65535 AND TICKLEN < IF 0 ELSE
  LASTPIT @ TICKLEN - 65535 AND LASTPIT ! -1 THEN ;

: PUMP    \ call often
  NABM @ IF BEGIN QUEUED 6 < WHILE RENDER FRAMES SUBMIT REPEAT
  ELSE DUE? IF RENDER SPEAK THEN THEN ;
: QUIET   PCM-STOP 0 SPK 0 TONE ! ;
: HALT    0 PLAYING ! HUSHED ;
: PLAY    ( order row mode -- )
  HUSHED PLAYING ! ROW ! ORD ! 0 TICK ! 0 WAITS ! -1 NXORD ! ;

\ --- files ---
CREATE FNAME 100 ALLOT   VARIABLE FNAME#   CREATE ANSWER 100 ALLOT
: >FNAME  ( a u -- ) 99 MIN DUP FNAME# ! FNAME SWAP MOVE ;
: MOD?    ( a u -- f )
  1084 < IF DROP 0 EXIT THEN 1080 +
  DUP S" M.K." SAME? OVER S" M!K!" SAME? OR SWAP S" FLT4" SAME? OR ;
: LOADMOD \ FNAME; nothing changes if it fails
  FNAME FNAME# @ RESOLVE FETCH
  2DUP MOD? 0= IF S" NOT A 4 CHANNEL MOD" ERROR THEN
  HALT OVER HDR 1084 BMOVE  PATS 32768 ZERO
  1084 - SWAP 1084 + SWAP           \ patterns, then samples
  LASTPAT 1+ 1024 * OVER MIN >R
  OVER PATS R@ BMOVE  SWAP R@ + SWAP R> -
  SMPS 1048576 ZERO  SMPS SWAP BMOVE  LAYOUT 6 SPEED ! 125 BPM ! ;
: SAVEMOD \ the data is built in OUT, clear of BUF
  HDR OUT 1084 BMOVE  LASTPAT 1+ 1024 * >R
  PATS OUT 1084 + R@ BMOVE  31 SADR 31 SLEN + SMPS - DUP
  SMPS OUT 1084 + R@ + ROT BMOVE
  OUT SWAP R> + 1084 + FNAME FNAME# @ WRITE-FILE ;

\ --- screen ---
\ 0 title  1 status  2 order  3 meters  4-7 scopes  9-22 pattern  23-24 keys;
\ samples from x = 57
VARIABLE VORD   VARIABLE VROW   VARIABLE COL   \ shown position, cursor 0..23
VARIABLE SEL    VARIABLE OCT                   \ instrument, octave 0..1
VARIABLE DCH    VARIABLE DROW   VARIABLE BACK#  \ cell being drawn, background
VARIABLE DIM    VARIABLE SHOWN                 \ colour of empty cells
: PATNOW  ( -- n ) VORD @ ORDER C@ 127 AND ;
: INK     ( attr -- ) ATTR ! ;
: PTYPE   ( a u -- ) FOR COUNT DUP 32 < IF DROP 32 THEN PUT NEXT DROP ;
: PADTO   ( pos -- ) BEGIN POS @ OVER < WHILE 32 PUT REPEAT DROP ;
: PUTS    ( c n -- ) FOR DUP PUT NEXT DROP ;
: HX      ( n -- ) 15 AND DUP 10 < IF 48 ELSE 55 THEN + PUT ;
: H2      ( n -- ) DUP 4 RSHIFT HX HX ;
: D2      ( n -- ) 10 /MOD 10 MOD HX HX ;
: D3      ( n -- ) DUP 100 / HX D2 ;
: DN      ( n -- ) 10 U/MOD ?DUP IF RECURSE THEN HX ;
: HUE     ( chan -- attr ) S" JKNM" DROP + C@ 64 - ;   \ green cyan yellow pink
: BARLINE BACK# @ 8 + INK 179 PUT ;

\ --- pattern ---
: FIELD   ( colour f -- ) \ the cursor shows while editing
  DCH @ 6 * + COL @ =  DROW @ VROW @ = AND  PLAYING @ 0= AND
  IF DROP 112 ELSE BACK# @ + THEN INK ;
: GAP     BACK# @ INK 32 PUT ;
: .NOTE   ( period -- )
  ?DUP 0= IF DIM @ 0 FIELD 250 3 PUTS ELSE
  15 0 FIELD NOTE# 12 /MOD SWAP 2*
  S" C-C#D-D#E-F-F#G-G#A-A#B-" DROP + 2 PTYPE 1+ HX THEN ;
: NIB     ( n colour f -- ) \ a hex digit, or a dot unless SHOWN
  SHOWN @ IF FIELD HX ELSE NIP DIM @ SWAP FIELD DROP 250 PUT THEN ;
: .CELL   ( a -- )
  DUP BE@ 4095 AND .NOTE GAP
  DUP C@ 240 AND OVER 2 + C@ 4 RSHIFT OR DUP SHOWN !
  DUP 4 RSHIFT 11 1 NIB  11 2 NIB GAP
  DUP 2 + C@ 15 AND SWAP 3 + C@  2DUP OR SHOWN !
  SWAP 14 3 NIB  DUP 4 RSHIFT 13 4 NIB  13 5 NIB GAP ;
: .ROW    ( y -- )
  DUP 0 SWAP AT  VROW @ + 15 - DUP DROW !  0 BACK# ! 8 DIM !
  DUP VROW @ = IF 16 BACK# ! 7 DIM ! THEN
  0 64 WITHIN IF
    DROW @ 3 AND IF 8 ELSE DROW @ 15 AND IF 7 ELSE 14 THEN THEN
    BACK# @ IF DROP 31 THEN INK DROW @ D2 32 PUT BARLINE
    4 FOR 4 R@ - DCH !  GAP DCH @ DROW @ PATNOW CELL .CELL BARLINE NEXT
  ELSE
    7 INK 32 3 PUTS BARLINE 4 FOR 32 12 PUTS BARLINE NEXT
  THEN 0 INK 32 PUT ;

\ --- meters and scopes, from what is being heard ---
CREATE SCOPE 64 ALLOT   CREATE SHAPE 64 ALLOT  \ 32 tops, 32 bottoms
CREATE TINT 32 ALLOT                           \ colour of each column
CREATE LEVELS 16 ALLOT  LEVELS 16 ERASE
VARIABLE CURVE                                 \ one of those two
VARIABLE SA   VARIABLE SE   VARIABLE SL   VARIABLE SV   VARIABLE PEAK#
CREATE BLOCKS 32 C, 223 C, 220 C, 219 C,
: SBYTE   ( a -- n ) C@ DUP 127 > IF 256 - THEN ;
: LIT?    ( y col -- 0|1 )
  CURVE @ + DUP C@ SWAP 32 + C@ 1+ WITHIN 1 AND ;
: BLOCK   ( y col -- c )
  2DUP LIT? >R SWAP 1+ SWAP LIT? 2* R> + BLOCKS + C@ ;
: POINT   ( -- n ) \ the next one, -128..127
  SA @ SE @ < 0= IF SL @ DUP 0= IF EXIT THEN NEGATE SA +! THEN
  SA @ SBYTE SV @ * 64 /  4 SA +! ;
: TRACE   ( voice -- ) \ fill SCOPE
  PLAYED SWAP SNAPPED DUP @ SA !  DUP 4 + @ SE !  DUP 8 + @ SL !  12 + @ SV !
  0 PEAK# !  POINT 127 SWAP - 5 RSHIFT
  12 FOR
    POINT DUP ABS PEAK# @ MAX PEAK# !
    127 SWAP - 5 RSHIFT  2DUP MIN SCOPE 12 R@ - + C!
    2DUP MAX SCOPE 44 R@ - + C!  NIP
  NEXT DROP ;
: .METER  ( voice -- )
  DUP 13 * 4 + 3 AT  DUP HUE INK 32 PUT DUP 1+ HX 32 PUT
  4 * LEVELS + DUP @ 5 - PEAK# @ MAX DUP ROT !  7 + 14 / 8 MIN
  8 FOR
    8 R@ - 2DUP > IF DUP 5 < IF 10 ELSE DUP 7 < IF 14 ELSE 12 THEN THEN ELSE 8 THEN
    INK DROP 254 PUT
  NEXT DROP 32 PUT ;
: .SCOPE  ( voice -- )
  DUP TRACE DUP .METER  SCOPE CURVE !
  PEAK# @ IF DUP HUE ELSE 8 THEN INK  13 * 4 +
  4 FOR DUP 8 R@ - AT  4 R@ - 2*
    12 FOR DUP 12 R@ - BLOCK PUT NEXT DROP
  NEXT DROP ;

\ --- samples ---
: SHAPE!  \ outline of the selected sample, 23 columns of 10 levels
  SHAPE 32 FOR 1 OVER C! 1+ NEXT DROP  SHAPE 32 + 32 ERASE
  SEL @ SLEN DUP 23 < IF DROP EXIT THEN
  23 / DUP 24 / 1 MAX SV !  SEL @ SADR SA !  SE !
  23 FOR
    127 -128 SA @
    BEGIN DUP SA @ SE @ + < WHILE
      DUP >R SBYTE SWAP OVER MAX >R MIN R> R> SV @ +
    REPEAT DROP
    127 SWAP - 10 * 8 RSHIFT SHAPE 23 R@ - + C!
    127 SWAP - 10 * 8 RSHIFT SHAPE 55 R@ - + C!
    SE @ SA +!
  NEXT ;
: HEAD    ( voice -- ) \ tint the column it is playing
  PLAYED OVER SNAPPED >R HUE
  R@ 16 + @ SEL @ =  R@ @ R@ 4 + @ < AND IF
    R@ @ SEL @ SADR -  SEL @ SLEN 23 / 1 MAX /  0 MAX 22 MIN TINT + C!
  ELSE DROP THEN R> DROP ;
: TINTS   \ green, the loop cyan, playing voices in their own colours
  SEL @ SLEN 23 / 1 MAX
  23 FOR
    23 R@ - OVER *  SEL @ LSTART SEL @ SENDS WITHIN  SEL @ LLEN 2 > AND
    IF 3 ELSE 2 THEN  TINT 23 R@ - + C!
  NEXT DROP
  4 FOR R@ 1- HEAD NEXT ;
: .SHAPE
  TINTS SHAPE CURVE !
  5 FOR
    57 20 R@ - AT  5 R@ - 2*
    23 FOR
      23 R@ - DUP TINT + C@ INK  OVER SWAP BLOCK
      DUP 32 = ATTR @ 8 > AND IF DROP 179 THEN PUT
    NEXT DROP
  NEXT ;
VARIABLE SMP#
: SOUNDS  ( sample -- attr | 0 ) \ colour of a voice playing it
  SMP# ! 0  4 FOR
    PLAYED R@ 1- SNAPPED DUP 16 + @ SMP# @ =  OVER @ ROT 4 + @ < AND
    IF DROP R@ 1- HUE THEN
  NEXT ;
: .SAMPLE ( y -- )
  DUP 57 SWAP AT  4 - SEL @ 5 - 1 MAX 22 MIN +
  DUP SOUNDS INK 254 PUT
  DUP SEL @ = IF 63 ELSE DUP SLEN IF 7 ELSE 8 THEN THEN INK
  DUP H2 32 PUT SMP 18 PTYPE 32 PUT ;
: LABEL   ( a u -- ) 7 INK PTYPE 15 INK ;
: .ABOUT  \ the selected sample
  57 14 AT 8 INK 196 PUT S"  Sample " LABEL SEL @ H2 32 PUT
  8 INK 196 1200 POS @ - PUTS
  57 20 AT S" Length " LABEL SEL @ SLEN DN S"  Vol " LABEL SEL @ SVOL DN 1680 PADTO
  57 21 AT S" Loop   " LABEL SEL @ LLEN 2 > IF
    SEL @ LSTART DN 43 PUT SEL @ LLEN DN ELSE S" off" PTYPE THEN 1760 PADTO
  57 22 AT S" Fine   " LABEL SEL @ SFINE DUP 0< IF 45 PUT NEGATE THEN DN 1840 PADTO ;

\ --- the whole screen ---
: .TITLE
  0 0 AT 30 INK S"  MOD TRACKER   " PTYPE 31 INK HDR 20 PTYPE S"    " PTYPE
  FNAME FNAME# @ 30 MIN PTYPE 70 PADTO
  PLAYING @ DUP 0= IF 79 INK S"    EDIT   " ELSE
    47 INK DUP 1 = IF S"    SONG   " ELSE S"  PATTERN  " THEN THEN PTYPE DROP ;
: .STATUS
  0 1 AT S"  Pos " LABEL VORD @ D3 S"  of " LABEL SONGLEN D3
  S"    Pattern " LABEL PATNOW D3  S"    Speed " LABEL SPEED @ D2
  S"    BPM " LABEL BPM @ D3  S"    Octave " LABEL OCT @ 1+ HX
  NABM @ IF S"    AC97" ELSE S"    speaker" THEN LABEL 160 PADTO ;
: .ORDERS
  0 2 AT S"  Order" LABEL  VORD @ 11 - 0 MAX
  24 FOR
    DUP SONGLEN < IF
      0 INK 32 PUT  DUP VORD @ = IF 112 ELSE 3 THEN INK DUP ORDER C@ 127 AND D2
    ELSE 0 INK 32 3 PUTS THEN 1+
  NEXT DROP 240 PADTO ;
: .GRID
  0 BACK# !
  5 FOR
    0 R@ 2 + AT 32 3 PUTS BARLINE
    4 FOR 12 POS +! BARLINE NEXT 32 PUT
  NEXT
  0 8 AT 8 INK 196 3 PUTS 197 PUT 4 FOR 196 12 PUTS 197 PUT NEXT 32 PUT
  57 3 AT 196 PUT S"  Samples " LABEL 8 INK 196 13 PUTS ;
: KEYS    ( a u -- ) \ ~ switches the colour
  7 INK FOR COUNT DUP 126 = IF DROP ATTR @ 9 XOR INK ELSE PUT THEN NEXT DROP ;
: .KEYS
  0 23 AT
  S"  ~Space~ play  ~Enter~ pattern ~F5~ song ~F3~ load ~F4~ save ~Esc~ quit ~F1 F2~ octave" KEYS
  1920 PADTO
  S"  ~ZSX.. Q2W..~ notes ~Del~ clear ~[ ]~ sample ~- =~ pos ~< >~ pattern ~; '~ length" KEYS
  2000 PADTO ;
VARIABLE SHAPED                     \ sample outlined in SHAPE
: DRAW
  208 15 CRTC 7 14 CRTC             \ cursor off the screen; KEY brings it back
  .TITLE .STATUS .ORDERS .GRID
  14 FOR R@ 8 + .ROW NEXT  10 FOR R@ 3 + .SAMPLE NEXT
  PLAYING @ 0= SEL @ SHAPED @ = 0= OR IF SHAPE! SEL @ SHAPED ! THEN
  .ABOUT .KEYS 0 2 AT ;
VARIABLE FRAME#
: ANIMATE \ once for each tick heard
  NABM @ IF PLAYED ELSE BEAT @ THEN DUP FRAME# @ = IF DROP EXIT THEN FRAME# !
  4 FOR 4 R@ - .SCOPE NEXT .SHAPE ;


\ --- editing ---
VARIABLE KC   VARIABLE DONE
: K=      ( c -- f ) KC @ = ;
: CURCELL  ( -- cell ) COL @ 6 / VROW @ PATNOW CELL ;
: DOWN    ( n -- ) VROW @ + 63 AND VROW ! ;
: RIGHT   ( n -- ) COL @ + 24 + 24 MOD COL ! ;
: NIBBLE! ( n a high? -- )
  IF SWAP 4 LSHIFT OVER C@ 15 AND ELSE SWAP OVER C@ 240 AND THEN OR SWAP C! ;
: JAM     ( period -- ) \ hear a note while editing
  COL @ 6 / VOICE  PER ! SEL @ INS !  SEL @ SVOL VOL !  0 FX ! 0 PARM ! TRIGGER ;
: PIANO   ( c -- i | -1 ) \ key to semitone
  UPC 24 FOR
    DUP S" ZSXDCVGBHNJMQ2W3ER5T6Y7U" DROP 24 R@ - + C@ = IF
      DROP 24 R> - EXIT
    THEN
  NEXT DROP -1 ;
: EDITNOTE
  KC @ PIANO DUP 0< IF DROP EXIT THEN
  OCT @ 12 * + 35 MIN PERIOD#  DUP JAM
  DUP 8 RSHIFT SEL @ 240 AND OR CURCELL C!  CURCELL 1+ C!
  SEL @ 15 AND CURCELL 2 + -1 NIBBLE!  1 DOWN ;
: EDITHEX ( field -- )
  KC @ DIGIT DUP 16 U< 0= IF 2DROP EXIT THEN SWAP
  DUP 1 = IF OVER 1 AND CURCELL -1 NIBBLE! THEN
  DUP 2 = IF OVER CURCELL 2 + -1 NIBBLE! THEN
  DUP 3 = IF OVER CURCELL 2 + 0 NIBBLE! THEN
  DUP 4 = IF OVER CURCELL 3 + -1 NIBBLE! THEN
      5 = IF DUP CURCELL 3 + 0 NIBBLE! THEN DROP 1 DOWN ;
: CLEAR
  COL @ 6 MOD 3 < IF 0 CURCELL C! 0 CURCELL 1+ C! 0 CURCELL 2 + -1 NIBBLE!
  ELSE 0 CURCELL 2 + 0 NIBBLE! 0 CURCELL 3 + C! THEN 1 DOWN ;
: ASK-NAME ( prompt u -- f ) \ an empty answer keeps the name
  QUIET HALT 0 24 AT 7 ATTR ! POS @ 79 BLANKS PTYPE
  FNAME FNAME# @ PTYPE S" ] " PTYPE
  KEY DUP 27 = IF DROP 0 EXIT THEN UNGET !
  ANSWER 60 ACCEPT ?DUP IF ANSWER SWAP >FNAME THEN -1 ;
: TRYFILE ( xt -- ) CATCH IF 0 24 AT S"  Press any key" PTYPE KEY DROP THEN ;
: SHOW-AT ( order -- ) SONGLEN 1- MIN 0 MAX VORD ! 0 VROW ! ;
: PLAY-AT ( mode -- ) VORD @ VROW @ ROT PLAY ;
: SETPAT  ( n -- ) PATNOW + 0 MAX 127 MIN VORD @ ORDER C! ;
: SETLEN  ( n -- ) SONGLEN + 1 MAX 127 MIN HDR 950 + C!  VORD @ SHOW-AT ;
: EDITKEY \ keys that work while stopped
  200 K= IF -1 DOWN THEN   208 K= IF 1 DOWN THEN
  201 K= IF -16 DOWN THEN  209 K= IF 16 DOWN THEN
  203 K= IF -1 RIGHT THEN  205 K= IF 1 RIGHT THEN
  9 K= IF 6 RIGHT THEN
  199 K= IF 0 VROW ! THEN  207 K= IF 63 VROW ! THEN
  45 K= IF VORD @ 1- SHOW-AT THEN  61 K= IF VORD @ 1+ SHOW-AT THEN
  60 K= IF -1 SETPAT THEN  62 K= IF 1 SETPAT THEN
  59 K= IF -1 SETLEN THEN  39 K= IF 1 SETLEN THEN
  211 K= 8 K= OR IF CLEAR THEN
  KC @ 48 123 WITHIN IF COL @ 6 MOD ?DUP IF EDITHEX ELSE EDITNOTE THEN THEN ;
: HANDLE  ( c -- )
  KC !
  27 K= IF -1 DONE ! THEN
  32 K= IF PLAYING @ IF HALT ELSE 1 PLAY-AT THEN EXIT THEN
  13 K= IF 0 VROW ! 2 PLAY-AT THEN
  191 K= IF 0 SHOW-AT 6 SPEED ! 125 BPM ! 1 PLAY-AT THEN
  187 K= IF 0 OCT ! THEN  188 K= IF 1 OCT ! THEN
  91 K= IF SEL @ 1- 1 MAX SEL ! EXIT THEN
  93 K= IF SEL @ 1+ 31 MIN SEL ! EXIT THEN
  189 K= IF S"  Load [" ASK-NAME IF ['] LOADMOD TRYFILE 0 SHOW-AT THEN THEN
  190 K= IF S"  Save as [" ASK-NAME IF ['] SAVEMOD TRYFILE THEN THEN
  PLAYING @ 0= IF EDITKEY THEN ;
: FOLLOW  ( -- f ) \ move the view to what is being heard
  PLAYING @ 0= IF 0 EXIT THEN
  PLAYED 4 * HEARD + @ DUP 0< IF DROP 0 EXIT THEN
  64 /MOD OVER VROW @ = OVER VORD @ = AND IF 2DROP 0 EXIT THEN
  VORD ! VROW ! -1 ;
: SESSION
  BEGIN
    PUMP  FOLLOW  INKEY ?DUP IF HANDLE DROP -1 THEN  IF DRAW THEN  ANIMATE
  DONE @ UNTIL ;
: TRACKER \ edit and play what is loaded; Ctrl-C leaves it silent too
  0 ECHO !  SOUND-INIT DROP  QUIET HALT
  0 DONE ! 0 VORD ! 0 VROW ! 0 COL ! 1 SEL ! 1 OCT !
  SPEED @ 0= IF 6 SPEED ! 125 BPM ! THEN  PIT LASTPIT !
  DRAW ['] SESSION CATCH
  HALT QUIET  7 ATTR ! PAGE 1 ECHO ! THROW ;
: TRACK   ( "name" -- ) PARSE-NAME >FNAME LOADMOD TRACKER ;
