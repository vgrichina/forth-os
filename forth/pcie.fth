\ pcie.fth: the PCI Express port and the Wi-Fi chip behind it, a QCA6174. Needs rpm.fth.
\ PCIE-ON ( -- ok? ) powers both and brings the link up. Then the chip's
\ registers are 2 MB at WLAN. The numbers are from Google's pci-msm.c and the device tree.

\ --- pins and power ---
: PIN-CFG ( config pin -- ) PIN ! ;        \ pull + function * 4 + strength * 40 + output 200
: PIN-OUT ( 0|1 pin -- ) SWAP 2* SWAP PIN 4 + ! ;
: WLAN-POWER ( -- ok? ) \ a regulator for it alone, on when pin 9 of the PMIC is high
  0 71 PIN-OUT 3C1 71 PIN-CFG              \ 71: its enable pin, low for now
  1B7740 LDOA 1E REG-ON                    \ its crystal; S4 for its pins is always on
  2 C841 PMIC!  11 C840 PMIC!  80 C846 PMIC!  5 MS
  1 1 PIN-OUT 200 1 PIN-CFG A MS           \ 1: a strap
  1 71 PIN-OUT A MS ;
: WLAN-OFF ( -- ) 0 23 PIN-OUT 1 MS 0 71 PIN-OUT 10 C840 PMIC! ;

\ --- clocks ---
: GCC!    ( n offset -- ) GCC + ! ;
: CLOCK-ON ( offset -- ok? ) \ bit 31: still off
  DUP CLOCK 64 FOR DUP GCC + @ 80000000 AND 0= IF R> 2DROP -1 EXIT THEN 1 MS NEXT DROP 0 ;
: SOURCE  ( config offset -- ) \ take over a new setting of a clock's source
  2DUP 4 + GCC! NIP DUP GCC + @ 1 OR OVER GCC!  1 SWAP GCC + SETTLE ;
: PCIE-CLOCKS ( -- ok? )
  1AC4 GCC + @ -FFF007 AND 282000 OR 1AC4 GCC!             \ its power domain
  1AC4 GCC + @ -2 AND 1AC4 GCC!  1 MS  1AC4 GCC + @ 80000000 AND 0= IF 0 EXIT THEN
  8 XO-ON
  1 1B08 GCC! -13 1B0C GCC! -14 1B10 GCC! 2001 1B00 SOURCE  \ 19.2 MHz / 19
  1AD4 CLOCK-ON AND 1AD0 CLOCK-ON AND 1ACC CLOCK-ON AND 1AC8 CLOCK-ON AND
  1E00 CLOCK  0 1B18 GCC! ;                                 \ the PHY's own regulator, reset

\ --- the secure firmware sets up who may access what; the kernel asks it to ---
\ mov x3,x22; ldp w2,w1,[x23],#8; ldr w0,[x23],#4; mov x4,xzr; mov x5,xzr; mov x6,xzr;
\ str x30,[sp,#-16]!; smc #0; ldr x30,[sp],#16; str w0,[x23,#-4]!; mov w22,w1   ( function kinds a b -- error result )
CODE SMC
  AA1603E3 28C106E2 B84046E0 AA1F03E4 AA1F03E5 AA1F03E6
  F81F0FFE D4000003 F84107FE B81FCEE0 2A0103F6 ;
: SECURE-CFG ( device -- ok? ) >R 2000C02 2 R> 0 SMC OR 0= ;

\ --- the analog part ---
FC526000 PHYS CONSTANT PHY
FC520000 PHYS CONSTANT PARF
FF000000 PHYS CONSTANT PCIC        \ the port's own configuration space
FF100000 PHYS CONSTANT PCIX        \ the chip's, once there is a window
CREATE PHY-TABLE                   \ value * 10000 + register
  RAW 04 06 03 00  48 00 08 00  AC 00 82 00  0C 01 03 00  00 01 D5 00  04 01 AA 00
  08 01 4D 00  9C 00 03 00  90 00 06 00  94 00 1A 00  14 01 7C 00  34 00 1F 00
  38 00 12 00  3C 00 0F 00  24 00 01 00  0C 00 03 00  10 00 00 00  A0 00 FF 00
  14 00 46 00  00 04 F4 00  08 04 2C 00  04 00 E1 00  4C 00 91 00  50 00 07 00
  E0 00 20 00  E8 00 77 00  F0 00 15 00  68 02 03 00  14 04 09 00  18 04 04 00
  1C 04 49 00  A8 04 FF 00  AC 04 1F 00  B0 04 FF 00  B4 04 00 00  BC 04 1E 00
  F0 04 67 00  F4 04 80 00  F8 04 40 00  00 05 B0 00  04 05 06 00  10 01 10 00
  48 06 10 00  50 06 A3 00  54 06 4B 00  4C 06 4D 00  00 06 00 00  08 06 03 00 ;
HERE PHY-TABLE - 4 / CONSTANT #PHY
: PHY-INIT ( -- ) PHY-TABLE #PHY FOR
  DUP @ DUP 10 RSHIFT SWAP FFFF AND PHY + ! DSB 4 + NEXT DROP ;

: UNTIL-IS   ( mask value a ms -- ok? ) \ until a & mask = value
  FOR >R 2DUP R@ @ ROT AND = IF R> R> 2DROP 2DROP -1 EXIT THEN R> 1 MS NEXT DROP 2DROP 0 ;
: BITS!   ( clear set a -- ) >R SWAP -1 XOR R@ @ AND OR R> ! DSB ;
: BUS-WINDOW  ( type from to target -- ) \ number 0, 4 KB
  0 PCIC 900 + ! DSB 0 PCIC 908 + ! DSB
  PCIC 918 + !  PCIC 914 + !  PCIC 90C + !  PCIC 904 + !
  0 PCIC 910 + !  0 PCIC 91C + !  DSB  80000000 PCIC 908 + ! DSB ;

VARIABLE PCIE-STEP                 \ how far it came, for the case that it fails
: PCIE-LINK ( -- ok? )
  1 PCIE-STEP !
  1 0 PARF 40 + BITS!  0 PARF 168 + !  365E PARF !  1000000 PARF 16C + !
  PHY-INIT 2 PCIE-STEP !  1 MS
  0 1B14 GCC!  201 1ADC SOURCE  1AD8 CLOCK
  40 0 PHY 728 + 14 UNTIL-IS 0= IF 0 EXIT THEN  3 PCIE-STEP !
  A MS  1 23 PIN-OUT  1 MS                 \ let the chip out of reset
  7000 5000 PCIC 78 + BITS!                \ reads of up to 4 KB
  0 100 PARF 1B0 + BITS!                   \ start
  400 400 FF000F28 PHYS C8 UNTIL-IS 0= IF 0 EXIT THEN  4 PCIE-STEP !
  20000000 20000000 PCIC 80 + 64 UNTIL-IS 0= IF 0 EXIT THEN  5 PCIE-STEP !
  4 FF100000 FF100FFF 1000000 BUS-WINDOW       \ bus 1, device 0
  0 8000 PCIC 70C + BITS!  0 30000 PCIC 3C + BITS!  0 F PCIC 78 + BITS! -1 ;

FF400000 PHYS CONSTANT WLAN
: PCIE-BARS ( -- ) \ where the chip appears, and let it read and write our memory
  10100 PCIC 18 + !  FF50FF40 PCIC 20 + !  0 6 PCIC 4 + BITS!
  WLAN ORIGIN + PCIX 10 + !  0 PCIX 14 + !  0 406 PCIX 4 + BITS! ;  \ 400: no interrupts
: PCIE-ON ( -- ok? )
  0 PCIE-STEP !
  0 23 PIN-OUT 201 23 PIN-CFG  B 24 PIN-CFG  1 25 PIN-CFG   \ reset, clock request, wake
  WLAN-POWER 0= IF 0 EXIT THEN
  1B7740 LDOA C REG-ON  E LDOA C REG-LOAD AND
  F4240 LDOA 1C REG-ON AND  28 LDOA 1C REG-LOAD AND 0= IF 0 EXIT THEN
  PCIE-CLOCKS 0= IF 0 EXIT THEN
  B SECURE-CFG DROP
  PCIE-LINK DUP IF PCIE-BARS THEN ;
