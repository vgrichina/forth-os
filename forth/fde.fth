\ fde.fth: read-only Android 8.1 FDE (aes-cbc-essiv:sha256 + scrypt + Keymaster 1) for Forth OS.
\ After emmc.fth (or DRIVE + PARTITION), ext4.fth, web/crypto.fth, crypto64.fth, fdecryp.fth, qsee.fth.
\ Uses web/crypto.fth + crypto64.fth ARMv8 CE ESSIV. Strictly read-only on flash.
HEX

A00 BUFFER FDE-FTR                         \ struct crypt_mnt_ftr (5 sectors)
ESSIV-SIZE BUFFER FDE-ESSIV                \ AES-128-CBC-ESSIV:SHA256 schedule
20  BUFFER FDE-IK                          \ scrypt intermediate key (kek || iv)
200 BUFFER FDE-PAD                         \ padded RSA input (256B)
200 BUFFER FDE-SIG                         \ RSA signature from Keymaster TA (256B)
10  BUFFER FDE-DEK                         \ unwrapped 16-byte DEK (wiped after ESSIV-KEY)
10  BUFFER FDE-IV                          \ 16-byte KEK IV
200 BUFFER FDE-SEC                         \ single-sector decrypt scratch

VARIABLE FDE-WORK   0 FDE-WORK !           \ scrypt scratch (34 MiB; call FDE-MAP on Nexus 5X)
VARIABLE FDE-RAW    0 FDE-RAW !            \ saved underlying DRIVE xt
VARIABLE FDE-START  0 FDE-START !          \ userdata first sector
VARIABLE FDE-LEN    0 FDE-LEN !            \ userdata sector count
VARIABLE FDE-OPEN   0 FDE-OPEN !           \ -1 when unlocked
VARIABLE FDE-READY  0 FDE-READY !          \ -1 after QSEE + listeners + scratch initialized
VARIABLE FDE-SEALED 0 FDE-SEALED !         \ 0 = Dev Mode (USB REPL always on); -1 = Sealed Mode
VARIABLE FDE-TIMEOUT 0 FDE-TIMEOUT !       \ idle auto-lock seconds (0 = disabled in Dev Mode; 300s in Sealed)
VARIABLE FDE-LAST   0 FDE-LAST !           \ last activity tick
VARIABLE 'FDE-NOW   0 'FDE-NOW !           \ clock xt ( -- ticks ), auto-wired to TICKS
VARIABLE FDE-HZ     0 FDE-HZ !             \ ticks per second, auto-wired to HZ
VARIABLE 'FDE-WIFI? 0 'FDE-WIFI? !         \ optional Wi-Fi PCIe DMA active check ( -- active? )
VARIABLE KM-VER-API 0 KM-VER-API !         \ packed (api_maj<<8 | api_min)
VARIABLE KM-VER-TA  0 KM-VER-TA !          \ packed (ta_maj<<8 | ta_min)

\ --- struct crypt_mnt_ftr accessors (AOSP 8.1 system/vold/cryptfs.h) ---
: FTR-MAGIC  FDE-FTR @ ;
: FTR-MAJ    FDE-FTR 4 + W@ ;
: FTR-MIN    FDE-FTR 6 + W@ ;
: FTR-SIZE   FDE-FTR 8 + @ ;
: FTR-FLAGS  FDE-FTR C + @ ;
: FTR-KEYSZ  FDE-FTR 10 + @ ;
: FTR-FSSZ   FDE-FTR 18 + @ ;
: FTR-FAILS  FDE-FTR 20 + @ ;
: FTR-CIPHER FDE-FTR 24 + ;
: FTR-MKEY   FDE-FTR 68 + ;
: FTR-SALT   FDE-FTR 98 + ;
: FTR-KDF    FDE-FTR BC + C@ ;
: FTR-NF     FDE-FTR BD + C@ ;
: FTR-RF     FDE-FTR BE + C@ ;
: FTR-PF     FDE-FTR BF + C@ ;
: FTR-BLOB   FDE-FTR E8 + ;
: FTR-BLOB#  FDE-FTR 8E8 + @ ;

\ STACK-WIPE ( -- ) scrub unused data stack [E2000..SP) and return stack [F2000..RP), clear x0..x15
CODE STACK-WIPE
  91438A80 9143C281 EB0002FF 540000E3 EB0102FF 540000A8 EB17001F 54000062 B800441F 17FFFFFD
  9143CA80 91440281 EB00031F 540000E3 EB01031F 540000A8 EB18001F 54000062 B800441F 17FFFFFD
  D2800000 D2800001 D2800002 D2800003 D2800004 D2800005 D2800006 D2800007
  D2800008 D2800009 D280000A D280000B D280000C D280000D D280000E D280000F ;

VARIABLE FU-PIN   VARIABLE FU-PIN#
: FDE-WIPE-TMP ( -- )
  0 FU-PIN !  0 FU-PIN# !
  FDE-IK 20 WIPE  FDE-PAD 200 WIPE  FDE-SIG 200 WIPE
  FDE-DEK 10 WIPE  FDE-IV 10 WIPE  FDE-SEC 200 WIPE  V-WIPE  STACK-WIPE ;

: FDE-LOCK ( -- )
  FDE-OPEN @ IF FDE-RAW @ ?DUP IF DRIVE ! THEN THEN
  0 FDE-OPEN !  0 FDE-START !  0 FDE-LEN !
  FDE-ESSIV ESSIV-SIZE WIPE  FDE-WIPE-TMP  FDE-FTR A00 WIPE ;

\ Map 34 MiB cached RAM (38000000..3A1FFFFF, clear of ramdisk & SPEECH) with nG bit (F05) for scrypt work
VARIABLE FDE-MAPPED   0 FDE-MAPPED !
CODE FDE-TLBI D5033F9F D508871F D5033F9F D5033FDF ;
: FDE-MAP ( -- )
  ORIGIN -200000 AND 38000000 + DUP >R
  11 FOR F05 OVER OR OVER 15 RSHIFT 1FF AND 8 * 1FF000 + ! 200000 + NEXT DROP
  FDE-TLBI  R> PHYS FDE-WORK !  -1 FDE-MAPPED ! ;
: FDE-UNMAP ( -- )
  FDE-MAPPED @ 0= IF EXIT THEN
  ORIGIN -200000 AND 38000000 +
  11 FOR 0 OVER 15 RSHIFT 1FF AND 8 * 1FF000 + ! 200000 + NEXT DROP
  FDE-TLBI  0 FDE-WORK !  0 FDE-MAPPED ! ;

: FDE-RAW-READ ( sector a u -- )
  FDE-OPEN @ IF FDE-RAW @ EXECUTE ELSE DRIVE-READ THEN ;

: FDE-CIPHER? ( -- f )
  FTR-CIPHER S" aes-cbc-essiv:sha256" DROP 14 EQUAL?  FTR-CIPHER 14 + C@ 0= AND ;

: FDE-READ-FTR ( -- ok? )
  FDE-FTR A00 WIPE
  S" metadata" PARTITION 5 U< IF DROP 0 EXIT THEN
  FDE-FTR A00 FDE-RAW-READ
  FTR-MAGIC D0B5B1C4 =  FTR-MAJ 1 = AND  FTR-KEYSZ 10 = AND
  FTR-FLAGS 1 AND 0= AND  FTR-BLOB# 801 U< AND  FDE-CIPHER? AND ;

: .CSTR ( a max -- )
  BEGIN DUP IF OVER C@ ELSE 0 THEN WHILE OVER C@ EMIT 1- SWAP 1+ SWAP REPEAT 2DROP ;

\ Print ONLY non-secret metadata fields (safe over USB serial)
: FDE-META ( -- )
  FDE-READ-FTR 0= IF ." no valid FDE footer (magic=" FTR-MAGIC U. ." )" CR FDE-FTR A00 WIPE EXIT THEN
  ." FDE v" FTR-MAJ . ." ." FTR-MIN .
  ." size=" FTR-SIZE U. ." flags=" FTR-FLAGS U. ." key=" FTR-KEYSZ U. CR
  ." fs_sectors=" FTR-FSSZ U. ." fails=" FTR-FAILS U.
  ." cipher=" FTR-CIPHER 40 .CSTR CR
  ." kdf=" FTR-KDF U. ." N=1<<" FTR-NF U. ." r=1<<" FTR-RF U. ." p=1<<" FTR-PF U.
  ." km_blob=" FTR-BLOB# U. CR
  FDE-FTR A00 WIPE ;

: FDE-NOW ( -- t ) 'FDE-NOW @ ?DUP IF EXECUTE ELSE 0 THEN ;
: FDE-TOUCH ( -- ) FDE-NOW FDE-LAST ! ;
: FDE-EXPIRED? ( -- f )
  FDE-OPEN @ 0=  FDE-TIMEOUT @ 0= OR  'FDE-NOW @ 0= OR  FDE-HZ @ 0= OR IF 0 EXIT THEN
  FDE-NOW FDE-LAST @ -  FDE-HZ @ /  FDE-TIMEOUT @ U< 0= ;
: FDE-TICK ( -- ) FDE-EXPIRED? IF FDE-LOCK THEN ;

: FDE-WIFI-ON? ( -- f )
  'FDE-WIFI? @ ?DUP IF EXECUTE EXIT THEN
  S" DISK" FIND ?DUP IF 4 + @ EXECUTE 40 + @ 0= 0= EXIT THEN 0 ;

: USB-SEAL-NOOP ( ev -- 0 ) DROP 0 ;
: USB-SEAL ( -- )
  S" UNPLUG" FIND ?DUP IF 4 + @ EXECUTE THEN
  S" CONSOLE" FIND ?DUP IF 4 + @ EXECUTE 0 SWAP ! THEN
  S" TO-FORTH" FIND  S" REPLACE" FIND  OVER AND IF
    4 + @ >R  4 + @  ['] USB-SEAL-NOOP SWAP R> EXECUTE
  ELSE 2DROP THEN ;

\ Opt-in Sealed Mode (Dev Mode keeps USB REPL always on by default)
: FDE-SEAL ( -- )
  -1 FDE-SEALED !  FDE-TIMEOUT @ 0= IF 12C FDE-TIMEOUT ! THEN  USB-SEAL
  S" ARM-SEAL" FIND ?DUP IF 4 + @ EXECUTE THEN ;

: FDE-BYE ( -- )
  FDE-LOCK
  S" QSEE-LISTEN-OFF" FIND ?DUP IF 4 + @ EXECUTE THEN
  FDE-UNMAP
  FDE-SEALED @ IF S" FB" FIND ?DUP IF 4 + @ EXECUTE @ 5F0000 ERASE THEN THEN
  BYE ;

\ --- Read-only AES-128-CBC-ESSIV:SHA256 block adapter for DRIVE ---
VARIABLE FD-SEC   VARIABLE FD-DST   VARIABLE FD-LEFT
: FDE-DRIVE-DO ( -- )
  FD-SEC @ FDE-START @ U<  FD-SEC @ FDE-START @ FDE-LEN @ + U< 0= OR IF
    FD-SEC @ FD-DST @ FD-LEFT @ FDE-RAW @ EXECUTE EXIT THEN
  FDE-TICK
  FDE-OPEN @ 0= IF S" volume locked" ERROR THEN
  FDE-TOUCH
  FD-LEFT @ 10000000 U< 0= IF S" bad length" ERROR THEN
  FD-SEC @ FDE-START @ -  FD-LEFT @ 1FF + 9 RSHIFT +  FDE-LEN @ SWAP U< IF
    S" beyond userdata" ERROR THEN
  FD-LEFT @ -200 AND ?DUP IF                          \ whole 512B sectors directly into dst
    >R  FD-SEC @ FD-DST @ R@ FDE-RAW @ EXECUTE
    R@ 9 RSHIFT 0 BEGIN 2DUP > WHILE
      DUP >R  FDE-ESSIV  FD-SEC @ FDE-START @ - R@ +  0  R> 9 LSHIFT FD-DST @ +  ESSIV-DECRYPT
    1+ REPEAT 2DROP
    R@ 9 RSHIFT FD-SEC +!  R@ FD-DST +!  R> NEGATE FD-LEFT +!
  THEN
  FD-LEFT @ ?DUP IF                                   \ trailing partial sector via bounce buffer
    >R  FD-SEC @ FDE-SEC 200 FDE-RAW @ EXECUTE
    FDE-ESSIV  FD-SEC @ FDE-START @ -  0  FDE-SEC  ESSIV-DECRYPT
    FDE-SEC FD-DST @ R> BYTES  FDE-SEC 200 WIPE
  THEN ;
: FDE-DRIVE ( sector a u -- )
  FD-LEFT ! FD-DST ! FD-SEC !
  1 HOLD +!
  ['] FDE-DRIVE-DO CATCH ?DUP IF FDE-SEC 200 WIPE V-WIPE RELEASE THROW THEN
  RELEASE ;

\ --- Key derivation & DEK unwrap ---
VARIABLE FU-N   VARIABLE FU-R   VARIABLE FU-P
: FDE-SMP-OFF ( -- ) S" STOP-CORES" FIND ?DUP IF 4 + @ EXECUTE THEN ;
: FDE-PARAMS? ( -- ok? )
  FTR-NF 11 U<  FTR-RF 5 U< AND  FTR-PF 5 U< AND  FDE-WORK @ 0= 0= AND
  DUP IF  1 FTR-NF LSHIFT FU-N !  1 FTR-RF LSHIFT FU-R !  1 FTR-PF LSHIFT FU-P ! THEN ;

: FDE-SIGN-STEP ( pad-len -- ok? )
  >R  FTR-BLOB FTR-BLOB#  FDE-PAD R>  FDE-SIG KM-SIGN
  DUP 1 201 WITHIN 0= IF DROP 0 EXIT THEN
  FDE-SIG SWAP FTR-SALT 10 FU-N @ FU-R @ FU-P @ FDE-IK 20 FDE-WORK @ SCRYPT -1 ;

\ Requires hardware-bound Keymaster KDF (3..5); rejects unassisted software KDF by default
: FDE-KDF ( pin u -- ok? )
  FDE-PARAMS? 0= IF 2DROP 0 EXIT THEN
  FDE-SMP-OFF
  FTR-SALT 10 FU-N @ FU-R @ FU-P @ FDE-IK 20 FDE-WORK @ SCRYPT
  FTR-KDF  FDE-PAD 200 WIPE
  DUP 3 = IF DROP  FDE-IK FDE-PAD 20 BYTES  20 FDE-SIGN-STEP EXIT THEN
  DUP 4 = IF DROP  FDE-IK FDE-PAD 20 BYTES  100 FDE-SIGN-STEP EXIT THEN
  DUP 5 = IF DROP  FDE-IK FDE-PAD 1+ 20 BYTES  100 FDE-SIGN-STEP EXIT THEN
  DROP 0 ;

: FDE-DEC-SEC ( rel-sec -- )
  DUP FDE-START @ + FDE-SEC 200 FDE-RAW @ EXECUTE
  FDE-ESSIV SWAP 0 FDE-SEC ESSIV-DECRYPT ;

\ Verify DEK against ext4 superblock AND root inode 2 (S_IFDIR = 0x4xxx)
VARIABLE FE-PB   VARIABLE FE-ISZ
: FDE-VERIFY-EXT4 ( -- ok? )
  2 FDE-DEC-SEC
  FDE-SEC 38 + W@ EF53 =  FDE-SEC 18 + @ 3 U< AND  FDE-SEC @ 0= 0= AND
  FDE-SEC 58 + W@ DUP FE-ISZ !  80 401 WITHIN AND
  0= IF FDE-SEC 200 WIPE 0 EXIT THEN
  2 FDE-SEC 18 + @ LSHIFT FE-PB !
  FDE-SEC 14 + @ 1+ FE-PB @ *                         ( bg-sec )
  DUP FDE-LEN @ U< 0= IF DROP FDE-SEC 200 WIPE 0 EXIT THEN
  FDE-DEC-SEC
  FDE-SEC 8 + @                                       ( bg-inode-table-lo )
  DUP 0= IF DROP FDE-SEC 200 WIPE 0 EXIT THEN
  FE-PB @ *  FE-ISZ @ 9 RSHIFT +                      ( ino2-sec )
  DUP FDE-LEN @ U< 0= IF DROP FDE-SEC 200 WIPE 0 EXIT THEN
  FDE-DEC-SEC
  FDE-SEC FE-ISZ @ 1FF AND + W@ C RSHIFT 4 =          ( S_IFDIR? )
  FDE-SEC 200 WIPE ;

: FDE-TRY ( -- ok? )
  FU-PIN @ FU-PIN# @ FDE-KDF 0= IF 0 EXIT THEN
  FTR-MKEY FDE-DEK 10 BYTES
  FDE-IK 10 + FDE-IV 10 BYTES
  FDE-IK FDE-IV FDE-DEK 1 FDE-CBC-UNWRAP
  FDE-DEK FDE-ESSIV ESSIV-KEY
  FDE-WIPE-TMP
  FDE-VERIFY-EXT4 ;

\ One-shot idempotent bring-up: QSEE buffer, Keymaster TA, read-only listeners, watchdog hook, scrypt RAM
: FDE-INIT ( -- ok? )
  FDE-READY @ IF -1 EXIT THEN
  QSEE-BASE @ 17000000 PHYS = IF QSEE-MAP THEN
  KM-APP @ 0= IF KM-OPEN 0= IF 0 EXIT THEN THEN
  KM-VERSION  >R >R >R >R IF R> R> R> R> 2DROP 2DROP 0 EXIT THEN
  R> 8 LSHIFT R> OR KM-VER-API !  R> 8 LSHIFT R> OR KM-VER-TA !
  KM-SET-VER IF 0 EXIT THEN
  'QSEE-LST-ON @ ?DUP IF EXECUTE 0= IF 0 EXIT THEN THEN
  'FDE-PET @ 0= IF S" PET" FIND ?DUP IF 4 + @ 'FDE-PET ! THEN THEN
  'FDE-NOW @ 0= IF S" TICKS" FIND ?DUP IF 4 + @ 'FDE-NOW ! THEN THEN
  FDE-HZ @ 0= IF S" HZ" FIND ?DUP IF 4 + @ EXECUTE FDE-HZ ! THEN THEN
  FDE-WORK @ 0= IF FDE-MAP THEN
  -1 FDE-READY !  -1 ;

: FDE-STATUS ( -- )
  FDE-TICK
  ." FDE ready=" FDE-READY @ . ." open=" FDE-OPEN @ .
  ." cpu=" CPU-HAS U. ." km_app=" KM-APP @ U.
  ." api=" KM-VER-API @ 8 RSHIFT U. ." ." KM-VER-API @ FF AND U.
  ." ta=" KM-VER-TA @ 8 RSHIFT U. ." ." KM-VER-TA @ FF AND U. CR
  ." userdata=" FDE-START @ U. ." +" FDE-LEN @ U.
  ."  qsee_buf=" QSEE-BASE @ QSEE-PHYS U.
  ."  timeout=" FDE-TIMEOUT @ U.
  ."  mode=" FDE-SEALED @ IF ." sealed" ELSE ." dev-usb-repl" THEN CR ;

: FDE-UNLOCK ( pin u -- ok? )
  FDE-LOCK
  FDE-WIFI-ON? IF
    FDE-SEALED @ IF 2DROP 0 EXIT THEN
    ." Warning: Wi-Fi PCIe DMA active without SMMU" CR
  THEN
  FDE-READY @ 0= IF FDE-INIT 0= IF 2DROP 0 EXIT THEN THEN
  DRIVE @ FDE-RAW !
  FDE-READ-FTR 0= IF 2DROP FDE-LOCK 0 EXIT THEN
  S" userdata" PARTITION DUP 4 U< IF 2DROP 2DROP FDE-LOCK 0 EXIT THEN
  FDE-LEN ! FDE-START !
  FU-PIN# ! FU-PIN !
  FDE-SMP-OFF
  1 HOLD +!
  ['] FDE-TRY CATCH ?DUP IF DROP FDE-LOCK RELEASE 0 EXIT THEN
  FDE-FTR A00 WIPE  0 FU-PIN ! 0 FU-PIN# !
  LATE @ 0= AND IF -1 FDE-OPEN !  FDE-TOUCH  ['] FDE-DRIVE DRIVE !  RELEASE  -1
  ELSE FDE-LOCK RELEASE 0 THEN ;
