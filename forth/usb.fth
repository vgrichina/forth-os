\ usb.fth: the USB port as a serial line (CDC ACM), so any computer can type.
\ The controller is Synopsys' DWC3. The bootloader used it for fastboot, so its
\ clocks and its analog part are set up; this starts its logic afresh.
\ Nothing uses interrupts: POLL runs while waiting for a key and in TICK.

F9200000 PHYS CONSTANT USB
: U@      USB + @ ;
: U!      USB + ! ;
CODE DSB D5033F9F ;                \ all writes reach memory before the next

\ Memory for the controller is in megabyte 3A (FB+620000 = 3A20000 on Nexus 5X),
\ uncached and outside GPU-VIEW (34..39, 3B), between eMMC DMA-AT (3A00000+20000) and ANNOUNCE (3A3E000).
\ a request of 10 bytes per endpoint, a ring of events at 100, then the buffers
\ Endpoints: 0 control out, 1 control in, 2 data out, 3 data in, 5 notices
FB @ 620000 + CONSTANT DMA
: BUF     ( endpoint -- a ) 1+ 200 * DMA + ;
10 BUFFER ACTIVE                   \ per endpoint: its transfer + 80, or 0
: ACTIVE? ( endpoint -- a ) 4 * ACTIVE + ;

: SETTLE  ( mask a -- ) \ wait until these bits are 0, for 1/4 second at most
  TICKS >R BEGIN 2DUP @ AND 0=  TICKS R@ - HZ 4 / U< 0=  OR UNTIL R> DROP 2DROP ;
: COMMAND ( p0 p1 command endpoint -- result )
  10 * C800 + USB + >R  ROT R@ 8 + !  SWAP R@ 4 + !  0 R@ !  DSB
  400 OR R@ C + !  400 R@ C + SETTLE  R> C + @ ;
: QUEUE   ( n kind endpoint -- ) \ start a transfer of n bytes
  DUP >R 10 * DMA + >R
  R@ DMA - 20 * 200 + DMA + ORIGIN + R@ !  0 R@ 4 + !
  SWAP R@ 8 + !  4 LSHIFT C03 OR R@ C + !
  0 R> ORIGIN + 6 R@ COMMAND  10 RSHIFT 7F AND 80 OR R> ACTIVE? ! ;
: CANCEL  ( endpoint -- )
  DUP ACTIVE? @ ?DUP IF
    OVER >R 7F AND 10 LSHIFT 908 OR 0 0 ROT R> COMMAND DROP
  THEN 0 SWAP ACTIVE? ! ;
: ENDPOINT ( p0 p1 endpoint -- ) \ set up and enable
  >R 1 R@ COMMAND DROP  1 0 2 R@ COMMAND DROP  1 R> LSHIFT C720 U@ OR C720 U! ;

\ --- who we are ---
: RAW     BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE NUMBER DROP C, REPEAT 2DROP ;
\ Vendor 1209, product 1: for experiments. The layout is a modem: a control part
\ whose notices (endpoint 82) are never sent, and a data part (1 and 81).
CREATE IDENTITY RAW 12 01 00 02 EF 02 01 40 09 12 01 00 00 01 00 02 03 01 ;
CREATE LAYOUT RAW 09 02 4B 00 02 01 00 C0 32  08 0B 00 02 02 02 01 00
  09 04 00 00 01 02 02 01 00
  05 24 00 10 01  05 24 01 00 01  04 24 02 02  05 24 06 00 01
  07 05 82 03 08 00 09
  09 04 01 00 02 0A 00 00 00  07 05 01 02 00 02 00  07 05 81 02 00 02 00 ;
CREATE ENGLISH RAW 04 03 09 04 ;
CREATE SPEED RAW 00 C2 01 00 00 00 08 ;                    \ 115200 8N1, ignored

\ --- control requests: setup, perhaps data, then an empty status packet ---
VARIABLE STAGE                     \ 0 setup next, 1 status next, 2 status sent
VARIABLE STATUS                    \ how to send it: kind * 10 + endpoint
VARIABLE LINKED                    \ the computer has set us up
VARIABLE OPEN                      \ and a program has opened the line
: LISTEN  0 STAGE !  8 2 0 QUEUE ;
: OKAY    31 STATUS ! ;
: REFUSE  0 0 4 0 COMMAND DROP LISTEN ;
: ASKED   ( offset -- n ) 0 BUF + W@ ;
: REPLY   ( a u -- )
  6 ASKED MIN >R 1 BUF R@ MOVE  R> 5 1 QUEUE  40 STATUS ! ;
: SPELL   ( a u -- ) \ reply with a string, in UTF-16
  DUP 2* 2 + 1 BUF C!  3 1 BUF 1+ C!  1 BUF 2 + SWAP
  FOR OVER C@ OVER C! 1+ 0 OVER C! 1+ SWAP 1+ SWAP NEXT 2DROP
  1 BUF DUP C@ REPLY ;
: DESCRIBE ( which -- )
  DUP 100 = IF DROP IDENTITY 12 REPLY ELSE
  DUP 200 = IF DROP LAYOUT 4B REPLY ELSE
  DUP 300 = IF DROP ENGLISH 4 REPLY ELSE
  DUP 302 = IF DROP PLATFORM SPELL ELSE
  303 = IF S" FORTH" SPELL ELSE REFUSE THEN THEN THEN THEN THEN ;
: HEAR    200 1 2 QUEUE ;
: LINK    ( -- ) \ set up the data endpoints
  2 CANCEL 3 CANCEL  C720 U@ 3 AND C720 U!  0 0 20009 0 COMMAND DROP
  1004 4000100 2 ENDPOINT  21004 6000100 3 ENDPOINT  40046 A080100 5 ENDPOINT
  1 LINKED !  HEAR ;
: REQUEST ( -- )
  1 STAGE !  OKAY  0 ASKED
  DUP 680 = IF DROP 2 ASKED DESCRIBE ELSE
  DUP 500 = IF DROP C700 U@ -3F9 AND 2 ASKED 3 LSHIFT OR C700 U! ELSE
  DUP 900 = IF DROP LINK ELSE
  DUP 102 = IF DROP 0 0 5 4 ASKED DUP F AND 2* SWAP 7 RSHIFT 1 AND + COMMAND DROP ELSE
  DUP 2221 = IF DROP 2 ASKED 1 AND OPEN ! ELSE
  DUP 2021 = IF DROP 41 STATUS ! 40 5 0 QUEUE ELSE
  DUP 21A1 = IF DROP SPEED 7 REPLY ELSE
  DUP 880 = IF DROP LINKED 1 REPLY ELSE
  DUP FFFC AND 80 = IF DROP SPEED 3 + 2 REPLY ELSE \ status: two zeros
  80 AND 6 ASKED OR IF REFUSE THEN                \ agree to the rest
  THEN THEN THEN THEN THEN THEN THEN THEN THEN ;

\ --- data ---
VARIABLE GOT   VARIABLE TAKEN      \ bytes received, and how many of them read
11B000 CONSTANT SAID               \ ring of 1000 bytes to send
VARIABLE SAID>   VARIABLE SENT>
: LEFT    ( endpoint -- n ) 10 * DMA + 8 + @ FFFFFF AND ;  \ not transferred
: FLOW    ( -- )
  LINKED @ 0= IF EXIT THEN
  2 ACTIVE? @ 0=  GOT @ TAKEN @ = AND IF HEAR THEN
  OPEN @ 3 ACTIVE? @ 0= AND IF
    SAID> @ SENT> @ - 1FF MIN ?DUP IF    \ never a full packet, that needs an end
      3 BUF OVER FOR SENT> @ FFF AND SAID + C@ OVER C! 1+ 1 SENT> +! NEXT DROP
      1 3 QUEUE
    THEN
  THEN ;

\ --- events ---
: RESTART \ the computer has reset the line
  0 LINKED ! 0 OPEN !  C700 U@ -3F9 AND C700 U!  2 CANCEL 3 CANCEL
  STAGE @ IF 0 CANCEL 1 CANCEL REFUSE THEN ;
: DONE    ( endpoint -- )
  0 OVER ACTIVE? !
  DUP 2 = IF DROP 200 2 LEFT - GOT ! 0 TAKEN ! 1 OPEN ! EXIT THEN
  DUP 1 > IF DROP EXIT THEN
  10 * DMA + 8 + @ 1C RSHIFT 2 = STAGE @ 2 = OR IF LISTEN ELSE  \ 2: a new setup waits
  STAGE @ 0= IF REQUEST THEN THEN ;
: HAPPEN  ( event -- )
  DUP 1 AND IF F00 AND 100 = IF RESTART THEN EXIT THEN
  DUP 1 RSHIFT 1F AND SWAP  DUP 6 RSHIFT F AND  ( endpoint event kind )
  DUP 1 = IF 2DROP DONE EXIT THEN
  3 = SWAP 3000 AND 2000 = AND SWAP 2 < AND STAGE @ 1 = AND IF
    2 STAGE !  0 STATUS @ 10 U/MOD SWAP QUEUE       \ it wants the status packet
  THEN ;
VARIABLE PLUGGED   VARIABLE POLLING   VARIABLE RING
: POLL
  PLUGGED @ POLLING @ 0= AND IF  1 POLLING !
    BEGIN RING @ DMA + 100 + DUP @ ?DUP WHILE      \ no event is 0
      0 ROT ! DSB  4 C40C U!  RING @ 4 + FF AND RING !  HAPPEN
    REPEAT DROP
    FLOW  0 POLLING !
  THEN ;

: UNPLUG  ( -- ) \ hardware USB detach + wipe rings/DMA (used by opt-in Sealed Mode USB-SEAL)
  0 DUP PLUGGED ! DUP LINKED ! OPEN !  0 GOT ! 0 TAKEN !
  C704 U@ 7FFFFFFF AND C704 U!  0 C720 U!  DSB
  ACTIVE 10 ERASE  SAID 1000 ERASE  DMA 1000 ERASE ;

: PLUG    ( -- ) \ show up on the computer
  0 DUP PLUGGED ! DUP RING ! DUP LINKED ! OPEN !  ACTIVE 10 ERASE  DMA 100 ERASE
  C704 U@ 7FFFFFFF AND DUP C704 U!  40000000 OR C704 U!  40000000 C704 USB + SETTLE
  32 MS
  C110 U@ -3801 AND 2000 OR C110 U!      \ be a device, not a host
  C200 U@ -141 AND C200 U!               \ do not let the analog part sleep
  DMA 100 + ORIGIN + C400 U!  0 C404 U!  100 C408 U!  C40C U@ C40C U!
  C700 U@ -400 AND C700 U!  7 C708 U!    \ high speed, address 0; events
  0 C720 U!  0 0 9 0 COMMAND DROP
  200 500 0 ENDPOINT  200 2000500 1 ENDPOINT  LISTEN
  1 PLUGGED !  C704 U@ 80000000 OR C704 U! ;

\ --- for console.fth ---
: ROOM    ( -- f ) SAID> @ SENT> @ - 1000 < ;
: SERIAL  ( c -- ) \ if nobody reads, keep the last 4 KB for whoever will
  ROOM 0= OPEN @ AND IF
    TICKS BEGIN POLL ROOM OVER TICKS SWAP - HZ U< 0= OR UNTIL DROP
  THEN
  ROOM 0= IF 0 OPEN ! 1 SENT> +! THEN
  SAID> @ FFF AND SAID + C!  1 SAID> +!
  SAID> @ FFF AND 0= OPEN @ AND IF PET! THEN ;     \ each 4 KB that the computer reads: progress, as a file of MB is
: DEVICE  ( -- event | 0 )
  BUTTON POLL  LINKED @ IF 1 STAY ! THEN
  TAKEN @ GOT @ < IF 2 BUF TAKEN @ + C@ 100 +  1 TAKEN +!
  ELSE TAPS @ ?DUP IF EXECUTE ELSE 0 THEN THEN ;
