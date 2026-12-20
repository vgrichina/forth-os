#!/usr/bin/env node
// node test/matmul.js [a53|real]: forth/matmul.fth on QEMU's board with 4 cores, after ./build.sh, against plain Forth: largest
// numbers, odd sizes, 1 to 4 cores; then every vector instruction of the kernel is made wrong once, which must show.
// It says nothing about speed: for that there is build/live/kernel/bench.fth, on the phone.
const { spawn, execFileSync } = require('child_process'), fs = require('fs');
process.chdir(__dirname + '/../forth');
const out = '../build/matmul-', real = process.argv[2] === 'real', sleep = ms => new Promise(r => setTimeout(r, ms));
fs.mkdirSync('../build', { recursive: true });
fs.writeFileSync(out + 'a.fth', `: HOT? 0 ;\n${fs.readFileSync('remote.fth', 'latin1').match(/^: REPLACE[^]*?THEN ;$/m)[0]}\n0 VP !\nNATIVE-ON\n`);
fs.writeFileSync(out + 'b.fth', `CODE CPU-ON B84046E1 2A1603E2 D2800003 52800060 72B88000 D4000002 2A0003F6 ;
: PSCI-ON CPU-ON 0= ;
' PSCI-ON STARTER !
HEX
`);
fs.writeFileSync(out + 'c.fth', `HEX
NATIVE-ON
1000000 CONSTANT TW  1100000 CONSTANT TX  1200000 CONSTANT TPW  1300000 CONSTANT TPX  1400000 CONSTANT TOUT
VARIABLE SEED  VARIABLE TROWS  VARIABLE TCOLS  VARIABLE TSTEPS  VARIABLE BADS  VARIABLE LIMIT
: RND      ( -- n ) SEED @ 41C64E6D * 3039 + DUP SEED !  10 RSHIFT 7FFF AND ;
: ANY      ( limit -- n ) DUP 2* 1+ RND SWAP /MOD DROP SWAP - ;
\\ kinds: 0 any number, 1 all 127, 2 all -127, 3 127 or -127, 4 127 and -127 by turns
: NUMBER   ( limit kind -- n )
  DUP 0= IF DROP ANY EXIT THEN  DUP 1 = IF DROP EXIT THEN  DUP 2 = IF DROP NEGATE EXIT THEN
  3 = IF RND 100 AND IF NEGATE THEN ELSE SEED @ 1 XOR DUP SEED ! 1 AND IF NEGATE THEN THEN ;
: PUT      ( a n limit kind -- ) ROT FOR >R 2DUP R@ NUMBER >R OVER R> SWAP R> SWAP >R R@ C! R> ROT 1+ ROT ROT NEXT 2DROP DROP ;
`.replace(/: PUT.*\n/, `VARIABLE TKIND
: PUT      ( a n limit kind -- ) TKIND ! LIMIT !  FOR LIMIT @ TKIND @ NUMBER OVER C! 1+ NEXT DROP ;
`) + `: S8@      ( a -- n ) C@ DUP 7F > IF 100 - THEN ;
: PLAIN    ( step row -- n )
  TCOLS @ * TW + SWAP TCOLS @ * TX +  0  TCOLS @ FOR >R  OVER R> R@ SWAP >R 1- + S8@  OVER R> R@ SWAP >R 1- + S8@ *  R> +  NEXT NIP NIP ;
: STRIDE4  TROWS @ 3 + -4 AND 4 * 10 + ;
: OUT-OF   ( step row -- a ) 4 * SWAP STRIDE4 * + TOUT + ;
: STEPS4   TSTEPS @ 3 + -4 AND ;
: GUARDS   ( -- a b c )              \\ what is just behind the results and the packed
  STEPS4 STRIDE4 * TOUT +  TROWS @ TCOLS @ WEIGHTS-SIZE TPW +  TSTEPS @ TCOLS @ STEPS-SIZE TPX + ;
: COMPARE  ( -- )
  GUARDS @ ROT @ ROT @ AND AND 5A5A5A5A = 0= IF 1 BADS +! ." written too far " THEN
  TSTEPS @ FOR TROWS @ FOR  R> R@ OVER >R 1- SWAP 1-
    2DUP PLAIN ROT ROT OUT-OF @ = 0= IF 1 BADS +! THEN NEXT NEXT ;
: PACK-ALL ( -- )
  GUARDS 5A5A5A5A SWAP ! 5A5A5A5A SWAP ! 5A5A5A5A SWAP !
  TW TROWS @ TCOLS @ TPW PACK-WEIGHTS  TX TCOLS @ TSTEPS @ TCOLS @ TPX PACK-STEPS ;
: GO       ( -- ) TPX TSTEPS @ TPW TOUT STRIDE4 MULTIPLY ;
: FILL-IN  ( limit kindw kindx -- )
  >R >R >R TW TROWS @ TCOLS @ * R> R> PUT  TX TSTEPS @ TCOLS @ * 7F R> PUT ;
: PERIODS  ( -- )  TROWS @ 3 + 2 RSHIFT FOR TPW R@ + F + C@ . NEXT ;
: SIZE     ( rows cols steps -- ) TSTEPS ! TCOLS ! TROWS ! ;
: GO4      ( -- ) TPW TW >4BITS  1500000 ROOM4 !  TPX TSTEPS @ TW TOUT STRIDE4 MULTIPLY ;
: KINDS4   ( -- )                    \\ again with 4 bits. The weights are compared with, so they come back
  5 FOR 5 FOR 7 R> R@ OVER >R 1- SWAP 1- FILL-IN PACK-ALL  TW 1600000 TROWS @ TCOLS @ * MOVE  GO4
    1600000 TW TROWS @ TCOLS @ * MOVE COMPARE NEXT NEXT ;
: TRY      ( limit -- )              \\ all kinds of weights and steps
  5 FOR 5 FOR DUP R> R@ OVER >R 1- SWAP 1- FILL-IN PACK-ALL GO COMPARE NEXT NEXT DROP ;
: KINDS    ( -- ) 7F TRY 40 TRY 20 TRY 10 TRY 8 TRY KINDS4 ;   \\ the largest for each period
: VERDICT  BADS @ . 0 BADS ! ;
\\ --- wrong instructions: one bit of the result's register, in each that is a vector instruction or a load ---
VARIABLE KERNEL
: ONCE     ( -- ) NEON-ON TPX TPW NUMBERS TOUT STRIDE4 4 TCOLS @ 6 RSHIFT TSTEPS @ 2 RSHIFT TPW NUMBERS KERNEL @ EXECUTE ;
: VECTOR?  ( instruction -- f )      \\ data processing with vectors; LDR X, LDR D
  DUP E000000 AND E000000 = SWAP  DUP FFC00000 AND F9400000 = SWAP FFC00000 AND FD400000 = OR OR ;
: SPOIL    ( a bit -- ) OVER @ XOR OVER ! DUP 4 + SYNC ;
: EACH     ( xt n -- missed tried )  \\ n instructions
  SWAP KERNEL !  0 0 ROT FOR
    KERNEL @ R@ 1- 4 * + DUP @ VECTOR? IF
      TOUT STEPS4 STRIDE4 * ERASE  DUP 1 SPOIL ONCE 1 SPOIL  1+  BADS @ >R 0 BADS ! COMPARE BADS @ 0= IF SWAP 1+ SWAP THEN R> BADS !
    ELSE DROP THEN NEXT ;
NATIVE-OFF
`);
execFileSync('node', ['../tools/cross.js', out + 'forth', ...'core.fth boot.fth arm64.fth lang.fth virt.fth console.fth trap.fth stitch64.fth stitch.fth'.split(' '), out + 'a.fth', 'cores.fth', out + 'b.fth', 'matmul.fth', out + 'c.fth', 'start.fth'], { stdio: 'inherit' });
const vm = Buffer.alloc(4096); fs.readFileSync('../build/bootvm64').copy(vm); fs.writeFileSync(out + 'img', Buffer.concat([vm, fs.readFileSync(out + 'forth')]));
const q = spawn('qemu-system-aarch64', ['-M', 'virt,gic-version=2', '-m', '256', '-smp', '4', ...(real ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53', '-accel', 'tcg,thread=multi']), '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio', '-kernel', out + 'img'], { timeout: 900000 });
let got = '', failed = 0; q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d);
(async () => {
  while (!got.includes('\n')) await sleep(50); await sleep(300);
  const say = async (line, want, what, ms = 400000) => { const n = got.length; q.stdin.write(line + '\r');
    for (const end = Date.now() + ms; Date.now() < end && !/ ok\r\n|\?\r\n|\^C|fault/.test(got.slice(n + line.length)); await sleep(10)); await sleep(20);
    const r = got.slice(n).replace(/\r/g, '').replace(line, '').replace(/ ok\n/, '').trim(), ok = want instanceof RegExp ? want.test(r) : r === want;
    failed |= !ok; if (what || !ok) console.log(ok ? 'ok  ' : 'FAIL', 'matmul:', what || line, ok && !(want instanceof RegExp) ? '' : '-> ' + r); return r; };
  await say('DECIMAL 1 SEED ! : SZ SIZE KINDS VERDICT ;', '');
  for (const [r, c, s] of [[1, 1, 1], [3, 15, 2], [4, 32, 4], [5, 33, 5], [8, 64, 12], [37, 100, 22]]) await say(`${r} ${c} ${s} SZ`, '0', `${r} x ${c}, ${s} steps, one core: 150 kinds of numbers`);
  // the limit: 65 + 65 + 64 + 64 = 258 in a lane may wait for 2 turns, 259 may not
  await say('4 32 4 SIZE 65 1 1 FILL-IN TW 32 ERASE TW 8 65 1 PUT TW 8 + 8 64 2 PUT TW 16 + 8 65 1 PUT TW 24 + 8 64 1 PUT TW 32 + 96 0 1 PUT PACK-ALL PERIODS GO COMPARE VERDICT', '2 0', '258 in a lane: period 2');
  await say('66 TW 16 + C! PACK-ALL PERIODS GO COMPARE VERDICT', '1 0', '259: period 1');
  // -8 is the lowest of 4 bits: 32 * 8 * 127 in a lane, the most for period 16; first with 8 bits, then with 4, which packs over the plain ones
  for (const [kind, x] of [[1, 127], [2, -127]]) await say(`8 256 8 SIZE 8 2 ${kind} FILL-IN PACK-ALL PERIODS GO COMPARE VERDICT HEX TW 1600000 800 MOVE GO4 1600000 TW 800 MOVE DECIMAL COMPARE VERDICT`, '16 16 0 0', `all -8 times ${x}, 8 bits and 4: period 16`);
  for (let n = 1; n < 4; n++) { await say(`${n} CORE-ON .`, '-1');
    await say('37 100 22 SZ', '0', `${n + 1} cores`);
    await say('3000 L1-BYTES ! 2000 L2-BYTES ! 61 200 45 SZ 20480 L1-BYTES ! 65536 L2-BYTES !', '0', `${n + 1} cores, small blocks`); }
  await say('512 640 24 SIZE 127 0 0 FILL-IN PACK-ALL GO COMPARE VERDICT PERIODS', /^0 (1 ?)+$/, 'a larger one');
  // needs two groups of steps and some turns, so that what is loaded ahead counts
  await say('4 128 8 SIZE 32 0 0 FILL-IN PACK-ALL PERIODS HEX', '4');
  const n = name => fs.readFileSync('matmul.fth', 'latin1').match(RegExp(`CODE ${name}\\n([^;]*);`))[1].trim().split(/\s+/).length.toString(16).toUpperCase();
  for (const k of ['4X4']) await say(`' ${k} ${n(k)} EACH SWAP DECIMAL . . HEX`, /^0 1\d\d$/, `${k}: how many wrong instructions did not show, of how many`);
  await say('GO COMPARE VERDICT', '0', 'and right again');
  q.kill(); process.exit(failed);
})();
