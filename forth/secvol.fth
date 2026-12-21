\ secvol.fth: Track B authenticated anti-rollback encrypted volume (AES-128-GCM +
\ SHA-256 Merkle root + RPMB monotonic counter/root + Keymaster/Gatekeeper binding).
\ After web/crypto.fth, web/crypto64.fth, fdecryp.fth, qsee.fth, hwrng.fth.
\ Storage-safe: reads/writes ONLY through explicit pluggable hooks (defaulting to rejected).
HEX

260 BUFFER SV-SCHED                \ ARMv8 CE AES-128-GCM key schedule
20  BUFFER SV-ROOT                 \ current trusted 32-byte Merkle root
20  BUFFER SV-CALC                 \ recomputed Merkle root scratch
10  BUFFER SV-AAD                  \ AAD = magic(4) || vol_id(4) || blk_idx(4) || blk_gen(4)
20  BUFFER SV-RPMB-R               \ RPMB root scratch
1030 BUFFER SV-SLOT                \ 16B header (gen + 12B nonce) + 4096B data + 16B GCM tag
400  BUFFER SV-LEAF                \ per-block 32B digest leaf scratch (up to 32 blocks per chunk)

VARIABLE SV-OPEN    0 SV-OPEN !
VARIABLE SV-VOLID   0 SV-VOLID !
VARIABLE SV-NBLKS   0 SV-NBLKS !   \ max blocks in volume (each block = 4096B plaintext, 9 sectors on disk)
VARIABLE SV-GEN     0 SV-GEN !     \ monotonic volume generation counter

: SV-DENY ( -- 0 ) 0 ;
VARIABLE 'SV-READ     0 'SV-READ !       \ ( slot-idx buf len -- ok? )
VARIABLE 'SV-WRITE    0 'SV-WRITE !      \ ( slot-idx buf len -- ok? )
VARIABLE 'SV-RPMB-GET 0 'SV-RPMB-GET !   \ ( root-out -- gen ok? )
VARIABLE 'SV-RPMB-PUT 0 'SV-RPMB-PUT !   \ ( root gen -- ok? )

: SV-WIPE ( -- )
  SV-SCHED 260 WIPE  SV-ROOT 20 WIPE  SV-CALC 20 WIPE
  SV-AAD 10 WIPE  SV-RPMB-R 20 WIPE  SV-SLOT 1030 WIPE64
  SV-LEAF 400 WIPE  V-WIPE ;

: SV-LOCK ( -- ) 0 SV-OPEN !  0 SV-GEN !  SV-WIPE ;

: SV-MK-AAD ( blk-idx blk-gen -- )
  00315653 SV-AAD !                \ "SV1\0"
  SV-VOLID @ SV-AAD 4 + !
  SWAP SV-AAD 8 + !
  SV-AAD C + ! ;

\ Compute SHA-256 Merkle root across all N blocks: H( "SV1R" || vol_id || gen || tag_summary[0..N-1] )
\ where each block's 32B leaf = header[0..15] || gcm_tag[0..15] (binds gen, nonce, and GCM tag).
20 BUFFER SV-HDR-TMP
: SV-COMPUTE-ROOT ( gen out -- ok? )
  >R >R
  'SV-READ @ 0= IF R> R> 2DROP 0 EXIT THEN
  52315653 SV-HDR-TMP !            \ "SV1R"
  SV-VOLID @ SV-HDR-TMP 4 + !
  R> SV-HDR-TMP 8 + !
  SV-NBLKS @ SV-HDR-TMP C + !
  100 HASH[  SV-HDR-TMP 10 HASH
  SV-NBLKS @ 0 BEGIN 2DUP > WHILE
    DUP SV-SLOT 1020 'SV-READ @ EXECUTE 0= IF 2DROP R> DROP 0 EXIT THEN
    SV-SLOT 10 HASH                \ blk_gen (4B) + nonce (12B)
    SV-SLOT 1010 + 10 HASH         \ 16B GCM auth tag
  1+ REPEAT 2DROP
  R> ]HASH  -1 ;

\ Format a new authenticated volume (all-zero 4 KiB blocks encrypted with fresh TRNG nonces)
\ and pin generation 1 + Merkle root into the RPMB anti-rollback hook.
: SV-FORMAT ( key vol-id nblks -- ok? )
  SV-LOCK
  'SV-WRITE @ 0=  'SV-READ @ 0= OR  'SV-RPMB-PUT @ 0= OR IF 2DROP DROP 0 EXIT THEN
  DUP 1 1001 WITHIN 0= IF 2DROP DROP 0 EXIT THEN
  SV-NBLKS !  SV-VOLID !
  SV-SCHED GCM-KEY  1 SV-GEN !
  SV-NBLKS @ 0 BEGIN 2DUP > WHILE
    SV-SLOT 1020 WIPE64
    1 SV-SLOT !                                       \ blk_gen = 1
    SV-SLOT 4 + C HW-RAND-BYTES 0= IF 2DROP SV-LOCK 0 EXIT THEN
    DUP 1 SV-MK-AAD
    SV-SCHED  SV-SLOT 4 +  SV-AAD 10  SV-SLOT 10 + 1000  GCM-SEAL
    DUP SV-SLOT 1020 'SV-WRITE @ EXECUTE 0= IF 2DROP SV-LOCK 0 EXIT THEN
  1+ REPEAT 2DROP
  1 SV-ROOT SV-COMPUTE-ROOT 0= IF SV-LOCK 0 EXIT THEN
  SV-ROOT 1 'SV-RPMB-PUT @ EXECUTE 0= IF SV-LOCK 0 EXIT THEN
  SV-SLOT 1020 WIPE64  V-WIPE  -1 SV-OPEN !  -1 ;

\ Mount existing volume: verifies disk Merkle root + generation strictly match RPMB state!
: SV-MOUNT ( key vol-id nblks -- ok? )
  SV-LOCK
  'SV-READ @ 0=  'SV-RPMB-GET @ 0= OR IF 2DROP DROP 0 EXIT THEN
  DUP 1 1001 WITHIN 0= IF 2DROP DROP 0 EXIT THEN
  SV-NBLKS !  SV-VOLID !
  SV-SCHED GCM-KEY
  SV-RPMB-R 'SV-RPMB-GET @ EXECUTE 0= IF DROP SV-LOCK 0 EXIT THEN
  DUP 1 < IF DROP SV-LOCK 0 EXIT THEN
  DUP SV-GEN !
  SV-CALC SV-COMPUTE-ROOT 0= IF SV-LOCK 0 EXIT THEN
  SV-CALC SV-RPMB-R 20 EQUAL? 0= IF SV-LOCK 0 EXIT THEN
  SV-RPMB-R SV-ROOT 20 BYTES
  SV-SLOT 1020 WIPE64  V-WIPE  -1 SV-OPEN !  -1 ;

\ Read & authenticate one 4 KiB block (verifies GCM tag + AAD + blk_gen <= SV-GEN)
: SV-READ-BLK ( blk-idx dst -- ok? )
  SV-OPEN @ 0= IF 2DROP 0 EXIT THEN
  OVER SV-NBLKS @ U< 0= IF 2DROP 0 EXIT THEN
  OVER SV-SLOT 1020 'SV-READ @ EXECUTE 0= IF 2DROP 0 EXIT THEN
  SV-SLOT @  DUP 1 SV-GEN @ 1+ WITHIN 0= IF DROP 2DROP SV-SLOT 1020 WIPE64 0 EXIT THEN
  >R OVER R> SV-MK-AAD
  SV-SCHED  SV-SLOT 4 +  SV-AAD 10  SV-SLOT 10 + 1000  GCM-OPEN
  0= IF 2DROP SV-SLOT 1020 WIPE64 V-WIPE 0 EXIT THEN
  NIP  SV-SLOT 10 + SWAP 1000 BYTES
  SV-SLOT 1020 WIPE64  V-WIPE  -1 ;

\ Write & authenticate one 4 KiB block, advance monotonic gen, and update RPMB Merkle root
: SV-WRITE-BLK ( blk-idx src -- ok? )
  SV-OPEN @ 0=  'SV-WRITE @ 0= OR  'SV-RPMB-PUT @ 0= OR IF 2DROP 0 EXIT THEN
  OVER SV-NBLKS @ U< 0= IF 2DROP 0 EXIT THEN
  SV-GEN @ 1+ >R                                      \ R: new-gen
  R@ SV-SLOT !
  SV-SLOT 4 + C HW-RAND-BYTES 0= IF R> DROP 2DROP 0 EXIT THEN
  SV-SLOT 10 + 1000 BYTES                             ( blk-idx )
  DUP R@ SV-MK-AAD
  SV-SCHED  SV-SLOT 4 +  SV-AAD 10  SV-SLOT 10 + 1000  GCM-SEAL
  SV-SLOT 1020 'SV-WRITE @ EXECUTE 0= IF R> DROP SV-SLOT 1020 WIPE64 V-WIPE 0 EXIT THEN
  R@ SV-CALC SV-COMPUTE-ROOT 0= IF R> DROP SV-SLOT 1020 WIPE64 V-WIPE 0 EXIT THEN
  SV-CALC R@ 'SV-RPMB-PUT @ EXECUTE 0= IF R> DROP SV-SLOT 1020 WIPE64 V-WIPE 0 EXIT THEN
  R> SV-GEN !  SV-CALC SV-ROOT 20 BYTES
  SV-SLOT 1020 WIPE64  V-WIPE  -1 ;

\ Gatekeeper 1.0 + Keymaster 1.0 authenticated volume mount:
\ Verifies PIN via GK-VERIFY (hardware throttle + 69B hw_auth_token_t), derives KEK via
\ KM-SIGN + SHA-256, and mounts the anti-rollback AEAD volume.
50 BUFFER SV-TOK
20 BUFFER SV-KEY
200 BUFFER SV-SIG
VARIABLE SV-U  VARIABLE SV-HA  VARIABLE SV-HU  VARIABLE SV-BA  VARIABLE SV-BU
VARIABLE SV-PA VARIABLE SV-PU  VARIABLE SV-ID  VARIABLE SV-NB
: SV-DERIVE-GK ( uid gk-h hu km-blob bu pin pu -- st )
  SV-PU ! SV-PA ! SV-BU ! SV-BA ! SV-HU ! SV-HA ! SV-U !
  SV-U @ 0 0 SV-HA @ SV-HU @ SV-PA @ SV-PU @ SV-TOK GK-VERIFY
  SWAP ?DUP IF NIP SV-TOK 50 WIPE EXIT THEN        \ throttle (>0) or mismatch (<0)
  45 = 0= IF SV-TOK 50 WIPE -1 EXIT THEN           \ must be 69-byte hw_auth_token_t
  100 HASH[  SV-PA @ SV-PU @ HASH  SV-TOK 45 HASH  SV-KEY ]HASH
  SV-BA @ SV-BU @ SV-KEY 20 SV-SIG KM-SIGN
  DUP 1 201 WITHIN 0= IF DROP SV-TOK 50 WIPE SV-KEY 20 WIPE SV-SIG 200 WIPE -2 EXIT THEN
  SV-SIG SWAP SV-KEY SHA256
  SV-TOK 50 WIPE  SV-SIG 200 WIPE  0 ;

\ Format authenticated volume using Gatekeeper 1.0 + Keymaster 1.0 hardware key
: SV-FORMAT-GK ( uid gk-h hu km-blob bu pin pu vol-id nblks -- st )
  SV-NB ! SV-ID !  SV-DERIVE-GK ?DUP IF EXIT THEN
  SV-KEY SV-ID @ SV-NB @ SV-FORMAT  SV-KEY 20 WIPE  V-WIPE
  IF 0 ELSE -3 THEN ;

\ Mount authenticated volume using Gatekeeper 1.0 + Keymaster 1.0 + RPMB anti-rollback check
\ Returns st: 0=unlocked, >0=Gatekeeper throttle ms, <0=error/tamper/rollback
: SV-UNLOCK-GK ( uid gk-h hu km-blob bu pin pu vol-id nblks -- st )
  SV-NB ! SV-ID !  SV-DERIVE-GK ?DUP IF EXIT THEN
  SV-KEY SV-ID @ SV-NB @ SV-MOUNT  SV-KEY 20 WIPE  V-WIPE
  IF 0 ELSE -3 THEN ;
