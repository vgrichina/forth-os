#!/usr/bin/env node
// ARM64 guest interpreter, no network or device access.
const fs = require('fs'), { spawn, execFileSync } = require('child_process');
const path = require('path');
process.chdir(path.join(__dirname, '..'));
// Optional phone-image run, with the emulated USB controller and fake peripherals.
async function phoneTest() {
  const { phone, computer, sleep } = require('./phone.js');
  const p = phone('sandbox', 'build/nc-fake.bin', 'build/nc-fake.rd'), c = computer(p);
  let good = 0, bad = 0;
  const check = (ok, label, got) => { console.log(ok ? 'ok' : 'FAIL', label, ok ? '' : got); ok ? good++ : bad++; };
  const say = async (s, ms = 800) => {
    c.heard(); for (const part of (s + '\r').match(/[^]{1,40}/g)) { await c.type(part); await sleep(60); }
    await sleep(ms); return c.heard().replace(/\r/g, '');
  };
  try {
    if (!await c.running()) throw Error('emulated USB controller did not start');
    await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    const screen = () => { const b = p.read(0x40081000 + 0x118000, 4000); return Array.from({ length: 2000 }, (_, i) => String.fromCharCode(b[i * 2] || 32)).join(''); };
    for (let i = 0; i < 200 && !/10Quit/.test(screen()); i++) await sleep(100);
    if (!/10Quit/.test(screen())) throw Error('commander did not load: ' + screen().trim().slice(0, 600));
    await sleep(500);
    let r = await say('INCLUDE /sys/sandbox.fth', 3000); check(/ok/.test(r) && !/\?/.test(r), 'load sandbox from phone disk', r); if (bad) throw Error('module load did not finish');
    r = await say('INCLUDE /sys/sbphone.fth', 3000); check(/ok/.test(r) && !/\?/.test(r), 'load adapter from phone disk', r); if (bad) throw Error('module load did not finish');
    r = await say('S" 2 3 + ." SANDBOXED . TYPE', 1000); check(/0 5 /.test(r), 'sandbox on phone image', r);
    r = await say('S" 1 0 !" SANDBOXED COUNT TYPE 2DROP'); check(/address refused/.test(r), 'checked memory on phone image', r);
    r = await say(': ST-PHONE-RUN SRC @ >IN @ + SRC# @ >IN @ - SRC# @ >IN ! SANDBOXED . TYPE ;');
    r = await say('ST-PHONE-RUN S" /sys/init.fth" READ NIP .'); check(new RegExp('0 ' + fs.statSync('phone/sys/init.fth').size + ' ').test(r), 'read text from phone RAM disk', r);
    r = await say(': ST-PHONE-DOG PETTED @ >R S" : SPIN BEGIN AGAIN ; SPIN" SANDBOXED', 500);
    r = await say('COUNT TYPE 2DROP PETTED @ R> = . ; ST-PHONE-DOG', 4000);
    check(/time up\s*0/.test(r), 'deadline with PETTED advanced by watchdog hook', r);
    r = await say('6 7 + .'); check(/13\s+ok/.test(r), 'phone prompt still answers', r);
  } catch (e) { check(false, e.message, e.stack); }
  finally { c.stop(); await sleep(50); p.stop(); }
  console.log(good + ' right, ' + bad + ' wrong'); process.exitCode = bad ? 1 : 0;
}
if (process.argv[2] === 'phone') { phoneTest().catch(e => { console.log('FAIL', e.stack); process.exitCode = 1; }); return; }
const dir = 'build/sandbox-test'; fs.mkdirSync(dir, { recursive: true });
const drivers = String.raw`HEX
0 VP !
\ Simulate unrelated later words with the names used by the phone GPU and other modules.
: DIGIT DROP -1 ;
: STEP 2DROP 0 0 ;
42000000 PHYS CONSTANT ST-DISK
: SECTOR SWAP 9 LSHIFT ST-DISK + SWAP 200 MOVE ;
: NOTE-READ 2DROP DROP ;
CREATE ROM 20 ALLOT ROM 20 ERASE
CREATE VGA FA0 ALLOT VGA FA0 ERASE
VARIABLE EDGE 7D0 EDGE !
: NOW 7B ;
: HERE-NOW 0E11 123 ;
: YMD DROP 7EA C 16 ;
: BATTERY-FULL 4D ;
CREATE ST-SENSE 11 , 0 , 0 , 1 ,
: READING DROP ST-SENSE ;
VARIABLE ST-BRIGHT VARIABLE ST-BUZZ VARIABLE ST-SAID
: BACKLIGHT! ST-BRIGHT ! ;
: BUZZ ST-BUZZ ! ;
: SAY NIP ST-SAID ! ;
`;
fs.writeFileSync(`${dir}/drivers.fth`, drivers);
fs.writeFileSync(`${dir}/fat.fth`, fs.readFileSync('forth/fat.fth', 'utf8').split('\\ --- a system saved')[0]);
fs.writeFileSync(`${dir}/hello.txt`, 'hello from disk');
fs.writeFileSync(`${dir}/large.txt`, 'x'.repeat(4097));
fs.writeFileSync(`${dir}/binary.txt`, Buffer.from([0, 1, 2]));
fs.writeFileSync(`${dir}/invalid.txt`, Buffer.from([0xff, 0xfe]));
fs.writeFileSync(`${dir}/unicode.txt`, 'caf\u00e9');
const fixture = String.raw`HEX
MOUNT
ASSIST-PHONE-SAMPLE DROP
VARIABLE ST-PETS VARIABLE ST-PROGRESS VARIABLE ST-SLOW
: ST-PET 1 ST-PETS +! ST-SLOW @ IF 1 MS THEN ;
: ST-NO-IO 2DROP 1 THROW ;
' ST-PET 'ALIVE !
VARIABLE ST-ELAPSED
: ST-TIMED 0 ST-PETS ! TICKS >R SANDBOXED TICKS R> - HZ 3E8 / / ST-ELAPSED ! ST-PETS @ ST-PROGRESS ! ;
: ST-SHOW ( a u error -- ) >R ." [" 2DUP TYPE ." ] " U. DROP R> ?DUP IF COUNT TYPE ELSE ." OK" THEN ;
: ST-RUN SRC @ >IN @ + SRC# @ >IN @ - SRC# @ >IN ! ST-TIMED ST-SHOW ;
DECIMAL
`;
fs.writeFileSync(`${dir}/fixture.fth`, fixture);
execFileSync('sh', ['tools/hex.sh', 'vm/arm64.hex', `${dir}/vm`]);
execFileSync('node', ['../tools/cross.js', `../${dir}/forth.img`, ...'core boot arm64 lang virt console trap'.split(' ').map(n => n + '.fth'), `../${dir}/drivers.fth`, `../${dir}/fat.fth`, 'sandbox.fth', 'sbphone.fth', `../${dir}/fixture.fth`, 'start.fth'], { cwd: 'forth', stdio: 'inherit' });
const vm = Buffer.alloc(4096); fs.readFileSync(`${dir}/vm`).copy(vm);
fs.writeFileSync(`${dir}/arm.img`, Buffer.concat([vm, fs.readFileSync(`${dir}/forth.img`)]));
execFileSync('node', ['tools/ramfat.js', `${dir}/disk`, `${dir}/vm`, `notes/=${dir}/hello.txt`, `sys/=${dir}/large.txt`, `sys/=${dir}/binary.txt`, `sys/=${dir}/invalid.txt`, `notes/=${dir}/unicode.txt`]);
const cpu = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'];
const q = spawn('qemu-system-aarch64', ['-M', 'virt', ...cpu, '-kernel', `${dir}/arm.img`, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio', '-device', `loader,force-raw=on,addr=0x42000000,file=${dir}/disk`], { timeout: 120000 });
process.on('exit', () => q.kill());
for (const sig of ['SIGINT', 'SIGTERM', 'SIGHUP', 'SIGALRM']) process.on(sig, () => process.exit(1));
const log = fs.createWriteStream(`${dir}/serial.out`); let got = '', good = 0, bad = 0;
for (const s of [q.stdout, q.stderr]) s.on('data', b => { got += b.toString('latin1'); log.write(b); });
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function wait(at, re, ms = 6000) {
  const end = Date.now() + ms;
  while (!re.test(got.slice(at))) { if (Date.now() > end || q.exitCode !== null) throw Error('no response: ' + got.slice(-400)); await sleep(10); }
  return got.slice(at);
}
async function line(s) {
  const at = got.length; q.stdin.write(s + '\r');
  const r = await wait(at, / (?:ok|\.\.)\r\n|\?\r\n/);
  return r.replace(/\r/g, '').replace(s, '').replace(/ (?:ok|\.\.)\n$/, '').trim();
}
async function check(code, want) {
  const r = await line('ST-RUN ' + code), ok = typeof want === 'string' ? r === want : want.test(r);
  console.log(ok ? 'ok' : 'FAIL', code.slice(0, 100), ok ? '' : JSON.stringify(r.slice(0, 200))); ok ? good++ : bad++;
}
(async () => {
  try {
    await wait(0, /forth-os arm64\r\n/, 40000);
    const state = await line('HERE U. LATEST @ U. SP@ U. RP@ U. BASE @ U. STATE @ U.');
    await check('2 3 + .', '[5 ] 2 OK');
    await check(': SQUARE DUP * ; 9 SQUARE .', '[81 ] 3 OK');
    await check(': CHOOSE IF 7 ELSE 9 THEN ; 0 CHOOSE . 1 CHOOSE .', '[9 7 ] 4 OK');
    await check(': DOWN BEGIN 1- DUP 0= UNTIL ; 3 DOWN .', '[0 ] 2 OK');
    await check(': SUM 0 5 0 DO I + LOOP ; SUM .', '[10 ] 3 OK');
    await check('VARIABLE V 42 V ! V @ .', '[42 ] 3 OK');
    await check('7 CONSTANT SEVEN SEVEN .', '[7 ] 2 OK');
    await check('S" hello" TYPE ." world"', '[helloworld] 10 OK');
    for (const [code, error] of [['HERE DP', 'word not found'], ['1 0 !', 'address refused'], ["'", 'word not found'], ['EXECUTE', 'word not found'], ['INCLUDE', 'word not found'], ['DROP', 'stack underflow'], ['1000000 4 * ALLOT', 'dictionary full'], [': DEEP RECURSE ; DEEP', 'stack overflow'], [': SPIN BEGIN AGAIN ; SPIN', 'time up']]) {
      await check(code, '[] 0 ' + error); await check('6 7 + .', '[13 ] 3 OK');
    }
    await check(': FLOOD 9000 0 DO 65 EMIT LOOP ; FLOOD', /^\[A{8186}\.\.\.cut\] 8192 OK$/);
    await check(': NEST 0 3 0 DO 2 0 DO I J + + LOOP LOOP ; NEST .', '[9 ] 2 OK');
    await check(': WH 3 BEGIN DUP WHILE DUP . 1- REPEAT DROP ; WH', '[3 2 1 ] 6 OK');
    await check('0xFF -10 + .', '[245 ] 4 OK');
    await check('VARIABLE V 123 V C! V C@ .', '[123 ] 4 OK');
    await check('VARIABLE V 1 V 1+ !', '[] 0 address refused');
    await check(': BAD IF ;', '[] 0 syntax error');
    await check(': PILE 257 0 DO 1 LOOP ; PILE', '[] 0 stack overflow');
    await check('1 0 /', '[] 0 division by zero');
    await check('NOW . BATTERY-FULL . LIGHT .', '[123 77 17 ] 10 OK');
    await check('DATE .S', '[2026 12 22 ] 11 OK');
    await check('TIME .S', '[1 0 1 ] 6 OK');
    await check('ACCEL .S', '[17 0 0 ] 7 OK');
    await line("99 BUF C! 77 WD ! ' ST-NO-IO IO !");
    await check('S" /notes/hello.txt" READ TYPE', '[hello from disk] 15 OK');
    const fsState = await line("BUF C@ . WD @ . IO @ ' ST-NO-IO = .");
    if (fsState === '99 77 -1') { console.log('ok caller FAT scratch and read hook restored'); good++; } else { console.log('FAIL FAT state', fsState); bad++; }
    await line("' SECTOR IO !");
    await check('S" /sys/large.txt" READ TYPE', '[] 0 action refused');
    await check('S" /sys/binary.txt" READ TYPE', '[] 0 action refused');
    await check('S" /sys/invalid.txt" READ TYPE', '[] 0 action refused');
    await check('S" /notes/unicode.txt" READ TYPE', '[caf' + Buffer.from('é').toString('latin1') + '] 5 OK');
    await check('S" /notes/../hello.txt" READ TYPE', '[] 0 action refused');
    await check('S" /hello.txt" READ TYPE', '[] 0 action refused');
    await check('S" /notes/hello.bin" READ TYPE', '[] 0 action refused');
    await check('32 BACKLIGHT! 20 BUZZ S" hi" SAY', '[] 0 OK');
    const actions = await line('ASSIST-PHONE-ACTIONS . ST-BRIGHT @ . ST-BUZZ @ . ST-SAID @ .');
    if (actions === '0 32 20 2') { console.log('ok action dispatch'); good++; } else { console.log('FAIL action dispatch', actions); bad++; }
    await check('31 BACKLIGHT!', '[] 0 action refused');
    await check('4096 BACKLIGHT!', '[] 0 action refused');
    await check('S" hi" 0 0 TEXT 2 0 2 1 BOX', '[] 0 OK');
    const paint = await line('0 0 ASSIST-PHONE-PAINT VGA C@ . VGA 2 + C@ . VGA 4 + C@ . VGA 6 + C@ .');
    if (paint === '104 105 35 35') { console.log('ok bounded paint'); good++; } else { console.log('FAIL paint', paint); bad++; }
    await check('S" hi" 39 0 TEXT', '[] 0 action refused');
    await check('40 0 1 1 BOX', '[] 0 action refused');
    await check('SQUARE', '[] 0 word not found');
    await check('S" hi" SAY DROP', '[] 0 stack underflow');
    const discarded = await line('ASSIST-ACTIONS NIP .');
    if (discarded === '0') { console.log('ok discarded effects on error'); good++; } else { console.log('FAIL effects on error', discarded); bad++; }
    const after = await line('HERE U. LATEST @ U. SP@ U. RP@ U. BASE @ U. STATE @ U.');
    if (state === after) { console.log('ok host dictionary, stack depths, base and state restored'); good++; } else { console.log('FAIL host state', state, after); bad++; }
    const help = await line('ASSIST-HELP TYPE');
    if (help.includes('DUP duplicate top') && help.includes('S" guest string') && help.includes('READ read /notes or /sys') && help.includes('GYRO cached')) { console.log('ok generated help'); good++; } else { console.log('FAIL help'); bad++; }
    await line('1 ST-SLOW !');
    await check(': SPIN BEGIN AGAIN ; SPIN', '[] 0 time up');
    await line('0 ST-SLOW !');
    const elapsed = await line('ST-ELAPSED @ .'); console.log('budget elapsed ms:', elapsed);
    if (+elapsed >= 1900 && +elapsed <= 2200) good++; else bad++;
    const pets = await line('ST-PROGRESS @ .'); if (!/^\d+$/.test(pets) || +pets < 1) { console.log('FAIL progress', pets); bad++; } else { console.log('ok progress', pets); good++; }
  } catch (e) { console.log('FAIL', e.message); bad++; }
  finally { q.kill(); console.log(`${good} right, ${bad} wrong`); process.exitCode = bad ? 1 : 0; }
})();
