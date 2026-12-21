// Isolated PC test. A fresh temporary IDE disk with guard sectors around the extent.
const fs = require('node:fs');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const crypto = require('node:crypto');
process.chdir(__dirname + '/../forth');
const dir = fs.mkdtempSync('../build/esside-');
const disk = dir + '/disk';
const original = crypto.randomBytes(6 * 512);
fs.writeFileSync(disk, original);
const write = fs.readFileSync('../disk/sys/write.fth', 'utf8');
fs.writeFileSync(dir + '/io.fth', write.slice(write.indexOf('CODE P!'), write.indexOf(': CHAIN!')) + 'NATIVE-ON\n');
fs.writeFileSync(dir + '/run.fth', `NATIVE-OFF DECIMAL
CREATE TK 16 ALLOT TK 16 WIPE
CREATE TB 2048 ALLOT
: SAVE-TEST 1 4 TK -1 EB-IDE TB 2048 WIPE 0 TB 2048 EB-WRITE EB-CLOSE ;
: LOAD-TEST 1 4 TK 0 EB-IDE 0 TB 2048 EB-READ EB-CLOSE
  TB 2048 FOR COUNT IF S" mismatch" ERROR THEN NEXT DROP ;
CR ." READY" CR
`);
execFileSync('sh', ['../tools/hex.sh', '../vm/x86.hex', dir + '/boot']);
execFileSync('node', ['../tools/cross.js', dir + '/forth.img',
  ...'core boot x86 lang text pc console guard stitch86 stitch ide'.split(' ').map(x => x + '.fth'),
  dir + '/io.fth', '../web/crypto.fth', 'essblock.fth', 'esside.fth', dir + '/run.fth', 'start.fth']);
function boot(command) {
  const output = execFileSync('qemu-system-i386', ['-kernel', dir + '/boot', '-initrd', dir + '/forth.img',
    '-drive', 'format=raw,if=ide,file=' + disk, '-display', 'none', '-monitor', 'none', '-serial', 'stdio',
    '-no-reboot'], { input: command + ' ." PA" ." SS" CR BYE\r', timeout: 12000, encoding: 'utf8' });
  assert.match(output, /PASS/);
}
boot('SAVE-TEST');
const bytes = fs.readFileSync(disk);
assert.deepEqual(bytes.subarray(0, 512), original.subarray(0, 512));
assert.deepEqual(bytes.subarray(-512), original.subarray(-512));
assert.equal(crypto.createHash('sha256').update(bytes.subarray(512, -512)).digest('hex'),
  '11f6ab2cc0f931b6dab4230e958ff5a740c7ff5abaaf9283c264c085220875f8');
boot('LOAD-TEST');
console.log('IDE persistence and dm-crypt match passed');
