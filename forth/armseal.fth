\ armseal.fth: ARM64 4 KiB L3 MMU W^X protection and SEAL for Forth OS (QEMU virt & Nexus 5X).
\ Splits 1 GiB L1 blocks (virt.fth) and 2 MiB L2 blocks (phone.fth) into 4 KiB L3 page tables:
\   - RO + RX (EL1 read-only + executable, UXN=1, nG=1): VM, core ROM, VECTORS, sealed code ranges
\   - RW + NX (EL1 read-write + PXN=1 + UXN=1, nG=1): stacks, sysvars, BAD/IRQ stack, EVENTS, VGA
\   - UNMAPPED (descriptor 0): data stack guard (0xE0000) and return stack guard (0xF1000)
\   - Disables REPLACE once ARM-SEAL runs; optional SEAL-TABLES marks L3/L2 tables themselves RO+NX.
\ After arm64.fth, phone.fth/virt.fth, console.fth, trap.fth.
HEX

\ PTE! ( lo hi va -- ) atomic 64-bit page table entry store
CODE PTE! 8B160282 28C102E1 AA018000 F9000040 B84046F6 ;
\ TTBR0@ ( -- phys ) read TTBR0_EL1 physical base (bits 31:12, ASID stripped)
CODE TTBR0@ B81FCEF6 D5382000 12144C16 ;
\ SEAL-TLBI ( -- ) full barrier + TLB invalidate + ISB
CODE SEAL-TLBI D5033F9F D508871F D5033F9F D5033FDF ;

\ Pool of 8 x 4 KiB aligned page tables (1 optional L2 + up to 7 L3 tables = 14 MiB of 4 KiB pages)
9000 BUFFER SEAL-RAW
: SEAL-ALIGN ( a -- a' ) FFF + -1000 AND ;
SEAL-RAW SEAL-ALIGN CONSTANT SEAL-POOL
SEAL-POOL 8000 + CONSTANT SEAL-LIMIT
VARIABLE SEAL-NEXT   SEAL-POOL SEAL-NEXT !
VARIABLE ARM-SEALED  0 ARM-SEALED !

: SEAL-ALLOC ( -- va )
  SEAL-NEXT @ DUP SEAL-LIMIT U< 0= IF DROP S" armseal pool full" ERROR THEN
  DUP 1000 ERASE  1000 SEAL-NEXT +! ;

\ Ensure L1 entry covering physical addr points to an L2 table (splits 1 GiB L1 block on QEMU virt)
VARIABLE SE-ENT   VARIABLE SE-BASE   VARIABLE SE-ATTR   VARIABLE SE-HI   VARIABLE SE-TBL
: SEAL-L2 ( phys -- l2-va )
  1E RSHIFT 3 AND 8 *  TTBR0@ PHYS +  DUP SE-ENT !
  DUP @ DUP 3 AND 3 = IF NIP -1000 AND PHYS EXIT THEN
  DUP 3 AND 1 = 0= IF S" unmapped L1" ERROR THEN
  DUP C0000000 AND SE-BASE !  FFF AND 800 OR SE-ATTR !
  4 + @ SE-HI !
  SEAL-ALLOC SE-TBL !
  200 0 BEGIN 2DUP > WHILE
    DUP >R  15 LSHIFT SE-BASE @ + SE-ATTR @ OR  SE-HI @  R@ 8 * SE-TBL @ +  PTE!  R>
  1+ REPEAT 2DROP
  SEAL-TLBI  SE-TBL @ ORIGIN + 3 OR  0  SE-ENT @  PTE!  SEAL-TLBI
  SE-TBL @ ;

\ Ensure L2 entry covering physical addr points to an L3 table (splits 2 MiB L2 block into 512 x 4 KiB)
: SEAL-L3 ( phys -- l3-va )
  DUP SEAL-L2  SWAP 15 RSHIFT 1FF AND 8 * +  DUP SE-ENT !
  DUP @ DUP 3 AND 3 = IF NIP -1000 AND PHYS EXIT THEN
  DUP 3 AND 1 = 0= IF S" unmapped L2" ERROR THEN
  DUP -200000 AND SE-BASE !  FFF AND 802 OR SE-ATTR !
  4 + @ SE-HI !
  SEAL-ALLOC SE-TBL !
  200 0 BEGIN 2DUP > WHILE
    DUP >R  C LSHIFT SE-BASE @ + SE-ATTR @ OR  SE-HI @  R@ 8 * SE-TBL @ +  PTE!  R>
  1+ REPEAT 2DROP
  SEAL-TLBI  SE-TBL @ ORIGIN + 3 OR  0  SE-ENT @  PTE!  SEAL-TLBI
  SE-TBL @ ;

\ Set 4 KiB L3 descriptor for Forth virtual offset va
VARIABLE PP-LO   VARIABLE PP-HI   VARIABLE PP-PA
: PAGE-PERM ( va lo-attr hi-attr -- )
  PP-HI ! PP-LO !  ORIGIN + -1000 AND DUP PP-PA !
  SEAL-L3  PP-PA @ C RSHIFT 1FF AND 8 * +
  PP-LO @ IF PP-PA @ PP-LO @ OR ELSE 0 THEN
  PP-HI @ ROT PTE!  SEAL-TLBI ;

: PAGE-ROX   ( va -- ) F87 400000 PAGE-PERM ;       \ EL1 RO + RX, UXN=1, nG=1
: PAGE-RWNX  ( va -- ) F07 600000 PAGE-PERM ;       \ EL1 RW + PXN=1 + UXN=1, nG=1
: PAGE-RONX  ( va -- ) F87 600000 PAGE-PERM ;       \ EL1 RO + PXN=1 + UXN=1, nG=1
: PAGE-UNMAP ( va -- ) 0   0      PAGE-PERM ;       \ unmapped guard page (faults on access)

: SEAL-RANGE ( va len -- )
  OVER + FFF + -1000 AND SWAP -1000 AND
  BEGIN 2DUP > WHILE DUP PAGE-ROX 1000 + REPEAT 2DROP ;

: SEAL-NX ( va len -- )
  OVER + FFF + -1000 AND SWAP -1000 AND
  BEGIN 2DUP > WHILE DUP PAGE-RWNX 1000 + REPEAT 2DROP ;

: SEALED-REPLACE ( new old -- ) S" sealed: REPLACE disabled" ERROR ;
: SEAL-NO-REPLACE ( -- )
  S" REPLACE" FIND ?DUP IF
    4 + @  DUP @ 5 = 0= IF DUP >R ['] SEALED-REPLACE SWAP R> EXECUTE ELSE DROP THEN
  THEN ;

: SEAL-NO-COREVIEW ( -- )
  S" CORE-VIEW" FIND ?DUP IF
    4 + @ EXECUTE DUP @ IF 0 SWAP !  0 0 1FFFF8 PTE!  SEAL-TLBI ELSE DROP THEN
  THEN ;

: ARM-SEAL ( -- )
  ARM-SEALED @ IF EXIT THEN
  SEAL-NO-REPLACE
  SEAL-NO-COREVIEW
  -1000 PAGE-ROX                                    \ VM (bootvm64) code: RO + RX
  0  BOOT-SRC @ BOOT-SRC# @ + -1000 AND  SEAL-RANGE \ core.fth + whole ROM pages: RO + RX
  10B000 PAGE-ROX                                   \ exception VECTORS: RO + RX
  E1000 F000 SEAL-NX                                \ data stack: RW + NX
  F2000 E000 SEAL-NX                                \ return stack: RW + NX
  108000 3000 SEAL-NX                               \ sysvars + BAD + IRQ stack: RW + NX
  110000 9000 SEAL-NX                               \ SEC + EVENTS + VGA: RW + NX
  E0000 PAGE-UNMAP                                  \ data stack guard page
  F1000 PAGE-UNMAP                                  \ return stack guard page
  -1 ARM-SEALED ! ;

\ Optional final lock: mark allocated L2/L3 page tables RO+NX so EL1 cannot weaken PTEs until reboot
VARIABLE ST-SELF
: SEAL-TABLES ( -- )
  SEAL-POOL BEGIN DUP SEAL-NEXT @ U< WHILE DUP ORIGIN + SEAL-L3 DROP 1000 + REPEAT DROP
  SEAL-POOL ORIGIN + SEAL-L3 ST-SELF !
  SEAL-POOL BEGIN DUP SEAL-NEXT @ U< WHILE
    DUP ST-SELF @ = 0= IF DUP PAGE-RONX THEN  1000 +
  REPEAT DROP
  ST-SELF @ PAGE-RONX ;
