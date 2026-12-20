\ cores.fth: the other CPU cores, for work that can be split.
\     ' JOB 2 ON-CORE  2 DONE? .     core 2 runs JOB ( core -- ), we go on
\     2 WAIT-CORE                    until it is done
\     ' JOB EVERYWHERE               every core that is up, and this one, then wait
\ A core that is off, or too hot, is no error: ON-CORE then runs the job here. Jobs that
\ take the next piece of work with CLAIM need not know how many they are, or how fast.
\
\ Every core runs the same words in the same memory, with stacks of its own. It has no
\ CATCH, no input and no Ctrl-C: a job may compute, use @ and !, and call words that do.
\ The cores that are on stay in CORES: never forget or overwrite this file once one is.
\ NOT in a job: EMIT and all that prints, KEY, MS with TICK, HERE , and everything that
\ compiles or parses, ERROR THROW CATCH, PAD-like buffers and VARIABLEs that another core
\ uses too, the drivers (USB, PMIC@, RPM, SEND, GPU, storage). A fault ends the job only:
\ .CORES tells where.
\ Before it: HOT? ( -- f ), see heat.fth. After it: what starts a core, see smp.fth.
HEX
VARIABLE STARTER  0 STARTER !        \ ( core entry -- ok? ) entry: physical address

\ --- what they share ---
\ The exception vectors of these cores. The room of the 4 we do not use has a block of 40
\ bytes, a cache line, for each core:
\ 0 its job or 0, 4 is it up, 8 why the last job died (-1 stopped) and C at which address,
\ 10 its stacks, 18 its bit at the interrupt controller, 1C orders: 1 pause, 2 give up,
\ 20 where the job died. Block 0, as we need none: 0 base, 4 page tables, 8 GICD, C GICC,
\ 10 what to go on with after a job, 14 and that
HERE 7FF + -800 AND DUP 400 + HERE - ALLOT CONSTANT CORES
: CORE#    ( core -- a ) 40 * CORES + ;
CREATE CORE-STACKS 5040 ALLOT        \ 1000 each: 900 data, 600 return, 100 for interrupts
\ build/hw/cores/asm/cores.s is the source of all machine code here. In order:
\ 200 a fault: note it and go to park; self: which core am I; park: up, no job, tell all;
\ 280 an interrupt, only ever our signal: obey the orders, so wait, go on or give up;
\ 2D0 idle: wait for a job; go: forget old translations and code, empty stacks, run it;
\ 330 entry, from the firmware: to EL1, floating point, vectors, MMU and caches as on the
\ first core, interrupt 1 on, park. It must not touch memory that only a cache knows yet
CREATE CORE-CODE                     \ data, as CODE typed at the console must fit in one line
  D5385203 , D5386004 , 14000008 , D538C001 , D53800A2 , 53083C40 , 12001C42 , 0B000840 , 8B001829 , D65F03C0 ,
  97FFFFF9 , D5384025 , 29011123 , B9002125 , D5034FDF , 97FFFFF4 , 52800022 , B9000522 , 889FFD3F , D5033F9F ,
  D503209F , 1400001F , D503201F , D503201F , D503201F , D503201F , D503201F , D503201F , D503201F , D503201F ,
  D503201F , D503201F ,
  A9BD07E0 , A90127E2 , F90013FE , D538C001 , B9400C20 , B9400C02 , B9001002 , 97FFFFDC , B9401D20 , 340000E0 ,
  37080060 , D503205F , 17FFFFFC , 12800003 , 52800004 , 17FFFFDB , A94127E2 , F94013FE , A8C307E0 , D69F03E0 ,
  B9401D25 , 35000065 , 88DFFD2A , 3500006A , D503205F , 17FFFFFB ,
  D508871F , D503379F , D508751F , D503379F , D5033FDF , B9400034 , D13C029E , D100C3D9 , 29426137 , 91040302 ,
  9100005F , 2A0003F6 , 5280001B , B9401035 , 2A0A03E0 , 91002321 , D50342FF , D61F0020 ,
  D5034FDF , D5384241 , F100203F , 54000121 , D2B00001 , D51C1101 , D51CE07F , D28078A1 , D51C4001 , 10000061 ,
  D51C4021 , D69F03E0 , D50041BF , 52810001 , 72A61A01 , D5181001 , D2A00600 , D5181040 , 10FFE441 , D518C001 ,
  B9400420 , D5182000 , D29FE000 , F2A00880 , D518A200 , 5286A400 , 72A01000 , D5182040 , D508871F , D508751F ,
  D5033F9F , D5033FDF , D5381000 , 528200A2 , AA020000 , D5181000 , D5033FDF , 97FFFF92 , B9400825 , 52800046 ,
  B90100A6 , 396000A7 , B9001927 , B9400C25 , 52801FE6 , B90004A6 , 52800026 , B90000A6 , 17FFFF92 ,
130 CONSTANT ENTRY-AT
CODE JOB-DONE D538C001 9108E021 D61F0020 ;      \ mrs x1,vbar_el1; add x1,x1,#park; br x1
\ ( n a -- ) all we wrote before is seen first, then it, then whoever waits looks again
\ ldr w0,[x23],#4; add x1,x20,x22; stlr w0,[x1]; dsb sy; sev; ldr w22,[x23],#4
CODE JOB!  B84046E0 8B160281 889FFC20 D5033F9F D503209F B84046F6 ;
\ ( a -- n ) and then all that was written before it: add x1,x20,x22; ldar w22,[x1]
CODE JOB@  8B160281 88DFFC36 ;
\ ( a -- n ) the number there, and 1 more for the next who asks, whichever core it is
\ add x3,x20,x22; 1: ldaxr w22,[x3]; add w1,w22,#1; stlxr w2,w1,[x3]; cbnz w2,1b
CODE CLAIM  8B160283 885FFC76 110006C1 8802FC61 35FFFFA2 ;
CODE BARRIER D5033BBF ;              \ dmb ish: for jobs that talk to each other
\ ( a u -- ) to memory itself, for a core with its caches off: dc cvac, then dsb sy
CODE CLEAN-OUT B84046E1 8B010281 D50B7A21 91010021 710102D6 54FFFFA8 D5033F9F B84046F6 ;

: CORES-SETUP
  CORES 400 ERASE  CORE-CODE CORES 200 + 1F4 MOVE
  ORIGIN CORES !  ORIGIN 1FE000 + CORES 4 + !  GICD ORIGIN + CORES 8 + !  GICC ORIGIN + CORES C + !
  CORES 14 + CORES 10 + !  ['] JOB-DONE CORES 14 + !
  6 1 BEGIN 2DUP > WHILE
    DUP 1000 * CORE-STACKS 3F + -40 AND + ORIGIN +
    OVER CORE# 2DUP SWAP 700 - SWAP 10 + !  SWAP 100 - SWAP 14 + !  1+
  REPEAT 2DROP  CORES CORES 400 + SYNC ;
CORES-SETUP

\ --- using them ---
: RUNS?      ( core -- f ) DUP 1 6 WITHIN IF CORE# 4 + JOB@ 0= 0= ELSE DROP 0 THEN ;
: DONE?    ( core -- f ) DUP RUNS? IF CORE# JOB@ 0= ELSE DROP -1 THEN ;
: #UP      ( -- n ) 0 5 FOR R@ RUNS? - NEXT ;
: BUSY?    ( -- f ) 0 5 FOR R@ DONE? 0= OR NEXT ;
: TELL-CORE    ( n core -- ) \ the interrupt makes it look
  SWAP OVER CORE# 1C + JOB!  CORE# 18 + @ 10 LSHIFT 1 OR  GICD F00 + ! ;
: TELL-CORES   ( n -- ) 5 FOR R@ RUNS? IF DUP R@ TELL-CORE THEN NEXT DROP ;
\ Heat. Jobs pause where they are while it is too hot and go on when it is not. TICK calls
\ this too, so nobody has to wait for them or think of it
VARIABLE PAUSED                        \ -1: all paused
VARIABLE LOOKED
: MIND-HEAT    ( -- )
  TICKS LOOKED @ - HZ 4 / U< IF EXIT THEN  TICKS LOOKED !
  BUSY? PAUSED @ OR IF HOT? DUP PAUSED @ = IF DROP ELSE DUP PAUSED ! 1 AND TELL-CORES THEN THEN ;
: CORE-TICK TICK MIND-HEAT ;
' CORE-TICK ' DETOUR 14 + !
: WAIT-CORE ( core -- ) BEGIN DUP DONE? 0= WHILE MIND-HEAT REPEAT DROP ;
: ON-CORE  ( xt core -- ) \ xt ( core -- )
  DUP WAIT-CORE  DUP RUNS? PAUSED @ 0= AND IF 0 OVER CORE# 8 + !  CORE# JOB! ELSE SWAP EXECUTE THEN ;
: EVERYWHERE ( xt -- )
  PAUSED @ 0= IF 5 FOR R@ RUNS? IF DUP R@ ON-CORE THEN NEXT THEN
  0 SWAP EXECUTE  5 FOR R@ WAIT-CORE NEXT ;
: STOP-CORE ( core -- ) \ gives its job up, wherever it is
  DUP DONE? IF DROP EXIT THEN
  2 OVER TELL-CORE  64 FOR DUP DONE? 0= IF 1 MS THEN NEXT
  DUP DONE? IF 0 SWAP CORE# 1C + JOB! ELSE 0 SWAP CORE# 4 + ! THEN ;    \ no answer: it is gone
: CORE-ON  ( core -- ok? )
  DUP RUNS? IF DROP -1 EXIT THEN  DUP 1 6 WITHIN 0= IF DROP 0 EXIT THEN
  DUP CORE# 0 OVER 4 + ! 0 OVER 1C + ! -1 SWAP !
  CORES 400 CLEAN-OUT  1FE000 2000 CLEAN-OUT
  DUP CORES 200 + ENTRY-AT + ORIGIN + STARTER @ ?DUP IF EXECUTE ELSE 2DROP 0 THEN 0= IF DROP 0 EXIT THEN
  64 FOR DUP RUNS? 0= IF 1 MS THEN NEXT RUNS? ;
: .CORES   ( -- )
  1 BEGIN DUP 6 < WHILE
    ." core " DUP . DUP RUNS? 0= IF ." off" ELSE
      DUP DONE? IF ." idle" ELSE ." busy" THEN
      DUP CORE# 8 + @ ?DUP IF -1 = IF ." , last job stopped" ELSE
        ." , last job: fault " DUP CORE# 8 + @ U. ." at " DUP CORE# 20 + @ PHYS U.
        ." address " DUP CORE# C + @ PHYS U. THEN THEN
    THEN CR 1+
  REPEAT DROP PAUSED @ IF ." paused: too hot" CR THEN ;
