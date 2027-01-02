\ smp.fth: how the cores of the MSM8992 are started, for cores.fth.
\     1 CORE-ON .                    1 to 3: the small ones (Cortex-A53), like the first
\ 4 and 5, the big ones (Cortex-A57), have a rail and a clock of their own. Their start is here, but
\ has never run: without  -1 BIG-TOO !  it is refused, and the word does the job on core 0.
\ As Google's kernel does (cpu_ops.c, scm-boot.c, cpu_pwr_ctl.c, spm_devices.c): the secure
\ firmware is told where the core is to begin, then we close its power switches in steps and
\ take it out of reset. There is no PSCI. Once on, a core stays on; without work it sleeps
\ in WFE. No clock or voltage is ours: small cores run with the clock and rail of the first;
\ the big ones' rail and clock get the only values the kernel gives them before its drivers run.
HEX
\ ( x2 x3 x4 x5 kinds function -- error result ) mov w0,w22; ldp w1,w5,[x23];
\ ldp w4,w3,[x23,#8]; ldr w2,[x23,#16]; mov x6,#0; 1: smc #0; cmp x0,#1 (interrupted);
\ b.eq 1b; str w0,[x23,#16]!; mov w22,w1
CODE BOOT-SMC 2A1603E0 294016E1 29410EE4 B94012E2 D2800006 D4000003 F100041F 54FFFFC0 B8010EE0 2A0103F6 ;
: GRANTED?     ( error result -- f ) SWAP 0= AND 0= 0= ;
\ This firmware refuses 64 bit calls (42000601 gives -1), so all are 32 bit ones, see scm.c
: CAN-BOOT? ( -- f ) 2000111 0 0 0 1 82000601 BOOT-SMC GRANTED? ;    \ does it know the call below?
\ Arguments 4 to 6 are 32 bits each in memory: which cluster of clusters; unused; cold
\ start, and for us, not for the secure side
HERE 3F + -40 AND DUP 40 + HERE - ALLOT CONSTANT BOOT-ARGS
: TELL-ENTRY ( core entry -- ok? )
  BOOT-ARGS 40 ERASE  1 BOOT-ARGS !  -1 BOOT-ARGS 4 + !  3 BOOT-ARGS 8 + !
  BOOT-ARGS 40 CLEAN-OUT
  SWAP 4 U/MOD SWAP 1 SWAP LSHIFT SWAP 1 SWAP LSHIFT   \ bits: core, cluster
  BOOT-ARGS ORIGIN + 6 2000111 BOOT-SMC DROP 0= ;
\ One register, F911210C, only the firmware may touch. Bit 0 wakes a cache that sleeps
: L2-KICK  ( f -- )
  F911210C 0 0 0 1 82000501 BOOT-SMC SWAP IF 2DROP EXIT THEN  -2 AND OR
  F911210C SWAP 0 0 2 82000502 BOOT-SMC 2DROP ;

: MICROS   ( n -- ) HZ F4240 / 1+ * TICKS BEGIN 2DUP TICKS SWAP - U< UNTIL 2DROP ;
VARIABLE REGS-AT                     \ a block of registers
: REGS-OF     ( physical -- ) PHYS REGS-AT ! ;
: REG      ( n offset us -- ) >R REGS-AT @ + ! DSB R> MICROS ;    \ and wait so many microseconds
\ The second level cache of 4 cores or 2, and what controls its power
: L2-ON?   ( -- f ) REGS-AT @ 14 + @ 10000200 AND 10000200 = ;
: ASLEEP?  ( control -- f ) C + PHYS @ FFFF0000 AND 0= 0= ;
: L2-AWAKE ( control -- ok? )
  DUP ASLEEP? IF 1 L2-KICK 64 FOR DUP ASLEEP? IF A MICROS THEN NEXT THEN ASLEEP? 0= ;
: BIG-L2   ( -- ok? )
  F900F000 REGS-OF L2-ON? IF F9013000 L2-AWAKE EXIT THEN
  6 54 5 REG                         \ clock: 600 MHz from the PLL that everyone uses
  2 210 0 REG                        \ the control block does not mind requests of others
  F9013000 REGS-OF  B8 1C 7D0 REG  30080 1C 7D0 REG          \ the rail: its voltage, then on
  F900F000 REGS-OF
  0 284 0 REG  400000 C 0 REG        \ the cores clear their L1; no debugger
  29716 14 8 REG  23716 14 0 REG  2371E 14 8 REG  2371C 14 4 REG \ supply, clamps, memory
  2361C 14 2 REG  22218 14 4 REG  10022218 14 0 REG       \ logic, out of reset, the core rail
  0 C 0 REG  L2-ON? ;
: SMALL-L2 ( -- ok? ) F900D000 REGS-OF L2-ON? IF F9012000 L2-AWAKE ELSE 0 THEN ;    \ it is ours
: CORE-POWER ( core -- )
  10000 * F908B000 + REGS-OF
  1 14 1 REG  3 14 1 REG             \ the switch: a few transistors, then all
  79 4 2 REG  7D 4 2 REG             \ memory
  3D 4 0 REG  3C 4 1 REG  C 4 0 REG  8C 4 0 REG           \ clamps, reset, power is up
  0 L2-KICK ;
VARIABLE BIG-TOO  0 BIG-TOO !
: MSM-START ( core entry -- ok? )
  OVER 3 > BIG-TOO @ 0= AND IF 2DROP 0 EXIT THEN
  OVER 10000 * F908B004 + PHYS @ FF AND 8C = IF 2DROP -1 EXIT THEN   \ on already: wait for it
  CAN-BOOT? 0= IF 2DROP 0 EXIT THEN
  OVER SWAP TELL-ENTRY 0= IF DROP 0 EXIT THEN
  DUP 4 < IF SMALL-L2 ELSE BIG-L2 THEN IF CORE-POWER -1 ELSE DROP 0 THEN ;
' MSM-START STARTER !

\ --- stock-voltage cluster clocks & smooth thermal governor ---
\ Bootloader leaves A53 on 1.005 V (0xB9) at 768 MHz and BIG-L2 sets A57 on
\ 1.000 V (0xB8) at 600 MHz. Both rails stay untouched at stock voltages.
VARIABLE SMALL-STEP  -1 SMALL-STEP !
VARIABLE BIG-STEP    -1 BIG-STEP !
VARIABLE TURBO-ON?    0 TURBO-ON? !
VARIABLE TURBO-BOX    0 TURBO-BOX !
VARIABLE TURBO-COOL   0 TURBO-COOL !
VARIABLE PLL-AT  VARIABLE PLL-MUX
: PLL-SET  ( l-val user-ctl pll mux -- )
  PLL-MUX !  PLL-AT !
  6 PLL-MUX @ ! DSB 1 MS
  0 PLL-AT @ ! DSB
  PLL-AT @ 10 + !  PLL-AT @ 4 + !  0 PLL-AT @ 8 + !  0 PLL-AT @ C + !  4D6968 PLL-AT @ 14 + ! DSB
  2 PLL-AT @ ! DSB 1 MS  6 PLL-AT @ ! DSB 1 MS
  A FOR PLL-AT @ @ 80000000 AND 0= IF 1 MS THEN NEXT
  7 PLL-AT @ ! DSB 1 MS  4 PLL-MUX @ ! DSB 1 MS ;
: SMALL-RATE ( step -- )
  DUP SMALL-STEP @ = IF DROP EXIT THEN DUP SMALL-STEP !
  DUP 2 = IF DROP 41 1F ELSE 1 = IF 64 11F ELSE 50 11F THEN THEN
  F9015000 PHYS F900D054 PHYS PLL-SET ;
: BIG-RATE ( step -- )
  4 RUNS? 0= IF DROP EXIT THEN
  DUP BIG-STEP @ = IF DROP EXIT THEN DUP BIG-STEP !
  DUP 0= IF DROP 6 F900F054 PHYS ! DSB 0 F9016000 PHYS ! DSB EXIT THEN
  DUP 3 = IF DROP 4B 1F ELSE 2 = IF 3C 1F ELSE 64 11F THEN THEN
  F9016000 PHYS F900F054 PHYS PLL-SET ;
: TURBO-CORE! ( core -- ) TURBO-BOX @ ?DUP IF ! ELSE DROP THEN ;
: TURBO-CORE@ ( -- core ) TURBO-BOX @ ?DUP IF @ ELSE 0 THEN ;
\ Smart thermal governor: runs EL0 boxes on Cortex-A57 (1440/1152/960 MHz)
\ while cool, then fails over to Cortex-A53 @ 1248 MHz (cooler & faster than
\ throttled 600 MHz A57) until the big cluster cools below 64 C.
: THERM-GOVERN ( -- )
  TURBO-ON? @ 0= IF EXIT THEN
  4 DONE? 0= IF EXIT THEN
  HOTTEST DUP -14 < IF DROP 0 TURBO-CORE! 0 BIG-RATE 0 SMALL-RATE -1 TURBO-COOL ! EXIT THEN
  DUP 46 < 0= IF
    TURBO-CORE@ 4 = IF 0 TURBO-CORE! -1 TURBO-COOL ! THEN
    0 BIG-RATE
    DUP 4E < 0= IF DROP 0 SMALL-RATE EXIT THEN
    4A < IF 2 SMALL-RATE ELSE 1 SMALL-RATE THEN EXIT
  THEN
  TURBO-COOL @ IF
    DUP 40 < IF
      0 TURBO-COOL !
      DUP 39 < IF DROP 2 SMALL-RATE 3 BIG-RATE ELSE DROP 1 SMALL-RATE 2 BIG-RATE THEN
      4 TURBO-CORE! EXIT
    THEN
    DROP 0 BIG-RATE 2 SMALL-RATE EXIT
  THEN
  DUP 42 < 0= IF DROP 1 BIG-RATE 1 SMALL-RATE EXIT THEN
  DUP 3C < 0= IF
    BIG-STEP @ 2 < IF 3F < IF 2 BIG-RATE 1 SMALL-RATE THEN ELSE DROP 2 BIG-RATE 1 SMALL-RATE THEN EXIT
  THEN
  39 < IF 3 BIG-RATE 2 SMALL-RATE THEN ;
: TURBO ( -- ok? )
  TURBO-ON? @ IF -1 EXIT THEN
  -1 BIG-TOO !  4 CORE-ON 0= IF 0 EXIT THEN
  S" BOX-CORE" FIND DUP IF 4 + @ EXECUTE ELSE DROP 0 THEN TURBO-BOX !
  0 TURBO-COOL !  4B HOT-AT !  41 COOL-AT !  -1 TURBO-ON? !
  ['] THERM-GOVERN 'HEAT-STEP !
  2 SMALL-RATE  3 BIG-RATE  4 TURBO-CORE!  -1 ;
: UN-TURBO ( -- )
  0 TURBO-ON? !  0 'HEAT-STEP !  0 TURBO-COOL !  0 TURBO-CORE!
  0 BIG-RATE  0 SMALL-RATE  37 HOT-AT !  30 COOL-AT ! ;
