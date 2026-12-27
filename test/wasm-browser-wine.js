'use strict';
const assert = require('node:assert/strict');
const { parseReplay, summary } = require('../tools/wasm-bench/browser-wine-uop');

// Capture parsing and units can be tested without a copy of the Wine binary.
const options = { samples: 3, warmup: 1, reps: 4 };
const metadata = { cases: [{ name: 'integer', checksum: 3 }, { name: 'mixed', checksum: 7 }] };
const data = { reps: 4, hashes: [3, 7], times: [[1, 4, 2], [6, 7, 3]] };
function capture(counters, changes = {}) {
  return 'WINEBENCH ' + JSON.stringify({ ...data, ...changes }) + '\n-1\nWB ' + counters + '\n';
}
const read = (engine, text) => parseReplay(text, engine, metadata, options);
const good = capture('40 1F 0 0');
const mac = read('mac', good);
assert.deepEqual(mac.counters, { runs: 64, chains: 31, hosts: 0, errors: 0 });
assert.deepEqual(mac.ns, [2, 6].map(ms => ms * 1e6 / (4096 * 4)));
assert.deepEqual(read('phone', capture('40 20 0 0')).ns, mac.ns);
assert.deepEqual(read('v8', good.split('\n')[0]).ns, mac.ns);
assert.throws(() => read('mac', good + good), /one replay report/);
assert.throws(() => read('mac', good.split('\n')[0]), /counters/);
assert.throws(() => read('jsc', capture('', { hashes: [3, 6] })), /checksums/);
assert.throws(() => read('v8', capture('', { times: [[1, 2, 3], [1, 0, 2]] })), /elapsed/);
for (const counters of ['3F 1F 0 0', '40 0 0 0', '40 1F 1 0', '40 20 0 1'])
  assert.throws(() => read('phone', capture(counters)));
assert.match(summary([{ engine: 'mac', ns: [1, 2] }, { engine: 'mac', ns: [4, 6] }], metadata),
  /mac\t2.50 \[1.00–4.00\]\t4.00 \[2.00–6.00\]/);
console.log('Wine browser replay checksums, counters and timing summaries passed');
