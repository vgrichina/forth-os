#!/usr/bin/env node
// Check hosted message passing independently of the large browser fixtures.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const mac = require('../mac/build');
process.chdir(__dirname + '/..');
if (!mac.available) {
  console.log('SKIP Mac page tests need Apple Silicon');
  process.exit(0);
}
mac.build();
const dir = fs.mkdtempSync('build/mac/ports-');
process.on('exit', () => fs.rmSync(dir, {recursive: true, force: true}));
const data = dir + '/data';
fs.writeFileSync(data, '');
const q = mac.pages(dir, data, 0x50000000, {timeout: 20000});
let log = '';
for (const pipe of [q.stdout, q.stderr]) pipe.on('data', part => log += part);
q.stdin.end(`HEX
: ENSURE 0= IF ." FAIL" CR BYE THEN ;
: TELL DUP >R TELL-INSIDE ENSURE R> AWAIT-INSIDE 1 = ENSURE ;
: SUM >R + R> I# @ + ;
4000000 BROWSER-INSIDE CONSTANT ORIG
ORIG BOX? ENSURE
S" HEX VARIABLE V 11 V ! : F V @ 1+ ;" ORIG TELL
ORIG COPY-INSIDE CONSTANT CLONE
CLONE BOX? ENSURE
' SUM 5 CLONE PORT
S" 33 V ! 3 4 5 ASK . V @ . F . CR" CLONE TELL
S" V @ . F . CR" ORIG TELL
3C000000 CLONE LARGER-INSIDE CONSTANT BIG
S" MEMORY + . F . CR" BIG TELL
VARIABLE DATA
12345678 DATA ! DATA 3BFFF000 4 BIG >BOX ENSURE
0 DATA ! 3BFFF000 DATA 4 BIG BOX> ENSURE DATA @ 12345678 = ENSURE
3BFFF000 1 BIG DISCARD-INSIDE ENSURE
3BFFF000 DATA 4 BIG BOX> ENSURE DATA @ 0= ENSURE
3C000000 DATA 4 BIG BOX> 0= ENSURE
S" 10 MS 77 . CR" BIG TELL-INSIDE ENSURE
1 BIG RUN-INSIDE 0= ENSURE BIG AWAIT-INSIDE 1 = ENSURE
S" : SPIN TICKS BEGIN TICKS OVER - HZ 10 / U< 0= UNTIL DROP ;" ORIG TELL
0 ORIG I# @ 6 MAC-OP DROP
S" SPIN" ORIG TELL
0 ORIG I# @ 7 MAC-OP DROP
BIG KILL-INSIDE CLONE KILL-INSIDE ORIG KILL-INSIDE
BIG BOX? ORIG BOX? OR CLONE BOX? OR 0= ENSURE
4000000 BROWSER-INSIDE CONSTANT NEW
S" : AGAIN-HERE 88 ; AGAIN-HERE . CR" NEW TELL NEW KILL-INSIDE
BYE
`);
q.on('close', (status, signal) => {
  const out = log.replaceAll('\r', '');
  assert.equal(status, 0, signal || out);
  assert.doesNotMatch(out, /(?:^FAIL| \?(?: line)?$)/m);
  assert.match(out, /\n9 33 34 \n/);
  assert.match(out, /\n11 12 \n/);
  assert.match(out, /\n3C000000 34 \n/);
  assert.match(out, /\n77 \n/);
  assert.match(out, /\n88 \n/);
  const count = /^N64 ([0-9A-F]+) [0-9A-F]+$/m.exec(out);
  assert.ok(count && parseInt(count[1], 16) > 0, out);
  assert.equal((out.match(/^P64 [0-9A-F]+ [0-9A-F]+ [0-9A-F]+$/gm) || []).length, parseInt(count[1], 16));
  console.log('PASS Mac page copy, native calls, ports, resize, discard, deadlines, PC sampling and reuse');
});
