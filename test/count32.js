// With shift=0 one guest instruction advances virtual time by one ns.
// CNTVCT samples that time in whole ticks. Include identical call overhead.
const { spawn } = require('child_process');
process.chdir(__dirname + '/..');
const q = spawn('qemu-system-arm', ['-M', 'virt', '-cpu', 'cortex-a7', '-kernel', 'build/virt32.img',
  '-display', 'none', '-monitor', 'none', '-serial', 'stdio', '-icount', 'shift=0,sleep=off'], { timeout: 20000 });
const bench = ': BENCH 0 10000 FOR R@ 7 AND IF R@ + ELSE R@ 3 * XOR THEN AREA ! AREA @ 1 RSHIFT NEXT ;';
let got = '', sent;
q.stdout.on('data', d => {
  got += d;
  if (!sent && got.includes('\n')) sent = q.stdin.end(`HEX VARIABLE AREA
: TIMED TICKS SWAP EXECUTE DROP TICKS SWAP - ;
${bench}
' BENCH CONSTANT SLOW NATIVE-ON
${bench}
DI SLOW TIMED ' BENCH TIMED HZ DECIMAL . . . EI
BYE
`);
});
q.stderr.pipe(process.stderr);
q.on('close', status => {
  const m = got.match(/\n(\d+) (\d+) (\d+)  ok/);
  if (!m || status || +m[2] >= +m[3]) throw Error(got);
  console.log('Hz', m[1], 'native', m[2]*1e9/m[1], 'threaded', m[3]*1e9/m[1], 'instructions');
});
