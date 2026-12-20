\ virt32.fth: drivers for QEMU's ARM board, -M virt: PL011 serial line, power.

: PLATFORM S" forth-os arm32" ;

\ --- no screen yet, only the serial line ---
: SCREEN  DROP ;
: PAGE    ;
: CURSOR  ;
9000000 PHYS CONSTANT UART
: SERIAL  ( c -- ) BEGIN UART 18 + @ 20 AND 0= UNTIL UART ! ;
: DEVICE  ( -- event | 0 )
  UART 18 + @ 10 AND IF 0 ELSE UART @ FF AND 100 + THEN ;

\ mov r0,r4; hvc #0   ( fn -- )
CODE PSCI E1A00004 E1400070 ;
: BYE     84000008 PSCI BEGIN AGAIN ;

\ --- for trap.fth ---
8000000 PHYS CONSTANT GICD  \ interrupt controller, GICv2
8010000 PHYS CONSTANT GICC
1B CONSTANT VTIMER          \ interrupt of the virtual timer
\ Identity sections. Devices XN below RAM, normal WBWA from 40000000.
: MAP 1000 FOR 1000 R@ - 14 LSHIFT DUP 40000000 U< IF 416 ELSE 140E THEN OR OVER ! 4 + NEXT DROP ;
200000 ORIGIN + -4000 AND 4000 - PHYS DUP MAP MMU
\ mrc p15,0,r0,c1,c0,2; orr r0,r0,#0xf00000; mcr p15,0,r0,c1,c0,2; isb; mov r0,#0x40000000;
\ vmsr fpexc,r0
CODE NEON-ON EE110F50 E380060F EE010F50 F57FF06F E3A00101 EEE80A10 ;

NEON-ON

: FEED ;
: IRQ-INIT ( timer -- )
  GICC ORIGIN + SWAP 2C + !
  20 FOR -1 GICD 17C + R@ 4 * + ! NEXT      \ off with all the loader used
  0 GICD 400 + VTIMER -4 AND + !  1 VTIMER LSHIFT GICD 100 + !
  1 GICD !  FF GICC 4 + !  1 GICC ! ;
