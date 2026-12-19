\ gpu.fth: the graphics processor, an Adreno 418. DESIGN.md has the sources.
\ Needs rpm.fth, and files.fth for its microcode.
HEX

\ --- power and clocks ---
\ The RPM owns the rail (S2 and S3 of PMI8994) and the source of the core clock; two
\ power switches and the gates of the clocks are ours. Everything at the stock kernel's
\ lowest: corner 2, from which the RPM goes up to what the clock needs, and 180 MHz.
FD8C4000 PHYS CONSTANT GPU-CC
: GPU-SWITCH ( offset -- ok? ) \ wait states as in the kernel, then no more collapse
  GPU-CC + DUP @ FF000FF8 AND 282001 OR OVER !  DSB
  DUP @ -2 AND OVER ! DSB
  TICKS >R BEGIN DUP @ 80000000 AND  TICKS R@ - HZ 8 / U< 0= OR UNTIL R> DROP
  @ 80000000 AND 0= 0=  1 MS ;
: GPU-GATE  ( offset -- ) GPU-CC + DUP @ 1 OR SWAP ! DSB ;
: GPU-OPEN? ( offset -- f ) GPU-CC + @ 80000000 AND 0= ;
\ The GPU reaches memory through a unit of its own (SMMU) that the secure firmware
\ guards: no register of it, or of the bus interface next to it, can be touched before
\ the firmware has set it up. These are the calls that the stock kernel makes for it.
\ mov w0,w22; ldp w1,w2,[x23],#8; ldr w3,[x23],#4; ldr w4,[x23],#4; mov w5,wzr; mov w6,wzr;
\ 1: smc #0; cmp w0,#1 (interrupted); b.eq 1b; str w1,[x23,#-4]!; mov w22,w0   ( arg3 arg2 arg1 kinds function -- result error )
CODE SECURE-CALL 2A1603E0 28C10AE1 B84046E3 B84046E4 2A1F03E5 2A1F03E6 D4000003 7100041F 54FFFFC0 B81FCEE1 2A0003F6 ;
: SECURE    ( arg3 arg2 arg1 kinds function -- ok? )
  82000C00 OR SECURE-CALL OR 0= ;
\ Once after a reset: room for the firmware's own page tables. It keeps that RAM until
\ the next reset and a touch of it may be fatal, so it is where MAP maps nothing. That
\ is checked, and the entry that says so for these 2 MB notes that it is given away:
\ the CPU ignores the rest of an entry whose bit 0 is 0, and MAP clears it at a start.
1FF0F8 CONSTANT GIVEN
: UNMAPPED? ( -- f ) 1FE000 @ ORIGIN 1FF000 + 3 OR =  GIVEN 8 - @ GIVEN @ OR 1 AND 0= AND ;
: GIVE      ( -- ok? )
  GIVEN @ IF -1 EXIT THEN  UNMAPPED? 0= IF 0 EXIT THEN
  0 0 12C00000 2 5 SECURE 0= IF 0 EXIT THEN          \ the stock kernel's pool size
  0 0 0 1 82000C03 SECURE-CALL IF DROP 0 EXIT THEN    \ how much does it want?
  DUP 1- 200000 U< 0= IF DROP 0 EXIT THEN
  3E00000 GIVEN ! DSB
  0 SWAP 3E00000 23 4 SECURE ;
: GPU-POWER ( -- ok? )               \ once too, or a set-up under a running GPU resets the phone
  GIVEN @ 1000 AND IF -1 EXIT THEN
  SMPB 2 RPM[ 1 SWEN' RPM, 2 [ 4CHARS corn ] LITERAL RPM, ]RPM  2BF20 CLK2 1 RATE AND
  DUP IF DROP 34 GPU-SWITCH THEN                \ the part without its own rail
  DUP IF 28 GPU-GATE DROP 24 GPU-SWITCH THEN
  3C GPU-GATE  B0 GPU-GATE 1 MS  28 GPU-OPEN? 3C GPU-OPEN? AND AND
  DUP IF DROP GIVE THEN
  DUP IF DROP 0 0 12 2 2 SECURE THEN            \ set up unit 18
  DUP IF 1000 GIVEN +! THEN ;

\ --- the GPU's view of memory ---
\ The same addresses as ours, but only the 8 MB from 3400000: the screen and its own
\ memory. Anything else is a fault. One table of 1 MB entries, plain uncached memory.
FDB10000 PHYS CONSTANT SMMU
3BFC000 PHYS CONSTANT GPU-PAGES
: SMMU!     ( n offset -- ) SMMU + ! ;
: VIEW      ( first n -- ) \ megabytes
  FOR DUP R@ 1- + DUP 14 LSHIFT 30C02 OR SWAP 4 * GPU-PAGES + ! NEXT DROP ;
CREATE SMMU-SETUP   \ the buffers' sizes, from the device tree
  3 2000 , ,  3 204C , ,  1555 2060 , ,  0 2514 , ,  0 2540 , ,  10 256C , ,  0 20AC , ,
  120 215C , ,  120 220C , ,  10 22BC , ,  0 2314 , ,  0 2394 , ,  0 2414 , ,  1 2494 , ,
  0 2008 , ,  7 2600 , ,  0 2604 , ,  20 2608 , ,  20 260C , ,  C 2610 , ,  0 2614 , ,
  0 2618 , ,  0 261C , ,  10 2620 , ,  0 2624 , ,  0 2628 , ,  10 262C , ,
\ its context 0: off, faults cleared, kind 0 is uncached memory, the table, caches passed by
  0 8000 , ,  0 8004 , ,  0 8060 , ,  0 805C , ,  0 803C , ,  2 8038 , ,  0 8030 , ,
  0 8028 , ,  0 8034 , ,  70000000 8004 , ,
HERE SMMU-SETUP - 8 / CONSTANT #SMMU-SETUP
: SMMU-CLEAN? ( -- f ) SMMU 87F4 + @ 1 AND 0= ;
: GPU-VIEW  ( -- ok? )
  GPU-PAGES 4000 ERASE  34 8 VIEW DSB
  SMMU-SETUP #SMMU-SETUP FOR DUP 4 + @ OVER @ SMMU! 8 + NEXT DROP
  GPU-PAGES ORIGIN + 8020 SMMU!  DSB
  0 8610 SMMU!  0 87F0 SMMU!  ['] SMMU-CLEAN? RPM-WAIT  1043 8000 SMMU! DSB ;

\ --- registers, by number as in Mesa's and the kernel's lists ---
FDB00000 PHYS CONSTANT GPU
: GPU@      ( register -- n ) 4 * GPU + @ ;
: GPU!      ( n register -- ) 4 * GPU + ! ;
: GPU-SET   ( a n -- ) FOR DUP 4 + @ OVER @ GPU! 8 + NEXT DROP ; \ pairs of register, n

\ --- the command processor ---
\ It takes packets from a ring in memory: registers to set, or a command with arguments.
\ Everything the GPU uses is in memory that is not cached. Its addresses are physical:
\ see GPU-VIEW.
3B10000 PHYS CONSTANT GPU-RAM      \ the ring, 8000; then at
GPU-RAM 8000 + CONSTANT GPU-NOTE   \ 8000 what it tells us
GPU-RAM 10000 + CONSTANT GPU-CODE  \ 10000 microcode, until it is loaded
VARIABLE RING>                     \ the next cell to write
: >GPU      ( n -- ) RING> @ 4 * GPU-RAM + !  RING> @ 1+ 1FFF AND RING> ! ;
: GPU-REGS  ( n register -- ) SWAP 1- 10 LSHIFT OR >GPU ;     \ n values follow
: GPU-CMD   ( n command -- ) 8 LSHIFT SWAP 1- 10 LSHIFT OR C0000000 OR >GPU ;
: GPU-AT    ( a -- ) ORIGIN + >GPU ;
: GPU-GO    ( -- ) DSB RING> @ 205 GPU! ;
VARIABLE FENCE#                    \ it writes this number when it got that far
: FENCE     ( -- ) \ wait until it is idle, write the caches back, then the number
  1 FENCE# +!  1 26 GPU-CMD 0 >GPU  3 46 GPU-CMD 4 >GPU GPU-NOTE GPU-AT FENCE# @ >GPU GPU-GO ;
: GPU-IDLE? ( -- f ) GPU-NOTE @ FENCE# @ = ;
: GPU-SYNC  ( -- ok? ) FENCE ['] GPU-IDLE? RPM-WAIT ;

\ --- start ---
\ The kernel's values for this chip: bus limits, error reports, time limits, the cache
CREATE GPU-SETUP
  1 302A , ,  18181818 302C , ,  18 302D , ,  18181818 3030 , ,  18 3031 , ,  3 3049 , ,
  -1 17A , ,  10 21 , ,  10 2B , ,  1 23 , ,  A6FFFFFF 24 , ,  30 3E , ,  4000FFFF 2F , ,
  0 CC0 , ,  1 170 , ,  7 E8C , ,  FFFF0000 E83 , ,  FFFF0000 E84 , ,  2004000 22E , ,
  441 99 , ,  441 9A , ,
HERE GPU-SETUP - 8 / CONSTANT #GPU-SETUP
: SHADERS-ON? ( -- f ) 1B0 GPU@ 100000 AND ;
\ Its two processors' microcode, from the phone's own files, at GPU-CODE and + 4000
VARIABLE MICRO1#   VARIABLE MICRO2#   \ bytes
: MICROCODE ( -- ok? )
  MICRO1# @ 0= IF
    S" vendor/firmware/a420_pm4.fw" GPU-CODE 4000 LOAD-FILE
    S" vendor/firmware/a420_pfp.fw" GPU-CODE 4000 + 4000 LOAD-FILE
    2DUP MIN 1000 < IF 2DROP 0 EXIT THEN  MICRO2# ! MICRO1# !
  THEN -1 ;
VARIABLE MICRO                     \ the register that takes it
: GPU-TEACH ( a bytes register -- ) \ all but the first cell
  MICRO !  4 / 1- FOR 4 + DUP @ MICRO @ GPU! NEXT DROP ;
CREATE GPU-HELLO                   \ what the microcode wants to know first
  3F7 , 0 , 0 , 0 , 80 , 100 , 180 , 6600 , 150 , 14E , 154 , 1 , 0 , 0 , 20000000 , 0 , 0 ,
: GPU-START ( -- ok? )
  MICROCODE GPU-VIEW AND 0= IF 0 EXIT THEN
  1 22 GPU! 22 GPU@ DROP 0 22 GPU!  1 MS
  778000 98 GPU!  ['] SHADERS-ON? RPM-WAIT 0= IF 0 EXIT THEN
  GPU-SETUP #GPU-SETUP GPU-SET
  800000C 201 GPU!  GPU-RAM ORIGIN + 200 GPU!
  0 RING> !  0 FENCE# !  0 GPU-NOTE !
  0 225 GPU!  GPU-CODE MICRO1# @ 227 GPU-TEACH
  0 223 GPU!  GPU-CODE 4000 + MICRO2# @ 224 GPU-TEACH
  0 22D GPU!
  11 48 GPU-CMD GPU-HELLO 11 FOR DUP @ >GPU 4 + NEXT DROP
  GPU-SYNC ;

\ --- drawing ---
\ What Mesa's driver sends for a simple picture without depth: value, register. The
\ first three lines are its settings for the chip and the rest the pipeline: vertices
\ are 8 numbers in r0 and r1, the vertex shader leaves the place in r2 and passes r1 on,
\ and the pixel's shader leaves its color in r1.
CREATE PIPELINE
  0 C81 , ,  1E EC3 , ,  3A F03 , ,  1 D01 , ,  0 E42 , ,  7 E8C , ,  0 E80 , ,  3 E05 , ,
  6 CC5 , ,  0 CC6 , ,  40000 EC2 , ,  0 2001 , ,  0 20EF , ,  1D 21C3 , ,  0 21E5 , ,  1 21E6 , ,
  0 21E7 , ,  0 22D7 , ,  0 2380 , ,  10 2381 , ,  10 23A0 , ,
  800 207B , ,  1000 20A2 , ,  0 2004 , ,  E00 20F8 , ,  FFFF0000 20F9 , ,  0 2073 , ,  \ no multisampling, no tests
  0 2101 , ,  0 2106 , ,  0 2107 , ,  0 2120 , ,  FFFFFF 2121 , ,  0 210D , ,  C00000 20A0 , ,  8 20A1 , ,
  80000 2000 , ,  2000001 21C4 , ,  12 21C5 , ,  -1 21C6 , ,  F 20FB , ,  F000C00 20A4 , ,  0 20A7 , ,
  3 23DB , ,  28000240 23C0 , ,  FCFC0100 23C1 , ,  FFF3F3F0 23C2 , ,  FCFCFC00 23C3 , ,  FCFCFC 23C4 , ,
  1010042 23C5 , ,  17F423E 23C6 , ,  7E4200 23C7 , ,  7E4200 23C8 , ,  7E4200 23C9 , ,   \ where in the chip the two
  140010 22C0 , ,  5FF 22C1 , ,  1 22E5 , ,  200C00 22C4 , ,  8000042 22C5 , ,           \ shaders and their constants are
  10FC08 22C6 , ,  1E04 22C7 , ,  8080808 22D8 , ,  0 22E0 , ,  0 22E2 , ,  0 22E3 , ,  0 22E4 , ,
  1 22EF , ,  640802 22E8 , ,  8010003E 22E9 , ,  7E420000 22EA , ,  0 22EC , ,  0 22ED , ,  0 22EE , ,
  7E420000 230D , ,  7E420000 2334 , ,  7E420000 235B , ,
  1 2003 , ,  1000 20A3 , ,  1 2100 , ,  FC01 22F0 , ,
  FC 22F2 , ,  FC 22F3 , ,  FC 22F4 , ,  FC 22F5 , ,  FC 22F6 , ,  FC 22F7 , ,  FC 22F8 , ,
  42001004 2140 , ,  40400 2141 , ,
  82A0008 2200 , ,  FCFC0081 2201 , ,  0 2202 , ,  FC00 2203 , ,  0 2204 , ,             \ 2 x 4 numbers per vertex,
  64000DDF 228A , ,  24004BDF 228B , ,  \ bytes: -1..1 and 0..1
HERE PIPELINE - 8 / CONSTANT #PIPELINE
: GPU-SAY   ( n register -- ) 1 SWAP GPU-REGS >GPU ;

\ Shaders, hand assembled: two cells an instruction, the low half first. rN.x y z w are
\ numbers of a vertex or pixel, cN constants; (rpt3) does it for 4 registers in a row,
\ counting up those with (r). 20 cells each.
CREATE VERTEX-SHADER                 \ place = matrix, 4 columns in c0 to c3, * r0
  1000 , 50701B08 ,       \ (sy)(ss)(rpt3)mul.f r2.x, (r)c0.x, r0.x
  20081004 , 63808B08 ,   \ (rpt3)mad.f32 r2.x, (r)c1.x, r0.y, (r)r2.x
  20081008 , 63810B08 ,   \ (rpt3)mad.f32 r2.x, (r)c2.x, r0.z, (r)r2.x
  8100C , 40180B08 ,      \ (rpt3)add.f r2.x, (r)c3.x, (r)r2.x
  0 , 3000000 ,           \ end
CREATE COLOR-SHADER                  \ r0.xy says where in the triangle
  2000 , 57309B04 ,       \ (sy)(ss)(rpt3)bary.f (ei)r1.x, (r)0, r0.x
  0 , 3000000 ,           \ end
CREATE TEXTURE-SHADER
  2000 , 57309904 ,       \ (sy)(ss)(rpt1)bary.f (ei)r1.x, (r)0, r0.x
  0 , 500 ,               \ (rpt5)nop
  9 , A0C01F04 ,          \ sam (f32)(xyzw)r1.x, r1.x, s#0, t#0
  0 , 10000000 ,          \ (sy)nop: wait for it
  0 , 3000000 ,           \ end
GPU-RAM 9000 + CONSTANT SHADERS      \ three of 80 bytes; unused ones are nop
GPU-RAM 9800 + CONSTANT CORNERS      \ vertices of C bytes: x y z 7F, r g b FF, u v 0 FF
: STILL     ( -- ) 1 26 GPU-CMD 0 >GPU ;   \ wait until earlier pictures are done
: SHADER    ( a kind register -- )   \ tell where it is, and load it
  SWAP >R OVER ORIGIN + SWAP GPU-SAY  2 30 GPU-CMD R> >GPU GPU-AT ;
VARIABLE WHICH                        \ which bytes of a corner it uses
: PAINTED   ( a part -- )            \ use this pixel shader; needs the matrix again
  WHICH !  STILL  3 23DB GPU-SAY  28000240 23C0 GPU-SAY  17F423E 23C6 GPU-SAY
  SHADERS 620000 22E1 SHADER  720000 22EB SHADER ;
: COLORED   ( -- ) SHADERS 80 + 4 PAINTED ;
: TEXTURED  ( -- ) SHADERS 100 + 8 PAINTED ;

\ Numbers here are fixed point, 10000 is 1, and the GPU wants IEEE ones
: FLOAT     ( n -- f )
  DUP 0= IF EXIT THEN  DUP 80000000 AND SWAP ABS 8E
  BEGIN OVER 0< 0= WHILE 1- SWAP 2* SWAP REPEAT
  17 LSHIFT SWAP 2* 9 RSHIFT OR OR ;
40 BUFFER MATRIX                     \ 4 columns of x y z w
: >MATRIX   ( -- ) 12 30 GPU-CMD 1200000 >GPU 1 >GPU  MATRIX 10 FOR DUP @ FLOAT >GPU 4 + NEXT DROP ;
: UNTURNED  ( -- ) MATRIX 40 ERASE  MATRIX 4 FOR 10000 OVER ! 14 + NEXT DROP ;

\ Where to draw: its physical address, bytes a line (a multiple of 20), kind of pixel
VARIABLE ONTO  VARIABLE PITCH  VARIABLE PIXELS
: MIDDLE    ( pixels register -- ) SWAP F LSHIFT FLOAT SWAP 2DUP GPU-SAY 1+ GPU-SAY ;
: CANVAS    ( width height -- )      \ all settings, once for many pictures
  1 3B GPU-CMD 1000 >GPU  2 43 GPU-CMD 40000 >GPU 0 >GPU  STILL
  PIPELINE #PIPELINE FOR DUP 4 + @ OVER @ GPU-SAY 8 + NEXT DROP
  0 8 FOR DUP 2142 R@ + 1- GPU-SAY DUP 214A R@ + 1- GPU-SAY NEXT DROP
  2DUP 200A MIDDLE 2008 MIDDLE  0 200C GPU-SAY  0 200D GPU-SAY
  10 LSHIFT OR DUP CE0 GPU-SAY  10001 -  DUP 207D GPU-SAY 209C GPU-SAY  0 207C GPU-SAY  0 209D GPU-SAY
  PIXELS @ PITCH @ A LSHIFT OR 20A5 GPU-SAY  ONTO @ 20A6 GPU-SAY  PIXELS @ 3F AND C LSHIFT 4 OR 22F1 GPU-SAY
  COLORED UNTURNED ;
\ A list of triangles: 3 corners each of C bytes, signed x y z 7F, then r g b FF, then
\ u v 0 FF: 7F is 1, the panel's edge; FF is 1 for colors and places in a texture. It has
\ to be where the GPU can see it, see VIEW. COLORED takes r g b, TEXTURE u v.
: CORNERS-AT ( a settings -- ) >GPU ORIGIN + >GPU 600 >GPU 1 >GPU ;
: TRIANGLES ( a corners -- )         \ all of CORNERS-AT each time, or the second one hangs
  >MATRIX  0 E8A GPU-SAY 12 E8B GPU-SAY  SWAP
  8 220A GPU-REGS  DUP 80603 CORNERS-AT  WHICH @ + 603 CORNERS-AT
  3 38 GPU-CMD 84 >GPU 1 >GPU >GPU  STILL ;
: BACKS     ( f -- ) IF 100000 ELSE 100002 THEN 2078 GPU-SAY ;  \ draw those turned away?
: SHADERS!  ( -- ) SHADERS 180 ERASE
  VERTEX-SHADER SHADERS 28 MOVE  COLOR-SHADER SHADERS 80 + 10 MOVE
  TEXTURE-SHADER SHADERS 100 + 28 MOVE ;
: TEXTURE   ( a width height -- )    \ 4 bytes a pixel, without gaps; smoothed and repeated
  TEXTURED                           \ it would forget an earlier texture
  6 30 GPU-CMD 900000 >GPU 0 >GPU  A >GPU 2010 >GPU  0 >GPU 0 >GPU       \ 2 samplers
  A 30 GPU-CMD 500000 >GPU 1 >GPU  27006880 >GPU  OVER F LSHIFT OR >GPU
  B LSHIFT >GPU 0 >GPU GPU-AT 0 >GPU 0 >GPU 0 >GPU ;

\ --- pictures for the panel ---
\ The panel's pipe reads our pictures instead of the console's, 1088 pixels of 3 bytes a
\ line as the GPU wants multiples of 16; 14 is the address, 24 the stride, 34 the order
\ of red, green and blue. Nothing else changes, and OWN puts it back.
10000000 CONSTANT PICTURES           \ physical, two of 800000 bytes; the CPU has no view
VARIABLE PANEL-PIPE                  \ the one that reads the console's picture
: FIND-PIPE ( -- ) 5000 15000 25000 3 FOR MDP + DUP 14 + @ PHYS FB @ = IF PANEL-PIPE ! ELSE DROP THEN NEXT ;
FIND-PIPE
VARIABLE FRONT                       \ which is free
: FLIP      ( physical stride order -- )
  BEGIN SENDING? WHILE REPEAT
  PANEL-PIPE @ 34 + !  PANEL-PIPE @ 24 + !  PANEL-PIPE @ 14 + !  SEND ;
: SWITCH-OVER ( -- )                 \ show what is done, then draw on the other
  ONTO @ CC0 10002 FLIP  FRONT @ 800000 XOR DUP FRONT !  PICTURES + DUP ONTO ! 20A6 GPU-SAY ;
: NEXT-SHOWN ( -- ok? ) GPU-SYNC DUP IF SWITCH-OVER THEN ;
: OWN       ( xt -- )                \ run it with the panel ours, whatever happens
  1 BUSY !  BEGIN SENDING? WHILE REPEAT
  PANEL-PIPE @ 14 + @ >R PANEL-PIPE @ 24 + @ >R PANEL-PIPE @ 34 + @ >R
  CATCH  R> R> SWAP R> ROT ROT FLIP  ALL-CHANGED 0 BUSY !  THROW ;
CREATE WHOLE                         \ two triangles that fill the panel, see CLEAR
  7F008181 , 7F007F81 , 7F00817F ,  7F00817F , 7F007F81 , 7F007F7F ,
GPU-RAM 9F00 + CONSTANT FILLING
: CLEAR     ( rrggbb -- )            \ fill all; afterwards it is COLORED and UNTURNED
  >R R@ FF AND 10 LSHIFT  R@ FF00 AND OR  R> 10 RSHIFT FF AND OR FF000000 OR
  6 FOR R@ 1- 4 * WHOLE + @  R@ 1- C * FILLING + 2DUP ! NIP OVER SWAP 4 + ! NEXT DROP
  -1 BACKS  COLORED UNTURNED  FILLING 6 TRIANGLES ;
\ So a picture is: CLEAR; MATRIX, COLORED or TEXTURE, TRIANGLES, as often as needed; then
\ NEXT-SHOWN. All inside a word that OWN runs, after GPU-OPEN.
: GPU-OPEN  ( -- ok? )               \ also after a hang
  GPU-POWER IF GPU-START ELSE 0 THEN 0= IF 0 EXIT THEN
  100 10 VIEW DSB  SHADERS!  0 FRONT !  PICTURES ONTO !  CC0 PITCH !  19 PIXELS !
  438 780 CANVAS  -1 ;

\ --- demo: a cube ---
\ The GPU draws one picture while the display takes the other from memory.
: F*        ( a b -- a*b ) 2DUP XOR >R  ABS SWAP ABS UM* 10 LSHIFT SWAP 10 RSHIFT OR  R> 0< IF NEGATE THEN ;
: SIN       ( angle -- n )           \ 10000 is a turn; good to 0.1 %
  FFFF AND DUP 8000 AND IF 10000 - THEN 2*  DUP ABS 10000 SWAP - F* 4 *
  DUP DUP ABS F* OVER - 399A F* + ;
: COS       ( angle -- n ) 4000 + SIN ;
VARIABLE COLUMN>
: COLUMN!   ( x y z -- )             \ for the panel on its side, top to the left; 4 away
  COLUMN> @ C + !  -2 * COLUMN> @ !  12000 F* COLUMN> @ 4 + !  0 COLUMN> @ 8 + !  10 COLUMN> +! ;
VARIABLE ANGLE
: TURNED    ( -- )                   \ around y, then around x at 5/8 of the speed
  MATRIX COLUMN> !
  ANGLE @ COS  ANGLE @ 5 * 8 / SIN ANGLE @ SIN F*  ANGLE @ 5 * 8 / COS ANGLE @ SIN F* NEGATE  COLUMN!
  0  ANGLE @ 5 * 8 / COS  ANGLE @ 5 * 8 / SIN  COLUMN!
  ANGLE @ SIN  ANGLE @ 5 * 8 / SIN ANGLE @ COS F* NEGATE  ANGLE @ 5 * 8 / COS ANGLE @ COS F*  COLUMN!
  0 0 40000 COLUMN! ;
VARIABLE AT>                         \ the next corner
VARIABLE AXIS  VARIABLE SIDE
: PUT-AT    ( n axis -- ) 3 MOD AT> @ + SWAP 7F * SWAP C! ;
: CORNER    ( u v -- )               \ -1 or 1
  2DUP AXIS @ 2 + PUT-AT  SIDE @ * AXIS @ 1+ PUT-AT  SIDE @ AXIS @ PUT-AT  7F AT> @ 3 + C!
  0 > FF00 AND SWAP 0< FF AND OR FF000000 OR AT> @ 8 + !  C AT> +! ;
: FACE      ( axis side -- )
  SIDE ! AXIS !  -1 -1 CORNER 1 -1 CORNER -1 1 CORNER  -1 1 CORNER 1 -1 CORNER 1 1 CORNER ;
: CUBE-CORNERS ( -- ) 3 FOR R@ 1- DUP 1 FACE -1 FACE NEXT ;
: CORNER,   ( color uv x y -- )      \ of a flat picture: y is to the right, x up
  AT> @ 1+ C!  AT> @ C!  0 AT> @ 2 + C!  7F AT> @ 3 + C!  AT> @ 8 + !  AT> @ 4 + !  C AT> +! ;
: CORNERS!  ( -- ) CORNERS AT> !     \ 0: background, 6: frame rate, C: cube
  603010 0 81 81 CORNER,  302060 0 81 7F CORNER,  100808 0 7F 81 CORNER,
  100808 0 7F 81 CORNER,  302060 0 81 7F CORNER,  201008 0 7F 7F CORNER,
  0 FF00 86 E0 CORNER,  0 FFFF 86 20 CORNER,  0 0 94 E0 CORNER,
  0 0 94 E0 CORNER,  0 FFFF 86 20 CORNER,  0 FF 94 20 CORNER,  CUBE-CORNERS ;
GPU-RAM 30000 + CONSTANT SKIN        \ 40 x 40 pixels
GPU-RAM 34000 + CONSTANT RATE-SIGN   \ 40 x 10
VARIABLE GLYPH>
: GLYPH     ( char a -- ) GLYPH> !  10 * FONT +
  10 FOR DUP C@ 8 FOR DUP 80 AND IF FFFFFFFF GLYPH> @ ! THEN 2* 4 GLYPH> +! NEXT DROP 1+ E0 GLYPH> +! NEXT DROP ;
: LETTERS   ( a u at -- ) SWAP FOR >R COUNT R@ GLYPH R> 20 + NEXT 2DROP ;
: SKIN!     ( -- )
  SKIN 40 FOR 40 FOR  R@ 1- 4 *  OVER SKIN - 8 RSHIFT 2* XOR 3F AND 2* 80 +
    DUP 1 RSHIFT 8 LSHIFT OR  OVER ! 4 + NEXT NEXT DROP
  S" FORTH OS" SKIN 800 + LETTERS  S" NEXUS 5X" SKIN 2000 + LETTERS ;
: SCENE     ( -- )                   \ one picture
  -1 BACKS  COLORED UNTURNED  CORNERS 6 TRIANGLES
  RATE-SIGN 40 10 TEXTURE  CORNERS 48 + 6 TRIANGLES
  0 BACKS  SKIN 40 40 TEXTURE  TURNED CORNERS 90 + 24 TRIANGLES ;
: DIGIT     ( n a -- n/10 a ) OVER A MOD 30 + OVER GLYPH  SWAP A / SWAP 20 - ;
: SIGN!     ( n -- )                 \ tenths of a picture a second
  RATE-SIGN 1000 ERASE  S"  FPS" RATE-SIGN 80 + LETTERS
  RATE-SIGN 60 + DIGIT  2E OVER GLYPH 20 - DIGIT OVER IF DIGIT THEN 2DROP ;
VARIABLE SHOWS  VARIABLE SECOND
VARIABLE ALL-SHOWN  VARIABLE ENOUGH   \ stop after so many, for tests; 0: at a key
: SPIN      ( -- )
  0 SHOWS !  0 ALL-SHOWN !  TICKS SECOND !
  BEGIN
    SCENE NEXT-SHOWN 0= IF ." The GPU hangs" CR EXIT THEN
    100 ANGLE +!  1 SHOWS +!  1 ALL-SHOWN +!
    TICKS SECOND @ - HZ > IF
      SHOWS @ A * HZ UM* TICKS SECOND @ - UM/MOD NIP SIGN!  0 SHOWS !  TICKS SECOND !
    THEN
  INKEY  ALL-SHOWN @ ENOUGH @ =  OR UNTIL ;
: CUBE-DEMO ( -- )                   \ until a key
  GPU-OPEN 0= IF ." The GPU does not start" CR EXIT THEN
  CORNERS! SKIN! RATE-SIGN 1000 ERASE  ['] SPIN OWN ;
