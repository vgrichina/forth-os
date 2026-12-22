#!/usr/bin/env node
// The JavaScript platform, see WEB.md: types repl.in at build/js.img in Node and
// compares with repl.out, then the words of native.fth threaded and stitched. Needs no QEMU.
// The page has test/web.js. Run web-os/build.sh first
//   node test/js.js bench     some loops, threaded and stitched, in microseconds
const { spawn, execFileSync } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
fs.mkdirSync('build', { recursive: true });
const build = (img, ...more) => execFileSync('node', ['tools/cross.js', img, ...'core boot js lang'.split(' ').map(f => `forth/${f}.fth`),
  'web-os/host.fth', 'forth/text.fth', 'forth/font.fth', 'web-os/screen.fth', 'forth/console.fth', 'web-os/ticks.fth', ...more, 'forth/start.fth']);
const file = (name, text) => (fs.writeFileSync(name, text), name);
const result = (name, ok, got) => { if (!ok) console.log(got.slice(-1500)); console.log(ok ? 'PASS' : 'FAIL', name); process.exitCode |= !ok; };

// Types text, and a Ctrl-C at each LOOP?
const run = (img, text, ...options) => new Promise(done => {
  const q = spawn('node', [...options, 'vm/js.js', img], { timeout: 40000 });
  let got = '', loops = 0, typed;
  q.stdout.on('data', d => {
    got += d;
    const n = (got.match(/LOOP\?/g) || []).length;
    if (!typed && got.includes('forth-os js')) typed = q.stdin.write(text) + 1;    // a Ctrl-C drops what is typed before
    if (n > loops) { loops = n; setTimeout(() => q.stdin.write('\x03'), 200); }
  });
  q.stderr.on('data', d => got += d);
  q.stdin.on('error', () => {});
  q.on('close', status => done([got.replace(/\r/g, ''), status]));
});

// What only this platform has: errors of JavaScript, stacks that run away, REPLACE under stitched callers
const OWN = `HEX NATIVE-OFF
: DEEP-ROOM DUP IF 1- RECURSE ELSE DROP RP@ THEN ; RP@ 4000 DEEP-ROOM - 10000 U< 0= ." deep room " . CR
: DEEP1 1 >R RECURSE R> DROP ; ' DEEP1 CATCH . : DEEP2 1 RECURSE DROP ; ' DEEP2 CATCH .
NATIVE-ON : DEEP3 1 RECURSE DROP ; ' DEEP3 CATCH .
: LONG1 BEGIN 1- DUP 0= UNTIL ; : OLD 3 LONG1 1+ ['] LONG1 DROP ['] LONG1 DROP ['] LONG1 DROP ['] LONG1 DROP
  1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + ; : CALLER OLD ; CALLER .
: NEW 7 ; ' NEW ' OLD REPLACE CALLER . DECIMAL
`;
const BENCH = `HEX CREATE SIEVE# 2000 ALLOT  VARIABLE AREA1  VARIABLE BEST
: TIMED 7FFFFFFF BEST ! 5 FOR TICKS >R DUP EXECUTE DROP TICKS R> - BEST @ MIN BEST ! NEXT DROP DECIMAL BEST @ . HEX ;
` + ['OFF', 'ON'].map(on => `NATIVE-${on}
: ADD-LOOP 0 200000 FOR R@ + NEXT ;
: BENCH 0 200000 FOR R@ 7 AND IF R@ + ELSE R@ 3 * XOR THEN AREA1 ! AREA1 @ 1 RSHIFT NEXT ;
: SIEVE 0 8 FOR DROP  SIEVE# 2000 FOR 1 OVER C! 1+ NEXT DROP  0 0 BEGIN DUP 2000 < WHILE
    DUP SIEVE# + C@ IF DUP 2* 3 + 2DUP + BEGIN DUP 2000 < WHILE 0 OVER SIEVE# + C! OVER + REPEAT 2DROP SWAP 1+ SWAP THEN
  1+ REPEAT DROP NEXT ;
: FIB DUP 2 < IF EXIT THEN DUP 1- RECURSE SWAP 2 - RECURSE + ;  : FIBS 16 FIB ;
NATIVE-OFF .( ${on === 'ON' ? 'stitched' : 'threaded'} us: ADD-LOOP BENCH SIEVE FIB ) ' ADD-LOOP TIMED ' BENCH TIMED ' SIEVE TIMED ' FIBS TIMED CR
`).join('').replace(/\.\( (.*?) \)/g, '." $1 "');

(async () => {
  const [repl] = await run('build/js.img', fs.readFileSync('test/repl.in'));
  result('js repl', repl === fs.readFileSync('test/repl.out', 'utf8').replace(/^forth-os .*/, 'forth-os js'), repl);

  build('build/js-native.img', 'test/nativejs.fth', 'test/native.fth', file('build/js-count.fth', 'DECIMAL #TESTS @ . ." words, " BAD# @ . ." bad" CR HEX\nNATIVE-OFF\n'),
    'test/native2.fth', file('build/js-own.fth', OWN));
  const [native] = await run('build/js-native.img', 'BYE\r');
  const want = ['70 words, 0 bad\n', 'CPU fault: RangeError: Offset is outside', 'Stack overflow\n-1 CPU fault: RangeError: Stack overflow\n-1',
    'call stack size exceeded\n-1 15 7 ', ...fs.readFileSync('test/native.out', 'utf8').trim().split('\n')].filter(s => !native.includes(s));
  result('js stitcher ' + want.join(' | '), !want.length, native);
  result('js return stack room', native.includes('deep room -1 '), native);

  // The main thread's DataView may write a cell in pieces, the VM then ran what half an xt said. Here 1 ms is between them
  const torn = file('build/js-torn.js', `if (require('worker_threads').isMainThread) DataView.prototype.setInt32 = function (a, n) {
    for (let i = 0; i < 4; i++) { this.setUint8(a + i, n >> 8 * i); Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 1); } };`);
  const spin = ': SPIN TICKS 500000 + BEGIN DUP TICKS - 0 < UNTIL DROP ; SPIN';
  const [whole] = await run('build/js.img', `${spin} NATIVE-ON ${spin} 41 1+ .\rBYE\r`, '-r', './' + torn);
  result('js interrupts come whole', /\b42 /.test(whole) && !/fault/.test(whole), whole);

  // Each core has its own number, job cell and stack. All were one off: core 1 never came up, was started again, and two shared a stack
  build('build/js-cores.img', 'web-os/sys/panel.fth', file('build/js-cores.fth', `HEX : MINE 4 * 3F00000 + SP@ 0C RSHIFT SWAP ! ;
    3 CORE-ON . 2 CORE-ON . 1 CORE-ON . #UP . ' MINE EVERYWHERE 3F00004 @ . 3F00008 @ . 3F0000C @ . 10B084 @ . CR DECIMAL\n`));
  const [cores] = await run('build/js-cores.img', 'BYE\r');
  result('js cores', cores.includes('-1 -1 -1 3 E1 E2 E3 0 \n'), cores);

  if (process.argv.includes('bench')) {
    build('build/js-bench.img', file('build/js-bench.fth', BENCH));
    console.log((await run('build/js-bench.img', 'BYE\r'))[0].match(/.* us: .*/g).join('\n'));
  }
})();
