#!/usr/bin/env node
// test/secvol.js: ARM64 QEMU test for Track A hardening (idle auto-lock, Wi-Fi DMA guard,
// Sealed Mode USB-SEAL, masked PIN pad fdepin.fth) + Track B authenticated anti-rollback volume
// (hwrng.fth + secvol.fth: AES-128-GCM + SHA-256 Merkle root + RPMB anti-rollback + Gatekeeper/Keymaster).
const { spawn, execFileSync } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/../forth');
const out = '../build/sv-', sleep = ms => new Promise(r => setTimeout(r, ms));
const own = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
fs.mkdirSync('../build', { recursive: true });

const harness = `HEX
NATIVE-ON
\\ Deterministic mock HW TRNG for QEMU (verifies HW-RAND-BYTES consumes 32-bit words cleanly)
VARIABLE RNG-S  12345678 RNG-S !
: MOCK-RAND32 ( -- u32 ok? )
  RNG-S @ DUP D LSHIFT XOR DUP 11 RSHIFT XOR DUP 5 LSHIFT XOR DUP RNG-S ! -1 ;
' MOCK-RAND32 'HW-RAND32 !

\\ RAM-backed 4-block disk (4 * 0x1020 bytes) + snapshot backup + mock RPMB anti-rollback slot
5000 BUFFER SV-DISK
5000 BUFFER SV-SNAP
20   BUFFER RPMB-ROOT
VARIABLE RPMB-GEN   0 RPMB-GEN !

: RAM-SV-READ  ( idx buf len -- ok? ) >R SWAP 1020 * SV-DISK + SWAP R> BYTES -1 ;
: RAM-SV-WRITE ( idx buf len -- ok? ) >R SWAP 1020 * SV-DISK + R> BYTES -1 ;
: MOCK-RPMB-GET ( out -- gen ok? ) RPMB-GEN @ 0= IF DROP 0 0 EXIT THEN RPMB-ROOT SWAP 20 BYTES RPMB-GEN @ -1 ;
: MOCK-RPMB-PUT ( root gen -- ok? ) DUP RPMB-GEN @ > 0= IF 2DROP 0 EXIT THEN RPMB-GEN ! RPMB-ROOT 20 BYTES -1 ;

' RAM-SV-READ 'SV-READ !
' RAM-SV-WRITE 'SV-WRITE !
' MOCK-RPMB-GET 'SV-RPMB-GET !
' MOCK-RPMB-PUT 'SV-RPMB-PUT !

\\ Wire-accurate mock QSEECom TA for Keymaster 1.0 + co-hosted Gatekeeper 1.0
B000 BUFFER SV-QSEE
SV-QSEE QSEE-BASE !
CREATE SV-HWKEY 10 C, 21 C, 32 C, 43 C, 54 C, 65 C, 76 C, 87 C, 98 C, A9 C, BA C, CB C, DC C, ED C, FE C, 0F C,
VARIABLE M-A VARIABLE M-B VARIABLE M-C VARIABLE M-D VARIABLE M-K VARIABLE M-FN VARIABLE M-RES
VARIABLE M-REQ VARIABLE M-RLEN VARIABLE M-RSP VARIABLE M-BLOB# VARIABLE M-IN#
100 BUFFER M-BLOB  200 BUFFER M-IN  CREATE M-IDX 1 ALLOT

: M-OK ( r1 r2 r3 -- err ) M-RES @ C + !  M-RES @ 8 + !  M-RES @ 4 + !  0 M-RES @ !  0 ;
: M-CMD ( -- ok? )
  M-REQ @ @
  DUP 10F = IF DROP
    M-REQ @ C + @ DUP M-BLOB# !  M-REQ @ 18 + M-BLOB ROT BYTES
    0 M-RSP @ !  CAFE1111 M-RSP @ 10 + !  22223333 M-RSP @ 14 + !  -1 EXIT THEN
  DUP 111 = IF DROP
    M-REQ @ 18 + @ DUP M-IN# !  M-REQ @ 14 + @ M-REQ @ + M-IN ROT BYTES
    0 M-RSP @ !  M-IN# @ M-RSP @ 10 + !  -1 EXIT THEN
  DUP 112 = IF DROP
    0 M-RSP @ !  10 M-RSP @ 8 + !  100 M-RSP @ C + !
    8 0 BEGIN 2DUP > WHILE
      DUP M-IDX C!
      SV-HWKEY 10 MAC[ M-BLOB M-BLOB# @ HASH M-IN M-IN# @ HASH M-IDX 1 HASH
      DUP 5 LSHIFT M-RSP @ 10 + + ]MAC
    1+ REPEAT 2DROP -1 EXIT THEN
  DUP 113 = IF DROP 0 M-RSP @ ! -1 EXIT THEN
  DUP 1002 = IF DROP
    M-RLEN @ 3F AND IF -11 M-RSP @ ! -1 EXIT THEN
    M-REQ @ 20 + @ 474B4831 =  M-REQ @ 24 + @ 36323038 = AND 0= IF 7530 M-RSP @ ! -1 EXIT THEN
    0 M-RSP @ !  C M-RSP @ 4 + !  45 M-RSP @ 8 + !
    45 0 BEGIN 2DUP > WHILE DUP 5A XOR OVER M-RSP @ C + + C! 1+ REPEAT 2DROP -1 EXIT THEN
  DROP -10 M-RSP @ ! -1 ;

: M-QSEE ( a b c d kinds fn res -- err )
  M-RES ! M-FN ! M-K ! M-D ! M-C ! M-B ! M-A !
  M-FN @ 32000103 = IF 0 EE01 3 M-OK EXIT THEN
  M-FN @ 30000101 = IF
    M-B @ PHYS M-REQ !  M-C @ M-RLEN !  M-D @ PHYS @ PHYS M-RSP !
    M-CMD IF 0 EE01 3 M-OK ELSE -1 0 0 M-OK DROP -1 THEN EXIT THEN
  -1 ;
' M-QSEE 'QSEE-SMC !

1000 BUFFER BLK-A   1000 BUFFER BLK-B   1000 BUFFER BLK-OUT
CREATE GK-HND 31 C, 48 C, 4B C, 47 C,
CREATE KM-BLB 4B C, 4D C, 31 C, 42 C, 4C C, 4F C, 42 C, 30 C,

VARIABLE FP-S
: FILL-PAT ( a u seed -- ) FP-S ! FOR FP-S @ OVER C! 1+ 3 FP-S +! NEXT DROP ;
: TEST-FMT  ( -- st ) 0 GK-HND 4 KM-BLB 8 S" 8026" 11223344 4 SV-FORMAT-GK ;
: TEST-UNLK-BAD ( -- st ) 0 GK-HND 4 KM-BLB 8 S" 0000" 11223344 4 SV-UNLOCK-GK ;
: TEST-UNLK-OK  ( -- st ) 0 GK-HND 4 KM-BLB 8 S" 8026" 11223344 4 SV-UNLOCK-GK ;
: SNAP-SAVE ( -- ) SV-DISK SV-SNAP 5000 BYTES ;
: SNAP-LOAD ( -- ) SV-SNAP SV-DISK 5000 BYTES ;
: FLIP-DISK ( off -- ) SV-DISK + DUP C@ 1 XOR SWAP C! ;
: SWAP-0-1  ( -- )
  SV-DISK SV-SNAP 1020 BYTES
  SV-DISK 1020 + SV-DISK 1020 BYTES
  SV-SNAP SV-DISK 1020 + 1020 BYTES ;

\\ Verify HW-RAND-BYTES fills non-zero unique nonces
10 BUFFER RN-A   10 BUFFER RN-B
: TEST-RNG ( -- ok? )
  RN-A 10 HW-RAND-BYTES  RN-B 10 HW-RAND-BYTES AND
  RN-A RN-B 10 EQUAL? 0= AND ;
NATIVE-OFF
`;

fs.writeFileSync(out + 'a.fth', '0 VP !\n');
fs.writeFileSync(out + 'b.fth', 'NATIVE-ON\n');
fs.writeFileSync(out + 'c.fth', 'NATIVE-OFF\n' + harness);

execFileSync('node', ['../tools/cross.js', out + 'forth',
  ...'core.fth boot.fth arm64.fth lang.fth virt.fth console.fth trap.fth stitch64.fth stitch.fth'.split(' '),
  out + 'a.fth', out + 'b.fth', '../web/crypto.fth', '../web/crypto64.fth',
  'fdecryp.fth', 'qsee.fth', 'hwrng.fth', 'secvol.fth',
  out + 'c.fth', 'start.fth'],
  { stdio: 'inherit' });
const vm = Buffer.alloc(4096); fs.readFileSync('../build/bootvm64').copy(vm);
fs.writeFileSync(out + 'img', Buffer.concat([vm, fs.readFileSync(out + 'forth')]));

const q = spawn('qemu-system-aarch64', ['-M', 'virt,gic-version=2', '-m', '256',
  ...(own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53', '-accel', 'tcg']),
  '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio',
  '-kernel', out + 'img'], { timeout: 60000 });
let got = '', failed = 0;
q.stdout.on('data', d => got += d); q.stderr.on('data', d => process.stderr.write(d));

(async () => {
  for (const end = Date.now() + 5000; Date.now() < end && !got.includes('\n'); await sleep(30));
  await sleep(200);
  const say = async (line, check, label) => {
    const n = got.length, t0 = Date.now();
    q.stdin.write(line + '\r');
    for (const end = Date.now() + 8000; Date.now() < end && !/ ok\r\n|\?\r\n|\^C|fault/.test(got.slice(n + line.length)); await sleep(10));
    await sleep(15);
    const r = got.slice(n).replace(/\r/g, '').replace(line, '').replace(/ ok\n$/, '').trim();
    const ok = check === null ? true : check instanceof RegExp ? check.test(r) : r === check;
    failed |= !ok;
    if (label || !ok) console.log(ok ? 'ok  ' : 'FAIL', `secvol: ${label || line} (${Date.now() - t0} ms)` + (ok ? '' : `\n  got:  ${r}\n  want: ${check}`));
    return r;
  };

  await say('HEX', '');
  // 0. HW TRNG driver API
  await say('TEST-RNG .', '-1', 'hwrng.fth HW-RAND-BYTES produces distinct nonces');

  // 1. Format with Gatekeeper 1.0 + Keymaster 1.0 + HW TRNG + RPMB gen=1
  await say('TEST-FMT . RPMB-GEN @ . SV-OPEN @ .', '0 1 -1', 'SV-FORMAT-GK formats 4-block AEAD volume & pins RPMB gen=1');

  // 2. Write two 4 KiB blocks with distinct patterns, read back and verify byte-for-byte
  await say('BLK-A 1000 11 FILL-PAT  BLK-B 1000 77 FILL-PAT', '');
  await say('0 BLK-A SV-WRITE-BLK .  1 BLK-B SV-WRITE-BLK .  RPMB-GEN @ .', '-1 -1 3', 'SV-WRITE-BLK encrypts + advances RPMB gen (1->3)');
  await say('0 BLK-OUT SV-READ-BLK .  BLK-OUT BLK-A 1000 EQUAL? .', '-1 -1', 'SV-READ-BLK block 0 authenticates & matches plaintext');
  await say('1 BLK-OUT SV-READ-BLK .  BLK-OUT BLK-B 1000 EQUAL? .', '-1 -1', 'SV-READ-BLK block 1 authenticates & matches plaintext');

  // 3. Save snapshot at gen=3, write block 0 again (gen=4)
  await say('SNAP-SAVE  BLK-A 1000 99 FILL-PAT  0 BLK-A SV-WRITE-BLK .  RPMB-GEN @ .', '-1 4', 'write at gen=4 updates RPMB Merkle root');

  // 4. Tamper test A: 1-bit ciphertext flip inside block 0 -> GCM-OPEN MUST reject!
  await say('80 FLIP-DISK  0 BLK-OUT SV-READ-BLK .  80 FLIP-DISK', '0', '1-bit ciphertext flip rejected by ARMv8 CE AES-GCM');

  // 5. Tamper test B: 1-bit GCM auth tag flip -> GCM-OPEN MUST reject!
  await say('1015 FLIP-DISK  0 BLK-OUT SV-READ-BLK .  1015 FLIP-DISK', '0', '1-bit GCM tag flip rejected');

  // 6. Tamper test C: swap valid block 0 and valid block 1 -> AAD blk_idx mismatch MUST reject!
  await say('SWAP-0-1  0 BLK-OUT SV-READ-BLK .  1 BLK-OUT SV-READ-BLK .  SWAP-0-1', '0 0', 'swapping valid blocks 0 and 1 rejected by AAD blk_idx');

  // 7. Lock & verify wrong PIN triggers Gatekeeper throttle (0x7530 = 30000 ms)
  await say('SV-LOCK  TEST-UNLK-BAD .  SV-OPEN @ .', '7530 0', 'wrong PIN returns Gatekeeper hardware throttle ms & stays locked');

  // 8. Right PIN remounts cleanly and reads gen=4 data
  await say('TEST-UNLK-OK .  SV-OPEN @ .  0 BLK-OUT SV-READ-BLK .  BLK-OUT BLK-A 1000 EQUAL? .', '0 -1 -1 -1', 'right PIN mounts via Gatekeeper+Keymaster & reads gen=4');

  // 9. Offline snapshot rollback attack: restore valid gen=3 disk image while RPMB is at gen=4!
  await say('SV-LOCK  SNAP-LOAD  TEST-UNLK-OK .  SV-OPEN @ .', '-3 0', 'anti-rollback: valid gen=3 snapshot REJECTED against RPMB gen=4');

  q.kill();
  process.exit(failed);
})();
