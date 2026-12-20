// Run Malbec with virt's GICv3 and timer. Stand in for missing peripherals
// with RAM and Forth words. Keep a separate PL011 for the test transcript.
const { spawn, execFileSync } = require('child_process'), fs = require('fs');
process.chdir(__dirname + '/..');
const read = f => fs.readFileSync(f, 'utf8');
const board = read('forth/malbec32.fth')
  .replace('10007000 PHYS','41007000 PHYS').replace('11002000 PHYS','41102000 PHYS')
  .replace('C000000 PHYS','8000000 PHYS').replace('C080000 PHYS','80A0000 PHYS')
  .replace('MAP SMP-ON TABLE', 'MAP 416 80 SECTION 416 90 SECTION TABLE');
fs.writeFileSync('build/board.fth', board);
const files = 'core boot arm32 lang ../build/board ../test/fake32 console trap32 stitch32 stitch ../test/board32 start';
execFileSync('node', ['../tools/cross.js', '../build/board.img', ...files.split(' ').map(f => f+'.fth')], {cwd:'forth'});
const vm = Buffer.alloc(4096);
fs.readFileSync('build/bootvm32').copy(vm);
fs.writeFileSync('build/fake.img', Buffer.concat([vm,fs.readFileSync('build/board.img')]));
const q = spawn('qemu-system-arm', ['-M','virt,gic-version=3','-cpu','max','-m','128',
  '-kernel','build/fake.img','-display','none','-monitor','none','-serial','stdio'], {timeout:25000});
const input = 'HEX 2 3 + .\n: SPIN BEGIN AGAIN ; SPIN\n\x037 .\n43000000 PHYS @\n8 .\nFINISH\n';
let got = '', sent;
q.stdout.on('data', d => {
  got += d;
  if (!sent && got.includes('forth-os malbec')) sent = q.stdin.end(input);
});
q.stderr.pipe(process.stderr);
q.on('close', status => {
  console.log(got);
  const expected = ['board 0 ', '5  ok', '^C', '7  ok', 'CPU fault: read of', '8  ok', 'done 0 '];
  if (status !== 0 || !expected.every(s => got.includes(s)) || got.includes(' ?')) process.exitCode=1;
  else console.log('PASS Malbec');
});
