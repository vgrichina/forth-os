\ inside.fth: programs with a wall around them, see ISOLATION.md. Each is a small Forth computer in EL0 with memory of its
\ own; it reaches us only by a request. ARM64 only, on core 0. The phone's or the board's boot text must be in memory.
\     MOULD COPY-INSIDE ( box -- box' | 0 )      a new one, as the mould is: Forth, waiting for a message
\     n box LARGER-INSIDE ( -- box' | 0 )        the same with memory up to n, which is its limit
\     a u box TELL-INSIDE ( -- f )               a message, if it waits for one. A fresh one evaluates it as Forth text
\     box S" name" START-INSIDE ( -- task | 0 )  a task that lets it run and answers what it asks
\     ms box RUN-INSIDE ( -- state )             or do that yourself: 0 it goes on, 1 waits for a message, 2 ended, 3 died
\     box AWAIT-INSIDE ( -- state )              the same until it is not 0, and the other tasks go on
\     ticks box AWAIT-UNTIL ( -- state )         the same, till TICKS is past ticks at most: 0 if it is still at work
\     ' WORD port box PORT                       WORD ( x y box -- r ) answers  x y port ASK  inside; port 4 to 1F
\     a to n box BOX> ( -- f )                   n bytes from its address a; from to n box >BOX  the other way: only to data
\     a n box BOX-AT ( -- a' | 0 )               where we see its data, n within one page. Another after each RUN or copy: copy, check, use
\     ms box LIMIT-INSIDE                        so long may it run for a message; 0: any time
\     bytes ms box BUDGET-INSIDE                 so much may it print for one, so long may we work for it; 0: any
\     box KILL-INSIDE                            ends it, its memory is free     .INSIDE   who there is     n INSIDE# ( -- box | 0 )  by number
\ Inside: ASK, HEAR ( a max -- n ) waits for a message, IDLE gives up the turn, BYE, MEMORY ( -- a n ) for heaps.
HEX
LATEST @                           \ most names here are hidden at the end

\ --- the way in and out: all interrupts are off. A box begins with its registers: x0 to x30 from 0, F8 stack, 100 pc,
\ 108 flags, 110 table and number, 120 fpcr fpsr, 130 what happened and at which address, 140 why it came out,
\ 180 our x18 to x30, 1E8 our daif fpcr, 1F8 our timer, 200 the vector registers, 500 ours, 700 our fpsr ---
\ ( ticks box -- why ) 0 a request or a fault, 1 the time or an interrupt, 2 3 others
\ Runs on core 0 or a secondary core (saves/restores VBAR_EL1 and SP at box+0x730, toggles CNTV_CTL on secondary cores).
CODE RUN
  D538C000 8B160289 B84046EA D53B422B D5034FDF 910003E1 F9039920 F9039D21 A9184D32 A9195534 A91A5D36 A91B6538
  A91C6D3A A91D753C F900F13E D53B440C A91EB12B D53BE34D F900FD2D D53BE04E 8B0A01CE 91442E81 EB01001F 540000E0
  D518C001 D51BE34E D2800020 D51BE320 D5033FDF 14000004 EB0D01DF 9A8D31CE D51BE34E
  91140120 4C9F2C00 4C9F2C04 4C9F2C08 4C9F2C0C 4C9F2C10 4C9F2C14 4C9F2C18 4C9F2C1C D53B4421 F9038121 9100013F A94F87E0 D5184100 D5184021 F94087E0 D5184000 A95207E0 D51B4400 D51B4421
  910803E0 4CDF2C00 4CDF2C04 4CDF2C08 4CDF2C0C 4CDF2C10 4CDF2C14 4CDF2C18 4CDF2C1C D51BD05F D51BD07F A94007E0
  D518D080 A9410FE2 A94217E4 A9431FE6 A94427E8 A9452FEA A94637EC A9473FEE A94847F0 A9494FF2 A94A57F4 A94B5FF6
  A94C67F8 A94D6FFA A94E77FC F9407BFE F9408BE0 D5033F9F 14000000 ;
HERE 8 - CONSTANT RUN-B            \ the last jump, to be filled in
\ These run in the page of the vectors, the only one that is in both tables. GO: msr ttbr0_el1,x0; isb; mrs x0,tpidr_el1; eret
CODE GO D5182000 D5033FDF D538D080 D69F03E0 ;
\ msr tpidr_el1,x0; adrp x0,1FE000 (our table); msr ttbr0_el1,x0; isb; str x1,[sp,#8]; mov w1,#why; b OUT
CODE CAME D518D080 F0000780 D5182000 D5033FDF F90007E1 52800001 14000000 ;
\ str x1,[sp,#140]; mrs x1,tpidr_el1; str x1,[sp]; stp x2..x29; str x30; sp_el0, elr_el1 to F8; spsr_el1: its flags only,
\ and 240; fpcr, fpsr to 120; esr_el1, far_el1 to 130; add x0,sp,#200; st1 v0 to v31; mov x9,sp; ldp x18..x30, x11, x12, x13;
\ msr cntv_cval,x13; msr fpcr,x12; add x0,x9,#500; ld1 v0 to v31; ldr x1,[x9,#700]; msr fpsr,x1; ldr w22,[x9,#140]; add x0,x20,#VECTORS; mov sp,x0; msr daif,x11; isb
CODE OUT
  F900A3E1 D538D081 F90003E1 A9010FE2 A90217E4 A9031FE6 A90427E8 A9052FEA A90637EC A9073FEE A90847F0 A9094FF2
  A90A57F4 A90B5FF6 A90C67F8 A90D6FFA A90E77FC F9007BFE D5384100 D5384021 A90F87E0 D5384000 92640C00 D2804801
  AA010000 F90087E0 D53B4400 D53B4421 A91207E0 D5385200 D5386001 A91307E0 910803E0 4C9F2C00 4C9F2C04 4C9F2C08
  4C9F2C0C 4C9F2C10 4C9F2C14 4C9F2C18 4C9F2C1C 910003E9 A9584D32 A9595534 A95A5D36 A95B6538 A95C6D3A A95D753C
  F940F13E A95EB12B
  F9439920 91442E82 EB02001F 540000C0 D51BE33F D518C000 D5033F9F D5033FDF 14000003 F940FD2D D51BE34D D51B440C
  91140120 4CDF2C00 4CDF2C04 4CDF2C08 4CDF2C0C 4CDF2C10 4CDF2C14 4CDF2C18 4CDF2C1C F9438121 D51B4421 B9414136
  F9439D21 9100003F D51B422B D5033FDF ;
\ What EL0 may do, for good: cpacr_el1 300000 floating point; cntkctl_el1 2 read the counter; pmuserenr_el0 0 no cycle counters;
\ mdscr_el1 1000 no debug channel; sctlr_el1 without 405C200: no daif, dc zva, ctr_el0, wfi, wfe, dc and ic
CODE EL0-MAY D2A00600 D5181040 D2800040 D518E100 D51B9E1F D2820000 D5100240 D5381000 52984001 72A080A1 8A210000 D5181000
  D5033FDF ;
\ ( number -- ) after a page has changed: lsl x0,x22,#48; dsb sy; tlbi aside1is,x0; dsb ish; isb; ldr w22,[x23],#4
CODE NEW-PAGES D3503EC0 D5033F9F D5088340 D5033B9F D5033FDF B84046F6 ;
\ ( a n -- ) ldr w0,[x23],#4; add x0,x20,x0; 1: stp xzr,xzr,[x0] four times; add x0,x0,#64; subs w22,w22,#64; b.hi 1b; ldr w22,[x23],#4
CODE ZEROS B84046E0 8B000280 A9007C1F A9017C1F A9027C1F A9037C1F 91010000 710102D6 54FFFF48 B84046F6 ;
\ ( from to n -- ) ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; 1: subs w2,w22,#32; b.lo 2f; ldp x3,x4,[x0],#16;
\ ldp x5,x6,[x0],#16; stp x3,x4,[x1],#16; stp x5,x6,[x1],#16; mov w22,w2; b 1b; 2: cbz w22,3f; ldrb w2,[x0],#1; strb w2,[x1],#1; sub w22,w22,#1; b 2b; 3: ldr w22,[x23],#4
CODE COPIES 28C102E1 8B000280 8B010281 710082C2 540000E3 A8C11003 A8C11805 A8811023 A8811825 2A0203F6
  17FFFFF9 340000B6 38401402 38001422 510006D6
  17FFFFFC B84046F6 ;
: B-TO     ( to from -- ) SWAP OVER - 2 RSHIFT 3FFFFFF AND 14000000 OR SWAP ! ;
VECTORS 600 + CONSTANT GO-AT
: SET-WAYS ( -- ) \ vectors 8 to 11 are for EL0. INTERRUPTS of trap.fth puts others there. GO is last: it says that all is done
  GO-AT RUN-B B-TO  RUN-B DUP 4 + SYNC
  4 FOR ['] CAME 4 +  R@ 7 + 80 * VECTORS +  DUP >R 1C MOVE
    R> R@ 1- 5 LSHIFT 52800001 OR OVER 14 + !  ['] OUT 4 + SWAP 18 + B-TO NEXT
  EL0-MAY  ['] GO 4 + GO-AT 10 MOVE  VECTORS DUP 800 + SYNC ;
: WAYS     ( -- ) ['] SET-WAYS SAFELY ;

\ --- a box: its registers, then ---
: I#       ( box -- a ) 400 + ;    \ its number, 1 to 8, which is also that of its pages in the TLB
: I-STATE  ( box -- a ) 404 + ;    \ as RUN-INSIDE gives it; 4: killed
: I-END    ( box -- a ) 408 + ;    \ its memory ends here
: I-PAGES  ( box -- a ) 40C + ;    \ where the entry for page 0 would be
: I-DICT   ( box -- a ) 410 + ;    \ exclusive dictionary end, fixed when the fresh box is created
: I-SIZE   ( box -- a ) 414 + ;    \ its own pages with the tables; the others come one by one from the pool
: I-IN     ( box -- a ) 418 + ;    \ RUN-INSIDE is at work with it
: I-EAR    ( box -- a ) 41C + ;    \ where the next message goes, and in 420 how much may
: I-LEFT   ( box -- a ) 424 + ;    \ ticks until RUN-INSIDE comes back
: I-BUSY   ( box -- a ) 428 + ;    \ ticks since the last message, its own and ours for it
: I-LIMIT  ( box -- a ) 42C + ;    \ and how many it may have, 0: any
: I-TURNS  ( box -- a ) 430 + ;    \ pages turned, and in 434 pages it has
: I-TASK   ( box -- a ) 438 + ;
: I-NAME   ( box -- a ) 43C + ;    \ with its length, 1F at most
: I-WORK   ( box -- a ) 460 + ;    \ ticks we have worked for it since the last message, in 464 how many may be
: I-SAID   ( box -- a ) 468 + ;    \ bytes it has printed since then, in 46C how many may be; 470 when it came out
: I-PID    ( box -- a ) 474 + ;    \ zero for unmanaged boxes, cleared by NEW-BOX
: I-RESULT ( box -- n ) I-EAR @ ;  \ only after exit or fault
: I-PORTS  ( box -- a ) 480 + ;    \ 20 words
CREATE BOXES 24 ALLOT  BOXES 24 ERASE        \ by number
VARIABLE THE-MOULD   0 THE-MOULD !           \ nobody may tell it anything, as the others are its copies
VARIABLE POOL0   0 POOL0 !   VARIABLE POOL1       \ from and to; the first page is the core of all of them
: BOX?     ( box -- f ) 0 8 FOR OVER R@ 4 * BOXES + @ = OR NEXT  SWAP 0= 0= AND ;

\ --- the pool's pages: how many boxes have each, 0 free. A copy shares all pages, each writes only into its own ---
20000000 CONSTANT POOL-MAX
\ Only the physical phone maps a second bank. Its reference counts sit
\ after that bank's translation table. Other boards use 128 MiB at most.
VARIABLE COUNTS
CREATE LOW-COUNTS 8000 ALLOT  LOW-COUNTS COUNTS !
: USERS COUNTS @ ;   \ a byte for each 4 KiB page
VARIABLE WANT   VARIABLE RUN#   VARIABLE HINT   VARIABLE STARVED
: #POOL    ( -- n ) POOL1 @ POOL0 @ - C RSHIFT ;
: POOL?    ( a -- f ) POOL0 @ 1000 + POOL1 @ WITHIN ;
: USERS@   ( a -- c ) POOL0 @ - C RSHIFT USERS + ;
: SHARE    ( a -- ) USERS@ DUP C@ 1+ SWAP C! ;
: FREE     ( a -- ) DUP POOL? IF USERS@ DUP C@ 1- 0 MAX SWAP C! ELSE DROP THEN ;
: SCAN     ( from -- i | 0 )
  0 RUN# !  BEGIN DUP #POOL U< WHILE
    DUP USERS + C@ IF 0 RUN# ! ELSE 1 RUN# +!  RUN# @ WANT @ = IF WANT @ - 1+ EXIT THEN THEN  1+ REPEAT DROP 0 ;
: TAKE     ( n -- a | 0 ) \ so many free pages in a row, for one
  WANT !  HINT @ SCAN ?DUP 0= IF 1 SCAN ?DUP 0= IF -1 STARVED ! 0 EXIT THEN THEN
  DUP WANT @ + HINT !  DUP USERS + WANT @ FOR 1 OVER C! 1+ NEXT DROP  C LSHIFT POOL0 @ + ;

\ --- its pages. An entry is the address, these bits, and the cell after it ---
F47 CONSTANT WRITES   600000 CONSTANT NOT-RUN          \ EL0 may read and write; nobody may run it
FC7 CONSTANT RUNS     200000 CONSTANT IT-ONLY          \ EL0 may read and run; EL1 not
F87 CONSTANT WAY      400000 CONSTANT WE-ONLY          \ EL1 may read and run, EL0 nothing
: ENTRY    ( offset box -- a ) SWAP ORIGIN + C RSHIFT 8 * SWAP I-PAGES @ + ;
: ENTRY!   ( low high a -- ) SWAP OVER 4 + ! ! ;
\ ( a n -- a' n' ) past the entries that are 0: ldr w0,[x23]; add x1,x20,x0; 1: cbz w22,2f; ldr x2,[x1]; cbnz x2,2f;
\ add x1,x1,#8; sub w22,w22,#1; b 1b; 2: sub x0,x1,x20; str w0,[x23] (each 8 bytes)
CODE SKIP0 B94002E0 8B000281 340000D6 F9400022 B5000082 91002021 510006D6 17FFFFFB CB140020 B90002E0 ;
: WHERE    ( offset box -- a ) OVER FFF AND >R ENTRY @ -1000 AND PHYS R> + ;    \ in its page, if it has one
: HAS?     ( offset box -- f ) \ may it have data there? Between are the pages that end the stacks
  I-END @ OVER 400000 ROT WITHIN  OVER E1000 F1000 WITHIN OR  OVER F2000 100000 WITHIN OR
  OVER 108000 10A000 WITHIN OR  SWAP 110000 400000 WITHIN OR ;
: CODE?    ( offset box -- f ) I-DICT @ 400000 SWAP WITHIN ;     \ may it run what is there?
: FRESH    ( offset box -- ok? ) \ a page of zeros
  >R -1000 AND  1 TAKE ?DUP 0= IF R> 2DROP 0 EXIT THEN
  DUP 1000 ZEROS  ORIGIN + WRITES OR  NOT-RUN ROT R@ ENTRY ENTRY!  1 R> 434 + +!  -1 ;
: TURN     ( bits high offset box -- a ) \ and the address of the page
  1 OVER I-TURNS +!  DUP >R ENTRY >R  R@ @ -1000 AND ROT OR SWAP R@ ENTRY!  R> @ -1000 AND PHYS  R> I# @ NEW-PAGES ;
: TO-RUN   ( offset box -- ) >R >R RUNS IT-ONLY R> R> TURN DUP 1000 + SYNC ;
: TO-WRITE ( offset box -- ) >R >R WRITES NOT-RUN R> R> TURN DROP ;
: OWN      ( offset box -- ok? ) \ a page of the pool that it may write: its own copy, if others have it too
  >R -1000 AND  DUP R@ ENTRY  DUP @ FFF AND WRITES = IF 2DROP R> DROP -1 EXIT THEN
  @ -1000 AND PHYS  DUP POOL? 0= IF 2DROP R> DROP 0 EXIT THEN                         ( offset page )
  DUP USERS@ C@ 1 = IF DROP ELSE
    1 TAKE ?DUP 0= IF 2DROP R> DROP 0 EXIT THEN  OVER FREE  SWAP OVER 1000 COPIES     ( offset new )
    ORIGIN +  OVER R@ ENTRY DUP @ FFF AND ROT OR SWAP !  THEN  R> TO-WRITE -1 ;
: TABLE!   ( table entry -- ) SWAP ORIGIN + 3 OR SWAP ! ;
\ --- Wasm hardware guard pages (0x100000000..0x2FFFFFFFF, L1[4..11]) ---
: I-WBASE  ( box -- a ) 710 + ;
: I-WLEN   ( box -- a ) 714 + ;
: I-WCODE0 ( box -- a ) 718 + ;
: I-WCODE1 ( box -- a ) 71C + ;
: I-WTRAP  ( box -- a ) 720 + ;
: I-WL2    ( box -- a ) 724 + ;
VARIABLE WG-BASE  VARIABLE WG-LEN  VARIABLE WG-C0  VARIABLE WG-C1  VARIABLE WG-TRAP
VARIABLE WG-OFF   VARIABLE WG-PRIM
: WGUARD-DROP ( box -- )
  DUP I-WL2 @ ?DUP 0= IF DROP EXIT THEN
  DUP 200 FOR DUP @ ?DUP IF -1000 AND PHYS FREE THEN 8 + NEXT DROP
  FREE  0 OVER I-WL2 !  0 OVER 820 + !  0 OVER 824 + !  I# @ NEW-PAGES ;
: WGUARD-ALIAS ( off box -- ok? )
  >R -1000 AND DUP WG-OFF !  R@ I-WBASE @ + WG-PRIM !
  WG-PRIM @ R@ ENTRY @ 0= IF
    WG-PRIM @ R@ FRESH 0= IF R> DROP 0 EXIT THEN
  ELSE
    WG-PRIM @ R@ ENTRY @ FFF AND WRITES = 0= IF
      WG-PRIM @ R@ OWN 0= IF R> DROP 0 EXIT THEN
    THEN
  THEN
  R@ I-WL2 @ ?DUP 0= IF
    1 TAKE ?DUP 0= IF R> DROP 0 EXIT THEN
    DUP 1000 ZEROS  DUP R@ I-WL2 !  DUP R@ 820 + TABLE!
  THEN
  WG-OFF @ 15 RSHIFT 8 * +
  DUP @ ?DUP IF -1000 AND PHYS NIP ELSE
    1 TAKE ?DUP 0= IF DROP R> DROP 0 EXIT THEN
    DUP 1000 ZEROS  DUP ROT TABLE!
  THEN
  WG-OFF @ C RSHIFT 1FF AND 8 * +
  WG-PRIM @ R@ ENTRY @ -1000 AND WRITES OR  NOT-RUN ROT ENTRY!
  R> DROP -1 ;
: WGUARD-FAULT ( box -- ok? )
  >R  R@ 130 + @ 1A RSHIFT 24 =  R@ 13C + @ 1 3 WITHIN AND  R@ I-WTRAP @ 0= 0= AND
  0= IF R> DROP 0 EXIT THEN
  R@ 13C + @ 1 =  R@ 138 + @ R@ I-WLEN @ U< AND IF
    R@ 130 + @ 3F AND 4 8 WITHIN IF R@ 138 + @ R> WGUARD-ALIAS EXIT THEN
    R> DROP 0 EXIT
  THEN
  R@ 100 + @ PHYS  R@ I-WCODE0 @ R@ I-WCODE1 @ WITHIN IF
    0 R@ 88 + !  0 R@ 8C + !
    R@ I-WTRAP @ ORIGIN + R@ 100 + !  0 R@ 104 + !
    R> DROP -1 EXIT
  THEN R> DROP 0 ;
: WASM-GUARD-INSIDE ( base len code0 code1 trap box -- ok? )
  DUP BOX? 0= IF DROP 2DROP 2DROP DROP 0 EXIT THEN
  >R WG-TRAP ! WG-C1 ! WG-C0 ! WG-LEN ! WG-BASE !
  WG-TRAP @ 0= IF
    R@ WGUARD-DROP  R@ I-WBASE 14 ERASE  R> DROP -1 EXIT
  THEN
  WG-BASE @ FFF AND  WG-LEN @ FFF AND OR  WG-LEN @ 20000001 U< 0= OR
  WG-C0 @ 400000 R@ I-DICT @ WITHIN 0= OR
  WG-C0 @ WG-C1 @ U< 0= OR  R@ I-DICT @ WG-C1 @ U< OR
  WG-TRAP @ 400000 R@ I-DICT @ WITHIN 0= OR  WG-TRAP @ 3 AND OR
  IF R> DROP 0 EXIT THEN
  WG-LEN @ IF
    WG-BASE @ R@ I-DICT @ U<  R@ I-END @ WG-BASE @ U< OR
    IF R> DROP 0 EXIT THEN
    R@ I-END @ WG-BASE @ - WG-LEN @ U< IF R> DROP 0 EXIT THEN
  THEN
  WG-BASE @ R@ I-WBASE @ =  WG-C0 @ R@ I-WCODE0 @ = AND
  WG-C1 @ R@ I-WCODE1 @ = AND  WG-TRAP @ R@ I-WTRAP @ = AND
  WG-LEN @ R@ I-WLEN @ U< 0= AND IF
    WG-LEN @ R> I-WLEN ! -1 EXIT
  THEN
  R@ WGUARD-DROP
  WG-BASE @ R@ I-WBASE !  WG-LEN @ R@ I-WLEN !
  WG-C0 @ R@ I-WCODE0 !  WG-C1 @ R@ I-WCODE1 !  WG-TRAP @ R> I-WTRAP ! -1 ;
: I-FAULT  ( box -- ok? ) \ a jump, a read or a write that the table does not allow
  >R  R@ 13C + @ IF R> WGUARD-FAULT EXIT THEN
  R@ 130 + @ 1A RSHIFT -5 AND 20 = 0= IF R> DROP 0 EXIT THEN       \ 20 a jump, 24 a load or store
  R@ 138 + @ PHYS  R@ 130 + @ 1A RSHIFT 20 = IF                                        ( offset )
    DUP R@ CODE? IF DUP R@ ENTRY DUP @ SWAP 4 + @ IT-ONLY = 0= AND IF R> TO-RUN -1 EXIT THEN THEN
  ELSE
    DUP R@ HAS? IF DUP R@ ENTRY @ 0= IF R> FRESH EXIT THEN THEN
    R@ 130 + @ 40 AND IF DUP R@ ENTRY @ FFF AND RUNS = IF                                \ read only: shared, or code
      DUP R@ CODE? IF DUP R@ ENTRY 4 + @ IT-ONLY =  OVER R@ 100 + @ PHYS XOR C RSHIFT 0= AND IF R> 2DROP 0 EXIT THEN THEN
      R> OWN EXIT THEN THEN                                                             \ not into the page it runs in
  THEN R> 2DROP 0 ;

\ --- what we take and give. Nothing here may PAUSE ---
: ALL-HAS? ( a n box -- f ) \ and pages not touched yet are zeros now. A dead box's handle has no tables
  OVER 1- 20000000 U< 0=  OVER BOX? 0= OR IF 2DROP DROP 0 EXIT THEN
  >R OVER FFF AND + FFF + C RSHIFT                                                      ( a pages )
  FOR DUP R> R@ SWAP >R  2DUP HAS? 0= IF 2DROP DROP R> R> 2DROP 0 EXIT THEN
    2DUP ENTRY @ IF 2DROP ELSE FRESH 0= IF DROP R> R> 2DROP 0 EXIT THEN THEN  1000 + NEXT  DROP R> DROP -1 ;
\ Page by page: CA its address, CB ours, CN how many, CBOX
VARIABLE CA   VARIABLE CB   VARIABLE CN   VARIABLE CBOX
: CHUNK    ( -- k ) 1000 CA @ FFF AND -  CN @ MIN ;
: STEP     ( k -- ) DUP CA +!  DUP CB +!  NEGATE CN +! ;
: OUT-OF   ( -- ) BEGIN CN @ WHILE  CA @ CBOX @ WHERE CB @ CHUNK DUP >R COPIES R> STEP REPEAT ;
: IN-TO    ( -- ok? ) BEGIN CN @ WHILE  CA @ CBOX @ OWN 0= IF 0 EXIT THEN  CB @ CA @ CBOX @ WHERE CHUNK DUP >R COPIES R> STEP REPEAT -1 ;
: DATA?    ( a n box -- f )
  DUP BOX? 0= IF DROP 2DROP 0 EXIT THEN
  I-DICT @ >R OVER R> U< IF + 400000 SWAP U< 0= ELSE 2DROP -1 THEN ;    \ not its dictionary
: BOX-AT   ( a n box -- a' | 0 )
  >R  2DUP R@ DATA? 0= IF R> DROP 2DROP 0 EXIT THEN  OVER FFF AND OVER + 1000 > IF R> DROP 2DROP 0 EXIT THEN
  OVER SWAP R@ ALL-HAS? IF DUP R@ OWN IF R> WHERE EXIT THEN THEN R> 2DROP 0 ;
\ Return whole data pages. The next access faults in zeros, even for a
\ formerly shared page. Bound the work of one request to 16 MiB.
: DISCARD-INSIDE ( offset pages box -- ok? )
  DUP BOX? 0= IF DROP 2DROP 0 EXIT THEN
  >R OVER FFF AND OVER 1 1001 WITHIN 0= OR IF R> DROP 2DROP 0 EXIT THEN
  OVER R@ I-DICT @ R@ I-END @ WITHIN 0= IF R> DROP 2DROP 0 EXIT THEN
  2DUP C LSHIFT + R@ I-END @ SWAP U< IF R> DROP 2DROP 0 EXIT THEN
  R@ I-WLEN @ IF
    OVER R@ I-WBASE @ R@ I-WLEN @ + U< IF
      2DUP C LSHIFT + R@ I-WBASE @ SWAP U< IF R@ WGUARD-DROP THEN
    THEN
  THEN
  SWAP R@ ENTRY 0 SWAP ROT FOR                         ( -count entry )
    DUP @ ?DUP IF -1000 AND PHYS FREE  0 OVER ! 0 OVER 4 + !  SWAP 1- SWAP THEN  8 +
  NEXT DROP DUP IF R@ 434 + +!  R@ I# @ NEW-PAGES ELSE DROP THEN R> DROP -1 ;
: BOX>     ( a to n box -- f ) CBOX ! CN ! CB ! CA !  CA @ CN @ CBOX @ ALL-HAS? DUP IF OUT-OF THEN ;
: >BOX     ( from a n box -- f )
  CBOX ! CN ! CA ! CB !  CA @ CN @ CBOX @ DATA? IF CA @ CN @ CBOX @ ALL-HAS? IF IN-TO EXIT THEN THEN 0 ;

\ Trusted host source, packed destination. Check the entire EL0 span before
\ copying any rows. A negative source stride can reverse the image.
VARIABLE ROW-FROM VARIABLE ROW-STEP VARIABLE ROW-WIDTH
VARIABLE ROW-PAGE VARIABLE ROW-BIAS
\ Copy each source chunk in 128-byte groups. Keep all loads within its bounds.
\ Source rows can be normal noncached GPU memory, where issuing multiple
\ wide loads before their stores lets more read traffic stay in flight.
CODE ROW-COPIES
  28C102E1 8B204280 8B214281 710202DF 540001C3 AD400400 AD410C02 AD421404
  AD431C06 AD000420 AD010C22 AD021424 AD031C26 91020000 91020021 510202D6
  710202DF 54FFFE82 710082DF 540000C3 ACC10400 AC810420 510082D6 710082DF
  54FFFF82 340000B6 38401402 38001422 710006D6 54FFFFA1 B84046F6 ;
: ROW-PAGE! ( -- ok? )
  CA @ -1000 AND DUP ROW-PAGE @ = IF DROP -1 EXIT THEN
  DUP CBOX @ OWN IF DUP ROW-PAGE ! DUP CBOX @ WHERE SWAP - ROW-BIAS ! -1 ELSE DROP 0 THEN ;
: ROW-IN ( -- ok? )
  BEGIN CN @ WHILE ROW-PAGE! 0= IF 0 EXIT THEN
    CB @ CA @ ROW-BIAS @ + CHUNK DUP >R ROW-COPIES R> STEP REPEAT -1 ;
: >BOX-ROWS ( from step offset row-bytes rows box -- f )
  CBOX ! >R ROW-WIDTH ! CA ! ROW-STEP ! ROW-FROM !
  ROW-WIDTH @ R@ UM* IF DROP R> DROP 0 EXIT THEN
  CA @ OVER CBOX @ DATA? IF CA @ SWAP CBOX @ ALL-HAS? ELSE DROP 0 THEN
  0= IF R> DROP 0 EXIT THEN
  -1 ROW-PAGE !
  R> FOR ROW-FROM @ CB ! ROW-WIDTH @ CN ! ROW-IN 0= IF R> DROP 0 EXIT THEN
    ROW-STEP @ ROW-FROM +! NEXT -1 ;

\ --- a new box: its registers and tables ---
VARIABLE NEW                       \ the new one
: A-NUMBER ( -- n | 0 ) 0  8 FOR R@ 4 * BOXES + @ 0= IF DROP R@ THEN NEXT ;
: FIRST-VA ( -- n ) ORIGIN 1000 - -200000 AND ;
: TABLES   ( end -- n ) ORIGIN + 1- 15 RSHIFT  FIRST-VA 15 RSHIFT -  1+ ;     \ one for 2 MB
: NEW-BOX  ( end -- box | 0 ) \ with nothing in its table
  DUP C10000 3C000001 WITHIN 0= IF DROP 0 EXIT THEN  FFF + -1000 AND
  DUP ORIGIN + 1- 1E RSHIFT ORIGIN 1E RSHIFT = 0=  A-NUMBER 0= OR IF DROP 0 EXIT THEN
  DUP TABLES C LSHIFT 2000 +                                                            ( end size )
  DUP C RSHIFT TAKE DUP NEW ! 0= IF 2DROP 0 EXIT THEN
  NEW @ OVER ZEROS  DUP NEW @ I-SIZE !  SWAP NEW @ I-END !                              ( size )
  C00000 NEW @ I-DICT !  NEW @ 2000 + FIRST-VA 9 RSHIFT - NEW @ I-PAGES !
  C RSHIFT 2 - FOR  R@ 1+ C LSHIFT NEW @ +  FIRST-VA 15 RSHIFT R@ 1- + 1FF AND 8 * NEW @ + 1000 + TABLE! NEXT
  NEW @ 1000 +  ORIGIN 1E RSHIFT 8 * NEW @ + 800 + TABLE!
  A-NUMBER DUP NEW @ I# !  NEW @ OVER 4 * BOXES + !  DUP 10 LSHIFT NEW @ 114 + !  NEW @ 800 + ORIGIN + NEW @ 110 + !
  NEW-PAGES NEW @ ;
: ENTRIES  ( box -- a n ) -1000 OVER ENTRY  SWAP I-END @ C RSHIFT 1+ ;     \ of its pages, from the one below ORIGIN
: GIVE-BACK ( box -- ) \ who gets a page finds zeros, or what he copied into it
  DUP WGUARD-DROP
  DUP I# @  0 OVER 4 * BOXES + !  NEW-PAGES
  DUP ENTRIES BEGIN SKIP0 DUP WHILE OVER @ -1000 AND PHYS FREE 1- SWAP 8 + SWAP REPEAT 2DROP
  0 OVER I# !  DUP I-SIZE @ C RSHIFT FOR DUP FREE 1000 + NEXT DROP ;

\ Optional secondary-core execution (e.g. 4 BOX-CORE ! runs EL0 on Cortex-A57).
VARIABLE BOX-CORE  0 BOX-CORE !
CREATE EL0-READY 20 ALLOT  EL0-READY 20 ERASE
VARIABLE RUN-TICKS  VARIABLE RUN-BOX  VARIABLE RUN-WHY  VARIABLE RUN-USED  VARIABLE OTHER-RAN  VARIABLE OTHER-BUSY  0 OTHER-BUSY !
VARIABLE 'ON-CORE  0 'ON-CORE !
VARIABLE 'DONE?    0 'DONE? !
VARIABLE 'RUNS?    0 'RUNS? !
VARIABLE 'PAUSED   0 'PAUSED !
: FIND-CORE-XT ( a u -- xt | 0 ) FIND DUP IF 4 + @ THEN ;
: CORES-HOOK ( -- )
  S" ON-CORE" FIND-CORE-XT 'ON-CORE !  S" DONE?" FIND-CORE-XT 'DONE? !
  S" RUNS?" FIND-CORE-XT 'RUNS? !  S" PAUSED" FIND-CORE-XT 'PAUSED ! ;
CORES-HOOK
: RUN-ON-OTHER ( core -- )
  DUP 4 * EL0-READY + DUP @ 0= IF
    EL0-MAY  0 GICD 400 + VTIMER -4 AND + !  1 VTIMER LSHIFT GICD 100 + !
    -1 SWAP !
  ELSE DROP THEN DROP
  TICKS >R  RUN-TICKS @ RUN-BOX @ RUN RUN-WHY !  TICKS R> - RUN-USED ! ;
: WAIT-OTHER ( core -- )
  200 FOR DUP 'DONE? @ EXECUTE IF DROP R> DROP EXIT THEN NEXT
  BEGIN DUP 'DONE? @ EXECUTE 0= WHILE PAUSE REPEAT DROP ;
: RUN-SLICE ( ticks box -- why )
  0 OTHER-RAN !
  OTHER-BUSY @ 0= IF
    BOX-CORE @ ?DUP IF
      'ON-CORE @ IF
        DUP 'RUNS? @ EXECUTE  'PAUSED @ EXECUTE @ 0= AND IF
          >R -1 OTHER-BUSY ! RUN-BOX ! RUN-TICKS !
          ['] RUN-ON-OTHER R@ 'ON-CORE @ EXECUTE
          R@ ['] WAIT-OTHER CATCH
          BEGIN R@ 'DONE? @ EXECUTE UNTIL
          0 OTHER-BUSY ! R> DROP
          ?DUP IF THROW THEN
          -1 OTHER-RAN ! RUN-WHY @ EXIT
        THEN
      THEN DROP
    THEN
  THEN RUN ;

\ --- what it asks: ( x y box -- r ) ---
: ITS-NAME ( box -- a u ) I-NAME COUNT ;
\ What a task's inside prints has its name before each line and each request, so that it cannot look like us
: MARK     ( box -- ) DUP I-TASK @ IF ITS-NAME TYPE ." | " ELSE DROP THEN ;
: SAYS     ( a n box -- )
  DUP MARK ROT ROT FOR COUNT DUP D = IF DROP ELSE                                       ( box a c )
    DUP A = IF DROP CR R@ 1 > IF OVER MARK THEN ELSE DUP 20 7F WITHIN 0= IF DROP 2E THEN EMIT THEN THEN NEXT 2DROP ;
CREATE HEARD 100 ALLOT   VARIABLE HEARD#
: SAID     >R 100 MIN  DUP 0 MAX R@ I-SAID +!  DUP HEARD# !  HEARD SWAP R@ BOX> IF HEARD HEARD# @ R> SAYS 0 ELSE R> DROP -1 THEN ;
: ENDS     NIP SWAP OVER I-EAR !  2 SWAP I-STATE !  0 ;
: HEARS    >R  R@ 420 + !  R@ I-EAR !  1 R@ I-STATE !  0 R@ I-BUSY !  0 R@ I-WORK !  0 R> I-SAID !  0 ;
: GIVES-UP NIP NIP 0 SWAP I-LEFT !  0 ;
CREATE FIRST-PORTS ' ENDS , ' HEARS , ' GIVES-UP , ' SAID ,
: ASKS     ( box -- )
  >R  R@ 40 + @ DUP 20 U< IF 4 * DUP 10 U< IF FIRST-PORTS ELSE R@ I-PORTS THEN + @ ELSE DROP 0 THEN
  ?DUP IF R@ @ R@ 8 + @ ROT  -1 R@ !  R@ SWAP EXECUTE ELSE -1 THEN  R@ !  0 R> 4 + ! ;
: DIES     ( why box -- ) 3 OVER I-STATE !  I-EAR ! ;            \ why: 0 a fault, else see .DEATH
: PAST?    ( n limit -- f ) ?DUP IF SWAP U< ELSE DROP 0 THEN ;
VARIABLE QUIET                     \ since when no inside runs
: MAY-RUN  ( box -- ticks ) \ to the end of its turn, or of its limit
  DUP I-LEFT @  OVER I-LIMIT @ ?DUP IF ROT I-BUSY @ - 1 MAX MIN ELSE NIP THEN ;
: SPENT    ( box -- )
  DUP I-STATE @ IF DROP EXIT THEN  DUP I-BUSY @ OVER I-LIMIT @ PAST? IF 1 OVER DIES THEN
  DUP I-WORK @ OVER 464 + @ PAST? IF 3 OVER DIES THEN  DUP I-SAID @ OVER 46C + @ PAST? IF 4 OVER DIES THEN DROP ;
\ Carry the previous reading across the whole loop. Otherwise a stream of
\ tiny requests gets all the dispatch and limit checks between calls for free.
: ONCE     ( when box -- now )
  >R  0 STARVED !  R@ MAY-RUN R@ RUN-SLICE  TICKS DUP QUIET ! R@ 470 + !                     ( when why )
  OVER R@ 470 + @ SWAP -  OTHER-RAN @ IF DROP RUN-USED @ THEN  SWAP                          ( when el0 why )
  DUP 0= IF R@ 130 + @ 1A RSHIFT 15 = IF R@ ASKS ELSE R@ I-FAULT 0= IF STARVED @ 6 AND R@ DIES THEN THEN THEN
  DUP 3 = IF 2 R@ DIES THEN  4 = IF S" insides run on core 0 only" ERROR THEN
  TICKS DUP R@ 470 + @ - DUP R@ I-WORK +!  ROT + SWAP ROT OVER - R@ I-LEFT +! SWAP           ( now busy )
  R@ I-STATE @ 1 = IF DROP ELSE R@ I-BUSY +! THEN  R> SPENT ;
: GOES     ( box -- ) TICKS SWAP BEGIN DUP I-STATE @ 0=  OVER I-LEFT @ 0 > AND WHILE DUP >R ONCE R> REPEAT 2DROP ;
: MS>      ( ms -- ticks ) HZ 3E8 / 7FFFFFFF OVER / ROT MIN 0 MAX * ;
: RUN-INSIDE ( ms box -- state )
  DUP BOX? 0= IF 2DROP 4 EXIT THEN  DUP I-IN @ IF 2DROP 0 EXIT THEN        \ another task runs it
  GO-AT @ ['] GO 4 + @ = 0= IF WAYS THEN
  >R  MS> R@ I-LEFT !  1 R@ I-IN !  R@ ['] GOES CATCH DUP IF NIP  R@ I-STATE @ 2 U< IF 5 R@ DIES THEN THEN  0 R@ I-IN !     \ half done: no more
  R@ I-STATE @ DUP 4 = IF R@ GIVE-BACK THEN  R> DROP SWAP THROW ;
: LIMIT-INSIDE ( ms box -- ) SWAP MS> SWAP I-LIMIT ! ;
: BUDGET-INSIDE ( bytes ms box -- ) >R MS> R@ 464 + !  R> 46C + ! ;
: PORT     ( xt n box -- ) I-PORTS SWAP 1F AND 4 * + ! ;
: TELL-INSIDE ( a u box -- f )
  DUP THE-MOULD @ = IF 2DROP DROP 0 EXIT THEN
  >R  R@ BOX? IF R@ I-STATE @ 1 = IF R@ 420 + @ OVER U< 0= ELSE 0 THEN ELSE 0 THEN 0= IF R> DROP 2DROP 0 EXIT THEN
  DUP IF SWAP OVER R@ I-EAR @ SWAP R@ >BOX ELSE NIP -1 THEN                              ( u f )
  IF R@ !  0 R@ 4 + !  0 R> I-STATE !  -1 ELSE R> 2DROP 0 THEN ;
: KILL-INSIDE ( box -- ) \ if a task has it, that ends at its next turn, and gives it back
  DUP BOX? 0=  OVER THE-MOULD @ = OR IF DROP EXIT THEN
  DUP I-TASK @ DUP TASK# @ = IF DROP 0 ELSE TASK? THEN  OVER I-IN @ OR IF 4 SWAP I-STATE ! ELSE GIVE-BACK THEN ;

\ --- the text that the first one boots from. 300000: where the files are, from and length ---
7E PARSE 3145728 @ 3145732 @ EVALUATE       \ boot.fth. From here on HEX
300008 @ 30000C @ EVALUATE                  \ arm64.fth, up to SYNC: that is not allowed here, and not needed
: NO-SYNC 2DROP ;  ' NO-SYNC ' SYNC !  0 ' SYNC 4 + !
300010 @ 300014 @ EVALUATE  300018 @ 30001C @ EVALUATE     \ the rest, lang.fth
\ ldp w1,w0,[x23],#8; mov w8,w22; svc #0; mov w22,w0 ( x y port -- r )
CODE ASK 28C102E1 2A1603E8 D4000001 2A0003F6 ;
: PLATFORM S" inside" ;
100 BUFFER SAYING   VARIABLE SAYING#  0 SAYING# !
: SAY-IT      SAYING# @ IF SAYING SAYING# @  0 SAYING# !  3 ASK DROP THEN ;
: SERIAL      DUP SAYING SAYING# @ + C!  1 SAYING# +!  A = SAYING# @ 100 = OR IF SAY-IT THEN ;
: SCREEN DROP ;  : PAGE ;  : CURSOR ;
: IDLE        SAY-IT 0 0 2 ASK DROP ;
: DEVICE      IDLE 0 ;
: BYE         SAY-IT 0 0 0 ASK DROP ;
: HEAR        ( a max -- n ) SAY-IT 1 ASK ;
: MEMORY      ( -- a n ) 110004 @ 110000 @ OVER - ;
300020 @ 300024 @ EVALUATE  ' IDLE 'PAUSE ! \ console.fth without its last word
300028 @ 30002C @ EVALUATE                  \ room.fth
: LESS-ROOM   S" ROOMS" FIND ?DUP IF 4 + @ EXECUTE C00000 SWAP C + ! THEN ;  LESS-ROOM
300030 @ 300034 @ EVALUATE  10000 ' ROOM 4 + !             \ stitch64.fth: machine code has pages of its own
300038 @ 30003C @ EVALUATE                  \ stitch.fth without its last lines
: PAGE-UP     ROOM> @ FFF + -1000 AND ROOM> ! ;
FAST , PAGE-UP FAST C, PAGE-UP              \ what writes code cannot write to its own page
FAST JOINED PAGE-UP FAST HOLE PAGE-UP FAST INVERT PAGE-UP FAST AIM PAGE-UP FAST PASTE PAGE-UP
FAST KNOWN? FAST P-HASH FAST P-FILL FAST PIECE? FAST CODE?
FAST IMM12 FAST PAGES FAST LOW12 FAST LOW/4 FAST LEFT FAST RIGHT FAST ONES FAST CONST, FAST FIXED?
FAST SLOT FAST POP? FAST FLAG? FAST COND FAST JUMP FAST ENTER, FAST LEAVE, FAST RET, FAST BL, FAST XT, FAST TICK?,
FAST FORGET FAST CODE> FAST SINGLE FAST LIT, FAST FLAG FAST WITHDRAW FAST MERGE FAST PAIR
FAST GO FAST CALL, FAST COPY FAST NO? FAST INLINE? FAST WORD,
FAST LABEL FAST OPERAND FAST JUMP, FAST STRING? FAST SCAN FAST PLACE FAST CELL, FAST WALK
' WALK 'WALK !
FAST P-REACH? FAST PIECES? FAST O-REACH? FAST OURS? FAST ENTER FAST GENERATE FAST MAKE FAST STITCH
FAST FIND FAST SAME? FAST PARSE-NAME PAGE-UP
: CODE        CODE LATEST @ DUP ENTRY !  4 + @ HERE OVER - DUP ENTER                    ( xt n )
  HERE LATEST @ 4 + !  HERE SWAP DUP ALLOT MOVE  HERE ROOM> !  KEPT @ DP ! ;
S" NATIVE-ON" FIND !
300040 @ 300044 @ EVALUATE                  \ a faster FIND
: INSIDE      R0 RP! BEGIN S0 SP! 200000 DUP 100000 HEAR ['] EVALUATE CATCH DROP AGAIN ;
0 VP !  HERE FFF + -1000 AND DP !  NATIVE-ON INSIDE
~ CONSTANT TEXT#   CONSTANT TEXT

\ --- the mould ---
\ ( .. xt -- .. ) No Ctrl-C half way, and if it comes to nothing, neither is a new box left
: WHOLE    0 NEW !  ['] SAFELY CATCH ?DUP IF NEW @ DUP BOX? OVER THE-MOULD @ = 0= AND IF DUP GIVE-BACK THEN DROP THROW THEN ;
: INSIDE#  ( n -- box | 0 ) DUP 1 9 WITHIN IF 4 * BOXES + @ ELSE DROP 0 THEN ;         \ by its number, see .INSIDE
VARIABLE T   VARIABLE T#   VARIABLE AT
: CUT      ( a n text u -- a n' ) \ before that text
  T# ! T !  OVER + OVER BEGIN 2DUP = 0= WHILE DUP T @ T# @ SAME? 0= WHILE 1+ REPEAT THEN  NIP OVER - ;
: IN-ROM   ( name u -- a n | 0 0 ) \ a file of our boot text, see tools/cross.js
  DROP ROM 40 + BEGIN DUP C@ WHILE
    2DUP B SAME? IF NIP DUP 14 + W@ 10 LSHIFT OVER 1A + W@ OR 7FFFFFFF AND SWAP 1C + @ EXIT THEN
    20 + REPEAT 2DROP 0 0 ;
CREATE PIECES 50 ALLOT
: PIECE>   ( a n -- ) OVER AT @ !  AT @ 4 + ! DROP  8 AT +! ;
: PIECES>  ( to -- )
  AT !  S" BOOT    FTH" IN-ROM PIECE>
  S" ARM64   FTH" IN-ROM 2DUP S" HERE SYNC ;" CUT B +  2DUP PIECE>  ROT OVER - >R + R> ROT DROP PIECE>
  S" LANG    FTH" IN-ROM PIECE>  S" CONSOLE FTH" IN-ROM S" : BOOT " CUT PIECE>  S" ROOM    FTH" IN-ROM PIECE>
  S" STITCH64FTH" IN-ROM PIECE>  S" STITCH  FTH" IN-ROM S" FAST , " CUT PIECE>  S" FASTFINDFTH" IN-ROM PIECE> ;
: MADE     ( low high offset -- ) NEW @ ENTRY ENTRY! ;
: CORE-OF  ( to -- ) \ core.fth as it was, and what comes after it in its page
  >R  0 R@ 1000 COPIES  CLEAN-CORE R@ CLEAN-CORE 30 + @ COPIES
  400000 R@ 8 + !  CLEAN-CORE C + @ @ R@ C + !  0 R@ 1C + !        \ its dictionary; ROM is not for it
  10A000 R@ 2C + !  300100 R@ 30 + !  TEXT# R> 34 + ! ;             \ an error that early: a jump to nowhere
: REGISTERS ( box -- )
  >R  ORIGIN R@ A0 + !  CLEAN-CORE 4 + @ R@ A8 + !  ORIGIN F0000 + R@ B8 + !  ORIGIN 100000 + R@ C0 + !
  ORIGIN F30 - DUP R@ C8 + !  R@ 100 + !  ORIGIN F00 - R@ F0 + !  ORIGIN 118000 + R@ F8 + !  240 R> 108 + ! ;
: END!     ( box -- ) DUP >R 110000 8 ROT BOX-AT DUP 0= IF DROP R> DROP S" no room for box limits" ERROR THEN R@ I-END @ OVER !  R> I-DICT @ SWAP 4 + ! ;    \ where its memory ends, for MEMORY
: .DEATH   ( box -- )
  DUP I-EAR @ ?DUP IF NIP DUP 1 = IF ." its time is over " THEN DUP 2 = IF ." the memory gave an error " THEN
    DUP 3 = IF ." it made us work too long " THEN DUP 4 = IF ." it printed too much " THEN DUP 5 = IF ." we were stopped " THEN 6 = IF ." no memory was left for it " THEN EXIT THEN
  >R  R@ 130 + @ 1A RSHIFT DUP 20 = OVER 24 = OR IF
    20 = IF ." jump to " ELSE R@ 130 + @ 40 AND IF ." write to " ELSE ." read of " THEN THEN
    R@ 13C + @ ?DUP IF U. THEN R@ 138 + @ PHYS
  ELSE ." an instruction it may not use, kind " THEN U.  ." by " R> 100 + @ PHYS U. ;
: TEXT-PAGES ( low high -- ) ROM C RSHIFT FOR
    OVER DUP IF R@ C LSHIFT ORIGIN + OR THEN  OVER R@ C LSHIFT MADE NEXT 2DROP ;
: BAKED?   ( box -- f ) BEGIN 64 OVER RUN-INSIDE ?DUP 0= WHILE REPEAT NIP 1 = ;          \ no PAUSE: there is one NEW
: NEW-MOULD ( -- box | 0 )
  THE-MOULD @ ?DUP IF EXIT THEN  1000000 NEW-BOX ?DUP 0= IF 0 EXIT THEN >R
  POOL0 @ CORE-OF  POOL0 @ ORIGIN + WRITES OR NOT-RUN 0 MADE
  ORIGIN 1000 - RUNS OR IT-ONLY -1000 MADE  VECTORS ORIGIN + WAY OR WE-ONLY VECTORS MADE
  RUNS NOT-RUN TEXT-PAGES  R@ REGISTERS  R@ END!
  PIECES DUP PIECES>  300000 50 R@ >BOX DROP  TEXT 300100 TEXT# R@ >BOX DROP
  4E20 R@ LIMIT-INSIDE  R@ BAKED? IF
    0 0 TEXT-PAGES  RUNS NOT-RUN 0 R@ TURN DROP  0 R@ I-LIMIT !  R> DUP THE-MOULD ! EXIT THEN
  ." The mould: " R@ .DEATH CR R> GIVE-BACK 0 ;
: MOULD    ( -- box | 0 ) ['] NEW-MOULD WHOLE ;        \ made when it is first asked for

\ --- copies ---
VARIABLE OLD                       \ the old one
: SHARED   ( entry -- ) \ a page of the pool is read only for both from now on, and has one more
  DUP @ ?DUP 0= IF DROP EXIT THEN  DUP -1000 AND PHYS DUP POOL? 0= IF 2DROP DROP EXIT THEN
  SHARE  1 NEW @ 434 + +!  DUP FFF AND WRITES = IF -1000 AND RUNS OR SWAP ! ELSE 2DROP THEN ;
: LARGER   ( n box -- box' | 0 )
  DUP BOX? 0= IF 2DROP 0 EXIT THEN  DUP I-STATE @ 1 > OVER I-IN @ OR IF 2DROP 0 EXIT THEN
  DUP OLD !  I-END @ MAX NEW-BOX DUP 0= IF EXIT THEN DROP
  OLD @ WGUARD-DROP
  OLD @ ENTRIES 2DUP BEGIN SKIP0 DUP WHILE OVER SHARED 1- SWAP 8 + SWAP REPEAT 2DROP  -1000 NEW @ ENTRY SWAP 3 LSHIFT COPIES
  OLD @ I# @ NEW-PAGES
  OLD @ NEW @ 110 COPIES  OLD @ 120 + NEW @ 120 + 10 COPIES  OLD @ 200 + NEW @ 200 + 200 COPIES        \ its registers
  OLD @ I-WBASE NEW @ I-WBASE 14 COPIES
  OLD @ I-DICT @ NEW @ I-DICT !  OLD @ I-STATE @ NEW @ I-STATE !  OLD @ I-EAR NEW @ I-EAR 8 MOVE  NEW @ DUP END! ;
: LARGER-INSIDE ( n box -- box' | 0 ) ['] LARGER WHOLE ;
: BROWSER-INSIDE ( n -- box | 0 ) \ extra dictionary pages only on a fresh copy of the system mould
  DUP 2000000 U< IF DROP 0 EXIT THEN MOULD ?DUP 0= IF DROP 0 EXIT THEN
  LARGER-INSIDE DUP IF 2000000 OVER I-DICT ! DUP END! THEN ;
: COPY-INSIDE ( box -- box' | 0 ) 0 SWAP LARGER-INSIDE ;

\ --- a task for each, see tasks.fth ---
VARIABLE NEW-ONE
: OTHERS   ( -- )
  \ Always poll once. With just the viewer running there is nobody to
  \ schedule, so it can resume the page without spinning for a millisecond.
  ALONE? IF PAUSE EXIT THEN
  \ A competing task typing a USB line can need 2000 PAUSEs.
  BEGIN PAUSE TICKS QUIET @ - HZ 3E8 / U< 0= UNTIL ;
: AWAIT-INSIDE ( box -- state ) \ runs it until it waits for a message or is dead, and lets the others have their turn
  BEGIN 4 OVER RUN-INSIDE DUP 0= WHILE DROP OTHERS REPEAT NIP ;
: AWAIT-UNTIL ( ticks box -- state ) \ the same, but at that time at most: then 0, and it is still at work
  BEGIN 4 OVER RUN-INSIDE DUP 0= WHILE DROP OVER TICKS - 0< IF 2DROP 0 EXIT THEN OTHERS REPEAT NIP NIP ;
: KEEPS    ( box -- ) \ port 0 of PORT hears how it ended: ( state code box -- r )
  BEGIN 4 OVER RUN-INSIDE DUP 2 U< WHILE DROP
    \ Another keeper can consume the entire grace period in one PAUSE.
    \ Guarantee the console some turns even on a slow core.
    40 FOR PAUSE NEXT OTHERS
  REPEAT                              ( box state )
  DUP 4 = IF 2DROP EXIT THEN
  DUP 3 = IF CR ." Inside " OVER ITS-NAME TYPE ." : " OVER .DEATH CR THEN
  OVER I-PORTS @ ?DUP IF >R OVER I-EAR @ ROT R> EXECUTE THEN DROP ;
: KEEPER   NEW-ONE @ TASK# @ OVER I-TASK !  DUP >R ['] KEEPS CATCH DUP IF NIP THEN  R> KILL-INSIDE THROW ;
: START-INSIDE ( box a u -- task | 0 )
  1F MIN  ROT DUP NEW-ONE !  DUP BOX? 0= IF DROP 2DROP 0 EXIT THEN
  >R  DUP R@ I-NAME C!  R> I-NAME 1+ SWAP MOVE  ['] KEEPER NEW-ONE @ ITS-NAME RUN-TASK ;
: .INSIDE  ( -- )
  8 FOR R@ 4 * BOXES + @ ?DUP IF
    DUP I# @ . DUP ITS-NAME TYPE SPACE  DUP THE-MOULD @ = IF ." mould, " THEN
    DUP I-STATE @ DUP 0= IF ." ready" THEN DUP 1 = IF ." waits for a message" THEN DUP 2 = IF ." ended" THEN
    3 = IF ." died: " DUP .DEATH THEN  ." , pages " DUP 434 + @ U. ." , turned " I-TURNS @ U. CR THEN NEXT ;

\ --- where the pool is ---
: POOL     ( a n -- ) POOL-MAX MIN OVER + POOL1 ! POOL0 !  USERS #POOL ERASE  1 HINT ! ;
: MAP-POOL ( physical blocks xt -- )
  >R SWAP ORIGIN -200000 AND + SWAP 2DUP 705 ROT ROT R> EXECUTE
  FOR 600000 OVER 15 RSHIFT R@ 1- + 1FF AND 8 * 1FF004 + ! NEXT DROP ;
: PHONE'S ( blocks -- )
  >R ORIGIN 40000000 U< IF
    \ Nexus 5X has 2 GiB. Map only the lower half of the second GiB,
    \ cached, non-global, EL1 only and non-executable in the host.
    \ Build the new second-level table before publishing its descriptor.
    1E000000 1 R@ MAP-POOL  0 NEW-PAGES
    1E000000 PHYS DUP 1000 ZEROS
    100 FOR
      DUP R@ 1- 8 * +  R@ 1- 15 LSHIFT 40000F05 OR 600000 ROT ENTRY!
    NEXT
    1000 + COUNTS !
    1E000003 0 1FE008 ENTRY!  0 NEW-PAGES
    40000000 PHYS 20000000 POOL
  ELSE
    \ The emulated phone has its screen at 20000000.
    22000000 40 R@ MAP-POOL  22000000 ORIGIN -200000 AND + PHYS 8000000 POOL
  THEN R> DROP 0 NEW-PAGES ;
\ The board of the emulator: its last 128 MB, but only what is behind the browser's house, see ROOMS. If it has 256 or more,
\ its device tree is at 48000000, with a node memory@40000000 that has a cell 40000000 and, 8 bytes on, the size: high byte first
: RAM#     ( -- n )
  7F7F000  3F7F000 @ EDFE0DD0 = IF DROP 8000000 EXIT THEN  DUP @ EDFE0DD0 = 0= IF DROP 8000000 EXIT THEN
  BEGIN 4 + DUP @ 34407972 = UNTIL  BEGIN 4 + DUP @ 40 = UNTIL  8 + DUP C@ 18 LSHIFT SWAP 1+ C@ 10 LSHIFT OR ;
: BOARD'S  ( -- ) 40000000 PHYS RAM# +  DUP 8000000 - 4800000 MAX  SWAP OVER - POOL ;
: INSIDE-POOL ( -- ) S" BLOCKS" FIND ?DUP IF 4 + @ PHONE'S ELSE BOARD'S THEN  WAYS ;   INSIDE-POOL

\ What stays visible, in the order of its making, as ONLY in source.fth does it
: SHOWN    ( from "names ;" -- )
  BEGIN PARSE-NAME 2DUP 1 = SWAP C@ 3B = AND 0= WHILE FIND ?DUP 0= IF ERROR THEN SWAP OVER ! REPEAT 2DROP LATEST !
  S" SEEN" FIND ?DUP IF 4 + @ EXECUTE -1 SWAP ! THEN ;        \ the table of the phone's faster FIND has them all
SHOWN I-STATE I-PID I-RESULT BOX? WASM-GUARD-INSIDE BOX-AT DISCARD-INSIDE BOX> >BOX >BOX-ROWS BOX-CORE RUN-INSIDE LIMIT-INSIDE BUDGET-INSIDE PORT TELL-INSIDE KILL-INSIDE INSIDE# MOULD LARGER-INSIDE
  BROWSER-INSIDE COPY-INSIDE AWAIT-INSIDE AWAIT-UNTIL START-INSIDE .INSIDE ;
