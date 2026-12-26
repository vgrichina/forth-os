\ phone.fth: Nexus 5X (bullhead, MSM8992) drivers: reset, power chip, display,
\ buttons. Runs from RAM, touches no storage. DESIGN.md has the sources.

: PLATFORM S" forth-os on a Nexus 5X" ;

\ The instruction cache works without the MMU
\ mrs x0,sctlr_el1; orr x0,x0,#1000; msr sctlr_el1,x0; isb
CODE ICACHE D5381000 B2740000 D5181000 D5033FDF ;
ICACHE

\ --- power chip registers, over SPMI ---
FC4CF800 PHYS CONSTANT ARB  \ command, config, status, then data
: PMIC    ( command register -- ok? )
  0 ARB 4 + !  4 LSHIFT OR ARB !
  100000 BEGIN 1- DUP 0= ARB 8 + @ OR UNTIL DROP  ARB 8 + @ 1 = ;
: PMIC@   ( register -- n | -1 ) 8000000 SWAP PMIC IF ARB 18 + @ FF AND ELSE -1 THEN ;
: PMIC!   ( n register -- ) SWAP ARB 10 + !  0 SWAP PMIC DROP ;

\ --- reset ---
\ Leave the note that "adb reboot bootloader" leaves, so that every reset from
\ here on, even by a crash, ends in the bootloader. 804 = 1: it is that part.
\ The power chip must also take a low PS_HOLD as a full reset (7).
: NOTE    804 PMIC@ 1 = IF
  88F PMIC@ 1 AND 40 OR 88F PMIC!  0 85B PMIC! 1 MS 7 85A PMIC! 80 85B PMIC! THEN ;
NOTE
\ let go of PS_HOLD, FC4AB000
\ movz w0,#B000; movk w0,#FC4A,lsl #16; str wzr,[x0]; dsb sy; b .
CODE DIE 52960000 72BF8940 B900001F D5033F9F 14000000 ;
VARIABLE 'LAST-WORDS               \ before BYE lets go: watchdog.fth notes why
: BYE     'LAST-WORDS @ ?DUP IF 0 'LAST-WORDS ! EXECUTE THEN DIE ;
' DIE DUP 'ERR !  HANDLE-ALL HANDLERS     \ until there is a console

\ --- time: the counter runs at 19.2 MHz ---
VARIABLE PETTED                    \ TICKS at the last PET, for watchdog.fth's note
: PET!    1 F9017004 PHYS !  TICKS PETTED ! ;      \ the watchdog, in case it is running
: PET     PET! ;                     \ watchdog.fth makes this one tell progress from TICK
: SECONDS 124F800 * ;
VARIABLE BORN    TICKS BORN !

\ --- clocks of the USB controller, for usb.fth: on already, after fastboot ---
FC400000 PHYS CONSTANT GCC
: CLOCK   GCC + DUP @ 1 OR SWAP ! ;
: CLOCKS  3C4 GCC + DUP @ -2 AND SWAP ! 1 MS  3C8 CLOCK 3CC CLOCK 3D0 CLOCK 3FC CLOCK ;

\ --- display: 438 x 780 pixels ---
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
PIPES
VARIABLE SENT                      \ when the last picture was
: PANEL-LAST-SENT ( -- ticks ) SENT @ ;
\ The panel has its own memory, so a change shows only once it is sent. That waits for
\ the panel's own refresh and takes 15 to 30 ms. Starting another one before it is
\ done shifts the picture, so nobody sends or draws while SENDING?. 1014 and 1018 are
\ the status of interrupts, which we leave off, and what clears it; 100: all is sent.
\ After 50 ms we no longer believe it.
: SENDING? ( -- f ) MDP 1014 + @ 100 AND 0=  TICKS SENT @ - HZ 14 / U< AND ;
: SEND    BEGIN SENDING? WHILE REPEAT
  100 MDP 1018 + !  FLUSH @ MDP 2018 + !  1 MDP 201C + !  TICKS SENT ! ;

\ --- for trap.fth ---
F9000000 PHYS CONSTANT GICD
F9002000 PHYS CONSTANT GICC
14 CONSTANT VTIMER
\ Only what we use, in 2 MB blocks: the CPU reads ahead in cached memory, and
\ some of the rest belongs to the secure firmware. RAM below the screen at
\ 3400000 is cached, the screen is not, the last GB is devices. 800: only for us, see inside.fth
: BLOCKS  ( kind physical n -- )
  FOR 2DUP OR 800 OR OVER 15 RSHIFT 1FF AND 8 * 1FF000 + !  200000 + NEXT 2DROP ;
\ The first 2 MB are 4 KB pages, from the table at 1FD000, for pages.fth; block 1FF shows them once more
: MAP     ( a -- )
  1FD000 3000 ERASE  200 FOR R@ 1- C LSHIFT ORIGIN -200000 AND + F07 OR  R@ 1- 8 * 1FD000 + ! NEXT
  1FF000 ORIGIN + 3 OR OVER ORIGIN 1E RSHIFT 8 * + !
  C0000C01 OVER 18 + !  600000 SWAP 1C + !
  705 ORIGIN -200000 AND 1A BLOCKS  709 FB @ ORIGIN + -200000 AND 4 BLOCKS
  1FD000 ORIGIN + 3 OR  ORIGIN 15 RSHIFT 1FF AND 8 * 1FF000 + !  ORIGIN -200000 AND F05 OR 1FFFF8 ! ;

118000 CONSTANT VGA                \ text screen, for text.fth
1FE000 DUP MAP MMU          \ from here on memory is fast
3FE00000 CORE-VIEW !
