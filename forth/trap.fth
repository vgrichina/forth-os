\ trap.fth: the ARM machinery behind Ctrl-C and CPU faults, and the MMU.

\ --- memory ---
\ Address = memory, as the board's MAP says. With the MMU off all memory counts as a
\ device: slow, and a cell that is not aligned is a fault. The boot text up to
\ here has none. No page is read-only or missing yet, unlike in guard.fth.
\ add x0,x20,x22; mov x1,x20; add x2,x20,#200000; 1: dc ivac,x1 (drop what
\ the loader left in the cache); add x1,x1,#16; cmp x1,x2; b.lo 1b; dsb sy;
\ msr ttbr0_el1,x0; mov x1,#44FF00 (memory kinds: 0 device, 1 cached,
\ 2 not cached); msr mair_el1,x1; mov w1,#803520 (4 GB, 4 KB pages, tables cached);
\ msr tcr_el1,x1; tlbi vmalle1; ic iallu; dsb sy; isb; mrs x1,sctlr_el1;
\ mov w2,#1005; orr x1,x1,x2; msr sctlr_el1,x1; isb; ldr w22,[x23],#4   ( table -- )
CODE MMU
  8B160280 AA1403E1 91480282 D5087621 91004021 EB02003F 54FFFFA3 D5033F9F
  D5182000 D29FE001 F2A00881 D518A201 5286A401 72A01001 D5182041 D508871F D508751F
  D5033F9F D5033FDF D5381001 528200A2 AA020021 D5181001 D5033FDF B84046F6 ;
1FE000 DUP MAP MMU

\ --- timer ---
\ Primitives jump to next through X25. The interrupt only points X25 at
\ DETOUR, which undoes that and has the VM call TICK, so no word is ever cut
\ in half. The zeros are GICC, the period and DETOUR, filled in below.
\ stp x0,x1,[sp,#-16]!; ldr w0,GICC; ldr w1,[x0,#12]; ldr w25,period;
\ msr cntv_tval_el0,x25; isb; str w1,[x0,#16]; ldr w25,DETOUR;
\ ldp x0,x1,[sp],#16; eret
CODE TIMER A9BF07E0 18000120 B9400C01 18000119 D51BE319 D5033FDF B9001001
  180000B9 A8C107E0 D69F03E0 00000000 00000000 00000000 ;
\ sub x25,x30,#30; ldr w0,TICK; add x1,x25,#8 (dispatch); br x1
CODE DETOUR D100C3D9 18000060 91002321 D61F0020 00000000 ;
\ msr cntv_tval_el0,x22; mov w0,#1; msr cntv_ctl_el0,x0; ldr w22,[x23],#4   ( ticks -- )
CODE COUNTDOWN D51BE316 52800020 D51BE320 B84046F6 ;
CODE EI D50346FF ;          \ msr daifclr,#6
CODE DI D50342DF ;          \ msr daifset,#2

\ --- faults become errors ---
10A000 CONSTANT BAD         \ the syndrome and the address of the last fault
: FAULT
  ." CPU fault"  BAD @ 1A RSHIFT 25 = IF    \ a load or store
    BAD @ 40 AND IF ." : write to " ELSE ." : read of " THEN  BAD 4 + @ PHYS U.
  THEN FAIL ;
\ Runs in VECTORS. Trusts no register, and uses spare stacks, as THROW
\ restores the real ones.
\ adrp x20,-10B pages; mrs x0,esr_el1; mrs x1,far_el1; add x2,x20,#10A000;
\ stp w0,w1,[x2]; add x2,x20,#10B000; mov sp,x2; sub x30,x20,#F00 (ops);
\ sub x25,x30,#30; add x23,x20,#E8000; add x24,x20,#F8000; ldr w21,FAULT;
\ msr daifclr,#6; br x25
CODE OOPS B0FFF7B4 D5385200 D5386001 91442A82 29000440 91442E82 9100005F D13C029E
  D100C3D9 9143A297 9143E298 18000075 D50346FF D61F0320 00000000 ;

: INTERRUPTS
  DI  0 IN> ! 0 OUT> ! 0 CTL ! 0 HOLD ! 0 LATE !
  ['] FAULT ['] OOPS 3C + !  ['] TICK ['] DETOUR 14 + !
  GICC ORIGIN + ['] TIMER 2C + !  HZ 12 / ['] TIMER 30 + !
  ['] DETOUR 4 + ORIGIN + ['] TIMER 34 + !
  ['] OOPS HANDLE-ALL  ['] TIMER 5 HANDLE     \ interrupt, on the stack in use
  ['] TIMER HERE SYNC  HANDLERS
  20 FOR -1 GICD 17C + R@ 4 * + ! NEXT      \ off with all the loader used
  0 GICD 400 + VTIMER -4 AND + !  1 VTIMER LSHIFT GICD 100 + !
  1 GICD !  FF GICC 4 + !  1 GICC !
  1 COUNTDOWN EI ;
INTERRUPTS
