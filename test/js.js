#!/usr/bin/env node
// The JavaScript platform, see WEB.md: builds build/js.img, types repl.in at it in Node and
// compares with repl.out, then the words of native.fth threaded and stitched. Needs no QEMU.
//   node test/js.js page      also in Chrome, headless, with a server of our own for that time
//   node test/js.js bench     some loops, threaded and stitched, in microseconds
const { spawn, execFileSync } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
fs.mkdirSync('build', { recursive: true });
const build = (img, ...more) => execFileSync('node', ['tools/cross.js', img, ...'core boot js lang'.split(' ').map(f => `forth/${f}.fth`),
  'web-os/host.fth', 'forth/console.fth', 'web-os/ticks.fth', ...more, 'forth/start.fth']);
const file = (name, text) => (fs.writeFileSync(name, text), name);
const result = (name, ok, got) => { if (!ok) console.log(got.slice(-1500)); console.log(ok ? 'PASS' : 'FAIL', name); process.exitCode |= !ok; };

// Types text, and a Ctrl-C at each LOOP?
const run = (img, text) => new Promise(done => {
  const q = spawn('node', ['vm/js.js', img], { timeout: 40000 });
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

const WORDS = `HEX 55 CONSTANT EVERY  -40080FFF CONSTANT NOWHERE
CODE MIX a b -- Math.imul(a^b>>3,a^b>>3) ;
CODE CLZ a -- Math.clz32(a) ;
CODE MYF* a b -- Number(BigInt(a)*BigInt(b)>>16n&0xFFFFFFFFn) ;
CODE MY/ a b -- b?a/b:0 ;
CODE 2W@ a -- D.getInt16(a,true) ;
CODE SUM3 a b c -- a+b+c ;
: #PIECE BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE 2DROP REPEAT 2DROP ;   \\ there are none here
`;
// What only this platform has: errors of JavaScript, stacks that run away, REPLACE under stitched callers
const OWN = `HEX NATIVE-OFF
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

async function page() {                // the server adds a script that types and sends back what it sees
  const http = require('http'), os = require('os');
  const types = { html: 'text/html', js: 'text/javascript' };
  const dir = fs.mkdtempSync(os.tmpdir() + '/js-page-');
  const chrome = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
  const script = `const keys = [...'2 3 + .', 'Enter', ...': LOOPS BEGIN AGAIN ; LOOPS', 'Enter'];
    const press = (key, ctrlKey) => dispatchEvent(new KeyboardEvent('keydown', { key, ctrlKey }));
    setTimeout(() => keys.forEach(k => press(k)), 1500); setTimeout(() => press('c', true), 2500);
    setTimeout(() => fetch('/result', { method: 'POST', body: document.querySelector('pre').textContent }), 3500);`;
  let box;
  const got = await new Promise(done => {
    const server = http.createServer((q, a) => {
      const path = new URL(q.url, 'http://x').pathname;
      a.setHeader('Cross-Origin-Opener-Policy', 'same-origin'); a.setHeader('Cross-Origin-Embedder-Policy', 'require-corp');
      if (path === '/result') { let s = ''; q.on('data', d => s += d).on('end', () => { a.end(); finish(s); }); return; }
      if (path === '/type.js') { a.setHeader('Content-Type', types.js); return a.end(script); }
      if (!['/web-os/index.html', '/vm/js.js', '/build/js.img'].includes(path)) { a.statusCode = 404; return a.end(); }
      a.setHeader('Content-Type', types[path.split('.').pop()] || 'application/octet-stream');
      a.write(fs.readFileSync('.' + path)); a.end(path.endsWith('html') ? '<script src="/type.js"></script>' : '');
    }).listen(0, '127.0.0.1', () => {
      box = spawn(chrome, ['--headless=new', '--no-first-run', '--user-data-dir=' + dir, `http://127.0.0.1:${server.address().port}/web-os/index.html`]);
      box.on('error', e => finish(String(e)));
    });
    const late = setTimeout(() => finish('no answer from the page'), 30000);
    const finish = s => { clearTimeout(late); server.close(); server.closeAllConnections(); done(s); };
  });
  if (box.pid && box.exitCode === null) { box.kill(); await new Promise(r => box.on('close', r)); }
  fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5 });
  result('js page in Chrome', got.includes('5  ok') && got.includes('LOOPS\n^C'), got);
}

(async () => {
  build('build/js.img');
  const [repl] = await run('build/js.img', fs.readFileSync('test/repl.in'));
  result('js repl', repl === fs.readFileSync('test/repl.out', 'utf8').replace(/^forth-os .*/, 'forth-os js'), repl);

  build('build/js-native.img', file('build/js-words.fth', WORDS), 'test/native.fth', file('build/js-count.fth', 'DECIMAL #TESTS @ . ." words, " BAD# @ . ." bad" CR HEX\nNATIVE-OFF\n'),
    'test/native2.fth', file('build/js-own.fth', OWN));
  const [native] = await run('build/js-native.img', 'BYE\r');
  const want = ['70 words, 0 bad\n', 'CPU fault: RangeError: Offset is outside', 'Stack overflow\n-1 CPU fault: RangeError: Stack overflow\n-1',
    'call stack size exceeded\n-1 15 7 ', ...fs.readFileSync('test/native.out', 'utf8').trim().split('\n')].filter(s => !native.includes(s));
  result('js stitcher ' + want.join(' | '), !want.length, native);

  if (process.argv.includes('bench')) {
    build('build/js-bench.img', file('build/js-bench.fth', BENCH));
    console.log((await run('build/js-bench.img', 'BYE\r'))[0].match(/.* us: .*/g).join('\n'));
  }
  if (process.argv.includes('page')) await page();
})();
