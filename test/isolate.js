#!/usr/bin/env node
// Programs with a wall around them, forth/inside.fth. Run ./build.sh first, for the phone's system phone/build.sh fake, too.
//   isolate.js [virt|phone ..]     without: both. TCG=1: the phone's on an emulated Cortex-A53 and not on this computer's CPU
const { spawn } = require('child_process'), sleep = ms => new Promise(r => setTimeout(r, ms));
process.chdir(__dirname + '/..');
let failed = 0;
// No emulator stays behind: not after an error while it starts, nor when a time limit ends this program (but for kill -9)
let ends = []; const endAll = () => { for (const f of ends.splice(0)) try { f(); } catch {} };
process.on('exit', endAll); for (const s of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.on(s, () => process.exit(1));
async function virt() {
  const q = spawn('qemu-system-aarch64', ['-M', 'virt', '-cpu', 'cortex-a53', '-kernel', 'build/virt.img', '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'], { timeout: 900000 });
  ends.push(() => q.kill()); let got = ''; q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d);
  for (let i = 0; i < 9000 && !got.includes('\n'); i++) await sleep(5); await sleep(300);
  return { line: async (s, ms) => { const n = got.length; q.stdin.write(s + '\r');
    for (const end = Date.now() + ms; Date.now() < end && !/ (ok|\.\.)\r\n$|\?( line \S+ )?\r\n$|fault.*\r\n$/.test(got.slice(n + s.length)); ) await sleep(2);
    return got.slice(n).replace(s, ''); } };
}
async function phone() {
  const p = require('./phone.js').phone('isolate', 'build/nc-fake.bin', 'build/nc-fake.rd', [], 900000), c = require('./phone.js').computer(p); ends.push(() => { c.stop(); p.stop(); });
  await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
  await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0); await sleep(6000);
  const line = async (s, ms) => { await c.type(s + '\r'); for (const end = Date.now() + ms; Date.now() < end && !/( ok|\.\.|\?( line \S+)?|fault.*)\s*\r?\n$/.test(c.heard()); ) await sleep(2); return c.heard().replace(s, ''); };
  // the board's timer in place of the phone's, as test/loading.js does
  await line("HEX 401 1FE000 ! 600000 1FE004 ! DSB 8000000 PHYS ' GICD 4 + ! 8010000 PHYS ' GICC 4 + ! 1B ' VTIMER 4 + ! HERE ' TIMER 100 + DP ! INTERRUPTS DP !", 9000);
  return { line };
}
// QEMU answers this one itself where the program runs on this computer's CPU, and does not look who asks
const host = n => n === 'phone' && process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
async function test(name, m) {
  const say = async (line, want, what, ms = 60000) => {
    const r = (await m.line(line, ms)).replace(/\r/g, '').replace(/ (ok|\.\.)\n/, '').trim().replace(/ +\n/g, '\n');
    const ok = want === undefined ? !/\?( line \S+)?$|fault/.test(r) : want instanceof RegExp ? want.test(r) : r === want;
    failed |= !ok; if (what || !ok) console.log(ok ? 'ok  ' : 'FAIL', name + ':', what || line, ok ? '' : `-> ${r} (wanted ${want})`); return r; };
  const time = async (what, line, n = 1) => { const [t, hz] = (await say(`TICKS ${line} TICKS SWAP - U. HZ U.`, undefined)).split(/\s+/).slice(-2).map(x => parseInt(x, 16)); console.log('    ', name, what + ':', (t / hz * 1e6 / n).toFixed(2), 'us'); };
  await say('HEX', '');
  await time('the mould', 'MOULD DROP');
  await say('MOULD 0= . VARIABLE X 0 X ! : ?? DUP . 3 = IF .INSIDE THEN ; VARIABLE CANARY 5AFE CANARY !', '0');
  await say(': NEW X @ KILL-INSIDE MOULD COPY-INSIDE X ! ; : GO ( a u -- ) X @ TELL-INSIDE 0= IF ." REFUSED " THEN 100 X @ RUN-INSIDE . ;', '');
  await time('a copy of it', 'NEW');

  // I1: a small program
  await say('S" : HELLO 5 3 + . ; HELLO" GO', '8 1', 'it computes, prints and waits for more');
  await say('S" FOO" GO', /^FOO \? line 1\n1$/, 'an error is its own');
  await say('S" HELLO BYE" GO', '8 2', 'it goes on after it, and ends');
  await say('S" HELLO" X @ TELL-INSIDE .', '0', 'then it takes no messages');
  await say('NEW S" 1B EMIT 41 EMIT 9B EMIT CR" GO', /^\.A\.\n1$/, 'no control characters come out');
  const dies = async (text, how, what) => { await say('NEW', ''); await say(`S" ${text}" GO`, /3$/); await say('.INSIDE CANARY @ U.', new RegExp(`died: ${how}[^]*5AFE$`), what); };
  await dies('9000000 @', 'read of 9000000 ', 'a read behind its memory'); await dies('1 A0000 !', 'write to A0000 ', 'a write to our words');
  await dies('0 100 !', 'write to 100 ', 'to the core'); await dies('0 -E00 !', 'write to FFFFF200 ', 'to the VM');
  await dies('10B000 @', 'read of 10B000 ', 'a read of the way in and out'); await dies('10AFF0 @', 'read of 10AFF0 ', 'of our stack');
  await dies('0 10B600 !', 'write to 10B600 ', 'a write there'); await dies('9000000 PHYS @', 'read of ', 'the serial line'); await dies('F9200000 PHYS @', 'read of ', 'the USB controller');
  await dies('80000000 @', 'read of 80000000 ', 'the other end'); await dies('2000 @', 'read of 2000 ', 'the boot text is not there any more');
  await say(`NEW S" 1FE000 @ U. 1FD000 @ U. 10A000 1000 - @ U." GO 1FE000 @ 0= .`, '0 0 0 1 0', 'where our page tables are it has zeros of its own');
  await dies(': D RECURSE 1 DROP ; D', 'write to F1FFC ', 'a full return stack'); await dies(': D BEGIN 1 AGAIN ; D', 'write to E0FFC ', 'a full data stack');
  await dies('D65F03C0 C00000 ! 5 BFFFFC ! BFFFFC EXECUTE', 'jump to C00000 ', 'code in its data'); await dies('D65F03C0 E8000 ! 5 E7FFC ! E7FFC EXECUTE', 'jump to E8000 ', 'on its stack');
  await dies('CODE J 91442E80 D61F0000 ; J', 'jump to 10B000 ', 'a jump to our vectors'); await dies('CODE J 91403E80 D61F0000 ; J', 'jump to F000 ', 'to our words'); await dies('CODE J D2C00020 F9400000 ; J', 'read of 1 ', 'above 4 GB');
  await dies('CODE J B9000296 10000000 B9000016 ; J', 'write to 0 ', 'code that writes to the core'); await dies('CODE J 10000000 B9000016 ; J', 'write to 4', 'code that writes to itself');
  for (const [hex, what] of Object.entries({ D5382000: 'mrs ttbr0', D5182000: 'msr ttbr0', D518C000: 'msr vbar', D5381000: 'mrs sctlr', D5034FDF: 'msr daifset', D50346FF: 'msr daifclr', D53B4220: 'mrs daif', D508871F: 'tlbi vmalle1', D508751F: 'ic iallu', D5087620: 'dc ivac', D50B7B20: 'dc cvau', D50B7520: 'ic ivau', D50B7A20: 'dc cvac',
    D4000002: 'hvc', D4000003: 'smc', D69F03E0: 'eret', D4200000: 'brk', '00000000': 'udf', D51BE320: 'msr cntv_ctl', D51BE340: 'msr cntv_cval', D53BE320: 'mrs cntv_ctl', D53B9D00: 'mrs pmccntr', D5130400: 'msr dbgdtr', D538D080: 'mrs tpidr_el1', D5384240: 'mrs currentel', D50B7420: 'dc zva', D5380600: 'mrs id_aa64mmfr' }))
    if (what && !(what === 'mrs pmccntr' && host(name))) await dies(`CODE J ${hex} ; C00000 J`, 'an instruction', what);
  await say('NEW S" CODE J D503207F ; J 7 ." GO', '3', 'wfi does not stop us');
  await say('NEW S" CODE J D2800008 D4000001 ; 5 J" GO X @ KILL-INSIDE NEW S" 0 0 1F ASK . 0 0 20 ASK . 0 0 FFFFFFFF ASK . 3 0 3 ASK . 9000000 4 3 ASK ." GO', /2 1 1 1 1 1 1$|2 -1 -1 -1 -1 -1 1$/, 'requests that nobody answers, and prints from where nothing is');
  // its table: each page is its own, or one of the three that all may read
  await say(': LOWS ( box -- end first ) DUP 408 + @ SWAP 40C + @ ; VARIABLE BADS VARIABLE OWN VARIABLE SHARED', '');
  await say(': KIND ( low high -- ) OVER 0= IF 2DROP EXIT THEN OVER -1000 AND PHYS X @ - X @ 414 + @ U< IF DROP FFF AND DUP F47 = SWAP FC7 = OR IF 1 OWN +! ELSE 1 BADS +! THEN EXIT THEN', '');
  await say('OVER FFF AND F87 = OVER 400000 = AND IF 2DROP 1 SHARED +! EXIT THEN OVER FFF AND FC7 = 0= IF 1 BADS +! THEN 2DROP 1 SHARED +! ;', '');
  await say(': SEEN-ALL 0 BADS ! 0 OWN ! 0 SHARED ! X @ LOWS 1000 ORIGIN + -1000 + C RSHIFT 1- 8 * + SWAP C RSHIFT 1+ FOR DUP @ OVER 4 + @ KIND 8 + NEXT DROP BADS @ . SHARED @ . OWN @ X @ 434 + @ = . ; NEW SEEN-ALL', '0 3 -1', 'its table has its own pages, the VM, the core and the way out');
  await say(': WX X @ LOWS ORIGIN C RSHIFT 8 * + 1- 1+ SWAP C RSHIFT 0 SWAP FOR OVER @ FFF AND F47 = IF OVER 4 + @ 600000 = 0= IF 1+ THEN THEN SWAP 8 + SWAP NEXT NIP . ; WX', '0', 'nothing in it can be written and run');

  // I2: native words, time
  await say(`NEW S" : S 0 SWAP FOR R@ + NEXT ; ' S @ . 10000 S U." GO`, '5 80008000 1', 'it makes machine code, and runs it');
  await say('NEW S" CREATE N 0 , : W N @ 1+ N ! ; : L 200 FOR W NEXT ; L L N @ U. CREATE M 0 , CODE W2 91000400 ; L N @ U." GO', '400 600 1', 'data and code in turn');
  await say('X @ 430 + @ 100 < .', '-1', 'without turning a page for each write');
  await say(': TIMED TICKS 32 X @ RUN-INSIDE . TICKS SWAP - HZ 3E8 / / DUP 32 58 WITHIN 0= IF U. ELSE DROP ." in time" THEN ; NEW S" : L BEGIN AGAIN ; L" X @ TELL-INSIDE DROP TIMED', '0 in time', 'the timer takes the processor from an endless loop');
  await say('1F4 X @ LIMIT-INSIDE 7D0 X @ RUN-INSIDE . .INSIDE', /^3\n?[^]*died: its time is over/, 'and a limit ends it');
  await say('NEW S" CODE L 14000000 ; L" GO', '0', 'also one of a single instruction');
  // floating point registers, ours and its
  await say('CODE V! 4EA03C1F 0EA1D41F 4E040EDF B84046F6 ; CODE V@ B81FCEF6 1E2603F6 ; 77 V! V@ .', '77');
  await say('NEW 1234567 V! S" CODE V@ B81FCEF6 1E2603F6 ; CODE V! 4E040EDF B84046F6 ; V@ U. 99 V! V@ U." GO', '0 99 1', 'its floating point registers are not ours');
  await say('S" V@ U." GO', '99 1', 'and stay as they were');
  await say('NEW S" CODE T D53BD056 ; 1 T U. CODE T D53BD076 ; T U. CODE T 910003F6 ; T PHYS U. CODE T D53BE056 ; T 0= ." GO', '0 0 118000 0 1', 'its stack pointer and thread registers; it can read the clock');

  // I3: ports, buffers, tasks
  await say('100 BUFFER PAD0 : ADD ( x y box -- r ) DROP + ; : LOOK ( a n box -- r ) >R DUP >R PAD0 SWAP R> R> SWAP >R BOX> IF PAD0 R@ TYPE THEN R> ;', '');
  await say(`NEW ' ADD 4 X @ PORT ' LOOK 5 X @ PORT S" 3 4 4 ASK . : P 73 C00000 C! 69 C00001 C! C00000 2 5 ASK . ; P" GO`, 'si7 2 1', 'ports are words of ours');
  await say('VARIABLE V 1234 V ! V C00100 4 X @ >BOX . V 400000 4 X @ >BOX . V BFFFFE 4 X @ >BOX . V 0 4 X @ >BOX . V 10B000 4 X @ >BOX . V FFFFFFFE 4 X @ >BOX . V 1000000 4 X @ >BOX .', '-1 0 0 0 0 0 0', '>BOX writes to its data and nowhere else');
  await say('C00000 0 X @ BOX-AT . C00000 -1 X @ BOX-AT . C00000 400001 X @ BOX-AT . C00000 400000 X @ BOX-AT 0= . C00000 400000 X @ BOX-AT 3FFFFC + @ .', '0 0 0 0 0', 'BOX-AT knows its end');
  await say('S" C00100 @ U. MEMORY U. U." GO', '1234 400000 C00000 1', 'and it finds what we wrote');
  await say('1800000 X @ LARGER-INSIDE X @ KILL-INSIDE X ! S" C00100 @ U. MEMORY U. 17FFFFC DUP @ U. 5 SWAP !" GO', '1234 C00000 0 1', 'a larger copy has the data, and more');
  await say(`NEW S" CREATE BUF 100 ALLOT : EARS BEGIN C00000 100 HEAR ." GO`, /1$/);
  await say('NEW S" : EARS BEGIN C00000 100 HEAR C00000 SWAP TYPE AGAIN ; EARS" GO S" one" GO S" two" GO', '1 one1 two1', 'a program that hears messages itself');
  await say('HERE 101 X @ TELL-INSIDE . HERE -1 X @ TELL-INSIDE . HERE 0 X @ TELL-INSIDE .', '0 0 -1', 'they have to fit');
  await say('NEW S" 400000 100 1 ASK" GO S" x" X @ TELL-INSIDE .', '1 0', 'none goes into its code');
  await say('S" 1 2 + ." MOULD TELL-INSIDE . MOULD KILL-INSIDE MOULD BOX? .', '0 -1', 'the mould takes no messages, and stays');
  await say('NEW S" : L BEGIN C00000 200 3 ASK DROP AGAIN ; L" X @ TELL-INSIDE DROP VARIABLE T2 TICKS T2 ! 14 X @ RUN-INSIDE TICKS T2 @ - HZ 3E8 / / SPACE 46 U< .', /-1$/, 'printing without end is part of its time');
  // many
  await say('NEW : MANY 200 FOR MOULD COPY-INSIDE DUP 0= IF R@ U. THEN KILL-INSIDE NEXT ; MANY X @ BOX? .', '-1', '512 copies made and given back');
  await say(': FILL 0 BEGIN MOULD COPY-INSIDE ?DUP WHILE SWAP 1+ REPEAT ; FILL DUP . : EMPTY FOR KILL-INSIDE NEXT ; EMPTY MOULD COPY-INSIDE DUP 0= . KILL-INSIDE', /^\d 0$/, 'until there is no more, and then again');
  await say('NEW S" 5EC4E7 D00000 ! D00000 @ U." GO NEW S" D00000 @ U." GO', '5EC4E7 1 0 1', 'nothing of the one before is found');
  await say(`: SHOUT S" : L BEGIN AGAIN ; L" ; MOULD COPY-INSIDE CONSTANT L1 SHOUT L1 TELL-INSIDE . L1 S" loop" START-INSIDE CONSTANT K1 K1 TASK? .`, '-1 -1', 'an endless loop has a task');
  await say('1 2 + .', '3', 'and the prompt answers'); await say('.INSIDE', /loop ready/, 'who there is');
  await say(`: AT-END ( state code box -- r ) DROP ." code " . ." state " . 0 ; MOULD COPY-INSIDE CONSTANT L2 ' AT-END 0 L2 PORT S" 2A 0 0 ASK" L2 TELL-INSIDE . L2 S" short" START-INSIDE`, /code 2A state 2/);
  await say(': WAIT ( task -- ) BEGIN DUP TASK? WHILE PAUSE REPEAT DROP ; DROP L2 BOX? .', /0$/, 'a second one meanwhile, which ends and is gone');
  await say(`MOULD COPY-INSIDE CONSTANT L3 S" 0 @ 9000000 @" L3 TELL-INSIDE DROP L3 S" bad" START-INSIDE DUP 0= . WAIT`, /Inside bad: read of 9000000 /, 'a third dies, and says why');
  await say('K1 TASK? . L1 BOX? .', '-1 -1', 'the first does not mind'); await say('L1 KILL-INSIDE K1 WAIT L1 BOX? .', '0', 'KILL-INSIDE ends it with its task');
  await say(`MOULD COPY-INSIDE CONSTANT L4 SHOUT L4 TELL-INSIDE DROP L4 S" loop" START-INSIDE STOP-TASK L4 BOX? .`, '0', 'and STOP-TASK the task with it');
  await say('NEW S" 8 5 + ." GO CANARY @ U.', 'D 1 5AFE', 'all is as before');
  // what it costs
  await say("NEW ' ADD 4 X @ PORT S\" NATIVE-ON : R FOR 1 2 4 ASK DROP NEXT ;\" GO", '1');
  await time('a request and its answer', 'S" 1000 R" X @ TELL-INSIDE DROP 2000 X @ RUN-INSIDE DROP', 4096);
  await say('S" : N 1000 FOR 0 DROP NEXT ; CREATE Z 0 , CODE E ; : TT FOR 1 LATEST @ ! E NEXT ;" GO', undefined);
  await time('a page of code written and run', `S" : C1 100 FOR 0 , E NEXT ; C1" X @ TELL-INSIDE DROP 2000 X @ RUN-INSIDE DROP`, 256);
  await time('a message', ': MSG 100 FOR S"  " X @ TELL-INSIDE DROP 100 X @ RUN-INSIDE DROP NEXT ; MSG', 256);
}
(async () => { const l = process.argv.slice(2), M = { virt, phone };
  for (const n of l.length ? l : ['virt', 'phone']) { let m; try { m = await M[n](); await test(n, m); } catch (e) { console.log('FAIL', n, e.stack); failed = 1; } finally { endAll(); } }
  process.exit(failed); })();
