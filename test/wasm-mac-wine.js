'use strict';
const assert = require('node:assert/strict');
const { assembly, relocate, summary } = require('../tools/wasm-bench/mac-wine-uop');

// Two tiny word images, each with the Forth NATIVE header at a page boundary.
const mock = () => [
  { name: '0', words: [5, 0xb86f4a41, 0xd65f03c0] },
  { name: '16', words: [5, 0xb95993a1, 0xd65f03c0] },
];
const listing = [
  '0000000000000004  ldr w1, [x18, w15, uxtw]',
  '0000000000001004  ldr w1, [x29, #0x1990]',
].join('\n');
const entries = mock();
assert.match(assembly(entries), /_forth0:[\s\S]*_forth16:/);
assert.deepEqual(entries.map(x => x.offset), [0, 4096]);
assert.deepEqual(relocate(entries, listing), [1, 1]);
assert.deepEqual(entries.map(x => x.words), [[5, 0xb86f4b21, 0xd65f03c0], [5, 0xb9599341, 0xd65f03c0]]);
for (const illegal of ['mov x25, x0', 'mov x19, x1', 'mov x0, x18', 'blr x3', 'ldr w0, [x29, #0x4]']) {
  const test = mock();
  assembly(test);
  assert.throws(() => relocate(test, '0000000000000004  ' + illegal + '\n' + listing));
}
const rows = [];
for (let engine = 0; engine < 4; engine++) for (let id = 0; id < 2; id++) {
  for (let i = 1; i <= 8; i++) rows.push({ engine, id, cpu: i + id, wall: i + 10 + engine });
}
const results = summary(rows);
assert.equal(results.length, 8);
assert.deepEqual(results.map(r => r.cpu), [4.5, 5.5, 4.5, 5.5, 4.5, 5.5, 4.5, 5.5]);
assert.equal(results[7].wall, 17.5);
console.log('Apple Silicon replay register mapping and timing summaries passed');
