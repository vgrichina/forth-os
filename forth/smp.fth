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
