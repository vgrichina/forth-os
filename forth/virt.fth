\ virt.fth: drivers for QEMU's ARM board, -M virt: PL011 serial line, power.

: PLATFORM S" forth-os arm64" ;

\ --- no screen yet, only the serial line ---
: SCREEN  DROP ;
: PAGE    ;
: CURSOR  ;
9000000 PHYS CONSTANT UART
: SERIAL  ( c -- ) BEGIN UART 18 + @ 20 AND 0= UNTIL UART ! ;
: DEVICE  ( -- event | 0 )
  UART 18 + @ 10 AND IF 0 ELSE UART @ FF AND 100 + THEN ;

\ mov w0,w22; hvc #0   ( fn -- )
CODE PSCI 2A1603E0 D4000002 ;
: BYE     84000008 PSCI BEGIN AGAIN ;

\ --- for trap.fth ---
8000000 PHYS CONSTANT GICD  \ interrupt controller, GICv2
8010000 PHYS CONSTANT GICC
1B CONSTANT VTIMER          \ interrupt of the virtual timer
\ What each GB of memory is, see MMU: one of devices, the rest RAM. 800: only for us, see inside.fth
: MAP     ( a -- )
  DUP 20 ERASE  C01 OVER !  600000 OVER 4 + !
  3 FOR R@ 1E LSHIFT F05 OR OVER R@ 8 * + ! NEXT DROP ;
1FE000 DUP MAP MMU          \ from here on memory is fast
