\ phone.fth: first light on a Nexus 5X (bullhead, MSM8992). Draws on the screen
\ the bootloader left on, for half a minute, then resets the phone. Runs from
\ RAM, touches no storage. The MMU stays off, so data is not cached. No input.
\ See DESIGN.md for where the addresses come from.

\ The instruction cache works without the MMU
\ mrs x0,sctlr_el1; orr x0,x0,#1000; msr sctlr_el1,x0; isb
CODE ICACHE D5381000 B2740000 D5181000 D5033FDF ;
ICACHE

\ --- reset: let go of PS_HOLD, FC4AB000. Any error does this too ---
\ movz w0,#B000; movk w0,#FC4A,lsl #16; str wzr,[x0]; dsb sy; b .
CODE DIE 52960000 72BF8940 B900001F D5033F9F 14000000 ;
' DIE DUP 'ERR !  HANDLE-ALL HANDLERS

\ --- time: the counter runs at 19.2 MHz ---
: PET     1 F9017004 PHYS ! ;      \ the watchdog, in case it is running
: WAIT    ( ms -- ) PET 4B00 * TICKS BEGIN 2DUP TICKS SWAP - U< UNTIL 2DROP ;

\ --- the screen: 438 x 780 pixels ---
\ Ask the display processor which of its pipes is in use and where it reads.
\ If none looks right, these are the values that LK, the usual bootloader, sets.
FD900000 PHYS CONSTANT MDP
VARIABLE FB      3400000 PHYS FB !
VARIABLE STRIDE  CA8 STRIDE !
VARIABLE BYTES   3 BYTES !         \ per pixel
VARIABLE FLUSH   40022048 FLUSH !  \ what to tell it has changed
: PIPE    ( layer flush offset -- )
  MDP + >R  SWAP MDP 2000 + @ AND      \ is it in the layer mixer?
  R@ 14 + @ 1000000 80000000 WITHIN AND IF
    FLUSH !  R@ 14 + @ PHYS FB !  R@ 24 + @ FFFF AND STRIDE !
    R@ 30 + @ 9 RSHIFT 3 AND 1+ BYTES !
  ELSE DROP THEN R> DROP ;
: PIPES   7 40022041 5000 PIPE  E00 40022048 15000 PIPE  1C0000 40022840 25000 PIPE ;
\ The panel has its own memory, so a change shows only once it is sent
: SHOW    FLUSH @ MDP 2018 + !  1 MDP 201C + !  3E8 WAIT ;

\ ( color bytes a n -- ) n > 0 pixels, low byte first, so color is RRGGBB
\ ldp w1,w2,[x23]; ldp w3,w4,[x23,#8]; add x23,x23,#16; add w1,w20,w1;
\ 1: mov w5,w3; mov w6,w2; 2: strb w5,[x1],#1; lsr w5,w5,#8; subs w6,w6,#1;
\ b.ne 2b; subs w22,w22,#1; b.ne 1b; dsb sy; mov w22,w4
CODE SPAN 29400AE1 294112E3 910042F7 0B010281 2A0303E5 2A0203E6 38001425
  53087CA5 710004C6 54FFFFA1 710006D6 54FFFF21 D5033F9F 2A0403F6 ;
VARIABLE INK   VARIABLE WIDE
: BOX     ( h w x y -- )
  STRIDE @ * SWAP BYTES @ * + FB @ +  SWAP WIDE !
  SWAP FOR >R  INK @ BYTES @ R@ WIDE @ SPAN  R> STRIDE @ + NEXT DROP ;
: FILL    ( color -- ) INK ! 780 438 0 0 BOX ;

\ FORTH in 5 x 7 letters, 1E columns of 24 x 24 pixels
CREATE LETTERS 3E73CFA2 , 208A2222 , 208A2222 , 3C8BC23E , 208A8222 , 208A4222 , 20722222 ,
: ROW     ( y bits -- )
  1E FOR DUP R@ 1- RSHIFT 1 AND IF OVER >R 24 24 R> 1E R@ - 24 * SWAP BOX THEN NEXT
  2DROP ;
: WRITE   ( color -- ) INK !  7 FOR 7 R@ - DUP 24 * 342 + SWAP 2* 2* LETTERS + @ ROW NEXT ;

: LIGHT
  PET PIPES
  00FF00 FILL SHOW SHOW              \ green whatever the order of the bytes
  000000 FILL  FFFFFF WRITE SHOW
  8 FOR FF0000 WRITE SHOW  00FF00 WRITE SHOW  0000FF WRITE SHOW NEXT
  DIE ;
LIGHT
