#!/usr/bin/env node
// test/armseal.js: ARM64 QEMU verification of forth/armseal.fth (4 KiB L3 W^X MMU SEAL).
// Verifies RO+RX code enforcement, RW+NX execution fault, unmapped stack guard pages,
// REPLACE lockout, and SEAL-TABLES self-protection. Run ./build.sh first.
const { spawn, execFileSync } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/../forth');
const out = '../build/seal-', sleep = ms => new Promise(r => setTimeout(r, ms));
const own = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
fs.mkdirSync('../build', { recursive: true });

const harness = `HEX
0 VP !
\\ Minimal REPLACE matching remote.fth (threaded words)
: REPLACE ( new old -- ) SWAP OVER !  0 SWAP 4 + ! ;
: OLD-FN 1111 ;
: NEW-FN 2222 ;

\\ Place a pure code word on its own 4 KiB page for SEAL-RANGE testing
HERE FFF + -1000 AND DUP DP ! CONSTANT SEAL-PAGE
: SEAL-DEMO ( -- n ) 1234 ;
HERE FFF + -1000 AND DP !

\\ Place a native code stub on its own 4 KiB page for RW+NX instruction-abort testing
HERE FFF + -1000 AND DUP DP ! CONSTANT NX-PAGE
\\ mov w22, #7; ret  (valid machine code that will fault once page is marked PXN=1)
CODE NX-FN B81FCEF6 528000F6 ;
HERE FFF + -1000 AND DP !

: TRY-WRITE ( a -- caught? ) >R 0 R> ['] ! CATCH IF 2DROP -1 ELSE 0 THEN ;
: TRY-READ  ( a -- caught? ) ['] @ CATCH IF DROP -1 ELSE DROP 0 THEN ;
: TRY-EXEC  ( xt -- caught? ) CATCH IF -1 ELSE 0 THEN ;
: TRY-REPL  ( -- caught? ) ['] NEW-FN ['] OLD-FN ['] REPLACE CATCH IF 2DROP -1 ELSE 0 THEN ;
`;

fs.writeFileSync(out + 'h.fth', harness);

execFileSync('node', ['../tools/cross.js', out + 'forth',
  ...'core.fth boot.fth arm64.fth lang.fth virt.fth console.fth trap.fth'.split(' '),
  out + 'h.fth', 'armseal.fth', 'start.fth'],
  { stdio: 'inherit' });
const vm = Buffer.alloc(4096); fs.readFileSync('../build/bootvm64').copy(vm);
fs.writeFileSync(out + 'img', Buffer.concat([vm, fs.readFileSync(out + 'forth')]));

const q = spawn('qemu-system-aarch64', ['-M', 'virt,gic-version=2', '-m', '128',
  ...(own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53', '-accel', 'tcg']),
  '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio',
  '-kernel', out + 'img'], { timeout: 60000 });
let got = '', failed = 0;
q.stdout.on('data', d => got += d); q.stderr.on('data', d => process.stderr.write(d));

(async () => {
  for (const end = Date.now() + 5000; Date.now() < end && !got.includes('\n'); await sleep(30));
  await sleep(150);
  const say = async (line, check, label) => {
    const n = got.length, t0 = Date.now();
    q.stdin.write(line + '\r');
    for (const end = Date.now() + 5000; Date.now() < end && !/ ok\r\n/.test(got.slice(n + line.length)); await sleep(10));
    await sleep(15);
    const r = got.slice(n).replace(/\r/g, '').replace(line, '').replace(/ ok\n$/, '').trim();
    const ok = check instanceof RegExp ? check.test(r) : r === check;
    failed |= !ok;
    console.log(ok ? 'ok  ' : 'FAIL', `armseal: ${label || line} (${Date.now() - t0} ms)` + (ok ? '' : `\n  got:  ${r}\n  want: ${check}`));
  };

  await say('HEX', '', 'switch to HEX');
  await say('SEAL-DEMO . NX-FN .', '1234 7', 'code pages execute before ARM-SEAL');
  await say('ARM-SEAL  SEAL-PAGE 1000 SEAL-RANGE  NX-PAGE 1000 SEAL-NX  ARM-SEALED @ .', '-1', 'ARM-SEAL + SEAL-RANGE + SEAL-NX succeed');
  await say('SEAL-DEMO .', '1234', 'sealed RO+RX code executes cleanly');
  await say('SEAL-PAGE @ 0= 0= .', '-1', 'sealed RO+RX code reads cleanly');
  await say('SEAL-PAGE TRY-WRITE .', /CPU fault: write to[\s\S]*-1/, 'write to sealed code page faults and is caught');
  await say('-1000 TRY-WRITE .', /CPU fault: write to[\s\S]*-1/, 'write to VM (bootvm64) page faults and is caught');
  await say('0 TRY-WRITE .', /CPU fault: write to[\s\S]*-1/, 'write to core.fth page faults and is caught');
  await say('10B000 TRY-WRITE .', /CPU fault: write to[\s\S]*-1/, 'write to VECTORS page faults and is caught');
  await say('E0000 TRY-READ .', /(Stack overflow|CPU fault: read of)[\s\S]*-1/, 'access to unmapped data stack guard page faults');
  await say('F1000 TRY-READ .', /(Stack overflow|CPU fault: read of)[\s\S]*-1/, 'access to unmapped return stack guard page faults');
  await say('5A5A NX-PAGE 800 + !  NX-PAGE 800 + @ .', '5A5A', 'write to RW+NX data page still succeeds');
  await say("' NX-FN TRY-EXEC .", /CPU fault[\s\S]*-1/, 'execute on RW+NX page faults (PXN=1)');
  await say('TRY-REPL . OLD-FN .', /sealed: REPLACE disabled[\s\S]*-1 1111/, 'REPLACE is disabled once sealed');
  await say('SEAL-TABLES  SEAL-POOL TRY-WRITE .', /CPU fault: write to[\s\S]*-1/, 'SEAL-TABLES marks page tables RO+NX');

  q.kill();
  process.exit(failed);
})();
