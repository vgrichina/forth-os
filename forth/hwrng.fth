\ hwrng.fth: Qualcomm MSM8992 Hardware PRNG/TRNG driver (0xF9BFF000) for Nexus 5X.
\ Clean-room per CRYPTO-HW.md & qcom-rng register map. Strictly read-only on flash.
HEX

F9BFF000 PHYS CONSTANT PRNG-BASE
FC400000 PHYS CONSTANT PRNG-GCC
: PRNG@ ( off -- n ) PRNG-BASE + @ ;
: PRNG! ( n off -- ) PRNG-BASE + ! ;

VARIABLE HW-RNG-OK   0 HW-RNG-OK !

\ Enable GCC_PRNG_AHB_CLK on MSM8992 (APCS vote 0x1484 bit 13, CBCR 0x1304 bit 31 CLK_OFF=0)
\ and enable PRNG LFSRs if not already enabled by aboot/TZ.
: HW-RAND-ON ( -- ok? )
  HW-RNG-OK @ IF -1 EXIT THEN
  PRNG-GCC 1484 + DUP @ 2000 OR SWAP !
  1000 FOR PRNG-GCC 1304 + @ 80000000 AND 0= IF R> DROP
    104 PRNG@ 2 AND 0= IF
      100 PRNG@ FFFF0000 AND DDDD OR 100 PRNG!
      104 PRNG@ 2 OR 104 PRNG!
    THEN
    -1 HW-RNG-OK !  -1 EXIT
  THEN NEXT 0 ;

: HW-RAND32-MMIO ( -- u32 ok? )
  HW-RNG-OK @ 0= IF HW-RAND-ON 0= IF 0 0 EXIT THEN THEN
  10000 FOR
    4 PRNG@ 1 AND IF R> DROP  0 PRNG@  -1 EXIT THEN
  NEXT 0 0 ;

VARIABLE 'HW-RAND32   ' HW-RAND32-MMIO 'HW-RAND32 !
: HW-RAND32 ( -- u32 ok? ) 'HW-RAND32 @ EXECUTE ;

VARIABLE HR-A   VARIABLE HR-U
: HW-RAND-BYTES ( a u -- ok? )
  HR-U ! HR-A !
  BEGIN HR-U @ WHILE
    HW-RAND32 0= IF DROP 0 EXIT THEN
    HR-U @ 4 MIN FOR
      DUP HR-A @ C!  8 RSHIFT  1 HR-A +!  -1 HR-U +!
    NEXT DROP
  REPEAT -1 ;
