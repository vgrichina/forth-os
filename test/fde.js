#!/usr/bin/env node
// test/fde.js: end-to-end ARM64 QEMU test of forth/fdecryp.fth + forth/qsee.fth + forth/fde.fth
// against a synthetic Android 8.1 FDE disk (metadata crypt_mnt_ftr + aes-cbc-essiv:sha256 ext4 userdata)
// and a wire-accurate Keymaster 1 QTI TA mock hooked into 'QSEE-SMC. Run ./build.sh first.
const { spawn, execFileSync } = require('child_process');
const crypto = require('crypto'), fs = require('fs');
const { crc32 } = require('zlib');
process.chdir(__dirname + '/../forth');
const out = '../build/fde-', sleep = ms => new Promise(r => setTimeout(r, ms));
const own = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
fs.mkdirSync('../build', { recursive: true });

// 1. Build a minimal valid 4 KiB-block ext4 image (1 MiB = 256 blocks) containing /secret.bin (9001 bytes)
function makeExt4(payload) {
  const BS = 4096, BLOCKS = 256;
  const img = Buffer.alloc(BLOCKS * BS);
  // Superblock at offset 1024
  const sb = img.subarray(1024, 2048);
  sb.writeUInt32LE(32, 0x00);        // s_inodes_count
  sb.writeUInt32LE(BLOCKS, 0x04);    // s_blocks_count_lo
  sb.writeUInt32LE(0, 0x14);         // s_first_data_block (0 for 4K blocks)
  sb.writeUInt32LE(2, 0x18);         // s_log_block_size (4096)
  sb.writeUInt32LE(BLOCKS, 0x20);    // s_blocks_per_group
  sb.writeUInt32LE(32, 0x28);        // s_inodes_per_group
  sb.writeUInt16LE(0xEF53, 0x38);    // s_magic
  sb.writeUInt16LE(256, 0x58);       // s_inode_size
  sb.writeUInt32LE(0x42, 0x60);      // s_feature_incompat: FILETYPE(2) | EXTENTS(0x40)

  // Block group descriptor 0 at block 1 (offset 4096): inode table at block 2
  const bg = img.subarray(BS, BS + 32);
  bg.writeUInt32LE(2, 8);            // bg_inode_table_lo = block 2

  // Helper to write an extent-backed inode (1-based inode number) in block 2
  function writeInode(ino, mode, size, startBlock, blockCount) {
    const off = 2 * BS + (ino - 1) * 256;
    const n = img.subarray(off, off + 256);
    n.writeUInt16LE(mode, 0x00);
    n.writeUInt32LE(size, 0x04);
    n.writeUInt32LE(0x80000, 0x20);  // EXT4_EXTENTS_FL
    // Extent header at +0x28 (12 bytes) + 1 leaf extent at +0x34 (12 bytes)
    n.writeUInt16LE(0xF30A, 0x28);   // eh_magic
    n.writeUInt16LE(1, 0x2A);        // eh_entries
    n.writeUInt16LE(4, 0x2C);        // eh_max
    n.writeUInt16LE(0, 0x2E);        // eh_depth = 0 (leaf)
    n.writeUInt32LE(0, 0x34);        // ee_block = 0
    n.writeUInt16LE(blockCount, 0x38); // ee_len
    n.writeUInt16LE(0, 0x3A);        // ee_start_hi
    n.writeUInt32LE(startBlock, 0x3C); // ee_start_lo
  }

  // Inode 2 = root directory (block 4), Inode 12 = /secret.bin (blocks 5..7),
  // Inode 13 = /media (block 8), Inode 14 = /media/0 (block 9), Inode 15 = /media/0/note.txt (block 10)
  const note = Buffer.from('Hello from Forth FDE!\n');
  writeInode(2, 0x41ED, BS, 4, 1);
  const fileBlocks = Math.ceil(payload.length / BS);
  writeInode(12, 0x81A4, payload.length, 5, fileBlocks);
  writeInode(13, 0x41ED, BS, 8, 1);
  writeInode(14, 0x41ED, BS, 9, 1);
  writeInode(15, 0x81A4, note.length, 10, 1);

  const addDirEnt = (buf, off, ino, recLen, ftype, name) => {
    const nb = Buffer.from(name);
    buf.writeUInt32LE(ino, off);
    buf.writeUInt16LE(recLen, off + 4);
    buf.writeUInt8(nb.length, off + 6);
    buf.writeUInt8(ftype, off + 7);
    nb.copy(buf, off + 8);
  };
  // Root directory block 4: "secret.bin" (file) + "media" (dir)
  const dir = img.subarray(4 * BS, 5 * BS);
  addDirEnt(dir, 0, 12, 24, 1, 'secret.bin');
  addDirEnt(dir, 24, 13, BS - 24, 2, 'media');
  // /media block 8: "0" (dir)
  addDirEnt(img.subarray(8 * BS, 9 * BS), 0, 14, BS, 2, '0');
  // /media/0 block 9: "note.txt" (file)
  addDirEnt(img.subarray(9 * BS, 10 * BS), 0, 15, BS, 1, 'note.txt');

  // File contents at block 5 (/secret.bin) and block 10 (/media/0/note.txt)
  payload.copy(img, 5 * BS);
  note.copy(img, 10 * BS);
  return img;
}

// 2. Reference Android 8.1 FDE encryption (KDF_SCRYPT_KEYMASTER = 5, aes-cbc-essiv:sha256)
function essivEncrypt(dek, sector, plain) {
  const h = crypto.createHash('sha256').update(dek).digest();
  const sblk = Buffer.alloc(16);
  sblk.writeBigUInt64LE(BigInt(sector), 0);
  const eiv = crypto.createCipheriv('aes-256-ecb', h, null).setAutoPadding(false);
  const iv = Buffer.concat([eiv.update(sblk), eiv.final()]);
  const c = crypto.createCipheriv('aes-128-cbc', dek, iv).setAutoPadding(false);
  return Buffer.concat([c.update(plain), c.final()]);
}

// Deterministic mock Keymaster TA sign: 8 blocks of HMAC-SHA256(hwKey, blob || toSign || i) = 256 bytes
function mockKmSign(hwKey, blob, toSign) {
  const chunks = [];
  for (let i = 0; i < 8; i++) {
    const m = crypto.createHmac('sha256', hwKey);
    m.update(blob); m.update(toSign); m.update(Buffer.from([i]));
    chunks.push(m.digest());
  }
  return Buffer.concat(chunks);
}

const PIN = '8026';
const hwKey = Buffer.from('102132435465768798a9bacbdcedfe0f', 'hex');
const kmBlob = Buffer.from('KM1-MOCK-KEYBLOB-NEXUS5X-BULLHEAD-0123456789ABCDEF');
const salt = Buffer.from('a1b2c3d4e5f60718293a4b5c6d7e8f90', 'hex');
const dek = Buffer.from('00112233445566778899aabbccddeeff', 'hex');
const N_F = 10, R_F = 3, P_F = 1; // N=1024, r=8, p=2 (fast in QEMU; N=32768 already verified in fde-crypto.js)
const N = 1 << N_F, r = 1 << R_F, p = 1 << P_F;

// scrypt #1 -> pad (0x00 || ik1[32] || 0x00*223) -> mock KM sign -> scrypt #2 -> encrypt DEK
const ik1 = crypto.scryptSync(PIN, salt, 32, { N, r, p, maxmem: 64 << 20 });
const toSign = Buffer.alloc(256);
ik1.copy(toSign, 1);
const sig = mockKmSign(hwKey, kmBlob, toSign);
const ik2 = crypto.scryptSync(sig, salt, 32, { N, r, p, maxmem: 64 << 20 });
const kek = ik2.subarray(0, 16), iv = ik2.subarray(16, 32);
const encDek = Buffer.concat([
  crypto.createCipheriv('aes-128-cbc', kek, iv).setAutoPadding(false).update(dek),
]);

// Build payload & encrypted ext4 userdata
const payload = Buffer.alloc(9001);
for (let i = 0; i < payload.length; i++) payload[i] = (i * 37 + 11) & 255;
const plainExt4 = makeExt4(payload);
const encExt4 = Buffer.alloc(plainExt4.length);
for (let s = 0; s < plainExt4.length / 512; s++) {
  essivEncrypt(dek, s, plainExt4.subarray(s * 512, (s + 1) * 512)).copy(encExt4, s * 512);
}

// Build AOSP 8.1 struct crypt_mnt_ftr
const ftr = Buffer.alloc(0xA00);
ftr.writeUInt32LE(0xD0B5B1C4, 0x000);
ftr.writeUInt16LE(1, 0x004);
ftr.writeUInt16LE(3, 0x006);
ftr.writeUInt32LE(0x90C, 0x008);
ftr.writeUInt32LE(0, 0x00C);          // flags
ftr.writeUInt32LE(16, 0x010);        // keysize
ftr.writeBigUInt64LE(BigInt(encExt4.length / 512), 0x018);
ftr.writeUInt32LE(0, 0x020);         // failed_decrypt_count
ftr.write('aes-cbc-essiv:sha256', 0x024);
encDek.copy(ftr, 0x068);
salt.copy(ftr, 0x098);
ftr.writeUInt8(5, 0x0BC);            // KDF_SCRYPT_KEYMASTER = 5
ftr.writeUInt8(N_F, 0x0BD);
ftr.writeUInt8(R_F, 0x0BE);
ftr.writeUInt8(P_F, 0x0BF);
kmBlob.copy(ftr, 0x0E8);
ftr.writeUInt32LE(kmBlob.length, 0x8E8);

// Build disk image: GPT (0..63), metadata (64..79), userdata (80..80+2047)
const META_SEC = 64, DATA_SEC = 80, DATA_LEN = encExt4.length / 512;
const disk = Buffer.alloc((DATA_SEC + DATA_LEN) * 512);
const hdr = disk.subarray(512, 512 + 92);
const ents = disk.subarray(1024, 1024 + 16384);
function addPart(idx, first, last, name) {
  const e = ents.subarray(idx * 128, (idx + 1) * 128);
  e[0] = e[16] = idx + 1;
  e.writeUInt32LE(first, 32);
  e.writeUInt32LE(last, 40);
  e.write(name, 56, 'utf16le');
}
addPart(0, META_SEC, META_SEC + 15, 'metadata');
addPart(1, DATA_SEC, DATA_SEC + DATA_LEN - 1, 'userdata');
hdr.write('EFI PART');
hdr.writeUInt32LE(0x10000, 8);
hdr.writeUInt32LE(92, 12);
hdr.writeUInt32LE(1, 24);
hdr.writeUInt32LE(2, 72);
hdr.writeUInt32LE(128, 80);
hdr.writeUInt32LE(128, 84);
hdr.writeUInt32LE(crc32(ents), 88);
hdr.writeUInt32LE(crc32(hdr), 16);
ftr.copy(disk, META_SEC * 512);
encExt4.copy(disk, DATA_SEC * 512);
fs.writeFileSync(out + 'disk.img', disk);

// 3. Forth test harness: RAM-backed drive + wire-accurate Keymaster 1 TA mock for 'QSEE-SMC
const hexBytes = (name, b) => `CREATE ${name} ` + [...b].map(x => x.toString(16).toUpperCase() + ' C,').join(' ') + '\n';
const wantHash = crypto.createHash('sha256').update(payload).digest('hex').toUpperCase();

const mock = `HEX
NATIVE-ON
44000000 PHYS CONSTANT DISK-RAM
: RAM-READ ( sector a u -- ) >R SWAP 9 LSHIFT DISK-RAM + SWAP R> MOVE ;
VARIABLE DRIVE  ' RAM-READ DRIVE !
: DRIVE-READ DRIVE @ EXECUTE ;
\\ Minimal GPT PARTITION ( a u -- first sectors ), matches emmc.fth
200 BUFFER P-SEC
: P-MATCH ( name u entry -- f )
  SWAP FOR OVER R@ 1- + C@ OVER 38 + R@ 1- 2* + W@ = 0= IF 2DROP R> DROP 0 EXIT THEN NEXT
  NIP 38 + OVER 2* + W@ 0= ;
: PARTITION ( a u -- first sectors )
  2 0 BEGIN DUP 20 < WHILE
    OVER 2 + P-SEC 200 DRIVE-READ
    4 0 BEGIN DUP 4 < WHILE
      DUP 7 LSHIFT P-SEC +
      DUP 20 + @ IF 4DUP DROP ROT ROT P-MATCH IF
        DUP 20 + @ SWAP 28 + @ OVER - 1+ >R >R 2DROP 2DROP 2DROP R> R> EXIT
      THEN ELSE DROP THEN
    1+ REPEAT DROP
  1+ REPEAT 2DROP 2DROP 0 0 ;
NATIVE-OFF
`;

// Wait: avoid 4DUP (not in forth-os) — keep PARTITION super simple with variables!
const mockClean = `HEX
NATIVE-ON
44000000 PHYS CONSTANT DISK-RAM
: RAM-READ ( sector a u -- ) >R SWAP 9 LSHIFT DISK-RAM + SWAP R> MOVE ;
VARIABLE DRIVE  ' RAM-READ DRIVE !
: DRIVE-READ DRIVE @ EXECUTE ;
VARIABLE PN-A  VARIABLE PN-U  VARIABLE PN-E
200 BUFFER P-SEC
: P-MATCH ( entry -- f )
  PN-E !
  PN-U @ 0 BEGIN 2DUP > WHILE
    DUP 2* PN-E @ 38 + + W@  OVER PN-A @ + C@ = 0= IF 2DROP 0 EXIT THEN
  1+ REPEAT 2DROP  PN-E @ 38 + PN-U @ 2* + W@ 0= ;
: PARTITION ( a u -- first sectors )
  PN-U ! PN-A !
  20 0 BEGIN 2DUP > WHILE
    DUP 2 + P-SEC 200 DRIVE-READ
    4 0 BEGIN 2DUP > WHILE
      DUP 7 LSHIFT P-SEC +  DUP 20 + @ IF
        DUP P-MATCH IF DUP 20 + @ SWAP 28 + @ OVER - 1+ >R >R 2DROP 2DROP R> R> EXIT THEN
      THEN DROP
    1+ REPEAT 2DROP
  1+ REPEAT 2DROP 0 0 ;
: GPT-COUNT ( -- n ) 0 ;
: GPT-ENTRY ( i -- 0 ) DROP 0 ;
: PART-SPAN ( e -- 0 0 ) DROP 0 0 ;
: ID-ZERO? ( a -- f ) DROP -1 ;
: UUID-STRING ( a n -- a u ) 2DROP S" " ;
: ID-PREFIX? ( a u p u -- f ) 2DROP 2DROP 0 ;
NATIVE-OFF
`;

const qseeMock = `HEX
NATIVE-ON
${hexBytes('HW-KEY', hwKey)}
B000 BUFFER QSEE-TEST-RAM
QSEE-TEST-RAM QSEE-BASE !
2000000 FDE-WORK !

\\ Wire-accurate Keymaster 1 QTI TA mock for 'QSEE-SMC ( a b c d kinds fn res -- err )
VARIABLE MK-BLOB#  100 BUFFER MK-BLOB
VARIABLE MK-IN#    200 BUFFER MK-IN
VARIABLE MK-A  VARIABLE MK-B  VARIABLE MK-C  VARIABLE MK-D  VARIABLE MK-K  VARIABLE MK-FN  VARIABLE MK-RES
VARIABLE MK-REQ  VARIABLE MK-RLEN  VARIABLE MK-RSP  VARIABLE MK-RSLEN
VARIABLE MK-ABORT-HIT 0 MK-ABORT-HIT !
VARIABLE MK-FAIL-UPD  0 MK-FAIL-UPD !
CREATE MK-IDX 1 ALLOT

: MK-OK ( r1 r2 r3 -- err ) MK-RES @ C + !  MK-RES @ 8 + !  MK-RES @ 4 + !  0 MK-RES @ !  0 ;
: MK-FAIL ( code -- err ) -1 0 0 MK-OK DROP ;

: MK-TA-CMD ( -- ok? )
  MK-REQ @ @
  DUP 200 = IF DROP                                    \\ KEYMASTER_GET_VERSION
    0 MK-RSP @ !  1 MK-RSP @ 4 + !  1 MK-RSP @ 8 + !  1 MK-RSP @ C + !  0 MK-RSP @ 10 + ! -1 EXIT THEN
  DUP 207 = IF DROP                                    \\ KEYMASTER_SET_VERSION
    MK-REQ @ 4 + @ 100 = 0= IF -1 MK-RSP @ ! -1 EXIT THEN
    0 MK-RSP @ ! -1 EXIT THEN
  DUP 10F = IF DROP                                    \\ KEYMASTER_BEGIN
    MK-REQ @ 4 + @ 2 = 0= IF -2 MK-RSP @ ! -1 EXIT THEN       \\ KM_PURPOSE_SIGN
    MK-REQ @ 8 + @ 18 = 0= IF -3 MK-RSP @ ! -1 EXIT THEN
    MK-REQ @ C + @ DUP 100 U< 0= IF DROP -4 MK-RSP @ ! -1 EXIT THEN
    DUP MK-BLOB# !  MK-REQ @ 18 + MK-BLOB ROT BYTES
    MK-REQ @ 14 + @ 2 = 0= IF -5 MK-RSP @ ! -1 EXIT THEN      \\ 2 params
    MK-REQ @ 10 + @ MK-REQ @ +
    DUP @ 20000005 = OVER 4 + @ 0= AND                        \\ KM_TAG_DIGEST = NONE
    OVER C + @ 20000006 = AND SWAP 10 + @ 1 = AND 0= IF -6 MK-RSP @ ! -1 EXIT THEN
    0 MK-RSP @ !  0 MK-RSP @ 8 + !  0 MK-RSP @ C + !
    CAFEBABE MK-RSP @ 10 + !  12345678 MK-RSP @ 14 + !  1 MK-RSP @ 18 + !  -1 EXIT THEN
  DUP 111 = IF DROP                                    \\ KEYMASTER_UPDATE
    MK-FAIL-UPD @ IF 0 MK-FAIL-UPD !  -99 THROW THEN
    MK-REQ @ 4 + @ CAFEBABE =  MK-REQ @ 8 + @ 12345678 = AND 0= IF -7 MK-RSP @ ! -1 EXIT THEN
    MK-RSP @ 8 + @ 14 = 0= IF -8 MK-RSP @ ! -1 EXIT THEN      \\ verify pre-filled rsp+8 = 0x14
    MK-REQ @ 18 + @ DUP 201 U< 0= IF DROP -9 MK-RSP @ ! -1 EXIT THEN
    DUP MK-IN# !  MK-REQ @ 14 + @ MK-REQ @ + MK-IN ROT BYTES
    0 MK-RSP @ !  MK-IN# @ MK-RSP @ 10 + !  -1 EXIT THEN
  DUP 112 = IF DROP                                    \\ KEYMASTER_FINISH
    MK-REQ @ 4 + @ CAFEBABE =  MK-REQ @ 8 + @ 12345678 = AND 0= IF -A MK-RSP @ ! -1 EXIT THEN
    MK-RSP @ 8 + @ 10 = 0= IF -B MK-RSP @ ! -1 EXIT THEN      \\ verify pre-filled rsp+8 = 0x10
    0 MK-RSP @ !  10 MK-RSP @ 8 + !  100 MK-RSP @ C + !
    8 0 BEGIN 2DUP > WHILE
      DUP MK-IDX C!
      HW-KEY 10 MAC[ MK-BLOB MK-BLOB# @ HASH MK-IN MK-IN# @ HASH MK-IDX 1 HASH
      DUP 5 LSHIFT MK-RSP @ 10 + + ]MAC
    1+ REPEAT 2DROP -1 EXIT THEN
  DUP 113 = IF DROP 1 MK-ABORT-HIT +!  0 MK-RSP @ ! -1 EXIT THEN   \\ KEYMASTER_ABORT
  DUP 1002 = IF DROP                                   \\ GATEKEEPER_VERIFY (co-hosted in keymaster TA)
    MK-RLEN @ 3F AND IF -11 MK-RSP @ ! -1 EXIT THEN    \\ must be 64-byte aligned
    MK-REQ @ 10 + @ 20 = 0= IF -12 MK-RSP @ ! -1 EXIT THEN
    MK-REQ @ 14 + @ 4 =  MK-REQ @ 1C + @ 4 = AND 0= IF -13 MK-RSP @ ! -1 EXIT THEN
    MK-REQ @ 20 + @ 474B4831 =                         \\ handle = "1HKG"
    MK-REQ @ 24 + @ 36323038 = AND 0= IF 7530 MK-RSP @ ! -1 EXIT THEN  \\ wrong pw -> 30000ms throttle
    0 MK-RSP @ !  C MK-RSP @ 4 + !  45 MK-RSP @ 8 + !  \\ status=0, off=0x0C, len=0x45 (69B hw_auth_token_t)
    45 0 BEGIN 2DUP > WHILE DUP A5 XOR OVER MK-RSP @ C + + C! 1+ REPEAT 2DROP -1 EXIT THEN
  DROP -10 MK-RSP @ ! -1 ;

VARIABLE MK-LST-REG   0 MK-LST-REG !
VARIABLE MK-LST-HIT   0 MK-LST-HIT !
VARIABLE MK-LATE-ONCE 0 MK-LATE-ONCE !
: MK-MOCK-LST ( id -- st ) 2000 = IF 1 MK-LST-HIT +! 0 ELSE -1 THEN ;

: MOCK-QSEE-SMC ( a b c d kinds fn res -- err )
  MK-RES ! MK-FN ! MK-K ! MK-D ! MK-C ! MK-B ! MK-A !
  MK-FN @ 32000103 = IF                                \\ TZ_OS_APP_LOOKUP_ID (live MSM8992: r1=0 r2=EE01 r3=app_id)
    MK-K @ 22 = 0= IF -1 MK-FAIL EXIT THEN
    MK-B @ 9 =  MK-A @ PHYS S" keymaster" DROP 9 EQUAL? AND IF 0 EE01 42 MK-OK EXIT THEN
    -1 0 0 MK-OK EXIT THEN
  MK-FN @ 32000201 = IF                                \\ TZ_OS_REGISTER_LISTENER_ID
    MK-K @ 83 = 0= IF -6 MK-FAIL EXIT THEN
    MK-A @ 2000 = IF 1 MK-LST-REG ! THEN  0 0 0 MK-OK EXIT THEN
  MK-FN @ 32000202 = IF                                \\ TZ_OS_DEREGISTER_LISTENER_ID
    MK-A @ 2000 = IF 0 MK-LST-REG ! THEN  0 0 0 MK-OK EXIT THEN
  MK-FN @ 32000203 = IF                                \\ TZ_OS_LISTENER_RESPONSE_HANDLER_ID
    MK-K @ 2 =  MK-A @ 2000 = AND  MK-B @ 0= AND 0= IF -7 MK-FAIL EXIT THEN
    MK-TA-CMD IF 0 EE01 42 MK-OK ELSE -4 MK-FAIL THEN EXIT THEN
  MK-FN @ 30000101 = IF                                \\ TZ_APP_QSAPP_SEND_DATA_ID
    MK-LATE-ONCE @ IF 0 MK-LATE-ONCE !  1 LATE ! THEN
    MK-K @ 885 = 0= IF -2 MK-FAIL EXIT THEN
    MK-A @ 42 = 0= IF -3 MK-FAIL EXIT THEN
    MK-B @ PHYS MK-REQ !  MK-C @ MK-RLEN !
    MK-D @ PHYS DUP @ PHYS MK-RSP !  4 + @ MK-RSLEN !
    MK-REQ @ @ 10F =  MK-LST-REG @ AND  MK-LST-HIT @ 0= AND IF
      1 EE02 2000 MK-OK EXIT THEN                      \\ simulate live RPMB listener pause on first BEGIN
    MK-TA-CMD IF 0 EE01 42 MK-OK ELSE -4 MK-FAIL THEN EXIT THEN
  -5 MK-FAIL ;

' MOCK-QSEE-SMC 'QSEE-SMC !
' MK-MOCK-LST 'QSEE-LST !

4000 BUFFER READ-BUF
20 BUFFER HASH-BUF
: .HEX ( a u -- ) FOR COUNT DUP 4 RSHIFT 9 OVER < IF 7 + THEN 30 + EMIT F AND 9 OVER < IF 7 + THEN 30 + EMIT NEXT DROP ;
: EXT-MOUNT ( -- ok? ) S" userdata/secret.bin" FILE-SIZE 0< 0= ;
: READ-SECRET ( -- )
  S" userdata/secret.bin" READ-BUF 4000 LOAD-FILE DUP 0< IF . EXIT THEN
  DUP .  READ-BUF SWAP HASH-BUF SHA256  HASH-BUF 20 .HEX ;
: ANY-NZ ( acc a u -- acc' ) FOR DUP C@ ROT OR SWAP 1+ NEXT DROP ;
: CHECK-WIPED ( -- f )
  0  FDE-ESSIV ESSIV-SIZE ANY-NZ  FDE-FTR A00 ANY-NZ  0= ;
50 BUFFER GK-TOK
CREATE GK-HND 31 C, 48 C, 4B C, 47 C,
: TEST-GK-OK  ( -- st len b0 ) 0 11 22 GK-HND 4 S" 8026" GK-TOK GK-VERIFY GK-TOK C@ ;
: TEST-GK-BAD ( -- st len )    0 11 22 GK-HND 4 S" 0000" GK-TOK GK-VERIFY ;
VARIABLE T-CLK   1000 T-CLK !
: MOCK-CLK ( -- t ) T-CLK @ ;
' MOCK-CLK 'FDE-NOW !   10 FDE-HZ !
VARIABLE T-WIFI  0 T-WIFI !
: MOCK-WIFI ( -- f ) T-WIFI @ ;
' MOCK-WIFI 'FDE-WIFI? !
: TEST-PIN-UI ( -- ok? wiped? )
  PIN-WIPE  0 PIN-DONE !
  38 PIN-PUSH 30 PIN-PUSH 39 PIN-PUSH 8 PIN-PUSH 32 PIN-PUSH 36 PIN-PUSH D PIN-PUSH
  PIN-DONE @ 1 =  PIN# @ 4 = AND  PIN-BUF S" 8026" DROP 4 EQUAL? AND
  PIN-WIPE  0 PIN-BUF 40 ANY-NZ 0= ;
: TEST-STACK-WIPE ( -- ds-zero? rs-zero? )
  DEADBEEF SP@ 40 - !  CAFEBABE RP@ 40 - !
  STACK-WIPE
  SP@ 40 - @ 0=  RP@ 40 - @ 0= ;
: TRY-KM-SIGN ( -- ) S" blob" S" data" FDE-SIG KM-SIGN DROP ;
: TEST-KM-ABORT ( -- caught? aborts op0 hold0 )
  0 MK-ABORT-HIT !  1 MK-FAIL-UPD !
  ['] TRY-KM-SIGN CATCH 0= 0=
  MK-ABORT-HIT @  KM-OPLO @ KM-OPHI @ OR 0=  HOLD @ 0= ;
: TRY-UNLOCK ( -- ) S" 8026" FDE-UNLOCK DROP ;
VARIABLE ATTR   VARIABLE TAP-CELL
: AT ( x y -- ) 2DROP ;
NATIVE-OFF
`;

const fdeUiSrc = fs.readFileSync('../phone/fde.fth', 'utf8')
  .replace(/^: FDE-LOAD[\s\S]*?;$/m, '')
  .replace(/^: FDE-APP[\s\S]*$/m, '');

fs.writeFileSync(out + 'a.fth', '0 VP !\n' + mockClean);
fs.writeFileSync(out + 'b.fth', 'NATIVE-ON\n');
fs.writeFileSync(out + 'c.fth', 'NATIVE-OFF\n' + qseeMock);
fs.writeFileSync(out + 'u.fth', fdeUiSrc);

execFileSync('node', ['../tools/cross.js', out + 'forth',
  ...'core.fth boot.fth arm64.fth lang.fth virt.fth console.fth trap.fth stitch64.fth stitch.fth'.split(' '),
  out + 'a.fth', 'ext4.fth', 'files.fth', out + 'b.fth', '../web/crypto.fth', '../web/crypto64.fth',
  'fdecryp.fth', 'qsee.fth', 'fde.fth', 'fdepin.fth', out + 'c.fth', out + 'u.fth', 'start.fth'],
  { stdio: 'inherit' });
const vm = Buffer.alloc(4096); fs.readFileSync('../build/bootvm64').copy(vm);
fs.writeFileSync(out + 'img', Buffer.concat([vm, fs.readFileSync(out + 'forth')]));

const q = spawn('qemu-system-aarch64', ['-M', 'virt,gic-version=2', '-m', '256',
  ...(own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53', '-accel', 'tcg']),
  '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio',
  '-kernel', out + 'img',
  '-device', `loader,file=${out}disk.img,addr=0x44000000,force-raw=on`], { timeout: 120000 });
let got = '', failed = 0;
q.stdout.on('data', d => got += d); q.stderr.on('data', d => process.stderr.write(d));

(async () => {
  for (const end = Date.now() + 5000; Date.now() < end && !got.includes('\n'); await sleep(30));
  await sleep(200);
  if (got.includes('?') || !got.includes('\n')) console.log('BOOT:', JSON.stringify(got));
  else console.log('BOOT ok:', JSON.stringify(got.slice(0, 120)));
  const say = async (line, check, label) => {
    const n = got.length, t0 = Date.now();
    q.stdin.write(line + '\r');
    for (const end = Date.now() + 8000; Date.now() < end && !/ ok\r\n|\?\r\n|\^C|fault/.test(got.slice(n + line.length)); await sleep(10));
    await sleep(15);
    const r = got.slice(n).replace(/\r/g, '').replace(line, '').replace(/ ok\n$/, '').trim();
    const ok = check === null ? true : check instanceof RegExp ? check.test(r) : r === check;
    failed |= !ok;
    if (label || !ok) console.log(ok ? 'ok  ' : 'FAIL', `fde: ${label || line} (${Date.now() - t0} ms)` + (ok ? '' : `\n  got:  ${r}\n  want: ${check}`));
    return r;
  };

  await say('HEX', '');
  await say('FDE-META', /FDE v1 \.3 size=90C.*cipher=aes-cbc-essiv:sha256.*kdf=5 N=1<<A r=1<<3 p=1<<1 km_blob=32/s, 'FDE-META parses metadata header');
  await say('CHECK-WIPED .', '-1', 'FDE-META wipes footer after print');
  await say('FDE-INIT . FDE-READY @ .', '-1 -1', 'FDE-INIT brings up QSEE Keymaster + scratch idempotently');
  await say('KM-OPEN . KM-APP @ .', '-1 42', 'QSEE-LOOKUP finds keymaster TA (r3=app_id)');
  await say('KM-VERSION . . . . .', '0 1 1 1 0', 'KEYMASTER_GET_VERSION wire protocol');
  await say('KM-SET-VER .', '0', 'KEYMASTER_SET_VERSION wire protocol');
  await say('2000 17015000 5000 QSEE-REG .', '-1', 'TZ_OS_REGISTER_LISTENER_ID registers RPMB 0x2000');
  await say('TEST-GK-BAD . .', '0 7530', 'Gatekeeper 1.0 VERIFY wrong PIN returns throttle ms');
  await say('TEST-GK-OK . . .', 'A5 45 0', 'Gatekeeper 1.0 VERIFY right PIN returns 69B hw_auth_token_t');

  // Before unlock: userdata is ciphertext, ext4 must fail
  await say('EXT-MOUNT .', '0', 'locked userdata rejected by ext4');

  // Wrong PIN must fail and leave everything wiped & locked
  await say('S" 0000" FDE-UNLOCK .', '0', 'wrong PIN rejected');
  await say('CHECK-WIPED .', '-1', 'keys wiped after wrong PIN');
  await say('EXT-MOUNT .', '0', 'userdata still locked after wrong PIN');

  // Right PIN must unlock via scrypt #1 -> QSEE Keymaster TA (with RPMB listener callback) -> scrypt #2 -> DEK unwrap -> ext4 superblock verify
  await say('S" 8026" FDE-UNLOCK . MK-LST-HIT @ .', '-1 1', 'correct PIN unlocks FDE volume (and serviced RPMB 0x2000 callback)');
  await say('READ-SECRET', `2329 ${wantHash}`, 'ext4 reads 9001-byte /secret.bin byte-for-byte');

  // Lock must restore DRIVE and wipe all keys
  await say('FDE-LOCK CHECK-WIPED .', '-1', 'FDE-LOCK wipes all key material');
  await say('EXT-MOUNT .', '0', 'userdata unreadable after FDE-LOCK');

  // Track A hardening: PIN pad editing/wipe, idle auto-lock timeout, and Wi-Fi PCIe DMA guard in Sealed Mode
  await say('TEST-PIN-UI . .', '-1 -1', 'fdepin.fth handles backspace/enter and wipes PIN-BUF');
  await say('A FDE-TIMEOUT !  1000 T-CLK !  S" 8026" FDE-UNLOCK .  FDE-OPEN @ .', '-1 -1', 'unlock with 10s idle timeout active');
  await say('1064 T-CLK !  FDE-TICK  FDE-OPEN @ .', '-1', 'still unlocked before timeout (6.25s < 10s)');
  await say('10A0 T-CLK !  FDE-TICK  FDE-OPEN @ .  CHECK-WIPED .', '0 -1', 'idle timeout auto-locks and wipes all keys (10s >= 10s)');
  await say('1 T-WIFI !  -1 FDE-SEALED !  S" 8026" FDE-UNLOCK .  0 FDE-SEALED !  0 T-WIFI !', '0', 'Sealed Mode refuses unlock while Wi-Fi PCIe DMA is active');
  await say('TEST-STACK-WIPE . .', '-1 -1', 'STACK-WIPE scrubs unused data & return stack frames');
  await say('TEST-KM-ABORT . . . .', '-1 -1 1 -1', 'KM-SIGN calls KM-ABORT & clears HOLD on fault unwind');
  await say("1 MK-LATE-ONCE !  ' TRY-UNLOCK CATCH DROP  FDE-OPEN @ . CHECK-WIPED . HOLD @ .", /0 -1 0/, 'deferred Ctrl-C during unlock locks & wipes before BREAK');

  // Interactive phone/fde.fth browser logic against unlocked ext4 userdata
  await say('S" 8026" FDE-UNLOCK .  S" userdata" FB-SET-PATH  FB-LOAD-DIR  FB-CNT @ .', '-1 2', 'browser lists 2 entries in userdata root (secret.bin + media/)');
  await say('S" userdata/media/0" FB-SET-PATH  FB-LOAD-DIR  FB-CNT @ .  0 FB-NAME TYPE', '1 note.txt', 'browser navigates to userdata/media/0 and finds note.txt');
  await say('FB-GO-UP  FB-PATH FB-PATH# @ TYPE', 'userdata/media', 'browser [Up] navigates to parent directory');
  await say('S" userdata/media/0/note.txt" FB-DATA 10000 LOAD-FILE DUP FB-DATA# ! .  FB-GUESS-HEX .', '16 0', 'browser loads note.txt and auto-selects Text preview');
  await say('S" userdata/secret.bin" FB-DATA 10000 LOAD-FILE DUP FB-DATA# ! .  FB-GUESS-HEX .', '2329 -1', 'browser loads secret.bin and auto-selects Hex preview');
  await say('FB-WIPE  FDE-LOCK  0 FB-DATA 10000 ANY-NZ .  0 FB-CAP 4000 ANY-NZ .', '0 0', 'browser FB-WIPE + FDE-LOCK scrubs preview and capture buffers');

  q.kill();
  process.exit(failed);
})();
