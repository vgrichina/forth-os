\ Malbec draft. CPU0 alone, IRQ masked, watchdog already running.
: PLATFORM S" forth-os malbec" ;
: SCREEN DROP ;
: PAGE ;
: CURSOR ;

10007000 PHYS CONSTANT WDT
: FEED 1971 WDT 8 + ! ;
: ARM-WDT 4008 WDT 4 + !  WDT @ -6B AND 22000005 OR WDT !  WDT @ DROP FEED ;
CODE SLEEP F57FF04F E320F003 ;   \ dsb; wfi
CODE MASK F10C0080 ;             \ cpsid i
: BYE MASK BEGIN SLEEP AGAIN ;   \ no more feeds
FEED

\ Inherit clock, baud, pinmux and DLAB=0. 8250 registers four bytes apart.
11002000 PHYS CONSTANT UART
: UART! ( c -- ) 1000 FOR UART 14 + @ 20 AND IF UART ! R> DROP EXIT THEN NEXT DROP ;
: UART? UART 14 + @ 1 AND IF UART @ FF AND 100 + ELSE 0 THEN ;

\ Identity map only known sections. Index in MiB. DMA has its own normal
\ uncached, shared, XN section after the first two MiB of the image.
200000 ORIGIN + -4000 AND 4000 - PHYS CONSTANT TABLE
ORIGIN 3FFFFF + 14 RSHIFT CONSTANT POOL
: DESC ( mb -- a ) 4 * TABLE + ;
: SECTION ( flags mb -- ) DUP >R 14 LSHIFT OR R> DESC ! ;
: RAM ( first end -- ) OVER - FOR 1140E OVER SECTION 1+ NEXT DROP ;
: MAP TABLE 4000 ERASE
  400 430 RAM 435 444 RAM 44D 5F0 RAM 5F4 600 RAM
  416 C0 SECTION 416 100 SECTION 416 110 SECTION 416 112 SECTION
  POOL DESC @ IF 11412 POOL SECTION ELSE BYE THEN ;
\ A53 CPUECTLR.SMPEN (bit 6), before caches or exclusive accesses.
\ mrrc p15,1,r0,r1,c15; tst r0,#64; orreq r0,r0,#64; mcrreq p15,1,r0,r1,c15; isb
CODE SMP-ON EC510F1F E3100040 03800040 0C410F1F F57FF06F ;
MAP SMP-ON TABLE MMU ARM-WDT

\ GICv3, CPU0 redistributor. Firmware must grant NS access to SRE and PPI 27.
C000000 PHYS CONSTANT GICD
C080000 PHYS CONSTANT GICR
GICR 10000 + CONSTANT SGI
1B CONSTANT VTIMER
\ ICC_SRE |= 1, combined EOI/deactivate, PMR=FF, enable Group 1
\ mrc p15,0,r0,c12,c12,5; orr r0,r0,#1; mcr p15,0,r0,c12,c12,5; isb; mov r0,#0; mcr p15,0,r0,c12,c12,4; mov r0,#255; mcr p15,0,r0,c4,c6,0; mov r0,#1; mcr p15,0,r0,c12,c12,7; isb
CODE CPU-IRQ EE1C0FBC E3800001 EE0C0FBC F57FF06F E3A00000 EE0C0F9C E3A000FF EE040F16 E3A00001
  EE0C0FFC F57FF06F ;

: READY ( ctl -- ) BEGIN DUP @ 0< 0= UNTIL DROP ;  \ RWP, watchdog bounds boot
: IRQ-INIT ( timer -- )
  EE1C1F1C OVER C + ! EE0C1F3C SWAP 1C + !   \ mrc/mcr p15,0,r1,c12,c12,0/1
  GICD DUP @ -4 AND SWAP ! GICD READY
  GICD DUP @ 10 OR SWAP ! GICD READY
  GICR 14 + DUP @ -3 AND SWAP ! BEGIN GICR 14 + @ 4 AND 0= UNTIL
  GICD 4 + @ 1F AND FOR -1 GICD 180 + R@ 4 * + ! NEXT GICD READY
  -1 SGI 180 + ! BEGIN GICR @ 8 AND 0= UNTIL
  1 VTIMER LSHIFT DUP SGI 280 + ! DUP SGI 80 + DUP @ ROT OR SWAP !
  80 SGI 400 + VTIMER + C!  SGI 100 + !
  GICD DUP @ 2 OR SWAP ! GICD READY CPU-IRQ ;
: SERIAL UART! ;
: DEVICE UART? ;
