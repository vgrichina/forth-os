\ rpm.fth: asks the RPM, a small processor that owns the regulators and the shared
\ clocks, to turn some on. Requests go through a channel in shared memory, "SMD".
\     1B7740 LDOA 1E REG-ON .        1.8 V on LDO 30: -1 if the RPM agrees
\     8 XO-ON .                      the 19.2 MHz clock output LN_BB
\ It sends only active requests. Sleep ones do not matter, as we never power down; nor
\ is "scaling" turned on: after that the RPM would slow every bus nobody asked for.

: 4CHARS  ( -- n ) \ the next word's letters as a cell, as the RPM spells its names
  PARSE-NAME 0 SWAP FOR 8 LSHIFT OVER R@ 1- + C@ OR NEXT NIP ;
4CHARS ldoa CONSTANT LDOA          \ types of PM8994's regulators; id as in "L30"
4CHARS smpa CONSTANT SMPA
4CHARS vsa  CONSTANT VSA           \ switches LVS1, LVS2
4CHARS smpb CONSTANT SMPB          \ PMI8994
4CHARS clka CONSTANT CLKA          \ outputs of the crystal clock
4CHARS clk1 CONSTANT CLK1          \ buses: 0 peripheral, 1 system, 2 configuration
4CHARS clk2 CONSTANT CLK2          \ memory: 0

\ --- shared memory ---
\ Its address is in a note the bootloader leaves at FE805FF0. Mapped as a device, so that
\ the CPU does not read ahead into parts that belong to others.
VARIABLE SMEM
: SMEM-ON ( -- ok? )
  FE805FF0 PHYS DUP @ 49494953 = 0= IF DROP 0 EXIT THEN  8 + @
  DUP 15 RSHIFT 8 * 1FF000 + >R  DUP F01 OR R@ !  600000 R> 4 + !  DSB
  PHYS SMEM ! -1 ;
: SMEM-ITEM ( n -- a u ) \ a table of: taken, offset, size, another base or 0
  10 * D0 + SMEM @ + >R
  R@ C + @ -4 AND ?DUP IF PHYS ELSE SMEM @ THEN R@ 4 + @ +  R> 8 + @ ;

\ --- the channel ---
\ Each side has 11 cells: state, 3 lines of a modem, ring, I wrote, I read, state
\ changed, no interrupts please, then where its data was read and written up to
VARIABLE RPM-US     VARIABLE RPM-IT
VARIABLE FIFO-US    VARIABLE FIFO-IT    VARIABLE FIFO#
: RPM-CHANNEL ( -- n | -1 ) \ rpm_requests, of type F, in the list of channels
  D SMEM-ITEM DROP 40 FOR
    DUP @ 5F6D7072 = OVER 18 + @ FF AND F = AND IF 14 + @ R> DROP EXIT THEN
  20 + NEXT DROP -1 ;
: RPM-TELL ( -- ) DSB 1 F900D008 PHYS ! ;
: RPM-WAIT ( xt -- f ) \ until it gives true, for 1/2 second at most
  TICKS >R BEGIN DUP EXECUTE IF R> 2DROP -1 EXIT THEN TICKS R@ - HZ 2 / U< 0= UNTIL
  R> 2DROP 0 ;
: RPM-STATE ( n -- ) \ 0 closed, 1 opening, 2 open
  DUP 2 = 1 AND RPM-US @ 4 + 3 FOR 2DUP ! 4 + NEXT 2DROP
  RPM-US @ !  1 RPM-US @ 1C + !  RPM-TELL ;
: RPM-OPEN? ( -- f ) RPM-IT @ @ 2 = ;
: RPM-ON  ( -- ok? )
  SMEM @ 0= IF SMEM-ON 0= IF 0 EXIT THEN THEN
  RPM-CHANNEL DUP 0< IF DROP 0 EXIT THEN
  DUP E + SMEM-ITEM DROP DUP RPM-US ! 2C + RPM-IT !
  152 + SMEM-ITEM 2 / DUP FIFO# !  OVER FIFO-US !  + FIFO-IT !
  RPM-US @ @ 2 = RPM-OPEN? AND 0= IF
    0 RPM-IT @ 24 + !  0 RPM-US @ 28 + !  0 RPM-US @ 20 + !  1 RPM-STATE
    ['] RPM-OPEN? RPM-WAIT 0= IF 0 EXIT THEN  2 RPM-STATE
  THEN -1 ;

\ --- packets: 5 cells, of which the first is the size of what follows ---
VARIABLE FIFO>                     \ how far we have written
: FIFO+   ( i -- i ) 4 + DUP FIFO# @ = IF DROP 0 THEN ;
: FIFO!   ( n -- ) FIFO> @ DUP FIFO-US @ + ROT SWAP !  FIFO+ FIFO> ! ;
: FIFO?   ( -- f ) RPM-IT @ 24 + DUP @ SWAP 4 + @ = 0= ;
: FIFO@   ( -- n ) ['] FIFO? RPM-WAIT 0= IF 0 EXIT THEN
  RPM-IT @ 24 + @ DUP FIFO-IT @ + @ SWAP FIFO+ RPM-IT @ 24 + ! ;

CREATE RPM-PAIRS 60 ALLOT          \ the request: key, 4, value each
VARIABLE RPM-PAIR#   VARIABLE RPM-ID   VARIABLE RPM-TYPE   VARIABLE RPM-NUMBER
4CHARS req  CONSTANT REQ'          \ (these spell a cell of letters)
4CHARS swen CONSTANT SWEN'
: RPM[    ( type id -- ) RPM-NUMBER ! RPM-TYPE ! 0 RPM-PAIR# ! ;
: RPM,    ( value key -- ) RPM-PAIRS RPM-PAIR# @ + >R R@ ! 4 R@ 4 + ! R> 8 + ! C RPM-PAIR# +! ;
: RPM-SEND ( -- )
  RPM-US @ 28 + @ FIFO> !  1 RPM-ID +!
  RPM-PAIR# @ 1C + FIFO!  4 FOR 0 FIFO! NEXT
  REQ' FIFO!  RPM-PAIR# @ 14 + FIFO!
  RPM-ID @ FIFO!  0 FIFO!  RPM-TYPE @ FIFO!  RPM-NUMBER @ FIFO!  RPM-PAIR# @ FIFO!
  RPM-PAIRS RPM-PAIR# @ 4 / FOR DUP @ FIFO! 4 + NEXT DROP
  DSB FIFO> @ RPM-US @ 28 + !  DSB 1 RPM-US @ 14 + !  RPM-TELL ;
\ It answers req, size, msg#, 4, our number; and err, size, text if it refuses
VARIABLE RPM-ERR                   \ size of the last answer; C is a yes
: RPM-ANSWER ( -- number )
  FIFO@ 4 FOR FIFO@ DROP NEXT  4 / 2 - 0 MAX  FIFO@ DROP FIFO@ RPM-ERR !  0 SWAP
  BEGIN DUP WHILE FIFO@ >R 1- RPM-ERR @ 4 / OVER - 3 = IF NIP R@ SWAP THEN R> DROP REPEAT DROP
  0 RPM-IT @ 14 + !  1 RPM-US @ 18 + !  RPM-TELL ;
: ]RPM    ( -- ok? ) \ sends and waits
  RPM-US @ 0= IF RPM-ON 0= IF 0 EXIT THEN THEN  RPM-SEND
  4 FOR RPM-ANSWER RPM-ID @ = IF R> DROP RPM-ERR @ C = EXIT THEN NEXT 0 ;

\ --- what it is for; only with values of the device tree ---
: REG-ON  ( uV type id -- ok? ) RPM[ 1 SWEN' RPM, [ 4CHARS uv ] LITERAL RPM, ]RPM ;
: REG-OFF ( type id -- ok? ) RPM[ 0 SWEN' RPM, ]RPM ;
: REG-LOAD ( mA type id -- ok? ) \ above 5 or 10 an LDO leaves its low power mode
  RPM[ [ 4CHARS ma ] LITERAL RPM, ]RPM ;
: SWITCH-ON ( type id -- ok? ) RPM[ 1 SWEN' RPM, ]RPM ;       \ VSA: no voltage
: XO-ON   ( id -- ok? ) CLKA SWAP SWITCH-ON ;  \ 1 2 BB_CLK, 4 5 RF_CLK, 8 LN_BB, B C D DIV_CLK1..3
: RATE    ( kHz type id -- ok? ) RPM[ [ 4CHARS KHz ] LITERAL RPM, ]RPM ;
