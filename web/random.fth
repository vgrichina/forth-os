\ random.fth: random numbers from the Snapdragon's own generator, for crypto.fth. Load it after that, on the
\ phone only. Linux (msm_rng.c) uses it this way, and wlan.fth reads it for WPA2, which has worked; whether
\ its numbers are good nobody has looked at. RNG-ON ( -- ok? ) makes it RANDOM's source, RNG-OFF lets go.
\ It writes only to the vote for its clock and, if nobody has started it, to its own two registers.
\ For a first look type these one by one; stop if an answer is not as it says:
\   HEX RNG-CLOCK .      -1: its clock runs. If not, do NOT go on: reading it without a clock hangs the phone
\   RNG-CONFIG @ U.      bit 1 (2): it has been started already, most likely by the secure firmware
\   RNG-START            does nothing if it has
\   RNG-STATUS @ U.      bit 0 (1): there is a number
\   RAW . U.             -1 and a number; several times, each another one
\   RNG-SAMPLE           how often each of the 20 bits was 1 in 1000 (hex) numbers: all near 800
\   RNG-ON .             -1
HEX
F9BFF000 PHYS CONSTANT RNG              \ 0 a number, 4 bit 0: there is one
RNG 4 + CONSTANT RNG-STATUS   RNG 100 + CONSTANT RNG-LFSR   RNG 104 + CONSTANT RNG-CONFIG
: RNG-CLOCK ( -- ok? ) \ vote for it: bit 13 of the votes; bit 31 of its own register: still off
  GCC 1484 + DUP @ 2000 OR SWAP ! DSB
  64 FOR GCC D04 + @ 80000000 AND 0= IF R> DROP -1 EXIT THEN 1 MS NEXT 0 ;
: RNG-START ( -- ) \ only if it is not running
  RNG-CONFIG @ 2 AND IF EXIT THEN
  RNG-LFSR @ FFFF0000 AND DDDD OR RNG-LFSR ! DSB  RNG-CONFIG @ 2 OR RNG-CONFIG ! DSB ;
: RAW     ( -- n ok? ) \ waits 1/10 second at most; 0 is no number, as in Linux
  64 FOR RNG-STATUS @ 1 AND IF R> DROP RNG @ DUP 0= 0= EXIT THEN 1 MS NEXT 0 0 ;
VARIABLE RAW-LAST
: RAW-NEW ( -- n ok? ) RAW OVER RAW-LAST @ = 0= AND  OVER RAW-LAST ! ;
\ How good they are nobody outside knows, so each number is from the sum of 8 and of the sum before
CREATE RNG-POOL 40 ALLOT   RNG-POOL 40 WIPE
: MIXED   ( -- n ok? )
  8 FOR RAW-NEW 0= IF R> DROP 0 EXIT THEN  R@ 7 + 4 * RNG-POOL + ! NEXT
  RNG-POOL 40 RNG-POOL SHA256  RNG-POOL 20 + 20 WIPE  RNG-POOL @  0 RNG-POOL !  -1 ;
: RNG-OFF ( -- ) 0 'RANDOM ! ;          \ the clock stays voted for: Wi-Fi may want it
: RNG-ON  ( -- ok? )
  RNG-OFF  RNG-CLOCK 0= IF 0 EXIT THEN  RNG-START
  10 FOR RAW-NEW SWAP DROP 0= IF R> DROP 0 EXIT THEN NEXT              \ 16 new ones in a row
  ['] MIXED 'RANDOM !  -1 ;
CREATE ONES-OF 80 ALLOT
: RNG-SAMPLE ( -- )
  ONES-OF 80 WIPE  1000 FOR RAW DROP  20 FOR DUP R@ 1- RSHIFT 1 AND R@ 1- 4 * ONES-OF + +! NEXT DROP NEXT
  20 FOR R@ 1- 4 * ONES-OF + @ U. NEXT CR ;
