#!/usr/bin/env node
// Regression tests for secondary-core EL0 execution (BOX-CORE / RUN-SLICE / ONCE / OUT) in forth/inside.fth.
// Runs on QEMU ARM64 (build/virt.img).
const { spawn } = require('child_process');
const sleep = ms => new Promise(r => setTimeout(r, ms));
process.chdir(__dirname + '/..');

let passed = 0, failed = 0;
function check(ok, name, detail = '') {
  if (ok) passed++; else failed++;
  console.log((ok ? 'ok   ' : 'FAIL ') + name + (detail ? ' ' + detail : ''));
}

async function main() {
  const cpu = process.env.TCG || process.platform !== 'darwin' || process.arch !== 'arm64'
    ? ['-cpu', 'cortex-a53'] : ['-cpu', 'host', '-accel', 'hvf'];
  const q = spawn('qemu-system-aarch64', [
    '-M', 'virt', '-m', '512', ...cpu,
    '-kernel', process.env.VIRT_IMG || 'build/virt.img',
    '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio',
  ]);
  let got = '', exited = false;
  q.on('close', () => { exited = true; });
  q.stdout.on('data', d => got += d);
  q.stderr.on('data', d => got += d);

  async function run(cmd, want, name) {
    const parts = cmd.split('\n');
    for (const [j, part] of parts.entries()) {
      const prompt = j + 1 === parts.length ? / ok\r\n$/ : / (?:ok|\.\.)\r\n$/;
      got = '';
      q.stdin.write(part + '\r');
      const t = Date.now();
      while (!prompt.test(got) && !exited && Date.now() - t < 30000) {
        await sleep(2);
        if (/ \?( line \S+ )?\r\n$|fault.*\r\n$/.test(got)) {
          const len = got.length;
          await sleep(100);
          if (len === got.length && !prompt.test(got)) break;
        }
      }
      if (!prompt.test(got)) break;
    }
    const s = got.replace(parts.at(-1), '').replace(/\r/g, '').replace(/ ok\n$/, '').trim();
    if (want !== undefined) {
      const ok = typeof want === 'string' ? s === want : want.test(s);
      if (!ok || name) check(ok, name || cmd.slice(0, 70), ok ? '' : '-> ' + JSON.stringify(s.slice(-200)));
      if (!ok && !name) throw Error('setup failed: ' + cmd + ' -> ' + s);
    }
    return s;
  }

  try {
    while (!got.includes('\n') && !exited) await sleep(5);
    await sleep(200);

    // 1. RUN starts with mrs x0, vbar_el1 (D538C000) as expected by test/isolate.js
    await run(
      "HEX : RUN-IS ( -- code ) ['] RUN-INSIDE BEGIN 4 - DUP 8 + @ FFFFFF3F AND 4E555203 = UNTIL 4 + @ 4 + ; RUN-IS @ U.",
      'D538C000',
      'RUN starts with mrs x0, vbar_el1 (D538C000)'
    );

    // Helper to locate hidden variables inside forth/inside.fth between BOX-CORE and RUN-INSIDE
    await run(`HEX
S" BOX-CORE" FIND CONSTANT H-START
S" RUN-INSIDE" FIND CONSTANT H-END
VARIABLE H-A  VARIABLE H-U
: H-MATCH? ( hdr -- f )
  DUP 8 + C@ 3F AND H-U @ = 0= IF DROP 0 EXIT THEN
  9 + H-A @ H-U @ SAME? ;
: FIND-HIDDEN ( a u -- addr )
  H-U ! H-A !
  H-START BEGIN DUP H-END U< WHILE
    DUP H-MATCH? IF 4 + @ EXECUTE EXIT THEN
    4 +
  REPEAT DROP 0 ;
S" 'ON-CORE" FIND-HIDDEN CONSTANT P-ON-CORE
S" 'DONE?" FIND-HIDDEN CONSTANT P-DONE
S" 'RUNS?" FIND-HIDDEN CONSTANT P-RUNS
S" 'PAUSED" FIND-HIDDEN CONSTANT P-PAUSED
S" OTHER-BUSY" FIND-HIDDEN CONSTANT P-BUSY
P-ON-CORE 0= 0= P-DONE 0= 0= AND P-RUNS 0= 0= AND P-PAUSED 0= 0= AND P-BUSY 0= 0= AND .`,
      '-1',
      'found secondary-core hooks in inside.fth'
    );

    // Simulated secondary core harness:
    // - SIM-ON-CORE runs RUN-ON-OTHER synchronously, then leaves SIM-POLLS pending so WAIT-OTHER
    //   exercises either the short spin or the PAUSE loop.
    // - SIM-PAUSE simulates another Core 0 task holding the CPU (or throwing Ctrl-C) while Core 4 ran.
    await run(`HEX
VARIABLE SIM-PAUSED  0 SIM-PAUSED !
VARIABLE SIM-POLLS   0 SIM-POLLS !
VARIABLE SIM-CALLS   0 SIM-CALLS !
VARIABLE SIM-PCOUNT  0 SIM-PCOUNT !
VARIABLE SIM-STALL   0 SIM-STALL !
VARIABLE SIM-THROW   0 SIM-THROW !
VARIABLE OLD-PAUSE   'PAUSE @ OLD-PAUSE !
: SIM-RUNS? ( core -- f ) 1 = ;
: SIM-PAUSED-ADDR ( -- a ) SIM-PAUSED ;
: SIM-DONE? ( core -- f ) DROP SIM-POLLS @ DUP IF 1- SIM-POLLS ! 0 ELSE DROP -1 THEN ;
VARIABLE SIM-INIT-POLLS  0 SIM-INIT-POLLS !
: SIM-ON-CORE ( xt core -- )
  1 SIM-CALLS +!
  SWAP EXECUTE
  SIM-INIT-POLLS @ SIM-POLLS ! ;
: BUSY-MS ( ms -- ) TICKS >R HZ 3E8 / * BEGIN TICKS R@ - OVER U< WHILE REPEAT DROP R> DROP ;
: SIM-PAUSE ( -- )
  P-BUSY @ IF
    1 SIM-PCOUNT +!
    SIM-STALL @ ?DUP IF BUSY-MS THEN
    SIM-THROW @ ?DUP IF 0 SIM-THROW ! THROW THEN
    0 SIM-POLLS !
  THEN
  OLD-PAUSE @ EXECUTE ;
' SIM-ON-CORE P-ON-CORE !
' SIM-DONE? P-DONE !
' SIM-RUNS? P-RUNS !
' SIM-PAUSED-ADDR P-PAUSED !
' SIM-PAUSE 'PAUSE !
1 BOX-CORE !`, '');

    // 2. Fast exit (< 0x200 polls) completes in WAIT-OTHER spin without calling PAUSE
    await run(`HEX
VARIABLE X  MOULD COPY-INSIDE X !
0 SIM-CALLS !  0 SIM-PCOUNT !  0 SIM-STALL !  5 SIM-INIT-POLLS !
S" 1 2 + ." X @ TELL-INSIDE DROP
64 X @ RUN-INSIDE .  SIM-CALLS @ 0 > .  SIM-PCOUNT @ .  X @ KILL-INSIDE`,
      '3 1 -1 0',
      'fast Core 4 exits finish in WAIT-OTHER spin without triggering Core 0 PAUSE'
    );

    // 3. Core 0 PAUSE stall (80 ms) must NOT be billed to I-BUSY and kill a box with 50 ms LIMIT-INSIDE!
    await run(`HEX
MOULD COPY-INSIDE X !
32 X @ LIMIT-INSIDE
0 SIM-CALLS !  0 SIM-PCOUNT !  50 SIM-STALL !  205 SIM-INIT-POLLS !
S" 7 8 + ." X @ TELL-INSIDE DROP
: RUN-DONE BEGIN 64 X @ RUN-INSIDE DUP 0= WHILE DROP REPEAT ;
RUN-DONE .  SIM-PCOUNT @ 0 > .  X @ 428 + @ 32 HZ 3E8 / * U< .  X @ KILL-INSIDE`,
      'F 1 -1 -1',
      'Core 0 PAUSE stall (80 ms) is not billed to I-BUSY and does not kill a 50 ms-limited box'
    );

    // 4. Real CPU time on secondary core IS still billed to I-BUSY and enforces LIMIT-INSIDE
    await run(`HEX
MOULD COPY-INSIDE X !
32 X @ LIMIT-INSIDE
0 SIM-CALLS !  0 SIM-PCOUNT !  0 SIM-STALL !  0 SIM-INIT-POLLS !
S" : L BEGIN AGAIN ; L" X @ TELL-INSIDE DROP
3E8 X @ RUN-INSIDE .  X @ 41C + @ .  SIM-CALLS @ 5 > .  X @ KILL-INSIDE`,
      '3 1 -1',
      'real secondary-core CPU time still enforces LIMIT-INSIDE (dies with why=1)'
    );

    // 5. Throw inside PAUSE during WAIT-OTHER waits for DONE? to finish, clears OTHER-BUSY, and leaves BOX-CORE usable
    await run(`HEX
MOULD COPY-INSIDE X !
0 SIM-CALLS !  0 SIM-PCOUNT !  0 SIM-STALL !  205 SIM-INIT-POLLS !  -99 SIM-THROW !
S" 1 1 + ." X @ TELL-INSIDE DROP
: TRY5 64 X @ ['] RUN-INSIDE CATCH NIP NIP ;
TRY5 .  SIM-POLLS @ .  P-BUSY @ .  X @ KILL-INSIDE`,
      '-99 0 0',
      'throw during WAIT-OTHER drains DONE? and clears OTHER-BUSY'
    );
    await run(`HEX
MOULD COPY-INSIDE X !
0 SIM-CALLS !  0 SIM-STALL !  0 SIM-INIT-POLLS !
S" 4 5 + ." X @ TELL-INSIDE DROP
64 X @ RUN-INSIDE .  SIM-CALLS @ 0 > .  X @ KILL-INSIDE`,
      '9 1 -1',
      'BOX-CORE remains usable after WAIT-OTHER throw recovery'
    );

    // Restore clean host state
    await run('0 BOX-CORE !  OLD-PAUSE @ \'PAUSE !', '');
  } finally {
    q.kill('SIGKILL');
  }

  console.log(`${passed} passed, ${failed} failed`);
  process.exit(failed ? 1 : 0);
}

main().catch(e => { console.error(e); process.exit(1); });
