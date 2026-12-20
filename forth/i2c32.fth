\ Malbec I2C2 only. Assume inherited supply, pinmux, clocks and idle AP DMA.
\ Master registers are halfwords, DMA registers words. No transfer at boot.
1001E000 PHYS CONSTANT I2C2
11000180 PHYS CONSTANT PDMA
DMA 1000 + CONSTANT PREFIX
DMA 1100 + CONSTANT RESULT
\ ldrh r4,[r8,r4]
CODE H@ E19840B4 ;
\ ldr r0,[r5],#4; strh r0,[r8,r4]; ldr r4,[r5],#4
CODE H! E4950004 E18800B4 E4954004 ;
: I@ I2C2 + H@ ;
: I! I2C2 + H! ;
: D! PDMA + ! ;
: BUS-RESET 2 C D! 0 C D! 1 50 I! DSB ;
: BUS-INIT
  BUS-RESET 3 40 I! 0 54 I! 1 70 I!
  40C 20 I! 0 48 I! 8001 28 I! 2 1C I!   \ 26 MHz / (2*2*5*13) = 100 kHz
  17 C I! 1 38 I! 7 8 I! 0 0 D! 0 54 D! 0 58 D!
  RESULT ORIGIN + 20 D! ;
: BUS-GO ( start -- ) DSB 1 8 D! DSB 24 I! ;
: BUS-WAIT ( -- status )   \ 0 done, -1 NACK, -2 timeout
  TICKS BEGIN C I@ 7 AND ?DUP IF
    6 AND IF DROP -1 EXIT THEN
    PDMA 8 + @ 1 AND 0= IF DROP 1 C I! DSB 0 EXIT THEN
  THEN DUP TICKS SWAP - HZ A / U< 0= UNTIL DROP -2 ;
: I2C-READ ( slave reg bytes n -- status )
  \ bytes = 0 plain read, 1 or 2 LE register select with repeated start.
  2DUP 1 201 WITHIN SWAP 3 U< AND 0= IF 2DROP 2DROP -3 EXIT THEN
  >R >R PREFIX H! R> SWAP DUP 80 U< 0= IF R> DROP 2DROP -3 EXIT THEN
  BUS-INIT R@ 28 D! 2* OVER IF
    4 I! 33E 10 I! DUP 14 I! 24 D! R> 6C I! 2 18 I!
    PREFIX ORIGIN + 1C D! 0 18 D! 1
  ELSE
    1+ 4 I! DROP 32C 10 I! R> 14 I! 1 18 I! 1 18 D! 4001
  THEN BUS-GO BUS-WAIT 0 8 I! DUP IF BUS-RESET THEN ;
: REG@ ( slave reg -- byte | error )
  1 1 I2C-READ DUP 0= IF DROP RESULT C@ THEN ;
