#!/usr/bin/env node
// Native ARM64 VM, console, compiler and code publication. No board firmware.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { spawnSync } = require('node:child_process');
const mac = require('../mac/build');
process.chdir(__dirname + '/..');
if (!mac.available) {
  console.log('SKIP Mac runner needs Apple Silicon');
  process.exit(0);
}
mac.build();
const dir = fs.mkdtempSync('build/mac/test-');
const img = dir + '/forth.img';
const source = dir + '/last.fth';
const run = (exe, args, input = '', expected = 0) => {
  const p = spawnSync(exe, args, {encoding: 'latin1', input, timeout: 15000});
  if (p.error) throw p.error;
  assert.equal(p.status, expected, [p.signal, p.stderr, p.stdout.slice(-200)].join(' '));
  return (p.stdout + p.stderr).replaceAll('\r', '');
};
try {
  // The native runner assembles the hosted variant. Check the phone's
  // embedded word against the freestanding variant of the same source.
  const object = dir + '/calls.o';
  run('clang', ['-arch', 'arm64', '-c', 'tools/wasm-calls.s', '-o', object]);
  const words = run('otool', ['-t', object]).trim().split('\n').slice(2)
    .flatMap(line => line.trim().toUpperCase().split(/\s+/).slice(1));
  const bridge = fs.readFileSync('web/wabridge.fth', 'latin1');
  const embedded = bridge.match(/^CODE WB-FLY\s+([^;]+);/m);
  assert.ok(embedded && words.length);
  assert.deepEqual(embedded[1].trim().split(/\s+/), words, 'WB-FLY differs from tools/wasm-calls.s');

  mac.image(img);
  const boot = run(mac.host, [img], 'NATIVE-ON : SQUARE DUP * ;\r\n23 SQUARE . CR\nNO-SUCH-WORD\n65 1 + . CR BYE\n');
  assert.match(boot, /forth-os arm64 macOS/);
  assert.match(boot, /\n529 /);
  assert.match(boot, /NO-SUCH-WORD \?/);
  assert.match(boot, /\n66 /);
  assert.match(run(mac.host, [img], '123 . CR\n'), /\n123 /); // EOF at the next KEY
  const raw = fs.readFileSync(img);
  fs.writeFileSync(dir + '/bad', raw.subarray(0, 10));
  assert.match(run(mac.host, [dir + '/bad'], '', 1), /raw Forth image/);
  assert.match(run(process.execPath, ['mac/run.js', '-e', 'MISSING-NAME'], '', 1), /MISSING-NAME \?/);
  assert.match(run(process.execPath, ['mac/run.js', '-e', 'NATIVE-ON : DOUBLE DUP + ; 33 DOUBLE .']), /^66 /);
  const long = dir + '/long-file-name-without-eol.fth';
  fs.writeFileSync(long, ': NINE 9 ;');
  assert.match(run(process.execPath, ['mac/run.js', long, '-e', 'NINE .']), /^9 /);

  // Even a sync covering the header must leave the dispatch instruction
  // in place. The exact same code pointer sees edits only after SYNC.
  fs.writeFileSync(source, `HEX
0 40 SYNC
CODE STEP 110006D6 ;
5 STEP . 11000AD6 ' STEP 4 + ! 5 STEP . ' STEP DUP C + SYNC 5 STEP . CR
: SLOW-ADD + ;
NATIVE-ON
: FIB DUP 2 < IF EXIT THEN DUP 1 - RECURSE SWAP 2 - RECURSE SLOW-ADD ;
: FAIL-HERE -42 THROW ;
: THROUGH ['] FAIL-HERE CATCH ;
: FAR 1F000000 ! 1F000000 @ ;
' FIB @ . 10 FIB . THROUGH . 1234 FAR . CR
HZ 0 > . TICKS 2 MS TICKS SWAP - 0 > . CR
INKEY . 4C000000 PHYS @ . CR BYE
`);
  mac.image(img, [source]);
  fs.writeFileSync(dir + '/data', Buffer.from([0x78,0x56,0x34,0x12]));
  const native = run(mac.host, [img, dir + '/data', '0xbf7f000']);
  assert.match(native, /^6 6 7 \n5 3DB -42 1234 \n-1 -1 \n0 12345678 /);
  fs.writeFileSync(source, 'DECIMAL CR ." STITCH " #TESTS @ . BAD# @ . CR BYE\n');
  mac.image(img, ['test/native64.fth', 'test/native.fth', source], {system: true});
  assert.match(run(mac.host, [img]), /STITCH 72 0 /);
  console.log('PASS macOS ARM64 console, timers, SYNC, calls, throw, data, 72 threaded/native comparisons');
} finally {
  fs.rmSync(dir, {recursive: true, force: true});
}
