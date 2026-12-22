// Feed one line per prompt so a long check cannot overflow the input queue.
const fs = require('fs'), { spawn } = require('child_process');
process.chdir(__dirname + '/..');
const q = spawn('qemu-system-arm', ['-M', 'virt', '-cpu', 'cortex-a7', '-kernel', 'build/virt32.img',
  '-display', 'none', '-monitor', 'none', '-serial', 'stdio'], { timeout: 45000 });
let seed = 123;
const next = () => BigInt(seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0);
const hex = n => n.toString(16).toUpperCase();
const div = Array.from({ length: 128 }, (_, i) => {
  const a = next(), b = i < 8 ? 0n : next(), d = i ? next() : 0n, x = b << 32n | a;
  return [a, b, d].map(hex).join(' ') + ' UM/MOD ' + hex(b >= d ? 0xffffffffn : x/d)
    + ' CHECK ' + hex(b >= d ? 0n : x%d) + ' CHECK';
});
const lines = fs.readFileSync('test/pixel32.in', 'utf8').trim().replace('ERRORS @ . .S', div.join('\n')+'\nERRORS @ . .S').split('\n');
let got = '';
q.stdout.on('data', d => {
  got += d;
  if (/\r?\n$/.test(got) && lines.length) q.stdin.write(lines.shift()+'\n');
});
q.stderr.pipe(process.stderr);
q.on('close', status => {
  if (status || lines.length || !got.replaceAll('\r','').endsWith('ERRORS @ . .S\n0  ok\nBYE\n') || / \?|fault/.test(got)) throw Error(got);
  console.log('PASS arm32 NEON, text 80x25 and 154x103, 128 UM/MOD');
});
