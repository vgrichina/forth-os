#!/usr/bin/env node
// Kernel-free Forth widget regression, using the JS VM and a byte framebuffer.
// Linux32's test uses the same event stream and assertions on the real driver.
const fs = require('fs'), {execFileSync: run} = require('child_process');
const {events, lines, count} = require('./kui-fixture');
const write = (name, text) => (fs.writeFileSync(name, text), name);
const stub = `DECIMAL
VARIABLE FB  8388608 FB ! VARIABLE STRIDE 1248 STRIDE !
VARIABLE IDLE
VARIABLE TOUCH-FD
VARIABLE CONTACT VARIABLE DOWN VARIABLE TX VARIABLE TY
16 BUFFER EV
: INVALIDATE ;
CODE MS n -- ;
CODE TICKS -- performance.now()|0 ;
CODE REQUEST first count wave -- { const at=8388608+(16+first*46)*1248; if(first<0||count<1||first+count>35) throw Error("UI region"); B.copyWithin(at+2097152,at,at+count*46*1248); Atomics.wait(M,0,0,wave===2?5:2); } ;
CODE READ const n=pop(),a=pop(); pop(); const v=J.events.subarray(J.pos,J.pos+n); B.set(v,a); J.pos+=v.length; push(v.length); ;
CODE UI-EVENTS J.events=Uint8Array.from([${[...events]}]); J.pos=0; ;
UI-EVENTS
`;
// The real event decoder, native span replaced by the JS byte fill equivalent.
const evdev = fs.readFileSync('forth/evdev.fth','utf8').match(/: ABS-EVENT[^]*?(?=: TOUCH-KEY)/)[0];
const ui = fs.readFileSync('disk/sys/kui.fth','utf8').replace(/^CODE UI-SPAN .*$/m,
  'CODE UI-SPAN grey a n -- { B.fill(grey,a,a+n) } ;')
  .replace(/^: UI-CLOCK@ .*$/m, ': UI-CLOCK@ 43210 ;')
  .replace(/: UI-READ[^]*?(?=: UI-VALUE)/, `CODE UI-MOCK-READ const n=pop(),a=pop(),dest=pop(); const path=String.fromCharCode(...B.slice(a,a+n)), data=({ '/proc/meminfo':'MemTotal: 10000 kB\\nMemFree: 7000 kB\\n', '/proc/uptime':'123.45 0.0\\n', '/sys/class/power_supply/battery/capacity':'73\\n', '/sys/class/power_supply/battery/status':'Charging\\n', '/sys/class/net/wlan0/flags':'0x1003\\n', '/sys/class/rfkill/rfkill0/type':'wlan\\n', '/sys/class/rfkill/rfkill0/state':'1\\n', '/sys/class/backlight/backlight/brightness':'14\\n' })[path]||''; B.set(Array.from(data,c=>c.charCodeAt(0)),dest); push(data.length); ;
: UI-READ UI-DATA ROT ROT UI-MOCK-READ ;\n`);
const test = `DECIMAL
: UI-PAINTED UI-PIX 2097152 + C@ ;
VARIABLE UI-TESTS VARIABLE UI-TEST-COUNT
: UI-BEFORE UI-COUNT @ UI-TEST-COUNT ! ;
: UI-ONCE UI-COUNT @ >R UI-POLL UI-FLUSH UI-COUNT @ R> - 1 > IF S" UI double refresh" ERROR THEN ;
: UI-BURST UI-COUNT @ >R UI-PUMP UI-COUNT @ R> - 1 > IF S" UI double refresh" ERROR THEN ;
: UI-UPDATED UI-COUNT @ UI-TEST-COUNT @ - SWAP 1+ 1 SWAP WITHIN ;
: UI-TEST 1 UI-TESTS +! 0= IF UI-TESTS @ . S" UI test" ERROR THEN SP@ S0 = 0= IF UI-TESTS @ . S" UI stack" ERROR THEN ;
${lines.join('\n')}
UI-TESTS @ . ." KUI tests passed" CR
UI-COUNT @ . UI-MS @ . UI-TOTAL @ . ." updates, last ms, total ms" CR
BYE
`;
run('node', ['tools/cross.js','build/kui-test.img', ...'core boot js lang'.split(' ').map(f => `forth/${f}.fth`),
  'web-os/host.fth','forth/text.fth','forth/font.fth','web-os/screen.fth','forth/console.fth',
  write('build/kui-stub.fth', stub + 'HEX\n' + evdev),
  write('build/kui-js.fth', '0 VP !\n' + ui), write('build/kuichk.fth', test)]);
const result = require('child_process').spawnSync('node', ['vm/js.js','build/kui-test.img'], {input:'', timeout:30000, encoding:'utf8'});
console.log(result.stdout || '');
if (result.stderr) console.error(result.stderr);
if (result.error) throw result.error;
if (result.status || !result.stdout.includes(`${count} KUI tests passed`)) throw Error('KUI failed');

const timing = result.stdout.match(/(\d+) (\d+) (\d+) (\d+) (\d+) KUI timing ms/);
if (!timing || timing.slice(1).some((n,i) => Number(n) < [2,20,2,5,25][i]))
  throw Error('Missing measured refresh delays');
