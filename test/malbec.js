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
const usb = read('forth/mtu32.fth').replace('11211000 PHYS','41211000 PHYS')
  .replace('11213E00 PHYS','41213E00 PHYS')
  .replace('\\ CDC ACM identity', read('test/mtu-fake.fth')+'\n\\ CDC ACM identity');
fs.writeFileSync('build/usb.fth', usb);
const bus = read('forth/i2c32.fth').replace('1001E000 PHYS','4131E000 PHYS')
  .replace('11000180 PHYS','41400180 PHYS')
  .replace(': BUS-WAIT', read('test/bus-fake.fth')+'\n: BUS-WAIT');
fs.writeFileSync('build/bus.fth', bus);
const files = 'core boot arm32 lang ../build/board ../build/usb ../build/bus parade32 ../test/fake32 console trap32 stitch32 stitch ../test/board32 ../test/host32 ../test/touch32 start';
execFileSync('node', ['../tools/cross.js', '../build/board.img', ...files.split(' ').map(f => f+'.fth')], {cwd:'forth'});
const vm = Buffer.alloc(4096);
fs.readFileSync('build/bootvm32').copy(vm);
fs.writeFileSync('build/fake.img', Buffer.concat([vm,fs.readFileSync('build/board.img')]));
const q = spawn('qemu-system-arm', ['-M','virt,gic-version=3','-cpu','max','-m','128',
  '-kernel','build/fake.img','-display','none','-monitor','none','-serial','stdio'], {timeout:25000});
const input = 'HEX 2 3 + .\n: SPIN BEGIN AGAIN ; SPIN\n\x037 .\n43000000 PHYS @\n8 .\nCABLE\n';
let got = '', sent, stage = 0;
q.stdout.on('data', d => {
  got += d;
  if (!sent && got.includes('forth-os malbec')) sent = q.stdin.write(input);
  if (!stage && got.includes('3C  ok')) { stage++; q.stdin.write('DRAIN\nAGAIN32\n'); }
  if (stage === 1 && got.includes('43  ok')) { stage++; q.stdin.end('DRAIN\nFINISH\n'); }
});
q.stderr.pipe(process.stderr);
q.on('close', status => {
  console.log(got);
  const expected = ['touch 0 ', 'board 0 ', '5  ok', '^C', '7  ok', 'CPU fault: read of', '8  ok', 'done 0 '];
  const transfers = [...got.matchAll(/\[([^\]]*)\]/g)].map(m => m[1]);
  if (!transfers[0]?.includes('3C  ok') || !transfers[1]?.includes('43  ok')) process.exitCode=1;
  if (process.exitCode || status !== 0 || !expected.every(s => got.includes(s)) || got.includes(' ?')) process.exitCode=1;
  else console.log('PASS Malbec');
});
