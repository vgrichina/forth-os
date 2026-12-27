'use strict';
const assert = require('node:assert/strict');
const {results} = require('../tools/webgl-ports');

const log = [
  'HEX WPG.', '[run] unrelated output', 'GLFRAMES 4 19200000 ',
  'GLPORT 0 1 19200 32 ', 'GLPORT 7 4 192000 0 ',
  'GLPORT 26 200 614400 280 ', ' ok',
].join('\r\n');
const stats = results(log);
assert.equal(stats.frames, 4);
assert.equal(stats.total.ms, 10.75);
assert.equal(stats.total.count, 51.25);
assert.equal(stats.total.state, 78);
assert.deepEqual(stats.ops[0], {name:'WG-BUFFERDATA', count:50, ms:8, state:70});
assert.equal(stats.ops[1].name, 'WG-PIXELS');
assert.equal(stats.ops[2].name, 'state-only flush');
for (const invalid of [
  log.replace('7 4 ', '7 3 '),
  log.replace(' 32 ', ' 33 '),
  log.replace('614400', '0'),
  log.replace('26 200', '222 200'),
  log + '\nGLPORT 7 4 192000 0\n',
  log + '\n' + log,
]) assert.throws(() => results(invalid));
console.log('PASS WebGL operation names, complete windows, queue limits and timer checks');
