#!/usr/bin/env node
// From the repository root: node tools/elf32.js [output]
const fs = require('fs'), run = require('child_process').execFileSync;
const out = process.argv[2] || 'build/linux32';
run('sh', ['tools/hex.sh', 'vm/arm32.hex', 'build/vm32']);
// Share the phone keycaps and scancodes, web port's FAT subset and commander.
const read = f => fs.readFileSync(f + '.fth','utf8');
const part = (name, text) => fs.writeFileSync('build/' + name + '.fth', text);
// PAGE is a new page on paper, even when just a few cells changed.
part('ltext', read('forth/text').replace(': PAGE    0 7D0 BLANKS ;', 'VARIABLE PAPER-PAGE\n: PAGE    0 7D0 BLANKS 1 PAPER-PAGE ! ;'));
// On e-ink a sticky Shift or Ctrl is a black key with a white label: yellow and grey look the same.
part('keycaps', read('forth/keys').split('CREATE HELD')[0]
  .replace(': PAINT', `: CAP-FIRST ( key -- first )
  BEGIN DUP E MOD IF DUP CODE# OVER 1- CODE# = ELSE 0 THEN WHILE 1- REPEAT ;
: PAINT`)
  .replace('KEY# @ PRESSED @ = IF F EXIT THEN', 'KEY# @ CAP-FIRST PRESSED @ = IF 0 EXIT THEN')
  .replace('IF E ELSE 7 THEN ;', 'IF 0 ELSE 7 THEN ;')
  .replace('20 PAINT 4 LSHIFT BAR', '20 PAINT 4 LSHIFT DUP 0= F AND OR BAR')
  .replace('FOR COUNT PAINT 4 LSHIFT X#', 'FOR COUNT PAINT 4 LSHIFT DUP 0= F AND OR X#') +
  read('forth/keys').match(/: STRIKE[^]*?(?=: HIT )/)[0]);
// A tap opens a file only when the tap before selected it, not when keys or a refresh did.
part('tap', read('phone/sys/tap')
  .replace('HEX\n', 'HEX\nVARIABLE ARMED -1 ARMED ! VARIABLE ARMED-ID\n')
  .replace('DUP CUR @ = IF DROP D K ! ELSE CUR ! THEN', 'DUP CUR @ = OVER ARMED @ = AND KNC-TAP-ID @ ARMED-ID @ = AND IF DROP -1 ARMED ! D K ! ELSE DUP ARMED ! CUR ! KNC-TAP-ID @ ARMED-ID ! 0 GO THEN')
  .replace('IF OTHER THEN', 'IF OTHER -1 ARMED ! THEN'));
part('fat', read('forth/fat').split('\\ --- a system saved')[0]);
part('write', read('disk/sys/write').replace(/\\ mov edx,ebx[^]*?RELEASE ;/, '') + read('forth/kdir'));
part('nc', read('disk/sys/nc').replace('BD K? IF', 'BE K? IF EDITOR @ TRY THEN  BD K? IF')
  .replace(/: KEYBAR[^]*?(?=: SHOW)/, `: KEYBAR
  0 18 AT 70 COLOR ." [1Help] [2Menu] [3View] [4Edit] [5Copy] [6Ren ] [7Mkdr] [8Del ] [9Pull] [10Quit]" ;
`)
  .replace(/: VIEW[^]*?(?=\n\\ --- user screen)/, read('forth/kview') + '\n')
  .replace(/KEY DUP 1B = IF DROP 0 EXIT THEN  UNGET !\n  TIB 100 ACCEPT DUP TO# !  IF TIB/, 'KVIEW-ACCEPT DUP 0< IF DROP 0 EXIT THEN DUP TO# ! IF KVIEW-INPUT')
  .replace(': PANES', read('forth/knc') + '\n: PANES')
  .replace('BB K? IF F1 THEN', 'KNC-TOUCH C3 K? BC K? OR IF KNC-MENU THEN BB K? IF KNC-HELP THEN C1 K? IF [\'] KNC-MKDIR CATCH IF ANY-KEY REFRESH THEN THEN C2 K? IF [\'] KNC-DELETE TRY THEN')
  .replace('SHOW CURSOR BEGIN CLOCK', 'SHOW CURSOR 1 PAPER-BAR-ACTIVE ! 1 PAPER-TOUCH-MODE ! BEGIN CLOCK')
  .replace('INKEY ?DUP UNTIL K !\n    BB K?', 'INKEY ?DUP UNTIL K ! 0 PAPER-BAR-ACTIVE !\n    BB K?')
  .replace("['] PANES CATCH DROP RESTORE", "['] PANES CATCH DROP 0 PAPER-BAR-ACTIVE ! 0 PAPER-TOUCH-MODE ! 7D0 PAPER-BAR ! RESTORE"));
part('edit', read('forth/kedit'));
run('node', ['tools/ramfat.js','build/ldisk','/dev/null','disk/hello.fth','disk/readme.txt','disk/ui.fth',
  ...['build/write','disk/sys/cp','build/nc','build/tap','build/edit','disk/sys/kui'].map(f => 'sys/=' + f + '.fth')]);
const disk = fs.readFileSync('build/ldisk');
run('node', ['tools/cross.js', 'build/linux.img',
  ...'core boot a32user lang linux32 ltext font lglass console paper keycaps evdev ldisk fat desk lstart'.split(' ')
    .map(f => (['keycaps','fat','ltext'].includes(f) ? 'build/' : 'forth/') + f + '.fth')]);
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
