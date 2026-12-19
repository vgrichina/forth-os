\ pak.fth: memory, the files in PAK0.PAK, the pictures of gfx.wad, and Quake's colors.
HEX
\ --- memory, as offsets from the base ---
\ The words of Quake are from 400000 on. The bootloader unpacks the PAK with the kernel:
800000  CONSTANT PAK
19E0000 CONSTANT HUNK                    \ TAKE takes from here, up to
2970000 CONSTANT HUNK-END                \ the sources, at 297F000
: FATAL    ( a u -- ) ERROR-HOOK ;
: PAK?     PAK @ 4B434150 = 0= IF S" no PAK" FATAL THEN ;  PAK?
VARIABLE HUNK>  HUNK HUNK> !
VARIABLE STAYS                           \ a new level takes from here again
: GRAB     ( n -- a ) \ zeros
  HUNK> @ SWAP 3 + -4 AND OVER +  DUP HUNK-END U< 0= IF S" hunk full" FATAL THEN HUNK> !
  HUNK> @ OVER - 2DUP 0 FILL DROP ;

: PAK-SUM  ( -- n ) \ of all whole cells: did the bootloader unpack it well? See test/quakebox.js
  0 PAK 11D2CD3 2 RSHIFT FOR DUP @ ROT + SWAP 4 + NEXT DROP ;

\ --- what makes structures and tables ---
: CELL:    ( offset "name" -- offset' ) HEADER COMPILE LIT DUP , COMPILE + COMPILE EXIT 4 + ;
: CELLS:   ( offset n "name" -- offset' ) OVER HEADER COMPILE LIT , COMPILE + COMPILE EXIT 4 * + ;
: TABLE    ( n "name" -- ) CREATE HERE OVER 0 FILL ALLOT ;
: VECTOR   ( "name" -- ) C TABLE ;

: WORTH    ( a -- a' f ) \ a whole number there
  DUP C@ 2D = DUP >R IF 1+ THEN
  0 BEGIN OVER C@ 30 - DUP A U< WHILE SWAP A * + SWAP 1+ SWAP REPEAT DROP
  S>F R> IF FNEGATE THEN ;

\ --- files: 40 bytes each in the directory, a name that ends with 0, offset and size ---
: CALLED?  ( a u name -- f ) 2DUP + C@ IF 2DROP DROP 0 ELSE SWAP SAME? THEN ;
: FILE?    ( a u -- a size | 0 0 )
  PAK 4 + @ PAK +  PAK 8 + @ 6 RSHIFT FOR          ( a u entry )
    2 PICK 2 PICK 2 PICK CALLED? IF NIP NIP DUP 38 + @ PAK + SWAP 3C + @ R> DROP EXIT THEN
  40 + NEXT 2DROP DROP 0 0 ;
: FILE     ( a u -- a size ) 2DUP FILE? DUP IF 2SWAP 2DROP ELSE 2DROP TYPE S"  is not in the PAK" FATAL THEN ;

\ --- gfx.wad: 20 bytes for each, offset .. name ---
S" gfx.wad" FILE DROP CONSTANT GFX
: PIC      ( a u -- a ) \ width, height, then the pixels; FF is a hole. CONCHARS is only pixels
  GFX 8 + @ GFX +  GFX 4 + @ FOR
    2 PICK 2 PICK 2 PICK 10 + CALLED? IF NIP NIP @ GFX + R> DROP EXIT THEN
  20 + NEXT DROP TYPE S"  is not in gfx.wad" FATAL ;

\ --- colors: aabbggrr ---
400 TABLE SOLID                          \ for INKED of gpu.fth
400 TABLE SEE-THROUGH                          \ the same, but FF is a hole
\ The palette was made for the dark screens of 1996: a gamma of about 0.7, as GLQuake had, is
\ halfway between a color and its square root
: BRIGHTER ( c -- c' ) S>F DUP F# 255 F* FSQRT F+ F# 0.5 F* F>S ;
: COLORS!  ( -- )
  S" gfx/palette.lmp" FILE DROP 0 BEGIN DUP 100 < WHILE    ( from n )
    OVER DUP C@ BRIGHTER OVER 1+ C@ BRIGHTER 8 LSHIFT OR SWAP 2 + C@ BRIGHTER 10 LSHIFT OR FF000000 OR
    OVER 4 * 2DUP SOLID + ! SEE-THROUGH + !  1+ SWAP 3 + SWAP
  REPEAT 2DROP  0 SEE-THROUGH 3FC + ! ;
COLORS!
