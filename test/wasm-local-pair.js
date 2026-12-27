// ARM64 loads two adjacent frame locals with one LDP when widths agree.
const assert = require('node:assert/strict');
const { run } = require('./paint');
const get = n => [0x20, n];
const narrow = [1, 2, 0x7f, 0x41, 20, 0x21, 0, 0x41, 3, 0x21, 1, 1];
const wide = [1, 2, 0x7e, 0x42, 0x80, 0x80, 0x80, 0x80, 0x10, 0x21, 0,
  0x42, 3, 0x21, 1, 1];
const mixed = [2, 1, 0x7f, 1, 0x7e, 0x41, 20, 0x21, 0, 0x42, 3, 0x21, 1, 1];
// The wide bank starts at scaled offset 43. LDP has a signed 7-bit
// offset, so 20 is the last local that can start a pair in this bank.
const edge = i => [1, 23, 0x7e, 0x42, 12, 0x21, i, 0x42, 3, 0x21, i+1,
  1, ...get(i), ...get(i+1), 0x7d, 0xa7, 0x0b];
const cases = [
  [[...narrow, ...get(0), ...get(1), 0x6b, 0x0b], 17, 1],
  [[...narrow, ...get(1), ...get(0), 0x6b, 0x0b], -17, 1],
  [[...wide, ...get(0), ...get(1), 0x54, 0x0b], 0, 1],
  [[...wide, ...get(1), ...get(0), 0x54, 0x0b], 1, 1],
  [[...mixed, ...get(0), ...get(1), 0xa7, 0x6b, 0x0b], 17, 0],
  [[...narrow, ...get(0), ...get(0), 0x6b, 0x0b], 0, 0],
  [edge(20), 9, 1],
  [edge(21), 9, 0],
];
const hex = value => '0' + (value >>> 0).toString(16).toUpperCase();
const bodies = [];
let offset = 0;
const commands = cases.map(([body, want, pairs]) => {
  const command = [offset, body.length, want, pairs].map(hex).join(' ') + ' PROBE';
  bodies.push(Buffer.from(body));
  offset += body.length;
  return command;
});
const script = `HEX
VARIABLE WANT VARIABLE PAIRS
: PROBE ( offset bytes result pairs -- )
  PAIRS ! WANT ! SWAP DATA + SWAP 0 1 WASM-BODY
  0 WF-BYTES 4 / FOR
    WF-BYTES 4 / R@ - 4 * WF-DRAFT + @ 7FC003E0 AND 29400000 = IF 1+ THEN
  NEXT PAIRS @ = .
  0 0 WF-MEMORY WF-LOCALS SWAP EXECUTE WANT @ = . WF-OK? . CR ;
${commands.join('\n')}
BYE`;
run('arm', 'wasm-local-pair', ['web/wasm.fth'], script, Buffer.concat(bodies)).then(out => {
  console.log(out.trim());
  const lines = out.match(/^-1 -1 -1 *$/gm) || [];
  assert.equal(lines.length, cases.length);
}).catch(error => { console.error(error); process.exitCode = 1; });
