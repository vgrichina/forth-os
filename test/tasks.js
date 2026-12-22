#!/usr/bin/env node
// forth/tasks.fth on the emulated ARM and PC, and web-os/tasks.fth in the VM of JavaScript. Run ./build.sh first.
//   tasks.js [arm|x86|js ..]     without: all
require('./ends');
const { spawn } = require('child_process'), sleep = ms => new Promise(r => setTimeout(r, ms));
process.chdir(__dirname + '/..');
const CPU = { arm: ['qemu-system-aarch64', '-M', 'virt', '-cpu', 'cortex-a53', '-kernel', 'build/virt.img'], x86: ['qemu-system-i386', '-kernel', 'build/bootvm', '-initrd', 'build/forth.img'], js: ['node', 'vm/js.js', 'build/js.img'] };
let failed = 0;
async function test(cpu) {
  const [cmd, ...args] = CPU[cpu], js = cpu === 'js', BAD = { arm: '60000000 @ DROP', x86: '0 1FE000 !', js: '10000000 @ DROP' }[cpu], q = spawn(cmd, [...args, ...js ? [] : ['-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']], { timeout: 400000 });
  let got = ''; q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d);
  const wait = async (f, ms = 60000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(3)) if (f()) return true; return false; };
  const say = async (line, want, what, ms) => {
    const n = got.length; q.stdin.write(line + '\r'); await wait(() => / (ok|\.\.)\r\n|\?\r\n|\^C\r\n|(fault|overflow).*\r\n$/.test(got.slice(n + line.length)), ms); await sleep(20);
    const r = got.slice(n).replace(/\r/g, '').replace(line, '').replace(/ (ok|\.\.)\n/, '').trim().replace(/ +\n/g, '\n'), ok = want === undefined ? !/\?$/.test(r) : want instanceof RegExp ? want.test(r) : r === want;
    failed |= !ok; if (what || !ok) console.log(ok ? 'ok  ' : 'FAIL', `tasks ${cpu}:`, what || line, ok ? '' : `-> ${r} (wanted ${want})`); return r; };
  await wait(() => js ? /Esc|ok|forth-os/.test(got) : got.includes('\n')); await sleep(300); if (js) { q.stdin.write('\x1b'); await sleep(1500); }
  await say('HEX', '');
  // what both kinds can do
  await say('CREATE LOG 100 ALLOT VARIABLE LOG> 0 LOG> ! : L LOG LOG> @ + C! 1 LOG> +! ; : LOG. LOG LOG> @ TYPE 0 LOG> ! ;', '');
  await say('VARIABLE N0 VARIABLE N1', ''); await say(': A1 BASE @ 2 BASE ! PAUSE BASE @ 2 = IF 41 L THEN PAUSE DROP ; : LEVEL! SP@ N0 ! RP@ N1 ! ; : LEVEL? SP@ N0 @ = RP@ N1 @ = AND . ; LEVEL!', '');
  await say("' A1 S\" a\" RUN-TASK 0 > . BASE @ PAUSE PAUSE PAUSE BASE @ = . LOG.", '-1 -1 A', 'a task has its own BASE');
  await say(": B1 7 THROW ; : B2 ['] B1 CATCH 30 + L ; ' B2 S\" b\" RUN-TASK DROP LOG.", '7', 'and its own CATCH');
  await say("' B1 S\" broken\" RUN-TASK TASK? .", /Task broken ended: 7\n0$/, 'a THROW ends the task, and it says so');
  await say(`: B4 ${BAD} ; ' B4 S" bad" RUN-TASK DROP 5 .`, /fault[^]*Task bad ended: -1\n5$/i, 'so does a fault');
  await say('LEVEL?', '-1', 'the stacks are level');
  if (js) {
    await say(": M 6D L ; ' M 'MEANWHILE ! : T1 3 FOR 74 L PAUSE NEXT ; ' T1 S\" t\" RUN-TASK DROP LOG.", 'tmtmtm', 'the main program has its turn in each PAUSE');
    await say(": M2 LOG> @ 3 > IF TASKS# @ ASK-STOP THEN ; ' M2 'MEANWHILE ! : T2 BEGIN 74 L PAUSE AGAIN ; : T3 ['] T2 CATCH STOPPED = IF 73 L THEN ; ' T3 S\" t\" RUN-TASK TASK? . LOG.", '0 tttts', 'which can stop it, and it cleans up');
    await say(": M3 9 THROW ; ' M3 'MEANWHILE ! : R3 ['] T3 S\" t\" RUN-TASK DROP ; ' R3 CATCH . LOG.", '9 ts', 'an error of the main program stops the task and is the main program\'s');
    await say(": M4 BASE @ . STATE @ . HASTE @ . TASK# @ . .TASKS TASKS# @ ASK-STOP ; ' M4 'MEANWHILE ! 1 HASTE ! ' T3 S\" t\" RUN-TASK DROP HASTE @ . 0 HASTE ! LOG.", /^10 0 0 0 0 main program  runs\n\S+ t  waits, turns: 1\n1 ts$|^\S+ 0 0 0 0 main program/, '.TASKS');
    await say(": T4 BEGIN ['] T2 CATCH DROP AGAIN ; : M5 TASKS# @ ASK-STOP ; ' M5 'MEANWHILE !", '');
    q.stdin.write("' T3 S\" t\" RUN-TASK 0 LOG> ! 0 'MEANWHILE ! DROP\r"); await sleep(500);
    const n = got.length; q.stdin.write(": T5 BEGIN AGAIN ; ' T5 S\" stuck\" RUN-TASK DROP\r"); await sleep(500); q.stdin.write('\x03'); await wait(() => /ended[^]*ok/.test(got.slice(n)), 5000);
    await say('1 2 + .', '3', 'Ctrl-C ends a task that never pauses'); await say('LEVEL?', '-1', 'and the stacks are level');
    q.kill(); return; }
  // what only real stacks can do
  await say(": P ( c n -- ) FOR DUP L PAUSE NEXT DROP ; : C1 61 3 P ; : C2 62 5 P ; : WAIT BEGIN DUP TASK? WHILE PAUSE REPEAT DROP ;", '');
  await say(": GO ['] C1 S\" one\" RUN-TASK ['] C2 S\" two\" RUN-TASK WAIT WAIT ; GO LOG.", /^aba?b[ab]*$/, 'two take turns');
  await say(": D1 6 THROW ; : D2 PAUSE PAUSE 5 THROW ; : D3 PAUSE ['] D1 CATCH L PAUSE PAUSE ['] D2 CATCH L ; : D4 ['] D3 S\" x\" RUN-TASK ['] D3 S\" y\" RUN-TASK ['] D2 CATCH L WAIT WAIT ; D4 LOG> @ . LOG @ LOG 4 + C@ + . 0 LOG> !", /^5 /, 'CATCH and THROW interleaved');
  await say("VARIABLE N 0 N ! : E1 BEGIN 1 N +! PAUSE AGAIN ; ' E1 S\" counter\" RUN-TASK CONSTANT E#  : MANY 10000 FOR PAUSE NEXT ; 0 N ! MANY N @ 10000 40 - U< .", '0', '65536 turns');
  const n0 = await say('N @ U.', undefined); await sleep(300); const n1 = await say('N @ U.', undefined); { const ok = parseInt(n1, 16) > parseInt(n0, 16); failed |= !ok; console.log(ok ? 'ok  ' : 'FAIL', `tasks ${cpu}:`, 'it runs while the prompt waits for a key'); }
  await say('.TASKS', /^0 main program runs, turns: \S+\n\S+ counter waits, turns: \S+$/, '.TASKS');
  await say("' E1 S\" 2\" RUN-TASK 0= . ' E1 S\" 3\" RUN-TASK 0= . ' E1 S\" 4\" RUN-TASK CONSTANT F# ' E1 S\" 5\" RUN-TASK .", '0 0 0', 'four at most');
  await say("F# STOP-TASK F# TASK? . E# TASK? . ' C1 S\" new\" RUN-TASK DUP F# = . WAIT LOG.", '0 -1 0 aaa', 'one is stopped, another gets its place and another number');
  await say(': ALL-OFF BEGIN MAIN-TASK @ MAIN-TASK = 0= WHILE MAIN-TASK @ C + @ STOP-TASK REPEAT ; ALL-OFF .TASKS', /^0 main program runs, turns: \S+$/, 'all are stopped');
  await say(": CLEAN ['] E1 CATCH STOPPED = IF 73 L HASTE @ 30 + L PAUSE PAUSE 74 L THEN ; ' CLEAN S\" c\" RUN-TASK STOP-TASK LOG.", 's1t', 'a stopped one cleans up, PAUSE and all');
  await say(": DEAF BEGIN ['] E1 CATCH DROP 64 L LOG> @ 4 > IF EXIT THEN AGAIN ; ' DEAF S\" d\" RUN-TASK STOP-TASK LOG.", 'ddddd', 'one that does not want to is told again');
  await say(": SELF TASK# @ STOP-TASK 7A L ; ' SELF S\" s\" RUN-TASK TASK? . LOG.", '0', 'one can stop itself');
  await say(": MANY2 7D0 FOR ['] E1 S\" m\" RUN-TASK PAUSE STOP-TASK NEXT ; MANY2 ALONE? .", '-1', '2000 tasks, one after the other');
  // faults and full stacks
  await say(": DEEP PAUSE RECURSE 1 DROP ; ' DEEP S\" deep\" RUN-TASK WAIT 6 .", /Stack overflow[^]*Task deep ended: -1\n6$/, 'a full return stack');
  await say(": HIGH BEGIN 1 PAUSE AGAIN ; ' HIGH S\" high\" RUN-TASK WAIT 6 .", /Stack overflow[^]*Task high ended: -1\n6$/, 'a full data stack');
  if (cpu === 'x86') await say(": HIGHER BEGIN 1 AGAIN ; ' HIGHER S\" high\" RUN-TASK WAIT 6 .", /Stack overflow[^]*Task high ended: -1\n6$/, 'one without a PAUSE, by the missing page');
  await say(`' E1 S" e" RUN-TASK : BAD PAUSE ${BAD} ; ' BAD S" bad" RUN-TASK WAIT TASK? .`, /fault[^]*Task bad ended: -1\n-1$/, 'after a fault the others go on'); await say('ALL-OFF LEVEL?', '-1', 'the stacks are level');
  await say(": T9 S\" HEX 5 PAUSE 6 PAUSE + PAUSE 30 + L\" EVALUATE ; ' T9 S\" t\" RUN-TASK S\" 1 PAUSE 2 PAUSE + .\" EVALUATE WAIT LOG.", '3 ;', 'each interprets its own text');
  // Ctrl-C
  await say("' E1 S\" e\" RUN-TASK CONSTANT G#", ''); let n = got.length; q.stdin.write(': LOOPS BEGIN PAUSE AGAIN ; LOOPS\r'); await sleep(400); q.stdin.write('\x03'); await wait(() => /\^C/.test(got.slice(n)), 5000);
  await say('G# TASK? . N @ MANY N @ = .', '-1 0', 'Ctrl-C ends the main program, not the task');
  n = got.length; q.stdin.write(": STUCK BEGIN AGAIN ; ' STUCK S\" stuck\" RUN-TASK DROP\r"); await sleep(400); q.stdin.write('\x03'); await wait(() => /Task stuck ended[^]*\^C/.test(got.slice(n)), 8000);
  await say('G# TASK? . MANY 3 .', '-1 3', 'and one that never pauses, so the prompt is there again');
  await say("G# STOP-TASK HERE LATEST @ : E9 E1 ; ' E9 S\" old\" RUN-TASK DROP LATEST ! DP ! PAUSE ALONE? .", '-1', 'one whose words were forgotten is gone');
  await say('LEVEL?', '-1', 'and the stacks are level'); q.kill();
}
(async () => { const l = process.argv.slice(2); for (const c of Object.keys(CPU)) if (!l.length || l.includes(c)) await test(c); process.exit(failed); })();
