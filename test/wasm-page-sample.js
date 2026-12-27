'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {report} = require('../tools/wasm-bench/page-sample');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'page-sample-'));
const write = (file, text) => fs.writeFileSync(path.join(dir, file), text);
try {
  write('wasm-calls.s', '.text\nmov w1,w0\nLchild:\n// a label comment\nret\n');
  write('symbols.log', [
    'R64 8000 D000 7 2 A 0 ',
    'N64A 1000 WB-FLY', 'N64A 1010 ALLOC', 'N64A 1150 BUFFER', 'N64A 6000 OTHER',
    'F64 8020 A',
    'W64 9000 67B', 'J64 B000 F100 12 20 wrapper', '[run] slice=7',
  ].join('\r\n'));
  const samples = ['1028','1004','1008','1200','801C','8028','9004','B000','E000','FFFF0080'];
  const raw = samples.map(pc => 'P64 ' + pc + ' 0 0 ').join('\r\n');
  write('sample.log', 'N64 A FF \n' + raw);
  const s = report(dir);
  assert.match(s, /10 timer samples in 255 ms/);
  for (const [label, count] of [
    ['Forth runtime',2], ['Wasm dispatcher',2], ['compiled Wasm',2],
    ['compiled JS',1], ['VM',1], ['unmapped',2],
    ['Wasm[1659]',1], ['Wasm[10]',1], ['wrapper @ F100+12',1],
    ['Lchild',1], ['entry',1], ['ALLOC',1],
  ]) assert.ok(s.includes((10*count) + '.00% ' + String(count).padStart(5) + ' ' + label), s);
  assert.doesNotMatch(s, /BUFFER|OTHER/);
  fs.appendFileSync(path.join(dir, 'symbols.log'), [
    '', 'J64 C800 F120 24 88 convert', 'H64 C800', 'H64 C100',
    'H64 C000', 'H64 B000', 'H64 AE00', '',
  ].join('\r\n'));
  const nested = ['B020','C004','C108','C808','AE10','9014'];
  write('sample.log', 'N64 6 FF \n' + nested.map(pc => 'P64 ' + pc + ' 0 0 ').join('\n'));
  const attributed = report(dir);
  assert.match(attributed, /50\.00% +3 convert @ F120\+24/);
  assert.match(attributed, /33\.33% +2 wrapper @ F100\+12/);
  assert.match(attributed, /16\.67% +1 Wasm\[1659\]/);
  write('sample.log', 'N64 B FF \n' + raw);
  assert.throws(() => report(dir));
  console.log('PASS page samples, dispatcher boundaries, symbol groups and short captures');
} finally {
  fs.rmSync(dir, {recursive:true});
}
