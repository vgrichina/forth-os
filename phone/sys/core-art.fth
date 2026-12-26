INCLUDE /sys/vga.fth
VARIABLE MX   VARIABLE MY   VARIABLE MBTN   VARIABLE CHR       \ for mouse.fth
: KEY-EVENT ( event -- ) \ a scancode, or 256 + a character
  ?DUP IF DUP 256 < IF SCAN ELSE 255 AND THEN ?DUP IF CHR ! THEN THEN ;
INCLUDE /sys/mouse.fth
\ --- from disk/guide.fth: pixels, boxes, round things, letters ---
INCLUDE /sys/orb-art.fth
HEX C00000 CONSTANT BACK                 \ 640 x 480: all is drawn here, SHOW puts it on the screen
D2C000 CONSTANT BODY                 \ 440 x 1000: the text of a chapter, to scroll through
DECIMAL
184 CONSTANT IX   70 CONSTANT IY   440 CONSTANT IW   150 CONSTANT IH   \ a chapter's picture
358 CONSTANT DH                      \ a demo has IX IY IW DH
VARIABLE I#                          \ the one of many being drawn
VARIABLE SD                          \ how many of them

\ --- pixels: into BACK, or into BODY, inside a clip ---
: ON-BACK  ( -- ) BACK CANVAS ! 640 PITCH ! 640 CW ! 480 CH ! NO-CLIP ;
: ON-BODY  ( -- ) BODY CANVAS ! 440 PITCH ! 440 CW ! 1000 CH ! NO-CLIP ;
HEX D2C000 CONSTANT MID DECIMAL                  \ 640 x 480: BACK with what the panels say; each frame starts from it
: ON-MID   ( -- ) MID CANVAS ! 640 PITCH ! 640 CW ! 480 CH ! NO-CLIP ;
: ON-LFB   ( -- ) LFB @ CANVAS ! 640 PITCH ! 640 CW ! 480 CH ! NO-CLIP ;
\ the backdrop, once, into BACK: a gradient, a grid that fades upward, stars
: GRADIENT ( -- ) 480 FOR 480 R@ - >R  0 R@ PX 640  N-BG2 N-BG R> 256 * 480 / MIX  FILLC NEXT ;
: GRID     ( -- ) 15 FOR 0 R@ 32 * 640 1  N-GRID N-BG R@ 17 * MIX RECT NEXT
  20 FOR R@ 32 * 0 1 480 N-GRID N-BG 90 MIX RECT NEXT ;
: STARS    ( -- ) 7 SEED2 !  120 FOR  N-TEXT N-BG 30 RND 20 + MIX  640 RND 480 RND PLOT NEXT ;
: HUD      ( -- ) \ rings and ticks around the core
  170 236 116 N-CYAN N-BG 50 MIX CIRCLE  170 236 138 N-CYAN N-BG 30 MIX CIRCLE
  32 FOR R@ 2* DUP COS 127 * 256 / 170 + SWAP SIN 127 * 256 / 236 + 2 2 N-CYAN N-BG 90 MIX RECT NEXT ;
: BUILD-BACK ( -- ) ON-BACK GRADIENT GRID STARS HUD
  S" CORE//ASSIST" 16 10 N-CYAN 24 GLOW-TXT  S" voice  >  claude  >  forth" 18 40 N-DIM 12 TXT
  332 56 292 84 N-CYAN N-BG 150 MIX PANEL     S" TRANSCRIPT" 346 60 N-CYAN 12 TXT
  332 148 292 140 N-VIOLET N-BG 150 MIX PANEL S" CORE LOG" 346 152 N-VIOLET 12 TXT
  332 296 292 124 N-GREEN N-BG 150 MIX PANEL  S" RESPONSE" 346 300 N-GREEN 12 TXT ;

VARIABLE NBX   VARIABLE NBY   VARIABLE NBW   VARIABLE NBH   VARIABLE NBC
: NBUTTON  ( a u x y w h c -- ) NBC ! NBH ! NBW ! NBY ! NBX !
  NBX @ 1- NBY @ 1- NBW @ 2 + NBH @ 2 + 7 NBC @ N-BG 170 MIX RRECT
  NBX @ 1+ NBY @ 1+ NBW @ 2 - NBH @ 2 - 6 N-PANEL RRECT
  NBX @ NBW @ NBY @ NBH @ 16 - 2 / + NBC @ 16 CTR-TXT ;

\ --- the core, each frame, over MID ---
170 CONSTANT OX   236 CONSTANT OY
VARIABLE OC   VARIABLE ORR   VARIABLE LEVEL
: SWING    ( amp speed -- n ) NOW @ * 8 / SIN * 256 / ;
: HALO     ( -- ) 6 FOR OX OY ORR @ R@ 6 * + OC @ N-BG 7 R@ - 18 * MIX FDISC NEXT ;
: SPHERE   ( -- ) 6 FOR OX 6 R@ - ORR @ * 24 / -  OY 6 R@ - ORR @ * 24 / -  ORR @ R@ * 6 /
  N-TEXT OC @ 6 R@ - 36 * MIX FDISC NEXT ;
VARIABLE DNN   VARIABLE DRR   VARIABLE DSP   VARIABLE DSZ   VARIABLE DCC
: DOT-RING ( n r speed size c -- ) DCC ! DSZ ! DSP ! DRR ! DUP DNN !
  FOR R@ 64 * DNN @ / NOW @ DSP @ * 8 / +  DUP COS DRR @ * 256 / OX +  SWAP SIN DRR @ * 256 / OY +
    DSZ @ DCC @ FDISC NEXT ;
: RIPPLES  ( -- ) 3 FOR NOW @ 2* R@ 20 * + 60 MOD DUP >R ORR @ + 8 +  OX OY ROT  OC @ N-BG 240 R> 4 * - MIX  2 RING NEXT ;
: ORB      ( -- ) DOING @
  DUP 1 = IF DROP N-RED OC !  LEVEL @ 40 * 9000 / 40 MIN 50 + ORR !  HALO SPHERE
    OX OY ORR @ 34 + 4 8 SWING + N-RED 3 RING
    NOW @ 8 AND IF S" MIC ON" 146 118 N-RED TEXT THEN  LEVEL @ 3 * 4 / LEVEL ! EXIT THEN
  DUP 2 = OVER 3 = OR IF DROP N-VIOLET OC !  3 16 SWING 48 + ORR !  HALO SPHERE
    6 ORR @ 28 + 24 4 N-GOLD DOT-RING  10 ORR @ 46 + -12 2 N-VIOLET DOT-RING EXIT THEN
  4 = IF N-GREEN OC !  2 12 SWING 52 + ORR !  HALO SPHERE RIPPLES EXIT THEN
  N-CYAN OC !  5 4 SWING 54 + ORR !  HALO SPHERE  16 ORR @ 26 + 3 2 N-CYAN N-BG 150 MIX DOT-RING ;
VARIABLE WAS   VARIABLE TPX   VARIABLE TPY   VARIABLE TAPPED   VARIABLE WANT   VARIABLE CANCEL   VARIABLE LEAVING
VARIABLE HTX   VARIABLE HTY   VARIABLE HTW   VARIABLE HTH
: EVENTS   ( -- ) 8 FOR INPUT? 0= IF R> DROP EXIT THEN  CHR @ IF R> DROP EXIT THEN NEXT ;
: POLLED   ( -- ) EVENTS
  MBTN @ IF WAS @ 0= IF -1 WAS ! MX @ TPX ! MY @ TPY ! THEN EXIT THEN
  WAS @ IF 0 WAS ! -1 TAPPED ! THEN ;
: HIT?     ( x y w h -- f ) HTH ! HTW ! HTY ! HTX !  TPX @ HTX @ - HTW @ U<  TPY @ HTY @ - HTH @ U< AND ;
: ORB-HIT? ( -- f ) TPX @ OX - DUP *  TPY @ OY - DUP * +  10000 < ;
