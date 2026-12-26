\ gpu.fth: the graphics processor, an Adreno 418. DESIGN.md has the sources.
\ Needs rpm.fth, and files.fth for its microcode. After NATIVE-ON it is 4 times as fast.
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
\ The same addresses as ours: only the 6 MB framebuffer (3400000..39FFFFF),
\ the 1 MB GPU scratch (3B00000..3BFFFFF) but for its last 20 KB, the 64 MB at 10000000, and WIDE-ROOM.
\ Those 20 KB are these tables themselves: the GPU cannot reach them, so nothing it runs can give it more.
\ 3A00000..3AFFFFF (eMMC DMA, USB DMA, Wi-Fi RAM, ADSP MDT) is UNMAPPED from GPU SMMU.
FDB10000 PHYS CONSTANT SMMU
3BFC000 PHYS CONSTANT GPU-PAGES     \ a cell for each megabyte; 1000 before it for megabyte 3B, a cell for each 1000
2A000000 PHYS CONSTANT WIDE-ROOM   4000000 CONSTANT WIDE-ROOM#      \ for the textures and buffers of webgl.fth
\ Reserve the last 4 MiB for WebGL colors. The CPU clears new targets
\ and otherwise only reads. Set to zero before GPU-OPEN for the old map.
VARIABLE GPU-CACHED-COLORS -1 GPU-CACHED-COLORS !
VARIABLE GPU-COLOR-MAPPED 0 GPU-COLOR-MAPPED !
400000 CONSTANT GPU-COLOR#
WIDE-ROOM WIDE-ROOM# + GPU-COLOR# - CONSTANT GPU-COLOR-AT
: GPU-COLOR-AREA ( -- a n )
  GPU-COLOR-MAPPED @ 0< IF GPU-COLOR-AT GPU-COLOR# ELSE 0 0 THEN ;
\ Discard old CPU cache lines after the GPU's writeback fence. CTR_EL0
\ gives the smallest data line size on this core. The span is nonempty.
\ GPU-COLOR-INVALIDATE ( a bytes -- )
CODE GPU-COLOR-INVALIDATE
  B84046E0 8B204280 8B364001 D53B0022 53104C42 52800083 1AC22063
  51000462 8A220000 D5087620 8B030000 EB01001F 54FFFFA3 D5033F9F B84046F6 ;
\ GPU-COLOR-CLEAN ( a bytes -- )
CODE GPU-COLOR-CLEAN
  B84046E0 8B204280 8B364001 D53B0022 53104C42 52800083 1AC22063
  51000462 8A220000 D50B7E20 8B030000 EB01001F 54FFFFA3 D5033F9F B84046F6 ;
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
: VIEW-3B   ( -- ) \ C32: a small page, as 30C02 is a section
  0FB FOR R@ 1- DUP C LSHIFT 3B00C32 OR SWAP 4 * GPU-PAGES 1000 - + ! NEXT  GPU-PAGES 1000 - ORIGIN + 1 OR  3B 4 * GPU-PAGES + ! ;
: GPU-VIEW  ( -- ok? )
  GPU-PAGES 1000 - 5000 ERASE  34 6 VIEW  VIEW-3B  100 40 VIEW  WIDE-ROOM ORIGIN + 14 RSHIFT 40 VIEW DSB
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
3B10000 PHYS CONSTANT GPU-RAM      \ 8000 free; then at
11800000 PHYS CONSTANT RING        \ 40000 cells
GPU-RAM 8000 + CONSTANT GPU-NOTE   \ 8000 what it tells us
GPU-RAM 10000 + CONSTANT GPU-CODE  \ 10000 microcode, until it is loaded
VARIABLE RING>                     \ the next cell to write
VARIABLE TOLD                      \ how far it has been told to go
: >GPU      ( n -- ) RING> @ 4 * RING + !  RING> @ 1+ 3FFFF AND RING> ! ;
: GPU-REGS  ( n register -- ) SWAP 1- 10 LSHIFT OR >GPU ;     \ n values follow
: GPU-CMD   ( n command -- ) 8 LSHIFT SWAP 1- 10 LSHIFT OR C0000000 OR >GPU ;
: GPU-AT    ( a -- ) ORIGIN + >GPU ;
: GPU-GO    ( -- ) DSB RING> @ DUP TOLD ! 205 GPU! ;
: RING-ROOM? ( -- f ) 204 GPU@ RING> @ - 1- 3FFFF AND 2000 > ;
: GPU-ROOM  ( -- )                 \ now and then in a long picture: let it begin, and
  RING> @ TOLD @ - 3FFFF AND 800 > IF GPU-GO ['] RING-ROOM? RPM-WAIT DROP THEN ; \ do not overtake it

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
: GPU-COLOR-MAP ( -- mode )
  \ A GPU driver reload must preserve the CPU attributes of mapped RAM.
  GPU-COLOR-AT ORIGIN + 15 RSHIFT 1FF AND 8 * 1FF000 + @ DUP 1 AND IF
    1C AND 4 = IF -1 ELSE 1 THEN EXIT THEN
  DROP GPU-CACHED-COLORS @ IF -1 ELSE 1 THEN ;
: GPU-MAP-WIDE ( -- )
  GPU-COLOR-MAPPED @ 0= IF GPU-COLOR-MAP GPU-COLOR-MAPPED ! THEN
  GPU-COLOR-MAPPED @ 0< IF
    709 WIDE-ROOM ORIGIN + 1E BLOCKS 705 GPU-COLOR-AT ORIGIN + 2 BLOCKS
  ELSE 709 WIDE-ROOM ORIGIN + 20 BLOCKS THEN ;
: GPU-START ( -- ok? )
  709 11800000 14 BLOCKS GPU-MAP-WIDE DSB 1 MS
  MICROCODE GPU-VIEW AND 0= IF 0 EXIT THEN
  1 22 GPU! 22 GPU@ DROP 0 22 GPU!  1 MS
  778000 98 GPU!  ['] SHADERS-ON? RPM-WAIT 0= IF 0 EXIT THEN
  GPU-SETUP #GPU-SETUP GPU-SET
  8000011 201 GPU!  RING ORIGIN + 200 GPU!
  0 RING> !  0 TOLD !  0 FENCE# !  0 GPU-NOTE !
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
\ for the floats of "big pictures": r0.xyz is the place, r1 u v s t, r2 the color
CREATE FLOAT-SHADER                  \ c4: TINT
  1000 , 50701B0C ,       \ (sy)(ss)(rpt3)mul.f r3.x, (r)c0.x, r0.x
  200C1004 , 63808B0C ,   \ (rpt3)mad.f32 r3.x, (r)c1.x, r0.y, (r)r3.x
  200C1008 , 63810B0C ,   \ (rpt3)mad.f32 r3.x, (r)c2.x, r0.z, (r)r3.x
  C100C , 40180B0C ,      \ (rpt3)add.f r3.x, (r)c3.x, (r)r3.x
  81010 , 40780B08 ,      \ (rpt3)mul.f r2.x, (r)c4.x, (r)r2.x
  0 , 3000000 ,           \ end
CREATE LIT-SHADER
  2000 , 57301B04 ,       \ (sy)(ss)(rpt3)bary.f r1.x, (r)0, r0.x
  2004 , 47308B08 ,       \ (rpt3)bary.f (ei)r2.x, (r)4, r0.x
  80008 , 40180A08 ,      \ (rpt2)add.f r2.x, (r)r2.x, (r)r2.x
  0 , 500 ,               \ (rpt5)nop
  9 , A0C01F0C ,          \ sam (f32)(xyzw)r3.x, r1.x, s#0, t#0
  220000D , A0C01110 ,    \ sam (f32)(x)r4.x, r1.z, s#1, t#1
  10000C , 50700A0C ,     \ (sy)(rpt2)mul.f r3.x, (r)r3.x, r4.x
  0 , 200 ,               \ (rpt2)nop
  8000C , 40780B04 ,      \ (rpt3)mul.f r1.x, (r)r3.x, (r)r2.x
  0 , 3000000 ,           \ end
CREATE SHADED-SHADER
  2000 , 57301904 ,       \ (sy)(ss)(rpt1)bary.f r1.x, (r)0, r0.x
  2004 , 47308B08 ,       \ (rpt3)bary.f (ei)r2.x, (r)4, r0.x
  0 , 500 ,               \ (rpt5)nop
  9 , A0C01F0C ,          \ sam (f32)(xyzw)r3.x, r1.x, s#0, t#0
  8000C , 50780B04 ,      \ (sy)(rpt3)mul.f r1.x, (r)r3.x, (r)r2.x
  0 , 3000000 ,           \ end
CREATE PLAIN-SHADER
  2004 , 57309B04 ,       \ (sy)(ss)(rpt3)bary.f (ei)r1.x, (r)4, r0.x
  0 , 3000000 ,           \ end
GPU-RAM 9000 + CONSTANT SHADERS      \ eight of 80 bytes; unused ones are nop, the fourth is free
GPU-RAM 9800 + CONSTANT CORNERS      \ vertices of C bytes: x y z 7F, r g b FF, u v 0 FF
: STILL     ( -- ) 1 26 GPU-CMD 0 >GPU ;   \ wait until earlier pictures are done
: SHADER    ( a kind register -- )   \ tell where it is, and load it
  SWAP >R OVER ORIGIN + SWAP GPU-SAY  2 30 GPU-CMD R> >GPU GPU-AT ;
VARIABLE WHICH                        \ which bytes of a corner it uses
\ Numbers here are fixed point, 10000 is 1, and the GPU wants IEEE ones
: FLOAT     ( n -- f )
  DUP 0= IF EXIT THEN  DUP 80000000 AND SWAP ABS 8E
  BEGIN OVER 0< 0= WHILE 1- SWAP 2* SWAP REPEAT
  17 LSHIFT SWAP 2* 9 RSHIFT OR OR ;
: MIDDLE    ( pixels register -- ) SWAP F LSHIFT FLOAT SWAP 2DUP GPU-SAY 1+ GPU-SAY ;   \ offset, scale
\ What else differs between these corners of bytes and the floats further down
CREATE BYTES-IN
  200C00 22C4 , ,  8000042 22C5 , ,  10FC08 22C6 , ,  1E04 22C7 , ,  8080808 22D8 , ,  640802 22E8 , ,
  42001004 2140 , ,  40400 2141 , ,  82A0008 2200 , ,  64000DDF 228A , ,  24004BDF 228B , ,
: SAY-ALL   ( a n -- ) FOR DUP 4 + @ OVER @ GPU-SAY 8 + NEXT DROP ;
VARIABLE NEWS                        \ what BATCH has to tell first, a bit each
VARIABLE BROAD  VARIABLE HIGH        \ the canvas
: FULL-VIEW ( -- )                   \ x to the right, y down; everything at depth 0
  BROAD @ 2008 MIDDLE HIGH @ 200A MIDDLE  0 200C GPU-SAY  0 200D GPU-SAY
  HIGH @ 10 LSHIFT BROAD @ OR 10001 - 209C GPU-SAY  0 209D GPU-SAY ;
: PAINTED   ( a part -- )            \ use this pixel shader; needs the matrix again
  WHICH !  STILL  -1 NEWS !  BYTES-IN B SAY-ALL  FULL-VIEW  3 23DB GPU-SAY  28000240 23C0 GPU-SAY  17F423E 23C6 GPU-SAY
  SHADERS 620000 22E1 SHADER  720000 22EB SHADER ;
: COLORED   ( -- ) SHADERS 80 + 4 PAINTED ;
: TEXTURED  ( -- ) SHADERS 100 + 8 PAINTED ;

40 BUFFER MATRIX                     \ 4 columns of x y z w
: >MATRIX   ( -- ) 12 30 GPU-CMD 1200000 >GPU 1 >GPU  MATRIX 10 FOR DUP @ FLOAT >GPU 4 + NEXT DROP ;
: UNTURNED  ( -- ) MATRIX 40 ERASE  MATRIX 4 FOR 10000 OVER ! 14 + NEXT DROP ;

\ Where to draw: its physical address, bytes a line (a multiple of 20), kind of pixel
VARIABLE ONTO  VARIABLE PITCH  VARIABLE PIXELS
11000000 CONSTANT DEPTH-AT           \ physical: 4 bytes a pixel, 440 pixels a line
: CANVAS    ( width height -- )      \ all settings, once for many pictures
  1 3B GPU-CMD 1000 >GPU  2 43 GPU-CMD 40000 >GPU 0 >GPU  STILL
  HIGH ! BROAD !  PIPELINE #PIPELINE SAY-ALL
  0 8 FOR DUP 2142 R@ + 1- GPU-SAY DUP 214A R@ + 1- GPU-SAY NEXT DROP
  HIGH @ 10 LSHIFT BROAD @ OR DUP CE0 GPU-SAY  10001 - 207D GPU-SAY  0 207C GPU-SAY
  2 2077 GPU-SAY  DEPTH-AT 2 OR 2103 GPU-SAY  88 2104 GPU-SAY  88 2105 GPU-SAY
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
: BACKS     ( f -- ) IF 100000 ELSE 100006 THEN 2078 GPU-SAY ;  \ draw those that are not clockwise?
: SHADERS!  ( -- ) SHADERS 180 ERASE
  VERTEX-SHADER SHADERS 28 MOVE  COLOR-SHADER SHADERS 80 + 10 MOVE
  TEXTURE-SHADER SHADERS 100 + 28 MOVE
  SHADERS 200 + 200 ERASE  FLOAT-SHADER SHADERS 200 + 30 MOVE  LIT-SHADER SHADERS 280 + 50 MOVE
  SHADED-SHADER SHADERS 300 + 30 MOVE  PLAIN-SHADER SHADERS 380 + 10 MOVE ;
: TEXTURE   ( a width height -- )    \ 4 bytes a pixel, without gaps; smoothed and repeated
  TEXTURED                           \ it would forget an earlier texture
  6 30 GPU-CMD 900000 >GPU 0 >GPU  A >GPU 2010 >GPU  0 >GPU 0 >GPU       \ 2 samplers
  A 30 GPU-CMD 500000 >GPU 1 >GPU  27006880 >GPU  OVER F LSHIFT OR >GPU
  B LSHIFT >GPU 0 >GPU GPU-AT 0 >GPU 0 >GPU 0 >GPU ;

\ --- big pictures: floats, depth, light, many images ---
\ Corners of 20 bytes: IEEE floats x y z, u v in the texture, s t in the lightmap, then
\ the bytes r g b a. After CLEAR: settings, MESH and BATCH in any order; nothing waits
\ for the GPU before NEXT-SHOWN, and BATCH sends only what has changed. The words above,
\ for corners of bytes, can be mixed in; they draw at depth 0.
12000000 PHYS CONSTANT ARENA   2000000 CONSTANT ARENA#
VARIABLE ARENA>                      \ what is free
RING 100000 + CONSTANT FRESH-AT   VARIABLE FRESH>
: TAKE      ( bytes pointer end -- a | 0 )
  ROT 3F + -40 AND  ROT DUP @ >R  SWAP R@ +  ROT OVER U<
  IF 2DROP R> DROP 0 ELSE SWAP ! R> THEN ;
: ROOM-FOR  ( bytes -- a | 0 ) ARENA> ARENA ARENA# + TAKE ;
: FRESH     ( bytes -- a | 0 ) FRESH> ARENA TAKE ;   \ only for this picture

\ Images. Each line takes a multiple of 20 bytes, in the smaller levels too. 10 cells
\ tell about one: 8 as the GPU wants them, 2 for how to read it, then for us
: .PIXELS 28 + ;  : .W 2C + ;  : .H 30 + ;  : .LINE 34 + ;  : .KIND 38 + ;
: LINE-OF   ( line n -- line' ) RSHIFT 1 MAX 1F + -20 AND ;    \ of level n
VARIABLE KIND  VARIABLE LEVELS  VARIABLE LINE  VARIABLE ACROSS
: SIZED     ( line height n -- bytes )   \ of the first n levels
  0 ACROSS !  DUP IF FOR 2DUP R@ 1- RSHIFT 1 MAX  SWAP R@ 1- LINE-OF * ACROSS +! NEXT ELSE DROP THEN
  2DROP ACROSS @ ;
: IMAGE     ( w h levels kind -- image | 0 ) \ kind 0: r g b a, 1: a byte; +10: do not repeat; +20: not smooth
  KIND ! LEVELS !  OVER KIND @ 1 AND 0= IF 4 * THEN 1F + -20 AND LINE !
  LINE @ OVER LEVELS @ SIZED 40 + ROOM-FOR  DUP 0= IF NIP NIP EXIT THEN >R
  R@ 40 ERASE  R@ 40 + DUP R@ .PIXELS !  ORIGIN + R@ 10 + !
  2DUP R@ .H ! R@ .W !  SWAP F LSHIFT OR R@ 4 + !
  LINE @ DUP R@ .LINE !  9 LSHIFT R@ 8 + !
  KIND @ DUP R@ .KIND !  1 AND IF 2100A000 ELSE 27006880 THEN  LEVELS @ 1- 10 LSHIFT OR R@ !
  KIND @ 10 AND IF 920 ELSE 0 THEN  KIND @ 20 AND 0= IF A OR THEN  LEVELS @ 1- IF 1 OR THEN R@ 20 + !
  LEVELS @ 1- DUP IF 10 LSHIFT ELSE DROP 2000 THEN 10 OR R@ 24 + !  R> ;
: LEVEL     ( n image -- a w h line )    \ line: bytes from one to the next
  SWAP LEVELS ! >R  R@ .PIXELS @  R@ .LINE @ R@ .H @ LEVELS @ SIZED +
  R@ .W @ LEVELS @ RSHIFT 1 MAX  R@ .H @ LEVELS @ RSHIFT 1 MAX
  R> .LINE @ LEVELS @ LINE-OF ;
\ ( from to bytes -- ) MOVE, but 64 bytes at a time: from the uncached memory of the GPU 3.4 times as fast as 8 at a time
\ (a picture of 4 MB in 26 ms, not 89; 128 at a time is slower again). Upwards: not where the two overlap, not for device memory
\ mov w2,w22; ldp w1,w0,[x23],#8; ldr w22,[x23],#4; add x0,x20,x0; add x1,x20,x1; 1: subs w2,w2,#64; b.lo 2f;
\ ldp q0,q1,[x0]; ldp q2,q3,[x0,#32]; add x0,x0,#64; stp q0,q1,[x1]; stp q2,q3,[x1,#32]; add x1,x1,#64; b 1b; 2: adds w2,w2,#64; b.eq 4f;
\ 3: ldrb w3,[x0],#1; strb w3,[x1],#1; subs w2,w2,#1; b.ne 3b; 4:
CODE POUR 2A1603E2 28C102E1 B84046F6 8B000280 8B010281 71010042 54000103 AD400400 AD410C02 91010000 AD000420 AD010C22 91010021 17FFFFF8 31010042 540000A0 38401403 38001423 71000442 54FFFFA1 ;
: PIXELS!   ( from n image -- )
  DUP .KIND @ 1 AND IF 0 ELSE 2 THEN KIND !  LEVEL LINE !  SWAP KIND @ LSHIFT ACROSS !
  FOR 2DUP ACROSS @ POUR  LINE @ + SWAP ACROSS @ + SWAP NEXT 2DROP ;
\ ( from colors to n -- ) each byte's color
\ mov w5,w22; ldp w1,w0,[x23],#8; ldp w2,w22,[x23],#8; add x1,x20,x1; add x0,x20,x0;
\ add x2,x20,x2; 1: ldrb w3,[x2],#1; ldr w3,[x0,w3,uxtw #2]; str w3,[x1],#4;
\ subs w5,w5,#1; b.ne 1b
CODE INKS 2A1603E5 28C102E1 28C15AE2 8B010281 8B000280 8B020282 38401443 B8635803 B8004423 710004A5 54FFFF81 ;
: INKED     ( from colors n image -- )
  LEVEL LINE !  SWAP ACROSS !
  FOR >R 2DUP R@ ACROSS @ INKS  SWAP ACROSS @ + SWAP  R> LINE @ + NEXT 2DROP DROP ;

\ What BATCH will tell. NEWS: 1 shaders, 2 images, 4 matrix and tint, 8 where and how deep
CREATE FLOATS-IN
  201000 22C4 , ,  C000042 22C5 , ,  20FC0C 22C6 , ,  1E081E04 22C7 , ,  8080C08 22D8 , ,  641402 22E8 , ,
  42001008 2140 , ,  80800 2141 , ,  C3A000C 2200 , ,  6C0000DF 228A , ,  7000411F 228B , ,  24008BDF 228C , ,
VARIABLE PART   VARIABLE SKINNED   VARIABLE GLOWING   VARIABLE MESHED
50 BUFFER PLACED                     \ the matrix, then the tint
VARIABLE VIEW-X  VARIABLE VIEW-Y  VARIABLE VIEW-W  VARIABLE VIEW-H  VARIABLE NEAREST  VARIABLE FARTHEST
: TOLD-NEW  ( n address bit -- ) >R 2DUP @ = IF 2DROP R> DROP ELSE ! R> NEWS @ OR NEWS ! THEN ;
: LIGHTMAPPED ( -- ) SHADERS 280 + PART -1 TOLD-NEW ;   \ texture * light * 2 * color
: SHADED    ( -- ) SHADERS 300 + PART -1 TOLD-NEW ;     \ texture * color
: PLAIN     ( -- ) SHADERS 380 + PART -1 TOLD-NEW ;     \ color
: USE       ( image -- ) SKINNED 2 TOLD-NEW ;
: LIGHTS    ( image -- ) GLOWING 2 TOLD-NEW ;
: MESH      ( a -- ) MESHED ! ;
: PLACE     ( a -- ) PLACED 40 MOVE  4 NEWS @ OR NEWS ! ;  \ 10 floats, 4 columns
: TINT      ( aabbggrr -- )
  PLACED 40 + 4 FOR OVER FF AND DUP 101 * SWAP 7 RSHIFT + FLOAT OVER ! 4 + SWAP 8 RSHIFT SWAP NEXT 2DROP
  4 NEWS @ OR NEWS ! ;
: WINDOW    ( x y w h -- ) VIEW-H ! VIEW-W ! VIEW-Y ! VIEW-X !  8 NEWS @ OR NEWS ! ;
: FIXED     ( float -- n )           \ from 0 up
  DUP 17 RSHIFT FF AND 86 SWAP -  1F OVER U< IF 2DROP 0 ELSE SWAP 7FFFFF AND 800000 OR SWAP RSHIFT THEN ;
: DEPTHS    ( near far -- ) FIXED FARTHEST ! FIXED NEAREST !  8 NEWS @ OR NEWS ! ;
: SPAN      ( offset scale register -- ) >R FLOAT R@ 1+ GPU-SAY FLOAT R> GPU-SAY ;
: TELL-VIEW ( -- )                   \ y up
  STILL  VIEW-X @ 2* VIEW-W @ + F LSHIFT  VIEW-W @ F LSHIFT  2008 SPAN
  VIEW-Y @ 2* VIEW-H @ + F LSHIFT  VIEW-H @ F LSHIFT NEGATE  200A SPAN
  NEAREST @ FARTHEST @ + 1 RSHIFT  FARTHEST @ NEAREST @ - 1 RSHIFT  200C SPAN
  VIEW-Y @ VIEW-H @ + 1- 10 LSHIFT  VIEW-X @ VIEW-W @ + 1- OR 209C GPU-SAY
  VIEW-Y @ 10 LSHIFT VIEW-X @ OR 209D GPU-SAY ;
: TELL-PART ( -- )
  STILL  FLOATS-IN C SAY-ALL  3 23DB GPU-SAY  28000240 23C0 GPU-SAY  17F423E 23C6 GPU-SAY
  SHADERS 200 + 620000 22E1 SHADER  PART @ 720000 22EB SHADER ;
: CELLS>GPU ( a n -- ) FOR DUP @ >GPU 4 + NEXT DROP ;
: TELL-IMAGES ( -- )
  SKINNED @ DUP 0= IF DROP EXIT THEN  GLOWING @ DUP 0= IF DROP DUP THEN
  6 30 GPU-CMD 900000 >GPU 0 >GPU  OVER 20 + 2 CELLS>GPU  DUP 20 + 2 CELLS>GPU
  12 30 GPU-CMD 900000 >GPU 1 >GPU  SWAP 8 CELLS>GPU 8 CELLS>GPU ;
: TELL      ( -- )
  NEWS @  DUP 1 AND IF TELL-PART THEN  DUP 2 AND IF TELL-IMAGES THEN
  DUP 4 AND IF 16 30 GPU-CMD 1600000 >GPU 1 >GPU PLACED 14 CELLS>GPU THEN
  8 AND IF TELL-VIEW THEN  0 NEWS ! ;
: FIELD     ( offset settings -- ) >GPU MESHED @ + DUP GPU-AT ARENA ARENA# + SWAP - >GPU 1 >GPU ;
: BATCH     ( a n -- )               \ n cells: numbers of corners, 3 a triangle
  DUP 0= IF 2DROP EXIT THEN  GPU-ROOM  NEWS @ IF TELL THEN
  C 220A GPU-REGS  0 8100B FIELD  C 8100F FIELD  1C 1003 FIELD
  6 38 GPU-CMD 804 >GPU 1 >GPU DUP >GPU 0 >GPU SWAP GPU-AT 4 * >GPU ;
VARIABLE DEEP   VARIABLE HOLED
CREATE DEPTH-MODES 0 , 80000036 , 80000032 ,       \ what is not farther; write too
CREATE BLEND-MODES 0 , 7060706 , 4000400 , 1010101 , 7010701 , \ by alpha, multiply, add, by alpha if the colors are times it
: TELL-DEPTH ( -- ) DEEP @ 4 * DEPTH-MODES + @ HOLED @ IF 10000 OR THEN 2101 GPU-SAY ;
: DEPTH     ( mode -- ) DEEP ! TELL-DEPTH ;        \ 0: off, 1: test and write, 2: test
: HOLES     ( f -- )                 \ leave out what has an alpha below 80
  DUP HOLED ! IF D80 4 ELSE E00 0 THEN 2073 GPU-SAY 20F8 GPU-SAY TELL-DEPTH ;
: BLEND     ( mode -- )              \ 0: no, 1: by alpha, 2: multiply, 3: add, 4: by alpha, premultiplied
  DUP 4 * BLEND-MODES + @ 20A8 GPU-SAY
  IF F000C38 FFFF0001 ELSE F000C00 FFFF0000 THEN 20F9 GPU-SAY 20A4 GPU-SAY ;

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
: NEXT-SHOWN ( -- ok? ) GPU-SYNC DUP IF SWITCH-OVER THEN  FRESH-AT FRESH> ! ;
: OWN       ( xt -- )                \ run it with the panel ours, whatever happens
  1 BUSY !  BEGIN SENDING? WHILE REPEAT
  PANEL-PIPE @ 14 + @ >R PANEL-PIPE @ 24 + @ >R PANEL-PIPE @ 34 + @ >R
  CATCH  R> R> SWAP R> ROT ROT FLIP  ALL-CHANGED 0 BUSY !  THROW ;
CREATE WHOLE                         \ two triangles that fill the panel, see CLEAR
  7F008181 , 7F007F81 , 7F00817F ,  7F00817F , 7F007F81 , 7F007F7F ,
GPU-RAM 9F00 + CONSTANT FILLING
VARIABLE STRANGER   0 STRANGER !     \ somebody else has drawn in between, with settings and a canvas of his own: webgl.fth
: BEFORE-FILL ( -- )
  STRANGER @ IF 0 STRANGER !  BROAD @ HIGH @ CANVAS THEN
  0 E8A GPU-SAY 12 E8B GPU-SAY         \ images and corners may have changed
  -1 BACKS  0 BLEND  0 HOLES  COLORED UNTURNED ;
: AFTER-FILL ( -- )
  0 DEPTH  0 3F800000 DEPTHS  -1 TINT  0 0 BROAD @ HIGH @ WINDOW ;
\ Opaque tiles cover the panel and depth testing stays off. Restore GPU state
\ as for CLEAR, without writing another full frame of color and depth.
: GPU-COVERED ( -- ) BEFORE-FILL AFTER-FILL ;
: CLEAR     ( rrggbb -- )            \ fill all; afterwards it is COLORED and UNTURNED
  >R R@ FF AND 10 LSHIFT  R@ FF00 AND OR  R> 10 RSHIFT FF AND OR FF000000 OR
  6 FOR R@ 1- 4 * WHOLE + @  R@ 1- C * FILLING + 2DUP ! NIP OVER SWAP 4 + ! NEXT DROP
  BEFORE-FILL
  3F800000 200C GPU-SAY  76 2101 GPU-SAY  FILLING 6 TRIANGLES  0 200C GPU-SAY
  AFTER-FILL ;
\ So a picture is: CLEAR; MATRIX, COLORED or TEXTURE, TRIANGLES, as often as needed; then
\ NEXT-SHOWN. All inside a word that OWN runs, after GPU-OPEN.
VARIABLE OPENED#   0 OPENED# !       \ how often: what was in its memory then is no more
: GPU-OPEN  ( -- ok? )               \ also after a hang
  1 OPENED# +!  0 STRANGER !
  GPU-POWER IF GPU-START ELSE 0 THEN 0= IF 0 EXIT THEN
  ARENA ARENA> !  FRESH-AT FRESH> !  SHADERS!  0 FRONT !  PICTURES ONTO !  CC0 PITCH !  19 PIXELS !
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
  SIDE ! AXIS !  -1 -1 CORNER -1 1 CORNER 1 -1 CORNER  1 -1 CORNER -1 1 CORNER 1 1 CORNER ;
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
