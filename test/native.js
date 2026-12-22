#!/usr/bin/env node
// Compare threaded and machine code, on QEMU's ARM board or PC: the words of native.fth
// here, then random ones, then native2.fth; js in Node. native.js arm|arm32|x86|js seed repeats a run.
// Run ./build.sh first.
require('./ends');
const { spawn, execFileSync } = require('child_process');
const fs = require('fs'), path = require('path');
process.chdir(__dirname + '/../forth');
const cpu = process.argv[2] || 'arm', x86 = cpu === 'x86';
const a32 = cpu === 'arm32';
let seed = Number(process.argv[3] || Date.now() % 1e6);
const random = n => { seed = (seed * 1103515245 + 12345) % 2 ** 31; return Math.floor(seed / 65536) % n; };
const pick = a => a[random(a.length)];
console.log('seed', seed);

// op: [needs, changes the depth by]
const ops = { '+': [2, -1], '-': [2, -1], 'AND': [2, -1], 'OR': [2, -1], 'XOR': [2, -1], '*': [2, -1], '=': [2, -1],
  '<': [2, -1], '>': [2, -1], 'U<': [2, -1], 'DUP': [1, 1], 'DROP': [1, -1], 'SWAP': [2, 0], 'OVER': [2, 1], 'ROT': [3, 0],
  '0=': [1, 0], '0<': [1, 0], '1+': [1, 0], '1-': [1, 0], '2*': [1, 0], 'NEGATE': [1, 0], 'UM*': [2, 0], 'NIP': [2, -1],
  '2DUP': [2, 2], '2DROP': [2, -2], 'MIN': [2, -1], 'MAX': [2, -1], 'ABS': [1, 0], 'MYF*': [2, -1], 'MIX': [2, -1], 'CLZ': [1, 0],
  'V @': [0, 1], 'V !': [1, -1], 'W +!': [1, -1], 'W @': [0, 1], 'V C@': [0, 1], 'FC AND AREA + @': [1, 0], 'FF AND AREA + C@': [1, 0],
  'FC AND AREA + !': [2, -2], '1F AND LSHIFT': [2, -1], '1F AND RSHIFT': [2, -1], 'SUM3': [3, -2], 'WITHIN': [3, -2], 'TUCKED': [2, 1], 'F.B': [1, 0] };
const literal = () => pick([() => random(16), () => random(65536), () => random(65536) * 65536 + random(65536), () => -random(5000), () => 1 << random(31), () => 2 ** random(32) - 1])();
const hex = n => (n < 0 ? '-' : '') + Math.abs(n).toString(16).toUpperCase();
// Code that takes the stack from depth d to the result's depth; r: what is on the return stack
function code(d, size, level, r) {
  const out = [];
  for (let i = 0; i < size; i++) {
    const what = random(20);
    if (what < 4) { out.push(hex(literal())); d++; }
    else if (what < 6 && d > 0 && level < 3) {
      const [a, da] = code(d - 1, random(8), level + 1, r), [b, db] = code(d - 1, random(8), level + 1, r);
      const end = Math.min(da, db), cut = n => ' DROP'.repeat(n - end);
      out.push(random(3) || end !== d - 1 ? `IF ${a}${cut(da)} ELSE ${b}${cut(db)} THEN` : `IF ${a}${cut(da)} THEN`); d = end;
    } else if (what === 6 && level < 2) {
      const [a, da] = code(d, 1 + random(8), level + 1, r + 1);
      const fix = da > d ? ' DROP'.repeat(da - d) : ' 3'.repeat(d - da);
      out.push(`${1 + random(4)} FOR ${a}${fix} NEXT`);
    } else if (what === 7 && d > 1) {
      const [a, da] = code(d - 1, random(6), level + 1, r + 1);
      out.push(`>R ${a} R>`); d = da + 1;
    } else if (what === 8 && r > 0) { out.push('R@'); d++; }
    else {
      const [op, [need, change]] = pick(Object.entries(ops));
      if (need <= d) { out.push(op); d += change; }
    }
    if (d > 12) { out.push('2DROP XOR XOR'); d -= 4; }
  }
  return [out.join(' '), d];
}
const N = +process.env.N || 100;
// Keep the exhaustive A32 triples. Accelerate the common setup and checksum loops.
let text = (a32 ? ': WIPE AREA 100 ZERO32 ; : CRC AREA CRC32 ;\n' : '') + ': TUCKED SWAP OVER ; 5 V ! 7 W ! WIPE\n';
// Each starts from the same memory
for (let i = 0; i < N; i++) text += `: R${i} 5 V ! 7 W ! WIPE ${code(3, 5 + random(25), 0, 0)[0].replace(/(.{60,90}) /g, '$1\n  ')} CRC V @ W @ T;\n`;
text += 'DECIMAL #TESTS @ . ." words, " BAD# @ . ." bad" CR HEX\nNATIVE-OFF\n'
// speed: the same loop both ways
  + `: BENCH 0 200000 FOR R@ 7 AND IF R@ + ELSE R@ 3 * XOR THEN AREA ! AREA @ 1 RSHIFT NEXT ;
' BENCH CONSTANT SLOW  NATIVE-ON
: BENCH 0 200000 FOR R@ 7 AND IF R@ + ELSE R@ 3 * XOR THEN AREA ! AREA @ 1 RSHIFT NEXT ;
: TIMED TICKS SWAP EXECUTE DROP TICKS SWAP - ;
SLOW TIMED ' BENCH TIMED / DECIMAL . ." times as fast" CR
`;
const dir = '../build/native-' + cpu, files = (list, d) => list.split(' ').map(f => `${d}${f}.fth`);
fs.mkdirSync(dir, { recursive: true });
fs.writeFileSync(dir + '/random.fth', text);
const js = cpu === 'js';
execFileSync('node', ['../tools/cross.js', dir + '/forth.img', ...js ? [...files('core boot js lang', ''), ...files('host text font screen console ticks', 'web-os/').map(f => fs.existsSync('../' + f) ? '../' + f : path.basename(f))]
    : files(a32 ? 'core boot arm32 lang virt32 console trap32 stitch32 stitch' : x86 ? 'core boot x86 lang text pc console guard stitch86 stitch' : 'core boot arm64 lang virt console trap stitch64 stitch', ''),
  ...files((a32 ? 'native32' : js ? 'nativejs' : x86 ? 'native86' : 'native64') + ' native', '../test/'), dir + '/random.fth', '../test/native2.fth', 'start.fth']);
if (a32 || cpu === 'arm') {
  const vm = Buffer.alloc(4096); fs.readFileSync(a32 ? '../build/bootvm32' : '../build/bootvm64').copy(vm);
  fs.writeFileSync(dir + '/forth.img', Buffer.concat([vm, fs.readFileSync(dir + '/forth.img')]));
}
// Apple's processors run ARM code themselves, which also tests that SYNC is right
const own = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
const machine = a32 ? ['qemu-system-arm', '-M', 'virt', '-cpu', 'cortex-a7', '-kernel', dir + '/forth.img'] : js ? ['node', '../vm/js.js', dir + '/forth.img'] : x86 ? ['qemu-system-i386', '-kernel', '../build/bootvm', '-initrd', dir + '/forth.img']
  : ['qemu-system-aarch64', '-M', 'virt', ...own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'], '-kernel', dir + '/forth.img'];
const q = spawn(machine[0], [...machine.slice(1), ...js ? [] : ['-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']], { timeout: a32 ? 105000 : 50000 });
let got = '', loops = 0, over;
q.stdout.on('data', d => {
  got += d;
  const n = (got.match(/LOOP\?/g) || []).length;       // each waits for a Ctrl-C
  if (n > loops) { loops = n; setTimeout(() => q.stdin.write('\x03'), 200); }
  if (/the end|\S \?\r/.test(got.slice(-400))) over ??= q.stdin.write('BYE\r');
});
q.stderr.on('data', d => got += d);
q.on('close', () => {
  got = got.replace(/\r/g, '');
  fs.writeFileSync(dir + '/out', got);
  const missing = [`${N + 72} words, 0 bad\n`, js ? 'CPU fault:' : 'CPU fault: write to', ...x86 ? ['Stack overflow\n-1 Stack overflow\n-1'] : [], ...fs.readFileSync('../test/native.out', 'utf8').trim().split('\n')].filter(s => !got.includes(s));
  if (missing.length) console.log(got.slice(-1500));
  console.log(missing.length ? 'FAIL' : 'PASS', cpu, 'native code', (got.match(/.* times as fast/) || [])[0], missing.join(' | '));
  process.exitCode = missing.length ? 1 : 0;
});
