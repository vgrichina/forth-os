\ arm64.fth: machine code words for AArch64.

\ The hex is one 8 digit word per instruction, as in the ARM manual. CODE
\ appends D65F03C0 = ret, the VM's EXIT, so X30 must survive. W22 = top of
\ stack, X23 = rest, X24 = return stack, X20 = base, X25 = next, X0..X17 free.
\ The upper half of X22 must stay 0.
: OP,      ( a u -- ) 2DUP NUMBER >R OVER 8 = R> AND IF , 2DROP ELSE DROP ERROR-HOOK THEN ;
: CODE     ['] OP, MACHINE D65F03C0 , REVEAL ;
\ The VM has turned the caches off, so SYNC needs none itself. Once they are
\ on, code just written must go from the data cache to the instruction cache.
\ add x1,x20,x22; ldp w0,w22,[x23],#8; add x0,x20,x0; 1: dc cvau,x0;
\ add x0,x0,#16; cmp x0,x1; b.lo 1b; dsb ish; ic iallu; dsb ish; isb   ( from to -- )
CODE SYNC
  8B160281 28C15AE0 8B000280 D50B7B20 91004000 EB01001F 54FFFFA3
  D5033B9F D508751F D5033B9F D5033FDF ;
: CODE     CODE LATEST @ HERE SYNC ;

\ ldr w0,[x23],#4; eor w22,w0,w22
CODE XOR B84046E0 4A160016 ;
\ ldr w0,[x23],#4; cmp w0,w22; csetm w22,lt
CODE < B84046E0 6B16001F 5A9FA3F6 ;
\ ldr w0,[x23],#4; lsl/lsr w22,w0,w22
CODE LSHIFT B84046E0 1AD62016 ;
CODE RSHIFT B84046E0 1AD62416 ;
\ ( lo hi u -- rem quot ) overflow or u=0 gives 0 -1
\ ldp w1,w0,[x23]; cmp w1,w22; b.hs +7; orr x0,x0,x1,lsl #32; udiv x1,x0,x22;
\ msub w0,w1,w22,w0; str w0,[x23,#4]!; mov w22,w1; ret;
\ str wzr,[x23,#4]!; mov w22,#-1
CODE UM/MOD 294002E1 6B16003F 540000E2 AA018000 9AD60801
  1B168020 B8004EE0 2A0103F6 D65F03C0 B8004EFF 12800016 ;
\ sub w0,w23,w20; str w22,[x23,#-4]!; mov w22,w0
CODE SP@ 4B1402E0 B81FCEF6 2A0003F6 ;
\ add x23,x20,x22; ldr w22,[x23,#-4]
CODE SP! 8B160297 B85FC2F6 ;
\ RP@ RP! skip over their own return address
\ str w22,[x23,#-4]!; add w0,w24,#4; sub w22,w0,w20
CODE RP@ B81FCEF6 11001300 4B140016 ;
\ ldr w0,[x24]; add x24,x20,x22; str w0,[x24,#-4]!; ldr w22,[x23],#4
CODE RP! B9400300 8B160298 B81FCF00 B84046F6 ;
\ str w22,[x23,#-4]!; mov w22,w20   ( -- physical address of the base )
CODE ORIGIN B81FCEF6 2A1403F6 ;
: PHYS    ORIGIN - ;   \ physical address to offset; wraps below the base
VARIABLE CORE-VIEW  0 CORE-VIEW !     \ from a word of the core to where it can be written, see pages.fth
: CORE!   ( n a -- ) DUP 100000 U< IF CORE-VIEW @ + THEN ! ;

\ --- time ---
\ str w22,[x23,#-4]!; mrs x22,cntvct_el0; mov w22,w22   ( -- n ) rising
CODE TICKS B81FCEF6 D53BE056 2A1603F6 ;
\ str w22,[x23,#-4]!; mrs x22,cntfrq_el0   ( -- ticks per second )
CODE HZ B81FCEF6 D53BE016 ;
: MS      ( n -- )
  FOR TICKS BEGIN DUP TICKS SWAP - HZ 0 3E8 UM/MOD NIP U< 0= UNTIL DROP NEXT ;

\ --- exceptions: 16 vectors of 80 bytes; the code runs there, not in place ---
10B000 CONSTANT VECTORS     \ below it the stack of interrupt handlers
: HANDLE   ( xt vector -- ) 80 * VECTORS + SWAP 4 + SWAP 80 MOVE ;
: HANDLE-ALL ( xt -- ) 10 FOR DUP R@ 1- HANDLE NEXT DROP ;
\ add x0,x20,x22; msr vbar_el1,x0; mov sp,x0; isb; ldr w22,[x23],#4
CODE VBAR! 8B160280 D518C000 9100001F D5033FDF B84046F6 ;
: HANDLERS VECTORS DUP 800 + SYNC  VECTORS VBAR! ;   \ use them

\ --- memory ---
\ Address = memory, as the board's MAP says. With the MMU off all memory counts as a
\ device: slow, and a cell that is not aligned is a fault. The board's file turns
\ it on as soon as it can.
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
