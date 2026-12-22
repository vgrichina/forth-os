\ qsee.fth: Qualcomm QSEECom SMC transport and Keymaster 1 QTI TA client for Nexus 5X (MSM8992).
\ After arm64.fth, web/crypto.fth, and fdecryp.fth. Read-only: never unloads Keymaster TA.
HEX

\ QSEE-SMC ( a b c d kinds fn res -- err )
\ ARMv8 32-bit yielding SMC; retries while x0=1 (TZ_INTERRUPTED), saves x0..x3 to res.
CODE QSEE-SMC
  A9BF7BF3 8B160293 294006E0 294112E5 29420AE3 910062F7 D2800006 D5033F9F D4000003 F100041F 54FFFFC0 D5033F9F
  29000660 29010E62 2A0003F6 A8C17BF3 ;

VARIABLE 'QSEE-SMC   ' QSEE-SMC 'QSEE-SMC !
\ Physical uncached 48 KiB buffer OUTSIDE GPU SMMU window (0x03400000..0x03BFFFFF),
\ Camera (0x14000000, 0x16000000..0x16FFFFFF) and ADSP (0x15000000). Call QSEE-MAP on Nexus 5X.
VARIABLE QSEE-BASE   17000000 PHYS QSEE-BASE !
A000 CONSTANT QSEE-MAX                             \ 40 KiB Keymaster/Gatekeeper shared cmd/rsp buffer
CREATE QSEE-RES 10 ALLOT                           \ x0 x1 x2 x3 from last SMC

CODE QSEE-TLBI D5033F9F D508871F D5033F9F D5033FDF ;
: QSEE-MAP  ( -- )
  17000000  F09 OVER OR  OVER 15 RSHIFT 1FF AND 8 * 1FF000 + !
  QSEE-TLBI  PHYS QSEE-BASE ! ;

: QSEE-BUF  ( -- a ) QSEE-BASE @ ;
: QSEE-EXT  ( -- a ) QSEE-BASE @ A000 + ;
: QSEE-NAM  ( -- a ) QSEE-BASE @ A040 + ;
: QSEE-PHYS ( a -- phys ) ORIGIN + ;
: QSEE-R0   ( -- n ) QSEE-RES @ ;
: QSEE-R1   ( -- n ) QSEE-RES 4 + @ ;
: QSEE-R2   ( -- n ) QSEE-RES 8 + @ ;
: QSEE-R3   ( -- n ) QSEE-RES C + @ ;

: QSEE-CALL ( a b c d kinds fn -- err ) QSEE-RES 'QSEE-SMC @ EXECUTE ;
: .QSEE     ( -- ) ." smc=" QSEE-R0 U. ." r1=" QSEE-R1 U. ." r2=" QSEE-R2 U. ." r3=" QSEE-R3 U. CR ;

\ TZ_OS_APP_LOOKUP_ID (0x32000103): arginfo 0x22 = 2 args (BUF_RW, VAL)
\ Live MSM8992 TZ returns r0=0, r1=0 (QSEOS_RESULT_SUCCESS), r2=0xEE01 (APP_ID), r3=app_id.
: QSEE-LOOKUP ( a u -- app-id | 0 )
  20 MIN >R  QSEE-NAM 40 WIPE  QSEE-NAM R@ BYTES
  QSEE-NAM QSEE-PHYS  R>  0 0  22  32000103 QSEE-CALL
  0=  QSEE-R1 0= AND  QSEE-R2 EE01 = AND  QSEE-R3 0 > AND IF QSEE-R3 ELSE 0 THEN ;

\ TZ_OS_REGISTER_LISTENER_ID (0x32000201), DEREGISTER (0x32000202), RESPONSE_HANDLER (0x32000203)
VARIABLE 'QSEE-LST      0 'QSEE-LST !              \ optional listener handler ( id -- status )
VARIABLE 'QSEE-LST-ON   0 'QSEE-LST-ON !           \ optional init hook ( -- ok? ) installed by rpmbro.fth
: QSEE-REG   ( id phys len -- ok? ) 0  83 32000201 QSEE-CALL 0=  QSEE-R1 0= AND ;
: QSEE-UNREG ( id -- ok? )          0 0 0  1 32000202 QSEE-CALL 0=  QSEE-R1 0= AND ;
: QSEE-CONT  ( id st -- err )       0 0  2 32000203 QSEE-CALL ;

\ TZ_APP_QSAPP_SEND_DATA_ID (0x30000101): arginfo 0x885 = 5 args (VAL, BUF_RW, VAL, BUF_RW, VAL)
: QSEE-SEND ( app-id req-len -- ok? )
  DUP QSEE-MAX U< 0= IF 2DROP 0 EXIT THEN
  DUP QSEE-BUF + QSEE-PHYS QSEE-EXT !
  QSEE-MAX OVER - QSEE-EXT 4 + !
  QSEE-BUF QSEE-PHYS SWAP QSEE-EXT QSEE-PHYS  885  30000101 QSEE-CALL
  BEGIN
    DUP 0=  QSEE-R1 1 = AND  QSEE-R2 EE02 = AND  'QSEE-LST @ 0= 0= AND
  WHILE
    DROP  QSEE-R3 DUP 'QSEE-LST @ EXECUTE  QSEE-CONT
  REPEAT
  0=  QSEE-R1 0= AND ;

\ --- Keymaster 1 QTI TA protocol (verified from keystore.msm8992.so) ---
VARIABLE KM-APP   0 KM-APP !
VARIABLE KM-OPLO  VARIABLE KM-OPHI

: KM-WIPE   ( -- ) QSEE-BUF QSEE-MAX WIPE64 ;
: KM-OPEN   ( -- ok? )
  S" keymaster" QSEE-LOOKUP DUP 0= IF DROP S" keymaste" QSEE-LOOKUP THEN
  DUP KM-APP ! 0= 0= ;

\ KEYMASTER_GET_VERSION (0x200) -> status api-maj api-min ta-maj ta-min
: KM-VERSION ( -- st amaj amin tmaj tmin )
  KM-WIPE  200 QSEE-BUF !
  KM-APP @ 4 QSEE-SEND 0= IF -1 0 0 0 0 EXIT THEN
  QSEE-BUF 4 + DUP @ SWAP DUP 4 + @ SWAP DUP 8 + @ SWAP DUP C + @ SWAP 10 + @ ;

\ KEYMASTER_SET_VERSION (0x207) -> status
: KM-SET-VER ( -- st )
  KM-WIPE  207 QSEE-BUF !  100 QSEE-BUF 4 + !
  1 QSEE-BUF 8 + !  1 QSEE-BUF C + !  1 QSEE-BUF 10 + !  1 QSEE-BUF 14 + !
  KM-APP @ 18 QSEE-SEND 0= IF -1 EXIT THEN  QSEE-BUF 18 + @ ;

\ KEYMASTER_ABORT (0x113)
: KM-ABORT  ( -- )
  KM-WIPE  113 QSEE-BUF !  KM-OPLO @ QSEE-BUF 4 + !  KM-OPHI @ QSEE-BUF 8 + !
  KM-APP @ C QSEE-SEND DROP  0 KM-OPLO ! 0 KM-OPHI !  KM-WIPE ;

\ KEYMASTER_BEGIN (0x10F): purpose=SIGN(2), params={DIGEST_NONE, PAD_NONE}
: KM-BEGIN  ( blob u -- ok? )
  DUP 800 U< 0= IF 2DROP 0 EXIT THEN
  KM-WIPE  10F QSEE-BUF !  2 QSEE-BUF 4 + !
  18 QSEE-BUF 8 + !  DUP QSEE-BUF C + !
  DUP 18 + QSEE-BUF 10 + !  2 QSEE-BUF 14 + !
  DUP >R QSEE-BUF 18 + SWAP BYTES                     \ R: u
  QSEE-BUF 18 + R@ +                                  \ two 12-byte packed params
  20000005 OVER !  0 OVER 4 + !  0 OVER 8 + !         \ KM_TAG_DIGEST = KM_DIGEST_NONE (0)
  20000006 OVER C + !  1 OVER 10 + !  0 OVER 14 + !   \ KM_TAG_PADDING = KM_PAD_NONE (1)
  DROP  R> 30 +                                       \ req_len = 0x18 + u + 0x18
  DUP KM-APP @ SWAP QSEE-SEND 0= IF DROP 0 EXIT THEN
  QSEE-BUF +  DUP @ IF DROP 0 EXIT THEN
  DUP 10 + @ KM-OPLO !  14 + @ KM-OPHI ! -1 ;

\ KEYMASTER_UPDATE (0x111): feed raw input bytes
: KM-UPDATE ( data u -- ok? )
  DUP 4000 U< 0= IF 2DROP 0 EXIT THEN
  KM-WIPE  111 QSEE-BUF !  KM-OPLO @ QSEE-BUF 4 + !  KM-OPHI @ QSEE-BUF 8 + !
  1C QSEE-BUF 14 + !  DUP QSEE-BUF 18 + !
  DUP >R QSEE-BUF 1C + SWAP BYTES                     \ R: u
  R@ 1C +                                             \ req_len = 0x1C + u
  DUP QSEE-BUF +
  14 OVER 8 + !  OVER 9FEC SWAP - SWAP C + !          \ pre-fill rsp out_off=0x14, out_len
  DUP KM-APP @ SWAP QSEE-SEND 0= IF DROP R> DROP 0 EXIT THEN
  QSEE-BUF +  DUP @ 0= SWAP 10 + @ R> = AND ;

\ KEYMASTER_FINISH (0x112): collect signature into sig-out (max 512B)
: KM-FINISH ( sig-out -- sig-len | -1 )
  KM-WIPE  112 QSEE-BUF !  KM-OPLO @ QSEE-BUF 4 + !  KM-OPHI @ QSEE-BUF 8 + !
  QSEE-BUF 1C +                                       \ rsp at buf+0x1C
  10 OVER 8 + !  9FD4 OVER C + !                      \ pre-fill out_off=0x10, out_len=0x9FF0-0x1C
  KM-APP @ 1C QSEE-SEND 0= IF 2DROP -1 EXIT THEN
  DUP @ IF 2DROP -1 EXIT THEN                         ( sig-out rsp )
  DUP 8 + @ OVER C + @                                ( sig-out rsp off len )
  DUP 1 201 WITHIN  2DUP + 9FE4 U< 0= 0= AND 0= IF 2DROP 2DROP -1 EXIT THEN
  >R + SWAP R@ BYTES  R> ;

VARIABLE KM-BLB   VARIABLE KM-BLB#   VARIABLE KM-DAT   VARIABLE KM-DAT#   VARIABLE KM-OUT
: KM-ABORT-IF ( -- )
  KM-OPLO @ KM-OPHI @ OR IF ['] KM-ABORT CATCH DROP  0 KM-OPLO ! 0 KM-OPHI ! THEN ;
: KM-SIGN-DO ( -- sig-len | -1 )
  KM-APP @ 0= IF KM-OPEN 0= IF -1 EXIT THEN THEN
  KM-BLB @ KM-BLB# @ KM-BEGIN 0= IF KM-WIPE -1 EXIT THEN
  KM-DAT @ KM-DAT# @ KM-UPDATE 0= IF KM-ABORT -1 EXIT THEN
  KM-OUT @ KM-FINISH  DUP 0< IF KM-ABORT THEN
  KM-WIPE  0 KM-OPLO ! 0 KM-OPHI ! ;
: KM-SIGN ( blob u data u sig-out -- sig-len | -1 )
  KM-OUT ! KM-DAT# ! KM-DAT ! KM-BLB# ! KM-BLB !
  1 HOLD +!
  ['] KM-SIGN-DO CATCH ?DUP IF
    KM-ABORT-IF KM-WIPE  0 KM-BLB ! 0 KM-BLB# ! 0 KM-DAT ! 0 KM-DAT# ! 0 KM-OUT !
    RELEASE THROW
  THEN
  0 KM-BLB ! 0 KM-BLB# ! 0 KM-DAT ! 0 KM-DAT# ! 0 KM-OUT !  RELEASE ;

\ --- Co-hosted Gatekeeper 1.0 TA protocol (0x1002 VERIFY inside "keymaster") ---
\ Request length rounded up to 64-byte boundary: (raw + 0x40) & ~0x3F.
\ Returns ( st tok-len ): st=0 -> verified (tok-len=0x45 hw_auth_token_t), st>0 -> throttle ms, st<0 -> error.
VARIABLE GK-UID  VARIABLE GK-CLO  VARIABLE GK-CHI  VARIABLE GK-HA  VARIABLE GK-HU
VARIABLE GK-PA   VARIABLE GK-PU   VARIABLE GK-OUT  VARIABLE GK-REQ#
: GK-VERIFY-DO ( -- st tok-len )
  GK-HU @ 400 U<  GK-PU @ 100 U< AND 0= IF -1 0 EXIT THEN
  KM-APP @ 0= IF KM-OPEN 0= IF -1 0 EXIT THEN THEN
  KM-WIPE
  1002 QSEE-BUF !  GK-UID @ QSEE-BUF 4 + !
  GK-CLO @ QSEE-BUF 8 + !  GK-CHI @ QSEE-BUF C + !
  20 QSEE-BUF 10 + !  GK-HU @ QSEE-BUF 14 + !
  20 GK-HU @ + QSEE-BUF 18 + !  GK-PU @ QSEE-BUF 1C + !
  GK-HU @ IF GK-HA @ QSEE-BUF 20 + GK-HU @ BYTES THEN
  GK-PU @ IF GK-PA @ QSEE-BUF 20 + GK-HU @ + GK-PU @ BYTES THEN
  20 GK-HU @ + GK-PU @ + 40 + -40 AND GK-REQ# !
  KM-APP @ GK-REQ# @ QSEE-SEND 0= IF KM-WIPE -1 0 EXIT THEN
  QSEE-BUF GK-REQ# @ +  DUP @ ?DUP IF NIP KM-WIPE 0 EXIT THEN
  DUP 4 + @  OVER 8 + @                             ( rsp off len )
  DUP 1 101 WITHIN  2DUP + QSEE-MAX GK-REQ# @ - U< AND 0= IF 2DROP DROP KM-WIPE -1 0 EXIT THEN
  >R + GK-OUT @ R@ BYTES  KM-WIPE  0 R> ;
: GK-VERIFY ( uid chal-lo chal-hi handle hu pw pu tok-out -- st tok-len )
  GK-OUT ! GK-PU ! GK-PA ! GK-HU ! GK-HA ! GK-CHI ! GK-CLO ! GK-UID !
  1 HOLD +!
  ['] GK-VERIFY-DO CATCH ?DUP IF
    KM-WIPE  0 GK-PA ! 0 GK-PU !  RELEASE THROW
  THEN
  0 GK-PA ! 0 GK-PU !  RELEASE ;
