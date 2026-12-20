\ modem.fth: Nexus 5X: the modem, which is also the GPS receiver: its power, its memory, its
\ signed firmware. After adsp.fth; modemqmi.fth talks to it. Receive only: no word here or
\ there is for texts, calls, data or registering with a network.
\     .MODEM-FILES                   its firmware, and does it fit? only reads the storage
\     POWER-TEST                     rails and clocks on, read its mailbox, all off
\     LOADER-TEST                    its ROM starts the small signed loader, then all off
\     COPY-TEST                      the modem's four partitions to RAM, twice, the same?
\ Order and values: the stock kernel's pil-msa.c, pil-q6v5.c and msm8992.dtsi. S1 feeds
\ the digital parts, S2 the memories: their voltage is a number from 1 to 6, a "corner".
HEX

\ --- memory: nothing else uses it, see DESIGN.md ---
: RAM-AT   ( n -- physical ) ORIGIN -200000 AND + ;
9000000 RAM-AT CONSTANT MDM-AT     \ what the device tree keeps for the modem: 32 blocks
6400000 CONSTANT MDM-MOST
1A000000 RAM-AT CONSTANT MBA-AT    \ its loader, 1 MB; not mapped while it runs
1A200000 RAM-AT CONSTANT OPEN-AT   \ 180000 for files, then the list of pieces: it reads both
180000 CONSTANT OPEN-SIZE
OPEN-AT PHYS OPEN-SIZE + CONSTANT M-LIST
1A400000 RAM-AT PHYS CONSTANT COPY-AT     \ 4 copies, 200000 each, and one more place
COPY-AT 800000 + CONSTANT SPARE
: M-UNMAP  ( physical blocks -- )
  8 * SWAP 15 RSHIFT 1FF AND 8 * 1FF000 + SWAP ERASE FORGET-MAP ;
: M-MAP    ( -- )                  \ what the modem sees too is not cached
  709 OPEN-AT 1 BLOCKS  705 COPY-AT ORIGIN + 5 BLOCKS  FORGET-MAP ;
\ ldr w0,[x23],#4; add x0,x20,x0; 1: cbz w22,2f; 4 times stp xzr,xzr,[x0],#16;
\ sub w22,w22,#64; b 1b; 2: ldr w22,[x23],#4   ( a u -- ) u in steps of 40
CODE ZERO40 B84046E0 8B000280 340000F6 A8817C1F A8817C1F A8817C1F A8817C1F 510102D6 17FFFFFA B84046F6 ;
\ In steps, as the clock is only looked at between words
: M-ZERO   ( a u -- )
  BEGIN DUP 10000 > WHILE OVER 10000 ZERO40 10000 - SWAP 10000 + SWAP REPEAT  DUP 3F AND >R -40 AND 2DUP ZERO40 + R> ZERO ;
: M-FORGET ( -- ) M-MAP COPY-AT A00000 M-ZERO OPEN-AT PHYS OPEN-SIZE M-ZERO ;

\ as COPY of emmc.fth, whose name the commander takes: ( from to u -- )
CODE COPY40 28C102E1 8B000280 8B010281 710102D6 54000143 A8C10C02 A8C11404 A8C11C06 A8C12408 A8810C22 A8811424 A8811C26 A8812428 17FFFFF6 310102D6 540000A0 38401402 38001422 710006D6 17FFFFFC B84046F6 ;
: M-COPY   ( from to u -- )
  BEGIN DUP 4000 > WHILE >R 2DUP 4000 COPY40 4000 + SWAP 4000 + SWAP R> 4000 - REPEAT COPY40 ;

\ --- its four partitions, in RAM; the storage is only ever read ---
: NAME,    ( -- ) PARSE-NAME DUP C, DUP >R S, F R> - FOR 0 C, NEXT ;
\ 30 each: the modem's name, ours, 20 size or 0, 24 sum, 28 is it open
CREATE COPIES
  NAME, /boot/modem_fs1 NAME, modemst1 0 , 0 , 0 , 0 ,
  NAME, /boot/modem_fs2 NAME, modemst2 0 , 0 , 0 , 0 ,
  NAME, /boot/modem_fsg NAME, fsg      0 , 0 , 0 , 0 ,
  NAME, /boot/modem_fsc NAME, fsc      0 , 0 , 0 , 0 ,
: COPY#    ( i -- entry ) 30 * COPIES + ;
: COPY-OF  ( i -- a ) 200000 * COPY-AT + ;
VARIABLE C-FROM   VARIABLE C-SIZE  \ first sector; bytes
: FIND-COPY ( i -- ok? )
  COPY# 10 + COUNT PARTITION DUP 1- 1000 U< 0= IF 2DROP 0 EXIT THEN
  9 LSHIFT C-SIZE ! C-FROM ! -1 ;
: STORED   ( a -- sum ) C-FROM @ OVER C-SIZE @ DRIVE-READ  C-SIZE @ CRC32 ;
: COPY-IN  ( i -- ok? ) \ read twice: only if both are the same does it count
  DUP COPY# 20 + C ERASE  DUP FIND-COPY 0= IF DROP 0 EXIT THEN
  >R  R@ COPY-OF STORED DUP SPARE STORED = DUP IF
    C-SIZE @ R@ COPY# 20 + !  OVER R@ COPY# 24 + ! THEN  NIP R> DROP ;
: COPIES-IN ( -- ok? ) -1 4 FOR R@ 1- COPY-IN AND NEXT ;
: STORED-SAME? ( i -- f ) \ has the storage changed since?
  DUP FIND-COPY IF COPY# 24 + @ SPARE STORED = ELSE DROP 0 THEN ;
: COPY-SAME? ( i -- f ) \ has the modem written to our copy?
  DUP COPY-OF OVER COPY# 20 + @ CRC32 SWAP COPY# 24 + @ = ;
: .SAME    ( f -- ) IF ." same " ELSE ." CHANGED " THEN ;
: .COPIES  ( -- ) \ no contents, not even the sums
  4 FOR 4 R@ - DUP COPY# 10 + COUNT TYPE SPACE DUP COPY# 20 + @ U. ." storage: "
    DUP STORED-SAME? .SAME ." copy: " COPY-SAME? .SAME CR NEXT ;
: COPY-TEST ( -- ) M-MAP COPIES-IN IF .COPIES ELSE ." not read twice the same " THEN M-FORGET ;

\ --- its firmware: an ELF file in pieces, like the ADSP's ---
VARIABLE M-READER  ' LOAD-FILE M-READER !                       \ a test has its own
CREATE M-NAME S" modem/image/modem.b00" S,
: M-PATH   ( i -- a u ) A U/MOD 30 + M-NAME 13 + C! 30 + M-NAME 14 + C! M-NAME 15 ;
VARIABLE LIST#                     \ bytes of modem.mdt
: M-PIECE  ( i -- a ) 20 * M-LIST 1C + @ + M-LIST + ;  \ kind, -, -, address, in file, size, flags
: M-PIECES ( -- n ) M-LIST 2C + W@ ;
: M-REAL?  ( piece -- f ) DUP LOADED? SWAP 14 + @ 0= 0= AND ;     \ some are empty
VARIABLE M-LOW   VARIABLE M-FOUND
: M-NEXT   ( from -- i | -1 ) \ the lowest piece from this address on
  -1 M-LOW !  -1 M-FOUND !  M-PIECES FOR
    R@ 1- M-PIECE DUP M-REAL? IF C + @         ( from address )
      2DUP 1+ U< OVER M-LOW @ U< AND IF DUP M-LOW ! R@ 1- M-FOUND ! THEN THEN DROP
  NEXT DROP M-FOUND @ ;
: M-END    ( i -- address ) M-PIECE DUP C + @ SWAP 14 + @ + ;
VARIABLE M-BASE                    \ the address it was linked for: 7000000; it may lie elsewhere
: M-PLACE  ( i -- physical ) \ it must lie in the modem's memory and not be short
  M-PIECE >R  R@ C + @ M-BASE @ -  DUP R@ 14 + @ MDM-MOST FITS?
  0 R@ 10 + @ R> 14 + @ FITS? AND 0= IF S" a piece outside its memory" ERROR THEN  MDM-AT + ;
VARIABLE M-EACH                      \ ( i -- )
: M-ALL   ( xt -- ) \ for each to be loaded, in order of address; all, and none over another
  M-EACH !  0 M-PIECES FOR R@ 1- M-PIECE M-REAL? - NEXT  0    ( left from )
  BEGIN M-NEXT DUP 0< 0= WHILE DUP >R M-EACH @ EXECUTE  1- R> M-END REPEAT DROP
  IF S" pieces overlap" ERROR THEN ;
: M-READ-LIST ( -- )
  S" modem/image/modem.mdt" M-LIST 80000 M-READER @ EXECUTE DUP LIST# !
  34 <  M-LIST @ 464C457F = 0= OR  M-PIECES 1- 40 U< 0= OR
  IF S" no list of the modem's pieces" ERROR THEN
  M-LIST 1C + @ M-PIECES 20 * LIST# @ FITS? 0= IF S" the list is short" ERROR THEN
  0 M-NEXT 0< IF S" no pieces" ERROR THEN  M-LOW @ M-BASE ! ;
VARIABLE P-TO   VARIABLE P-IS
: M-LOAD   ( i -- ) \ what is not in the file is 0
  DUP M-PLACE PHYS P-TO !  DUP M-PIECE P-IS !  PET
  P-IS @ 10 + @ IF
    M-PATH P-TO @ P-IS @ 10 + @ M-READER @ EXECUTE
    P-IS @ 10 + @ = 0= IF S" a piece of the modem is missing" ERROR THEN
  ELSE DROP THEN
  P-TO @ P-IS @ 10 + @ +  P-IS @ 14 + @ P-IS @ 10 + @ -  M-ZERO ;
VARIABLE TOTAL
: .PIECE   ( i -- )
  DUP M-PLACE DROP  DUP U.  DUP M-PIECE DUP C + @ U. DUP 14 + @ DUP U. TOTAL +!
  10 + @ DUP U. ?DUP IF SWAP M-PATH FILE-SIZE = IF ." ok" ELSE ." WRONG SIZE" THEN ELSE DROP THEN CR ;
: .MODEM-FILES ( -- )
  M-MAP M-READ-LIST  0 TOTAL !  ." list " LIST# @ U. ." loader " S" modem/image/mba.b00" FILE-SIZE U. CR
  ." piece address size in-file" CR  ['] .PIECE M-ALL  ." together " TOTAL @ U. ." all fit" CR ;

\ --- rails and clocks ---
FC880000 PHYS CONSTANT Q6          \ the switches of the modem's processor
FC820000 PHYS CONSTANT MBOX        \ 0 loader, 4 ROM, 8 command, C status, 10 list, 14 pieces, 18 bytes of them
FD485000 PHYS CONSTANT M-PORTS     \ its three ways to the memory bus
: BITS-ON  ( bits a -- ) DUP @ ROT OR SWAP ! DSB ;
: BITS-OFF ( bits a -- ) DUP @ ROT -1 XOR AND SWAP ! DSB ;
: M-WAIT   ( xt ms -- f ) \ until it gives true
  HZ 3E8 / * TICKS + >R
  BEGIN PET DUP EXECUTE IF R> 2DROP -1 EXIT THEN TICKS R@ - 0< 0= UNTIL R> 2DROP 0 ;
: M-CORNER   ( id -- ok? ) \ the highest, as the stock kernel asks while the modem starts
  SMPA SWAP RPM[ 1 SWEN' RPM, 6 [ 4CHARS corn ] LITERAL RPM, ]RPM ;
: M-RAIL   ( -- ok? ) \ S7, the modem's own: 1 V, 100 mA
  SMPA 7 RPM[ 1 SWEN' RPM, F4240 [ 4CHARS uv ] LITERAL RPM, 64 [ 4CHARS ma ] LITERAL RPM, ]RPM ;
: M-BUS    ( 0|1 -- ok? ) [ 4CHARS mcfg ] LITERAL 0 RPM[ [ 4CHARS Enab ] LITERAL RPM, ]RPM ;
: M-DATA   ( kHz -- ok? ) [ 4CHARS ipa ] LITERAL 0 RATE ;  \ the engine for data: the modem sets it up
VARIABLE M-STATE  0 M-STATE !      \ 0 off, 1 rail, 2 clocks, 3 processor, 4 its own program
VARIABLE M-HELD  0 M-HELD !            \ the loader has locked its memory: a write there may hang us
VARIABLE RELEASED   VARIABLE RESET-AT      \ ticks: its processor ran from here to there

\ --- the limit: from its release to its reset at most MOST-MS ---
\ Two guards, each looks every 5 ms. The first is kind: when 500 ms are left it gives an error
\ between any two words, as Ctrl-C does, and then M-OFF has time for all it does. The second
\ is in the timer's interrupt and needs no words at all: 50 ms before the end it
\ puts the modem into reset itself, also if the program hangs. Not if the bus itself hangs
VARIABLE MOST-MS  1388 MOST-MS !
VARIABLE STOP-AT  0 STOP-AT !      \ ticks, or 0: no first guard
CREATE LAST-AT 18 ALLOT            \ ticks or 0; 4 when it struck; 8 GICC, C period, 10 reset, 14 DETOUR
LAST-AT 18 ERASE
\ as TIMER of trap.fth, then: is the time over? then note when, 1 to the reset
\ stp x0,x1,[sp,#-32]!; str x2,[sp,#16]; ldr w0,LAST-AT; ldp w1,w2,[x0,#8]; msr cntv_tval_el0,x2;
\ isb; ldr w2,[x1,#12]; str w2,[x1,#16]; ldr w2,[x0]; cbz w2,1f; mrs x1,cntvct_el0; sub w2,w1,w2;
\ tbnz w2,#31,1f; str wzr,[x0]; str w1,[x0,#4]; ldr w2,[x0,#16]; mov w1,#1; str w1,[x2]; dsb sy;
\ 1: ldr w25,[x0,#20]; mov w27,#1; ldr x2,[sp,#16]; ldp x0,x1,[sp],#32; eret
CODE M-STRIKE A9BE07E0 F9000BE2 180002C0 29410801 D51BE302 D5033FDF B9400C22 B9001022 B9400002 34000142 D53BE041 4B020022
  37F800E2 B900001F B9000401 B9401002 52800021 B9000041 D5033F9F B9401419 5280003B F9400BE2 A8C207E0 D69F03E0 00000000 ;
: ON-TIMER ( xt -- ) DI 5 HANDLE VECTORS DUP 800 + SYNC 1 COUNTDOWN EI ;
VARIABLE TICK-WAS  0 TICK-WAS !    \ what DETOUR called before, or 0: no guards
VARIABLE TICK#
: ?STOP    ( -- ) \ once; not in the middle of input or of what must not break
  STOP-AT @ DUP IF TICKS - 0<  HOLD @ ASKING @ OR 0= AND THEN
  IF 0 STOP-AT !  S" out of time" ERROR THEN ;
: GUARD-TICK ( -- ) \ the others are still called 18 times a second
  1 TICK# +!  TICK# @ A > IF 0 TICK# ! TICK-WAS @ EXECUTE THEN  ?STOP ;
: GUARDS   ( ms -- ) \ from now on; again: from then on
  0 STOP-AT !  HZ 3E8 / * TICKS +                    ( end )
  TICK-WAS @ 0= IF
    0 LAST-AT !  0 LAST-AT 4 + !  ['] TIMER 30 + @ LAST-AT 8 + !  HZ C8 / LAST-AT C + !
    GCC 1680 + ORIGIN + LAST-AT 10 + !  ['] DETOUR 4 + ORIGIN + LAST-AT 14 + !
    LAST-AT ORIGIN + ['] M-STRIKE 64 + !
    ['] DETOUR 14 + @ TICK-WAS !  0 TICK# !  ['] GUARD-TICK ['] DETOUR 14 + !  ['] M-STRIKE ON-TIMER THEN
  DUP HZ 14 / - 1 OR LAST-AT !  HZ 1 RSHIFT - 1 OR STOP-AT ! ;
: STRUCK   ( -- ticks | 0 ) LAST-AT 4 + @ ;
: NO-GUARDS ( -- ) \ only when the modem is in reset
  0 STOP-AT !  TICK-WAS @ IF
    0 LAST-AT !  ['] TIMER ON-TIMER  TICK-WAS @ ['] DETOUR 14 + !  0 TICK-WAS ! THEN ;
VARIABLE RUNNING   VARIABLE RAN
: M-CALM     ( -- ) RUNNING @ CATCH RAN !  0 STOP-AT ! ;
: GUARDED-CATCH ( xt -- error ) \ outside of it the first guard never strikes
  RUNNING !  ['] M-CALM CATCH ?DUP IF RAN ! THEN  RAN @ ;
VARIABLE AXI-WAS   VARIABLE DATA-ON  0 DATA-ON !
VARIABLE VOTES                     \ clock bits that we added
: VOTE     ( bits -- ) DUP GCC 1484 + @ -1 XOR AND VOTES +!  GCC 1484 + BITS-ON ;
: AXI-ON?  ( -- f ) GCC 284 + @ 0< 0= ;
: ROM-ON?  ( -- f ) GCC E04 + @ 0< 0= ;
: M-RESET  ( 0|1 -- ) GCC 1680 + ! DSB 1 MS ;
: M-POWER  ( -- ok? )
  M-STATE @ IF 0 EXIT THEN  0 VOTES !
  2 M-CORNER DUP IF DROP 1 M-CORNER THEN DUP IF DROP 1B7740 LDOA C REG-ON THEN
  DUP IF DROP M-RAIL THEN  0= IF 0 EXIT THEN  1 M-STATE !
  0 M-RESET  1 M-BUS 0= IF 0 EXIT THEN  2 M-STATE !
  GCC 284 + @ 1 AND AXI-WAS !  1 GCC 284 + BITS-ON ['] AXI-ON? A M-WAIT 0= IF 0 EXIT THEN
  400 VOTE ['] ROM-ON? A M-WAIT  8000000 VOTE 1 MS ;
VARIABLE H-PORT
: HALTED?  ( -- f ) H-PORT @ 4 + @ ;
: HALT     ( offset -- ) \ no more memory traffic, before it is reset
  M-PORTS + H-PORT !  1 H-PORT @ ! DSB  ['] HALTED? 64 M-WAIT 0= IF ." port busy " THEN  0 H-PORT @ ! DSB ;
: .MBOX    ( -- ) \ no secrets in there: addresses and states
  ." mailbox " 0 BEGIN DUP 20 < WHILE DUP MBOX + @ U. 4 + REPEAT DROP ;
\ As the stock kernel after a start that failed: the loader gives its memory back, and says 6
: FREED?   ( -- f ) MBOX C + @ DUP 6 = SWAP 0< OR ;
: GIVE-BACK ( -- ) FFFFDEAD MBOX 8 + ! DSB ['] FREED? 64 M-WAIT DROP  MBOX C + @ 6 = 0= M-HELD !
  M-HELD @ IF ." it keeps its memory: " .MBOX THEN ;
: M-QUIET  ( -- ) M-STATE @ 3 = IF GIVE-BACK THEN  M-STATE @ 2 > IF 180 HALT 200 HALT 280 HALT THEN ;
\ The rails S1, S2 and L12 stay as they are: others hang on them too
: M-OFF    ( -- )
  0 STOP-AT !  M-STATE @ 0= IF EXIT THEN
  ['] M-QUIET CATCH  1 M-RESET  STRUCK ?DUP 0= IF TICKS THEN RESET-AT !  NO-GUARDS  THROW        \ the reset comes even after Ctrl-C
  M-STATE @ 1 > IF VOTES @ GCC 1484 + BITS-OFF  AXI-WAS @ 0= IF 1 GCC 284 + BITS-OFF THEN
    0 M-BUS DROP  DATA-ON @ IF 0 M-DATA DROP 0 DATA-ON ! THEN THEN
  SMPA 7 REG-OFF IF 0 M-STATE ! THEN ;
: M-SURELY-OFF ( -- ) \ and say what is true
  3 FOR M-STATE @ IF ['] M-OFF CATCH DROP THEN NEXT
  GCC 1680 + @ 1 AND IF ." in reset, " THEN
  M-STATE @ IF ." BUT NOT ALL OFF: restart the phone" ELSE ." all off" THEN CR ;
: M-TRY    ( xt -- ) \ run it; whatever happens, all is off afterwards
  GUARDED-CATCH  M-SURELY-OFF  THROW ;
: POWER-ONLY ( -- ) M-POWER IF ." power ok " .MBOX ELSE ." no power, step " M-STATE @ . THEN ;
: POWER-TEST ( -- ) ['] POWER-ONLY M-TRY ;

\ --- the ROM and the loader, "PBL" and "MBA" ---
\ The ROM checks the loader's signature and starts it. The loader then waits for a list and
\ pieces, command 1 and 2; without those nothing of the modem's own program can run.
VARIABLE PWR
: PWR+     ( bits -- ) PWR @ OR DUP PWR ! Q6 30 + ! DSB ;
: PWR-     ( bits -- ) -1 XOR PWR @ AND DUP PWR ! Q6 30 + ! DSB ;
: Q6-XO?   ( -- f ) Q6 38 + @ 0< 0= ;
: Q6-ON    ( -- ok? )
  20 Q6 110 + ! DSB  7 Q6 14 + BITS-ON       \ settings of its memories; in reset, stopped
  1 Q6 38 + BITS-ON  ['] Q6-XO? 1 M-WAIT 0= IF 0 EXIT THEN
  Q6 30 + @ PWR !  1000000 PWR+ 1 MS 2000000 PWR+      \ its switch, then around its regulator
  FFF00 PWR+  1 8 FOR DUP PWR+ 2* NEXT DROP            \ memories, the last ones one by one
  200000 PWR-  100000 PWR-  400000 PWR-                \ clamps
  3 Q6 14 + BITS-OFF  2 Q6 20 + BITS-ON -1 ;           \ out of reset, clock: it runs
: ROM-SAYS ( -- n ) MBOX 4 + @ ;
: MBA-SAYS ( -- n ) MBOX C + @ ;
: MBA-IN   ( -- ) \ the loader to its place, which is then no longer ours to look at
  M-STATE @ IF S" the modem is on" ERROR THEN
  M-HELD @ IF S" the loader kept its memory: restart the phone" ERROR THEN
  M-MAP  709 MBA-AT 1 BLOCKS FORGET-MAP  MBA-AT PHYS 100000 ZERO40
  S" modem/image/mba.b00" MBA-AT PHYS 100000 M-READER @ EXECUTE
  400 < IF S" no loader" ERROR THEN  DSB MBA-AT 1 M-UNMAP ;
: LOADER   ( -- ok? ) \ the power must be on
  MBOX 8 + @ IF ." a command is waiting " 0 EXIT THEN
  MBA-AT MBOX ! DSB  3 M-STATE !  1 M-HELD !  TICKS RELEASED !  MOST-MS @ GUARDS  Q6-ON 0= IF ." processor clock " 0 EXIT THEN
  TICKS  ['] ROM-SAYS 3E8 M-WAIT DROP  ROM-SAYS 1 = 0= IF DROP ." ROM " .MBOX 0 EXIT THEN
  ['] MBA-SAYS 3E8 M-WAIT DROP  TICKS SWAP - HZ 3E8 / / ." loader up after " . ." ms "
  MBA-SAYS 1- 2 U< DUP 0= IF .MBOX THEN ;
: LOADER-ONLY ( -- ) MBA-IN  M-POWER IF LOADER IF ." ok " THEN .MBOX ELSE ." no power " THEN ;
: LOADER-TEST ( -- ) ['] LOADER-ONLY M-TRY ;
