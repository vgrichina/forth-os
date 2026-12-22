#!/usr/bin/env node
// node test/cores.js [cores]: forth/cores.fth on QEMU's board, after ./build.sh. PSCI stands in for what starts a core on the
// phone. First on an emulated Cortex-A53, then, on a Mac with ARM, on its real cores, which reorder memory as a phone does.
require('./ends');
const { spawn, execFileSync } = require('child_process'), fs = require('fs');
process.chdir(__dirname + '/../forth');
const only = process.argv.slice(2), sleep = ms => new Promise(r => setTimeout(r, ms));
// What the board lacks: a temperature, REPLACE of remote.fth, and the starter
// ( mpidr entry -- result ) ldr w1,[x23],#4; mov w2,w22; mov x3,#0; mov w0,#C4000003; hvc #0; mov w22,w0
fs.mkdirSync('../build', { recursive: true });
fs.writeFileSync('../build/cores-a.fth', `VARIABLE FEVER 0 FEVER !\n: HOT? FEVER @ ;\n${fs.readFileSync('remote.fth', 'latin1').match(/^: REPLACE[^]*?THEN ;$/m)[0]}\n0 VP !\nNATIVE-ON\n`);
fs.writeFileSync('../build/cores-b.fth', `CODE CPU-ON B84046E1 2A1603E2 D2800003 52800060 72B88000 D4000002 2A0003F6 ;\n: PSCI-ON CPU-ON 0= ;\n' PSCI-ON STARTER !\nHEX\n`);
execFileSync('node', ['../tools/cross.js', '../build/cores.forth', ...'core.fth boot.fth arm64.fth lang.fth virt.fth console.fth trap.fth stitch64.fth stitch.fth ../build/cores-a.fth cores.fth ../build/cores-b.fth ../demos/race.fth start.fth'.split(' ')]);
process.chdir('..');
const vm = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(vm);
fs.writeFileSync('build/cores.img', Buffer.concat([vm, fs.readFileSync('build/cores.forth')]));

async function run(kind, cpu) {
  const q = spawn('qemu-system-aarch64', ['-M', 'virt,gic-version=2', '-smp', '6', ...cpu, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio', '-kernel', 'build/cores.img'], { timeout: 110000 });
  let got = '', failed = 0; q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d);
  const say = async (line, want, what, ms = 8000) => {
    const n = got.length; q.stdin.write(line + '\r');
    for (const end = Date.now() + ms; Date.now() < end && !/ (ok|\.\.)\r\n|\?\r\n|\^C|fault\r\n/.test(got.slice(n + line.length)); await sleep(2));
    await sleep(10);
    const r = got.slice(n).replace(/\r/g, '').replace(line, '').replace(/ (ok|\.\.)\n/, '').trim().replace(/ +\n/g, '\n');
    const ok = want === undefined || (want instanceof RegExp ? want.test(r) : r === want); failed |= !ok;
    if (what || !ok) console.log(ok ? 'ok  ' : 'FAIL', `cores ${kind}:`, what || line, ok && !(want instanceof RegExp) ? '' : '-> ' + r, ok ? '' : `(wanted ${want})`);
  };
  while (!got.includes('\n')) await sleep(20); await sleep(100);
  await say('HEX 41800000 PHYS PICTURE ! CA8 LINE-BYTES ! VARIABLE SEEN 18 ALLOT VARIABLE N', '');
  await say(': J DUP 4 * SEEN + 1 SWAP +! DROP ; : S. 6 0 BEGIN 2DUP > WHILE DUP 4 * SEEN + @ . 1+ REPEAT 2DROP ; SEEN 18 ERASE', '');
  await say("' J 2 ON-CORE ' J EVERYWHERE 2 STOP-CORE S.", '1 0 1 0 0 0', 'with the cores off, core 0 does the jobs');
  await say('0 CORE-ON . 6 CORE-ON . 1 CORE-ON . 1 CORE-ON . 1 DONE? . 2 DONE? . #UP .', '0 0 -1 -1 -1 -1 1', 'a core starts, and starting it twice does nothing');
  await say("SEEN 18 ERASE ' J 1 ON-CORE 1 WAIT-CORE S.", '0 1 0 0 0 0', 'a job runs there');
  await say('2 CORE-ON . 3 CORE-ON . 4 CORE-ON . 5 CORE-ON . .CORES', /^-1 -1 -1 -1 core 1 idle\ncore 2 idle\ncore 3 idle\ncore 4 idle\ncore 5 idle$/, 'all start');
  await say(": MANY 2710 FOR ['] J EVERYWHERE NEXT ; SEEN 18 ERASE MANY S.", '2710 2710 2710 2710 2710 2710', '10000 times EVERYWHERE, none lost', 40000);
  // a million pieces, each marked once by whoever took it
  await say('42000000 PHYS CONSTANT MARKS : TAKE-ALL DROP BEGIN N CLAIM DUP F4240 < WHILE MARKS + DUP C@ 1+ SWAP C! REPEAT DROP ;', '');
  await say(": BAD-MARKS 0 F4240 FOR MARKS R@ 1- + C@ 1 = 0= IF 1+ THEN NEXT ; MARKS F4240 ERASE 0 N ! ' TAKE-ALL EVERYWHERE BAD-MARKS . N @ .", 'F4246'.replace(/^/, '0 '), 'a million CLAIMs, none twice', 40000);
  await say('RACE', /ms alone/, 'Mandelbrot', 60000); await say('BY-ONE SUM-OF N ! 41800000 PHYS CA8 780 * ERASE BY-ALL SUM-OF N @ = .', '-1', 'and the same picture', 60000);
  // new code where old was: changed by REPLACE, and forgotten with another word loaded at the same address
  await say(': K1 DROP 1111 N ! ; : K2 DROP 2222 N ! ; : K3 DROP 3333 N ! ; : CALLS-K DUP K1 DROP ; : T N @ . ;', '');
  await say(": SWAPS 3E8 FOR ['] K2 ['] K1 REPLACE ['] K1 3 ON-CORE 3 WAIT-CORE N @ 2222 = 0= IF 1 . THEN ['] K3 ['] K1 REPLACE ['] K1 3 ON-CORE 3 WAIT-CORE N @ 3333 = 0= IF 2 . THEN NEXT ; SWAPS", '', 'REPLACE between two jobs, 2000 times', 30000);
  await say("HERE LATEST @ : K4 DROP 4444 N ! ; ' K4 3 ON-CORE 3 WAIT-CORE T LATEST ! DP ! : K4 DROP 5555 N ! ; ' K4 3 ON-CORE 3 WAIT-CORE T", '4444 5555', 'other words at the same address');
  // what goes wrong in a job
  await say(": BAD-JOB DROP 60000000 @ N ! ; ' BAD-JOB 2 ON-CORE 2 WAIT-CORE .CORES", kind === 'a53' ? /core 2 idle, last job: fault 960000\S+ at \S+ address 60000000/ : undefined, kind === 'a53' && 'a fault ends the job');
  await say("CODE BREAK-IT 00000000 ; : J2 BREAK-IT ; ' J2 2 ON-CORE 2 WAIT-CORE .CORES", /core 2 idle, last job: fault 2000000/);
  await say("SEEN 18 ERASE ' J 2 ON-CORE 2 WAIT-CORE .CORES S.", /core 2 idle\n[^]*0 0 1 0 0 0$/, 'and the core goes on');
  // a busy core, stopping
  await say(": SLOW DROP 20000000 BEGIN 1- DUP 0= UNTIL DROP 77 N ! ; 0 N ! SEEN 18 ERASE ' SLOW 4 ON-CORE 4 DONE? . ' J 4 ON-CORE N @ . 4 WAIT-CORE S.", '0 77 0 0 0 0 1 0', 'ON-CORE waits for a busy core', 20000);
  await say(": ENDLESS DROP BEGIN 1 N +! AGAIN ; ' ENDLESS 4 ON-CORE A MS N @ A MS N @ = . 4 STOP-CORE 4 DONE? . N @ 64 MS N @ = . .CORES", /^0 -1 -1 [^]*core 4 idle, last job stopped\n/, 'STOP-CORE ends an endless job');
  await say(": NOTHING DROP ; : STOPS 7D0 FOR ['] ENDLESS 4 ON-CORE 4 STOP-CORE ['] NOTHING 4 ON-CORE 4 STOP-CORE SEEN 10 + @ ['] J 4 ON-CORE 4 WAIT-CORE SEEN 10 + @ SWAP - 1 = 0= IF 9 . THEN NEXT #UP . ; STOPS", '5', '6000 stops at any moment lose no core and no job', 40000);
  await say(": HALF DUP IF ENDLESS ELSE 0 60000000 ! THEN ; ' HALF EVERYWHERE", undefined, undefined, 3000); if (kind === 'a53') await say('BUSY? .', '0', 'an error here ends EVERYWHERE for all');
  q.stdin.write("' ENDLESS EVERYWHERE\r"); await sleep(500); const n = got.length; q.stdin.write('\x03'); while (!got.slice(n).includes('^C')) await sleep(20); await sleep(400); await say('BUSY? . #UP .', '0 5', 'so does Ctrl-C');
  // words that go while a job runs them
  await say("HERE LATEST @ : E2 ENDLESS ; ' E2 5 ON-CORE 12C MS 5 DONE? . LATEST ! DP ! 12C MS 5 DONE? .", '0 -1', 'a job whose word is forgotten is stopped');
  // heat
  await say("' ENDLESS 4 ON-CORE -1 FEVER ! 258 MS .CORES N @ 64 MS N @ = .", /core 4 busy\n[^]*paused: too hot\n-1$/, 'heat pauses a job');
  await say("SEEN 18 ERASE ' J 3 ON-CORE S.", '1 0 0 0 0 0'.replace('1 0 0 0', '0 0 0 1'), 'and core 0 does new ones');
  await say('0 FEVER ! 258 MS N @ 64 MS N @ = . -1 FEVER ! 258 MS 4 STOP-CORE 4 DONE? . 0 FEVER ! 258 MS', '0 -1', 'then it goes on, and can be stopped while paused');
  await say("SEEN 18 ERASE ' J EVERYWHERE S.", '1 1 1 1 1 1', 'all still there');
  q.kill(); return failed;
}
(async () => {
  const kinds = { a53: ['-cpu', 'cortex-a53', '-accel', 'tcg,thread=multi'], ...process.platform === 'darwin' && process.arch === 'arm64' ? { real: ['-cpu', 'host', '-accel', 'hvf'] } : {} };
  let bad = 0; for (const k in kinds) if (!only.length || only.includes(k)) bad |= await run(k, kinds[k]);
  process.exit(bad);
})();
