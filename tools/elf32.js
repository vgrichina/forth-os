#!/usr/bin/env node
// From the repository root: node tools/elf32.js [output]
const fs = require('fs'), run = require('child_process').execFileSync;
const out = process.argv[2] || 'build/linux32';
run('sh', ['tools/hex.sh', 'vm/arm32.hex', 'build/vm32']);
// Share the phone keycaps and scancodes, web port's FAT subset and commander.
const read = f => fs.readFileSync(f + '.fth','utf8');
const part = (name, text) => fs.writeFileSync('build/' + name + '.fth', text);
// On e-ink a sticky Shift or Ctrl is a black key with a white label: yellow and grey look the same.
part('keycaps', read('forth/keys').split('CREATE HELD')[0]
  .replace('IF E ELSE 7 THEN ;', 'IF 0 ELSE 7 THEN ;')
  .replace('FOR COUNT PAINT 4 LSHIFT X#', 'FOR COUNT PAINT 4 LSHIFT DUP 0= F AND OR X#') +
  read('forth/keys').match(/: STRIKE[^]*?(?=: HIT )/)[0]);
// A tap opens a file only when the tap before selected it, not when keys or a refresh did.
part('tap', read('phone/sys/tap')
  .replace('HEX\n', 'HEX\nVARIABLE ARMED  -1 ARMED !\n')
  .replace('DUP CUR @ = IF DROP D K ! ELSE CUR ! THEN', 'DUP CUR @ = OVER ARMED @ = AND IF DROP -1 ARMED ! D K ! ELSE DUP ARMED ! CUR ! THEN'));
part('fat', read('forth/fat').split('\\ --- a system saved')[0]);
part('write', read('disk/sys/write').replace(/\\ mov edx,ebx[^]*?RELEASE ;/, ''));
part('nc', read('disk/sys/nc').replace('BD K? IF', 'BE K? IF EDITOR @ TRY THEN  BD K? IF')
  .replace('R@ 8 =', 'R@ 7 9 WITHIN'));
run('node', ['tools/ramfat.js','build/ldisk','/dev/null','disk/hello.fth','disk/readme.txt','disk/ui.fth',
  ...['build/write','disk/sys/cp','build/nc','build/tap','forth/edit','disk/sys/kui'].map(f => 'sys/=' + f + '.fth')]);
const disk = fs.readFileSync('build/ldisk');
run('node', ['tools/cross.js', 'build/linux.img',
  ...'core boot a32user lang linux32 text font lglass console paper keycaps evdev ldisk fat desk lstart'.split(' ')
    .map(f => (['keycaps','fat'].includes(f) ? 'build/' : 'forth/') + f + '.fth')]);
const vm = fs.readFileSync('build/vm32'), img = fs.readFileSync('build/linux.img');
const page = 4096, base = 0x20000, load = base - 2 * page;
const end = 2 * page + img.length, at = Math.ceil(end / page) * page;
const elf = Buffer.alloc(at + disk.length);
disk.copy(elf, at);
const put = (i, x) => elf.writeUInt32LE(x, i);
elf.write('\x7fELF\x01\x01\x01', 'latin1');
// ET_EXEC, EM_ARM, EABI5. One RWX segment for the VM and dictionary.
[0x280002, 1, load + page + 76, 52, 0, 0x5000000, 0x200034, 2, 0,
  1, 0, load, load, end, 2 * page + (32 << 20), 7, page,
  1, at, base + (32 << 20), 0, disk.length, 64 << 20, 6, page]
  .forEach((x, i) => put(16 + 4 * i, x));
// Enter just before the common image magic check. No privileged startup.
if (vm.readUInt32LE(84) !== 0xe5980000 || vm.length > page - 32) throw Error('VM layout');
put(page + 76, 0xe3a08802); // mov r8,#0x20000
put(page + 80, 0xe3a02b5f); // mov r2,#0x17c00 (RAM-KB above 1 MB)
vm.copy(elf, page + 84, 84);
img.copy(elf, 2 * page);
fs.writeFileSync(out, elf, { mode: 0o755 });
