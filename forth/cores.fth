\ cores.fth: the other CPU cores, for work that can be split.
\     1 CORE-ON .                    wakes core 1 for good: -1 if it is there
\     ' JOB 2 ON-CORE  2 DONE? .     core 2 runs JOB ( core -- ), we go on
\     2 WAIT-CORE                    until it is done. 2 STOP-CORE ends it wherever it is
\     ' JOB EVERYWHERE               every core that is up, and this one, then wait
\ A core that is off, or too hot, is no error: ON-CORE then runs the job here. Jobs that
\ take the next piece of work with CLAIM need not know how many they are, or how fast.
\
\ Every core runs the same words in the same memory, with stacks of its own. It has no
\ CATCH, no input and no Ctrl-C: a job may compute, use @ and !, and call words that do.
\ The cores that are on stay in CORES: never forget or overwrite this file once one is.
\ NOT in a job: EMIT and all that prints, KEY, TICK, HERE , and everything that compiles
\ or parses, ERROR THROW CATCH, PAD-like buffers and VARIABLEs that another core uses too,
\ the drivers (USB, PMIC@, RPM, SEND, GPU, storage). A fault ends the job only: .CORES
\ tells where. So does forgetting its words: the next TICK sees that and stops it.
\ Before it: HOT? ( -- f ), see heat.fth. After it: what starts a core, see smp.fth.
HEX
VARIABLE STARTER  0 STARTER !        \ ( core entry -- ok? ) entry: physical address

\ --- what they share ---
\ The exception vectors of these cores. The room of the 4 we do not use has a block of 40
\ bytes, a cache line, for each core:
\ 0 its job or 0, 4 is it up, 8 why the last job died (-1 stopped) and C at which address,
\ 10 its stacks, 18 its bit at the interrupt controller, 1C not 0: stop the job,
\ 20 where the job died. Block 0, as we need none: 0 base, 4 page tables, 8 GICD, C GICC,
\ 10 what to go on with after a job, 14 and that, 18 not 0: all jobs pause
\ Who writes: 0 and 1C core 0 sets, the core clears, 1C first; 4 8 C 18 20 the core
HERE 7FF + -800 AND DUP 440 + HERE - ALLOT CONSTANT CORES
: CORE#    ( core -- a ) 40 * CORES + ;
CREATE CORE-STACKS 5040 ALLOT        \ 1000 each: 900 data, 600 return, 100 for interrupts
\ build/hw/cores/asm/cores.s is the source of all machine code here. In order:
\ 200 a fault: note it and go to park; self: which core am I; park: up, no job, tell all;
\ 280 an interrupt, only ever our signal: stop, or wait while all pause, or go on;
\ 2D4 idle: wait for a job; go: forget old translations and code, empty stacks, run it;
\ 344 entry, from the firmware: to EL1, floating point (usual rounding), vectors, MMU and caches as on the
\ first core, interrupt 1 on, park. It must not touch memory that only a cache knows yet
CREATE CORE-CODE                     \ data, as CODE typed at the console must fit in one line
  D5385203 , D5386004 , 14000008 , D538C001 , D53800A2 , 53083C40 , 12001C42 , 0B000840 , 8B001829 , D65F03C0 ,
  97FFFFF9 , D5384025 , 29011123 , B9002125 , D5034FDF , 97FFFFF4 , 52800022 , B9000522 , B9001D3F , 889FFD3F ,
  D5033F9F , D503209F , 1400001F , D503201F , D503201F , D503201F , D503201F , D503201F , D503201F , D503201F ,
  D503201F , D503201F ,
  A9BD07E0 , A90127E2 , F90013FE , D538C001 , B9400C20 , B9400C02 , B9001002 , 97FFFFDC , B9401D20 , 350000A0 ,
  B9401820 , 340000C0 , D503205F , 17FFFFFB , 12800003 , 52800004 , 17FFFFDA , A94127E2 , F94013FE , A8C307E0 , D69F03E0 ,
  91007123 , 88DFFC65 , 88DFFD2A , 34000085 , 35FFFEAA , B9001D3F , 17FFFFFA , 3500006A , D503205F , 17FFFFF7 ,
  D508871F , D503379F , D508751F , D503379F , D5033FDF , B9400034 , D13C029E , D100C3D9 , 29426137 , 91040302 ,
  9100005F , 2A0003F6 , 5280001B , B9401035 , 2A0A03E0 , 91002321 , D50342FF , D61F0020 ,
  D5034FDF , D5384241 , F100203F , 54000121 , D2B00001 , D51C1101 , D51CE07F , D28078A1 , D51C4001 , 10000061 ,
  D51C4021 , D69F03E0 , D50041BF , 52810001 , 72A61A01 , D5181001 , D2A00600 , D5181040 , 10FFE3A1 , D518C001 ,
  B9400420 , D5182000 , D29FE000 , F2A00880 , D518A200 , 5286A380 , 72A01000 , D5182040 , D508871F , D508751F ,
  D5033F9F , D5033FDF , D51B441F , D5381000 , 528200A2 , AA020000 , D5181000 , D5033FDF , 97FFFF8C , B9400825 , 52800046 ,
  B90100A6 , 396000A7 , B9001927 , B9400C25 , 52801FE6 , B90004A6 , 52800026 , B90000A6 , 17FFFF8C ,
HERE CORE-CODE - CONSTANT CODE-SIZE
344 CONSTANT ENTRY-AT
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

CORES 18 + CONSTANT PAUSED             \ -1: all paused
: CORES-SETUP
  CORES 440 ERASE  CORE-CODE CORES 200 + CODE-SIZE MOVE
  ORIGIN CORES !  ORIGIN 1FE000 + CORES 4 + !  GICD ORIGIN + CORES 8 + !  GICC ORIGIN + CORES C + !
  CORES 14 + CORES 10 + !  ['] JOB-DONE CORES 14 + !
  6 1 BEGIN 2DUP > WHILE
    DUP 1000 * CORE-STACKS 3F + -40 AND + ORIGIN +
    OVER CORE# 2DUP SWAP 700 - SWAP 10 + !  SWAP 100 - SWAP 14 + !  1+
  REPEAT 2DROP  CORES CORES 440 + SYNC ;
CORES-SETUP

\ --- using them ---
: RUNS?      ( core -- f ) DUP 1 6 WITHIN IF CORE# 4 + JOB@ 0= 0= ELSE DROP 0 THEN ;
: DONE?    ( core -- f ) DUP RUNS? IF CORE# JOB@ 0= ELSE DROP -1 THEN ;
: #UP      ( -- n ) 0 5 FOR R@ RUNS? - NEXT ;
: BUSY?    ( -- f ) 0 5 FOR R@ DONE? 0= OR NEXT ;
: TELL-CORE ( core -- ) \ the interrupt makes it look
  CORE# 18 + @ 10 LSHIFT 1 OR  GICD F00 + ! ;
: STOPPED? ( core -- f ) DUP DONE? SWAP CORE# 1C + JOB@ 0= AND ;
: STOP-CORE ( core -- ) \ gives its job up, wherever it is
  DUP DONE? IF DROP EXIT THEN
  1 OVER CORE# 1C + JOB!  DUP TELL-CORE
  64 FOR DUP STOPPED? 0= IF 1 MS THEN NEXT
  DUP STOPPED? IF DROP ELSE 0 SWAP CORE# 4 + ! THEN ;    \ no answer: it is gone
: STOP-CORES ( -- ) 5 FOR R@ STOP-CORE NEXT ;
\ Heat. Jobs pause where they are while it is too hot and go on when it is not. TICK calls
\ this too, so nobody has to wait for them or think of it
VARIABLE HEAT-SEEN
VARIABLE 'HEAT-STEP  0 'HEAT-STEP !
: MIND-HEAT    ( -- )
  TICKS HEAT-SEEN @ - HZ 4 / U< IF EXIT THEN  TICKS HEAT-SEEN !
  'HEAT-STEP @ ?DUP IF EXECUTE THEN
  BUSY? PAUSED @ OR IF HOT? DUP PAUSED @ = IF DROP ELSE
    PAUSED JOB!  5 FOR R@ RUNS? IF R@ TELL-CORE THEN NEXT THEN THEN ;
\ The words of a program go when it ends, and its jobs with them, before others take the
\ room. The 2 MB at 2A00000 are where drivers stay although HERE goes back, and the browser from 4000000, see reside.fth
: GONE?    ( xt -- f ) DUP HERE U< 0=  SWAP DUP 2A00000 2C00000 WITHIN  SWAP 4000000 4800000 WITHIN OR 0= AND ;
: CORE-TICK ( -- )
  TICK MIND-HEAT  5 FOR R@ DONE? 0= IF R@ CORE# JOB@ GONE? IF R@ STOP-CORE THEN THEN NEXT ;
: WAIT-CORE ( core -- ) BEGIN DUP DONE? 0= WHILE MIND-HEAT REPEAT DROP ;
: ON-CORE  ( xt core -- ) \ xt ( core -- )
  DUP WAIT-CORE  DUP RUNS? PAUSED @ 0= AND IF 0 OVER CORE# 8 + !  CORE# JOB! ELSE SWAP EXECUTE THEN ;
: ALL-RUN  ( xt -- )
  PAUSED @ 0= IF 5 FOR R@ RUNS? IF DUP R@ ON-CORE THEN NEXT THEN
  0 SWAP EXECUTE  5 FOR R@ WAIT-CORE NEXT ;
: EVERYWHERE ( xt -- ) ['] ALL-RUN CATCH ?DUP IF STOP-CORES THROW THEN ;  \ an error here or Ctrl-C ends all
: CORE-ON  ( core -- ok? )
  DUP RUNS? IF DROP -1 EXIT THEN  DUP 1 6 WITHIN 0= STARTER @ 0= OR IF DROP 0 EXIT THEN
  ['] CORE-TICK ['] DETOUR 14 + !  CORES 440 CLEAN-OUT  1FD000 3000 CLEAN-OUT
  DUP CORES ENTRY-AT + ORIGIN + STARTER @ SAFELY 0= IF DROP 0 EXIT THEN    \ no Ctrl-C half way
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
