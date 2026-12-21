// Run the portable Forth partition and filesystem words in the Node runtime.
// Only the block device and ARM hardware CRC32 instruction need host substitutes.
const fs = require('node:fs');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
process.chdir(__dirname + '/..');
fs.mkdirSync('build', { recursive: true });
const dir = fs.mkdtempSync('build/gpt-');
const file = require('./udext.js')(dir);
const disk = fs.readFileSync(file);
const uuid = disk.subarray(64 * 512 + 1024 + 104, 64 * 512 + 1024 + 120)
  .toString('hex').replace(/(.{8})(....)(....)(....)(.*)/, '$1-$2-$3-$4-$5');
const dataCRC = require('node:zlib').crc32(fs.readFileSync(dir + '/root/media/sample/data.bin'));
const emmc = fs.readFileSync('forth/emmc.fth', 'utf8');
const save = (name, source) => {
  const path = dir + '/' + name + '.fth';
  fs.writeFileSync(path, source);
  return path;
};
const drivers = save('drivers', `
CODE SERIAL process.stdout.write(String.fromCharCode(pop())) ;
: SCREEN DROP ; : PAGE ; : CURSOR ; : DEVICE 0 ;
`);
const gpt = save('gpt', `
HEX
CODE CRC32 const n=pop(), a=pop(); push(require('node:zlib').crc32(B.subarray(a,a+n))) ;
CODE DISK-INIT J.disk=require('node:fs').readFileSync('${file}') ;
DISK-INIT
CODE TEST-READ const n=pop(), a=pop(), p=pop()*512;
  if(p<0||n<0||p+n>J.disk.length) throw Error('out of range');
  B.set(J.disk.subarray(p,p+n),a) ;
VARIABLE DRIVE ' TEST-READ DRIVE !
: DRIVE-READ DRIVE @ EXECUTE ;
${emmc.slice(emmc.indexOf('\\ Canonical UUID'))}
`);
// Mutate both GPT copies, recomputing CRCs for structurally invalid cases.
function modify(d, mode) {
  const { crc32 } = require('node:zlib');
  const last = d.length / 512 - 1;
  if (mode === 1) { d[512 + 4] ^= 1; return; }
  if (mode === 2) { d[1024] ^= 1; return; }
  for (const lba of [1, last]) {
    const h = d.subarray(lba * 512, lba * 512 + 92);
    const pos = h.readUInt32LE(72) * 512;
    const e = d.subarray(pos, pos + 16384);
    switch (mode) {
      case 3: h[4] ^= 1; break;
      case 4: h.writeUInt32LE(513, 12); break;
      case 5: h.writeUInt32LE(0xffffffff, 80); break;
      case 6: h.writeUInt32LE(1, 76); break;
      case 7: e.writeUInt32LE(1, 36); break;
      case 8: e.writeUInt32LE(63, 40); break;
      case 9: e.writeUInt32LE(last, 40); break;
      case 10: e.fill(0, 16, 32); break;
      case 11: case 12: case 13: case 14:
        e.copy(e, 128, 0, 128);
        e.writeUInt32LE(34, 160);
        e.writeUInt32LE(mode === 11 ? 64 : 63, 168);
        if (mode !== 12) e[144] ^= 1;
        if (mode === 13) d.copy(d, 36 * 512, 66 * 512, 68 * 512);
        break;
      case 17:
        e.copy(e, 128, 0, 128);
        e.fill(0, 0, 128);
        e.write('newvol', 128 + 56, 'utf16le');
        break;
      case 15: e[0] ^= 1; continue;
      case 16: h.writeUInt32LE(0xffffffff, 72); break;
    }
    h.writeUInt32LE(crc32(e), 88);
    h.writeUInt32LE(0, 16);
    h.writeUInt32LE(crc32(h), 16);
  }
}
const encrypted = process.argv.includes('--encrypted');
const extra = [];
let volumeTests = '', key;
if (encrypted) {
  const image = dir + '/encrypted.img';
  const id = require('../tools/essgpt.js')(dir + '/ext.img', image, dir + '/keys');
  key = dir + '/keys/' + id + '.key';
  const payload = fs.readFileSync(image);
  assert.equal(payload.subarray(512, 520).toString(), 'EFI PART');
  assert.equal(payload.readUInt32LE(1024 + 128 + 32), 34816);
  assert.equal(payload.includes(fs.readFileSync(dir + '/root/media/sample/data.bin')), false);
  assert.equal(payload.readUInt32LE(payload.length - 512 + 24), payload.length / 512 - 1);
  assert.deepEqual(payload.subarray(1024, 1024 + 16384), payload.subarray(-33 * 512, -512));
  assert.equal(payload.subarray(2048 * 512, 34816 * 512).some(Boolean), false);
  assert.equal(fs.statSync(key).mode & 0o077, 0);
  extra.push('web/crypto.fth', 'forth/essblock.fth', 'forth/essgpt.fth');
  volumeTests = `
CODE SET-DISK J.disk=require('node:fs').readFileSync('${image}') ;
CODE PROVIDE const dst=pop(), n=pop(), a=pop(), id=Buffer.from(B.subarray(a,a+n)).toString();
  const k=require('node:fs').readFileSync('${dir}/keys/'+id+'.key');
  B.set(k,dst); k.fill(0); push(-1) ;
: MISSING DROP 2DROP 0 ;
: WRONG 16 ERASE 2DROP -1 ;
: NEVER 0 CHECK ;
: BAD-TYPE 0 ['] PROVIDE ['] NEVER EG-WITH ;
: NO-ID S" 00000000-0000-0000-0000-000000000000" ['] PROVIDE ['] NEVER EG-BY-ID ;
: NO-KEY 1 ['] MISSING ['] NEVER EG-WITH ;
: BAD-KEY 1 ['] WRONG ['] NEVER EG-WITH ;
: FAIL-BODY -765 THROW ;
: BAD-BODY 1 ['] PROVIDE ['] FAIL-BODY EG-WITH ;
: RESTORED DRIVE @ ['] TEST-READ = CHECK EB-COUNT @ 0= CHECK EG-SECRET ID-ZERO? CHECK ;
: CROSSING 34815 CONTENT 513 DRIVE-READ ;
: READ-BODY
  ['] CROSSING CATCH -751 = CHECK
  34815 CONTENT 512 DRIVE-READ CONTENT ID-ZERO? CHECK
  34816 CONTENT 512 DRIVE-READ CONTENT ID-ZERO? CHECK
  S" PARTUUID=${id}/media/sample/data.bin" READ-CHECK
  S" android_expand" EXT4-UUID S" ${uuid}" EQ
  S" UUID=${uuid}/media/sample/data.bin" READ-CHECK ;
: VOLUME-TEST
  SP@ >R SET-DISK ${payload.length / 512} GPT-LOAD CHECK
  0 GPT-ENTRY EG-META? CHECK 1 GPT-ENTRY EG-EXPAND? CHECK
  ['] BAD-TYPE CATCH -760 = CHECK RESTORED
  ['] NO-ID CATCH -760 = CHECK RESTORED
  ['] NO-KEY CATCH -761 = CHECK RESTORED
  ['] BAD-KEY CATCH -762 = CHECK RESTORED
  ['] BAD-BODY CATCH -765 = CHECK RESTORED
  S" ${id.toUpperCase()}" ['] PROVIDE ['] READ-BODY EG-BY-ID RESTORED
  SP@ R> = CHECK ;
VOLUME-TEST ." encrypted partition OK" CR
`;
}
const tests = save('checks', `
DECIMAL
CODE FINISH process.exit(pop()) ;
CODE MUTATE (${modify.toString().replaceAll('\n', ' ')})(J.disk,pop()) ;
: RELOAD DISK-INIT MUTATE ${disk.length / 512} GPT-LOAD ;
: CHECK 0= IF ." CHECK FAILED" .LINE CR 1 FINISH THEN ;
: EQ >R SWAP R@ = CHECK R> SAME? CHECK ;
9001 BUFFER CONTENT
: READ-CHECK CONTENT 9001 LOAD-FILE 9001 = CHECK CONTENT 9001 CRC32 ${dataCRC} = CHECK ;
: VERIFY
  SP@ >R
  DISK-GUID S" 89abcdef-4567-4523-8190-abcdef012345" EQ
  0 GPT-ENTRY PART-TYPE S" 0fc63daf-8483-4772-8e79-3d69d8477de4" EQ
  0 GPT-ENTRY PART-GUID S" 00112233-4455-6677-8899-aabbccddeeff" EQ
  1 GPT-ENTRY 0= CHECK 128 GPT-ENTRY 0= CHECK
  S" sample" EXT4-UUID S" ${uuid}" EQ
  S" sample/media/sample/data.bin" FILE-SIZE 9001 = CHECK
  S" PARTUUID=00112233-4455-6677-8899-AABBCCDDEEFF/media/sample/data.bin" READ-CHECK
  S" UUID=${uuid}/media/sample/data.bin" READ-CHECK
  S" UUID=00000000-0000-0000-0000-000000000000/media/sample/data.bin" FILE-SIZE -1 = CHECK
  SP@ R> = CHECK ;
VERIFY
1 RELOAD CHECK VERIFY
2 RELOAD CHECK VERIFY
: BAD RELOAD 0= CHECK #PARTS @ 0= CHECK ;
3 BAD 4 BAD 5 BAD 6 BAD 7 BAD 8 BAD 9 BAD 10 BAD 11 BAD 12 BAD 15 BAD 16 BAD
13 RELOAD CHECK
S" UUID=${uuid}/media/sample/data.bin" FILE-SIZE -1 = CHECK
14 RELOAD CHECK
S" UUID=${uuid}/media/sample/data.bin" READ-CHECK
17 RELOAD CHECK
S" sample/media/sample/data.bin" FILE-SIZE -1 = CHECK
S" PARTUUID=00112233-4455-6677-8899-aabbccddeeff/media/sample/data.bin" FILE-SIZE 9001 = CHECK
S" UUID=${uuid}/media/sample/data.bin" READ-CHECK
${volumeTests}
." GPT OK" CR 0 FINISH
`);
const img = dir + '/test.img';
execFileSync('node', ['tools/cross.js', img, 'forth/core.fth', 'forth/boot.fth', 'forth/js.fth',
  'forth/lang.fth', drivers, 'forth/console.fth', gpt, 'forth/ext4.fth', 'forth/files.fth', ...extra, tests]);
try {
  const out = execFileSync('node', ['vm/js.js', img], { encoding: 'utf8', timeout: 20000 });
  assert.match(out, /GPT OK/);
  if (encrypted) assert.match(out, /encrypted partition OK/);
  console.log(out.trim());
} finally {
  if (key) fs.unlinkSync(key);
}
